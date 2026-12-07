extends RefCounted
## 共享世界星图数据中心（供新版 M 键大地图、圆形星海罗盘小地图与 G 键玩法导览共用）。
## 职责：
##   1. 整合原版 147+ 地点、四大世界板块、云岫仙山、天空群岛、五路登空、NPC、实拍机位与景签
##   2. 管理 5 条精选主题漫游线与 6 大页签玩法导览内容（含实时存档进度与当前区域智能推荐）
##   3. 以 PCK 兼容方式（FileAccess 字节读入）共享晴昼 / 星夜 2048x2048 高清航拍底图纹理
##   4. 独立持久化收藏、最近访问、海图昼夜模式与小地图旋转偏好（不改动原版存档与字节码）

const PREFS_DIR := "user://save/renewal_v1"
const PREFS_PATH := "user://save/renewal_v1/atlas_prefs.json"
const BASEMAP_DAY_PATH := "res://data/renewal/map_basemap_day.png"
const BASEMAP_NIGHT_PATH := "res://data/renewal/map_basemap_night.png"
const BASEMAP_META_PATH := "res://data/renewal/map_basemap_meta.json"
const CoralTerrain = preload("res://scripts/renewal/coral_island_terrain.gd")

const DEFAULT_META := {
	"center_x": -140.0,
	"center_z": 20.0,
	"span": 1760.0,
	"size_px": 2048,
	"min_x": -1020.0,
	"max_x": 740.0,
	"min_z": -860.0,
	"max_z": 900.0,
}

const ZONE_NAMES := {
	"Z01": "海风站",
	"Z02": "潮汐海岸",
	"Z03": "花音商店街",
	"Z04": "星光广场",
	"Z05": "声音与舞台",
	"Z06": "光影艺文",
	"Z07": "花间生活",
	"Z08": "云间山林",
	"Z09": "崖湾叠台",
	"ISLAND": "星海珊瑚岛",
	"ISLAND2": "星夜萤火森屿",
	"FAIRY": "云岫仙山",
	"SKY": "天空群岛",
	"HAIEN": "海恩院",
	"BAZAAR": "沧溟元宵古坊市",
}

const HERO_ORIGINAL_IDS := [
	"B01", "B02", "B03", "B04", "B05", "B06", "B08", "B09", "B10", "B11", "B12",
	"Z04", "Z09_COURT", "FARM", "SUMMIT_TEA", "LIGHTHOUSE",
]

const DEMOLISHED_BUILDING_IDS := [
	"H14", "BAKERY", "LISTENING_WEST", "LISTENING_EAST",
	"THEME_EVERYDAY", "CRAFT", "H13", "THEME_WAITING",
	"THEME_FROST", "THEME_BLOSSOM", "H10", "AZURE_VIEW",
	"CASTLE_PAPER", "CASTLE_CLOTH",
]
const RETIRED_CORAL_PLACES := [
	"ISLAND_LOBBY", "VILLA_0", "VILLA_1", "VILLA_2", "VILLA_3",
	"VILLA_WADE_0", "VILLA_WADE_1", "VILLA_WADE_2", "VILLA_WADE_3",
	"PUBLIC_CORAL_0", "PUBLIC_CORAL_1", "PUBLIC_CORAL_2", "PUBLIC_CORAL_3",
]
const CORAL_SAVED_PLACE_ALIASES := {"RENEWAL_CORAL_VILLA": "CORAL_WELCOME"}

var layer: Node
var basemap_meta: Dictionary = DEFAULT_META.duplicate(true)
var tex_day: ImageTexture = null
var tex_night: ImageTexture = null
var sectors: Array[Dictionary] = []
var places: Array[Dictionary] = []
var places_by_id: Dictionary = {}
var routes: Array[Dictionary] = []
var prefs: Dictionary = {
	"favorites": [],
	"recents": [],
	"theme_mode": "auto",
	"minimap_rotate": true,
	"sidebar_collapsed": false,
}

var _built := false
var _basemaps_loaded := false
var _basemap_thread: Thread = null
var _bg_day_img: Image = null
var _bg_night_img: Image = null


func setup(owner_layer: Node) -> void:
	layer = owner_layer
	_load_basemap_meta()
	_start_basemap_thread()
	_load_prefs()
	_build_sectors()
	_build_places()
	_build_routes()
	_built = true


func is_built() -> bool:
	return _built


# ==============================================================================
# Basemap & Projection Helpers
# ==============================================================================

func _load_basemap_meta() -> void:
	basemap_meta = DEFAULT_META.duplicate(true)
	if not FileAccess.file_exists(BASEMAP_META_PATH):
		return
	var txt := FileAccess.get_file_as_string(BASEMAP_META_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		for k in (parsed as Dictionary).keys():
			basemap_meta[k] = (parsed as Dictionary)[k]


func _start_basemap_thread() -> void:
	if _basemaps_loaded or _basemap_thread != null:
		return
	var thread := Thread.new()
	var err := thread.start(Callable(self, "_thread_decode_basemaps"))
	if err == OK:
		_basemap_thread = thread
	else:
		_load_basemap_textures()


func _thread_decode_basemaps() -> void:
	_bg_day_img = _decode_png_image(BASEMAP_DAY_PATH)
	_bg_night_img = _decode_png_image(BASEMAP_NIGHT_PATH)


func _decode_png_image(res_path: String) -> Image:
	if not FileAccess.file_exists(res_path):
		return null
	var bytes := FileAccess.get_file_as_bytes(res_path)
	if bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK or img.is_empty():
		return null
	return img


func ensure_basemaps_loaded(wait_if_busy: bool = true) -> void:
	if _basemaps_loaded:
		return
	if _basemap_thread != null:
		if not wait_if_busy and _basemap_thread.is_alive():
			return
		_basemap_thread.wait_to_finish()
		_basemap_thread = null
		if _bg_day_img != null:
			tex_day = ImageTexture.create_from_image(_bg_day_img)
		if _bg_night_img != null:
			tex_night = ImageTexture.create_from_image(_bg_night_img)
		_bg_day_img = null
		_bg_night_img = null
		if tex_night == null:
			tex_night = tex_day
		_basemaps_loaded = (tex_day != null)
		if _basemaps_loaded:
			return
	_load_basemap_textures()


func _load_basemap_textures() -> void:
	tex_day = _load_png_texture_pck_safe(BASEMAP_DAY_PATH)
	tex_night = _load_png_texture_pck_safe(BASEMAP_NIGHT_PATH)
	if tex_night == null:
		tex_night = tex_day
	_basemaps_loaded = true


func _load_png_texture_pck_safe(res_path: String) -> ImageTexture:
	var img := _decode_png_image(res_path)
	if img == null:
		return null
	return ImageTexture.create_from_image(img)


func world_to_basemap_uv(world_xz: Vector2) -> Vector2:
	var min_x := float(basemap_meta.get("min_x", -1020.0))
	var min_z := float(basemap_meta.get("min_z", -860.0))
	var span := maxf(1.0, float(basemap_meta.get("span", 1760.0)))
	return Vector2((world_xz.x - min_x) / span, (world_xz.y - min_z) / span)


func get_world_night_weight() -> float:
	if layer == null:
		return 0.0
	var atmo: Variant = layer.get("restyle_atmosphere")
	if atmo != null and is_instance_valid(atmo):
		var preset := int(atmo.get("active_preset"))
		if preset == 2:
			return 1.0
		if preset == 1:
			return 0.45
		return 0.0
	var main_node: Variant = layer.get("main")
	if main_node != null:
		var sun: Variant = main_node.get("sun")
		if sun is DirectionalLight3D and (sun as DirectionalLight3D).light_energy < 0.65:
			return 1.0
	return 0.0


func should_use_night_theme() -> bool:
	var mode := str(prefs.get("theme_mode", "auto"))
	if mode == "night":
		return true
	if mode == "day":
		return false
	return get_world_night_weight() >= 0.55


func get_active_basemap() -> ImageTexture:
	if not _basemaps_loaded:
		ensure_basemaps_loaded(false)
	if should_use_night_theme() and tex_night != null:
		return tex_night
	return tex_day


# ==============================================================================
# Preferences Persistence
# ==============================================================================

func _load_prefs() -> void:
	if not FileAccess.file_exists(PREFS_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PREFS_PATH))
	if parsed is Dictionary:
		var d := parsed as Dictionary
		for id_list in ["favorites", "recents"]:
			if not d.get(id_list) is Array:
				continue
			var current_ids: Array = []
			for entry in d[id_list]:
				var id := str(entry)
				id = str(CORAL_SAVED_PLACE_ALIASES.get(id, id))
				if not _is_retired_place(id) and not current_ids.has(id):
					current_ids.append(id)
			prefs[id_list] = current_ids
		if d.has("theme_mode"):
			prefs["theme_mode"] = str(d["theme_mode"])
		if d.has("minimap_rotate"):
			prefs["minimap_rotate"] = bool(d["minimap_rotate"])
		if d.has("sidebar_collapsed"):
			prefs["sidebar_collapsed"] = bool(d["sidebar_collapsed"])


func save_prefs() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREFS_DIR))
	var f := FileAccess.open(PREFS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(prefs, "\t"))
		f.close()


func is_favorite(place_id: String) -> bool:
	var favs: Array = prefs.get("favorites", [])
	return favs.has(place_id)


func toggle_favorite(place_id: String) -> bool:
	var favs: Array = prefs.get("favorites", [])
	var now_fav := false
	if favs.has(place_id):
		favs.erase(place_id)
		now_fav = false
	else:
		favs.push_front(place_id)
		now_fav = true
	prefs["favorites"] = favs
	save_prefs()
	return now_fav


func record_recent(place_id: String) -> void:
	if place_id.is_empty():
		return
	var recs: Array = prefs.get("recents", [])
	recs.erase(place_id)
	recs.push_front(place_id)
	while recs.size() > 16:
		recs.pop_back()
	prefs["recents"] = recs
	save_prefs()


func cycle_theme_mode() -> String:
	var cur := str(prefs.get("theme_mode", "auto"))
	var next := "day" if cur == "auto" else ("night" if cur == "day" else "auto")
	prefs["theme_mode"] = next
	save_prefs()
	return next


func set_minimap_rotate(rot: bool) -> void:
	prefs["minimap_rotate"] = rot
	save_prefs()


func set_sidebar_collapsed(collapsed: bool) -> void:
	prefs["sidebar_collapsed"] = collapsed
	save_prefs()


# ==============================================================================
# Four World Sectors (四大世界板块)
# ==============================================================================

func _build_sectors() -> void:
	sectors = [
		{
			"id": "mainland",
			"name": "主岛 · 山海城镇",
			"short_name": "主岛城镇",
			"subtitle": "海风站星穹汐殿 · 繁花街巷与云间山林",
			"color": Color("#e7c37c"),
			"center": Vector2(40.0, 35.0),
			"zoom": 1.35,
			"lore": "小鞠世界的山海生活主场。从维多利亚玻璃拱顶的「海风站 · 一克拉星穹汐殿」出发，南面是细浪与花音商店街、西海岸矗立着 50 秒缓转的山海星轮摩天轮，向北则延展出花丘田园、溪谷茶亭、云间山林与青岚崖廊。",
			"tags": ["一克拉星穹汐殿", "山海星轮", "单车/观光车", "147处建筑与场馆", "海湾漫游"],
			"hero_ids": ["B01", "RENEWAL_WHEEL", "B02", "B03", "Z04", "B08", "B10"],
		},
		{
			"id": "twin_islands",
			"name": "近海双岛 · 珊瑚与森屿",
			"short_name": "近海双岛",
			"subtitle": "星海珊瑚岛白沙栈道 · 星夜萤火森屿北欧木屋",
			"color": Color("#7fd6c2"),
			"center": Vector2(90.0, 465.0),
			"zoom": 2.45,
			"lore": "沿珊瑚岛的环岛曲折木栈道可走访珊瑚湾迎宾茶居、带主卧与厨吧的白沙椰影海滨居所，以及带二层主卧套房与观潮阳台的东岬双层海墅。西侧的星夜萤火森屿藏着北欧风林屋与玻璃穹顶观星屋，入夜萤火漫林。",
			"tags": ["白沙浅滩", "曲折木栈道", "海岛住房", "北欧林屋", "观光游船"],
			"hero_ids": ["CORAL_WELCOME", "CORAL_SANDS", "CORAL_TIDE", "RENEWAL_FOREST_LODGE"],
		},
		{
			"id": "fairy_mountain",
			"name": "云岫仙山 · 碧海仙境",
			"short_name": "云岫仙山",
			"subtitle": "跨海长桥 · 仙泉叠池自然公园 · 五级天阶与栖霞主殿",
			"color": Color("#9ce2b0"),
			"center": Vector2(-755.0, 318.0),
			"zoom": 2.25,
			"lore": "矗立于主岛正西海域的巍峨仙山巨岛，由跨海石桥直通山脚。桥头南畔铺展着「仙泉叠池 · 花海松崖自然公园」，沿山门长阶按 Shift 助推拾级而上，依次探访洗剑泉、听云亭与山巅栖霞主殿，并可由仙阵御剑直赴浮空花屿与水屿。",
			"tags": ["跨海长桥", "仙泉叠池", "Shift登山助推", "栖霞主殿", "仙山御剑"],
			"hero_ids": ["RENEWAL_FAIRY_PARK", "RENEWAL_FAIRY_GATE", "RENEWAL_FAIRY_SPRING", "RENEWAL_FAIRY_PALACE"],
		},
		{
			"id": "sky_islands",
			"name": "天空群岛 · 五路星河",
			"short_name": "天空群岛",
			"subtitle": "星河望月屿 · 流霞花屿 · 听泉水屿与五路登空网",
			"color": Color("#96c5ff"),
			"center": Vector2(180.0, -330.0),
			"zoom": 1.15,
			"lore": "悬于 90~155m 云海之上的浮空秘境。通过御剑台、北岭滑翔光柱、画廊北崖云缆、海镜鸟居水柱与青岚唤鲸古钟五条各异天路登上云端，唤醒三座星光桥、乘巡云木舟环游望月屿、点亮九处天空景签，共赴终章星海烟花庆典。",
			"tags": ["五路登空", "星光桥唤醒", "巡云木舟", "星海云鲸", "终章星海庆典"],
			"hero_ids": ["SKY_ISLAND_MOON", "SKY_ISLAND_FLOWERS", "SKY_ISLAND_SPRING", "conn1_sword", "conn2_glider", "conn3_lift", "conn4_torii", "conn5_whale"],
		},
		{
			"id": "haien_park",
			"name": "海恩院 · 蔚蓝童话梦境乐园",
			"short_name": "海恩院",
			"subtitle": "20万㎡ 封闭式海风巨园 · 118m 六层海恩巨城 · 五大主题区与室内场馆",
			"color": Color("#6ee2d8"),
			"center": Vector2(568.0, 290.0),
			"zoom": 1.65,
			"lore": "占地约 20 万㎡（原版 3.1 倍）的封闭式迪士尼级海风主题游乐园。外围环绕连续白石铁艺围墙与西正门/南水门自动感应检票大厅，经海韵钟楼迎宾主街直抵 118m 六层「海恩蔚蓝童话巨城」（1F 皇家任务/NPC 中转大厅、2F 水晶镜光迷宫、3F 潮汐管风琴厅、4F 空中茶廊、5F 烟花总控台、6F 118m 皇冠云台），并串联五大主题区、深蓝水晶水族廊、星海天象穹顶剧场、7 大全自由 360° 观景立体游乐与月牙度假湾。",
			"tags": ["118m六层巨城", "任务中转大厅", "五大主题园区", "室内水族/天象馆", "360°无遮挡游乐"],
			"hero_ids": ["HAIEN_PALACE", "HAIEN_WEST_GATE", "HAIEN_LOUNGE", "HAIEN_COASTER", "HAIEN_AQUARIUM", "HAIEN_JELLYFISH", "HAIEN_PLANETARIUM", "HAIEN_MONORAIL", "HAIEN_SOUTH_DOCK"],
		},
		{
			"id": "ancient_bazaar",
			"name": "沧溟古坊市 V7 · 十二万方潮埠大城",
			"short_name": "古坊市",
			"subtitle": "120,700m² 半陆半海大城 · 60栋木楼 · 七大场所 · 双飞虹连屿",
			"color": Color("#f08a5d"),
			"center": Vector2(-58.0, 315.0),
			"zoom": 1.65,
			"lore": "占地约 120,700 平方米的 L 型半陆半海古装大城：东陆灯彩百工与食肆茶戏双街直连三层望潮酒楼、流光灯坊、云锦布庄、百工藏珍与千帆灯廊；西拓浮翠竹林曲水茶苑、百味潮汐大食坊、市舶司货栈亭与月照水上大戏苑，并由双飞虹连屿桥直通星夜萤火森屿。",
			"tags": ["120700m²大城", "8骨架18图腾", "七大重点场所", "月照水上大戏苑", "双飞虹连屿"],
			"hero_ids": ["BAZAAR_GATE", "BAZAAR_BAMBOO_TEA", "BAZAAR_WORKSHOP", "BAZAAR_FOOD_HALL", "BAZAAR_TOWER", "BAZAAR_LANTERN_SHOP", "BAZAAR_BRIDGE", "BAZAAR_TOUHU", "BAZAAR_MOON_THEATER", "BAZAAR_RAINBOW_BRIDGE", "BAZAAR_SOUTH_PORT"],
		},
	]


func get_sector_def(sector_id: String) -> Dictionary:
	for s in sectors:
		if str(s.get("id", "")) == sector_id:
			return s
	return sectors[0] if not sectors.is_empty() else {}


func _is_bazaar_sector_pos(pos: Vector3) -> bool:
	if pos.x >= -218.0 and pos.x <= 136.0 and pos.z >= 152.0 and pos.z < 325.0:
		return true
	if pos.x >= -295.0 and pos.x <= 82.0 and pos.z >= 325.0 and pos.z <= 425.0:
		return true
	if pos.x >= -295.0 and pos.x <= -98.0 and pos.z > 425.0 and pos.z <= 568.0:
		return true
	return false


func classify_world_sector(pos: Vector3) -> String:
	var in_haien_castle := Vector2(pos.x - 568.0, pos.z - 260.0).length() <= 115.0 and pos.y < 155.0
	if pos.y >= 72.0 and not in_haien_castle:
		return "sky_islands"
	if _is_bazaar_sector_pos(pos):
		return "ancient_bazaar"
	if pos.x >= 400.0 and pos.z >= -25.0 and pos.z <= 665.0:
		return "haien_park"
	if pos.x <= -540.0:
		return "fairy_mountain"
	if pos.z >= 375.0 and pos.x >= -260.0 and pos.x < 400.0:
		return "twin_islands"
	return "mainland"


