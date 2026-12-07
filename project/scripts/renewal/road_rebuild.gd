extends Node
## P3 道路重建 mesh + UV + 路缘
##
## 原版路面 31 个 mesh 都没有 UV，`path_axis` 是材质级 uniform —— 一个 cell 里
## 几十条路共用一个方向值，斜街上的砖缝直接横着走。这是数据结构缺失，
## 只调 shader 参数救不回来。
##
## 这里按 `bay_layout.roads` 的 480 条折线重新挤出路面：UV 的 u 沿路走、
## v 横跨路，砖缝天然垂直于路；路缘、中心磨损、近水湿痕全部按 v 做。
## 按 id 前缀分三组材质（石板 / 方砖 / 碎石土径），3 个 draw call。
##
## 本轮为可见路面补匹配承托，并复查顶点和边线接缝。
## 开关：--road=0

const SHADER_PATH := "res://shaders/road_paving.gdshader"
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")

const STEP := 1.5
## 横向顶点位置（-1 左缘 .. +1 右缘）。外缘接顺滑下斜路肩裙边，防止悬空。
const LATERAL := [-1.0, -0.93, -0.86, -0.45, 0.0, 0.45, 0.86, 0.93, 1.0]
const LIFT := 0.048
const BRIDGE_LIFT := 0.036
const EDGE_DROP := 0.42
const MAX_EDGE_DROP := 24.00
const BRIDGE_DECK_THICK := 0.56
const EDGE_BATTER := 0.14
const U_SCALE := 1.56
const MIN_WIDTH := 0.1
const SEA_Y := -2.4
const CHERRY_REPAIRS := [Vector2i(32,50)]
const PLACES_PATH := "res://data/creative_places110.json"
const BUILDINGS_PATH := "res://data/renewal/buildings_0170.json"
const B01_PLAZA_JSON := "res://data/renewal/b01_plaza.json"
const SEAM_BUDGET_USEC := 900
const SNAP_BG_BUDGET_USEC := 900
const SUPPORT_CHUNK_SIZE := 36.0
const SNAP_CACHE_PATH := "res://data/renewal/road_snap_cache_v10.res"
const SNAP_CACHE_VERSION := 14
const LAYOUT_CACHE_PATH := "res://data/renewal/road_layout_cache_v10.res"
const GEOM_CACHE_PATH := "res://data/renewal/road_geom_cache_v10.res"
const GEOM_NEAR_CACHE_PATH := "res://data/renewal/road_geom_near_v10.res"
const GEOM_FAR_CACHE_PATH := "res://data/renewal/road_geom_far_v10.res"
const DEMOLISHED_BUILDING_IDS := {
	"H14": true, "BAKERY": true, "LISTENING_WEST": true, "LISTENING_EAST": true,
	"THEME_EVERYDAY": true, "CRAFT": true, "H13": true, "THEME_WAITING": true,
	"THEME_FROST": true, "THEME_BLOSSOM": true, "H10": true, "AZURE_VIEW": true,
	"CASTLE_PAPER": true, "CASTLE_CLOTH": true,
}
const ShallowRivers = preload("res://scripts/renewal/shallow_rivers.gd")
const EAST_MOUNTAIN_TURF_ZONE := Rect2(85.0, -355.0, 50.0, 50.0)
const AZURE_CLIFF_TURF_ZONE := Rect2(362.0, 102.0, 36.0, 36.0)
const Z09_CONTACT_ZONE := Rect2(344.0, 122.0, 9.0, 8.0)
const Z09_CONTACT_SCENE := "res://assets/world/stream_precision160/cell_0_0.scn"
const TURF_SURVEY_LAYER := 1 << 30
const FOREST_NORTH_APPROACH := Rect2(-79.0, 472.0, 8.0, 6.0)
const FOREST_SOUTH_APPROACH := Rect2(-61.0, 518.0, 7.0, 6.0)

const STATE_UNSNAPPED := 0
const STATE_PROVISIONAL := 1
const STATE_LOCKED := 2

var layer: Node
var world: Node
var enabled := true
var built := false
var _tris := 0
var _roads := 0
var polish_enabled := true
var depth_layout := {}
var groups: Array = []
var rebuilt_corridors: Array[Dictionary] = []
var snap_elapsed := 0.0
var snap_origin := Vector3.INF
var last_snap_samples := 0
var last_snap_max_gap := 0.0
var settle_resnap := false
var repaired_paths: Array[Array] = []
var _support_cells:Dictionary={}
var seam_repairs:Array[Vector3]=[]
var _seam_points:=PackedVector3Array()
var _seam_cursor:=0
var _seam_root:Node3D
var _seam_cells:Dictionary={}
var _seam_boxes:Dictionary={}
var _seam_positions:Dictionary={}
var _dirty_seam_cells:Dictionary={}
var _seam_seen_keys:Dictionary={}
var _seam_usec_total:=0
var _snap_usec_total:=0
var _perf_tick:=0
var _snap_repairs: Array[Dictionary] = []
var _seam_done_logged:=false
var _pending_supports: Array[Dictionary] = []
var _far_geom_loaded := false
var _cached_mats: Array[ShaderMaterial] = []
var _b01_cfg := {}
var _door_grid: Dictionary = {}
var _runs_meta: Array[Dictionary] = []
var _tracked_b01_edges: Dictionary = {}
var _junc_links_by_group: Array[Dictionary] = []
var _junc_deps_by_group: Array[Dictionary] = []
var _skirt_refs_by_group: Array[Dictionary] = []
var _ray_height_cache: Dictionary = {}
var _ray_cache_tick := 0
var _b01_forecourt_dirty := false
var _bake_mode := false
var _bake_layout := false
var _snap_baked := false
var _turf_survey: StaticBody3D
var _survey_area := Rect2()
var _river_segs: Array[Dictionary] = []
var _layout_key_active := ""

func setup(p_layer: Node) -> void:
	layer = p_layer
	world = layer.world
	_bake_layout = OS.get_cmdline_user_args().has("--bake-road-layout")
	for a in OS.get_cmdline_user_args():
		if a == "--road=0":
			enabled = false
		elif a == "--environment-polish=0":
			polish_enabled = false
		elif a == "--bake-road-snap":
			_bake_mode = true

func build() -> void:
	if not enabled or world == null or built:
		return
	var sh: Shader = load(SHADER_PATH)
	if sh == null:
		push_error("road shader missing")
		return
	var spec = world.get("spec")
	if typeof(spec) != TYPE_DICTIONARY:
		return
	var bay = (spec as Dictionary).get("bay_layout", {})
	if typeof(bay) != TYPE_DICTIONARY:
		return
	var roads = (bay as Dictionary).get("roads", [])
	if not (roads is Array):
		return

	# 三个材质组：0 石板 / 1 方砖 / 2 碎石土径
	var mats: Array[ShaderMaterial] = []
	var params := [
		{"base_col": Color(0.53, 0.50, 0.43), "brick_w": 2.0, "brick_h": 1.0, "seam_strength": 0.12, "is_gravel": 0.0},
		{"base_col": Color(0.50, 0.46, 0.39), "brick_w": 1.56, "brick_h": 0.78, "seam_strength": 0.12, "is_gravel": 0.0},
		{"base_col": Color(0.43, 0.38, 0.30), "brick_w": 1.0, "brick_h": 1.0, "seam_strength": 0.0, "is_gravel": 1.0},
	]
	for pr in params:
		var m := ShaderMaterial.new()
		m.shader = sh
		for k in (pr as Dictionary).keys():
			m.set_shader_parameter(str(k), (pr as Dictionary)[k])
		m.set_shader_parameter("wet_strength", 0.0)
		mats.append(m)

	var ordered: Array = (roads as Array).duplicate()
	_build_road_supports(ordered)
	var layout_key := _layout_cache_key(spec)
	_layout_key_active = layout_key
	var bake_geometry := OS.get_cmdline_user_args().has("--bake-road-geometry")
	if not _bake_mode and not _bake_layout and not bake_geometry and _try_load_geom_cache(layout_key, mats):
		return
	_build_river_segs(bay)
	_load_door_anchors(bay)
	var acc: Array = _read_layout_cache(layout_key) if not _bake_mode else []
	if acc.is_empty():
		acc = _build_layout(ordered, bay)
		if (_bake_layout or _bake_mode) and not layout_key.is_empty():
			_write_layout_cache(layout_key, acc)

	if not _bake_mode:
		_snap_baked = _apply_snap_cache(acc)
		if not _snap_baked:
			_apply_curb_profiles_to_groups(acc)
		if _runs_meta.size() == rebuilt_corridors.size():
			for r_idx in range(_runs_meta.size()):
				var rm := _runs_meta[r_idx]
				var rk := int(rm["kind"])
				var rbase := int(rm["base"])
				var rrows := int(rm["rows"])
				var mid_k := rrows / 2
				var gv: PackedVector3Array = acc[rk]["v"]
				var rpts: Array[Vector3] = rebuilt_corridors[r_idx]["points"]
				for ci in range(rpts.size()):
					rpts[ci].y = gv[rbase + ci * rrows + mid_k].y
	for i in range(3):
		_commit(acc[i], mats[i], i)

	groups = acc
	if layer != null and layer.world != null:
		layer.world.set_meta("rebuilt_road_corridors", rebuilt_corridors)
	_seam_root=Node3D.new();_seam_root.name="RoadVertexSeams";layer.world.add_child(_seam_root)
	_seam_seen_keys.clear()
	for g in groups:
		var gv: PackedVector3Array = g.v
		var rows := LATERAL.size()
		var mid_k := rows / 2
		var last_k := rows - 1
		if not _snap_baked:
			var v_idx := 0
			while v_idx + rows <= gv.size():
				for k in [0, mid_k, last_k]:
					_queue_seam_point(gv[v_idx + k])
				v_idx += rows
			var neighbors:Dictionary={};var edges:Dictionary={};var ids:PackedInt32Array=g.i
			for triangle in range(0,ids.size(),3):
				for pair in [[ids[triangle],ids[triangle+1]],[ids[triangle+1],ids[triangle+2]],[ids[triangle+2],ids[triangle]]]:
					var a:int=mini(pair[0],pair[1]);var b:int=maxi(pair[0],pair[1]);var key:=Vector2i(a,b)
					if edges.has(key):continue
					edges[key]=true
					if not neighbors.has(a):neighbors[a]=[]
					if not neighbors.has(b):neighbors[b]=[]
					neighbors[a].append(b);neighbors[b].append(a)
					var col_a: int = a % rows
					var col_b: int = b % rows
					if col_a == col_b and (col_a == 0 or col_a == mid_k or col_a == last_k):
						_queue_edge(gv[a],gv[b])
			g["neighbors"]=neighbors
		else:
			g["neighbors"]={}
	if _snap_baked:
		_seam_done_logged = true
	built = true
	if layer != null and layer.get("site_fixes") != null and layer.site_fixes.has_method("sync_forecourt_perimeter"):
		layer.site_fixes.call("sync_forecourt_perimeter", self)
	print("ROAD_REBUILT roads=%d tris=%d snap_cached=%s" % [_roads, _tris, str(_snap_baked)])
	if bake_geometry and _snap_baked:
		_save_geom_cache(layout_key)
	if _bake_mode:
		set_physics_process(false)
		call_deferred("_run_road_snap_bake")

func _build_layout(ordered: Array, bay: Dictionary) -> Array:
	# 累积三组几何
	var acc := []
	for i in range(3):
		acc.append({
			"v": PackedVector3Array(),
			"source": PackedVector3Array(),
			"ground": PackedFloat32Array(),
			"floor_hit": PackedFloat32Array(),
			"bridges": PackedByteArray(),
			"offsets": PackedFloat32Array(),
			"locked": PackedByteArray(),
			"snapped": PackedByteArray(),
			"curb_offsets": PackedFloat32Array(),
			"uv": PackedVector2Array(),
			"uv2": PackedVector2Array(),
			"c": PackedColorArray(),
			"i": PackedInt32Array(),
			"skirt_parent": PackedInt32Array(),
			"skirt_offset": PackedVector3Array(),
			"skirt_out": PackedVector3Array(),
			"skirt_uv": PackedVector2Array(),
			"skirt_uv2": PackedVector2Array(),
			"skirt_c": PackedColorArray(),
			"skirt_i": PackedInt32Array(),
		})

	if polish_enabled:
		ordered.sort_custom(func(a,b):return str(a.get("id",""))<str(b.get("id","")))
		depth_layout = preload("res://scripts/renewal/road_depth.gd").assign(ordered)
		print("ROAD_JUNCTION roads=%d overlaps=%d layers=%d max_lift=%.4fm" % [depth_layout.roads,depth_layout.edges,depth_layout.max_rank+1,depth_layout.max_lift_m])

	var exclusions: Array[Dictionary] = _load_exclusions(bay)
	var prepared: Array[Dictionary] = []
	rebuilt_corridors.clear()
	_runs_meta.clear()
	_tracked_b01_edges.clear()
	_junc_links_by_group = [{}, {}, {}]
	_junc_deps_by_group = [{}, {}, {}]
	_skirt_refs_by_group = [{}, {}, {}]
	var uid := 0

	for r in ordered:
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var rd := r as Dictionary
		var w := float(rd.get("width", 0.0))
		if w < MIN_WIDTH:
			continue
		var pts_var: Variant = rd.get("points", [])
		if not (pts_var is Array) or (pts_var as Array).size() < 2:
			continue
		var raw: Array[Vector3] = []
		for p in (pts_var as Array):
			if p is Array and (p as Array).size() >= 3:
				var pa := p as Array
				raw.append(Vector3(float(pa[0]), float(pa[1]), float(pa[2])))
		if raw.size() < 2:
			continue
		var rid := str(rd.get("id", ""))
		# Curved and stepped ground needs a shorter chord through these routes.
		var step := 0.75 if rid in ["east_mountain", "landscape150_azure_cliff_000", "landscape150_azure_cliff_001"] else STEP
		var line := _resample(raw, step)
		if line.size() < 2:
			continue
		var kind := _kind_of(rid)
		var is_bridge := bool(rd.get("bridge", false))
		var rank := 0
		if polish_enabled:
			var ranks_dict: Dictionary = depth_layout.get("ranks", {})
			rank = int(ranks_dict.get(rid, 0))
		var runs: Array[Dictionary] = []
		if is_bridge:
			# The estuary bridge uses the surveyed deck elevation in the bay layout.
			if rid == "mouth_bridge":
				for i in range(line.size()):
					line[i].y += float(bay.get("sea_y", SEA_Y))
			runs.append({"points": line, "start_lock": false, "start_y": 0.0, "end_lock": false, "end_y": 0.0})
		else:
			runs = _clip_polyline_by_exclusions(line, exclusions)
		for run in runs:
			var sub_pts: Array[Vector3] = run["points"]
			if sub_pts.size() < 2:
				continue
			var prep: Dictionary = _prepare_road_run(uid, rid, kind, w, rank, is_bridge, run)
			prepared.append(prep)
			uid += 1
			_roads += 1

	_harmonize_junctions(prepared)

	var c_rows := LATERAL.size()
	var c_mid := c_rows / 2
	for prep in prepared:
		var p_pts: Array[Vector3] = prep["points"]
		var p_vy: PackedFloat32Array = prep["vy"]
		var c_pts: Array[Vector3] = []
		c_pts.resize(p_pts.size())
		for ci in range(p_pts.size()):
			var cp := p_pts[ci]
			c_pts[ci] = Vector3(cp.x, p_vy[ci * c_rows + c_mid], cp.z)
		rebuilt_corridors.append({
			"id": prep["id"],
			"kind": prep["kind"],
			"width": prep["width"],
			"bridge": prep["bridge"],
			"points": c_pts,
		})
		_emit_prepared(prep, acc[int(prep["kind"])])

	_build_runtime_junction_links(acc)
	_compute_curb_profiles(acc)
	return acc


func _layout_cache_key(spec: Dictionary) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([spec, polish_enabled, Engine.get_version_info()["hex"]]))
	var inputs := [get_script().resource_path, "res://scripts/renewal/road_depth.gd",
		"res://scripts/renewal/shallow_rivers.gd", PLACES_PATH, BUILDINGS_PATH, B01_PLAZA_JSON]
	inputs.append("res://scripts/world_layout.gd")
	inputs.append("res://scripts/terrain_height.gd")
	for path in inputs:
		var input_hash := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"
		digest.update(input_hash.to_utf8_buffer())
	return digest.finish().hex_encode()


func _read_layout_cache(key: String) -> Array:
	if key.is_empty() or _bake_layout or not ResourceLoader.exists(LAYOUT_CACHE_PATH):
		return []
	var cache := ResourceLoader.load(LAYOUT_CACHE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	if cache == null or cache.get_meta("layout_key", "") != key:
		return []
	var data: Dictionary = cache.get_meta("road_layout", {})
	if not data.has("groups") or data["groups"].size() != 3:
		return []
	# Binary resources restore nested arrays as untyped arrays.
	var corridors: Array = data["corridors"]
	for corridor: Dictionary in corridors:
		var points: Array[Vector3] = []
		points.assign(corridor["points"])
		corridor["points"] = points
	depth_layout = data["depth_layout"]
	_roads = int(data["roads"])
	rebuilt_corridors.assign(corridors)
	_runs_meta.assign(data["runs"])
	_tracked_b01_edges = data["b01_edges"]
	_junc_links_by_group.assign(data["junctions"])
	_junc_deps_by_group.assign(data["dependencies"])
	_skirt_refs_by_group.assign(data["skirts"])
	for group: Dictionary in data["groups"]:
		_tris += (group["i"] as PackedInt32Array).size() / 3
	print("ROAD_LAYOUT_CACHE loaded")
	return data["groups"]


func _write_layout_cache(key: String, acc: Array) -> void:
	var cache := Resource.new()
	cache.set_meta("layout_key", key)
	cache.set_meta("road_layout", {
		"groups": acc, "depth_layout": depth_layout, "roads": _roads,
		"corridors": rebuilt_corridors, "runs": _runs_meta, "b01_edges": _tracked_b01_edges,
		"junctions": _junc_links_by_group, "dependencies": _junc_deps_by_group, "skirts": _skirt_refs_by_group,
	})
	var status := ResourceSaver.save(cache, LAYOUT_CACHE_PATH, ResourceSaver.FLAG_COMPRESS)
	if status == OK:
		print("ROAD_LAYOUT_CACHE baked")
	else:
		push_warning("Road layout cache could not be saved: %s" % error_string(status))


func get_rebuilt_corridors() -> Array[Dictionary]:
	return rebuilt_corridors


func _queue_seam_point(p: Vector3) -> void:
	var key := Vector2i(roundi(p.x * 1.25), roundi(p.z * 1.25))
	if _seam_seen_keys.has(key):
		return
	_seam_seen_keys[key] = true
	_seam_points.append(p)

func _queue_edge(a:Vector3,b:Vector3)->void:
	var steps:=maxi(2,ceili(a.distance_to(b) * 0.8))
	for i in range(1,steps):
		_queue_seam_point(a.lerp(b,float(i)/steps))

func _kind_of(id: String) -> int:
	if id.begins_with("coast_") or id.begins_with("vehicle_"):
		return 0
	if id.begins_with("landscape150_"):
		return 2
	return 1

func _load_b01_plaza_cfg() -> Dictionary:
	if not _b01_cfg.is_empty():
		return _b01_cfg
	if FileAccess.file_exists(B01_PLAZA_JSON):
		var f := FileAccess.open(B01_PLAZA_JSON, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				_b01_cfg = parsed as Dictionary
				return _b01_cfg
	_b01_cfg = {
		"y_veranda": 3.700,
		"y_bridge_east": 3.742,
		"y_vehicle_pad": 3.670,
		"portico": {"min_x": 266.8, "max_x": 293.8, "min_z": 241.5, "max_z": 248.8},
		"canal_bridge": {"min_x": 258.5, "max_x": 279.1, "min_z": 248.4, "max_z": 254.6, "target_y": 3.770, "target_y_west": 3.802, "target_y_east": 3.748},
		"bridge_sill": {"min_x": 278.7, "max_x": 280.4, "min_z": 248.55, "max_z": 254.4},
		"east_trench_deck": {"min_x": 293.3, "max_x": 302.5, "min_z": 236.5, "max_z": 252.2},
		"b01_vehicle_pad": {"min_x": 294.75, "max_x": 305.6, "min_z": 243.45, "max_z": 248.3, "y": 3.670},
	}
	return _b01_cfg

func _register_door_anchor(px: float, py: float, pz: float) -> void:
	var ck := Vector2i(floori(px / 24.0), floori(pz / 24.0))
	if not _door_grid.has(ck):
		_door_grid[ck] = []
	(_door_grid[ck] as Array).append({"x": px, "z": pz, "floor_y": py})

func _load_door_anchors(_bay: Dictionary) -> void:
	_door_grid.clear()
	if FileAccess.file_exists(PLACES_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLACES_PATH))
		var places: Array = parsed as Array if parsed is Array else ((parsed as Dictionary).get("places", []) if parsed is Dictionary else [])
		for item in places:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var pl := item as Dictionary
			var pid := str(pl.get("id", "")).to_upper()
			if pid == "B01" or pid == "B01_UPPER" or DEMOLISHED_BUILDING_IDS.has(pid) or "ARCH" in pid or "GATE" in pid or "BRIDGE" in pid:
				continue
			var dv: Variant = pl.get("door", [])
			if dv is Array and (dv as Array).size() >= 3:
				var da := dv as Array
				_register_door_anchor(float(da[0]), float(da[1]), float(da[2]))
	if FileAccess.file_exists(BUILDINGS_PATH):
		var parsed_b: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILDINGS_PATH))
		if parsed_b is Dictionary:
			var blist: Variant = (parsed_b as Dictionary).get("buildings", [])
			if blist is Array:
				for item in (blist as Array):
					if typeof(item) != TYPE_DICTIONARY:
						continue
					var bd := item as Dictionary
					var bid := str(bd.get("id", "")).to_upper()
					if bid == "B01" or bid == "B01_UPPER" or DEMOLISHED_BUILDING_IDS.has(bid):
						continue
					var dv: Variant = bd.get("door", [])
					if dv is Array and (dv as Array).size() >= 3:
						var da := dv as Array
						_register_door_anchor(float(da[0]), float(da[1]), float(da[2]))

