extends Node3D
## Cloud cliff cableway lift (Conn 3) and orbital Moon Cloud Ferry scenic loop (Loop 2).
## Upgraded Cliff Lift:
##   - Offset non-overlapping docks (lower dock south of carriage, upper dock north of carriage + 3.8m railed pier to cloud_6).
##   - Scenic smoothstep S-curve transit (20.0s periodic / 18.0s Y/E-triggered) with 9.0s hold windows at both stations.
##   - Enclosed safety carriage with 1.35m solid side rails + animated North/South glowing energy gates with real colliders.
##   - Unified jitter-free rider carry with 360-degree mouse look and safe station handover.

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const SiteClear = preload("res://scripts/renewal/site_clear.gd")

const LIFT_TOP := Vector3(380.0, 140.0, -520.0)
const CLOUD6_CENTER := Vector3(380.0, 140.0, -550.0)
const FERRY_PIER_LAND := Vector3(490.0, 146.0, -592.0)
const FERRY_PIER_TIP := Vector3(490.0, 146.0, -577.0)
const FERRY_DOCK_POS := Vector3(490.0, 145.6, -572.5)
const FERRY_PERIOD := 42.0

const LIFT_HOLD_SEC := 9.0
const LIFT_TRAVEL_SEC := 20.0
const LIFT_TRIGGER_TRAVEL_SEC := 19.0
const LIFT_SUMMON_EMPTY_SEC := 9.5
const LIFT_CYCLE := 58.0 # 2 * (LIFT_HOLD_SEC + LIFT_TRAVEL_SEC)

var layer: Node
var player: CharacterBody3D

var lift_bottom: Vector3 = Vector3(260.0, 42.65, -310.0)
var lift_top: Vector3 = LIFT_TOP
var lift_bottom_dock: Vector3 = Vector3(260.0, 42.65, -304.62)
var lift_top_dock: Vector3 = Vector3(380.0, 140.0, -525.38)
var lift_carriage: AnimatableBody3D
var lift_progress: float = 0.0
var _lift_time: float = 0.0

# Smooth manual/triggered lift travel state (replaces legacy rocket speed)
var _lift_manual_active: bool = false
var _lift_manual_from: float = 0.0
var _lift_manual_to: float = 0.0
var _lift_manual_elapsed: float = 0.0
var _lift_manual_duration: float = LIFT_TRIGGER_TRAVEL_SEC
var _lift_start_delay: float = 0.0

# Animated North/South safety energy gates
var _gate_south_mesh: MeshInstance3D
var _gate_north_mesh: MeshInstance3D
var _gate_south_col: CollisionShape3D
var _gate_north_col: CollisionShape3D
var _gate_south_closed: float = 0.0
var _gate_north_closed: float = 1.0

var ferry_pier: Vector3 = FERRY_PIER_TIP
var ferry_waypoints: PackedVector3Array = PackedVector3Array()
var ferry_node: Node3D
var riding: bool = false
var _ferry_curve: Curve3D
var _ferry_dist: float = 0.0
var _ferry_elapsed: float = 0.0
var _ferry_lap_notified: bool = false

var _body: StaticBody3D
var _seat_marker: Node3D
var _ferry_lantern: MeshInstance3D
var _phase: float = 0.0
var _on_carriage: bool = false
var _lift_carry_active: bool = false
var _lift_going_up: bool = true
var _last_carriage_pos: Vector3 = Vector3.ZERO
var _stride: float = 0.0
var _clear_timer: float = 0.0

var _audio_sfx: AudioStreamPlayer
var _snd_chime: AudioStreamWAV
var _snd_bell: AudioStreamWAV

func setup(owner_layer: Node) -> void:
	if is_instance_valid(_body):
		return
	layer = owner_layer
	player = owner_layer.player
	# Run before travel_play (-100) so carriage displacement & carry lockstep cleanly with zero jitter.
	process_physics_priority = -110

	var base_h := _height(260.0, -310.0)
	var dock_max_h := base_h
	for sx in [-3.8, -1.8, 0.0, 1.8, 3.8]:
		for sz in [-2.0, 0.0, 2.5, 5.4, 8.4]:
			dock_max_h = maxf(dock_max_h, _height(260.0 + sx, -310.0 + sz))
	# Elevate lower station cleanly above voxel TerrainStrata terraces across the full south dock footprint.
	lift_bottom = Vector3(260.0, maxf(base_h + 1.35, dock_max_h + 1.15), -310.0)
	lift_bottom_dock = lift_bottom + Vector3(0.0, 0.0, 5.38)
	lift_top = LIFT_TOP
	lift_top_dock = lift_top + Vector3(0.0, 0.0, -5.38)

	_body = StaticBody3D.new()
	_body.name = "SkyFerrySolids"
	add_child(_body)

	_build_audio()
	_build_cliff_lift()
	_build_ferry_loop()
	if layer.get("stream") != null:
		var st: Node = layer.get("stream")
		if is_instance_valid(st) and not st.child_entered_tree.is_connected(_on_stream_child):
			st.child_entered_tree.connect(_on_stream_child)
	call_deferred("_sync_lower_dock_clearance")
	print("SKY_FERRY ready lift_bottom=%s lift_top=%s travel=%.1fs hold=%.1fs ferry_len=%.1fm" % [
		str(lift_bottom), str(lift_top), LIFT_TRAVEL_SEC, LIFT_HOLD_SEC, _ferry_curve.get_baked_length()
	])

func is_riding() -> bool:
	return riding

func is_on_lift() -> bool:
	return _on_carriage or _lift_carry_active

func is_lift_in_transit() -> bool:
	return lift_progress > 0.005 and lift_progress < 0.995

func in_dock_zone(p: Vector3) -> bool:
	# Lower offset dock (z = +2.38..+8.38 from lift_bottom) + south/west approach ramps.
	if p.x >= lift_bottom.x - 9.5 and p.x <= lift_bottom.x + 5.0:
		if p.z >= lift_bottom.z - 3.2 and p.z <= lift_bottom.z + 14.5:
			if absf(p.y - lift_bottom.y) < 4.5:
				return true
	# Carriage deck & immediate vicinity.
	if _on_carriage or _lift_carry_active:
		return true
	if is_instance_valid(lift_carriage) and p.distance_to(lift_carriage.global_position) < 4.2:
		return true
	# Upper offset dock (z = -2.38..-8.38 from lift_top) + 3.8m railed pier north to cloud_6 (-550).
	if absf(p.x - 380.0) < 5.5 and p.z >= -554.0 and p.z <= -517.0 and absf(p.y - 140.0) < 3.5:
		return true
	# Moon south ferry pier.
	if absf(p.x - 490.0) < 4.5 and p.z >= -596.0 and p.z <= -574.0 and absf(p.y - 146.0) < 3.0:
		return true
	return false

func _near_lower_station(p: Vector3) -> bool:
	return absf(p.x - lift_bottom.x) <= 5.2 and p.z >= lift_bottom.z - 2.6 and p.z <= lift_bottom.z + 9.4 and absf(p.y - lift_bottom.y) <= 3.5

