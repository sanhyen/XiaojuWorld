extends Node
## 统一流式区块调度器（StreamCellDispatcher）。
## 仅监听 WorldStream / DistantWorld 的直接子节点进出（替代 10+ 处全局 tree.node_added 与 0.5s 轮询），
## 按 O(1) 网格坐标过滤并严格按四阶段流水线派发每个 Cell_* / Far_* / FarRealRoofsAndDecks*：
##   STAGE_A_HIDE      : 原版重叠隐藏 / 拆除 / 清理（严守绝不向 Cell_* 增删子节点规则）
##   STAGE_B_RIVER     : 河道地形裁剪与沿岸自然清理
##   STAGE_C_RESTYLE   : Batch2/3/4 材质翻新与 RealityCleaner（保留 b3_cell_done / b4_cell_done 元数据）
##   STAGE_D_COLLISION : 对剩余可见物补齐世界道具与屋顶碰撞

const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")

const STAGE_A_HIDE := 0
const STAGE_B_RIVER := 1
const STAGE_C_RESTYLE := 2
const STAGE_D_COLLISION := 3
const CELL_SIZE := 96.0
const NO_COORD := Vector2i(999999, 999999)

var layer: Node
var stream: Node
var _distant: Node

# stage -> Array[Dictionary]: {"id", "on_add", "on_remove", "has_rect", "rect", "include_far", "include_roofs"}
var _stages: Array = [[], [], [], []]
var _pending: Dictionary = {}        # int(instance_id) -> Dictionary(cell_info)
var _resident: Dictionary = {}       # int(instance_id) -> Dictionary(cell_info)
var _dispatched_cells := 0


func setup(p_layer: Node) -> void:
	layer = p_layer
	if layer != null:
		stream = layer.get("stream")
	_attach_stream_signals()


func _attach_stream_signals() -> void:
	if stream == null or not is_instance_valid(stream):
		return
	if not stream.child_entered_tree.is_connected(_on_stream_child_entered):
		stream.child_entered_tree.connect(_on_stream_child_entered)
	if not stream.child_exiting_tree.is_connected(_on_stream_child_exiting):
		stream.child_exiting_tree.connect(_on_stream_child_exiting)
	for ch in stream.get_children():
		if ch.name == &"DistantWorld":
			_attach_distant(ch)
		else:
			_record_cell(ch, false)


func _attach_distant(dw: Node) -> void:
	if dw == null or not is_instance_valid(dw) or _distant == dw:
		return
	_distant = dw
	if not _distant.child_entered_tree.is_connected(_on_distant_child_entered):
		_distant.child_entered_tree.connect(_on_distant_child_entered)
	if not _distant.child_exiting_tree.is_connected(_on_distant_child_exiting):
		_distant.child_exiting_tree.connect(_on_distant_child_exiting)
	for ch in _distant.get_children():
		_record_cell(ch, true)


func _exit_tree() -> void:
	if is_instance_valid(stream):
		if stream.child_entered_tree.is_connected(_on_stream_child_entered):
			stream.child_entered_tree.disconnect(_on_stream_child_entered)
		if stream.child_exiting_tree.is_connected(_on_stream_child_exiting):
			stream.child_exiting_tree.disconnect(_on_stream_child_exiting)
	if is_instance_valid(_distant):
		if _distant.child_entered_tree.is_connected(_on_distant_child_entered):
			_distant.child_entered_tree.disconnect(_on_distant_child_entered)
		if _distant.child_exiting_tree.is_connected(_on_distant_child_exiting):
			_distant.child_exiting_tree.disconnect(_on_distant_child_exiting)


static func parse_cell_coords(node_name: String) -> Vector2i:
	if node_name.begins_with("Cell_"):
		var parts := node_name.substr(5).split("_")
		if parts.size() >= 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			return Vector2i(int(parts[0]), int(parts[1]))
	elif node_name.begins_with("Far_Cell_"):
		var parts := node_name.substr(9).split("_")
		if parts.size() >= 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			return Vector2i(int(parts[0]), int(parts[1]))
	elif node_name.begins_with("Far_"):
		var parts := node_name.substr(4).split("_")
		if parts.size() >= 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			return Vector2i(int(parts[0]), int(parts[1]))
	return NO_COORD


