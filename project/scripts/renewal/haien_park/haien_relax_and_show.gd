extends Node3D
## 海恩院 v15 蔚蓝月牙度假湾慢生活互动 + 10 枚游园护照持久化 + 三配色「海月水舞星光烟花大秀」：
## - 6 座月牙南湾沙滩观海躺椅（无遮挡 360° 海风冥想视角）
## - 3 座东海玻璃观海栈桥悬海秋千（摆荡听潮）
## - 16 阶贝壳风铃海风钢琴步道（踩踏奏鸣）
## - 10 枚游园印章护照持久化（user://save/renewal_v1/haien_park.json，向下兼容 v14）
## - 环绕 118m 巨城西前庭与星汐护城河的 GPU MultiMesh 水舞喷泉与三主题高空烟花秀

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const HaienMats = preload("res://scripts/renewal/haien_park/haien_materials.gd")
const HaienTerrain = preload("res://scripts/renewal/haien_park/haien_terrain_and_paths.gd")
const YuushyaKit = preload("res://scripts/renewal/yuushya_prop_kit.gd")

const SAVE_DIR := "user://save/renewal_v1"
const SAVE_PATH := "user://save/renewal_v1/haien_park.json"
const STAMP_KEYS := [
	"coaster", "flume", "monorail", "carousel", "pirate", "swing", "drop",
	"castle_maze", "castle_organ", "aquarium",
]
const STAMP_NAMES := {
	"coaster": "逐浪飞驰过山车",
	"flume": "碧波激流漂流",
	"monorail": "云帆环梦单轨",
	"carousel": "海月双层木马宫",
	"pirate": "乘风帆影海盗船",
	"swing": "云端听风飞椅",
	"drop": "汐光云梯跳楼塔",
	"castle_maze": "2F水晶镜光迷宫",
	"castle_organ": "3F潮汐管风琴厅",
	"aquarium": "深蓝潮汐水族廊",
	"planetarium": "星海天象穹顶剧场",
}

const FW_PALETTES := [
	[Color(0.42, 0.92, 1.0), Color(0.76, 0.98, 1.0), Color(1.0, 0.92, 0.62), Color(0.55, 0.72, 1.0)], # 0: 蔚蓝星海
	[Color(1.0, 0.88, 0.36), Color(1.0, 0.96, 0.78), Color(1.0, 0.68, 0.28), Color(0.92, 0.76, 1.0)], # 1: 鎏金梦境
	[Color(1.0, 0.46, 0.56), Color(1.0, 0.78, 0.52), Color(0.72, 0.92, 1.0), Color(1.0, 0.94, 0.84)], # 2: 珊瑚晚霞
	[Color(1.0, 0.48, 0.62), Color(0.45, 0.96, 1.0), Color(1.0, 0.88, 0.42), Color(0.78, 0.62, 1.0)], # 3: 全彩盛典
]
const FW_MAX_INSTANCES := 1600
const FW_MAX_SPARKS := 420
const FOUNTAIN_ARC_COUNT := 128
const FW_LAUNCH_SITES := [
	Vector3(522.0, 30.0, 224.0), # 西北前庭翼
	Vector3(522.0, 30.0, 296.0), # 西南前庭翼
	Vector3(540.0, 30.0, 204.0), # 北侧护城河外岸
	Vector3(540.0, 30.0, 316.0), # 南侧护城河外岸
	Vector3(602.0, 30.0, 260.0), # 东侧背塔主阵地
]

var layer: Node
var mats_helper: RefCounted
var audio: Node
var ride_helper: Node
var mats: Dictionary = {}

var _loungers: Array[Dictionary] = []
var _bench_seats: Array[Dictionary] = []
var _lounge_seats: Array[Dictionary] = []
var _shop_pois: Array[Dictionary] = []
var _pois: Dictionary = {}
var _swings: Array[Dictionary] = []
var _piano_tiles: Array[Dictionary] = []
var _podium_pos := Vector3(506.0, 27.5, 248.0)
var _gate_fw_podium_pos := Vector3(423.8, 8.6, 272.5)
var _visitors: Array[Dictionary] = []
var _body_struct: StaticBody3D
var _body_rail: StaticBody3D
var _drink_idx := 0
var _music_idx := 0
var _photo_idx := 0
var _keepsakes: Array[String] = []
var _visited_shops: Array[String] = []
var _toast_txt := ""
var _toast_t := 0.0

var _stamps: Dictionary = {}
var _passport_issued := false
var _last_piano_idx := -1

# 水舞微泉弧与多阶段高空烟花秀
var _fountain_mmi: MultiMeshInstance3D
var _fountain_base := Vector3(504.0, 27.5, 260.0)
var _fw_mmi: MultiMeshInstance3D
var _fw_flash_mmi: MultiMeshInstance3D
var _fw_lights: Array[OmniLight3D] = []
var _fw_flash_cores: Array[Dictionary] = []
var _fw_rockets: Array[Dictionary] = []
var _fw_particles: Array[Dictionary] = []
var _fw_show_timer := 0.0
var _fw_volley_timer := 0.0
var _fw_volley_seq := 0
var _fw_theme_idx := 0
var _fw_auto_night := false

var _active_relax_mode := ""
var _active_relax_idx := -1
var _e_was_down := false
var _prompt_text := ""
var _time := 0.0
var _relax_build_step: int = 0
var _relax_heights: Dictionary = {}
var _visitor_idx: int = 0
var _visitor_routes_cache: Array = []
var _limb_mesh_cache: Dictionary = {}


func step_build(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, p_ride_helper: Node, heights: Dictionary) -> bool:
	if _relax_build_step >= 4:
		return true
	if _relax_build_step == 0:
		layer = owner_layer
		mats_helper = p_mats_helper
		audio = p_audio
		ride_helper = p_ride_helper
		_relax_heights = heights
		mats = mats_helper.build_all()

		_body_struct = StaticBody3D.new()
		_body_struct.name = "HaienRelaxStruct"
		_body_struct.collision_layer = 1
		_body_struct.collision_mask = 0
		add_child(_body_struct)

		_body_rail = StaticBody3D.new()
		_body_rail.name = "HaienRelaxCameraSafe"
		_body_rail.collision_layer = 2
		_body_rail.collision_mask = 0
		add_child(_body_rail)

		var py := float(heights.get("palace", 27.5))
		var wg_y := float(heights.get("west_gate", HaienTerrain.WEST_GATE_Y))
		_podium_pos = Vector3(506.0, py, 248.0)
		_gate_fw_podium_pos = Vector3(423.8, wg_y, 272.5)
		_fountain_base = Vector3(504.0, py, 260.0)

		_load_stamps()
		_build_loungers_and_swings(float(heights.get("south_gate", 3.8)), float(heights.get("bay", 4.2)))
		_build_piano_walk(float(heights.get("bay", 4.2)))
		_relax_build_step = 1
		return false
	if _relax_build_step == 1:
		_build_benches_and_campfire_mesh(_relax_heights)
		_visitor_routes_cache = _get_visitor_routes(_relax_heights)
		_visitor_idx = 0
		_relax_build_step = 2
		return false
	if _relax_build_step == 2:
		var end_i := mini(_visitor_idx + 5, _visitor_routes_cache.size())
		while _visitor_idx < end_i:
			_spawn_single_visitor(_visitor_idx, _visitor_routes_cache[_visitor_idx] as Array)
			_visitor_idx += 1
		if _visitor_idx >= _visitor_routes_cache.size():
			_visitor_routes_cache.clear()
			_relax_build_step = 3
		return false
	if _relax_build_step == 3:
		var py2 := float(_relax_heights.get("palace", 27.5))
		_build_fountain_and_fireworks(py2)
		set_process(true)
		_relax_build_step = 4
		return true
	return true


func setup(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, p_ride_helper: Node, heights: Dictionary) -> void:
	layer = owner_layer
	mats_helper = p_mats_helper
	audio = p_audio
	ride_helper = p_ride_helper
	mats = mats_helper.build_all()

	_body_struct = StaticBody3D.new()
	_body_struct.name = "HaienRelaxStruct"
	_body_struct.collision_layer = 1
	_body_struct.collision_mask = 0
	add_child(_body_struct)

	_body_rail = StaticBody3D.new()
	_body_rail.name = "HaienRelaxCameraSafe"
	_body_rail.collision_layer = 2
	_body_rail.collision_mask = 0
	add_child(_body_rail)

	var py := float(heights.get("palace", 27.5))
	var wg_y := float(heights.get("west_gate", HaienTerrain.WEST_GATE_Y))
	_podium_pos = Vector3(506.0, py, 248.0)
	_gate_fw_podium_pos = Vector3(423.8, wg_y, 272.5)
	_fountain_base = Vector3(504.0, py, 260.0)

	_load_stamps()
	_build_loungers_and_swings(float(heights.get("south_gate", 3.8)), float(heights.get("bay", 4.2)))
	_build_piano_walk(float(heights.get("bay", 4.2)))
	_build_benches_campfire_and_visitors(heights)
	_build_fountain_and_fireworks(py)
	set_process(true)


func register_venue_interactions(lounge_seats: Array[Dictionary], pois: Dictionary, shop_pois: Array[Dictionary] = []) -> void:
	_lounge_seats = lounge_seats
	_pois = pois
	_shop_pois = shop_pois


