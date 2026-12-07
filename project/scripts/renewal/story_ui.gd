extends CanvasLayer
## 《海风星图·寻光之旅》治愈旅行日记风格界面层（CanvasLayer = 28）。
## 包含：
##   1. 右上角单行极简任务追踪条（H 键隐藏/展开，取景模式自动隐藏）
##   2. 底部温暖对话卡片（支持 1/2/3 键与鼠标点选分支，Esc 关闭，自动切换/恢复鼠标模式）
##   3. J 键《海风星图手札》四分页（主线星图 / 实拍相册 + 全屏灯箱 / 暖心回信 / 庆典与图鉴）
##   4. 顶部柔和淡入淡出 Toast 提示横幅

const UiTheme = preload("res://scripts/renewal/ui_theme.gd")

const COL_PARCHMENT := Color("#f6efe2")
const COL_PARCHMENT_ALT := Color("#efe5d3")
const COL_PARCHMENT_BORDER := Color("#d7c5a5")
const COL_INDIGO := Color(0.110, 0.149, 0.231, 0.92)
const COL_INDIGO_SOFT := Color(0.110, 0.149, 0.231, 0.80)
const COL_INDIGO_CARD := Color(0.145, 0.196, 0.298, 0.95)
const COL_GOLD := Color("#e7c37c")
const COL_GOLD_DEEP := Color("#b58438")
const COL_MINT := Color("#7fd6c2")
const COL_INK := Color("#2c2520")
const COL_INK_MUTED := Color("#65574a")
const COL_CREAM := Color("#f6efe2")
const COL_MIST := Color("#bfd0e6")
const COL_SCRIM := Color(0.055, 0.082, 0.133, 0.58)
const COL_LIGHTBOX_SCRIM := Color(0.035, 0.052, 0.088, 0.86)

var owner_layer: Node
var story: Node
var photo_cam: Node

var _ui_built: bool = false
var _modal_ui_built: bool = false
var _root: Control

# Tracker
var _tracker_panel: PanelContainer
var _tracker_label: Label
var _tracker_keys_label: Label
var _tracker_user_hidden: bool = false
var _viewfinder_hidden: bool = false
var _tracker_poll_timer: float = 0.0

# Toast
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween

# Dialogue
var _dialogue_holder: Control
var _dialogue_panel: PanelContainer
var _dlg_accent_bar: ColorRect
var _dlg_emblem_panel: PanelContainer
var _dlg_emblem_char_lbl: Label
var _dlg_emblem_sub_lbl: Label
var _dlg_name_lbl: Label
var _dlg_title_lbl: Label
var _dlg_weather_pill: PanelContainer
var _dlg_weather_lbl: Label
var _dlg_transport_pill: PanelContainer
var _dlg_transport_lbl: Label
var _dlg_greeting_lbl: Label
var _dlg_body_lbl: Label
var _dlg_update_lbl: Label
var _dlg_choices_box: VBoxContainer
var _dialogue_open: bool = false
var _current_dialogue: Dictionary = {}
var _current_choices: Array[Dictionary] = []
var _current_ui_style: String = "default"

# Journal
var _journal_scrim: ColorRect
var _journal_panel: PanelContainer
var _journal_open: bool = false
var _active_tab: int = 0
var _tab_buttons: Array[Button] = []
var _journal_subtitle_lbl: Label
var _journal_content_scroll: ScrollContainer
var _journal_content_box: VBoxContainer
var _loaded_album_textures: int = 0
var _album_tex_cache: Dictionary = {} # abs_path -> {"mtime": int, "tex": ImageTexture}

# Lightbox
var _lightbox_scrim: ColorRect
var _lightbox_tex: TextureRect
var _lightbox_title: Label
var _lightbox_caption: Label
var _lightbox_meta: Label
var _lightbox_open: bool = false

# Mouse mode restore
var _mouse_captured_by_ui: bool = false
var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	self.layer = 28
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not _ui_built:
		_build_ui()


func setup(p_owner_layer: Node, p_story: Node, p_photo: Node) -> void:
	owner_layer = p_owner_layer
	story = p_story
	photo_cam = p_photo
	self.layer = 28
	if not _ui_built:
		_build_ui()
	_connect_story_signals()
	refresh_tracker()
	_sync_tracker_visibility()


func is_blocking_input() -> bool:
	return _dialogue_open or _journal_open or _lightbox_open


func is_journal_open() -> bool:
	return _journal_open


func is_dialogue_visible() -> bool:
	return _dialogue_open


func get_loaded_album_texture_count() -> int:
	return _loaded_album_textures


func get_current_dialogue_state() -> Dictionary:
	return {
		"open": _dialogue_open,
		"ui_style": _current_ui_style,
		"choice_count": _current_choices.size(),
		"choice_button_count": _dlg_choices_box.get_child_count() if _dlg_choices_box != null else 0,
		"emblem_visible": _dlg_emblem_panel.visible if _dlg_emblem_panel != null else false,
		"emblem_char": _dlg_emblem_char_lbl.text if _dlg_emblem_char_lbl != null else "",
		"npc_name": _dlg_name_lbl.text if _dlg_name_lbl != null else "",
		"tab_count": _tab_buttons.size(),
		"active_tab": _active_tab,
		"journal_open": _journal_open,
		"journal_items": _journal_content_box.get_child_count() if _journal_content_box != null else 0,
		"tracker_text": _tracker_label.text if _tracker_label != null else "",
	}


func set_viewfinder_hidden(hidden: bool) -> void:
	_viewfinder_hidden = hidden
	if hidden:
		if _dialogue_open:
			close_dialogue()
		if _lightbox_open:
			_close_lightbox()
		if _journal_open:
			_close_journal()
	_sync_tracker_visibility()
	if _toast_panel != null and hidden:
		_toast_panel.visible = false


func open_journal(tab_idx: int = 0) -> void:
	if not _ui_built:
		_build_ui()
	_ensure_modal_ui()
	if _viewfinder_hidden:
		return
	if _dialogue_open:
		close_dialogue()
	_active_tab = clampi(tab_idx, 0, 4)
	_journal_open = true
	if _journal_scrim != null:
		_journal_scrim.visible = true
	_update_mouse_mode()
	_sync_tracker_visibility()
	refresh_journal()


func close_all() -> void:
	if _lightbox_open:
		_close_lightbox()
	if _journal_open:
		_close_journal()
	if _dialogue_open:
		close_dialogue()
	_sync_tracker_visibility()


func open_custom_dialogue(payload: Dictionary) -> void:
	var p := payload.duplicate(true)
	p["_custom"] = true
	show_dialogue(p)


func show_dialogue(payload: Dictionary) -> void:
	if not _ui_built:
		_build_ui()
	_ensure_modal_ui()
	if payload.is_empty():
		close_dialogue()
		return
	if bool(payload.get("closed", false)):
		var closed_update: String = str(payload.get("quest_update", ""))
		if not closed_update.is_empty():
			show_toast(closed_update)
		close_dialogue()
		refresh_tracker()
		return
	if payload.has("ok") and not bool(payload.get("ok", true)):
		close_dialogue()
		return
	if _lightbox_open:
		_close_lightbox()
	if _journal_open:
		_close_journal()
	_current_dialogue = payload.duplicate(true)
	_dialogue_open = true
	if _dialogue_holder != null:
		_dialogue_holder.visible = true
	_populate_dialogue_card(payload)
	_update_mouse_mode()
	_sync_tracker_visibility()


func close_dialogue() -> void:
	var was_open: bool = _dialogue_open
	_dialogue_open = false
	_current_dialogue.clear()
	_current_choices.clear()
	if _dialogue_holder != null:
		_dialogue_holder.visible = false
	if was_open and story != null and story.has_method("set_dialogue_open"):
		story.call("set_dialogue_open", false)
	_update_mouse_mode()
	_sync_tracker_visibility()


func show_toast(text: String) -> void:
	if text.strip_edges().is_empty():
		return
	if not _ui_built:
		_build_ui()
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = "✦  " + text
	if _viewfinder_hidden:
		_toast_panel.visible = false
		return
	_toast_panel.visible = true
	_toast_panel.modulate.a = 0.0
	if _toast_tween != null and is_instance_valid(_toast_tween):
		_toast_tween.kill()
	if not is_inside_tree():
		_toast_panel.modulate.a = 1.0
		return
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.20)
	_toast_tween.tween_interval(3.2)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.45)
	_toast_tween.tween_callback(func() -> void:
		if _toast_panel != null:
			_toast_panel.visible = false
	)


func refresh_tracker() -> void:
	if _tracker_label == null:
		return
	var txt: String = "海风起航 · 寻访海风站站长林汐"
	var baz_txt: String = _get_bazaar_tracker_override()
	if not baz_txt.is_empty():
		txt = baz_txt
	elif story != null and story.has_method("get_tracker_text"):
		var raw: Variant = story.call("get_tracker_text")
		var s: String = str(raw).strip_edges()
		if not s.is_empty():
			txt = s
	_tracker_label.text = "✦ %s" % txt


func _get_bazaar_tracker_override() -> String:
	if owner_layer == null:
		return ""
	var baz: Variant = owner_layer.get("ancient_bazaar")
	if baz == null or not is_instance_valid(baz):
		return ""
	var gp: Variant = baz.get("gameplay")
	if gp == null or not is_instance_valid(gp) or not gp.has_method("get_bazaar_tracker_text"):
		return ""
	var p: Variant = owner_layer.get("player")
	if not (p is Node3D) or not is_instance_valid(p):
		return ""
	return str(gp.call("get_bazaar_tracker_text", (p as Node3D).global_position)).strip_edges()


func refresh_journal() -> void:
	if not _ui_built or _journal_content_box == null:
		return
	_update_tab_button_styles()
	_clear_children(_journal_content_box)
	var snap: Dictionary = _get_snapshot()
	var w_lbl: String = str(snap.get("weather_label", ""))
	var t_lbl: String = str(snap.get("transport_label", ""))
	var sky_lbl: String = str(snap.get("sky_entry_label", ""))
	var meta_parts: Array[String] = []
	if not w_lbl.is_empty():
		meta_parts.append("天时：" + w_lbl)
	if not t_lbl.is_empty():
		meta_parts.append("出行：" + t_lbl)
	if not sky_lbl.is_empty():
		meta_parts.append("登空：" + sky_lbl)
	if _journal_subtitle_lbl != null:
		_journal_subtitle_lbl.text = "  ·  ".join(meta_parts) if not meta_parts.is_empty() else "海风与星光的温暖旅途记录"

	if _active_tab == 0:
		_build_tab_chapters(snap)
	elif _active_tab == 1:
		_build_tab_album(snap)
	elif _active_tab == 2:
		_build_tab_deliveries(snap)
	elif _active_tab == 3:
		_build_tab_celebration(snap)
	else:
		_build_tab_bazaar()
	if _journal_content_scroll != null:
		_journal_content_scroll.scroll_vertical = 0