## 注册阶段处理器。
## cell_rect: 若 size.x > 0 且 size.y > 0，仅当 (cx, cz) 落入该左闭右闭区间 [pos, pos+size] 时触发（O(1) 过滤）。
func register_handler(
	stage: int,
	handler_id: String,
	on_add: Callable,
	on_remove: Callable = Callable(),
	cell_rect: Rect2i = Rect2i(),
	include_far: bool = false,
	include_roofs: bool = false,
	replay_existing: bool = false
) -> void:
	var st := clampi(stage, STAGE_A_HIDE, STAGE_D_COLLISION)
	var list: Array = _stages[st]
	for i in range(list.size()):
		if str((list[i] as Dictionary).get("id", "")) == handler_id:
			list.remove_at(i)
			break
	var rec := {
		"id": handler_id,
		"on_add": on_add,
		"on_remove": on_remove,
		"has_rect": cell_rect.size.x > 0 and cell_rect.size.y > 0,
		"rect": cell_rect,
		"include_far": include_far,
		"include_roofs": include_roofs,
	}
	list.append(rec)
	if replay_existing:
		_replay_handler_on_resident(rec)


func unregister_handler(handler_id: String) -> void:
	for st in range(_stages.size()):
		var list: Array = _stages[st]
		for i in range(list.size() - 1, -1, -1):
			if str((list[i] as Dictionary).get("id", "")) == handler_id:
				list.remove_at(i)


func _make_cell_info(node: Node, in_distant: bool) -> Dictionary:
	var nm := String(node.name)
	var is_roofs := nm.begins_with("FarRealRoofsAndDecks")
	var is_cell := (not in_distant) and nm.begins_with("Cell_")
	var is_far := in_distant and (nm.begins_with("Far_") or is_roofs)
	if not is_cell and not is_far:
		if (not in_distant) and nm.begins_with("Far_Cell_"):
			is_far = true
		else:
			return {}
	var ck := NO_COORD if is_roofs else parse_cell_coords(nm)
	return {
		"id": node.get_instance_id(),
		"ref": weakref(node),
		"name": nm,
		"coord": ck,
		"is_far": is_far,
		"is_roofs": is_roofs,
		"added_frame": Engine.get_process_frames(),
	}


