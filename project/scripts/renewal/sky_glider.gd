extends Node3D
## Sky glider + 3-stage Light Pillar bounce relay system (Conn 2) and island edge return pads.
## Dual-mode access from North Mountain cliff shoulder (56, h, -373) to NW Sky Terrace (402.5, 138.05, -532):
##   1) On-foot Light Pillar Relay: step into Stage 0..3 glowing pillars (or ground pillar bases)
##      to launch along exhilarating spirit-wind arcs onto elevated relay sky platforms all the way up.
##   2) Free Glider + Strong Thermals: launch from North Mountain deck, W cruises smoothly without
##      extra sink, each thermal lifts reliably to 155m+ so even straight W-flight reaches the island.

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")

const NORTH_MTN_XZ := Vector2(56.0, -373.0)
const TARGET_WEST_ISLAND := Vector3(402.5, 138.05, -532.0)
const RETURN_EAST_BEACH := Vector3(580.0, 28.0, -300.0)
const RETURN_MAINLAND := Vector3(260.0, 42.4, -310.0)
const RETURN_CAPE := Vector3(438.0, 66.4, -435.0)

var layer: Node
var player: CharacterBody3D
var active: bool = false

var launch_pads: Array[Dictionary] = []
var return_pads: Array[Dictionary] = []
var thermals: Array[Dictionary] = []
var relay_platforms: Array[Dictionary] = []
var pillar_triggers: Array[Dictionary] = []

var _body: StaticBody3D
var _wing_rig: Node3D
var _wing_trails: Array[MeshInstance3D] = []
var _bounce_aura: MeshInstance3D
var _thermal_visuals: Array[Dictionary] = []
var _beacon_rings: Array[MeshInstance3D] = []

var _launch_from: Vector3 = Vector3.ZERO
var _north_launch_deck: Vector3 = Vector3.ZERO
var _launch_label: String = ""
var _is_return_glide: bool = false
var _vel: Vector3 = Vector3.ZERO
var _glide_yaw: float = 0.0
var _air_time: float = 0.0
var _boost_time: float = 0.0
var _flap_cd: float = 0.0
var _last_thermal_idx: int = -1
var _sea_y: float = -2.4
var _trail_phase: float = 0.0

# On-foot light-pillar parabolic bounce chain state
var _bounce_active: bool = false
var _bounce_from: Vector3 = Vector3.ZERO
var _bounce_to: Vector3 = Vector3.ZERO
var _bounce_apex_y: float = 0.0
var _bounce_time: float = 0.0
var _bounce_duration: float = 3.0
var _bounce_label: String = ""
var _bounce_cooldown: float = 0.0
var _bounce_heading: Vector3 = Vector3.FORWARD
var _chain_start_pos: Vector3 = Vector3.ZERO
var _bounce_queue: Array[Dictionary] = []
var _bounce_chain_origin: Vector3 = Vector3.ZERO
var _bounce_hop_index: int = 0
var _bounce_hop_total: int = 1
var _bounce_rebound_pause: float = 0.0
var _bounce_stop_next_relay: bool = false
var last_chain_hops_completed: int = 0
var last_chain_waypoints: PackedVector3Array = PackedVector3Array()

var _audio_sfx: AudioStreamPlayer
var _snd_launch: AudioStreamWAV
var _snd_thermal: AudioStreamWAV
var _snd_land: AudioStreamWAV
var _snd_bounce: AudioStreamWAV

func setup(owner_layer: Node) -> void:
	if is_instance_valid(_body):
		return
	layer = owner_layer
	player = owner_layer.player
	var spec: Variant = layer.world.get("spec") if layer.get("world") != null else null
	if spec != null and spec.get("bay_layout") != null:
		_sea_y = float(spec.bay_layout.get("sea_y", -2.4))

	_body = StaticBody3D.new()
	_body.name = "SkyGliderSolids"
	add_child(_body)

	_build_audio()
	_build_north_mountain_launch()
	_build_thermals_and_relays()
	_build_west_landing_pad()
	_build_return_pads()
	_build_wing_rig()
	_build_bounce_aura()
	print("SKY_GLIDER ready pads=%d thermals=%d relays=%d pillars=%d" % [
		launch_pads.size(), thermals.size(), relay_platforms.size(), pillar_triggers.size()
	])

func is_active() -> bool:
	return active or _bounce_active

func is_gliding() -> bool:
	return active

func is_bouncing() -> bool:
	return _bounce_active

func contains_platform(p: Vector3) -> bool:
	for rp in relay_platforms:
		var c: Vector3 = rp.center
		if absf(p.y - c.y) <= 4.5 and Vector2(p.x - c.x, p.z - c.z).length() <= float(rp.radius) + 1.8:
			return true
	if absf(p.y - TARGET_WEST_ISLAND.y) <= 4.5 and Vector2(p.x - TARGET_WEST_ISLAND.x, p.z - TARGET_WEST_ISLAND.z).length() <= 8.0:
		return true
	return false

func hint(p: Vector3) -> String:
	if active or _bounce_active:
		return ""
	for trig in pillar_triggers:
		var tp: Vector3 = trig.pos
		var rad := float(trig.radius)
		var vtol := float(trig.get("vtol", 3.6))
		if Vector2(p.x - tp.x, p.z - tp.z).length() <= rad + 1.6 and absf(p.y - tp.y) <= vtol:
			return "步入光柱 / Y / E  %s → %s" % [trig.title, trig.dest_name]
	for pad in launch_pads:
		if p.distance_to(pad.p) < float(pad.get("radius", 4.8)):
			return "Y / E  %s · %s" % [pad.title, pad.dest_hint]
	return ""

func interact(p: Vector3) -> bool:
	if active or _bounce_active:
		return false
	for trig in pillar_triggers:
		var tp: Vector3 = trig.pos
		var rad := float(trig.radius)
		var vtol := float(trig.get("vtol", 3.6))
		if Vector2(p.x - tp.x, p.z - tp.z).length() <= rad + 1.8 and absf(p.y - tp.y) <= vtol:
			start_pillar_bounce(trig)
			return true
	for pad in launch_pads:
		if p.distance_to(pad.p) < float(pad.get("radius", 4.8)):
			begin_flight(pad)
			return true
	return false

func start_pillar_bounce(trig: Dictionary) -> void:
	if active or _bounce_active or player == null:
		return
	if layer.get("travel_play") != null and layer.travel_play.has_method("_leave_local_motion"):
		layer.travel_play._leave_local_motion()
	var boat: Node = player.get("boat_controller")
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty() and boat.has_method("leave_for_travel"):
		await boat.call("leave_for_travel")

	var by_id := {}
	for t_row in pillar_triggers:
		by_id[str(t_row.id)] = t_row
	_bounce_queue.clear()
	var visited := {}
	var cur: Dictionary = trig
	for _guard in range(6):
		var cid := str(cur.get("id", ""))
		_bounce_queue.append(cur)
		visited[cid] = true
		var nid := str(cur.get("chain_next_id", ""))
		if nid.is_empty() or not by_id.has(nid) or visited.has(nid):
			break
		cur = by_id[nid]

	_bounce_active = true
	_bounce_chain_origin = player.global_position
	_bounce_hop_index = 0
	_bounce_hop_total = maxi(1, _bounce_queue.size())
	_bounce_rebound_pause = 0.0
	_bounce_stop_next_relay = false
	last_chain_hops_completed = 0
	last_chain_waypoints.clear()

	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player.set_meta("sky_transport_active", true)
	player.set("enabled", true)
	player.set("seated", false)
	_begin_next_bounce_hop(player.global_position)
	if layer.main != null:
		if _bounce_hop_total > 1:
			layer.main.call("notify", "连环灵风光柱 · 自动连跳 %d 段直登西北天屿（无需重复跳跃）" % _bounce_hop_total)
		else:
			layer.main.call("notify", "灵风光柱弹跃 · " + _bounce_label)