func _load_exclusions(bay: Dictionary) -> Array[Dictionary]:
	var rects: Array[Dictionary] = []
	var cfg := _load_b01_plaza_cfg()
	var po: Dictionary = cfg.get("portico", {})
	var cb: Dictionary = cfg.get("canal_bridge", {})
	var bs: Dictionary = cfg.get("bridge_sill", {})
	var tr: Dictionary = cfg.get("east_trench_deck", {})
	var vp: Dictionary = cfg.get("b01_vehicle_pad", {})
	# B01 portico veranda apron
	rects.append({
		"min_x": float(po.get("min_x", 266.80)) - 0.35, "max_x": float(po.get("max_x", 293.80)),
		"min_z": float(po.get("min_z", 241.50)) - 0.60, "max_z": float(po.get("max_z", 248.80)) + 0.25,
		"has_target_y": false, "target_y": 3.700,
		"has_end_split": false, "target_y_west": 3.700, "target_y_east": 3.700,
		"kind": "b01_apron",
	})
	# Canal wooden arched bridge west of spawn: preserve SB950 deck up to max_x=279.10
	rects.append({
		"min_x": float(cb.get("min_x", 258.50)), "max_x": float(cb.get("max_x", 279.10)),
		"min_z": 245.50, "max_z": 255.50,
		"has_target_y": false, "target_y": float(cb.get("target_y", 3.770)),
		"has_end_split": false, "target_y_west": float(cb.get("target_y_west", 3.802)), "target_y_east": float(cb.get("target_y_east", 3.748)),
		"kind": "canal_bridge",
	})
	# Stone bridge-head sill (owned by SiteFixes; terminates coast_west/starts coast_east cleanly at x=280.35)
	rects.append({
		"min_x": float(bs.get("min_x", 278.70)), "max_x": float(bs.get("max_x", 280.40)) - 0.05,
		"min_z": float(bs.get("min_z", 248.55)), "max_z": float(bs.get("max_z", 254.40)),
		"has_target_y": false, "target_y": 3.660,
		"has_end_split": false, "target_y_west": 3.742, "target_y_east": 3.640,
		"kind": "b01_bridge_sill",
	})
	# East River-Trench terrace connecting veranda/Campanile walk to vehicle pad without duplicating B01_annex_approach
	rects.append({
		"min_x": float(tr.get("min_x", 293.30)), "max_x": 296.40,
		"min_z": 241.50, "max_z": float(tr.get("max_z", 252.20)),
		"has_target_y": false, "target_y": 3.670,
		"has_end_split": false, "target_y_west": 3.700, "target_y_east": 3.670,
		"kind": "east_trench_deck",
	})
	# Scooter docks
	rects.append({
		"min_x": float(vp.get("min_x", 294.75)), "max_x": float(vp.get("max_x", 305.6)),
		"min_z": float(vp.get("min_z", 243.45)), "max_z": float(vp.get("max_z", 248.3)),
		"has_target_y": true, "target_y": float(vp.get("y", 3.670)),
		"has_end_split": false, "target_y_west": float(vp.get("y", 3.670)), "target_y_east": float(vp.get("y", 3.670)),
		"kind": "b01_vehicle_pad",
	})
	var pool_var: Variant = bay.get("play_pool", null)
	if pool_var is Dictionary and not (pool_var as Dictionary).is_empty():
		var pd := pool_var as Dictionary
		var pc: Array = pd.get("center", [])
		var ps: Array = pd.get("size", [])
		if pc.size() >= 3 and ps.size() >= 2:
			var px := float(pc[0])
			var pz := float(pc[2])
			var hx := float(ps[0]) * 0.5 + 0.35
			var hz := float(ps[1]) * 0.5 + 0.35
			rects.append({
				"min_x": px - hx, "max_x": px + hx,
				"min_z": pz - hz, "max_z": pz + hz,
				"has_target_y": false, "target_y": 0.0,
				"has_end_split": false, "target_y_west": 0.0, "target_y_east": 0.0,
				"kind": "play_pool",
			})
	var docks_var: Variant = bay.get("docks", [])
	if docks_var is Array:
		for d in (docks_var as Array):
			if d is Array and (d as Array).size() >= 3:
				var da := d as Array
				var dx := float(da[0])
				var dz := float(da[2])
				var gh := float(world.call("height_at", dx, dz))
				var is_spawn_dock := absf(dx - 300.0) < 2.0 and absf(dz - 246.0) < 2.0
				var ty := 3.665 if is_spawn_dock else (gh + 0.06)
				rects.append({
					"min_x": dx - 1.95, "max_x": dx + 1.95,
					"min_z": dz - 1.95, "max_z": dz + 1.95,
					"has_target_y": gh > SEA_Y or is_spawn_dock, "target_y": ty,
					"has_end_split": false, "target_y_west": ty, "target_y_east": ty,
					"kind": "dock",
				})
	# creative_places110 solid building footprints
	if FileAccess.file_exists(PLACES_PATH):
		var txt := FileAccess.get_file_as_string(PLACES_PATH)
		var parsed: Variant = JSON.parse_string(txt)
		var places: Array = []
		if parsed is Array:
			places = parsed as Array
		elif parsed is Dictionary and (parsed as Dictionary).has("places"):
			var pv: Variant = (parsed as Dictionary).get("places", [])
			if pv is Array:
				places = pv as Array
		for item in places:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var pl := item as Dictionary
			var pid := str(pl.get("id", "")).to_lower()
			if DEMOLISHED_BUILDING_IDS.has(pid.to_upper()) or "arch" in pid or "gate" in pid or "bridge" in pid or "court" in pid or "plaza" in pid:
				continue
			var ctr_var: Variant = pl.get("center", [])
			var sz_var: Variant = pl.get("size", [])
			if not (ctr_var is Array) or (ctr_var as Array).size() < 3:
				continue
			if not (sz_var is Array) or (sz_var as Array).size() < 2:
				continue
			var ctr := ctr_var as Array
			var sz_arr := sz_var as Array
			var cx := float(ctr[0])
			var cy := float(ctr[1])
			var cz := float(ctr[2])
			var sx := float(sz_arr[0])
			var sz := float(sz_arr[2]) if sz_arr.size() >= 3 else float(sz_arr[1])
			if sx < 2.5 or sz < 2.5:
				continue
			var gh := float(world.call("height_at", cx, cz))
			if absf(cy - gh) > 4.0:
				continue
			var hx := maxf(0.4, sx * 0.5 - 0.12)
			var hz := maxf(0.4, sz * 0.5 - 0.12)
			rects.append({
				"min_x": cx - hx, "max_x": cx + hx,
				"min_z": cz - hz, "max_z": cz + hz,
				"has_target_y": false, "target_y": 0.0,
				"has_end_split": false, "target_y_west": 0.0, "target_y_east": 0.0,
				"kind": "place",
			})
	# Exclude V7 Ancient Bazaar interior road ribbons (coast_west/western_cape connect at perimeter gates)
	rects.append({
		"min_x": -214.0, "max_x": 127.0,
		"min_z": 156.5, "max_z": 325.0,
		"has_target_y": false, "target_y": 0.0,
		"has_end_split": false, "target_y_west": 0.0, "target_y_east": 0.0,
		"kind": "ancient_bazaar_v7",
	})
	return rects

func _clip_segment_rect_t(p0: Vector3, p1: Vector3, rect: Dictionary) -> Vector2:
	var dx := p1.x - p0.x
	var dz := p1.z - p0.z
	var min_x := float(rect["min_x"])
	var max_x := float(rect["max_x"])
	var min_z := float(rect["min_z"])
	var max_z := float(rect["max_z"])
	var t0 := 0.0
	var t1 := 1.0
	var pairs := [
		[-dx, p0.x - min_x],
		[dx, max_x - p0.x],
		[-dz, p0.z - min_z],
		[dz, max_z - p0.z],
	]
	for pq in pairs:
		var pqa := pq as Array
		var pv := float(pqa[0])
		var qv := float(pqa[1])
		if absf(pv) < 1e-6:
			if qv < 0.0:
				return Vector2(-1.0, -1.0)
		else:
			var r := qv / pv
			if pv < 0.0:
				if r > t1:
					return Vector2(-1.0, -1.0)
				if r > t0:
					t0 = r
			else:
				if r < t0:
					return Vector2(-1.0, -1.0)
				if r < t1:
					t1 = r
	if t1 - t0 < 0.001:
		return Vector2(-1.0, -1.0)
	return Vector2(t0, t1)

func _clip_polyline_by_exclusions(line: Array[Vector3], rects: Array[Dictionary]) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	var cur_pts: Array[Vector3] = []
	var cur_start_lock := false
	var cur_start_y := 0.0
	var cur_end_lock := false
	var cur_end_y := 0.0

	for i in range(line.size() - 1):
		var p0 := line[i]
		var p1 := line[i + 1]
		var seg_len := Vector2(p1.x - p0.x, p1.z - p0.z).length()
		if seg_len < 0.001:
			continue
		var blocked: Array[Dictionary] = []
		for rect in rects:
			var hit := _clip_segment_rect_t(p0, p1, rect)
			if hit.x >= 0.0:
				var enter_y := float(rect["target_y"])
				var exit_y := enter_y
				if bool(rect.get("has_end_split", false)):
					var hit_enter_pt := p0.lerp(p1, hit.x)
					var hit_exit_pt := p0.lerp(p1, hit.y)
					var mid_x := (float(rect["min_x"]) + float(rect["max_x"])) * 0.5
					enter_y = float(rect["target_y_west"]) if hit_enter_pt.x < mid_x else float(rect["target_y_east"])
					exit_y = float(rect["target_y_west"]) if hit_exit_pt.x < mid_x else float(rect["target_y_east"])
				blocked.append({
					"a": hit.x, "b": hit.y,
					"has_y": bool(rect["has_target_y"]),
					"enter_y": enter_y, "exit_y": exit_y,
				})
		# Avoid non-bridge roads diving underwater
		var h0 := float(world.call("height_at", p0.x, p0.z))
		var h1 := float(world.call("height_at", p1.x, p1.z))
		var hm := float(world.call("height_at", (p0.x + p1.x) * 0.5, (p0.z + p1.z) * 0.5))
		if h0 < SEA_Y + 0.02 or h1 < SEA_Y + 0.02 or hm < SEA_Y + 0.02:
			var sub_n := maxi(2, ceili(seg_len * 2.0))
			var in_w := false
			var w_a := 0.0
			for s in range(sub_n + 1):
				var tf := float(s) / float(sub_n)
				var sp := p0.lerp(p1, tf)
				var sh := float(world.call("height_at", sp.x, sp.z))
				var wet := sh < SEA_Y + 0.02
				if wet and not in_w:
					in_w = true
					w_a = maxf(0.0, float(s - 0.5) / float(sub_n))
				elif not wet and in_w:
					in_w = false
					blocked.append({"a": w_a, "b": minf(1.0, float(s) / float(sub_n)), "has_y": false, "enter_y": 0.0, "exit_y": 0.0})
			if in_w:
				blocked.append({"a": w_a, "b": 1.0, "has_y": false, "enter_y": 0.0, "exit_y": 0.0})

		if blocked.is_empty():
			if cur_pts.is_empty():
				cur_pts.append(p0)
			cur_pts.append(p1)
			continue

		blocked.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["a"]) < float(y["a"]))
		var merged: Array[Dictionary] = []
		for b in blocked:
			if merged.is_empty() or float(b["a"]) > float(merged[-1]["b"]) + 0.001:
				merged.append(b.duplicate())
			else:
				if float(b["b"]) > float(merged[-1]["b"]):
					merged[-1]["b"] = float(b["b"])
					if bool(b["has_y"]):
						merged[-1]["has_y"] = true
						merged[-1]["exit_y"] = float(b["exit_y"])

		var cursor := 0.0
		for mb in merged:
			var ba := float(mb["a"])
			var bb := float(mb["b"])
			if ba > cursor + 0.002:
				var seg_a := p0.lerp(p1, cursor)
				var seg_b := p0.lerp(p1, ba)
				if cur_pts.is_empty():
					cur_pts.append(seg_a)
				elif cur_pts[-1].distance_to(seg_a) > 0.02:
					cur_pts.append(seg_a)
				cur_pts.append(seg_b)
			if ba < bb - 0.001:
				if cur_pts.size() >= 2:
					if bool(mb["has_y"]):
						cur_end_lock = true
						cur_end_y = float(mb["enter_y"])
					_append_trimmed_run(runs, cur_pts, cur_start_lock, cur_start_y, cur_end_lock, cur_end_y)
				cur_pts = []
				cur_start_lock = bool(mb["has_y"])
				cur_start_y = float(mb["exit_y"])
				cur_end_lock = false
				cur_end_y = 0.0
			cursor = maxf(cursor, bb)
		if cursor < 1.0 - 0.002:
			var tail_a := p0.lerp(p1, cursor)
			if cur_pts.is_empty():
				cur_pts.append(tail_a)
			elif cur_pts[-1].distance_to(tail_a) > 0.02:
				cur_pts.append(tail_a)
			cur_pts.append(p1)

	if cur_pts.size() >= 2:
		_append_trimmed_run(runs, cur_pts, cur_start_lock, cur_start_y, cur_end_lock, cur_end_y)
	return runs

func _append_trimmed_run(runs: Array[Dictionary], raw_pts: Array[Vector3], s_lock: bool, s_y: float, e_lock: bool, e_y: float) -> void:
	var pts: Array[Vector3] = []
	for p in raw_pts:
		if pts.is_empty() or Vector2(p.x - pts[-1].x, p.z - pts[-1].z).length() > 0.05:
			pts.append(p)
	if pts.size() < 2:
		return
	var total_len := 0.0
	for i in range(pts.size() - 1):
		total_len += Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
	if total_len < 1.05:
		return
	var dense: Array[Vector3] = [pts[0]]
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var d := Vector2(b.x - a.x, b.z - a.z).length()
		var nsub := maxi(1, ceili(d / STEP))
		for k in range(1, nsub + 1):
			dense.append(a.lerp(b, float(k) / float(nsub)))
	runs.append({
		"points": dense,
		"start_lock": s_lock,
		"start_y": s_y,
		"end_lock": e_lock,
		"end_y": e_y,
	})

func _prepare_road_run(uid: int, rid: String, kind: int, width: float, rank: int, is_bridge: bool, run: Dictionary) -> Dictionary:
	var line: Array[Vector3] = run["points"]
	var half := width * 0.5 + 0.15
	var n := line.size()
	var tangents: Array[Vector3] = []
	var sides: Array[Vector3] = []
	var y_left := PackedFloat32Array()
	var y_right := PackedFloat32Array()
	var ground_lat := PackedFloat32Array()
	var locked_pts := PackedByteArray()
	var dists := PackedFloat32Array()
	y_left.resize(n)
	y_right.resize(n)
	ground_lat.resize(n * LATERAL.size())
	locked_pts.resize(n)
	dists.resize(n)
	var acc_dist := 0.0
	var env_samples := [-1.0, -0.66, -0.33, 0.0, 0.33, 0.66, 1.0]

	for i in range(n):
		var c := line[i]
		if i > 0:
			acc_dist += Vector2(c.x - line[i - 1].x, c.z - line[i - 1].z).length()
		dists[i] = acc_dist
		var t := _tangent(i, line)
		var side := Vector3(t.z, 0.0, -t.x)
		tangents.append(t)
		sides.append(side)
		for k in range(LATERAL.size()):
			var lat_f := float(LATERAL[k])
			var p := c + side * (half * lat_f)
			ground_lat[i * LATERAL.size() + k] = float(world.call("height_at", p.x, p.z))
		if is_bridge:
			y_left[i] = c.y + BRIDGE_LIFT
			y_right[i] = c.y + BRIDGE_LIFT
			locked_pts[i] = 1
		else:
			var hc := float(world.call("height_at", c.x, c.z))
			var vh: Array[float] = []
			for s_v in env_samples:
				var sf := float(s_v)
				var sp := c + side * (half * sf)
				var h := float(world.call("height_at", sp.x, sp.z))
				if hc - h > 0.85:
					h = hc
				vh.append(h)
			var cross_d := clampf(vh[6] - vh[0], -0.45, 0.45)
			var protrude := 0.0
			for m in range(env_samples.size()):
				var sm_f := float(env_samples[m])
				var plane_h := hc + cross_d * 0.5 * sm_f
				protrude = maxf(protrude, vh[m] - plane_h)
			protrude = clampf(protrude, 0.0, 0.95)
			y_left[i] = hc - cross_d * 0.5 + protrude + LIFT
			y_right[i] = hc + cross_d * 0.5 + protrude + LIFT
			locked_pts[i] = 0

	if not is_bridge and n >= 3:
		var sm_l := y_left.duplicate()
		var sm_r := y_right.duplicate()
		for i in range(1, n - 1):
			var avg_l := y_left[i - 1] * 0.18 + y_left[i] * 0.64 + y_left[i + 1] * 0.18
			var avg_r := y_right[i - 1] * 0.18 + y_right[i] * 0.64 + y_right[i + 1] * 0.18
			if avg_l > y_left[i] and avg_l - y_left[i] < 0.22:
				sm_l[i] = avg_l
			if avg_r > y_right[i] and avg_r - y_right[i] < 0.22:
				sm_r[i] = avg_r
		y_left = sm_l
		y_right = sm_r

	var s_lock := bool(run.get("start_lock", false))
	var s_y := float(run.get("start_y", 0.0))
	var e_lock := bool(run.get("end_lock", false))
	var e_y := float(run.get("end_y", 0.0))
	if not is_bridge and (s_lock or e_lock):
		var total_d := dists[n - 1]
		var s_blend := minf(2.4, total_d * (0.45 if e_lock else 0.60))
		var e_blend := minf(2.4, total_d * (0.45 if s_lock else 0.60))
		for i in range(n):
			if s_lock and dists[i] <= s_blend and s_blend > 0.05:
				var u := 1.0 - (dists[i] / s_blend)
				var w_s := u * u * (3.0 - 2.0 * u)
				y_left[i] = lerpf(y_left[i], s_y, w_s)
				y_right[i] = lerpf(y_right[i], s_y, w_s)
				if w_s > 0.15:
					locked_pts[i] = 1
			var rem := total_d - dists[i]
			if e_lock and rem <= e_blend and e_blend > 0.05:
				var u2 := 1.0 - (rem / e_blend)
				var w_e := u2 * u2 * (3.0 - 2.0 * u2)
				y_left[i] = lerpf(y_left[i], e_y, w_e)
				y_right[i] = lerpf(y_right[i], e_y, w_e)
				if w_e > 0.15:
					locked_pts[i] = 1

	var vy := PackedFloat32Array()
	vy.resize(n * LATERAL.size())
	for i in range(n):
		for k in range(LATERAL.size()):
			var u: float = (float(LATERAL[k]) + 1.0) * 0.5
			vy[i * LATERAL.size() + k] = lerpf(y_left[i], y_right[i], u)

	return {
		"uid": uid,
		"id": rid,
		"kind": kind,
		"width": width,
		"half": half,
		"rank": rank,
		"bridge": is_bridge,
		"points": line,
		"tangents": tangents,
		"sides": sides,
		"y_left": y_left,
		"y_right": y_right,
		"vy": vy,
		"ground_lat": ground_lat,
		"locked_pts": locked_pts,
		"dists": dists,
		"start_lock": s_lock,
		"end_lock": e_lock,
	}

