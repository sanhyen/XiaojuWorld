extends Node3D
## 花霞城郭主楼 · 主岛次中心重塑（任务 Step 4）：
## - 保留并强化原花霞城郭主楼中枢地标 (-112.5, 7.4, 10.0, 30x24m, 7层 7.4..40.4m)，完全拆除左右配楼
##   (CASTLE_PAPER 纸木工房 / CASTLE_CLOTH 织染装配阁) 并改造为对称开放的「花霞西/东仪仗花庭」。
## - 主楼南大门直通主楼梯 CastleGrandStair (-112.5, 7.42, 24.5) 及两侧花庭连廊；1F 中心前厅预留宽阔无遮挡的
##   「中后期大型任务锚点大厅 (CastleHubQuestAnchor)」。
## - 内置「云霞升降阁」全透明鎏金观光升降梯：支持 E 一键 1F↔7F 顺滑直达、1~7 键指定楼层直达、T 一键星光瞬移，
##   及东翼双向折返步梯 (坡度 ~23.6°, 贯通 1F~7F 全部楼层且每层梯井/梯口均带实心楼板收口与护栏)。
## - 7 层空间主题完全差异化，7F 云顶摘星观景阁设为 360° 全开环望露台。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const UiTheme = preload("res://scripts/renewal/ui_theme.gd")

const CASTLE_POS := Vector3(-112.5, 7.4, 10.0)
const FLOOR_Y := [7.4, 12.9, 18.4, 23.9, 29.4, 34.9, 40.4]
const FLOOR_NAMES := [
	"1F · 一重山门仪仗大殿",
	"2F · 二重馆主私藏画苑",
	"3F · 三重星图秘卷书阁",
	"4F · 四重风铃清音长廊",
	"5F · 五重纸织百工典藏厅",
	"6F · 六重望海琉璃轩",
	"7F · 七重云顶摘星观景阁",
]
# Half-extents [hw, hd] per floor tier (1F..7F) creating grand stepped palace silhouette
const TIER_HALVES := [
	Vector2(15.0, 12.0),
	Vector2(15.0, 12.0),
	Vector2(13.6, 10.8),
	Vector2(13.6, 10.8),
	Vector2(12.2, 9.6),
	Vector2(12.2, 9.6),
	Vector2(11.4, 9.0),
]

# Elevator & stairwell exact coordinates (aligned with world_atlas floor_entries at (-103.5, fy, 16.72))
const ELEV_CENTER_XZ := Vector2(-112.5, 5.2)
const SHAFT_HOLE_MIN := Vector2(-114.9, 2.8)
const SHAFT_HOLE_MAX := Vector2(-110.1, 7.6)
const SHAFT_R := 2.25
const CAB_R := 1.88

const STAIR_HOLE_MIN := Vector2(-107.2, 4.4)
const STAIR_HOLE_MAX := Vector2(-100.6, 15.6)
const FLIGHT_UP_X := -102.2
const FLIGHT_DN_X := -105.4
const STAIR_WIDTH := 2.65
const STAIR_Z_SOUTH := 15.5
const STAIR_Z_NORTH := 8.8

const QUEST_ANCHOR_POS := Vector3(-112.5, 7.4, 15.6)
const FORECOURT_PORTAL_POS := Vector3(-120.0, 7.4, 23.5)

const WEST_PLAZA_CENTER := Vector2(-144.0, 10.0)
const EAST_PLAZA_CENTER := Vector2(-84.0, 10.0)

const ELEV_STEP_TIME := 0.55
const TELEPORT_DURATION := 0.72
const TELEPORT_SWAP_TIME := 0.34
const TELEPORT_FADE_DURATION := 0.40

var layer: Node
var player: CharacterBody3D
var base_pos: Vector3 = CASTLE_POS
var dock_bottom_clearance: float = 148.0

var _mats: Dictionary = {}
var _body: StaticBody3D
var _cab: AnimatableBody3D
var _cab_door_col: CollisionShape3D
var _cab_door_mesh: MeshInstance3D
var _quest_anchor: Node3D
var _wind_chimes: Array[Node3D] = []
var _beacon_orb: MeshInstance3D

var elevator_floor_idx: int = 0
var elevator_state: String = "idle" # idle, moving
var elevator_y: float = float(FLOOR_Y[0])
var _elev_from_y: float = float(FLOOR_Y[0])
var _elev_to_y: float = float(FLOOR_Y[0])
var _elev_target_idx: int = 0
var _elev_elapsed: float = 0.0
var _elev_duration: float = 2.6
var _elev_riding: bool = false
var _last_cab_y: float = float(FLOOR_Y[0])

var _teleport_active: bool = false
var _teleport_elapsed: float = 0.0
var _teleport_swapped: bool = false
var _teleport_target_idx: int = 0
var _teleport_dest: Vector3 = Vector3.ZERO
var _flash_fade_left: float = 0.0

var _portals: Array[Dictionary] = []

var _hud_layer: CanvasLayer
var _flash_rect: ColorRect
var _hud_panel: PanelContainer
var _hud_label: Label
var _btn_fast_ride: Button
var _btn_teleport: Button
var _floor_row: HBoxContainer
var _floor_btns: Array[Button] = []
var _toast_text: String = ""
var _toast_timer: float = 0.0

var _proc_pre: Node
var _proc_post: Node
var _guard_active: bool = false
var _saved_main_transitioning: bool = false
var _cleared_foliage: int = 0
var _stripped_extra_cols: int = 0


class _CastleCeilingPre extends Node:
	var owner_hub: Node3D
	func _process(_delta: float) -> void:
		if owner_hub != null and is_instance_valid(owner_hub):
			owner_hub._on_pre_main_process()


class _CastleCeilingPost extends Node:
	var owner_hub: Node3D
	func _process(_delta: float) -> void:
		if owner_hub != null and is_instance_valid(owner_hub):
			owner_hub._on_post_main_process()


func setup(owner_layer: Node) -> void:
	layer = owner_layer
	if layer != null:
		player = layer.get("player") as CharacterBody3D
	base_pos = CASTLE_POS
	elevator_y = float(FLOOR_Y[0])
	_last_cab_y = elevator_y
	add_to_group("castle_main_hub")
	set_meta("castle_main_hub", true)
	_init_mats()
	_install_main_guards()

	_body = StaticBody3D.new()
	_body.name = "CastleHubColliders"
	_body.collision_layer = 1
	_body.collision_mask = 0
	_tag_hub_node(_body)
	add_child(_body)

	_quest_anchor = Node3D.new()
	_quest_anchor.name = "CastleHubQuestAnchor"
	_quest_anchor.position = QUEST_ANCHOR_POS
	_quest_anchor.add_to_group("castle_hub_quest_anchor")
	add_child(_quest_anchor)

	_build_castle_plinth_and_wings()
	_build_castle_tiers()
	_build_switchback_stairs()
	_build_interiors()
	_build_elevator()
	_build_portals()
	_build_hud()
	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		# Castle hub clear zone X[-154..-74], Z[-4.5..26] -> Cell coords cx[-2..-1], cz[-1..0]
		disp.call("register_handler", 0, "castle_main_hub", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(-2, -1, 2, 2), false, false, true)
	else:
		_clear_overlapping_foliage()
		if get_tree() != null and not get_tree().node_added.is_connected(_on_node_added):
			get_tree().node_added.connect(_on_node_added)
	print("CASTLE_MAIN_HUB ready center=%s quest_anchor=%s cleared_foliage=%d portals=%d" % [
		str(CASTLE_POS), str(QUEST_ANCHOR_POS), _cleared_foliage, _portals.size()
	])


func get_quest_anchor() -> Vector3:
	return QUEST_ANCHOR_POS


func get_state() -> Dictionary:
	return {
		"center": CASTLE_POS,
		"quest_anchor": QUEST_ANCHOR_POS,
		"elevator_state": elevator_state,
		"elevator_floor_idx": elevator_floor_idx,
		"elevator_y": elevator_y,
		"teleport_active": _teleport_active,
		"portal_count": _portals.size(),
		"floors": FLOOR_Y.size(),
	}


func _install_main_guards() -> void:
	if layer != null and layer.get("main") != null:
		var main_node := layer.get("main") as Node
		main_node.process_priority = mini(main_node.process_priority, -20)
		var mp: int = main_node.process_priority
		_proc_pre = _CastleCeilingPre.new()
		_proc_pre.name = "CastleGuardPre"
		_proc_pre.process_priority = mp - 1
		_proc_pre.set("owner_hub", self)
		add_child(_proc_pre)
		_proc_post = _CastleCeilingPost.new()
		_proc_post.name = "CastleGuardPost"
		_proc_post.process_priority = mp + 1
		_proc_post.set("owner_hub", self)
		add_child(_proc_post)


func _on_pre_main_process() -> void:
	if layer == null or layer.get("main") == null:
		_guard_active = false
		return
	var active_ride := _teleport_active or (elevator_state == "moving" and _elev_riding)
	if not active_ride:
		_guard_active = false
		return
	var main_node := layer.get("main") as Node
	_saved_main_transitioning = bool(main_node.get("transitioning"))
	main_node.set("transitioning", true)
	_guard_active = true


func _on_post_main_process() -> void:
	if _guard_active and layer != null and layer.get("main") != null:
		(layer.get("main") as Node).set("transitioning", _saved_main_transitioning)
	_guard_active = false


func _tag_hub_node(n: Node) -> void:
	n.set_meta("_batch2_sky_done", true)
	n.set_meta("b3_mi_done", true)
	n.set_meta("b4_done", true)
	n.set_meta("ho_mesh_done", true)
	n.set_meta("ho_col_done", true)
	n.set_meta("castle_main_hub", true)
	n.add_to_group("castle_main_hub")


