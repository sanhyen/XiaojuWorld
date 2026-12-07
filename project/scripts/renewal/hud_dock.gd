extends CanvasLayer

const UiTheme := preload("res://scripts/renewal/ui_theme.gd")
const DOCK_SAFE_BOTTOM_PX := UiTheme.DOCK_SAFE_BOTTOM_PX
const _LEGACY_NAMES := [&"BayMiniMap", &"CreativeQuickbar", &"GondolaStatus110", &"ScenicRegionArrival130"]
const _KEYCAPS := [
	["M", "地图"], ["G", "玩法"], ["J", "手札"], ["P", "拍照"],
	["E", "互动"], ["H", "隐HUD"], ["Esc", "菜单"],
]

var _owner_layer: Node
var _root: Control
var _dock_panel: PanelContainer
var _landmark_panel: PanelContainer
var _landmark_title: Label
var _landmark_subtitle: Label
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_subtitle: Label
var _banner_tween: Tween
var _slot_panels: Array[PanelContainer] = []
var _slot_labels: Array[Label] = []
var _slot_names: PackedStringArray = []
var _selected_slot := 0
var _legacy_quickbar := ""
var _legacy_discovery := ""
var _legacy_prompt := ""
var _prompt_override: Variant = null
var _user_hidden := false
var _external_modal := false
var _hud_layers: Array[CanvasLayer] = []
var _hidden_layers: Array[CanvasLayer] = []
var _style_hosts: Array[Control] = []
var _style_poll := 0.0
var _slot_styles: Array[StyleBoxFlat] = []


func _init() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100


func _ready() -> void:
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_sync_visibility()


func _exit_tree() -> void:
	_restore_registered_layers()


func setup(p_owner_layer: Node) -> void:
	_owner_layer = p_owner_layer
	if is_node_ready():
		_refresh_stock_modals(0.0)
		_sync_stock_hud()
		_sync_visibility()


func set_hud_user_hidden(hidden: bool) -> void:
	_user_hidden = hidden
	_sync_visibility()


func is_hud_user_hidden() -> bool:
	return _user_hidden


func toggle_hud_user_hidden() -> bool:
	set_hud_user_hidden(not _user_hidden)
	return _user_hidden


func set_interaction_prompt(text: String) -> void:
	_prompt_override = text
	_set_prompt(text)


func show_discovery_banner(title: String, subtitle: String = "") -> void:
	if not is_instance_valid(_banner_panel):
		return
	if is_instance_valid(_banner_tween):
		_banner_tween.kill()
	_banner_title.text = UiTheme.sanitize_outdated_copy(title)
	_banner_subtitle.text = UiTheme.sanitize_outdated_copy(subtitle)
	_banner_subtitle.visible = not subtitle.is_empty()
	_banner_panel.modulate.a = 0.0
	_banner_panel.show()
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_panel, "modulate:a", 1.0, 0.18)
	_banner_tween.tween_interval(2.8)
	_banner_tween.tween_property(_banner_panel, "modulate:a", 0.0, 0.22)
	_banner_tween.tween_callback(_banner_panel.hide)


func register_hud_layer(node: CanvasLayer) -> void:
	if is_instance_valid(node) and node != self and node not in _hud_layers:
		_hud_layers.append(node)
		_sync_visibility()


func hide_for_modal(active: bool) -> void:
	_external_modal = active
	_sync_visibility()


func _process(delta: float) -> void:
	_refresh_stock_modals(delta)
	_sync_stock_hud()
	_sync_visibility()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or _gameplay_blocked():
		return
	var key: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	if key == KEY_H:
		toggle_hud_user_hidden()
		get_viewport().set_input_as_handled()
	elif key >= KEY_1 and key <= KEY_8:
		_selected_slot = key - KEY_1
		_refresh_slots()


func _main() -> Node:
	return _owner_layer.get("main") as Node if is_instance_valid(_owner_layer) else null


func _control_is_visible(value: Variant) -> bool:
	return is_instance_valid(value) and value is CanvasItem and value.is_visible_in_tree()


