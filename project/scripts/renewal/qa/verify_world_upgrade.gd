extends SceneTree
## Comprehensive QA & Visual Verification Harness for the 4-Module World Upgrade.
## STRICTLY READ-ONLY on production game scripts and .pck/.gdc assets.
##
## Run offscreen (single-process serial):
##   D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe --path D:\xiaojuWorld\renewal\project \
##     --rendering-method mobile --rendering-driver d3d12 --resolution 1600x900 --position -6000,-6000 \
##     --script res://scripts/renewal/qa/verify_world_upgrade.gd -- --offscreen

const DEFAULT_BRAIN_SHOT_DIR := "C:/Users/Sanhyen/.gemini/antigravity/brain/ec246efe-c493-418c-babf-a62c7489a757/screenshots/"
const DEFAULT_MIRROR_DIR := "D:/xiaojuWorld/renewal/work/verify_upgrade_20261123/"

const TARGET_WEST_ISLAND := Vector3(402.5, 138.05, -532.0)
const FLOATING_LANDING := Vector3(466.0, 112.15, -483.5)
const RETURN_PALACE_SOUTH := Vector3(466.0, 112.15, -476.0)
const CLOUD6_CENTER := Vector3(380.0, 140.0, -550.0)
const LIFT_TOP := Vector3(380.0, 140.0, -520.0)
const MOON_SOUTH_COURT := Vector3(490.0, 146.15, -603.0)
const SEA_TORII_POS := Vector3(616.0, -2.4, -345.0)
const WHALE_DOCK_TOP_EXPECTED := Vector3(528.0, 146.15, -618.0)

var _out_dir := DEFAULT_BRAIN_SHOT_DIR
var _mirror_dir := DEFAULT_MIRROR_DIR
var _skip_shots := false
var _timeout_sec := 360.0
var _sections: PackedStringArray = PackedStringArray()

var _logs: Array[String] = []
var _checks: Array[Dictionary] = []
var _shots: Array[Dictionary] = []
var _shot_errors: Array[String] = []
var _start_msec := 0

var _main: Node
var _layer: Node
var _world: Node
var _stream: Node
var _player: CharacterBody3D

func _initialize() -> void:
	_start_msec = Time.get_ticks_msec()
	_parse_args()
	DirAccess.make_dir_recursive_absolute(_out_dir)
	DirAccess.make_dir_recursive_absolute(_mirror_dir)
	create_timer(_timeout_sec).timeout.connect(func() -> void:
		_log("VERIFY_UPGRADE_TIMEOUT after %.1fs" % _timeout_sec)
		_record("watchdog_timeout", false, {"elapsed_s": float(Time.get_ticks_msec() - _start_msec) / 1000.0})
		_save_reports(false)
		quit(3)
	)
	if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--offscreen"):
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_position(Vector2i(-6000, -6000))
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	call_deferred("_start")

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out-dir="):
			_out_dir = a.substr(10).replace("\\", "/").trim_suffix("/") + "/"
		elif a.begins_with("--mirror-dir="):
			_mirror_dir = a.substr(13).replace("\\", "/").trim_suffix("/") + "/"
		elif a == "--skip-shots":
			_skip_shots = true
		elif a.begins_with("--timeout="):
			_timeout_sec = maxf(60.0, float(a.substr(10)))
		elif a.begins_with("--sections="):
			_sections = a.substr(11).split(",", false)

func _section_enabled(sec: String) -> bool:
	return _sections.is_empty() or _sections.has(sec)

func _log(msg: String) -> void:
	print(msg)
	_logs.append(msg)

func _record(check_name: String, ok: bool, detail: Dictionary = {}) -> void:
	var row := {"name": check_name, "pass": ok, "detail": detail}
	_checks.append(row)
	_log("  [%s] %s %s" % ["PASS" if ok else "FAIL", check_name, JSON.stringify(detail)])

func _start() -> void:
	var packed := ResourceLoader.load("res://scenes/world/main.tscn") as PackedScene
	if packed == null:
		_log("ERROR: Failed to load res://scenes/world/main.tscn")
		_save_reports(false)
		quit(2)
		return
	_main = packed.instantiate()
	root.add_child(_main)
	await _run_suite()

func _run_suite() -> void:
	_log("=== VERIFY_WORLD_UPGRADE START ===")
	_log("OUT_DIR=%s MIRROR_DIR=%s" % [_out_dir, _mirror_dir])

	for _w in range(200):
		await process_frame
		_layer = _main.find_child("RenewalLayer", true, false)
		if _layer != null and _layer.get("batch4_restyle") != null and _layer.get("stream") != null and _layer.get("sky_expansion") != null:
			break
	if _layer == null:
		_record("startup_renewal_layer", false, {"error": "RenewalLayer missing"})
		_save_reports(false)
		quit(3)
		return

	if _main.has_method("start_game"):
		await _main.call("start_game", false)
	for _i in range(45):
		await process_frame

	_player = _layer.get("player") as CharacterBody3D
	_world = _layer.get("world") as Node
	_stream = _layer.get("stream") as Node
	if _player == null or _world == null or _stream == null:
		_record("startup_core_refs", false, {"player": _player != null, "world": _world != null, "stream": _stream != null})
		_save_reports(false)
		quit(4)
		return

	var startup_deadline := Time.get_ticks_msec() + 90000
	while not bool(_player.get("enabled")) and Time.get_ticks_msec() < startup_deadline:
		await process_frame
	if not bool(_player.get("enabled")):
		var menu_node: Variant = _main.get("menu")
		var menu_vis := (menu_node is CanvasItem) and (menu_node as CanvasItem).visible
		_record("startup_player_enabled", false, {
			"error": "Player controls stayed disabled after 90s",
			"menu_visible": menu_vis,
			"elapsed_ms": Time.get_ticks_msec() - _start_msec,
		})
		_save_reports(false)
		quit(4)
		return

	var atm: Node = _layer.get("restyle_atmosphere") as Node
	if atm != null and atm.has_method("apply_preset"):
		atm.call("apply_preset", 0, false)
		for _f in range(6):
			await process_frame

	_log("RENDERER %s %s gpu=%s fb=%s" % [
		RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_name(),
		str(root.get_texture().get_size()) if root.get_texture() != null else "headless",
	])
	_record("startup_ready", true, {"spawn": str(_player.global_position)})

	if _section_enabled("conn1"):
		await _test_conn1_sword_and_palace()
		_reset_player_state()
	if _section_enabled("conn2a"):
		await _test_conn2a_pillar_bounce()
		_reset_player_state()
	if _section_enabled("conn2b"):
		await _test_conn2b_glider_straight_w()
		_reset_player_state()
	if _section_enabled("conn3"):
		await _test_conn3_cliff_lift()
		_reset_player_state()
	if _section_enabled("conn4"):
		await _test_conn4_sea_torii()
		_reset_player_state()
	if _section_enabled("conn5"):
		await _test_conn5_cloud_whale()
		_reset_player_state()
	if _section_enabled("islands"):
		await _test_small_islands_arch()
		_reset_player_state()
	if _section_enabled("fairy"):
		await _test_fairy_nature_park()
		_reset_player_state()
	if _section_enabled("map"):
		await _test_map_overlay()
		_reset_player_state()
	if _section_enabled("scenic"):
		await _test_scenic_polish()
		_reset_player_state()

	var failed := _checks.filter(func(r: Dictionary) -> bool: return not bool(r.get("pass", false)))
	var all_passed := failed.is_empty() and _shot_errors.is_empty()
	var elapsed := float(Time.get_ticks_msec() - _start_msec) / 1000.0
	_log("\n=== VERIFY_WORLD_UPGRADE SUMMARY ===")
	_log("  checks=%d passed=%d failed=%d shots=%d shot_errors=%d elapsed=%.1fs" % [
		_checks.size(), _checks.size() - failed.size(), failed.size(), _shots.size(), _shot_errors.size(), elapsed
	])
	for f in failed:
		_log("  FAIL_ITEM: %s -> %s" % [str(f.name), JSON.stringify(f.detail)])
	for se in _shot_errors:
		_log("  SHOT_ERROR: %s" % se)

	_save_reports(all_passed)
	print("VERIFY_WORLD_UPGRADE_COMPLETE all_passed=%s failed=%d shots=%d" % [str(all_passed), failed.size(), _shots.size()])
	quit(0 if all_passed else 1)

# ---------------------------------------------------------------------------
# Input, Motion, Physics & Screenshot Helpers
# ---------------------------------------------------------------------------

func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)

func _tap_key(code: Key) -> void:
	_key(code, true)
	await physics_frame
	_key(code, false)

func _release_all_keys() -> void:
	for code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_SHIFT, KEY_SPACE, KEY_E, KEY_Y, KEY_ESCAPE]:
		_key(code, false)

func _height_at(x: float, z: float) -> float:
	if _world != null and _world.has_method("height_at"):
		return float(_world.call("height_at", x, z))
	return 0.0

func _space() -> PhysicsDirectSpaceState3D:
	return _player.get_world_3d().direct_space_state

func _ray_floor(pos: Vector3, above: float = 1.2, below: float = 2.5, mask: int = 1) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(
		pos + Vector3.UP * above,
		pos - Vector3.UP * below,
		mask,
		[_player.get_rid()]
	)
	return _space().intersect_ray(q)

func _capsule_overlaps(foot_pos: Vector3, mask: int = 1, radius: float = 0.31, height: float = 1.55) -> Array[String]:
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = cap
	sq.collision_mask = mask
	sq.exclude = [_player.get_rid()]
	sq.transform = Transform3D(Basis.IDENTITY, foot_pos + Vector3.UP * (height * 0.5 + 0.16))
	var hits := _space().intersect_shape(sq, 8)
	var out: Array[String] = []
	for h in hits:
		var col: Variant = h.get("collider")
		out.append(str((col as Node).get_path()) if col is Node else str(col))
	return out

func _reset_player_state() -> void:
	_release_all_keys()
	var sky: Node = _layer.get("sky_expansion") as Node
	if sky != null:
		var g: Variant = sky.get("glider")
		if is_instance_valid(g) and g.has_method("is_active") and bool(g.call("is_active")):
			g.call("cancel_flight")
		var w: Variant = sky.get("whale")
		if is_instance_valid(w) and w.has_method("is_riding") and bool(w.call("is_riding")) and w.has_method("handle_ride_key"):
			w.call("handle_ride_key", KEY_ESCAPE)
		var f: Variant = sky.get("ferry")
		if is_instance_valid(f) and f.has_method("is_riding") and bool(f.call("is_riding")):
			f.call("exit_ferry")
	var travel: Node = _layer.get("travel_play") as Node
	if travel != null and bool(travel.get("in_flight")):
		travel.call("_end_flight", travel.get("flight_from"), true)
	if _player.has_meta("sky_lift_attached"):
		_player.remove_meta("sky_lift_attached")
	if _player.has_meta("sky_transport_active"):
		_player.remove_meta("sky_transport_active")
	_player.velocity = Vector3.ZERO
	_player.set("enabled", true)
	_player.set("seated", false)
	_player.set_physics_process(true)