func qa_sit_lounge_seat(idx: int = 4) -> bool:
	if idx < 0 or idx >= _lounge_seats.size() or ride_helper == null or ride_helper.is_riding():
		return false
	_enter_lounge_seat(idx)
	return true


func get_prompt_text() -> String:
	if _toast_t > 0.0 and not _toast_txt.is_empty():
		return _toast_txt
	return _prompt_text


func get_piano_tile_pos(idx: int) -> Vector3:
	if idx >= 0 and idx < _piano_tiles.size():
		return _piano_tiles[idx]["pos"]
	return Vector3(556.0, 4.2, 594.0)


func get_stamp_summary() -> Dictionary:
	var got := 0
	for k in STAMP_KEYS:
		if bool(_stamps.get(k, false)):
			got += 1
	return {
		"count": got,
		"done": got,
		"total": STAMP_KEYS.size(),
		"stamps": _stamps.duplicate(true),
		"passport_issued": _passport_issued,
		"keepsakes": _keepsakes.duplicate(),
		"visited_shops": _visited_shops.duplicate(),
	}


func get_keepsake_summary() -> Dictionary:
	return {
		"keepsakes": _keepsakes.duplicate(),
		"keepsake_count": _keepsakes.size(),
		"visited_shops": _visited_shops.duplicate(),
		"visited_shop_count": _visited_shops.size(),
	}


func draw_gachapon_keepsake(shop_id: String = "") -> String:
	const POOL := [
		"星海白鲸水晶挂件",
		"海恩巨城鎏金徽章",
		"月牙湾琉璃漂流瓶",
		"潮汐贝壳风铃书签",
		"云帆单轨车票纪念卡",
		"珊瑚糖霜迷你雪糕挂饰",
		"天象仪蓝金罗盘徽章",
		"海盐海鸥毛绒迷你挂包",
	]
	if not shop_id.is_empty() and not _visited_shops.has(shop_id):
		_visited_shops.append(shop_id)
	for candidate in POOL:
		if not _keepsakes.has(candidate):
			_keepsakes.append(candidate)
			_save_stamps()
			if audio != null:
				audio.play_fanfare()
			return candidate
	var pick: String = POOL[(_keepsakes.size() + _drink_idx) % POOL.size()]
	_save_stamps()
	if audio != null:
		audio.play_chime(10)
	return pick


func is_fireworks_active() -> bool:
	return _fw_show_timer > 0.0 or _fw_auto_night


func mark_passport_issued(_gate_id: String = "") -> void:
	_passport_issued = true
	_save_stamps()


func mark_stamp(key: String) -> void:
	var norm_key := key
	if key == "planetarium" and not bool(_stamps.get("aquarium", false)):
		norm_key = "aquarium"
	if not STAMP_KEYS.has(norm_key) and not STAMP_NAMES.has(key):
		return
	if not bool(_stamps.get(norm_key, false)):
		_stamps[norm_key] = true
		_save_stamps()
		var cnt := int(get_stamp_summary()["count"])
		if cnt == STAMP_KEYS.size():
			if audio != null:
				audio.play_fanfare()
			trigger_fireworks(_fw_theme_idx)


func trigger_fireworks(theme_idx: int = -1) -> void:
	if theme_idx >= 0 and theme_idx < FW_PALETTES.size():
		_fw_theme_idx = theme_idx
	_fw_show_timer = 30.0
	_fw_volley_timer = 0.75
	_fw_volley_seq = 0
	if audio != null:
		if audio.has_method("play_firework_burst"):
			audio.call("play_firework_burst")
		else:
			audio.play_fanfare()
	# 即时两翼迎宾礼花 + 3 枚拖尾火箭升空，确保按 [E] 立刻呈现立体炸裂与升空节奏
	_spawn_firework_burst(Vector3(532.0, 86.0, 226.0), "chrysanthemum")
	_spawn_firework_burst(Vector3(532.0, 92.0, 294.0), "saturn_ring")
	_launch_firework_rocket(FW_LAUNCH_SITES[0], 116.0, "willow")
	_launch_firework_rocket(FW_LAUNCH_SITES[1], 124.0, "heart")
	_launch_firework_rocket(FW_LAUNCH_SITES[4], 136.0, "crossette")


func stop_fireworks() -> void:
	_fw_show_timer = 0.0
	_fw_volley_timer = 0.0
	_fw_auto_night = false
	_fw_rockets.clear()
	_fw_particles.clear()
	_fw_flash_cores.clear()
	var zxf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -900, 0))
	if _fw_mmi != null and _fw_mmi.multimesh != null:
		for i in range(_fw_mmi.multimesh.instance_count):
			_fw_mmi.multimesh.set_instance_transform(i, zxf)
	if _fw_flash_mmi != null and _fw_flash_mmi.multimesh != null:
		for i in range(_fw_flash_mmi.multimesh.instance_count):
			_fw_flash_mmi.multimesh.set_instance_transform(i, zxf)
	if _fountain_mmi != null and _fountain_mmi.multimesh != null:
		for i in range(_fountain_mmi.multimesh.instance_count):
			_fountain_mmi.multimesh.set_instance_transform(i, zxf)
	for fl in _fw_lights:
		if is_instance_valid(fl):
			fl.light_energy = 0.0


func set_night_factor(night_f: float) -> void:
	_fw_auto_night = night_f >= 0.55


func qa_sit_lounger(idx: int = 0) -> bool:
	if idx < 0 or idx >= _loungers.size() or ride_helper == null or ride_helper.is_riding():
		return false
	_enter_lounger(idx)
	return true


func qa_dismount_relax() -> void:
	if not _active_relax_mode.is_empty() and ride_helper != null:
		_active_relax_mode = ""
		_active_relax_idx = -1
		ride_helper.dismount()


func _build_loungers_and_swings(sand_y: float, bay_y: float) -> void:
	var mb := MeshLib.new()

	# 6 座月牙南湾沙滩观海躺椅（面朝浩瀚南湾大海 + Yuushya 成组遮阳伞/木茶几/海滨绿丛）
	var pole_xfs: Array[Transform3D] = []
	var umb_b_xfs: Array[Transform3D] = []
	var umb_o_xfs: Array[Transform3D] = []
	var bush_xfs: Array[Transform3D] = []
	for i in range(6):
		var lx := 464.0 + float(i) * 8.4
		var p := Vector3(lx, sand_y, 602.0)
		mb.begin("sand_timber")
		mb.box(Transform3D(Basis.IDENTITY, p + Vector3(0, 0.35, 0)), Vector3(1.15, 0.25, 2.3), 0.35)
		mb.begin("cloth_sail")
		mb.box(Transform3D(Basis(Vector3.RIGHT, -0.45), p + Vector3(0, 0.72, -0.82)), Vector3(1.1, 0.2, 0.95), 0.35)
		mb.begin("warm_wood")
		mb.cylinder(p + Vector3(-0.95, 0, -0.2), p + Vector3(-0.95, 0.48, -0.2), 0.34, 8, true)
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.45, 0)), Vector3(1.22, 0.85, 2.35))
		_add_col_cyl(_body_rail, p + Vector3(1.4, 1.4, -0.4), 0.18, 2.8)
		pole_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 1.8, 1.2)), p + Vector3(1.4, 0.0, -0.4)))
		var umb_xf := Transform3D(Basis(Vector3.UP, float(i) * 0.4).scaled(Vector3(1.15, 1.15, 1.15)), p + Vector3(1.4, 2.35, -0.4))
		if i % 2 == 0:
			umb_b_xfs.append(umb_xf)
		else:
			umb_o_xfs.append(umb_xf)
		if i % 2 == 0:
			bush_xfs.append(Transform3D(Basis(Vector3.UP, float(i)).scaled(Vector3(1.1, 0.9, 1.1)), p + Vector3(3.4, 0.0, -2.6)))
		_loungers.append({"pos": p + Vector3(0, 0.75, 0), "exit": p + Vector3(0, 0.3, -2.4), "look_dir": Vector3(0.0, 0.0, 1.0)})
	YuushyaKit.spawn_multimesh(self, "umbrella_pole", pole_xfs, 360.0, false, "HaienBeachUmbPoles")
	YuushyaKit.spawn_multimesh(self, "umbrella_blue", umb_b_xfs, 360.0, false, "HaienBeachUmbBlue")
	YuushyaKit.spawn_multimesh(self, "umbrella_orange", umb_o_xfs, 360.0, false, "HaienBeachUmbOrange")
	YuushyaKit.spawn_multimesh(self, "bush_evergreen", bush_xfs, 320.0, false, "HaienBeachDuneBushes")

	# 3 座东海玻璃观海栈桥悬海秋千（位于探海玻璃栈桥东侧）
	for i in range(3):
		var sx := 684.0 + float(i) * 12.0
		var sz := lerpf(589.5, 592.5, float(i) / 2.0)
		var sp := Vector3(sx, bay_y, sz)
		mb.begin("steel_white")
		mb.cylinder(sp + Vector3(-1.6, 0, 0), sp + Vector3(-1.6, 3.6, 0), 0.12, 6, true)
		mb.cylinder(sp + Vector3(1.6, 0, 0), sp + Vector3(1.6, 3.6, 0), 0.12, 6, true)
		_add_col_cyl(_body_rail, sp + Vector3(-1.6, 1.8, 0), 0.22, 3.6)
		_add_col_cyl(_body_rail, sp + Vector3(1.6, 1.8, 0), 0.22, 3.6)
		mb.begin("gold_brass")
		mb.beam(sp + Vector3(-1.7, 3.6, 0), sp + Vector3(1.7, 3.6, 0), 0.18)
		var pivot := Node3D.new()
		pivot.name = "SeaSwing_%d" % i
		pivot.position = sp + Vector3(0, 3.55, 0)
		var sb := MeshLib.new()
		sb.begin("gold_brass")
		sb.cylinder(Vector3(-0.75, 0, 0), Vector3(-0.75, -2.55, 0), 0.04, 5, true)
		sb.cylinder(Vector3(0.75, 0, 0), Vector3(0.75, -2.55, 0), 0.04, 5, true)
		sb.begin("wood_deck")
		sb.box(Transform3D(Basis.IDENTITY, Vector3(0, -2.6, 0)), Vector3(1.7, 0.14, 0.7), 0.35)
		var sm := sb.build(mats)
		if sm != null:
			var smi := MeshInstance3D.new()
			smi.mesh = sm
			HaienMats.tag_mesh(smi, 800.0, false)
			pivot.add_child(smi)
		add_child(pivot)
		_swings.append({"pivot": pivot, "base": sp, "exit": sp + Vector3(0, 0.35, -2.2)})

	# 城堡西前庭 & 西正门迎宾烟花总台控制柱
	for fw_p: Vector3 in [_podium_pos, _gate_fw_podium_pos]:
		mb.begin("sea_tile")
		mb.cylinder(fw_p, fw_p + Vector3(0, 1.3, 0), 1.05, 10, true)
		mb.begin("glow_gold")
		mb.box(Transform3D(Basis.IDENTITY, fw_p + Vector3(0, 1.68, 0)), Vector3(0.85, 0.65, 0.85), 0.35)
		_add_col_cyl(_body_rail, fw_p + Vector3(0, 0.9, 0), 1.08, 1.8)

	var mesh := mb.build(mats)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "HaienRelaxFurnitureMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1050.0, true)
		add_child(mi)

	_add_label(Vector3(485.0, sand_y + 3.6, 602.0), "✦ 蔚蓝月牙湾 · 沙滩躺椅观海 ✦\n[E 躺下 360° 听海冥想]")
	_add_label(Vector3(696.0, bay_y + 4.4, 591.0), "✦ 东海玻璃栈桥 · 悬海秋千 ✦\n[E 坐上观浪秋千]")
	_add_label(_podium_pos + Vector3(0, 2.9, 0), "✦ 海月星光烟花总台 ✦\n[1/2/3/4 切主题 · E 点亮盛典礼花秀]")
	_add_label(_gate_fw_podium_pos + Vector3(0, 2.9, 0), "✦ 西正门迎宾烟花控制台 ✦\n[1/2/3/4 切主题 · E 点亮盛典礼花秀]")


