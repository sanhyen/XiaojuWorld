extends Node3D
## Architectural differentiation rebuild for the two small bay islands:
##   1. 星海珊瑚岛 — 珊瑚湾迎宾茶居、白沙椰影海滨居所(住房)、东岬观潮双层海墅(复式住房)
##   2. 星夜萤火森屿 (center=(-60, 490)) — 「北欧三角木屋与森林观星屋 · 一屋一造型」
##      FOREST_LODGE, FOREST_OBSERVATORY, TREEHOUSE_1..4
##
## 复用两套材质批次，在独立增量节点下挂几何和碰撞。
## 保留萤火森屿原有栈道，对珊瑚岛旧屋进行完整退役。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const SiteClear = preload("res://scripts/renewal/site_clear.gd")

const LAYER_STRUCTURAL := 1
const LAYER_CAMERA_IGNORE := 2

const WATCH_NEAR_CELLS := [
	"Cell_1_4",
	"Cell_1_5",
	"Cell_2_4",
	"Cell_2_5",
	"Cell_3_4",
	"Cell_3_5",
	"Cell_-1_4",
	"Cell_-1_5",
	"Cell_0_4",
	"Cell_0_5",
]
const WATCH_FAR_CELLS := [
	"Far_1_4",
	"Far_1_5",
	"Far_2_4",
	"Far_2_5",
	"Far_3_4",
	"Far_3_5",
	"Far_-1_4",
	"Far_-1_5",
	"Far_0_4",
	"Far_0_5",
]
const _WATCH_NEAR_SN := {
	&"Cell_1_4": true,
	&"Cell_1_5": true,
	&"Cell_2_4": true,
	&"Cell_2_5": true,
	&"Cell_3_4": true,
	&"Cell_3_5": true,
	&"Cell_-1_4": true,
	&"Cell_-1_5": true,
	&"Cell_0_4": true,
	&"Cell_0_5": true,
}
const _WATCH_FAR_SN := {
	&"Far_1_4": true,
	&"Far_1_5": true,
	&"Far_2_4": true,
	&"Far_2_5": true,
	&"Far_3_4": true,
	&"Far_3_5": true,
	&"Far_-1_4": true,
	&"Far_-1_5": true,
	&"Far_0_4": true,
	&"Far_0_5": true,
}

# Authoritative building centers & floor elevations (world Y, verified from creative_places110.json)
const LEGACY_CORAL_LOBBY := Vector3(263.5, -0.7, 421.0)
const LEGACY_CORAL_VILLAS := [
	Vector3(276.0, -0.8, 426.0), # VILLA_0
	Vector3(280.0, -0.8, 441.0), # VILLA_1
	Vector3(280.0, -0.8, 456.0), # VILLA_2
	Vector3(276.0, -0.8, 471.0), # VILLA_3
]
const CORAL_VILLAS := [
	{
		"id": "CORAL_WELCOME", "name": "珊瑚湾迎宾茶居", "center": Vector3(250.0, 1.85, 424.0),
		"size": Vector2(17.0, 13.0), "outward": Vector3.BACK,
		"door": Vector3(250.0, 1.85, 430.5), "approach": Vector3(250.0, 0.90, 436.2),
		"interior": Vector3(250.0, 1.85, 426.2), "roof_probe": Vector3(250.0, 1.85, 424.0),
		"clear_height": 5.35, "door_width": 3.85, "door_height": 4.10,
	},
	{
		"id": "CORAL_SANDS", "name": "白沙椰影海滨居所", "center": Vector3(193.0, 1.85, 471.0),
		"size": Vector2(17.0, 13.0), "outward": Vector3.RIGHT,
		"door": Vector3(201.5, 1.85, 471.0), "approach": Vector3(207.0, 0.92, 471.0),
		"interior": Vector3(197.0, 1.85, 471.0), "roof_probe": Vector3(193.0, 1.85, 471.0),
		"clear_height": 5.30, "door_width": 3.85, "door_height": 4.10,
	},
	{
		"id": "CORAL_TIDE", "name": "东岬观潮双层海墅", "center": Vector3(252.0, 1.90, 470.0),
		"size": Vector2(16.5, 16.0), "outward": Vector3.LEFT,
		"door": Vector3(243.75, 1.90, 470.0), "approach": Vector3(237.2, 0.90, 470.0),
		"interior": Vector3(247.8, 1.90, 470.0), "roof_probe": Vector3(252.0, 7.20, 470.0),
		"clear_height": 5.00, "door_width": 3.85, "door_height": 4.05,
		"upper_landing": Vector3(246.2, 7.20, 467.8),
		"upper_access": [
			Vector3(246.0, 1.90, 463.50),
			Vector3(258.45, 4.55, 463.50),
			Vector3(258.45, 4.55, 466.45),
			Vector3(246.6, 7.20, 466.45),
			Vector3(246.2, 7.20, 467.80),
		],
	},
]

const FOREST_LODGE := Vector3(-75.0, 1.4, 471.0)
const FOREST_OBSERVATORY := Vector3(-59.0, 4.1, 516.0)
const FOREST_TREEHOUSES := [
	Vector3(-44.0, 6.8, 480.0), # TREEHOUSE_1
	Vector3(-21.0, 8.8, 481.0), # TREEHOUSE_2
	Vector3(-39.0, 7.6, 501.0), # TREEHOUSE_3
	Vector3(-17.0, 8.6, 501.0), # TREEHOUSE_4
]

var layer: Node
var restyle_enabled := not ("--restyle=0" in OS.get_cmdline_user_args())
var _built := false
var _scan_in := 0.25

var _coral_opaque_mi: MeshInstance3D
var _coral_glass_mi: MeshInstance3D
var _forest_opaque_mi: MeshInstance3D
var _forest_glass_mi: MeshInstance3D

var _coral_struct_body: StaticBody3D
var _coral_decor_body: StaticBody3D
var _forest_struct_body: StaticBody3D
var _forest_decor_body: StaticBody3D

var hidden_instances := 0
var hidden_meshes := 0
var hidden_labels := 0
var cleared_shapes := 0
var _coral_seawalk_segs: Array[Dictionary] = []


func setup(owner_layer: Node) -> void:
	layer = owner_layer
	name = "IslandArchRebuild"
	_tag_node(self)
	_cache_coral_seawalk_segs()
	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		disp.call("register_handler", 0, "island_arch_cells", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(), true, true, false)
	elif is_inside_tree():
		var tree := get_tree()
		if tree != null and not tree.node_added.is_connected(_on_node_added):
			tree.node_added.connect(_on_node_added)


func _on_dispatch_cell(cell: Node, info: Dictionary) -> void:
	if not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	var is_roofs := bool(info.get("is_roofs", false))
	var is_far := bool(info.get("is_far", false))
	if is_roofs or _WATCH_FAR_SN.has(cell.name):
		strip_cell(cell, true)
	elif not is_far and _WATCH_NEAR_SN.has(cell.name):
		strip_cell(cell, false)


func _enter_tree() -> void:
	if layer != null and layer.get("stream_dispatcher") != null:
		return
	var tree := get_tree()
	if tree != null and not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)


func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null and tree.node_added.is_connected(_on_node_added):
		tree.node_added.disconnect(_on_node_added)


func _tag_node(n: Node) -> void:
	if n == null:
		return
	if not n.is_in_group("island_arch_rebuild"):
		n.add_to_group("island_arch_rebuild")
	n.set_meta("island_arch_rebuild", true)
	n.set_meta("b3_mi_done", true)
	n.set_meta("b4_done", true)
	n.set_meta("_batch2_sky_done", true)


func build() -> void:
	if _built:
		return
	_built = true

	_coral_struct_body = _make_body("CoralBodyStructural", LAYER_STRUCTURAL)
	_coral_decor_body = _make_body("CoralBodyDecorCameraIgnore", LAYER_CAMERA_IGNORE)
	_forest_struct_body = _make_body("ForestBodyStructural", LAYER_STRUCTURAL)
	_forest_decor_body = _make_body("ForestBodyDecorCameraIgnore", LAYER_CAMERA_IGNORE)

	var coral_mats := _create_coral_materials()
	var ml_coral_op := MeshLib.new()
	var ml_coral_gl := MeshLib.new()
	for villa: Dictionary in CORAL_VILLAS:
		_build_coral_villa(ml_coral_op, ml_coral_gl, villa)

	_coral_opaque_mi = _commit_mesh_node("CoralRebuildOpaque", ml_coral_op, coral_mats, true)
	_coral_glass_mi = _commit_mesh_node("CoralRebuildGlass", ml_coral_gl, coral_mats, false)

	var forest_mats := _create_forest_materials()
	var ml_forest_op := MeshLib.new()
	var ml_forest_gl := MeshLib.new()
	_build_forest_lodge(ml_forest_op, ml_forest_gl, FOREST_LODGE)
	_build_forest_observatory(ml_forest_op, ml_forest_gl, FOREST_OBSERVATORY)
	_build_treehouse_1_aframe(ml_forest_op, ml_forest_gl, FOREST_TREEHOUSES[0])
	_build_treehouse_2_bubble(ml_forest_op, ml_forest_gl, FOREST_TREEHOUSES[1])
	_build_treehouse_3_shed(ml_forest_op, ml_forest_gl, FOREST_TREEHOUSES[2])
	_build_treehouse_4_lookout(ml_forest_op, ml_forest_gl, FOREST_TREEHOUSES[3])

	_forest_opaque_mi = _commit_mesh_node("ForestRebuildOpaque", ml_forest_op, forest_mats, true)
	_forest_glass_mi = _commit_mesh_node("ForestRebuildGlass", ml_forest_gl, forest_mats, false)

	_sync_cells()
	_retire_coral_interactions()


static func get_static_coral_villas() -> Array:
	return CORAL_VILLAS.duplicate(true)


func get_coral_villas() -> Array:
	return CORAL_VILLAS.duplicate(true)