func _init_mats() -> void:
	_mats = {
		"stone": MCTex.get_cached_arch_mat("castle_stone", {
			"tex": "block/stone_bricks.png", "tint": Color(0.88, 0.86, 0.82), "scale": 1.45, "rough": 0.85,
		}),
		"marble": MCTex.get_cached_arch_mat("castle_marble", {
			"tex": "block/quartz_block_top.png", "tint": Color(0.95, 0.93, 0.89), "scale": 1.30, "rough": 0.68,
		}),
		"granite": MCTex.get_cached_arch_mat("castle_granite", {
			"tex": "block/polished_andesite.png", "tint": Color(0.80, 0.82, 0.86), "scale": 1.40, "rough": 0.78,
		}),
		"plaster": MCTex.get_cached_arch_mat("castle_plaster", {
			"tex": "block/sandstone_top.png", "tint": Color(0.96, 0.92, 0.85), "scale": 1.40, "rough": 0.82,
		}),
		"crimson": MCTex.get_cached_arch_mat("castle_crimson", {
			"tex": "block/crimson_planks.png", "tint": Color(0.76, 0.28, 0.24), "scale": 1.35, "rough": 0.74, "nocull": true,
		}),
		"wood": MCTex.get_cached_arch_mat("castle_wood", {
			"tex": "block/spruce_planks.png", "tint": Color(0.86, 0.72, 0.56), "scale": 1.45, "rough": 0.78, "nocull": true,
		}),
		"dark_wood": MCTex.get_cached_arch_mat("castle_dark_wood", {
			"tex": "block/dark_oak_planks.png", "tint": Color(0.68, 0.52, 0.40), "scale": 1.45, "rough": 0.82, "nocull": true,
		}),
		"jade_roof": MCTex.get_cached_arch_mat("castle_jade_roof", {
			"tex": "block/dark_prismarine.png", "tint": Color(0.32, 0.66, 0.64), "scale": 1.35, "rough": 0.64, "nocull": true,
		}),
		"gold": MCTex.get_cached_arch_mat("castle_gold", {
			"tex": "block/gold_block.png", "tint": Color(0.92, 0.78, 0.44), "scale": 1.25, "rough": 0.36, "metal": 0.42, "nocull": true,
		}),
		"flowerbed": MCTex.get_cached_arch_mat("castle_flowerbed", {
			"tex": "block/moss_block.png", "tint": Color(0.46, 0.70, 0.44), "scale": 1.25, "rough": 0.88,
		}),
		"blossom": MCTex.get_cached_arch_mat("castle_blossom", {
			"tex": "block/cherry_leaves.png", "tint": Color(0.96, 0.72, 0.82), "scale": 1.20, "rough": 0.80, "nocull": true,
		}),
		"glow": MCTex.get_cached_arch_mat("castle_glow", {
			"tex": "block/lantern.png", "tint": Color(1.0, 0.94, 0.74), "scale": 1.0, "rough": 0.35, "emit": 1.35, "nocull": true,
		}),
	}
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.66, 0.88, 0.96, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic = 0.14
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["glass"] = glass

	var portal_cyan := StandardMaterial3D.new()
	portal_cyan.albedo_color = Color("#ffd57a")
	portal_cyan.emission_enabled = true
	portal_cyan.emission = Color("#f2b64e")
	portal_cyan.emission_energy_multiplier = 1.65
	portal_cyan.roughness = 0.25
	portal_cyan.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["portal_gold"] = portal_cyan


func _height_at(x: float, z: float) -> float:
	if layer != null and layer.get("world") != null and (layer.get("world") as Node).has_method("height_at"):
		return float((layer.get("world") as Node).call("height_at", x, z))
	return 7.0


func _add_col_box(xf: Transform3D, size: Vector3, target_body: StaticBody3D = null) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	(target_body if target_body != null else _body).add_child(cs)


func _box(mb: MeshLib, mat: String, center: Vector3, size: Vector3, solid: bool = true, yaw: float = 0.0) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), center)
	mb.begin(mat)
	mb.box(xf, size, 0.45)
	if solid:
		_add_col_box(xf, size)


func _commit_mb(mb: MeshLib, node_name: String, shadows: bool = true) -> MeshInstance3D:
	var mesh := mb.build(_mats)
	if mesh == null or mesh.get_surface_count() == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.visibility_range_end = 480.0
	mi.visibility_range_end_margin = 30.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tag_hub_node(mi)
	add_child(mi)
	return mi


func _add_sign_label(pos: Vector3, txt: String, col: Color = Color("#fff4d8"), px: float = 0.0068, range_end: float = 70.0) -> void:
	var l := Label3D.new()
	l.text = txt
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 40
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 8
	l.outline_modulate = Color(0.10, 0.08, 0.14)
	l.visibility_range_end = range_end
	_tag_hub_node(l)
	add_child(l)


## Helper to subtract rectangular holes from a horizontal XZ floor plate [x0, x1] x [z0, z1]
func _build_floor_plate_with_holes(mb: MeshLib, mat: String, y_top: float, thick: float, x0: float, x1: float, z0: float, z1: float, holes: Array[Rect2]) -> void:
	var xs: Array[float] = [x0, x1]
	var zs: Array[float] = [z0, z1]
	for h in holes:
		if h.position.x > x0 and h.position.x < x1:
			xs.append(h.position.x)
		if h.end.x > x0 and h.end.x < x1:
			xs.append(h.end.x)
		if h.position.y > z0 and h.position.y < z1:
			zs.append(h.position.y)
		if h.end.y > z0 and h.end.y < z1:
			zs.append(h.end.y)
	xs.sort()
	zs.sort()
	var uniq_x: Array[float] = []
	for xv in xs:
		if uniq_x.is_empty() or absf(xv - uniq_x[-1]) > 0.04:
			uniq_x.append(xv)
	var uniq_z: Array[float] = []
	for zv in zs:
		if uniq_z.is_empty() or absf(zv - uniq_z[-1]) > 0.04:
			uniq_z.append(zv)
	for ix in range(uniq_x.size() - 1):
		for iz in range(uniq_z.size() - 1):
			var sx0 := uniq_x[ix]
			var sx1 := uniq_x[ix + 1]
			var sz0 := uniq_z[iz]
			var sz1 := uniq_z[iz + 1]
			var mx := (sx0 + sx1) * 0.5
			var mz := (sz0 + sz1) * 0.5
			var skip := false
			for h in holes:
				if mx > h.position.x and mx < h.end.x and mz > h.position.y and mz < h.end.y:
					skip = true
					break
			if skip:
				continue
			_box(mb, mat, Vector3(mx, y_top - thick * 0.5, mz), Vector3(sx1 - sx0, thick, sz1 - sz0), true)


func _build_grounded_terrace(mb: MeshLib, mat_top: String, mat_wall: String, min_x: float, max_x: float, min_z: float, max_z: float, top_y: float) -> void:
	var min_g := top_y - 0.5
	for sx in [min_x, (min_x + max_x) * 0.5, max_x]:
		for sz in [min_z, (min_z + max_z) * 0.5, max_z]:
			min_g = minf(min_g, _height_at(sx, sz))
	var bot_y := min_g - 1.8
	var h := maxf(1.2, top_y - bot_y)
	var cx := (min_x + max_x) * 0.5
	var cz := (min_z + max_z) * 0.5
	var w := max_x - min_x
	var d := max_z - min_z
	_box(mb, mat_wall, Vector3(cx, top_y - h * 0.5 - 0.16, cz), Vector3(w, h - 0.16, d), true)
	_box(mb, mat_top, Vector3(cx, top_y - 0.12, cz), Vector3(w + 0.12, 0.24, d + 0.12), true)


