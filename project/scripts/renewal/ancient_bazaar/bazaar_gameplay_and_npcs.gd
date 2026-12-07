extends Node3D
## 沧溟元宵古坊市 · 7 位纯古风具名 NPC、手提暖光花灯、全 4 项玩法闭环、五声音阶合成器与百宝匣持久化

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const UiTheme = preload("res://scripts/renewal/ui_theme.gd")
const BazaarMats = preload("res://scripts/renewal/ancient_bazaar/bazaar_materials.gd")
const LayoutV3 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")
const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")
const V7Figures = preload("res://scripts/renewal/ancient_bazaar/bazaar_v7_figures.gd")
const V7Play = preload("res://scripts/renewal/ancient_bazaar/bazaar_v7_sound_and_play.gd")
const BazaarStorySystem = preload("res://scripts/renewal/ancient_bazaar/bazaar_story_system.gd")

const SAVE_PATH := "user://save/renewal_v1/ancient_bazaar.json"
const DECK_Y := 1.75
const SEA_Y := -2.4
const SAMPLE_RATE := 22050
const GONG_SHANG_HZ := [523.25, 587.33, 659.25, 783.99, 880.00] # 宫 商 角 徵 羽

const RIDDLES := [
	{"q": "【灯谜一】身披白玉衣，肚藏甜芝麻；十五沸水中，浮起迎万家。（打一上元节食）", "opts": ["元宵", "月饼", "粽子"], "ans": 0},
	{"q": "【灯谜二】有时落在山腰，有时挂在树梢，有时像面圆镜，有时像把镰刀。（打一自然物）", "opts": ["明月", "云霓", "流星"], "ans": 0},
	{"q": "【灯谜三】骨若青竹节，面如素雪宣；怀中生清风，合起细一条。（打一雅器）", "opts": ["折扇", "玉箫", "毛笔"], "ans": 0},
	{"q": "【灯谜四】千峰翠色出越窑，素瓷冰裂水清凉；盛茶不夺碧螺香。（打一名器）", "opts": ["青瓷盏", "铜香炉", "端砚台"], "ans": 0},
	{"q": "【灯谜五】削竹作筒七星孔，横吹一曲落梅风；牧童月下常相伴。（打一古乐器）", "opts": ["竹笛", "古琴", "铜鼓"], "ans": 0},
	{"q": "【灯谜六】轻纱画鹤竹为骨，借得东风上碧霄；一线相牵游春郊。（打一民俗物）", "opts": ["纸鸢", "花轿", "竹筏"], "ans": 0},
	{"q": "【灯谜七】红瓣层层水面开，不生泥淖自盈怀；夜随流水送祈愿。（打一上元灯）", "opts": ["莲花灯", "走马灯", "孔明灯"], "ans": 0},
	{"q": "【灯谜八】飞木凌空跨碧波，无柱悬空连两坊；行人踏月过春河。（打一古坊市景致）", "opts": ["飞虹桥", "望海楼", "古戏台"], "ans": 0},
]

const CARGO_ORDERS := [
	{"id": "cargo_haien", "name": "上元鱼龙彩灯 · 运往东南新港碧湾（东埠水门）", "cargo_kind": "lantern", "target_pos": Vector3(525.0, -2.0, 668.0), "target_label": "东南新港碧湾（东埠水门）", "dock_id": "haien_south_bay"},
	{"id": "cargo_coral", "name": "越窑秘色青瓷 · 运往星海珊瑚岛码头", "cargo_kind": "celadon", "target_pos": Vector3(196.0, -2.0, 398.0), "target_label": "星海珊瑚岛码头", "dock_id": "island_coral"},
	{"id": "cargo_fairy", "name": "吴门云锦绸缎 · 运往云岫仙山海湾码头", "cargo_kind": "silk", "target_pos": Vector3(-644.0, -2.0, 326.0), "target_label": "云岫仙山海湾码头", "dock_id": "island_fairy"},
	{"id": "cargo_forest", "name": "松风茶饼礼匣 · 运往星夜萤火森屿码头", "cargo_kind": "tea", "target_pos": Vector3(-60.0, -2.0, 442.0), "target_label": "星夜萤火森屿码头", "dock_id": "island_forest"},
]

const STAGE_SONGS := {
	"qingping": {"name": "《上元清平调》", "notes": [0, 2, 3, 4, 3, 2, 1, 0, 2, 3, 4, 2, 3, 1, 0]},
	"chunjiang": {"name": "《春江夜月吟》", "notes": [2, 3, 4, 2, 3, 4, 3, 2, 1, 2, 3, 1, 0, 1, 2]},
}

const FOOD_MENU := {
	"hand_teacup": {"name": "碧螺春热茶盏", "cost": 8, "tip": "端起青瓷暖茶边走边啜，竹风徐来"},
	"hand_baozi": {"name": "海鲜鲜汁大包", "cost": 10, "tip": "咬开冒热气的沧溟海鲜包子，鲜香满街"},
	"hand_tanghulu": {"name": "冰糖山楂葫芦", "cost": 8, "tip": "举着晶亮糖葫芦逛灯市，甜润解腻"},
}

const CUSTOM_HANDHELD_MENU := {
	"hand_fish_lantern": {"name": "随身彩绘鱼灯", "cost": 18, "note": "流光灯坊手作 · 入夜漫洒柔光"},
	"hand_rabbit_lantern": {"name": "白绢玉兔宫灯", "cost": 18, "note": "上元巧工兔灯 · 夜行照路明朗"},
	"hand_lotus_lantern": {"name": "翠瓣荷花提灯", "cost": 18, "note": "清雅水荷竹骨 · 水岸夜游尤宜"},
	"hand_fan": {"name": "题诗洒金折扇", "cost": 12, "note": "轻摇清风 · 曲水茶苑同款雅器"},
	"hand_sachet": {"name": "兰草百花香囊", "cost": 12, "note": "青囊鎏丝 · 街头偶遇货郎可得"},
	"hand_umbrella": {"name": "朱漆油纸花伞", "cost": 16, "note": "海滨晴雨相伴 · 江南手作油伞"},
}

var layer: Node
var terrain: Node3D
var arch: Node3D
var festival: Node3D
var mats: Dictionary = {}

var _npcs: Array[Dictionary] = []
var _npc_by_id: Dictionary = {}
var _story_sys := BazaarStorySystem.new()
var _wangchao_drum_pos := Vector3(-10.0, 12.55, 343.4)
var _riddle_nodes: Array[Dictionary] = []
var _lotus_spots := [
	Vector3(50.0, 1.75, 356.2),
	Vector3(47.2, 1.75, 356.4),
	Vector3(53.2, 1.75, 356.2),
	Vector3(-8.0, 1.75, 354.2),
]
var _lantern_shop_pos := Vector3(-20.2, 1.75, 252.0)
var _silk_shop_pos := Vector3(-11.0, 1.75, 252.0)
var _touhu_stand_pos := Vector3(13.5, 1.75, 257.0)
var _stage_stand_pos := Vector3(-10.0, 1.75, 336.0)
var _pillar_pos := Vector3(13.5, 1.75, 329.0)
var _moon_stage_pos := Vector3(-150.0, 1.75, 456.0)
var _food_hall_pos := Vector3(-195.0, 1.75, 294.0)
var _bamboo_tea_pos := Vector3(-180.5, 2.25, 205.0)
var _soundscape: Dictionary = {}
var _seat_first_person := true
var _v_was := false
var _x_was := false
var _last_stowed_item := "hand_fish_lantern"
var _current_indoor_id := ""

# 玩家随身手提花灯挂件
var _hand_lantern_node: Node3D
var _hand_lantern_attached_arm := false
var _hand_lantern_light: OmniLight3D

# 入座观景态
var _seated_spot: Dictionary = {}
var _seat_cam_yaw := 0.0
var _seat_cam_pitch := -0.14
var _seat_cam: Camera3D

# 投壶微游戏状态
var _touhu_active := false
var _touhu_mode := "pot" # "pot" or "vase"
var _touhu_aim_yaw := 0.0
var _touhu_power := 0.55
var _touhu_charging := false
var _touhu_charge_dir := 1.0
var _touhu_proj: MeshInstance3D
var _touhu_proj_pos := Vector3.ZERO
var _touhu_proj_vel := Vector3.ZERO
var _touhu_proj_flying := false

# 古戏台五音跟奏状态
var _stage_active := false
var _stage_song_id := "qingping"
var _stage_seq: Array = []
var _stage_idx := 0
var _stage_hits := 0

# UI 浮层
var _game_ui: CanvasLayer
var _touhu_panel: PanelContainer
var _touhu_label: Label
var _stage_panel: PanelContainer
var _stage_label: Label
var _stage_seq_label: Label

# 音频合成
var _sfx: AudioStreamPlayer
var _note_wavs: Array[AudioStreamWAV] = []
var _hit_wav: AudioStreamWAV
var _cheer_wav: AudioStreamWAV

# 持久化进度
var state := {
	"hand_lantern": false,
	"touhu_hits": 0,
	"lotus_released": 0,
	"riddles_solved": [],
	"cargo_completed": [],
	"active_cargo": "",
	"active_cargo_delivered": false,
	"stage_cleared": [],
	"keepsakes": [],
	"prosperity_tier": 0,
	"tongbao": 60,
	"handheld_item": "",
	"owned_handhelds": [],
	"eaten_items": [],
	"journal_checks": [],
	"peddler_purchases": [],
	"story_steps_done": [],
	"story_tokens": [],
	"story_active_step": "step_1_shendu",
	"story_completed": false,
	"story_drum_rung": false,
}

var _prompt_text := ""
var _e_was := false
var _time := 0.0
var _night_f := 0.0
var _near_kind := ""
var _near_data: Variant = null


func setup(owner_layer: Node, p_terrain: Node3D, p_arch: Node3D, p_festival: Node3D, p_mats: Dictionary) -> void:
	layer = owner_layer
	terrain = p_terrain
	arch = p_arch
	festival = p_festival
	mats = p_mats
	_load_state()
	_build_audio()
	_soundscape = V7Play.build_soundscape(self)
	_build_npcs()
	_build_riddle_lanterns()
	_build_game_ui()
	_build_hand_lantern()
	_sync_world_visuals()
	call_deferred("migrate_legacy_player_spawn")


func _build_audio() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "BazaarAudioPlayer"
	_sfx.volume_db = -7.0
	add_child(_sfx)


func _ensure_audio_wavs() -> void:
	if not _note_wavs.is_empty():
		return
	for hz in GONG_SHANG_HZ:
		_note_wavs.append(_make_guzheng_wav(float(hz), 0.45))
	_hit_wav = _make_guzheng_wav(1046.5, 0.25)
	_cheer_wav = _make_chord_wav([523.25, 659.25, 783.99, 1046.50], 0.90)


