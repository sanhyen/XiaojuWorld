extends Node3D
## 118 米六层迪士尼级「海恩蔚蓝童话巨城 · 圣海白石尖塔城堡」
## - 占地 110m × 100m 阶梯城基 + 12 座高低错落海蓝鎏金尖塔群 + 飞扶壁 + 4 座发光玫瑰花窗 + 6 道护城河悬瀑
## - 南翼保留 z = 260 + 38 = 298 宽 14m × 13m 瀑布水晶隧道拱门，供「逐浪飞驰」过山车穿城而过
## - 六层全实体可探索室内与玩法：
##   1F (+0m)  皇家任务中转大厅（48×48m 挑高中庭、海恩委托中转公告板、3 位常驻 NPC 汐音/聆潮/泊舟 + register_hub_npc() 标准扩展接口）
##   2F (+16m) 水晶镜光迷宫（可步行寻宝点亮星月珍珠匣）& 西侧直连单轨城堡总站
##   3F (+32m) 潮汐音乐管风琴厅（宏伟金管壁 + 12 组可交互贝壳风铃，连奏解锁星光和弦彩蛋）
##   4F (+48m) 蔚蓝空中花庭 & 悬瀑观海茶廊（3 处可坐观景茶座）
##   5F (+66m) 星海占星密室 & 烟花水舞总控台（[1/2/3] 切配色 + [E] 随时点亮大秀）
##   6F (+86m 踏面 / 尖顶至 +118m) 皇冠 360° 全景云台
## - 垂直通行：中轴全景玻璃高速直达电梯（E 一键 1F↔6F / 1~6 选层）+ 宽阔 ≤21° 礼仪螺旋步梯

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const UiTheme = preload("res://scripts/renewal/ui_theme.gd")
const HaienMats = preload("res://scripts/renewal/haien_park/haien_materials.gd")
const HaienTerrain = preload("res://scripts/renewal/haien_park/haien_terrain_and_paths.gd")
const HaienHero = preload("res://scripts/renewal/haien_park/haien_hero_kit.gd")
const YuushyaKit = preload("res://scripts/renewal/yuushya_prop_kit.gd")

const PALACE_XZ := HaienTerrain.PALACE_XZ
const FLOOR_HEIGHTS := [0.0, 16.0, 32.0, 48.0, 66.0, 86.0]
const FLOOR_NAMES := [
	"1F 皇家任务中转大厅 (+0m)",
	"2F 水晶镜光迷宫 · 单轨总站 (+16m)",
	"3F 潮汐音乐管风琴厅 (+32m)",
	"4F 蔚蓝空中花庭茶廊 (+48m)",
	"5F 星海占星密室 · 烟花控台 (+66m)",
	"6F 118m 皇冠 360° 观海云台 (+86m)",
]
const FLOOR_OUTER_R := [46.0, 35.0, 29.0, 24.5, 19.5, 17.5]
const SHAFT_R := 3.6
const STAIR_INNER_R := 5.6
const STAIR_OUTER_R := 8.8
const STAIR_MID_R := 7.2
const ELEV_SPEED := 19.5
const CROWN_HEIGHT := 118.0
const TUNNEL_Z_LOCAL := 38.0 # 世界 z = 298.0，宽敞穿过城堡南翼堡垒

var layer: Node
var mats_helper: RefCounted
var audio: Node
var ride_helper: Node
var npc_system: Node
var mats: Dictionary = {}
var base_pos := Vector3(568.0, 27.5, 260.0)

var _body_struct: StaticBody3D
var _body_rail: StaticBody3D
var _crown_pivot: Node3D
var _orrery_5f: Node3D
var _cab: AnimatableBody3D

# 玩法与中转站状态
var _stamp_cb: Callable = Callable()
var _fireworks_cb: Callable = Callable()
var _hub_npc_slots: Dictionary = {} # slot_id -> {"pos": Vector3, "npc": Dictionary, "node": Node3D}
var _npc_nodes: Dictionary = {}
var _notice_board_pos := Vector3.ZERO
var _maze_chest_pos := Vector3.ZERO
var _maze_solved := false
var _chimes: Array[Dictionary] = []
var _chime_combo_count := 0
var _organ_solved := false
var _tea_seats: Array[Dictionary] = []
var _fireworks_console_pos := Vector3.ZERO
var _fireworks_theme_idx := 0 # 0=蔚蓝星海, 1=鎏金梦境, 2=珊瑚晚霞

# 电梯状态
var elevator_floor_idx := 0
var elevator_state := "idle"
var elevator_y := 27.5
var _elev_from_y := 27.5
var _elev_to_y := 27.5
var _elev_target_idx := 0
var _elev_elapsed := 0.0
var _elev_duration := 3.2
var _elev_riding := false
var _last_cab_y := 27.5

# 对话与公告板 UI
var _ui_layer: CanvasLayer
var _modal_panel: PanelContainer
var _modal_title: Label
var _modal_body: Label
var _modal_actions: HBoxContainer
var _modal_open := false
var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _active_tea_idx := -1

var _e_was_down := false
var _prompt_text := ""
var _toast_text := ""
var _toast_timer := 0.0


var _palace_build_step: int = 0


func step_build(
	owner_layer: Node,
	p_mats_helper: RefCounted,
	p_audio: Node,
	palace_y: float,
	p_ride_helper: Node = null,
	stamp_cb: Callable = Callable(),
	fireworks_cb: Callable = Callable()
) -> bool:
	if _palace_build_step >= 5:
		return true
	if _palace_build_step == 0:
		layer = owner_layer
		mats_helper = p_mats_helper
		audio = p_audio
		ride_helper = p_ride_helper
		_stamp_cb = stamp_cb
		_fireworks_cb = fireworks_cb
		mats = mats_helper.build_all()
		base_pos = Vector3(PALACE_XZ.x, palace_y, PALACE_XZ.y)
		elevator_y = palace_y
		_last_cab_y = palace_y

		_body_struct = StaticBody3D.new()
		_body_struct.name = "HaienCastleStruct"
		_body_struct.collision_layer = 1
		_body_struct.collision_mask = 0
		add_child(_body_struct)

		_body_rail = StaticBody3D.new()
		_body_rail.name = "HaienCastleRails"
		_body_rail.collision_layer = 2
		_body_rail.collision_mask = 0
		add_child(_body_rail)

		_build_grand_castle_architecture()
		_palace_build_step = 1
		return false
	if _palace_build_step == 1:
		_build_spiral_stairs()
		_build_elevator()
		_palace_build_step = 2
		return false
	if _palace_build_step == 2:
		_build_1f_quest_hub_and_npcs()
		_palace_build_step = 3
		return false
	if _palace_build_step == 3:
		_build_2f_crystal_mirror_maze()
		_build_3f_pipe_organ_and_chimes()
		_palace_build_step = 4
		return false
	if _palace_build_step == 4:
		_build_4f_sky_garden_tea_seats()
		_build_5f_observatory_and_console()
		_build_modal_ui()
		set_process(true)
		set_physics_process(true)
		_palace_build_step = 5
		return true
	return true


func setup(
	owner_layer: Node,
	p_mats_helper: RefCounted,
	p_audio: Node,
	palace_y: float,
	p_ride_helper: Node = null,
	stamp_cb: Callable = Callable(),
	fireworks_cb: Callable = Callable()
) -> void:
	layer = owner_layer
	mats_helper = p_mats_helper
	audio = p_audio
	ride_helper = p_ride_helper
	_stamp_cb = stamp_cb
	_fireworks_cb = fireworks_cb
	mats = mats_helper.build_all()
	base_pos = Vector3(PALACE_XZ.x, palace_y, PALACE_XZ.y)
	elevator_y = palace_y
	_last_cab_y = palace_y

	_body_struct = StaticBody3D.new()
	_body_struct.name = "HaienCastleStruct"
	_body_struct.collision_layer = 1
	_body_struct.collision_mask = 0
	add_child(_body_struct)

	_body_rail = StaticBody3D.new()
	_body_rail.name = "HaienCastleRails"
	_body_rail.collision_layer = 2
	_body_rail.collision_mask = 0
	add_child(_body_rail)

	_build_grand_castle_architecture()
	_build_spiral_stairs()
	_build_elevator()
	_build_1f_quest_hub_and_npcs()
	_build_2f_crystal_mirror_maze()
	_build_3f_pipe_organ_and_chimes()
	_build_4f_sky_garden_tea_seats()
	_build_5f_observatory_and_console()
	_build_modal_ui()
	set_process(true)
	set_physics_process(true)


func get_floor_world_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in range(FLOOR_HEIGHTS.size()):
		var fy := base_pos.y + float(FLOOR_HEIGHTS[i])
		# 落在宽敞的西侧迎宾主廊（r=12.5m），彻底避开中央旋梯/电梯井与 2F 东侧迷宫
		out.append(Vector3(base_pos.x - 12.5, fy + 0.28, base_pos.z))
	return out


func get_monorail_station_pos() -> Vector3:
	return Vector3(base_pos.x - 54.0, base_pos.y + float(FLOOR_HEIGHTS[1]), base_pos.z)


func get_tunnel_world_center() -> Vector3:
	return Vector3(base_pos.x, base_pos.y + 4.8, base_pos.z + TUNNEL_Z_LOCAL)


func get_prompt_text() -> String:
	if _toast_timer > 0.0 and not _toast_text.is_empty():
		return _toast_text
	return _prompt_text


func is_elevator_riding() -> bool:
	return _elev_riding


func is_modal_open() -> bool:
	return _modal_open


func get_hub_npc_slots() -> Dictionary:
	return _hub_npc_slots


func get_xiyin_pos() -> Vector3:
	if _hub_npc_slots.has("west_north"):
		return _hub_npc_slots["west_north"]["pos"]
	return base_pos + Vector3(-13.0, 0.0, -13.0)


func register_hub_npc(slot_id: String, npc_def: Dictionary) -> bool:
	## 面向未来剧情/委托扩展的标准 NPC 中转工位注册接口。
	## npc_def: {"id", "name", "role", "body_mat", "hair_mat", "greeting", "body_lines": Array[String], "action_label", "action_cb", "action_kind"}
	if not _hub_npc_slots.has(slot_id):
		return false
	var slot: Dictionary = _hub_npc_slots[slot_id]
	slot["npc"] = npc_def.duplicate(true)
	if _npc_nodes.has(slot_id) and is_instance_valid(_npc_nodes[slot_id]):
		(_npc_nodes[slot_id] as Node).queue_free()
	_npc_nodes.erase(slot_id)
	var pos: Vector3 = slot["pos"]
	if npc_system != null and is_instance_valid(npc_system) and npc_system.has_method("register_hub_slot_npc"):
		npc_system.call("register_hub_slot_npc", slot_id, pos, npc_def)
	else:
		var nd := _spawn_npc_figure(pos, npc_def)
		_npc_nodes[slot_id] = nd
	slot["occupied"] = true
	return true


func unregister_hub_npc(slot_id: String) -> bool:
	if not _hub_npc_slots.has(slot_id):
		return false
	var slot: Dictionary = _hub_npc_slots[slot_id]
	if _npc_nodes.has(slot_id) and is_instance_valid(_npc_nodes[slot_id]):
		(_npc_nodes[slot_id] as Node).queue_free()
	_npc_nodes.erase(slot_id)
	if npc_system != null and is_instance_valid(npc_system) and npc_system.has_method("unregister_hub_slot_npc"):
		npc_system.call("unregister_hub_slot_npc", slot_id)
	slot["npc"] = {}
	slot["occupied"] = false
	return true


func qa_ride_elevator_to(floor_idx: int) -> void:
	var idx := clampi(floor_idx, 0, FLOOR_HEIGHTS.size() - 1)
	_start_elevator_ride(idx, true)


func qa_solve_maze() -> bool:
	_claim_maze_chest()
	return _maze_solved


func qa_play_organ_harmony() -> bool:
	for i in range(3):
		_trigger_chime(i)
	return _organ_solved


