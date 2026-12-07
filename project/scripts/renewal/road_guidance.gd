extends Node3D
## 真实路网 + 跨河/跨海桥梁 A* 寻路与 3D 流动金色箭头引导系统（R4）。
## - 读取实修道路、拱桥、跨海长桥和珊瑚岛栈道的实际走向
## - 对道路中心线进行合理间距抽稀后建图，并用二叉最小堆运行 A*，启动 <250ms、寻路 <5ms
## - 地面路径严格贴合真实道路中心线与桥面，跨海/跨河经真实桥梁绕行，不跨水直连
## - 使用 MultiMeshInstance3D 绘制沿路顺流飘动的鎏金引导箭头；途经桥/登空入口用薄荷青光柱，终点用鎏金星辉信标 + 实时测距 Label3D

const ARROW_SPACING := 5.4
const ARROW_MAX_COUNT := 260
const RECOMPUTE_MOVE_DIST := 12.0
const DOWNSAMPLE_STEP := 6.5
const CORRIDOR_STITCH_DIST := 26.0
const BRIDGE_STITCH_DIST := 95.0
const GUIDANCE_CACHE_PATH := "res://data/renewal/road_guidance_cache_v1.res"

var layer: Node = null
var world: Node = null
var player: CharacterBody3D = null
var npc_story: Node = null

var _graph_built: bool = false
var _nodes: Array[Dictionary] = []        # {pos: Vector3, neighbors: Array[Dictionary], is_bridge: bool, bridge_id: String, bridge_label: String, corridor_idx: int}
var _spatial_grid: Dictionary = {}        # Vector2i -> Array[int]
var _river_bridges: Array[Dictionary] = []
var _sea_bridges: Array[Dictionary] = []
var _base_road_node_count: int = 0
var _coral_added: bool = false
var _haien_added: bool = false
var _bazaar_added: bool = false
var _bake_guidance: bool = OS.get_cmdline_user_args().has("--bake-road-guidance")

var _route_points: Array[Vector3] = []
var _route_cum_len: Array[float] = []
var _route_total_len: float = 0.0
var _active_markers: Array[Dictionary] = []
var _last_start_pos: Vector3 = Vector3.INF
var _guidance_visible: bool = true
var _flow_phase: float = 0.0
var _target_label_3d: Label3D = null
var _target_world_pos: Vector3 = Vector3.ZERO
var _has_target: bool = false
var _custom_target_active: bool = false
var _custom_target_pos: Vector3 = Vector3.ZERO
var _custom_target_label: String = ""
var _custom_arrive_radius: float = 8.5

var _arrow_mmi: MultiMeshInstance3D = null
var _arrow_mm: MultiMesh = null
var _markers_root: Node3D = null


func setup(owner_layer: Node) -> void:
	layer = owner_layer
	if layer != null:
		var w_v: Variant = layer.get("world")
		if w_v is Node:
			world = w_v as Node
		var p_v: Variant = layer.get("player")
		if p_v is CharacterBody3D:
			player = p_v as CharacterBody3D
		var ns_v: Variant = layer.get("npc_story")
		if ns_v is Node:
			npc_story = ns_v as Node
	_build_visual_nodes()
	_build_road_graph()
	if is_instance_valid(npc_story):
		if npc_story.has_signal("quest_state_changed"):
			var cb := Callable(self, "refresh_route")
			if not npc_story.is_connected("quest_state_changed", cb):
				npc_story.connect("quest_state_changed", cb)
		if npc_story.has_method("is_guidance_enabled"):
			_guidance_visible = bool(npc_story.call("is_guidance_enabled"))
	call_deferred("refresh_route")


func get_active_route_points() -> Array[Vector3]:
	return _route_points


func get_active_markers() -> Array[Dictionary]:
	return _active_markers


func set_custom_destination(pos: Vector3, label: String, arrive_radius: float = 8.5) -> void:
	_custom_target_active = true
	_custom_target_pos = pos
	_custom_target_label = label
	_custom_arrive_radius = maxf(3.0, arrive_radius)
	_guidance_visible = true
	refresh_route()


func clear_custom_destination() -> void:
	_custom_target_active = false
	_custom_target_pos = Vector3.ZERO
	_custom_target_label = ""
	refresh_route()


func has_custom_destination() -> bool:
	return _custom_target_active


func set_guidance_visible(v: bool) -> void:
	_guidance_visible = v
	_update_flowing_arrows()
	_apply_visibility()


func _apply_visibility() -> void:
	var show_now: bool = _guidance_visible and not _route_points.is_empty()
	if is_instance_valid(_arrow_mmi):
		_arrow_mmi.visible = show_now and _arrow_mm != null and _arrow_mm.visible_instance_count > 0
	if is_instance_valid(_markers_root):
		_markers_root.visible = _guidance_visible and not _active_markers.is_empty()


func _build_visual_nodes() -> void:
	var arrow_mesh := _make_chevron_mesh()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.36, 0.94)
	mat.emission_enabled = true
	mat.emission = Color(0.98, 0.78, 0.28)
	mat.emission_energy_multiplier = 1.85
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_arrow_mm = MultiMesh.new()
	_arrow_mm.transform_format = MultiMesh.TRANSFORM_3D
	_arrow_mm.mesh = arrow_mesh
	_arrow_mm.instance_count = ARROW_MAX_COUNT
	_arrow_mm.visible_instance_count = 0

	_arrow_mmi = MultiMeshInstance3D.new()
	_arrow_mmi.name = "GuidanceFlowArrows"
	_arrow_mmi.multimesh = _arrow_mm
	_arrow_mmi.material_override = mat
	_arrow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow_mmi.visibility_range_end = 520.0
	_arrow_mmi.set_meta("_batch2_sky_done", true)
	_arrow_mmi.set_meta("b3_mi_done", true)
	_arrow_mmi.set_meta("b4_done", true)
	_arrow_mmi.visible = false
	add_child(_arrow_mmi)

	_markers_root = Node3D.new()
	_markers_root.name = "GuidanceMarkers"
	add_child(_markers_root)