func _build_piano_walk(bay_y: float) -> void:
	# 16 阶贝壳风铃海风钢琴步道（青板石+象牙镶边底框 + 黑白钢琴琴键阶）
	var mb := MeshLib.new()
	mb.begin("plaza_slate")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(593.5, bay_y + 0.02, 594.0)), Vector3(82.0, 0.06, 5.2), 0.35)
	mb.begin("quartz_trim")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(593.5, bay_y + 0.04, 591.4)), Vector3(82.0, 0.10, 0.35), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(593.5, bay_y + 0.04, 596.6)), Vector3(82.0, 0.10, 0.35), 0.35)
	for i in range(16):
		var tx := 556.0 + float(i) * 5.0
		var pos := Vector3(tx, bay_y, 594.0)
		mb.begin("glow_aqua" if i % 2 == 0 else "castle_marble")
		mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.08, 0)), Vector3(4.2, 0.16, 4.0), 0.35)
		_piano_tiles.append({"pos": pos, "note": i})
	var pm := mb.build(mats)
	if pm != null:
		var pmi := MeshInstance3D.new()
		pmi.name = "HaienShellPianoWalk"
		pmi.mesh = pm
		HaienMats.tag_mesh(pmi, 950.0, false)
		add_child(pmi)
	_add_label(Vector3(594.0, bay_y + 3.0, 594.0), "✦ 贝壳海风钢琴步道 ✦")


func _build_fountain_and_fireworks(_palace_y: float) -> void:
	var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -900, 0))

	# 1. 抛物线细水花弧（彻底替换旧版 17m 粗圆柱“海柱”，仅在护城河水面呈轻盈弧形散落水珠，最大高度 <= 4.5m）
	_fountain_mmi = MultiMeshInstance3D.new()
	_fountain_mmi.name = "HaienFountainJets"
	var fmm := MultiMesh.new()
	fmm.transform_format = MultiMesh.TRANSFORM_3D
	fmm.use_colors = true
	var drop_mesh := SphereMesh.new()
	drop_mesh.radius = 0.20
	drop_mesh.height = 0.40
	drop_mesh.radial_segments = 6
	drop_mesh.rings = 4
	fmm.mesh = drop_mesh
	fmm.instance_count = FOUNTAIN_ARC_COUNT
	for i in range(FOUNTAIN_ARC_COUNT):
		fmm.set_instance_transform(i, hidden_xf)
		fmm.set_instance_color(i, Color(0.58, 0.92, 1.0, 0.72))
	_fountain_mmi.multimesh = fmm
	var drop_mat := StandardMaterial3D.new()
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.vertex_color_use_as_albedo = true
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	drop_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_fountain_mmi.material_override = drop_mat
	HaienMats.tag_mesh(_fountain_mmi, 1400.0, false)
	add_child(_fountain_mmi)

	# 2. 1600 实例加色自发光拉丝流光礼花粒（主星火 + 4 段渐变拖尾残影）
	_fw_mmi = MultiMeshInstance3D.new()
	_fw_mmi.name = "HaienFireworksMMI"
	var fwmm := MultiMesh.new()
	fwmm.transform_format = MultiMesh.TRANSFORM_3D
	fwmm.use_colors = true
	var streak_mesh := BoxMesh.new()
	streak_mesh.size = Vector3(0.20, 0.20, 1.35)
	fwmm.mesh = streak_mesh
	fwmm.instance_count = FW_MAX_INSTANCES
	for i in range(FW_MAX_INSTANCES):
		fwmm.set_instance_transform(i, hidden_xf)
		fwmm.set_instance_color(i, Color(0.5, 0.9, 1.0, 0.0))
	_fw_mmi.multimesh = fwmm
	var fw_mat := StandardMaterial3D.new()
	fw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fw_mat.vertex_color_use_as_albedo = true
	fw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fw_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fw_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_fw_mmi.material_override = fw_mat
	HaienMats.tag_mesh(_fw_mmi, 2400.0, false)
	add_child(_fw_mmi)

	# 3. 爆心瞬闪膨胀球层（增强空爆亮度脉冲）
	_fw_flash_mmi = MultiMeshInstance3D.new()
	_fw_flash_mmi.name = "HaienFireworkFlashMMI"
	var flmm := MultiMesh.new()
	flmm.transform_format = MultiMesh.TRANSFORM_3D
	flmm.use_colors = true
	var fl_mesh := SphereMesh.new()
	fl_mesh.radius = 1.0
	fl_mesh.height = 2.0
	fl_mesh.radial_segments = 8
	fl_mesh.rings = 5
	flmm.mesh = fl_mesh
	flmm.instance_count = 24
	for i in range(24):
		flmm.set_instance_transform(i, hidden_xf)
		flmm.set_instance_color(i, Color(1.0, 0.95, 0.82, 0.0))
	_fw_flash_mmi.multimesh = flmm
	_fw_flash_mmi.material_override = fw_mat
	HaienMats.tag_mesh(_fw_flash_mmi, 2400.0, false)
	add_child(_fw_flash_mmi)

	# 4. 2 枚高空照亮光源（无阴影，炸裂瞬间照亮城堡尖塔轮廓）
	for li in range(2):
		var ol := OmniLight3D.new()
		ol.name = "HaienFireworkLight_%d" % li
		ol.light_energy = 0.0
		ol.omni_range = 160.0
		ol.shadow_enabled = false
		ol.position = Vector3(550.0, 105.0, 260.0)
		add_child(ol)
		_fw_lights.append(ol)


func _launch_firework_rocket(site: Vector3, target_h: float, pattern: String) -> void:
	var pal: Array = FW_PALETTES[_fw_theme_idx % FW_PALETTES.size()]
	var col: Color = pal[randi() % pal.size()]
	var flight_t := clampf((target_h - site.y) / 56.0, 0.85, 1.55)
	var drift := Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0))
	var vy := (target_h - site.y) / flight_t + 0.5 * 14.0 * flight_t
	_fw_rockets.append({
		"pos": site + Vector3(0.0, 1.2, 0.0),
		"prev_pos": site + Vector3(0.0, 1.2, 0.0),
		"vel": Vector3(drift.x / flight_t, vy, drift.z / flight_t),
		"fuse": flight_t,
		"pattern": pattern,
		"col": col,
		"trail_acc": 0.0,
	})
	if audio != null and audio.has_method("play_firework_launch"):
		audio.call("play_firework_launch")


