extends Node
## 原版世界未重构区流式建筑地标与树干增量碰撞补齐器（零修改 .gdc 字节码）：
## - 监听 tree.node_added 并扫描已加载 Cell_* 流式区块
## - 借助 FrameBudget 限流（<= 450us/帧），绝不影响启动与游戏帧率
## - 跳过海恩院内部（已有全套专属碰撞）与重建道路主廊道（rebuilt_road_corridors），绝不误挡路面
## - 忽略低矮花草（height < 1.65m）与纯叶冠网面，为原版无碰撞树干/柱子补 CylinderShape3D，为独立大型地标网面（风车/钟塔/牌楼/舞台/巨树等）补 Mesh-accurate Trimesh Layer-2 碰撞

const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")

const LAYER_PROP := 2
const CELL_SIZE := 96.0
const SKIP_MESH_TOKENS := [
	"terrain", "water", "sea", "ocean", "road", "path", "ground", "grass",
	"leaf", "leaves", "foliage", "canopy", "cloud", "sky", "flower", "petal",
]

var layer: Node
var world: Node
var stream: Node
var _prop_root: Node3D
var _road_grid: Dictionary = {}   # Vector2i -> Array[Dictionary]
var _pending_cells: Dictionary = {} # int -> Node
var _cell_holders: Dictionary = {}  # int -> Node3D
var _trimesh_cache: Dictionary = {} # int -> ConcavePolygonShape3D
var _cells_processed := 0
var _mmi_cols_added := 0
var _mesh_cols_added := 0


func setup(p_layer: Node) -> void:
	layer = p_layer
	if layer != null:
		world = layer.get("world")
		stream = layer.get("stream")
	_build_road_grid()

	_prop_root = Node3D.new()
	_prop_root.name = "WorldPropColliderRoots"
	add_child(_prop_root)

	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		disp.call("register_handler", 3, "world_prop_collisions", Callable(self, "_on_dispatch_cell_added"), Callable(self, "_on_dispatch_cell_removed"), Rect2i(), false, false, true)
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
	print("WORLD_PROP_COLLISIONS_READY cells=%d mmi_cols=%d mesh_cols=%d" % [
		_cells_processed, _mmi_cols_added, _mesh_cols_added
	])


func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null:
		if tree.node_added.is_connected(_on_node_added):
			tree.node_added.disconnect(_on_node_added)
		if tree.node_removed.is_connected(_on_node_removed):
			tree.node_removed.disconnect(_on_node_removed)


func flush_now() -> Dictionary:
	var keys := _pending_cells.keys()
	for cid in keys:
		var cell := _pending_cells.get(cid) as Node
		_pending_cells.erase(cid)
		if is_instance_valid(cell) and cell.is_inside_tree():
			_process_cell(cell)
	return get_stats()


func get_stats() -> Dictionary:
	return {
		"cells_processed": _cells_processed,
		"mmi_cols_added": _mmi_cols_added,
		"mesh_cols_added": _mesh_cols_added,
		"active_holders": _cell_holders.size(),
		"pending_cells": _pending_cells.size(),
	}


func _on_dispatch_cell_added(cell: Node, _info: Dictionary) -> void:
	_maybe_enqueue_cell(cell)


func _on_dispatch_cell_removed(cell: Node, _info: Dictionary) -> void:
	_on_node_removed(cell)


func _on_node_added(node: Node) -> void:
	_maybe_enqueue_cell(node)


func _on_node_removed(node: Node) -> void:
	var cid := node.get_instance_id()
	_pending_cells.erase(cid)
	if _cell_holders.has(cid):
		var holder := _cell_holders[cid] as Node
		_cell_holders.erase(cid)
		if is_instance_valid(holder):
			holder.queue_free()


func _maybe_enqueue_cell(node: Node) -> void:
	if stream == null or node == null:
		return
	if node.get_parent() != stream:
		return
	if not String(node.name).begins_with("Cell_"):
		return
	var cid := node.get_instance_id()
	if _cell_holders.has(cid) or _pending_cells.has(cid):
		return
	_pending_cells[cid] = node


func _process(_delta: float) -> void:
	if _pending_cells.is_empty():
		return
	if not FrameBudget.is_burst_active() and not FrameBudget.has_budget(300, 1200, "world_prop_collisions"):
		return
	var count := 0
	var spent := 0
	var max_cells := 2 if FrameBudget.is_burst_active() else 1
	var keys := _pending_cells.keys()
	for cid in keys:
		if count >= max_cells or (count >= 1 and (spent >= 450 or not FrameBudget.has_budget(300, 1200, "world_prop_collisions"))):
			break
		var cell := _pending_cells.get(cid) as Node
		_pending_cells.erase(cid)
		if is_instance_valid(cell) and cell.is_inside_tree():
			var span := FrameBudget.begin_span()
			_process_cell(cell)
			spent += FrameBudget.end_span(span, "world_prop_collisions")
			count += 1


