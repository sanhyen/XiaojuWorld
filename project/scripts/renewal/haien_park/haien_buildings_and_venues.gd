extends Node3D
## 海恩院 v16 主题建筑细部精修、全可步入主街商铺、五大园区紧凑微聚落与「海汐冰饮观海阁」二层全海景玻璃幕墙休息馆：
## 1. 「海韵钟楼迎宾主街」：双侧 10 栋带勒脚/壁柱/彩蓬/花箱/斜坡门廊的可步入海风店屋 + 跨街节庆串灯
## 2. 五大主题园区入口牌楼 + 所有大上坡与高台入口显性灯柱拱门
## 3. 每个露天游乐设施独立围栏排队庭院、入口拱门与登乘站楼
## 4. 室内场馆集群：玻璃花房木马宫、深蓝潮汐水晶水族廊、星海天象穹顶剧场、荧光水母水晶幻境馆、八音盒童话屋、云端咖啡花房、航海望海灯塔
## 5. 【核心新增】二层全海景落地玻璃幕墙饮品休息馆「海汐冰饮观海阁」(1F 水吧歇脚 + 15.9° 舒适折返内梯 + 2F 四面巨幅落地玻璃幕墙看海与南向挑台落座)

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const HaienMats = preload("res://scripts/renewal/haien_park/haien_materials.gd")
const HaienTerrain = preload("res://scripts/renewal/haien_park/haien_terrain_and_paths.gd")
const YuushyaKit = preload("res://scripts/renewal/yuushya_prop_kit.gd")
const HaienHero = preload("res://scripts/renewal/haien_park/haien_hero_kit.gd")

var layer: Node
var mats_helper: RefCounted
var audio: Node
var mats: Dictionary = {}
var _stamp_cb: Callable = Callable()

var _body_struct: StaticBody3D
var _body_rail: StaticBody3D
var _aquarium_creatures: Array[Dictionary] = []
var _jellyfish_nodes: Array[Dictionary] = []
var _orrery_rings: Array[Node3D] = []
var _music_box_rotor: Node3D
var _planetarium_center := Vector3.ZERO
var _aquarium_center := Vector3.ZERO
var _jellyfish_center := Vector3.ZERO
var _music_box_center := Vector3.ZERO
var _lounge_center := Vector3.ZERO
var _lighthouse_center := Vector3.ZERO
var _lounge_seats: Array[Dictionary] = []
var _shop_pois: Array[Dictionary] = []
var _lounge_bar_pos := Vector3.ZERO
var _telescope_pos := Vector3.ZERO
var _wish_fountain_pos := Vector3.ZERO
var _visitor_center_pos := Vector3.ZERO
var _west_souvenir_pos := Vector3.ZERO
var _aurora_t := 0.0
var _planetarium_show_t := 0.0
var _aqua_visited := false
var _plan_visited := false
var _jelly_visited := false
var _e_was_down := false
var _prompt_text := ""
var _time := 0.0
var _y_batches: Dictionary = {}
var _shop_build_idx := 0


var _venues_build_step: int = 0
var _venues_heights: Dictionary = {}


func step_build(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, heights: Dictionary, stamp_cb: Callable = Callable()) -> bool:
	if _venues_build_step >= 8:
		return true
	if _venues_build_step == 0:
		layer = owner_layer
		mats_helper = p_mats_helper
		audio = p_audio
		_stamp_cb = stamp_cb
		_venues_heights = heights
		mats = mats_helper.build_all()

		_body_struct = StaticBody3D.new()
		_body_struct.name = "HaienVenuesStruct"
		_body_struct.collision_layer = 1
		_body_struct.collision_mask = 0
		add_child(_body_struct)

		_body_rail = StaticBody3D.new()
		_body_rail.name = "HaienVenuesCameraSafe"
		_body_rail.collision_layer = 2
		_body_rail.collision_mask = 0
		add_child(_body_rail)

		_aquarium_center = Vector3(HaienTerrain.AQUARIUM_XZ.x, float(heights.get("aquarium", 20.0)), HaienTerrain.AQUARIUM_XZ.y)
		_planetarium_center = Vector3(HaienTerrain.PLANETARIUM_XZ.x, float(heights.get("planetarium", 32.0)), HaienTerrain.PLANETARIUM_XZ.y)
		_jellyfish_center = Vector3(646.0, float(heights.get("canyon_low", 12.5)), 474.0)
		_music_box_center = Vector3(458.0, float(heights.get("fantasy", 23.0)), 134.0)
		_lounge_center = Vector3(HaienTerrain.LOUNGE_XZ.x, float(heights.get("bay", 4.2)), HaienTerrain.LOUNGE_XZ.y)
		_lighthouse_center = Vector3(678.0, float(heights.get("harbor", 26.5)), 118.0)
		_visitor_center_pos = Vector3(419.5, float(heights.get("west_gate", HaienTerrain.WEST_GATE_Y)), 236.5)
		_west_souvenir_pos = Vector3(419.5, float(heights.get("west_gate", HaienTerrain.WEST_GATE_Y)), 283.5)

		_build_main_street_and_zone_arches(heights)
		_venues_build_step = 1
		return false
	if _venues_build_step == 1:
		_build_ride_courtyards_and_carousel_conservatory(_venues_heights)
		_venues_build_step = 2
		return false
	if _venues_build_step == 2:
		_build_aquarium_venue()
		_venues_build_step = 3
		return false
	if _venues_build_step == 3:
		_build_planetarium_venue()
		_venues_build_step = 4
		return false
	if _venues_build_step == 4:
		_build_cozy_district_venues(_venues_heights)
		_venues_build_step = 5
		return false
	if _venues_build_step == 5:
		_build_jellyfish_crystal_hall()
		_venues_build_step = 6
		return false
	if _venues_build_step == 6:
		_build_seaview_drink_lounge_pavilion()
		_venues_build_step = 7
		return false
	if _venues_build_step == 7:
		_flush_yuushya_batches()
		set_process(true)
		_venues_build_step = 8
		return true
	return true


func setup(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, heights: Dictionary, stamp_cb: Callable = Callable()) -> void:
	layer = owner_layer
	mats_helper = p_mats_helper
	audio = p_audio
	_stamp_cb = stamp_cb
	mats = mats_helper.build_all()

	_body_struct = StaticBody3D.new()
	_body_struct.name = "HaienVenuesStruct"
	_body_struct.collision_layer = 1
	_body_struct.collision_mask = 0
	add_child(_body_struct)

	_body_rail = StaticBody3D.new()
	_body_rail.name = "HaienVenuesCameraSafe"
	_body_rail.collision_layer = 2
	_body_rail.collision_mask = 0
	add_child(_body_rail)

	_aquarium_center = Vector3(HaienTerrain.AQUARIUM_XZ.x, float(heights.get("aquarium", 20.0)), HaienTerrain.AQUARIUM_XZ.y)
	_planetarium_center = Vector3(HaienTerrain.PLANETARIUM_XZ.x, float(heights.get("planetarium", 32.0)), HaienTerrain.PLANETARIUM_XZ.y)
	_jellyfish_center = Vector3(646.0, float(heights.get("canyon_low", 12.5)), 474.0)
	_music_box_center = Vector3(458.0, float(heights.get("fantasy", 23.0)), 134.0)
	_lounge_center = Vector3(HaienTerrain.LOUNGE_XZ.x, float(heights.get("bay", 4.2)), HaienTerrain.LOUNGE_XZ.y)
	_lighthouse_center = Vector3(678.0, float(heights.get("harbor", 26.5)), 118.0)
	_visitor_center_pos = Vector3(419.5, float(heights.get("west_gate", HaienTerrain.WEST_GATE_Y)), 236.5)
	_west_souvenir_pos = Vector3(419.5, float(heights.get("west_gate", HaienTerrain.WEST_GATE_Y)), 283.5)

	_build_main_street_and_zone_arches(heights)
	_build_ride_courtyards_and_carousel_conservatory(heights)
	_build_aquarium_venue()
	_build_planetarium_venue()
	_build_cozy_district_venues(heights)
	_build_jellyfish_crystal_hall()
	_build_seaview_drink_lounge_pavilion()
	_flush_yuushya_batches()
	set_process(true)


func get_prompt_text() -> String:
	return _prompt_text


func get_lounge_seats() -> Array[Dictionary]:
	return _lounge_seats


func get_shop_pois() -> Array[Dictionary]:
	return _shop_pois


func get_interactive_pois() -> Dictionary:
	return {
		"lounge_bar": _lounge_bar_pos,
		"telescope": _telescope_pos,
		"wish_fountain": _wish_fountain_pos,
		"music_box": _music_box_center,
		"visitor_center": _visitor_center_pos,
		"west_souvenir": _west_souvenir_pos,
	}


func get_venue_info() -> Dictionary:
	var sx_suv := lerpf(426.0, 498.0, 1.5 / 5.0)
	var sx_caf := lerpf(426.0, 498.0, 3.5 / 5.0)
	return {
		"aquarium_center": _aquarium_center,
		"aquarium_entry": _aquarium_center + Vector3(0.0, 0.3, -15.0),
		"planetarium_center": _planetarium_center,
		"planetarium_entry": _planetarium_center + Vector3(0.0, 0.3, 12.0),
		"jellyfish_center": _jellyfish_center,
		"lounge_center": _lounge_center,
		"lounge_2f_center": _lounge_center + Vector3(0.0, 4.8, 0.0),
		"music_box_center": _music_box_center,
		"lighthouse_center": _lighthouse_center,
		"visitor_center": _visitor_center_pos,
		"west_souvenir": _west_souvenir_pos,
		"main_street_clocktower": Vector3(HaienTerrain.MAIN_STREET_MID_XZ.x, HaienTerrain.MAIN_MID_Y, HaienTerrain.MAIN_STREET_MID_XZ.y),
		"souvenir_hall": Vector3(sx_suv, HaienTerrain._main_street_y_at(sx_suv), 238.0),
		"dessert_cafe": Vector3(sx_caf, HaienTerrain._main_street_y_at(sx_caf), 282.0),
	}


func qa_trigger_planetarium_show() -> void:
	_trigger_planetarium_show()