func _spawn_firework_burst(origin: Vector3, pattern: String = "chrysanthemum") -> void:
	var pal: Array = FW_PALETTES[_fw_theme_idx % FW_PALETTES.size()]
	var c_primary: Color = pal[randi() % pal.size()]
	var c_secondary: Color = pal[(randi() + 1) % pal.size()]
	if c_secondary.is_equal_approx(c_primary) and pal.size() > 1:
		c_secondary = pal[1]
	var golden_willow := Color(1.0, 0.84, 0.38)

	# 爆心闪光与照亮脉冲
	_fw_flash_cores.append({
		"pos": origin,
		"life": 0.28,
		"max_life": 0.28,
		"radius": 6.5 if pattern == "heart" else 8.0,
		"col": c_primary.lerp(Color.WHITE, 0.55),
	})
	while _fw_flash_cores.size() > 24:
		_fw_flash_cores.pop_front()
	if not _fw_lights.is_empty():
		var ol := _fw_lights[_fw_volley_seq % _fw_lights.size()]
		if is_instance_valid(ol):
			ol.global_position = origin
			ol.light_color = c_primary
			ol.light_energy = 7.5

	match pattern:
		"willow":
			var cnt := 68
			for i in range(cnt):
				var dir := _fib_sphere_dir(i, cnt, 0.08)
				var spd := randf_range(21.0, 29.0)
				_push_fw_spark(origin, dir * spd, randf_range(2.4, 3.2), golden_willow, 1.15, 0.85, 4.6, false, false)
			for ci in range(18):
				var dir_c := _fib_sphere_dir(ci, 18, 0.12)
				_push_fw_spark(origin, dir_c * randf_range(9.0, 14.0), 1.3, c_secondary, 1.35, 0.9, 6.5, false, false)
		"saturn_ring":
			var ring_n := Basis(Vector3(randf_range(-0.35, 0.35), 1.0, randf_range(-0.35, 0.35)).normalized(), randf() * TAU)
			var tilt := Basis(Vector3.RIGHT, randf_range(0.32, 0.68)) * Basis(Vector3.FORWARD, randf_range(-0.42, 0.42))
			var ring_cnt := 44
			for i in range(ring_cnt):
				var a := TAU * float(i) / float(ring_cnt)
				var local_d := Vector3(cos(a), 0.0, sin(a))
				var dir := (tilt * local_d).normalized()
				_push_fw_spark(origin, dir * randf_range(26.0, 30.0), randf_range(1.6, 2.1), c_primary, 1.25, 0.95, 6.2, false, false)
			var core_cnt := 28
			for i in range(core_cnt):
				var d2 := _fib_sphere_dir(i, core_cnt, 0.08)
				_push_fw_spark(origin, d2 * randf_range(12.0, 17.5), randf_range(1.4, 1.8), c_secondary, 1.45, 1.0, 6.8, false, false)
		"heart":
			# 心形朝向 -X（正对西正门与迎宾主街仰望视角）
			var h_cnt := 56
			var rot_y := randf_range(-0.22, 0.22)
			var hb := Basis(Vector3.UP, rot_y)
			for i in range(h_cnt):
				var t := TAU * float(i) / float(h_cnt)
				var hx := 16.0 * pow(sin(t), 3.0)
				var hy := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
				var v := hb * Vector3(randf_range(-1.6, 1.6), hy * 1.45, hx * 1.45)
				_push_fw_spark(origin, v, randf_range(1.8, 2.3), Color(1.0, 0.45, 0.62) if i % 2 == 0 else c_primary, 1.35, 1.0, 5.8, false, false)
		"crossette":
			var c_cnt := 20
			for i in range(c_cnt):
				var dir := _fib_sphere_dir(i, c_cnt, 0.05)
				var is_split := (i % 3 == 0)
				_push_fw_spark(origin, dir * randf_range(22.0, 27.0), 1.45 if is_split else 1.85, c_primary, 1.25, 0.9, 6.2, is_split, true)
		_:
			# 菊花/牡丹双层球花
			var outer_cnt := 68
			for i in range(outer_cnt):
				var dir := _fib_sphere_dir(i, outer_cnt, 0.07)
				var spd := randf_range(24.0, 32.0)
				var col := c_primary if i % 4 != 0 else Color.WHITE.lerp(c_primary, 0.4)
				_push_fw_spark(origin, dir * spd, randf_range(1.65, 2.35), col, 1.32, 0.95, 6.4, false, i % 5 == 0)
			var inner_cnt := 24
			for i in range(inner_cnt):
				var dir2 := _fib_sphere_dir(i, inner_cnt, 0.08)
				_push_fw_spark(origin, dir2 * randf_range(11.0, 15.5), randf_range(1.2, 1.65), c_secondary, 1.48, 0.9, 6.8, false, false)

	while _fw_particles.size() > FW_MAX_SPARKS:
		_fw_particles.pop_front()


func _fib_sphere_dir(i: int, n: int, jitter: float) -> Vector3:
	var ga := PI * (3.0 - sqrt(5.0))
	var y := 1.0 - (float(i) / float(maxi(1, n - 1))) * 2.0
	var r := sqrt(maxf(0.0, 1.0 - y * y))
	var theta := ga * float(i)
	var v := Vector3(cos(theta) * r, y, sin(theta) * r)
	if jitter > 0.0:
		v += Vector3(randf_range(-jitter, jitter), randf_range(-jitter, jitter), randf_range(-jitter, jitter))
	return v.normalized()


func _push_fw_spark(pos: Vector3, vel: Vector3, life: float, col: Color, drag: float, thick: float, grav: float, split_child: bool, twinkle: bool) -> void:
	_fw_particles.append({
		"pos": pos,
		"prev_pos": pos,
		"vel": vel,
		"life": life,
		"max_life": life,
		"col": col,
		"drag": drag,
		"thick": thick,
		"grav": grav,
		"split": split_child,
		"twinkle": twinkle,
		"hist": [pos, pos, pos],
	})


func _process(delta: float) -> void:
	_time += delta
	if _toast_t > 0.0:
		_toast_t = maxf(0.0, _toast_t - delta)
	for i in range(_swings.size()):
		var pv := _swings[i]["pivot"] as Node3D
		if is_instance_valid(pv):
			pv.rotation.x = sin(_time * 1.65 + float(i) * 1.1) * 0.44

	_step_visitors(delta)
	_step_fountains_and_fireworks(delta)
	_update_interactions()


