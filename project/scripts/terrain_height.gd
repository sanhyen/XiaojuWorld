extends RefCounted
## Lightweight runtime terrain height & biome color evaluator.
## Preserves exact original height_at(x, z) and grass_color(p) math without loading bake-only authoring modules.

const LandscapeSpace = preload("res://scripts/landscape_space150.gd")
const CELL := 2.0

var w
var config: Dictionary = {}
var routes: Dictionary = {}
var tiles: Dictionary = {}
var smooth_cells: Dictionary = {}
var ridge_noise := FastNoiseLite.new()
var _biomes_script: Script = null


func _init(target) -> void:
	w = target
	config = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment_v12.json"))
	ridge_noise.seed = int(config.get("seed", 618)) + 41
	ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridge_noise.frequency = 0.022
	ridge_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	ridge_noise.fractal_octaves = 3
	ridge_noise.fractal_gain = 0.45
	if w != null and w.layout != null:
		for segment in w.layout.segments:
			if not segment.bridge:
				index_route(Vector2(segment.a.x, segment.a.z), Vector2(segment.c.x, segment.c.z), segment.width)


func index_route(a: Vector2, c: Vector2, width: float) -> void:
	var pad: float = width * 0.5 + 15.0
	for x in range(floori((minf(a.x, c.x) - pad) / 16.0), floori((maxf(a.x, c.x) + pad) / 16.0) + 1):
		for z in range(floori((minf(a.y, c.y) - pad) / 16.0), floori((maxf(a.y, c.y) + pad) / 16.0) + 1):
			var key := Vector2i(x, z)
			if not routes.has(key):
				routes[key] = []
			routes[key].append({"a": a, "c": c, "width": width})


func biome(p: Vector2) -> String:
	if w != null and w.layout != null:
		for river in w.layout.near(w.layout.river_index, p):
			var q: Vector3 = w.layout.projection(p, river)
			if p.distance_to(Vector2(q.x, q.z)) < river.width * 0.5 + 8.0:
				return "river"
		var forest: Dictionary = w.layout.config.get("island2", {})
		if not forest.is_empty():
			var r: float = Vector2((p.x - forest.center[0]) / forest.radius[0], (p.y - forest.center[1]) / forest.radius[1]).length()
			if r < 0.85:
				return "woodland"
		if p.y > w.layout.shore_z(p.x) - 22.0:
			return "sand"
		if p.y > 245.0:
			return "coast"
		if p.y < -345.0:
			return "summit"
		if p.y < -290.0:
			return "montane"
		if p.distance_to(Vector2(-225.0, -230.0)) < 70.0:
			return "garden"
		return "woodland" if p.y < -120.0 else "town"
	var river_x: float = 307.0 + 18.0 * sin(p.y * 0.014)
	if absf(p.x - river_x) < 30.0:
		return "river"
	if p.y > 290.0:
		return "sand"
	if p.y > 255.0:
		return "coast"
	if p.y < -345.0:
		return "summit"
	if p.y < -240.0:
		return "montane"
	if p.distance_to(Vector2(-237.0, -169.0)) < 38.0:
		return "garden"
	if p.y < -150.0:
		return "woodland"
	return "town"


func voxel_at(p: Vector2) -> bool:
	if w != null and w.layout != null:
		return p.y < -115.0 or (w.layout.height_at(p) > 5.0 and biome(p) not in ["sand", "coast"])
	return p.y < -152.0 or (biome(p) == "river" and p.y < 250.0)


func protected(p: Vector2) -> bool:
	if w != null and w.layout != null:
		return w.layout.protected(p)
	return false


func road_clearance(p: Vector2) -> float:
	var result := 12.0
	for road in routes.get(Vector2i(floori(p.x / 16.0), floori(p.y / 16.0)), []):
		var distance: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, road.a, road.c)) - road.width * 0.5 - 2.3
		result = minf(result, maxf(0.0, distance))
	return result


func smooth_height(p: Vector2) -> float:
	if w != null and w.layout != null:
		return w.layout.height_at(p)
	return w.legacy_height_at(p.x, p.y)


func scenic_mountain_relief(p: Vector2) -> float:
	return (
		18.0 * exp(-pow((p.x + 350.0) / 68.0, 2.0) - pow((p.y + 365.0) / 58.0, 2.0))
		+ 26.0 * exp(-pow((p.x + 160.0) / 70.0, 2.0) - pow((p.y + 410.0) / 48.0, 2.0))
		+ 15.0 * exp(-pow((p.x - 210.0) / 80.0, 2.0) - pow((p.y + 370.0) / 60.0, 2.0))
	)


func smooth_tile(coord: Vector2i) -> bool:
	if smooth_cells.has(coord):
		return smooth_cells[coord]
	var p := Vector2(coord.x * CELL + CELL * 0.5, coord.y * CELL + CELL * 0.5)
	var result: bool = not voxel_at(p) or protected(p) or LandscapeSpace.outside_core(p)
	if not result:
		for offset in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			if protected(p + offset):
				result = true
				break
	smooth_cells[coord] = result
	return result


func shared_protected_vertex(p: Vector2) -> bool:
	var key := Vector2i(roundi(p.x / CELL), roundi(p.y / CELL))
	for offset in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		if smooth_tile(key + offset):
			return true
	return false


func tile(coord: Vector2i) -> Dictionary:
	if tiles.has(coord):
		return tiles[coord]
	var p := Vector2(coord.x * CELL + CELL * 0.5, coord.y * CELL + CELL * 0.5)
	var corners := [p + Vector2(-1, -1), p + Vector2(1, -1), p + Vector2(1, 1), p + Vector2(-1, 1)]
	var smooth: bool = smooth_tile(coord)
	var heights := PackedFloat32Array()
	var h: float = w.legacy_height_at(p.x, p.y)
	if w != null and w.layout != null and not smooth:
		var rc := road_clearance(p)
		var relief: float = (10.0 if p.y < -210.0 else 3.0) * ridge_noise.get_noise_2d(p.x, p.y) * smoothstep(1.5, 12.0, rc)
		relief += scenic_mountain_relief(p) * smoothstep(8.0, 35.0, rc)
		h = floorf((h + relief) / 0.8) * 0.8
	for q in corners:
		var ground: float = smooth_height(q) if smooth else h
		if not smooth and ((w != null and w.layout != null) or p.y < -152.0):
			var verge: float = smoothstep(0.0, 4.0, road_clearance(q))
			ground = smooth_height(q) if shared_protected_vertex(q) else lerpf(smooth_height(q), h, verge)
		heights.append(ground)
	var record := {"heights": heights, "smooth": smooth}
	tiles[coord] = record
	return record


func height_at(x: float, z: float) -> float:
	var coord := Vector2i(floori(x / CELL), floori(z / CELL))
	var h: PackedFloat32Array = tile(coord).heights
	var u := x / CELL - coord.x
	var v := z / CELL - coord.y
	if v <= u:
		return h[0] * (1.0 - u) + h[1] * (u - v) + h[2] * v
	return h[0] * (1.0 - v) + h[2] * u + h[3] * (v - u)


func grass_color(p: Vector2) -> Color:
	if w != null and w.layout != null:
		if _biomes_script == null:
			_biomes_script = load("res://scripts/scenic_biomes130.gd") as Script
		if _biomes_script != null:
			return _biomes_script.call("color_at", p)
	return Color("82965d")
