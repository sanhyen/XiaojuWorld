extends CanvasLayer
## 全新自研 M 键「山海星图」全屏交互地图界面（CanvasLayer = 36）。
## - 零修改原版 162 个 .gdc 字节码，独立接管 M 键并完整复用 map_marker 安全传送管线
## - 2048x2048 晴昼 / 星夜无缝航拍底图 + 天空群岛云雾浮层 + 5 条主题漫游线流光高亮
## - 智能缩放分级（LOD）与文字防重叠排版 + 6 项图层快捷开关
## - 左键/右键拖图 + 指针中心滚轮缩放 + 单击详情卡 + 双击/按钮传送 + 空白陆地轻量确认浮标
## - 可折叠右侧导览栏（四大世界板块简介 / 搜索 / 收藏与最近访问 / 原版室内楼层图兼容）

const COL_PARCHMENT := Color("#f6efe2")
const COL_PARCHMENT_BORDER := Color("#d7c5a5")
const COL_INDIGO := Color(0.088, 0.128, 0.204, 0.96)
const COL_INDIGO_GLASS := Color(0.085, 0.125, 0.200, 0.88)
const COL_INDIGO_CARD := Color(0.140, 0.194, 0.296, 0.95)
const COL_GOLD := Color("#e7c37c")
const COL_GOLD_DEEP := Color("#b58438")
const COL_MINT := Color("#7fd6c2")
const COL_INK := Color("#2c2520")
const COL_INK_MUTED := Color("#65574a")
const COL_CREAM := Color("#f6efe2")
const COL_MIST := Color("#bfd0e6")
const FloorBlueprintModal = preload("res://scripts/renewal/floor_blueprint_modal.gd")

const MIN_ZOOM := 0.55
const MAX_ZOOM := 14.0
const DRAG_THRESHOLD := 6.0

var owner_layer: Node
var atlas: RefCounted

var _built := false
var _open := false
var _sidebar_collapsed := false
var _sidebar_mode := "sectors" # "sectors" | "favs"
var _active_sector_id := "mainland"
var _active_route_id := ""
var _selected_place_id := ""
var _hovered_place_id := ""
var _search_query := ""

# Map camera state (world XZ center + zoom multiplier where 1.0 fits full basemap span in canvas)
var cam_center := Vector2(-140.0, 20.0)
var cam_zoom := 1.05
var target_center := Vector2(-140.0, 20.0)
var target_zoom := 1.05
var night_mix := 0.0
var focus_pulse_time := 0.0

# Bare-land click confirmation pin
var pin_active := false
var pin_world := Vector3.ZERO
var pin_label := "地图选点"

# Layer visibility flags
var layers_on := {
	"landmark": true,
	"npc": true,
	"sky_entry": true,
	"photo_sign": false,
	"building": false,
	"sky_layer": true,
}

# UI references
var _root: Control
var _top_bar: PanelContainer
var _pos_badge_lbl: Label
var _search_edit: LineEdit
var _theme_btn: Button
var _sidebar_toggle_btn: Button
var _map_area: Control
var _canvas: AtlasCanvas
var _pin_popup: PanelContainer
var _pin_lbl: Label
var _sidebar_panel: PanelContainer
var _sidebar_tab_btns: Dictionary = {}
var _sector_btns: Dictionary = {}
var _sidebar_scroll: ScrollContainer
var _sidebar_box: VBoxContainer
var _detail_panel: PanelContainer
var _detail_box: VBoxContainer
var _layer_btns: Dictionary = {}
var _route_btns: Dictionary = {}
var _cursor_info_lbl: Label
var _zoom_pct_lbl: Label
var _box_zoom_btn: Button
var _box_zoom_mode := false
var _blueprint_modal: FloorBlueprintModal = null

var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _mouse_owned := false
var _player_paused := false
var _saved_player_process := false
var _saved_player_physics := false
var _player_input_muted := false
var _saved_player_input := true
var _saved_player_unhandled_input := true
var _stock_map_pending := false


func _ready() -> void:
	self.layer = 36
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p_owner_layer: Node, shared_atlas: RefCounted) -> void:
	self.owner_layer = p_owner_layer
	atlas = shared_atlas
	self.layer = 36
	if atlas != null:
		_sidebar_collapsed = bool(atlas.get("prefs").get("sidebar_collapsed", false))
	_sync_theme_btn()


func is_open() -> bool:
	return _open


func is_search_focused() -> bool:
	return _open and _search_edit != null and _search_edit.has_focus()


func open_map(focus_place_id: String = "") -> void:
	if not _built:
		_build_ui()
	if _is_blocked_for_open():
		return
	var overhead: Node = owner_layer.get("overhead")
	if is_instance_valid(overhead) and overhead.enabled:
		overhead.set_enabled(false)
	if atlas != null and atlas.has_method("ensure_basemaps_loaded"):
		atlas.call("ensure_basemaps_loaded", true)
	# 若玩法导览打开中，自动收起
	var gguide: Variant = owner_layer.get("gameplay_guide_ui") if owner_layer != null else null
	if gguide != null and gguide.has_method("is_open") and bool(gguide.call("is_open")):
		gguide.call("close_guide")

	_open = true
	_root.visible = true
	pin_active = false
	_pin_popup.visible = false
	_acquire_input_lock()
	_sync_theme_btn()
	night_mix = 1.0 if (atlas != null and bool(atlas.call("should_use_night_theme"))) else 0.0

	if not focus_place_id.is_empty() and atlas != null and (atlas.get("places_by_id") as Dictionary).has(focus_place_id):
		var place: Dictionary = (atlas.get("places_by_id") as Dictionary)[focus_place_id]
		_select_place(place, true)
		_active_sector_id = str(place.get("sector", "mainland"))
		focus_pulse_time = 4.0
	else:
		# Q10=A: 默认全景开局，优雅框出主岛 + 双岛 + 云岫仙山 + 天空群岛
		_reset_panorama_view(true)
		_selected_place_id = ""
		_detail_panel.visible = false

	_apply_sidebar_state()
	_refresh_sidebar()
	_refresh_position_badge()
	_sync_external_hud()
	if _canvas != null:
		_canvas.queue_redraw()


func close_map() -> void:
	if not _open:
		return
	_open = false
	pin_active = false
	if is_instance_valid(_blueprint_modal) and _blueprint_modal.visible:
		_blueprint_modal.close_modal()
	if _pin_popup != null:
		_pin_popup.visible = false
	if _search_edit != null:
		_search_edit.release_focus()
	if _root != null:
		_root.visible = false
	_release_input_lock()
	_sync_external_hud()


func _input(event: InputEvent) -> void:
	if _open and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if (not is_instance_valid(_blueprint_modal) or not _blueprint_modal.visible) and is_instance_valid(_canvas):
				var gp := get_viewport().get_mouse_position()
				if _canvas.get_global_rect().has_point(gp):
					var local_pt := gp - _canvas.get_global_rect().position
					zoom_by(1.22 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else (1.0 / 1.22), local_pt)
					get_viewport().set_input_as_handled()
					return
		return
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	var key := k.keycode if k.keycode != KEY_NONE else k.physical_keycode
	if key == KEY_M:
		var focus := get_viewport().gui_get_focus_owner()
		if owner_layer == null or owner_layer.main == null or not bool(owner_layer.main.get("active_game")) \
				or focus is LineEdit or focus is TextEdit:
			return
		get_viewport().set_input_as_handled()
		if k.pressed and not k.echo:
			if _open:
				if is_instance_valid(_blueprint_modal) and _blueprint_modal.visible:
					_blueprint_modal.close_modal()
				else:
					close_map()
			else:
				open_map()
		return
	if not k.pressed or k.echo:
		return

	if _open:
		if k.keycode == KEY_ESCAPE:
			if is_instance_valid(_blueprint_modal) and _blueprint_modal.visible:
				_blueprint_modal.close_modal()
				get_viewport().set_input_as_handled()
				return
			if _box_zoom_mode:
				_set_box_zoom_mode(false)
				get_viewport().set_input_as_handled()
				return
			if is_search_focused():
				_search_edit.release_focus()
				get_viewport().set_input_as_handled()
				return
			if pin_active:
				_clear_pin()
				get_viewport().set_input_as_handled()
				return
			close_map()
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(_blueprint_modal) and _blueprint_modal.visible:
			return
		if is_search_focused():
			return
		if k.keycode == KEY_G:
			_open_gameplay_guide()
			get_viewport().set_input_as_handled()
			return
		if k.keycode == KEY_V:
			_open_overhead_3d()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_EQUAL or key == KEY_KP_ADD or key == KEY_PLUS:
			zoom_by(1.28)
			get_viewport().set_input_as_handled()
			return
		if key == KEY_MINUS or key == KEY_KP_SUBTRACT:
			zoom_by(1.0 / 1.28)
			get_viewport().set_input_as_handled()
			return
		if key == KEY_0 or key == KEY_KP_0:
			_reset_panorama_view(false)
			get_viewport().set_input_as_handled()
			return
		if key == KEY_B:
			_set_box_zoom_mode(not _box_zoom_mode)
			get_viewport().set_input_as_handled()
			return
		return


func redirect_stock_map() -> void:
	if _stock_map_pending or owner_layer == null or owner_layer.main == null:
		return
	var main_node: Node = owner_layer.main
	if not bool(main_node.get("active_game")):
		return
	var modal := main_node.get("modal") as Control
	if not is_instance_valid(modal) or not modal.is_visible_in_tree():
		return
	var stock_map := modal.find_child("VisitorMap106", true, false) as Control
	if not is_instance_valid(stock_map) or stock_map.is_queued_for_deletion() or not stock_map.visible:
		return
	_stock_map_pending = true
	stock_map.hide()
	_redirect_stock_map_deferred.call_deferred(modal)


func _redirect_stock_map_deferred(modal: Control) -> void:
	_stock_map_pending = false
	if not is_instance_valid(modal) or owner_layer == null or owner_layer.main == null:
		return
	var main_node: Node = owner_layer.main
	if modal == main_node.get("modal") and modal.is_visible_in_tree():
		main_node.call("close_modal")
	if not _open:
		open_map()


func _process(delta: float) -> void:
	redirect_stock_map()
	if not _open:
		return
	var us_p: Variant = owner_layer.get("ui_state") if owner_layer != null else null
	if us_p != null and us_p.has_method("ensure_owner_mode"):
		us_p.call("ensure_owner_mode", "world_map_ui")
	elif Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	var dt := minf(delta, 0.05)
	if not is_search_focused() and (not is_instance_valid(_blueprint_modal) or not _blueprint_modal.visible):
		var pan_x := float(_key_down(KEY_D) or _key_down(KEY_RIGHT)) - float(_key_down(KEY_A) or _key_down(KEY_LEFT))
		var pan_y := float(_key_down(KEY_S) or _key_down(KEY_DOWN)) - float(_key_down(KEY_W) or _key_down(KEY_UP))
		if absf(pan_x) > 0.01 or absf(pan_y) > 0.01:
			target_center += Vector2(pan_x, pan_y) * (520.0 / maxf(0.4, cam_zoom)) * dt
			_clamp_target_center()
	cam_center = cam_center.lerp(target_center, clampf(dt * 11.0, 0.0, 1.0))
	cam_zoom = lerpf(cam_zoom, target_zoom, clampf(dt * 11.0, 0.0, 1.0))
	if _zoom_pct_lbl != null:
		_zoom_pct_lbl.text = "%.0f%%" % (cam_zoom * 100.0)
	var want_night := 1.0 if (atlas != null and bool(atlas.call("should_use_night_theme"))) else 0.0
	night_mix = lerpf(night_mix, want_night, clampf(dt * 5.0, 0.0, 1.0))
	if focus_pulse_time > 0.0:
		focus_pulse_time = maxf(0.0, focus_pulse_time - dt)
	if pin_active and _canvas != null and _pin_popup != null:
		var sp: Vector2 = _canvas.world_to_screen(Vector2(pin_world.x, pin_world.z))
		_pin_popup.position = Vector2(
			clampf(sp.x - _pin_popup.size.x * 0.5, 12.0, maxf(12.0, _canvas.size.x - _pin_popup.size.x - 12.0)),
			clampf(sp.y - _pin_popup.size.y - 22.0, 12.0, maxf(12.0, _canvas.size.y - _pin_popup.size.y - 12.0))
		)
	if _canvas != null:
		_canvas.queue_redraw()