func _module_is_active(property: StringName, method: StringName) -> bool:
	var module: Variant = _owner_layer.get(property)
	return is_instance_valid(module) and module.has_method(method) and bool(module.call(method))


func _gameplay_blocked() -> bool:
	var main := _main()
	if not is_instance_valid(main) or not bool(main.get("active_game")) or _external_modal:
		return true
	if _control_is_visible(main.get("menu")) or _control_is_visible(main.get("modal")):
		return true
	var overhead: Variant = _owner_layer.get("overhead")
	var hp: Variant = _owner_layer.get("haien_park")
	var hp_palace: Variant = hp.get("palace") if is_instance_valid(hp) else null
	var ab: Variant = _owner_layer.get("ancient_bazaar")
	return (is_instance_valid(overhead) and bool(overhead.get("enabled"))) \
		or (is_instance_valid(hp_palace) and hp_palace.has_method("is_modal_open") and bool(hp_palace.call("is_modal_open"))) \
		or (is_instance_valid(ab) and ab.has_method("is_modal_open") and bool(ab.call("is_modal_open"))) \
		or _module_is_active(&"photo_camera", &"is_viewfinder_active") \
		or _module_is_active(&"story_ui", &"is_blocking_input") \
		or _module_is_active(&"world_map_ui", &"is_open") \
		or _module_is_active(&"gameplay_guide_ui", &"is_open")


func _sync_visibility() -> void:
	if not is_instance_valid(_root):
		return
	var suppressed := _user_hidden or _gameplay_blocked()
	_root.visible = not suppressed
	if suppressed:
		for hud_layer in _hud_layers:
			if is_instance_valid(hud_layer) and hud_layer.visible:
				if hud_layer not in _hidden_layers:
					_hidden_layers.append(hud_layer)
				hud_layer.hide()
	else:
		_restore_registered_layers()


func _restore_registered_layers() -> void:
	for hud_layer in _hidden_layers:
		if is_instance_valid(hud_layer):
			hud_layer.show()
	_hidden_layers.clear()


func _refresh_stock_modals(delta: float) -> void:
	var main := _main()
	var hosts: Array[Control] = []
	if is_instance_valid(main):
		for property in [&"modal", &"menu"]:
			var host := main.get(property) as Control
			if is_instance_valid(host) and host not in hosts:
				hosts.append(host)
	if hosts != _style_hosts:
		for old_host in _style_hosts:
			if is_instance_valid(old_host):
				old_host.child_entered_tree.disconnect(_on_stock_child_entered)
				old_host.visibility_changed.disconnect(_restyle_visible_hosts)
		_style_hosts = hosts
		for host in _style_hosts:
			host.child_entered_tree.connect(_on_stock_child_entered)
			host.visibility_changed.connect(_restyle_visible_hosts)
		_restyle_visible_hosts()
	_style_poll -= delta
	if _style_poll <= 0.0:
		_style_poll = 0.08
		_restyle_visible_hosts()


func _on_stock_child_entered(_child: Node) -> void:
	_redirect_stock_map.call_deferred()
	# 新子树的容器尺寸、文案和主题覆盖可能要到 _ready 结束才完整。
	_restyle_visible_hosts.call_deferred()


func _redirect_stock_map() -> void:
	if is_instance_valid(_owner_layer) and is_instance_valid(_owner_layer.world_map_ui):
		_owner_layer.world_map_ui.redirect_stock_map()


func _restyle_visible_hosts() -> void:
	_redirect_stock_map()
	for host in _style_hosts:
		if _control_is_visible(host):
			UiTheme.restyle_subtree(host)


