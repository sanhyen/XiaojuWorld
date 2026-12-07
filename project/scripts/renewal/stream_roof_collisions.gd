extends Node
## F4: 流式保留建筑屋顶碰撞自动补齐（不增删 streamed Cell_* 子节点）
##
## 在 stream_precision160 Cell_* 流式加载后，检测 creative_places110.json 中
## 34 处未重建且未拆除的保留建筑（STREAM_REMAINING: 25 栋独立建筑 + 9 座 *_UPPER 附属阁楼），
## 为缺失实体屋顶碰撞的 PrecisionLibrary ArrayMesh 石瓦屋面、BoxMesh 屋檐侧翼与
## 防御性 MeshInstance3D 屋面生成 Layer 1 StaticBody3D 碰撞，统一挂载于
## RenewalLayer/StreamRoofCollisions/RoofRoots 下并在 Cell_* 卸载时同步释放。

const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")

const CREATIVE_PLACES_JSON := "res://data/creative_places110.json"
const BUILDINGS_0170_JSON := "res://data/renewal/buildings_0170.json"
const CELL_SIZE := 96.0
const LAYER_WORLD := 1

const DEMOLISHED_IDS := [
	"H14", "BAKERY", "LISTENING_WEST", "LISTENING_EAST",
	"THEME_EVERYDAY", "CRAFT", "H13", "THEME_WAITING",
	"THEME_FROST", "THEME_BLOSSOM", "H10", "AZURE_VIEW",
	"CASTLE_PAPER", "CASTLE_CLOTH",
]
const SHOWCASE_IDS := ["CASTLE_MAIN"]
const STATION_IDS := ["B01", "B01_UPPER"]
const ISLAND_ARCH_IDS := [
	"ISLAND_LOBBY", "VILLA_0", "VILLA_1", "VILLA_2", "VILLA_3",
	"FOREST_LODGE", "FOREST_OBSERVATORY",
	"TREEHOUSE_1", "TREEHOUSE_2", "TREEHOUSE_3", "TREEHOUSE_4",
]

var layer: Node
var world: Node
var stream: Node
var _roof_root: Node3D

var _remaining: Array[Dictionary] = []
var _excluded: Array[Dictionary] = []
var _cell_buildings: Dictionary = {}   # Vector2i -> Array[Dictionary]
var _excluded_cells: Dictionary = {}   # Vector2i -> Array[Dictionary]

var _pending_cells: Dictionary = {}    # int (cell instance_id) -> {"node": Node, "added_msec": int}
var _cell_holders: Dictionary = {}     # int (cell instance_id) -> Node3D
var _box_dedup: Dictionary = {}        # int (cell instance_id) -> Dictionary (dedup key -> true)
var _trimesh_cache: Dictionary = {}    # int (mesh instance_id) -> ConcavePolygonShape3D

var _cells_processed := 0
var _trimesh_bodies_added := 0
var _box_bodies_added := 0
var _fallback_bodies_added := 0


func setup(p_layer: Node) -> void:
	layer = p_layer
	if layer != null:
		world = layer.get("world")
		stream = layer.get("stream")
	_build_footprint_index()

	_roof_root = Node3D.new()
	_roof_root.name = "RoofRoots"
	add_child(_roof_root)

	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		disp.call("register_handler", 3, "stream_roof_collisions", Callable(self, "_on_dispatch_cell_added"), Callable(self, "_on_dispatch_cell_removed"), Rect2i(), false, false, true)
		flush_now()
	else:
		var tree := get_tree()
		if tree != null:
			if not tree.node_added.is_connected(_on_node_added):
				tree.node_added.connect(_on_node_added)
			if not tree.node_removed.is_connected(_on_node_removed):
				tree.node_removed.connect(_on_node_removed)
		if stream != null:
			for ch in stream.get_children():
				_maybe_enqueue_cell(ch)
			flush_now()


func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null:
		if tree.node_added.is_connected(_on_node_added):
			tree.node_added.disconnect(_on_node_added)
		if tree.node_removed.is_connected(_on_node_removed):
			tree.node_removed.disconnect(_on_node_removed)