func _near_upper_station(p: Vector3) -> bool:
	return absf(p.x - lift_top.x) <= 5.2 and p.z >= lift_top.z - 9.4 and p.z <= lift_top.z + 2.6 and absf(p.y - lift_top.y) <= 3.5

func _hold_remaining_sec() -> int:
	if _lift_manual_active:
		return 0
	if lift_progress <= 0.005:
		return maxi(1, int(ceil(maxf(0.0, LIFT_HOLD_SEC - _lift_time))))
	if lift_progress >= 0.995:
		var top_start := LIFT_HOLD_SEC + LIFT_TRAVEL_SEC
		return maxi(1, int(ceil(maxf(0.0, (top_start + LIFT_HOLD_SEC) - _lift_time))))
	return 0

func lift_status_text() -> String:
	if not _lift_carry_active:
		return ""
	var pct := int(round((lift_progress if _lift_going_up else (1.0 - lift_progress)) * 100.0))
	var dest_name := "西云礁天际上站" if _lift_going_up else "画廊北崖下站"
	var eta := _lift_eta_seconds()
	return "云缆平稳驶往%s (%d%% · 约 %ds)  ·  安全光闸已闭锁  ·  鼠标 360° 自由观景" % [dest_name, pct, eta]

func _lift_eta_seconds() -> int:
	if _lift_manual_active:
		return maxi(1, int(ceil(maxf(0.0, _lift_manual_duration - _lift_manual_elapsed))))
	var t := _lift_time
	if t >= LIFT_HOLD_SEC and t < LIFT_HOLD_SEC + LIFT_TRAVEL_SEC:
		return maxi(1, int(ceil((LIFT_HOLD_SEC + LIFT_TRAVEL_SEC) - t)))
	if t >= 2.0 * LIFT_HOLD_SEC + LIFT_TRAVEL_SEC:
		return maxi(1, int(ceil(LIFT_CYCLE - t)))
	return 1

func hint(p: Vector3) -> String:
	if riding or _lift_carry_active:
		return ""
	if p.distance_to(FERRY_PIER_TIP) < 6.5 or p.distance_to(FERRY_PIER_LAND) < 4.8 or (is_instance_valid(ferry_node) and p.distance_to(ferry_node.global_position) < 7.5):
		return "Y / E  登乘巡云木舟 · 环游望月诸礁"
	if _on_carriage:
		var rem := _hold_remaining_sec()
		if lift_progress <= 0.005:
			return "云缆停靠画廊下站（%ds 后自动启程） · 按 Y / E 立即发车前往西云礁" % rem
		if lift_progress >= 0.995:
			return "云缆已靠西云礁上站 · 请步出北侧码头（%ds 后返程 · 按 Y / E 立即返程）" % rem
		return "云缆平稳行进中 · 安全护栏与光闸已闭锁"
	if _near_lower_station(p):
		if lift_progress > 0.005:
			return "Y / E  召唤云缆轿厢至画廊北崖下站（当前位置 %d%%）" % int(round(lift_progress * 100.0))
		return "Y / E  乘云缆前往西云礁上站（可步入轿厢 · %ds 后发车）" % _hold_remaining_sec()
	if _near_upper_station(p):
		if lift_progress < 0.995:
			return "Y / E  召唤云缆轿厢至西云礁上站（当前位置 %d%%）" % int(round(lift_progress * 100.0))
		return "Y / E  乘云缆返回画廊北崖下站（可步入轿厢 · %ds 后发车）" % _hold_remaining_sec()
	return ""

func interact(p: Vector3) -> bool:
	if _lift_carry_active or (is_instance_valid(player) and player.has_meta("sky_lift_attached")):
		return false
	if riding:
		exit_ferry()
		return true
	if p.distance_to(FERRY_PIER_TIP) < 6.5 or p.distance_to(FERRY_PIER_LAND) < 4.8 or (is_instance_valid(ferry_node) and p.distance_to(ferry_node.global_position) < 7.5):
		board_ferry()
		return true
	if _on_carriage:
		var next_target := 1.0 if lift_progress < 0.5 else 0.0
		_start_manual_lift(next_target, LIFT_TRIGGER_TRAVEL_SEC, true)
		_enter_lift_carry(next_target > 0.5, false)
		_play_sfx("bell", -6.0)
		if layer.main != null:
			layer.main.call("notify", "云缆平稳发车 · 正驶往" + ("西云礁天际上站" if next_target > 0.5 else "画廊北崖下站"))
		return true
	if _near_lower_station(p):
		if lift_progress > 0.005:
			summon_lift(true)
		else:
			_board_lift_carriage(lift_bottom, 1.0)
		return true
	if _near_upper_station(p):
		if lift_progress < 0.995:
			summon_lift(false)
		else:
			_board_lift_carriage(lift_top, 0.0)
		return true
	return false

func summon_lift(to_bottom: bool) -> void:
	var target := 0.0 if to_bottom else 1.0
	_start_manual_lift(target, LIFT_SUMMON_EMPTY_SEC, false)
	_play_sfx("bell", -7.5)
	if layer.main != null:
		layer.main.call("notify", "已呼唤云缆轿厢 · 正平稳驶向" + ("画廊北崖下站" if to_bottom else "西云礁上站"))

func _start_manual_lift(target: float, base_duration: float, has_rider: bool) -> void:
	_lift_manual_active = true
	_lift_manual_from = lift_progress
	_lift_manual_to = clampf(target, 0.0, 1.0)
	_lift_manual_elapsed = 0.0
	var span := maxf(0.18, absf(_lift_manual_to - _lift_manual_from))
	_lift_manual_duration = maxf(3.0, base_duration * span) if has_rider else maxf(2.5, base_duration * span)
	_lift_going_up = _lift_manual_to > _lift_manual_from

func _board_lift_carriage(_station: Vector3, next_target: float) -> void:
	if player == null or not is_instance_valid(lift_carriage):
		return
	var boat: Node = player.get("boat_controller")
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty() and boat.has_method("leave_for_travel"):
		await boat.call("leave_for_travel")
	_start_manual_lift(next_target, LIFT_TRIGGER_TRAVEL_SEC, true)
	_enter_lift_carry(next_target > 0.5, true)
	_lift_start_delay = 0.25
	_play_sfx("bell", -6.0)
	if layer.main != null:
		layer.main.call("notify", "已登乘云缆 · 光闸闭锁 · 平稳驶往" + ("西云礁天际上站" if next_target > 0.5 else "画廊北崖下站"))

