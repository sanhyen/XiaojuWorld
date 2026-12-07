extends Node
const SiteClear = preload("res://scripts/renewal/site_clear.gd")
## 原建筑可见网格隐藏 + 矮障碍碰撞精准清理（0170 / Issue 3 性能优化版）
##
## 1. 用空间网格索引 + node_added 增量队列替代每 30 帧 8000 节点全量扫描与 SiteClear 全树扫描。
## 2. 受 FrameBudget (<=2.5ms/帧) 约束，无全局主线程卡顿。
## 3. 在被替换原建筑占地区域内，仅精准禁用低矮非楼板残余碰撞（y <= floor_y + 1.15m，窄门槛/矮墙/隔断），
##    完整保留楼板、楼梯、斜坡与外部道路/地形碰撞，根除室内外隐形绊脚空气墙。

const CONFIG := "res://data/renewal/buildings_0170.json"
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")
const DemolitionLandscaping = preload("res://scripts/renewal/demolition_landscaping.gd")

const CELL_SIZE := 96.0
const SHOWCASE_EXTRAS := [
	{"id": "CASTLE_MAIN", "center": [-112.5, 7.4, 10.0], "floor_y": 7.4, "w": 31.0, "d": 25.0, "h": 46.0},
	{"id": "LEGACY_OLD_B02", "center": [-110.0, 4.6, 248.0], "floor_y": 4.6, "w": 19.0, "d": 17.0, "h": 11.0},
	{"id": "LEGACY_OLD_B03", "center": [-100.0, 3.6, 197.0], "floor_y": 3.6, "w": 19.0, "d": 14.0, "h": 10.0},
	{"id": "LEGACY_OLD_B11", "center": [-60.0, 5.6, 153.0], "floor_y": 5.6, "w": 14.0, "d": 12.0, "h": 8.0},
	{"id": "LEGACY_OLD_H11", "center": [-63.0, 4.0, 212.0], "floor_y": 4.0, "w": 11.0, "d": 11.0, "h": 7.0},
	{"id": "LEGACY_OLD_H12", "center": [-139.0, 4.4, 208.0], "floor_y": 4.4, "w": 15.0, "d": 13.0, "h": 7.0},
]
const SHOWCASE_FULL_STRIP_IDS := [
	"CASTLE_MAIN", "LEGACY_OLD_B02", "LEGACY_OLD_B03", "LEGACY_OLD_B11", "LEGACY_OLD_H11", "LEGACY_OLD_H12"
]
const FAST_CELL := 16.0
const SOFT_BUDGET_USEC := 2200

const EXCLUDE := ["terrain", "far", "strata", "road", "path", "water", "bridge", "ground",
	"screen", "media", "poster", "picture", "frame", "theme_", "facade_", "sign", "plaque", "plaza",
	"shore", "ocean", "river", "deck", "pier", "lamp", "tree", "bench"]

const KEEP_COLLIDER_HINTS := ["terrain", "ground", "road", "path", "bridge", "stair", "step", "ramp",
	"ladder", "floor", "slab", "deck", "pier", "platform", "terrace", "water", "river", "shore",
	"ocean", "theme_", "facade_", "sitefix", "passability", "roadwalking", "entrancesurface", "island"]

var layer: Node
var demolisher: Node3D
var enabled_ids: Array = []
var records: Array = []
var hidden_total := 0
var cleared_total := 0
var disabled_colliders_total := 0
var do_clear := true
var do_hide := true
var do_clean_colliders := true

# Spatial buckets keyed by Vector2i(floor(x / CELL_SIZE), floor(z / CELL_SIZE))
var _record_cells: Dictionary = {}
var _showcase_cells: Dictionary = {}
var _footprint_cells: Dictionary = {}  # Vector2i (16m grid) -> Array[Dictionary]

# Incremental pending discovery / work queues (untyped arrays prevent typed cast error if streamed nodes free)
var _pending_roots: Array = []
var _pending_meshes: Array = []
var _pending_mmis: Array = []
var _pending_colliders: Array = []
var _queued_ids: Dictionary = {}       # instance_id -> true
var _shape_aabb_cache: Dictionary = {} # shape RID/id -> AABB
var _mmi_clear_jobs: Array = []        # [{"mmi": mmi, "rects": Array, "idx": int, "mm": MultiMesh, "removed": int}]
var _last_log_totals := Vector3i(-1, -1, -1)


func setup(p_layer: Node) -> void:
	layer = p_layer
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--themes="):
			enabled_ids = Array(a.substr(9).split(","))
		elif a == "--noclear":
			do_clear = false
		elif a == "--nohide":
			do_hide = false
	var f := FileAccess.open(CONFIG, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return
	for cfg in data["buildings"]:
		var id := str(cfg["id"])
		if enabled_ids.size() > 0 and not enabled_ids.has(id):
			continue
		var full_s := SHOWCASE_FULL_STRIP_IDS.has(id)
		var rec := {
			"id": id,
			"c": Vector3(float(cfg["center"][0]), float(cfg["floor_y"]), float(cfg["center"][2])),
			"w": 28.0 if id == "H01" else float(cfg["w"]) + (4.8 if full_s else 0.0),
			"d": 28.0 if id == "H01" else float(cfg["d"]) + (4.8 if full_s else 0.0),
			"h": 15.0 if id == "H01" else float(cfg["h"]),
			"full_strip": full_s,
		}
		records.append(rec)
		_index_record(rec)
	for ex in SHOWCASE_EXTRAS:
		var eid := str(ex["id"])
		if enabled_ids.size() > 0 and not enabled_ids.has(eid):
			continue
		var erec := {
			"id": eid,
			"c": Vector3(float(ex["center"][0]), float(ex["floor_y"]), float(ex["center"][2])),
			"w": float(ex["w"]),
			"d": float(ex["d"]),
			"h": float(ex["h"]),
			"full_strip": true,
		}
		records.append(erec)
		_index_record(erec)
	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		disp.call("register_handler", 0, "hide_original", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(), true, true, false)
	elif not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	if layer != null and layer.get("world") != null:
		_enqueue_subtree(layer.world)
		if layer.get("stream") != null:
			for ch in layer.stream.get_children():
				var cnm := str(ch.name)
				if cnm.begins_with("Cell_"):
					var ck := _parse_cell_name(cnm)
					if _showcase_cells.has(ck) or ck == Vector2i(-2, -3):
						_strip_showcase_cell_sync(ch)
	if demolisher == null:
		demolisher = DemolitionLandscaping.new()
		demolisher.name = "DemolitionLandscaping"
		add_child(demolisher)
	demolisher.setup(layer)


func _index_record(r: Dictionary) -> void:
	var c: Vector3 = r["c"]
	var is_full := bool(r.get("full_strip", false))
	var half_w: float = float(r["w"]) * 0.5 + (5.0 if is_full else 3.0)
	var half_d: float = float(r["d"]) * 0.5 + (5.0 if is_full else 3.0)
	var x0: int = floori((c.x - half_w) / CELL_SIZE)
	var x1: int = floori((c.x + half_w) / CELL_SIZE)
	var z0: int = floori((c.z - half_d) / CELL_SIZE)
	var z1: int = floori((c.z + half_d) / CELL_SIZE)
	for gx in range(x0, x1 + 1):
		for gz in range(z0, z1 + 1):
			var k := Vector2i(gx, gz)
			if not _record_cells.has(k):
				_record_cells[k] = []
			(_record_cells[k] as Array).append(r)
			if is_full:
				_showcase_cells[k] = true
	var fx0: int = floori((c.x - half_w) / FAST_CELL)
	var fx1: int = floori((c.x + half_w) / FAST_CELL)
	var fz0: int = floori((c.z - half_d) / FAST_CELL)
	var fz1: int = floori((c.z + half_d) / FAST_CELL)
	for fgx in range(fx0, fx1 + 1):
		for fgz in range(fz0, fz1 + 1):
			var fk := Vector2i(fgx, fgz)
			if not _footprint_cells.has(fk):
				_footprint_cells[fk] = []
			(_footprint_cells[fk] as Array).append(r)


func _parse_cell_name(nm: String) -> Vector2i:
	if not nm.begins_with("Cell_"):
		return Vector2i(9999, 9999)
	var parts := nm.substr(5).split("_")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		return Vector2i(int(parts[0]), int(parts[1]))
	return Vector2i(9999, 9999)


func _cell_key(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CELL_SIZE), floori(pos.z / CELL_SIZE))


