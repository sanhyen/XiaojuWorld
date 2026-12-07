extends Node3D
## 海恩院 v17 实景道路导视与游园导览系统：
## 1. 16 座路口实体多向路标柱（立于路肩不占路芯，底缘净空 >= 2.65m，含 Layer-2 防穿柱体，含真实方向箭头指示牌与里程）
## 2. 6 座实体「海恩院全园导览立牌」（5 大门入口 + 城堡 1F 中庭前廊，按 E 打开分类菜单一键开启 3D 金色步行导航）

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const HaienMats = preload("res://scripts/renewal/haien_park/haien_materials.gd")
const HaienTerrain = preload("res://scripts/renewal/haien_park/haien_terrain_and_paths.gd")

var layer: Node
var park_manager: Node
var mats_helper: RefCounted
var mats: Dictionary = {}
var heights: Dictionary = {}
var _body_rail: StaticBody3D
var _signposts: Array[Dictionary] = []
var _boards: Array[Dictionary] = []
var _e_was_down := false
var _prompt_text := ""


func setup(owner_layer: Node, p_manager: Node, p_mats_helper: RefCounted, p_heights: Dictionary) -> void:
	layer = owner_layer
	park_manager = p_manager
	mats_helper = p_mats_helper
	heights = p_heights
	mats = mats_helper.build_all()

	_body_rail = StaticBody3D.new()
	_body_rail.name = "HaienWayfindingCol"
	_body_rail.collision_layer = 2
	_body_rail.collision_mask = 0
	add_child(_body_rail)

	_build_signposts_and_boards()
	set_process(true)


func get_prompt_text() -> String:
	return _prompt_text


func get_signpost_count() -> int:
	return _signposts.size()


func get_signpost_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for sp in _signposts:
		out.append(sp["pos"] as Vector3)
	return out


func get_board_count() -> int:
	return _boards.size()