func _enter_lift_carry(going_up: bool, recenter: bool) -> void:
	if player == null or not is_instance_valid(lift_carriage):
		return
	if layer.get("travel_play") != null and layer.travel_play.has_method("release_motion_for_travel"):
		layer.travel_play.release_motion_for_travel()
	_on_carriage = true
	_lift_carry_active = true
	_lift_going_up = going_up
	player.set_meta("sky_transport_active", true)
	player.set_meta("sky_lift_attached", true)
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	if recenter:
		var dest := lift_carriage.global_position + Vector3(0.0, 0.06, 0.0)
		layer.teleport(dest)
		player.reset_physics_interpolation()
	else:
		# Gently nudge inside clear interior margins before gates close.
		var rel := player.global_position - lift_carriage.global_position
		rel.x = clampf(rel.x, -1.65, 1.65)
		rel.z = clampf(rel.z, -1.65, 1.65)
		rel.y = maxf(0.04, clampf(rel.y, 0.04, 0.35))
		player.global_position = lift_carriage.global_position + rel
		player.reset_physics_interpolation()

func _exit_lift_carry(arrived_top: bool) -> void:
	if not _lift_carry_active:
		return
	_lift_carry_active = false
	if player == null:
		return
	player.remove_meta("sky_lift_attached")
	player.remove_meta("sky_transport_active")
	player.velocity = Vector3.ZERO
	var safe_pos := lift_carriage.global_position + Vector3(0.0, 0.08, -0.5 if arrived_top else 0.5)
	# Keep player's current safe XZ if already comfortably inside carriage.
	var rel := player.global_position - lift_carriage.global_position
	if absf(rel.x) <= 1.75 and absf(rel.z) <= 1.75:
		safe_pos = lift_carriage.global_position + Vector3(rel.x, 0.06, rel.z)
	player.global_position = safe_pos
	player.reset_physics_interpolation()
	player.set_physics_process(true)
	if player.has_method("reset_jump_state"):
		player.call("reset_jump_state")
	if layer.get("safety") != null:
		var dock_safe := (lift_top_dock if arrived_top else lift_bottom_dock) + Vector3.UP * 0.10
		layer.safety.safe_point = dock_safe
		layer.safety.has_safe = true
		if layer.safety.has_method("on_post_travel"):
			layer.safety.call("on_post_travel", dock_safe)
	_play_sfx("chime", -6.0)
	if layer.main != null:
		var msg := "云缆已靠西云礁上站 · 北侧光闸已开启，请步出码头（9s 后返程）" if arrived_top else "云缆已靠画廊北崖下站 · 南侧光闸已开启，请步出码头（9s 后启程）"
		layer.main.call("notify", msg)

func board_ferry() -> void:
	if riding or _lift_carry_active or player == null or player.has_meta("sky_lift_attached") or not is_instance_valid(ferry_node):
		return
	if layer.get("travel_play") != null and layer.travel_play.has_method("_leave_local_motion"):
		layer.travel_play._leave_local_motion()
	var boat: Node = player.get("boat_controller")
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty() and boat.has_method("leave_for_travel"):
		await boat.call("leave_for_travel")
	if ferry_node.global_position.distance_to(FERRY_DOCK_POS) > 22.0:
		_ferry_dist = 0.0
		_update_ferry_pose(0.0)

	riding = true
	_ferry_elapsed = 0.0
	_ferry_lap_notified = false
	if layer.get("travel_play") != null:
		layer.travel_play.in_flight = true
		layer.travel_play.flight_from = FERRY_PIER_LAND + Vector3.UP * 0.12
		layer.travel_play.flight_label = "巡云木舟"

	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player.set_meta("sky_transport_active", true)
	player.set("enabled", true)
	var seat := _seat_world_pos()
	player.global_position = seat
	if player.has_method("sit_at"):
		player.call("sit_at", seat, ferry_node.rotation.y)
	_play_sfx("chime", -4.0)
	if layer.main != null:
		layer.main.call("notify", "巡云木舟启航 · 可移动鼠标环望群岛 · 按 Y / E / Esc 返回渡口")

func exit_ferry() -> void:
	if not riding or player == null:
		return
	riding = false
	player.remove_meta("sky_transport_active")
	if layer.get("travel_play") != null:
		layer.travel_play.in_flight = false
		layer.travel_play._jump_buffer = 0.0
		layer.travel_play._jumps_used = 0
		layer.travel_play._jump_down = Input.is_key_pressed(KEY_SPACE)
	var land_pos := FERRY_PIER_LAND + Vector3(0.0, 0.15, 2.5)
	layer.teleport(land_pos)
	player.set_physics_process(true)
	if player.has_method("stand_up"):
		player.call("stand_up")
	player.global_position = land_pos
	player.reset_physics_interpolation()
	if player.has_method("reset_jump_state"):
		player.call("reset_jump_state")
	if layer.get("safety") != null:
		layer.safety.safe_point = land_pos
		layer.safety.has_safe = true
		if layer.safety.has_method("on_post_travel"):
			layer.safety.call("on_post_travel", land_pos)
	_play_sfx("bell", -6.0)
	if layer.main != null:
		layer.main.call("notify", "已返回望月南渡口")

func step_ride(delta: float) -> void:
	if not riding or player == null:
		return
	_ferry_elapsed += delta
	if not _ferry_lap_notified and _ferry_elapsed >= FERRY_PERIOD:
		_ferry_lap_notified = true
		if layer.main != null:
			layer.main.call("notify", "已巡游望月诸礁一周 · 按 Y / E / 空格 / Esc 随时返回渡口")
	var seat := _seat_world_pos()
	player.global_position = seat
	player.velocity = Vector3.ZERO

func handle_ride_key(keycode: int) -> bool:
	if not riding:
		return false
	if keycode in [KEY_ESCAPE, KEY_Y, KEY_E, KEY_SPACE]:
		exit_ferry()
		return true
	return false

func ride_status_text() -> String:
	if not riding:
		return ""
	var pct := int(fmod(_ferry_elapsed / FERRY_PERIOD, 1.0) * 100.0)
	return "巡云木舟环航中 (%d%%)  ·  鼠标自由观景  ·  Y / E / 空格 / Esc 返回渡口" % pct

func _physics_process(delta: float) -> void:
	_step_lift(delta)
	_step_ferry(delta)

func _process(delta: float) -> void:
	_phase += delta
	if is_instance_valid(_ferry_lantern):
		_ferry_lantern.position.y = 2.05 + 0.08 * sin(_phase * 2.4)
	_animate_lift_gates(delta)
	_clear_timer += delta
	if _clear_timer >= 0.18:
		_clear_timer = 0.0
		_sync_lower_dock_clearance()

func _on_stream_child(node: Node) -> void:
	if node == null:
		return
	var nm := str(node.name)
	if nm in ["Cell_2_-4", "Cell_2_-3", "DistantWorld"]:
		call_deferred("_sync_lower_dock_clearance")