func _make_guzheng_wav(freq: float, dur: float) -> AudioStreamWAV:
	var n := int(float(SAMPLE_RATE) * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 5.2) * minf(1.0, t / 0.012)
		var s := sin(TAU * freq * t) * 0.65 + sin(TAU * freq * 2.0 * t) * 0.24 + sin(TAU * freq * 3.0 * t) * 0.10
		var v := clampi(int(s * env * 0.32 * 32767.0), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SAMPLE_RATE
	w.data = data
	return w


func _make_chord_wav(freqs: Array, dur: float) -> AudioStreamWAV:
	var n := int(float(SAMPLE_RATE) * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 2.4) * minf(1.0, t / 0.025)
		var s := 0.0
		for f in freqs:
			s += sin(TAU * float(f) * t)
		s /= maxf(1.0, float(freqs.size()))
		var v := clampi(int(s * env * 0.34 * 32767.0), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SAMPLE_RATE
	w.data = data
	return w


func _play_note(idx: int) -> void:
	_ensure_audio_wavs()
	if _sfx != null and not _note_wavs.is_empty():
		_sfx.stream = _note_wavs[posmod(idx, _note_wavs.size())]
		_sfx.play()


func _play_cheer() -> void:
	_ensure_audio_wavs()
	if _sfx != null and _cheer_wav != null:
		_sfx.stream = _cheer_wav
		_sfx.play()


func _build_npcs() -> void:
	# 9 位纯古风具名 NPC（6 位重点剧情名宿跨 1F/2F/3F 落位 + 3 位功能 NPC，全员对齐大陆 1.78~2.12m 体量与专属古风主题）
	_npcs.clear()
	_npc_by_id.clear()
	_story_sys.ensure_loaded()

	var lws := LayoutV3.find_building_by_role("lantern_workshop_v6")
	if lws.is_empty():
		lws = LayoutV3.find_building_by_role("lantern_shop_2f")
	var lumingzhan_pos := Vector3(29.0, DECK_Y + 5.60, 324.4)
	var lumingzhan_yaw := PI
	if not lws.is_empty():
		_lantern_shop_pos = LayoutV3.building_xf(lws, Vector3(1.2, 0.0, float(lws["depth"]) * 0.5 + 1.8)).origin
		lumingzhan_pos = LayoutV3.building_xf(lws, Vector3(0.2, 5.60, 1.6)).origin
		lumingzhan_yaw = float(lws.get("yaw", PI))

	var silk := LayoutV3.find_building_by_role("cloth_shop_v6")
	if silk.is_empty():
		silk = LayoutV3.find_building_by_role("silk_shop_2f")
	var wenniangzi_pos := Vector3(-31.8, DECK_Y + 5.60, 294.8)
	var wenniangzi_yaw := PI * 0.25
	if not silk.is_empty():
		_silk_shop_pos = LayoutV3.building_xf(silk, Vector3(-1.5, 0.0, float(silk["depth"]) * 0.5 + 1.8)).origin
		wenniangzi_pos = LayoutV3.building_xf(silk, Vector3(-0.8, 5.60, 2.2)).origin
		wenniangzi_yaw = float(silk.get("yaw", PI * 0.5)) - PI * 0.25
	else:
		_silk_shop_pos = Vector3(-20.0, DECK_Y, 288.0)

	var ws_hall := LayoutV3.find_building_by_role("workshop_keepsake_1f")
	var wh_p := LayoutV3.building_xf(ws_hall, Vector3(0.0, 0.0, float(ws_hall["depth"]) * 0.5 + 1.8)).origin if not ws_hall.is_empty() else Vector3(13.5, LayoutV3.DECK_Y_UPPER, 187.4)

	var wc_b := LayoutV3.find_building_by_role("wangchao_tavern_v6")
	if not wc_b.is_empty():
		_wangchao_drum_pos = LayoutV3.building_xf(wc_b, Vector3(0.0, 10.80, -3.4)).origin

	_pillar_pos = Vector3(10.5, DECK_Y, 321.5)
	_touhu_stand_pos = Vector3(13.5, DECK_Y, 257.0)
	_stage_stand_pos = Vector3(-11.2, DECK_Y, 336.0)

	var placements := {
		"shendu":       {"pos": Vector3(-157.8, DECK_Y + 0.12, 305.2), "yaw": PI * 0.5},
		"songdachu":    {"pos": Vector3(-195.0, DECK_Y + 0.12, 298.8), "yaw": PI},
		"wenniangzi":   {"pos": wenniangzi_pos, "yaw": wenniangzi_yaw},
		"lumingzhan":   {"pos": lumingzhan_pos, "yaw": lumingzhan_yaw},
		"guqingcha":    {"pos": Vector3(-202.8, LayoutV3.DECK_Y_BAMBOO + 5.40, 206.3), "yaw": 0.0},
		"liuqingyi":    {"pos": Vector3(-146.6, DECK_Y + 6.40, 421.6), "yaw": 0.0},
		"huoxiaochuan": {"pos": Vector3(15.2, DECK_Y, 257.0), "yaw": -PI * 0.5},
		"zhoujiangshi": {"pos": wh_p, "yaw": 0.0},
		"bairanweng":   {"pos": Vector3(14.0, DECK_Y, 321.5), "yaw": -PI * 0.25},
	}

	var defs := _story_sys.get_npc_defs()
	for i in range(defs.size()):
		var d: Dictionary = defs[i]
		var nid := str(d.get("id", ""))
		if placements.has(nid):
			var pl: Dictionary = placements[nid]
			d["pos"] = pl["pos"]
			d["yaw"] = float(pl["yaw"])
			d["greet"] = _story_sys.get_time_greeting(nid, _night_f)
			_spawn_one_npc(d, float(i) * 0.72)
	_refresh_npc_markers()


func _spawn_one_npc(def: Dictionary, phase: float) -> void:
	var nid := str(def["id"])
	var root := Node3D.new()
	root.name = "BazaarNPC_" + nid
	var bp: Vector3 = def["pos"]
	root.position = bp
	root.rotation.y = float(def["yaw"])
	add_child(root)

	var anim := Node3D.new()
	anim.name = "Anim"
	root.add_child(anim)

	var rig := V7Figures.spawn_hero_npc(anim, def)

	# Layer-2 防穿模细柱碰撞（与大陆 npc_story.gd 一致，且不触发摄像机回弹）
	var col := StaticBody3D.new()
	col.name = "NpcCollider"
	col.collision_layer = 2
	col.collision_mask = 0
	var csh := CylinderShape3D.new()
	csh.radius = 0.35
	csh.height = 1.75
	var ccs := CollisionShape3D.new()
	ccs.shape = csh
	ccs.position = Vector3(0.0, 0.88, 0.0)
	col.add_child(ccs)
	root.add_child(col)

	var hat_k := str(def.get("hat", ""))
	var lbl_y := 2.34 if hat_k == "opera_crown" else (2.26 if hat_k in ["chef_hat", "official_cap", "futou", "bamboo_bun"] else 2.16)
	var base_tag := "%s · %s" % [str(def["name"]), str(def["title"])]
	var near_tag := "%s  [E 对话]" % str(def["name"])
	var lbl := Label3D.new()
	lbl.name = "NameLabel"
	lbl.text = base_tag
	lbl.font_size = 44
	lbl.pixel_size = 0.0028
	lbl.outline_size = 8
	lbl.modulate = Color("#fff6e0")
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.visibility_range_end = 28.0
	lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lbl.position = Vector3(0.0, lbl_y, 0.0)
	root.add_child(lbl)

	var marker_base_y := lbl_y + 0.30
	var marker := Label3D.new()
	marker.name = "StatusMarker"
	marker.text = ""
	marker.font_size = 70
	marker.pixel_size = 0.0046
	marker.outline_size = 12
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.visibility_range_end = 48.0
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.position = Vector3(0.0, marker_base_y, 0.0)
	root.add_child(marker)

	var rec := def.duplicate(true)
	rec["root"] = root
	rec["anim"] = anim
	rec["rig"] = rig
	rec["lbl"] = lbl
	rec["marker"] = marker
	rec["marker_base_y"] = marker_base_y
	rec["base_tag"] = base_tag
	rec["near_tag"] = near_tag
	rec["phase"] = phase
	_npcs.append(rec)
	_npc_by_id[nid] = rec


func _refresh_npc_markers() -> void:
	for rec in _npcs:
		var marker := rec.get("marker", null) as Label3D
		if not is_instance_valid(marker):
			continue
		var mk: Dictionary = _story_sys.get_npc_marker(str(rec["id"]), state)
		var txt := str(mk.get("text", ""))
		marker.text = txt
		marker.visible = not txt.is_empty()
		marker.modulate = mk.get("color", Color("#ffd95c")) as Color


func _build_riddle_lanterns() -> void:
	# 8 盏纯古典走马灯谜实体悬灯柱（错落摆放在五道横巷路缘旁侧，中心净空留给鱼灯巡游与行人）
	var raw_xz := [
		Vector2(-11.8, 198.8), Vector2(38.8, 203.2),
		Vector2(-11.8, 274.2), Vector2(13.5, 273.8),
		Vector2(38.8, 278.5), Vector2(-20.2, 321.5),
		Vector2(38.8, 321.5), Vector2(57.2, 353.5),
	]
	var positions: Array[Vector3] = []
	for xz in raw_xz:
		positions.append(Vector3(xz.x, LayoutV3.deck_y_at_xz(xz), xz.y))
	var mb := BazaarMats.BazaarMeshLib.new()
	_riddle_nodes.clear()
	for i in range(RIDDLES.size()):
		var p: Vector3 = positions[i]
		mb.begin("timber_red")
		mb.box(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 1.15, 0.0)), Vector3(0.14, 2.30, 0.14))
		mb.begin("gold_bronze")
		mb.box(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 2.26, 0.0)), Vector3(0.36, 0.07, 0.36))
		mb.begin("lantern_riddle")
		mb.box(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 1.94, 0.0)), Vector3(0.34, 0.42, 0.34))

		var lbl := Label3D.new()
		lbl.text = "灯谜 · 第%d盏" % (i + 1)
		lbl.font_size = 34
		lbl.pixel_size = 0.0028
		lbl.outline_size = 5
		lbl.modulate = Color("#ffd984")
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.visibility_range_end = 10.0
		lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lbl.position = p + Vector3(0.0, 2.55, 0.0)
		add_child(lbl)

		_riddle_nodes.append({"idx": i, "pos": p, "lbl": lbl})

	var mi := MeshInstance3D.new()
	mi.name = "BazaarRiddleLanternStands"
	mi.mesh = mb.build(mats)
	BazaarMats.tag_mesh(mi, 420.0, false)
	add_child(mi)


func _build_game_ui() -> void:
	_game_ui = CanvasLayer.new()
	_game_ui.name = "BazaarMinigameUI"
	_game_ui.layer = 22
	add_child(_game_ui)

	# 投壶游艺浮层
	_touhu_panel = PanelContainer.new()
	_touhu_panel.visible = false
	_touhu_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_touhu_panel.offset_left = -290.0
	_touhu_panel.offset_right = 290.0
	_touhu_panel.offset_top = -170.0
	_touhu_panel.offset_bottom = -28.0
	UiTheme.style_panel(_touhu_panel, "parchment")
	_game_ui.add_child(_touhu_panel)
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 8)
	_touhu_panel.add_child(tvb)
	_touhu_label = Label.new()
	_touhu_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_touhu_label.add_theme_font_size_override("font_size", 15)
	_touhu_label.add_theme_color_override("font_color", UiTheme.COL_INK)
	tvb.add_child(_touhu_label)
	var thb := HBoxContainer.new()
	thb.alignment = BoxContainer.ALIGNMENT_CENTER
	thb.add_theme_constant_override("separation", 10)
	tvb.add_child(thb)
	for pair in [
		["切靶：投壶 / 青瓷瓶", func() -> void: _touhu_mode = "vase" if _touhu_mode == "pot" else "pot"],
		["投掷一矢 [Space]", func() -> void: _launch_touhu_projectile()],
		["收矢离场 [Esc]", func() -> void: _close_touhu()],
	]:
		var b := Button.new()
		b.text = str(pair[0])
		UiTheme.style_button(b, "secondary")
		b.pressed.connect(pair[1])
		thb.add_child(b)

	# 五音古戏台跟奏浮层
	_stage_panel = PanelContainer.new()
	_stage_panel.visible = false
	_stage_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_stage_panel.offset_left = -330.0
	_stage_panel.offset_right = 330.0
	_stage_panel.offset_top = -205.0
	_stage_panel.offset_bottom = -28.0
	UiTheme.style_panel(_stage_panel, "parchment")
	_game_ui.add_child(_stage_panel)
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 8)
	_stage_panel.add_child(svb)
	_stage_label = Label.new()
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_label.add_theme_font_size_override("font_size", 16)
	_stage_label.add_theme_color_override("font_color", UiTheme.COL_INK)
	svb.add_child(_stage_label)
	_stage_seq_label = Label.new()
	_stage_seq_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_seq_label.add_theme_font_size_override("font_size", 20)
	_stage_seq_label.add_theme_color_override("font_color", Color("#8a261f"))
	svb.add_child(_stage_seq_label)
	var shb := HBoxContainer.new()
	shb.alignment = BoxContainer.ALIGNMENT_CENTER
	shb.add_theme_constant_override("separation", 8)
	svb.add_child(shb)
	var tone_names := ["[1] 宫", "[2] 商", "[3] 角", "[4] 徵", "[5] 羽"]
	for ni in range(5):
		var b := Button.new()
		b.text = tone_names[ni]
		UiTheme.style_button(b, "gold_pill")
		b.pressed.connect(func() -> void: _hit_stage_note(ni))
		shb.add_child(b)
	var sq_btn := Button.new()
	sq_btn.text = "停奏 [Esc]"
	UiTheme.style_button(sq_btn, "secondary")
	sq_btn.pressed.connect(_close_stage_game)
	shb.add_child(sq_btn)


func _build_hand_lantern() -> void:
	_hand_lantern_node = Node3D.new()
	_hand_lantern_node.name = "PlayerHandheldLantern"
	_hand_lantern_node.visible = bool(state.get("hand_lantern", false))

	var mb := BazaarMats.BazaarMeshLib.new()
	mb.begin("timber_dark")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.50, 0.24)), Vector3(0.04, 0.04, 0.42))
	mb.begin("timber_red")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.58, 0.42)), Vector3(0.18, 0.05, 0.18))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.82, 0.42)), Vector3(0.18, 0.05, 0.18))
	mb.begin("lantern_warm")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.70, 0.42)), Vector3(0.16, 0.20, 0.16))
	var mi := MeshInstance3D.new()
	mi.mesh = mb.build(mats)
	BazaarMats.tag_mesh(mi, 120.0, false)
	_hand_lantern_node.add_child(mi)

	_hand_lantern_light = OmniLight3D.new()
	_hand_lantern_light.position = Vector3(0.0, -0.70, 0.44)
	_hand_lantern_light.light_color = Color("#ffcf74")
	_hand_lantern_light.light_energy = 1.4
	_hand_lantern_light.omni_range = 8.0
	_hand_lantern_light.shadow_enabled = false
	_hand_lantern_node.add_child(_hand_lantern_light)

	_try_attach_hand_lantern()


