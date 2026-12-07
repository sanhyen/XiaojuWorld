extends Node3D
## 海恩院 v17 游乐园 15 位具名可对话常驻人形 NPC 系统（林夕同级多部件比例与材质免疫标记）：
## - 城堡 1F 核心管理 4/4 满席：总管「陆川」(原 west_south 空预留位)、首席导览「汐音」、首席乐师「聆潮」、总建筑师「泊舟」
## - 入口与交通中转 3 位：西正门迎宾「晴岚」、2F 单轨站长「星轨」、南湾码头向导「阿潮」
## - 主街与海湾商贩 5 位：冰饮师「柚子」、摄影师「晚风」、八音盒匠人「铃兰」、扭蛋掌柜「珠珠」、调饮师「珊瑚」
## - 核心游乐与场馆 3 位：港湾安全官「浪涛」、海洋讲解员「蔚蓝」、星象观星师「织星」
## - 全员统一具备：多部件衣鞋帽发眼手持道具 + 呼吸起伏 + 7.8m 内平滑面向玩家 + Layer-1 贴地修正 + Layer-2 防穿模细柱 + story_ui 统一底部对话卡片

const HaienTerrain = preload("res://scripts/renewal/haien_park/haien_terrain_and_paths.gd")

var layer: Node
var park_manager: Node
var heights: Dictionary = {}
var _npcs: Array[Dictionary] = []
var _hub_slot_overrides: Dictionary = {}
var _mat_cache: Dictionary = {}
var _e_was_down := false
var _prompt_text := ""
var _time := 0.0
var _snap_pending := true


func setup(owner_layer: Node, p_manager: Node, p_heights: Dictionary, hub_slots: Dictionary = {}) -> void:
	layer = owner_layer
	park_manager = p_manager
	heights = p_heights
	_build_all_npcs(hub_slots)
	set_process(true)


func get_prompt_text() -> String:
	return _prompt_text


func get_npc_count() -> int:
	return _npcs.size()


func get_npc_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in _npcs:
		out.append({
			"id": str(d.get("id", "")),
			"name": str(d.get("name", "")),
			"title": str(d.get("title", "")),
			"slot_key": str(d.get("slot_key", "")),
			"pos": (d["root"] as Node3D).global_position if is_instance_valid(d.get("root")) else Vector3.ZERO,
			"mesh_count": int(d.get("mesh_count", 0)),
			"has_collider": bool(d.get("has_collider", false)),
			"snapped": bool(d.get("snapped", false)),
		})
	return out


func register_hub_slot_npc(slot_key: String, _pos: Vector3, npc_def: Dictionary) -> bool:
	var npc_id := str(npc_def.get("id", slot_key))
	var display_name := str(npc_def.get("name", npc_id))
	var role := str(npc_def.get("role", "园区使者"))
	var prompt_hint := str(npc_def.get("action_label", "按 [E] 对话"))
	var action_cb: Callable = npc_def.get("action_cb", Callable()) if npc_def.get("action_cb") is Callable else Callable()
	_hub_slot_overrides[slot_key] = {
		"npc_id": npc_id,
		"display_name": display_name,
		"role": role,
		"greeting": str(npc_def.get("greeting", "")),
		"body_lines": npc_def.get("body_lines", []),
		"prompt_hint": prompt_hint,
		"action_cb": action_cb,
	}
	for d in _npcs:
		if str(d.get("slot_key", "")) == slot_key:
			d["override_name"] = "%s · %s" % [display_name, role]
			d["override_hint"] = prompt_hint
			d["override_def"] = npc_def.duplicate(true)
			d["base_tag"] = "%s · %s" % [display_name, role]
			d["near_tag"] = "%s  [E 对话]" % display_name
			var nl := d.get("name_lbl") as Label3D
			if is_instance_valid(nl):
				nl.text = str(d["base_tag"])
			return true
	return false


func unregister_hub_slot_npc(slot_key: String) -> bool:
	_hub_slot_overrides.erase(slot_key)
	for d in _npcs:
		if str(d.get("slot_key", "")) == slot_key:
			d.erase("override_name")
			d.erase("override_hint")
			d.erase("override_def")
			d["base_tag"] = "%s · %s" % [str(d["name"]), str(d["title"])]
			d["near_tag"] = "%s  [E 对话]" % str(d["name"])
			var nl := d.get("name_lbl") as Label3D
			if is_instance_valid(nl):
				nl.text = str(d["base_tag"])
			return true
	return false


