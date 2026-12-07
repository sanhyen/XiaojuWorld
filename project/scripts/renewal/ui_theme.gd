class_name UiTheme
extends RefCounted

const COL_INDIGO := Color(0.098, 0.137, 0.216, 0.95)
const COL_INDIGO_GLASS := Color(0.085, 0.125, 0.200, 0.88)
const COL_INDIGO_CARD := Color(0.145, 0.196, 0.298, 0.95)
const COL_INDIGO_DARK := Color(0.070, 0.102, 0.168, 0.96)
const COL_PARCHMENT := Color("#f6efe2")
const COL_PARCHMENT_ALT := Color("#efe5d3")
const COL_PARCHMENT_BORDER := Color("#d7c5a5")
const COL_GOLD := Color("#e7c37c")
const COL_GOLD_DEEP := Color("#b58438")
const COL_MINT := Color("#7fd6c2")
const COL_INK := Color("#2c2520")
const COL_INK_MUTED := Color("#65574a")
const COL_CREAM := Color("#f6efe2")
const COL_MIST := Color("#bfd0e6")
const COL_SCRIM := Color(0.045, 0.070, 0.118, 0.64)
const DOCK_SAFE_BOTTOM_PX := 136.0

const _PRIMARY_WORDS := ["继续探索", "开始探索", "确认", "应用", "保存"]
const _BUTTON_STATES := ["normal", "hover", "pressed", "disabled"]
const _BUTTON_COLORS := ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]


static func make_box(bg: Color, border: Color, radius: int = 12, pad_h: int = 14,
		pad_v: int = 8, bw: int = 1, shadow_sz: int = 6) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_corner_radius_all(radius)
	box.set_border_width_all(bw)
	box.content_margin_left = pad_h
	box.content_margin_right = pad_h
	box.content_margin_top = pad_v
	box.content_margin_bottom = pad_v
	if shadow_sz > 0:
		box.shadow_size = shadow_sz
		box.shadow_color = Color(0.02, 0.03, 0.06, 0.42)
		box.shadow_offset = Vector2(0, 2)
	return box


static func style_panel(panel: PanelContainer, variant: String = "indigo") -> void:
	panel.add_theme_stylebox_override("panel", _panel_box(variant))


static func _panel_box(variant: String) -> StyleBoxFlat:
	match variant:
		"indigo_card":
			return make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.38), 12, 14, 10)
		"indigo_dark":
			return make_box(COL_INDIGO_DARK, Color(0.498, 0.839, 0.761, 0.42), 12, 16, 10)
		"parchment":
			return make_box(COL_PARCHMENT, COL_PARCHMENT_BORDER, 12, 16, 12)
		"hud_pill":
			return make_box(COL_INDIGO_GLASS, Color(0.906, 0.765, 0.486, 0.52), 14, 14, 8)
		"toast":
			return make_box(COL_INDIGO, COL_GOLD, 12, 22, 10)
		_:
			return make_box(COL_INDIGO, Color(0.906, 0.765, 0.486, 0.78), 16, 24, 18, 2)


static func style_button(btn: Button, variant: String = "secondary") -> void:
	var backgrounds: Array[Color] = [COL_INDIGO_CARD, Color("#394a68"), COL_INDIGO_DARK]
	var borders: Array[Color] = [Color(COL_GOLD, 0.55), COL_GOLD, COL_MINT]
	var fg := COL_CREAM
	var hover_border_width := 1
	match variant:
		"primary":
			backgrounds.assign([Color("#234d49"), Color("#2e6660"), Color("#193c38")])
			borders.assign([COL_GOLD, COL_GOLD, COL_GOLD])
		"tab_active":
			backgrounds.assign([COL_GOLD, Color("#f2d598"), Color("#dcb36b")])
			borders.assign([COL_CREAM, COL_CREAM, COL_CREAM])
			fg = COL_INK
		"tab_idle":
			borders[0] = Color(COL_GOLD, 0.32)
		"gold_pill":
			backgrounds.assign([Color(0.27, 0.23, 0.16, 0.94), Color("#55462f"), Color("#382e20")])
			borders.assign([COL_GOLD, COL_GOLD, COL_GOLD])
			fg = COL_GOLD
		"parchment":
			backgrounds.assign([COL_PARCHMENT, Color("#fff9ec"), COL_PARCHMENT_ALT])
			borders.assign([COL_PARCHMENT_BORDER, COL_GOLD_DEEP, COL_GOLD_DEEP])
			fg = COL_INK
			hover_border_width = 2
	backgrounds.append(COL_PARCHMENT_ALT if fg == COL_INK else COL_INDIGO_DARK)
	borders.append(COL_PARCHMENT_BORDER if fg == COL_INK else Color(COL_GOLD, 0.22))
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_constant_override("outline_size", 0)
	for i in range(_BUTTON_STATES.size()):
		var width := hover_border_width if i == 1 else 1
		btn.add_theme_stylebox_override(_BUTTON_STATES[i], make_box(backgrounds[i], borders[i], 8, 12, 5, width, 0))
		var text_color := fg
		if i == 3:
			text_color = COL_INK_MUTED if fg == COL_INK else Color(COL_MIST, 0.68)
		btn.add_theme_color_override(_BUTTON_COLORS[i], text_color)
	btn.add_theme_color_override("font_hover_pressed_color", fg)
	btn.add_theme_stylebox_override("hover_pressed", btn.get_theme_stylebox("pressed"))