func _try_attach_hand_lantern() -> void:
	if _hand_lantern_attached_arm or _hand_lantern_node == null or layer == null or layer.player == null:
		return
	var arms: Variant = layer.player.get("arms")
	if arms is Array and (arms as Array).size() >= 2 and (arms as Array)[1] is Node3D:
		var arm_r: Node3D = (arms as Array)[1]
		if _hand_lantern_node.get_parent() != null:
			_hand_lantern_node.get_parent().remove_child(_hand_lantern_node)
		arm_r.add_child(_hand_lantern_node)
		_hand_lantern_node.position = Vector3(0.0, 0.0, 0.0)
		_hand_lantern_attached_arm = true
		var init_item := str(state.get("handheld_item", ""))
		if init_item.is_empty() and bool(state.get("hand_lantern", false)):
			init_item = "hand_fish_lantern"
		if not init_item.is_empty():
			V7Play.apply_right_hand_prop(layer.player, _hand_lantern_node, init_item, _hand_lantern_light, _night_f)
	elif _hand_lantern_node.get_parent() == null:
		layer.player.add_child(_hand_lantern_node)
		_hand_lantern_node.position = Vector3(0.32, 1.32, -0.25)


func toggle_hand_lantern(force_val: int = -1) -> bool:
	var on := not bool(state.get("hand_lantern", false)) if force_val < 0 else (force_val > 0)
	state["hand_lantern"] = on
	var item_id := _last_stowed_item if on else ""
	if item_id.is_empty():
		item_id = "hand_fish_lantern"
	state["handheld_item"] = item_id
	_try_attach_hand_lantern()
	if layer != null and layer.player != null:
		V7Play.apply_right_hand_prop(layer.player, _hand_lantern_node, item_id, _hand_lantern_light, _night_f)
	_save_state()
	_toast("✦ 已提起流光坊暖光纸宫灯" if on else "✦ 已收起手提小物" if force_val < 0 else "")
	return on


func equip_handheld_item(item_id: String, record_journal: String = "custom_craft") -> void:
	if not item_id.is_empty():
		_last_stowed_item = item_id
	state["handheld_item"] = item_id
	state["hand_lantern"] = (item_id in ["hand_fish_lantern", "hand_rabbit_lantern", "hand_lotus_lantern"])
	var owned: Array = state.get("owned_handhelds", [])
	if not item_id.is_empty() and item_id not in owned:
		owned.append(item_id)
		state["owned_handhelds"] = owned
	_try_attach_hand_lantern()
	if layer != null and layer.player != null:
		V7Play.apply_right_hand_prop(layer.player, _hand_lantern_node, item_id, _hand_lantern_light, _night_f)
	if not record_journal.is_empty():
		_record_journal_milestone(record_journal)
	_recompute_prosperity_and_save()


func consume_food_or_drink(item_id: String) -> void:
	if not FOOD_MENU.has(item_id):
		return
	var fd: Dictionary = FOOD_MENU[item_id]
	var cost := int(fd["cost"])
	var cur_coin := int(state.get("tongbao", 0))
	if cur_coin >= cost:
		state["tongbao"] = cur_coin - cost
	var eaten: Array = state.get("eaten_items", [])
	if item_id not in eaten:
		eaten.append(item_id)
		state["eaten_items"] = eaten
	equip_handheld_item(item_id, "eat_drink")
	V7Play.play_coin_sfx(_soundscape)
	_toast("✦ %s（右手端持中 · 按 [X] 收起）" % str(fd["tip"]))


func _earn_tongbao(delta_coin: int, journal_key: String = "") -> void:
	state["tongbao"] = maxi(0, int(state.get("tongbao", 0)) + delta_coin)
	if not journal_key.is_empty():
		_record_journal_milestone(journal_key)
	V7Play.play_coin_sfx(_soundscape)
	_recompute_prosperity_and_save()


func _record_journal_milestone(key: String) -> void:
	if key.is_empty():
		return
	var jc: Array = state.get("journal_checks", [])
	if key not in jc:
		jc.append(key)
		state["journal_checks"] = jc
		_toast("✦ 《上元逛街手账》打卡（%d / 5 项）· 坊市繁华度提升！" % jc.size())


func _plain_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


var _sector_awake := true

func set_sector_awake(awake: bool) -> void:
	_sector_awake = awake


func _process(delta: float) -> void:
	_time += delta
	_try_attach_hand_lantern()
	var p := layer.player as Node3D if layer != null else null
	if p != null:
		p.set_meta("bazaar_modal_open", is_modal_open())
		_current_indoor_id = V7Play.update_indoor_camera_zone(p, arch)
		V7Play.tick_soundscape(_soundscape, p, delta)
	if _hand_lantern_light != null:
		var cur_item := str(state.get("handheld_item", ""))
		var is_lan := (cur_item in ["hand_fish_lantern", "hand_rabbit_lantern", "hand_lotus_lantern"]) or (cur_item.is_empty() and bool(state.get("hand_lantern", false)))
		_hand_lantern_light.visible = is_lan and (_night_f > 0.12)
		_hand_lantern_light.light_energy = 1.05 + _night_f * 1.4
	if not _sector_awake and _seated_spot.is_empty() and not _touhu_active and not _stage_active:
		_prompt_text = ""
		return

	_update_npcs_anim(delta)
	_update_touhu_motion(delta)
	_update_cargo_arrival()
	_update_seated_view(delta)
	_update_proximity_and_input()


func _update_npcs_anim(delta: float) -> void:
	var p := layer.player as Node3D if layer != null else null
	var pp := p.global_position if p != null else Vector3(99999, 0, 99999)
	for rec in _npcs:
		var root := rec["root"] as Node3D
		var anim := rec["anim"] as Node3D
		var bp: Vector3 = rec["pos"]
		var ph := float(rec["phase"])
		anim.position.y = sin(_time * 2.2 + ph) * 0.025
		var marker := rec.get("marker", null) as Label3D
		if is_instance_valid(marker) and marker.visible:
			marker.position.y = float(rec.get("marker_base_y", 2.46)) + sin(_time * 3.1 + ph) * 0.07
		var dx := pp.x - bp.x
		var dz := pp.z - bp.z
		var dy := absf(pp.y - bp.y)
		var dist2 := dx * dx + dz * dz
		var lbl := rec.get("lbl", null) as Label3D
		if is_instance_valid(lbl):
			lbl.text = str(rec["near_tag"]) if (dist2 < 14.44 and dy < 2.8) else str(rec["base_tag"])
		if dist2 < 60.84 and dy < 2.8 and dist2 > 0.04:
			var want := atan2(dx, dz)
			root.rotation.y = lerp_angle(root.rotation.y, want, clampf(delta * 6.0, 0.0, 1.0))
		else:
			root.rotation.y = lerp_angle(root.rotation.y, float(rec["yaw"]), clampf(delta * 3.0, 0.0, 1.0))


func _update_proximity_and_input() -> void:
	_prompt_text = ""
	_near_kind = ""
	_near_data = null

	if _is_ui_busy():
		return
	var p := layer.player as Node3D if layer != null else null
	if p == null:
		return
	if bool(p.get_meta("river_cruise_active", false)) or Time.get_ticks_msec() < int(p.get_meta("river_cruise_disembark_until_ms", 0)):
		return

	var pp := p.global_position
	var x_down := Input.is_key_pressed(KEY_X)
	var x_just := x_down and not _x_was
	_x_was = x_down
	if x_just:
		if not str(state.get("handheld_item", "")).is_empty():
			_last_stowed_item = str(state["handheld_item"])
			equip_handheld_item("", "")
			_toast("✦ 已收起手中随身食饮/古风小物（再按 [X] 取出）")
		else:
			equip_handheld_item(_last_stowed_item, "")
			_toast("✦ 已取出手中上元随身小物")

	var e_down := Input.is_key_pressed(KEY_E)
	var e_just := e_down and not _e_was
	_e_was = e_down

	# 0. 入座观景状态优先处理视角切换 [V] 与起身 [E]/[Space]
	if not _seated_spot.is_empty():
		var v_down := Input.is_key_pressed(KEY_V)
		var v_just := v_down and not _v_was
		_v_was = v_down
		if v_just:
			_seat_first_person = not _seat_first_person
			V7Play.set_player_visual_visible(layer.player, not _seat_first_person)
		_prompt_text = "✦ %s · %s观演（鼠标/AD 环视 · [V] 切换视角 · [E]/[Space] 起身）" % [str(_seated_spot["name"]), "第一人称" if _seat_first_person else "第三人称"]
		if e_just or Input.is_key_pressed(KEY_SPACE):
			_leave_seat()
		return
	_v_was = Input.is_key_pressed(KEY_V)

	# 1. 投壶/五音进行中屏蔽普通站立交互
	if _touhu_active or _stage_active:
		return

	# 2. 查最近可交互点（含楼层高度差防串层判定 |dy| < 2.8m！）
	var best_d := 4.4
	# (a) 9 位具名 NPC（6 位重点剧情名宿 + 3 位功能 NPC）
	for rec in _npcs:
		var rpos: Vector3 = rec["pos"] as Vector3
		if absf(pp.y - rpos.y) > 2.8:
			continue
		var d := pp.distance_to(rpos)
		if d < best_d:
			best_d = d
			_near_kind = "npc"
			_near_data = rec
			_prompt_text = "✦ %s（%s）· 按 [E] 对话" % [str(rec["name"]), str(rec["title"])]

	# (a2) V8 二三层专属室内互动点（望潮 3F 大更鼓 / 云锦 2F 配饰台 / 流光 2F 千灯工案 / 竹苑 2F 沉香炉 / 百工 2F 营造志案）
	if arch != null and arch.has_method("get_interactive_doors"):
		for dr_v in (arch.call("get_interactive_doors") as Array):
			var dr := dr_v as Dictionary
			var role := str(dr.get("role", ""))
			if not (role in ["wangchao_drum_3f", "cloth_accessories_2f", "lantern_custom_table_2f", "bamboo_incense_2f", "baigong_chronicle_2f"]):
				continue
			var dpos: Vector3 = dr.get("pos", Vector3.ZERO) as Vector3
			if absf(pp.y - dpos.y) > 2.6:
				continue
			var dd := pp.distance_to(dpos)
			if dd < 4.2 and dd < best_d:
				best_d = dd
				_near_kind = role
				_near_data = dr
				match role:
					"wangchao_drum_3f":
						_prompt_text = "✦ 望潮摘星阁 · 宋韵大更鼓 · 按 [E] 鸣鼓祈福并启上元灯潮"
					"cloth_accessories_2f":
						_prompt_text = "✦ 云锦绣房二层配饰台 · 按 [E] 挑选折扇 / 香囊 / 朱漆油纸伞"
					"lantern_custom_table_2f":
						_prompt_text = "✦ 千灯阁二层定制工案 · 按 [E] 定制六款上元随身小物"
					"bamboo_incense_2f":
						_prompt_text = "✦ 望月茶亭二层沉香炉 · 按 [E] 焚香烹茗听竹风"
					"baigong_chronicle_2f":
						_prompt_text = "✦ 百工藏珍二层营造志案 · 按 [E] 阅览《沧溟百工营造录》"

	# (b) 司夜祈灯柱
	var pillar_p := _pillar_pos
	if absf(pp.y - pillar_p.y) < 2.8 and pp.distance_to(pillar_p) < best_d:
		best_d = pp.distance_to(pillar_p)
		_near_kind = "pillar"
		_prompt_text = "✦ 司夜祈灯柱 · 按 [E] 切换「晴昼早市 / 暮色初灯 / 元宵星夜」"

	# (c) 流光坊 1F「随身花灯定制台」& 取灯台
	var custom_tbl: Vector3 = arch.call("get_lantern_custom_table_pos") if (arch != null and arch.has_method("get_lantern_custom_table_pos")) else Vector3(24.2, DECK_Y, 326.0)
	if absf(pp.y - custom_tbl.y) < 2.6 and pp.distance_to(custom_tbl) < 4.0 and pp.distance_to(custom_tbl) < best_d:
		best_d = pp.distance_to(custom_tbl)
		_near_kind = "custom_craft"
		_prompt_text = "✦ 流光花灯定制台 · 按 [E] 定制手提鱼灯/兔灯/荷灯/折扇/油纸伞"
	elif absf(pp.y - _lantern_shop_pos.y) < 2.8 and pp.distance_to(_lantern_shop_pos) < best_d:
		best_d = pp.distance_to(_lantern_shop_pos)
		_near_kind = "hand_lantern"
		_prompt_text = "✦ 流光花灯坊 · 按 [E] %s手提暖光花灯" % ("收起" if bool(state["hand_lantern"]) else "领取")

	# (c2) 3 位巡街货郎担偶遇
	if festival != null and festival.has_method("get_mobile_peddlers"):
		for pe_v in (festival.call("get_mobile_peddlers") as Array):
			var pe := pe_v as Dictionary
			var ppos: Vector3 = pe.get("pos", Vector3.ZERO) as Vector3
			if absf(pp.y - ppos.y) > 2.8:
				continue
			var d_ped := pp.distance_to(ppos)
			if d_ped < 4.2 and d_ped < best_d:
				best_d = d_ped
				_near_kind = "peddler"
				_near_data = pe
				_prompt_text = "✦ 偶遇%s · 按 [E] 查看担上限定古风奇珍" % str(pe.get("title", "巡街货郎"))

	# (c3) 百味大食坊 / 沿街美食蒸笼摊 / 曲水茶苑（现点现吃/持茶走吃）
	if absf(pp.y - _food_hall_pos.y) < 2.8 and pp.distance_to(_food_hall_pos) < 5.0 and pp.distance_to(_food_hall_pos) < best_d:
		best_d = pp.distance_to(_food_hall_pos)
		_near_kind = "food_menu"
		_prompt_text = "✦ 百味潮汐大食坊 · 按 [E] 品尝鲜肉包子/碧螺春茶/冰糖葫芦（[X] 收起）"
	elif absf(pp.y - _bamboo_tea_pos.y) < 2.8 and pp.distance_to(_bamboo_tea_pos) < 4.5 and pp.distance_to(_bamboo_tea_pos) < best_d:
		best_d = pp.distance_to(_bamboo_tea_pos)
		_near_kind = "food_menu"
		_prompt_text = "✦ 浮翠竹林曲水茶苑 · 按 [E] 端持清茶赏锦鲤"
	elif arch != null and arch.has_method("get_steamer_spots"):
		for sp_st in (arch.call("get_steamer_spots") as Array):
			var stp: Vector3 = sp_st as Vector3
			if absf(pp.y - stp.y) > 2.6:
				continue
			var d_st := pp.distance_to(stp)
			if d_st < 3.4 and d_st < best_d:
				best_d = d_st
				_near_kind = "food_menu"
				_prompt_text = "✦ 临街美食品尝摊 · 按 [E] 选购右手热食/茶饮（当前 %d 沧溟通宝）" % int(state.get("tongbao", 60))

	# (d) 8 盏灯谜
	for rrec in _riddle_nodes:
		var rp: Vector3 = rrec["pos"]
		if absf(pp.y - rp.y) > 2.8:
			continue
		var d := pp.distance_to(rp)
		if d < best_d:
			best_d = d
			_near_kind = "riddle"
			_near_data = int(rrec["idx"])
			var solved: bool = int(rrec["idx"]) in (state["riddles_solved"] as Array)
			_prompt_text = "✦ 走马灯谜第%d盏%s · 按 [E] 赏灯猜谜" % [int(rrec["idx"]) + 1, "（已破）" if solved else ""]

	# (e) 放灯埠放灯（随到随放，并触发 15 秒千帆依次亮灯与孔明灯放飞演出！）
	for lp in _lotus_spots:
		if absf(pp.y - (lp as Vector3).y) > 2.8:
			continue
		var d := pp.distance_to(lp)
		if d < 5.2 and d < best_d + 1.0:
			best_d = d
			_near_kind = "lotus"
			_near_data = lp
			_prompt_text = "✦ 放灯埠石阶 · 按 [E] 放灯祈愿并点亮千帆灯廊"

	# (e2) 露天百戏场抛球接球互动
	var baixi_p := Vector3(3.6, DECK_Y, 294.0)
	if absf(pp.y - baixi_p.y) < 2.8 and pp.distance_to(baixi_p) < 4.8 and pp.distance_to(baixi_p) < best_d:
		best_d = pp.distance_to(baixi_p)
		_near_kind = "baixi"
		_prompt_text = "✦ 露天百戏场 · 按 [E] 与艺人接球互动"

	# (f) 西坊投壶台
	if absf(pp.y - _touhu_stand_pos.y) < 2.8 and pp.distance_to(_touhu_stand_pos) < 4.5 and pp.distance_to(_touhu_stand_pos) < best_d:
		best_d = pp.distance_to(_touhu_stand_pos)
		_near_kind = "touhu"
		_prompt_text = "✦ 礼乐投壶与套青瓷瓶游艺台 · 按 [E] 开始投壶"

	# (g) 月照水上大戏苑 & 望潮酒楼戏台双模式点曲
	if absf(pp.y - _moon_stage_pos.y) < 2.8 and pp.distance_to(_moon_stage_pos) < 5.2 and pp.distance_to(_moon_stage_pos) < best_d:
		best_d = pp.distance_to(_moon_stage_pos)
		_near_kind = "stage"
		_prompt_text = "✦ 月照水上大戏苑 · 按 [E] 选择「点曲赏戏」或「亲自合奏」"
	elif absf(pp.y - _stage_stand_pos.y) < 2.8 and pp.distance_to(_stage_stand_pos) < 4.5 and pp.distance_to(_stage_stand_pos) < best_d:
		best_d = pp.distance_to(_stage_stand_pos)
		_near_kind = "stage"
		_prompt_text = "✦ 望潮古戏台雅座 · 按 [E] 选择「点曲赏戏」或「亲自合奏」"

	# (h) 望潮市楼 1F/2F/3F 雅座 / 看台石席 / 月照戏苑 2F 贵宾厢 / 大食坊 1F/2F 食廊 / 茶亭坐席
	if arch != null and arch.has_method("get_seat_spots"):
		for sp in (arch.call("get_seat_spots") as Array):
			var spos: Vector3 = sp["pos"] as Vector3
			if absf(pp.y - spos.y) > 2.4:
				continue
			var d := pp.distance_to(spos)
			if d < 3.0 and d < best_d:
				best_d = d
				_near_kind = "seat"
				_near_data = sp
				var s_lbl := str(sp.get("label", sp.get("name", "观景坐席")))
				sp["name"] = s_lbl
				_prompt_text = "✦ %s · 按 [E] 入座品茗观澜" % s_lbl

	if e_just and not _near_kind.is_empty():
		_execute_near_interaction()