func _sync_lower_dock_clearance() -> void:
	if layer == null or layer.get("stream") == null:
		return
	var stream: Node = layer.get("stream")
	if not is_instance_valid(stream):
		return
	var x_min := 252.5
	var x_max := 267.5
	var z_min := -315.5
	var z_max := -296.0
	var y_min := lift_bottom.y - 4.5
	var y_max := lift_bottom.y + 14.0
	for cpath in ["Cell_2_-4", "Cell_2_-3", "DistantWorld/Far_2_-4", "DistantWorld/Far_2_-3"]:
		var cell: Node = stream.get_node_or_null(cpath)
		if cell == null:
			continue
		var phase := "b4" if cell.has_meta("b4_cell_done") else ("b3" if cell.has_meta("b3_cell_done") else "raw")
		if str(cell.get_meta("sky_ferry_dock_clear_phase", "")) == phase:
			continue
		var mmis := cell.find_children("*", "MultiMeshInstance3D", true, false)
		for n in mmis:
			var mmi := n as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null or mmi.multimesh.instance_count == 0:
				continue
			var node_name := str(mmi.name)
			if SiteClear.is_b3_non_foliage_name(node_name):
				continue
			var mm := mmi.multimesh
			var buf := SiteClear.get_valid_buffer(mm, false)
			if buf.is_empty():
				continue
			var gxf := mmi.global_transform
			var msz := mm.mesh.get_aabb().size
			var keep := PackedInt32Array()
			var changed := false
			for i in range(mm.instance_count):
				var lxf := SiteClear.get_instance_xf(mm, buf, i)
				var wxf := gxf * lxf
				var wp := wxf.origin
				if wp.x < x_min or wp.x > x_max or wp.z < z_min or wp.z > z_max or wp.y < y_min or wp.y > y_max:
					keep.append(i)
					continue
				var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
				var sz := Vector3(msz.x * sc.x, msz.y * sc.y, msz.z * sc.z)
				var col := SiteClear.get_instance_col(mm, buf, i)
				if SiteClear.is_lantern_glow_color(col) or SiteClear.is_balustrade_or_sign_piece(col, sz):
					keep.append(i)
					continue
				# Strip trees, foliage, trunks, shrubs, flowers, and boulders obstructing the lower dock & boarding mouth.
				var is_obst := SiteClear.is_vegetation_instance(node_name, col, sz) \
					or SiteClear.is_tree_trunk(col, sz) \
					or SiteClear.is_bark_color(col) \
					or (maxf(sz.x, sz.z) <= 3.6 and sz.y <= 3.6)
				if is_obst:
					changed = true
				else:
					keep.append(i)
			if changed:
				SiteClear.apply_mmi_edits(mmi, keep, {}, false)
		# Disable any streamed tree-trunk / boulder StaticBody3D colliders inside the lower dock corridor (never touch TerrainStrata).
		var bodies := cell.find_children("*", "StaticBody3D", true, false)
		for bn in bodies:
			var sb := bn as StaticBody3D
			if sb == null:
				continue
			var sbn := str(sb.name).to_lower()
			if sbn.contains("terrain") or sbn.contains("road") or sbn.contains("skyferry"):
				continue
			for ch in sb.get_children():
				var cs := ch as CollisionShape3D
				if cs == null or cs.disabled or cs.shape == null:
					continue
				var pos := cs.global_position
				if pos.x < x_min + 0.5 or pos.x > x_max - 0.5 or pos.z < z_min + 0.5 or pos.z > z_max - 0.5:
					continue
				if pos.y < lift_bottom.y - 2.5 or pos.y > lift_bottom.y + 8.5:
					continue
				var max_xz := 99.0
				if cs.shape is BoxShape3D:
					var bs := (cs.shape as BoxShape3D).size
					max_xz = maxf(bs.x, bs.z)
				elif cs.shape is CylinderShape3D:
					max_xz = (cs.shape as CylinderShape3D).radius * 2.0
				elif cs.shape is CapsuleShape3D:
					max_xz = (cs.shape as CapsuleShape3D).radius * 2.0
				elif cs.shape is SphereShape3D:
					max_xz = (cs.shape as SphereShape3D).radius * 2.0
				if max_xz <= 4.2:
					cs.set_deferred("disabled", true)
		cell.set_meta("sky_ferry_dock_clear_phase", phase)

func _step_lift(delta: float) -> void:
	if not is_instance_valid(lift_carriage):
		return
	var prev_progress := lift_progress
	if _lift_start_delay > 0.0:
		_lift_start_delay = maxf(0.0, _lift_start_delay - delta)
		_update_gate_colliders()
		if _lift_carry_active and player != null:
			_step_lift_rider_motion(Vector3.ZERO, delta)
		return

	var manual_arrived := false
	if _lift_manual_active:
		_lift_manual_elapsed += delta
		var u := clampf(_lift_manual_elapsed / maxf(0.5, _lift_manual_duration), 0.0, 1.0)
		var eased := smoothstep(0.0, 1.0, u)
		if u >= 1.0:
			lift_progress = _lift_manual_to
			_lift_manual_active = false
			manual_arrived = true
			# Start the FULL 9.0s hold window cleanly at whichever station we reached!
			_lift_time = 0.0 if lift_progress < 0.5 else (LIFT_HOLD_SEC + LIFT_TRAVEL_SEC)
		else:
			var a := 0.0052 if _lift_manual_from <= 0.005 else (0.9948 if _lift_manual_from >= 0.995 else _lift_manual_from)
			var b := 0.0052 if _lift_manual_to <= 0.005 else (0.9948 if _lift_manual_to >= 0.995 else _lift_manual_to)
			lift_progress = lerpf(a, b, eased)
	else:
		_lift_time = fmod(_lift_time + delta, LIFT_CYCLE)
		# Schedule:
		#   0..9s: hold bottom (0.0)
		#   9..29s: ascend (20.0s smoothstep S-curve mapped cleanly across 0.0052..0.9948)
		#   29..38s: hold top (1.0)
		#   38..58s: descend (20.0s smoothstep S-curve mapped cleanly across 0.9948..0.0052)
		var t_asc_end := LIFT_HOLD_SEC + LIFT_TRAVEL_SEC
		var t_top_end := t_asc_end + LIFT_HOLD_SEC
		if _lift_time < LIFT_HOLD_SEC:
			lift_progress = 0.0
		elif _lift_time < t_asc_end:
			var frac := (_lift_time - LIFT_HOLD_SEC) / LIFT_TRAVEL_SEC
			lift_progress = lerpf(0.0052, 0.9948, smoothstep(0.0, 1.0, frac))
			_lift_going_up = true
		elif _lift_time < t_top_end:
			lift_progress = 1.0
		else:
			var frac := (_lift_time - t_top_end) / LIFT_TRAVEL_SEC
			lift_progress = lerpf(0.9948, 0.0052, smoothstep(0.0, 1.0, frac))
			_lift_going_up = false

	var next_pos := _lift_position_at(lift_progress)
	var move_delta := next_pos - _last_carriage_pos
	lift_carriage.global_position = next_pos
	_last_carriage_pos = next_pos
	_update_gate_colliders()

	var now_in_transit := is_lift_in_transit()
	var was_in_transit := prev_progress > 0.005 and prev_progress < 0.995

	# Check player presence & unified carry
	if player == null or riding:
		return
	var other_flight: bool = layer.get("travel_play") != null and bool(layer.travel_play.in_flight)
	if other_flight:
		return

	if _lift_carry_active:
		_step_lift_rider_motion(move_delta, delta)
		if manual_arrived or (was_in_transit and not now_in_transit):
			_exit_lift_carry(lift_progress >= 0.5)
		return

	# Check if player walked inside the carriage on foot.
	var prev_car_pos := next_pos - move_delta
	var rel := player.global_position - prev_car_pos
	var inside := absf(rel.x) <= 2.15 and absf(rel.z) <= 2.15 and rel.y >= -0.45 and rel.y <= 2.5
	_on_carriage = inside
	if inside and (now_in_transit or move_delta.length_squared() > 1e-6):
		# Seamlessly engage unified carry the moment the carriage departs with a walk-in passenger!
		_enter_lift_carry(lift_progress >= prev_progress, false)
		_step_lift_rider_motion(move_delta, delta)
		if layer.main != null:
			layer.main.call("notify", "云缆启程 · 安全光闸已闭锁 · 鼠标可 360° 自由观景")

