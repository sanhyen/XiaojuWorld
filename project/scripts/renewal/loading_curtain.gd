extends CanvasLayer
## Lightweight teleport loading curtain (Issue 3).
## Covers raw chunk swaps cleanly without blur shaders or blocking stalls.

var owner_layer: Node
var _backdrop: ColorRect
var _center: CenterContainer
var _panel: PanelContainer
var _title_lbl: Label
var _status_lbl: Label
var _tween: Tween
var _active: bool = false
var _opaque: bool = false


func _ready() -> void:
	if owner_layer == null:
		owner_layer = get_parent()
	self.layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func setup(p_layer: Node) -> void:
	owner_layer = p_layer
	self.layer = 95
	if _backdrop == null:
		_build_ui()


func _build_ui() -> void:
	if _backdrop != null:
		return
	_backdrop = ColorRect.new()
	_backdrop.name = "CurtainBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.055, 0.075, 0.105, 0.0)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	_center = CenterContainer.new()
	_center.name = "CurtainCenter"
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)

	const UiTheme := preload("res://scripts/renewal/ui_theme.gd")
	_panel = PanelContainer.new()
	_panel.name = "CurtainCard"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_panel(_panel, "indigo")
	_panel.modulate.a = 0.0
	_center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88, 1.0))
	vbox.add_child(_title_lbl)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.90, 0.92))
	vbox.add_child(_status_lbl)


func is_active() -> bool:
	return _active


func is_opaque() -> bool:
	return _opaque


func update_status(sub: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = sub


func raise_curtain(title: String = "", sub: String = "正在预载周边地形与道路…", instant: bool = false) -> void:
	_build_ui()
	_kill_tween()
	_active = true
	visible = true
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_title_lbl.text = ("正在前往 · " + title) if not title.is_empty() else "正在前往目的地"
	_status_lbl.text = sub
	if instant or not is_inside_tree():
		_backdrop.color.a = 0.96
		_panel.modulate.a = 1.0
		_opaque = true
		return
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_backdrop, "color:a", 0.96, 0.06)
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.06)
	await _tween.finished
	_opaque = true


func lower_curtain(duration: float = 0.12) -> void:
	if _backdrop == null:
		_active = false
		_opaque = false
		return
	_kill_tween()
	_opaque = false
	if duration <= 0.0 or not is_inside_tree():
		force_hide()
		return
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_backdrop, "color:a", 0.0, duration)
	_tween.tween_property(_panel, "modulate:a", 0.0, duration)
	await _tween.finished
	force_hide()


func force_hide() -> void:
	_kill_tween()
	_active = false
	_opaque = false
	if _backdrop != null:
		_backdrop.color.a = 0.0
		_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _panel != null:
		_panel.modulate.a = 0.0
	visible = false


func _kill_tween() -> void:
	if _tween != null and is_instance_valid(_tween):
		_tween.kill()
	_tween = null