func _connect_story_signals() -> void:
	if story == null:
		return
	if story.has_signal("dialogue_requested") and not story.is_connected("dialogue_requested", _on_dialogue_requested):
		story.connect("dialogue_requested", _on_dialogue_requested)
	if story.has_signal("quest_state_changed") and not story.is_connected("quest_state_changed", _on_quest_state_changed):
		story.connect("quest_state_changed", _on_quest_state_changed)
	if story.has_signal("toast_requested") and not story.is_connected("toast_requested", _on_toast_requested):
		story.connect("toast_requested", _on_toast_requested)
	if story.has_signal("celebration_triggered") and not story.is_connected("celebration_triggered", _on_celebration_triggered):
		story.connect("celebration_triggered", _on_celebration_triggered)


func _on_dialogue_requested(payload: Dictionary) -> void:
	show_dialogue(payload)


func _on_quest_state_changed() -> void:
	refresh_tracker()
	if _journal_open:
		refresh_journal()


func _on_toast_requested(text: String) -> void:
	show_toast(text)


func _on_celebration_triggered() -> void:
	show_toast("星夜极光与流星烟花庆典已点亮望月屿！")
	refresh_tracker()
	if _journal_open:
		refresh_journal()


func _process(delta: float) -> void:
	_sync_tracker_visibility()
	_tracker_poll_timer += delta
	if _tracker_poll_timer >= 0.55:
		_tracker_poll_timer = 0.0
		refresh_tracker()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k: InputEventKey = event as InputEventKey
	if not k.pressed or k.echo:
		return

	if _lightbox_open:
		if k.keycode == KEY_ESCAPE:
			_close_lightbox()
			get_viewport().set_input_as_handled()
		return

	if _dialogue_open:
		if k.keycode == KEY_ESCAPE:
			close_dialogue()
			get_viewport().set_input_as_handled()
			return
		var picked: int = -1
		if k.keycode == KEY_1 or k.keycode == KEY_KP_1:
			picked = 0
		elif k.keycode == KEY_2 or k.keycode == KEY_KP_2:
			picked = 1
		elif k.keycode == KEY_3 or k.keycode == KEY_KP_3:
			picked = 2
		elif k.keycode == KEY_4 or k.keycode == KEY_KP_4:
			picked = 3
		elif k.keycode == KEY_5 or k.keycode == KEY_KP_5:
			picked = 4
		elif k.keycode == KEY_6 or k.keycode == KEY_KP_6:
			picked = 5
		if picked >= 0:
			_choose_dialogue_slot(picked)
			get_viewport().set_input_as_handled()
		return

	if _journal_open:
		if k.keycode == KEY_ESCAPE or k.keycode == KEY_J:
			_close_journal()
			get_viewport().set_input_as_handled()
			return
		if k.keycode == KEY_1 or k.keycode == KEY_KP_1:
			_switch_tab(0)
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_2 or k.keycode == KEY_KP_2:
			_switch_tab(1)
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_3 or k.keycode == KEY_KP_3:
			_switch_tab(2)
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_4 or k.keycode == KEY_KP_4:
			_switch_tab(3)
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_5 or k.keycode == KEY_KP_5:
			_switch_tab(4)
			get_viewport().set_input_as_handled()
		return

	if _viewfinder_hidden or _is_photo_active() or _is_other_modal_open():
		return

	if k.keycode == KEY_J:
		open_journal(_active_tab)
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_H:
		var dock: Variant = owner_layer.get("hud_dock") if owner_layer != null else null
		if dock != null:
			return
		_tracker_user_hidden = not _tracker_user_hidden
		_sync_tracker_visibility()
		if _tracker_user_hidden:
			show_toast("已收起任务追踪条，按 H 键重新展开")
		else:
			show_toast("已展开任务追踪条")
		get_viewport().set_input_as_handled()


func _is_photo_active() -> bool:
	if photo_cam != null and photo_cam.has_method("is_viewfinder_active"):
		return bool(photo_cam.call("is_viewfinder_active"))
	return false


func _is_other_modal_open() -> bool:
	if owner_layer != null:
		var main_node: Variant = owner_layer.get("main")
		if main_node is Node:
			var modal_v: Variant = (main_node as Node).get("modal")
			if modal_v is Control and (modal_v as Control).is_visible_in_tree():
				return true
		var ov_v: Variant = owner_layer.get("overhead")
		if ov_v is Node and bool((ov_v as Node).get("enabled")):
			return true
		var wmap_v: Variant = owner_layer.get("world_map_ui")
		if wmap_v is Node and wmap_v.has_method("is_open") and bool(wmap_v.call("is_open")):
			return true
		var gg_v: Variant = owner_layer.get("gameplay_guide_ui")
		if gg_v is Node and gg_v.has_method("is_open") and bool(gg_v.call("is_open")):
			return true
		var hp_v: Variant = owner_layer.get("haien_park")
		if hp_v is Node and hp_v.get("palace") != null and hp_v.get("palace").has_method("is_modal_open") and bool(hp_v.get("palace").call("is_modal_open")):
			return true
	return false


func _sync_tracker_visibility() -> void:
	if _tracker_panel == null:
		return
	var dock: Variant = owner_layer.get("hud_dock") if owner_layer != null else null
	var dock_hidden: bool = dock != null and dock.has_method("is_hud_user_hidden") and bool(dock.call("is_hud_user_hidden"))
	var hide_now: bool = _viewfinder_hidden or _tracker_user_hidden or dock_hidden or _journal_open or _lightbox_open or _is_other_modal_open()
	_tracker_panel.visible = not hide_now


func _update_mouse_mode() -> void:
	var want_ui: bool = is_blocking_input()
	var us: Variant = owner_layer.get("ui_state") if owner_layer != null else null
	if want_ui and not _mouse_captured_by_ui:
		_mouse_captured_by_ui = true
		if us != null and us.has_method("acquire_cursor"):
			us.call("acquire_cursor", "story_ui", Input.MOUSE_MODE_VISIBLE, 110, true)
		else:
			_saved_mouse_mode = Input.mouse_mode
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not want_ui and _mouse_captured_by_ui:
		_mouse_captured_by_ui = false
		if us != null and us.has_method("release_cursor"):
			us.call("release_cursor", "story_ui")
		else:
			Input.mouse_mode = _saved_mouse_mode


func _close_journal() -> void:
	_journal_open = false
	if _journal_scrim != null:
		_journal_scrim.visible = false
	_update_mouse_mode()
	_sync_tracker_visibility()


func _close_lightbox() -> void:
	_lightbox_open = false
	if _lightbox_scrim != null:
		_lightbox_scrim.visible = false
	_update_mouse_mode()


func _switch_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, 4)
	refresh_journal()


func _choose_dialogue_slot(slot_idx: int) -> void:
	if not _dialogue_open:
		return
	if _current_choices.is_empty():
		close_dialogue()
		return
	if slot_idx < 0 or slot_idx >= _current_choices.size():
		return
	var choice: Dictionary = _current_choices[slot_idx]
	if bool(_current_dialogue.get("_custom", false)):
		var cb_v: Variant = choice.get("callback", Callable())
		var cb_ret: Variant = null
		if cb_v is Callable and (cb_v as Callable).is_valid():
			cb_ret = (cb_v as Callable).call()
		var next_v: Variant = cb_ret if cb_ret is Dictionary else choice.get("next", {})
		if next_v is Dictionary and not (next_v as Dictionary).is_empty():
			open_custom_dialogue(next_v as Dictionary)
		else:
			close_dialogue()
		return
	var opt_index: int = int(choice.get("index", slot_idx))
	var npc_id: String = str(_current_dialogue.get("npc_id", ""))
	var node_id: String = str(_current_dialogue.get("node_id", ""))
	if story == null or not story.has_method("choose_dialogue_option"):
		close_dialogue()
		return
	var resp_v: Variant = story.call("choose_dialogue_option", npc_id, node_id, opt_index)
	if resp_v is Dictionary:
		var resp: Dictionary = resp_v as Dictionary
		if resp.is_empty() or bool(resp.get("closed", false)):
			var q_upd: String = str(resp.get("quest_update", ""))
			if not q_upd.is_empty():
				show_toast(q_upd)
			close_dialogue()
			refresh_tracker()
			return
		show_dialogue(resp)
	else:
		close_dialogue()
	refresh_tracker()


func _apply_dialogue_theme(payload: Dictionary, accent_col: Color) -> Color:
	var ui_style := str(payload.get("ui_style", "")).strip_edges()
	var is_bazaar := (ui_style == "bazaar_scroll") or payload.has("theme_bg") or payload.has("emblem_char")
	_current_ui_style = "bazaar_scroll" if is_bazaar else "default"

	var panel_bg := COL_INDIGO
	var panel_border := Color(0.906, 0.765, 0.486, 0.65)
	var name_col := COL_GOLD
	var title_col := COL_MIST
	var greet_col := Color("#cde5dc")
	var body_col := COL_CREAM
	var radius := 14

	if is_bazaar:
		panel_bg = Color.from_string(str(payload.get("theme_bg", "#231a16")), Color("#231a16"))
		panel_bg.a = 0.94
		panel_border = Color.from_string(str(payload.get("theme_border", "")), accent_col)
		panel_border.a = 0.85
		name_col = Color.from_string(str(payload.get("theme_name_color", "")), accent_col)
		title_col = Color.from_string(str(payload.get("theme_title_color", "#e2ccb0")), Color("#e2ccb0"))
		greet_col = Color.from_string(str(payload.get("theme_greet_color", "#f2ddb8")), Color("#f2ddb8"))
		body_col = Color.from_string(str(payload.get("theme_body_color", "#fbf3e4")), Color("#fbf3e4"))
		radius = 10

	if _dialogue_panel != null:
		_dialogue_panel.add_theme_stylebox_override("panel", _make_box_style(panel_bg, panel_border, radius, 24, 18, 2))
	if _dlg_name_lbl != null:
		_dlg_name_lbl.add_theme_color_override("font_color", name_col)
	if _dlg_title_lbl != null:
		_dlg_title_lbl.add_theme_color_override("font_color", title_col)
	if _dlg_greeting_lbl != null:
		_dlg_greeting_lbl.add_theme_color_override("font_color", greet_col)
	if _dlg_body_lbl != null:
		_dlg_body_lbl.add_theme_color_override("font_color", body_col)
	if _dlg_update_lbl != null:
		_dlg_update_lbl.add_theme_color_override("font_color", name_col)

	var emb_char := str(payload.get("emblem_char", "")).strip_edges()
	var emb_sub := str(payload.get("emblem_sub", "")).strip_edges()
	if _dlg_emblem_panel != null:
		_dlg_emblem_panel.visible = is_bazaar and not emb_char.is_empty()
		if _dlg_emblem_panel.visible:
			var emb_bg := Color.from_string(str(payload.get("emblem_bg", "#6b231c")), Color("#6b231c"))
			emb_bg.a = 0.94
			_dlg_emblem_panel.add_theme_stylebox_override("panel", _make_box_style(emb_bg, panel_border, 10, 10, 10, 2))
			if _dlg_emblem_char_lbl != null:
				_dlg_emblem_char_lbl.text = emb_char
				_dlg_emblem_char_lbl.add_theme_color_override("font_color", Color("#fff4dc"))
			if _dlg_emblem_sub_lbl != null:
				_dlg_emblem_sub_lbl.text = emb_sub
				_dlg_emblem_sub_lbl.visible = not emb_sub.is_empty()
				_dlg_emblem_sub_lbl.add_theme_color_override("font_color", name_col)
	return panel_border


