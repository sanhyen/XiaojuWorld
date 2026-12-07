extends Node3D
## 场地级修复（0170）：门槛短坡、河岸可见石阶、窄缝封边、海风站广场/桥头石台/东侧护坡栈台与地表碰撞修整。
## 用自有 MeshLib 生成可见几何 + 贴合的连续坡面碰撞，几何按材质合并，避免逐块绘制开销。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const B01_PLAZA_JSON := "res://data/renewal/b01_plaza.json"
const PLAZA_COL_CACHE := "res://data/renewal/b01_plaza_col_cache.res"

# Front edge of the B01 veranda and the adjoining edge of coast_east (fallback bounds).
const STATION_FORECOURT := [
	Vector3(278.70, 3.700, 248.80), Vector3(294.80, 3.700, 248.80),
	Vector3(294.80, 3.610, 255.20), Vector3(278.70, 3.640, 254.40),
]

var layer: Node
var built_steps := 0
var built_banks := 0
var built_edges := 0
var _plaza_colliders_patched := 0

var _mb: RefCounted
var _bodies: Array = []
var _root: Node3D
var _b01_cfg := {}
var _plaza_mesh: MeshInstance3D
var _plaza_body: StaticBody3D
var _plaza_shape: CollisionShape3D
var _retaining_mesh: MeshInstance3D
var _retaining_shape: CollisionShape3D
var _canal_bank_shape: CollisionShape3D
var _patched_cols := {}
var _col_cache: Dictionary = {}
var _col_watch_connected := false

func setup(p_layer: Node) -> void:
	layer = p_layer
	_load_b01_plaza_cfg()
	_load_col_cache()

func build() -> void:
	_mb = MeshLib.new()
	_bodies = []
	_root = Node3D.new()
	_root.name = "RenewalSiteFixes"
	add_child(_root)
	_fix_thresholds()
	_fix_river_banks()
	_fix_narrow_gaps()
	_commit()
	_build_station_forecourt()
	_patch_plaza_terrain_collision()
	_build_canal_bank_collision()
	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		disp.call("register_handler", 0, "site_fixes_b01", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(2, 2, 2, 1), false, false, false)
	elif not _col_watch_connected and get_tree() != null:
		_col_watch_connected = true
		get_tree().node_added.connect(_on_tree_node_added)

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
		"y_trench_south": 3.610,
		"portico": {"min_x": 266.8, "max_x": 293.8, "min_z": 241.5, "max_z": 248.8, "y": 3.700},
		"bridge_sill": {"min_x": 278.7, "max_x": 280.4, "min_z": 248.55, "max_z": 254.4, "y_west": 3.742, "y_east_north": 3.700, "y_east_south": 3.640},
		"north_seam_fill": {"min_x": 267.5, "max_x": 278.8, "min_z": 248.2, "max_z": 249.1, "y_north": 3.700, "y_south": 3.742},
		"forecourt": {"min_x": 278.6, "max_x": 294.8, "min_z": 248.8, "max_z": 255.6},
		"east_trench_deck": {"min_x": 293.3, "max_x": 302.5, "min_z": 236.5, "max_z": 252.2, "y_west": 3.700, "y_vehicle_pad": 3.670, "y_south": 3.610},
		"canal_bridge": {"min_x": 258.5, "max_x": 279.1, "min_z": 248.4, "max_z": 254.6},
		"terrain_cut": {"min_x": 266.5, "max_x": 302.5, "min_z": 241.0, "max_z": 255.8, "bridge_keep_max_x": 279.1, "bridge_keep_min_z": 248.55, "depress_offset": -0.12, "threshold_offset": -0.04},
	}
	return _b01_cfg

func _load_col_cache() -> void:
	if FileAccess.file_exists(PLAZA_COL_CACHE):
		var res := ResourceLoader.load(PLAZA_COL_CACHE)
		if res is Resource and res.get_meta("faces_by_key", null) is Dictionary:
			_col_cache = (res.get_meta("faces_by_key") as Dictionary).duplicate()