func _build_all_npcs(hub_slots: Dictionary) -> void:
	_hub_slot_overrides.clear()
	var wg_y := float(heights.get("west_gate", HaienTerrain.WEST_GATE_Y))
	var pal_y := float(heights.get("palace", HaienTerrain.PALACE_Y))
	var p2_y := pal_y + 16.0
	var fan_y := float(heights.get("fantasy", HaienTerrain.FANTASY_Y))
	var har_y := float(heights.get("harbor", HaienTerrain.HARBOR_Y))
	var aqu_y := float(heights.get("aquarium", HaienTerrain.AQUARIUM_Y))
	var high_y := float(heights.get("highland", HaienTerrain.HIGHLAND_Y))
	var bay_y := float(heights.get("bay", HaienTerrain.BAY_Y))
	var sg_y := float(heights.get("south_gate", HaienTerrain.SOUTH_GATE_Y))

	var px := HaienTerrain.PALACE_XZ.x
	var pz := HaienTerrain.PALACE_XZ.y
	var slot_ws: Vector3 = _slot_pos(hub_slots, "west_south", Vector3(px - 17.5, pal_y, pz + 11.5))
	var slot_wn: Vector3 = _slot_pos(hub_slots, "west_north", Vector3(px - 17.5, pal_y, pz - 11.5))
	var slot_en: Vector3 = _slot_pos(hub_slots, "east_north", Vector3(px + 17.5, pal_y, pz - 11.5))
	var slot_es: Vector3 = _slot_pos(hub_slots, "east_south", Vector3(px + 17.5, pal_y, pz + 11.5))

	var defs := [
		# --- 城堡 1F 核心管理 (4/4 满席) ---
		{
			"id": "luchuan", "name": "陆川", "title": "海恩院总管", "slot_key": "west_south",
			"pos": slot_ws, "yaw": -90.0, "accent": "#f0c975",
			"skin": "#f2cab0", "hair": "#242129", "coat": "#23395d", "pants": "#1b2436", "shoe": "#1a181c",
			"hat": "top_hat", "prop": "director_cane", "greet": "欢迎来到海恩院，我是总管陆川。",
		},
		{
			"id": "xiyin", "name": "汐音", "title": "首席导览官", "slot_key": "west_north",
			"pos": slot_wn, "yaw": -90.0, "accent": "#7be3f5",
			"skin": "#f6d4bc", "hair": "#28364e", "coat": "#2e6b9e", "pants": "#f2f4f8", "shoe": "#2a3346",
			"hat": "shell_band", "prop": "star_chart", "greet": "从城堡出发，整座半岛的风景都在等着你。",
		},
		{
			"id": "lingchao", "name": "聆潮", "title": "城堡首席乐师", "slot_key": "east_north",
			"pos": slot_en, "yaw": 90.0, "accent": "#f59d7e",
			"skin": "#f5d2b8", "hair": "#3c2824", "coat": "#c45a4e", "pants": "#2c2b34", "shoe": "#241d1c",
			"hat": "beret_ribbon", "prop": "music_baton", "greet": "三楼管风琴厅和南湾钢琴步道今天音色格外清亮。",
		},
		{
			"id": "bozhou", "name": "泊舟", "title": "海风总建筑师", "slot_key": "east_south",
			"pos": slot_es, "yaw": 90.0, "accent": "#8ee0c6",
			"skin": "#efcab0", "hair": "#2b2a30", "coat": "#2f5f6e", "pants": "#27333b", "shoe": "#1d2226",
			"hat": "captain_cap", "prop": "blueprint", "greet": "一百一十八米水晶巨城的每道螺旋梯我都反复校过坡度。",
		},
		# --- 入口与交通中转 (3 位) ---
		{
			"id": "qinglan", "name": "晴岚", "title": "西正门迎宾官",
			"pos": Vector3(419.5, wg_y, 239.5), "yaw": 0.0, "accent": "#7fdcf0",
			"skin": "#f7d5be", "hair": "#3a2e28", "coat": "#3e8aa8", "pants": "#edf2f7", "shoe": "#293545",
			"hat": "captain_cap", "prop": "passport_book", "greet": "海风正好，欢迎步入海恩院西正门大广场！",
		},
		{
			"id": "xinggui", "name": "星轨", "title": "高空单轨站长",
			"pos": Vector3(520.5, p2_y, 255.8), "yaw": -90.0, "accent": "#a5d5ff",
			"skin": "#f3cdb4", "hair": "#1f2430", "coat": "#39527a", "pants": "#222938", "shoe": "#1b1f29",
			"hat": "captain_cap", "prop": "signal_lantern", "greet": "云帆环梦单轨四站闭环准点发车，窗外全是海湾风景。",
		},
		{
			"id": "achao", "name": "阿潮", "title": "南湾码头向导",
			"pos": Vector3(519.5, sg_y, 626.0), "yaw": -10.0, "accent": "#6ce0cb",
			"skin": "#ebc19f", "hair": "#282320", "coat": "#2d6d82", "pants": "#283644", "shoe": "#2b211a",
			"hat": "straw_hat", "prop": "compass", "greet": "顺着前面这段码头缓坡就能直接出海开船或自由畅游了。",
		},
		# --- 主街与海湾商贩 (5 位) ---
		{
			"id": "youzi", "name": "柚子", "title": "海盐甜品冰饮师",
			"pos": Vector3(433.2, HaienTerrain._main_street_y_at(433.2), 278.4), "yaw": 180.0, "accent": "#ff9e8e",
			"skin": "#f7d6bf", "hair": "#4d3228", "coat": "#df6f64", "pants": "#f7f3eb", "shoe": "#6e4b3a",
			"hat": "chef_beret", "prop": "gelato_cup", "greet": "刚打好的海盐蓝柑冰淇淋，要来一支边走边逛吗？",
		},
		{
			"id": "wanfeng", "name": "晚风", "title": "星海摄影店主",
			"pos": Vector3(433.2, HaienTerrain._main_street_y_at(433.2), 241.6), "yaw": 0.0, "accent": "#ffd98c",
			"skin": "#f4d0b6", "hair": "#322624", "coat": "#d4b587", "pants": "#3c4352", "shoe": "#382c26",
			"hat": "beret_ribbon", "prop": "retro_camera", "greet": "城堡前庭烟花、海汐二楼落地窗和望海灯塔都很出片。",
		},
		{
			"id": "linglan", "name": "铃兰", "title": "八音盒贝壳匠人",
			"pos": Vector3(458.0, fan_y, 138.6), "yaw": 0.0, "accent": "#8ae8c8",
			"skin": "#f6d4bc", "hair": "#2f323b", "coat": "#4e9c8c", "pants": "#eef5f2", "shoe": "#3f3834",
			"hat": "shell_band", "prop": "music_box", "greet": "每枚贝壳发条盒里都封着一段潮汐小调，要听听看吗？",
		},
		{
			"id": "zhuzhu", "name": "珠珠", "title": "文创扭蛋掌柜",
			"pos": Vector3(447.6, HaienTerrain._main_street_y_at(447.6), 241.6), "yaw": 0.0, "accent": "#ffe078",
			"skin": "#f7d6be", "hair": "#5a3a2c", "coat": "#d9a94e", "pants": "#364459", "shoe": "#3b2c25",
			"hat": "beret_ribbon", "prop": "gift_box", "greet": "全园游园印章和八款海风星光扭蛋都可以在这里免费带走纪念。",
		},
		{
			"id": "shanhu", "name": "珊瑚", "title": "观海阁调饮师",
			"pos": Vector3(HaienTerrain.LOUNGE_XZ.x - 5.8, bay_y, HaienTerrain.LOUNGE_XZ.y - 2.3), "yaw": 0.0, "accent": "#70e6dc",
			"skin": "#f1c7a9", "hair": "#2e2422", "coat": "#3a8d99", "pants": "#f0ece1", "shoe": "#524136",
			"hat": "straw_hat", "prop": "chilled_drink", "greet": "一楼点完海盐特饮，沿着北侧舒适内梯就能上二楼 360° 看海啦。",
		},
		# --- 核心游乐与场馆向导 (3 位) ---
		{
			"id": "langtao", "name": "浪涛", "title": "逐浪港湾安全官",
			"pos": Vector3(646.0, har_y, 206.0), "yaw": -90.0, "accent": "#6ec5ff",
			"skin": "#e8be9e", "hair": "#222731", "coat": "#2b6ca3", "pants": "#222d3a", "shoe": "#1c2026",
			"hat": "safety_cap", "prop": "megaphone_flag", "greet": "东海大俯冲过山车已经清障完毕，乘坐时随时转鼠标就能看全海景。",
		},
		{
			"id": "weilan", "name": "蔚蓝", "title": "海洋场馆讲解员",
			"pos": Vector3(518.0, aqu_y, 378.0), "yaw": -35.0, "accent": "#6ce8ff",
			"skin": "#f5d3ba", "hair": "#212e42", "coat": "#2b528c", "pants": "#1e2e4a", "shoe": "#1d2638",
			"hat": "shell_band", "prop": "crystal_bottle", "greet": "深蓝水族廊直通下峡谷温泉和水母水晶幻境馆，记得去唤醒水母极光。",
		},
		{
			"id": "zhixing", "name": "织星", "title": "星穹天象观星师",
			"pos": Vector3(564.0, high_y, 63.0), "yaw": 0.0, "accent": "#d9bfff",
			"skin": "#f4d1b9", "hair": "#252038", "coat": "#3d3b78", "pants": "#232247", "shoe": "#201e36",
			"hat": "star_crown", "prop": "orrery_staff", "greet": "天象穹顶剧场旁边就是高空飞椅与 78m 跳楼塔，直接跳下高台也没问题。",
		},
	]

	for i in range(defs.size()):
		_spawn_haien_npc(defs[i], float(i) * 0.65)


