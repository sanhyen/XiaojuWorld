extends Node3D
## 海恩院 v15 3.1× 东南填海大半岛、阶梯地形台地、全周物理围墙、双自动感应检票大厅、
## 星汐护城河与四向石拱吊桥、全园五区放射路网及海风棕榈花坛景观。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const HaienMats = preload("res://scripts/renewal/haien_park/haien_materials.gd")
const YuushyaKit = preload("res://scripts/renewal/yuushya_prop_kit.gd")
const HaienHero = preload("res://scripts/renewal/haien_park/haien_hero_kit.gd")

const SEA_Y := -2.4
const SEABED_Y := -15.5

# 核心坐标常量（供全部海恩院子模块共享，毫米级对齐）
const WEST_LINK_XZ := Vector2(392.0, 256.0)
const WEST_GATE_XZ := Vector2(416.0, 260.0)
const MAIN_STREET_MID_XZ := Vector2(464.0, 260.0)
const CASTLE_WEST_COURT_XZ := Vector2(502.0, 260.0)
const PALACE_XZ := Vector2(568.0, 260.0)
const CAROUSEL_XZ := Vector2(476.0, 166.0)
const COASTER_STATION_XZ := Vector2(662.0, 212.0)
const PIRATE_XZ := Vector2(668.0, 128.0)
const FLUME_STATION_XZ := Vector2(608.0, 376.0)
const AQUARIUM_XZ := Vector2(494.0, 396.0)
const SWING_XZ := Vector2(594.0, 46.0)
const DROP_TOWER_XZ := Vector2(476.0, 42.0)
const PLANETARIUM_XZ := Vector2(536.0, 38.0)
const SOUTH_GATE_XZ := Vector2(525.0, 624.0)
const SOUTH_DOCK_LAND_XZ := Vector2(525.0, 636.0)
const SOUTH_DOCK_BOT_XZ := Vector2(525.0, 656.0)
const NW_GATE_XZ := Vector2(416.0, 152.0)
const NORTH_GATE_XZ := Vector2(508.0, -12.0)
const SW_CORAL_GATE_XZ := Vector2(436.0, 396.0)
const LOUNGE_XZ := Vector2(626.0, 550.0)
const EAST_PIER_START := Vector3(672.0, 4.2, 588.0)
const EAST_PIER_END := Vector3(724.0, 4.2, 594.0)
const NORTH_CLIFF_LINK_XZ := Vector2(396.0, 120.0)
const SHORE_WALK_LINK_XZ := Vector2(408.0, 332.0)

const PALACE_Y := 27.5
const MOAT_WATER_Y := 24.8
const WEST_GATE_Y := 8.6
const MAIN_MID_Y := 17.8
const FANTASY_Y := 23.0
const HARBOR_Y := 26.5
const CANYON_UP_Y := 24.5
const CANYON_LOW_Y := 12.5
const AQUARIUM_Y := 20.0
const HIGHLAND_Y := 32.0
const BAY_Y := 4.2
const SOUTH_GATE_Y := 3.8

# 野生植被精准清理区（涵盖主岛直通大道走廊 + 海恩院核心区，绝不触及原版西侧保留建筑）
const PARK_CLEAR_MIN := Vector2(412.0, -18.0)
const PARK_CLEAR_MAX := Vector2(635.0, 345.0)
const AVENUE_CLEAR_CORRIDOR := [
	Vector2(296.0, 252.0),
	Vector2(356.0, 258.5),
	Vector2(416.0, 260.0),
]

var layer: Node
var mats_helper: RefCounted
var audio: Node
var mats: Dictionary = {}

var _body_struct: StaticBody3D
var _body_wall: StaticBody3D
var _body_rail: StaticBody3D
var _route_segments: Array[Dictionary] = []
var _walkway_rects: Array[Rect2] = []
var _pending_foliage: Array[WeakRef] = []
var _unready_foliage: Array[WeakRef] = []
var _foliage_retry_time := 0.0
var _ramp_lamp_posts: Array[Transform3D] = []
var _ramp_lamp_heads: Array[Transform3D] = []

# 双检票口自动感应闸机状态
var _turnstiles: Array[Dictionary] = [] # {"id", "name", "center", "arms", "open_t", "opened_once"}
var _passport_issued := false
var _gate_notice_text := ""
var _gate_notice_timer := 0.0
var _on_enter_cb: Callable = Callable()


var _haien_terrain_stage: int = 0
var _terrain_mount_step: int = 0


func _init_terrain_nodes(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, on_enter_cb: Callable) -> void:
	layer = owner_layer
	mats_helper = p_mats_helper
	audio = p_audio
	_on_enter_cb = on_enter_cb
	if mats.is_empty():
		mats = mats_helper.build_all()
	if _body_struct == null:
		_body_struct = StaticBody3D.new()
		_body_struct.name = "HaienTerrainStruct"
		_body_struct.collision_layer = 1
		_body_struct.collision_mask = 0
		add_child(_body_struct)
	if _body_wall == null:
		_body_wall = StaticBody3D.new()
		_body_wall.name = "HaienPerimeterWalls"
		_body_wall.collision_layer = 1
		_body_wall.collision_mask = 0
		add_child(_body_wall)
	if _body_rail == null:
		_body_rail = StaticBody3D.new()
		_body_rail.name = "HaienBridgeRails"
		_body_rail.collision_layer = 2
		_body_rail.collision_mask = 0
		add_child(_body_rail)


func step_build(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, on_enter_cb: Callable) -> bool:
	if _haien_terrain_stage >= 3:
		return true
	if _terrain_mount_step == 0:
		_init_terrain_nodes(owner_layer, p_mats_helper, p_audio, on_enter_cb)
		_build_peninsula_and_roads()
		_haien_terrain_stage = maxi(_haien_terrain_stage, 1)
		_terrain_mount_step = 1
		return false
	if _terrain_mount_step == 1:
		_build_perimeter_walls_part1()
		_terrain_mount_step = 2
		return false
	if _terrain_mount_step == 2:
		_build_perimeter_walls_part2()
		_haien_terrain_stage = maxi(_haien_terrain_stage, 2)
		_terrain_mount_step = 3
		return false
	if _terrain_mount_step == 3:
		_build_scenic_foliage()
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("register_handler"):
			disp.call("register_handler", 0, "haien_terrain", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(2, -1, 7, 9), true, false, true)
		_terrain_mount_step = 4
		return false
	if _terrain_mount_step == 4:
		if not _pending_foliage.is_empty():
			_drain_cell_foliage(Time.get_ticks_usec() + 6000)
			if not _pending_foliage.is_empty():
				return false
		_haien_terrain_stage = 3
		set_process(true)
		_terrain_mount_step = 5
		return true
	return true


func setup(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node = null, on_enter_cb: Callable = Callable()) -> void:
	setup_stage(owner_layer, p_mats_helper, p_audio, on_enter_cb, 0)
	setup_stage(owner_layer, p_mats_helper, p_audio, on_enter_cb, 1)
	setup_stage(owner_layer, p_mats_helper, p_audio, on_enter_cb, 2)


func setup_stage(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, on_enter_cb: Callable, st_idx: int) -> void:
	layer = owner_layer
	mats_helper = p_mats_helper
	audio = p_audio
	_on_enter_cb = on_enter_cb
	if st_idx == 0 and _haien_terrain_stage < 1:
		_haien_terrain_stage = 1
		mats = mats_helper.build_all()

		_body_struct = StaticBody3D.new()
		_body_struct.name = "HaienTerrainStruct"
		_body_struct.collision_layer = 1
		_body_struct.collision_mask = 0
		add_child(_body_struct)

		_body_wall = StaticBody3D.new()
		_body_wall.name = "HaienPerimeterWalls"
		_body_wall.collision_layer = 1
		_body_wall.collision_mask = 0
		add_child(_body_wall)

		_body_rail = StaticBody3D.new()
		_body_rail.name = "HaienBridgeRails"
		_body_rail.collision_layer = 2
		_body_rail.collision_mask = 0
		add_child(_body_rail)

		_build_peninsula_and_roads()
	elif st_idx == 1 and _haien_terrain_stage < 2:
		if _haien_terrain_stage < 1:
			setup_stage(owner_layer, p_mats_helper, p_audio, on_enter_cb, 0)
		_haien_terrain_stage = 2
		_build_perimeter_walls_and_gates()
	elif st_idx == 2 and _haien_terrain_stage < 3:
		if _haien_terrain_stage < 2:
			setup_stage(owner_layer, p_mats_helper, p_audio, on_enter_cb, 1)
		_haien_terrain_stage = 3
		_build_scenic_foliage()
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("register_handler"):
			# Haien Park + avenue corridor X[292..730], Z[-20..650] -> Cell coords cx[2..8], cz[-1..7]
			disp.call("register_handler", 0, "haien_terrain", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(2, -1, 7, 9), true, false, true)
			_drain_cell_foliage(0)
		else:
			for node in layer.world.find_children("*", "MultiMeshInstance3D", true, false):
				_queue_cell_foliage(node)
			_drain_cell_foliage(0)
			get_tree().node_added.connect(_queue_cell_foliage)
		set_process(true)


func _on_dispatch_cell(cell: Node, _info: Dictionary) -> void:
	if not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	for node in cell.find_children("*", "MultiMeshInstance3D", true, false):
		if not String(node.name).begins_with("Haien"):
			_pending_foliage.append(weakref(node))


func _process(delta: float) -> void:
	if not _unready_foliage.is_empty():
		_foliage_retry_time += delta
		if _foliage_retry_time >= 2.5:
			_foliage_retry_time = 0.0
			_pending_foliage.append_array(_unready_foliage)
			_unready_foliage.clear()
	if not _pending_foliage.is_empty():
		_drain_cell_foliage(Time.get_ticks_usec() + 1000)
	if _gate_notice_timer > 0.0:
		_gate_notice_timer = maxf(0.0, _gate_notice_timer - delta)
		if _gate_notice_timer <= 0.0:
			_gate_notice_text = ""
	_update_turnstiles(delta)


func height_at(x: float, z: float) -> float:
	if layer != null and layer.world != null and layer.world.has_method("height_at"):
		return float(layer.world.call("height_at", x, z))
	return 10.0


func get_pad_heights() -> Dictionary:
	return {
		"west_gate": WEST_GATE_Y,
		"main_mid": MAIN_MID_Y,
		"palace": PALACE_Y,
		"moat_water": MOAT_WATER_Y,
		"fantasy": FANTASY_Y,
		"carousel": FANTASY_Y,
		"harbor": HARBOR_Y,
		"coaster": HARBOR_Y,
		"pirate": HARBOR_Y,
		"canyon_up": CANYON_UP_Y,
		"flume": CANYON_UP_Y,
		"canyon_low": CANYON_LOW_Y,
		"aquarium": AQUARIUM_Y,
		"highland": HIGHLAND_Y,
		"swing": HIGHLAND_Y,
		"drop": HIGHLAND_Y,
		"planetarium": HIGHLAND_Y,
		"bay": BAY_Y,
		"south_gate": SOUTH_GATE_Y,
	}


func get_route_segments() -> Array[Dictionary]:
	return _route_segments


func contains_walkway(pos: Vector3) -> bool:
	var p2 := Vector2(pos.x, pos.z)
	for r in _walkway_rects:
		if r.has_point(p2):
			return true
	return false


func contains_reclaimed_land(xz: Vector2) -> bool:
	# 供游船碰撞防穿岛使用：覆盖填海扩建的大半岛主体（不含最南端 646+ 开放码头水域）
	if xz.x >= 426.0 and xz.x <= 724.0 and xz.y >= -20.0 and xz.y <= 630.0:
		return true
	if xz.x >= 406.0 and xz.x <= 430.0 and xz.y >= -10.0 and xz.y <= 335.0:
		return true
	return false


func get_gate_notice() -> String:
	return _gate_notice_text


func clear_gate_notice() -> void:
	_gate_notice_text = ""
	_gate_notice_timer = 0.0


func get_turnstile_states() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ts in _turnstiles:
		out.append({
			"id": str(ts["id"]),
			"name": str(ts["name"]),
			"center": ts["center"],
			"open_t": float(ts["open_t"]),
			"opened_once": bool(ts["opened_once"]),
		})
	return out


func qa_trigger_turnstile(gate_id: String) -> bool:
	for ts in _turnstiles:
		if str(ts["id"]) == gate_id:
			ts["open_t"] = 1.0
			ts["opened_once"] = true
			_apply_turnstile_angles(ts)
			_on_gate_passed(ts)
			return true
	return false