func _fast_key(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / FAST_CELL), floori(pos.z / FAST_CELL))


func _has_nearby_record(pos: Vector3) -> bool:
	return _footprint_cells.has(_fast_key(pos))


func _aabb_near_record(wa: AABB) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	var c0 := _cell_key(wa.position - Vector3(2.0, 0.0, 2.0))
	var c1 := _cell_key(wa.end + Vector3(2.0, 0.0, 2.0))
	for gx in range(c0.x, c1.x + 1):
		for gz in range(c0.y, c1.y + 1):
			var k := Vector2i(gx, gz)
			if not _record_cells.has(k):
				continue
			for r in _record_cells[k]:
				var rid: String = str(r["id"])
				if seen.has(rid):
					continue
				seen[rid] = true
				var c3: Vector3 = r["c"]
				var hw: float = float(r["w"]) * 0.5 + 1.5
				var hd: float = float(r["d"]) * 0.5 + 1.5
				if wa.end.x >= c3.x - hw and wa.position.x <= c3.x + hw and wa.end.z >= c3.z - hd and wa.position.z <= c3.z + hd:
					out.append(r)
	return out


func _is_skip_node_name(nm: String) -> bool:
	if nm == "StationRebuild" or nm == "IslandArchRebuild" or nm == "FairyNaturePark" or nm == "SkyWhale" or nm == "DistantWorld" or nm == "B3ShaderPrewarmVP" or nm == "GrandObservatoryTower" or nm == "RiverSeaCruise" or nm == "CastleMainHub":
		return true
	if nm.contains("B01_B3_") or nm.contains("B01_B4"):
		return true
	return (nm.begins_with("Far_") or nm.begins_with("FarRealRoofs")
		or nm.begins_with("Terrain") or nm.begins_with("Road")
		or nm.begins_with("BackgroundOcean") or nm.begins_with("CoastalWater")
		or nm.begins_with("ShallowRiver") or nm.begins_with("Sky")
		or nm.begins_with("Renewal") or nm.begins_with("Theme_")
		or nm.begins_with("Nearshore") or nm.begins_with("Coral")
		or nm.begins_with("Reef") or nm.begins_with("Bay")
		or nm.begins_with("B01_") or nm.begins_with("IslandRebuild")
		or nm.begins_with("TravelPlay") or nm.begins_with("TraversalSurfaces")
		or nm.begins_with("Passability") or nm.begins_with("SiteFix")
		or nm.begins_with("WorldBridge") or nm.begins_with("ShowcaseBld") or nm.begins_with("TerrainFix")
		or nm.contains("RoadRebuild") or nm.contains("SiteFix"))


func _should_skip_subtree(node: Node) -> bool:
	if not is_instance_valid(node):
		return true
	if layer != null and (node == layer or layer.is_ancestor_of(node)):
		return true
	var cur: Node = node
	for _hop in range(6):
		if cur == null or not is_instance_valid(cur):
			break
		if layer != null and (cur == layer.world or cur == layer.stream):
			break
		if cur.is_in_group("station_rebuild") or cur.has_meta("station_rebuild") or cur.is_in_group("island_arch_rebuild") or cur.has_meta("island_arch_rebuild"):
			return true
		if _is_skip_node_name(String(cur.name)):
			return true
		cur = cur.get_parent()
	return false


func _enqueue_subtree(root: Node) -> void:
	if _should_skip_subtree(root):
		return
	var stack: Array = [root]
	while not stack.is_empty():
		var raw_n: Variant = stack.pop_back()
		if not is_instance_valid(raw_n):
			continue
		var n := raw_n as Node
		if n == null or _should_skip_subtree(n):
			continue
		_enqueue_single_node(n)
		for ch in n.get_children():
			if not _should_skip_subtree(ch):
				stack.append(ch)


func _on_dispatch_cell(cell: Node, info: Dictionary) -> void:
	if not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	if bool(cell.get_meta("hide_orig_baked_v25", false)):
		return
	var par := cell.get_parent()
	if par != null and bool(par.get_meta("hide_orig_baked_v25", false)):
		return
	var nm := String(info.get("name", cell.name))
	if nm == "Cell_2_2" or nm == "Cell_3_2" or nm == "Far_2_2" or nm == "Far_3_2" or bool(info.get("is_roofs", false)):
		if cell.get_child_count() > 0:
			strip_b01_subtree(cell)
	if bool(info.get("is_far", false)) or bool(info.get("is_roofs", false)):
		return
	if _should_skip_subtree(cell):
		return
	var ck: Vector2i = info.get("coord", Vector2i(9999, 9999))
	if _showcase_cells.has(ck) or ck == Vector2i(-2, -3):
		_strip_showcase_cell_sync(cell)
	if _cell_near_any_record(ck):
		_enqueue_root_node(cell)


func _on_node_added(node: Node) -> void:
	if layer == null or layer.get("world") == null:
		return
	if not is_instance_valid(node) or not (node is Node3D):
		return
	var p := node.get_parent()
	var is_stream_root: bool = (p == layer.stream) or (p == layer.world) or (p != null and p.name == &"DistantWorld")
	if not is_stream_root and not (node is MeshInstance3D or node is MultiMeshInstance3D or node is CollisionShape3D or node is Label3D):
		return
	if layer.world != node and not layer.world.is_ancestor_of(node):
		return
	var nm := str(node.name)
	if nm == "Cell_2_2" or nm == "Cell_3_2" or nm == "Far_2_2" or nm == "Far_3_2" or nm.begins_with("FarRealRoofsAndDecks"):
		if node.get_child_count() > 0:
			strip_b01_subtree(node)
	elif not nm.contains("_B3_") and not nm.contains("_B4") and not nm.begins_with("Fixtures") and not nm.begins_with("Terrain") and not nm.begins_with("Road") and not nm.begins_with("ShallowRiver") and not nm.begins_with("Theme_") and not nm.contains("RoadRebuild") and not nm.contains("SiteFix") and _is_in_b01_cell(node):
		if node is MeshInstance3D:
			_strip_b01_mi(node as MeshInstance3D, {})
		elif node is MultiMeshInstance3D:
			_strip_b01_mmi(node as MultiMeshInstance3D, {})
		elif node is Label3D:
			_strip_b01_label(node as Label3D, {})
		elif node is CollisionShape3D:
			_strip_b01_collider(node as CollisionShape3D, {})
	if _should_skip_subtree(node):
		return
	if nm.begins_with("Cell_"):
		var ck := _parse_cell_name(nm)
		if _showcase_cells.has(ck) or ck == Vector2i(-2, -3):
			call_deferred("_strip_showcase_cell_sync", node)
		if _cell_near_any_record(ck):
			_enqueue_root_node(node)
	elif not _is_in_stream_cell(node):
		_enqueue_single_node(node)