func _make_body(body_name: String, col_layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = col_layer
	body.collision_mask = 0
	_tag_node(body)
	add_child(body)
	return body


func _commit_mesh_node(mi_name: String, ml: RefCounted, mats: Dictionary, cast_shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = mi_name
	mi.mesh = ml.build(mats)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tag_node(mi)
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	_scan_in -= delta
	if _scan_in <= 0.0:
		_scan_in = 3.0
		_sync_cells()


# ==============================================================================
# LEGACY SHELL STRIPPING (Pre-restyle + Dynamic Streamed Cells)
# ==============================================================================

func strip_islands_before_restyle() -> Dictionary:
	var stats := {"hidden_mi": 0, "hidden_lbl": 0, "removed_inst": 0, "disabled_col": 0}
	var stream: Node = _get_stream()
	if stream == null:
		return stats
	for cname in WATCH_NEAR_CELLS:
		var cell := stream.get_node_or_null(cname)
		if cell != null and cell.get_child_count() > 0:
			_merge_stats(stats, strip_cell(cell, false))
	var dw := stream.get_node_or_null("DistantWorld")
	if dw != null:
		for ch in dw.get_children():
			var nm := String(ch.name)
			if nm in WATCH_FAR_CELLS or nm.begins_with("FarRealRoofsAndDecks"):
				if ch.get_child_count() > 0 or ch is MeshInstance3D or ch is MultiMeshInstance3D:
					_merge_stats(stats, strip_cell(ch, true))
	return stats


func _sync_cells() -> void:
	var stream: Node = _get_stream()
	if stream == null:
		return
	for cname in WATCH_NEAR_CELLS:
		var cell := stream.get_node_or_null(cname)
		if cell != null and cell.get_child_count() > 0:
			strip_cell(cell, false)
	var dw := stream.get_node_or_null("DistantWorld")
	if dw != null:
		for ch in dw.get_children():
			var nm := String(ch.name)
			if nm in WATCH_FAR_CELLS or nm.begins_with("FarRealRoofsAndDecks"):
				if ch.get_child_count() > 0 or ch is MeshInstance3D or ch is MultiMeshInstance3D:
					strip_cell(ch, true)


func _on_node_added(node: Node) -> void:
	if not (node is Node3D) or layer == null or not is_instance_valid(node):
		return
	var n_sn: StringName = node.name
	var parent: Node = node.get_parent()
	var p_sn: StringName = parent.name if parent != null else &""
	var is_near_cell: bool = _WATCH_NEAR_SN.has(n_sn)
	var is_far_cell: bool = _WATCH_FAR_SN.has(n_sn)
	var is_near_child: bool = _WATCH_NEAR_SN.has(p_sn)
	var is_far_child: bool = _WATCH_FAR_SN.has(p_sn)
	var is_far_roof_node: bool = false
	var is_far_roof_parent: bool = false
	if not (is_near_cell or is_far_cell or is_near_child or is_far_child):
		# Zero-alloc fast reject: FarRealRoofsAndDecks nodes only exist directly under DistantWorld.
		var gp: Node = parent.get_parent() if parent != null else null
		if p_sn == &"DistantWorld" and String(n_sn).begins_with("FarRealRoofsAndDecks"):
			is_far_roof_node = true
		elif gp != null and gp.name == &"DistantWorld" and String(p_sn).begins_with("FarRealRoofsAndDecks"):
			is_far_roof_parent = true
		else:
			return
	var stream: Node = _get_stream()
	if stream == null:
		return
	if node != stream and not stream.is_ancestor_of(node):
		return
	if is_near_cell:
		call_deferred("strip_cell", node, false)
		return
	if is_far_cell or is_far_roof_node:
		call_deferred("strip_cell", node, true)
		return
	if parent != null:
		if is_near_child:
			_strip_single_node(node, false, _cell_pass_tag(parent), {})
		elif is_far_child or is_far_roof_parent:
			_strip_single_node(node, true, _cell_pass_tag(parent), {})


func _get_stream() -> Node:
	if layer == null:
		return null
	var s: Variant = layer.get("stream")
	if s is Node and is_instance_valid(s):
		return s as Node
	return null


func _cell_pass_tag(cell: Node) -> String:
	if cell == null:
		return "raw"
	if cell.has_meta("b4_cell_done"):
		return "b4"
	if cell.has_meta("b3_cell_done"):
		return "b3"
	return "raw"


func _merge_stats(dst: Dictionary, src: Dictionary) -> void:
	for k in ["hidden_mi", "hidden_lbl", "removed_inst", "disabled_col"]:
		dst[k] = int(dst.get(k, 0)) + int(src.get(k, 0))


## Public cell-level stripping hook (also invoked by CoralLandscape._sync_cells before
## tagging coral_art_checked so neither script double-strips or misses legacy shells).
func strip_cell(cell: Node, is_far: bool = false) -> Dictionary:
	var stats := {"hidden_mi": 0, "hidden_lbl": 0, "removed_inst": 0, "disabled_col": 0}
	if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
		return stats
	if cell.is_in_group("island_arch_rebuild") or cell.has_meta("island_arch_rebuild"):
		return stats

	var pass_tag := _cell_pass_tag(cell)
	var stack: Array = [cell]
	while not stack.is_empty():
		var raw: Variant = stack.pop_back()
		if not is_instance_valid(raw):
			continue
		var n := raw as Node
		if n == null or not n.is_inside_tree():
			continue
		if n == self or n.is_in_group("island_arch_rebuild") or n.has_meta("island_arch_rebuild"):
			continue
		if n is CharacterBody3D or n is Area3D or n is Camera3D:
			continue
		_strip_single_node(n, is_far, pass_tag, stats)
		for ch in n.get_children():
			stack.append(ch)
	return stats


func _strip_single_node(n: Node, is_far: bool, pass_tag: String, stats: Dictionary) -> void:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	if n.is_in_group("island_arch_rebuild") or n.has_meta("island_arch_rebuild"):
		return
	var nlow := String(n.name).to_lower()
	if nlow.begins_with("terrain") or nlow.begins_with("farstrata") or nlow.contains("roadrebuild") or nlow.contains("sitefix") or nlow.contains("water"):
		return

	if n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		if str(mmi.get_meta("island_arch_clean_tag", "")) == pass_tag:
			return
		mmi.set_meta("island_arch_clean_tag", pass_tag)
		_strip_mmi(mmi, is_far, stats)
	elif n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if str(mi.get_meta("island_arch_clean_tag", "")) == pass_tag:
			return
		mi.set_meta("island_arch_clean_tag", pass_tag)
		_strip_mi(mi, is_far, stats)
	elif n is Label3D:
		var lbl := n as Label3D
		if str(lbl.get_meta("island_arch_clean_tag", "")) == pass_tag:
			return
		lbl.set_meta("island_arch_clean_tag", pass_tag)
		if lbl.visible and (_is_legacy_label_pos(lbl.global_position) or _has_old_coral_text(lbl)):
			lbl.visible = false
			hidden_labels += 1
			stats["hidden_lbl"] = int(stats.get("hidden_lbl", 0)) + 1
	elif not is_far and n is CollisionShape3D:
		var cs := n as CollisionShape3D
		if cs.has_meta("island_arch_col_checked"):
			return
		cs.set_meta("island_arch_col_checked", true)
		_strip_collider(cs, stats)


func _aabb_near_any_island_building(wa: AABB) -> bool:
	if wa.size.length_squared() < 0.0001:
		return true
	# Entire Coral Island zone across Cell_1_4/1_5/2_4/2_5/3_4/3_5: x in [165, 296], z in [405, 495]
	var near_coral := wa.end.x >= 165.0 and wa.position.x <= 296.0 and wa.end.z >= 405.0 and wa.position.z <= 495.0
	if near_coral:
		return true
	# Forest Island building zone: x in [-84, -9], z in [463, 524]
	return wa.end.x >= -84.0 and wa.position.x <= -9.0 and wa.end.z >= 463.0 and wa.position.z <= 524.0


func _strip_mi(mi: MeshInstance3D, is_far: bool, stats: Dictionary) -> void:
	if not mi.visible or mi.mesh == null:
		return
	var aabb := mi.get_aabb()
	var wa := mi.global_transform * aabb
	if not _aabb_near_any_island_building(wa):
		return
	var wsz := wa.size.abs()
	var gp := wa.get_center()
	var old_coral := _in_retired_coral_footprint(gp, wsz)
	if mi.mesh is QuadMesh and not old_coral:
		return
	# Never hide giant terrain / whole-island / whole-map meshes
	if not old_coral and (wsz.x > 22.0 or wsz.z > 22.0 or wsz.y > 16.0):
		return
	if _is_legacy_shell_piece(gp, wsz, Color.WHITE, false, String(mi.name), is_far):
		mi.visible = false
		mi.set_meta("b3_mi_done", true)
		mi.set_meta("b4_done", true)
		hidden_meshes += 1
		stats["hidden_mi"] = int(stats.get("hidden_mi", 0)) + 1


func _strip_mmi(mmi: MultiMeshInstance3D, is_far: bool, stats: Dictionary) -> void:
	var mm := mmi.multimesh
	if not mmi.visible or mm == null or mm.mesh == null or mm.instance_count <= 0:
		return
	var node_name := String(mmi.name)
	var low := node_name.to_lower()
	if low.contains("foliage") or low.contains("_b4_fol_") or low.contains("_b4_bark_") or low.contains("deferredfoliage"):
		return
	# Avoid GPU readbacks: only inspect MultiMeshes backed by CPU buffer or stream snapshots.
	if not mm.has_meta("_renewal_cpu_buffer") and not mm.resource_path.begins_with(SiteClear.STREAM_SCENES):
		return
	var local_aabb := mm.custom_aabb if mm.custom_aabb.size != Vector3.ZERO else mmi.get_aabb()
	var wa := mmi.global_transform * local_aabb
	if not _aabb_near_any_island_building(wa):
		return
	var buf := SiteClear.get_valid_buffer(mm, false)
	if buf.is_empty():
		return

	var mesh_aabb := mm.mesh.get_aabb()
	var mctr := mesh_aabb.get_center()
	var msz := mesh_aabb.size
	var gx := mmi.global_transform
	var use_col := mm.use_colors
	var ic := mm.instance_count
	var keep := PackedInt32Array()

	for i in range(ic):
		var lxf := SiteClear.get_instance_xf(mm, buf, i)
		var wxf := gx * lxf
		var wctr := wxf * mctr
		var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
		var wsz := Vector3(msz.x * sc.x, msz.y * sc.y, msz.z * sc.z)
		var col := SiteClear.get_instance_col(mm, buf, i) if use_col else Color.WHITE
		if ((not mm.mesh is QuadMesh and not mm.mesh is TextMesh) or _in_retired_coral_footprint(wctr, wsz)) \
				and _is_legacy_shell_piece(wctr, wsz, col, use_col, node_name, is_far):
			continue
		keep.append(i)

	var removed := ic - keep.size()
	if removed <= 0:
		return
	SiteClear.apply_mmi_edits(mmi, keep, {}, false, local_aabb)
	hidden_instances += removed
	stats["removed_inst"] = int(stats.get("removed_inst", 0)) + removed
	if keep.is_empty():
		mmi.visible = false
		mmi.set_meta("b3_split_done", true)
		mmi.set_meta("b4_done", true)


func _strip_collider(cs: CollisionShape3D, stats: Dictionary) -> void:
	if cs.disabled or cs.shape == null:
		return
	var parent := cs.get_parent()
	if not (parent is StaticBody3D or parent is AnimatableBody3D):
		return
	if parent is Area3D or parent is CharacterBody3D:
		return
	if layer != null and layer.is_ancestor_of(cs):
		return
	var pnorm := String(parent.name).to_lower()
	if pnorm.contains("islandarch") or pnorm.contains("coral") or pnorm.contains("terrain") or pnorm.contains("road") or pnorm.contains("sitefix") or pnorm.contains("passability"):
		return
	var local_aabb: AABB
	if cs.shape is BoxShape3D:
		var box_size: Vector3 = (cs.shape as BoxShape3D).size
		local_aabb = AABB(-box_size * 0.5, box_size)
	else:
		var at := cs.global_position
		if not Rect2(165.0, 403.0, 136.0, 96.0).has_point(Vector2(at.x, at.z)):
			return
		local_aabb = cs.shape.get_debug_mesh().get_aabb()
	var wa := cs.global_transform * local_aabb
	var gp := wa.get_center()
	var wsz := wa.size.abs()
	var old_coral := _in_retired_coral_footprint(gp, wsz)
	if not old_coral and (not cs.shape is BoxShape3D or not _is_legacy_shell_collider(gp, wsz)):
		return
	cs.set_deferred("disabled", true)
	if old_coral:
		cs.set_meta("retired_coral_villa", true)
	cleared_shapes += 1
	stats["disabled_col"] = int(stats.get("disabled_col", 0)) + 1


func _in_retired_coral_footprint(pos: Vector3, size: Vector3) -> bool:
	if size.x > 23.0 or size.z > 20.0 or size.y > 14.0 or pos.y > 10.5:
		return false
	var lobby := pos - LEGACY_CORAL_LOBBY
	if absf(lobby.x) <= 9.2 and lobby.z >= -8.0 and lobby.z <= 10.5 and pos.y >= -1.8:
		return true
	for center: Vector3 in LEGACY_CORAL_VILLAS:
		var delta := pos - center
		if delta.x >= -8.0 and delta.x <= 9.5 and delta.z >= -7.0 and delta.z <= 9.5 and pos.y >= -1.85:
			return true
		if delta.x >= 2.5 and delta.x <= 15.0 and delta.z >= 4.0 and delta.z <= 12.5 \
				and pos.y >= -3.18 and size.y <= 1.50:
			return true
	# 兼容 248..290 旧珊瑚码头/木桩(-1.9m)、(187,450)/(205,478)/(225,434) 及旧踏步石板(f5ebd6)，严格避开南湾 SeaWalk 走廊
	if pos.x >= 175.0 and pos.x <= 292.0 and pos.z >= 406.0 and pos.z <= 489.0:
		if not _near_coral_seawalk(pos):
			if pos.y >= -2.15 and maxf(size.x, size.z) <= 16.0:
				return true
	return false


func _cache_coral_seawalk_segs() -> void:
	_coral_seawalk_segs.clear()
	if layer == null or layer.world == null:
		return
	var spec: Variant = layer.world.get("spec")
	if spec == null:
		return
	var bay: Variant = spec.get("bay_layout")
	if not (bay is Dictionary):
		return
	for r in (bay as Dictionary).get("sea_walk", {}).get("routes", []):
		if not (r is Dictionary):
			continue
		var pts: Array = (r as Dictionary).get("points", [])
		for i in range(pts.size() - 1):
			var p0: Variant = pts[i]
			var p1: Variant = pts[i + 1]
			var a := Vector2(float(p0[0]), float(p0[2]))
			var b := Vector2(float(p1[0]), float(p1[2]))
			if maxf(a.x, b.x) >= 145.0 and minf(a.x, b.x) <= 305.0 and maxf(a.y, b.y) >= 445.0 and minf(a.y, b.y) <= 515.0:
				_coral_seawalk_segs.append({"a": a, "b": b})


func _near_coral_seawalk(pos: Vector3) -> bool:
	var p2 := Vector2(pos.x, pos.z)
	for seg in _coral_seawalk_segs:
		var closest := Geometry2D.get_closest_point_to_segment(p2, seg["a"], seg["b"])
		if p2.distance_to(closest) <= 5.2:
			return true
	return false


func _has_old_coral_text(label: Label3D) -> bool:
	var point := label.global_position
	return point.x >= 170.0 and point.x <= 295.0 and point.z >= 405.0 and point.z <= 490.0 \
		and ("珊瑚水屋" in label.text or "海上迎宾大堂" in label.text or "亲水木梯" in label.text)


func _legacy_coral_record(record_id: String) -> bool:
	return record_id == "ISLAND_LOBBY" or record_id.begins_with("ISLAND_LOBBY_") \
		or record_id.begins_with("VILLA_") or record_id.begins_with("INFO_VILLA_WADE_")


func _retire_coral_interactions() -> void:
	var interactions: Variant = layer.world.get("interactions")
	if interactions is Array:
		for index in range(interactions.size() - 1, -1, -1):
			var row: Variant = interactions[index]
			if row is Dictionary and _legacy_coral_record(str(row.get("id", ""))):
				interactions.remove_at(index)
	var passability: Node = layer.get("passability")
	if not is_instance_valid(passability):
		return
	for group_name in [&"RenewalEntranceSurfaces", &"RenewalStairSurfaces"]:
		var group := passability.get_node_or_null(NodePath(group_name))
		if group == null:
			continue
		for body in group.get_children():
			if not body is StaticBody3D:
				continue
			var body_name := String(body.name)
			if body_name.begins_with("E_VILLA_") or body_name.begins_with("E_ISLAND_LOBBY_") \
					or body_name.begins_with("R_CORAL_LOBBY_RING_"):
				for shape in body.get_children():
					if shape is CollisionShape3D:
						shape.set_deferred("disabled", true)
	var routes: Array = passability.get("walking_routes")
	_remove_retired_coral_routes(routes)
	var route_cells: Dictionary = passability.get("_walking_cells")
	for routes_in_cell: Array in route_cells.values():
		_remove_retired_coral_routes(routes_in_cell)


func _remove_retired_coral_routes(routes: Array) -> void:
	for i in range(routes.size() - 1, -1, -1):
		var route: Dictionary = routes[i]
		if _in_retired_coral_footprint((route["a"] + route["b"]) * 0.5, Vector3.ONE):
			routes.remove_at(i)


func _is_horizontal_floor_slab(wsz: Vector3) -> bool:
	return wsz.y <= 0.38 and minf(wsz.x, wsz.z) >= 1.35 and maxf(wsz.x, wsz.z) >= 1.85


func _is_col_base_or_pillar(wsz: Vector3, has_col: bool) -> bool:
	if not has_col and wsz.y >= 0.42 and maxf(wsz.x, wsz.z) <= 1.05:
		return true
	return false


func _is_living_tree_or_foliage(node_name: String, col: Color, has_col: bool, wsz: Vector3) -> bool:
	if not has_col:
		return false
	# Never misclassify flat hanging wooden signboards (e.g., 3.8x0.65x0.20 dark-teal plaques) as green foliage
	if minf(wsz.x, wsz.z) <= 0.30 and maxf(wsz.x, wsz.z) >= 1.40 and wsz.y <= 1.25:
		return false
	if SiteClear.is_balustrade_or_sign_piece(col, wsz):
		return false
	if SiteClear.is_green_foliage_color(col):
		return true
	if SiteClear.is_vegetation_instance(node_name, col, wsz):
		return true
	if wsz.y >= 3.95 and SiteClear.is_bark_color(col):
		return true
	if SiteClear.is_tree_trunk(col, wsz) and wsz.y >= 3.90:
		return true
	return false


func _is_legacy_shell_piece(p: Vector3, wsz: Vector3, col: Color, has_col: bool, node_name: String, _is_far: bool) -> bool:
	if _in_retired_coral_footprint(p, wsz):
		return not _is_living_tree_or_foliage(node_name, col, has_col, wsz)
	if wsz.x > 16.0 or wsz.z > 16.0:
		return false

	# 3. Forest Island — Living trees/crowns are NEVER stripped on Forest Island
	if _is_living_tree_or_foliage(node_name, col, has_col, wsz):
		return false

	# 4. Forest Island — FOREST_LODGE (-75.0, 1.4, 471.0), 9x7m
	var dfl := p - FOREST_LODGE
	if absf(dfl.x) <= 5.80 and absf(dfl.z) <= 6.00 and dfl.y >= -0.15 and dfl.y <= 6.50:
		if _is_horizontal_floor_slab(wsz) and dfl.y <= 0.15:
			return false
		# Keep thin interior rug on floor
		if dfl.y <= 0.06 and wsz.y <= 0.10:
			return false
		# Roof, south porch overhang & hanging signboard
		if dfl.y >= 2.50 and dfl.y <= 6.25 and absf(dfl.x) <= 5.55 and dfl.z >= -4.60 and dfl.z <= 5.90:
			return true
		# Perimeter walls, columns, palace facade overlays & old boxy shell
		if absf(dfl.x) <= 4.92 and absf(dfl.z) <= 3.92 and dfl.y < 2.55:
			if dfl.y > 0.08:
				return true
			if dfl.y >= -0.08 and _is_col_base_or_pillar(wsz, has_col):
				return true

	# 5. Forest Island — FOREST_OBSERVATORY (-59.0, 4.1, 516.0), 8x6m
	var dfo := p - FOREST_OBSERVATORY
	if absf(dfo.x) <= 5.45 and absf(dfo.z) <= 5.60 and dfo.y >= -0.15 and dfo.y <= 7.00:
		if _is_horizontal_floor_slab(wsz) and dfo.y <= 0.15:
			return false
		if dfo.y <= 0.06 and wsz.y <= 0.10:
			return false
		# Roof, south porch overhang & hanging signboard (well above canopy_access_1 at dx <= -5.0, dy <= 0.5)
		if dfo.y >= 2.50 and dfo.y <= 6.85 and absf(dfo.x) <= 5.30 and dfo.z >= -4.35 and dfo.z <= 5.40:
			return true
		# Walls & palace columns (strictly inside |dx| <= 4.45 so canopy_access_1 at dx <= -4.8 is 100% preserved!)
		if absf(dfo.x) <= 4.45 and absf(dfo.z) <= 3.45 and dfo.y < 2.55:
			if dfo.y > 0.08:
				return true
			if dfo.y >= -0.08 and _is_col_base_or_pillar(wsz, has_col):
				return true

	# 6. Forest Island — TREEHOUSE_1..4 (6.8x6.6m, canopy_loop deck at dz = +6.0, veranda dz = +3.3..+5.7)
	for tc: Vector3 in FOREST_TREEHOUSES:
		var dt: Vector3 = p - tc
		if absf(dt.x) <= 4.50 and dt.z >= -4.40 and dt.z <= 5.85 and dt.y >= -0.15 and dt.y <= 6.10:
			# Preserve original floor, veranda deck, connector deck & canopy_loop walkways
			if _is_horizontal_floor_slab(wsz) and dt.y <= 0.18:
				return false
			if dt.y <= 0.06 and wsz.y <= 0.10:
				return false
			# Preserve front veranda railings (dz >= 3.25, |dx| >= 3.70, dy <= 1.45)
			if dt.z >= 3.25 and absf(dt.x) >= 3.70 and dt.y <= 1.45:
				return false
			# Main legacy roof & hanging signboard (dz <= 4.45, above wall line)
			if dt.y >= 2.55 and dt.y <= 5.90 and absf(dt.x) <= 4.30 and dt.z >= -4.25 and dt.z <= 4.45:
				return true
			# Legacy tiled south porch overhang above door headroom (never touches canopy deck below dy < 2.55!)
			if dt.y >= 2.55 and dt.y <= 4.45 and absf(dt.x) <= 2.15 and dt.z >= 3.05 and dt.z <= 5.65:
				return true
			# Legacy perimeter walls, columns & palace overlays inside treehouse footprint
			if absf(dt.x) <= 3.72 and absf(dt.z) <= 3.62 and dt.y < 2.55:
				if dt.y > 0.08:
					return true
				if dt.y >= -0.08 and _is_col_base_or_pillar(wsz, has_col):
					return true

	return false


func _is_legacy_label_pos(p: Vector3) -> bool:
	if _in_retired_coral_footprint(p, Vector3.ZERO):
		return true
	var dfl := p - FOREST_LODGE
	if absf(dfl.x) <= 3.2 and dfl.z >= 2.8 and dfl.z <= 5.0 and dfl.y >= 2.4 and dfl.y <= 4.4:
		return true
	var dfo := p - FOREST_OBSERVATORY
	if absf(dfo.x) <= 3.2 and dfo.z >= 2.4 and dfo.z <= 4.5 and dfo.y >= 2.4 and dfo.y <= 4.4:
		return true
	for tc: Vector3 in FOREST_TREEHOUSES:
		var dt: Vector3 = p - tc
		if absf(dt.x) <= 2.8 and dt.z >= 2.6 and dt.z <= 4.6 and dt.y >= 2.4 and dt.y <= 4.4:
			return true
	return false


func _is_legacy_shell_collider(p: Vector3, wsz: Vector3) -> bool:
	# Never disable wide floor slabs, walkways, stairs, ramps or low railings outside building shells
	if _is_horizontal_floor_slab(wsz):
		return false
	if not _is_legacy_shell_piece(p, wsz, Color.WHITE, false, "", false):
		return false
	# Disable tall walls, columns, railings, partitions, headers, roof boxes & stripped furniture inside legacy footprint
	return wsz.y >= 0.55 or (wsz.x >= 0.75 and wsz.z >= 0.75 and wsz.y >= 0.35)


# ==============================================================================
# MATERIALS (MCTex cached arch mats + clean translucent StandardMaterial3D glass)
# ==============================================================================

func _make_glass_std(albedo: Color, rough: float, metal: float, spec: float, emit_col: Color, emit_energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = spec
	if emit_energy > 0.001:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = emit_energy
	return m


func _make_fallback_std(col: Color, rough: float = 0.82, metal: float = 0.0, emit_col: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.001:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = emit_e
	return m


func _create_coral_materials() -> Dictionary:
	var aqua_glass := _make_glass_std(Color(0.72, 0.93, 0.97, 0.25), 0.07, 0.12, 0.88, Color(0.62, 0.88, 0.94), 0.11)
	var rail_glass := _make_glass_std(Color(0.84, 0.96, 0.98, 0.19), 0.05, 0.10, 0.90, Color(0.72, 0.92, 0.96), 0.08)
	if not restyle_enabled:
		return {
			"micro_cement": _make_fallback_std(Color(0.96, 0.94, 0.89), 0.74),
			"white_slab": _make_fallback_std(Color(0.98, 0.97, 0.94), 0.64),
			"charcoal_alu": _make_fallback_std(Color(0.22, 0.24, 0.27), 0.44, 0.50),
			"driftwood": _make_fallback_std(Color(0.82, 0.73, 0.60), 0.80),
			"cedar_wood": _make_fallback_std(Color(0.74, 0.52, 0.34), 0.76),
			"limestone": _make_fallback_std(Color(0.90, 0.86, 0.78), 0.78),
			"roof_tile": _make_fallback_std(Color(0.78, 0.42, 0.31), 0.72),
			"sea_shingle": _make_fallback_std(Color(0.36, 0.62, 0.59), 0.68),
			"rattan_weave": _make_fallback_std(Color(0.86, 0.76, 0.55), 0.84),
			"linen_white": _make_fallback_std(Color(0.96, 0.95, 0.91), 0.92),
			"warm_strip": _make_fallback_std(Color(1.0, 0.92, 0.76), 0.35, 0.0, Color(1.0, 0.84, 0.55), 0.90),
			"aqua_glass": aqua_glass,
			"railing_glass": rail_glass,
			"sea_fabric": _make_fallback_std(Color("#2f7a7d"), 0.88),
			"coral_fabric": _make_fallback_std(Color("#c96b57"), 0.88),
			"sea_plant": _make_fallback_std(Color("#386954"), 0.83),
		}
	return {
		"micro_cement": MCTex.get_cached_arch_mat("IAR_coral_micro_cement", {
			"tex": "block/calcite.png",
			"cap_tex": "block/quartz_block_top.png",
			"scale": 0.85,
			"space_mode": 0.0,
			"tint": Color(0.99, 0.98, 0.95),
			"rough": 0.74,
			"spec": 0.24,
			"variation": 0.02,
			"damp_mode": 0.0,
		}),
		"white_slab": MCTex.get_cached_arch_mat("IAR_coral_white_slab", {
			"tex": "block/quartz_block_top.png",
			"cap_tex": "block/quartz_block_top.png",
			"scale": 0.80,
			"space_mode": 0.0,
			"tint": Color(1.0, 0.99, 0.97),
			"rough": 0.62,
			"spec": 0.28,
			"variation": 0.015,
			"damp_mode": 0.0,
		}),
		"charcoal_alu": MCTex.get_cached_arch_mat("IAR_coral_charcoal_alu", {
			"tex": "block/polished_deepslate.png",
			"scale": 1.2,
			"space_mode": 0.0,
			"tint": Color(0.26, 0.28, 0.31),
			"metal": 0.52,
			"rough": 0.44,
			"spec": 0.50,
			"variation": 0.01,
			"damp_mode": 0.0,
		}),
		"driftwood": MCTex.get_cached_arch_mat("IAR_coral_driftwood", {
			"tex": "block/stripped_birch_log.png",
			"cap_tex": "block/birch_planks.png",
			"scale": 1.35,
			"space_mode": 0.0,
			"tint": Color(0.92, 0.86, 0.77),
			"rough": 0.78,
			"spec": 0.20,
			"variation": 0.03,
			"damp_mode": 0.0,
		}),
		"cedar_wood": MCTex.get_cached_arch_mat("IAR_coral_cedar_wood", {
			"tex": "block/acacia_planks.png",
			"cap_tex": "block/stripped_jungle_log.png",
			"scale": 1.25,
			"space_mode": 0.0,
			"tint": Color(0.92, 0.76, 0.60),
			"rough": 0.76,
			"spec": 0.22,
			"variation": 0.03,
			"damp_mode": 0.0,
		}),
		"limestone": MCTex.get_cached_arch_mat("IAR_coral_limestone", {
			"tex": "block/smooth_stone.png",
			"cap_tex": "block/sandstone_top.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.96, 0.93, 0.87),
			"rough": 0.76,
			"spec": 0.22,
			"variation": 0.02,
			"damp_mode": 0.0,
		}),
		"roof_tile": MCTex.get_cached_arch_mat("IAR_coral_roof_tile", {
			"tex": "block/terracotta.png",
			"cap_tex": "block/orange_terracotta.png",
			"scale": 1.1,
			"space_mode": 0.0,
			"tint": Color(0.96, 0.66, 0.52),
			"rough": 0.70,
			"spec": 0.26,
			"variation": 0.03,
			"damp_mode": 0.0,
		}),
		"sea_shingle": MCTex.get_cached_arch_mat("IAR_coral_sea_shingle", {
			"tex": "block/oxidized_cut_copper.png",
			"cap_tex": "block/weathered_cut_copper.png",
			"scale": 1.05,
			"space_mode": 0.0,
			"tint": Color(0.76, 0.92, 0.88),
			"rough": 0.66,
			"spec": 0.30,
			"variation": 0.025,
			"damp_mode": 0.0,
		}),
		"rattan_weave": MCTex.get_cached_arch_mat("IAR_coral_rattan_weave", {
			"tex": "block/bamboo_mosaic.png",
			"scale": 1.4,
			"space_mode": 0.0,
			"tint": Color(0.96, 0.90, 0.74),
			"rough": 0.82,
			"spec": 0.16,
			"variation": 0.02,
			"damp_mode": 0.0,
		}),
		"linen_white": MCTex.get_cached_arch_mat("IAR_coral_linen", {
			"tex": "block/white_wool.png",
			"scale": 1.6,
			"space_mode": 0.0,
			"tint": Color(0.98, 0.97, 0.94),
			"rough": 0.92,
			"spec": 0.12,
			"variation": 0.015,
			"damp_mode": 0.0,
		}),
		"warm_strip": MCTex.get_cached_arch_mat("IAR_coral_warm_strip", {
			"tex": "block/ochre_froglight_side.png",
			"scale": 1.4,
			"space_mode": 0.0,
			"tint": Color(1.0, 0.95, 0.84),
			"rough": 0.35,
			"emit": 0.65,
			"emit_night": 1.75,
			"emit_col": Color(1.0, 0.84, 0.54),
			"damp_mode": 0.0,
		}),
		"aqua_glass": aqua_glass,
		"railing_glass": rail_glass,
		"sea_fabric": _make_fallback_std(Color("#2f7a7d"), 0.88),
		"coral_fabric": _make_fallback_std(Color("#c96b57"), 0.88),
		"sea_plant": _make_fallback_std(Color("#386954"), 0.83),
	}


func _create_forest_materials() -> Dictionary:
	var dome_glass := _make_glass_std(Color(0.86, 0.94, 1.0, 0.23), 0.06, 0.14, 0.90, Color(0.72, 0.84, 0.98), 0.10)
	var warm_glass := _make_glass_std(Color(1.0, 0.92, 0.76, 0.26), 0.08, 0.08, 0.84, Color(1.0, 0.80, 0.44), 0.20)
	if not restyle_enabled:
		return {
			"slate_roof": _make_fallback_std(Color(0.24, 0.26, 0.30), 0.70),
			"slate_seam": _make_fallback_std(Color(0.16, 0.18, 0.21), 0.48, 0.42),
			"nordic_spruce": _make_fallback_std(Color(0.84, 0.76, 0.62), 0.78),
			"warm_timber": _make_fallback_std(Color(0.72, 0.54, 0.36), 0.76),
			"dark_timber": _make_fallback_std(Color(0.42, 0.33, 0.25), 0.82),
			"nordic_stone": _make_fallback_std(Color(0.56, 0.58, 0.56), 0.88),
			"brass_accent": _make_fallback_std(Color(0.88, 0.72, 0.38), 0.28, 0.72),
			"amber_glow": _make_fallback_std(Color(1.0, 0.86, 0.54), 0.30, 0.0, Color(1.0, 0.76, 0.36), 1.15),
			"botanical_green": _make_fallback_std(Color(0.42, 0.60, 0.36), 0.88),
			"dome_glass": dome_glass,
			"warm_glass": warm_glass,
		}
	return {
		"slate_roof": MCTex.get_cached_arch_mat("IAR_forest_slate_roof", {
			"tex": "block/deepslate_tiles.png",
			"cap_tex": "block/polished_deepslate.png",
			"scale": 1.05,
			"space_mode": 0.0,
			"tint": Color(0.56, 0.59, 0.65),
			"rough": 0.68,
			"spec": 0.34,
			"variation": 0.03,
			"damp_mode": 0.0,
		}),
		"slate_seam": MCTex.get_cached_arch_mat("IAR_forest_slate_seam", {
			"tex": "block/black_concrete.png",
			"scale": 1.2,
			"space_mode": 0.0,
			"tint": Color(0.24, 0.26, 0.30),
			"metal": 0.45,
			"rough": 0.46,
			"spec": 0.48,
			"variation": 0.01,
			"damp_mode": 0.0,
		}),
		"nordic_spruce": MCTex.get_cached_arch_mat("IAR_forest_nordic_spruce", {
			"tex": "block/stripped_birch_log.png",
			"cap_tex": "block/birch_planks.png",
			"scale": 1.25,
			"space_mode": 0.0,
			"tint": Color(0.92, 0.86, 0.74),
			"rough": 0.78,
			"spec": 0.20,
			"variation": 0.03,
			"damp_mode": 0.0,
		}),
		"warm_timber": MCTex.get_cached_arch_mat("IAR_forest_warm_timber", {
			"tex": "block/stripped_oak_log.png",
			"cap_tex": "block/oak_planks.png",
			"scale": 1.20,
			"space_mode": 0.0,
			"tint": Color(0.90, 0.74, 0.54),
			"rough": 0.76,
			"spec": 0.22,
			"variation": 0.03,
			"damp_mode": 0.0,
		}),
		"dark_timber": MCTex.get_cached_arch_mat("IAR_forest_dark_timber", {
			"tex": "block/spruce_log.png",
			"cap_tex": "block/spruce_planks.png",
			"scale": 1.25,
			"space_mode": 0.0,
			"tint": Color(0.72, 0.62, 0.52),
			"rough": 0.82,
			"spec": 0.18,
			"variation": 0.03,
			"damp_mode": 0.0,
		}),
		"nordic_stone": MCTex.get_cached_arch_mat("IAR_forest_stone", {
			"tex": "block/andesite.png",
			"cap_tex": "block/polished_andesite.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.78, 0.80, 0.78),
			"rough": 0.88,
			"spec": 0.18,
			"variation": 0.04,
			"damp_mode": 0.0,
		}),
		"brass_accent": MCTex.get_cached_arch_mat("IAR_forest_brass", {
			"tex": "block/gold_block.png",
			"scale": 1.4,
			"space_mode": 0.0,
			"tint": Color(0.95, 0.82, 0.52),
			"metal": 0.72,
			"rough": 0.28,
			"spec": 0.68,
			"variation": 0.015,
			"damp_mode": 0.0,
		}),
		"amber_glow": MCTex.get_cached_arch_mat("IAR_forest_amber_glow", {
			"tex": "block/ochre_froglight_side.png",
			"cap_tex": "block/ochre_froglight_top.png",
			"scale": 1.4,
			"space_mode": 0.0,
			"tint": Color(1.0, 0.90, 0.68),
			"rough": 0.30,
			"emit": 0.78,
			"emit_night": 1.90,
			"emit_col": Color(1.0, 0.76, 0.36),
			"damp_mode": 0.0,
		}),
		"botanical_green": MCTex.get_cached_arch_mat("IAR_forest_botanical", {
			"tex": "block/moss_block.png",
			"scale": 1.6,
			"space_mode": 0.0,
			"tint": Color(0.74, 0.90, 0.64),
			"rough": 0.88,
			"spec": 0.14,
			"variation": 0.04,
			"damp_mode": 0.0,
		}),
		"dome_glass": dome_glass,
		"warm_glass": warm_glass,
	}


# ==============================================================================
# GEOMETRY & COLLIDER PRIMITIVE HELPERS
# ==============================================================================

func _add_col(body: StaticBody3D, pos: Vector3, sz: Vector3, basis_in: Basis = Basis.IDENTITY, label := "") -> void:
	var cs := CollisionShape3D.new()
	if not label.is_empty():
		cs.name = label
	var shape := BoxShape3D.new()
	shape.size = sz
	cs.shape = shape
	cs.position = pos
	cs.transform.basis = basis_in
	body.add_child(cs)


func _add_col_bounds(body: StaticBody3D, min_v: Vector3, max_v: Vector3, label := "") -> void:
	var ctr := (min_v + max_v) * 0.5
	var sz := (max_v - min_v).abs()
	if sz.x > 0.01 and sz.y > 0.01 and sz.z > 0.01:
		_add_col(body, ctr, sz, Basis.IDENTITY, label)


func _add_convex_col(body: StaticBody3D, pts: PackedVector3Array) -> void:
	if body == null or pts.size() < 4:
		return
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	cs.shape = shape
	body.add_child(cs)


func _box_bounds(ml: RefCounted, min_v: Vector3, max_v: Vector3) -> void:
	var ctr := (min_v + max_v) * 0.5
	var sz := (max_v - min_v).abs()
	ml.box(Transform3D(Basis.IDENTITY, ctr), sz)


func _add_oriented_tri(ml: RefCounted, a: Vector3, b: Vector3, c: Vector3, outward_hint: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	if n.dot(outward_hint) < 0.0:
		ml.add_tri(a, c, b)
	else:
		ml.add_tri(a, b, c)


func _add_oriented_quad(ml: RefCounted, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward_hint: Vector3) -> void:
	_add_oriented_tri(ml, a, b, c, outward_hint)
	_add_oriented_tri(ml, a, c, d, outward_hint)


## Solid triangular prism panel (used for crisp A-frame glass & timber gable triangles).
func _add_tri_prism(ml: RefCounted, p0: Vector3, p1: Vector3, p2: Vector3, face_norm: Vector3, thick: float) -> void:
	var n := face_norm.normalized()
	var h := n * (thick * 0.5)
	var f0 := p0 + h
	var f1 := p1 + h
	var f2 := p2 + h
	var b0 := p0 - h
	var b1 := p1 - h
	var b2 := p2 - h
	_add_oriented_tri(ml, f0, f1, f2, n)
	_add_oriented_tri(ml, b0, b1, b2, -n)
	var mid := (p0 + p1 + p2) / 3.0
	_add_oriented_quad(ml, b0, b1, f1, f0, ((p0 + p1) * 0.5 - mid).normalized())
	_add_oriented_quad(ml, b1, b2, f2, f1, ((p1 + p2) * 0.5 - mid).normalized())
	_add_oriented_quad(ml, b2, b0, f0, f2, ((p2 + p0) * 0.5 - mid).normalized())


## Sloped structural slab spanning from edge midpoint p0 to p1, with width along width_dir.
func _add_sloped_slab(ml: RefCounted, p0: Vector3, p1: Vector3, width_dir: Vector3, width: float, thick: float, col_body: StaticBody3D = null, label := "") -> void:
	var span := p1 - p0
	var slen := span.length()
	if slen < 0.01:
		return
	var x_ax := span / slen
	var z_ax := width_dir.normalized()
	var y_ax := z_ax.cross(x_ax).normalized()
	if y_ax.y < 0.0:
		y_ax = -y_ax
	z_ax = x_ax.cross(y_ax).normalized()
	var bas := Basis(x_ax, y_ax, z_ax)
	var ctr := (p0 + p1) * 0.5
	var sz := Vector3(slen, thick, width)
	ml.box(Transform3D(bas, ctr), sz)
	if col_body != null:
		_add_col(col_body, ctr, sz, bas, label)


## Curtain-wall glass segment with top/bottom channels and evenly spaced vertical mullions.
func _add_glass_wall_x(ml_op: RefCounted, ml_gl: RefCounted, x0: float, x1: float, z: float, y0: float, y1: float, frame_mat: String, glass_mat: String, mullion_step: float, col_body: StaticBody3D) -> void:
	var span := x1 - x0
	if span < 0.15 or y1 - y0 < 0.2:
		return
	ml_op.begin(frame_mat)
	_box_bounds(ml_op, Vector3(x0, y0, z - 0.055), Vector3(x1, y0 + 0.08, z + 0.055))
	_box_bounds(ml_op, Vector3(x0, y1 - 0.09, z - 0.055), Vector3(x1, y1, z + 0.055))
	var bays := maxi(1, int(round(span / maxf(0.8, mullion_step))))
	for i in range(bays + 1):
		var mx := lerpf(x0, x1, float(i) / float(bays))
		_box_bounds(ml_op, Vector3(mx - 0.045, y0, z - 0.055), Vector3(mx + 0.045, y1, z + 0.055))
	ml_gl.begin(glass_mat)
	_box_bounds(ml_gl, Vector3(x0 + 0.04, y0 + 0.07, z - 0.018), Vector3(x1 - 0.04, y1 - 0.08, z + 0.018))
	if col_body != null:
		_add_col_bounds(col_body, Vector3(x0, y0, z - 0.07), Vector3(x1, y1, z + 0.07))


func _add_glass_wall_z(ml_op: RefCounted, ml_gl: RefCounted, x: float, z0: float, z1: float, y0: float, y1: float, frame_mat: String, glass_mat: String, mullion_step: float, col_body: StaticBody3D) -> void:
	var span := z1 - z0
	if span < 0.15 or y1 - y0 < 0.2:
		return
	ml_op.begin(frame_mat)
	_box_bounds(ml_op, Vector3(x - 0.055, y0, z0), Vector3(x + 0.055, y0 + 0.08, z1))
	_box_bounds(ml_op, Vector3(x - 0.055, y1 - 0.09, z0), Vector3(x + 0.055, y1, z1))
	var bays := maxi(1, int(round(span / maxf(0.8, mullion_step))))
	for i in range(bays + 1):
		var mz := lerpf(z0, z1, float(i) / float(bays))
		_box_bounds(ml_op, Vector3(x - 0.055, y0, mz - 0.045), Vector3(x + 0.055, y1, mz + 0.045))
	ml_gl.begin(glass_mat)
	_box_bounds(ml_gl, Vector3(x - 0.018, y0 + 0.07, z0 + 0.04), Vector3(x + 0.018, y1 - 0.08, z1 - 0.04))
	if col_body != null:
		_add_col_bounds(col_body, Vector3(x - 0.07, y0, z0), Vector3(x + 0.07, y1, z1))


func _add_frameless_railing_x(ml_op: RefCounted, ml_gl: RefCounted, x0: float, x1: float, z: float, y0: float, h: float, col_body: StaticBody3D) -> void:
	ml_op.begin("charcoal_alu")
	_box_bounds(ml_op, Vector3(x0, y0, z - 0.04), Vector3(x1, y0 + 0.06, z + 0.04))
	_box_bounds(ml_op, Vector3(x0, y0 + h - 0.045, z - 0.03), Vector3(x1, y0 + h, z + 0.03))
	ml_gl.begin("railing_glass")
	_box_bounds(ml_gl, Vector3(x0 + 0.02, y0 + 0.06, z - 0.015), Vector3(x1 - 0.02, y0 + h - 0.045, z + 0.015))
	if col_body != null:
		_add_col_bounds(col_body, Vector3(x0, y0, z - 0.05), Vector3(x1, y0 + h, z + 0.05))


func _add_frameless_railing_z(ml_op: RefCounted, ml_gl: RefCounted, x: float, z0: float, z1: float, y0: float, h: float, col_body: StaticBody3D) -> void:
	ml_op.begin("charcoal_alu")
	_box_bounds(ml_op, Vector3(x - 0.04, y0, z0), Vector3(x + 0.04, y0 + 0.06, z1))
	_box_bounds(ml_op, Vector3(x - 0.03, y0 + h - 0.045, z0), Vector3(x + 0.03, y0 + h, z1))
	ml_gl.begin("railing_glass")
	_box_bounds(ml_gl, Vector3(x - 0.015, y0 + 0.06, z0 + 0.02), Vector3(x + 0.015, y0 + h - 0.045, z1 - 0.02))
	if col_body != null:
		_add_col_bounds(col_body, Vector3(x - 0.05, y0, z0), Vector3(x + 0.05, y0 + h, z1))


func _add_modern_lounger(ml_op: RefCounted, center: Vector3, yaw: float, col_body: StaticBody3D) -> void:
	var bas := Basis(Vector3.UP, yaw)
	var xf := Transform3D(bas, center)
	# Driftwood minimal plinth frame
	ml_op.begin("driftwood")
	ml_op.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.16, 0.0)), Vector3(0.78, 0.12, 1.92))
	for sx: float in [-0.32, 0.32]:
		for sz: float in [-0.78, 0.78]:
			ml_op.box(xf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.06, sz)), Vector3(0.08, 0.12, 0.08))
	# White linen flat mattress + angled backrest
	ml_op.begin("linen_white")
	ml_op.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.27, 0.16)), Vector3(0.72, 0.12, 1.38))
	var back_bas := Basis(Vector3.RIGHT, -0.52)
	ml_op.box(xf * Transform3D(back_bas, Vector3(0.0, 0.44, -0.68)), Vector3(0.70, 0.11, 0.64))
	if col_body != null:
		_add_col(col_body, center + Vector3(0.0, 0.26, 0.0), Vector3(0.80, 0.52, 1.95), bas)