func _build_peninsula_and_roads() -> void:
	var mb := MeshLib.new()

	# 1. 全域阶梯式填海大半岛实体台地（严格区分顶面、砌石挡墙与水下湿石勒脚，打破整块 AstroTurf/航母绿崖）
	# 1a. 西正门大广场检票区（x∈[412, 434], z∈[224, 296]，x<412 完全让给 B01 平顺仪仗大坡）
	_emit_terrace_pad(mb, Vector3(423.0, WEST_GATE_Y, 260.0), Vector2(22.0, 72.0), "plaza_warm_brick", "quartz_trim", SEABED_Y, "white_stone")
	# 1b. 中心巨城台地 + 星汐护城河底池（27.5m / 护城河面 24.8m）
	_emit_terrace_pad(mb, Vector3(PALACE_XZ.x, PALACE_Y, PALACE_XZ.y), Vector2(118.0, 108.0), "castle_marble", "quartz_trim", SEABED_Y, "fortress_stone")
	_emit_moat_ring(mb, PALACE_XZ, 118.0, 108.0, 148.0, 138.0, MOAT_WATER_Y, PALACE_Y)

	# 1c. Zone 1：潮汐奇幻庭院台地（顶部草坪 + 外周石灰岩挡墙勒脚 + 砖石木马广场）
	_emit_terrace_pad(mb, Vector3(476.0, FANTASY_Y, 166.0), Vector2(122.0, 122.0), "grass_garden", "white_stone", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(580.0, 25.8, 146.0), Vector2(106.0, 96.0), "grass_garden", "white_stone", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(CAROUSEL_XZ.x, FANTASY_Y + 0.16, CAROUSEL_XZ.y), Vector2(46.0, 46.0), "plaza_warm_brick", "gold_brass", FANTASY_Y - 2.0, "white_stone")

	# 1d. Zone 2：逐浪探险港湾台地（青板石地面 + 港湾块石挡墙 + 湿石海崖底脚）
	_emit_terrace_pad(mb, Vector3(674.0, HARBOR_Y, 200.0), Vector2(98.0, 242.0), "plaza_slate", "white_stone", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(668.0, HARBOR_Y, 58.0), Vector2(74.0, 62.0), "plaza_slate", "white_stone", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(648.0, 29.0, 24.0), Vector2(46.0, 56.0), "grass_garden", "white_stone", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(COASTER_STATION_XZ.x, HARBOR_Y + 0.18, COASTER_STATION_XZ.y), Vector2(44.0, 44.0), "plaza_slate", "terracotta_roof", HARBOR_Y - 2.0, "harbor_brick")
	_emit_terrace_pad(mb, Vector3(PIRATE_XZ.x, HARBOR_Y + 0.18, PIRATE_XZ.y), Vector2(42.0, 36.0), "plaza_timber_walk", "fortress_stone", HARBOR_Y - 2.0, "dark_timber")

	# 1e. Zone 3：碧波水晶峡谷双阶台地（严格退让南向与西向斜坡口 + 石砌护墙 + 水族亲水青板石台）
	_emit_terrace_pad(mb, Vector3(630.0, CANYON_UP_Y, 376.0), Vector2(172.0, 112.0), "grass_garden", "sea_tile", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(FLUME_STATION_XZ.x, CANYON_UP_Y + 0.18, FLUME_STATION_XZ.y), Vector2(36.0, 32.0), "plaza_timber_walk", "sea_tile", CANYON_UP_Y - 2.0, "dark_timber")
	_emit_terrace_pad(mb, Vector3(493.0, AQUARIUM_Y, 377.0), Vector2(114.0, 94.0), "plaza_slate", "sea_tile", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(466.0, 19.2, 310.0), Vector2(84.0, 56.0), "grass_garden", "white_stone", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(575.0, CANYON_LOW_Y, 460.0), Vector2(278.0, 84.0), "grass_garden", "white_stone", SEABED_Y, "fortress_stone")
	# 峡谷中央碧蓝溅浪湖面 & 贯穿南北的亲水水晶运河叠水池（湿石池沿 + 三拱石桥）
	mb.begin("lagoon_water")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(586.0, CANYON_LOW_Y + 0.14, 474.0)), Vector3(42.0, 0.22, 34.0), 0.25)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(576.0, AQUARIUM_Y + 0.14, 396.0)), Vector3(14.0, 0.22, 54.0), 0.25)
	mb.begin("wet_stone")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(586.0, CANYON_LOW_Y + 0.04, 474.0)), Vector3(44.2, 0.18, 36.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(576.0, AQUARIUM_Y + 0.05, 396.0)), Vector3(16.0, 0.18, 56.0), 0.35)
	_emit_moat_bridge(mb, Vector3(566.0, AQUARIUM_Y + 0.45, 382.0), Vector3(586.0, AQUARIUM_Y + 0.45, 382.0), 5.2)
	_emit_moat_bridge(mb, Vector3(566.0, AQUARIUM_Y + 0.45, 412.0), Vector3(586.0, AQUARIUM_Y + 0.45, 412.0), 5.2)
	_emit_moat_bridge(mb, Vector3(562.0, CANYON_LOW_Y + 0.55, 474.0), Vector3(610.0, CANYON_LOW_Y + 0.55, 474.0), 5.4)

	# 1f. Zone 4：云境星辰高地台地（青板石 + 暖石灰岩星环拼地，打破整片死灰石板）
	_emit_terrace_pad(mb, Vector3(536.0, HIGHLAND_Y, 43.0), Vector2(204.0, 106.0), "plaza_slate", "quartz_trim", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(SWING_XZ.x, HIGHLAND_Y + 0.18, SWING_XZ.y), Vector2(36.0, 36.0), "white_stone", "gold_brass", HIGHLAND_Y - 2.0, "white_stone")
	_emit_terrace_pad(mb, Vector3(DROP_TOWER_XZ.x, HIGHLAND_Y + 0.18, DROP_TOWER_XZ.y), Vector2(34.0, 34.0), "white_stone", "copper_verdigris", HIGHLAND_Y - 2.0, "white_stone")

	# 1g. Zone 5：蔚蓝月牙度假湾（明快暖石滨海步廊 + 暖沙月牙滩 + 阶梯护岸石裙替代水下大白石盒）
	_emit_terrace_pad(mb, Vector3(576.0, BAY_Y, 555.0), Vector2(276.0, 82.0), "plaza_warm_brick", "white_stone", SEABED_Y, "fortress_stone")
	_emit_terrace_pad(mb, Vector3(568.0, SOUTH_GATE_Y, 615.0), Vector2(262.0, 38.0), "sand_clean", "sand_timber", SEABED_Y, "wet_stone")
	_emit_terrace_pad(mb, Vector3(SOUTH_GATE_XZ.x, SOUTH_GATE_Y + 0.08, 625.0), Vector2(44.0, 22.0), "plaza_warm_brick", "sand_timber", SEABED_Y, "wet_stone")
	_emit_south_shore_rock_revetment(mb)
	_emit_road_ramp(mb, Vector3(525.0, BAY_Y, 594.0), Vector3(525.0, SOUTH_GATE_Y, 602.0), 18.0, "plaza_timber_walk", false, false, true)
	_emit_road_ramp(mb, Vector3(626.0, BAY_Y, 594.0), Vector3(626.0, SOUTH_GATE_Y, 602.0), 18.0, "plaza_timber_walk", false, false, true)

	# 1h. 城堡西侧迎宾主街：暖陶石砖 + 连贯斜坡铺装裙带，彻底消除商铺台地与坡道间的竖直坑崖
	for i in range(5):
		var t := (float(i) + 0.5) / 5.0
		var bx := lerpf(426.0, 498.0, t)
		var by := _main_street_y_at(bx)
		_emit_terrace_pad(mb, Vector3(bx, by, 237.0), Vector2(15.2, 18.0), "plaza_warm_brick", "white_stone", SEABED_Y, "white_stone")
		_emit_terrace_pad(mb, Vector3(bx, by, 283.0), Vector2(15.2, 18.0), "plaza_warm_brick", "white_stone", SEABED_Y, "white_stone")
		_emit_road_ramp(mb, Vector3(bx, by, 246.0), Vector3(bx, by, 255.0), 14.4, "plaza_warm_brick", false)
		_emit_road_ramp(mb, Vector3(bx, by, 274.0), Vector3(bx, by, 265.0), 14.4, "plaza_warm_brick", false)

	# 西门两侧阶梯式石灰岩护坡挡墙与扶壁，彻底打破光秃绿色斜坡与航母立壁
	_emit_west_welcome_terracing(mb)

	# 2. 出生点直达迎宾主大道
	var p_west_apron := Vector3(412.5, WEST_GATE_Y, 260.0)
	var b01_avenue_pts := [
		Vector3(294.0, height_at(294.0, 252.0) + 0.16, 252.0),
		Vector3(316.0, height_at(316.0, 257.0) + 0.16, 257.0),
		Vector3(356.0, height_at(356.0, 258.5) + 0.16, 258.5),
		Vector3(WEST_LINK_XZ.x, height_at(WEST_LINK_XZ.x, WEST_LINK_XZ.y) + 0.25, WEST_LINK_XZ.y),
		p_west_apron,
		Vector3(WEST_GATE_XZ.x, WEST_GATE_Y, WEST_GATE_XZ.y),
	]
	for ai in range(b01_avenue_pts.size() - 1):
		var pa: Vector3 = b01_avenue_pts[ai]
		var pb: Vector3 = b01_avenue_pts[ai + 1]
		var wid := 9.2 if ai < b01_avenue_pts.size() - 3 else 14.0
		if ai < b01_avenue_pts.size() - 3:
			_emit_ground_hugging_avenue(mb, pa, pb, wid, "plaza_warm_brick")
		else:
			_emit_road_ramp(mb, pa, pb, wid, "plaza_warm_brick", true, true)
		_add_route_seg(pa, pb)
	_emit_mainland_welcome_arch(mb, Vector3(306.0, height_at(306.0, 255.0) + 0.16, 255.0), Vector3(1.0, 0.0, 0.16).normalized())

	var p_w_link: Vector3 = b01_avenue_pts[3]
	# 园外西侧滨海步行外廊：联通南侧 shore_walk_east (408, 332) & 珊瑚岛跨海桥上岸点 -> 西正门 & 西南珊瑚门
	var p_shore_s := Vector3(SHORE_WALK_LINK_XZ.x, height_at(SHORE_WALK_LINK_XZ.x, SHORE_WALK_LINK_XZ.y) + 0.25, SHORE_WALK_LINK_XZ.y)
	var p_coral_land := Vector3(390.0, height_at(390.0, 357.4) + 0.22, 357.4)
	var p_shore_mid := Vector3(400.0, (p_shore_s.y + WEST_GATE_Y) * 0.5 + 0.3, 296.0)
	_emit_road_ramp(mb, p_shore_s, p_shore_mid, 5.6, "wood_deck", true)
	_emit_road_ramp(mb, p_shore_mid, p_w_link, 5.6, "wood_deck", true)
	_emit_road_ramp(mb, p_coral_land, p_shore_s, 5.2, "wood_deck", true)
	_add_route_seg(p_coral_land, p_shore_s)
	_add_route_seg(p_shore_s, p_shore_mid)
	_add_route_seg(p_shore_mid, p_w_link)
	# 珊瑚岛来向西南门外之字观海石坡：shore_walk (408,332) -> (412,372) -> (418,412) -> 西南珊瑚门 (436, 20.0, 396)
	var p_sw_1 := Vector3(412.0, 9.2, 372.0)
	var p_sw_2 := Vector3(418.0, 15.0, 412.0)
	var p_sw_gate := Vector3(SW_CORAL_GATE_XZ.x, AQUARIUM_Y, SW_CORAL_GATE_XZ.y)
	for seg_sw in [[p_shore_s, p_sw_1, 5.4], [p_coral_land, p_sw_1, 5.2], [p_sw_1, p_sw_2, 5.4], [p_sw_2, p_sw_gate, 6.2]]:
		_emit_road_ramp(mb, seg_sw[0], seg_sw[1], float(seg_sw[2]), "plaza_stone", true)
		_add_route_seg(seg_sw[0], seg_sw[1])

	# 园外北侧观景路：联通北崖 azure_cliff (396, 120) -> 西正门、西北奇幻门 (416,152) 与北翼星辰高地门 (508,-12)
	var p_n_ext := Vector3(NORTH_CLIFF_LINK_XZ.x, height_at(NORTH_CLIFF_LINK_XZ.x, NORTH_CLIFF_LINK_XZ.y) + 0.25, NORTH_CLIFF_LINK_XZ.y)
	var p_n_mid := Vector3(394.0, (p_n_ext.y + p_w_link.y) * 0.5 + 0.4, 188.0)
	var p_nw_gate := Vector3(NW_GATE_XZ.x, FANTASY_Y, NW_GATE_XZ.y)
	var p_nw_landing := Vector3(407.0, FANTASY_Y, NW_GATE_XZ.y)
	var p_nw_step1 := Vector3(384.0, lerpf(p_n_ext.y, FANTASY_Y, 0.36), 132.0)
	var p_nw_step2 := Vector3(388.0, lerpf(p_n_ext.y, FANTASY_Y, 0.72), 160.0)
	_emit_road_ramp(mb, p_n_ext, p_n_mid, 5.4, "plaza_stone", true)
	_emit_road_ramp(mb, p_n_mid, p_w_link, 5.4, "plaza_stone", true)
	_emit_road_ramp(mb, p_n_ext, p_nw_step1, 5.4, "plaza_stone", true)
	_emit_road_ramp(mb, p_nw_step1, p_nw_step2, 5.6, "plaza_stone", true)
	_emit_road_ramp(mb, p_nw_step2, p_nw_landing, 6.0, "plaza_stone", true)
	_emit_road_ramp(mb, p_nw_landing, p_nw_gate, 6.4, "plaza_stone", false)
	_add_route_seg(p_n_ext, p_n_mid)
	_add_route_seg(p_n_ext, p_nw_step1)
	_add_route_seg(p_nw_step1, p_nw_step2)
	_add_route_seg(p_nw_step2, p_nw_landing)
	_add_route_seg(p_nw_landing, p_nw_gate)
	# 北翼星辰高地门外接海岸坡道：(396, 120) -> (396, 24) -> (424, 19.5, -20) -> (468, 26.0, -26) -> (508, 32.0, -12)
	var p_ne_1 := Vector3(396.0, height_at(396.0, 24.0) + 0.25, 24.0)
	var p_ne_2 := Vector3(424.0, 19.5, -20.0)
	var p_ne_3 := Vector3(468.0, 26.0, -26.0)
	var p_north_gate := Vector3(NORTH_GATE_XZ.x, HIGHLAND_Y, NORTH_GATE_XZ.y)
	for seg_n in [[p_n_ext, p_ne_1, 5.2], [p_ne_1, p_ne_2, 5.2], [p_ne_2, p_ne_3, 5.6], [p_ne_3, p_north_gate, 6.6]]:
		_emit_road_ramp(mb, seg_n[0], seg_n[1], float(seg_n[2]), "plaza_stone", true)
		_add_route_seg(seg_n[0], seg_n[1])
	_add_route_seg(p_n_mid, p_w_link)

	# 3. 园内仪式中轴「海韵钟楼迎宾主街」（西正门 -> 主街钟楼 -> 城堡西桥头，主干道镶鎏金海砖）
	var p_w_gate := Vector3(WEST_GATE_XZ.x, WEST_GATE_Y, WEST_GATE_XZ.y)
	var p_main_mid := Vector3(MAIN_STREET_MID_XZ.x, MAIN_MID_Y, MAIN_STREET_MID_XZ.y)
	var p_castle_w := Vector3(CASTLE_WEST_COURT_XZ.x, PALACE_Y, CASTLE_WEST_COURT_XZ.y)
	var p_castle_w_in := Vector3(516.0, PALACE_Y, 260.0)
	_emit_road_ramp(mb, p_w_gate, p_main_mid, 12.6, "plaza_stone", true, true)
	_emit_road_ramp(mb, p_main_mid, p_castle_w, 12.6, "plaza_stone", true, true)
	_add_route_seg(p_w_gate, p_main_mid)
	_add_route_seg(p_main_mid, p_castle_w)

	# 4. 环绕巨城四向星汐护城河石拱吊桥
	var p_castle_n_in := Vector3(568.0, PALACE_Y, 210.0)
	var p_castle_n_out := Vector3(568.0, PALACE_Y, 188.0)
	var p_castle_e_in := Vector3(622.0, PALACE_Y, 260.0)
	var p_castle_e_out := Vector3(644.0, HARBOR_Y, 260.0)
	var p_castle_s_in := Vector3(568.0, PALACE_Y, 310.0)
	var p_castle_s_out := Vector3(568.0, CANYON_UP_Y, 334.0)

	_emit_moat_bridge(mb, p_castle_w, p_castle_w_in, 10.0)
	_emit_moat_bridge(mb, p_castle_n_in, p_castle_n_out, 9.0)
	_emit_moat_bridge(mb, p_castle_e_in, p_castle_e_out, 9.0)
	_emit_moat_bridge(mb, p_castle_s_in, p_castle_s_out, 9.5)
	var p_castle_center := Vector3(PALACE_XZ.x, PALACE_Y, PALACE_XZ.y)
	for br in [
		[p_castle_w, p_castle_w_in],
		[p_castle_n_in, p_castle_n_out],
		[p_castle_e_in, p_castle_e_out],
		[p_castle_s_in, p_castle_s_out],
		[p_castle_w_in, p_castle_center],
		[p_castle_n_in, p_castle_center],
		[p_castle_e_in, p_castle_center],
		[p_castle_s_in, p_castle_center],
	]:
		_add_route_seg(br[0], br[1])

	# 5. 五大主题园区内部及区间缓坡环路（全部坡度 <= 16°）
	var p_fantasy := Vector3(CAROUSEL_XZ.x, FANTASY_Y, CAROUSEL_XZ.y)
	var p_fantasy_s := Vector3(498.0, FANTASY_Y + 2.0, 218.0)
	var p_castle_w_bridge_n := Vector3(508.0, PALACE_Y, 256.0)
	var p_castle_w_nfork := Vector3(506.0, PALACE_Y, 246.0)
	var p_fantasy_n := Vector3(522.0, 26.5, 118.0)
	var p_highland_gate := Vector3(568.0, 30.0, 106.0)
	var p_planetarium := Vector3(PLANETARIUM_XZ.x, HIGHLAND_Y, 64.0)
	var p_swing := Vector3(SWING_XZ.x, HIGHLAND_Y, SWING_XZ.y + 18.0)
	var p_drop := Vector3(DROP_TOWER_XZ.x, HIGHLAND_Y, DROP_TOWER_XZ.y + 18.0)
	var p_coaster := Vector3(COASTER_STATION_XZ.x - 16.0, HARBOR_Y, COASTER_STATION_XZ.y)
	var p_pirate := Vector3(PIRATE_XZ.x - 16.0, HARBOR_Y, PIRATE_XZ.y)
	var p_flume := Vector3(FLUME_STATION_XZ.x, CANYON_UP_Y, FLUME_STATION_XZ.y)
	var p_aquarium_n := Vector3(AQUARIUM_XZ.x, AQUARIUM_Y, AQUARIUM_XZ.y - 22.0)
	var p_aquarium_s := Vector3(AQUARIUM_XZ.x, AQUARIUM_Y, AQUARIUM_XZ.y + 22.0)
	var p_canyon_mid := Vector3(556.0, CANYON_LOW_Y, 456.0)
	var p_canyon_e := Vector3(648.0, CANYON_LOW_Y, 452.0)
	var p_bay_w := Vector3(492.0, BAY_Y, 558.0)
	var p_bay_c := Vector3(568.0, BAY_Y, 558.0)
	var p_bay_e := Vector3(654.0, BAY_Y, 566.0)
	var p_south_gate := Vector3(SOUTH_GATE_XZ.x, SOUTH_GATE_Y, SOUTH_GATE_XZ.y)

	var park_links := [
		# 城堡西桥北侧 (x=508) -> 奇幻庭院 -> 云境高地（绝不压盖 x=498..502 主街坡顶）
		[p_castle_w_bridge_n, p_castle_w_nfork, 6.2],
		[p_castle_w_nfork, p_fantasy_s, 6.6],
		[p_fantasy_s, p_fantasy, 7.0],
		[p_fantasy, p_fantasy_n, 6.2],
		[p_fantasy_n, p_castle_n_out, 6.4],
		# 城堡北 -> 云境星辰高地（96m 外完坡登顶 32m 台地，绝不撞台地边壁！）
		[p_castle_n_out, p_highland_gate, 8.2],
		[p_highland_gate, Vector3(568.0, HIGHLAND_Y, 95.0), 8.2],
		[Vector3(568.0, HIGHLAND_Y, 95.0), p_planetarium, 7.6],
		[p_planetarium, p_swing, 6.6],
		[p_planetarium, p_drop, 6.6],
		[Vector3(568.0, HIGHLAND_Y, 95.0), p_swing, 6.2],
		# 城堡东 -> 逐浪探险港湾（过山车 / 海盗船）& 北连飞椅（在东缘 x=640 外完坡后再平上高台）、南连激流峡谷
		[p_castle_e_out, p_coaster, 7.4],
		[p_coaster, p_pirate, 6.6],
		[p_pirate, Vector3(642.0, 29.0, 88.0), 5.8],
		[Vector3(642.0, 29.0, 88.0), Vector3(640.0, HIGHLAND_Y, 74.0), 5.8],
		[Vector3(640.0, HIGHLAND_Y, 74.0), p_swing, 5.8],
		[p_castle_e_out, Vector3(646.0, 25.5, 326.0), 6.2],
		[Vector3(646.0, 25.5, 326.0), p_flume, 6.2],
		# 城堡南 -> 碧波水晶峡谷（激流站 / 水族廊 / 溅浪谷，严格越过水族台 z=424 后再缓降）
		[p_castle_s_out, p_flume, 7.2],
		[p_castle_s_out, Vector3(528.0, 22.5, 356.0), 7.0],
		[Vector3(528.0, 22.5, 356.0), p_aquarium_n, 6.8],
		[p_aquarium_s, Vector3(494.0, AQUARIUM_Y, 424.0), 6.6],
		[Vector3(494.0, AQUARIUM_Y, 424.0), Vector3(518.0, 16.0, 444.0), 6.6],
		[Vector3(518.0, 16.0, 444.0), p_canyon_mid, 6.6],
		[p_flume, Vector3(638.0, 18.5, 418.0), 6.4],
		[Vector3(638.0, 18.5, 418.0), p_canyon_e, 6.4],
		[p_canyon_mid, p_canyon_e, 6.4],
		# 碧波水晶峡谷 -> 蔚蓝月牙度假湾（严格越过 CanyonLowPad 南缘 z=502 后再降坡至 y=4.2m）
		[p_canyon_mid, Vector3(538.0, CANYON_LOW_Y, 502.0), 7.0],
		[Vector3(538.0, CANYON_LOW_Y, 502.0), Vector3(552.0, 8.4, 530.0), 7.0],
		[Vector3(552.0, 8.4, 530.0), p_bay_c, 7.0],
		[p_canyon_e, Vector3(654.0, CANYON_LOW_Y, 502.0), 6.4],
		[Vector3(654.0, CANYON_LOW_Y, 502.0), Vector3(654.0, 8.4, 534.0), 6.4],
		[Vector3(654.0, 8.4, 534.0), p_bay_e, 6.4],
		[p_bay_w, p_bay_c, 6.8],
		[p_bay_c, p_bay_e, 6.8],
		[p_bay_c, Vector3(LOUNGE_XZ.x, BAY_Y, LOUNGE_XZ.y), 6.2],
		[Vector3(LOUNGE_XZ.x, BAY_Y, LOUNGE_XZ.y), p_bay_e, 6.0],
		# 新门接驳 & 单轨地面入口接驳（全部坡度 <= 16°）
		[p_nw_gate, p_fantasy, 7.2],
		[p_north_gate, Vector3(536.0, HIGHLAND_Y, 16.0), 7.2],
		[Vector3(536.0, HIGHLAND_Y, 16.0), p_planetarium, 7.2],
		[p_sw_gate, Vector3(476.0, AQUARIUM_Y, 396.0), 6.6],
		[p_fantasy, Vector3(438.0, FANTASY_Y, 186.0), 5.6],
		[Vector3(568.0, HIGHLAND_Y, 95.0), Vector3(578.0, HIGHLAND_Y, 102.0), 5.6],
		[p_bay_c, Vector3(596.0, BAY_Y, 578.0), 6.0],
		[p_bay_c, p_south_gate, 7.2],
		[p_bay_w, p_south_gate, 6.0],
		[p_south_gate, Vector3(SOUTH_DOCK_LAND_XZ.x, SOUTH_GATE_Y, SOUTH_DOCK_LAND_XZ.y), 7.4],
		[p_bay_e, EAST_PIER_START, 5.4],
	]
	for ln in park_links:
		var pa: Vector3 = ln[0]
		var pb: Vector3 = ln[1]
		var use_main_style := (pa == p_castle_w or pb == p_castle_w or pb == p_south_gate or pa == p_south_gate)
		var link_mat := "plaza_stone"
		var avg_z := (pa.z + pb.z) * 0.5
		var avg_x := (pa.x + pb.x) * 0.5
		if avg_z >= 510.0:
			link_mat = "plaza_timber_walk"
		elif avg_x >= 638.0 and avg_z <= 335.0:
			link_mat = "plaza_slate"
		elif avg_z <= 220.0 and avg_z >= 98.0:
			link_mat = "plaza_warm_brick"
		elif avg_z < 98.0:
			link_mat = "plaza_slate"
		elif avg_z >= 330.0 and avg_z < 510.0:
			link_mat = "plaza_slate"
		_emit_road_ramp(mb, pa, pb, float(ln[2]), link_mat, true, use_main_style)
		_add_route_seg(pa, pb)
	_add_route_seg(p_castle_w, p_castle_w_bridge_n)

	# 南水门闸机广场 (y=3.80, z=636) -> 南湾游船码头 (y=-1.82, z=656) 15.7° 超宽双向海滨木栈引桥（改木桩墩柱，彻底消除水下水泥大块）
	var p_dock_top := Vector3(SOUTH_DOCK_LAND_XZ.x, SOUTH_GATE_Y, SOUTH_DOCK_LAND_XZ.y)
	var p_dock_bot := Vector3(SOUTH_DOCK_BOT_XZ.x, SEA_Y + 0.58, SOUTH_DOCK_BOT_XZ.y)
	_emit_road_ramp(mb, p_dock_top, p_dock_bot, 7.2, "plaza_timber_walk", false, false, true)
	_emit_ramp_handrails_and_treads(mb, p_dock_top, p_dock_bot, 7.2)
	_add_route_seg(p_dock_top, p_dock_bot)
	# 坡底平接码头端头（z=656 -> z=658.5 at y=-1.82）
	var p_dock_apron := Vector3(SOUTH_DOCK_BOT_XZ.x, SEA_Y + 0.58, SOUTH_DOCK_BOT_XZ.y + 2.5)
	_emit_road_ramp(mb, p_dock_bot, p_dock_apron, 7.2, "plaza_timber_walk", false, false, true)
	# 码头上缘双侧灯柱（置于栏杆外缘，绝不阻挡坡道与遮挡镜头）
	for sx: float in [-1.0, 1.0]:
		var lp := p_dock_top + Vector3(4.1 * sx, 0.0, 0.6)
		mb.begin("dark_timber")
		mb.cylinder(lp, lp + Vector3(0, 3.2, 0), 0.20, 8, true)
		mb.begin("glow_gold")
		mb.box(Transform3D(Basis.IDENTITY, lp + Vector3(0, 3.55, 0)), Vector3(0.46, 0.52, 0.46), 0.35)
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, lp + Vector3(0, 1.75, 0)), Vector3(0.44, 3.5, 0.44))
	_add_route_seg(p_dock_bot, p_dock_apron)

	# 6. 东海玻璃观海栈桥（自南湾东岸探入东海至 x = 724 + 尽头观日亭）
	var pier_pts := _sample_line(EAST_PIER_START, EAST_PIER_END, 7)
	for i in range(pier_pts.size() - 1):
		_emit_glass_pier_span(mb, pier_pts[i], pier_pts[i + 1], 4.6)
		_add_route_seg(pier_pts[i], pier_pts[i + 1])
	_emit_sunrise_gazebo(mb, EAST_PIER_END)

	# 注册全域涉水白名单（覆盖整个 3.1× 填海半岛、东海栈桥及南湾水门码头）
	_walkway_rects.append(Rect2(288.0, -35.0, 460.0, 720.0))

	var mesh := mb.build(mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "HaienTerrainAndPathsMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1800.0, true)
		add_child(mi)


func _build_perimeter_walls_part1() -> void:
	# 约 1.9 km 连续海风白石矮墙 + 雕花铁艺栅栏 + 内侧绿篱树障 + 10 座转角钟塔（实体 Layer 1 碰撞，塑造真正封闭游乐园边界！）
	var mb := MeshLib.new()

	# 围墙轮廓分段（开放 5 座正式检票门洞：全部切口严格落在门楼外侧，绝不横穿或贴堵任何入口！）
	var wall_runs := [
		# 西边界北段（西正门北侧 z=228 -> 西北奇幻花街门两侧 [135..169] -> 北翼高地西北角）
		[Vector3(416.0, WEST_GATE_Y, 228.0), Vector3(416.0, FANTASY_Y, 200.0)],
		[Vector3(416.0, FANTASY_Y, 200.0), Vector3(416.0, FANTASY_Y, 169.0)],
		[Vector3(416.0, FANTASY_Y, 135.0), Vector3(416.0, FANTASY_Y, 108.0)],
		[Vector3(416.0, FANTASY_Y, 108.0), Vector3(436.0, HIGHLAND_Y, 60.0)],
		[Vector3(436.0, HIGHLAND_Y, 60.0), Vector3(436.0, HIGHLAND_Y, -12.0)],
		# 北边界（云境星辰高地北缘，x=488.5..527.5 为北翼星辰门净空）
		[Vector3(436.0, HIGHLAND_Y, -12.0), Vector3(488.5, HIGHLAND_Y, -12.0)],
		[Vector3(527.5, HIGHLAND_Y, -12.0), Vector3(636.0, HIGHLAND_Y, -12.0)],
		# 东边界（高地东北角 -> 逐浪探险港湾东崖 -> 峡谷东岸 -> 度假湾东缘，东栈桥入口留 14m 开口）
		[Vector3(636.0, HIGHLAND_Y, -12.0), Vector3(720.0, HARBOR_Y, 82.0)],
		[Vector3(720.0, HARBOR_Y, 82.0), Vector3(720.0, HARBOR_Y, 314.0)],
		[Vector3(720.0, HARBOR_Y, 314.0), Vector3(708.0, CANYON_UP_Y, 412.0)],
		[Vector3(708.0, CANYON_UP_Y, 412.0), Vector3(712.0, CANYON_LOW_Y, 514.0)],
		[Vector3(712.0, CANYON_LOW_Y, 514.0), Vector3(712.0, BAY_Y, 582.0)],
		[Vector3(712.0, BAY_Y, 596.0), Vector3(700.0, SOUTH_GATE_Y, 630.0)],
		# 南边界东段与西段（x=505.5..544.5 为南湾水门检票口净空）
		[Vector3(700.0, SOUTH_GATE_Y, 630.0), Vector3(544.5, SOUTH_GATE_Y, 630.0)],
		[Vector3(505.5, SOUTH_GATE_Y, 630.0), Vector3(438.0, SOUTH_GATE_Y, 624.0)],
		# 西边界南段（西南角 -> 西南珊瑚门两侧 [379..413] -> 西正门南侧 z=292）
		[Vector3(438.0, SOUTH_GATE_Y, 624.0), Vector3(438.0, BAY_Y, 518.0)],
		[Vector3(438.0, BAY_Y, 518.0), Vector3(436.0, AQUARIUM_Y, 444.0)],
		[Vector3(436.0, AQUARIUM_Y, 444.0), Vector3(436.0, AQUARIUM_Y, 413.0)],
		[Vector3(436.0, AQUARIUM_Y, 379.0), Vector3(436.0, AQUARIUM_Y, 334.0)],
		[Vector3(436.0, AQUARIUM_Y, 334.0), Vector3(416.0, WEST_GATE_Y, 292.0)],
	]
	for wr in wall_runs:
		_emit_perimeter_wall_segment(mb, wr[0], wr[1])

	# 10 座标志性转角海风白石钟塔/灯楼（西门两侧塔外移至 z=226/294，彻底让开大广场门洞）
	var corner_towers := [
		Vector3(416.0, WEST_GATE_Y, 226.0),
		Vector3(416.0, WEST_GATE_Y, 294.0),
		Vector3(416.0, FANTASY_Y, 108.0),
		Vector3(436.0, HIGHLAND_Y, -12.0),
		Vector3(636.0, HIGHLAND_Y, -12.0),
		Vector3(720.0, HARBOR_Y, 82.0),
		Vector3(720.0, HARBOR_Y, 314.0),
		Vector3(700.0, SOUTH_GATE_Y, 630.0),
		Vector3(438.0, SOUTH_GATE_Y, 624.0),
		Vector3(436.0, AQUARIUM_Y, 334.0),
	]
	for ct in corner_towers:
		_emit_corner_turret(mb, ct)

	var mesh := mb.build(mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "HaienPerimeterWallsMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1650.0, true)
		add_child(mi)


func _build_perimeter_walls_part2() -> void:
	var mb := MeshLib.new()
	# 五座正式自动感应检票大门（西正门由 Venues 构建可步入双馆替代实心侧亭；其余 4 门亦改为敞开柱廊门亭）
	_build_ticket_gatehouse(mb, "west_main", "海恩院 · 西正门检票大广场", Vector3(WEST_GATE_XZ.x, WEST_GATE_Y, WEST_GATE_XZ.y), Vector3(1.0, 0.0, 0.0), 6, true)
	_build_ticket_gatehouse(mb, "south_sea", "海恩院 · 南湾水门检票口", Vector3(SOUTH_GATE_XZ.x, SOUTH_GATE_Y, SOUTH_GATE_XZ.y + 4.0), Vector3(0.0, 0.0, -1.0), 4, false)
	_build_ticket_gatehouse(mb, "nw_fantasy", "海恩院 · 西北奇幻花街门", Vector3(NW_GATE_XZ.x, FANTASY_Y, NW_GATE_XZ.y), Vector3(1.0, 0.0, 0.0), 3, false)
	_build_ticket_gatehouse(mb, "north_highland", "海恩院 · 北翼星辰高地门", Vector3(NORTH_GATE_XZ.x, HIGHLAND_Y, NORTH_GATE_XZ.y), Vector3(0.0, 0.0, 1.0), 4, false)
	_build_ticket_gatehouse(mb, "sw_coral_gate", "海恩院 · 西南珊瑚栈桥门", Vector3(SW_CORAL_GATE_XZ.x, AQUARIUM_Y, SW_CORAL_GATE_XZ.y), Vector3(1.0, 0.0, 0.0), 3, false)
	var mesh := mb.build(mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "HaienGatehousesMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1650.0, true)
		add_child(mi)


func _build_perimeter_walls_and_gates() -> void:
	_build_perimeter_walls_part1()
	_build_perimeter_walls_part2()


func _emit_perimeter_wall_segment(mb: MeshLib, a: Vector3, b: Vector3) -> void:
	var seg_vec := b - a
	var seg_len := seg_vec.length()
	if seg_len < 0.5:
		return
	var seg_mid := (a + b) * 0.5
	var style := "main_west"
	if seg_mid.z >= 512.0:
		style = "bay_south"
	elif seg_mid.x >= 630.0 or (seg_mid.z <= 12.0 and seg_mid.x >= 435.0):
		style = "fortress_ne"
	elif seg_mid.z < 224.0 and seg_mid.x <= 440.0:
		style = "garden_nw"

	var base_mat := "white_stone"
	var trim_mat := "quartz_trim"
	var rail_mat := "wrought_iron"
	var base_h := 1.55
	var rail_top_y := 3.75
	match style:
		"bay_south":
			base_mat = "sand_timber"
			trim_mat = "white_stone"
			rail_mat = "wrought_iron"
			base_h = 0.95
			rail_top_y = 2.05
		"fortress_ne":
			base_mat = "fortress_stone"
			trim_mat = "slate_roof"
			rail_mat = "wrought_iron"
			base_h = 2.05
			rail_top_y = 3.65
		"garden_nw":
			base_mat = "white_stone"
			trim_mat = "terracotta_roof"
			rail_mat = "sea_tile"
			base_h = 1.65
			rail_top_y = 3.55

	var steps := maxi(1, int(ceil(seg_len / 18.0)))
	for i in range(steps):
		var p0 := a.lerp(b, float(i) / float(steps))
		var p1 := a.lerp(b, float(i + 1) / float(steps))
		var mid := (p0 + p1) * 0.5
		var v := p1 - p0
		var l := v.length()
		var fwd := v / maxf(0.001, l)
		var right := fwd.cross(Vector3.UP)
		right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
		var up := right.cross(fwd).normalized()
		var basis := Basis(right, up, -fwd)
		# 分区砌石基座矮墙 + 湿石水线裙脚
		var base_xf := Transform3D(basis, mid + Vector3(0.0, base_h * 0.5, 0.0))
		mb.begin(base_mat)
		mb.box(base_xf, Vector3(1.08, base_h, l + 0.3), 0.35)
		mb.begin(trim_mat)
		mb.box(Transform3D(basis, mid + Vector3(0.0, base_h + 0.12, 0.0)), Vector3(1.26, 0.24, l + 0.32), 0.35)
		mb.begin("wet_stone")
		mb.box(Transform3D(basis, mid + Vector3(0.0, -2.0, 0.0)), Vector3(1.22, 4.2, l + 0.3), 0.35)
		# 上部雕花铁艺栏栅/海防垛墙
		mb.begin(rail_mat)
		mb.box(Transform3D(basis, mid + Vector3(0.0, rail_top_y, 0.0)), Vector3(0.22, 0.20, l + 0.2), 0.4)
		if style != "bay_south":
			mb.box(Transform3D(basis, mid + Vector3(0.0, (base_h + rail_top_y) * 0.52, 0.0)), Vector3(0.16, 0.14, l + 0.2), 0.4)
		var pickets := maxi(3, int(l / 2.2))
		for pi in range(pickets):
			var pp := p0.lerp(p1, (float(pi) + 0.5) / float(pickets))
			mb.cylinder(pp + Vector3(0.0, base_h, 0.0), pp + Vector3(0.0, rail_top_y, 0.0), 0.075, 6, true)
		# 分区墙柱墩 + 暖光墙头灯 + 园内侧分层绿篱/壁柱
		mb.begin(trim_mat)
		mb.box(Transform3D(Basis.IDENTITY, p0 + Vector3(0.0, (rail_top_y + 0.35) * 0.5, 0.0)), Vector3(1.48, rail_top_y + 0.45, 1.48), 0.35)
		mb.begin("glow_gold")
		mb.box(Transform3D(Basis.IDENTITY, p0 + Vector3(0.0, rail_top_y + 0.68, 0.0)), Vector3(0.50, 0.56, 0.50), 0.35)
		if style == "garden_nw" or style == "main_west":
			mb.begin("hedge_green")
			mb.box(Transform3D(basis, mid + Vector3(0.0, 1.05, 0.0) - right * 1.18), Vector3(1.3, 1.9, l), 0.35)
		# 物理围墙碰撞（严格保持 4.4m Layer-1 防越高度）
		_add_col_box(_body_wall, Transform3D(basis, mid + Vector3(0.0, 2.2, 0.0)), Vector3(1.35, 4.4, l + 0.35))


func _emit_corner_turret(mb: MeshLib, pos: Vector3) -> void:
	var is_bay := pos.z >= 520.0
	var is_harbor := pos.x >= 630.0
	var shaft_mat := "fortress_stone" if is_harbor else ("sand_timber" if is_bay else "castle_marble")
	var roof_mat := "terracotta_roof" if (is_harbor or is_bay) else "slate_roof"
	mb.begin("wet_stone")
	mb.cylinder(pos + Vector3(0, -3.5, 0), pos + Vector3(0, 1.2, 0), 3.35, 12, true)
	mb.begin(shaft_mat)
	mb.cylinder(pos + Vector3(0, 1.2, 0), pos + Vector3(0, 10.2, 0), 3.05, 12, true)
	mb.begin("quartz_trim")
	mb.cylinder(pos + Vector3(0, 10.0, 0), pos + Vector3(0, 11.1, 0), 3.55, 12, true)
	mb.begin(roof_mat)
	for s in range(5):
		var r := lerpf(3.45, 0.45, float(s) / 4.5)
		var y0 := 11.1 + float(s) * 1.35
		mb.cylinder(pos + Vector3(0, y0, 0), pos + Vector3(0, y0 + 1.4, 0), r, 12, true)
	HaienHero.spawn_mesh(self, "castle_spire_finial", Transform3D(Basis.IDENTITY.scaled(Vector3(0.9, 0.9, 0.9)), pos + Vector3(0, 17.6, 0)), 1400.0, false, "TurretFinial")
	_add_col_box(_body_wall, Transform3D(Basis.IDENTITY, pos + Vector3(0, 5.2, 0)), Vector3(6.2, 10.5, 6.2))


func _build_ticket_gatehouse(mb: MeshLib, gate_id: String, title: String, center: Vector3, enter_dir: Vector3, lanes: int, external_side_halls: bool = false) -> void:
	var f := Vector3(enter_dir.x, 0.0, enter_dir.z).normalized()
	var right := f.cross(Vector3.UP).normalized()
	var b := Basis(right, Vector3.UP, -f)
	var half_span := float(lanes) * 2.1 + 3.2

	var pillar_mat := "castle_marble"
	var roof_mat := "slate_roof"
	var trim_mat := "quartz_trim"
	match gate_id:
		"nw_fantasy":
			pillar_mat = "wrought_iron"
			roof_mat = "copper_verdigris"
			trim_mat = "castle_marble"
		"north_highland":
			pillar_mat = "white_stone"
			roof_mat = "slate_roof"
			trim_mat = "gold_brass"
		"sw_coral_gate":
			pillar_mat = "shop_coral"
			roof_mat = "terracotta_roof"
			trim_mat = "white_stone"
		"south_sea":
			pillar_mat = "dark_timber"
			roof_mat = "terracotta_roof"
			trim_mat = "sand_timber"

	# 左右两侧敞开柱廊检票亭（西正门由 Venues 构建可步入双馆替代）
	for s: float in [-1.0, 1.0]:
		var booth_p := center + right * (half_span + 3.5) * s
		if external_side_halls:
			continue
		mb.begin("plaza_warm_brick")
		var bfl_xf := Transform3D(b, booth_p + Vector3(0, -0.15, 0))
		mb.box(bfl_xf, Vector3(6.6, 0.35, 7.6), 0.35)
		_add_col_box(_body_struct, bfl_xf, Vector3(6.6, 0.35, 7.6))
		mb.begin(pillar_mat)
		for cx_i: float in [-2.7, 2.7]:
			for cz_i: float in [-3.2, 3.2]:
				var col_p: Vector3 = booth_p + right * cx_i + f * cz_i
				mb.box(Transform3D(b, col_p + Vector3(0, 0.45, 0)), Vector3(0.95, 0.9, 0.95), 0.35)
				mb.cylinder(col_p, col_p + Vector3(0, 7.4, 0), 0.38, 8, true)
				_add_col_box(_body_struct, Transform3D(b, col_p + Vector3(0, 3.7, 0)), Vector3(0.9, 7.4, 0.9))
		mb.begin("warm_wood")
		mb.box(Transform3D(b, booth_p + Vector3(0, 0.55, 0)), Vector3(3.2, 1.1, 1.2), 0.35)
		_add_col_box(_body_rail, Transform3D(b, booth_p + Vector3(0, 0.55, 0)), Vector3(3.3, 1.1, 1.3))
		mb.begin(trim_mat)
		mb.box(Transform3D(b, booth_p + Vector3(0, 7.7, 0)), Vector3(7.4, 0.8, 8.4), 0.35)
		mb.begin(roof_mat)
		for k in range(4):
			var kw := lerpf(6.8, 1.4, float(k) / 3.5)
			mb.box(Transform3D(b, booth_p + Vector3(0, 8.4 + float(k) * 1.15, 0)), Vector3(kw, 1.2, kw), 0.35)
		mb.begin("glow_gold")
		mb.box(Transform3D(b, booth_p + Vector3(0, 13.2, 0)), Vector3(0.65, 0.85, 0.65), 0.35)

	# 跨道精雕入口牌楼横梁与饰冠（西正门优雅压低至 8.6m，留出开阔天际线衬托 118m 巨城，不影响门洞净空穿行）
	var beam_w := (half_span + 4.8) * 2.0
	var arch_y := 8.6 if gate_id == "west_main" else 9.6
	for side_s: float in [-1.0, 1.0]:
		var pier_p := center + right * (half_span + 0.6) * side_s
		mb.begin("wet_stone")
		mb.box(Transform3D(b, pier_p + Vector3(0, 0.9, 0)), Vector3(1.9, 1.8, 2.8), 0.35)
		mb.begin(pillar_mat)
		mb.box(Transform3D(b, pier_p + Vector3(0, arch_y * 0.5, 0)), Vector3(1.5, arch_y, 2.2), 0.35)
		_add_col_box(_body_struct, Transform3D(b, pier_p + Vector3(0, arch_y * 0.5, 0)), Vector3(1.6, arch_y, 2.3))
	mb.begin(trim_mat)
	mb.box(Transform3D(b, center + Vector3(0, arch_y + 0.6, 0)), Vector3(beam_w, 1.45, 3.2), 0.35)
	mb.begin(roof_mat)
	mb.box(Transform3D(b, center + Vector3(0, arch_y + 1.8, 0)), Vector3(beam_w * 0.86, 1.15, 2.8), 0.35)
	mb.box(Transform3D(b, center + Vector3(0, arch_y + 2.75, 0)), Vector3(8.2, 1.1, 2.4), 0.35)
	# 按 5 座大门分派 Blender 英雄顶饰（西正门用海韵纹章、北高地门用古铜浑天仪）
	var crest_yaw := atan2(-f.x, -f.z)
	if gate_id == "north_highland":
		HaienHero.spawn_mesh(self, "orrery_astrolabe", Transform3D(Basis(Vector3.UP, crest_yaw).scaled(Vector3(0.85, 0.85, 0.85)), center + Vector3(0, arch_y + 3.25, 0)), 1100.0, false, "NorthGateOrrery")
	elif gate_id == "west_main":
		HaienHero.spawn_mesh(self, "arch_medallion_crest", Transform3D(Basis(Vector3.UP, crest_yaw + PI * 0.5).scaled(Vector3(1.35, 1.35, 1.35)), center + Vector3(0, arch_y + 0.85, 0) - f * 1.4), 1100.0, false, "WestGateCrest")
	else:
		HaienHero.spawn_mesh(self, "arch_medallion_crest", Transform3D(Basis(Vector3.UP, crest_yaw + PI * 0.5).scaled(Vector3(1.05, 1.05, 1.05)), center + Vector3(0, arch_y + 0.8, 0) - f * 1.2), 900.0, false, "GateCrest_" + gate_id)

	# 检票闸机立柱（加宽 4.4m 车道、柱体仅 0.45m 置 Layer 2 防撞手脚）
	var arm_pivots: Array[Node3D] = []
	for li in range(lanes + 1):
		var lat := (-float(lanes) * 0.5 + float(li)) * 4.4
		var post_p := center + right * lat
		mb.begin(trim_mat)
		mb.box(Transform3D(b, post_p + Vector3(0, 0.88, 0)), Vector3(0.46, 1.76, 1.8), 0.35)
		mb.begin("glow_gold")
		mb.box(Transform3D(b, post_p + Vector3(0, 1.90, 0)), Vector3(0.36, 0.26, 0.36), 0.35)
		_add_col_box(_body_rail, Transform3D(b, post_p + Vector3(0, 0.95, 0)), Vector3(0.50, 1.9, 1.85))

		if li < lanes:
			var pivot := Node3D.new()
			pivot.name = "TurnstileArm_%s_%d" % [gate_id, li]
			pivot.position = post_p + right * 0.30 + Vector3(0, 1.05, 0)
			pivot.basis = b
			var ab := MeshLib.new()
			ab.begin("gold_brass")
			ab.box(Transform3D(Basis.IDENTITY, Vector3(1.75, 0.0, 0.0)), Vector3(3.5, 0.14, 0.14), 0.35)
			ab.begin("glow_gold")
			ab.box(Transform3D(Basis.IDENTITY, Vector3(3.45, 0.0, 0.0)), Vector3(0.24, 0.20, 0.20), 0.35)
			var am := ab.build(mats)
			if am != null:
				var ami := MeshInstance3D.new()
				ami.mesh = am
				HaienMats.tag_mesh(ami, 550.0, false)
				pivot.add_child(ami)
			add_child(pivot)
			arm_pivots.append(pivot)

	var lbl := Label3D.new()
	lbl.text = "✦ %s ✦\n免费海风通票 · 靠近自动感应开闸" % title
	lbl.font_size = 34
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color("#fff4d2")
	lbl.outline_modulate = Color("#162844")
	lbl.outline_size = 5
	lbl.visibility_range_end = 34.0
	lbl.position = center + Vector3(0, arch_y + 4.4, 0)
	add_child(lbl)

	_turnstiles.append({
		"id": gate_id,
		"name": title,
		"center": center,
		"enter_dir": f,
		"arms": arm_pivots,
		"open_t": 0.0,
		"opened_once": false,
		"was_inside": false,
	})


func _update_turnstiles(delta: float) -> void:
	var p := _player()
	if p == null:
		return
	var pp := p.global_position
	for ts in _turnstiles:
		var c: Vector3 = ts["center"]
		var d_h := Vector2(pp.x - c.x, pp.z - c.z).length()
		var near := d_h <= 9.5 and absf(pp.y - c.y) <= 5.5
		var target := 1.0 if near else 0.0
		ts["open_t"] = move_toward(float(ts["open_t"]), target, delta * 3.6)
		_apply_turnstile_angles(ts)
		if near and not bool(ts["was_inside"]):
			ts["was_inside"] = true
			ts["opened_once"] = true
			_on_gate_passed(ts)
		elif not near and d_h > 13.0:
			ts["was_inside"] = false


func _apply_turnstile_angles(ts: Dictionary) -> void:
	var open_t := float(ts["open_t"])
	var arms: Array = ts["arms"]
	for arm in arms:
		if arm is Node3D and is_instance_valid(arm):
			# 闸门向内优雅平转 82° 打开通行
			(arm as Node3D).rotation.y = open_t * 1.43


func _on_gate_passed(ts: Dictionary) -> void:
	if audio != null and audio.has_method("play_chime"):
		audio.call("play_chime", 7)
	if not _passport_issued:
		_passport_issued = true
		_gate_notice_text = "✦ 欢迎莅临「海恩院」· 已自动免费领取《海恩院海风游园护照》（10 枚印章）"
		_gate_notice_timer = 5.5
	else:
		_gate_notice_text = "✦ %s 已为您感应开闸 · 祝您畅游海恩院！" % str(ts["name"])
		_gate_notice_timer = 3.2
	if _on_enter_cb.is_valid():
		_on_enter_cb.call(str(ts["id"]))


func _emit_moat_ring(mb: MeshLib, center: Vector2, inner_w: float, inner_d: float, outer_w: float, outer_d: float, water_y: float, bank_y: float) -> void:
	var hw_i := inner_w * 0.5
	var hd_i := inner_d * 0.5
	var hw_o := outer_w * 0.5
	var hd_o := outer_d * 0.5
	# 四边护城河水面 + 河底石砌槽（水深 3.0m，视觉晶莹清澈）
	var strips := [
		[Vector3(center.x, water_y, center.y - (hd_i + hd_o) * 0.5), Vector3(outer_w, 0.24, hd_o - hd_i)],
		[Vector3(center.x, water_y, center.y + (hd_i + hd_o) * 0.5), Vector3(outer_w, 0.24, hd_o - hd_i)],
		[Vector3(center.x - (hw_i + hw_o) * 0.5, water_y, center.y), Vector3(hw_o - hw_i, 0.24, inner_d)],
		[Vector3(center.x + (hw_i + hw_o) * 0.5, water_y, center.y), Vector3(hw_o - hw_i, 0.24, inner_d)],
	]
	for st in strips:
		var pos: Vector3 = st[0]
		var sz: Vector3 = st[1]
		mb.begin("lagoon_water")
		mb.box(Transform3D(Basis.IDENTITY, pos), sz, 0.25)
		mb.begin("sea_tile")
		var bed_pos := Vector3(pos.x, water_y - 2.6, pos.z)
		mb.box(Transform3D(Basis.IDENTITY, bed_pos), Vector3(sz.x, 3.0, sz.z), 0.35)
		_add_col_box(_body_struct, Transform3D(Basis.IDENTITY, bed_pos), Vector3(sz.x, 3.0, sz.z))
	# 外缘低矮雕花护城河栏墙（四向桥口处保持通道敞开，补齐 Layer-2 物理碰撞）
	var rim_y := bank_y + 0.45
	for sx: float in [-1.0, 1.0]:
		mb.begin("quartz_trim")
		for seg_pair in [
			[Vector3(center.x + hw_o * sx, rim_y, center.y - 38.0), Vector3(1.1, 1.0, 56.0)],
			[Vector3(center.x + hw_o * sx, rim_y, center.y + 38.0), Vector3(1.1, 1.0, 56.0)],
			[Vector3(center.x - 42.0, rim_y, center.y + hd_o * sx), Vector3(60.0, 1.0, 1.1)],
			[Vector3(center.x + 42.0, rim_y, center.y + hd_o * sx), Vector3(60.0, 1.0, 1.1)],
		]:
			var rxf := Transform3D(Basis.IDENTITY, seg_pair[0] as Vector3)
			var rsz: Vector3 = seg_pair[1]
			mb.box(rxf, rsz, 0.35)
			_add_col_box(_body_rail, rxf, rsz + Vector3(0.1, 0.2, 0.1))


func _emit_moat_bridge(mb: MeshLib, a: Vector3, b: Vector3, width: float) -> void:
	var seg_vec := b - a
	var seg_len := seg_vec.length()
	if seg_len < 0.2:
		return
	var mid := (a + b) * 0.5
	var fwd := seg_vec / seg_len
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd).normalized()
	var basis := Basis(right, up, -fwd)
	var deck_xf := Transform3D(basis, mid + Vector3(0, -0.35, 0))
	mb.begin("castle_marble")
	mb.box(deck_xf, Vector3(width, 0.75, seg_len + 0.6), 0.35)
	_add_col_box(_body_struct, deck_xf, Vector3(width, 0.75, seg_len + 0.6))
	for s: float in [-1.0, 1.0]:
		var edge := mid + right * (width * 0.5 - 0.32) * s
		mb.begin("quartz_trim")
		mb.box(Transform3D(basis, edge + Vector3(0, 0.55, 0)), Vector3(0.55, 1.1, seg_len + 0.4), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(basis, edge + Vector3(0, 1.15, 0)), Vector3(0.62, 0.16, seg_len + 0.4), 0.35)
		_add_col_box(_body_rail, Transform3D(basis, edge + Vector3(0, 0.6, 0)), Vector3(0.62, 1.25, seg_len + 0.4))
		# 桥头礼仪灯柱（补齐 Layer-2 碰撞）
		for end_p: Vector3 in [a, b]:
			var lp: Vector3 = end_p + right * (width * 0.5 - 0.32) * s
			mb.begin("castle_marble")
			mb.cylinder(lp, lp + Vector3(0, 3.2, 0), 0.26, 8, true)
			mb.begin("glow_gold")
			mb.box(Transform3D(Basis.IDENTITY, lp + Vector3(0, 3.55, 0)), Vector3(0.52, 0.58, 0.52), 0.35)
			_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, lp + Vector3(0, 1.75, 0)), Vector3(0.56, 3.5, 0.56))