func _step_fountains_and_fireworks(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var active := _fw_show_timer > 0.0 or _fw_auto_night
	var patterns := ["chrysanthemum", "willow", "saturn_ring", "heart", "crossette"]

	if _fw_show_timer > 0.0:
		_fw_show_timer = maxf(0.0, _fw_show_timer - dt)
		_fw_volley_timer -= dt
		if _fw_volley_timer <= 0.0:
			_fw_volley_seq += 1
			if _fw_show_timer < 4.5:
				# 终章齐射礼赞
				_fw_volley_timer = 1.45
				for k in range(3):
					var s_idx := (_fw_volley_seq + k) % FW_LAUNCH_SITES.size()
					_launch_firework_rocket(FW_LAUNCH_SITES[s_idx], randf_range(92.0, 140.0), patterns[(k + _fw_volley_seq) % patterns.size()])
			else:
				_fw_volley_timer = randf_range(1.25, 1.85)
				var s_a := _fw_volley_seq % FW_LAUNCH_SITES.size()
				var s_b := (_fw_volley_seq + 2) % FW_LAUNCH_SITES.size()
				var pat_a: String = patterns[_fw_volley_seq % patterns.size()]
				var pat_b: String = patterns[(_fw_volley_seq + 1) % patterns.size()]
				_launch_firework_rocket(FW_LAUNCH_SITES[s_a], randf_range(86.0, 138.0), pat_a)
				if _fw_volley_seq % 2 == 0:
					_launch_firework_rocket(FW_LAUNCH_SITES[s_b], randf_range(80.0, 128.0), pat_b)
	elif _fw_auto_night:
		_fw_volley_timer -= dt
		if _fw_volley_timer <= 0.0:
			_fw_volley_seq += 1
			_fw_volley_timer = 3.2
			var sn := _fw_volley_seq % FW_LAUNCH_SITES.size()
			_launch_firework_rocket(FW_LAUNCH_SITES[sn], randf_range(88.0, 134.0), patterns[_fw_volley_seq % patterns.size()])

	# 1. 抛物线护城河水花弧（轻盈水珠弧线，绝无高柱！）
	if _fountain_mmi != null and _fountain_mmi.multimesh != null:
		var fmm := _fountain_mmi.multimesh
		var zxf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -900, 0))
		for i in range(FOUNTAIN_ARC_COUNT):
			if not active:
				fmm.set_instance_transform(i, zxf)
			else:
				var jet_idx := int(i / 8)
				var sub_idx := i % 8
				var a := TAU * float(jet_idx) / 16.0
				var base_x := 568.0 + cos(a) * 65.0
				var base_z := 260.0 + sin(a) * 59.0
				var u := fmod(_time * 1.15 + float(sub_idx) / 8.0 + float(jet_idx) * 0.13, 1.0)
				var peak_h := 2.4 + 1.6 * absf(sin(_time * 1.8 + float(jet_idx) * 0.6))
				var arch_r := 3.6 * u
				var drop_y := HaienTerrain.MOAT_WATER_Y + 4.0 * peak_h * u * (1.0 - u)
				var sc := sin(u * PI) * 0.85 + 0.15
				var b := Basis.IDENTITY.scaled(Vector3(sc, sc * 1.4, sc))
				fmm.set_instance_transform(i, Transform3D(b, Vector3(base_x + cos(a) * arch_r, drop_y, base_z + sin(a) * arch_r)))
				fmm.set_instance_color(i, Color(0.56, 0.92, 1.0, 0.68 * (1.0 - u * 0.5)))

	# 2. 推进升空礼花弹
	var alive_rockets: Array[Dictionary] = []
	for rk in _fw_rockets:
		var fuse := float(rk["fuse"]) - dt
		var rpos: Vector3 = rk["pos"]
		var rvel: Vector3 = rk["vel"]
		rk["prev_pos"] = rpos
		rvel.y -= 14.0 * dt
		rpos += rvel * dt
		rk["pos"] = rpos
		rk["vel"] = rvel
		rk["fuse"] = fuse
		var tacc := float(rk["trail_acc"]) + dt
		if tacc >= 0.035:
			tacc = 0.0
			_push_fw_spark(rpos, -rvel * 0.08 + Vector3(randf_range(-1.8, 1.8), -1.0, randf_range(-1.8, 1.8)), 0.42, Color(1.0, 0.88, 0.48), 1.6, 0.72, 4.0, false, false)
		rk["trail_acc"] = tacc
		if fuse <= 0.0 or rvel.y <= 1.5:
			_spawn_firework_burst(rpos, str(rk["pattern"]))
			if audio != null and audio.has_method("play_firework_burst"):
				audio.call("play_firework_burst")
		else:
			alive_rockets.append(rk)
	_fw_rockets = alive_rockets

	# 3. 推进星火粒子 + 拖尾历史 + 子母二次炸裂
	var alive_sparks: Array[Dictionary] = []
	var new_children: Array[Dictionary] = []
	for pt in _fw_particles:
		var lf := float(pt["life"]) - dt
		if lf > 0.0:
			var pos: Vector3 = pt["pos"]
			var vel: Vector3 = pt["vel"]
			var drag := exp(-float(pt["drag"]) * dt)
			vel = vel * drag
			vel.y -= float(pt["grav"]) * dt
			var next_pos := pos + vel * dt
			var hist: Array = pt["hist"]
			hist[2] = hist[1]
			hist[1] = hist[0]
			hist[0] = pos
			pt["prev_pos"] = pos
			pt["pos"] = next_pos
			pt["vel"] = vel
			pt["life"] = lf
			if bool(pt["split"]) and lf < 0.75:
				pt["split"] = false
				for si in range(6):
					var sdir := _fib_sphere_dir(si, 6, 0.15)
					new_children.append({
						"pos": next_pos, "prev_pos": next_pos, "vel": sdir * 13.5,
						"life": 0.85, "max_life": 0.85, "col": Color(1.0, 0.96, 0.80),
						"drag": 1.6, "thick": 0.80, "grav": 6.0, "split": false, "twinkle": true,
						"hist": [next_pos, next_pos, next_pos],
					})
			alive_sparks.append(pt)
	for nc in new_children:
		if alive_sparks.size() < FW_MAX_SPARKS:
			alive_sparks.append(nc)
	_fw_particles = alive_sparks

	# 4. 写入 MultiMesh 实例（火箭头 + 星火头部 + 3 段递减拖尾 = 真实流光拉丝）
	var zxf_fw := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -900, 0))
	if _fw_mmi != null and _fw_mmi.multimesh != null:
		var fwmm := _fw_mmi.multimesh
		var idx := 0
		for rk in _fw_rockets:
			if idx >= FW_MAX_INSTANCES:
				break
			var rpos: Vector3 = rk["pos"]
			var rvel: Vector3 = rk["vel"]
			var rdir := rvel.normalized() if rvel.length_squared() > 0.01 else Vector3.UP
			var rb := _streak_basis(rdir, 1.35, 2.4)
			fwmm.set_instance_transform(idx, Transform3D(rb, rpos))
			fwmm.set_instance_color(idx, Color(1.0, 0.94, 0.72, 1.0))
			idx += 1

		for pt in _fw_particles:
			if idx + 3 >= FW_MAX_INSTANCES:
				break
			var ratio := clampf(float(pt["life"]) / maxf(0.01, float(pt["max_life"])), 0.0, 1.0)
			var fade := sin(minf(1.0, ratio * 1.15) * PI * 0.5)
			if bool(pt["twinkle"]):
				fade *= (0.55 + 0.45 * sin(_time * 28.0 + float(idx) * 1.7))
			var p_cur: Vector3 = pt["pos"]
			var vel: Vector3 = pt["vel"]
			var vlen := vel.length()
			var vdir := (vel / vlen) if vlen > 0.05 else Vector3.UP
			var thick: float = float(pt["thick"]) * (0.45 + 0.65 * ratio)
			var stretch := clampf(vlen * 0.095, 0.45, 3.2)
			var col: Color = pt["col"]
			var hist: Array = pt["hist"]

			# 主光头
			fwmm.set_instance_transform(idx, Transform3D(_streak_basis(vdir, thick, stretch), p_cur))
			fwmm.set_instance_color(idx, Color(col.r, col.g, col.b, fade))
			idx += 1
			# 3 段渐隐拖尾残影
			var prev_pt := p_cur
			for ti in range(3):
				var hp: Vector3 = hist[ti]
				var seg := prev_pt - hp
				var slen := seg.length()
				var tdir := (seg / slen) if slen > 0.02 else vdir
				var t_scale := 1.0 - float(ti + 1) * 0.24
				var t_alpha := fade * (0.62 - float(ti) * 0.18)
				var t_len := maxf(0.35, minf(2.6, slen * 0.85))
				fwmm.set_instance_transform(idx, Transform3D(_streak_basis(tdir, thick * t_scale, t_len), hp.lerp(prev_pt, 0.5)))
				fwmm.set_instance_color(idx, Color(col.r, col.g, col.b, maxf(0.0, t_alpha)))
				prev_pt = hp
				idx += 1

		var active_fw_cnt := idx
		fwmm.visible_instance_count = active_fw_cnt
		while idx < FW_MAX_INSTANCES:
			fwmm.set_instance_transform(idx, zxf_fw)
			idx += 1

	# 5. 爆心瞬闪膨胀球层 & 动态灯光衰减
	var alive_cores: Array[Dictionary] = []
	for fc in _fw_flash_cores:
		var lf := float(fc["life"]) - dt
		if lf > 0.0:
			fc["life"] = lf
			alive_cores.append(fc)
	_fw_flash_cores = alive_cores
	if _fw_flash_mmi != null and _fw_flash_mmi.multimesh != null:
		var flmm := _fw_flash_mmi.multimesh
		for i in range(flmm.instance_count):
			if i < _fw_flash_cores.size():
				var fc := _fw_flash_cores[i]
				var u := 1.0 - float(fc["life"]) / float(fc["max_life"])
				var rad := float(fc["radius"]) * (0.35 + u * 0.95)
				var col: Color = fc["col"]
				flmm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rad), fc["pos"]))
				flmm.set_instance_color(i, Color(col.r, col.g, col.b, (1.0 - u) * 0.65))
			else:
				flmm.set_instance_transform(i, zxf_fw)
	for ol in _fw_lights:
		if is_instance_valid(ol) and ol.light_energy > 0.01:
			ol.light_energy = maxf(0.0, ol.light_energy * exp(-4.8 * dt))