func _harmonize_junctions(prepared: Array[Dictionary]) -> void:
	if prepared.is_empty():
		return
	var grid: Dictionary = {}
	var cell_sz := 8.0
	for r_idx in range(prepared.size()):
		var rp: Dictionary = prepared[r_idx]
		if bool(rp["bridge"]):
			continue
		var pts: Array[Vector3] = rp["points"]
		var half := float(rp["half"])
		for s_idx in range(pts.size() - 1):
			var a := pts[s_idx]
			var b := pts[s_idx + 1]
			var min_x := floori((minf(a.x, b.x) - half - 2.5) / cell_sz)
			var max_x := floori((maxf(a.x, b.x) + half + 2.5) / cell_sz)
			var min_z := floori((minf(a.z, b.z) - half - 2.5) / cell_sz)
			var max_z := floori((maxf(a.z, b.z) + half + 2.5) / cell_sz)
			for cx in range(min_x, max_x + 1):
				for cz in range(min_z, max_z + 1):
					var ck := Vector2i(cx, cz)
					if not grid.has(ck):
						grid[ck] = []
					(grid[ck] as Array).append(Vector2i(r_idx, s_idx))

	# Each segment is indexed in every cell within its full blend distance.
	var rows := LATERAL.size()
	var updated_vy: Array[PackedFloat32Array] = []
	var updated_off: Array[PackedFloat32Array] = []
	for r_idx in range(prepared.size()):
		var rp: Dictionary = prepared[r_idx]
		var vy_copy: PackedFloat32Array = (rp["vy"] as PackedFloat32Array).duplicate()
		var off_copy := PackedFloat32Array()
		off_copy.resize(vy_copy.size())
		updated_vy.append(vy_copy)
		updated_off.append(off_copy)
		if bool(rp["bridge"]):
			continue
		var pts: Array[Vector3] = rp["points"]
		var sides: Array[Vector3] = rp["sides"]
		var half := float(rp["half"])
		var rid := str(rp["id"])
		var my_width := float(rp["width"])
		var my_rank := int(rp["rank"])

		for i in range(pts.size()):
			var c := pts[i]
			var side := sides[i]
			for k in range(rows):
				var lat_v := float(LATERAL[k])
				var v_pos := c + side * (half * lat_v)
				var p_xz := Vector2(v_pos.x, v_pos.z)
				var base_y := vy_copy[i * rows + k]
				var cell := Vector2i(floori(p_xz.x / cell_sz), floori(p_xz.y / cell_sz))
				var best_w := 0.0
				var target_junc_y := base_y
				var minor_drop := 0.0
				for pair in grid.get(cell, []):
					var p2i := pair as Vector2i
					var o_ridx := p2i.x
					var o_sidx := p2i.y
					if o_ridx == r_idx:
						continue
					var other: Dictionary = prepared[o_ridx]
					if str(other["id"]) == rid:
						continue
					var opts: Array[Vector3] = other["points"]
					var oa := Vector2(opts[o_sidx].x, opts[o_sidx].z)
					var ob := Vector2(opts[o_sidx + 1].x, opts[o_sidx + 1].z)
					var near := Geometry2D.get_closest_point_to_segment(p_xz, oa, ob)
					var ohalf := float(other["half"])
					var dist := p_xz.distance_to(near)
					if dist > ohalf + 2.2:
						continue
					var seg_l := oa.distance_to(ob)
					var frac := oa.distance_to(near) / maxf(0.01, seg_l)
					var o_sides: Array[Vector3] = other["sides"]
					var o_yl: PackedFloat32Array = other["y_left"]
					var o_yr: PackedFloat32Array = other["y_right"]
					var o_side := o_sides[o_sidx].lerp(o_sides[o_sidx + 1], frac).normalized()
					var delta_xz := p_xz - near
					var lat_u := clampf(delta_xz.dot(Vector2(o_side.x, o_side.z)) / maxf(0.2, ohalf), -1.0, 1.0)
					var ya := lerpf(o_yl[o_sidx], o_yr[o_sidx], (lat_u + 1.0) * 0.5)
					var yb := lerpf(o_yl[o_sidx + 1], o_yr[o_sidx + 1], (lat_u + 1.0) * 0.5)
					var other_y := lerpf(ya, yb, frac)
					if absf(other_y - base_y) > 0.75:
						continue
					var t_blend := clampf((ohalf + 2.2 - dist) / 2.35, 0.0, 1.0)
					var w_s := t_blend * t_blend * (3.0 - 2.0 * t_blend)
					if other_y > target_junc_y:
						target_junc_y = maxf(target_junc_y, other_y)
					best_w = maxf(best_w, w_s)
					var o_width := float(other["width"])
					var o_rank := int(other["rank"])
					var self_loses := false
					if absf(o_width - my_width) > 0.35:
						self_loses = o_width > my_width
					elif o_rank != my_rank:
						self_loses = o_rank > my_rank
					else:
						self_loses = str(other["id"]) > rid
					if self_loses:
						var t_inner := clampf((ohalf + 1.5 - dist) / 1.6, 0.0, 1.0)
						minor_drop = maxf(minor_drop, 0.0025 * (t_inner * t_inner * (3.0 - 2.0 * t_inner)))
				if best_w > 0.01:
					vy_copy[i * rows + k] = lerpf(base_y, target_junc_y, best_w) - minor_drop
					off_copy[i * rows + k] = -minor_drop
	for r_idx in range(prepared.size()):
		prepared[r_idx]["vy"] = updated_vy[r_idx]
		prepared[r_idx]["offsets"] = updated_off[r_idx]

func _emit_prepared(prep: Dictionary, g: Dictionary) -> void:
	var line: Array[Vector3] = prep["points"]
	var sides: Array[Vector3] = prep["sides"]
	var vy: PackedFloat32Array = prep["vy"]
	var prep_off: PackedFloat32Array = prep.get("offsets", PackedFloat32Array())
	var ground_lat: PackedFloat32Array = prep["ground_lat"]
	var locked_pts: PackedByteArray = prep["locked_pts"]
	var dists: PackedFloat32Array = prep["dists"]
	var half := float(prep["half"])
	var is_bridge := bool(prep["bridge"])
	var n := line.size()
	if n < 2:
		return

	var verts: PackedVector3Array = g["v"]
	var source: PackedVector3Array = g["source"]
	var ground: PackedFloat32Array = g["ground"]
	var floor_hit: PackedFloat32Array = g["floor_hit"]
	var bridges: PackedByteArray = g["bridges"]
	var offsets: PackedFloat32Array = g["offsets"]
	var locked: PackedByteArray = g["locked"]
	var snapped: PackedByteArray = g["snapped"]
	var curb_offsets: PackedFloat32Array = g["curb_offsets"]
	var uvs: PackedVector2Array = g["uv"]
	var uv2: PackedVector2Array = g["uv2"]
	var cols: PackedColorArray = g["c"]
	var idx: PackedInt32Array = g["i"]

	var base := verts.size()
	var rows := LATERAL.size()
	var has_off := prep_off.size() == n * rows
	for i in range(n):
		var c := line[i]
		var side := sides[i]
		var dist := dists[i]
		var is_locked := locked_pts[i]
		for k in range(rows):
			var lat: float = LATERAL[k]
			var p := c + side * (half * lat)
			var gy := ground_lat[i * rows + k]
			p.y = vy[i * rows + k]
			ground.append(gy)
			floor_hit.append(p.y)
			bridges.append(1 if is_bridge else 0)
			offsets.append(prep_off[i * rows + k] if has_off else 0.0)
			locked.append(is_locked)
			snapped.append(1 if is_locked != 0 else 0)
			curb_offsets.append(0.0)
			verts.append(p)
			source.append(p)
			uvs.append(Vector2(dist / U_SCALE, (lat + 1.0) * 0.5))
			uv2.append(Vector2(dist, (lat + 1.0) * half))
			cols.append(Color(1, 1, 1, clampf((p.y - (SEA_Y + 2.0)) / 26.0, 0, 1)))

	for i in range(n - 1):
		for k in range(rows - 1):
			var i0 := base + i * rows + k
			var i1 := i0 + 1
			var i2 := i0 + rows
			var i3 := i2 + 1
			idx.append_array([i0, i1, i2, i1, i3, i2])
	_tris += (n - 1) * (rows - 1) * 2
	g["v"] = verts
	g["source"] = source
	g["ground"] = ground
	g["floor_hit"] = floor_hit
	g["bridges"] = bridges
	g["offsets"] = offsets
	g["locked"] = locked
	g["snapped"] = snapped
	g["curb_offsets"] = curb_offsets
	g["uv"] = uvs
	g["uv2"] = uv2
	g["c"] = cols
	g["i"] = idx

	var r_kind := int(prep["kind"])
	_runs_meta.append({
		"id": str(prep["id"]),
		"kind": r_kind,
		"width": float(prep["width"]),
		"rank": int(prep["rank"]),
		"bridge": is_bridge,
		"half": half,
		"base": base,
		"n": n,
		"rows": rows,
	})
	for i in range(n):
		for k in range(rows):
			var vi := base + i * rows + k
			var vp := verts[vi]
			if vp.x >= 277.0 and vp.x <= 304.0 and vp.z >= 242.0 and vp.z <= 258.0:
				_tracked_b01_edges[Vector2i(r_kind, vi)] = true

	_emit_skirts_for_run(base, n, rows, half, dists, sides, line, ground_lat, verts, g, bool(prep["start_lock"]), bool(prep["end_lock"]), r_kind, is_bridge)

func _build_river_segs(bay: Dictionary) -> void:
	_river_segs.clear()
	var rivers: Variant = bay.get("rivers", [])
	if not (rivers is Array):
		return
	for rv in (rivers as Array):
		if not (rv is Dictionary):
			continue
		var r := rv as Dictionary
		var rid := str(r.get("id", ""))
		var w := ShallowRivers.expanded_river_width(rid, float(r.get("width", 6.0)))
		var half_r := w * 0.5 + 1.2
		var pts: Variant = r.get("points", [])
		if not (pts is Array):
			continue
		var arr := pts as Array
		for si in range(arr.size() - 1):
			var pa: Array = arr[si]
			var pb: Array = arr[si + 1]
			_river_segs.append({
				"a": Vector2(float(pa[0]), float(pa[2])),
				"b": Vector2(float(pb[0]), float(pb[2])),
				"half": half_r,
			})

func _is_over_river(px: float, pz: float) -> bool:
	var p2 := Vector2(px, pz)
	for seg in _river_segs:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var h: float = float(seg["half"])
		if px < minf(a.x, b.x) - h or px > maxf(a.x, b.x) + h:
			continue
		if pz < minf(a.y, b.y) - h or pz > maxf(a.y, b.y) + h:
			continue
		var near := Geometry2D.get_closest_point_to_segment(p2, a, b)
		if p2.distance_to(near) <= h:
			return true
	return false

func _emit_skirts_for_run(base: int, n: int, rows: int, half: float, dists: PackedFloat32Array, sides: Array[Vector3], line: Array[Vector3], ground_lat: PackedFloat32Array, verts: PackedVector3Array, g: Dictionary, s_lock: bool, e_lock: bool, kind: int = 0, is_bridge: bool = false) -> void:
	var sparent: PackedInt32Array = g["skirt_parent"]
	var soffset: PackedVector3Array = g["skirt_offset"]
	var sout: PackedVector3Array = g["skirt_out"]
	var suv: PackedVector2Array = g["skirt_uv"]
	var suv2: PackedVector2Array = g["skirt_uv2"]
	var scols: PackedColorArray = g["skirt_c"]
	var sidx: PackedInt32Array = g["skirt_i"]
	var sk_refs: Dictionary = _skirt_refs_by_group[kind] if kind >= 0 and kind < _skirt_refs_by_group.size() else {}

	var left_bot_s := PackedInt32Array()
	var right_bot_s := PackedInt32Array()
	var span_need_soffit := PackedByteArray()
	span_need_soffit.resize(n)

	for edge_side in [-1, 1]:
		var col_k := 0 if edge_side < 0 else (rows - 1)
		var out_sign := -1.0 if edge_side < 0 else 1.0
		var uv_top_y := 0.0 if edge_side < 0 else 1.0
		var uv_bot_y := -0.32 if edge_side < 0 else 1.32
		var start_s := sparent.size()
		for i in range(n):
			var p_idx := base + i * rows + col_k
			var pv := verts[p_idx]
			var out_dir := sides[i] * out_sign
			var outer_probe := pv + out_dir * EDGE_BATTER
			var outer_gh := float(world.call("height_at", outer_probe.x, outer_probe.z))
			var inner_gh := ground_lat[i * rows + col_k]
			var min_gh := minf(outer_gh, inner_gh)
			var over_r := _is_over_river(pv.x, pv.z)
			var drop := BRIDGE_DECK_THICK
			var batter := EDGE_BATTER
			if is_bridge or (over_r and (pv.y - min_gh) > 0.85):
				drop = minf(BRIDGE_DECK_THICK, maxf(0.30, (pv.y - min_gh) + 0.14)) if min_gh > SEA_Y and not over_r and (pv.y - min_gh) < BRIDGE_DECK_THICK else BRIDGE_DECK_THICK
				batter = 0.04
				span_need_soffit[i] = 1
			else:
				drop = clampf(maxf(EDGE_DROP, (pv.y - min_gh) + 0.32), EDGE_DROP, MAX_EDGE_DROP)
				if min_gh < SEA_Y:
					drop = clampf(maxf(EDGE_DROP, (pv.y - SEA_Y) + 0.42), EDGE_DROP, MAX_EDGE_DROP)
				if drop > 0.65:
					span_need_soffit[i] = 1
			var bot_off := Vector3(out_dir.x * batter, -drop, out_dir.z * batter)
			var col_val := Color(1, 1, 1, clampf((pv.y - (SEA_Y + 2.0)) / 26.0, 0, 1))
			sparent.append(p_idx)
			soffset.append(Vector3.ZERO)
			sout.append(out_dir)
			suv.append(Vector2(dists[i] / U_SCALE, uv_top_y))
			suv2.append(Vector2(dists[i], (1.0 + out_sign) * half))
			scols.append(col_val)
			var bot_s_idx := sparent.size()
			sk_refs[p_idx] = bot_s_idx
			sparent.append(p_idx)
			soffset.append(bot_off)
			sout.append(out_dir)
			suv.append(Vector2(dists[i] / U_SCALE, uv_bot_y))
			suv2.append(Vector2(dists[i], (1.0 + out_sign) * half + batter))
			scols.append(col_val)
			if edge_side < 0:
				left_bot_s.append(bot_s_idx)
			else:
				right_bot_s.append(bot_s_idx)
		for i in range(n - 1):
			var t0 := start_s + i * 2
			var b0 := t0 + 1
			var t1 := t0 + 2
			var b1 := t0 + 3
			if edge_side < 0:
				sidx.append_array([t0, t1, b0, b0, t1, b1])
			else:
				sidx.append_array([t0, b0, t1, b0, b1, t1])

	# Closed underside soffit slab for all bridges and elevated road spans (zero paper-thin look from below)
	if left_bot_s.size() == n and right_bot_s.size() == n:
		for i in range(n - 1):
			if span_need_soffit[i] == 0 and span_need_soffit[i + 1] == 0:
				continue
			var l0: int = left_bot_s[i]
			var r0: int = right_bot_s[i]
			var l1: int = left_bot_s[i + 1]
			var r1: int = right_bot_s[i + 1]
			sidx.append_array([l0, l1, r0, r0, l1, r1])

	var mid_col := rows / 2
	for end_v in [0, n - 1]:
		var end_i := int(end_v)
		var tan_end := _tangent(end_i, line)
		var out_end := -tan_end if end_i == 0 else tan_end
		var is_apron_end := s_lock if end_i == 0 else e_lock
		var push_dist := 0.03 if is_apron_end else 0.08
		var cap_drop := 0.14 if is_apron_end else 0.20
		var cap_start := sparent.size()
		for k in range(rows):
			var p_idx: int = base + end_i * rows + k
			var pv := verts[p_idx]
			var lat := float(LATERAL[k])
			var uv_y: float = (lat + 1.0) * 0.5
			var col_val := Color(1, 1, 1, clampf((pv.y - (SEA_Y + 2.0)) / 26.0, 0, 1))
			sparent.append(p_idx)
			soffset.append(Vector3.ZERO)
			sout.append(out_end)
			suv.append(Vector2(dists[end_i] / U_SCALE, uv_y))
			suv2.append(Vector2(dists[end_i], (lat + 1.0) * half))
			scols.append(col_val)
			sparent.append(p_idx)
			soffset.append(Vector3(out_end.x * push_dist, -cap_drop, out_end.z * push_dist))
			sout.append(out_end)
			suv.append(Vector2(dists[end_i] / U_SCALE, -0.25 if k < mid_col else 1.25))
			suv2.append(Vector2(dists[end_i], (lat + 1.0) * half))
			scols.append(col_val)
		for k in range(rows - 1):
			var t0 := cap_start + k * 2
			var b0 := t0 + 1
			var t1 := t0 + 2
			var b1 := t0 + 3
			if end_i == 0:
				sidx.append_array([t0, b0, t1, b0, b1, t1])
			else:
				sidx.append_array([t0, t1, b0, b0, t1, b1])
	g["skirt_parent"] = sparent
	g["skirt_offset"] = soffset
	g["skirt_out"] = sout
	g["skirt_uv"] = suv
	g["skirt_uv2"] = suv2
	g["skirt_c"] = scols
	g["skirt_i"] = sidx

func _build_runtime_junction_links(grps: Array = groups) -> void:
	if _runs_meta.is_empty() or grps.size() < 3:
		return
	var seg_grid: Dictionary = {}
	var cell_sz := 4.0
	for r_idx in range(_runs_meta.size()):
		var rm: Dictionary = _runs_meta[r_idx]
		var rk := int(rm["kind"])
		var base := int(rm["base"])
		var n := int(rm["n"])
		var rows := int(rm["rows"])
		var half := float(rm["half"])
		var gv: PackedVector3Array = grps[rk]["v"]
		var mid_k := rows / 2
		for s_idx in range(n - 1):
			var pa := gv[base + s_idx * rows + mid_k]
			var pb := gv[base + (s_idx + 1) * rows + mid_k]
			var min_x := floori((minf(pa.x, pb.x) - half - 2.0) / cell_sz)
			var max_x := floori((maxf(pa.x, pb.x) + half + 2.0) / cell_sz)
			var min_z := floori((minf(pa.z, pb.z) - half - 2.0) / cell_sz)
			var max_z := floori((maxf(pa.z, pb.z) + half + 2.0) / cell_sz)
			for cx in range(min_x, max_x + 1):
				for cz in range(min_z, max_z + 1):
					var ck := Vector2i(cx, cz)
					if not seg_grid.has(ck):
						seg_grid[ck] = []
					(seg_grid[ck] as Array).append(Vector2i(r_idx, s_idx))

	var candidates_by_cell: Dictionary = {}
	for r_idx in range(_runs_meta.size()):
		var rm: Dictionary = _runs_meta[r_idx]
		if bool(rm["bridge"]):
			continue
		var my_kind := int(rm["kind"])
		var my_base := int(rm["base"])
		var my_n := int(rm["n"])
		var my_rows := int(rm["rows"])
		var my_id := str(rm["id"])
		var my_w := float(rm["width"])
		var my_rank := int(rm["rank"])
		var my_verts: PackedVector3Array = grps[my_kind]["v"]
		var my_locked: PackedByteArray = grps[my_kind]["locked"]
		var links_dict: Dictionary = _junc_links_by_group[my_kind]

		for i in range(my_n):
			for k in range(my_rows):
				var v_idx := my_base + i * my_rows + k
				if v_idx < my_locked.size() and my_locked[v_idx] != 0:
					continue
				var vp := my_verts[v_idx]
				var p_xz := Vector2(vp.x, vp.z)
				var cell := Vector2i(floori(p_xz.x / cell_sz), floori(p_xz.y / cell_sz))
				var best_w := 0.0
				var best_link: Dictionary = {}
				for pair in _ordered_junction_candidates(seg_grid, candidates_by_cell, cell):
					var p2i := pair as Vector2i
					var o_ridx := p2i.x
					var o_sidx := p2i.y
					if o_ridx == r_idx:
						continue
					var om: Dictionary = _runs_meta[o_ridx]
					var o_id := str(om["id"])
					if o_id == my_id:
						continue
					var o_w := float(om["width"])
					var o_rank := int(om["rank"])
					var other_wins := false
					if absf(o_w - my_w) > 0.35:
						other_wins = o_w > my_w
					elif o_rank != my_rank:
						other_wins = o_rank > my_rank
					else:
						other_wins = o_id < my_id
					if not other_wins:
						continue
					var ok := int(om["kind"])
					var o_base := int(om["base"])
					var o_rows := int(om["rows"])
					var o_half := float(om["half"])
					var ogv: PackedVector3Array = grps[ok]["v"]
					var mid_col := o_rows / 2
					var va_mid := ogv[o_base + o_sidx * o_rows + mid_col]
					var vb_mid := ogv[o_base + (o_sidx + 1) * o_rows + mid_col]
					var oa := Vector2(va_mid.x, va_mid.z)
					var ob := Vector2(vb_mid.x, vb_mid.z)
					var near := Geometry2D.get_closest_point_to_segment(p_xz, oa, ob)
					var dist := p_xz.distance_to(near)
					if dist > o_half + 1.8:
						continue
					var seg_l := oa.distance_to(ob)
					var frac := clampf(oa.distance_to(near) / maxf(0.01, seg_l), 0.0, 1.0)
					var va0 := o_base + o_sidx * o_rows
					var va1 := va0 + o_rows - 1
					var vb0 := o_base + (o_sidx + 1) * o_rows
					var vb1 := vb0 + o_rows - 1
					var la0 := Vector2(ogv[va0].x, ogv[va0].z)
					var la1 := Vector2(ogv[va1].x, ogv[va1].z)
					var lb0 := Vector2(ogv[vb0].x, ogv[vb0].z)
					var lb1 := Vector2(ogv[vb1].x, ogv[vb1].z)
					var lat_vec := la0.lerp(lb0, frac).direction_to(la1.lerp(lb1, frac))
					var delta_xz := p_xz - near
					var t_lat := clampf(0.5 + delta_xz.dot(lat_vec) / maxf(0.4, 2.0 * o_half), 0.0, 1.0)
					var ya := lerpf(ogv[va0].y, ogv[va1].y, t_lat)
					var yb := lerpf(ogv[vb0].y, ogv[vb1].y, t_lat)
					var other_y := lerpf(ya, yb, frac)
					if absf(other_y - vp.y) > 0.75:
						continue
					var t_blend := clampf((o_half + 1.8 - dist) / 1.8, 0.0, 1.0)
					var w_s := t_blend * t_blend * (3.0 - 2.0 * t_blend)
					if w_s > best_w:
						best_w = w_s
						var inside_master := dist <= (o_half - 0.04)
						var t_inner := clampf((o_half + 0.04 - dist) / 0.16, 0.0, 1.0)
						var m_drop := 0.026 * t_inner * t_inner * (3.0 - 2.0 * t_inner)
						best_link = {
							"mg": ok,
							"va0": va0, "va1": va1,
							"vb0": vb0, "vb1": vb1,
							"frac": frac, "t_lat": t_lat,
							"w": w_s, "drop": m_drop,
							"inside": inside_master,
						}
				if not best_link.is_empty():
					links_dict[v_idx] = best_link
					var mk := int(best_link["mg"])
					var deps_dict: Dictionary = _junc_deps_by_group[mk]
					for m_vi in [int(best_link["va0"]), int(best_link["va1"]), int(best_link["vb0"]), int(best_link["vb1"])]:
						if not deps_dict.has(m_vi):
							deps_dict[m_vi] = []
						(deps_dict[m_vi] as Array).append(Vector2i(my_kind, v_idx))

