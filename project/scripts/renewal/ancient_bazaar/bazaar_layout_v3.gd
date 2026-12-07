extends RefCounted
## 沧溟古坊市 V6 · 《潮埠入夜》定稿统一坐标契约模块
## 读取 res://data/renewal/bazaar_v4_layout.json（version=6），
## 兼容既有 V5 外部接口，新增内港退让水域、望潮酒楼(30×24m)、布庄(8×14m)、百戏场(18×16m)、
## 灯坊(10×14m)+4m灯坊巷、千帆灯廊(24×8m)、放灯埠(12×8m)、西登岸码头与对岸步行观景点契约。

const LAYOUT_JSON_PATH := "res://data/renewal/bazaar_v4_layout.json"

static var X_MIN := -74.0
static var X_MAX := 128.0
static var Z_MIN := 156.0
static var Z_MAX := 411.37
static var Z_SHORE := 304.0
static var DECK_Y := 1.75
static var DECK_Y_UPPER := 2.75
static var DECK_Y_LOWER := 1.75
static var RAMP_Z0 := 224.0
static var RAMP_Z1 := 232.0
static var SEA_Y := -2.4
static var WEST_ST_X := -15.5
static var EAST_ST_X := 42.5

static var _spec: Dictionary = {}
static var _loaded := false


static var WEST_RIDGE_ST_X := -114.0
static var DECK_Y_WEST_RIDGE := 5.45
static var DECK_Y_BAMBOO := 2.25


static func load_spec() -> Dictionary:
	if _loaded:
		return _spec
	_loaded = true
	var text := FileAccess.get_file_as_string(LAYOUT_JSON_PATH)
	if text == "":
		push_error("BAZAAR_V7_LAYOUT missing file: " + LAYOUT_JSON_PATH)
		return _spec
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("BAZAAR_V7_LAYOUT invalid JSON")
		return _spec
	_spec = parsed as Dictionary
	var raw_bldgs: Array = _spec.get("buildings", [])
	for i in range(raw_bldgs.size()):
		if raw_bldgs[i] is Dictionary:
			var bd := raw_bldgs[i] as Dictionary
			if not bd.has("width"):
				bd["width"] = float(bd.get("w", 10.0))
			if not bd.has("depth"):
				bd["depth"] = float(bd.get("d", 11.0))
			if not bd.has("title"):
				bd["title"] = str(bd.get("name", ""))
			if not bd.has("arch_style"):
				bd["arch_style"] = int(bd.get("style", 0))
			var tg := classify_trade_group(bd)
			bd["trade_group"] = tg
			bd["style"] = tg
			if not bd.has("bays"):
				bd["bays"] = maxi(2, int(round(float(bd["width"]) / 4.2)))
			if not bd.has("is_vermilion"):
				bd["is_vermilion"] = (tg in ["tavern_wine", "lantern_craft", "eatery_steamer"] or int(bd.get("arch_style", 0)) in [0, 4])
			if not bd.has("has_rear_dock"):
				bd["has_rear_dock"] = (float(bd.get("z", 0.0)) >= 290.0 or str(bd.get("role", "")) in ["food_hall_v7", "fish_market_v6", "wharf_low_shed_v6", "wangchao_tavern_v6"])
			if not bd.has("block"):
				bd["block"] = 0 if float(bd.get("z", 0.0)) < 224.0 else 1
	var bnds: Dictionary = _spec.get("bounds", {})
	if not bnds.is_empty():
		X_MIN = float(bnds.get("x_min", X_MIN))
		X_MAX = float(bnds.get("x_max", X_MAX))
		Z_MIN = float(bnds.get("z_min", Z_MIN))
		Z_MAX = float(bnds.get("z_max", Z_MAX))
		Z_SHORE = float(bnds.get("z_shore", Z_SHORE))
		RAMP_Z0 = float(bnds.get("ramp_z0", RAMP_Z0))
		RAMP_Z1 = float(bnds.get("ramp_z1", RAMP_Z1))
	DECK_Y_UPPER = float(_spec.get("deck_y_upper", DECK_Y_UPPER))
	DECK_Y_LOWER = float(_spec.get("deck_y_lower", DECK_Y_LOWER))
	DECK_Y_WEST_RIDGE = float(_spec.get("deck_y_west_ridge", DECK_Y_WEST_RIDGE))
	DECK_Y_BAMBOO = float(_spec.get("deck_y_bamboo", DECK_Y_BAMBOO))
	DECK_Y = DECK_Y_LOWER
	SEA_Y = float(_spec.get("sea_y", SEA_Y))
	var sts: Dictionary = _spec.get("streets", {})
	if sts.has("west"):
		WEST_ST_X = float((sts["west"] as Dictionary).get("x_center", WEST_ST_X))
	if sts.has("east"):
		EAST_ST_X = float((sts["east"] as Dictionary).get("x_center", EAST_ST_X))
	if sts.has("west_ridge"):
		WEST_RIDGE_ST_X = float((sts["west_ridge"] as Dictionary).get("x_center", WEST_RIDGE_ST_X))
	return _spec