func _settle_at(pos: Vector3, teleport_first: bool = true, phys_frames: int = 10) -> void:
	_release_all_keys()
	if teleport_first:
		_layer.call("teleport", pos)
		_player.reset_physics_interpolation()
	if _world.has_method("prepare_region"):
		_world.call("prepare_region", pos, 160.0)
	for i in range(48):
		if _stream != null and _stream.has_method("ready_near"):
			var ok := bool(_stream.call("ready_near", pos, 160.0))
			if i >= 10 and ok:
				break
		await process_frame
	var cl: Node = _layer.get("coral_landscape") as Node
	if cl != null and cl.has_method("_sync_cells"):
		cl.call("_sync_cells")
	var iar: Node = _find_island_arch()
	if iar != null and iar.has_method("_sync_cells"):
		iar.call("_sync_cells")
	var sky_n: Node = _layer.get("sky_expansion") as Node
	if sky_n != null:
		var fn: Variant = sky_n.get("ferry")
		if is_instance_valid(fn) and fn.has_method("_sync_lower_dock_clearance"):
			fn.call("_sync_lower_dock_clearance")
	var ho: Node = _layer.get("hide_original") as Node
	if ho != null and ho.has_method("flush_near_budgeted"):
		ho.call("flush_near_budgeted", pos, 160.0, 8000)
	var b4: Node = _layer.get("batch4_restyle") as Node
	if b4 != null and b4.has_method("flush_pending_cells"):
		b4.call("flush_pending_cells")
	var roads: Node = _layer.get("roads") as Node
	if roads != null and roads.has_method("snap_nearby"):
		roads.call("snap_nearby", 0, pos, 160.0)
	var riv: Node = _layer.get("rivers") as Node
	if riv != null and riv.has_method("flush_pending"):
		riv.call("flush_pending")
	if teleport_first:
		_layer.call("teleport", pos)
		_player.reset_physics_interpolation()
	_player.set("enabled", true)
	_player.set_physics_process(true)
	for _k in range(phys_frames):
		await physics_frame

func _walk_toward(target: Vector3, max_sec: float, tol: float = 1.25, sprint: bool = true, stop_cond: Callable = Callable()) -> Dictionary:
	var start_pos := _player.global_position
	var deadline := Time.get_ticks_msec() + int(max_sec * 1000.0)
	var min_dist := Vector2(target.x - start_pos.x, target.z - start_pos.z).length()
	var min_y := start_pos.y
	var max_y := start_pos.y
	var grounded_ticks := 0
	var total_ticks := 0
	var stuck_ticks := 0
	var last_p := start_pos
	var stopped_by_cond := false
	_key(KEY_W, true)
	if sprint:
		_key(KEY_SHIFT, true)
	while Time.get_ticks_msec() < deadline:
		if stop_cond.is_valid() and bool(stop_cond.call()):
			stopped_by_cond = true
			break
		var p := _player.global_position
		var d2 := Vector2(target.x - p.x, target.z - p.z)
		var dist := d2.length()
		min_dist = minf(min_dist, dist)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
		if dist <= tol:
			break
		_player.set("yaw", atan2(-d2.x, -d2.y))
		await physics_frame
		total_ticks += 1
		if _player.is_on_floor():
			grounded_ticks += 1
		if _player.global_position.distance_to(last_p) < 0.015:
			stuck_ticks += 1
		else:
			stuck_ticks = 0
		last_p = _player.global_position
		if stuck_ticks > 75:
			break
	_key(KEY_W, false)
	if sprint:
		_key(KEY_SHIFT, false)
	for _f in range(24):
		await physics_frame
		if _player.is_on_floor():
			break
	var end_p := _player.global_position
	var end_dist := Vector2(target.x - end_p.x, target.z - end_p.z).length()
	var contacts: Array[String] = []
	for ci in range(_player.get_slide_collision_count()):
		var col := _player.get_slide_collision(ci).get_collider()
		if col is Node:
			contacts.append(str((col as Node).name))
	return {
		"reached": end_dist <= tol or stopped_by_cond,
		"stopped_by_cond": stopped_by_cond,
		"end_dist_xz": snappedf(end_dist, 0.01),
		"min_dist_xz": snappedf(min_dist, 0.01),
		"start": str(start_pos),
		"end": str(end_p),
		"min_y": snappedf(min_y, 0.02),
		"max_y": snappedf(max_y, 0.02),
		"on_floor": _player.is_on_floor(),
		"grounded_ratio": snappedf(float(grounded_ticks) / float(maxi(1, total_ticks)), 0.02),
		"stuck_ticks": stuck_ticks,
		"contacts": contacts.slice(0, 6),
	}

func _capture_shot(cam_pos: Vector3, look_target: Vector3, filename: String, fov: float = 64.0, hide_ui: bool = true) -> bool:
	if DisplayServer.get_name() == "headless" or _skip_shots:
		_log("  [SHOT_SKIP] %s (headless/skip)" % filename)
		return true
	var vis_restore: Array[CanvasItem] = []
	if hide_ui:
		for key in ["menu", "hud", "ui"]:
			var n: Variant = _main.get(key)
			if n is CanvasItem and (n as CanvasItem).visible:
				vis_restore.append(n as CanvasItem)
				(n as CanvasItem).visible = false
		var tp: Node = _layer.get("travel_play") as Node
		if tp != null:
			var h: Variant = tp.get("_hint")
			if h is CanvasItem and (h as CanvasItem).visible:
				vis_restore.append(h as CanvasItem)
				(h as CanvasItem).visible = false

	var orig_cam := root.get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = fov
	cam.far = 1800.0
	root.add_child(cam)
	cam.make_current()
	cam.global_position = cam_pos
	var dir := look_target - cam_pos
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	cam.look_at(look_target, up)

	for _f in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var ok := _save_viewport_png(filename)

	if is_instance_valid(orig_cam):
		orig_cam.make_current()
	cam.queue_free()
	for ci in vis_restore:
		if is_instance_valid(ci):
			ci.visible = true
	return ok

func _capture_current_view(filename: String) -> bool:
	if DisplayServer.get_name() == "headless" or _skip_shots:
		_log("  [SHOT_SKIP] %s (headless/skip)" % filename)
		return true
	for _f in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	return _save_viewport_png(filename)

func _save_viewport_png(filename: String) -> bool:
	var tex := root.get_texture()
	var img: Image = tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		_shot_errors.append(filename + ":empty_image")
		_log("  [SHOT_FAIL] %s empty image" % filename)
		return false
	var primary_path := _out_dir + filename
	var mirror_path := _mirror_dir + filename
	var e1 := img.save_png(primary_path)
	var e2 := img.save_png(mirror_path)
	if e1 != OK or e2 != OK:
		_shot_errors.append("%s:save_err(%d,%d)" % [filename, e1, e2])
		_log("  [SHOT_FAIL] %s save_err=(%d,%d)" % [filename, e1, e2])
		return false
	_shots.append({"file": filename, "path": primary_path, "mirror": mirror_path, "size": str(img.get_size())})
	_log("  [SHOT_OK] %s (%s) -> %s" % [filename, str(img.get_size()), primary_path])
	return true

func _find_island_arch() -> Node:
	var n: Variant = _layer.get("island_arch_rebuild")
	if is_instance_valid(n):
		return n as Node
	var found := _layer.find_child("IslandArchRebuild", true, false)
	if found != null:
		return found
	return _world.find_child("IslandArchRebuild", true, false)

func _find_fairy_park() -> Node:
	var n: Variant = _layer.get("fairy_nature_park")
	if is_instance_valid(n):
		return n as Node
	var found := _layer.find_child("FairyNaturePark", true, false)
	if found != null:
		return found
	return _world.find_child("FairyNaturePark", true, false)

func _find_whale() -> Node:
	var sky: Node = _layer.get("sky_expansion") as Node
	if sky != null:
		var w: Variant = sky.get("whale")
		if is_instance_valid(w):
			return w as Node
		var found := sky.find_child("SkyWhale", true, false)
		if found != null:
			return found
	return _layer.find_child("SkyWhale", true, false)

# ---------------------------------------------------------------------------
# 1.1 Conn 1: East Cape Sword Flight + FloatingLanding -> return_palace_south
# ---------------------------------------------------------------------------

