extends Node3D
## 5th Northeast Floating Island entry: "唤鲸古钟 · 星海云鲸骑乘" (Conn 5).
## Ground station: 青岚东崖观云台 at (539.5, max_height + 0.25, -270.0) clear east of azure_cliff_047/048
## Sky arrival dais: 星河望月屿 · 东观鲸高台 at (528.0, 146.15, -618.0) + 4.2m railed bridge to moon (520, 146, -618).
## Articulated glowing Starlight Cloud Whale patrols NE skies (y = 120..155m) and swoops down on bell call.

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")

const DOCK_BOTTOM_XZ := Vector2(539.5, -270.0)
const DOCK_TOP_POS := Vector3(528.0, 146.15, -618.0)
const MOON_BRIDGE_LAND := Vector3(520.0, 146.0, -618.0)

const APPROACH_SEC := 3.8
const RIDE_ASCENT_SEC := 23.0
const RIDE_RETURN_SEC := 21.0
const DEPART_SEC := 5.5
const IDLE_PERIOD := 52.0
const STARDUST_COUNT := 64

const SKY_ISLAND_OBSTACLES := [
	{"center": Vector3(490.0, 146.0, -620.0), "r": Vector2(37.5, 30.0), "is_moon": true},
	{"center": Vector3(466.0, 112.0, -495.0), "r": Vector2(34.0, 34.0), "is_moon": false},
	{"center": Vector3(585.0, 150.0, -565.0), "r": Vector2(10.0, 7.0), "is_moon": false},
	{"center": Vector3(610.0, 143.0, -620.0), "r": Vector2(8.0, 6.0), "is_moon": false},
	{"center": Vector3(580.0, 148.0, -690.0), "r": Vector2(9.0, 7.0), "is_moon": false},
	{"center": Vector3(380.0, 140.0, -550.0), "r": Vector2(9.0, 7.0), "is_moon": false},
	{"center": Vector3(395.0, 142.0, -480.0), "r": Vector2(8.0, 6.0), "is_moon": false},
]

enum State { IDLE, APPROACHING, RIDING, DEPARTING }

var layer: Node
var player: CharacterBody3D

var dock_bottom: Vector3 = Vector3(539.5, 34.0, -270.0)
var dock_top: Vector3 = DOCK_TOP_POS
var state: int = State.IDLE

var _body: StaticBody3D
var _whale_root: Node3D
var _seat_marker: Node3D
var _fin_left: Node3D
var _fin_right: Node3D
var _tail_segs: Array[Node3D] = []
var _bell_bottom_pivot: Node3D
var _bell_top_pivot: Node3D
var _beacon_rings: Array[MeshInstance3D] = []

var _whale_body_mat: ShaderMaterial
var _whale_fin_mat: ShaderMaterial
var _stardust_mmi: MultiMeshInstance3D
var _stardust_mm: MultiMesh
var _stardust_pos: PackedVector3Array = PackedVector3Array()
var _stardust_vel: PackedVector3Array = PackedVector3Array()
var _stardust_age: PackedFloat32Array = PackedFloat32Array()
var _stardust_cursor: int = 0
var _stardust_emit_accum: float = 0.0

var _idle_curve: Curve3D
var _idle_dist: float = 0.0
var _active_curve: Curve3D
var _state_elapsed: float = 0.0
var _state_duration: float = 1.0
var _going_up: bool = true
var _departure_dock: Vector3 = Vector3.ZERO
var _arrival_dock: Vector3 = Vector3.ZERO
var _route_preview: PackedVector3Array = PackedVector3Array()

var _phase: float = 0.0
var _swim_phase: float = 0.0
var _bell_swing_bottom: float = 0.0
var _bell_swing_top: float = 0.0
var _night_factor: float = 0.0
var _prev_fwd: Vector3 = Vector3.FORWARD
var _turn_smooth: float = 0.0
var _whale_call_delay: float = -1.0
var _boarding_guard: bool = false

var _audio_bell: AudioStreamPlayer
var _audio_whale: AudioStreamPlayer
var _snd_bell: AudioStreamWAV
var _snd_whale_call: AudioStreamWAV
var _snd_arrive: AudioStreamWAV

func setup(owner_layer: Node) -> void:
	if is_instance_valid(_body):
		return
	layer = owner_layer
	player = owner_layer.player

	var cx := DOCK_BOTTOM_XZ.x
	var cz := DOCK_BOTTOM_XZ.y
	var gh := maxf(
		_height(cx, cz),
		maxf(
			maxf(_height(cx - 3.6, cz - 3.6), _height(cx + 3.6, cz - 3.6)),
			maxf(_height(cx - 3.6, cz + 3.6), _height(cx + 3.6, cz + 3.6))
		)
	)
	dock_bottom = Vector3(cx, gh + 0.25, cz)
	dock_top = DOCK_TOP_POS

	_body = StaticBody3D.new()
	_body.name = "SkyWhaleSolids"
	add_child(_body)

	_build_audio()
	_build_ground_station()
	_build_sky_station()
	_build_idle_curve()
	_build_route_preview()
	_build_whale_visual()
	_build_stardust_trail()
	_update_whale_pose_on_curve(_idle_curve, 0.0, 0.016)
	print("SKY_WHALE ready dock_bottom=%s dock_top=%s idle_len=%.1fm" % [
		str(dock_bottom), str(dock_top), _idle_curve.get_baked_length()
	])

func is_riding() -> bool:
	return state == State.RIDING

func is_busy() -> bool:
	return state != State.IDLE

func in_dock_zone(p: Vector3) -> bool:
	# Ground station 青岚东崖观云台 + approach ramps
	if absf(p.x - dock_bottom.x) <= 9.5 and absf(p.z - dock_bottom.z) <= 9.5 and absf(p.y - dock_bottom.y) <= 4.5:
		return true
	# Sky dais 星河望月屿·东观鲸高台 + 4.2m connecting bridge to moon (520, 146, -618)
	if p.x >= MOON_BRIDGE_LAND.x - 1.5 and p.x <= dock_top.x + 6.0 and absf(p.z - dock_top.z) <= 6.2 and absf(p.y - dock_top.y) <= 4.5:
		return true
	return false

func _near_bottom_bell(p: Vector3) -> bool:
	return Vector2(p.x - dock_bottom.x, p.z - dock_bottom.z).length() <= 6.5 and absf(p.y - dock_bottom.y) <= 3.8

func _near_top_bell(p: Vector3) -> bool:
	return Vector2(p.x - dock_top.x, p.z - dock_top.z).length() <= 6.8 and absf(p.y - dock_top.y) <= 3.8

func hint(p: Vector3) -> String:
	if state == State.RIDING:
		return ""
	if state == State.APPROACHING:
		if _near_bottom_bell(p) or _near_top_bell(p):
			var rem := maxi(1, int(ceil(maxf(0.0, _state_duration - _state_elapsed))))
			return "古钟余韵回荡 · 星海云鲸正破云靠岸（约 %ds）" % rem
		return ""
	if state == State.DEPARTING:
		if _near_bottom_bell(p) or _near_top_bell(p):
			return "星海云鲸正摆尾升空巡游 · 稍候可再次敲钟唤鲸"
		return ""
	if _near_bottom_bell(p):
		return "Y / E  敲响唤鲸古钟 · 乘星海云鲸登星河望月屿"
	if _near_top_bell(p):
		return "Y / E  敲响返程唤鲸钟 · 乘星海云鲸返青岚东崖"
	return ""

func interact(p: Vector3) -> bool:
	if state != State.IDLE or player == null:
		return false
	if _near_bottom_bell(p):
		_summon_whale(true)
		return true
	if _near_top_bell(p):
		_summon_whale(false)
		return true
	return false

func _hover_pos_for(going_up: bool) -> Vector3:
	# Hover clearly above cliff rim and slightly seaward, zero rock or tree clipping.
	if going_up:
		var hx := dock_bottom.x + 5.5
		var hz := dock_bottom.z - 7.0
		var hy := maxf(dock_bottom.y + 4.2, _height(hx, hz) + 4.2)
		return Vector3(hx, hy, hz)
	return dock_top + Vector3(7.5, 2.2, 0.0)