func _build_main_street_and_zone_arches(heights: Dictionary) -> void:
	var mb := MeshLib.new()
	var wg_y := float(heights.get("west_gate", HaienTerrain.WEST_GATE_Y))

	# 0. 西正门大广场两翼功能馆（打破入口空棚：北馆游客中心 + 南馆伴手礼拍照驿站，全面敞开可步入）
	_emit_detailed_open_shop(mb, _visitor_center_pos, 10.0, 9.2, 8.2, 1.0, "castle_marble", "castle_spire_blue", "✦ 海恩院游客服务中心 ✦\n[可步入 · 领游园指南 / 开 3D 导航]", false, "concierge")
	_emit_detailed_open_shop(mb, _west_souvenir_pos, 10.0, 9.2, 8.2, -1.0, "shop_coral", "sea_tile", "✦ 海风伴手礼与拍照驿站 ✦\n[可步入 · 打卡相框 / 海风礼盒]", false, "photo")

	# 1. 海韵钟楼迎宾主街：全部 10 栋均改造为真可步入且内设丰富+斜坡无缝的欧式/和风主题店屋
	var facade_mats := ["shop_coral", "shop_brick_pale", "shop_butter", "shop_mint", "shop_brick_red"]
	var south_facade_mats := ["shop_mint", "shop_japanese", "shop_coral", "shop_brick_pale", "shop_butter"]
	var roof_mats := ["castle_spire_blue", "sea_tile", "dark_timber", "castle_spire_blue", "coral_accent"]
	var north_titles := [
		"海风明信片驿站\n[可步入盖章拍照]",
		"海风纪念品艺廊\n[可步入抽星光扭蛋]",
		"星光八音盒专卖\n[可步入切换乐章]",
		"贝壳琉璃工坊\n[可步入祈愿手作]",
		"皇冠迎宾礼宾阁\n[可步入直通城堡]",
	]
	var south_titles := [
		"海风冰淇淋冷饮\n[可步入点冰饮坐憩]",
		"潮汐海图画廊\n[可步入赏画打卡]",
		"童话发饰花帽店\n[可步入打卡试戴]",
		"海盐焦糖甜品茶屋\n[可步入叹海风下午茶]",
		"星海摄影纪念馆\n[可步入留影记录]",
	]
	var north_themes := ["photo", "souvenir", "music", "craft", "concierge"]
	var south_themes := ["cafe", "souvenir", "photo", "cafe", "music"]
	var north_roofs := ["terracotta_roof", "slate_roof", "copper_verdigris", "slate_roof", "terracotta_roof"]
	var south_roofs := ["copper_verdigris", "terracotta_roof", "slate_roof", "terracotta_roof", "slate_roof"]
	var north_heights := [8.4, 9.8, 8.8, 10.2, 9.4]
	var south_heights := [9.6, 8.2, 10.0, 8.6, 9.8]

	for i in range(5):
		var t := (float(i) + 0.5) / 5.0
		var sx := lerpf(426.0, 498.0, t)
		var sy := HaienTerrain._main_street_y_at(sx)
		var north_p := Vector3(sx, sy, 238.0)
		_emit_detailed_open_shop(mb, north_p, 13.0, 12.0, north_heights[i], 1.0, facade_mats[i], north_roofs[i], north_titles[i], true, north_themes[i])
		var south_p := Vector3(sx, sy, 282.0)
		_emit_detailed_open_shop(mb, south_p, 13.0, 12.0, south_heights[i], -1.0, south_facade_mats[i], south_roofs[i], south_titles[i], true, south_themes[i])

		# 节庆灯串立柱安置于铺间石墩缝隙并靠近行道外缘 (z=249.6..270.4)，彻底避免穿插店铺门头木招牌！
		if i < 4:
			var gx := sx + 7.2
			var gy := HaienTerrain._main_street_y_at(gx)
			_emit_festoon_span(mb, Vector3(gx, gy, 249.6), Vector3(gx, gy, 270.4), 8.4, i)
		# 街边自动贩卖机、长椅与垃圾桶（贴铺前外缘摆放，留足中央大道通行净宽）
		if i == 1:
			_add_y_prop("vending_blue", Vector3(sx - 5.2, sy, 246.2), 0.0, 0.95)
			_add_y_prop("dustbin", Vector3(sx - 3.6, sy, 246.2), 0.0, 0.95)
		elif i == 3:
			_add_y_prop("vending_red", Vector3(sx + 5.2, sy, 273.8), PI, 0.95)
			_add_y_prop("bicycle_classic", Vector3(sx + 3.2, sy, 273.6), 0.4, 0.92)
		_add_y_prop("bench_wood", Vector3(sx - 2.2, sy, 248.8), 0.0, 1.25)
		_add_y_prop("bench_wood_alt", Vector3(sx + 2.2, sy, 271.2), PI, 1.25)

	# 主街中央跨街「海韵迎宾钟楼拱门」(x=464, z=260)：石灰岩双塔基 + 精雕鎏金双面钟盘 + 深板岩尖顶与塔刹
	var ck_p := Vector3(HaienTerrain.MAIN_STREET_MID_XZ.x, HaienTerrain.MAIN_MID_Y, HaienTerrain.MAIN_STREET_MID_XZ.y)
	for sz: float in [-7.6, 7.6]:
		var tp := ck_p + Vector3(0.0, 0.0, sz)
		mb.begin("wet_stone")
		mb.box(Transform3D(Basis.IDENTITY, tp + Vector3(0, 1.4, 0)), Vector3(4.6, 2.8, 4.4), 0.35)
		mb.begin("castle_marble")
		mb.box(Transform3D(Basis.IDENTITY, tp + Vector3(0, 8.6, 0)), Vector3(4.1, 11.8, 3.9), 0.35)
		mb.begin("quartz_trim")
		mb.box(Transform3D(Basis.IDENTITY, tp + Vector3(0, 14.8, 0)), Vector3(4.7, 0.85, 4.5), 0.35)
		mb.begin("slate_roof")
		for k in range(4):
			var kw := lerpf(4.4, 1.0, float(k) / 3.5)
			mb.box(Transform3D(Basis.IDENTITY, tp + Vector3(0, 15.6 + float(k) * 1.4, 0)), Vector3(kw, 1.45, kw), 0.35)
		HaienHero.spawn_mesh(self, "castle_spire_finial", Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 0.85, 0.85)), tp + Vector3(0, 21.0, 0)), 1100.0, false, "ClockTowerFinial")
		_add_col_box(Transform3D(Basis.IDENTITY, tp + Vector3(0, 7.5, 0)), Vector3(4.4, 15.0, 4.2))
	mb.begin("white_stone")
	mb.box(Transform3D(Basis.IDENTITY, ck_p + Vector3(0, 11.0, 0)), Vector3(4.4, 2.8, 19.2), 0.35)
	mb.begin("quartz_trim")
	mb.box(Transform3D(Basis.IDENTITY, ck_p + Vector3(0, 9.55, 0)), Vector3(4.8, 0.48, 15.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, ck_p + Vector3(0, 12.6, 0)), Vector3(4.9, 0.52, 19.6), 0.35)
	mb.begin("slate_roof")
	mb.box(Transform3D(Basis.IDENTITY, ck_p + Vector3(0, 13.4, 0)), Vector3(4.2, 1.1, 16.0), 0.35)
	# 东西双面可读鎏金钟盘（铜框 + 乳白盘面 + 时分指针 + Yuushya 垂挂街灯）
	for dir_x: float in [-2.28, 2.28]:
		mb.begin("gold_brass")
		mb.ring(ck_p + Vector3(dir_x, 11.1, 0), Vector3.RIGHT, 1.55, 0.14, 24, 6)
		mb.begin("cloth_sail")
		mb.cylinder(ck_p + Vector3(dir_x - 0.08 * signf(dir_x), 11.1, 0), ck_p + Vector3(dir_x + 0.02 * signf(dir_x), 11.1, 0), 1.42, 20, true)
		mb.begin("wrought_iron")
		mb.box(Transform3D(Basis.IDENTITY, ck_p + Vector3(dir_x + 0.08 * signf(dir_x), 11.45, 0.0)), Vector3(0.10, 0.85, 0.14), 0.35)
		mb.box(Transform3D(Basis.IDENTITY, ck_p + Vector3(dir_x + 0.08 * signf(dir_x), 11.1, 0.38)), Vector3(0.10, 0.12, 0.72), 0.35)
	HaienHero.spawn_mesh(self, "arch_medallion_crest", Transform3D(Basis(Vector3.UP, 0.0).scaled(Vector3(1.1, 1.1, 1.1)), ck_p + Vector3(-2.5, 13.4, 0)), 900.0, false, "ClockArchCrestW")
	HaienHero.spawn_mesh(self, "arch_medallion_crest", Transform3D(Basis(Vector3.UP, PI).scaled(Vector3(1.1, 1.1, 1.1)), ck_p + Vector3(2.5, 13.4, 0)), 900.0, false, "ClockArchCrestE")
	_add_label(ck_p + Vector3(0, 15.2, 0), "✦ 海韵钟楼迎宾主街 ✦", 28)

	# 主街大上坡顶端「巨城 1F 正门引导牌」（紧缩可视距离，防止中景画面文字堆叠）
	var pal_y := float(heights.get("palace", 27.5))
	_add_label(Vector3(517.0, pal_y + 11.2, 260.0), "✦ 118m 海恩蔚蓝童话巨城 · 1F 皇家大厅 ✦", 28)

	# 2. 五大主题园区边界入口牌楼
	_emit_zone_arch(mb, Vector3(498.0, float(heights.get("fantasy", 23.0)) + 2.0, 218.0), Vector3(0, 0, -1), "shop_coral", "castle_spire_blue", "① 潮汐奇幻庭院\n木马宫 · 八音盒屋 · 绿篱迷宫")
	_emit_zone_arch(mb, Vector3(644.0, float(heights.get("harbor", 26.5)), 260.0), Vector3(1, 0, 0), "fortress_stone", "aqua_metal", "② 逐浪探险港湾\n过山车 · 海盗船 · 望海灯塔 · 集市")
	_emit_zone_arch(mb, Vector3(568.0, float(heights.get("canyon_up", 24.5)), 334.0), Vector3(0, 0, 1), "sea_tile", "castle_spire_blue", "③ 碧波水晶峡谷\n峡谷漂流 · 水族廊 · 水母幻境馆 · 汤池")
	_emit_zone_arch(mb, Vector3(568.0, 30.0, 106.0), Vector3(0, 0, -1), "castle_marble", "gold_brass", "④ 云境星辰高地\n星象剧场 · 飞椅 · 跳楼塔 · 玻璃咖啡屋")
	_emit_zone_arch(mb, Vector3(568.0, float(heights.get("bay", 4.2)), 524.0), Vector3(0, 0, 1), "wood_deck", "sea_tile", "⑤ 蔚蓝月牙度假湾\n2F全景玻璃饮品观海阁 · 沙滩 · 钢琴步道")

	# 3. 园区各角主题街头市集推车（主街标高严谨贴地，绝不悬空或陷地）
	var cart_spots := [
		[Vector3(446.0, HaienTerrain._main_street_y_at(446.0), 251.5), "shop_coral", "✦ 海盐冰淇淋车 ✦"],
		[Vector3(482.0, HaienTerrain._main_street_y_at(482.0), 268.5), "shop_mint", "✦ 星光气球纪念车 ✦"],
		[Vector3(506.0, pal_y, 240.0), "shop_butter", "✦ 城堡文创花车 ✦"],
		[Vector3(654.0, float(heights.get("harbor", 26.5)), 244.0), "coral_accent", "✦ 海港烤串风味摊 ✦"],
		[Vector3(564.0, float(heights.get("bay", 4.2)), 550.0), "aqua_metal", "✦ 热带海风果饮车 ✦"],
		[Vector3(608.0, float(heights.get("bay", 4.2)), 564.0), "shop_butter", "✦ 贝壳晴雨手信摊 ✦"],
	]
	for cs in cart_spots:
		_emit_market_cart(mb, cs[0], str(cs[1]), str(cs[2]))

	var mesh := mb.build(mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "HaienMainStreetAndDistrictsMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1550.0, true)
		add_child(mi)


func _build_ride_courtyards_and_carousel_conservatory(heights: Dictionary) -> void:
	var mb := MeshLib.new()

	# 1. 室内「玻璃花房双层木马宫」（Zone 1 中心：纤细铸铁框架 + 透明穹顶 + 扇贝华盖饰冠 + 樱花环抱）
	var cp := Vector3(HaienTerrain.CAROUSEL_XZ.x, float(heights.get("carousel", 23.0)), HaienTerrain.CAROUSEL_XZ.y)
	for i in range(8):
		var a := TAU * float(i) / 8.0
		var p := cp + Vector3(cos(a) * 16.2, 0.0, sin(a) * 16.2)
		mb.begin("white_stone")
		mb.cylinder(p, p + Vector3(0, 2.6, 0), 0.82, 10, true)
		mb.begin("wrought_iron")
		mb.cylinder(p + Vector3(0, 2.6, 0), p + Vector3(0, 13.5, 0), 0.48, 10, true)
		mb.begin("gold_brass")
		mb.cylinder(p + Vector3(0, 13.2, 0), p + Vector3(0, 14.1, 0), 0.82, 10, true)
		_add_col_box(Transform3D(Basis.IDENTITY, p + Vector3(0, 6.8, 0)), Vector3(1.5, 13.6, 1.5))
		_add_y_prop("hanging_cherry", p + Vector3(0, 11.4, 0) - Vector3(cos(a), 0, sin(a)) * 0.8, -a, 0.9)
		if i % 2 == 1:
			var a_next := TAU * float((i + 1) % 8) / 8.0
			var p_next := cp + Vector3(cos(a_next) * 16.2, 0.0, sin(a_next) * 16.2)
			var mid := (p + p_next) * 0.5
			var v := p_next - p
			var l := v.length()
			var fwd := v / maxf(0.01, l)
			var right := fwd.cross(Vector3.UP).normalized()
			var bs := Basis(right, Vector3.UP, -fwd)
			mb.begin("white_stone")
			mb.box(Transform3D(bs, mid + Vector3(0, 1.2, 0)), Vector3(0.65, 2.4, l), 0.35)
			mb.begin("glass_rail")
			mb.box(Transform3D(bs, mid + Vector3(0, 7.6, 0)), Vector3(0.16, 10.4, l), 0.35)
			_add_col_rail(Transform3D(bs, mid + Vector3(0, 4.0, 0)), Vector3(0.8, 8.0, l))
	mb.begin("crystal_dome")
	for ring_i in range(4):
		var r := lerpf(16.8, 3.8, float(ring_i) / 3.5)
		var y0 := 13.6 + float(ring_i) * 1.85
		mb.cylinder(cp + Vector3(0, y0, 0), cp + Vector3(0, y0 + 1.9, 0), r, 16, true)
	HaienHero.spawn_mesh(self, "castle_spire_finial", Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 1.2, 1.2)), cp + Vector3(0, 21.0, 0)), 1400.0, false, "CarouselFinial")

	# 2. 每个露天项目的独立围栏排队院落 + 入口地面引导与港湾/峡谷主题登乘站楼
	var cst_p := Vector3(HaienTerrain.COASTER_STATION_XZ.x, float(heights.get("coaster", 26.5)), HaienTerrain.COASTER_STATION_XZ.y)
	_emit_courtyard_fence(mb, cst_p, Vector2(36.0, 34.0), "west", "fortress_stone", "terracotta_roof")
	_emit_boarding_pavilion(mb, cst_p + Vector3(-13.5, 0.0, -7.5), Vector3(7.2, 6.8, 11.0), "harbor_brick", "terracotta_roof", "① 逐浪飞驰 · 海港砖石车间站")
	_add_y_prop("wooden_barrel", cst_p + Vector3(-10.2, 0.0, -2.5), 0.2, 1.0)
	_add_y_prop("crate_horiz", cst_p + Vector3(-16.5, 0.0, -11.5), 0.4, 0.95)
	_emit_entry_pad_glow(mb, cst_p + Vector3(-18.0, 0.0, 0.0))

	var pir_p := Vector3(HaienTerrain.PIRATE_XZ.x, float(heights.get("pirate", 26.5)), HaienTerrain.PIRATE_XZ.y)
	_emit_courtyard_fence(mb, pir_p, Vector2(34.0, 30.0), "west", "fortress_stone", "warm_wood")
	_emit_boarding_pavilion(mb, pir_p + Vector3(-12.5, 0.0, -7.0), Vector3(7.0, 5.8, 10.0), "sand_timber", "copper_verdigris", "⑤ 乘风帆影 · 船坞检票亭")
	_add_y_prop("wooden_barrel", pir_p + Vector3(-9.5, 0.0, -2.5), 0.5, 1.0)
	_emit_entry_pad_glow(mb, pir_p + Vector3(-17.0, 0.0, 0.0))

	var flm_p := Vector3(HaienTerrain.FLUME_STATION_XZ.x, float(heights.get("flume", 24.5)), HaienTerrain.FLUME_STATION_XZ.y)
	_emit_courtyard_fence(mb, flm_p, Vector2(30.0, 26.0), "west", "sea_tile", "sand_timber")
	_emit_boarding_pavilion(mb, flm_p + Vector3(-12.0, 0.0, -7.0), Vector3(7.0, 6.4, 10.5), "sand_timber", "copper_verdigris", "② 碧波激流 · 峡谷木构船站")
	_emit_entry_pad_glow(mb, flm_p + Vector3(-15.0, 0.0, 0.0))

	var sw_p := Vector3(HaienTerrain.SWING_XZ.x, float(heights.get("swing", 32.0)), HaienTerrain.SWING_XZ.y)
	_emit_courtyard_fence(mb, sw_p, Vector2(30.0, 30.0), "south", "white_stone", "gold_brass")
	_emit_entry_pad_glow(mb, sw_p + Vector3(0.0, 0.0, 15.0))

	var dr_p := Vector3(HaienTerrain.DROP_TOWER_XZ.x, float(heights.get("drop", 32.0)), HaienTerrain.DROP_TOWER_XZ.y)
	_emit_courtyard_fence(mb, dr_p, Vector2(28.0, 28.0), "south", "white_stone", "slate_roof")
	_emit_entry_pad_glow(mb, dr_p + Vector3(0.0, 0.0, 14.0))

	var mesh := mb.build(mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "HaienRideCourtyardsMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1500.0, true)
		add_child(mi)


func _build_cozy_district_venues(heights: Dictionary) -> void:
	var mb := MeshLib.new()
	var fan_y := float(heights.get("fantasy", 23.0))
	var har_y := float(heights.get("harbor", 26.5))
	var clow_y := float(heights.get("canyon_low", 12.5))
	var high_y := float(heights.get("highland", 32.0))
	var bay_y := float(heights.get("bay", 4.2))

	# --- Zone 1: 八音盒童话屋（可步入） + 绿篱许愿迷宫花园 + 花藤拱廊双层花泉广场 ---
	_emit_detailed_open_shop(mb, _music_box_center, 15.0, 13.0, 9.2, 1.0, "shop_coral", "castle_spire_blue", "✦ 八音盒童话玻璃屋 ✦\n[可步入 · 聆听旋转童话铃音]", true, "music")
	mb.begin("gold_brass")
	mb.cylinder(_music_box_center, _music_box_center + Vector3(0, 1.2, 0), 2.2, 14, true)
	_add_col_cyl(_body_rail, _music_box_center + Vector3(0, 0.75, 0), 2.25, 1.5)
	_music_box_rotor = Node3D.new()
	_music_box_rotor.name = "MusicBoxRotor"
	_music_box_rotor.position = _music_box_center + Vector3(0, 1.4, 0)
	var mrb := MeshLib.new()
	mrb.begin("glow_gold")
	mrb.cylinder(Vector3(0, 0, 0), Vector3(0, 2.2, 0), 0.75, 10, true)
	mrb.begin("aqua_metal")
	mrb.ring(Vector3(0, 1.6, 0), Vector3.UP, 1.45, 0.14, 16, 6)
	var mrm := mrb.build(mats)
	if mrm != null:
		var mri := MeshInstance3D.new()
		mri.mesh = mrm
		HaienMats.tag_mesh(mri, 550.0, false)
		_music_box_rotor.add_child(mri)
	add_child(_music_box_rotor)

	# Zone 1 微聚落加密：奇幻庭院双层白石喷泉广场 + 花藤长廊 + 花钟圆盘
	var z1_fnt := Vector3(488.0, fan_y, 134.0)
	_emit_tiered_fountain(mb, z1_fnt, 4.0)
	_emit_vine_pergola(mb, Vector3(466.0, fan_y, 148.0), Vector3(492.0, fan_y, 144.0), 4.6, 3.8, "castle_marble", "coral_accent")
	_emit_lounge_seat(mb, z1_fnt + Vector3(-5.5, 0.0, 2.5), Vector3(1.0, 0.0, 0.0), "奇幻喷泉畔·花荫长椅", false)
	_emit_lounge_seat(mb, z1_fnt + Vector3(5.5, 0.0, -2.0), Vector3(-1.0, 0.0, 0.0), "童话钟园·赏泉长椅", false)

	# 绿篱迷宫与中央星光许愿喷泉
	var mz := Vector3(522.0, 25.8, 146.0)
	_wish_fountain_pos = mz
	var maze_segs := [
		[Vector3(-12, 0, -10), Vector3(24, 2.0, 1.1)],
		[Vector3(-12, 0, 10), Vector3(10, 2.0, 1.1)],
		[Vector3(12, 0, 10), Vector3(10, 2.0, 1.1)],
		[Vector3(-12, 0, -10), Vector3(1.1, 2.0, 20)],
		[Vector3(12, 0, -10), Vector3(1.1, 2.0, 20)],
		[Vector3(-6, 0, -4), Vector3(12, 1.8, 1.0)],
		[Vector3(6, 0, 4), Vector3(10, 1.8, 1.0)],
	]
	for ms in maze_segs:
		var mp: Vector3 = mz + (ms[0] as Vector3) + Vector3(0, 1.0, 0)
		var msz: Vector3 = ms[1]
		mb.begin("hedge_green")
		mb.box(Transform3D(Basis.IDENTITY, mp), msz, 0.35)
		_add_col_rail(Transform3D(Basis.IDENTITY, mp), msz)
	mb.begin("sea_tile")
	mb.cylinder(mz, mz + Vector3(0, 0.85, 0), 3.2, 16, true)
	mb.begin("lagoon_water")
	mb.cylinder(mz + Vector3(0, 0.72, 0), mz + Vector3(0, 0.92, 0), 2.7, 16, true)
	mb.begin("glow_gold")
	mb.cylinder(mz + Vector3(0, 0.9, 0), mz + Vector3(0, 2.6, 0), 0.38, 10, true)
	_add_col_cyl(_body_rail, mz + Vector3(0, 0.5, 0), 3.25, 1.0)
	_add_label(mz + Vector3(0, 3.8, 0), "✦ 绿篱星光许愿池 ✦\n[E 投下愿望星币]", 34)

	# --- Zone 2: 航海望海灯塔（阶梯湿石墩基座 + 红白环带 + 挑台托架 + 锻铁灯室） ---
	var lh := _lighthouse_center
	mb.begin("wet_stone")
	mb.cylinder(lh + Vector3(0, -1.6, 0), lh + Vector3(0, 0.25, 0), 8.4, 16, true)
	mb.begin("fortress_stone")
	mb.cylinder(lh + Vector3(0, 0.2, 0), lh + Vector3(0, 2.2, 0), 5.4, 14, true)
	_add_col_box(Transform3D(Basis.IDENTITY, lh + Vector3(0, -0.5, 0)), Vector3(14.0, 1.2, 14.0))
	mb.begin("castle_marble")
	mb.cylinder(lh, lh + Vector3(0, 12.0, 0), 4.6, 14, true)
	mb.begin("terracotta_roof")
	mb.cylinder(lh + Vector3(0, 4.0, 0), lh + Vector3(0, 7.6, 0), 4.76, 14, true)
	_add_col_cyl(_body_struct, lh + Vector3(0, 7.5, 0), 4.72, 15.0)
	_add_y_prop("wooden_barrel", lh + Vector3(-5.8, 0.25, 2.8), 0.4, 1.0)
	_add_y_prop("crate_wood", lh + Vector3(-5.8, 0.25, 4.2), 0.1, 0.9)
	# 灯塔观海挑廊 + 360° 环形玻璃鎏金安全护栏（仅在西坡接入角留口）
	var deck_y := lh.y + 8.4
	mb.begin("wood_deck")
	mb.cylinder(Vector3(lh.x, deck_y - 0.3, lh.z), Vector3(lh.x, deck_y, lh.z), 7.6, 16, true)
	_add_col_cyl(_body_struct, Vector3(lh.x, deck_y - 0.15, lh.z), 7.6, 0.35)
	var entry_ang := atan2(-6.2, -6.2)
	for ri in range(32):
		var a0 := TAU * float(ri) / 32.0
		var a1 := TAU * float(ri + 1) / 32.0
		var am := (a0 + a1) * 0.5
		if absf(angle_difference(am, entry_ang)) < 0.21:
			continue
		var chord := 2.0 * 7.42 * sin(PI / 32.0) + 0.12
		var dir_r := Vector3(cos(am), 0.0, sin(am))
		var dir_t := Vector3(-sin(am), 0.0, cos(am))
		var r_xf := Transform3D(Basis(dir_r, Vector3.UP, -dir_t), Vector3(lh.x, deck_y + 0.56, lh.z) + dir_r * 7.42)
		mb.begin("glass_rail")
		mb.box(r_xf, Vector3(0.10, 1.06, chord), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(r_xf.basis, r_xf.origin + Vector3(0, 0.56, 0)), Vector3(0.18, 0.10, chord + 0.04), 0.35)
		_add_col_rail(r_xf, Vector3(0.26, 1.25, chord))
	mb.begin("glow_gold")
	mb.cylinder(lh + Vector3(0, 12.0, 0), lh + Vector3(0, 15.0, 0), 2.6, 12, true)
	mb.begin("wrought_iron")
	for wi in range(6):
		var wa := TAU * float(wi) / 6.0
		mb.cylinder(lh + Vector3(cos(wa) * 2.8, 12.0, sin(wa) * 2.8), lh + Vector3(cos(wa) * 2.8, 15.2, sin(wa) * 2.8), 0.14, 6, true)
	mb.begin("slate_roof")
	mb.cylinder(lh + Vector3(0, 15.0, 0), lh + Vector3(0, 18.2, 0), 3.6, 12, true)
	HaienHero.spawn_mesh(self, "castle_spire_finial", Transform3D(Basis.IDENTITY.scaled(Vector3(0.8, 0.8, 0.8)), lh + Vector3(0, 18.0, 0)), 1400.0, false, "LighthouseFinial")
	# 宽 2.8m 外环登塔木石斜坡道 + 转角休息平台与防坠外栏（补全鎏金顶扶手与角隅封栏）
	var l_r0 := lh + Vector3(-11.0, 0.0, 8.5)
	var l_r1 := lh + Vector3(-11.0, 4.2, -7.5)
	var l_r2 := Vector3(lh.x - 6.2, deck_y, lh.z - 6.2)
	_emit_ramp_slab(mb, l_r0, l_r1, 2.8, "wood_deck")
	mb.begin("wood_deck")
	var l_turn_xf := Transform3D(Basis.IDENTITY, Vector3(l_r1.x, l_r1.y - 0.18, l_r1.z - 0.4))
	mb.box(l_turn_xf, Vector3(3.4, 0.38, 3.4), 0.35)
	_add_col_box(l_turn_xf, Vector3(3.4, 0.38, 3.4))
	mb.begin("glass_rail")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(l_r1.x - 1.55, l_r1.y + 0.55, l_r1.z - 0.4)), Vector3(0.12, 1.05, 3.4), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(l_r1.x, l_r1.y + 0.55, l_r1.z - 1.95)), Vector3(3.2, 1.05, 0.12), 0.35)
	mb.begin("gold_brass")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(l_r1.x - 1.55, l_r1.y + 1.10, l_r1.z - 0.4)), Vector3(0.18, 0.10, 3.46), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(l_r1.x, l_r1.y + 1.10, l_r1.z - 1.95)), Vector3(3.26, 0.10, 0.18), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, Vector3(l_r1.x - 1.55, l_r1.y + 0.55, l_r1.z - 0.4)), Vector3(0.24, 1.24, 3.4))
	_add_col_rail(Transform3D(Basis.IDENTITY, Vector3(l_r1.x, l_r1.y + 0.55, l_r1.z - 1.95)), Vector3(3.2, 1.24, 0.24))
	_emit_ramp_slab(mb, l_r1, l_r2, 2.8, "wood_deck")
	_add_label(lh + Vector3(0, 19.6, 0), "✦ 航海望海灯塔观景台 ✦", 28)

	# Zone 2 微聚落加密：海员木栈集市广场（木栈地坪 + 海港木桶条纹篷 + 花树簇）
	var har_plaza := Vector3(668.0, har_y, 174.0)
	mb.begin("plaza_timber_walk")
	mb.box(Transform3D(Basis.IDENTITY, har_plaza + Vector3(0, -0.06, 0)), Vector3(36.0, 0.14, 24.0), 0.35)
	_emit_tiered_fountain(mb, har_plaza, 2.8)
	_emit_market_cart(mb, Vector3(654.0, har_y, 168.0), "sea_tile", "✦ 水手冰饮水吧车 ✦")
	_emit_market_cart(mb, Vector3(682.0, har_y, 168.0), "coral_accent", "✦ 东海贝壳工艺摊 ✦")
	_emit_market_cart(mb, Vector3(682.0, har_y, 182.0), "shop_butter", "✦ 航海老冰棍摊 ✦")
	_add_y_prop("umbrella_blue", Vector3(662.0, har_y, 168.0), 0.2, 0.95)
	_add_y_prop("umbrella_orange", Vector3(674.0, har_y, 180.0), 0.6, 0.95)
	_add_y_prop("wooden_barrel", Vector3(651.0, har_y, 170.0), 0.3, 1.0)
	_add_y_prop("wooden_barrel", Vector3(685.0, har_y, 178.0), 0.8, 1.0)
	_emit_vine_pergola(mb, Vector3(650.0, har_y, 182.0), Vector3(662.0, har_y, 182.0), 4.2, 3.6, "warm_wood", "aqua_metal")
	_emit_lounge_seat(mb, har_plaza + Vector3(-5.8, 0.0, 4.8), Vector3(1.0, 0.0, 0.0), "水手集市·海风憩座", false)
	_add_label(har_plaza + Vector3(0, 4.6, 0), "✦ 海员木栈集市广场 ✦", 24)

	# 港湾水手集市街屋 + 观海铜望远镜
	_emit_detailed_open_shop(mb, Vector3(680.0, har_y, 246.0), 13.0, 11.0, 8.8, 1.0, "fortress_stone", "sea_tile", "水手海鲜风味屋\n[可步入点饮小憩]", false, "cafe")
	_emit_detailed_open_shop(mb, Vector3(696.0, har_y, 268.0), 13.0, 11.0, 9.2, -1.0, "shop_butter", "coral_accent", "航海海图工坊\n[可步入寻宝打卡]", false, "craft")
	_telescope_pos = Vector3(706.0, har_y, 248.0)
	mb.begin("sea_tile")
	mb.cylinder(_telescope_pos, _telescope_pos + Vector3(0, 0.4, 0), 2.4, 12, true)
	mb.begin("gold_brass")
	mb.cylinder(_telescope_pos + Vector3(0, 0.4, 0), _telescope_pos + Vector3(0, 1.45, 0), 0.14, 8, true)
	mb.cylinder(_telescope_pos + Vector3(-0.3, 1.45, 0), _telescope_pos + Vector3(0.55, 1.68, 0), 0.18, 8, true)
	_add_col_cyl(_body_rail, _telescope_pos + Vector3(0, 0.55, 0), 1.15, 1.2)
	_add_label(_telescope_pos + Vector3(0, 2.8, 0), "✦ 东海观浪铜制望远镜 ✦\n[E 远眺跨海过山车与东海岛屿]", 32)

	# --- Zone 3: 暖雾星光温泉汤池露台 + 亲水贝壳雕像水景走廊 ---
	var spa := Vector3(542.0, clow_y, 472.0)
	for ti in range(3):
		var sw := 18.0 - float(ti) * 4.5
		var sy := spa.y + 0.2 + float(ti) * 0.45
		mb.begin("wood_deck")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(spa.x, sy - 0.15, spa.z)), Vector3(sw + 2.4, 0.4, sw + 2.4), 0.35)
		_add_col_box(Transform3D(Basis.IDENTITY, Vector3(spa.x, sy - 0.15, spa.z)), Vector3(sw + 2.4, 0.4, sw + 2.4))
		mb.begin("lagoon_water")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(spa.x, sy + 0.08, spa.z)), Vector3(sw - 0.4, 0.16, sw - 0.4), 0.25)
	for c_off: Vector3 in [Vector3(-9.5, 0, -9.5), Vector3(9.5, 0, -9.5), Vector3(-9.5, 0, 9.5), Vector3(9.5, 0, 9.5)]:
		var lp := spa + c_off
		mb.begin("warm_wood")
		mb.cylinder(lp, lp + Vector3(0, 2.8, 0), 0.22, 8, true)
		_add_col_cyl(_body_rail, lp + Vector3(0, 1.4, 0), 0.28, 2.8)
		mb.begin("glow_gold")
		mb.box(Transform3D(Basis.IDENTITY, lp + Vector3(0, 3.0, 0)), Vector3(0.55, 0.55, 0.55), 0.35)
	_add_label(spa + Vector3(0, 3.8, 0), "✦ 星光暖雾温泉汤池露台 ✦\n翡翠浅汤池水庭院 · 自由戏水打卡", 34)
	# Zone 3 加密水景广场与紫藤花架休憩角（避开激流落水池 x=576..600）
	_emit_tiered_fountain(mb, Vector3(592.0, clow_y, 442.0), 2.8)
	_emit_vine_pergola(mb, Vector3(514.0, clow_y, 446.0), Vector3(536.0, clow_y, 446.0), 4.4, 3.6, "sea_tile", "shop_coral")
	_emit_lounge_seat(mb, Vector3(522.0, clow_y, 452.0), Vector3(0.0, 0.0, 1.0), "水晶峡谷·亲水观景席", false)

	# --- Zone 4: 云端玻璃花房咖啡厅 + 放射石拼花日晷星象广场（彻底打破整片死灰平地！） ---
	_emit_detailed_open_shop(mb, Vector3(476.0, high_y, 82.0), 15.0, 12.0, 8.6, 1.0, "shop_mint", "copper_verdigris", "✦ 云端玻璃花房咖啡屋 ✦\n[可步入点饮 / 悬崖午后茶]", false, "cafe")
	var sun_c := Vector3(526.0, high_y, 64.0)
	mb.begin("white_stone")
	mb.cylinder(sun_c, sun_c + Vector3(0, 0.07, 0), 15.4, 24, true)
	mb.begin("plaza_warm_brick")
	mb.cylinder(sun_c, sun_c + Vector3(0, 0.11, 0), 11.4, 24, true)
	mb.begin("gold_brass")
	mb.ring(sun_c + Vector3(0, 0.13, 0), Vector3.UP, 14.6, 0.14, 28, 6)
	mb.ring(sun_c + Vector3(0, 0.14, 0), Vector3.UP, 9.8, 0.14, 24, 6)
	# 8 道放射日晷刻度石条
	for ray_i in range(8):
		var ra := float(ray_i) * PI * 0.25
		mb.begin("quartz_trim")
		mb.box(Transform3D(Basis(Vector3.UP, ra), sun_c + Vector3(cos(ra) * 9.5, 0.12, sin(ra) * 9.5)), Vector3(9.0, 0.08, 0.55), 0.35)
	_emit_tiered_fountain(mb, sun_c, 3.4)
	for qi in range(4):
		var qa := PI * 0.25 + float(qi) * PI * 0.5
		var pa := sun_c + Vector3(cos(qa - 0.18) * 10.5, 0.0, sin(qa - 0.18) * 10.5)
		var pb := sun_c + Vector3(cos(qa + 0.18) * 10.5, 0.0, sin(qa + 0.18) * 10.5)
		_emit_vine_pergola(mb, pa, pb, 3.4, 3.6, "castle_marble", "glow_gold")
		var bench_p := sun_c + Vector3(cos(qa) * 6.8, 0.0, sin(qa) * 6.8)
		_emit_lounge_seat(mb, bench_p, Vector3(-cos(qa), 0.0, -sin(qa)), "星穹高地·日晷观星座", false)
		_add_y_prop("sakura_medium", sun_c + Vector3(cos(qa) * 15.8, 0.0, sin(qa) * 15.8), qa, 1.35)
		_add_y_prop("bush_blooming", sun_c + Vector3(cos(qa + 0.28) * 13.6, 0.0, sin(qa + 0.28) * 13.6), qa, 1.1)
	_add_label(sun_c + Vector3(0, 4.6, 0), "✦ 云境星穹 · 日晷喷泉广场 ✦", 26)

	# --- Zone 5: 度假湾海滨商业街屋 + 椰林木栈夜市街（Blender 贝壳扇形舞台穹背） ---
	_emit_detailed_open_shop(mb, Vector3(506.0, bay_y, 536.0), 14.0, 11.0, 8.4, 1.0, "sand_timber", "terracotta_roof", "椰风热带果饮吧\n[可步入点鲜榨果饮]", false, "cafe")
	_emit_detailed_open_shop(mb, Vector3(548.0, bay_y, 536.0), 14.0, 11.0, 8.8, 1.0, "shop_butter", "terracotta_roof", "海岸贝壳冲浪手信屋\n[可步入抽限定扭蛋]", false, "souvenir")
	_emit_detailed_open_shop(mb, Vector3(676.0, bay_y, 540.0), 14.0, 11.0, 9.4, 1.0, "shop_mint", "copper_verdigris", "东海帆影咖啡驿站\n[可步入观日品茶]", false, "cafe")
	# 贝壳海风舞台 (534, 4.2, 564) —— 替换为 Blender shell_stage_canopy 放射贝壳扇穹
	var stg_c := Vector3(534.0, bay_y, 564.0)
	mb.begin("plaza_timber_walk")
	mb.cylinder(stg_c, stg_c + Vector3(0, 0.26, 0), 4.9, 14, true)
	mb.begin("gold_brass")
	mb.ring(stg_c + Vector3(0, 0.28, 0), Vector3.UP, 4.85, 0.12, 20, 6)
	_add_col_cyl(_body_struct, stg_c + Vector3(0, 0.13, 0), 4.9, 0.26)
	for sa_i in range(-2, 3):
		var sa := float(sa_i) * 0.36 - PI * 0.5
		var sp := stg_c + Vector3(cos(sa) * 4.2, 0.24, sin(sa) * 4.2)
		mb.begin("white_stone")
		mb.cylinder(sp, sp + Vector3(0, 3.3, 0), 0.24, 6, true)
		_add_col_cyl(_body_rail, sp + Vector3(0, 1.7, 0), 0.28, 3.3)
	HaienHero.spawn_mesh(self, "shell_stage_canopy", Transform3D(Basis.IDENTITY, stg_c), 950.0, true, "ShellStageCanopy")
	_emit_lounge_seat(mb, stg_c + Vector3(-2.6, 0, 5.4), Vector3(0, 0, -1), "贝壳舞台·雅听前排席 A", false)
	_emit_lounge_seat(mb, stg_c + Vector3(2.6, 0, 5.4), Vector3(0, 0, -1), "贝壳舞台·雅听前排席 B", false)
	_add_label(stg_c + Vector3(0, 5.6, 0), "✦ 贝壳星光音律舞台 ✦", 24)
	# 双座沙滩帆布茅草凉亭 (496, 566) & (652, 568)
	for cb_p: Vector3 in [Vector3(496.0, bay_y, 566.0), Vector3(652.0, bay_y, 568.0)]:
		mb.begin("wood_deck")
		mb.box(Transform3D(Basis.IDENTITY, cb_p + Vector3(0, 0.12, 0)), Vector3(5.2, 0.24, 5.2), 0.35)
		_add_col_box(Transform3D(Basis.IDENTITY, cb_p + Vector3(0, 0.12, 0)), Vector3(5.2, 0.24, 5.2))
		for sx: float in [-2.2, 2.2]:
			for sz: float in [-2.2, 2.2]:
				mb.begin("warm_wood")
				mb.cylinder(cb_p + Vector3(sx, 0, sz), cb_p + Vector3(sx, 3.2, sz), 0.16, 6, true)
				_add_col_cyl(_body_rail, cb_p + Vector3(sx, 1.6, sz), 0.22, 3.2)
		mb.begin("cloth_sail")
		mb.box(Transform3D(Basis.IDENTITY, cb_p + Vector3(0, 3.3, 0)), Vector3(5.8, 0.35, 5.8), 0.35)
		_emit_lounge_seat(mb, cb_p + Vector3(0, 0.24, -0.6), Vector3(0, 0, 1), "月牙海风凉亭·惬意长座", false)
	# 热气球彩灯打卡拱门 (554, 4.2, 558)
	var arc_p := Vector3(554.0, bay_y, 558.0)
	for sx: float in [-2.8, 2.8]:
		mb.begin("shop_butter")
		mb.cylinder(arc_p + Vector3(sx, 0, 0), arc_p + Vector3(sx, 4.6, 0), 0.28, 8, true)
		_add_col_cyl(_body_rail, arc_p + Vector3(sx, 2.3, 0), 0.34, 4.6)
	mb.begin("glow_coral")
	mb.box(Transform3D(Basis.IDENTITY, arc_p + Vector3(0, 4.7, 0)), Vector3(6.4, 0.65, 0.65), 0.35)
	_add_label(arc_p + Vector3(0, 5.6, 0), "✦ 热气球海风打卡门 ✦", 28)

	for fi in range(6):
		_emit_festoon_span(mb, Vector3(486.0 + float(fi) * 32.0, bay_y, 546.0), Vector3(486.0 + float(fi) * 32.0, bay_y, 568.0), 6.2, fi)

	var mesh := mb.build(mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "HaienCozyDistrictVenuesMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1400.0, true)
		add_child(mi)


func _build_jellyfish_crystal_hall() -> void:
	# 纯室内大型场馆：「荧光水母水晶幻境馆」——彻底修复前庭广场与主厅圆盘共面 Z-fighting，换装 Blender 铜绿分瓣穹顶！
	var c := _jellyfish_center
	var mb := MeshLib.new()
	mb.begin("plaza_slate")
	# 前庭圆台严格偏西并降 0.08m，与主圆厅地面零重叠无 Z-fighting！
	mb.cylinder(c + Vector3(-19.5, -0.45, 0.0), c + Vector3(-19.5, -0.08, 0.0), 7.8, 16, true)
	_emit_vine_pergola(mb, c + Vector3(-21.0, -0.06, -9.5), c + Vector3(-15.0, -0.06, -9.5), 3.6, 3.6, "sea_tile", "glow_aqua")
	_emit_lounge_seat(mb, c + Vector3(-19.0, -0.06, 9.5), Vector3(1.0, 0.0, -0.4), "水母幻境庭前·观泉座", false)
	mb.begin("wet_stone")
	mb.cylinder(c + Vector3(0, -0.55, 0), c + Vector3(0, -0.10, 0), 14.4, 20, true)
	mb.begin("plaza_slate")
	mb.cylinder(c + Vector3(0, -0.10, 0), c + Vector3(0, 0.02, 0), 13.6, 20, true)
	_add_col_box(Transform3D(Basis.IDENTITY, c + Vector3(0, -0.35, 0)), Vector3(25.0, 0.7, 25.0))
	mb.begin("copper_verdigris")
	mb.cylinder(c + Vector3(0, 0.02, 0), c + Vector3(0, 0.14, 0), 7.2, 16, true)

	for i in range(16):
		var a0 := TAU * float(i) / 16.0
		var a1 := TAU * float(i + 1) / 16.0
		var am := (a0 + a1) * 0.5
		if sin(am) > 0.82 or cos(am) < -0.82:
			continue
		var p0 := c + Vector3(cos(a0) * 12.6, 0, sin(a0) * 12.6)
		var p1 := c + Vector3(cos(a1) * 12.6, 0, sin(a1) * 12.6)
		var mid := (p0 + p1) * 0.5
		var v := p1 - p0
		var l := v.length()
		var fwd := v / maxf(0.01, l)
		var right := fwd.cross(Vector3.UP).normalized()
		var bs := Basis(right, Vector3.UP, -fwd)
		mb.begin("white_stone" if i % 2 == 0 else "copper_verdigris")
		mb.box(Transform3D(bs, mid + Vector3(0, 4.1, 0)), Vector3(0.95, 8.2, l + 0.3), 0.35)
		mb.begin("quartz_trim")
		mb.cylinder(p0, p0 + Vector3(0, 8.3, 0), 0.52, 8, true)
		_add_col_box(Transform3D(bs, mid + Vector3(0, 4.1, 0)), Vector3(1.1, 8.2, l + 0.3))
	# 分瓣铜绿穹顶壳体 (Blender hero mesh) 取代圆柱千层饼
	HaienHero.spawn_mesh(self, "jellyfish_dome_shell", Transform3D(Basis.IDENTITY.scaled(Vector3(0.96, 0.96, 0.96)), c + Vector3(0, 8.15, 0)), 1350.0, true, "JellyfishHeroDome")
	mb.begin("glow_aqua")
	mb.ring(c + Vector3(0, 8.25, 0), Vector3.UP, 12.6, 0.20, 24, 6)

	var jm := mb.build(mats)
	if jm != null:
		var jmi := MeshInstance3D.new()
		jmi.name = "HaienJellyfishHallMesh"
		jmi.mesh = jm
		HaienMats.tag_mesh(jmi, 1250.0, true)
		add_child(jmi)

	# 14 只优雅律动发光水母悬浮厅内
	for ji in range(14):
		var jn := Node3D.new()
		jn.name = "Jellyfish_%d" % ji
		var jb := MeshLib.new()
		var mat_k := "glow_aqua" if ji % 2 == 0 else "glow_coral"
		jb.begin(mat_k)
		var sc := 0.85 if ji < 5 else 0.52
		jb.cylinder(Vector3(0, 0, 0), Vector3(0, 0.7 * sc, 0), 1.15 * sc, 10, true)
		jb.begin("glow_gold")
		for ti in range(4):
			var ta := TAU * float(ti) / 4.0
			jb.cylinder(Vector3(cos(ta) * 0.45 * sc, 0, sin(ta) * 0.45 * sc), Vector3(cos(ta) * 0.35 * sc, -1.6 * sc, sin(ta) * 0.35 * sc), 0.07 * sc, 5, true)
		var jmesh := jb.build(mats)
		if jmesh != null:
			var jmi2 := MeshInstance3D.new()
			jmi2.mesh = jmesh
			HaienMats.tag_mesh(jmi2, 420.0, false)
			jn.add_child(jmi2)
		add_child(jn)
		var ang := TAU * float(ji) / 14.0
		var rad := 3.5 + float(ji % 3) * 2.2
		_jellyfish_nodes.append({
			"node": jn,
			"base": c + Vector3(cos(ang) * rad, 3.6 + float(ji % 4) * 1.1, sin(ang) * rad),
			"phase": float(ji) * 0.75,
			"amp": 0.65,
		})

	_add_label(c + Vector3(0, 10.6, 13.0), "✦ 荧光水母水晶幻境馆 ✦", 28)


func _build_seaview_drink_lounge_pavilion() -> void:
	# 二层全海景落地玻璃幕墙饮品休息馆「海汐冰饮观海阁」
	# 位置: Zone 5 度假湾临海主道旁 (626, 4.2, 550)，w=22, d=18, 1F y=4.2, 2F y=9.0 (+4.8m 远高于南围墙 8.2m!), 屋顶 y=14.0
	var c := _lounge_center
	var w := 22.0
	var d := 18.0
	var y1 := c.y
	var y2 := c.y + 4.8
	var y_roof := y2 + 5.0
	var mb := MeshLib.new()

	# 1F 地基平台与外挑 2.5m 绕周木饰面休憩挑廊
	mb.begin("white_stone")
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(0, -1.8, 0)), Vector3(w + 5.6, 3.6, d + 5.6), 0.35)
	mb.begin("wood_deck")
	var fl1_xf := Transform3D(Basis.IDENTITY, c + Vector3(0, -0.22, 0))
	mb.box(fl1_xf, Vector3(w + 5.0, 0.44, d + 5.0), 0.35)
	_add_col_box(fl1_xf, Vector3(w + 5.0, 0.44, d + 5.0))

	# 1F 外周细柱廊与 5.6m 宽三向迎宾入口（东墙设 1F 水吧外景落玻璃窗，西/南/北三向敞开入店）
	for sx: float in [-w * 0.5, -5.5, 0.0, 5.5, w * 0.5]:
		for sz: float in [-d * 0.5, d * 0.5]:
			mb.begin("castle_marble")
			mb.cylinder(Vector3(c.x + sx, y1, c.z + sz), Vector3(c.x + sx, y2, c.z + sz), 0.34, 8, true)
			_add_col_box(Transform3D(Basis.IDENTITY, Vector3(c.x + sx, y1 + 2.4, c.z + sz)), Vector3(0.75, 4.8, 0.75))
	# 1F 西北角/东北角/东南角半矮砌石裙墙（留出宽门洞 x∈[-3.2, 3.2], z∈[-3.2, 3.2]）
	mb.begin("castle_marble")
	for wall_seg in [
		[Vector3(-w * 0.5, y1 + 0.55, -5.8), Vector3(0.45, 1.1, 6.2)],
		[Vector3(-w * 0.5, y1 + 0.55, 5.8), Vector3(0.45, 1.1, 6.2)],
		[Vector3(w * 0.5, y1 + 2.4, 0.0), Vector3(0.45, 4.8, d)],
		[Vector3(-6.8, y1 + 0.55, d * 0.5), Vector3(8.2, 1.1, 0.45)],
		[Vector3(6.8, y1 + 0.55, d * 0.5), Vector3(8.2, 1.1, 0.45)],
		[Vector3(-6.8, y1 + 0.55, -d * 0.5), Vector3(8.2, 1.1, 0.45)],
		[Vector3(6.8, y1 + 0.55, -d * 0.5), Vector3(8.2, 1.1, 0.45)],
	]:
		var wxf := Transform3D(Basis.IDENTITY, c + (wall_seg[0] as Vector3))
		mb.box(wxf, wall_seg[1] as Vector3, 0.35)
		_add_col_box(wxf, wall_seg[1] as Vector3)

	# 1F 海盐特调冰饮吧台（西北内角：弧形白理石吧台 + 发光冷饮柜 + 3 张高脚凳 + 完整 Layer-2 碰撞）
	var bar_c := c + Vector3(-5.8, 0.0, -4.5)
	_lounge_bar_pos = bar_c + Vector3(0.0, 0.0, 2.2)
	mb.begin("castle_marble")
	mb.box(Transform3D(Basis.IDENTITY, bar_c + Vector3(0, 0.62, 0)), Vector3(6.8, 1.24, 1.45), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, bar_c + Vector3(3.1, 0.62, -1.6)), Vector3(1.3, 1.24, 3.6), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, bar_c + Vector3(0, 0.65, 0)), Vector3(6.9, 1.3, 1.6))
	_add_col_rail(Transform3D(Basis.IDENTITY, bar_c + Vector3(3.1, 0.65, -1.6)), Vector3(1.4, 1.3, 3.7))
	mb.begin("aquarium_glass")
	mb.box(Transform3D(Basis.IDENTITY, bar_c + Vector3(-0.8, 1.65, -2.5)), Vector3(5.2, 2.1, 0.9), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, bar_c + Vector3(-0.8, 1.4, -2.5)), Vector3(5.3, 2.4, 1.0))
	mb.begin("glow_aqua")
	mb.box(Transform3D(Basis.IDENTITY, bar_c + Vector3(-0.8, 1.65, -2.5)), Vector3(4.8, 1.7, 0.55), 0.35)
	mb.begin("glow_coral")
	mb.box(Transform3D(Basis.IDENTITY, bar_c + Vector3(0.0, 2.85, 0.0)), Vector3(4.6, 0.32, 0.35), 0.35)
	for si in range(3):
		mb.begin("gold_brass")
		mb.cylinder(bar_c + Vector3(-2.0 + float(si) * 2.0, 0, 1.3), bar_c + Vector3(-2.0 + float(si) * 2.0, 0.78, 1.3), 0.28, 8, true)
		_add_col_cyl(_body_rail, bar_c + Vector3(-2.0 + float(si) * 2.0, 0.42, 1.3), 0.32, 0.84)

	# 1F 室内外 4 组休憩座（西走廊、南露台、中厅软座）
	var seats_1f := [
		["1F 冰饮雅座·东厅", c + Vector3(5.4, 0, 4.0), Vector3(-1, 0, 0)],
		["1F 南岸海风回廊座", c + Vector3(-5.0, 0, d * 0.5 + 1.4), Vector3(0, 0, 1)],
		["1F 南侧咖啡双人座", c + Vector3(5.0, 0, d * 0.5 + 1.4), Vector3(0, 0, 1)],
		["1F 树荫休闲雅座", c + Vector3(-w * 0.5 - 1.4, 0, 4.2), Vector3(-1, 0, 0)],
	]
	for s1 in seats_1f:
		_emit_lounge_seat(mb, s1[1] as Vector3, s1[2] as Vector3, str(s1[0]), false)

	# 1F -> 2F 双跑折返舒适木梯（15.9° 连续斜坡 + 中间休息平台护栏 + 2F 梯井完整实体防坠护栏）
	var stair_bot := Vector3(c.x + 1.4, y1, c.z - 7.0)
	var stair_mid := Vector3(c.x + 9.4, y1 + 2.4, c.z - 7.0)
	var stair_turn := Vector3(c.x + 9.4, y1 + 2.4, c.z - 4.2)
	var stair_top := Vector3(c.x + 1.4, y2, c.z - 4.2)
	_emit_ramp_slab(mb, stair_bot, stair_mid, 2.1, "wood_deck")
	mb.begin("wood_deck")
	var mid_xf := Transform3D(Basis.IDENTITY, Vector3(c.x + 9.6, y1 + 2.22, c.z - 5.6))
	mb.box(mid_xf, Vector3(2.8, 0.36, 5.2), 0.35)
	_add_col_box(mid_xf, Vector3(2.8, 0.36, 5.2))
	# 中间休息平台北/南/东三侧防坠护栏（西侧接入两跑楼梯）
	mb.begin("glass_rail")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 9.6, y1 + 2.95, c.z - 8.15)), Vector3(2.8, 1.1, 0.14), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 9.6, y1 + 2.95, c.z - 3.05)), Vector3(2.8, 1.1, 0.14), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 10.75, y1 + 2.95, c.z - 5.6)), Vector3(0.14, 1.1, 5.1), 0.35)
	mb.begin("gold_brass")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 9.6, y1 + 3.53, c.z - 8.15)), Vector3(2.88, 0.10, 0.20), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 9.6, y1 + 3.53, c.z - 3.05)), Vector3(2.88, 0.10, 0.20), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 10.75, y1 + 3.53, c.z - 5.6)), Vector3(0.20, 0.10, 5.18), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, Vector3(c.x + 9.6, y1 + 2.95, c.z - 8.15)), Vector3(2.88, 1.22, 0.26))
	_add_col_rail(Transform3D(Basis.IDENTITY, Vector3(c.x + 9.6, y1 + 2.95, c.z - 3.05)), Vector3(2.88, 1.22, 0.26))
	_add_col_rail(Transform3D(Basis.IDENTITY, Vector3(c.x + 10.75, y1 + 2.95, c.z - 5.6)), Vector3(0.26, 1.22, 5.18))
	_emit_ramp_slab(mb, stair_turn, stair_top, 2.1, "wood_deck")
	# 2F 梯井南侧一直延至东墙 (x=c.x+1.2..c.x+11.0) 与西侧北段防跌护栏（仅留 z∈[-5.25..-3.15] 上楼梯口）
	mb.begin("glass_rail")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 6.1, y2 + 0.58, c.z - 2.9)), Vector3(9.8, 1.1, 0.14), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, Vector3(c.x + 6.1, y2 + 0.58, c.z - 2.9)), Vector3(9.8, 1.22, 0.26))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 1.4, y2 + 0.58, c.z - 7.1)), Vector3(0.14, 1.1, 3.6), 0.35)
	mb.begin("gold_brass")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 6.1, y2 + 1.16, c.z - 2.9)), Vector3(9.9, 0.10, 0.20), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 1.4, y2 + 1.16, c.z - 7.1)), Vector3(0.20, 0.10, 3.7), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, Vector3(c.x + 1.4, y2 + 0.58, c.z - 7.1)), Vector3(0.26, 1.22, 3.7))

	# 2F 拼花暖木观景楼板（精确避让北东梯井 x∈[1.4..10.8], z∈[-8.4..-3.0]）
	var f2 := Vector3(c.x, y2, c.z)
	var floor2_slabs := [
		# 西半整块地板 x ∈ [-11..+1.4]
		[Vector3(-4.8, -0.20, 0.0), Vector3(12.4, 0.40, d)],
		# 东半南区（避开梯井 z ∈ [-3.0..+9.0]）
		[Vector3(6.2, -0.20, 3.0), Vector3(9.6, 0.40, 12.0)],
		# 南侧向南外挑 3.4m 全海景露天阳台
		[Vector3(0.0, -0.20, d * 0.5 + 1.7), Vector3(15.0, 0.40, 3.4)],
	]
	mb.begin("wood_deck")
	for sl in floor2_slabs:
		var slxf := Transform3D(Basis.IDENTITY, f2 + (sl[0] as Vector3))
		mb.box(slxf, sl[1] as Vector3, 0.35)
		_add_col_box(slxf, sl[1] as Vector3)

	# 2F 四周巨幅落地通透玻璃幕墙！（极低 0.35m 白石防摔槛在 Layer 1，4.15m 整幅幕墙玻璃+细金属立柱在 Layer 2）
	var wall_runs := [
		# 北幕墙、西幕墙、东幕墙（全部连续巨幅落地玻璃！）
		[Vector3(f2.x - w * 0.5, y2, f2.z - d * 0.5), Vector3(f2.x + w * 0.5, y2, f2.z - d * 0.5), true],
		[Vector3(f2.x - w * 0.5, y2, f2.z - d * 0.5), Vector3(f2.x - w * 0.5, y2, f2.z + d * 0.5), true],
		[Vector3(f2.x + w * 0.5, y2, f2.z - d * 0.5), Vector3(f2.x + w * 0.5, y2, f2.z + d * 0.5), true],
		# 南侧幕墙（中间留 4.8m 敞开移门通向海景挑空露台）
		[Vector3(f2.x - w * 0.5, y2, f2.z + d * 0.5), Vector3(f2.x - 2.4, y2, f2.z + d * 0.5), true],
		[Vector3(f2.x + 2.4, y2, f2.z + d * 0.5), Vector3(f2.x + w * 0.5, y2, f2.z + d * 0.5), true],
	]
	for wr in wall_runs:
		var a: Vector3 = wr[0]
		var b: Vector3 = wr[1]
		var v := b - a
		var l := v.length()
		var fwd := v / maxf(0.01, l)
		var right := fwd.cross(Vector3.UP).normalized()
		var bs := Basis(right, Vector3.UP, -fwd)
		var mid := (a + b) * 0.5
		# 0.35m 实体白石防跌槛 (Layer 1)
		mb.begin("castle_marble")
		mb.box(Transform3D(bs, mid + Vector3(0, 0.18, 0)), Vector3(0.36, 0.36, l), 0.35)
		_add_col_box(Transform3D(bs, mid + Vector3(0, 0.18, 0)), Vector3(0.4, 0.4, l))
		# 4.2m 整面巨幅海景玻璃幕墙 (Layer 2: 玩家绝对出不去，相机 SpringArm 完全无感穿窗看海！)
		mb.begin("lounge_curtain_glass")
		mb.box(Transform3D(bs, mid + Vector3(0, 2.45, 0)), Vector3(0.10, 4.15, l), 0.35)
		_add_col_rail(Transform3D(bs, mid + Vector3(0, 2.45, 0)), Vector3(0.28, 4.2, l))
		# 每 4.4m 一根极细香槟金铝合金落地窗框立柱
		var segs := maxi(1, roundi(l / 4.4))
		mb.begin("steel_white")
		for pi in range(segs + 1):
			var mp := a.lerp(b, float(pi) / float(segs))
			mb.box(Transform3D(bs, mp + Vector3(0, 2.5, 0)), Vector3(0.24, 4.9, 0.24), 0.35)
		# 幕墙顶框压檐
		mb.begin("gold_brass")
		mb.box(Transform3D(bs, mid + Vector3(0, 4.82, 0)), Vector3(0.45, 0.36, l + 0.3), 0.35)

	# 2F 南挑空海景阳台透明护栏
	var bal_z := f2.z + d * 0.5 + 3.4
	for br in [
		[Vector3(f2.x - 7.5, y2, f2.z + d * 0.5), Vector3(f2.x - 7.5, y2, bal_z)],
		[Vector3(f2.x + 7.5, y2, f2.z + d * 0.5), Vector3(f2.x + 7.5, y2, bal_z)],
		[Vector3(f2.x - 7.5, y2, bal_z), Vector3(f2.x + 7.5, y2, bal_z)],
	]:
		var ba: Vector3 = br[0]
		var bb: Vector3 = br[1]
		var bv := bb - ba
		var bl := bv.length()
		var bfwd := bv / maxf(0.01, bl)
		var bright := bfwd.cross(Vector3.UP).normalized()
		var bbs := Basis(bright, Vector3.UP, -bfwd)
		var bmid := (ba + bb) * 0.5
		mb.begin("glass_rail")
		mb.box(Transform3D(bbs, bmid + Vector3(0, 0.56, 0)), Vector3(0.10, 1.12, bl), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(bbs, bmid + Vector3(0, 1.16, 0)), Vector3(0.18, 0.10, bl), 0.35)
		_add_col_rail(Transform3D(bbs, bmid + Vector3(0, 0.62, 0)), Vector3(0.24, 1.25, bl))

	# 2F 轻盈木格栅天窗穹顶屋盖 + 环形水晶枝灯（置 Layer 2 室内绝不压低第三人称镜头）
	mb.begin("castle_marble")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x, y_roof + 0.25, c.z - 6.6)), Vector3(w + 1.8, 0.48, 5.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x, y_roof + 0.25, c.z + 6.6)), Vector3(w + 1.8, 0.48, 5.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x - 8.2, y_roof + 0.25, c.z)), Vector3(6.2, 0.48, 8.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 8.2, y_roof + 0.25, c.z)), Vector3(6.2, 0.48, 8.2), 0.35)
	mb.begin("lounge_curtain_glass")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x, y_roof + 0.45, c.z)), Vector3(11.4, 0.28, 9.0), 0.35)
	mb.begin("warm_wood")
	for bi in range(-2, 3):
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + float(bi) * 2.4, y_roof + 0.32, c.z)), Vector3(0.20, 0.24, 9.2), 0.35)
	mb.begin("copper_verdigris")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x, y_roof + 0.68, c.z)), Vector3(w + 2.4, 0.38, d + 2.4), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, Vector3(c.x, y_roof + 0.35, c.z)), Vector3(w + 2.0, 0.55, d + 2.0))
	mb.begin("glow_gold")
	mb.ring(Vector3(c.x - 3.0, y_roof - 0.65, c.z), Vector3.UP, 2.4, 0.14, 24, 6)

	# 1F / 2F 海汐吧台与观景咖啡厅 Yuushya 精致陈设
	_add_y_prop("coffee_machine", bar_c + Vector3(-1.4, 1.24, 0.0), 0.0, 0.92)
	_add_y_prop("milktea_cup", bar_c + Vector3(0.4, 1.24, 0.2), 0.2, 1.0)
	_add_y_prop("seasalt_tea_cup", bar_c + Vector3(1.4, 1.24, -0.1), -0.3, 1.0)
	_add_y_prop("chocolate_cake", bar_c + Vector3(3.1, 1.24, -1.4), 0.0, 0.95)
	_add_y_prop("couch_blue_mid", Vector3(c.x - 6.2, y2, c.z + 2.2), 0.0, 1.05)
	_add_y_prop("potted_blue_orchid", Vector3(c.x - 9.2, y2, c.z - 7.0), 0.3, 0.95)
	_add_y_prop("ceiling_lamp_round", Vector3(c.x - 4.0, y_roof - 0.25, c.z + 2.0), 0.0, 1.0)
	_add_y_prop("ceiling_lamp_round", Vector3(c.x + 5.0, y_roof - 0.25, c.z + 2.0), 0.0, 1.0)

	# 2F 围绕四周巨幅落地玻璃幕墙的 8 处绝美看海落座点（全可按 [E] 坐下 360° 观海）
	var seats_2f := [
		["2F 南海景幕墙·沙发雅座 A", Vector3(c.x - 6.2, y2, c.z + d * 0.5 - 2.0), Vector3(0, 0, 1)],
		["2F 南海景幕墙·沙发雅座 B", Vector3(c.x + 6.2, y2, c.z + d * 0.5 - 2.0), Vector3(0, 0, 1)],
		["2F 东海日出幕墙·观景吧座 A", Vector3(c.x + w * 0.5 - 2.0, y2, c.z + 2.5), Vector3(1, 0, 0)],
		["2F 东海日出幕墙·观景吧座 B", Vector3(c.x + w * 0.5 - 2.0, y2, c.z - 2.5), Vector3(1, 0, 0)],
		["2F 西落日幕墙·摇椅茶座 A", Vector3(c.x - w * 0.5 + 2.0, y2, c.z - 2.8), Vector3(-1, 0, 0)],
		["2F 西落日幕墙·摇椅茶座 B", Vector3(c.x - w * 0.5 + 2.0, y2, c.z + 2.8), Vector3(-1, 0, 0)],
		["2F 北眺巨城幕墙·星空双人座", Vector3(c.x - 4.2, y2, c.z - d * 0.5 + 2.0), Vector3(0, 0, -1)],
		["2F 海景露天挑台·拂风雅座", Vector3(c.x, y2, c.z + d * 0.5 + 1.8), Vector3(0, 0, 1)],
	]
	for s2 in seats_2f:
		_emit_lounge_seat(mb, s2[1] as Vector3, s2[2] as Vector3, str(s2[0]), true)

	var lm := mb.build(mats)
	if lm != null:
		var lmi := MeshInstance3D.new()
		lmi.name = "HaienSeaviewDrinkLoungeMesh"
		lmi.mesh = lm
		HaienMats.tag_mesh(lmi, 1550.0, true)
		add_child(lmi)

	_add_label(c + Vector3(0, 10.6, -d * 0.5 - 0.8), "✦ 海汐冰饮观海阁 · 2F 全海景 ✦", 26)
	_add_label(_lounge_bar_pos + Vector3(0, 2.8, -1.5), "✦ 海盐冰饮吧台 [E] ✦", 22)
	_add_label(Vector3(c.x + 1.4, y1 + 3.2, c.z - 5.6), "↑ 登 2F 全海景大厅", 22)