func _ordered_junction_candidates(grid: Dictionary, cache: Dictionary, cell: Vector2i) -> Array:
	if cache.has(cell):
		return cache[cell]
	# A segment outside this cell cannot reach its vertices. Retain the old
	# traversal order for equal-weight links, once per cell.
	var local: Array = grid.get(cell, [])
	var candidates: Array = local
	if local.size() > 1:
		var remaining: Dictionary = {}
		for pair in local:
			remaining[pair] = true
		candidates = []
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for pair in grid.get(cell + Vector2i(dx, dz), []):
					if remaining.erase(pair):
						candidates.append(pair)
	cache[cell] = candidates
	return candidates


func sample_road_edge_y(x: float, z: float, road_ids: Array = []) -> float:
	if _runs_meta.is_empty() or groups.is_empty():
		return NAN
	var p := Vector2(x, z)
	var best_d2 := 64.0
	var best_y := NAN
	for rm in _runs_meta:
		var rid := str(rm["id"])
		if not road_ids.is_empty() and not (rid in road_ids):
			continue
		var rk := int(rm["kind"])
		if rk < 0 or rk >= groups.size():
			continue
		var verts: PackedVector3Array = groups[rk]["v"]
		var base := int(rm["base"])
		var n := int(rm["n"])
		var rows := int(rm["rows"])
		for col_k in [0, rows - 1]:
			for i in range(n - 1):
				var va := verts[base + i * rows + col_k]
				var vb := verts[base + (i + 1) * rows + col_k]
				if minf(va.x, vb.x) - 8.0 > x or maxf(va.x, vb.x) + 8.0 < x:
					continue
				if minf(va.z, vb.z) - 8.0 > z or maxf(va.z, vb.z) + 8.0 < z:
					continue
				var a2 := Vector2(va.x, va.z)
				var b2 := Vector2(vb.x, vb.z)
				var near := Geometry2D.get_closest_point_to_segment(p, a2, b2)
				var d2 := p.distance_squared_to(near)
				if d2 < best_d2:
					best_d2 = d2
					var seg_l := a2.distance_to(b2)
					var frac := clampf(a2.distance_to(near) / seg_l, 0.0, 1.0) if seg_l > 0.001 else 0.0
					best_y = lerpf(va.y, vb.y, frac)
	return best_y

func sample_road_north_edge(x: float, road_id: String = "coast_east") -> Dictionary:
	if _runs_meta.is_empty() or groups.is_empty():
		return {"hit": false}
	var best_err := 1e9
	var best_z := 1e9
	var best_y := 0.0
	var found := false
	for rm in _runs_meta:
		if str(rm["id"]) != road_id:
			continue
		var rk := int(rm["kind"])
		if rk < 0 or rk >= groups.size():
			continue
		var verts: PackedVector3Array = groups[rk]["v"]
		var base := int(rm["base"])
		var n := int(rm["n"])
		var rows := int(rm["rows"])
		if n < 2 or rows < 2:
			continue
		var z0_avg := 0.5 * (verts[base].z + verts[base + (n - 1) * rows].z)
		var z1_avg := 0.5 * (verts[base + rows - 1].z + verts[base + (n - 1) * rows + rows - 1].z)
		var north_col := 0 if z0_avg <= z1_avg else (rows - 1)
		var south_col := (rows - 1) if north_col == 0 else 0
		var segs: Array = []
		for i in range(n - 1):
			segs.append([verts[base + i * rows + north_col], verts[base + (i + 1) * rows + north_col]])
		segs.append([verts[base + north_col], verts[base + south_col]])
		for seg in segs:
			var va: Vector3 = seg[0]
			var vb: Vector3 = seg[1]
			var mnx := minf(va.x, vb.x)
			var mxx := maxf(va.x, vb.x)
			if x < mnx - 0.05 or x > mxx + 0.05:
				continue
			var dx := vb.x - va.x
			if absf(dx) < 0.001:
				continue
			var frac := clampf((x - va.x) / dx, 0.0, 1.0)
			var pt := va.lerp(vb, frac)
			var err := absf(pt.x - x)
			if err < best_err - 0.02 or (absf(err - best_err) <= 0.02 and pt.z < best_z):
				best_err = err
				best_z = pt.z
				best_y = pt.y
				found = true
	return {"hit": found, "z": best_z, "y": best_y}

func sample_road_surface(x: float, z: float, road_ids: Array = []) -> Dictionary:
	if _runs_meta.is_empty() or groups.is_empty():
		return {"hit": false}
	var p := Vector2(x, z)
	var best_edge_dist := 0.75
	var best_y := 0.0
	var best_id := ""
	var lat_count := LATERAL.size()
	for rm in _runs_meta:
		var rid := str(rm["id"])
		if not road_ids.is_empty() and not (rid in road_ids):
			continue
		var rk := int(rm["kind"])
		if rk < 0 or rk >= groups.size():
			continue
		var verts: PackedVector3Array = groups[rk]["v"]
		var base := int(rm["base"])
		var n := int(rm["n"])
		var rows := int(rm["rows"])
		var half := float(rm["half"])
		var mid_k := rows / 2
		for i in range(n - 1):
			var va_m: Vector3 = verts[base + i * rows + mid_k]
			var vb_m: Vector3 = verts[base + (i + 1) * rows + mid_k]
			if minf(va_m.x, vb_m.x) - half - 1.5 > x or maxf(va_m.x, vb_m.x) + half + 1.5 < x:
				continue
			if minf(va_m.z, vb_m.z) - half - 1.5 > z or maxf(va_m.z, vb_m.z) + half + 1.5 < z:
				continue
			var oa := Vector2(va_m.x, va_m.z)
			var ob := Vector2(vb_m.x, vb_m.z)
			var near := Geometry2D.get_closest_point_to_segment(p, oa, ob)
			var dist := p.distance_to(near)
			var edge_dist := dist - half
			if edge_dist <= 0.75 and edge_dist < best_edge_dist:
				var seg_l := oa.distance_to(ob)
				var frac := clampf(oa.distance_to(near) / maxf(0.01, seg_l), 0.0, 1.0)
				var va0 := base + i * rows
				var va1 := va0 + rows - 1
				var vb0 := base + (i + 1) * rows
				var vb1 := vb0 + rows - 1
				var la0 := Vector2(verts[va0].x, verts[va0].z)
				var la1 := Vector2(verts[va1].x, verts[va1].z)
				var lb0 := Vector2(verts[vb0].x, verts[vb0].z)
				var lb1 := Vector2(verts[vb1].x, verts[vb1].z)
				var lat_vec := la0.lerp(lb0, frac).direction_to(la1.lerp(lb1, frac))
				var lat_u := clampf((p - near).dot(lat_vec) / maxf(0.2, half), -1.0, 1.0)
				var k0 := 0
				var k1 := rows - 1
				var u_sub := 0.5 * (lat_u + 1.0)
				if rows == lat_count and rows >= 2:
					k0 = rows - 2
					k1 = rows - 1
					u_sub = 1.0
					for kk in range(rows - 1):
						var lk0 := float(LATERAL[kk])
						var lk1 := float(LATERAL[kk + 1])
						if lat_u <= lk1 or kk == rows - 2:
							k0 = kk
							k1 = kk + 1
							u_sub = clampf((lat_u - lk0) / maxf(0.0001, lk1 - lk0), 0.0, 1.0)
							break
				elif rows > 2:
					var fidx := clampf(0.5 * (lat_u + 1.0) * float(rows - 1), 0.0, float(rows - 1))
					k0 = mini(floori(fidx), rows - 2)
					k1 = k0 + 1
					u_sub = fidx - float(k0)
				var ya := lerpf(verts[va0 + k0].y, verts[va0 + k1].y, u_sub)
				var yb := lerpf(verts[vb0 + k0].y, verts[vb0 + k1].y, u_sub)
				var sy := lerpf(ya, yb, frac)
				best_edge_dist = edge_dist
				best_y = sy
				best_id = rid
	return {"hit": not best_id.is_empty(), "id": best_id, "edge_dist": best_edge_dist, "y": best_y}

func _build_road_supports(records: Array) -> void:
	# Restore physical support on the two cherry ridge runs measured with missing road support.
	var by_id := {}
	for road in records:
		by_id[str(road.get("id",""))] = road
	for extent in CHERRY_REPAIRS:
		var line: Array[Vector3] = []
		for i in range(extent.x,extent.y+1):
			var road = by_id.get("landscape150_cherry_loop_%03d"%i)
			if road == null:
				line.clear()
				break
			for p in road.points:
				var point := Vector3(p[0],p[1],p[2])
				if line.is_empty() or line[-1].distance_to(point)>.01:
					line.append(point)
		if line.size()<2:
			continue
		repaired_paths.append(line)
		var faces := PackedVector3Array()
		var rows: Array[Vector3] = []
		# Keep landing lips short and clear of the next native span.
		line[0] += (line[0]-line[1]).normalized()*.38
		line[-1] += (line[-1]-line[-2]).normalized()*.38
		for i in range(line.size()):
			var d := _tangent(i,line)
			var side := d.cross(Vector3.UP)*2.9
			rows.append(line[i]+side+Vector3.UP*.009)
			rows.append(line[i]-side+Vector3.UP*.009)
		for i in range(0,rows.size()-2,2):
			faces.append_array(PackedVector3Array([rows[i],rows[i+2],rows[i+3],rows[i],rows[i+3],rows[i+1]]))
		var body := StaticBody3D.new()
		body.name = "CherryRidgeSupport%d"%extent.x
		add_child(body)
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		for i in range(1,line.size()-1):
			var tangent := (line[i+1]-line[i-1]).normalized()
			var joint := BoxShape3D.new()
			joint.size = Vector3(4.25,.22,1.12)
			var plate := CollisionShape3D.new()
			plate.shape = joint
			plate.transform = Transform3D(Basis.looking_at(-tangent,Vector3.UP),line[i]+Vector3.DOWN*.19)
			body.add_child(plate)
		print("ROAD_SUPPORT cherry %d-%d points=%d"%[extent.x,extent.y,line.size()])

func on_repaired_road(p: Vector3) -> bool:
	if p.x < -455 or p.x > -267 or p.z < -541 or p.z > -425:
		return false
	for line in repaired_paths:
		for i in range(line.size()-1):
			var a: Vector3 = line[i]
			var b: Vector3 = line[i+1]
			var start := Vector2(a.x,a.z)
			var end := Vector2(b.x,b.z)
			var pos := Vector2(p.x,p.z)
			var near := Geometry2D.get_closest_point_to_segment(pos,start,end)
			var fraction := start.distance_to(near)/maxf(.01,start.distance_to(end))
			var height := lerpf(a.y,b.y,fraction)
			if pos.distance_to(near)<2.55 and p.y>height-.65 and p.y<height+3.7:
				return true
	return false

func _commit(g: Dictionary, mat: ShaderMaterial, kind: int) -> void:
	var idx: PackedInt32Array = g["i"]
	if idx.size() < 3:
		return
	var art:=Node3D.new();art.name="RoadRebuild%d"%kind;layer.world.add_child(art)
	g["art_root"]=art;g["material"]=mat;g["art_chunks"]={}
	var support:=Node3D.new();support.name="RoadWalkingSupport%d"%kind;layer.world.add_child(support)
	g["support_root"]=support
	g["support_chunks"]={};g["support_skirt_chunks"]={};g["vertex_chunks"]={};g["chunk_nodes"]={};g["snap_cells"]={}
	var vertices:PackedVector3Array=g.v
	var source:PackedVector3Array=g.source
	for index in range(source.size()):
		var vertex:=source[index]
		var cell:=Vector2i(floori(vertex.x/32),floori(vertex.z/32))
		if not g.snap_cells.has(cell):g.snap_cells[cell]=[]
		g.snap_cells[cell].append(index)
	for triangle in range(0,idx.size(),3):
		var center:Vector3=(vertices[idx[triangle]]+vertices[idx[triangle+1]]+vertices[idx[triangle+2]])/3.0
		var key:=Vector2i(floori(center.x/SUPPORT_CHUNK_SIZE),floori(center.z/SUPPORT_CHUNK_SIZE))
		if not g.support_chunks.has(key):g.support_chunks[key]=[]
		for corner in range(3):
			var vertex_index:int=idx[triangle+corner];g.support_chunks[key].append(vertex_index)
			if not g.vertex_chunks.has(vertex_index):g.vertex_chunks[vertex_index]={}
			g.vertex_chunks[vertex_index][key]=true
	for key in g.support_chunks:g.support_chunks[key]=PackedInt32Array(g.support_chunks[key])
	var indices_by_art_cell:Dictionary={}
	for cell in g.support_chunks:
		var key:=_art_cell(cell)
		if not indices_by_art_cell.has(key):indices_by_art_cell[key]=[]
		indices_by_art_cell[key].append_array(Array(g.support_chunks[cell]))

	var skirt_by_art_cell: Dictionary = {}
	var sup_skirt_chunks: Dictionary = g["support_skirt_chunks"]
	var sidx: PackedInt32Array = g["skirt_i"]
	var sparent: PackedInt32Array = g["skirt_parent"]
	var soffset: PackedVector3Array = g["skirt_offset"]
	for triangle in range(0, sidx.size(), 3):
		var sa: int = sidx[triangle]
		var sb: int = sidx[triangle + 1]
		var sc: int = sidx[triangle + 2]
		var pa: Vector3 = vertices[sparent[sa]] + soffset[sa]
		var pb: Vector3 = vertices[sparent[sb]] + soffset[sb]
		var pc: Vector3 = vertices[sparent[sc]] + soffset[sc]
		var center: Vector3 = (pa + pb + pc) / 3.0
		var sup_cell := Vector2i(floori(center.x / SUPPORT_CHUNK_SIZE), floori(center.z / SUPPORT_CHUNK_SIZE))
		if not g.support_chunks.has(sup_cell):
			g.support_chunks[sup_cell] = PackedInt32Array()
		if not sup_skirt_chunks.has(sup_cell):
			sup_skirt_chunks[sup_cell] = []
		var sup_arr: Array = sup_skirt_chunks[sup_cell]
		sup_arr.append(sa)
		sup_arr.append(sb)
		sup_arr.append(sc)
		for sp_idx in [sparent[sa], sparent[sb], sparent[sc]]:
			if not g.vertex_chunks.has(sp_idx):
				g.vertex_chunks[sp_idx] = {}
			g.vertex_chunks[sp_idx][sup_cell] = true
		var skey: Vector2i = _art_cell(sup_cell)
		if not skirt_by_art_cell.has(skey):
			skirt_by_art_cell[skey] = []
		(skirt_by_art_cell[skey] as Array).append(sa)
		(skirt_by_art_cell[skey] as Array).append(sb)
		(skirt_by_art_cell[skey] as Array).append(sc)
	for sup_cell in sup_skirt_chunks:
		sup_skirt_chunks[sup_cell] = PackedInt32Array(sup_skirt_chunks[sup_cell])

	var endcap_chunks: Dictionary = {}
	for rm in _runs_meta:
		if int(rm["kind"]) != kind:
			continue
		var r_base: int = int(rm["base"])
		var r_n: int = int(rm["n"])
		var r_rows: int = int(rm["rows"])
		if r_n < 2 or r_rows < 2:
			continue
		var mid_k: int = r_rows / 2
		for end_pair in [[0, 1], [r_n - 1, r_n - 2]]:
			var ei: int = int(end_pair[0])
			var ii: int = int(end_pair[1])
			var edge_row: int = r_base + ei * r_rows
			var inner_row: int = r_base + ii * r_rows
			var mp: Vector3 = vertices[edge_row + mid_k]
			var ec_cell := Vector2i(floori(mp.x / SUPPORT_CHUNK_SIZE), floori(mp.z / SUPPORT_CHUNK_SIZE))
			if not g.support_chunks.has(ec_cell):
				g.support_chunks[ec_cell] = PackedInt32Array()
			if not endcap_chunks.has(ec_cell):
				endcap_chunks[ec_cell] = []
			(endcap_chunks[ec_cell] as Array).append({"edge": edge_row, "inner": inner_row, "rows": r_rows})
			for kk in range(r_rows):
				var vi: int = edge_row + kk
				if not g.vertex_chunks.has(vi):
					g.vertex_chunks[vi] = {}
				g.vertex_chunks[vi][ec_cell] = true
	g["endcap_chunks"] = endcap_chunks

	for key in indices_by_art_cell:
		var sk_arr: Array = skirt_by_art_cell.get(key, [])
		_prepare_art_chunk(g, key, indices_by_art_cell[key], sk_arr)
	_refresh_support(g,support,g.support_chunks.keys())
	_refresh_art(g,g.art_chunks.keys())
	print("ROAD_GROUP %d tris=%d" % [kind, idx.size() / 3])

func _art_cell(support_cell:Vector2i)->Vector2i:
	return Vector2i(floori(float(support_cell.x)/2.0),floori(float(support_cell.y)/2.0))

func _prepare_art_chunk(group:Dictionary,key:Vector2i,source_indices:Array,skirt_source_indices:Array = [])->void:
	var remap:Dictionary={}
	var vertex_ids:=PackedInt32Array()
	var local_indices:=PackedInt32Array()
	var uv:=PackedVector2Array();var uv2:=PackedVector2Array();var colors:=PackedColorArray()
	for source_index in source_indices:
		if not remap.has(source_index):
			remap[source_index]=vertex_ids.size()
			vertex_ids.append(source_index)
			uv.append(group.uv[source_index]);uv2.append(group.uv2[source_index]);colors.append(group.c[source_index])
		local_indices.append(remap[source_index])
	var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_TEX_UV2]=uv2
	arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=local_indices

	var skirt_data: Dictionary = {}
	if not skirt_source_indices.is_empty():
		var sremap: Dictionary = {}
		var s_parents := PackedInt32Array()
		var s_offsets := PackedVector3Array()
		var s_outs := PackedVector3Array()
		var s_global_ids := PackedInt32Array()
		var s_local_i := PackedInt32Array()
		var s_uv := PackedVector2Array()
		var s_uv2 := PackedVector2Array()
		var s_cols := PackedColorArray()
		var sparent_all: PackedInt32Array = group["skirt_parent"]
		var soffset_all: PackedVector3Array = group["skirt_offset"]
		var sout_all: PackedVector3Array = group["skirt_out"]
		var suv_all: PackedVector2Array = group["skirt_uv"]
		var suv2_all: PackedVector2Array = group["skirt_uv2"]
		var sc_all: PackedColorArray = group["skirt_c"]
		for ss_idx in skirt_source_indices:
			var ssi := int(ss_idx)
			if not sremap.has(ssi):
				sremap[ssi] = s_parents.size()
				s_parents.append(sparent_all[ssi])
				s_offsets.append(soffset_all[ssi])
				s_outs.append(sout_all[ssi])
				s_global_ids.append(ssi)
				s_uv.append(suv_all[ssi])
				s_uv2.append(suv2_all[ssi])
				s_cols.append(sc_all[ssi])
			s_local_i.append(int(sremap[ssi]))
		var sarrays: Array = []
		sarrays.resize(Mesh.ARRAY_MAX)
		sarrays[Mesh.ARRAY_TEX_UV] = s_uv
		sarrays[Mesh.ARRAY_TEX_UV2] = s_uv2
		sarrays[Mesh.ARRAY_COLOR] = s_cols
		sarrays[Mesh.ARRAY_INDEX] = s_local_i
		skirt_data = {
			"parents": s_parents,
			"offsets": s_offsets,
			"outs": s_outs,
			"global_ids": s_global_ids,
			"indices": s_local_i,
			"arrays": sarrays,
		}

	var node:=MeshInstance3D.new()
	node.name="Paving_%d_%d"%[key.x,key.y]
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end=950.0
	node.visibility_range_end_margin=60.0
	node.extra_cull_margin=2.0
	group.art_root.add_child(node)
	group.art_chunks[key]={"node":node,"vertices":vertex_ids,"indices":local_indices,"arrays":arrays,"skirt":skirt_data}

func _compute_smooth_normals(verts: PackedVector3Array, indices: PackedInt32Array, prefer_up: bool, out_hints: PackedVector3Array = PackedVector3Array()) -> PackedVector3Array:
	var n := verts.size()
	var norms := PackedVector3Array()
	norms.resize(n)
	for i in range(n):
		norms[i] = Vector3.ZERO
	var has_hints := out_hints.size() == n
	for t in range(0, indices.size(), 3):
		var ia: int = indices[t]
		var ib: int = indices[t + 1]
		var ic: int = indices[t + 2]
		var a: Vector3 = verts[ia]
		var b: Vector3 = verts[ib]
		var c: Vector3 = verts[ic]
		var fn: Vector3 = (c - a).cross(b - a)
		if prefer_up:
			if fn.y < 0.0:
				fn = -fn
		elif has_hints:
			var hint: Vector3 = out_hints[ia] + out_hints[ib] + out_hints[ic]
			if fn.dot(hint) < 0.0:
				fn = -fn
		norms[ia] += fn
		norms[ib] += fn
		norms[ic] += fn
	for i in range(n):
		var v: Vector3 = norms[i]
		if v.length_squared() < 1e-8:
			norms[i] = Vector3.UP if prefer_up else (out_hints[i] if has_hints else Vector3.UP)
		else:
			norms[i] = v.normalized()
	return norms