func _cell_near_any_record(ck: Vector2i) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if _record_cells.has(ck + Vector2i(dx, dz)):
				return true
	return false


func _hide_legacy_bridge_plank(mi: MeshInstance3D) -> bool:
	if not mi.visible or mi.mesh == null:
		return false
	var wa := _world_aabb(mi.global_transform, mi.get_aabb())
	var gp := wa.get_center()
	# Original flat thin wooden sheet dangling under rebuilt valley_arch at (-183, 3.2, -194)
	if absf(gp.x + 183.0) <= 14.0 and absf(gp.z + 194.0) <= 6.0 and gp.y >= 2.4 and gp.y <= 3.7 and wa.size.y <= 0.55 and wa.size.x >= 10.0:
		mi.visible = false
		mi.set_meta("ho_mesh_done", true)
		hidden_total += 1
		return true
	return false


func _strip_showcase_cell_sync(cell_ref: Variant) -> void:
	var raw: Variant = (cell_ref as WeakRef).get_ref() if cell_ref is WeakRef else cell_ref
	if not is_instance_valid(raw):
		return
	var cell_root := raw as Node
	if cell_root == null or not cell_root.is_inside_tree():
		return
	var stack: Array = [cell_root]
	while not stack.is_empty():
		var raw_cur: Variant = stack.pop_back()
		if not is_instance_valid(raw_cur):
			continue
		var cur := raw_cur as Node
		if cur == null or _should_skip_subtree(cur):
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if not _hide_legacy_bridge_plank(mi):
				_check_mesh_node(mi)
		elif cur is CollisionShape3D:
			_check_collider_node(cur as CollisionShape3D)
		elif cur is MultiMeshInstance3D:
			var mmi := cur as MultiMeshInstance3D
			if mmi.visible and mmi.multimesh != null and not mmi.has_meta("ho_mmi_done"):
				var mm := mmi.multimesh
				var local_aabb := mm.custom_aabb if mm.custom_aabb.size != Vector3.ZERO else mmi.get_aabb()
				var wa := _world_aabb(mmi.global_transform, local_aabb)
				var near_recs := _aabb_near_record(wa)
				var has_full := false
				var fully_hidden := false
				for r in near_recs:
					if bool(r.get("full_strip", false)):
						has_full = true
						var rc: Vector3 = r["c"]
						var rw: float = float(r["w"]) * 0.5 + 3.0
						var rd: float = float(r["d"]) * 0.5 + 3.0
						if wa.position.x >= rc.x - rw and wa.end.x <= rc.x + rw and wa.position.z >= rc.z - rd and wa.end.z <= rc.z + rd:
							mmi.visible = false
							mmi.set_meta("ho_mmi_done", true)
							hidden_total += 1
							fully_hidden = true
							break
				if not fully_hidden and has_full and (mm.has_meta("_renewal_cpu_buffer") or mm.resource_path.begins_with(SiteClear.STREAM_SCENES)):
					var prev_cnt := _mmi_clear_jobs.size()
					_queue_mmi_clear(mmi)
					if _mmi_clear_jobs.size() > prev_cnt:
						var job: Dictionary = _mmi_clear_jobs.pop_back()
						while not _step_mmi_job(job, 40000):
							pass
		for ch in cur.get_children():
			if not _should_skip_subtree(ch):
				stack.append(ch)


func _is_in_stream_cell(node: Node) -> bool:
	var current := node
	while current != null and current != layer.world:
		if current.get_parent() == layer.stream and str(current.name).begins_with("Cell_"):
			return true
		current = current.get_parent()
	return false


func _enqueue_root_node(node: Node) -> void:
	var id := node.get_instance_id()
	if _queued_ids.has(id):
		return
	_queued_ids[id] = true
	_pending_roots.append(node)


func _enqueue_single_node(node: Node) -> void:
	if node is MeshInstance3D:
		if node.has_meta("ho_mesh_done"):
			return
		var mi := node as MeshInstance3D
		if not mi.visible:
			mi.set_meta("ho_mesh_done", true)
			return
		var gp := mi.global_transform * mi.get_aabb().get_center()
		if not _has_nearby_record(gp):
			mi.set_meta("ho_mesh_done", true)
			return
		var id := node.get_instance_id()
		if not _queued_ids.has(id):
			_queued_ids[id] = true
			_pending_meshes.append(mi)
	elif node is MultiMeshInstance3D:
		if node.has_meta("ho_mmi_done"):
			return
		var mmi := node as MultiMeshInstance3D
		if not mmi.visible or _excluded(str(mmi.name)) or mmi.multimesh == null or mmi.multimesh.instance_count <= 0:
			mmi.set_meta("ho_mmi_done", true)
			return
		var mm := mmi.multimesh
		if mm.mesh == null or mm.mesh is QuadMesh or mm.mesh is TextMesh:
			mmi.set_meta("ho_mmi_done", true)
			return
		if not mm.has_meta("_renewal_cpu_buffer") and not mm.resource_path.begins_with(SiteClear.STREAM_SCENES):
			mmi.set_meta("ho_mmi_done", true)
			return
		var local_aabb := mm.custom_aabb if mm.custom_aabb.size != Vector3.ZERO else mmi.get_aabb()
		var wa := _world_aabb(mmi.global_transform, local_aabb)
		if _aabb_near_record(wa).is_empty():
			mmi.set_meta("ho_mmi_done", true)
			return
		var id := node.get_instance_id()
		if not _queued_ids.has(id):
			_queued_ids[id] = true
			_pending_mmis.append(mmi)
	elif node is CollisionShape3D:
		if node.has_meta("ho_col_done"):
			return
		var cs := node as CollisionShape3D
		var parent := cs.get_parent()
		if parent is StaticBody3D or parent is AnimatableBody3D:
			if not _has_nearby_record(cs.global_position):
				cs.set_meta("ho_col_done", true)
				return
			var id := node.get_instance_id()
			if not _queued_ids.has(id):
				_queued_ids[id] = true
				_pending_colliders.append(cs)


func _excluded(name: String) -> bool:
	var low := name.to_lower()
	for k in EXCLUDE:
		if low.contains(k):
			return true
	return false


func _inside(gp: Vector3, size: Vector3, r: Dictionary) -> bool:
	var c: Vector3 = r["c"]
	var w: float = r["w"]
	var d: float = r["d"]
	var h: float = r["h"]
	var full_s: bool = bool(r.get("full_strip", false))
	var pad := 2.2 if full_s else 1.0
	if absf(gp.x - c.x) > w * 0.5 + pad or absf(gp.z - c.z) > d * 0.5 + pad:
		return false
	if gp.y < c.y - (0.85 if full_s else 0.35) or gp.y > c.y + h + 14.0:
		return false
	if size.x > 80.0 or size.y > 45.0 or size.z > 80.0:
		return false
	if not full_s and size.y < 0.3 and gp.y < c.y + 0.45:
		return false
	if full_s and size.y < 0.3 and gp.y < c.y + 0.25 and size.x > 4.0 and size.z > 4.0:
		return false
	return true