# ==============================================================================
# 1. Grounded Central Plinth + East/West Ceremonial Floral Plazas (Replacing Wings)
# ==============================================================================
func _build_castle_plinth_and_wings() -> void:
	var mb := MeshLib.new()
	var y1 := float(FLOOR_Y[0])

	# Central palace podium (x: -129.0..-96.0, z: -3.2..22.5) + Grand South Forecourt (-131.5..-93.5, z: 22.0..25.4)
	_build_grounded_terrace(mb, "marble", "stone", -129.0, -96.0, -3.2, 22.5, y1)
	_build_grounded_terrace(mb, "granite", "stone", -131.5, -93.5, 22.0, 25.4, y1)
	# Octagonal inlaid gold compass centerpiece marker at Quest Atrium (-112.5, 7.4, 15.6) — totally flush (0.015m)
	_box(mb, "gold", Vector3(QUEST_ANCHOR_POS.x, y1 - 0.015, QUEST_ANCHOR_POS.z), Vector3(4.6, 0.04, 4.6), false)
	_box(mb, "marble", Vector3(QUEST_ANCHOR_POS.x, y1 - 0.005, QUEST_ANCHOR_POS.z), Vector3(4.1, 0.04, 4.1), false)

	# Symmetrical East & West Ceremonial Floral Plazas over demolished CASTLE_PAPER & CASTLE_CLOTH
	var wing_specs := [
		{"name": "花霞西仪仗花庭", "cx": WEST_PLAZA_CENTER.x, "cz": WEST_PLAZA_CENTER.y, "side_sgn": -1.0, "link_x0": -144.0, "link_x1": -129.0, "gazebo_x": -150.2},
		{"name": "花霞东仪仗花庭", "cx": EAST_PLAZA_CENTER.x, "cz": EAST_PLAZA_CENTER.y, "side_sgn": 1.0, "link_x0": -96.0, "link_x1": -84.0, "gazebo_x": -77.8},
	]
	for ws in wing_specs:
		var wcx := float(ws["cx"])
		var wcz := float(ws["cz"])
		var sgn := float(ws["side_sgn"])
		var gx := float(ws["gazebo_x"])
		# Main 18m x 20m plaza pad (x: wcx +- 9.0, z: 0..20) + South approach plaza (z: 20..25.4)
		_build_grounded_terrace(mb, "granite", "stone", wcx - 9.0, wcx + 9.0, 0.0, 20.2, y1)
		_build_grounded_terrace(mb, "granite", "stone", wcx - 8.2, wcx + 8.2, 20.0, 25.4, y1)
		# Two cross-axes connecting cleanly into CASTLE_MAIN (South promenade z=21.2..24.8 + Garden bridge at z=10.0)
		var lx0 := float(ws["link_x0"])
		var lx1 := float(ws["link_x1"])
		_build_grounded_terrace(mb, "marble", "stone", lx0, lx1, 21.0, 25.0, y1)
		_build_grounded_terrace(mb, "marble", "stone", lx0, lx1, 7.6, 12.4, y1)

		# Guardrails along North cliff (z=0.1) & outer East/West cliff edges (leaving Castle-facing inner & South open!)
		_build_balustrade_span(mb, Vector3(wcx - 8.8, y1, 0.25), Vector3(wcx + 8.8, y1, 0.25), "stone", "crimson")
		var outer_x := wcx + sgn * 8.75
		_build_balustrade_span(mb, Vector3(outer_x, y1, 0.25), Vector3(outer_x, y1, 24.8), "stone", "crimson")

		# 4 Low corner flowerbed planters (clear wide cross aisles along z=10 & x=wcx!)
		for fx_off in [-4.8, 4.8]:
			for fz_off in [-5.6, 5.2]:
				var fpos := Vector3(wcx + float(fx_off), y1, wcz + float(fz_off))
				_box(mb, "stone", fpos + Vector3(0.0, 0.26, 0.0), Vector3(3.4, 0.52, 3.4), true)
				_box(mb, "flowerbed", fpos + Vector3(0.0, 0.48, 0.0), Vector3(2.9, 0.18, 2.9), false)
				_box(mb, "blossom", fpos + Vector3(0.0, 0.72, 0.0), Vector3(2.0, 0.42, 2.0), false)
		# Central low lantern plinth & commemorative stele facing CASTLE_MAIN
		_box(mb, "marble", Vector3(wcx, y1 + 0.22, wcz - 0.4), Vector3(2.2, 0.44, 2.2), true)
		_box(mb, "stone", Vector3(wcx, y1 + 0.95, wcz - 0.4), Vector3(0.56, 1.10, 0.56), true)
		_box(mb, "glow", Vector3(wcx, y1 + 1.72, wcz - 0.4), Vector3(0.46, 0.46, 0.46), false)
		# Corner open timber gazebo pavilion at outer edge (low silhouette <= 3.9m so 7-tier main palace dominates!)
		_box(mb, "wood", Vector3(gx, y1 + 0.14, wcz), Vector3(4.2, 0.28, 4.4), true)
		for cx_p in [-1.75, 1.75]:
			for cz_p in [-1.85, 1.85]:
				_box(mb, "crimson", Vector3(gx + float(cx_p), y1 + 1.65, wcz + float(cz_p)), Vector3(0.24, 3.05, 0.24), true)
		_box(mb, "jade_roof", Vector3(gx, y1 + 3.30, wcz), Vector3(4.9, 0.34, 5.1), false)
		_box(mb, "gold", Vector3(gx, y1 + 3.60, wcz), Vector3(0.45, 0.35, 0.45), false)
		_box(mb, "glow", Vector3(gx, y1 + 2.95, wcz), Vector3(0.45, 0.32, 0.45), false)
		_box(mb, "wood", Vector3(gx, y1 + 0.46, wcz), Vector3(1.8, 0.42, 0.7), true)
		_add_sign_label(Vector3(wcx, y1 + 2.45, wcz - 0.4), "%s\n纪念花霞工艺坊旧址" % str(ws["name"]), Color("#ffecc7"), 0.0058, 52.0)

	# Guardrails on exposed gap between Castle East/West walls and bridges
	_build_balustrade_span(mb, Vector3(-131.5, y1, 25.15), Vector3(-115.6, y1, 25.15), "stone", "gold")
	_build_balustrade_span(mb, Vector3(-109.4, y1, 25.15), Vector3(-93.5, y1, 25.15), "stone", "gold")

	# Two monumental crimson-gold lantern pillars flanking the 5.6m main South entrance
	for sx in [-3.4, 3.4]:
		var lp := Vector3(CASTLE_POS.x + float(sx), y1, 24.4)
		_box(mb, "marble", lp + Vector3(0.0, 0.45, 0.0), Vector3(0.85, 0.90, 0.85), true)
		_box(mb, "crimson", lp + Vector3(0.0, 2.15, 0.0), Vector3(0.42, 2.55, 0.42), true)
		_box(mb, "glow", lp + Vector3(0.0, 3.62, 0.0), Vector3(0.56, 0.56, 0.56), false)
		_box(mb, "jade_roof", lp + Vector3(0.0, 4.02, 0.0), Vector3(1.05, 0.24, 1.05), false)

	_commit_mb(mb, "CastlePlinthAndPlazas")


func _build_balustrade_span(mb: MeshLib, p0: Vector3, p1: Vector3, post_mat: String, rail_mat: String) -> void:
	var d := p1 - p0
	var length := Vector2(d.x, d.z).length()
	if length < 0.25:
		return
	var yaw := atan2(d.x, d.z)
	var mid := (p0 + p1) * 0.5
	_box(mb, rail_mat, mid + Vector3(0.0, 0.98, 0.0), Vector3(0.18, 0.14, length + 0.06), false, yaw)
	_box(mb, post_mat, mid + Vector3(0.0, 0.34, 0.0), Vector3(0.14, 0.68, length + 0.04), false, yaw)
	_add_col_box(Transform3D(Basis(Vector3.UP, yaw), mid + Vector3(0.0, 0.65, 0.0)), Vector3(0.24, 1.32, length + 0.06))
	var posts := maxi(2, ceili(length / 3.2) + 1)
	for i in range(posts):
		var pt := p0.lerp(p1, float(i) / float(posts - 1))
		_box(mb, post_mat, pt + Vector3(0.0, 0.54, 0.0), Vector3(0.24, 1.08, 0.24), false, yaw)


