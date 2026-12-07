extends CanvasLayer
## 《海风星图·寻光之旅》实拍取景相册系统（CanvasLayer = 29）。
## 功能：
##   - P 键开启/切换纯净取景框，自动隐藏 story_ui 与周边提示条，呈现构图角标与机位入画提示
##   - 在机位范围内对准目标显示「已入画 · 按 P / 空格 / 左键拍照」，任意地点均支持「自由风景抓拍」
##   - 快门时隐藏取景框 UI 1 帧，等待 RenderingServer.frame_post_draw 截取真实 Viewport 画面
##   - 自动创建 user://save/renewal_v1/photos 并保存非空 .png，播放合成快门清音与柔和白闪，回传 npc_story

const PHOTOS_DIR := "user://save/renewal_v1/photos"
const COL_INDIGO := Color(0.110, 0.149, 0.231, 0.84)
const COL_GOLD := Color("#f0cf88")
const COL_CREAM := Color("#f6efe2")
const COL_MINT := Color("#83e0cb")

var owner_layer: Node
var story: Node
var story_ui: Node

var _built: bool = false
var _active: bool = false
var _capturing: bool = false
var _scan_timer: float = 0.0

var _chrome_root: Control
var _corner_bars: Array[ColorRect] = []
var _center_h: ColorRect
var _center_v: ColorRect
var _info_panel: PanelContainer
var _spot_title_lbl: Label
var _status_lbl: Label
var _bottom_hint_panel: PanelContainer
var _bottom_hint_lbl: Label
var _snap_notice_panel: PanelContainer
var _snap_notice_lbl: Label
var _flash_rect: ColorRect

var _flash_tween: Tween
var _notice_tween: Tween
var _audio_player: AudioStreamPlayer
var _shutter_wav: AudioStreamWAV

var _aligned_spot: Dictionary = {}
var _nearest_spot: Dictionary = {}
var _nearest_dist: float = INF
var _is_aligned: bool = false
var _hidden_hud_nodes: Array[CanvasItem] = []
var _hidden_canvas_layers: Array[CanvasLayer] = []


func _ready() -> void:
	self.layer = 29
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not _built:
		_build_ui()


func setup(p_owner_layer: Node, p_story: Node, p_ui: Node) -> void:
	owner_layer = p_owner_layer
	story = p_story
	story_ui = p_ui
	self.layer = 29
	if not _built:
		_build_ui()


func is_viewfinder_active() -> bool:
	return _active


func toggle_viewfinder() -> void:
	set_viewfinder_active(not _active)


func set_viewfinder_active(on: bool) -> void:
	if _capturing:
		return
	if on == _active:
		return
	if not _built:
		_build_ui()
		_build_shutter_audio()
	_active = on
	if _active:
		if story_ui != null and story_ui.has_method("set_viewfinder_hidden"):
			story_ui.call("set_viewfinder_hidden", true)
		_hide_external_banners()
		_chrome_root.visible = true
		_evaluate_alignment()
		_refresh_viewfinder_labels()
	else:
		_chrome_root.visible = false
		_restore_external_banners()
		if story_ui != null and story_ui.has_method("set_viewfinder_hidden"):
			story_ui.call("set_viewfinder_hidden", false)


