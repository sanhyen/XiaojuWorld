extends Node
## 沧溟古坊市《潮埠入夜》V6 定稿全量实机验收与试走取证探针
## 严格使用真实角色与默认 SpringArm3D 相机（仅在 12m 等距三联日景/标尺立面辅用同参数定距镜头）
## 覆盖：
##   1) 角色与默认相机标尺（baseline）
##   2) 首步三画面：①码头初见望潮酒楼、③灯坊出巷仰见主帆、⑤对岸步行观景点（黄昏+星夜）
##   3) 双回望：回望 A（酒楼二层认出登岸码头）+ 图④（二层回望放灯埠与天灯）+ 回望 B（海边回头找二层坐窗）
##   4) 酒楼真实实走：②门外2m初见戏台 -> 穿门绕 6 桌 24 席 -> 首层前席看《归舟》-> 登 2.0m 双跑楼梯 -> 二层侧席看戏 -> 二层临水廊望海
##   5) 昼/夜两段连续物理步行记录、日间去牌匾三店门面组（12m 等距同光照）、百戏场街口彩球视线、日/暮/夜同机位帧时与零报错

const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")
const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")

const OUT_DIR := "D:/xiaojuWorld/renewal/evidence/shots/v6_chaobu"
const REPORT_JSON := "D:/xiaojuWorld/renewal/evidence/shots/v6_chaobu/verify_bazaar_v6_result.json"

var layer: Node
var _ab: Node3D
var _player: CharacterBody3D
var _world: Node
var _spring_arm: SpringArm3D
var _spring_cam: Camera3D
var _aux_cam: Camera3D
var _stage: String = "full"

var _checks: Dictionary = {}
var _metrics: Dictionary = {}
var _shots: Array[String] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--v6-stage="):
			_stage = a.substr("--v6-stage=".length())
	call_deferred("_run")


func _run() -> void:
	var tree := get_tree()
	for _i in range(450):
		await tree.process_frame
		_ab = layer.get("ancient_bazaar") as Node3D if layer != null else null
		_player = layer.get("player") as CharacterBody3D if layer != null else null
		_world = layer.get("world") if layer != null else null
		if _ab != null and _player != null and _world != null and _ab.get("gameplay") != null:
			break
	await _wait_frames(18)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)

	if _ab == null or _player == null or _world == null:
		_checks["bootstrap_ready"] = false
		_finish()
		return
	_checks["bootstrap_ready"] = true

	if layer != null and layer.get("main") != null and layer.main.has_method("start_game"):
		await layer.main.call("start_game", false)
		await _wait_frames(14)

	if _ab.get("terrain") != null and _ab.terrain.has_method("clear_loaded_cells_now"):
		_ab.terrain.call("clear_loaded_cells_now", true)
	await _wait_frames(8)

	_locate_spring_arm()
	_aux_cam = Camera3D.new()
	_aux_cam.name = "V6AuxCam"
	_aux_cam.fov = 65.0
	_aux_cam.far = 3600.0
	add_child(_aux_cam)

	# Hide noisy HUD dock during architectural framing shots for crystal-clear evaluation
	_set_hud_hidden(true)
	await _wait_frames(4)

	# 1. Verify day zero glow & night <=4 lights per bucket
	await _verify_day_night_lighting_rules()

	# 2. First 3 core shots + Daytime Continuous Walk (Wharf -> Goods Street -> Cloth -> Baixi -> Tavern -> 2F -> Lookback A!)
	await _run_daytime_walk_and_tavern_journey()

	# 3. Nighttime Continuous Walk (Lantern Workshop -> Drying Yard -> 4m Alley -> View 3 -> 3 Sails -> Pier Release -> View 4 -> East Causeway -> View 5 Dusk/Night + Lookback B!)
	await _run_nighttime_walk_and_sail_views()

	# 4. Daytime 3-Shop Facade Triptych (12m distance, ALL signboards hidden!) + Baixi Street Sightline
	await _capture_daytime_triptych_and_baixi()

	# 5. Same-Camera Day / Dusk / Night Frame Time Benchmark
	await _capture_same_cam_day_dusk_night_benchmark()

	_verify_log_errors()
	_finish()