func _summon_whale(going_up: bool) -> void:
	if state != State.IDLE:
		return
	_going_up = going_up
	_departure_dock = dock_bottom if going_up else dock_top
	_arrival_dock = dock_top if going_up else dock_bottom
	state = State.APPROACHING
	_state_elapsed = 0.0
	_state_duration = APPROACH_SEC
	if going_up:
		_bell_swing_bottom = 1.0
		_spawn_bell_pulse(dock_bottom + Vector3(0.0, 2.2, -2.5))
	else:
		_bell_swing_top = 1.0
		_spawn_bell_pulse(dock_top + Vector3(2.2, 2.2, 2.7))

	_play_bell_sfx(-3.0)
	_whale_call_delay = 0.55

	# Build high sky swoop curve from current patrol position to boarding hover point.
	var cur_pos := get_whale_position()
	var target_hover := _hover_pos_for(going_up)
	var cur_fwd := _prev_fwd.normalized() if _prev_fwd.length_squared() > 0.01 else Vector3.FORWARD
	var mid1 := cur_pos + cur_fwd * clampf(cur_pos.distance_to(target_hover) * 0.25, 12.0, 38.0)
	mid1.y = maxf(cur_pos.y, target_hover.y + 38.0)
	var mid2 := target_hover + (Vector3(24.0, 22.0, -18.0) if going_up else Vector3(26.0, 16.0, 16.0))
	_active_curve = _build_cleared_curve(PackedVector3Array([cur_pos, mid1, mid2, target_hover]), 18.0, 8.0, 8.0, true)

	if layer != null and layer.main != null:
		layer.main.call("notify", "古钟长鸣 · 星海云鲸正破云而来")

func _begin_ride() -> void:
	if _boarding_guard:
		return
	if player == null:
		_begin_depart()
		return
	# Verify player is still near departure dock and not busy in another transport.
	if player.global_position.distance_to(_departure_dock) > 26.0 or not bool(player.get("enabled")):
		_begin_depart()
		return
	if layer.get("travel_play") != null and (layer.travel_play.in_flight or layer.travel_play.native_transport_active()):
		_begin_depart()
		return
	if player.has_meta("sky_lift_attached") or player.has_meta("sky_transport_active"):
		_begin_depart()
		return

	_boarding_guard = true
	if layer.get("travel_play") != null and layer.travel_play.has_method("_leave_local_motion"):
		layer.travel_play._leave_local_motion()
	var boat: Node = player.get("boat_controller")
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty() and boat.has_method("leave_for_travel"):
		await boat.call("leave_for_travel")

	_boarding_guard = false
	state = State.RIDING
	_state_elapsed = 0.0
	_state_duration = RIDE_ASCENT_SEC if _going_up else RIDE_RETURN_SEC
	_active_curve = _build_ride_curve(_going_up)

	if layer.get("travel_play") != null:
		layer.travel_play.in_flight = true
		layer.travel_play.flight_from = _departure_dock + Vector3.UP * 0.14
		layer.travel_play.flight_label = "星海云鲸骑乘"

	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player.set_meta("sky_transport_active", true)
	player.set("enabled", true)

	var seat := _seat_world_pos()
	var heading := _prev_fwd
	var yaw := atan2(-heading.x, -heading.z)
	player.global_position = seat
	player.set("yaw", yaw)
	var pivot: Node3D = player.get("pivot")
	if pivot != null:
		pivot.rotation = Vector3(-0.10, yaw, 0.0)
	player.set("pitch", -0.10)
	if player.has_method("sit_at"):
		player.call("sit_at", seat, yaw)
	else:
		var fig: Variant = player.get("figure")
		if fig is Node3D:
			(fig as Node3D).rotation = Vector3(0.0, yaw, 0.0)
	player.reset_physics_interpolation()

	_play_whale_sfx(-2.5)
	if layer != null and layer.main != null:
		var dest := "星河望月屿东观鲸台" if _going_up else "青岚东崖观云台"
		layer.main.call("notify", "已登乘星海云鲸 · 掠海盘升前往%s · 鼠标自由观景 · Esc 安全返回" % dest)

func _finish_ride(cancelled: bool) -> void:
	if state != State.RIDING or player == null:
		return
	var land_target := (_departure_dock if cancelled else _arrival_dock) + Vector3.UP * 0.15
	player.remove_meta("sky_transport_active")
	if layer.get("travel_play") != null:
		layer.travel_play.in_flight = false
		layer.travel_play._jump_buffer = 0.0
		layer.travel_play._jumps_used = 0
		layer.travel_play._jump_down = Input.is_key_pressed(KEY_SPACE)

	layer.teleport(land_target)
	player.set_physics_process(true)
	if player.has_method("stand_up"):
		player.call("stand_up")
	player.global_position = land_target
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	if player.has_method("reset_jump_state"):
		player.call("reset_jump_state")
	if layer.get("safety") != null:
		layer.safety.safe_point = land_target
		layer.safety.has_safe = true
		if layer.safety.has_method("on_post_travel"):
			layer.safety.call("on_post_travel", land_target)

	_play_arrive_sfx(-4.5)
	if layer != null and layer.main != null:
		if cancelled:
			layer.main.call("notify", "已安全返回出发观云台")
		else:
			var dest := "星河望月屿 · 东观鲸高台" if _going_up else "青岚东崖观云台"
			layer.main.call("notify", "星海云鲸已平稳送抵 · " + dest)
	_begin_depart()

func _begin_depart() -> void:
	state = State.DEPARTING
	_state_elapsed = 0.0
	_state_duration = DEPART_SEC
	var cur_pos := get_whale_position()
	var total := _idle_curve.get_baked_length()
	var best_d := 0.0
	var best_dist := INF
	for i in range(24):
		var d := total * float(i) / 24.0
		var pt := _idle_curve.sample_baked(d)
		var dist := cur_pos.distance_to(pt)
		if dist < best_dist:
			best_dist = dist
			best_d = d
	_idle_dist = fmod(best_d + 22.0, total)
	var rejoin := _idle_curve.sample_baked(_idle_dist)
	var flat_fwd := Vector3(_prev_fwd.x, 0.0, _prev_fwd.z)
	var dir_out := flat_fwd.normalized() if flat_fwd.length_squared() > 0.01 else Vector3(0.7, 0.0, -0.7).normalized()
	var climb_p := cur_pos + dir_out * 18.0 + Vector3.UP * 22.0
	climb_p.x = minf(climb_p.x, 605.0)
	var mid := cur_pos.lerp(rejoin, 0.55) + Vector3(22.0, 26.0, -14.0)
	mid.x = minf(mid.x, 605.0)
	mid.y = maxf(mid.y, maxf(cur_pos.y, dock_bottom.y + 32.0))
	_active_curve = _build_cleared_curve(PackedVector3Array([cur_pos, climb_p, mid, rejoin]), 18.0, 8.0, 8.0, true)

func step_ride(delta: float) -> void:
	if state != State.RIDING or player == null:
		return
	var dt := clampf(delta, 0.001, 0.05)
	_state_elapsed += dt
	var u := clampf(_state_elapsed / maxf(1.0, _state_duration), 0.0, 1.0)
	# Gentle S-curve takeoff and landing with steady scenic cruising through middle.
	var eased := lerpf(u, smoothstep(0.0, 1.0, u), 0.65)
	var total := _active_curve.get_baked_length()
	_update_whale_pose_on_curve(_active_curve, eased * total, dt)

	var seat := _seat_world_pos()
	player.global_position = seat
	player.velocity = Vector3.ZERO
	var flat_fwd := Vector3(_prev_fwd.x, 0.0, _prev_fwd.z)
	if flat_fwd.length_squared() > 0.001:
		var yaw := atan2(-flat_fwd.x, -flat_fwd.z)
		var fig: Variant = player.get("figure")
		if fig is Node3D:
			(fig as Node3D).rotation.y = yaw

	if u >= 1.0:
		_finish_ride(false)

func handle_ride_key(keycode: int) -> bool:
	if state != State.RIDING:
		return false
	if keycode == KEY_ESCAPE:
		_finish_ride(true)
		return true
	if keycode == KEY_SPACE:
		return true
	return false

func ride_status_text() -> String:
	if state != State.RIDING:
		return ""
	var pct := int(clampf(_state_elapsed / maxf(1.0, _state_duration), 0.0, 1.0) * 100.0)
	var alt := int(round(get_whale_position().y))
	var dest := "星河望月屿东观鲸台" if _going_up else "青岚东崖观云台"
	return "星海云鲸骑乘 · 前往%s (%d%% · 海拔 %dm)  ·  鼠标 360° 观景  ·  Esc 安全返回" % [dest, pct, alt]