func _execute_near_interaction() -> void:
	match _near_kind:
		"npc":
			_open_npc_dialogue(_near_data as Dictionary)
		"wangchao_drum_3f":
			_trigger_wangchao_drum_3f()
		"cloth_accessories_2f":
			_open_cloth_accessories_menu()
		"lantern_custom_table_2f":
			_open_custom_handheld_workshop()
		"bamboo_incense_2f":
			_trigger_bamboo_incense_2f()
		"baigong_chronicle_2f":
			_open_baigong_chronicle_dialogue()
		"pillar":
			cycle_atmosphere()
		"custom_craft":
			_open_custom_handheld_workshop()
		"peddler":
			_open_peddler_dialogue(_near_data as Dictionary)
		"food_menu":
			_open_food_drink_menu()
		"hand_lantern":
			toggle_hand_lantern(-1)
		"riddle":
			_open_riddle_dialogue(int(_near_data))
		"lotus":
			_release_lotus_at(_near_data as Vector3)
			_earn_tongbao(15, "")
			if festival != null and festival.has_method("trigger_pier_lantern_show"):
				festival.call("trigger_pier_lantern_show", false)
		"baixi":
			if festival != null and festival.has_method("trigger_baixi_catch"):
				festival.call("trigger_baixi_catch")
			_play_cheer()
			_earn_tongbao(15, "baixi_cheer")
			_toast("✦ 击节喝彩！百戏艺人高抛接球赢满堂掌声（获 +15 沧溟通宝）")
		"touhu":
			_open_touhu()
		"stage":
			_open_stage_song_select()
		"seat":
			_sit_at_spot(_near_data as Dictionary)


func cycle_atmosphere(force_preset: int = -1) -> int:
	if layer == null or layer.get("restyle_atmosphere") == null:
		return 0
	var atm: Node = layer.restyle_atmosphere
	var cur := int(atm.get("active_preset"))
	var next_p := (cur + 1) % 3 if force_preset < 0 else clampi(force_preset, 0, 2)
	if atm.has_method("apply_preset"):
		atm.call("apply_preset", next_p, false)
	var names := ["晴昼早市", "暮色初灯", "元宵星夜"]
	if festival != null and next_p == 2:
		festival.call("trigger_festival_celebration", 10.0)
	_toast("✦ 司夜祈灯柱已祈转天时：当前【%s】" % names[next_p])
	return next_p


func _open_npc_dialogue(rec: Dictionary) -> void:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui == null or not is_instance_valid(sui) or not sui.has_method("open_custom_dialogue"):
		return
	var nid := str(rec["id"])
	var greeting := _story_sys.get_time_greeting(nid, _night_f)
	if greeting.is_empty():
		greeting = str(rec.get("greet", ""))
	var body := greeting
	var choices: Array[Dictionary] = []
	var theme: Dictionary = _story_sys.get_theme_payload(nid)

	# 1. 若该 NPC 正是《沧溟百工上元笺》当前环目标，优先置顶展示剧情推进项
	var act_step: Dictionary = _story_sys.get_active_quest_step_for_npc(nid, state)
	if not act_step.is_empty():
		choices.append({
			"label": str(act_step.get("choice_label", "推进《沧溟百工上元笺》")),
			"hint": str(act_step.get("choice_hint", "六艺名宿剧情任务")),
			"callback": func() -> Dictionary: return _cb_advance_story_step(nid, rec),
		})

	# 2. 各 NPC 专属功能与玩法菜单（支持最多 6 个选项，全部完整可见！）
	match nid:
		"shendu":
			var act := str(state.get("active_cargo", ""))
			if not act.is_empty() and bool(state.get("active_cargo_delivered", false)):
				body += "\n\n（阁下所押商船已验讫到港，请在此复命交割！）"
				choices.append({"label": "向市舶司复命交割商单", "hint": "领取市舶铜鱼符与 +60 通宝", "callback": func() -> void: _complete_active_cargo()})
			elif not act.is_empty():
				var od := _cargo_order_by_id(act)
				body += "\n\n（当前正在押运：%s，请驾船前去靠港交货。）" % str(od.get("name", act))
				choices.append({"label": "撤回当前商单重选航线", "hint": "卸下货箱", "callback": func() -> void: _cancel_active_cargo()})
			else:
				for ord_d in CARGO_ORDERS:
					var oid := str(ord_d["id"])
					var done := oid in (state["cargo_completed"] as Array)
					choices.append({
						"label": "%s%s" % [str(ord_d["name"]), "（已达）" if done else ""],
						"hint": "船首装货并指引航线",
						"callback": func() -> void: _accept_cargo_order(oid),
					})
		"songdachu":
			body += "\n\n【食坊指南】一层八座明档热气腾腾，东西两座宽敞木扶手直梯可直登二楼回字观港食廊。"
			choices.append({"label": "品尝大食坊招牌热食与茶饮（鲜汁大包 / 碧螺春 / 冰糖葫芦）", "hint": "右手端持边走边吃", "callback": func() -> Dictionary: return _build_food_drink_menu_payload()})
			choices.append({"label": "开启 3D 指引前往二楼观港食廊", "hint": "顺东西双直梯轻松登楼", "callback": func() -> void: _guide_to("百味大食坊 2F 观港食廊", Vector3(-195.0, DECK_Y + 6.0, 318.0))})
		"wenniangzi":
			body += "\n\n【绣房指南】二楼云锦绣房配饰台可挑选折扇、香囊与朱漆油纸伞，推窗可瞰百工西街与晾布染院。"
			choices.append({"label": "挑选二楼绣房随身古风配饰（折扇 / 香囊 / 油纸伞）", "hint": "右手持用 · [X] 收放", "callback": func() -> Dictionary: return _build_cloth_accessories_payload()})
			choices.append({"label": "引路前往南港海口石埠", "hint": "沿主街直行出海至南端水埠", "callback": func() -> void: _guide_to("南港海口石埠", Vector3(42.5, DECK_Y, 408.0))})
		"lumingzhan":
			body += "\n\n【千灯阁指南】二楼定制工案可随心定制鱼灯、玉兔灯、荷花灯、折扇、香囊、油纸伞共六款上元风物。"
			choices.append({"label": "开启千灯阁「六款随身小物定制工案」", "hint": "全部 6 项完整可选", "callback": func() -> Dictionary: return _build_custom_handheld_workshop_payload()})
			choices.append({"label": "收起手中纸宫灯" if bool(state["hand_lantern"]) else "即刻提一盏「竹骨暖光纸宫灯」", "hint": "右手随步态发光", "callback": func() -> void: toggle_hand_lantern(-1)})
			choices.append({"label": "引路前往司夜祈灯柱切换昼夜", "hint": "晴昼 / 暮色 / 星夜三态", "callback": func() -> void: _guide_to("司夜祈灯柱", _pillar_pos)})
		"guqingcha":
			body += "\n\n【茶亭指南】望月茶亭二楼备有碧螺热茶与沉香铜炉，焚香烹茗可静赏曲水锦鲤与翠竹海风。"
			choices.append({"label": "端一盏「碧螺春热茶盏」品茗赏竹", "hint": "记录上元逛街手账", "callback": func() -> void: consume_food_or_drink("hand_teacup")})
			choices.append({"label": "于二楼沉香炉焚香听竹风", "hint": "清雅五音琴韵", "callback": func() -> void: _trigger_bamboo_incense_2f()})
		"liuqingyi":
			body += "\n\n【戏苑指南】于二楼贵宾正厢可赏水月戏台全景，亦可点曲赏戏或亲自按五音合奏点亮水上打铁花。"
			choices.append({"label": "点曲赏戏 · 净空第一人称赏四位乐舞＋水上打铁花", "hint": "获 +25 沧溟通宝", "callback": func() -> void: _watch_stage_opera_seated("qingping")})
			choices.append({"label": "亲自合奏 ·《上元清平调》（五音跟奏）", "hint": "奏毕即放打铁花与孔明灯", "callback": func() -> void: _start_stage_song("qingping")})
			choices.append({"label": "亲自合奏 ·《春江夜月吟》（五音跟奏）", "hint": "清雅宋曲五声韵律", "callback": func() -> void: _start_stage_song("chunjiang")})
		"huoxiaochuan":
			body += "\n\n（当前累计命中：%d 箭/圈）" % int(state.get("touhu_hits", 0))
			choices.append({"label": "起身入场一试身手（投壶 / 套青瓷瓶）", "hint": "随时可退出无压力", "callback": func() -> void: _open_touhu()})
		"zhoujiangshi":
			var ks: Array = state.get("keepsakes", [])
			body += "\n\n（当前作坊「元宵百宝匣」已藏珍：%d / 8 件 · 全坊繁华档位：%d / 4 档）" % [ks.size(), int(state.get("prosperity_tier", 0))]
			choices.append({"label": "细览八件上元藏珍名录", "hint": "查看百宝匣陈列进展", "callback": func() -> Dictionary: return _cb_keepsake_catalog(nid)})
			choices.append({"label": "阅览《沧溟坊市百工营造录》", "hint": "亦可在作坊二层志案翻阅", "callback": func() -> Dictionary: return _build_baigong_chronicle_payload()})
		"bairanweng":
			var solved: Array = state.get("riddles_solved", [])
			body += "\n\n（八盏走马灯谜已破：%d / 8 题 · 已放祈福莲花灯：%d 盏）" % [solved.size(), int(state.get("lotus_released", 0))]
			choices.append({"label": "指引前往近旁未破走马灯谜", "hint": "开启步行路线", "callback": func() -> void: _guide_to_next_riddle()})
			choices.append({"label": "指引前往运河亲水放灯石阶", "hint": "可放飞莲花河灯", "callback": func() -> void: _guide_to("亲水放灯石阶", _lotus_spots[0])})

	# 3. 若空位充足（< 6），补充「闲话沧溟掌故」与「查阅坊市手札」选项
	var lore_txt := str(rec.get("lore", "")).strip_edges()
	if not lore_txt.is_empty() and choices.size() < 6:
		choices.append({
			"label": "闲话沧溟坊市风物掌故",
			"hint": "听%s细说阁楼与故友" % str(rec["name"]),
			"callback": func() -> Dictionary: return _cb_npc_lore(rec, lore_txt),
		})

	var payload := theme.duplicate(true)
	payload["npc_name"] = str(rec["name"])
	payload["npc_title"] = "%s  ·  %s" % [str(rec["title"]), str(rec.get("location", "沧溟古坊市"))]
	payload["weather_tag"] = _story_sys.get_time_tag(_night_f)
	payload["transport_tag"] = "通宝 %d" % int(state.get("tongbao", 0))
	payload["greeting"] = greeting
	payload["text"] = body
	payload["choices"] = choices
	sui.call("open_custom_dialogue", payload)