func _pick_next_pending_cid() -> int:
	if _pending_cells.is_empty():
		return 0
	var focus_pos := Vector3.ZERO
	var has_focus := false
	if layer != null:
		var p: Variant = layer.get("player")
		if p is Node3D and is_instance_valid(p):
			focus_pos = (p as Node3D).global_position
			has_focus = true
	if not has_focus:
		return int(_pending_cells.keys()[0])
	var best_cid := 0
	var best_d2 := INF
	for cid in _pending_cells.keys():
		var entry: Dictionary = _pending_cells.get(cid, {})
		var cell := entry.get("node") as Node
		if not is_instance_valid(cell):
			return int(cid)
		var ck := _parse_cell_name(String(cell.name))
		var cx := (float(ck.x) + 0.5) * CELL_SIZE
		var cz := (float(ck.y) + 0.5) * CELL_SIZE
		var dx := cx - focus_pos.x
		var dz := cz - focus_pos.z
		var d2 := dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_cid = int(cid)
	return best_cid


func _process(_delta: float) -> void:
	if _pending_cells.is_empty():
		return
	var processed_this_frame := 0
	var local_spent_usec := 0
	var max_cells := 4 if FrameBudget.is_burst_active() else 1
	while not _pending_cells.is_empty():
		if processed_this_frame >= max_cells:
			break
		if processed_this_frame >= 1 and local_spent_usec >= 1200 and not FrameBudget.has_budget(400, 1500, "stream_roof_collisions"):
			break
		var cid := _pick_next_pending_cid()
		if cid == 0:
			break
		var entry: Dictionary = _pending_cells.get(cid, {})
		_pending_cells.erase(cid)
		var cell := entry.get("node") as Node
		if is_instance_valid(cell) and cell.is_inside_tree():
			var span := FrameBudget.begin_span()
			_process_cell(cell)
			local_spent_usec += FrameBudget.end_span(span, "stream_roof_collisions")
			processed_this_frame += 1


func flush_now() -> Dictionary:
	var keys := _pending_cells.keys()
	for cid in keys:
		var entry: Dictionary = _pending_cells.get(cid, {})
		_pending_cells.erase(cid)
		var cell := entry.get("node") as Node
		if is_instance_valid(cell) and cell.is_inside_tree():
			_process_cell(cell)
	return get_stats()


func get_stats() -> Dictionary:
	return {
		"remaining_count": _remaining.size(),
		"excluded_count": _excluded.size(),
		"cells_processed": _cells_processed,
		"trimesh_bodies_added": _trimesh_bodies_added,
		"box_bodies_added": _box_bodies_added,
		"fallback_bodies_added": _fallback_bodies_added,
		"active_holders": _cell_holders.size(),
		"pending_cells": _pending_cells.size(),
	}