func get_whale_position() -> Vector3:
	if is_instance_valid(_whale_root):
		return _whale_root.global_position
	return Vector3(535.0, 138.0, -455.0)

func get_route_preview_points() -> PackedVector3Array:
	return _route_preview

func set_night_factor(factor: float) -> void:
	_night_factor = clampf(factor, 0.0, 1.0)
	if _whale_body_mat != null:
		_whale_body_mat.set_shader_parameter("night_boost", _night_factor)
	if _whale_fin_mat != null:
		_whale_fin_mat.set_shader_parameter("night_boost", _night_factor)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_whale_root):
		return
	var dt := clampf(delta, 0.001, 0.05)
	if state == State.IDLE:
		var total := _idle_curve.get_baked_length()
		var speed := total / IDLE_PERIOD
		_idle_dist = fmod(_idle_dist + speed * dt, total)
		_update_whale_pose_on_curve(_idle_curve, _idle_dist, dt)
	elif state == State.APPROACHING:
		_state_elapsed += dt
		var u := clampf(_state_elapsed / maxf(0.5, _state_duration), 0.0, 1.0)
		var eased := smoothstep(0.0, 1.0, u)
		_update_whale_pose_on_curve(_active_curve, eased * _active_curve.get_baked_length(), dt)
		if u >= 1.0:
			_begin_ride()
	elif state == State.DEPARTING:
		_state_elapsed += dt
		var u := clampf(_state_elapsed / maxf(0.5, _state_duration), 0.0, 1.0)
		var eased := smoothstep(0.0, 1.0, u)
		_update_whale_pose_on_curve(_active_curve, eased * _active_curve.get_baked_length(), dt)
		if u >= 1.0:
			state = State.IDLE
	# Note: State.RIDING is stepped deterministically by travel_play._physics_process -> step_ride(delta).

func _process(delta: float) -> void:
	var dt := clampf(delta, 0.001, 0.05)
	_phase += dt
	var swim_rate := 2.8 if state == State.RIDING else (3.3 if state == State.APPROACHING else 2.0)
	_swim_phase += dt * swim_rate

	if _whale_call_delay > 0.0:
		_whale_call_delay -= dt
		if _whale_call_delay <= 0.0:
			_whale_call_delay = -1.0
			_play_whale_sfx(-3.5)

	# Animate beacon rings and swinging ancient bronze bells.
	for br in _beacon_rings:
		if is_instance_valid(br):
			br.rotation.y += dt * 0.75
	if _bell_swing_bottom > 0.005 and is_instance_valid(_bell_bottom_pivot):
		_bell_swing_bottom = maxf(0.0, _bell_swing_bottom - dt * 0.35)
		_bell_bottom_pivot.rotation.x = sin(_phase * 7.5) * 0.32 * _bell_swing_bottom
	if _bell_swing_top > 0.005 and is_instance_valid(_bell_top_pivot):
		_bell_swing_top = maxf(0.0, _bell_swing_top - dt * 0.35)
		_bell_top_pivot.rotation.x = sin(_phase * 7.5) * 0.32 * _bell_swing_top

	_animate_whale_limbs()
	_step_stardust(dt)

func _update_whale_pose_on_curve(curve: Curve3D, dist: float, dt: float) -> void:
	if curve == null or not is_instance_valid(_whale_root):
		return
	var total := curve.get_baked_length()
	if total < 0.1:
		return
	var d_clamped := clampf(dist, 0.0, total)
	var pos := curve.sample_baked(d_clamped)
	var d_back := maxf(0.0, d_clamped - 1.5)
	var d_ahead := minf(total, d_clamped + 1.5)
	if state == State.IDLE:
		d_back = fposmod(d_clamped - 1.5, total)
		d_ahead = fposmod(d_clamped + 1.5, total)
	var tan_v := curve.sample_baked(d_ahead) - curve.sample_baked(d_back)
	var fwd := tan_v.normalized() if tan_v.length_squared() > 0.0001 else _prev_fwd
	# Subtle graceful buoyancy bobbing.
	pos.y += sin(_swim_phase * 0.65) * 0.35

	var flat_prev := Vector3(_prev_fwd.x, 0.0, _prev_fwd.z).normalized() if Vector3(_prev_fwd.x, 0.0, _prev_fwd.z).length_squared() > 0.001 else Vector3.FORWARD
	var flat_cur := Vector3(fwd.x, 0.0, fwd.z).normalized() if Vector3(fwd.x, 0.0, fwd.z).length_squared() > 0.001 else flat_prev
	var yaw_delta := flat_prev.signed_angle_to(flat_cur, Vector3.UP)
	var turn_rate := clampf(yaw_delta / maxf(0.008, dt), -1.8, 1.8)
	_turn_smooth = lerpf(_turn_smooth, turn_rate, minf(1.0, dt * 4.5))
	_prev_fwd = fwd

	var look_dir := fwd
	if absf(look_dir.dot(Vector3.UP)) > 0.92:
		look_dir = flat_cur
	var base_basis := Basis.looking_at(look_dir, Vector3.UP)
	var roll_bank := clampf(-_turn_smooth * 0.34, -0.36, 0.36)
	_whale_root.global_position = pos
	_whale_root.global_basis = base_basis * Basis(Vector3.FORWARD, roll_bank)

func _animate_whale_limbs() -> void:
	# Sweeping gossamer pectoral fins.
	var flap := sin(_swim_phase * 0.85) * 0.24
	var sweep := cos(_swim_phase * 0.85) * 0.08
	if is_instance_valid(_fin_left):
		_fin_left.rotation = Vector3(sweep, 0.14, flap)
	if is_instance_valid(_fin_right):
		_fin_right.rotation = Vector3(sweep, -0.14, -flap)
	# 4-segment undulating whale tail + crescent fluke.
	for i in range(_tail_segs.size()):
		var seg := _tail_segs[i]
		if not is_instance_valid(seg):
			continue
		var amp := 0.13 + 0.045 * float(i)
		var pitch_w := sin(_swim_phase - float(i) * 0.72) * amp
		var yaw_w := clampf(_turn_smooth * 0.14, -0.22, 0.22)
		seg.rotation = Vector3(pitch_w, yaw_w, 0.0)

func _seat_world_pos() -> Vector3:
	if is_instance_valid(_seat_marker):
		return _seat_marker.global_position
	return get_whale_position() + Vector3.UP * 1.9

func _max_terrain_around(x: float, z: float, radius: float = 12.0) -> float:
	var m := _height(x, z)
	var diag := radius * 0.7071
	var offsets := [
		Vector2(radius, 0.0), Vector2(-radius, 0.0), Vector2(0.0, radius), Vector2(0.0, -radius),
		Vector2(diag, diag), Vector2(-diag, diag), Vector2(diag, -diag), Vector2(-diag, -diag),
	]
	for off in offsets:
		m = maxf(m, _height(x + off.x, z + off.y))
	return m

func _island_clearance_adjust(p: Vector3, allow_moon_dock: bool = false) -> Vector3:
	if allow_moon_dock and p.distance_to(dock_top) < 18.0:
		return p
	var out := p
	for isl in SKY_ISLAND_OBSTACLES:
		var c: Vector3 = isl.center
		var r: Vector2 = isl.r
		var rx := r.x + 14.0
		var rz := r.y + 14.0
		var dx := (out.x - c.x) / rx
		var dz := (out.z - c.z) / rz
		if dx * dx + dz * dz <= 1.0:
			if out.y >= c.y - 36.0 and out.y <= c.y + 14.0:
				out.y = maxf(out.y, c.y + 18.0)
	return out

func _build_idle_curve() -> void:
	# High panoramic sky ellipse over NE open sky strictly inside world bounds (x<=605, y=152..178m).
	var pts := PackedVector3Array([
		Vector3(554.0, 154.0, -320.0),
		Vector3(602.0, 162.0, -412.0),
		Vector3(604.0, 172.0, -532.0),
		Vector3(568.0, 178.0, -640.0),
		Vector3(484.0, 174.0, -576.0),
		Vector3(440.0, 160.0, -462.0),
		Vector3(476.0, 152.0, -345.0),
	])
	_idle_curve = Curve3D.new()
	_idle_curve.bake_interval = 1.5
	var n := pts.size()
	for i in range(n):
		var prev_p := pts[(i - 1 + n) % n]
		var next_p := pts[(i + 1) % n]
		var tan_v := (next_p - prev_p) * 0.24
		_idle_curve.add_point(pts[i], -tan_v, tan_v)
	_idle_curve.add_point(pts[0], -(pts[1] - pts[-1]) * 0.24, (pts[1] - pts[-1]) * 0.24)