# ==============================================================================
# 2. 7-Tier Palace Shell, Cutout Floor Slabs, Balconies & Cloud-Top Crown Roof
# ==============================================================================
func _build_castle_tiers() -> void:
	var mb := MeshLib.new()
	var holes: Array[Rect2] = [
		Rect2(SHAFT_HOLE_MIN, SHAFT_HOLE_MAX - SHAFT_HOLE_MIN),
		Rect2(STAIR_HOLE_MIN, STAIR_HOLE_MAX - STAIR_HOLE_MIN),
	]

	for fi in range(FLOOR_Y.size()):
		var fy := float(FLOOR_Y[fi])
		var hvec: Vector2 = TIER_HALVES[fi]
		var hw := hvec.x
		var hd := hvec.y
		var x0 := CASTLE_POS.x - hw
		var x1 := CASTLE_POS.x + hw
		var z0 := CASTLE_POS.z - hd
		var z1 := CASTLE_POS.z + hd
		var ceil_h := 5.50

		# Floor slab (2F..7F with elevator shaft + stair cutouts; 1F rests on marble plinth)
		if fi > 0:
			var slab_mat := "wood" if (fi % 2 == 1) else "marble"
			_build_floor_plate_with_holes(mb, slab_mat, fy, 0.38, x0 + 0.1, x1 - 0.1, z0 + 0.1, z1 - 0.1, holes)
			# Protective stairwell guardrails on West, North & East sides of stair hole;
			# 7F (top floor) also seals the unused East half (-103.90..-100.52) on South!
			_build_balustrade_span(mb, Vector3(STAIR_HOLE_MIN.x - 0.08, fy, STAIR_HOLE_MIN.y - 0.08), Vector3(STAIR_HOLE_MIN.x - 0.08, fy, STAIR_HOLE_MAX.y), "dark_wood", "gold")
			_build_balustrade_span(mb, Vector3(STAIR_HOLE_MIN.x - 0.08, fy, STAIR_HOLE_MIN.y - 0.08), Vector3(STAIR_HOLE_MAX.x + 0.08, fy, STAIR_HOLE_MIN.y - 0.08), "dark_wood", "gold")
			_build_balustrade_span(mb, Vector3(STAIR_HOLE_MAX.x + 0.08, fy, STAIR_HOLE_MIN.y - 0.08), Vector3(STAIR_HOLE_MAX.x + 0.08, fy, STAIR_HOLE_MAX.y), "dark_wood", "gold")
			if fi == FLOOR_Y.size() - 1:
				_build_balustrade_span(mb, Vector3(-103.90, fy, STAIR_HOLE_MAX.y + 0.06), Vector3(STAIR_HOLE_MAX.x + 0.08, fy, STAIR_HOLE_MAX.y + 0.06), "dark_wood", "gold")
			else:
				_build_balustrade_span(mb, Vector3(-104.04, fy, STAIR_HOLE_MAX.y + 0.06), Vector3(-103.54, fy, STAIR_HOLE_MAX.y + 0.06), "dark_wood", "gold")
			# Protective shaft surround on N, W, E of elevator opening (South open for boarding!)
			_build_balustrade_span(mb, Vector3(SHAFT_HOLE_MIN.x, fy, SHAFT_HOLE_MIN.y), Vector3(SHAFT_HOLE_MIN.x, fy, SHAFT_HOLE_MAX.y), "crimson", "gold")
			_build_balustrade_span(mb, Vector3(SHAFT_HOLE_MIN.x, fy, SHAFT_HOLE_MIN.y), Vector3(SHAFT_HOLE_MAX.x, fy, SHAFT_HOLE_MIN.y), "crimson", "gold")
			_build_balustrade_span(mb, Vector3(SHAFT_HOLE_MAX.x, fy, SHAFT_HOLE_MIN.y), Vector3(SHAFT_HOLE_MAX.x, fy, SHAFT_HOLE_MAX.y), "crimson", "gold")

		# 7F Cloud-Top Open-Air Observatory Terrace vs Enclosed Tiers (1F..6F)
		if fi == FLOOR_Y.size() - 1:
			# 360-degree safety stone-and-gold balustrades around 7F perimeter
			_build_balustrade_span(mb, Vector3(x0 + 0.15, fy, z0 + 0.15), Vector3(x1 - 0.15, fy, z0 + 0.15), "stone", "gold")
			_build_balustrade_span(mb, Vector3(x0 + 0.15, fy, z1 - 0.15), Vector3(x1 - 0.15, fy, z1 - 0.15), "stone", "gold")
			_build_balustrade_span(mb, Vector3(x0 + 0.15, fy, z0 + 0.15), Vector3(x0 + 0.15, fy, z1 - 0.15), "stone", "gold")
			_build_balustrade_span(mb, Vector3(x1 - 0.15, fy, z0 + 0.15), Vector3(x1 - 0.15, fy, z1 - 0.15), "stone", "gold")
			# 4 Corner cornerstones + 8 open crimson pavilion pillars holding the upturned palace crown
			for px in [x0 + 0.5, x1 - 0.5]:
				for pz in [z0 + 0.5, z1 - 0.5]:
					_box(mb, "crimson", Vector3(float(px), fy + 2.4, float(pz)), Vector3(0.45, 4.8, 0.45), true)
					_box(mb, "glow", Vector3(float(px), fy + 4.95, float(pz)), Vector3(0.42, 0.42, 0.42), false)
			for px in [CASTLE_POS.x - 5.8, CASTLE_POS.x + 5.8]:
				for pz in [CASTLE_POS.z - 4.6, CASTLE_POS.z + 4.6]:
					_box(mb, "crimson", Vector3(float(px), fy + 3.05, float(pz)), Vector3(0.48, 6.1, 0.48), true)
					_box(mb, "gold", Vector3(float(px), fy + 0.35, float(pz)), Vector3(0.76, 0.70, 0.76), true)
			# Double-tier upturned jade & gold palace canopy overhead (y = 46.5 .. 52.0m)
			_box(mb, "crimson", Vector3(CASTLE_POS.x, fy + 6.1, CASTLE_POS.z), Vector3(hw * 2.0 + 1.4, 0.42, hd * 2.0 + 1.4), true)
			_box(mb, "jade_roof", Vector3(CASTLE_POS.x, fy + 6.75, CASTLE_POS.z), Vector3(hw * 2.0 + 3.6, 0.85, hd * 2.0 + 3.6), false)
			_box(mb, "gold", Vector3(CASTLE_POS.x, fy + 7.25, CASTLE_POS.z), Vector3(13.2, 0.65, 10.6), false)
			_box(mb, "jade_roof", Vector3(CASTLE_POS.x, fy + 8.35, CASTLE_POS.z), Vector3(11.6, 1.55, 9.0), false)
			_box(mb, "gold", Vector3(CASTLE_POS.x, fy + 9.40, CASTLE_POS.z), Vector3(6.2, 0.70, 4.4), false)
			_box(mb, "gold", Vector3(CASTLE_POS.x, fy + 10.75, CASTLE_POS.z), Vector3(0.55, 2.20, 0.55), false)
			break

		# Perimeter structural crimson pillars
		for ix in range(5):
			var px := lerpf(x0 + 0.45, x1 - 0.45, float(ix) / 4.0)
			for sz_v in [z0 + 0.45, z1 - 0.45]:
				if fi == 0 and sz_v > CASTLE_POS.z and absf(px - CASTLE_POS.x) < 3.2:
					continue
				_box(mb, "crimson", Vector3(px, fy + ceil_h * 0.5, float(sz_v)), Vector3(0.52, ceil_h, 0.52), true)
		for pz_v in [CASTLE_POS.z - hd * 0.38, CASTLE_POS.z + hd * 0.38]:
			for sx_v in [x0 + 0.45, x1 - 0.45]:
				_box(mb, "crimson", Vector3(float(sx_v), fy + ceil_h * 0.5, float(pz_v)), Vector3(0.52, ceil_h, 0.52), true)

		# South Facade walls: 1F has wide 5.6m ceremonial doorway + arched windows; upper floors have panoramic window bays & balcony doors
		if fi == 0:
			# West & East solid lower walls + wide translucent glazing bands
			for sx_v in [-1.0, 1.0]:
				var sgn := float(sx_v)
				var wing_w := hw - 3.6
				var wx := CASTLE_POS.x + sgn * (3.6 + wing_w * 0.5)
				_box(mb, "plaster", Vector3(wx, fy + 1.0, z1 - 0.25), Vector3(wing_w, 2.0, 0.44), true)
				_box(mb, "glass", Vector3(wx, fy + 2.85, z1 - 0.25), Vector3(wing_w - 0.8, 1.7, 0.14), true)
				_box(mb, "plaster", Vector3(wx, fy + 4.6, z1 - 0.25), Vector3(wing_w, 1.8, 0.44), true)
			# Grand lintel plaque & upturned portico canopy above 1F main gate
			_box(mb, "crimson", Vector3(CASTLE_POS.x, fy + 4.55, z1 + 0.15), Vector3(7.4, 1.5, 0.85), true)
			_box(mb, "jade_roof", Vector3(CASTLE_POS.x, fy + 5.10, z1 + 1.15), Vector3(9.2, 0.55, 2.6), false)
			_box(mb, "gold", Vector3(CASTLE_POS.x, fy + 4.45, z1 + 0.62), Vector3(4.2, 0.72, 0.18), false)
			# 1F West & East garden doors opening straight to Floral Plazas (z = 10 +- 2.2)
			for sx_v in [-1.0, 1.0]:
				var wx := x0 + 0.25 if float(sx_v) < 0.0 else x1 - 0.25
				for side_z in [-1.0, 1.0]:
					var seg_z := CASTLE_POS.z + float(side_z) * 7.2
					_box(mb, "plaster", Vector3(wx, fy + ceil_h * 0.5, seg_z), Vector3(0.44, ceil_h, 9.2), true)
				_box(mb, "crimson", Vector3(wx, fy + 4.4, CASTLE_POS.z), Vector3(0.54, 2.2, 4.6), true)
		else:
			# Upper floors (2F..6F): solid plaster/glass perimeter with balcony doorway openings at South (x=CASTLE_POS.x) on setback tiers 2F/4F/6F
			var has_balcony := (fi == 1 or fi == 3 or fi == 5)
			for wall_z in [z0 + 0.25, z1 - 0.25]:
				var wzf: float = float(wall_z)
				var is_south: bool = wzf > CASTLE_POS.z
				if is_south and has_balcony:
					for sx_v in [-1.0, 1.0]:
						var wx := CASTLE_POS.x + float(sx_v) * (hw * 0.5 + 1.4)
						var bw := hw - 2.8
						_box(mb, "plaster", Vector3(wx, fy + 0.9, wzf), Vector3(bw, 1.8, 0.40), true)
						_box(mb, "glass", Vector3(wx, fy + 2.8, wzf), Vector3(bw - 0.4, 2.0, 0.14), true)
						_box(mb, "plaster", Vector3(wx, fy + 4.6, wzf), Vector3(bw, 1.8, 0.40), true)
					_box(mb, "crimson", Vector3(CASTLE_POS.x, fy + 4.65, wzf), Vector3(5.6, 1.7, 0.48), true)
				else:
					_box(mb, "plaster", Vector3(CASTLE_POS.x, fy + 0.9, wzf), Vector3(hw * 2.0 - 0.2, 1.8, 0.40), true)
					_box(mb, "glass", Vector3(CASTLE_POS.x, fy + 2.8, wzf), Vector3(hw * 2.0 - 1.2, 2.0, 0.14), true)
					_box(mb, "plaster", Vector3(CASTLE_POS.x, fy + 4.6, wzf), Vector3(hw * 2.0 - 0.2, 1.8, 0.40), true)
			for wall_x in [x0 + 0.25, x1 - 0.25]:
				var wxf: float = float(wall_x)
				_box(mb, "plaster", Vector3(wxf, fy + 0.9, CASTLE_POS.z), Vector3(0.40, 1.8, hd * 2.0 - 0.2), true)
				_box(mb, "glass", Vector3(wxf, fy + 2.8, CASTLE_POS.z), Vector3(0.14, 2.0, hd * 2.0 - 1.2), true)
				_box(mb, "plaster", Vector3(wxf, fy + 4.6, CASTLE_POS.z), Vector3(0.40, 1.8, hd * 2.0 - 0.2), true)

		# Wrap-around viewing balcony apron + balustrade on 2F (fi=1), 4F (fi=3), 6F (fi=5) + sweeping eave trims
		if fi == 1 or fi == 3 or fi == 5:
			var b_out := 2.15
			var bx0 := x0 - b_out
			var bx1 := x1 + b_out
			var bz0 := z0 - b_out
			var bz1 := z1 + b_out
			# Perimeter walkway strips cleanly outside the wall
			_box(mb, "wood", Vector3(CASTLE_POS.x, fy - 0.16, bz1 - b_out * 0.5), Vector3((hw + b_out) * 2.0, 0.32, b_out), true)
			_box(mb, "wood", Vector3(CASTLE_POS.x, fy - 0.16, bz0 + b_out * 0.5), Vector3((hw + b_out) * 2.0, 0.32, b_out), true)
			_box(mb, "wood", Vector3(bx0 + b_out * 0.5, fy - 0.16, CASTLE_POS.z), Vector3(b_out, 0.32, hd * 2.0), true)
			_box(mb, "wood", Vector3(bx1 - b_out * 0.5, fy - 0.16, CASTLE_POS.z), Vector3(b_out, 0.32, hd * 2.0), true)
			_build_balustrade_span(mb, Vector3(bx0 + 0.1, fy, bz1 - 0.1), Vector3(bx1 - 0.1, fy, bz1 - 0.1), "crimson", "gold")
			_build_balustrade_span(mb, Vector3(bx0 + 0.1, fy, bz0 + 0.1), Vector3(bx1 - 0.1, fy, bz0 + 0.1), "crimson", "gold")
			_build_balustrade_span(mb, Vector3(bx0 + 0.1, fy, bz0 + 0.1), Vector3(bx0 + 0.1, fy, bz1 - 0.1), "crimson", "gold")
			_build_balustrade_span(mb, Vector3(bx1 - 0.1, fy, bz0 + 0.1), Vector3(bx1 - 0.1, fy, bz1 - 0.1), "crimson", "gold")
			# Sweeping glazed palace eaves jutting outward over each setback ceiling
			_box(mb, "jade_roof", Vector3(CASTLE_POS.x, fy + ceil_h - 0.15, bz1 - 0.4), Vector3((hw + 2.8) * 2.0, 0.45, 2.8), false)
			_box(mb, "jade_roof", Vector3(CASTLE_POS.x, fy + ceil_h - 0.15, bz0 + 0.4), Vector3((hw + 2.8) * 2.0, 0.45, 2.8), false)
			_box(mb, "jade_roof", Vector3(bx0 + 0.4, fy + ceil_h - 0.15, CASTLE_POS.z), Vector3(2.8, 0.45, (hd + 1.2) * 2.0), false)
			_box(mb, "jade_roof", Vector3(bx1 - 0.4, fy + ceil_h - 0.15, CASTLE_POS.z), Vector3(2.8, 0.45, (hd + 1.2) * 2.0), false)

	# Central octagonal elevator glass & gilt frame (7.4m -> 47.0m, doorway open South at every floor!)
	for i in range(8):
		var a := TAU * float(i) / 8.0 + PI / 8.0
		var px := ELEV_CENTER_XZ.x + cos(a) * SHAFT_R
		var pz := ELEV_CENTER_XZ.y + sin(a) * SHAFT_R
		_box(mb, "gold", Vector3(px, 27.2, pz), Vector3(0.24, 39.8, 0.24), true, -a)
	for fi in range(FLOOR_Y.size()):
		var fy := float(FLOOR_Y[fi])
		var chord := 2.0 * SHAFT_R * sin(PI / 8.0) - 0.14
		for i in range(8):
			var a0 := TAU * float(i) / 8.0 + PI / 8.0
			var a1 := TAU * float(i + 1) / 8.0 + PI / 8.0
			var amid := (a0 + a1) * 0.5
			if absf(fposmod(amid - PI * 0.5 + PI, TAU) - PI) < 0.45:
				# Leave South 2.8m doorway clear at every floor; add lintel band above doorway
				_box(mb, "crimson", Vector3(ELEV_CENTER_XZ.x, fy + 4.35, ELEV_CENTER_XZ.y + SHAFT_R - 0.08), Vector3(chord + 0.25, 2.1, 0.18), true)
				continue
			var gp := Vector3(ELEV_CENTER_XZ.x + cos(amid) * SHAFT_R, fy + 2.75, ELEV_CENTER_XZ.y + sin(amid) * SHAFT_R)
			_box(mb, "glass", gp, Vector3(0.08, 5.4, chord), true, -amid)

	_commit_mb(mb, "CastlePalaceStructure")
	_add_sign_label(Vector3(CASTLE_POS.x, float(FLOOR_Y[0]) + 4.7, 22.85), "花霞城郭主楼 · 七重主岛次中心\n[E 升降梯直达7F | 1~7 选层 | 东廊步梯步行登顶]", Color("#ffefc8"), 0.0066, 90.0)