func _test_conn1_sword_and_palace() -> void:
	_log("\n=== [CONN 1] EAST CAPE SWORD FLIGHT & PALACE BRIDGE ===")
	var travel: Node = _layer.get("travel_play") as Node
	if travel == null:
		_record("conn1_travel_play_present", false)
		return

	var ground: Vector3 = travel.get("_terrace_from")
	if ground == Vector3.ZERO:
		ground = Vector3(438.0, _height_at(438.0, -435.0) + 0.18, -435.0)
	var terrace: Vector3 = travel.get("_terrace_to")
	if terrace == Vector3.ZERO:
		terrace = FLOATING_LANDING

	await _settle_at(ground + Vector3.UP * 0.16, true, 12)
	await process_frame
	await process_frame
	var fwd := Vector3(terrace.x - ground.x, 0.0, terrace.z - ground.z).normalized()
	var right_vec := fwd.cross(Vector3.UP).normalized()

	await _tap_key(KEY_Y)
	await process_frame
	await physics_frame
	var started := bool(travel.get("in_flight"))
	var near_dbg: Variant = travel.call("_near_stop") if travel.has_method("_near_stop") else {}
	var mm_n: Variant = _layer.get("map_marker")
	_record("conn1_sword_started", started, {
		"from": str(ground),
		"to": str(terrace),
		"player_pos": str(_player.global_position),
		"dist_from_m": snappedf(_player.global_position.distance_to(ground), 0.01),
		"enabled": bool(_player.get("enabled")),
		"seated": bool(_player.get("seated")),
		"sky_lift": _player.has_meta("sky_lift_attached"),
		"native_active": bool(travel.call("native_transport_active")),
		"map_travelling": bool(mm_n.get("travelling")) if is_instance_valid(mm_n) else false,
		"near_stop": str(near_dbg.get("name", "")) if typeof(near_dbg) == TYPE_DICTIONARY else "",
	})
	if not started:
		return

	var max_pitch_deg := -90.0
	var right_phase_max := -999.0
	var left_phase_min := 999.0
	var heading_errors: Array[float] = []
	var prev_pos := _player.global_position
	var shot_taken := false
	var t0 := Time.get_ticks_msec()
	var deadline := t0 + 18000

	while bool(travel.get("in_flight")) and Time.get_ticks_msec() < deadline:
		var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
		if elapsed >= 1.2 and elapsed < 3.0:
			_key(KEY_D, true)
			_key(KEY_A, false)
		elif elapsed >= 3.2 and elapsed < 5.0:
			_key(KEY_D, false)
			_key(KEY_A, true)
		else:
			_key(KEY_D, false)
			_key(KEY_A, false)

		await physics_frame
		var pos := _player.global_position
		var step := pos - prev_pos
		prev_pos = pos

		# Measure signed lateral offset relative to ground->terrace horizontal chord.
		var rel_xz := Vector3(pos.x - ground.x, 0.0, pos.z - ground.z)
		var lateral := rel_xz.dot(right_vec)
		if elapsed >= 1.4 and elapsed <= 3.1:
			right_phase_max = maxf(right_phase_max, lateral)
		if elapsed >= 3.8 and elapsed <= 5.2:
			left_phase_min = minf(left_phase_min, lateral)

		# Measure 3D blade pitch angle.
		var blade: Variant = travel.get("_flight_blade")
		if blade is Node3D and (blade as Node3D).visible:
			var b_fwd := -(blade as Node3D).global_basis.z.normalized()
			var pitch_deg := rad_to_deg(asin(clampf(b_fwd.y, -1.0, 1.0)))
			max_pitch_deg = maxf(max_pitch_deg, pitch_deg)

		# Measure figure heading alignment with sword forward direction (or unsteered travel direction).
		var step_xz := Vector3(step.x, 0.0, step.z)
		var fig: Variant = _player.get("figure")
		if (elapsed < 1.15 or elapsed > 5.25) and step_xz.length() > 0.04 and fig is Node3D:
			var move_dir := step_xz.normalized()
			var fig_fwd := -(fig as Node3D).global_basis.z
			fig_fwd.y = 0.0
			if fig_fwd.length_squared() > 0.001:
				var err := rad_to_deg(acos(clampf(fig_fwd.normalized().dot(move_dir), -1.0, 1.0)))
				heading_errors.append(err)

		# Capture 03_sword_and_palace_bridge.png during final approach over the bridge!
		if not shot_taken and elapsed >= 5.8:
			shot_taken = true
			_key(KEY_D, false)
			_key(KEY_A, false)
			await _capture_shot(
				Vector3(482.0, 118.5, -463.0),
				Vector3(462.5, 112.8, -479.5),
				"03_sword_and_palace_bridge.png",
				62.0
			)

	_release_all_keys()
	for _f in range(12):
		await physics_frame

	var avg_head_err := 999.0
	if not heading_errors.is_empty():
		var s := 0.0
		for e in heading_errors:
			s += e
		avg_head_err = s / float(heading_errors.size())

	var landed_dist := _player.global_position.distance_to(terrace)
	_record("conn1_steer_d_moves_right", right_phase_max > 0.8 and left_phase_min < right_phase_max - 1.2, {
		"right_phase_max_m": snappedf(right_phase_max, 0.02),
		"left_phase_min_m": snappedf(left_phase_min, 0.02),
	})
	_record("conn1_blade_3d_pitch", max_pitch_deg > 15.0, {
		"max_pitch_deg": snappedf(max_pitch_deg, 0.1),
	})
	_record("conn1_character_heading_aligned", avg_head_err < 18.0 and not heading_errors.is_empty(), {
		"avg_heading_err_deg": snappedf(avg_head_err, 0.1),
		"samples": heading_errors.size(),
	})
	_record("conn1_landed_floating_landing", not bool(travel.get("in_flight")) and landed_dist < 1.8 and _player.is_on_floor(), {
		"pos": str(_player.global_position),
		"dist_m": snappedf(landed_dist, 0.02),
		"on_floor": _player.is_on_floor(),
	})

	if not shot_taken:
		await _capture_shot(
			Vector3(482.0, 118.5, -463.0),
			Vector3(463.0, 112.5, -479.5),
			"03_sword_and_palace_bridge.png",
			62.0
		)

	# Walk south from FloatingLanding (466, 112.15, -483.5) -> return_palace_south (466, 112.15, -476.0).
	await _settle_at(FLOATING_LANDING + Vector3.UP * 0.14, true, 8)
	var gap_misses := 0
	var wall_hits: Array[String] = []
	for step_i in range(16):
		var z := lerpf(FLOATING_LANDING.z, RETURN_PALACE_SOUTH.z, float(step_i) / 15.0)
		var pt := Vector3(466.0, 112.15, z)
		var fl := _ray_floor(pt, 0.8, 1.2, 1)
		if fl.is_empty() or absf(float(fl.position.y) - 112.15) > 0.45:
			gap_misses += 1
		var ov := _capsule_overlaps(pt, 1)
		if not ov.is_empty():
			wall_hits.append("z=%.1f:%s" % [z, str(ov[0])])

	var walk_res := await _walk_toward(RETURN_PALACE_SOUTH, 5.0, 1.1, false)
	var reach_ok: bool = bool(walk_res.reached) and _player.global_position.y > 111.5 and _player.is_on_floor() and gap_misses == 0 and wall_hits.is_empty()
	_record("conn1_walk_to_return_palace_south", reach_ok, {
		"gap_misses": gap_misses,
		"wall_hits": wall_hits.slice(0, 4),
		"walk": walk_res,
	})

	# Check 宫苑接云廊 junction at (446, 112.15, -500) is unobstructed.
	var junc_ov := _capsule_overlaps(Vector3(446.0, 112.15, -500.0), 1)
	var junc_ov_w := _capsule_overlaps(Vector3(444.0, 112.15, -500.0), 1)
	_record("conn1_palace_west_junction_open", junc_ov.is_empty() and junc_ov_w.is_empty(), {
		"center_overlaps": junc_ov,
		"west_overlaps": junc_ov_w,
	})

# ---------------------------------------------------------------------------
# 1.2 Conn 2A: North Mountain Light Pillar On-Foot Relay Bounce
# ---------------------------------------------------------------------------

func _test_conn2a_pillar_bounce() -> void:
	_log("\n=== [CONN 2A] NORTH MOUNTAIN LIGHT PILLAR RELAY BOUNCE ===")
	var sky: Node = _layer.get("sky_expansion") as Node
	var glider: Node = sky.get("glider") as Node if sky != null else null
	if glider == null:
		_record("conn2a_glider_module_present", false)
		return

	var deck: Vector3 = Vector3(40.0, _height_at(40.0, -365.0) + 0.20, -365.0)
	var lpads: Variant = glider.get("launch_pads")
	if lpads is Array and not (lpads as Array).is_empty():
		deck = (lpads as Array)[0].p
	await _settle_at(deck + Vector3.UP * 0.20, true, 10)

	# Capture 01_glider_relays.png overlooking North Mtn launch deck + 3 relay platforms & thermals.
	await _capture_shot(
		Vector3(16.0, deck.y + 24.0, -334.0),
		Vector3(188.0, 115.0, -432.0),
		"01_glider_relays.png",
		64.0
	)

	var triggers: Array = glider.get("pillar_triggers") as Array
	var stage0 := {}
	for tr in triggers:
		if str(tr.id) == "pillar_stage_0":
			stage0 = tr
			break

	if stage0.is_empty():
		_record("conn2a_pillar_relay_full_chain", false, {"error": "pillar_stage_0_missing"})
		return

	# Walk ONCE into Stage 0 light pillar, then release ALL keys and verify zero-input continuous auto-chaining all the way to TARGET_WEST_ISLAND!
	var tpos: Vector3 = stage0.pos
	var cd_deadline := Time.get_ticks_msec() + 2500
	while float(glider.get("_bounce_cooldown")) > 0.01 and Time.get_ticks_msec() < cd_deadline:
		await process_frame

	var w := await _walk_toward(tpos, 5.5, 1.5, true, func() -> bool: return bool(glider.call("is_bouncing")))
	var auto_triggered := bool(glider.call("is_bouncing"))
	if not auto_triggered:
		if Vector2(_player.global_position.x - tpos.x, _player.global_position.z - tpos.z).length() <= 4.5:
			await _tap_key(KEY_Y)
			await physics_frame

	_release_all_keys()
	var chain_started := bool(glider.call("is_bouncing"))
	var min_flight_y := _player.global_position.y
	var max_flight_y := _player.global_position.y
	var fell_sea := false
	var b_deadline := Time.get_ticks_msec() + 18000
	while bool(glider.call("is_bouncing")) and Time.get_ticks_msec() < b_deadline:
		await physics_frame
		min_flight_y = minf(min_flight_y, _player.global_position.y)
		max_flight_y = maxf(max_flight_y, _player.global_position.y)
		if _player.global_position.y < 0.0:
			fell_sea = true

	for _f in range(14):
		await physics_frame
	var hops_done := int(glider.get("last_chain_hops_completed"))
	var chain_wps: PackedVector3Array = glider.get("last_chain_waypoints") if glider.get("last_chain_waypoints") is PackedVector3Array else PackedVector3Array()
	var final_dist := _player.global_position.distance_to(TARGET_WEST_ISLAND)
	_record("conn2a_pillar_relay_full_chain", chain_started and hops_done >= 4 and (not fell_sea) and _player.is_on_floor() and final_dist < 3.5, {
		"auto_triggered": auto_triggered,
		"chain_started": chain_started,
		"hops_completed": hops_done,
		"waypoints_count": chain_wps.size(),
		"min_flight_y": snappedf(min_flight_y, 0.1),
		"max_flight_y": snappedf(max_flight_y, 0.1),
		"end_pos": str(_player.global_position),
		"final_dist_to_west_island": snappedf(final_dist, 0.02),
		"on_floor": _player.is_on_floor(),
		"fell_in_sea": fell_sea,
		"walk_end_dist": w.end_dist_xz,
	})

# ---------------------------------------------------------------------------
# 1.3 Conn 2B: North Mountain Glider Straight W Through All 3 Thermals
# ---------------------------------------------------------------------------