func _locate_spring_arm() -> void:
	if _player == null:
		return
	for ch in _player.find_children("*", "SpringArm3D", true, false):
		_spring_arm = ch as SpringArm3D
		for c2 in _spring_arm.get_children():
			if c2 is Camera3D:
				_spring_cam = c2 as Camera3D
				break
		break


func _use_default_cam() -> void:
	if is_instance_valid(_aux_cam):
		_aux_cam.current = false
	if is_instance_valid(_spring_cam):
		_spring_cam.current = true
	if _player != null:
		_player.set("enabled", true)
		_player.set("program_driven", false)
		_player.set("automated_motion", false)
		var fig: Variant = _player.get("figure")
		if fig is Node3D:
			(fig as Node3D).visible = true


func _set_hud_hidden(hide_hud: bool) -> void:
	if layer != null and layer.get("hud_dock") != null:
		var hd: Node = layer.hud_dock
		if hd.has_method("set_hud_hidden"):
			hd.call("set_hud_hidden", hide_hud)
		elif hd.get("_user_hidden") != null:
			hd.set("_user_hidden", hide_hud)


func _key_w(down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.pressed = down
	Input.parse_input_event(key)


func _place_player_look(pos: Vector3, look_target: Vector3, pitch_override: float = -999.0) -> void:
	_use_default_cam()
	if layer != null and layer.has_method("teleport"):
		layer.call("teleport", pos)
	else:
		_player.global_position = pos
		_player.velocity = Vector3.ZERO
	if layer != null and layer.get("safety") != null:
		layer.safety.call("on_post_travel", pos)
	if _world.has_method("prepare_region"):
		_world.call("prepare_region", (pos + look_target) * 0.5, 240.0)
	var d := look_target - pos
	var flat_d := Vector2(d.x, d.z).length()
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, maxf(0.1, flat_d)) if pitch_override < -100.0 else pitch_override
	_player.set("yaw", yaw)
	_player.set("pitch", clampf(pitch, -0.55, 0.55))


func _walk_waypoints(pts: Array[Vector3], max_steps_per_leg: int = 900, pitch_rad: float = -0.04) -> Dictionary:
	_use_default_cam()
	var start_ms := Time.get_ticks_msec()
	var p0 := pts[0]
	if layer != null and layer.has_method("teleport"):
		layer.call("teleport", p0)
	else:
		_player.global_position = p0
		_player.velocity = Vector3.ZERO
	if layer != null and layer.get("safety") != null:
		layer.safety.call("on_post_travel", p0)
	await _wait_frames(8)

	var min_y := 999.0
	var max_y := -999.0
	var dist_traveled := 0.0
	var prev_p := _player.global_position
	var reached_all := true
	var missed_legs: Array[int] = []

	_key_w(true)
	for wi in range(1, pts.size()):
		var tgt := pts[wi]
		var hit := false
		for _st in range(max_steps_per_leg):
			await get_tree().physics_frame
			var cur := _player.global_position
			dist_traveled += cur.distance_to(prev_p)
			prev_p = cur
			min_y = minf(min_y, cur.y)
			max_y = maxf(max_y, cur.y)
			var d_flat := Vector2(tgt.x - cur.x, tgt.z - cur.z).length()
			if d_flat < 1.25:
				hit = true
				break
			var dv := tgt - cur
			_player.set("yaw", atan2(-dv.x, -dv.z))
			_player.set("pitch", pitch_rad)
		if not hit:
			reached_all = false
			missed_legs.append(wi)
	_key_w(false)
	await _wait_frames(4)
	var active_c := get_viewport().get_camera_3d()
	return {
		"reached_all": reached_all,
		"missed_legs": missed_legs,
		"end": [_player.global_position.x, _player.global_position.y, _player.global_position.z],
		"min_y": snappedf(min_y, 0.01),
		"max_y": snappedf(max_y, 0.01),
		"dist_m": snappedf(dist_traveled, 0.2),
		"elapsed_sec": snappedf((Time.get_ticks_msec() - start_ms) / 1000.0, 0.2),
		"is_spring_cam": (is_instance_valid(_spring_cam) and active_c == _spring_cam),
	}


