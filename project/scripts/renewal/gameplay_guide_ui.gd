extends CanvasLayer
## 《小鞠世界 · 玩法导览手册》（CanvasLayer = 38）。
## - 仅绑定 G 键开启 / 关闭（Esc 亦可关闭），支持数字键 1~6 切换 6 大主题页签
## - 顶部实时展示当前存档进度徽章与「当前所在区域智能推荐」
## - 每张玩法卡片支持「◈ 在地图查看」（聚焦新版山海星图）与「✦ 一键前往」（安全传送管线）
## - 视觉与现有《海风星图手札》保持一致：夜靛蓝 + 暖羊皮纸 + 鎏金 + 海沫薄荷

const COL_PARCHMENT := Color("#f6efe2")
const COL_PARCHMENT_ALT := Color("#efe5d3")
const COL_PARCHMENT_BORDER := Color("#d7c5a5")
const COL_INDIGO := Color(0.098, 0.137, 0.216, 0.95)
const COL_INDIGO_CARD := Color(0.145, 0.196, 0.298, 0.95)
const COL_INDIGO_DARK := Color(0.070, 0.102, 0.168, 0.96)
const COL_GOLD := Color("#e7c37c")
const COL_GOLD_DEEP := Color("#b58438")
const COL_MINT := Color("#7fd6c2")
const COL_INK := Color("#2c2520")
const COL_INK_MUTED := Color("#65574a")
const COL_CREAM := Color("#f6efe2")
const COL_MIST := Color("#bfd0e6")
const COL_SCRIM := Color(0.045, 0.070, 0.118, 0.64)

var owner_layer: Node
var atlas: RefCounted

var _built := false
var _open := false
var _active_tab := 0

var _scrim: ColorRect
var _panel: PanelContainer
var _subtitle_lbl: Label
var _progress_box: HBoxContainer
var _nearby_box: VBoxContainer
var _tab_buttons: Array[Button] = []
var _content_scroll: ScrollContainer
var _content_box: VBoxContainer

var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _mouse_owned := false
var _player_paused := false
var _saved_player_process := false
var _saved_player_physics := false


func _ready() -> void:
	self.layer = 38
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p_owner_layer: Node, shared_atlas: RefCounted) -> void:
	self.owner_layer = p_owner_layer
	atlas = shared_atlas
	self.layer = 38


func is_open() -> bool:
	return _open


func toggle_guide(tab_idx: int = -1) -> void:
	if _open:
		close_guide()
	else:
		open_guide(tab_idx if tab_idx >= 0 else _active_tab)


func open_guide(tab_idx: int = 0) -> void:
	if not _built:
		_build_ui()
	if _is_blocked_for_open():
		return
	# 若新版大地图开着，平滑切过来
	var wmap: Variant = owner_layer.get("world_map_ui") if owner_layer != null else null
	if wmap != null and wmap.has_method("is_open") and bool(wmap.call("is_open")):
		wmap.call("close_map")
	_active_tab = clampi(tab_idx, 0, 5)
	_open = true
	_scrim.visible = true
	_acquire_input_lock()
	_refresh_all()
	_sync_external_hud()


func close_guide() -> void:
	if not _open:
		return
	_open = false
	if _scrim != null:
		_scrim.visible = false
	_release_input_lock()
	_sync_external_hud()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if _open:
		if k.keycode == KEY_G or k.keycode == KEY_ESCAPE:
			close_guide()
			get_viewport().set_input_as_handled()
			return
		var tab_keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
		var kp_keys := [KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6]
		for i in range(6):
			if k.keycode == tab_keys[i] or k.keycode == kp_keys[i]:
				_switch_tab(i)
				get_viewport().set_input_as_handled()
				return
		return
	if k.keycode == KEY_G:
		if not _is_blocked_for_open():
			open_guide(_active_tab)
			get_viewport().set_input_as_handled()