func _begin_next_bounce_hop(from_pos: Vector3) -> void:
	if _bounce_queue.is_empty() or player == null:
		_finish_bounce(from_pos, false)
		return
	var hop: Dictionary = _bounce_queue.pop_front()
	_bounce_hop_index += 1
	_bounce_from = from_pos
	_bounce_to = hop.dest
	_bounce_apex_y = float(hop.apex_y)
	_bounce_duration = float(hop.duration)
	_bounce_time = 0.0
	_bounce_label = str(hop.dest_name)
	var flat := Vector3(_bounce_to.x - _bounce_from.x, 0.0, _bounce_to.z - _bounce_from.z)
	_bounce_heading = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	var yaw := atan2(-_bounce_heading.x, -_bounce_heading.z)
	player.set("yaw", yaw)
	var pivot: Node3D = player.get("pivot")
	if pivot != null:
		pivot.rotation = Vector3(-0.12, yaw, 0.0)
	player.set("pitch", -0.12)
	var fig: Node3D = player.get("figure")
	if fig != null:
		fig.rotation = Vector3(0.0, yaw, 0.0)
	if layer.get("travel_play") != null:
		layer.travel_play.in_flight = true
		layer.travel_play.flight_from = _bounce_chain_origin
		layer.travel_play.flight_label = _bounce_label
	if is_instance_valid(_bounce_aura):
		_bounce_aura.global_position = _bounce_from + Vector3.UP * 0.6
		_bounce_aura.show()
	_play_sfx("bounce", -3.5, 1.0 + 0.13 * float(_bounce_hop_index - 1))

func _finish_bounce(target: Vector3, cancelled: bool) -> void:
	_bounce_active = false
	_bounce_queue.clear()
	_bounce_rebound_pause = 0.0
	_bounce_stop_next_relay = false
	_bounce_cooldown = 1.25
	if is_instance_valid(_bounce_aura):
		_bounce_aura.hide()
	var fig: Node3D = player.get("figure")
	if fig != null:
		fig.rotation = Vector3(0.0, atan2(-_bounce_heading.x, -_bounce_heading.z), 0.0)
	player.velocity = Vector3.ZERO
	player.remove_meta("sky_transport_active")
	if layer.get("travel_play") != null:
		layer.travel_play.in_flight = false
		layer.travel_play._jump_buffer = 0.0
		layer.travel_play._jumps_used = 0
		layer.travel_play._jump_down = Input.is_key_pressed(KEY_SPACE)
	var land := target + Vector3.UP * 0.14
	layer.teleport(land)
	player.reset_physics_interpolation()
	player.set_physics_process(true)
	if player.has_method("reset_jump_state"):
		player.call("reset_jump_state")
	if layer.get("safety") != null:
		layer.safety.safe_point = land
		layer.safety.has_safe = true
		if layer.safety.has_method("on_post_travel"):
			layer.safety.call("on_post_travel", land)
	_play_sfx("land", -5.0)
	if layer.main != null:
		layer.main.call("notify", "已返回起跳光柱" if cancelled else ("已连续跃抵 · " + _bounce_label))

func begin_flight(pad: Dictionary) -> void:
	if active or _bounce_active or player == null:
		return
	if layer.get("travel_play") != null and layer.travel_play.has_method("_leave_local_motion"):
		layer.travel_play._leave_local_motion()
	var boat: Node = player.get("boat_controller")
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty() and boat.has_method("leave_for_travel"):
		await boat.call("leave_for_travel")
	active = true
	_launch_from = pad.p
	_launch_label = str(pad.title)
	_is_return_glide = bool(pad.get("is_return", false))
	_air_time = 0.0
	_boost_time = float(pad.get("boost_time", 1.65))
	_flap_cd = 0.0
	_last_thermal_idx = -1

	var aim_to: Vector3 = pad.get("aim", TARGET_WEST_ISLAND)
	var flat_dir := Vector3(aim_to.x - pad.p.x, 0.0, aim_to.z - pad.p.z)
	if flat_dir.length_squared() < 0.01:
		flat_dir = Vector3(0.85, 0.0, -0.5)
	flat_dir = flat_dir.normalized()
	_glide_yaw = atan2(-flat_dir.x, -flat_dir.z)

	if layer.get("travel_play") != null:
		layer.travel_play.in_flight = true
		layer.travel_play.flight_from = pad.p
		layer.travel_play.flight_label = _launch_label

	var start_pos: Vector3 = pad.p + Vector3.UP * 1.6 + flat_dir * 1.4
	player.global_position = start_pos
	player.set_physics_process(false)
	player.set_meta("sky_transport_active", true)
	player.set("yaw", _glide_yaw)
	player.set("enabled", true)
	player.set("seated", false)
	var pivot: Node3D = player.get("pivot")
	if pivot != null:
		pivot.rotation = Vector3(-0.14, _glide_yaw, 0.0)
	player.set("pitch", -0.14)

	_vel = flat_dir * 17.5 + Vector3.UP * float(pad.get("launch_up", 10.5))
	player.velocity = _vel
	_wing_rig.show()
	_update_wing_transform(0.0)
	_play_sfx("launch", -4.0)
	if layer.main != null:
		layer.main.call("notify", "展翼滑翔 · " + str(pad.dest_hint))

func cancel_flight() -> void:
	if _bounce_active:
		_finish_bounce(_bounce_chain_origin, true)
		return
	if not active:
		return
	_finish_flight(_launch_from + Vector3.UP * 0.14, true)

func _key_down(code: Key) -> bool:
	return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code)