static func get_land_terraces() -> Array:
	load_spec()
	return _spec.get("land_terraces", []) as Array


static func get_rainbow_bridges() -> Array:
	load_spec()
	return _spec.get("rainbow_bridges", []) as Array


static func get_water_theater() -> Dictionary:
	load_spec()
	return _spec.get("water_theater", {}) as Dictionary


static func get_version() -> int:
	load_spec()
	return int(_spec.get("version", 7))


static func get_bands() -> Array:
	load_spec()
	var bnds: Dictionary = _spec.get("bounds", {})
	return bnds.get("bands", []) as Array


static func get_sea_deck_rects() -> Array:
	load_spec()
	return _spec.get("sea_deck_rects", []) as Array


static func contains_footprint(xz: Vector2, grow: float = 0.0) -> bool:
	load_spec()
	var x := xz.x
	var z := xz.y
	# Land bands (East + Transition + West Land)
	if z >= 156.0 - grow and z <= 286.0 + grow and x >= -215.0 - grow and x <= 135.0 + grow:
		return true
	if z > 286.0 + grow and z <= 325.0 + grow and x >= -215.0 - grow and x <= 80.0 + grow:
		return true
	# Sea half (Z > 325): built sea_deck_rects + rainbow bridges (leaves harbor basins open!)
	var sea_rects := get_sea_deck_rects()
	if not sea_rects.is_empty():
		for sr_v in sea_rects:
			var sr := sr_v as Dictionary
			if x >= float(sr["x0"]) - grow and x <= float(sr["x1"]) + grow \
				and z >= float(sr["z0"]) - grow and z <= float(sr["z1"]) + grow:
				return true
		return false
	for bd_v in get_bands():
		var bd := bd_v as Dictionary
		if x >= float(bd["x0"]) - grow and x <= float(bd["x1"]) + grow \
			and z >= float(bd["z0"]) - grow and z <= float(bd["z1"]) + grow:
			return true
	return false


static func get_bounds_rect() -> Rect2:
	load_spec()
	return Rect2(X_MIN, Z_MIN, X_MAX - X_MIN, Z_MAX - Z_MIN)


static func is_sea_half(z: float) -> bool:
	load_spec()
	return z > Z_SHORE