func _test_conn2b_glider_straight_w() -> void:
	_log("\n=== [CONN 2B] NORTH MOUNTAIN GLIDER STRAIGHT-W FLIGHT ===")
	var sky: Node = _layer.get("sky_expansion") as Node
	var glider: Node = sky.get("glider") as Node if sky != null else null
	if glider == null:
		_record("conn2b_glider_module_present", false)
		return

	var deck: Vector3 = Vector3(40.0, _height_at(40.0, -365.0) + 0.20, -365.0)
	var lpads: Variant = glider.get("launch_pads")
	if lpads is Array and not (lpads as Array).is_empty():
		deck = (lpads as Array)[0].p
	await _settle_at(deck + Vector3.UP * 0.20, true, 10)

	# Trigger glider deployment via Y key (NOT inside start pillar).
	await _tap_key(KEY_Y)
	await physics_frame
	var started := bool(glider.call("is_gliding"))
	if not started:
		# Fallback direct interact to diagnose whether key routing vs interact failed
		started = bool(glider.call("interact", _player.global_position)) and bool(glider.call("is_gliding"))
	_record("conn2b_glider_deployed", started, {"pos": str(_player.global_position), "active": glider.call("is_active")})
	if not started:
		return

	# Hold W continuously straight toward TARGET_WEST_ISLAND!
	_key(KEY_W, true)
	var peak_y := _player.global_position.y
	var thermals_seen := {}
	var pad_overhead_y := -999.0
	var arrived_over_pad := false
	var landed_by_space := false
	var heading_errs: Array[float] = []
	var prev_p := _player.global_position
	var t0 := Time.get_ticks_msec()
	var deadline := t0 + 38000

	while bool(glider.call("is_gliding")) and Time.get_ticks_msec() < deadline:
		await physics_frame
		var pos := _player.global_position
		var step := pos - prev_p
		prev_p = pos
		peak_y = maxf(peak_y, pos.y)

		var lti := int(glider.get("_last_thermal_idx"))
		if lti >= 0:
			thermals_seen[lti] = true

		# Check character heading alignment while gliding.
		var step_xz := Vector3(step.x, 0.0, step.z)
		var fig: Variant = _player.get("figure")
		if step_xz.length() > 0.05 and fig is Node3D:
			var fig_fwd := -(fig as Node3D).global_basis.z
			fig_fwd.y = 0.0
			if fig_fwd.length_squared() > 0.001:
				heading_errs.append(rad_to_deg(acos(clampf(fig_fwd.normalized().dot(step_xz.normalized()), -1.0, 1.0))))

		var d_pad := Vector2(pos.x - TARGET_WEST_ISLAND.x, pos.z - TARGET_WEST_ISLAND.z).length()
		if d_pad <= 13.5 and not arrived_over_pad:
			arrived_over_pad = true
			pad_overhead_y = pos.y
		if d_pad <= 12.5 and pos.y >= TARGET_WEST_ISLAND.y:
			pad_overhead_y = maxf(pad_overhead_y, pos.y)
			# Release W and settle cleanly onto the landing pad!
			_key(KEY_W, false)
			var down_d := float(glider.call("_ray_down_dist", pos))
			if down_d >= 0.0 and down_d < 42.0:
				glider.call("handle_flight_key", KEY_SPACE)
				landed_by_space = true
			else:
				_key(KEY_S, true)

	_release_all_keys()
	for _f in range(14):
		await physics_frame

	var end_p := _player.global_position
	var end_dist_xz := Vector2(end_p.x - TARGET_WEST_ISLAND.x, end_p.z - TARGET_WEST_ISLAND.z).length()
	var end_y_err := absf(end_p.y - TARGET_WEST_ISLAND.y)
	var avg_herr := 0.0
	if not heading_errs.is_empty():
		for e in heading_errs:
			avg_herr += e
		avg_herr /= float(heading_errs.size())

	_record("conn2b_glider_peak_and_thermals", peak_y >= 148.0 and thermals_seen.size() >= 3, {
		"peak_y": snappedf(peak_y, 0.1),
		"thermals_entered": thermals_seen.keys(),
		"avg_heading_err_deg": snappedf(avg_herr, 0.1),
	})
	_record("conn2b_glider_arrival_and_landing", arrived_over_pad and pad_overhead_y >= 138.05 and not bool(glider.call("is_active")) and _player.is_on_floor() and end_dist_xz < 10.0 and end_y_err < 1.2, {
		"arrived_over_pad": arrived_over_pad,
		"pad_overhead_y": snappedf(pad_overhead_y, 0.1),
		"landed_by_space": landed_by_space,
		"end_pos": str(end_p),
		"end_dist_xz": snappedf(end_dist_xz, 0.02),
		"on_floor": _player.is_on_floor(),
	})

# ---------------------------------------------------------------------------
# 1.4 Conn 3: Gallery North Cliff Cableway Lift (SkyFerry)
# ---------------------------------------------------------------------------

func _aabb_overlap_depth(a: AABB, b: AABB) -> Vector3:
	if not a.intersects(b):
		return Vector3.ZERO
	var inter := a.intersection(b)
	return inter.size

func _shape_world_aabb(cs: CollisionShape3D, xf_override: Transform3D = Transform3D(), use_override: bool = false) -> AABB:
	var sh := cs.shape
	var sz := Vector3.ZERO
	if sh is BoxShape3D:
		sz = (sh as BoxShape3D).size
	elif sh is CylinderShape3D:
		var r := (sh as CylinderShape3D).radius
		sz = Vector3(r * 2.0, (sh as CylinderShape3D).height, r * 2.0)
	else:
		return AABB()
	var xf := xf_override * cs.transform if use_override else cs.global_transform
	var local_aabb := AABB(-sz * 0.5, sz)
	return xf * local_aabb

func _test_conn3_cliff_lift() -> void:
	_log("\n=== [CONN 3] GALLERY NORTH CLIFF LIFT ===")
	var sky: Node = _layer.get("sky_expansion") as Node
	var ferry: Node = sky.get("ferry") as Node if sky != null else null
	if ferry == null:
		_record("conn3_ferry_module_present", false)
		return

	var lift_bottom: Vector3 = ferry.get("lift_bottom")
	var lift_top: Vector3 = ferry.get("lift_top")
	var lift_bottom_dock: Vector3 = ferry.get("lift_bottom_dock") if ferry.get("lift_bottom_dock") is Vector3 else (lift_bottom + Vector3(0.0, 0.0, 5.38))
	var lift_top_dock: Vector3 = ferry.get("lift_top_dock") if ferry.get("lift_top_dock") is Vector3 else (lift_top + Vector3(0.0, 0.0, -5.38))
	var carriage: Node3D = ferry.get("lift_carriage") as Node3D
	var static_body: StaticBody3D = ferry.get("_body") as StaticBody3D

	var docks_offset_ok := (lift_bottom_dock.z >= lift_bottom.z + 2.3) and absf(lift_bottom_dock.y - lift_bottom.y) < 0.08 \
		and (lift_top_dock.z <= lift_top.z - 2.3) and absf(lift_top_dock.y - lift_top.y) < 0.08

	# 1) Geometric & collider overlap check between parked carriage and bottom/top docks.
	var overlap_issues: Array[String] = []
	if carriage != null and static_body != null:
		var car_shapes: Array[CollisionShape3D] = []
		for ch in carriage.find_children("*", "CollisionShape3D", true, false):
			if ch is CollisionShape3D:
				car_shapes.append(ch as CollisionShape3D)
		var dock_shapes: Array[CollisionShape3D] = []
		for ch in static_body.find_children("*", "CollisionShape3D", true, false):
			if ch is CollisionShape3D and not (ch as CollisionShape3D).disabled:
				dock_shapes.append(ch as CollisionShape3D)

		for station_pair in [["bottom", lift_bottom], ["top", lift_top]]:
			var sname: String = station_pair[0]
			var spos: Vector3 = station_pair[1]
			var car_xf := Transform3D(Basis.IDENTITY, spos)
			for ccs in car_shapes:
				var caabb := _shape_world_aabb(ccs, car_xf, true)
				if caabb.size == Vector3.ZERO:
					continue
				for dcs in dock_shapes:
					var daabb := _shape_world_aabb(dcs)
					if daabb.size == Vector3.ZERO:
						continue
					var ov := _aabb_overlap_depth(caabb, daabb)
					if ov.x > 0.04 and ov.y > 0.04 and ov.z > 0.04:
						overlap_issues.append("%s:%s vs %s ov=%s" % [sname, ccs.name, dcs.name, str(ov)])

	_record("conn3_zero_dock_carriage_overlap", docks_offset_ok and overlap_issues.is_empty(), {
		"docks_offset_ok": docks_offset_ok,
		"overlaps": overlap_issues.slice(0, 8),
		"lift_bottom": str(lift_bottom),
		"lift_bottom_dock": str(lift_bottom_dock),
		"lift_top": str(lift_top),
		"lift_top_dock": str(lift_top_dock),
	})

	# 2) Move to lower offset dock south of carriage, summon carriage to bottom if needed.
	var south_dock_pos := lift_bottom_dock + Vector3(0.0, 0.20, 0.0)
	await _settle_at(south_dock_pos, true, 12)
	if float(ferry.get("lift_progress")) > 0.005:
		ferry.call("summon_lift", true)
		var wait_bot := Time.get_ticks_msec() + 28000
		while float(ferry.get("lift_progress")) > 0.005 and Time.get_ticks_msec() < wait_bot:
			await physics_frame
	for _f in range(6):
		await physics_frame

	# Capture 02_cliff_lift_docks.png showing offset lower dock + parked carriage + cables!
	await _capture_shot(
		lift_bottom + Vector3(11.0, 5.2, 10.5),
		lift_bottom + Vector3(0.0, 1.4, 0.5),
		"02_cliff_lift_docks.png",
		60.0
	)

	# Walk north from south dock straight into carriage to verify unobstructed boarding!
	var board_walk := await _walk_toward(lift_bottom + Vector3(0.0, 0.14, 0.0), 4.0, 1.4, false)
	_record("conn3_walk_board_lower_dock", bool(board_walk.reached), board_walk)

	# Trigger immediate departure via Y (or interact).
	await _tap_key(KEY_Y)
	await physics_frame
	var prog0 := float(ferry.get("lift_progress"))
	# Wait up to 3.5s for carriage to start moving (or trigger interact if still idle).
	var dep_wait := Time.get_ticks_msec() + 3500
	while float(ferry.get("lift_progress")) <= 0.005 and Time.get_ticks_msec() < dep_wait:
		await physics_frame
	if float(ferry.get("lift_progress")) <= 0.005:
		ferry.call("interact", _player.global_position)
		dep_wait = Time.get_ticks_msec() + 10000
		while float(ferry.get("lift_progress")) <= 0.005 and Time.get_ticks_msec() < dep_wait:
			await physics_frame

	var t_depart := Time.get_ticks_msec()
	var gates_checked := false
	var gate_sides_blocked := {"+x": false, "-x": false, "+z": false, "-z": false}
	var push_stayed_inside := true
	var max_rel_xz := 0.0
	var arr_deadline := t_depart + 32000

	while float(ferry.get("lift_progress")) < 0.995 and Time.get_ticks_msec() < arr_deadline:
		await physics_frame
		var prog := float(ferry.get("lift_progress"))
		if carriage != null:
			var rel := _player.global_position - carriage.global_position
			max_rel_xz = maxf(max_rel_xz, maxf(absf(rel.x), absf(rel.z)))
			if max_rel_xz > 2.8 or rel.y < -1.5:
				push_stayed_inside = false

		# Mid-transit gate collider & lateral push test!
		if not gates_checked and prog >= 0.30 and prog <= 0.60 and carriage != null:
			gates_checked = true
			var origin := carriage.global_position + Vector3.UP * 0.72
			var dirs := {
				"+x": Vector3(1, 0, 0),
				"-x": Vector3(-1, 0, 0),
				"+z": Vector3(0, 0, 1),
				"-z": Vector3(0, 0, -1),
			}
			for dk in dirs.keys():
				var dvec: Vector3 = dirs[dk]
				var hit := _space().intersect_ray(PhysicsRayQueryParameters3D.create(
					origin, origin + dvec * 2.8, 0xFFFFFFFF, [_player.get_rid()]
				))
				if not hit.is_empty() and hit.collider == carriage:
					gate_sides_blocked[dk] = true

			# Try pushing south & east against carriage gates/rails for 0.45s each.
			_player.set("yaw", PI) # Face south (+Z)
			_key(KEY_W, true)
			for _t in range(26):
				await physics_frame
				var rel2 := _player.global_position - carriage.global_position
				if maxf(absf(rel2.x), absf(rel2.z)) > 2.6 or rel2.y < -1.2:
					push_stayed_inside = false
			_key(KEY_W, false)
			_player.set("yaw", -PI * 0.5) # Face east (+X)
			_key(KEY_W, true)
			for _t in range(26):
				await physics_frame
				var rel3 := _player.global_position - carriage.global_position
				if maxf(absf(rel3.x), absf(rel3.z)) > 2.6 or rel3.y < -1.2:
					push_stayed_inside = false
			_key(KEY_W, false)

	var t_arrive := Time.get_ticks_msec()
	var travel_sec := float(t_arrive - t_depart) / 1000.0
	var arrived_prog := float(ferry.get("lift_progress"))
	var all_4_blocked := bool(gate_sides_blocked["+x"]) and bool(gate_sides_blocked["-x"]) and bool(gate_sides_blocked["+z"]) and bool(gate_sides_blocked["-z"])

	_record("conn3_travel_time_scenic", arrived_prog >= 0.995 and travel_sec >= 17.0 and travel_sec <= 23.0, {
		"travel_sec": snappedf(travel_sec, 0.05),
		"start_prog": prog0,
		"end_prog": arrived_prog,
	})
	_record("conn3_transit_safety_gates_solid", gates_checked and all_4_blocked and push_stayed_inside, {
		"sides_blocked": gate_sides_blocked,
		"stayed_inside": push_stayed_inside,
		"max_rel_xz": snappedf(max_rel_xz, 0.02),
	})

	for _f in range(10):
		await physics_frame
	var top_p := _player.global_position
	var top_arrived_ok := absf(top_p.y - 140.0) < 0.8 and top_p.distance_to(lift_top) < 3.5 and not _player.has_meta("sky_lift_attached")
	_record("conn3_upper_dock_arrival", top_arrived_ok, {
		"pos": str(top_p),
		"dist_to_lift_top": snappedf(top_p.distance_to(lift_top), 0.02),
		"still_attached": _player.has_meta("sky_lift_attached"),
	})

	# Walk north onto upper dock and pier all the way to cloud_6 (380, 140, -550) while timing hold window!
	var hold_left_msec := -1
	var walk_cloud6 := await _walk_toward(CLOUD6_CENTER, 7.5, 2.5, true, func() -> bool:
		if hold_left_msec < 0 and float(ferry.get("lift_progress")) < 0.995:
			hold_left_msec = Time.get_ticks_msec()
		return false
	)
	# Keep watching carriage until it leaves upper dock to measure exact hold window (>= 8s).
	var hold_deadline := t_arrive + 16000
	while hold_left_msec < 0 and Time.get_ticks_msec() < hold_deadline:
		await physics_frame
		if float(ferry.get("lift_progress")) < 0.995:
			hold_left_msec = Time.get_ticks_msec()
	var hold_sec := float((hold_left_msec if hold_left_msec > 0 else Time.get_ticks_msec()) - t_arrive) / 1000.0

	_record("conn3_hold_window_ge_8s", hold_sec >= 8.0, {"hold_sec": snappedf(hold_sec, 0.05)})
	_record("conn3_walk_upper_dock_to_cloud6", bool(walk_cloud6.reached) and _player.global_position.y > 139.2 and _player.is_on_floor(), walk_cloud6)