func _build_grand_castle_architecture() -> void:
	var mb := MeshLib.new()
	var c := base_pos

	# 1. 宏伟阶梯城基（110m × 100m）与 1F 48m 皇家任务中转大厅
	_ring_disk(mb, c, 0.0, 48.0, -0.6, 0.0, "castle_marble", 20, true)
	# 1F 外围方形城台基底与四向大门城墙（留四向宽 12m 敞开门廊通往护城河吊桥！）
	_build_1f_citadel_curtain_walls(mb, c)
	# 1F 中央星汐浅水镜池环缘（环绕中央双透明电梯井，补齐低矮挡水石栏碰撞）
	_ring_disk(mb, c, 4.1, 5.5, 0.0, 0.36, "sea_tile", 18, false)
	_ring_disk(mb, c, 4.2, 5.3, 0.16, 0.26, "lagoon_water", 18, false)
	for pi in range(8):
		var pa := TAU * float(pi) / 8.0
		if cos(pa) < -0.65:
			continue
		var pp := Vector3(c.x + cos(pa) * 4.8, c.y + 0.22, c.z + sin(pa) * 4.8)
		_add_col_box(_body_rail, Transform3D(Basis(Vector3.UP, -pa), pp), Vector3(1.1, 0.45, 2.8))
	# 1F 皇家蓝色地毯十字中轴步道
	mb.begin("velvet_royal")
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(-24.0, 0.04, 0.0)), Vector3(36.0, 0.08, 6.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(24.0, 0.04, 0.0)), Vector3(36.0, 0.08, 6.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.04, -22.0)), Vector3(6.2, 0.08, 32.0), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.04, 18.0)), Vector3(6.2, 0.08, 22.0), 0.35)

	# 1F 南翼过山车穿城瀑布水晶拱门（z_local = +38, 净宽 16.0m × 净高 15.0m，全断面净空 >= 3.2m）
	for sx: float in [-1.0, 1.0]:
		var gx := c.x + 48.0 * sx
		for sz: float in [-9.0, 9.0]:
			_pillar(mb, Vector3(gx, c.y, c.z + TUNNEL_Z_LOCAL + sz), 16.2, 1.15, "castle_marble")
		mb.begin("quartz_trim")
		var lxf := Transform3D(Basis.IDENTITY, Vector3(gx, c.y + 15.8, c.z + TUNNEL_Z_LOCAL))
		mb.box(lxf, Vector3(3.2, 2.4, 20.4), 0.35)
		_add_col_box(_body_struct, lxf, Vector3(3.2, 2.4, 20.4))
		mb.begin("castle_spire_blue")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(gx, c.y + 17.6, c.z + TUNNEL_Z_LOCAL)), Vector3(3.6, 1.4, 21.0), 0.35)
		# 隧道口双侧流光悬瀑水帘（置于门柱外缘不挡车厢）
		mb.begin("waterfall")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(gx + 1.8 * sx, c.y + 8.0, c.z + TUNNEL_Z_LOCAL - 8.4)), Vector3(0.45, 15.6, 2.4), 0.22)
		mb.box(Transform3D(Basis.IDENTITY, Vector3(gx + 1.8 * sx, c.y + 8.0, c.z + TUNNEL_Z_LOCAL + 8.4)), Vector3(0.45, 15.6, 2.4), 0.22)

	# 2. 2F (+16m) ~ 6F (+86m) 阶梯收分宏伟六层室内楼板、外环立柱、雕花护栏与观海露台
	var floor_mats := ["castle_marble", "sea_tile", "wood_deck", "grass_garden", "planetarium_dome", "castle_marble"]
	for fi in range(1, FLOOR_HEIGHTS.size()):
		var fy := c.y + float(FLOOR_HEIGHTS[fi])
		var rout := float(FLOOR_OUTER_R[fi])
		var fpos := Vector3(c.x, fy, c.z)
		_ring_disk(mb, fpos, STAIR_OUTER_R + 0.35, rout, -0.65, 0.0, "castle_marble", 20, true)
		_ring_disk(mb, fpos, STAIR_OUTER_R + 0.55, rout - 0.8, -0.02, 0.08, floor_mats[fi], 20, false)
		# 外围玻璃+鎏金护栏（2F 西侧留 8m 开口直通单轨城堡总站！）
		var skip_west := (fi == 1)
		_ring_railing(mb, fpos, rout - 0.35, 1.25, 20, skip_west)
		# 注：内圈螺旋楼梯井防护栏已迁入 _build_spiral_stairs() 按每层真实梯口精确留口，绝不再误封楼梯口！
		# 承重列柱与宫殿弧拱肋（支持上方楼层与穹顶）
		var next_h := (float(FLOOR_HEIGHTS[fi + 1]) - float(FLOOR_HEIGHTS[fi])) if fi < FLOOR_HEIGHTS.size() - 1 else 16.0
		var p_cnt := 16 if fi <= 2 else 12
		var p_r := rout - 1.6
		for pi in range(p_cnt):
			var a := TAU * float(pi) / float(p_cnt)
			if skip_west and cos(a) < -0.82:
				continue
			var pp := Vector3(c.x + cos(a) * p_r, fy, c.z + sin(a) * p_r)
			_pillar(mb, pp, next_h, 0.72 if fi <= 3 else 0.58, "quartz_trim")
		# 每层金边檐口饰环（塑造极其精致繁复的立面层次感）
		mb.begin("gold_brass")
		mb.ring(fpos + Vector3(0, -0.25, 0), Vector3.UP, rout + 0.25, 0.28, 28, 6)
		mb.begin("glow_aqua" if fi % 2 == 1 else "glow_gold")
		mb.ring(fpos + Vector3(0, -0.75, 0), Vector3.UP, rout + 0.15, 0.16, 24, 5)

	# 2F 西侧直连单轨城堡总站的高架花廊天桥 (x = c.x - 35 -> c.x - 54, y = c.y + 16)
	var fy2 := c.y + float(FLOOR_HEIGHTS[1])
	var br_xf := Transform3D(Basis.IDENTITY, Vector3(c.x - 44.5, fy2 - 0.32, c.z))
	mb.begin("castle_marble")
	mb.box(br_xf, Vector3(22.0, 0.65, 8.8), 0.35)
	_add_col_box(_body_struct, br_xf, Vector3(22.0, 0.65, 8.8))
	mb.begin("white_stone")
	for bx_off: float in [-7.5, 0.0, 7.5]:
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x - 44.5 + bx_off, fy2 - 1.15, c.z)), Vector3(1.1, 1.3, 8.2), 0.35)
	mb.begin("wrought_iron")
	for sz: float in [-3.8, 3.8]:
		mb.beam(Vector3(c.x - 54.0, fy2 - 3.6, c.z + sz), Vector3(c.x - 44.5, fy2 - 0.6, c.z + sz), 0.22)
		mb.beam(Vector3(c.x - 35.0, fy2 - 3.6, c.z + sz), Vector3(c.x - 44.5, fy2 - 0.6, c.z + sz), 0.22)
	for sz: float in [-4.1, 4.1]:
		mb.begin("glass_rail")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x - 44.5, fy2 + 0.65, c.z + sz)), Vector3(21.5, 1.15, 0.16), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x - 44.5, fy2 + 1.25, c.z + sz)), Vector3(21.5, 0.16, 0.24), 0.35)
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, Vector3(c.x - 44.5, fy2 + 0.65, c.z + sz)), Vector3(21.5, 1.25, 0.3))

	# 3. 迪士尼童话巨城标志性繁复外立面：12 座高低错落海蓝鎏金尖塔群 + 飞扶壁 + 4 座彩绘玫瑰花窗
	# 3a. 4 座外角护卫尖塔（北两塔 z-39，南两塔北移至 z+20.5 彻底退出过山车隧道走廊！全部补碰撞与塔刹）
	for sx: float in [-1.0, 1.0]:
		_emit_fairy_spire_tower(mb, Vector3(c.x + 44.0 * sx, c.y, c.z - 39.0), 5.6, 36.0, 22.0, true, true, true)
		_emit_fairy_spire_tower(mb, Vector3(c.x + 44.0 * sx, c.y, c.z + 20.5), 5.4, 36.0, 22.0, true, true, true)
	# 3b. 4 座中环双联皇家尖塔（+16m 起升，直达 +78m，补碰撞与塔刹）
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_emit_fairy_spire_tower(mb, Vector3(c.x + 27.5 * sx, c.y + 14.0, c.z + 24.5 * sz), 4.4, 42.0, 22.0, true, true, true)
	# 3c. 3 座内簇礼仪尖塔（+32m 起升，直达 +98m，紧簇主塔打造童话群峰天际线！补碰撞）
	for tp in [Vector2(-15.5, -13.5), Vector2(15.5, -13.5), Vector2(0.0, 17.5)]:
		_emit_fairy_spire_tower(mb, Vector3(c.x + tp.x, c.y + 30.0, c.z + tp.y), 3.6, 44.0, 24.0, true, true, true)
	# 3d. 8 道宏伟哥特/童话飞扶壁斜肋（连接外塔与中环主体，极大丰富远景剪影）
	for i in range(8):
		var a := TAU * float(i) / 8.0 + PI / 8.0
		var p_low := Vector3(c.x + cos(a) * 42.0, c.y + 16.0, c.z + sin(a) * 38.0)
		var p_high := Vector3(c.x + cos(a) * 26.0, c.y + 46.0, c.z + sin(a) * 26.0)
		mb.begin("quartz_trim")
		mb.beam(p_low, p_high, 1.35)
		mb.begin("gold_brass")
		mb.beam(p_low + Vector3(0, 1.1, 0), p_high + Vector3(0, 1.1, 0), 0.35)

	# 3e. 四向巨型彩绘玫瑰花窗（位于 +38m 高度，配石雕花框与十字鎏金窗棂）
	for dir_v: Vector3 in [Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 0, 1)]:
		var wp: Vector3 = c + dir_v * 29.2 + Vector3(0, 38.5, 0)
		mb.begin("white_stone")
		mb.ring(wp, dir_v, 5.15, 0.36, 24, 6)
		mb.begin("gold_brass")
		mb.ring(wp, dir_v, 4.75, 0.24, 24, 6)
		var side_v := dir_v.cross(Vector3.UP).normalized()
		for mi_a in range(4):
			var ma := float(mi_a) * PI * 0.25
			var spoke := side_v * cos(ma) + Vector3.UP * sin(ma)
			mb.beam(wp + dir_v * 0.42 - spoke * 4.4, wp + dir_v * 0.42 + spoke * 4.4, 0.14)
		mb.begin("rose_window")
		mb.cylinder(wp - dir_v * 0.40, wp + dir_v * 0.40, 4.45, 20, true)

	# 3f. 6 道巨型悬瀑水帘（自 2F/4F 倾泻入星汐护城河）
	for wp_off: Vector3 in [
		Vector3(-49.0, 0.0, -18.0), Vector3(-49.0, 0.0, 18.0),
		Vector3(49.0, 0.0, -18.0), Vector3(49.0, 0.0, 18.0),
		Vector3(-22.0, 0.0, -45.0), Vector3(22.0, 0.0, -45.0),
	]:
		var fall_top: Vector3 = c + wp_off + Vector3(0, 18.5, 0)
		mb.begin("sea_tile")
		mb.box(Transform3D(Basis.IDENTITY, fall_top), Vector3(5.6, 1.2, 3.2), 0.35)
		mb.begin("waterfall")
		mb.box(Transform3D(Basis.IDENTITY, c + wp_off + Vector3(0, 8.2, 0)), Vector3(4.6, 20.8, 0.65), 0.22)

	# 4. 6F 顶层 (+86m) 巨型透光海蓝棱肋水晶穹顶 + 地面石拼罗盘纹饰 + 第 12 座中央至高主尖塔（+118m）
	var dome_base := Vector3(c.x, c.y + float(FLOOR_HEIGHTS[5]), c.z)
	_build_crystal_dome(mb, dome_base, 15.8, 14.5, 18)
	_ring_disk(mb, dome_base + Vector3(0, 0.05, 0), 10.6, 14.2, 0.0, 0.04, "plaza_slate", 24, false)
	mb.begin("gold_brass")
	mb.ring(dome_base + Vector3(0, 0.12, 0), Vector3.UP, 10.6, 0.10, 24, 5)
	mb.ring(dome_base + Vector3(0, 0.12, 0), Vector3.UP, 14.2, 0.10, 24, 5)
	for ci in range(8):
		var ca := TAU * float(ci) / 8.0
		mb.beam(dome_base + Vector3(cos(ca) * 9.8, 0.10, sin(ca) * 9.8), dome_base + Vector3(cos(ca) * 14.6, 0.10, sin(ca) * 14.6), 0.12)
	# 主尖塔自 +99m 冲天拔起至 +114.5m（外接 +118m 旋转鎏金海月星环顶冠）
	_emit_fairy_spire_tower(mb, Vector3(c.x, c.y + 98.0, c.z), 5.2, 4.0, 12.5, false, false, false)

	# 中央双透明全景玻璃电梯井（从 1F 通顶至 6F 穹顶）
	_build_glass_shaft(mb, c, SHAFT_R + 0.35, float(FLOOR_HEIGHTS[5]) + 8.0)

	var mesh := mb.build(mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "HaienGrandCastleMesh"
		mi.mesh = mesh
		# 2400m 超远视距确保全岛主城与海风站远眺即震撼可见！
		HaienMats.tag_mesh(mi, 2400.0, true)
		add_child(mi)

	# 旋转鎏金海月星环顶冠（+114m .. +118m）+ 柔光天际灯束
	_crown_pivot = Node3D.new()
	_crown_pivot.name = "HaienCastleCrown"
	_crown_pivot.position = Vector3(c.x, c.y + 114.5, c.z)
	add_child(_crown_pivot)

	var cb := MeshLib.new()
	cb.begin("gold_brass")
	cb.ring(Vector3.ZERO, Vector3.FORWARD, 7.6, 0.42, 32, 6)
	cb.ring(Vector3.ZERO, Vector3.RIGHT, 5.8, 0.32, 28, 6)
	cb.begin("glow_aqua")
	cb.cylinder(Vector3(0, -3.5, 0), Vector3(0, 3.0, 0), 0.68, 10, true)
	cb.begin("beam_soft")
	cb.box(Transform3D(Basis(Vector3.FORWARD, 0.42), Vector3(13.0, 3.2, 0)), Vector3(24.0, 0.85, 0.85))
	cb.box(Transform3D(Basis(Vector3.FORWARD, -0.42), Vector3(-13.0, 3.2, 0)), Vector3(24.0, 0.85, 0.85))
	var cm := cb.build(mats)
	if cm != null:
		var cmi := MeshInstance3D.new()
		cmi.name = "HaienCastleCrownMesh"
		cmi.mesh = cm
		HaienMats.tag_mesh(cmi, 2500.0, false)
		_crown_pivot.add_child(cmi)
	HaienHero.spawn_mesh(_crown_pivot, "castle_spire_finial", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.15), Vector3(0, 1.4, 0)), 2200.0, false)

	# 4 盏精选海风夜灯（严控全园动态光源总数 <= 8，点亮 1F 中转大厅、南翼隧道、3F 音乐厅、6F 皇冠云台）
	for lp in [
		[Vector3(c.x, c.y + 11.0, c.z), Color(0.76, 0.94, 1.0), 4.6, 48.0],
		[Vector3(c.x, c.y + 8.5, c.z + TUNNEL_Z_LOCAL), Color(1.0, 0.88, 0.62), 3.8, 36.0],
		[Vector3(c.x, c.y + 39.0, c.z), Color(0.95, 0.88, 0.68), 4.0, 38.0],
		[Vector3(c.x, c.y + 92.0, c.z), Color(0.68, 0.92, 1.0), 4.6, 42.0],
	]:
		var ol := OmniLight3D.new()
		ol.position = lp[0]
		ol.light_color = lp[1]
		ol.light_energy = float(lp[2])
		ol.omni_range = float(lp[3])
		ol.shadow_enabled = false
		add_child(ol)