static func _main_street_y_at(bx: float) -> float:
	if bx <= MAIN_STREET_MID_XZ.x:
		var t := clampf((bx - WEST_GATE_XZ.x) / maxf(1.0, MAIN_STREET_MID_XZ.x - WEST_GATE_XZ.x), 0.0, 1.0)
		return lerpf(WEST_GATE_Y, MAIN_MID_Y, t)
	var t2 := clampf((bx - MAIN_STREET_MID_XZ.x) / maxf(1.0, CASTLE_WEST_COURT_XZ.x - MAIN_STREET_MID_XZ.x), 0.0, 1.0)
	return lerpf(MAIN_MID_Y, PALACE_Y, t2)


func _emit_ground_hugging_avenue(mb: MeshLib, a: Vector3, b: Vector3, width: float, mat_key: String) -> void:
	var seg_len := Vector2(b.x - a.x, b.z - a.z).length()
	var steps := maxi(2, int(ceil(seg_len / 12.0)))
	var prev := Vector3(a.x, height_at(a.x, a.z) + 0.16, a.z)
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var p2 := Vector2(lerpf(a.x, b.x, t), lerpf(a.z, b.z, t))
		var cur := Vector3(p2.x, height_at(p2.x, p2.y) + 0.16, p2.y)
		if i == steps:
			cur.y = b.y
		_emit_road_ramp(mb, prev, cur, width, mat_key, true, true)
		var fdir := Vector3(cur.x - prev.x, 0.0, cur.z - prev.z)
		if fdir.length_squared() > 0.01:
			var f := fdir.normalized()
			var r := f.cross(Vector3.UP).normalized()
			var bs := Basis(r, Vector3.UP, -f)
			var mid := (prev + cur) * 0.5
			mb.begin("quartz_trim")
			mb.box(Transform3D(bs, mid + Vector3(0.0, 0.03, 0.0)), Vector3(0.95, 0.05, 0.95), 0.35)
		prev = cur