func _step_lift_rider_motion(move_delta: Vector3, delta: float) -> void:
	if player == null or not is_instance_valid(lift_carriage):
		return
	# Lockstep carriage translation first -> zero lag or slip!
	player.global_position += move_delta
	# Allow subtle interior strolling while colliding against the real 1.35m rails & closed energy gates!
	if bool(player.get("enabled")) and not bool(player.get("seated")):
		var move := Vector2(
			float(_key(KEY_D, KEY_RIGHT)) - float(_key(KEY_A, KEY_LEFT)),
			float(_key(KEY_W, KEY_UP)) - float(_key(KEY_S, KEY_DOWN))
		).limit_length()
		if move.length_squared() > 0.01:
			var yaw: float = float(player.get("yaw"))
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var side := Vector3(cos(yaw), 0.0, -sin(yaw))
			var speed: float = minf(3.6, float(player.get("walk_speed")))
			var horiz := (fwd * move.y + side * move.x) * speed
			player.velocity = Vector3(horiz.x, 0.0, horiz.z)
			player.move_and_slide()
			var fig: Variant = player.get("figure")
			if fig is Node3D and horiz.length_squared() > 0.01:
				(fig as Node3D).rotation.y = atan2(-horiz.x, -horiz.z)
				_stride += horiz.length() * delta * 0.9
		else:
			player.velocity = Vector3.ZERO
	# Belt-and-suspenders interior containment so lateral push can NEVER eject the rider from the carriage.
	var car_pos := lift_carriage.global_position
	var rel := player.global_position - car_pos
	rel.x = clampf(rel.x, -1.72, 1.72)
	rel.z = clampf(rel.z, -1.72, 1.72)
	rel.y = 0.04
	player.global_position = car_pos + rel
	player.velocity = Vector3.ZERO

func _update_gate_colliders() -> void:
	# South gate opens ONLY when docked at bottom (progress <= 0.005).
	# North gate opens ONLY when docked at top (progress >= 0.995).
	# BOTH are closed & solid throughout transit (0.005 < progress < 0.995)!
	var south_open := lift_progress <= 0.005 and not (_lift_manual_active and _lift_manual_to > 0.5)
	var north_open := lift_progress >= 0.995 and not (_lift_manual_active and _lift_manual_to < 0.5)
	if is_instance_valid(_gate_south_col):
		_gate_south_col.disabled = south_open
	if is_instance_valid(_gate_north_col):
		_gate_north_col.disabled = north_open

func _animate_lift_gates(delta: float) -> void:
	var south_target := 0.0 if (is_instance_valid(_gate_south_col) and _gate_south_col.disabled) else 1.0
	var north_target := 0.0 if (is_instance_valid(_gate_north_col) and _gate_north_col.disabled) else 1.0
	_gate_south_closed = move_toward(_gate_south_closed, south_target, delta * 3.8)
	_gate_north_closed = move_toward(_gate_north_closed, north_target, delta * 3.8)
	if is_instance_valid(_gate_south_mesh):
		_gate_south_mesh.visible = _gate_south_closed > 0.02
		_gate_south_mesh.scale = Vector3(1.0, maxf(0.02, _gate_south_closed), 1.0)
		_gate_south_mesh.position.y = 0.62 * _gate_south_closed
	if is_instance_valid(_gate_north_mesh):
		_gate_north_mesh.visible = _gate_north_closed > 0.02
		_gate_north_mesh.scale = Vector3(1.0, maxf(0.02, _gate_north_closed), 1.0)
		_gate_north_mesh.position.y = 0.62 * _gate_north_closed

func _key(code: Key, arrow: Key) -> bool:
	return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code) or Input.is_key_pressed(arrow)

func _lift_position_at(t: float) -> Vector3:
	# Map transit band [0.0052, 0.9948] continuously across [0, 1] so dock arrival/departure is 100% flush at 0.005 / 0.995.
	var u := clampf((t - 0.0052) / 0.9896, 0.0, 1.0)
	var p := lift_bottom.lerp(lift_top, u)
	# Subtle graceful upward catenary lift early so carriage clears cliff terrain smoothly.
	p.y += sin(u * PI) * 8.5
	return p

func _step_ferry(delta: float) -> void:
	if not is_instance_valid(ferry_node) or _ferry_curve == null:
		return
	var total := _ferry_curve.get_baked_length()
	var speed := total / FERRY_PERIOD
	_ferry_dist = fmod(_ferry_dist + speed * delta, total)
	_update_ferry_pose(delta)

func _update_ferry_pose(_delta: float) -> void:
	var total := _ferry_curve.get_baked_length()
	var pos := _ferry_curve.sample_baked(_ferry_dist)
	var ahead := _ferry_curve.sample_baked(fmod(_ferry_dist + 1.2, total))
	var fwd := (ahead - pos).normalized()
	pos.y += sin(_phase * 1.6) * 0.14
	ferry_node.global_position = pos
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() > 0.0001:
		var yaw_basis := Basis.looking_at(flat_fwd.normalized(), Vector3.UP)
		var pitch := clampf(fwd.y * 0.35, -0.22, 0.22)
		var roll := sin(_phase * 1.1) * 0.04
		ferry_node.global_basis = yaw_basis * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll)

func _seat_world_pos() -> Vector3:
	if is_instance_valid(_seat_marker):
		return _seat_marker.global_position
	return ferry_node.global_position + Vector3.UP * 0.45