func _build_1f_citadel_curtain_walls(mb: MeshLib, c: Vector3) -> void:
	# 1F 外围厚重童话城墙（x = ±49, z = ±44），配湿石基座墙裙、外立面哥特扶壁柱与内厅石柱列廊
	var hw := 49.0
	var hd := 44.0
	var h := 16.0
	# 东西城墙（z ∈ [-44..-7] 与 [+7..+29]；z ∈ [+31..+44] 为南翼过山车隧道口不封死！）
	for sx: float in [-1.0, 1.0]:
		var wx := c.x + hw * sx
		for seg in [[-44.0, -7.0], [7.0, 29.0]]:
			var z0 := float(seg[0])
			var z1 := float(seg[1])
			var len_z := z1 - z0
			var zm := c.z + (z0 + z1) * 0.5
			var xf := Transform3D(Basis.IDENTITY, Vector3(wx, c.y + h * 0.5, zm))
			mb.begin("wet_stone")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(wx, c.y + 0.15, zm)), Vector3(3.4, 2.8, len_z + 0.3), 0.35)
			mb.begin("castle_marble")
			mb.box(xf, Vector3(2.8, h, len_z), 0.35)
			mb.begin("quartz_trim")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(wx, c.y + h + 0.6, zm)), Vector3(3.4, 1.2, len_z + 0.4), 0.35)
			mb.begin("white_stone")
			for bz_off: float in [-len_z * 0.32, 0.0, len_z * 0.32]:
				mb.box(Transform3D(Basis.IDENTITY, Vector3(wx + 1.45 * sx, c.y + h * 0.45, zm + bz_off)), Vector3(0.85, h * 0.85, 1.4), 0.35)
				mb.box(Transform3D(Basis.IDENTITY, Vector3(wx - 1.45 * sx, c.y + h * 0.45, zm + bz_off)), Vector3(0.55, h * 0.85, 1.2), 0.35)
			_add_col_box(_body_struct, xf, Vector3(3.0, h, len_z))
		# 东西正门高拱门楣与雕花侧门柱
		var gate_xf := Transform3D(Basis.IDENTITY, Vector3(wx, c.y + 13.5, c.z))
		mb.begin("quartz_trim")
		mb.box(gate_xf, Vector3(3.4, 5.0, 15.0), 0.35)
		mb.begin("white_stone")
		for sz_g: float in [-7.1, 7.1]:
			mb.box(Transform3D(Basis.IDENTITY, Vector3(wx, c.y + 6.0, c.z + sz_g)), Vector3(3.6, 12.0, 1.1), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(wx + 1.8 * sx, c.y + 13.5, c.z)), Vector3(0.45, 2.2, 9.6), 0.35)
		_add_col_box(_body_rail, gate_xf, Vector3(3.4, 5.0, 15.0))

	# 南北城墙（x ∈ [-49..-7] 与 [+7..+49]）
	for sz: float in [-1.0, 1.0]:
		var wz := c.z + hd * sz
		for seg in [[-49.0, -7.0], [7.0, 49.0]]:
			var x0 := float(seg[0])
			var x1 := float(seg[1])
			var len_x := x1 - x0
			var xm := c.x + (x0 + x1) * 0.5
			var xf := Transform3D(Basis.IDENTITY, Vector3(xm, c.y + h * 0.5, wz))
			mb.begin("wet_stone")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(xm, c.y + 0.15, wz)), Vector3(len_x + 0.3, 2.8, 3.4), 0.35)
			mb.begin("castle_marble")
			mb.box(xf, Vector3(len_x, h, 2.8), 0.35)
			mb.begin("quartz_trim")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(xm, c.y + h + 0.6, wz)), Vector3(len_x + 0.4, 1.2, 3.4), 0.35)
			mb.begin("white_stone")
			for bx_off: float in [-len_x * 0.32, 0.0, len_x * 0.32]:
				mb.box(Transform3D(Basis.IDENTITY, Vector3(xm + bx_off, c.y + h * 0.45, wz + 1.45 * sz)), Vector3(1.4, h * 0.85, 0.85), 0.35)
				mb.box(Transform3D(Basis.IDENTITY, Vector3(xm + bx_off, c.y + h * 0.45, wz - 1.45 * sz)), Vector3(1.2, h * 0.85, 0.55), 0.35)
			_add_col_box(_body_struct, xf, Vector3(len_x, h, 3.0))
		var n_gate := Transform3D(Basis.IDENTITY, Vector3(c.x, c.y + 13.5, wz))
		mb.begin("quartz_trim")
		mb.box(n_gate, Vector3(15.0, 5.0, 3.4), 0.35)
		mb.begin("white_stone")
		for sx_g: float in [-7.1, 7.1]:
			mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + sx_g, c.y + 6.0, wz)), Vector3(1.1, 12.0, 3.6), 0.35)
		_add_col_box(_body_rail, n_gate, Vector3(15.0, 5.0, 3.4))


func _emit_fairy_spire_tower(mb: MeshLib, base: Vector3, radius: float, shaft_h: float, cone_h: float, with_windows: bool, with_col: bool = false, with_finial: bool = false) -> void:
	mb.begin("castle_marble")
	mb.cylinder(base, base + Vector3(0, shaft_h, 0), radius, 14, true)
	if with_col:
		var csh := CylinderShape3D.new()
		csh.radius = radius * 0.96
		csh.height = shaft_h
		var cs := CollisionShape3D.new()
		cs.shape = csh
		cs.position = base + Vector3(0, shaft_h * 0.5, 0)
		_body_struct.add_child(cs)
	mb.begin("quartz_trim")
	mb.cylinder(base + Vector3(0, shaft_h - 0.5, 0), base + Vector3(0, shaft_h + 1.4, 0), radius * 1.16, 14, true)
	mb.begin("gold_brass")
	mb.ring(base + Vector3(0, shaft_h + 1.45, 0), Vector3.UP, radius * 1.14, 0.24, 20, 6)
	mb.ring(base + Vector3(0, shaft_h * 0.55, 0), Vector3.UP, radius * 1.04, 0.22, 18, 6)
	if with_windows:
		for i in range(4):
			var a := TAU * float(i) / 4.0
			var wp := base + Vector3(cos(a) * (radius + 0.08), shaft_h * 0.76, sin(a) * (radius + 0.08))
			var b_rot := Basis(Vector3.UP, -a)
			mb.begin("wrought_iron")
			mb.box(Transform3D(b_rot, wp), Vector3(0.32, 3.3, 1.45), 0.35)
			mb.begin("rose_window")
			mb.box(Transform3D(b_rot, wp + Vector3(cos(a) * 0.06, 0, sin(a) * 0.06)), Vector3(0.28, 2.7, 0.95), 0.35)
			mb.begin("gold_brass")
			mb.box(Transform3D(b_rot, wp + Vector3(cos(a) * 0.14, 0, sin(a) * 0.14)), Vector3(0.14, 2.8, 0.12), 0.35)
	# 阶梯圆锥形海蓝琉璃瓦尖塔顶（6 段收尖）
	mb.begin("castle_spire_blue")
	var segs := 6
	for s in range(segs):
		var t0 := float(s) / float(segs)
		var r := lerpf(radius * 1.15, 0.35, t0)
		var y0 := shaft_h + 1.4 + t0 * cone_h
		var dh := (cone_h / float(segs)) + 0.12
		mb.cylinder(base + Vector3(0, y0, 0), base + Vector3(0, y0 + dh, 0), r, 14, true)
	mb.begin("gold_brass")
	mb.cylinder(base + Vector3(0, shaft_h + 1.4 + cone_h, 0), base + Vector3(0, shaft_h + 2.2 + cone_h, 0), 0.42, 8, true)
	if with_finial:
		var fin_scale := clampf(radius / 4.2, 0.72, 1.15)
		HaienHero.spawn_mesh(self, "castle_spire_finial", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * fin_scale), base + Vector3(0, shaft_h + 1.9 + cone_h, 0)), 1800.0, true)