func _emit_lounge_seat(mb: MeshLib, pos: Vector3, look_dir: Vector3, title: String, is_2f: bool) -> void:
	var f := Vector3(look_dir.x, 0, look_dir.z).normalized()
	var r := f.cross(Vector3.UP).normalized()
	var bs := Basis(r, Vector3.UP, -f)
	mb.begin("warm_wood")
	mb.box(Transform3D(bs, pos + Vector3(0, 0.25, 0)), Vector3(1.65, 0.44, 0.88), 0.35)
	mb.begin("shop_cream" if mats.has("shop_cream") else ("cloth_sail" if is_2f else "coral_accent"))
	mb.box(Transform3D(bs, pos + Vector3(0, 0.48, 0) - f * 0.05), Vector3(1.55, 0.16, 0.78), 0.35)
	mb.box(Transform3D(bs, pos + Vector3(0, 0.82, 0) - f * 0.38), Vector3(1.55, 0.58, 0.18), 0.35)
	_add_col_rail(Transform3D(bs, pos + Vector3(0, 0.48, 0) - f * 0.08), Vector3(1.68, 0.96, 0.90))
	mb.begin("castle_marble")
	mb.cylinder(pos + f * 0.95, pos + f * 0.95 + Vector3(0, 0.72, 0), 0.44, 10, true)
	_add_col_cyl(_body_rail, pos + f * 0.95 + Vector3(0, 0.40, 0), 0.46, 0.80)
	_lounge_seats.append({
		"name": title,
		"pos": pos + Vector3(0, 0.65, 0),
		"look_dir": f,
		"exit": pos - f * 1.45 + Vector3(0, 0.25, 0),
	})