func _streak_basis(dir: Vector3, thick: float, length_scale: float) -> Basis:
	var f := dir.normalized() if dir.length_squared() > 1e-5 else Vector3.UP
	var ref := Vector3.UP if absf(f.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var right := f.cross(ref).normalized()
	var up := right.cross(f).normalized()
	return Basis(right * thick, up * thick, -f * length_scale)


func _update_interactions() -> void:
	_prompt_text = ""
	var p := _player()
	if p == null:
		return
	var e_down := Input.is_key_pressed(KEY_E)
	var e_just := e_down and not _e_was_down
	_e_was_down = e_down
	if bool(p.get_meta("river_cruise_active", false)):
		return
	if Time.get_ticks_msec() < int(p.get_meta("river_cruise_disembark_until_ms", 0)):
		e_just = false

	# 躺椅/秋千冥想观海态
	if not _active_relax_mode.is_empty() and ride_helper != null:
		if _active_relax_mode == "lounger":
			var ld := _loungers[_active_relax_idx]
			ride_helper.update_pose(ld["pos"], ld["look_dir"], Vector3.UP, 6.5, 1.25, 0.35, 0.0)
			_prompt_text = "✦ 蔚蓝月牙湾观海冥想中 · 鼠标/A·D 自由 360° 环视 · [V] 切视角 · [E/F] 起身"
			if e_just or Input.is_key_pressed(KEY_F):
				var ex: Vector3 = ld["exit"]
				_active_relax_mode = ""
				_active_relax_idx = -1
				ride_helper.dismount(ex)
		elif _active_relax_mode == "lounge_seat":
			var ls := _lounge_seats[_active_relax_idx]
			ride_helper.update_pose(ls["pos"], ls["look_dir"], Vector3.UP, 4.8, 1.32, 0.25, 0.0)
			_prompt_text = "✦ %s · 滚轮/V 切全景窗视角 · 鼠标 360° 看海 · [E/F] 起身" % str(ls["name"])
			if e_just or Input.is_key_pressed(KEY_F):
				var ex3: Vector3 = ls["exit"]
				_active_relax_mode = ""
				_active_relax_idx = -1
				ride_helper.dismount(ex3)
		elif _active_relax_mode == "bench":
			var bs := _bench_seats[_active_relax_idx]
			ride_helper.update_pose(bs["pos"], bs["look_dir"], Vector3.UP, 6.0, 1.30, 0.25, 0.0)
			_prompt_text = "✦ %s 歇脚赏景中 · 鼠标/A·D 360° 环视 · [E/F] 起身" % str(bs["name"])
			if e_just or Input.is_key_pressed(KEY_F):
				var ex4: Vector3 = bs["exit"]
				_active_relax_mode = ""
				_active_relax_idx = -1
				ride_helper.dismount(ex4)
		elif _active_relax_mode == "swing":
			var sd := _swings[_active_relax_idx]
			var pv := sd["pivot"] as Node3D
			var seat_p := pv.global_transform * Vector3(0, -2.2, 0)
			ride_helper.update_pose(seat_p, Vector3(1.0, 0.0, 0.0), Vector3.UP, 7.5, 1.30, 0.45, 0.0)
			_prompt_text = "✦ 东海玻璃栈桥观浪秋千 · 鼠标/A·D 自由 360° 环视 · [V] 切视角 · [E/F] 下秋千"
			if e_just or Input.is_key_pressed(KEY_F):
				var ex2: Vector3 = sd["exit"]
				_active_relax_mode = ""
				_active_relax_idx = -1
				ride_helper.dismount(ex2)
		return

	if ride_helper != null and ride_helper.is_riding():
		return

	var pp := p.global_position
	# 16 阶贝壳风铃海风钢琴步道踩踏自动奏鸣
	var hit_tile := -1
	for i in range(_piano_tiles.size()):
		var tp: Vector3 = _piano_tiles[i]["pos"]
		if absf(pp.x - tp.x) <= 2.3 and absf(pp.z - tp.z) <= 2.2 and absf(pp.y - tp.y) <= 2.2:
			hit_tile = i
			break
	if hit_tile >= 0 and hit_tile != _last_piano_idx:
		_last_piano_idx = hit_tile
		if audio != null:
			audio.play_chime(int(_piano_tiles[hit_tile]["note"]))
	elif hit_tile < 0:
		_last_piano_idx = -1

	# 城堡前庭与西正门迎宾烟花总台
	if pp.distance_to(_podium_pos) <= 4.8 or pp.distance_to(_gate_fw_podium_pos) <= 4.8:
		var theme_names := ["蔚蓝星海", "鎏金梦境", "珊瑚晚霞", "全彩盛典"]
		if Input.is_key_pressed(KEY_1):
			_fw_theme_idx = 0
		elif Input.is_key_pressed(KEY_2):
			_fw_theme_idx = 1
		elif Input.is_key_pressed(KEY_3):
			_fw_theme_idx = 2
		elif Input.is_key_pressed(KEY_4):
			_fw_theme_idx = 3
		_prompt_text = "✦ 海月星光烟花总台（主题：%s）· [1/2/3/4] 换色 · [E] 点亮盛典烟花秀" % theme_names[_fw_theme_idx % theme_names.size()]
		if e_just:
			trigger_fireworks(_fw_theme_idx)
		return

	# 沙滩观海躺椅
	for i in range(_loungers.size()):
		if pp.distance_to(_loungers[i]["pos"]) <= 3.5:
			_prompt_text = "✦ 沙滩观海躺椅 · 按 [E] 躺下 360° 听海放松"
			if e_just:
				_enter_lounger(i)
			return

	# 东海玻璃栈桥秋千
	for i in range(_swings.size()):
		if pp.distance_to(_swings[i]["base"]) <= 3.8:
			_prompt_text = "✦ 东海玻璃栈桥秋千 · 按 [E] 坐上观浪荡秋千"
			if e_just and ride_helper != null:
				if ride_helper.board("sea_swing", "东海观浪秋千", _swings[i]["base"], _swings[i]["exit"], true):
					_active_relax_mode = "swing"
					_active_relax_idx = i
			return

	# 海汐冰饮观海阁 1F 水吧点单互动
	if _pois.has("lounge_bar"):
		var bp: Vector3 = _pois["lounge_bar"]
		if pp.distance_to(bp) <= 4.0:
			_prompt_text = "✦ 海汐冰饮水吧 · 按 [E] 点一杯海风特调饮品（可上 2F 玻璃幕墙看海享用）"
			if e_just:
				var drinks := [
					"已为您调制「海盐蓝柑星光气泡饮」✦ 建议登上 2F 巨幅玻璃幕墙座观海品尝！",
					"已为您调制「珊瑚暮色百香果沙冰」✦ 清爽解暑，欢迎前往 2F 露天挑台歇脚！",
					"已为您冲泡「焦糖海风椰香厚乳拿铁」✦ 愿您拥有松弛惬意的海湾时光！",
				]
				_toast_txt = drinks[_drink_idx % drinks.size()]
				_drink_idx += 1
				_toast_t = 4.5
				if audio != null:
					audio.play_chime(8)
			return

	# 海汐冰饮观海阁 1F & 2F 全海景玻璃幕墙观景座位（12 席均可按 E 坐下！）
	for i in range(_lounge_seats.size()):
		var ls := _lounge_seats[i]
		if pp.distance_to(ls["pos"]) <= 2.6:
			_prompt_text = "✦ %s · 按 [E] 坐下观海休息" % str(ls["name"])
			if e_just:
				_enter_lounge_seat(i)
			return

	# 全园 16 间精装商铺 & 双翼功能馆差异化休闲互动（甜品/打卡/八音盒/手作/星光扭蛋机）
	for sp in _shop_pois:
		var sp_pos: Vector3 = sp.get("pos", Vector3.ZERO)
		if absf(pp.y - sp_pos.y) > 2.6 or Vector2(pp.x - sp_pos.x, pp.z - sp_pos.z).length() > 3.8:
			continue
		var sname := str(sp.get("title", "海风商铺"))
		var sid := str(sp.get("id", sname))
		var stheme := str(sp.get("theme", "souvenir"))
		match stheme:
			"concierge":
				_prompt_text = "✦ %s · 按 [E] 查阅游园护照、扭蛋收藏与入园指南" % sname
				if e_just:
					if not _visited_shops.has(sid):
						_visited_shops.append(sid)
						_save_stamps()
					var sum := get_stamp_summary()
					_toast_txt = "✦ 游园总览：印章 %d/10 枚 · 纪念扭蛋 %d/8 个 · 已探访主题店 %d 间（也可向大厅路牌/陆川开启 3D 导航）" % [
						int(sum["count"]), _keepsakes.size(), _visited_shops.size()
					]
					_toast_t = 5.0
					if audio != null:
						audio.play_chime(5)
			"cafe":
				_prompt_text = "✦ %s · 按 [E] 品尝一杯限定海风冰饮或绵绵冰淇淋" % sname
				if e_just:
					if not _visited_shops.has(sid):
						_visited_shops.append(sid)
						_save_stamps()
					var treats := [
						"「海盐蓝柑脆筒冰淇淋」：咸甜沁凉瞬间驱散盛夏海风燥热！",
						"「云朵海浪苏打特饮」：气泡叮咚作响，伴您轻松慢游下一站！",
						"「海盐焦糖海风厚乳茶」：丝滑醇香，窗外便是白石童话风景！",
						"「百香果星芒冰沙」：清新酸甜，欢迎在室内或露天伞座歇脚！",
					]
					_toast_txt = "✦ 在「%s」享用%s" % [sname, treats[_drink_idx % treats.size()]]
					_drink_idx += 1
					_toast_t = 4.6
					if audio != null:
						audio.play_chime(8)
			"photo":
				_prompt_text = "✦ %s · 按 [E] 于星海打卡相框留影记录" % sname
				if e_just:
					if not _visited_shops.has(sid):
						_visited_shops.append(sid)
						_save_stamps()
					var frames := ["海风晴昼相框", "鎏金灯塔滤镜", "粉蓝贝壳霓虹帧"]
					_toast_txt = "✦「%s」留影打卡成功！已选定【%s】记录今日悠闲时光~" % [sname, frames[_photo_idx % frames.size()]]
					_photo_idx += 1
					_toast_t = 4.2
					if audio != null:
						audio.play_chime(9)
			"music":
				_prompt_text = "✦ %s · 按 [E] 转动发条试听一段童话八音盒旋律" % sname
				if e_just:
					if not _visited_shops.has(sid):
						_visited_shops.append(sid)
						_save_stamps()
					var tunes := ["《汐风摇篮曲》", "《星海白鲸华尔兹》", "《琉璃城堡小步舞曲》", "《月牙湾微风铃音》"]
					var t_idx := _music_idx % tunes.size()
					_toast_txt = "✦ 轻转八音盒发条 · 正播放%s" % tunes[t_idx]
					_music_idx += 1
					_toast_t = 4.2
					if audio != null:
						audio.play_chime(4 + (t_idx * 2) % 8)
			"craft":
				_prompt_text = "✦ %s · 按 [E] 亲手打磨一枚海风许愿贝壳" % sname
				if e_just:
					if not _visited_shops.has(sid):
						_visited_shops.append(sid)
						_save_stamps()
					_toast_txt = "✦ 叮咚！您在「%s」亲手缀成一枚蓝白珠贝晴雨风铃~" % sname
					_toast_t = 4.2
					if audio != null:
						audio.play_chime(10)
			_:
				_prompt_text = "✦ %s · 按 [E] 免费抽取海风星光纪念扭蛋（已藏 %d/8）" % [sname, _keepsakes.size()]
				if e_just:
					var gift := draw_gachapon_keepsake(sid)
					_toast_txt = "✦ 星光扭蛋机滚出一枚扭蛋！获得【%s】（当前收藏 %d/8）" % [gift, _keepsakes.size()]
					_toast_t = 4.8
		return

	# 园内篝火与街区木长椅歇脚座位
	for i in range(_bench_seats.size()):
		var bs := _bench_seats[i]
		if pp.distance_to(bs["pos"]) <= 2.8:
			_prompt_text = "✦ %s · 按 [E] 坐下歇脚" % str(bs["name"])
			if e_just and ride_helper != null:
				if ride_helper.board("park_bench", str(bs["name"]), bs["pos"], bs["exit"], false):
					_active_relax_mode = "bench"
					_active_relax_idx = i
					if audio != null:
						audio.play_chime(3)
			return

	# 港湾观海铜望远镜 & 绿篱许愿池
	if _pois.has("telescope"):
		var tp: Vector3 = _pois["telescope"]
		if pp.distance_to(tp) <= 3.4:
			_prompt_text = "✦ 东海观浪铜望远镜 · 按 [E] 远眺跨海过山车与东海岛屿"
			if e_just:
				_toast_txt = "✦ 透过铜望远镜极目远眺：碧蓝东海、跨海过山车与海天一色尽收眼底！"
				_toast_t = 4.2
				if audio != null:
					audio.play_chime(11)
			return

	if _pois.has("wish_fountain"):
		var wp: Vector3 = _pois["wish_fountain"]
		if pp.distance_to(wp) <= 4.8:
			_prompt_text = "✦ 绿篱星光许愿池 · 按 [E] 投下愿望星币"
			if e_just:
				_toast_txt = "✦ 星光水花微漾，祝您与小鞠旅途星光常伴！"
				_toast_t = 4.0
				if audio != null:
					audio.play_fanfare()
			return


func _enter_lounge_seat(idx: int) -> void:
	if ride_helper == null:
		return
	var ls := _lounge_seats[idx]
	if ride_helper.board("lounge_seat", str(ls["name"]), ls["pos"], ls["exit"], false):
		_active_relax_mode = "lounge_seat"
		_active_relax_idx = idx
		if audio != null:
			audio.play_chime(6)


func _build_benches_campfire_and_visitors(heights: Dictionary) -> void:
	_build_benches_and_campfire_mesh(heights)
	var routes := _get_visitor_routes(heights)
	for wi in range(routes.size()):
		_spawn_single_visitor(wi, routes[wi] as Array)


func _build_benches_and_campfire_mesh(heights: Dictionary) -> void:
	var mb := MeshLib.new()
	var sand_y := float(heights.get("south_gate", 3.8))
	var pal_y := float(heights.get("palace", 27.5))
	var har_y := float(heights.get("harbor", 26.5))

	# 1. 全园街区木长椅 & 海滨篝火围炉沙坑（均配 Layer-2 实体碰撞 + 主街坡高严密对齐）
	var bench_defs := [
		["迎宾大道歇脚长椅", Vector3(440.0, HaienTerrain._main_street_y_at(440.0), 251.5), Vector3(0, 0, 1)],
		["巨城西广场赏泉长椅", Vector3(496.0, pal_y, 248.0), Vector3(1, 0, 0)],
		["港湾水手市集观海凳", Vector3(688.0, har_y, 256.0), Vector3(1, 0, 0)],
		["海滨篝火晚会坐席 A", Vector3(644.5, sand_y, 598.0), Vector3(1, 0, 0)],
		["海滨篝火晚会坐席 B", Vector3(651.5, sand_y, 598.0), Vector3(-1, 0, 0)],
	]
	for bd in bench_defs:
		var bp: Vector3 = bd[1]
		var ldir: Vector3 = (bd[2] as Vector3).normalized()
		var rdir := ldir.cross(Vector3.UP).normalized()
		var bs := Basis(rdir, Vector3.UP, -ldir)
		mb.begin("warm_wood")
		mb.box(Transform3D(bs, bp + Vector3(0, 0.42, 0)), Vector3(2.2, 0.16, 0.65), 0.35)
		mb.box(Transform3D(bs, bp + Vector3(0, 0.78, 0) - ldir * 0.28), Vector3(2.2, 0.55, 0.12), 0.35)
		_add_col_box(_body_rail, Transform3D(bs, bp + Vector3(0, 0.48, 0)), Vector3(2.25, 0.96, 0.72))
		_bench_seats.append({
			"name": str(bd[0]),
			"pos": bp + Vector3(0, 0.62, 0),
			"look_dir": ldir,
			"exit": bp + ldir * 1.4 + Vector3(0, 0.25, 0),
		})

	# 海滨篝火圈 (648, 3.8, 598)
	var fire_p := Vector3(648.0, sand_y, 598.0)
	mb.begin("white_stone")
	mb.ring(fire_p + Vector3(0, 0.18, 0), Vector3.UP, 1.5, 0.24, 14, 6)
	_add_col_cyl(_body_rail, fire_p + Vector3(0, 0.55, 0), 1.68, 1.1)
	mb.begin("warm_wood")
	mb.box(Transform3D(Basis(Vector3.UP, 0.4), fire_p + Vector3(0, 0.24, 0)), Vector3(1.1, 0.22, 0.24), 0.35)
	mb.box(Transform3D(Basis(Vector3.UP, -0.5), fire_p + Vector3(0, 0.24, 0)), Vector3(1.1, 0.22, 0.24), 0.35)
	mb.begin("glow_coral")
	mb.cylinder(fire_p + Vector3(0, 0.2, 0), fire_p + Vector3(0, 1.15, 0), 0.42, 8, true)
	mb.begin("glow_gold")
	mb.cylinder(fire_p + Vector3(0, 0.45, 0), fire_p + Vector3(0, 1.45, 0), 0.22, 8, true)
	_add_label(fire_p + Vector3(0, 2.2, 0), "✦ 蔚蓝月牙湾 · 海滨星光篝火围炉 ✦")

	# 额外沙滩遮阳伞与躺椅延伸
	for ei in range(4):
		var ex := 586.0 + float(ei) * 11.0
		var ep := Vector3(ex, sand_y, 608.0)
		mb.begin("steel_white")
		mb.cylinder(ep, ep + Vector3(0, 2.7, 0), 0.08, 6, true)
		_add_col_cyl(_body_rail, ep + Vector3(0, 1.35, 0), 0.16, 2.7)
		mb.begin("coral_accent" if ei % 2 == 0 else "aqua_metal")
		mb.cylinder(ep + Vector3(0, 2.6, 0), ep + Vector3(0, 2.95, 0), 1.75, 10, true)

	var cm := mb.build(mats)
	if cm != null:
		var cmi := MeshInstance3D.new()
		cmi.name = "HaienBenchesCampfireMesh"
		cmi.mesh = cm
		HaienMats.tag_mesh(cmi, 950.0, true)
		add_child(cmi)


func _get_visitor_routes(heights: Dictionary) -> Array:
	var bay_y := float(heights.get("bay", 4.2))
	var sand_y := float(heights.get("south_gate", 3.8))
	var pal_y := float(heights.get("palace", 27.5))
	var har_y := float(heights.get("harbor", 26.5))
	return [
		[Vector3(424, HaienTerrain._main_street_y_at(424.0), 255), Vector3(494, HaienTerrain._main_street_y_at(494.0), 255), 2.1],
		[Vector3(492, HaienTerrain._main_street_y_at(492.0), 265), Vector3(428, HaienTerrain._main_street_y_at(428.0), 265), 1.9],
		[Vector3(444, HaienTerrain._main_street_y_at(444.0), 256), Vector3(476, HaienTerrain._main_street_y_at(476.0), 263), 1.8],
		[Vector3(500, pal_y, 242), Vector3(514, pal_y, 276), 1.7],
		[Vector3(508, pal_y, 278), Vector3(502, pal_y, 244), 2.0],
		[Vector3(452, 23.0, 146), Vector3(494, 23.0, 186), 1.8],
		[Vector3(496, 23.0, 150), Vector3(458, 23.0, 184), 1.7],
		[Vector3(512, 25.8, 138), Vector3(528, 25.8, 156), 1.5],
		[Vector3(648, har_y, 198), Vector3(688, har_y, 268), 1.9],
		[Vector3(684, har_y, 134), Vector3(650, har_y, 218), 1.8],
		[Vector3(474, 20.0, 386), Vector3(512, 20.0, 412), 1.6],
		[Vector3(594, 12.5, 456), Vector3(622, 12.5, 476), 1.7],
		[Vector3(494, bay_y, 550), Vector3(568, bay_y, 550), 2.0],
		[Vector3(570, bay_y, 560), Vector3(648, bay_y, 560), 1.9],
		[Vector3(622, bay_y, 540), Vector3(674, bay_y, 558), 1.8],
		[Vector3(525, sand_y, 622), Vector3(525, bay_y, 572), 1.7],
		[Vector3(620, bay_y + 4.8, 556), Vector3(632, bay_y + 4.8, 556), 1.1],
		[Vector3(633, bay_y + 4.8, 544), Vector3(633, bay_y + 4.8, 556), 1.0],
		[Vector3(448, HaienTerrain._main_street_y_at(448.0), 251), Vector3(451, HaienTerrain._main_street_y_at(451.0), 251), 0.7],
		[Vector3(654, har_y, 241), Vector3(656, har_y, 243), 0.6],
		[Vector3(620, bay_y, 545), Vector3(622, bay_y, 546), 0.7],
		[Vector3(482, HaienTerrain._main_street_y_at(482.0), 267), Vector3(485, HaienTerrain._main_street_y_at(485.0), 267), 0.7],
	]


func _spawn_single_visitor(wi: int, rt: Array) -> void:
	var colors := ["aqua_metal", "coral_accent", "velvet_royal", "shop_butter", "shop_mint", "shop_coral"]
	var hair_cols := ["warm_wood", "fortress_stone", "gold_brass"]
	var pa: Vector3 = rt[0]
	var pb: Vector3 = rt[1]
	var spd: float = float(rt[2])
	var root := Node3D.new()
	root.name = "ParkVisitor_%d" % wi
	var coat_k: String = colors[wi % colors.size()]
	var hair_k: String = hair_cols[wi % hair_cols.size()]

	var vb := MeshLib.new()
	vb.begin(coat_k)
	vb.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.00, 0)), Vector3(0.42, 0.56, 0.24), 0.25)
	vb.begin("steel_white")
	vb.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.54, 0)), Vector3(0.32, 0.34, 0.30), 0.2)
	vb.begin(hair_k)
	vb.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.72, -0.02)), Vector3(0.36, 0.14, 0.34), 0.2)
	vb.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.54, -0.14)), Vector3(0.36, 0.34, 0.08), 0.2)
	vb.begin("fortress_stone")
	vb.box(Transform3D(Basis.IDENTITY, Vector3(-0.075, 1.54, 0.155)), Vector3(0.055, 0.055, 0.02), 0.15)
	vb.box(Transform3D(Basis.IDENTITY, Vector3(0.075, 1.54, 0.155)), Vector3(0.055, 0.055, 0.02), 0.15)
	if wi % 3 == 0:
		vb.begin("cloth_sail")
		vb.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.80, 0.02)), Vector3(0.48, 0.05, 0.48), 0.2)
	var vm := vb.build(mats)
	if vm != null:
		var vmi := MeshInstance3D.new()
		vmi.mesh = vm
		HaienMats.tag_mesh(vmi, 220.0, false)
		root.add_child(vmi)

	var la_piv := _build_visitor_limb(root, Vector3(-0.26, 1.24, 0.0), Vector3(0.11, 0.46, 0.12), coat_k)
	var ra_piv := _build_visitor_limb(root, Vector3(0.26, 1.24, 0.0), Vector3(0.11, 0.46, 0.12), coat_k)
	var leg_mat := "castle_spire_blue" if wi % 2 == 0 else "warm_wood"
	var ll_piv := _build_visitor_limb(root, Vector3(-0.10, 0.72, 0.0), Vector3(0.14, 0.68, 0.16), leg_mat)
	var rl_piv := _build_visitor_limb(root, Vector3(0.10, 0.72, 0.0), Vector3(0.14, 0.68, 0.16), leg_mat)

	var v_body := StaticBody3D.new()
	v_body.name = "VisitorCol_%d" % wi
	v_body.collision_layer = 2
	v_body.collision_mask = 0
	_add_col_cyl(v_body, Vector3(0, 0.88, 0), 0.30, 1.72)
	root.add_child(v_body)

	add_child(root)
	_visitors.append({
		"node": root, "a": pa, "b": pb, "spd": spd, "phase": float(wi) * 0.43,
		"la": la_piv, "ra": ra_piv, "ll": ll_piv, "rl": rl_piv,
	})