func _build_footprint_index() -> void:
	_remaining.clear()
	_excluded.clear()
	_cell_buildings.clear()
	_excluded_cells.clear()

	var excluded_ids := {}
	for id_str in DEMOLISHED_IDS:
		excluded_ids[id_str] = true
	for id_str in SHOWCASE_IDS:
		excluded_ids[id_str] = true
	for id_str in STATION_IDS:
		excluded_ids[id_str] = true
	for id_str in ISLAND_ARCH_IDS:
		excluded_ids[id_str] = true

	if FileAccess.file_exists(BUILDINGS_0170_JSON):
		var bf := FileAccess.open(BUILDINGS_0170_JSON, FileAccess.READ)
		if bf != null:
			var bdata: Variant = JSON.parse_string(bf.get_as_text())
			bf.close()
			if bdata is Dictionary:
				for cfg in (bdata as Dictionary).get("buildings", []):
					if cfg is Dictionary:
						excluded_ids[str((cfg as Dictionary).get("id", ""))] = true

	if FileAccess.file_exists(CREATIVE_PLACES_JSON):
		var cf := FileAccess.open(CREATIVE_PLACES_JSON, FileAccess.READ)
		if cf != null:
			var cdata: Variant = JSON.parse_string(cf.get_as_text())
			cf.close()
			if cdata is Dictionary:
				for pl in (cdata as Dictionary).get("places", []):
					if not (pl is Dictionary):
						continue
					var p := pl as Dictionary
					var pid := str(p.get("id", ""))
					var ctr: Array = p.get("center", [])
					var sz: Array = p.get("size", [])
					if pid.is_empty() or ctr.size() < 3 or sz.size() < 2:
						continue
					var cx := float(ctr[0])
					var cy := float(ctr[1])
					var cz := float(ctr[2])
					var hw := float(sz[0]) * 0.5
					var hd := float(sz[1]) * 0.5
					var fy := cy
					var top_fl := cy
					var floors: Array = p.get("floors", [])
					if not floors.is_empty():
						fy = float(floors[0])
						top_fl = float(floors[floors.size() - 1])
					if excluded_ids.has(pid):
						var ex_rec := {"id": pid, "cx": cx, "cz": cz, "hw": hw, "hd": hd}
						_excluded.append(ex_rec)
						_index_into_cells(_excluded_cells, ex_rec, 2.0)
					else:
						var rem_rec := {
							"id": pid,
							"cx": cx,
							"cz": cz,
							"hw": hw,
							"hd": hd,
							"fy": fy,
							"y_min": fy + 2.5,
							"y_max": maxf(fy + 58.0, top_fl + 30.0),
						}
						_remaining.append(rem_rec)
						_index_into_cells(_cell_buildings, rem_rec, 1.5)

	# Guard Grand Observatory Tower footprint explicitly
	var tower_rec := {"id": "GRAND_TOWER", "cx": 10.0, "cz": -230.0, "hw": 24.0, "hd": 24.0}
	_excluded.append(tower_rec)
	_index_into_cells(_excluded_cells, tower_rec, 2.0)


func _index_into_cells(target: Dictionary, rec: Dictionary, pad: float) -> void:
	var cx := float(rec["cx"])
	var cz := float(rec["cz"])
	var hw := float(rec["hw"]) + pad
	var hd := float(rec["hd"]) + pad
	var ix0 := floori((cx - hw) / CELL_SIZE)
	var ix1 := floori((cx + hw) / CELL_SIZE)
	var iz0 := floori((cz - hd) / CELL_SIZE)
	var iz1 := floori((cz + hd) / CELL_SIZE)
	for ix in range(ix0, ix1 + 1):
		for iz in range(iz0, iz1 + 1):
			var k := Vector2i(ix, iz)
			if not target.has(k):
				target[k] = []
			(target[k] as Array).append(rec)


func _parse_cell_name(node_name: String) -> Vector2i:
	var parts := node_name.split("_")
	if parts.size() >= 3 and parts[0] == "Cell":
		return Vector2i(int(parts[1]), int(parts[2]))
	return Vector2i(999999, 999999)


func _on_dispatch_cell_added(cell: Node, _info: Dictionary) -> void:
	_maybe_enqueue_cell(cell)


func _on_dispatch_cell_removed(cell: Node, _info: Dictionary) -> void:
	_on_node_removed(cell)


func _on_node_added(node: Node) -> void:
	_maybe_enqueue_cell(node)


func _maybe_enqueue_cell(node: Node) -> void:
	if node == null or stream == null:
		return
	if node.get_parent() != stream:
		return
	var nname := String(node.name)
	if not nname.begins_with("Cell_"):
		return
	var ckey := _parse_cell_name(nname)
	if not _cell_buildings.has(ckey):
		return
	var cid := node.get_instance_id()
	if _cell_holders.has(cid) or _pending_cells.has(cid):
		return
	_pending_cells[cid] = {"node": node, "added_msec": Time.get_ticks_msec()}


func _on_node_removed(node: Node) -> void:
	if node == null:
		return
	var cid := node.get_instance_id()
	_pending_cells.erase(cid)
	_box_dedup.erase(cid)
	if _cell_holders.has(cid):
		var holder := _cell_holders[cid] as Node
		_cell_holders.erase(cid)
		if is_instance_valid(holder):
			holder.queue_free()