func capture_now() -> Dictionary:
	if _capturing:
		return {"ok": false, "photo_id": "", "path": ""}
	if not _built:
		_build_ui()
		_build_shutter_audio()
	_capturing = true
	_evaluate_alignment()

	var photo_id: String = ""
	var spot_title: String = "自由风景抓拍"
	if _is_aligned and not _aligned_spot.is_empty():
		photo_id = str(_aligned_spot.get("id", ""))
		spot_title = str(_aligned_spot.get("title", photo_id))
	if photo_id.is_empty():
		photo_id = "free_%d_%d" % [int(Time.get_unix_time_from_system()), int(Time.get_ticks_msec() % 1000)]

	var was_chrome_visible: bool = _chrome_root.visible
	var was_story_hidden: bool = _active
	_chrome_root.visible = false
	if _flash_rect != null:
		_flash_rect.visible = false
	if not was_story_hidden and story_ui != null and story_ui.has_method("set_viewfinder_hidden"):
		story_ui.call("set_viewfinder_hidden", true)

	var tree: SceneTree = get_tree()
	if tree != null:
		await tree.process_frame
	await RenderingServer.frame_post_draw

	var vp: Viewport = get_viewport()
	var img: Image = null
	if vp != null and vp.get_texture() != null:
		img = vp.get_texture().get_image()

	var photos_abs_dir: String = ProjectSettings.globalize_path(PHOTOS_DIR)
	DirAccess.make_dir_recursive_absolute(photos_abs_dir)
	var user_path: String = "%s/%s.png" % [PHOTOS_DIR, photo_id]
	var abs_path: String = ProjectSettings.globalize_path(user_path)

	var saved_ok: bool = false
	var img_w: int = 0
	var img_h: int = 0
	if img != null and not img.is_empty():
		img_w = img.get_width()
		img_h = img.get_height()
		var err: Error = img.save_png(abs_path)
		saved_ok = (err == OK) and FileAccess.file_exists(abs_path)

	if was_chrome_visible and _active:
		_chrome_root.visible = true
	if not was_story_hidden and story_ui != null and story_ui.has_method("set_viewfinder_hidden"):
		story_ui.call("set_viewfinder_hidden", false)

	_play_shutter_sound()
	_play_flash_effect()

	var record_res: Dictionary = {}
	if saved_ok and story != null and story.has_method("record_photo_taken"):
		var raw_rec: Variant = story.call("record_photo_taken", photo_id, user_path)
		if raw_rec is Dictionary:
			record_res = raw_rec as Dictionary

	var rec_title: String = str(record_res.get("title", spot_title))
	var rec_msg: String = str(record_res.get("message", ""))
	if saved_ok:
		var banner_txt: String = rec_msg if not rec_msg.is_empty() else ("已收入《实拍相册》 · " + rec_title)
		_show_snap_notice("✓  " + banner_txt)
	else:
		_show_snap_notice("拍照保存未完成，请稍后重试")

	_evaluate_alignment()
	if _active:
		_refresh_viewfinder_labels()

	_capturing = false
	return {
		"ok": saved_ok,
		"photo_id": photo_id,
		"path": user_path,
		"abs_path": abs_path,
		"width": img_w,
		"height": img_h,
		"title": rec_title,
		"is_freestyle": not _is_aligned,
		"message": rec_msg,
	}


func _process(delta: float) -> void:
	if not _active or _capturing:
		return
	_scan_timer += delta
	if _scan_timer >= 0.10:
		_scan_timer = 0.0
		_evaluate_alignment()
		_refresh_viewfinder_labels()


func _input(event: InputEvent) -> void:
	if _capturing:
		return
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if not k.pressed or k.echo:
			return
		if _active:
			if k.keycode == KEY_ESCAPE:
				set_viewfinder_active(false)
				get_viewport().set_input_as_handled()
				return
			if k.keycode == KEY_SPACE:
				_fire_capture_async()
				get_viewport().set_input_as_handled()
				return
			if k.keycode == KEY_P:
				_evaluate_alignment()
				if _is_aligned:
					_fire_capture_async()
				else:
					set_viewfinder_active(false)
				get_viewport().set_input_as_handled()
				return
		else:
			if k.keycode == KEY_P and not _is_blocked_for_open():
				set_viewfinder_active(true)
				get_viewport().set_input_as_handled()
				return
	elif _active and event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_fire_capture_async()
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			set_viewfinder_active(false)
			get_viewport().set_input_as_handled()


func _fire_capture_async() -> void:
	capture_now()


func _is_blocked_for_open() -> bool:
	if story_ui != null and story_ui.has_method("is_blocking_input"):
		if bool(story_ui.call("is_blocking_input")):
			return true
	if owner_layer != null:
		var main_v: Variant = owner_layer.get("main")
		if main_v is Node:
			var modal_v: Variant = (main_v as Node).get("modal")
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
	return false


# ==============================================================================
# Photo Spot Alignment
# ==============================================================================