func _build_ride_curve(going_up: bool) -> Curve3D:
	var h_bot := _hover_pos_for(true)
	var h_top := _hover_pos_for(false)
	if going_up:
		# Rapid vertical climb right off Qinglan Cliff, then high panoramic sky cruise strictly inside x <= 590m bounds!
		var pts := PackedVector3Array([
			h_bot,
			h_bot + Vector3(12.0, 26.0, -14.0),
			Vector3(566.0, maxf(88.0, dock_bottom.y + 54.0), -342.0),
			Vector3(588.0, 118.0, -422.0),
			Vector3(566.0, 146.0, -502.0),
			Vector3(552.0, 166.0, -568.0),
			Vector3(548.0, 164.0, -612.0),
			h_top,
		])
		return _build_cleared_curve(pts, 22.0, 6.0, 10.0, true)
	else:
		# High panoramic sky descent approaching h_bot cleanly inside x <= 590m bounds.
		var pts := PackedVector3Array([
			h_top,
			Vector3(556.0, 162.0, -582.0),
			Vector3(578.0, 144.0, -496.0),
			Vector3(590.0, 116.0, -408.0),
			Vector3(564.0, maxf(86.0, dock_bottom.y + 52.0), -332.0),
			h_bot + Vector3(12.0, 26.0, -14.0),
			h_bot,
		])
		return _build_cleared_curve(pts, 22.0, 10.0, 6.0, true)

func _build_cleared_curve(raw_pts: PackedVector3Array, min_agl: float, protect_start_m: float, protect_end_m: float, allow_moon_dock: bool = true) -> Curve3D:
	var pts := raw_pts.duplicate()
	var c := _make_smooth_curve(pts)
	if pts.size() < 3:
		return c
	for _iter in range(10):
		c = _make_smooth_curve(pts)
		var total := c.get_baked_length()
		if total < 1.0:
			break
		var step := 3.0
		var n_steps := maxi(4, int(ceil(total / step)))
		var any_lifted := false
		var lift_by_idx := {}
		for s_i in range(1, n_steps):
			var d := minf(total, float(s_i) * step)
			var sp := c.sample_baked(d)
			var terr := _max_terrain_around(sp.x, sp.z, 12.0)
			var in_end_zone := (d < protect_start_m) or (d > total - protect_end_m)
			var ramp := clampf(minf((d - protect_start_m) / 14.0, (total - protect_end_m - d) / 14.0), 0.0, 1.0)
			var req_y := _height(sp.x, sp.z) + 2.8
			if not in_end_zone:
				req_y = maxf(req_y, terr + lerpf(5.0, min_agl, ramp))
			if Vector2(sp.x - dock_bottom.x, sp.z - dock_bottom.z).length() < 26.0:
				req_y = maxf(req_y, dock_bottom.y + 2.5)
			var isl_sp := _island_clearance_adjust(sp, allow_moon_dock)
			req_y = maxf(req_y, isl_sp.y)
			if sp.y < req_y:
				var deficit := req_y - sp.y
				var best_idx := 1
				var best_d := INF
				for k in range(1, pts.size() - 1):
					var kd := Vector2(pts[k].x - sp.x, pts[k].z - sp.z).length()
					if kd < best_d:
						best_d = kd
						best_idx = k
				lift_by_idx[best_idx] = maxf(float(lift_by_idx.get(best_idx, 0.0)), deficit + 4.5)
				any_lifted = true
		if not any_lifted:
			break
		for k in lift_by_idx.keys():
			pts[int(k)].y += float(lift_by_idx[k])
	return _make_smooth_curve(pts)

func audit_sky_clearance() -> Dictionary:
	var min_agl_cruise := 9999.0
	var min_abs_y := 9999.0
	var violations: Array[Dictionary] = []
	var total_samples := 0
	var curves := [
		{"name": "idle", "curve": _idle_curve, "cruise_agl": 18.0, "end_agl": 18.0, "allow_dock": false},
		{"name": "ride_up", "curve": _build_ride_curve(true), "cruise_agl": 18.0, "end_agl": 2.2, "allow_dock": true},
		{"name": "ride_down", "curve": _build_ride_curve(false), "cruise_agl": 18.0, "end_agl": 2.2, "allow_dock": true},
	]
	for item in curves:
		var cv: Curve3D = item.curve
		if cv == null:
			continue
		var total := cv.get_baked_length()
		var n_s := maxi(4, int(ceil(total / 2.0)))
		var allow_dock := bool(item.allow_dock)
		for i in range(n_s + 1):
			var d := minf(total, float(i) * 2.0)
			var p := cv.sample_baked(d)
			total_samples += 1
			min_abs_y = minf(min_abs_y, p.y)
			var h_center := _height(p.x, p.z)
			var agl := p.y - h_center
			var is_end := allow_dock and (d < 18.0 or d > total - 18.0)
			if is_end:
				if agl < float(item.end_agl) or p.y < -1.0:
					violations.append({"curve": item.name, "d": snappedf(d, 0.1), "pos": str(p), "agl": snappedf(agl, 0.2), "end_zone": true})
			else:
				min_agl_cruise = minf(min_agl_cruise, agl)
				if agl < float(item.cruise_agl):
					violations.append({"curve": item.name, "d": snappedf(d, 0.1), "pos": str(p), "agl": snappedf(agl, 0.2), "reason": "low_agl"})
			var adj := _island_clearance_adjust(p, allow_dock)
			if adj.y > p.y + 0.1:
				violations.append({"curve": item.name, "d": snappedf(d, 0.1), "pos": str(p), "req_y": snappedf(adj.y, 0.1), "reason": "island_clip"})
			if p.x > 618.0 or p.z < -700.0:
				violations.append({"curve": item.name, "d": snappedf(d, 0.1), "pos": str(p), "reason": "near_world_bounds"})
	return {
		"samples": total_samples,
		"min_agl_cruise_m": snappedf(min_agl_cruise, 0.2),
		"min_abs_y": snappedf(min_abs_y, 0.2),
		"violations": violations.slice(0, 12),
	}

func _build_route_preview() -> void:
	var c := _build_ride_curve(true)
	var total := c.get_baked_length()
	_route_preview.clear()
	for i in range(25):
		_route_preview.append(c.sample_baked(total * float(i) / 24.0))

func _make_smooth_curve(pts: PackedVector3Array) -> Curve3D:
	var c := Curve3D.new()
	c.bake_interval = 1.0
	for i in range(pts.size()):
		if i == 0:
			c.add_point(pts[0], Vector3.ZERO, (pts[1] - pts[0]) * 0.30)
		elif i == pts.size() - 1:
			c.add_point(pts[i], (pts[i - 1] - pts[i]) * 0.30, Vector3.ZERO)
		else:
			var prev_seg := pts[i] - pts[i - 1]
			var next_seg := pts[i + 1] - pts[i]
			var dir := (pts[i + 1] - pts[i - 1]).normalized()
			var h_len := minf(prev_seg.length(), next_seg.length()) * 0.28
			var in_vec := -dir * h_len
			var out_vec := dir * h_len
			var min_in_y := minf(pts[i - 1].y, pts[i].y) - pts[i].y
			if in_vec.y < min_in_y:
				in_vec.y = min_in_y
			var min_out_y := minf(pts[i].y, pts[i + 1].y) - pts[i].y
			if out_vec.y < min_out_y:
				out_vec.y = min_out_y
			c.add_point(pts[i], in_vec, out_vec)
	return c