## Return target ground elevation across B01 plaza, bridge-head sill, and east trench deck.
func plaza_target_y(x: float, z: float, roads_node: Node = null) -> float:
	var cfg := _load_b01_plaza_cfg()
	var y_ver := float(cfg.get("y_veranda", 3.700))
	var y_br := float(cfg.get("y_bridge_east", 3.742))
	var y_pad := float(cfg.get("y_vehicle_pad", 3.670))
	var y_tr_s := float(cfg.get("y_trench_south", 3.610))
	var ns: Dictionary = cfg.get("north_seam_fill", {})
	if z >= float(ns.get("min_z", 248.2)) and z <= float(ns.get("max_z", 249.1)) and x >= float(ns.get("min_x", 267.5)) and x <= float(ns.get("max_x", 278.8)):
		var t := clampf((z - 248.2) / 0.9, 0.0, 1.0)
		return lerpf(y_ver, y_br, t)
	if z <= 248.80 and x < 293.80:
		return y_ver
	if x >= 293.80:
		var tx := clampf((x - 293.80) / (296.20 - 293.80), 0.0, 1.0)
		var y_top := lerpf(y_ver, y_pad, tx)
		var tz := clampf((z - 248.50) / (252.20 - 248.50), 0.0, 1.0)
		return lerpf(y_top, y_tr_s, tz)
	# Bridge-head sill + forecourt sloping smoothly from portico/bridge lip down to coast_east north curb
	var z_south := _coast_east_north_z(x)
	var edge_y := _sample_coast_edge_y(x, z_south, roads_node)
	var u_sill := clampf((280.40 - x) / (280.40 - 278.70), 0.0, 1.0)
	var tz_fc := clampf((z - 248.80) / maxf(0.35, z_south - 248.80), 0.0, 1.0)
	var y_north := lerpf(y_ver, y_br, u_sill)
	return lerpf(y_north, edge_y, tz_fc)

func _coast_east_north_edge(x: float, roads_node: Node = null) -> Vector2:
	var rn: Node = roads_node
	if rn == null and layer != null:
		rn = layer.get("roads") as Node
	if rn != null and rn.has_method("sample_road_north_edge"):
		var res: Variant = rn.call("sample_road_north_edge", x, "coast_east")
		if res is Dictionary and bool((res as Dictionary).get("hit", false)):
			var d := res as Dictionary
			return Vector2(float(d["z"]), float(d["y"]))
	var z_fb := _coast_east_north_z(x)
	return Vector2(z_fb, _sample_coast_edge_y(x, z_fb + 0.10, rn))

func _tuck_under_roads(p: Vector3, roads_node: Node) -> Vector3:
	if roads_node == null or not roads_node.has_method("sample_road_surface"):
		return p
	var res: Variant = roads_node.call("sample_road_surface", p.x, p.z, ["coast_east", "coast_west", "vehicle_port_access_0"])
	if res is Dictionary and bool((res as Dictionary).get("hit", false)):
		var d := res as Dictionary
		var ed := float(d["edge_dist"])
		var ry := float(d["y"])
		if ed <= 0.16:
			p.y = minf(p.y, ry - 0.060)
		elif ed <= 0.36:
			var w := clampf((0.36 - ed) / 0.20, 0.0, 1.0)
			p.y = minf(p.y, ry - lerpf(0.002, 0.060, w))
		else:
			p.y = minf(p.y, ry + 0.004)
	return p

func _coast_east_north_z(x: float) -> float:
	# Exact north curb of coast_east ([280,252] -> [310,265], half-width 2.8m -> north edge starts (281.113, 249.431), dz/dx = 13/30).
	if x <= 280.40:
		var u := clampf((x - 278.35) / (280.40 - 278.35), 0.0, 1.0)
		return lerpf(254.45, 249.40, u)
	var curb_z := 249.43 + (13.0 / 30.0) * (x - 281.11)
	if x < 281.11:
		var b := clampf((x - 280.40) / (281.11 - 280.40), 0.0, 1.0)
		return lerpf(249.40, curb_z, b)
	return curb_z

func _dist_to_seg_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-6:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _sample_coast_edge_y(x: float, z: float, roads_node: Node = null) -> float:
	var rn: Node = roads_node
	if rn == null and layer != null:
		rn = layer.get("roads") as Node
	if rn != null and rn.has_method("sample_road_edge_y"):
		var v: Variant = rn.call("sample_road_edge_y", x, z, ["coast_east", "coast_west"])
		if v is float and is_finite(float(v)) and float(v) > 2.5 and float(v) < 5.0:
			return float(v)
	# Fallback smooth slope matching verified M1183/coast_east terrain (~3.64..3.61m)
	var t := clampf((x - 280.40) / (294.80 - 280.40), 0.0, 1.0)
	return lerpf(3.640, 3.608, t)