func _slot_pos(hub_slots: Dictionary, key: String, fallback: Vector3) -> Vector3:
	if hub_slots.has(key) and hub_slots[key] is Dictionary:
		var v: Variant = (hub_slots[key] as Dictionary).get("pos", fallback)
		if v is Vector3:
			return v as Vector3
	return fallback


func _spawn_haien_npc(def: Dictionary, phase: float) -> void:
	var npc_id := str(def["id"])
	var root := Node3D.new()
	root.name = "HaienNPC_" + npc_id
	var base_pos := def["pos"] as Vector3
	var base_yaw := deg_to_rad(float(def.get("yaw", 0.0)))
	root.position = base_pos
	root.rotation.y = base_yaw
	root.set_meta("npc_id", npc_id)
	add_child(root)

	var anim_root := Node3D.new()
	anim_root.name = "BodyRoot"
	root.add_child(anim_root)

	var m_skin := _get_mat("hskin_" + npc_id, Color.from_string(str(def["skin"]), Color(0.95, 0.81, 0.70)), 0.84)
	var m_hair := _get_mat("hhair_" + npc_id, Color.from_string(str(def["hair"]), Color(0.18, 0.14, 0.12)), 0.88)
	var m_coat := _get_mat("hcoat_" + npc_id, Color.from_string(str(def["coat"]), Color(0.24, 0.42, 0.62)), 0.80)
	var m_pants := _get_mat("hpants_" + npc_id, Color.from_string(str(def["pants"]), Color(0.20, 0.25, 0.34)), 0.86)
	var m_shoe := _get_mat("hshoe_" + npc_id, Color.from_string(str(def["shoe"]), Color(0.16, 0.14, 0.12)), 0.90)
	var m_acc := _get_mat("hacc_" + npc_id, Color.from_string(str(def["accent"]), Color(0.92, 0.80, 0.48)), 0.72)
	var m_eye := _get_mat("heye_dark", Color(0.10, 0.10, 0.12), 0.72)

	var mc := 0
	for sx_i in [-1, 1]:
		var sx := float(sx_i) * 0.115
		_add_box(anim_root, Vector3(0.16, 0.12, 0.22), Vector3(sx, 0.06, 0.02), m_shoe, false); mc += 1
		_add_box(anim_root, Vector3(0.15, 0.68, 0.16), Vector3(sx, 0.46, 0.0), m_pants, false); mc += 1
	_add_box(anim_root, Vector3(0.44, 0.60, 0.25), Vector3(0.0, 1.08, 0.0), m_coat, true); mc += 1
	_add_box(anim_root, Vector3(0.10, 0.50, 0.265), Vector3(0.0, 1.08, 0.005), m_acc, false); mc += 1
	_add_box(anim_root, Vector3(0.14, 0.56, 0.15), Vector3(0.295, 1.07, 0.0), m_coat, false); mc += 1
	_add_box(anim_root, Vector3(0.12, 0.11, 0.12), Vector3(0.295, 0.76, 0.0), m_skin, false); mc += 1

	var right_arm := Node3D.new()
	right_arm.position = Vector3(-0.295, 1.30, 0.0)
	right_arm.rotation.x = -0.35
	anim_root.add_child(right_arm)
	_add_box(right_arm, Vector3(0.14, 0.54, 0.15), Vector3(0.0, -0.23, 0.0), m_coat, false); mc += 1
	_add_box(right_arm, Vector3(0.12, 0.11, 0.12), Vector3(0.0, -0.52, 0.02), m_skin, false); mc += 1

	_add_box(anim_root, Vector3(0.38, 0.38, 0.38), Vector3(0.0, 1.57, 0.0), m_skin, true); mc += 1
	_add_box(anim_root, Vector3(0.405, 0.15, 0.405), Vector3(0.0, 1.71, -0.005), m_hair, false); mc += 1
	_add_box(anim_root, Vector3(0.40, 0.24, 0.12), Vector3(0.0, 1.59, -0.15), m_hair, false); mc += 1
	_add_box(anim_root, Vector3(0.05, 0.055, 0.025), Vector3(-0.085, 1.57, 0.192), m_eye, false); mc += 1
	_add_box(anim_root, Vector3(0.05, 0.055, 0.025), Vector3(0.085, 1.57, 0.192), m_eye, false); mc += 1

	mc += _decorate_hat(anim_root, str(def["hat"]), m_coat, m_hair, m_acc)
	mc += _decorate_prop(right_arm, anim_root, str(def["prop"]), m_coat, m_acc)

	# Layer-2 细柱防穿模碰撞（玩家无法直接穿人身体，也不撞弹相机）
	var col_body := StaticBody3D.new()
	col_body.name = "NPCCol_" + npc_id
	col_body.collision_layer = 2
	col_body.collision_mask = 0
	var csh := CylinderShape3D.new()
	csh.radius = 0.35
	csh.height = 1.75
	var ccs := CollisionShape3D.new()
	ccs.shape = csh
	ccs.position = Vector3(0.0, 0.875, 0.0)
	col_body.add_child(ccs)
	root.add_child(col_body)

	var marker_lbl := Label3D.new()
	marker_lbl.name = "StatusMarker"
	marker_lbl.text = "★"
	marker_lbl.font_size = 64
	marker_lbl.pixel_size = 0.0044
	marker_lbl.outline_size = 10
	marker_lbl.modulate = Color.from_string(str(def["accent"]), Color("#ffe38c"))
	marker_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker_lbl.visibility_range_end = 46.0
	marker_lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker_lbl.position = Vector3(0.0, 2.30, 0.0)
	root.add_child(marker_lbl)

	var base_tag := "%s · %s" % [str(def["name"]), str(def["title"])]
	var near_tag := "%s  [E 对话]" % str(def["name"])
	var name_lbl := Label3D.new()
	name_lbl.name = "NameLabel"
	name_lbl.text = base_tag
	name_lbl.font_size = 44
	name_lbl.pixel_size = 0.0028
	name_lbl.outline_size = 8
	name_lbl.modulate = Color("#fff6e0")
	name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_lbl.visibility_range_end = 30.0
	name_lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	name_lbl.position = Vector3(0.0, 2.02, 0.0)
	root.add_child(name_lbl)

	_npcs.append({
		"id": npc_id,
		"name": str(def["name"]),
		"title": str(def["title"]),
		"slot_key": str(def.get("slot_key", "")),
		"accent": str(def["accent"]),
		"greet": str(def["greet"]),
		"root": root,
		"anim_root": anim_root,
		"name_lbl": name_lbl,
		"base_tag": base_tag,
		"near_tag": near_tag,
		"base_pos": base_pos,
		"base_yaw": base_yaw,
		"phase": phase,
		"snapped": false,
		"mesh_count": mc,
		"has_collider": true,
	})