func _is_blocked_for_open() -> bool:
	if owner_layer == null or owner_layer.get("main") == null:
		return true
	var main_node: Node = owner_layer.main
	if not bool(main_node.get("active_game")):
		return true
	var menu: Variant = main_node.get("menu")
	if menu is Control and (menu as Control).is_visible_in_tree():
		return true
	var modal: Variant = main_node.get("modal")
	if modal is Control and (modal as Control).is_visible_in_tree():
		return true
	var ov: Variant = owner_layer.get("overhead")
	if ov != null and bool(ov.get("enabled")):
		return true
	var pc: Variant = owner_layer.get("photo_camera")
	if pc != null and pc.has_method("is_viewfinder_active") and bool(pc.call("is_viewfinder_active")):
		return true
	var sui: Variant = owner_layer.get("story_ui")
	if sui != null and sui.has_method("is_blocking_input") and bool(sui.call("is_blocking_input")):
		return true
	# 若正在大地图中搜索输入框打字，不抢 G 键
	var wmap: Variant = owner_layer.get("world_map_ui")
	if wmap != null and wmap.has_method("is_search_focused") and bool(wmap.call("is_search_focused")):
		return true
	return false


func _acquire_input_lock() -> void:
	if not _mouse_owned:
		_mouse_owned = true
		var us: Variant = owner_layer.get("ui_state") if owner_layer != null else null
		if us != null and us.has_method("acquire_cursor"):
			us.call("acquire_cursor", "gameplay_guide_ui", Input.MOUSE_MODE_VISIBLE, 100, true)
		else:
			_saved_mouse_mode = Input.mouse_mode
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not _player_paused and owner_layer != null and owner_layer.get("player") != null:
		var p: Node = owner_layer.player
		if not bool(p.get("program_driven")):
			var tp: Variant = owner_layer.get("travel_play")
			var tp_owned: bool = is_instance_valid(tp) and bool(tp.get("_local_motion"))
			_saved_player_process = p.is_processing()
			_saved_player_physics = p.is_physics_processing() or tp_owned
			p.set("program_driven", true)
			p.set("automated_motion", false)
			p.set("automated_horizontal", Vector2.ZERO)
			p.set_process(false)
			p.set_physics_process(false)
			_player_paused = true


func _release_input_lock() -> void:
	if _player_paused and owner_layer != null and owner_layer.get("player") != null:
		var p: Node = owner_layer.player
		p.set("program_driven", false)
		p.set_process(_saved_player_process)
		p.set_physics_process(_saved_player_physics)
		_player_paused = false
	if _mouse_owned:
		_mouse_owned = false
		var us: Variant = owner_layer.get("ui_state") if owner_layer != null else null
		if us != null and us.has_method("release_cursor"):
			us.call("release_cursor", "gameplay_guide_ui")
		else:
			Input.mouse_mode = _saved_mouse_mode


func _sync_external_hud() -> void:
	if owner_layer == null:
		return
	var sui: Variant = owner_layer.get("story_ui")
	if sui != null and sui.has_method("_sync_tracker_visibility"):
		sui.call("_sync_tracker_visibility")


# ==============================================================================
# UI Construction
# ==============================================================================