func _build_ground_station() -> void:
	var b := MeshLib.new()
	var mat_stone := _make_mat(Color("#7f8b85"), 0.84)
	var mat_jade := _make_mat(Color("#3b7974"), 0.64)
	var mat_wood := _make_mat(Color("#695141"), 0.78)
	var mat_bronze := _make_mat(Color("#8c734b"), 0.42)
	var mat_gold := _make_glow_mat(Color("#f4df9a"), Color("#dfb758"), 0.85)
	var mat_rune := _make_glow_mat(Color("#88c8ff"), Color("#56a8ff"), 1.55)

	# 8x8m cantilevered stone viewing deck grounded cleanly into Azure Cliff.
	_add_solid_box(b, "stone", dock_bottom + Vector3(0.0, -1.90, 0.0), Vector3(8.0, 3.80, 8.0), Basis.IDENTITY)
	# Decorative jade border trim flush on top surface.
	b.begin("jade")
	b.ring(dock_bottom + Vector3(0.0, 0.03, 0.3), Vector3.UP, 2.55, 0.12, 32, 5)
	b.begin("rune")
	b.ring(dock_bottom + Vector3(0.0, 0.04, 0.3), Vector3.UP, 1.75, 0.06, 28, 5)

	# West approach ramp to Azure Cliff coastal road (x = -4.0 -> -8.8).
	var w_h := _height(dock_bottom.x - 8.8, dock_bottom.z)
	var w_drop := clampf(dock_bottom.y - (w_h - 0.12), 0.15, 2.8)
	var w_roll := atan2(w_drop, 4.8)
	_add_solid_box(b, "stone", dock_bottom + Vector3(-6.3, -w_drop * 0.5 - 0.42, 0.0), Vector3(5.0, 0.85, 4.2), Basis(Vector3.BACK, w_roll))

	# South approach ramp (z = +4.0 -> +8.8).
	var s_h := _height(dock_bottom.x, dock_bottom.z + 8.8)
	var s_drop := clampf(dock_bottom.y - (s_h - 0.12), 0.15, 2.8)
	var s_pitch := atan2(s_drop, 4.8)
	_add_solid_box(b, "stone", dock_bottom + Vector3(0.0, -s_drop * 0.5 - 0.42, 6.3), Vector3(4.2, 0.85, 5.0), Basis(Vector3.RIGHT, s_pitch))

	# Low open stone coastal curbs on East & North outer rims (protecting cliff edge while keeping ocean view open).
	_add_solid_box(b, "jade", dock_bottom + Vector3(3.84, 0.42, 0.0), Vector3(0.28, 0.84, 7.6), Basis.IDENTITY)
	for sx in [-2.6, 2.6]:
		_add_solid_box(b, "jade", dock_bottom + Vector3(sx, 0.42, -3.84), Vector3(2.4, 0.84, 0.28), Basis.IDENTITY)

	# Ancient Bronze Bell Pavilion Frame at north-center of viewing deck.
	var bell_base := dock_bottom + Vector3(0.0, 0.0, -2.55)
	_add_solid_box(b, "stone", bell_base + Vector3(0.0, 0.30, 0.0), Vector3(2.8, 0.60, 1.5), Basis.IDENTITY)
	b.begin("rune")
	b.box(Transform3D(Basis.IDENTITY, bell_base + Vector3(0.0, 0.63, 0.0)), Vector3(2.2, 0.06, 1.1))
	for sx in [-1.15, 1.15]:
		_add_solid_box(b, "wood", bell_base + Vector3(sx, 1.95, 0.0), Vector3(0.24, 3.1, 0.24), Basis.IDENTITY)
	b.begin("bronze")
	b.beam(bell_base + Vector3(-1.45, 3.35, 0.0), bell_base + Vector3(1.45, 3.35, 0.0), 0.22)
	b.begin("jade")
	b.gable_roof(bell_base + Vector3(0.0, 3.45, 0.0), 3.3, 1.9, 0.72, 0.35)
	b.begin("gold")
	b.beam(bell_base + Vector3(-1.7, 3.48, 0.95), bell_base + Vector3(1.7, 3.48, 0.95), 0.06)
	b.beam(bell_base + Vector3(-1.7, 3.48, -0.95), bell_base + Vector3(1.7, 3.48, -0.95), 0.06)

	var mi := MeshInstance3D.new()
	mi.name = "WhaleGroundStation"
	mi.mesh = b.build({
		"stone": mat_stone, "jade": mat_jade, "wood": mat_wood,
		"bronze": mat_bronze, "gold": mat_gold, "rune": mat_rune
	})
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	add_child(mi)

	_bell_bottom_pivot = _spawn_hanging_bell(bell_base + Vector3(0.0, 3.25, 0.0), mat_bronze, mat_rune, "BronzeBellPivotBottom")
	var br := _make_beacon_ring(dock_bottom + Vector3(0.0, 0.24, 0.3), 2.35, Color("#88b8ff"))
	_beacon_rings.append(br)
	_add_label(dock_bottom + Vector3(0.0, 4.75, -2.55), "唤鲸古钟 · 乘星海云鲸登望月屿  [Y / E]")

func _build_sky_station() -> void:
	var b := MeshLib.new()
	var mat_rock := _make_mat(Color("#6b7873"), 0.88)
	var mat_stone := _make_mat(Color("#b6c4be"), 0.78)
	var mat_jade := _make_mat(Color("#3d827a"), 0.62)
	var mat_wood := _make_mat(Color("#695141"), 0.78)
	var mat_bronze := _make_mat(Color("#8c734b"), 0.42)
	var mat_gold := _make_glow_mat(Color("#f4df9a"), Color("#dfb758"), 0.85)
	var mat_rune := _make_glow_mat(Color("#88c8ff"), Color("#56a8ff"), 1.55)

	# 9x9m Jade & Stone Sky Dais at dock_top (528.0, 146.15, -618.0).
	_add_solid_box(b, "stone", dock_top + Vector3(0.0, -0.26, 0.0), Vector3(9.0, 0.52, 9.0), Basis.IDENTITY)
	# Grounded floating rocky underside tiers.
	b.begin("rock")
	b.box(Transform3D(Basis.IDENTITY, dock_top + Vector3(0.0, -1.45, 0.0)), Vector3(7.2, 1.9, 7.2))
	b.box(Transform3D(Basis.IDENTITY, dock_top + Vector3(0.0, -3.15, 0.0)), Vector3(4.6, 1.8, 4.6))
	b.box(Transform3D(Basis.IDENTITY, dock_top + Vector3(0.0, -4.65, 0.0)), Vector3(2.2, 1.4, 2.2))

	b.begin("jade")
	b.ring(dock_top + Vector3(0.0, 0.03, 0.0), Vector3.UP, 3.1, 0.14, 36, 5)
	b.begin("rune")
	b.ring(dock_top + Vector3(0.0, 0.04, 0.0), Vector3.UP, 2.0, 0.07, 32, 5)

	# Perimeter rails on North & South edges of dais, leaving West bridge open and East whale rim framed.
	for sz in [-4.36, 4.36]:
		_add_solid_box(b, "jade", dock_top + Vector3(0.0, 0.48, sz), Vector3(8.6, 0.96, 0.22), Basis.IDENTITY)
		b.begin("gold")
		b.beam(dock_top + Vector3(-4.3, 0.99, sz), dock_top + Vector3(4.3, 0.99, sz), 0.06)
	# Twin golden beacon pillars framing the East whale boarding edge.
	for sz in [-3.4, 3.4]:
		_add_solid_box(b, "jade", dock_top + Vector3(4.25, 1.65, sz), Vector3(0.32, 3.3, 0.32), Basis.IDENTITY)
		b.begin("rune")
		b.box(Transform3D(Basis.IDENTITY, dock_top + Vector3(4.25, 3.48, sz)), Vector3(0.42, 0.36, 0.42))

	# 4.2m wide railed bridge seamlessly joining Moon east rim (520, 146, -618) -> dais west edge (523.5, 146.15, -618).
	var br_a := Vector3(519.2, 146.0, -618.0)
	var br_b := Vector3(523.6, 146.15, -618.0)
	var br_mid := (br_a + br_b) * 0.5
	var br_len := br_a.distance_to(br_b) + 0.4
	var br_slope := atan2(br_b.y - br_a.y, br_b.x - br_a.x)
	var br_basis := Basis(Vector3.BACK, br_slope)
	_add_solid_box(b, "jade", br_mid + Vector3.DOWN * 0.18, Vector3(br_len, 0.36, 4.2), br_basis)
	for sz in [-2.02, 2.02]:
		_add_solid_box(b, "jade", br_mid + Vector3(0.0, 0.48, sz), Vector3(br_len, 0.96, 0.18), br_basis)
		b.begin("gold")
		b.beam(br_a + Vector3(0.0, 0.99, sz), br_b + Vector3(0.0, 0.99, sz), 0.06)
	# Shoulder curbs on dais west edge outside the 4.2m bridge opening.
	for sz_pair in [[-4.36, -2.02], [2.02, 4.36]]:
		var mz := (float(sz_pair[0]) + float(sz_pair[1])) * 0.5
		var d := absf(float(sz_pair[1]) - float(sz_pair[0]))
		_add_solid_box(b, "jade", dock_top + Vector3(-4.36, 0.48, mz), Vector3(0.22, 0.96, d), Basis.IDENTITY)

	# Return Whale Bell frame at SE corner of dais (clear of 云礁支径 along z=-620).
	var bell_top_base := dock_top + Vector3(2.2, 0.0, 2.7)
	_add_solid_box(b, "stone", bell_top_base + Vector3(0.0, 0.28, 0.0), Vector3(2.4, 0.56, 1.3), Basis.IDENTITY)
	b.begin("rune")
	b.box(Transform3D(Basis.IDENTITY, bell_top_base + Vector3(0.0, 0.58, 0.0)), Vector3(1.9, 0.06, 0.95))
	for sx in [-0.95, 0.95]:
		_add_solid_box(b, "wood", bell_top_base + Vector3(sx, 1.85, 0.0), Vector3(0.22, 2.9, 0.22), Basis.IDENTITY)
	b.begin("bronze")
	b.beam(bell_top_base + Vector3(-1.25, 3.15, 0.0), bell_top_base + Vector3(1.25, 3.15, 0.0), 0.20)
	b.begin("jade")
	b.gable_roof(bell_top_base + Vector3(0.0, 3.25, 0.0), 2.9, 1.7, 0.65, 0.30)

	var mi := MeshInstance3D.new()
	mi.name = "WhaleSkyDais"
	mi.mesh = b.build({
		"rock": mat_rock, "stone": mat_stone, "jade": mat_jade, "wood": mat_wood,
		"bronze": mat_bronze, "gold": mat_gold, "rune": mat_rune
	})
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	add_child(mi)

	_bell_top_pivot = _spawn_hanging_bell(bell_top_base + Vector3(0.0, 3.05, 0.0), mat_bronze, mat_rune, "BronzeBellPivotTop")
	var br := _make_beacon_ring(dock_top + Vector3(0.0, 0.24, 0.0), 2.75, Color("#88b8ff"))
	_beacon_rings.append(br)
	_add_label(bell_top_base + Vector3(0.0, 4.45, 0.0), "返程唤鲸钟 · 乘云鲸返青岚东崖  [Y / E]")