func _key_down(code: Key) -> bool:
	return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code)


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
	var pc: Variant = owner_layer.get("photo_camera")
	if pc != null and pc.has_method("is_viewfinder_active") and bool(pc.call("is_viewfinder_active")):
		return true
	var sui: Variant = owner_layer.get("story_ui")
	if sui != null and sui.has_method("is_blocking_input") and bool(sui.call("is_blocking_input")):
		return true
	return false


func _acquire_input_lock() -> void:
	var us: Variant = owner_layer.get("ui_state") if owner_layer != null else null
	if not _mouse_owned:
		_saved_mouse_mode = Input.mouse_mode
		_mouse_owned = true
	if us != null and us.has_method("acquire_cursor"):
		us.call("acquire_cursor", "world_map_ui", Input.MOUSE_MODE_VISIBLE, 100, true)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if owner_layer != null and owner_layer.get("player") != null:
		var p: Node = owner_layer.player
		if not _player_input_muted:
			_saved_player_input = p.is_processing_input()
			_saved_player_unhandled_input = p.is_processing_unhandled_input()
			p.set_process_input(false)
			p.set_process_unhandled_input(false)
			_player_input_muted = true
		if not _player_paused and not bool(p.get("program_driven")):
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
	if owner_layer != null and owner_layer.get("player") != null:
		var p: Node = owner_layer.player
		if _player_paused:
			p.set("program_driven", false)
			p.set_process(_saved_player_process)
			p.set_physics_process(_saved_player_physics)
			_player_paused = false
		if _player_input_muted:
			p.set_process_input(_saved_player_input)
			p.set_process_unhandled_input(_saved_player_unhandled_input)
			_player_input_muted = false
	if _mouse_owned:
		_mouse_owned = false
		var us: Variant = owner_layer.get("ui_state") if owner_layer != null else null
		if us != null and us.has_method("release_cursor"):
			us.call("release_cursor", "world_map_ui")
		else:
			Input.mouse_mode = _saved_mouse_mode
	_set_box_zoom_mode(false)


func _sync_external_hud() -> void:
	if owner_layer == null:
		return
	var sui: Variant = owner_layer.get("story_ui")
	if sui != null and sui.has_method("_sync_tracker_visibility"):
		sui.call("_sync_tracker_visibility")


# ==============================================================================
# UI Layout Construction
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
	_root = Control.new()
	_root.name = "WorldAtlasRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.052, 0.084, 0.142, 0.98)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	var shell := VBoxContainer.new()
	shell.set_anchors_preset(Control.PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation", 0)
	_root.add_child(shell)

	# -------------------- TOP HEADER BAR --------------------
	_top_bar = PanelContainer.new()
	_top_bar.custom_minimum_size = Vector2(0.0, 62.0)
	_top_bar.add_theme_stylebox_override("panel", _make_box(COL_INDIGO, Color(0.906, 0.765, 0.486, 0.55), 0, 20, 10, 1))
	shell.add_child(_top_bar)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 12)
	_top_bar.add_child(th)

	var brand := Label.new()
	brand.text = "✦ 山海星图"
	brand.add_theme_font_size_override("font_size", 24)
	brand.add_theme_color_override("font_color", COL_GOLD)
	th.add_child(brand)

	_pos_badge_lbl = Label.new()
	_pos_badge_lbl.text = "· 海风站"
	_pos_badge_lbl.add_theme_font_size_override("font_size", 14)
	_pos_badge_lbl.add_theme_color_override("font_color", COL_MIST)
	th.add_child(_pos_badge_lbl)

	var search_wrap := HBoxContainer.new()
	search_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_wrap.add_theme_constant_override("separation", 6)
	th.add_child(search_wrap)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "◎ 搜索 150+ 地点、建筑、旅伴、登空口或玩法标签…"
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.custom_minimum_size = Vector2(320.0, 38.0)
	_search_edit.clear_button_enabled = true
	_search_edit.add_theme_font_size_override("font_size", 15)
	_search_edit.add_theme_color_override("font_color", COL_CREAM)
	_search_edit.add_theme_color_override("font_placeholder_color", Color(0.70, 0.78, 0.88, 0.70))
	_search_edit.add_theme_stylebox_override("normal", _make_box(Color(0.06, 0.09, 0.15, 0.95), Color(0.906, 0.765, 0.486, 0.42), 10, 14, 6, 1))
	_search_edit.add_theme_stylebox_override("focus", _make_box(Color(0.08, 0.12, 0.20, 0.98), COL_GOLD, 10, 14, 6, 1))
	_search_edit.text_changed.connect(_on_search_changed)
	search_wrap.add_child(_search_edit)

	_theme_btn = _make_top_btn("☀ 自动(晴昼)", func() -> void: _on_cycle_theme())
	th.add_child(_theme_btn)

	th.add_child(_make_top_btn("◈ 玩法导览 [G]", func() -> void: _open_gameplay_guide()))
	th.add_child(_make_top_btn("◎ 3D俯视 [V]", func() -> void: _open_overhead_3d()))

	_sidebar_toggle_btn = _make_top_btn("◧ 收起导览", func() -> void: _toggle_sidebar())
	th.add_child(_sidebar_toggle_btn)

	var close_btn := _make_top_btn("✕ 返回世界 [M]", func() -> void: close_map(), true)
	th.add_child(close_btn)

	# -------------------- BODY SPLIT (CANVAS + COLLAPSIBLE SIDEBAR) --------------------
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	shell.add_child(body)

	# Map Canvas Container
	_map_area = Control.new()
	_map_area.name = "AtlasMapArea"
	_map_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_area.clip_contents = true
	body.add_child(_map_area)

	_canvas = AtlasCanvas.new()
	_canvas.name = "AtlasCanvas"
	_canvas.host = self
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_area.add_child(_canvas)

	# Floating Bare-Land Confirm Pin Popup
	_pin_popup = PanelContainer.new()
	_pin_popup.visible = false
	_pin_popup.add_theme_stylebox_override("panel", _make_box(COL_INDIGO, COL_GOLD, 10, 12, 8, 1))
	_map_area.add_child(_pin_popup)
	var phb := HBoxContainer.new()
	phb.add_theme_constant_override("separation", 8)
	_pin_popup.add_child(phb)
	_pin_lbl = Label.new()
	_pin_lbl.text = "地图选点"
	_pin_lbl.add_theme_font_size_override("font_size", 13)
	_pin_lbl.add_theme_color_override("font_color", COL_CREAM)
	phb.add_child(_pin_lbl)
	var pin_go := Button.new()
	pin_go.text = "✦ 安全传送至此"
	pin_go.focus_mode = Control.FOCUS_NONE
	pin_go.add_theme_font_size_override("font_size", 13)
	pin_go.add_theme_color_override("font_color", COL_CREAM)
	pin_go.add_theme_stylebox_override("normal", _make_box(Color("#23544e"), COL_GOLD, 8, 10, 4, 1))
	pin_go.add_theme_stylebox_override("hover", _make_box(Color("#2e6e66"), COL_CREAM, 8, 10, 4, 1))
	pin_go.pressed.connect(_confirm_pin_travel)
	phb.add_child(pin_go)
	var pin_x := Button.new()
	pin_x.text = "✕"
	pin_x.focus_mode = Control.FOCUS_NONE
	pin_x.add_theme_font_size_override("font_size", 12)
	pin_x.add_theme_color_override("font_color", COL_MIST)
	pin_x.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.6, 0.7, 0.8, 0.35), 7, 7, 4, 1))
	pin_x.pressed.connect(_clear_pin)
	phb.add_child(pin_x)

	# Floating Top-Left Layer Filter Strip
	_build_layer_filter_bar()

	# Floating Bottom-Left Thematic Routes Ribbon + Cursor Coord
	_build_routes_ribbon()

	# Floating Bottom-Right Map Controls (+ / - / Me / Reset)
	_build_map_zoom_controls()

	# Floating Place Detail Preview Card (Bottom-Right above zoom buttons when sidebar collapsed, or anchored cleanly inside map area)
	_detail_panel = PanelContainer.new()
	_detail_panel.name = "PlaceDetailCard"
	_detail_panel.visible = false
	_detail_panel.anchor_left = 0.0
	_detail_panel.anchor_right = 0.0
	_detail_panel.anchor_top = 1.0
	_detail_panel.anchor_bottom = 1.0
	_detail_panel.offset_left = 18.0
	_detail_panel.offset_right = 418.0
	_detail_panel.offset_top = -316.0
	_detail_panel.offset_bottom = -84.0
	_detail_panel.add_theme_stylebox_override("panel", _make_box(COL_PARCHMENT, COL_GOLD_DEEP, 14, 18, 14, 2))
	_map_area.add_child(_detail_panel)
	_detail_box = VBoxContainer.new()
	_detail_box.add_theme_constant_override("separation", 8)
	_detail_panel.add_child(_detail_box)

	# -------------------- RIGHT COLLAPSIBLE SIDEBAR --------------------
	_sidebar_panel = PanelContainer.new()
	_sidebar_panel.name = "AtlasSidebar"
	_sidebar_panel.custom_minimum_size = Vector2(396.0, 0.0)
	_sidebar_panel.add_theme_stylebox_override("panel", _make_box(COL_INDIGO, Color(0.906, 0.765, 0.486, 0.40), 0, 16, 14, 1))
	body.add_child(_sidebar_panel)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 10)
	_sidebar_panel.add_child(svb)

	# Sidebar Mode Tabs (六大板块 / 收藏与足迹)
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 8)
	svb.add_child(mrow)
	for pair in [["sectors", "六大板块导览"], ["favs", "★ 收藏与足迹"]]:
		var mb := Button.new()
		mb.text = str(pair[1])
		mb.focus_mode = Control.FOCUS_NONE
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.add_theme_font_size_override("font_size", 14)
		var mode_k := str(pair[0])
		mb.pressed.connect(func() -> void:
			_sidebar_mode = mode_k
			_refresh_sidebar()
		)
		mrow.add_child(mb)
		_sidebar_tab_btns[mode_k] = mb

	# 4 Sector Pills
	var sgrid := GridContainer.new()
	sgrid.columns = 2
	sgrid.add_theme_constant_override("h_separation", 8)
	sgrid.add_theme_constant_override("v_separation", 8)
	svb.add_child(sgrid)
	for pair in [
		["mainland", "✦ 主岛城镇"],
		["twin_islands", "✦ 近海双岛"],
		["fairy_mountain", "✦ 云岫仙山"],
		["sky_islands", "✦ 天空群岛"],
	]:
		var sb := Button.new()
		sb.text = str(pair[1])
		sb.focus_mode = Control.FOCUS_NONE
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.add_theme_font_size_override("font_size", 14)
		var sk := str(pair[0])
		sb.pressed.connect(func() -> void: _on_select_sector(sk))
		sgrid.add_child(sb)
		_sector_btns[sk] = sb

	var haien_btn := Button.new()
	haien_btn.text = "✦ 海恩院 · 海风梦境乐园"
	haien_btn.focus_mode = Control.FOCUS_NONE
	haien_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haien_btn.add_theme_font_size_override("font_size", 14)
	haien_btn.pressed.connect(func() -> void: _on_select_sector("haien_park"))
	svb.add_child(haien_btn)
	_sector_btns["haien_park"] = haien_btn

	var bazaar_btn := Button.new()
	bazaar_btn.text = "✦ 沧溟元宵古坊市 · 唐宋灯会"
	bazaar_btn.focus_mode = Control.FOCUS_NONE
	bazaar_btn.add_theme_font_size_override("font_size", 14)
	bazaar_btn.pressed.connect(func() -> void: _on_select_sector("ancient_bazaar"))
	svb.add_child(bazaar_btn)
	_sector_btns["ancient_bazaar"] = bazaar_btn

	_sidebar_scroll = ScrollContainer.new()
	_sidebar_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sidebar_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svb.add_child(_sidebar_scroll)

	_sidebar_box = VBoxContainer.new()
	_sidebar_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sidebar_box.add_theme_constant_override("separation", 8)
	_sidebar_scroll.add_child(_sidebar_box)

	_blueprint_modal = FloorBlueprintModal.new()
	_blueprint_modal.name = "FloorBlueprintModal"
	_blueprint_modal.travel_floor_requested.connect(_on_floor_travel_requested)
	_root.add_child(_blueprint_modal)