func _emit_mainland_welcome_arch(mb: MeshLib, center: Vector3, fwd: Vector3) -> void:
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := f.cross(Vector3.UP).normalized()
	var b := Basis(right, Vector3.UP, -f)
	for s: float in [-1.0, 1.0]:
		var p := center + right * 5.2 * s
		mb.begin("wet_stone")
		mb.box(Transform3D(b, p + Vector3(0.0, 0.55, 0.0)), Vector3(1.55, 1.1, 1.55), 0.35)
		mb.begin("castle_marble")
		mb.box(Transform3D(b, p + Vector3(0.0, 3.2, 0.0)), Vector3(1.18, 5.4, 1.24), 0.35)
		mb.begin("terracotta_roof")
		mb.box(Transform3D(b, p + Vector3(0.0, 6.2, 0.0)), Vector3(1.5, 0.65, 1.5), 0.35)
		mb.begin("glow_gold")
		mb.box(Transform3D(b, p + Vector3(0.0, 6.8, 0.0)), Vector3(0.48, 0.54, 0.48), 0.35)
		_add_col_box(_body_wall, Transform3D(b, p + Vector3(0.0, 3.2, 0.0)), Vector3(1.3, 6.4, 1.3))
	mb.begin("quartz_trim")
	mb.box(Transform3D(b, center + Vector3(0.0, 6.0, 0.0)), Vector3(11.6, 0.95, 1.25), 0.35)
	mb.begin("slate_roof")
	mb.box(Transform3D(b, center + Vector3(0.0, 6.85, 0.0)), Vector3(9.6, 0.72, 1.1), 0.35)
	var yaw := atan2(-f.x, -f.z)
	HaienHero.spawn_mesh(self, "arch_medallion_crest", Transform3D(Basis(Vector3.UP, yaw + PI * 0.5).scaled(Vector3(0.95, 0.95, 0.95)), center + Vector3(0.0, 6.1, 0.0) - f * 0.7), 600.0, false, "WelcomeArchCrest")
	var lbl := Label3D.new()
	lbl.text = "✦ 海风迎宾大道 · 前往海恩院 ✦"
	lbl.font_size = 24
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color("#fff6d4")
	lbl.outline_modulate = Color("#162844")
	lbl.outline_size = 4
	lbl.visibility_range_end = 26.0
	lbl.position = center + Vector3(0.0, 7.9, 0.0)
	add_child(lbl)