func _build_aquarium_venue() -> void:
	# 纯室内可步入场馆：「深蓝潮汐水晶水族廊」（玻璃壁/顶放 Layer 2，外墙/外柱/地板/门楣放 Layer 1）
	var c := _aquarium_center
	var mb := MeshLib.new()

	mb.begin("plaza_stone")
	var fl_xf := Transform3D(Basis.IDENTITY, c + Vector3(0, -0.35, 0))
	mb.box(fl_xf, Vector3(18.0, 0.7, 35.0), 0.35)
	_add_col_box(fl_xf, Vector3(18.0, 0.7, 35.0))

	for sx: float in [-1.0, 1.0]:
		var wall_x := c.x + 8.6 * sx
		mb.begin("castle_spire_blue")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(wall_x, c.y + 5.2, c.z)), Vector3(1.2, 10.4, 34.4), 0.35)
		_add_col_box(Transform3D(Basis.IDENTITY, Vector3(wall_x, c.y + 5.2, c.z)), Vector3(1.3, 10.4, 34.4))
		mb.begin("aquarium_glass")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 4.8 * sx, c.y + 4.4, c.z)), Vector3(0.22, 8.6, 32.0), 0.35)
		_add_col_rail(Transform3D(Basis.IDENTITY, Vector3(c.x + 4.8 * sx, c.y + 4.4, c.z)), Vector3(0.4, 8.6, 32.0))
		mb.begin("lagoon_water")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x + 6.4 * sx, c.y + 4.2, c.z)), Vector3(2.8, 7.8, 31.4), 0.25)
		for zi in range(-2, 3):
			var cz := c.z + float(zi) * 6.4
			mb.begin("glow_coral" if zi % 2 == 0 else "glow_aqua")
			mb.cylinder(Vector3(c.x + 6.6 * sx, c.y + 0.2, cz), Vector3(c.x + 6.6 * sx, c.y + 2.8 + float(abs(zi)) * 0.5, cz), 0.65, 8, true)

	mb.begin("aquarium_glass")
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(0, 9.6, 0)), Vector3(16.6, 0.45, 34.0), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, c + Vector3(0, 9.6, 0)), Vector3(16.6, 0.50, 34.0))
	mb.begin("castle_marble")
	for zi in range(-3, 4):
		var cz := c.z + float(zi) * 5.4
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x, c.y + 9.9, cz)), Vector3(18.6, 0.85, 0.9), 0.35)
		for sx: float in [-1.0, 1.0]:
			mb.cylinder(Vector3(c.x + 9.0 * sx, c.y, cz), Vector3(c.x + 9.0 * sx, c.y + 10.4, cz), 0.55, 8, true)
			_add_col_cyl(_body_struct, Vector3(c.x + 9.0 * sx, c.y + 5.2, cz), 0.60, 10.4)

	for sz: float in [-1.0, 1.0]:
		var ez := c.z + 17.2 * sz
		mb.begin("castle_marble")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x, c.y + 9.2, ez)), Vector3(18.8, 3.2, 1.6), 0.35)
		_add_col_box(Transform3D(Basis.IDENTITY, Vector3(c.x, c.y + 9.2, ez)), Vector3(18.8, 3.2, 1.6))
		mb.begin("sea_tile")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x, c.y + 11.4, ez)), Vector3(12.0, 1.8, 2.0), 0.35)
		mb.begin("glow_aqua")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(c.x, c.y + 12.6, ez)), Vector3(2.4, 1.0, 1.0), 0.35)

	var mesh := mb.build(mats)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "HaienAquariumHallMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1250.0, true)
		add_child(mi)

	for i in range(10):
		var cr := Node3D.new()
		cr.name = "AquaCreature_%d" % i
		var cb := MeshLib.new()
		var is_whale := i < 4
		cb.begin("glow_aqua" if is_whale else "glow_coral")
		cb.box(Transform3D(Basis.IDENTITY, Vector3.ZERO), Vector3(1.1 if is_whale else 0.55, 0.65 if is_whale else 0.3, 2.8 if is_whale else 1.2), 0.35)
		cb.begin("steel_white")
		cb.box(Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.35 if is_whale else 0.65)), Vector3(1.4 if is_whale else 0.7, 0.16, 0.6), 0.35)
		var cm := cb.build(mats)
		if cm != null:
			var cmi := MeshInstance3D.new()
			cmi.mesh = cm
			HaienMats.tag_mesh(cmi, 450.0, false)
			cr.add_child(cmi)
		add_child(cr)
		var lane_x := c.x + (6.4 if i % 2 == 0 else -6.4) if i < 8 else c.x + (2.0 if i == 8 else -2.0)
		var lane_y := c.y + (3.2 + float(i % 4) * 1.35 if i < 8 else 10.6)
		_aquarium_creatures.append({
			"node": cr, "x": lane_x, "y": lane_y, "z_center": c.z,
			"amp": 12.5, "speed": 0.45 + float(i % 3) * 0.18, "phase": float(i) * 1.15,
		})

	mb.begin("copper_verdigris")
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(0, 9.0, 0)), Vector3(18.6, 0.9, 35.2), 0.35)
	_add_y_prop("wall_vine_large", c + Vector3(9.4, 2.8, -8.0), -PI * 0.5, 1.5)
	_add_y_prop("wall_vine_large", c + Vector3(-9.4, 2.8, 8.0), PI * 0.5, 1.5)

	_add_label(c + Vector3(0, 14.2, -17.5), "✦ 深蓝潮汐水晶水族廊 ✦", 28)


