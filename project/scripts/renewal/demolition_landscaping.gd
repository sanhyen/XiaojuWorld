extends Node3D
## 12 栋零任务冗余建筑彻底拆除 + 腾空地块口袋花坛/草坪/歇脚石板小广场美化（R5 / F14）。
## 严格遵守：
##   1. 绝不向 stream_precision160 的 Cell_* 增删子节点（仅隐藏/清实例/禁用碰撞）。
##   2. 紧缩/非对称拆除包络，确保相邻 1~3.5m 的 B02/B13/B11/B03/H12 及 Z03 纪念章/双车停靠点 100% 完好。
##   3. 为全数 12 处原建筑坑位 (-0.30m) 补筑与 floor_y 齐平的可行走石板底座及顺滑接路坡道。
##   4. 口袋花园网格使用 visibility_range_end = 0.0，保证 2048px 高空正射底图烘焙清晰可见。

const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")

const CELL_SIZE := 96.0

const DEMOLISHED_BUILDING_IDS := [
	"H14", "BAKERY", "LISTENING_WEST", "LISTENING_EAST",
	"THEME_EVERYDAY", "CRAFT", "H13", "THEME_WAITING",
	"THEME_FROST", "THEME_BLOSSOM", "H10", "AZURE_VIEW",
	"CASTLE_PAPER", "CASTLE_CLOTH",
]

const DEMOLISHED_LABELS := [
	"咖啡豆仓与猫爬架屋",
	"暖阳牛角包烘焙工坊",
	"黑胶封套画报廊",
	"留声机铜号角维修坊",
	"海风唱片间",
	"海玻璃马赛克拼贴坊",
	"干花书签与香薰工坊",
	"街角留声间",
	"霜月小舞台",
	"花影寻物间",
	"山海印章与旅行手账馆",
	"蓝穹观景塔",
	"AZURE_VIEW",
	"纸木工房",
	"织染装配阁",
]

const PROTECTED_LABEL_TOKENS := ["纪念章", "双车停靠", "花音商店街", "小镇入口"]

const PROTECTED_SPOTS := [
	{"pos": Vector2(-120.5, 212.4), "r": 2.15, "max_y": 6.98}, # Z03 花音商店街区域纪念章 + 纪念展板
	{"pos": Vector2(-120.0, 214.2), "r": 1.95, "max_y": 6.50}, # BayVehicles 双车停靠点
]

const SKIP_ROOT_NAMES := {
	"ThemeBuildings": true,
	"ShowcaseBldRoot": true,
	"StationRebuild": true,
	"YuushyaScenicProps": true,
	"HaienPark": true,
	"IslandArchRebuild": true,
	"GrandObservatoryTower": true,
	"RoadRebuild0": true,
	"RoadRebuild1": true,
	"RoadRebuild2": true,
	"RoadWalkingSupport0": true,
	"RoadWalkingSupport1": true,
	"RoadWalkingSupport2": true,
	"RoadVertexSeams": true,
	"TerrainFixRoot": true,
	"SiteFixes": true,
	"CastleMainHub": true,
	"WorldBridgesAndPaths": true,
	"TraversalSurfaces": true,
	"BayVehicles": true,
	"ShallowRivers": true,
	"NearshoreWater": true,
	"CoralLandscape": true,
	"SkyExpansion": true,
	"BackgroundOcean": true,
	"CoastalWaterContinuity130": true,
	"NearshoreBand": true,
	"BayConnectedRivers": true,
}

const SKIP_NAME_PREFIXES := [
	"Terrain", "FarStrata", "Road", "Paving", "ContinuousRibbon",
	"PathPaving", "Water", "River", "Ocean", "ShallowRiver",
	"Coastal", "Sky", "Cloud", "Reef_", "ThemeCollider_",
	"MainlandY_", "HaienY_", "Yuushya",
]