func _emit_terrace_pad(mb: MeshLib, center: Vector3, size_xz: Vector2, top_mat: String, trim_mat: String, floor_y: float, wall_mat: String = "fortress_stone") -> void:
	var depth := maxf(2.6, center.y - floor_y)
	# 顶面 0.48m 使用功能地表材质，避免绿色草坪直接垂直拖底成巨型“航母绿块”
	mb.begin(top_mat)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(center.x, center.y - 0.24, center.z)), Vector3(size_xz.x, 0.48, size_xz.y), 0.35)
	if depth > 0.60:
		var under_top := center.y - 0.48
		var water_band_top := clampf(SEA_Y + 1.85, floor_y + 0.5, under_top)
		var upper_h := under_top - water_band_top
		if upper_h > 0.25:
			mb.begin(wall_mat)
			mb.box(Transform3D(Basis.IDENTITY, Vector3(center.x, water_band_top + upper_h * 0.5, center.z)), Vector3(size_xz.x, upper_h, size_xz.y), 0.35)
		var wet_h := water_band_top - floor_y
		if wet_h > 0.25:
			mb.begin("wet_stone")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(center.x, floor_y + wet_h * 0.5, center.z)), Vector3(size_xz.x, wet_h, size_xz.y), 0.35)
	mb.begin(trim_mat)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(center.x, center.y - 0.34, center.z)), Vector3(size_xz.x + 0.65, 0.46, size_xz.y + 0.65), 0.35)
	var pad_mid_y := center.y - depth * 0.5
	_add_col_box(_body_struct, Transform3D(Basis.IDENTITY, Vector3(center.x, pad_mid_y, center.z)), Vector3(size_xz.x, depth, size_xz.y))