func _build_planetarium_venue() -> void:
	var c := _planetarium_center
	var mb := MeshLib.new()

	mb.begin("plaza_slate")
	mb.cylinder(c + Vector3(0, -0.5, 0), c, 14.8, 20, true)
	_add_col_box(Transform3D(Basis.IDENTITY, c + Vector3(0, -0.35, 0)), Vector3(28.0, 0.7, 28.0))
	mb.begin("velvet_royal")
	for i in range(12):
		var a := TAU * float(i) / 12.0
		if sin(a) > 0.78:
			continue
		var bp := c + Vector3(cos(a) * 10.6, 0.45, sin(a) * 10.6)
		mb.box(Transform3D(Basis(Vector3.UP, -a), bp), Vector3(1.8, 0.75, 4.2), 0.35)
		_add_col_rail(Transform3D(Basis(Vector3.UP, -a), bp), Vector3(1.85, 0.85, 4.25))

	for i in range(16):
		var a0 := TAU * float(i) / 16.0
		var a1 := TAU * float(i + 1) / 16.0
		var am := (a0 + a1) * 0.5
		if sin(am) > 0.85:
			continue
		var p0 := c + Vector3(cos(a0) * 14.0, 0, sin(a0) * 14.0)
		var p1 := c + Vector3(cos(a1) * 14.0, 0, sin(a1) * 14.0)
		var mid := (p0 + p1) * 0.5
		var v := p1 - p0
		var l := v.length()
		var fwd := v / maxf(0.01, l)
		var right := fwd.cross(Vector3.UP).normalized()
		var bs := Basis(right, Vector3.UP, -fwd)
		mb.begin("wet_stone")
		mb.box(Transform3D(bs, mid + Vector3(0, 0.8, 0)), Vector3(1.25, 1.6, l + 0.3), 0.35)
		mb.begin("castle_marble")
		mb.box(Transform3D(bs, mid + Vector3(0, 5.2, 0)), Vector3(1.1, 7.2, l + 0.3), 0.35)
		mb.begin("quartz_trim")
		mb.cylinder(p0, p0 + Vector3(0, 8.9, 0), 0.52, 8, true)
		_add_col_box(Transform3D(bs, mid + Vector3(0, 4.5, 0)), Vector3(1.2, 9.0, l + 0.3))

	# 替换为 Blender planetarium_dome_shell 16肋铜青穹顶 + 浑天星象仪顶饰
	HaienHero.spawn_mesh(self, "planetarium_dome_shell", Transform3D(Basis.IDENTITY, c + Vector3(0, 8.8, 0)), 1450.0, true, "PlanetariumHeroDome")
	HaienHero.spawn_mesh(self, "orrery_astrolabe", Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 0.85, 0.85)), c + Vector3(0, 20.3, 0)), 1450.0, false, "PlanetariumRoofOrrery")
	mb.begin("gold_brass")
	mb.ring(c + Vector3(0, 8.9, 0), Vector3.UP, 14.5, 0.28, 24, 6)

	mb.begin("quartz_trim")
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(-5.2, 4.5, 14.2)), Vector3(1.8, 9.0, 2.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(5.2, 4.5, 14.2)), Vector3(1.8, 9.0, 2.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 9.2, 14.2)), Vector3(12.6, 2.0, 2.6), 0.35)
	_add_col_box(Transform3D(Basis.IDENTITY, c + Vector3(-5.2, 4.5, 14.2)), Vector3(1.85, 9.0, 2.25))
	_add_col_box(Transform3D(Basis.IDENTITY, c + Vector3(5.2, 4.5, 14.2)), Vector3(1.85, 9.0, 2.25))
	_add_col_box(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 9.2, 14.2)), Vector3(12.6, 2.0, 2.6))

	var mesh := mb.build(mats)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "HaienPlanetariumMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1350.0, true)
		add_child(mi)

	for ri in range(3):
		var piv := Node3D.new()
		piv.name = "PlanetariumOrrery_%d" % ri
		piv.position = c + Vector3(0, 6.8, 0)
		var ob := MeshLib.new()
		ob.begin("gold_brass")
		var axis := Vector3.UP if ri == 0 else (Vector3.RIGHT if ri == 1 else Vector3.FORWARD)
		ob.ring(Vector3.ZERO, axis, 4.2 - float(ri) * 1.0, 0.16, 28, 6)
		ob.begin("glow_gold" if ri == 0 else "glow_aqua")
		ob.box(Transform3D(Basis.IDENTITY, Vector3(4.2 - float(ri) * 1.0, 0, 0)), Vector3(0.7, 0.7, 0.7), 0.35)
		if ri == 0:
			ob.box(Transform3D(Basis.IDENTITY, Vector3.ZERO), Vector3(1.3, 1.3, 1.3), 0.35)
		var om := ob.build(mats)
		if om != null:
			var omi := MeshInstance3D.new()
			omi.mesh = om
			HaienMats.tag_mesh(omi, 500.0, false)
			piv.add_child(omi)
		add_child(piv)
		_orrery_rings.append(piv)

	_add_label(c + Vector3(0, 11.4, 15.0), "✦ 星海天象穹顶剧场 ✦", 28)