func _populate_dialogue_card(payload: Dictionary) -> void:
	var accent_hex: String = str(payload.get("accent_color", ""))
	var accent_col: Color = Color.from_string(accent_hex, COL_GOLD) if not accent_hex.is_empty() else COL_GOLD
	if _dlg_accent_bar != null:
		_dlg_accent_bar.color = accent_col
	var theme_border_col: Color = _apply_dialogue_theme(payload, accent_col)

	var npc_name: String = str(payload.get("npc_name", "旅伴"))
	var npc_title: String = str(payload.get("npc_title", ""))
	_dlg_name_lbl.text = npc_name
	_dlg_title_lbl.text = ("·  " + npc_title) if not npc_title.is_empty() else ""

	var weather_tag: String = str(payload.get("weather_tag", "")).strip_edges()
	_dlg_weather_pill.visible = not weather_tag.is_empty()
	_dlg_weather_lbl.text = weather_tag

	var transport_tag: String = str(payload.get("transport_tag", "")).strip_edges()
	_dlg_transport_pill.visible = not transport_tag.is_empty()
	_dlg_transport_lbl.text = transport_tag

	var greeting: String = str(payload.get("greeting", "")).strip_edges()
	var body_text: String = str(payload.get("text", "")).strip_edges()
	var show_greeting: bool = not greeting.is_empty() and not body_text.begins_with(greeting)
	_dlg_greeting_lbl.visible = show_greeting
	_dlg_greeting_lbl.text = greeting if show_greeting else ""

	_dlg_body_lbl.text = body_text

	var q_upd: String = str(payload.get("quest_update", "")).strip_edges()
	_dlg_update_lbl.visible = not q_upd.is_empty()
	_dlg_update_lbl.text = "✦ " + q_upd

	_clear_children(_dlg_choices_box)
	_current_choices.clear()
	var comm_v: Variant = payload.get("commission", {})
	if comm_v is Dictionary and not (comm_v as Dictionary).is_empty():
		var comm: Dictionary = comm_v as Dictionary
		var comm_cid: String = str(comm.get("chapter_id", ""))
		var comm_title: String = str(comm.get("title", "探索委托"))
		var comm_sum: String = str(comm.get("summary", ""))
		var comm_card := PanelContainer.new()
		comm_card.add_theme_stylebox_override("panel", _make_box_style(Color(0.16, 0.21, 0.32, 0.94), COL_GOLD, 10, 14, 10, 1))
		_dlg_choices_box.add_child(comm_card)
		var cm_vb := VBoxContainer.new()
		cm_vb.add_theme_constant_override("separation", 6)
		comm_card.add_child(cm_vb)
		var cm_hdr := Label.new()
		cm_hdr.text = "✦ 接受任务委托 · " + comm_title
		cm_hdr.add_theme_font_size_override("font_size", 15)
		cm_hdr.add_theme_color_override("font_color", COL_GOLD)
		cm_vb.add_child(cm_hdr)
		if not comm_sum.is_empty():
			var cm_sum := Label.new()
			cm_sum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cm_sum.text = comm_sum
			cm_sum.add_theme_font_size_override("font_size", 13)
			cm_sum.add_theme_color_override("font_color", COL_CREAM)
			cm_vb.add_child(cm_sum)
		var cm_btns := HBoxContainer.new()
		cm_btns.add_theme_constant_override("separation", 10)
		cm_vb.add_child(cm_btns)
		var acc_btn := Button.new()
		acc_btn.text = "✦ 接受任务"
		acc_btn.focus_mode = Control.FOCUS_NONE
		UiTheme.style_button(acc_btn, "gold")
		acc_btn.pressed.connect(func() -> void:
			if story != null and story.has_method("accept_chapter"):
				story.call("accept_chapter", comm_cid)
			close_dialogue()
			refresh_tracker()
		)
		cm_btns.add_child(acc_btn)
		var defer_btn := Button.new()
		defer_btn.text = "稍后再说"
		defer_btn.focus_mode = Control.FOCUS_NONE
		UiTheme.style_button(defer_btn, "ghost")
		defer_btn.pressed.connect(func() -> void: close_dialogue())
		cm_btns.add_child(defer_btn)

	var raw_choices: Variant = payload.get("choices", [])
	if raw_choices is Array:
		for item in (raw_choices as Array):
			if item is Dictionary:
				_current_choices.append(item as Dictionary)

	if _current_choices.is_empty():
		if _dialogue_panel != null:
			_dialogue_panel.offset_top = -316.0
		_dlg_choices_box.add_theme_constant_override("separation", 7)
		var close_btn: Button = _make_dialogue_choice_button(0, "收下心意，继续旅途", "Esc 关闭", false, theme_border_col)
		close_btn.pressed.connect(func() -> void: close_dialogue())
		_dlg_choices_box.add_child(close_btn)
	else:
		var shown_cnt: int = mini(6, _current_choices.size())
		var compact: bool = shown_cnt > 3
		_dlg_choices_box.add_theme_constant_override("separation", 5 if compact else 7)
		if _dialogue_panel != null:
			_dialogue_panel.offset_top = -float(316 + maxi(0, shown_cnt - 3) * 42)
		for i in range(shown_cnt):
			var cd: Dictionary = _current_choices[i]
			var lbl: String = str(cd.get("label", "继续"))
			var hint: String = str(cd.get("hint", ""))
			var slot: int = i
			var btn: Button = _make_dialogue_choice_button(slot, lbl, hint, compact, theme_border_col)
			btn.pressed.connect(func() -> void: _choose_dialogue_slot(slot))
			_dlg_choices_box.add_child(btn)


func _get_snapshot() -> Dictionary:
	if story != null and story.has_method("get_journal_snapshot"):
		var raw: Variant = story.call("get_journal_snapshot")
		if raw is Dictionary:
			return raw as Dictionary
	return {}


# ==============================================================================
# UI Construction
# ==============================================================================

func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	_root = Control.new()
	_root.name = "StoryUIRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_tracker_ui()
	_build_toast_ui()


func _ensure_modal_ui() -> void:
	if _modal_ui_built:
		return
	if not _ui_built:
		_build_ui()
	_modal_ui_built = true
	_build_dialogue_ui()
	_build_journal_ui()
	_build_lightbox_ui()


func _make_box_style(bg: Color, border: Color, radius: int, pad_h: int, pad_v: int, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = float(pad_h)
	s.content_margin_right = float(pad_h)
	s.content_margin_top = float(pad_v)
	s.content_margin_bottom = float(pad_v)
	return s


func _build_tracker_ui() -> void:
	_tracker_panel = PanelContainer.new()
	_tracker_panel.name = "StoryTrackerBar"
	_tracker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker_panel.anchor_left = 1.0
	_tracker_panel.anchor_right = 1.0
	_tracker_panel.anchor_top = 0.0
	_tracker_panel.anchor_bottom = 0.0
	_tracker_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_tracker_panel.offset_right = -248.0
	_tracker_panel.offset_left = -748.0
	_tracker_panel.offset_top = 14.0
	_tracker_panel.offset_bottom = 48.0
	_tracker_panel.custom_minimum_size = Vector2(500.0, 34.0)
	const UiTheme := preload("res://scripts/renewal/ui_theme.gd")
	_tracker_panel.add_theme_stylebox_override("panel", UiTheme.make_box(UiTheme.COL_INDIGO_GLASS, Color(0.906, 0.765, 0.486, 0.52), 10, 12, 6))
	_root.add_child(_tracker_panel)

	var tr_row := HBoxContainer.new()
	tr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_row.add_theme_constant_override("separation", 8)
	_tracker_panel.add_child(tr_row)

	_tracker_label = Label.new()
	_tracker_label.name = "TrackerText"
	_tracker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tracker_label.clip_text = true
	_tracker_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tracker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_tracker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tracker_label.add_theme_font_size_override("font_size", 14)
	_tracker_label.add_theme_color_override("font_color", COL_CREAM)
	_tracker_label.text = "✦ 海风星图 · 寻访海风站站长林汐"
	tr_row.add_child(_tracker_label)

	_tracker_keys_label = Label.new()
	_tracker_keys_label.name = "TrackerHotkeys"
	_tracker_keys_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker_keys_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tracker_keys_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tracker_keys_label.add_theme_font_size_override("font_size", 13)
	_tracker_keys_label.add_theme_color_override("font_color", COL_GOLD)
	_tracker_keys_label.text = "｜ [G]玩法 [J]手札 [P]拍照 [H]隐"
	tr_row.add_child(_tracker_keys_label)


func _build_toast_ui() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "StoryToastBanner"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 0.0
	_toast_panel.anchor_bottom = 0.0
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.offset_left = -260.0
	_toast_panel.offset_right = 260.0
	_toast_panel.offset_top = 68.0
	_toast_panel.offset_bottom = 110.0
	_toast_panel.add_theme_stylebox_override("panel", _make_box_style(COL_INDIGO, COL_GOLD, 12, 22, 10, 1))
	_toast_panel.visible = false
	_root.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 16)
	_toast_label.add_theme_color_override("font_color", COL_PARCHMENT)
	_toast_panel.add_child(_toast_label)


