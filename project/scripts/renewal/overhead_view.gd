extends Node
## 全局俯视（V 键）
##
## 需求：不只是一张固定全图，而是「在任意地点打开，就能看任意地方的俯视图」。
## 所以这里是一个真正可移动的俯视相机：平移、缩放都跟随地图实时渲染，不是贴图。
##
## 操作：
##   V            打开 / 关闭
##   W A S D      平移（按当前视高等比缩放速度）
##   方向键        同上
##   鼠标右键拖动   平移
##   滚轮          缩放（视高 60 ~ 620 m）
##   左键点击      把玩家传送过去（等价于原版地图的点击跳转）
##   Esc          关闭
##
## M 与「返回山海星图」共用新版星图入口。

const UiTheme := preload("res://scripts/renewal/ui_theme.gd")
const MIN_H := 60.0
const MAX_H := 620.0
const START_H := 220.0
const ZOOM_STEP := 0.86
## 相机前倾比例：0 = 纯垂直俯视（看不出建筑高度），0.35 约等于俯角 71°
const TILT := 0.35

var layer: Node
var main: Node
var player: CharacterBody3D
var enabled := false

var cam: Camera3D
var _ui: CanvasLayer
var _panel: PanelContainer
var _hint_panel: PanelContainer
var _label: Label
var _height_label: Label
var _height := START_H
var _target := Vector3.ZERO
var _saved_cam: Camera3D
var _saved_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _saved_player_process := false
var _saved_player_physics := false
var _owns_player_lock := false
var _dragging := false
var _built := false
var _say_timer := 0.0
var _auto_open := false

func setup(p_layer: Node) -> void:
	layer = p_layer
	main = layer.main
	player = layer.player
	_auto_open = OS.get_cmdline_user_args().has("--overhead=open")
	set_process(true)

func _build() -> void:
	if _built:
		return
	_built = true
	cam = Camera3D.new()
	cam.name = "OverheadCamera"
	cam.fov = 55.0
	cam.near = 1.0
	cam.far = 4000.0
	add_child(cam)

	_ui = CanvasLayer.new()
	_ui.name = "OverheadUI"
	_ui.layer = 40
	add_child(_ui)

	_panel = PanelContainer.new()
	_panel.name = "OverheadToolbar"
	UiTheme.style_panel(_panel, "hud_pill")
	_add_centered_panel(_panel, false)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	_panel.add_child(tools)
	_add_button(tools, "返回山海星图 [M]", _return_to_atlas, "gold_pill").name = "ReturnToAtlas"
	_add_button(tools, "定位当前位置", _focus_player)
	tools.add_child(VSeparator.new())
	_add_button(tools, "主岛城镇", _focus_sector.bind("mainland"), "parchment")
	_add_button(tools, "近海双岛", _focus_sector.bind("twin_islands"), "parchment")
	_add_button(tools, "云岫仙山", _focus_sector.bind("fairy_mountain"), "parchment")
	_add_button(tools, "天空群岛", _focus_sector.bind("sky_islands"), "parchment")
	_add_button(tools, "古坊市", _focus_sector.bind("ancient_bazaar"), "parchment")
	tools.add_child(VSeparator.new())
	_add_button(tools, "−", _zoom.bind(1.0 / ZOOM_STEP)).tooltip_text = "升高俯视相机"
	_height_label = _make_label("", UiTheme.COL_CREAM, 16)
	_height_label.custom_minimum_size.x = 96.0
	_height_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tools.add_child(_height_label)
	_add_button(tools, "+", _zoom.bind(ZOOM_STEP)).tooltip_text = "降低俯视相机"
	_add_button(tools, "退出 [V / Esc]", set_enabled.bind(false))

	_hint_panel = PanelContainer.new()
	_hint_panel.name = "OverheadHints"
	UiTheme.style_panel(_hint_panel, "parchment")
	_add_centered_panel(_hint_panel, true)
	var hints := HBoxContainer.new()
	hints.add_theme_constant_override("separation", 18)
	_hint_panel.add_child(hints)
	hints.add_child(_make_label("WASD / 方向键 / 右键拖动平移    ·    滚轮缩放    ·    左键传送", UiTheme.COL_INK, 17))
	hints.add_child(VSeparator.new())
	_label = _make_label("", UiTheme.COL_INK_MUTED, 17)
	hints.add_child(_label)
	_ui.hide()