func _process(delta: float) -> void:
	_time += delta
	for cr in _aquarium_creatures:
		var nd := cr["node"] as Node3D
		if is_instance_valid(nd):
			var ph := _time * float(cr["speed"]) + float(cr["phase"])
			var nz := float(cr["z_center"]) + sin(ph) * float(cr["amp"])
			var ny := float(cr["y"]) + sin(ph * 2.1) * 0.45
			nd.position = Vector3(float(cr["x"]), ny, nz)
			nd.rotation.y = 0.0 if cos(ph) >= 0.0 else PI

	var aurora_mult := 2.8 if _aurora_t > 0.0 else 1.0
	if _aurora_t > 0.0:
		_aurora_t = maxf(0.0, _aurora_t - delta)
	for j in _jellyfish_nodes:
		var jn := j["node"] as Node3D
		if is_instance_valid(jn):
			var jb: Vector3 = j["base"]
			var jph := _time * 1.45 * aurora_mult + float(j["phase"])
			jn.position = jb + Vector3(sin(jph * 0.6) * 0.35, sin(jph) * float(j["amp"]), cos(jph * 0.5) * 0.35)
			jn.rotate_y(delta * 0.35 * aurora_mult)

	if _music_box_rotor != null and is_instance_valid(_music_box_rotor):
		_music_box_rotor.rotate_y(delta * 0.85)

	var speed_mult := 3.2 if _planetarium_show_t > 0.0 else 1.0
	if _planetarium_show_t > 0.0:
		_planetarium_show_t = maxf(0.0, _planetarium_show_t - delta)
	for i in range(_orrery_rings.size()):
		var r := _orrery_rings[i]
		if is_instance_valid(r):
			r.rotate_y(delta * (0.45 + float(i) * 0.25) * speed_mult)
			r.rotate_x(delta * (0.22 if i > 0 else 0.0) * speed_mult)

	_update_venue_interaction()


func _update_venue_interaction() -> void:
	_prompt_text = ""
	var p := _player()
	if p == null:
		return
	var pp := p.global_position

	if not _aqua_visited and absf(pp.x - _aquarium_center.x) < 7.5 and absf(pp.z - _aquarium_center.z) < 16.0 and absf(pp.y - _aquarium_center.y) < 5.0:
		_aqua_visited = true
		if audio != null and audio.has_method("play_fanfare"):
			audio.call("play_fanfare")
		if _stamp_cb.is_valid():
			_stamp_cb.call("aquarium")

	var d_plan := Vector2(pp.x - _planetarium_center.x, pp.z - _planetarium_center.z).length()
	var e_down := Input.is_key_pressed(KEY_E)
	var e_just := e_down and not _e_was_down
	_e_was_down = e_down
	if bool(p.get_meta("river_cruise_active", false)) or Time.get_ticks_msec() < int(p.get_meta("river_cruise_disembark_until_ms", 0)):
		e_just = false
	if d_plan < 12.5 and absf(pp.y - _planetarium_center.y) < 5.0:
		_prompt_text = "✦ 星海天象穹顶剧场 · 按 [E] 启动星象仪乐章演出"
		if e_just:
			_trigger_planetarium_show()
		return

	if Vector2(pp.x - _jellyfish_center.x, pp.z - _jellyfish_center.z).length() < 11.5 and absf(pp.y - _jellyfish_center.y) < 5.0:
		_prompt_text = "✦ 荧光水母水晶幻境馆 · 按 [E] 唤醒潮汐极光涟漪"
		if e_just:
			_aurora_t = 10.0
			_jelly_visited = true
			if audio != null and audio.has_method("play_fanfare"):
				audio.call("play_fanfare")
		return

	if Vector2(pp.x - _music_box_center.x, pp.z - _music_box_center.z).length() < 7.0 and absf(pp.y - _music_box_center.y) < 4.5:
		_prompt_text = "✦ 八音盒童话屋 · 按 [E] 奏响八音盒铃音"
		if e_just and audio != null:
			audio.call("play_chime", 9)


func _trigger_planetarium_show() -> void:
	_planetarium_show_t = 12.0
	_plan_visited = true
	if audio != null and audio.has_method("play_fanfare"):
		audio.call("play_fanfare")
	if _stamp_cb.is_valid():
		_stamp_cb.call("planetarium")