func _build_layer_filter_bar() -> void:
	var bar := PanelContainer.new()
	bar.anchor_left = 0.0
	bar.anchor_top = 0.0
	bar.offset_left = 18.0
	bar.offset_top = 14.0
	bar.add_theme_stylebox_override("panel", _make_box(COL_INDIGO_GLASS, Color(0.906, 0.765, 0.486, 0.45), 12, 10, 6, 1))
	_map_area.add_child(bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	bar.add_child(hb)

	var defs := [
		["landmark", "★ 核心地标", Color("#f3cd7a")],
		["npc", "● 驻地NPC", Color("#ffdf80")],
		["sky_entry", "◆ 五路登空", Color("#6ce5dc")],
		["sky_layer", "☁ 天空浮层", Color("#96c5ff")],
		["photo_sign", "◎ 拍照与景签", Color("#f7a98f")],
		["building", "▪ 建筑细项", Color("#d4c7a9")],
	]
	for d in defs:
		var k := str(d[0])
		var b := Button.new()
		b.text = str(d[1])
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func() -> void:
			layers_on[k] = not bool(layers_on.get(k, true))
			_style_layer_btn(k)
			if _canvas != null:
				_canvas.queue_redraw()
		)
		hb.add_child(b)
		_layer_btns[k] = {"btn": b, "col": d[2]}
		_style_layer_btn(k)


func _style_layer_btn(k: String) -> void:
	if not _layer_btns.has(k):
		return
	var entry: Dictionary = _layer_btns[k]
	var b: Button = entry["btn"]
	var col: Color = entry["col"]
	var on := bool(layers_on.get(k, true))
	if on:
		b.add_theme_color_override("font_color", col)
		b.add_theme_stylebox_override("normal", _make_box(Color(0.18, 0.25, 0.37, 0.96), Color(col.r, col.g, col.b, 0.78), 8, 10, 4, 1))
		b.add_theme_stylebox_override("hover", _make_box(Color(0.24, 0.32, 0.45, 0.98), col, 8, 10, 4, 1))
	else:
		b.add_theme_color_override("font_color", Color(0.62, 0.69, 0.78, 0.72))
		b.add_theme_stylebox_override("normal", _make_box(Color(0.08, 0.11, 0.18, 0.78), Color(0.45, 0.52, 0.64, 0.28), 8, 10, 4, 1))
		b.add_theme_stylebox_override("hover", _make_box(Color(0.14, 0.19, 0.28, 0.90), Color(0.75, 0.80, 0.88, 0.45), 8, 10, 4, 1))


func _build_routes_ribbon() -> void:
	var bar := PanelContainer.new()
	bar.anchor_left = 0.0
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 18.0
	bar.offset_top = -66.0
	bar.offset_bottom = -16.0
	bar.add_theme_stylebox_override("panel", _make_box(COL_INDIGO_GLASS, Color(0.906, 0.765, 0.486, 0.45), 12, 12, 7, 1))
	_map_area.add_child(bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	bar.add_child(hb)

	var lbl := Label.new()
	lbl.text = "漫游线："
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", COL_GOLD)
	hb.add_child(lbl)

	if atlas != null:
		for r in (atlas.get("routes") as Array):
			if not (r is Dictionary):
				continue
			var rd := r as Dictionary
			var rid := str(rd.get("id", ""))
			var b := Button.new()
			var btn_txt := str(rd.get("name", rid))
			if rid == "route_haien_park":
				btn_txt = "海恩院全园巡礼"
			elif rid == "route_ancient_bazaar":
				btn_txt = "沧溟古坊市夜游"
			b.text = btn_txt
			b.tooltip_text = "%s · %s" % [str(rd.get("name", rid)), str(rd.get("desc", ""))]
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_size_override("font_size", 12)
			b.pressed.connect(func() -> void: _toggle_route(rid))
			hb.add_child(b)
			_route_btns[rid] = {"btn": b, "col": rd.get("color", COL_GOLD)}
			_style_route_btn(rid)

	_cursor_info_lbl = Label.new()
	_cursor_info_lbl.text = "｜拖图·缩放·点击·双击传送"
	_cursor_info_lbl.add_theme_font_size_override("font_size", 12)
	_cursor_info_lbl.add_theme_color_override("font_color", COL_MIST)
	hb.add_child(_cursor_info_lbl)


func _style_route_btn(rid: String) -> void:
	if not _route_btns.has(rid):
		return
	var entry: Dictionary = _route_btns[rid]
	var b: Button = entry["btn"]
	var col: Color = entry["col"]
	var on := (_active_route_id == rid)
	if on:
		b.add_theme_color_override("font_color", COL_INK)
		b.add_theme_stylebox_override("normal", _make_box(col, COL_CREAM, 8, 10, 4, 1))
		b.add_theme_stylebox_override("hover", _make_box(col.lightened(0.12), COL_CREAM, 8, 10, 4, 1))
	else:
		b.add_theme_color_override("font_color", COL_CREAM)
		b.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(col.r, col.g, col.b, 0.42), 8, 10, 4, 1))
		b.add_theme_stylebox_override("hover", _make_box(Color(0.22, 0.29, 0.42, 0.96), col, 8, 10, 4, 1))


func _build_map_zoom_controls() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -368.0
	panel.offset_right = -16.0
	panel.offset_top = -66.0
	panel.offset_bottom = -16.0
	panel.add_theme_stylebox_override("panel", _make_box(COL_INDIGO_GLASS, Color(0.906, 0.765, 0.486, 0.45), 12, 8, 6, 1))
	_map_area.add_child(panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	panel.add_child(hb)
	_zoom_pct_lbl = Label.new()
	_zoom_pct_lbl.text = "105%"
	_zoom_pct_lbl.custom_minimum_size = Vector2(52.0, 0.0)
	_zoom_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_pct_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_zoom_pct_lbl.add_theme_font_size_override("font_size", 13)
	_zoom_pct_lbl.add_theme_color_override("font_color", COL_GOLD)
	hb.add_child(_zoom_pct_lbl)
	hb.add_child(_make_ctrl_btn("＋", "放大地图 (+ 键 / 滚轮上)", func() -> void: zoom_by(1.28)))
	hb.add_child(_make_ctrl_btn("－", "缩小地图 (- 键 / 滚轮下)", func() -> void: zoom_by(1.0 / 1.28)))
	_box_zoom_btn = _make_ctrl_btn("⊕ 框选", "局部框选放大（亦可按住 Shift+左键拖拽框选，快捷键 B）", func() -> void: _set_box_zoom_mode(not _box_zoom_mode))
	hb.add_child(_box_zoom_btn)
	hb.add_child(_make_ctrl_btn("◎ 我", "居中到玩家当前位置", func() -> void: _focus_on_player()))
	hb.add_child(_make_ctrl_btn("⊞ 全景", "恢复海陆空全景视野 (0 键)", func() -> void: _reset_panorama_view(false)))


func _set_box_zoom_mode(enabled: bool) -> void:
	_box_zoom_mode = enabled
	if is_instance_valid(_box_zoom_btn):
		_box_zoom_btn.text = "⊕ 框选✓" if enabled else "⊕ 框选"
		var bg := Color("#23544e") if enabled else COL_INDIGO_CARD
		var bd := COL_MINT if enabled else Color(0.906, 0.765, 0.486, 0.45)
		_box_zoom_btn.add_theme_stylebox_override("normal", _make_box(bg, bd, 8, 8, 5, 1))
	if is_instance_valid(_canvas):
		_canvas.mouse_default_cursor_shape = Control.CURSOR_CROSS if enabled else Control.CURSOR_ARROW
		_canvas.queue_redraw()


func zoom_to_screen_rect(rect: Rect2) -> void:
	if _canvas == null:
		return
	var r := rect.abs()
	if r.size.x < 18.0 or r.size.y < 18.0:
		return
	var mid_scr := r.get_center()
	var target_w := _canvas.screen_to_world_with(mid_scr, cam_center, cam_zoom)
	var ratio_x := _canvas.size.x / maxf(24.0, r.size.x)
	var ratio_y := _canvas.size.y / maxf(24.0, r.size.y)
	var scale_factor := minf(ratio_x, ratio_y)
	target_center = target_w
	target_zoom = clampf(cam_zoom * scale_factor, MIN_ZOOM, MAX_ZOOM)
	_clamp_target_center()
	focus_pulse_time = 1.6


func get_zoom_state() -> Dictionary:
	return {
		"open": _open,
		"mouse_mode": Input.mouse_mode,
		"cam_zoom": cam_zoom,
		"target_zoom": target_zoom,
		"cam_center": cam_center,
		"target_center": target_center,
		"box_zoom_mode": _box_zoom_mode,
		"min_zoom": MIN_ZOOM,
		"max_zoom": MAX_ZOOM,
	}


func _make_top_btn(label: String, cb: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	if primary:
		b.add_theme_color_override("font_color", COL_CREAM)
		b.add_theme_stylebox_override("normal", _make_box(Color("#23544e"), COL_GOLD, 9, 12, 6, 1))
		b.add_theme_stylebox_override("hover", _make_box(Color("#2f6d65"), COL_CREAM, 9, 12, 6, 1))
	else:
		b.add_theme_color_override("font_color", COL_CREAM)
		b.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.42), 9, 12, 6, 1))
		b.add_theme_stylebox_override("hover", _make_box(Color(0.22, 0.29, 0.42, 0.96), COL_GOLD, 9, 12, 6, 1))
	b.pressed.connect(cb)
	return b


func _make_ctrl_btn(label: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", COL_CREAM)
	b.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.45), 8, 8, 5, 1))
	b.add_theme_stylebox_override("hover", _make_box(Color(0.24, 0.31, 0.44, 0.96), COL_GOLD, 8, 8, 5, 1))
	b.pressed.connect(cb)
	return b


# ==============================================================================
# Map Camera & Interactions
# ==============================================================================

func _reset_panorama_view(instant: bool) -> void:
	target_center = Vector2(-140.0, 10.0)
	target_zoom = 1.02
	if instant:
		cam_center = target_center
		cam_zoom = target_zoom


func _focus_on_player() -> void:
	if owner_layer != null and owner_layer.get("player") is Node3D:
		var p: Vector3 = (owner_layer.player as Node3D).global_position
		target_center = Vector2(p.x, p.z)
		target_zoom = maxf(target_zoom, 2.35)
		focus_pulse_time = 2.0


func focus_world_point(xz: Vector2, zoom_lvl: float = 2.4) -> void:
	target_center = xz
	target_zoom = clampf(zoom_lvl, MIN_ZOOM, MAX_ZOOM)
	focus_pulse_time = 3.0


