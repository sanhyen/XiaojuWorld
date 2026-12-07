extends Node3D
## Physical counterparts of the authored palace mesh. Dimensions are in authored
## metres: x across the court, y up the island, z elevation (same as island.wp).
const HALLS := [[0,94,64,46,22],[-46,66,48,25,16],[61,17,48,18,15],[64,54,48,21,15]]
const COURTYARD_FRONT_RAILS := [Vector2(-68,-20), Vector2(20,68)]
const Masonry := preload("res://scripts/renewal/rebuild/island_court_masonry.gd")
const COL_CACHE_PATH := "res://data/renewal/island_col_v10.res"
const COL_CACHE_VER := 4
var island: Node3D
var _body: StaticBody3D
var shape_count := 0
var terrain_triangles := 0
var _paved_platforms: Array[AABB] = []
var _masonry_trim: Array[AABB] = []
var _walkway_clearances: Array[AABB] = []
var _water_garden_clearance: AABB
var _cache_entries: Array = []

func setup(site: Node3D, palace: Node3D, masonry: Node3D) -> void:
	island = site
	_body = StaticBody3D.new()
	_body.name = "PalaceStructure"
	_body.collision_layer = 1
	_body.collision_mask = 1
	add_child(_body)
	var bake := OS.get_cmdline_user_args().has("--bake-island-collision")
	if not bake and _try_load_col_cache():
		print("ISLAND_STRUCTURE_COLLISION shapes=", shape_count, " terrain_triangles=", terrain_triangles, " cached=true")
		return
	_cache_entries.clear()
	for child in island.get_children():
		if child is MeshInstance3D and child.has_meta("paving_collision"):
			var platform: AABB = child.global_transform * child.get_aabb()
			_paved_platforms.append(AABB(
				Vector3(platform.position.x - 0.025, platform.end.y - 0.55, platform.position.z - 0.025),
				Vector3(platform.size.x + 0.05, 0.83, platform.size.z + 0.05)))
	_walkway_clearances = [
		_authored_bounds(Vector3(12.35, 12.11, 47.75), Vector3(27.50, 16.98, 50.15)),
		_authored_bounds(Vector3(32.39, 38.45, 47.90), Vector3(35.61, 42.10, 49.12)),
		_authored_bounds(Vector3(32.39, 72.05, 47.90), Vector3(35.61, 76.40, 49.12)),
		_authored_bounds(Vector3(47.47, 32.86, 48.025), Vector3(53.93, 39.34, 50.0)),
		# The upper terrace fascia starts at depth 74, two metres before the
		# existing central stair support reaches the terrace's elevation.
		_authored_bounds(Vector3(-4.07, 73.86, 62.35), Vector3(4.07, 76.02, 64.12)),
	]
	_water_garden_clearance = _authored_bounds(Vector3(19.4, 39.4, 48.021), Vector3(48.6, 74.6, 49.4))
	for hall in HALLS:
		var front: float = hall[1] - hall[4] * 0.5
		for span in [Vector2(-hall[3] * 0.5, -3.0), Vector2(3.0, hall[3] * 0.5)]:
			_masonry_trim.append(_authored_bounds(
				Vector3(hall[0] + span.x, front - 0.52, hall[2] + 1.48),
				Vector3(hall[0] + span.y, front + 0.26, hall[2] + 1.66)))
	# A single continuous guardrail already covers these decorative posts and caps.
	for span in COURTYARD_FRONT_RAILS:
		_masonry_trim.append(_authored_bounds(
			Vector3(span.x, 11.74, 48.06), Vector3(span.y, 12.26, 49.45)))
	# Plaster includes the gate's closed side panels and upstairs walls, which
	# cannot be inferred from the old four ground-floor hall proxies.
	# Roof shells catch jumps. The separate pond beds support wading.
	for label in ["S2_plaster","S2_tile"]:
		var visual: MeshInstance3D = palace.get_node(label)
		var shell := visual.mesh.create_trimesh_shape()
		shell.backface_collision = true
		_add(shell,visual.global_transform)
	_add_terrain(palace.get_node("S2_soil") as MeshInstance3D, false)
	for label in ["S2_rock", "S2_rock_light", "S2_stone", "S2_stone_light", "S2_stone_dark"]:
		_add_terrain(palace.get_node(label) as MeshInstance3D, true)
	_add_pool_beds(palace.get_node("S2_water") as MeshInstance3D)
	for patch in masonry.get_children():
		if patch is MeshInstance3D and patch.get_meta("island_masonry_collision", false):
			_add_shell(patch.mesh.get_faces(), patch.global_transform, str(patch.name))
	_gate()
	for hall in HALLS:
		_hall(hall[0],hall[1],hall[2],hall[3],hall[4])
	_guardrails()
	for x in [31,39]:
		for depth in [77,83]:
			_box(Vector3(x,depth,48.20),Vector3(.73,.73,.40))
			_column(Vector3(x,depth,48.4),Vector3(x,depth,53),.18)
		# Visible pavilion benches.
		_box(Vector3(x,82.22,48.67),Vector3(.55,2.63,.16))
		for depth in [81.22,83.15]:
			_box(Vector3(x,depth,48.31),Vector3(.48,.36,.62))
	if bake:
		_save_col_cache()
	print("ISLAND_STRUCTURE_COLLISION shapes=",shape_count," terrain_triangles=",terrain_triangles," cached=false")