func _curb_profile(kind: int, lat: float) -> float:
	var al := absf(lat)
	if kind == 0:
		if al >= 0.99:
			return -0.004
		if al >= 0.90:
			return 0.020
		if al >= 0.80:
			return 0.0
		if al >= 0.30:
			return 0.005
		return 0.009
	elif kind == 1:
		if al >= 0.99:
			return -0.004
		if al >= 0.90:
			return 0.016
		if al >= 0.80:
			return 0.0
		if al >= 0.30:
			return 0.004
		return 0.007
	else:
		if al >= 0.99:
			return -0.008
		if al >= 0.80:
			return 0.0
		if al >= 0.30:
			return 0.002
		return 0.004

func _has_door_near(px: float, pz: float, radius: float) -> bool:
	var r2 := radius * radius
	var cx := floori(px / 24.0)
	var cz := floori(pz / 24.0)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var arr: Variant = _door_grid.get(Vector2i(cx + dx, cz + dz), null)
			if not (arr is Array):
				continue
			for item in (arr as Array):
				var d := item as Dictionary
				var ddx := px - float(d["x"])
				var ddz := pz - float(d["z"])
				if (ddx * ddx + ddz * ddz) <= r2:
					return true
	return false

func _compute_curb_profiles(grps: Array) -> void:
	if _runs_meta.is_empty() or grps.size() < 3:
		return
	for gk in range(grps.size()):
		var gv: PackedVector3Array = grps[gk]["v"]
		var co := PackedFloat32Array()
		co.resize(gv.size())
		co.fill(0.0)
		grps[gk]["curb_offsets"] = co
	var lat_n := LATERAL.size()
	for rm in _runs_meta:
		if bool(rm["bridge"]):
			continue
		var rk := int(rm["kind"])
		var base := int(rm["base"])
		var n := int(rm["n"])
		var rows := int(rm["rows"])
		if n < 2 or rows != lat_n:
			continue
		var g: Dictionary = grps[rk]
		var verts: PackedVector3Array = g["v"]
		var locked_arr: PackedByteArray = g.get("locked", PackedByteArray())
		var links_dict: Dictionary = _junc_links_by_group[rk] if rk < _junc_links_by_group.size() else {}
		var deps_dict: Dictionary = _junc_deps_by_group[rk] if rk < _junc_deps_by_group.size() else {}
		var co: PackedFloat32Array = g["curb_offsets"]
		var mid_k := rows / 2
		var raw_fade := PackedFloat32Array()
		raw_fade.resize(n)
		for i in range(n):
			var ok := true
			var row_base := base + i * rows
			var mid_p := verts[row_base + mid_k]
			if _has_door_near(mid_p.x, mid_p.z, 3.0):
				ok = false
			else:
				for k in range(rows):
					var vi := row_base + k
					if vi < locked_arr.size() and locked_arr[vi] != 0:
						ok = false
						break
					if links_dict.has(vi) or deps_dict.has(vi):
						ok = false
						break
			raw_fade[i] = 1.0 if ok else 0.0
		for i in range(n):
			var fade := raw_fade[i]
			if fade > 0.0:
				var prev_f := raw_fade[i - 1] if i > 0 else 1.0
				var next_f := raw_fade[i + 1] if i + 1 < n else 1.0
				if prev_f <= 0.0 or next_f <= 0.0:
					fade = 0.5
			if fade <= 0.0:
				continue
			var row_base := base + i * rows
			for k in range(rows):
				var vi := row_base + k
				co[vi] = _curb_profile(rk, float(LATERAL[k])) * fade
		g["curb_offsets"] = co

func _apply_curb_profiles_to_groups(grps: Array, changed_by_group: Array[bool] = [], changed_indices_by_group: Array[PackedInt32Array] = []) -> void:
	for gk in range(grps.size()):
		var g: Dictionary = grps[gk]
		if bool(g.get("curb_applied", false)):
			continue
		var co: PackedFloat32Array = g.get("curb_offsets", PackedFloat32Array())
		var verts: PackedVector3Array = g["v"]
		if co.size() != verts.size():
			continue
		var any := false
		for vi in range(verts.size()):
			var off := co[vi]
			if absf(off) > 1e-6:
				verts[vi].y += off
				any = true
				if gk < changed_by_group.size():
					changed_by_group[gk] = true
					changed_indices_by_group[gk].append(vi)
		if any:
			g["v"] = verts
		g["curb_applied"] = true

func _compute_tangents(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> PackedFloat32Array:
	var n := verts.size()
	var tangents := PackedFloat32Array()
	tangents.resize(n * 4)
	if n == 0 or uvs.size() != n or norms.size() != n:
		return tangents
	var tan1 := PackedVector3Array()
	var tan2 := PackedVector3Array()
	tan1.resize(n)
	tan2.resize(n)
	for i in range(n):
		tan1[i] = Vector3.ZERO
		tan2[i] = Vector3.ZERO
	for t in range(0, indices.size(), 3):
		var i0: int = indices[t]
		var i1: int = indices[t + 1]
		var i2: int = indices[t + 2]
		var v0: Vector3 = verts[i0]
		var v1: Vector3 = verts[i1]
		var v2: Vector3 = verts[i2]
		var uv0: Vector2 = uvs[i0]
		var uv1: Vector2 = uvs[i1]
		var uv2: Vector2 = uvs[i2]
		var e1: Vector3 = v1 - v0
		var e2: Vector3 = v2 - v0
		var du1: float = uv1.x - uv0.x
		var dv1: float = uv1.y - uv0.y
		var du2: float = uv2.x - uv0.x
		var dv2: float = uv2.y - uv0.y
		var det: float = du1 * dv2 - du2 * dv1
		if absf(det) > 1e-10:
			var inv: float = 1.0 / det
			var sdir := (e1 * dv2 - e2 * dv1) * inv
			var tdir := (e2 * du1 - e1 * du2) * inv
			tan1[i0] += sdir
			tan1[i1] += sdir
			tan1[i2] += sdir
			tan2[i0] += tdir
			tan2[i1] += tdir
			tan2[i2] += tdir
	for i in range(n):
		var nn: Vector3 = norms[i]
		var t1: Vector3 = tan1[i]
		var ortho: Vector3 = t1 - nn * nn.dot(t1)
		if ortho.length_squared() < 1e-8:
			var fallback := Vector3.FORWARD if absf(nn.z) < 0.9 else Vector3.RIGHT
			ortho = fallback - nn * nn.dot(fallback)
		ortho = ortho.normalized()
		var sign_w: float = 1.0 if nn.cross(ortho).dot(tan2[i]) >= 0.0 else -1.0
		var base_t := i * 4
		tangents[base_t] = ortho.x
		tangents[base_t + 1] = ortho.y
		tangents[base_t + 2] = ortho.z
		tangents[base_t + 3] = sign_w
	return tangents

func _refresh_art(group:Dictionary,keys:Array)->void:
	var world_vertices:PackedVector3Array=group.v
	for key in keys:
		var chunk:Dictionary=group.art_chunks[key]
		var local_vertices:=PackedVector3Array()
		for source_index in chunk.vertices:local_vertices.append(world_vertices[source_index])
		var arrays:Array=chunk.arrays
		arrays[Mesh.ARRAY_VERTEX]=local_vertices
		var norms := _compute_smooth_normals(local_vertices, chunk.indices, true)
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TANGENT] = _compute_tangents(local_vertices, norms, arrays[Mesh.ARRAY_TEX_UV], chunk.indices)
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(0,group.material)
		var skirt_data: Dictionary = chunk.get("skirt", {})
		if not skirt_data.is_empty():
			var s_parents: PackedInt32Array = skirt_data["parents"]
			var s_offsets: PackedVector3Array = skirt_data["offsets"]
			var s_global_ids: PackedInt32Array = skirt_data.get("global_ids", PackedInt32Array())
			var g_soff: PackedVector3Array = group.get("skirt_offset", PackedVector3Array())
			var use_live_off := s_global_ids.size() == s_parents.size() and g_soff.size() > 0
			var s_outs: PackedVector3Array = skirt_data["outs"]
			var s_indices: PackedInt32Array = skirt_data["indices"]
			var s_verts := PackedVector3Array()
			s_verts.resize(s_parents.size())
			for si in range(s_parents.size()):
				var off_v := g_soff[s_global_ids[si]] if use_live_off else s_offsets[si]
				s_verts[si] = world_vertices[s_parents[si]] + off_v
			var sarrays: Array = skirt_data["arrays"]
			sarrays[Mesh.ARRAY_VERTEX] = s_verts
			var s_norms := _compute_smooth_normals(s_verts, s_indices, false, s_outs)
			sarrays[Mesh.ARRAY_NORMAL] = s_norms
			sarrays[Mesh.ARRAY_TANGENT] = _compute_tangents(s_verts, s_norms, sarrays[Mesh.ARRAY_TEX_UV], s_indices)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sarrays)
			mesh.surface_set_material(1, group.material)
		chunk.node.mesh=mesh

func _refresh_support(g:Dictionary,root:Node3D,keys:Array)->void:
	var vertices:PackedVector3Array=g.v
	var endcap_chunks: Dictionary = g.get("endcap_chunks", {})
	for key in keys:
		var faces:=PackedVector3Array()
		for index in g.support_chunks[key]:faces.append(vertices[index])
		if endcap_chunks.has(key):
			for ec_v in (endcap_chunks[key] as Array):
				var ec := ec_v as Dictionary
				var edge_row: int = int(ec["edge"])
				var inner_row: int = int(ec["inner"])
				var r_rows: int = int(ec["rows"])
				var mid_k: int = r_rows / 2
				var v_edge_m: Vector3 = vertices[edge_row + mid_k]
				var v_inner_m: Vector3 = vertices[inner_row + mid_k]
				var out_dir := Vector3(v_edge_m.x - v_inner_m.x, 0.0, v_edge_m.z - v_inner_m.z)
				if out_dir.length_squared() < 1e-6:
					continue
				out_dir = out_dir.normalized() * 0.30
				var v_left: Vector3 = vertices[edge_row]
				var v_right: Vector3 = vertices[edge_row + r_rows - 1]
				var lat_dir := Vector3(v_right.x - v_left.x, 0.0, v_right.z - v_left.z)
				lat_dir = lat_dir.normalized() * 0.14 if lat_dir.length_squared() >= 1e-6 else Vector3.ZERO
				for kk in range(r_rows - 1):
					var p0: Vector3 = vertices[edge_row + kk]
					var p1: Vector3 = vertices[edge_row + kk + 1]
					if kk == 0:
						p0 -= lat_dir
					if kk + 1 == r_rows - 1:
						p1 += lat_dir
					var q0: Vector3 = p0 + out_dir
					var q1: Vector3 = p1 + out_dir
					faces.append(p0); faces.append(p1); faces.append(q1)
					faces.append(p0); faces.append(q1); faces.append(q0)
		if faces.is_empty():
			if g.chunk_nodes.has(key):
				var empty_shape:=ConcavePolygonShape3D.new();empty_shape.backface_collision=true
				g.chunk_nodes[key].shape=empty_shape
			continue
		var shape:=ConcavePolygonShape3D.new();shape.set_faces(faces);shape.backface_collision=true
		if not g.chunk_nodes.has(key):
			var body:=StaticBody3D.new()
			body.name="Support_%d_%d"%[key.x,key.y]
			root.add_child(body)
			if not _support_cells.has(key):_support_cells[key]=[]
			_support_cells[key].append(body.get_rid())
			var cs:=CollisionShape3D.new();body.add_child(cs);g.chunk_nodes[key]=cs
		g.chunk_nodes[key].shape=shape

func _resample(raw: Array[Vector3], step: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := raw.size()
	if n < 2:
		return out
	for i in range(n - 1):
		var p0 := raw[maxi(0, i - 1)]
		var p1 := raw[i]
		var p2 := raw[i + 1]
		var p3 := raw[mini(n - 1, i + 2)]
		var seg := p1.distance_to(p2)
		var steps: int = maxi(1, int(round(seg / step)))
		for s in range(steps):
			var t := float(s)/float(steps)
			var p := _cr(p0,p1,p2,p3,t)
			p.y = lerpf(p1.y,p2.y,t)
			out.append(p)
	out.append(raw[n - 1])
	return out

func _cr(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		2.0 * p1
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)

func _tangent(i: int, line: Array[Vector3]) -> Vector3:
	var prev := line[maxi(0, i - 1)]
	var nxt := line[mini(line.size() - 1, i + 1)]
	var t := nxt - prev
	t.y = 0.0
	if t.length() < 0.0001:
		return Vector3(1, 0, 0)
	return t.normalized()

var _last_snap_complete := true

func _attach_support_entry(entry: Dictionary) -> void:
	var support: Node3D = entry["support"] as Node3D
	if not is_instance_valid(support):
		return
	var ck: Vector2i = entry["key"] as Vector2i
	var sh: ConcavePolygonShape3D = entry["shape"] as ConcavePolygonShape3D
	var chunk_nodes: Dictionary = entry["chunk_nodes"] as Dictionary
	if chunk_nodes.has(ck):
		return
	var body := StaticBody3D.new()
	body.name = "Support_%d_%d" % [ck.x, ck.y]
	support.add_child(body)
	if not _support_cells.has(ck):
		_support_cells[ck] = []
	_support_cells[ck].append(body.get_rid())
	var cs := CollisionShape3D.new()
	cs.shape = sh
	body.add_child(cs)
	chunk_nodes[ck] = cs


func load_far_cache() -> bool:
	if _far_geom_loaded or not ResourceLoader.exists(GEOM_FAR_CACHE_PATH):
		_far_geom_loaded = true
		return false
	_far_geom_loaded = true
	var res := ResourceLoader.load(GEOM_FAR_CACHE_PATH)
	if res == null or not res.has_meta("road_geom_far"):
		return false
	var d_v: Variant = res.get_meta("road_geom_far")
	if not (d_v is Dictionary):
		return false
	var d := d_v as Dictionary
	var g_list: Array = d.get("groups", [])
	if g_list.size() != 3 or groups.size() != 3:
		return false
	for gk in range(3):
		var gd := g_list[gk] as Dictionary
		var grp: Dictionary = groups[gk]
		var art: Node3D = grp["art_root"] as Node3D
		var support: Node3D = grp["support_root"] as Node3D
		var art_chunks: Dictionary = grp["art_chunks"] as Dictionary
		var chunk_nodes: Dictionary = grp["chunk_nodes"] as Dictionary
		var mat: ShaderMaterial = grp["material"] as ShaderMaterial
		for a_item in (gd.get("art", []) as Array):
			var ad := a_item as Dictionary
			var ck := ad["key"] as Vector2i
			if art_chunks.has(ck):
				continue
			var msh := ad["mesh"] as ArrayMesh
			var node := MeshInstance3D.new()
			node.name = "Paving_%d_%d" % [ck.x, ck.y]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 950.0
			node.visibility_range_end_margin = 60.0
			node.extra_cull_margin = 2.0
			for si in range(msh.get_surface_count()):
				msh.surface_set_material(si, mat)
			node.mesh = msh
			art.add_child(node)
			art_chunks[ck] = {"node": node}
		for s_item in (gd.get("sup", []) as Array):
			var sd := s_item as Dictionary
			var ck := sd["key"] as Vector2i
			if chunk_nodes.has(ck):
				continue
			var sh := sd["shape"] as ConcavePolygonShape3D
			_attach_support_entry({"support": support, "key": ck, "shape": sh, "chunk_nodes": chunk_nodes})
	var b2: Variant = layer.get("batch2_restyle") if layer != null else null
	if b2 is Node and is_instance_valid(b2) and b2.has_method("restyle_roads_late"):
		b2.call("restyle_roads_late")
	return true


func ensure_support_near(pos: Vector3, radius: float = 220.0) -> void:
	if not _far_geom_loaded and Vector2(pos.x - 289.0, pos.z - 248.0).length() > 160.0:
		load_far_cache()
	if _pending_supports.is_empty():
		return
	var r2 := radius * radius
	var remain: Array[Dictionary] = []
	for entry in _pending_supports:
		var ck: Vector2i = entry["key"] as Vector2i
		var cx := (float(ck.x) + 0.5) * SUPPORT_CHUNK_SIZE
		var cz := (float(ck.y) + 0.5) * SUPPORT_CHUNK_SIZE
		var dx := cx - pos.x
		var dz := cz - pos.z
		if dx * dx + dz * dz <= r2:
			_attach_support_entry(entry)
		else:
			remain.append(entry)
	_pending_supports = remain


func flush_all_supports() -> void:
	if not _far_geom_loaded:
		load_far_cache()
	if _pending_supports.is_empty():
		return
	for entry in _pending_supports:
		_attach_support_entry(entry)
	_pending_supports.clear()


func _physics_process(delta:float) -> void:
	if not built or layer.player==null:return
	if not _pending_supports.is_empty():
		var pvel := (layer.player as CharacterBody3D).velocity
		if pvel.x * pvel.x + pvel.z * pvel.z < 0.25:
			var n_sup := mini(4, _pending_supports.size())
			for _si in range(n_sup):
				_attach_support_entry(_pending_supports.pop_back())
	if _snap_baked and _snap_repairs.is_empty() and not _b01_forecourt_dirty and _seam_cursor >= _seam_points.size() and _dirty_seam_cells.is_empty():
		return
	_perf_tick+=1
	if not _snap_repairs.is_empty() and FrameBudget.has_budget(250, SNAP_BG_BUDGET_USEC, "road_snap"):
		var s_rep := FrameBudget.begin_span()
		_step_snap_repairs(1)
		_snap_usec_total += FrameBudget.end_span(s_rep, "road_snap")
	if _snap_repairs.is_empty() and _b01_forecourt_dirty and FrameBudget.has_budget(350, SNAP_BG_BUDGET_USEC, "road_snap"):
		var s_fc := FrameBudget.begin_span()
		_sync_b01_forecourt_now()
		_snap_usec_total += FrameBudget.end_span(s_fc, "road_snap")
	if _seam_cursor<_seam_points.size() or not _dirty_seam_cells.is_empty():
		var rem_seam: int = mini(SEAM_BUDGET_USEC, FrameBudget.remaining_usec(SEAM_BUDGET_USEC, "road_seam"))
		if rem_seam >= 250:
			var t0 := FrameBudget.begin_span()
			if _seam_cursor<_seam_points.size():
				var space:PhysicsDirectSpaceState3D=layer.player.get_world_3d().direct_space_state
				var query:=PhysicsRayQueryParameters3D.new();query.exclude=[layer.player.get_rid()];query.collision_mask=1
				var end_idx:=mini(_seam_cursor+96,_seam_points.size())
				var processed:=0
				for i in range(_seam_cursor,end_idx):
					if processed>0 and (processed&7)==0 and (Time.get_ticks_usec()-t0)>=rem_seam:
						break
					processed+=1
					var p:=_seam_points[i]
					if _seam_positions.has(p):continue
					query.from=p+Vector3.UP*.08;query.to=p-Vector3.UP*.12
					if not space.intersect_ray(query).is_empty():continue
					var cell:=Vector2i(floori(p.x/SUPPORT_CHUNK_SIZE),floori(p.z/SUPPORT_CHUNK_SIZE))
					if not _seam_cells.has(cell):
						var body:=StaticBody3D.new()
						body.name="Seams_%d_%d"%[cell.x,cell.y]
						_seam_root.add_child(body)
						_seam_cells[cell]=body
						var cs:=CollisionShape3D.new();cs.name="BatchedSeamFaces";body.add_child(cs)
						_seam_boxes[cell]=[]
					_seam_boxes[cell].append(p)
					_seam_positions[p]=true;_dirty_seam_cells[cell]=int(_dirty_seam_cells.get(cell,0))+1
					seam_repairs.append(p)
				_seam_cursor+=processed
				if _seam_cursor>2000:
					_seam_points=_seam_points.slice(_seam_cursor)
					_seam_cursor=0
			if not _dirty_seam_cells.is_empty() and (Time.get_ticks_usec()-t0)<rem_seam:
				var scan_done := _seam_cursor >= _seam_points.size()
				for cell in _dirty_seam_cells.keys():
					var cnt: int = int(_dirty_seam_cells[cell])
					if cnt >= 6 or scan_done or (_perf_tick % 12) == 0:
						_refresh_seam_cell(cell)
						_dirty_seam_cells.erase(cell)
						if (Time.get_ticks_usec() - t0) >= rem_seam:
							break
			_seam_usec_total += FrameBudget.end_span(t0, "road_seam")
		if _seam_cursor>=_seam_points.size() and _dirty_seam_cells.is_empty() and not _seam_done_logged:
			_seam_done_logged=true
			print("ROAD_PERF seam_total_msec=%d snap_total_msec=%d seam_pts=%d cursor=%d"%[_seam_usec_total/1000,_snap_usec_total/1000,_seam_points.size(),_seam_cursor])
	snap_elapsed+=delta
	if snap_elapsed<3.0:
		if not _seam_done_logged and _perf_tick%300==0:
			print("ROAD_PERF seam_total_msec=%d snap_total_msec=%d seam_pts=%d cursor=%d"%[_seam_usec_total/1000,_snap_usec_total/1000,_seam_points.size(),_seam_cursor])
		return
	if not FrameBudget.has_budget(300, SNAP_BG_BUDGET_USEC, "road_snap"):
		return
	snap_elapsed=0
	var snap_cap: int = mini(SNAP_BG_BUDGET_USEC, FrameBudget.remaining_usec(SNAP_BG_BUDGET_USEC, "road_snap"))
	var origin:Vector3=layer.player.global_position
	if origin.distance_to(snap_origin)<12:
		if settle_resnap:
			var t1 := FrameBudget.begin_span()
			snap_nearby(snap_cap)
			_snap_usec_total += FrameBudget.end_span(t1, "road_snap")
			settle_resnap=false
		return
	snap_origin=origin
	var t2 := FrameBudget.begin_span()
	snap_nearby(snap_cap)
	_snap_usec_total += FrameBudget.end_span(t2, "road_snap")
	settle_resnap=true

## Called by MapMarker during LoadingCurtain ticks (max_usec > 0) and synchronous final landing settle (max_usec <= 0).
## Returns true while work still remains pending within center/radius (matching sibling subsystems in MapMarker).
func flush_near_budgeted(center: Vector3, radius: float = 110.0, max_usec: int = 1800) -> bool:
	if not built or layer == null or layer.player == null:
		return false
	if _snap_baked and _snap_repairs.is_empty():
		if _b01_forecourt_dirty or Vector2(center.x - 286.0, center.z - 250.0).length() < 80.0:
			_sync_b01_forecourt_now()
		return false
	var t_start := FrameBudget.begin_span()
	if max_usec <= 0:
		_ray_height_cache.clear()
		_ray_cache_tick = _perf_tick
		_step_snap_repairs(999999)
		snap_nearby(0, center, radius)
		if _b01_forecourt_dirty or Vector2(center.x - 286.0, center.z - 250.0).length() < 80.0:
			_sync_b01_forecourt_now()
		_snap_usec_total += FrameBudget.end_span(t_start, "road_snap")
		return false
	if not _snap_repairs.is_empty():
		var rep_budget := max_usec / 2
		while not _snap_repairs.is_empty():
			_step_snap_repairs(1)
			if (Time.get_ticks_usec() - t_start) >= rep_budget:
				_snap_usec_total += FrameBudget.end_span(t_start, "road_snap")
				return true
	var rem := max_usec - (Time.get_ticks_usec() - t_start)
	if rem >= 300:
		snap_nearby(rem, center, radius)
	else:
		_last_snap_complete = false
	if _b01_forecourt_dirty and _snap_repairs.is_empty() and (Time.get_ticks_usec() - t_start) < max_usec - 250:
		_sync_b01_forecourt_now()
	_snap_usec_total += FrameBudget.end_span(t_start, "road_snap")
	return (not _last_snap_complete) or (not _snap_repairs.is_empty()) or _b01_forecourt_dirty

func _sync_b01_forecourt_now() -> void:
	_b01_forecourt_dirty = false
	if layer != null and layer.get("site_fixes") != null and layer.site_fixes.has_method("sync_forecourt_perimeter"):
		layer.site_fixes.call("sync_forecourt_perimeter", self)

func _refresh_seam_cell(cell:Vector2i)->void:
	# Keep the exact 6 cm x 12 cm support boxes, but one static face tree per
	# spatial cell avoids thousands of separate small physics shapes/nodes.
	var faces:=PackedVector3Array()
	for p:Vector3 in _seam_boxes[cell]:
		var origin:Vector3=p+Vector3.DOWN*.055
		var corners:=PackedVector3Array([
			origin+Vector3(-.03,-.06,-.03),origin+Vector3(.03,-.06,-.03),
			origin+Vector3(.03,-.06,.03),origin+Vector3(-.03,-.06,.03),
			origin+Vector3(-.03,.06,-.03),origin+Vector3(.03,.06,-.03),
			origin+Vector3(.03,.06,.03),origin+Vector3(-.03,.06,.03)])
		# An off-centre coplanar fan keeps the diagnostic ray at p inside a
		# triangle, rather than exactly on the usual shared top diagonal.
		var centre:Vector3=origin+Vector3(.011,.06,.007)
		for edge in [[4,7],[7,6],[6,5],[5,4]]:
			faces.append_array(PackedVector3Array([corners[edge[0]],corners[edge[1]],centre]))
		for face in [[0,1,2,3],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]]:
			faces.append_array(PackedVector3Array([corners[face[0]],corners[face[1]],corners[face[2]],corners[face[0]],corners[face[2]],corners[face[3]]]))
	var shape:=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(faces)
	_seam_cells[cell].get_node("BatchedSeamFaces").shape=shape