func _build_signposts_and_boards() -> void:
	var mb := MeshLib.new()
	var wg_y := float(heights.get("west_gate", HaienTerrain.WEST_GATE_Y))
	var pal_y := float(heights.get("palace", HaienTerrain.PALACE_Y))
	var fan_y := float(heights.get("fantasy", HaienTerrain.FANTASY_Y))
	var har_y := float(heights.get("harbor", HaienTerrain.HARBOR_Y))
	var aqu_y := float(heights.get("aquarium", HaienTerrain.AQUARIUM_Y))
	var clow_y := float(heights.get("canyon_low", HaienTerrain.CANYON_LOW_Y))
	var high_y := float(heights.get("highland", HaienTerrain.HIGHLAND_Y))
	var bay_y := float(heights.get("bay", HaienTerrain.BAY_Y))
	var sg_y := float(heights.get("south_gate", HaienTerrain.SOUTH_GATE_Y))

	# 16 座多向实景路标柱（严格置于路肩，矢向对应真实景点方位，箭头高度 2.65m~3.35m）
	var post_defs := [
		[Vector3(406.0, 7.2, 269.0), [["→ 海韵主街 · 118m巨城", Vector3(568, pal_y, 260)], ["↗ 奇幻庭院木马宫", Vector3(476, fan_y, 166)], ["↘ 深蓝水晶水族廊", Vector3(518, aqu_y, 378)]]],
		[Vector3(424.0, wg_y, 248.0), [["→ 主街10主题商铺", Vector3(464, HaienTerrain.MAIN_MID_Y, 260)], ["↖ 游客服务中心", Vector3(419.5, wg_y, 236.5)]]],
		[Vector3(464.0, HaienTerrain.MAIN_MID_Y, 250.5), [["→ 118m巨城1F正门", Vector3(568, pal_y, 260)], ["↑ 玻璃花房木马宫", Vector3(476, fan_y, 166)], ["↓ 碧波水晶水族区", Vector3(518, aqu_y, 378)]]],
		[Vector3(512.0, pal_y, 244.0), [["→ 城堡1F中转大厅", Vector3(568, pal_y, 260)], ["↑ 奇幻庭院花街", Vector3(488, fan_y, 146)]]],
		[Vector3(568.0, pal_y, 200.0), [["↑ 云境星穹高地", Vector3(526, high_y, 64)], ["← 绿篱星光许愿池", Vector3(522, 25.8, 146)], ["→ 逐浪港湾海盗船", Vector3(668, har_y, 128)]]],
		[Vector3(630.0, pal_y, 252.0), [["→ 过山车/海港集市", Vector3(668, har_y, 174)], ["↑ 望海观景灯塔", Vector3(678, har_y, 118)], ["↓ 水母幻境馆", Vector3(646, clow_y, 474)]]],
		[Vector3(568.0, pal_y, 322.0), [["↓ 碧波峡谷漂流", Vector3(590, 24.5, 396)], ["← 水族穹顶长廊", Vector3(518, aqu_y, 378)], ["↓ 蔚蓝月牙度假湾", Vector3(576, bay_y, 555)]]],
		[Vector3(426.0, fan_y, 160.0), [["→ 旋转木马/主园", Vector3(476, fan_y, 166)], ["↑ 八音盒童话屋", Vector3(458, fan_y, 134)], ["→ 绿篱许愿迷宫", Vector3(522, 25.8, 146)]]],
		[Vector3(488.0, fan_y, 148.0), [["← 玻璃木马宫", Vector3(476, fan_y, 166)], ["→ 绿篱许愿池", Vector3(522, 25.8, 146)], ["↑ 云境日晷广场", Vector3(526, high_y, 64)]]],
		[Vector3(656.0, har_y, 174.0), [["↑ 海盗船 · 望海灯塔", Vector3(674, har_y, 122)], ["↓ 过山车堡垒", Vector3(662, har_y, 212)], ["← 水晶巨城广场", Vector3(568, pal_y, 260)]]],
		[Vector3(518.0, high_y, 6.0), [["↓ 日晷星象广场", Vector3(526, high_y, 64)], ["← 78m双模跳楼塔", Vector3(476, high_y, 42)], ["→ 高空旋转飞椅", Vector3(594, high_y, 46)]]],
		[Vector3(548.0, high_y, 88.0), [["↑ 星海天象剧场", Vector3(568, high_y, 46)], ["← 云端花房咖啡屋", Vector3(476, high_y, 82)], ["→ 单轨星辰高地站", Vector3(578, high_y, 102)]]],
		[Vector3(444.0, aqu_y, 388.0), [["→ 深蓝水晶水族廊", Vector3(518, aqu_y, 378)], ["↑ 西正门/巨城", Vector3(502, pal_y, 260)], ["↘ 月牙度假湾", Vector3(568, bay_y, 555)]]],
		[Vector3(568.0, clow_y, 434.0), [["→ 荧光水母幻境馆", Vector3(646, clow_y, 474)], ["← 暖雾温泉汤池", Vector3(542, clow_y, 472)], ["↓ 海汐2F观海阁", Vector3(626, bay_y, 550)]]],
		[Vector3(568.0, bay_y, 526.0), [["→ 海汐2F观海阁", Vector3(626, bay_y, 550)], ["↓ 贝壳钢琴步道", Vector3(556, bay_y, 594)], ["→ 南湾单轨入口站", Vector3(596, bay_y, 578)]]],
		[Vector3(534.0, sg_y, 622.0), [["↓ 南湾出海帆船码头", Vector3(525, sg_y, 656)], ["↑ 贝壳钢琴步道", Vector3(556, bay_y, 594)], ["→ 沙滩篝火观海躺椅", Vector3(648, sg_y, 598)]]],
	]
	for pd in post_defs:
		_emit_signpost(mb, pd[0] as Vector3, pd[1] as Array)

	# 6 座互动总览导览立牌（各入口广场 + 城堡 1F 中庭，按 E 可调出分类 3D 导航菜单）
	var board_defs := [
		[Vector3(419.5, wg_y, 245.5), 0.0, "西正门总览导览台"],
		[Vector3(430.0, fan_y, 152.0), PI * 0.5, "西北奇幻门导览台"],
		[Vector3(508.0, high_y, 2.0), 0.0, "北翼高地门导览台"],
		[Vector3(446.0, aqu_y, 396.0), PI * 0.5, "西南珊瑚门导览台"],
		[Vector3(528.0, sg_y, 614.0), PI, "南湾水门导览台"],
		[Vector3(546.0, pal_y, 268.0), -PI * 0.5, "巨城 1F 中庭导览台"],
	]
	for bd in board_defs:
		_emit_directory_board(mb, bd[0] as Vector3, float(bd[1]), str(bd[2]))

	var mesh := mb.build(mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "HaienWayfindingMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 950.0, true)
		add_child(mi)


func _emit_signpost(mb: MeshLib, pos: Vector3, arms: Array) -> void:
	mb.begin("wet_stone")
	mb.cylinder(pos, pos + Vector3(0, 0.36, 0), 0.38, 8, true)
	mb.begin("wrought_iron")
	mb.cylinder(pos + Vector3(0, 0.36, 0), pos + Vector3(0, 3.65, 0), 0.13, 8, true)
	mb.begin("gold_brass")
	mb.cylinder(pos + Vector3(0, 3.65, 0), pos + Vector3(0, 3.96, 0), 0.24, 8, true)

	# Layer-2 路标柱防穿模碰撞
	var sh := CylinderShape3D.new()
	sh.radius = 0.24
	sh.height = 3.75
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = pos + Vector3(0, 1.88, 0)
	_body_rail.add_child(cs)

	var text_lines: Array[String] = []
	for ai in range(mini(3, arms.size())):
		var arm: Array = arms[ai]
		var txt := str(arm[0])
		var tgt := arm[1] as Vector3
		var d_xz := Vector2(tgt.x - pos.x, tgt.z - pos.z)
		var yaw := atan2(d_xz.x, d_xz.y)
		var ay := 2.75 + float(ai) * 0.34
		var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var b := Basis(right, Vector3.UP, -fwd)
		mb.begin("sand_timber" if ai == 0 else ("sea_tile" if ai == 1 else "terracotta_roof"))
		mb.box(Transform3D(b, pos + Vector3(0, ay, 0) - fwd * 0.55), Vector3(0.14, 0.24, 1.25), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(b, pos + Vector3(0, ay, 0) - fwd * 1.18), Vector3(0.20, 0.28, 0.20), 0.35)
		text_lines.append("%s (%dm)" % [txt, int(roundf(d_xz.length()))])

	var lbl := Label3D.new()
	lbl.text = "\n".join(text_lines)
	lbl.font_size = 22
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color("#fff6d4")
	lbl.outline_modulate = Color("#13243e")
	lbl.outline_size = 4
	lbl.visibility_range_end = 22.0
	lbl.position = pos + Vector3(0, 4.30, 0)
	add_child(lbl)
	_signposts.append({"pos": pos, "lines": text_lines})


func _emit_directory_board(mb: MeshLib, pos: Vector3, yaw: float, title: String) -> void:
	var b := Basis(Vector3.UP, yaw)
	mb.begin("white_stone")
	mb.box(Transform3D(b, pos + Vector3(0, 0.32, 0)), Vector3(2.1, 0.64, 0.65), 0.35)
	mb.begin("dark_timber")
	mb.box(Transform3D(b, pos + Vector3(0, 1.48, 0)), Vector3(1.98, 1.65, 0.22), 0.35)
	mb.begin("gold_brass")
	mb.box(Transform3D(b, pos + Vector3(0, 2.36, 0)), Vector3(2.12, 0.16, 0.30), 0.35)
	mb.begin("glow_aqua")
	mb.box(Transform3D(b, pos + Vector3(0, 1.48, 0)), Vector3(1.70, 1.36, 0.25), 0.35)

	var bsh := BoxShape3D.new()
	bsh.size = Vector3(2.1, 2.35, 0.65)
	var bcs := CollisionShape3D.new()
	bcs.shape = bsh
	bcs.transform = Transform3D(b, pos + Vector3(0, 1.18, 0))
	_body_rail.add_child(bcs)

	var lbl := Label3D.new()
	lbl.text = "✦ %s ✦\n[E 开启全园景点 3D 步行导航]" % title
	lbl.font_size = 24
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color("#e8fbff")
	lbl.outline_modulate = Color("#12233c")
	lbl.outline_size = 4
	lbl.visibility_range_end = 26.0
	lbl.position = pos + Vector3(0, 2.68, 0)
	add_child(lbl)
	_boards.append({"pos": pos, "title": title})


func _process(_delta: float) -> void:
	_prompt_text = ""
	var p := _player()
	if p == null:
		return
	var pp := p.global_position
	var near_board := -1
	for i in range(_boards.size()):
		var bp: Vector3 = _boards[i]["pos"]
		if Vector2(pp.x - bp.x, pp.z - bp.z).length() <= 3.6 and absf(pp.y - bp.y) < 2.6:
			near_board = i
			break

	var e_down := Input.is_key_pressed(KEY_E)
	var e_just := e_down and not _e_was_down
	_e_was_down = e_down

	if near_board >= 0 and not _is_busy():
		var bd := _boards[near_board]
		_prompt_text = "✦ %s · 按 [E] 打开海恩院各区 3D 步行导航" % str(bd["title"])
		if e_just:
			_open_board_menu(str(bd["title"]))


func _open_board_menu(title: String) -> void:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui == null or not is_instance_valid(sui) or not sui.has_method("open_custom_dialogue"):
		return
	sui.call("open_custom_dialogue", _page_main(title))


func _page_main(title: String) -> Dictionary:
	return {
		"npc_name": title,
		"npc_title": "海恩院全园智能步行导视",
		"accent_color": "#74e8dc",
		"text": "请选择希望徒步前往的园区目的地，系统会在 3D 地面铺设流动金色引导箭头并在山海星图同步绘制路线（不强制传送）。",
		"choices": [
			{"label": "核心枢纽与主街（巨城1F · 主街商铺 · 单轨总站）", "hint": "打开分类", "callback": func() -> Dictionary: return _page_hub(title)},
			{"label": "刺激游乐与高空（过山车 · 漂流 · 飞椅 · 跳楼塔）", "hint": "打开分类", "callback": func() -> Dictionary: return _page_rides(title)},
			{"label": "奇幻场馆与海湾（木马 · 水族 · 水母馆 · 观海阁）", "hint": "打开分类", "callback": func() -> Dictionary: return _page_leisure(title)},
		],
	}


func _page_hub(title: String) -> Dictionary:
	var pal_y := float(heights.get("palace", HaienTerrain.PALACE_Y))
	return {
		"npc_name": title, "npc_title": "核心枢纽与迎宾主街", "accent_color": "#f0c975",
		"text": "推荐动线：西正门游客中心 → 海韵主街 10 间主题店屋 → 118m 水晶巨城 1F 大厅 → 2F 云帆单轨总站。",
		"choices": [
			{"label": "导航至「118m 海恩水晶巨城 1F 大厅」", "hint": "陆川/汐音/聆潮/泊舟驻守", "callback": func() -> void: _start_nav("118m海恩水晶巨城", Vector3(536.0, pal_y, 260.0))},
			{"label": "导航至「海韵钟楼迎宾主街中心」", "hint": "10 间精装主题铺位", "callback": func() -> void: _start_nav("海韵钟楼迎宾主街", Vector3(464.0, HaienTerrain.MAIN_MID_Y, 260.0))},
			{"label": "取消/关闭当前自选步行引导", "hint": "恢复主线自由探索", "callback": func() -> void: _clear_nav()},
		],
	}


func _page_rides(title: String) -> Dictionary:
	var har_y := float(heights.get("harbor", HaienTerrain.HARBOR_Y))
	var high_y := float(heights.get("highland", HaienTerrain.HIGHLAND_Y))
	return {
		"npc_name": title, "npc_title": "海港与星辰高地游乐区", "accent_color": "#6ec5ff",
		"text": "跨海过山车（穿过巨城瀑布洞）、航海望海灯塔、云境星辰日晷广场（星象馆 / 高空飞椅 / 78m 双模跳楼塔）。",
		"choices": [
			{"label": "导航至「逐浪飞驰 · 跨海过山车堡垒」", "hint": "Zone 2 逐浪探险港湾", "callback": func() -> void: _start_nav("逐浪飞驰过山车", Vector3(646.0, har_y, 212.0))},
			{"label": "导航至「碧波激流 · 水晶峡谷漂流」", "hint": "Zone 3 碧波水晶峡谷", "callback": func() -> void: _start_nav("碧波激流漂流", Vector3(578.0, float(heights.get("flume", 24.5)), 396.0))},
			{"label": "导航至「云境星穹日晷广场」", "hint": "天象剧场 / 飞椅 / 跳楼塔", "callback": func() -> void: _start_nav("云境星穹日晷广场", Vector3(526.0, high_y, 64.0))},
		],
	}


func _page_leisure(title: String) -> Dictionary:
	var clow_y := float(heights.get("canyon_low", HaienTerrain.CANYON_LOW_Y))
	var bay_y := float(heights.get("bay", HaienTerrain.BAY_Y))
	return {
		"npc_name": title, "npc_title": "室内奇幻馆与度假海湾", "accent_color": "#74e8dc",
		"text": "室内玻璃花房木马宫、深蓝水晶水族廊、荧光水母幻境馆、海汐 2F 全海景玻璃幕墙观海阁与南湾码头。",
		"choices": [
			{"label": "导航至「荧光水母水晶幻境馆」", "hint": "14只极光荧光水母秘境", "callback": func() -> void: _start_nav("荧光水母水晶幻境馆", Vector3(628.0, clow_y, 474.0))},
			{"label": "导航至「海汐冰饮观海阁 (2F玻璃观海)」", "hint": "1F水吧点饮 / 2F 360°看海", "callback": func() -> void: _start_nav("海汐冰饮观海阁", Vector3(HaienTerrain.LOUNGE_XZ.x - 14.0, bay_y, HaienTerrain.LOUNGE_XZ.y))},
			{"label": "导航至「蔚蓝南湾游船与钢琴沙滩」", "hint": "贝壳钢琴步道 / 出海码头", "callback": func() -> void: _start_nav("南湾钢琴沙滩与码头", Vector3(536.0, float(heights.get("south_gate", 3.8)), 612.0))},
		],
	}


func _start_nav(label: String, pos: Vector3) -> void:
	if layer != null and layer.get("road_guidance") != null and layer.road_guidance.has_method("set_custom_destination"):
		layer.road_guidance.call("set_custom_destination", pos, label)
	if layer != null and layer.get("story_ui") != null and layer.story_ui.has_method("show_toast"):
		layer.story_ui.call("show_toast", "✦ 已开启前往「%s」的 3D 金色步行导航（N 键可随时隐显）" % label)


func _clear_nav() -> void:
	if layer != null and layer.get("road_guidance") != null and layer.road_guidance.has_method("clear_custom_destination"):
		layer.road_guidance.call("clear_custom_destination")
	if layer != null and layer.get("story_ui") != null and layer.story_ui.has_method("show_toast"):
		layer.story_ui.call("show_toast", "✦ 已清除自选步行引导")


func _is_busy() -> bool:
	if park_manager != null and is_instance_valid(park_manager.palace) and park_manager.palace.is_modal_open():
		return true
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui != null and is_instance_valid(sui) and sui.has_method("is_blocking_input") and bool(sui.call("is_blocking_input")):
		return true
	return false


func _player() -> CharacterBody3D:
	if layer != null:
		return layer.player as CharacterBody3D
	return null