func _try_load_col_cache() -> bool:
	if not ResourceLoader.exists(COL_CACHE_PATH):
		return false
	var res := ResourceLoader.load(COL_CACHE_PATH)
	if res == null or not res.has_meta("island_col_v10"):
		return false
	var dv: Variant = res.get_meta("island_col_v10")
	if not (dv is Dictionary):
		return false
	var d := dv as Dictionary
	if int(d.get("ver", 0)) != COL_CACHE_VER:
		return false
	var entries: Array = d.get("entries", [])
	if entries.is_empty():
		return false
	for e_raw in entries:
		var ed := e_raw as Dictionary
		var node := CollisionShape3D.new()
		var lbl := str(ed.get("label", ""))
		if not lbl.is_empty():
			node.name = lbl
		node.shape = ed["shape"] as Shape3D
		_body.add_child(node)
		node.global_transform = ed["xf"] as Transform3D
		shape_count += 1
	terrain_triangles = int(d.get("tris", 0))
	return true


func _save_col_cache() -> void:
	var res := Resource.new()
	res.set_meta("island_col_v10", {
		"ver": COL_CACHE_VER,
		"tris": terrain_triangles,
		"entries": _cache_entries,
	})
	var error := ResourceSaver.save(res, COL_CACHE_PATH, ResourceSaver.FLAG_COMPRESS)
	if error == OK:
		print("ISLAND_COLLISION_CACHE_BAKED version=", COL_CACHE_VER, " path=", COL_CACHE_PATH)
	else:
		push_error("Island collision cache write failed: " + error_string(error))

func _add_terrain(visual: MeshInstance3D, use_existing_walkways: bool) -> void:
	var faces := visual.mesh.get_faces()
	var solid_faces := PackedVector3Array()
	var transform := visual.global_transform
	var inverse := transform.affine_inverse()
	var is_masonry := visual.name == &"S2_stone" or visual.name == &"S2_stone_light"
	for i in range(0, faces.size(), 3):
		var a := transform * faces[i]
		var b := transform * faces[i + 1]
		var c := transform * faces[i + 2]
		var center := (a + b + c) / 3.0
		# The route proxies provide level contact on paved courts and smooth
		# support over the masonry joints along the path.
		if use_existing_walkways and _already_supported(center):
			continue
		if is_masonry and _is_masonry_trim(center):
			continue
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		var face_bounds := AABB(low, high - low).grow(0.001)
		if _water_garden_clearance.intersects(face_bounds) and _old_garden_rock(center, a, b, c):
			continue
		var outside := PackedVector3Array()
		var clipped := false
		for clearance in _walkway_clearances:
			if not clearance.intersects(face_bounds):
				continue
			if not clipped:
				outside = PackedVector3Array([a, b, c])
				clipped = true
			var remaining := PackedVector3Array()
			for k in range(0, outside.size(), 3):
				remaining.append_array(_outside_clearance(outside.slice(k, k + 3), clearance))
			outside = remaining
		if clipped:
			solid_faces.append_array(inverse * outside)
		else:
			solid_faces.append(faces[i])
			solid_faces.append(faces[i + 1])
			solid_faces.append(faces[i + 2])
	_add_shell(solid_faces, transform, "%sCollision" % visual.name)

func _old_garden_rock(center: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var origin := _world(Vector3(Masonry.GARDEN_CENTER.x, Masonry.GARDEN_CENTER.y, 0.0))
	var radius := Vector2(Masonry.GARDEN_RADII.y, Masonry.GARDEN_RADII.x) + Vector2.ONE * 0.4
	for sample in [center, a, b, c]:
		var t := Vector2(sample.x - origin.x, sample.z - origin.z) / radius
		if t.length_squared() <= 1.0:
			return true
	return false


func _outside_clearance(polygon: PackedVector3Array, clearance: AABB) -> PackedVector3Array:
	# Preserve the old faces outside the small openings. The new stonework
	# supplies the deck through each opening.
	var result := PackedVector3Array()
	for axis in range(3):
		for side in [-1.0, 1.0]:
			if polygon.size() < 3:
				return result
			var edge: float = clearance.position[axis] if side < 0.0 else clearance.end[axis]
			var inside := PackedVector3Array()
			var outside := PackedVector3Array()
			var previous := polygon[-1]
			var previous_distance: float = (previous[axis] - edge) * side
			for vertex in polygon:
				var distance: float = (vertex[axis] - edge) * side
				if (distance > 0.0) != (previous_distance > 0.0):
					var intersection := previous.lerp(vertex, previous_distance / (previous_distance - distance))
					inside.append(intersection)
					outside.append(intersection)
				if distance > 0.0:
					outside.append(vertex)
				else:
					inside.append(vertex)
				previous = vertex
				previous_distance = distance
			for i in range(1, outside.size() - 1):
				if (outside[i] - outside[0]).cross(outside[i + 1] - outside[0]).length_squared() > 0.000001:
					result.append_array(PackedVector3Array([outside[0], outside[i], outside[i + 1]]))
			polygon = inside
	return result

func _already_supported(center: Vector3) -> bool:
	if island.uses_stair_ramp(center):
		return true
	for platform in _paved_platforms:
		if platform.has_point(center):
			return true
	return false

func _is_masonry_trim(center: Vector3) -> bool:
	for trim in _masonry_trim:
		if trim.has_point(center):
			return true
	return false

func _authored_bounds(start: Vector3, finish: Vector3) -> AABB:
	var a := _world(start)
	var b := _world(finish)
	return AABB(a.min(b), (b - a).abs())

func _add_pool_beds(water: MeshInstance3D) -> void:
	var source := water.mesh.get_faces()
	var faces := PackedVector3Array()
	for i in range(0, source.size(), 3):
		var a := source[i]
		var b := source[i + 1]
		var c := source[i + 2]
		# Flat pond surfaces get submerged support. Vertical spill and foam
		# are separate visual geometry.
		if maxf(absf(b.y - a.y), absf(c.y - a.y)) <= 0.025 and absf(a.y - 48.2) > 0.035:
			faces.append_array(PackedVector3Array([a, b, c]))
	var transform := water.global_transform
	transform.origin -= Vector3.UP * 0.42
	_add_shell(faces, transform, "IslandPoolBeds")

func _add_shell(faces: PackedVector3Array, transform: Transform3D, label: String) -> void:
	if faces.is_empty():
		return
	var shell := ConcavePolygonShape3D.new()
	shell.set_faces(faces)
	shell.backface_collision = true
	_add(shell, transform, label)
	terrain_triangles += faces.size() / 3

func _world(point: Vector3) -> Vector3:
	return island.wp(point.x,point.y,point.z)

func _add(shape: Shape3D, at: Transform3D, label: String = "") -> void:
	_cache_entries.append({"shape": shape, "xf": at, "label": label})
	var node := CollisionShape3D.new()
	if not label.is_empty():
		node.name = label
	node.shape = shape
	_body.add_child(node)
	node.global_transform = at
	shape_count += 1

func _box(center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.y,size.z,size.x)
	_add(shape,Transform3D(Basis.IDENTITY,_world(center)))

func _column(bottom: Vector3, top: Vector3, radius: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = top.z-bottom.z
	_add(shape,Transform3D(Basis.IDENTITY,_world((bottom+top)*.5)))

func _rail(a: Vector3, b: Vector3) -> void:
	var start := _world(a)
	var end := _world(b)
	var direction := (end-start).normalized()
	var across := Vector3.UP.cross(direction).normalized()
	var frame := Basis(across,direction.cross(across),direction)
	var shape := BoxShape3D.new()
	# Continuous solid band fills the baluster gaps for the player's capsule.
	shape.size = Vector3(.30,1.36,start.distance_to(end)+.30)
	_add(shape,Transform3D(frame,(start+end)*.5+Vector3.UP*.64))

func _gate() -> void:
	for depth in [-3,3]:
		for x in [-7,-2.5,2.5,7]:
			_box(Vector3(x,depth,48.22),Vector3(.85,.85,.44))
			_column(Vector3(x,depth,48.4),Vector3(x,depth,54.5),.25)
	_box(Vector3(0,0,54.2),Vector3(14.6,6.4,.46))
	for side in [-1,1]:
		var x: float = side*11
		_box(Vector3(x,0,48.25),Vector3(5,7,.5))
		for dx in [-1.6,1.6]:
			for depth in [-2,2]:
				_column(Vector3(x+dx,depth,48.5),Vector3(x+dx,depth,52.3),.17)

func _hall(cx: float, depth: float, height: float, width: float, length: float) -> void:
	for i in range(7):
		var x := cx-width*.5+width*i/6.0
		for d in [depth-length*.5-1,depth+length*.5]:
			# The front centre post was removed from the authored doorway.
			if i==3 and d<depth:
				continue
			_box(Vector3(x,d,height+.23),Vector3(.9,.9,.46))
			_column(Vector3(x,d,height+.46),Vector3(x,d,height+6.7),.25)
	for dx in [-3.15,3.15]:
		_box(Vector3(cx+dx,depth-length*.5,height+2.64),Vector3(.32,.64,5.28))
	_box(Vector3(cx,depth-length*.5,height+5.52),Vector3(6.1,.64,.64))
	_box(Vector3(cx,depth,height+6.35),Vector3(width,length,.22))
	_box(Vector3(cx,depth+length*.22,height+.9),Vector3(3.5,1.2,1.8))
	for dx in [-width*.32,width*.32]:
		_box(Vector3(cx+dx,depth,height+.5),Vector3(1.1,length*.5,1))

func _guardrails() -> void:
	# All visible stair and courtyard rails from build_slice.py/build_palace.py.
	for flight in [[-115,-85,4,18],[-81,-51,18,33],[-47,-15,33,48],[48,76,48,64]]:
		for side in [-1,1]:
			var x: float = side*(4.3 if flight[0]==48 else 4.5)
			_rail(Vector3(x,flight[0],flight[2]),Vector3(x,flight[1],flight[3]))
	for side in [-1,1]:
		if side==1:
			# Side bridge: a visible opening, aligned with its 3.45 m deck.
			_rail(Vector3(17.2,-10,48),Vector3(17.2,12.142857,48))
			_rail(Vector3(17.2,16.571429,48),Vector3(17.2,21,48))
		else:
			_rail(Vector3(-17.2,-10,48),Vector3(-17.2,21,48))
		for span in ([[12,27.5],[32.5,57]] if side==1 else [[12,37.5],[42.5,57]]):
			_rail(Vector3(side*68,span[0],48),Vector3(side*68,span[1],48))
		_rail(Vector3(side*18,17,48),Vector3(side*18,47,48))
	for span in [[-17,-5],[5,17]]:
		_rail(Vector3(span[0],-10,48),Vector3(span[1],-10,48))
	for span in COURTYARD_FRONT_RAILS:
		_rail(Vector3(span.x,12,48),Vector3(span.y,12,48))
	for x in [32.4,35.6]:
		_rail(Vector3(x,42,48.7),Vector3(x,72,48.7))