# ---------------------------------------------------------------------------
# 1.5 Conn 4: Sea Torii Water Portal & Pier Wade Unlock
# ---------------------------------------------------------------------------

func _read_max_wade_depth() -> float:
	var spec: Variant = _world.get("spec")
	if typeof(spec) != TYPE_DICTIONARY:
		return -1.0
	var bay: Dictionary = (spec as Dictionary).get("bay_layout", {})
	var pol: Dictionary = bay.get("shallow_policy", {})
	return float(pol.get("max_wade_depth_m", -1.0))

func _test_conn4_sea_torii() -> void:
	_log("\n=== [CONN 4] SEA TORII PIER WADE & WATER PORTAL ===")
	var travel: Node = _layer.get("travel_play") as Node
	var sky: Node = _layer.get("sky_expansion") as Node
	if travel == null or sky == null:
		_record("conn4_modules_present", false)
		return

	var pier_head_y := _height_at(602.5, -345.0) + 0.25
	var pier_head := Vector3(602.5, pier_head_y, -345.0)
	var entries_v: Variant = sky.get("sky_entries")
	if entries_v is Array:
		for e in (entries_v as Array):
			if e is Dictionary and str((e as Dictionary).get("id", "")) == "conn4_torii":
				var ef: Variant = (e as Dictionary).get("from")
				if ef is Vector3:
					pier_head = ef as Vector3
				break
	await _settle_at(pier_head + Vector3.UP * 0.14, true, 12)

	var wade_start := _read_max_wade_depth()
	var track := {"wade_min": wade_start, "max_x": _player.global_position.x}
	var walk_res := await _walk_toward(SEA_TORII_POS, 7.5, 2.0, false, func() -> bool:
		track["wade_min"] = minf(float(track["wade_min"]), _read_max_wade_depth())
		track["max_x"] = maxf(float(track["max_x"]), _player.global_position.x)
		return bool(travel.get("in_flight"))
	)
	var wade_min_seen := float(track["wade_min"])
	var max_x := maxf(float(track["max_x"]), _player.global_position.x)
	var auto_triggered := bool(travel.get("in_flight"))
	if not auto_triggered:
		# Try Y/E interact at end of pier if walk stopped just short of auto-trigger core.
		await _tap_key(KEY_Y)
		await physics_frame

	var portal_started := bool(travel.get("in_flight"))
	_record("conn4_pier_wade_unlocked", wade_start >= 50.0 and wade_min_seen >= 50.0 and max_x >= 612.2 and portal_started, {
		"wade_start": wade_start,
		"wade_min_seen": wade_min_seen,
		"max_x_walked": snappedf(max_x, 0.02),
		"auto_triggered": auto_triggered,
		"walk": walk_res,
	})

	var deadline := Time.get_ticks_msec() + 12000
	while bool(travel.get("in_flight")) and Time.get_ticks_msec() < deadline:
		await physics_frame
	for _f in range(12):
		await physics_frame

	var end_p := _player.global_position
	var dist := end_p.distance_to(MOON_SOUTH_COURT)
	_record("conn4_water_portal_arrives_moon", portal_started and not bool(travel.get("in_flight")) and dist < 2.8 and _player.is_on_floor(), {
		"started": portal_started,
		"end_pos": str(end_p),
		"dist_to_moon_south": snappedf(dist, 0.02),
		"on_floor": _player.is_on_floor(),
	})

# ---------------------------------------------------------------------------
# 1.6 Conn 5: Qinglan East Cliff Bell & Starlight Cloud Whale Ride
# ---------------------------------------------------------------------------