func _make_chevron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0.0, 0.04, -0.78)
	var notch := Vector3(0.0, 0.04, -0.18)
	var left_out := Vector3(-0.66, 0.02, 0.42)
	var left_in := Vector3(-0.34, 0.02, 0.48)
	var right_out := Vector3(0.66, 0.02, 0.42)
	var right_in := Vector3(0.34, 0.02, 0.48)
	st.add_vertex(tip); st.add_vertex(left_out); st.add_vertex(notch)
	st.add_vertex(notch); st.add_vertex(left_out); st.add_vertex(left_in)
	st.add_vertex(tip); st.add_vertex(notch); st.add_vertex(right_out)
	st.add_vertex(notch); st.add_vertex(right_in); st.add_vertex(right_out)
	st.generate_normals()
	return st.commit()


func _height_at(x: float, z: float) -> float:
	if is_instance_valid(world) and world.has_method("height_at"):
		return float(world.call("height_at", x, z))
	return 0.0


func _is_over_water_or_river(x: float, z: float) -> bool:
	var h: float = _height_at(x, z)
	if h < 0.05:
		return true
	if layer != null:
		var riv_v: Variant = layer.get("rivers")
		if riv_v is Node and is_instance_valid(riv_v) and riv_v.has_method("contains"):
			if bool(riv_v.call("contains", Vector3(x, h, z))):
				return true
	return false


func _grid_cell(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / 24.0)), int(floor(p.z / 24.0)))


func _add_node(pos: Vector3, is_bridge: bool, bridge_id: String, bridge_label: String, corridor_idx: int) -> int:
	var idx: int = _nodes.size()
	_nodes.append({
		"pos": pos,
		"neighbors": [],
		"is_bridge": is_bridge,
		"bridge_id": bridge_id,
		"bridge_label": bridge_label,
		"corridor_idx": corridor_idx,
	})
	var cell: Vector2i = _grid_cell(pos)
	if not _spatial_grid.has(cell):
		_spatial_grid[cell] = []
	(_spatial_grid[cell] as Array).append(idx)
	return idx


func _add_edge(a: int, b: int, weight_mul: float, bridge_id: String = "", bridge_label: String = "") -> void:
	if a == b or a < 0 or b < 0 or a >= _nodes.size() or b >= _nodes.size():
		return
	var pa: Vector3 = _nodes[a]["pos"] as Vector3
	var pb: Vector3 = _nodes[b]["pos"] as Vector3
	var d: float = Vector2(pa.x - pb.x, pa.z - pb.z).length()
	if d < 0.05:
		return
	var cost: float = d * weight_mul
	(_nodes[a]["neighbors"] as Array).append({"to": b, "cost": cost, "bridge_id": bridge_id, "bridge_label": bridge_label})
	(_nodes[b]["neighbors"] as Array).append({"to": a, "cost": cost, "bridge_id": bridge_id, "bridge_label": bridge_label})


func _find_nearby_nodes(pos: Vector3, max_dist: float, only_non_bridge: bool = false, skip_corridor: int = -999) -> Array[int]:
	var cell: Vector2i = _grid_cell(pos)
	var span: int = int(ceil(max_dist / 24.0)) + 1
	var max_d2: float = max_dist * max_dist
	var hits: Array[Dictionary] = []
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var c: Vector2i = Vector2i(cell.x + dx, cell.y + dz)
			if not _spatial_grid.has(c):
				continue
			for raw_idx in (_spatial_grid[c] as Array):
				var ni: int = int(raw_idx)
				if only_non_bridge and bool(_nodes[ni]["is_bridge"]):
					continue
				if skip_corridor != -999 and int(_nodes[ni]["corridor_idx"]) == skip_corridor:
					continue
				var np: Vector3 = _nodes[ni]["pos"] as Vector3
				var ddx: float = np.x - pos.x
				var ddz: float = np.z - pos.z
				var d2: float = ddx * ddx + ddz * ddz
				if d2 <= max_d2:
					hits.append({"idx": ni, "d2": d2})
	hits.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["d2"]) < float(y["d2"])
	)
	var out: Array[int] = []
	for h in hits:
		out.append(int(h["idx"]))
	return out


func _find_nearest_node(pos: Vector3, only_non_bridge: bool = false) -> int:
	var near: Array[int] = _find_nearby_nodes(pos, 140.0, only_non_bridge)
	if not near.is_empty():
		return near[0]
	var best_idx: int = -1
	var best_d2: float = INF
	for i in range(_nodes.size()):
		if only_non_bridge and bool(_nodes[i]["is_bridge"]):
			continue
		var np: Vector3 = _nodes[i]["pos"] as Vector3
		var d2: float = Vector2(np.x - pos.x, np.z - pos.z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	return best_idx


func _guidance_cache_key() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([Engine.get_version_info()["hex"]]))
	for path in [
		"res://scripts/renewal/road_guidance.gd",
		"res://scripts/renewal/road_rebuild.gd",
		"res://scripts/renewal/shallow_rivers.gd",
		"res://scripts/renewal/surface_routes.gd",
	]:
		var fh := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"
		digest.update(fh.to_utf8_buffer())
	return digest.finish().hex_encode().substr(0, 24)