const DEMOLITION_SPECS := [
	{"id": "H14", "cx": -95.0, "fy": 4.6, "cz": 247.0, "w": 10.0, "d": 12.0, "yaw": 0.0, "pw": 0.15, "pe": 0.55, "pn": 0.55, "ps": 0.55, "rw": 0.95, "re": 2.15, "rn": 2.15, "rs": 2.35},
	{"id": "BAKERY", "cx": -110.0, "fy": 4.6, "cz": 229.0, "w": 12.0, "d": 20.0, "yaw": 0.0, "pw": 0.55, "pe": 0.55, "pn": 0.55, "ps": 0.15, "rw": 2.15, "re": 2.15, "rn": 2.15, "rs": 0.92},
	{"id": "LISTENING_WEST", "cx": -116.5, "fy": 3.8, "cz": 209.2, "w": 9.0, "d": 10.0, "yaw": 0.0, "pw": 0.10, "pe": 0.35, "pn": 0.35, "ps": 0.35, "rw": 2.05, "re": 2.15, "rn": 1.85, "rs": 2.48, "roof_y_off": 2.65},
	{"id": "LISTENING_EAST", "cx": -80.0, "fy": 4.1, "cz": 184.0, "w": 16.0, "d": 14.0, "yaw": 0.0, "pw": 0.45, "pe": 0.45, "pn": 0.45, "ps": 0.45, "rw": 2.15, "re": 2.15, "rn": 2.15, "rs": 2.15},
	{"id": "THEME_EVERYDAY", "cx": -100.0, "fy": 3.6, "cz": 171.0, "w": 14.0, "d": 12.0, "yaw": 0.0, "pw": 0.65, "pe": 0.65, "pn": 0.65, "ps": 0.65, "rw": 2.15, "re": 2.15, "rn": 2.15, "rs": 2.15},
	{"id": "CRAFT", "cx": -75.0, "fy": 5.6, "cz": 166.0, "w": 10.0, "d": 14.0, "yaw": 0.0, "pw": 0.45, "pe": 0.45, "pn": 0.45, "ps": 0.45, "rw": 2.15, "re": 2.15, "rn": 2.15, "rs": 2.15},
	{"id": "H13", "cx": -140.0, "fy": 4.3, "cz": 185.0, "w": 12.0, "d": 12.0, "yaw": 0.0, "pw": 0.65, "pe": 0.65, "pn": 0.65, "ps": 0.65, "rw": 2.15, "re": 2.15, "rn": 2.15, "rs": 2.15},
	{"id": "THEME_WAITING", "cx": -166.0, "fy": 4.4, "cz": 253.0, "w": 18.0, "d": 14.0, "yaw": PI, "pw": 0.70, "pe": 0.70, "pn": 0.70, "ps": 0.70, "rw": 2.15, "re": 2.15, "rn": 2.15, "rs": 2.15},
	{"id": "THEME_FROST", "cx": -316.0, "fy": 8.6, "cz": 6.0, "w": 16.0, "d": 18.0, "yaw": 0.0, "pw": 0.45, "pe": 0.45, "pn": 0.45, "ps": 0.45, "rw": 2.15, "re": 2.15, "rn": 2.15, "rs": 2.15},
	{"id": "THEME_BLOSSOM", "cx": 253.0, "fy": 25.6, "cz": -231.0, "w": 18.0, "d": 14.0, "yaw": PI, "pw": 0.65, "pe": 0.65, "pn": 0.65, "ps": 0.65, "rw": 2.25, "re": 2.25, "rn": 2.35, "rs": 2.25},
	{"id": "H10", "cx": 43.0, "fy": 4.1, "cz": 84.0, "w": 10.0, "d": 14.0, "yaw": 0.0, "pw": 0.45, "pe": 0.45, "pn": 0.45, "ps": 0.45, "rw": 2.15, "re": 1.65, "rn": 2.15, "rs": 1.65},
	{"id": "AZURE_VIEW", "cx": 193.0, "fy": 29.2, "cz": -35.0, "w": 18.0, "d": 16.0, "yaw": 0.0, "pw": 0.70, "pe": 0.70, "pn": 0.70, "ps": 0.70, "rw": 2.25, "re": 2.25, "rn": 2.25, "rs": 2.25},
	{"id": "CASTLE_PAPER", "cx": -144.0, "fy": 7.4, "cz": 10.0, "w": 14.0, "d": 18.0, "yaw": 0.0, "pw": 1.60, "pe": 6.50, "pn": 1.60, "ps": 1.80, "rw": 2.40, "re": 7.80, "rn": 2.40, "rs": 2.40},
	{"id": "CASTLE_CLOTH", "cx": -84.0, "fy": 7.4, "cz": 10.0, "w": 14.0, "d": 18.0, "yaw": 0.0, "pw": 3.50, "pe": 1.60, "pn": 1.60, "ps": 1.80, "rw": 5.20, "re": 2.40, "rn": 2.40, "rs": 2.40},
]

var layer: Node
var _boxes: Array[Dictionary] = []
var _target_cells: Dictionary = {}
var _target_cell_names: Dictionary = {}
var _target_far_names: Dictionary = {}
var _parks_built := false
var _parks_body: StaticBody3D
var _hooked := false

var stripped_meshes := 0
var stripped_mmi_instances := 0
var disabled_colliders := 0
var hidden_labels := 0
var hidden_lights := 0


func setup(p_layer: Node) -> void:
	layer = p_layer
	_init_boxes()
	if not _hooked:
		_hooked = true
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("register_handler"):
			disp.call("register_handler", 0, "demolition_landscaping", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(), true, true, false)
		elif get_tree() != null and not get_tree().node_added.is_connected(_on_node_added):
			get_tree().node_added.connect(_on_node_added)
	if not _parks_built and layer != null and layer.get("world") != null:
		_build_pocket_parks()
	flush_all()


func _on_dispatch_cell(cell: Node, info: Dictionary) -> void:
	if not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	if bool(cell.get_meta("hide_orig_baked_v25", false)):
		return
	var par := cell.get_parent()
	if par != null and bool(par.get_meta("hide_orig_baked_v25", false)):
		return
	var nm := String(info.get("name", cell.name))
	if _target_cell_names.has(nm) or _target_far_names.has(nm) or bool(info.get("is_roofs", false)):
		_strip_subtree_sync(cell)


func apply() -> void:
	if layer == null or layer.get("world") == null:
		return
	if not _parks_built:
		_build_pocket_parks()
	flush_all()