func _make_box(bg: Color, border: Color, radius: int, pad_h: int, pad_v: int, bw: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = float(pad_h)
	s.content_margin_right = float(pad_h)
	s.content_margin_top = float(pad_v)
	s.content_margin_bottom = float(pad_v)
	return s


func _build_ui() -> void:
	_built = true
	_scrim = ColorRect.new()
	_scrim.name = "GuideScrim"
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.color = COL_SCRIM
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.visible = false
	add_child(_scrim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "GameplayGuidePanel"
	_panel.custom_minimum_size = Vector2(1260.0, 820.0)
	_panel.add_theme_stylebox_override("panel", _make_box(COL_INDIGO, Color(0.906, 0.765, 0.486, 0.78), 18, 28, 22, 2))
	center.add_child(_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 14)
	_panel.add_child(root_vb)

	# 1. Top Header
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	root_vb.add_child(head)

	var title_vb := VBoxContainer.new()
	title_vb.add_theme_constant_override("separation", 2)
	head.add_child(title_vb)

	var title := Label.new()
	title.text = "✦ 小鞠世界 · 玩法导览手册"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", COL_GOLD)
	title_vb.add_child(title)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.text = "当前位置：主岛 · 海风站"
	_subtitle_lbl.add_theme_font_size_override("font_size", 14)
	_subtitle_lbl.add_theme_color_override("font_color", COL_MIST)
	title_vb.add_child(_subtitle_lbl)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)

	_progress_box = HBoxContainer.new()
	_progress_box.add_theme_constant_override("separation", 8)
	head.add_child(_progress_box)

	var map_btn := Button.new()
	map_btn.text = "◈ 山海星图 [M]"
	map_btn.focus_mode = Control.FOCUS_NONE
	map_btn.add_theme_font_size_override("font_size", 15)
	map_btn.add_theme_color_override("font_color", COL_CREAM)
	map_btn.add_theme_stylebox_override("normal", _make_box(Color("#1f4e52"), COL_MINT, 10, 14, 8, 1))
	map_btn.add_theme_stylebox_override("hover", _make_box(Color("#2a686d"), COL_GOLD, 10, 14, 8, 1))
	map_btn.pressed.connect(func() -> void: _jump_to_map(""))
	head.add_child(map_btn)

	var close_btn := Button.new()
	close_btn.text = "✕ 关闭 [G]"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 15)
	close_btn.add_theme_color_override("font_color", COL_CREAM)
	close_btn.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.55), 10, 14, 8, 1))
	close_btn.add_theme_stylebox_override("hover", _make_box(Color(0.24, 0.29, 0.40, 0.96), COL_GOLD, 10, 14, 8, 1))
	close_btn.pressed.connect(func() -> void: close_guide())
	head.add_child(close_btn)

	# 2. Current-Region Smart Recommendations Strip
	var nearby_panel := PanelContainer.new()
	nearby_panel.add_theme_stylebox_override("panel", _make_box(COL_INDIGO_DARK, Color(0.498, 0.839, 0.761, 0.42), 12, 16, 10, 1))
	root_vb.add_child(nearby_panel)

	_nearby_box = VBoxContainer.new()
	_nearby_box.add_theme_constant_override("separation", 8)
	nearby_panel.add_child(_nearby_box)

	# 3. 6-Tab Strip
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	root_vb.add_child(tab_row)
	_tab_buttons.clear()
	var tab_titles := ["① 快速上手", "② 四大片区", "③ 海陆游乐", "④ 五路登空", "⑤ 寻光主线", "⑥ 实拍手札"]
	for i in range(tab_titles.size()):
		var tb := Button.new()
		tb.text = tab_titles[i]
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_theme_font_size_override("font_size", 15)
		var idx := i
		tb.pressed.connect(func() -> void: _switch_tab(idx))
		tab_row.add_child(tb)
		_tab_buttons.append(tb)

	# 4. Scrollable Content Area
	_content_scroll = ScrollContainer.new()
	_content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.add_child(_content_scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 12)
	_content_scroll.add_child(_content_box)

	var credit := Label.new()
	credit.text = "开源美术致谢：部分建筑纹理与城镇街景模型改编自 Yuushya Townscape（GeometryCoco，CC BY-NC-SA 4.0，gitee.com/yuushyatownscape/yuushya-townscape）"
	credit.add_theme_font_size_override("font_size", 11)
	credit.add_theme_color_override("font_color", COL_MIST)
	root_vb.add_child(credit)


func _switch_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, 5)
	_refresh_tab_content()


func _refresh_all() -> void:
	if atlas == null:
		return
	var ppos: Vector3 = owner_layer.player.global_position if (owner_layer != null and owner_layer.get("player") is Node3D) else Vector3(289.0, 3.7, 248.0)
	var rec: Dictionary = atlas.call("get_nearby_recommendations", ppos)
	_subtitle_lbl.text = "当前所在：%s  ·  %s  （按数字键 1-6 可速切页签）" % [
		str(rec.get("sector_name", "主岛城镇")), str(rec.get("region_label", "海风站"))
	]
	_refresh_progress_pills()
	_refresh_nearby_strip(rec)
	_refresh_tab_content()


func _refresh_progress_pills() -> void:
	_clear(_progress_box)
	var prog: Dictionary = atlas.call("get_live_progress")
	var items := [
		["印章 %d/%d" % [int(prog["stamps_done"]), int(prog["stamps_total"])], COL_GOLD],
		["实拍 %d/%d" % [int(prog["photos_done"]), int(prog["photos_total"])], COL_MINT],
		["景签 %d/%d" % [int(prog["sky_signs_done"]), int(prog["sky_signs_total"])], Color("#96c5ff")],
		["星桥 %d/%d" % [int(prog["bridges_done"]), int(prog["bridges_total"])], Color("#f6c28b")],
	]
	for it in items:
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", _make_box(Color(0.16, 0.22, 0.34, 0.92), Color(it[1].r, it[1].g, it[1].b, 0.55), 10, 10, 5, 1))
		var lbl := Label.new()
		lbl.text = str(it[0])
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", it[1])
		pill.add_child(lbl)
		_progress_box.add_child(pill)


