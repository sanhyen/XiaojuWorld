extends Node
## 运行期全局路网清障、廊道设施落地与悬空路灯补柱/壁挂支撑器。
## 自包含挂接于 RenewalLayer，通过 setup(layer) 初始化，不改动 batch3_restyle.gd。
## 注意：绝不向 streamed Cell_* 下增删子节点（避免改变 b3_desc_count），所有新增构件挂在自身 RealityFixtures 下。

const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")

const GRID_CELL_SIZE := 32.0
const RELATIVE_RELOCATE_PAD := 1.30
const MAX_PROP_GROUND_SNAP := 3.50
const WATER_SURFACE_Y := -2.40
const DEEP_WATER_THRESH := 0.35
const SHEER_CLIFF_NY := 0.60

var layer: Node
var world: Node
var stream: Node
var restyle_enabled: bool = not ("--restyle=0" in OS.get_cmdline_user_args())

var _fixtures_root: Node3D
var _mats: Dictionary = {}
var _cell_fixtures: Dictionary = {} # cell_name -> Node3D
var _tracked_cell_names: Dictionary = {}
var _registered_lantern_supports: Dictionary = {} # cell_name -> Array[Vector3]
var _pending_cells: Dictionary = {} # instance_id -> {"node": Node, "added_msec": int}
var _corridor_grid: Dictionary = {} # Vector2i -> Array[Dictionary]
var _corridor_sig: String = ""
var _bldg_grid: Dictionary = {} # Vector2i -> Array[Dictionary]
var _stair_grid: Dictionary = {} # Vector2i -> Array[Dictionary]
var _protection_loaded: bool = false
var _has_b3: bool = false
var _has_b4: bool = false
var _scan_timer: float = 0.0
var _ground_exclude: Array[RID] = []
var _active_cell: WeakRef
var _cell_job: Dictionary = {}

var stats: Dictionary = {
	"cells_cleaned": 0,
	"veg_stripped": 0,
	"veg_relocated": 0,
	"trunks_stripped": 0,
	"water_cliff_stripped": 0,
	"props_grounded": 0,
	"lantern_posts_built": 0,
	"lantern_brackets_built": 0,
	"lanterns_relocated": 0,
	"lanterns_stripped": 0,
	"lantern_posts_skipped": 0,
	"colliders_disabled": 0,
	"road_props_stripped": 0,
	"meshes_hidden": 0,
	"labels_relocated": 0,
}

func setup(p_layer: Node) -> void:
	layer = p_layer
	if layer == null:
		return
	world = layer.get("world")
	stream = layer.get("stream")
	_has_b3 = restyle_enabled and _find_layer_script("batch3_restyle") != null
	_has_b4 = restyle_enabled and _find_layer_script("batch4_restyle") != null
	if _fixtures_root == null:
		_fixtures_root = Node3D.new()
		_fixtures_root.name = "RealityFixtures"
		add_child(_fixtures_root)
	_build_mats()
	_ensure_corridor_index()
	_ensure_protection_index()
	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		disp.call("register_handler", 2, "reality_cleaner", Callable(self, "_on_dispatch_cell_added"), Callable(self, "_on_dispatch_cell_removed"), Rect2i(), true, false, true)
	else:
		if stream != null:
			for c in stream.get_children():
				_track_cell_candidate(c)
			var distant: Node = stream.get_node_or_null("DistantWorld")
			if distant != null:
				for fc in distant.get_children():
					_track_cell_candidate(fc)
		if is_inside_tree():
			var tree: SceneTree = get_tree()
			if not tree.node_added.is_connected(_on_node_added):
				tree.node_added.connect(_on_node_added)
			if not tree.node_removed.is_connected(_on_node_removed):
				tree.node_removed.connect(_on_node_removed)

func _find_layer_script(needle: String) -> Node:
	if layer == null:
		return null
	for child in layer.get_children():
		var scr: Variant = child.get_script()
		if scr is Script:
			var spath: String = str((scr as Script).resource_path).to_lower()
			if spath.contains(needle):
				return child
	return null

func _build_mats() -> void:
	if not _mats.is_empty():
		return
	if restyle_enabled:
		_mats["iron"] = MCTex.get_cached_arch_mat("rc_dark_iron", {
			"tex": "block/polished_andesite.png",
			"tint": Color(0.18, 0.20, 0.22),
			"scale": 1.2,
			"metallic": 0.72,
			"rough": 0.42,
			"spec": 0.48,
			"space_mode": 0,
			"damp_mode": 0,
		})
		_mats["granite"] = MCTex.get_cached_arch_mat("rc_granite_base", {
			"tex": "block/andesite.png",
			"tint": Color(0.70, 0.70, 0.68),
			"scale": 1.2,
			"rough": 0.86,
			"spec": 0.22,
			"space_mode": 0,
			"damp_mode": 0,
		})
	else:
		var m_iron := StandardMaterial3D.new()
		m_iron.albedo_color = Color("#24282c")
		m_iron.metallic = 0.65
		m_iron.roughness = 0.45
		_mats["iron"] = m_iron
		var m_gran := StandardMaterial3D.new()
		m_gran.albedo_color = Color("#7c7a72")
		m_gran.roughness = 0.88
		_mats["granite"] = m_gran

func _is_stream_cell(node: Node) -> bool:
	if node == null or stream == null:
		return false
	var p: Node = node.get_parent()
	if p == null:
		return false
	if p == stream:
		return str(node.name).begins_with("Cell_")
	if p.get_parent() == stream and p.name == &"DistantWorld":
		return str(node.name).begins_with("Far_")
	return false

func _track_cell_candidate(node: Node) -> void:
	if _is_stream_cell(node):
		var id: int = node.get_instance_id()
		_tracked_cell_names[id] = str(node.name)
		if not _pending_cells.has(id):
			_pending_cells[id] = {"node": node, "added_msec": Time.get_ticks_msec()}

func _on_dispatch_cell_added(cell: Node, _info: Dictionary) -> void:
	_track_cell_candidate(cell)


func _on_dispatch_cell_removed(cell: Node, _info: Dictionary) -> void:
	_on_node_removed(cell)


func _on_node_added(node: Node) -> void:
	_track_cell_candidate(node)

func _on_node_removed(node: Node) -> void:
	var id: int = node.get_instance_id()
	if _active_cell != null and _active_cell.get_ref() == node:
		_cell_job.clear()
		_active_cell = null
	if _pending_cells.has(id):
		_pending_cells.erase(id)
	if _tracked_cell_names.has(id):
		_free_cell_fixtures(_tracked_cell_names[id])
		_tracked_cell_names.erase(id)

func _free_cell_fixtures(cname: String) -> void:
	_registered_lantern_supports.erase(cname)
	if _cell_fixtures.has(cname):
		var old_holder: Node3D = _cell_fixtures[cname]
		_cell_fixtures.erase(cname)
		if is_instance_valid(old_holder):
			old_holder.queue_free()

func _process(delta: float) -> void:
	if layer == null or stream == null:
		return
	_scan_timer -= delta
	if _cell_job.is_empty() and _scan_timer > 0.0:
		return
	_scan_timer = 0.10
	if FrameBudget.has_budget(500, 0, "reality"):
		var span := FrameBudget.begin_span()
		_process_pending(false, false, span + FrameBudget.remaining_usec(1100, "reality"))
		FrameBudget.end_span(span, "reality")

## 立刻同步处理全部当前驻留区块，供自动化门禁与诊断脚本调用。
func flush_now(include_raw: bool = true) -> Dictionary:
	if stream == null:
		return stats.duplicate()
	_ensure_corridor_index()
	for c in stream.get_children():
		_track_cell_candidate(c)
	_process_pending(include_raw, true)
	return stats.duplicate()

func has_near_pending(center: Vector3, radius: float) -> bool:
	for entry in _pending_cells.values():
		var cell: Node = entry.node
		if not is_instance_valid(cell) or not str(cell.name).begins_with("Cell_"):
			continue
		var parts := str(cell.name).split("_")
		var cell_center := Vector2((float(parts[1]) + 0.5) * 96.0, (float(parts[2]) + 0.5) * 96.0)
		if cell_center.distance_squared_to(Vector2(center.x, center.z)) <= radius * radius:
			return true
	return false

func _target_stage_for_cell(cell: Node, force_raw: bool, elapsed_msec: int, drain_all: bool = false) -> String:
	var is_far: bool = str(cell.name).begins_with("Far_")
	if cell.has_meta("b4_cell_done"):
		return "b4"
	if cell.has_meta("b3_cell_done"):
		if not _has_b4 or is_far or force_raw or drain_all or elapsed_msec >= 350:
			return "b3"
		return ""
	if not _has_b3 or force_raw or drain_all or elapsed_msec >= 350:
		return "raw"
	return ""

func _process_pending(force_raw: bool, drain_all: bool = false, deadline: int = 0) -> void:
	if _active_cell != null and not is_instance_valid(_active_cell.get_ref()):
		_cell_job.clear()
		_active_cell = null
	if _pending_cells.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	var ids := _pending_cells.keys()
	if _active_cell != null:
		var active_id: int = _active_cell.get_ref().get_instance_id()
		ids.erase(active_id)
		ids.push_front(active_id)
	for id_key in ids:
		var id: int = int(id_key)
		var entry: Dictionary = _pending_cells[id]
		var cell: Node = entry.get("node")
		if not is_instance_valid(cell) or not cell.is_inside_tree():
			_pending_cells.erase(id)
			continue
		if drain_all and str(cell.name).begins_with("Far_") and (_active_cell == null or _active_cell.get_ref() != cell):
			continue
		var elapsed: int = now - int(entry.get("added_msec", now))
		var target_stage: String = _target_stage_for_cell(cell, force_raw, elapsed, drain_all)
		if target_stage.is_empty():
			if _active_cell != null and _active_cell.get_ref() == cell:
				return
			continue
		var done_stage: String = str(cell.get_meta("rc_clean_stage", ""))
		var cur_sig: int = cell.get_child_count()
		var done_sig: int = int(cell.get_meta("rc_clean_child_sig", -1))
		if done_stage != target_stage or cur_sig != done_sig or not _cell_job.is_empty():
			if not _clean_cell(cell, deadline):
				return
			cell.set_meta("rc_clean_stage", target_stage)
			cell.set_meta("rc_clean_child_sig", cell.get_child_count())
		var fully_done: bool = (target_stage == "b4") or (not _has_b4 and target_stage == "b3") or (not _has_b3) or str(cell.name).begins_with("Far_")
		if fully_done:
			_pending_cells.erase(id)
		if not drain_all:
			break