func _decorate_hat(anim_root: Node3D, style: String, m_coat: StandardMaterial3D, _m_hair: StandardMaterial3D, m_acc: StandardMaterial3D) -> int:
	var n := 0
	var m_white := _get_mat("hhat_white", Color("#f5f7fb"), 0.85)
	var m_straw := _get_mat("hhat_straw", Color("#dfc178"), 0.88)
	match style:
		"top_hat":
			_add_box(anim_root, Vector3(0.54, 0.04, 0.54), Vector3(0, 1.78, 0), m_coat, false); n += 1
			_add_box(anim_root, Vector3(0.36, 0.22, 0.36), Vector3(0, 1.91, 0), m_coat, false); n += 1
			_add_box(anim_root, Vector3(0.38, 0.05, 0.38), Vector3(0, 1.82, 0), m_acc, false); n += 1
		"captain_cap":
			_add_box(anim_root, Vector3(0.42, 0.12, 0.42), Vector3(0, 1.82, 0.01), m_white, false); n += 1
			_add_box(anim_root, Vector3(0.42, 0.03, 0.16), Vector3(0, 1.77, 0.24), m_coat, false); n += 1
			_add_box(anim_root, Vector3(0.10, 0.06, 0.03), Vector3(0, 1.83, 0.225), m_acc, false); n += 1
		"chef_beret":
			_add_box(anim_root, Vector3(0.46, 0.14, 0.46), Vector3(0, 1.84, 0), m_white, false); n += 1
			_add_box(anim_root, Vector3(0.42, 0.05, 0.26), Vector3(0, 0.90, 0.14), m_white, false); n += 1
		"straw_hat":
			_add_box(anim_root, Vector3(0.64, 0.04, 0.64), Vector3(0, 1.78, 0), m_straw, false); n += 1
			_add_box(anim_root, Vector3(0.38, 0.14, 0.38), Vector3(0, 1.86, 0), m_straw, false); n += 1
			_add_box(anim_root, Vector3(0.40, 0.04, 0.40), Vector3(0, 1.82, 0), m_acc, false); n += 1
		"star_crown":
			_add_box(anim_root, Vector3(0.58, 0.04, 0.58), Vector3(0, 1.78, 0), m_coat, false); n += 1
			_add_box(anim_root, Vector3(0.32, 0.24, 0.32), Vector3(0, 1.92, 0), m_coat, false); n += 1
			_add_box(anim_root, Vector3(0.34, 0.04, 0.34), Vector3(0, 1.82, 0), m_acc, false); n += 1
		"beret_ribbon":
			_add_box(anim_root, Vector3(0.44, 0.10, 0.44), Vector3(0.04, 1.81, -0.01), m_acc, false); n += 1
			_add_box(anim_root, Vector3(0.38, 0.08, 0.30), Vector3(0, 1.38, 0.02), m_acc, false); n += 1
		"safety_cap":
			_add_box(anim_root, Vector3(0.42, 0.11, 0.42), Vector3(0, 1.81, 0), m_acc, false); n += 1
			_add_box(anim_root, Vector3(0.38, 0.03, 0.16), Vector3(0, 1.76, 0.23), m_coat, false); n += 1
		_:
			_add_box(anim_root, Vector3(0.44, 0.06, 0.14), Vector3(0, 1.78, 0.08), m_acc, false); n += 1
	return n