func _clamp_doorway_y(px: float, pz: float, cand_y: float) -> float:
	if _door_grid.is_empty():
		return cand_y
	var cx := floori(px / 24.0)
	var cz := floori(pz / 24.0)
	var out_y := cand_y
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Variant = _door_grid.get(Vector2i(cx + dx, cz + dz), null)
			if bucket == null:
				continue
			for rec in (bucket as Array):
				var rd := rec as Dictionary
				var rx := float(rd["x"]) - px
				var rz := float(rd["z"]) - pz
				var d2 := rx * rx + rz * rz
				if d2 >= 9.0:
					continue
				var fy := float(rd["floor_y"])
				var w := clampf((3.0 - sqrt(d2)) / 2.2, 0.0, 1.0)
				var max_allowed := fy + 0.02 + (1.0 - w) * 0.35
				if out_y > max_allowed:
					out_y = lerpf(out_y, max_allowed, w)
	return out_y

func _apply_junction_weld(group_index: int, v_idx: int, cand_y: float) -> Dictionary:
	if group_index < 0 or group_index >= _junc_links_by_group.size():
		return {"y": cand_y, "inside": false}
	var link_var: Variant = (_junc_links_by_group[group_index] as Dictionary).get(v_idx, null)
	if link_var == null:
		return {"y": cand_y, "inside": false}
	var lk := link_var as Dictionary
	var mk := int(lk["mg"])
	if mk < 0 or mk >= groups.size():
		return {"y": cand_y, "inside": false}
	var mg_v: PackedVector3Array = groups[mk]["v"]
	var ya := lerpf(mg_v[int(lk["va0"])].y, mg_v[int(lk["va1"])].y, float(lk["t_lat"]))
	var yb := lerpf(mg_v[int(lk["vb0"])].y, mg_v[int(lk["vb1"])].y, float(lk["t_lat"]))
	var master_y := lerpf(ya, yb, float(lk["frac"]))
	var is_inside := bool(lk.get("inside", false))
	var out_y := lerpf(cand_y, master_y, float(lk["w"])) - float(lk["drop"])
	if is_inside:
		out_y = minf(out_y, master_y - float(lk["drop"]))
	return {"y": out_y, "inside": is_inside}

func _is_valid_snap_collider(col: Object, is_bridge: bool, forest_approach: bool) -> bool:
	if col == null or not (col is Node):
		return true
	var col_node := col as Node
	var cname := str(col_node.name)
	var parent := col_node.get_parent()
	var pname := str(parent.name) if parent != null else ""
	if cname.begins_with("Supports_"):
		return forest_approach and is_instance_valid(layer.surfaces) and layer.surfaces.is_ancestor_of(col_node)
	if not is_bridge and (pname.begins_with("ShallowRiver") or cname.begins_with("ShallowRiver")):
		return true
	if cname.begins_with("Road") or cname.begins_with("SiteFix") or cname.begins_with("StationForecourt") \
			or cname.begins_with("Support_") or cname.begins_with("ShallowRiver") \
			or cname.begins_with("CherryRidgeSupport") or cname.begins_with("Seams_") \
			or pname.begins_with("ShallowRiver") or pname.begins_with("Road") or pname.begins_with("SiteFix"):
		return false
	if not is_bridge:
		if cname.begins_with("InterIslandBridge") or cname.begins_with("Sky") or cname.begins_with("Station") \
				or cname.begins_with("@StaticBody3D@") or cname.begins_with("Theme_") or cname.begins_with("Fixture") \
				or cname.begins_with("WorldBridge") or cname.begins_with("ShowcaseBld") or cname.begins_with("TerrainFix") \
				or pname.begins_with("WorldBridge") or pname.begins_with("ShowcaseBld") or pname.begins_with("TerrainFix") \
				or pname.begins_with("Theme_") or pname.begins_with("Fixture") or pname.begins_with("Station") \
				or pname.begins_with("TravelPlay") or pname.begins_with("FairyNaturePark"):
			return false
	return true

func _raycast_terrain_cached(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D, px: float, pz: float, base_exclude: Array[RID], low_limit: float, high_start: float, terrain_y: float, is_bridge: bool) -> Dictionary:
	var xz := Vector2(px, pz)
	var forest_approach := FOREST_NORTH_APPROACH.has_point(xz) or FOREST_SOUTH_APPROACH.has_point(xz)
	var ckey := Vector2i(roundi(px * 4.0), roundi(pz * 4.0))
	if not is_bridge and _ray_height_cache.has(ckey):
		var cy := float(_ray_height_cache[ckey])
		if (cy - terrain_y) <= 2.6 and (terrain_y - cy) <= 5.5:
			return {"hit": true, "y": cy}
	var bounce_ex: Array[RID] = base_exclude
	var copied_ex := false
	var cur_top := high_start
	var has_steep := false
	var best_steep_y := -1e9
	for _bounce in range(8):
		if cur_top <= low_limit:
			break
		query.from = Vector3(px, cur_top, pz)
		query.to = Vector3(px, low_limit, pz)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var hnorm: Vector3 = hit["normal"]
		var hy: float = (hit["position"] as Vector3).y
		var col: Object = hit.get("collider")
		var col_node: Node = col as Node if (col is Node) else null
		var col_name := str(col_node.name) if col_node != null else ""
		var par_node: Node = col_node.get_parent() if col_node != null else null
		var par_name := str(par_node.name) if par_node != null else ""
		var is_strata := col_name.begins_with("TerrainStrata")
		var is_river_bed := (not is_bridge) and (par_name.begins_with("ShallowRiver") or col_name.begins_with("ShallowRiver"))
		var is_cell_mesh_col := col_name.begins_with("_MeshInstance3D_")
		var max_up := 8.0 if is_river_bed else (6.5 if is_strata else (2.4 if is_cell_mesh_col else 2.5))
		var max_down := 2.0 if is_river_bed else (6.0 if is_strata else (2.2 if is_cell_mesh_col else 4.5))
		var mesh_col_bad := (not is_bridge) and is_cell_mesh_col and hnorm.y < 0.56
		if mesh_col_bad or not _is_valid_snap_collider(col, is_bridge, forest_approach) or (not is_bridge and ((hy - terrain_y) > max_up or (terrain_y - hy) > max_down)):
			if not copied_ex:
				bounce_ex = base_exclude.duplicate()
				copied_ex = true
			bounce_ex.append(hit["rid"] as RID)
			query.exclude = bounce_ex
			cur_top = hy - 0.03
			continue
		if hnorm.y >= 0.62:
			if has_steep and best_steep_y > hy and (best_steep_y - hy) <= 0.35 and (is_bridge or (best_steep_y - terrain_y) <= 0.75):
				hy = best_steep_y
			if copied_ex:
				query.exclude = base_exclude
			if not is_bridge:
				_ray_height_cache[ckey] = hy
			return {"hit": true, "y": hy}
		if hnorm.y >= 0.52 and (is_bridge or is_river_bed or absf(hy - terrain_y) <= 1.2):
			has_steep = true
			best_steep_y = maxf(best_steep_y, hy)
		if not copied_ex:
			bounce_ex = base_exclude.duplicate()
			copied_ex = true
		bounce_ex.append(hit["rid"] as RID)
		query.exclude = bounce_ex
		cur_top = hy - 0.03
	if copied_ex:
		query.exclude = base_exclude
	if has_steep:
		if not is_bridge:
			_ray_height_cache[ckey] = best_steep_y
		return {"hit": true, "y": best_steep_y}
	return {"hit": false, "y": 0.0}

func _snap_single_vertex(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D, base_exclude: Array[RID], g: Dictionary, group_index: int, i: int, neighbors_dict: Dictionary) -> Dictionary:
	var verts: PackedVector3Array = g.v
	var source: PackedVector3Array = g.source
	var p: Vector3 = source[i]
	var is_bridge: bool = g.bridges[i] != 0
	var terrain_y: float = g.ground[i]
	var low_limit := (p.y - 3.0) if is_bridge else (terrain_y - 4.5)
	var high_start := (p.y + 1.6) if is_bridge else maxf(terrain_y + 12.0, verts[i].y + 8.0)
	var res := _raycast_terrain_cached(space, query, p.x, p.z, base_exclude, low_limit, high_start, terrain_y, is_bridge)
	if not bool(res["hit"]):
		return {"hit": false, "changed": false, "locked": false, "new_y": verts[i].y}
	var hit_y := float(res["y"])
	var base_y: float = hit_y if is_bridge else _visible_turf_height(space, p.x, p.z, maxf(hit_y, terrain_y))
	var nbs: Array = neighbors_dict.get(i, [])
	var slope_extra := 0.0
	if not is_bridge:
		var max_grade := 0.0
		for nb in nbs:
			var nbi := int(nb)
			var nb_src := source[nbi]
			var hdist := maxf(Vector2(p.x - nb_src.x, p.z - nb_src.z).length(), 0.40)
			var grade := absf(float(g.ground[nbi]) - terrain_y) / hdist
			if grade > max_grade:
				max_grade = grade
		slope_extra = clampf((max_grade - 0.15) * 0.055, 0.0, 0.026)
		if EAST_MOUNTAIN_TURF_ZONE.has_point(Vector2(p.x, p.z)) or AZURE_CLIFF_TURF_ZONE.has_point(Vector2(p.x, p.z)):
			# The rendered grass skin can sit above the terrain collision here.
			slope_extra += 0.018 * smoothstep(0.10, 0.30, max_grade)
	var vert_lift := BRIDGE_LIFT if is_bridge else (LIFT + slope_extra)
	var min_floor_y := base_y + vert_lift
	var new_y: float = min_floor_y + float(g.offsets[i])
	var fully_snapped := true
	if not is_bridge:
		var fh: PackedFloat32Array = g.get("floor_hit", PackedFloat32Array())
		if i < fh.size():
			fh[i] = min_floor_y
			g["floor_hit"] = fh
		new_y = maxf(_clamp_doorway_y(p.x, p.z, new_y), terrain_y + 0.015)
		var jres := _apply_junction_weld(group_index, i, new_y)
		if bool(jres["inside"]):
			new_y = maxf(float(jres["y"]), min_floor_y)
		else:
			new_y = maxf(float(jres["y"]), min_floor_y)
		var max_lift := 0.0
		for nb in nbs:
			var nbi := int(nb)
			var nb_src := source[nbi]
			var nbv := verts[nbi]
			var dx := p.x - nb_src.x
			var dz := p.z - nb_src.z
			if (dx * dx + dz * dz) < 0.16:
				continue
			for t in [0.25, 0.50, 0.75]:
				var mx := lerpf(p.x, nb_src.x, t)
				var mz := lerpf(p.z, nb_src.z, t)
				var mid_y := lerpf(new_y, nbv.y, t)
				var m_high := maxf(terrain_y + 12.0, maxf(new_y, nbv.y) + 6.0)
				var mres := _raycast_terrain_cached(space, query, mx, mz, base_exclude, terrain_y - 4.5, m_high, terrain_y, false)
				if not bool(mres["hit"]):
					fully_snapped = false
				else:
					var chord_height := _visible_turf_height(space, mx, mz, float(mres["y"]))
					var req_lift := (chord_height + 0.036 + slope_extra) - mid_y
					if req_lift > 0.002:
						var scale_w := 1.35 if t <= 0.50 else 1.10
						max_lift = maxf(max_lift, req_lift * scale_w)
		if max_lift > 0.002:
			new_y += minf(max_lift, 2.50)
	return {"hit": true, "changed": absf(verts[i].y - new_y) > 0.006, "locked": fully_snapped, "new_y": new_y}

func snap_nearby(max_usec: int = 0, center_override: Vector3 = Vector3.INF, radius_override: float = 110.0) -> void:
	# Center-outward cell snapping: closest 32m cells to player always snap first across all groups.
	var t_start := Time.get_ticks_usec()
	var timed := max_usec > 0
	if timed and not _snap_repairs.is_empty():
		_last_snap_complete = false
		return
	if not timed:
		_step_snap_repairs(999999)
	if (_perf_tick - _ray_cache_tick) > 300 or _ray_height_cache.size() > 8192:
		_ray_height_cache.clear()
		_ray_cache_tick = _perf_tick
	_last_snap_complete = true
	var space: PhysicsDirectSpaceState3D = layer.player.get_world_3d().direct_space_state
	var origin: Vector3 = center_override if center_override.is_finite() else layer.player.global_position
	var rad := clampf(radius_override, 16.0, 180.0)
	var rad2 := rad * rad
	last_snap_samples = 0
	last_snap_max_gap = 0
	var exclusion_cache: Dictionary = {}
	var budget := 600 if timed else 3600
	var checks := 0

	var sorted_cells: Array[Dictionary] = []
	var cx0 := floori((origin.x - rad) / 32.0)
	var cx1 := floori((origin.x + rad) / 32.0)
	var cz0 := floori((origin.z - rad) / 32.0)
	var cz1 := floori((origin.z + rad) / 32.0)
	for x in range(cx0, cx1 + 1):
		for z in range(cz0, cz1 + 1):
			var ddx := (float(x) + 0.5) * 32.0 - origin.x
			var ddz := (float(z) + 0.5) * 32.0 - origin.z
			sorted_cells.append({"cell": Vector2i(x, z), "d2": ddx * ddx + ddz * ddz})
	sorted_cells.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d2"]) < float(b["d2"]))

	var changed_by_group: Array[bool] = []
	var changed_indices_by_group: Array[PackedInt32Array] = []
	for _gi in range(groups.size()):
		changed_by_group.append(false)
		changed_indices_by_group.append(PackedInt32Array())

	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	var previous_cell := Vector2i(100000, 100000)
	var base_exclude: Array[RID] = [layer.player.get_rid()]

	for sc in sorted_cells:
		if budget <= 0 or (timed and (Time.get_ticks_usec() - t_start) >= max_usec):
			_last_snap_complete = false
			break
		var snap_cell: Vector2i = sc["cell"]
		for group_index in range(groups.size()):
			if budget <= 0 or (timed and (Time.get_ticks_usec() - t_start) >= max_usec):
				_last_snap_complete = false
				break
			var g: Dictionary = groups[group_index]
			if not g.has("snap_cells"):
				continue
			var snap_cells_dict: Dictionary = g["snap_cells"]
			if not snap_cells_dict.has(snap_cell):
				continue
			var verts: PackedVector3Array = g.v
			var source: PackedVector3Array = g.source
			var locked_arr: PackedByteArray = g.get("locked", PackedByteArray())
			var snapped_arr: PackedByteArray = g.get("snapped", PackedByteArray())
			var has_locked := locked_arr.size() == verts.size()
			var has_snapped := snapped_arr.size() == verts.size()
			var neighbors_dict: Dictionary = g.get("neighbors", {})
			var cell_indices: Array = snap_cells_dict[snap_cell]
			for iv in cell_indices:
				var i: int = int(iv)
				if budget <= 0 or (timed and (checks & 7) == 0 and (Time.get_ticks_usec() - t_start) >= max_usec):
					_last_snap_complete = false
					break
				if has_locked and locked_arr[i] != 0:
					continue
				var p: Vector3 = source[i]
				var dist2 := Vector2(p.x - origin.x, p.z - origin.z).length_squared()
				if dist2 > rad2:
					continue
				if has_snapped:
					var st := int(snapped_arr[i])
					if st == STATE_LOCKED:
						continue
					if timed and st == STATE_PROVISIONAL and dist2 > 2500.0:
						continue
				budget -= 1
				checks += 1
				var cell := Vector2i(floori(p.x / SUPPORT_CHUNK_SIZE), floori(p.z / SUPPORT_CHUNK_SIZE))
				if cell != previous_cell:
					if not exclusion_cache.has(cell):
						var excluded: Array[RID] = [layer.player.get_rid()]
						for x in range(cell.x - 1, cell.x + 2):
							for z in range(cell.y - 1, cell.y + 2):
								var neighbor := Vector2i(x, z)
								for support in _support_cells.get(neighbor, []):
									excluded.append(support)
								if _seam_cells.has(neighbor):
									excluded.append(_seam_cells[neighbor].get_rid())
						exclusion_cache[cell] = excluded
					base_exclude = exclusion_cache[cell]
					query.exclude = base_exclude
					previous_cell = cell
				var sres := _snap_single_vertex(space, query, base_exclude, g, group_index, i, neighbors_dict)
				if not bool(sres["hit"]):
					if has_snapped and snapped_arr[i] == STATE_PROVISIONAL:
						snapped_arr[i] = STATE_PROVISIONAL
					continue
				if has_snapped:
					snapped_arr[i] = STATE_LOCKED if bool(sres["locked"]) else STATE_PROVISIONAL
				var new_y := float(sres["new_y"])
				last_snap_samples += 1
				last_snap_max_gap = maxf(last_snap_max_gap, absf(verts[i].y - new_y))
				if bool(sres["changed"]):
					verts[i].y = new_y
					changed_by_group[group_index] = true
					_queue_seam_point(verts[i])
					changed_indices_by_group[group_index].append(i)
					if _tracked_b01_edges.has(Vector2i(group_index, i)):
						_b01_forecourt_dirty = true
			if has_snapped:
				g["snapped"] = snapped_arr
			if changed_by_group[group_index]:
				g.v = verts
		if timed and changed_by_group.has(true):
			break

	# Propagate master vertex movement to dependent intersecting minor vertices and adjust dynamic skirts
	_propagate_junction_dependents(changed_by_group, changed_indices_by_group)
	_stabilize_snapped_runs(changed_by_group, changed_indices_by_group)
	_update_skirts_for_changed(changed_by_group, changed_indices_by_group)

	for group_index in range(groups.size()):
		if not changed_by_group[group_index]:
			continue
		var g: Dictionary = groups[group_index]
		var verts: PackedVector3Array = g.v
		var changed_indices: PackedInt32Array = changed_indices_by_group[group_index]
		for index in changed_indices:
			for neighbor in g.neighbors.get(index, []):
				_queue_edge(verts[index], verts[neighbor])
		var affected: Dictionary = {}
		var affected_art: Dictionary = {}
		for index in changed_indices:
			for key in g.vertex_chunks.get(index, {}):
				affected[key] = true
				affected_art[_art_cell(key)] = true
		if timed:
			for art_key in affected_art:
				var supports: Array = []
				for support_key in affected:
					if _art_cell(support_key) == art_key:
						supports.append(support_key)
				_snap_repairs.append({"group": g, "art": art_key, "supports": supports})
		else:
			_refresh_support(g, g.support_root, affected.keys())
			_refresh_art(g, affected_art.keys())