func _evaluate_alignment() -> void:
	_aligned_spot = {}
	_nearest_spot = {}
	_nearest_dist = INF
	_is_aligned = false

	var spots: Array[Dictionary] = _fetch_photo_spots()
	if spots.is_empty():
		return

	var cam: Camera3D = _get_active_camera()
	var player_pos: Vector3 = _get_player_position()
	var cam_pos: Vector3 = cam.global_position if cam != null else (player_pos + Vector3(0.0, 1.6, 0.0))
	var cam_fwd: Vector3 = (-cam.global_transform.basis.z).normalized() if cam != null else Vector3.FORWARD

	var best_aligned_dist: float = INF
	for spot in spots:
		var sp_pos: Vector3 = _parse_v3(spot.get("spot_pos", Vector3.ZERO))
		var look_t: Vector3 = _parse_v3(spot.get("look_target", sp_pos))
		var max_d: float = maxf(6.0, float(spot.get("max_dist", 26.0)))
		var fov_deg: float = clampf(float(spot.get("fov_deg", 52.0)), 18.0, 88.0)

		var dist_p: float = player_pos.distance_to(sp_pos)
		var dist_c: float = cam_pos.distance_to(sp_pos)
		var d: float = minf(dist_p, dist_c)

		if d < _nearest_dist:
			_nearest_dist = d
			_nearest_spot = spot

		if d <= max_d:
			var to_target: Vector3 = look_t - cam_pos
			var angle_ok: bool = true
			if to_target.length_squared() > 0.25:
				var dot_v: float = clampf(cam_fwd.dot(to_target.normalized()), -1.0, 1.0)
				var deg: float = rad_to_deg(acos(dot_v))
				angle_ok = deg <= fov_deg
			if angle_ok and d < best_aligned_dist:
				best_aligned_dist = d
				_aligned_spot = spot
				_is_aligned = true


func _fetch_photo_spots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if story != null and story.has_method("get_photo_spots"):
		var raw: Variant = story.call("get_photo_spots")
		if raw is Array:
			for item in (raw as Array):
				if item is Dictionary:
					out.append(item as Dictionary)
	return out


func _get_active_camera() -> Camera3D:
	var vp: Viewport = get_viewport()
	if vp != null:
		var c: Camera3D = vp.get_camera_3d()
		if c != null and is_instance_valid(c):
			return c
	if owner_layer != null:
		var c_v: Variant = owner_layer.get("cam")
		if c_v is Camera3D and is_instance_valid(c_v as Camera3D):
			return c_v as Camera3D
	return null


func _get_player_position() -> Vector3:
	if owner_layer != null:
		var p_v: Variant = owner_layer.get("player")
		if p_v is Node3D and is_instance_valid(p_v as Node3D):
			return (p_v as Node3D).global_position
	var cam: Camera3D = _get_active_camera()
	if cam != null:
		return cam.global_position
	return Vector3.ZERO


func _parse_v3(v: Variant) -> Vector3:
	if v is Vector3:
		return v as Vector3
	if v is Array and (v as Array).size() >= 3:
		var a: Array = v as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


# ==============================================================================
# External Banner Hiding (Clean Framing)
# ==============================================================================

func _hide_external_banners() -> void:
	_hidden_hud_nodes.clear()
	_hidden_canvas_layers.clear()
	if owner_layer == null:
		return
	var main_v: Variant = owner_layer.get("main")
	if not (main_v is Node):
		return
	var main_node: Node = main_v as Node
	for child in main_node.get_children():
		if child == owner_layer or child == self or child == story_ui:
			continue
		if child is CanvasLayer:
			var cl: CanvasLayer = child as CanvasLayer
			var nm: String = str(cl.name)
			if nm == "LoadingCurtain" or nm == "StoryUI" or nm == "PhotoCamera":
				continue
			if cl.visible:
				cl.visible = false
				_hidden_canvas_layers.append(cl)
		elif child is Control:
			var ctrl: Control = child as Control
			if ctrl.visible:
				ctrl.visible = false
				_hidden_hud_nodes.append(ctrl)


func _restore_external_banners() -> void:
	for cl in _hidden_canvas_layers:
		if cl != null and is_instance_valid(cl):
			cl.visible = true
	_hidden_canvas_layers.clear()
	for ci in _hidden_hud_nodes:
		if ci != null and is_instance_valid(ci):
			ci.visible = true
	_hidden_hud_nodes.clear()


# ==============================================================================
# UI & Visuals
# ==============================================================================