func _v3(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() >= 3:
		var arr: Array = v
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO

func _ensure_corridor_index() -> void:
	if world == null:
		return
	var spec: Variant = world.get("spec")
	var bay: Dictionary = spec.get("bay_layout") if spec != null and spec.get("bay_layout") is Dictionary else {}
	var roads: Array = bay.get("roads", [])
	var rebuilt_var: Variant = world.get_meta("rebuilt_road_corridors") if world.has_meta("rebuilt_road_corridors") else null
	var rebuilt_roads: Array = rebuilt_var if rebuilt_var is Array else []
	var sw_raw: Variant = bay.get("sea_walk", {})
	var sea_walk: Array = sw_raw.get("routes", []) if sw_raw is Dictionary else (sw_raw if sw_raw is Array else [])
	var sw_default_w: float = float(sw_raw.get("width", 4.6)) if sw_raw is Dictionary else 4.6
	var surf: Node = layer.get("surfaces") if layer != null else null
	var surf_rows: Array = []
	if surf != null:
		if surf.has_method("get_corridor_segments"):
			var got_s: Variant = surf.call("get_corridor_segments")
			if got_s is Array:
				surf_rows = got_s
		elif surf.get("paths") is Array:
			surf_rows = surf.get("paths")
	var sky_isl: Node = layer.get("sky_island") if layer != null else null
	var sky_rows: Array = []
	if sky_isl != null and sky_isl.has_method("get_corridor_segments"):
		var got_sky: Variant = sky_isl.call("get_corridor_segments")
		if got_sky is Array:
			sky_rows = got_sky
	var travel: Node = layer.get("travel_play") if layer != null else null
	var tp_links: Array = travel.get("links") if travel != null and travel.get("links") is Array else []
	var bridges_p: Node = layer.get("bridges_and_paths") if layer != null else null
	var bridge_rows: Array = []
	if bridges_p != null and bridges_p.has_method("get_corridor_segments"):
		var got_br: Variant = bridges_p.call("get_corridor_segments")
		if got_br is Array:
			bridge_rows = got_br
	var sig: String = "%d|%d|%d|%d|%d|%d|%d" % [rebuilt_roads.size(), roads.size(), sea_walk.size(), surf_rows.size(), sky_rows.size(), tp_links.size(), bridge_rows.size()]
	if sig == _corridor_sig and not _corridor_grid.is_empty():
		return
	_corridor_sig = sig
	_corridor_grid.clear()
	if not rebuilt_roads.is_empty():
		for rr in rebuilt_roads:
			if not (rr is Dictionary):
				continue
			var rdict: Dictionary = rr
			var pts_var: Variant = rdict.get("points", [])
			var w: float = float(rdict.get("width", 4.0))
			var is_bridge: bool = bool(rdict.get("bridge", false))
			var rname: String = str(rdict.get("id", "road"))
			var cnt: int = pts_var.size() if (pts_var is Array or pts_var is PackedVector3Array) else 0
			for i in range(cnt - 1):
				var p0: Vector3 = _v3(pts_var[i])
				var p1: Vector3 = _v3(pts_var[i + 1])
				_add_corridor_segment(p0.x, p0.z, p0.y, p1.x, p1.z, p1.y, w, is_bridge, true, "road", rname)
	else:
		for r in roads:
			if not (r is Dictionary):
				continue
			var rdict: Dictionary = r
			var pts: Array = rdict.get("points", [])
			var w: float = float(rdict.get("width", 4.0))
			var is_bridge: bool = bool(rdict.get("bridge", false))
			var rname: String = str(rdict.get("name", rdict.get("id", "road")))
			for i in range(pts.size() - 1):
				var p0: Vector3 = _v3(pts[i])
				var p1: Vector3 = _v3(pts[i + 1])
				var ay: float = p0.y if is_bridge else _height_at(p0.x, p0.z)
				var by: float = p1.y if is_bridge else _height_at(p1.x, p1.z)
				_add_corridor_segment(p0.x, p0.z, ay, p1.x, p1.z, by, w, is_bridge, is_bridge, "road", rname)
	for sw in sea_walk:
		if not (sw is Dictionary):
			continue
		var sdict: Dictionary = sw
		var pts_sw: Array = sdict.get("points", [])
		var w_sw: float = float(sdict.get("width", sw_default_w))
		var sw_name: String = str(sdict.get("name", sdict.get("id", "sea_walk")))
		for i in range(pts_sw.size() - 1):
			var p0: Vector3 = _v3(pts_sw[i])
			var p1: Vector3 = _v3(pts_sw[i + 1])
			_add_corridor_segment(p0.x, p0.z, p0.y - 2.4, p1.x, p1.z, p1.y - 2.4, w_sw, true, true, "sea_walk", sw_name)
	for row in surf_rows:
		if not (row is Dictionary):
			continue
		var srow: Dictionary = row
		var line: Variant = srow.get("points")
		if line == null:
			continue
		var kind: String = str(srow.get("kind", "surface"))
		var label: String = str(srow.get("label", kind))
		var w_sf: float = float(srow.get("width", 4.0))
		var elev: bool = bool(srow.get("elevated", kind in ["cloud", "wood", "stone", "bridge"]))
		var count: int = line.size()
		for i in range(count - 1):
			var p0: Vector3 = line[i]
			var p1: Vector3 = line[i + 1]
			_add_corridor_segment(p0.x, p0.z, p0.y, p1.x, p1.z, p1.y, w_sf, elev, true, kind, label)
	for row_sky in sky_rows:
		if not (row_sky is Dictionary):
			continue
		var skyrow: Dictionary = row_sky
		var sline: Variant = skyrow.get("points")
		if sline == null:
			continue
		var sw_k: String = str(skyrow.get("kind", "bridge"))
		var sw_lbl: String = str(skyrow.get("label", "sky_island"))
		var sw_w: float = float(skyrow.get("width", 8.0))
		var scount: int = sline.size()
		for i in range(scount - 1):
			var p0: Vector3 = sline[i]
			var p1: Vector3 = sline[i + 1]
			_add_corridor_segment(p0.x, p0.z, p0.y, p1.x, p1.z, p1.y, sw_w, true, true, sw_k, sw_lbl)
	for link in tp_links:
		if not (link is Dictionary):
			continue
		var ldict: Dictionary = link
		if not (ldict.has("a") and ldict.has("b")):
			continue
		var a: Vector3 = _v3(ldict["a"])
		var b: Vector3 = _v3(ldict["b"])
		_add_corridor_segment(a.x, a.z, a.y, b.x, b.z, b.y, float(ldict.get("width", 3.0)), false, true, "travel_link", str(ldict.get("label", "travel_link")))
	for row_br in bridge_rows:
		if not (row_br is Dictionary):
			continue
		var brow: Dictionary = row_br
		var bline: Variant = brow.get("points")
		if bline == null:
			continue
		var br_k: String = str(brow.get("kind", "bridge"))
		var br_lbl: String = str(brow.get("label", brow.get("id", "bridge")))
		var br_w: float = float(brow.get("width", 4.4))
		var bcount: int = bline.size() if (bline is Array or bline is PackedVector3Array) else 0
		for i in range(bcount - 1):
			var p0: Vector3 = _v3(bline[i])
			var p1: Vector3 = _v3(bline[i + 1])
			_add_corridor_segment(p0.x, p0.z, p0.y, p1.x, p1.z, p1.y, br_w, true, true, br_k, br_lbl)

func _add_corridor_segment(ax: float, az: float, ay: float, bx: float, bz: float, by: float, width: float, elevated: bool, use_authored_y: bool, kind: String, seg_name: String) -> void:
	var a2 := Vector2(ax, az)
	var b2 := Vector2(bx, bz)
	if a2.distance_squared_to(b2) < 0.0001:
		return
	var hw: float = width * 0.5
	var pad: float = hw + 13.5
	var minx: float = minf(ax, bx) - pad
	var maxx: float = maxf(ax, bx) + pad
	var minz: float = minf(az, bz) - pad
	var maxz: float = maxf(az, bz) + pad
	var seg := {
		"a2": a2,
		"b2": b2,
		"ay": ay,
		"by": by,
		"hw": hw,
		"elevated": elevated,
		"authored_y": use_authored_y,
		"kind": kind,
		"name": seg_name,
		"minx": minx,
		"maxx": maxx,
		"minz": minz,
		"maxz": maxz,
	}
	var gx0: int = floori(minx / GRID_CELL_SIZE)
	var gx1: int = floori(maxx / GRID_CELL_SIZE)
	var gz0: int = floori(minz / GRID_CELL_SIZE)
	var gz1: int = floori(maxz / GRID_CELL_SIZE)
	for gx in range(gx0, gx1 + 1):
		for gz in range(gz0, gz1 + 1):
			var key := Vector2i(gx, gz)
			if not _corridor_grid.has(key):
				var bucket: Array = []
				_corridor_grid[key] = bucket
			(_corridor_grid[key] as Array).append(seg)

func query_corridor_close(wp: Vector3) -> Dictionary:
	return query_corridor(wp, 0.85)

func query_corridor(wp: Vector3, extra_margin: float = 12.0) -> Dictionary:
	if _corridor_grid.is_empty():
		_ensure_corridor_index()
	var key := Vector2i(floori(wp.x / GRID_CELL_SIZE), floori(wp.z / GRID_CELL_SIZE))
	var cand: Variant = _corridor_grid.get(key)
	if not (cand is Array):
		return {}
	var p2 := Vector2(wp.x, wp.z)
	var best_score: float = 1e9
	var best := {}
	for item in (cand as Array):
		var seg: Dictionary = item
		if wp.x < float(seg["minx"]) or wp.x > float(seg["maxx"]) or wp.z < float(seg["minz"]) or wp.z > float(seg["maxz"]):
			continue
		var a2: Vector2 = seg["a2"]
		var b2: Vector2 = seg["b2"]
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(p2, a2, b2)
		var dist_xz: float = p2.distance_to(near)
		var hw: float = float(seg["hw"])
		var clearance_ratio: float = dist_xz - hw
		if clearance_ratio > extra_margin or clearance_ratio >= best_score:
			continue
		var road_y: float = 0.0
		if bool(seg["authored_y"]):
			var seg_len: float = maxf(0.001, a2.distance_to(b2))
			var t: float = clampf(a2.distance_to(near) / seg_len, 0.0, 1.0)
			road_y = lerpf(float(seg["ay"]), float(seg["by"]), t)
		else:
			road_y = _height_at(near.x, near.y)
		# 若上下有多层立交/空中栈道，优先匹配高度最接近的层
		var dy: float = absf(wp.y - road_y)
		var score: float = clearance_ratio + maxf(0.0, dy - 3.0) * 0.85
		if score < best_score:
			best_score = score
			var dir2: Vector2 = p2 - near
			var out_xz := Vector2(dir2.x, dir2.y).normalized() if dir2.length_squared() > 0.0001 else Vector2((b2 - a2).y, -(b2 - a2).x).normalized()
			best = {
				"dist_xz": dist_xz,
				"hw": hw,
				"road_y": road_y,
				"elevated": bool(seg["elevated"]),
				"kind": str(seg["kind"]),
				"name": str(seg["name"]),
				"near_xz": near,
				"out_xz": out_xz,
			}
	return best

func _add_grid_box(grid: Dictionary, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float) -> void:
	var box := {"x0": x0, "x1": x1, "z0": z0, "z1": z1, "y0": y0, "y1": y1}
	var gx0: int = floori((x0 - 1.0) / GRID_CELL_SIZE)
	var gx1: int = floori((x1 + 1.0) / GRID_CELL_SIZE)
	var gz0: int = floori((z0 - 1.0) / GRID_CELL_SIZE)
	var gz1: int = floori((z1 + 1.0) / GRID_CELL_SIZE)
	for gx in range(gx0, gx1 + 1):
		for gz in range(gz0, gz1 + 1):
			var key := Vector2i(gx, gz)
			if not grid.has(key):
				var bucket: Array = []
				grid[key] = bucket
			(grid[key] as Array).append(box)

func _add_stair_polyline(pts_var: Variant, sea_y: float) -> void:
	if not (pts_var is Array):
		return
	var pts: Array = pts_var
	var half_w: float = 1.75
	for i in range(pts.size() - 1):
		var p0: Vector3 = _v3(pts[i])
		var p1: Vector3 = _v3(pts[i + 1])
		_add_grid_box(
			_stair_grid,
			minf(p0.x, p1.x) - half_w, maxf(p0.x, p1.x) + half_w,
			minf(p0.z, p1.z) - half_w, maxf(p0.z, p1.z) + half_w,
			minf(p0.y, p1.y) + sea_y - 1.2, maxf(p0.y, p1.y) + sea_y + 3.0
		)

func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed as Dictionary if parsed is Dictionary else {}

func _ensure_protection_index() -> void:
	if _protection_loaded:
		return
	_protection_loaded = true
	_bldg_grid.clear()
	_stair_grid.clear()
	var bay: Dictionary = {}
	if world != null:
		var spec: Variant = world.get("spec")
		if spec != null and spec.get("bay_layout") is Dictionary:
			bay = spec.get("bay_layout")
	if bay.is_empty():
		bay = _load_json_dict("res://data/world_layout_bay_v1.json")
	var sea_y: float = float(bay.get("sea_y", WATER_SURFACE_Y))
	var seen_ids: Dictionary = {}
	var demolished_ids := {
		"H14": true, "BAKERY": true, "LISTENING_WEST": true, "LISTENING_EAST": true,
		"THEME_EVERYDAY": true, "CRAFT": true, "H13": true, "THEME_WAITING": true,
		"THEME_FROST": true, "THEME_BLOSSOM": true, "H10": true, "AZURE_VIEW": true,
		"CASTLE_PAPER": true, "CASTLE_CLOTH": true,
	}

	# 1. creative_places (83 buildings, world Y)
	for cp_v in bay.get("creative_places", []):
		if not (cp_v is Dictionary):
			continue
		var cp: Dictionary = cp_v
		var cid: String = str(cp.get("id", ""))
		if not cid.is_empty():
			seen_ids[cid] = true
			if demolished_ids.has(cid):
				continue
		var c: Vector3 = _v3(cp.get("center", []))
		var sv: Variant = cp.get("size", [])
		if not (sv is Array) or (sv as Array).size() < 2:
			continue
		var sx: float = float((sv as Array)[0]) * 0.5
		var sz: float = float((sv as Array)[1]) * 0.5
		var top_pad: float = 46.5 if cid == "CASTLE_MAIN" else 14.0
		_add_grid_box(_bldg_grid, c.x - sx, c.x + sx, c.z - sz, c.z + sz, c.y - 2.0, c.y + top_pad)

	# 2. buildings_0170.json (20 main buildings, world Y)
	var b170: Dictionary = _load_json_dict("res://data/renewal/buildings_0170.json")
	for bb_v in b170.get("buildings", []):
		if not (bb_v is Dictionary):
			continue
		var bb: Dictionary = bb_v
		var bid: String = str(bb.get("id", ""))
		if not bid.is_empty():
			seen_ids[bid] = true
			if demolished_ids.has(bid):
				continue
		var c: Vector3 = _v3(bb.get("center", []))
		var hx: float = float(bb.get("w", 0.0)) * 0.5
		var hz: float = float(bb.get("d", 0.0)) * 0.5
		var h: float = float(bb.get("h", 8.0))
		var fy: float = float(bb.get("floor_y", c.y))
		if hx > 0.1 and hz > 0.1:
			_add_grid_box(_bldg_grid, c.x - hx, c.x + hx, c.z - hz, c.z + hz, fy - 1.5, fy + h + 2.0)

	# 3. building_style_assignment_v13.json (fallback for any ID not yet registered)
	var bsa: Dictionary = _load_json_dict("res://data/building_style_assignment_v13.json")
	var bsa_map: Variant = bsa.get("buildings", {})
	if bsa_map is Dictionary:
		for bk in (bsa_map as Dictionary).keys():
			var bid: String = str(bk)
			if seen_ids.has(bid) or demolished_ids.has(bid):
				seen_ids[bid] = true
				continue
			var bv: Variant = (bsa_map as Dictionary)[bk]
			if not (bv is Dictionary):
				continue
			var c: Vector3 = _v3((bv as Dictionary).get("center", []))
			_add_grid_box(_bldg_grid, c.x - 6.0, c.x + 6.0, c.z - 6.0, c.z + 6.0, c.y - 2.0, c.y + 14.0)
			seen_ids[bid] = true

	# 4. living_houses (14, sea-level Y + exterior stairs)
	for lh_v in bay.get("living_houses", []):
		if not (lh_v is Dictionary):
			continue
		var lh: Dictionary = lh_v
		var c: Vector3 = _v3(lh.get("center", []))
		var sv: Variant = lh.get("size", [])
		if sv is Array and (sv as Array).size() >= 2:
			var sx: float = float((sv as Array)[0]) * 0.5
			var sz: float = float((sv as Array)[1]) * 0.5
			var wy: float = c.y + sea_y
			_add_grid_box(_bldg_grid, c.x - sx, c.x + sx, c.z - sz, c.z + sz, wy - 2.0, wy + 12.0)
		_add_stair_polyline(lh.get("stairs", []), sea_y)

	# 5. annexes (10 dict entries, sea-level Y + exterior stairs)
	var annexes_v: Variant = bay.get("annexes", {})
	if annexes_v is Dictionary:
		for ak in (annexes_v as Dictionary).keys():
			var av: Variant = (annexes_v as Dictionary)[ak]
			if not (av is Dictionary):
				continue
			var an: Dictionary = av
			var c: Vector3 = _v3(an.get("center", []))
			var hx: float = float(an.get("width", 8.4)) * 0.5
			var hz: float = float(an.get("depth", 8.4)) * 0.5
			var wy: float = c.y + sea_y
			_add_grid_box(_bldg_grid, c.x - hx, c.x + hx, c.z - hz, c.z + hz, wy - 2.0, wy + 12.0)
			_add_stair_polyline(an.get("stairs", []), sea_y)

	# 6. theme_rooms (6) & street_wings (4)
	for list_key in ["theme_rooms", "street_wings"]:
		for item_v in bay.get(list_key, []):
			if not (item_v is Dictionary):
				continue
			var item: Dictionary = item_v
			var c: Vector3 = _v3(item.get("center", []))
			var sv: Variant = item.get("size", [])
			if sv is Array and (sv as Array).size() >= 2:
				var sx: float = float((sv as Array)[0]) * 0.5
				var sz: float = float((sv as Array)[1]) * 0.5
				var wy: float = c.y + sea_y
				_add_grid_box(_bldg_grid, c.x - sx, c.x + sx, c.z - sz, c.z + sz, wy - 2.0, wy + 12.0)

	# 7. shelters (5, world Y)
	for sh_v in bay.get("shelters", []):
		if not (sh_v is Dictionary):
			continue
		var sh: Dictionary = sh_v
		var cx: float = float(sh.get("x", 0.0))
		var cy: float = float(sh.get("y", 0.0))
		var cz: float = float(sh.get("z", 0.0))
		var hx: float = float(sh.get("w", 8.0)) * 0.5
		var hz: float = float(sh.get("d", 8.0)) * 0.5
		var h: float = float(sh.get("h", 3.2))
		_add_grid_box(_bldg_grid, cx - hx, cx + hx, cz - hz, cz + hz, cy - 2.5, cy + h + 2.5)

	# 8. cliff_district buildings (6), tunnel arch & exterior stairs
	var cliff_v: Variant = bay.get("cliff_district", {})
	if cliff_v is Dictionary:
		var cliff: Dictionary = cliff_v
		for cb_v in cliff.get("buildings", []):
			if not (cb_v is Dictionary):
				continue
			var cb: Dictionary = cb_v
			var c: Vector3 = _v3(cb.get("center", []))
			var sv: Variant = cb.get("size", [])
			if sv is Array and (sv as Array).size() >= 2:
				var sx: float = float((sv as Array)[0]) * 0.5
				var sz: float = float((sv as Array)[1]) * 0.5
				var wy: float = c.y + sea_y
				_add_grid_box(_bldg_grid, c.x - sx, c.x + sx, c.z - sz, c.z + sz, wy - 2.0, wy + 12.0)
			_add_stair_polyline(cb.get("stairs", []), sea_y)
		var cstairs_v: Variant = cliff.get("stairs", {})
		if cstairs_v is Dictionary:
			for sk in (cstairs_v as Dictionary).keys():
				_add_stair_polyline((cstairs_v as Dictionary)[sk], sea_y)
		var tun_v: Variant = cliff.get("tunnel", {})
		if tun_v is Dictionary and (tun_v as Dictionary).has("a") and (tun_v as Dictionary).has("b"):
			var tun: Dictionary = tun_v
			var ta: Vector3 = _v3(tun["a"])
			var tb: Vector3 = _v3(tun["b"])
			var tw: float = float(tun.get("width", 3.2)) * 0.5 + 1.4
			var th: float = float(tun.get("height", 3.8))
			_add_grid_box(
				_bldg_grid,
				minf(ta.x, tb.x) - 1.5, maxf(ta.x, tb.x) + 1.5,
				minf(ta.z, tb.z) - tw, maxf(ta.z, tb.z) + tw,
				minf(ta.y, tb.y) + sea_y - 1.5, maxf(ta.y, tb.y) + sea_y + th + 3.0
			)

	# 9. island2 buildings (6)
	var isl2_v: Variant = bay.get("island2", {})
	if isl2_v is Dictionary:
		for ib_v in (isl2_v as Dictionary).get("buildings", []):
			if not (ib_v is Dictionary):
				continue
			var ib: Dictionary = ib_v
			var c: Vector3 = _v3(ib.get("center", []))
			var sv: Variant = ib.get("size", [])
			if sv is Array and (sv as Array).size() >= 2:
				var sx: float = float((sv as Array)[0]) * 0.5
				var sz: float = float((sv as Array)[1]) * 0.5
				var wy: float = c.y + sea_y
				_add_grid_box(_bldg_grid, c.x - sx, c.x + sx, c.z - sz, c.z + sz, wy - 2.0, wy + 12.0)

func _hit_grid_box(grid: Dictionary, wp: Vector3, pad_xz: float, pad_y: float = 0.5) -> bool:
	var key := Vector2i(floori(wp.x / GRID_CELL_SIZE), floori(wp.z / GRID_CELL_SIZE))
	var cand: Variant = grid.get(key)
	if not (cand is Array):
		return false
	for bv in (cand as Array):
		var b: Dictionary = bv
		if wp.x >= float(b["x0"]) - pad_xz and wp.x <= float(b["x1"]) + pad_xz \
			and wp.z >= float(b["z0"]) - pad_xz and wp.z <= float(b["z1"]) + pad_xz \
			and wp.y >= float(b["y0"]) - pad_y and wp.y <= float(b["y1"]) + pad_y:
			return true
	return false

func _in_building_or_stair(wp: Vector3, pad_bldg: float = 0.45, pad_stair: float = 0.35) -> bool:
	if not _protection_loaded:
		_ensure_protection_index()
	if _hit_grid_box(_bldg_grid, wp, pad_bldg, 0.6):
		return true
	if _hit_grid_box(_stair_grid, wp, pad_stair, 0.6):
		return true
	return false

func _is_protected_monument(wp: Vector3) -> bool:
	# Z01 纪念章台柱 (294.5, 252.0) 与 P140_BOARD_Z01 展板 (283.3, 243.75)
	if Vector2(wp.x - 294.5, wp.z - 252.0).length() < 2.5:
		return true
	if Vector2(wp.x - 283.3, wp.z - 243.75).length() < 2.5:
		return true
	return false

## coast_west 主干道中线 (-119.6, 204.2) 处精准放行，避免 LISTENING_WEST 北缘保护框误留阻断主路中线的旧柜台/展板。
func _is_coast_west_centerline_intrusion(wp: Vector3) -> bool:
	return Vector2(wp.x + 119.6, wp.z - 204.2).length() <= 1.25 and wp.y >= 3.4 and wp.y <= 7.2

func _is_door_or_approach_road(road_name: String) -> bool:
	return road_name.ends_with("_door") or road_name.contains("annex_approach") \
		or road_name.begins_with("house_H") or road_name == "原有露台" or road_name == "原有栈道"

## 查询点是否落在开放非桥道路（kind == "road", elevated == false，排除原有露台/原有栈道）。
func _query_open_road(wp: Vector3, extra_margin: float = 0.25, allow_approaches: bool = false) -> Dictionary:
	if _corridor_grid.is_empty():
		_ensure_corridor_index()
	var key := Vector2i(floori(wp.x / GRID_CELL_SIZE), floori(wp.z / GRID_CELL_SIZE))
	var cand: Variant = _corridor_grid.get(key)
	if not (cand is Array):
		return {}
	var p2 := Vector2(wp.x, wp.z)
	var best_score: float = 1e9
	var best := {}
	for item in (cand as Array):
		var seg: Dictionary = item
		if bool(seg["elevated"]) or str(seg["kind"]) != "road":
			continue
		var rname: String = str(seg["name"])
		if rname == "原有露台" or rname == "原有栈道":
			continue
		if not allow_approaches and _is_door_or_approach_road(rname):
			continue
		if wp.x < float(seg["minx"]) or wp.x > float(seg["maxx"]) or wp.z < float(seg["minz"]) or wp.z > float(seg["maxz"]):
			continue
		var a2: Vector2 = seg["a2"]
		var b2: Vector2 = seg["b2"]
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(p2, a2, b2)
		var dist_xz: float = p2.distance_to(near)
		var hw: float = float(seg["hw"])
		var clearance_ratio: float = dist_xz - hw
		if clearance_ratio > extra_margin or clearance_ratio >= best_score:
			continue
		var road_y: float = 0.0
		if bool(seg["authored_y"]):
			var seg_len: float = maxf(0.001, a2.distance_to(b2))
			var t: float = clampf(a2.distance_to(near) / seg_len, 0.0, 1.0)
			road_y = lerpf(float(seg["ay"]), float(seg["by"]), t)
		else:
			road_y = _height_at(near.x, near.y)
		var dy: float = absf(wp.y - road_y)
		if dy > 4.8:
			continue
		var score: float = clearance_ratio + maxf(0.0, dy - 3.0) * 0.85
		if score < best_score:
			best_score = score
			var dir2: Vector2 = p2 - near
			var out_xz := Vector2(dir2.x, dir2.y).normalized() if dir2.length_squared() > 0.0001 else Vector2((b2 - a2).y, -(b2 - a2).x).normalized()
			best = {
				"dist_xz": dist_xz,
				"hw": hw,
				"road_y": road_y,
				"elevated": false,
				"kind": "road",
				"name": rname,
				"near_xz": near,
				"out_xz": out_xz,
			}
	return best

## 查询点是否侵入任何道路或桥梁走廊（排除原有露台/原有栈道）；若同时重叠桥梁则优先返回 elevated=true。
func _query_corridor_blocking(wp: Vector3, pad: float = 0.65) -> Dictionary:
	if _corridor_grid.is_empty():
		_ensure_corridor_index()
	var key := Vector2i(floori(wp.x / GRID_CELL_SIZE), floori(wp.z / GRID_CELL_SIZE))
	var cand: Variant = _corridor_grid.get(key)
	if not (cand is Array):
		return {}
	var p2 := Vector2(wp.x, wp.z)
	var best_score: float = 1e9
	var best := {}
	var hit_bridge := false
	for item in (cand as Array):
		var seg: Dictionary = item
		var rname: String = str(seg["name"])
		if rname == "原有露台" or rname == "原有栈道":
			continue
		var kind: String = str(seg["kind"])
		var elev: bool = bool(seg["elevated"])
		if not elev and kind != "road" and kind != "sea_walk" and kind != "travel_link":
			continue
		if wp.x < float(seg["minx"]) or wp.x > float(seg["maxx"]) or wp.z < float(seg["minz"]) or wp.z > float(seg["maxz"]):
			continue
		var a2: Vector2 = seg["a2"]
		var b2: Vector2 = seg["b2"]
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(p2, a2, b2)
		var dist_xz: float = p2.distance_to(near)
		var hw: float = float(seg["hw"])
		if dist_xz > hw + pad:
			continue
		var road_y: float = 0.0
		if bool(seg["authored_y"]):
			var seg_len: float = maxf(0.001, a2.distance_to(b2))
			var t: float = clampf(a2.distance_to(near) / seg_len, 0.0, 1.0)
			road_y = lerpf(float(seg["ay"]), float(seg["by"]), t)
		else:
			road_y = _height_at(near.x, near.y)
		var dy: float = absf(wp.y - road_y)
		if dy > 4.8:
			continue
		var score: float = (dist_xz - hw) + maxf(0.0, dy - 3.0) * 0.85
		if elev and not hit_bridge:
			hit_bridge = true
			best_score = score
		elif not elev and hit_bridge:
			continue
		elif score >= best_score:
			continue
		else:
			best_score = score
		var dir2: Vector2 = p2 - near
		var out_xz := Vector2(dir2.x, dir2.y).normalized() if dir2.length_squared() > 0.0001 else Vector2((b2 - a2).y, -(b2 - a2).x).normalized()
		best = {
			"dist_xz": dist_xz,
			"hw": hw,
			"road_y": road_y,
			"elevated": elev,
			"kind": kind,
			"name": rname,
			"near_xz": near,
			"out_xz": out_xz,
		}
	return best

func _find_safe_lamp_shoulder(space_state: PhysicsDirectSpaceState3D, corr: Dictionary, wp: Vector3, target_pad: float = 1.05) -> Dictionary:
	if bool(corr.get("elevated", false)):
		return {"ok": false}
	var near: Vector2 = corr["near_xz"]
	var out_xz: Vector2 = corr["out_xz"]
	if out_xz.length_squared() < 0.0001:
		out_xz = Vector2(1.0, 0.0)
	var hw: float = float(corr["hw"])
	var road_y: float = float(corr["road_y"])
	var apron := SiteClear.b01_apron_bounds()
	for side_sign in [1.0, -1.0]:
		var dir_xz: Vector2 = out_xz * float(side_sign)
		for pad_try in [target_pad, target_pad + 0.35]:
			var dst2: Vector2 = near + dir_xz * (hw + float(pad_try))
			if dst2.x >= apron[0].x - 1.0 and dst2.x <= apron[1].x + 1.0 \
				and dst2.y >= apron[0].z - 1.0 and dst2.y <= apron[1].z + 1.0:
				continue
			var probe := Vector3(dst2.x, maxf(wp.y, road_y + 1.0), dst2.y)
			if _is_protected_monument(probe) or _in_building_or_stair(probe, 0.55, 0.45):
				continue
			if not _query_corridor_blocking(probe, 0.70).is_empty():
				continue
			var gs: Dictionary = _ground_sample(space_state, probe, 7.5, true)
			var gy: float = float(gs["y"])
			if gy < WATER_SURFACE_Y + 0.15 or float(gs["ny"]) < 0.60:
				continue
			if absf(gy - road_y) > 3.5:
				continue
			return {"ok": true, "xz": dst2, "gy": gy}
	return {"ok": false}

func _world_aabb(xf: Transform3D, aabb: AABB) -> AABB:
	var out := AABB()
	var first := true
	for dx in [0.0, aabb.size.x]:
		for dy in [0.0, aabb.size.y]:
			for dz in [0.0, aabb.size.z]:
				var p: Vector3 = xf * (aabb.position + Vector3(float(dx), float(dy), float(dz)))
				if first:
					out = AABB(p, Vector3.ZERO)
					first = false
				else:
					out = out.expand(p)
	return out

func _is_ignored_legacy_node_name(nm: String) -> bool:
	var low: String = nm.to_lower()
	return low.begins_with("terrain") or low.begins_with("road") or low.begins_with("paving") \
		or low.begins_with("water") or low.begins_with("river") or low.begins_with("ocean") \
		or low.begins_with("farstrata") or low.begins_with("nearshore") or low.begins_with("shallowriver") \
		or low.contains("roadrebuild") or low.contains("roadart") or low.contains("sitefix") \
		or low.contains("passability") or low.contains("routesupports") or low.contains("support_") \
		or low.contains("station") or low.contains("islandarch") or low.contains("fairy") \
		or low.contains("castlemain") \
		or low.contains("coral") or low.contains("sky") or low.contains("travelplay") \
		or low.contains("interislandbridge") or low.contains("shanhai") or low.contains("wheel") \
		or low.contains("vehicle") or low.contains("baylife") or low.contains("portal") \
		or low.contains("boat") or low.contains("fixture")

func _is_approach_obstructive_prop_size(sz: Vector3) -> bool:
	# 建筑入户/门前支路上仅禁明显独立路障家具/牌柱，绝不碰建筑门柱(>=4m)、台阶或楼板
	if sz.y >= 4.0:
		return false
	# 长椅 / 花坛座 (2.40, 0.58, 0.70) 等
	if maxf(sz.x, sz.z) >= 1.50 and maxf(sz.x, sz.z) <= 2.85 and minf(sz.x, sz.z) <= 1.05 and sz.y >= 0.45 and sz.y <= 0.85:
		return true
	# 纪念章亭 (1.10, 1.60, 0.65)
	if maxf(sz.x, sz.z) >= 0.90 and maxf(sz.x, sz.z) <= 1.40 and minf(sz.x, sz.z) <= 0.85 and sz.y >= 1.30 and sz.y <= 1.90:
		return true
	# 独立细杆 / 路牌立柱 (0.25, 3.30, 0.25), (0.18, 2.00, 0.18), (0.14, 1.24, 0.16), (0.12, 1.80, 0.12)
	if maxf(sz.x, sz.z) <= 0.38 and sz.y >= 0.95 and sz.y <= 3.70:
		return true
	# 低矮横幅/标牌板 (2.20..5.20, 0.70, 0.40)
	if maxf(sz.x, sz.z) >= 2.00 and maxf(sz.x, sz.z) <= 5.50 and minf(sz.x, sz.z) <= 0.55 and sz.y >= 0.55 and sz.y <= 0.85:
		return true
	return false

func _clean_cell_colliders(cell: Node) -> void:
	var bodies: Array = cell.find_children("*", "StaticBody3D", true, false)
	var disabled_cnt: int = 0
	var hidden_cnt: int = 0
	for bn in bodies:
		var sb: StaticBody3D = bn as StaticBody3D
		if sb == null:
			continue
		if _is_ignored_legacy_node_name(str(sb.name)):
			continue
		var p_node: Node = sb.get_parent()
		if p_node != null and p_node != cell and _is_ignored_legacy_node_name(str(p_node.name)):
			continue
		var sb_low: String = str(sb.name).to_lower()
		var p_low: String = str(p_node.name).to_lower() if p_node != null else ""
		if sb_low.contains("seawalk") or sb_low.contains("seabridge") or sb_low.contains("boardwalk") or sb_low.contains("worldbridge") or sb_low.contains("corallandscape") or sb_low.contains("floatingisland") or sb_low.contains("castlemainhub") \
			or p_low.contains("seawalk") or p_low.contains("seabridge") or p_low.contains("boardwalk") or p_low.contains("worldbridge") or p_low.contains("corallandscape") or p_low.contains("floatingisland") or p_low.contains("castlemainhub"):
			continue
		var sb_disabled_any: bool = false
		var sb_active_left: int = 0
		for child in sb.get_children():
			var cs: CollisionShape3D = child as CollisionShape3D
			if cs == null or cs.shape == null:
				continue
			if cs.disabled:
				continue
			# 仅放行大型地形/水体 ConcavePolygonShape3D；小型栅栏/碎块 Concave (<=96顶点, <=12m) 按普通路障扫除
			var is_small_concave := false
			var concave_faces := PackedVector3Array()
			if cs.shape is ConcavePolygonShape3D:
				concave_faces = (cs.shape as ConcavePolygonShape3D).get_faces()
				if concave_faces.size() == 0 or concave_faces.size() > 96:
					sb_active_left += 1
					continue
				is_small_concave = true
			var wxf: Transform3D = cs.global_transform
			var wpos: Vector3 = wxf.origin
			var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
			var sz := Vector3.ZERO
			var sample_pts: Array[Vector3] = [wpos]
			if is_small_concave:
				var caabb_s := AABB(wxf * concave_faces[0], Vector3.ZERO)
				for fi_c in range(1, concave_faces.size()):
					caabb_s = caabb_s.expand(wxf * concave_faces[fi_c])
				wpos = caabb_s.get_center()
				sz = caabb_s.size
				if sz.x > 12.0 or sz.z > 12.0 or sz.y > 4.2:
					sb_active_left += 1
					continue
				sample_pts = [wpos]
				for sx_f in [-0.5, 0.5]:
					for sz_f in [-0.5, 0.5]:
						sample_pts.append(Vector3(wpos.x + float(sx_f) * sz.x, wpos.y, wpos.z + float(sz_f) * sz.z))
			elif cs.shape is BoxShape3D:
				var bs: Vector3 = (cs.shape as BoxShape3D).size
				var bx := wxf.basis.x
				var by := wxf.basis.y
				var bz := wxf.basis.z
				sz = Vector3(
					absf(bx.x) * bs.x + absf(by.x) * bs.y + absf(bz.x) * bs.z,
					absf(bx.y) * bs.x + absf(by.y) * bs.y + absf(bz.y) * bs.z,
					absf(bx.z) * bs.x + absf(by.z) * bs.y + absf(bz.z) * bs.z
				)
				var long_len: float = maxf(bs.x * sc.x, bs.z * sc.z)
				if long_len >= 0.8:
					var hx_l: float = bs.x * 0.5
					var hz_l: float = bs.z * 0.5
					sample_pts.append(wxf * Vector3(-hx_l, 0.0, -hz_l))
					sample_pts.append(wxf * Vector3(hx_l, 0.0, -hz_l))
					sample_pts.append(wxf * Vector3(-hx_l, 0.0, hz_l))
					sample_pts.append(wxf * Vector3(hx_l, 0.0, hz_l))
				if long_len >= 1.6:
					var steps: int = clampi(int(ceilf(long_len / 0.90)), 2, 32)
					var axis_x: bool = (bs.x * sc.x) >= (bs.z * sc.z)
					var half_local: float = (bs.x if axis_x else bs.z) * 0.5
					for si in range(steps + 1):
						var frac: float = -1.0 + 2.0 * float(si) / float(steps)
						var local_off := Vector3(frac * half_local, 0.0, 0.0) if axis_x else Vector3(0.0, 0.0, frac * half_local)
						sample_pts.append(wxf * local_off)
			elif cs.shape is CylinderShape3D:
				var cy: CylinderShape3D = cs.shape as CylinderShape3D
				sz = Vector3(cy.radius * 2.0 * sc.x, cy.height * sc.y, cy.radius * 2.0 * sc.z)
			elif cs.shape is CapsuleShape3D:
				var cp: CapsuleShape3D = cs.shape as CapsuleShape3D
				sz = Vector3(cp.radius * 2.0 * sc.x, cp.height * sc.y, cp.radius * 2.0 * sc.z)
			elif cs.shape is SphereShape3D:
				var sp: SphereShape3D = cs.shape as SphereShape3D
				sz = Vector3(sp.radius * 2.0 * sc.x, sp.radius * 2.0 * sc.y, sp.radius * 2.0 * sc.z)
			elif cs.shape is ConvexPolygonShape3D:
				var pts: PackedVector3Array = (cs.shape as ConvexPolygonShape3D).points
				if pts.is_empty():
					sb_active_left += 1
					continue
				var caabb := AABB(wxf * pts[0], Vector3.ZERO)
				for pi in range(1, pts.size()):
					caabb = caabb.expand(wxf * pts[pi])
				wpos = caabb.get_center()
				sz = caabb.size
				sample_pts = [wpos]
			else:
				sb_active_left += 1
				continue

			# 保护全部 217 栋建筑、82 段室外楼梯、Z01 / P140_BOARD_Z01 与悬崖隧道；对窄立柱/栏杆放行侵入路中线的探测
			var cw_intrusion: bool = _is_coast_west_centerline_intrusion(wpos)
			var is_thin_barrier: bool = (minf(sz.x, sz.z) <= 0.45 and sz.y >= 0.30 and sz.y <= 2.60) or is_small_concave
			if _is_protected_monument(wpos) or (not cw_intrusion and not is_thin_barrier and _in_building_or_stair(wpos, 0.35, 0.30)):
				sb_active_left += 1
				continue
			# 绝不禁用高大建筑结构 (>4.2m)
			if sz.y > 4.2:
				sb_active_left += 1
				continue

			var bot: float = wpos.y - sz.y * 0.5
			var top: float = wpos.y + sz.y * 0.5
			var should_disable: bool = false
			for sp_pt in sample_pts:
				if _is_protected_monument(sp_pt):
					continue
				if not cw_intrusion and not is_thin_barrier and _in_building_or_stair(sp_pt, 0.25, 0.25):
					continue
				var corr: Dictionary = _query_open_road(sp_pt, 0.25, true)
				if not corr.is_empty():
					var ry: float = float(corr["road_y"])
					# 绝不禁用可行走木栈道/平台楼板，仅例外放行高出路面的 0.08m 野餐桌板
					if minf(sz.x, sz.z) >= 1.0 and ((sz.y <= 0.32 and not (sz.y <= 0.12 and wpos.y >= ry + 0.30)) or (sz.y <= 0.65 and top <= ry + 0.35)):
						continue
					var edge_lim: float = float(corr["hw"]) - (0.15 if (is_thin_barrier and _in_building_or_stair(sp_pt, 0.35, 0.30)) else -0.25)
					if float(corr["dist_xz"]) <= edge_lim and top >= ry - 0.30 and bot <= ry + 2.60:
						should_disable = true
						break
				else:
					var br_corr: Dictionary = _query_corridor_blocking(sp_pt, 0.15)
					if not br_corr.is_empty() and bool(br_corr.get("elevated", false)):
						var ry_b: float = float(br_corr["road_y"])
						var is_deck_slab: bool = minf(sz.x, sz.z) >= 1.20 and sz.y <= 0.70 and top <= ry_b + 0.45
						var br_kind: String = str(br_corr.get("kind", ""))
						var br_lim: float = float(br_corr["hw"]) + (0.15 if br_kind == "mountain_stair" else -0.35)
						if not is_deck_slab and float(br_corr["dist_xz"]) <= br_lim and top >= ry_b + 0.38 and bot <= ry_b + 2.40:
							if minf(sz.x, sz.z) <= 0.85 or is_small_concave:
								should_disable = true
								break

			if should_disable:
				cs.disabled = true
				disabled_cnt += 1
				sb_disabled_any = true
			else:
				sb_active_left += 1

		if sb_disabled_any and sb_active_left == 0:
			_ground_exclude.append(sb.get_rid())
			# 若父节点是挂载该碰撞体的旧独立 MeshInstance3D（如 warm_coast_056/057 的 3179/3165/3160/3176），一并隐藏
			if p_node is MeshInstance3D:
				var pmi: MeshInstance3D = p_node as MeshInstance3D
				if pmi.visible and not _is_ignored_legacy_node_name(str(pmi.name)):
					var pwa: AABB = _world_aabb(pmi.global_transform, pmi.mesh.get_aabb()) if pmi.mesh != null else AABB(pmi.global_position, Vector3.ZERO)
					var pwp: Vector3 = pwa.get_center()
					if pwa.size.x <= 10.0 and pwa.size.z <= 10.0 and not _in_building_or_stair(pwp, 0.45, 0.35) and not _is_protected_monument(pwp):
						pmi.visible = false
						hidden_cnt += 1
	stats["colliders_disabled"] = int(stats["colliders_disabled"]) + disabled_cnt
	stats["meshes_hidden"] = int(stats["meshes_hidden"]) + hidden_cnt

func _clean_cell_visual_nodes(cell: Node, space_state: PhysicsDirectSpaceState3D) -> void:
	# 1. 开放非桥道路上挡头高度的 Label3D：横移至路肩 (hw + 1.05) 并抬升至 y >= road_y + 2.65
	var labels: Array = cell.find_children("*", "Label3D", true, false)
	var moved_labels: int = 0
	for ln in labels:
		var lbl: Label3D = ln as Label3D
		if lbl == null or not lbl.visible or lbl.has_meta("rc_label_relocated"):
			continue
		var wp: Vector3 = lbl.global_position
		if _is_protected_monument(wp) or _in_building_or_stair(wp, 0.35, 0.30):
			continue
		if lbl.text.contains("P140") or lbl.text.contains("Z01"):
			continue
		var corr: Dictionary = _query_open_road(wp, 0.10, true)
		if corr.is_empty():
			continue
		var ry: float = float(corr["road_y"])
		if float(corr["dist_xz"]) <= float(corr["hw"]) + 0.10 and wp.y >= ry + 0.10 and wp.y <= ry + 2.55:
			var sh: Dictionary = _find_safe_lamp_shoulder(space_state, corr, wp, 1.05)
			if bool(sh.get("ok", false)):
				var sxz: Vector2 = sh["xz"]
				var new_y: float = maxf(wp.y, maxf(ry, float(sh["gy"])) + 2.65)
				lbl.global_position = Vector3(sxz.x, new_y, sxz.y)
			else:
				var near2: Vector2 = corr["near_xz"]
				var out2: Vector2 = corr["out_xz"]
				var fb_xz: Vector2 = near2 + out2 * (float(corr["hw"]) + 1.05)
				var new_y: float = maxf(wp.y, ry + 2.65)
				if not _in_building_or_stair(Vector3(fb_xz.x, new_y, fb_xz.y), 0.35, 0.30):
					lbl.global_position = Vector3(fb_xz.x, new_y, fb_xz.y)
				else:
					lbl.global_position = Vector3(wp.x, new_y, wp.z)
			lbl.set_meta("rc_label_relocated", true)
			moved_labels += 1
	stats["labels_relocated"] = int(stats["labels_relocated"]) + moved_labels

	# 2. 开放非桥道路上独立非建筑、非楼梯、非桥面阻路 MeshInstance3D 面板：隐藏并禁子碰撞
	var meshes: Array = cell.find_children("*", "MeshInstance3D", true, false)
	var hidden_meshes: int = 0
	var extra_cols: int = 0
	for mn in meshes:
		var mi: MeshInstance3D = mn as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null or mi.mesh is QuadMesh or mi.mesh is TextMesh:
			continue
		if _is_ignored_legacy_node_name(str(mi.name)):
			continue
		var wa: AABB = _world_aabb(mi.global_transform, mi.mesh.get_aabb())
		var sz: Vector3 = wa.size
		if sz.x > 10.0 or sz.z > 10.0 or sz.length_squared() < 0.001:
			continue
		# 绝不隐藏地板/栈道平板
		if sz.y <= 0.30 and minf(sz.x, sz.z) >= 1.0:
			continue
		var wp: Vector3 = wa.get_center()
		# 严格保留全部 217 栋建筑（含街翼/主题房/灯塔窗板）与 82 段室外楼梯（仅精准放行 coast_west 中线 -119.6,204.2 阻路面板）
		var is_thin_mesh_barrier: bool = minf(sz.x, sz.z) <= 0.45 and sz.y >= 0.30 and sz.y <= 2.60
		if _is_protected_monument(wp) or (not _is_coast_west_centerline_intrusion(wp) and not is_thin_mesh_barrier and _in_building_or_stair(wp, 0.40, 0.35)):
			continue
		var corr_m: Dictionary = _query_open_road(wp, 0.20, true)
		if not corr_m.is_empty():
			var ry_m: float = float(corr_m["road_y"])
			var edge_m: float = float(corr_m["hw"]) - (0.12 if (is_thin_mesh_barrier and _in_building_or_stair(wp, 0.40, 0.35)) else -0.20)
			if float(corr_m["dist_xz"]) <= edge_m and wa.end.y >= ry_m + 0.14 and wa.position.y <= ry_m + 2.40:
				mi.visible = false
				hidden_meshes += 1
				for cs_n in mi.find_children("*", "CollisionShape3D", true, false):
					var cs: CollisionShape3D = cs_n as CollisionShape3D
					if cs != null and not cs.disabled and not (cs.shape is ConcavePolygonShape3D):
						cs.disabled = true
						extra_cols += 1
	stats["meshes_hidden"] = int(stats["meshes_hidden"]) + hidden_meshes
	stats["colliders_disabled"] = int(stats["colliders_disabled"]) + extra_cols

func _height_at(x: float, z: float) -> float:
	if world != null and world.has_method("height_at"):
		return float(world.call("height_at", x, z))
	return 0.0

func _terrain_normal_y(x: float, z: float) -> float:
	var d: float = 0.7
	var hx: float = (_height_at(x + d, z) - _height_at(x - d, z)) / (2.0 * d)
	var hz: float = (_height_at(x, z + d) - _height_at(x, z - d)) / (2.0 * d)
	return 1.0 / sqrt(1.0 + hx * hx + hz * hz)

func _ground_sample(space_state: PhysicsDirectSpaceState3D, wp: Vector3, max_drop: float = 6.5, need_normal: bool = true) -> Dictionary:
	if space_state != null:
		for start_off in [0.18, 0.65]:
			var from_p := Vector3(wp.x, wp.y + start_off, wp.z)
			var to_p := Vector3(wp.x, wp.y - max_drop, wp.z)
			var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
			q.exclude = _ground_exclude
			q.collide_with_areas = false
			q.collide_with_bodies = true
			var hit: Dictionary = space_state.intersect_ray(q)
			if not hit.is_empty():
				var hp: Vector3 = hit["position"]
				var hn: Vector3 = hit["normal"]
				if hp.y <= wp.y + 0.25:
					return {"y": hp.y, "ny": hn.y, "physics": true}
	var normal_y := _terrain_normal_y(wp.x, wp.z) if need_normal else 1.0
	return {"y": _height_at(wp.x, wp.z), "ny": normal_y, "physics": false}

func _find_wall_bracket(space_state: PhysicsDirectSpaceState3D, wp: Vector3) -> Dictionary:
	if space_state == null:
		return {}
	var best_dist: float = 1.65
	var best := {}
	var dirs: Array[Vector3] = [
		Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1),
		Vector3(0.7071, 0, 0.7071), Vector3(-0.7071, 0, 0.7071),
		Vector3(0.7071, 0, -0.7071), Vector3(-0.7071, 0, -0.7071),
	]
	for d in dirs:
		var q := PhysicsRayQueryParameters3D.create(wp, wp + d * 1.65)
		q.exclude = _ground_exclude
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit: Dictionary = space_state.intersect_ray(q)
		if hit.is_empty():
			continue
		var hp: Vector3 = hit["position"]
		var hn: Vector3 = hit["normal"]
		if absf(hn.y) > 0.35:
			continue
		var dist: float = wp.distance_to(hp)
		if dist >= 0.14 and dist < best_dist:
			best_dist = dist
			best = {"wall_pos": hp, "wall_normal": hn, "dist": dist}
	return best