func _dismiss_any_pause_menu() -> void:
	if get_tree().paused:
		get_tree().paused = false
	if layer != null and layer.get("main") != null:
		var m: Node = layer.main
		if m.has_method("resume_game"):
			m.call("resume_game")
		for ch in m.find_children("*", "Control", true, false):
			var c := ch as Control
			if c != null and c.visible:
				var nm := str(c.name).to_lower()
				if nm.contains("pause") or nm.contains("esc"):
					c.visible = false
				else:
					for lb in c.find_children("*", "Label", true, false):
						if str((lb as Label).text).contains("歇一会儿"):
							c.visible = false
							break


func _snap(fname: String) -> float:
	_dismiss_any_pause_menu()
	await _wait_frames(6)
	var img := get_viewport().get_texture().get_image()
	var full_p := OUT_DIR + "/" + fname
	img.save_png(full_p)
	_shots.append(full_p)
	# Also compute black ratio
	var w := img.get_width()
	var h := img.get_height()
	var black := 0
	var total := 0
	for y in range(0, h, 8):
		for x in range(0, w, 8):
			var c := img.get_pixel(x, y)
			total += 1
			if c.r < 0.025 and c.g < 0.025 and c.b < 0.025:
				black += 1
	var br := float(black) / maxf(1.0, float(total))
	_metrics["black_" + fname] = snappedf(br, 0.0001)
	return br


func _verify_day_night_lighting_rules() -> void:
	_ab.call("qa_cycle_atmosphere", 0)
	await _wait_frames(8)
	var fest_day: Dictionary = _ab.get("festival").call("get_festival_status")
	var max_day_emit := 0.0
	for arr_m in [BazaarAssetKit._glow_window_mats, BazaarAssetKit._glow_lantern_mats, BazaarAssetKit._glow_red_mats]:
		for sm in arr_m:
			if sm != null:
				max_day_emit = maxf(max_day_emit, sm.emission_energy_multiplier)
	_metrics["day_active_lights"] = int(fest_day.get("active_lights", -1))
	_metrics["day_max_emission"] = max_day_emit
	_checks["daytime_zero_glow"] = (int(fest_day.get("active_lights", -1)) == 0 and max_day_emit <= 0.001)

	_ab.call("qa_cycle_atmosphere", 2)
	await _wait_frames(8)
	var fest_night: Dictionary = _ab.get("festival").call("get_festival_status")
	_metrics["night_active_lights"] = int(fest_night.get("active_lights", 0))
	_metrics["night_max_lights_per_bucket"] = int(fest_night.get("max_lights_per_bucket", 99))
	_checks["night_bucket_cap_le_4"] = (
		int(fest_night.get("active_lights", 0)) > 0
		and int(fest_night.get("max_lights_per_bucket", 99)) <= 4
	)


