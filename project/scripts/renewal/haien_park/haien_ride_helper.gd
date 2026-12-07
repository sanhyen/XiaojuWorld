extends Node
## 海恩院游乐设施通用登乘、无遮挡 360° 自由观景相机（防原版 SpringArm 冲突）、视角切换与安全退场控制器。
## - 第一人称支持前排前移/眼高抬升，并自动隐藏可能遮挡视线的车头/车顶节点
## - 支持鼠标捕获环视、按住左/右键拖动环视，以及键盘 A/D/方向键平滑 360° 自由转头
## - 永不强行把镜头拉回正前方；按 [R] 一键平滑回正，按 [V] 切换第一/三人称，滚轮调整第三人称视距

var layer: Node
var active_ride_id := ""
var active_ride_title := ""
var first_person := true
var cam_yaw := 0.0
var cam_pitch := -0.04
var third_person_dist_scale := 1.0
var _ride_cam: Camera3D
var _saved_zoom := 6.0
var _saved_mouse_mode := Input.MOUSE_MODE_VISIBLE
var _saved_figure_visible := true
var _exit_pos := Vector3.ZERO
var _on_dismount_cb: Callable = Callable()
var _fp_hide_nodes: Array[Node3D] = []
var _fp_hide_saved: Array[bool] = []
var _dragging_look := false
var _recentering := false

# 骑乘座姿与鼠标左右晃动带动人物头身联动
var _body_turn_yaw := 0.0
var _head_turn_yaw := 0.0
var _head_turn_pitch := 0.0
var _saved_part_xforms: Array[Transform3D] = []
var _seated_part_xforms: Array[Transform3D] = []
var _last_seat_forward := Vector3.FORWARD
var _last_figure_forward := Vector3.FORWARD
var _hold_arms_forward := true


func setup(owner_layer: Node) -> void:
	layer = owner_layer
	process_priority = 30 # 须在 figure_look.gd (priority=20) 之后执行，稳固骑乘位姿与转头动作
	set_process(true)


func is_riding() -> bool:
	return not active_ride_id.is_empty()


func get_camera() -> Camera3D:
	return _ride_cam


func get_rider_pose_state() -> Dictionary:
	return {
		"riding": is_riding(),
		"ride_id": active_ride_id,
		"first_person": first_person,
		"seat_forward": _last_seat_forward,
		"figure_forward": _last_figure_forward,
		"cam_yaw": cam_yaw,
		"cam_pitch": cam_pitch,
		"body_turn_yaw": _body_turn_yaw,
		"head_turn_yaw": _head_turn_yaw,
		"head_turn_pitch": _head_turn_pitch,
	}


func board(
	ride_id: String,
	title: String,
	seat_pos: Vector3,
	exit_pos: Vector3,
	start_fp: bool = true,
	on_dismount: Callable = Callable(),
	fp_hide_nodes: Array = [],
	hold_arms_forward: bool = true
) -> bool:
	var p := _player()
	if p == null or is_riding():
		return false
	active_ride_id = ride_id
	active_ride_title = title
	first_person = start_fp
	_hold_arms_forward = hold_arms_forward
	_exit_pos = exit_pos
	_on_dismount_cb = on_dismount
	_fp_hide_nodes.clear()
	_fp_hide_saved.clear()
	for raw_nd in fp_hide_nodes:
		if raw_nd is Node3D and is_instance_valid(raw_nd):
			var nd := raw_nd as Node3D
			_fp_hide_nodes.append(nd)
			_fp_hide_saved.append(nd.visible)

	var figure: Variant = p.get("figure")
	_saved_part_xforms.clear()
	if figure is Node3D:
		for ch in (figure as Node3D).get_children():
			if ch is MeshInstance3D:
				_saved_part_xforms.append((ch as MeshInstance3D).transform)

	p.set_meta("haien_ride_active", true)
	p.global_position = seat_pos
	p.global_rotation = Vector3.ZERO
	p.velocity = Vector3.ZERO
	if p.has_method("sit_at"):
		p.call("sit_at", seat_pos, 0.0)
	if p.has_method("apply_seated_pose"):
		p.call("apply_seated_pose")
	p.global_rotation = Vector3.ZERO
	p.set_physics_process(false)

	_seated_part_xforms.clear()
	if figure is Node3D:
		(figure as Node3D).position = Vector3(0.0, -0.12, 0.0)
		(figure as Node3D).basis = Basis.IDENTITY
		for ch in (figure as Node3D).get_children():
			if ch is MeshInstance3D:
				_seated_part_xforms.append((ch as MeshInstance3D).transform)

	_saved_zoom = float(p.get("zoom"))
	p.set("zoom", 0.0)
	var arm: Variant = p.get("arm")
	if arm is SpringArm3D:
		(arm as SpringArm3D).spring_length = 0.0

	var us: Variant = layer.get("ui_state") if layer != null else null
	if us != null and us.has_method("acquire_cursor"):
		us.call("acquire_cursor", "haien_ride_helper", Input.MOUSE_MODE_CAPTURED, 40, false)
	else:
		_saved_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if figure is Node3D:
		_saved_figure_visible = (figure as Node3D).visible
		(figure as Node3D).visible = not first_person

	_apply_fp_hide_visibility()

	_ride_cam = Camera3D.new()
	_ride_cam.name = "HaienRideCamera"
	_ride_cam.fov = 76.0
	_ride_cam.near = 0.08
	_ride_cam.far = 5000.0
	add_child(_ride_cam)
	cam_yaw = 0.0
	cam_pitch = -0.04
	_body_turn_yaw = 0.0
	_head_turn_yaw = 0.0
	_head_turn_pitch = 0.0
	_last_seat_forward = Vector3.FORWARD
	_last_figure_forward = Vector3.FORWARD
	third_person_dist_scale = 1.0
	_dragging_look = false
	_recentering = false
	_ride_cam.global_position = seat_pos + Vector3(0.0, 1.48, 0.0)
	_ride_cam.current = true
	return true