func _is_boulder_or_rock(node_name: String, col: Color, sz: Vector3) -> bool:
	if SiteClear.is_b3_non_foliage_name(node_name):
		return false
	if SiteClear.is_balustrade_or_sign_piece(col, sz) or SiteClear.is_lantern_glow_color(col) or SiteClear.is_green_foliage_color(col):
		return false
	var low: String = node_name.to_lower()
	if low.contains("rock") or low.contains("boulder") or low.contains("stone"):
		return maxf(sz.x, sz.z) <= 2.6 and sz.y <= 2.2
	# 纯中性灰/冷青石块（排除绿色地被 778674 与暖砂石/砌体 b6a78e）
	var cmax: float = maxf(col.r, maxf(col.g, col.b))
	var cmin: float = minf(col.r, minf(col.g, col.b))
	var is_stone_gray: bool = absf(col.r - col.g) < 0.055 and absf(col.g - col.b) < 0.065 and (cmax - cmin) <= 0.11 and col.r >= 0.30 and col.r <= 0.72
	if is_stone_gray and sz.x >= 0.25 and sz.z >= 0.25 and maxf(sz.x, sz.z) <= 2.4 and sz.y <= 1.85 and sz.y >= 0.15:
		return true
	return false

func _is_groundable_prop(node_name: String, col: Color, sz: Vector3) -> bool:
	var low: String = node_name.to_lower()
	if low.contains("_b3_plaster_wall") or low.contains("_b3_roof_tile") or low.contains("_b3_window_glass") \
		or low.contains("_b3_brick_masonry") or low.contains("_b3_wood_beam") or low.contains("_b3_lantern_glow"):
		return false
	if SiteClear.is_lantern_glow_color(col) or SiteClear.is_balustrade_or_sign_piece(col, sz):
		return false
	if maxf(sz.x, sz.z) > 2.8 or sz.y > 2.6:
		return false
	if low.contains("bench") or low.contains("rock") or low.contains("stone") or low.contains("sign"):
		return true
	return _is_boulder_or_rock(node_name, col, sz)