func _build_dialogue_ui() -> void:
	_dialogue_holder = Control.new()
	_dialogue_holder.name = "DialogueHolder"
	_dialogue_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialogue_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_holder.visible = false
	_root.add_child(_dialogue_holder)

	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.name = "DialogueCard"
	_dialogue_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialogue_panel.anchor_left = 0.5
	_dialogue_panel.anchor_right = 0.5
	_dialogue_panel.anchor_top = 1.0
	_dialogue_panel.anchor_bottom = 1.0
	_dialogue_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dialogue_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dialogue_panel.offset_left = -490.0
	_dialogue_panel.offset_right = 490.0
	_dialogue_panel.offset_bottom = -28.0
	_dialogue_panel.offset_top = -316.0
	_dialogue_panel.add_theme_stylebox_override("panel", _make_box_style(COL_INDIGO, Color(0.906, 0.765, 0.486, 0.65), 14, 24, 18, 2))
	_dialogue_holder.add_child(_dialogue_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 10)
	_dialogue_panel.add_child(outer_vbox)

	_dlg_accent_bar = ColorRect.new()
	_dlg_accent_bar.custom_minimum_size = Vector2(0.0, 3.0)
	_dlg_accent_bar.color = COL_GOLD
	outer_vbox.add_child(_dlg_accent_bar)

	var content_row := HBoxContainer.new()
	content_row.add_theme_constant_override("separation", 18)
	outer_vbox.add_child(content_row)

	# 左侧古风印章 / 纹章卡片（仅集市古风主题对话时显露，大陆 NPC 自动隐藏）
	_dlg_emblem_panel = PanelContainer.new()
	_dlg_emblem_panel.name = "DialogueEmblemSeal"
	_dlg_emblem_panel.custom_minimum_size = Vector2(96.0, 118.0)
	_dlg_emblem_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dlg_emblem_panel.visible = false
	content_row.add_child(_dlg_emblem_panel)

	var emb_vbox := VBoxContainer.new()
	emb_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	emb_vbox.add_theme_constant_override("separation", 4)
	_dlg_emblem_panel.add_child(emb_vbox)

	_dlg_emblem_char_lbl = Label.new()
	_dlg_emblem_char_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dlg_emblem_char_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dlg_emblem_char_lbl.add_theme_font_size_override("font_size", 40)
	_dlg_emblem_char_lbl.add_theme_color_override("font_color", COL_CREAM)
	emb_vbox.add_child(_dlg_emblem_char_lbl)

	_dlg_emblem_sub_lbl = Label.new()
	_dlg_emblem_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dlg_emblem_sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dlg_emblem_sub_lbl.add_theme_font_size_override("font_size", 12)
	_dlg_emblem_sub_lbl.add_theme_color_override("font_color", COL_GOLD)
	emb_vbox.add_child(_dlg_emblem_sub_lbl)

	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 8)
	content_row.add_child(right_vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	right_vbox.add_child(header)

	_dlg_name_lbl = Label.new()
	_dlg_name_lbl.add_theme_font_size_override("font_size", 24)
	_dlg_name_lbl.add_theme_color_override("font_color", COL_GOLD)
	header.add_child(_dlg_name_lbl)

	_dlg_title_lbl = Label.new()
	_dlg_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_dlg_title_lbl.add_theme_font_size_override("font_size", 15)
	_dlg_title_lbl.add_theme_color_override("font_color", COL_MIST)
	header.add_child(_dlg_title_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_dlg_weather_pill = PanelContainer.new()
	_dlg_weather_pill.add_theme_stylebox_override("panel", _make_box_style(Color(0.20, 0.27, 0.39, 0.90), Color(0.50, 0.84, 0.76, 0.55), 10, 12, 4, 1))
	header.add_child(_dlg_weather_pill)
	_dlg_weather_lbl = Label.new()
	_dlg_weather_lbl.add_theme_font_size_override("font_size", 13)
	_dlg_weather_lbl.add_theme_color_override("font_color", COL_MINT)
	_dlg_weather_pill.add_child(_dlg_weather_lbl)

	_dlg_transport_pill = PanelContainer.new()
	_dlg_transport_pill.add_theme_stylebox_override("panel", _make_box_style(Color(0.27, 0.23, 0.16, 0.92), Color(0.906, 0.765, 0.486, 0.65), 10, 12, 4, 1))
	header.add_child(_dlg_transport_pill)
	_dlg_transport_lbl = Label.new()
	_dlg_transport_lbl.add_theme_font_size_override("font_size", 13)
	_dlg_transport_lbl.add_theme_color_override("font_color", COL_GOLD)
	_dlg_transport_pill.add_child(_dlg_transport_lbl)

	var esc_btn := Button.new()
	esc_btn.text = "✕ Esc"
	esc_btn.focus_mode = Control.FOCUS_NONE
	esc_btn.add_theme_font_size_override("font_size", 13)
	esc_btn.add_theme_color_override("font_color", COL_MIST)
	esc_btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.18, 0.23, 0.34, 0.80), Color(0.65, 0.72, 0.84, 0.35), 8, 10, 4, 1))
	esc_btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.26, 0.32, 0.45, 0.95), COL_GOLD, 8, 10, 4, 1))
	esc_btn.pressed.connect(func() -> void: close_dialogue())
	header.add_child(esc_btn)

	_dlg_greeting_lbl = Label.new()
	_dlg_greeting_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_greeting_lbl.add_theme_font_size_override("font_size", 15)
	_dlg_greeting_lbl.add_theme_color_override("font_color", Color("#cde5dc"))
	right_vbox.add_child(_dlg_greeting_lbl)

	_dlg_body_lbl = Label.new()
	_dlg_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_body_lbl.custom_minimum_size = Vector2(0.0, 54.0)
	_dlg_body_lbl.add_theme_font_size_override("font_size", 18)
	_dlg_body_lbl.add_theme_color_override("font_color", COL_CREAM)
	right_vbox.add_child(_dlg_body_lbl)

	_dlg_update_lbl = Label.new()
	_dlg_update_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_update_lbl.add_theme_font_size_override("font_size", 14)
	_dlg_update_lbl.add_theme_color_override("font_color", COL_GOLD)
	_dlg_update_lbl.visible = false
	right_vbox.add_child(_dlg_update_lbl)

	_dlg_choices_box = VBoxContainer.new()
	_dlg_choices_box.add_theme_constant_override("separation", 7)
	right_vbox.add_child(_dlg_choices_box)


func _make_dialogue_choice_button(slot_idx: int, label_text: String, hint_text: String, compact: bool = false, border_override: Color = COL_PARCHMENT_BORDER) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var display: String = "[%d]  %s" % [slot_idx + 1, label_text]
	if not hint_text.is_empty():
		display += "    ·  " + hint_text
	btn.text = display
	var fsz := 15 if compact else 16
	var pad_v := 6 if compact else 9
	var normal_bg := Color("#f8f0df") if _current_ui_style == "bazaar_scroll" else COL_PARCHMENT
	var norm_border := border_override if _current_ui_style == "bazaar_scroll" else COL_PARCHMENT_BORDER
	btn.add_theme_font_size_override("font_size", fsz)
	btn.add_theme_color_override("font_color", COL_INK)
	btn.add_theme_color_override("font_hover_color", COL_INK)
	btn.add_theme_color_override("font_pressed_color", COL_INK)
	btn.add_theme_stylebox_override("normal", _make_box_style(normal_bg, norm_border, 9, 16, pad_v, 1))
	btn.add_theme_stylebox_override("hover", _make_box_style(Color("#fff9ec"), COL_GOLD_DEEP, 9, 16, pad_v, 2))
	btn.add_theme_stylebox_override("pressed", _make_box_style(COL_PARCHMENT_ALT, COL_GOLD_DEEP, 9, 16, pad_v, 2))
	return btn


func _build_journal_ui() -> void:
	_journal_scrim = ColorRect.new()
	_journal_scrim.name = "JournalScrim"
	_journal_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_journal_scrim.color = COL_SCRIM
	_journal_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_journal_scrim.visible = false
	_root.add_child(_journal_scrim)

	_journal_panel = PanelContainer.new()
	_journal_panel.name = "JournalBookPanel"
	_journal_panel.anchor_left = 0.09
	_journal_panel.anchor_right = 0.91
	_journal_panel.anchor_top = 0.08
	_journal_panel.anchor_bottom = 0.92
	_journal_panel.add_theme_stylebox_override("panel", _make_box_style(COL_INDIGO, Color(0.906, 0.765, 0.486, 0.70), 16, 26, 22, 2))
	_journal_scrim.add_child(_journal_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 14)
	_journal_panel.add_child(main_vbox)

	# Title row
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 14)
	main_vbox.add_child(top_bar)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 2)
	top_bar.add_child(title_box)

	var title_lbl := Label.new()
	title_lbl.text = "✦  《海风星图手札》"
	title_lbl.add_theme_font_size_override("font_size", 26)
	title_lbl.add_theme_color_override("font_color", COL_GOLD)
	title_box.add_child(title_lbl)

	_journal_subtitle_lbl = Label.new()
	_journal_subtitle_lbl.add_theme_font_size_override("font_size", 14)
	_journal_subtitle_lbl.add_theme_color_override("font_color", COL_MIST)
	title_box.add_child(_journal_subtitle_lbl)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(top_spacer)

	var close_btn := Button.new()
	close_btn.text = "✕ 关闭手札 [J / Esc]"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 15)
	close_btn.add_theme_color_override("font_color", COL_CREAM)
	close_btn.add_theme_stylebox_override("normal", _make_box_style(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.45), 10, 16, 8, 1))
	close_btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.24, 0.30, 0.44, 0.96), COL_GOLD, 10, 16, 8, 1))
	close_btn.pressed.connect(func() -> void: _close_journal())
	top_bar.add_child(close_btn)

	# Tab strip
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 10)
	main_vbox.add_child(tab_bar)

	var tab_names: Array[String] = ["1 · 主线星图", "2 · 实拍相册", "3 · 暖心回信", "4 · 庆典与图鉴", "5 · 沧溟坊市"]
	_tab_buttons.clear()
	for i in range(tab_names.size()):
		var tb := Button.new()
		tb.text = tab_names[i]
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_theme_font_size_override("font_size", 16)
		var idx: int = i
		tb.pressed.connect(func() -> void: _switch_tab(idx))
		tab_bar.add_child(tb)
		_tab_buttons.append(tb)

	# Content scroll container
	_journal_content_scroll = ScrollContainer.new()
	_journal_content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_journal_content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journal_content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_vbox.add_child(_journal_content_scroll)

	_journal_content_box = VBoxContainer.new()
	_journal_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journal_content_box.add_theme_constant_override("separation", 14)
	_journal_content_scroll.add_child(_journal_content_box)