func step_flight(delta: float) -> void:
	if _bounce_active:
		_step_bounce(delta)
		return
	if not active or player == null:
		return
	var dt := clampf(delta, 0.001, 0.05)
	_air_time += dt
	_boost_time = maxf(0.0, _boost_time - dt)
	_flap_cd = maxf(0.0, _flap_cd - dt)

	# Read mouse yaw from player and optional A/D rudder input.
	var p_yaw: float = float(player.get("yaw"))
	var steer := 0.0
	if _key_down(KEY_A) or _key_down(KEY_LEFT):
		steer += 1.0
	if _key_down(KEY_D) or _key_down(KEY_RIGHT):
		steer -= 1.0
	if absf(steer) > 0.01:
		p_yaw += steer * 1.45 * dt
		player.set("yaw", p_yaw)
		var pivot: Node3D = player.get("pivot")
		if pivot != null:
			pivot.rotation = Vector3(float(player.get("pitch")), p_yaw, 0.0)

	var dyaw := wrapf(p_yaw - _glide_yaw, -PI, PI)
	_glide_yaw += dyaw * minf(1.0, dt * 7.2)
	var fwd := Vector3(-sin(_glide_yaw), 0.0, -cos(_glide_yaw)).normalized()

	# Intuitive flight speed/sink mapping:
	#   W = smooth forward cruise boost (gentle sink -0.55, never dives!)
	#   S = slow hover & tight turning (-0.42)
	#   Shift = intentional steep dive (-3.8)
	var target_speed := 17.5
	var target_sink := -0.68
	if _key_down(KEY_SHIFT):
		target_speed = 25.0
		target_sink = -3.8
	elif _key_down(KEY_W) or _key_down(KEY_UP):
		target_speed = 21.5
		target_sink = -0.55
	elif _key_down(KEY_S) or _key_down(KEY_DOWN):
		target_speed = 10.5
		target_sink = -0.42

	var pos := player.global_position
	var in_thermal_idx := -1
	var thermal_lift := 0.0
	var thermal_pull := Vector3.ZERO

	for i in range(thermals.size()):
		var th: Dictionary = thermals[i]
		var cp: Vector3 = th.p
		var horiz := Vector2(pos.x - cp.x, pos.z - cp.z)
		var dist := horiz.length()
		var rad := float(th.radius)
		if dist <= rad and pos.y >= cp.y - 6.0 and pos.y <= float(th.top_y) + 5.0:
			in_thermal_idx = i
			var falloff := clampf(1.0 - (dist / rad) * 0.30, 0.55, 1.0)
			var head_room := clampf((float(th.top_y) - pos.y) / 10.0, 0.25, 1.0)
			thermal_lift = float(th.lift) * falloff * head_room
			if dist > 2.0:
				var to_core := Vector3(cp.x - pos.x, 0.0, cp.z - pos.z).normalized()
				thermal_pull = to_core * 3.2
			# Slightly cushion horizontal pass-through while climbing below thermal crown so straight W flight always reaches 155m+.
			if pos.y < float(th.top_y) - 5.0:
				target_speed *= 0.70
			break

	if in_thermal_idx != -1 and in_thermal_idx != _last_thermal_idx:
		_last_thermal_idx = in_thermal_idx
		_play_sfx("thermal", -5.5)
		if layer.main != null:
			layer.main.call("notify", "青冥热气流 %d/3 · 强力托举攀升中" % [in_thermal_idx + 1])
	elif in_thermal_idx == -1:
		_last_thermal_idx = -1

	var desired_horiz := fwd * target_speed + thermal_pull
	var desired_vy := target_sink
	if _boost_time > 0.0 and not _is_return_glide:
		desired_vy = maxf(desired_vy, lerpf(2.2, 10.5, _boost_time / 1.65))
	if in_thermal_idx != -1:
		desired_vy = maxf(desired_vy, thermal_lift)

	# Keep gentle terrain cushion right at climb start so ridge contour never snags takeoff.
	if not _is_return_glide and _air_time < 3.4:
		var ground_h := _height(pos.x, pos.z)
		if pos.y < ground_h + 3.0 and desired_vy < 5.5:
			desired_vy = 6.0

	# Soft landing funnel over NW Sky Terrace when arriving above pad (helps players settle smoothly even from 175m peak).
	if not _is_return_glide and in_thermal_idx == -1:
		var d_target := Vector2(pos.x - TARGET_WEST_ISLAND.x, pos.z - TARGET_WEST_ISLAND.z).length()
		if d_target < 14.0 and pos.y >= TARGET_WEST_ISLAND.y + 0.5 and pos.y <= TARGET_WEST_ISLAND.y + 44.0:
			if _key_down(KEY_S) or _key_down(KEY_DOWN):
				desired_vy = minf(desired_vy, -8.5)
			elif not (_key_down(KEY_W) or _key_down(KEY_UP)):
				desired_vy = minf(desired_vy, -6.0)
				if d_target < 8.5:
					var d_pad := _ray_down_dist(pos)
					if d_pad >= 0.0 and d_pad <= 44.0:
						_finish_flight(pos + Vector3.DOWN * maxf(0.0, d_pad - 0.10), false)
						return

	_vel.x = lerpf(_vel.x, desired_horiz.x, minf(1.0, dt * 4.8))
	_vel.z = lerpf(_vel.z, desired_horiz.z, minf(1.0, dt * 4.8))
	_vel.y = lerpf(_vel.y, desired_vy, minf(1.0, dt * (7.2 if in_thermal_idx != -1 else 3.6)))

	player.velocity = _vel
	player.move_and_slide()
	_vel = player.velocity

	var new_pos := player.global_position
	var figure: Node3D = player.get("figure")
	if figure != null:
		figure.basis = Basis(Vector3.UP, _glide_yaw) * Basis(Vector3.RIGHT, -0.22) * Basis(Vector3.FORWARD, clampf(dyaw * -0.45, -0.35, 0.35))
	_update_wing_transform(dyaw)

	# Check landing conditions after brief takeoff grace.
	if _air_time > 0.72:
		if player.is_on_floor():
			_finish_flight(new_pos, false)
			return
		var down_dist := _ray_down_dist(new_pos)
		if down_dist >= 0.0 and down_dist < 1.35 and _vel.y < 1.8:
			_finish_flight(new_pos + Vector3.DOWN * maxf(0.0, down_dist - 0.08), false)
			return
		if new_pos.y <= _sea_y + 0.35:
			var h := _height(new_pos.x, new_pos.z)
			if h >= _sea_y - 0.5:
				_finish_flight(Vector3(new_pos.x, h + 0.14, new_pos.z), false)
			else:
				_finish_flight(Vector3(new_pos.x, _sea_y + 0.12, new_pos.z), false, true)
			return

func _step_bounce(delta: float) -> void:
	var dt := clampf(delta, 0.001, 0.05)
	if _bounce_rebound_pause > 0.0:
		_bounce_rebound_pause -= dt
		if is_instance_valid(_bounce_aura):
			_bounce_aura.global_position = player.global_position + Vector3.UP * 0.45
			_bounce_aura.rotation.y += dt * 9.0
			_bounce_aura.scale = Vector3(1.32, 1.0, 1.32)
		if _bounce_rebound_pause <= 0.0:
			_bounce_rebound_pause = 0.0
			_begin_next_bounce_hop(_bounce_to + Vector3.UP * 0.12)
		return

	_bounce_time += dt
	var t := clampf(_bounce_time / maxf(0.2, _bounce_duration), 0.0, 1.0)
	var eased_xz := smoothstep(0.0, 1.0, t)
	var x := lerpf(_bounce_from.x, _bounce_to.x, eased_xz)
	var z := lerpf(_bounce_from.z, _bounce_to.z, eased_xz)
	# Quadratic Bezier Y peaking precisely at _bounce_apex_y at t=0.5.
	var ctrl_y := 2.0 * _bounce_apex_y - 0.5 * (_bounce_from.y + _bounce_to.y)
	var one_m := 1.0 - t
	var y := one_m * one_m * _bounce_from.y + 2.0 * one_m * t * ctrl_y + t * t * _bounce_to.y
	var pos := Vector3(x, y, z)
	player.global_position = pos
	player.velocity = Vector3.ZERO
	var yaw := atan2(-_bounce_heading.x, -_bounce_heading.z)
	var fig: Node3D = player.get("figure")
	if fig != null:
		fig.rotation = Vector3(-0.15 * sin(t * PI), yaw, 0.0)
	if is_instance_valid(_bounce_aura):
		_bounce_aura.global_position = pos + Vector3.UP * 0.45
		_bounce_aura.rotation.y += dt * 5.2
		var sc := 0.85 + 0.35 * sin(t * PI)
		_bounce_aura.scale = Vector3(sc, 1.0, sc)
	if t >= 1.0:
		last_chain_hops_completed += 1
		last_chain_waypoints.append(_bounce_to)
		if _bounce_queue.is_empty() or _bounce_stop_next_relay:
			_finish_bounce(_bounce_to, false)
		else:
			_bounce_rebound_pause = 0.065
			player.global_position = _bounce_to + Vector3.UP * 0.12
			_spawn_rebound_ring(_bounce_to + Vector3.UP * 0.25)