func _run_daytime_walk_and_tavern_journey() -> void:
	_ab.call("qa_cycle_atmosphere", 0)
	_ab.call("qa_clear_dismount_notice")
	await _wait_frames(8)

	# --- VIEW ①: 码头初见望潮酒楼 (Real character + default SpringArm3D camera, daytime!) ---
	_place_player_look(Vector3(-44.5, 1.82, 370.5), Vector3(-8.0, 9.2, 338.0), 0.14)
	await _wait_frames(12)
	await _snap("01_view1_wharf_first_sight_day.png")

	# --- DAY CONTINUOUS WALK SEGMENT 1: Wharf -> Harbor Cross-Alley -> Goods Street -> Cloth Shop -> Tavern Entrance ---
	var walk_day_street := await _walk_waypoints([
		Vector3(-44.0, 1.82, 366.0),
		Vector3(-42.0, 1.82, 342.0),
		Vector3(-42.0, 1.82, 321.5),  # Clear of Fish Market BZ_003 & Wharf Low Shed BZ_004!
		Vector3(-15.5, 1.82, 321.5),
		Vector3(-15.5, 1.82, 288.0),  # Pass Cloud-Brocade Cloth Shop & Baixi opening!
		Vector3(-15.5, 1.82, 321.5),
		Vector3(-8.0,  1.82, 323.5),  # Stop ~2.5m outside Tavern 3-bay North entrance!
	], 1100, -0.03)
	_metrics["walk_day_street"] = walk_day_street

	# --- VIEW ②: 入门初见戏台 (2m outside Tavern entrance, operating, dusk/warm interior!) ---
	_ab.call("qa_cycle_atmosphere", 1)  # Warm operating tavern lighting
	await _wait_frames(10)
	_place_player_look(Vector3(-8.0, 1.82, 323.6), Vector3(-8.0, 3.0, 344.5), -0.02)
	await _wait_frames(10)
	await _snap("02_view2_tavern_entrance_operating.png")

	# --- REAL WALK INSIDE WANGCHAO TAVERN: Enter doorway -> wind past 6 full tables -> climb East switchback stair to 2F -> walk to 2F Waterfront Gallery! ---
	var walk_tavern_1f_to_2f := await _walk_waypoints([
		Vector3(-8.0,  1.95, 324.5),  # Through 3.2m x 3.4m North doorway
		Vector3(-8.0,  1.95, 329.5),  # Welcome zone
		Vector3(-5.2,  1.95, 333.2),  # Wind cleanly between center & east dining tables!
		Vector3(-5.2,  1.95, 338.2),  # Reach front row (3.8m from stage)
		Vector3(0.4,   1.95, 338.2),  # Skirt outer east aisle
		Vector3(0.4,   1.95, 331.8),  # Clear outer east aisle north to stair entry
		Vector3(2.4,   1.95, 330.5),  # Enter East wing switchback stair bottom (Local X=-10.4 -> World X=+2.4, Local Z=+7.5 -> World Z=330.5)
		Vector3(2.4,   4.25, 336.4),  # Climb Flight 1 to mid landing (World Z=336.4..338.2)
		Vector3(4.8,   4.25, 337.4),  # Turn on 2.4x2.4m mid landing (Local X=-12.8 -> World X=+4.8)
		Vector3(4.8,   6.60, 329.6),  # Step cleanly off Flight 2 onto 2F North bridge (Z=329.6 -> Local Z=+8.4!)
		Vector3(-0.1,  6.60, 329.6),  # Turn onto 2F East side viewing gallery!
		Vector3(-0.1,  6.60, 339.5),  # Pass 2F side opera seats!
		Vector3(-0.1,  6.60, 349.5),  # Walk straight through open 2.4m East passage onto 2F South Waterfront Gallery!
	], 850, -0.05)
	_metrics["walk_tavern_1f_to_2f"] = walk_tavern_1f_to_2f
	var end_y_2f := float((walk_tavern_1f_to_2f["end"] as Array)[1])
	_checks["tavern_walk_through_tables_and_climb_2f_ok"] = (
		bool(walk_day_street["reached_all"])
		and bool(walk_tavern_1f_to_2f["reached_all"])
		and end_y_2f >= 6.0
		and bool(walk_tavern_1f_to_2f["is_spring_cam"])
	)

	# Capture 1F Front-Row Opera Seat View (wide 3.2m clear aisle at X=-5.3, unobstructed view of actor+oar+flanking seated guests!)
	_place_player_look(Vector3(-5.3, 1.95, 339.8), Vector3(-6.6, 2.75, 344.5), 0.04)
	await _wait_frames(10)
	await _snap("02b_tavern_1f_front_opera_view.png")

	# Capture 2F Atrium Balcony Opera View (standing on 2F North-East atrium rail looking down at stage across tall 11.5m hall!)
	_place_player_look(Vector3(-2.6, 6.60, 330.6), Vector3(-8.0, 2.55, 344.5), -0.20)
	await _wait_frames(10)
	await _snap("02c_tavern_2f_side_opera_view.png")

	# --- LOOKBACK A: Standing on Wangchao Tavern 2F Waterfront Gallery -> Recognizing the Landing Wharf! (Daytime!) ---
	_ab.call("qa_cycle_atmosphere", 0)
	await _wait_frames(10)
	_place_player_look(Vector3(-13.2, 6.62, 350.6), Vector3(-43.5, 1.75, 368.5), -0.14)
	await _wait_frames(10)
	await _snap("04a_lookback_a_tavern_2f_to_wharf_day.png")