func _uses_protected_shader(mat: Material) -> bool:
	if mat is ShaderMaterial and mat.shader:
		return mat.shader.resource_path.to_lower().find("gauze_bay") >= 0
	return false


func _is_protected_mesh(mi: MeshInstance3D, full_strip_ctx: bool = false) -> bool:
	if mi.is_in_group("station_rebuild") or mi.has_meta("station_rebuild") or mi.is_in_group("island_arch_rebuild") or mi.has_meta("island_arch_rebuild"):
		return true
	if full_strip_ctx:
		var low := str(mi.name).to_lower()
		for tok in ["terrain", "far", "strata", "road", "path", "water", "bridge", "ground", "screen", "media", "poster", "picture", "theme_", "showcasebld", "sign", "plaque", "river", "ocean", "shore"]:
			if low.contains(tok):
				return true
	elif _excluded(str(mi.name)):
		return true
	if mi.mesh is QuadMesh:
		return true
	if mi.material_override and _uses_protected_shader(mi.material_override):
		return true
	if mi.mesh:
		for i in range(mi.mesh.get_surface_count()):
			var ovr := mi.get_surface_override_material(i)
			if ovr and _uses_protected_shader(ovr):
				return true
			var surf_mat := mi.mesh.surface_get_material(i)
			if surf_mat and _uses_protected_shader(surf_mat):
				return true
	return false


func _is_protected_collider(cs: CollisionShape3D) -> bool:
	if cs.disabled or cs.shape == null:
		return true
	if cs.is_in_group("station_rebuild") or cs.has_meta("station_rebuild") or cs.is_in_group("island_arch_rebuild") or cs.has_meta("island_arch_rebuild"):
		return true
	if cs.has_meta("ho_col_done"):
		return true
	var p: Node = cs.get_parent()
	if not (p is StaticBody3D or p is AnimatableBody3D):
		return true
	if p is Area3D or p is CharacterBody3D:
		return true
	if layer != null and layer.is_ancestor_of(cs):
		return true
	var cur: Node = cs
	for _depth in range(4):
		if cur == null:
			break
		var low := str(cur.name).to_lower()
		for h in KEEP_COLLIDER_HINTS:
			if low.contains(h):
				return true
		cur = cur.get_parent()
	return false


func _shape_local_aabb(shape: Shape3D) -> AABB:
	var sid := shape.get_instance_id()
	if _shape_aabb_cache.has(sid):
		return _shape_aabb_cache[sid]
	var aabb := AABB()
	if shape is BoxShape3D:
		var s: Vector3 = (shape as BoxShape3D).size
		aabb = AABB(-s * 0.5, s)
	elif shape is SphereShape3D:
		var r: float = (shape as SphereShape3D).radius
		aabb = AABB(Vector3(-r, -r, -r), Vector3(r * 2.0, r * 2.0, r * 2.0))
	elif shape is CapsuleShape3D:
		var cap := shape as CapsuleShape3D
		aabb = AABB(Vector3(-cap.radius, -cap.height * 0.5, -cap.radius),
			Vector3(cap.radius * 2.0, cap.height, cap.radius * 2.0))
	elif shape is CylinderShape3D:
		var cyl := shape as CylinderShape3D
		aabb = AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius),
			Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	elif shape is ConvexPolygonShape3D:
		var points := (shape as ConvexPolygonShape3D).points
		if not points.is_empty():
			aabb.position = points[0]
			for point in points:
				aabb = aabb.expand(point)
	_shape_aabb_cache[sid] = aabb
	return aabb


func _world_aabb(xform: Transform3D, local_aabb: AABB) -> AABB:
	if local_aabb.size == Vector3.ZERO:
		return AABB(xform.origin, Vector3.ZERO)
	var b := xform.basis
	var c: Vector3 = xform * local_aabb.get_center()
	var hs: Vector3 = local_aabb.size * 0.5
	var ext := Vector3(
		absf(b.x.x) * hs.x + absf(b.y.x) * hs.y + absf(b.z.x) * hs.z,
		absf(b.x.y) * hs.x + absf(b.y.y) * hs.y + absf(b.z.y) * hs.z,
		absf(b.x.z) * hs.x + absf(b.y.z) * hs.y + absf(b.z.z) * hs.z
	)
	return AABB(c - ext, ext * 2.0)


func _check_collider_node(cs: CollisionShape3D) -> void:
	if not do_clean_colliders or not is_instance_valid(cs) or not cs.is_inside_tree():
		return
	var cs_low := str(cs.name).to_lower()
	var p := cs.get_parent()
	var p_low := str(p.name).to_lower() if p != null else ""
	var is_hard_protected := cs_low.contains("terrain") or p_low.contains("terrain") or cs_low.contains("road") or p_low.contains("road") or cs_low.contains("castlemainhub") or p_low.contains("castlemainhub")
	var bypass_slab_hints := false
	if not is_hard_protected and _showcase_cells.has(_cell_key(cs.global_position)):
		var gpos := cs.global_position
		if gpos.x >= -129.0 and gpos.x <= -96.0 and gpos.z >= -3.5 and gpos.z <= 23.5 and gpos.y >= 8.2:
			bypass_slab_hints = true
	if not bypass_slab_hints and _is_protected_collider(cs):
		cs.set_meta("ho_col_done", true)
		return
	if is_hard_protected or cs.disabled or cs.shape == null or cs.has_meta("ho_col_done"):
		cs.set_meta("ho_col_done", true)
		return
	var local_aabb := _shape_local_aabb(cs.shape)
	if local_aabb.size == Vector3.ZERO:
		cs.set_meta("ho_col_done", true)
		return
	var wa := _world_aabb(cs.global_transform, local_aabb)
	var center: Vector3 = wa.get_center()
	var cell := _cell_key(center)
	if not _record_cells.has(cell):
		cs.set_meta("ho_col_done", true)
		return
	var recs: Array = _record_cells[cell]
	var min_y: float = wa.position.y
	var max_y: float = wa.position.y + wa.size.y
	var sx: float = wa.size.x
	var sy: float = wa.size.y
	var sz: float = wa.size.z
	# Never touch oversized terrain/road shells.
	if sx > 24.0 or sz > 24.0 or sy > 24.0:
		cs.set_meta("ho_col_done", true)
		return
	for r in recs:
		var c: Vector3 = r["c"]
		var w: float = float(r["w"])
		var d: float = float(r["d"])
		var full_s: bool = bool(r.get("full_strip", false))
		var hpad := 1.6 if full_s else 0.8
		if absf(center.x - c.x) > w * 0.5 + hpad or absf(center.z - c.z) > d * 0.5 + hpad:
			continue
		if not full_s and (sx > 18.0 or sz > 18.0 or sy > 16.0):
			continue
		var floor_y: float = c.y
		# Preserve sub-floor slabs / foundations safely below walking deck.
		if max_y <= floor_y + 0.12 or min_y < floor_y - (1.50 if full_s else 0.60):
			continue
		# Preserve anything above ceiling unless full_strip showcase building strips original eaves/walls.
		var upper_cap := floor_y + (float(r["h"]) + 5.5 if full_s else 1.15)
		if max_y > upper_cap:
			continue
		# Preserve wide horizontal floor slabs (including 2F..7F decks for non-full-strip buildings).
		# Showcase full_strip buildings rebuild their own floor slabs with stair cutouts, so clean original 2F+ slabs there.
		var is_showcase := SHOWCASE_FULL_STRIP_IDS.has(str(r.get("id", "")))
		if sx >= 2.2 and sz >= 2.2 and sy <= 0.65 and not (is_showcase and min_y >= floor_y + 1.0):
			continue
		# Low non-floor obstacle (or showcase building old wall/eave): disable!
		cs.disabled = true
		cs.set_meta("ho_col_done", true)
		disabled_colliders_total += 1
		return
	cs.set_meta("ho_col_done", true)