func _cb_advance_story_step(nid: String, rec: Dictionary) -> Dictionary:
	var res: Dictionary = _story_sys.advance_npc_step(nid, state)
	if not bool(res.get("ok", false)):
		return {}
	var step: Dictionary = res["step"] as Dictionary
	var next_step: Dictionary = res.get("next_step", {}) as Dictionary
	var reward := int(res.get("reward_tongbao", 20))
	var tok := str(res.get("token_name", ""))
	state["tongbao"] = int(state.get("tongbao", 0)) + reward
	_play_cheer()
	V7Play.play_coin_sfx(_soundscape)
	_recompute_prosperity_and_save()
	_refresh_npc_markers()
	if layer != null and layer.get("story_ui") != null and layer.story_ui.has_method("refresh_tracker"):
		layer.story_ui.call("refresh_tracker")

	var next_guide_pos := _wangchao_drum_pos
	var next_guide_lbl := str(step.get("next_guide_label", "望潮酒楼 3F 摘星观港阁"))
	if not next_step.is_empty():
		var nxt_nid := str(next_step.get("npc_id", ""))
		if _npc_by_id.has(nxt_nid):
			next_guide_pos = (_npc_by_id[nxt_nid] as Dictionary)["pos"] as Vector3
	else:
		# 第 6 环柳青衣合璧：立刻绽放水上打铁花与全坊上元庆典！
		if festival != null:
			if festival.has_method("trigger_moon_fireworks"):
				festival.call("trigger_moon_fireworks", 20.0)
			if festival.has_method("trigger_festival_celebration"):
				festival.call("trigger_festival_celebration", 20.0)

	var theme: Dictionary = _story_sys.get_theme_payload(nid)
	var payload := theme.duplicate(true)
	payload["npc_name"] = str(rec["name"])
	payload["npc_title"] = "%s  ·  《沧溟百工上元笺》" % str(rec["title"])
	payload["weather_tag"] = "获信物「%s」" % tok
	payload["transport_tag"] = "+%d 沧溟通宝" % reward
	payload["text"] = str(step.get("dialogue_body", ""))
	payload["quest_update"] = "《沧溟百工上元笺》推进至 %d / 6 环！下一站：%s" % [(state.get("story_steps_done", []) as Array).size(), next_guide_lbl]
	var c_guide_pos := next_guide_pos
	var c_guide_lbl := next_guide_lbl
	payload["choices"] = [
		{
			"label": "开启 3D 金色指引前往「%s」" % c_guide_lbl,
			"hint": "立即出发继续下一环",
			"callback": func() -> void: _guide_to(c_guide_lbl, c_guide_pos),
		},
		{
			"label": "收好信物「%s」，先在阁楼逛逛" % tok,
			"hint": "随时可按 [J] 查看「5 · 沧溟坊市」进度",
			"callback": func() -> void: _toast("✦ 已收好「%s」（按 [J] 切至第 5 页签可随时开启指引）" % tok),
		},
	]
	return payload


func _cb_npc_lore(rec: Dictionary, lore_txt: String) -> Dictionary:
	var nid := str(rec["id"])
	var payload := _story_sys.get_theme_payload(nid)
	payload["npc_name"] = str(rec["name"])
	payload["npc_title"] = "%s  ·  坊市掌故" % str(rec["title"])
	payload["weather_tag"] = str(rec.get("location", "沧溟古坊市"))
	payload["text"] = lore_txt
	if bool(state.get("story_completed", false)):
		payload["quest_update"] = "林汐与陆川皆已收到《沧溟百工上元笺》合璧佳音，盼与君同赏星夜灯海。"
	return payload


func _cb_keepsake_catalog(nid: String) -> Dictionary:
	var ks: Array = state.get("keepsakes", [])
	var items := [
		["touhu_bronze", "鎏金铜投壶（投壶命中 1 次）"],
		["incense_crane", "云鹤青铜香炉（投壶累计命中 3 次）"],
		["celadon_lotus", "越窑青瓷莲花盏（运河放莲花灯 1 盏）"],
		["jade_rabbit_lamp", "玉兔走马宫灯（猜中 4 盏古典灯谜）"],
		["jade_bi_reunion", "上元团圆玉璧（全破 8 盏古典灯谜）"],
		["tally_fish", "市舶铜鱼符（完成 1 趟市舶漕运商单）"],
		["flower_boat_model", "九曲画舫微缩船（完成 3 趟市舶漕运商单）"],
		["pipa_pearl", "螺钿五弦琵琶（古戏台奏成任意唐宋古曲）"],
	]
	var lines: Array[String] = []
	for it in items:
		var got := str(it[0]) in ks
		lines.append("%s %s" % ["【已陈列】" if got else "【未解锁】", str(it[1])])
	var payload := _story_sys.get_theme_payload(nid)
	payload["npc_name"] = "周匠师"
	payload["npc_title"] = "百工藏珍坊监造 · 白玉百宝匣"
	payload["text"] = "作坊八座白玉展台对应八件上元奇珍：\n" + "\n".join(lines)
	return payload


func _trigger_wangchao_drum_3f() -> Dictionary:
	var res: Dictionary = _story_sys.complete_drum_finale(state)
	var reward := int(res.get("reward_tongbao", 10))
	state["tongbao"] = int(state.get("tongbao", 0)) + reward
	_play_cheer()
	V7Play.play_coin_sfx(_soundscape)
	if festival != null:
		if festival.has_method("trigger_pier_lantern_show"):
			festival.call("trigger_pier_lantern_show", false)
		if festival.has_method("trigger_moon_fireworks"):
			festival.call("trigger_moon_fireworks", 18.0)
		if festival.has_method("trigger_festival_celebration"):
			festival.call("trigger_festival_celebration", 20.0)
	_recompute_prosperity_and_save()
	if layer != null and layer.get("story_ui") != null and layer.story_ui.has_method("refresh_tracker"):
		layer.story_ui.call("refresh_tracker")
	if bool(res.get("story_completed", false)):
		_toast("✦ 咚——！望潮三层摘星阁大更鼓震彻沧溟港！六艺上元笺圆满祈福，千帆灯海与水上铁花齐燃！（+%d 通宝）" % reward)
	else:
		_toast("✦ 咚——！望潮三层摘星阁更鼓远传海湾，全港千帆随之亮灯！（+%d 沧溟通宝）" % reward)
	return res


func _build_cloth_accessories_payload() -> Dictionary:
	var acc_ids: Array[String] = ["hand_fan", "hand_sachet", "hand_umbrella"]
	var choices: Array[Dictionary] = []
	for cid in acc_ids:
		var info: Dictionary = CUSTOM_HANDHELD_MENU[cid]
		var cap_id: String = str(cid)
		choices.append({
			"label": "佩持「%s」" % str(info["name"]),
			"hint": str(info["note"]),
			"callback": func() -> void:
				equip_handheld_item(cap_id, "custom_craft")
				_toast("✦ 已在云锦绣房二楼配妥「%s」（按 [X] 随时收放）" % str(info["name"])),
		})
	var payload := _story_sys.get_theme_payload("wenniangzi")
	payload["npc_name"] = "云锦绣房配饰台"
	payload["npc_title"] = "云锦老布庄 · 二楼绣房"
	payload["weather_tag"] = "古风随身配饰"
	payload["greeting"] = "苏绣香囊、洒金折扇、朱漆油纸花伞皆备于案上。"
	payload["text"] = "任择一款持于右手漫步古坊市，与二楼锦缎挑廊相得益彰："
	payload["choices"] = choices
	return payload


func _open_cloth_accessories_menu() -> void:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui == null or not is_instance_valid(sui) or not sui.has_method("open_custom_dialogue"):
		equip_handheld_item("hand_umbrella", "custom_craft")
		return
	sui.call("open_custom_dialogue", _build_cloth_accessories_payload())


func _trigger_bamboo_incense_2f() -> void:
	_play_note(0)
	_play_note(2)
	_earn_tongbao(10, "")
	_toast("✦ 望月茶亭二层沉香轻燃，竹影随海风飒飒生凉（获 +10 沧溟通宝）")


func _build_baigong_chronicle_payload() -> Dictionary:
	var payload := _story_sys.get_theme_payload("zhoujiangshi")
	payload["npc_name"] = "《沧溟坊市百工营造录》"
	payload["npc_title"] = "百工藏珍大作坊 · 二层营造志案"
	payload["weather_tag"] = "十二大阁 · 八行六十铺"
	payload["greeting"] = "一店一相显百工本色，十二重楼开扶栏登高。"
	payload["text"] = "沧溟古坊市凡六十座临街商铺，分酒肆食坊、茶楼茗阁、云锦丝绸、花灯工坊、青瓷玉器、书画文房、百草药堂、渔行海货八大行当，屋瓦、粉墙与半开放廊下铺面各呈风貌；更有望潮三层摘星阁、大食坊、月照戏苑、望月八角茶亭等十二栋精装楼阁，皆配缓坡实木扶手明梯可直登凭栏。"
	return payload


func _open_baigong_chronicle_dialogue() -> void:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui != null and is_instance_valid(sui) and sui.has_method("open_custom_dialogue"):
		sui.call("open_custom_dialogue", _build_baigong_chronicle_payload())