func zoom_by(factor: float, anchor_screen: Vector2 = Vector2.INF) -> void:
	var old_zoom := target_zoom
	var new_zoom := clampf(old_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if _canvas != null and anchor_screen != Vector2.INF:
		var before_w := _canvas.screen_to_world_with(anchor_screen, target_center, old_zoom)
		var after_w := _canvas.screen_to_world_with(anchor_screen, target_center, new_zoom)
		target_center += (before_w - after_w)
		_clamp_target_center()
	target_zoom = new_zoom


func _clamp_target_center() -> void:
	target_center.x = clampf(target_center.x, -1040.0, 760.0)
	target_center.y = clampf(target_center.y, -860.0, 900.0)


func _on_cycle_theme() -> void:
	if atlas == null:
		return
	atlas.call("cycle_theme_mode")
	_sync_theme_btn()


func _sync_theme_btn() -> void:
	if _theme_btn == null or atlas == null:
		return
	var mode := str(atlas.get("prefs").get("theme_mode", "auto"))
	var is_n := bool(atlas.call("should_use_night_theme"))
	if mode == "auto":
		_theme_btn.text = "☾ 自动(星夜)" if is_n else "☀ 自动(晴昼)"
	elif mode == "day":
		_theme_btn.text = "☀ 晴昼海图"
	else:
		_theme_btn.text = "☾ 星夜海图"


func _toggle_sidebar() -> void:
	_sidebar_collapsed = not _sidebar_collapsed
	if atlas != null:
		atlas.call("set_sidebar_collapsed", _sidebar_collapsed)
	_apply_sidebar_state()


func _apply_sidebar_state() -> void:
	if _sidebar_panel != null:
		_sidebar_panel.visible = not _sidebar_collapsed
	if _sidebar_toggle_btn != null:
		_sidebar_toggle_btn.text = "◨ 展开导览" if _sidebar_collapsed else "◧ 收起导览"


func _toggle_route(rid: String) -> void:
	if _active_route_id == rid:
		_active_route_id = ""
	else:
		_active_route_id = rid
		# 柔和聚焦到该主题路线的重心
		if atlas != null:
			for r in (atlas.get("routes") as Array):
				if r is Dictionary and str((r as Dictionary).get("id", "")) == rid:
					var pts: Array = atlas.call("get_route_points", r)
					if not pts.is_empty():
						var acc := Vector2.ZERO
						for p in pts:
							var v: Vector3 = (p as Dictionary).get("pos", Vector3.ZERO) as Vector3
							acc += Vector2(v.x, v.z)
						target_center = acc / float(pts.size())
						target_zoom = clampf(target_zoom, 1.05, 1.65)
	for k in _route_btns.keys():
		_style_route_btn(str(k))
	if _canvas != null:
		_canvas.queue_redraw()


func _on_select_sector(sector_id: String) -> void:
	_active_sector_id = sector_id
	_sidebar_mode = "sectors"
	if atlas != null:
		var s: Dictionary = atlas.call("get_sector_def", sector_id)
		if s.get("center") is Vector2:
			target_center = s["center"] as Vector2
			target_zoom = float(s.get("zoom", 1.5))
	_refresh_sidebar()


func _on_search_changed(new_text: String) -> void:
	_search_query = new_text.strip_edges()
	_refresh_sidebar()


func _open_gameplay_guide() -> void:
	close_map()
	if owner_layer != null:
		var gguide: Variant = owner_layer.get("gameplay_guide_ui")
		if gguide != null and gguide.has_method("open_guide"):
			gguide.call("open_guide", 0)


func _open_overhead_3d() -> void:
	var ov: Node = owner_layer.get("overhead") if owner_layer != null else null
	if is_instance_valid(ov):
		close_map()
		ov.set_enabled(true)


func _refresh_position_badge() -> void:
	if _pos_badge_lbl == null or atlas == null:
		return
	var ppos := Vector3(289.0, 3.7, 248.0)
	if owner_layer != null and owner_layer.get("player") is Node3D:
		ppos = (owner_layer.player as Node3D).global_position
	var rname := str(atlas.call("get_current_region_label", ppos))
	_pos_badge_lbl.text = "· %s  (%.0f, %.0f · 海拔 %.0fm)" % [rname, ppos.x, ppos.z, ppos.y]


# ==============================================================================
# Sidebar & Place Detail Card
# ==============================================================================

func _refresh_sidebar() -> void:
	if atlas == null or _sidebar_box == null:
		return
	for k in _sidebar_tab_btns.keys():
		var b: Button = _sidebar_tab_btns[k]
		var on := (_sidebar_mode == str(k)) and _search_query.is_empty()
		if on:
			b.add_theme_color_override("font_color", COL_INK)
			b.add_theme_stylebox_override("normal", _make_box(COL_GOLD, COL_CREAM, 9, 8, 6, 1))
			b.add_theme_stylebox_override("hover", _make_box(Color("#f2d598"), COL_CREAM, 9, 8, 6, 1))
		else:
			b.add_theme_color_override("font_color", COL_CREAM)
			b.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.35), 9, 8, 6, 1))
			b.add_theme_stylebox_override("hover", _make_box(Color(0.22, 0.29, 0.42, 0.96), COL_GOLD, 9, 8, 6, 1))

	for sk in _sector_btns.keys():
		var sb: Button = _sector_btns[sk]
		var sdef: Dictionary = atlas.call("get_sector_def", str(sk))
		var col: Color = sdef.get("color", COL_GOLD) as Color
		var active := (_active_sector_id == str(sk) and _sidebar_mode == "sectors" and _search_query.is_empty())
		if active:
			sb.add_theme_color_override("font_color", COL_INK)
			sb.add_theme_stylebox_override("normal", _make_box(col, COL_CREAM, 9, 8, 6, 1))
			sb.add_theme_stylebox_override("hover", _make_box(col.lightened(0.12), COL_CREAM, 9, 8, 6, 1))
		else:
			sb.add_theme_color_override("font_color", COL_CREAM)
			sb.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(col.r, col.g, col.b, 0.38), 9, 8, 6, 1))
			sb.add_theme_stylebox_override("hover", _make_box(Color(0.20, 0.27, 0.39, 0.95), col, 9, 8, 6, 1))

	_clear(_sidebar_box)
	if _sidebar_scroll != null:
		_sidebar_scroll.scroll_vertical = 0

	if not _search_query.is_empty():
		var hits: Array = atlas.call("find_places", _search_query, "")
		var hdr := Label.new()
		hdr.text = "搜索「%s」· 共 %d 个匹配地点" % [_search_query, hits.size()]
		hdr.add_theme_font_size_override("font_size", 14)
		hdr.add_theme_color_override("font_color", COL_GOLD)
		_sidebar_box.add_child(hdr)
		if hits.is_empty():
			var em := Label.new()
			em.text = "未找到匹配地点，可尝试输入「海风站 / 摩天轮 / 仙山 / 望月屿 / 珊瑚岛 / 林汐」"
			em.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			em.add_theme_font_size_override("font_size", 13)
			em.add_theme_color_override("font_color", COL_MIST)
			_sidebar_box.add_child(em)
		else:
			for h in hits.slice(0, 60):
				_sidebar_box.add_child(_build_place_row(h as Dictionary))
		return

	if _sidebar_mode == "favs":
		_build_favs_recents_sidebar()
		return

	# 默认：四大板块世界观卡片 + 该板块精选与全部地点
	var sec: Dictionary = atlas.call("get_sector_def", _active_sector_id)
	_sidebar_box.add_child(_build_sector_lore_card(sec))

	var sec_places: Array = atlas.call("find_places", "", _active_sector_id)
	var majors: Array[Dictionary] = []
	var minors: Array[Dictionary] = []
	for p in sec_places:
		var pd := p as Dictionary
		if str(pd.get("tier", "minor")) == "major":
			majors.append(pd)
		else:
			minors.append(pd)

	if not majors.is_empty():
		var mh := Label.new()
		mh.text = "✦ 精选核心地标与旅伴（%d）" % majors.size()
		mh.add_theme_font_size_override("font_size", 14)
		mh.add_theme_color_override("font_color", COL_GOLD)
		_sidebar_box.add_child(mh)
		for m in majors:
			_sidebar_box.add_child(_build_place_row(m))

	if not minors.is_empty():
		var lh := Label.new()
		lh.text = "▪ 更多建筑、机位与打卡点（%d）" % minors.size()
		lh.add_theme_font_size_override("font_size", 14)
		lh.add_theme_color_override("font_color", COL_MIST)
		_sidebar_box.add_child(lh)
		for m in minors.slice(0, 55):
			_sidebar_box.add_child(_build_place_row(m))


func _build_sector_lore_card(sec: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_box(COL_PARCHMENT, COL_GOLD_DEEP, 12, 14, 12, 1))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var t := Label.new()
	t.text = str(sec.get("name", ""))
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", COL_INK)
	vb.add_child(t)

	var sub := Label.new()
	sub.text = str(sec.get("subtitle", ""))
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color("#7d5418"))
	vb.add_child(sub)

	var lore := Label.new()
	lore.text = str(sec.get("lore", ""))
	lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lore.add_theme_font_size_override("font_size", 13)
	lore.add_theme_color_override("font_color", COL_INK_MUTED)
	vb.add_child(lore)

	var tag_flow := HFlowContainer.new()
	tag_flow.add_theme_constant_override("h_separation", 6)
	tag_flow.add_theme_constant_override("v_separation", 5)
	vb.add_child(tag_flow)
	for tg in (sec.get("tags", []) as Array):
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", _make_box(Color("#e8dcc4"), COL_PARCHMENT_BORDER, 7, 8, 2, 1))
		var tl := Label.new()
		tl.text = str(tg)
		tl.add_theme_font_size_override("font_size", 11)
		tl.add_theme_color_override("font_color", Color("#5e4219"))
		pill.add_child(tl)
		tag_flow.add_child(pill)

	return card


func _build_favs_recents_sidebar() -> void:
	var by_id: Dictionary = atlas.get("places_by_id")
	var favs: Array = atlas.get("prefs").get("favorites", [])
	var fh := Label.new()
	fh.text = "★ 我的星标收藏（%d）" % favs.size()
	fh.add_theme_font_size_override("font_size", 14)
	fh.add_theme_color_override("font_color", COL_GOLD)
	_sidebar_box.add_child(fh)
	if favs.is_empty():
		var e1 := Label.new()
		e1.text = "点击任意地点详情卡上的 ☆ 即可加入星标收藏，随本地进度自动保存。"
		e1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e1.add_theme_font_size_override("font_size", 13)
		e1.add_theme_color_override("font_color", COL_MIST)
		_sidebar_box.add_child(e1)
	else:
		for fid in favs:
			if by_id.has(str(fid)):
				_sidebar_box.add_child(_build_place_row(by_id[str(fid)] as Dictionary))

	var recs: Array = atlas.get("prefs").get("recents", [])
	var rh := Label.new()
	rh.text = "↺ 最近访问足迹（%d）" % recs.size()
	rh.add_theme_font_size_override("font_size", 14)
	rh.add_theme_color_override("font_color", COL_MINT)
	_sidebar_box.add_child(rh)
	if recs.is_empty():
		var e2 := Label.new()
		e2.text = "使用山海星图或玩法导览传送后，你的常去地点会自动记录在这里。"
		e2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e2.add_theme_font_size_override("font_size", 13)
		e2.add_theme_color_override("font_color", COL_MIST)
		_sidebar_box.add_child(e2)
	else:
		for rid in recs:
			if by_id.has(str(rid)):
				_sidebar_box.add_child(_build_place_row(by_id[str(rid)] as Dictionary))


func _build_place_row(place: Dictionary) -> Button:
	var pid := str(place.get("id", ""))
	var is_sel := (pid == _selected_place_id)
	var is_fav := atlas != null and bool(atlas.call("is_favorite", pid))
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text = "%s%s  ·  %s" % [
		("★ " if is_fav else _cat_glyph(str(place.get("category", ""))) + " "),
		str(place.get("name", pid)),
		str(place.get("zone_name", "")),
	]
	b.add_theme_font_size_override("font_size", 13)
	if is_sel:
		b.add_theme_color_override("font_color", COL_INK)
		b.add_theme_stylebox_override("normal", _make_box(COL_GOLD, COL_CREAM, 8, 10, 7, 1))
		b.add_theme_stylebox_override("hover", _make_box(Color("#f3d79d"), COL_CREAM, 8, 10, 7, 1))
	else:
		b.add_theme_color_override("font_color", COL_CREAM)
		b.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.25), 8, 10, 7, 1))
		b.add_theme_stylebox_override("hover", _make_box(Color(0.21, 0.28, 0.40, 0.96), COL_GOLD, 8, 10, 7, 1))
	b.pressed.connect(func() -> void: _select_place(place, true))
	return b


func _select_place(place: Dictionary, pan_to: bool) -> void:
	_selected_place_id = str(place.get("id", ""))
	_clear_pin()
	var pos: Vector3 = place.get("pos", Vector3.ZERO) as Vector3
	if pan_to:
		focus_world_point(Vector2(pos.x, pos.z), maxf(target_zoom, 2.25))
	_populate_detail_card(place)
	_refresh_sidebar()