# ==============================================================================
# 3. East Wing 23.6° Switchback Stairs Across 1F..7F
# ==============================================================================
func _build_switchback_stairs() -> void:
	var mb := MeshLib.new()
	for fi in range(FLOOR_Y.size() - 1):
		var y0 := float(FLOOR_Y[fi])
		var y_mid := y0 + 2.75
		var y1 := float(FLOOR_Y[fi + 1])

		# Lower Flight: Climb Northward along x=FLIGHT_UP_X from (z=STAIR_Z_SOUTH, y0) -> (z=STAIR_Z_NORTH, y_mid)
		_build_stair_flight(mb, Vector3(FLIGHT_UP_X, y0, STAIR_Z_SOUTH), Vector3(FLIGHT_UP_X, y_mid, STAIR_Z_NORTH), STAIR_WIDTH)

		# Mid-Landing at North end (x: -107.0 .. -100.8, z: 4.5 .. STAIR_Z_NORTH, y=y_mid)
		_box(mb, "wood", Vector3(-103.9, y_mid - 0.18, 6.65), Vector3(6.2, 0.36, 4.3), true)
		_box(mb, "crimson", Vector3(-103.9, y_mid + 0.55, 4.52), Vector3(6.2, 1.15, 0.16), true)
		# 中间折返休息台东西两侧防坠护栏与鎏金扶手
		for lx: float in [-106.95, -100.85]:
			_box(mb, "crimson", Vector3(lx, y_mid + 0.50, 6.65), Vector3(0.16, 1.00, 4.30), true)
			_box(mb, "gold", Vector3(lx, y_mid + 1.04, 6.65), Vector3(0.22, 0.12, 4.36), false)

		# Upper Flight: Climb Southward along x=FLIGHT_DN_X from (z=STAIR_Z_NORTH, y_mid) -> (z=STAIR_Z_SOUTH, y1)
		_build_stair_flight(mb, Vector3(FLIGHT_DN_X, y_mid, STAIR_Z_NORTH), Vector3(FLIGHT_DN_X, y1, STAIR_Z_SOUTH), STAIR_WIDTH)

		# Center divider handrail between Up & Down flights
		_box(mb, "gold", Vector3(-103.8, y_mid + 0.25, 12.15), Vector3(0.18, 1.4, 6.8), true)

	_commit_mb(mb, "CastleSwitchbackStairs")


func _build_stair_flight(mb: MeshLib, p0: Vector3, p1: Vector3, width: float) -> void:
	var delta := p1 - p0
	var run := Vector2(delta.x, delta.z).length()
	var rise := delta.y
	var fdir := Vector3(delta.x, 0.0, delta.z).normalized()
	var right := Vector3.UP.cross(fdir).normalized()
	var pitch := atan2(rise, maxf(0.1, run))
	var b := Basis(right, Vector3.UP, fdir) * Basis(Vector3.RIGHT, -pitch)
	var mid := (p0 + p1) * 0.5 - b.y * 0.18
	var yaw := atan2(fdir.x, fdir.z)

	# Continuous smooth Layer-1 ramp collider (0 snagging!)
	var xf := Transform3D(b, mid)
	mb.begin("stone")
	mb.box(xf, Vector3(width, 0.34, delta.length() + 0.10), 0.45)
	_add_col_box(xf, Vector3(width, 0.36, delta.length() + 0.14))

	# Crisp granite/wood step treads (no box collision per step)
	var steps := 12
	var step_run := run / float(steps)
	for si in range(steps):
		var sp := p0.lerp(p1, (float(si) + 0.5) / float(steps))
		_box(mb, "wood", sp + Vector3(0.0, 0.04, 0.0), Vector3(width - 0.16, 0.18, step_run + 0.12), false, yaw)

	# 双侧斜坡安全扶手（深木栏板+鎏金顶扶手+端柱+倾斜实体防坠碰撞体）
	var slope_l := delta.length() + 0.16
	for sgn_v in [-1.0, 1.0]:
		var off := right * ((width * 0.5 - 0.08) * float(sgn_v))
		mb.begin("dark_wood")
		mb.box(Transform3D(b, mid + off + Vector3(0.0, 0.54, 0.0)), Vector3(0.12, 0.86, slope_l), 0.35)
		mb.begin("gold")
		mb.box(Transform3D(b, mid + off + Vector3(0.0, 1.02, 0.0)), Vector3(0.18, 0.10, slope_l + 0.04), 0.35)
		_box(mb, "gold", p0 + off + Vector3(0.0, 0.54, 0.0), Vector3(0.18, 1.08, 0.18), false, yaw)
		_box(mb, "gold", p1 + off + Vector3(0.0, 0.54, 0.0), Vector3(0.18, 1.08, 0.18), false, yaw)
		_add_col_box(Transform3D(b, mid + off + Vector3(0.0, 0.66, 0.0)), Vector3(0.20, 1.24, slope_l))