func _open_riddle_dialogue(idx: int) -> void:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui == null or not is_instance_valid(sui) or not sui.has_method("open_custom_dialogue"):
		return
	var rd: Dictionary = RIDDLES[idx]
	var opts: Array = rd["opts"]
	var choices: Array[Dictionary] = []
	for oi in range(opts.size()):
		var opt_txt := str(opts[oi])
		var captured_i := oi
		choices.append({
			"label": "答曰：「%s」" % opt_txt,
			"hint": "揭晓灯谜谜底",
			"callback": func() -> void: _submit_riddle_answer(idx, captured_i),
		})
	var r_payload := _story_sys.get_theme_payload("bairanweng")
	r_payload["npc_name"] = "上元走马灯谜"
	r_payload["npc_title"] = "第 %d / %d 盏" % [idx + 1, RIDDLES.size()]
	r_payload["greeting"] = "朱丝悬彩灯，墨笔写诗情。"
	r_payload["text"] = str(rd["q"])
	r_payload["choices"] = choices
	sui.call("open_custom_dialogue", r_payload)


func _submit_riddle_answer(idx: int, opt_idx: int) -> Dictionary:
	var ans := int(RIDDLES[idx]["ans"])
	if opt_idx != ans:
		state["tongbao"] = int(state.get("tongbao", 0)) + 5
		_save_state()
		_toast("✦ 似未切题，赠君 5 枚「沧溟通宝」再思量一番风雅物象~")
		return {}
	var raw_solved: Array = state.get("riddles_solved", [])
	var solved: Array = []
	for sv in raw_solved:
		var si := int(sv)
		if si not in solved:
			solved.append(si)
	if idx not in solved:
		solved.append(idx)
	state["riddles_solved"] = solved
	state["tongbao"] = int(state.get("tongbao", 0)) + 20
	if solved.size() >= 4:
		_grant_keepsake("jade_rabbit_lamp", "玉兔走马宫灯")
	if solved.size() >= 8:
		_grant_keepsake("jade_bi_reunion", "上元团圆玉璧")
	_play_note(idx % 5)
	V7Play.play_coin_sfx(_soundscape)
	_recompute_prosperity_and_save()
	_toast("✦ 妙解佳谜！获 +20 沧溟通宝（已破 %d / 8）" % solved.size())
	return {}


func _release_lotus_at(spot: Vector3) -> void:
	if festival != null and festival.has_method("spawn_lotus_lantern"):
		festival.call("spawn_lotus_lantern", Vector3(spot.x + 0.8, SEA_Y + 0.14, spot.z + 2.5))
	state["lotus_released"] = int(state.get("lotus_released", 0)) + 1
	_grant_keepsake("celadon_lotus", "越窑青瓷莲花盏")
	_play_note(2)
	_recompute_prosperity_and_save()
	_toast("✦ 莲花河灯顺水而去，万盏灯火映波心~（累计放灯 %d 盏）" % int(state["lotus_released"]))


func _accept_cargo_order(order_id: String) -> void:
	var od := _cargo_order_by_id(order_id)
	if od.is_empty():
		return
	state["active_cargo"] = order_id
	state["active_cargo_delivered"] = false
	_save_state()
	var rc: Variant = layer.get("river_cruise") if layer != null else null
	if rc != null and rc.has_method("set_cargo_visual"):
		rc.call("set_cargo_visual", str(od["cargo_kind"]))
	_guide_to(str(od["target_label"]), od["target_pos"] as Vector3)
	_toast("✦ 市舶商船已装好货箱：%s！请至码头登舟扬帆送达" % str(od["name"]))


func _cancel_active_cargo() -> void:
	state["active_cargo"] = ""
	state["active_cargo_delivered"] = false
	_save_state()
	var rc: Variant = layer.get("river_cruise") if layer != null else null
	if rc != null and rc.has_method("set_cargo_visual"):
		rc.call("set_cargo_visual", "")
	_toast("✦ 已将本单货物卸回南港栈房")


func notify_cargo_arrived(dock_or_tag: String = "") -> bool:
	var act := str(state.get("active_cargo", ""))
	if act.is_empty() or bool(state.get("active_cargo_delivered", false)):
		return false
	var od := _cargo_order_by_id(act)
	if od.is_empty():
		return false
	if not dock_or_tag.is_empty() and str(od["dock_id"]) != dock_or_tag:
		return false
	state["active_cargo_delivered"] = true
	_save_state()
	var rc: Variant = layer.get("river_cruise") if layer != null else null
	if rc != null and rc.has_method("set_cargo_visual"):
		rc.call("set_cargo_visual", "")
	_guide_to("南港海口石埠 · 沈渡", Vector3(42.5, DECK_Y, 408.0))
	_toast("✦ 「%s」已签收！请返南港海口石埠向沈渡复命" % str(od["target_label"]))
	return true


func _complete_active_cargo() -> void:
	var act := str(state.get("active_cargo", ""))
	if act.is_empty():
		return
	var comp: Array = state.get("cargo_completed", [])
	if act not in comp:
		comp.append(act)
		state["cargo_completed"] = comp
	state["active_cargo"] = ""
	state["active_cargo_delivered"] = false
	var rc: Variant = layer.get("river_cruise") if layer != null else null
	if rc != null and rc.has_method("set_cargo_visual"):
		rc.call("set_cargo_visual", "")
	_grant_keepsake("tally_fish", "市舶铜鱼符")
	if comp.size() >= 3:
		_grant_keepsake("flower_boat_model", "九曲画舫微缩船")
	state["tongbao"] = int(state.get("tongbao", 0)) + 60
	_play_cheer()
	V7Play.play_coin_sfx(_soundscape)
	_recompute_prosperity_and_save()
	_toast("✦ 市舶漕运功成！获 +60 沧溟通宝 · 累计通商 %d / 4 航线" % comp.size())


func _cargo_order_by_id(order_id: String) -> Dictionary:
	for od in CARGO_ORDERS:
		if str(od["id"]) == order_id:
			return od
	return {}


# ================== 玩法 A：投壶 / 套青瓷瓶 ==================

func _open_touhu() -> void:
	_touhu_active = true
	_touhu_aim_yaw = 0.0
	_touhu_power = 0.55
	_touhu_charging = false
	_touhu_proj_flying = false
	if _touhu_proj == null:
		_touhu_proj = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.08, 0.72)
		_touhu_proj.mesh = bm
		_touhu_proj.material_override = mats.get("gold_bronze", null)
		BazaarMats.tag_mesh(_touhu_proj, 120.0, false)
		add_child(_touhu_proj)
	_touhu_proj.visible = false
	_touhu_panel.visible = true
	_refresh_touhu_hud()


func _close_touhu() -> void:
	_touhu_active = false
	_touhu_charging = false
	_touhu_proj_flying = false
	if _touhu_proj != null:
		_touhu_proj.visible = false
	_touhu_panel.visible = false


func _launch_touhu_projectile() -> void:
	if not _touhu_active or _touhu_proj_flying:
		return
	var tgt := _touhu_stand_pos + (Vector3(-4.0, 1.70, 5.2) if _touhu_mode == "pot" else Vector3(3.0, 1.65, 5.2))
	var start_p := _touhu_stand_pos + Vector3(0.0, 1.35, 0.0)
	var dir := (tgt - start_p)
	var yaw_rot := Basis(Vector3.UP, _touhu_aim_yaw)
	var h_dir := yaw_rot * Vector3(dir.x, 0.0, dir.z).normalized()
	var spd := lerpf(5.8, 10.6, _touhu_power)
	_touhu_proj_pos = start_p
	_touhu_proj_vel = h_dir * spd + Vector3.UP * lerpf(4.5, 6.2, _touhu_power)
	_touhu_proj_flying = true
	if _touhu_proj != null:
		_touhu_proj.visible = true
		_touhu_proj.position = _touhu_proj_pos
	_play_note(0)


func _update_touhu_motion(delta: float) -> void:
	if not _touhu_active:
		return
	if Input.is_key_pressed(KEY_ESCAPE):
		_close_touhu()
		return
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		_touhu_aim_yaw = clampf(_touhu_aim_yaw + delta * 0.9, -0.65, 0.65)
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		_touhu_aim_yaw = clampf(_touhu_aim_yaw - delta * 0.9, -0.65, 0.65)
	if Input.is_key_pressed(KEY_SPACE) and not _touhu_proj_flying:
		_touhu_power += _touhu_charge_dir * delta * 0.95
		if _touhu_power >= 1.0:
			_touhu_power = 1.0; _touhu_charge_dir = -1.0
		elif _touhu_power <= 0.2:
			_touhu_power = 0.2; _touhu_charge_dir = 1.0
		_touhu_charging = true
	elif _touhu_charging:
		_touhu_charging = false
		_launch_touhu_projectile()

	if _touhu_proj_flying:
		_touhu_proj_vel.y -= 9.8 * delta
		_touhu_proj_pos += _touhu_proj_vel * delta
		if _touhu_proj != null:
			_touhu_proj.position = _touhu_proj_pos
			if _touhu_proj_vel.length_squared() > 0.01:
				_touhu_proj.look_at(_touhu_proj_pos + _touhu_proj_vel, Vector3.UP)
		var tgt := _touhu_stand_pos + (Vector3(-4.0, 1.70, 5.2) if _touhu_mode == "pot" else Vector3(3.0, 1.65, 5.2))
		if _touhu_proj_pos.distance_to(tgt) < 1.15:
			_touhu_proj_flying = false
			if _touhu_proj != null:
				_touhu_proj.visible = false
			_register_touhu_hit()
		elif _touhu_proj_pos.y < _touhu_stand_pos.y - 0.15:
			_touhu_proj_flying = false
			if _touhu_proj != null:
				_touhu_proj.visible = false
			_toast("✦ 矢落壶外少许，请再微调蓄力！")
	_refresh_touhu_hud()


func _update_cargo_arrival() -> void:
	# 漕运到港自动距离判定（船或玩家进入目的港 26m 内即自动签收）
	if str(state.get("active_cargo", "")).is_empty() or bool(state.get("active_cargo_delivered", false)):
		return
	var od := _cargo_order_by_id(str(state["active_cargo"]))
	if od.is_empty():
		return
	var tgt_p: Vector3 = od["target_pos"]
	var rc: Variant = layer.get("river_cruise") if layer != null else null
	var bp: Vector3 = rc.call("get_active_boat_pos") if (rc != null and rc.has_method("get_active_boat_pos")) else Vector3.INF
	var pp := (layer.player as Node3D).global_position if (layer != null and layer.player != null) else Vector3.INF
	if (bp != Vector3.INF and Vector2(bp.x - tgt_p.x, bp.z - tgt_p.z).length() < 28.0) or (pp != Vector3.INF and Vector2(pp.x - tgt_p.x, pp.z - tgt_p.z).length() < 26.0):
		notify_cargo_arrived(str(od["dock_id"]))


func _refresh_touhu_hud() -> void:
	if _touhu_label == null:
		return
	var tgt_nm := "青铜大投壶" if _touhu_mode == "pot" else "越窑青瓷瓶"
	_touhu_label.text = "当前瞄准：【%s】 | 偏角 %.0f°（A/D 调） | 蓄力 %d%%（Space 抛） | 累计中靶 %d" % [
		tgt_nm, rad_to_deg(_touhu_aim_yaw), int(_touhu_power * 100.0), int(state.get("touhu_hits", 0))
	]


func _register_touhu_hit() -> void:
	state["touhu_hits"] = int(state.get("touhu_hits", 0)) + 1
	state["tongbao"] = int(state.get("tongbao", 0)) + 15
	if _sfx != null and _hit_wav != null:
		_sfx.stream = _hit_wav
		_sfx.play()
	V7Play.play_coin_sfx(_soundscape)
	_grant_keepsake("touhu_bronze", "鎏金铜投壶")
	if int(state["touhu_hits"]) >= 3:
		_grant_keepsake("incense_crane", "云鹤青铜香炉")
	_recompute_prosperity_and_save()
	_toast("✦ 铮然入壶！获 +15 沧溟通宝（已命中 %d 次）" % int(state["touhu_hits"]))


# ================== V7 五位一体轻生活弹窗（定制 / 食饮 / 巡街货郎） ==================

func _build_custom_handheld_workshop_payload() -> Dictionary:
	var choices: Array[Dictionary] = []
	for kid in CUSTOM_HANDHELD_MENU.keys():
		var cid := str(kid)
		var info: Dictionary = CUSTOM_HANDHELD_MENU[cid]
		choices.append({
			"label": "定制持用「%s」" % str(info["name"]),
			"hint": str(info["note"]),
			"callback": func() -> void:
				equip_handheld_item(cid, "custom_craft")
				_toast("✦ 已将「%s」提在右手（入夜自动照明 · 按 [X] 收起）" % str(info["name"])),
		})
	var cw_payload := _story_sys.get_theme_payload("lumingzhan")
	cw_payload["npc_name"] = "随身花灯定制台"
	cw_payload["npc_title"] = "流光灯坊手作 · 通宝：%d" % int(state.get("tongbao", 60))
	cw_payload["greeting"] = "鱼灯、兔灯、荷花灯、折扇、香囊、油纸伞一应俱全。"
	cw_payload["text"] = "任择一件提在右手逛街或入夜赏景，随时可按 [X] 切换收起与取出（1–6 键全项直选）。"
	cw_payload["choices"] = choices
	return cw_payload