func _build_visitor_limb(parent: Node3D, pivot_pos: Vector3, sz: Vector3, mat_k: String) -> Node3D:
	var piv := Node3D.new()
	piv.position = pivot_pos
	var ck := "%s|%s" % [mat_k, str(sz)]
	var m: Mesh = _limb_mesh_cache.get(ck, null) as Mesh
	if m == null:
		var mb := MeshLib.new()
		mb.begin(mat_k)
		mb.box(Transform3D(Basis.IDENTITY, Vector3(0, -sz.y * 0.5, 0)), sz, 0.2)
		m = mb.build(mats)
		if m != null:
			_limb_mesh_cache[ck] = m
	if m != null:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		HaienMats.tag_mesh(mi, 200.0, false)
		piv.add_child(mi)
	parent.add_child(piv)
	return piv


func _step_visitors(_delta: float) -> void:
	for v in _visitors:
		var nd := v["node"] as Node3D
		if not is_instance_valid(nd):
			continue
		var a: Vector3 = v["a"]
		var b: Vector3 = v["b"]
		var spd: float = float(v["spd"])
		var d := maxf(1.0, a.distance_to(b))
		var cyc := (_time * spd / d + float(v["phase"]))
		var ping := absf(fmod(cyc, 2.0) - 1.0)
		var pos := a.lerp(b, ping)
		pos.y += absf(sin(_time * 6.5 + float(v["phase"]) * 4.0)) * 0.03
		nd.position = pos
		var dir := (b - a) if fmod(cyc, 2.0) >= 1.0 else (a - b)
		if dir.length_squared() > 0.001:
			nd.rotation.y = atan2(dir.x, dir.z)
		var sw := sin(_time * (spd * 3.2 + 2.0) + float(v["phase"]) * 5.0) * 0.42
		var la := v.get("la") as Node3D
		var ra := v.get("ra") as Node3D
		var ll := v.get("ll") as Node3D
		var rl := v.get("rl") as Node3D
		if is_instance_valid(la):
			la.rotation.x = sw
		if is_instance_valid(ra):
			ra.rotation.x = -sw
		if is_instance_valid(ll):
			ll.rotation.x = -sw * 0.92
		if is_instance_valid(rl):
			rl.rotation.x = sw * 0.92