func _update_tab_button_styles() -> void:
	for i in range(_tab_buttons.size()):
		var tb: Button = _tab_buttons[i]
		if i == _active_tab:
			tb.add_theme_color_override("font_color", COL_INK)
			tb.add_theme_color_override("font_hover_color", COL_INK)
			tb.add_theme_stylebox_override("normal", _make_box_style(COL_PARCHMENT, COL_GOLD, 10, 14, 10, 2))
			tb.add_theme_stylebox_override("hover", _make_box_style(Color("#fff9ec"), COL_GOLD, 10, 14, 10, 2))
		else:
			tb.add_theme_color_override("font_color", COL_MIST)
			tb.add_theme_color_override("font_hover_color", COL_CREAM)
			tb.add_theme_stylebox_override("normal", _make_box_style(COL_INDIGO_CARD, Color(0.55, 0.65, 0.80, 0.30), 10, 14, 10, 1))
			tb.add_theme_stylebox_override("hover", _make_box_style(Color(0.20, 0.27, 0.40, 0.96), COL_GOLD, 10, 14, 10, 1))


func _build_lightbox_ui() -> void:
	_lightbox_scrim = ColorRect.new()
	_lightbox_scrim.name = "AlbumLightbox"
	_lightbox_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lightbox_scrim.color = COL_LIGHTBOX_SCRIM
	_lightbox_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_lightbox_scrim.visible = false
	_root.add_child(_lightbox_scrim)

	var frame := PanelContainer.new()
	frame.anchor_left = 0.08
	frame.anchor_right = 0.92
	frame.anchor_top = 0.06
	frame.anchor_bottom = 0.94
	frame.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_GOLD, 14, 22, 18, 2))
	_lightbox_scrim.add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	frame.add_child(vbox)

	var head := HBoxContainer.new()
	vbox.add_child(head)

	_lightbox_title = Label.new()
	_lightbox_title.add_theme_font_size_override("font_size", 22)
	_lightbox_title.add_theme_color_override("font_color", COL_INK)
	head.add_child(_lightbox_title)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)

	var close_btn := Button.new()
	close_btn.text = "✕ 返回相册 [Esc]"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 15)
	close_btn.add_theme_color_override("font_color", COL_CREAM)
	close_btn.add_theme_stylebox_override("normal", _make_box_style(COL_INDIGO, COL_GOLD, 8, 14, 7, 1))
	close_btn.add_theme_stylebox_override("hover", _make_box_style(COL_INDIGO_CARD, COL_GOLD, 8, 14, 7, 1))
	close_btn.pressed.connect(func() -> void: _close_lightbox())
	head.add_child(close_btn)

	_lightbox_tex = TextureRect.new()
	_lightbox_tex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lightbox_tex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lightbox_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_lightbox_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vbox.add_child(_lightbox_tex)

	_lightbox_caption = Label.new()
	_lightbox_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lightbox_caption.add_theme_font_size_override("font_size", 16)
	_lightbox_caption.add_theme_color_override("font_color", COL_INK)
	vbox.add_child(_lightbox_caption)

	_lightbox_meta = Label.new()
	_lightbox_meta.add_theme_font_size_override("font_size", 13)
	_lightbox_meta.add_theme_color_override("font_color", COL_INK_MUTED)
	vbox.add_child(_lightbox_meta)


# ==============================================================================
# Tab 0: 主线星图
# ==============================================================================

func _build_tab_chapters(snap: Dictionary) -> void:
	var stamps_cnt: int = int(snap.get("region_stamps_count", 0))
	var stamps_tot: int = maxi(1, int(snap.get("region_stamps_total", 3)))
	var finale_done: bool = bool(snap.get("finale_completed", false))

	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_GOLD_DEEP, 12, 18, 14, 1))
	_journal_content_box.add_child(banner)

	var b_hbox := HBoxContainer.new()
	b_hbox.add_theme_constant_override("separation", 16)
	banner.add_child(b_hbox)

	var b_lbl := Label.new()
	b_lbl.text = "区域星图印章：%d / %d    ｜    终章庆典：%s" % [
		stamps_cnt, stamps_tot, ("已达成 ★" if finale_done else ("已解锁，可五路赴星河" if stamps_cnt >= stamps_tot else "集齐三枚区域印章后解锁"))
	]
	b_lbl.add_theme_font_size_override("font_size", 17)
	b_lbl.add_theme_color_override("font_color", COL_INK)
	b_hbox.add_child(b_lbl)

	var chapters_v: Variant = snap.get("chapters", [])
	var chapters: Array[Dictionary] = []
	if chapters_v is Array:
		for item in (chapters_v as Array):
			if item is Dictionary:
				chapters.append(item as Dictionary)

	if chapters.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "前往海风站前庭寻访站长「林汐」，开启《海风星图·寻光之旅》。"
		empty_lbl.add_theme_font_size_override("font_size", 16)
		empty_lbl.add_theme_color_override("font_color", COL_CREAM)
		_journal_content_box.add_child(empty_lbl)
		return

	# Stamp pill strip
	var stamp_strip := HBoxContainer.new()
	stamp_strip.add_theme_constant_override("separation", 10)
	_journal_content_box.add_child(stamp_strip)
	for ch in chapters:
		var earned: bool = bool(ch.get("stamp_earned", false)) or str(ch.get("status", "")) == "completed"
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg: Color = Color("#fff4d2") if earned else Color(0.16, 0.21, 0.31, 0.90)
		var bd: Color = COL_GOLD_DEEP if earned else Color(0.45, 0.54, 0.68, 0.45)
		pill.add_theme_stylebox_override("panel", _make_box_style(bg, bd, 10, 10, 8, 1))
		stamp_strip.add_child(pill)
		var pl := Label.new()
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.text = ("%s %s" % [("★" if earned else "☆"), str(ch.get("title", ch.get("id", "")))])
		pl.add_theme_font_size_override("font_size", 14)
		pl.add_theme_color_override("font_color", COL_INK if earned else COL_MIST)
		pill.add_child(pl)

	# Chapter cards grouped by status (进行中 / 可接取 / 已完成)
	var grouped: Dictionary = {"active": [], "available": [], "completed": []}
	for ch in chapters:
		var st_raw: String = str(ch.get("status", "locked"))
		if st_raw == "completed":
			(grouped["completed"] as Array).append(ch)
		elif st_raw == "active" or st_raw == "in_progress":
			(grouped["active"] as Array).append(ch)
		else:
			(grouped["available"] as Array).append(ch)

	var bucket_defs: Array[Dictionary] = [
		{"key": "active", "title": "▸ 进行中"},
		{"key": "available", "title": "▸ 可接取"},
		{"key": "completed", "title": "▸ 已完成"},
	]
	for bdef in bucket_defs:
		var bkey: String = str(bdef["key"])
		var btitle: String = str(bdef["title"])
		var blist: Array = grouped[bkey] as Array
		var sec_lbl := Label.new()
		sec_lbl.text = "%s（%d）" % [btitle, blist.size()]
		sec_lbl.add_theme_font_size_override("font_size", 16)
		sec_lbl.add_theme_color_override("font_color", COL_GOLD)
		_journal_content_box.add_child(sec_lbl)
		if blist.is_empty():
			var empty_row := Label.new()
			empty_row.text = "  暂无条目"
			empty_row.add_theme_font_size_override("font_size", 13)
			empty_row.add_theme_color_override("font_color", COL_MIST)
			_journal_content_box.add_child(empty_row)
			continue
		for ch_v in blist:
			var ch: Dictionary = ch_v as Dictionary
			var cid_row: String = str(ch.get("id", ""))
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_PARCHMENT_BORDER, 12, 20, 14, 1))
			_journal_content_box.add_child(card)

			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", 6)
			card.add_child(cv)

			var ch_head := HBoxContainer.new()
			ch_head.add_theme_constant_override("separation", 10)
			cv.add_child(ch_head)

			var ch_title := Label.new()
			ch_title.text = str(ch.get("title", "章节"))
			ch_title.add_theme_font_size_override("font_size", 19)
			ch_title.add_theme_color_override("font_color", COL_INK)
			ch_head.add_child(ch_title)

			var npc_nm: String = str(ch.get("npc_name", ""))
			if not npc_nm.is_empty():
				var npc_lbl := Label.new()
				npc_lbl.text = "引路人：" + npc_nm
				npc_lbl.add_theme_font_size_override("font_size", 14)
				npc_lbl.add_theme_color_override("font_color", COL_INK_MUTED)
				ch_head.add_child(npc_lbl)

			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ch_head.add_child(sp)

			var track_btn := Button.new()
			track_btn.text = "✦ 追踪指引"
			track_btn.focus_mode = Control.FOCUS_NONE
			UiTheme.style_button(track_btn, "indigo")
			var cid_cap: String = cid_row
			track_btn.pressed.connect(func() -> void:
				if story != null and story.has_method("set_active_tracked_quest"):
					story.call("set_active_tracked_quest", cid_cap)
					refresh_tracker()
					refresh_journal()
			)
			ch_head.add_child(track_btn)

			var status_str: String = str(ch.get("status", "locked"))
			var status_cn: String = _chapter_status_cn(status_str)
			var status_pill := PanelContainer.new()
			var s_bg: Color = Color("#2d6a5a") if status_str == "completed" else (Color("#9b6a24") if status_str in ["active", "available", "in_progress"] else Color("#5e6472"))
			status_pill.add_theme_stylebox_override("panel", _make_box_style(s_bg, Color(1, 1, 1, 0.2), 8, 12, 4, 1))
			ch_head.add_child(status_pill)
			var s_lbl := Label.new()
			s_lbl.text = status_cn
			s_lbl.add_theme_font_size_override("font_size", 13)
			s_lbl.add_theme_color_override("font_color", COL_CREAM)
			status_pill.add_child(s_lbl)

			var summary_txt: String = str(ch.get("summary", ""))
			if not summary_txt.is_empty():
				var sum_lbl := Label.new()
				sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				sum_lbl.text = summary_txt
				sum_lbl.add_theme_font_size_override("font_size", 15)
				sum_lbl.add_theme_color_override("font_color", COL_INK)
				cv.add_child(sum_lbl)

			var steps_v: Variant = ch.get("steps", [])
			if steps_v is Array and not (steps_v as Array).is_empty():
				var steps_box := VBoxContainer.new()
				steps_box.add_theme_constant_override("separation", 3)
				cv.add_child(steps_box)
				for st_v in (steps_v as Array):
					if st_v is Dictionary:
						var st: Dictionary = st_v as Dictionary
						var st_done: bool = bool(st.get("done", false))
						var st_lbl := Label.new()
						st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
						st_lbl.text = ("  ☑ " if st_done else "  ☐ ") + str(st.get("label", ""))
						st_lbl.add_theme_font_size_override("font_size", 14)
						st_lbl.add_theme_color_override("font_color", Color("#2a6852") if st_done else COL_INK_MUTED)
						steps_box.add_child(st_lbl)

			var note_txt: String = str(ch.get("journal_note", "")).strip_edges()
			if not note_txt.is_empty():
				var note_lbl := Label.new()
				note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				note_lbl.text = "✎ 旅途随笔：" + note_txt
				note_lbl.add_theme_font_size_override("font_size", 14)
				note_lbl.add_theme_color_override("font_color", Color("#7b5523"))
				cv.add_child(note_lbl)