func _run_nighttime_walk_and_sail_views() -> void:
	# Switch to Night Lantern Fair (preset 2)
	_ab.call("qa_cycle_atmosphere", 2)
	_ab.call("qa_toggle_hand_lantern", true)
	await _wait_frames(12)

	# --- NIGHT CONTINUOUS WALK: Inside Lantern Workshop -> Drying Yard -> 4m Lantern Alley -> View 3 -> 3 Sail Pairs -> Pier Release -> East Causeway -> Opposite Shore Lower Terrace! ---
	var walk_alley := await _walk_waypoints([
		Vector3(22.0, 1.82, 323.0),  # Inside Liuguang Lantern Workshop
		Vector3(22.0, 1.82, 334.0),  # Through Drying Courtyard (晒灯院)
		Vector3(16.2, 1.82, 340.5),  # Enter 4.0m narrowed Lantern Alley
		Vector3(16.2, 1.82, 348.5),  # Exit narrowed throat
		Vector3(18.8, 1.82, 353.8),  # View ③ Alley Exit solidly on DECK_SAIL_PIER (X >= 17.5)!
	], 700, 0.04)
	_metrics["walk_night_alley"] = walk_alley

	# --- VIEW ③: 出巷仰见主帆 (Real character + default SpringArm3D camera, firmly past west lip of DECK_SAIL_PIER!) ---
	_place_player_look(Vector3(22.2, 1.82, 353.8), Vector3(34.5, 7.6, 354.5), 0.16)
	await _wait_frames(12)
	await _snap("03_view3_alley_exit_main_sail_night.png")

	# Walk physically UNDER all 3 Sail Pairs -> Lantern-Release Pier!
	var walk_sails := await _walk_waypoints([
		Vector3(22.2, 1.82, 353.8),
		Vector3(28.0, 1.82, 354.0),  # Under Pair 1 -> Pair 2 Main Sail
		Vector3(44.0, 1.82, 354.0),  # Under Pair 3 Return Sails
		Vector3(50.0, 1.82, 355.5),  # Arrive at Lantern-Release Pier (放灯埠)!
	], 700, 0.08)
	_metrics["walk_night_sails"] = walk_sails

	# Trigger synchronized 15-second Pier & Sail + 10 Kongming Lantern Show!
	_ab.call("qa_trigger_pier_show")
	await get_tree().create_timer(9.5).timeout
	await _wait_frames(6)

	# --- VIEW ④: 二层回望埠头 (Standing at open East end of Tavern 2F Waterfront Gallery, completely clear of balcony NPCs & corner posts!) ---
	_place_player_look(Vector3(1.2, 6.62, 351.2), Vector3(38.0, 7.8, 360.5), 0.04)
	await _wait_frames(10)
	await _snap("04_view4_tavern_2f_lookback_pier_night.png")

	# Continue NIGHT WALK from Pier -> East Causeway -> South Quay -> Down Ramp onto 8.9m-deep Lower Waterfront Terrace (Y=+0.35m)!
	var walk_opp := await _walk_waypoints([
		Vector3(50.5, 1.82, 355.5),
		Vector3(60.8, 1.82, 355.5),
		Vector3(60.8, 1.82, 396.0),
		Vector3(25.0, 1.82, 396.0),  # Top of smooth stone ramp down to waterfront terrace
		Vector3(25.0, 0.42, 386.5),  # Down onto 8.9m-deep Lower Opposite-Shore Waterfront Terrace (Y = +0.35m)!
		Vector3(16.8, 0.42, 384.8),  # Arrive at View ⑤ waterfront edge (SpringArm stays cleanly at Z~390.7 inside terrace!)
	], 950, -0.02)
	_metrics["walk_night_opposite_shore"] = walk_opp
	_checks["night_full_route_reachable"] = (
		bool(walk_alley["reached_all"])
		and bool(walk_sails["reached_all"])
		and bool(walk_opp["reached_all"])
		and float(walk_sails["min_y"]) >= 1.2
		and float(walk_opp["min_y"]) >= 0.0
	)

	# --- VIEW ⑤ (DUSK 《潮埠入夜》 Hero Twilight & NIGHT): Opposite-Shore Lower Waterfront Terrace Panorama! ---
	_ab.call("qa_cycle_atmosphere", 1)  # Dusk (黄昏初灯 - 《潮埠入夜》首选时段!)
	_ab.call("qa_trigger_pier_show")
	await get_tree().create_timer(9.5).timeout
	_place_player_look(Vector3(16.8, 0.42, 384.8), Vector3(11.0, 4.8, 350.0), 0.02)
	await _wait_frames(10)
	await _snap("05_view5_opposite_shore_dusk.png")

	# Also capture Pure Night View ⑤ from the exact same spot!
	_ab.call("qa_cycle_atmosphere", 2)
	await _wait_frames(10)
	await _snap("05b_view5_opposite_shore_night.png")

	# --- LOOKBACK B: Standing at Opposite-Shore Waterfront Terrace -> Looking back to spot Tavern's 2F Window! ---
	_ab.call("qa_cycle_atmosphere", 1)
	await _wait_frames(8)
	_place_player_look(Vector3(12.8, 0.42, 385.2), Vector3(-8.0, 6.8, 350.0), 0.04)
	await _wait_frames(10)
	await _snap("05c_lookback_b_tavern_window_from_shore.png")

	_ab.call("qa_toggle_hand_lantern", false)