func _is_lantern_instance(node_name: String, col: Color, sz: Vector3) -> bool:
	if minf(sz.x, sz.z) < 0.09 or sz.y < 0.10 or maxf(sz.x, sz.z) > 0.60 or sz.y > 0.70:
		return false
	return node_name.to_lower().contains("_b3_lantern_glow") or SiteClear.is_lantern_glow_color(col)

func _is_vegetation(node_name: String, col: Color, sz: Vector3) -> bool:
	# Flat, wide planter caps and roof panels use the same green tint as leaves.
	if sz.y <= 0.16 and maxf(sz.x, sz.z) >= 1.50:
		return false
	if maxf(sz.x, sz.z) <= 0.025 or (minf(sz.x, sz.z) <= 0.10 and maxf(sz.x, sz.z) >= 0.55 and sz.y >= 0.45):
		return false
	if sz.y >= 1.45 and sz.y > maxf(sz.x, sz.z) * 4.0 and col.to_html(false) in ["71583f", "9d3e32", "854b3b", "5e4232"]:
		return false
	return SiteClear.is_tree_trunk(col, sz) or SiteClear.is_vegetation_instance(node_name, col, sz)

func _is_bay_reef(mmi: MultiMeshInstance3D, wp: Vector3, col: Color, sz: Vector3) -> bool:
	# The authored Coral Bay reef strip uses low-poly ArrayMesh formations.
	return wp.x >= 165.0 and wp.x <= 298.0 and wp.z >= 398.0 and wp.z <= 492.0 \
		and absf(wp.y + 2.82) < 0.02 and sz.is_equal_approx(Vector3(1.1, 0.55, 1.2)) \
		and mmi.multimesh.mesh is ArrayMesh and col.to_html(false) in ["8ea99d", "a5b6a3", "92aaa7"]