func _chapter_status_cn(st: String) -> String:
	if st == "completed":
		return "已完成 ★"
	if st == "active" or st == "in_progress":
		return "进行中"
	if st == "available":
		return "可接取"
	return "待解锁"


# ==============================================================================
# Tab 1: 实拍相册
# ==============================================================================

func _build_tab_album(snap: Dictionary) -> void:
	_loaded_album_textures = 0
	var photos_cnt: int = int(snap.get("photos_count", 0))
	var photos_tot: int = maxi(1, int(snap.get("photos_total", 8)))

	var head_card := PanelContainer.new()
	head_card.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_GOLD_DEEP, 12, 18, 12, 1))
	_journal_content_box.add_child(head_card)

	var h_lbl := Label.new()
	h_lbl.text = "实拍风光相册：%d / %d    ｜    前往机位按 [P] 打开纯净取景框拍照，点击已拍照片可放大回看，随时支持重拍替换" % [photos_cnt, photos_tot]
	h_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h_lbl.add_theme_font_size_override("font_size", 15)
	h_lbl.add_theme_color_override("font_color", COL_INK)
	head_card.add_child(h_lbl)

	var photos: Array[Dictionary] = []
	var photos_v: Variant = snap.get("photos", [])
	if photos_v is Array:
		for item in (photos_v as Array):
			if item is Dictionary:
				photos.append(item as Dictionary)
	if photos.is_empty() and story != null and story.has_method("get_photo_spots"):
		var raw_spots: Variant = story.call("get_photo_spots")
		if raw_spots is Array:
			for item in (raw_spots as Array):
				if item is Dictionary:
					photos.append(item as Dictionary)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	_journal_content_box.add_child(grid)

	for spot in photos:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var captured: bool = bool(spot.get("captured", false))
		var p_path: String = str(spot.get("photo_path", ""))
		var tex: ImageTexture = _load_photo_texture(p_path) if (captured or not p_path.is_empty()) else null
		if tex != null:
			_loaded_album_textures += 1
		card.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_GOLD_DEEP if tex != null else COL_PARCHMENT_BORDER, 12, 12, 12, 1))
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		# Thumbnail box
		var thumb_frame := PanelContainer.new()
		thumb_frame.custom_minimum_size = Vector2(0.0, 146.0)
		thumb_frame.add_theme_stylebox_override("panel", _make_box_style(Color("#1e293d"), COL_PARCHMENT_BORDER, 8, 2, 2, 1))
		cv.add_child(thumb_frame)

		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			thumb_frame.add_child(tr)

			var click_btn := Button.new()
			click_btn.flat = true
			click_btn.focus_mode = Control.FOCUS_NONE
			click_btn.tooltip_text = "点击放大查看实拍照片"
			click_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
			var cap_spot: Dictionary = spot.duplicate(true)
			var cap_tex: ImageTexture = tex
			click_btn.pressed.connect(func() -> void: _open_lightbox(cap_spot, cap_tex))
			thumb_frame.add_child(click_btn)
		else:
			var ph := Label.new()
			ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			ph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ph.text = "📷 待实拍\n按 [P] 取景打卡"
			ph.add_theme_font_size_override("font_size", 14)
			ph.add_theme_color_override("font_color", COL_MIST)
			thumb_frame.add_child(ph)

		var title_row := HBoxContainer.new()
		cv.add_child(title_row)

		var title_lbl := Label.new()
		title_lbl.text = str(spot.get("title", spot.get("id", "风景机位")))
		title_lbl.add_theme_font_size_override("font_size", 15)
		title_lbl.add_theme_color_override("font_color", COL_INK)
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_row.add_child(title_lbl)

		var kind_lbl := Label.new()
		var is_main: bool = bool(spot.get("is_main", false))
		kind_lbl.text = "主线" if is_main else "秘境"
		kind_lbl.add_theme_font_size_override("font_size", 12)
		kind_lbl.add_theme_color_override("font_color", Color("#9b6a24") if is_main else Color("#2f6e62"))
		title_row.add_child(kind_lbl)

		var desc_lbl := Label.new()
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var cap_txt: String = str(spot.get("album_caption", ""))
		var hint_txt: String = str(spot.get("hint", ""))
		desc_lbl.text = cap_txt if (tex != null and not cap_txt.is_empty()) else ("寻景线索：" + hint_txt)
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.add_theme_color_override("font_color", COL_INK_MUTED)
		cv.add_child(desc_lbl)


func _load_photo_texture(photo_path: String) -> ImageTexture:
	if photo_path.strip_edges().is_empty():
		return null
	var abs_path: String = ProjectSettings.globalize_path(photo_path) if photo_path.begins_with("user://") or photo_path.begins_with("res://") else photo_path
	if not FileAccess.file_exists(abs_path):
		return null
	var mtime: int = int(FileAccess.get_modified_time(abs_path))
	if _album_tex_cache.has(abs_path):
		var cached: Dictionary = _album_tex_cache[abs_path] as Dictionary
		if int(cached.get("mtime", -1)) == mtime and cached.get("tex") is ImageTexture:
			return cached.get("tex") as ImageTexture
	var img: Image = Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		return null
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_album_tex_cache[abs_path] = {"mtime": mtime, "tex": tex}
	return tex


func _open_lightbox(spot: Dictionary, tex: ImageTexture) -> void:
	if _lightbox_scrim == null or tex == null:
		return
	_lightbox_open = true
	_lightbox_tex.texture = tex
	_lightbox_title.text = "✦  " + str(spot.get("title", "旅途实拍"))
	_lightbox_caption.text = str(spot.get("album_caption", spot.get("hint", "")))
	var cap_at: String = str(spot.get("captured_at", ""))
	var path_str: String = str(spot.get("photo_path", ""))
	_lightbox_meta.text = "拍摄记录：%s   ｜   再次前往机位按 [P] 可随时重拍替换   ｜   %s" % [
		(cap_at if not cap_at.is_empty() else "已收藏入册"), path_str
	]
	_lightbox_scrim.visible = true
	_update_mouse_mode()


# ==============================================================================
# Tab 2: 暖心回信（悠闲送件）
# ==============================================================================

func _build_tab_deliveries(snap: Dictionary) -> void:
	var comp_cnt: int = int(snap.get("deliveries_completed", 0))
	var tot_cnt: int = maxi(1, int(snap.get("deliveries_total", 5)))
	var active_id: String = str(snap.get("active_delivery_id", ""))

	var head_card := PanelContainer.new()
	head_card.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_GOLD_DEEP, 12, 18, 12, 1))
	_journal_content_box.add_child(head_card)

	var h_lbl := Label.new()
	h_lbl.text = "暖心回信明信片：%d / %d    ｜    悠闲送件无倒计时压力，沿柔和星光路径骑单车、乘观光车、划小船或步行皆可送达" % [comp_cnt, tot_cnt]
	h_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h_lbl.add_theme_font_size_override("font_size", 15)
	h_lbl.add_theme_color_override("font_color", COL_INK)
	head_card.add_child(h_lbl)

	var deliveries: Array[Dictionary] = []
	var deliv_v: Variant = snap.get("deliveries", [])
	if deliv_v is Array:
		for item in (deliv_v as Array):
			if item is Dictionary:
				deliveries.append(item as Dictionary)

	for row in deliveries:
		var r_id: String = str(row.get("id", ""))
		var r_status: String = str(row.get("status", "available"))
		var is_active: bool = (r_id == active_id) or (r_status == "active")
		var is_done: bool = (r_status == "completed")

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_GOLD_DEEP if (is_active or is_done) else COL_PARCHMENT_BORDER, 12, 20, 14, 1))
		_journal_content_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		card.add_child(cv)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 12)
		cv.add_child(top)

		var title_lbl := Label.new()
		title_lbl.text = "✉  " + str(row.get("title", r_id))
		title_lbl.add_theme_font_size_override("font_size", 18)
		title_lbl.add_theme_color_override("font_color", COL_INK)
		top.add_child(title_lbl)

		var route_lbl := Label.new()
		route_lbl.text = "%s → %s" % [str(row.get("from_name", "")), str(row.get("to_name", ""))]
		route_lbl.add_theme_font_size_override("font_size", 14)
		route_lbl.add_theme_color_override("font_color", COL_INK_MUTED)
		top.add_child(route_lbl)

		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(sp)

		var mode_txt: String = str(row.get("suggested_mode", ""))
		if not mode_txt.is_empty():
			var mode_lbl := Label.new()
			mode_lbl.text = "推荐：" + mode_txt
			mode_lbl.add_theme_font_size_override("font_size", 13)
			mode_lbl.add_theme_color_override("font_color", Color("#2e6659"))
			top.add_child(mode_lbl)

		var action_btn := Button.new()
		action_btn.focus_mode = Control.FOCUS_NONE
		action_btn.add_theme_font_size_override("font_size", 14)
		if is_active:
			action_btn.text = "✦ 追踪中 · 跟随光点"
			action_btn.add_theme_color_override("font_color", COL_CREAM)
			action_btn.add_theme_stylebox_override("normal", _make_box_style(Color("#2d6a5a"), COL_MINT, 8, 14, 6, 1))
			action_btn.add_theme_stylebox_override("hover", _make_box_style(Color("#367d6a"), COL_MINT, 8, 14, 6, 1))
		elif is_done:
			action_btn.text = "再送一趟"
			action_btn.add_theme_color_override("font_color", COL_INK)
			action_btn.add_theme_stylebox_override("normal", _make_box_style(COL_PARCHMENT_ALT, COL_GOLD_DEEP, 8, 14, 6, 1))
			action_btn.add_theme_stylebox_override("hover", _make_box_style(Color("#fff8e8"), COL_GOLD_DEEP, 8, 14, 6, 1))
		else:
			action_btn.text = "开始 / 追踪"
			action_btn.add_theme_color_override("font_color", COL_CREAM)
			action_btn.add_theme_stylebox_override("normal", _make_box_style(COL_INDIGO, COL_GOLD, 8, 14, 6, 1))
			action_btn.add_theme_stylebox_override("hover", _make_box_style(COL_INDIGO_CARD, COL_GOLD, 8, 14, 6, 1))

		var route_id_cap: String = r_id
		action_btn.pressed.connect(func() -> void:
			if story != null and story.has_method("start_delivery"):
				var ok: bool = bool(story.call("start_delivery", route_id_cap))
				if ok:
					refresh_tracker()
					refresh_journal()
		)
		top.add_child(action_btn)

		if is_done:
			var letter_panel := PanelContainer.new()
			letter_panel.add_theme_stylebox_override("panel", _make_box_style(Color("#fff9ee"), Color("#e0c48d"), 10, 16, 12, 1))
			cv.add_child(letter_panel)

			var lv := VBoxContainer.new()
			lv.add_theme_constant_override("separation", 4)
			letter_panel.add_child(lv)

			var p_head := HBoxContainer.new()
			lv.add_child(p_head)

			var p_title := Label.new()
			p_title.text = "📮 回信 · " + str(row.get("postcard_title", "暖心明信片"))
			p_title.add_theme_font_size_override("font_size", 15)
			p_title.add_theme_color_override("font_color", Color("#87591d"))
			p_head.add_child(p_title)

			var psp := Control.new()
			psp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			p_head.add_child(psp)

			var comp_tr: String = str(row.get("completed_transport", ""))
			if not comp_tr.is_empty():
				var stamp := Label.new()
				stamp.text = "【邮戳 · %s】" % comp_tr
				stamp.add_theme_font_size_override("font_size", 13)
				stamp.add_theme_color_override("font_color", Color("#2d6a5a"))
				p_head.add_child(stamp)

			var p_body := Label.new()
			p_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			p_body.text = str(row.get("postcard_body", ""))
			p_body.add_theme_font_size_override("font_size", 14)
			p_body.add_theme_color_override("font_color", COL_INK)
			lv.add_child(p_body)