func get_current_region_label(pos: Vector3) -> String:
	var in_haien_castle := Vector2(pos.x - 568.0, pos.z - 260.0).length() <= 115.0 and pos.y < 155.0
	if pos.y >= 72.0 and not in_haien_castle:
		if Vector2(pos.x - 490.0, pos.z + 620.0).length() < 260.0:
			return "星河望月屿 · 云海高空"
		if Vector2(pos.x + 670.0, pos.z - 70.0).length() < 150.0:
			return "流霞花屿 · 浮空花境"
		if Vector2(pos.x + 870.0, pos.z - 535.0).length() < 150.0:
			return "听泉水屿 · 云泉秘境"
		return "天空群岛 · 星河云路"
	if _is_bazaar_sector_pos(pos):
		if pos.x <= -164.0 and pos.z <= 228.0:
			return "沧溟古坊市 · 浮翠竹林曲水茶苑"
		if pos.x <= -64.0 and pos.z <= 268.0:
			return "沧溟古坊市 · 西台地文化雅坊"
		if pos.x <= -170.0 and pos.z >= 274.0 and pos.z <= 345.0:
			return "沧溟古坊市 · 百味潮汐大食坊"
		if pos.x <= -98.0 and pos.z >= 395.0:
			return "沧溟古坊市 · 月照水上大戏苑"
		if pos.z >= 405.0:
			return "沧溟古坊市 · 南海埠与飞虹连屿"
		if pos.x >= 68.0 and pos.z < 286.0:
			return "沧溟古坊市 · 东厢百工作坊院"
		if Vector2(pos.x - 3.0, pos.z - 294.0).length() < 16.0:
			return "沧溟古坊市 · 露天百戏大场"
		if Vector2(pos.x - 15.0, pos.z - 176.0).length() < 18.0:
			return "沧溟古坊市 · 百工藏珍大作坊"
		if pos.x < 14.0:
			return "沧溟古坊市 · 灯彩百工西街" if pos.z <= 325.0 else "沧溟古坊市 · 望潮海港区"
		return "沧溟古坊市 · 食肆茶戏东街" if pos.z <= 325.0 else "沧溟古坊市 · 千帆灯廊与放灯埠"
	if pos.x >= 400.0 and pos.z >= -25.0 and pos.z <= 665.0:
		if Vector2(pos.x - 568.0, pos.z - 260.0).length() < 68.0:
			return "海恩院 · 118m 海恩蔚蓝童话巨城"
		if pos.x < 504.0 and pos.z >= 225.0 and pos.z <= 295.0:
			return "海恩院 · 海韵钟楼迎宾主街"
		if pos.z < 105.0:
			return "海恩院 · 云境星辰高地"
		if pos.z >= 520.0:
			return "海恩院 · 蔚蓝月牙度假湾"
		if pos.z >= 332.0:
			return "海恩院 · 碧波水晶峡谷"
		if pos.x >= 624.0:
			return "海恩院 · 逐浪探险港湾"
		return "海恩院 · 潮汐奇幻庭院"
	if pos.x <= -540.0:
		if Vector2(pos.x + 690.0, pos.z - 365.0).length() < 95.0:
			return "云岫仙山 · 仙泉叠池"
		if pos.y >= 55.0:
			return "云岫仙山 · 栖霞主殿"
		if pos.x > -665.0:
			return "云岫跨海长桥"
		return "云岫仙山"
	if Vector2(pos.x + 420.0, pos.z - 275.0).length() < 75.0:
		return "山海星轮 · 观星海湾"
	if Vector2(pos.x - 280.0, pos.z - 240.0).length() < 68.0:
		return "海风站 · 一克拉星穹汐殿"
	if Vector2(pos.x - 248.0, pos.z - 436.0).length() < 115.0:
		return "星海珊瑚岛"
	if Vector2(pos.x + 72.0, pos.z - 480.0).length() < 115.0:
		return "星夜萤火森屿"
	if layer != null and layer.get("main") != null and layer.main.has_method("zone_for_position"):
		var z: Variant = layer.main.call("zone_for_position", pos)
		if z is Dictionary:
			var zn := str((z as Dictionary).get("name", ""))
			if not zn.is_empty():
				return zn
	return "主岛 · 山海海湾"


# ==============================================================================
# Unified Places Catalog
# ==============================================================================

