extends Node
## 山海星图与 3D 俯视回归。用独立 --probe-profile 运行；证据写入该档案的 user://。

const OUTPUT_DIR := "user://verify_v13_map"

var layer: Node
var _main: Node
var _map: CanvasLayer
var _overhead: Node
var _guide: CanvasLayer
var _atlas: RefCounted
var _checks: Dictionary = {}
var _shots: Array[String] = []
var _legacy_instances := 0
var _legacy_visible_frames := 0
var _checked_render_frames := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	_main = layer.get("main") as Node
	_map = layer.get("world_map_ui") as CanvasLayer
	_overhead = layer.get("overhead") as Node
	_guide = layer.get("gameplay_guide_ui") as CanvasLayer
	_atlas = layer.get("atlas_data") as RefCounted
	_checks["modules_ready"] = _main != null and _map != null and _overhead != null and _guide != null and _atlas != null
	_checks["rendering_ready"] = DisplayServer.get_name() != "headless"
	if not _checks["modules_ready"] or not _checks["rendering_ready"]:
		_finish()
		return

	get_tree().node_added.connect(_watch_legacy_instance)
	RenderingServer.frame_post_draw.connect(_watch_render_frame)
	await _main.call("start_game", false)
	await get_tree().create_timer(2.2).timeout
	await _verify_switches()
	await _verify_stock_entry()
	await _verify_map_features()
	_checks["stock_map_never_opened"] = _legacy_visible_frames == 0 and _checked_render_frames > 0
	_checks["all_screenshots_saved"] = _shots.size() == 6
	_finish()


func _verify_switches() -> void:
	var original_mouse := Input.mouse_mode
	var original_camera := get_viewport().get_camera_3d()
	var player := layer.get("player") as CharacterBody3D
	var original_player_process := player.is_processing()
	var original_player_physics := player.is_physics_processing()
	var original_program_driven := bool(player.get("program_driven"))
	await _key(KEY_M)
	_checks["m_opens_atlas"] = bool(_map.call("is_open"))
	await _key(KEY_V)
	_checks["atlas_v_opens_overhead"] = not bool(_map.call("is_open")) and bool(_overhead.get("enabled"))
	_checks["overhead_takes_camera_and_mouse"] = get_viewport().get_camera_3d() == _overhead.get("cam") and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	var toolbar := _overhead.find_child("OverheadToolbar", true, false) as Control
	var hints := _overhead.find_child("OverheadHints", true, false) as Control
	_checks["overhead_has_toolbar_and_hints"] = toolbar != null and toolbar.is_visible_in_tree() and hints != null and hints.is_visible_in_tree()
	await _verify_overhead_toolbar(toolbar, player)
	await _verify_overhead_pointer()
	await _snap("01_overhead.png")
	await _key(KEY_M)
	_checks["overhead_m_returns_atlas"] = bool(_map.call("is_open")) and not bool(_overhead.get("enabled"))
	await _click(_button_by_text(_map, "3D俯视"))
	_checks["atlas_button_opens_overhead"] = bool(_overhead.get("enabled")) and not bool(_map.call("is_open"))
	var return_button := _overhead.find_child("ReturnToAtlas", true, false) as Button
	await _click(return_button)
	_checks["overhead_button_returns_atlas"] = return_button != null and bool(_map.call("is_open")) and not bool(_overhead.get("enabled"))
	await _key(KEY_M)
	await _key(KEY_V)
	_checks["gameplay_v_opens_overhead"] = bool(_overhead.get("enabled"))
	await _key(KEY_V)
	_checks["v_closes_overhead"] = not bool(_overhead.get("enabled"))
	await _key(KEY_V)
	await _key(KEY_ESCAPE)
	_checks["escape_closes_overhead"] = not bool(_overhead.get("enabled")) and not _visible(_main.get("menu") as Control)
	_checks["mouse_mode_restored"] = Input.mouse_mode == original_mouse
	_checks["camera_restored"] = get_viewport().get_camera_3d() == original_camera
	_checks["player_controls_restored"] = player.is_processing() == original_player_process \
		and player.is_physics_processing() == original_player_physics and bool(player.get("program_driven")) == original_program_driven
	_checks["control_modes"] = {"mouse_before": original_mouse, "mouse_after": Input.mouse_mode,
		"camera_before": str(original_camera), "camera_after": str(get_viewport().get_camera_3d()),
		"process_before": original_player_process, "process_after": player.is_processing(),
		"physics_before": original_player_physics, "physics_after": player.is_physics_processing(),
		"program_driven_before": original_program_driven, "program_driven_after": bool(player.get("program_driven"))}
	await _key(KEY_G)
	var was_guide_open := bool(_guide.call("is_open"))
	await _key(KEY_M)
	_checks["guide_m_opens_atlas"] = was_guide_open and not bool(_guide.call("is_open")) and bool(_map.call("is_open"))
	await _key(KEY_M)