static func deck_y_at_xz(xz: Vector2) -> float:
	load_spec()
	var x := xz.x
	var z := xz.y
	if x >= -172.0 and x <= -162.0 and z >= 198.0 and z <= 214.0:
		return lerpf(DECK_Y_BAMBOO, DECK_Y_WEST_RIDGE, clampf((x - (-172.0)) / 10.0, 0.0, 1.0))
	if x >= -64.0 and x <= -54.0 and z >= 196.0 and z <= 212.0:
		return lerpf(DECK_Y_WEST_RIDGE, DECK_Y_UPPER, clampf((x - (-64.0)) / 10.0, 0.0, 1.0))
	if x >= -64.0 and x <= -54.0 and z >= 234.0 and z <= 248.0:
		return lerpf(DECK_Y_WEST_RIDGE, DECK_Y_LOWER, clampf((x - (-64.0)) / 10.0, 0.0, 1.0))
	if x >= -215.0 and x < -164.0:
		if z <= 224.0:
			return DECK_Y_BAMBOO
		if z <= 264.0:
			return 5.10
		if z < 278.0 and x >= -202.0 and x <= -186.0:
			return lerpf(5.10, DECK_Y_LOWER, (z - 264.0) / 14.0)
		return DECK_Y_LOWER
	if x >= -164.0 and x < -64.0:
		if z <= 260.0:
			return DECK_Y_WEST_RIDGE
		if z < 274.0 and ((x >= -138.0 and x <= -120.0) or (x >= -98.0 and x <= -80.0)):
			return lerpf(DECK_Y_WEST_RIDGE, DECK_Y_LOWER, (z - 260.0) / 14.0)
		return DECK_Y_LOWER
	if x >= -64.0 and x < -54.0:
		if z <= 224.0:
			return DECK_Y_UPPER
		if z < 232.0:
			return lerpf(DECK_Y_UPPER, DECK_Y_LOWER, (z - RAMP_Z0) / maxf(0.1, RAMP_Z1 - RAMP_Z0))
		return DECK_Y_LOWER
	if z <= RAMP_Z0:
		if x > 128.0:
			return lerpf(DECK_Y_UPPER, 2.35, clampf((x - 128.0) / 7.0, 0.0, 1.0))
		return DECK_Y_UPPER
	if z >= RAMP_Z1:
		if x > 128.0 and z <= 286.0:
			return lerpf(DECK_Y_LOWER, 2.35, clampf((x - 128.0) / 7.0, 0.0, 1.0))
		return DECK_Y_LOWER
	var t := (z - RAMP_Z0) / maxf(0.1, RAMP_Z1 - RAMP_Z0)
	return lerpf(DECK_Y_UPPER, DECK_Y_LOWER, t)


static func get_buildings() -> Array:
	load_spec()
	return _spec.get("buildings", [])


static func get_stalls() -> Array:
	load_spec()
	return _spec.get("stalls", [])


static func get_cross_alleys() -> Array:
	load_spec()
	return _spec.get("cross_alleys", [])


static func get_blocks() -> Array:
	load_spec()
	return _spec.get("blocks", [])


static func get_courtyards() -> Array:
	load_spec()
	return _spec.get("courtyards", [])


static func get_unloading_docks() -> Array:
	load_spec()
	return _spec.get("unloading_docks", [])


static func get_harbor_boats() -> Array:
	load_spec()
	return _spec.get("harbor_boats", [])


static func get_fish_parade_waypoints() -> Array:
	load_spec()
	return _spec.get("fish_parade_waypoints", [])


static func get_area_audit() -> Dictionary:
	load_spec()
	return _spec.get("area_audit", {})


static func get_clearances() -> Dictionary:
	load_spec()
	return _spec.get("clearances", {})


static func get_opera_courtyard() -> Dictionary:
	load_spec()
	return _spec.get("opera_courtyard", {})


static func get_harbor_basin() -> Dictionary:
	load_spec()
	return _spec.get("harbor_basin", {})


static func get_baixi_square() -> Dictionary:
	load_spec()
	return _spec.get("baixi_square", {})


static func get_lantern_alley() -> Dictionary:
	load_spec()
	return _spec.get("lantern_alley", {})


static func get_sail_corridor() -> Dictionary:
	load_spec()
	return _spec.get("sail_corridor", {})


static func get_lantern_pier() -> Dictionary:
	load_spec()
	return _spec.get("lantern_pier", {})


static func get_west_landing_wharf() -> Dictionary:
	load_spec()
	return _spec.get("west_landing_wharf", {})


static func get_opposite_shore_view() -> Dictionary:
	load_spec()
	return _spec.get("opposite_shore_view", {})