func _build_places() -> void:
	places.clear()
	places_by_id.clear()

	# 1. 先注册策划级核心亮点（确保优先文案、完整介绍与高辨识度）
	var tower_base := Vector3(10.0, 26.0, -230.0)
	if layer != null and layer.get("grand_tower") != null and is_instance_valid(layer.get("grand_tower")):
		tower_base = layer.get("grand_tower").get("base_pos") as Vector3
	var curated: Array[Dictionary] = [
		{
			"id": "HAIEN_PALACE",
			"name": "海恩蔚蓝童话巨城（118m 六层核心城堡）",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(568.0, 27.5, 260.0),
			"safe": Vector3(506.0, 27.8, 260.0),
			"subtitle": "118m 十二尖塔巨城 · 六层可探索 · 1F 皇家任务/NPC 中转大厅",
			"desc": "海恩院正中护城河岛上的 118m 宏大童话主城（110×100m 底座，十二座蔚蓝鎏金尖塔与四向石拱吊桥）。1F 为 48m 皇家任务与 NPC 中转大厅（驻守汐音/聆潮/泊舟并预留未来任务工位与皇家公告板），2F 藏有水晶镜光迷宫并接驳单轨中心站，3F 为潮汐音乐管风琴与 12 组风铃厅，4F 空中花园茶廊，5F 占星穹顶与三色烟花总控台，6F 为 118m 全海岛皇冠云台。",
			"tags": ["118m宏大巨城", "六层可探索", "1F任务NPC中转", "2F镜光迷宫", "E键全景电梯"],
			"has_floor_plan": true,
		},
		{
			"id": "HAIEN_WEST_GATE",
			"name": "海恩院 · 西正门检票大厅",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(416.0, 8.6, 260.0),
			"safe": Vector3(404.0, 8.8, 260.0),
			"subtitle": "封闭乐园正式入口 · 六通道自动感应发光检票闸机",
			"desc": "全园 1.9 公里白石铁艺围墙的正式主入口。双侧欧式售票塔楼与三拱城门下设 6 通道自动感应闸机，走近自动抬杆致敬并免费发放《海恩院 10 枚游园护照》。",
			"tags": ["正式检票口", "自动感应闸机", "免费游园护照"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_MAIN_STREET",
			"name": "海韵钟楼迎宾主街",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(464.0, 17.8, 260.0),
			"safe": Vector3(454.0, 16.5, 260.0),
			"subtitle": "10 栋高低错落海风商铺 · 可步入纪念品艺廊与甜品茶屋",
			"desc": "模仿经典迪士尼美国小镇大街的仪式轴线，两侧林立 10 栋 2~3 层珊瑚粉、奶油黄与薄荷绿海风楼屋与跨街钟楼，内含可步入的「海风纪念品艺廊」与「海盐焦糖甜品茶屋」，尽头直望 118m 蔚蓝巨城。",
			"tags": ["迎宾主街", "可步入商铺", "城堡仪式轴线"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_COASTER",
			"name": "逐浪飞驰 · 跨海穿城过山车",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(662.0, 26.5, 212.0),
			"safe": Vector3(648.0, 26.8, 212.0),
			"subtitle": "1150m 跨海巨型过山车 · 无遮挡 360° 自由环视 + 穿城瀑布拱门",
			"desc": "位于「逐浪探险港湾」的独立围院站楼。全长约 1,150m，从东崖冲出东海至 x=722 俯瞰无垠碧波并高速穿行巨城 1F 瀑布隧道；支持无遮挡前排第一人称与鼠标/方向键 360° 自由左右看海景（绝不强行回正，按 V 切视角、R 回正）。",
			"tags": ["E键乘骑", "360°自由观景", "跨海大回环", "穿城瀑布隧道"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_FLUME",
			"name": "碧波激流 · 水晶峡谷漂流",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(608.0, 24.5, 376.0),
			"safe": Vector3(598.0, 24.8, 376.0),
			"subtitle": "24 米水晶峡谷双级高架俯冲 · 船首 360° 无遮挡观景",
			"desc": "位于「碧波水晶峡谷」上层站楼，乘贝壳漂流舟沿高架水晶水道穿梭峡谷后直落 24m 激流斜槽溅入碧蓝终池，全程支持自由左右环视。",
			"tags": ["E键乘舟", "24m高架激流", "360°自由观景"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_AQUARIUM",
			"name": "深蓝潮汐 · 水晶水族廊（室内场馆）",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(494.0, 20.0, 396.0),
			"safe": Vector3(494.0, 20.3, 376.0),
			"subtitle": "34m 纯室内拱形海底玻璃隧道 · 动态巡游白鲸与星光鱼群",
			"desc": "坐落于碧波水晶峡谷西侧的大型室内海底展馆。漫步 34m 透明深蓝拱廊，两侧与头顶环游着发光白鲸、蓝鳐与星光珊瑚鱼群，步入即自动盖下水族馆专属印章。",
			"tags": ["纯室内场馆", "海底玻璃隧道", "动态白鲸鱼群"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_PLANETARIUM",
			"name": "星海天象穹顶剧场（室内场馆）",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(536.0, 32.0, 38.0),
			"safe": Vector3(536.0, 32.3, 56.0),
			"subtitle": "28m 星空穹顶室内剧场 · 旋转三环鎏金星象仪与 [E] 星海乐章",
			"desc": "矗立于「云境星辰高地」中心的宏大深蓝星空穹顶室内剧场。大厅中央悬浮着三环联动旋转的鎏金星象仪，步入观星座按 E 可启动「星海星象乐章」加速演出并点亮星海印章。",
			"tags": ["纯室内剧场", "E键星象演出", "28m星穹大厅"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_MONORAIL",
			"name": "云帆环梦 · 四站高空单轨",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(444.0, 26.2, 212.0),
			"safe": Vector3(444.0, 23.3, 198.0),
			"subtitle": "正门 / 巨城 2F / 云境高地 / 度假湾四站随上随下环园",
			"desc": "横跨 20 万㎡ 全园的四站高空玻璃单轨列车，串联西正门站、巨城 2F 中心站、云境高地站与南湾度假站，采用 360° 无遮挡观景座舱，轻松俯瞰五大主题区。",
			"tags": ["E键乘车", "四站环园", "360°自由观景"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_CAROUSEL",
			"name": "玻璃花房 · 双层星海旋转木马",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(476.0, 23.0, 166.0),
			"safe": Vector3(476.0, 23.3, 184.0),
			"subtitle": "「潮汐奇幻庭院」室内玻璃花房穹顶下的浪漫双层木马",
			"desc": "置于八边形透明玻璃花房与围栏花廊之中的双层白金琉璃旋转木马，随温柔八音盒旋律起伏旋转，支持自由环视花房穹顶与窗外 118m 蔚蓝巨城。",
			"tags": ["E键乘骑", "玻璃花房室内", "八音盒旋律"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_PIRATE",
			"name": "乘风帆影 · 探险港海盗大帆船",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(668.0, 26.5, 128.0),
			"safe": Vector3(654.0, 26.8, 128.0),
			"subtitle": "东海悬崖堡垒港湾摆荡 ±55° · 高点极目无边碧海",
			"desc": "位于「逐浪探险港湾」独立石砌堡垒院落内的白金双桅大帆船，面朝开阔东海大幅摆荡，支持无遮挡第一人称自由扭头看海。",
			"tags": ["E键登船", "堡垒围院", "360°观海摆荡"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_SWING",
			"name": "云端听风 · 30m 高空旋转飞椅",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(594.0, 32.0, 46.0),
			"safe": Vector3(594.0, 32.3, 62.0),
			"subtitle": "云境星辰高地 62m 海拔倾斜飞旋 · 360° 迎海风",
			"desc": "矗立于北翼 32m 高台独立栏杆庭院中的海莲飞椅塔，升至 62m 高空倾斜飞旋，自由环顾天空群岛与蔚蓝巨城十二座尖塔。",
			"tags": ["E键乘骑", "高空飞旋", "360°自由观景"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_DROP",
			"name": "汐光云梯 · 42m 双模全景跳楼塔",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(476.0, 32.0, 42.0),
			"safe": Vector3(476.0, 32.3, 58.0),
			"subtitle": "42m 晶格观光塔 · [1] 柔光观海 / [2] 乘风失重双模式",
			"desc": "坐落于云境高地西侧独立院落的全景双模塔，升顶海拔逾 74m，支持自由切换柔光观景或弹性俯冲并 360° 自由环视。",
			"tags": ["E键入座", "双模式切换", "高空全景"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_BEACH",
			"name": "蔚蓝月牙度假湾 · 玻璃栈桥与钢琴步道",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "seaside",
			"tier": "major",
			"pos": Vector3(596.0, 4.2, 594.0),
			"safe": Vector3(568.0, 4.5, 570.0),
			"subtitle": "6 座听海躺椅 · 16 阶贝壳钢琴步道 · 探海 52m 东海玻璃栈桥秋千",
			"desc": "海恩院最南端的滨海度假慢生活湾区。可踩踏 16 阶发光贝壳钢琴步道奏响海风音阶，在白沙滩躺椅 360° 观海放空，或漫步探入东海的 52m 透明玻璃栈桥荡秋千。",
			"tags": ["Relax慢生活", "16阶钢琴步道", "东海玻璃栈桥", "沙滩躺椅"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_SOUTH_DOCK",
			"name": "海恩院 · 南湾水门与游船码头",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(525.0, -1.8, 668.0),
			"safe": Vector3(525.0, 4.1, 634.0),
			"subtitle": "南湾水门 15.7° 双向海滨阶道直通游船码头 · 船首 360° 自由航行",
			"desc": "海恩院南侧水上门户，经四通道自动感应水门检票口与平缓宽阔的 15.7° 海滨石阶木道往返滨海游船码头；登舟后按 V 可切换无遮挡船首观海第一人称，鼠标/方向键 360° 自由看风景直航珊瑚岛、萤火森屿与云岫仙山。",
			"tags": ["E键乘游船", "15.7°双向阶道", "南湾水门检票"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_LOUNGE",
			"name": "海汐冰饮观海阁（2F全海景玻璃幕墙）",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "seaside",
			"tier": "major",
			"pos": Vector3(626.0, 9.0, 550.0),
			"safe": Vector3(612.0, 4.4, 550.0),
			"subtitle": "1F 海风冰饮水吧 · 2F 四周巨幅落地玻璃幕墙 360° 落座看海",
			"desc": "矗立于蔚蓝月牙度假湾东海观景段的双层玻璃休憩阁。1F 设有冷饮特调吧台与歇脚雅座；经 15.9° 舒适木梯登上 2F，四周巨幅落地玻璃幕墙与南挑空观海阳台提供 360° 全景视野，可在任意窗边沙发/摇椅/吧凳按 E 坐下看海。",
			"tags": ["2F玻璃幕墙", "E键点冰饮", "360°落座看海", "双层休息馆"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_JELLYFISH",
			"name": "荧光水母水晶幻境馆",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(646.0, 12.5, 474.0),
			"safe": Vector3(630.0, 12.8, 474.0),
			"subtitle": "纯室内发光水母深海秘境 · [E] 唤醒潮汐极光涟漪",
			"desc": "位于碧波水晶峡谷下层的深蓝半暗梦幻穹顶馆，14 只柔和漂浮的荧光水母围绕珊瑚灯柱曼妙游动，步入按 E 即可唤醒水母群极光律动。",
			"tags": ["纯室内场馆", "荧光水母群", "E键唤醒极光"],
			"has_floor_plan": false,
		},
		{
			"id": "HAIEN_MONORAIL_BAY",
			"name": "云帆单轨 · 度假湾地面入口站",
			"sector": "haien_park",
			"zone_id": "HAIEN",
			"zone_name": "海恩院",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(598.0, 4.2, 570.0),
			"safe": Vector3(598.0, 4.4, 570.0),
			"subtitle": "醒目单轨地面门廊 · 缓坡上站 OR 按 [E] 直达高空站台",
			"desc": "高空单轨南湾地面接驳入口，既可沿 14° 折返发光引桥轻松漫步上站，也可在门口直接按 E 乘星光电梯秒达 16.5m 站台环游全园。",
			"tags": ["空中单轨入口", "E键星光电梯", "<=15°缓坡"],
			"has_floor_plan": false,
		},
		{
			"id": "GRAND_TOWER",
			"name": "星穹天海瞭望塔（200m）",
			"sector": "mainland",
			"zone_id": "Z08",
			"zone_name": "云间山林",
			"category": "landmark",
			"tier": "major",
			"pos": tower_base,
			"safe": tower_base + Vector3(0.0, 0.25, 16.0),
			"subtitle": "200 米全图至高灯塔地标 · 1F 玻璃观光梯直达 360° 顶层",
			"desc": "矗立于主岛中轴北山肩台的宏大灯塔地标。既可沿 22° 盘旋观景阶梯逐层漫步翠林悬廊、碧海观澜厅、浮云星桥阁与鎏金天仪廊，也可在 1F 乘全景玻璃观光梯按 E 丝滑直达 +180m 宽阔 360° 顶层露台，纵览全城、双河、三海岛与天空群岛。",
			"tags": ["200米地标", "E键直达顶层", "360°全景", "盘旋观景梯", "灯塔光束"],
			"has_floor_plan": true,
		},
		{
			"id": "BOAT_WEST_SOURCE",
			"name": "云溪最高源头游船码头",
			"sector": "mainland",
			"zone_id": "Z08",
			"zone_name": "云间山林",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(16.0, 96.0, -618.0),
			"safe": Vector3(16.0, 97.0, -607.0),
			"subtitle": "西主河 96m 最高源头启程 · 顺流漂行入海直达三海岛",
			"desc": "位于陆地西河最高端云溪源头。靠近观光游舟按 E 即可顺流穿越樱溪谷与拱桥直冲入海，无缝切为星海航行直抵云岫仙山、萤火森屿与珊瑚岛，随时按 F 靠岸上岸。",
			"tags": ["E键乘游船", "最高源头出发", "顺流入海", "直达海岛"],
			"has_floor_plan": false,
		},
		{
			"id": "BOAT_EAST_SOURCE",
			"name": "青岚最高源头游船码头",
			"sector": "mainland",
			"zone_id": "Z09",
			"zone_name": "崖湾叠台",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(301.0, 70.0, -392.0),
			"safe": Vector3(312.0, 71.0, -392.0),
			"subtitle": "东主河 70m 最高源头启程 · 穿峡过桥入海航线",
			"desc": "坐落于东主河青岚源头高地。乘舟顺流一路穿越大桥、崖湾与海风运河口，直入星海并畅游三大海岛。",
			"tags": ["E键乘游船", "东河最高源头", "顺流入海", "直达海岛"],
			"has_floor_plan": false,
		},
		{
			"id": "B01",
			"name": "海风站 · 一克拉星穹汐殿",
			"sector": "mainland",
			"zone_id": "Z01",
			"zone_name": "海风站",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(289.0, 3.7, 248.0),
			"safe": Vector3(289.0, 3.7, 248.0),
			"subtitle": "水晶美好年代大跨度玻璃拱顶车站 · 旅程起点",
			"desc": "重塑后的世界迎宾起点。大厅铺设星汐罗盘拼花地镶，镶嵌高精玫瑰花窗，内含微型星光舞台、7 幅精选艺术写真回廊与东侧三层观星钟楼；站长林汐在此守候启程。",
			"tags": ["出生起点", "艺术画廊", "观星钟楼", "林汐驻地", "单车租借"],
			"has_floor_plan": true,
		},
		{
			"id": "RENEWAL_WHEEL",
			"name": "山海星轮（摩天轮）",
			"sector": "mainland",
			"zone_id": "Z02",
			"zone_name": "潮汐海岸",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(-420.0, 4.0, 275.0),
			"safe": Vector3(-412.0, 4.0, 268.0),
			"subtitle": "50 秒悠然环周 · 海湾全景无遮挡舱内观景",
			"desc": "矗立于主岛西岸临海广场的浪漫地标。走上登舱平台按 E 即可落座吊舱，随轮缓缓升至高空饱览整片海湾、双岛与对岸云岫仙山；观星技师阿哲驻守东侧观景台。",
			"tags": ["E键乘坐", "50秒一圈", "舱内环视", "阿哲驻地", "拍照机位"],
			"has_floor_plan": false,
		},
		{
			"id": "RENEWAL_FOREST_LODGE",
			"name": "星夜萤火森屿 · 林屋观星",
			"sector": "twin_islands",
			"zone_id": "ISLAND2",
			"zone_name": "星夜萤火森屿",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(-72.0, 1.5, 479.5),
			"safe": Vector3(-72.0, 1.8, 479.5),
			"subtitle": "北欧松林木屋 · 玻璃穹顶观星屋与萤火提灯",
			"desc": "主岛正南静谧的林海小岛。岛上散落着尖顶北欧木屋与玻璃穹顶观星屋，暮色降临后提灯与萤火交织如童话绘本；守林人苏禾在林屋空坪迎候访客。",
			"tags": ["北欧木屋", "观星穹顶", "苏禾驻地", "隐藏机位", "森系夜景"],
			"has_floor_plan": true,
		},
		{
			"id": "RENEWAL_FAIRY_BRIDGE",
			"name": "云岫跨海长桥",
			"sector": "fairy_mountain",
			"zone_id": "FAIRY",
			"zone_name": "云岫仙山",
			"category": "landmark",
			"tier": "minor",
			"pos": Vector3(-605.0, 4.5, 300.0),
			"safe": Vector3(-655.0, 4.4, 300.0),
			"subtitle": "连通主岛西岸与云岫仙山的石砌海桥",
			"desc": "从摩天轮西侧海岸凌波飞架而出的宽阔长桥，入夜灯火绵延海面，步行、骑单车或驾观光车皆可平稳登岛。",
			"tags": ["登岛必经", "海景灯廊"],
			"has_floor_plan": false,
		},
		{
			"id": "RENEWAL_FAIRY_PARK",
			"name": "仙泉叠池 · 花海松崖公园",
			"sector": "fairy_mountain",
			"zone_id": "FAIRY",
			"zone_name": "云岫仙山",
			"category": "nature",
			"tier": "major",
			"pos": Vector3(-686.0, 4.8, 344.0),
			"safe": Vector3(-664.0, 4.3, 308.0),
			"subtitle": "云岫仙山桥头南麓的叠池溪涧与花海海岬",
			"desc": "紧邻登岛桥头的纯自然水景胜地，碧绿叠池、溪涧瀑布、迎客古松与缤纷花坡层叠铺展，仙山画师青岚驻守花海入口。",
			"tags": ["纯自然公园", "叠池溪瀑", "青岚驻地", "拍照机位"],
			"has_floor_plan": false,
		},
		{
			"id": "RENEWAL_FAIRY_GATE",
			"name": "云岫仙山 · 山门与长阶",
			"sector": "fairy_mountain",
			"zone_id": "FAIRY",
			"zone_name": "云岫仙山",
			"category": "landmark",
			"tier": "minor",
			"pos": Vector3(-752.0, 46.0, 300.0),
			"safe": Vector3(-725.0, 34.5, 300.0),
			"subtitle": "五级石砌台基 · Shift 长阶助推直上云阙",
			"desc": "庄严古雅的仙山山门立于高阶之上，沿白玉护栏长阶奔跑（按住 Shift 可触发登山助推）即可轻松登临仙庭。",
			"tags": ["Shift助推", "五级石阶", "山门牌坊"],
			"has_floor_plan": false,
		},
		{
			"id": "RENEWAL_FAIRY_SPRING",
			"name": "云岫仙山 · 洗剑泉与听云亭",
			"sector": "fairy_mountain",
			"zone_id": "FAIRY",
			"zone_name": "云岫仙山",
			"category": "nature",
			"tier": "minor",
			"pos": Vector3(-804.0, 49.0, 272.0),
			"safe": Vector3(-798.0, 49.0, 280.0),
			"subtitle": "青莲碧水仙庭 · 听云凭栏远眺海天",
			"desc": "山门之内藏幽纳秀的水庭秘境，蓝碧幽灯映照泉池，侧畔飞廊连通听云亭，可静听松涛海风。",
			"tags": ["仙庭水景", "听云亭", "幽蓝夜灯"],
			"has_floor_plan": false,
		},
		{
			"id": "RENEWAL_FAIRY_PALACE",
			"name": "云岫仙山 · 栖霞主殿",
			"sector": "fairy_mountain",
			"zone_id": "FAIRY",
			"zone_name": "云岫仙山",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(-858.0, 66.5, 300.0),
			"safe": Vector3(-842.0, 66.0, 300.0),
			"subtitle": "仙山之巅巍峨主殿 · 连续御剑飞行启程处",
			"desc": "云岫仙山最高台基上的宏伟殿堂，殿前广场俯瞰整片山海。可在此激发七星仙阵、踏剑凌空一次直达流霞花屿与听泉水屿。",
			"tags": ["山巅主殿", "御剑飞行", "连续航线", "360°海景"],
			"has_floor_plan": true,
		},
		{
			"id": "SKY_ISLAND_MOON",
			"name": "星河望月屿",
			"sector": "sky_islands",
			"zone_id": "SKY",
			"zone_name": "天空群岛",
			"category": "sky_island",
			"tier": "major",
			"pos": Vector3(490.0, 146.15, -620.0),
			"safe": Vector3(490.0, 146.5, -603.0),
			"subtitle": "云海主浮空岛 · 巡云木舟与终章星海庆典圣地",
			"desc": "高悬 146m 云端的天空主岛，由十二座云礁星罗拱卫。可乘巡云木舟环岛观光、唤醒三座星光桥、在夜色下踏浮步登暮夜观星高台，并与星遥共启流星烟花庆典。",
			"tags": ["天空主岛", "巡云木舟", "星光桥", "星遥驻地", "终章庆典"],
			"has_floor_plan": false,
		},
		{
			"id": "SKY_ISLAND_FLOWERS",
			"name": "流霞花屿",
			"sector": "sky_islands",
			"zone_id": "SKY",
			"zone_name": "天空群岛",
			"category": "sky_island",
			"tier": "major",
			"pos": Vector3(-670.0, 90.0, 70.0),
			"safe": Vector3(-670.0, 90.6, 70.0),
			"subtitle": "落花云亭 · 云岫仙山北翼浮空花岛",
			"desc": "飘浮于云岫仙山北侧云端的绯霞花岛，花瓣随风飘落，岛上设有「花径听风 / 云亭望山 / 落霞留影」三处天空景签，可由仙山御剑直达。",
			"tags": ["浮空花岛", "3处天空景签", "御剑直达"],
			"has_floor_plan": false,
		},
		{
			"id": "SKY_ISLAND_SPRING",
			"name": "听泉水屿",
			"sector": "sky_islands",
			"zone_id": "SKY",
			"zone_name": "天空群岛",
			"category": "sky_island",
			"tier": "major",
			"pos": Vector3(-870.0, 106.0, 535.0),
			"safe": Vector3(-870.0, 106.6, 535.0),
			"subtitle": "石桥飞瀑 · 云岫仙山南翼浮空水境",
			"desc": "悬于西南云海之上的清泉浮岛，石桥横跨叠瀑水庭，收录「临泉听水 / 石桥观瀑 / 水庭留影」三处天空景签。",
			"tags": ["浮空水岛", "石桥瀑布", "3处天空景签"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_GATE",
			"name": "北口牌坊广场 · 沧溟正门",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(-16.5, 2.85, 154.0),
			"safe": Vector3(-16.5, 2.85, 151.0),
			"subtitle": "北接中南海湾岸陆 · 三座古牌坊通十二万方大城",
			"desc": "沧溟古坊市北口陆地门庭，东西中三座牌坊分别正对浮翠竹林茶苑、西台地与灯彩食肆双街。",
			"tags": ["下马碑", "三间古牌坊", "十二万方大城"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_BAMBOO_TEA",
			"name": "浮翠竹林曲水茶苑",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "culture_shop",
			"tier": "major",
			"pos": Vector3(-205.0, 2.35, 205.0),
			"safe": Vector3(-180.5, 2.35, 205.0),
			"subtitle": "翠竹摇曳、曲水锦鲤、九曲石桥、双层八角望月亭",
			"desc": "西坊江南海滨竹林雅苑，白昼清风竹影留白，入夜竹灯莲影点水，可登望月二层茶台品茗赏景。",
			"tags": ["曲水锦鲤", "八角茶亭", "竹林留白"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_FOOD_HALL",
			"name": "百味潮汐大食坊",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "culture_shop",
			"tier": "major",
			"pos": Vector3(-195.0, 1.85, 308.0),
			"safe": Vector3(-195.0, 1.85, 290.0),
			"subtitle": "巨竹笼门楼 · 8座冒汽明档 · 西港渔船卸鲜",
			"desc": "36×28m 双层回字食坊，1F 八座冒汽明档与西港渔船卸鲜码席相连，2F 食廊与东侧市舶司货栈亭互通。",
			"tags": ["百味明档", "渔港卸鲜", "食饮走吃"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_MOON_THEATER",
			"name": "月照水上大戏苑",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(-150.0, 1.85, 428.0),
			"safe": Vector3(-150.0, 1.85, 456.0),
			"subtitle": "38×30m 架海双层水榭 · 点曲赏戏 / 亲自合奏",
			"desc": "西南港月照湾架海水上大戏苑，三向环形水岸看台与游船观演相映，支持「点曲赏戏」与「1~5 键合奏打铁花」。",
			"tags": ["水上大戏苑", "点曲赏戏", "打铁花", "柳青衣"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_RAINBOW_BRIDGE",
			"name": "双桥连屿飞虹桥",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(-102.0, 6.05, 460.0),
			"safe": Vector3(-110.0, 1.95, 456.0),
			"subtitle": "7.95m 通航净空 · 西/北双飞虹直连星夜萤火森屿",
			"desc": "横跨西南港与森屿之间开阔海道的古风木石拱桥，桥下畅通海湾帆船与观光游舟，直抵萤火森屿林屋。",
			"tags": ["飞虹连屿", "7.95m通航", "直抵森屿"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_LANTERN_SHOP",
			"name": "流光花灯坊 · 随身花灯定制",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "culture_shop",
			"tier": "major",
			"pos": Vector3(29.0, 1.85, 326.0),
			"safe": Vector3(29.0, 1.85, 314.0),
			"subtitle": "陆明盏主理 · 18×18m 阔步大坊＋随身花灯定制台",
			"desc": "18×18m 步入花灯工坊，3 台递进制灯工案与随身花灯定制台齐备，可定制鱼灯、兔灯、荷花灯、折扇与油纸伞。",
			"tags": ["随身定制", "陆明盏", "6m灯坊巷"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_BRIDGE",
			"name": "云锦老布庄 · 晒布染院",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(-34.0, 1.85, 294.0),
			"safe": Vector3(-22.0, 1.85, 294.0),
			"subtitle": "16×18m 布庄织布机＋3.8m大拱门直通西染院",
			"desc": "温娘子主理，店内摆设木织布机、丝绸匹料与染缸，南北双通直入晾布染院。",
			"tags": ["织布机", "染院", "温娘子"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_TOUHU",
			"name": "中陆雅集内院 · 礼乐投壶场",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "amusement",
			"tier": "major",
			"pos": Vector3(13.5, 1.85, 257.0),
			"safe": Vector3(13.5, 1.85, 254.0),
			"subtitle": "双街中脊游艺内院 · 投壶套青瓷赚沧溟通宝",
			"desc": "霍小川在此司仪，青铜投壶与越窑青瓷瓶靶列阵其中，胜负皆赠通宝零惩罚。",
			"tags": ["投壶", "内院", "霍小川"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_TOWER",
			"name": "望潮酒楼 · 松风临街茶楼",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(-10.0, 1.85, 340.0),
			"safe": Vector3(-10.0, 1.85, 322.0),
			"subtitle": "36×28m 三层旗舰戏楼 · 前4.5m无遮挡大堂＋2.4m对称双梯",
			"desc": "撤除中柱遮挡的 36×28m 三层木构戏楼，《归舟》折子戏与二层临水看廊交相辉映。",
			"tags": ["36×28m旗舰楼", "无遮挡六席", "楼层蓝图", "归舟折子戏"],
			"has_floor_plan": true,
		},
		{
			"id": "BAZAAR_STAGE",
			"name": "露天百戏大场 · 杂技喝彩台",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "landmark",
			"tier": "major",
			"pos": Vector3(3.0, 1.85, 294.0),
			"safe": Vector3(0.0, 1.85, 294.0),
			"subtitle": "24×20m 双柱悬挑彩幡木戏棚 · 9m 夯土圆台",
			"desc": "升级悬挑彩幡戏棚与兵器鼓架，可与百戏艺人交互击节喝彩赢取上元逛街手账印章。",
			"tags": ["百戏喝彩", "彩幡木棚", "手账打卡"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_WORKSHOP",
			"name": "百工藏珍大作坊 · 元宵百宝匣",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "culture_shop",
			"tier": "major",
			"pos": Vector3(15.0, 2.85, 176.0),
			"safe": Vector3(15.0, 2.85, 189.0),
			"subtitle": "16×18m 步入展厅 · 八座分层汉白玉藏珍台",
			"desc": "周匠师监造，八座分层汉白玉展台对应八件上元奇珍，随手账打卡与全坊四档繁华同步解锁展示。",
			"tags": ["百工大作坊", "白玉展台", "周匠师"],
			"has_floor_plan": false,
		},
		{
			"id": "BAZAAR_SOUTH_PORT",
			"name": "市舶司货栈亭 · 西湾漕运码埠",
			"sector": "ancient_bazaar",
			"zone_id": "BAZAAR",
			"zone_name": "沧溟古坊市 V7",
			"category": "station_dock",
			"tier": "major",
			"pos": Vector3(-158.0, 1.85, 304.0),
			"safe": Vector3(-158.0, 1.85, 314.0),
			"subtitle": "沈渡主事坐镇 · 4条跨区跑商水路总枢",
			"desc": "市舶司货栈亭直连西南大港渔船与千帆灯廊，可向沈渡领受 4 条跨岛漕运商单并靠港交割。",
			"tags": ["市舶司货栈", "漕运商单", "沈渡", "渔港船泊"],
			"has_floor_plan": false,
		},
	]
	for item in curated:
		_add_place(item)
	_add_coral_places()

	# 2. 接入五路登空入口与天空枢纽（来自 sky_expansion）
	var sky_exp: Variant = layer.get("sky_expansion") if layer != null else null
	if sky_exp != null and is_instance_valid(sky_exp):
		var entries: Variant = sky_exp.get("sky_entries")
		if entries is Array:
			for e in (entries as Array):
				if not (e is Dictionary):
					continue
				var ed := e as Dictionary
				var eid := str(ed.get("id", ""))
				var efrom: Vector3 = ed.get("from", Vector3.ZERO) as Vector3
				var eto: Vector3 = ed.get("to", Vector3.ZERO) as Vector3
				var emode := str(ed.get("mode", ""))
				_add_place({
					"id": eid,
					"name": str(ed.get("name", eid)),
					"sector": "sky_islands",
					"zone_id": "SKY",
					"zone_name": "五路登空枢纽",
					"category": "sky_entry",
					"tier": "major",
					"pos": efrom,
					"safe": efrom + Vector3(0.0, 0.35, 0.0),
					"to_pos": eto,
					"mode": emode,
					"color": ed.get("color", Color("#7fd6c2")),
					"subtitle": "五路登空入口 · 按 %s 启程" % str(ed.get("key", "Y")),
					"desc": str(ed.get("prompt", "前往天空群岛的特色登空通道")),
					"tags": ["五路登空", str(ed.get("key", "Y")), _mode_label(emode)],
					"has_floor_plan": false,
				})
		# 9 处天空景签
		var sites: Variant = sky_exp.get("sites")
		if sites is Array:
			for s in (sites as Array):
				if not (s is Dictionary):
					continue
				var sd := s as Dictionary
				var sid := "sign_" + str(sd.get("id", ""))
				var sp: Vector3 = sd.get("p", Vector3.ZERO) as Vector3
				_add_place({
					"id": sid,
					"name": "天空景签 · " + str(sd.get("title", sid)),
					"sector": "sky_islands",
					"zone_id": "SKY",
					"zone_name": "天空景签",
					"category": "scenic_sign",
					"tier": "minor",
					"pos": sp,
					"safe": sp + Vector3(0.0, 0.4, 0.0),
					"subtitle": "天空群岛打卡景签 · 靠近按 Y 收录",
					"desc": "位于浮空岛风景绝佳处的金色景签石碑，靠近按 Y 键即可录入天空游记。",
					"tags": ["天空景签", "Y键收录"],
					"has_floor_plan": false,
				})

	# 3. 接入 8 处实拍机位（来自 npc_story）
	var story: Variant = layer.get("npc_story") if layer != null else null
	if story != null and is_instance_valid(story) and story.has_method("get_photo_spots"):
		var pspots: Variant = story.call("get_photo_spots")
		if pspots is Array:
			for ps in (pspots as Array):
				if not (ps is Dictionary):
					continue
				var pd := ps as Dictionary
				var ppos: Vector3 = pd.get("spot_pos", Vector3.ZERO) as Vector3
				var is_main := bool(pd.get("is_main", false))
				_add_place({
					"id": "spot_" + str(pd.get("id", "")),
					"photo_id": str(pd.get("id", "")),
					"name": str(pd.get("title", "实拍机位")),
					"sector": classify_world_sector(ppos),
					"zone_id": "PHOTO",
					"zone_name": "主线机位" if is_main else "隐藏机位",
					"category": "photo",
					"tier": "minor",
					"pos": ppos,
					"safe": ppos + Vector3(0.0, 0.3, 0.0),
					"subtitle": "实拍打卡机位 · 按 P 开启取景框",
					"desc": str(pd.get("hint", "到达此处后按 P 键对准构图即可实拍收入相册。")),
					"tags": ["P键拍照", "主线机位" if is_main else "隐藏机位"],
					"has_floor_plan": false,
				})

	# 4. 接入 6 位驻地 NPC（含双位星遥）
	if story != null and is_instance_valid(story) and story.has_method("get_map_markers"):
		var nms: Variant = story.call("get_map_markers")
		if nms is Array:
			for nm in (nms as Array):
				if not (nm is Dictionary):
					continue
				var nd := nm as Dictionary
				var npos: Vector3 = nd.get("pos", Vector3.ZERO) as Vector3
				var nlabel := str(nd.get("label", "驻地伙伴"))
				_add_place({
					"id": str(nd.get("id", "npc")),
					"npc_id": str(nd.get("npc_id", "")),
					"variant": str(nd.get("variant", "")),
					"name": "驻地旅伴 · " + nlabel,
					"short_label": nlabel,
					"sector": classify_world_sector(npos),
					"zone_id": "NPC",
					"zone_name": "寻光旅伴",
					"category": "npc",
					"tier": "major",
					"pos": npos,
					"safe": npos + Vector3(1.2, 0.35, 1.2),
					"color": nd.get("color", Color("#f2d68a")),
					"subtitle": "《海风星图·寻光之旅》驻地伙伴 · 靠近按 E / Y 对话",
					"desc": "与 %s 对话可推进寻光主线、承接无倒计时悠闲送件，TA 还会感知当前晴雨昼夜与你的出行方式。" % nlabel,
					"tags": ["E/Y对话", "寻光主线", "暖心回信"],
					"has_floor_plan": false,
				})

	# 5. 整合原版 bay_layout 的 147+ 建筑与地点（保留完整搜索与室内楼层图引用）
	_ingest_original_places()


func _add_coral_places() -> void:
	var villas: Array = []
	var architecture := layer.get("island_arch_rebuild") as Node
	if is_instance_valid(architecture) and architecture.has_method("get_coral_villas"):
		villas = architecture.call("get_coral_villas") as Array
	else:
		var iar_scr: Script = load("res://scripts/renewal/island_arch_rebuild.gd") as Script
		if iar_scr != null:
			villas = iar_scr.call("get_static_coral_villas") as Array
	if villas.is_empty():
		return
	var details := {
		"CORAL_WELCOME": ["沿海陶瓦茶居与迎宾厅", "从南侧暖石缓坡步入，东侧设迎宾茶饮吧台与藏书架，西侧临窗安排海景会客沙发；建筑师海音驻留于东侧海景栈台。", ["海音驻地", "茶居", "拍照机位"]],
		"CORAL_SANDS": ["白沙海滨住宅 · 含主卧厨吧", "从东侧坡道入室，西北角设木格栅主卧床榻与衣柜，东北为开放式厨餐岛台，西南客厅直通可步入的日落观海木露台。", ["海景住房", "主卧厨吧", "白沙滩"]],
		"CORAL_TIDE": ["东岬双层海墅 · 复式主卧与观潮阳台", "一层设海岛书茶客厅与小茶吧，沿北侧折返木梯上二层可探访四柱床海景主卧套房，推门即为外挑躺椅观潮阳台。", ["复式住房", "双层海墅", "观潮阳台"]],
	}
	for villa: Dictionary in villas:
		var id := str(villa["id"])
		var caption: Array = details[id]
		var tags: Array = ["海岛住房", "环岛木栈道"]
		tags.append_array(caption[2])
		_add_place({
			"id": id, "name": str(villa["name"]), "sector": "twin_islands",
			"zone_id": "ISLAND", "zone_name": ZONE_NAMES["ISLAND"],
			"category": "landmark", "tier": "major", "pos": villa["center"],
			"safe": (villa["approach"] as Vector3) + Vector3.UP * 0.12,
			"subtitle": caption[0], "desc": caption[1], "tags": tags,
			"has_floor_plan": true, "coral_villa": villa,
		})

	var dock := layer.get("river_cruise") as Node
	var pier := Vector3(196.0, -1.82, 398.0)
	var dock_landing := CoralTerrain.DOCK_LANDING
	if is_instance_valid(dock):
		var dock_info: Dictionary = dock.call("_dock_by_id", "island_coral")
		pier = dock_info.get("pier_tip", pier)
		dock_landing = dock_info.get("landing", dock_landing)
	for row in [
		["ISLAND", "星海珊瑚岛 · 登岛口", "landmark", CoralTerrain.SEA_WALK_ARRIVAL, CoralTerrain.SEA_WALK_ARRIVAL,
			"环湾栈道登岛口", "从既有跨海栈道上岛，在入口沿环岛木栈道前往三栋海墅、滨海码头与两端观景台。"],
		["CORAL_DOCK", "星海珊瑚岛码头", "amusement", pier, dock_landing,
			"北湾观光游船码头", "沿北岸坡道到码头按 E 登舟，乘船经过码头附近时也可按 F 靠岸。"],
		["SHALLOWS_ISLAND", "白沙西岬 · 观海台", "nature", CoralTerrain.WEST_LOOKOUT, CoralTerrain.WEST_LOOKOUT,
			"白沙与浅海观景栈台", "沿西岸蜿蜒的木栈道走向白沙外的观海台，可在栏边看日落与潮水。"],
		["CORAL_CAPE", "珊瑚东岬 · 礁池观景台", "nature", CoralTerrain.HIGH_CAPE, CoralTerrain.HIGH_CAPE,
			"珊瑚礁池与海岬挑台", "东岸礁石环绕的潮池观景点，沿木栈道跨过潮池曲桥即可前往东岬观潮双层海墅。"],
	]:
		var point: Vector3 = row[4]
		_add_place({
			"id": row[0], "name": row[1], "category": row[2], "pos": row[3],
			"safe": point + Vector3.UP * 0.12, "subtitle": row[5], "desc": row[6],
			"sector": "twin_islands", "zone_id": "ISLAND", "zone_name": ZONE_NAMES["ISLAND"],
			"tier": "major", "tags": ["环岛木栈道"], "has_floor_plan": false,
		})


func _is_retired_place(id: String) -> bool:
	return DEMOLISHED_BUILDING_IDS.has(id) or RETIRED_CORAL_PLACES.has(id)


func _ingest_original_places() -> void:
	if layer == null or layer.get("world") == null:
		return
	var spec: Variant = layer.world.get("spec")
	if not (spec is Dictionary):
		return
	var bay: Variant = (spec as Dictionary).get("bay_layout", {})
	if not (bay is Dictionary):
		return
	var bay_d := bay as Dictionary
	var venues: Dictionary = bay_d.get("venues", {}) if bay_d.get("venues") is Dictionary else {}
	var living_map := {}
	if bay_d.get("living_houses") is Array:
		for lh in (bay_d["living_houses"] as Array):
			if lh is Dictionary:
				living_map[str((lh as Dictionary).get("id", ""))] = lh

	# 5a. creative_places (主建筑与带楼层场馆)
	if bay_d.get("creative_places") is Array:
		for raw in (bay_d["creative_places"] as Array):
			if not (raw is Dictionary):
				continue
			var cp := raw as Dictionary
			var pid := str(cp.get("id", ""))
			if pid.is_empty() or _is_retired_place(pid):
				continue
			var center_v: Variant = cp.get("center", [0.0, 0.0, 0.0])
			var door_v: Variant = cp.get("door", center_v)
			var pos := _arr3(center_v)
			var safe := _arr3(door_v)
			var pname := str(cp.get("name", pid))
			var role := str(cp.get("role", "venue"))
			var vinfo: Dictionary = venues.get(pid, {}) as Dictionary if venues.has(pid) else {}
			var zid := str(vinfo.get("zone", _guess_zone_id(pos)))
			var zname := str(ZONE_NAMES.get(zid, "主岛城镇"))
			var floor_entries: Variant = cp.get("floor_entries", [])
			var has_fp := (floor_entries is Array and (floor_entries as Array).size() > 0) or (cp.get("floors") is Array and (cp.get("floors") as Array).size() > 0) or not str(cp.get("layout", "")).is_empty()
			if places_by_id.has(pid):
				# 补充已有策划项的原版数据引用（如 B01 等）
				var existing: Dictionary = places_by_id[pid]
				existing["orig_place"] = _build_orig_place_dict(pid, pname, pos, safe)
				existing["has_floor_plan"] = has_fp
				continue
			var is_hero := HERO_ORIGINAL_IDS.has(pid)
			var subtitle := str(vinfo.get("subtitle", _role_subtitle(role)))
			_add_place({
				"id": pid,
				"name": pname,
				"sector": classify_world_sector(pos),
				"zone_id": zid,
				"zone_name": zname,
				"category": _role_to_category(role),
				"tier": "major" if is_hero else "minor",
				"pos": pos,
				"safe": safe,
				"subtitle": subtitle,
				"desc": "%s · 位于「%s」片区，支持安全传送直达门前%s。" % [subtitle, zname, "，并可查看建筑室内楼层布局" if has_fp else ""],
				"tags": _role_tags(role, has_fp),
				"has_floor_plan": has_fp,
				"orig_place": _build_orig_place_dict(pid, pname, pos, safe),
			})

	# 5b. extra_places (生活小屋、船坞、观景点与片区细分点)
	if bay_d.get("extra_places") is Array:
		for raw in (bay_d["extra_places"] as Array):
			if not (raw is Dictionary):
				continue
			var ep := raw as Dictionary
			var pid := str(ep.get("id", ""))
			if pid.is_empty() or _is_retired_place(pid) or places_by_id.has(pid):
				continue
			var wx := float(ep.get("x", 0.0))
			var wz := float(ep.get("z", 0.0))
			var wy := float(layer.world.call("height_at", wx, wz)) if layer.world.has_method("height_at") else 0.0
			var pos := Vector3(wx, wy, wz)
			var safe := _arr3(ep.get("safe", [wx, wy + 0.3, wz]))
			var pname := str(ep.get("name", pid))
			var kind := str(ep.get("kind", "spot"))
			var zid := _guess_zone_id(pos)
			var zname := str(ZONE_NAMES.get(zid, "山海海湾"))
			var is_hero := HERO_ORIGINAL_IDS.has(pid)
			var lh: Dictionary = living_map.get(pid, {}) as Dictionary if living_map.has(pid) else {}
			var subtitle := _kind_subtitle(kind, lh)
			_add_place({
				"id": pid,
				"name": pname,
				"sector": classify_world_sector(pos),
				"zone_id": zid,
				"zone_name": zname,
				"category": _kind_to_category(kind),
				"tier": "major" if is_hero else "minor",
				"pos": pos,
				"safe": safe,
				"subtitle": subtitle,
				"desc": "%s · 坐落于「%s」，可随时传送前往漫步打卡。" % [subtitle, zname],
				"tags": _kind_tags(kind),
				"has_floor_plan": false,
				"orig_place": _build_orig_place_dict(pid, pname, pos, safe),
			})


func _add_place(d: Dictionary) -> void:
	var pid := str(d.get("id", ""))
	if pid.is_empty() or _is_retired_place(pid):
		return
	places_by_id[pid] = d
	places.append(d)


func _build_orig_place_dict(pid: String, pname: String, pos: Vector3, safe: Vector3) -> Dictionary:
	return {
		"id": pid,
		"name": pname,
		"x": pos.x,
		"z": pos.z,
		"safe": [safe.x, safe.y, safe.z],
	}


func _arr3(v: Variant) -> Vector3:
	if v is Vector3:
		return v as Vector3
	if v is Array and (v as Array).size() >= 3:
		var a := v as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


func _guess_zone_id(pos: Vector3) -> String:
	if pos.x <= -540.0:
		return "FAIRY"
	if pos.z >= 375.0 and pos.x >= 110.0:
		return "ISLAND"
	if pos.z >= 375.0 and pos.x < 110.0 and pos.x > -260.0:
		return "ISLAND2"
	if layer != null and layer.get("world") != null:
		var layout: Variant = layer.world.get("layout")
		if layout != null and layout.has_method("zone_id"):
			var zid := str(layout.call("zone_id", pos))
			if not zid.is_empty():
				return zid
	return "Z02"


func _mode_label(mode: String) -> String:
	match mode:
		"sword": return "御剑直飞"
		"glider": return "光柱滑翔"
		"lift": return "云崖缆车"
		"water_portal": return "海镜水柱"
		"whale": return "星海云鲸"
		_: return "天空通道"


func _role_to_category(role: String) -> String:
	match role:
		"station", "dock", "pier": return "station_dock"
		"house", "home", "living": return "living"
		"nature", "garden", "park": return "nature"
		_: return "culture_shop"


func _role_subtitle(role: String) -> String:
	match role:
		"station": return "山海交通枢纽"
		"cafe", "drink": return "海风饮品与轻食小馆"
		"shop", "market": return "特色文创与纪念小店"
		"gallery", "art", "cinema", "stage": return "艺文展馆与光影空间"
		"house", "home": return "山海生活主题居所"
		_: return "主岛特色主题建筑"


func _role_tags(role: String, has_fp: bool) -> Array[String]:
	var out: Array[String] = []
	match role:
		"station": out.append("交通驿站")
		"cafe", "drink": out.append("海景茶歇")
		"gallery", "art": out.append("艺文展陈")
		"stage", "cinema": out.append("影音舞台")
		_: out.append("主题建筑")
	if has_fp:
		out.append("支持室内楼层图")
	return out


func _kind_to_category(kind: String) -> String:
	match kind:
		"house": return "living"
		"dock", "boat", "station": return "station_dock"
		"nature", "garden", "farm", "pasture", "view": return "nature"
		"amusement", "pool": return "amusement"
		_: return "culture_shop"


func _kind_subtitle(kind: String, lh: Dictionary) -> String:
	if not lh.is_empty():
		var orig := str(lh.get("original_name", ""))
		if not orig.is_empty():
			return "海湾主题生活小屋（原 %s）" % orig
		return "海湾主题生活小屋"
	match kind:
		"dock", "boat": return "亲海游船码头"
		"view": return "山海绝佳观景台"
		"farm", "pasture": return "花丘田园风光区"
		_: return "山海风物打卡点"


func _kind_tags(kind: String) -> Array[String]:
	match kind:
		"house": return ["主题小屋", "慢生活"]
		"dock", "boat": return ["游船码头", "亲水体验"]
		"view": return ["观景打卡"]
		_: return ["探索地点"]


# ==============================================================================
# 5 Curated Thematic Routes (5 条精选主题漫游线)
# ==============================================================================

func _build_routes() -> void:
	routes = [
		{
			"id": "route_bay_romance",
			"name": "海风海湾漫步",
			"color": Color("#f3cd7a"),
			"duration": "约 8 分钟 · 适合步行/单车",
			"desc": "从水晶穹顶海风站出发，沿着潮汐海岸与花音商店街一路吹海风，傍晚抵达山海星轮乘舱看日落。",
			"stops": ["B01", "B02", "Z04", "RENEWAL_WHEEL"],
		},
		{
			"id": "route_fairy_ascent",
			"name": "云岫仙山登顶",
			"color": Color("#7fe3b6"),
			"duration": "约 10 分钟 · 含自然公园与长阶",
			"desc": "自摩天轮跨海长桥登岛，先游仙泉叠池花海公园，再沿五级长阶经山门、洗剑泉直抵栖霞主殿御剑凌空。",
			"stops": ["RENEWAL_WHEEL", "RENEWAL_FAIRY_BRIDGE", "RENEWAL_FAIRY_PARK", "RENEWAL_FAIRY_GATE", "RENEWAL_FAIRY_SPRING", "RENEWAL_FAIRY_PALACE"],
		},
		{
			"id": "route_sky_network",
			"name": "五路登空环游",
			"color": Color("#7bc8ff"),
			"duration": "约 12 分钟 · 海陆空全览",
			"desc": "串联画廊北崖云缆、北岭滑翔光柱、东岬御剑台、青岚唤鲸古钟与海镜鸟居水柱，登上星河望月屿环游云海。",
			"stops": ["conn3_lift", "conn2_glider", "conn1_sword", "conn5_whale", "conn4_torii", "SKY_ISLAND_MOON"],
		},
		{
			"id": "route_photo_light",
			"name": "寻光实拍打卡",
			"color": Color("#f7a98f"),
			"duration": "约 10 分钟 · P 键摄影路线",
			"desc": "按序串起海风站、山海星轮、萤火森屿、珊瑚岛玻璃墅、仙泉叠池、海镜鸟居与望月屿，集齐实拍明信片相册。",
			"stops": ["spot_photo_haifeng_station", "spot_photo_star_wheel", "spot_photo_firefly_forest", "spot_photo_coral_villa", "spot_photo_fairy_spring", "spot_photo_sea_torii", "spot_photo_moon_island"],
		},
		{
			"id": "route_twin_resort",
			"name": "双岛度假慢游",
			"color": Color("#9ce8e2"),
			"duration": "步行或乘船",
			"desc": "从海风站到北湾码头，循环岛木栈道游览三栋海墅与两端海岬，再渡往星夜萤火森屿。",
			"stops": ["B01", "CORAL_DOCK", "CORAL_WELCOME", "CORAL_CAPE", "CORAL_TIDE", "CORAL_SANDS", "SHALLOWS_ISLAND", "RENEWAL_FOREST_LODGE"],
		},
		{
			"id": "route_haien_park",
			"name": "海恩院 · 20万㎡ 童话巨城全园巡礼",
			"color": Color("#6ee2d8"),
			"duration": "约 20 分钟 · 五大主题区 + 六层巨城",
			"desc": "从海风站步入西正门检票大厅与海韵钟楼迎宾主街，入驻 118m 六层海恩蔚蓝童话巨城 1F 任务中转大厅拜访汐音/聆潮/泊舟，再畅游玻璃花房木马、跨海过山车、深蓝水晶水族廊、星海天象穹顶剧场与月牙度假湾。",
			"stops": ["B01", "HAIEN_WEST_GATE", "HAIEN_MAIN_STREET", "HAIEN_PALACE", "HAIEN_CAROUSEL", "HAIEN_PLANETARIUM", "HAIEN_SWING", "HAIEN_COASTER", "HAIEN_FLUME", "HAIEN_AQUARIUM", "HAIEN_BEACH", "HAIEN_SOUTH_DOCK"],
		},
		{
			"id": "route_ancient_bazaar",
			"name": "沧溟古坊市 · 十二万方夜游",
			"color": Color("#f08a5d"),
			"duration": "约 16 分钟 · 东陆古街至西南戏港与飞虹森屿",
			"desc": "自北口牌坊入城，漫步百工藏珍、浮翠竹林曲水茶苑、百味潮汐大食坊与市舶司货栈，观望潮酒楼与月照水上大戏苑五音铁花，穿流光灯坊放莲灯后跨双飞虹桥赴萤火森屿。",
			"stops": ["BAZAAR_GATE", "BAZAAR_BAMBOO_TEA", "BAZAAR_WORKSHOP", "BAZAAR_TOUHU", "BAZAAR_FOOD_HALL", "BAZAAR_SOUTH_PORT", "BAZAAR_TOWER", "BAZAAR_LANTERN_SHOP", "BAZAAR_MOON_THEATER", "BAZAAR_RAINBOW_BRIDGE"],
		},
	]


func get_route_points(route_def: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var stops: Array = route_def.get("stops", [])
	for sid in stops:
		var id_s := str(sid)
		if places_by_id.has(id_s):
			out.append(places_by_id[id_s])
	return out


func find_places(query: String, sector_filter: String = "") -> Array[Dictionary]:
	var q := query.strip_edges().to_lower()
	var out: Array[Dictionary] = []
	for p in places:
		if not sector_filter.is_empty() and str(p.get("sector", "")) != sector_filter:
			continue
		if q.is_empty():
			out.append(p)
			continue
		var hay := (
			str(p.get("name", "")) + " " +
			str(p.get("subtitle", "")) + " " +
			str(p.get("zone_name", "")) + " " +
			" ".join(p.get("tags", []))
		).to_lower()
		if hay.contains(q):
			out.append(p)
	return out


# ==============================================================================
# Live Progress Snapshot (for Gameplay Guide & Map Badges)
# ==============================================================================

func get_live_progress() -> Dictionary:
	var prog := {
		"stamps_done": 0,
		"stamps_total": 3,
		"photos_done": 0,
		"photos_total": 8,
		"deliveries_done": 0,
		"deliveries_total": 5,
		"finale_done": false,
		"sky_signs_done": 0,
		"sky_signs_total": 9,
		"bridges_done": 0,
		"bridges_total": 3,
		"bazaar_keepsakes": 0,
		"bazaar_keepsakes_total": 8,
		"bazaar_prosperity": 0,
	}
	if layer == null:
		return prog
	var story: Variant = layer.get("npc_story")
	if story != null and is_instance_valid(story) and story.has_method("get_journal_snapshot"):
		var snap_v: Variant = story.call("get_journal_snapshot")
		if snap_v is Dictionary:
			var snap := snap_v as Dictionary
			prog["stamps_done"] = int(snap.get("region_stamps_count", 0))
			prog["stamps_total"] = maxi(1, int(snap.get("region_stamps_total", 3)))
			prog["finale_done"] = bool(snap.get("finale_completed", false))
			var phs: Variant = snap.get("photos", [])
			if phs is Array:
				prog["photos_total"] = maxi(1, (phs as Array).size())
				var pc := 0
				for ph in (phs as Array):
					if ph is Dictionary and bool((ph as Dictionary).get("captured", false)):
						pc += 1
				prog["photos_done"] = pc
			var dels: Variant = snap.get("deliveries", [])
			if dels is Array:
				prog["deliveries_total"] = maxi(1, (dels as Array).size())
				var dc := 0
				for dl in (dels as Array):
					if dl is Dictionary and bool((dl as Dictionary).get("completed", false)):
						dc += 1
				prog["deliveries_done"] = dc
	var sky: Variant = layer.get("sky_expansion")
	if sky != null and is_instance_valid(sky):
		var rec: Variant = sky.get("recorded")
		if rec is Dictionary:
			prog["sky_signs_done"] = (rec as Dictionary).size()
		var sites: Variant = sky.get("sites")
		if sites is Array and (sites as Array).size() > 0:
			prog["sky_signs_total"] = (sites as Array).size()
		var bridges: Variant = sky.get("star_bridges")
		if bridges is Array:
			prog["bridges_total"] = (bridges as Array).size()
			var bc := 0
			for i in range((bridges as Array).size()):
				if sky.has_method("has_awakened_bridge") and bool(sky.call("has_awakened_bridge", i)):
					bc += 1
			prog["bridges_done"] = bc
	var baz: Variant = layer.get("ancient_bazaar")
	if baz != null and is_instance_valid(baz) and baz.has_method("get_progress_snapshot"):
		var bsnap: Variant = baz.call("get_progress_snapshot")
		if bsnap is Dictionary:
			prog["bazaar_keepsakes"] = int((bsnap as Dictionary).get("keepsake_count", 0))
			prog["bazaar_prosperity"] = int((bsnap as Dictionary).get("prosperity_tier", 0))
	return prog


# ==============================================================================
# 6-Tab Gameplay Guide Catalog (G 键玩法导览数据)
# ==============================================================================

func get_guide_tabs() -> Array[Dictionary]:
	var prog := get_live_progress()
	return [
		{
			"id": "quickstart",
			"label": "① 快速上手",
			"title": "基础操作与世界热键总览",
			"intro": "小鞠世界是一座零压力、自由探索的山海与天空治愈乐园。下面汇总了全部常用按键与实用技巧，随时按 G 可再次查阅。",
			"key_rows": [
				["W A S D / 方向键", "自由移动 · 滑翔转向 · 3D 俯视平移"],
				["Shift", "奔跑加速 · 云岫仙山长阶登山助推 · 滑翔俯冲加速"],
				["Space", "跳跃 · 仙山二段跳 · 拍照快门 · 离开部分载具"],
				["E / Y", "与驻地 NPC 对话 · 登摩天轮 · 乘船骑车 · 激发登空设施与收录景签"],
				["M", "打开全新「山海星图」大地图（支持昼夜切换、路线高亮与安全传送）"],
				["G", "打开 / 关闭本「世界玩法导览」手册"],
				["J", "打开《海风星图手札》（主线印章 / 实拍相册 / 暖心回信 / 庆典回放）"],
				["P", "开启纯净摄影取景框（8 处打卡机位 + 任意地点自由风景抓拍）"],
				["V", "切换 3D 实时全局俯视相机（右键拖图 · 滚轮升降 · 左键直传）"],
				["H / Esc", "H 收起或展开右上角任务条 · Esc 退出当前弹窗 / 飞行 / 取景"],
				["F6 / B / Tab", "F6 切换昼夜与天气 · B 打开背包 · Tab 打开收藏图鉴 · O/V 视角"],
			],
			"cards": [
				{
					"title": "安全传送与探索兜底",
					"badge": "随时可用",
					"desc": "在 M 键「山海星图」中点击任意地标或空地即可安全传送，系统会自动预载周边地形与建筑并寻找稳固落点；如果不慎落水，可沿近岸游回或按 F 键一键返回安全岸边。",
					"place_id": "B01",
				},
				{
					"title": "昼夜氛围与实时世界感知",
					"badge": "沉浸体验",
					"desc": "游戏拥有晴日、夕阳、星夜与细雨氛围。驻地 NPC 会随天气与你的交通方式说出不同对话，天空群岛的星辉浮步与萤火虫也会在夜幕下悄然点亮。",
					"place_id": "RENEWAL_WHEEL",
				},
			],
		},
		{
			"id": "sectors",
			"label": "② 四大片区",
			"title": "山海陆空四大世界板块导览",
			"intro": "整个世界横跨 1600m × 1440m，由主岛山海城镇、近海双岛、云岫仙山与高空群岛组成，每一片区都有独特建筑风格与玩法。",
			"cards": [
				{
					"title": "主岛 · 山海城镇与一克拉星穹汐殿",
					"badge": "147+ 处可探索地点",
					"desc": "以水晶美好年代风格重塑的海风站为中心，串联潮汐海岸、花音商店街、星光广场、光影艺文馆、花丘田园与云间山林，适合骑行与慢步打卡。",
					"place_id": "B01",
				},
				{
					"title": "近海双岛 · 星海珊瑚岛 & 星夜萤火森屿",
					"badge": "双主题度假海岛",
					"desc": "从登岛口沿曲折木栈道逛珊瑚岛的三栋海墅、白沙滩与潮汐礁池，也可去萤火森屿探访松林木屋与玻璃穹顶。",
					"place_id": "CORAL_WELCOME",
				},
				{
					"title": "云岫仙山 · 碧海仙境与自然公园",
					"badge": "跨海直通仙山",
					"desc": "从摩天轮正西过跨海长桥即可登岛。桥头南侧是仙泉叠池花海公园，沿五级石砌天阶拾级而上可探访洗剑泉、听云亭与栖霞主殿。",
					"place_id": "RENEWAL_FAIRY_PALACE",
				},
				{
					"title": "天空群岛 · 星河望月屿与双浮空屿",
					"badge": "90~155m 云海仙境",
					"desc": "悬于碧海之上的三座主题浮空岛与十二组云礁，串联星光桥、巡云木舟与暮夜观星高台，是《海风星图》终章庆典舞台。",
					"place_id": "SKY_ISLAND_MOON",
				},
				{
					"title": "海恩院 · 20万㎡ 蔚蓝童话梦境乐园",
					"badge": "3.1倍扩园 · 118m 六层巨城",
					"desc": "封闭围墙与双检票大厅环抱五大主题园区，118m 六层海恩巨城承担全园任务与 NPC 中转，更含深蓝水晶水族廊、星海天象穹顶剧场与 7 大 360° 自由观景立体游乐。",
					"place_id": "HAIEN_PALACE",
				},
				{
					"title": "沧溟元宵古坊市 · 唐宋朱柱青瓦水市千灯",
					"badge": "百宝匣 %d/8" % int(prog.get("bazaar_keepsakes", 0)),
					"desc": "于西南海域新开的唐宋步行古坊市。经迎仙/月影双海桥直达，可提手提暖光花灯走集市、玩投壶、放莲花灯猜古典灯谜、押运市舶商船并奏五音赏水上打铁花。",
					"place_id": "BAZAAR_GATE",
				},
			],
		},
		{
			"id": "land_sea",
			"label": "③ 海陆游乐",
			"title": "海恩院游乐园、载具出行与山海星轮",
			"intro": "主岛东南 20 万㎡「海恩院」封闭主题游乐园汇聚 118m 六层巨城、2 座纯室内场馆与 7 大 360° 无遮挡立体游乐，游船亦全面支持船首自由环视。",
			"cards": [
				{
					"title": "118m 海恩蔚蓝童话巨城（6层探索 & 任务 NPC 中转）",
					"badge": "1F~6F 全可玩",
					"desc": "1F 皇家任务中转大厅（汐音/聆潮/泊舟 + 公告板 + 未来扩展工位），2F 水晶镜光迷宫，3F 潮汐管风琴厅，4F 空中花园茶廊，5F 烟花总控台，6F 118m 皇冠云台。",
					"place_id": "HAIEN_PALACE",
				},
				{
					"title": "7 大立体游乐 + 游船全新 360° 自由观景视角",
					"badge": "V 切视角 · R 回正",
					"desc": "过山车、激流漂流、四站单轨、花房木马、海盗船、高空飞椅、跳楼塔与全岛游船全部升级无遮挡第一人称，鼠标或方向键/A/D 可自由左右上下看风景且绝不强行回正。",
					"place_id": "HAIEN_COASTER",
				},
				{
					"title": "深蓝潮汐水晶水族廊 & 星海天象穹顶剧场",
					"badge": "两大纯室内场馆",
					"desc": "步入 34m 深蓝海底玻璃隧道观赏动态巡游白鲸鱼群，或走进 28m 星海天象穹顶按 E 启幕旋转鎏金星象仪乐章。",
					"place_id": "HAIEN_AQUARIUM",
				},
				{
					"title": "星穹天海瞭望塔（200m · 双通行 360° 全景）",
					"badge": "1F 电梯按 E 直达",
					"desc": "位于主岛中轴北山肩台。既可沿 22° 宽阔盘旋阶梯逐层参观 40/80/120/160m 四座风格各异的观景夹层，也可在 1F 按 E 乘玻璃观光梯直达 +180m 宽阔全景露台（按 0~5 可选层），360° 纵览全图。",
					"place_id": "GRAND_TOWER",
				},
				{
					"title": "高源头河海游船（陆地最高端 → 入海 → 三海岛）",
					"badge": "E 登舟 / F 上岸",
					"desc": "可在西河 96m 云溪源头或东河 70m 青岚源头登舟顺流穿桥冲入大海，无缝自由航行前往云岫仙山、萤火森屿与珊瑚岛；河道两岸设有 50+ 处亲水阶梯可随时上岸。",
					"place_id": "BOAT_WEST_SOURCE",
				},
				{
					"title": "山海星轮（摩天轮 50 秒观景）",
					"badge": "E 键登舱",
					"desc": "位于主岛西岸空地。步上木质登舱平台按 E 坐入吊舱，享受 50 秒一圈的无人物遮挡全周环视，将夕阳海湾与云岫仙山尽收眼底。",
					"place_id": "RENEWAL_WHEEL",
				},
				{
					"title": "海风站 · 一克拉星穹汐殿与艺术画廊",
					"badge": "核心地标",
					"desc": "漫步星汐罗盘地镶与玫瑰花窗大厅，欣赏 7 幅高清艺术写真画框、登上东侧三层观星钟楼远眺海港，并在微型星光舞台留影。",
					"place_id": "B01",
				},
				{
					"title": "海风单车 / 海湾观光车 / 海湾小船",
					"badge": "多维载具",
					"desc": "海风站与海岸停车架旁可骑乘单车与观光车沿 493 条贴合路网巡游全岛；海湾与双岛码头靠近小船按 E 即可扬帆渡海，随时靠岸下船。",
					"place_id": "CORAL_WELCOME",
				},
				{
					"title": "仙泉叠池 · 花海松崖自然公园",
					"badge": "自然疗愈",
					"desc": "位于云岫仙山桥头南麓，碧绿叠池、跌水溪涧与花海海岬连绵成片，无建筑喧嚣，最适合散步与自由抓拍。",
					"place_id": "RENEWAL_FAIRY_PARK",
				},
			],
		},
		{
			"id": "sky_ways",
			"label": "④ 五路登空",
			"title": "五路登空枢纽与天空群岛玩法",
			"intro": "不必依赖传送，你可以通过五种风格迥异的奇幻方式亲自登上云端，并唤醒星光桥畅游整片天空。",
			"cards": [
				{
					"title": "东岬御剑台 & 仙山栖霞御剑",
					"badge": "Y 键连续直达",
					"desc": "站上东岬御剑台或云岫仙山栖霞殿仙阵按 Y 起剑，一次平滑连续飞行穿越风环与天门直抵浮空岛，中途不卡顿降落（按 Esc 可安全返台）。",
					"place_id": "conn1_sword",
				},
				{
					"title": "北岭光柱滑翔台",
					"badge": "步入 / Y / E 展翼",
					"desc": "既可步入三段上升光柱弹跃攀空，也可按 Y/E 展翼滑翔穿越上升热气流与空中接力台，优雅滑落至西北云台。",
					"place_id": "conn2_glider",
				},
				{
					"title": "画廊北崖云缆",
					"badge": "Y / E 平稳乘厢",
					"desc": "全护栏空中观光轿厢，步入轿厢或按 Y/E 即可缓缓升上 140m 高空的西云礁上站，沿途俯瞰山海全景。",
					"place_id": "conn3_lift",
				},
				{
					"title": "海镜鸟居水柱",
					"badge": "步入 / Y / E 水柱升空",
					"desc": "沿东海木栈桥走近碧波中的海镜鸟居，步入水镜光门即被晶莹水柱托举直达星河望月屿南庭。",
					"place_id": "conn4_torii",
				},
				{
					"title": "青岚唤鲸古钟 · 星海云鲸",
					"badge": "Y / E 唤鲸乘骑",
					"desc": "在青岚东崖敲响古钟，召唤星海云鲸破云而来，骑乘巨鲸在碧空与星尘尾迹间巡航直抵望月屿东台。",
					"place_id": "conn5_whale",
				},
				{
					"title": "星光桥唤醒 · 巡云木舟 · 暮夜观星台",
					"badge": "星光桥 %d/%d · 景签 %d/%d" % [int(prog["bridges_done"]), int(prog["bridges_total"]), int(prog["sky_signs_done"]), int(prog["sky_signs_total"])],
					"desc": "登上星河望月屿后，可敲响三座星磬永久唤醒星光桥连通云礁，乘巡云木舟环游轨道，收录 9 处天空景签，夜晚更可踏星辉浮步登观星高台。",
					"place_id": "SKY_ISLAND_MOON",
				},
			],
		},
		{
			"id": "story_npc",
			"label": "⑤ 寻光主线",
			"title": "《海风星图·寻光之旅》主线与驻地旅伴",
			"intro": "6 位常驻旅伴分布在海风站、摩天轮、双岛、云岫仙山与星河望月屿，陪你完成 5 章治愈主线、悠闲送件与终章流星庆典。",
			"cards": [
				{
					"title": "主线启程 · 拜访站长林汐",
					"badge": "区域印章 %d/%d" % [int(prog["stamps_done"]), int(prog["stamps_total"])],
					"desc": "在海风站南前庭与林汐对话（E/Y）开启寻光旅程；随后可按任意自由顺序探访摩天轮阿哲、双岛苏禾/海音与云岫青岚，集齐三枚区域星图印章。",
					"place_id": "npc_linxi",
				},
				{
					"title": "无倒计时悠闲送件 & 暖心回信",
					"badge": "已完成 %d/%d" % [int(prog["deliveries_done"]), int(prog["deliveries_total"])],
					"desc": "在旅伴间传递海风明信片、星轮胶片与松林干花，全程无时间压迫；每完成一单都会在 J 键手札中收到一封专属手写暖心回信。",
					"place_id": "npc_suhe",
				},
				{
					"title": "终章 · 五路赴星河 & 流星烟花庆典",
					"badge": "已达成 ★" if bool(prog["finale_done"]) else "集齐 3 印章解锁",
					"desc": "集齐三枚印章后，任选五路登空方式抵达星河望月屿与星遥汇合，按 P 拍下星图合影即可启幕盛大流星烟花庆典，通关后可随时在手札中重放。",
					"place_id": "npc_xingyao_sky",
				},
			],
		},
		{
			"id": "photo_journal",
			"label": "⑥ 实拍手札",
			"title": "实拍相册、海风手札与 3D 全局俯视",
			"intro": "用镜头定格小鞠世界的每一刻晴雨与星光，所有实拍照片都会永久珍藏在本地相册与手札灯箱中。",
			"cards": [
				{
					"title": "P 键纯净取景框 & 8 处实拍机位",
					"badge": "已实拍 %d/%d" % [int(prog["photos_done"]), int(prog["photos_total"])],
					"desc": "随时按 P 开启取景框（自动隐藏周边 UI），按 P / 空格 / 左键按下快门。来到 4 处主线机位与 4 处隐藏机位对准构图，即可自动收录为纪念明信片；其他任意地点也支持自由风景抓拍。",
					"place_id": "spot_photo_haifeng_station",
				},
				{
					"title": "J 键《海风星图手札》四分页",
					"badge": "按 J 打开",
					"desc": "集中查阅主线星图印章、实拍相册（支持点击全屏灯箱放大）、旅伴暖心回信以及星海庆典重放与图鉴。",
					"place_id": "B01",
				},
				{
					"title": "V 键 3D 实时全局俯视相机",
					"badge": "按 V 切换",
					"desc": "除了 M 键高清海图，按 V 还能拉高到 60~620m 真实 3D 高空，用 WASD 或右键自由巡航欣赏整个动态立体世界，左键点击即可降落传送。",
					"place_id": "RENEWAL_FAIRY_PALACE",
				},
			],
		},
	]


func get_nearby_recommendations(player_pos: Vector3) -> Dictionary:
	var sec_id := classify_world_sector(player_pos)
	var sec := get_sector_def(sec_id)
	var recs: Array[Dictionary] = []
	match sec_id:
		"ancient_bazaar":
			recs = [
				{"title": "在流光花灯坊按 E 领手提暖光纸宫灯逛夜市", "hint": "并可于中轴横巷四司夜祈灯柱一键切换星夜、暮色与晴昼", "place_id": "BAZAAR_LANTERN_SHOP"},
				{"title": "登三层望潮酒楼 3F 观海阁 & 赴古戏台小院奏五音", "hint": "2F 挑廊雅座可入座看戏与观鱼灯巡游，奏成古曲即放铁花孔明灯", "place_id": "BAZAAR_TOWER"},
				{"title": "南港市舶司接商单乘船漕运 · 作坊集齐八件百宝", "hint": "支持直航珊瑚岛、海风站、云岫仙山与海恩院南湾水门", "place_id": "BAZAAR_SOUTH_PORT"},
			]
		"haien_park":
			recs = [
				{"title": "探索 118m 六层海恩巨城 & 1F 任务中转大厅", "hint": "与汐音/聆潮/泊舟对话，按 E 乘梯闯 2F 镜光迷宫、3F 管风琴或直达 6F 118m 云台", "place_id": "HAIEN_PALACE"},
				{"title": "乘「逐浪飞驰」1150m 跨海过山车（360° 观景）", "hint": "按 E 登车，V 切无遮挡前排视角，鼠标/A/D 自由左右看东海绝不强行回正", "place_id": "HAIEN_COASTER"},
				{"title": "打卡深蓝水晶水族廊 & 星海天象穹顶剧场", "hint": "两大纯室内场馆与 10 枚游园护照印章等你收集", "place_id": "HAIEN_AQUARIUM"},
			]
		"fairy_mountain":
			recs = [
				{"title": "游览仙泉叠池 · 花海松崖自然公园", "hint": "桥头南麓纯自然水景与打卡机位", "place_id": "RENEWAL_FAIRY_PARK"},
				{"title": "按住 Shift 登五级天阶赴栖霞主殿", "hint": "山巅可御剑连续直飞流霞花屿与听泉水屿", "place_id": "RENEWAL_FAIRY_PALACE"},
				{"title": "在花海入口与青岚对话（E / Y）", "hint": "推进云岫问仙章节与实拍任务", "place_id": "npc_qinglan"},
			]
		"twin_islands":
			recs = [
				{"title": "探访珊瑚湾迎宾茶居与海音", "hint": "迎宾茶居东侧海景栈台 · 按 P 实拍海岛茶居", "place_id": "CORAL_WELCOME"},
				{"title": "夜游星夜萤火森屿北欧木屋", "hint": "拜访守林人苏禾，打卡林屋星穹隐藏机位", "place_id": "RENEWAL_FOREST_LODGE"},
				{"title": "码头乘海湾小船环游碧湾", "hint": "近岸码头靠近小船按 E 扬帆出海", "place_id": "B01"},
			]
		"sky_islands":
			recs = [
				{"title": "乘巡云木舟 & 唤醒星光桥", "hint": "敲响星磬点亮连通云礁的流光星桥", "place_id": "SKY_ISLAND_MOON"},
				{"title": "收录浮空三岛 9 处金色天空景签", "hint": "靠近石碑按 Y 写入天空游记", "place_id": "SKY_ISLAND_FLOWERS"},
				{"title": "与望月屿星遥汇合拍星图合影", "hint": "启幕终章流星烟花庆典", "place_id": "npc_xingyao_sky"},
			]
		_:
			if Vector2(player_pos.x + 420.0, player_pos.z - 275.0).length() < 180.0:
				recs = [
					{"title": "乘山海星轮摩天轮（50 秒一圈）", "hint": "登平台按 E 落座无遮挡观景吊舱", "place_id": "RENEWAL_WHEEL"},
					{"title": "向西过跨海长桥登云岫仙山", "hint": "直通仙泉叠池公园与栖霞主殿", "place_id": "RENEWAL_FAIRY_PARK"},
					{"title": "找观星技师阿哲聊海湾光影", "hint": "在星轮东侧平台按 E / Y 对话", "place_id": "npc_azhe"},
				]
			else:
				recs = [
					{"title": "打卡海风站 · 一克拉星穹汐殿", "hint": "欣赏 7 幅艺术写真画廊，与林汐开启寻光主线", "place_id": "B01"},
					{"title": "体验五路登空前往天空群岛", "hint": "可从画廊北崖云缆 / 北岭滑翔 / 东岬御剑启程", "place_id": "conn3_lift"},
					{"title": "前往山海星轮或近海双岛度假", "hint": "按 M 打开山海星图可一键安全传送或选主题路线", "place_id": "RENEWAL_WHEEL"},
				]
	return {
		"sector_id": sec_id,
		"sector_name": str(sec.get("name", "主岛 · 山海城镇")),
		"region_label": get_current_region_label(player_pos),
		"items": recs,
	}


# ==============================================================================
# Architectural Floor Blueprints (replaces old FloorPlan120 jump completely)
# ==============================================================================

func get_building_blueprint(place_id: String) -> Dictionary:
	place_id = str(CORAL_SAVED_PLACE_ALIASES.get(place_id, place_id))
	if place_id.is_empty() or _is_retired_place(place_id):
		return {}
	var place_info: Dictionary = places_by_id.get(place_id, {}) as Dictionary
	if place_info.has("coral_villa"):
		return _build_coral_blueprint(place_info)
	var cp_spec: Dictionary = {}
	var matched_theme_room: Dictionary = {}

	if layer != null and layer.get("world") != null:
		var spec_v: Variant = layer.world.get("spec")
		if spec_v is Dictionary:
			var bay: Variant = (spec_v as Dictionary).get("bay_layout", {})
			if bay is Dictionary:
				var bay_d := bay as Dictionary
				var cp_list: Variant = bay_d.get("creative_places", [])
				if cp_list is Array:
					for raw in (cp_list as Array):
						if raw is Dictionary and str((raw as Dictionary).get("id", "")) == place_id:
							cp_spec = raw as Dictionary
							break
				var tr_list: Variant = bay_d.get("theme_rooms", [])
				if tr_list is Array:
					for traw in (tr_list as Array):
						if traw is Dictionary:
							var td := traw as Dictionary
							if str(td.get("owner", "")) == place_id or str(td.get("id", "")) == place_id:
								matched_theme_room = td
								break

	var bname := str(place_info.get("name", cp_spec.get("name", place_id)))
	var zname := str(place_info.get("zone_name", "主岛城镇"))
	var sz_arr: Variant = cp_spec.get("size", [16.0, 12.0])
	var bsize := Vector2(16.0, 12.0)
	if sz_arr is Array and (sz_arr as Array).size() >= 2:
		bsize = Vector2(float(sz_arr[0]), float(sz_arr[1]))
	var safe_pos: Vector3 = place_info.get("safe", place_info.get("pos", Vector3.ZERO)) as Vector3
	if cp_spec.has("door"):
		safe_pos = _arr3(cp_spec["door"])

	var role := str(cp_spec.get("role", ""))
	var layout := str(cp_spec.get("layout", ""))
	if role.is_empty() and not place_id.is_empty():
		role = place_id.to_lower()

	var floors_out: Array[Dictionary] = []

	# Renewal landmark custom blueprints
	if place_id == "HAIEN_PALACE":
		bsize = Vector2(110.0, 100.0)
		var pb := Vector3(568.0, 27.5, 260.0)
		if layer != null and layer.get("haien_park") != null and is_instance_valid(layer.get("haien_park")):
			var pinfo: Dictionary = layer.get("haien_park").call("get_palace_info")
			if pinfo.has("base_pos"):
				pb = pinfo["base_pos"] as Vector3
		floors_out = [
			{
				"name": "1F", "title": "1F 皇家任务/NPC 中转大厅 (+0m) · 瀑布隧道", "y": pb.y,
				"summary": "48m 巨型城堡迎宾中庭与全园任务中转中心：设皇家任务公告板、3 位常驻使者（汐音/聆潮/泊舟）与西南侧未来任务预留工位；南翼贯通 14m 宽过山车瀑布拱门。",
				"entry_point": pb + Vector3(-12.5, 0.28, 0.0), "stair_uv": [0.40, 0.40, 0.60, 0.60],
				"rooms": [
					{"name": "中央全景透明电梯井", "desc": "按 E 直达 6F 118m 云台（1~6 选层）", "uv": [0.44, 0.44, 0.56, 0.56], "color": Color("#ffd870")},
					{"name": "西侧皇家任务公告板 & NPC 中转厅", "desc": "汐音/聆潮/泊舟与未来任务使者预留工位", "uv": [0.16, 0.22, 0.42, 0.78], "color": Color("#e7c37c")},
					{"name": "南翼 14m 过山车瀑布穿城隧道", "desc": "东西向贯通瀑布拱门，过山车呼啸穿城", "uv": [0.06, 0.78, 0.94, 0.94], "color": Color("#6ee2d8")},
				],
				"devices": [
					{"name": "皇家任务中转公告板", "hint": "按 E 查阅 10 枚印章、全岛进度与快速导览", "uv": Vector2(0.32, 0.50), "color": Color("#e7c37c")},
					{"name": "六层全景直达电梯", "hint": "按 E 或 1~6 自由穿梭 1F~6F 全部楼层", "uv": Vector2(0.50, 0.50), "color": Color("#ffd870")},
				],
			},
			{
				"name": "2F", "title": "2F 水晶镜光迷宫 & 单轨中心站 (+16m)", "y": pb.y + 16.0,
				"summary": "东厅为可步行闯关的透明玻璃「水晶镜光迷宫」（藏有星月珍珠宝箱与专属印章）；西侧悬挑连廊无缝接驳四站高空单轨「巨城 2F 中心站」。",
				"entry_point": pb + Vector3(-12.5, 16.28, 0.0), "stair_uv": [0.40, 0.40, 0.60, 0.60],
				"rooms": [
					{"name": "西翼高空单轨中心站台", "desc": "直通四站环园高空单轨列车", "uv": [0.04, 0.36, 0.22, 0.64], "color": Color("#6ee2d8")},
					{"name": "东厅水晶镜光迷宫", "desc": "绕行透明镜墙寻得中央星月珍珠宝箱", "uv": [0.58, 0.22, 0.88, 0.78], "color": Color("#9ce8ff")},
				],
				"devices": [
					{"name": "星月珍珠宝箱（迷宫终点）", "hint": "按 E 开启并盖下镜光迷宫印章", "uv": Vector2(0.73, 0.50), "color": Color("#ffd870")},
					{"name": "巨城 2F 单轨站台", "hint": "西侧出廊按 E 乘坐四站环园单轨", "uv": Vector2(0.12, 0.50), "color": Color("#6ee2d8")},
				],
			},
			{
				"name": "3F", "title": "3F 潮汐音乐管风琴与风铃厅 (+32m)", "y": pb.y + 32.0,
				"summary": "北翼矗立 11 管鎏金潮汐巨型管风琴，四周悬挂 12 组海风贝壳风铃；依次拂响任意 3 组风铃即可激发「海恩星光和弦」并获乐章印章。",
				"entry_point": pb + Vector3(-12.5, 32.28, 0.0), "stair_uv": [0.38, 0.38, 0.62, 0.62],
				"rooms": [
					{"name": "巨型潮汐金管管风琴厅", "desc": "11 根阶梯鎏金风管与 12 组互动贝壳风铃", "uv": [0.16, 0.16, 0.84, 0.84], "color": Color("#e7c37c")},
				],
				"devices": [{"name": "12 组潮汐风铃矩阵", "hint": "按 E 拂响 3 组风铃解锁星光和弦印章", "uv": Vector2(0.50, 0.22), "color": Color("#ffd870")}],
			},
			{
				"name": "4F", "title": "4F 空中花园悬瀑茶廊 (+48m)", "y": pb.y + 48.0,
				"summary": "四向露天绣球花境与 3 座海风观景茶座，按 E 入座即开启 360° 自由观景品茗视角，近赏瀑布水帘与五大园区全景。",
				"entry_point": pb + Vector3(-12.5, 48.28, 0.0), "stair_uv": [0.38, 0.38, 0.62, 0.62],
				"rooms": [
					{"name": "空中绣球花境与海风茶廊", "desc": "3 组可入座观景茶座 · 360° 自由环视", "uv": [0.18, 0.18, 0.82, 0.82], "color": Color("#88d4b8")},
				],
				"devices": [{"name": "海风悬瀑茶座", "hint": "按 E 悠闲入座赏海景（鼠标/方向键 360° 环视）", "uv": Vector2(0.76, 0.50), "color": Color("#88d4b8")}],
			},
			{
				"name": "5F", "title": "5F 占星穹顶 & 三色烟花总控台 (+66m)", "y": pb.y + 66.0,
				"summary": "位于高空尖塔环绕下的占星仪控台层，按 E 可随时一键切换并燃放「海月蓝金 / 霓虹珊瑚 / 紫罗兰星河」三套城堡烟花水舞主题。",
				"entry_point": pb + Vector3(-12.5, 66.28, 0.0), "stair_uv": [0.36, 0.36, 0.64, 0.64],
				"rooms": [
					{"name": "海恩占星穹顶控台厅", "desc": "三主题高空城堡烟花秀即时控制台", "uv": [0.22, 0.22, 0.78, 0.78], "color": Color("#9cb6f8")},
				],
				"devices": [{"name": "三主题烟花总控台", "hint": "按 E 轮播燃放海月/珊瑚/星河烟花大秀", "uv": Vector2(0.74, 0.50), "color": Color("#ff9fb2")}],
			},
			{
				"name": "6F", "title": "6F 118m 皇冠全景云台 (+86m)", "y": pb.y + 86.0,
				"summary": "海拔逾 113m、直面 118m 主尖塔皇冠的 360° 全海岛至高露台，尽览 20 万㎡ 海恩院五大主题区、星穹瞭望塔、珊瑚岛与天空群岛。",
				"entry_point": pb + Vector3(-12.5, 86.28, 0.0), "stair_uv": [0.36, 0.36, 0.64, 0.64],
				"rooms": [
					{"name": "360° 皇冠全景观海环台", "desc": "俯瞰整座 20 万㎡ 海恩院与东海群岛", "uv": [0.24, 0.24, 0.76, 0.76], "color": Color("#7da6e0")},
				],
				"devices": [{"name": "直回 1F 皇家大厅电梯", "hint": "按 E 一键直回 1F 任务中转大厅", "uv": Vector2(0.50, 0.50), "color": Color("#ffd870")}],
			},
		]
	elif place_id == "GRAND_TOWER":
		bsize = Vector2(40.0, 40.0)
		var tb := Vector3(10.0, 26.0, -230.0)
		if layer != null and layer.get("grand_tower") != null and is_instance_valid(layer.get("grand_tower")):
			tb = layer.get("grand_tower").get("base_pos") as Vector3
		floors_out = [
			{
				"name": "1F", "title": "1F 星海穹厅 (+0m) · 观光梯首站", "y": tb.y,
				"summary": "四向拱门迎宾中庭与透明玻璃电梯井起点。走近中央电梯按 E 可一键直达 +180m 顶层，也可沿东侧旋梯步行攀登。",
				"entry_point": tb + Vector3(0.0, 0.25, 16.0), "stair_uv": [0.68, 0.22, 0.86, 0.56],
				"rooms": [
					{"name": "中央玻璃观光梯井", "desc": "按 E 直达 180m 顶层（0~5 选层）", "uv": [0.38, 0.38, 0.62, 0.62], "color": Color("#ffd870")},
					{"name": "星海迎宾环廊", "desc": "四向拱门与旋梯起点", "uv": [0.10, 0.10, 0.90, 0.90], "color": Color("#7fd6c2")},
				],
				"devices": [{"name": "直达全景电梯门厅", "hint": "按 E 12 秒直上 180m 全景灯塔顶层", "uv": Vector2(0.50, 0.68), "color": Color("#ffd870")}],
			},
			{
				"name": "40m", "title": "2F 翠林悬廊 (+40m)", "y": tb.y + 40.0,
				"summary": "暖木花架四向悬挑露台，平视北岭林海与花霞城郭屋脊。",
				"entry_point": tb + Vector3(0.0, 40.25, 11.5), "stair_uv": [0.66, 0.24, 0.84, 0.56],
				"rooms": [{"name": "四向翠林木质悬廊", "desc": "木亭花坛观景台", "uv": [0.12, 0.12, 0.88, 0.88], "color": Color("#88c488")}],
				"devices": [{"name": "观光梯 / 旋梯中转站", "hint": "可继续沿梯攀登或乘梯换层", "uv": Vector2(0.50, 0.58), "color": Color("#7fd6c2")}],
			},
			{
				"name": "80m", "title": "3F 碧海观澜厅 (+80m)", "y": tb.y + 80.0,
				"summary": "四向悬空玻璃栈道挑台与海青琉璃拱柱，俯瞰东西双河与南湾海岸。",
				"entry_point": tb + Vector3(0.0, 80.25, 10.5), "stair_uv": [0.64, 0.24, 0.82, 0.56],
				"rooms": [{"name": "玻璃观澜外挑台", "desc": "透明栈道俯瞰主城", "uv": [0.12, 0.12, 0.88, 0.88], "color": Color("#6cc4d9")}],
				"devices": [{"name": "东向观河玻璃台", "hint": "俯瞰青岚星河全段", "uv": Vector2(0.84, 0.50), "color": Color("#82c9f0")}],
			},
			{
				"name": "120m", "title": "4F 浮云星桥阁 (+120m)", "y": tb.y + 120.0,
				"summary": "洁白鎏金轻盈列柱与风铃环廊，与东北浮空群岛平齐相望。",
				"entry_point": tb + Vector3(0.0, 120.25, 10.0), "stair_uv": [0.64, 0.24, 0.82, 0.56],
				"rooms": [{"name": "平视云海列柱厅", "desc": "远眺星河望月屿与流霞花屿", "uv": [0.14, 0.14, 0.86, 0.86], "color": Color("#d8c8ff")}],
				"devices": [{"name": "浮空岛望远角", "hint": "东北方直望云鲸巡航线", "uv": Vector2(0.76, 0.24), "color": Color("#ffd870")}],
			},
			{
				"name": "160m", "title": "5F 鎏金天仪廊 (+160m)", "y": tb.y + 160.0,
				"summary": "巨型黄铜星轨环弧托举顶层灯塔，朱金仪仗廊柱气势恢宏。",
				"entry_point": tb + Vector3(0.0, 160.25, 11.2), "stair_uv": [0.64, 0.24, 0.82, 0.56],
				"rooms": [{"name": "黄铜浑天星仪环廊", "desc": "巨型星轨金属环与顶层衔接层", "uv": [0.12, 0.12, 0.88, 0.88], "color": Color("#e09870")}],
				"devices": [{"name": "登顶前站旋梯口", "hint": "最后 20m 旋梯直上 180m 顶层", "uv": Vector2(0.50, 0.60), "color": Color("#e7c37c")}],
			},
			{
				"name": "180m", "title": "6F 360° 全景灯塔顶层 (+180m)", "y": tb.y + 180.0,
				"summary": "直径 38 米全景玻璃穹顶大厅与 6.2m 宽室外环绕天台，设四向黄铜望远镜与旋转灯塔光束，360° 纵览全小鞠世界。",
				"entry_point": tb + Vector3(0.0, 180.25, 14.5), "stair_uv": [0.64, 0.24, 0.82, 0.56],
				"rooms": [
					{"name": "360° 全景玻璃大厅", "desc": "落地穹顶玻璃厅与中央电梯直达站", "uv": [0.22, 0.22, 0.78, 0.78], "color": Color("#7da6e0")},
					{"name": "360° 室外环绕露台", "desc": "无遮挡全周俯瞰主岛、双河、三海岛与天空群岛", "uv": [0.04, 0.04, 0.96, 0.96], "color": Color("#e7c37c")},
				],
				"devices": [{"name": "顶层直回 1F 电梯", "hint": "按 E 立即乘玻璃观光梯返回 1F", "uv": Vector2(0.50, 0.58), "color": Color("#ffd870")}],
			},
		]
	elif place_id == "RENEWAL_FAIRY_PALACE":
		bsize = Vector2(36.0, 28.0)
		floors_out = [
			{
				"name": "1F",
				"title": "栖霞正殿 · 丹柱玉阶大堂",
				"y": 66.5,
				"summary": "巍峨重檐正殿一层，殿前玉阶俯瞰仙泉谷，内设仙阵铭文碑、迎宾云案与东西穿廊。",
				"entry_point": Vector3(-842.0, 66.2, 300.0),
				"stair_uv": [0.76, 0.14, 0.92, 0.42],
				"rooms": [
					{"name": "玉阶正厅", "desc": "金纹盘龙柱与仙山导览香案", "uv": [0.22, 0.14, 0.74, 0.86], "color": Color("#d8b468")},
					{"name": "左翼听风廊", "desc": "面南敞廊，远眺花海叠池", "uv": [0.05, 0.16, 0.21, 0.84], "color": Color("#7fd6c2")},
					{"name": "右翼藏卷斋", "desc": "仙山碑刻与御剑手札架", "uv": [0.75, 0.46, 0.95, 0.86], "color": Color("#8db6d9")},
				],
				"devices": [
					{"name": "御剑仙阵启程阵盘", "hint": "殿前广场踩踏/按 E 激发御剑飞往流霞花屿", "uv": Vector2(0.50, 0.90), "color": Color("#ffd870")},
					{"name": "栖霞主匾案台", "hint": "殿心可打卡摄影留念", "uv": Vector2(0.48, 0.48), "color": Color("#7fd6c2")},
				],
			},
			{
				"name": "2F",
				"title": "云阙揽海观景台阁",
				"y": 72.5,
				"summary": "高台飞檐回廊层，360° 俯瞰云岫仙山、星海双岛与主岛海岸线。",
				"entry_point": Vector3(-852.0, 72.5, 300.0),
				"stair_uv": [0.76, 0.14, 0.92, 0.42],
				"rooms": [
					{"name": "四方观海回廊", "desc": "无遮挡高空摄影机位", "uv": [0.08, 0.10, 0.92, 0.90], "color": Color("#7da6e0")},
				],
				"devices": [
					{"name": "山巅观景铜镜", "hint": "推荐按 P 调出焦距拍日出云海", "uv": Vector2(0.46, 0.25), "color": Color("#e7c37c")},
				],
			},
		]
	elif place_id == "RENEWAL_FOREST_LODGE":
		bsize = Vector2(12.0, 10.0)
		floors_out = [
			{
				"name": "1F",
				"title": "北欧松木林屋 · 暖灯壁炉厅",
				"y": 1.6,
				"summary": "松林环抱的北欧尖顶木屋，夜色下萤火绕屋飞舞；守林人苏禾在门口空坪。",
				"entry_point": Vector3(-72.0, 1.8, 479.5),
				"stair_uv": [0.76, 0.16, 0.92, 0.42],
				"rooms": [
					{"name": "松木壁炉客厅", "desc": "暖黄壁炉与原木长桌", "uv": [0.08, 0.14, 0.66, 0.86], "color": Color("#e0a668")},
					{"name": "林间观星轩", "desc": "玻璃天窗穹顶赏夜空", "uv": [0.68, 0.16, 0.92, 0.84], "color": Color("#7ea6d9")},
				],
				"devices": [
					{"name": "守林日志木台", "hint": "与苏禾对话推进森林拍照委托", "uv": Vector2(0.36, 0.65), "color": Color("#7fd6c2")},
				],
			},
		]
	elif place_id == "BAZAAR_TOWER":
		bsize = Vector2(10.6, 10.2)
		floors_out = [
			{
				"name": "1F", "title": "1F 临街敞堂茶肆 (+0m)", "y": 1.85,
				"summary": "朱红列柱迎东街敞堂，内设木梯折返直上二楼挑廊与三楼望海阁，出门正对横巷四鱼灯巡游路线。",
				"entry_point": Vector3(33.4, 1.85, 339.8), "stair_uv": [0.14, 0.20, 0.44, 0.72],
				"rooms": [
					{"name": "朱柱敞堂茶肆", "desc": "临食肆东街歇脚候戏厅", "uv": [0.48, 0.14, 0.94, 0.86], "color": Color("#e7c37c")},
					{"name": "折返木梯间", "desc": "平缓双扶手登楼木梯", "uv": [0.10, 0.18, 0.46, 0.74], "color": Color("#88c488")},
				],
				"devices": [{"name": "酒楼迎客门庭", "hint": "步出东门即食肆东街与鱼灯巡游巷口", "uv": Vector2(0.84, 0.30), "color": Color("#ffd870")}],
			},
			{
				"name": "2F", "title": "2F 转角挑廊看戏席 (+3.6m)", "y": 5.40,
				"summary": "向东与向北转角探出的木挑廊，设有观戏雅座，可俯瞰古戏台小院、蒸笼白汽与鱼灯队伍穿巷而过。",
				"entry_point": Vector3(33.6, 5.40, 339.8), "stair_uv": [0.14, 0.20, 0.44, 0.72],
				"rooms": [
					{"name": "转角挑廊看戏座", "desc": "可按 E 入座赏戏望海的木栏雅席", "uv": [0.46, 0.12, 0.94, 0.88], "color": Color("#7fd6c2")},
				],
				"devices": [{"name": "二楼挑廊雅座", "hint": "走近木栏席按 E 入座自由环视", "uv": Vector2(0.88, 0.50), "color": Color("#82c9f0")}],
			},
			{
				"name": "3F", "title": "3F 望海高阁 (+6.8m)", "y": 8.65,
				"summary": "全坊海北段至高重檐望海阁，北望中南海湾陆坊院落，南瞰木桩海街千盏鱼灯与海上帆影。",
				"entry_point": Vector3(33.6, 8.65, 339.8), "stair_uv": [0.14, 0.20, 0.44, 0.72],
				"rooms": [
					{"name": "望海高阁回廊", "desc": "三面木栏观海眺望台", "uv": [0.14, 0.14, 0.86, 0.86], "color": Color("#f0a894")},
				],
				"devices": [{"name": "望海高阁眺望轩", "hint": "推荐于星夜立此俯瞰全城灯市与打铁花", "uv": Vector2(0.82, 0.50), "color": Color("#ffd870")}],
			},
		]
	else:
		var floor_ys: Array = []
		if cp_spec.get("floors") is Array and not (cp_spec["floors"] as Array).is_empty():
			for fy in (cp_spec["floors"] as Array):
				floor_ys.append(float(fy))
		else:
			floor_ys.append(safe_pos.y)
		var f_entries: Array = cp_spec.get("floor_entries", []) as Array if cp_spec.get("floor_entries") is Array else []
		for fi in range(floor_ys.size()):
			var fy: float = float(floor_ys[fi])
			var fname := "%dF" % (fi + 1)
			var ep := Vector3(safe_pos.x, fy + 0.25, safe_pos.z)
			if fi < f_entries.size() and f_entries[fi] is Dictionary:
				var fe := f_entries[fi] as Dictionary
				fname = str(fe.get("name", fname))
				if fe.has("point"):
					ep = _arr3(fe["point"])
			var fd: Dictionary = _build_floor_detail_spec(place_id, bname, role, layout, fi, floor_ys.size(), fy, fname, ep)
			floors_out.append(fd)

	var door_u := 0.5
	if cp_spec.has("center") and cp_spec.has("door"):
		var ctr := _arr3(cp_spec["center"])
		var dr := _arr3(cp_spec["door"])
		door_u = clampf(0.5 + (dr.x - ctr.x) / maxf(4.0, bsize.x), 0.18, 0.82)

	return {
		"id": place_id,
		"name": bname,
		"zone_name": zname,
		"size": bsize,
		"door_u": door_u,
		"safe": safe_pos,
		"theme_room": matched_theme_room,
		"floors": floors_out,
	}


func _build_coral_blueprint(place: Dictionary) -> Dictionary:
	var villa: Dictionary = place["coral_villa"]
	var outward: Vector3 = villa["outward"]
	var floor := {
		"name": "1F", "y": (villa["center"] as Vector3).y,
		"entry_point": (villa["interior"] as Vector3) + Vector3.UP * 0.14,
		"devices": [], "rooms": [],
	}
	var floors: Array[Dictionary] = [floor]
	match str(villa["id"]):
		"CORAL_WELCOME":
			floor["title"] = "珊瑚湾迎宾茶居 · 一层大厅"
			floor["summary"] = "由南侧宽门步入。玄关铺设海岛织毯，东侧为茶饮吧台与书架，西侧临窗享海湾景色。"
			floor["rooms"] = [
				{"name": "西侧海景会客区", "desc": "L 型软座与圆几面向海湾落地长窗", "uv": [0.06, 0.14, 0.44, 0.66], "color": Color("#7fd6c2")},
				{"name": "东侧迎宾茶吧", "desc": "海岛茶饮吧台、高脚凳与木质藏书架", "uv": [0.56, 0.14, 0.94, 0.72], "color": Color("#e7c37c")},
				{"name": "南玄关织毯步廊", "desc": "宽敞迎宾入口过道", "uv": [0.34, 0.68, 0.66, 0.94], "color": Color("#82c9f0")},
			]
			floor["devices"] = [
				{"name": "东侧画墙与茶架", "hint": "可沿吧台与会客区自由漫步", "uv": Vector2(0.84, 0.30), "color": Color("#e7c37c")},
			]
		"CORAL_SANDS":
			floor["title"] = "白沙海滨住宅 · 全配一层住房"
			floor["summary"] = "从东侧坡道入室。含西北格栅主卧睡眠区、东北开放式厨餐吧、西南海景客厅及直通西日落露台的推拉门。"
			floor["rooms"] = [
				{"name": "NW 主卧睡眠区", "desc": "海岛大床、床头夜灯、衣柜与半透木格栅屏风", "uv": [0.06, 0.08, 0.46, 0.46], "color": Color("#f0a894")},
				{"name": "SW 观海客厅", "desc": "海风沙发区，经西侧开口直步日落木露台", "uv": [0.06, 0.52, 0.46, 0.92], "color": Color("#7fd6c2")},
				{"name": "NE 开放厨餐吧", "desc": "海岛料理台与三座早餐吧凳", "uv": [0.52, 0.08, 0.93, 0.48], "color": Color("#e7c37c")},
			]
			floor["devices"] = [
				{"name": "西侧日落露台出入口", "hint": "穿过客厅西侧门洞可走出室外木露台躺椅赏海", "uv": Vector2(0.06, 0.70), "color": Color("#82c9f0")},
			]
		"CORAL_TIDE":
			floor["title"] = "一层书茶客厅"
			floor["summary"] = "由西侧坡道步入，设南侧阅读角与东侧海景茶会区，北侧折返木梯通向二层卧室套房。"
			floor["stair_uv"] = [0.10, 0.06, 0.92, 0.36]
			floor["rooms"] = [
				{"name": "东侧茶会客区", "desc": "临海软座、茶吧台与热带植栽", "uv": [0.54, 0.38, 0.93, 0.76], "color": Color("#82c9f0")},
				{"name": "南侧海潮阅览角", "desc": "雪松木书架与靠窗长沙发", "uv": [0.10, 0.68, 0.88, 0.94], "color": Color("#e7c37c")},
			]
			var upper: Vector3 = villa["upper_landing"]
			floors.append({
				"name": "2F", "title": "二层主卧套房与外挑观潮阳台", "y": upper.y,
				"summary": "从北侧梯口上二层：东翼设四柱大床海景主卧、书桌与衣柜；西南侧穿过玻璃门直达外挑观潮阳台。",
				"entry_point": upper + Vector3.UP * 0.14, "stair_uv": [0.10, 0.06, 0.92, 0.36],
				"rooms": [
					{"name": "东翼海景主卧套房", "desc": "木柱四柱床、双侧夜灯、衣柜与观海书桌", "uv": [0.50, 0.38, 0.94, 0.90], "color": Color("#f0a894")},
					{"name": "西南观潮阳台步廊", "desc": "推门步出南侧悬挑木露台与海景躺椅", "uv": [0.12, 0.50, 0.46, 0.95], "color": Color("#7fd6c2")},
				],
				"devices": [
					{"name": "南向外挑观潮阳台出口", "hint": "二层西南方向出门即达室外海景阳台", "uv": Vector2(0.28, 0.94), "color": Color("#82c9f0")},
				],
				"show_door": false,
			})
	var door_side := "south"
	if absf(outward.x) > 0.5:
		door_side = "east" if outward.x > 0.0 else "west"
	return {
		"id": place["id"], "name": place["name"], "zone_name": place["zone_name"],
		"size": villa["size"], "door_u": 0.5, "door_side": door_side,
		"door_width": float(villa["door_width"]), "safe": place["safe"],
		"theme_room": {}, "floors": floors,
	}


func _build_floor_detail_spec(pid: String, bname: String, role: String, layout: String, fi: int, fcount: int, fy: float, fname: String, ep: Vector3) -> Dictionary:
	var title := "主展厅" if fi == 0 else ("二层览景阁" if fi == 1 else "%d层高阁" % (fi + 1))
	var summary := "可沿室内通道自由参观并与设施互动。"
	var stair_uv := [0.78, 0.14, 0.93, 0.42]
	var rooms: Array[Dictionary] = []
	var devices: Array[Dictionary] = []

	# Bespoke curated showcase specs
	match pid:
		"B01":
			title = "一克拉星穹汐殿大堂" if fi == 0 else "东侧观星钟楼"
			summary = "水晶拱顶迎宾大厅，设星汐罗盘拼花地镶、7幅艺术写真展廊与微型星光舞台；林汐在此守候。"
			rooms = [
				{"name": "星汐罗盘中庭", "desc": "中央星盘地面镶嵌与玫瑰花窗主景", "uv": [0.24, 0.18, 0.76, 0.86], "color": Color("#7fd6c2")},
				{"name": "写真长廊", "desc": "7 幅精选艺术写真画作陈列墙", "uv": [0.05, 0.16, 0.22, 0.86], "color": Color("#e7c37c")},
				{"name": "微型星光舞台", "desc": "钢琴与海风聚光小舞台", "uv": [0.77, 0.44, 0.95, 0.88], "color": Color("#c89be0")},
			]
			devices = [
				{"name": "列车时刻与寻光导览牌", "hint": "大堂西侧按 E 查阅班次与主线线索", "uv": Vector2(0.16, 0.62), "color": Color("#e7c37c")},
				{"name": "站长林汐工位", "hint": "大堂前坪按 E / Y 对话开启寻光旅程", "uv": Vector2(0.50, 0.72), "color": Color("#7fd6c2")},
				{"name": "玫瑰花窗主背景", "hint": "打卡取景绝佳机位", "uv": Vector2(0.50, 0.24), "color": Color("#f2a6c2")},
			]
		"CASTLE_MATERIAL":
			if fi == 0:
				title = "风物材料工料展厅"
				summary = "一楼陈列矿彩岩样、天然植物染材与手造木料，入口直通分类货架与选材工作台。"
				rooms = [
					{"name": "木料与矿彩展架区", "desc": "柏木、青金石粉、珊瑚贝壳料柜", "uv": [0.06, 0.14, 0.52, 0.86], "color": Color("#e0a668")},
					{"name": "风物选材配料台", "desc": "手工称量与样品打包长桌", "uv": [0.54, 0.44, 0.94, 0.86], "color": Color("#7fd6c2")},
				]
				devices = [
					{"name": "工料样品长台", "hint": "按 E 查阅海风岛风物材料清单", "uv": Vector2(0.32, 0.56), "color": Color("#e7c37c")},
					{"name": "上二层石木楼梯", "hint": "东北角沿稳固护栏扶梯稳步上二楼", "uv": Vector2(0.84, 0.26), "color": Color("#7fd6c2")},
				]
			else:
				title = "二层手作研习采光阁"
				summary = "重修后挑高二层回廊（彻底消除屋檐穿模），设镂空护栏观景走廊、手工绘制桌与成品架。"
				rooms = [
					{"name": "手绘与拼贴工坊区", "desc": "木作精修桌、风铃串珠台", "uv": [0.08, 0.16, 0.66, 0.84], "color": Color("#8db6d9")},
					{"name": "花霞外廊观景席", "desc": "临南安全镂空栏杆阳台，可远眺花霞主楼", "uv": [0.08, 0.84, 0.92, 0.96], "color": Color("#7fd6c2")},
				]
				devices = [
					{"name": "手作研习图谱桌", "hint": "二楼北窗下光影通透", "uv": Vector2(0.36, 0.44), "color": Color("#e7c37c")},
				]
		"CASTLE_DISPLAY":
			title = "作品手办与画卷陈列厅" if fi == 0 else "二层名作精装书阁"
			summary = "玻璃展柜与回廊陈列岛民手作雕塑、风铃、瓷盘及装帧画册。"
			rooms = [
				{"name": "中心玻璃展柜区", "desc": "微缩地标模型与釉彩陶器展台", "uv": [0.10, 0.18, 0.72, 0.84], "color": Color("#e7c37c")},
				{"name": "手账阅览角", "desc": "安静翻阅画集与签名薄", "uv": [0.74, 0.46, 0.94, 0.86], "color": Color("#7fd6c2")},
			]
			devices = [
				{"name": "主展玻璃橱窗", "hint": "按 E 近赏微缩景观点藏", "uv": Vector2(0.42, 0.48), "color": Color("#e7c37c")},
			]
		"CASTLE_MAIN":
			var castle_titles := ["一重山门仪仗大殿", "二重馆主私藏画苑", "三重星图秘卷书阁", "四重风铃清音长廊", "五重纸织百工典藏厅", "六重望海琉璃轩", "七重云顶摘星观景阁"]
			var castle_descs := [
				"主岛次中心礼仪门厅，中央预留无遮挡任务大厅，东西两翼直通花霞仪仗花庭，北侧设云霞升降阁观光电梯。",
				"私藏山海画作画廊与休闲长座，外圈可步行环廊览胜，东翼步梯或中央升降梯均可直达上层。",
				"藏书画卷秘阁，沿书架陈设木案暖灯，连通上下层 23.6° 宽阔折返步梯。",
				"悬挂清音翡翠风铃与琴台长座的静谧音韵回廊，附外挑环景露台。",
				"专题典藏展示厅，汇集原纸木工房与织染阁工艺遗珍与花灯陈设。",
				"全透琉璃望海长廊与观景铜镜席，南向远眺花霞湾与珊瑚双岛。",
				"360°全开放云顶摘星天台（+40.4m），四向望远镜与星辉主殿顶冠，纵览花霞东西双庭与全城山海。",
			]
			title = castle_titles[mini(fi, castle_titles.size() - 1)]
			summary = castle_descs[mini(fi, castle_descs.size() - 1)]
			rooms = [
				{"name": "%dF 中轴主题主厅" % (fi + 1), "desc": castle_descs[mini(fi, castle_descs.size() - 1)], "uv": [0.16, 0.24, 0.72, 0.88], "color": Color("#d8866c") if fi < 4 else Color("#7da6e0")},
				{"name": "云霞升降阁电梯厅", "desc": "中央透明观光梯：按 E 直达 1F/7F，1~7 选层，T 瞬达", "uv": [0.42, 0.14, 0.58, 0.34], "color": Color("#ffd870")},
				{"name": "东翼折返步梯廊", "desc": "23.6° 宽阔折返阶梯（带防护围栏与实心楼板收口）", "uv": [0.74, 0.24, 0.94, 0.80], "color": Color("#7fd6c2")},
			]
			devices = [
				{"name": "云霞升降阁快速电梯", "hint": "走近电梯门或 1F 广场前庭门：按 E / 1~7 / T 秒换楼层", "uv": Vector2(0.50, 0.26), "color": Color("#ffd870")},
				{"name": "花霞主厅打卡 / 任务区" if fi == 0 else "东翼步梯出入口", "hint": "1F 中央大厅预留任务锚点，东西门直通两座仪仗花庭" if fi == 0 else "沿阶梯可步行贯通全部 7 层", "uv": Vector2(0.50, 0.68) if fi == 0 else Vector2(0.84, 0.76), "color": Color("#7fd6c2")},
			]
		"B03":
			if fi == 0:
				title = "花音黑胶唱片主厅"
				summary = "一楼设旋转黑胶试听吧台、古典留声机展示架与海量唱片墙。"
				rooms = [
					{"name": "黑胶试听吧台", "desc": "双唱盘台与温润监听音箱", "uv": [0.08, 0.16, 0.60, 0.64], "color": Color("#e7c37c")},
					{"name": "专辑墙陈列区", "desc": "《每一天》《等不到你》等经典封套墙", "uv": [0.62, 0.42, 0.94, 0.86], "color": Color("#d68ba6")},
					{"name": "卡座品茗区", "desc": "临街大窗双人音乐座", "uv": [0.08, 0.66, 0.60, 0.88], "color": Color("#7fd6c2")},
				]
				devices = [
					{"name": "金铜留声机唱盘", "hint": "靠近点播海风唱片主题曲目", "uv": Vector2(0.32, 0.36), "color": Color("#ffd870")},
					{"name": "海风唱片间通道", "hint": "北侧连廊通向主题房间", "uv": Vector2(0.48, 0.14), "color": Color("#7fd6c2")},
				]
			else:
				title = "二层爵士吉他清唱阁"
				summary = "木质地板清唱沙龙，配原声木吉他台、沙发卡座与临窗海风阳台。"
				rooms = [
					{"name": "原声清唱舞台角", "desc": "落地立麦、木吉他架与氛围吊灯", "uv": [0.10, 0.18, 0.68, 0.82], "color": Color("#c89be0")},
				]
				devices = [
					{"name": "木吉他小舞台", "hint": "二楼爵士拍照推荐角度", "uv": Vector2(0.36, 0.48), "color": Color("#e7c37c")},
				]
		"B05":
			title = "北岸山崖 · 光影艺术画廊"
			summary = "L 型挑高极简美术空间，自然天窗采光，中央设雕塑岛台，四周悬挂摄影与水彩巨幅作品。"
			rooms = [
				{"name": "主展作品长廊", "desc": "环墙精品画框与射灯洗墙照明", "uv": [0.06, 0.12, 0.70, 0.86], "color": Color("#e7c37c")},
				{"name": "中央雕塑中庭", "desc": "日光中庭底座与观画长凳", "uv": [0.30, 0.34, 0.56, 0.64], "color": Color("#7fd6c2")},
				{"name": "策展资料小间", "desc": "画集签名台与山崖观景窗", "uv": [0.72, 0.44, 0.95, 0.86], "color": Color("#8db6d9")},
			]
			devices = [
				{"name": "天窗主画展墙", "hint": "按 E 近观画作详注", "uv": Vector2(0.24, 0.22), "color": Color("#e7c37c")},
				{"name": "南侧赏画长凳", "hint": "北岸山崖绝佳取景窗", "uv": Vector2(0.42, 0.72), "color": Color("#7fd6c2")},
			]
		"B06":
			title = "星幕穹顶影院大厅"
			summary = "巨幅高精银幕配五阶酒红天鹅绒阶梯影席，前设爆米花与票亭前廊，上方悬浮复古放映机。"
			rooms = [
				{"name": "影票与茶饮前廊", "desc": "海风售票亭与暖灯长廊", "uv": [0.08, 0.70, 0.92, 0.92], "color": Color("#e7c37c")},
				{"name": "阶梯绒布观影席", "desc": "错落 4 排丝绒观影长椅", "uv": [0.12, 0.34, 0.88, 0.68], "color": Color("#c8687a")},
				{"name": "穹顶巨幕放映区", "desc": "弧面大银幕与侧墙声学木格栅", "uv": [0.14, 0.08, 0.86, 0.32], "color": Color("#7ea6d9")},
			]
			devices = [
				{"name": "悬吊胶片放映机", "hint": "可触发本地影像银幕实景播放", "uv": Vector2(0.50, 0.62), "color": Color("#ffd870")},
				{"name": "巨幅星幕", "hint": "坐席就位后专注观影", "uv": Vector2(0.50, 0.16), "color": Color("#7fd6c2")},
			]
		"B07":
			title = "拾光手稿与记忆档案厅" if fi == 0 else "二层星夜胶片阅览室"
			summary = "木石纪念馆上下两层，一楼陈列旅途大事记与实物典藏，二楼供静态观海翻阅明信片。"
			rooms = [
				{"name": "大事记时间长廊", "desc": "图文档案柜与光影模型台", "uv": [0.08, 0.16, 0.72, 0.86], "color": Color("#e7c37c")},
				{"name": "拾光留影打卡角", "desc": "临海飘窗阅读席", "uv": [0.74, 0.44, 0.94, 0.86], "color": Color("#7fd6c2")},
			]
			devices = [
				{"name": "时空档案立柜", "hint": "阅读历代山海变迁记录", "uv": Vector2(0.36, 0.48), "color": Color("#e7c37c")},
			]
		"B10":
			title = "星光剧场 · 主舞台与双层包厢"
			summary = "小镇规模最大的室内演艺场馆，挑高红绒大舞台配灯光 truss，前方布置星光坐席与两翼礼宾廊。"
			rooms = [
				{"name": "主演出大舞台", "desc": "天鹅绒幕布、乐器编组与追光台", "uv": [0.14, 0.08, 0.86, 0.36], "color": Color("#d86e82")},
				{"name": "池座观众席", "desc": "阶梯弧形观众长排坐席", "uv": [0.16, 0.38, 0.84, 0.74], "color": Color("#7ea6d9")},
				{"name": "迎宾大堂前厅", "desc": "检票廊柱与演出海报墙", "uv": [0.10, 0.76, 0.90, 0.94], "color": Color("#e7c37c")},
			]
			devices = [
				{"name": "舞台钢琴与麦克风", "hint": "登台即触发舞台光影", "uv": Vector2(0.50, 0.22), "color": Color("#ffd870")},
				{"name": "中轴调音台", "hint": "全场最佳音响与拍照中心点", "uv": Vector2(0.50, 0.66), "color": Color("#7fd6c2")},
			]
		"Z09_B4":
			if fi == 0:
				title = "跨街石拱门与蓝染作坊"
				summary = "一楼中空形成崖湾通街拱廊，东侧石屋设天然蓝靛染缸、晒布木架与石阶。"
				rooms = [
					{"name": "跨街骑楼穿街拱道", "desc": "通透石拱过道衔接崖湾步道", "uv": [0.34, 0.08, 0.66, 0.92], "color": Color("#8db6d9")},
					{"name": "东翼染缸工坊", "desc": "青花染缸群与原木绞布架", "uv": [0.68, 0.14, 0.94, 0.86], "color": Color("#5b9ec9")},
					{"name": "西翼石阶入口廊", "desc": "上二楼织染阁石阶", "uv": [0.06, 0.14, 0.32, 0.86], "color": Color("#e0a668")},
				]
				devices = [
					{"name": "蓝染古缸组", "hint": "靠近查看崖湾织染工艺", "uv": Vector2(0.80, 0.50), "color": Color("#7fd6c2")},
				]
			else:
				title = "二层悬空织机与采风阁"
				summary = "横跨崖街上空的二楼通长织布阁，配传统手工木织机、七彩纱线壁橱与东西山海花窗。"
				rooms = [
					{"name": "手工木织机大厅", "desc": "双排实木织机与彩虹纺线架", "uv": [0.08, 0.16, 0.74, 0.84], "color": Color("#e7c37c")},
					{"name": "崖湾飘窗晾染台", "desc": "凭窗俯瞰东面水轮与崖湾栈道", "uv": [0.75, 0.16, 0.94, 0.84], "color": Color("#7fd6c2")},
				]
				devices = [
					{"name": "双人木织机", "hint": "悬跨街坊之上的特色织染机", "uv": Vector2(0.42, 0.46), "color": Color("#ffd870")},
				]
		"H01":
			if fi == 0:
				title = "麦香砖砌窑炉工坊"
				summary = "一楼设传统拱顶砖窑烤炉、木质揉面操作岛台与刚出炉牛角包陈列架。"
				rooms = [
					{"name": "拱顶烘焙砖窑区", "desc": "明火暖光砖窑与松木柴垛", "uv": [0.08, 0.14, 0.44, 0.62], "color": Color("#e08b58")},
					{"name": "木案揉面出餐柜台", "desc": "面包展柜与麦穗花瓶", "uv": [0.46, 0.18, 0.92, 0.84], "color": Color("#e7c37c")},
				]
				devices = [
					{"name": "砖石烤面包窑", "hint": "窑炉炭火微微发光，麦香四溢", "uv": Vector2(0.24, 0.34), "color": Color("#ff9f64")},
					{"name": "出炉点心吧台", "hint": "田园烘焙打卡区", "uv": Vector2(0.66, 0.56), "color": Color("#7fd6c2")},
				]
			else:
				title = "二层看海麦香晒台"
				summary = "露天花架甜点露台，设木条遮阳棚、小麦晒匾与西望海风田野席。"
				rooms = [
					{"name": "阳光木架甜品晒台", "desc": "藤椅茶桌与海风麦香晾匾", "uv": [0.08, 0.16, 0.92, 0.86], "color": Color("#7fd6c2")},
				]
				devices = [
					{"name": "田园晒台茶座", "hint": "二楼坐看西方田园与花坡夕阳", "uv": Vector2(0.48, 0.50), "color": Color("#e7c37c")},
				]
		"LIGHTHOUSE":
			title = "东岬石砌守塔室" if fi == 0 else "二层透镜海景回廊"
			summary = "东海岸悬崖石塔，螺旋梯通往玻璃灯室与 360° 观海阳台。"
			rooms = [
				{"name": "灯塔石室芯厅", "desc": "航海日志桌面与海图立牌", "uv": [0.16, 0.16, 0.84, 0.84], "color": Color("#7ea6d9")},
			]
			devices = [
				{"name": "航海望远台", "hint": "守望东岬日出与珊瑚岛", "uv": Vector2(0.50, 0.32), "color": Color("#e7c37c")},
			]
		_:
			# Tailored layout generation by architectural role & layout key
			var llow := (layout + "_" + role).to_lower()
			if "cafe" in llow or "drink" in llow or "tea" in llow:
				title = "%s饮品吧与木窗坐席" % ("一层" if fi == 0 else "二层观景")
				summary = "%s 内设手冲咖啡/茶饮吧台、暖光卡座与临窗观景长台。" % bname
				rooms = [
					{"name": "风味萃取吧台", "desc": "手冲台、冰滴器具与甜点橱窗", "uv": [0.08, 0.14, 0.52, 0.58], "color": Color("#e0a668")},
					{"name": "临海懒人卡座区", "desc": "藤编座椅与暖灯小圆桌", "uv": [0.54, 0.16, 0.92, 0.86], "color": Color("#7fd6c2")},
				]
				devices = [
					{"name": "手冲饮品工作台", "hint": "按 E 小憩品味海岛特调", "uv": Vector2(0.28, 0.36), "color": Color("#e7c37c")},
				]
			elif "florist" in llow or "flower" in llow:
				title = "花束手作与温室花架厅"
				summary = "满室新鲜绣球与雏菊花桶，设花束扎台与暖阳玻璃角。"
				rooms = [
					{"name": "花架阶梯展区", "desc": "高低木箱鲜切花陈列台", "uv": [0.08, 0.14, 0.62, 0.86], "color": Color("#f09cb6")},
					{"name": "包花工作台", "desc": "牛皮纸卷与缎带剪裁台", "uv": [0.64, 0.44, 0.94, 0.86], "color": Color("#7fd6c2")},
				]
				devices = [
					{"name": "鲜花手作桌", "hint": "赏花选花与温室氛围合影", "uv": Vector2(0.76, 0.62), "color": Color("#f09cb6")},
				]
			elif "azure" in pid.to_lower() or "cliff" in role or "z09" in pid.to_lower():
				title = "%s 临海观景石屋" % ("一层" if fi == 0 else "二层悬阁")
				summary = "贴合海岸坡地而建的石木雅筑，敞开阔窗借山海之景。"
				rooms = [
					{"name": "观景主堂", "desc": "临崖大开窗与原木茶席", "uv": [0.08, 0.14, 0.72, 0.86], "color": Color("#7ea6d9")},
					{"name": "风物工作隅", "desc": "手工艺台或仪轨展架", "uv": [0.74, 0.44, 0.94, 0.86], "color": Color("#e7c37c")},
				]
				devices = [
					{"name": "临海靠窗座", "hint": "凭栏远望碧湾潮汐", "uv": Vector2(0.40, 0.24), "color": Color("#7fd6c2")},
				]
			elif "theme_" in pid.to_lower() or "villa" in pid.to_lower() or "treehouse" in pid.to_lower() or "home" in role:
				title = "主题客厅与手账展角" if fi == 0 else "阁楼星穹露台"
				summary = "柔和居家陈设，配有唱片/画册陈列台、柔软地毯与柔和台灯。"
				rooms = [
					{"name": "温馨起居主室", "desc": "织布沙发、原木书柜与立灯", "uv": [0.08, 0.16, 0.70, 0.86], "color": Color("#d9a973")},
					{"name": "窗边陈列台", "desc": "纪念相框与留声角", "uv": [0.72, 0.44, 0.94, 0.86], "color": Color("#7fd6c2")},
				]
				devices = [
					{"name": "专属记忆交互点", "hint": "室内中央区域靠近可触发留念交互", "uv": Vector2(0.38, 0.48), "color": Color("#e7c37c")},
				]
			else:
				title = "%s 主层功能大厅" % bname if fi == 0 else "%d 层观景与工坊" % (fi + 1)
				summary = "宽敞通透的建筑室内，四周开窗采光充足，楼梯畅达上层。"
				rooms = [
					{"name": "中心主厅", "desc": "展览、交流与日常休整空间", "uv": [0.08, 0.14, 0.72, 0.86], "color": Color("#7ea6d9")},
					{"name": "侧翼收纳与展示角", "desc": "木架道具与主题装饰", "uv": [0.74, 0.44, 0.94, 0.86], "color": Color("#e7c37c")},
				]
				devices = [
					{"name": "主题台座", "hint": "探索室内角落发掘隐藏彩蛋", "uv": Vector2(0.40, 0.50), "color": Color("#7fd6c2")},
				]

	return {
		"name": fname,
		"title": title,
		"y": fy,
		"summary": summary,
		"entry_point": ep,
		"stair_uv": stair_uv,
		"rooms": rooms,
		"devices": devices,
	}