func handle_flight_key(keycode: int) -> bool:
	if _bounce_active:
		if keycode == KEY_ESCAPE:
			cancel_flight()
			return true
		if keycode == KEY_F:
			_bounce_stop_next_relay = true
			if layer.main != null:
				layer.main.call("notify", "将在当前目标云台停靠")
			return true
		if keycode == KEY_SPACE:
			_bounce_active = false
			_bounce_queue.clear()
			_bounce_rebound_pause = 0.0
			_bounce_stop_next_relay = false
			_bounce_cooldown = 0.65
			if is_instance_valid(_bounce_aura):
				_bounce_aura.hide()
			active = true
			_launch_from = _bounce_chain_origin
			_launch_label = "北岭滑翔翼"
			_is_return_glide = false
			_air_time = 0.0
			_boost_time = 0.65
			_flap_cd = 0.0
			_last_thermal_idx = -1
			_glide_yaw = atan2(-_bounce_heading.x, -_bounce_heading.z)
			_vel = _bounce_heading * 18.5 + Vector3.UP * 6.5
			player.velocity = _vel
			player.set("yaw", _glide_yaw)
			var pivot: Node3D = player.get("pivot")
			if pivot != null:
				pivot.rotation = Vector3(-0.14, _glide_yaw, 0.0)
			if layer.get("travel_play") != null:
				layer.travel_play.in_flight = true
				layer.travel_play.flight_from = _bounce_chain_origin
				layer.travel_play.flight_label = _launch_label
			_wing_rig.show()
			_update_wing_transform(0.0)
			_play_sfx("launch", -4.0)
			if layer.main != null:
				layer.main.call("notify", "空中展翼 · 切换自由滑翔")
			return true
		return false
	if not active:
		return false
	if keycode == KEY_ESCAPE:
		cancel_flight()
		return true
	if keycode == KEY_SPACE and _air_time > 0.55:
		var d := _ray_down_dist(player.global_position)
		var over_west := Vector2(player.global_position.x - TARGET_WEST_ISLAND.x, player.global_position.z - TARGET_WEST_ISLAND.z).length() < 16.0
		var max_land_d := 44.0 if over_west else 8.5
		if d >= 0.0 and d < max_land_d:
			_finish_flight(player.global_position + Vector3.DOWN * maxf(0.0, d - 0.10), false)
			return true
		if _flap_cd <= 0.0:
			_flap_cd = 2.6
			_vel.y = maxf(_vel.y + 5.2, 5.5)
			_play_sfx("launch", -7.5)
			if layer.main != null:
				layer.main.call("notify", "振翼升空 · 滑翔续航")
			return true
	return false

func flight_status_text() -> String:
	if _bounce_active:
		return "连环光柱弹跃 (%d/%d) → %s  ·  自动连跳无需操作  ·  空格 展翼 / F 停靠云台 / Esc 返回" % [
			_bounce_hop_index, _bounce_hop_total, _bounce_label
		]
	if not active or player == null:
		return ""
	var alt := int(round(player.global_position.y))
	var d := _ray_down_dist(player.global_position)
	var over_west := Vector2(player.global_position.x - TARGET_WEST_ISLAND.x, player.global_position.z - TARGET_WEST_ISLAND.z).length() < 16.0
	var tail := "  ·  空格 平稳收翼降落" if (d >= 0.0 and d < (44.0 if over_west else 8.5)) else "  ·  空格 振翼微升"
	return "%s (%dm)  ·  W 巡航 · S 缓速 · Shift 俯冲%s  ·  Esc 返回" % [_launch_label, alt, tail]

func _finish_flight(target: Vector3, cancelled: bool, in_sea: bool = false) -> void:
	active = false
	_wing_rig.hide()
	var figure: Node3D = player.get("figure")
	if figure != null:
		figure.rotation = Vector3(0.0, _glide_yaw, 0.0)
	player.velocity = Vector3.ZERO
	player.remove_meta("sky_transport_active")
	if layer.get("travel_play") != null:
		layer.travel_play.in_flight = false
		layer.travel_play._jump_buffer = 0.0
		layer.travel_play._jumps_used = 0
		layer.travel_play._jump_down = Input.is_key_pressed(KEY_SPACE)
	layer.teleport(target)
	player.reset_physics_interpolation()
	player.set_physics_process(true)
	if player.has_method("stand_up"):
		player.call("stand_up")
	if player.has_method("reset_jump_state"):
		player.call("reset_jump_state")
	if layer.get("safety") != null:
		if not in_sea:
			layer.safety.safe_point = target + Vector3.UP * 0.08
			layer.safety.has_safe = true
			if layer.safety.has_method("on_post_travel"):
				layer.safety.call("on_post_travel", target + Vector3.UP * 0.08)
	_play_sfx("land", -5.0)
	if layer.main != null:
		var msg := "已收翼返回出发台" if cancelled else ("已滑翔降落水面，可自由畅游" if in_sea else "已平稳收翼落地 · " + _launch_label)
		layer.main.call("notify", msg)

func _process(delta: float) -> void:
	_trail_phase += delta
	if _bounce_cooldown > 0.0:
		_bounce_cooldown = maxf(0.0, _bounce_cooldown - delta)
	for row in _thermal_visuals:
		var rings: Array = row.rings
		var base_y: float = row.base_y
		var span: float = row.span
		for j in range(rings.size()):
			var r: MeshInstance3D = rings[j]
			if not is_instance_valid(r):
				continue
			var phase := fmod(_trail_phase * 0.46 + float(j) / float(rings.size()), 1.0)
			r.position.y = base_y + phase * span
			r.rotation.y += delta * (0.95 + 0.18 * float(j))
			var sc := 0.84 + 0.28 * sin(phase * PI)
			r.scale = Vector3(sc, 1.0, sc)
	for br in _beacon_rings:
		if is_instance_valid(br):
			br.rotation.y += delta * 0.90
	# Auto-trigger on-foot light pillar bounce when player walks into a pillar's glowing core!
	if _bounce_cooldown <= 0.0 and not active and not _bounce_active and player != null and bool(player.get("enabled")) and not bool(player.get("seated")):
		if not player.has_meta("sky_transport_active") and not player.has_meta("sky_lift_attached"):
			if layer.get("travel_play") == null or (not layer.travel_play.in_flight and not layer.travel_play.native_transport_active()):
				if layer.get("map_marker") == null or not layer.map_marker.travelling:
					var pp := player.global_position
					for trig in pillar_triggers:
						var tp: Vector3 = trig.pos
						var auto_r := float(trig.get("auto_radius", 2.35))
						var vtol := float(trig.get("vtol", 3.0))
						if Vector2(pp.x - tp.x, pp.z - tp.z).length() <= auto_r and absf(pp.y - tp.y) <= vtol:
							start_pillar_bounce(trig)
							break