func _check_mesh_node(mi: MeshInstance3D) -> void:
	if not do_hide or not is_instance_valid(mi) or not mi.is_inside_tree():
		return
	if not mi.visible or mi.has_meta("ho_mesh_done"):
		return
	var aabb := mi.get_aabb()
	var gp := mi.global_transform * aabb.get_center()
	var key := _cell_key(gp)
	if not _record_cells.has(key):
		mi.set_meta("ho_mesh_done", true)
		return
	var recs: Array = _record_cells[key]
	var has_full := false
	for r in recs:
		if bool(r.get("full_strip", false)) and _inside(gp, aabb.size, r):
			has_full = true
			break
	if _is_protected_mesh(mi, has_full):
		mi.set_meta("ho_mesh_done", true)
		return
	for r in recs:
		if _inside(gp, aabb.size, r):
			mi.visible = false
			mi.set_meta("ho_mesh_done", true)
			hidden_total += 1
			return
	mi.set_meta("ho_mesh_done", true)


func _queue_mmi_clear(mmi: MultiMeshInstance3D) -> void:
	if not do_clear or not is_instance_valid(mmi) or not mmi.is_inside_tree():
		return
	if mmi.has_meta("ho_mmi_done") or mmi.multimesh == null:
		return
	if not mmi.visible:
		mmi.set_meta("ho_mmi_done", true)
		return
	if layer != null and layer.is_ancestor_of(mmi):
		mmi.set_meta("ho_mmi_done", true)
		return
	var mm := mmi.multimesh
	if mm.instance_count <= 0 or mm.mesh == null or mm.mesh is QuadMesh or mm.mesh is TextMesh:
		mmi.set_meta("ho_mmi_done", true)
		return
	# Never call SiteClear.get_valid_buffer() -> mm.buffer GPU readback on non-stream/non-CPU-buffered MMIs.
	if not mm.has_meta("_renewal_cpu_buffer") and not mm.resource_path.begins_with(SiteClear.STREAM_SCENES):
		mmi.set_meta("ho_mmi_done", true)
		return
	var local_aabb := mm.custom_aabb if mm.custom_aabb.size != Vector3.ZERO else mmi.get_aabb()
	var wa := _world_aabb(mmi.global_transform, local_aabb)
	var matched_recs := _aabb_near_record(wa)
	var rects: Array = []
	for r in matched_recs:
		var c3: Vector3 = r["c"]
		rects.append({
			"center": Vector3(c3.x, c3.y + 4.0, c3.z),
			"size": Vector2(float(r["w"]) + 2.0, float(r["d"]) + 2.0),
			"y_min": c3.y - 1.0,
			"y_max": c3.y + float(r["h"]) + 14.0,
		})
	if rects.is_empty():
		mmi.set_meta("ho_mmi_done", true)
		return
	_mmi_clear_jobs.append({
		"mmi": mmi,
		"mm": mm,
		"buffer": PackedFloat32Array(),
		"buffer_loaded": false,
		"stride": SiteClear.instance_stride(mm),
		"rects": rects,
		"xform": mmi.global_transform,
		"source_bounds": local_aabb,
		"idx": 0,
		"kept": [] as Array[int],
		"removed": 0,
	})


func _step_mmi_job(job: Dictionary, span_limit_usec: int) -> bool:
	var mmi_v: Variant = job.get("mmi")
	var mm_v: Variant = job.get("mm")
	if not is_instance_valid(mmi_v) or not is_instance_valid(mm_v):
		return true
	var mmi := mmi_v as MultiMeshInstance3D
	var mm := mm_v as MultiMesh
	if mmi == null or mm == null or not mmi.is_inside_tree():
		return true
	if not mmi.visible or mmi.multimesh == null or mmi.multimesh.instance_count <= 0:
		mmi.set_meta("ho_mmi_done", true)
		return true
	if mmi.multimesh != mm:
		# Material-only swaps keep identical instance counts/transforms; avoid discarding scan progress.
		if mmi.multimesh.instance_count == mm.instance_count:
			mm = mmi.multimesh
			job["mm"] = mm
			# A replacement resource has its own bounds.
			job["source_bounds"] = AABB()
		else:
			if not mmi.has_meta("ho_mmi_done"):
				_queue_mmi_clear(mmi)
			return true
	var n: int = mm.instance_count
	var idx: int = int(job["idx"])
	var kept: Array[int] = job["kept"]
	var rects: Array = job["rects"]
	var xform: Transform3D = job["xform"]
	var buffer: PackedFloat32Array = job["buffer"]
	var t0: int = Time.get_ticks_usec()
	if not bool(job.get("buffer_loaded", false)):
		if not mm.has_meta("_renewal_cpu_buffer") and not mm.resource_path.begins_with(SiteClear.STREAM_SCENES):
			mmi.set_meta("ho_mmi_done", true)
			return true
		buffer = SiteClear.get_valid_buffer(mm, false)
		job["buffer"] = buffer
		job["buffer_loaded"] = true
		if buffer.is_empty():
			mmi.set_meta("ho_mmi_done", true)
			return true
		if (Time.get_ticks_usec() - t0) >= span_limit_usec and idx < n:
			return false
	var stride: int = job["stride"]
	while idx < n:
		var offset := idx * stride
		var origin := Vector3(buffer[offset + 3], buffer[offset + 7], buffer[offset + 11])
		var wp: Vector3 = xform * origin
		var hit := false
		for rect in rects:
			var rc: Vector3 = rect["center"]
			var rs: Vector2 = rect["size"]
			if absf(wp.x - rc.x) <= rs.x * 0.5 and absf(wp.z - rc.z) <= rs.y * 0.5:
				if wp.y >= float(rect["y_min"]) and wp.y <= float(rect["y_max"]):
					hit = true
					break
		if hit:
			job["removed"] = int(job["removed"]) + 1
		else:
			kept.append(idx)
		idx += 1
		if (idx & 15) == 0 and (Time.get_ticks_usec() - t0) >= span_limit_usec:
			job["idx"] = idx
			return false
	var removed: int = int(job["removed"])
	if removed > 0:
		if kept.is_empty():
			var empty_mm := MultiMesh.new()
			empty_mm.transform_format = mm.transform_format
			empty_mm.use_colors = mm.use_colors
			empty_mm.use_custom_data = mm.use_custom_data
			empty_mm.mesh = mm.mesh
			empty_mm.instance_count = 0
			mmi.multimesh = empty_mm
			mmi.visible = false
			cleared_total += removed
			mmi.set_meta("ho_mmi_done", true)
			return true
		if kept.size() > 64 and (Time.get_ticks_usec() - t0) >= span_limit_usec:
			job["idx"] = idx
			return false
		var source_bounds: AABB = job["source_bounds"]
		SiteClear.apply_mmi_edits(mmi, PackedInt32Array(kept), {}, false, source_bounds)
		cleared_total += removed
	job["idx"] = idx
	mmi.set_meta("ho_mmi_done", true)
	return true