func _capture_daytime_triptych_and_baixi() -> void:
	# Daytime Three-Shop Facade Triptych: SAME character, SAME FOV (58 deg), SAME lighting (Day preset 0),
	# SAME distance (12.0m), ALL signboards temporarily hidden!
	_ab.call("qa_cycle_atmosphere", 0)
	_ab.call("qa_set_signboards_visible", false)
	await _wait_frames(10)
	_aux_cam.fov = 58.0

	# 1) Wangchao Tavern (North 3-bay entrance @ Z=326 -> camera 12m away at Z=314)
	_player.global_position = Vector3(-11.2, 1.82, 324.2)
	_aux_cam.global_position = Vector3(-8.0, 4.2, 314.0)
	_aux_cam.look_at(Vector3(-8.0, 4.6, 326.0), Vector3.UP)
	_aux_cam.current = true
	await _wait_frames(8)
	await _snap("06a_triptych_tavern_day_nosign.png")

	# 2) Yunjin Cloth Shop (East facade @ X=-21.5, Z=288 -> camera 12m away at X=-9.5)
	_player.global_position = Vector3(-19.5, 1.82, 286.0)
	_aux_cam.global_position = Vector3(-9.5, 3.6, 289.5)
	_aux_cam.look_at(Vector3(-21.5, 3.4, 289.5), Vector3.UP)
	await _wait_frames(8)
	await _snap("06b_triptych_cloth_day_nosign.png")

	# 3) Liuguang Lantern Workshop (North facade @ Z=316, X=22 -> camera 12m away at Z=304)
	_player.global_position = Vector3(19.2, 1.82, 314.2)
	_aux_cam.global_position = Vector3(22.0, 3.6, 304.0)
	_aux_cam.look_at(Vector3(22.0, 3.6, 316.0), Vector3.UP)
	await _wait_frames(8)
	await _snap("06c_triptych_lantern_day_nosign.png")

	# 3b) Lantern Workshop Drying Courtyard close-up (showing giant half-pasted sail frame!)
	_aux_cam.global_position = Vector3(16.8, 3.4, 330.5)
	_aux_cam.look_at(Vector3(22.3, 4.0, 335.5), Vector3.UP)
	await _wait_frames(8)
	await _snap("06d_lantern_drying_yard_day.png")

	# Restore signboards
	_ab.call("qa_set_signboards_visible", true)

	# 4) Baixi Square seen from Goods Street (real character + default camera in clear street centerline, seeing 3 colored juggling balls over 2.8m eaves!)
	_place_player_look(Vector3(-12.8, 1.82, 285.2), Vector3(3.6, 4.4, 294.0), 0.08)
	await _wait_frames(12)
	await _snap("07_baixi_street_balls_day.png")