func _verify_overhead_toolbar(toolbar: Control, player: CharacterBody3D) -> void:
	var sector_checks := true
	for sector in ["mainland", "twin_islands", "sky_islands", "fairy_mountain"]:
		var info: Dictionary = _atlas.call("get_sector_def", sector)
		var button := _button_by_text(toolbar, str(info.get("short_name")))
		await _click(button)
		var actual: Vector3 = _overhead.get("_target")
		var expected: Vector2 = info.get("center", Vector2.ZERO)
		sector_checks = sector_checks and _visible(button) and Vector2(actual.x, actual.z).distance_to(expected) < 2.0
	_checks["overhead_sector_buttons_pan"] = sector_checks
	var original_height := float(_overhead.get("_height"))
	await _click(_button_by_text(toolbar, "+"))
	var height_decreased := float(_overhead.get("_height")) < original_height
	await _click(_button_by_text(toolbar, "−"))
	_checks["overhead_height_buttons_zoom"] = height_decreased and is_equal_approx(float(_overhead.get("_height")), original_height)
	await _click(_button_by_text(toolbar, "定位当前位置"))
	var center: Vector3 = _overhead.get("_target")
	_checks["overhead_locates_player"] = center.distance_to(player.global_position) < 2.0


func _verify_overhead_pointer() -> void:
	var point := get_viewport().get_visible_rect().get_center()
	var original_height := float(_overhead.get("_height"))
	await _mouse_button(point, MOUSE_BUTTON_WHEEL_UP, true)
	var zoomed := float(_overhead.get("_height")) < original_height
	await _mouse_button(point, MOUSE_BUTTON_WHEEL_DOWN, true)
	_checks["overhead_wheel_zooms"] = zoomed and is_equal_approx(float(_overhead.get("_height")), original_height)
	var before: Vector3 = _overhead.get("_target")
	await _mouse_button(point, MOUSE_BUTTON_RIGHT, true)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(64, 32)
	motion.position = point + motion.relative
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	get_viewport().push_input(motion, true)
	await _mouse_button(motion.position, MOUSE_BUTTON_RIGHT, false)
	var after: Vector3 = _overhead.get("_target")
	_checks["overhead_right_drag_pans"] = before.distance_to(after) > 1.0
	_overhead.call("_focus_player")


func _verify_stock_entry() -> void:
	var instances_before := _legacy_instances
	await _key(KEY_ESCAPE)
	var modal := _main.get("modal") as Control
	var menu := _main.get("menu") as Control
	var host := menu if _visible(menu) else modal
	var menu_open := _visible(host)
	await _key(KEY_M)
	_checks["m_in_stock_menu_does_not_open_stock_map"] = menu_open and _visible(host) \
		and _legacy_instances == instances_before and not bool(_map.call("is_open"))
	var map_button := _button_by_text(host, "地图")
	if _visible(map_button) and not map_button.disabled:
		await _click(map_button)
		_checks["stock_entry_path"] = map_button.text if is_instance_valid(map_button) else "Esc 菜单地图按钮"
	else:
		await _key(KEY_ESCAPE)
		_main.call("show_map")
		_checks["stock_entry_path"] = "main.show_map"
	await _wait_render_frames(8)
	_checks["stock_entry_exercised"] = _legacy_instances > instances_before
	_checks["stock_entry_redirects_to_atlas"] = bool(_map.call("is_open")) and not _visible(_main.get("modal") as Control)
	await _snap("02_stock_redirect_to_atlas.png")