func _build_1f_quest_hub_and_npcs() -> void:
	# 1F 皇家任务中转大厅：石拱门廊围壁 + 迎宾木作公告台 + 4 个主题 NPC 驻点拱龛 + Yuushya 雅致陈设
	var c := base_pos
	_notice_board_pos = c + Vector3(-18.0, 0.0, 0.0)

	var mb := MeshLib.new()
	# 1F 地面环缘石拼饰带与外圈建筑墙墩（消除白色毛坯仓库感，严格避让 4 门洞、z=298 隧道与 4 NPC 驻点）
	_ring_disk(mb, c + Vector3(0, 0.02, 0), 18.0, 21.2, 0.0, 0.03, "plaza_slate", 24, false)
	mb.begin("gold_brass")
	mb.ring(c + Vector3(0, 0.08, 0), Vector3.UP, 18.0, 0.08, 28, 5)
	mb.ring(c + Vector3(0, 0.08, 0), Vector3.UP, 21.2, 0.08, 28, 5)
	mb.begin("plaza_slate")
	for wx_s: float in [-47.2, 47.2]:
		for wz_o: float in [-34.0, -20.0, 18.0]:
			mb.box(Transform3D(Basis.IDENTITY, c + Vector3(wx_s, 1.35, wz_o)), Vector3(0.45, 2.7, 8.2), 0.35)
	for wz_s: float in [-42.2, 42.2]:
		for wx_o: float in [-36.0, -21.0, 21.0, 36.0]:
			mb.box(Transform3D(Basis.IDENTITY, c + Vector3(wx_o, 1.35, wz_s)), Vector3(8.2, 2.7, 0.45), 0.35)

	# 1F 海恩委托中转公告板基座与雕花木石框（低眩光海板底面 + 鎏金框眉）
	mb.begin("dark_timber")
	mb.box(Transform3D(Basis.IDENTITY, _notice_board_pos + Vector3(0, 0.65, 0)), Vector3(1.5, 1.3, 5.4), 0.35)
	for dz: float in [-2.55, 2.55]:
		mb.box(Transform3D(Basis.IDENTITY, _notice_board_pos + Vector3(0, 2.55, dz)), Vector3(0.72, 3.6, 0.48), 0.35)
	mb.begin("quartz_trim")
	mb.box(Transform3D(Basis.IDENTITY, _notice_board_pos + Vector3(0, 4.45, 0)), Vector3(1.15, 0.55, 5.8), 0.35)
	mb.begin("gold_brass")
	mb.box(Transform3D(Basis.IDENTITY, _notice_board_pos + Vector3(0, 2.7, 0)), Vector3(0.55, 2.9, 4.8), 0.35)
	mb.begin("sea_tile")
	mb.box(Transform3D(Basis.IDENTITY, _notice_board_pos + Vector3(-0.32, 2.7, 0)), Vector3(0.14, 2.3, 4.2), 0.35)
	_add_col_box(_body_struct, Transform3D(Basis.IDENTITY, _notice_board_pos + Vector3(0, 1.8, 0)), Vector3(1.5, 3.6, 5.2))

	# 4 个对称 NPC 驻点主题拱龛（全部由 HaienNpcSystem 生成林夕级人形，包括西南侧海恩院总管「陆川」）
	var slot_defs := {
		"west_north": c + Vector3(-13.5, 0.0, -13.5),
		"east_north": c + Vector3(13.5, 0.0, -13.5),
		"east_south": c + Vector3(13.5, 0.0, 13.5),
		"west_south": c + Vector3(-13.5, 0.0, 13.5),
	}
	for sid in slot_defs.keys():
		var sp: Vector3 = slot_defs[sid]
		mb.begin("sea_tile")
		mb.cylinder(sp, sp + Vector3(0, 0.25, 0), 2.8, 12, true)
		_add_col_box(_body_struct, Transform3D(Basis.IDENTITY, sp + Vector3(0, 0.12, 0)), Vector3(4.8, 0.25, 4.8))
		mb.begin("gold_brass")
		mb.ring(sp + Vector3(0, 0.28, 0), Vector3.UP, 2.75, 0.12, 16, 6)
		mb.begin("quartz_trim")
		for dx in [-2.2, 2.2]:
			mb.cylinder(sp + Vector3(dx, 0, -1.8), sp + Vector3(dx, 4.4, -1.8), 0.24, 8, true)
			_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, sp + Vector3(dx, 2.2, -1.8)), Vector3(0.55, 4.4, 0.55))
		mb.box(Transform3D(Basis.IDENTITY, sp + Vector3(0, 4.5, -1.8)), Vector3(5.2, 0.65, 0.8), 0.35)
		mb.begin("dark_timber")
		mb.box(Transform3D(Basis.IDENTITY, sp + Vector3(0, 4.95, -1.8)), Vector3(1.6, 0.42, 0.56), 0.35)
		_hub_npc_slots[sid] = {"pos": sp, "occupied": false, "npc": {}}

	# 1F 皇家休憩中庭填充：四组奢华休息沙发廊 + 花卉大理石柱坛 + Yuushya 吊灯/书柜/花钵陈设
	var y_props := {
		"ceiling_lamp_goth": [] as Array[Transform3D],
		"potted_blue_orchid": [] as Array[Transform3D],
		"potted_pink_tulip": [] as Array[Transform3D],
		"books_shelf_3": [] as Array[Transform3D],
		"table_lamp": [] as Array[Transform3D],
	}
	for lounge_off: Vector3 in [
		Vector3(-25.0, 0.0, -15.0),
		Vector3(-25.0, 0.0, 15.0),
		Vector3(25.0, 0.0, -15.0),
		Vector3(25.0, 0.0, 15.0),
	]:
		var lp: Vector3 = c + lounge_off
		mb.begin("warm_wood")
		mb.box(Transform3D(Basis.IDENTITY, lp + Vector3(0, 0.38, -1.2)), Vector3(4.2, 0.76, 1.1), 0.35)
		mb.box(Transform3D(Basis.IDENTITY, lp + Vector3(0, 0.38, 1.2)), Vector3(4.2, 0.76, 1.1), 0.35)
		mb.begin("velvet_royal")
		mb.box(Transform3D(Basis.IDENTITY, lp + Vector3(0, 0.48, -1.2)), Vector3(4.0, 0.24, 0.95), 0.35)
		mb.box(Transform3D(Basis.IDENTITY, lp + Vector3(0, 0.48, 1.2)), Vector3(4.0, 0.24, 0.95), 0.35)
		mb.begin("castle_marble")
		mb.cylinder(lp, lp + Vector3(0, 0.72, 0), 0.78, 10, true)
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, lp + Vector3(0, 0.45, -1.2)), Vector3(4.2, 0.9, 1.2))
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, lp + Vector3(0, 0.45, 1.2)), Vector3(4.2, 0.9, 1.2))
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, lp + Vector3(0, 0.36, 0)), Vector3(1.5, 0.72, 1.5))
		y_props["table_lamp"].append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.95), lp + Vector3(0, 0.72, 0)))
		y_props["ceiling_lamp_goth"].append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.45), lp + Vector3(0, 12.2, 0)))
	for urn_off: Vector3 in [
		Vector3(-34.0, 0.0, -7.0), Vector3(-34.0, 0.0, 7.0),
		Vector3(34.0, 0.0, -7.0), Vector3(34.0, 0.0, 7.0),
	]:
		var upos: Vector3 = c + urn_off
		mb.begin("sea_tile")
		mb.cylinder(upos, upos + Vector3(0, 1.1, 0), 1.05, 10, true)
		mb.begin("hedge_green")
		mb.cylinder(upos + Vector3(0, 1.1, 0), upos + Vector3(0, 2.2, 0), 0.85, 8, true)
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, upos + Vector3(0, 1.1, 0)), Vector3(2.1, 2.2, 2.1))
		y_props["potted_blue_orchid"].append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.15), upos + Vector3(0, 1.12, 0)))
	for bz_s: float in [-3.4, 3.4]:
		y_props["potted_pink_tulip"].append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.1), _notice_board_pos + Vector3(-0.9, 0.0, bz_s)))
		y_props["books_shelf_3"].append(Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * 1.2), _notice_board_pos + Vector3(1.5, 0.0, bz_s)))
	for pk: String in y_props.keys():
		var arr: Array[Transform3D] = y_props[pk]
		if not arr.is_empty():
			YuushyaKit.spawn_multimesh(self, pk, arr, 360.0, false, "Castle1F_" + pk)

	var hm := mb.build(mats)
	if hm != null:
		var hmi := MeshInstance3D.new()
		hmi.name = "HaienCastle1FHubMesh"
		hmi.mesh = hm
		HaienMats.tag_mesh(hmi, 850.0, true)
		add_child(hmi)

	_add_label(_notice_board_pos + Vector3(0, 5.1, 0), "✦ 海恩院 · 皇家任务中转公告板 ✦\n[E 查看游园印章 / 全岛委托 / 一键步行导航]", 28)

	# 注册全部 4 位常驻中转大厅使者（补齐西南侧海恩院总管「陆川」，并全部经由 HaienNpcSystem 以林夕级人形呈现）
	register_hub_npc("west_south", {
		"id": "luchuan", "name": "陆川", "role": "海恩院游乐园总管",
		"coat": "#244774", "pants": "#1d2738", "accent": "#f0c96a", "hair": "#2c221e",
		"hat_style": "director_tophat", "prop_style": "pocket_watch",
		"greeting": "欢迎来到海恩院！我是海恩院游乐园总管陆川，这里就是全园的调度中转大厅。",
		"body_lines": [
			"我们已经打通了包括西正门大广场在内的全部 5 座出入口与园内缓坡路网，1~6F 螺旋梯也已升级为丝滑斜坡并装好内外双侧护栏。",
			"大厅内的公告板和每位伙伴都能帮你开启任意游乐/场馆的 3D 金色步行导航；如果你想体验全园风景，也可以乘坐 2F 环园单轨或从 6F 云台自由跃下！",
		],
		"action_label": "开启全园导览与印章盘点",
		"action_kind": "open_notice",
	})
	register_hub_npc("west_north", {
		"id": "xiyin", "name": "汐音", "role": "海恩院首席导览官",
		"coat": "#4ba8d8", "pants": "#f2f4f8", "accent": "#ffd97d", "hair": "#2f243a",
		"hat_style": "shell_crown", "prop_style": "star_atlas",
		"greeting": "欢迎来到 118 米高的「海恩蔚蓝童话巨城」皇家任务中转大厅！",
		"body_lines": [
			"整座海恩院现已精修为五大主题微聚落：海韵迎宾主街、潮汐奇幻庭院、逐浪探险港湾、碧波水晶峡谷、云境星辰高地与蔚蓝月牙度假湾。",
			"大厅中央的全景透明电梯按 [E] 可直达 6F 118m 皇冠云台，或按 [1~6] 前往镜光迷宫、管风琴音乐厅与占星烟花总控台。",
			"所有过山车、单轨与游船均支持无遮挡 360° 自由观景视角，乘坐时用鼠标或 [A/D/方向键] 即可任意看风景，按 [V] 切视角、[R] 回正！",
		],
		"action_label": "点亮海月烟花大秀",
		"action_kind": "fireworks",
	})
	register_hub_npc("east_north", {
		"id": "lingchao", "name": "聆潮", "role": "城堡首席乐师",
		"coat": "#e88b7d", "pants": "#2a3548", "accent": "#ffe08c", "hair": "#3b2820",
		"hat_style": "beret", "prop_style": "baton",
		"greeting": "听见潮汐与风铃的共鸣了吗？我是驻守海恩巨城的乐师聆潮。",
		"body_lines": [
			"乘坐电梯或走全新丝滑螺旋梯前往 3F「潮汐音乐管风琴厅」，那里悬挂着 12 组海风鎏金贝壳风铃与巨型金管管风琴。",
			"只需在 3F 依次拂响任意 3 组风铃，即可唤醒「海恩星光和弦」并盖下专属乐章印章！",
			"另外在最南端的蔚蓝月牙度假湾，还有一段 16 阶踩踏式贝壳钢琴步道等你演奏。",
		],
		"action_label": "前往 3F 管风琴厅",
		"action_kind": "goto_floor_2",
	})
	register_hub_npc("east_south", {
		"id": "bozhou", "name": "泊舟", "role": "海风总建筑师",
		"coat": "#395e8a", "pants": "#26303d", "accent": "#7ed6e8", "hair": "#25201e",
		"hat_style": "captain_cap", "prop_style": "blueprint_roll",
		"greeting": "你好旅伴！这座占地 20 万㎡ 的封闭海风梦境乐园正是由我们团队精工重构的。",
		"body_lines": [
			"三条高架轨道已全部重新校线避让建筑模型并拓宽南翼瀑布拱洞；所有场馆、棕榈树、喷泉与灯塔也补齐了实体碰撞。",
			"2F 东厅还藏着「水晶镜光迷宫」，找到中央的星月珍珠匣就能获得城堡探险印章！",
			"另外高空与海面自动拉回限制已解除，登上 6F 云台想从外面一跃而下或下海游泳也完全自由！",
		],
		"action_label": "前往 2F 镜光迷宫",
		"action_kind": "goto_floor_1",
	})


func _spawn_npc_figure(pos: Vector3, npc_def: Dictionary) -> Node3D:
	var nd := Node3D.new()
	nd.name = "HubNPC_%s" % str(npc_def.get("id", "npc"))
	nd.position = pos + Vector3(0, 0.25, 0)
	var b := MeshLib.new()
	b.begin(str(npc_def.get("body_mat", "aqua_metal")))
	b.cylinder(Vector3(0, 0.0, 0), Vector3(0, 1.38, 0), 0.42, 10, true)
	b.begin("white_stone")
	b.cylinder(Vector3(0, 1.42, 0), Vector3(0, 1.92, 0), 0.26, 10, true)
	b.begin(str(npc_def.get("accent_mat", "gold_brass")))
	b.ring(Vector3(0, 2.02, 0), Vector3.UP, 0.34, 0.08, 12, 5)
	var m := b.build(mats)
	if m != null:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		HaienMats.tag_mesh(mi, 420.0, true)
		nd.add_child(mi)
	var lbl := Label3D.new()
	lbl.text = "✦ %s · %s ✦\n[E 对话互动]" % [str(npc_def.get("name", "使者")), str(npc_def.get("role", "任务使者"))]
	lbl.font_size = 34
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color("#fff4cf")
	lbl.outline_modulate = Color("#162844")
	lbl.outline_size = 7
	lbl.position = Vector3(0, 2.85, 0)
	nd.add_child(lbl)
	add_child(nd)
	return nd