func _emit_west_welcome_terracing(mb: MeshLib) -> void:
	# 打破 01 / 19 镜头下西正门南北两侧光秃直立边壁：分级砌筑石灰岩阶梯台基与石壁柱（让出 z=232/288 棕榈）
	for sz_band in [[219.0, 1.8], [199.0, 1.8], [179.0, 1.6], [301.0, 1.8], [321.0, 1.8]]:
		var zc := float(sz_band[0])
		var step_w := float(sz_band[1])
		mb.begin("white_stone")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(413.5, 11.5, zc)), Vector3(step_w * 2.2, 7.0, 18.0), 0.35)
		mb.begin("wet_stone")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(412.2, 6.2, zc)), Vector3(step_w * 2.6, 5.2, 18.8), 0.35)
		mb.begin("quartz_trim")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(413.5, 15.1, zc)), Vector3(step_w * 2.3, 0.42, 18.4), 0.35)
	for bz in [124.0, 146.0, 174.0, 198.0, 218.0, 304.0, 326.0, 352.0, 376.0, 410.0]:
		var by := FANTASY_Y if bz < 260.0 else AQUARIUM_Y
		mb.begin("fortress_stone")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(415.0 if bz < 260.0 else 435.0, by * 0.5, bz)), Vector3(2.4, by - 1.0, 2.6), 0.35)
		mb.begin("quartz_trim")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(415.0 if bz < 260.0 else 435.0, by - 0.6, bz)), Vector3(2.8, 0.55, 3.0), 0.35)


func _emit_south_shore_rock_revetment(mb: MeshLib) -> void:
	# 用自然阶梯海岸护石与浅滩礁岩群遮掩南湾水下直白垂直壁，保持码头通道净空
	for rx: float in [446.0, 464.0, 482.0, 500.0, 550.0, 568.0, 588.0, 610.0, 632.0, 654.0, 676.0, 692.0]:
		var h_shelf := 2.4 + fposmod(rx * 0.37, 1.2)
		mb.begin("wet_stone")
		mb.cylinder(Vector3(rx, SEABED_Y, 635.2), Vector3(rx, SEA_Y + 1.8, 635.2), 7.6, 8, true)
		mb.begin("fortress_stone")
		mb.cylinder(Vector3(rx + 2.2, SEA_Y - 1.2, 636.6), Vector3(rx + 2.2, SEA_Y + h_shelf * 0.85, 636.6), 5.2, 7, true)
		mb.begin("sand_clean")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(rx, SEA_Y + 0.35, 633.8)), Vector3(14.0, 0.8, 4.2), 0.35)