func _open_custom_handheld_workshop() -> void:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui == null or not is_instance_valid(sui) or not sui.has_method("open_custom_dialogue"):
		equip_handheld_item("hand_fish_lantern", "custom_craft")
		return
	sui.call("open_custom_dialogue", _build_custom_handheld_workshop_payload())


func _build_food_drink_menu_payload() -> Dictionary:
	var choices: Array[Dictionary] = []
	for fid in FOOD_MENU.keys():
		var cfid := str(fid)
		var fd: Dictionary = FOOD_MENU[cfid]
		choices.append({
			"label": "端吃「%s」（%d 沧溟通宝 · 零惩罚体验）" % [str(fd["name"]), int(fd["cost"])],
			"hint": str(fd["tip"]),
			"callback": func() -> void: consume_food_or_drink(cfid),
		})
	var fm_payload := _story_sys.get_theme_payload("songdachu")
	fm_payload["npc_name"] = "沧溟食饮明档"
	fm_payload["npc_title"] = "现点现持 · 通宝：%d" % int(state.get("tongbao", 60))
	fm_payload["greeting"] = "热茶清汤滚烫出笼，端在手里边逛边吃最惬意不过。"
	fm_payload["text"] = "选购后即刻真实持握于右手（走吃或坐饮均可，通宝不足亦免费试吃）。"
	fm_payload["choices"] = choices
	return fm_payload


func _open_food_drink_menu() -> void:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui == null or not is_instance_valid(sui) or not sui.has_method("open_custom_dialogue"):
		consume_food_or_drink("hand_baozi")
		return
	sui.call("open_custom_dialogue", _build_food_drink_menu_payload())


func _open_peddler_dialogue(ped: Dictionary) -> void:
	var pid := str(ped.get("id", "ST_45"))
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui == null or not is_instance_valid(sui) or not sui.has_method("open_custom_dialogue"):
		_buy_from_peddler(pid, "hand_sachet")
		return
	var map_item := {
		"peddler_toy": ["hand_umbrella", "限量朱漆油纸花伞"],
		"peddler_snack": ["hand_tanghulu", "货郎冰糖山楂葫芦"],
		"peddler_lantern": ["hand_lotus_lantern", "游商翠瓣荷花灯"],
	}
	var pack: Array = map_item.get(str(ped.get("kind", "peddler_toy")), ["hand_sachet", "兰草百花香囊"])
	var it_id := str(pack[0])
	var it_name := str(pack[1])
	var ped_payload := _story_sys.get_generic_bazaar_theme("货", "巡街货郎", "#f4c868", "#261c14", "#7a4a1f")
	ped_payload["npc_name"] = str(ped.get("title", "巡街货郎"))
	ped_payload["npc_title"] = "走街串巷偶遇奇珍"
	ped_payload["greeting"] = "叮咚拨浪鼓响，扁担里挑的尽是市集头一份鲜货！"
	ped_payload["text"] = "挑得今日限定风物「%s」，兼赠上元手账印章一枚与 10 沧溟通宝见面礼。" % it_name
	ped_payload["choices"] = [
		{"label": "收入行囊并右手持用「%s」" % it_name, "hint": "记录逛街手账（零惩罚）", "callback": func() -> void: _buy_from_peddler(pid, it_id)},
	]
	sui.call("open_custom_dialogue", ped_payload)


func _buy_from_peddler(pid: String, item_id: String) -> void:
	var pp: Array = state.get("peddler_purchases", [])
	if pid not in pp:
		pp.append(pid)
		state["peddler_purchases"] = pp
	equip_handheld_item(item_id, "peddler_meet")
	_earn_tongbao(10, "peddler_meet")
	_toast("✦ 已与巡街货郎成交！获手账印章与 +10 沧溟通宝")


# ================== 玩法 D：月照水上大戏苑 / 望潮酒楼 双模式点曲 ==================

func _open_stage_song_select() -> void:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui == null or not is_instance_valid(sui) or not sui.has_method("open_custom_dialogue"):
		_watch_stage_opera_seated("qingping")
		return
	var st_payload := _story_sys.get_theme_payload("liuqingyi")
	st_payload["npc_name"] = "月照水上大戏苑 · 古戏台"
	st_payload["npc_title"] = "水岸观演 / 亲自合奏"
	st_payload["greeting"] = "清磬水月双悬，可安坐水岸看台全赏四位乐舞与水上打铁花，亦可亲自抚弦合奏！"
	st_payload["text"] = "请选择本次点曲方式："
	st_payload["choices"] = [
		{"label": "① 点曲赏戏（自动入座净空第一人称赏全套乐舞＋打铁花）", "hint": "推荐观景模式 · [V]可切第三人称", "callback": func() -> void: _watch_stage_opera_seated("qingping")},
		{"label": "② 亲自合奏 ·《上元清平调》（按 [1~5] 键同步打铁花）", "hint": "五音跟奏互动", "callback": func() -> void: _start_stage_song("qingping")},
		{"label": "② 亲自合奏 ·《春江夜月吟》（按 [1~5] 键同步打铁花）", "hint": "五音跟奏互动", "callback": func() -> void: _start_stage_song("chunjiang")},
	]
	sui.call("open_custom_dialogue", st_payload)


func _watch_stage_opera_seated(song_id: String) -> void:
	if festival != null:
		if festival.has_method("trigger_moon_fireworks"):
			festival.call("trigger_moon_fireworks", 18.0)
		if festival.has_method("trigger_festival_celebration"):
			festival.call("trigger_festival_celebration", 18.0)
	_play_cheer()
	_earn_tongbao(25, "opera_watch")
	var chosen := {"name": "月照水上大戏苑观演席", "pos": Vector3(-144.0, DECK_Y + 0.50, 458.5), "yaw": 0.0, "exit": Vector3(-150.0, DECK_Y, 456.0)}
	if arch != null and arch.has_method("get_seat_spots"):
		var spots: Array = arch.call("get_seat_spots")
		var player_p := (layer.player as Node3D).global_position if (layer != null and layer.player is Node3D) else Vector3(-150, DECK_Y, 456)
		var best_dist := 9999.0
		for sp_v in spots:
			var sp := sp_v as Dictionary
			var d := player_p.distance_to(sp["pos"] as Vector3)
			if d < best_dist and d < 45.0:
				best_dist = d
				chosen = sp.duplicate()
				if not chosen.has("exit"):
					chosen["exit"] = Vector3(chosen["pos"].x, DECK_Y + 0.1, chosen["pos"].z)
				chosen["name"] = str(chosen.get("label", chosen.get("name", "观演席")))
	_sit_at_spot(chosen)
	_toast("✦ 已点《%s》开演！入座净空第一人称赏戏＋打铁花（获 +25 沧溟通宝）" % str(STAGE_SONGS.get(song_id, {}).get("name", "上元清平调")))


func _start_stage_song(song_id: String) -> void:
	if not STAGE_SONGS.has(song_id):
		return
	_stage_song_id = song_id
	_stage_seq = (STAGE_SONGS[song_id]["notes"] as Array).duplicate()
	_stage_idx = 0
	_stage_hits = 0
	_stage_active = true
	_stage_panel.visible = true
	_refresh_stage_hud()


func _close_stage_game() -> void:
	_stage_active = false
	_stage_panel.visible = false


func _hit_stage_note(note_i: int) -> void:
	if not _stage_active or _stage_idx >= _stage_seq.size():
		return
	_play_note(note_i)
	if festival != null and festival.has_method("trigger_moon_fireworks"):
		festival.call("trigger_moon_fireworks", 2.5)
	var want := int(_stage_seq[_stage_idx])
	if note_i == want:
		_stage_hits += 1
	_stage_idx += 1
	if _stage_idx >= _stage_seq.size():
		_finish_stage_song()
	else:
		_refresh_stage_hud()


func _refresh_stage_hud() -> void:
	var nm := str(STAGE_SONGS[_stage_song_id]["name"])
	_stage_label.text = "正在奏鸣：%s（进度 %d / %d · 应节 %d 声）" % [nm, _stage_idx, _stage_seq.size(), _stage_hits]
	var syms := ["①宫", "②商", "③角", "④徵", "⑤羽"]
	var upcoming: Array[String] = []
	for k in range(_stage_idx, mini(_stage_idx + 5, _stage_seq.size())):
		var sym: String = str(syms[int(_stage_seq[k])])
		upcoming.append(("▶【%s】" % sym) if k == _stage_idx else sym)
	_stage_seq_label.text = "  ".join(upcoming)


func _finish_stage_song() -> void:
	var nm := str(STAGE_SONGS[_stage_song_id]["name"])
	_close_stage_game()
	var cleared: Array = state.get("stage_cleared", [])
	if _stage_song_id not in cleared:
		cleared.append(_stage_song_id)
		state["stage_cleared"] = cleared
	_grant_keepsake("pipa_pearl", "螺钿五弦琵琶")
	_play_cheer()
	if festival != null and festival.has_method("trigger_festival_celebration"):
		festival.call("trigger_festival_celebration", 22.0)
	_earn_tongbao(40, "opera_watch")
	_toast("✦ %s 一曲竟奏！获 +40 沧溟通宝，水上打铁花与孔明灯已齐腾夜空！" % nm)


func _input(event: InputEvent) -> void:
	if _stage_active and event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_ESCAPE:
			_close_stage_game()
			get_viewport().set_input_as_handled()
			return
		var map_keys := {KEY_1: 0, KEY_2: 1, KEY_3: 2, KEY_4: 3, KEY_5: 4}
		if map_keys.has(kc):
			_hit_stage_note(int(map_keys[kc]))
			get_viewport().set_input_as_handled()
			return
	if not _seated_spot.is_empty() and event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_seat_cam_yaw = wrapf(_seat_cam_yaw - mm.relative.x * 0.004, -PI, PI)
		_seat_cam_pitch = clampf(_seat_cam_pitch - mm.relative.y * 0.003, -0.55, 0.55)


func _sit_at_spot(sp: Dictionary) -> void:
	if layer == null or layer.player == null:
		return
	_seated_spot = sp.duplicate()
	if not _seated_spot.has("name"):
		_seated_spot["name"] = str(_seated_spot.get("label", "观景坐席"))
	_seat_first_person = true
	var p := layer.player as CharacterBody3D
	p.set_physics_process(false)
	p.set("program_driven", true)
	p.global_position = sp["pos"] as Vector3
	_seat_cam_yaw = float(sp["yaw"])
	_seat_cam_pitch = -0.10
	if p.has_method("sit_at"):
		p.call("sit_at", sp["pos"] as Vector3, _seat_cam_yaw)
	V7Play.set_player_visual_visible(p, false)
	if _seat_cam == null:
		_seat_cam = Camera3D.new()
		_seat_cam.fov = 72.0
		_seat_cam.far = 2500.0
		add_child(_seat_cam)
	_seat_cam.current = true


func _update_seated_view(delta: float) -> void:
	if _seated_spot.is_empty() or _seat_cam == null:
		return
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		_seat_cam_yaw += delta * 1.4
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		_seat_cam_yaw -= delta * 1.4
	var eye := (_seated_spot["pos"] as Vector3) + Vector3(0.0, 1.35, 0.0)
	var b := Basis(Vector3.UP, _seat_cam_yaw) * Basis(Vector3.RIGHT, _seat_cam_pitch)
	if _seat_first_person:
		_seat_cam.global_position = eye
	else:
		_seat_cam.global_position = eye + b.z * 2.8 + Vector3(0.0, 0.45, 0.0)
	_seat_cam.global_basis = b


func _leave_seat() -> void:
	if _seated_spot.is_empty() or layer == null or layer.player == null:
		return
	var exit_p: Vector3 = _seated_spot.get("exit", _seated_spot["pos"] as Vector3)
	_seated_spot = {}
	_seat_first_person = true
	if _seat_cam != null:
		_seat_cam.queue_free()
		_seat_cam = null
	var p := layer.player as CharacterBody3D
	V7Play.set_player_visual_visible(p, true)
	p.set("program_driven", false)
	if p.has_method("stand_up"):
		p.call("stand_up")
	p.global_position = exit_p
	p.velocity = Vector3.ZERO
	p.set_physics_process(true)


# ================== 成长、百宝匣、存档与 QA 驱动接口 ==================

func _grant_keepsake(kid: String, kname: String) -> void:
	var ks: Array = state.get("keepsakes", [])
	if kid not in ks:
		ks.append(kid)
		state["keepsakes"] = ks
		_toast("✦ 【百工藏珍】新藏品入阁：%s！" % kname)


func _recompute_prosperity_and_save() -> void:
	var tier := 0
	var jc_n := (state.get("journal_checks", []) as Array).size()
	if int(state.get("touhu_hits", 0)) >= 1 or jc_n >= 1:
		tier += 1
	if int(state.get("lotus_released", 0)) >= 1 or (state.get("riddles_solved", []) as Array).size() >= 1 or jc_n >= 2:
		tier += 1
	if (state.get("cargo_completed", []) as Array).size() >= 1 or jc_n >= 3:
		tier += 1
	if (state.get("stage_cleared", []) as Array).size() >= 1 or jc_n >= 4:
		tier += 1
	state["prosperity_tier"] = clampi(tier, 0, 4)
	_sync_world_visuals()
	_save_state()