func _apply_fp_hide_visibility() -> void:
	for i in range(_fp_hide_nodes.size()):
		var nd := _fp_hide_nodes[i]
		if is_instance_valid(nd):
			nd.visible = false if first_person else _fp_hide_saved[i]


func _restore_fp_hide_visibility() -> void:
	for i in range(_fp_hide_nodes.size()):
		var nd := _fp_hide_nodes[i]
		if is_instance_valid(nd):
			nd.visible = _fp_hide_saved[i]
	_fp_hide_nodes.clear()
	_fp_hide_saved.clear()


func _key_down(code: Key) -> bool:
	return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code)


func _process(delta: float) -> void:
	if not is_riding():
		return
	var yaw_in := float(_key_down(KEY_A) or _key_down(KEY_LEFT)) - float(_key_down(KEY_D) or _key_down(KEY_RIGHT))
	var pitch_in := float(_key_down(KEY_W) or _key_down(KEY_UP)) - float(_key_down(KEY_S) or _key_down(KEY_DOWN))
	if absf(yaw_in) > 0.01 or absf(pitch_in) > 0.01:
		_recentering = false
		cam_yaw = wrapf(cam_yaw + yaw_in * 1.95 * delta, -PI, PI)
		cam_pitch = clampf(cam_pitch + pitch_in * 1.35 * delta, -1.15, 1.15)
	elif _recentering:
		cam_yaw = lerp_angle(cam_yaw, 0.0, minf(1.0, delta * 9.0))
		cam_pitch = lerpf(cam_pitch, -0.04, minf(1.0, delta * 9.0))
		if absf(cam_yaw) < 0.015 and absf(cam_pitch + 0.04) < 0.015:
			cam_yaw = 0.0
			cam_pitch = -0.04
			_recentering = false

	# 鼠标左右/上下晃动实时驱动坐姿人物的身体与头部自然转动
	var rel_yaw := wrapf(cam_yaw, -PI, PI)
	var total_head_yaw := clampf(rel_yaw * 0.96, -1.30, 1.30) if absf(rel_yaw) <= 2.15 else signf(rel_yaw) * 1.30
	var target_body_yaw := clampf(total_head_yaw * 0.45, -0.58, 0.58)
	var target_head_yaw := total_head_yaw - target_body_yaw
	var target_head_pitch := clampf(cam_pitch * 0.60, -0.45, 0.52)
	var look_k := minf(1.0, delta * 14.0)
	_body_turn_yaw = lerpf(_body_turn_yaw, target_body_yaw, look_k)
	_head_turn_yaw = lerpf(_head_turn_yaw, target_head_yaw, look_k)
	_head_turn_pitch = lerpf(_head_turn_pitch, target_head_pitch, look_k)