func _build_2f_crystal_mirror_maze() -> void:
	# 2F 东半厅可步行闯关的「水晶镜光迷宫」（透光玻璃墙 + 鎏金框 + 中央星月珍珠宝箱）
	var y2 := base_pos.y + float(FLOOR_HEIGHTS[1])
	var mc := Vector3(base_pos.x + 21.0, y2, base_pos.z)
	_maze_chest_pos = mc

	var mb := MeshLib.new()
	# 2 层同心方环迷宫壁（留宽 4.2m 通道，绝不卡人，清晰有趣的寻路感）
	var wall_segs := [
		# 外环（边长 22m，西侧留宽入口）
		[Vector3(mc.x - 11.0, y2, mc.z - 6.5), Vector3(0.45, 3.8, 9.0)],
		[Vector3(mc.x - 11.0, y2, mc.z + 6.5), Vector3(0.45, 3.8, 9.0)],
		[Vector3(mc.x, y2, mc.z - 11.0), Vector3(22.0, 3.8, 0.45)],
		[Vector3(mc.x, y2, mc.z + 11.0), Vector3(22.0, 3.8, 0.45)],
		[Vector3(mc.x + 11.0, y2, mc.z), Vector3(0.45, 3.8, 22.0)],
		# 内环（边长 11m，东侧留 4.6m 开口，需绕过外廊再入内芯！）
		[Vector3(mc.x - 5.5, y2, mc.z), Vector3(0.45, 3.8, 11.0)],
		[Vector3(mc.x, y2, mc.z - 5.5), Vector3(11.0, 3.8, 0.45)],
		[Vector3(mc.x, y2, mc.z + 5.5), Vector3(11.0, 3.8, 0.45)],
	]
	for ws in wall_segs:
		var wp: Vector3 = ws[0] + Vector3(0, 1.9, 0)
		var wsz: Vector3 = ws[1]
		mb.begin("glass_rail")
		mb.box(Transform3D(Basis.IDENTITY, wp), wsz, 0.35)
		mb.begin("warm_wood")
		mb.box(Transform3D(Basis.IDENTITY, wp + Vector3(0, -1.78, 0)), Vector3(wsz.x + 0.14, 0.28, wsz.z + 0.14), 0.35)
		var seg_span := maxf(wsz.x, wsz.z)
		var stiles := maxi(2, int(round(seg_span / 4.2)) + 1)
		for si in range(stiles):
			var frac := -0.48 + 0.96 * (float(si) / float(maxi(1, stiles - 1)))
			var off := Vector3(wsz.x * frac if wsz.x > wsz.z else 0.0, 0.0, wsz.z * frac if wsz.z >= wsz.x else 0.0)
			mb.box(Transform3D(Basis.IDENTITY, wp + off), Vector3(0.24, wsz.y + 0.08, 0.52) if wsz.x >= wsz.z else Vector3(0.52, wsz.y + 0.08, 0.24), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(Basis.IDENTITY, wp + Vector3(0, 1.95, 0)), Vector3(wsz.x + 0.14, 0.20, wsz.z + 0.14), 0.35)
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, wp), wsz + Vector3(0.1, 0.0, 0.1))

	# 迷宫中央发光「星月珍珠宝箱」基座（实木镶铜箱体 + 珍珠顶冠，补齐 Layer-2 碰撞）
	mb.begin("sea_tile")
	mb.cylinder(mc, mc + Vector3(0, 0.7, 0), 1.8, 12, true)
	mb.begin("dark_timber")
	mb.box(Transform3D(Basis.IDENTITY, mc + Vector3(0, 1.15, 0)), Vector3(1.36, 0.85, 1.04), 0.35)
	mb.begin("gold_brass")
	mb.box(Transform3D(Basis.IDENTITY, mc + Vector3(0, 1.62, 0)), Vector3(1.42, 0.22, 1.10), 0.35)
	mb.begin("glow_gold")
	mb.box(Transform3D(Basis.IDENTITY, mc + Vector3(0, 1.25, -0.54)), Vector3(0.32, 0.32, 0.12), 0.35)
	_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, mc + Vector3(0, 0.85, 0)), Vector3(3.5, 1.7, 3.5))

	var mm := mb.build(mats)
	if mm != null:
		var mmi := MeshInstance3D.new()
		mmi.name = "Haien2FMirrorMazeMesh"
		mmi.mesh = mm
		HaienMats.tag_mesh(mmi, 650.0, false)
		add_child(mmi)

	YuushyaKit.spawn_multimesh(self, "potted_blue_orchid", [
		Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.1), mc + Vector3(-12.2, 0.0, -3.2)),
		Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.1), mc + Vector3(-12.2, 0.0, 3.2)),
	], 240.0, false, "Castle2FMazeFlora")

	_add_label(mc + Vector3(-11.0, 4.8, 0), "✦ 2F 水晶镜光迷宫入口 ✦\n穿过晶壁寻觅星月珍珠匣", 24)
	_add_label(mc + Vector3(0, 2.8, 0), "✦ 星月珍珠宝箱 ✦\n[E 开启领取城堡迷宫印章]", 24)


func _build_3f_pipe_organ_and_chimes() -> void:
	# 3F 潮汐音乐管风琴厅 (+32m)：北翼精雕木壳潮汐管风琴壁 + 12 组可交互鎏金贝壳风铃
	var y3 := base_pos.y + float(FLOOR_HEIGHTS[2])
	var mb := MeshLib.new()

	# 宏伟潮汐管风琴（深木音栓柜 + 分层风管冠饰 + 金石交替音管）
	var organ_base := Vector3(base_pos.x, y3, base_pos.z - 22.5)
	mb.begin("dark_timber")
	mb.box(Transform3D(Basis.IDENTITY, organ_base + Vector3(0, 1.8, 0)), Vector3(18.0, 3.6, 2.6), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, organ_base + Vector3(0, 0.8, 1.55)), Vector3(3.6, 1.4, 1.0), 0.35)
	mb.begin("quartz_trim")
	mb.box(Transform3D(Basis.IDENTITY, organ_base + Vector3(0, 3.7, 0)), Vector3(18.6, 0.35, 2.9), 0.35)
	_add_col_box(_body_struct, Transform3D(Basis.IDENTITY, organ_base + Vector3(0, 3.0, 0)), Vector3(18.2, 6.0, 2.8))
	for i in range(15):
		var ox := -7.0 + float(i) * 1.0
		var h_pipe := 11.5 - absf(ox) * 0.72
		mb.begin("gold_brass" if i % 2 == 0 else "quartz_trim")
		mb.cylinder(organ_base + Vector3(ox, 3.4, 0), organ_base + Vector3(ox, 3.4 + h_pipe, 0), 0.32, 8, true)

	# 12 组环列悬浮可奏鸣贝壳风铃
	for i in range(12):
		var a := TAU * float(i) / 12.0
		var p := Vector3(base_pos.x + cos(a) * 15.5, y3, base_pos.z + sin(a) * 15.5)
		_chimes.append({"pos": p, "note": i % 16})
		mb.begin("gold_brass")
		mb.cylinder(p + Vector3(0, 2.8, 0), p + Vector3(0, 5.2, 0), 0.14, 6, true)
		mb.begin("glow_gold" if i % 2 == 0 else "glow_aqua")
		mb.box(Transform3D(Basis.IDENTITY, p + Vector3(0, 2.1, 0)), Vector3(0.85, 1.25, 0.85), 0.35)

	var m := mb.build(mats)
	if m != null:
		var mi := MeshInstance3D.new()
		mi.name = "Haien3FOrganChimesMesh"
		mi.mesh = m
		HaienMats.tag_mesh(mi, 650.0, false)
		add_child(mi)

	YuushyaKit.spawn_multimesh(self, "potted_pink_tulip", [
		Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.15), organ_base + Vector3(-10.2, 0.0, 1.6)),
		Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.15), organ_base + Vector3(10.2, 0.0, 1.6)),
	], 240.0, false, "Castle3FOrganFlora")

	_add_label(organ_base + Vector3(0, 15.2, 1.5), "✦ 3F 潮汐音乐管风琴厅 ✦\n按 [E] 拂响任意 3 组风铃解锁星光和弦", 26)


func _build_4f_sky_garden_tea_seats() -> void:
	# 4F 蔚蓝空中花庭 & 悬瀑茶廊 (+48m)：3 处实木花架凉亭观海茶座 + Yuushya 桌椅茶花
	var y4 := base_pos.y + float(FLOOR_HEIGHTS[3])
	var mb := MeshLib.new()
	var seat_angles := [PI, PI * 0.5, 0.0] # 正西(望主街)、正南(望南湾)、正东(望东海过山车)
	var seat_names := ["主街全景茶座", "南湾悬瀑茶座", "东海观浪茶座"]
	var tea_flora: Array[Transform3D] = []
	var tea_chairs: Array[Transform3D] = []
	for i in range(seat_angles.size()):
		var a := float(seat_angles[i])
		var sp := Vector3(base_pos.x + cos(a) * 18.5, y4, base_pos.z + sin(a) * 18.5)
		var out_dir := Vector3(cos(a), 0.0, sin(a)).normalized()
		mb.begin("wood_deck")
		mb.cylinder(sp, sp + Vector3(0, 0.25, 0), 3.4, 12, true)
		mb.begin("sand_timber")
		for pi_c in range(4):
			var pa := a + PI * 0.25 + float(pi_c) * PI * 0.5
			var post_b := sp + Vector3(cos(pa) * 2.4, 0.22, sin(pa) * 2.4)
			mb.cylinder(post_b, post_b + Vector3(0, 3.4, 0), 0.14, 8, true)
		mb.begin("warm_wood")
		mb.ring(sp + Vector3(0, 3.55, 0), Vector3.UP, 2.5, 0.16, 12, 4)
		mb.begin("gold_brass")
		mb.box(Transform3D(Basis.IDENTITY, sp + Vector3(0, 0.55, 0)), Vector3(1.6, 0.65, 1.6), 0.35)
		mb.begin("cloth_sail")
		mb.cylinder(sp + Vector3(0, 3.65, 0), sp + Vector3(0, 4.15, 0), 3.2, 10, true)
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, sp + Vector3(0, 0.55, 0)), Vector3(1.7, 0.9, 1.7))
		_tea_seats.append({"pos": sp + Vector3(0, 0.85, 0), "look_dir": out_dir, "name": seat_names[i], "exit": sp - out_dir * 3.0 + Vector3(0, 0.3, 0)})
		tea_flora.append(Transform3D(Basis.IDENTITY, sp + Vector3(cos(a + 0.55) * 2.9, 0.25, sin(a + 0.55) * 2.9)))
		tea_chairs.append(Transform3D(Basis(Vector3.UP, -a + PI * 0.5), sp - out_dir * 1.45 + Vector3(0, 0.25, 0)))
		_add_label(sp + Vector3(0, 4.6, 0), "✦ 4F %s ✦\n[E 落座品茶观瀑]" % seat_names[i], 24)

	YuushyaKit.spawn_multimesh(self, "potted_pink_tulip", tea_flora, 220.0, false, "Castle4FTeaFlora")
	YuushyaKit.spawn_multimesh(self, "chair_cafe", tea_chairs, 220.0, false, "Castle4FTeaChairs")

	var m := mb.build(mats)
	if m != null:
		var mi := MeshInstance3D.new()
		mi.name = "Haien4FTeaGardenMesh"
		mi.mesh = m
		HaienMats.tag_mesh(mi, 650.0, false)
		add_child(mi)


func _build_5f_observatory_and_console() -> void:
	# 5F 星海占星密室 & 烟花总控台 (+66m)：铁艺穹肋 + 悬浮星象仪
	var y5 := base_pos.y + float(FLOOR_HEIGHTS[4])
	_fireworks_console_pos = Vector3(base_pos.x, y5, base_pos.z - 13.5)

	var mb := MeshLib.new()
	mb.begin("gold_brass")
	mb.cylinder(_fireworks_console_pos, _fireworks_console_pos + Vector3(0, 1.25, 0), 1.35, 12, true)
	mb.begin("wrought_iron")
	for ri in range(8):
		var ra := TAU * float(ri) / 8.0
		var p_low := Vector3(base_pos.x + cos(ra) * 16.5, y5 + 4.5, base_pos.z + sin(ra) * 16.5)
		var p_top := Vector3(base_pos.x + cos(ra) * 4.5, y5 + 15.8, base_pos.z + sin(ra) * 4.5)
		mb.beam(p_low, p_top, 0.26)
	mb.begin("glow_aqua")
	mb.box(Transform3D(Basis.IDENTITY, _fireworks_console_pos + Vector3(0, 1.65, 0)), Vector3(1.4, 0.55, 0.9), 0.35)
	_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, _fireworks_console_pos + Vector3(0, 0.9, 0)), Vector3(2.6, 1.8, 2.6))
	var m := mb.build(mats)
	if m != null:
		var mi := MeshInstance3D.new()
		mi.name = "Haien5FConsoleMesh"
		mi.mesh = m
		HaienMats.tag_mesh(mi, 650.0, false)
		add_child(mi)

	_orrery_5f = Node3D.new()
	_orrery_5f.name = "Castle5FOrrery"
	_orrery_5f.position = Vector3(base_pos.x, y5 + 7.5, base_pos.z)
	var ob := MeshLib.new()
	ob.begin("gold_brass")
	ob.ring(Vector3.ZERO, Vector3.UP, 11.2, 0.24, 32, 6)
	ob.ring(Vector3.ZERO, Vector3(0.4, 0.9, 0.2).normalized(), 9.2, 0.18, 28, 6)
	var om := ob.build(mats)
	if om != null:
		var omi := MeshInstance3D.new()
		omi.mesh = om
		HaienMats.tag_mesh(omi, 650.0, false)
		_orrery_5f.add_child(omi)
	HaienHero.spawn_mesh(_orrery_5f, "orrery_astrolabe", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.55), Vector3(0, -1.8, 0)), 500.0, false)
	add_child(_orrery_5f)

	_add_label(_fireworks_console_pos + Vector3(0, 2.8, 0), "✦ 5F 海月烟花水舞总控台 ✦\n[1 蔚蓝 / 2 鎏金 / 3 珊瑚] · [E 立即点亮大秀]", 26)