func _emit_road_ramp(mb: MeshLib, a: Vector3, b: Vector3, width: float, mat_key: String, add_lamps: bool, main_curb: bool = false, pier_piling: bool = false) -> void:
	var delta := b - a
	var hlen := Vector2(delta.x, delta.z).length()
	if hlen < 0.2:
		return
	var segs := maxi(1, int(ceil(hlen / 10.0)))
	var total_dy := absf(b.y - a.y)
	var add_rails := total_dy > 1.8 and width <= 10.8
	for i in range(segs):
		var p0 := a.lerp(b, float(i) / float(segs))
		var p1 := a.lerp(b, float(i + 1) / float(segs))
		var mid := (p0 + p1) * 0.5
		var seg_vec := p1 - p0
		var seg_len := seg_vec.length()
		var fwd := seg_vec / maxf(0.001, seg_len)
		var right := fwd.cross(Vector3.UP)
		right = right.normalized() if right.length_squared() > 1e-5 else Vector3.RIGHT
		var up := right.cross(fwd).normalized()
		var basis := Basis(right, up, -fwd)
		var xf := Transform3D(basis, mid + Vector3(0.0, -0.35, 0.0))
		mb.begin(mat_key)
		mb.box(xf, Vector3(width, 0.72, seg_len + 0.45), 0.32)
		_add_col_box(_body_struct, xf, Vector3(width, 0.72, seg_len + 0.45))

		# 克制建筑镶边（去除刺眼的地面发光青白方块）
		if main_curb:
			mb.begin("quartz_trim")
			for s: float in [-1.0, 1.0]:
				mb.box(Transform3D(basis, mid + right * (width * 0.5 - 0.36) * s + Vector3(0.0, -0.02, 0.0)), Vector3(0.62, 0.12, seg_len + 0.35), 0.35)
			mb.begin("plaza_slate")
			mb.box(Transform3D(basis, mid + Vector3(0.0, 0.015, 0.0)), Vector3(1.1, 0.04, 1.1), 0.35)

		if add_rails:
			for s: float in [-1.0, 1.0]:
				var rp: Vector3 = mid + right * (width * 0.5 - 0.16) * s + Vector3(0.0, 0.52, 0.0)
				mb.begin("glass_rail")
				mb.box(Transform3D(basis, rp), Vector3(0.08, 0.94, seg_len + 0.18), 0.4)
				mb.begin("gold_brass")
				mb.box(Transform3D(basis, rp + Vector3(0.0, 0.48, 0.0)), Vector3(0.16, 0.10, seg_len + 0.20), 0.4)
				_add_col_box(_body_rail, Transform3D(basis, rp), Vector3(0.24, 1.12, seg_len + 0.18))

		var low_y := minf(p0.y, p1.y) - 0.44
		if pier_piling:
			# 海滨栈道/码头改用真木桩与湿石柱基（彻底替代水中巨大水泥方墩！）
			mb.begin("dark_timber")
			for s: float in [-1.0, 1.0]:
				var pil_p := Vector3(mid.x, 0.0, mid.z) + Vector3(right.x, 0.0, right.z).normalized() * (width * 0.42) * s
				mb.cylinder(Vector3(pil_p.x, SEABED_Y, pil_p.z), Vector3(pil_p.x, low_y + 0.1, pil_p.z), 0.28, 8, true)
			mb.begin("wet_stone")
			for s: float in [-1.0, 1.0]:
				var pil_p := Vector3(mid.x, 0.0, mid.z) + Vector3(right.x, 0.0, right.z).normalized() * (width * 0.42) * s
				mb.cylinder(Vector3(pil_p.x, SEABED_Y, pil_p.z), Vector3(pil_p.x, SEA_Y + 0.85, pil_p.z), 0.36, 8, true)
		else:
			var skirt_basis := Basis(Vector3(right.x, 0, right.z).normalized(), Vector3.UP, Vector3(-fwd.x, 0, -fwd.z).normalized())
			var water_cut := clampf(SEA_Y + 1.6, SEABED_Y + 0.4, low_y)
			if low_y > water_cut + 0.2:
				mb.begin("fortress_stone")
				mb.box(Transform3D(skirt_basis, Vector3(mid.x, (low_y + water_cut) * 0.5, mid.z)), Vector3(width - 0.35, low_y - water_cut, seg_len + 0.20), 0.3)
			mb.begin("wet_stone")
			mb.box(Transform3D(skirt_basis, Vector3(mid.x, (water_cut + SEABED_Y) * 0.5, mid.z)), Vector3(width - 0.35, maxf(1.0, water_cut - SEABED_Y), seg_len + 0.20), 0.3)

		if add_lamps and (i % 2 == 0):
			for s: float in [-1.0, 1.0]:
				var lp: Vector3 = mid + right * (width * 0.5 - 0.38) * s
				var yaw := atan2(-fwd.x, -fwd.z) + (0.0 if s > 0.0 else PI)
				_ramp_lamp_posts.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1.15, 2.25, 1.15)), lp))
				_ramp_lamp_heads.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1.05, 1.05, 1.05)), lp + Vector3(0.0, 2.20, 0.0)))
				_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, lp + Vector3(0.0, 1.65, 0.0)), Vector3(0.36, 3.3, 0.36))


func _emit_ramp_handrails_and_treads(mb: MeshLib, a: Vector3, b: Vector3, width: float) -> void:
	var seg_vec := b - a
	var seg_len := seg_vec.length()
	if seg_len < 0.2:
		return
	var mid := (a + b) * 0.5
	var fwd := seg_vec / seg_len
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd).normalized()
	var basis := Basis(right, up, -fwd)
	for s: float in [-1.0, 1.0]:
		var rpos: Vector3 = mid + right * (width * 0.5 - 0.16) * s + Vector3(0.0, 0.54, 0.0)
		mb.begin("glass_rail")
		mb.box(Transform3D(basis, rpos), Vector3(0.08, 0.96, seg_len + 0.12), 0.4)
		mb.begin("gold_brass")
		mb.box(Transform3D(basis, rpos + Vector3(0.0, 0.50, 0.0)), Vector3(0.16, 0.10, seg_len + 0.14), 0.4)
		_add_col_box(_body_rail, Transform3D(basis, rpos), Vector3(0.24, 1.15, seg_len + 0.12))
	# 纯视觉防滑木踏板条纹（碰撞仍保持顺滑整块斜坡！）
	var tread_cnt := 22
	mb.begin("warm_wood")
	for ti in range(tread_cnt):
		var tp := a.lerp(b, (float(ti) + 0.5) / float(tread_cnt))
		mb.box(Transform3D(basis, tp + Vector3(0.0, 0.03, 0.0)), Vector3(width - 0.8, 0.05, 0.42), 0.35)


func _emit_glass_pier_span(mb: MeshLib, a: Vector3, b: Vector3, width: float) -> void:
	var seg_vec := b - a
	var seg_len := seg_vec.length()
	if seg_len < 0.1:
		return
	var mid := (a + b) * 0.5
	var fwd := seg_vec / seg_len
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd).normalized()
	var basis := Basis(right, up, -fwd)
	var deck_xf := Transform3D(basis, mid + Vector3(0.0, -0.22, 0.0))
	mb.begin("glass_floor")
	mb.box(deck_xf, Vector3(width - 0.5, 0.36, seg_len + 0.18), 0.35)
	_add_col_box(_body_struct, deck_xf, Vector3(width, 0.44, seg_len + 0.18))
	for s: float in [-1.0, 1.0]:
		var edge: Vector3 = mid + right * (width * 0.5 - 0.16) * s
		mb.begin("white_stone")
		mb.box(Transform3D(basis, edge + Vector3(0.0, -0.22, 0.0)), Vector3(0.32, 0.42, seg_len + 0.18), 0.35)
		var rpos: Vector3 = edge + Vector3(0.0, 0.54, 0.0)
		mb.begin("glass_rail")
		mb.box(Transform3D(basis, rpos), Vector3(0.08, 0.96, seg_len + 0.12), 0.4)
		mb.begin("glow_aqua")
		mb.box(Transform3D(basis, rpos + Vector3(0.0, 0.50, 0.0)), Vector3(0.14, 0.08, seg_len + 0.14), 0.4)
		_add_col_box(_body_rail, Transform3D(basis, rpos), Vector3(0.22, 1.15, seg_len + 0.12))
		mb.begin("white_stone")
		mb.cylinder(Vector3(edge.x, SEABED_Y, edge.z), edge + Vector3(0.0, -0.2, 0.0), 0.28, 8, true)


func _emit_sunrise_gazebo(mb: MeshLib, pos: Vector3) -> void:
	_emit_terrace_pad(mb, pos, Vector2(10.4, 10.4), "glass_floor", "white_stone", SEABED_Y)
	for i in range(6):
		var a := TAU * float(i) / 6.0
		var p := pos + Vector3(cos(a) * 4.2, 0.0, sin(a) * 4.2)
		mb.begin("quartz_trim")
		mb.cylinder(p, p + Vector3(0.0, 4.4, 0.0), 0.22, 8, true)
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, p + Vector3(0.0, 2.2, 0.0)), Vector3(0.55, 4.4, 0.55))
	mb.begin("crystal_dome")
	mb.cylinder(pos + Vector3(0.0, 4.3, 0.0), pos + Vector3(0.0, 5.2, 0.0), 5.0, 12, true)
	mb.begin("glow_gold")
	mb.cylinder(pos + Vector3(0.0, 5.2, 0.0), pos + Vector3(0.0, 6.2, 0.0), 0.42, 8, true)