func _process_cell(cell: Node) -> void:
	var cid := cell.get_instance_id()
	if _cell_holders.has(cid):
		return
	var ck := _parse_cell_name(String(cell.name))
	# 跳过海恩院东半区（已由 haien_park 完整生成专属高精碰撞）
	var approx_cx := (float(ck.x) + 0.5) * CELL_SIZE
	var approx_cz := (float(ck.y) + 0.5) * CELL_SIZE
	if approx_cx > 448.0 and approx_cz > -48.0 and approx_cz < 680.0:
		_cells_processed += 1
		return

	var holder := Node3D.new()
	holder.name = "PropCols_" + String(cell.name)
	_prop_root.add_child(holder)
	_cell_holders[cid] = holder

	var sb := StaticBody3D.new()
	sb.name = "WorldPropsBody"
	sb.collision_layer = LAYER_PROP
	sb.collision_mask = 0
	holder.add_child(sb)

	var space := holder.get_world_3d().direct_space_state if holder.get_world_3d() != null else null
	var probe_q := PhysicsShapeQueryParameters3D.new()
	var probe_sph := SphereShape3D.new()
	probe_sph.radius = 0.28
	probe_q.shape = probe_sph
	probe_q.collision_mask = 3
	probe_q.collide_with_areas = false

	# 1. 扫描原版 MultiMeshInstance3D 细长立柱/树干（严格避让路心、矮花草、浮空叶冠与已有碰撞）
	for node in cell.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		if mmi == null or not mmi.visible or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var mm := mmi.multimesh
		var laabb := mm.mesh.get_aabb()
		var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		cnt = mini(cnt, mm.instance_count)
		if cnt <= 0 or cnt > 600:
			continue
		for i in range(cnt):
			var lxf := mm.get_instance_transform(i)
			if lxf.basis.get_scale().length_squared() < 0.002:
				continue
			var xf := mmi.global_transform * lxf
			var wbox := xf * laabb
			var cx := wbox.get_center().x
			var cz := wbox.get_center().z
			if cx > 406.0 and cz > -25.0 and cz < 660.0:
				continue
			if wbox.size.y < 1.65 or wbox.size.y > 10.5:
				continue
			var w_xz := maxf(wbox.size.x, wbox.size.z)
			if w_xz < 0.14 or w_xz > 1.25:
				continue
			if xf.basis.y.normalized().dot(Vector3.UP) < 0.86:
				continue
			var ground_y := _terrain_h(cx, cz)
			if absf(wbox.position.y - ground_y) > 2.4:
				continue
			var col := _mmi_color(mmi, i)
			if col.g > col.r * 1.10 and col.g > col.b * 1.12:
				continue
			if _is_near_road(Vector2(cx, cz), 0.25):
				continue
			var mid := wbox.get_center()
			if space != null:
				probe_q.transform = Transform3D(Basis.IDENTITY, Vector3(mid.x, wbox.position.y + minf(wbox.size.y * 0.45, 1.1), mid.z))
				if not space.intersect_shape(probe_q, 1).is_empty():
					continue
			var sh := CylinderShape3D.new()
			sh.radius = clampf(w_xz * 0.44, 0.20, 0.54)
			sh.height = wbox.size.y
			var cs := CollisionShape3D.new()
			cs.shape = sh
			cs.position = mid
			sb.add_child(cs)
			_mmi_cols_added += 1

	# 2. 扫描原版独立无碰撞大型地标 MeshInstance3D（风车、信号塔、牌楼、舞台等，采用镂空保形 Trimesh）
	for node in cell.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null:
			continue
		var ln := String(mi.name).to_lower()
		if _skip_mesh_name(ln):
			continue
		if _has_existing_body(mi):
			continue
		var wbox := mi.global_transform * mi.mesh.get_aabb()
		var cx := wbox.get_center().x
		var cz := wbox.get_center().z
		if cx > 406.0 and cz > -25.0 and cz < 660.0:
			continue
		if wbox.size.y < 1.65 or wbox.size.y > 38.0:
			continue
		var w_xz := maxf(wbox.size.x, wbox.size.z)
		if w_xz < 0.42 or w_xz > 18.0:
			continue
		if _is_near_road(Vector2(cx, cz), -0.35):
			continue
		if space != null:
			probe_q.transform = Transform3D(Basis.IDENTITY, Vector3(cx, wbox.position.y + minf(wbox.size.y * 0.4, 1.2), cz))
			if not space.intersect_shape(probe_q, 1).is_empty():
				continue
		if wbox.size.x <= 2.4 and wbox.size.z <= 2.4:
			var bsh := BoxShape3D.new()
			bsh.size = Vector3(maxf(0.35, wbox.size.x * 0.9), maxf(0.5, wbox.size.y * 0.96), maxf(0.35, wbox.size.z * 0.9))
			var bcs := CollisionShape3D.new()
			bcs.shape = bsh
			bcs.position = wbox.get_center()
			sb.add_child(bcs)
			_mesh_cols_added += 1
			continue
		var mid_id := mi.mesh.get_instance_id()
		var tri: ConcavePolygonShape3D = null
		if _trimesh_cache.has(mid_id):
			tri = _trimesh_cache[mid_id] as ConcavePolygonShape3D
		else:
			tri = mi.mesh.create_trimesh_shape()
			if tri != null:
				_trimesh_cache[mid_id] = tri
		if tri == null:
			continue
		var cs := CollisionShape3D.new()
		cs.shape = tri
		cs.transform = mi.global_transform
		sb.add_child(cs)
		_mesh_cols_added += 1

	_cells_processed += 1