func _on_planter(space_state: PhysicsDirectSpaceState3D, wp: Vector3, sz: Vector3, bot: float, road_y: float) -> bool:
	if sz.y > 0.50 or maxf(sz.x, sz.z) > 0.55 or bot < road_y + 0.25:
		return false
	var support := _ground_sample(space_state, wp, 0.65, false)
	return bool(support.physics) and float(support.y) > road_y + 0.20 and absf(float(support.y) - bot) <= 0.48

func _samples_batch(mmi: MultiMeshInstance3D) -> bool:
	return mmi != null and mmi.is_visible_in_tree() and mmi.multimesh != null \
		and mmi.multimesh.mesh != null and mmi.multimesh.instance_count > 0

func _collect_poles(cell: Node) -> Array[Dictionary]:
	var poles: Array[Dictionary] = []
	var mmis: Array = cell.find_children("*", "MultiMeshInstance3D", true, false)
	for n in mmis:
		var mmi: MultiMeshInstance3D = n as MultiMeshInstance3D
		if not _samples_batch(mmi):
			continue
		var low: String = str(mmi.name).to_lower()
		var mm: MultiMesh = mmi.multimesh
		var is_explicit_pole: bool = low.contains("_b3_metal_pole")
		var buf: PackedFloat32Array = SiteClear.get_valid_buffer(mm)
		var gxf: Transform3D = mmi.global_transform
		var msz: Vector3 = mm.mesh.get_aabb().size
		for i in range(mm.instance_count):
			var lxf: Transform3D = SiteClear.get_instance_xf(mm, buf, i)
			var wxf: Transform3D = gxf * lxf
			var wp: Vector3 = wxf.origin
			var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
			var sz := Vector3(msz.x * sc.x, msz.y * sc.y, msz.z * sc.z)
			if is_explicit_pole or (sz.x <= 0.36 and sz.z <= 0.36 and sz.y >= 0.85 and maxf(sz.x, sz.z) >= 0.03):
				var col: Color = SiteClear.get_instance_col(mm, buf, i)
				if is_explicit_pole or not SiteClear.is_green_foliage_color(col):
					poles.append({"pos": wp, "top": wp.y + sz.y * 0.5, "bot": wp.y - sz.y * 0.5})
	return poles