func _build_scenic_foliage() -> void:
	var palm_pts: Array[Vector3] = [
		# 西正门大广场与主街两侧绿岛
		Vector3(410.0, WEST_GATE_Y, 232.0), Vector3(410.0, WEST_GATE_Y, 288.0),
		Vector3(430.0, WEST_GATE_Y, 232.0), Vector3(430.0, WEST_GATE_Y, 288.0),
		Vector3(496.0, PALACE_Y, 240.0), Vector3(496.0, PALACE_Y, 280.0),
		# 潮汐奇幻庭院
		Vector3(438.0, FANTASY_Y, 130.0), Vector3(510.0, FANTASY_Y, 130.0),
		Vector3(438.0, FANTASY_Y, 200.0), Vector3(514.0, FANTASY_Y, 196.0),
		Vector3(466.0, FANTASY_Y, 118.0), Vector3(506.0, FANTASY_Y, 178.0),
		# 逐浪探险港湾
		Vector3(642.0, HARBOR_Y, 174.0), Vector3(698.0, HARBOR_Y, 168.0),
		Vector3(698.0, HARBOR_Y, 254.0), Vector3(646.0, HARBOR_Y, 294.0),
		Vector3(642.0, HARBOR_Y, 118.0), Vector3(704.0, HARBOR_Y, 124.0),
		# 碧波水晶峡谷
		Vector3(546.0, CANYON_UP_Y, 356.0), Vector3(654.0, CANYON_UP_Y, 356.0),
		Vector3(536.0, CANYON_LOW_Y, 488.0), Vector3(636.0, CANYON_LOW_Y, 488.0),
		Vector3(454.0, AQUARIUM_Y, 360.0), Vector3(454.0, AQUARIUM_Y, 418.0),
		# 云境星辰高地
		Vector3(452.0, HIGHLAND_Y, 74.0), Vector3(622.0, HIGHLAND_Y, 74.0),
		Vector3(506.0, HIGHLAND_Y, 8.0), Vector3(566.0, HIGHLAND_Y, 8.0),
		Vector3(448.0, HIGHLAND_Y, 18.0), Vector3(624.0, HIGHLAND_Y, 18.0),
		# 蔚蓝月牙度假湾（热带棕榈海滩林荫带）
		Vector3(462.0, BAY_Y, 548.0), Vector3(504.0, BAY_Y, 548.0),
		Vector3(556.0, BAY_Y, 548.0), Vector3(612.0, BAY_Y, 548.0),
		Vector3(666.0, BAY_Y, 548.0), Vector3(472.0, SOUTH_GATE_Y, 614.0),
		Vector3(584.0, SOUTH_GATE_Y, 614.0), Vector3(644.0, SOUTH_GATE_Y, 614.0),
		Vector3(452.0, SOUTH_GATE_Y, 602.0), Vector3(688.0, SOUTH_GATE_Y, 608.0),
	]

	var trunk_mmi := MultiMeshInstance3D.new()
	trunk_mmi.name = "HaienPalmTrunks"
	var tmm := MultiMesh.new()
	tmm.transform_format = MultiMesh.TRANSFORM_3D
	var tmesh := CylinderMesh.new()
	tmesh.top_radius = 0.24
	tmesh.bottom_radius = 0.44
	tmesh.height = 6.2
	tmesh.radial_segments = 8
	tmm.mesh = tmesh
	tmm.instance_count = palm_pts.size()
	for i in range(palm_pts.size()):
		var pt := palm_pts[i]
		tmm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pt + Vector3(0.0, 3.0, 0.0)))
		# 树干实体碰撞置 Layer 2（人物绝对无法穿树，相机不剧烈抖动）
		var col_cyl := CylinderShape3D.new()
		col_cyl.radius = 0.44
		col_cyl.height = 6.2
		var cs := CollisionShape3D.new()
		cs.shape = col_cyl
		cs.position = pt + Vector3(0.0, 3.1, 0.0)
		_body_rail.add_child(cs)
	trunk_mmi.multimesh = tmm
	trunk_mmi.material_override = mats["warm_wood"]
	HaienMats.tag_mesh(trunk_mmi, 1050.0, true)
	add_child(trunk_mmi)

	# 立体棕榈叶冠（每棵由 6 片垂弧羽叶组成，替代单一扁平绿盘）
	var crown_mmi := MultiMeshInstance3D.new()
	crown_mmi.name = "HaienPalmCrowns"
	var cmm := MultiMesh.new()
	cmm.transform_format = MultiMesh.TRANSFORM_3D
	var cmesh := BoxMesh.new()
	cmesh.size = Vector3(1.15, 0.16, 3.6)
	cmm.mesh = cmesh
	var fronds_per_tree := 6
	cmm.instance_count = palm_pts.size() * fronds_per_tree
	for i in range(palm_pts.size()):
		var pt := palm_pts[i]
		for fi in range(fronds_per_tree):
			var yaw := TAU * float(fi) / float(fronds_per_tree) + float(i) * 0.35
			var bs := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.34)
			var dir_f := Vector3(sin(yaw), 0.0, cos(yaw))
			var fpos := pt + Vector3(0.0, 6.05, 0.0) + dir_f * 1.45
			cmm.set_instance_transform(i * fronds_per_tree + fi, Transform3D(bs, fpos))
	crown_mmi.multimesh = cmm
	crown_mmi.material_override = mats["leaf_palm"]
	HaienMats.tag_mesh(crown_mmi, 1050.0, false)
	add_child(crown_mmi)

	# 沿大道、护城河岸与花庭的 Yuushya 樱花/繁花灌木簇 + 欧式路灯 + 海滨长椅伞座
	YuushyaKit.spawn_multimesh(self, "medieval_lamp_post", _ramp_lamp_posts, 260.0, false, "HaienLampPosts")
	YuushyaKit.spawn_multimesh(self, "medieval_street_light", _ramp_lamp_heads, 240.0, false, "HaienLampHeads")

	var bloom_xfs: Array[Transform3D] = []
	var sakura_xfs: Array[Transform3D] = []
	var oak_tree_xfs: Array[Transform3D] = []
	var maple_tree_xfs: Array[Transform3D] = []
	var trunk_xfs: Array[Transform3D] = []
	var evergreen_xfs: Array[Transform3D] = []
	var tulip_pink_xfs: Array[Transform3D] = []
	var tulip_orange_xfs: Array[Transform3D] = []
	var vine_xfs: Array[Transform3D] = []

	# 护城河岸樱花/繁花灌木簇
	for i in range(28):
		var a := TAU * float(i) / 28.0
		var fp := Vector3(PALACE_XZ.x + cos(a) * 76.0, PALACE_Y + 0.05, PALACE_XZ.y + sin(a) * 71.0)
		var xf := Transform3D(Basis(Vector3.UP, a).scaled(Vector3(0.95, 0.85, 0.95)), fp)
		if i % 2 == 0:
			bloom_xfs.append(xf)
		else:
			sakura_xfs.append(xf)
	for i in range(18):
		var a := TAU * float(i) / 18.0
		var fp := Vector3(CAROUSEL_XZ.x + cos(a) * 24.0, FANTASY_Y + 0.10, CAROUSEL_XZ.y + sin(a) * 24.0)
		var xf := Transform3D(Basis(Vector3.UP, a * 1.7).scaled(Vector3(0.90, 0.82, 0.90)), fp)
		if i % 2 == 0:
			sakura_xfs.append(xf)
		else:
			bloom_xfs.append(xf)
	for i in range(18):
		var t := float(i) / 17.0
		var fp := Vector3(lerpf(460.0, 668.0, t), BAY_Y + 0.05, 574.0)
		bloom_xfs.append(Transform3D(Basis(Vector3.UP, float(i) * 0.9).scaled(Vector3(0.88, 0.78, 0.88)), fp))

	# 入园前迎宾绿化（外退林冠距路轴 16.5m+，避让西正门全景取景线）
	for gx: float in [332.0, 348.0, 364.0, 380.0, 396.0]:
		for s: float in [-1.0, 1.0]:
			if is_equal_approx(gx, 380.0) and s > 0.0:
				continue
			var tz := 258.0 + s * (16.5 + fposmod(gx * 0.17, 5.0))
			var ty := height_at(gx, tz)
			var sc := 1.45 + fposmod(gx, 3.0) * 0.25
			trunk_xfs.append(Transform3D(Basis(Vector3.UP, gx).scaled(Vector3(1.1, 2.4 * sc, 1.1)), Vector3(gx, ty, tz)))
			oak_tree_xfs.append(Transform3D(Basis(Vector3.UP, gx * 0.5).scaled(Vector3(2.2 * sc, 1.9 * sc, 2.2 * sc)), Vector3(gx, ty + 2.2 * sc, tz)))
			evergreen_xfs.append(Transform3D(Basis(Vector3.UP, gx * 1.3).scaled(Vector3(1.25, 1.15, 1.25)), Vector3(gx + 3.0, ty, tz - s * 2.2)))

	# 西侧高台边缘垂直绿化带 + 树冠天际线 (Fantasy z=118..224 & Aquarium z=336..420)
	for zf: float in [120.0, 140.0, 162.0, 184.0, 204.0, 222.0]:
		var fp := Vector3(419.0, FANTASY_Y, zf)
		trunk_xfs.append(Transform3D(Basis(Vector3.UP, zf).scaled(Vector3(1.2, 2.8, 1.2)), fp))
		sakura_xfs.append(Transform3D(Basis(Vector3.UP, zf * 0.7).scaled(Vector3(2.2, 1.9, 2.2)), fp + Vector3(0.0, 2.4, 0.0)))
		vine_xfs.append(Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3(1.5, 2.4, 1.5)), Vector3(414.8, FANTASY_Y - 1.2, zf + 6.0)))
	for za: float in [340.0, 362.0, 384.0, 412.0]:
		var ap := Vector3(439.0, AQUARIUM_Y, za)
		trunk_xfs.append(Transform3D(Basis(Vector3.UP, za).scaled(Vector3(1.2, 2.6, 1.2)), ap))
		oak_tree_xfs.append(Transform3D(Basis(Vector3.UP, za * 0.9).scaled(Vector3(2.1, 1.8, 2.1)), ap + Vector3(0.0, 2.2, 0.0)))
		tulip_pink_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.1, 1.1, 1.1)), ap + Vector3(2.2, 0.0, 2.4)))

	# 高地日晷周边 & 港湾海员集市景观乔木
	for gp: Vector3 in [
		Vector3(506.0, HIGHLAND_Y, 54.0), Vector3(546.0, HIGHLAND_Y, 74.0),
		Vector3(496.0, HIGHLAND_Y, 88.0), Vector3(558.0, HIGHLAND_Y, 30.0),
		Vector3(648.0, HARBOR_Y, 152.0), Vector3(692.0, HARBOR_Y, 154.0),
		Vector3(650.0, HARBOR_Y, 200.0), Vector3(692.0, HARBOR_Y, 224.0),
		Vector3(504.0, CANYON_LOW_Y, 456.0), Vector3(624.0, CANYON_LOW_Y, 456.0),
	]:
		trunk_xfs.append(Transform3D(Basis(Vector3.UP, gp.x).scaled(Vector3(1.15, 2.6, 1.15)), gp))
		maple_tree_xfs.append(Transform3D(Basis(Vector3.UP, gp.z).scaled(Vector3(2.1, 1.85, 2.1)), gp + Vector3(0.0, 2.2, 0.0)))
		evergreen_xfs.append(Transform3D(Basis(Vector3.UP, gp.x * 0.3).scaled(Vector3(1.2, 1.1, 1.2)), gp + Vector3(2.0, 0.0, -1.6)))
		tulip_orange_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.1, 1.1, 1.1)), gp + Vector3(-1.8, 0.0, 1.8)))

	YuushyaKit.spawn_multimesh(self, "oak_blooming", bloom_xfs, 360.0, false, "HaienBloomingShrubs")
	YuushyaKit.spawn_multimesh(self, "sakura_cluster", sakura_xfs, 380.0, false, "HaienSakuraShrubs")
	YuushyaKit.spawn_multimesh(self, "oak_leaves_full", oak_tree_xfs, 420.0, false, "HaienOakCanopies")
	YuushyaKit.spawn_multimesh(self, "maple_leaves_medium", maple_tree_xfs, 380.0, false, "HaienMapleCanopies")
	YuushyaKit.spawn_multimesh(self, "tree_trunk_0", trunk_xfs, 380.0, false, "HaienTreeTrunks")
	YuushyaKit.spawn_multimesh(self, "bush_evergreen", evergreen_xfs, 260.0, false, "HaienEvergreenBushes")
	YuushyaKit.spawn_multimesh(self, "tulip_pink", tulip_pink_xfs, 180.0, false, "HaienPinkTulips")
	YuushyaKit.spawn_multimesh(self, "tulip_orange", tulip_orange_xfs, 180.0, false, "HaienOrangeTulips")
	YuushyaKit.spawn_multimesh(self, "wall_vine_large", vine_xfs, 240.0, false, "HaienWallVines")

	# 度假湾海滨长椅、遮阳伞、指示牌与垃圾桶
	var bay_benches: Array[Transform3D] = []
	var bay_bins: Array[Transform3D] = []
	var bay_signs: Array[Transform3D] = []
	for bi in range(6):
		var bx := lerpf(472.0, 660.0, float(bi) / 5.0)
		bay_benches.append(Transform3D(Basis(Vector3.UP, 0.0).scaled(Vector3(1.30, 1.20, 1.30)), Vector3(bx, BAY_Y, 558.5)))
		if bi % 2 == 0:
			bay_bins.append(Transform3D(Basis.IDENTITY, Vector3(bx + 1.6, BAY_Y, 558.5)))
	bay_signs.append(Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3(1.3, 1.3, 1.3)), Vector3(421.0, WEST_GATE_Y, 250.5)))
	bay_signs.append(Transform3D(Basis(Vector3.UP, 0.0).scaled(Vector3(1.3, 1.3, 1.3)), Vector3(522.0, SOUTH_GATE_Y, 631.5)))
	YuushyaKit.spawn_multimesh(self, "bench_wood", bay_benches, 360.0, false, "HaienBayBenches")
	YuushyaKit.spawn_multimesh(self, "dustbin", bay_bins, 300.0, false, "HaienBayDustbins")
	YuushyaKit.spawn_multimesh(self, "sign_street", bay_signs, 360.0, false, "HaienParkSigns")


func _queue_cell_foliage(node: Node) -> void:
	if not node is MultiMeshInstance3D or String(node.name).begins_with("Haien"):
		return
	var ancestor := node.get_parent()
	while ancestor != null and ancestor != layer.world:
		var ancestor_name := String(ancestor.name)
		if ancestor_name.begins_with("Cell_") or ancestor_name.begins_with("Far_"):
			if layer.world.is_ancestor_of(ancestor):
				_pending_foliage.append(weakref(node))
			return
		ancestor = ancestor.get_parent()


func _drain_cell_foliage(deadline_usec: int) -> void:
	while not _pending_foliage.is_empty():
		var ref: WeakRef = _pending_foliage.pop_back()
		var mmi := ref.get_ref() as MultiMeshInstance3D
		if is_instance_valid(mmi) and mmi.is_inside_tree():
			if mmi.multimesh == null or mmi.multimesh.instance_count <= 0:
				_unready_foliage.append(ref)
			else:
				_clear_cell_foliage(mmi)
		if deadline_usec > 0 and Time.get_ticks_usec() >= deadline_usec:
			break


func _clear_cell_foliage(mmi: MultiMeshInstance3D) -> void:
	var mm := mmi.multimesh
	var buf := SiteClear.get_valid_buffer(mm, true)
	if buf.is_empty():
		return
	var stride := SiteClear.instance_stride(mm)
	var changed := false
	var world_transform := mmi.global_transform
	for idx in range(mm.instance_count):
		var off := idx * stride
		var origin := Vector3(buf[off + 3], buf[off + 7], buf[off + 11])
		var wp := world_transform * origin
		var in_park := wp.x >= PARK_CLEAR_MIN.x and wp.x <= PARK_CLEAR_MAX.x and wp.z >= PARK_CLEAR_MIN.y and wp.z <= PARK_CLEAR_MAX.y
		var in_avenue := false
		if not in_park and wp.x >= 292.0 and wp.x <= 418.0 and wp.z >= 242.0 and wp.z <= 274.0:
			var p2 := Vector2(wp.x, wp.z)
			for ai in range(AVENUE_CLEAR_CORRIDOR.size() - 1):
				var seg_pt := Geometry2D.get_closest_point_to_segment(p2, AVENUE_CLEAR_CORRIDOR[ai], AVENUE_CLEAR_CORRIDOR[ai + 1])
				if seg_pt.distance_to(p2) <= 7.2:
					in_avenue = true
					break
		if in_park or in_avenue:
			SiteClear.write_buffer_transform(buf, off, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), origin))
			changed = true
	if changed:
		SiteClear.set_instance_buffer(mm, buf)


func _add_route_seg(a: Vector3, b: Vector3) -> void:
	_route_segments.append({"a": a, "b": b})


func _sample_line(a: Vector3, b: Vector3, steps: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in range(steps + 1):
		out.append(a.lerp(b, float(i) / float(steps)))
	return out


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