func _process(_delta: float) -> void:
	if layer == null or layer.get("world") == null or records.is_empty():
		return
	if has_pending():
		_drain_budgeted(SOFT_BUDGET_USEC)


func has_pending() -> bool:
	return (not _pending_roots.is_empty()
		or not _pending_meshes.is_empty()
		or not _pending_mmis.is_empty()
		or not _pending_colliders.is_empty()
		or not _mmi_clear_jobs.is_empty())


func prepare_landing_collisions(center: Vector3, radius: float) -> bool:
	if not do_clean_colliders or records.is_empty() or layer.stream == null:
		return true
	var start := FrameBudget.begin_span()
	var deadline := start + FrameBudget.remaining_usec(2000, "hide_landing")
	var min_cell := _cell_key(center - Vector3(radius, 0.0, radius))
	var max_cell := _cell_key(center + Vector3(radius, 0.0, radius))
	for z in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			if not _record_cells.has(Vector2i(x, z)):
				continue
			var cell: Node = layer.stream.get_node_or_null("Cell_%d_%d" % [x, z])
			if cell == null or cell.has_meta("ho_landing_collisions_done"):
				continue
			var colliders: Array = cell.get_meta("ho_landing_colliders", [])
			if colliders.is_empty():
				colliders = cell.find_children("*", "CollisionShape3D", true, false)
				cell.set_meta("ho_landing_colliders", colliders)
			var index: int = cell.get_meta("ho_landing_collider_index", 0)
			while index < colliders.size():
				if Time.get_ticks_usec() >= deadline:
					cell.set_meta("ho_landing_collider_index", index)
					FrameBudget.end_span(start, "hide_landing")
					return false
				var shape: Variant = colliders[index]
				index += 1
				if not is_instance_valid(shape) or shape.has_meta("ho_col_done"):
					continue
				var parent: Node = shape.get_parent()
				if (parent is StaticBody3D or parent is AnimatableBody3D) and _has_nearby_record(shape.global_position):
					_check_collider_node(shape)
			cell.remove_meta("ho_landing_colliders")
			if cell.has_meta("ho_landing_collider_index"):
				cell.remove_meta("ho_landing_collider_index")
			cell.set_meta("ho_landing_collisions_done", true)
	FrameBudget.end_span(start, "hide_landing")
	return true

func _drain_budgeted(soft_cap_usec: int) -> int:
	var work_count := 0
	var span := FrameBudget.begin_span()
	var budget := FrameBudget.remaining_usec(soft_cap_usec, "hide_original")
	if budget < FrameBudget.MIN_STEP_USEC:
		FrameBudget.end_span(span, "hide_original")
		return 0

	var root_budget := mini(budget, 900)
	while not _pending_roots.is_empty() and (Time.get_ticks_usec() - span) < root_budget:
		var raw_node: Variant = _pending_roots.pop_back()
		if not is_instance_valid(raw_node):
			continue
		var node := raw_node as Node
		if node == null or not node.is_inside_tree() or _should_skip_subtree(node):
			continue
		var stack: Array = [node]
		while not stack.is_empty():
			var raw_cur: Variant = stack.pop_back()
			if not is_instance_valid(raw_cur):
				continue
			var cur := raw_cur as Node
			if cur == null or _should_skip_subtree(cur):
				continue
			_enqueue_single_node(cur)
			for ch in cur.get_children():
				if not _should_skip_subtree(ch):
					stack.append(ch)
			work_count += 1
			if (Time.get_ticks_usec() - span) >= root_budget:
				for rem in stack:
					if is_instance_valid(rem):
						_pending_roots.push_back(rem)
				break

	while not _pending_colliders.is_empty() and (Time.get_ticks_usec() - span) < budget:
		var raw_cs: Variant = _pending_colliders.pop_front()
		if is_instance_valid(raw_cs) and raw_cs is CollisionShape3D:
			var cs := raw_cs as CollisionShape3D
			if cs.is_inside_tree():
				_check_collider_node(cs)
				work_count += 1

	while not _pending_meshes.is_empty() and (Time.get_ticks_usec() - span) < budget:
		var raw_mi: Variant = _pending_meshes.pop_front()
		if is_instance_valid(raw_mi) and raw_mi is MeshInstance3D:
			var mi := raw_mi as MeshInstance3D
			if mi.is_inside_tree():
				_check_mesh_node(mi)
				work_count += 1

	while not _pending_mmis.is_empty() and _mmi_clear_jobs.size() < 2 and (Time.get_ticks_usec() - span) < budget - 150:
		var raw_mmi: Variant = _pending_mmis.pop_front()
		if is_instance_valid(raw_mmi) and raw_mmi is MultiMeshInstance3D:
			var mmi := raw_mmi as MultiMeshInstance3D
			if mmi.is_inside_tree():
				_queue_mmi_clear(mmi)
				work_count += 1

	var unbuffered_loads := 0
	while not _mmi_clear_jobs.is_empty() and (Time.get_ticks_usec() - span) < budget:
		var job: Dictionary = _mmi_clear_jobs[0]
		var rem_usec: int = budget - (Time.get_ticks_usec() - span)
		var needs_load: bool = not bool(job.get("buffer_loaded", false))
		if rem_usec <= 0 or (needs_load and ((rem_usec < 350 and work_count > 0) or unbuffered_loads >= 1)):
			break
		if needs_load:
			unbuffered_loads += 1
		if _step_mmi_job(job, rem_usec):
			_mmi_clear_jobs.pop_front()
		work_count += 1

	FrameBudget.end_span(span, "hide_original")
	var totals := Vector3i(hidden_total, cleared_total, disabled_colliders_total)
	if OS.get_cmdline_user_args().has("--perf-log") and totals != _last_log_totals and (hidden_total > 0 or cleared_total > 0 or disabled_colliders_total > 0):
		_last_log_totals = totals
		print("HIDE_ORIGINAL hidden_mesh=%d cleared_instances=%d disabled_colliders=%d" % [
			hidden_total, cleared_total, disabled_colliders_total])
	return work_count


func apply() -> void:
	if demolisher != null and demolisher.has_method("apply"):
		demolisher.call("apply")
	if layer == null or layer.get("world") == null or records.is_empty():
		return
	_drain_budgeted(SOFT_BUDGET_USEC)


func flush_demolition() -> void:
	if demolisher != null and demolisher.has_method("flush_all"):
		demolisher.call("flush_all")


func flush_near_budgeted(_center: Vector3, _radius: float, max_usec: int = 2000) -> int:
	if layer == null or layer.get("world") == null or records.is_empty():
		return 0
	return _drain_budgeted(max_usec)