func _record_cell(node: Node, in_distant: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	var info := _make_cell_info(node, in_distant)
	if info.is_empty():
		return
	var cid: int = info["id"]
	_resident[cid] = info
	_pending[cid] = info


func _on_stream_child_entered(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.name == &"DistantWorld":
		_attach_distant(node)
		return
	_record_cell(node, false)


func _on_distant_child_entered(node: Node) -> void:
	_record_cell(node, true)


func _on_stream_child_exiting(node: Node) -> void:
	if node == null:
		return
	_handle_cell_exiting(node)


func _on_distant_child_exiting(node: Node) -> void:
	if node == null:
		return
	_handle_cell_exiting(node)


func _handle_cell_exiting(node: Node) -> void:
	var cid := node.get_instance_id()
	_pending.erase(cid)
	var info: Dictionary = _resident.get(cid, {})
	_resident.erase(cid)
	if info.is_empty():
		return
	for st in range(_stages.size()):
		for rec_v in _stages[st]:
			var rec := rec_v as Dictionary
			var cb: Callable = rec["on_remove"]
			if cb.is_valid() and _matches_handler(rec, info):
				cb.call(node, info)


func _matches_handler(rec: Dictionary, info: Dictionary) -> bool:
	var is_roofs := bool(info["is_roofs"])
	var is_far := bool(info["is_far"])
	if is_roofs:
		return bool(rec["include_roofs"])
	if is_far and not bool(rec["include_far"]):
		return false
	if bool(rec["has_rect"]):
		var ck: Vector2i = info["coord"]
		if ck == NO_COORD:
			return false
		var r: Rect2i = rec["rect"]
		if not r.has_point(ck):
			return false
	return true


func _dispatch_cell(info: Dictionary) -> void:
	var ref: WeakRef = info["ref"]
	var cell: Node = ref.get_ref() as Node if ref != null else null
	if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	# 严格按 Stage A -> Stage B -> Stage C -> Stage D 顺序执行
	for st in range(_stages.size()):
		for rec_v in _stages[st]:
			var rec := rec_v as Dictionary
			if not _matches_handler(rec, info):
				continue
			var cb: Callable = rec["on_add"]
			if cb.is_valid():
				cb.call(cell, info)
		if st == STAGE_C_RESTYLE:
			_apply_cell_tiered_culling(cell, info)
	_dispatched_cells += 1


func apply_tiered_culling_to_resident() -> void:
	for cid in _resident.keys():
		var info: Dictionary = _resident[cid]
		var ref: WeakRef = info["ref"]
		var cell: Node = ref.get_ref() as Node if ref != null else null
		if cell != null and is_instance_valid(cell) and cell.is_inside_tree():
			_apply_cell_tiered_culling(cell, info)
	if layer != null and layer.get("world") != null:
		var w := layer.world as Node
		for grp_name in ["RoadRebuild0", "RoadRebuild1", "RoadRebuild2"]:
			var rn := w.get_node_or_null(grp_name)
			if rn != null:
				for ch in rn.get_children():
					if ch is GeometryInstance3D:
						var g := ch as GeometryInstance3D
						g.visibility_range_end = 720.0
						g.visibility_range_end_margin = 50.0
		var riv := w.get_node_or_null("ShallowRivers")
		if riv != null:
			for ch in riv.get_children():
				if ch is GeometryInstance3D:
					var g := ch as GeometryInstance3D
					var nm := String(g.name)
					if nm.begins_with("ShallowRiverBed"):
						g.visibility_range_end = 620.0
						g.visibility_range_end_margin = 45.0
						g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif nm.begins_with("ShallowRiverWater"):
						g.visibility_range_end = 720.0
						g.visibility_range_end_margin = 50.0
						g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ts := w.get_node_or_null("TraversalSurfaces/ConnectedRouteArt")
		if ts != null:
			for ch in ts.get_children():
				if ch is GeometryInstance3D:
					var g := ch as GeometryInstance3D
					g.visibility_range_end = 720.0
					g.visibility_range_end_margin = 50.0


func on_cell_restyled(cell: Node, is_far: bool) -> void:
	if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	var nm := String(cell.name)
	_apply_cell_tiered_culling(cell, {
		"name": nm,
		"is_far": is_far,
		"is_roofs": nm.begins_with("FarRealRoofsAndDecks"),
	})


func _apply_cell_tiered_culling(cell: Node, info: Dictionary) -> void:
	if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	if bool(cell.get_meta("cull_baked_v25", false)):
		return
	var par := cell.get_parent()
	if par != null and bool(par.get_meta("cull_baked_v25", false)):
		return
	var is_far := bool(info.get("is_far", false))
	var is_roofs := bool(info.get("is_roofs", false))
	var stack: Array = [cell]
	while not stack.is_empty():
		var cur := stack.pop_back() as Node
		if cur == null or not is_instance_valid(cur):
			continue
		if cur is GeometryInstance3D:
			var g := cur as GeometryInstance3D
			var nm := String(g.name)
			if is_roofs:
				if g.visibility_range_end <= 0.0 or g.visibility_range_end > 540.0:
					g.visibility_range_end = 540.0
					g.visibility_range_end_margin = 40.0
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif is_far:
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if nm.begins_with("FarStrata_"):
					var target_far := 1350.0
					var target_margin := 80.0
					if g is MeshInstance3D and (g as MeshInstance3D).mesh != null and g.is_inside_tree():
						var mi_fs := g as MeshInstance3D
						var fs_aabb := mi_fs.mesh.get_aabb()
						var top_y := mi_fs.global_position.y + fs_aabb.position.y + fs_aabb.size.y
						if top_y <= 28.0:
							target_far = 700.0
							target_margin = 60.0
					if g.visibility_range_end <= 0.0 or g.visibility_range_end > target_far:
						g.visibility_range_end = target_far
						g.visibility_range_end_margin = target_margin
				else:
					var cap := 300.0 if (nm.contains("_B4") or nm.contains("fol_")) else 360.0
					if g.visibility_range_end <= 0.0 or g.visibility_range_end > cap:
						g.visibility_range_end = cap
						g.visibility_range_end_margin = 35.0
			else:
				if nm.begins_with("Terrain") or nm.begins_with("Road") or nm.begins_with("Water") or nm.begins_with("River") or nm.begins_with("Ocean") or nm.begins_with("Paving") or nm.begins_with("ShallowRiver") or nm.begins_with("Coastal"):
					if g.visibility_range_end <= 0.0:
						g.visibility_range_end = 900.0
						g.visibility_range_end_margin = 60.0
				else:
					var ab := g.get_aabb()
					if g is MultiMeshInstance3D:
						var mm := (g as MultiMeshInstance3D).multimesh
						if mm != null and mm.mesh != null:
							ab = mm.mesh.get_aabb()
					var md := maxf(ab.size.x, maxf(ab.size.y, ab.size.z))
					if g.visibility_range_end <= 0.0:
						if md > 0.01 and md < 1.8:
							g.visibility_range_end = 180.0
							g.visibility_range_end_margin = 15.0
							g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						elif md >= 1.8 and md < 6.5:
							g.visibility_range_end = 380.0
							g.visibility_range_end_margin = 25.0
							if md < 3.2:
								g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						elif md >= 6.5 and md < 36.0:
							g.visibility_range_end = 1500.0
							g.visibility_range_end_margin = 60.0
						elif md >= 36.0:
							g.visibility_range_end = 1500.0
							g.visibility_range_end_margin = 70.0
						else:
							g.visibility_range_end = 420.0
							g.visibility_range_end_margin = 30.0
					elif md > 0.01 and md < 2.4:
						g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch in cur.get_children():
			stack.append(ch)


static func apply_tiered_culling_to_subtree(root: Node, small_range: float = 200.0, med_range: float = 460.0, large_range: float = 1900.0) -> void:
	if root == null or not is_instance_valid(root):
		return
	var stack: Array = [root]
	while not stack.is_empty():
		var cur := stack.pop_back() as Node
		if cur == null or not is_instance_valid(cur):
			continue
		if cur is GeometryInstance3D:
			var g := cur as GeometryInstance3D
			if g.visibility_range_end <= 0.0:
				var ab := g.get_aabb()
				var sc := g.global_transform.basis.get_scale() if g.is_inside_tree() else Vector3.ONE
				var md := maxf(ab.size.x * absf(sc.x), maxf(ab.size.y * absf(sc.y), ab.size.z * absf(sc.z)))
				if md < 2.2:
					g.visibility_range_end = small_range
					g.visibility_range_end_margin = 15.0
					g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif md < 10.0:
					g.visibility_range_end = med_range
					g.visibility_range_end_margin = 25.0
					if md < 3.5:
						g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				else:
					g.visibility_range_end = large_range
					g.visibility_range_end_margin = 80.0
		for ch in cur.get_children():
			stack.append(ch)


func _replay_handler_on_resident(rec: Dictionary) -> void:
	var cb: Callable = rec["on_add"]
	if not cb.is_valid():
		return
	var stale: Array[int] = []
	for cid in _resident.keys():
		var info: Dictionary = _resident[cid]
		var ref: WeakRef = info["ref"]
		var cell: Node = ref.get_ref() as Node if ref != null else null
		if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
			stale.append(int(cid))
			continue
		if _matches_handler(rec, info):
			cb.call(cell, info)
	for sid in stale:
		_resident.erase(sid)
		_pending.erase(sid)


func flush_all() -> void:
	if stream == null and layer != null:
		stream = layer.get("stream")
		_attach_stream_signals()
	var keys := _pending.keys()
	for cid in keys:
		var info: Dictionary = _pending.get(cid, {})
		_pending.erase(cid)
		if not info.is_empty():
			_dispatch_cell(info)


func _pick_nearest_pending_id() -> int:
	if _pending.is_empty():
		return 0
	var focus := Vector3.ZERO
	var has_focus := false
	if layer != null:
		var p: Variant = layer.get("player")
		if p is Node3D and is_instance_valid(p):
			focus = (p as Node3D).global_position
			has_focus = true
	var cur_frame := Engine.get_process_frames()
	var best_id := 0
	var best_score := INF
	for cid in _pending.keys():
		var info: Dictionary = _pending[cid]
		# Give streamed cell 1 frame to finish populating children if needed
		if cur_frame <= int(info.get("added_frame", 0)):
			continue
		var ck: Vector2i = info["coord"]
		var score := 0.0
		if bool(info["is_far"]):
			score += 1000000.0
		if has_focus and ck != NO_COORD:
			var cx := (float(ck.x) + 0.5) * CELL_SIZE
			var cz := (float(ck.y) + 0.5) * CELL_SIZE
			score += (cx - focus.x) * (cx - focus.x) + (cz - focus.z) * (cz - focus.z)
		if score < best_score:
			best_score = score
			best_id = int(cid)
	return best_id


func _process(_delta: float) -> void:
	if stream == null and layer != null and layer.get("stream") != null:
		stream = layer.get("stream")
		_attach_stream_signals()
	if _pending.is_empty():
		return
	var processed := 0
	var spent := 0
	var max_cells := 6 if FrameBudget.is_burst_active() else 3
	while not _pending.is_empty():
		if processed >= max_cells or (processed >= 1 and (spent >= 900 or not FrameBudget.has_budget(350, 1500, "stream_dispatcher"))):
			break
		var cid := _pick_nearest_pending_id()
		if cid == 0:
			break
		var info: Dictionary = _pending[cid]
		_pending.erase(cid)
		var span := FrameBudget.begin_span()
		_dispatch_cell(info)
		spent += FrameBudget.end_span(span, "stream_dispatcher")
		processed += 1
		if not bool(info["is_far"]) and not FrameBudget.is_burst_active():
			break


func get_stats() -> Dictionary:
	return {
		"resident": _resident.size(),
		"pending": _pending.size(),
		"dispatched": _dispatched_cells,
		"stage_counts": [_stages[0].size(), _stages[1].size(), _stages[2].size(), _stages[3].size()],
	}