func _build_station_forecourt() -> void:
	_plaza_mesh = MeshInstance3D.new()
	_plaza_mesh.name = "SiteFixMeshStationForecourt"
	_root.add_child(_plaza_mesh)
	_plaza_body = StaticBody3D.new()
	_plaza_body.name = "StationForecourtSupport"
	_plaza_body.collision_layer = 1
	_plaza_body.collision_mask = 0
	_plaza_mesh.add_child(_plaza_body)
	_plaza_shape = CollisionShape3D.new()
	_plaza_body.add_child(_plaza_shape)
	_retaining_mesh = MeshInstance3D.new()
	_retaining_mesh.name = "SiteFixMeshStationRetaining"
	_root.add_child(_retaining_mesh)
	_retaining_shape = CollisionShape3D.new()
	_retaining_shape.name = "StationRetainingCollision"
	_plaza_body.add_child(_retaining_shape)
	_canal_bank_shape = CollisionShape3D.new()
	_canal_bank_shape.name = "StationCanalBankCollision"
	_plaza_body.add_child(_canal_bank_shape)
	sync_forecourt_perimeter()
	_register_forecourt_walkable(Vector3(278.70, 3.700, 248.80), Vector3(302.50, 3.610, 252.20), Vector3(278.70, 3.640, 254.40))