## Synchronous pre-restyle cleanup for Haifeng Station (B01 + B01_UPPER).
## Runs BEFORE Batch3/Batch4 so legacy B01/B01_UPPER meshes, Far_* batches, old stair
## colliders, mossy boulder, floating veranda banners, and mid-road RD_TOUR_TOWN signpost
## are removed cleanly while preserving Canal Bridge, Z01, P140_BOARD_Z01, and SVG/photo exhibits.
func strip_b01_before_restyle() -> Dictionary:
	var stats := {"hidden_mi": 0, "hidden_lbl": 0, "stripped_mmi": 0, "removed_inst": 0, "disabled_col": 0}
	if layer == null or layer.get("world") == null:
		return stats
	var world_node: Node = layer.get("world") as Node
	var stream_node: Node = layer.get("stream") as Node
	if stream_node != null:
		for cname in ["Cell_2_2", "Cell_3_2"]:
			var cell := stream_node.get_node_or_null(cname)
			if cell != null and cell.get_child_count() > 0 and not bool(cell.get_meta("hide_orig_baked_v25", false)):
				strip_b01_subtree(cell, stats)
		var dw := stream_node.get_node_or_null("DistantWorld")
		if dw != null and not bool(dw.get_meta("hide_orig_baked_v25", false)):
			for ch in dw.get_children():
				var nm := String(ch.name)
				if (nm == "Far_2_2" or nm == "Far_3_2" or nm.begins_with("FarRealRoofsAndDecks")) and ch.get_child_count() > 0:
					strip_b01_subtree(ch, stats)
	var roots_to_scan: Array = []
	for wch in world_node.get_children():
		roots_to_scan.append(wch)
	var main_root: Node = world_node.get_parent()
	if main_root != null:
		for mch in main_root.get_children():
			if mch != world_node:
				roots_to_scan.append(mch)
	for wch in roots_to_scan:
		if wch == stream_node or (layer != null and (wch == layer or layer.is_ancestor_of(wch))):
			continue
		if wch is CharacterBody3D or wch is Camera3D or wch is DirectionalLight3D or wch is WorldEnvironment or wch is Area3D:
			continue
		var wnm := String(wch.name)
		if wnm == "DistantWorld" or wnm.begins_with("Cell_") or wnm.begins_with("Far_") or wnm.begins_with("Terrain") or wnm.begins_with("Coastal") or wnm.begins_with("Background") or wnm.begins_with("ShallowRiver") or wnm.begins_with("Sky") or wnm.begins_with("Road") or wnm.begins_with("Renewal") or wnm.begins_with("StationRebuild") or wnm == "IslandArchRebuild" or wnm == "FairyNaturePark" or wnm == "SkyWhale":
			continue
		if wch.is_in_group("station_rebuild") or wch.is_in_group("island_arch_rebuild"):
			continue
		strip_b01_subtree(wch, stats)
	return stats


func _is_in_b01_cell(node: Node) -> bool:
	var cur := node
	for _hop in range(8):
		if cur == null:
			break
		var nm := String(cur.name)
		if nm == "StationRebuild" or nm == "IslandArchRebuild" or nm == "FairyNaturePark" or nm == "SkyWhale" or cur.is_in_group("station_rebuild") or cur.is_in_group("island_arch_rebuild"):
			return false
		if nm == "Cell_2_2" or nm == "Cell_3_2" or nm == "Far_2_2" or nm == "Far_3_2" or nm.begins_with("FarRealRoofsAndDecks"):
			return true
		cur = cur.get_parent()
	return false


func strip_b01_subtree(root: Node, stats: Dictionary = {}) -> void:
	if not is_instance_valid(root):
		return
	var stack: Array = [root]
	while not stack.is_empty():
		var raw: Variant = stack.pop_back()
		if not is_instance_valid(raw):
			continue
		var cur := raw as Node
		if cur == null or not cur.is_inside_tree():
			continue
		if cur is CharacterBody3D or cur is RigidBody3D or cur is Area3D or cur is Camera3D:
			continue
		var nm := String(cur.name)
		if nm == "StationRebuild" or nm == "IslandArchRebuild" or nm == "FairyNaturePark" or nm == "SkyWhale" or cur.is_in_group("station_rebuild") or cur.has_meta("station_rebuild") or cur.is_in_group("island_arch_rebuild") or cur.has_meta("island_arch_rebuild"):
			continue
		if layer != null and (cur == layer or layer.is_ancestor_of(cur)):
			continue
		var nlow := nm.to_lower()
		if nlow.begins_with("terrain") or nlow.begins_with("continuousribbon") or nlow.contains("b01_vehicle_pad") or nlow.contains("roadrebuild") or nlow.contains("sitefix"):
			continue
		if cur is MeshInstance3D:
			_strip_b01_mi(cur as MeshInstance3D, stats)
		elif cur is MultiMeshInstance3D:
			_strip_b01_mmi(cur as MultiMeshInstance3D, stats)
		elif cur is Label3D:
			_strip_b01_label(cur as Label3D, stats)
		elif cur is CollisionShape3D:
			_strip_b01_collider(cur as CollisionShape3D, stats)
		for ch in cur.get_children():
			stack.append(ch)


func _b01_is_protected_pos(gp: Vector3, wsz: Vector3, nlow: String) -> bool:
	if nlow.contains("gauze") or nlow.contains("water") or nlow.contains("ocean") or nlow.contains("river") or nlow.contains("scooter") or nlow.contains("vehicle") or nlow.contains("bike") or nlow.contains("p140"):
		return true
	# Preserve large terrain / road ribbons
	if wsz.x > 40.0 or wsz.z > 40.0:
		return true
	# Explicitly un-protect the 2 legacy west veranda posts/caps at x=270/275, z=247.5 (taller/higher than NW bridge handrail)
	if absf(gp.z - 247.50) <= 0.25 and (absf(gp.x - 270.0) <= 0.55 or absf(gp.x - 275.0) <= 0.55) and (gp.y >= 5.05 or wsz.y >= 2.0):
		return false
	# Preserve West Canal Bridge deck + south rail + diagonal NW handrail
	if gp.x <= 279.5 and gp.z >= 248.4 and gp.y <= 6.2:
		return true
	if gp.x <= 278.0 and gp.z >= 246.4 and gp.y <= 5.05 and wsz.y <= 1.45:
		return true
	# Preserve Z01 monument on SE plaza
	if absf(gp.x - 294.5) <= 1.25 and absf(gp.z - 252.0) <= 1.25:
		return true
	# Preserve P140_BOARD_Z01 easel on south portico forecourt
	if absf(gp.x - 283.3) <= 1.15 and absf(gp.z - 243.75) <= 0.65 and gp.y <= 5.5:
		return true
	# Preserve ONLY the low horizontal b01_vehicle_pad ground slab & interactive bike/scooter (x=298/302) on east dock
	if gp.x >= 295.0 and gp.x <= 305.5 and gp.z >= 243.4 and gp.z <= 248.6 and gp.y <= 3.74 and wsz.x >= 4.0 and wsz.z >= 3.0 and wsz.y <= 0.35:
		return true
	if (absf(gp.x - 298.0) <= 0.70 or absf(gp.x - 302.0) <= 0.70) and gp.z >= 244.6 and gp.z <= 247.6 and gp.y >= 3.7 and gp.y <= 5.6:
		return true
	return false