func _decorate_prop(right_arm: Node3D, _anim_root: Node3D, style: String, m_coat: StandardMaterial3D, m_acc: StandardMaterial3D) -> int:
	var n := 0
	var m_wood := _get_mat("hprop_wood", Color("#6a4e37"), 0.85)
	var m_paper := _get_mat("hprop_paper", Color("#f6efe0"), 0.88)
	var m_dark := _get_mat("hprop_dark", Color("#25282e"), 0.72)
	var m_glow := _get_glow_mat("hprop_glow", Color("#ffe396"), Color("#ffbe4f"), 1.6)
	var m_aqua := _get_glow_mat("hprop_aqua", Color("#8af2ff"), Color("#48c6e8"), 1.6)
	match style:
		"director_cane":
			_add_box(right_arm, Vector3(0.05, 1.05, 0.05), Vector3(0, -0.58, 0.14), m_wood, false); n += 1
			_add_box(right_arm, Vector3(0.12, 0.10, 0.12), Vector3(0, -0.05, 0.14), m_acc, false); n += 1
		"star_chart", "blueprint", "passport_book":
			_add_box(right_arm, Vector3(0.24, 0.04, 0.30), Vector3(0.02, -0.50, 0.14), m_coat, false); n += 1
			_add_box(right_arm, Vector3(0.20, 0.02, 0.25), Vector3(0.02, -0.47, 0.14), m_paper, false); n += 1
		"music_baton", "orrery_staff":
			_add_box(right_arm, Vector3(0.04, 0.96, 0.04), Vector3(0, -0.32, 0.15), m_wood, false); n += 1
			_add_box(right_arm, Vector3(0.14, 0.14, 0.14), Vector3(0, 0.18, 0.15), m_glow, false); n += 1
		"signal_lantern", "crystal_bottle":
			_add_box(right_arm, Vector3(0.04, 0.12, 0.04), Vector3(0, -0.56, 0.12), m_wood, false); n += 1
			_add_box(right_arm, Vector3(0.16, 0.20, 0.16), Vector3(0, -0.70, 0.12), m_aqua, false); n += 1
		"retro_camera":
			_add_box(right_arm, Vector3(0.20, 0.14, 0.13), Vector3(0.02, -0.50, 0.11), m_dark, false); n += 1
			_add_box(right_arm, Vector3(0.08, 0.08, 0.08), Vector3(0.02, -0.50, 0.20), m_acc, false); n += 1
		"gelato_cup", "chilled_drink":
			_add_box(right_arm, Vector3(0.11, 0.20, 0.11), Vector3(0, -0.50, 0.12), m_paper, false); n += 1
			_add_box(right_arm, Vector3(0.13, 0.11, 0.13), Vector3(0, -0.36, 0.12), m_aqua, false); n += 1
		_:
			_add_box(right_arm, Vector3(0.18, 0.16, 0.18), Vector3(0, -0.52, 0.12), m_acc, false); n += 1
			_add_box(right_arm, Vector3(0.20, 0.04, 0.20), Vector3(0, -0.43, 0.12), m_glow, false); n += 1
	return n