func _test_conn5_cloud_whale() -> void:
	_log("\n=== [CONN 5] QINGLAN BELL & STARLIGHT CLOUD WHALE ===")
	var sky: Node = _layer.get("sky_expansion") as Node
	var whale: Node = _find_whale()
	if sky == null or whale == null:
		_record("conn5_whale_module_present", false, {"sky": sky != null, "whale": whale != null})
		return

	var dock_bottom: Vector3 = whale.get("dock_bottom")
	var dock_top: Vector3 = whale.get("dock_top")
	var idle_pos: Vector3 = whale.call("get_whale_position") if whale.has_method("get_whale_position") else Vector3.ZERO
	var preview_pts: PackedVector3Array = whale.call("get_route_preview_points") if whale.has_method("get_route_preview_points") else PackedVector3Array()
	_record("conn5_whale_initialized", dock_bottom != Vector3.ZERO and dock_top.distance_to(WHALE_DOCK_TOP_EXPECTED) < 4.0 and idle_pos.y > 70.0 and preview_pts.size() >= 4, {
		"dock_bottom": str(dock_bottom),
		"dock_top": str(dock_top),
		"idle_whale_pos": str(idle_pos),
		"route_preview_pts": preview_pts.size(),
	})

	var clr: Dictionary = whale.call("audit_sky_clearance") if whale.has_method("audit_sky_clearance") else {"violations": ["missing_method"], "min_agl_cruise_m": -1.0}
	var clr_viols: Array = clr.get("violations", []) if clr.get("violations") is Array else []
	_record("conn5_whale_sky_clearance", clr_viols.is_empty() and float(clr.get("min_agl_cruise_m", -1.0)) >= 18.0, clr)

	# Go to Qinglan East Cliff bell platform and ring bell via Y.
	await _settle_at(dock_bottom + Vector3.UP * 0.22, true, 12)
	var bell_hint := str(whale.call("hint", _player.global_position)) if whale.has_method("hint") else ""
	await _tap_key(KEY_Y)
	await physics_frame
	var busy := bool(whale.call("is_busy")) if whale.has_method("is_busy") else false
	if not busy and whale.has_method("interact"):
		whale.call("interact", _player.global_position)
		await physics_frame
		busy = bool(whale.call("is_busy"))

	# Wait for whale to swoop close to the bell dock, then capture 04_cloud_whale_bell.png!
	var t_call := Time.get_ticks_msec()
	var bell_shot := false
	var ride_start_deadline := t_call + 14000
	while not bool(whale.call("is_riding")) and Time.get_ticks_msec() < ride_start_deadline:
		await physics_frame
		var wpos: Vector3 = whale.call("get_whale_position")
		if not bell_shot and (wpos.distance_to(dock_bottom) < 26.0 or Time.get_ticks_msec() - t_call > 2600):
			bell_shot = true
			await _capture_shot(
				dock_bottom + Vector3(-10.5, 5.2, 11.5),
				dock_bottom.lerp(wpos, 0.45) + Vector3.UP * 2.2,
				"04_cloud_whale_bell.png",
				62.0
			)

	var riding_up := bool(whale.call("is_riding"))
	var approach_sec := float(Time.get_ticks_msec() - t_call) / 1000.0
	_record("conn5_bell_summons_and_boards_whale", busy and riding_up and not bell_hint.is_empty(), {
		"hint": bell_hint,
		"approach_sec": snappedf(approach_sec, 0.05),
		"riding": riding_up,
	})
	if not riding_up:
		return

	# Ride all the way up to Moon East Dais, monitoring mid-cruise AGL and capturing 05_cloud_whale_riding.png high in open sky!
	var t_ride_up := Time.get_ticks_msec()
	var riding_shot := false
	var min_up_cruise_agl := 9999.0
	var dur_up := float(whale.get("_state_duration")) if float(whale.get("_state_duration")) > 1.0 else 23.0
	var ride_up_deadline := t_ride_up + 38000
	while bool(whale.call("is_riding")) and Time.get_ticks_msec() < ride_up_deadline:
		await physics_frame
		var elapsed := float(Time.get_ticks_msec() - t_ride_up) / 1000.0
		if elapsed >= 2.5 and elapsed <= dur_up - 2.5:
			var p_now := _player.global_position
			min_up_cruise_agl = minf(min_up_cruise_agl, p_now.y - _height_at(p_now.x, p_now.z))
		if not riding_shot and (elapsed >= 10.5 or _player.global_position.y >= 110.0):
			riding_shot = true
			var wp: Vector3 = whale.call("get_whale_position")
			await _capture_shot(
				wp + Vector3(16.0, 5.5, 18.0),
				wp + Vector3(0.0, 0.5, -3.0),
				"05_cloud_whale_riding.png",
				62.0
			)

	var ride_up_sec := float(Time.get_ticks_msec() - t_ride_up) / 1000.0
	for _f in range(14):
		await physics_frame
	var arr_top := _player.global_position
	var top_ok := not bool(whale.call("is_riding")) and arr_top.distance_to(dock_top) < 4.5 and absf(arr_top.y - 146.15) < 1.0 and _player.is_on_floor() and min_up_cruise_agl >= 14.0
	_record("conn5_whale_arrives_moon_east_dais", top_ok, {
		"ride_up_sec": snappedf(ride_up_sec, 0.1),
		"min_up_cruise_agl_m": snappedf(min_up_cruise_agl, 0.2),
		"arr_pos": str(arr_top),
		"dist_to_dock_top": snappedf(arr_top.distance_to(dock_top), 0.02),
		"on_floor": _player.is_on_floor(),
	})

	# Check bridge from Moon East Dais (528, 146.15, -618) -> Moon east rim (518, 146, -618).
	var bridge_gaps := 0
	for i in range(6):
		var px := lerpf(dock_top.x, 518.0, float(i) / 5.0)
		var fl := _ray_floor(Vector3(px, 146.15, dock_top.z), 0.8, 1.5, 1)
		if fl.is_empty():
			bridge_gaps += 1
	_record("conn5_moon_east_dais_bridge_solid", bridge_gaps == 0, {"bridge_gaps": bridge_gaps})

	# Wait briefly if whale is departing (5.5s DEPARTING state), then ring return bell at Moon East Dais!
	var dep_cd := Time.get_ticks_msec() + 9500
	while bool(whale.call("is_busy")) and Time.get_ticks_msec() < dep_cd:
		await physics_frame

	await _settle_at(dock_top + Vector3.UP * 0.18, true, 8)
	await _tap_key(KEY_Y)
	await physics_frame
	if not bool(whale.call("is_busy")) and whale.has_method("interact"):
		whale.call("interact", _player.global_position)
		await physics_frame

	var ret_board_dl := Time.get_ticks_msec() + 14000
	while not bool(whale.call("is_riding")) and Time.get_ticks_msec() < ret_board_dl:
		await physics_frame
	var riding_down := bool(whale.call("is_riding"))
	var t_ride_down := Time.get_ticks_msec()
	var min_down_cruise_agl := 9999.0
	var dur_down := float(whale.get("_state_duration")) if float(whale.get("_state_duration")) > 1.0 else 21.0
	var ret_land_dl := t_ride_down + 38000
	while bool(whale.call("is_riding")) and Time.get_ticks_msec() < ret_land_dl:
		await physics_frame
		var elapsed_d := float(Time.get_ticks_msec() - t_ride_down) / 1000.0
		if elapsed_d >= 2.5 and elapsed_d <= dur_down - 2.5:
			var pd := _player.global_position
			min_down_cruise_agl = minf(min_down_cruise_agl, pd.y - _height_at(pd.x, pd.z))
	var ride_down_sec := float(Time.get_ticks_msec() - t_ride_down) / 1000.0
	for _f in range(14):
		await physics_frame

	var arr_bot := _player.global_position
	var bot_ok := riding_down and not bool(whale.call("is_riding")) and arr_bot.distance_to(dock_bottom) < 4.5 and _player.is_on_floor() and min_down_cruise_agl >= 14.0
	_record("conn5_return_bell_flies_back_to_cliff", bot_ok, {
		"riding_down": riding_down,
		"ride_down_sec": snappedf(ride_down_sec, 0.1),
		"min_down_cruise_agl_m": snappedf(min_down_cruise_agl, 0.2),
		"arr_pos": str(arr_bot),
		"dist_to_dock_bottom": snappedf(arr_bot.distance_to(dock_bottom), 0.02),
		"on_floor": _player.is_on_floor(),
	})

# ---------------------------------------------------------------------------
# 2. Two Small Islands Rebuilt Architecture (Coral & Forest)
# ---------------------------------------------------------------------------

func _test_small_islands_arch() -> void:
	_log("\n=== [ISLANDS] CORAL & FOREST ISLAND ARCHITECTURE REBUILD ===")
	var iar: Node = _find_island_arch()
	if iar == null:
		_record("islands_arch_rebuild_present", false)
		return

	# Check consolidated draw calls (<= 2 opaque/glass MeshInstance3D per island).
	var coral_mis: Array[String] = []
	var forest_mis: Array[String] = []
	var other_mis: Array[String] = []
	for ch in iar.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := str(mi.name)
		var low := nm.to_lower()
		if low.contains("coral"):
			coral_mis.append(nm)
		elif low.contains("forest"):
			forest_mis.append(nm)
		else:
			var aabb := mi.global_transform * mi.get_aabb()
			if aabb.get_center().x > 100.0:
				coral_mis.append(nm)
			elif aabb.get_center().x < 50.0:
				forest_mis.append(nm)
			else:
				other_mis.append(nm)

	_record("islands_consolidated_draw_calls", coral_mis.size() >= 1 and coral_mis.size() <= 2 and forest_mis.size() >= 1 and forest_mis.size() <= 2 and other_mis.is_empty(), {
		"coral_meshes": coral_mis,
		"forest_meshes": forest_mis,
		"other_meshes": other_mis,
	})

	# --- Coral Island ---
	await _settle_at(Vector3(263.5, 0.0, 429.0), true, 16)
	await _capture_shot(
		Vector3(300.0, 12.5, 456.0),
		Vector3(268.0, 1.5, 430.0),
		"06_coral_island_modern.png",
		62.0
	)

	var coral_doors := [
		{"id": "ISLAND_LOBBY", "outside": Vector3(263.5, -0.7, 428.8), "door": Vector3(263.5, -0.7, 427.4), "inside": Vector3(263.5, -0.7, 423.5)},
		{"id": "VILLA_0", "outside": Vector3(276.0, -0.8, 432.6), "door": Vector3(276.0, -0.8, 431.4), "inside": Vector3(276.0, -0.8, 427.5)},
		{"id": "VILLA_1", "outside": Vector3(280.0, -0.8, 447.6), "door": Vector3(280.0, -0.8, 446.4), "inside": Vector3(280.0, -0.8, 442.5)},
		{"id": "VILLA_2", "outside": Vector3(280.0, -0.8, 462.6), "door": Vector3(280.0, -0.8, 461.4), "inside": Vector3(280.0, -0.8, 457.0)},
		{"id": "VILLA_3", "outside": Vector3(276.0, -0.8, 477.6), "door": Vector3(276.0, -0.8, 476.4), "inside": Vector3(276.0, -0.8, 472.0)},
	]
	var coral_door_issues: Array[String] = []
	for row in coral_doors:
		var d_ov := _capsule_overlaps(row.door, 1)
		var i_ov := _capsule_overlaps(row.inside, 1)
		var i_fl := _ray_floor(row.inside, 1.0, 1.5, 1)
		if not d_ov.is_empty():
			coral_door_issues.append("%s_door_blocked:%s" % [row.id, str(d_ov[0])])
		if not i_ov.is_empty():
			coral_door_issues.append("%s_inside_blocked:%s" % [row.id, str(i_ov[0])])
		if i_fl.is_empty():
			coral_door_issues.append("%s_no_floor" % row.id)

	# Walk through ISLAND_LOBBY & VILLA_0 doors to verify physical passability.
	await _settle_at(Vector3(263.5, -0.58, 428.8), true, 8)
	var walk_lobby := await _walk_toward(Vector3(263.5, -0.58, 422.5), 4.0, 1.2, false)
	await _settle_at(Vector3(276.0, -0.68, 432.6), true, 8)
	var walk_v0 := await _walk_toward(Vector3(276.0, -0.68, 426.5), 4.0, 1.2, false)
	var lobby_2f_ov := _capsule_overlaps(Vector3(268.0, 2.32, 424.36), 1)
	if not lobby_2f_ov.is_empty():
		coral_door_issues.append("ISLAND_LOBBY_2F_blocked:%s" % str(lobby_2f_ov[0]))

	_record("islands_coral_doors_walkable", coral_door_issues.is_empty() and bool(walk_lobby.reached) and bool(walk_v0.reached), {
		"issues": coral_door_issues,
		"walk_lobby": walk_lobby,
		"walk_villa0": walk_v0,
	})

	# --- Forest Island ---
	await _settle_at(Vector3(-55.0, 5.0, 488.0), true, 16)
	await _capture_shot(
		Vector3(-34.0, 25.0, 540.0),
		Vector3(-46.0, 5.5, 488.0),
		"07_forest_island_nordic.png",
		64.0
	)

	var forest_doors := [
		{"id": "FOREST_LODGE", "door": Vector3(-75.0, 1.4, 474.9), "inside": Vector3(-75.0, 1.4, 471.5)},
		{"id": "FOREST_OBSERVATORY", "door": Vector3(-59.0, 4.1, 519.4), "inside": Vector3(-59.0, 4.1, 516.5)},
		{"id": "TREEHOUSE_1", "door": Vector3(-44.0, 6.8, 483.7), "inside": Vector3(-44.0, 6.8, 480.5)},
		{"id": "TREEHOUSE_2", "door": Vector3(-21.0, 8.8, 484.7), "inside": Vector3(-21.0, 8.8, 481.5)},
		{"id": "TREEHOUSE_3", "door": Vector3(-39.0, 7.6, 504.7), "inside": Vector3(-39.0, 7.6, 501.5)},
		{"id": "TREEHOUSE_4", "door": Vector3(-17.0, 8.6, 504.7), "inside": Vector3(-17.0, 8.6, 501.5)},
	]
	var forest_door_issues: Array[String] = []
	for row in forest_doors:
		var d_ov := _capsule_overlaps(row.door, 1)
		var i_ov := _capsule_overlaps(row.inside, 1)
		var i_fl := _ray_floor(row.inside, 1.0, 1.5, 1)
		if not d_ov.is_empty():
			forest_door_issues.append("%s_door_blocked:%s" % [row.id, str(d_ov[0])])
		if not i_ov.is_empty():
			forest_door_issues.append("%s_inside_blocked:%s" % [row.id, str(i_ov[0])])
		if i_fl.is_empty():
			forest_door_issues.append("%s_no_floor" % row.id)

	await _settle_at(Vector3(-75.0, 1.55, 476.0), true, 8)
	var walk_lodge := await _walk_toward(Vector3(-75.0, 1.55, 471.2), 4.0, 1.2, false)
	await _settle_at(Vector3(-59.0, 4.25, 520.6), true, 8)
	var walk_obs := await _walk_toward(Vector3(-59.0, 4.25, 516.2), 4.0, 1.2, false)

	_record("islands_forest_doors_walkable", forest_door_issues.is_empty() and bool(walk_lodge.reached) and bool(walk_obs.reached), {
		"issues": forest_door_issues,
		"walk_lodge": walk_lodge,
		"walk_observatory": walk_obs,
	})

	# Check entire canopy_loop clearance & live walk between TREEHOUSE_1 and TREEHOUSE_2!
	var canopy_pts := _load_canopy_loop_points()
	var canopy_blocks: Array[String] = []
	var canopy_misses := 0
	for i in range(canopy_pts.size() - 1):
		var a := canopy_pts[i]
		var b := canopy_pts[i + 1]
		var steps := maxi(1, ceili(a.distance_to(b) / 2.0))
		for s in range(steps + 1):
			var pt := a.lerp(b, float(s) / float(steps))
			var fl := _ray_floor(pt, 1.5, 2.0, 1)
			if fl.is_empty():
				canopy_misses += 1
				continue
			var fy := float(fl.position.y)
			var ov := _capsule_overlaps(Vector3(pt.x, fy, pt.z), 1)
			for hit_path in ov:
				if hit_path.contains("IslandArchRebuild") or hit_path.contains("ForestBody"):
					canopy_blocks.append("@(%.1f,%.1f,%.1f):%s" % [pt.x, fy, pt.z, hit_path])

	await _settle_at(Vector3(-44.0, 6.95, 486.0), true, 8)
	var walk_canopy1 := await _walk_toward(Vector3(-30.0, 7.8, 487.0), 5.0, 1.6, true)
	var walk_canopy2 := await _walk_toward(Vector3(-21.0, 8.8, 487.0), 4.0, 1.6, true)
	for _f in range(8):
		await physics_frame
	_record("islands_forest_canopy_loop_clear", canopy_blocks.is_empty() and canopy_misses == 0 and bool(walk_canopy1.reached) and bool(walk_canopy2.reached), {
		"samples_pts": canopy_pts.size(),
		"floor_misses": canopy_misses,
		"blocks": canopy_blocks.slice(0, 8),
		"walk_th1_to_mid": walk_canopy1,
		"walk_mid_to_th2": walk_canopy2,
	})