# ==============================================================================
# 4. 7 Differentiated Floor Interiors
# ==============================================================================
func _build_interiors() -> void:
	var mb := MeshLib.new()
	_wind_chimes.clear()

	# 1F (7.4m): 礼仪迎宾中庭 (Open space around CastleHubQuestAnchor + West architectural sand-table model)
	var y1 := float(FLOOR_Y[0])
	_box(mb, "dark_wood", Vector3(-121.5, y1 + 0.48, 8.8), Vector3(3.4, 0.96, 2.4), true)
	_box(mb, "gold", Vector3(-121.5, y1 + 1.00, 8.8), Vector3(3.1, 0.08, 2.1), false)
	_box(mb, "flowerbed", Vector3(-121.5, y1 + 1.12, 8.8), Vector3(1.5, 0.22, 1.3), false)
	_box(mb, "jade_roof", Vector3(-121.8, y1 + 1.32, 8.6), Vector3(0.45, 0.55, 0.45), false)
	_add_sign_label(Vector3(-121.5, y1 + 2.15, 8.8), "山海微缩沙盘", Color("#ffe7b0"), 0.0052, 24.0)
	_add_sign_label(Vector3(-112.5, y1 + 2.45, 13.4), "花霞礼仪大厅 · 任务集结区", Color("#ffeec8"), 0.0052, 24.0)

	# 2F (12.9m): 馆主私藏画苑 (Landscape painting easels + gilded frame wall panels + plush bench)
	var y2 := float(FLOOR_Y[1])
	for i in range(3):
		var pz := 4.5 + float(i) * 5.2
		_box(mb, "dark_wood", Vector3(-124.2, y2 + 1.1, pz), Vector3(0.24, 2.2, 2.4), true)
		_box(mb, "gold", Vector3(-124.0, y2 + 1.75, pz), Vector3(0.08, 1.25, 1.8), false)
		_box(mb, "plaster", Vector3(-123.95, y2 + 1.75, pz), Vector3(0.06, 1.05, 1.55), false)
	_box(mb, "wood", Vector3(-120.5, y2 + 0.42, 14.5), Vector3(3.2, 0.44, 1.1), true)
	_box(mb, "glow", Vector3(-118.2, y2 + 1.9, 14.5), Vector3(0.30, 0.35, 0.30), false)
	_add_sign_label(Vector3(-121.5, y2 + 2.6, 10.0), "馆主私藏画苑", Color("#ffeec8"), 0.0052, 24.0)

	# 3F (18.4m): 星图秘卷书阁 (Cedar bookshelves + scroll study desks + warm reading lamps)
	var y3 := float(FLOOR_Y[2])
	for bz in [3.5, 8.5, 14.2]:
		_box(mb, "dark_wood", Vector3(-123.0, y3 + 1.65, float(bz)), Vector3(0.85, 3.3, 3.4), true)
		_box(mb, "gold", Vector3(-122.5, y3 + 2.1, float(bz)), Vector3(0.06, 2.2, 2.8), false)
	for dx in [-119.5, -117.0]:
		_box(mb, "wood", Vector3(float(dx), y3 + 0.46, 14.0), Vector3(1.6, 0.92, 1.1), true)
		_box(mb, "glow", Vector3(float(dx), y3 + 1.12, 14.0), Vector3(0.24, 0.32, 0.24), false)
	_add_sign_label(Vector3(-120.5, y3 + 2.6, 9.5), "星图秘卷书阁", Color("#d9eeff"), 0.0052, 24.0)

	# 4F (23.9m): 风铃清音长廊 (Hanging gilt & jade chimes along beams + recital bench)
	var y4 := float(FLOOR_Y[3])
	_box(mb, "wood", Vector3(-120.5, y4 + 0.45, 11.2), Vector3(2.8, 0.90, 1.2), true)
	_box(mb, "jade_roof", Vector3(-120.5, y4 + 0.96, 11.2), Vector3(1.5, 0.14, 0.7), false)
	_add_sign_label(Vector3(-120.5, y4 + 2.6, 11.2), "风铃清音长廊", Color("#b8f5ea"), 0.0052, 24.0)
	for ci in range(6):
		var cpos := Vector3(-122.0 + float(ci % 3) * 3.2, y4 + 4.4, 6.0 + float(int(ci / 3)) * 8.2)
		var pivot := Node3D.new()
		pivot.name = "WindChime_%d" % ci
		pivot.position = cpos
		_tag_hub_node(pivot)
		add_child(pivot)
		var cmb := MeshLib.new()
		cmb.begin("gold")
		cmb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.35, 0.0)), Vector3(0.28, 0.10, 0.28))
		cmb.begin("jade_roof")
		cmb.box(Transform3D(Basis.IDENTITY, Vector3(-0.08, -0.82, 0.0)), Vector3(0.06, 0.75, 0.06))
		cmb.box(Transform3D(Basis.IDENTITY, Vector3(0.08, -0.92, 0.0)), Vector3(0.06, 0.95, 0.06))
		cmb.begin("glow")
		cmb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -1.25, 0.0)), Vector3(0.16, 0.24, 0.16))
		var cmi := MeshInstance3D.new()
		cmi.mesh = cmb.build(_mats)
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tag_hub_node(cmi)
		pivot.add_child(cmi)
		_wind_chimes.append(pivot)

	# 5F (29.4m): 纸织百工典藏厅 (Craft heritage looms, glowing paper lanterns preserving dismantled wing lore!)
	var y5 := float(FLOOR_Y[4])
	# Heritage silk loom frame (honoring 织染装配阁)
	_box(mb, "dark_wood", Vector3(-120.2, y5 + 1.05, 6.8), Vector3(3.0, 2.1, 1.5), true)
	_box(mb, "blossom", Vector3(-120.2, y5 + 1.15, 6.8), Vector3(2.2, 0.12, 1.1), false)
	# Glowing paper lantern altar (honoring 纸木工房)
	_box(mb, "marble", Vector3(-120.2, y5 + 0.55, 13.8), Vector3(2.4, 1.1, 1.8), true)
	for lx in [-0.7, 0.0, 0.7]:
		_box(mb, "glow", Vector3(-120.2 + float(lx), y5 + 1.50, 13.8), Vector3(0.42, 0.65, 0.42), false)
	_add_sign_label(Vector3(-120.2, y5 + 2.65, 10.2), "纸织百工典藏厅\n（汇集原纸木工房与织染阁工艺遗珍）", Color("#ffd8df"), 0.0052, 24.0)

	# 6F (34.9m): 望海琉璃轩 (Scenic bay telescopes + tea round table facing South Bay & Islands)
	var y6 := float(FLOOR_Y[5])
	_box(mb, "marble", Vector3(-120.0, y6 + 0.45, 12.6), Vector3(2.2, 0.90, 2.2), true)
	for tx in [-121.0, -115.5, -109.5]:
		_box(mb, "granite", Vector3(float(tx), y6 + 0.55, 17.8), Vector3(0.38, 1.10, 0.38), true)
		_box(mb, "gold", Vector3(float(tx), y6 + 1.18, 18.0), Vector3(0.22, 0.22, 0.95), false)
	_add_sign_label(Vector3(-118.0, y6 + 2.5, 14.5), "望海琉璃轩 · 俯瞰花霞海湾与珊瑚双岛", Color("#ffeec8"), 0.0052, 24.0)

	# 7F (40.4m): 云顶摘星观景阁 (Central star-compass plinth + 4 panoramic telescopes)
	var y7 := float(FLOOR_Y[6])
	_box(mb, "marble", Vector3(-118.5, y7 + 0.25, 10.0), Vector3(3.4, 0.50, 3.4), true)
	_box(mb, "gold", Vector3(-118.5, y7 + 0.68, 10.0), Vector3(1.6, 0.36, 1.6), true)
	_beacon_orb = MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.55
	orb_mesh.height = 1.10
	_beacon_orb.mesh = orb_mesh
	_beacon_orb.material_override = _mats["glow"]
	_beacon_orb.position = Vector3(-118.5, y7 + 1.55, 10.0)
	_tag_hub_node(_beacon_orb)
	add_child(_beacon_orb)
	for corner in [Vector2(-122.4, 2.5), Vector2(-122.4, 17.4), Vector2(-102.6, 2.5), Vector2(-102.6, 17.4)]:
		_box(mb, "granite", Vector3(corner.x, y7 + 0.55, corner.y), Vector3(0.38, 1.10, 0.38), true)
		_box(mb, "gold", Vector3(corner.x, y7 + 1.18, corner.y), Vector3(0.22, 0.22, 0.98), false)
	_add_sign_label(Vector3(-112.5, y7 + 2.8, 11.8), "七重云顶摘星观景阁 (+40.4m)\n[E 乘梯直返1F | T 瞬回1F | 1~7 选层]", Color("#fff4d8"), 0.0058, 45.0)

	_commit_mb(mb, "CastleInteriors")


# ==============================================================================
# 5. Central Transparent Crystal Scenic Elevator Cab & Portals
# ==============================================================================
func _build_elevator() -> void:
	_cab = AnimatableBody3D.new()
	_cab.name = "CastleElevatorCab"
	_cab.sync_to_physics = false
	_cab.position = Vector3(ELEV_CENTER_XZ.x, float(FLOOR_Y[0]), ELEV_CENTER_XZ.y)
	_tag_hub_node(_cab)
	add_child(_cab)

	# Continuous floor disc + South threshold bridge closing the 0.35m shaft lip gap
	var fl_sh := CylinderShape3D.new()
	fl_sh.radius = CAB_R + 0.14
	fl_sh.height = 0.34
	var fl_cs := CollisionShape3D.new()
	fl_cs.shape = fl_sh
	fl_cs.position = Vector3(0.0, -0.17, 0.0)
	_cab.add_child(fl_cs)

	var sill_sh := BoxShape3D.new()
	sill_sh.size = Vector3(2.2, 0.34, 0.85)
	var sill_cs := CollisionShape3D.new()
	sill_cs.shape = sill_sh
	sill_cs.position = Vector3(0.0, -0.17, 2.15)
	_cab.add_child(sill_cs)

	var mb := MeshLib.new()
	mb.begin("marble")
	mb.cylinder(Vector3(0.0, -0.34, 0.0), Vector3(0.0, 0.0, 0.0), CAB_R, 16, true)
	mb.begin("gold")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.06, 2.15)), Vector3(2.1, 0.12, 0.72))
	mb.cylinder(Vector3(0.0, 3.15, 0.0), Vector3(0.0, 3.38, 0.0), CAB_R + 0.08, 16, true)
	for i in range(8):
		var a := TAU * float(i) / 8.0 + PI / 8.0
		var p := Vector3(cos(a) * (CAB_R - 0.08), 1.6, sin(a) * (CAB_R - 0.08))
		mb.begin("gold")
		mb.box(Transform3D(Basis(Vector3.UP, -a), p), Vector3(0.14, 3.15, 0.14))
		var a1 := TAU * float(i + 1) / 8.0 + PI / 8.0
		var amid := (a + a1) * 0.5
		if absf(fposmod(amid - PI * 0.5 + PI, TAU) - PI) < 0.45:
			continue
		var chord := 2.0 * (CAB_R - 0.08) * sin(PI / 8.0) - 0.10
		var gp := Vector3(cos(amid) * (CAB_R - 0.08), 1.45, sin(amid) * (CAB_R - 0.08))
		mb.begin("glass")
		mb.box(Transform3D(Basis(Vector3.UP, -amid), gp), Vector3(0.07, 2.65, chord))
		var gsh := BoxShape3D.new()
		gsh.size = Vector3(0.16, 2.75, chord)
		var gcs := CollisionShape3D.new()
		gcs.shape = gsh
		gcs.transform = Transform3D(Basis(Vector3.UP, -amid), gp)
		_cab.add_child(gcs)
	mb.begin("glow")
	mb.ring(Vector3(0.0, 3.05, 0.0), Vector3.UP, CAB_R - 0.25, 0.08, 20, 6)

	var cab_mi := MeshInstance3D.new()
	cab_mi.mesh = mb.build(_mats)
	cab_mi.visibility_range_end = 0.0
	_tag_hub_node(cab_mi)
	_cab.add_child(cab_mi)

	# Safety boarding door mesh & collider (active only while sliding vertically)
	var d_mb := MeshLib.new()
	d_mb.begin("glass")
	d_mb.box(Transform3D(Basis.IDENTITY, Vector3.ZERO), Vector3(1.9, 2.2, 0.08))
	_cab_door_mesh = MeshInstance3D.new()
	_cab_door_mesh.mesh = d_mb.build(_mats)
	_cab_door_mesh.position = Vector3(0.0, 1.15, CAB_R - 0.12)
	_cab_door_mesh.visible = false
	_tag_hub_node(_cab_door_mesh)
	_cab.add_child(_cab_door_mesh)

	var dsh := BoxShape3D.new()
	dsh.size = Vector3(2.0, 2.3, 0.18)
	_cab_door_col = CollisionShape3D.new()
	_cab_door_col.shape = dsh
	_cab_door_col.position = Vector3(0.0, 1.2, CAB_R - 0.12)
	_cab_door_col.disabled = true
	_cab.add_child(_cab_door_col)


func _build_portals() -> void:
	_portals.clear()
	var mb := MeshLib.new()
	# 1F Forecourt Express Arch on West terrace (clear of grand center doorway!)
	_add_portal_arch(mb, "forecourt_1f", "ext", 0, FORECOURT_PORTAL_POS, true)
	# Internal Elevator Shaft Doors on all 7 floors (facing South at z = ELEV_CENTER_XZ.y + 2.8)
	for fi in range(FLOOR_Y.size()):
		var ppos := Vector3(ELEV_CENTER_XZ.x, float(FLOOR_Y[fi]), ELEV_CENTER_XZ.y + 2.8)
		_add_portal_arch(mb, "shaft_%dF" % (fi + 1), "shaft", fi, ppos, false)
	_commit_mb(mb, "CastleElevatorPortals", false)


func _add_portal_arch(mb: MeshLib, id: String, zone: String, floor_idx: int, pos: Vector3, build_arch: bool) -> void:
	if build_arch:
		for sx in [-1.25, 1.25]:
			var pxf := Transform3D(Basis.IDENTITY, pos + Vector3(float(sx), 1.65, 0.0))
			mb.begin("crimson")
			mb.box(pxf, Vector3(0.22, 3.3, 0.22), 0.35)
			_add_col_box(pxf, Vector3(0.32, 3.3, 0.32))
		mb.begin("gold")
		mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 3.38, 0.0)), Vector3(3.1, 0.24, 0.30), 0.35)
		mb.begin("glow")
		mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 3.65, 0.0)), Vector3(0.85, 0.22, 0.22), 0.35)
		mb.begin("portal_gold")
		mb.ring(pos + Vector3(0.0, 0.045, 0.0), Vector3.UP, 1.05, 0.024, 24, 6)
		_add_sign_label(pos + Vector3(0.0, 4.18, 0.0), "云霞升降阁 · 广场直达门\n[E 乘梯直达7F | T 瞬移7F | 1~7 选层]", Color("#ffe8b6"), 0.0056, 48.0)
	else:
		mb.begin("portal_gold")
		mb.ring(pos + Vector3(0.0, 0.035, 0.0), Vector3.UP, 0.92, 0.022, 20, 6)
	_portals.append({"id": id, "zone": zone, "floor": floor_idx, "pos": pos})