func flush_all() -> void:
	if layer == null or layer.get("world") == null:
		return
	var stream := layer.get("stream") as Node
	var dw := stream.get_node_or_null("DistantWorld") if stream != null else null
	var clean_world := dw != null and bool(dw.get_meta("hide_orig_baked_v25", false))
	if not clean_world:
		var w := layer.get("world") as Node
		if w != null:
			_strip_subtree_sync(w)
		var parent_root := layer.get_parent()
		if parent_root != null:
			for wing in parent_root.find_children("wing_*", "Node3D", true, false):
				_strip_subtree_sync(wing)
	if stream != null:
		for ch in stream.get_children():
			var cnm := str(ch.name)
			if _target_cell_names.has(cnm) and not bool(ch.get_meta("hide_orig_baked_v25", false)):
				_strip_subtree_sync(ch)
			elif cnm == "DistantWorld" and not clean_world:
				for fch in ch.get_children():
					var fnm := str(fch.name)
					if _target_far_names.has(fnm) or fnm.begins_with("FarRealRoofsAndDecks"):
						_strip_subtree_sync(fch)


func _init_boxes() -> void:
	_boxes.clear()
	_target_cells.clear()
	_target_cell_names.clear()
	_target_far_names.clear()
	for sp in DEMOLITION_SPECS:
		var cx := float(sp["cx"])
		var fy := float(sp["fy"])
		var cz := float(sp["cz"])
		var hw := float(sp["w"]) * 0.5
		var hd := float(sp["d"]) * 0.5
		var min_x := cx - hw - float(sp["pw"])
		var max_x := cx + hw + float(sp["pe"])
		var min_z := cz - hd - float(sp["pn"])
		var max_z := cz + hd + float(sp["ps"])
		var rmin_x := cx - hw - float(sp.get("rw", sp["pw"]))
		var rmax_x := cx + hw + float(sp.get("re", sp["pe"]))
		var rmin_z := cz - hd - float(sp.get("rn", sp["pn"]))
		var rmax_z := cz + hd + float(sp.get("rs", sp["ps"]))
		var roof_min_y := fy + float(sp.get("roof_y_off", 2.25))
		var box := {
			"id": str(sp["id"]),
			"cx": cx,
			"fy": fy,
			"cz": cz,
			"w": float(sp["w"]),
			"d": float(sp["d"]),
			"min_x": min_x,
			"max_x": max_x,
			"min_z": min_z,
			"max_z": max_z,
			"rmin_x": rmin_x,
			"rmax_x": rmax_x,
			"rmin_z": rmin_z,
			"rmax_z": rmax_z,
			"roof_min_y": roof_min_y,
			"min_y": fy - 0.85,
			"max_y": fy + 24.0,
		}
		_boxes.append(box)
		var x0 := floori((rmin_x - 2.0) / CELL_SIZE)
		var x1 := floori((rmax_x + 2.0) / CELL_SIZE)
		var z0 := floori((rmin_z - 2.0) / CELL_SIZE)
		var z1 := floori((rmax_z + 2.0) / CELL_SIZE)
		for gx in range(x0, x1 + 1):
			for gz in range(z0, z1 + 1):
				var ck := Vector2i(gx, gz)
				_target_cells[ck] = true
				_target_cell_names["Cell_%d_%d" % [gx, gz]] = true
				_target_far_names["Far_%d_%d" % [gx, gz]] = true


func _on_node_added(node: Node) -> void:
	if layer == null or layer.get("world") == null:
		return
	if not is_instance_valid(node) or not (node is Node3D):
		return
	if layer == node or layer.is_ancestor_of(node):
		return
	if _should_skip_node(node):
		return
	var nm := str(node.name)
	if _target_cell_names.has(nm) or _target_far_names.has(nm) or nm.begins_with("FarRealRoofsAndDecks") or nm.begins_with("wing_"):
		call_deferred("_strip_subtree_sync", weakref(node))
		return
	if node is MeshInstance3D or node is MultiMeshInstance3D or node is CollisionShape3D or node is Label3D or node is OmniLight3D or node is Area3D:
		var w := layer.get("world") as Node
		if w != null and (w == node or w.is_ancestor_of(node)):
			call_deferred("_strip_single_deferred", weakref(node))


func _strip_single_deferred(node_ref: Variant) -> void:
	var raw: Variant = (node_ref as WeakRef).get_ref() if node_ref is WeakRef else node_ref
	if not is_instance_valid(raw):
		return
	var node: Node = raw as Node
	if node == null or not node.is_inside_tree():
		return
	if layer == null or layer == node or layer.is_ancestor_of(node):
		return
	if _should_skip_node(node):
		return
	_process_leaf_node(node)


func _should_skip_node(node: Node) -> bool:
	if node == null:
		return true
	if layer != null and (layer == node or layer.is_ancestor_of(node)):
		return true
	var nm := str(node.name)
	if SKIP_ROOT_NAMES.has(nm):
		return true
	for pfx in SKIP_NAME_PREFIXES:
		if nm.begins_with(pfx):
			return true
	var low := nm.to_lower()
	if low.contains("vehicle") or low.contains("bike") or low.contains("scooter") or low.contains("handle") or low.contains("z03"):
		return true
	return false


func _in_protected_spot(pt: Vector3) -> bool:
	var xz := Vector2(pt.x, pt.z)
	for sp in PROTECTED_SPOTS:
		var c := sp["pos"] as Vector2
		var r := float(sp["r"])
		var my := float(sp.get("max_y", INF))
		if pt.y <= my and xz.distance_squared_to(c) <= r * r:
			return true
	return false