func _match_remaining_building(gp: Vector3, wa_end_y: float, cands: Array) -> Dictionary:
	var ck := Vector2i(floori(gp.x / CELL_SIZE), floori(gp.z / CELL_SIZE))
	var ex_list: Array = _excluded_cells.get(ck, [])
	for r_raw in cands:
		var r := r_raw as Dictionary
		var cx := float(r["cx"])
		var cz := float(r["cz"])
		var hw := float(r["hw"])
		var hd := float(r["hd"])
		if absf(gp.x - cx) > hw + 1.2 or absf(gp.z - cz) > hd + 1.2:
			continue
		if wa_end_y < float(r["y_min"]) or wa_end_y > float(r["y_max"]):
			continue
		var in_core := absf(gp.x - cx) <= hw and absf(gp.z - cz) <= hd
		if not in_core:
			var blocked_by_excluded := false
			for e_raw in ex_list:
				var e := e_raw as Dictionary
				if absf(gp.x - float(e["cx"])) <= float(e["hw"]) + 0.35 and absf(gp.z - float(e["cz"])) <= float(e["hd"]) + 0.35:
					blocked_by_excluded = true
					break
			if blocked_by_excluded:
				continue
		else:
			# Even inside nominal core, guard against strict demolished/rebuilt interior overlap if any
			var blocked_core := false
			for e_raw in ex_list:
				var e := e_raw as Dictionary
				if absf(gp.x - float(e["cx"])) <= float(e["hw"]) and absf(gp.z - float(e["cz"])) <= float(e["hd"]):
					var d_rem := Vector2(gp.x - cx, gp.z - cz).length()
					var d_ex := Vector2(gp.x - float(e["cx"]), gp.z - float(e["cz"])).length()
					if d_ex < d_rem:
						blocked_core = true
						break
			if blocked_core:
				continue
		return r
	return {}


func _world_aabb(xf: Transform3D, local_aabb: AABB) -> AABB:
	if local_aabb.size == Vector3.ZERO:
		return AABB(xf.origin, Vector3.ZERO)
	var b := xf.basis
	var ctr := xf * local_aabb.get_center()
	var hs := local_aabb.size * 0.5
	var ext := Vector3(
		absf(b.x.x) * hs.x + absf(b.y.x) * hs.y + absf(b.z.x) * hs.z,
		absf(b.x.y) * hs.x + absf(b.y.y) * hs.y + absf(b.z.y) * hs.z,
		absf(b.x.z) * hs.x + absf(b.y.z) * hs.y + absf(b.z.z) * hs.z
	)
	return AABB(ctr - ext, ext * 2.0)


func _collect_existing_col_aabbs(cell: Node, min_y_cut: float) -> Array[AABB]:
	var out: Array[AABB] = []
	var stack: Array[Node] = [cell]
	while not stack.is_empty():
		var cur := stack.pop_back() as Node
		if cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			if not cs.disabled and cs.shape != null:
				var p := cs.get_parent()
				if p is StaticBody3D or p is AnimatableBody3D:
					var laabb := _shape_local_aabb(cs.shape)
					if laabb.size != Vector3.ZERO:
						var wa := _world_aabb(cs.global_transform, laabb)
						if wa.size.x <= 35.0 and wa.size.z <= 35.0 and wa.size.y <= 35.0 and wa.end.y >= min_y_cut:
							out.append(wa)
		for ch in cur.get_children():
			stack.append(ch)
	return out