func _has_pole_support(poles: Array[Dictionary], wp: Vector3, lantern_bot: float) -> bool:
	var p2 := Vector2(wp.x, wp.z)
	for pole in poles:
		var pp: Vector3 = pole["pos"]
		if p2.distance_to(Vector2(pp.x, pp.z)) <= 1.10:
			if float(pole["top"]) >= lantern_bot - 0.42 and float(pole["bot"]) <= wp.y + 0.15:
				return true
	return false

func _clean_cell(cell: Node, deadline: int) -> bool:
	_ensure_corridor_index()
	_ensure_protection_index()
	var cname: String = str(cell.name)
	_ground_exclude.clear()
	if layer.player is CollisionObject3D:
		_ground_exclude.append(layer.player.get_rid())
	var old: Node3D = _cell_fixtures.get(cname)
	if is_instance_valid(old):
		for child in old.get_children():
			if child is StaticBody3D:
				_ground_exclude.append(child.get_rid())
	var space_state: PhysicsDirectSpaceState3D = _fixtures_root.get_world_3d().direct_space_state if (_fixtures_root != null and _fixtures_root.is_inside_tree()) else null
	if not cell.has_meta("rc_nodes_cleaned"):
		var n_detail := FrameBudget.begin_detail()
		_clean_cell_colliders(cell)
		_clean_cell_visual_nodes(cell, space_state)
		FrameBudget.end_detail(n_detail, "reality/cell_nodes")
		cell.set_meta("rc_nodes_cleaned", true)
	if _cell_job.is_empty():
		_active_cell = weakref(cell)
		_cell_job = {"meshes": cell.find_children("*", "MultiMeshInstance3D", true, false),
			"next": 0, "batch": {}, "lanterns": [] as Array[Dictionary], "stripped": [] as Array[Vector2],
			"pre_poles_ready": false, "pre_poles": [] as Array[Dictionary]}
	var mmis: Array = _cell_job.meshes
	var cursor: int = _cell_job.next
	while cursor < mmis.size() or not (_cell_job.batch as Dictionary).is_empty():
		if deadline > 0 and Time.get_ticks_usec() >= deadline:
			_ground_exclude.clear()
			return false
		var batch: Dictionary = _cell_job.batch
		if not batch.is_empty():
			var node: Variant = batch.node
			if not is_instance_valid(node) or not _samples_batch(node) or node.multimesh != batch.multimesh:
				# Give a replacement batch a fresh pass.
				_cell_job.batch = {}
				_cell_job.next = cursor - 1
				cursor -= 1
				continue
			var detail := FrameBudget.begin_detail()
			var done := _step_batch_cleanup(cell, batch, space_state, deadline)
			FrameBudget.end_detail(detail, "reality/scan_instances")
			if not done:
				_ground_exclude.clear()
				return false
			_cell_job.batch = {}
			continue

		var n: Variant = mmis[cursor]
		cursor += 1
		_cell_job.next = cursor
		if not is_instance_valid(n) or not _samples_batch(n):
			continue
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		var gxf := mmi.global_transform
		var maabb := mm.mesh.get_aabb()
		_cell_job.batch = {
			"node": mmi, "multimesh": mm, "buffer": SiteClear.get_valid_buffer(mm),
			"transform": gxf, "inverse": gxf.affine_inverse(),
			"mesh_size": maabb.size, "mesh_center": maabb.get_center(),
			"index": 0, "keep": PackedInt32Array(), "overrides": {}, "changed": false,
			"lanterns": [] as Array[Dictionary], "stripped": [] as Array[Vector2],
		}
	var stripped_crowns: Array[Vector2] = _cell_job.stripped
	var lantern_candidates: Array[Dictionary] = _cell_job.lanterns

	# 二遍清理：去除被砍树冠下方 1.25m 内的棕色树干（保留护栏立柱/建筑构件）
	if not stripped_crowns.is_empty():
		var detail := FrameBudget.begin_detail()
		var t_removed: int = SiteClear.strip_trunks_near_points(cell, stripped_crowns, 1.25)
		FrameBudget.end_detail(detail, "reality/trunks")
		stats["trunks_stripped"] = int(stats["trunks_stripped"]) + t_removed

	# Rule C: 为廊道周围无柱悬空灯笼生成暗铁壁挂支架或花岗岩柱座 + 暗铁灯杆
	_free_cell_fixtures(cname)
	if cname in ["Cell_2_1", "Cell_2_2", "Cell_3_1", "Cell_3_2"]:
		var detail := FrameBudget.begin_detail()
		stats["veg_stripped"] = int(stats["veg_stripped"]) + SiteClear.clear_b01_and_road_edges(cell)
		FrameBudget.end_detail(detail, "reality/B01")
	if not lantern_candidates.is_empty():
		var detail := FrameBudget.begin_detail()
		var poles := _collect_poles(cell)
		FrameBudget.end_detail(detail, "reality/collect_poles")
		detail = FrameBudget.begin_detail()
		_build_cell_lantern_supports(cname, lantern_candidates, poles, space_state)
		FrameBudget.end_detail(detail, "reality/build_lantern_supports")
	_ground_exclude.clear()
	stats["cells_cleaned"] = int(stats["cells_cleaned"]) + 1
	_cell_job.clear()
	_active_cell = null
	return true