func _spawn_hanging_bell(hang_pos: Vector3, mat_bronze: StandardMaterial3D, mat_rune: StandardMaterial3D, pivot_name: String = "BronzeBellPivot") -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	pivot.position = hang_pos
	add_child(pivot)

	var bb := MeshLib.new()
	bb.begin("bronze")
	bb.cylinder(Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.45, 0.0), 0.06, 8)
	bb.cylinder(Vector3(0.0, -0.42, 0.0), Vector3(0.0, -1.25, 0.0), 0.44, 14)
	bb.cylinder(Vector3(0.0, -1.18, 0.0), Vector3(0.0, -1.52, 0.0), 0.56, 14)
	bb.begin("rune")
	bb.ring(Vector3(0.0, -0.95, 0.0), Vector3.UP, 0.46, 0.045, 24, 5)
	bb.ring(Vector3(0.0, -1.46, 0.0), Vector3.UP, 0.56, 0.05, 24, 5)

	var mi := MeshInstance3D.new()
	mi.mesh = bb.build({"bronze": mat_bronze, "rune": mat_rune})
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	pivot.add_child(mi)
	return pivot

func _spawn_bell_pulse(at: Vector3) -> void:
	var tor := TorusMesh.new()
	tor.inner_radius = 0.7
	tor.outer_radius = 0.95
	tor.rings = 28
	tor.ring_segments = 6
	var mat := _make_glow_mat(Color("#a8dcff"), Color("#6bbcff"), 1.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.85
	var mi := MeshInstance3D.new()
	mi.mesh = tor
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	add_child(mi)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(14.0, 14.0, 14.0), 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 1.4)
	tw.chain().tween_callback(mi.queue_free)