func update_pose(
	seat_pos: Vector3,
	forward_dir: Vector3,
	seat_up: Vector3 = Vector3.UP,
	third_dist: float = 9.0,
	fp_offset_y: float = 1.48,
	fp_offset_fwd: float = 0.65,
	pitch_follow: float = 0.28
) -> void:
	var p := _player()
	if not is_riding() or p == null:
		return
	var f := forward_dir.normalized() if forward_dir.length_squared() > 0.001 else Vector3.FORWARD
	var u := seat_up.normalized() if seat_up.length_squared() > 0.001 else Vector3.UP
	var r := f.cross(u)
	if r.length_squared() < 1e-4:
		r = f.cross(Vector3.UP)
	if r.length_squared() < 1e-4:
		r = Vector3.RIGHT
	r = r.normalized()
	u = r.cross(f).normalized()
	var seat_basis := Basis(r, u, -f)

	p.global_position = seat_pos
	p.global_rotation = Vector3.ZERO
	p.velocity = Vector3.ZERO
	_last_seat_forward = f

	var figure: Variant = p.get("figure")
	if figure is Node3D:
		var fig := figure as Node3D
		fig.visible = not first_person
		fig.global_basis = seat_basis
		fig.position = seat_basis * Vector3(0.0, -0.12, 0.0)
		_apply_rider_look_pose(fig)
		_last_figure_forward = (-fig.global_basis.z).normalized()

	_apply_fp_hide_visibility()
	if _ride_cam == null or not is_instance_valid(_ride_cam):
		return
	var horiz := Vector3(f.x, 0.0, f.z)
	if horiz.length_squared() < 1e-4:
		horiz = Vector3.FORWARD
	else:
		horiz = horiz.normalized()
	var base_yaw := atan2(-horiz.x, -horiz.z)
	var track_pitch := clampf(asin(clampf(f.y, -0.85, 0.85)) * pitch_follow, -0.45, 0.45)
	var eff_yaw := base_yaw + cam_yaw
	var eff_pitch := clampf(track_pitch + cam_pitch, -1.25, 1.25)
	if first_person:
		_ride_cam.global_position = seat_pos + u * fp_offset_y + f * fp_offset_fwd
		var basis_y := Basis(Vector3.UP, eff_yaw)
		var look_basis := basis_y * Basis(Vector3.RIGHT, eff_pitch)
		_ride_cam.global_basis = look_basis
	else:
		var dist := clampf(third_dist * third_person_dist_scale, 3.2, 26.0)
		var look_dir := Vector3(-sin(eff_yaw) * cos(cam_pitch), sin(cam_pitch), -cos(eff_yaw) * cos(cam_pitch)).normalized()
		var target := seat_pos + u * 1.35
		_ride_cam.global_position = target - look_dir * dist + Vector3(0.0, 1.15, 0.0)
		_ride_cam.look_at(target + look_dir * 1.4, Vector3.UP)
	if not _ride_cam.current:
		_ride_cam.current = true


func _apply_rider_look_pose(fig: Node3D) -> void:
	var kids: Array[MeshInstance3D] = []
	for ch in fig.get_children():
		if ch is MeshInstance3D:
			kids.append(ch as MeshInstance3D)
	if kids.size() < 12 or _seated_part_xforms.size() < 12:
		return
	const WAIST := Vector3(0.0, 0.72, 0.0)
	const NECK := Vector3(0.0, 1.34, 0.0)
	var b_body := Basis(Vector3.UP, _body_turn_yaw)
	var b_head := Basis(Vector3.UP, _head_turn_yaw) * Basis(Vector3.RIGHT, _head_turn_pitch)
	var neck_world_local := WAIST + b_body * (NECK - WAIST)
	var b_head_total := b_body * b_head

	# 0:躯干, 11:背包 随身体转
	for idx in [0, 11]:
		var base_xf := _seated_part_xforms[idx]
		kids[idx].transform = Transform3D(b_body * base_xf.basis, WAIST + b_body * (base_xf.origin - WAIST))

	# 9:左臂, 10:右臂 随身体转并适度前伸扶握压杠（+X 绕轴前摆）
	var arm_grip := Basis(Vector3.RIGHT, 0.52) if _hold_arms_forward else Basis.IDENTITY
	for idx in [9, 10]:
		var base_xf := _seated_part_xforms[idx]
		var shoulder := Vector3(base_xf.origin.x, 1.24, base_xf.origin.z)
		var arm_origin := shoulder + arm_grip * (base_xf.origin - shoulder)
		kids[idx].transform = Transform3D(b_body * arm_grip * base_xf.basis, WAIST + b_body * (arm_origin - WAIST))

	# 1:头, 2:发, 3:左眼, 4:右眼 随身体+颈部双重旋转
	for idx in [1, 2, 3, 4]:
		var base_xf := _seated_part_xforms[idx]
		kids[idx].transform = Transform3D(b_head_total * base_xf.basis, neck_world_local + b_head_total * (base_xf.origin - NECK))

	# 5,6:大腿 与 7,8:小腿 稳坐于座位上保持坐姿基准
	for idx in [5, 6, 7, 8]:
		kids[idx].transform = _seated_part_xforms[idx]