func _propagate_junction_dependents(changed_by_group: Array[bool], changed_indices_by_group: Array[PackedInt32Array]) -> void:
	var seen_deps: Dictionary = {}
	for gk in range(groups.size()):
		if not changed_by_group[gk] or gk >= _junc_deps_by_group.size():
			continue
		var deps_dict: Dictionary = _junc_deps_by_group[gk]
		if deps_dict.is_empty():
			continue
		var orig_changed := changed_indices_by_group[gk].duplicate()
		for master_vi in orig_changed:
			var dep_list: Variant = deps_dict.get(master_vi, null)
			if dep_list == null:
				continue
			for dep_pair in (dep_list as Array):
				var dp := dep_pair as Vector2i
				if seen_deps.has(dp):
					continue
				seen_deps[dp] = true
				var dg := dp.x
				var dvi := dp.y
				if dg < 0 or dg >= groups.size():
					continue
				var g_dep: Dictionary = groups[dg]
				var dv: PackedVector3Array = g_dep["v"]
				var dfh: PackedFloat32Array = g_dep.get("floor_hit", PackedFloat32Array())
				var jres := _apply_junction_weld(dg, dvi, dv[dvi].y)
				var welded_y := float(jres["y"])
				if not bool(jres["inside"]) and dvi < dfh.size():
					welded_y = maxf(welded_y, dfh[dvi])
				if absf(dv[dvi].y - welded_y) > 0.005:
					dv[dvi].y = welded_y
					g_dep["v"] = dv
					changed_by_group[dg] = true
					changed_indices_by_group[dg].append(dvi)
					_queue_seam_point(dv[dvi])
					if _tracked_b01_edges.has(Vector2i(dg, dvi)):
						_b01_forecourt_dirty = true

func _stabilize_snapped_runs(changed_by_group: Array[bool], changed_indices_by_group: Array[PackedInt32Array]) -> void:
	if _runs_meta.is_empty():
		return
	var changed_sets: Array[Dictionary] = []
	for gk in range(groups.size()):
		var cset: Dictionary = {}
		if gk < changed_by_group.size() and changed_by_group[gk]:
			for idx in changed_indices_by_group[gk]:
				cset[idx] = true
		changed_sets.append(cset)
	var lat_count: int = LATERAL.size()
	for rm in _runs_meta:
		var rk: int = int(rm["kind"])
		if rk < 0 or rk >= groups.size() or not changed_by_group[rk]:
			continue
		var cset: Dictionary = changed_sets[rk]
		if cset.is_empty():
			continue
		var base: int = int(rm["base"])
		var n: int = int(rm["n"])
		var rows: int = int(rm["rows"])
		var half: float = float(rm["half"])
		if n < 2 or rows < 2:
			continue
		var g: Dictionary = groups[rk]
		var verts: PackedVector3Array = g["v"]
		var fh_arr: PackedFloat32Array = g.get("floor_hit", PackedFloat32Array())
		var locked_arr: PackedByteArray = g.get("locked", PackedByteArray())
		var bridges_arr: PackedByteArray = g.get("bridges", PackedByteArray())
		var has_fh: bool = fh_arr.size() == verts.size()
		var has_locked: bool = locked_arr.size() == verts.size()
		var has_bridges: bool = bridges_arr.size() == verts.size()
		var mid_k: int = rows / 2
		var any_in_run := false
		for i in range(n):
			var row_base: int = base + i * rows
			for kk in range(rows):
				if cset.has(row_base + kk):
					any_in_run = true
					break
			if any_in_run:
				break
		if not any_in_run:
			continue
		var run_dirty := false
		# 1) Upward-only cross-section leveler first: lift centerline toward any high uphill edge
		#    so hillside roads never bury uphill edges below TerrainStrata.
		for i in range(n):
			var row_base: int = base + i * rows
			var mid_idx: int = row_base + mid_k
			if has_bridges and bridges_arr[mid_idx] != 0:
				continue
			var mid_y: float = verts[mid_idx].y
			if not (has_locked and locked_arr[mid_idx] != 0):
				var req_mid: float = mid_y
				for kk in range(rows):
					if kk == mid_k:
						continue
					var lat_abs: float = absf(float(LATERAL[kk])) if rows == lat_count else absf(2.0 * float(kk) / float(rows - 1) - 1.0)
					var max_dy: float = maxf(0.10, lat_abs * half * 0.34)
					req_mid = maxf(req_mid, verts[row_base + kk].y - max_dy)
				if req_mid > mid_y + 0.005:
					verts[mid_idx].y = req_mid
					run_dirty = true
					if not cset.has(mid_idx):
						cset[mid_idx] = true
						changed_indices_by_group[rk].append(mid_idx)
		# 2) Upward-only longitudinal max-grade ramp smoother (grade <= 0.56 => <= 29 deg, ny >= 0.87)
		#    Prevents vertical cliff drops on arts / creative110_azure_view without burying under TerrainStrata.
		for _iter in range(2):
			for i in range(1, n):
				var cur_idx: int = base + i * rows + mid_k
				var prev_idx: int = base + (i - 1) * rows + mid_k
				if (has_bridges and (bridges_arr[cur_idx] != 0 or bridges_arr[prev_idx] != 0)):
					continue
				if has_locked and locked_arr[cur_idx] != 0:
					continue
				var hd: float = maxf(0.35, Vector2(verts[cur_idx].x - verts[prev_idx].x, verts[cur_idx].z - verts[prev_idx].z).length())
				var min_y: float = verts[prev_idx].y - hd * 0.56
				if verts[cur_idx].y < min_y - 0.005:
					verts[cur_idx].y = min_y
					run_dirty = true
					if not cset.has(cur_idx):
						cset[cur_idx] = true
						changed_indices_by_group[rk].append(cur_idx)
			for i in range(n - 2, -1, -1):
				var cur_idx: int = base + i * rows + mid_k
				var next_idx: int = base + (i + 1) * rows + mid_k
				if (has_bridges and (bridges_arr[cur_idx] != 0 or bridges_arr[next_idx] != 0)):
					continue
				if has_locked and locked_arr[cur_idx] != 0:
					continue
				var hd: float = maxf(0.35, Vector2(verts[cur_idx].x - verts[next_idx].x, verts[cur_idx].z - verts[next_idx].z).length())
				var min_y: float = verts[next_idx].y - hd * 0.56
				if verts[cur_idx].y < min_y - 0.005:
					verts[cur_idx].y = min_y
					run_dirty = true
					if not cset.has(cur_idx):
						cset[cur_idx] = true
						changed_indices_by_group[rk].append(cur_idx)
		# 3) Upward-only lateral follower: raise downhill edges within max_cross_slope of centerline,
		#    never lowering any vertex below its snapped floor_hit (TerrainStrata).
		for i in range(n):
			var row_base: int = base + i * rows
			var mid_idx: int = row_base + mid_k
			if has_bridges and bridges_arr[mid_idx] != 0:
				continue
			var mid_y: float = verts[mid_idx].y
			for kk in range(rows):
				if kk == mid_k:
					continue
				var vi: int = row_base + kk
				if has_locked and locked_arr[vi] != 0:
					continue
				var lat_abs: float = absf(float(LATERAL[kk])) if rows == lat_count else absf(2.0 * float(kk) / float(rows - 1) - 1.0)
				var max_dy: float = maxf(0.10, lat_abs * half * 0.34)
				var floor_min: float = fh_arr[vi] if has_fh else verts[vi].y
				var target_min: float = maxf(floor_min, mid_y - max_dy)
				if verts[vi].y < target_min - 0.005:
					verts[vi].y = target_min
					run_dirty = true
					if not cset.has(vi):
						cset[vi] = true
						changed_indices_by_group[rk].append(vi)
		if run_dirty:
			g["v"] = verts

func _update_skirts_for_changed(changed_by_group: Array[bool], changed_indices_by_group: Array[PackedInt32Array]) -> void:
	for gk in range(groups.size()):
		if not changed_by_group[gk] or gk >= _skirt_refs_by_group.size():
			continue
		var sk_refs: Dictionary = _skirt_refs_by_group[gk]
		if sk_refs.is_empty():
			continue
		var g: Dictionary = groups[gk]
		var verts: PackedVector3Array = g["v"]
		var grounds: PackedFloat32Array = g["ground"]
		var bridges_arr: PackedByteArray = g.get("bridges", PackedByteArray())
		var soff: PackedVector3Array = g["skirt_offset"]
		var dirty := false
		for vi in changed_indices_by_group[gk]:
			if not sk_refs.has(vi):
				continue
			var s_idx := int(sk_refs[vi])
			if s_idx < 0 or s_idx >= soff.size():
				continue
			var is_br := (vi < bridges_arr.size() and bridges_arr[vi] != 0) or _is_over_river(verts[vi].x, verts[vi].z)
			var desired := BRIDGE_DECK_THICK
			if not is_br:
				var gh := grounds[vi]
				var py := verts[vi].y
				desired = clampf(maxf(EDGE_DROP, (py - gh) + 0.32), EDGE_DROP, MAX_EDGE_DROP)
				if gh < SEA_Y:
					desired = clampf(maxf(EDGE_DROP, (py - SEA_Y) + 0.42), EDGE_DROP, MAX_EDGE_DROP)
			var cur := soff[s_idx]
			if desired > -cur.y + 0.04 or absf(desired - (-cur.y)) > 0.12:
				cur.y = -desired
				soff[s_idx] = cur
				dirty = true
		if dirty:
			g["skirt_offset"] = soff

func _step_snap_repairs(max_chunks: int = 1) -> void:
	var n_done := 0
	while not _snap_repairs.is_empty() and n_done < max_chunks:
		var repair: Dictionary = _snap_repairs.pop_front()
		var group: Dictionary = repair.group
		_refresh_support(group, group.support_root, repair.supports)
		_refresh_art(group, [repair.art])
		n_done += 1

func _apply_snap_cache(acc: Array) -> bool:
	if not FileAccess.file_exists(SNAP_CACHE_PATH):
		return false
	var res := ResourceLoader.load(SNAP_CACHE_PATH)
	if not (res is Resource) or not res.has_meta("road_snap_cache"):
		return false
	var cache: Variant = res.get_meta("road_snap_cache")
	if not (cache is Dictionary):
		return false
	if int((cache as Dictionary).get("version", 0)) != SNAP_CACHE_VERSION:
		return false
	var gdata: Variant = (cache as Dictionary).get("groups", null)
	if not (gdata is Array) or (gdata as Array).size() != acc.size():
		return false
	for k in range(acc.size()):
		var gd: Variant = (gdata as Array)[k]
		if not (gd is Dictionary):
			return false
		var cv: Variant = (gd as Dictionary).get("v", null)
		var cs: Variant = (gd as Dictionary).get("skirt_offset", null)
		if not (cv is PackedVector3Array) or (cv as PackedVector3Array).size() != (acc[k]["v"] as PackedVector3Array).size():
			return false
		if not (cs is PackedVector3Array) or (cs as PackedVector3Array).size() != (acc[k]["skirt_offset"] as PackedVector3Array).size():
			return false
	for k in range(acc.size()):
		var gd := (gdata as Array)[k] as Dictionary
		acc[k]["v"] = (gd["v"] as PackedVector3Array).duplicate()
		acc[k]["skirt_offset"] = (gd["skirt_offset"] as PackedVector3Array).duplicate()
		var sn: PackedByteArray = acc[k]["snapped"]
		sn.fill(STATE_LOCKED)
		acc[k]["snapped"] = sn
	return true

func _run_road_snap_bake() -> void:
	var tree := get_tree()
	for _f in range(8):
		await tree.process_frame
	if layer == null or layer.world == null or layer.player == null:
		push_error("ROAD_SNAP_BAKE missing layer/world/player")
		tree.quit(2)
		return

	var cell_set: Dictionary = {}
	var verts_by_cell: Array = []
	for gk in range(groups.size()):
		var cell_map: Dictionary = {}
		var src: PackedVector3Array = groups[gk]["source"]
		for i in range(src.size()):
			var p := src[i]
			var ck := Vector2i(floori(p.x / 96.0), floori(p.z / 96.0))
			cell_set[ck] = true
			if not cell_map.has(ck):
				cell_map[ck] = []
			(cell_map[ck] as Array).append(i)
		verts_by_cell.append(cell_map)

	var sorted_cells: Array = cell_set.keys()
	sorted_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y if a.y != b.y else a.x < b.x
	)

	var changed_by_group: Array[bool] = []
	var changed_indices_by_group: Array[PackedInt32Array] = []
	var seen_changed: Array[Dictionary] = []
	var surveyed_floors: Array[Dictionary] = []
	for _gi in range(groups.size()):
		changed_by_group.append(false)
		changed_indices_by_group.append(PackedInt32Array())
		seen_changed.append({})
		surveyed_floors.append({})

	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	var site_fixes := layer.get("site_fixes") as Node
	var total_changed := 0

	for ck_v in sorted_cells:
		var ck := ck_v as Vector2i
		var center := Vector3((float(ck.x) + 0.5) * 96.0, 20.0, (float(ck.y) + 0.5) * 96.0)
		if layer.world.has_method("prepare_region"):
			layer.world.call("prepare_region", center, 96.0)
		for _pf in range(45):
			await tree.process_frame
			var nearby_ready: bool = layer.stream == null or not layer.stream.has_method("ready_near") or bool(layer.stream.call("ready_near", center, 72.0))
			if nearby_ready:
				break
		var survey_cell := Rect2(Vector2(ck) * 96.0, Vector2.ONE * 96.0)
		if survey_cell.intersects(EAST_MOUNTAIN_TURF_ZONE):
			_survey_area = EAST_MOUNTAIN_TURF_ZONE
			_turf_survey = _make_turf_survey(EAST_MOUNTAIN_TURF_ZONE)
		elif survey_cell.intersects(AZURE_CLIFF_TURF_ZONE):
			_survey_area = AZURE_CLIFF_TURF_ZONE
			_turf_survey = _make_turf_survey(AZURE_CLIFF_TURF_ZONE)
			if survey_cell.intersects(Z09_CONTACT_ZONE):
				_survey_area = _survey_area.merge(Z09_CONTACT_ZONE)
				_append_z09_contact_shapes(_turf_survey)
		elif survey_cell.intersects(Z09_CONTACT_ZONE):
			_survey_area = Z09_CONTACT_ZONE
			_turf_survey = _make_z09_contact_survey()
		for _ph in range(4):
			await tree.physics_frame
		if (ck.x == 2 or ck.x == 3) and ck.y == 2 and site_fixes != null and site_fixes.has_method("_patch_plaza_terrain_collision"):
			site_fixes.call("_patch_plaza_terrain_collision")
			await tree.physics_frame

		var space: PhysicsDirectSpaceState3D = layer.player.get_world_3d().direct_space_state
		_ray_height_cache.clear()
		var base_exclude: Array[RID] = [layer.player.get_rid()]
		var scx0 := floori((float(ck.x) * 96.0) / SUPPORT_CHUNK_SIZE) - 1
		var scx1 := floori((float(ck.x + 1) * 96.0) / SUPPORT_CHUNK_SIZE) + 1
		var scz0 := floori((float(ck.y) * 96.0) / SUPPORT_CHUNK_SIZE) - 1
		var scz1 := floori((float(ck.y + 1) * 96.0) / SUPPORT_CHUNK_SIZE) + 1
		for sx in range(scx0, scx1 + 1):
			for sz in range(scz0, scz1 + 1):
				for sup in _support_cells.get(Vector2i(sx, sz), []):
					base_exclude.append(sup)
		query.exclude = base_exclude

		# Two passes per cell: pass 1 lifts to Cell_* surface, pass 2 ensures chord clearance across settled neighbors
		for _pass in range(2):
			for gk in range(groups.size()):
				var cell_map: Dictionary = verts_by_cell[gk]
				if not cell_map.has(ck):
					continue
				var g: Dictionary = groups[gk]
				var verts: PackedVector3Array = g["v"]
				var locked_arr: PackedByteArray = g.get("locked", PackedByteArray())
				var has_locked := locked_arr.size() == verts.size()
				var neighbors_dict: Dictionary = g.get("neighbors", {})
				var g_dirty := false
				for iv in (cell_map[ck] as Array):
					var i := int(iv)
					if has_locked and locked_arr[i] != 0:
						continue
					var sres := _snap_single_vertex(space, query, base_exclude, g, gk, i, neighbors_dict)
					if bool(sres["hit"]) and bool(sres["changed"]):
						verts[i].y = float(sres["new_y"])
						g_dirty = true
						changed_by_group[gk] = true
						if not seen_changed[gk].has(i):
							seen_changed[gk][i] = true
							changed_indices_by_group[gk].append(i)
							total_changed += 1
				if g_dirty:
					g["v"] = verts
		if is_instance_valid(_turf_survey):
			_record_surveyed_floors(space, surveyed_floors)
			_turf_survey.queue_free()
			_turf_survey = null

	_propagate_junction_dependents(changed_by_group, changed_indices_by_group)
	# Apply the measured floor + global terrain-interior anti-poke pass BEFORE final run stabilization
	for gk in range(groups.size()):
		var verts: PackedVector3Array = groups[gk]["v"]
		for vertex: int in surveyed_floors[gk]:
			var minimum := float(surveyed_floors[gk][vertex])
			if verts[vertex].y >= minimum:
				continue
			verts[vertex].y = minimum
			changed_by_group[gk] = true
			if not seen_changed[gk].has(vertex):
				seen_changed[gk][vertex] = true
				changed_indices_by_group[gk].append(vertex)
				total_changed += 1
		groups[gk]["v"] = verts
	_stabilize_snapped_runs(changed_by_group, changed_indices_by_group)
	_propagate_junction_dependents(changed_by_group, changed_indices_by_group)
	_apply_curb_profiles_to_groups(groups, changed_by_group, changed_indices_by_group)
	total_changed += await _lift_all_terrain_pokes_cell(sorted_cells, changed_by_group, changed_indices_by_group, seen_changed)
	_propagate_junction_dependents(changed_by_group, changed_indices_by_group)
	await _raise_azure_cliff_deck_clearance(changed_by_group, changed_indices_by_group, seen_changed)
	_update_skirts_for_changed(changed_by_group, changed_indices_by_group)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/renewal"))
	var group_data: Array = []
	var total_verts := 0
	for g in groups:
		var gv: PackedVector3Array = g["v"]
		total_verts += gv.size()
		group_data.append({
			"v": gv,
			"skirt_offset": g["skirt_offset"],
		})
	for gk in range(groups.size()):
		var g: Dictionary = groups[gk]
		_refresh_support(g, g["support_root"], g["support_chunks"].keys())
		_refresh_art(g, g["art_chunks"].keys())
	if _runs_meta.size() == rebuilt_corridors.size():
		for r_idx in range(_runs_meta.size()):
			var rm := _runs_meta[r_idx]
			var rk := int(rm["kind"])
			var rbase := int(rm["base"])
			var rrows := int(rm["rows"])
			var mid_k := rrows / 2
			var gv: PackedVector3Array = groups[rk]["v"]
			var rpts: Array[Vector3] = rebuilt_corridors[r_idx]["points"]
			for ci in range(rpts.size()):
				rpts[ci].y = gv[rbase + ci * rrows + mid_k].y
	if layer != null and layer.world != null:
		layer.world.set_meta("rebuilt_road_corridors", rebuilt_corridors)
	_save_geom_cache(_layout_key_active)

	var res := Resource.new()
	res.set_meta("road_snap_cache", {
		"version": SNAP_CACHE_VERSION,
		"groups": group_data,
	})
	var err := ResourceSaver.save(res, SNAP_CACHE_PATH)
	print("ROAD_SNAP_BAKED cells=%d total_verts=%d changed=%d err=%d path=%s" % [sorted_cells.size(), total_verts, total_changed, err, SNAP_CACHE_PATH])
	tree.quit(0 if err == OK else 2)