# ==============================================================================
# 6. Elevator HUD & Input / Motion Controller (E: 1F↔7F, 1~7: floor, T: teleport)
# ==============================================================================
func _style_hud_btn(btn: Button, bg: Color, border: Color, font_col: Color) -> void:
	for state_name in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = bg.lightened(0.12) if state_name == "hover" else (bg.darkened(0.10) if state_name == "pressed" else bg)
		s.border_color = border
		s.set_border_width_all(1)
		s.set_corner_radius_all(8)
		s.content_margin_left = 10
		s.content_margin_right = 10
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		btn.add_theme_stylebox_override(state_name, s)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", font_col)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_font_size_override("font_size", 14)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "CastleMainHUD"
	_hud_layer.layer = 19
	add_child(_hud_layer)

	_flash_rect = ColorRect.new()
	_flash_rect.name = "CastleStarlightFlash"
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(0.16, 0.12, 0.08, 0.0)
	_flash_rect.visible = false
	_hud_layer.add_child(_flash_rect)

	_hud_panel = PanelContainer.new()
	_hud_panel.name = "CastlePromptPanel"
	_hud_panel.visible = false
	UiTheme.style_panel(_hud_panel, "hud_pill")

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_hud_panel.add_child(vbox)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)

	_hud_label = Label.new()
	_hud_label.add_theme_color_override("font_color", Color("#f8f1e2"))
	_hud_label.add_theme_font_size_override("font_size", 15)
	row.add_child(_hud_label)

	_btn_fast_ride = Button.new()
	_btn_fast_ride.text = "E · 云霞升降梯"
	_btn_fast_ride.focus_mode = Control.FOCUS_NONE
	_style_hud_btn(_btn_fast_ride, Color(0.24, 0.16, 0.18, 0.96), Color("#e7c37c"), Color("#f8f1e2"))
	_btn_fast_ride.pressed.connect(_on_btn_fast_ride_pressed)
	row.add_child(_btn_fast_ride)

	_btn_teleport = Button.new()
	_btn_teleport.text = "⚡ T · 瞬达"
	_btn_teleport.focus_mode = Control.FOCUS_NONE
	_style_hud_btn(_btn_teleport, Color(0.14, 0.30, 0.32, 0.96), Color("#7fd6c2"), Color("#e8fff9"))
	_btn_teleport.pressed.connect(_on_btn_teleport_pressed)
	row.add_child(_btn_teleport)

	_floor_row = HBoxContainer.new()
	_floor_row.add_theme_constant_override("separation", 5)
	vbox.add_child(_floor_row)

	_floor_btns.clear()
	for fi in range(FLOOR_Y.size()):
		var fb := Button.new()
		fb.text = "%dF" % (fi + 1)
		fb.focus_mode = Control.FOCUS_NONE
		_style_hud_btn(fb, Color(0.13, 0.18, 0.29, 0.94), Color("#c4a86e"), Color("#f8f1e2"))
		var target_i := fi
		fb.pressed.connect(func() -> void: _on_btn_floor_pressed(target_i))
		_floor_row.add_child(fb)
		_floor_btns.append(fb)

	_hud_layer.add_child(_hud_panel)


func _on_btn_fast_ride_pressed() -> void:
	if _is_input_blocked() or elevator_state == "moving" or _teleport_active:
		return
	var ctx := _detect_portal_context()
	if ctx.zone == "none":
		return
	var target := 0 if int(ctx.floor) == FLOOR_Y.size() - 1 else FLOOR_Y.size() - 1
	ride_elevator_to_floor(target, true)


func _on_btn_teleport_pressed() -> void:
	if _is_input_blocked() or elevator_state == "moving" or _teleport_active:
		return
	var ctx := _detect_portal_context()
	if ctx.zone == "none":
		return
	var target := 0 if int(ctx.floor) == FLOOR_Y.size() - 1 else FLOOR_Y.size() - 1
	teleport_to_floor(target)


func _on_btn_floor_pressed(target_idx: int) -> void:
	if _is_input_blocked() or elevator_state == "moving" or _teleport_active:
		return
	var ctx := _detect_portal_context()
	if ctx.zone == "none":
		return
	ride_elevator_to_floor(target_idx, true)


func _is_input_blocked() -> bool:
	if player == null or not is_instance_valid(player):
		return true
	if bool(player.get_meta("tower_elevator_active", false)) or bool(player.get_meta("sky_transport_active", false)) or bool(player.get_meta("river_cruise_active", false)):
		return true
	if layer != null:
		for ui_key in ["world_map_ui", "gameplay_guide_ui", "story_ui", "photo_camera"]:
			var un: Variant = layer.get(ui_key)
			if un is CanvasLayer and (un as CanvasLayer).visible:
				return true
		var ov_v: Variant = layer.get("overhead")
		if ov_v is Object:
			if (ov_v as Object).get("active") == true or (ov_v as Object).get("_active") == true:
				return true
		var main_v: Variant = layer.get("main")
		if main_v is Object and (main_v as Object).get("paused") == true:
			return true
	return false


func _detect_portal_context() -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {"zone": "none", "floor": 0}
	var p := player.global_position
	if Vector2(p.x - CASTLE_POS.x, p.z - CASTLE_POS.z).length() > 26.0:
		return {"zone": "none", "floor": 0}
	# Inside cab cylinder
	if Vector2(p.x - ELEV_CENTER_XZ.x, p.z - ELEV_CENTER_XZ.y).length() <= CAB_R + 0.45 and absf(p.y - elevator_y) <= 2.4:
		return {"zone": "cab", "floor": elevator_floor_idx}
	# Forecourt Express Arch on 1F West terrace
	if Vector2(p.x - FORECOURT_PORTAL_POS.x, p.z - FORECOURT_PORTAL_POS.z).length() <= 3.0 and absf(p.y - float(FLOOR_Y[0])) <= 2.2:
		return {"zone": "ext", "floor": 0}
	# Near South shaft portal on any floor
	for fi in range(FLOOR_Y.size()):
		var fy := float(FLOOR_Y[fi])
		var d2 := Vector2(p.x - ELEV_CENTER_XZ.x, p.z - (ELEV_CENTER_XZ.y + 2.4)).length()
		if d2 <= 3.0 and absf(p.y - fy) <= 2.2:
			return {"zone": "shaft", "floor": fi}
	return {"zone": "none", "floor": 0}


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if _is_input_blocked() or elevator_state == "moving" or _teleport_active:
		return
	var ctx := _detect_portal_context()
	if ctx.zone == "none":
		return
	if k.keycode == KEY_E:
		var target := 0 if int(ctx.floor) == FLOOR_Y.size() - 1 else FLOOR_Y.size() - 1
		ride_elevator_to_floor(target, true)
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_T:
		var target := 0 if int(ctx.floor) == FLOOR_Y.size() - 1 else FLOOR_Y.size() - 1
		teleport_to_floor(target)
		get_viewport().set_input_as_handled()
	elif k.keycode >= KEY_1 and k.keycode <= KEY_7:
		ride_elevator_to_floor(k.keycode - KEY_1, true)
		get_viewport().set_input_as_handled()


func ride_elevator_to_floor(target_idx: int, board_player: bool = true) -> void:
	target_idx = clampi(target_idx, 0, FLOOR_Y.size() - 1)
	if elevator_state == "moving" or _teleport_active or player == null:
		return
	var target_y := float(FLOOR_Y[target_idx])
	if board_player:
		var ctx := _detect_portal_context()
		if absf(target_y - float(FLOOR_Y[int(ctx.floor)])) < 0.2:
			_toast("已位于 %s" % FLOOR_NAMES[target_idx], 1.8)
			return
		# Align cab to player's current floor cleanly if starting from another floor's door
		var cur_fy := float(FLOOR_Y[int(ctx.floor)])
		if absf(elevator_y - cur_fy) > 0.25:
			elevator_y = cur_fy
			_cab.position.y = cur_fy
		_elev_riding = true
		player.set_meta("castle_elevator_active", true)
		player.set("program_driven", true)
		player.set_physics_process(false)
		player.global_position = Vector3(ELEV_CENTER_XZ.x, elevator_y + 0.05, ELEV_CENTER_XZ.y)
		player.velocity = Vector3.ZERO
	else:
		_elev_riding = false

	_elev_from_y = elevator_y
	_elev_to_y = target_y
	_elev_target_idx = target_idx
	_elev_elapsed = 0.0
	_elev_duration = maxf(0.85, float(absf(target_y - elevator_y) / 5.5) * ELEV_STEP_TIME)
	_last_cab_y = elevator_y
	elevator_state = "moving"
	_cab_door_mesh.visible = true
	_cab_door_col.disabled = false


func teleport_to_floor(target_idx: int) -> void:
	target_idx = clampi(target_idx, 0, FLOOR_Y.size() - 1)
	if _teleport_active or elevator_state == "moving" or player == null:
		return
	var target_y := float(FLOOR_Y[target_idx])
	_teleport_target_idx = target_idx
	_teleport_dest = Vector3(ELEV_CENTER_XZ.x, target_y + 0.06, ELEV_CENTER_XZ.y + 3.2)
	_teleport_active = true
	_teleport_elapsed = 0.0
	_teleport_swapped = false
	player.set_meta("castle_elevator_active", true)
	player.set("program_driven", true)
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	_cab_door_mesh.visible = true
	_cab_door_col.disabled = false