func _add_centered_panel(panel: PanelContainer, bottom: bool) -> void:
	var row := CenterContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE if bottom else Control.PRESET_TOP_WIDE)
	row.offset_top = -84.0 if bottom else 18.0
	row.offset_bottom = -18.0 if bottom else 84.0
	row.add_child(panel)


func _add_button(parent: HBoxContainer, title: String, action: Callable, variant := "secondary") -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 40.0
	button.add_theme_font_size_override("font_size", 17)
	UiTheme.style_button(button, variant)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _make_label(text: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _return_to_atlas() -> void:
	if is_instance_valid(layer.world_map_ui):
		layer.world_map_ui.open_map()


func _focus_player() -> void:
	if is_instance_valid(player):
		_target = player.global_position
		_update_camera()


func _focus_sector(id: String) -> void:
	if layer.atlas_data == null:
		return
	var sector: Dictionary = layer.atlas_data.get_sector_def(id)
	var center: Vector2 = sector.get("center", Vector2.ZERO)
	var elevation := 124.0 if id == "sky_islands" else float(layer.world.call("height_at", center.x, center.y))
	_target = Vector3(center.x, maxf(-2.4, elevation), center.y)
	_height = clampf(415.0 / float(sector.get("zoom", 1.0)), MIN_H, MAX_H)
	_update_camera()


func _zoom(factor: float) -> void:
	_height = clampf(_height * factor, MIN_H, MAX_H)
	_update_camera()

func _process(delta: float) -> void:
	if not _built:
		_build()
	if _auto_open and is_instance_valid(layer.world_map_ui) and not layer.world_map_ui._is_blocked_for_open():
		_auto_open = false
		set_enabled(true)
	if not enabled:
		return
	_pan(delta)
	_update_camera()
	_update_label(delta)

func set_enabled(on: bool) -> void:
	if on == enabled:
		return
	if not _built:
		_build()
	enabled = on
	if on:
		_saved_cam = get_viewport().get_camera_3d()
		var us: Variant = layer.get("ui_state") if layer != null else null
		if us != null and us.has_method("acquire_cursor"):
			us.call("acquire_cursor", "overhead_view", Input.MOUSE_MODE_VISIBLE, 80, true)
		else:
			_saved_mouse_mode = Input.mouse_mode
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_target = player.global_position if player != null else Vector3.ZERO
		_height = START_H
		_update_camera()
		cam.make_current()
		_ui.show()
		# 停掉玩家控制器的每帧处理：它可能每帧把自己相机设回 current，
		# 那样俯视相机会被顶掉；同时避免 WASD 把人一起带着走。
		if player != null and not bool(player.get("program_driven")):
			var tp: Variant = layer.get("travel_play") if is_instance_valid(layer) else null
			var tp_owned: bool = is_instance_valid(tp) and bool(tp.get("_local_motion"))
			_owns_player_lock = true
			_saved_player_process = player.is_processing()
			_saved_player_physics = player.is_physics_processing() or tp_owned
			player.set("program_driven", true)
			player.set("automated_motion", false)
			player.set("automated_horizontal", Vector2.ZERO)
			player.set_process(false)
			player.set_physics_process(false)
	else:
		_ui.hide()
		_dragging = false
		if is_instance_valid(player) and _owns_player_lock:
			player.set("program_driven", false)
			player.set_process(_saved_player_process)
			player.set_physics_process(_saved_player_physics)
		_owns_player_lock = false
		if is_instance_valid(_saved_cam):
			_saved_cam.make_current()
		var us: Variant = layer.get("ui_state") if layer != null else null
		if us != null and us.has_method("release_cursor"):
			us.call("release_cursor", "overhead_view")
		else:
			Input.mouse_mode = _saved_mouse_mode

func _key_down(code: Key) -> bool:
	return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code)