func _add_deck_uplight(ml_op: RefCounted, base_pos: Vector3, col_body: StaticBody3D) -> void:
	ml_op.begin("charcoal_alu")
	ml_op.box(Transform3D(Basis.IDENTITY, base_pos + Vector3(0.0, 0.18, 0.0)), Vector3(0.14, 0.36, 0.14))
	ml_op.box(Transform3D(Basis.IDENTITY, base_pos + Vector3(0.0, 0.52, 0.0)), Vector3(0.16, 0.05, 0.16))
	ml_op.begin("warm_strip")
	ml_op.box(Transform3D(Basis.IDENTITY, base_pos + Vector3(0.0, 0.43, 0.0)), Vector3(0.11, 0.14, 0.11))
	if col_body != null:
		_add_col(col_body, base_pos + Vector3(0.0, 0.27, 0.0), Vector3(0.18, 0.54, 0.18))


func _add_ramp_collider(body: StaticBody3D, start: Vector3, dir_xz: Vector3, horiz_len: float, rise_y: float, width: float) -> void:
	var d := Vector3(dir_xz.x, 0.0, dir_xz.z).normalized()
	var side := d.cross(Vector3.UP).normalized()
	var diag := sqrt(horiz_len * horiz_len + rise_y * rise_y)
	var fwd_slope := (d * horiz_len + Vector3.UP * rise_y).normalized()
	var up_norm := side.cross(fwd_slope).normalized()
	var z_ax := side.cross(up_norm).normalized()
	var bas := Basis(side, up_norm, z_ax)
	var thick := 0.22
	var mid := start + d * (horiz_len * 0.5) + Vector3.UP * (rise_y * 0.5) - up_norm * (thick * 0.5)
	_add_col(body, mid, Vector3(width, thick, diag), bas)


# ==============================================================================
# ISLAND 1: 星海珊瑚岛 — 「现代极简全景玻璃海墅」
# ==============================================================================
# ISLAND 1: 星海珊瑚岛 — 「热带珊瑚海岸建筑群 · 迎宾茶居 / 海滨居所 / 双层海墅」
# ==============================================================================

func _build_coral_villa(opaque: RefCounted, glazing: RefCounted, villa: Dictionary) -> void:
	var center: Vector3 = villa["center"]
	var half: Vector2 = villa["size"] * 0.5
	var name_prefix: String = villa["id"]
	var top: float = center.y + float(villa["clear_height"])
	var low := center + Vector3(-half.x, -1.75, -half.y)
	var high := center + Vector3(half.x, -0.20, half.y)
	_coral_box(opaque, "limestone", low, high, _coral_struct_body, name_prefix + "_Plinth")
	var floor_mat := "driftwood" if name_prefix == "CORAL_SANDS" else "white_slab"
	_coral_box(opaque, floor_mat, center + Vector3(-half.x, -0.20, -half.y),
		center + Vector3(half.x, 0.0, half.y), _coral_struct_body, name_prefix + "_Floor")
	# 底座一圈暖木挑檐腰线，增强海岛架空木屋质感
	_coral_box(opaque, "cedar_wood", center + Vector3(-half.x - 0.14, -0.28, -half.y - 0.14),
		center + Vector3(half.x + 0.14, -0.06, half.y + 0.14))
	_build_coral_ramp(opaque, villa)
	_add_coral_sign(villa)
	match name_prefix:
		"CORAL_WELCOME":
			_build_coral_facades(opaque, glazing, villa, center.y, top, true)
			_build_welcome_gallery(opaque, glazing, center, half, top)
		"CORAL_SANDS":
			_build_coral_facades(opaque, glazing, villa, center.y, top, true, Vector3.LEFT, 2.6, 3.2)
			_build_sands_lounge(opaque, glazing, center, half, top)
		"CORAL_TIDE":
			_build_coral_facades(opaque, glazing, villa, center.y, top, true)
			_build_tide_observatory(opaque, glazing, villa, center, half, top)


func _coral_box(opaque: RefCounted, material: String, low: Vector3, high: Vector3,
		body: StaticBody3D = null, label := "") -> void:
	opaque.begin(material)
	_box_bounds(opaque, low, high)
	if is_instance_valid(body):
		_add_col_bounds(body, low, high, label)


func _build_coral_facades(opaque: RefCounted, glazing: RefCounted,
		villa: Dictionary, base: float, top: float, has_entry: bool,
		extra_portal_edge: Vector3 = Vector3.ZERO, extra_portal_u: float = 0.0, extra_portal_w: float = 3.2) -> void:
	var c: Vector3 = villa["center"]
	var half: Vector2 = villa["size"] * 0.5
	var id: String = villa["id"]
	var outward: Vector3 = villa["outward"]
	for edge: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		var tangent := Vector3.RIGHT if edge.x == 0.0 else Vector3.BACK
		var span := half.x if edge.x == 0.0 else half.y
		var at := c + edge * (half.y if edge.x == 0.0 else half.x)
		var width: float = float(villa["door_width"]) * 0.5 + 0.08
		var entry := has_entry and edge == outward
		var extra_portal := extra_portal_edge != Vector3.ZERO and edge == extra_portal_edge
		var back_wall := (has_entry and ((id == "CORAL_WELCOME" and edge == Vector3.RIGHT)
			or (id == "CORAL_SANDS" and edge == Vector3.FORWARD)
			or (id == "CORAL_TIDE" and edge == Vector3.FORWARD)))
		if entry or extra_portal:
			var hole_u := 0.0 if entry else extra_portal_u
			var hole_hw := width if entry else extra_portal_w * 0.5
			var h_left := hole_u - hole_hw
			var h_right := hole_u + hole_hw
			_add_coral_glass_span(opaque, glazing, at, tangent, -span + 0.06, h_left, base, top)
			_add_coral_glass_span(opaque, glazing, at, tangent, h_right, span - 0.06, base, top)
			var header_y: float = base + float(villa["door_height"])
			var from := at + tangent * h_left - edge.abs() * 0.14
			var to := at + tangent * h_right + edge.abs() * 0.14
			from.y = header_y
			to.y = top
			_coral_box(opaque, "cedar_wood", from, to, _coral_struct_body, id + "_DoorHead")
			# 门口两侧珊瑚石包角木柱
			for sx: float in [h_left - 0.14, h_right + 0.14]:
				var post := at + tangent * sx
				post.y = (base + top) * 0.5
				opaque.begin("cedar_wood")
				opaque.box(Transform3D(Basis.IDENTITY, post), Vector3(0.28, top - base, 0.28))
		elif back_wall:
			_add_coral_back_wall(opaque, glazing, at, tangent, edge, span, base, top)
		else:
			_add_coral_glass_span(opaque, glazing, at, tangent, -span + 0.06, span - 0.06, base, top)
		# 四角石木主结构角柱
		for csx: float in [-span + 0.14, span - 0.14]:
			var cp := at + tangent * csx
			cp.y = (base + top) * 0.5
			opaque.begin("cedar_wood")
			opaque.box(Transform3D(Basis.IDENTITY, cp), Vector3(0.30, top - base, 0.30))