func _verify_map_features() -> void:
	var search := _map.get("_search_edit") as LineEdit
	search.grab_focus()
	await _key(KEY_M, "m".unicode_at(0))
	_checks["m_remains_text_in_search"] = search.has_focus() and search.text.contains("m") and bool(_map.call("is_open"))
	search.text = "花霞"
	search.text_changed.emit(search.text)
	await _wait_render_frames(3)
	var sidebar := _map.get("_sidebar_box") as Control
	var place_button := _button_by_text(sidebar, "花霞城郭主楼")
	_checks["search_lists_place"] = _visible(place_button)
	await _click(place_button)
	var detail := _map.get("_detail_panel") as Control
	_checks["place_detail_opens"] = _visible(detail) and str(_map.get("_selected_place_id")) == "CASTLE_MAIN"
	var was_saved := bool(_atlas.call("is_favorite", "CASTLE_MAIN"))
	await _click(_button_by_text(detail, "收藏"))
	_checks["favorite_toggles_from_detail"] = bool(_atlas.call("is_favorite", "CASTLE_MAIN")) != was_saved
	if _checks["favorite_toggles_from_detail"] and was_saved:
		await _click(_button_by_text(detail, "收藏"))
	await _click(_button_by_text(detail, "室内楼层图"))
	var blueprint := _map.get("_blueprint_modal") as Control
	_checks["floor_blueprint_opens"] = _visible(blueprint)
	var floor_tabs := blueprint.get("_floor_btns_box") as HBoxContainer
	var second_floor := floor_tabs.get_child(1) as Button if floor_tabs.get_child_count() > 1 else null
	await _click(second_floor)
	_checks["floor_blueprint_switches"] = _visible(blueprint) and int(blueprint.get("_active_floor_idx")) == 1
	await _snap("03_castle_blueprint.png")
	await _key(KEY_ESCAPE)
	_checks["escape_returns_to_atlas"] = not _visible(blueprint) and bool(_map.call("is_open"))

	search.text = ""
	search.text_changed.emit("")
	search.release_focus()
	var landmark_btn := _button_by_text(_map, "核心地标")
	var old_landmark := bool(_map.get("layers_on").get("landmark"))
	await _click(landmark_btn)
	_checks["atlas_layer_changes"] = bool(_map.get("layers_on").get("landmark")) != old_landmark
	await _click(landmark_btn)
	var routes: Dictionary = _map.get("_route_btns")
	var route_button := routes.get("route_fairy_ascent", {}).get("btn") as Button
	await _click(route_button)
	_checks["route_ribbon_changes"] = str(_map.get("_active_route_id")) == "route_fairy_ascent"
	var prefs: Dictionary = _atlas.get("prefs")
	var theme_btn := _map.get("_theme_btn") as Button
	prefs["theme_mode"] = "auto"
	await _click(theme_btn)
	await get_tree().create_timer(0.8).timeout
	_checks["day_theme_works"] = str(prefs.get("theme_mode")) == "day" and _atlas.get("tex_day") is Texture2D and float(_map.get("night_mix")) < 0.1
	await _snap("04_atlas_day_route.png")
	await _click(theme_btn)
	await get_tree().create_timer(0.8).timeout
	_checks["night_theme_works"] = str(prefs.get("theme_mode")) == "night" and _atlas.get("tex_night") is Texture2D and float(_map.get("night_mix")) > 0.9
	await _snap("05_atlas_night.png")
	await _click(_button_by_text(detail, "安全传送"))
	await get_tree().create_timer(3.0).timeout
	var dock_tabs: Dictionary = _map.get("_sidebar_tab_btns")
	_map.call("open_map")
	await _wait_render_frames(5)
	var sidebar_toggle := _map.get("_sidebar_toggle_btn") as Button
	if bool(_map.get("_sidebar_collapsed")):
		await _click(sidebar_toggle)
	await _click(dock_tabs.get("favs") as Button)
	var recents: Array = prefs.get("recents", [])
	_checks["recents_from_atlas_travel"] = not recents.is_empty() and str(recents.front()) == "CASTLE_MAIN" \
		and str(_map.get("_sidebar_mode")) == "favs" and _visible(_button_by_text(sidebar, "花霞城郭主楼"))
	await _snap("06_atlas_favorites_recents.png")


func _watch_legacy_instance(node: Node) -> void:
	if node.name == &"VisitorMap106":
		_legacy_instances += 1


func _watch_render_frame() -> void:
	_checked_render_frames += 1
	var modal := _main.get("modal") as Control
	if modal != null and _visible(modal.find_child("VisitorMap106", true, false) as Control):
		_legacy_visible_frames += 1


func _visible(control: Control) -> bool:
	return is_instance_valid(control) and control.is_visible_in_tree()


func _button_by_text(root: Node, text: String) -> Button:
	if not is_instance_valid(root):
		return null
	for node in root.find_children("*", "Button", true, false):
		var button := node as Button
		if button.is_visible_in_tree() and button.text.contains(text):
			return button
	return null


func _key(code: Key, unicode: int = 0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode if down else 0
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	await _wait_render_frames(3)


func _click(button: Button) -> void:
	if not _visible(button):
		return
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion, true)
	for down: bool in [true, false]:
		await _mouse_button(point, MOUSE_BUTTON_LEFT, down)
	await _wait_render_frames(3)


func _mouse_button(point: Vector2, index: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.position = point
	event.global_position = point
	event.pressed = down
	event.button_mask = 1 << (index - 1) if down else 0
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _wait_render_frames(count: int) -> void:
	for i in range(count):
		await RenderingServer.frame_post_draw


func _snap(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OUTPUT_DIR.path_join(filename)
	var image := get_viewport().get_texture().get_image()
	if image.save_png(path) == OK:
		_shots.append(filename)


func _finish() -> void:
	var passed := true
	for result in _checks.values():
		if result is bool and not result:
			passed = false
	var report := {
		"pass": passed,
		"checks": _checks,
		"legacy_instances_seen": _legacy_instances,
		"legacy_visible_frames": _legacy_visible_frames,
		"checked_render_frames": _checked_render_frames,
		"screenshots": _shots,
	}
	var out := FileAccess.open(OUTPUT_DIR.path_join("result.json"), FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(report, "\t"))
		out.close()
	print("VERIFY_V13_MAP ", JSON.stringify(report))
	get_tree().quit(0 if passed and out != null else 1)