func _read_guidance_cache(key: String) -> bool:
	if key.is_empty() or _bake_guidance or not ResourceLoader.exists(GUIDANCE_CACHE_PATH):
		return false
	var res: Resource = null
	if ResourceLoader.load_threaded_get_status(GUIDANCE_CACHE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
		res = ResourceLoader.load_threaded_get(GUIDANCE_CACHE_PATH)
	else:
		res = ResourceLoader.load(GUIDANCE_CACHE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	if res == null or str(res.get_meta("guidance_key", "")) != key:
		return false
	var raw_nodes: Variant = res.get_meta("nodes", [])
	var raw_grid: Variant = res.get_meta("spatial_grid", {})
	var raw_rb: Variant = res.get_meta("river_bridges", [])
	var raw_sb: Variant = res.get_meta("sea_bridges", [])
	if not (raw_nodes is Array) or (raw_nodes as Array).is_empty():
		return false
	_nodes.clear()
	for rn in (raw_nodes as Array):
		if rn is Dictionary:
			var d := (rn as Dictionary).duplicate(false)
			var nb_copy: Array = []
			for edge in (d.get("neighbors", []) as Array):
				nb_copy.append(edge)
			d["neighbors"] = nb_copy
			_nodes.append(d)
	_spatial_grid.clear()
	if raw_grid is Dictionary:
		for k in (raw_grid as Dictionary).keys():
			_spatial_grid[k] = ((raw_grid as Dictionary)[k] as Array).duplicate()
	_river_bridges.clear()
	if raw_rb is Array:
		_river_bridges.assign(raw_rb)
	_sea_bridges.clear()
	if raw_sb is Array:
		_sea_bridges.assign(raw_sb)
	_base_road_node_count = int(res.get_meta("base_road_node_count", _nodes.size()))
	_coral_added = bool(res.get_meta("coral_added", false))
	_haien_added = bool(res.get_meta("haien_added", false))
	_bazaar_added = bool(res.get_meta("bazaar_added", false))
	print("ROAD_GUIDANCE_CACHE loaded nodes=%d" % _nodes.size())
	return true


func _write_guidance_cache(key: String) -> void:
	var res := Resource.new()
	res.set_meta("guidance_key", key)
	res.set_meta("nodes", _nodes)
	res.set_meta("spatial_grid", _spatial_grid)
	res.set_meta("river_bridges", _river_bridges)
	res.set_meta("sea_bridges", _sea_bridges)
	res.set_meta("base_road_node_count", _base_road_node_count)
	res.set_meta("coral_added", _coral_added)
	res.set_meta("haien_added", _haien_added)
	res.set_meta("bazaar_added", _bazaar_added)
	var st := ResourceSaver.save(res, GUIDANCE_CACHE_PATH, ResourceSaver.FLAG_COMPRESS)
	print("ROAD_GUIDANCE_CACHE saved status=%s nodes=%d" % [error_string(st), _nodes.size()])


func bake_full_cache() -> void:
	refresh_sector_routes(false)
	var ckey := _guidance_cache_key()
	if not ckey.is_empty() and _nodes.size() > 0:
		_write_guidance_cache(ckey)
	_graph_built = _nodes.size() > 0


func _build_road_graph() -> void:
	_nodes.clear()
	_spatial_grid.clear()
	_river_bridges.clear()
	_sea_bridges.clear()
	_base_road_node_count = 0
	_coral_added = false
	_haien_added = false
	_bazaar_added = false
	if not is_instance_valid(world):
		return

	var ckey := _guidance_cache_key()
	if _read_guidance_cache(ckey):
		refresh_sector_routes(false)
		_graph_built = _nodes.size() > 0
		return

	# 1. All rebuilt_road_corridors (493 corridors), downsampled safely to ~6.5m real corridor vertices
	var corridors_v: Variant = world.get_meta("rebuilt_road_corridors") if world.has_meta("rebuilt_road_corridors") else []
	var c_idx: int = 0
	if corridors_v is Array:
		for c_raw in (corridors_v as Array):
			if not (c_raw is Dictionary):
				continue
			var cd: Dictionary = c_raw as Dictionary
			var pts_v: Variant = cd.get("points", [])
			if not (pts_v is Array) or (pts_v as Array).size() < 2:
				continue
			var cid: String = str(cd.get("id", "corridor_%d" % c_idx))
			if cid == "creative110_coral_landlink":
				continue  # 珊瑚岛以现行木栈道接驳为准。
			var c_bridge: bool = bool(cd.get("bridge", false))
			var b_label: String = cid if c_bridge else ""
			var pts_arr: Array = pts_v as Array
			var prev_idx: int = -1
			var last_kept := Vector3.INF
			var npts: int = pts_arr.size()
			for pi in range(npts):
				if not (pts_arr[pi] is Vector3):
					continue
				var pt: Vector3 = pts_arr[pi] as Vector3
				if pi > 0 and pi < npts - 1 and last_kept != Vector3.INF:
					if Vector2(pt.x - last_kept.x, pt.z - last_kept.z).length() < DOWNSAMPLE_STEP:
						continue
				last_kept = pt
				var cur_idx: int = _add_node(pt, c_bridge, b_label, b_label, c_idx)
				if prev_idx >= 0:
					_add_edge(prev_idx, cur_idx, 0.90 if c_bridge else 1.0, b_label, b_label)
				prev_idx = cur_idx
			c_idx += 1

	var road_node_count: int = _nodes.size()

	# 2. Stitch adjacent corridors across land junctions (never jump across rivers/water beds)
	for i in range(road_node_count):
		var pi: Vector3 = _nodes[i]["pos"] as Vector3
		var my_c: int = int(_nodes[i]["corridor_idx"])
		var near_list: Array[int] = _find_nearby_nodes(pi, CORRIDOR_STITCH_DIST, false, my_c)
		var linked: int = 0
		var seen_corridors: Dictionary = {}
		for j in near_list:
			if j <= i:
				continue
			var jc: int = int(_nodes[j]["corridor_idx"])
			if seen_corridors.has(jc):
				continue
			var pj: Vector3 = _nodes[j]["pos"] as Vector3
			var mid_x: float = (pi.x + pj.x) * 0.5
			var mid_z: float = (pi.z + pj.z) * 0.5
			# Do not stitch directly across water/river unless one end itself is already a bridge deck
			var either_bridge: bool = bool(_nodes[i]["is_bridge"]) or bool(_nodes[j]["is_bridge"])
			if not either_bridge and _is_over_water_or_river(mid_x, mid_z) and maxf(pi.y, pj.y) < 2.2:
				continue
			_add_edge(i, j, 1.45)
			seen_corridors[jc] = true
			linked += 1
			if linked >= 3:
				break

	# 3. Connect river bridges (19 arch bridges across shallow rivers) & mountain promenades
	var bridge_sources: Array = []
	var rbl_v: Variant = world.get_meta("river_bridge_links") if world.has_meta("river_bridge_links") else []
	if rbl_v is Array:
		bridge_sources.append_array(rbl_v as Array)
	var mpl_v: Variant = world.get_meta("mountain_path_links") if world.has_meta("mountain_path_links") else []
	if mpl_v is Array:
		bridge_sources.append_array(mpl_v as Array)
	if not bridge_sources.is_empty():
		for rb_raw in bridge_sources:
			if not (rb_raw is Dictionary):
				continue
			var rbd: Dictionary = rb_raw as Dictionary
			var pts_v: Variant = rbd.get("points", [])
			if not (pts_v is Array) or (pts_v as Array).size() < 2:
				continue
			var bid: String = str(rbd.get("id", "river_bridge"))
			var pts: Array[Vector3] = []
			for vp in (pts_v as Array):
				if vp is Vector3:
					pts.append(vp as Vector3)
			if pts.size() < 2:
				continue
			var mid_pt: Vector3 = pts[pts.size() / 2]
			_river_bridges.append({"id": bid, "label": bid, "mid": mid_pt, "pts": pts})
			var b_indices: Array[int] = []
			for k in range(pts.size()):
				var ni: int = _add_node(pts[k], true, bid, bid, -1)
				b_indices.append(ni)
				if k > 0:
					_add_edge(b_indices[k - 1], ni, 0.70, bid, bid)
			for ep_idx in [b_indices[0], b_indices[b_indices.size() - 1]]:
				var epos: Vector3 = _nodes[ep_idx]["pos"] as Vector3
				var road_near: Array[int] = _find_nearby_nodes(epos, BRIDGE_STITCH_DIST, true)
				for rn in road_near.slice(0, 4):
					_add_edge(ep_idx, rn, 1.05, bid, bid)
				if road_near.is_empty():
					var fallback_rn: int = _find_nearest_node(epos, true)
					if fallback_rn >= 0:
						_add_edge(ep_idx, fallback_rn, 1.05, bid, bid)

	# 4. Connect sea bridges (星潮连桥 / 云岫北桥 / 云岫南桥)
	var sbl_v: Variant = world.get_meta("sea_bridge_links") if world.has_meta("sea_bridge_links") else []
	if sbl_v is Array:
		for sb_raw in (sbl_v as Array):
			if not (sb_raw is Dictionary):
				continue
			var sbd: Dictionary = sb_raw as Dictionary
			var pts_v: Variant = sbd.get("points", [])
			if not (pts_v is Array) or (pts_v as Array).size() < 2:
				continue
			var bid: String = str(sbd.get("id", "sea_bridge"))
			var blabel: String = str(sbd.get("label", bid))
			var raw_pts: Array[Vector3] = []
			for vp in (pts_v as Array):
				if vp is Vector3:
					raw_pts.append(vp as Vector3)
			if raw_pts.size() < 2:
				continue
			var smooth_pts: Array[Vector3] = [raw_pts[0]]
			for si in range(raw_pts.size() - 1):
				var p0: Vector3 = raw_pts[si]
				var p1: Vector3 = raw_pts[si + 1]
				var seg_len: float = Vector2(p1.x - p0.x, p1.z - p0.z).length()
				var steps: int = maxi(1, int(ceil(seg_len / 18.0)))
				for st_i in range(1, steps + 1):
					smooth_pts.append(p0.lerp(p1, float(st_i) / float(steps)))
			var mid_pt: Vector3 = smooth_pts[smooth_pts.size() / 2]
			_sea_bridges.append({"id": bid, "label": blabel, "mid": mid_pt, "pts": smooth_pts})
			var s_indices: Array[int] = []
			for k in range(smooth_pts.size()):
				var ni: int = _add_node(smooth_pts[k], true, bid, blabel, -2)
				s_indices.append(ni)
				if k > 0:
					_add_edge(s_indices[k - 1], ni, 0.70, bid, blabel)
			for ep_idx in [s_indices[0], s_indices[s_indices.size() - 1]]:
				var epos: Vector3 = _nodes[ep_idx]["pos"] as Vector3
				var road_near: Array[int] = _find_nearby_nodes(epos, BRIDGE_STITCH_DIST, true)
				for rn in road_near.slice(0, 4):
					_add_edge(ep_idx, rn, 1.05, bid, blabel)
				if road_near.is_empty():
					var fallback_rn: int = _find_nearest_node(epos, true)
					if fallback_rn >= 0:
						_add_edge(ep_idx, fallback_rn, 1.05, bid, blabel)

	_base_road_node_count = road_node_count
	if _bake_guidance and _nodes.size() > 0:
		_write_guidance_cache(ckey)

	refresh_sector_routes(false)
	_graph_built = _nodes.size() > 0


func refresh_sector_routes(should_refresh: bool = true) -> void:
	if layer == null:
		return
	var changed := false
	if not _coral_added:
		var coral: Variant = layer.get("coral_landscape")
		if coral is Node and is_instance_valid(coral):
			_add_coral_graph(_base_road_node_count)
			_coral_added = true
			changed = true
	if not _haien_added:
		var hp: Variant = layer.get("haien_park")
		if hp is Node and is_instance_valid(hp) and hp.has_method("get_route_segments"):
			_add_haien_park_graph(_base_road_node_count)
			_haien_added = true
			changed = true
	if not _bazaar_added:
		var ab: Variant = layer.get("ancient_bazaar")
		if ab is Node and is_instance_valid(ab) and ab.has_method("get_route_segments"):
			_add_ancient_bazaar_graph(_base_road_node_count)
			_bazaar_added = true
			changed = true
	if changed:
		_graph_built = _nodes.size() > 0
		if should_refresh:
			_last_start_pos = Vector3.INF
			refresh_route()


func _add_coral_graph(road_count: int) -> void:
	var coral := layer.get("coral_landscape") as Node3D
	if not is_instance_valid(coral) or not coral.has_method("get_route_segments"):
		return
	var deck_nodes := {}
	for segment: Dictionary in coral.call("get_route_segments"):
		_add_coral_deck_edge(deck_nodes, segment["a"], segment["b"], true)

	var cruise := layer.get("river_cruise") as Node3D
	if is_instance_valid(cruise):
		var dock: Dictionary = cruise.call("_dock_by_id", "island_coral")
		var pier: PackedVector3Array = dock.get("walk_points", PackedVector3Array())
		for i in range(pier.size() - 1):
			_add_coral_deck_edge(deck_nodes, pier[i], pier[i + 1], true)

	# Follow the original SeaWalk centerlines through its existing shore
	# entrances and island landing rather than adding an overwater shortcut.
	var bay: Dictionary = world.get("spec").get("bay_layout", {})
	var sea_y := float(bay.get("sea_y", -2.4))
	for route: Dictionary in bay.get("sea_walk", {}).get("routes", []):
		var route_pts: Array = route.get("points", [])
		if route_pts.size() < 2:
			continue
		var previous := _native_deck_point(route_pts[0], sea_y)
		for i in range(1, route_pts.size()):
			var current := _native_deck_point(route_pts[i], sea_y)
			_add_coral_deck_edge(deck_nodes, previous, current, false)
			previous = current
		var route_id := str(route.get("id", ""))
		if route_id == "west_arc":
			_stitch_seawalk_to_road(deck_nodes, _native_deck_point(route_pts[0], sea_y), road_count)
		if route_id == "east_arc":
			_stitch_seawalk_to_road(deck_nodes, previous, road_count)


func _native_deck_point(raw: Variant, sea_y: float) -> Vector3:
	if raw is Vector3:
		return (raw as Vector3) + Vector3.UP * sea_y
	return Vector3(float(raw[0]), float(raw[1]) + sea_y, float(raw[2]))


func _add_coral_deck_edge(deck_nodes: Dictionary, a: Vector3, b: Vector3, island_route: bool) -> void:
	var first := _coral_deck_node(deck_nodes, a, island_route)
	var last := _coral_deck_node(deck_nodes, b, island_route)
	_add_edge(first, last, 1.0)


func _coral_deck_node(deck_nodes: Dictionary, point: Vector3, island_route: bool) -> int:
	var key := Vector3i(roundi(point.x * 20.0), roundi(point.y * 20.0), roundi(point.z * 20.0))
	var idx: int = deck_nodes.get(key, -1)
	if idx == -1:
		idx = _add_node(point, false, "", "", -3)
		_nodes[idx]["fixed_deck_y"] = true
		_nodes[idx]["coral_boardwalk"] = island_route
		deck_nodes[key] = idx
	elif island_route:
		_nodes[idx]["coral_boardwalk"] = true
	return idx


func _stitch_seawalk_to_road(deck_nodes: Dictionary, at: Vector3, road_count: int) -> void:
	var key := Vector3i(roundi(at.x * 20.0), roundi(at.y * 20.0), roundi(at.z * 20.0))
	var deck_idx: int = deck_nodes[key]
	var linked := 0
	for candidate in _find_nearby_nodes(at, 24.0, true):
		if candidate >= road_count:
			continue
		var road: Vector3 = _nodes[candidate]["pos"]
		if absf(road.y - at.y) > 2.0 or _is_over_water_or_river((road.x + at.x) * 0.5, (road.z + at.z) * 0.5):
			continue
		_add_edge(deck_idx, candidate, 1.1)
		linked += 1
		if linked == 2:
			break


func _add_haien_park_graph(road_count: int) -> void:
	var hp := layer.get("haien_park") as Node3D if layer != null else null
	if not is_instance_valid(hp) or not hp.has_method("get_route_segments"):
		return
	var park_nodes := {}
	for segment: Dictionary in hp.call("get_route_segments"):
		_add_haien_edge(park_nodes, segment["a"], segment["b"])
	var cruise := layer.get("river_cruise") as Node3D if layer != null else null
	if is_instance_valid(cruise):
		var dock: Dictionary = cruise.call("_dock_by_id", "haien_south_bay")
		var pier: PackedVector3Array = dock.get("walk_points", PackedVector3Array())
		for i in range(pier.size() - 1):
			_add_haien_edge(park_nodes, pier[i], pier[i + 1])
	for gate_pos in [
		Vector3(294.0, _height_at(294.0, 252.0) + 0.16, 252.0),
		Vector3(316.0, _height_at(316.0, 257.0) + 0.16, 257.0),
		Vector3(392.0, _height_at(392.0, 258.5) + 0.25, 258.5),
		Vector3(416.0, 8.6, 260.0),
		Vector3(416.0, 23.0, 152.0),
		Vector3(508.0, 32.0, -12.0),
		Vector3(436.0, 20.0, 396.0),
		Vector3(525.0, 3.8, 636.0),
		Vector3(396.0, _height_at(396.0, 120.0) + 0.25, 120.0),
		Vector3(396.0, _height_at(396.0, 24.0) + 0.25, 24.0),
		Vector3(408.0, _height_at(408.0, 332.0) + 0.25, 332.0),
		Vector3(390.0, _height_at(390.0, 357.4) + 0.22, 357.4),
	]:
		var key := Vector3i(roundi(gate_pos.x * 4.0), roundi(gate_pos.y * 4.0), roundi(gate_pos.z * 4.0))
		var g_idx: int = park_nodes.get(key, -1)
		if g_idx == -1:
			var best_d := 1e9
			for k in park_nodes.keys():
				var idx: int = int(park_nodes[k])
				var d := (_nodes[idx]["pos"] as Vector3).distance_to(gate_pos)
				if d < best_d and d < 18.0:
					best_d = d
					g_idx = idx
		if g_idx < 0:
			continue
		var linked := 0
		for cand in _find_nearby_nodes(_nodes[g_idx]["pos"], 42.0, true):
			if cand >= road_count:
				continue
			_add_edge(g_idx, cand, 1.05)
			linked += 1
			if linked >= 3:
				break


func _add_haien_edge(park_nodes: Dictionary, a: Vector3, b: Vector3) -> void:
	var n0 := _haien_node(park_nodes, a)
	var n1 := _haien_node(park_nodes, b)
	_add_edge(n0, n1, 0.95)


func _haien_node(park_nodes: Dictionary, pt: Vector3) -> int:
	var key := Vector3i(roundi(pt.x * 10.0), roundi(pt.y * 10.0), roundi(pt.z * 10.0))
	var idx: int = park_nodes.get(key, -1)
	if idx == -1:
		idx = _add_node(pt, false, "", "", -4)
		_nodes[idx]["fixed_deck_y"] = true
		park_nodes[key] = idx
	return idx


func _add_ancient_bazaar_graph(road_count: int) -> void:
	var ab := layer.get("ancient_bazaar") as Node3D if layer != null else null
	if not is_instance_valid(ab) or not ab.has_method("get_route_segments"):
		return
	var baz_nodes := {}
	for segment: Dictionary in ab.call("get_route_segments"):
		_add_haien_edge(baz_nodes, segment["a"], segment["b"])
	# 把 V7 全坊东西北出入口及双飞虹连屿桥分别与大陆路网与星夜萤火森屿无缝衔接
	for anchor in [
		Vector3(-195.0, 2.25, 152.0), Vector3(-114.0, 5.45, 152.0),
		Vector3(-16.5, 2.75, 152.0), Vector3(43.0, 2.75, 152.0), Vector3(94.0, 2.75, 154.0),
		Vector3(135.0, 2.35, 236.0), Vector3(-87.0, 1.80, 464.0), Vector3(-60.0, 1.20, 461.0),
	]:
		var key := Vector3i(roundi(anchor.x * 10.0), roundi(anchor.y * 10.0), roundi(anchor.z * 10.0))
		var b_idx: int = baz_nodes.get(key, -1)
		if b_idx < 0:
			var best_d := 1e9
			for k in baz_nodes.keys():
				var idx: int = int(baz_nodes[k])
				var d := (_nodes[idx]["pos"] as Vector3).distance_to(anchor)
				if d < best_d and d < 14.0:
					best_d = d
					b_idx = idx
		if b_idx < 0:
			continue
		for cand in _find_nearby_nodes(_nodes[b_idx]["pos"], 32.0, false):
			if cand == b_idx:
				continue
			if cand < road_count or bool(_nodes[cand].get("is_bridge", false)) or bool(_nodes[cand].get("coral_boardwalk", false)):
				_add_edge(b_idx, cand, 1.0)
				break


func _heap_push(heap: Array[Dictionary], item: Dictionary) -> void:
	heap.append(item)
	var idx: int = heap.size() - 1
	while idx > 0:
		var parent: int = (idx - 1) >> 1
		if float(heap[idx]["f"]) < float(heap[parent]["f"]):
			var tmp: Dictionary = heap[parent]
			heap[parent] = heap[idx]
			heap[idx] = tmp
			idx = parent
		else:
			break


func _heap_pop(heap: Array[Dictionary]) -> Dictionary:
	var top: Dictionary = heap[0]
	var last: Dictionary = heap[heap.size() - 1]
	heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var n: int = heap.size()
		var idx: int = 0
		while true:
			var left: int = (idx << 1) + 1
			var right: int = left + 1
			var smallest: int = idx
			if left < n and float(heap[left]["f"]) < float(heap[smallest]["f"]):
				smallest = left
			if right < n and float(heap[right]["f"]) < float(heap[smallest]["f"]):
				smallest = right
			if smallest == idx:
				break
			var tmp: Dictionary = heap[idx]
			heap[idx] = heap[smallest]
			heap[smallest] = tmp
			idx = smallest
	return top


func _find_astar_path(start_pos: Vector3, goal_pos: Vector3) -> Dictionary:
	if not _graph_built or _nodes.is_empty():
		return {"points": [start_pos, goal_pos], "bridges": [], "used_graph": false, "uses_coral_boardwalk": false}

	var start_idx: int = _find_nearest_node(start_pos, true)
	var goal_idx: int = _find_nearest_node(goal_pos, true)
	if start_idx < 0:
		start_idx = _find_nearest_node(start_pos, false)
	if goal_idx < 0:
		goal_idx = _find_nearest_node(goal_pos, false)
	if start_idx < 0 or goal_idx < 0:
		return {"points": [start_pos, goal_pos], "bridges": [], "used_graph": false, "uses_coral_boardwalk": false}

	var g_score: Dictionary = {start_idx: 0.0}
	var came_from: Dictionary = {}
	var closed: Dictionary = {}
	var heap: Array[Dictionary] = [{"idx": start_idx, "f": _h_dist(start_idx, goal_idx)}]

	var found: bool = false
	var iters: int = 0
	var max_iters: int = 40000
	while not heap.is_empty() and iters < max_iters:
		iters += 1
		var cur: Dictionary = _heap_pop(heap)
		var u: int = int(cur["idx"])
		if closed.has(u):
			continue
		if u == goal_idx:
			found = true
			break
		closed[u] = true

		var ug: float = float(g_score.get(u, INF))
		var nbrs: Array = _nodes[u]["neighbors"] as Array
		for edge_v in nbrs:
			var edge: Dictionary = edge_v as Dictionary
			var v: int = int(edge["to"])
			if closed.has(v):
				continue
			var ng: float = ug + float(edge["cost"])
			if ng < float(g_score.get(v, INF)):
				g_score[v] = ng
				came_from[v] = {"from": u, "bridge_id": str(edge["bridge_id"]), "bridge_label": str(edge["bridge_label"])}
				_heap_push(heap, {"idx": v, "f": ng + _h_dist(v, goal_idx) * 0.95})

	if not found:
		return {"points": _subdivide_line(start_pos, goal_pos, 10), "bridges": [], "used_graph": false, "uses_coral_boardwalk": false}

	var rev_nodes: Array[int] = []
	var crossed_bridges: Array[Dictionary] = []
	var seen_bridge: Dictionary = {}
	var walk: int = goal_idx
	while walk != start_idx:
		rev_nodes.append(walk)
		if bool(_nodes[walk]["is_bridge"]):
			var bid_n: String = str(_nodes[walk]["bridge_id"])
			if not bid_n.is_empty() and not seen_bridge.has(bid_n):
				seen_bridge[bid_n] = true
				crossed_bridges.append({
					"kind": "bridge",
					"id": bid_n,
					"label": str(_nodes[walk]["bridge_label"]),
					"pos": _nodes[walk]["pos"] as Vector3,
				})
		if not came_from.has(walk):
			break
		var step_info: Dictionary = came_from[walk] as Dictionary
		var e_bid: String = str(step_info.get("bridge_id", ""))
		if not e_bid.is_empty() and not seen_bridge.has(e_bid):
			seen_bridge[e_bid] = true
			crossed_bridges.append({
				"kind": "bridge",
				"id": e_bid,
				"label": str(step_info.get("bridge_label", e_bid)),
				"pos": _nodes[walk]["pos"] as Vector3,
			})
		walk = int(step_info["from"])
	rev_nodes.append(start_idx)
	rev_nodes.reverse()

	var pts: Array[Vector3] = []
	var used_coral_boardwalk := false
	for ni in rev_nodes:
		var raw_p: Vector3 = _nodes[ni]["pos"] as Vector3
		var fixed_y := bool(_nodes[ni]["is_bridge"]) or bool(_nodes[ni].get("fixed_deck_y", false))
		used_coral_boardwalk = used_coral_boardwalk or bool(_nodes[ni].get("coral_boardwalk", false))
		var sy: float = raw_p.y + 0.16 if fixed_y else maxf(raw_p.y, _height_at(raw_p.x, raw_p.z)) + 0.16
		var snapped: Vector3 = Vector3(raw_p.x, sy, raw_p.z)
		if pts.is_empty() or pts[pts.size() - 1].distance_to(snapped) > 0.6:
			pts.append(snapped)

	if pts.size() >= 2 and pts.size() < 6:
		var dense: Array[Vector3] = [pts[0]]
		for pi in range(pts.size() - 1):
			var a: Vector3 = pts[pi]
			var b: Vector3 = pts[pi + 1]
			var sub: int = maxi(2, int(ceil(6.0 / float(pts.size() - 1))))
			for k in range(1, sub + 1):
				dense.append(a.lerp(b, float(k) / float(sub)))
		pts = dense
	elif pts.size() == 1:
		var p_only: Vector3 = pts[0]
		pts = _subdivide_line(p_only, goal_pos, 6)

	return {"points": pts, "bridges": crossed_bridges, "used_graph": true, "uses_coral_boardwalk": used_coral_boardwalk}


func _h_dist(a: int, b: int) -> float:
	var pa: Vector3 = _nodes[a]["pos"] as Vector3
	var pb: Vector3 = _nodes[b]["pos"] as Vector3
	return Vector2(pa.x - pb.x, pa.z - pb.z).length()


func _subdivide_line(a: Vector3, b: Vector3, segs: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n: int = maxi(2, segs)
	for i in range(n + 1):
		var p: Vector3 = a.lerp(b, float(i) / float(n))
		out.append(p)
	return out


func refresh_route() -> void:
	if player == null and layer != null:
		var p_v: Variant = layer.get("player")
		if p_v is CharacterBody3D:
			player = p_v as CharacterBody3D
	if not _graph_built:
		_build_road_graph()

	_route_points.clear()
	_route_cum_len.clear()
	_route_total_len = 0.0
	_active_markers.clear()
	_has_target = false

	var start_pos: Vector3 = player.global_position if is_instance_valid(player) else Vector3(289.0, 3.7, 248.0)
	var route_goal: Vector3 = start_pos
	var final_pos: Vector3 = start_pos
	var final_label: String = "目标"

	if _custom_target_active:
		_guidance_visible = true
		_last_start_pos = start_pos
		route_goal = _custom_target_pos
		final_pos = _custom_target_pos
		final_label = _custom_target_label
	else:
		if npc_story == null or not is_instance_valid(npc_story) or not npc_story.has_method("get_active_guidance_state"):
			_rebuild_markers_3d()
			_apply_visibility()
			return

		if npc_story.has_method("is_guidance_enabled"):
			_guidance_visible = bool(npc_story.call("is_guidance_enabled"))

		var gs_v: Variant = npc_story.call("get_active_guidance_state")
		if not (gs_v is Dictionary):
			_rebuild_markers_3d()
			_apply_visibility()
			return
		var gs: Dictionary = gs_v as Dictionary
		if not bool(gs.get("active", false)):
			_rebuild_markers_3d()
			_apply_visibility()
			return

		var wps_v: Variant = gs.get("waypoints", [])
		if not (wps_v is Array) or (wps_v as Array).is_empty():
			_rebuild_markers_3d()
			_apply_visibility()
			return
		var wps: Array = wps_v as Array

		_last_start_pos = start_pos

		var final_wp: Dictionary = wps[wps.size() - 1] as Dictionary
		final_pos = final_wp.get("pos", start_pos) as Vector3
		final_label = str(final_wp.get("label", str(gs.get("title", "任务目标"))))

		var has_sky_entry: bool = false
		for wi in range(wps.size()):
			var wpd: Dictionary = wps[wi] as Dictionary
			var wkind: String = str(wpd.get("kind", ""))
			var wpos: Vector3 = wpd.get("pos", start_pos) as Vector3
			if wkind == "sky_entry" or wkind == "dock":
				has_sky_entry = true
				route_goal = wpos
				_active_markers.append({
					"kind": wkind,
					"pos": wpos,
					"label": str(wpd.get("label", "登空入口")),
				})
				break
		if not has_sky_entry:
			route_goal = final_pos

	if start_pos.y >= 85.0 and route_goal.y >= 85.0:
		_route_points = _subdivide_line(start_pos + Vector3(0.0, 0.25, 0.0), route_goal + Vector3(0.0, 0.25, 0.0), 10)
	else:
		var path_res: Dictionary = _find_astar_path(start_pos, route_goal)
		var raw_pts: Variant = path_res.get("points", [])
		if raw_pts is Array:
			for rp in (raw_pts as Array):
				if rp is Vector3:
					_route_points.append(rp as Vector3)
		var br_list: Variant = path_res.get("bridges", [])
		if br_list is Array:
			for bm in (br_list as Array):
				if bm is Dictionary:
					_add_unique_marker(bm as Dictionary)
		for sb in _sea_bridges:
			_check_bridge_proximity(sb, 24.0)
		for rb in _river_bridges:
			_check_bridge_proximity(rb, 20.0)

	_target_world_pos = final_pos
	_has_target = true
	_active_markers.append({
		"kind": "target",
		"pos": final_pos,
		"label": final_label,
	})

	_rebuild_cum_length()
	_rebuild_markers_3d()
	_update_flowing_arrows()
	_apply_visibility()


func _check_bridge_proximity(br: Dictionary, radius: float) -> void:
	var bpts: Array = br.get("pts", []) as Array
	var r2: float = radius * radius
	for bp_v in bpts:
		var bp: Vector3 = bp_v as Vector3
		for rp in _route_points:
			var dx: float = rp.x - bp.x
			var dz: float = rp.z - bp.z
			if dx * dx + dz * dz <= r2:
				_add_unique_marker({"kind": "bridge", "id": str(br["id"]), "label": str(br["label"]), "pos": br["mid"] as Vector3})
				return


func _add_unique_marker(m: Dictionary) -> void:
	var mid: String = str(m.get("id", m.get("label", "")))
	for ex in _active_markers:
		if str(ex.get("id", ex.get("label", ""))) == mid and str(ex.get("kind", "")) == str(m.get("kind", "")):
			return
	_active_markers.append(m)


func _rebuild_cum_length() -> void:
	_route_cum_len.clear()
	_route_total_len = 0.0
	if _route_points.is_empty():
		return
	_route_cum_len.append(0.0)
	for i in range(1, _route_points.size()):
		_route_total_len += _route_points[i - 1].distance_to(_route_points[i])
		_route_cum_len.append(_route_total_len)


func _sample_route_at(dist: float) -> Dictionary:
	if _route_points.size() < 2 or _route_total_len <= 0.05:
		return {"pos": Vector3.ZERO, "dir": Vector3.FORWARD}
	var d: float = clampf(dist, 0.0, _route_total_len)
	for i in range(1, _route_cum_len.size()):
		if d <= _route_cum_len[i] + 0.001:
			var d0: float = _route_cum_len[i - 1]
			var d1: float = _route_cum_len[i]
			var span: float = maxf(0.001, d1 - d0)
			var t: float = clampf((d - d0) / span, 0.0, 1.0)
			var p: Vector3 = _route_points[i - 1].lerp(_route_points[i], t)
			var dv: Vector3 = _route_points[i] - _route_points[i - 1]
			dv.y = 0.0
			var dir: Vector3 = dv.normalized() if dv.length_squared() > 0.0001 else Vector3.FORWARD
			return {"pos": p, "dir": dir}
	var last_p: Vector3 = _route_points[_route_points.size() - 1]
	var prev_p: Vector3 = _route_points[_route_points.size() - 2]
	var last_d: Vector3 = last_p - prev_p
	last_d.y = 0.0
	return {"pos": last_p, "dir": last_d.normalized() if last_d.length_squared() > 0.0001 else Vector3.FORWARD}


func _rebuild_markers_3d() -> void:
	if not is_instance_valid(_markers_root):
		return
	for ch in _markers_root.get_children():
		ch.queue_free()
	_target_label_3d = null

	for m in _active_markers:
		var kind: String = str(m.get("kind", "target"))
		var pos: Vector3 = m.get("pos", Vector3.ZERO) as Vector3
		var lbl_txt: String = str(m.get("label", ""))
		var is_target: bool = (kind == "target")

		var holder := Node3D.new()
		holder.position = pos
		_markers_root.add_child(holder)

		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.24 if is_target else 0.14
		cyl.bottom_radius = 0.56 if is_target else 0.30
		cyl.height = 7.5 if is_target else 4.2
		cyl.radial_segments = 12
		var mat := StandardMaterial3D.new()
		var col: Color = Color(1.0, 0.84, 0.38, 0.45) if is_target else Color(0.36, 0.92, 0.80, 0.44)
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.82, 0.34) if is_target else Color(0.32, 0.90, 0.78)
		mat.emission_energy_multiplier = 1.9 if is_target else 1.5
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = mat
		mi.position = Vector3(0.0, cyl.height * 0.5, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("_batch2_sky_done", true)
		mi.set_meta("b3_mi_done", true)
		mi.set_meta("b4_done", true)
		holder.add_child(mi)

		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.pixel_size = 0.012
		lbl.font_size = 34 if is_target else 26
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.06, 0.09, 0.16, 0.95)
		lbl.modulate = Color("#ffe596") if is_target else Color("#9cf5e4")
		lbl.position = Vector3(0.0, (cyl.height + 1.1), 0.0)
		lbl.text = _format_dist_label(pos, lbl_txt)
		holder.add_child(lbl)
		if is_target:
			_target_label_3d = lbl


func _format_dist_label(world_pos: Vector3, title_txt: String) -> String:
	var ppos: Vector3 = player.global_position if is_instance_valid(player) else world_pos
	var d_m: int = int(roundf(Vector2(ppos.x - world_pos.x, ppos.z - world_pos.z).length()))
	if title_txt.is_empty():
		return "%dm" % d_m
	return "%dm · %s" % [d_m, title_txt]


func _update_flowing_arrows() -> void:
	if not is_instance_valid(_arrow_mmi) or _arrow_mm == null:
		return
	if not _guidance_visible or _route_points.size() < 2 or _route_total_len < 0.8:
		_arrow_mm.visible_instance_count = 0
		return

	var count: int = mini(ARROW_MAX_COUNT, maxi(4, int(floor(_route_total_len / ARROW_SPACING))))
	var offset_m: float = fmod(_flow_phase * 5.2, ARROW_SPACING)
	var placed: int = 0
	for i in range(count):
		var d: float = fmod(offset_m + float(i) * (_route_total_len / float(count)), _route_total_len)
		var samp: Dictionary = _sample_route_at(d)
		var p: Vector3 = samp["pos"] as Vector3
		var dir: Vector3 = samp["dir"] as Vector3
		var yaw: float = atan2(-dir.x, -dir.z)
		var pulse: float = 0.92 + 0.16 * sin(_flow_phase * 3.6 - float(i) * 0.45)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(pulse, 1.0, pulse))
		_arrow_mm.set_instance_transform(placed, Transform3D(basis, p + Vector3(0.0, 0.08, 0.0)))
		placed += 1
	_arrow_mm.visible_instance_count = placed


func _process(delta: float) -> void:
	if not is_instance_valid(player) and layer != null:
		var pv: Variant = layer.get("player")
		if pv is CharacterBody3D:
			player = pv as CharacterBody3D

	if not _custom_target_active and npc_story != null and is_instance_valid(npc_story) and npc_story.has_method("is_guidance_enabled"):
		var want_vis: bool = bool(npc_story.call("is_guidance_enabled"))
		if want_vis != _guidance_visible:
			_guidance_visible = want_vis
			_update_flowing_arrows()
			_apply_visibility()

	if not _guidance_visible:
		return

	_flow_phase += delta
	if _custom_target_active and is_instance_valid(player):
		var d_arr := Vector2(player.global_position.x - _custom_target_pos.x, player.global_position.z - _custom_target_pos.z).length()
		if d_arr <= _custom_arrive_radius and absf(player.global_position.y - _custom_target_pos.y) <= 6.5:
			var arr_lbl := _custom_target_label
			if layer != null and layer.get("story_ui") != null and layer.story_ui.has_method("show_toast"):
				layer.story_ui.call("show_toast", "已抵达「%s」" % arr_lbl)
			var hp: Node = layer.get("haien_park") as Node if layer != null else null
			if hp != null and hp.get("audio") != null and hp.get("audio").has_method("play_chime"):
				hp.get("audio").call("play_chime", 9)
			clear_custom_destination()
			return

	if is_instance_valid(player) and _last_start_pos != Vector3.INF:
		if player.global_position.distance_squared_to(_last_start_pos) >= RECOMPUTE_MOVE_DIST * RECOMPUTE_MOVE_DIST:
			refresh_route()
			return

	if _has_target and is_instance_valid(_target_label_3d):
		_target_label_3d.text = _format_dist_label(_target_world_pos, _custom_target_label if _custom_target_active else "")

	_update_flowing_arrows()
	_apply_visibility()