func _build_cliff_lift() -> void:
	var mat_stone := _make_mat(Color("#848e86"), 0.84)
	var mat_wood := _make_mat(Color("#6b5546"), 0.78)
	var mat_jade := _make_mat(Color("#3f7b71"), 0.66)
	var mat_gold := _make_glow_mat(Color("#edd38c"), Color("#cfa84d"), 0.50)

	var builder := MeshLib.new()

	# 1. LOWER OFFSET DOCK (south of parked carriage: z = +2.38 .. +8.38 from lift_bottom, top flush at lift_bottom.y).
	# Zero overlap with parked carriage (carriage spans z = -2.30 .. +2.30). Deep 4.6m foundation grounds cleanly into cliff.
	var low_dock_center := lift_bottom + Vector3(0.0, -2.30, 5.38)
	_add_solid_box(builder, "stone", low_dock_center, Vector3(7.6, 4.60, 6.0), Basis.IDENTITY)
	# Decorative jade boarding threshold strip flush on north edge of lower dock.
	builder.begin("jade")
	builder.box(Transform3D(Basis.IDENTITY, lift_bottom + Vector3(0.0, -0.02, 2.58)), Vector3(5.0, 0.05, 0.38))

	# South approach ramp from lower dock (z = +8.38 -> +14.0) matching hillside height smoothly.
	var south_foot_h := _height(lift_bottom.x, lift_bottom.z + 14.0)
	var south_drop := clampf(lift_bottom.y - (south_foot_h - 0.12), 0.20, 3.6)
	var south_pitch := atan2(south_drop, 5.6)
	var south_ramp_c := lift_bottom + Vector3(0.0, -south_drop * 0.5 - 0.42, 11.05)
	_add_solid_box(builder, "stone", south_ramp_c, Vector3(4.6, 0.85, 6.0), Basis(Vector3.RIGHT, south_pitch))

	# West approach ramp from lower dock (x = -3.8 -> -9.4) matching nearby trail smoothly.
	var west_foot_h := _height(lift_bottom.x - 9.4, lift_bottom.z + 5.38)
	var west_drop := clampf(lift_bottom.y - (west_foot_h - 0.12), 0.20, 3.6)
	var west_roll := atan2(west_drop, 5.6)
	var west_ramp_c := lift_bottom + Vector3(-6.45, -west_drop * 0.5 - 0.42, 5.38)
	_add_solid_box(builder, "stone", west_ramp_c, Vector3(6.0, 0.85, 4.4), Basis(Vector3.BACK, west_roll))

	# Lower dock outer east safety curb (leaving south & west approaches and full north boarding mouth wide open).
	_add_solid_box(builder, "jade", lift_bottom + Vector3(3.62, 0.45, 5.38), Vector3(0.24, 0.90, 5.8), Basis.IDENTITY)

	# Lower portal posts strictly OUTSIDE carriage width (sx = +/- 3.1) on the dock edge (z = +2.68).
	for sx in [-3.1, 3.1]:
		_add_solid_box(builder, "wood", lift_bottom + Vector3(sx, 2.1, 2.68), Vector3(0.30, 4.2, 0.30), Basis.IDENTITY)
	builder.begin("jade")
	builder.beam(lift_bottom + Vector3(-3.35, 4.15, 2.68), lift_bottom + Vector3(3.35, 4.15, 2.68), 0.22)
	builder.begin("gold")
	builder.beam(lift_bottom + Vector3(-3.35, 4.35, 2.68), lift_bottom + Vector3(3.35, 4.35, 2.68), 0.08)

	# 2. UPPER OFFSET DOCK (north of parked carriage: z = -2.38 .. -8.38 from lift_top, top flush at y = 140.0).
	# Zero overlap with parked carriage (carriage spans z = -2.30 .. +2.30 around lift_top).
	_add_solid_box(builder, "jade", lift_top + Vector3(0.0, -0.24, -5.38), Vector3(7.4, 0.48, 6.0), Basis.IDENTITY)
	# Subtle tapered stone base beneath upper dock for architectural grounding.
	builder.begin("stone")
	builder.box(Transform3D(Basis.IDENTITY, lift_top + Vector3(0.0, -0.82, -5.38)), Vector3(5.8, 0.68, 4.6))
	# Upper dock east/west side safety rails & corner shoulder guards joining the 3.8m pier.
	for sx in [-3.56, 3.56]:
		_add_solid_box(builder, "jade", lift_top + Vector3(sx, 0.48, -5.38), Vector3(0.22, 0.96, 5.9), Basis.IDENTITY)
	for sx_pair in [[-3.56, -1.90], [1.90, 3.56]]:
		var mx := (float(sx_pair[0]) + float(sx_pair[1])) * 0.5
		var w := absf(float(sx_pair[1]) - float(sx_pair[0]))
		_add_solid_box(builder, "jade", lift_top + Vector3(mx, 0.48, -8.30), Vector3(w, 0.96, 0.22), Basis.IDENTITY)

	# Upper portal posts strictly OUTSIDE carriage width (sx = +/- 3.15) on the dock edge (z = -2.68).
	for sx in [-3.15, 3.15]:
		_add_solid_box(builder, "wood", lift_top + Vector3(sx, 2.1, -2.68), Vector3(0.30, 4.2, 0.30), Basis.IDENTITY)
	builder.begin("jade")
	builder.beam(lift_top + Vector3(-3.4, 4.15, -2.68), lift_top + Vector3(3.4, 4.15, -2.68), 0.22)
	builder.begin("gold")
	builder.beam(lift_top + Vector3(-3.4, 4.35, -2.68), lift_top + Vector3(3.4, 4.35, -2.68), 0.08)

	# 3. SOLID 3.8m SKY PIER seamlessly joining upper dock north edge (z = -528.38) to CLOUD6_CENTER (z = -550.0).
	var pier_z_start := lift_top.z - 8.38 # -528.38
	var pier_z_end := CLOUD6_CENTER.z - 1.2 # -551.2 (embeds cleanly onto cloud_6)
	var pier_len := absf(pier_z_start - pier_z_end)
	var pier_mid := Vector3(lift_top.x, lift_top.y, (pier_z_start + pier_z_end) * 0.5)
	_add_solid_box(builder, "wood", pier_mid + Vector3.DOWN * 0.18, Vector3(3.8, 0.36, pier_len), Basis.IDENTITY)
	for sx in [-1.82, 1.82]:
		_add_solid_box(builder, "jade", pier_mid + Vector3(sx, 0.48, 0.0), Vector3(0.18, 0.96, pier_len), Basis.IDENTITY)
		builder.begin("gold")
		builder.beam(Vector3(lift_top.x + sx, lift_top.y + 0.99, pier_z_start), Vector3(lift_top.x + sx, lift_top.y + 0.99, pier_z_end), 0.06)

	# 4. TWIN AERIAL GUIDEWAY CABLES spanning from lower station to upper dock.
	builder.begin("gold")
	var cable_steps := 22
	for i in range(cable_steps):
		var a := _lift_position_at(float(i) / float(cable_steps))
		var b := _lift_position_at(float(i + 1) / float(cable_steps))
		for side_x in [-2.25, 2.25]:
			builder.beam(a + Vector3(side_x, 3.42, 0.0), b + Vector3(side_x, 3.42, 0.0), 0.055)

	var static_mi := MeshInstance3D.new()
	static_mi.name = "CliffLiftStations"
	static_mi.mesh = builder.build({"stone": mat_stone, "wood": mat_wood, "jade": mat_jade, "gold": mat_gold})
	static_mi.set_meta("_batch2_sky_done", true)
	static_mi.set_meta("b3_mi_done", true)
	static_mi.set_meta("b4_done", true)
	add_child(static_mi)

	_add_label(lift_bottom + Vector3(0.0, 4.9, 2.7), "画廊北崖云缆 · 下站  [步入 / Y / E]")
	_add_label(lift_top + Vector3(0.0, 4.9, -2.7), "西云礁云缆 · 上站  [步入 / Y / E]")

	# 5. MOVING ENCLOSED SAFETY CARRIAGE (4.6 x 4.6 m, top surface flush at local y = 0.0).
	lift_carriage = AnimatableBody3D.new()
	lift_carriage.name = "CliffLiftCarriage"
	lift_carriage.sync_to_physics = false
	add_child(lift_carriage)
	lift_carriage.global_position = lift_bottom
	_last_carriage_pos = lift_bottom

	# Floor collider
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(4.6, 0.36, 4.6)
	var floor_cs := CollisionShape3D.new()
	floor_cs.shape = floor_shape
	floor_cs.position = Vector3(0.0, -0.18, 0.0)
	lift_carriage.add_child(floor_cs)

	# Solid Left & Right safety rail colliders (height = 1.35 m)
	for sx in [-2.18, 2.18]:
		var rail_sh := BoxShape3D.new()
		rail_sh.size = Vector3(0.24, 1.35, 4.56)
		var rail_cs := CollisionShape3D.new()
		rail_cs.shape = rail_sh
		rail_cs.position = Vector3(sx, 0.675, 0.0)
		lift_carriage.add_child(rail_cs)

	# Animated South & North safety energy gates with REAL BoxShape3D colliders (height = 1.35 m)
	var gate_shader := Shader.new()
	gate_shader.code = """
shader_type spatial;
render_mode cull_disabled, blend_mix, unshaded;
uniform vec3 gate_col : source_color = vec3(0.38, 0.90, 0.84);
uniform vec3 trim_col : source_color = vec3(0.96, 0.86, 0.54);
void fragment() {
	float wave = 0.5 + 0.5 * sin(UV.x * 24.0 + TIME * 3.2);
	float bars = smoothstep(0.35, 0.65, sin(UV.x * 37.699) * 0.5 + 0.5);
	float top_band = smoothstep(0.84, 0.96, UV.y) + smoothstep(0.14, 0.02, UV.y);
	vec3 col = mix(gate_col * (0.8 + 0.3 * wave), trim_col, clamp(top_band, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp(0.26 + 0.22 * bars + 0.44 * top_band, 0.0, 0.88);
}
"""
	var gate_mat := ShaderMaterial.new()
	gate_mat.shader = gate_shader
	var gate_mesh := BoxMesh.new()
	gate_mesh.size = Vector3(4.12, 1.24, 0.08)

	_gate_south_mesh = MeshInstance3D.new()
	_gate_south_mesh.name = "SouthEnergyGate"
	_gate_south_mesh.mesh = gate_mesh
	_gate_south_mesh.material_override = gate_mat
	_gate_south_mesh.position = Vector3(0.0, 0.62, 2.18)
	_gate_south_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gate_south_mesh.set_meta("_batch2_sky_done", true)
	_gate_south_mesh.set_meta("b3_mi_done", true)
	_gate_south_mesh.set_meta("b4_done", true)
	lift_carriage.add_child(_gate_south_mesh)

	var gs_sh := BoxShape3D.new()
	gs_sh.size = Vector3(4.20, 1.35, 0.20)
	_gate_south_col = CollisionShape3D.new()
	_gate_south_col.shape = gs_sh
	_gate_south_col.position = Vector3(0.0, 0.675, 2.18)
	_gate_south_col.disabled = true
	lift_carriage.add_child(_gate_south_col)

	_gate_north_mesh = MeshInstance3D.new()
	_gate_north_mesh.name = "NorthEnergyGate"
	_gate_north_mesh.mesh = gate_mesh
	_gate_north_mesh.material_override = gate_mat
	_gate_north_mesh.position = Vector3(0.0, 0.62, -2.18)
	_gate_north_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gate_north_mesh.set_meta("_batch2_sky_done", true)
	_gate_north_mesh.set_meta("b3_mi_done", true)
	_gate_north_mesh.set_meta("b4_done", true)
	lift_carriage.add_child(_gate_north_mesh)

	var gn_sh := BoxShape3D.new()
	gn_sh.size = Vector3(4.20, 1.35, 0.20)
	_gate_north_col = CollisionShape3D.new()
	_gate_north_col.shape = gn_sh
	_gate_north_col.position = Vector3(0.0, 0.675, -2.18)
	_gate_north_col.disabled = false
	lift_carriage.add_child(_gate_north_col)

	var cb := MeshLib.new()
	cb.begin("wood")
	cb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.18, 0.0)), Vector3(4.6, 0.36, 4.6))
	cb.begin("jade")
	# Side enclosed balustrades (X = +/- 2.18), leaving North/South energy-gated ends crisp!
	for sx in [-2.18, 2.18]:
		cb.box(Transform3D(Basis.IDENTITY, Vector3(sx, 0.56, 0.0)), Vector3(0.18, 1.12, 4.44))
		for sz in [-2.08, 2.08]:
			cb.box(Transform3D(Basis.IDENTITY, Vector3(sx, 1.65, sz)), Vector3(0.18, 3.3, 0.18))
	cb.gable_roof(Vector3(0.0, 3.32, 0.0), 4.8, 4.8, 0.95)
	cb.begin("gold")
	for sx in [-2.18, 2.18]:
		cb.beam(Vector3(sx, 1.16, -2.10), Vector3(sx, 1.16, 2.10), 0.08)
	cb.beam(Vector3(-2.18, 3.36, -2.08), Vector3(2.18, 3.36, -2.08), 0.07)
	cb.beam(Vector3(-2.18, 3.36, 2.08), Vector3(2.18, 3.36, 2.08), 0.07)

	var car_mi := MeshInstance3D.new()
	car_mi.mesh = cb.build({"wood": mat_wood, "jade": mat_jade, "gold": mat_gold})
	car_mi.set_meta("_batch2_sky_done", true)
	car_mi.set_meta("b3_mi_done", true)
	car_mi.set_meta("b4_done", true)
	lift_carriage.add_child(car_mi)
	_update_gate_colliders()