func _save_geom_cache(layout_key: String) -> void:
	if layout_key.is_empty():
		return
	var g_list: Array = []
	for gk in range(groups.size()):
		var g: Dictionary = groups[gk]
		var art_baked: Array = []
		var ac: Dictionary = g.get("art_chunks", {})
		for ck in ac.keys():
			var cd: Dictionary = ac[ck]
			var mi := cd["node"] as MeshInstance3D
			if mi != null and mi.mesh != null:
				var save_mesh := mi.mesh.duplicate() as ArrayMesh
				if save_mesh != null:
					for si in range(save_mesh.get_surface_count()):
						save_mesh.surface_set_material(si, null)
					art_baked.append({"key": ck, "mesh": save_mesh})
		var sup_baked: Array = []
		var cn: Dictionary = g.get("chunk_nodes", {})
		for ck in cn.keys():
			var cs := cn[ck] as CollisionShape3D
			if cs != null and cs.shape != null:
				sup_baked.append({"key": ck, "shape": cs.shape})
		g_list.append({
			"v": g["v"],
			"i": g.get("i", PackedInt32Array()),
			"art": art_baked,
			"sup": sup_baked,
		})
	var gc := Resource.new()
	gc.set_meta("road_geom_cache", {
		"version": SNAP_CACHE_VERSION,
		"layout_key": layout_key,
		"snap_sha256": FileAccess.get_sha256(SNAP_CACHE_PATH),
		"roads": _roads,
		"tris": _tris,
		"depth_layout": depth_layout,
		"corridors": rebuilt_corridors,
		"runs": _runs_meta,
		"groups": g_list,
	})
	var err := ResourceSaver.save(gc, GEOM_CACHE_PATH, ResourceSaver.FLAG_COMPRESS)
	print("ROAD_GEOM_CACHE baked=%d path=%s" % [err, GEOM_CACHE_PATH])


func _try_load_geom_cache(layout_key: String, mats: Array[ShaderMaterial]) -> bool:
	var use_split := ResourceLoader.exists(GEOM_NEAR_CACHE_PATH) and ResourceLoader.exists(GEOM_FAR_CACHE_PATH)
	var load_path := GEOM_NEAR_CACHE_PATH if use_split else GEOM_CACHE_PATH
	if layout_key.is_empty() or not ResourceLoader.exists(load_path):
		return false
	var res: Resource = ResourceLoader.load(load_path)
	if res == null or not res.has_meta("road_geom_cache"):
		return false
	_far_geom_loaded = not use_split
	_cached_mats = mats
	var d_v: Variant = res.get_meta("road_geom_cache")
	if not (d_v is Dictionary):
		return false
	var d := d_v as Dictionary
	if int(d.get("version", 0)) != SNAP_CACHE_VERSION or str(d.get("layout_key", "")) != layout_key:
		return false
	if str(d.get("snap_sha256", "")) != FileAccess.get_sha256(SNAP_CACHE_PATH):
		return false
	var g_list: Array = d.get("groups", [])
	if g_list.size() != 3:
		return false

	_roads = int(d.get("roads", 0))
	_tris = int(d.get("tris", 0))
	depth_layout = d.get("depth_layout", {})
	var cor_raw: Array = d.get("corridors", [])
	rebuilt_corridors.clear()
	for cr in cor_raw:
		var cd := (cr as Dictionary).duplicate()
		var pts: Array[Vector3] = []
		pts.assign(cd.get("points", []))
		cd["points"] = pts
		rebuilt_corridors.append(cd)
	_runs_meta.assign(d.get("runs", []))

	groups = []
	for gk in range(3):
		var gd := g_list[gk] as Dictionary
		var art := Node3D.new()
		art.name = "RoadRebuild%d" % gk
		layer.world.add_child(art)
		var support := Node3D.new()
		support.name = "RoadWalkingSupport%d" % gk
		layer.world.add_child(support)
		var art_chunks := {}
		for a_item in (gd.get("art", []) as Array):
			var ad := a_item as Dictionary
			var ck := ad["key"] as Vector2i
			var msh := ad["mesh"] as ArrayMesh
			var node := MeshInstance3D.new()
			node.name = "Paving_%d_%d" % [ck.x, ck.y]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 950.0
			node.visibility_range_end_margin = 60.0
			node.extra_cull_margin = 2.0
			for si in range(msh.get_surface_count()):
				msh.surface_set_material(si, mats[gk])
			node.mesh = msh
			art.add_child(node)
			art_chunks[ck] = {"node": node}
		var chunk_nodes := {}
		var focus_xz := Vector2(289.0, 248.0)
		if layer != null and layer.player != null:
			var pp: Vector3 = layer.player.global_position
			focus_xz = Vector2(pp.x, pp.z)
		for s_item in (gd.get("sup", []) as Array):
			var sd := s_item as Dictionary
			var ck := sd["key"] as Vector2i
			var sh := sd["shape"] as ConcavePolygonShape3D
			var cx := (float(ck.x) + 0.5) * SUPPORT_CHUNK_SIZE
			var cz := (float(ck.y) + 0.5) * SUPPORT_CHUNK_SIZE
			if use_split or Vector2(cx - focus_xz.x, cz - focus_xz.y).length() <= 300.0:
				var body := StaticBody3D.new()
				body.name = "Support_%d_%d" % [ck.x, ck.y]
				support.add_child(body)
				if not _support_cells.has(ck):
					_support_cells[ck] = []
				_support_cells[ck].append(body.get_rid())
				var cs := CollisionShape3D.new()
				cs.shape = sh
				body.add_child(cs)
				chunk_nodes[ck] = cs
			else:
				_pending_supports.append({
					"support": support,
					"key": ck,
					"shape": sh,
					"chunk_nodes": chunk_nodes,
				})
		groups.append({
			"v": gd.get("v", PackedVector3Array()),
			"i": gd.get("i", PackedInt32Array()),
			"art_root": art,
			"support_root": support,
			"material": mats[gk],
			"art_chunks": art_chunks,
			"chunk_nodes": chunk_nodes,
			"neighbors": {},
		})

	_seam_root = Node3D.new()
	_seam_root.name = "RoadVertexSeams"
	layer.world.add_child(_seam_root)
	_snap_baked = true
	_seam_done_logged = true
	built = true
	if layer != null and layer.world != null:
		layer.world.set_meta("rebuilt_road_corridors", rebuilt_corridors)
	if layer != null and layer.get("site_fixes") != null and layer.site_fixes.has_method("sync_forecourt_perimeter"):
		layer.site_fixes.call("sync_forecourt_perimeter", self)
	print("ROAD_REBUILT roads=%d tris=%d geom_cached=true" % [_roads, _tris])
	return true


func _visible_turf_height(space: PhysicsDirectSpaceState3D, x: float, z: float, base_y: float) -> float:
	if not is_instance_valid(_turf_survey) or not _survey_area.has_point(Vector2(x, z)):
		return base_y
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, base_y + 0.32, z), Vector3(x, base_y, z), TURF_SURVEY_LAYER)
	var hit := space.intersect_ray(query)
	return float(hit.position.y) if not hit.is_empty() else base_y


func _record_surveyed_floors(space: PhysicsDirectSpaceState3D, floors_by_group: Array[Dictionary]) -> void:
	const GRID := 6
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = TURF_SURVEY_LAYER
	for gk in range(groups.size()):
		var verts: PackedVector3Array = groups[gk]["v"]
		var indices: PackedInt32Array = groups[gk]["i"]
		var floors: Dictionary = floors_by_group[gk]
		for index in range(0, indices.size(), 3):
			var v0 := indices[index]
			var v1 := indices[index + 1]
			var v2 := indices[index + 2]
			var a := verts[v0]
			var b := verts[v1]
			var c := verts[v2]
			var lower := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
			var upper := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
			if not _survey_area.intersects(Rect2(lower, upper - lower)):
				continue
			var lift := 0.0
			for u in range(GRID + 1):
				for v in range(GRID - u + 1):
					var pt := a + (b - a) * (float(u) / GRID) + (c - a) * (float(v) / GRID)
					if not _survey_area.has_point(Vector2(pt.x, pt.z)):
						continue
					query.from = pt + Vector3.UP * 0.40
					query.to = pt - Vector3.UP * 0.015
					var contact := space.intersect_ray(query)
					if not contact.is_empty():
						lift = maxf(lift, float(contact.position.y) - pt.y + 0.018)
			if lift > 0.001:
				for vertex in [v0, v1, v2]:
					floors[vertex] = maxf(float(floors.get(vertex, -INF)), verts[vertex].y + lift)


func _is_terrain_poke_collider(col: Object) -> bool:
	if col == null or not (col is Node):
		return false
	var cn := str((col as Node).name)
	return cn.begins_with("TerrainStrata") or cn.begins_with("Terrain") or cn.begins_with("FarStrata")


## Sweeps road triangles cell-by-cell against live TerrainStrata/Terrain physics colliders so hills/ridges never poke through ribbons.
func _lift_all_terrain_pokes_cell(sorted_cells: Array, changed_by_group: Array[bool], changed_indices_by_group: Array[PackedInt32Array], seen_changed: Array[Dictionary]) -> int:
	if layer == null or layer.player == null:
		return 0
	var space: PhysicsDirectSpaceState3D = layer.player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var lifted := 0
	var tris_by_cell: Array = []
	for gk in range(groups.size()):
		var cmap: Dictionary = {}
		var verts: PackedVector3Array = groups[gk]["v"]
		var indices: PackedInt32Array = groups[gk]["i"]
		for ti in range(0, indices.size(), 3):
			var c_pt := (verts[indices[ti]] + verts[indices[ti + 1]] + verts[indices[ti + 2]]) / 3.0
			var ck := Vector2i(floori(c_pt.x / 96.0), floori(c_pt.z / 96.0))
			if not cmap.has(ck):
				cmap[ck] = []
			(cmap[ck] as Array).append(ti)
		tris_by_cell.append(cmap)

	var cell_set: Dictionary = {}
	for ck_s in sorted_cells:
		cell_set[ck_s] = true
	for cmap_v in tris_by_cell:
		for ck_k in (cmap_v as Dictionary).keys():
			cell_set[ck_k] = true
	var all_cells: Array = cell_set.keys()
	all_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a.y < b.y) if (a.y != b.y) else (a.x < b.x)
	)
	var tree := get_tree()
	var base_ex: Array[RID] = [layer.player.get_rid()]
	var uvs := [
		Vector2(0.33, 0.33), Vector2(0.5, 0.0), Vector2(0.0, 0.5), Vector2(0.5, 0.5),
		Vector2(0.2, 0.2), Vector2(0.7, 0.15), Vector2(0.15, 0.7),
	]
	for _pass in range(2):
		var pass_lifted := 0
		var group_target_y: Array[Dictionary] = []
		for _gk_init in range(groups.size()):
			group_target_y.append({})
		for ck_v in all_cells:
			var ck := ck_v as Vector2i
			var center := Vector3((float(ck.x) + 0.5) * 96.0, 20.0, (float(ck.y) + 0.5) * 96.0)
			if layer.world != null and layer.world.has_method("prepare_region"):
				layer.world.call("prepare_region", center, 112.0)
			if tree != null:
				for _pf in range(30):
					await tree.process_frame
					var ok_near: bool = layer.stream == null or not layer.stream.has_method("ready_near") or bool(layer.stream.call("ready_near", center, 72.0))
					if ok_near:
						break
				await tree.physics_frame
				await tree.physics_frame
			for gk in range(groups.size()):
				var cmap: Dictionary = tris_by_cell[gk]
				if not cmap.has(ck):
					continue
				var g: Dictionary = groups[gk]
				var verts: PackedVector3Array = g["v"]
				var indices: PackedInt32Array = g["i"]
				for ti_v in (cmap[ck] as Array):
					var ti := int(ti_v)
					var i0 := indices[ti]
					var i1 := indices[ti + 1]
					var i2 := indices[ti + 2]
					var a := verts[i0]
					var b := verts[i1]
					var c := verts[i2]
					var max_req := 0.0
					for uv_v in uvs:
						var uv: Vector2 = uv_v
						var pt: Vector3 = a + (b - a) * uv.x + (c - a) * uv.y
						# Exclude cliff_district tunnel corridor so mountain roof strata never lifts tunnel deck
						if pt.x >= 276.0 and pt.x <= 298.0 and pt.z >= -34.5 and pt.z <= -27.5 and pt.y <= 18.0:
							continue
						q.from = Vector3(pt.x, pt.y + 3.0, pt.z)
						q.to = Vector3(pt.x, pt.y - 0.10, pt.z)
						q.exclude = base_ex
						var ex_tmp := base_ex.duplicate()
						for _b in range(6):
							var hit := space.intersect_ray(q)
							if hit.is_empty():
								break
							if _is_terrain_poke_collider(hit.get("collider")):
								var hy := (hit["position"] as Vector3).y
								var hn := (hit["normal"] as Vector3).y
								if hn >= 0.42 and hy + 0.062 > pt.y and (hy - pt.y) <= 2.6:
									max_req = maxf(max_req, hy + 0.062 - pt.y)
								break
							ex_tmp.append(hit["rid"] as RID)
							q.exclude = ex_tmp
							q.from = Vector3(pt.x, (hit["position"] as Vector3).y - 0.02, pt.z)
					if max_req > 0.002:
						for vi in [i0, i1, i2]:
							var ty := maxf(verts[vi].y + max_req, float(group_target_y[gk].get(vi, -INF)))
							group_target_y[gk][vi] = ty
		for gk in range(groups.size()):
			var targets: Dictionary = group_target_y[gk]
			if targets.is_empty():
				continue
			var verts: PackedVector3Array = groups[gk]["v"]
			for vi_v in targets.keys():
				var vi := int(vi_v)
				var ty := float(targets[vi_v])
				if ty > verts[vi].y:
					verts[vi].y = ty
					changed_by_group[gk] = true
					if not seen_changed[gk].has(vi):
						seen_changed[gk][vi] = true
						changed_indices_by_group[gk].append(vi)
					lifted += 1
					pass_lifted += 1
			groups[gk]["v"] = verts
		if pass_lifted == 0:
			break
	print("ROAD_TERRAIN_ANTI_POKE lifted_verts=%d" % lifted)
	return lifted


func _make_turf_survey(zone: Rect2 = EAST_MOUNTAIN_TURF_ZONE) -> StaticBody3D:
	var faces := PackedVector3Array()
	for item in world.find_children("*", "MeshInstance3D", true, false):
		var terrain := item as MeshInstance3D
		var tag := str(terrain.name)
		var is_far := tag.begins_with("FarStrata_")
		if terrain.mesh == null or (not is_far and not terrain.is_visible_in_tree()):
			continue
		if not is_far and not tag.begins_with("TerrainStrata_") and not tag.begins_with("TerrainPartition110_"):
			continue
		var transform := terrain.global_transform
		var bounds := transform * terrain.get_aabb()
		var footprint := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
		if not footprint.intersects(zone):
			continue
		faces.append_array(transform * terrain.mesh.get_faces())
	if faces.is_empty():
		return null
	var surface := ConcavePolygonShape3D.new()
	surface.set_faces(faces)
	surface.backface_collision = true
	var geometry := CollisionShape3D.new()
	geometry.shape = surface
	var survey := StaticBody3D.new()
	survey.collision_layer = TURF_SURVEY_LAYER
	survey.collision_mask = 0
	survey.add_child(geometry)
	add_child(survey)
	print("ROAD_TURF_SURVEY triangles=", faces.size() / 3, " zone=", zone)
	return survey


func _append_z09_contact_shapes(target_body: StaticBody3D) -> void:
	if target_body == null:
		return
	var zbody := _make_z09_contact_survey()
	if zbody == null:
		return
	for ch in zbody.get_children():
		zbody.remove_child(ch)
		target_body.add_child(ch)
	zbody.queue_free()


func _make_z09_contact_survey() -> StaticBody3D:
	# This original collider reaches Z09 from stream cell (0, 0). Use a
	# read-only copy during baking, independent of the stream focus.
	var scene := ResourceLoader.load(Z09_CONTACT_SCENE) as PackedScene
	if scene == null:
		return null
	var cell := scene.instantiate()
	var contact := cell.find_child("_MeshInstance3D_7771_col", true, false) as StaticBody3D
	if contact == null:
		cell.free()
		return null
	var survey := StaticBody3D.new()
	survey.collision_layer = TURF_SURVEY_LAYER
	survey.collision_mask = 0
	for child in contact.get_children():
		var shape_node := child as CollisionShape3D
		if shape_node == null or shape_node.shape == null:
			continue
		var local := shape_node.transform
		var ancestor: Node = contact
		while ancestor != null:
			if ancestor is Node3D:
				local = (ancestor as Node3D).transform * local
			ancestor = ancestor.get_parent()
		var geometry := CollisionShape3D.new()
		geometry.shape = shape_node.shape
		geometry.transform = local
		survey.add_child(geometry)
	cell.free()
	if survey.get_child_count() == 0:
		survey.free()
		return null
	add_child(survey)
	print("ROAD_Z09_CONTACT_SURVEY shapes=", survey.get_child_count())
	return survey


func _raise_azure_cliff_deck_clearance(changed_by_group: Array[bool], changed_indices_by_group: Array[PackedInt32Array], seen_changed: Array[Dictionary]) -> void:
	if layer == null or layer.world == null:
		return
	var ctr := Vector3(380.0, 2.0, 120.0)
	if layer.world.has_method("prepare_region"):
		layer.world.call("prepare_region", ctr, 110.0)
	var tree := get_tree()
	if tree != null:
		for _f in range(6):
			await tree.process_frame
	var terr_tris: Array = []
	for item in world.find_children("*", "MeshInstance3D", true, false):
		var mi := item as MeshInstance3D
		var nm := str(mi.name)
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		if not nm.begins_with("TerrainPartition") and not nm.begins_with("TerrainStrata"):
			continue
		var xf := mi.global_transform
		var wa := xf * mi.get_aabb()
		if not AZURE_CLIFF_TURF_ZONE.intersects(Rect2(wa.position.x, wa.position.z, wa.size.x, wa.size.z)):
			continue
		var faces := mi.mesh.get_faces()
		for fi in range(0, faces.size(), 3):
			var ta := xf * faces[fi]
			var tb := xf * faces[fi + 1]
			var tc := xf * faces[fi + 2]
			var min_x := minf(ta.x, minf(tb.x, tc.x))
			var max_x := maxf(ta.x, maxf(tb.x, tc.x))
			var min_z := minf(ta.z, minf(tb.z, tc.z))
			var max_z := maxf(ta.z, maxf(tb.z, tc.z))
			if max_x >= AZURE_CLIFF_TURF_ZONE.position.x and min_x <= AZURE_CLIFF_TURF_ZONE.end.x and max_z >= AZURE_CLIFF_TURF_ZONE.position.y and min_z <= AZURE_CLIFF_TURF_ZONE.end.y:
				terr_tris.append([ta, tb, tc, min_x, max_x, min_z, max_z])
	if terr_tris.is_empty():
		return
	var rows := LATERAL.size()
	var lifted_verts := 0
	for _pass in range(2):
		for gk in range(groups.size()):
			var verts: PackedVector3Array = groups[gk]["v"]
			var indices: PackedInt32Array = groups[gk]["i"]
			var lifted := {}
			for ti in range(0, indices.size(), 3):
				var v0 := indices[ti]
				var v1 := indices[ti + 1]
				var v2 := indices[ti + 2]
				# Skip buried skirt triangles touching cols 0 or rows-1
				if (v0 % rows) == 0 or (v0 % rows) == rows - 1 or (v1 % rows) == 0 or (v1 % rows) == rows - 1 or (v2 % rows) == 0 or (v2 % rows) == rows - 1:
					continue
				var a := verts[v0]
				var b := verts[v1]
				var c := verts[v2]
				var lx := minf(a.x, minf(b.x, c.x))
				var ux := maxf(a.x, maxf(b.x, c.x))
				var lz := minf(a.z, minf(b.z, c.z))
				var uz := maxf(a.z, maxf(b.z, c.z))
				if not AZURE_CLIFF_TURF_ZONE.intersects(Rect2(lx, lz, ux - lx, uz - lz)):
					continue
				var req_lift := 0.0
				for u in range(7):
					for v in range(7 - u):
						var pt := a + (b - a) * (float(u) / 6.0) + (c - a) * (float(v) / 6.0)
						var p2 := Vector2(pt.x, pt.z)
						if not AZURE_CLIFF_TURF_ZONE.has_point(p2):
							continue
						var max_t := -INF
						for tt in terr_tris:
							if p2.x < float(tt[3]) - 0.01 or p2.x > float(tt[4]) + 0.01 or p2.y < float(tt[5]) - 0.01 or p2.y > float(tt[6]) + 0.01:
								continue
							var ta: Vector3 = tt[0]
							var tb: Vector3 = tt[1]
							var tc: Vector3 = tt[2]
							var d0 := Vector2(tc.x - ta.x, tc.z - ta.z)
							var d1 := Vector2(tb.x - ta.x, tb.z - ta.z)
							var d2 := Vector2(p2.x - ta.x, p2.y - ta.z)
							var d00 := d0.dot(d0)
							var d01 := d0.dot(d1)
							var d11 := d1.dot(d1)
							var d20 := d2.dot(d0)
							var d21 := d2.dot(d1)
							var denom := d00 * d11 - d01 * d01
							if absf(denom) < 1e-8:
								continue
							var bu := (d11 * d20 - d01 * d21) / denom
							var bv := (d00 * d21 - d01 * d20) / denom
							if bu >= -0.002 and bv >= -0.002 and (bu + bv) <= 1.002:
								max_t = maxf(max_t, ta.y + (tc.y - ta.y) * bu + (tb.y - ta.y) * bv)
						if max_t > -1e8:
							req_lift = maxf(req_lift, max_t - pt.y + 0.032)
				if req_lift > 0.001:
					for vid in [v0, v1, v2]:
						lifted[vid] = maxf(float(lifted.get(vid, 0.0)), req_lift)
			if not lifted.is_empty():
				for vid in lifted.keys():
					var vi := int(vid)
					verts[vi].y += float(lifted[vid])
					lifted_verts += 1
					changed_by_group[gk] = true
					if not seen_changed[gk].has(vi):
						seen_changed[gk][vi] = true
						changed_indices_by_group[gk].append(vi)
				groups[gk]["v"] = verts
	print("ROAD_AZURE_CLIFF_CLEARANCE terr_tris=", terr_tris.size(), " lifted_verts=", lifted_verts)