## Rebuild forecourt, bridge-head sill, north bridge seam, and east trench deck stitched to road curb.
func sync_forecourt_perimeter(roads_node: Node = null) -> void:
	if _plaza_mesh == null or not is_instance_valid(_plaza_mesh):
		return
	var cfg := _load_b01_plaza_cfg()
	var y_ver := float(cfg.get("y_veranda", 3.700))
	var y_br := maxf(float(cfg.get("y_bridge_east", 3.748)), 3.748)
	var y_pad := float(cfg.get("y_vehicle_pad", 3.670))
	var y_tr_s := float(cfg.get("y_trench_south", 3.610))

	var paving := MeshLib.new()
	var retaining := MeshLib.new()
	retaining.begin("slate")

	# 1. North Bridge-Seam Fill Strip (bridges veranda 3.700m to canal_bridge north curb 3.748m)
	paving.begin("stone")
	var ns: Dictionary = cfg.get("north_seam_fill", {})
	var ns_x0 := float(ns.get("min_x", 267.50))
	var ns_x1 := float(ns.get("max_x", 278.80))
	var ns_z0 := float(ns.get("min_z", 248.20))
	var ns_z1 := float(ns.get("max_z", 249.10))
	paving.add_quad(
		Vector3(ns_x0, y_ver, ns_z0), Vector3(ns_x1, y_ver, ns_z0),
		Vector3(ns_x1, y_br, ns_z1), Vector3(ns_x0, y_br, ns_z1)
	)

	# 2. West Bridge-Head Stone Sill (tucks west to 278.35 flush with canal bridge deck, tapers cleanly to coast_east at 280.40)
	var bs: Dictionary = cfg.get("bridge_sill", {})
	var bs_x0 := minf(float(bs.get("min_x", 278.35)), 278.35)
	var bs_x1 := float(bs.get("max_x", 280.40))
	var bs_z0 := minf(float(bs.get("min_z", 248.55)), 248.50)
	var bs_z1 := maxf(float(bs.get("max_z", 254.40)), 254.45)
	var rn: Node = roads_node
	if rn == null and layer != null:
		rn = layer.get("roads") as Node
	var edge_280 := _sample_coast_edge_y(bs_x1, 249.40, rn) - 0.002
	var b_n := Vector3(bs_x0, y_br, bs_z0)
	var b_ne := Vector3(bs_x1, y_ver, bs_z0)
	var b_se := _tuck_under_roads(Vector3(bs_x1, edge_280, bs_z1), rn)
	var b_sw := _tuck_under_roads(Vector3(bs_x0, y_br - 0.003, bs_z1), rn)
	paving.begin("stone")
	paving.add_quad(b_n, b_ne, b_se, b_sw)
	retaining.add_quad(b_sw, b_n, b_n + Vector3.DOWN * 1.45, b_sw + Vector3.DOWN * 1.45)
	retaining.add_quad(b_se, b_sw, b_sw + Vector3.DOWN * 1.45, b_se + Vector3.DOWN * 1.45)

	# 3. Tapered South Forecourt (x=280.40..294.80) stitched flush to actual coast_east north curb with under-road tuck lip
	var fc_strips := 16
	var prev_top := Vector3(280.40, y_ver, 248.80)
	var edge0 := _coast_east_north_edge(280.40, rn)
	var zc0 := edge0.x - 0.015
	var prev_bot := Vector3(280.40, edge0.y - 0.002, zc0)
	var prev_tuck := Vector3(280.40, edge0.y - 0.065, zc0 + 0.28)
	for i in range(1, fc_strips + 1):
		var t := float(i) / float(fc_strips)
		var xi := lerpf(280.40, 294.80, t)
		var edge_i := _coast_east_north_edge(xi, rn)
		var zi_curb := edge_i.x - 0.015
		var yi_south := edge_i.y - 0.002
		var cur_top := Vector3(xi, y_ver if xi <= 293.80 else lerpf(y_ver, y_pad, clampf((xi - 293.80) / 1.0, 0.0, 1.0) * 0.45), 248.80)
		var cur_bot := Vector3(xi, yi_south, zi_curb)
		var cur_tuck := Vector3(xi, yi_south - 0.065, zi_curb + 0.28)
		paving.begin("stone")
		paving.add_quad(prev_top, cur_top, cur_bot, prev_bot)
		paving.add_quad(prev_bot, cur_bot, cur_tuck, prev_tuck)
		retaining.add_quad(cur_tuck, prev_tuck, prev_tuck + Vector3.DOWN * 1.65, cur_tuck + Vector3.DOWN * 1.65)
		prev_top = cur_top
		prev_bot = cur_bot
		prev_tuck = cur_tuck

	# 4. East River-Trench Terrace & East Forecourt Wedge (x=293.80..301.20)
	# Bridges portico -> east trench -> b01_vehicle_pad -> coast_east without grass gaps or vertical cliffs.
	var tr: Dictionary = cfg.get("east_trench_deck", {})
	var tr_x0 := maxf(float(tr.get("min_x", 293.30)), 293.80)
	var tr_x1 := float(tr.get("max_x", 302.50))
	var tr_z0 := float(tr.get("min_z", 236.50))
	var tr_mid_x := 295.60
	var pad_z0 := 243.45
	var pad_z1 := 248.30
	var tr_nw := Vector3(tr_x0, y_ver, tr_z0)
	var tr_nm := Vector3(tr_mid_x, y_pad, tr_z0)
	var tr_ne := Vector3(tr_x1, y_pad, tr_z0)
	var tr_pw := Vector3(tr_x0, y_ver, pad_z0)
	var tr_pm := Vector3(tr_mid_x, y_pad, pad_z0)
	var tr_pe := Vector3(tr_x1, y_pad, pad_z0)
	var tr_mw := Vector3(tr_x0, y_ver, 248.80)
	var tr_mm := Vector3(294.80, lerpf(y_ver, y_pad, 0.45), 248.80)
	var tr_mp := Vector3(tr_mid_x, y_pad - 0.004, 248.30)
	paving.begin("stone")
	paving.add_quad(tr_nw, tr_nm, tr_pm, tr_pw)
	paving.add_quad(tr_nm, tr_ne, tr_pe, tr_pm)
	paving.add_quad(tr_pw, tr_pm, tr_mp, tr_mw)
	paving.add_quad(tr_mw, tr_mp, tr_mm, tr_mw) # safe flush west margin
	retaining.add_quad(tr_mw, tr_pw, tr_pw + Vector3.DOWN * 4.2, tr_mw + Vector3.DOWN * 4.2)

	# Subdivided East Wedge (x=294.80..301.20, z=248.30..actual coast_east north curb), tucking -0.060m under vehicle_port_access_0 and coast_east
	var ew_nx := 16
	var ew_nz := 8
	var ew_grid: Array = []
	for ix in range(ew_nx + 1):
		var tx := float(ix) / float(ew_nx)
		var gx := lerpf(294.80, 301.20, tx)
		var z_n := lerpf(248.80, 248.30, clampf((gx - 294.80) / 0.80, 0.0, 1.0))
		var edge_g := _coast_east_north_edge(gx, rn)
		var z_s := edge_g.x - 0.04
		var y_n := lerpf(lerpf(y_ver, y_pad, 0.45), y_pad - 0.003, clampf((gx - 294.80) / 0.80, 0.0, 1.0))
		var y_s := edge_g.y - 0.002
		var col_pts: Array[Vector3] = []
		for iz in range(ew_nz + 1):
			var tz := float(iz) / float(ew_nz)
			var gz := lerpf(z_n, z_s, tz)
			var gy := lerpf(y_n, y_s, tz)
			var gp := _tuck_under_roads(Vector3(gx, gy, gz), rn)
			col_pts.append(gp)
		# Add 1 extra under-tuck vertex row under coast_east
		var tuck_z := z_s + 0.28
		var tuck_y := y_s - 0.065
		col_pts.append(Vector3(gx, tuck_y, tuck_z))
		ew_grid.append(col_pts)
	for ix in range(ew_nx):
		for iz in range(ew_nz + 1):
			paving.add_quad(ew_grid[ix][iz], ew_grid[ix + 1][iz], ew_grid[ix + 1][iz + 1], ew_grid[ix][iz + 1])
		retaining.add_quad(ew_grid[ix + 1][ew_nz + 1], ew_grid[ix][ew_nz + 1], ew_grid[ix][ew_nz + 1] + Vector3.DOWN * 2.2, ew_grid[ix + 1][ew_nz + 1] + Vector3.DOWN * 2.2)

	# 5. Subtle Sandstone Threshold Borders (West bridge-head lip flush at +0.002m)
	paving.begin("sandstone")
	paving.add_quad(
		Vector3(bs_x0, y_br + 0.002, bs_z0), Vector3(bs_x0 + 0.34, y_br - 0.001, bs_z0),
		Vector3(bs_x0 + 0.34, b_sw.y - 0.001, bs_z1), Vector3(bs_x0, b_sw.y + 0.002, bs_z1)
	)

	var surf_kinds: Array[String] = []
	for gk in paving.groups.keys():
		surf_kinds.append(str(gk))
	_plaza_mesh.set_meta("_site_surface_kinds", surf_kinds)
	_plaza_mesh.mesh = paving.build({
		"stone": _mat("C2BFB8"),
		"sandstone": _mat("DFC99B"),
	})
	_retaining_mesh.set_meta("_site_surface_kinds", ["slate"])
	_retaining_mesh.mesh = retaining.build({"slate": _mat("7E828A")})

	if _plaza_shape != null and _plaza_mesh.mesh != null:
		var floor_shape := _plaza_mesh.mesh.create_trimesh_shape()
		floor_shape.backface_collision = true
		_plaza_shape.shape = floor_shape
	if _retaining_mesh.mesh != null:
		var retaining_shape := _retaining_mesh.mesh.create_trimesh_shape()
		retaining_shape.backface_collision = true
		_retaining_shape.shape = retaining_shape