func _load_canopy_loop_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	var spec: Variant = _world.get("spec")
	if typeof(spec) == TYPE_DICTIONARY:
		var bay: Dictionary = (spec as Dictionary).get("bay_layout", {})
		var sea_y := float(bay.get("sea_y", -2.4))
		var isl2: Dictionary = bay.get("island2", {})
		for r in isl2.get("canopy_routes", []):
			if r is Dictionary and str((r as Dictionary).get("id", "")) == "canopy_loop":
				for pt in (r as Dictionary).get("points", []):
					out.append(Vector3(float(pt[0]), float(pt[1]) + sea_y, float(pt[2])))
				break
	if out.is_empty():
		out = PackedVector3Array([
			Vector3(-52.0, 6.8, 486.0), Vector3(-44.0, 6.8, 486.0), Vector3(-30.0, 7.8, 487.0),
			Vector3(-21.0, 8.8, 487.0), Vector3(-9.0, 8.8, 492.0), Vector3(-7.0, 8.7, 508.0),
			Vector3(-17.0, 8.6, 507.0), Vector3(-28.0, 8.1, 509.0), Vector3(-39.0, 7.6, 507.0),
			Vector3(-51.0, 7.4, 501.0), Vector3(-52.0, 6.8, 486.0),
		])
	return out

# ---------------------------------------------------------------------------
# 3. Fairy Island Bridge-Entrance Natural Sightseeing Park
# ---------------------------------------------------------------------------

func _test_fairy_nature_park() -> void:
	_log("\n=== [FAIRY PARK] BRIDGE-ENTRANCE NATURAL SIGHTSEEING PARK ===")
	var park: Node = _find_fairy_park()
	if park == null:
		_record("fairy_park_present", false)
		return

	await _settle_at(Vector3(-647.0, 4.2, 300.0), true, 14)

	# 1) Audit ZERO buildings inside FairyNaturePark.
	var forbidden := ["house", "pavilion", "building", "villa", "lodge", "tower", "pagoda", "gazebo", "hut", "shed", "arch", "wall", "roof"]
	var building_hits: Array[String] = []
	var mmi_count := 0
	var mi_count := 0
	for ch in park.find_children("*", "Node", true, false):
		var low := str(ch.name).to_lower()
		for kw in forbidden:
			if low.contains(kw):
				building_hits.append(str(ch.name))
				break
		if ch is MultiMeshInstance3D:
			mmi_count += 1
		elif ch is MeshInstance3D:
			mi_count += 1

	# Check S1_FullIslandLandform material upgrade & stale S1_Landform_Terraced hidden.
	var landform: MeshInstance3D = _layer.sky_island.find_child("S1_FullIslandLandform", true, false) as MeshInstance3D if _layer.get("sky_island") != null else null
	var terraced: Node3D = _layer.sky_island.find_child("S1_Landform_Terraced", true, false) as Node3D if _layer.get("sky_island") != null else null
	var landform_shader_ok := landform != null and landform.visible and (landform.material_override is ShaderMaterial)
	var terraced_hidden := (terraced == null) or (not terraced.visible)
	var ready_ok := (not park.has_method("is_ready")) or bool(park.call("is_ready"))
	var brooks_v: Variant = park.call("get_map_water_polylines") if park.has_method("get_map_water_polylines") else []
	var brook_cnt := (brooks_v as Array).size() if brooks_v is Array else 0

	_record("fairy_park_zero_buildings_and_batched", ready_ok and building_hits.is_empty() and mmi_count >= 2 and landform_shader_ok and terraced_hidden and brook_cnt >= 3, {
		"ready": ready_ok,
		"building_hits": building_hits,
		"multimesh_nodes": mmi_count,
		"mesh_nodes": mi_count,
		"landform_shader_upgraded": landform_shader_ok,
		"terraced_hidden": terraced_hidden,
		"brook_polylines": brook_cnt,
	})

	# 2) Verify 3 terraced pools present.
	var polys: Array = []
	if park.has_method("get_map_water_polygons"):
		var raw: Variant = park.call("get_map_water_polygons")
		if raw is Array:
			polys = raw as Array
	var pool_centers: Array[Vector2] = []
	for poly in polys:
		if poly is PackedVector2Array and (poly as PackedVector2Array).size() >= 3:
			var avg := Vector2.ZERO
			for p2 in (poly as PackedVector2Array):
				avg += p2
			pool_centers.append(avg / float((poly as PackedVector2Array).size()))
		elif poly is Dictionary:
			var d := poly as Dictionary
			if d.has("points") and d.points is PackedVector2Array and (d.points as PackedVector2Array).size() >= 3:
				var avg := Vector2.ZERO
				for p2 in (d.points as PackedVector2Array):
					avg += p2
				pool_centers.append(avg / float((d.points as PackedVector2Array).size()))
			elif d.has("center"):
				var c: Variant = d.center
				if c is Vector3:
					pool_centers.append(Vector2((c as Vector3).x, (c as Vector3).z))
				elif c is Vector2:
					pool_centers.append(c as Vector2)

	_record("fairy_park_three_terraced_pools", polys.size() >= 3, {
		"water_polygon_count": polys.size(),
		"pool_centers": pool_centers.map(func(v: Vector2) -> String: return "(%.1f,%.1f)" % [v.x, v.y]),
	})

	# 3) Verify bridge entrances stay 100% clear of trees/rocks.
	var bridge_checks := [
		["SeaBridge", Vector3(-647.0, 4.0, 300.0)],
		["YunxiuNorthBridge", Vector3(-686.0, 4.1, 394.0)],
		["YunxiuSouthBridge", Vector3(-707.0, 4.1, 459.0)],
	]
	var bridge_blocks: Array[String] = []
	for bc in bridge_checks:
		var ov := _capsule_overlaps(bc[1], 1)
		if not ov.is_empty():
			bridge_blocks.append("%s:%s" % [bc[0], str(ov[0])])
	_record("fairy_park_bridges_clear", bridge_blocks.is_empty(), {"blocks": bridge_blocks})

	# 4) Capture 08_fairy_park_overview.png and 09_fairy_park_eye.png.
	await _capture_shot(
		Vector3(-596.0, 68.0, 434.0),
		Vector3(-686.0, 3.0, 386.0),
		"08_fairy_park_overview.png",
		60.0
	)
	var eye_origin := Vector3(-706.0, 6.2, 354.0)
	var eye_target := Vector3(-666.0, 2.4, 416.0)
	if pool_centers.size() >= 3:
		var p0 := pool_centers[0]
		var p2 := pool_centers[2]
		var fl0 := _ray_floor(Vector3(p0.x + 8.0, 12.0, p0.y - 6.0), 4.0, 16.0, 1)
		var ey := (float(fl0.position.y) + 2.1) if not fl0.is_empty() else 6.0
		eye_origin = Vector3(p0.x + 8.0, ey, p0.y - 6.0)
		eye_target = Vector3(p2.x, 2.2, p2.y)
	await _capture_shot(eye_origin, eye_target, "09_fairy_park_eye.png", 62.0)

	# 5) Walk the natural scenic loop: SeaBridge -> 入口御剑台 -> 29 trail_points (Pools/Underpass/Ford/Headland 3) -> 云岫南桥, plus 云岫北桥 ramp!
	var waypoints: Array[Dictionary] = [
		{"name": "SeaBridge_apron", "pos": Vector3(-648.0, 4.05, 300.0)},
		{"name": "SwordPad_corner", "pos": Vector3(-648.0, 4.05, 311.0)},
	]
	var exposed_trail: Variant = park.get("trail_points")
	if exposed_trail is PackedVector3Array and (exposed_trail as PackedVector3Array).size() >= 4:
		var tp := exposed_trail as PackedVector3Array
		for i in range(tp.size()):
			waypoints.append({"name": "trail_%d" % i, "pos": tp[i]})
		waypoints.append({"name": "yunxiu_south_ramp", "pos": Vector3(-706.6, 4.08, 456.6)})
		waypoints.append({"name": "yunxiu_south_bridge", "pos": Vector3(-707.0, 4.10, 459.0)})
	else:
		waypoints.append({"name": "upper_pool_rim", "pos": Vector3(-712.5, 4.2, 345.5)})
		waypoints.append({"name": "mid_pool_rim", "pos": Vector3(-663.5, 3.6, 369.5)})
		waypoints.append({"name": "yunxiu_north_bridge", "pos": Vector3(-686.0, 4.1, 394.0)})
		waypoints.append({"name": "lower_pool_rim", "pos": Vector3(-680.0, 3.2, 422.5)})
		waypoints.append({"name": "se_rock_headland", "pos": Vector3(-665.0, 2.6, 444.0)})
		waypoints.append({"name": "yunxiu_south_bridge", "pos": Vector3(-707.0, 4.1, 459.0)})

	await _settle_at(Vector3(-647.0, 4.15, 300.0), true, 10)
	var leg_results: Array[Dictionary] = []
	var loop_ok := true
	var fell_sea := false
	for wp in waypoints:
		var tgt: Vector3 = wp.pos
		var dist := Vector2(tgt.x - _player.global_position.x, tgt.z - _player.global_position.z).length()
		var max_s := clampf(dist / 4.0 + 3.0, 4.0, 18.0)
		var res := await _walk_toward(tgt, max_s, 3.0, true)
		if float(res.min_y) < -1.8:
			fell_sea = true
		var floor_hit := _ray_floor(_player.global_position, 0.8, 1.6, 1)
		var grounded_ok: bool = bool(res.on_floor) or float(res.grounded_ratio) >= 0.25 or not floor_hit.is_empty()
		var leg_ok: bool = bool(res.reached) and grounded_ok and float(res.min_y) >= -1.8
		if not leg_ok:
			loop_ok = false
		leg_results.append({
			"wp": wp.name,
			"reached": res.reached,
			"dist": res.end_dist_xz,
			"on_floor": grounded_ok,
			"min_y": res.min_y,
		})

	# Also verify 云岫北桥 north approach ramp (-685.5, y, 386.0) -> (-686.0, 4.1, 394.0).
	var nb_start_y := float(park.call("sample_island_y", -685.5, 386.0)) + 0.16 if park.has_method("sample_island_y") else 3.5
	await _settle_at(Vector3(-685.5, nb_start_y, 386.0), true, 8)
	var nb_ramp := await _walk_toward(Vector3(-686.0, 4.1, 391.6), 4.0, 2.0, false)
	var nb_deck := await _walk_toward(Vector3(-686.0, 4.1, 394.0), 4.0, 2.2, false)
	var nb_ok := bool(nb_ramp.reached) and bool(nb_deck.reached) and _player.is_on_floor() and _player.global_position.y > 3.6
	if not nb_ok:
		loop_ok = false

	_record("fairy_park_scenic_loop_walkable", loop_ok and not fell_sea, {
		"fell_in_sea": fell_sea,
		"north_bridge_approach_ok": nb_ok,
		"legs_count": leg_results.size(),
		"failed_legs": leg_results.filter(func(r: Dictionary) -> bool: return not (bool(r.reached) and bool(r.on_floor))),
	})