func _build_whale_visual() -> void:
	# Custom Fresnel Stardust Shader (strictly NO 'return' in fragment shader!).
	var body_sh := Shader.new()
	body_sh.code = """
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque;
uniform float night_boost = 0.0;
void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.15);
	float belly = smoothstep(0.35, -0.55, NORMAL.y);
	vec3 deep_col = vec3(0.09, 0.30, 0.56);
	vec3 aqua_col = vec3(0.36, 0.84, 0.94);
	vec3 rim_col = vec3(0.68, 0.94, 1.0);
	vec2 st_uv = UV * vec2(14.0, 22.0) + vec2(0.0, -TIME * 0.45);
	float star_field = sin(st_uv.x * 5.7 + sin(st_uv.y * 4.3)) * cos(st_uv.y * 6.1 + cos(st_uv.x * 3.9));
	float stars = smoothstep(0.82, 0.97, star_field);
	float shimmer = 0.5 + 0.5 * sin(TIME * 2.4 + UV.y * 12.0);
	vec3 base_c = mix(deep_col, aqua_col, belly * 0.65 + shimmer * 0.15);
	base_c = mix(base_c, rim_col, fres * 0.72);
	ALBEDO = base_c;
	ROUGHNESS = 0.28;
	METALLIC = 0.12;
	float em_gain = mix(0.65, 1.65, clamp(night_boost, 0.0, 1.0));
	EMISSION = (base_c * (0.45 + 0.55 * fres) + vec3(0.95, 0.96, 1.0) * stars * 1.15) * em_gain;
	ALPHA = clamp(0.76 + 0.20 * fres + 0.04 * stars, 0.72, 0.96);
}
"""
	_whale_body_mat = ShaderMaterial.new()
	_whale_body_mat.shader = body_sh

	var fin_sh := Shader.new()
	fin_sh.code = """
shader_type spatial;
render_mode cull_disabled, blend_mix, unshaded;
uniform float night_boost = 0.0;
void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.6);
	float flow = 0.5 + 0.5 * sin(UV.x * 16.0 - TIME * 2.8 + UV.y * 8.0);
	vec3 c_inner = vec3(0.28, 0.74, 0.96);
	vec3 c_edge = vec3(0.78, 0.96, 1.0);
	float boost = mix(0.95, 1.75, clamp(night_boost, 0.0, 1.0));
	ALBEDO = mix(c_inner, c_edge, clamp(fres * 0.65 + flow * 0.35, 0.0, 1.0)) * boost;
	ALPHA = clamp(0.36 + 0.36 * fres + 0.16 * flow, 0.30, 0.86);
}
"""
	_whale_fin_mat = ShaderMaterial.new()
	_whale_fin_mat.shader = fin_sh

	var mat_jade := _make_glow_mat(Color("#58c9b8"), Color("#36b5a4"), 0.55)
	var mat_gold := _make_glow_mat(Color("#fce8a4"), Color("#e8c45e"), 1.25)
	var mat_eye := _make_glow_mat(Color("#fff8d6"), Color("#ffe894"), 2.1)

	_whale_root = Node3D.new()
	_whale_root.name = "StarlightCloudWhale"
	add_child(_whale_root)

	# 1. Streamlined sculpted head & dorsal torso (-Z forward: z = -6.0 .. +1.9).
	var body_rings := [
		{"z": -6.0, "rx": 0.22, "ry": 0.18, "cy": 0.12},
		{"z": -5.2, "rx": 1.15, "ry": 0.88, "cy": 0.25},
		{"z": -3.8, "rx": 1.85, "ry": 1.48, "cy": 0.30},
		{"z": -2.2, "rx": 2.12, "ry": 1.72, "cy": 0.22},
		{"z": -0.4, "rx": 1.92, "ry": 1.56, "cy": 0.14},
		{"z": 1.8,  "rx": 1.32, "ry": 1.12, "cy": 0.06},
	]
	var body_mi := MeshInstance3D.new()
	body_mi.name = "WhaleBody"
	body_mi.mesh = _build_loft_mesh(body_rings, 18)
	body_mi.material_override = _whale_body_mat
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_mi.visibility_range_end = 980.0
	body_mi.set_meta("_batch2_sky_done", true)
	body_mi.set_meta("b3_mi_done", true)
	body_mi.set_meta("b4_done", true)
	_whale_root.add_child(body_mi)

	# Star-eyes, golden brow crown, dorsal crest & Lotus-Jade Saddle Seat.
	var dec := MeshLib.new()
	dec.begin("jade")
	dec.disc(Vector3(0.0, 1.80, -1.05), 1.05, 0.16, 16)
	dec.ring(Vector3(0.0, 1.92, -1.05), Vector3.UP, 1.05, 0.10, 24, 5)
	dec.begin("gold")
	dec.ring(Vector3(0.0, 1.98, -1.05), Vector3.UP, 0.72, 0.06, 20, 5)
	# Lotus petal backrest arc behind saddle.
	for k in range(-2, 3):
		var a := float(k) * 0.36
		var pp := Vector3(sin(a) * 0.92, 2.22, -1.05 + cos(a) * 0.92)
		dec.box(Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -0.35), pp), Vector3(0.32, 0.52, 0.08))
	# Celestial golden brow crest along head.
	dec.beam(Vector3(0.0, 1.38, -4.6), Vector3(0.0, 1.96, -2.5), 0.10)
	dec.begin("eye")
	for sx in [-1.52, 1.52]:
		dec.disc(Vector3(sx, 0.32, -4.25), 0.24, 0.14, 10)
	var dec_mi := MeshInstance3D.new()
	dec_mi.name = "WhaleSaddleAndCrest"
	dec_mi.mesh = dec.build({"jade": mat_jade, "gold": mat_gold, "eye": mat_eye})
	dec_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dec_mi.visibility_range_end = 980.0
	dec_mi.set_meta("_batch2_sky_done", true)
	dec_mi.set_meta("b3_mi_done", true)
	dec_mi.set_meta("b4_done", true)
	_whale_root.add_child(dec_mi)

	_seat_marker = Node3D.new()
	_seat_marker.name = "WhaleSeatMarker"
	_seat_marker.position = Vector3(0.0, 1.92, -1.05)
	_whale_root.add_child(_seat_marker)

	# 2. Wide sweeping translucent pectoral fins.
	_fin_left = Node3D.new()
	_fin_left.position = Vector3(-1.85, -0.10, -2.1)
	_whale_root.add_child(_fin_left)
	var fl_mi := MeshInstance3D.new()
	fl_mi.mesh = _build_pectoral_fin_mesh(-1.0)
	fl_mi.material_override = _whale_fin_mat
	fl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fl_mi.visibility_range_end = 980.0
	fl_mi.set_meta("_batch2_sky_done", true)
	fl_mi.set_meta("b3_mi_done", true)
	fl_mi.set_meta("b4_done", true)
	_fin_left.add_child(fl_mi)

	_fin_right = Node3D.new()
	_fin_right.position = Vector3(1.85, -0.10, -2.1)
	_whale_root.add_child(_fin_right)
	var fr_mi := MeshInstance3D.new()
	fr_mi.mesh = _build_pectoral_fin_mesh(1.0)
	fr_mi.material_override = _whale_fin_mat
	fr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fr_mi.visibility_range_end = 980.0
	fr_mi.set_meta("_batch2_sky_done", true)
	fr_mi.set_meta("b3_mi_done", true)
	fr_mi.set_meta("b4_done", true)
	_fin_right.add_child(fr_mi)

	# 3. 4-segment articulated undulating tail + wide crescent fluke!
	var tail_specs := [
		{"len": 2.3, "r0x": 1.30, "r0y": 1.10, "r1x": 0.92, "r1y": 0.80},
		{"len": 2.1, "r0x": 0.90, "r0y": 0.78, "r1x": 0.62, "r1y": 0.54},
		{"len": 1.9, "r0x": 0.60, "r0y": 0.52, "r1x": 0.38, "r1y": 0.34},
		{"len": 1.7, "r0x": 0.36, "r0y": 0.32, "r1x": 0.22, "r1y": 0.18},
	]
	var parent_node: Node3D = _whale_root
	var attach_z := 1.65
	for i in range(tail_specs.size()):
		var ts: Dictionary = tail_specs[i]
		var seg := Node3D.new()
		seg.name = "WhaleTailSeg_%d" % i
		seg.position = Vector3(0.0, 0.0, attach_z)
		parent_node.add_child(seg)
		var seg_rings := [
			{"z": -0.15, "rx": float(ts.r0x), "ry": float(ts.r0y), "cy": 0.0},
			{"z": float(ts.len) * 0.5, "rx": lerpf(float(ts.r0x), float(ts.r1x), 0.5), "ry": lerpf(float(ts.r0y), float(ts.r1y), 0.5), "cy": 0.0},
			{"z": float(ts.len) + 0.10, "rx": float(ts.r1x), "ry": float(ts.r1y), "cy": 0.0},
		]
		var seg_mi := MeshInstance3D.new()
		seg_mi.mesh = _build_loft_mesh(seg_rings, 14)
		seg_mi.material_override = _whale_body_mat
		seg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg_mi.visibility_range_end = 980.0
		seg_mi.set_meta("_batch2_sky_done", true)
		seg_mi.set_meta("b3_mi_done", true)
		seg_mi.set_meta("b4_done", true)
		seg.add_child(seg_mi)

		# Attach sweeping crescent fluke onto the final tail segment!
		if i == tail_specs.size() - 1:
			var fluke_mi := MeshInstance3D.new()
			fluke_mi.name = "WhaleCrescentFluke"
			fluke_mi.mesh = _build_crescent_fluke_mesh()
			fluke_mi.material_override = _whale_fin_mat
			fluke_mi.position = Vector3(0.0, 0.0, float(ts.len))
			fluke_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fluke_mi.visibility_range_end = 980.0
			fluke_mi.set_meta("_batch2_sky_done", true)
			fluke_mi.set_meta("b3_mi_done", true)
			fluke_mi.set_meta("b4_done", true)
			seg.add_child(fluke_mi)

		_tail_segs.append(seg)
		parent_node = seg
		attach_z = float(ts.len)

func _build_loft_mesh(rings: Array, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_rings := rings.size()
	for r in range(n_rings - 1):
		var a: Dictionary = rings[r]
		var b: Dictionary = rings[r + 1]
		var va := float(r) / float(n_rings - 1)
		var vb := float(r + 1) / float(n_rings - 1)
		for s in range(segs):
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			var ang0 := u0 * TAU
			var ang1 := u1 * TAU
			var p00 := Vector3(cos(ang0) * float(a.rx), float(a.cy) + sin(ang0) * float(a.ry), float(a.z))
			var p10 := Vector3(cos(ang1) * float(a.rx), float(a.cy) + sin(ang1) * float(a.ry), float(a.z))
			var p01 := Vector3(cos(ang0) * float(b.rx), float(b.cy) + sin(ang0) * float(b.ry), float(b.z))
			var p11 := Vector3(cos(ang1) * float(b.rx), float(b.cy) + sin(ang1) * float(b.ry), float(b.z))
			st.set_uv(Vector2(u0, va)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, vb)); st.add_vertex(p11)
			st.set_uv(Vector2(u1, va)); st.add_vertex(p10)
			st.set_uv(Vector2(u0, va)); st.add_vertex(p00)
			st.set_uv(Vector2(u0, vb)); st.add_vertex(p01)
			st.set_uv(Vector2(u1, vb)); st.add_vertex(p11)
	st.generate_normals()
	st.index()
	return st.commit()