func _ray_down_dist(p: Vector3) -> float:
	if player == null or not is_inside_tree():
		return -1.0
	var space := get_world_3d().direct_space_state
	if space == null:
		return -1.0
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 56.0)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return -1.0
	return maxf(0.0, p.y - hit.position.y)

func _height(x: float, z: float) -> float:
	if layer != null and layer.get("world") != null:
		return float(layer.world.call("height_at", x, z))
	return 0.0

func _build_north_mountain_launch() -> void:
	var cx := NORTH_MTN_XZ.x
	var cz := NORTH_MTN_XZ.y
	var h := maxf(
		_height(cx, cz),
		maxf(
			maxf(_height(cx - 3.0, cz - 3.0), _height(cx + 3.0, cz - 3.0)),
			maxf(_height(cx - 3.0, cz + 3.0), _height(cx + 3.0, cz + 3.0))
		)
	)
	var deck := Vector3(cx, h + 0.20, cz)
	_north_launch_deck = deck
	var dir := (Vector3(TARGET_WEST_ISLAND.x, deck.y, TARGET_WEST_ISLAND.z) - deck).normalized()
	var basis := Basis.looking_at(dir, Vector3.UP)

	var builder := MeshLib.new()
	var mat_stone := _make_mat(Color("#7c877f"), 0.85)
	var mat_wood := _make_mat(Color("#735b49"), 0.80)
	var mat_jade := _make_mat(Color("#3a7c73"), 0.65)
	var mat_gold := _make_glow_mat(Color("#ebd391"), Color("#d4ad55"), 0.50)

	# Grounded deck + flush cantilevered cliff nose facing NE sky island (clear north of east_mountain!).
	_add_solid_box(builder, "stone", deck + Vector3.DOWN * 1.40, Vector3(6.8, 2.8, 6.8), Basis.IDENTITY)
	_add_solid_box(builder, "wood", deck + dir * 5.2 + Vector3.DOWN * 0.15, Vector3(4.2, 0.32, 5.2), basis)
	_add_solid_box(builder, "jade", deck + dir * 9.8 + Vector3.DOWN * 0.15, Vector3(5.2, 0.34, 5.2), basis)
	# Adaptive approach ramp on south/west so player steps cleanly onto the pad from the shoulder.
	var ramp_end := deck - dir * 6.4
	var ramp_h := _height(ramp_end.x, ramp_end.z)
	var r_drop := clampf(deck.y - (ramp_h - 0.08), -1.4, 2.2)
	var r_pitch := atan2(r_drop, 3.6)
	var back_ramp := deck - dir * 4.6 + Vector3.DOWN * (r_drop * 0.5 + 0.40)
	_add_solid_box(builder, "stone", back_ramp, Vector3(4.2, 0.8, 3.6), basis * Basis(Vector3.RIGHT, r_pitch))

	# Twin banner posts + wind ring gate at nose.
	var side := dir.cross(Vector3.UP).normalized()
	for s in [-1.0, 1.0]:
		_add_solid_box(builder, "wood", deck + side * (s * 2.2) + dir * 2.5 + Vector3.UP * 1.9, Vector3(0.24, 3.8, 0.24), Basis.IDENTITY)
	builder.begin("gold")
	builder.ring(deck + dir * 5.8 + Vector3.UP * 2.4, dir, 2.45, 0.11, 32, 6)

	var mi := MeshInstance3D.new()
	mi.name = "NorthMtnLaunchDeck"
	mi.mesh = builder.build({"stone": mat_stone, "wood": mat_wood, "jade": mat_jade, "gold": mat_gold})
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	add_child(mi)

	_add_pad_label(deck + Vector3.UP * 2.9, "北岭滑翔台 · 展翼 / 前行踏光柱登岛  [Y / E]")
	var ring := _make_beacon_ring(deck + Vector3.UP * 0.25, 2.4, Color("#73e4d8"))
	_beacon_rings.append(ring)

	# Stage 0 Start Light Pillar sitting flush on the cantilevered jade nose (walk forward to auto-chain all 4 hops!).
	var start_pillar_pos := deck + dir * 9.8 + Vector3.UP * 0.06
	_chain_start_pos = start_pillar_pos
	var relay1_launch := Vector3(98.0, 92.0, -392.0) + dir * 2.0
	_spawn_pillar_beacon(start_pillar_pos, 16.0, 2.3)
	_add_pad_label(start_pillar_pos + Vector3.UP * 3.2, "起跳光柱 · 步入自动连跳直登西北天屿  [步入 / Y / E]")
	pillar_triggers.append({
		"id": "pillar_stage_0",
		"title": "北岭起跳光柱",
		"dest_name": "1 号星风接力浮台",
		"pos": start_pillar_pos,
		"dest": relay1_launch,
		"apex_y": 112.0,
		"duration": 2.0,
		"radius": 2.8,
		"auto_radius": 2.25,
		"vtol": 3.2,
		"chain_next_id": "pillar_relay_1",
	})

	launch_pads.append({
		"id": "conn2_north_mtn_glider",
		"title": "北岭滑翔翼",
		"dest_hint": "乘三段强热气流直登西北天屿",
		"p": deck,
		"aim": TARGET_WEST_ISLAND,
		"radius": 4.8,
		"launch_up": 10.5,
		"boost_time": 1.65,
		"is_return": false
	})