func _process(delta: float) -> void:
	# Gentle sway on 4F Wind Chimes & slow pulse on 7F Star Orb
	var t := float(Time.get_ticks_msec()) * 0.001
	for i in range(_wind_chimes.size()):
		var ch := _wind_chimes[i]
		if is_instance_valid(ch):
			ch.rotation.z = sin(t * 1.45 + float(i) * 0.9) * 0.065
			ch.rotation.x = cos(t * 1.15 + float(i) * 0.7) * 0.045
	if is_instance_valid(_beacon_orb):
		_beacon_orb.position.y = float(FLOOR_Y[6]) + 1.55 + sin(t * 2.0) * 0.14

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
	if _flash_fade_left > 0.0 and _flash_rect != null:
		_flash_fade_left = maxf(0.0, _flash_fade_left - delta)
		var alpha := (_flash_fade_left / TELEPORT_FADE_DURATION) * 0.85
		_flash_rect.color = Color(0.95, 0.84, 0.54, alpha)
		if _flash_fade_left <= 0.0:
			_flash_rect.visible = false
	_update_hud()


func _physics_process(delta: float) -> void:
	if _teleport_active:
		_teleport_elapsed += delta
		var alpha := 0.0
		if _teleport_elapsed <= TELEPORT_SWAP_TIME:
			alpha = clampf(_teleport_elapsed / TELEPORT_SWAP_TIME, 0.0, 1.0) * 0.85
		else:
			alpha = clampf(1.0 - (_teleport_elapsed - TELEPORT_SWAP_TIME) / maxf(0.1, TELEPORT_DURATION - TELEPORT_SWAP_TIME), 0.0, 1.0) * 0.85
		if _flash_rect != null:
			_flash_rect.color = Color(0.95, 0.84, 0.54, alpha)
			_flash_rect.visible = true
		if not _teleport_swapped and _teleport_elapsed >= TELEPORT_SWAP_TIME:
			_teleport_swapped = true
			elevator_floor_idx = _teleport_target_idx
			elevator_y = float(FLOOR_Y[_teleport_target_idx])
			_cab.position.y = elevator_y
			_last_cab_y = elevator_y
			if layer != null and layer.get("world") != null and (layer.get("world") as Node).has_method("prepare_region"):
				(layer.get("world") as Node).call("prepare_region", _teleport_dest, 110.0)
			if player != null and is_instance_valid(player):
				player.global_position = _teleport_dest
				player.velocity = Vector3.ZERO
		if _teleport_elapsed >= TELEPORT_DURATION:
			_teleport_active = false
			_flash_fade_left = TELEPORT_FADE_DURATION
			_cab_door_mesh.visible = false
			_cab_door_col.disabled = true
			if player != null and is_instance_valid(player):
				player.remove_meta("castle_elevator_active")
				player.set("program_driven", false)
				player.set_physics_process(true)
			if layer != null and layer.get("safety") != null:
				layer.get("safety").call("on_post_travel", _teleport_dest)
			_toast("已抵达 %s" % FLOOR_NAMES[elevator_floor_idx], 2.2)
		return

	if elevator_state != "moving":
		return
	_elev_elapsed += delta
	var u := clampf(_elev_elapsed / maxf(0.05, _elev_duration), 0.0, 1.0)
	var ease_u := u * u * (3.0 - 2.0 * u)
	var new_y := lerpf(_elev_from_y, _elev_to_y, ease_u)
	elevator_y = new_y
	_cab.position.y = new_y
	if _elev_riding and player != null and is_instance_valid(player):
		player.global_position = Vector3(ELEV_CENTER_XZ.x, new_y + 0.05, ELEV_CENTER_XZ.y)
		player.velocity = Vector3.ZERO
	_last_cab_y = new_y
	if u >= 1.0:
		elevator_y = _elev_to_y
		elevator_floor_idx = _elev_target_idx
		_cab.position.y = _elev_to_y
		elevator_state = "idle"
		_cab_door_mesh.visible = false
		_cab_door_col.disabled = true
		if _elev_riding and player != null and is_instance_valid(player):
			# Step gently to South cab exit landing so player sees hallway immediately
			var exit_pos := Vector3(ELEV_CENTER_XZ.x, _elev_to_y + 0.06, ELEV_CENTER_XZ.y + 3.0)
			player.global_position = exit_pos
			player.velocity = Vector3.ZERO
			player.remove_meta("castle_elevator_active")
			player.set("program_driven", false)
			player.set_physics_process(true)
			if layer != null and layer.get("safety") != null:
				layer.get("safety").call("on_post_travel", exit_pos)
			_toast("已乘梯抵达 %s" % FLOOR_NAMES[elevator_floor_idx], 2.2)
		_elev_riding = false


func _toast(msg: String, sec: float = 2.0) -> void:
	_toast_text = msg
	_toast_timer = sec


func _update_hud() -> void:
	if _hud_panel == null:
		return
	if _is_input_blocked() and not _teleport_active and elevator_state != "moving":
		_hud_panel.visible = false
		return
	if _toast_timer > 0.0:
		_hud_label.text = _toast_text
		_btn_fast_ride.visible = false
		_btn_teleport.visible = false
		_floor_row.visible = false
		_hud_panel.visible = true
	else:
		var ctx := _detect_portal_context()
		if ctx.zone != "none" and elevator_state != "moving" and not _teleport_active:
			var cur_fl := int(ctx.floor)
			var is_top := cur_fl == FLOOR_Y.size() - 1
			_hud_label.text = "✦ 云霞升降阁 [%s]" % FLOOR_NAMES[cur_fl]
			_btn_fast_ride.text = "E · 直返1F" if is_top else "E · 直达7F观景阁"
			_btn_teleport.text = "⚡ T · 瞬回1F" if is_top else "⚡ T · 瞬达7F"
			_btn_fast_ride.visible = true
			_btn_teleport.visible = true
			_floor_row.visible = true
			for fi in range(_floor_btns.size()):
				_floor_btns[fi].disabled = (fi == cur_fl)
			_hud_panel.visible = true
		else:
			_hud_panel.visible = false
	if _hud_panel.visible:
		var vp := get_viewport().get_visible_rect().size
		_hud_panel.reset_size()
		_hud_panel.position = Vector2(vp.x * 0.5 - _hud_panel.size.x * 0.5, vp.y - _hud_panel.size.y - dock_bottom_clearance)


# ==============================================================================
# 7. Clear Overlapping Trees & Stream Foliage inside Castle & Wing Floral Plazas
# ==============================================================================
func _in_castle_clear_zone(wp: Vector3) -> bool:
	# Central Castle & Forecourt
	if wp.x >= -132.5 and wp.x <= -92.5 and wp.z >= -4.5 and wp.z <= 26.0:
		return true
	# West & East Symmetrical Floral Plazas & Imperial Links
	if wp.x >= -154.0 and wp.x <= -74.0 and wp.z >= -1.0 and wp.z <= 25.8:
		return true
	return false


func _clear_overlapping_foliage() -> void:
	if layer == null or layer.get("world") == null:
		return
	var w := layer.get("world") as Node
	for node in w.find_children("*", "MultiMeshInstance3D", true, false):
		_strip_foliage_mmi(node as MultiMeshInstance3D)
	for node in w.find_children("*", "StaticBody3D", true, false):
		_disable_extra_col(node as StaticBody3D)


func _on_dispatch_cell(cell: Node, _info: Dictionary) -> void:
	_scan_cell(cell)


func _on_node_added(node: Node) -> void:
	if layer == null or layer.get("world") == null:
		return
	var w := layer.get("world") as Node
	if not w.is_ancestor_of(node) or layer.is_ancestor_of(node) or is_ancestor_of(node):
		return
	if node is MultiMeshInstance3D:
		call_deferred("_strip_foliage_mmi", node)
	elif node is StaticBody3D:
		call_deferred("_disable_extra_col", node)
	elif String(node.name).begins_with("Cell_"):
		call_deferred("_scan_cell", node)


func _scan_cell(cell: Node) -> void:
	if not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	for node in cell.find_children("*", "MultiMeshInstance3D", true, false):
		_strip_foliage_mmi(node as MultiMeshInstance3D)
	for node in cell.find_children("*", "StaticBody3D", true, false):
		_disable_extra_col(node as StaticBody3D)


func _disable_extra_col(sb: StaticBody3D) -> void:
	if sb == null or not is_instance_valid(sb) or not sb.is_inside_tree():
		return
	if sb == _body or sb == _cab or sb.has_meta("castle_col_checked"):
		return
	sb.set_meta("castle_col_checked", true)
	var low := String(sb.name).to_lower()
	for tok in ["terrain", "support_", "road", "water", "river", "sea", "worldbridge", "sitefix"]:
		if low.contains(tok):
			return
	# Clear tree trunk stub colliders in West/East Floral Plazas and Castle interior
	for ch in sb.get_children():
		if not (ch is CollisionShape3D):
			continue
		var cs := ch as CollisionShape3D
		if cs.disabled or not (cs.shape is BoxShape3D):
			continue
		var bsz := (cs.shape as BoxShape3D).size
		if maxf(bsz.x, maxf(bsz.y, bsz.z)) >= 4.5:
			continue
		var wp := cs.global_position
		if _in_castle_clear_zone(wp) and wp.y >= float(FLOOR_Y[0]) + 0.10:
			cs.disabled = true
			_stripped_extra_cols += 1


func _strip_foliage_mmi(mmi: MultiMeshInstance3D) -> void:
	if not is_instance_valid(mmi) or not mmi.is_inside_tree() or mmi.multimesh == null:
		return
	if mmi.has_meta("castle_cleared") or is_ancestor_of(mmi):
		return
	mmi.set_meta("castle_cleared", true)
	var mm := mmi.multimesh
	if mm.instance_count <= 0:
		return
	if not mm.has_meta("_renewal_cpu_buffer") and not mm.resource_path.begins_with(SiteClear.STREAM_SCENES):
		return
	var local_aabb := mm.custom_aabb if mm.custom_aabb.size != Vector3.ZERO else mmi.get_aabb()
	var c := mmi.global_transform * local_aabb.get_center()
	var ext := local_aabb.size.length() * 0.5 + 48.0
	if Vector2(c.x - CASTLE_POS.x, c.z - CASTLE_POS.z).length() > ext:
		return
	var buf := SiteClear.get_valid_buffer(mm, false)
	if buf.is_empty():
		return
	var stride := SiteClear.instance_stride(mm)
	var kept := PackedInt32Array()
	var gx := mmi.global_transform
	var removed := 0
	for i in range(mm.instance_count):
		var off := i * stride
		var wp := gx * Vector3(buf[off + 3], buf[off + 7], buf[off + 11])
		if _in_castle_clear_zone(wp):
			removed += 1
		else:
			kept.append(i)
	if removed > 0:
		_cleared_foliage += removed
		SiteClear.apply_mmi_edits(mmi, kept, {}, false, local_aabb)