func _b01_in_strip_zone(gp: Vector3, wsz: Vector3, nlow: String) -> bool:
	if _b01_is_protected_pos(gp, wsz, nlow):
		return false
	# Legacy mid-road RD_TOUR_TOWN signpost at (284.0, 3.5..6.2, 252.0)
	if gp.x >= 281.8 and gp.x <= 286.2 and gp.z >= 251.2 and gp.z <= 252.8 and gp.y >= 3.2 and gp.y <= 6.2:
		return true
	# Main B01 & B01_UPPER architectural footprint (including @1842 vault sliver, 292.0 boulder, veranda banners, old bike rack)
	return (gp.x >= 265.0 and gp.x <= 307.5 and gp.z >= 226.0 and gp.z <= 249.6 and gp.y >= 1.8 and gp.y <= 22.0)


func _strip_b01_mi(mi: MeshInstance3D, stats: Dictionary) -> void:
	if not mi.is_inside_tree() or not mi.visible or mi.mesh == null or mi.mesh is QuadMesh:
		return
	var mat_ov := mi.material_override
	if mat_ov != null and _uses_protected_shader(mat_ov):
		return
	var aabb := mi.get_aabb()
	var gp := mi.global_transform * aabb.get_center()
	var wsz := (mi.global_transform.basis * aabb.size).abs()
	if not _b01_in_strip_zone(gp, wsz, String(mi.name).to_lower()):
		return
	mi.visible = false
	mi.set_meta("ho_mesh_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	hidden_total += 1
	stats["hidden_mi"] = int(stats.get("hidden_mi", 0)) + 1


func _strip_b01_label(lbl: Label3D, stats: Dictionary) -> void:
	if not lbl.is_inside_tree() or not lbl.visible:
		return
	var p := lbl.global_position
	var hide_it := false
	# @9500/@9501 old veranda banners, @47468 boulder sign, @9470 old facade title, @65107 B01_UPPER floating sign,
	# @36640 mid-road signpost, @47438 east bike rack label, @47555 east slow-travel label
	if (absf(p.x - 287.2) <= 1.2 and absf(p.z - 248.35) <= 0.6 and p.y >= 6.2) \
		or (absf(p.x - 292.0) <= 1.2 and absf(p.z - 247.6) <= 0.6) \
		or (absf(p.x - 280.0) <= 1.0 and absf(p.z - 242.45) <= 0.45 and p.y >= 6.9) \
		or (absf(p.x - 297.0) <= 1.0 and absf(p.z - 236.97) <= 0.45 and p.y >= 6.3 and p.y <= 7.2) \
		or (absf(p.x - 284.0) <= 1.2 and absf(p.z - 252.0) <= 0.7 and p.y >= 4.4) \
		or (absf(p.x - 304.5) <= 1.2 and absf(p.z - 246.14) <= 0.6) \
		or (absf(p.x - 300.0) <= 1.2 and absf(p.z - 244.0) <= 0.6):
		hide_it = true
	if hide_it:
		lbl.visible = false
		stats["hidden_lbl"] = int(stats.get("hidden_lbl", 0)) + 1


func _strip_b01_collider(cs: CollisionShape3D, stats: Dictionary) -> void:
	if not cs.is_inside_tree() or cs.disabled or cs.shape == null or cs.has_meta("ho_col_done"):
		return
	var parent := cs.get_parent()
	if not (parent is StaticBody3D or parent is AnimatableBody3D):
		return
	if parent is Area3D or parent is CharacterBody3D:
		return
	if layer != null and layer.is_ancestor_of(cs):
		return
	var pnorm := String(parent.name).to_lower()
	if pnorm.contains("roadrebuild") or pnorm.contains("sitefix") or pnorm.contains("b01_vehicle_pad") or pnorm.contains("terrain") or pnorm.contains("passability"):
		return
	var local_aabb := _shape_local_aabb(cs.shape)
	var wa := cs.global_transform * local_aabb
	var gp := wa.get_center()
	var wsz := wa.size.abs()
	if not _b01_in_strip_zone(gp, wsz, String(cs.name).to_lower() + "_" + pnorm):
		return
	if wsz.x >= 28.0 or wsz.z >= 28.0:
		return
	# Preserve wide ground floor slabs (1F <= 3.85m) and B01_UPPER main room floor slabs (2F ~7.4m, 3F ~10.5m)
	var is_wide_slab := wsz.x >= 2.2 and wsz.z >= 2.2 and wsz.y <= 0.65
	if is_wide_slab and gp.y <= 3.85:
		return
	if wsz.x >= 4.0 and wsz.z >= 4.0 and wsz.y <= 0.65 and gp.x >= 292.8 and gp.x <= 301.2 and gp.z >= 227.8 and gp.z <= 236.2 and (absf(gp.y - 7.3) <= 0.45 or absf(gp.y - 10.4) <= 0.45):
		return
	cs.disabled = true
	cs.set_meta("ho_col_done", true)
	disabled_colliders_total += 1
	stats["disabled_col"] = int(stats.get("disabled_col", 0)) + 1


func _strip_b01_mmi(mmi: MultiMeshInstance3D, stats: Dictionary) -> void:
	if mmi.has_meta("ho_b01_stripped") or mmi.multimesh == null or not mmi.visible:
		return
	var mm: MultiMesh = mmi.multimesh
	var ic: int = mm.instance_count
	if ic <= 0 or mm.mesh == null or mm.mesh is QuadMesh:
		mmi.set_meta("ho_b01_stripped", true)
		return
	var nlow := String(mmi.name).to_lower()
	if nlow.begins_with("terrain") or nlow.contains("foliage") or nlow.contains("deferred") or nlow.contains("water"):
		mmi.set_meta("ho_b01_stripped", true)
		return
	var wa := mmi.global_transform * mmi.get_aabb()
	if wa.size.length_squared() > 0.01 and (wa.end.x < 265.0 or wa.position.x > 308.0 or wa.end.z < 225.5 or wa.position.z > 253.5):
		mmi.set_meta("ho_b01_stripped", true)
		return
	var buf := SiteClear.get_valid_buffer(mm)
	var mesh_aabb := mm.mesh.get_aabb()
	var mctr := mesh_aabb.get_center()
	var msz := mesh_aabb.size
	var kept := PackedInt32Array()
	var gx := mmi.global_transform
	for i in range(ic):
		var xf := gx * SiteClear.get_instance_xf(mm, buf, i)
		var wctr := xf * mctr
		var wsz := (xf.basis * msz).abs()
		if not _b01_in_strip_zone(wctr, wsz, nlow):
			kept.append(i)
	var removed := ic - kept.size()
	mmi.set_meta("ho_b01_stripped", true)
	if removed <= 0:
		return
	if kept.is_empty():
		var empty_mm := mm.duplicate(false) as MultiMesh
		if empty_mm != null:
			empty_mm.instance_count = 0
			mmi.multimesh = empty_mm
		mmi.visible = false
		mmi.set_meta("ho_mmi_done", true)
		mmi.set_meta("b3_split_done", true)
		mmi.set_meta("b4_done", true)
	else:
		SiteClear.apply_mmi_edits(mmi, kept)
	cleared_total += removed
	stats["stripped_mmi"] = int(stats.get("stripped_mmi", 0)) + 1
	stats["removed_inst"] = int(stats.get("removed_inst", 0)) + removed