func _emit_detailed_open_shop(mb: MeshLib, pos: Vector3, w: float, d: float, h: float, face_z_dir: float, wall_mat: String, roof_mat: String, title: String, _tall_gable: bool, shop_theme: String = "souvenir") -> void:
	# v20 细部精修主题商铺：石砌勒脚 + 隅石壁柱 + 真内凹 3D 窗框花箱 + 4 种差异化屋顶轮廓 + 丰富主题内饰
	var shop_idx := _shop_build_idx
	_shop_build_idx += 1
	var roof_style := shop_idx % 4 # 0=高耸陡坡双坡顶+老虎窗, 1=非对称双坡+烟囱, 2=法式孟莎折坡阁楼, 3=角楼尖塔+斜顶

	mb.begin("wet_stone")
	mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, -2.0, 0)), Vector3(w + 0.85, 4.1, d + 0.85), 0.35)
	mb.begin("white_stone")
	mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.35, 0)), Vector3(w + 0.65, 0.75, d + 0.65), 0.35)
	mb.begin("wood_deck")
	var fl_xf := Transform3D(Basis.IDENTITY, pos + Vector3(0, -0.22, 0))
	mb.box(fl_xf, Vector3(w, 0.48, d), 0.35)
	_add_col_box(fl_xf, Vector3(w, 0.48, d))

	# 迎宾大门口向前伸出 2.6m 门槛平接台 + <=9° 丝滑迎宾缓坡 + 暖石侧缘石
	var front_z := pos.z + (d * 0.5 - 0.4) * face_z_dir
	var porch_xf := Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y - 0.25, front_z + 1.4 * face_z_dir))
	mb.begin("plaza_warm_brick")
	mb.box(porch_xf, Vector3(6.8, 0.55, 2.8), 0.35)
	_add_col_box(porch_xf, Vector3(6.8, 0.55, 2.8))
	_emit_ramp_slab_no_rail(mb, Vector3(pos.x, pos.y - 0.34, front_z + 4.8 * face_z_dir), Vector3(pos.x, pos.y, front_z + 2.6 * face_z_dir), 5.8, "plaza_warm_brick")

	# 左右墙、后墙与分色壁柱（后墙带腰线与窗台，消除僵直单调大平面）
	mb.begin(wall_mat)
	for sx: float in [-1.0, 1.0]:
		var wx := pos.x + (w * 0.5 - 0.4) * sx
		mb.box(Transform3D(Basis.IDENTITY, Vector3(wx, pos.y + h * 0.5, pos.z)), Vector3(0.8, h, d), 0.35)
		_add_col_box(Transform3D(Basis.IDENTITY, Vector3(wx, pos.y + h * 0.5, pos.z)), Vector3(0.9, h, d))
	var back_z := pos.z - (d * 0.5 - 0.4) * face_z_dir
	mb.box(Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + h * 0.5, back_z)), Vector3(w, h, 0.8), 0.35)
	_add_col_box(Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + h * 0.5, back_z)), Vector3(w, h, 0.9))

	for sx: float in [-1.0, 1.0]:
		var side_w := (w - 4.8) * 0.5
		var side_x := pos.x + (2.4 + side_w * 0.5) * sx
		mb.box(Transform3D(Basis.IDENTITY, Vector3(side_x, pos.y + h * 0.5, front_z)), Vector3(side_w, h, 0.8), 0.35)
		_add_col_box(Transform3D(Basis.IDENTITY, Vector3(side_x, pos.y + h * 0.5, front_z)), Vector3(side_w, h, 0.9))
	# 门楣高拱梁放 Layer 2 + 石砌腰线压边
	var lintel_xf := Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + h - 1.65, front_z))
	mb.box(lintel_xf, Vector3(w, 3.3, 0.85), 0.35)
	_add_col_rail(lintel_xf, Vector3(w, 3.3, 0.85))
	mb.begin("quartz_trim")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + 4.45, front_z + 0.45 * face_z_dir)), Vector3(w + 0.35, 0.28, 0.22), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + 4.55, pos.z)), Vector3(w + 0.45, 0.22, d + 0.45), 0.35)

	# 隅石壁柱与檐口线脚
	mb.begin("white_stone")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			mb.box(Transform3D(Basis.IDENTITY, pos + Vector3((w * 0.5 - 0.1) * sx, h * 0.5, (d * 0.5 - 0.1) * sz)), Vector3(0.98, h + 0.35, 0.98), 0.35)
	var corn_xf := Transform3D(Basis.IDENTITY, pos + Vector3(0, h + 0.35, 0))
	mb.begin("quartz_trim")
	mb.box(corn_xf, Vector3(w + 1.35, 0.72, d + 1.35), 0.35)
	_add_col_box(corn_xf, Vector3(w + 1.35, 0.72, d + 1.35))

	# 4 种差异化滨海屋顶轮廓（严格加 Layer-1 碰撞且不超出建筑足迹）
	var roof_top_pos := pos + Vector3(0, h + 0.72, 0)
	match roof_style:
		0:
			# ① 高耸人字双坡顶 + 老虎窗 + 屋脊花饰
			mb.begin(roof_mat)
			mb.gable_roof(roof_top_pos, w, d, 3.4, 0.65)
			mb.box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(0, 1.65, (d * 0.32) * face_z_dir)), Vector3(3.0, 1.9, 2.2), 0.35)
			mb.begin("quartz_trim")
			mb.box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(0, 3.45, 0)), Vector3(w + 0.9, 0.36, 0.42), 0.35)
			_add_y_prop("window_white", Vector3(pos.x, pos.y + h + 2.25, pos.z + (d * 0.32 + 1.12) * face_z_dir), 0.0 if face_z_dir > 0.0 else PI, 1.15)
			_add_col_box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(0, 1.5, 0)), Vector3(w + 0.8, 3.0, d + 0.8))
		1:
			# ② 非对称前后双坡顶 + 露明木椽 + 红砖烟囱
			mb.begin(roof_mat)
			mb.box(Transform3D(Basis(Vector3.RIGHT, 0.24 * face_z_dir), roof_top_pos + Vector3(0, 0.85, 0.55 * face_z_dir)), Vector3(w + 1.0, 0.45, d * 0.72), 0.35)
			mb.box(Transform3D(Basis(Vector3.RIGHT, -0.34 * face_z_dir), roof_top_pos + Vector3(0, 1.45, -1.3 * face_z_dir)), Vector3(w + 1.0, 0.48, d * 0.58), 0.35)
			mb.box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(0, 1.2, 0)), Vector3(w - 0.6, 2.2, d * 0.45), 0.35)
			mb.begin("harbor_brick")
			mb.box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(w * 0.28, 2.25, -d * 0.22 * face_z_dir)), Vector3(1.15, 3.4, 1.15), 0.35)
			mb.begin("dark_timber")
			for rx_i in range(-2, 3):
				mb.box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(float(rx_i) * (w * 0.22), 0.05, (d * 0.48) * face_z_dir)), Vector3(0.22, 0.26, 1.1), 0.35)
			_add_col_box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(0, 1.2, 0)), Vector3(w + 0.6, 2.4, d + 0.6))
		2:
			# ③ 法式深檐孟莎折坡阁楼顶 + 顶部花栏
			mb.begin(roof_mat)
			var m1 := Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(0, 1.1, 0))
			mb.box(m1, Vector3(w + 0.45, 2.2, d + 0.45), 0.35)
			_add_col_box(m1, Vector3(w + 0.45, 2.2, d + 0.45))
			mb.begin("slate_roof")
			mb.box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(0, 2.45, 0)), Vector3(w * 0.78, 0.65, d * 0.78), 0.35)
			mb.begin("gold_brass")
			mb.box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(0, 2.86, 0)), Vector3(w * 0.74, 0.22, d * 0.74), 0.35)
		_:
			# ④ 靠侧角八角观景小塔 + 双坡侧翼
			mb.begin(roof_mat)
			mb.gable_roof(roof_top_pos, w, d, 2.3, 0.6)
			_add_col_box(Transform3D(Basis.IDENTITY, roof_top_pos + Vector3(0, 1.1, 0)), Vector3(w + 0.6, 2.2, d + 0.6))
			var tur_p := roof_top_pos + Vector3(w * 0.34, 0.0, (d * 0.34) * face_z_dir)
			mb.begin("white_stone")
			mb.cylinder(tur_p, tur_p + Vector3(0, 1.8, 0), 1.85, 8, true)
			mb.begin(roof_mat)
			mb.cylinder(tur_p + Vector3(0, 1.8, 0), tur_p + Vector3(0, 3.6, 0), 1.95, 8, true)
			mb.cylinder(tur_p + Vector3(0, 3.6, 0), tur_p + Vector3(0, 4.9, 0), 0.95, 8, true)
			HaienHero.spawn_mesh(self, "castle_spire_finial", Transform3D(Basis.IDENTITY.scaled(Vector3(0.45, 0.45, 0.45)), tur_p + Vector3(0, 4.9, 0)), 950.0, false, "ShopTurretFinial")

	# 临街门面：真 3D 内凹窗洞 + Yuushya 真实窗框/壁挂花盆 + 木质招牌匾额 + 多风格雨棚 + 露天桌椅
	var face_yaw := 0.0 if face_z_dir > 0.0 else PI
	var y_win_key := "window_white" if shop_idx % 3 == 0 else ("window_cyan" if shop_idx % 3 == 1 else "window_oak")
	for sx: float in [-1.0, 1.0]:
		var wx_win := pos.x + sx * (w * 0.34)
		var wz_win := front_z + 0.32 * face_z_dir
		# 深凹窗龛底板与上下石雕窗套（不再仅用单薄贴纸贴表面）
		mb.begin("wrought_iron")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(wx_win, pos.y + 2.45, wz_win + 0.04 * face_z_dir)), Vector3(2.38, 2.38, 0.24), 0.35)
		mb.begin("window_pane")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(wx_win, pos.y + 2.45, wz_win + 0.14 * face_z_dir)), Vector3(1.88, 1.92, 0.08), 0.35)
		mb.begin("quartz_trim")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(wx_win, pos.y + 1.22, wz_win + 0.24 * face_z_dir)), Vector3(2.62, 0.22, 0.44), 0.35)
		mb.box(Transform3D(Basis.IDENTITY, Vector3(wx_win, pos.y + 3.72, wz_win + 0.20 * face_z_dir)), Vector3(2.58, 0.24, 0.38), 0.35)
		mb.begin("dark_timber")
		for sh_s: float in [-1.0, 1.0]:
			mb.box(Transform3D(Basis.IDENTITY, Vector3(wx_win + sh_s * 1.32, pos.y + 2.45, wz_win + 0.18 * face_z_dir)), Vector3(0.32, 2.25, 0.18), 0.35)
		_add_y_prop(y_win_key, Vector3(wx_win, pos.y + 1.65, wz_win + 0.28 * face_z_dir), face_yaw, 1.25)
		_add_y_prop("wall_pot_fern", Vector3(wx_win, pos.y + 1.32, wz_win + 0.44 * face_z_dir), face_yaw, 0.95)
		if h >= 8.8:
			var wx2 := pos.x + sx * (w * 0.28)
			mb.begin("wrought_iron")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(wx2, pos.y + 6.55, wz_win + 0.04 * face_z_dir)), Vector3(2.18, 2.08, 0.22), 0.35)
			mb.begin("window_pane")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(wx2, pos.y + 6.55, wz_win + 0.14 * face_z_dir)), Vector3(1.72, 1.65, 0.08), 0.35)
			mb.begin("quartz_trim")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(wx2, pos.y + 5.46, wz_win + 0.22 * face_z_dir)), Vector3(2.38, 0.18, 0.38), 0.35)
			_add_y_prop(y_win_key, Vector3(wx2, pos.y + 5.8, wz_win + 0.26 * face_z_dir), face_yaw, 1.15)
		# 侧墙实体立窗
		for sz_side: float in [-0.25, 0.25]:
			var swx := pos.x + sx * (w * 0.5 + 0.02)
			var swz := pos.z + sz_side * d
			mb.begin("wrought_iron")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(swx, pos.y + 2.55, swz)), Vector3(0.18, 2.04, 2.04), 0.35)
			mb.begin("window_pane")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(swx + sx * 0.09, pos.y + 2.55, swz)), Vector3(0.08, 1.6, 1.6), 0.35)
		# 门前石木花箱 + Yuushya 郁金香/盆栽/垂吊灯笼
		mb.begin("dark_timber")
		var fb_xf := Transform3D(Basis.IDENTITY, Vector3(pos.x + sx * (w * 0.36), pos.y + 0.38, front_z + 0.95 * face_z_dir))
		mb.box(fb_xf, Vector3(2.2, 0.72, 0.68), 0.35)
		_add_col_rail(fb_xf, Vector3(2.25, 0.9, 0.72))
		_add_y_prop("potted_pink_tulip" if sx < 0.0 else "potted_orange_tulip", Vector3(pos.x + sx * (w * 0.36), pos.y + 0.74, front_z + 0.95 * face_z_dir), face_yaw, 0.85)
		_add_y_prop("oriental_lantern", Vector3(pos.x + sx * 2.55, pos.y + 3.0, front_z + 0.72 * face_z_dir), face_yaw, 0.65)
		_add_y_prop("hanging_cherry" if shop_idx % 2 == 0 else "hanging_tulip", Vector3(pos.x + sx * (w * 0.38), pos.y + 4.05, front_z + 1.02 * face_z_dir), face_yaw, 0.80)
	_add_y_prop("wall_vine", Vector3(pos.x - w * 0.44, pos.y + 3.6, front_z + 0.48 * face_z_dir), face_yaw, 1.25)

	# 门楣木质店招匾额 + 交替滨海遮阳雨棚（紧邻招牌下沿，无灯柱穿插）
	mb.begin("dark_timber")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + 5.25, front_z + 0.52 * face_z_dir)), Vector3(5.6, 1.15, 0.22), 0.35)
	mb.begin("gold_brass")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + 5.86, front_z + 0.56 * face_z_dir)), Vector3(5.8, 0.12, 0.26), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + 4.64, front_z + 0.56 * face_z_dir)), Vector3(5.8, 0.12, 0.26), 0.35)
	var awning_w := w * 0.88
	var seg_w := awning_w / 5.0
	var awn_alt := "awning_coral" if shop_idx % 3 == 0 else ("sea_tile" if shop_idx % 3 == 1 else "sand_timber")
	for ai in range(5):
		var ax := pos.x - awning_w * 0.5 + seg_w * (float(ai) + 0.5)
		mb.begin(awn_alt if ai % 2 == 0 else "cloth_sail")
		mb.box(Transform3D(Basis(Vector3.RIGHT, 0.28 * face_z_dir), Vector3(ax, pos.y + 4.22, front_z + 1.1 * face_z_dir)), Vector3(seg_w - 0.02, 0.16, 1.9), 0.35)
	_add_y_prop("ac_unit", Vector3(pos.x + w * 0.26, pos.y + 2.4, back_z - 0.55 * face_z_dir), face_yaw + PI, 0.95)

	# 靠外檐露天双人海风咖啡伞桌
	var out_tbl := Vector3(pos.x + w * 0.34, pos.y, front_z + 2.35 * face_z_dir)
	_add_col_cyl(_body_rail, out_tbl + Vector3(0, 0.45, 0), 0.50, 0.95)
	_add_y_prop("table_marble", out_tbl, face_yaw, 0.85)
	_add_y_prop("umbrella_pole", out_tbl + Vector3(0, 0.85, 0), face_yaw, 1.55)
	var umb_k := "umbrella_blue" if (roof_mat == "slate_roof" or roof_mat == "copper_verdigris" or roof_mat == "sea_tile") else "umbrella_orange"
	_add_y_prop(umb_k, out_tbl + Vector3(0, 2.25, 0), face_yaw + 0.25, 0.95)
	_add_y_prop("chair_cafe", out_tbl + Vector3(-0.92, 0, 0), PI * 0.5, 0.85)
	_add_y_prop("chair_cafe", out_tbl + Vector3(0.92, 0, 0), -PI * 0.5, 0.85)

	# 室内贴墙主题展柜货架 + V2 分店精准内饰（严格贴墙置放，保证中央 >= 4.2m 宽通畅浏览走廊！）
	for sx: float in [-1.0, 1.0]:
		var sh_pos := Vector3(pos.x + sx * (w * 0.5 - 1.25), pos.y + 1.05, pos.z)
		var sh_xf := Transform3D(Basis.IDENTITY, sh_pos)
		mb.begin("warm_wood")
		mb.box(sh_xf, Vector3(0.75, 2.1, d * 0.48), 0.35)
		_add_col_rail(sh_xf, Vector3(0.85, 2.15, d * 0.50))
		mb.begin("shop_butter" if sx < 0.0 else "shop_mint")
		mb.box(Transform3D(Basis.IDENTITY, sh_pos + Vector3(-sx * 0.18, 0.35, 0)), Vector3(0.45, 0.42, d * 0.40), 0.35)
		var y_shelf := "shelf_candy" if shop_theme == "cafe" else ("books_shelf_3" if shop_theme == "music" or shop_theme == "concierge" else "shelf_drinks")
		_add_y_prop(y_shelf, Vector3(pos.x + sx * (w * 0.5 - 2.1), pos.y, pos.z), -sx * PI * 0.5, 1.05)

	# 室内后段主柜台 + 主题精装摆件
	var cnt_pos := Vector3(pos.x + w * 0.14, pos.y + 0.62, pos.z - d * 0.28 * face_z_dir)
	mb.begin("dark_timber")
	mb.box(Transform3D(Basis.IDENTITY, cnt_pos), Vector3(w * 0.38, 1.24, 1.25), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, cnt_pos), Vector3(w * 0.40, 1.30, 1.35))
	match shop_theme:
		"cafe":
			_add_y_prop("coffee_machine", cnt_pos + Vector3(0.9, 0.62, 0), face_yaw, 0.90)
			_add_y_prop("chocolate_cake", cnt_pos + Vector3(-0.3, 0.62, 0.15), face_yaw, 0.95)
			_add_y_prop("milktea_cup", cnt_pos + Vector3(-0.9, 0.62, -0.15), face_yaw, 1.0)
			_add_y_prop("display_cabinet", cnt_pos + Vector3(-1.4, -0.62, 0), face_yaw, 0.92)
			_add_y_prop("ceiling_lamp_round", Vector3(pos.x, pos.y + h - 0.6, pos.z), 0.0, 1.0)
		"music":
			_add_y_prop("electric_piano", Vector3(pos.x + w * 0.26, pos.y, pos.z - d * 0.10 * face_z_dir), face_yaw + PI * 0.5, 0.95)
			_add_y_prop("guitar_prop", cnt_pos + Vector3(0.8, 0.62, 0.0), face_yaw + 0.3, 1.0)
			_add_y_prop("ceiling_lamp_goth", Vector3(pos.x, pos.y + h - 0.6, pos.z), 0.0, 1.0)
		"photo":
			_add_y_prop("easel_art", Vector3(pos.x - w * 0.34, pos.y, pos.z + d * 0.25 * face_z_dir), face_yaw + 0.3, 0.90)
			_add_y_prop("painting_p0", Vector3(pos.x, pos.y + 2.4, back_z + 0.48 * face_z_dir), face_yaw, 1.3)
			_add_y_prop("flower_painting", Vector3(pos.x + w * 0.24, pos.y + 2.4, back_z + 0.48 * face_z_dir), face_yaw, 1.2)
			_add_y_prop("ceiling_lamp_1", Vector3(pos.x, pos.y + h - 0.6, pos.z), 0.0, 1.0)
		"craft":
			_add_y_prop("wine_basket", cnt_pos + Vector3(0.6, 0.62, 0.0), face_yaw, 0.95)
			_add_y_prop("potted_blue_orchid", cnt_pos + Vector3(-0.6, 0.62, 0.0), face_yaw, 0.95)
			_add_y_prop("desk_lamp", cnt_pos + Vector3(1.4, 0.62, 0.0), face_yaw, 0.95)
			_add_y_prop("ceiling_lamp_1", Vector3(pos.x, pos.y + h - 0.6, pos.z), 0.0, 1.0)
		"concierge":
			_add_y_prop("wall_clock_prop", Vector3(pos.x, pos.y + 3.2, back_z + 0.48 * face_z_dir), face_yaw, 1.35)
			_add_y_prop("couch_blue_mid", Vector3(pos.x - w * 0.30, pos.y, pos.z + d * 0.08 * face_z_dir), face_yaw + PI * 0.5, 0.95)
			_add_y_prop("ceiling_lamp_goth", Vector3(pos.x, pos.y + h - 0.6, pos.z), 0.0, 1.0)
		_:
			_add_y_prop("potted_bamboo", Vector3(pos.x + w * 0.38, pos.y, pos.z - d * 0.34 * face_z_dir), face_yaw, 0.92)
			_add_y_prop("books_stack", cnt_pos + Vector3(-0.4, 0.62, 0.1), face_yaw, 1.0)
			_add_y_prop("cat_calico", cnt_pos + Vector3(1.1, 0.62, 0.15), face_yaw + 0.4, 0.85)
			_add_y_prop("ceiling_lamp_round", Vector3(pos.x, pos.y + h - 0.6, pos.z), 0.0, 1.0)

	var feat_pos := Vector3(pos.x - w * 0.24, pos.y, pos.z - d * 0.24 * face_z_dir)
	match shop_theme:
		"concierge":
			mb.begin("castle_marble")
			mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 0.48, 0)), Vector3(2.2, 0.96, 1.6), 0.35)
			_add_col_rail(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 0.5, 0)), Vector3(2.3, 1.0, 1.7))
			mb.begin("glow_aqua")
			mb.cylinder(feat_pos + Vector3(0, 0.96, 0), feat_pos + Vector3(0, 1.48, 0), 0.28, 8, true)
			mb.begin("slate_roof")
			mb.cylinder(feat_pos + Vector3(-0.55, 0.96, 0), feat_pos + Vector3(-0.55, 1.32, 0), 0.18, 6, true)
			mb.cylinder(feat_pos + Vector3(0.55, 0.96, 0), feat_pos + Vector3(0.55, 1.32, 0), 0.18, 6, true)
		"cafe":
			mb.begin("aquarium_glass")
			mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 0.68, 0)), Vector3(2.1, 1.36, 1.1), 0.35)
			mb.begin("glow_coral")
			mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 0.85, 0)), Vector3(1.85, 0.45, 0.85), 0.35)
			_add_col_rail(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 0.68, 0)), Vector3(2.2, 1.4, 1.2))
		"music":
			mb.begin("warm_wood")
			mb.cylinder(feat_pos, feat_pos + Vector3(0, 1.0, 0), 0.68, 10, true)
			_add_col_cyl(_body_rail, feat_pos + Vector3(0, 0.55, 0), 0.72, 1.15)
			mb.begin("glow_gold")
			mb.cylinder(feat_pos + Vector3(0, 1.0, 0), feat_pos + Vector3(0, 1.55, 0), 0.25, 8, true)
		"craft":
			mb.begin("warm_wood")
			mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 0.48, 0)), Vector3(2.0, 0.96, 1.15), 0.35)
			_add_col_rail(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 0.5, 0)), Vector3(2.1, 1.0, 1.25))
			mb.begin("glow_aqua")
			mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 1.12, 0)), Vector3(0.55, 0.32, 0.55), 0.35)
		"photo":
			for px_off: float in [-0.95, 0.95]:
				mb.begin("gold_brass")
				mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(px_off, 1.25, 0)), Vector3(0.22, 2.5, 0.22), 0.35)
				_add_col_rail(Transform3D(Basis.IDENTITY, feat_pos + Vector3(px_off, 1.25, 0)), Vector3(0.32, 2.5, 0.32))
			mb.begin("glow_coral")
			mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 2.48, 0)), Vector3(2.2, 0.26, 0.26), 0.35)
		_:
			mb.begin("castle_marble")
			mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 0.6, 0)), Vector3(1.15, 1.2, 1.05), 0.35)
			mb.begin("glow_aqua")
			mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 1.65, 0)), Vector3(1.05, 0.95, 0.95), 0.35)
			mb.begin("gold_brass")
			mb.box(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 2.25, 0)), Vector3(1.18, 0.22, 1.08), 0.35)
			_add_col_rail(Transform3D(Basis.IDENTITY, feat_pos + Vector3(0, 1.15, 0)), Vector3(1.25, 2.3, 1.15))

	if w >= 10.5 and shop_theme != "music":
		var seat_p := Vector3(pos.x - w * 0.26, pos.y, pos.z + d * 0.15 * face_z_dir)
		_emit_lounge_seat(mb, seat_p, Vector3(1.0, 0.0, 0.0), "%s · 室内雅座" % title.get_slice("\n", 0), false)

	mb.begin("glow_gold")
	mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, h - 0.65, 0)), Vector3(2.0, 0.32, 2.0), 0.35)
	var clean_name := title.get_slice("\n", 0).replace("✦ ", "").replace(" ✦", "").strip_edges()
	_shop_pois.append({
		"id": "shop_%d" % _shop_pois.size(),
		"title": clean_name,
		"theme": shop_theme,
		"pos": Vector3(pos.x, pos.y, pos.z - d * 0.08 * face_z_dir),
	})
	_add_board_label(Vector3(pos.x, pos.y + 5.26, front_z + 0.68 * face_z_dir), title, face_yaw, 24)