# ==============================================================================
# Tab 3: 庆典与图鉴
# ==============================================================================

func _build_tab_celebration(snap: Dictionary) -> void:
	var prog_v: Variant = snap.get("progress", {})
	var prog: Dictionary = prog_v as Dictionary if prog_v is Dictionary else {}

	# Unified 4-card progress counters
	var stat_grid := GridContainer.new()
	stat_grid.columns = 4
	stat_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_grid.add_theme_constant_override("h_separation", 12)
	_journal_content_box.add_child(stat_grid)

	var metrics: Array[Dictionary] = [
		{"title": "云岫三印", "val": "%d / %d" % [int(prog.get("celestial_stamps", 0)), int(prog.get("celestial_total", 3))], "sub": "天门 · 洗剑泉 · 观星台"},
		{"title": "九处云游录", "val": "%d / %d" % [int(prog.get("sky_journal_count", 0)), int(prog.get("sky_journal_total", 9))], "sub": "浮空三屿留影点"},
		{"title": "建筑寻景", "val": "%d / %d" % [int(prog.get("building_vistas_count", 0)), int(prog.get("building_vistas_total", 0))], "sub": "海湾与离岛名胜"},
		{"title": "星图印章", "val": "%d / %d" % [int(prog.get("story_stamps_count", snap.get("region_stamps_count", 0))), int(prog.get("story_stamps_total", 5))], "sub": "海风星图全章印记"},
	]
	for m in metrics:
		var sc := PanelContainer.new()
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_GOLD_DEEP, 12, 16, 14, 1))
		stat_grid.add_child(sc)
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 4)
		sc.add_child(sv)
		var l1 := Label.new()
		l1.text = str(m["title"])
		l1.add_theme_font_size_override("font_size", 14)
		l1.add_theme_color_override("font_color", COL_INK_MUTED)
		sv.add_child(l1)
		var l2 := Label.new()
		l2.text = str(m["val"])
		l2.add_theme_font_size_override("font_size", 24)
		l2.add_theme_color_override("font_color", Color("#87591d"))
		sv.add_child(l2)
		var l3 := Label.new()
		l3.text = str(m["sub"])
		l3.add_theme_font_size_override("font_size", 12)
		l3.add_theme_color_override("font_color", COL_INK_MUTED)
		sv.add_child(l3)

	# Controls panel: Stardust trail toggle & Replay celebration
	var stardust_unlocked: bool = bool(snap.get("stardust_unlocked", false))
	var stardust_enabled: bool = bool(snap.get("stardust_enabled", false))
	var celebration_unlocked: bool = bool(snap.get("celebration_unlocked", false))

	var ctrl_card := PanelContainer.new()
	ctrl_card.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_GOLD_DEEP, 12, 20, 16, 1))
	_journal_content_box.add_child(ctrl_card)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 18)
	ctrl_card.add_child(ctrl_row)

	var dust_box := VBoxContainer.new()
	dust_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_row.add_child(dust_box)

	var dust_title := Label.new()
	dust_title.text = "✨ 金色星尘尾迹（步行与御剑飞行）"
	dust_title.add_theme_font_size_override("font_size", 17)
	dust_title.add_theme_color_override("font_color", COL_INK)
	dust_box.add_child(dust_title)

	var dust_sub := Label.new()
	dust_sub.text = "完成终章后永久解锁，行经海湾与星河时脚下流淌柔和金尘。" if not stardust_unlocked else ("当前状态：" + ("已开启 · 星尘相伴" if stardust_enabled else "已关闭"))
	dust_sub.add_theme_font_size_override("font_size", 13)
	dust_sub.add_theme_color_override("font_color", COL_INK_MUTED)
	dust_box.add_child(dust_sub)

	var dust_toggle := CheckButton.new()
	dust_toggle.text = "开启星尘"
	dust_toggle.button_pressed = stardust_enabled
	dust_toggle.disabled = not stardust_unlocked
	dust_toggle.focus_mode = Control.FOCUS_NONE
	dust_toggle.add_theme_font_size_override("font_size", 15)
	dust_toggle.add_theme_color_override("font_color", COL_INK)
	dust_toggle.toggled.connect(func(pressed: bool) -> void:
		if story != null and story.has_method("toggle_stardust"):
			story.call("toggle_stardust", pressed)
			refresh_journal()
	)
	ctrl_row.add_child(dust_toggle)

	var replay_btn := Button.new()
	replay_btn.text = "🎇 重放星夜流星烟花庆典" if celebration_unlocked else "🎇 终章解锁后可一键重放庆典"
	replay_btn.disabled = not celebration_unlocked
	replay_btn.focus_mode = Control.FOCUS_NONE
	replay_btn.add_theme_font_size_override("font_size", 15)
	replay_btn.add_theme_color_override("font_color", COL_CREAM if celebration_unlocked else COL_INK_MUTED)
	replay_btn.add_theme_stylebox_override("normal", _make_box_style(COL_INDIGO if celebration_unlocked else COL_PARCHMENT_ALT, COL_GOLD if celebration_unlocked else COL_PARCHMENT_BORDER, 10, 18, 10, 1))
	replay_btn.add_theme_stylebox_override("hover", _make_box_style(COL_INDIGO_CARD, COL_GOLD, 10, 18, 10, 2))
	replay_btn.pressed.connect(func() -> void:
		if story != null and story.has_method("trigger_celebration"):
			_close_journal()
			story.call("trigger_celebration")
	)
	ctrl_row.add_child(replay_btn)

	# 6-NPC Joint Commemorative Card
	var comm_v: Variant = snap.get("commemorative_card", {})
	var comm: Dictionary = comm_v as Dictionary if comm_v is Dictionary else {}
	var comm_unlocked: bool = bool(comm.get("unlocked", false)) or bool(snap.get("finale_completed", false))

	var comm_card := PanelContainer.new()
	comm_card.add_theme_stylebox_override("panel", _make_box_style(Color("#fff9ec") if comm_unlocked else COL_PARCHMENT_ALT, COL_GOLD_DEEP if comm_unlocked else COL_PARCHMENT_BORDER, 14, 24, 18, 2))
	_journal_content_box.add_child(comm_card)

	var comm_v_box := VBoxContainer.new()
	comm_v_box.add_theme_constant_override("separation", 10)
	comm_card.add_child(comm_v_box)

	var comm_title := Label.new()
	comm_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	comm_title.text = ("★  " + str(comm.get("title", "《海风星图 · 六人联名纪念贺卡》")) + "  ★") if comm_unlocked else "☆  六位旅伴联名纪念贺卡（终章解锁）"
	comm_title.add_theme_font_size_override("font_size", 21)
	comm_title.add_theme_color_override("font_color", Color("#87591d") if comm_unlocked else COL_INK_MUTED)
	comm_v_box.add_child(comm_title)

	var comm_sub := Label.new()
	comm_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	comm_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	comm_sub.text = str(comm.get("subtitle", "感谢你走过海风站、山海星轮、双岛萤海、云岫仙山与星河望月屿。")) if comm_unlocked else "集齐三枚区域星图印章，任选五路登空方式赴星河望月屿会见星遥并完成合影实拍，即可珍藏全体 6 位 NPC 亲笔联名贺卡。"
	comm_sub.add_theme_font_size_override("font_size", 15)
	comm_sub.add_theme_color_override("font_color", COL_INK if comm_unlocked else COL_INK_MUTED)
	comm_v_box.add_child(comm_sub)

	if comm_unlocked:
		var sig_grid := GridContainer.new()
		sig_grid.columns = 3
		sig_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sig_grid.add_theme_constant_override("h_separation", 12)
		sig_grid.add_theme_constant_override("v_separation", 12)
		comm_v_box.add_child(sig_grid)

		var sigs_v: Variant = comm.get("signatures", [])
		if sigs_v is Array:
			for s_item in (sigs_v as Array):
				if s_item is Dictionary:
					var sd: Dictionary = s_item as Dictionary
					var scard := PanelContainer.new()
					scard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					scard.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_PARCHMENT_BORDER, 10, 14, 12, 1))
					sig_grid.add_child(scard)
					var svb := VBoxContainer.new()
					svb.add_theme_constant_override("separation", 4)
					scard.add_child(svb)
					var sn := Label.new()
					sn.text = "%s · %s" % [str(sd.get("name", "")), str(sd.get("title", ""))]
					sn.add_theme_font_size_override("font_size", 15)
					sn.add_theme_color_override("font_color", Color("#87591d"))
					svb.add_child(sn)
					var sm := Label.new()
					sm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					sm.text = "「%s」" % str(sd.get("message", ""))
					sm.add_theme_font_size_override("font_size", 13)
					sm.add_theme_color_override("font_color", COL_INK)
					svb.add_child(sm)


# ==============================================================================
# Tab 4: 5 · 沧溟坊市（《沧溟百工上元笺》六人剧情链 · 手账 · 藏珍 · 重点名宿）
# ==============================================================================