func _build_ui() -> void:
	if _built:
		return
	_built = true

	_chrome_root = Control.new()
	_chrome_root.name = "ViewfinderChrome"
	_chrome_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chrome_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chrome_root.visible = false
	add_child(_chrome_root)

	_build_corner_brackets()

	# Center delicate crosshair
	_center_h = ColorRect.new()
	_center_h.anchor_left = 0.5
	_center_h.anchor_right = 0.5
	_center_h.anchor_top = 0.5
	_center_h.anchor_bottom = 0.5
	_center_h.offset_left = -16.0
	_center_h.offset_right = 16.0
	_center_h.offset_top = -1.0
	_center_h.offset_bottom = 1.0
	_center_h.color = Color(0.96, 0.94, 0.88, 0.62)
	_center_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chrome_root.add_child(_center_h)

	_center_v = ColorRect.new()
	_center_v.anchor_left = 0.5
	_center_v.anchor_right = 0.5
	_center_v.anchor_top = 0.5
	_center_v.anchor_bottom = 0.5
	_center_v.offset_left = -1.0
	_center_v.offset_right = 1.0
	_center_v.offset_top = -16.0
	_center_v.offset_bottom = 16.0
	_center_v.color = Color(0.96, 0.94, 0.88, 0.62)
	_center_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chrome_root.add_child(_center_v)

	# Top info pill
	_info_panel = PanelContainer.new()
	_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.anchor_left = 0.5
	_info_panel.anchor_right = 0.5
	_info_panel.anchor_top = 0.0
	_info_panel.anchor_bottom = 0.0
	_info_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_info_panel.offset_left = -280.0
	_info_panel.offset_right = 280.0
	_info_panel.offset_top = 34.0
	_info_panel.offset_bottom = 104.0
	const UiTheme := preload("res://scripts/renewal/ui_theme.gd")
	_info_panel.add_theme_stylebox_override("panel", UiTheme.make_box(UiTheme.COL_INDIGO_GLASS, Color(0.906, 0.765, 0.486, 0.65), 12, 22, 10))
	_chrome_root.add_child(_info_panel)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 3)
	iv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.add_child(iv)

	_spot_title_lbl = Label.new()
	_spot_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spot_title_lbl.add_theme_font_size_override("font_size", 18)
	_spot_title_lbl.add_theme_color_override("font_color", COL_GOLD)
	_spot_title_lbl.text = "海风取景框"
	iv.add_child(_spot_title_lbl)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", COL_CREAM)
	_status_lbl.text = "自由风景抓拍"
	iv.add_child(_status_lbl)

	# Bottom shutter hint pill
	_bottom_hint_panel = PanelContainer.new()
	_bottom_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_hint_panel.anchor_left = 0.5
	_bottom_hint_panel.anchor_right = 0.5
	_bottom_hint_panel.anchor_top = 1.0
	_bottom_hint_panel.anchor_bottom = 1.0
	_bottom_hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bottom_hint_panel.offset_left = -260.0
	_bottom_hint_panel.offset_right = 260.0
	_bottom_hint_panel.offset_top = -76.0
	_bottom_hint_panel.offset_bottom = -38.0
	_bottom_hint_panel.add_theme_stylebox_override("panel", UiTheme.make_box(UiTheme.COL_INDIGO_GLASS, Color(0.906, 0.765, 0.486, 0.55), 10, 18, 7))
	_chrome_root.add_child(_bottom_hint_panel)

	_bottom_hint_lbl = Label.new()
	_bottom_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bottom_hint_lbl.add_theme_font_size_override("font_size", 14)
	_bottom_hint_lbl.add_theme_color_override("font_color", COL_CREAM)
	_bottom_hint_lbl.text = "空格 / 左键 快门拍照   ·   P / Esc / 右键 退出取景"
	_bottom_hint_panel.add_child(_bottom_hint_lbl)

	# Capture confirmation pill (stays visible briefly even right after capture)
	_snap_notice_panel = PanelContainer.new()
	_snap_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_snap_notice_panel.anchor_left = 0.5
	_snap_notice_panel.anchor_right = 0.5
	_snap_notice_panel.anchor_top = 1.0
	_snap_notice_panel.anchor_bottom = 1.0
	_snap_notice_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_snap_notice_panel.offset_left = -260.0
	_snap_notice_panel.offset_right = 260.0
	_snap_notice_panel.offset_top = -132.0
	_snap_notice_panel.offset_bottom = -90.0
	_snap_notice_panel.add_theme_stylebox_override("panel", _make_style(Color(0.14, 0.25, 0.23, 0.92), COL_MINT, 10, 18, 8))
	_snap_notice_panel.visible = false
	add_child(_snap_notice_panel)

	_snap_notice_lbl = Label.new()
	_snap_notice_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_snap_notice_lbl.add_theme_font_size_override("font_size", 15)
	_snap_notice_lbl.add_theme_color_override("font_color", COL_CREAM)
	_snap_notice_panel.add_child(_snap_notice_lbl)

	# Shutter flash overlay
	_flash_rect = ColorRect.new()
	_flash_rect.name = "ShutterFlash"
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.color = Color(1.0, 0.99, 0.95, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.visible = false
	add_child(_flash_rect)


func _build_corner_brackets() -> void:
	_corner_bars.clear()
	var margin: float = 52.0
	var length: float = 48.0
	var thick: float = 3.0
	var specs: Array[Dictionary] = [
		# Top-left H, V
		{"ax": 0.0, "ay": 0.0, "l": margin, "r": margin + length, "t": margin, "b": margin + thick},
		{"ax": 0.0, "ay": 0.0, "l": margin, "r": margin + thick, "t": margin, "b": margin + length},
		# Top-right H, V
		{"ax": 1.0, "ay": 0.0, "l": -(margin + length), "r": -margin, "t": margin, "b": margin + thick},
		{"ax": 1.0, "ay": 0.0, "l": -(margin + thick), "r": -margin, "t": margin, "b": margin + length},
		# Bottom-left H, V
		{"ax": 0.0, "ay": 1.0, "l": margin, "r": margin + length, "t": -(margin + thick), "b": -margin},
		{"ax": 0.0, "ay": 1.0, "l": margin, "r": margin + thick, "t": -(margin + length), "b": -margin},
		# Bottom-right H, V
		{"ax": 1.0, "ay": 1.0, "l": -(margin + length), "r": -margin, "t": -(margin + thick), "b": -margin},
		{"ax": 1.0, "ay": 1.0, "l": -(margin + thick), "r": -margin, "t": -(margin + length), "b": -margin},
	]
	for sp in specs:
		var bar := ColorRect.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_left = float(sp["ax"])
		bar.anchor_right = float(sp["ax"])
		bar.anchor_top = float(sp["ay"])
		bar.anchor_bottom = float(sp["ay"])
		bar.offset_left = float(sp["l"])
		bar.offset_right = float(sp["r"])
		bar.offset_top = float(sp["t"])
		bar.offset_bottom = float(sp["b"])
		bar.color = Color(0.96, 0.94, 0.88, 0.78)
		_chrome_root.add_child(bar)
		_corner_bars.append(bar)


func _refresh_viewfinder_labels() -> void:
	var bracket_col: Color = COL_GOLD if _is_aligned else Color(0.96, 0.94, 0.88, 0.75)
	for bar in _corner_bars:
		bar.color = bracket_col
	if _center_h != null:
		_center_h.color = bracket_col
	if _center_v != null:
		_center_v.color = bracket_col

	if _is_aligned and not _aligned_spot.is_empty():
		var nm: String = str(_aligned_spot.get("title", "风光机位"))
		var cap_tag: String = "（已收录 · 可重拍）" if bool(_aligned_spot.get("captured", false)) else "（未收录）"
		_spot_title_lbl.text = "✦  %s  ·  %.0fm  %s" % [nm, _nearest_dist, cap_tag]
		_status_lbl.text = "已入画 · 按 P / 空格 / 左键拍照"
		_status_lbl.add_theme_color_override("font_color", COL_MINT)
		_bottom_hint_lbl.text = "P / 空格 / 左键 快门实拍   ·   Esc / 右键 退出取景"
	elif not _nearest_spot.is_empty() and _nearest_dist <= 85.0:
		var nm2: String = str(_nearest_spot.get("title", "附近机位"))
		_spot_title_lbl.text = "最近机位：%s  ·  距离 %.0fm" % [nm2, _nearest_dist]
		_status_lbl.text = "自由风景抓拍 · 走近并对准景物可触发机位入画"
		_status_lbl.add_theme_color_override("font_color", COL_CREAM)
		_bottom_hint_lbl.text = "空格 / 左键 自由风景抓拍   ·   P / Esc / 右键 退出取景"
	else:
		_spot_title_lbl.text = "海风实拍取景框"
		_status_lbl.text = "自由风景抓拍"
		_status_lbl.add_theme_color_override("font_color", COL_CREAM)
		_bottom_hint_lbl.text = "空格 / 左键 自由风景抓拍   ·   P / Esc / 右键 退出取景"


func _make_style(bg: Color, border: Color, radius: int, pad_h: int, pad_v: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = float(pad_h)
	s.content_margin_right = float(pad_h)
	s.content_margin_top = float(pad_v)
	s.content_margin_bottom = float(pad_v)
	return s


func _play_flash_effect() -> void:
	if _flash_rect == null:
		return
	if _flash_tween != null and is_instance_valid(_flash_tween):
		_flash_tween.kill()
	_flash_rect.visible = true
	_flash_rect.color = Color(1.0, 0.99, 0.95, 0.72)
	if not is_inside_tree():
		_flash_rect.visible = false
		return
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, 0.28).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_callback(func() -> void:
		if _flash_rect != null:
			_flash_rect.visible = false
	)


func _show_snap_notice(msg: String) -> void:
	if _snap_notice_panel == null or _snap_notice_lbl == null:
		return
	_snap_notice_lbl.text = msg
	_snap_notice_panel.visible = true
	_snap_notice_panel.modulate.a = 0.0
	if _notice_tween != null and is_instance_valid(_notice_tween):
		_notice_tween.kill()
	if not is_inside_tree():
		_snap_notice_panel.modulate.a = 1.0
		return
	_notice_tween = create_tween()
	_notice_tween.tween_property(_snap_notice_panel, "modulate:a", 1.0, 0.14)
	_notice_tween.tween_interval(2.0)
	_notice_tween.tween_property(_snap_notice_panel, "modulate:a", 0.0, 0.35)
	_notice_tween.tween_callback(func() -> void:
		if _snap_notice_panel != null:
			_snap_notice_panel.visible = false
	)


# ==============================================================================
# Synthesized Gentle Camera Shutter + Warm Chime (AudioStreamWAV)
# ==============================================================================

func _build_shutter_audio() -> void:
	if _audio_player == null:
		_audio_player = AudioStreamPlayer.new()
		_audio_player.name = "PhotoShutterSFX"
		add_child(_audio_player)
	var rate: int = 22050
	var dur: float = 0.36
	var count: int = int(dur * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17029
	for i in range(count):
		var t: float = float(i) / float(rate)
		var sig: float = 0.0
		# Soft crisp mechanical shutter click in first 28ms
		if t < 0.028:
			var click_env: float = exp(-t * 140.0)
			sig += (rng.randf_range(-1.0, 1.0) * 0.45 + sin(TAU * 1850.0 * t) * 0.35) * click_env
		# Gentle warm two-note chime after click
		var t1: float = t - 0.022
		if t1 >= 0.0:
			var env1: float = sin(PI * minf(1.0, t1 / 0.015)) * exp(-t1 * 9.5)
			sig += sin(TAU * 880.0 * t1) * env1 * 0.28
		var t2: float = t - 0.068
		if t2 >= 0.0:
			var env2: float = sin(PI * minf(1.0, t2 / 0.018)) * exp(-t2 * 7.5)
			sig += sin(TAU * 1318.5 * t2) * env2 * 0.24
		pcm.encode_s16(i * 2, clampi(int(sig * 24000.0), -32767, 32767))
	_shutter_wav = AudioStreamWAV.new()
	_shutter_wav.mix_rate = rate
	_shutter_wav.format = AudioStreamWAV.FORMAT_16_BITS
	_shutter_wav.stereo = false
	_shutter_wav.data = pcm


func _play_shutter_sound() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _shutter_wav == null:
		_build_shutter_audio()
	if is_instance_valid(_audio_player) and _shutter_wav != null:
		_audio_player.stream = _shutter_wav
		_audio_player.volume_db = -4.0
		_audio_player.play()