func _step_batch_cleanup(cell: Node, batch: Dictionary, space_state: PhysicsDirectSpaceState3D, deadline: int) -> bool:
	var mmi: MultiMeshInstance3D = batch.node
	var mm: MultiMesh = batch.multimesh
	var node_name: String = mmi.name
	var buf: PackedFloat32Array = batch.buffer
	var gxf: Transform3D = batch.transform
	var gxf_inv: Transform3D = batch.inverse
	var msz: Vector3 = batch.mesh_size
	var mcenter: Vector3 = batch.get("mesh_center", Vector3.ZERO)
	var keep: PackedInt32Array = batch.keep
	var xf_overrides: Dictionary = batch.overrides
	var changed: bool = batch.changed
	var index: int = batch.index
	var lantern_candidates: Array[Dictionary] = batch.lanterns
	var stripped_crowns: Array[Vector2] = batch.stripped
	var architecture := SiteClear.is_b3_non_foliage_name(node_name)
	var node_name_low: String = node_name.to_lower()
	var is_fol_or_bark_bucket: bool = not architecture and (node_name_low.contains("_b4_bark_") or node_name_low.contains("_b4_fol_") or node_name_low.contains("_b3_deferredfoliage"))
	var water_cliff_stripped := int(batch.get("water_cliff_stripped", 0))
	var veg_relocated := int(batch.get("veg_relocated", 0))
	var veg_stripped := int(batch.get("veg_stripped", 0))
	var props_grounded := int(batch.get("props_grounded", 0))
	var road_props_stripped := int(batch.get("road_props_stripped", 0))
	var lanterns_relocated := int(batch.get("lanterns_relocated", 0))
	var lanterns_stripped := int(batch.get("lanterns_stripped", 0))

	for i in range(index, mm.instance_count):
		if deadline > 0 and Time.get_ticks_usec() >= deadline:
			batch.index = i
			batch.keep = keep
			batch.changed = changed
			batch.water_cliff_stripped = water_cliff_stripped
			batch.veg_relocated = veg_relocated
			batch.veg_stripped = veg_stripped
			batch.props_grounded = props_grounded
			batch.road_props_stripped = road_props_stripped
			batch.lanterns_relocated = lanterns_relocated
			batch.lanterns_stripped = lanterns_stripped
			return false
		var lxf: Transform3D = SiteClear.get_instance_xf(mm, buf, i)
		var wxf: Transform3D = gxf * lxf
		var wp: Vector3 = wxf.origin
		var wp_center: Vector3 = wxf * mcenter
		var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
		var sz := Vector3(msz.x * sc.x, msz.y * sc.y, msz.z * sc.z)
		var col: Color = SiteClear.get_instance_col(mm, buf, i)
		var bot: float = wp_center.y - sz.y * 0.5
		var top: float = wp_center.y + sz.y * 0.5

		# 收集路边灯笼用于 Rule C：若落入道路或桥梁净空内（dist <= hw + 0.65），优先外移至安全路肩，桥面/无肩悬空则剔除
		if _is_lantern_instance(node_name, col, sz):
			var c_block: Dictionary = _query_corridor_blocking(wp_center, 0.65)
			if not c_block.is_empty() and not _in_building_or_stair(wp_center, 0.35, 0.30) and not _is_protected_monument(wp_center):
				var b_dist: float = float(c_block["dist_xz"])
				var b_hw: float = float(c_block["hw"])
				var b_ry: float = float(c_block["road_y"])
				var b_elev: bool = bool(c_block.get("elevated", false))
				var high_wall_ok: bool = b_dist >= b_hw - 0.10 and wp_center.y >= b_ry + 2.30 and not _find_wall_bracket(space_state, wp_center).is_empty()
				if not high_wall_ok:
					if not b_elev:
						var sh_l: Dictionary = _find_safe_lamp_shoulder(space_state, c_block, wp_center, 1.05)
						if bool(sh_l.get("ok", false)):
							var sxz_l: Vector2 = sh_l["xz"]
							var sgy_l: float = float(sh_l["gy"])
							var orig_gs: Dictionary = _ground_sample(space_state, wp, 6.5, false)
							var h_above: float = clampf(wp.y - float(orig_gs["y"]), 2.2, 4.5)
							var target_center := Vector3(sxz_l.x, sgy_l + h_above, sxz_l.y)
							var new_origin: Vector3 = wp + (target_center - wp_center)
							var new_wxf_l := Transform3D(wxf.basis, new_origin)
							xf_overrides[i] = gxf_inv * new_wxf_l
							changed = true
							lanterns_relocated += 1
							lantern_candidates.append({"wp": new_origin, "bot": new_origin.y - sz.y * 0.5, "sz": sz})
							keep.append(i)
							continue
						changed = true
						lanterns_stripped += 1
						continue
					else:
						if not bool(_cell_job.get("pre_poles_ready", false)):
							_cell_job["pre_poles"] = _collect_poles(cell)
							_cell_job["pre_poles_ready"] = true
						var pre_poles: Array[Dictionary] = _cell_job["pre_poles"]
						if not _has_pole_support(pre_poles, wp, wp.y - sz.y * 0.5):
							var gs_br: Dictionary = _ground_sample(space_state, wp, 6.5, false)
							if (wp.y - sz.y * 0.5) - float(gs_br["y"]) > 0.10:
								changed = true
								lanterns_stripped += 1
								continue
						keep.append(i)
						continue
			var near_c: Dictionary = query_corridor(wp, 12.0)
			if not near_c.is_empty():
				lantern_candidates.append({"wp": wp, "bot": wp.y - sz.y * 0.5, "sz": sz})
			keep.append(i)
			continue

		var is_veg: bool = not architecture and _is_vegetation(node_name, col, sz)
		var is_rock: bool = _is_boulder_or_rock(node_name, col, sz)
		if _is_bay_reef(mmi, wp, col, sz):
			keep.append(i)
			continue

		# Rule A0: 开放非桥道路（含门前支路）与栈道/桥梁车道中心（dist <= hw - 0.35）旧路障杂物清理（含 _B3_* 木杆/栏杆件与未染色纯白植物/桩柱）
		var is_thin_bark_twig: bool = is_fol_or_bark_bucket and maxf(sz.x, sz.z) <= 0.16 and sz.y <= 0.95
		var cw_mmi_ok: bool = _is_coast_west_centerline_intrusion(wp_center) and SiteClear.is_open_road_blocking_mmi_prop(node_name, col, sz)
		var bldg_pad_a0: float = -0.25 if is_thin_bark_twig else 0.35
		var is_blocking_prop_now: bool = SiteClear.is_open_road_blocking_mmi_prop(node_name, col, sz) or SiteClear.is_misclassified_road_fixture(col, sz)
		var is_veg_now: bool = not architecture and (SiteClear.is_vegetation_instance(node_name, col, sz) or SiteClear.is_green_foliage_color(col) or SiteClear.is_flower_color(col, sz) or SiteClear.is_tree_trunk(col, sz))
		var is_thin_or_pole: bool = is_blocking_prop_now and maxf(sz.x, sz.z) <= 0.50
		if not _is_protected_monument(wp_center) and (cw_mmi_ok or is_thin_or_pole or not _in_building_or_stair(wp_center, bldg_pad_a0, 0.30)):
			var stripped_a0: bool = false
			var open_r: Dictionary = _query_open_road(wp_center, 1.50, true)
			if not open_r.is_empty():
				var r_dist: float = float(open_r["dist_xz"])
				var r_hw: float = float(open_r["hw"])
				var r_y: float = float(open_r["road_y"])
				var rad_xz: float = minf(maxf(sz.x, sz.z) * 0.5, 1.5)
				var near_bldg_hit: bool = _in_building_or_stair(wp_center, 0.35, 0.30)
				var dist_allow: bool = (r_dist <= r_hw + 0.10 if is_thin_or_pole else r_dist <= r_hw - 0.10) if near_bldg_hit else (r_dist <= r_hw + 0.20 or r_dist - rad_xz <= r_hw - 0.02)
				if dist_allow and top >= r_y - 0.20 and bot <= r_y + 2.50:
					if is_blocking_prop_now:
						changed = true
						road_props_stripped += 1
						stripped_a0 = true
					elif is_veg_now and not near_bldg_hit:
						if sz.y >= 0.45:
							stripped_crowns.append(Vector2(wp_center.x, wp_center.z))
						changed = true
						veg_stripped += 1
						stripped_a0 = true
			if not stripped_a0:
				# 清理 sea_walk（west_arc/east_arc/sunshine_forest 等）、mountain_stair 与跨河桥梁车道内部杂物（避让普通桥梁边缘护栏）
				var sw_br: Dictionary = _query_corridor_blocking(wp_center, 0.10)
				if not sw_br.is_empty() and bool(sw_br.get("elevated", false)) and (is_thin_or_pole or not _in_building_or_stair(wp_center, 0.35, 0.30)):
					var sw_hw: float = float(sw_br["hw"])
					var sw_d: float = float(sw_br["dist_xz"])
					var sw_y: float = float(sw_br["road_y"])
					var is_mtn: bool = str(sw_br.get("kind", "")) == "mountain_stair"
					var is_castle_stair: bool = str(sw_br.get("name", "")) == "CastleGrandStair"
					var max_d: float = (sw_hw + 0.15) if is_mtn else (sw_hw - 0.38)
					var min_top: float = (sw_y + 0.04) if is_mtn else (sw_y + 0.12)
					var is_castle_cap: bool = is_castle_stair and col.to_html(false).to_lower() == "d6c6a5" and maxf(sz.x, sz.z) <= 2.20 and sz.y <= 1.00
					if sw_d <= max_d and top >= min_top and bot <= sw_y + 2.30:
						if is_blocking_prop_now or is_veg_now or is_castle_cap or (maxf(sz.x, sz.z) <= 0.18 and sz.y >= 0.35):
							if is_veg_now and sz.y >= 0.45:
								stripped_crowns.append(Vector2(wp_center.x, wp_center.z))
							changed = true
							road_props_stripped += 1
							stripped_a0 = true
			if stripped_a0:
				continue

		# Rule B1: 清除深水（水深 > 0.35m）或陡崖（normal.y < 0.60）上的陆生灌木
		if is_veg and bot <= WATER_SURFACE_Y + 0.05:
			var gh: float = _height_at(wp.x, wp.z)
			if SiteClear.is_coral_reef_flora(wp.y, gh, col, sz):
				keep.append(i)
				continue
			if gh < WATER_SURFACE_Y - DEEP_WATER_THRESH:
				var gs_water: Dictionary = _ground_sample(space_state, wp, 3.0, false)
				if float(gs_water["y"]) < WATER_SURFACE_Y - DEEP_WATER_THRESH:
					changed = true
					water_cliff_stripped += 1
					continue

		# Rule A: 统一道路走廊（含主岛、三岛路径、天桥栈道）植被、树干与阻路碎石清理/外移
		if is_veg or is_rock:
			var corr: Dictionary = query_corridor(wp, 1.0)
			if not corr.is_empty():
				var dist_xz: float = float(corr["dist_xz"])
				var hw: float = float(corr["hw"])
				var road_y: float = float(corr["road_y"])
				if dist_xz <= hw + 0.65 and top >= road_y - 0.15 and bot <= road_y + 3.2:
					if is_veg and _on_planter(space_state, wp, sz, bot, road_y):
						keep.append(i)
						continue
					# 桥面/栈道下方的桩基不误伤；仅当物件主体延伸到桥面区间以上才清
					var reloc_res: Dictionary = _try_relocate_outside(space_state, corr, wxf, wp, sz, is_veg, is_rock)
					if bool(reloc_res.get("ok", false)):
						var new_wxf: Transform3D = reloc_res["wxf"]
						xf_overrides[i] = gxf_inv * new_wxf
						changed = true
						veg_relocated += 1
						keep.append(i)
						continue
					if is_veg and sz.y >= 0.45:
						stripped_crowns.append(Vector2(wp.x, wp.z))
					changed = true
					veg_stripped += 1
					continue
		if is_veg and sy_cliff_eligible(sz) and _terrain_normal_y(wp.x, wp.z) < SHEER_CLIFF_NY:
			var gs_cliff: Dictionary = _ground_sample(space_state, wp, 4.0)
			if float(gs_cliff["ny"]) < SHEER_CLIFF_NY and absf(bot - float(gs_cliff["y"])) <= 0.45:
				changed = true
				water_cliff_stripped += 1
				continue

		# Rule B2: 廊道周边（<=12m）悬空长椅、路标基座、石块贴地接地（gap <= 0.03m）
		if _is_groundable_prop(node_name, col, sz):
			var prop_corr: Dictionary = query_corridor(wp, 12.0)
			if not prop_corr.is_empty():
				var gs: Dictionary = _ground_sample(space_state, wp, 5.0, false)
				var gy: float = float(gs["y"])
				var gap: float = bot - gy
				if gap > 0.04 and gap <= MAX_PROP_GROUND_SNAP:
					var drop: float = gap - 0.015
					var new_wxf_prop := Transform3D(wxf.basis, wp - Vector3(0.0, drop, 0.0))
					xf_overrides[i] = gxf_inv * new_wxf_prop
					changed = true
					props_grounded += 1

		keep.append(i)

	if changed:
		var detail := FrameBudget.begin_detail()
		SiteClear.apply_mmi_edits(mmi, keep, xf_overrides)
		FrameBudget.end_detail(detail, "reality/replace_instances")
	stats.water_cliff_stripped += water_cliff_stripped
	stats.veg_relocated += veg_relocated
	stats.veg_stripped += veg_stripped
	stats.props_grounded += props_grounded
	stats.road_props_stripped += road_props_stripped
	stats.lanterns_relocated += lanterns_relocated
	stats.lanterns_stripped += lanterns_stripped
	(_cell_job.lanterns as Array).append_array(lantern_candidates)
	(_cell_job.stripped as Array).append_array(stripped_crowns)
	return true