func _add_coral_glass_span(opaque: RefCounted, glazing: RefCounted, at: Vector3, tangent: Vector3,
		from: float, to: float, bottom: float, top: float) -> void:
	if to - from < 0.20:
		return
	var wainscot_top := bottom + 0.72
	# 低矮珊瑚石灰石窗裙（提高室内温馨感且丝毫不挡海景视野）
	var r_abs := tangent.abs()
	var n_abs := Vector3(1.0 - r_abs.x, 0.0, 1.0 - r_abs.z)
	var low := at + tangent * from - n_abs * 0.12
	var high := at + tangent * to + n_abs * 0.12
	low.y = bottom
	high.y = wainscot_top
	_coral_box(opaque, "limestone", low, high, _coral_struct_body)
	if tangent.x > 0.0:
		_add_glass_wall_x(opaque, glazing, at.x + from, at.x + to, at.z, wainscot_top, top,
			"cedar_wood", "aqua_glass", 2.8, _coral_struct_body)
	else:
		_add_glass_wall_z(opaque, glazing, at.x, at.z + from, at.z + to, wainscot_top, top,
			"cedar_wood", "aqua_glass", 2.8, _coral_struct_body)


func _add_coral_back_wall(opaque: RefCounted, glazing: RefCounted, at: Vector3, tangent: Vector3,
		edge: Vector3, span: float, bottom: float, top: float) -> void:
	var low := at - tangent * (span - 0.06) - edge.abs() * 0.16
	var high := at + tangent * (span - 0.06) + edge.abs() * 0.16
	low.y = bottom
	high.y = top - 1.25
	_coral_box(opaque, "micro_cement", low, high, _coral_struct_body)
	_add_coral_glass_span(opaque, glazing, at, tangent, -span + 0.08, span - 0.08, high.y, top)
	for x: float in [-span + 0.28, span - 0.28]:
		var column := at + tangent * x
		column.y = (bottom + top) * 0.5
		opaque.begin("cedar_wood")
		opaque.box(Transform3D(Basis.IDENTITY, column), Vector3(0.24, top - bottom, 0.24))


func _build_coral_ramp(opaque: RefCounted, villa: Dictionary) -> void:
	var path: Vector3 = villa["approach"]
	var door: Vector3 = villa["door"]
	var direction: Vector3 = villa["outward"]
	var across := direction.cross(Vector3.UP).normalized()
	var land := door + direction * 0.68
	var lower := path + direction * 0.28
	var landing_mid := door + direction * 0.30
	var width := 4.22
	opaque.begin("limestone")
	_add_coral_walk_surface(opaque, lower, land - direction * 0.04, width, villa["id"] + "_EntryRamp")
	_add_col(_coral_struct_body, landing_mid - Vector3.UP * 0.15,
		Vector3(0.82, 0.30, width) if direction.x != 0.0 else Vector3(width, 0.30, 0.82))
	opaque.box(Transform3D(Basis.IDENTITY, landing_mid - Vector3.UP * 0.15),
		Vector3(0.82, 0.30, width) if direction.x != 0.0 else Vector3(width, 0.30, 0.82))
	_add_coral_ramp_rails(opaque, lower.lerp(land, 0.08), land - direction * 0.22, across, width, true)
	# 入口雨棚挑檐与双侧迎宾柱灯
	for side_sgn: float in [-1.0, 1.0]:
		var lantern_base := land + across * (width * 0.52 * side_sgn)
		_add_deck_uplight(opaque, lantern_base, _coral_decor_body)


func _add_coral_walk_surface(opaque: RefCounted, from: Vector3, to: Vector3, width: float, label: String) -> void:
	var travel := (to - from).normalized()
	var across := travel.cross(Vector3.UP).normalized()
	var normal := across.cross(travel).normalized()
	_add_sloped_slab(opaque, from - normal * 0.15, to - normal * 0.15,
		across, width, 0.30, _coral_struct_body, label)


func _add_coral_ramp_rails(opaque: RefCounted, from: Vector3, to: Vector3, across: Vector3,
		width: float, two_sides: bool) -> void:
	for sign_value: float in [-1.0, 1.0] if two_sides else [1.0]:
		var side := across * sign_value * (width * 0.5 - 0.08)
		var a := from + side
		var b := to + side
		var rise := Vector3.UP * 1.03
		opaque.begin("cedar_wood")
		opaque.beam(a + rise, b + rise, 0.13)
		opaque.begin("driftwood")
		for t: float in [0.025, 0.35, 0.68, 0.975]:
			var p := a.lerp(b, t)
			opaque.beam(p, p + rise, 0.09)
		var forward := (b - a).normalized()
		var right := Vector3.UP.cross(forward).normalized()
		_add_col(_coral_struct_body, (a + b) * 0.5 + rise * 0.53,
			Vector3(0.11, 1.08, a.distance_to(b)), Basis(right, forward.cross(right), forward))


func _add_coral_sign(villa: Dictionary) -> void:
	var sign := Label3D.new()
	var outward: Vector3 = villa["outward"]
	sign.name = villa["id"] + "_Name"
	sign.text = villa["name"]
	sign.font_size = 108
	sign.pixel_size = 0.00485
	sign.outline_size = 8
	sign.modulate = Color("#f7eac7")
	sign.outline_modulate = Color("#283f42")
	sign.visibility_range_end = 76.0
	sign.position = villa["door"] + outward * 0.22 + Vector3.UP * 4.55
	sign.rotation.y = atan2(outward.x, outward.z)
	_tag_node(sign)
	add_child(sign)


func _add_gable_roof(opaque: RefCounted, glazing: RefCounted, c: Vector3, half: Vector2,
		eave_y: float, ridge_y: float, overhang_x: float, overhang_z: float,
		roof_mat: String, label_prefix: String, ridge_x_offset: float = 0.0) -> void:
	var rx := c.x + ridge_x_offset
	var span_z := (half.y + overhang_z) * 2.0
	var west_eave := Vector3(c.x - half.x - overhang_x, eave_y, c.z)
	var east_eave := Vector3(c.x + half.x + overhang_x, eave_y, c.z)
	var ridge := Vector3(rx, ridge_y, c.z)
	opaque.begin(roof_mat)
	_add_sloped_slab(opaque, west_eave, ridge, Vector3.BACK, span_z, 0.34, _coral_struct_body, label_prefix + "_RoofWest")
	_add_sloped_slab(opaque, east_eave, ridge, Vector3.BACK, span_z, 0.34, _coral_struct_body, label_prefix + "_RoofEast")
	# 屋脊帽盖 + 外挑木椽子
	_coral_box(opaque, "cedar_wood",
		Vector3(rx - 0.36, ridge_y - 0.04, c.z - half.y - overhang_z - 0.06),
		Vector3(rx + 0.36, ridge_y + 0.34, c.z + half.y + overhang_z + 0.06),
		_coral_struct_body, label_prefix + "_RoofRidge")
	for rz_step in range(9):
		var zpos := lerpf(c.z - half.y - overhang_z + 0.4, c.z + half.y + overhang_z - 0.4, float(rz_step) / 8.0)
		opaque.begin("cedar_wood")
		opaque.beam(Vector3(west_eave.x + 0.15, eave_y - 0.14, zpos), Vector3(rx, ridge_y - 0.22, zpos), 0.14)
		opaque.beam(Vector3(east_eave.x - 0.15, eave_y - 0.14, zpos), Vector3(rx, ridge_y - 0.22, zpos), 0.14)
	# 前后山墙采光玻璃三角
	for z_sgn: float in [-1.0, 1.0]:
		var z_face := c.z + z_sgn * half.y
		var p_w := Vector3(c.x - half.x + 0.1, eave_y, z_face)
		var p_e := Vector3(c.x + half.x - 0.1, eave_y, z_face)
		var p_top := Vector3(rx, ridge_y - 0.12, z_face)
		glazing.begin("aqua_glass")
		_add_tri_prism(glazing, p_w, p_e, p_top, Vector3(0.0, 0.0, z_sgn), 0.09)


func _build_welcome_gallery(opaque: RefCounted, glazing: RefCounted, c: Vector3, half: Vector2, top: float) -> void:
	# 1. 双坡珊瑚陶瓦屋顶 + 通风天窗亭帽 + 南侧迎宾木门廊
	_add_gable_roof(opaque, glazing, c, half, top, top + 2.05, 1.45, 1.35, "roof_tile", "CORAL_WELCOME")
	_coral_box(opaque, "cedar_wood",
		Vector3(c.x - 3.6, top + 1.85, c.z - 2.6),
		Vector3(c.x + 3.6, top + 2.38, c.z + 2.6),
		_coral_struct_body, "CORAL_WELCOME_RoofLantern")
	_coral_box(opaque, "roof_tile",
		Vector3(c.x - 4.1, top + 2.38, c.z - 3.1),
		Vector3(c.x + 4.1, top + 2.68, c.z + 3.1),
		_coral_struct_body, "CORAL_WELCOME_RoofCap")
	# 外廊遮阳横梁格栅（东/北墙侧装饰）
	for i in range(8):
		var z := -5.4 + float(i) * 1.54
		_coral_box(opaque, "cedar_wood", c + Vector3(7.9, 0.75, z), c + Vector3(8.05, top - c.y - 0.1, z + 0.13))
	# 入口前廊雨棚（z = +6.5..+7.9）
	_coral_box(opaque, "cedar_wood",
		Vector3(c.x - 2.8, c.y + 4.18, c.z + half.y),
		Vector3(c.x + 2.8, c.y + 4.44, c.z + half.y + 1.65))
	# 2. 室内陈设：玄关织毯、东侧迎宾茶吧、西侧海景会客沙发区
	_villa_rug(opaque, c + Vector3(0.0, 0.0, 3.0), Vector2(4.6, 4.2), "sea_fabric")
	_villa_rug(opaque, c + Vector3(-4.8, 0.0, -2.0), Vector2(4.8, 4.4), "coral_fabric")
	_villa_counter(opaque, c + Vector3(5.2, 0.0, -0.4), Vector2(2.0, 4.4))
	for z_seat: float in [-1.6, 0.0, 1.6]:
		_villa_seat(opaque, c + Vector3(3.55, 0.0, z_seat))
	_villa_bookshelf(opaque, c + Vector3(7.6, 0.0, -4.4), -PI * 0.5)
	_villa_sofa(opaque, c + Vector3(-6.2, 0.0, -2.2), 2.8, PI * 0.5)
	_villa_sofa(opaque, c + Vector3(-4.0, 0.0, -4.3), 2.6, PI)
	_villa_table(opaque, c + Vector3(-4.2, 0.0, -1.9), 0.78)
	_villa_table(opaque, c + Vector3(4.8, 0.0, -4.4), 0.62)
	_villa_planter(opaque, c + Vector3(7.0, 0.0, 4.6))
	_villa_planter(opaque, c + Vector3(-7.0, 0.0, 4.6))
	_villa_art(opaque, c + Vector3(8.22, 2.75, -3.4), PI * 0.5)
	_villa_art(opaque, c + Vector3(8.22, 2.75, 3.4), PI * 0.5)
	_villa_light(c + Vector3(-4.5, top - c.y - 0.65, -1.0), 0.85)
	_villa_light(c + Vector3(4.5, top - c.y - 0.65, 0.2), 0.85)


func _build_sands_lounge(opaque: RefCounted, glazing: RefCounted, c: Vector3, half: Vector2, top: float) -> void:
	# 1. 非对称海碧瓦片斜屋顶 + 露台木花架 + 西向可步入观海木露台
	_add_gable_roof(opaque, glazing, c, half, top, top + 2.25, 1.45, 1.35, "sea_shingle", "CORAL_SANDS", -1.2)
	var veranda_x0 := c.x - half.x - 2.4
	var veranda_x1 := c.x - half.x
	var veranda_z0 := c.z - 5.0
	var veranda_z1 := c.z + 5.0
	_coral_box(opaque, "limestone",
		Vector3(veranda_x0, c.y - 1.75, veranda_z0),
		Vector3(veranda_x1, c.y - 0.20, veranda_z1), _coral_struct_body, "CORAL_SANDS_VerandaPlinth")
	_coral_box(opaque, "cedar_wood",
		Vector3(veranda_x0, c.y - 0.20, veranda_z0),
		Vector3(veranda_x1, c.y, veranda_z1), _coral_struct_body, "CORAL_SANDS_VerandaDeck")
	_add_frameless_railing_z(opaque, glazing, veranda_x0 + 0.08, veranda_z0 + 0.08, veranda_z1 - 0.08, c.y, 1.06, _coral_struct_body)
	_add_frameless_railing_x(opaque, glazing, veranda_x0 + 0.08, veranda_x1 - 0.06, veranda_z0 + 0.08, c.y, 1.06, _coral_struct_body)
	_add_frameless_railing_x(opaque, glazing, veranda_x0 + 0.08, veranda_x1 - 0.06, veranda_z1 - 0.08, c.y, 1.06, _coral_struct_body)
	# 西露台上方轻质雪松遮阳条
	for i in range(8):
		var z := -4.5 + float(i) * 1.28
		_coral_box(opaque, "cedar_wood",
			Vector3(veranda_x0 + 0.1, top - 0.12, c.z + z),
			Vector3(veranda_x1 + 0.2, top + 0.08, c.z + z + 0.14))
	for px in [veranda_x0 + 0.18]:
		for pz in [veranda_z0 + 0.18, veranda_z1 - 0.18]:
			opaque.begin("cedar_wood")
			opaque.box(Transform3D(Basis.IDENTITY, Vector3(px, (c.y + top) * 0.5, pz)), Vector3(0.22, top - c.y, 0.22))
			_add_col(_coral_decor_body, Vector3(px, c.y + 1.0, pz), Vector3(0.26, 2.0, 0.26))
	# 露台躺椅置北半区，保留南侧西露台门洞(z = c.z + 1.0..4.2)直行无阻
	_add_modern_lounger(opaque, Vector3(veranda_x0 + 1.25, c.y, c.z - 3.0), -PI * 0.5, _coral_decor_body)
	_add_modern_lounger(opaque, Vector3(veranda_x0 + 1.25, c.y, c.z - 0.4), -PI * 0.5, _coral_decor_body)

	# 2. 室内住宅空间（住房）设计：NW 主卧睡眠区 + SW 观海客厅 + NE 厨餐岛台
	# 2a. NW 主卧睡眠区（带半透木格栅屏风与充裕走道）
	_villa_screen(opaque, c + Vector3(-5.5, 0.0, -0.4), 3.2, 1.85, 0.0)
	_villa_rug(opaque, c + Vector3(-4.6, 0.0, -3.3), Vector2(4.4, 3.8), "coral_fabric")
	_villa_bed(opaque, c + Vector3(-4.5, 0.0, -4.3), 0.0)
	_villa_nightstand(opaque, c + Vector3(-6.1, 0.0, -4.9))
	_villa_nightstand(opaque, c + Vector3(-2.9, 0.0, -4.9))
	_villa_wardrobe(opaque, c + Vector3(-7.4, 0.0, -3.2), PI * 0.5)

	# 2b. SW 观海客厅（沿南窗布置沙发与边几，保留西露台推拉门直线通行走廊）
	_villa_rug(opaque, c + Vector3(-4.2, 0.0, 3.6), Vector2(4.4, 3.6), "sea_fabric")
	_villa_sofa(opaque, c + Vector3(-4.2, 0.0, 5.1), 3.0, PI)
	_villa_table(opaque, c + Vector3(-2.1, 0.0, 4.8), 0.62)
	_villa_art(opaque, c + Vector3(-4.8, 2.75, -6.28), 0.0)

	# 2c. NE 开放式厨餐吧
	_villa_kitchenette(opaque, c + Vector3(4.2, 0.0, -5.2))
	_villa_counter(opaque, c + Vector3(3.6, 0.0, -2.2), Vector2(4.4, 1.20))
	for x_s: float in [2.2, 3.6, 5.0]:
		_villa_seat(opaque, c + Vector3(x_s, 0.0, -0.9))
	_villa_planter(opaque, c + Vector3(6.9, 0.0, 5.0))
	_villa_planter(opaque, c + Vector3(-1.2, 0.0, 5.1))
	_villa_light(c + Vector3(-4.2, top - c.y - 0.70, -3.2), 0.85)
	_villa_light(c + Vector3(3.6, top - c.y - 0.70, 0.5), 0.85)


func _build_tide_observatory(opaque: RefCounted, glazing: RefCounted, villa: Dictionary,
		c: Vector3, half: Vector2, first_ceiling: float) -> void:
	var upper: Vector3 = villa["upper_landing"]
	var y2 := upper.y - c.y
	var clearance: float = float(villa["clear_height"])
	var y3 := y2 + clearance
	# 二层楼板：避开 [-6.8..+7.7] x [-7.8..-2.25] 的楼梯井通道
	for span in [
		[Vector2(-8.25, -2.25), Vector2(8.25, 8.0)],
		[Vector2(-8.25, -8.0), Vector2(-6.8, -2.25)],
		[Vector2(7.7, -8.0), Vector2(8.25, -2.25)],
		[Vector2(-6.8, -8.0), Vector2(7.7, -7.8)],
	]:
		var a: Vector2 = span[0]
		var b: Vector2 = span[1]
		_coral_box(opaque, "white_slab", c + Vector3(a.x, first_ceiling - c.y, a.y),
			c + Vector3(b.x, y2, b.y), _coral_struct_body, "CORAL_TIDE_UpperFloor")

	# 2F 玻璃幕墙与南向外挑观潮阳台入口（portal at x = c.x - 3.4）
	var upper_villa := villa.duplicate()
	upper_villa["center"] = Vector3(c.x, upper.y, c.z)
	_build_coral_facades(opaque, glazing, upper_villa, upper.y, c.y + y3, false, Vector3.BACK, -3.4, 3.4)

	# 2F 南向外挑观潮露台（z = c.z + 8.0 .. c.z + 10.4）
	_coral_box(opaque, "cedar_wood",
		Vector3(c.x - 7.8, upper.y - 0.28, c.z + half.y),
		Vector3(c.x + 7.8, upper.y, c.z + half.y + 2.4),
		_coral_struct_body, "CORAL_TIDE_Balcony")
	_add_frameless_railing_x(opaque, glazing, c.x - 7.75, c.x + 7.75, c.z + half.y + 2.34, upper.y, 1.08, _coral_struct_body)
	_add_frameless_railing_z(opaque, glazing, c.x - 7.75, c.z + half.y + 0.04, c.z + half.y + 2.34, upper.y, 1.08, _coral_struct_body)
	_add_frameless_railing_z(opaque, glazing, c.x + 7.75, c.z + half.y + 0.04, c.z + half.y + 2.34, upper.y, 1.08, _coral_struct_body)

	# 2F 蝶翼双坡海岛陶瓦屋顶 + 中央采光天窗脊
	var span_z := half.y + 1.35
	for side: float in [-1.0, 1.0]:
		var a := c + Vector3(side * -0.04, y3 + 0.36, 0.0)
		var b := c + Vector3(side * (half.x + 1.35), y3 + 2.15, 0.0)
		opaque.begin("roof_tile")
		_add_sloped_slab(opaque, a, b, Vector3.BACK, span_z * 2.0, 0.42,
			_coral_struct_body, "CORAL_TIDE_RoofWest" if side < 0.0 else "CORAL_TIDE_RoofEast")
		var side_y := y3 + 1.72
		var x := side * half.x
		_coral_box(opaque, "cedar_wood", c + Vector3(x - 0.08, y3 - 0.08, -half.y),
			c + Vector3(x + 0.08, side_y, half.y), _coral_struct_body)
		for z_sign: float in [-1.0, 1.0]:
			var along := z_sign * half.y
			var p0 := c + Vector3(0.0, y3 - 0.05, along)
			var p1 := c + Vector3(x, y3 - 0.05, along)
			var p2 := c + Vector3(x, side_y, along)
			glazing.begin("aqua_glass")
			_add_tri_prism(glazing, p0, p1, p2, Vector3(0.0, 0.0, z_sign), 0.09)
			var thickness := Vector3.BACK * 0.07
			_add_convex_col(_coral_struct_body,
				PackedVector3Array([p0 + thickness, p1 + thickness, p2 + thickness,
					p0 - thickness, p1 - thickness, p2 - thickness]))
	_coral_box(opaque, "cedar_wood", c + Vector3(-0.72, y3 + 0.16, -span_z),
		c + Vector3(0.72, y3 + 0.68, span_z), _coral_struct_body, "CORAL_TIDE_RoofSkylight")

	_build_tide_ramps(opaque, glazing, c, y2)

	# 1F 海岛书茶起居区 + 茶饮小吧台
	_villa_rug(opaque, c + Vector3(3.2, 0.0, 2.0), Vector2(4.8, 4.4), "sea_fabric")
	_villa_sofa(opaque, c + Vector3(4.8, 0.0, 1.6), 2.9, -PI * 0.5)
	_villa_table(opaque, c + Vector3(2.6, 0.0, 1.6), 0.78)
	_villa_counter(opaque, c + Vector3(4.2, 0.0, 6.2), Vector2(4.0, 1.25))
	_villa_bookshelf(opaque, c + Vector3(-5.8, 0.0, 5.6), 0.0)
	_villa_sofa(opaque, c + Vector3(-3.0, 0.0, 5.8), 2.6, PI)
	_villa_art(opaque, c + Vector3(-0.4, 2.75, -7.75), 0.0)
	_villa_planter(opaque, c + Vector3(6.6, 0.0, -0.4))

	# 2F 复式主卧套房（东区）+ 书桌窗景 + 南阳台躺椅
	_villa_screen(opaque, c + Vector3(0.8, y2, 2.2), 3.6, 1.85, PI * 0.5)
	_villa_rug(opaque, c + Vector3(4.4, y2, 2.6), Vector2(5.2, 4.8), "coral_fabric")
	_villa_bed(opaque, c + Vector3(4.6, y2, 3.0), -PI * 0.5, true)
	_villa_nightstand(opaque, c + Vector3(6.8, y2, 1.1))
	_villa_nightstand(opaque, c + Vector3(6.8, y2, 4.9))
	_villa_wardrobe(opaque, c + Vector3(4.6, y2, -0.6), 0.0)
	_villa_desk_set(opaque, c + Vector3(1.8, y2, 6.5), PI)

	# 2F 南向外挑观潮阳台陈设
	for x_l: float in [-4.5, -1.5, 1.5]:
		_add_modern_lounger(opaque, c + Vector3(x_l, y2, half.y + 1.25), PI, _coral_decor_body)
	_villa_table(opaque, c + Vector3(4.6, y2, half.y + 1.15), 0.65)
	_villa_planter(opaque, c + Vector3(6.8, y2, half.y + 1.4))

	_villa_light(c + Vector3(1.2, first_ceiling - c.y - 0.70, 2.0), 0.90)
	_villa_light(c + Vector3(4.2, y3 - 0.70, 2.5), 0.90)
	_villa_light(c + Vector3(-3.0, y3 - 0.70, 4.5), 0.85)