func _build_crystal_dome(mb: MeshLib, base: Vector3, radius: float, height: float, segs: int) -> void:
	var rings := 5
	for ri in range(rings):
		var t0 := float(ri) / float(rings)
		var t1 := float(ri + 1) / float(rings)
		var a0 := t0 * PI * 0.48
		var a1 := t1 * PI * 0.48
		var r0 := radius * cos(a0)
		var r1 := radius * cos(a1)
		var y0 := base.y + height * sin(a0)
		var y1 := base.y + height * sin(a1)
		for si in range(segs):
			var ph0 := TAU * float(si) / float(segs)
			var ph1 := TAU * float(si + 1) / float(segs)
			var p00 := Vector3(base.x + cos(ph0) * r0, y0, base.z + sin(ph0) * r0)
			var p10 := Vector3(base.x + cos(ph1) * r0, y0, base.z + sin(ph1) * r0)
			var p11 := Vector3(base.x + cos(ph1) * r1, y1, base.z + sin(ph1) * r1)
			var p01 := Vector3(base.x + cos(ph0) * r1, y1, base.z + sin(ph0) * r1)
			mb.begin("crystal_dome")
			mb.add_quad(p00, p10, p11, p01, 0.14)
			if si % 2 == 0:
				mb.begin("quartz_trim")
				mb.beam(p00, p01, 0.34)
	mb.begin("gold_brass")
	mb.ring(base + Vector3(0, 0.15, 0), Vector3.UP, radius + 0.15, 0.30, segs * 2, 6)


func _build_glass_shaft(mb: MeshLib, c: Vector3, rad: float, total_h: float) -> void:
	var cols := 8
	for i in range(cols):
		var a := TAU * float(i) / float(cols)
		var p := Vector3(c.x + cos(a) * rad, c.y, c.z + sin(a) * rad)
		mb.begin("steel_white")
		mb.cylinder(p, p + Vector3(0, total_h, 0), 0.16, 6, true)
		# 西侧留宽敞乘梯入口，其余 7 根井道柱与透明井壁补齐 Layer-2 碰撞
		if cos(a) >= -0.70:
			_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, p + Vector3(0, total_h * 0.5, 0)), Vector3(0.38, total_h, 0.38))
	for fi in range(FLOOR_HEIGHTS.size()):
		var fy := c.y + float(FLOOR_HEIGHTS[fi])
		mb.begin("gold_brass")
		mb.ring(Vector3(c.x, fy + 0.08, c.z), Vector3.UP, rad, 0.14, 24, 6)
		if fi < FLOOR_HEIGHTS.size() - 1:
			var next_fy := c.y + float(FLOOR_HEIGHTS[fi + 1])
			var seg_h := next_fy - fy
			for si in range(cols):
				var a0 := TAU * float(si) / float(cols)
				var a1 := TAU * float(si + 1) / float(cols)
				var am := (a0 + a1) * 0.5
				if cos(am) < -0.60:
					continue
				var dir_r := Vector3(cos(am), 0.0, sin(am))
				var dir_t := Vector3(-sin(am), 0.0, cos(am))
				var chord := 2.0 * rad * sin(PI / float(cols))
				var panel_xf := Transform3D(Basis(dir_r, Vector3.UP, -dir_t), Vector3(c.x, fy + 1.2 + (seg_h - 1.2) * 0.5, c.z) + dir_r * rad)
				_add_col_box(_body_rail, panel_xf, Vector3(0.22, maxf(1.5, seg_h - 1.2), chord))


func _build_spiral_stairs() -> void:
	# 宽阔 <=21° 连续丝滑斜坡碰撞螺旋礼仪步梯（1F -> 6F 无顿挫畅行）+ 内外双侧连续护栏 + 全层口准确留口桥接！
	var mb := MeshLib.new()
	var c := base_pos
	var ang := 0.0
	var floor_arr_angs: Array[float] = []
	var floor_dep_angs: Array[float] = []

	for fi in range(FLOOR_HEIGHTS.size() - 1):
		var y0 := c.y + float(FLOOR_HEIGHTS[fi])
		var y1 := c.y + float(FLOOR_HEIGHTS[fi + 1])
		var rise_total := y1 - y0
		var steps := int(round(rise_total / 0.34))
		var dy := rise_total / float(steps)
		var step_arc := 0.94
		var d_ang := step_arc / STAIR_MID_R
		var ang_start := ang
		var ang_end := ang + float(steps) * d_ang
		floor_dep_angs.append(ang_start)
		floor_arr_angs.append(ang_end)

		# 1. 纯视觉阶梯踏步（不设离散碰撞，消除走一下跳一下卡顿）
		for s in range(steps):
			var sy := y0 + (float(s) + 0.5) * dy - 0.14
			var sa := ang + (float(s) + 0.5) * d_ang
			var dir_rad := Vector3(cos(sa), 0.0, sin(sa))
			var dir_tan := Vector3(-sin(sa), 0.0, cos(sa))
			var b := Basis(dir_rad, Vector3.UP, -dir_tan)
			var pos := Vector3(c.x, sy, c.z) + dir_rad * STAIR_MID_R
			var sz := Vector3(STAIR_OUTER_R - STAIR_INNER_R - 0.10, 0.28, step_arc + 0.16)
			mb.begin("castle_marble" if s % 2 == 0 else "wood_deck")
			mb.box(Transform3D(b, pos), sz, 0.35)

		# 2. 连续丝滑倾斜斜坡碰撞板 + 内外双侧连续 1.15m 玻璃鎏金护栏（Layer 2）
		var slope_segs := 16
		var d_ang_seg := (ang_end - ang_start) / float(slope_segs)
		var stair_w := STAIR_OUTER_R - STAIR_INNER_R + 0.35
		for si in range(slope_segs):
			var sa0 := ang_start + float(si) * d_ang_seg
			var sa1 := ang_start + float(si + 1) * d_ang_seg
			var sy0 := y0 + rise_total * (float(si) / float(slope_segs))
			var sy1 := y0 + rise_total * (float(si + 1) / float(slope_segs))

			# 中心线连续斜坡碰撞体（Layer 1）
			var p0 := Vector3(c.x + cos(sa0) * STAIR_MID_R, sy0, c.z + sin(sa0) * STAIR_MID_R)
			var p1 := Vector3(c.x + cos(sa1) * STAIR_MID_R, sy1, c.z + sin(sa1) * STAIR_MID_R)
			var v := p1 - p0
			var seg_l := v.length() + 0.30
			var fwd := v.normalized()
			var right := fwd.cross(Vector3.UP).normalized()
			var up := right.cross(fwd).normalized()
			var bs := Basis(right, up, -fwd)
			var mid := (p0 + p1) * 0.5 - up * 0.18
			_add_col_box(_body_struct, Transform3D(bs, mid), Vector3(stair_w, 0.36, seg_l))

			# 内侧 & 外侧双护栏（玻璃栏板 + 鎏金扶手 + Layer-2 连续防坠碰撞）
			for r_rail: float in [STAIR_INNER_R - 0.04, STAIR_OUTER_R + 0.04]:
				var rp0 := Vector3(c.x + cos(sa0) * r_rail, sy0, c.z + sin(sa0) * r_rail)
				var rp1 := Vector3(c.x + cos(sa1) * r_rail, sy1, c.z + sin(sa1) * r_rail)
				var rv := rp1 - rp0
				var rl := rv.length() + 0.18
				var rfwd := rv.normalized()
				var rright := rfwd.cross(Vector3.UP).normalized()
				var rup := rright.cross(rfwd).normalized()
				var rbs := Basis(rright, rup, -rfwd)
				var rmid := (rp0 + rp1) * 0.5 + Vector3(0.0, 0.56, 0.0)
				mb.begin("glass_rail")
				mb.box(Transform3D(rbs, rmid), Vector3(0.10, 1.04, rl), 0.35)
				mb.begin("gold_brass")
				mb.box(Transform3D(rbs, rmid + Vector3(0.0, 0.54, 0.0)), Vector3(0.18, 0.10, rl + 0.04), 0.35)
				_add_col_box(_body_rail, Transform3D(rbs, rmid), Vector3(0.24, 1.20, rl))

		# 3. 每一层底部/顶部平接平台（桥接楼梯与外围楼板 r∈[5.5, 9.8]，绝不留缝！）
		var landing_span_start := ang_start - 0.32
		var landing_span_end := ang_start + 0.12
		_emit_stair_landing_arc(mb, c, y0, landing_span_start, landing_span_end)
		if fi == FLOOR_HEIGHTS.size() - 2:
			_emit_stair_landing_arc(mb, c, y1, ang_end - 0.10, ang_end + 0.38)
		else:
			_emit_stair_landing_arc(mb, c, y1, ang_end - 0.08, ang_end + 0.50)

		ang = ang_end + 0.45

	# 4. 2F~6F 楼梯井内环连续防坠护栏（仅在每层平台接驳口留净宽通道，并在 6F 顶层平台末端加封横栏）
	for fi in range(1, FLOOR_HEIGHTS.size()):
		var fy := c.y + float(FLOOR_HEIGHTS[fi])
		var fpos := Vector3(c.x, fy, c.z)
		var arr_a := wrapf(floor_arr_angs[fi - 1], 0.0, TAU)
		var is_top := (fi == FLOOR_HEIGHTS.size() - 1)
		var exit_span := 0.34 if is_top else 0.43
		var rim_r := STAIR_OUTER_R + 0.45
		var segs := 36
		for si in range(segs):
			var a0 := TAU * float(si) / float(segs)
			var a1 := TAU * float(si + 1) / float(segs)
			var am := wrapf((a0 + a1) * 0.5, 0.0, TAU)
			var da := fposmod(am - arr_a, TAU)
			if da >= 0.01 and da <= exit_span:
				continue
			var chord := 2.0 * rim_r * sin(PI / float(segs)) + 0.14
			var dir_r := Vector3(cos(am), 0.0, sin(am))
			var dir_t := Vector3(-sin(am), 0.0, cos(am))
			var xf := Transform3D(Basis(dir_r, Vector3.UP, dir_t), Vector3(fpos.x, fpos.y + 0.58, fpos.z) + dir_r * rim_r)
			mb.begin("glass_rail")
			mb.box(xf, Vector3(0.12, 1.12, chord), 0.4)
			mb.begin("gold_brass")
			mb.box(Transform3D(xf.basis, xf.origin + Vector3(0, 0.58, 0)), Vector3(0.20, 0.10, chord + 0.06), 0.4)
			_add_col_box(_body_rail, xf, Vector3(0.28, 1.24, chord))
		# 通道两侧径向收口短护栏，封死楼梯外侧栏杆与楼板内环栏杆之间的角隅缝隙
		for stub_off: float in [0.0, exit_span]:
			var sa := arr_a + stub_off
			var s_r := Vector3(cos(sa), 0.0, sin(sa))
			var s_t := Vector3(-sin(sa), 0.0, cos(sa))
			var r0 := STAIR_OUTER_R + 0.04
			var r1 := rim_r + 0.04
			var slen := r1 - r0 + 0.08
			var sxf := Transform3D(Basis(s_t, Vector3.UP, -s_r), Vector3(fpos.x, fpos.y + 0.58, fpos.z) + s_r * ((r0 + r1) * 0.5))
			mb.begin("glass_rail")
			mb.box(sxf, Vector3(0.10, 1.12, slen), 0.35)
			mb.begin("gold_brass")
			mb.box(Transform3D(sxf.basis, sxf.origin + Vector3(0, 0.58, 0)), Vector3(0.18, 0.10, slen + 0.04), 0.35)
			_add_col_box(_body_rail, sxf, Vector3(0.24, 1.24, slen))
		# 6F 顶层楼梯终点横栏：封闭顶层休息平台末端，防止登顶后继续前行跌落回 5F
		if is_top:
			var end_a := arr_a + 0.38
			var e_r := Vector3(cos(end_a), 0.0, sin(end_a))
			var e_t := Vector3(-sin(end_a), 0.0, cos(end_a))
			var er0 := STAIR_INNER_R - 0.04
			var er1 := rim_r + 0.04
			var elen := er1 - er0
			var exf := Transform3D(Basis(e_t, Vector3.UP, -e_r), Vector3(fpos.x, fpos.y + 0.58, fpos.z) + e_r * ((er0 + er1) * 0.5))
			mb.begin("glass_rail")
			mb.box(exf, Vector3(0.12, 1.12, elen), 0.35)
			mb.begin("gold_brass")
			mb.box(Transform3D(exf.basis, exf.origin + Vector3(0, 0.58, 0)), Vector3(0.20, 0.10, elen + 0.06), 0.35)
			_add_col_box(_body_rail, exf, Vector3(0.26, 1.24, elen))

	var sm := mb.build(mats)
	if sm != null:
		var smi := MeshInstance3D.new()
		smi.name = "HaienCastleSpiralStairsMesh"
		smi.mesh = sm
		HaienMats.tag_mesh(smi, 950.0, true)
		add_child(smi)