static func make_keycap_pill(key_text: String, desc_text: String = "", compact: bool = false) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5 if compact else 8)
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.add_theme_stylebox_override("panel", make_box(COL_INDIGO_DARK, COL_GOLD,
		7, 6 if compact else 10, 2 if compact else 4, 1, 0))
	row.add_child(cap)
	var key := Label.new()
	key.text = key_text
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.add_theme_color_override("font_color", COL_GOLD)
	key.add_theme_font_size_override("font_size", 12 if compact else 14)
	cap.add_child(key)
	if not desc_text.is_empty():
		var desc := Label.new()
		desc.text = desc_text
		desc.add_theme_color_override("font_color", COL_CREAM)
		desc.add_theme_font_size_override("font_size", 13 if compact else 15)
		row.add_child(desc)
	return row


static func sanitize_outdated_copy(text: String) -> String:
	return text.replace("G布置", "G 玩法导览").replace("G 布置", "G 玩法导览") \
		.replace("J玩法册", "J 星图手札").replace("J 玩法册", "J 星图手札")


static func restyle_subtree(root: Node, fix_outdated_copy: bool = true) -> void:
	if is_instance_valid(root) and not root.is_queued_for_deletion():
		_restyle_node(root, root, fix_outdated_copy)


static func _restyle_node(node: Node, root: Node, fix_copy: bool) -> void:
	if node is Label or node is Button or node is RichTextLabel:
		if fix_copy:
			var clean := sanitize_outdated_copy(node.text)
			if clean != node.text:
				node.text = clean

	if node is Button:
		if not node.has_meta("_ui_themed") or node.get_meta("_ui_theme_button_text", "") != node.text:
			var variant := "secondary"
			for word in _PRIMARY_WORDS:
				if word in node.text:
					variant = "primary"
					break
			style_button(node, variant)
			node.set_meta("_ui_theme_button_text", node.text)
			node.set_meta("_ui_themed", true)
	elif not node.has_meta("_ui_themed"):
		if node is PanelContainer or node is Panel:
			var major := node == root or node.get_parent() == root or (node as Control).size.x >= 550.0
			node.add_theme_stylebox_override("panel", _panel_box("indigo" if major else "indigo_card"))
			node.set_meta("_ui_themed", true)
		elif node is Label or node is RichTextLabel:
			var rich := node is RichTextLabel
			var size_key := "normal_font_size" if rich else "font_size"
			var color_key := "default_color" if rich else "font_color"
			var font_size: int = node.get_theme_font_size(size_key)
			var fg := COL_GOLD if font_size >= 22 else COL_CREAM
			if font_size < 15:
				fg = COL_MIST
			node.add_theme_color_override(color_key, fg)
			node.add_theme_constant_override("outline_size", 0)
			node.set_meta("_ui_themed", true)
		elif node is ColorRect and _is_scrim(node, root):
			node.color = COL_SCRIM
			node.set_meta("_ui_themed", true)

	for child in node.get_children():
		if not child.is_queued_for_deletion():
			_restyle_node(child, root, fix_copy)


static func _is_scrim(rect: ColorRect, root: Node) -> bool:
	if rect.is_inside_tree():
		var bounds := rect.get_viewport_rect().size
		if rect.size.x >= bounds.x * 0.9 and rect.size.y >= bounds.y * 0.9:
			return true
		if root is Control and (root.size.x < bounds.x * 0.9 or root.size.y < bounds.y * 0.9):
			return false
	return (rect == root or rect.get_parent() == root) \
		and rect.anchor_left <= 0.0 and rect.anchor_top <= 0.0 \
		and rect.anchor_right >= 1.0 and rect.anchor_bottom >= 1.0