func _build_thermals_and_relays() -> void:
	var launch_origin := _north_launch_deck if _north_launch_deck != Vector3.ZERO else Vector3(NORTH_MTN_XZ.x, _height(NORTH_MTN_XZ.x, NORTH_MTN_XZ.y) + 0.20, NORTH_MTN_XZ.y)
	var dir := Vector3(TARGET_WEST_ISLAND.x - launch_origin.x, 0.0, TARGET_WEST_ISLAND.z - launch_origin.z).normalized()
	var basis := Basis.looking_at(dir, Vector3.UP)

	var specs := [
		{"xz": Vector2(98.0, -392.0), "plat_y": 92.0, "top_y": 132.0, "radius": 22.0, "lift": 30.0, "name": "1 号星风接力浮台"},
		{"xz": Vector2(215.0, -445.0), "plat_y": 118.0, "top_y": 152.0, "radius": 23.0, "lift": 31.0, "name": "2 号星风接力浮台"},
		{"xz": Vector2(325.0, -496.0), "plat_y": 142.0, "top_y": 168.0, "radius": 24.0, "lift": 32.0, "name": "3 号星风接力浮台"},
	]
	var vortex_shader := Shader.new()
	vortex_shader.code = """
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque, unshaded;
uniform vec3 core_col : source_color = vec3(0.32, 0.88, 0.86);
void fragment() {
	float spiral = sin(UV.x * 37.699 + UV.y * 12.0 - TIME * 4.5);
	float streaks = smoothstep(-0.2, 0.85, spiral) * 0.55 + 0.45;
	float vfade = smoothstep(0.0, 0.12, UV.y) * smoothstep(1.0, 0.82, UV.y);
	ALBEDO = core_col * (0.85 + 0.35 * streaks);
	ALPHA = vfade * (0.14 + 0.20 * streaks);
}
"""
	var vortex_mat := ShaderMaterial.new()
	vortex_mat.shader = vortex_shader
	var ring_mat := _make_glow_mat(Color("#72f5eb"), Color("#37e0d4"), 1.65)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color.a = 0.72

	var pb := MeshLib.new()
	var mat_rock := _make_mat(Color("#6f7b75"), 0.88)
	var mat_stone := _make_mat(Color("#b6c0b8"), 0.78)
	var mat_jade := _make_mat(Color("#3f8278"), 0.64)
	var mat_gold := _make_glow_mat(Color("#f4dc91"), Color("#d6ae4b"), 0.75)

	var apex_by_idx := [144.0, 166.0, 162.0]
	var dur_by_idx := [2.6, 2.5, 2.3]
	var chain_arcs: Array[Dictionary] = []
	var prev_launch := _chain_start_pos

	for i in range(specs.size()):
		var sp: Dictionary = specs[i]
		var xz: Vector2 = sp.xz
		var gh := _height(xz.x, xz.y)
		var base := Vector3(xz.x, gh + 1.0, xz.y)
		var plat_y := float(sp.plat_y)
		var plat_center := Vector3(xz.x, plat_y, xz.y)
		var span: float = maxf(28.0, float(sp.top_y) - base.y)

		thermals.append({
			"id": "thermal_" + str(i),
			"p": base,
			"top_y": float(sp.top_y),
			"radius": float(sp.radius),
			"lift": float(sp.lift)
		})

		# Elevated relay floating stone platform (14.4m long along flight axis x 9.6m wide)
		# Centered bounce-relay ring sits at +2.0m along dir so chain bounces flow smoothly center-to-center.
		var land_pt := plat_center - dir * 3.2
		var launch_pt := plat_center + dir * 2.0
		_add_solid_box(pb, "stone", plat_center + Vector3.DOWN * 0.28, Vector3(9.6, 0.56, 14.4), basis)
		# Floating rocky underside cone/cluster for grounded sky-island silhouette
		pb.begin("rock")
		pb.box(Transform3D(basis, plat_center + Vector3.DOWN * 1.45), Vector3(7.4, 1.8, 11.0))
		pb.box(Transform3D(basis, plat_center + Vector3.DOWN * 3.10), Vector3(4.6, 1.7, 6.8))
		pb.box(Transform3D(basis, plat_center + Vector3.DOWN * 4.55), Vector3(2.2, 1.4, 3.2))
		pb.begin("jade")
		pb.ring(land_pt + Vector3.UP * 0.05, Vector3.UP, 2.4, 0.11, 28, 5)
		pb.begin("gold")
		pb.ring(launch_pt + Vector3.UP * 0.06, Vector3.UP, 2.3, 0.12, 28, 5)
		# Subtle low side curb stones leaving front/back clean
		var side := dir.cross(Vector3.UP).normalized()
		for sx in [-4.55, 4.55]:
			_add_solid_box(pb, "jade", plat_center + side * sx + Vector3.UP * 0.24, Vector3(0.32, 0.48, 12.8), basis)

		relay_platforms.append({
			"id": "relay_%d" % (i + 1),
			"name": sp.name,
			"center": plat_center,
			"land": land_pt,
			"launch": launch_pt,
			"radius": 8.0,
		})

		if i == 0 and prev_launch != Vector3.ZERO:
			chain_arcs.append({"from": prev_launch, "to": launch_pt, "apex_y": 112.0})

		# Next target for bounce trigger on this platform
		var next_dest: Vector3
		var next_name: String
		var next_apex: float = float(apex_by_idx[i])
		var next_dur: float = float(dur_by_idx[i])
		var next_chain_id := ""
		if i < specs.size() - 1:
			var nsp: Dictionary = specs[i + 1]
			var ncenter := Vector3(nsp.xz.x, float(nsp.plat_y), nsp.xz.y)
			next_dest = ncenter + dir * 2.0
			next_name = str(nsp.name)
			next_chain_id = "pillar_relay_%d" % (i + 2)
		else:
			next_dest = TARGET_WEST_ISLAND
			next_name = "西北云台着陆区"
			next_chain_id = ""
		chain_arcs.append({"from": launch_pt, "to": next_dest, "apex_y": next_apex})

		_spawn_pillar_beacon(launch_pt, 18.0, 2.2)
		_add_pad_label(launch_pt + Vector3.UP * 3.2, "%s · 连跳下一程 %s  [步入 / Y / E]" % [sp.name, next_name])
		pillar_triggers.append({
			"id": "pillar_relay_%d" % (i + 1),
			"title": sp.name + "光柱",
			"dest_name": next_name,
			"pos": launch_pt,
			"dest": next_dest,
			"apex_y": next_apex,
			"duration": next_dur,
			"radius": 2.9,
			"auto_radius": 2.25,
			"vtol": 3.2,
			"chain_next_id": next_chain_id,
		})

		# Ground-level entry beacon under thermal column so players exploring valley on foot can also ride all way up automatically!
		if gh > _sea_y + 0.5:
			var ground_pad := Vector3(xz.x, gh + 0.25, xz.y)
			_add_solid_box(pb, "stone", ground_pad + Vector3.DOWN * 0.30, Vector3(5.6, 0.60, 5.6), Basis.IDENTITY)
			pb.begin("gold")
			pb.ring(ground_pad + Vector3.UP * 0.06, Vector3.UP, 2.4, 0.12, 28, 5)
			_add_pad_label(ground_pad + Vector3.UP * 3.0, "山谷风柱入口 · 自动连跳升往西北天屿  [步入 / Y / E]")
			pillar_triggers.append({
				"id": "pillar_valley_%d" % (i + 1),
				"title": "山谷灵风柱",
				"dest_name": sp.name,
				"pos": ground_pad,
				"dest": launch_pt,
				"apex_y": plat_y + 12.0,
				"duration": clampf((plat_y - gh) / 22.0, 2.0, 3.8),
				"radius": 3.6,
				"auto_radius": 2.8,
				"vtol": 3.5,
				"chain_next_id": "pillar_relay_%d" % (i + 1),
			})

		# Outer translucent wind column (visible from afar for both glider & on-foot players).
		var cyl := CylinderMesh.new()
		cyl.top_radius = float(sp.radius) * 0.44
		cyl.bottom_radius = float(sp.radius) * 0.28
		cyl.height = span
		cyl.radial_segments = 24
		cyl.rings = 4
		cyl.cap_top = false
		cyl.cap_bottom = false
		var col_mi := MeshInstance3D.new()
		col_mi.name = "ThermalColumn_%d" % i
		col_mi.mesh = cyl
		col_mi.material_override = vortex_mat
		col_mi.position = Vector3(xz.x, base.y + span * 0.5, xz.y)
		col_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		col_mi.visibility_range_end = 820.0
		col_mi.set_meta("_batch2_sky_done", true)
		col_mi.set_meta("b3_mi_done", true)
		add_child(col_mi)

		# 5 ascending torus rings inside the thermal.
		var tor := TorusMesh.new()
		tor.inner_radius = float(sp.radius) * 0.34
		tor.outer_radius = float(sp.radius) * 0.41
		tor.rings = 24
		tor.ring_segments = 8
		var rings: Array = []
		for j in range(5):
			var r_mi := MeshInstance3D.new()
			r_mi.mesh = tor
			r_mi.material_override = ring_mat
			r_mi.position = Vector3(xz.x, base.y + span * float(j) / 5.0, xz.y)
			r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			r_mi.visibility_range_end = 780.0
			r_mi.set_meta("_batch2_sky_done", true)
			r_mi.set_meta("b3_mi_done", true)
			add_child(r_mi)
			rings.append(r_mi)
		_thermal_visuals.append({"rings": rings, "base_y": base.y, "span": span})

	var relay_mi := MeshInstance3D.new()
	relay_mi.name = "LightPillarRelayPlatforms"
	relay_mi.mesh = pb.build({"rock": mat_rock, "stone": mat_stone, "jade": mat_jade, "gold": mat_gold})
	relay_mi.set_meta("_batch2_sky_done", true)
	relay_mi.set_meta("b3_mi_done", true)
	add_child(relay_mi)
	_build_arc_guide_beads(chain_arcs)