func _build_tide_ramps(opaque: RefCounted, glazing: RefCounted, c: Vector3, y2: float) -> void:
	var base := c + Vector3(-6.0, 0.0, -6.50)
	var turn1 := c + Vector3(5.4, y2 * 0.5, -6.50)
	var turn2 := c + Vector3(5.4, y2 * 0.5, -3.55)
	var high := c + Vector3(-5.4, y2, -3.55)
	var width := 2.45
	opaque.begin("cedar_wood")
	_add_coral_walk_surface(opaque, base, turn1 + Vector3.RIGHT * 0.025, width, "CORAL_TIDE_LowerRamp")
	_add_coral_walk_surface(opaque, turn2 + Vector3.RIGHT * 0.025, high, width, "CORAL_TIDE_UpperRamp")
	_coral_box(opaque, "cedar_wood", c + Vector3(5.38, y2 * 0.5 - 0.30, -7.73),
		c + Vector3(7.70, y2 * 0.5, -2.30), _coral_struct_body, "CORAL_TIDE_RampTurn")
	_coral_box(opaque, "cedar_wood", c + Vector3(-6.80, y2 - 0.30, -4.90),
		c + Vector3(-5.30, y2, -2.20), _coral_struct_body, "CORAL_TIDE_RampTop")
	_add_coral_ramp_rails(opaque, base.lerp(turn1, 0.06), turn1.lerp(base, 0.025), Vector3.FORWARD, width, true)
	_add_coral_ramp_rails(opaque, turn2.lerp(high, 0.025), high.lerp(turn2, 0.12), Vector3.BACK, width, true)
	_add_frameless_railing_z(opaque, glazing, c.x + 7.68, c.z - 7.72, c.z - 2.34,
		c.y + y2 * 0.5, 1.08, _coral_struct_body)
	for z: float in [-7.72, -2.33]:
		_add_frameless_railing_x(opaque, glazing, c.x + 5.38, c.x + 7.68, c.z + z,
			c.y + y2 * 0.5, 1.08, _coral_struct_body)
	_add_frameless_railing_x(opaque, glazing, c.x - 4.40, c.x + 7.68, c.z - 2.28,
		c.y + y2, 1.12, _coral_struct_body)
	_add_frameless_railing_x(opaque, glazing, c.x - 6.76, c.x - 5.30, c.z - 4.90,
		c.y + y2, 1.12, _coral_struct_body)
	_add_frameless_railing_x(opaque, glazing, c.x - 6.76, c.x + 7.68, c.z - 7.76,
		c.y + y2, 1.12, _coral_struct_body)
	_add_frameless_railing_z(opaque, glazing, c.x + 7.68, c.z - 7.76, c.z - 2.28,
		c.y + y2, 1.12, _coral_struct_body)
	_add_frameless_railing_z(opaque, glazing, c.x - 6.76, c.z - 7.76, c.z - 2.28,
		c.y + y2, 1.12, _coral_struct_body)


func _villa_rug(opaque: RefCounted, at: Vector3, size: Vector2, mat: String) -> void:
	_coral_box(opaque, "rattan_weave", at + Vector3(-size.x * 0.5, 0.004, -size.y * 0.5),
		at + Vector3(size.x * 0.5, 0.022, size.y * 0.5))
	_coral_box(opaque, mat, at + Vector3(-size.x * 0.44, 0.022, -size.y * 0.44),
		at + Vector3(size.x * 0.44, 0.036, size.y * 0.44))


func _villa_bed(opaque: RefCounted, at: Vector3, yaw: float, canopy_posts: bool = false) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), at)
	opaque.begin("cedar_wood")
	opaque.box(xf.translated_local(Vector3(0.0, 0.20, 0.0)), Vector3(2.26, 0.28, 2.38))
	opaque.box(xf.translated_local(Vector3(0.0, 0.72, -1.14)), Vector3(2.34, 1.24, 0.14))
	if canopy_posts:
		for sx: float in [-1.06, 1.06]:
			for sz: float in [-1.10, 1.10]:
				opaque.box(xf.translated_local(Vector3(sx, 1.25, sz)), Vector3(0.11, 2.50, 0.11))
		opaque.box(xf.translated_local(Vector3(0.0, 2.46, -1.10)), Vector3(2.23, 0.10, 0.11))
		opaque.box(xf.translated_local(Vector3(0.0, 2.46, 1.10)), Vector3(2.23, 0.10, 0.11))
		opaque.box(xf.translated_local(Vector3(-1.06, 2.46, 0.0)), Vector3(0.11, 0.10, 2.20))
		opaque.box(xf.translated_local(Vector3(1.06, 2.46, 0.0)), Vector3(0.11, 0.10, 2.20))
	opaque.begin("linen_white")
	opaque.box(xf.translated_local(Vector3(0.0, 0.44, 0.04)), Vector3(2.08, 0.24, 2.12))
	for px: float in [-0.52, 0.52]:
		opaque.box(xf.translated_local(Vector3(px, 0.62, -0.78)), Vector3(0.76, 0.16, 0.46))
	opaque.begin("coral_fabric")
	opaque.box(xf.translated_local(Vector3(0.0, 0.57, 0.66)), Vector3(2.12, 0.06, 0.64))
	opaque.begin("sea_fabric")
	for px: float in [-0.46, 0.46]:
		opaque.box(xf.translated_local(Vector3(px, 0.68, -0.58)), Vector3(0.42, 0.18, 0.22))
	_add_col(_coral_decor_body, at + Vector3.UP * 0.42, Vector3(2.36, 0.84, 2.44), xf.basis)


func _villa_nightstand(opaque: RefCounted, at: Vector3) -> void:
	opaque.begin("cedar_wood")
	opaque.box(Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.28, 0.0)), Vector3(0.56, 0.56, 0.52))
	opaque.begin("rattan_weave")
	opaque.box(Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.66, 0.0)), Vector3(0.16, 0.18, 0.16))
	opaque.begin("warm_strip")
	opaque.cylinder(at + Vector3(0.0, 0.72, 0.0), at + Vector3(0.0, 0.96, 0.0), 0.16, 10)
	_add_col(_coral_decor_body, at + Vector3(0.0, 0.42, 0.0), Vector3(0.60, 0.84, 0.56))


func _villa_wardrobe(opaque: RefCounted, at: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), at)
	opaque.begin("cedar_wood")
	opaque.box(xf.translated_local(Vector3(0.0, 1.05, 0.0)), Vector3(1.90, 2.10, 0.68))
	opaque.begin("rattan_weave")
	for sx: float in [-0.46, 0.46]:
		opaque.box(xf.translated_local(Vector3(sx, 1.08, 0.35)), Vector3(0.82, 1.75, 0.04))
	opaque.begin("charcoal_alu")
	for sx: float in [-0.10, 0.10]:
		opaque.box(xf.translated_local(Vector3(sx, 1.05, 0.38)), Vector3(0.04, 0.24, 0.04))
	_add_col(_coral_decor_body, at + Vector3(0.0, 0.85, 0.0), Vector3(1.94, 1.70, 0.74), xf.basis)


func _villa_screen(opaque: RefCounted, at: Vector3, width: float, height: float, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), at)
	opaque.begin("cedar_wood")
	opaque.box(xf.translated_local(Vector3(0.0, 0.08, 0.0)), Vector3(width, 0.16, 0.18))
	opaque.box(xf.translated_local(Vector3(0.0, height - 0.08, 0.0)), Vector3(width, 0.14, 0.18))
	var slats := maxi(4, int(round(width / 0.32)))
	for i in range(slats + 1):
		var sx := lerpf(-width * 0.48, width * 0.48, float(i) / float(slats))
		opaque.box(xf.translated_local(Vector3(sx, height * 0.5, 0.0)), Vector3(0.09, height, 0.12))
	_add_col(_coral_decor_body, at + Vector3(0.0, 0.75, 0.0), Vector3(width, 1.50, 0.22), xf.basis)


func _villa_kitchenette(opaque: RefCounted, at: Vector3) -> void:
	_coral_box(opaque, "cedar_wood", at + Vector3(-2.6, 0.0, -0.45), at + Vector3(2.6, 0.94, 0.45), _coral_decor_body)
	_coral_box(opaque, "limestone", at + Vector3(-2.65, 0.94, -0.48), at + Vector3(2.65, 1.06, 0.48), _coral_decor_body)
	_coral_box(opaque, "charcoal_alu", at + Vector3(-1.8, 1.06, -0.25), at + Vector3(-0.7, 1.11, 0.28))
	_coral_box(opaque, "white_slab", at + Vector3(0.6, 1.05, -0.22), at + Vector3(1.7, 1.12, 0.26))
	_coral_box(opaque, "cedar_wood", at + Vector3(-2.4, 2.05, -0.42), at + Vector3(2.4, 2.22, -0.05))
	for px: float in [-1.5, 0.2, 1.6]:
		opaque.begin("coral_fabric")
		opaque.cylinder(at + Vector3(px, 2.22, -0.22), at + Vector3(px, 2.48, -0.22), 0.13, 8)


func _villa_bookshelf(opaque: RefCounted, at: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), at)
	opaque.begin("cedar_wood")
	opaque.box(xf.translated_local(Vector3(0.0, 1.00, 0.0)), Vector3(2.2, 2.0, 0.44))
	for sy: float in [0.45, 0.95, 1.45]:
		opaque.begin("coral_fabric" if int(sy * 10) % 2 == 1 else "sea_fabric")
		opaque.box(xf.translated_local(Vector3(-0.4, sy + 0.14, 0.08)), Vector3(0.95, 0.26, 0.26))
		opaque.begin("linen_white")
		opaque.box(xf.translated_local(Vector3(0.55, sy + 0.13, 0.08)), Vector3(0.62, 0.24, 0.26))
	_add_col(_coral_decor_body, at + Vector3(0.0, 0.85, 0.0), Vector3(2.25, 1.70, 0.50), xf.basis)


func _villa_desk_set(opaque: RefCounted, at: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), at)
	opaque.begin("cedar_wood")
	opaque.box(xf.translated_local(Vector3(0.0, 0.76, 0.0)), Vector3(1.80, 0.09, 0.80))
	for sx: float in [-0.78, 0.78]:
		opaque.box(xf.translated_local(Vector3(sx, 0.37, 0.0)), Vector3(0.10, 0.74, 0.72))
	opaque.begin("warm_strip")
	opaque.cylinder(xf * Vector3(-0.55, 0.81, -0.18), xf * Vector3(-0.55, 1.06, -0.18), 0.12, 8)
	opaque.begin("sea_fabric")
	opaque.box(xf.translated_local(Vector3(0.0, 0.45, 0.65)), Vector3(0.56, 0.12, 0.52))
	opaque.box(xf.translated_local(Vector3(0.0, 0.72, 0.88)), Vector3(0.54, 0.48, 0.08))
	_add_col(_coral_decor_body, at + Vector3(0.0, 0.45, 0.2), Vector3(1.86, 0.90, 1.40), xf.basis)


func _villa_sofa(opaque: RefCounted, at: Vector3, width: float, yaw: float) -> void:
	var transform := Transform3D(Basis(Vector3.UP, yaw), at)
	var size := Vector3(width, 0.84, 1.08)
	opaque.begin("cedar_wood")
	opaque.box(transform.translated_local(Vector3(0, 0.20, 0)), Vector3(width, 0.32, 1.06))
	opaque.begin("linen_white")
	opaque.box(transform.translated_local(Vector3(0, 0.39, 0)), Vector3(width - 0.17, 0.19, 1.02))
	opaque.box(transform.translated_local(Vector3(0, 0.64, 0.42)), Vector3(width, 0.37, 0.19))
	for x: float in [-width * 0.5 + 0.11, width * 0.5 - 0.11]:
		opaque.box(transform.translated_local(Vector3(x, 0.53, 0)), Vector3(0.19, 0.27, 1.02))
	for x: float in [-width * 0.21, width * 0.21]:
		opaque.begin("coral_fabric" if x < 0.0 else "sea_fabric")
		opaque.box(transform.translated_local(Vector3(x, 0.64, 0.28)), Vector3(0.39, 0.29, 0.24))
	_add_col(_coral_decor_body, at + Vector3.UP * 0.42, size, transform.basis)


func _villa_counter(opaque: RefCounted, at: Vector3, size: Vector2) -> void:
	var half := size * 0.5
	_coral_box(opaque, "cedar_wood", at + Vector3(-half.x + 0.14, 0.0, -half.y + 0.12),
		at + Vector3(half.x - 0.14, 1.04, half.y - 0.12), _coral_decor_body)
	_coral_box(opaque, "limestone", at + Vector3(-half.x, 1.04, -half.y),
		at + Vector3(half.x, 1.19, half.y), _coral_decor_body)
	_coral_box(opaque, "warm_strip", at + Vector3(-half.x + 0.15, 0.15, half.y - 0.11),
		at + Vector3(half.x - 0.15, 0.18, half.y - 0.085))


func _villa_seat(opaque: RefCounted, at: Vector3) -> void:
	opaque.begin("charcoal_alu")
	opaque.cylinder(at, at + Vector3.UP * 0.69, 0.11, 12)
	opaque.begin("sea_fabric")
	opaque.disc(at + Vector3.UP * 0.72, 0.31, 0.12, 20)
	_add_col(_coral_decor_body, at + Vector3.UP * 0.37, Vector3(0.58, 0.74, 0.58))


func _villa_table(opaque: RefCounted, at: Vector3, radius: float) -> void:
	opaque.begin("charcoal_alu")
	opaque.cylinder(at, at + Vector3.UP * 0.52, radius * 0.29, 16)
	opaque.begin("limestone")
	opaque.disc(at + Vector3.UP * 0.53, radius, 0.12, 30)
	opaque.begin("white_slab")
	opaque.disc(at + Vector3(-radius * 0.26, 0.62, 0), 0.20, 0.035, 16)
	opaque.begin("coral_fabric")
	opaque.cylinder(at + Vector3(0.18, 0.59, 0.18), at + Vector3(0.18, 0.78, 0.18), 0.08, 12)
	_add_col(_coral_decor_body, at + Vector3.UP * 0.29, Vector3(radius * 1.84, 0.58, radius * 1.84))


func _villa_planter(opaque: RefCounted, at: Vector3) -> void:
	opaque.begin("white_slab")
	opaque.cylinder(at, at + Vector3.UP * 0.43, 0.38, 18)
	opaque.begin("limestone")
	opaque.disc(at + Vector3.UP * 0.03, 0.31, 0.06, 18)
	opaque.begin("sea_plant")
	for i in range(9):
		var angle := i * TAU / 9.0
		var stem := at + Vector3(cos(angle), 0.0, sin(angle)) * 0.16 + Vector3.UP * 0.43
		var tip := stem + Vector3(cos(angle) * 0.42, 0.36 + cos(angle * 3.0) * 0.22, sin(angle) * 0.42)
		var side := Vector3(cos(angle + PI * 0.5), 0.0, sin(angle + PI * 0.5)) * 0.17
		opaque.add_tri(stem, stem.lerp(tip, 0.56) - side, tip)
		opaque.add_tri(stem, tip, stem.lerp(tip, 0.56) + side)
	_add_col(_coral_decor_body, at + Vector3.UP * 0.21, Vector3(0.70, 0.45, 0.70))


func _villa_art(opaque: RefCounted, at: Vector3, yaw: float) -> void:
	var transform := Transform3D(Basis(Vector3.UP, yaw), at)
	opaque.begin("cedar_wood")
	opaque.box(transform, Vector3(2.12, 1.72, 0.075))
	opaque.begin("linen_white")
	opaque.box(transform.translated_local(Vector3(0, 0, 0.045)), Vector3(1.99, 1.60, 0.04))
	opaque.begin("sea_fabric")
	for i in range(7):
		var x := -0.85 + float(i) * 0.24
		opaque.box(transform.translated_local(Vector3(x, 0.28 * sin(i * 0.75), 0.082)),
			Vector3(0.21, 0.46, 0.036))
	opaque.begin("warm_strip")
	opaque.box(transform.translated_local(Vector3(0, 0.94, 0.08)), Vector3(0.90, 0.05, 0.07))


func _villa_light(at: Vector3, energy: float) -> void:
	var light := OmniLight3D.new()
	light.name = "CoralCeilingLight"
	light.position = at
	light.light_color = Color("#ffe8c8")
	light.light_energy = energy
	light.omni_range = 12.5
	light.omni_attenuation = 1.35
	_tag_node(light)
	add_child(light)

# ==============================================================================
# ISLAND 2: 星夜萤火森屿 — 「北欧三角木屋与森林观星屋 · 一屋一造型」
# ==============================================================================