func _populate_detail_card(place: Dictionary) -> void:
	_clear(_detail_box)
	_detail_panel.visible = true
	var pid := str(place.get("id", ""))
	var pos: Vector3 = place.get("pos", Vector3.ZERO) as Vector3
	var dist_m := 0.0
	if owner_layer != null and owner_layer.get("player") is Node3D:
		dist_m = (owner_layer.player as Node3D).global_position.distance_to(pos)
	var is_fav := atlas != null and bool(atlas.call("is_favorite", pid))

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_detail_box.add_child(head)

	var title := Label.new()
	title.text = str(place.get("name", pid))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", COL_INK)
	head.add_child(title)

	var fav_btn := Button.new()
	fav_btn.text = "★ 已收藏" if is_fav else "☆ 收藏"
	fav_btn.focus_mode = Control.FOCUS_NONE
	fav_btn.add_theme_font_size_override("font_size", 12)
	fav_btn.add_theme_color_override("font_color", Color("#6b460e") if is_fav else COL_INK_MUTED)
	fav_btn.add_theme_stylebox_override("normal", _make_box(Color("#f3e0b2") if is_fav else Color("#eae0cc"), COL_GOLD_DEEP, 8, 8, 3, 1))
	fav_btn.pressed.connect(func() -> void:
		atlas.call("toggle_favorite", pid)
		_populate_detail_card(place)
		_refresh_sidebar()
	)
	head.add_child(fav_btn)

	var xbtn := Button.new()
	xbtn.text = "✕"
	xbtn.focus_mode = Control.FOCUS_NONE
	xbtn.add_theme_font_size_override("font_size", 12)
	xbtn.add_theme_color_override("font_color", COL_INK_MUTED)
	xbtn.add_theme_stylebox_override("normal", _make_box(Color("#e8decb"), COL_PARCHMENT_BORDER, 7, 7, 3, 1))
	xbtn.pressed.connect(func() -> void:
		_selected_place_id = ""
		_detail_panel.visible = false
	)
	head.add_child(xbtn)

	var meta := Label.new()
	meta.text = "%s  ·  距你 %.0fm  ·  坐标 (%.0f, %.0f)" % [
		str(place.get("zone_name", "小鞠世界")), dist_m, pos.x, pos.z
	]
	meta.add_theme_font_size_override("font_size", 12)
	meta.add_theme_color_override("font_color", Color("#7c571f"))
	_detail_box.add_child(meta)

	var desc := Label.new()
	desc.text = str(place.get("desc", place.get("subtitle", "")))
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", COL_INK_MUTED)
	_detail_box.add_child(desc)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	_detail_box.add_child(foot)

	var go_btn := Button.new()
	go_btn.text = "✦ 安全传送至此"
	go_btn.focus_mode = Control.FOCUS_NONE
	go_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go_btn.add_theme_font_size_override("font_size", 14)
	go_btn.add_theme_color_override("font_color", COL_CREAM)
	go_btn.add_theme_stylebox_override("normal", _make_box(Color("#234f4a"), COL_GOLD, 9, 12, 7, 1))
	go_btn.add_theme_stylebox_override("hover", _make_box(Color("#2f6a63"), COL_CREAM, 9, 12, 7, 1))
	go_btn.pressed.connect(func() -> void: _travel_to_place(place))
	foot.add_child(go_btn)

	var nav_btn := Button.new()
	nav_btn.text = "✦ 步行路线指引"
	nav_btn.focus_mode = Control.FOCUS_NONE
	nav_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_btn.add_theme_font_size_override("font_size", 14)
	nav_btn.add_theme_color_override("font_color", COL_CREAM)
	nav_btn.add_theme_stylebox_override("normal", _make_box(Color("#2a4068"), COL_GOLD, 9, 12, 7, 1))
	nav_btn.add_theme_stylebox_override("hover", _make_box(Color("#38558a"), COL_CREAM, 9, 12, 7, 1))
	nav_btn.pressed.connect(func() -> void: _walk_guide_to_place(place))
	foot.add_child(nav_btn)

	if bool(place.get("has_floor_plan", false)):
		var fp_btn := Button.new()
		fp_btn.text = "⊞ 室内楼层图"
		fp_btn.focus_mode = Control.FOCUS_NONE
		fp_btn.add_theme_font_size_override("font_size", 13)
		fp_btn.add_theme_color_override("font_color", COL_CREAM)
		fp_btn.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, COL_GOLD_DEEP, 9, 10, 7, 1))
		fp_btn.add_theme_stylebox_override("hover", _make_box(Color(0.22, 0.29, 0.42, 0.96), COL_GOLD, 9, 10, 7, 1))
		fp_btn.pressed.connect(func() -> void: _open_floor_blueprint(place))
		foot.add_child(fp_btn)


func _walk_guide_to_place(place: Dictionary) -> void:
	if owner_layer == null:
		return
	var target: Vector3 = place.get("safe", place.get("pos", Vector3.ZERO)) as Vector3
	var label := str(place.get("name", "目的地"))
	close_map()
	var rg: Variant = owner_layer.get("road_guidance")
	if rg != null and is_instance_valid(rg) and rg.has_method("set_custom_destination"):
		rg.call("set_custom_destination", target, label)
	var sui: Variant = owner_layer.get("story_ui")
	if sui != null and is_instance_valid(sui) and sui.has_method("show_toast"):
		sui.call("show_toast", "✦ 已开启前往「%s」的 3D 金色步行导航（N 键可隐显）" % label)


func _travel_to_place(place: Dictionary) -> void:
	if owner_layer == null:
		return
	var pid := str(place.get("id", ""))
	if atlas != null:
		atlas.call("record_recent", pid)
	var target: Vector3 = place.get("safe", place.get("pos", Vector3.ZERO)) as Vector3
	var label := str(place.get("name", "地图位置"))
	close_map()
	var mm: Variant = owner_layer.get("map_marker")
	if mm != null and mm.has_method("travel_to"):
		mm.call("travel_to", target, label)


func _open_building_blueprint(place_id: String) -> void:
	if atlas == null or place_id.is_empty():
		return
	var places_by_id: Dictionary = atlas.get("places_by_id")
	if places_by_id.has(place_id) and places_by_id[place_id] is Dictionary:
		_open_floor_blueprint(places_by_id[place_id] as Dictionary)


func _open_floor_blueprint(place: Dictionary) -> void:
	if not is_instance_valid(_blueprint_modal) or atlas == null:
		return
	var pid := str(place.get("id", ""))
	if pid.is_empty():
		return
	_blueprint_modal.open_for_place(atlas, pid)


func _on_floor_travel_requested(target: Vector3, label: String) -> void:
	if owner_layer == null:
		return
	if atlas != null and not _selected_place_id.is_empty():
		atlas.call("record_recent", _selected_place_id)
	close_map()
	var mm: Variant = owner_layer.get("map_marker")
	if mm != null and mm.has_method("travel_to"):
		mm.call("travel_to", target, label)


func _set_bare_land_pin(world_xz: Vector2) -> void:
	if owner_layer == null or owner_layer.get("world") == null:
		return
	# 先检查是否点在天空群岛上
	if bool(layers_on.get("sky_layer", true)):
		var sl: Vector3 = Vector3.INF
		if owner_layer.get("sky_expansion") != null:
			sl = owner_layer.sky_expansion.landing(world_xz)
		else:
			var sky_scr: Script = load("res://scripts/renewal/sky_expansion.gd") as Script
			if sky_scr != null:
				sl = sky_scr.call("static_landing", world_xz) as Vector3
		if sl != Vector3.INF:
			pin_world = sl
			pin_label = "天空群岛 · 浮空落点"
			pin_active = true
			_pin_lbl.text = pin_label
			_pin_popup.visible = true
			return
	# 再检查云岫仙山
	var is_fairy_land := false
	if owner_layer.get("sky_island") != null and owner_layer.sky_island.has_method("contains_land"):
		is_fairy_land = bool(owner_layer.sky_island.call("contains_land", Vector3(world_xz.x, 0.0, world_xz.y)))
	else:
		var isl_scr: Script = load("res://scripts/renewal/rebuild/island_preview.gd") as Script
		if isl_scr != null:
			is_fairy_land = bool(isl_scr.call("static_contains_land", Vector3(world_xz.x, 0.0, world_xz.y)))
	if is_fairy_land:
		pin_world = Vector3(-655.0, 4.4, 300.0)
		pin_label = "云岫仙山 · 登岛入口"
		pin_active = true
		_pin_lbl.text = pin_label
		_pin_popup.visible = true
		return
	# 主岛/双岛陆地
	var h := float(owner_layer.world.call("height_at", world_xz.x, world_xz.y))
	if h < -2.0:
		var sui: Variant = owner_layer.get("story_ui")
		if sui != null and sui.has_method("show_toast"):
			sui.call("show_toast", "这里是深海区域，请选择陆地、岛屿、桥梁或地点图标")
		_clear_pin()
		return
	pin_world = Vector3(world_xz.x, h + 0.25, world_xz.y)
	pin_label = "陆地选点 (%.0f, %.0f)" % [world_xz.x, world_xz.y]
	pin_active = true
	_pin_lbl.text = pin_label
	_pin_popup.visible = true


func _clear_pin() -> void:
	pin_active = false
	if _pin_popup != null:
		_pin_popup.visible = false


func _confirm_pin_travel() -> void:
	if not pin_active or owner_layer == null:
		return
	var target := pin_world
	var lbl := pin_label
	close_map()
	var mm: Variant = owner_layer.get("map_marker")
	if mm != null and mm.has_method("travel_to"):
		mm.call("travel_to", target, lbl)


func _cat_glyph(cat: String) -> String:
	match cat:
		"landmark": return "★"
		"amusement": return "✦"
		"sky_island": return "☁"
		"sky_entry": return "◆"
		"npc": return "●"
		"photo": return "◎"
		"scenic_sign": return "✦"
		"station_dock": return "⚓"
		"nature": return "❀"
		_: return "▪"


func _clear(node: Node) -> void:
	if node == null:
		return
	for c in node.get_children():
		c.queue_free()


# ==============================================================================
# High-Craft Cartographic Map Canvas Renderer
# ==============================================================================