func _build_ferry_loop() -> void:
	var mat_wood := _make_mat(Color("#73543e"), 0.78)
	var mat_jade := _make_mat(Color("#3b8075"), 0.65)
	var mat_gold := _make_glow_mat(Color("#f7df96"), Color("#e0b854"), 0.85)
	var mat_lantern := _make_glow_mat(Color("#fff2b2"), Color("#ffd369"), 1.6)

	var pb := MeshLib.new()
	var pier_mid := (FERRY_PIER_LAND + FERRY_PIER_TIP) * 0.5
	var pier_len := FERRY_PIER_LAND.distance_to(FERRY_PIER_TIP) + 2.5
	_add_solid_box(pb, "wood", pier_mid + Vector3.DOWN * 0.16, Vector3(4.2, 0.32, pier_len), Basis.IDENTITY)
	for sx in [-1.9, 1.9]:
		_add_solid_box(pb, "jade", pier_mid + Vector3(sx, 0.38, 0.0), Vector3(0.14, 0.76, pier_len), Basis.IDENTITY)
	pb.begin("gold")
	pb.box(Transform3D(Basis.IDENTITY, FERRY_PIER_TIP + Vector3(-1.6, 1.35, 0.0)), Vector3(0.20, 2.7, 0.20))
	var pier_mi := MeshInstance3D.new()
	pier_mi.name = "MoonFerryPier"
	pier_mi.mesh = pb.build({"wood": mat_wood, "jade": mat_jade, "gold": mat_gold})
	pier_mi.set_meta("_batch2_sky_done", true)
	pier_mi.set_meta("b3_mi_done", true)
	pier_mi.set_meta("b4_done", true)
	add_child(pier_mi)
	_add_label(FERRY_PIER_TIP + Vector3.UP * 2.5, "巡云木舟渡口  [Y / E]")

	var pts := PackedVector3Array([
		FERRY_DOCK_POS,
		Vector3(536.0, 151.0, -578.0),
		Vector3(578.0, 156.5, -616.0),
		Vector3(556.0, 158.5, -670.0),
		Vector3(490.0, 159.5, -684.0),
		Vector3(424.0, 157.5, -668.0),
		Vector3(410.0, 154.0, -612.0),
		Vector3(440.0, 149.5, -578.0)
	])
	ferry_waypoints = pts
	_ferry_curve = Curve3D.new()
	_ferry_curve.bake_interval = 1.0
	var n := pts.size()
	for i in range(n):
		var prev_p := pts[(i - 1 + n) % n]
		var next_p := pts[(i + 1) % n]
		var tan_v := (next_p - prev_p) * 0.22
		_ferry_curve.add_point(pts[i], -tan_v, tan_v)
	_ferry_curve.add_point(pts[0], -(pts[1] - pts[-1]) * 0.22, (pts[1] - pts[-1]) * 0.22)

	ferry_node = Node3D.new()
	ferry_node.name = "CloudFerryBoat"
	add_child(ferry_node)

	var fb := MeshLib.new()
	fb.begin("wood")
	fb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.15, 0.0)), Vector3(2.3, 0.36, 4.6))
	fb.box(Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0.0, 0.18, -2.55)), Vector3(1.5, 0.28, 1.35))
	fb.box(Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(0.0, 0.16, 2.55)), Vector3(1.6, 0.28, 1.25))
	for sx in [-1.08, 1.08]:
		fb.box(Transform3D(Basis.IDENTITY, Vector3(sx, 0.26, 0.0)), Vector3(0.14, 0.46, 4.4))
	fb.begin("jade")
	fb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.12, 0.2)), Vector3(1.3, 0.22, 0.85))
	fb.begin("gold")
	fb.beam(Vector3(0.0, 0.1, -2.6), Vector3(0.0, 2.05, -2.85), 0.05)

	var boat_mi := MeshInstance3D.new()
	boat_mi.mesh = fb.build({"wood": mat_wood, "jade": mat_jade, "gold": mat_gold})
	boat_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boat_mi.set_meta("_batch2_sky_done", true)
	boat_mi.set_meta("b3_mi_done", true)
	boat_mi.set_meta("b4_done", true)
	ferry_node.add_child(boat_mi)

	var lmesh := SphereMesh.new()
	lmesh.radius = 0.22
	lmesh.height = 0.44
	_ferry_lantern = MeshInstance3D.new()
	_ferry_lantern.mesh = lmesh
	_ferry_lantern.material_override = mat_lantern
	_ferry_lantern.position = Vector3(0.0, 2.05, -2.85)
	_ferry_lantern.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ferry_lantern.set_meta("_batch2_sky_done", true)
	_ferry_lantern.set_meta("b3_mi_done", true)
	_ferry_lantern.set_meta("b4_done", true)
	ferry_node.add_child(_ferry_lantern)

	var wake := BoxMesh.new()
	wake.size = Vector3(2.8, 0.18, 5.8)
	var wake_mat := _make_glow_mat(Color("#b6f6ef"), Color("#6ce6da"), 0.9)
	wake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake_mat.albedo_color.a = 0.42
	var wake_mi := MeshInstance3D.new()
	wake_mi.mesh = wake
	wake_mi.material_override = wake_mat
	wake_mi.position = Vector3(0.0, -0.45, 0.35)
	wake_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wake_mi.set_meta("_batch2_sky_done", true)
	wake_mi.set_meta("b3_mi_done", true)
	wake_mi.set_meta("b4_done", true)
	ferry_node.add_child(wake_mi)

	_seat_marker = Node3D.new()
	_seat_marker.position = Vector3(0.0, 0.35, 0.2)
	ferry_node.add_child(_seat_marker)
	_update_ferry_pose(0.0)