func _register_forecourt_walkable(_northwest: Vector3, _southeast: Vector3, _southwest: Vector3) -> void:
	# Forecourt, bridge sill, and east trench are backed directly by StationForecourtSupport.
	# Avoid mutating bay["deck_areas"] post-SurfaceRoutes.setup() with mismatched sea_y offsets.
	pass


var _patch_queued := false

func _on_dispatch_cell(_cell: Node, _info: Dictionary) -> void:
	if not _patch_queued:
		_patch_queued = true
		call_deferred("_run_queued_patch")


func _on_tree_node_added(node: Node) -> void:
	if node == null or not (node is Node3D) or not is_instance_valid(node):
		return
	var nm: StringName = node.name
	var p := node.get_parent()
	var pnm: StringName = p.name if p != null else &""
	if nm == &"Cell_2_2" or nm == &"Cell_3_2" or pnm == &"Cell_2_2" or pnm == &"Cell_3_2":
		if not _patch_queued:
			_patch_queued = true
			call_deferred("_run_queued_patch")

func _run_queued_patch() -> void:
	_patch_queued = false
	_patch_plaza_terrain_collision()
	_build_canal_bank_collision()

func _build_canal_bank_collision() -> void:
	if _canal_bank_shape == null or _canal_bank_shape.shape != null:
		return
	var cell: Node = layer.world.find_child("Cell_2_2", true, false)
	if cell == null:
		return
	var bank := cell.get_node_or_null("TerrainStrata_2_2/TerrainPartition110_14") as MeshInstance3D
	if bank == null or bank.mesh == null:
		return
	var forecourt: Dictionary = _b01_cfg["forecourt"]
	var sill: Dictionary = _b01_cfg["bridge_sill"]
	var portico: Dictionary = _b01_cfg["portico"]
	var bridge: Dictionary = _b01_cfg["canal_bridge"]
	var split_x := minf(float(sill["min_x"]), float(forecourt["min_x"]))
	var slope := (maxf(float(forecourt["max_z"]), 257.2) - float(sill["max_z"])) / (maxf(float(forecourt["max_x"]), 301.4) - split_x)
	var south := float(portico["max_z"])
	# The west bank begins beyond the portico cut. The east bank starts
	# outside the slanted forecourt cut used by the terrain shader.
	var west: Array[Vector4] = [
		Vector4(1, 0, 0, float(bridge["min_x"])), Vector4(-1, 0, 0, -split_x),
		Vector4(0, 0, 1, south), Vector4(0, 0, -1, -266.0),
	]
	var east: Array[Vector4] = [
		Vector4(1, 0, 0, split_x), Vector4(-1, 0, 0, -float(forecourt["max_x"])),
		Vector4(-slope, 0, 1, float(sill["max_z"]) - slope * split_x),
		Vector4(0, 0, -1, -266.0),
	]
	var below_portico: Array[Vector4] = [
		Vector4(1, 0, 0, float(bridge["min_x"])), Vector4(-1, 0, 0, -split_x),
		Vector4(0, 0, 1, float(bridge["min_z"])), Vector4(0, 0, -1, -south),
		Vector4(0, -1, 0, -2.0),
	]
	var faces := bank.mesh.get_faces()
	var result := PackedVector3Array()
	var transform := bank.global_transform
	for i in range(0, faces.size(), 3):
		var triangle := PackedVector3Array([transform * faces[i], transform * faces[i + 1], transform * faces[i + 2]])
		for planes in [west, east, below_portico]:
			var clipped := triangle
			for plane: Vector4 in planes:
				clipped = _clip_bank_face(clipped, plane)
				if clipped.size() < 3:
					break
			for j in range(1, clipped.size() - 1):
				var a := clipped[0]
				var b := clipped[j]
				var c := clipped[j + 1]
				if (b - a).cross(c - a).length_squared() > 0.000001:
					result.append_array(PackedVector3Array([a, b, c]))
	if result.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(result)
	shape.backface_collision = true
	_canal_bank_shape.shape = shape
	print("B01_CANAL_BANK_COLLISION triangles=", result.size() / 3)