## FOREST_LODGE (-75.0, 1.4, 471.0) (9x7m, door z=474.9):
## 北欧大斜坡 A-Frame 迎宾原木大厅 — bold 58° steep triangular A-frame roof reaching low eaves,
## full triangular front gable glass curtain wall with warm timber chevron mullions,
## Nordic wooden entry porch & warm sconces.
func _build_forest_lodge(ml_op: RefCounted, ml_gl: RefCounted, c: Vector3) -> void:
	var y0 := c.y # 1.40
	var eave_x := 5.55
	var eave_y := 0.36
	var apex_y := eave_y + eave_x * 1.60 # ~58 deg -> 9.24m above floor!
	var z_half := 4.35                   # overhangs 7m floor (dz=±3.5) cleanly front & back
	var gable_z := 3.45

	# Low Nordic stone-and-dark-timber foundation knee plinths anchoring the eaves
	ml_op.begin("nordic_stone")
	for side: float in [-1.0, 1.0]:
		_box_bounds(ml_op, c + Vector3(side * 5.20 - 0.38, -0.45, -3.70), c + Vector3(side * 5.20 + 0.38, 0.42, 3.70))
		_add_col_bounds(_forest_struct_body, c + Vector3(side * 5.20 - 0.38, 0.0, -3.70), c + Vector3(side * 5.20 + 0.38, 0.48, 3.70))

	# Steep 58° standing-seam matte charcoal slate A-frame roof slopes (Left & Right)
	var ridge_pt := c + Vector3(0.0, apex_y, 0.0)
	for side: float in [-1.0, 1.0]:
		var eave_pt := c + Vector3(side * eave_x, eave_y, 0.0)
		ml_op.begin("slate_roof")
		_add_sloped_slab(ml_op, eave_pt, ridge_pt, Vector3.BACK, z_half * 2.0, 0.24, _forest_struct_body)
		# Crisp standing-seam ribs running eave-to-ridge
		ml_op.begin("slate_seam")
		for i in range(9):
			var rz := lerpf(-z_half + 0.25, z_half - 0.25, float(i) / 8.0)
			ml_op.beam(c + Vector3(side * eave_x, eave_y + 0.14, rz), c + Vector3(0.0, apex_y + 0.14, rz), 0.08)
	# Ridge cap beam & bargeboard trim
	ml_op.begin("slate_seam")
	_box_bounds(ml_op, c + Vector3(-0.18, apex_y + 0.04, -z_half - 0.05), c + Vector3(0.18, apex_y + 0.32, z_half + 0.05))
	_add_col_bounds(_forest_struct_body, c + Vector3(-0.18, apex_y + 0.04, -z_half - 0.05), c + Vector3(0.18, apex_y + 0.32, z_half + 0.05))

	# Heavy exposed warm timber A-frame trusses + horizontal collar ties (4 structural bays)
	ml_op.begin("warm_timber")
	for tz: float in [-3.48, -1.16, 1.16, 3.48]:
		for side: float in [-1.0, 1.0]:
			ml_op.beam(c + Vector3(side * 5.18, 0.42, tz), c + Vector3(0.0, apex_y - 0.22, tz), 0.22)
		# Horizontal collar tie high above headroom (y0 + 4.95m)
		var tie_h := 4.95
		var tie_x := (apex_y - 0.22 - tie_h) / 1.60
		ml_op.beam(c + Vector3(-tie_x, tie_h, tz), c + Vector3(tie_x, tie_h, tz), 0.18)

	# --- SOUTH FRONT GABLE (dz = +3.45): FULL TRIANGULAR GLASS CURTAIN WALL + CHEVRON MULLIONS ---
	var door_hw := 1.50 # 3.0m clear wide entrance!
	var door_h := 2.85  # 2.85m clear headroom!
	var x_at_door_h := eave_x - (door_h - eave_y) / 1.60 # ~3.99m
	# Flanking lower panoramic glass bays (outside 3.0m open doorway)
	_add_glass_wall_x(ml_op, ml_gl, c.x - x_at_door_h, c.x - door_hw, c.z + gable_z, y0, y0 + door_h, "slate_seam", "warm_glass", 1.25, _forest_struct_body)
	_add_glass_wall_x(ml_op, ml_gl, c.x + door_hw, c.x + x_at_door_h, c.z + gable_z, y0, y0 + door_h, "slate_seam", "warm_glass", 1.25, _forest_struct_body)
	# Weather-tight triangular Nordic spruce lower eave wedges on South gable (x_at_door_h..5.40, strictly under 58° roof)
	ml_op.begin("nordic_spruce")
	for side: float in [-1.0, 1.0]:
		_box_bounds(ml_op, c + Vector3(minf(side * x_at_door_h, side * 5.38), 0.0, gable_z - 0.08), c + Vector3(maxf(side * x_at_door_h, side * 5.38), eave_y + 0.04, gable_z + 0.08))
		_add_tri_prism(ml_op,
			c + Vector3(side * x_at_door_h, eave_y, gable_z),
			c + Vector3(side * 5.38, eave_y, gable_z),
			c + Vector3(side * x_at_door_h, door_h, gable_z),
			Vector3.BACK, 0.16)
	# Crisp dark-steel door portal frame (open inside!)
	ml_op.begin("slate_seam")
	_box_bounds(ml_op, c + Vector3(-door_hw - 0.10, 0.0, gable_z - 0.09), c + Vector3(-door_hw, door_h + 0.12, gable_z + 0.09))
	_box_bounds(ml_op, c + Vector3(door_hw, 0.0, gable_z - 0.09), c + Vector3(door_hw + 0.10, door_h + 0.12, gable_z + 0.09))
	_box_bounds(ml_op, c + Vector3(-x_at_door_h, door_h, gable_z - 0.09), c + Vector3(x_at_door_h, door_h + 0.14, gable_z + 0.09))
	# Upper full triangular panoramic glass gable (y0 + door_h -> apex_y - 0.25)
	var sg_a := c + Vector3(-x_at_door_h + 0.08, door_h + 0.12, gable_z)
	var sg_b := c + Vector3( x_at_door_h - 0.08, door_h + 0.12, gable_z)
	var sg_t := c + Vector3(0.0, apex_y - 0.28, gable_z)
	ml_gl.begin("warm_glass")
	_add_tri_prism(ml_gl, sg_a, sg_b, sg_t, Vector3.BACK, 0.04)
	# Signature warm timber chevron mullions & central king-post tracing the glass triangle!
	ml_op.begin("warm_timber")
	ml_op.beam(c + Vector3(0.0, door_h + 0.12, gable_z + 0.02), c + Vector3(0.0, apex_y - 0.28, gable_z + 0.02), 0.12)
	for ch_h: float in [4.55, 6.20, 7.65]:
		var cx := (apex_y - 0.25 - ch_h) / 1.60
		ml_op.beam(c + Vector3(-cx, ch_h, gable_z + 0.02), c + Vector3(0.0, ch_h - 0.85, gable_z + 0.02), 0.10)
		ml_op.beam(c + Vector3( cx, ch_h, gable_z + 0.02), c + Vector3(0.0, ch_h - 0.85, gable_z + 0.02), 0.10)
	var sg_off := Vector3(0.0, 0.0, 0.06)
	_add_convex_col(_forest_decor_body, PackedVector3Array([sg_a - sg_off, sg_b - sg_off, sg_t - sg_off, sg_a + sg_off, sg_b + sg_off, sg_t + sg_off]))

	# --- NORTH REAR GABLE (dz = -3.45): PALE NORDIC SPRUCE SIDING + UPPER STARLIGHT TRIANGLE GLASS ---
	var n_glass_y := 3.05
	var x_at_ng := eave_x - (n_glass_y - eave_y) / 1.60
	ml_op.begin("nordic_spruce")
	_box_bounds(ml_op, c + Vector3(-x_at_ng, 0.0, -gable_z - 0.12), c + Vector3(x_at_ng, n_glass_y, -gable_z + 0.10))
	for side: float in [-1.0, 1.0]:
		_box_bounds(ml_op, c + Vector3(minf(side * x_at_ng, side * 5.38), 0.0, -gable_z - 0.10), c + Vector3(maxf(side * x_at_ng, side * 5.38), eave_y + 0.04, -gable_z + 0.08))
		_add_tri_prism(ml_op,
			c + Vector3(side * x_at_ng, eave_y, -gable_z),
			c + Vector3(side * 5.38, eave_y, -gable_z),
			c + Vector3(side * x_at_ng, n_glass_y, -gable_z),
			Vector3.FORWARD, 0.18)
	_add_col_bounds(_forest_struct_body, c + Vector3(-x_at_ng, 0.0, -gable_z - 0.14), c + Vector3(x_at_ng, n_glass_y, -gable_z + 0.10))
	ml_op.begin("slate_seam")
	_box_bounds(ml_op, c + Vector3(-x_at_ng, n_glass_y, -gable_z - 0.08), c + Vector3(x_at_ng, n_glass_y + 0.12, -gable_z + 0.08))
	ml_gl.begin("warm_glass")
	var ng_a := c + Vector3(-x_at_ng + 0.08, n_glass_y + 0.10, -gable_z)
	var ng_b := c + Vector3( x_at_ng - 0.08, n_glass_y + 0.10, -gable_z)
	var ng_t := c + Vector3(0.0, apex_y - 0.28, -gable_z)
	_add_tri_prism(ml_gl, ng_a, ng_b, ng_t, Vector3.FORWARD, 0.04)
	var ng_off := Vector3(0.0, 0.0, 0.06)
	_add_convex_col(_forest_decor_body, PackedVector3Array([ng_a - ng_off, ng_b - ng_off, ng_t - ng_off, ng_a + ng_off, ng_b + ng_off, ng_t + ng_off]))
	ml_op.begin("warm_timber")
	ml_op.beam(c + Vector3(0.0, n_glass_y + 0.10, -gable_z - 0.02), c + Vector3(0.0, apex_y - 0.28, -gable_z - 0.02), 0.12)
	ml_op.beam(c + Vector3(-2.15, 5.20, -gable_z - 0.02), c + Vector3(2.15, 5.20, -gable_z - 0.02), 0.10)

	# --- NORDIC WOODEN ENTRY PORCH, EYEBROW CANOPY & WARM SCONCES ---
	ml_op.begin("warm_timber")
	# Flush entry porch flanking platforms (outside preserved central step dz=3.95, dx in [-1.5, 1.5])
	_box_bounds(ml_op, c + Vector3(-2.80, -0.18, 3.50), c + Vector3(-1.52, 0.0, 4.65))
	_box_bounds(ml_op, c + Vector3( 1.52, -0.18, 3.50), c + Vector3( 2.80, 0.0, 4.65))
	_add_col_bounds(_forest_struct_body, c + Vector3(-2.80, -0.18, 3.50), c + Vector3(-1.52, 0.0, 4.65))
	_add_col_bounds(_forest_struct_body, c + Vector3( 1.52, -0.18, 3.50), c + Vector3( 2.80, 0.0, 4.65))
	# Cantilevered timber entry eyebrow canopy high above door (y = 2.95..3.15)
	_box_bounds(ml_op, c + Vector3(-2.25, 2.96, 3.45), c + Vector3(2.25, 3.12, 4.68))
	_add_col_bounds(_forest_decor_body, c + Vector3(-2.25, 2.96, 3.45), c + Vector3(2.25, 3.12, 4.68))
	ml_op.begin("dark_timber")
	for sx: float in [-2.15, 2.15]:
		ml_op.beam(c + Vector3(sx, 2.96, 4.55), c + Vector3(sx, 2.25, 3.52), 0.11)
	# Twin warm amber sconces flanking the entrance + interior glowing timber beam
	for sx: float in [-1.88, 1.88]:
		ml_op.begin("slate_seam")
		_box_bounds(ml_op, c + Vector3(sx - 0.11, 1.65, gable_z + 0.08), c + Vector3(sx + 0.11, 2.12, gable_z + 0.24))
		ml_op.begin("amber_glow")
		_box_bounds(ml_op, c + Vector3(sx - 0.08, 1.72, gable_z + 0.12), c + Vector3(sx + 0.08, 2.05, gable_z + 0.28))
	ml_op.begin("amber_glow")
	_box_bounds(ml_op, c + Vector3(-0.08, apex_y - 0.58, -3.10), c + Vector3(0.08, apex_y - 0.44, 3.10))

	# Cozy Nordic interior timber welcome benches along West & East lower eaves
	ml_op.begin("warm_timber")
	_box_bounds(ml_op, c + Vector3(-3.85, 0.0, -2.60), c + Vector3(-3.15, 0.44, 1.80))
	_add_col_bounds(_forest_decor_body, c + Vector3(-3.85, 0.0, -2.60), c + Vector3(-3.15, 0.44, 1.80))
	_box_bounds(ml_op, c + Vector3(-1.80, 0.0, -3.20), c + Vector3(1.80, 0.82, -2.55))
	_add_col_bounds(_forest_decor_body, c + Vector3(-1.80, 0.0, -3.20), c + Vector3(1.80, 0.82, -2.55))


## Shared helper for faceted geodesic ribbed glass dome with an open South portal (+Z).
func _build_ribbed_glass_dome(
	ml_op: RefCounted,
	ml_gl: RefCounted,
	center: Vector3,
	radius: float,
	drum_h: float,
	segs: int,
	rings: int,
	rib_mat: String,
	drum_mat: String,
	glass_mat: String,
	door_half_ang: float,
	door_clear_h: float,
	struct_body: StaticBody3D,
	decor_body: StaticBody3D
) -> void:
	var spring_y := center.y + drum_h
	# 1. Low drum wall & perimeter ring (skipping South doorway arc around angle = +PI/2!)
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var amid := (a0 + a1) * 0.5
		var south_diff := absf(wrapf(amid - PI * 0.5, -PI, PI))
		var in_door := south_diff < door_half_ang
		var p0 := Vector3(center.x + cos(a0) * radius, center.y, center.z + sin(a0) * radius)
		var p1 := Vector3(center.x + cos(a1) * radius, center.y, center.z + sin(a1) * radius)
		if not in_door:
			ml_op.begin(drum_mat)
			var seg_mid := (p0 + p1) * 0.5
			var tang := (p1 - p0).normalized()
			var out_n := Vector3(cos(amid), 0.0, sin(amid))
			var bas := Basis(tang, Vector3.UP, out_n)
			var slen := p0.distance_to(p1) + 0.08
			ml_op.box(Transform3D(bas, seg_mid + Vector3(0.0, drum_h * 0.5, 0.0)), Vector3(slen, drum_h, 0.22))
			if struct_body != null:
				_add_col(struct_body, seg_mid + Vector3(0.0, drum_h * 0.5, 0.0), Vector3(slen, drum_h, 0.24), bas)
			ml_op.begin(rib_mat)
			ml_op.beam(p0 + Vector3(0.0, drum_h, 0.0), p1 + Vector3(0.0, drum_h, 0.0), 0.09)

	# 2. Faceted geodesic/ribbed hemisphere
	for r in range(rings):
		var phi0 := (PI * 0.5) * float(r) / float(rings)
		var phi1 := (PI * 0.5) * float(r + 1) / float(rings)
		var r0 := cos(phi0) * radius
		var r1 := cos(phi1) * radius
		var y_r0 := spring_y + sin(phi0) * radius
		var y_r1 := spring_y + sin(phi1) * radius
		for i in range(segs):
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var amid := (a0 + a1) * 0.5
			var south_diff := absf(wrapf(amid - PI * 0.5, -PI, PI))
			# Leave clean walk-in door cutout on lower rings facing South (+Z)
			if south_diff < door_half_ang and y_r0 < center.y + door_clear_h - 0.12:
				continue
			var q00 := Vector3(center.x + cos(a0) * r0, y_r0, center.z + sin(a0) * r0)
			var q10 := Vector3(center.x + cos(a1) * r0, y_r0, center.z + sin(a1) * r0)
			var q11 := Vector3(center.x + cos(a1) * r1, y_r1, center.z + sin(a1) * r1)
			var q01 := Vector3(center.x + cos(a0) * r1, y_r1, center.z + sin(a0) * r1)
			var out_hint := ((q00 + q10 + q11 + q01) * 0.25 - Vector3(center.x, spring_y, center.z)).normalized()
			ml_gl.begin(glass_mat)
			if r == rings - 1:
				var apex := Vector3(center.x, spring_y + radius, center.z)
				_add_oriented_tri(ml_gl, q00, q10, apex, out_hint)
				ml_op.begin(rib_mat)
				ml_op.beam(q00, apex, 0.085)
				if decor_body != null:
					_add_convex_col(decor_body, PackedVector3Array([
						q00, q10, apex,
						q00 - out_hint * 0.14, q10 - out_hint * 0.14, apex - out_hint * 0.14
					]))
			else:
				_add_oriented_quad(ml_gl, q00, q10, q11, q01, out_hint)
				ml_op.begin(rib_mat)
				ml_op.beam(q00, q01, 0.085)
				ml_op.beam(q01, q11, 0.075)
				if decor_body != null:
					var bot_mid := (q00 + q10) * 0.5
					var top_mid := (q01 + q11) * 0.5
					var fmid := (bot_mid + top_mid) * 0.5
					var tang := (q10 - q00).normalized()
					var up_v := (top_mid - bot_mid).normalized()
					var fn := tang.cross(up_v).normalized()
					var fbas := Basis(tang, up_v, fn)
					_add_col(decor_body, fmid, Vector3(q00.distance_to(q10), bot_mid.distance_to(top_mid), 0.16), fbas)

	# Apex skylight lantern cap ring
	ml_op.begin(rib_mat)
	ml_op.ring(Vector3(center.x, spring_y + radius - 0.04, center.z), Vector3.UP, 0.42, 0.07, 16, 5)
	if decor_body != null:
		_add_col(decor_body, Vector3(center.x, spring_y + radius - 0.08, center.z), Vector3(0.90, 0.16, 0.90))


## FOREST_OBSERVATORY (-59.0, 4.1, 516.0) (8x6m, floor 4.1, door z=519.4):
## 现代极简森林透明圆穹观星台 — raised timber base + 360° wrap-around observation deck
## + faceted geodesic/ribbed transparent glass dome + interior minimalist brass/dark-steel
## astronomical telescope sculpture on central pedestal.
func _build_forest_observatory(ml_op: RefCounted, ml_gl: RefCounted, c: Vector3) -> void:
	var deck_r := 4.32     # stays x >= -63.32, keeping >= 1.65m clear of canopy_access_1 @ x=-65.0!
	var dome_r := 3.22

	# 1. Raised Nordic granite skirt + 360° circular warm timber observation deck (flush at y0)
	ml_op.begin("nordic_stone")
	ml_op.disc(c + Vector3(0.0, -0.58, 0.0), deck_r - 0.18, 0.88, 20)
	ml_op.begin("warm_timber")
	ml_op.disc(c + Vector3(0.0, -0.11, 0.0), deck_r, 0.22, 20)
	ml_op.begin("slate_seam")
	ml_op.ring(c + Vector3(0.0, -0.02, 0.0), Vector3.UP, deck_r + 0.02, 0.06, 28, 5)
	# Walkable outer deck ring colliders (surrounding preserved 8x6 core floor!)
	for k in range(12):
		var a := TAU * float(k) / 12.0
		var px := cos(a) * (deck_r - 0.65)
		var pz := sin(a) * (deck_r - 0.65)
		_add_col(_forest_struct_body, c + Vector3(px, -0.11, pz), Vector3(1.55, 0.22, 1.55), Basis(Vector3.UP, -a))

	# 360° minimalist observation deck guardrail (open South entry gap |dx| <= 1.55!)
	var rail_segs := 16
	for i in range(rail_segs):
		var a0 := TAU * float(i) / float(rail_segs)
		var a1 := TAU * float(i + 1) / float(rail_segs)
		var amid := (a0 + a1) * 0.5
		if absf(wrapf(amid - PI * 0.5, -PI, PI)) < 0.42:
			continue
		var p0 := c + Vector3(cos(a0) * (deck_r - 0.10), 0.0, sin(a0) * (deck_r - 0.10))
		var p1 := c + Vector3(cos(a1) * (deck_r - 0.10), 0.0, sin(a1) * (deck_r - 0.10))
		ml_op.begin("slate_seam")
		ml_op.beam(p0, p0 + Vector3(0.0, 0.96, 0.0), 0.07)
		ml_op.beam(p0 + Vector3(0.0, 0.48, 0.0), p1 + Vector3(0.0, 0.48, 0.0), 0.04)
		ml_op.begin("warm_timber")
		ml_op.beam(p0 + Vector3(0.0, 0.96, 0.0), p1 + Vector3(0.0, 0.96, 0.0), 0.08)
		var seg_mid := (p0 + p1) * 0.5
		var tang := (p1 - p0).normalized()
		var out_n := Vector3(cos(amid), 0.0, sin(amid))
		_add_col(_forest_decor_body, seg_mid + Vector3(0.0, 0.48, 0.0), Vector3(p0.distance_to(p1), 0.96, 0.12), Basis(tang, Vector3.UP, out_n))
		if i % 2 == 0:
			ml_op.begin("amber_glow")
			ml_op.box(Transform3D(Basis.IDENTITY, p0 + Vector3(0.0, 0.14, 0.0)), Vector3(0.10, 0.10, 0.10))

	# 2. Faceted Geodesic / Ribbed Transparent Glass Dome (radius 3.22m, apex y0 + 3.82m!)
	_build_ribbed_glass_dome(
		ml_op, ml_gl, c, dome_r, 0.62, 12, 4,
		"slate_seam", "nordic_spruce", "dome_glass",
		0.48, 2.75, _forest_struct_body, _forest_decor_body
	)

	# Crisp minimalist dark-steel South Entrance Vestibule Portal (2.8m wide x 2.75m clear!)
	var dhw := 1.42
	var dh := 2.75
	ml_op.begin("slate_seam")
	for sx: float in [-dhw, dhw]:
		_box_bounds(ml_op, c + Vector3(sx - 0.09, 0.0, 2.70), c + Vector3(sx + 0.09, dh, 3.42))
		_add_col_bounds(_forest_struct_body, c + Vector3(sx - 0.09, 0.0, 2.70), c + Vector3(sx + 0.09, dh, 3.42))
	_box_bounds(ml_op, c + Vector3(-dhw - 0.12, dh, 2.65), c + Vector3(dhw + 0.12, dh + 0.18, 3.55))
	_add_col_bounds(_forest_struct_body, c + Vector3(-dhw - 0.12, dh, 2.65), c + Vector3(dhw + 0.12, dh + 0.18, 3.55))
	ml_op.begin("warm_timber")
	_box_bounds(ml_op, c + Vector3(-dhw - 0.04, dh - 0.06, 2.72), c + Vector3(dhw + 0.04, dh, 3.48))
	ml_op.begin("amber_glow")
	_box_bounds(ml_op, c + Vector3(-1.15, dh - 0.08, 3.36), c + Vector3(1.15, dh - 0.03, 3.45))

	# 3. Interior Minimalist Brass / Dark-Steel Astronomical Telescope Sculpture on Central Pedestal
	# (floor_entries is at dx=+2.4, dz=+1.68 -> center pedestal radius 0.62m leaves wide circular gallery!)
	ml_op.begin("nordic_stone")
	ml_op.disc(c + Vector3(0.0, 0.08, -0.15), 0.72, 0.16, 16)
	ml_op.begin("amber_glow")
	ml_op.ring(c + Vector3(0.0, 0.16, -0.15), Vector3.UP, 0.68, 0.035, 24, 5)
	ml_op.begin("slate_seam")
	ml_op.cylinder(c + Vector3(0.0, 0.16, -0.15), c + Vector3(0.0, 1.38, -0.15), 0.24, 12, true)
	# Equatorial fork arms
	var pivot := c + Vector3(0.0, 1.62, -0.15)
	ml_op.beam(c + Vector3(-0.18, 1.32, -0.15), pivot + Vector3(-0.24, 0.04, 0.0), 0.07)
	ml_op.beam(c + Vector3( 0.18, 1.32, -0.15), pivot + Vector3( 0.24, 0.04, 0.0), 0.07)
	# Brushed brass main refractor optical tube aimed SE upward at 40° toward the starry sky!
	var aim_dir := Vector3(0.55, 0.66, 0.51).normalized()
	ml_op.begin("brass_accent")
	ml_op.cylinder(pivot - aim_dir * 0.72, pivot + aim_dir * 1.18, 0.145, 14, true)
	ml_op.cylinder(pivot + aim_dir * 1.18, pivot + aim_dir * 1.42, 0.175, 14, true) # dew shield
	ml_op.cylinder(pivot - aim_dir * 0.72, pivot - aim_dir * 0.96, 0.075, 10, true) # eyepiece
	# Brass meridian calibration ring + finder scope
	ml_op.ring(pivot, Vector3(0.65, 0.0, -0.76).normalized(), 0.44, 0.03, 24, 5)
	var finder_off := Vector3(-0.16, 0.20, 0.0)
	ml_op.cylinder(pivot + finder_off - aim_dir * 0.28, pivot + finder_off + aim_dir * 0.56, 0.045, 8, true)
	_add_col(_forest_decor_body, c + Vector3(0.0, 1.15, -0.15), Vector3(1.15, 2.30, 1.15))