func _shape_local_aabb(sh: Shape3D) -> AABB:
	if sh is BoxShape3D:
		var sz := (sh as BoxShape3D).size
		return AABB(-sz * 0.5, sz)
	if sh is ConcavePolygonShape3D:
		var pts := (sh as ConcavePolygonShape3D).get_faces()
		if pts.is_empty():
			return AABB()
		var aabb := AABB(pts[0], Vector3.ZERO)
		for i in range(1, pts.size()):
			aabb = aabb.expand(pts[i])
		return aabb
	if sh is ConvexPolygonShape3D:
		var pts := (sh as ConvexPolygonShape3D).points
		if pts.is_empty():
			return AABB()
		var aabb := AABB(pts[0], Vector3.ZERO)
		for i in range(1, pts.size()):
			aabb = aabb.expand(pts[i])
		return aabb
	if sh is SphereShape3D:
		var r := (sh as SphereShape3D).radius
		return AABB(Vector3(-r, -r, -r), Vector3(r * 2.0, r * 2.0, r * 2.0))
	if sh is CapsuleShape3D:
		var cap := sh as CapsuleShape3D
		return AABB(Vector3(-cap.radius, -cap.height * 0.5, -cap.radius), Vector3(cap.radius * 2.0, cap.height, cap.radius * 2.0))
	if sh is CylinderShape3D:
		var cyl := sh as CylinderShape3D
		return AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	return AABB()


func _is_stone_roof_material(mat: Material) -> bool:
	if mat == null:
		return false
	if mat is ShaderMaterial:
		var rname := str(mat.resource_name)
		return rname == "B3_pl_stone_dark" or rname == "B3_pl_tile_cyan"
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		if sm.albedo_texture == null:
			return false
		var tpath := str(sm.albedo_texture.resource_path).to_lower()
		if not tpath.contains("precision_library_stone"):
			return false
		var hex := sm.albedo_color.to_html(false).to_lower()
		return hex == "214d49" or hex == "427e70"
	return false


func _is_wood_material(mat: Material) -> bool:
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		if sm.albedo_texture != null and str(sm.albedo_texture.resource_path).to_lower().contains("precision_library_wood"):
			return true
	elif mat is ShaderMaterial:
		if str(mat.resource_name).begins_with("B3_pl_wood"):
			return true
	return false


func _is_mmi_stone_roof_mesh(mmi: MultiMeshInstance3D, mesh: ArrayMesh) -> bool:
	var sc := mesh.get_surface_count()
	if sc <= 0:
		return false
	var any_wood := false
	for s in range(sc):
		var smat := mesh.surface_get_material(s)
		if _is_stone_roof_material(smat):
			return true
		if _is_wood_material(smat):
			any_wood = true
	if not any_wood and _is_stone_roof_material(mmi.material_override):
		return true
	return false


func _is_covered_by_existing(wa: AABB, existing: Array[AABB], added: Array[AABB], space_state: PhysicsDirectSpaceState3D, y_tol: float) -> bool:
	var gp := wa.get_center()
	var shrink_x := 0.15 if wa.size.x > 0.32 else 0.0
	var shrink_z := 0.15 if wa.size.z > 0.32 else 0.0
	var probe := AABB(
		wa.position + Vector3(shrink_x, 0.0, shrink_z),
		Vector3(maxf(0.01, wa.size.x - shrink_x * 2.0), maxf(0.01, wa.size.y), maxf(0.01, wa.size.z - shrink_z * 2.0))
	)
	for ex in existing:
		if ex.size.x <= 0.0 or ex.size.y <= 0.0 or ex.size.z <= 0.0:
			continue
		if absf(ex.end.y - wa.end.y) <= y_tol and ex.intersects(probe):
			return true
	for ad in added:
		if absf(ad.end.y - wa.end.y) <= 0.20 and ad.get_center().distance_to(gp) <= 0.25:
			return true
	if space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(gp.x, wa.end.y + 0.20, gp.z),
			Vector3(gp.x, wa.end.y - 0.35, gp.z),
			LAYER_WORLD
		)
		var hit := space_state.intersect_ray(q)
		if not hit.is_empty():
			var hy: float = (hit["position"] as Vector3).y
			if absf(hy - wa.end.y) <= y_tol:
				return true
	return false


func _get_trimesh_shape(mesh: Mesh) -> ConcavePolygonShape3D:
	var mid := mesh.get_instance_id()
	if _trimesh_cache.has(mid):
		return _trimesh_cache[mid] as ConcavePolygonShape3D
	var sh := mesh.create_trimesh_shape()
	if sh != null:
		sh.backface_collision = true
		_trimesh_cache[mid] = sh
	return sh