func _emit_stair_landing_arc(mb: MeshLib, c: Vector3, fy: float, a0: float, a1: float) -> void:
	var segs := 4
	var r_in := STAIR_INNER_R - 0.1
	var r_out := STAIR_OUTER_R + 1.05
	var r_mid := (r_in + r_out) * 0.5
	var rad_w := r_out - r_in
	for i in range(segs):
		var sa0 := lerpf(a0, a1, float(i) / float(segs))
		var sa1 := lerpf(a0, a1, float(i + 1) / float(segs))
		var am := (sa0 + sa1) * 0.5
		var chord := r_out * absf(sa1 - sa0) + 0.25
		var dir_r := Vector3(cos(am), 0.0, sin(am))
		var dir_t := Vector3(-sin(am), 0.0, cos(am))
		var xf := Transform3D(Basis(dir_r, Vector3.UP, -dir_t), Vector3(c.x, fy - 0.22, c.z) + dir_r * r_mid)
		mb.begin("castle_marble")
		mb.box(xf, Vector3(rad_w, 0.44, chord), 0.35)
		_add_col_box(_body_struct, xf, Vector3(rad_w, 0.44, chord))
		# 休息平台内圈护栏防跌入中央天井
		var in_xf := Transform3D(Basis(dir_r, Vector3.UP, -dir_t), Vector3(c.x, fy + 0.56, c.z) + dir_r * (STAIR_INNER_R - 0.04))
		mb.begin("glass_rail")
		mb.box(in_xf, Vector3(0.10, 1.04, chord), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(in_xf.basis, in_xf.origin + Vector3(0, 0.54, 0)), Vector3(0.18, 0.10, chord), 0.35)
		_add_col_box(_body_rail, in_xf, Vector3(0.24, 1.20, chord))


func _build_elevator() -> void:
	_cab = AnimatableBody3D.new()
	_cab.name = "HaienCastleElevatorCab"
	_cab.collision_layer = 1
	_cab.collision_mask = 0
	_cab.position = Vector3(base_pos.x, elevator_y, base_pos.z)
	add_child(_cab)

	var mb := MeshLib.new()
	mb.begin("sea_tile")
	mb.cylinder(Vector3(0, -0.25, 0), Vector3(0, 0.06, 0), 3.1, 18, true)
	mb.begin("gold_brass")
	mb.ring(Vector3(0, 0.08, 0), Vector3.UP, 3.0, 0.10, 24, 6)
	mb.ring(Vector3(0, 3.1, 0), Vector3.UP, 3.0, 0.10, 24, 6)
	mb.begin("glass_rail")
	for i in range(6):
		var a := TAU * float(i) / 6.0
		if cos(a) < -0.60:
			continue
		var p := Vector3(cos(a) * 2.9, 1.55, sin(a) * 2.9)
		mb.box(Transform3D(Basis(Vector3.UP, -a), p), Vector3(0.10, 2.8, 2.2), 0.4)
		var rail_sh := BoxShape3D.new()
		rail_sh.size = Vector3(0.18, 2.6, 2.25)
		var rcs := CollisionShape3D.new()
		rcs.shape = rail_sh
		rcs.transform = Transform3D(Basis(Vector3.UP, -a), p)
		_cab.add_child(rcs)
	mb.begin("glow_aqua")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0, 3.25, 0)), Vector3(1.8, 0.18, 1.8), 0.35)

	var cm := mb.build(mats)
	if cm != null:
		var cmi := MeshInstance3D.new()
		cmi.mesh = cm
		HaienMats.tag_mesh(cmi, 950.0, false)
		_cab.add_child(cmi)

	var floor_sh := CylinderShape3D.new()
	floor_sh.radius = 3.1
	floor_sh.height = 0.36
	var cs := CollisionShape3D.new()
	cs.shape = floor_sh
	cs.position = Vector3(0, -0.12, 0)
	_cab.add_child(cs)