func _clip_bank_face(polygon: PackedVector3Array, plane: Vector4) -> PackedVector3Array:
	var clipped := PackedVector3Array()
	var normal := Vector3(plane.x, plane.y, plane.z)
	var previous := polygon[-1]
	var previous_distance := normal.dot(previous) - plane.w
	for vertex in polygon:
		var distance := normal.dot(vertex) - plane.w
		if (distance >= 0.0) != (previous_distance >= 0.0):
			clipped.append(previous.lerp(vertex, previous_distance / (previous_distance - distance)))
		if distance >= 0.0:
			clipped.append(vertex)
		previous = vertex
		previous_distance = distance
	return clipped

func _patch_plaza_terrain_collision() -> void:
	if layer == null or layer.world == null:
		return
	var cfg := _load_b01_plaza_cfg()
	var cut: Dictionary = cfg.get("terrain_cut", {})
	var cut_x0 := float(cut.get("min_x", 266.5))
	var cut_x1 := float(cut.get("max_x", 302.5))
	var cut_z0 := float(cut.get("min_z", 241.0))
	var cut_z1 := float(cut.get("max_z", 255.8))
	var keep_max_x := float(cut.get("bridge_keep_max_x", 279.1))
	var keep_min_z := float(cut.get("bridge_keep_min_z", 248.55))
	var thresh_off := float(cut.get("threshold_offset", -0.04))
	var depress_off := float(cut.get("depress_offset", -0.12))

	var w_node: Node = layer.world
	for cell_name in ["Cell_2_2", "Cell_3_2"]:
		var cell: Node = w_node.find_child(cell_name, true, false)
		if cell == null:
			continue
		for cs_v in cell.find_children("*", "CollisionShape3D", true, false):
			var cs := cs_v as CollisionShape3D
			if cs == null or cs.disabled or not (cs.shape is ConcavePolygonShape3D):
				continue
			var cid := cs.get_instance_id()
			if _patched_cols.has(cid):
				continue
			var sb := cs.get_parent()
			if sb == null:
				continue
			var sbn := str(sb.name)
			var csn := str(cs.name)
			# Preserve wooden canal bridge (SB950), veranda (SB9488), our own SiteFixes/RoadRebuild/Station, and Z01
			if sbn.contains("@950") or csn.contains("@949") or sbn.contains("@9488") or csn.contains("@9487") \
				or sbn.contains("@33632") or sbn.begins_with("SiteFix") or sbn.begins_with("Station") \
				or sbn.begins_with("Road") or sbn.begins_with("ShallowRiver"):
				_patched_cols[cid] = true
				continue
			if not (sbn.begins_with("Terrain") or sbn.begins_with("_MeshInstance3D") or sbn.contains("Terrain") or sbn.contains("Ribbon") or sbn.contains("StaticBody")):
				continue
			var shape := cs.shape as ConcavePolygonShape3D
			var faces := shape.get_faces()
			if faces.is_empty():
				_patched_cols[cid] = true
				continue
			var orig_rp := str(shape.resource_path)
			if orig_rp.is_empty():
				orig_rp = str(shape.get_meta("_orig_resource_path", cs.get_meta("_orig_resource_path", "")))
			if orig_rp.is_empty():
				orig_rp = "%s/%s/%s" % [cell_name, sbn, csn]
			var xf := cs.global_transform
			var f0: Vector3 = xf * faces[0]
			var cache_key := "%s_%d_%.1f_%.1f" % [cell_name, faces.size(), f0.x, f0.z]
			if _col_cache.has(cache_key) and _col_cache[cache_key] is PackedVector3Array:
				var cached := _col_cache[cache_key] as PackedVector3Array
				if cached.size() == faces.size():
					var uc := shape.duplicate() as ConcavePolygonShape3D
					uc.set_faces(cached)
					uc.backface_collision = true
					uc.set_meta("_orig_resource_path", orig_rp)
					cs.shape = uc
					cs.set_meta("_orig_resource_path", orig_rp)
					cs.set_meta("_plaza_patched", true)
					_patched_cols[cid] = true
					_plaza_colliders_patched += 1
					continue
			var inv_xf := xf.affine_inverse()
			var modified := false
			for idx in range(faces.size()):
				var wp := xf * faces[idx]
				if wp.x < cut_x0 or wp.x > cut_x1 or wp.z < cut_z0 or wp.z > cut_z1 or wp.y < 1.5 or wp.y > 3.95:
					continue
				if wp.x <= keep_max_x and wp.z >= keep_min_z:
					continue
				if wp.x >= 280.40 and wp.x <= 294.80 and wp.z > _coast_east_north_z(wp.x):
					continue
				var py := plaza_target_y(wp.x, wp.z)
				if wp.y > py + thresh_off:
					wp.y = py + depress_off
					faces[idx] = inv_xf * wp
					modified = true
			if modified:
				var unique := shape.duplicate() as ConcavePolygonShape3D
				unique.set_faces(faces)
				unique.backface_collision = true
				unique.set_meta("_orig_resource_path", orig_rp)
				cs.shape = unique
				cs.set_meta("_orig_resource_path", orig_rp)
				cs.set_meta("_plaza_patched", true)
				_col_cache[cache_key] = faces
				_plaza_colliders_patched += 1
			_patched_cols[cid] = true
	if OS.get_cmdline_user_args().has("--rectify-bake") and not _col_cache.is_empty():
		var res := Resource.new()
		res.set_meta("faces_by_key", _col_cache)
		ResourceSaver.save(res, PLAZA_COL_CACHE)