func _matching_box(pt: Vector3) -> Dictionary:
	if _in_protected_spot(pt):
		return {}
	for b in _boxes:
		if pt.y < float(b["min_y"]) or pt.y > float(b["max_y"]):
			continue
		var bx0 := float(b["rmin_x"]) if pt.y >= float(b["roof_min_y"]) else float(b["min_x"])
		var bx1 := float(b["rmax_x"]) if pt.y >= float(b["roof_min_y"]) else float(b["max_x"])
		var bz0 := float(b["rmin_z"]) if pt.y >= float(b["roof_min_y"]) else float(b["min_z"])
		var bz1 := float(b["rmax_z"]) if pt.y >= float(b["roof_min_y"]) else float(b["max_z"])
		if pt.x >= bx0 and pt.x <= bx1 and pt.z >= bz0 and pt.z <= bz1:
			return b
	return {}


func _aabb_overlaps_box(wa: AABB) -> Dictionary:
	var c := wa.get_center()
	if _in_protected_spot(c):
		return {}
	for b in _boxes:
		var use_roof := c.y >= float(b["roof_min_y"]) or wa.position.y >= float(b["roof_min_y"])
		var bx0 := float(b["rmin_x"]) if use_roof else float(b["min_x"])
		var bx1 := float(b["rmax_x"]) if use_roof else float(b["max_x"])
		var bz0 := float(b["rmin_z"]) if use_roof else float(b["min_z"])
		var bz1 := float(b["rmax_z"]) if use_roof else float(b["max_z"])
		if wa.end.x < bx0 or wa.position.x > bx1:
			continue
		if wa.end.z < bz0 or wa.position.z > bz1:
			continue
		if wa.end.y < float(b["min_y"]) or wa.position.y > float(b["max_y"]):
			continue
		# Reject giant terrain/far chunks overlapping slightly into edge
		if wa.size.x > 26.0 or wa.size.z > 26.0 or wa.size.y > 28.0:
			continue
		# Center must be inside or very near the building box (prevent trimming neighbor B02/B13/B11/B03/H12)
		if c.x >= bx0 - 0.5 and c.x <= bx1 + 0.5 and c.z >= bz0 - 0.5 and c.z <= bz1 + 0.5:
			return b
	return {}


func _strip_subtree_sync(root_ref: Variant) -> void:
	var raw: Variant = (root_ref as WeakRef).get_ref() if root_ref is WeakRef else root_ref
	if not is_instance_valid(raw):
		return
	var root := raw as Node
	if root == null or not root.is_inside_tree():
		return
	var stack: Array = [root]
	while not stack.is_empty():
		var cur := stack.pop_back() as Node
		if cur == null or not is_instance_valid(cur):
			continue
		if _should_skip_node(cur):
			continue
		_process_leaf_node(cur)
		for ch in cur.get_children():
			if not _should_skip_node(ch):
				stack.append(ch)


func _process_leaf_node(node: Node) -> void:
	if node is MeshInstance3D:
		_strip_mi(node as MeshInstance3D)
	elif node is MultiMeshInstance3D:
		_strip_mmi(node as MultiMeshInstance3D)
	elif node is CollisionShape3D:
		_strip_collider(node as CollisionShape3D)
	elif node is Label3D:
		_strip_label(node as Label3D)
	elif node is OmniLight3D:
		_strip_light(node as OmniLight3D)
	elif node is Area3D:
		_strip_area(node as Area3D)


func _world_aabb(xf: Transform3D, local_aabb: AABB) -> AABB:
	if local_aabb.size == Vector3.ZERO:
		return AABB(xf.origin, Vector3.ZERO)
	var b := xf.basis
	var c := xf * local_aabb.get_center()
	var hs := local_aabb.size * 0.5
	var ext := Vector3(
		absf(b.x.x) * hs.x + absf(b.y.x) * hs.y + absf(b.z.x) * hs.z,
		absf(b.x.y) * hs.x + absf(b.y.y) * hs.y + absf(b.z.y) * hs.z,
		absf(b.x.z) * hs.x + absf(b.y.z) * hs.y + absf(b.z.z) * hs.z
	)
	return AABB(c - ext, ext * 2.0)