func _process(delta: float) -> void:
	_time += delta
	var p := _player()
	var pp := p.global_position if p != null else Vector3(99999, 0, 99999)

	if _snap_pending and get_world_3d() != null:
		var any_unsnapped := false
		var space := get_world_3d().direct_space_state
		for d in _npcs:
			if bool(d.get("snapped", false)):
				continue
			var bp: Vector3 = d["base_pos"]
			var q := PhysicsRayQueryParameters3D.create(bp + Vector3(0, 1.8, 0), bp + Vector3(0, -2.5, 0), 1)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var hp: Vector3 = hit["position"]
				d["base_pos"] = Vector3(bp.x, hp.y, bp.z)
				d["snapped"] = true
				var nd := d["root"] as Node3D
				if is_instance_valid(nd):
					nd.position = Vector3(bp.x, hp.y, bp.z)
			else:
				any_unsnapped = true
		if not any_unsnapped or _time > 3.5:
			_snap_pending = false

	_prompt_text = ""
	var nearest_idx := -1
	var nearest_dist := 3.6
	for i in range(_npcs.size()):
		var d := _npcs[i]
		var nd := d["root"] as Node3D
		var ar := d["anim_root"] as Node3D
		var nl := d["name_lbl"] as Label3D
		if not is_instance_valid(nd):
			continue
		if is_instance_valid(ar):
			ar.position.y = sin(_time * 2.1 + float(d["phase"])) * 0.014
		var np := nd.global_position
		var dist_xz := Vector2(pp.x - np.x, pp.z - np.z).length()
		var dy := absf(pp.y - np.y)
		if dist_xz < 7.8 and dy < 3.2:
			var to_p := Vector2(pp.x - np.x, pp.z - np.z)
			if to_p.length_squared() > 0.04:
				var want_yaw := atan2(to_p.x, to_p.y)
				nd.rotation.y = lerp_angle(nd.rotation.y, want_yaw, clampf(delta * 7.5, 0.0, 1.0))
		else:
			nd.rotation.y = lerp_angle(nd.rotation.y, float(d["base_yaw"]), clampf(delta * 3.0, 0.0, 1.0))
		if is_instance_valid(nl):
			nl.text = str(d["near_tag"]) if (dist_xz < 3.6 and dy < 2.6) else str(d["base_tag"])
		if dist_xz < nearest_dist and dy < 2.6:
			nearest_dist = dist_xz
			nearest_idx = i

	var e_down := Input.is_key_pressed(KEY_E)
	var e_just := e_down and not _e_was_down
	_e_was_down = e_down
	if p != null and (bool(p.get_meta("river_cruise_active", false)) or Time.get_ticks_msec() < int(p.get_meta("river_cruise_disembark_until_ms", 0))):
		e_just = false

	if nearest_idx >= 0 and not _is_ui_or_ride_busy():
		var ndict := _npcs[nearest_idx]
		if ndict.has("override_name"):
			_prompt_text = "✦ %s · %s" % [str(ndict["override_name"]), str(ndict.get("override_hint", "按 [E] 互动"))]
		else:
			_prompt_text = "✦ %s · %s · 按 [E] 对话" % [str(ndict["name"]), str(ndict["title"])]
		if e_just:
			_interact_npc(ndict)


func _interact_npc(ndict: Dictionary) -> void:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui == null or not is_instance_valid(sui) or not sui.has_method("open_custom_dialogue"):
		return
	if ndict.has("override_def"):
		var odef: Dictionary = ndict["override_def"]
		var role := str(odef.get("role", "园区使者"))
		var b_lines: Array = odef.get("body_lines", [])
		var act_lbl := str(odef.get("action_label", "确认"))
		var act_cb: Variant = odef.get("action_cb", Callable())
		var ochoices: Array[Dictionary] = []
		if act_cb is Callable and (act_cb as Callable).is_valid():
			ochoices.append({"label": act_lbl, "hint": "执行委托互动", "callback": act_cb})
		sui.call("open_custom_dialogue", {
			"npc_name": str(odef.get("name", role)),
			"npc_title": role,
			"accent_color": str(ndict.get("accent", "#f0c975")),
			"greeting": str(odef.get("greeting", "")),
			"text": "\n".join(b_lines) if not b_lines.is_empty() else str(odef.get("greeting", "")),
			"choices": ochoices,
		})
		return
	sui.call("open_custom_dialogue", _build_dialogue_payload(ndict))