func _build_arc_guide_beads(arcs: Array[Dictionary]) -> void:
	if arcs.is_empty():
		return
	var pts: Array[Vector3] = []
	for a in arcs:
		var p0: Vector3 = a.from
		var p1: Vector3 = a.to
		var apex_y := float(a.apex_y)
		var ctrl_y := 2.0 * apex_y - 0.5 * (p0.y + p1.y)
		for k in range(1, 12):
			var t := float(k) / 12.0
			var e := smoothstep(0.0, 1.0, t)
			var one_m := 1.0 - t
			var y := one_m * one_m * p0.y + 2.0 * one_m * t * ctrl_y + t * t * p1.y
			pts.append(Vector3(lerpf(p0.x, p1.x, e), y + 0.55, lerpf(p0.z, p1.z, e)))
	if pts.is_empty():
		return
	var bead := SphereMesh.new()
	bead.radius = 0.34
	bead.height = 0.68
	bead.radial_segments = 8
	bead.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bead
	mm.instance_count = pts.size()
	for i in range(pts.size()):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pts[i]))
	var mat := _make_glow_mat(Color("#a8fff5"), Color("#6cf5e2"), 1.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.78
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "LightPillarArcGuides"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 760.0
	mmi.set_meta("_batch2_sky_done", true)
	mmi.set_meta("b3_mi_done", true)
	mmi.set_meta("b4_done", true)
	add_child(mmi)

func _spawn_rebound_ring(at: Vector3) -> void:
	var tor := TorusMesh.new()
	tor.inner_radius = 1.2
	tor.outer_radius = 1.55
	tor.rings = 24
	tor.ring_segments = 6
	var mat := _make_glow_mat(Color("#aefcf0"), Color("#ffd873"), 2.1)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.88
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
	tw.tween_property(mi, "scale", Vector3(4.5, 4.5, 4.5), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.55)
	tw.chain().tween_callback(mi.queue_free)

func _spawn_pillar_beacon(p: Vector3, height: float, radius: float) -> void:
	var core := CylinderMesh.new()
	core.top_radius = radius * 0.52
	core.bottom_radius = radius * 0.72
	core.height = height
	core.radial_segments = 16
	core.cap_top = false
	core.cap_bottom = false
	var mat := _make_glow_mat(Color("#8dfaf0"), Color("#43e8dc"), 1.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.28
	var mi := MeshInstance3D.new()
	mi.mesh = core
	mi.material_override = mat
	mi.position = p + Vector3.UP * (height * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 680.0
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	add_child(mi)
	var br := _make_beacon_ring(p + Vector3.UP * 0.26, radius * 0.92, Color("#8af7ec"))
	_beacon_rings.append(br)

func _build_west_landing_pad() -> void:
	# Generous walkable landing deck at existing[0] (402.5, 138.05, -532).
	var builder := MeshLib.new()
	var mat_stone := _make_mat(Color("#b2bdb4"), 0.78)
	var mat_jade := _make_mat(Color("#477f75"), 0.68)
	var mat_gold := _make_glow_mat(Color("#f4dc91"), Color("#d6ae4b"), 0.65)
	_add_solid_box(builder, "stone", TARGET_WEST_ISLAND + Vector3.DOWN * 0.18, Vector3(13.0, 0.36, 13.0), Basis.IDENTITY)
	builder.begin("jade")
	builder.ring(TARGET_WEST_ISLAND + Vector3.UP * 0.04, Vector3.UP, 5.2, 0.16, 36, 5)
	builder.begin("gold")
	builder.ring(TARGET_WEST_ISLAND + Vector3.UP * 0.05, Vector3.UP, 3.2, 0.09, 32, 5)
	var mi := MeshInstance3D.new()
	mi.name = "WestSkyLandingPad"
	mi.mesh = builder.build({"stone": mat_stone, "jade": mat_jade, "gold": mat_gold})
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	add_child(mi)
	_add_pad_label(TARGET_WEST_ISLAND + Vector3.UP * 2.3, "西北云台 · 滑翔 / 光柱着陆区")

func _build_return_pads() -> void:
	var defs := [
		{
			"id": "return_moon_se",
			"title": "望月滑翔返程",
			"dest_hint": "滑翔俯瞰东湾海岸 / 海镜",
			"p": Vector3(514.0, 146.08, -600.0),
			"aim": RETURN_EAST_BEACH
		},
		{
			"id": "return_west_edge",
			"title": "云台滑翔返山",
			"dest_hint": "滑翔返回北岭与画廊山崖",
			"p": Vector3(398.0, 138.05, -522.0),
			"aim": RETURN_MAINLAND
		},
		{
			"id": "return_palace_south",
			"title": "宫苑滑翔返岬",
			"dest_hint": "御风滑降返回东岬海岸",
			"p": Vector3(466.0, 112.15, -476.0),
			"aim": RETURN_CAPE
		}
	]
	var builder := MeshLib.new()
	var mat_wood := _make_mat(Color("#6b5546"), 0.80)
	var mat_jade := _make_mat(Color("#498278"), 0.65)
	var mat_gold := _make_glow_mat(Color("#f0d88b"), Color("#d6b252"), 0.45)

	for row in defs:
		var p: Vector3 = row.p
		var aim: Vector3 = row.aim
		var dir := Vector3(aim.x - p.x, 0.0, aim.z - p.z).normalized()
		var basis := Basis.looking_at(dir, Vector3.UP)
		_add_solid_box(builder, "wood", p + Vector3.DOWN * 0.15, Vector3(4.8, 0.30, 5.4), basis)
		_add_solid_box(builder, "jade", p + dir * 2.8 + Vector3.DOWN * 0.12, Vector3(3.8, 0.24, 3.2), basis)
		builder.begin("gold")
		builder.ring(p + Vector3.UP * 0.06, Vector3.UP, 1.85, 0.08, 28, 5)
		var r := _make_beacon_ring(p + Vector3.UP * 0.30, 1.9, Color("#ffd980"))
		_beacon_rings.append(r)
		_add_pad_label(p + Vector3.UP * 2.0, row.title + "  [Y / E]")
		launch_pads.append({
			"id": row.id,
			"title": row.title,
			"dest_hint": row.dest_hint,
			"p": p,
			"aim": aim,
			"radius": 4.4,
			"launch_up": 3.0,
			"boost_time": 0.45,
			"is_return": true
		})
		return_pads.append({"id": row.id, "name": row.title, "p": p, "aim": aim})

	var mi := MeshInstance3D.new()
	mi.name = "SkyReturnGliderPads"
	mi.mesh = builder.build({"wood": mat_wood, "jade": mat_jade, "gold": mat_gold})
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	add_child(mi)

func _build_wing_rig() -> void:
	_wing_rig = Node3D.new()
	_wing_rig.name = "GliderWingVisual"
	_wing_rig.visible = false
	add_child(_wing_rig)

	var builder := MeshLib.new()
	var mat_spar := _make_mat(Color("#70513b"), 0.65)
	var mat_silk := _make_glow_mat(Color("#d8f3ec"), Color("#6ad6cb"), 0.32)
	mat_silk.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_silk.albedo_color.a = 0.88
	var mat_trim := _make_glow_mat(Color("#f4dc95"), Color("#dfb853"), 0.55)

	# Swept twin-wing canopy (-Z is forward).
	var nose := Vector3(0.0, 0.25, -1.15)
	var tail := Vector3(0.0, 0.10, 0.85)
	var tip_l := Vector3(-2.85, 0.05, 0.55)
	var tip_r := Vector3(2.85, 0.05, 0.55)
	var mid_l := Vector3(-1.35, 0.34, -0.35)
	var mid_r := Vector3(1.35, 0.34, -0.35)

	builder.begin("silk")
	builder.add_tri(nose, mid_l, tail)
	builder.add_tri(nose, tail, mid_r)
	builder.add_tri(mid_l, tip_l, tail)
	builder.add_tri(mid_r, tail, tip_r)
	builder.begin("spar")
	builder.beam(nose, tail, 0.04)
	builder.beam(nose, mid_l, 0.035)
	builder.beam(nose, mid_r, 0.035)
	builder.beam(mid_l, tip_l, 0.03)
	builder.beam(mid_r, tip_r, 0.03)
	builder.begin("trim")
	builder.beam(tip_l, tail, 0.024)
	builder.beam(tip_r, tail, 0.024)

	var wing_mi := MeshInstance3D.new()
	wing_mi.mesh = builder.build({"spar": mat_spar, "silk": mat_silk, "trim": mat_trim})
	wing_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wing_mi.set_meta("_batch2_sky_done", true)
	wing_mi.set_meta("b3_mi_done", true)
	_wing_rig.add_child(wing_mi)

	# Wingtip glowing ribbon trails.
	var trail_mat := _make_glow_mat(Color("#a8f9f0"), Color("#4de8dc"), 1.45)
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.albedo_color.a = 0.65
	var ribbon := BoxMesh.new()
	ribbon.size = Vector3(0.08, 0.025, 2.2)
	for sx in [-2.78, 2.78]:
		var tr := MeshInstance3D.new()
		tr.mesh = ribbon
		tr.material_override = trail_mat
		tr.position = Vector3(sx, 0.05, 1.65)
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tr.set_meta("_batch2_sky_done", true)
		tr.set_meta("b3_mi_done", true)
		_wing_rig.add_child(tr)
		_wing_trails.append(tr)

func _build_bounce_aura() -> void:
	var tor := TorusMesh.new()
	tor.inner_radius = 0.85
	tor.outer_radius = 1.15
	tor.rings = 24
	tor.ring_segments = 8
	var mat := _make_glow_mat(Color("#9afcf2"), Color("#42e9dc"), 1.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.72
	_bounce_aura = MeshInstance3D.new()
	_bounce_aura.name = "PillarBounceAura"
	_bounce_aura.mesh = tor
	_bounce_aura.material_override = mat
	_bounce_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bounce_aura.visible = false
	_bounce_aura.set_meta("_batch2_sky_done", true)
	_bounce_aura.set_meta("b3_mi_done", true)
	add_child(_bounce_aura)

func _update_wing_transform(dyaw: float) -> void:
	if player == null or not is_instance_valid(_wing_rig):
		return
	_wing_rig.global_position = player.global_position + Vector3(0.0, 2.02, 0.0)
	var pitch_tilt := clampf(_vel.y * 0.032, -0.35, 0.35)
	var roll_bank := clampf(dyaw * 0.55, -0.45, 0.45)
	_wing_rig.basis = Basis(Vector3.UP, _glide_yaw) * Basis(Vector3.RIGHT, pitch_tilt) * Basis(Vector3.FORWARD, roll_bank)
	for i in range(_wing_trails.size()):
		var tr: MeshInstance3D = _wing_trails[i]
		tr.scale.z = 0.8 + 0.45 * clampf(_vel.length() / 18.0, 0.3, 1.4) + 0.12 * sin(_trail_phase * 14.0 + float(i) * PI)

func _add_solid_box(builder: RefCounted, mat_key: String, p: Vector3, size: Vector3, basis: Basis) -> void:
	builder.begin(mat_key)
	builder.box(Transform3D(basis, p), size)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = Transform3D(basis, p)
	_body.add_child(cs)

func _add_pad_label(p: Vector3, words: String) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = 52
	label.pixel_size = 0.0030
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.visibility_range_begin = 2.0
	label.visibility_range_end = 95.0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
	label.global_position = p

func _make_beacon_ring(p: Vector3, radius: float, col: Color) -> MeshInstance3D:
	var tor := TorusMesh.new()
	tor.inner_radius = radius - 0.10
	tor.outer_radius = radius + 0.04
	tor.rings = 28
	tor.ring_segments = 6
	var mat := _make_glow_mat(col, col, 1.2)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.65
	var mi := MeshInstance3D.new()
	mi.mesh = tor
	mi.material_override = mat
	mi.position = p
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	add_child(mi)
	return mi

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
	_audio_sfx = AudioStreamPlayer.new()
	_audio_sfx.name = "GliderSFX"
	add_child(_audio_sfx)

func _ensure_wavs() -> void:
	if _snd_launch != null:
		return
	_snd_launch = _synth_tone([392.0, 523.25, 659.25], 0.36, 0.20)
	_snd_thermal = _synth_tone([440.0, 587.33, 880.0], 0.45, 0.14)
	_snd_land = _synth_tone([523.25, 392.0], 0.25, 0.08)
	_snd_bounce = _synth_tone([523.25, 659.25, 987.77, 1318.5], 0.48, 0.10)

func _play_sfx(which: Variant, db: float, pitch_scale: float = 1.0) -> void:
	_ensure_wavs()
	var stream: AudioStreamWAV = which as AudioStreamWAV
	if which is String:
		match which:
			"launch": stream = _snd_launch
			"thermal": stream = _snd_thermal
			"land": stream = _snd_land
			"bounce": stream = _snd_bounce
	if is_instance_valid(_audio_sfx) and stream != null:
		_audio_sfx.stream = stream
		_audio_sfx.volume_db = db
		_audio_sfx.pitch_scale = pitch_scale
		_audio_sfx.play()

func _synth_tone(freqs: Array, dur: float, noise_mix: float) -> AudioStreamWAV:
	var rate := 22050
	var count := maxi(1, int(dur * float(rate)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freqs[0] * 17.0)
	for i in range(count):
		var t := float(i) / float(rate)
		var env := sin(PI * clampf(t / dur, 0.0, 1.0)) * exp(-t * 3.2)
		var sig := 0.0
		for k in range(freqs.size()):
			sig += sin(TAU * float(freqs[k]) * t) / float(freqs.size())
		sig = sig * (1.0 - noise_mix) + rng.randf_range(-1.0, 1.0) * noise_mix
		var sample := clampi(int(sig * env * 18000.0), -32767, 32767)
		pcm.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.mix_rate = rate
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = pcm
	return wav