class AtlasCanvas extends Control:
	var host: CanvasLayer = null

	var _dragging := false
	var _box_selecting := false
	var _box_rect := Rect2()
	var _drag_btn := 0
	var _press_pos := Vector2.ZERO
	var _last_pos := Vector2.ZERO
	var _dragged_dist := 0.0
	var _last_click_ms := 0
	var _last_click_id := ""
	var _visible_hits: Array[Dictionary] = []

	func _world_scale(zoom_val: float) -> float:
		var span := 1760.0
		if host != null and host.atlas != null:
			span = maxf(1.0, float(host.atlas.get("basemap_meta").get("span", 1760.0)))
		var fit := minf(maxf(size.x, 100.0), maxf(size.y, 100.0)) / span
		return fit * zoom_val

	func world_to_screen(world_xz: Vector2) -> Vector2:
		var s: float = _world_scale(float(host.cam_zoom))
		return size * 0.5 + (world_xz - host.cam_center) * s

	func screen_to_world_with(screen_pt: Vector2, center_val: Vector2, zoom_val: float) -> Vector2:
		var s := _world_scale(zoom_val)
		return center_val + (screen_pt - size * 0.5) / maxf(0.0001, s)

	func screen_to_world(screen_pt: Vector2) -> Vector2:
		return screen_to_world_with(screen_pt, host.cam_center, host.cam_zoom)

	func _gui_input(event: InputEvent) -> void:
		if host == null or not host._open:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				host.zoom_by(1.22, mb.position)
				accept_event()
				return
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				host.zoom_by(1.0 / 1.22, mb.position)
				accept_event()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_press_pos = mb.position
					_last_pos = mb.position
					_dragged_dist = 0.0
					if mb.button_index == MOUSE_BUTTON_LEFT and (mb.shift_pressed or bool(host._box_zoom_mode)):
						_box_selecting = true
						_dragging = false
						_box_rect = Rect2(mb.position, Vector2.ZERO)
						queue_redraw()
					else:
						_box_selecting = false
						_dragging = true
						_drag_btn = mb.button_index
				else:
					if _box_selecting:
						_box_selecting = false
						var r := _box_rect.abs()
						_box_rect = Rect2()
						queue_redraw()
						if r.size.x >= 18.0 and r.size.y >= 18.0:
							host.zoom_to_screen_rect(r)
							if not mb.shift_pressed and bool(host._box_zoom_mode):
								host._set_box_zoom_mode(false)
						elif _dragged_dist < float(host.DRAG_THRESHOLD):
							_handle_left_click(mb.position)
					else:
						var was_click: bool = _dragging and _drag_btn == MOUSE_BUTTON_LEFT and _dragged_dist < float(host.DRAG_THRESHOLD)
						_dragging = false
						if was_click:
							_handle_left_click(mb.position)
				accept_event()
				return
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			var wpos := screen_to_world(mm.position)
			if host._cursor_info_lbl != null:
				host._cursor_info_lbl.text = "｜ 指针 (%.0f, %.0f) · 缩放 %.0f%% · 滚轮/Shift+框选可局部放大" % [wpos.x, wpos.y, host.cam_zoom * 100.0]
			if _box_selecting:
				_dragged_dist = _press_pos.distance_to(mm.position)
				_box_rect = Rect2(_press_pos, mm.position - _press_pos)
				queue_redraw()
				accept_event()
			elif _dragging:
				var delta_px := mm.position - _last_pos
				_last_pos = mm.position
				_dragged_dist += delta_px.length()
				var s: float = _world_scale(float(host.cam_zoom))
				host.target_center -= delta_px / maxf(0.0001, s)
				host._clamp_target_center()
				host.cam_center = host.target_center
				accept_event()
			else:
				var hit: Dictionary = _hit_test(mm.position)
				var hid := str(hit.get("id", "")) if not hit.is_empty() else ""
				if hid != host._hovered_place_id:
					host._hovered_place_id = hid
					queue_redraw()

	func _handle_left_click(pos: Vector2) -> void:
		var hit: Dictionary = _hit_test(pos)
		if not hit.is_empty():
			var pid := str(hit.get("id", ""))
			var now_ms := Time.get_ticks_msec()
			if pid == _last_click_id and (now_ms - _last_click_ms) < 420:
				host._travel_to_place(hit)
				_last_click_id = ""
				return
			_last_click_id = pid
			_last_click_ms = now_ms
			host._select_place(hit, false)
			return
		# 点在空白陆地/天空岛上 -> 弹轻量传送确认浮标
		host._set_bare_land_pin(screen_to_world(pos))

	func _hit_test(screen_pt: Vector2) -> Dictionary:
		for i in range(_visible_hits.size() - 1, -1, -1):
			var h: Dictionary = _visible_hits[i]
			var pt: Vector2 = h["pt"]
			var rad: float = float(h.get("rad", 14.0))
			if pt.distance_to(screen_pt) <= rad:
				return h["place"]
		return {}

	func _draw() -> void:
		if host == null or host.atlas == null or size.x < 10.0 or size.y < 10.0:
			return
		var atlas: RefCounted = host.atlas
		var font := ThemeDB.fallback_font
		var is_night: float = host.night_mix
		var meta: Dictionary = atlas.get("basemap_meta")

		# 1. 深海铺底（填满超出正方形底图的宽屏区域，无缝衔接外海深蓝/星夜色）
		var bg_day := Color(0.110, 0.278, 0.380, 1.0)
		var bg_night := Color(0.036, 0.062, 0.114, 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), bg_day.lerp(bg_night, is_night), true)

		# 2. 2048x2048 高清无缝晴昼 / 星夜航拍底图（平滑融合切换）
		var tl := world_to_screen(Vector2(float(meta["min_x"]), float(meta["min_z"])))
		var br := world_to_screen(Vector2(float(meta["max_x"]), float(meta["max_z"])))
		var map_rect := Rect2(tl, br - tl)
		var td: Variant = atlas.get("tex_day")
		var tn: Variant = atlas.get("tex_night")
		if td is Texture2D and is_night < 0.99:
			draw_texture_rect(td as Texture2D, map_rect, false, Color(1, 1, 1, 1.0 - is_night))
		if tn is Texture2D and is_night > 0.01:
			draw_texture_rect(tn as Texture2D, map_rect, false, Color(1, 1, 1, is_night))

		# 3. 精致鎏金海图经纬细网格
		_draw_graticule(is_night)

		# 3.5 三大海岛（云岫/萤火森屿/珊瑚岛）跨海连桥与陆地↔乐园主干道清晰矢量层
		_draw_sea_bridges_and_island_links(font, is_night)

		# 4. 天空群岛云雾浮空层 & 五路登空星轨网络
		if bool(host.layers_on.get("sky_layer", true)):
			_draw_sky_islands_layer(is_night, font)

		# 5. 选中主题漫游线（鎏金流光虚线 + 序号标牌）
		if not host._active_route_id.is_empty():
			_draw_active_route(font)

		# 5.5 真实路网任务指引鎏金折线（与 RoadGuidance 实时同步）
		_draw_guidance_route(font)

		# 6. 智能缩放分级（LOD）标点与防重叠标签
		_draw_markers_and_labels(font, is_night)

		# 7. 玩家实时朝向光锥与脉动定位环
		_draw_player_marker()

		# 8. 空白陆地选点图钉
		if host.pin_active:
			var pp := world_to_screen(Vector2(host.pin_world.x, host.pin_world.z))
			draw_circle(pp, 7.0, Color("#f4cf7a"))
			draw_arc(pp, 11.5, 0.0, TAU, 20, Color("#fff5d6"), 1.8, true)

		# 9. 右上角精致海图罗盘花 + 右下角动态比例尺
		_draw_compass_rose_and_scale(font, is_night)

		# 10. 局部框选放大预览框
		if _box_selecting:
			var br_box := _box_rect.abs()
			draw_rect(br_box, Color(0.498, 0.839, 0.761, 0.16), true)
			draw_rect(br_box, Color("#ffe18a"), false, 2.0)
			if br_box.size.x >= 18.0 and br_box.size.y >= 18.0:
				var s_cur: float = maxf(0.0001, _world_scale(float(host.cam_zoom)))
				var wm_x := br_box.size.x / s_cur
				var wm_z := br_box.size.y / s_cur
				_draw_outlined_text(font, br_box.position + Vector2(6.0, -6.0), "局部放大 %.0fm × %.0fm" % [wm_x, wm_z], 12, Color("#fff2bd"))

	func _draw_graticule(is_night: float) -> void:
		var line_col := Color(0.92, 0.82, 0.56, 0.09 if is_night > 0.5 else 0.11)
		for wx in range(-1000, 801, 200):
			var p0 := world_to_screen(Vector2(float(wx), -860.0))
			var p1 := world_to_screen(Vector2(float(wx), 900.0))
			draw_line(p0, p1, line_col, 1.0, true)
		for wz in range(-800, 901, 200):
			var p0 := world_to_screen(Vector2(-1020.0, float(wz)))
			var p1 := world_to_screen(Vector2(740.0, float(wz)))
			draw_line(p0, p1, line_col, 1.0, true)

	func _draw_sea_bridges_and_island_links(font: Font, is_night: float) -> void:
		if host == null or host.owner_layer == null or host.owner_layer.get("world") == null:
			return
		var world_node: Node = host.owner_layer.world
		var spec_v: Variant = world_node.get("spec")
		var deck_col := Color("#f0d79a") if is_night > 0.5 else Color("#ebd298")
		var rim_col := Color(0.10, 0.16, 0.25, 0.85)
		var link_col := Color("#f7c873") if is_night > 0.5 else Color("#e6b65e")

		# 1) 三大海岛全部跨海栈桥与连岛步道（读自 bay_layout.sea_walk.routes）
		if spec_v is Dictionary and (spec_v as Dictionary).has("bay_layout"):
			var bay: Dictionary = (spec_v as Dictionary)["bay_layout"]
			var sw: Dictionary = bay.get("sea_walk", {})
			for rt in sw.get("routes", []):
				if not (rt is Dictionary):
					continue
				var pts_raw: Array = (rt as Dictionary).get("points", [])
				if pts_raw.size() < 2:
					continue
				var scr := PackedVector2Array()
				for p_r in pts_raw:
					if p_r is Array and (p_r as Array).size() >= 3:
						scr.append(world_to_screen(Vector2(float(p_r[0]), float(p_r[2]))))
				if scr.size() >= 2:
					draw_polyline(scr, rim_col, 5.2, true)
					draw_polyline(scr, deck_col, 2.8, true)

		# 2) 云岫仙山跨海石桥 & 主岛 B01→海恩院五大入口干线 & 古坊市跨海双桥
		var fixed_links := [
			[Vector2(-660.0, 300.0), Vector2(-440.0, 300.0)],
			[Vector2(294.0, 252.0), Vector2(316.0, 257.0), Vector2(392.0, 258.5), Vector2(416.0, 260.0)],
			[Vector2(396.0, 120.0), Vector2(398.0, 146.0), Vector2(416.0, 152.0)],
			[Vector2(396.0, 120.0), Vector2(396.0, 24.0), Vector2(424.0, -20.0), Vector2(468.0, -26.0), Vector2(508.0, -12.0)],
			[Vector2(390.0, 357.4), Vector2(408.0, 332.0), Vector2(412.0, 372.0), Vector2(418.0, 412.0), Vector2(436.0, 396.0)],
			[Vector2(525.0, 624.0), Vector2(525.0, 668.0)],
			[Vector2(672.0, 588.0), Vector2(724.0, 594.0)],
			[Vector2(-686.0, 394.0), Vector2(-510.0, 414.0), Vector2(-306.0, 462.0), Vector2(-263.5, 502.0), Vector2(-240.5, 502.0), Vector2(-114.0, 496.0), Vector2(-99.5, 465.8), Vector2(-83.0, 472.0)],
			[Vector2(-707.0, 459.0), Vector2(-518.0, 511.0), Vector2(-290.0, 566.0), Vector2(-104.0, 560.0), Vector2(-82.0, 517.0)],
		]
		for ln in fixed_links:
			var lscr := PackedVector2Array()
			for pt in ln:
				lscr.append(world_to_screen(pt as Vector2))
			draw_polyline(lscr, rim_col, 5.4, true)
			draw_polyline(lscr, link_col, 3.0, true)

		# 3) 珊瑚岛内部木栈道
		var coral: Variant = host.owner_layer.get("coral_landscape")
		if is_instance_valid(coral) and coral.has_method("get_route_segments"):
			for seg in coral.call("get_route_segments"):
				if seg is Dictionary:
					var a3: Vector3 = seg["a"]
					var b3: Vector3 = seg["b"]
					draw_line(world_to_screen(Vector2(a3.x, a3.z)), world_to_screen(Vector2(b3.x, b3.z)), Color(0.95, 0.86, 0.65, 0.78), 1.8, true)

		# 4) 三岛与海桥清晰中文路标
		var bridge_labels := [
			[Vector2(-550.0, 290.0), "云岫跨海长桥", 12],
			[Vector2(-88.0, 385.0), "主岛↔森屿木桥", 11],
			[Vector2(62.0, 470.0), "森屿↔珊瑚岛连桥", 11],
			[Vector2(334.0, 494.0), "珊瑚岛↔海恩院栈桥", 11],
			[Vector2(354.0, 246.0), "海风直通游园大道", 11],
			[Vector2(-60.0, 520.0), "星夜萤火森屿", 13],
			[Vector2(225.0, 444.0), "星海珊瑚岛", 13],
			[Vector2(-15.5, 290.0), "灯彩百工西街", 11],
			[Vector2(42.5, 290.0), "食肆茶戏东街", 11],
		]
		for bl in bridge_labels:
			var sp := world_to_screen(bl[0] as Vector2)
			_draw_outlined_text(font, sp - Vector2(38.0, 0.0), str(bl[1]), int(bl[2]), Color("#fff1c6"))

	func _draw_sky_islands_layer(is_night: float, font: Font) -> void:
		var sky: Variant = host.owner_layer.get("sky_expansion") if host.owner_layer != null else null
		if sky == null or not is_instance_valid(sky):
			return
		var t_sec := float(Time.get_ticks_msec()) * 0.001

		# 4a. 浮空三主岛与 12 组云礁（带柔和云雾光晕与立体投影）
		for row in sky.islands:
			var center_w := Vector2(row.p.x, row.p.z)
			var is_major := str(row.id) in ["flowers", "spring", "moon"]
			var sc := world_to_screen(center_w)
			var rx: float = float(row.r.x) * _world_scale(float(host.cam_zoom))
			var rz: float = float(row.r.y) * _world_scale(float(host.cam_zoom))
			# 云雾光晕与浮空阴影
			if is_major:
				draw_circle(sc + Vector2(5.0, 9.0), maxf(rx, rz) * 1.12, Color(0.03, 0.06, 0.12, 0.28))
				draw_circle(sc, maxf(rx, rz) * 1.42, Color(0.76, 0.90, 0.98, 0.14 if is_night < 0.5 else 0.10))
				draw_circle(sc, maxf(rx, rz) * 1.18, Color(0.86, 0.95, 1.0, 0.20 if is_night < 0.5 else 0.14))
			var ring := PackedVector2Array()
			for i in range(25):
				var a := TAU * float(i) / 24.0
				ring.append(world_to_screen(Vector2(row.p.x + cos(a) * row.r.x, row.p.z + sin(a) * row.r.y)))
			var fill := Color("#8bcbb9") if is_major else Color("#95b8c2")
			if is_night > 0.5:
				fill = Color("#3d7588") if is_major else Color("#365470")
			draw_colored_polygon(ring, fill)
			draw_polyline(ring, Color("#f7e8bd") if is_major else Color(0.85, 0.92, 0.96, 0.72), 1.8 if is_major else 1.1, true)

		# 4b. 云道与天空连线
		if host.owner_layer.get("surfaces") != null:
			for row in host.owner_layer.surfaces.paths:
				if str(row.kind) != "cloud":
					continue
				var route := PackedVector2Array()
				for p in row.points:
					route.append(world_to_screen(Vector2(p.x, p.z)))
				if route.size() >= 2:
					draw_polyline(route, Color(0.76, 0.94, 0.92, 0.75), 1.8, true)

		# 4c. 3 座星光桥（未唤醒虚线 vs 已唤醒流光实线）
		var bridges: Variant = sky.get("star_bridges")
		if bridges is Array:
			for i in range((bridges as Array).size()):
				var sb: Dictionary = (bridges as Array)[i]
				var a := world_to_screen(Vector2(sb.from.x, sb.from.z))
				var b := world_to_screen(Vector2(sb.to.x, sb.to.z))
				var awakened: bool = sky.has_method("has_awakened_bridge") and bool(sky.call("has_awakened_bridge", i))
				if awakened:
					draw_line(a, b, Color(0.48, 0.97, 0.86, 0.35), 6.0, true)
					draw_line(a, b, Color("#8bfbe2"), 2.4, true)
				else:
					_draw_dashed(a, b, Color(0.55, 0.88, 0.92, 0.65), 1.8, 8.0)

		# 4d. 望月屿巡云木舟环岛轨道与实时位点
		var ferry: Variant = sky.get("ferry")
		if is_instance_valid(ferry):
			var wps: Variant = ferry.get("ferry_waypoints")
			if wps is PackedVector3Array and (wps as PackedVector3Array).size() > 2:
				var pts := wps as PackedVector3Array
				for i in range(pts.size()):
					var p0 := pts[i]
					var p1 := pts[(i + 1) % pts.size()]
					_draw_dashed(world_to_screen(Vector2(p0.x, p0.z)), world_to_screen(Vector2(p1.x, p1.z)), Color(1.0, 0.88, 0.55, 0.55), 1.4, 8.0)
			var fnode: Variant = ferry.get("ferry_node")
			if is_instance_valid(fnode) and fnode is Node3D:
				var fp := (fnode as Node3D).global_position
				var sfp := world_to_screen(Vector2(fp.x, fp.z))
				draw_circle(sfp, 4.5, Color("#ffe490"))
				draw_arc(sfp, 7.5 + sin(t_sec * 3.0) * 1.2, 0.0, TAU, 16, Color("#fff5d6"), 1.2, true)

		# 4e. 五路登空星轨航线 + 实时云鲸点
		if bool(host.layers_on.get("sky_entry", true)):
			var whale: Variant = sky.get("whale")
			var entries: Variant = sky.get("sky_entries")
			if entries is Array:
				for e in (entries as Array):
					var s_pt := world_to_screen(Vector2(e.from.x, e.from.z))
					var e_pt := world_to_screen(Vector2(e.to.x, e.to.z))
					var col: Color = e.get("color", Color("#7fd6c2"))
					var mode := str(e.get("mode", ""))
					if mode == "whale" and is_instance_valid(whale) and whale.has_method("get_route_preview_points"):
						var wpts: Variant = whale.call("get_route_preview_points")
						if wpts is PackedVector3Array and (wpts as PackedVector3Array).size() >= 2:
							var prev := s_pt
							for wp3 in (wpts as PackedVector3Array):
								var nxt := world_to_screen(Vector2(wp3.x, wp3.z))
								_draw_dashed(prev, nxt, Color(col.r, col.g, col.b, 0.82), 2.2, 9.0)
								prev = nxt
							_draw_dashed(prev, e_pt, Color(col.r, col.g, col.b, 0.82), 2.2, 9.0)
						else:
							_draw_dashed(s_pt, e_pt, col, 2.2, 9.0)
					elif mode == "glider" or mode == "water_portal":
						_draw_dashed(s_pt, e_pt, Color(col.r, col.g, col.b, 0.82), 2.2, 9.0)
					else:
						draw_line(s_pt, e_pt, Color(col.r, col.g, col.b, 0.28), 5.0, true)
						draw_line(s_pt, e_pt, col, 2.2, true)
					draw_circle(e_pt, 3.6, col)
			if is_instance_valid(whale) and whale.has_method("get_whale_position"):
				var wpos: Variant = whale.call("get_whale_position")
				if wpos is Vector3:
					var wp3 := wpos as Vector3
					var wpt := world_to_screen(Vector2(wp3.x, wp3.z))
					draw_circle(wpt, 5.2, Color("#b8e4ff"))
					draw_arc(wpt, 8.6 + sin(t_sec * 3.5) * 1.4, 0.0, TAU, 18, Color("#88b8ff"), 1.5, true)
					_draw_outlined_text(font, wpt + Vector2(10.0, 4.0), "星海云鲸", 12, Color("#d4edff"))

	func _draw_active_route(font: Font) -> void:
		var rdef: Dictionary = {}
		for r in (host.atlas.get("routes") as Array):
			if r is Dictionary and str((r as Dictionary).get("id", "")) == host._active_route_id:
				rdef = r as Dictionary
				break
		if rdef.is_empty():
			return
		var stops: Array = host.atlas.call("get_route_points", rdef)
		if stops.size() < 2:
			return
		var col: Color = rdef.get("color", Color("#f3cd7a")) as Color
		var spts := PackedVector2Array()
		for st in stops:
			var v: Vector3 = (st as Dictionary).get("pos", Vector3.ZERO) as Vector3
			spts.append(world_to_screen(Vector2(v.x, v.z)))
		# 柔和外辉光 + 流光虚线
		draw_polyline(spts, Color(col.r, col.g, col.b, 0.28), 8.5, true)
		for i in range(spts.size() - 1):
			_draw_dashed(spts[i], spts[i + 1], col, 3.0, 12.0)
		for i in range(spts.size()):
			var pt := spts[i]
			draw_circle(pt, 10.5, Color(0.08, 0.12, 0.20, 0.94))
			draw_arc(pt, 10.5, 0.0, TAU, 20, col, 2.0, true)
			draw_string(font, pt + Vector2(-4.0, 4.5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#fff7dc"))

	func _draw_markers_and_labels(font: Font, _is_night: float) -> void:
		_visible_hits.clear()
		var places: Array = host.atlas.get("places")
		var zoom: float = float(host.cam_zoom)
		var t_sec := float(Time.get_ticks_msec()) * 0.001

		# 实时同步 NPC 活跃任务状态（! / ?）
		var npc_live := {}
		if host.owner_layer != null and host.owner_layer.get("npc_story") != null and host.owner_layer.npc_story.has_method("get_map_markers"):
			var nms: Variant = host.owner_layer.npc_story.call("get_map_markers")
			if nms is Array:
				for nm in (nms as Array):
					if nm is Dictionary:
						npc_live[str((nm as Dictionary).get("id", ""))] = nm

		# 远景绘制优雅的六大板块大标题水印
		if zoom < 1.85:
			var sector_titles := [
				[Vector2(20.0, -45.0), "主岛 · 山海城镇", Color(0.98, 0.92, 0.76, 0.85)],
				[Vector2(90.0, 565.0), "近海双岛", Color(0.76, 0.96, 0.90, 0.88)],
				[Vector2(-775.0, 165.0), "云岫仙山", Color(0.78, 0.96, 0.82, 0.90)],
				[Vector2(490.0, -735.0), "天空群岛 · 星河望月屿", Color(0.78, 0.90, 1.0, 0.90)],
				[Vector2(565.0, 290.0), "海恩院 · 蔚蓝童话梦境乐园", Color(0.72, 0.96, 0.94, 0.92)],
				[Vector2(14.0, 290.0), "沧溟元宵古坊市", Color(1.0, 0.78, 0.56, 0.92)],
			]
			for st in sector_titles:
				var spt := world_to_screen(st[0] as Vector2)
				_draw_outlined_text(font, spt - Vector2(58.0, 0.0), str(st[1]), 16, st[2] as Color)

		# 收集当前可见标点并按重要性排序（低优先级先画，高优先级置顶）
		var draw_list: Array[Dictionary] = []
		for raw in places:
			var p := raw as Dictionary
			var pid := str(p.get("id", ""))
			var cat := str(p.get("category", ""))
			var tier := str(p.get("tier", "minor"))
			var is_sel: bool = (pid == str(host._selected_place_id))
			var is_hov: bool = (pid == str(host._hovered_place_id))
			var show := false
			if is_sel or is_hov:
				show = true
			elif cat == "npc":
				show = bool(host.layers_on.get("npc", true))
			elif cat == "sky_entry":
				show = bool(host.layers_on.get("sky_entry", true))
			elif cat == "sky_island":
				show = bool(host.layers_on.get("sky_layer", true))
			elif cat == "photo" or cat == "scenic_sign":
				show = bool(host.layers_on.get("photo_sign", false)) or zoom >= 2.2
			elif tier == "major":
				show = bool(host.layers_on.get("landmark", true))
			else:
				show = bool(host.layers_on.get("building", false)) or zoom >= 2.45
			if not show:
				continue
			var pos: Vector3 = p.get("pos", Vector3.ZERO) as Vector3
			var pt := world_to_screen(Vector2(pos.x, pos.z))
			if pt.x < -30.0 or pt.x > size.x + 30.0 or pt.y < -30.0 or pt.y > size.y + 30.0:
				continue
			var prio := 10
			if is_sel or is_hov:
				prio = 100
			elif cat == "npc":
				var nl: Dictionary = npc_live.get(pid, {})
				prio = 88 if bool(nl.get("is_active_quest", false)) else 64
			elif cat == "sky_island":
				prio = 78
			elif cat == "sky_entry":
				prio = 72
			elif tier == "major":
				prio = 60
			elif cat == "photo" or cat == "scenic_sign":
				prio = 40
			draw_list.append({"place": p, "pt": pt, "prio": prio, "npc_live": npc_live.get(pid, {})})

		draw_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["prio"]) < int(b["prio"])
		)

		# 1) 绘制图标本体并登记点击热区
		for item in draw_list:
			var p: Dictionary = item["place"]
			var pt: Vector2 = item["pt"]
			var cat := str(p.get("category", ""))
			var pid := str(p.get("id", ""))
			var is_sel: bool = (pid == str(host._selected_place_id))
			var is_hov: bool = (pid == str(host._hovered_place_id))
			var nl: Dictionary = item["npc_live"]
			var hit_r := 13.0

			if is_sel:
				var pulse := 1.0 + 0.20 * sin(t_sec * 5.0)
				draw_arc(pt, 16.0 * pulse, 0.0, TAU, 24, Color("#ffe696"), 2.2, true)
				draw_arc(pt, 22.0 * pulse, 0.0, TAU, 24, Color(1.0, 0.90, 0.56, 0.35), 1.4, true)
			elif is_hov:
				draw_arc(pt, 13.5, 0.0, TAU, 20, Color("#fff5d4"), 1.6, true)

			if cat == "npc":
				var col: Color = p.get("color", Color("#f2d68a")) as Color
				var is_act := bool(nl.get("is_active_quest", false))
				if is_act:
					var rc := Color("#6ef5dc") if str(nl.get("status", "")) == "?" else Color("#ffe27a")
					draw_arc(pt, 11.0 + sin(t_sec * 4.5) * 2.0, 0.0, TAU, 20, rc, 2.0, true)
				draw_circle(pt, 6.2, col)
				draw_arc(pt, 6.8, 0.0, TAU, 18, Color("#fff8e4"), 1.8, true)
				hit_r = 15.0
			elif cat == "sky_entry":
				var col: Color = p.get("color", Color("#6ce5dc")) as Color
				var dia := PackedVector2Array([
					pt + Vector2(0.0, -7.2), pt + Vector2(7.2, 0.0),
					pt + Vector2(0.0, 7.2), pt + Vector2(-7.2, 0.0),
				])
				draw_colored_polygon(dia, col)
				dia.append(dia[0])
				draw_polyline(dia, Color("#fff7dc"), 1.5, true)
				hit_r = 14.0
			elif cat == "sky_island":
				draw_circle(pt, 6.8, Color("#244c63"))
				draw_arc(pt, 7.2, 0.0, TAU, 20, Color("#ffe8a6"), 2.0, true)
				draw_circle(pt, 2.6, Color("#fff6d6"))
				hit_r = 18.0
			elif cat == "photo":
				draw_rect(Rect2(pt - Vector2(5.5, 4.2), Vector2(11.0, 8.4)), Color("#f5a687"), true)
				draw_rect(Rect2(pt - Vector2(5.5, 4.2), Vector2(11.0, 8.4)), Color("#fff5dc"), false, 1.3)
				draw_circle(pt, 2.2, Color("#1f2838"))
				hit_r = 12.0
			elif cat == "scenic_sign":
				draw_circle(pt, 4.5, Color("#ffd97c"))
				draw_arc(pt, 5.2, 0.0, TAU, 14, Color("#233148"), 1.2, true)
				hit_r = 11.0
			elif str(p.get("tier", "minor")) == "major":
				var col := Color("#f5b864") if cat == "amusement" else Color("#234f4a")
				draw_circle(pt, 7.0, col)
				draw_arc(pt, 7.4, 0.0, TAU, 20, Color("#f7e3ab"), 1.8, true)
				draw_circle(pt, 2.6, Color("#fff8e0"))
				hit_r = 15.0
			else:
				draw_circle(pt, 3.8, Color("#e8d9b8"))
				draw_arc(pt, 4.2, 0.0, TAU, 12, Color(0.14, 0.20, 0.30, 0.85), 1.1, true)
				hit_r = 10.0

			_visible_hits.append({"place": p, "pt": pt, "rad": hit_r})

		# 2) 按高到低优先级排版文字标签（严格防重叠）
		var placed_rects: Array[Rect2] = []
		for i in range(draw_list.size() - 1, -1, -1):
			var item: Dictionary = draw_list[i]
			var p: Dictionary = item["place"]
			var pt: Vector2 = item["pt"]
			var pid := str(p.get("id", ""))
			var cat := str(p.get("category", ""))
			var nl: Dictionary = item["npc_live"]
			var is_sel: bool = (pid == str(host._selected_place_id))
			var is_hov: bool = (pid == str(host._hovered_place_id))
			if not is_sel and not is_hov and int(item["prio"]) < 40 and zoom < 2.8:
				continue
			var label := str(p.get("short_label", p.get("name", "")))
			if cat == "npc":
				var sym := str(nl.get("status", ""))
				if not sym.is_empty():
					label = "%s %s" % [label, sym]
			if label.length() > 13 and not is_sel and not is_hov:
				label = label.substr(0, 12) + "…"
			var fsize := 14 if (is_sel or is_hov or cat == "sky_island") else (13 if int(item["prio"]) >= 60 else 12)
			var tsz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
			var lpos := pt + Vector2(11.0, 4.5)
			var lrect := Rect2(lpos.x - 4.0, lpos.y - tsz.y, tsz.x + 8.0, tsz.y + 4.0)
			var overlaps := false
			if not is_sel and not is_hov:
				for prev_r in placed_rects:
					if prev_r.intersects(lrect):
						overlaps = true
						break
			if overlaps:
				continue
			placed_rects.append(lrect)
			var tcol := Color("#ffe99c") if (is_sel or is_hov or bool(nl.get("is_active_quest", false))) else Color("#fff7e2")
			if cat == "sky_entry":
				tcol = Color("#b8faf2")
			elif cat == "sky_island":
				tcol = Color("#d8ecff")
			# 细柔背板胶囊让文字在明亮航拍底图上清晰锐利
			if is_sel or is_hov or int(item["prio"]) >= 60:
				draw_rect(lrect, Color(0.075, 0.112, 0.184, 0.76), true)
				if is_sel or is_hov:
					draw_rect(lrect, Color("#e7c37c"), false, 1.0)
			_draw_outlined_text(font, lpos, label, fsize, tcol)

	func _draw_player_marker() -> void:
		if host.owner_layer == null or not (host.owner_layer.get("player") is Node3D):
			return
		var p3 := (host.owner_layer.player as Node3D).global_position
		var sp := world_to_screen(Vector2(p3.x, p3.z))
		var t_sec := float(Time.get_ticks_msec()) * 0.001
		var yaw := 0.0
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var fwd := -cam.global_transform.basis.z
			yaw = atan2(fwd.x, -fwd.z)
		# 视野扇形光锥
		var cone := PackedVector2Array([sp])
		for i in range(9):
			var a := -PI * 0.5 + yaw + lerpf(-0.46, 0.46, float(i) / 8.0)
			cone.append(sp + Vector2(cos(a), sin(a)) * 34.0)
		draw_colored_polygon(cone, Color(1.0, 0.90, 0.58, 0.25))
		draw_arc(sp, 11.0 + sin(t_sec * 4.0) * 2.2, 0.0, TAU, 22, Color(1.0, 0.92, 0.65, 0.72), 1.6, true)
		var fwd2 := Vector2(0.0, -1.0).rotated(yaw)
		var side2 := Vector2(1.0, 0.0).rotated(yaw)
		var tri := PackedVector2Array([
			sp + fwd2 * 10.0,
			sp - fwd2 * 6.0 + side2 * 6.5,
			sp - fwd2 * 2.5,
			sp - fwd2 * 6.0 - side2 * 6.5,
		])
		draw_colored_polygon(tri, Color("#fff9e2"))
		tri.append(tri[0])
		draw_polyline(tri, Color("#1b263b"), 1.6, true)

	func _draw_compass_rose_and_scale(font: Font, _is_night: float) -> void:
		# 右上角鎏金海图罗盘花
		var rc := Vector2(size.x - 52.0, 56.0)
		var r := 24.0
		draw_circle(rc, r + 4.0, Color(0.075, 0.112, 0.184, 0.68))
		draw_arc(rc, r + 4.0, 0.0, TAU, 32, Color(0.906, 0.765, 0.486, 0.65), 1.3, true)
		for i in range(4):
			var a := float(i) * PI * 0.5 - PI * 0.5
			var dir := Vector2(cos(a), sin(a))
			var perp := Vector2(-dir.y, dir.x)
			var poly := PackedVector2Array([rc + dir * r, rc + perp * 4.2, rc, rc - perp * 4.2])
			draw_colored_polygon(poly, Color("#f2d085") if i == 0 else Color(0.75, 0.82, 0.90, 0.65))
		_draw_outlined_text(font, rc + Vector2(-4.5, -r - 7.0), "N", 12, Color("#ffe8a3"))

		# 动态米制比例尺（放在右下角按钮条上方）
		var px_per_m: float = _world_scale(float(host.cam_zoom))
		var meters := 400.0
		for cand in [10.0, 20.0, 50.0, 100.0, 200.0, 400.0]:
			if cand * px_per_m >= 68.0 and cand * px_per_m <= 165.0:
				meters = cand
				break
		var bar_w := meters * px_per_m
		var bx1 := size.x - 20.0
		var bx0 := bx1 - bar_w
		var by := size.y - 82.0
		draw_rect(Rect2(bx0 - 8.0, by - 22.0, bar_w + 16.0, 28.0), Color(0.075, 0.112, 0.184, 0.72), true)
		draw_line(Vector2(bx0, by), Vector2(bx1, by), Color("#f0d088"), 2.0, true)
		draw_line(Vector2(bx0, by - 5.0), Vector2(bx0, by + 2.0), Color("#f0d088"), 1.6, true)
		draw_line(Vector2(bx1, by - 5.0), Vector2(bx1, by + 2.0), Color("#f0d088"), 1.6, true)
		_draw_outlined_text(font, Vector2(bx0 + bar_w * 0.5 - 16.0, by - 6.0), "%dm" % int(meters), 12, Color("#fff5d8"))

	func _draw_outlined_text(font: Font, pos: Vector2, txt: String, fsize: int, col: Color) -> void:
		draw_string(font, pos + Vector2(1.0, 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.04, 0.06, 0.11, 0.90))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)

	func _draw_guidance_route(_font: Font) -> void:
		if host == null or host.owner_layer == null:
			return
		var rg_v: Variant = host.owner_layer.get("road_guidance")
		var has_custom: bool = rg_v != null and is_instance_valid(rg_v) and rg_v.has_method("has_custom_destination") and bool(rg_v.call("has_custom_destination"))
		var story_v: Variant = host.owner_layer.get("npc_story")
		if not has_custom and story_v != null and is_instance_valid(story_v) and story_v.has_method("is_guidance_enabled"):
			if not bool(story_v.call("is_guidance_enabled")):
				return
		if rg_v == null or not is_instance_valid(rg_v) or not rg_v.has_method("get_active_route_points"):
			return
		var pts_v: Variant = rg_v.call("get_active_route_points")
		if not (pts_v is Array):
			return
		var pts: Array = pts_v as Array
		if pts.size() >= 2:
			var scr: PackedVector2Array = PackedVector2Array()
			for item in pts:
				if item is Vector3:
					var v3: Vector3 = item as Vector3
					scr.append(world_to_screen(Vector2(v3.x, v3.z)))
			for i in range(scr.size() - 1):
				_draw_dashed(scr[i], scr[i + 1], Color(1.0, 0.85, 0.36, 0.92), 3.0, 12.0)
		if rg_v.has_method("get_active_markers"):
			var mks_v: Variant = rg_v.call("get_active_markers")
			if mks_v is Array:
				for mk_raw in (mks_v as Array):
					if not (mk_raw is Dictionary):
						continue
					var mk: Dictionary = mk_raw as Dictionary
					var mp3: Vector3 = mk.get("pos", Vector3.ZERO) as Vector3
					var mp: Vector2 = world_to_screen(Vector2(mp3.x, mp3.z))
					var kind: String = str(mk.get("kind", ""))
					if kind == "target":
						draw_arc(mp, 12.0, 0.0, TAU, 24, Color("#ffe885"), 2.4, true)
						draw_circle(mp, 5.2, Color("#ffd25a"))
					else:
						var dia := PackedVector2Array([
							mp + Vector2(0.0, -5.5), mp + Vector2(5.5, 0.0),
							mp + Vector2(0.0, 5.5), mp + Vector2(-5.5, 0.0),
						])
						draw_colored_polygon(dia, Color("#56ebd4"))

	func _draw_dashed(a: Vector2, b: Vector2, col: Color, width: float, step_px: float) -> void:
		var dist := a.distance_to(b)
		if dist < 1.0:
			return
		var dir := (b - a) / dist
		var pos := 0.0
		var on := true
		while pos < dist:
			var seg_end := minf(dist, pos + step_px * (0.62 if on else 0.42))
			if on:
				draw_line(a + dir * pos, a + dir * seg_end, col, width, true)
			pos = seg_end
			on = not on