func _strip_mi(mi: MeshInstance3D) -> void:
	if not mi.visible or mi.mesh == null or mi.has_meta("demo_mesh_done"):
		return
	var wa := _world_aabb(mi.global_transform, mi.get_aabb())
	if mi.mesh is QuadMesh and maxf(wa.size.x, wa.size.z) > 12.0:
		return
	if wa.size.x > 26.0 or wa.size.z > 26.0 or wa.size.y > 28.0:
		return
	var box := _aabb_overlaps_box(wa)
	if box.is_empty():
		return
	# Protect thin sub-floor terrain skirts below floor_y - 0.55 if wide
	if wa.end.y <= float(box["fy"]) - 0.50:
		return
	mi.visible = false
	mi.set_meta("ho_mesh_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	mi.set_meta("demo_mesh_done", true)
	stripped_meshes += 1


func _strip_mmi(mmi: MultiMeshInstance3D) -> void:
	if not mmi.visible or mmi.multimesh == null or mmi.has_meta("demo_mmi_done"):
		return
	var mm := mmi.multimesh
	if mm.instance_count <= 0 or mm.mesh == null or mm.mesh is QuadMesh or mm.mesh is TextMesh:
		mmi.set_meta("demo_mmi_done", true)
		return
	var local_aabb := mm.custom_aabb if mm.custom_aabb.size != Vector3.ZERO else mmi.get_aabb()
	var wa := _world_aabb(mmi.global_transform, local_aabb)
	var hits_any := false
	for b in _boxes:
		if wa.end.x >= float(b["rmin_x"]) and wa.position.x <= float(b["rmax_x"]) and wa.end.z >= float(b["rmin_z"]) and wa.position.z <= float(b["rmax_z"]):
			if wa.end.y >= float(b["min_y"]) and wa.position.y <= float(b["max_y"]):
				hits_any = true
				break
	if not hits_any:
		mmi.set_meta("demo_mmi_done", true)
		return
	var allow_gpu := not SiteClear.is_headless_renderer()
	var buf := SiteClear.get_valid_buffer(mm, allow_gpu)
	var mesh_center := mm.mesh.get_aabb().get_center() if mm.mesh != null else Vector3.ZERO
	var n := mm.instance_count
	var xf := mmi.global_transform
	if buf.is_empty():
		# Fallback: in headless mode dynamically-split MMIs still allow per-instance CPU transforms
		if not allow_gpu and n <= 2048:
			var kept_cpu := PackedInt32Array()
			var removed_cpu := 0
			for i in range(n):
				var ixf := mm.get_instance_transform(i)
				var wp := xf * ixf.origin
				var wc := xf * (ixf * mesh_center)
				if not _matching_box(wp).is_empty() or not _matching_box(wc).is_empty():
					removed_cpu += 1
				else:
					kept_cpu.append(i)
			if removed_cpu > 0:
				SiteClear.apply_mmi_edits(mmi, kept_cpu, {}, false, local_aabb)
				stripped_mmi_instances += removed_cpu
			mmi.set_meta("demo_mmi_done", true)
			return
		var whole_b := _aabb_overlaps_box(wa)
		if not whole_b.is_empty():
			var empty_mm := MultiMesh.new()
			empty_mm.transform_format = mm.transform_format
			empty_mm.use_colors = mm.use_colors
			empty_mm.use_custom_data = mm.use_custom_data
			empty_mm.mesh = mm.mesh
			empty_mm.instance_count = 0
			mmi.multimesh = empty_mm
			mmi.visible = false
			mmi.set_meta("ho_mmi_done", true)
			mmi.set_meta("b3_split_done", true)
			mmi.set_meta("b4_done", true)
			mmi.set_meta("demo_mmi_done", true)
			stripped_mmi_instances += maxi(1, mm.instance_count)
		return
	if not mm.has_meta("_renewal_cpu_buffer"):
		mm.set_meta("_renewal_cpu_buffer", buf)
	var stride := SiteClear.instance_stride(mm)
	var kept := PackedInt32Array()
	var removed := 0
	for i in range(n):
		var off := i * stride
		var org := Vector3(buf[off + 3], buf[off + 7], buf[off + 11])
		var wp := xf * org
		var b := _matching_box(wp)
		if b.is_empty() and mesh_center != Vector3.ZERO:
			var ixf := SiteClear.read_buffer_transform(buf, off)
			b = _matching_box(xf * (ixf * mesh_center))
		if not b.is_empty():
			removed += 1
		else:
			kept.append(i)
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
			mmi.set_meta("ho_mmi_done", true)
			mmi.set_meta("b3_split_done", true)
			mmi.set_meta("b4_done", true)
		else:
			SiteClear.apply_mmi_edits(mmi, kept, {}, allow_gpu, local_aabb)
		stripped_mmi_instances += removed
	mmi.set_meta("demo_mmi_done", true)


func _shape_local_aabb(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var s := (shape as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if shape is SphereShape3D:
		var r := (shape as SphereShape3D).radius
		return AABB(Vector3(-r, -r, -r), Vector3(r * 2.0, r * 2.0, r * 2.0))
	if shape is CapsuleShape3D:
		var cap := shape as CapsuleShape3D
		return AABB(Vector3(-cap.radius, -cap.height * 0.5, -cap.radius), Vector3(cap.radius * 2.0, cap.height, cap.radius * 2.0))
	if shape is CylinderShape3D:
		var cyl := shape as CylinderShape3D
		return AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	if shape is ConvexPolygonShape3D:
		var pts := (shape as ConvexPolygonShape3D).points
		if not pts.is_empty():
			var aabb := AABB(pts[0], Vector3.ZERO)
			for pt in pts:
				aabb = aabb.expand(pt)
			return aabb
	if shape is ConcavePolygonShape3D:
		var faces := (shape as ConcavePolygonShape3D).get_faces()
		if not faces.is_empty():
			var aabb := AABB(faces[0], Vector3.ZERO)
			for pt in faces:
				aabb = aabb.expand(pt)
			return aabb
	return AABB()


func _has_terrain_or_road_ancestor(node: Node) -> bool:
	var cur := node
	for _d in range(5):
		if cur == null:
			break
		var low := str(cur.name).to_lower()
		for tok in ["terrain", "strata", "road", "ground", "water", "river", "ocean", "shore", "sitefix", "bridge"]:
			if low.contains(tok):
				return true
		cur = cur.get_parent()
	return false


func _strip_collider(cs: CollisionShape3D) -> void:
	if cs.disabled or cs.shape == null or cs.has_meta("demo_col_done"):
		return
	var p := cs.get_parent()
	if not (p is StaticBody3D or p is AnimatableBody3D):
		return
	if _has_terrain_or_road_ancestor(cs):
		cs.set_meta("demo_col_done", true)
		return
	var local_aabb := _shape_local_aabb(cs.shape)
	if local_aabb.size == Vector3.ZERO:
		return
	var wa := _world_aabb(cs.global_transform, local_aabb)
	if wa.size.x > 22.0 or wa.size.z > 22.0 or wa.size.y > 28.0:
		return
	var box := _aabb_overlaps_box(wa)
	if box.is_empty():
		return
	# Never strip terrain slabs strictly below the -0.30m pad
	if wa.end.y <= float(box["fy"]) - 0.55:
		return
	cs.disabled = true
	cs.set_meta("ho_col_done", true)
	cs.set_meta("demo_col_done", true)
	disabled_colliders += 1


func _strip_label(lbl: Label3D) -> void:
	if not lbl.visible or lbl.has_meta("demo_lbl_done"):
		return
	var txt := lbl.text.strip_edges()
	for tok in PROTECTED_LABEL_TOKENS:
		if txt.contains(tok):
			lbl.set_meta("demo_lbl_done", true)
			return
	var wp := lbl.global_position
	if _in_protected_spot(wp):
		lbl.set_meta("demo_lbl_done", true)
		return
	var hit := false
	for dname in DEMOLISHED_LABELS:
		if txt == dname or txt.begins_with(dname):
			hit = true
			break
	if not hit:
		for b in _boxes:
			var cx := float(b["cx"])
			var cz := float(b["cz"])
			var fy := float(b["fy"])
			var hw := float(b["w"]) * 0.5
			var hd := float(b["d"]) * 0.5
			# Strictly interior labels, or elevated facade signs (y >= fy + 2.0) slightly overhanging doorway
			var in_strict := absf(wp.x - cx) < maxf(1.0, hw - 0.4) and absf(wp.z - cz) < maxf(1.0, hd - 0.4) and wp.y >= fy - 0.5 and wp.y <= fy + 22.0
			var in_facade := absf(wp.x - cx) < maxf(1.0, hw - 0.2) and absf(wp.z - cz) <= hd + 0.6 and wp.y >= fy + 2.0 and wp.y <= fy + 18.0
			if in_strict or in_facade:
				hit = true
				break
	if hit:
		lbl.visible = false
		lbl.set_meta("demo_lbl_done", true)
		hidden_labels += 1


func _strip_light(lgt: OmniLight3D) -> void:
	if lgt.has_meta("demolished_light"):
		return
	var b := _matching_box(lgt.global_position)
	if b.is_empty():
		return
	lgt.visible = false
	lgt.light_energy = 0.0
	lgt.set_meta("demolished_light", true)
	hidden_lights += 1


func _strip_area(area: Area3D) -> void:
	if area.has_meta("demo_area_done"):
		return
	var wp := area.global_position
	for b in _boxes:
		var cx := float(b["cx"])
		var cz := float(b["cz"])
		var fy := float(b["fy"])
		var hw := float(b["w"]) * 0.5
		var hd := float(b["d"]) * 0.5
		if absf(wp.x - cx) < maxf(1.0, hw - 0.35) and absf(wp.z - cz) < maxf(1.0, hd - 0.35) and wp.y >= fy - 0.8 and wp.y <= fy + 20.0:
			area.monitoring = false
			area.monitorable = false
			area.set_meta("demo_area_done", true)
			return


# ==============================================================================
# Pocket-Park Landscaping (Flush Plinths, Smooth Road Ramps, Flowerbeds & Benches)
# ==============================================================================

func _height_at(x: float, z: float) -> float:
	if layer != null and layer.get("world") != null and layer.world.has_method("height_at"):
		return float(layer.world.call("height_at", x, z))
	return 0.0


func _add_col_box(center: Vector3, sz: Vector3) -> void:
	if _parks_body == null:
		return
	var sh := BoxShape3D.new()
	sh.size = sz
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = center
	cs.set_meta("ho_col_done", true)
	cs.set_meta("demo_col_done", true)
	_parks_body.add_child(cs)


func _add_col_ramp(a: Vector3, b: Vector3, width: float, thick: float = 0.24) -> void:
	if _parks_body == null:
		return
	var delta := b - a
	var len3 := delta.length()
	if len3 < 0.05:
		return
	var dir := delta / len3
	var right := Vector3.UP.cross(dir).normalized()
	if right.length_squared() < 1e-4:
		right = Vector3.RIGHT
	var up := dir.cross(right).normalized()
	var basis := Basis(right, up, dir)
	var mid := (a + b) * 0.5 - up * (thick * 0.5)
	var sh := BoxShape3D.new()
	sh.size = Vector3(width, thick, len3 + 0.12)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = Transform3D(basis, mid)
	cs.set_meta("ho_col_done", true)
	cs.set_meta("demo_col_done", true)
	_parks_body.add_child(cs)


func _build_pocket_parks() -> void:
	_parks_built = true
	_parks_body = StaticBody3D.new()
	_parks_body.name = "PocketParksBody"
	_parks_body.collision_layer = 1
	_parks_body.collision_mask = 0
	add_child(_parks_body)

	var mats := {
		"stone": MCTex.get_cached_arch_mat("pp_stone", {
			"tex": "block/stone_bricks.png", "tint": Color(0.86, 0.87, 0.89), "scale": 1.2, "rough": 0.84, "space_mode": 2.0,
		}),
		"paver": MCTex.get_cached_arch_mat("pp_paver", {
			"tex": "block/polished_andesite.png", "tint": Color(0.90, 0.89, 0.86), "scale": 1.35, "rough": 0.74, "space_mode": 2.0,
		}),
		"turf": MCTex.get_cached_arch_mat("pp_turf", {
			"tex": "block/moss_block.png", "tint": Color(0.44, 0.72, 0.34), "scale": 1.15, "rough": 0.92, "space_mode": 2.0,
		}),
		"wood": MCTex.get_cached_arch_mat("pp_wood", {
			"tex": "block/spruce_planks.png", "tint": Color(0.84, 0.68, 0.50), "scale": 1.35, "rough": 0.78, "space_mode": 2.0,
		}),
		"shrub": MCTex.get_cached_foliage_mat("pp_shrub", {
			"tex": "block/flowering_azalea_leaves.png", "tint": Color(0.92, 0.96, 0.90), "scale": 1.1, "rough": 0.86, "space_mode": 2.0,
		}),
		"blossom": MCTex.get_cached_foliage_mat("pp_blossom", {
			"tex": "block/cherry_leaves.png", "tint": Color(0.98, 0.82, 0.88), "scale": 1.1, "rough": 0.84, "space_mode": 2.0,
		}),
		"lantern": MCTex.get_cached_arch_mat("pp_lantern", {
			"tex": "block/lantern.png", "tint": Color(1.0, 0.95, 0.78), "scale": 1.0, "rough": 0.40,
			"emit": 0.55, "emit_night": 1.25, "nocull": true,
		}),
	}

	for sp in DEMOLITION_SPECS:
		var id := str(sp["id"])
		var cx := float(sp["cx"])
		var fy := float(sp["fy"])
		var cz := float(sp["cz"])
		if cx >= -215.0 and cx <= -55.0 and cz >= 156.0 and cz <= 325.0:
			continue # Skip building pocket parks inside V7 Ancient Bazaar West Land expansion
		var mb := MeshLib.new()
		var w := float(sp["w"])
		var d := float(sp["d"])
		var yaw := float(sp["yaw"])

		# Leave tight margin around neighbors (B02, B13, B11, B03, H12, Z03)
		var pw := maxf(6.6, w - 0.9)
		var pd := maxf(6.8, d - 0.9)
		if id == "LISTENING_WEST":
			# Keep clear of Z03 stamp (-120.5, 212.4) & bike rack (-120.0, 214.2) on SW edge
			pw = 7.4
			pd = 7.8
			cx += 0.45
			cz -= 0.40

		# 1. Flush walkable stone-curbed base plinth (top at floor_y, eliminating the -0.30m pit)
		var plinth_h := 1.20
		mb.begin("stone")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(cx, fy - plinth_h * 0.5 - 0.02, cz)), Vector3(pw, plinth_h, pd), 0.7)
		_add_col_box(Vector3(cx, fy - plinth_h * 0.5, cz), Vector3(pw, plinth_h, pd))

		# 2. Lush pocket lawn turf inlay + central stone plaza strip
		var walk_w := minf(3.6, pw * 0.44)
		mb.begin("turf")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(cx, fy + 0.004, cz)), Vector3(pw - 0.55, 0.03, pd - 0.55), 0.85)
		mb.begin("paver")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(cx, fy + 0.015, cz)), Vector3(walk_w, 0.04, pd - 0.15), 0.75)
		# Central circular/square stone resting patio
		var patio_sz := minf(pw - 1.4, pd - 1.8) * 0.62
		mb.box(Transform3D(Basis.IDENTITY, Vector3(cx, fy + 0.018, cz)), Vector3(patio_sz, 0.045, patio_sz * 0.75), 0.75)

		# 3. Sloped road-entry ramp(s) meeting local street/terrain height smoothly
		var dir_sgn := 1.0 if absf(yaw) < 1.0 else -1.0
		var edge_z := cz + dir_sgn * (pd * 0.5)
		var ramp_end_z := edge_z + dir_sgn * 1.8
		var target_h := clampf(_height_at(cx, ramp_end_z) + 0.03, fy - 0.55, fy + 0.20)
		var r_a := Vector3(cx, fy + 0.01, edge_z - dir_sgn * 0.1)
		var r_b := Vector3(cx, target_h, ramp_end_z)
		mb.begin("paver")
		mb.beam(r_a - Vector3(0, 0.12, 0), r_b - Vector3(0, 0.12, 0), walk_w * 0.45, Vector3.UP, 0.75)
		_add_col_ramp(r_a, r_b, walk_w * 0.92, 0.24)

		if id == "BAKERY":
			# Connect north side cleanly to SiteFixes street-step threshold ramp (z=217.4)
			var n_edge := cz - pd * 0.5
			var n_end := n_edge - 1.6
			var nh := clampf(_height_at(cx, n_end) + 0.03, fy - 0.55, fy + 0.15)
			mb.begin("paver")
			mb.beam(Vector3(cx, fy - 0.11, n_edge + 0.1), Vector3(cx, nh - 0.12, n_end), walk_w * 0.42, Vector3.UP, 0.75)
			_add_col_ramp(Vector3(cx, fy + 0.01, n_edge + 0.1), Vector3(cx, nh, n_end), walk_w * 0.88, 0.24)
		elif id == "AZURE_VIEW":
			# Extend south overlook walk seamlessly into AzureCliffPromenade (z = -23.0)
			var s_edge := cz + pd * 0.5
			var prom_end := Vector3(193.0, 29.2, -22.8)
			mb.begin("paver")
			mb.beam(Vector3(cx, fy - 0.10, s_edge - 0.1), prom_end - Vector3(0, 0.12, 0), 1.65, Vector3.UP, 0.75)
			_add_col_ramp(Vector3(cx, fy + 0.01, s_edge - 0.1), prom_end, 3.3, 0.24)

		# 4. Raised planter borders + low decorative flower shrubs (non-blocking)
		var side_x_off := maxf(walk_w * 0.5 + 1.15, pw * 0.5 - 1.25)
		for sx in [-1.0, 1.0]:
			var px := cx + float(sx) * side_x_off
			var box_w := maxf(1.2, (pw - walk_w) * 0.5 - 0.85)
			var box_d := maxf(2.0, pd * 0.52)
			if box_w >= 1.1:
				mb.begin("wood")
				mb.box(Transform3D(Basis.IDENTITY, Vector3(px, fy + 0.14, cz)), Vector3(box_w, 0.24, box_d), 1.0)
				_add_col_box(Vector3(px, fy + 0.20, cz), Vector3(box_w, 0.40, box_d))
				# Low ornamental flowering shrubs (no tall colliders)
				var shrub_mat := "blossom" if (int(absf(cx + cz)) % 2 == 0 or id == "THEME_BLOSSOM") else "shrub"
				mb.begin(shrub_mat)
				var cnt := 2 if box_d < 4.5 else 3
				for si in range(cnt):
					var fz := cz + (float(si) - float(cnt - 1) * 0.5) * (box_d * 0.34)
					var sz_h := 0.42 + 0.14 * float(si % 2)
					mb.box(Transform3D(Basis.IDENTITY, Vector3(px, fy + 0.26 + sz_h * 0.5, fz)), Vector3(box_w * 0.72, sz_h, box_w * 0.72), 1.0)

		# 5. Resting spruce park bench + corner garden lantern
		var bench_x := cx - walk_w * 0.5 - 0.65
		var bench_z := cz - dir_sgn * (pd * 0.28)
		mb.begin("wood")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(bench_x, fy + 0.44, bench_z)), Vector3(0.58, 0.10, 1.75), 1.0)
		mb.box(Transform3D(Basis.IDENTITY, Vector3(bench_x - 0.24, fy + 0.72, bench_z)), Vector3(0.10, 0.48, 1.75), 1.0)
		mb.begin("stone")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(bench_x, fy + 0.22, bench_z - 0.68)), Vector3(0.48, 0.40, 0.18), 0.9)
		mb.box(Transform3D(Basis.IDENTITY, Vector3(bench_x, fy + 0.22, bench_z + 0.68)), Vector3(0.48, 0.40, 0.18), 0.9)
		_add_col_box(Vector3(bench_x, fy + 0.26, bench_z), Vector3(0.62, 0.48, 1.8))

		# Garden lantern post near entry (with post collider)
		var lx := cx + walk_w * 0.5 + 0.42
		var lz := edge_z - dir_sgn * 0.75
		mb.begin("stone")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(lx, fy + 0.55, lz)), Vector3(0.24, 1.10, 0.24), 0.9)
		mb.begin("lantern")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(lx, fy + 1.24, lz)), Vector3(0.30, 0.34, 0.30), 1.0)
		_add_col_box(Vector3(lx, fy + 0.68, lz), Vector3(0.32, 1.36, 0.32))

		# 6. THEME_BLOSSOM 8.1m south cliff safety balustrade
		if id == "THEME_BLOSSOM":
			var rail_z := cz + pd * 0.5 - 0.18
			mb.begin("stone")
			for pi in range(5):
				var rx := lerpf(cx - pw * 0.46, cx + pw * 0.46, float(pi) / 4.0)
				mb.box(Transform3D(Basis.IDENTITY, Vector3(rx, fy + 0.50, rail_z)), Vector3(0.28, 1.00, 0.28), 0.9)
			mb.begin("wood")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(cx, fy + 0.92, rail_z)), Vector3(pw * 0.94, 0.10, 0.14), 1.0)
			mb.box(Transform3D(Basis.IDENTITY, Vector3(cx, fy + 0.52, rail_z)), Vector3(pw * 0.94, 0.08, 0.10), 1.0)
			_add_col_box(Vector3(cx, fy + 0.50, rail_z), Vector3(pw * 0.96, 1.05, 0.32))

		var mesh := mb.build(mats)
		if mesh != null and mesh.get_surface_count() > 0:
			var pmi := MeshInstance3D.new()
			pmi.name = "PocketPark_%s" % id
			pmi.mesh = mesh
			pmi.visibility_range_end = 0.0
			pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			pmi.set_meta("ho_mesh_done", true)
			pmi.set_meta("b3_mi_done", true)
			pmi.set_meta("b4_done", true)
			add_child(pmi)