func _build_tab_bazaar() -> void:
	var baz_snap: Dictionary = {}
	var gp_node: Node = null
	if owner_layer != null:
		var baz: Variant = owner_layer.get("ancient_bazaar")
		if baz != null and is_instance_valid(baz):
			var gp: Variant = baz.get("gameplay")
			if gp is Node and is_instance_valid(gp) and gp.has_method("get_bazaar_journal_snapshot"):
				gp_node = gp as Node
				var raw: Variant = gp_node.call("get_bazaar_journal_snapshot")
				if raw is Dictionary:
					baz_snap = raw as Dictionary

	if baz_snap.is_empty():
		var empty_card := PanelContainer.new()
		empty_card.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_GOLD_DEEP, 12, 22, 18, 1))
		_journal_content_box.add_child(empty_card)
		var evb := VBoxContainer.new()
		evb.add_theme_constant_override("separation", 8)
		empty_card.add_child(evb)
		var et := Label.new()
		et.text = "✦  沧溟元宵古坊市 · 尚待踏访"
		et.add_theme_font_size_override("font_size", 20)
		et.add_theme_color_override("font_color", Color("#7c281c"))
		evb.add_child(et)
		var ed := Label.new()
		ed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ed.text = "由海风车站向西南跨海长堤前往「沧溟古坊市」（或按 [M] 打开世界地图直达），即可开启六位重点名宿的《沧溟百工上元笺》剧情链、十二栋多层古建登楼观景与百工藏珍录。"
		ed.add_theme_font_size_override("font_size", 15)
		ed.add_theme_color_override("font_color", COL_INK)
		evb.add_child(ed)
		return

	# 1. 顶部总览横幅（通宝 / 繁华度 / 剧情进度 / 逛街手账 / 百工藏珍）
	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", _make_box_style(Color("#f9f1e1"), Color("#9a3826"), 12, 20, 14, 2))
	_journal_content_box.add_child(top_card)
	var top_lbl := Label.new()
	top_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_lbl.text = "🏮 沧溟古坊市  ·  《沧溟百工上元笺》：%d / %d 环   ｜   沧溟通宝：%d   ｜   繁华档位：%d / 4   ｜   逛街手账：%d / 5   ｜   百工藏珍：%d / 8" % [
		int(baz_snap.get("story_done_count", 0)),
		int(baz_snap.get("story_total", 6)),
		int(baz_snap.get("tongbao", 0)),
		int(baz_snap.get("prosperity_tier", 0)),
		int(baz_snap.get("journal_count", 0)),
		int(baz_snap.get("keepsake_count", 0)),
	]
	top_lbl.add_theme_font_size_override("font_size", 16)
	top_lbl.add_theme_color_override("font_color", COL_INK)
	top_card.add_child(top_lbl)

	# 2. 《沧溟百工上元笺》六人联动主线卡片
	var quest_card := PanelContainer.new()
	quest_card.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_PARCHMENT_BORDER, 12, 20, 16, 1))
	_journal_content_box.add_child(quest_card)
	var qvb := VBoxContainer.new()
	qvb.add_theme_constant_override("separation", 10)
	quest_card.add_child(qvb)

	var q_hdr := Label.new()
	q_hdr.text = "📜  %s（%s）" % [
		str(baz_snap.get("quest_title", "《沧溟百工上元笺》")),
		"已圆满落成 ★" if bool(baz_snap.get("story_completed", false)) else ("当前进展：" + str(baz_snap.get("active_step_title", "寻访市舶司沈渡")))
	]
	q_hdr.add_theme_font_size_override("font_size", 19)
	q_hdr.add_theme_color_override("font_color", Color("#7c281c"))
	qvb.add_child(q_hdr)

	var steps_v: Variant = baz_snap.get("story_steps", [])
	if steps_v is Array:
		for st_item in (steps_v as Array):
			if not (st_item is Dictionary):
				continue
			var sd: Dictionary = st_item as Dictionary
			var st_done: bool = bool(sd.get("done", false))
			var st_active: bool = bool(sd.get("active", false))
			var row_panel := PanelContainer.new()
			var r_bg := Color("#fff8e8") if st_active else (Color("#eef5ec") if st_done else COL_PARCHMENT_ALT)
			var r_bd := Color("#b8432b") if st_active else (Color("#5e8a64") if st_done else COL_PARCHMENT_BORDER)
			row_panel.add_theme_stylebox_override("panel", _make_box_style(r_bg, r_bd, 9, 14, 10, 2 if st_active else 1))
			qvb.add_child(row_panel)

			var rhb := HBoxContainer.new()
			rhb.add_theme_constant_override("separation", 12)
			row_panel.add_child(rhb)

			var lvb := VBoxContainer.new()
			lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lvb.add_theme_constant_override("separation", 3)
			rhb.add_child(lvb)

			var badge := "★ 已完成" if st_done else ("✦ 进行中" if st_active else "○ 待开启")
			var st_t := Label.new()
			st_t.text = "%s  ·  %s（%s · %s）" % [badge, str(sd.get("title", "")), str(sd.get("npc_name", "")), str(sd.get("location", ""))]
			st_t.add_theme_font_size_override("font_size", 15)
			st_t.add_theme_color_override("font_color", Color("#7c281c") if st_active else (Color("#2c5a38") if st_done else COL_INK))
			lvb.add_child(st_t)

			var st_d := Label.new()
			st_d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			st_d.text = str(sd.get("objective", ""))
			st_d.add_theme_font_size_override("font_size", 13)
			st_d.add_theme_color_override("font_color", COL_INK_MUTED)
			lvb.add_child(st_d)

			var g_pos_v: Variant = sd.get("guide_pos", null)
			if g_pos_v is Vector3 and gp_node != null and gp_node.has_method("guide_to_world_pos"):
				var g_pos: Vector3 = g_pos_v as Vector3
				var g_lbl: String = "%s（%s）" % [str(sd.get("npc_name", "")), str(sd.get("location", ""))]
				var g_btn := Button.new()
				g_btn.text = "🧭 3D 指引"
				g_btn.focus_mode = Control.FOCUS_NONE
				g_btn.add_theme_font_size_override("font_size", 13)
				g_btn.add_theme_color_override("font_color", COL_CREAM)
				g_btn.add_theme_stylebox_override("normal", _make_box_style(COL_INDIGO, COL_GOLD, 8, 12, 6, 1))
				g_btn.add_theme_stylebox_override("hover", _make_box_style(COL_INDIGO_CARD, COL_GOLD, 8, 12, 6, 1))
				g_btn.pressed.connect(func() -> void:
					_close_journal()
					gp_node.call("guide_to_world_pos", g_lbl, g_pos)
				)
				rhb.add_child(g_btn)

	# 3. 六位重点坊市名宿名录（3 列卡片，标注楼层、所属阁楼与信物）
	var npc_hdr := Label.new()
	npc_hdr.text = "🏮  沧溟坊市六位重点剧情名宿（跨 1F / 2F / 3F 登楼寻访）"
	npc_hdr.add_theme_font_size_override("font_size", 18)
	npc_hdr.add_theme_color_override("font_color", COL_GOLD)
	_journal_content_box.add_child(npc_hdr)

	var npc_grid := GridContainer.new()
	npc_grid.columns = 3
	npc_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	npc_grid.add_theme_constant_override("h_separation", 12)
	npc_grid.add_theme_constant_override("v_separation", 12)
	_journal_content_box.add_child(npc_grid)

	var heroes_v: Variant = baz_snap.get("hero_npcs", [])
	if heroes_v is Array:
		for h_item in (heroes_v as Array):
			if not (h_item is Dictionary):
				continue
			var hd: Dictionary = h_item as Dictionary
			var hcard := PanelContainer.new()
			hcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var acc_c := Color.from_string(str(hd.get("accent", "#b58438")), COL_GOLD_DEEP)
			hcard.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, acc_c, 10, 14, 12, 2))
			npc_grid.add_child(hcard)
			var hvb := VBoxContainer.new()
			hvb.add_theme_constant_override("separation", 4)
			hcard.add_child(hvb)
			var hn := Label.new()
			hn.text = "【%s】%s · %s" % [str(hd.get("emblem_char", "坊")), str(hd.get("name", "")), str(hd.get("title", ""))]
			hn.add_theme_font_size_override("font_size", 15)
			hn.add_theme_color_override("font_color", Color("#7c281c"))
			hvb.add_child(hn)
			var hl := Label.new()
			hl.text = "所在：%s" % str(hd.get("location", ""))
			hl.add_theme_font_size_override("font_size", 13)
			hl.add_theme_color_override("font_color", Color("#3c5848"))
			hvb.add_child(hl)
			var hs := Label.new()
			hs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hs.text = str(hd.get("bio", ""))
			hs.add_theme_font_size_override("font_size", 13)
			hs.add_theme_color_override("font_color", COL_INK)
			hvb.add_child(hs)

	# 4. 《上元逛街手账》五项打卡 + 八件百工藏珍汇总
	var foot_card := PanelContainer.new()
	foot_card.add_theme_stylebox_override("panel", _make_box_style(COL_PARCHMENT, COL_PARCHMENT_BORDER, 12, 18, 14, 1))
	_journal_content_box.add_child(foot_card)
	var fvb := VBoxContainer.new()
	fvb.add_theme_constant_override("separation", 6)
	foot_card.add_child(fvb)
	var j_items: Array = baz_snap.get("journal_items", [])
	var j_lines: Array[String] = []
	for ji in j_items:
		if ji is Dictionary:
			var jid: Dictionary = ji as Dictionary
			j_lines.append("%s %s" % ["[★]" if bool(jid.get("done", false)) else "[ ]", str(jid.get("label", ""))])
	var jl := Label.new()
	jl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	jl.text = "《上元逛街手账》打卡：" + "   ".join(j_lines)
	jl.add_theme_font_size_override("font_size", 14)
	jl.add_theme_color_override("font_color", COL_INK)
	fvb.add_child(jl)
	var ks_lines: Array[String] = []
	var ks_items: Array = baz_snap.get("keepsake_items", [])
	for ki in ks_items:
		if ki is Dictionary:
			var kid: Dictionary = ki as Dictionary
			ks_lines.append("%s %s" % ["★" if bool(kid.get("done", false)) else "☆", str(kid.get("label", ""))])
	var kl := Label.new()
	kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kl.text = "《百工藏珍白玉匣》：" + "   ".join(ks_lines)
	kl.add_theme_font_size_override("font_size", 13)
	kl.add_theme_color_override("font_color", COL_INK_MUTED)
	fvb.add_child(kl)


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