func _mat(hex: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.from_string("#" + hex, Color(0.7, 0.7, 0.7))
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _box(pos: Vector3, size: Vector3, hex: String, solid: bool = false) -> void:
	_mb.begin(hex)
	_mb.box(Transform3D(Basis.IDENTITY, pos), size)
	if solid:
		_bodies.append({"pos": pos, "size": size, "basis": Basis.IDENTITY})

func _ramp_body(a: Vector3, b: Vector3, width: float) -> void:
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var length := flat.length()
	if length < 0.25:
		return
	var dir3 := (b - a).normalized()
	var side := dir3.cross(Vector3.UP).normalized()
	var normal := side.cross(dir3).normalized()
	var basis := Basis(side, normal, dir3)
	if basis.determinant() < 0.0:
		basis = Basis(-side, normal, dir3)
	# 可见踏步
	var n := maxi(3, int(length / 0.42))
	for i in range(n):
		var t := (float(i) + 0.5) / float(n)
		var p := a.lerp(b, t)
		_mb.begin("C9C1AE")
		_mb.box(Transform3D(basis, p), Vector3(width, 0.16, length / float(n) * 1.02))
		built_steps += 1
	# 连续坡面碰撞（楔形凸包，起始端刀口，顶面贴齐踏步顶 +0.08）
	var half := width * 0.5
	var seg_len := a.distance_to(b)
	var pts := PackedVector3Array([
		Vector3(-half, 0.08, 0.0), Vector3(half, 0.08, 0.0),
		Vector3(half, 0.08, seg_len), Vector3(-half, 0.08, seg_len),
		Vector3(-half, -0.18, seg_len), Vector3(half, -0.18, seg_len),
	])
	_bodies.append({"convex": pts, "pos": a, "basis": basis})

func _commit() -> void:
	var mats := {}
	for k in _mb.groups.keys():
		mats[k] = _mat(str(k))
	var mesh: ArrayMesh = _mb.build(mats)
	var mi := MeshInstance3D.new()
	mi.name = "SiteFixMesh"
	mi.mesh = mesh
	_root.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "SiteFixCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	_root.add_child(body)
	for rec in _bodies:
		var cs := CollisionShape3D.new()
		if rec.has("convex"):
			var sh := ConvexPolygonShape3D.new()
			sh.points = rec["convex"]
			cs.shape = sh
			cs.transform = Transform3D(rec["basis"], rec["pos"])
		else:
			var sh2 := BoxShape3D.new()
			sh2.size = rec["size"]
			cs.shape = sh2
			cs.transform = Transform3D(rec["basis"], rec["pos"])
		body.add_child(cs)
	print("SITE_FIXES steps=%d banks=%d edges=%d" % [built_steps, built_banks, built_edges])

# ---------------------------------------------------------------- 门槛

## 花音商店街三处入口共用的 0.24m 门槛：加一段可见石阶 + 连续坡面。
## 已知限制（实测，未修复）：原版地面在 x=-111.9(4.429) → x=-111.4(4.620) 有一级
## 0.19 m 台阶，而玩家 capsule 的跨步能力 < 0.15 m。本坡能把台阶「垫」过去，但
## 是线性坡，在台阶处只有 4.47，仍低于台阶顶，所以通过与否取决于入射角度——
## 表现为 B03 / 商店街口袋广场北侧 间歇性成功（多次实测 68～71/73 波动，非稳定 70/73）。
## 彻底修复需要按台阶轮廓做分段折线坡，本轮未完成，详见验收报告第 9 节。
func _fix_thresholds() -> void:
	# 实测玩家被卡在 (-113.59, 4.157, 217.25)，门口地面 4.6 / 5.6。
	# 起点压到 4.12 并留 3.6m 坡长，避免坡口本身形成新台阶。
	var spots := [
		[Vector3(-114.6, 4.12, 217.2), Vector3(-110.0, 4.62, 217.4), 3.4],
	]
	for s in spots:
		_ramp_body(s[0], s[1], float(s[2]))

# ---------------------------------------------------------------- 河岸石阶

## 沿登记河流每 ~28m 在两岸做可见石阶，水面到岸顶，坡度由实测地形高度决定。
func _fix_river_banks() -> void:
	var w: Node = layer.world
	var spec = w.get("spec")
	if typeof(spec) != TYPE_DICTIONARY:
		return
	var rivers: Array = spec.get("bay_layout", {}).get("rivers", [])
	for r in rivers:
		var pts: Array = r.get("points", [])
		for i in range(pts.size() - 1):
			var a: Array = pts[i]
			var b: Array = pts[i + 1]
			var A := Vector3(float(a[0]), float(a[1]), float(a[2]))
			var B := Vector3(float(b[0]), float(b[1]), float(b[2]))
			var flat := Vector3(B.x - A.x, 0, B.z - A.z)
			var length := flat.length()
			if length < 1.0:
				continue
			var dir := flat / length
			var nrm := dir.cross(Vector3.UP).normalized()
			var samples := maxi(1, int(length / 28.0))
			for k in range(samples):
				var t := (float(k) + 0.5) / float(samples)
				var p := A.lerp(B, t)
				for side in [-1.0, 1.0]:
					var side_f := float(side)
					var offshore: Vector3 = p + nrm * side_f * 3.0
					var bank: Vector3 = p + nrm * side_f * 8.0
					var top := float(w.call("height_at", bank.x, bank.z))
					if top < p.y + 0.45 or top > p.y + 6.0:
						continue
					_ramp_body(Vector3(offshore.x, p.y + 0.05, offshore.z),
							   Vector3(bank.x, top, bank.z), 3.0)
					built_banks += 1
					var bollard_base := Vector3(bank.x, top, bank.z) + nrm.cross(Vector3.UP) * 1.7
					_box(bollard_base + Vector3(0, 0.45, 0),
						 Vector3(0.25, 0.9, 0.25), "8E887A", true)

# ---------------------------------------------------------------- 窄缝封边

## 对 19 栋保留改造建筑的侧向窄缝加贴合可见边界的矮墙（不封主通道）。
func _fix_narrow_gaps() -> void:
	var f := FileAccess.open("res://data/renewal/buildings_0170.json", FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return
	var list: Array = data["buildings"]
	for i in range(list.size()):
		for j in range(i + 1, list.size()):
			var a: Dictionary = list[i]
			var b: Dictionary = list[j]
			var ca: Vector3 = Vector3(float(a["center"][0]), float(a["floor_y"]), float(a["center"][2]))
			var cb: Vector3 = Vector3(float(b["center"][0]), float(b["floor_y"]), float(b["center"][2]))
			if absf(ca.y - cb.y) > 3.0:
				continue
			var gap_x := absf(ca.x - cb.x) - (float(a["w"]) + float(b["w"])) * 0.5
			var gap_z := absf(ca.z - cb.z) - (float(a["d"]) + float(b["d"])) * 0.5
			if gap_x > 0.2 and gap_x < 2.2 and absf(ca.z - cb.z) < (float(a["d"]) + float(b["d"])) * 0.5:
				var mid := (ca + cb) * 0.5
				_box(mid + Vector3(0, 0.55, 0), Vector3(gap_x + 0.1, 1.1, 0.4), "8E887A", true)
				built_edges += 1
			elif gap_z > 0.2 and gap_z < 2.2 and absf(ca.x - cb.x) < (float(a["w"]) + float(b["w"])) * 0.5:
				var mid2 := (ca + cb) * 0.5
				_box(mid2 + Vector3(0, 0.55, 0), Vector3(0.4, 1.1, gap_z + 0.1), "8E887A", true)
				built_edges += 1