func _pan(delta: float) -> void:
	var dir := Vector3.ZERO
	if _key_down(KEY_W) or _key_down(KEY_UP):
		dir.z -= 1.0
	if _key_down(KEY_S) or _key_down(KEY_DOWN):
		dir.z += 1.0
	if _key_down(KEY_A) or _key_down(KEY_LEFT):
		dir.x -= 1.0
	if _key_down(KEY_D) or _key_down(KEY_RIGHT):
		dir.x += 1.0
	if dir != Vector3.ZERO:
		_target += dir.normalized() * _height * 0.55 * delta
	# 西边界必须跟着 world.spec.bay_layout.bounds 一起放宽，否则云岫仙山
	# （岛心 x = -770）根本平移不过去，俯视图里看不到新岛；东边界同步放宽至 736 覆盖海恩院 3.1x 填海大半岛。
	_target.x = clampf(_target.x, -960.0, 736.0)
	_target.z = clampf(_target.z, -700.0, 860.0)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
		if enabled and (key == KEY_ESCAPE or key == KEY_V):
			set_enabled(false)
			get_viewport().set_input_as_handled()
		elif key == KEY_V and _can_open_from_game():
			set_enabled(true)
			get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_dragging = false


func _can_open_from_game() -> bool:
	if not is_instance_valid(layer) or not is_instance_valid(layer.world_map_ui):
		return false
	var map: Node = layer.world_map_ui
	var guide: Node = layer.gameplay_guide_ui
	var focus := get_viewport().gui_get_focus_owner()
	return not map.is_open() and not map._is_blocked_for_open() \
		and (not is_instance_valid(guide) or not guide.is_open()) \
		and not (focus is LineEdit or focus is TextEdit)


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom(ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom(1.0 / ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_teleport_to_cursor(mb.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var d := mm.relative * (_height / 900.0)
		_target.x -= d.x
		_target.z -= d.y
		get_viewport().set_input_as_handled()

func _update_camera() -> void:
	if cam == null:
		return
	cam.global_position = _target + Vector3(0.0, _height, _height * TILT)
	cam.look_at(_target, Vector3.UP)
	_height_label.text = "视高 %.0f m" % _height

func _teleport_to_cursor(point:Vector2=Vector2.INF) -> void:
	if player == null or layer == null or layer.world == null:
		return
	var mp := get_viewport().get_mouse_position() if point==Vector2.INF else point
	var from := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	var hit = _ray_ground(from, dir)
	if hit == null:
		return
	var pos: Vector3 = hit
	if layer.get("sky_expansion") != null:
		var sky_landing: Vector3 = layer.sky_expansion.landing(Vector2(pos.x, pos.z))
		if sky_landing != Vector3.INF:
			pos = sky_landing
	else:
		var sky_res: Script = load("res://scripts/renewal/sky_expansion.gd") as Script
		if sky_res != null:
			var s_land: Variant = sky_res.call("static_landing", Vector2(pos.x, pos.z))
			if s_land is Vector3 and (s_land as Vector3) != Vector3.INF:
				pos = s_land as Vector3
	var boat: Node = player.get("boat_controller")
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty():
		if layer.map_marker == null:
			_say("请先靠岸下船，再使用快速跳转")
			return
		await layer.map_marker.travel_to(pos,"俯视选点")
		if layer.map_marker.last_success:
			set_enabled(false)
		return
	if layer.map_marker!=null:
		await layer.map_marker.travel_to(pos,"俯视选点")
	else:layer.teleport(pos+Vector3.UP*.12)
	_target = pos
	_say("已传送至 (%.0f, %.0f)" % [pos.x, pos.z])

func _ray_ground(from: Vector3, dir: Vector3):
	var space := get_viewport().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 3000.0)
	var h := space.intersect_ray(q)
	if not h.is_empty():
		return h["position"]
	if absf(dir.y) < 0.0001:
		return null
	var t := -from.y / dir.y
	if t < 0.0:
		return null
	return from + dir * t

func _say(msg: String) -> void:
	if _label != null:
		_label.text = msg
	_say_timer = 2.2

func _update_label(delta: float) -> void:
	if _say_timer > 0.0:
		_say_timer -= delta
		return
	var gy := 0.0
	if layer != null and layer.world != null:
		gy = float(layer.world.call("height_at", _target.x, _target.z))
	_label.text = "中心 %.0f, %.0f · 地面 %.1f m" % [_target.x, _target.z, gy]