static func get_routes_v6() -> Dictionary:
	load_spec()
	return _spec.get("routes_v6", {})


static func get_viewpoints() -> Dictionary:
	load_spec()
	return _spec.get("viewpoints", {})


static func get_viewpoint_vec(key: String, fallback: Vector3 = Vector3(14.0, 2.85, 155.0)) -> Vector3:
	var vp := get_viewpoints()
	var arr_v: Variant = vp.get(key, null)
	if arr_v is Array and (arr_v as Array).size() >= 3:
		var a := arr_v as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback


static func find_building_by_role(role_name: String) -> Dictionary:
	for b_var in get_buildings():
		var b := b_var as Dictionary
		if str(b.get("role", "")) == role_name:
			return b
	return {}


static func find_building_by_id(bid: String) -> Dictionary:
	for b_var in get_buildings():
		var b := b_var as Dictionary
		if str(b.get("id", "")) == bid:
			return b
	return {}


static func building_xf(b: Dictionary, local_offset: Vector3 = Vector3.ZERO) -> Transform3D:
	var origin := Vector3(float(b["x"]), float(b["y"]), float(b["z"]))
	var basis := Basis(Vector3.UP, float(b["yaw"]))
	return Transform3D(basis, origin) * Transform3D(Basis.IDENTITY, local_offset)


static func stall_xf(st: Dictionary, local_offset: Vector3 = Vector3.ZERO) -> Transform3D:
	var origin := Vector3(float(st["x"]), float(st["y"]), float(st["z"]))
	var basis := Basis(Vector3.UP, float(st["yaw"]))
	return Transform3D(basis, origin) * Transform3D(Basis.IDENTITY, local_offset)


## V8: 将 60 栋建筑精准划分为 8 大业态视觉主题，彻底修复旧版 style 被整型覆写导致的死代码
static func classify_trade_group(b: Dictionary) -> String:
	var role := str(b.get("role", ""))
	var trade := str(b.get("trade", ""))
	var totem := int(b.get("trade_totem", -1))
	if role in ["wangchao_tavern_v6", "tavern_3f_corner", "tavern_static"] or totem == 16 or "酒" in trade or "宴" in trade:
		return "tavern_wine"
	if role in ["food_hall_v7"] or totem in [0, 1, 2, 3] or "蒸笼" in trade or "汤包" in trade or "面" in trade or "汤圆" in trade or "糖画" in trade or "早点" in trade or "明档" in trade:
		return "eatery_steamer"
	if role in ["tea_house_2f", "tea_house_static", "bamboo_teahouse_v7"] or totem == 14 or "茶" in trade or "茗" in trade or "竹" in trade or "斗笠" in trade:
		return "tea_bamboo"
	if role in ["cloth_shop_v6", "silk_shop_2f"] or totem in [5, 6, 17] or "伞" in trade or "风筝" in trade or "锦" in trade or "绸" in trade or "绣" in trade:
		return "cloth_umbrella"
	if role in ["lantern_workshop_v6", "lantern_shop_2f", "water_theater_v7"] or totem in [9, 13, 15] or "灯" in trade or "剪纸" in trade or "香膏" in trade or "水粉" in trade or "胭脂" in trade or "琵琶" in trade or "乐" in trade:
		return "lantern_craft"
	if role in ["bookstore_hall", "apothecary_hall"] or totem in [8, 10, 11, 12] or "药" in trade or "医" in trade or "书" in trade or "画" in trade or "装裱" in trade or "碑帖" in trade or "卷轴" in trade:
		return "book_medicine"
	if role in ["celadon_hall", "workshop_keepsake_1f"] or totem == 7 or "瓷" in trade or "窑" in trade or "藏珍" in trade:
		return "celadon_jade"
	if role in ["fish_market_v6", "wharf_low_shed_v6", "cargo_office"] or totem == 4 or "鱼" in trade or "渔" in trade or "海产" in trade or "干货" in trade or "海运" in trade:
		return "fish_harbor"
	return "eatery_steamer"