func _sync_stock_hud() -> void:
	var main := _main()
	if not is_instance_valid(main):
		return
	var hud := main.get("hud") as Control
	if not is_instance_valid(hud):
		return
	# 原版匿名节点的 @Label@ 序号会随场景加载顺序变化。
	var landmark := _label_text(main.get("zone_label"))
	var prompt := _label_text(main.get("prompt"))
	var discovery := ""
	var gondola := ""
	for child in hud.get_children():
		if not child is Control or (not child is Label and child.name not in _LEGACY_NAMES):
			continue
		var copy := _label_text(child)
		match String(child.name):
			"CreativeQuickbar":
				if copy != _legacy_quickbar:
					_legacy_quickbar = copy
					_sync_quickbar_slots(copy)
			"GondolaStatus110":
				gondola = copy
			"ScenicRegionArrival130":
				if landmark.is_empty():
					landmark = copy
		if copy.begins_with("发现新区域"):
			discovery = copy
		child.hide()
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if child.modulate.a != 0.0:
			child.modulate.a = 0.0

	if discovery != _legacy_discovery:
		_legacy_discovery = discovery
		if not discovery.is_empty():
			show_discovery_banner(discovery)
	var legacy_prompt := prompt if not prompt.is_empty() else gondola
	if legacy_prompt != _legacy_prompt:
		_legacy_prompt = legacy_prompt
		if _prompt_override == "":
			_prompt_override = null
	if _prompt_override == null:
		_set_prompt(_legacy_prompt)
	_sync_landmark(landmark)


func _label_text(node: Variant) -> String:
	return node.text.strip_edges() if is_instance_valid(node) and node is Label else ""


func _sync_landmark(legacy: String) -> void:
	var lines := legacy.split("\n", false, 1)
	var title := lines[0] if not lines.is_empty() else ""
	var subtitle := lines[1] if lines.size() > 1 else ""
	var atlas: Variant = _owner_layer.get("atlas_data")
	var player := _owner_layer.get("player") as Node3D
	if is_instance_valid(atlas) and is_instance_valid(player) and player.is_inside_tree() \
			and atlas.has_method("get_current_region_label"):
		var region := String(atlas.call("get_current_region_label", player.global_position))
		var region_lines := region.split(" · ", false, 1)
		if not region_lines.is_empty():
			if title != region_lines[0]:
				subtitle = ""
			title = region_lines[0]
			if region_lines.size() > 1:
				subtitle = region_lines[1]
	if not title.is_empty():
		_landmark_title.text = "✦ " + UiTheme.sanitize_outdated_copy(title)
	_landmark_subtitle.text = UiTheme.sanitize_outdated_copy(subtitle)
	_landmark_subtitle.visible = not subtitle.is_empty()
	_landmark_panel.visible = not title.is_empty()


func _sync_quickbar_slots(copy: String) -> void:
	_slot_names.fill("")
	for segment in copy.split("·", false):
		var entry := segment.strip_edges()
		# 第一段包含原版快捷提示，且 1 号槽跟在这些前缀之后。
		if not entry.is_empty() and not entry[0].is_valid_int():
			var start := entry.find("1 ")
			if start < 0:
				continue
			entry = entry.substr(start)
		if entry.length() < 2 or not entry[0].is_valid_int() or entry[1] != " ":
			continue
		var slot := int(entry[0]) - 1
		if slot >= 0 and slot < _slot_names.size():
			var item := entry.substr(2).strip_edges()
			if item != "空位":
				_slot_names[slot] = UiTheme.sanitize_outdated_copy(item)
	_refresh_slots()


func _refresh_slots() -> void:
	for i in range(_slot_labels.size()):
		var item := _slot_names[i]
		var selected := i == _selected_slot
		var style_index := 2 if selected else (0 if item.is_empty() else 1)
		var label := _slot_labels[i]
		_slot_panels[i].add_theme_stylebox_override("panel", _slot_styles[style_index])
		label.add_theme_color_override("font_color", UiTheme.COL_INK if selected else (
			UiTheme.COL_MIST if item.is_empty() else UiTheme.COL_CREAM))
		if item.length() > 8:
			item = item.left(7) + "…"
		label.text = str(i + 1) if item.is_empty() else "%d %s" % [i + 1, item]