func _enter_lounger(idx: int) -> void:
	if ride_helper == null:
		return
	var ld := _loungers[idx]
	if ride_helper.board("beach_lounger", "沙滩观海冥想", ld["pos"], ld["exit"], true):
		_active_relax_mode = "lounger"
		_active_relax_idx = idx
		if audio != null:
			audio.play_chime(4)


func _load_stamps() -> void:
	_stamps.clear()
	_keepsakes.clear()
	_visited_shops.clear()
	for k in STAMP_KEYS:
		_stamps[k] = false
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var raw := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		var d: Dictionary = parsed as Dictionary
		_passport_issued = bool(d.get("passport_issued", false))
		var st: Variant = d.get("stamps", {})
		if st is Dictionary:
			for k in STAMP_KEYS:
				if (st as Dictionary).has(k):
					_stamps[k] = bool((st as Dictionary)[k])
		var ks: Variant = d.get("keepsakes", [])
		if ks is Array:
			for item in (ks as Array):
				var s := str(item)
				if not s.is_empty() and not _keepsakes.has(s):
					_keepsakes.append(s)
		var vs: Variant = d.get("visited_shops", [])
		if vs is Array:
			for item in (vs as Array):
				var s2 := str(item)
				if not s2.is_empty() and not _visited_shops.has(s2):
					_visited_shops.append(s2)


func _save_stamps() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"version": 17,
		"passport_issued": _passport_issued,
		"stamps": _stamps,
		"keepsakes": _keepsakes,
		"visited_shops": _visited_shops,
	}, "\t"))
	f.close()


func _add_col_box(body: StaticBody3D, xf: Transform3D, size: Vector3) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	body.add_child(cs)


func _add_col_cyl(body: StaticBody3D, pos: Vector3, rad: float, h: float) -> void:
	var sh := CylinderShape3D.new()
	sh.radius = rad
	sh.height = h
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)


func _add_label(pos: Vector3, txt: String) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.font_size = 24
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color("#e8f8ff")
	lbl.outline_modulate = Color("#162844")
	lbl.outline_size = 4
	lbl.visibility_range_end = 22.0
	lbl.position = pos
	add_child(lbl)


func _player() -> CharacterBody3D:
	if layer != null:
		return layer.player as CharacterBody3D
	return null