## TREEHOUSE_1 (-44.0, 6.8, 480.0) (6.8x6.6m, canopy deck y=6.8 @ dz=+6.0):
## 经典北欧陡坡 A-Frame 树冠三角屋 — crisp steep triangular silhouette
## + upper triangular dormer window + cozy warm glow.
func _build_treehouse_1_aframe(ml_op: RefCounted, ml_gl: RefCounted, c: Vector3) -> void:
	var y0 := c.y        # 6.80
	var eave_x := 3.56   # clear of host tree trunk at dx=-4.60!
	var eave_y := 0.52
	var apex_y := eave_y + eave_x * 1.48 # ~56 deg steep triangle -> 5.79m above deck!
	var z_roof := 3.68
	var gable_z := 3.22

	# Steep charcoal slate A-frame slopes + standing-seam ribs
	var ridge_pt := c + Vector3(0.0, apex_y, 0.0)
	for side: float in [-1.0, 1.0]:
		var eave_pt := c + Vector3(side * eave_x, eave_y, 0.0)
		ml_op.begin("slate_roof")
		_add_sloped_slab(ml_op, eave_pt, ridge_pt, Vector3.BACK, z_roof * 2.0, 0.20, _forest_struct_body)
		ml_op.begin("slate_seam")
		for i in range(7):
			var rz := lerpf(-z_roof + 0.22, z_roof - 0.22, float(i) / 6.0)
			ml_op.beam(c + Vector3(side * eave_x, eave_y + 0.12, rz), c + Vector3(0.0, apex_y + 0.12, rz), 0.065)
	# Low dark-timber eave knee-walls anchoring floor edges
	ml_op.begin("dark_timber")
	for side: float in [-1.0, 1.0]:
		_box_bounds(ml_op, c + Vector3(side * 3.38 - 0.14, 0.0, -3.25), c + Vector3(side * 3.38 + 0.14, 0.60, 3.25))
		_add_col_bounds(_forest_struct_body, c + Vector3(side * 3.38 - 0.14, 0.0, -3.25), c + Vector3(side * 3.38 + 0.14, 0.60, 3.25))
	ml_op.begin("slate_seam")
	_box_bounds(ml_op, c + Vector3(-0.14, apex_y + 0.04, -z_roof - 0.04), c + Vector3(0.14, apex_y + 0.26, z_roof + 0.04))
	_add_col_bounds(_forest_struct_body, c + Vector3(-0.14, apex_y + 0.04, -z_roof - 0.04), c + Vector3(0.14, apex_y + 0.26, z_roof + 0.04))

	# Warm timber front & back A-frame gable trusses
	ml_op.begin("warm_timber")
	for gz: float in [-gable_z, gable_z]:
		ml_op.beam(c + Vector3(-3.36, 0.55, gz), c + Vector3(0.0, apex_y - 0.18, gz), 0.18)
		ml_op.beam(c + Vector3( 3.36, 0.55, gz), c + Vector3(0.0, apex_y - 0.18, gz), 0.18)

	# --- SOUTH GABLE (dz = +3.22): OPEN DOORWAY (2.7m wide x 2.7m tall) + FULL TRIANGULAR GLOWING GABLE ---
	var dhw := 1.35
	var dh := 2.70
	var x_dh := eave_x - (dh - eave_y) / 1.48 # ~2.09m
	# Flanking pale Nordic spruce cheek panels strictly bounded under the A-frame slope (zero poke-through!)
	ml_op.begin("nordic_spruce")
	for side: float in [-1.0, 1.0]:
		var x_in := side * dhw
		var x_mid := side * x_dh
		var x_out := side * 3.42
		_box_bounds(ml_op, c + Vector3(minf(x_in, x_mid), 0.0, gable_z - 0.09), c + Vector3(maxf(x_in, x_mid), dh, gable_z + 0.08))
		_box_bounds(ml_op, c + Vector3(minf(x_mid, x_out), 0.0, gable_z - 0.09), c + Vector3(maxf(x_mid, x_out), eave_y + 0.04, gable_z + 0.08))
		_add_tri_prism(ml_op,
			c + Vector3(x_mid, eave_y, gable_z),
			c + Vector3(x_out, eave_y, gable_z),
			c + Vector3(x_mid, dh, gable_z),
			Vector3.BACK, 0.16)
		_add_col_bounds(_forest_struct_body, c + Vector3(minf(x_in, x_mid), 0.0, gable_z - 0.10), c + Vector3(maxf(x_in, x_mid), dh, gable_z + 0.09))
	# Door frame lintel & upper triangular warm glass gable
	ml_op.begin("slate_seam")
	_box_bounds(ml_op, c + Vector3(-x_dh - 0.06, dh, gable_z - 0.09), c + Vector3(x_dh + 0.06, dh + 0.12, gable_z + 0.09))
	ml_gl.begin("warm_glass")
	var th1_sa := c + Vector3(-x_dh + 0.05, dh + 0.10, gable_z)
	var th1_sb := c + Vector3( x_dh - 0.05, dh + 0.10, gable_z)
	var th1_st := c + Vector3(0.0, apex_y - 0.22, gable_z)
	_add_tri_prism(ml_gl, th1_sa, th1_sb, th1_st, Vector3.BACK, 0.04)
	_add_convex_col(_forest_decor_body, PackedVector3Array([
		th1_sa - Vector3(0, 0, 0.05), th1_sb - Vector3(0, 0, 0.05), th1_st - Vector3(0, 0, 0.05),
		th1_sa + Vector3(0, 0, 0.05), th1_sb + Vector3(0, 0, 0.05), th1_st + Vector3(0, 0, 0.05)
	]))
	ml_op.begin("warm_timber")
	ml_op.beam(c + Vector3(0.0, dh + 0.10, gable_z + 0.02), c + Vector3(0.0, apex_y - 0.22, gable_z + 0.02), 0.10)
	ml_op.beam(c + Vector3(-1.10, dh + 1.40, gable_z + 0.02), c + Vector3(1.10, dh + 1.40, gable_z + 0.02), 0.08)

	# --- NORTH GABLE (dz = -3.22): NORDIC SPRUCE WALL + TALL TRIANGULAR FOREST WINDOW ---
	var n_sill := 1.35
	var x_nsill := eave_x - (n_sill - eave_y) / 1.48 # ~3.00m
	ml_op.begin("nordic_spruce")
	_box_bounds(ml_op, c + Vector3(-x_nsill, 0.0, -gable_z - 0.10), c + Vector3(x_nsill, n_sill, -gable_z + 0.09))
	for side: float in [-1.0, 1.0]:
		var x_s := side * x_nsill
		var x_m := side * x_dh
		var x_o := side * 3.42
		_box_bounds(ml_op, c + Vector3(minf(x_s, x_o), 0.0, -gable_z - 0.10), c + Vector3(maxf(x_s, x_o), eave_y + 0.04, -gable_z + 0.09))
		_add_tri_prism(ml_op,
			c + Vector3(x_s, eave_y, -gable_z),
			c + Vector3(x_o, eave_y, -gable_z),
			c + Vector3(x_s, n_sill, -gable_z),
			Vector3.FORWARD, 0.18)
		_add_tri_prism(ml_op,
			c + Vector3(x_m, n_sill, -gable_z),
			c + Vector3(x_s, n_sill, -gable_z),
			c + Vector3(x_m, dh, -gable_z),
			Vector3.FORWARD, 0.18)
	_add_col_bounds(_forest_struct_body, c + Vector3(-x_dh, 0.0, -gable_z - 0.10), c + Vector3(x_dh, dh, -gable_z + 0.10))
	_add_glass_wall_x(ml_op, ml_gl, c.x - x_dh + 0.04, c.x + x_dh - 0.04, c.z - gable_z, y0 + n_sill, y0 + dh, "slate_seam", "warm_glass", 1.15, null)
	ml_gl.begin("warm_glass")
	var th1_na := c + Vector3(-x_dh + 0.05, dh + 0.08, -gable_z)
	var th1_nb := c + Vector3( x_dh - 0.05, dh + 0.08, -gable_z)
	var th1_nt := c + Vector3(0.0, apex_y - 0.22, -gable_z)
	_add_tri_prism(ml_gl, th1_na, th1_nb, th1_nt, Vector3.FORWARD, 0.04)
	_add_convex_col(_forest_decor_body, PackedVector3Array([
		th1_na - Vector3(0, 0, 0.05), th1_nb - Vector3(0, 0, 0.05), th1_nt - Vector3(0, 0, 0.05),
		th1_na + Vector3(0, 0, 0.05), th1_nb + Vector3(0, 0, 0.05), th1_nt + Vector3(0, 0, 0.05)
	]))

	# --- SIGNATURE UPPER TRIANGULAR DORMER WINDOW POPPING OUT EAST ROOF SLOPE ---
	var dm_y0 := 2.45
	var dm_y1 := 4.35
	var dm_x0 := 0.92
	var dm_x1 := 3.25
	var dm_xm := (dm_x0 + dm_x1) * 0.5
	var dm_w := (dm_x1 - dm_x0) + 0.26
	var dm_hz := 1.08
	ml_op.begin("slate_roof")
	_add_sloped_slab(ml_op, c + Vector3(dm_xm, dm_y0 + 0.10, -dm_hz - 0.20), c + Vector3(dm_xm, dm_y1 + 0.18, 0.0), Vector3.RIGHT, dm_w, 0.14, _forest_struct_body)
	_add_sloped_slab(ml_op, c + Vector3(dm_xm, dm_y0 + 0.10,  dm_hz + 0.20), c + Vector3(dm_xm, dm_y1 + 0.18, 0.0), Vector3.RIGHT, dm_w, 0.14, _forest_struct_body)
	ml_op.begin("nordic_spruce")
	_box_bounds(ml_op, c + Vector3(2.10, dm_y0 - 0.14, -dm_hz), c + Vector3(dm_x1 - 0.04, dm_y0 + 0.10, dm_hz))
	_add_col_bounds(_forest_decor_body, c + Vector3(2.10, dm_y0 - 0.14, -dm_hz), c + Vector3(dm_x1 - 0.04, dm_y0 + 0.10, dm_hz))
	ml_op.begin("slate_seam")
	ml_op.beam(c + Vector3(dm_x1, dm_y0, -dm_hz), c + Vector3(dm_x1, dm_y1 + 0.06, 0.0), 0.09)
	ml_op.beam(c + Vector3(dm_x1, dm_y0,  dm_hz), c + Vector3(dm_x1, dm_y1 + 0.06, 0.0), 0.09)
	ml_op.beam(c + Vector3(dm_x1, dm_y0, -dm_hz), c + Vector3(dm_x1, dm_y0, dm_hz), 0.09)
	ml_gl.begin("warm_glass")
	var dm_a := c + Vector3(dm_x1 - 0.04, dm_y0 + 0.05, -dm_hz + 0.08)
	var dm_b := c + Vector3(dm_x1 - 0.04, dm_y0 + 0.05,  dm_hz - 0.08)
	var dm_t := c + Vector3(dm_x1 - 0.04, dm_y1 - 0.04, 0.0)
	_add_tri_prism(ml_gl, dm_a, dm_b, dm_t, Vector3.RIGHT, 0.04)
	_add_convex_col(_forest_decor_body, PackedVector3Array([
		dm_a - Vector3(0.05, 0, 0), dm_b - Vector3(0.05, 0, 0), dm_t - Vector3(0.05, 0, 0),
		dm_a + Vector3(0.05, 0, 0), dm_b + Vector3(0.05, 0, 0), dm_t + Vector3(0.05, 0, 0)
	]))

	# Cozy warm glow accents: apex interior glow bar + twin warm entry lanterns
	ml_op.begin("amber_glow")
	_box_bounds(ml_op, c + Vector3(-0.07, apex_y - 0.45, -2.60), c + Vector3(0.07, apex_y - 0.33, 2.60))
	_box_bounds(ml_op, c + Vector3(dm_x1 - 0.16, dm_y0 + 0.10, -0.68), c + Vector3(dm_x1 - 0.08, dm_y0 + 0.18, 0.68))
	for sx: float in [-1.62, 1.62]:
		ml_op.begin("slate_seam")
		_box_bounds(ml_op, c + Vector3(sx - 0.09, 1.72, gable_z + 0.08), c + Vector3(sx + 0.09, 2.10, gable_z + 0.22))
		ml_op.begin("amber_glow")
		_box_bounds(ml_op, c + Vector3(sx - 0.06, 1.78, gable_z + 0.12), c + Vector3(sx + 0.06, 2.04, gable_z + 0.25))


## TREEHOUSE_2 (-21.0, 8.8, 481.0) (6.8x6.6m, canopy deck y=8.8 @ dz=+6.0):
## 圆拱透明星空泡泡花房树屋 — circular timber platform + multi-ribbed translucent
## geodesic glass bubble dome + interior wooden planter shelves & lounge bench.
func _build_treehouse_2_bubble(ml_op: RefCounted, ml_gl: RefCounted, c: Vector3) -> void:
	var plat_r := 3.45 # clear of host tree trunk at dx=-4.60, meets front veranda smoothly at dz=+3.3!
	var dome_r := 3.12

	# Circular warm timber deck collar flush at y0 = 8.80
	ml_op.begin("warm_timber")
	ml_op.disc(c + Vector3(0.0, -0.10, 0.0), plat_r, 0.20, 20)
	ml_op.begin("dark_timber")
	ml_op.ring(c + Vector3(0.0, -0.02, 0.0), Vector3.UP, plat_r + 0.02, 0.06, 24, 5)

	# Multi-ribbed translucent geodesic glass bubble dome with warm bent-timber ribs!
	# 12 segments with door_half_ang=0.48 opens 60°..120° (3.12m clear width x 2.73m clear height!)
	_build_ribbed_glass_dome(
		ml_op, ml_gl, c, dome_r, 0.52, 12, 4,
		"warm_timber", "nordic_spruce", "dome_glass",
		0.48, 2.70, _forest_struct_body, _forest_decor_body
	)

	# Arched timber doorway portal facing South (+Z, 2.76m wide x 2.68m clear!)
	var dhw := 1.38
	var dh := 2.68
	ml_op.begin("warm_timber")
	for sx: float in [-dhw, dhw]:
		_box_bounds(ml_op, c + Vector3(sx - 0.09, 0.0, 2.62), c + Vector3(sx + 0.09, dh, 3.24))
		_add_col_bounds(_forest_struct_body, c + Vector3(sx - 0.09, 0.0, 2.62), c + Vector3(sx + 0.09, dh, 3.24))
	# Curved timber arch lintel above doorway
	ml_op.beam(c + Vector3(-dhw - 0.05, dh, 2.95), c + Vector3(-0.62, dh + 0.34, 2.95), 0.14)
	ml_op.beam(c + Vector3(-0.62, dh + 0.34, 2.95), c + Vector3(0.62, dh + 0.34, 2.95), 0.14)
	ml_op.beam(c + Vector3(0.62, dh + 0.34, 2.95), c + Vector3(dhw + 0.05, dh, 2.95), 0.14)
	_add_col_bounds(_forest_decor_body, c + Vector3(-dhw - 0.05, dh, 2.86), c + Vector3(dhw + 0.05, dh + 0.42, 3.04))

	# Hanging warm amber firefly pendant globe at zenith of bubble dome
	ml_op.begin("brass_accent")
	ml_op.cylinder(c + Vector3(0.0, 2.95, 0.0), c + Vector3(0.0, 3.55, 0.0), 0.03, 8, true)
	ml_op.begin("amber_glow")
	ml_op.disc(c + Vector3(0.0, 2.86, 0.0), 0.24, 0.26, 12)

	# Interior two-tier wooden botanical planter shelves along NW arc (clear of center & floor_entries dx=+2.04, dz=+1.85!)
	var shelf_angles := [-2.65, -2.15, -1.65]
	for ang: float in shelf_angles:
		var sp := c + Vector3(cos(ang) * 2.22, 0.0, sin(ang) * 2.22)
		var bas := Basis(Vector3.UP, -ang + PI * 0.5)
		ml_op.begin("warm_timber")
		ml_op.box(Transform3D(bas, sp + Vector3(0.0, 0.44, 0.0)), Vector3(1.05, 0.10, 0.56))
		ml_op.box(Transform3D(bas, sp + Vector3(0.0, 0.98, 0.0)), Vector3(0.92, 0.08, 0.42))
		for lx: float in [-0.42, 0.42]:
			ml_op.box(Transform3D(bas, sp + bas * Vector3(lx, 0.50, 0.0)), Vector3(0.07, 1.00, 0.07))
		# Botanical fern / moss greenery clusters resting on planter shelves
		ml_op.begin("botanical_green")
		ml_op.box(Transform3D(bas, sp + Vector3(0.0, 0.64, 0.0)), Vector3(0.86, 0.28, 0.38))
		ml_op.box(Transform3D(bas, sp + Vector3(0.0, 1.15, 0.0)), Vector3(0.72, 0.24, 0.28))
		_add_col(_forest_decor_body, sp + Vector3(0.0, 0.65, 0.0), Vector3(1.08, 1.30, 0.60), bas)

	# Cozy curved stargazing lounge bench along NE arc
	for ang_b: float in [-0.95, -0.35]:
		var bp := c + Vector3(cos(ang_b) * 2.18, 0.0, sin(ang_b) * 2.18)
		var bbas := Basis(Vector3.UP, -ang_b + PI * 0.5)
		ml_op.begin("nordic_spruce")
		ml_op.box(Transform3D(bbas, bp + Vector3(0.0, 0.22, 0.0)), Vector3(1.12, 0.44, 0.60))
		ml_op.begin("amber_glow")
		ml_op.box(Transform3D(bbas, bp + Vector3(0.0, 0.06, 0.0)), Vector3(0.88, 0.06, 0.64))
		_add_col(_forest_decor_body, bp + Vector3(0.0, 0.24, 0.0), Vector3(1.14, 0.48, 0.62), bbas)