func _add_solid_box(builder: RefCounted, mat_key: String, p: Vector3, size: Vector3, basis: Basis) -> void:
	builder.begin(mat_key)
	builder.box(Transform3D(basis, p), size)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = Transform3D(basis, p)
	_body.add_child(cs)

func _add_label(p: Vector3, words: String) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = 52
	label.pixel_size = 0.0030
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.visibility_range_begin = 2.5
	label.visibility_range_end = 95.0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
	label.global_position = p

func _height(x: float, z: float) -> float:
	if layer != null and layer.get("world") != null:
		return float(layer.world.call("height_at", x, z))
	return 0.0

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
	_audio_sfx.name = "FerrySFX"
	add_child(_audio_sfx)

func _ensure_wavs() -> void:
	if _snd_chime == null:
		_snd_chime = _synth_tone([523.25, 659.25, 783.99, 1046.5], 0.55)
	if _snd_bell == null:
		_snd_bell = _synth_tone([587.33, 880.0], 0.35)

func _play_sfx(which: Variant, db: float) -> void:
	_ensure_wavs()
	var stream: AudioStreamWAV = which as AudioStreamWAV
	if which is String:
		stream = _snd_chime if which == "chime" else _snd_bell
	if is_instance_valid(_audio_sfx) and stream != null:
		_audio_sfx.stream = stream
		_audio_sfx.volume_db = db
		_audio_sfx.play()

func _synth_tone(freqs: Array, dur: float) -> AudioStreamWAV:
	var rate := 22050
	var count := maxi(1, int(dur * float(rate)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(rate)
		var env := sin(PI * minf(1.0, t / 0.04)) * exp(-t * 4.0)
		var sig := 0.0
		for k in range(freqs.size()):
			sig += sin(TAU * float(freqs[k]) * t) / float(freqs.size())
		pcm.encode_s16(i * 2, clampi(int(sig * env * 18000.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = rate
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = pcm
	return wav