func _refresh_nearby_strip(rec: Dictionary) -> void:
	_clear(_nearby_box)
	var cap := Label.new()
	cap.text = "✦ 脚边就能玩 · 「%s」周边推荐" % str(rec.get("region_label", "海风站"))
	cap.add_theme_font_size_override("font_size", 14)
	cap.add_theme_color_override("font_color", COL_MINT)
	_nearby_box.add_child(cap)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_nearby_box.add_child(row)

	var items: Array = rec.get("items", [])
	for it in items:
		if not (it is Dictionary):
			continue
		var d := it as Dictionary
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_box(Color(0.145, 0.204, 0.305, 0.92), Color(0.906, 0.765, 0.486, 0.38), 10, 12, 8, 1))
		row.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var t := Label.new()
		t.text = str(d.get("title", ""))
		t.add_theme_font_size_override("font_size", 14)
		t.add_theme_color_override("font_color", COL_CREAM)
		cv.add_child(t)

		var h := Label.new()
		h.text = str(d.get("hint", ""))
		h.add_theme_font_size_override("font_size", 12)
		h.add_theme_color_override("font_color", COL_MIST)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(h)

		var pid := str(d.get("place_id", ""))
		var btns := HBoxContainer.new()
		btns.add_theme_constant_override("separation", 6)
		cv.add_child(btns)
		btns.add_child(_make_action_btn("◈ 地图标亮", false, func() -> void: _jump_to_map(pid)))
		btns.add_child(_make_action_btn("✦ 一键前往", true, func() -> void: _travel_to_place_id(pid)))


func _refresh_tab_content() -> void:
	for i in range(_tab_buttons.size()):
		var b := _tab_buttons[i]
		if i == _active_tab:
			b.add_theme_color_override("font_color", COL_INK)
			b.add_theme_stylebox_override("normal", _make_box(COL_GOLD, COL_CREAM, 10, 10, 8, 1))
			b.add_theme_stylebox_override("hover", _make_box(Color("#f2d598"), COL_CREAM, 10, 10, 8, 1))
		else:
			b.add_theme_color_override("font_color", COL_CREAM)
			b.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.32), 10, 10, 8, 1))
			b.add_theme_stylebox_override("hover", _make_box(Color(0.20, 0.27, 0.39, 0.95), COL_GOLD, 10, 10, 8, 1))

	_clear(_content_box)
	if _content_scroll != null:
		_content_scroll.scroll_vertical = 0

	var tabs: Array = atlas.call("get_guide_tabs")
	if _active_tab >= tabs.size():
		return
	var tab: Dictionary = tabs[_active_tab]

	# Section Banner
	var intro_box := PanelContainer.new()
	intro_box.add_theme_stylebox_override("panel", _make_box(Color(0.14, 0.19, 0.29, 0.88), Color(0.906, 0.765, 0.486, 0.35), 12, 16, 12, 1))
	_content_box.add_child(intro_box)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 4)
	intro_box.add_child(iv)
	var ititle := Label.new()
	ititle.text = str(tab.get("title", ""))
	ititle.add_theme_font_size_override("font_size", 19)
	ititle.add_theme_color_override("font_color", COL_GOLD)
	iv.add_child(ititle)
	var idesc := Label.new()
	idesc.text = str(tab.get("intro", ""))
	idesc.add_theme_font_size_override("font_size", 14)
	idesc.add_theme_color_override("font_color", COL_CREAM)
	idesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(idesc)

	# Keycap Cheat-Sheet Grid (for Tab 0)
	var key_rows: Variant = tab.get("key_rows", null)
	if key_rows is Array and not (key_rows as Array).is_empty():
		var kgrid := GridContainer.new()
		kgrid.columns = 2
		kgrid.add_theme_constant_override("h_separation", 12)
		kgrid.add_theme_constant_override("v_separation", 8)
		_content_box.add_child(kgrid)
		for kr in (key_rows as Array):
			if not (kr is Array) or (kr as Array).size() < 2:
				continue
			var row_panel := PanelContainer.new()
			row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_panel.add_theme_stylebox_override("panel", _make_box(COL_PARCHMENT, COL_PARCHMENT_BORDER, 10, 12, 8, 1))
			kgrid.add_child(row_panel)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			row_panel.add_child(hb)

			var cap := PanelContainer.new()
			cap.custom_minimum_size = Vector2(142.0, 0.0)
			cap.add_theme_stylebox_override("panel", _make_box(COL_INDIGO, COL_GOLD, 7, 10, 4, 1))
			var cl := Label.new()
			cl.text = str((kr as Array)[0])
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cl.add_theme_font_size_override("font_size", 13)
			cl.add_theme_color_override("font_color", COL_GOLD)
			cap.add_child(cl)
			hb.add_child(cap)

			var dl := Label.new()
			dl.text = str((kr as Array)[1])
			dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dl.add_theme_font_size_override("font_size", 14)
			dl.add_theme_color_override("font_color", COL_INK)
			hb.add_child(dl)

	# 2-Column Warm Parchment Feature Cards
	var cards: Variant = tab.get("cards", [])
	if cards is Array and not (cards as Array).is_empty():
		var cgrid := GridContainer.new()
		cgrid.columns = 2
		cgrid.add_theme_constant_override("h_separation", 12)
		cgrid.add_theme_constant_override("v_separation", 12)
		_content_box.add_child(cgrid)
		for raw in (cards as Array):
			if not (raw is Dictionary):
				continue
			var cd := raw as Dictionary
			cgrid.add_child(_build_feature_card(cd))