func _process_cell(cell: Node) -> void:
	if not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	var cid := cell.get_instance_id()
	if _cell_holders.has(cid):
		return
	var ckey := _parse_cell_name(String(cell.name))
	var cands: Array = _cell_buildings.get(ckey, [])
	if cands.is_empty():
		return

	var min_fy := 1e9
	for r_raw in cands:
		min_fy = minf(min_fy, float((r_raw as Dictionary)["fy"]))

	var holder := Node3D.new()
	holder.name = "CellRoof_%s" % String(cell.name)
	_roof_root.add_child(holder)
	_cell_holders[cid] = holder
	_box_dedup[cid] = {}
	var dedup: Dictionary = _box_dedup[cid]

	var existing_aabbs := _collect_existing_col_aabbs(cell, min_fy + 2.0)
	var added_slab_aabbs: Array[AABB] = []
	var added_box_aabbs: Array[AABB] = []
	var space_state: PhysicsDirectSpaceState3D = _roof_root.get_world_3d().direct_space_state if _roof_root.get_world_3d() != null else null

	var trimesh_body: StaticBody3D = null
	var box_body: StaticBody3D = null
	var fallback_body: StaticBody3D = null

	var mmis: Array[MultiMeshInstance3D] = []
	var mis: Array[MeshInstance3D] = []
	var stack: Array[Node] = [cell]
	while not stack.is_empty():
		var cur := stack.pop_back() as Node
		if cur is MultiMeshInstance3D:
			mmis.append(cur as MultiMeshInstance3D)
		elif cur is MeshInstance3D:
			mis.append(cur as MeshInstance3D)
		for ch in cur.get_children():
			stack.append(ch)

	# Step 1: PrecisionLibrary ArrayMesh stone roof slabs (use_colors == false)
	for mmi in mmis:
		if not mmi.visible or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var mm := mmi.multimesh
		if mm.use_colors or not (mm.mesh is ArrayMesh):
			continue
		var am := mm.mesh as ArrayMesh
		var maabb := am.get_aabb()
		if maabb.size == Vector3.ZERO:
			continue
		if not _is_mmi_stone_roof_mesh(mmi, am):
			continue
		var buf := SiteClear.get_valid_buffer(mm, false)
		if buf.is_empty() and mm.instance_count > 0:
			continue
		var shape := _get_trimesh_shape(am)
		if shape == null:
			continue
		var mmi_xf := mmi.global_transform
		for i in range(mm.instance_count):
			var wxf := mmi_xf * SiteClear.get_instance_xf(mm, buf, i)
			var wa := _world_aabb(wxf, maabb)
			if maxf(wa.size.x, wa.size.z) < 1.5:
				continue
			var gp := wa.get_center()
			var match_b := _match_remaining_building(gp, wa.end.y, cands)
			if match_b.is_empty():
				continue
			if _is_covered_by_existing(wa, existing_aabbs, added_slab_aabbs, space_state, 0.25):
				continue
			if trimesh_body == null:
				trimesh_body = StaticBody3D.new()
				trimesh_body.name = "TrimeshRoofs"
				trimesh_body.collision_layer = LAYER_WORLD
				trimesh_body.collision_mask = LAYER_WORLD
				holder.add_child(trimesh_body)
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.transform = wxf
			trimesh_body.add_child(cs)
			added_slab_aabbs.append(wa)
			_trimesh_bodies_added += 1

	# Step 2: BoxMesh (use_colors == true) roof wings & chimney caps (CABLE_LOWER, CABLE_UPPER, B12)
	for mmi in mmis:
		if not mmi.visible or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var mm := mmi.multimesh
		if not mm.use_colors or not (mm.mesh is BoxMesh):
			continue
		var low_name := String(mmi.name).to_lower()
		if mmi.has_meta("b3_deferred_foliage") or mmi.is_in_group("B3_DeferredFoliage") \
			or low_name.contains("deferredfoliage") or low_name.contains("_b4_fol_"):
			continue
		var buf := SiteClear.get_valid_buffer(mm, false)
		if buf.is_empty():
			continue
		var bm := mm.mesh as BoxMesh
		var maabb := bm.get_aabb()
		var bsz := bm.size
		var mmi_xf := mmi.global_transform
		for i in range(mm.instance_count):
			var wxf := mmi_xf * SiteClear.get_instance_xf(mm, buf, i)
			var wa := _world_aabb(wxf, maabb)
			if minf(wa.size.x, wa.size.z) < 1.0 or maxf(wa.size.x, wa.size.z) < 1.2 or wa.size.y > 0.8:
				continue
			var col := SiteClear.get_instance_col(mm, buf, i)
			if SiteClear.is_green_foliage_color(col) or SiteClear.is_flower_color(col, wa.size) \
				or (col.h * 360.0 >= 72.0 and col.h * 360.0 <= 188.0 and col.s >= 0.10):
				continue
			var gp := wa.get_center()
			var match_b := _match_remaining_building(gp, wa.end.y, cands)
			if match_b.is_empty() or wa.end.y < float(match_b["fy"]) + 2.8:
				continue
			var dkey := "%s|%s" % [str(snapped(gp, Vector3(0.05, 0.05, 0.05))), str(snapped(wa.size, Vector3(0.05, 0.05, 0.05)))]
			if dedup.has(dkey):
				continue
			if _is_covered_by_existing(wa, existing_aabbs, added_slab_aabbs, space_state, 0.35):
				continue
			if _is_covered_by_existing(wa, added_box_aabbs, [], null, 0.35):
				continue
			dedup[dkey] = true
			if box_body == null:
				box_body = StaticBody3D.new()
				box_body.name = "BoxRoofWings"
				box_body.collision_layer = LAYER_WORLD
				box_body.collision_mask = LAYER_WORLD
				holder.add_child(box_body)
			var box_sh := BoxShape3D.new()
			box_sh.size = Vector3(
				maxf(0.05, wxf.basis.x.length() * bsz.x),
				maxf(0.05, wxf.basis.y.length() * bsz.y),
				maxf(0.05, wxf.basis.z.length() * bsz.z)
			)
			var cs := CollisionShape3D.new()
			cs.shape = box_sh
			cs.transform = Transform3D(wxf.basis.orthonormalized(), wxf.origin)
			box_body.add_child(cs)
			added_box_aabbs.append(wa)
			_box_bodies_added += 1

	# Step 3: Defensive MeshInstance3D fallback
	var all_added: Array[AABB] = []
	all_added.append_array(added_slab_aabbs)
	all_added.append_array(added_box_aabbs)
	for mi in mis:
		if not mi.visible or mi.mesh == null:
			continue
		if mi.mesh is QuadMesh or mi.mesh is TextMesh:
			continue
		var low := String(mi.name).to_lower()
		if low.contains("terrain") or low.contains("road") or low.contains("water") or low.contains("ribbon"):
			continue
		var maabb := mi.mesh.get_aabb()
		var wa := _world_aabb(mi.global_transform, maabb)
		if minf(wa.size.x, wa.size.z) < 0.8 or wa.size.y > 3.5:
			continue
		var gp := wa.get_center()
		var match_b := _match_remaining_building(gp, wa.end.y, cands)
		if match_b.is_empty():
			continue
		if _is_covered_by_existing(wa, existing_aabbs, all_added, space_state, 0.30):
			continue
		var fshape := _get_trimesh_shape(mi.mesh)
		if fshape == null:
			continue
		if fallback_body == null:
			fallback_body = StaticBody3D.new()
			fallback_body.name = "FallbackRoofs"
			fallback_body.collision_layer = LAYER_WORLD
			fallback_body.collision_mask = LAYER_WORLD
			holder.add_child(fallback_body)
		var cs := CollisionShape3D.new()
		cs.shape = fshape
		cs.transform = mi.global_transform
		fallback_body.add_child(cs)
		all_added.append(wa)
		_fallback_bodies_added += 1

	_cells_processed += 1