func _emit_market_cart(mb: MeshLib, pos: Vector3, accent_mat: String, label_txt: String) -> void:
	mb.begin("warm_wood")
	mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.58, 0)), Vector3(2.8, 1.02, 1.55), 0.35)
	_add_col_rail(Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.65, 0)), Vector3(2.9, 1.2, 1.7))
	mb.begin("dark_timber")
	mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 1.12, 0)), Vector3(3.0, 0.12, 1.72), 0.35)
	for sx: float in [-1.25, 1.25]:
		mb.begin("dark_timber")
		mb.cylinder(pos + Vector3(sx, 0, -0.75), pos + Vector3(sx, 2.75, -0.75), 0.08, 6, true)
		mb.cylinder(pos + Vector3(sx, 0, 0.75), pos + Vector3(sx, 2.75, 0.75), 0.08, 6, true)
		_add_col_rail(Transform3D(Basis.IDENTITY, pos + Vector3(sx, 1.4, -0.75)), Vector3(0.22, 2.8, 0.22))
		_add_col_rail(Transform3D(Basis.IDENTITY, pos + Vector3(sx, 1.4, 0.75)), Vector3(0.22, 2.8, 0.22))
	mb.begin("awning_coral")
	mb.box(Transform3D(Basis(Vector3.RIGHT, 0.20), pos + Vector3(0, 2.78, 0.48)), Vector3(3.35, 0.16, 1.30), 0.35)
	mb.box(Transform3D(Basis(Vector3.RIGHT, -0.20), pos + Vector3(0, 2.78, -0.48)), Vector3(3.35, 0.16, 1.30), 0.35)
	mb.begin(accent_mat)
	mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 2.94, 0)), Vector3(3.40, 0.18, 0.36), 0.35)
	_add_y_prop("oriental_lantern", pos + Vector3(-1.35, 2.22, 0.82), 0.0, 0.55)
	_add_y_prop("oriental_lantern", pos + Vector3(1.35, 2.22, 0.82), 0.0, 0.55)
	_add_y_prop("crate_wood", pos + Vector3(-1.85, 0.0, 0.2), 0.2, 0.75)
	_add_y_prop("potted_cornflower", pos + Vector3(1.85, 0.0, 0.2), 0.0, 0.68)
	_add_label(pos + Vector3(0, 3.45, 0), label_txt, 24)


func _emit_festoon_span(mb: MeshLib, a: Vector3, b: Vector3, height: float, seed_idx: int) -> void:
	for ep: Vector3 in [a, b]:
		mb.begin("steel_white")
		mb.cylinder(ep, ep + Vector3(0, height, 0), 0.13, 6, true)
		_add_col_cyl(_body_rail, ep + Vector3(0, height * 0.5, 0), 0.22, height)
	var pa := a + Vector3(0, height, 0)
	var pb := b + Vector3(0, height, 0)
	var pts := [pa]
	for bi in range(5):
		var t := (float(bi) + 0.5) / 5.0
		var bp := pa.lerp(pb, t) - Vector3(0, sin(t * PI) * 0.55, 0)
		pts.append(bp)
		mb.begin("glow_gold" if (bi + seed_idx) % 2 == 0 else "glow_aqua")
		mb.box(Transform3D(Basis.IDENTITY, bp - Vector3(0, 0.14, 0)), Vector3(0.22, 0.28, 0.22), 0.35)
	pts.append(pb)
	mb.begin("wrought_iron")
	for wi in range(pts.size() - 1):
		mb.beam(pts[wi], pts[wi + 1], 0.05)


func _emit_entry_pad_glow(mb: MeshLib, pos: Vector3) -> void:
	mb.begin("glow_aqua")
	mb.ring(pos + Vector3(0, 0.08, 0), Vector3.UP, 2.1, 0.12, 20, 6)
	mb.begin("gold_brass")
	for sx: float in [-2.4, 2.4]:
		mb.cylinder(pos + Vector3(sx, 0, 0), pos + Vector3(sx, 3.2, 0), 0.16, 6, true)
		_add_col_cyl(_body_rail, pos + Vector3(sx, 1.6, 0), 0.22, 3.2)
		mb.begin("glow_gold")
		mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(sx, 3.4, 0)), Vector3(0.42, 0.42, 0.42), 0.35)
		mb.begin("gold_brass")


func _emit_ramp_slab_no_rail(mb: MeshLib, a: Vector3, b: Vector3, width: float, mat_key: String) -> void:
	var seg_v := b - a
	var seg_l := seg_v.length()
	if seg_l < 0.2:
		return
	var fwd := seg_v / seg_l
	var right := fwd.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	var up := right.cross(fwd).normalized()
	var bs := Basis(right, up, -fwd)
	var mid := (a + b) * 0.5
	var xf := Transform3D(bs, mid + Vector3(0, -0.18, 0))
	mb.begin(mat_key)
	mb.box(xf, Vector3(width, 0.36, seg_l + 0.35), 0.35)
	_add_col_box(xf, Vector3(width, 0.36, seg_l + 0.35))


func _emit_tiered_fountain(mb: MeshLib, pos: Vector3, rad: float) -> void:
	mb.begin("sea_tile")
	mb.cylinder(pos, pos + Vector3(0, 0.68, 0), rad, 16, true)
	_add_col_cyl(_body_rail, pos + Vector3(0, 0.45, 0), rad + 0.08, 0.90)
	mb.begin("lagoon_water")
	mb.cylinder(pos + Vector3(0, 0.56, 0), pos + Vector3(0, 0.72, 0), rad * 0.85, 16, true)
	mb.begin("castle_marble")
	mb.cylinder(pos + Vector3(0, 0.68, 0), pos + Vector3(0, 1.90, 0), rad * 0.24, 10, true)
	mb.begin("sea_tile")
	mb.cylinder(pos + Vector3(0, 1.75, 0), pos + Vector3(0, 2.02, 0), rad * 0.44, 14, true)
	mb.begin("glow_aqua")
	mb.cylinder(pos + Vector3(0, 2.02, 0), pos + Vector3(0, 2.85, 0), 0.28, 8, true)


func _emit_vine_pergola(mb: MeshLib, a: Vector3, b: Vector3, width: float, height: float, post_mat: String, bloom_mat: String) -> void:
	var seg_v := b - a
	var seg_l := seg_v.length()
	if seg_l < 0.8:
		return
	var fwd := seg_v / seg_l
	var right := fwd.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	var bs := Basis(right, Vector3.UP, -fwd)
	var mid := (a + b) * 0.5
	var hw := width * 0.5 - 0.22
	var posts := maxi(2, roundi(seg_l / 4.8) + 1)
	for pi in range(posts):
		var p := a.lerp(b, float(pi) / float(posts - 1))
		for s: float in [-1.0, 1.0]:
			var cp := p + right * hw * s
			mb.begin(post_mat)
			mb.cylinder(cp, cp + Vector3(0, height, 0), 0.20, 6, true)
			_add_col_cyl(_body_rail, cp + Vector3(0, height * 0.5, 0), 0.24, height)
		# 横向花架梁
		mb.begin("warm_wood")
		mb.box(Transform3D(bs, p + Vector3(0, height + 0.14, 0)), Vector3(width + 0.5, 0.22, 0.24), 0.35)
		mb.begin("hedge_green")
		mb.box(Transform3D(bs, p + Vector3(0, height + 0.34, 0)), Vector3(width + 0.6, 0.26, 0.55), 0.35)
		mb.begin(bloom_mat)
		mb.box(Transform3D(bs, p + Vector3(0, height + 0.50, 0)), Vector3(width * 0.6, 0.18, 0.42), 0.35)
		mb.begin("glow_gold")
		mb.box(Transform3D(Basis.IDENTITY, p + Vector3(0, height - 0.18, 0)), Vector3(0.30, 0.32, 0.30), 0.35)
	for s: float in [-1.0, 1.0]:
		mb.begin("warm_wood")
		mb.box(Transform3D(bs, mid + right * hw * s + Vector3(0, height + 0.08, 0)), Vector3(0.24, 0.24, seg_l + 0.4), 0.35)


func _emit_ramp_slab(mb: MeshLib, a: Vector3, b: Vector3, width: float, mat_key: String) -> void:
	var seg_v := b - a
	var seg_l := seg_v.length()
	if seg_l < 0.2:
		return
	var fwd := seg_v / seg_l
	var right := fwd.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	var up := right.cross(fwd).normalized()
	var bs := Basis(right, up, -fwd)
	var mid := (a + b) * 0.5
	var xf := Transform3D(bs, mid + Vector3(0, -0.20, 0))
	mb.begin(mat_key)
	mb.box(xf, Vector3(width, 0.40, seg_l + 0.35), 0.35)
	_add_col_box(xf, Vector3(width, 0.40, seg_l + 0.35))
	for s: float in [-1.0, 1.0]:
		var rp := mid + right * (width * 0.5 - 0.12) * s + Vector3(0, 0.54, 0)
		mb.begin("glass_rail")
		mb.box(Transform3D(bs, rp), Vector3(0.10, 0.96, seg_l), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(bs, rp + Vector3(0, 0.50, 0)), Vector3(0.16, 0.10, seg_l), 0.35)
		_add_col_rail(Transform3D(bs, rp), Vector3(0.22, 1.1, seg_l))


func _emit_zone_arch(mb: MeshLib, pos: Vector3, fwd_dir: Vector3, pillar_mat: String, roof_mat: String, title: String) -> void:
	var f := Vector3(fwd_dir.x, 0.0, fwd_dir.z).normalized()
	var right := f.cross(Vector3.UP).normalized()
	var b := Basis(right, Vector3.UP, -f)
	for s: float in [-1.0, 1.0]:
		var p := pos + right * 5.6 * s
		mb.begin(pillar_mat)
		mb.box(Transform3D(b, p + Vector3(0, 4.8, 0)), Vector3(1.8, 9.6, 1.8), 0.35)
		mb.begin("quartz_trim")
		mb.box(Transform3D(b, p + Vector3(0, 9.85, 0)), Vector3(1.45, 0.45, 1.45), 0.35)
		mb.begin("glow_gold")
		mb.box(Transform3D(b, p + Vector3(0, 10.35, 0)), Vector3(0.45, 0.52, 0.45), 0.35)
		_add_col_box(Transform3D(b, p + Vector3(0, 4.8, 0)), Vector3(1.9, 9.6, 1.9))
	mb.begin("quartz_trim")
	mb.box(Transform3D(b, pos + Vector3(0, 8.8, 0)), Vector3(13.6, 1.5, 1.8), 0.35)
	mb.begin(roof_mat)
	mb.box(Transform3D(b, pos + Vector3(0, 10.3, 0)), Vector3(9.4, 1.6, 1.4), 0.35)
	_add_label(pos + Vector3(0, 13.0, 0), title, 40)


func _emit_courtyard_fence(mb: MeshLib, center: Vector3, size_xz: Vector2, open_side: String, post_mat: String, rail_mat: String) -> void:
	var hw := size_xz.x * 0.5
	var hd := size_xz.y * 0.5
	var sides := [
		["north", Vector3(center.x - hw, center.y, center.z - hd), Vector3(center.x + hw, center.y, center.z - hd)],
		["south", Vector3(center.x - hw, center.y, center.z + hd), Vector3(center.x + hw, center.y, center.z + hd)],
		["west", Vector3(center.x - hw, center.y, center.z - hd), Vector3(center.x - hw, center.y, center.z + hd)],
		["east", Vector3(center.x + hw, center.y, center.z - hd), Vector3(center.x + hw, center.y, center.z + hd)],
	]
	for sd in sides:
		var sname := str(sd[0])
		var a: Vector3 = sd[1]
		var b: Vector3 = sd[2]
		if sname == open_side:
			var mid := (a + b) * 0.5
			var dir := (b - a).normalized()
			_emit_low_fence_run(mb, a, mid - dir * 5.0, post_mat, rail_mat)
			_emit_low_fence_run(mb, mid + dir * 5.0, b, post_mat, rail_mat)
			for s: float in [-1.0, 1.0]:
				var gp := mid + dir * 5.0 * s
				mb.begin(post_mat)
				mb.box(Transform3D(Basis.IDENTITY, gp + Vector3(0, 2.6, 0)), Vector3(1.1, 5.2, 1.1), 0.35)
				mb.begin("glow_gold")
				mb.box(Transform3D(Basis.IDENTITY, gp + Vector3(0, 5.5, 0)), Vector3(0.55, 0.55, 0.55), 0.35)
				_add_col_box(Transform3D(Basis.IDENTITY, gp + Vector3(0, 2.6, 0)), Vector3(1.2, 5.2, 1.2))
		else:
			_emit_low_fence_run(mb, a, b, post_mat, rail_mat)


func _emit_low_fence_run(mb: MeshLib, a: Vector3, b: Vector3, post_mat: String, rail_mat: String) -> void:
	var v := b - a
	var l := v.length()
	if l < 0.8:
		return
	var fwd := v / l
	var right := fwd.cross(Vector3.UP).normalized()
	var bs := Basis(right, Vector3.UP, -fwd)
	var mid := (a + b) * 0.5
	mb.begin(post_mat)
	mb.box(Transform3D(bs, mid + Vector3(0, 0.5, 0)), Vector3(0.55, 1.0, l), 0.35)
	mb.begin(rail_mat)
	mb.box(Transform3D(bs, mid + Vector3(0, 1.45, 0)), Vector3(0.24, 0.22, l), 0.35)
	var posts := maxi(2, int(l / 5.5) + 1)
	for i in range(posts):
		var p := a.lerp(b, float(i) / float(posts - 1))
		mb.begin(post_mat)
		mb.box(Transform3D(Basis.IDENTITY, p + Vector3(0, 1.0, 0)), Vector3(0.7, 2.0, 0.7), 0.35)
	_add_col_rail(Transform3D(bs, mid + Vector3(0, 0.9, 0)), Vector3(0.65, 1.8, l))


func _emit_boarding_pavilion(mb: MeshLib, pos: Vector3, sz: Vector3, wall_mat: String, roof_mat: String, title: String) -> void:
	mb.begin("wet_stone")
	mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.22, 0)), Vector3(sz.x + 0.5, 0.44, sz.z + 0.5), 0.35)
	for sx in [-sz.x * 0.42, sz.x * 0.42]:
		for sz_i in [-sz.z * 0.42, sz.z * 0.42]:
			mb.begin("white_stone")
			mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(sx, 1.1, sz_i)), Vector3(0.85, 2.2, 0.85), 0.35)
			mb.begin(wall_mat)
			mb.cylinder(pos + Vector3(sx, 2.2, sz_i), pos + Vector3(sx, sz.y - 1.1, sz_i), 0.34, 8, true)
			_add_col_cyl(_body_rail, pos + Vector3(sx, (sz.y - 1.0) * 0.5, sz_i), 0.40, sz.y - 1.0)
	# 后侧半砖石候车挡风矮墙
	mb.begin(wall_mat)
	mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 1.35, -sz.z * 0.40)), Vector3(sz.x * 0.72, 2.5, 0.55), 0.35)
	_add_col_box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 1.35, -sz.z * 0.40)), Vector3(sz.x * 0.72, 2.5, 0.55))
	mb.begin("quartz_trim")
	var corn_xf := Transform3D(Basis.IDENTITY, pos + Vector3(0, sz.y - 0.85, 0))
	mb.box(corn_xf, Vector3(sz.x + 1.0, 0.55, sz.z + 1.0), 0.35)
	_add_col_box(corn_xf, Vector3(sz.x + 1.0, 0.55, sz.z + 1.0))
	mb.begin(roof_mat)
	mb.gable_roof(pos + Vector3(0, sz.y - 0.55, 0), sz.x + 0.2, sz.z + 0.2, 2.35, 0.55)
	_add_col_box(Transform3D(Basis.IDENTITY, pos + Vector3(0, sz.y + 0.55, 0)), Vector3(sz.x + 0.6, 2.1, sz.z + 0.6))
	mb.begin("gold_brass")
	mb.box(Transform3D(Basis.IDENTITY, pos + Vector3(0, sz.y + 1.85, 0)), Vector3(sz.x + 0.8, 0.26, 0.32), 0.35)
	_add_label(pos + Vector3(0, sz.y + 2.6, 0), title, 24)


func _add_y_prop(prop_name: String, pos: Vector3, yaw: float = 0.0, sc: float = 1.0) -> void:
	if not _y_batches.has(prop_name):
		var arr: Array[Transform3D] = []
		_y_batches[prop_name] = arr
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), pos)
	(_y_batches[prop_name] as Array[Transform3D]).append(xf)


func _flush_yuushya_batches() -> void:
	for prop_name in _y_batches.keys():
		var xfs: Array[Transform3D] = _y_batches[prop_name]
		YuushyaKit.spawn_multimesh(self, str(prop_name), xfs, 380.0, false, "HaienY_" + str(prop_name))


func _add_label(pos: Vector3, txt: String, fsize: int = 30) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.font_size = clampi(fsize, 20, 28)
	lbl.pixel_size = 0.0105
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color("#fff6d8")
	lbl.outline_modulate = Color("#162844")
	lbl.outline_size = 4
	lbl.visibility_range_end = 22.0 if fsize <= 28 else 32.0
	lbl.position = pos
	add_child(lbl)


func _add_board_label(pos: Vector3, txt: String, yaw: float, fsize: int = 24) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.font_size = clampi(fsize, 18, 24)
	lbl.pixel_size = 0.0105
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.double_sided = true
	lbl.modulate = Color("#fff6d8")
	lbl.outline_modulate = Color("#162844")
	lbl.outline_size = 4
	lbl.visibility_range_end = 26.0
	lbl.position = pos
	lbl.rotation.y = yaw
	add_child(lbl)


func _add_col_box(xf: Transform3D, size: Vector3) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	_body_struct.add_child(cs)


func _add_col_rail(xf: Transform3D, size: Vector3) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	_body_rail.add_child(cs)


func _add_col_cyl(body: StaticBody3D, pos: Vector3, rad: float, h: float) -> void:
	var sh := CylinderShape3D.new()
	sh.radius = rad
	sh.height = h
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)


func _player() -> CharacterBody3D:
	if layer != null:
		return layer.player as CharacterBody3D
	return null