func _sync_world_visuals() -> void:
	if arch != null:
		if arch.has_method("set_keepsakes_unlocked"):
			arch.call("set_keepsakes_unlocked", state.get("keepsakes", []))
		if arch.has_method("set_prosperity_tier"):
			arch.call("set_prosperity_tier", int(state.get("prosperity_tier", 0)))


func _load_state() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		if parsed is Dictionary:
			for k in (parsed as Dictionary).keys():
				state[k] = (parsed as Dictionary)[k]
	# JSON 解析会将整型恢复为浮点，在此规范化整型数组与字符串数组并去重
	var clean_riddles: Array = []
	for rv in (state.get("riddles_solved", []) as Array):
		var ri := int(rv)
		if ri >= 0 and ri < RIDDLES.size() and ri not in clean_riddles:
			clean_riddles.append(ri)
	state["riddles_solved"] = clean_riddles
	for sk in ["keepsakes", "cargo_completed", "stage_cleared", "owned_handhelds", "eaten_items", "journal_checks", "peddler_purchases"]:
		var clean_s: Array = []
		for sv in (state.get(sk, []) as Array):
			var st := str(sv)
			if not st.is_empty() and st not in clean_s:
				clean_s.append(st)
		state[sk] = clean_s
	for ik in ["touhu_hits", "lotus_released", "prosperity_tier", "tongbao"]:
		state[ik] = int(state.get(ik, 0))
	state["handheld_item"] = str(state.get("handheld_item", ""))
	_story_sys.ensure_state_fields(state)


func _save_state() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://save/renewal_v1"))
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(state, "\t"))
		f.close()


func _guide_to_next_riddle() -> void:
	var solved: Array = state.get("riddles_solved", [])
	for r in _riddle_nodes:
		if int(r["idx"]) not in solved:
			_guide_to("第 %d 盏走马灯谜" % (int(r["idx"]) + 1), r["pos"] as Vector3)
			return
	_guide_to("第 1 盏走马灯谜", _riddle_nodes[0]["pos"] as Vector3)


func _guide_to(label: String, pos: Vector3) -> void:
	if layer != null and layer.get("road_guidance") != null and layer.road_guidance.has_method("set_custom_destination"):
		layer.road_guidance.call("set_custom_destination", pos, label, 8.5)
	_toast("✦ 已开启前往「%s」的 3D 金色指引" % label)


func _toast(msg: String) -> void:
	if msg.is_empty():
		return
	if layer != null and layer.get("story_ui") != null and layer.story_ui.has_method("show_toast"):
		layer.story_ui.call("show_toast", msg)


func _is_ui_busy() -> bool:
	var sui: Variant = layer.get("story_ui") if layer != null else null
	if sui != null and is_instance_valid(sui) and sui.has_method("is_blocking_input") and bool(sui.call("is_blocking_input")):
		return true
	var wmap: Variant = layer.get("world_map_ui") if layer != null else null
	if wmap != null and is_instance_valid(wmap) and wmap.has_method("is_open") and bool(wmap.call("is_open")):
		return true
	return false


func sync_night(night_f: float) -> void:
	_night_f = night_f


func get_prompt_text() -> String:
	return _prompt_text


func is_modal_open() -> bool:
	return _touhu_active or _stage_active or (not _seated_spot.is_empty())


func get_bazaar_tracker_text(player_pos: Vector3) -> String:
	return _story_sys.get_tracker_text(state, player_pos)


func get_bazaar_journal_snapshot() -> Dictionary:
	var pos_map: Dictionary = {}
	for rec in _npcs:
		pos_map[str(rec["id"])] = rec["pos"] as Vector3
	return _story_sys.get_journal_snapshot(state, pos_map, _wangchao_drum_pos)


func guide_to_world_pos(label: String, pos: Vector3) -> void:
	_guide_to(label, pos)


func get_npc_records() -> Array[Dictionary]:
	return _npcs


func qa_open_npc_dialogue(nid: String) -> bool:
	if not _npc_by_id.has(nid):
		return false
	_open_npc_dialogue(_npc_by_id[nid] as Dictionary)
	return true


func qa_open_custom_workshop() -> void:
	_open_custom_handheld_workshop()


func qa_advance_story_step(nid: String) -> Dictionary:
	if not _npc_by_id.has(nid):
		return {"ok": false}
	var res := _cb_advance_story_step(nid, _npc_by_id[nid] as Dictionary)
	return {"ok": not res.is_empty(), "story_done": (state.get("story_steps_done", []) as Array).size(), "story_completed": bool(state.get("story_completed", false))}


func qa_trigger_wangchao_drum() -> Dictionary:
	return _trigger_wangchao_drum_3f()


func qa_get_story_state() -> Dictionary:
	_story_sys.ensure_state_fields(state)
	return {
		"story_steps_done": (state.get("story_steps_done", []) as Array).duplicate(),
		"story_tokens": (state.get("story_tokens", []) as Array).duplicate(),
		"story_active_step": str(state.get("story_active_step", "")),
		"story_completed": bool(state.get("story_completed", false)),
		"story_drum_rung": bool(state.get("story_drum_rung", false)),
	}


func qa_reload_state_from_disk() -> Dictionary:
	_load_state()
	_refresh_npc_markers()
	return qa_get_story_state()


func qa_get_npc_audit() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rec in _npcs:
		var root := rec["root"] as Node3D
		var min_y := 9999.0
		var max_y := -9999.0
		var min_x := 9999.0
		var max_x := -9999.0
		var mesh_cnt := 0
		var has_col := false
		for ch in root.find_children("*", "", true, false):
			if ch is StaticBody3D and ((ch as StaticBody3D).collision_layer & 2) != 0:
				has_col = true
			elif ch is MeshInstance3D:
				var mi := ch as MeshInstance3D
				if mi.mesh == null:
					continue
				mesh_cnt += 1
				var aabb: AABB = mi.mesh.get_aabb()
				var xf_rel: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
				for ci in range(8):
					var pt: Vector3 = xf_rel * aabb.get_endpoint(ci)
					min_y = minf(min_y, pt.y)
					max_y = maxf(max_y, pt.y)
					min_x = minf(min_x, pt.x)
					max_x = maxf(max_x, pt.x)
		var mk := rec.get("marker", null) as Label3D
		out.append({
			"id": str(rec["id"]),
			"name": str(rec["name"]),
			"hero": bool(rec.get("hero", false)),
			"pos": rec["pos"] as Vector3,
			"height_m": maxf(0.0, max_y - min_y) if mesh_cnt > 0 else 0.0,
			"width_m": maxf(0.0, max_x - min_x) if mesh_cnt > 0 else 0.0,
			"min_y": min_y,
			"max_y": max_y,
			"mesh_count": mesh_cnt,
			"has_layer2_col": has_col,
			"marker_text": mk.text if is_instance_valid(mk) else "",
		})
	return out


func get_progress_snapshot() -> Dictionary:
	return {
		"npc_count": _npcs.size(),
		"hero_npc_count": 6,
		"story_done": (state.get("story_steps_done", []) as Array).size(),
		"story_completed": bool(state.get("story_completed", false)),
		"story_drum_rung": bool(state.get("story_drum_rung", false)),
		"riddle_count": RIDDLES.size(),
		"riddles_solved": (state.get("riddles_solved", []) as Array).size(),
		"touhu_hits": int(state.get("touhu_hits", 0)),
		"lotus_released": int(state.get("lotus_released", 0)),
		"cargo_done": (state.get("cargo_completed", []) as Array).size(),
		"cargo_active": str(state.get("active_cargo", "")),
		"stage_done": (state.get("stage_cleared", []) as Array).size(),
		"keepsake_count": (state.get("keepsakes", []) as Array).size(),
		"prosperity_tier": int(state.get("prosperity_tier", 0)),
		"hand_lantern": bool(state.get("hand_lantern", false)),
		"hand_lantern_attached": _hand_lantern_attached_arm,
		"tongbao": int(state.get("tongbao", 0)),
		"handheld_item": str(state.get("handheld_item", "")),
		"journal_count": (state.get("journal_checks", []) as Array).size(),
		"journal_checks": state.get("journal_checks", []),
		"indoor_zone_id": _current_indoor_id,
		"seated_first_person": _seat_first_person,
		"seated": not _seated_spot.is_empty(),
	}


func qa_eat_food(item_id: String = "hand_baozi") -> void:
	consume_food_or_drink(item_id)


func qa_equip_handheld(item_id: String = "hand_fish_lantern") -> void:
	equip_handheld_item(item_id, "custom_craft")


func qa_watch_moon_opera() -> void:
	_watch_stage_opera_seated("qingping")


func qa_toggle_seat_perspective() -> void:
	if not _seated_spot.is_empty():
		_seat_first_person = not _seat_first_person
		if layer != null and layer.player != null:
			V7Play.set_player_visual_visible(layer.player, not _seat_first_person)


func qa_leave_seat() -> void:
	_leave_seat()


func qa_meet_peddler() -> void:
	_buy_from_peddler("ST_45", "hand_sachet")


func qa_cheer_baixi() -> void:
	_earn_tongbao(15, "baixi_cheer")


# === 自动化 QA 探针钩子 ===
func qa_play_touhu_hit() -> void:
	_register_touhu_hit()


func qa_release_lotus() -> void:
	_release_lotus_at(_lotus_spots[0])


func qa_solve_riddle(idx: int) -> void:
	_submit_riddle_answer(idx, int(RIDDLES[idx]["ans"]))


func qa_accept_and_complete_cargo(order_id: String) -> void:
	_accept_cargo_order(order_id)
	notify_cargo_arrived("")
	_complete_active_cargo()


func qa_complete_stage_song(song_id: String) -> void:
	_start_stage_song(song_id)
	_stage_hits = _stage_seq.size()
	_finish_stage_song()


func get_cultural_corpus_texts() -> Array[String]:
	var texts: Array[String] = []
	for rec in _npcs:
		texts.append(str(rec["name"]) + " " + str(rec["title"]) + " " + str(rec["greet"]))
	for rd in RIDDLES:
		texts.append(str(rd["q"]) + " " + ",".join(rd["opts"]))
	for od in CARGO_ORDERS:
		texts.append(str(od["name"]))
	for sk in STAGE_SONGS.keys():
		texts.append(str(STAGE_SONGS[sk]["name"]))
	return texts


func migrate_legacy_player_spawn(p_node: Node3D = null) -> bool:
	var p: Node3D = p_node if p_node != null else (layer.player as Node3D if layer != null else null)
	if not is_instance_valid(p):
		return false
	var pos: Vector3 = p.global_position
	var in_old_v21_island: bool = (pos.x >= -480.0 and pos.x <= -160.0 and pos.z >= 575.0 and pos.z <= 840.0)
	var stuck_under_old_island: bool = (pos.x < -120.0 and pos.z > 570.0 and pos.y < -2.6)
	var inside_v5_building: bool = false
	for b_var in LayoutV3.get_buildings():
		var b := b_var as Dictionary
		var loc: Vector3 = LayoutV3.building_xf(b).affine_inverse() * pos
		var hw := float(b["width"]) * 0.45
		var hd := float(b["depth"]) * 0.45
		if absf(loc.x) < hw and absf(loc.z) < hd and loc.y >= -0.4 and loc.y < 4.5:
			# 放行所有 V6/V7 可进入建筑，仅迁移嵌在实心 A 档商铺内部的老玩家坐标
			var r := str(b.get("role", ""))
			if not (r in ["wangchao_tavern_v6", "cloth_shop_v6", "lantern_workshop_v6", "tea_house_2f", "tavern_3f_corner", "silk_shop_2f", "lantern_shop_2f", "workshop_keepsake_1f", "food_hall_v7", "cargo_office", "water_theater_v7", "bamboo_teahouse_v7", "bookstore_hall", "apothecary_hall", "celadon_hall"]):
				inside_v5_building = true
				break
	if not (in_old_v21_island or stuck_under_old_island or inside_v5_building):
		return false
	var safe_pos := Vector3(LayoutV3.WEST_ST_X, LayoutV3.DECK_Y_UPPER + 0.25, LayoutV3.Z_MIN - 3.0)
	p.global_position = safe_pos
	if p is CharacterBody3D:
		(p as CharacterBody3D).velocity = Vector3.ZERO
	_toast("已按新版沧溟古坊市图谱迁回北坊大门 · 原百宝匣与赏灯进度已保留")
	return true


func set_npc_labels_visible(vis: bool) -> void:
	for rec in _npcs:
		var lbl := rec.get("lbl", null) as Label3D
		if is_instance_valid(lbl):
			lbl.visible = vis
		var mk := rec.get("marker", null) as Label3D
		if is_instance_valid(mk):
			mk.visible = vis and (not mk.text.is_empty())