## TREEHOUSE_3 (-39.0, 7.6, 501.0) (6.8x6.6m, canopy deck y=7.6 @ dz=+6.0):
## 不对称折面单坡北欧书屋 — tall asymmetric shed roof with clerestory glass band
## + vertical cedar louver screen + cantilevered reading bay window.
func _build_treehouse_3_shed(ml_op: RefCounted, ml_gl: RefCounted, c: Vector3) -> void:
	var y0 := c.y # 7.60
	var hw := 3.32
	var hd := 3.22
	var h_west := 3.05
	var h_east := 5.65

	# --- TALL ASYMMETRIC FOLDED MONO-PITCH SHED ROOF ---
	# Main upward-sloping dark slate plane from West (y0+3.05) to tall East crest (y0+5.65)
	var p_w := c + Vector3(-hw - 0.36, h_west - 0.08, 0.0)
	var p_e := c + Vector3( hw + 0.30, h_east, 0.0)
	ml_op.begin("slate_roof")
	_add_sloped_slab(ml_op, p_w, p_e, Vector3.BACK, (hd + 0.48) * 2.0, 0.22, _forest_struct_body)
	# Signature folded architectural lip turning downward on the East ridge overhang!
	var p_fold_tip := c + Vector3(hw + 0.96, h_east - 0.72, 0.0)
	ml_op.begin("slate_roof")
	_add_sloped_slab(ml_op, p_e + Vector3(-0.04, 0.02, 0.0), p_fold_tip, Vector3.BACK, (hd + 0.48) * 2.0, 0.18, _forest_struct_body)
	# Standing-seam roof ribs
	ml_op.begin("slate_seam")
	for i in range(7):
		var rz := lerpf(-hd - 0.26, hd + 0.26, float(i) / 6.0)
		ml_op.beam(c + Vector3(-hw - 0.32, h_west + 0.05, rz), c + Vector3(hw + 0.28, h_east + 0.12, rz), 0.065)

	# Exposed warm timber underside beams
	ml_op.begin("warm_timber")
	for rz: float in [-2.85, -0.95, 0.95, 2.85]:
		ml_op.beam(c + Vector3(-hw, h_west - 0.16, rz), c + Vector3(hw, h_east - 0.26, rz), 0.14)

	# --- SOLID NORTH WALL (BOOKSHELF BACKDROP) & WEST CEDAR-LOUVERED WALL ---
	ml_op.begin("nordic_spruce")
	# North lower wall up to h_west (clerestory glass triangle sits above!)
	_box_bounds(ml_op, c + Vector3(-hw, 0.0, -hd - 0.12), c + Vector3(hw, h_west, -hd + 0.10))
	_add_col_bounds(_forest_struct_body, c + Vector3(-hw, 0.0, -hd - 0.12), c + Vector3(hw, h_west, -hd + 0.10))
	# West wall lower timber wainscot + recessed glass behind vertical cedar louver screen
	_box_bounds(ml_op, c + Vector3(-hw - 0.12, 0.0, -hd), c + Vector3(-hw + 0.10, 0.85, hd))
	_add_col_bounds(_forest_struct_body, c + Vector3(-hw - 0.12, 0.0, -hd), c + Vector3(-hw + 0.10, h_west, hd))
	_add_glass_wall_z(ml_op, ml_gl, c.x - hw, c.z - hd + 0.15, c.z + hd - 0.15, y0 + 0.85, y0 + h_west - 0.08, "slate_seam", "warm_glass", 1.55, null)

	# Vertical Cedar Louver Screen along West facade (14 slender architectural fins!)
	ml_op.begin("warm_timber")
	for i in range(14):
		var lz := lerpf(-hd + 0.18, hd - 0.18, float(i) / 13.0)
		_box_bounds(ml_op, c + Vector3(-hw - 0.26, 0.08, lz - 0.04), c + Vector3(-hw - 0.12, h_west - 0.08, lz + 0.04))
	_add_col_bounds(_forest_decor_body, c + Vector3(-hw - 0.28, 0.08, -hd + 0.14), c + Vector3(-hw - 0.10, h_west - 0.08, hd - 0.14))

	# --- SOUTH ENTRY FACADE (dz = +3.22): WIDE 2.7m DOORWAY + SIDELIGHTS + UPPER CLERESTORY TRIANGLE ---
	var dhw := 1.35
	var dh := 2.75
	_add_glass_wall_x(ml_op, ml_gl, c.x - hw, c.x - dhw, c.z + hd, y0, y0 + dh, "slate_seam", "warm_glass", 1.0, _forest_struct_body)
	_add_glass_wall_x(ml_op, ml_gl, c.x + dhw, c.x + hw, c.z + hd, y0, y0 + dh, "slate_seam", "warm_glass", 1.0, _forest_struct_body)
	ml_op.begin("slate_seam")
	_box_bounds(ml_op, c + Vector3(-hw, dh, hd - 0.09), c + Vector3(hw, h_west, hd + 0.09))
	_add_col_bounds(_forest_struct_body, c + Vector3(-hw, dh, hd - 0.09), c + Vector3(hw, h_west, hd + 0.09))
	# South & North triangular clerestory glass bands under the tall mono-pitch roof!
	ml_gl.begin("warm_glass")
	var cl_s0 := c + Vector3(-hw + 0.08, h_west, hd)
	var cl_s1 := c + Vector3( hw - 0.08, h_west, hd)
	var cl_s2 := c + Vector3( hw - 0.08, h_east - 0.22, hd)
	var cl_n0 := c + Vector3(-hw + 0.08, h_west, -hd)
	var cl_n1 := c + Vector3( hw - 0.08, h_west, -hd)
	var cl_n2 := c + Vector3( hw - 0.08, h_east - 0.22, -hd)
	_add_tri_prism(ml_gl, cl_s0, cl_s1, cl_s2, Vector3.BACK, 0.04)
	_add_tri_prism(ml_gl, cl_n0, cl_n1, cl_n2, Vector3.FORWARD, 0.04)
	_add_convex_col(_forest_decor_body, PackedVector3Array([
		cl_s0 - Vector3(0, 0, 0.05), cl_s1 - Vector3(0, 0, 0.05), cl_s2 - Vector3(0, 0, 0.05),
		cl_s0 + Vector3(0, 0, 0.05), cl_s1 + Vector3(0, 0, 0.05), cl_s2 + Vector3(0, 0, 0.05)
	]))
	_add_convex_col(_forest_decor_body, PackedVector3Array([
		cl_n0 - Vector3(0, 0, 0.05), cl_n1 - Vector3(0, 0, 0.05), cl_n2 - Vector3(0, 0, 0.05),
		cl_n0 + Vector3(0, 0, 0.05), cl_n1 + Vector3(0, 0, 0.05), cl_n2 + Vector3(0, 0, 0.05)
	]))
	ml_op.begin("slate_seam")
	for mx: float in [-1.10, 1.10]:
		var mh := lerpf(h_west, h_east - 0.22, (mx + hw) / (hw * 2.0))
		ml_op.beam(c + Vector3(mx, h_west, hd), c + Vector3(mx, mh, hd), 0.08)
		ml_op.beam(c + Vector3(mx, h_west, -hd), c + Vector3(mx, mh, -hd), 0.08)

	# --- EAST CLERESTORY GLASS BAND + CANTILEVERED READING BAY WINDOW ---
	# Upper clerestory glass band spanning full East height (y0+2.90 -> h_east-0.22)
	_add_glass_wall_z(ml_op, ml_gl, c.x + hw, c.z - hd + 0.06, c.z + hd - 0.06, y0 + 2.86, y0 + h_east - 0.24, "slate_seam", "warm_glass", 1.60, _forest_decor_body)
	# Lower East corners flanking the cantilevered reading bay (dz in [-2.2, +0.9])
	ml_op.begin("nordic_spruce")
	_box_bounds(ml_op, c + Vector3(hw - 0.12, 0.0, -hd), c + Vector3(hw + 0.12, 2.86, -2.20))
	_box_bounds(ml_op, c + Vector3(hw - 0.12, 0.0,  0.90), c + Vector3(hw + 0.12, 2.86,  hd))
	_add_col_bounds(_forest_struct_body, c + Vector3(hw - 0.12, 0.0, -hd), c + Vector3(hw + 0.12, 2.86, -2.20))
	_add_col_bounds(_forest_struct_body, c + Vector3(hw - 0.12, 0.0,  0.90), c + Vector3(hw + 0.12, 2.86,  hd))

	# Cantilevered Reading Bay Window Box jutting +0.95m East into the canopy!
	var bx0 := hw
	var bx1 := hw + 0.96
	var bz0 := -2.20
	var bz1 := 0.90
	var by0 := 0.42
	var by1 := 2.74
	ml_op.begin("slate_seam")
	# Deep dark-steel cantilevered box frame (bottom, top, north/south cheeks)
	_box_bounds(ml_op, c + Vector3(bx0 - 0.06, by0 - 0.12, bz0 - 0.08), c + Vector3(bx1 + 0.06, by0, bz1 + 0.08))
	_box_bounds(ml_op, c + Vector3(bx0 - 0.06, by1, bz0 - 0.08), c + Vector3(bx1 + 0.06, by1 + 0.14, bz1 + 0.08))
	_add_col_bounds(_forest_struct_body, c + Vector3(bx0 - 0.06, by1, bz0 - 0.08), c + Vector3(bx1 + 0.06, by1 + 0.14, bz1 + 0.08))
	ml_op.begin("warm_timber")
	# Warm built-in wooden reading bench inside bay window!
	_box_bounds(ml_op, c + Vector3(bx0 - 0.18, by0, bz0), c + Vector3(bx1 - 0.06, by0 + 0.12, bz1))
	ml_op.begin("amber_glow")
	_box_bounds(ml_op, c + Vector3(bx1 - 0.14, by1 - 0.06, bz0 + 0.18), c + Vector3(bx1 - 0.06, by1, bz1 - 0.18))
	# 3-sided panoramic bay window glass (East, North, South)
	_add_glass_wall_z(ml_op, ml_gl, c.x + bx1, c.z + bz0, c.z + bz1, y0 + by0 + 0.06, y0 + by1, "slate_seam", "warm_glass", 1.55, _forest_decor_body)
	_add_glass_wall_x(ml_op, ml_gl, c.x + bx0, c.x + bx1, c.z + bz0, y0 + by0 + 0.06, y0 + by1, "slate_seam", "warm_glass", 1.0, _forest_decor_body)
	_add_glass_wall_x(ml_op, ml_gl, c.x + bx0, c.x + bx1, c.z + bz1, y0 + by0 + 0.06, y0 + by1, "slate_seam", "warm_glass", 1.0, _forest_decor_body)
	_add_col_bounds(_forest_decor_body, c + Vector3(bx0 - 0.16, 0.0, bz0), c + Vector3(bx1 + 0.08, by0 + 0.14, bz1))

	# Floor-to-ceiling built-in Nordic oak bookshelf along North interior wall (clear of floor_entries!)
	ml_op.begin("dark_timber")
	_box_bounds(ml_op, c + Vector3(-2.60, 0.0, -hd + 0.10), c + Vector3(2.20, 2.75, -hd + 0.56))
	ml_op.begin("warm_timber")
	for sh_y: float in [0.55, 1.15, 1.75, 2.35]:
		_box_bounds(ml_op, c + Vector3(-2.55, sh_y, -hd + 0.16), c + Vector3(2.15, sh_y + 0.07, -hd + 0.60))
	ml_op.begin("amber_glow")
	_box_bounds(ml_op, c + Vector3(-2.40, 2.74, -hd + 0.25), c + Vector3(2.00, 2.84, -hd + 0.45))
	_add_col_bounds(_forest_decor_body, c + Vector3(-2.60, 0.0, -hd + 0.10), c + Vector3(2.20, 2.75, -hd + 0.60))


## TREEHOUSE_4 (-17.0, 8.6, 501.0) (6.8x6.6m, canopy deck y=8.6 @ dz=+6.0):
## 双层错落林冠瞭望木亭屋 — open timber rain-shelter lower gallery
## + upper cantilevered glass lookout lantern facing East toward Coral Island & sea bridge!
func _build_treehouse_4_lookout(ml_op: RefCounted, ml_gl: RefCounted, c: Vector3) -> void:
	var y0 := c.y          # 8.60
	var y2 := y0 + 2.95    # 11.55 (2F lookout deck top)

	# --- 1F OPEN TIMBER RAIN-SHELTER LOWER GALLERY ---
	# 6 heavy warm-timber structural columns + diagonal wind braces (wide open South & East!)
	ml_op.begin("warm_timber")
	var cols_1f := [
		Vector2(-3.15, -3.05), Vector2(0.0, -3.05), Vector2(3.15, -3.05),
		Vector2(-3.15,  3.05), Vector2(3.15,  3.05), Vector2(3.15,  0.0),
	]
	for p2: Vector2 in cols_1f:
		_box_bounds(ml_op, c + Vector3(p2.x - 0.12, 0.0, p2.y - 0.12), c + Vector3(p2.x + 0.12, 2.86, p2.y + 0.12))
		_add_col(_forest_struct_body, c + Vector3(p2.x, 1.43, p2.y), Vector3(0.24, 2.86, 0.24))
	# Structural perimeter beams & knee braces supporting the cantilevered upper lantern
	_box_bounds(ml_op, c + Vector3(-3.30, 2.72, -3.18), c + Vector3(4.55, 2.95, -2.92))
	_box_bounds(ml_op, c + Vector3(-3.30, 2.72,  2.92), c + Vector3(4.55, 2.95,  3.18))
	_box_bounds(ml_op, c + Vector3(-3.28, 2.72, -3.18), c + Vector3(-3.02, 2.95, 3.18))
	_box_bounds(ml_op, c + Vector3( 3.02, 2.72, -3.18), c + Vector3( 3.28, 2.95, 3.18))
	_add_col_bounds(_forest_struct_body, c + Vector3(-3.30, 2.72, -3.18), c + Vector3(4.55, 2.95, -2.92))
	_add_col_bounds(_forest_struct_body, c + Vector3(-3.30, 2.72,  2.92), c + Vector3(4.55, 2.95,  3.18))
	_add_col_bounds(_forest_struct_body, c + Vector3(-3.28, 2.72, -3.18), c + Vector3(-3.02, 2.95, 3.18))
	_add_col_bounds(_forest_struct_body, c + Vector3( 3.02, 2.72, -3.18), c + Vector3( 3.28, 2.95, 3.18))
	# Dramatic diagonal timber cantilever struts thrusting East under the 2F lookout box!
	ml_op.begin("dark_timber")
	for sz: float in [-2.65, 2.65]:
		ml_op.beam(c + Vector3(3.15, 1.45, sz), c + Vector3(4.45, 2.78, sz), 0.16)
	# Partial West wind-shelter timber screen + North-East rain-shelter bench (clear of NW stair & SE entry!)
	ml_op.begin("nordic_spruce")
	_box_bounds(ml_op, c + Vector3(-3.25, 0.0, -3.05), c + Vector3(-3.05, 2.75, 1.35))
	_add_col_bounds(_forest_struct_body, c + Vector3(-3.25, 0.0, -3.05), c + Vector3(-3.05, 2.75, 1.35))
	ml_op.begin("warm_timber")
	_box_bounds(ml_op, c + Vector3(-0.85, 0.0, -2.95), c + Vector3(2.35, 0.44, -2.28))
	_add_col_bounds(_forest_decor_body, c + Vector3(-0.85, 0.0, -2.95), c + Vector3(2.35, 0.44, -2.28))

	# Compact walkable NW timber staircase climbing 1F (y0=8.60) -> 2F lookout deck (y2=11.55)
	# Runs along North-West side (dx=-2.65..-1.53, dz=+1.15 -> -1.93, generous 1.15m top landing!)
	var st_steps := 11
	var st_rise := 2.95 / float(st_steps)
	var st_run := 0.28
	var st_total_len := float(st_steps) * st_run
	var st_start := c + Vector3(-2.08, 0.0, 1.15)
	ml_op.begin("warm_timber")
	ml_op.stair_run(st_start, Vector3.FORWARD, st_steps, st_rise, st_run, 1.12)
	_add_ramp_collider(_forest_struct_body, st_start, Vector3.FORWARD, st_total_len, 2.95, 1.12)
	ml_op.begin("slate_seam")
	var fwd_st := Vector3(0.0, 2.95, -st_total_len).normalized()
	var up_st := Vector3.RIGHT.cross(fwd_st).normalized()
	var st_rail_bs := Basis(Vector3.RIGHT, up_st, -fwd_st)
	var st_slope_len := sqrt(st_total_len * st_total_len + 2.95 * 2.95) + 0.20
	for sx: float in [-0.58, 0.58]:
		ml_op.beam(st_start + Vector3(sx, 0.90, 0.0), st_start + Vector3(sx, 2.95 + 0.90, -st_total_len), 0.06)
		var rcs := CollisionShape3D.new()
		var rsh := BoxShape3D.new()
		rsh.size = Vector3(0.18, 1.06, st_slope_len)
		rcs.shape = rsh
		rcs.transform = Transform3D(st_rail_bs, st_start + Vector3(sx, 2.95 * 0.5 + 0.50, -st_total_len * 0.5))
		_forest_decor_body.add_child(rcs)

	# --- 2F OFFSET EAST-CANTILEVERED GLASS LOOKOUT LANTERN (FACING CORAL ISLAND & SEA BRIDGE!) ---
	# Upper floor slab offset +1.45m East (dx = -1.42..+4.65, dz = -2.85..+2.85, leaving NW stairwell cutout open!)
	ml_op.begin("warm_timber")
	_box_bounds(ml_op, c + Vector3(-1.42, 2.74, -2.85), c + Vector3(4.65, 2.95, 2.85))
	_add_col_bounds(_forest_struct_body, c + Vector3(-1.42, 2.74, -2.85), c + Vector3(4.65, 2.95, 2.85))
	# Generous landing bridge at top of NW stair (dx=-2.78..-1.42, dz=-3.05..-1.88) + safety rail
	_box_bounds(ml_op, c + Vector3(-2.78, 2.74, -3.05), c + Vector3(-1.42, 2.95, -1.88))
	_add_col_bounds(_forest_struct_body, c + Vector3(-2.78, 2.74, -3.05), c + Vector3(-1.42, 2.95, -1.88))
	ml_op.begin("slate_seam")
	_box_bounds(ml_op, c + Vector3(-2.78, 2.95, -3.05), c + Vector3(-1.38, 3.88, -2.95))
	_box_bounds(ml_op, c + Vector3(-2.78, 2.95, -3.05), c + Vector3(-2.68, 3.88, -1.88))
	_add_col_bounds(_forest_decor_body, c + Vector3(-2.78, 2.95, -3.05), c + Vector3(-1.38, 3.88, -2.95))
	_add_col_bounds(_forest_decor_body, c + Vector3(-2.78, 2.95, -3.05), c + Vector3(-2.68, 3.88, -1.88))
	# Lower rain-shelter ceiling canopy over the SW corner (dx=-3.40..-1.40, dz=+1.22..+3.35)
	ml_op.begin("slate_roof")
	_box_bounds(ml_op, c + Vector3(-3.45, 2.95, 1.22), c + Vector3(-1.42, 3.16, 3.35))
	_add_col_bounds(_forest_struct_body, c + Vector3(-3.45, 2.95, 1.22), c + Vector3(-1.42, 3.16, 3.35))

	# 2F Glowing Panoramic Glass Lookout Cube (dx=-1.35..+4.55, dz=-2.45..+2.45, y=y2..y2+2.68)
	var lan_h := 2.68
	var y_lan_top := y2 + lan_h
	# East panoramic full-bleed sea-view window wall (facing Coral Island & Sea Bridge!)
	_add_glass_wall_z(ml_op, ml_gl, c.x + 4.52, c.z - 2.42, c.z + 2.42, y2, y_lan_top, "slate_seam", "warm_glass", 1.62, _forest_decor_body)
	# North & South panoramic lookout glass walls
	_add_glass_wall_x(ml_op, ml_gl, c.x - 1.32, c.x + 4.52, c.z - 2.42, y2, y_lan_top, "slate_seam", "warm_glass", 1.95, _forest_decor_body)
	_add_glass_wall_x(ml_op, ml_gl, c.x - 1.32, c.x + 4.52, c.z + 2.42, y2, y_lan_top, "slate_seam", "warm_glass", 1.95, _forest_decor_body)
	# West lantern entry (open 1.62m wide at NW landing dz=-2.42..-0.80, slatted cedar screen on dz=-0.75..+2.42!)
	ml_op.begin("warm_timber")
	for i in range(9):
		var lz := lerpf(-0.72, 2.28, float(i) / 8.0)
		_box_bounds(ml_op, c + Vector3(-1.38, 2.98, lz - 0.045), c + Vector3(-1.24, 2.95 + lan_h - 0.06, lz + 0.045))
	_add_col_bounds(_forest_decor_body, c + Vector3(-1.40, 2.95, -0.78), c + Vector3(-1.22, 2.95 + lan_h, 2.42))

	# Cantilevered upward-tilted Nordic slate crown roof over the 2F lookout lantern (tilting UP toward East sea!)
	ml_op.begin("slate_roof")
	_add_sloped_slab(ml_op, c + Vector3(-2.10, 2.95 + lan_h + 0.06, 0.0), c + Vector3(5.22, 2.95 + lan_h + 0.62, 0.0), Vector3.BACK, 5.95, 0.22, _forest_struct_body)
	ml_op.begin("slate_seam")
	for i in range(6):
		var rz := lerpf(-2.70, 2.70, float(i) / 5.0)
		ml_op.beam(c + Vector3(-2.05, 2.95 + lan_h + 0.18, rz), c + Vector3(5.18, 2.95 + lan_h + 0.74, rz), 0.06)

	# Glowing amber lantern ceiling baffles & cantilevered soffit light (beacon toward Coral Island!)
	ml_op.begin("amber_glow")
	for bz: float in [-1.55, 0.0, 1.55]:
		ml_op.beam(c + Vector3(-1.05, 2.95 + lan_h - 0.08, bz), c + Vector3(4.30, 2.95 + lan_h + 0.26, bz), 0.09)
	_box_bounds(ml_op, c + Vector3(4.42, 2.74, -2.30), c + Vector3(4.58, 2.82, 2.30))
	# Sleek cantilevered timber viewing ledge + brass lookout spyglass facing East toward Coral Island!
	ml_op.begin("warm_timber")
	_box_bounds(ml_op, c + Vector3(3.92, 2.95 + 0.88, -1.65), c + Vector3(4.42, 2.95 + 0.96, 1.65))
	ml_op.begin("slate_seam")
	for sz: float in [-1.35, 0.0, 1.35]:
		_box_bounds(ml_op, c + Vector3(4.15, 2.95, sz - 0.04), c + Vector3(4.38, 2.95 + 0.88, sz + 0.04))
	ml_op.begin("brass_accent")
	ml_op.cylinder(c + Vector3(4.14, 2.95 + 0.96, 0.0), c + Vector3(4.14, 2.95 + 1.36, 0.0), 0.04, 8, true)
	ml_op.cylinder(c + Vector3(3.86, 2.95 + 1.38, 0.0), c + Vector3(4.42, 2.95 + 1.34, 0.0), 0.065, 10, true)
	_add_col_bounds(_forest_decor_body, c + Vector3(3.92, 2.95, -1.65), c + Vector3(4.42, 2.95 + 0.98, 1.65))