func _build_dialogue_payload(ndict: Dictionary) -> Dictionary:
	var nid := str(ndict["id"])
	var stamp_sum: Dictionary = park_manager.relax.call("get_stamp_summary") if (park_manager != null and is_instance_valid(park_manager.relax)) else {"count": 0, "total": 10}
	var ks_sum: Dictionary = park_manager.relax.call("get_keepsake_summary") if (park_manager != null and is_instance_valid(park_manager.relax)) else {"keepsake_count": 0}
	var body := "%s\n（当前海恩院印章进度 %d/%d 枚 · 限定扭蛋收藏 %d/8 个）" % [
		str(ndict["greet"]), int(stamp_sum.get("count", 0)), int(stamp_sum.get("total", 10)), int(ks_sum.get("keepsake_count", 0))
	]
	var choices: Array[Dictionary] = []

	match nid:
		"luchuan":
			choices = [
				{"label": "领路去逐浪海港（过山车 / 望海灯塔）", "hint": "开启 3D 金色步行导航", "callback": func() -> void: _guide_to("逐浪海港集市", Vector3(668.0, float(heights.get("harbor", 26.5)), 174.0))},
				{"label": "领路去碧波峡谷（水母幻境馆 / 温泉）", "hint": "开启 3D 金色步行导航", "callback": func() -> void: _guide_to("荧光水母水晶幻境馆", Vector3(630.0, float(heights.get("canyon_low", 12.5)), 474.0))},
				{"label": "领路去星穹高地（天象馆 / 飞椅 / 跳楼塔）", "hint": "开启 3D 金色步行导航", "callback": func() -> void: _guide_to("云境星穹日晷广场", Vector3(526.0, float(heights.get("highland", 32.0)), 64.0))},
				{"label": "对接沧溟古坊市 · 市舶漕运签收与南湾渡海", "hint": "海恩南湾水门 ⇄ 沧溟市舶司", "callback": _cb_luchuan_bazaar_cargo},
			]
		"xiyin":
			choices = [
				{"label": "点亮全城「海月水舞星光烟花大秀」", "hint": "立刻腾空绽放", "callback": _cb_trigger_fireworks},
				{"label": "领路前往 2F 巨城云帆单轨总站", "hint": "开启 3D 步行引导", "callback": func() -> void: _guide_to("巨城 2F 单轨总站", Vector3(522.0, float(heights.get("palace", 27.5)) + 16.0, 260.0))},
				{"label": "领路前往海汐冰饮观海阁", "hint": "二楼全景玻璃看海", "callback": func() -> void: _guide_to("海汐冰饮观海阁", Vector3(HaienTerrain.LOUNGE_XZ.x - 12.0, float(heights.get("bay", 4.2)), HaienTerrain.LOUNGE_XZ.y))},
			]
		"lingchao":
			choices = [
				{"label": "试听城堡海风管风琴和弦共鸣", "hint": "奏响祝福旋律", "callback": _cb_play_organ},
				{"label": "领路前往 Zone 1 八音盒童话屋", "hint": "开启 3D 步行引导", "callback": func() -> void: _guide_to("八音盒童话玻璃屋", Vector3(458.0, float(heights.get("fantasy", 23.0)), 142.0))},
				{"label": "领路前往南湾贝壳钢琴步道", "hint": "踩踏会响的十六音阶", "callback": func() -> void: _guide_to("南湾贝壳钢琴步道", Vector3(556.0, float(heights.get("bay", 4.2)), 594.0))},
			]
		"bozhou":
			var b_accent := str(ndict["accent"])
			choices = [
				{"label": "介绍螺旋梯与穿城瀑布拱洞改造", "hint": "了解建筑故事", "callback": func() -> Dictionary: return _cb_bozhou_story(b_accent)},
				{"label": "领路前往主街钟楼 10 间主题店屋", "hint": "开启 3D 步行引导", "callback": func() -> void: _guide_to("海韵钟楼迎宾主街", Vector3(464.0, HaienTerrain.MAIN_MID_Y, 260.0))},
			]
		"zhuzhu":
			choices = [
				{"label": "在艺廊柜台免费抽一枚「海风星光扭蛋」", "hint": "加入个人游园图鉴", "callback": _cb_zhuzhu_draw},
				{"label": "领路前往海恩巨城 1F 正门大厅", "hint": "开启 3D 步行引导", "callback": func() -> void: _guide_to("118m 海恩巨城 1F 大厅", Vector3(536.0, float(heights.get("palace", 27.5)), 260.0))},
			]
		"youzi", "shanhu":
			var d_name := str(ndict["name"])
			choices = [
				{"label": "品尝本日招牌海盐特调饮品", "hint": "清爽海风微甜滋味", "callback": func() -> void: _cb_drink(d_name)},
				{"label": "领路前往海滨沙滩观海躺椅区", "hint": "开启 3D 步行引导", "callback": func() -> void: _guide_to("月牙南湾沙滩躺椅", Vector3(485.0, float(heights.get("south_gate", 3.8)), 600.0))},
			]
		_:
			var o_name := str(ndict["name"])
			var o_title := str(ndict["title"])
			var o_accent := str(ndict["accent"])
			choices = [
				{"label": "开启 3D 金色步行导航前往 118m 巨城", "hint": "无需传送徒步游览", "callback": func() -> void: _guide_to("118m 海恩巨城 1F 大厅", Vector3(536.0, float(heights.get("palace", 27.5)), 260.0))},
				{"label": "开启 3D 金色步行导航前往月亮湾观海阁", "hint": "去 2F 玻璃幕墙看海", "callback": func() -> void: _guide_to("海汐冰饮观海阁", Vector3(HaienTerrain.LOUNGE_XZ.x - 12.0, float(heights.get("bay", 4.2)), HaienTerrain.LOUNGE_XZ.y))},
				{"label": "顺便聊聊附近有什么好逛的", "hint": "聆听园内推荐", "callback": func() -> Dictionary: return _cb_wayfinding_tip(o_name, o_title, o_accent)},
			]

	return {
		"npc_name": str(ndict["name"]),
		"npc_title": str(ndict["title"]),
		"accent_color": str(ndict["accent"]),
		"greeting": str(ndict["greet"]),
		"text": body,
		"choices": choices,
	}