# ---------------------------------------------------------------------------
# 4. World Atlas (All 5 Sky Routes + Whale + Fairy Park Pools)
# ---------------------------------------------------------------------------

func _test_map_overlay() -> void:
	_log("\n=== [MAP] WORLD ATLAS (5 SKY ROUTES + WHALE + FAIRY POOLS) ===")
	var sky: Node = _layer.get("sky_expansion") as Node
	var marker: Node = _layer.get("map_marker") as Node
	var atlas_map := _layer.get("world_map_ui") as CanvasLayer
	var atlas := _layer.get("atlas_data") as RefCounted
	if sky == null or marker == null or atlas_map == null or atlas == null:
		_record("map_modules_present", false)
		return

	var entries: Array = sky.get("sky_entries") as Array
	var entry_ids: Array[String] = []
	var torii_from := Vector3.ZERO
	for e in entries:
		var eid := str(e.get("id", ""))
		entry_ids.append(eid)
		if eid == "conn4_torii":
			torii_from = e.get("from", Vector3.ZERO)

	var expected_ids := ["conn1_sword", "conn2_glider", "conn3_lift", "conn4_torii", "conn5_whale"]
	var missing_ids: Array[String] = []
	var places_by_id: Dictionary = atlas.get("places_by_id")
	for eid in expected_ids:
		if not entry_ids.has(eid) or not places_by_id.has(eid):
			missing_ids.append(eid)

	var regs := {}
	if marker.has_method("get_registered_markers"):
		for m in marker.call("get_registered_markers"):
			regs[str(m.get("id", ""))] = m.get("pos", Vector3.ZERO)
	var has_whale_dock := regs.has("sky_whale_dock")
	var torii_reg: Vector3 = regs.get("conn4_torii", Vector3.INF)
	var sky_cls_whale := bool(marker.call("_is_floating_island_destination", WHALE_DOCK_TOP_EXPECTED)) if marker.has_method("_is_floating_island_destination") else true
	var sky_cls_mtn := bool(marker.call("_is_floating_island_destination", Vector3(40.0, 59.0, -338.0))) if marker.has_method("_is_floating_island_destination") else false

	_record("map_all_5_sky_routes_registered", entries.size() == 5 and missing_ids.is_empty() and torii_from.x < 612.0 and torii_reg.x < 612.0 and has_whale_dock and sky_cls_whale and not sky_cls_mtn, {
		"count": entries.size(),
		"entry_ids": entry_ids,
		"missing": missing_ids,
		"conn4_torii_from": str(torii_from),
		"conn4_torii_marker": str(torii_reg),
		"has_sky_whale_dock": has_whale_dock,
		"whale_dock_is_sky": sky_cls_whale,
		"mtn_slope_is_sky": sky_cls_mtn,
	})

	await _tap_key(KEY_M)
	for _t in range(25):
		await process_frame
	if bool(atlas_map.call("is_open")):
		atlas_map.call("_toggle_route", "route_sky_network")
		for _t in range(15):
			await process_frame
	var modal := _main.get("modal") as Control
	var atlas_visible := bool(atlas_map.call("is_open")) and str(atlas_map.get("_active_route_id")) == "route_sky_network"
	_record("map_overlay_visible", atlas_visible and (modal == null or not modal.is_visible_in_tree()))
	await _capture_current_view("10_map_overlay_5routes.png")
	atlas_map.call("close_map")
	for _t in range(8):
		await process_frame

# ---------------------------------------------------------------------------
# 5. Scenic Polish & Atmosphere Vistas (Noon & Sunset)
# ---------------------------------------------------------------------------

func _test_scenic_polish() -> void:
	_log("\n=== [SCENIC] ATMOSPHERE, SKY, WATER & SCENIC POLISH VISTAS ===")
	var sp: Node = _layer.get("scenic_polish") as Node
	var atm: Node = _layer.get("restyle_atmosphere") as Node
	var env_node: WorldEnvironment = _main.get("environment") as WorldEnvironment if _main != null else null
	var env: Environment = env_node.environment if env_node != null else null
	var sp_ok := sp != null and is_instance_valid(sp.find_child("SkyCloudSeaMist", false, false)) \
		and is_instance_valid(sp.find_child("AmbientMotes", false, false)) \
		and is_instance_valid(sp.find_child("SoaringBirds", false, false)) \
		and is_instance_valid(sp.find_child("ScenicSunbeams", false, false))
	var atm_ok := atm != null and env != null and env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY \
		and env.glow_enabled and env.adjustment_enabled
	_record("scenic_polish_and_atmosphere_active", sp_ok and atm_ok, {
		"scenic_polish_present": sp != null,
		"ambient_source_sky": env != null and env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY,
		"glow_enabled": env != null and env.glow_enabled,
		"adjustment_enabled": env != null and env.adjustment_enabled,
	})

	await _settle_at(Vector3(245.0, 2.5, 420.0), true, 10)
	if atm != null and atm.has_method("apply_preset"):
		atm.call("apply_preset", 0, false)
	for _f in range(10):
		await process_frame
	await _capture_shot(
		Vector3(295.0, 34.0, 315.0),
		Vector3(165.0, 10.0, 475.0),
		"11_scenic_vista_noon.png",
		66.0
	)

	if atm != null and atm.has_method("apply_preset"):
		atm.call("apply_preset", 1, false)
		for _f in range(12):
			await process_frame
	await _capture_shot(
		Vector3(-480.0, 32.0, 260.0),
		Vector3(-760.0, 28.0, 360.0),
		"12_scenic_vista_sunset.png",
		66.0
	)
	if atm != null and atm.has_method("apply_preset"):
		atm.call("apply_preset", 0, false)
		for _f in range(6):
			await process_frame

# ---------------------------------------------------------------------------
# Report Persistence
# ---------------------------------------------------------------------------

func _save_reports(all_passed: bool) -> void:
	var summary := {
		"all_passed": all_passed,
		"elapsed_sec": snappedf(float(Time.get_ticks_msec() - _start_msec) / 1000.0, 0.1),
		"checks_total": _checks.size(),
		"checks_failed": _checks.filter(func(r: Dictionary) -> bool: return not bool(r.get("pass", false))).size(),
		"shots_saved": _shots,
		"shot_errors": _shot_errors,
		"checks": _checks,
	}
	var json_str := JSON.stringify(summary, "\t")
	var txt_str := "\n".join(_logs) + "\n"
	for dir_path in [_out_dir, _mirror_dir]:
		var f_json := FileAccess.open(dir_path + "verify_world_upgrade_summary.json", FileAccess.WRITE)
		if f_json != null:
			f_json.store_string(json_str)
			f_json.close()
		var f_txt := FileAccess.open(dir_path + "verify_world_upgrade_report.txt", FileAccess.WRITE)
		if f_txt != null:
			f_txt.store_string(txt_str)
			f_txt.close()