func _set_prompt(text: String) -> void:
	if is_instance_valid(_prompt_panel):
		var copy := UiTheme.sanitize_outdated_copy(text)
		if _prompt_label.text != copy:
			_prompt_label.text = copy
			var font := _prompt_label.get_theme_font("font")
			var font_size := _prompt_label.get_theme_font_size("font_size")
			var width := 0.0
			for line_text in copy.split("\n"):
				width = maxf(width, font.get_string_size(line_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
			_prompt_label.custom_minimum_size.x = minf(ceilf(width) + 2.0, 580.0)
		_prompt_panel.visible = not copy.is_empty()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_landmark_panel = _make_panel("LandmarkPlate", "hud_pill")
	_landmark_panel.position = Vector2(20, 16)
	var landmark_lines := _columns(_landmark_panel)
	_landmark_title = _label(landmark_lines, 16, UiTheme.COL_GOLD)
	_landmark_subtitle = _label(landmark_lines, 12, UiTheme.COL_MIST)
	_landmark_panel.hide()

	_banner_panel = _make_panel("DiscoveryBanner", "toast")
	var banner_lines := _columns(_banner_panel)
	_banner_title = _label(banner_lines, 18, UiTheme.COL_GOLD, true)
	_banner_subtitle = _label(banner_lines, 13, UiTheme.COL_MIST, true)
	_banner_panel.hide()

	_dock_panel = _make_panel("DockPanel", "indigo")
	_dock_panel.custom_minimum_size.y = 98
	var dock_rows := _columns(_dock_panel)
	dock_rows.add_theme_constant_override("separation", 6)
	dock_rows.alignment = BoxContainer.ALIGNMENT_CENTER
	var slots := _row(dock_rows, 5)
	_slot_styles.assign([
		UiTheme.make_box(UiTheme.COL_INDIGO_DARK, Color(UiTheme.COL_GOLD, 0.26), 9, 8, 3, 1, 0),
		UiTheme.make_box(UiTheme.COL_INDIGO_CARD, UiTheme.COL_GOLD, 9, 8, 3, 1, 0),
		UiTheme.make_box(UiTheme.COL_GOLD, UiTheme.COL_CREAM, 9, 8, 3, 1, 0),
	])
	_slot_names.resize(8)
	for i in range(8):
		var slot := PanelContainer.new()
		slot.name = "Slot%d" % (i + 1)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slots.add_child(slot)
		_slot_panels.append(slot)
		_slot_labels.append(_label(slot, 13, UiTheme.COL_CREAM, true))
	_refresh_slots()

	var keys := _row(dock_rows, 12)
	for entry in _KEYCAPS:
		keys.add_child(UiTheme.make_keycap_pill(entry[0], entry[1], true))

	_prompt_panel = _make_panel("InteractionPrompt", "hud_pill")
	_prompt_label = _label(_prompt_panel, 15, UiTheme.COL_CREAM, true)
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt_panel.hide()


func _make_panel(node_name: String, variant: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_panel(panel, variant)
	_root.add_child(panel)
	panel.minimum_size_changed.connect(_layout)
	return panel


func _columns(parent: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	return box


func _row(parent: Control, spacing: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", spacing)
	parent.add_child(box)
	return box


func _label(parent: Control, font_size: int, color: Color, centered := false) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if centered:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


func _layout() -> void:
	if not is_instance_valid(_prompt_panel):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	_landmark_panel.reset_size()
	_place_centered(_banner_panel, viewport_size, 18.0, false)
	_place_centered(_dock_panel, viewport_size, 14.0, true)
	_place_centered(_prompt_panel, viewport_size, DOCK_SAFE_BOTTOM_PX + 12.0, true)


func _place_centered(panel: PanelContainer, viewport_size: Vector2, offset: float, from_bottom: bool) -> void:
	panel.reset_size()
	panel.position.x = (viewport_size.x - panel.size.x) * 0.5
	panel.position.y = viewport_size.y - offset - panel.size.y if from_bottom else offset