func _build_modal_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "HaienCastleModalUI"
	_ui_layer.layer = 26
	add_child(_ui_layer)

	_modal_panel = PanelContainer.new()
	_modal_panel.visible = false
	_modal_panel.custom_minimum_size = Vector2(640, 260)
	_modal_panel.anchor_left = 0.5
	_modal_panel.anchor_right = 0.5
	_modal_panel.anchor_top = 0.5
	_modal_panel.anchor_bottom = 0.5
	_modal_panel.offset_left = -320
	_modal_panel.offset_right = 320
	_modal_panel.offset_top = -150
	_modal_panel.offset_bottom = 150
	UiTheme.style_panel(_modal_panel, "indigo")
	_ui_layer.add_child(_modal_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_modal_panel.add_child(vb)

	_modal_title = Label.new()
	_modal_title.add_theme_font_size_override("font_size", 21)
	_modal_title.add_theme_color_override("font_color", UiTheme.COL_GOLD)
	vb.add_child(_modal_title)

	_modal_body = Label.new()
	_modal_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_theme_font_size_override("font_size", 15)
	_modal_body.add_theme_color_override("font_color", UiTheme.COL_CREAM)
	vb.add_child(_modal_body)

	_modal_actions = HBoxContainer.new()
	_modal_actions.add_theme_constant_override("separation", 10)
	vb.add_child(_modal_actions)


func _open_modal(title: String, body_txt: String, buttons: Array[Dictionary]) -> void:
	if _modal_panel == null:
		return
	_modal_title.text = title
	_modal_body.text = body_txt
	for ch in _modal_actions.get_children():
		ch.queue_free()
	for bdef in buttons:
		var btn := Button.new()
		btn.text = str(bdef.get("label", "确定"))
		UiTheme.style_button(btn, "primary")
		var cb: Callable = bdef.get("cb", Callable())
		btn.pressed.connect(func() -> void:
			_close_modal()
			if cb.is_valid():
				cb.call()
		)
		_modal_actions.add_child(btn)
	var close_btn := Button.new()
	close_btn.text = "关闭 [Esc]"
	UiTheme.style_button(close_btn, "secondary")
	close_btn.pressed.connect(_close_modal)
	_modal_actions.add_child(close_btn)
	_modal_panel.visible = true
	_modal_open = true
	var us: Variant = layer.get("ui_state") if layer != null else null
	if us != null and us.has_method("acquire_cursor"):
		us.call("acquire_cursor", "haien_crystal_palace", Input.MOUSE_MODE_VISIBLE, 110, true)
	else:
		_saved_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_modal() -> void:
	if _modal_panel != null:
		_modal_panel.visible = false
	_modal_open = false
	var us: Variant = layer.get("ui_state") if layer != null else null
	if us != null and us.has_method("release_cursor"):
		us.call("release_cursor", "haien_crystal_palace")
	else:
		Input.mouse_mode = _saved_mouse_mode if _saved_mouse_mode != Input.MOUSE_MODE_VISIBLE else Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if _crown_pivot != null and is_instance_valid(_crown_pivot):
		_crown_pivot.rotate_y(delta * 0.28)
	if _orrery_5f != null and is_instance_valid(_orrery_5f):
		_orrery_5f.rotate_y(delta * 0.42)
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
	_update_prompts_and_input()


func _physics_process(delta: float) -> void:
	if elevator_state == "moving":
		_elev_elapsed += delta
		var t := clampf(_elev_elapsed / maxf(0.25, _elev_duration), 0.0, 1.0)
		var st := t * t * (3.0 - 2.0 * t)
		elevator_y = lerpf(_elev_from_y, _elev_to_y, st)
		if _cab != null:
			_cab.position = Vector3(base_pos.x, elevator_y, base_pos.z)
		var dy := elevator_y - _last_cab_y
		_last_cab_y = elevator_y
		var p := _player()
		if _elev_riding and p != null:
			p.global_position = Vector3(base_pos.x, elevator_y + 0.14, base_pos.z)
			p.velocity = Vector3.ZERO
			if absf(dy) > 0.0001:
				p.reset_physics_interpolation()
		if t >= 1.0:
			elevator_state = "idle"
			elevator_floor_idx = _elev_target_idx
			if _elev_riding and p != null:
				_finish_elevator_ride(p)
			_elev_riding = false


func _input(event: InputEvent) -> void:
	if _modal_open and event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			_close_modal()
			get_viewport().set_input_as_handled()


func _update_prompts_and_input() -> void:
	_prompt_text = ""
	var p := _player()
	if p == null:
		return
	var e_down := Input.is_key_pressed(KEY_E)
	var e_just := e_down and not _e_was_down
	_e_was_down = e_down

	# 4F 茶座落座态
	if _active_tea_idx >= 0 and ride_helper != null and ride_helper.active_ride_id == "castle_tea":
		var ts: Dictionary = _tea_seats[_active_tea_idx]
		ride_helper.update_pose(ts["pos"], ts["look_dir"], Vector3.UP, 6.5, 1.35, 0.35, 0.0)
		_prompt_text = "✦ 4F %s 品茶观瀑 · 鼠标/A·D 自由 360° 环视 · [E/F] 起身" % str(ts["name"])
		if e_just or Input.is_key_pressed(KEY_F):
			var ex: Vector3 = ts["exit"]
			_active_tea_idx = -1
			ride_helper.dismount(ex)
		return

	if _modal_open or (ride_helper != null and ride_helper.is_riding()):
		return

	if _elev_riding:
		_prompt_text = "海恩全景观光电梯运行中 · 前往 %s" % FLOOR_NAMES[_elev_target_idx]
		return

	var pp := p.global_position
	var d_center := Vector2(pp.x - base_pos.x, pp.z - base_pos.z).length()
	if d_center > 55.0:
		return

	# 1. 中央全景直达电梯检测（1F~6F 任意层）
	if d_center <= 5.4 and pp.y >= base_pos.y - 2.0 and pp.y <= base_pos.y + float(FLOOR_HEIGHTS[5]) + 6.0:
		var cur_f := _nearest_floor_idx(pp.y)
		var express_target := 5 if cur_f < 5 else 0
		_prompt_text = "海恩全景高速电梯 · 按 [E] 直达 %s（或按 [1~6] 精准选层）" % FLOOR_NAMES[express_target]
		if e_just:
			_start_elevator_ride(express_target, false)
			return
		var num_keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
		for ni in range(num_keys.size()):
			if Input.is_key_pressed(num_keys[ni]) and ni != cur_f:
				_start_elevator_ride(ni, false)
				return
		return

	# 2. 1F 皇家任务中转公告板
	if pp.distance_to(_notice_board_pos + Vector3(0, 1.2, 0)) <= 4.8:
		_prompt_text = "✦ 海恩皇家任务中转公告板 · 按 [E] 打开全园枢纽面板"
		if e_just:
			_open_notice_board_modal()
		return

	# 3. 1F NPC 中转大厅对话（若已接入 HaienNpcSystem 则由其统一处理林夕级人形与底部对话卡）
	if npc_system == null or not is_instance_valid(npc_system):
		for sid in _hub_npc_slots.keys():
			var slot: Dictionary = _hub_npc_slots[sid]
			if not bool(slot.get("occupied", false)):
				continue
			var sp: Vector3 = slot["pos"]
			if pp.distance_to(sp + Vector3(0, 1.0, 0)) <= 4.4:
				var npc: Dictionary = slot["npc"]
				_prompt_text = "✦ %s（%s）· 按 [E] 对话" % [str(npc.get("name", "")), str(npc.get("role", ""))]
				if e_just:
					_open_npc_modal(npc)
				return

	# 4. 2F 水晶镜光迷宫星月珍珠宝箱
	if pp.distance_to(_maze_chest_pos + Vector3(0, 1.0, 0)) <= 4.2:
		_prompt_text = "✦ 2F 星月珍珠宝箱 · 按 [E] 开启领取城堡迷宫印章" if not _maze_solved else "✦ 星月珍珠宝箱已点亮 · 祝您旅途愉快"
		if e_just and not _maze_solved:
			_claim_maze_chest()
		return

	# 5. 3F 潮汐音乐管风琴厅 12 组贝壳风铃
	var y3 := base_pos.y + float(FLOOR_HEIGHTS[2])
	if absf(pp.y - y3) < 4.0:
		for ci in range(_chimes.size()):
			if pp.distance_to(_chimes[ci]["pos"]) <= 3.6:
				_prompt_text = "✦ 3F 贝壳风铃 #%d · 按 [E] 拂动奏鸣（连奏 3 组解锁星光和弦）" % (ci + 1)
				if e_just:
					_trigger_chime(ci)
				return

	# 6. 4F 蔚蓝空中花庭茶座
	var y4 := base_pos.y + float(FLOOR_HEIGHTS[3])
	if absf(pp.y - y4) < 4.0:
		for ti in range(_tea_seats.size()):
			if pp.distance_to(_tea_seats[ti]["pos"]) <= 3.8:
				_prompt_text = "✦ 4F %s · 按 [E] 落座品茶赏瀑" % str(_tea_seats[ti]["name"])
				if e_just and ride_helper != null:
					var ts: Dictionary = _tea_seats[ti]
					if ride_helper.board("castle_tea", "4F " + str(ts["name"]), ts["pos"], ts["exit"], true):
						_active_tea_idx = ti
				return

	# 7. 5F 烟花总控台
	if pp.distance_to(_fireworks_console_pos + Vector3(0, 1.0, 0)) <= 4.6:
		var tnames := ["蔚蓝星海", "鎏金梦境", "珊瑚晚霞"]
		_prompt_text = "✦ 5F 烟花总控台（配色：%s）· [1/2/3] 切换配色 · [E] 立即点亮大秀" % tnames[_fireworks_theme_idx]
		if Input.is_key_pressed(KEY_1):
			_fireworks_theme_idx = 0
		elif Input.is_key_pressed(KEY_2):
			_fireworks_theme_idx = 1
		elif Input.is_key_pressed(KEY_3):
			_fireworks_theme_idx = 2
		if e_just and _fireworks_cb.is_valid():
			_fireworks_cb.call(_fireworks_theme_idx)
			_toast("✦ 已按「%s」主题点亮海月水舞星光烟花大秀！" % tnames[_fireworks_theme_idx], 4.2)


func _claim_maze_chest() -> void:
	_maze_solved = true
	if audio != null and audio.has_method("play_fanfare"):
		audio.call("play_fanfare")
	if _stamp_cb.is_valid():
		_stamp_cb.call("castle_maze")
	_toast("✦ 恭喜破解 2F 水晶镜光迷宫！已获得「镜光秘宝」游园印章", 4.5)


func _trigger_chime(idx: int) -> void:
	var note := int(_chimes[idx]["note"])
	if audio != null and audio.has_method("play_chime"):
		audio.call("play_chime", note)
	_chime_combo_count += 1
	if _chime_combo_count >= 3 and not _organ_solved:
		_organ_solved = true
		if audio != null and audio.has_method("play_fanfare"):
			audio.call("play_fanfare")
		if _stamp_cb.is_valid():
			_stamp_cb.call("castle_organ")
		_toast("✦ 海恩星光和弦共鸣！已获得「潮汐管风琴」游园印章", 4.5)


func _open_notice_board_modal() -> void:
	var stamp_str := "海恩院游园护照：点击下方按钮可一键快捷穿梭城堡楼层或开启 3D 步行导航。"
	var hp: Node = layer.get("haien_park") if layer != null else null
	if hp != null and hp.has_method("get_stamp_state"):
		var st: Dictionary = hp.call("get_stamp_state")
		var ks_cnt := 0
		if hp.get("relax") != null and hp.relax.has_method("get_keepsake_count"):
			ks_cnt = int(hp.relax.call("get_keepsake_count"))
		stamp_str = "《海恩院海风游园护照》已集印章：%d / %d 枚 · 扭蛋纪念物：%d / 8 件\n" % [int(st.get("count", 0)), int(st.get("total", 10)), ks_cnt]
	var quest_str := "全岛主线/委托状态：请按 [J] 查看完整手札，本大厅 4 位常驻使者（含总管陆川）已全部就位。"
	var ns: Node = layer.get("npc_story") if layer != null else null
	if ns != null and ns.has_method("get_tracker_text"):
		var qtitle := str(ns.call("get_tracker_text")).strip_edges()
		if not qtitle.is_empty():
			quest_str = "当前全岛追踪：《%s》（[J] 手札 / [N] 开关 3D 金色路网指引）" % qtitle
	var bazaar_line := ""
	var ab: Variant = layer.get("ancient_bazaar") if layer != null else null
	if ab != null and is_instance_valid(ab) and ab.has_method("get_progress_snapshot"):
		var bsnap: Dictionary = ab.call("get_progress_snapshot")
		bazaar_line = "\n《沧溟古坊市 · 市舶漕运联动》：百宝匣 %d/8 · 通商航线 %d/4（可乘南湾游船西行通商）" % [
			int(bsnap.get("keepsake_count", 0)), int(bsnap.get("cargo_done", 0))
		]
	var body := "%s%s%s\n\n快捷功能：可从此处直接乘梯前往城堡各层，或一键开启前往五大区任意游乐场馆的 3D 步行路线指引。" % [stamp_str, quest_str, bazaar_line]
	var cb_f5 := func() -> void: _start_elevator_ride(5, true)
	var cb_f1 := func() -> void: _start_elevator_ride(1, true)
	var cb_fw := func() -> void:
		if _fireworks_cb.is_valid():
			_fireworks_cb.call(_fireworks_theme_idx)
	var cb_nav_coaster := func() -> void:
		var rg: Node = layer.get("road_guidance") if layer != null else null
		if rg != null and rg.has_method("set_custom_destination"):
			rg.call("set_custom_destination", Vector3(648.0, 26.8, 212.0), "逐浪飞驰 · 跨海过山车", 10.0)
	var cb_nav_bay := func() -> void:
		var rg: Node = layer.get("road_guidance") if layer != null else null
		if rg != null and rg.has_method("set_custom_destination"):
			rg.call("set_custom_destination", Vector3(626.0, 4.4, 550.0), "海汐冰饮观海阁 (2F全海景)", 10.0)
	var btns: Array[Dictionary] = [
		{"label": "直达 6F 云台", "cb": cb_f5},
		{"label": "前往 2F 迷宫/单轨", "cb": cb_f1},
		{"label": "步行导航→过山车", "cb": cb_nav_coaster},
		{"label": "步行导航→观海阁", "cb": cb_nav_bay},
		{"label": "点亮烟花大秀", "cb": cb_fw},
	]
	_open_modal("✦ 海恩院 · 皇家任务中转公告板 ✦", body, btns)


func _open_npc_modal(npc: Dictionary) -> void:
	var lines: Array = npc.get("body_lines", [])
	var body := str(npc.get("greeting", "")) + "\n\n" + "\n".join(lines)
	var btns: Array[Dictionary] = []
	var ak := str(npc.get("action_kind", ""))
	var al := str(npc.get("action_label", ""))
	var acb: Variant = npc.get("action_cb", Callable())
	if not al.is_empty():
		var cb_npc := func() -> void:
			if acb is Callable and (acb as Callable).is_valid():
				(acb as Callable).call()
			elif ak == "fireworks" and _fireworks_cb.is_valid():
				_fireworks_cb.call(_fireworks_theme_idx)
			elif ak == "goto_floor_1":
				_start_elevator_ride(1, true)
			elif ak == "goto_floor_2":
				_start_elevator_ride(2, true)
			elif ak == "open_notice":
				_open_notice_board_modal()
		btns.append({"label": al, "cb": cb_npc})
	_open_modal("✦ %s · %s ✦" % [str(npc.get("name", "")), str(npc.get("role", ""))], body, btns)


func _nearest_floor_idx(y_val: float) -> int:
	var best := 0
	var best_d := 1e9
	for i in range(FLOOR_HEIGHTS.size()):
		var d := absf(y_val - (base_pos.y + float(FLOOR_HEIGHTS[i])))
		if d < best_d:
			best_d = d
			best = i
	return best


func _start_elevator_ride(target_idx: int, instant: bool) -> void:
	var p := _player()
	_elev_target_idx = clampi(target_idx, 0, FLOOR_HEIGHTS.size() - 1)
	var cur_f := _nearest_floor_idx(p.global_position.y) if p != null else elevator_floor_idx
	_elev_from_y = base_pos.y + float(FLOOR_HEIGHTS[cur_f])
	_elev_to_y = base_pos.y + float(FLOOR_HEIGHTS[_elev_target_idx])
	if instant or absf(_elev_to_y - _elev_from_y) < 0.5:
		elevator_y = _elev_to_y
		_last_cab_y = elevator_y
		elevator_floor_idx = _elev_target_idx
		elevator_state = "idle"
		_elev_riding = false
		if _cab != null:
			_cab.position = Vector3(base_pos.x, elevator_y, base_pos.z)
		if p != null:
			_finish_elevator_ride(p)
		return
	elevator_y = _elev_from_y
	_last_cab_y = _elev_from_y
	_elev_elapsed = 0.0
	_elev_duration = clampf(absf(_elev_to_y - _elev_from_y) / ELEV_SPEED, 1.2, 4.6)
	elevator_state = "moving"
	_elev_riding = true
	if p != null:
		p.set_meta("haien_elevator_active", true)
		p.set_physics_process(false)
		p.global_position = Vector3(base_pos.x, elevator_y + 0.14, base_pos.z)
		p.velocity = Vector3.ZERO
	if audio != null and audio.has_method("play_chime"):
		audio.call("play_chime", 9)


func _finish_elevator_ride(p: CharacterBody3D) -> void:
	var land_pos := Vector3(base_pos.x - 12.5, elevator_y + 0.28, base_pos.z)
	p.global_position = land_pos
	p.velocity = Vector3.ZERO
	p.set_physics_process(true)
	p.set_meta("haien_elevator_active", false)
	p.reset_physics_interpolation()
	if layer != null and layer.safety != null and layer.safety.has_method("on_post_travel"):
		layer.safety.on_post_travel(land_pos)
	if audio != null and audio.has_method("play_chime"):
		audio.call("play_chime", 12)


func _ring_disk(mb: MeshLib, center: Vector3, r_in: float, r_out: float, y0: float, y1: float, mat_key: String, segs: int, with_col: bool) -> void:
	var h := y1 - y0
	var ym := center.y + (y0 + y1) * 0.5
	mb.begin(mat_key)
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var am := (a0 + a1) * 0.5
		var r_mid := (r_in + r_out) * 0.5
		var rad_w := maxf(0.4, r_out - r_in)
		var chord := 2.0 * r_out * sin(PI / float(segs)) + 0.45
		var dir_r := Vector3(cos(am), 0.0, sin(am))
		var dir_t := Vector3(-sin(am), 0.0, cos(am))
		var xf := Transform3D(Basis(dir_r, Vector3.UP, -dir_t), Vector3(center.x, ym, center.z) + dir_r * r_mid)
		mb.box(xf, Vector3(rad_w, h, chord), 0.35)
		if with_col:
			_add_col_box(_body_struct, xf, Vector3(rad_w, h, chord))


func _ring_railing(mb: MeshLib, center: Vector3, rad: float, height: float, segs: int, skip_west: bool = false, skip_stair_entry: bool = false) -> void:
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var am := (a0 + a1) * 0.5
		if skip_west and cos(am) < -0.78:
			continue
		if skip_stair_entry and absf(cos(am) + 1.0) < 0.32:
			continue
		var chord := 2.0 * rad * sin(PI / float(segs)) + 0.14
		var dir_r := Vector3(cos(am), 0.0, sin(am))
		var dir_t := Vector3(-sin(am), 0.0, cos(am))
		var xf := Transform3D(Basis(dir_r, Vector3.UP, -dir_t), Vector3(center.x, center.y + height * 0.5, center.z) + dir_r * rad)
		mb.begin("glass_rail")
		mb.box(xf, Vector3(0.12, height, chord), 0.4)
		mb.begin("gold_brass")
		mb.box(Transform3D(xf.basis, xf.origin + Vector3(0, height * 0.52, 0)), Vector3(0.20, 0.10, chord + 0.06), 0.4)
		_add_col_box(_body_rail, xf, Vector3(0.28, height + 0.15, chord))


func _pillar(mb: MeshLib, base: Vector3, height: float, rad: float, mat_key: String) -> void:
	mb.begin(mat_key)
	mb.cylinder(base, base + Vector3(0, height, 0), rad, 10, true)
	_add_col_box(_body_struct, Transform3D(Basis.IDENTITY, base + Vector3(0, height * 0.5, 0)), Vector3(rad * 1.9, height, rad * 1.9))


func _add_label(pos: Vector3, txt: String, fsize: int = 26) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.font_size = mini(fsize, 28)
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color("#fff4cf")
	lbl.outline_modulate = Color("#162844")
	lbl.outline_size = 4
	lbl.visibility_range_end = 26.0
	lbl.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	lbl.position = pos
	add_child(lbl)


func _toast(msg: String, sec: float = 4.0) -> void:
	_toast_text = msg
	_toast_timer = sec


func _add_col_box(body: StaticBody3D, xf: Transform3D, size: Vector3) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	body.add_child(cs)


func _player() -> CharacterBody3D:
	if layer != null:
		return layer.player as CharacterBody3D
	return null