func _capture_same_cam_day_dusk_night_benchmark() -> void:
	# Fixed Opposite-Shore Waterfront Terrace camera comparing Day / Dusk / Night frame times & sail silhouettes
	_aux_cam.fov = 65.0
	_aux_cam.global_position = Vector3(16.8, 1.85, 384.2)
	_aux_cam.look_at(Vector3(11.0, 5.2, 350.0), Vector3.UP)
	_aux_cam.current = true

	var presets := [[0, "day"], [1, "dusk"], [2, "night"]]
	var ft_map := {}
	for pr in presets:
		var idx := int(pr[0])
		var tag := str(pr[1])
		_ab.call("qa_cycle_atmosphere", idx)
		await _wait_frames(12)
		var t0 := Time.get_ticks_usec()
		for _f in range(30):
			await get_tree().process_frame
		var avg_ms := float(Time.get_ticks_usec() - t0) / 30000.0
		ft_map[tag + "_avg_frame_ms"] = snappedf(avg_ms, 0.02)
		await _snap("08_samecam_" + tag + ".png")
	_metrics["same_cam_frame_times"] = ft_map
	_checks["frame_budget_under_62ms"] = (
		float(ft_map["day_avg_frame_ms"]) < 62.0
		and float(ft_map["dusk_avg_frame_ms"]) < 62.0
		and float(ft_map["night_avg_frame_ms"]) < 62.0
	)


func _verify_log_errors() -> void:
	var log_p := OS.get_user_data_dir() + "/logs/godot.log"
	var errs: Array[String] = []
	if FileAccess.file_exists(log_p):
		var txt := FileAccess.get_file_as_string(log_p)
		for line in txt.split("\n"):
			if line.contains("SCRIPT ERROR") or line.contains("Parse Error") or line.contains("Cannot call method"):
				errs.append(line.strip_edges())
	_metrics["log_error_count"] = errs.size()
	_metrics["log_errors"] = errs
	_checks["zero_script_errors"] = errs.is_empty()


func _finish() -> void:
	var all_pass := true
	for k in _checks.keys():
		if not bool(_checks[k]):
			all_pass = false
	var rep := {
		"all_pass": all_pass,
		"checks": _checks,
		"metrics": _metrics,
		"shots": _shots,
	}
	var f := FileAccess.open(REPORT_JSON, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(rep, "\t"))
		f.close()
	print("V6_FULL_VERIFY_DONE all_pass=%s checks=%s" % [str(all_pass), JSON.stringify(_checks)])
	get_tree().quit(0 if all_pass else 1)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame
