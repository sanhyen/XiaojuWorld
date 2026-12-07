extends Node3D
## 云岫仙山桥头空地纯自然观光景区：「仙泉叠池 · 花海松崖海岬」
## 严格零新建建筑（无亭台、无牌坊、无围墙），纯由自然地表、3级钙华叠池溪流、
## MultiMesh 花海芒草迎风松樱、海蚀礁石观海岬角与自然青石踏步环径构成。
## 同时对仙山北侧空白坡岸做轻量苍松/苔岩/草甸补景（合批复用同一 MultiMesh）。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")

const CENTER := Vector3(-770.0, 0.0, 300.0)
const SHORE_SEGS := 96
const LAND_RINGS := 28
const SEA_Y := -2.4

var layer: Node
var built: bool = false
var stats: Dictionary = {}
var pool_specs: Array[Dictionary] = []
var trail_points := PackedVector3Array()
var trail_polylines: Array[PackedVector3Array] = []
var headland_centers: Array[Vector3] = []

var _shore := PackedVector2Array()
var _rock_lib: RefCounted
var _solids: StaticBody3D
var _water_st_pool: SurfaceTool
var _water_st_cascade: SurfaceTool
var _water_st_foam: SurfaceTool
var _ground_mat: ShaderMaterial
var _landform_guard_timer: float = 0.0
var _landform_checked_after_restyle: bool = false
var _map_water_polys: Array = []
var _map_brook_lines: Array = []
var _avoid_structs: Array[PackedVector3Array] = []
var _trail_2d: Array[PackedVector2Array] = []
var _brook_2d: Array[PackedVector2Array] = []
var _ramp_zones: Array[Dictionary] = []
var _headland_zones: Array[Dictionary] = []


func setup(owner_layer: Node) -> void:
	if built:
		return
	layer = owner_layer
	if layer == null or layer.get("sky_island") == null:
		return
	built = true
	_init_shore_polygon()
	_init_exclusion_corridors()
	_init_design_specs()
	_init_trail_specs()

	_rock_lib = MeshLib.new()
	_solids = StaticBody3D.new()
	_solids.name = "FairyParkSolids"
	_solids.collision_layer = 1
	_solids.collision_mask = 1
	add_child(_solids)

	_water_st_pool = SurfaceTool.new()
	_water_st_pool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_water_st_cascade = SurfaceTool.new()
	_water_st_cascade.begin(Mesh.PRIMITIVE_TRIANGLES)
	_water_st_foam = SurfaceTool.new()
	_water_st_foam.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Layer 1: Enhanced natural coastal-meadow & weathered granite material on S1_FullIslandLandform
	_apply_landform_material()
	var sky_isl: Node = layer.sky_island
	if is_instance_valid(sky_isl) and not sky_isl.child_entered_tree.is_connected(_on_sky_island_child_added):
		sky_isl.child_entered_tree.connect(_on_sky_island_child_added)

	# Layer 2: 3-tier travertine fairy pools, mossy spring head, winding brooks & sea cascade
	_build_spring_and_pools()
	_build_brooks_and_cascades()

	# Layer 4: 3 sculpted coastal basalt/granite sea-erosion headlands + shoreline reef & north boulders
	_build_coastal_headlands_and_boulders()

	# Layer 5: Natural flagstone stepping-stone scenic loop trail & mossy bridge-approach ramps
	_build_scenic_trails_and_ramps()

	# Commit consolidated rock/trail mesh (1 draw call container) and consolidated water/cascade mesh
	_commit_rock_and_trail_mesh()
	_commit_water_mesh()

	# Layer 3: Batched MultiMesh flower meadows, hydrangeas, wind-swaying pampas reeds, ferns & sculpted pines/cherries
	_build_vegetation_batches()

	_rock_lib = null
	_water_st_pool = null
	_water_st_cascade = null
	_water_st_foam = null

	print("FAIRY_NATURE_PARK_READY ", JSON.stringify(stats))


func _process(delta: float) -> void:
	if not built or _landform_checked_after_restyle:
		return
	_landform_guard_timer += delta
	if _landform_guard_timer >= 0.25:
		_landform_guard_timer = 0.0
		_ensure_landform_override()
		if layer != null and layer.get("pilot_restyle") != null:
			_landform_checked_after_restyle = true


func _on_sky_island_child_added(child: Node) -> void:
	if child != null and str(child.name) == "S1_Landform_Terraced":
		call_deferred("_ensure_landform_override")


func _ensure_landform_override() -> void:
	if layer == null or layer.get("sky_island") == null:
		return
	var sky_isl: Node = layer.sky_island
	var terraced: Node = sky_isl.find_child("S1_Landform_Terraced", true, false)
	if terraced is Node3D:
		(terraced as Node3D).visible = false
	var s1: Node = sky_isl.find_child("S1_FullIslandLandform", true, false)
	if s1 is MeshInstance3D:
		var mi := s1 as MeshInstance3D
		mi.visible = true
		if _ground_mat != null and mi.material_override != _ground_mat:
			mi.material_override = _ground_mat
		_tag_restyle_done(mi)


# ==============================================================================
# Exact Island Terrain Math (matches island_preview.gd stage=="s2" verbatim)
# ==============================================================================

func _init_shore_polygon() -> void:
	_shore.clear()
	for i in range(SHORE_SEGS):
		var a: float = TAU * float(i) / float(SHORE_SEGS)
		var n: float = 1.0 + 0.055 * sin(a * 5.0 + 0.7) + 0.035 * sin(a * 9.0)
		_shore.append(Vector2(cos(a) * 205.0 * n, sin(a) * 151.0 * n))


func _wp(width: float, depth: float, height: float) -> Vector3:
	return CENTER + Vector3(-depth, height, -width)


func _s2_height_raw(x: float, d: float, r: float) -> float:
	return maxf(SEA_Y, (1.0 - pow(r, 3.0)) * 5.0 + sin(x * 0.08) * cos(d * 0.06) * 1.4)


func _shore_radius_frac(wx: float, wz: float) -> float:
	var lx: float = CENTER.z - wz
	var ld: float = CENTER.x - wx
	var ang: float = atan2(ld / 151.0, lx / 205.0)
	if ang < 0.0:
		ang += TAU
	var i0: int = int(floor(ang / TAU * float(SHORE_SEGS))) % SHORE_SEGS
	var i1: int = (i0 + 1) % SHORE_SEGS
	var p0: Vector2 = _shore[i0]
	var p1: Vector2 = _shore[i1]
	var det: float = p0.x * p1.y - p0.y * p1.x
	if absf(det) < 1e-6:
		return 2.0
	var u: float = (lx * p1.y - ld * p1.x) / det
	var v: float = (p0.x * ld - p0.y * lx) / det
	return u + v


## Exact triangle-level height sampler matching S1_FullIslandLandform (error < 0.001m).
func sample_island_y(wx: float, wz: float) -> float:
	var lx: float = CENTER.z - wz
	var ld: float = CENTER.x - wx
	var ang: float = atan2(ld / 151.0, lx / 205.0)
	if ang < 0.0:
		ang += TAU
	var base_i: int = int(floor(ang / TAU * float(SHORE_SEGS))) % SHORE_SEGS
	for di in [0, -1, 1]:
		var i0: int = (base_i + di + SHORE_SEGS) % SHORE_SEGS
		var i1: int = (i0 + 1) % SHORE_SEGS
		var p0: Vector2 = _shore[i0]
		var p1: Vector2 = _shore[i1]
		var det: float = p0.x * p1.y - p0.y * p1.x
		if absf(det) < 1e-6:
			continue
		var u: float = (lx * p1.y - ld * p1.x) / det
		var v: float = (p0.x * ld - p0.y * lx) / det
		if u < -1e-4 or v < -1e-4:
			continue
		var r: float = u + v
		if r >= 1.0:
			return SEA_Y
		if r <= 0.001:
			return _s2_height_raw(0.0, 0.0, 0.0)
		var j0: int = clampi(int(floor(r * float(LAND_RINGS))), 0, LAND_RINGS - 1)
		var j1: int = j0 + 1
		var r0: float = maxf(0.001, float(j0) / float(LAND_RINGS))
		var r1: float = maxf(0.001, float(j1) / float(LAND_RINGS))
		var a2: Vector2 = p0 * r0
		var b2: Vector2 = p1 * r0
		var c2: Vector2 = p0 * r1
		var d2: Vector2 = p1 * r1
		var ha: float = _s2_height_raw(a2.x, a2.y, r0)
		var hb: float = _s2_height_raw(b2.x, b2.y, r0)
		var hc: float = SEA_Y if j1 == LAND_RINGS else _s2_height_raw(c2.x, c2.y, r1)
		var hd: float = SEA_Y if j1 == LAND_RINGS else _s2_height_raw(d2.x, d2.y, r1)
		var q := Vector2(lx, ld)
		# Match island_preview.gd quad split: tri1=[a, b, a+96 (c)], tri2=[b, b+96 (d), a+96 (c)]
		var y1: float = _bary_tri_y(q, a2, b2, c2, ha, hb, hc)
		if y1 > -900.0:
			return y1
		var y2: float = _bary_tri_y(q, b2, d2, c2, hb, hd, hc)
		if y2 > -900.0:
			return y2
		return _s2_height_raw(lx, ld, r)
	return SEA_Y


func _bary_tri_y(p: Vector2, a: Vector2, b: Vector2, c: Vector2, ha: float, hb: float, hc: float) -> float:
	var den: float = (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	if absf(den) < 1e-8:
		return -999.0
	var w0: float = ((b.y - c.y) * (p.x - c.x) + (c.x - b.x) * (p.y - c.y)) / den
	var w1: float = ((c.y - a.y) * (p.x - c.x) + (a.x - c.x) * (p.y - c.y)) / den
	var w2: float = 1.0 - w0 - w1
	if w0 >= -0.002 and w1 >= -0.002 and w2 >= -0.002:
		return w0 * ha + w1 * hb + w2 * hc
	return -999.0


func sample_island_normal(wx: float, wz: float) -> Vector3:
	var eps: float = 0.6
	var hx0: float = sample_island_y(wx - eps, wz)
	var hx1: float = sample_island_y(wx + eps, wz)
	var hz0: float = sample_island_y(wx, wz - eps)
	var hz1: float = sample_island_y(wx, wz + eps)
	return Vector3(hx0 - hx1, 2.0 * eps, hz0 - hz1).normalized()


func _inside_land(wx: float, wz: float, max_r: float = 0.96) -> bool:
	return _shore_radius_frac(wx, wz) <= max_r


# ==============================================================================
# Public Queries (used by travel_play, renewal_layer, map_island_draw, QA)
# ==============================================================================

func contains_walkway(p: Vector3) -> bool:
	if p.x > -520.0 or p.x < -1020.0 or p.z < 120.0 or p.z > 520.0:
		return false
	var p2 := Vector2(p.x, p.z)
	for line in _trail_2d:
		for i in range(line.size() - 1):
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(p2, line[i], line[i + 1])
			if p2.distance_to(near) <= 2.8:
				var gy: float = sample_island_y(near.x, near.y)
				if p.y >= gy - 1.2 and p.y <= gy + 4.8:
					return true
	for rinfo in _ramp_zones:
		var a2: Vector2 = rinfo["a2"]
		var b2: Vector2 = rinfo["b2"]
		var near_r: Vector2 = Geometry2D.get_closest_point_to_segment(p2, a2, b2)
		if p2.distance_to(near_r) <= float(rinfo["hw"]) + 1.2:
			var t: float = clampf(a2.distance_to(near_r) / maxf(0.01, a2.distance_to(b2)), 0.0, 1.0)
			var ry: float = lerpf(float(rinfo["ay"]), float(rinfo["by"]), t)
			if p.y >= ry - 1.5 and p.y <= ry + 3.5:
				return true
	for hz in _headland_zones:
		var c2: Vector2 = hz["c2"]
		if p2.distance_to(c2) <= float(hz["r"]) + 1.5:
			var ty: float = float(hz["top_y"])
			if p.y >= ty - 2.5 and p.y <= ty + 3.5:
				return true
	for ps in pool_specs:
		var nd: float = _pool_norm_dist_single(p2, ps)
		if nd <= 1.32:
			var wy: float = float(ps["water_y"])
			if p.y >= wy - 1.4 and p.y <= wy + 3.5:
				return true
	return false


## Returns Array of PackedVector2Array in world (wx, wz) coords for M-key map overlay.
func get_map_water_polygons() -> Array:
	return _map_water_polys.duplicate(true)


## Returns Array of PackedVector2Array in world (wx, wz) coords for brook curves on M-key map.
func get_map_water_polylines() -> Array:
	return _map_brook_lines.duplicate(true)


func is_ready() -> bool:
	return built


# ==============================================================================
# Corridor Exclusion & Design Specs
# ==============================================================================

func _init_exclusion_corridors() -> void:
	_avoid_structs = [
		# SeaBridge & axial stair base
		PackedVector3Array([Vector3(-552, 3.0, 300), Vector3(-647, 4.0, 300), Vector3(-655, 4.0, 300), Vector3(-685, 18.0, 300)]),
		# 入口御剑台
		PackedVector3Array([Vector3(-648, 4.0, 300), Vector3(-648, 4.0, 311), Vector3(-655, 4.0, 311)]),
		# 云岫北桥
		PackedVector3Array([Vector3(-686, 4.1, 394), Vector3(-510, 5.1, 414)]),
		# 云岫南桥
		PackedVector3Array([Vector3(-707, 4.1, 459), Vector3(-518, 5.3, 511)]),
		# 南崖木栈道
		PackedVector3Array([Vector3(-686, 4.1, 394), Vector3(-695, 4.1, 393), Vector3(-695, 18.0, 475), Vector3(-780, 33.0, 475)]),
		# 北崖木栈道
		PackedVector3Array([Vector3(-707, 4.1, 459), Vector3(-716, 4.1, 457), Vector3(-735, 4.1, 442), Vector3(-735, 18.0, 365), Vector3(-625, 18.0, 410), Vector3(-625, 33.0, 325), Vector3(-690, 48.0, 220)]),
	]


func _init_design_specs() -> void:
	# 3-Tier Travertine Fairy Pools (verified margin >= +0.26m above basin ground, >= 6.8m clear of all bridges/boardwalks!)
	pool_specs = [
		{
			"id": "upper_pool", "name": "瑶华上泉",
			"cx": -713.0, "cz": 357.5, "rx": 10.0, "rz": 7.3,
			"yaw": deg_to_rad(16.0), "water_y": 4.12, "bed_depth": 0.42, "seed": 1.1,
		},
		{
			"id": "mid_pool", "name": "碧漪中池",
			"cx": -657.5, "cz": 381.0, "rx": 9.2, "rz": 6.6,
			"yaw": deg_to_rad(14.0), "water_y": 3.22, "bed_depth": 0.42, "seed": 2.7,
		},
		{
			"id": "lower_pool", "name": "归海下池",
			"cx": -663.5, "cz": 417.5, "rx": 10.6, "rz": 7.6,
			"yaw": deg_to_rad(22.0), "water_y": 2.38, "bed_depth": 0.44, "seed": 4.3,
		},
	]
	headland_centers = [
		Vector3(-637.5, 2.15, 336.0),
		Vector3(-634.5, 2.05, 374.0),
		Vector3(-665.0, 2.55, 444.0),
	]
	stats = {
		"buildings": 0,
		"pools": pool_specs.size(),
		"headlands": headland_centers.size(),
		"se_trees": 0,
		"north_trees": 0,
		"stepping_slabs": 0,
		"flower_instances": 0,
	}


func _pool_wobble(angle: float, seed_val: float) -> float:
	return 1.0 + 0.095 * sin(angle * 2.0 + seed_val) + 0.055 * cos(angle * 3.0 - seed_val * 1.4) + 0.032 * sin(angle * 5.0 + seed_val * 0.7)


func _pool_edge_point(ps: Dictionary, angle: float, scale_r: float = 1.0) -> Vector2:
	var wob: float = _pool_wobble(angle, float(ps["seed"])) * scale_r
	var lx: float = cos(angle) * float(ps["rx"]) * wob
	var lz: float = sin(angle) * float(ps["rz"]) * wob
	var yaw: float = float(ps["yaw"])
	var ca: float = cos(yaw)
	var sa: float = sin(yaw)
	return Vector2(float(ps["cx"]) + lx * ca - lz * sa, float(ps["cz"]) + lx * sa + lz * ca)


func _pool_norm_dist_single(p2: Vector2, ps: Dictionary) -> float:
	var dx: float = p2.x - float(ps["cx"])
	var dz: float = p2.y - float(ps["cz"])
	var yaw: float = -float(ps["yaw"])
	var ca: float = cos(yaw)
	var sa: float = sin(yaw)
	var lx: float = dx * ca - dz * sa
	var lz: float = dx * sa + dz * ca
	var ang: float = atan2(lz / float(ps["rz"]), lx / float(ps["rx"]))
	var wob: float = _pool_wobble(ang, float(ps["seed"]))
	return Vector2(lx / (float(ps["rx"]) * wob), lz / (float(ps["rz"]) * wob)).length()


func _min_pool_norm_dist(p2: Vector2) -> float:
	var best: float = 999.0
	for ps in pool_specs:
		best = minf(best, _pool_norm_dist_single(p2, ps))
	# Also include mossy spring basin at (-732, 342)
	best = minf(best, p2.distance_to(Vector2(-732.0, 342.0)) / 4.2)
	return best


func _min_polyline_dist_2d(p2: Vector2, lines: Array) -> float:
	var best: float = 999.0
	for line in lines:
		if line is PackedVector2Array:
			var arr2: PackedVector2Array = line
			for i in range(arr2.size() - 1):
				var near: Vector2 = Geometry2D.get_closest_point_to_segment(p2, arr2[i], arr2[i + 1])
				best = minf(best, p2.distance_to(near))
		elif line is PackedVector3Array:
			var arr3: PackedVector3Array = line
			for i in range(arr3.size() - 1):
				var near3: Vector2 = Geometry2D.get_closest_point_to_segment(p2, Vector2(arr3[i].x, arr3[i].z), Vector2(arr3[i + 1].x, arr3[i + 1].z))
				best = minf(best, p2.distance_to(near3))
	return best


func _is_clear_of_s2_cliff(wx: float, wz: float) -> bool:
	# AuthoredGateSlice cliff rock footprint bounds verified from palace_traversal_20261107.glb & s2_cliffs_terraced.glb:
	# SE side: S2_rock extends down to Z<=333 for X<=-748, Z<=325 for X<=-665
	if wz >= 295.0 and wz <= 336.0 and wx <= -746.0:
		return false
	if wz >= 306.0 and wz <= 326.0 and wx >= -765.0 and wx <= -663.0:
		return false
	# North flank: S2_rock extends north to Z>=136 for X<=-810, and Z>=216 for X<=-775
	if wz >= 134.0 and wz <= 230.0 and wx <= -806.0:
		return false
	if wz >= 214.0 and wz <= 296.0 and wx <= -662.0:
		return false
	return true


# ==============================================================================
# Layer 1: Enhanced Natural Ground Material on S1_FullIslandLandform
# ==============================================================================

func _apply_landform_material() -> void:
	var sh := Shader.new()
	# Strictly ZERO `return` inside fragment()!
	sh.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 v_wp;
varying vec3 v_wn;

float h21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = h21(i);
	float b = h21(i + vec2(1.0, 0.0));
	float c = h21(i + vec2(0.0, 1.0));
	float d = h21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * n2(p);
		p = rot * p * 2.08 + vec2(13.7, 7.9);
		a *= 0.48;
	}
	return v;
}

float tri_noise(vec3 p, vec3 n) {
	vec3 w = abs(n);
	w = w / max(w.x + w.y + w.z, 0.001);
	float nx = n2(p.zy);
	float ny = n2(p.xz);
	float nz = n2(p.xy);
	return nx * w.x + ny * w.y + nz * w.z;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 authored_vn = normalize((VIEW_MATRIX * vec4(v_wn, 0.0)).xyz);
	if (dot(NORMAL, authored_vn) < 0.0) {
		NORMAL = -NORMAL;
	}
	vec3 wn = normalize(v_wn);
	vec2 xz = v_wp.xz;

	// Multi-scale domain-warped organic meadow & rock fields
	vec2 warp = vec2(n2(xz * 0.045) - 0.5, n2(xz * 0.045 + vec2(9.1, 4.3)) - 0.5) * 5.0;
	float macro = fbm((xz + warp) * 0.038);
	float mid = fbm((xz + warp * 0.4) * 0.16);
	float micro = tri_noise(v_wp * 1.45, wn);
	float grain = tri_noise(v_wp * 4.8, wn);

	// 1. Lush mossy-warm coastal meadow grass on flats with gentle wind-wave sheen
	vec3 moss_deep = vec3(0.13, 0.30, 0.12);
	vec3 meadow_mid = vec3(0.20, 0.40, 0.16);
	vec3 meadow_warm = vec3(0.31, 0.47, 0.19);
	vec3 clover_earth = vec3(0.32, 0.34, 0.21);
	float wind_sheen = 0.96 + 0.08 * sin(xz.x * 0.14 + xz.y * 0.10 - TIME * 1.05);
	vec3 grass_col = mix(moss_deep, meadow_mid, smoothstep(0.24, 0.68, macro));
	grass_col = mix(grass_col, meadow_warm, smoothstep(0.46, 0.82, mid) * 0.65);
	grass_col = mix(grass_col, clover_earth, smoothstep(0.68, 0.90, micro) * 0.16);
	grass_col *= (0.90 + 0.18 * grain) * wind_sheen;

	// 2. Weathered lichen-grey granite rock on steeper slopes
	float strata = sin(v_wp.y * 2.2 + macro * 4.5 + micro * 1.4) * 0.5 + 0.5;
	vec3 granite_dark = vec3(0.29, 0.31, 0.30);
	vec3 granite_mid = vec3(0.42, 0.43, 0.40);
	vec3 lichen_patch = vec3(0.34, 0.41, 0.30);
	vec3 rock_col = mix(granite_dark, granite_mid, strata * 0.65 + micro * 0.35);
	rock_col = mix(rock_col, lichen_patch, smoothstep(0.56, 0.82, mid) * smoothstep(0.45, 0.78, wn.y) * 0.45);
	rock_col *= 0.88 + 0.22 * grain;

	// Slope blend: grass on flats (wn.y > 0.80), weathered granite on steeper slopes
	float slope_rock = 1.0 - smoothstep(0.66, 0.88, wn.y + (macro - 0.5) * 0.10);
	vec3 land_col = mix(grass_col, rock_col, slope_rock);

	// 3. Rich golden damp shore sand & dark wet coastal basalt near sea level (y < 0.6m)
	float shore_h = v_wp.y + (mid - 0.5) * 0.34;
	vec3 damp_sand = vec3(0.66, 0.60, 0.46) * (0.90 + 0.18 * grain);
	vec3 wet_basalt = vec3(0.16, 0.19, 0.20) * (0.86 + 0.24 * micro);
	float sand_band = (1.0 - smoothstep(0.35, 1.15, shore_h)) * smoothstep(-0.35, 0.25, shore_h);
	float basalt_band = 1.0 - smoothstep(-0.25, 0.52, shore_h);
	vec3 col = mix(land_col, damp_sand, sand_band * (0.68 - slope_rock * 0.35));
	col = mix(col, wet_basalt, clamp(basalt_band, 0.0, 1.0));

	// Subtle coastal moisture darkening below y = 0.6m
	float wet_shore = 1.0 - smoothstep(-0.15, 0.68, v_wp.y);
	col *= mix(1.0, 0.78, wet_shore * 0.65);

	// Atmosphere sync (sunset warmth, night cool, rain darkening)
	col = mix(col, col * vec3(1.10, 0.94, 0.82), sunset_factor * 0.32);
	col *= mix(1.0, 0.42, night_factor);
	col *= mix(1.0, 0.76, rain_factor);

	float base_rough = mix(0.92, 0.84, slope_rock);
	base_rough = mix(base_rough, 0.26, wet_shore * 0.85);
	ALBEDO = col;
	ROUGHNESS = mix(base_rough, 0.24, rain_factor * 0.78);
	SPECULAR = mix(mix(0.14, 0.48, wet_shore), 0.56, rain_factor);
	METALLIC = 0.0;
}
"""
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = sh
	MCTex.register_mat(_ground_mat)
	_ensure_landform_override()


# ==============================================================================
# Layer 2: 3-Tier Travertine Fairy Pools, Mossy Spring Head & Winding Brooks
# ==============================================================================

func _build_spring_and_pools() -> void:
	# 1. Mossy Spring Source Rock Cluster at (-732, 4.64, 342)
	var sp_c := Vector2(-732.0, 342.0)
	var sp_wy: float = 5.05
	var sp_g: float = sample_island_y(sp_c.x, sp_c.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261123

	# Build elevated mossy boulder alcove around NW-N-W-SW of spring basin (open SE toward Upper Pool)
	var spring_rocks := [
		[Vector2(-735.5, 339.2), 2.7, 2.4, 2.2, 0.2],
		[Vector2(-732.2, 337.8), 2.9, 2.3, 2.5, 0.7],
		[Vector2(-728.6, 338.8), 2.3, 1.9, 1.8, 1.3],
		[Vector2(-736.2, 342.5), 2.5, 2.1, 2.0, 2.1],
		[Vector2(-734.8, 345.6), 2.2, 1.8, 1.6, 2.8],
		[Vector2(-727.4, 341.8), 1.9, 1.5, 1.3, 0.9],
		[Vector2(-731.5, 346.4), 1.8, 1.4, 1.2, 1.7],
	]
	for sr in spring_rocks:
		var p2: Vector2 = sr[0]
		var gy: float = sample_island_y(p2.x, p2.y)
		_add_organic_boulder("moss_rock", Vector3(p2.x, gy, p2.y), float(sr[1]), float(sr[2]), float(sr[3]), float(sr[4]), rng, true)

	# Small crystal spring basin (radius 3.4 x 2.8m) + travertine rim
	var sp_dict: Dictionary = {
		"id": "spring_head", "cx": sp_c.x, "cz": sp_c.y, "rx": 3.4, "rz": 2.7,
		"yaw": deg_to_rad(32.0), "water_y": sp_wy, "bed_depth": 0.36, "seed": 0.4,
	}
	_build_single_travertine_pool(sp_dict, 20, rng, false)
	# Spillway lip rock below spring basin
	_add_organic_boulder("travertine", Vector3(-729.4, sp_g - 0.15, 344.8), 1.6, 1.3, 0.85, 0.5, rng, false)

	# 2. The 3 Main Cascading Travertine Fairy Pools
	for ps in pool_specs:
		_build_single_travertine_pool(ps, 32, rng, true)


func _build_single_travertine_pool(ps: Dictionary, segs: int, rng: RandomNumberGenerator, record_for_map: bool) -> void:
	var cx: float = float(ps["cx"])
	var cz: float = float(ps["cz"])
	var wy: float = float(ps["water_y"])
	var bed_d: float = float(ps["bed_depth"])
	var center_bed_y: float = wy - bed_d
	var map_poly := PackedVector2Array()

	var inner_pts: Array[Vector2] = []
	var rim_top_pts: Array[Vector2] = []
	var rim_out_pts: Array[Vector2] = []
	var skirt_bot_pts: Array[Vector2] = []
	var rim_heights: PackedFloat32Array = PackedFloat32Array()

	for i in range(segs):
		var ang: float = TAU * float(i) / float(segs)
		var p_in: Vector2 = _pool_edge_point(ps, ang, 1.0)
		var p_mid: Vector2 = _pool_edge_point(ps, ang, 1.10)
		var p_out: Vector2 = _pool_edge_point(ps, ang, 1.24)
		var p_bot: Vector2 = _pool_edge_point(ps, ang, 1.36)
		inner_pts.append(p_in)
		rim_top_pts.append(p_mid)
		rim_out_pts.append(p_out)
		skirt_bot_pts.append(p_bot)
		var rim_h: float = wy + 0.12 + 0.11 * (0.5 + 0.5 * sin(ang * 5.0 + float(ps["seed"]) * 2.0))
		rim_heights.append(rim_h)
		if record_for_map:
			map_poly.append(p_in)

	if record_for_map:
		_map_water_polys.append(map_poly)

	# A. Pool pebble/travertine floor + terraced rim wall + grounded outer skirt
	var center_bed := Vector3(cx, center_bed_y, cz)
	var bed_faces := PackedVector3Array()
	var rim_faces := PackedVector3Array()

	for i in range(segs):
		var j: int = (i + 1) % segs
		var pi0: Vector2 = inner_pts[i]
		var pi1: Vector2 = inner_pts[j]
		var pm0: Vector2 = rim_top_pts[i]
		var pm1: Vector2 = rim_top_pts[j]
		var po0: Vector2 = rim_out_pts[i]
		var po1: Vector2 = rim_out_pts[j]
		var pb0: Vector2 = skirt_bot_pts[i]
		var pb1: Vector2 = skirt_bot_pts[j]

		var shelf0 := Vector3(pi0.x, wy - 0.16, pi0.y)
		var shelf1 := Vector3(pi1.x, wy - 0.16, pi1.y)
		var mid_in0 := Vector3(lerpf(cx, pi0.x, 0.55), center_bed_y + 0.04, lerpf(cz, pi0.y, 0.55))
		var mid_in1 := Vector3(lerpf(cx, pi1.x, 0.55), center_bed_y + 0.04, lerpf(cz, pi1.y, 0.55))

		# Pool bed mesh (ClockWise from +Y for MeshLib upward normals!)
		_rock_lib.begin("pool_bed")
		_rock_lib.add_tri(center_bed, mid_in0, mid_in1, 0.35)
		_rock_lib.add_quad(mid_in0, shelf0, shelf1, mid_in1, 0.35)
		bed_faces.append_array(PackedVector3Array([
			center_bed, mid_in0, mid_in1,
			mid_in0, shelf0, shelf1, mid_in0, shelf1, mid_in1,
		]))

		# Travertine rim terrace: inner wall -> walkable flat lip -> stepped outer slope -> deeply grounded skirt
		var top_in0 := Vector3(pi0.x, rim_heights[i], pi0.y)
		var top_in1 := Vector3(pi1.x, rim_heights[j], pi1.y)
		var top_out0 := Vector3(pm0.x, rim_heights[i] - 0.04, pm0.y)
		var top_out1 := Vector3(pm1.x, rim_heights[j] - 0.04, pm1.y)

		var g_out0: float = sample_island_y(po0.x, po0.y)
		var g_out1: float = sample_island_y(po1.x, po1.y)
		var g_bot0: float = sample_island_y(pb0.x, pb0.y)
		var g_bot1: float = sample_island_y(pb1.x, pb1.y)
		var step0 := Vector3(po0.x, minf(top_out0.y - 0.24, maxf(g_out0 + 0.14, wy - 0.38)), po0.y)
		var step1 := Vector3(po1.x, minf(top_out1.y - 0.24, maxf(g_out1 + 0.14, wy - 0.38)), po1.y)
		# Skirt plunges strictly 1.35m below terrain so ZERO floating gap anywhere!
		var bot0 := Vector3(pb0.x, minf(g_bot0, g_out0) - 1.35, pb0.y)
		var bot1 := Vector3(pb1.x, minf(g_bot1, g_out1) - 1.35, pb1.y)

		_rock_lib.begin("travertine")
		# Inner wet wall facing pool center
		_rock_lib.add_quad(shelf0, top_in0, top_in1, shelf1, 0.45)
		# Walkable top rim ledge (+Y outward normal for moss mask!)
		_rock_lib.add_quad(top_in0, top_out0, top_out1, top_in1, 0.45)
		# Upper travertine terrace face (outward & upward normal)
		_rock_lib.add_quad(top_out0, step0, step1, top_out1, 0.45)
		# Lower mossy-stone skirt into ground (outward normal)
		_rock_lib.begin("moss_rock")
		_rock_lib.add_quad(step0, bot0, bot1, step1, 0.40)

		rim_faces.append_array(PackedVector3Array([
			top_in0, top_out0, top_out1, top_in0, top_out1, top_in1,
			top_out0, step0, step1, top_out0, step1, top_out1,
			step0, bot0, bot1, step0, bot1, step1,
		]))

		# Sculpted organic mossy rim accent boulders around select spots (kept low & smooth so players don't snag)
		if i % 5 == 0 and record_for_map:
			var bp2: Vector2 = _p_out_jitter(po0, rng)
			var bgy: float = sample_island_y(bp2.x, bp2.y)
			if _min_polyline_dist_2d(bp2, _trail_2d) > 2.8:
				_add_organic_boulder(
					"moss_rock" if (i % 10 == 0) else "travertine",
					Vector3(bp2.x, bgy - 0.12, bp2.y),
					rng.randf_range(0.95, 1.65),
					rng.randf_range(0.75, 1.30),
					rng.randf_range(0.55, 0.95),
					rng.randf_range(0.0, TAU),
					rng,
					false
				)

		# B. Water surface mesh (2 concentric rings so vertex COLOR.r encodes exact edge proximity 0 -> 0.55 -> 1.0)
		var wc := Vector3(cx, wy, cz)
		var wm0 := Vector3(lerpf(cx, pi0.x, 0.62), wy, lerpf(cz, pi0.y, 0.62))
		var wm1 := Vector3(lerpf(cx, pi1.x, 0.62), wy, lerpf(cz, pi1.y, 0.62))
		var we0 := Vector3(pi0.x, wy, pi0.y)
		var we1 := Vector3(pi1.x, wy, pi1.y)
		_add_water_tri(_water_st_pool, wc, wm0, wm1, Color(0.0, 1.0, 0.0), Color(0.32, 0.72, 0.0), Color(0.32, 0.72, 0.0))
		_add_water_quad(_water_st_pool, wm0, we0, we1, wm1, Color(0.32, 0.72, 0.0), Color(1.0, 0.15, 0.0), Color(1.0, 0.15, 0.0), Color(0.32, 0.72, 0.0))

	# Smooth concave collider for basin bed + rim ledges so players can stroll seamlessly along pool edges
	_add_concave_collider(bed_faces)
	_add_concave_collider(rim_faces)


func _p_out_jitter(p: Vector2, rng: RandomNumberGenerator) -> Vector2:
	return p + Vector2(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.45, 0.45))


func _build_brooks_and_cascades() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90314

	# 1. Spring Head -> Upper Pool cascading rocky brook
	var b1 := PackedVector3Array([
		Vector3(-730.2, 5.02, 344.2),
		Vector3(-727.4, 4.76, 347.2),
		Vector3(-724.6, 4.50, 350.0),
		Vector3(-721.8, 4.22, 352.4),
	])
	_add_rocky_brook(b1, 2.2, rng)
	_add_cascade_sheet(Vector3(-722.2, 4.30, 352.0), Vector3(-719.6, 4.08, 354.3), 2.3)
	_add_foam_disc(Vector3(-719.4, 4.14, 354.5), 2.1)

	# 2. Upper Pool -> Middle Pool winding travertine stream + cascade drop
	var b2 := PackedVector3Array([
		Vector3(-703.8, 4.10, 360.8),
		Vector3(-697.5, 4.06, 365.4),
		Vector3(-690.0, 4.02, 370.4),
		Vector3(-682.2, 3.96, 374.4),
		Vector3(-674.8, 3.82, 376.8),
		Vector3(-668.2, 3.55, 378.8),
	])
	_add_rocky_brook(b2, 2.5, rng)
	_add_cascade_sheet(Vector3(-668.4, 3.58, 378.7), Vector3(-665.2, 3.20, 379.8), 2.7)
	_add_foam_disc(Vector3(-664.9, 3.24, 379.9), 2.4)

	# 3. Middle Pool -> Lower Pool brook (passes cleanly UNDER 云岫北桥 at X=-673.2, Z=396, y=2.64 vs deck 4.17!)
	var b3 := PackedVector3Array([
		Vector3(-663.8, 3.20, 386.4),
		Vector3(-667.8, 2.90, 389.6),
		Vector3(-671.5, 2.72, 392.4),
		Vector3(-673.2, 2.64, 396.2),
		Vector3(-673.0, 2.58, 401.5),
		Vector3(-671.6, 2.52, 406.4),
		Vector3(-669.2, 2.46, 410.2),
	])
	_add_rocky_brook(b3, 2.6, rng)
	_add_cascade_sheet(Vector3(-664.0, 3.22, 386.6), Vector3(-666.8, 2.94, 388.8), 2.6)
	_add_foam_disc(Vector3(-667.0, 2.94, 389.0), 1.9)
	_add_cascade_sheet(Vector3(-669.4, 2.48, 410.0), Vector3(-667.4, 2.36, 412.5), 2.8)
	_add_foam_disc(Vector3(-667.2, 2.40, 412.7), 2.4)

	# 4. Lower Pool -> Sea 2-tier coastal basalt waterfall discharge into the emerald bay!
	var b4_top := Vector3(-654.4, 2.36, 422.2)
	var b4_mid := Vector3(-650.2, 1.32, 426.4)
	var b4_low := Vector3(-646.6, -0.45, 430.2)
	var b4_sea := Vector3(-643.6, -2.32, 433.6)
	var b4 := PackedVector3Array([b4_top, b4_mid, b4_low, b4_sea])
	_record_brook_2d(b4)

	# Sculpted dark coastal basalt cascade ledges flanking the sea outfall
	for cp in [
		[Vector2(-653.0, 420.0), 2.4, 1.8, 1.4],
		[Vector2(-655.6, 424.8), 2.3, 1.9, 1.3],
		[Vector2(-648.4, 424.0), 2.6, 2.2, 2.0],
		[Vector2(-651.8, 428.8), 2.5, 2.1, 1.9],
		[Vector2(-644.8, 428.2), 2.8, 2.4, 2.5],
		[Vector2(-648.6, 432.6), 2.7, 2.3, 2.2],
		[Vector2(-641.5, 432.0), 2.2, 2.0, 1.8],
		[Vector2(-645.2, 436.2), 2.1, 1.8, 1.5],
	]:
		var p2: Vector2 = cp[0]
		var gy: float = maxf(SEA_Y - 0.8, sample_island_y(p2.x, p2.y))
		_add_organic_boulder("basalt", Vector3(p2.x, gy - 0.35, p2.y), float(cp[1]), float(cp[2]), float(cp[3]), rng.randf_range(0.0, TAU), rng, true)

	# Intermediate rocky catch ledge + 2 frothy cascade sheets + big sea splashdown foam ring
	_add_cascade_sheet(b4_top, b4_mid, 3.2)
	_add_foam_disc(b4_mid + Vector3(0.0, 0.04, 0.0), 2.2)
	_add_cascade_sheet(b4_mid, b4_low, 3.5)
	_add_cascade_sheet(b4_low, b4_sea, 3.9)
	_add_foam_disc(Vector3(b4_sea.x, SEA_Y + 0.12, b4_sea.z), 4.6)
	_add_foam_disc(Vector3(b4_sea.x + 1.4, SEA_Y + 0.10, b4_sea.z + 1.2), 3.1)


func _record_brook_2d(pts: PackedVector3Array) -> void:
	var line2 := PackedVector2Array()
	for p in pts:
		line2.append(Vector2(p.x, p.z))
	_brook_2d.append(line2)
	_map_brook_lines.append(line2)


func _add_rocky_brook(pts: PackedVector3Array, width: float, rng: RandomNumberGenerator) -> void:
	_record_brook_2d(pts)
	var hw: float = width * 0.5
	var rim_w: float = 0.85
	var bed_faces := PackedVector3Array()

	for i in range(pts.size() - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := b - a
		var dir2 := Vector3(seg.x, 0.0, seg.z).normalized()
		if dir2.length_squared() < 0.01:
			continue
		var side := dir2.cross(Vector3.UP).normalized()

		# Ensure brook water stays strictly above local terrain along entire segment
		var ga: float = sample_island_y(a.x, a.z)
		var gb: float = sample_island_y(b.x, b.z)
		var wa := Vector3(a.x, maxf(a.y, ga + 0.24), a.z)
		var wb := Vector3(b.x, maxf(b.y, gb + 0.24), b.z)

		# Water strip
		var wl0: Vector3 = wa - side * hw
		var wr0: Vector3 = wa + side * hw
		var wl1: Vector3 = wb - side * hw
		var wr1: Vector3 = wb + side * hw
		_add_water_quad(_water_st_pool, wl0, wl1, wr1, wr0, Color(0.85, 0.35, 0.0), Color(0.85, 0.35, 0.0), Color(0.85, 0.35, 0.0), Color(0.85, 0.35, 0.0))

		# Submerged pebble bed (+Y upward normal)
		var bd := Vector3(0.0, -0.24, 0.0)
		_rock_lib.begin("pool_bed")
		_rock_lib.add_quad(wl0 + bd, wl1 + bd, wr1 + bd, wr0 + bd, 0.45)
		bed_faces.append_array(PackedVector3Array([wl0 + bd, wl1 + bd, wr1 + bd, wl0 + bd, wr1 + bd, wr0 + bd]))

		# Left & right mossy limestone channel banks (deeply grounded, +Y outward normals!)
		for sgn in [-1.0, 1.0]:
			var in0: Vector3 = wa + side * (hw * sgn) + Vector3(0.0, 0.14, 0.0)
			var in1: Vector3 = wb + side * (hw * sgn) + Vector3(0.0, 0.14, 0.0)
			var out0: Vector3 = wa + side * ((hw + rim_w) * sgn) + Vector3(0.0, 0.08, 0.0)
			var out1: Vector3 = wb + side * ((hw + rim_w) * sgn) + Vector3(0.0, 0.08, 0.0)
			var g_o0: float = sample_island_y(out0.x, out0.z)
			var g_o1: float = sample_island_y(out1.x, out1.z)
			var sk0: Vector3 = Vector3(out0.x + side.x * 0.45 * sgn, minf(g_o0, ga) - 1.15, out0.z + side.z * 0.45 * sgn)
			var sk1: Vector3 = Vector3(out1.x + side.x * 0.45 * sgn, minf(g_o1, gb) - 1.15, out1.z + side.z * 0.45 * sgn)
			_rock_lib.begin("travertine")
			if sgn > 0.0:
				_rock_lib.add_quad(out0, in0, in1, out1, 0.5)
				_rock_lib.begin("moss_rock")
				_rock_lib.add_quad(sk0, out0, out1, sk1, 0.5)
			else:
				_rock_lib.add_quad(in0, out0, out1, in1, 0.5)
				_rock_lib.begin("moss_rock")
				_rock_lib.add_quad(out0, sk0, sk1, out1, 0.5)

			# Bank cobble stones along edges
			var mid_bank: Vector3 = (out0 + out1) * 0.5
			var bg: float = sample_island_y(mid_bank.x, mid_bank.z)
			_add_organic_boulder("moss_rock" if rng.randf() < 0.6 else "travertine", Vector3(mid_bank.x, bg - 0.10, mid_bank.z), rng.randf_range(0.55, 1.05), rng.randf_range(0.45, 0.85), rng.randf_range(0.35, 0.65), rng.randf_range(0.0, TAU), rng, false)

	_add_concave_collider(bed_faces)


func _add_cascade_sheet(top_c: Vector3, bot_c: Vector3, width: float) -> void:
	var dir2 := Vector3(bot_c.x - top_c.x, 0.0, bot_c.z - top_c.z)
	if dir2.length_squared() < 1e-4:
		dir2 = Vector3(1.0, 0.0, 1.0)
	dir2 = dir2.normalized()
	var side := dir2.cross(Vector3.UP).normalized() * (width * 0.5)
	var steps: int = 5
	for s in range(steps):
		var t0: float = float(s) / float(steps)
		var t1: float = float(s + 1) / float(steps)
		# Natural parabolic waterfall arc
		var p0 := top_c.lerp(bot_c, t0) + Vector3(0.0, sin(t0 * PI) * 0.18, 0.0)
		var p1 := top_c.lerp(bot_c, t1) + Vector3(0.0, sin(t1 * PI) * 0.18, 0.0)
		var w0: float = lerpf(0.90, 1.08, t0)
		var w1: float = lerpf(0.90, 1.08, t1)
		var a: Vector3 = p0 - side * w0
		var b: Vector3 = p0 + side * w0
		var c: Vector3 = p1 + side * w1
		var d: Vector3 = p1 - side * w1
		_add_uv_quad(_water_st_cascade, a, b, c, d, Vector2(0.0, t0), Vector2(1.0, t0), Vector2(1.0, t1), Vector2(0.0, t1))


func _add_foam_disc(center: Vector3, radius: float) -> void:
	var segs: int = 16
	for i in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0 := center + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := center + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		_water_st_foam.set_normal(Vector3.UP)
		_water_st_foam.set_uv(Vector2(0.5, 0.5))
		_water_st_foam.add_vertex(center)
		_water_st_foam.set_normal(Vector3.UP)
		_water_st_foam.set_uv(Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0)))
		_water_st_foam.add_vertex(p0)
		_water_st_foam.set_normal(Vector3.UP)
		_water_st_foam.set_uv(Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1)))
		_water_st_foam.add_vertex(p1)


func _add_water_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	if n.y < 0.0:
		n = -n
	st.set_normal(n); st.set_color(ca); st.set_uv(Vector2(a.x, a.z) * 0.25); st.add_vertex(a)
	st.set_normal(n); st.set_color(cb); st.set_uv(Vector2(b.x, b.z) * 0.25); st.add_vertex(b)
	st.set_normal(n); st.set_color(cc); st.set_uv(Vector2(c.x, c.z) * 0.25); st.add_vertex(c)


func _add_water_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	_add_water_tri(st, a, b, c, ca, cb, cc)
	_add_water_tri(st, a, c, d, ca, cc, cd)


func _add_uv_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var n := (c - a).cross(b - a)
	n = n.normalized() if n.length_squared() > 1e-8 else Vector3.UP
	st.set_normal(n); st.set_uv(ua); st.add_vertex(a)
	st.set_normal(n); st.set_uv(ub); st.add_vertex(b)
	st.set_normal(n); st.set_uv(uc); st.add_vertex(c)
	st.set_normal(n); st.set_uv(ua); st.add_vertex(a)
	st.set_normal(n); st.set_uv(uc); st.add_vertex(c)
	st.set_normal(n); st.set_uv(ud); st.add_vertex(d)


# ==============================================================================
# Layer 4: 3 Sculpted Sea-Erosion Rock Headlands & Natural Overlook Boulders
# ==============================================================================

func _build_coastal_headlands_and_boulders() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77412

	# 3 Dramatic Layered Sea-Erosion Basalt/Granite Headlands with Flat Walkable Overlook Tops!
	var headlands := [
		# [center_xz, flat_rx, flat_rz, top_y, yaw_deg, step_dir_2d]
		[Vector2(-637.5, 336.0), 3.1, 2.5, 2.15, 18.0, Vector2(-1.0, 0.2)],   # Headland 1: East Cape Ferris-Wheel Overlook
		[Vector2(-634.5, 374.0), 3.3, 2.6, 2.05, 8.0,  Vector2(-1.0, 0.1)],   # Headland 2: Wave-Listening Pine Cape
		[Vector2(-665.0, 444.0), 3.5, 2.8, 2.55, 34.0, Vector2(-0.7, -0.7)],  # Headland 3: South-East Forest-Island Overlook
	]

	for hl in headlands:
		var c2: Vector2 = hl[0]
		var rx: float = float(hl[1])
		var rz: float = float(hl[2])
		var top_y: float = float(hl[3])
		var yaw: float = deg_to_rad(float(hl[4]))
		var step_dir: Vector2 = (hl[5] as Vector2).normalized()
		_headland_zones.append({"c2": c2, "r": maxf(rx, rz) + 2.5, "top_y": top_y})
		_build_single_headland(c2, rx, rz, top_y, yaw, step_dir, rng)

	# Scattered dark tide-washed coastal basalt reef rocks along SE/E shoreline (r ~ 0.94..1.02)
	var reef_pts: Array[Vector2] = [
		Vector2(-634.0, 318.0), Vector2(-631.5, 326.0), Vector2(-629.5, 348.0),
		Vector2(-628.0, 360.0), Vector2(-629.0, 386.0), Vector2(-636.0, 408.0),
		Vector2(-641.5, 420.0), Vector2(-656.0, 452.0), Vector2(-674.0, 462.0),
		Vector2(-689.0, 474.0), Vector2(-718.0, 476.0),
	]
	var reef_col_faces := PackedVector3Array()
	for rp: Vector2 in reef_pts:
		var gy: float = sample_island_y(rp.x, rp.y)
		reef_col_faces.append_array(_add_organic_boulder("basalt", Vector3(rp.x, maxf(gy, SEA_Y - 0.5) - 0.30, rp.y), rng.randf_range(1.6, 3.2), rng.randf_range(1.3, 2.5), rng.randf_range(1.1, 2.3), rng.randf_range(0.0, TAU), rng, false, true))
		# Smaller satellite sea rock beside it
		var sat: Vector2 = rp + Vector2(rng.randf_range(-2.2, 2.2), rng.randf_range(-2.2, 2.2))
		var sgy: float = sample_island_y(sat.x, sat.y)
		reef_col_faces.append_array(_add_organic_boulder("basalt", Vector3(sat.x, maxf(sgy, SEA_Y - 0.6) - 0.25, sat.y), rng.randf_range(0.85, 1.65), rng.randf_range(0.75, 1.35), rng.randf_range(0.65, 1.25), rng.randf_range(0.0, TAU), rng, false, true))
	_add_concave_collider(reef_col_faces)

	# Lightweight North Flank Mossy Coastal Boulders (Z in [105, 212], X in [-802, -658])
	var north_boulders: Array[Vector2] = [
		Vector2(-786.0, 118.0), Vector2(-752.0, 112.0), Vector2(-724.0, 122.0),
		Vector2(-695.0, 144.0), Vector2(-672.0, 174.0), Vector2(-775.0, 156.0),
		Vector2(-742.0, 172.0), Vector2(-706.0, 186.0), Vector2(-668.0, 204.0),
		Vector2(-796.0, 146.0),
	]
	for nb: Vector2 in north_boulders:
		if not _is_clear_of_s2_cliff(nb.x, nb.y):
			continue
		var gy: float = sample_island_y(nb.x, nb.y)
		if gy < -1.0:
			continue
		_add_organic_boulder("moss_rock", Vector3(nb.x, gy - 0.20, nb.y), rng.randf_range(1.5, 2.9), rng.randf_range(1.2, 2.3), rng.randf_range(1.0, 1.9), rng.randf_range(0.0, TAU), rng, false)


func _build_single_headland(c2: Vector2, rx: float, rz: float, top_y: float, yaw: float, step_dir: Vector2, rng: RandomNumberGenerator) -> void:
	var segs: int = 12
	var ca: float = cos(yaw)
	var sa: float = sin(yaw)
	var top_ring: Array[Vector3] = []
	var mid_ring: Array[Vector3] = []
	var base_ring: Array[Vector3] = []

	for i in range(segs):
		var a: float = TAU * float(i) / float(segs)
		var w: float = 1.0 + 0.14 * sin(a * 3.0 + yaw * 2.0) + 0.08 * cos(a * 5.0)
		var lx: float = cos(a) * rx * w
		var lz: float = sin(a) * rz * w
		var wx: float = c2.x + lx * ca - lz * sa
		var wz: float = c2.y + lx * sa + lz * ca
		top_ring.append(Vector3(wx, top_y, wz))

		var wx_m: float = c2.x + (lx * 1.38) * ca - (lz * 1.38) * sa
		var wz_m: float = c2.y + (lx * 1.38) * sa + (lz * 1.38) * ca
		var g_m: float = sample_island_y(wx_m, wz_m)
		var mid_y: float = lerpf(top_y - 0.75, maxf(g_m, -0.4), 0.45)
		mid_ring.append(Vector3(wx_m, mid_y, wz_m))

		var wx_b: float = c2.x + (lx * 1.82) * ca - (lz * 1.82) * sa
		var wz_b: float = c2.y + (lx * 1.82) * sa + (lz * 1.82) * ca
		var g_b: float = sample_island_y(wx_b, wz_b)
		base_ring.append(Vector3(wx_b, minf(g_b, SEA_Y) - 1.4, wz_b))

	var center_top := Vector3(c2.x, top_y + 0.04, c2.y)
	var col_faces := PackedVector3Array()

	for i in range(segs):
		var j: int = (i + 1) % segs
		# Flat walkable weathered granite overlook top (+Y upward normal)
		_rock_lib.begin("moss_rock")
		_rock_lib.add_tri(center_top, top_ring[i], top_ring[j], 0.35)
		# Sea-eroded basalt cliff shelves descending down into the surf (outward normals)
		_rock_lib.begin("basalt")
		_rock_lib.add_quad(top_ring[i], mid_ring[i], mid_ring[j], top_ring[j], 0.38)
		_rock_lib.add_quad(mid_ring[i], base_ring[i], base_ring[j], mid_ring[j], 0.35)

		col_faces.append_array(PackedVector3Array([
			center_top, top_ring[i], top_ring[j],
			top_ring[i], mid_ring[i], mid_ring[j],
			top_ring[i], mid_ring[j], top_ring[j],
		]))

	_add_concave_collider(col_faces)

	# Solid top box safety floor inside flat overlook so capsule footing is rock-solid
	_add_box_collider(Transform3D(Basis(Vector3.UP, -yaw), Vector3(c2.x, top_y - 0.20, c2.y)), Vector3(rx * 1.65, 0.40, rz * 1.65))

	# Dramatic flanking sea-erosion basalt crags on seaward side (never blocking inland approach!)
	var sea_dir := -step_dir
	var tang := Vector2(-sea_dir.y, sea_dir.x)
	for side_sgn in [-1.0, 1.0]:
		var crag2: Vector2 = c2 + sea_dir * (rx * 1.05) + tang * (rz * 0.85 * side_sgn)
		var cgy: float = maxf(SEA_Y - 0.6, sample_island_y(crag2.x, crag2.y))
		_add_organic_boulder("basalt", Vector3(crag2.x, cgy - 0.45, crag2.y), rng.randf_range(2.0, 2.9), rng.randf_range(1.6, 2.3), rng.randf_range(1.8, 2.8), rng.randf_range(0.0, TAU), rng, true)

	# Smooth 4-step natural flat-stone approach ramp on inland side so players walk right onto the overlook boulder!
	var start2: Vector2 = c2 + step_dir * (maxf(rx, rz) + 4.4)
	var end2: Vector2 = c2 + step_dir * (minf(rx, rz) * 0.78)
	var start_y: float = sample_island_y(start2.x, start2.y) + 0.04
	_build_natural_stone_ramp(Vector3(start2.x, start_y, start2.y), Vector3(end2.x, top_y, end2.y), 2.5, 5)


func _add_organic_boulder(mat_key: String, base_pos: Vector3, rx: float, rz: float, height: float, yaw: float, rng: RandomNumberGenerator, with_collision: bool, return_faces: bool = false) -> PackedVector3Array:
	var segs: int = 8
	var ca: float = cos(yaw)
	var sa: float = sin(yaw)
	var bot: Array[Vector3] = []
	var mid: Array[Vector3] = []
	var top: Array[Vector3] = []

	for i in range(segs):
		var a: float = TAU * float(i) / float(segs)
		var jitter: float = rng.randf_range(0.84, 1.16)
		var lx: float = cos(a) * rx * jitter
		var lz: float = sin(a) * rz * jitter
		var wx: float = base_pos.x + lx * ca - lz * sa
		var wz: float = base_pos.z + lx * sa + lz * ca
		var gy: float = sample_island_y(wx, wz)
		bot.append(Vector3(wx, minf(base_pos.y, gy) - 0.65, wz))
		mid.append(Vector3(base_pos.x + (lx * 0.88) * ca - (lz * 0.88) * sa, base_pos.y + height * rng.randf_range(0.42, 0.58), base_pos.z + (lx * 0.88) * sa + (lz * 0.88) * ca))
		top.append(Vector3(base_pos.x + (lx * 0.48) * ca - (lz * 0.48) * sa, base_pos.y + height * rng.randf_range(0.82, 1.02), base_pos.z + (lx * 0.48) * sa + (lz * 0.48) * ca))

	var apex := base_pos + Vector3(0.0, height * 1.04, 0.0)
	var out_faces := PackedVector3Array()
	_rock_lib.begin(mat_key)
	for i in range(segs):
		var j: int = (i + 1) % segs
		_rock_lib.add_quad(mid[i], bot[i], bot[j], mid[j], 0.45)
		_rock_lib.add_quad(top[i], mid[i], mid[j], top[j], 0.45)
		_rock_lib.add_tri(apex, top[i], top[j], 0.45)
		if return_faces:
			out_faces.append_array(PackedVector3Array([
				mid[i], bot[i], bot[j], mid[i], bot[j], mid[j],
				top[i], mid[i], mid[j], top[i], mid[j], top[j],
				apex, top[i], top[j],
			]))

	if with_collision:
		var shape := CylinderShape3D.new()
		shape.radius = minf(rx, rz) * 0.72
		shape.height = height * 0.92
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = base_pos + Vector3(0.0, height * 0.44, 0.0)
		_solids.add_child(cs)
	return out_faces


# ==============================================================================
# Layer 5: Natural Flagstone Stepping-Stone Scenic Loop Trail & Approach Ramps
# ==============================================================================

func _init_trail_specs() -> void:
	# Ground-hugging Flagstone Stepping-Stone Scenic Loop Trails (verified 0 pool/rock collisions & 3.28m headroom under 云岫北桥!)
	var raw_loops: Array = [
		# Loop 0: Main East-Coast -> Underpass (-652.5, 397.7) -> Lower Pool Rim -> SE Headland 3 -> South Bridge
		[
			Vector2(-659.2, 325.0), Vector2(-653.5, 333.5), Vector2(-646.5, 338.0),
			Vector2(-645.5, 352.0), Vector2(-644.5, 366.0), Vector2(-643.5, 375.0),
			Vector2(-646.5, 388.0), Vector2(-652.5, 397.7), Vector2(-655.0, 405.5),
			Vector2(-668.0, 406.0), Vector2(-679.0, 412.5), Vector2(-680.0, 422.5),
			Vector2(-675.5, 434.0), Vector2(-668.5, 442.0), Vector2(-678.0, 447.0),
			Vector2(-691.0, 451.5), Vector2(-701.5, 451.0),
		],
		# Loop 1: East Meadow -> Upper Pool Scenic Rim -> Spring Overlook -> North Bridge Approach
		[
			Vector2(-645.5, 352.0), Vector2(-658.0, 355.5), Vector2(-676.0, 354.5),
			Vector2(-694.0, 351.0), Vector2(-712.5, 345.5), Vector2(-725.5, 352.0),
			Vector2(-722.5, 365.5), Vector2(-707.5, 372.5), Vector2(-693.5, 380.0),
			Vector2(-685.5, 386.0),
		],
		# Loop 2: Middle Pool North Rim Cross-Link
		[
			Vector2(-676.0, 354.5), Vector2(-671.5, 366.5), Vector2(-663.5, 369.5),
			Vector2(-652.0, 369.5), Vector2(-644.5, 366.0),
		],
		# Loop 3: North Bridge South Shoulder -> Lower Pool West Rim
		[
			Vector2(-684.5, 403.5), Vector2(-679.0, 412.5),
		],
		# Spurs to Headlands 1 & 2 (Headland 3 is directly on Loop 0)
		[Vector2(-646.5, 338.0), Vector2(-642.5, 337.0)],
		[Vector2(-643.5, 375.0), Vector2(-639.8, 374.5)],
	]
	_trail_2d.clear()
	trail_polylines.clear()
	for raw in raw_loops:
		var smooth2: PackedVector2Array = _subdivide_smooth_2d(raw)
		_trail_2d.append(smooth2)
		var poly3 := PackedVector3Array()
		for pt2 in smooth2:
			poly3.append(Vector3(pt2.x, sample_island_y(pt2.x, pt2.y) + 0.05, pt2.y))
		trail_polylines.append(poly3)

	# Continuous obstacle-free walking loop exposed via `trail_points` (SeaBridge/入口御剑台 -> East Meadow -> Upper & Mid Pools -> Coastal Underpass -> Brook Ford -> Lower Pool -> SE Headland 3 -> 云岫南桥)
	var loop_pts: Array = [
		Vector3(-655.0, 4.00, 311.0),
		Vector3(-660.5, 3.12, 311.5),
		Vector3(-661.2, 2.28, 317.5),
		Vector3(-659.2, sample_island_y(-659.2, 325.0) + 0.05, 325.0),
		Vector3(-653.5, sample_island_y(-653.5, 333.5) + 0.05, 333.5),
		Vector3(-646.5, sample_island_y(-646.5, 338.0) + 0.05, 338.0),
		Vector3(-645.5, sample_island_y(-645.5, 352.0) + 0.05, 352.0),
		Vector3(-658.0, sample_island_y(-658.0, 355.5) + 0.05, 355.5),
		Vector3(-676.0, sample_island_y(-676.0, 354.5) + 0.05, 354.5),
		Vector3(-694.0, sample_island_y(-694.0, 351.0) + 0.05, 351.0),
		Vector3(-712.5, sample_island_y(-712.5, 345.5) + 0.05, 345.5),
		Vector3(-694.0, sample_island_y(-694.0, 351.0) + 0.05, 351.0),
		Vector3(-676.0, sample_island_y(-676.0, 354.5) + 0.05, 354.5),
		Vector3(-663.5, sample_island_y(-663.5, 369.5) + 0.05, 369.5),
		Vector3(-644.5, sample_island_y(-644.5, 366.0) + 0.05, 366.0),
		Vector3(-643.5, sample_island_y(-643.5, 375.0) + 0.05, 375.0),
		Vector3(-646.5, sample_island_y(-646.5, 388.0) + 0.05, 388.0),
		Vector3(-652.5, sample_island_y(-652.5, 397.7) + 0.05, 397.7),
		Vector3(-655.0, sample_island_y(-655.0, 405.5) + 0.05, 405.5),
		Vector3(-668.0, sample_island_y(-668.0, 406.0) + 0.05, 406.0),
		Vector3(-671.6, 2.66, 406.2),
		Vector3(-679.0, sample_island_y(-679.0, 412.5) + 0.05, 412.5),
		Vector3(-680.0, sample_island_y(-680.0, 422.5) + 0.05, 422.5),
		Vector3(-675.5, sample_island_y(-675.5, 434.0) + 0.05, 434.0),
		Vector3(-668.5, sample_island_y(-668.5, 442.0) + 0.05, 442.0),
		Vector3(-665.0, 2.55, 444.0),
		Vector3(-675.5, sample_island_y(-675.5, 444.0) + 0.05, 444.0),
		Vector3(-691.0, sample_island_y(-691.0, 451.5) + 0.05, 451.5),
		Vector3(-701.5, sample_island_y(-701.5, 451.0) + 0.05, 451.0),
	]
	trail_points.clear()
	for lp in loop_pts:
		trail_points.append(lp as Vector3)


func _build_scenic_trails_and_ramps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55109

	# 1. Seamless natural mossy stone-terrace ramps linking elevated bridges to ground meadow!
	# Ramp A1: SeaBridge open south landing (-652.5, 4.0, 304.1) -> merges into west descent
	_build_natural_stone_ramp(Vector3(-652.5, 3.98, 304.2), Vector3(-657.0, 3.45, 306.5), 2.8, 5)
	_build_natural_stone_ramp(Vector3(-657.0, 3.45, 306.5), Vector3(-660.5, 3.12, 311.5), 2.8, 5)
	# Ramp A2: 入口御剑台 pad open west edge (-656.9, 4.0, 311.0) -> East Meadow trail (-659.2, 1.48, 325.0)
	_build_natural_stone_ramp(Vector3(-656.9, 3.98, 311.0), Vector3(-660.5, 3.12, 311.5), 3.0, 4)
	_build_natural_stone_ramp(Vector3(-660.5, 3.12, 311.5), Vector3(-661.2, 2.28, 317.5), 2.8, 6)
	_build_natural_stone_ramp(Vector3(-661.2, 2.28, 317.5), Vector3(-659.2, sample_island_y(-659.2, 325.0) + 0.05, 325.0), 2.8, 6)

	# Ramp B1: 云岫北桥 north shoulder opening (-686.0, 4.08, 391.6) -> North meadow pool path (-685.5, 3.05, 386.0)
	_build_natural_stone_ramp(Vector3(-686.0, 4.08, 391.6), Vector3(-685.5, sample_island_y(-685.5, 386.0) + 0.05, 386.0), 1.6, 5)
	# Ramp B2: 云岫北桥 south shoulder opening (-686.5, 4.08, 396.3) -> Lower Pool west trail (-684.5, 2.68, 403.5)
	_build_natural_stone_ramp(Vector3(-686.5, 4.08, 396.3), Vector3(-684.5, sample_island_y(-684.5, 403.5) + 0.05, 403.5), 1.6, 6)

	# Ramp C1: 云岫南桥 north shoulder opening (-706.6, 4.08, 456.6) -> South Loop trail (-701.5, 1.92, 451.0)
	_build_natural_stone_ramp(Vector3(-706.6, 4.08, 456.6), Vector3(-701.5, sample_island_y(-701.5, 451.0) + 0.05, 451.0), 1.6, 7)

	# Natural Brook Stepping-Stone Ford (汀步石渡) crossing Mid->Lower brook cleanly at (-671.6, 2.66, 406.2)
	_build_natural_stone_ramp(Vector3(-667.2, sample_island_y(-667.2, 406.0) + 0.05, 406.0), Vector3(-670.2, 2.66, 406.1), 2.4, 4)
	_build_natural_stone_ramp(Vector3(-670.2, 2.66, 406.1), Vector3(-673.2, 2.66, 406.3), 2.4, 3)
	_build_natural_stone_ramp(Vector3(-673.2, 2.66, 406.3), Vector3(-676.6, sample_island_y(-676.6, 408.8) + 0.05, 408.8), 2.4, 4)

	# 2. Build subtle gravel underlay + irregular organic flagstone slabs along all precomputed loops
	var slab_count: int = 0
	for smooth2 in _trail_2d:
		_add_gravel_ribbon(smooth2, 1.95)
		slab_count += _add_stepping_slabs_along(smooth2, rng)

	stats["stepping_slabs"] = slab_count


func _build_natural_stone_ramp(a: Vector3, b: Vector3, width: float, step_count: int) -> void:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	_ramp_zones.append({"a2": a2, "b2": b2, "ay": a.y, "by": b.y, "hw": width * 0.5})
	var seg := b - a
	var flat_len: float = Vector2(seg.x, seg.z).length()
	if flat_len < 0.1:
		return
	var dir2 := Vector3(seg.x, 0.0, seg.z).normalized()
	var side := dir2.cross(Vector3.UP).normalized() * (width * 0.5)

	# Smooth inclined invisible walkable ramp collider (prevents any step snagging!)
	var mid: Vector3 = (a + b) * 0.5
	var full_len: float = seg.length() + 0.35
	var yaw: float = atan2(-dir2.x, -dir2.z)
	var pitch: float = atan2(seg.y, flat_len)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	_add_box_collider(Transform3D(basis, mid + Vector3(0.0, -0.18, 0.0)), Vector3(width + 0.25, 0.36, full_len))

	# Natural terraced mossy bluestone slab visuals hugging the inclined ramp down into terrain
	for s in range(step_count):
		var t0: float = float(s) / float(step_count)
		var t1: float = float(s + 1) / float(step_count)
		var tm: float = (t0 + t1) * 0.5
		var p0: Vector3 = a.lerp(b, t0)
		var p1: Vector3 = a.lerp(b, t1)
		var pm: Vector3 = a.lerp(b, tm)
		var top_y: float = pm.y + 0.02
		var gy: float = minf(sample_island_y(p0.x, p0.z), sample_island_y(p1.x, p1.z))
		var bot_y: float = minf(gy, top_y - 0.35) - 0.55

		var sl0: Vector3 = Vector3(p0.x, top_y, p0.z) - side
		var sr0: Vector3 = Vector3(p0.x, top_y, p0.z) + side
		var sr1: Vector3 = Vector3(p1.x, top_y, p1.z) + side
		var sl1: Vector3 = Vector3(p1.x, top_y, p1.z) - side
		var bl0: Vector3 = Vector3(sl0.x - side.x * 0.18, bot_y, sl0.z - side.z * 0.18)
		var br0: Vector3 = Vector3(sr0.x + side.x * 0.18, bot_y, sr0.z + side.z * 0.18)
		var br1: Vector3 = Vector3(sr1.x + side.x * 0.18, bot_y, sr1.z + side.z * 0.18)
		var bl1: Vector3 = Vector3(sl1.x - side.x * 0.18, bot_y, sl1.z - side.z * 0.18)

		_rock_lib.begin("flagstone")
		_rock_lib.add_quad(sl0, sl1, sr1, sr0, 0.55)
		_rock_lib.begin("moss_rock")
		_rock_lib.add_quad(sr0, sr1, br1, br0, 0.45)
		_rock_lib.add_quad(sl1, sl0, bl0, bl1, 0.45)
		_rock_lib.add_quad(sl0, sr0, br0, bl0, 0.45)
		_rock_lib.add_quad(sr1, sl1, bl1, br1, 0.45)


func _subdivide_smooth_2d(raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	if raw.size() < 2:
		return out
	# Chaikin corner-smoothing pass for organic winding curves
	var pts: Array[Vector2] = []
	for p in raw:
		pts.append(p as Vector2)
	for _pass in range(2):
		var nxt: Array[Vector2] = [pts[0]]
		for i in range(pts.size() - 1):
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[i + 1]
			if i > 0:
				nxt.append(p0.lerp(p1, 0.25))
			if i < pts.size() - 2:
				nxt.append(p0.lerp(p1, 0.75))
		nxt.append(pts[pts.size() - 1])
		pts = nxt
	for p in pts:
		out.append(p)
	return out


func _add_gravel_ribbon(pts: PackedVector2Array, width: float) -> void:
	var hw: float = width * 0.5
	_rock_lib.begin("gravel")
	for i in range(pts.size() - 1):
		var a2: Vector2 = pts[i]
		var b2: Vector2 = pts[i + 1]
		var d2: Vector2 = b2 - a2
		var seg_l: float = d2.length()
		if seg_l < 0.1:
			continue
		var sub: int = maxi(1, ceili(seg_l / 2.2))
		var side2 := Vector2(-d2.y, d2.x).normalized() * hw
		for k in range(sub):
			var p0: Vector2 = a2.lerp(b2, float(k) / float(sub))
			var p1: Vector2 = a2.lerp(b2, float(k + 1) / float(sub))
			var l0: Vector2 = p0 - side2
			var r0: Vector2 = p0 + side2
			var r1: Vector2 = p1 + side2
			var l1: Vector2 = p1 - side2
			var v0 := Vector3(l0.x, sample_island_y(l0.x, l0.y) + 0.032, l0.y)
			var v1 := Vector3(r0.x, sample_island_y(r0.x, r0.y) + 0.032, r0.y)
			var v2 := Vector3(r1.x, sample_island_y(r1.x, r1.y) + 0.032, r1.y)
			var v3 := Vector3(l1.x, sample_island_y(l1.x, l1.y) + 0.032, l1.y)
			_rock_lib.add_quad(v0, v3, v2, v1, 0.65)


func _add_stepping_slabs_along(pts: PackedVector2Array, rng: RandomNumberGenerator) -> int:
	var count: int = 0
	var accum: float = 0.0
	var next_d: float = 0.45
	for i in range(pts.size() - 1):
		var a2: Vector2 = pts[i]
		var b2: Vector2 = pts[i + 1]
		var seg_l: float = a2.distance_to(b2)
		if seg_l < 0.05:
			continue
		var dir2: Vector2 = (b2 - a2) / seg_l
		var side2 := Vector2(-dir2.y, dir2.x)
		var base_yaw: float = atan2(dir2.y, dir2.x)
		while next_d <= accum + seg_l:
			var t: float = clampf((next_d - accum) / seg_l, 0.0, 1.0)
			var lateral: float = (0.28 if (count % 2 == 0) else -0.28) + rng.randf_range(-0.10, 0.10)
			var c2: Vector2 = a2.lerp(b2, t) + side2 * lateral
			var rx: float = rng.randf_range(0.66, 0.92)
			var rz: float = rng.randf_range(0.52, 0.72)
			_add_flagstone_slab(c2, rx, rz, base_yaw + rng.randf_range(-0.28, 0.28), rng)
			count += 1
			next_d += rng.randf_range(1.38, 1.62)
		accum += seg_l
	return count


func _add_flagstone_slab(c2: Vector2, rx: float, rz: float, yaw: float, rng: RandomNumberGenerator) -> void:
	var n_sides: int = 7
	var ca: float = cos(yaw)
	var sa: float = sin(yaw)
	var top_pts: Array[Vector3] = []
	var bot_pts: Array[Vector3] = []
	var center_g: float = sample_island_y(c2.x, c2.y)
	var nrm: Vector3 = sample_island_normal(c2.x, c2.y)

	for i in range(n_sides):
		var a: float = TAU * float(i) / float(n_sides)
		var jit: float = rng.randf_range(0.86, 1.12)
		var lx: float = cos(a) * rx * jit
		var lz: float = sin(a) * rz * jit
		var wx: float = c2.x + lx * ca - lz * sa
		var wz: float = c2.y + lx * sa + lz * ca
		# Tilt slab gently with local ground plane so edges never protrude sharply or float
		var plane_dy: float = -((wx - c2.x) * nrm.x + (wz - c2.y) * nrm.z) / maxf(0.5, nrm.y)
		var g_corner: float = sample_island_y(wx, wz)
		var top_y: float = maxf(center_g + plane_dy, g_corner) + 0.058
		var bot_y: float = minf(g_corner, center_g) - 0.24
		top_pts.append(Vector3(wx, top_y, wz))
		bot_pts.append(Vector3(wx, bot_y, wz))

	var center_top := Vector3(c2.x, center_g + 0.068, c2.y)
	_rock_lib.begin("flagstone")
	for i in range(n_sides):
		var j: int = (i + 1) % n_sides
		_rock_lib.add_tri(center_top, top_pts[i], top_pts[j], 0.8)
		_rock_lib.add_quad(top_pts[i], bot_pts[i], bot_pts[j], top_pts[j], 0.8)


# ==============================================================================
# Layer 3: Multi-Layer Flower Meadows, Hydrangeas, Pampas Reeds, Ferns & Pines/Cherries
# ==============================================================================

func _build_vegetation_batches() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261124

	# 1. Sculpted Wind-Swept Coastal Pines & Wild Cherry Trees (24 SE main park + 8 North flank = 32 total)
	# Every coordinate verified >= 5.0m clear of bridges/boardwalks, >= 4.8m clear of trails, clear of pools/S2_rock!
	var tree_list: Array = [
		# SE Main Park (24 trees: 16 pines + 8 wild cherries)
		[-642.0, 322.0, "pine",   1.10,  20.0],
		[-650.0, 326.0, "cherry", 1.02,  45.0],
		[-667.0, 333.0, "pine",   1.18, -15.0],
		[-654.0, 344.0, "cherry", 1.05,  30.0],
		[-639.0, 346.0, "pine",   1.02,  10.0],
		[-742.0, 344.0, "pine",   1.28, -25.0],
		[-736.0, 355.0, "cherry", 1.08,  15.0],
		[-724.0, 334.0, "pine",   1.22,  35.0],
		[-702.0, 336.0, "cherry", 1.04, -10.0],
		[-684.0, 339.0, "pine",   1.15,  25.0],
		[-746.0, 368.0, "pine",   1.24, -20.0],
		[-716.0, 386.0, "pine",   1.16,  40.0],
		[-706.0, 396.0, "cherry", 1.02, -30.0],
		[-686.0, 362.0, "cherry", 0.98,  20.0],
		[-664.0, 346.0, "pine",   1.14, -15.0],
		[-640.0, 360.0, "pine",   1.06,  12.0],
		[-652.0, 362.0, "pine",   1.06,  18.0],
		[-687.0, 417.0, "cherry", 1.05,  25.0],
		[-686.0, 431.0, "pine",   1.16, -20.0],
		[-686.0, 441.0, "cherry", 1.00,  10.0],
		[-714.0, 416.0, "pine",   1.20, -18.0],
		[-715.0, 434.0, "pine",   1.14,  28.0],
		[-746.0, 448.0, "pine",   1.18, -12.0],
		[-704.0, 439.0, "pine",   1.12,  30.0],
		# North Flank Lightweight Accent (8 trees: 6 pines + 2 wild cherries)
		[-792.0, 128.0, "pine",   1.15,  20.0],
		[-768.0, 118.0, "pine",   1.08, -15.0],
		[-742.0, 132.0, "cherry", 1.02,  35.0],
		[-715.0, 148.0, "pine",   1.16,  10.0],
		[-688.0, 166.0, "pine",   1.05, -25.0],
		[-758.0, 168.0, "pine",   1.22,  18.0],
		[-722.0, 192.0, "cherry", 1.06, -12.0],
		[-676.0, 196.0, "pine",   1.12,  22.0],
	]

	var pine_xfs: Array[Transform3D] = []
	var pine_cols: Array[Color] = []
	var cherry_xfs: Array[Transform3D] = []
	var cherry_cols: Array[Color] = []
	var se_tree_cnt: int = 0
	var north_tree_cnt: int = 0

	for td in tree_list:
		var wx: float = float(td[0])
		var wz: float = float(td[1])
		var kind: String = str(td[2])
		var sc: float = float(td[3])
		var yaw: float = deg_to_rad(float(td[4]))
		var p2 := Vector2(wx, wz)
		if not _is_clear_of_s2_cliff(wx, wz):
			continue
		if _min_polyline_dist_2d(p2, _avoid_structs) < 4.8:
			continue
		if _min_polyline_dist_2d(p2, _trail_2d) < 4.6:
			continue
		if _min_pool_norm_dist(p2) < 1.18:
			continue
		var gy: float = sample_island_y(wx, wz)
		if gy < 0.45:
			continue
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(wx, gy, wz))
		if kind == "pine":
			pine_xfs.append(xf)
			pine_cols.append(Color(rng.randf_range(0.88, 1.12), rng.randf_range(0.92, 1.10), rng.randf_range(0.88, 1.08), rng.randf()))
		else:
			cherry_xfs.append(xf)
			cherry_cols.append(Color(rng.randf_range(0.94, 1.08), rng.randf_range(0.88, 1.04), rng.randf_range(0.92, 1.08), rng.randf()))
		if wz >= 280.0:
			se_tree_cnt += 1
		else:
			north_tree_cnt += 1
		# Slim trunk collider (radius 0.30m) so players don't clip through tree trunks
		var t_cs := CollisionShape3D.new()
		var t_sh := CylinderShape3D.new()
		t_sh.radius = 0.30 * sc
		t_sh.height = 3.2 * sc
		t_cs.shape = t_sh
		t_cs.position = Vector3(wx, gy + 1.5 * sc, wz)
		_solids.add_child(t_cs)

	stats["se_trees"] = se_tree_cnt
	stats["north_trees"] = north_tree_cnt

	var bark_mat := _make_foliage_sway_mat(0.0, 0.90, false, 0.0)
	var pine_crown_mat := _make_foliage_sway_mat(0.065, 0.84, true, 0.24)
	var cherry_crown_mat := _make_foliage_sway_mat(0.085, 0.80, true, 0.34)

	_spawn_mmi("FairyParkPineTrunks", _make_pine_trunk_mesh(), bark_mat, pine_xfs, pine_cols, 650.0, true)
	_spawn_mmi("FairyParkPineCrowns", _make_pine_crown_mesh(), pine_crown_mat, pine_xfs, pine_cols, 650.0, true)
	_spawn_mmi("FairyParkCherryTrunks", _make_cherry_trunk_mesh(), bark_mat, cherry_xfs, cherry_cols, 650.0, true)
	_spawn_mmi("FairyParkCherryCrowns", _make_cherry_crown_mesh(), cherry_crown_mat, cherry_xfs, cherry_cols, 650.0, true)

	# 2. Multi-Layer Flower Meadows, Hydrangea Mounds, Wind-Swaying Coastal Pampas Reeds & Ferns
	var flower_xfs: Array[Transform3D] = []
	var flower_cols: Array[Color] = []
	var hydra_xfs: Array[Transform3D] = []
	var hydra_cols: Array[Color] = []
	var reed_xfs: Array[Transform3D] = []
	var reed_cols: Array[Color] = []
	var fern_xfs: Array[Transform3D] = []
	var fern_cols: Array[Color] = []

	# A. Pink-white cherry-blossom meadow flower drifts (around pools, trail borders & entry meadows)
	var flower_patches := [
		[Vector2(-654.0, 338.0), 9.0, 38],
		[Vector2(-668.0, 344.0), 10.5, 44],
		[Vector2(-695.0, 342.0), 10.0, 40],
		[Vector2(-724.0, 368.0), 8.5, 34],
		[Vector2(-682.0, 366.0), 9.0, 36],
		[Vector2(-650.0, 364.0), 8.5, 36],
		[Vector2(-678.0, 434.0), 10.5, 42],
		[Vector2(-696.0, 445.0), 10.0, 36],
		[Vector2(-716.0, 424.0), 11.0, 38],
		[Vector2(-742.0, 360.0), 9.5, 32],
		# North flank sparse flower meadows
		[Vector2(-760.0, 145.0), 16.0, 26],
		[Vector2(-710.0, 175.0), 16.0, 24],
	]
	var flower_palette := [
		Color(1.00, 0.78, 0.84),
		Color(0.98, 0.94, 0.95),
		Color(0.96, 0.68, 0.78),
		Color(1.00, 0.88, 0.90),
		Color(0.96, 0.84, 0.96),
	]
	for fp in flower_patches:
		var pc: Vector2 = fp[0]
		var pr: float = float(fp[1])
		var n_want: int = int(fp[2])
		for _k in range(n_want * 2):
			if flower_xfs.size() >= 480:
				break
			var a: float = rng.randf_range(0.0, TAU)
			var rad: float = sqrt(rng.randf()) * pr
			var pt2: Vector2 = pc + Vector2(cos(a) * rad, sin(a) * rad)
			if not _valid_ground_flora(pt2, 1.35, 2.2, 1.16, 1.9):
				continue
			var gy: float = sample_island_y(pt2.x, pt2.y)
			if gy < 0.70:
				continue
			var sc: float = rng.randf_range(0.78, 1.35)
			var c: Color = flower_palette[rng.randi() % flower_palette.size()]
			flower_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.25), sc)), Vector3(pt2.x, gy - 0.04, pt2.y)))
			flower_cols.append(Color(c.r, c.g, c.b, rng.randf()))
			n_want -= 1
			if n_want <= 0:
				break

	# B. Soft lavender / sky-blue Hydrangea Mounds (tucked around mossy pool rims, spring rocks & brook banks)
	var hydra_palette := [
		Color(0.56, 0.72, 0.96),
		Color(0.68, 0.62, 0.94),
		Color(0.76, 0.68, 0.92),
		Color(0.54, 0.82, 0.88),
		Color(0.84, 0.76, 0.96),
	]
	# Ring around all 3 pools + spring head
	for ps in pool_specs:
		for k in range(32):
			var ang: float = TAU * float(k) / 32.0 + rng.randf_range(-0.12, 0.12)
			var pt2: Vector2 = _pool_edge_point(ps, ang, rng.randf_range(1.24, 1.48))
			if not _valid_ground_flora(pt2, 1.35, 2.6, 1.18, 1.6):
				continue
			var gy: float = sample_island_y(pt2.x, pt2.y)
			if gy < 0.55:
				continue
			var sc: float = rng.randf_range(0.82, 1.38)
			var c: Color = hydra_palette[rng.randi() % hydra_palette.size()]
			hydra_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.20), sc)), Vector3(pt2.x, gy - 0.05, pt2.y)))
			hydra_cols.append(Color(c.r, c.g, c.b, rng.randf()))
	# Extra hydrangea pockets near spring head, brook banks & shaded pines
	for hc_row in [[Vector2(-732.0, 344.0), 7.5, 22], [Vector2(-686.0, 372.0), 7.5, 20], [Vector2(-684.0, 418.0), 8.5, 24], [Vector2(-650.0, 330.0), 7.0, 18], [Vector2(-728.0, 165.0), 14.0, 14]]:
		var hc2: Vector2 = hc_row[0]
		var hr: float = float(hc_row[1])
		var want: int = int(hc_row[2])
		for _m in range(want * 3):
			var a: float = rng.randf_range(0.0, TAU)
			var pt2: Vector2 = hc2 + Vector2(cos(a), sin(a)) * sqrt(rng.randf()) * hr
			if not _valid_ground_flora(pt2, 1.4, 2.6, 1.18, 1.7):
				continue
			var gy: float = sample_island_y(pt2.x, pt2.y)
			if gy < 0.60:
				continue
			var sc: float = rng.randf_range(0.80, 1.32)
			var c: Color = hydra_palette[rng.randi() % hydra_palette.size()]
			hydra_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.15), sc)), Vector3(pt2.x, gy - 0.05, pt2.y)))
			hydra_cols.append(Color(c.r, c.g, c.b, rng.randf()))
			want -= 1
			if want <= 0:
				break

	# C. Swaying Golden-Green Coastal Pampas / Miscanthus Reeds (shoreline fringe + pool edges + North shore)
	var reed_palette := [
		Color(0.92, 0.84, 0.62),
		Color(0.84, 0.82, 0.56),
		Color(0.96, 0.90, 0.72),
		Color(0.78, 0.80, 0.50),
	]
	# SE & E coastal fringe (shore_r in [0.83, 0.94])
	for _k in range(620):
		if reed_xfs.size() >= 250:
			break
		var wx: float = rng.randf_range(-752.0, -628.0)
		var wz: float = rng.randf_range(312.0, 480.0)
		var pt2 := Vector2(wx, wz)
		var sr: float = _shore_radius_frac(wx, wz)
		var near_pool_edge: bool = _min_pool_norm_dist(pt2) >= 1.16 and _min_pool_norm_dist(pt2) <= 1.36
		var near_shore: bool = sr >= 0.82 and sr <= 0.94
		if not (near_shore or near_pool_edge):
			continue
		if not _valid_ground_flora(pt2, 1.35, 2.4, 1.16, 1.5):
			continue
		var gy: float = sample_island_y(wx, wz)
		if gy < 0.30:
			continue
		var sc: float = rng.randf_range(0.82, 1.42)
		var c: Color = reed_palette[rng.randi() % reed_palette.size()]
		reed_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.90, 1.32), sc)), Vector3(wx, gy - 0.05, wz)))
		reed_cols.append(Color(c.r, c.g, c.b, rng.randf()))
	# North flank coastal reeds
	for _k in range(220):
		if reed_xfs.size() >= 330:
			break
		var wx: float = rng.randf_range(-805.0, -655.0)
		var wz: float = rng.randf_range(105.0, 210.0)
		var pt2 := Vector2(wx, wz)
		var sr: float = _shore_radius_frac(wx, wz)
		if sr < 0.72 or sr > 0.93 or not _is_clear_of_s2_cliff(wx, wz):
			continue
		var gy: float = sample_island_y(wx, wz)
		if gy < 0.35:
			continue
		var sc: float = rng.randf_range(0.85, 1.35)
		var c: Color = reed_palette[rng.randi() % reed_palette.size()]
		reed_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc, sc)), Vector3(wx, gy - 0.05, wz)))
		reed_cols.append(Color(c.r, c.g, c.b, rng.randf()))

	# D. Low Natural Ferns & Coastal Shrubs (anchoring boulders, pool banks, trail borders & North flank)
	for _k in range(540):
		if fern_xfs.size() >= 260:
			break
		var is_north: bool = (_k >= 440)
		var wx: float = rng.randf_range(-802.0, -660.0) if is_north else rng.randf_range(-752.0, -634.0)
		var wz: float = rng.randf_range(112.0, 210.0) if is_north else rng.randf_range(324.0, 468.0)
		var pt2 := Vector2(wx, wz)
		if not _valid_ground_flora(pt2, 1.35, 2.4, 1.16, 1.5):
			continue
		var gy: float = sample_island_y(wx, wz)
		if gy < 0.55:
			continue
		var sc: float = rng.randf_range(0.75, 1.35)
		fern_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.25), sc)), Vector3(wx, gy - 0.04, wz)))
		fern_cols.append(Color(rng.randf_range(0.82, 1.12), rng.randf_range(0.88, 1.12), rng.randf_range(0.80, 1.05), rng.randf()))

	stats["flower_instances"] = flower_xfs.size() + hydra_xfs.size() + reed_xfs.size() + fern_xfs.size()

	var flower_mat := _make_foliage_sway_mat(0.055, 0.82, true)
	var hydra_mat := _make_foliage_sway_mat(0.040, 0.84, true)
	var reed_mat := _make_foliage_sway_mat(0.165, 0.86, true)
	var fern_mat := _make_foliage_sway_mat(0.060, 0.88, true)

	_spawn_mmi("FairyParkCherryFlowers", _make_flower_cluster_mesh(), flower_mat, flower_xfs, flower_cols, 420.0, false)
	_spawn_mmi("FairyParkHydrangeas", _make_hydrangea_mound_mesh(), hydra_mat, hydra_xfs, hydra_cols, 460.0, false)
	_spawn_mmi("FairyParkPampasReeds", _make_pampas_reed_mesh(), reed_mat, reed_xfs, reed_cols, 440.0, false)
	_spawn_mmi("FairyParkFerns", _make_fern_shrub_mesh(), fern_mat, fern_xfs, fern_cols, 420.0, false)


func _valid_ground_flora(pt2: Vector2, min_trail: float, min_struct: float, min_pool_nd: float, min_brook: float) -> bool:
	if not _inside_land(pt2.x, pt2.y, 0.94):
		return false
	if not _is_clear_of_s2_cliff(pt2.x, pt2.y):
		return false
	if _min_pool_norm_dist(pt2) < min_pool_nd:
		return false
	if _min_polyline_dist_2d(pt2, _brook_2d) < min_brook:
		return false
	if _min_polyline_dist_2d(pt2, _trail_2d) < min_trail:
		return false
	if _min_polyline_dist_2d(pt2, _avoid_structs) < min_struct:
		return false
	for rinfo in _ramp_zones:
		var near_r: Vector2 = Geometry2D.get_closest_point_to_segment(pt2, rinfo["a2"], rinfo["b2"])
		if pt2.distance_to(near_r) < float(rinfo["hw"]) + 1.2:
			return false
	for hz in _headland_zones:
		if pt2.distance_to(hz["c2"]) < float(hz["r"]) - 0.8:
			return false
	return true


func _spawn_mmi(node_name: String, mesh: ArrayMesh, mat: Material, xfs: Array[Transform3D], cols: Array[Color], vis_end: float, cast_sh: bool) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_custom_data(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.visibility_range_end = vis_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tag_restyle_done(mmi)
	add_child(mmi)


# ==============================================================================
# Procedural Organic Botanical Meshes (Zero Blocky Boxes / Zero Plain Spheres)
# ==============================================================================

func _make_pine_trunk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark_dark := Color(0.26, 0.19, 0.14, 0.0)
	var bark_mid := Color(0.36, 0.26, 0.19, 0.0)
	var bark_top := Color(0.42, 0.30, 0.22, 0.0)
	# Sweeping wind-bent coastal black pine trunk (sinks 0.65m underground for zero slope gap!)
	var spine: Array[Vector3] = [
		Vector3(0.0, -0.65, 0.0),
		Vector3(0.05, 0.45, 0.04),
		Vector3(0.28, 1.75, 0.12),
		Vector3(0.72, 3.15, 0.20),
		Vector3(1.18, 4.45, 0.24),
		Vector3(1.42, 5.45, 0.18),
	]
	var radii: Array[float] = [0.44, 0.32, 0.26, 0.21, 0.15, 0.08]
	_st_add_tube(st, spine, radii, [bark_dark, bark_dark, bark_mid, bark_mid, bark_top, bark_top], 7)
	# 3 sculpted windswept lateral pine limbs
	_st_add_tube(st, [Vector3(0.52, 2.55, 0.16), Vector3(1.65, 2.85, 0.68), Vector3(2.55, 2.95, 1.05)], [0.15, 0.10, 0.05], [bark_mid, bark_top, bark_top], 5)
	_st_add_tube(st, [Vector3(0.88, 3.55, 0.22), Vector3(-0.35, 3.92, -0.78), Vector3(-1.25, 4.08, -1.28)], [0.14, 0.09, 0.05], [bark_mid, bark_top, bark_top], 5)
	_st_add_tube(st, [Vector3(1.18, 4.40, 0.22), Vector3(2.20, 4.65, -0.58), Vector3(2.95, 4.78, -0.95)], [0.11, 0.08, 0.04], [bark_top, bark_top, bark_top], 5)
	st.generate_normals()
	return st.commit()


func _make_pine_crown_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 5 flattened organic layered cloud-pine needle pads (迎风苍松多层云片树冠)
	var pads := [
		[Vector3(2.45, 3.08, 1.02), Vector3(1.75, 0.62, 1.42)],
		[Vector3(-1.15, 4.18, -1.18), Vector3(1.68, 0.58, 1.38)],
		[Vector3(2.80, 4.86, -0.88), Vector3(1.52, 0.54, 1.28)],
		[Vector3(1.38, 5.62, 0.22), Vector3(2.05, 0.78, 1.72)],
		[Vector3(0.72, 4.92, 0.55), Vector3(1.35, 0.52, 1.20)],
	]
	for pd in pads:
		_st_add_canopy_pad(st, pd[0], pd[1], Color(0.11, 0.24, 0.14, 1.0), Color(0.24, 0.42, 0.22, 1.0))
	st.generate_normals()
	return st.commit()


func _make_cherry_trunk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b0 := Color(0.24, 0.16, 0.15, 0.0)
	var b1 := Color(0.32, 0.21, 0.19, 0.0)
	_st_add_tube(st, [Vector3(0.0, -0.60, 0.0), Vector3(0.06, 0.60, -0.05), Vector3(0.18, 1.85, -0.08), Vector3(0.32, 2.85, 0.0)], [0.36, 0.24, 0.20, 0.13], [b0, b0, b1, b1], 7)
	# Forked gracefully spreading cherry branches
	_st_add_tube(st, [Vector3(0.18, 1.85, -0.08), Vector3(1.15, 2.95, 0.65), Vector3(1.85, 3.45, 1.05)], [0.14, 0.09, 0.05], [b1, b1, b1], 5)
	_st_add_tube(st, [Vector3(0.18, 1.90, -0.08), Vector3(-0.92, 2.85, 0.55), Vector3(-1.60, 3.32, 0.92)], [0.13, 0.08, 0.05], [b1, b1, b1], 5)
	_st_add_tube(st, [Vector3(0.28, 2.40, -0.04), Vector3(-0.35, 3.45, -0.95), Vector3(-0.78, 3.92, -1.45)], [0.12, 0.08, 0.04], [b1, b1, b1], 5)
	st.generate_normals()
	return st.commit()


func _make_cherry_crown_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var puffs := [
		[Vector3(0.25, 4.05, 0.02), Vector3(1.95, 1.15, 1.82)],
		[Vector3(1.75, 3.55, 0.98), Vector3(1.48, 0.92, 1.38)],
		[Vector3(-1.45, 3.42, 0.85), Vector3(1.45, 0.88, 1.35)],
		[Vector3(-0.72, 3.95, -1.32), Vector3(1.42, 0.90, 1.32)],
		[Vector3(0.85, 3.78, -0.82), Vector3(1.25, 0.82, 1.22)],
	]
	for pf in puffs:
		_st_add_canopy_pad(st, pf[0], pf[1], Color(0.84, 0.54, 0.66, 1.0), Color(0.99, 0.84, 0.89, 1.0))
	st.generate_normals()
	return st.commit()


func _make_flower_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_c := Color(0.20, 0.40, 0.17, 0.0)
	var stem_c := Color(0.24, 0.44, 0.19, 0.0)
	var petal_c := Color(1.0, 1.0, 1.0, 1.0)
	# Basal green leaf rosette (6 angled leaves)
	for i in range(6):
		var a: float = TAU * float(i) / 6.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var s := Vector3(-sin(a), 0.0, cos(a))
		var p0 := Vector3(0.0, 0.04, 0.0)
		var p1 := d * 0.24 + s * 0.09 + Vector3(0.0, 0.14, 0.0)
		var p2 := d * 0.44 + Vector3(0.0, 0.09, 0.0)
		var p3 := d * 0.24 - s * 0.09 + Vector3(0.0, 0.14, 0.0)
		_st_tri_col(st, p0, p1, p2, leaf_c, leaf_c, stem_c)
		_st_tri_col(st, p0, p2, p3, leaf_c, stem_c, leaf_c)
	# 5 blooming flower heads at varied heights
	var heads: Array[Vector3] = [
		Vector3(0.0, 0.44, 0.0),
		Vector3(0.24, 0.36, 0.14),
		Vector3(-0.22, 0.38, 0.18),
		Vector3(0.14, 0.34, -0.24),
		Vector3(-0.20, 0.32, -0.18),
	]
	for h: Vector3 in heads:
		# Delicate stem
		_st_tri_col(st, Vector3(h.x * 0.25, 0.0, h.z * 0.25), h + Vector3(0.025, -0.02, 0.0), h + Vector3(-0.025, -0.02, 0.0), stem_c, stem_c, stem_c)
		# 5-petal blossom cup
		for k in range(5):
			var pa: float = TAU * float(k) / 5.0
			var pa2: float = TAU * float(k + 1) / 5.0
			var r_pet: float = 0.135
			var v1: Vector3 = h + Vector3(cos(pa) * r_pet, 0.035, sin(pa) * r_pet)
			var v2: Vector3 = h + Vector3(cos(pa2) * r_pet, 0.035, sin(pa2) * r_pet)
			_st_tri_col(st, h, v1, v2, Color(0.98, 0.90, 0.62, 0.0), petal_c, petal_c)
	st.generate_normals()
	return st.commit()


func _make_hydrangea_mound_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Lush deep-green broad-leaf bush base (alpha=0 -> stays deep green!)
	_st_add_canopy_pad(st, Vector3(0.0, 0.26, 0.0), Vector3(0.76, 0.34, 0.72), Color(0.12, 0.27, 0.14, 0.0), Color(0.22, 0.40, 0.19, 0.0))
	# 6 rounded hydrangea blossom domes peeking above leaves (alpha=1 -> takes per-instance lavender/sky-blue tint!)
	var domes := [
		[Vector3(0.0, 0.64, 0.0), Vector3(0.32, 0.26, 0.32)],
		[Vector3(0.34, 0.50, 0.22), Vector3(0.27, 0.23, 0.27)],
		[Vector3(-0.34, 0.52, 0.18), Vector3(0.28, 0.23, 0.28)],
		[Vector3(0.24, 0.48, -0.32), Vector3(0.26, 0.22, 0.26)],
		[Vector3(-0.26, 0.46, -0.28), Vector3(0.26, 0.22, 0.26)],
		[Vector3(0.02, 0.44, 0.40), Vector3(0.24, 0.20, 0.24)],
	]
	for dm in domes:
		_st_add_canopy_pad(st, dm[0], dm[1], Color(0.72, 0.72, 0.78, 1.0), Color(1.0, 1.0, 1.0, 1.0))
	st.generate_normals()
	return st.commit()


func _make_pampas_reed_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_g := Color(0.18, 0.34, 0.15, 0.0)
	var mid_g := Color(0.34, 0.46, 0.20, 0.0)
	var tip_gold := Color(0.86, 0.82, 0.56, 1.0)
	var plume_c := Color(1.0, 0.98, 0.90, 1.0)
	# 9 arching coastal miscanthus grass blades
	for i in range(9):
		var a: float = TAU * float(i) / 9.0 + 0.15
		var d := Vector3(cos(a), 0.0, sin(a))
		var s := Vector3(-sin(a), 0.0, cos(a)) * 0.055
		var h_blade: float = 0.95 + 0.32 * sin(float(i) * 2.3)
		var lean: float = 0.42 + 0.22 * cos(float(i) * 1.7)
		var b0 := d * 0.08
		var m0 := d * (lean * 0.55) + Vector3(0.0, h_blade * 0.64, 0.0)
		var t0 := d * lean + Vector3(0.0, h_blade, 0.0)
		_st_tri_col(st, b0 - s, b0 + s, m0 + s * 0.7, base_g, base_g, mid_g)
		_st_tri_col(st, b0 - s, m0 + s * 0.7, m0 - s * 0.7, base_g, mid_g, mid_g)
		_st_tri_col(st, m0 - s * 0.7, m0 + s * 0.7, t0, mid_g, mid_g, tip_gold)
	# 3 tall feathery golden-cream pampas plumes
	for j in range(3):
		var a2: float = TAU * float(j) / 3.0 + 0.5
		var d2 := Vector3(cos(a2), 0.0, sin(a2))
		var s2 := Vector3(-sin(a2), 0.0, cos(a2)) * 0.09
		var stalk_h: float = 1.48 + float(j) * 0.14
		var p_base := d2 * 0.05
		var p_mid := d2 * 0.22 + Vector3(0.0, stalk_h * 0.68, 0.0)
		var p_top := d2 * 0.38 + Vector3(0.0, stalk_h, 0.0)
		_st_tri_col(st, p_base - s2 * 0.35, p_base + s2 * 0.35, p_mid, base_g, base_g, mid_g)
		# Crossed fluffy plume planes
		_st_tri_col(st, p_mid - s2 * 0.4, p_mid + s2, p_top, tip_gold, plume_c, plume_c)
		_st_tri_col(st, p_mid - s2, p_mid + s2 * 0.4, p_top, plume_c, tip_gold, plume_c)
		var s2b := d2 * 0.09
		_st_tri_col(st, p_mid - s2b, p_mid + s2b, p_top, plume_c, plume_c, plume_c)
	st.generate_normals()
	return st.commit()


func _make_fern_shrub_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark_f := Color(0.14, 0.29, 0.14, 1.0)
	var tip_f := Color(0.28, 0.47, 0.21, 1.0)
	for i in range(8):
		var a: float = TAU * float(i) / 8.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var s := Vector3(-sin(a), 0.0, cos(a)) * 0.14
		var reach: float = 0.62 if (i % 2 == 0) else 0.48
		var arch_h: float = 0.36 if (i % 2 == 0) else 0.28
		var p0 := Vector3(0.0, 0.03, 0.0)
		var pm := d * (reach * 0.55) + Vector3(0.0, arch_h, 0.0)
		var pt := d * reach + Vector3(0.0, arch_h * 0.45, 0.0)
		_st_tri_col(st, p0, pm + s, pm - s, dark_f, tip_f, tip_f)
		_st_tri_col(st, pm - s, pm + s, pt, tip_f, tip_f, tip_f)
	st.generate_normals()
	return st.commit()


func _st_tri_col(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	st.set_color(ca); st.add_vertex(a)
	st.set_color(cb); st.add_vertex(b)
	st.set_color(cc); st.add_vertex(c)


func _st_add_tube(st: SurfaceTool, pts: Array[Vector3], radii: Array[float], cols: Array[Color], segs: int) -> void:
	for k in range(pts.size() - 1):
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[k + 1]
		var dir: Vector3 = (b - a).normalized()
		if dir.length_squared() < 0.01:
			continue
		var ref: Vector3 = Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.92 else Vector3.UP
		var u: Vector3 = ref.cross(dir).normalized()
		var v: Vector3 = dir.cross(u).normalized()
		var r0: float = radii[k]
		var r1: float = radii[k + 1]
		var c0: Color = cols[k]
		var c1: Color = cols[k + 1]
		for i in range(segs):
			var a0: float = TAU * float(i) / float(segs)
			var a1: float = TAU * float(i + 1) / float(segs)
			var d0: Vector3 = u * cos(a0) + v * sin(a0)
			var d1: Vector3 = u * cos(a1) + v * sin(a1)
			var p00: Vector3 = a + d0 * r0
			var p01: Vector3 = a + d1 * r0
			var p10: Vector3 = b + d0 * r1
			var p11: Vector3 = b + d1 * r1
			_st_tri_col(st, p00, p11, p01, c0, c1, c0)
			_st_tri_col(st, p00, p10, p11, c0, c1, c1)


func _st_add_canopy_pad(st: SurfaceTool, center: Vector3, rad: Vector3, c_bot: Color, c_top: Color) -> void:
	var rings: int = 4
	var segs: int = 8
	var grid: Array = []
	for r in range(rings + 1):
		var phi: float = lerpf(-PI * 0.44, PI * 0.46, float(r) / float(rings))
		var ring_pts: Array[Vector3] = []
		var ring_cols: Array[Color] = []
		var up_t: float = clampf((sin(phi) + 1.0) * 0.5, 0.0, 1.0)
		for s in range(segs):
			var th: float = TAU * float(s) / float(segs)
			var wob: float = 1.0 + 0.12 * sin(th * 3.0 + float(r) * 1.1) + 0.07 * cos(th * 5.0)
			var vx: float = cos(phi) * cos(th) * rad.x * wob
			var vy: float = sin(phi) * rad.y * (0.72 if sin(phi) < 0.0 else 1.08)
			var vz: float = cos(phi) * sin(th) * rad.z * wob
			ring_pts.append(center + Vector3(vx, vy, vz))
			ring_cols.append(c_bot.lerp(c_top, pow(up_t, 0.85)))
		grid.append([ring_pts, ring_cols])
	for r in range(rings):
		var p_lo: Array[Vector3] = grid[r][0]
		var c_lo: Array[Color] = grid[r][1]
		var p_hi: Array[Vector3] = grid[r + 1][0]
		var c_hi: Array[Color] = grid[r + 1][1]
		for s in range(segs):
			var ns: int = (s + 1) % segs
			_st_tri_col(st, p_lo[s], p_lo[ns], p_hi[ns], c_lo[s], c_lo[ns], c_hi[ns])
			_st_tri_col(st, p_lo[s], p_hi[ns], p_hi[s], c_lo[s], c_hi[ns], c_hi[s])


# ==============================================================================
# Consolidated Mesh Commits & Custom Natural Shaders (ZERO `return` in fragment!)
# ==============================================================================

func _commit_rock_and_trail_mesh() -> void:
	var mats := {
		"travertine": _make_rock_mat(Color(0.68, 0.65, 0.55), Color(0.80, 0.77, 0.67), Color(0.24, 0.37, 0.19), 0.52, 0.84, false),
		"moss_rock":  _make_rock_mat(Color(0.33, 0.35, 0.33), Color(0.49, 0.50, 0.46), Color(0.18, 0.32, 0.15), 0.68, 0.90, false),
		"pool_bed":   _make_rock_mat(Color(0.50, 0.58, 0.52), Color(0.66, 0.72, 0.64), Color(0.42, 0.56, 0.48), 0.12, 0.72, false),
		"basalt":     _make_rock_mat(Color(0.17, 0.19, 0.21), Color(0.32, 0.34, 0.35), Color(0.21, 0.31, 0.18), 0.38, 0.82, true),
		"flagstone":  _make_rock_mat(Color(0.42, 0.46, 0.47), Color(0.57, 0.60, 0.58), Color(0.22, 0.34, 0.18), 0.18, 0.82, false),
		"gravel":     _make_rock_mat(Color(0.46, 0.45, 0.39), Color(0.58, 0.56, 0.48), Color(0.28, 0.38, 0.22), 0.20, 0.94, false),
	}
	var mi := MeshInstance3D.new()
	mi.name = "FairyParkRockAndTrailMesh"
	mi.mesh = _rock_lib.build(mats)
	mi.visibility_range_end = 680.0
	_tag_restyle_done(mi)
	add_child(mi)


func _commit_water_mesh() -> void:
	var combined := ArrayMesh.new()
	var mats: Array[Material] = [_make_pool_water_mat(), _make_cascade_water_mat(), _make_foam_ring_mat()]
	var tools: Array[SurfaceTool] = [_water_st_pool, _water_st_cascade, _water_st_foam]
	for idx in range(tools.size()):
		var st: SurfaceTool = tools[idx]
		st.index()
		var tmp: ArrayMesh = st.commit()
		if tmp != null and tmp.get_surface_count() > 0:
			var s_idx: int = combined.get_surface_count()
			combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tmp.surface_get_arrays(0))
			combined.surface_set_material(s_idx, mats[idx])
	var mi := MeshInstance3D.new()
	mi.name = "FairyParkWaterMesh"
	mi.mesh = combined
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 620.0
	_tag_restyle_done(mi)
	add_child(mi)


func _make_rock_mat(dark_c: Color, light_c: Color, moss_c: Color, moss_amt: float, rough: float, coastal_wet: bool) -> ShaderMaterial:
	var sh := Shader.new()
	# Strictly ZERO `return` inside fragment()!
	sh.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform vec3 dark_col : source_color = vec3(0.32, 0.34, 0.32);
uniform vec3 light_col : source_color = vec3(0.52, 0.53, 0.48);
uniform vec3 moss_col : source_color = vec3(0.20, 0.34, 0.16);
uniform float moss_strength = 0.50;
uniform float base_rough = 0.86;
uniform float coastal_wet_flag = 0.0;
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 v_wp;
varying vec3 v_wn;

float h31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = h31(i);
	float n100 = h31(i + vec3(1.0, 0.0, 0.0));
	float n010 = h31(i + vec3(0.0, 1.0, 0.0));
	float n110 = h31(i + vec3(1.0, 1.0, 0.0));
	float n001 = h31(i + vec3(0.0, 0.0, 1.0));
	float n101 = h31(i + vec3(1.0, 0.0, 1.0));
	float n011 = h31(i + vec3(0.0, 1.0, 1.0));
	float n111 = h31(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
	           mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 authored_vn = normalize((VIEW_MATRIX * vec4(v_wn, 0.0)).xyz);
	if (dot(NORMAL, authored_vn) < 0.0) {
		NORMAL = -NORMAL;
	}
	vec3 wn = normalize(v_wn);
	float broad = n3(v_wp * 0.38);
	float fine = n3(v_wp * 2.6);
	float strata = sin(v_wp.y * 3.1 + broad * 4.2) * 0.5 + 0.5;
	vec3 col = mix(dark_col, light_col, clamp(broad * 0.55 + strata * 0.28 + fine * 0.22, 0.0, 1.0));
	float moss_mask = smoothstep(0.54, 0.86, wn.y) * smoothstep(0.36, 0.74, n3(v_wp * 0.65 + vec3(4.1, 0.0, 2.7))) * moss_strength;
	col = mix(col, moss_col * (0.86 + 0.24 * fine), moss_mask);

	float wet_band = coastal_wet_flag * (1.0 - smoothstep(-0.35, 0.85, v_wp.y));
	col *= mix(1.0, 0.62, wet_band);
	col = mix(col, col * vec3(1.08, 0.94, 0.84), sunset_factor * 0.30);
	col *= mix(1.0, 0.42, night_factor);
	col *= mix(1.0, 0.76, rain_factor);

	ALBEDO = col;
	ROUGHNESS = mix(mix(base_rough, 0.22, wet_band), 0.26, rain_factor * 0.75);
	SPECULAR = mix(mix(0.20, 0.54, wet_band), 0.52, rain_factor);
	METALLIC = 0.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("dark_col", dark_c)
	mat.set_shader_parameter("light_col", light_c)
	mat.set_shader_parameter("moss_col", moss_c)
	mat.set_shader_parameter("moss_strength", moss_amt)
	mat.set_shader_parameter("base_rough", rough)
	mat.set_shader_parameter("coastal_wet_flag", 1.0 if coastal_wet else 0.0)
	return MCTex.register_mat(mat)


func _make_pool_water_mat() -> ShaderMaterial:
	var sh := Shader.new()
	# Strictly ZERO `return` inside fragment()!
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;

uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 v_wp;
varying vec3 v_wn;
varying vec4 v_col;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_col = COLOR;
	VERTEX.y += (sin(v_wp.x * 1.45 + TIME * 1.5) + cos(v_wp.z * 1.85 - TIME * 1.25)) * 0.012;
}

void fragment() {
	vec2 p = v_wp.xz;
	float w1 = sin(dot(p, vec2(1.42, 0.88)) + TIME * 1.85);
	float w2 = cos(dot(p, vec2(-0.96, 1.72)) - TIME * 1.45);
	float w3 = sin(dot(p, vec2(2.65, -2.15)) + TIME * 2.35);
	float rip = w1 * 0.45 + w2 * 0.35 + w3 * 0.20;

	vec3 rwn = normalize(vec3(v_wn.x + (w1 * 0.055 + w3 * 0.035), v_wn.y, v_wn.z + (w2 * 0.055 - w3 * 0.030)));
	vec3 view_n = normalize((VIEW_MATRIX * vec4(rwn, 0.0)).xyz);
	NORMAL = view_n;

	float edge = clamp(v_col.r, 0.0, 1.0);
	// Turquoise-jade travertine spring depth gradient
	vec3 deep_teal = vec3(0.10, 0.47, 0.52);
	vec3 mid_turq = vec3(0.20, 0.64, 0.64);
	vec3 shallow_jade = vec3(0.42, 0.78, 0.74);
	vec3 base_c = mix(deep_teal, mid_turq, smoothstep(0.10, 0.62, edge));
	base_c = mix(base_c, shallow_jade, smoothstep(0.55, 0.96, edge));

	// Soft animated shore foam ribbon along natural rock rims
	float foam_wave = edge + rip * 0.095 + sin(p.x * 2.2 - p.y * 1.9 + TIME * 1.6) * 0.04;
	float shore_foam = smoothstep(0.76, 0.96, foam_wave) * 0.62;
	float sparkle = smoothstep(0.72, 0.96, rip * 0.5 + 0.5) * 0.16;

	float ndv = clamp(dot(view_n, VIEW), 0.0, 1.0);
	float fres = clamp(pow(1.0 - ndv, 3.8) * 0.55, 0.0, 0.52);
	vec3 sky_c = mix(vec3(0.62, 0.80, 0.88), vec3(0.84, 0.58, 0.44), sunset_factor);
	sky_c = mix(sky_c, vec3(0.10, 0.17, 0.28), night_factor);

	vec3 col = mix(base_c, vec3(0.88, 0.96, 0.96), shore_foam) + vec3(0.25, 0.34, 0.34) * sparkle;
	col *= mix(1.0, 0.42, night_factor) * mix(1.0, 0.82, rain_factor);

	ALBEDO = col;
	EMISSION = sky_c * fres * 0.26 * (1.0 - night_factor * 0.55);
	ALPHA = clamp(mix(0.74, 0.44, edge) + fres * 0.16 + shore_foam * 0.35, 0.38, 0.92);
	ROUGHNESS = mix(0.14, 0.05, fres);
	SPECULAR = mix(0.44, 0.76, fres);
	METALLIC = clamp(fres * 0.18, 0.0, 0.20);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return MCTex.register_mat(mat)


func _make_cascade_water_mat() -> ShaderMaterial:
	var sh := Shader.new()
	# Strictly ZERO `return` inside fragment()!
	sh.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;

uniform float night_factor = 0.0;
uniform float sunset_factor = 0.0;
uniform float rain_factor = 0.0;

void fragment() {
	float flow_v = UV.y * 5.2 - TIME * 2.55;
	float streak = sin(UV.x * 24.0 + sin(flow_v * 3.1) * 1.6) * 0.5 + 0.5;
	float surge = sin(flow_v * 7.2 + sin(UV.x * 13.0) * 1.4) * 0.5 + 0.5;
	float froth = smoothstep(0.32, 0.82, streak * 0.62 + surge * 0.52);
	float edge_fade = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);

	vec3 col = mix(vec3(0.32, 0.74, 0.76), vec3(0.92, 0.98, 0.99), froth * 0.78 + 0.12);
	col = mix(col, col * vec3(1.06, 0.95, 0.88), sunset_factor * 0.25);
	col *= mix(1.0, 0.48, night_factor) * mix(1.0, 0.86, rain_factor);

	ALBEDO = col;
	EMISSION = vec3(0.14, 0.24, 0.26) * froth * (1.0 - night_factor * 0.45);
	ALPHA = clamp((0.58 + 0.34 * froth) * (0.35 + 0.65 * edge_fade), 0.28, 0.92);
	ROUGHNESS = 0.18;
	SPECULAR = 0.58;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return MCTex.register_mat(mat)


func _make_foam_ring_mat() -> ShaderMaterial:
	var sh := Shader.new()
	# Strictly ZERO `return` inside fragment()!
	sh.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;

uniform float night_factor = 0.0;
uniform float sunset_factor = 0.0;

void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d) * 2.0;
	float ang = atan(d.y, d.x);
	float ring1 = sin(r * 15.0 - TIME * 4.2 + sin(ang * 5.0) * 0.65) * 0.5 + 0.5;
	float ring2 = sin(r * 9.0 - TIME * 2.8 - cos(ang * 3.0) * 0.5) * 0.5 + 0.5;
	float core = smoothstep(0.98, 0.12, r);
	float lace = smoothstep(0.36, 0.86, ring1 * 0.6 + ring2 * 0.5 + (1.0 - r) * 0.35);

	vec3 col = mix(vec3(0.56, 0.86, 0.88), vec3(0.95, 0.99, 1.0), lace);
	col = mix(col, col * vec3(1.06, 0.94, 0.86), sunset_factor * 0.22);
	col *= mix(1.0, 0.48, night_factor);

	ALBEDO = col;
	ALPHA = clamp(core * (0.28 + 0.58 * lace), 0.0, 0.82);
	ROUGHNESS = 0.28;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return MCTex.register_mat(mat)


func _make_foliage_sway_mat(sway_amp: float, rough: float, double_sided: bool, backlight_amt: float = 0.28) -> ShaderMaterial:
	var sh := Shader.new()
	# Strictly ZERO `return` inside fragment()! Uses INSTANCE_CUSTOM for per-instance color tint & wind phase.
	var cull_mode_str: String = "cull_disabled" if double_sided else "cull_back"
	sh.code = """
shader_type spatial;
render_mode %s, diffuse_lambert, specular_schlick_ggx;

uniform float sway_strength = 0.08;
uniform float base_rough = 0.84;
uniform float backlight_strength = 0.28;
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec4 v_col;
varying vec4 v_inst;
varying vec3 v_wn;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_col = COLOR;
	v_inst = INSTANCE_CUSTOM;
	v_wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float h_w = pow(clamp(VERTEX.y * 0.65, 0.0, 2.2), 1.45);
	float ph = INSTANCE_CUSTOM.a * 6.28318 + wp.x * 0.22 + wp.z * 0.18;
	float gust = sin(TIME * 2.05 + ph) * 0.68 + cos(TIME * 1.35 - ph * 0.7) * 0.32;
	VERTEX.x += gust * sway_strength * h_w;
	VERTEX.z += sin(TIME * 1.65 + ph * 1.15) * sway_strength * 0.62 * h_w;
}

void fragment() {
	vec3 authored_vn = normalize((VIEW_MATRIX * vec4(v_wn, 0.0)).xyz);
	if (dot(NORMAL, authored_vn) < 0.0) {
		NORMAL = -NORMAL;
	}
	vec3 tint = mix(vec3(1.0), max(v_inst.rgb, vec3(0.25)), clamp(v_col.a, 0.0, 1.0));
	vec3 col = v_col.rgb * tint;
	float top_lift = clamp(v_wn.y * 0.5 + 0.5, 0.0, 1.0);
	col *= mix(0.84, 1.12, top_lift);
	col = mix(col, col * vec3(1.10, 0.94, 0.84), sunset_factor * 0.30);
	col *= mix(1.0, 0.44, night_factor);
	col *= mix(1.0, 0.80, rain_factor);

	ALBEDO = col;
	ROUGHNESS = mix(base_rough, 0.34, rain_factor * 0.72);
	SPECULAR = mix(0.14, 0.42, rain_factor);
	METALLIC = 0.0;
	BACKLIGHT = col * backlight_strength * (1.0 - night_factor * 0.72);
}
""" % cull_mode_str
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("sway_strength", sway_amp)
	mat.set_shader_parameter("base_rough", rough)
	mat.set_shader_parameter("backlight_strength", backlight_amt)
	return MCTex.register_mat(mat)


# ==============================================================================
# Collision & Restyle Protection Helpers
# ==============================================================================

func _add_concave_collider(faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	_solids.add_child(cs)


func _add_box_collider(xf: Transform3D, sz: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = sz
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	_solids.add_child(cs)


func _tag_restyle_done(node: Node) -> void:
	node.set_meta("b3_mi_done", true)
	node.set_meta("b4_done", true)
	node.set_meta("_batch2_sky_done", true)