func _build_pectoral_fin_mesh(side_sign: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Swept streamlined wing-fin extending along side_sign * +X and slightly back (+Z).
	var p_root_f := Vector3(0.0, 0.12, -1.1)
	var p_root_b := Vector3(0.0, -0.05, 1.2)
	var p_mid_f := Vector3(side_sign * 2.4, 0.08, 0.15)
	var p_mid_b := Vector3(side_sign * 2.1, -0.10, 1.85)
	var p_tip := Vector3(side_sign * 5.2, -0.18, 2.55)
	var p_ridge := Vector3(side_sign * 1.4, 0.24, 0.35)
	var tris := [
		[p_root_f, p_mid_f, p_ridge],
		[p_root_f, p_ridge, p_root_b],
		[p_ridge, p_mid_f, p_mid_b],
		[p_ridge, p_mid_b, p_root_b],
		[p_mid_f, p_tip, p_mid_b],
	]
	for t in tris:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var c: Vector3 = t[2]
		if side_sign < 0.0:
			var tmp := b
			b = c
			c = tmp
		for v in [a, b, c]:
			st.set_uv(Vector2(absf(v.x) / 5.2, (v.z + 1.2) / 3.8))
			st.add_vertex(v)
	st.generate_normals()
	st.index()
	return st.commit()

func _build_crescent_fluke_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root := Vector3(0.0, 0.0, -0.1)
	var notch := Vector3(0.0, 0.0, 1.15)
	for s in [-1.0, 1.0]:
		var mid_f := Vector3(s * 1.65, 0.08, 0.65)
		var mid_b := Vector3(s * 1.35, -0.04, 1.65)
		var tip := Vector3(s * 3.35, 0.04, 2.25)
		var tris := [
			[root, mid_f, notch],
			[mid_f, mid_b, notch],
			[mid_f, tip, mid_b],
		]
		for t in tris:
			var a: Vector3 = t[0]
			var b: Vector3 = t[1]
			var c: Vector3 = t[2]
			if s < 0.0:
				var tmp := b
				b = c
				c = tmp
			for v in [a, b, c]:
				st.set_uv(Vector2(absf(v.x) / 3.4, v.z / 2.4))
				st.add_vertex(v)
	st.generate_normals()
	st.index()
	return st.commit()

func _build_stardust_trail() -> void:
	var mote := SphereMesh.new()
	mote.radius = 0.24
	mote.height = 0.48
	mote.radial_segments = 6
	mote.rings = 3
	_stardust_mm = MultiMesh.new()
	_stardust_mm.transform_format = MultiMesh.TRANSFORM_3D
	_stardust_mm.mesh = mote
	_stardust_mm.instance_count = STARDUST_COUNT

	_stardust_pos.resize(STARDUST_COUNT)
	_stardust_vel.resize(STARDUST_COUNT)
	_stardust_age.resize(STARDUST_COUNT)
	for i in range(STARDUST_COUNT):
		_stardust_pos[i] = Vector3(535.0, 138.0, -455.0)
		_stardust_vel[i] = Vector3.ZERO
		_stardust_age[i] = 99.0
		_stardust_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), _stardust_pos[i]))

	var mat := _make_glow_mat(Color("#a8e6ff"), Color("#6ad0ff"), 1.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.72

	_stardust_mmi = MultiMeshInstance3D.new()
	_stardust_mmi.name = "WhaleStardustTrail"
	_stardust_mmi.multimesh = _stardust_mm
	_stardust_mmi.material_override = mat
	_stardust_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stardust_mmi.visibility_range_end = 900.0
	_stardust_mmi.extra_cull_margin = 60.0
	_stardust_mmi.set_meta("_batch2_sky_done", true)
	_stardust_mmi.set_meta("b3_mi_done", true)
	_stardust_mmi.set_meta("b4_done", true)
	add_child(_stardust_mmi)

func _step_stardust(dt: float) -> void:
	if _stardust_mm == null or not is_instance_valid(_whale_root):
		return
	var emit_interval := 0.055 if state == State.RIDING else 0.11
	_stardust_emit_accum += dt
	if _stardust_emit_accum >= emit_interval:
		_stardust_emit_accum = 0.0
		var tail_origin := _whale_root.global_position - _prev_fwd * 4.5
		var spread := Vector3(sin(_phase * 11.3) * 2.2, cos(_phase * 7.7) * 1.1, cos(_phase * 9.1) * 2.2)
		_stardust_pos[_stardust_cursor] = tail_origin + spread
		_stardust_vel[_stardust_cursor] = Vector3(sin(_phase * 5.1) * 0.6, 0.55, cos(_phase * 4.3) * 0.6)
		_stardust_age[_stardust_cursor] = 0.0
		_stardust_cursor = (_stardust_cursor + 1) % STARDUST_COUNT

	var life := 3.4
	for i in range(STARDUST_COUNT):
		var a := _stardust_age[i]
		if a >= life:
			continue
		a += dt
		_stardust_age[i] = a
		if a >= life:
			_stardust_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), _stardust_pos[i]))
			continue
		_stardust_pos[i] += _stardust_vel[i] * dt
		var s := sin((a / life) * PI) * (1.25 if state == State.RIDING else 0.95)
		_stardust_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), _stardust_pos[i]))

func _add_solid_box(builder: RefCounted, mat_key: String, p: Vector3, size: Vector3, basis: Basis) -> void:
	builder.begin(mat_key)
	builder.box(Transform3D(basis, p), size)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = Transform3D(basis, p)
	_body.add_child(cs)

func _make_beacon_ring(p: Vector3, radius: float, col: Color) -> MeshInstance3D:
	var tor := TorusMesh.new()
	tor.inner_radius = radius - 0.10
	tor.outer_radius = radius + 0.04
	tor.rings = 28
	tor.ring_segments = 6
	var mat := _make_glow_mat(col, col, 1.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.65
	var mi := MeshInstance3D.new()
	mi.mesh = tor
	mi.material_override = mat
	mi.position = p
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	add_child(mi)
	return mi

func _add_label(p: Vector3, words: String) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = 52
	label.pixel_size = 0.0030
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.visibility_range_begin = 2.0
	label.visibility_range_end = 105.0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
	label.global_position = p

func _height(x: float, z: float) -> float:
	if layer != null and layer.get("world") != null:
		return float(layer.world.call("height_at", x, z))
	return 35.0

func _make_mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _make_glow_mat(col: Color, emit: Color, energy: float) -> StandardMaterial3D:
	var m := _make_mat(col, 0.35)
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = energy
	return m

func _build_audio() -> void:
	_audio_bell = AudioStreamPlayer.new()
	_audio_bell.name = "WhaleBellSFX"
	add_child(_audio_bell)
	_audio_whale = AudioStreamPlayer.new()
	_audio_whale.name = "WhaleCallSFX"
	add_child(_audio_whale)

func _play_bell_sfx(db: float) -> void:
	if _snd_bell == null:
		_snd_bell = _synth_bronze_bell(1.85)
	if is_instance_valid(_audio_bell) and _snd_bell != null:
		_audio_bell.stream = _snd_bell
		_audio_bell.volume_db = db
		_audio_bell.play()

func _play_whale_sfx(db: float) -> void:
	if _snd_whale_call == null:
		_snd_whale_call = _synth_whale_call(2.15)
	if is_instance_valid(_audio_whale) and _snd_whale_call != null:
		_audio_whale.stream = _snd_whale_call
		_audio_whale.volume_db = db
		_audio_whale.play()

func _play_arrive_sfx(db: float) -> void:
	if _snd_arrive == null:
		_snd_arrive = _synth_bronze_bell(1.10)
	if is_instance_valid(_audio_bell) and _snd_arrive != null:
		_audio_bell.stream = _snd_arrive
		_audio_bell.volume_db = db
		_audio_bell.play()

func _synth_bronze_bell(dur: float) -> AudioStreamWAV:
	# Ancient resonant bronze temple bell (fundamental + slightly inharmonic shimmer overtones).
	var rate := 22050
	var count := maxi(1, int(dur * float(rate)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var partials := [
		[196.0, 0.42, 1.4],
		[392.0, 0.24, 2.0],
		[587.3, 0.16, 2.8],
		[790.0, 0.10, 3.8],
		[1174.6, 0.08, 5.2],
	]
	for i in range(count):
		var t := float(i) / float(rate)
		var attack := minf(1.0, t / 0.012)
		var sig := 0.0
		for p in partials:
			sig += sin(TAU * float(p[0]) * t) * float(p[1]) * exp(-t * float(p[2]))
		# Slow bronze beat modulation
		sig *= (0.86 + 0.14 * sin(TAU * 2.4 * t)) * attack
		pcm.encode_s16(i * 2, clampi(int(sig * 21000.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = rate
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = pcm
	return wav

func _synth_whale_call(dur: float) -> AudioStreamWAV:
	# Ethereal resonant whale song: deep sweeping harmonic vocalization with gentle tail shimmer.
	var rate := 22050
	var count := maxi(1, int(dur * float(rate)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var phase1 := 0.0
	var phase2 := 0.0
	var phase3 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var u := t / dur
		var env := sin(PI * clampf(u, 0.0, 1.0)) * exp(-u * 0.75)
		# Melodic whale pitch arch: 138 Hz -> 228 Hz -> 122 Hz
		var f0 := 138.0 + 90.0 * sin(u * PI * 1.15) - 22.0 * u
		var dt := 1.0 / float(rate)
		phase1 += TAU * f0 * dt
		phase2 += TAU * (f0 * 2.0) * dt
		phase3 += TAU * (f0 * 3.01) * dt
		var sig := (sin(phase1) * 0.56 + sin(phase2) * 0.28 + sin(phase3) * 0.16) * env
		pcm.encode_s16(i * 2, clampi(int(sig * 19500.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = rate
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = pcm
	return wav