func add_look_delta(dyaw: float, dpitch: float = 0.0) -> void:
	_recentering = false
	cam_yaw = wrapf(cam_yaw + dyaw, -PI, PI)
	cam_pitch = clampf(cam_pitch + dpitch, -1.15, 1.15)


func recenter_look(instant: bool = false) -> void:
	if instant:
		cam_yaw = 0.0
		cam_pitch = -0.04
		_recentering = false
	else:
		_recentering = true


func dismount(custom_exit: Vector3 = Vector3.INF) -> void:
	if not is_riding():
		return
	var exit_p := custom_exit if custom_exit != Vector3.INF else _exit_pos
	var p := _player()
	_restore_fp_hide_visibility()
	if _ride_cam != null and is_instance_valid(_ride_cam):
		_ride_cam.queue_free()
	_ride_cam = null
	var us: Variant = layer.get("ui_state") if layer != null else null
	if us != null and us.has_method("release_cursor"):
		us.call("release_cursor", "haien_ride_helper")
	else:
		Input.mouse_mode = _saved_mouse_mode
	_dragging_look = false
	_recentering = false
	if p != null:
		var figure: Variant = p.get("figure")
		if figure is Node3D:
			var fig := figure as Node3D
			var kids: Array[MeshInstance3D] = []
			for ch in fig.get_children():
				if ch is MeshInstance3D:
					kids.append(ch as MeshInstance3D)
			if kids.size() == _saved_part_xforms.size():
				for ki in range(kids.size()):
					kids[ki].transform = _saved_part_xforms[ki]
			fig.basis = Basis.IDENTITY
			fig.position = Vector3.ZERO
			fig.visible = _saved_figure_visible
		_saved_part_xforms.clear()
		_seated_part_xforms.clear()
		var z := _saved_zoom if _saved_zoom > 0.01 else 6.0
		p.set("zoom", z)
		var arm: Variant = p.get("arm")
		if arm is SpringArm3D:
			(arm as SpringArm3D).spring_length = z
		p.set_physics_process(true)
		p.global_position = exit_p
		p.velocity = Vector3.ZERO
		if p.has_method("stand_up"):
			p.call("stand_up")
			p.global_position = exit_p
		p.set_meta("haien_ride_active", false)
		if layer != null and layer.safety != null and layer.safety.has_method("on_post_travel"):
			layer.safety.on_post_travel(exit_p)
	var cb := _on_dismount_cb
	active_ride_id = ""
	active_ride_title = ""
	_on_dismount_cb = Callable()
	if cb.is_valid():
		cb.call()


func _is_ui_overlay_open() -> bool:
	if layer == null:
		return false
	var main_node: Node = layer.get("main") as Node
	if is_instance_valid(main_node):
		for prop in ["menu", "modal"]:
			var ctrl: Variant = main_node.get(prop)
			if ctrl is CanvasItem and (ctrl as CanvasItem).is_visible_in_tree():
				return true
	var hp: Variant = layer.get("haien_park")
	if is_instance_valid(hp) and hp.get("palace") != null:
		var pal: Variant = hp.get("palace")
		if pal.has_method("is_modal_open") and bool(pal.call("is_modal_open")):
			return true
	for pair in [["world_map_ui", "is_open"], ["gameplay_guide_ui", "is_open"], ["story_ui", "is_blocking_input"], ["photo_camera", "is_viewfinder_active"]]:
		var mod: Variant = layer.get(pair[0])
		if is_instance_valid(mod) and mod.has_method(pair[1]) and bool(mod.call(pair[1])):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not is_riding() or _is_ui_overlay_open():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_look = mb.pressed
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var us: Variant = layer.get("ui_state") if layer != null else null
				if us != null and us.has_method("request_capture"):
					us.call("request_capture", "haien_ride_helper")
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			third_person_dist_scale = clampf(third_person_dist_scale - 0.12, 0.55, 2.2)
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			third_person_dist_scale = clampf(third_person_dist_scale + 0.12, 0.55, 2.2)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _dragging_look:
			var mm := event as InputEventMouseMotion
			_recentering = false
			cam_yaw = wrapf(cam_yaw - mm.relative.x * 0.0034, -PI, PI)
			cam_pitch = clampf(cam_pitch - mm.relative.y * 0.0032, -1.15, 1.15)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if k.keycode == KEY_V:
				first_person = not first_person
				_apply_fp_hide_visibility()
				get_viewport().set_input_as_handled()
			elif k.keycode == KEY_R:
				recenter_look(false)
				get_viewport().set_input_as_handled()


func _player() -> CharacterBody3D:
	if layer != null:
		return layer.player as CharacterBody3D
	return null