func _build_feature_card(cd: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_box(COL_PARCHMENT, COL_PARCHMENT_BORDER, 12, 16, 14, 1))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)

	var title := Label.new()
	title.text = str(cd.get("title", ""))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", COL_INK)
	top.add_child(title)

	var badge_txt := str(cd.get("badge", ""))
	if not badge_txt.is_empty():
		var bp := PanelContainer.new()
		bp.add_theme_stylebox_override("panel", _make_box(Color("#e8dcc4"), COL_GOLD_DEEP, 8, 10, 3, 1))
		var bl := Label.new()
		bl.text = badge_txt
		bl.add_theme_font_size_override("font_size", 12)
		bl.add_theme_color_override("font_color", Color("#6e4a12"))
		bp.add_child(bl)
		top.add_child(bp)

	var desc := Label.new()
	desc.text = str(cd.get("desc", ""))
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 14)
	desc.add_theme_color_override("font_color", COL_INK_MUTED)
	vb.add_child(desc)

	var pid := str(cd.get("place_id", ""))
	if not pid.is_empty():
		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 8)
		vb.add_child(foot)
		var fsp := Control.new()
		fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(fsp)
		foot.add_child(_make_action_btn("◈ 在地图查看", false, func() -> void: _jump_to_map(pid)))
		foot.add_child(_make_action_btn("✦ 一键前往", true, func() -> void: _travel_to_place_id(pid)))

	return card


func _make_action_btn(label: String, primary: bool, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 13)
	if primary:
		btn.add_theme_color_override("font_color", COL_CREAM)
		btn.add_theme_stylebox_override("normal", _make_box(Color("#234d49"), COL_GOLD, 8, 12, 5, 1))
		btn.add_theme_stylebox_override("hover", _make_box(Color("#2e6660"), Color("#fff0c4"), 8, 12, 5, 1))
	else:
		btn.add_theme_color_override("font_color", COL_CREAM)
		btn.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.55), 8, 12, 5, 1))
		btn.add_theme_stylebox_override("hover", _make_box(Color(0.22, 0.29, 0.42, 0.96), COL_GOLD, 8, 12, 5, 1))
	btn.pressed.connect(cb)
	return btn


func _jump_to_map(place_id: String) -> void:
	close_guide()
	if owner_layer == null:
		return
	var wmap: Variant = owner_layer.get("world_map_ui")
	if wmap != null and wmap.has_method("open_map"):
		wmap.call("open_map", place_id)


func _travel_to_place_id(place_id: String) -> void:
	if atlas == null or owner_layer == null:
		return
	var places_by_id: Dictionary = atlas.get("places_by_id")
	if not places_by_id.has(place_id):
		return
	var place: Dictionary = places_by_id[place_id]
	var target: Vector3 = place.get("safe", place.get("pos", Vector3.ZERO)) as Vector3
	var label := str(place.get("name", "目的地"))
	atlas.call("record_recent", place_id)
	close_guide()
	var mm: Variant = owner_layer.get("map_marker")
	if mm != null and mm.has_method("travel_to"):
		mm.call("travel_to", target, label)


func _clear(node: Node) -> void:
	if node == null:
		return
	for c in node.get_children():
		c.queue_free()