func _skip_mesh_name(ln: String) -> bool:
	for tok in SKIP_MESH_TOKENS:
		if ln.contains(tok):
			return true
	return false


func _has_existing_body(mi: Node) -> bool:
	var p := mi.get_parent()
	if p is CollisionObject3D:
		return true
	for ch in mi.get_children():
		if ch is CollisionObject3D:
			return true
	if p != null:
		for sib in p.get_children():
			if sib is CollisionObject3D:
				return true
	return false


func _mmi_color(node: MultiMeshInstance3D, idx: int) -> Color:
	if node.multimesh.use_colors:
		return node.multimesh.get_instance_color(idx)
	var mat := node.material_override if node.material_override != null else node.multimesh.mesh.surface_get_material(0)
	return mat.albedo_color if mat is StandardMaterial3D else Color.WHITE


func _terrain_h(x: float, z: float) -> float:
	if world != null and world.has_method("height_at"):
		return float(world.call("height_at", x, z))
	return 4.0


func _build_road_grid() -> void:
	_road_grid.clear()
	if world == null or not world.has_meta("rebuilt_road_corridors"):
		return
	var cors: Variant = world.get_meta("rebuilt_road_corridors")
	if not (cors is Array):
		return
	for raw in (cors as Array):
		if not (raw is Dictionary):
			continue
		var cd := raw as Dictionary
		var pts_v: Variant = cd.get("points", [])
		if not (pts_v is Array):
			continue
		var pts := pts_v as Array
		var hw := maxf(2.4, float(cd.get("width", 6.0)) * 0.5)
		for i in range(pts.size() - 1):
			var a3 := pts[i] as Vector3
			var b3 := pts[i + 1] as Vector3
			var a := Vector2(a3.x, a3.z)
			var b := Vector2(b3.x, b3.z)
			var min_c := Vector2i(int(floor(minf(a.x, b.x) / 32.0)) - 1, int(floor(minf(a.y, b.y) / 32.0)) - 1)
			var max_c := Vector2i(int(floor(maxf(a.x, b.x) / 32.0)) + 1, int(floor(maxf(a.y, b.y) / 32.0)) + 1)
			var seg := {"a": a, "b": b, "r": hw}
			for gx in range(min_c.x, max_c.x + 1):
				for gz in range(min_c.y, max_c.y + 1):
					var k := Vector2i(gx, gz)
					if not _road_grid.has(k):
						_road_grid[k] = []
					(_road_grid[k] as Array).append(seg)


func _is_near_road(xz: Vector2, pad: float) -> bool:
	var k := Vector2i(int(floor(xz.x / 32.0)), int(floor(xz.y / 32.0)))
	if not _road_grid.has(k):
		return false
	for seg in (_road_grid[k] as Array):
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var r: float = float(seg["r"]) + pad
		if r <= 0.2:
			continue
		var ab := b - a
		var l2 := ab.length_squared()
		var t := clampf((xz - a).dot(ab) / l2, 0.0, 1.0) if l2 > 0.01 else 0.0
		if (xz - (a + ab * t)).length_squared() <= r * r:
			return true
	return false


func _parse_cell_name(cname: String) -> Vector2i:
	var parts := cname.split("_")
	if parts.size() >= 3:
		return Vector2i(int(parts[1]), int(parts[2]))
	return Vector2i.ZERO