func sy_cliff_eligible(sz: Vector3) -> bool:
	return sz.y <= 2.25 and maxf(sz.x, sz.z) <= 2.40

func _try_relocate_outside(space_state: PhysicsDirectSpaceState3D, corr: Dictionary, wxf: Transform3D, wp: Vector3, sz: Vector3, is_veg: bool, is_rock: bool) -> Dictionary:
	# 树冠或大型乔木（>= 1.8m）直接移除；仅外移低矮灌木或独立小石块
	if not is_veg and not is_rock:
		return {"ok": false}
	if sz.y > 1.75 or maxf(sz.x, sz.z) > 1.85:
		return {"ok": false}
	if bool(corr.get("elevated", false)):
		return {"ok": false}
	var near: Vector2 = corr["near_xz"]
	var out_xz: Vector2 = corr["out_xz"]
	var hw: float = float(corr["hw"])
	var dst2: Vector2 = near + out_xz * (hw + RELATIVE_RELOCATE_PAD + maxf(sz.x, sz.z) * 0.35)
	var apron := SiteClear.b01_apron_bounds()
	if dst2.x >= apron[0].x - 1.0 and dst2.x <= apron[1].x + 1.0 \
		and dst2.y >= apron[0].z - 1.0 and dst2.y <= apron[1].z + 1.0:
		return {"ok": false}
	var test_wp := Vector3(dst2.x, wp.y + 0.5, dst2.y)
	if _in_building_or_stair(test_wp, 0.45, 0.35) or _is_protected_monument(test_wp):
		return {"ok": false}
	var conflict: Dictionary = query_corridor(test_wp, 1.15)
	if not conflict.is_empty():
		return {"ok": false}
	var gs: Dictionary = _ground_sample(space_state, test_wp, 5.0)
	var gy: float = float(gs["y"])
	if gy < WATER_SURFACE_Y + 0.15 or float(gs["ny"]) < 0.65:
		return {"ok": false}
	var new_wp := Vector3(dst2.x, gy + sz.y * 0.5 - 0.015, dst2.y)
	return {"ok": true, "wxf": Transform3D(wxf.basis, new_wp)}

func _build_cell_lantern_supports(cname: String, lanterns: Array[Dictionary], poles: Array[Dictionary], space_state: PhysicsDirectSpaceState3D) -> void:
	if lanterns.is_empty():
		return
	var ml: RefCounted = MeshLib.new()
	var holder := Node3D.new()
	holder.name = "Fixtures_" + cname
	var body := StaticBody3D.new()
	body.name = "FixtureBodies_" + cname
	var built_posts: int = 0
	var built_brackets: int = 0
	var skipped_posts: int = 0
	var supports_here: Array[Vector3] = []

	for linfo in lanterns:
		var wp: Vector3 = linfo["wp"]
		var bot: float = float(linfo["bot"])
		if _has_pole_support(poles, wp, bot):
			continue
		var gs: Dictionary = _ground_sample(space_state, wp, 6.5, false)
		var gy: float = float(gs["y"])
		var gap: float = bot - gy
		if gap <= 0.10:
			continue
		var wall: Dictionary = _find_wall_bracket(space_state, wp)
		if not wall.is_empty():
			var wpos: Vector3 = wall["wall_pos"]
			var arm_start := Vector3(wpos.x, wp.y + 0.04, wpos.z)
			var arm_end := Vector3(wp.x, wp.y + 0.04, wp.z)
			var dir_to_l: Vector3 = (arm_end - arm_start).normalized()
			var up_ref := Vector3.UP
			var right_dir: Vector3 = up_ref.cross(dir_to_l).normalized()
			if right_dir.length_squared() < 0.01:
				right_dir = Vector3.RIGHT
			var wall_frame := Basis(right_dir, up_ref, dir_to_l)
			ml.begin("iron")
			ml.box(Transform3D(wall_frame, arm_start + dir_to_l * 0.025), Vector3(0.22, 0.24, 0.06))
			ml.beam(arm_start, arm_end, 0.055)
			ml.beam(arm_end, Vector3(wp.x, bot - 0.02, wp.z), 0.045)
			ml.cylinder(Vector3(wp.x, bot - 0.04, wp.z), Vector3(wp.x, bot + 0.03, wp.z), 0.09, 8)
			supports_here.append(wp)
			built_brackets += 1
		elif gap <= 24.0:
			# 严禁在道路/桥梁走廊净空内（dist <= hw + 0.65）竖立路灯杆；若在地面道路则外移至安全路肩 (hw + 1.05)，桥面或无肩则跳过
			var post_x: float = wp.x
			var post_z: float = wp.z
			var post_gy: float = gy
			var shifted_arm: bool = false
			var p_corr: Dictionary = _query_corridor_blocking(wp, 0.65)
			if not p_corr.is_empty():
				if bool(p_corr.get("elevated", false)):
					skipped_posts += 1
					continue
				var sh_p: Dictionary = _find_safe_lamp_shoulder(space_state, p_corr, wp, 1.05)
				if not bool(sh_p.get("ok", false)):
					skipped_posts += 1
					continue
				var sxz_p: Vector2 = sh_p["xz"]
				post_x = sxz_p.x
				post_z = sxz_p.y
				post_gy = float(sh_p["gy"])
				shifted_arm = true
			# 道路立柱式路灯：花岗岩柱基（埋入地面 -0.05m 防斜坡缝隙）+ 暗铁圆灯柱直达灯底
			var post_gap: float = maxf(0.2, bot - post_gy)
			var ped_h: float = minf(0.28, maxf(0.18, post_gap * 0.35))
			var ped_bot: float = post_gy - 0.05
			var ped_top: float = post_gy + ped_h
			ml.begin("granite")
			ml.box(Transform3D(Basis.IDENTITY, Vector3(post_x, (ped_bot + ped_top) * 0.5, post_z)), Vector3(0.34, ped_top - ped_bot, 0.34))
			ml.begin("iron")
			var col_top: float = bot + 0.025
			if col_top > ped_top + 0.02:
				ml.cylinder(Vector3(post_x, ped_top - 0.02, post_z), Vector3(post_x, col_top, post_z), 0.065, 8)
				ml.cylinder(Vector3(post_x, col_top - 0.05, post_z), Vector3(post_x, col_top + 0.01, post_z), 0.11, 8)
			if shifted_arm:
				ml.beam(Vector3(post_x, col_top - 0.04, post_z), Vector3(wp.x, col_top - 0.04, wp.z), 0.055)
				ml.cylinder(Vector3(wp.x, bot - 0.04, wp.z), Vector3(wp.x, bot + 0.03, wp.z), 0.09, 8)
			# 为灯柱增加实体碰撞便于门禁射线检测及真实防穿模
			var cs := CollisionShape3D.new()
			var bshape := BoxShape3D.new()
			var total_h: float = maxf(0.2, col_top - ped_bot)
			bshape.size = Vector3(0.28, total_h, 0.28)
			cs.shape = bshape
			cs.position = Vector3(post_x, (ped_bot + col_top) * 0.5, post_z)
			body.add_child(cs)
			supports_here.append(wp)
			built_posts += 1

	if built_posts == 0 and built_brackets == 0:
		holder.queue_free()
		body.queue_free()
		stats["lantern_posts_skipped"] = int(stats["lantern_posts_skipped"]) + skipped_posts
		return

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "FixtureMesh_" + cname
	mesh_inst.mesh = ml.build(_mats)
	holder.add_child(mesh_inst)
	if body.get_child_count() > 0:
		holder.add_child(body)
	else:
		body.queue_free()
	_fixtures_root.add_child(holder)
	_cell_fixtures[cname] = holder
	_registered_lantern_supports[cname] = supports_here
	stats["lantern_posts_built"] = int(stats["lantern_posts_built"]) + built_posts
	stats["lantern_brackets_built"] = int(stats["lantern_brackets_built"]) + built_brackets
	stats["lantern_posts_skipped"] = int(stats["lantern_posts_skipped"]) + skipped_posts

func is_lantern_supported(wp: Vector3) -> bool:
	var p2 := Vector2(wp.x, wp.z)
	for cname in _registered_lantern_supports:
		var arr: Array = _registered_lantern_supports[cname]
		for sp in arr:
			if p2.distance_to(Vector2((sp as Vector3).x, (sp as Vector3).z)) <= 0.35 and absf((sp as Vector3).y - wp.y) <= 0.45:
				return true
	return false