func _cb_trigger_fireworks() -> void:
	if park_manager != null and is_instance_valid(park_manager.relax):
		park_manager.relax.trigger_fireworks(0)
	_toast("✦ 全城海月水舞烟花秀已点亮！")


func _cb_play_organ() -> void:
	if park_manager != null and park_manager.audio != null:
		park_manager.audio.play_fanfare()
	_toast("✦ 三楼潮汐管风琴余音正在中庭轻柔回响~")


func _cb_bozhou_story(accent_col: String) -> Dictionary:
	return {
		"npc_name": "泊舟", "npc_title": "海风总建筑师", "accent_color": accent_col,
		"text": "1F 至 6F 全新改造成 21° 连续斜坡螺旋梯与双侧玻璃护栏，您大可以一气走上 6F 皇冠云台，想下楼时也能从高空直接跳下零拉回！",
	}


func _cb_zhuzhu_draw() -> void:
	if park_manager != null and is_instance_valid(park_manager.relax):
		var gift: String = park_manager.relax.draw_gachapon_keepsake("npc_zhuzhu")
		_toast("✦ 珠珠送出星光扭蛋！获得【%s】" % gift)


func _cb_drink(npc_nm: String) -> void:
	if park_manager != null and park_manager.audio != null:
		park_manager.audio.play_chime(8)
	_toast("✦ %s递来一杯冰镇海盐蓝柑柠檬气泡饮，海风拂面真惬意！" % npc_nm)


func _cb_wayfinding_tip(npc_nm: String, npc_ti: String, accent_col: String) -> Dictionary:
	return {
		"npc_name": npc_nm, "npc_title": npc_ti, "accent_color": accent_col,
		"text": "每个路口现在都立好了多向实景路牌，也可以按 M 打开山海星图点任一地点旁边的「✦ 步行路线指引」，金色箭头会一路带你过去。",
	}


func _cb_luchuan_bazaar_cargo() -> Dictionary:
	var ab: Variant = layer.get("ancient_bazaar") if layer != null else null
	if ab != null and is_instance_valid(ab):
		if ab.has_method("receive_haien_cargo_delivery") and bool(ab.call("receive_haien_cargo_delivery")):
			return {
				"npc_name": "陆川", "npc_title": "海恩院总管", "accent_color": "#7fd6c2",
				"text": "沧溟古坊市的上元彩灯商货我方南湾水门已验讫入库！请返航回南港市舶司向沈渡复命即可领取「市舶铜鱼符」。",
			}
		var snap: Dictionary = ab.call("get_progress_snapshot") if ab.has_method("get_progress_snapshot") else {}
		var act := str(snap.get("cargo_active", ""))
		if act.is_empty():
			_guide_to("海恩院南湾水门游船码头", Vector3(525.0, float(heights.get("bay", 4.2)), 656.0))
			return {
				"npc_name": "陆川", "npc_title": "海恩院总管", "accent_color": "#7fd6c2",
				"text": "南湾水门码头常备画舫游船可直航西南海湾的「沧溟元宵古坊市」（当前作坊藏珍 %d/8 · 市舶通商 %d/4）。已为你开启去南湾码头的金色路标。" % [
					int(snap.get("keepsake_count", 0)), int(snap.get("cargo_done", 0))
				],
			}
	_guide_to("海恩院南湾水门游船码头", Vector3(525.0, float(heights.get("bay", 4.2)), 656.0))
	return {
		"npc_name": "陆川", "npc_title": "海恩院总管", "accent_color": "#7fd6c2",
		"text": "已规划前往南湾水门码头的路线，乘舟西行穿过星海双岛即可抵达西南沧溟古坊市。",
	}


func _guide_to(label: String, pos: Vector3) -> void:
	if layer != null and layer.get("road_guidance") != null and layer.road_guidance.has_method("set_custom_destination"):
		layer.road_guidance.call("set_custom_destination", pos, label)
	_toast("✦ 已规划前往「%s」的 3D 金色步行路线" % label)


func _toast(msg: String) -> void:
	if layer != null and layer.get("story_ui") != null and layer.story_ui.has_method("show_toast"):
		layer.story_ui.call("show_toast", msg)


func _is_ui_or_ride_busy() -> bool:
	if park_manager != null and park_manager.ride_helper != null and park_manager.ride_helper.is_riding():
		return true
	if park_manager != null and is_instance_valid(park_manager.palace) and park_manager.palace.is_modal_open():
		return true
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui != null and is_instance_valid(sui) and sui.has_method("is_blocking_input") and bool(sui.call("is_blocking_input")):
		return true
	var wmap: Variant = layer.get("world_map_ui") if layer != null else null
	if wmap != null and is_instance_valid(wmap) and wmap.has_method("is_open") and bool(wmap.call("is_open")):
		return true
	return false


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, cast_sh: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	parent.add_child(mi)
	return mi


func _get_mat(key: String, col: Color, rough: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = 0.0
	_mat_cache[key] = m
	return m


func _get_glow_mat(key: String, col: Color, emit: Color, energy: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.72
	m.metallic = 0.0
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = energy
	_mat_cache[key] = m
	return m


func _player() -> CharacterBody3D:
	if layer != null:
		return layer.player as CharacterBody3D
	return null
