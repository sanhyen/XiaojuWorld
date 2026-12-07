extends Node
## V5 沧溟上元海滨古坊市（中南海湾 40,320m² · 陆60%海40%）全自动验收与默认视角实走取证探针
## 重点核验：
##   1) 陆海面积核算（40,320m² · 自然陆地 60.0% / 海域 40.0%）、周边设施净距与西南戏水池还原；
##   2) 119 栋古建、75 处摊位、8 座百宝匣展台、四类动作摊贩（蒸笼/糖画/汤圆/花灯）、8 人鱼灯穿巷巡游；
##   3) 昼夜彻底分离：晴昼灯窗自发光=0.0且动态点光=0，入夜每桶 <= 4 盏；
##   4) 必须启用玩家默认第三人称 SpringArm3D 相机在物理前进下实拍东西双街昼夜实走画面 + 实船回望灯市画面 + 细节近景 + 俯瞰；
##   5) 四大玩法闭环、旧存档玩家坐标迁移（保留藏珍）、零现代词泄漏、无黑屏与零日志脚本报错。

const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")
const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")

const SHOT_DIR := "D:/xiaojuWorld/renewal/evidence/shots/v5_bazaar"
const REPORT_PATH := "D:/xiaojuWorld/renewal/evidence/shots/v5_bazaar/verify_bazaar_v5_result.json"

var layer: Node
var _ab: Node3D
var _player: CharacterBody3D
var _world: Node
var _cam_override: Camera3D
var _spring_arm: Node3D
var _spring_cam: Camera3D
var _orig_cam_yaw: float = 0.0

var _checks: Dictionary = {}
var _metrics: Dictionary = {}
var _shots: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var tree := get_tree()
	for _i in range(420):
		await tree.process_frame
		_ab = layer.get("ancient_bazaar") as Node3D if layer != null else null
		_player = layer.get("player") as CharacterBody3D if layer != null else null
		_world = layer.get("world") if layer != null else null
		if _ab != null and _player != null and _world != null and _ab.get("gameplay") != null:
			break
	await _wait_frames(18)

	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	if _ab == null or _player == null or _world == null:
		_checks["bootstrap_ready"] = false
		_finish()
		return
	_checks["bootstrap_ready"] = true

	if layer != null and layer.get("main") != null and layer.main.has_method("start_game"):
		await layer.main.call("start_game", false)
		await _wait_frames(12)

	if _ab.get("terrain") != null and _ab.terrain.has_method("clear_loaded_cells_now"):
		_ab.terrain.call("clear_loaded_cells_now", true)
	await _wait_frames(8)

	_locate_spring_arm()
	_cam_override = Camera3D.new()
	_cam_override.name = "VerifyV5AuxCam"
	_cam_override.fov = 64.0
	_cam_override.far = 3800.0
	add_child(_cam_override)

	_verify_layout_audit_and_clearances()
	_verify_sw_bay_restored()
	_verify_summary_and_zero_day_glow()
	await _verify_vendors_and_fish_parade()
	await _capture_default_player_street_walks()
	await _verify_cross_alley_and_upstairs_climb()
	await _capture_boat_lookback_day_and_night()
	await _capture_details_and_overview()
	await _verify_gameplay_loops_legacy_migration_and_purity()
	await _sample_steady_frame_ms()
	_verify_log_errors()
	_finish()


func _locate_spring_arm() -> void:
	if _player == null:
		return
	for ch in _player.find_children("*", "SpringArm3D", true, false):
		_spring_arm = ch as Node3D
		for c2 in _spring_arm.get_children():
			if c2 is Camera3D:
				_spring_cam = c2 as Camera3D
				break
		break


func _use_player_default_camera() -> void:
	if is_instance_valid(_cam_override):
		_cam_override.current = false
	if is_instance_valid(_spring_cam):
		_spring_cam.current = true
	if _player != null:
		_player.set("enabled", true)
		_player.set("program_driven", false)
		_player.set("automated_motion", false)
		var fig: Variant = _player.get("figure")
		if fig is Node3D:
			(fig as Node3D).visible = true


func _key_w(down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.pressed = down
	Input.parse_input_event(key)


func _verify_layout_audit_and_clearances() -> void:
	var audit := LayoutV4.get_area_audit()
	var clr := LayoutV4.get_clearances()
	_metrics["area_audit"] = audit
	_metrics["clearances"] = clr

	var tot := float(audit.get("total_m2", 0.0))
	var lp := float(audit.get("land_pct", 0.0))
	var sp := float(audit.get("sea_pct", 0.0))
	_checks["area_40320_land60_sea40"] = (
		absf(tot - 40320.08) <= 2.0
		and absf(lp - 60.0) <= 0.1
		and absf(sp - 40.0) <= 0.1
	)
	_checks["clearances_all_safe"] = (
		float(clr.get("boardwalk_west_arc", 0.0)) >= 7.0
		and float(clr.get("boardwalk_sunshine_forest", 0.0)) >= 6.0
		and float(clr.get("dock_sunshine_pier", 0.0)) >= 9.5
		and float(clr.get("boat_COAST_3", 0.0)) >= 7.5
		and float(clr.get("building_B11_SE", 0.0)) >= 10.0
		and float(clr.get("building_H11_E", 0.0)) >= 10.0
		and float(clr.get("building_H05_W", 0.0)) >= 9.5
	)


func _verify_sw_bay_restored() -> void:
	var sw_y := float(_world.call("height_at", -335.0, 685.0)) if _world.has_method("height_at") else 0.0
	var legacy_bldg_hit := false
	for b_var in LayoutV4.get_buildings():
		var b := b_var as Dictionary
		var bx := float(b["x"]); var bz := float(b["z"])
		if bx >= -480.0 and bx <= -180.0 and bz >= 540.0 and bz <= 820.0:
			legacy_bldg_hit = true
			break
	_metrics["sw_bay_floor_y"] = sw_y
	_checks["sw_play_pool_restored"] = (sw_y < -1.0 and not legacy_bldg_hit)


func _verify_summary_and_zero_day_glow() -> void:
	var sum: Dictionary = _ab.call("qa_get_summary")
	_metrics["summary"] = sum
	_checks["buildings_119_stalls_75_keepsakes_8"] = (
		int(sum.get("shop_count", 0)) == 119
		and int(sum.get("stall_count", 0)) == 75
		and int(sum.get("keepsake_pedestals", 0)) == 8
	)

	# 1) 晴昼模式下：所有动态灯光与窗纸/灯笼自发光必须严格为 0.0
	_ab.call("qa_cycle_atmosphere", 0)
	await _wait_frames(8)
	var fest_day: Dictionary = _ab.get("festival").call("get_festival_status")
	var max_day_emit := 0.0
	for arr_m in [BazaarAssetKit._glow_window_mats, BazaarAssetKit._glow_lantern_mats, BazaarAssetKit._glow_red_mats]:
		for sm in arr_m:
			if sm != null:
				max_day_emit = maxf(max_day_emit, sm.emission_energy_multiplier)
	_metrics["day_active_lights"] = int(fest_day.get("active_lights", -1))
	_metrics["day_max_paper_emission"] = max_day_emit
	_checks["daytime_zero_glow"] = (int(fest_day.get("active_lights", -1)) == 0 and max_day_emit <= 0.001)

	# 2) 入夜模式下：每桶点光严格 <= 4 且灯窗亮起
	_ab.call("qa_cycle_atmosphere", 2)
	await _wait_frames(8)
	var fest_night: Dictionary = _ab.get("festival").call("get_festival_status")
	var min_night_emit := 999.0
	for arr_m in [BazaarAssetKit._glow_lantern_mats, BazaarAssetKit._glow_red_mats]:
		for sm in arr_m:
			if sm != null:
				min_night_emit = minf(min_night_emit, sm.emission_energy_multiplier)
	_metrics["night_active_lights"] = int(fest_night.get("active_lights", 0))
	_metrics["night_max_lights_per_bucket"] = int(fest_night.get("max_lights_per_bucket", 99))
	_metrics["night_min_lantern_emission"] = min_night_emit
	_checks["night_bucket_cap_under_4"] = (
		int(fest_night.get("active_lights", 0)) > 0
		and int(fest_night.get("max_lights_per_bucket", 99)) <= 4
		and min_night_emit >= 0.8
	)
	_ab.call("qa_cycle_atmosphere", 0)
	await _wait_frames(4)


func _verify_vendors_and_fish_parade() -> void:
	var fest := _ab.get("festival") as Node3D
	var st0: Dictionary = fest.call("get_festival_status")
	var av: Dictionary = st0.get("animated_vendor_counts", {})
	var p0: Array = st0.get("parade_positions", [])
	var s0 := float(st0.get("parade_s", 0.0))

	await get_tree().create_timer(1.8).timeout
	await _wait_frames(6)

	var st1: Dictionary = fest.call("get_festival_status")
	var p1: Array = st1.get("parade_positions", [])
	var s1 := float(st1.get("parade_s", 0.0))
	var moved := 0.0
	if not p0.is_empty() and not p1.is_empty():
		moved = (p0[0] as Vector3).distance_to(p1[0] as Vector3)
	_metrics["vendor_counts"] = av
	_metrics["parade_count"] = int(st1.get("parade_count", 0))
	_metrics["parade_moved_m"] = moved
	_checks["animated_vendors_all_4_types"] = (
		int(av.get("steamer", 0)) >= 4
		and int(av.get("sugar", 0)) >= 4
		and int(av.get("yuanxiao", 0)) >= 4
		and int(av.get("lantern", 0)) >= 4
	)
	_checks["fish_parade_moves_across_alley"] = (
		int(st1.get("parade_count", 0)) == 8
		and absf(s1 - s0) > 0.5
		and moved > 1.0
	)


func _walk_street_and_capture_default_cam(
	waypoints: Array[Vector3],
	preset: int,
	snap_at_progress: float,
	shot_filename: String,
	pitch_rad: float = -0.04
) -> Dictionary:
	_ab.call("qa_cycle_atmosphere", preset)
	if preset == 2:
		_ab.get("festival").call("trigger_festival_celebration", 20.0)
	_ab.call("qa_clear_dismount_notice")
	_use_player_default_camera()

	var from_p := waypoints[0]
	if layer != null and layer.has_method("teleport"):
		layer.call("teleport", from_p)
	else:
		_player.global_position = from_p
		_player.velocity = Vector3.ZERO
	if layer != null and layer.get("safety") != null:
		layer.safety.call("on_post_travel", from_p)
	if _world.has_method("prepare_region"):
		_world.call("prepare_region", from_p + Vector3(0.0, 0.0, 45.0), 220.0)

	_use_player_default_camera()
	var dir0 := waypoints[1] - from_p
	dir0.y = 0.0
	_player.set("yaw", atan2(-dir0.x, -dir0.z))
	_player.set("pitch", pitch_rad)
	await _wait_frames(12)

	var min_y := 999.0
	var wp_idx := 1
	var cur_target := waypoints[wp_idx]
	var total_z := maxf(1.0, absf(waypoints[waypoints.size() - 1].z - from_p.z))
	var snapped := false
	var black_ratio := 1.0
	var used_cam := ""

	_key_w(true)
	for _step in range(2200):
		await get_tree().physics_frame
		var cur := _player.global_position
		min_y = minf(min_y, cur.y)
		var prog := clampf(absf(cur.z - from_p.z) / total_z, 0.0, 1.0)
		if not snapped and prog >= snap_at_progress:
			snapped = true
			if _world.has_method("prepare_region"):
				_world.call("prepare_region", cur + dir0.normalized() * 55.0, 220.0)
			await _wait_frames(4)
			var active_c := get_viewport().get_camera_3d()
			used_cam = active_c.name if active_c != null else "null"
			black_ratio = await _snap_and_check_black(shot_filename)
		var d_flat := Vector2(cur.x - cur_target.x, cur.z - cur_target.z).length()
		if wp_idx < waypoints.size() - 1 and d_flat < 4.5:
			wp_idx += 1
			cur_target = waypoints[wp_idx]
		elif wp_idx == waypoints.size() - 1 and d_flat < 3.0:
			break
		var cur_d := cur_target - cur
		cur_d.y = 0.0
		if cur_d.length_squared() > 0.25:
			_player.set("yaw", atan2(-cur_d.x, -cur_d.z))
			_player.set("pitch", pitch_rad)
	_key_w(false)
	await _wait_frames(4)
	if not snapped:
		var active_c := get_viewport().get_camera_3d()
		used_cam = active_c.name if active_c != null else "null"
		black_ratio = await _snap_and_check_black(shot_filename)

	return {
		"end": _player.global_position,
		"min_y": min_y,
		"black_ratio": black_ratio,
		"camera_used": used_cam,
		"is_spring_cam": (is_instance_valid(_spring_cam) and used_cam == _spring_cam.name),
	}


func _capture_default_player_street_walks() -> void:
	# 必须启用玩家默认第三人称 SpringArm3D 相机在真实按 KEY_W 走动时抓取西街、东街昼夜实走图
	var west_day := await _walk_street_and_capture_default_cam(
		[Vector3(LayoutV4.WEST_ST_X, 2.85, 174.0), Vector3(LayoutV4.WEST_ST_X, 1.85, 290.0)],
		0, 0.58, "01_west_street_day_walk.png", -0.04
	)
	var west_night := await _walk_street_and_capture_default_cam(
		[Vector3(LayoutV4.WEST_ST_X, 1.85, 314.0), Vector3(LayoutV4.WEST_ST_X, 1.85, 404.0)],
		2, 0.28, "02_west_street_night_walk.png", -0.04
	)
	var east_day := await _walk_street_and_capture_default_cam(
		[Vector3(LayoutV4.EAST_ST_X, 2.85, 174.0), Vector3(LayoutV4.EAST_ST_X, 1.85, 290.0)],
		0, 0.58, "03_east_street_day_walk.png", -0.04
	)
	var east_night := await _walk_street_and_capture_default_cam(
		[Vector3(LayoutV4.EAST_ST_X, 1.85, 314.0), Vector3(LayoutV4.EAST_ST_X, 1.85, 404.0)],
		2, 0.24, "04_east_street_night_walk.png", -0.04
	)
	_metrics["walk_west_day"] = west_day
	_metrics["walk_west_night"] = west_night
	_metrics["walk_east_day"] = east_day
	_metrics["walk_east_night"] = east_night

	_checks["walk_west_st_land_to_sea_ok"] = (
		(west_day["end"] as Vector3).z >= 282.0
		and (west_night["end"] as Vector3).z >= 394.0
		and float(west_day["min_y"]) >= 1.2
		and float(west_night["min_y"]) >= 1.2
	)
	_checks["walk_east_st_land_to_sea_ok"] = (
		(east_day["end"] as Vector3).z >= 282.0
		and (east_night["end"] as Vector3).z >= 394.0
		and float(east_day["min_y"]) >= 1.2
		and float(east_night["min_y"]) >= 1.2
	)
	_checks["default_spring_arm_camera_used"] = (
		bool(west_day["is_spring_cam"])
		and bool(west_night["is_spring_cam"])
		and bool(east_day["is_spring_cam"])
		and bool(east_night["is_spring_cam"])
	)
	_ab.call("qa_cycle_atmosphere", 0)


func _verify_cross_alley_and_upstairs_climb() -> void:
	# 1) 步行穿过横巷四 CA_4 (西街->东街)
	var ca4 := await _walk_street_and_capture_default_cam(
		[Vector3(LayoutV4.WEST_ST_X, 1.85, 330.0), Vector3(LayoutV4.EAST_ST_X, 1.85, 330.0)],
		0, 0.99, "00_temp_skip_discard.png", -0.04
	)
	# 移除临时不交付占位图
	DirAccess.remove_absolute(SHOT_DIR + "/00_temp_skip_discard.png")
	_shots.erase(SHOT_DIR + "/00_temp_skip_discard.png")
	_metrics["walk_ca4"] = ca4
	_checks["walk_cross_alley_4_ok"] = ((ca4["end"] as Vector3).x >= LayoutV4.EAST_ST_X - 4.0 and float(ca4["min_y"]) >= 1.2)

	# 2) 松风临街茶楼 2F 挑廊 & 三层望潮酒楼 2F/3F 可站立踏板
	var tea := LayoutV4.find_building_by_role("tea_house_2f")
	var tea_ok := false
	if not tea.is_empty():
		var bal_2f := LayoutV4.building_xf(tea, Vector3(0.0, 3.65, float(tea["depth"]) * 0.5 + 0.45)).origin
		layer.call("teleport", bal_2f)
		await _wait_frames(12)
		tea_ok = (_player.global_position.y >= 4.8)
	_checks["tea_house_2f_walkable"] = tea_ok

	var tav := LayoutV4.find_building_by_role("tavern_3f_corner")
	var tav_ok := false
	if not tav.is_empty():
		var f3_pt := LayoutV4.building_xf(tav, Vector3(0.0, 6.90, 3.2)).origin
		layer.call("teleport", f3_pt)
		await _wait_frames(12)
		tav_ok = (_player.global_position.y >= 8.0)
	_checks["tavern_3f_walkable"] = tav_ok


func _capture_boat_lookback_day_and_night() -> void:
	var rc := layer.get("river_cruise") as Node3D
	if rc == null:
		_checks["boat_lookback_ok"] = false
		return
	var dk_w: Dictionary = rc.call("_dock_by_id", "bazaar_north_gate")
	var dk_e: Dictionary = rc.call("_dock_by_id", "bazaar_south_port")
	var boarded := bool(rc.call("board_dock", "bazaar_south_port"))
	await _wait_frames(6)
	var aboat: Dictionary = rc.get("active_boat") as Dictionary
	var bnode: Node3D = aboat.get("node") as Node3D if not aboat.is_empty() else null
	if not boarded or bnode == null:
		_checks["boat_lookback_ok"] = false
		return

	# 把实船稳停在坊市南面、跨海连桥 (Z=486) 以北的开阔海面上 (14, -2.32, 464)，船首朝北迎向整座灯市！
	bnode.global_position = Vector3(14.0, -2.32, 464.0)
	rc.set("_yaw", 0.0)
	rc.set("_speed", 0.0)
	rc.set("_pitch", 0.0)
	rc.set("_recentering", false)
	rc.set("freeze_motion", true)
	rc.set("_cam_yaw", 0.0)
	rc.set("_cam_pitch", -0.10)
	rc.set("_cam_dist", 6.6)
	rc.call("set_first_person", false)
	rc.call("_update_cruise_camera", bnode)
	var ccam := rc.call("get_camera") as Camera3D
	if ccam != null:
		ccam.fov = 74.0
		ccam.current = true
	if _world.has_method("prepare_region"):
		_world.call("prepare_region", Vector3(14.0, 4.0, 330.0), 340.0)

	# 1) 船望整座上元灯市（夜间）
	_ab.call("qa_cycle_atmosphere", 2)
	_ab.get("festival").call("trigger_festival_celebration", 22.0)
	await _wait_frames(14)
	rc.set("_cam_yaw", 0.0)
	rc.set("_cam_pitch", -0.10)
	rc.call("_update_cruise_camera", bnode)
	var br_n := await _snap_and_check_black("05_boat_lookback_night.png")

	# 2) 船望古代海港市镇（白天）
	_ab.call("qa_cycle_atmosphere", 0)
	await _wait_frames(12)
	rc.set("_cam_yaw", 0.0)
	rc.set("_cam_pitch", -0.10)
	rc.call("_update_cruise_camera", bnode)
	var br_d := await _snap_and_check_black("06_boat_lookback_day.png")

	# 靠岸下船复位玩家相机
	rc.set("freeze_motion", false)
	if ccam != null:
		ccam.fov = 62.0
	rc.call("disembark", true)
	await _wait_frames(6)
	_use_player_default_camera()

	_checks["boat_lookback_ok"] = (not dk_w.is_empty() and not dk_e.is_empty() and br_n <= 0.25 and br_d <= 0.25)


func _snap_aux_at(fname: String, preset: int, cam_pos: Vector3, look_pt: Vector3, fov_deg: float = 64.0) -> float:
	_ab.call("qa_cycle_atmosphere", preset)
	if preset == 2:
		_ab.get("festival").call("trigger_festival_celebration", 18.0)
	_cam_override.fov = fov_deg
	_cam_override.global_position = cam_pos
	_cam_override.look_at(look_pt, Vector3.UP)
	_cam_override.current = true
	if _world.has_method("prepare_region"):
		_world.call("prepare_region", look_pt, 240.0)
	await _wait_frames(12)
	return await _snap_and_check_black(fname)


func _capture_details_and_overview() -> void:
	if layer != null and layer.has_method("teleport"):
		layer.call("teleport", Vector3(13.5, 2.85, 180.0))
	await _wait_frames(4)
	# 7) 建筑细节特写（青瓦瓦垄、瓦当滴水、檐下椽头、木梁石础、格扇门窗、二楼挑廊、祥云木雕）
	await _snap_aux_at(
		"07_arch_details_closeup_day.png",
		0,
		Vector3(41.2, 4.1, 318.2),
		Vector3(50.2, 4.4, 310.0),
		52.0
	)
	# 8a) 陆街青石板与檐下滴水沟
	await _snap_aux_at(
		"08a_land_bluestone_gutter_day.png",
		0,
		Vector3(-11.8, 3.6, 236.0),
		Vector3(-19.5, 1.85, 248.0),
		54.0
	)
	# 8b) 海街木板、石墩与入水木桩及西海埠卸货船
	await _snap_aux_at(
		"08b_sea_pilings_unloading_day.png",
		0,
		Vector3(-64.5, 1.1, 392.0),
		Vector3(-42.0, -0.4, 368.0),
		58.0
	)
	# 9) 鱼灯巡游队伍穿行横巷四 CA_4 夜景实拍（精确锁定巨型鱼灯领队位置）
	var fest := _ab.get("festival") as Node3D
	fest.set("_parade_s", 122.0)
	await _wait_frames(6)
	var fst := fest.call("get_festival_status") as Dictionary
	var p_arr: Array = fst.get("parade_positions", [])
	var fp: Vector3 = (p_arr[1] as Vector3) if p_arr.size() > 1 else Vector3(18.0, 1.75, 330.0)
	await _snap_aux_at(
		"09_vendors_and_fish_parade_night.png",
		2,
		fp + Vector3(8.5, 2.8, 6.2),
		fp + Vector3(-2.5, 1.2, -0.5),
		60.0
	)
	# 9b) 东街白昼动态摊贩特写（蒸笼+糖画+汤圆同框动作）
	await _snap_aux_at(
		"09b_vendors_action_closeup_day.png",
		0,
		Vector3(41.2, 3.0, 356.5),
		Vector3(47.8, 1.9, 346.5),
		56.0
	)
	# 10) 全坊夜景俯瞰
	await _snap_aux_at(
		"10_v5_bazaar_overview_night.png",
		2,
		Vector3(14.0, 125.0, 118.0),
		Vector3(14.0, 2.0, 304.0),
		64.0
	)
	_cam_override.current = false
	_use_player_default_camera()
	_ab.call("qa_cycle_atmosphere", 0)


func _verify_gameplay_loops_legacy_migration_and_purity() -> void:
	# 1) 先跑完 4 大玩法并落盘百宝匣
	for _i in range(3):
		_ab.call("qa_play_touhu_hit")
	_ab.call("qa_release_lotus")
	for ri in range(8):
		_ab.call("qa_solve_riddle", ri)
	_ab.call("qa_accept_and_complete_cargo", "cargo_haien")
	_ab.call("qa_accept_and_complete_cargo", "cargo_coral")
	_ab.call("qa_accept_and_complete_cargo", "cargo_fairy")
	_ab.call("qa_complete_stage_song", "qingping")
	await _wait_frames(8)

	var sum := _ab.call("qa_get_summary") as Dictionary
	var fest := _ab.get("festival").call("get_festival_status") as Dictionary
	var save_ok := FileAccess.file_exists("user://save/renewal_v1/ancient_bazaar.json")
	_checks["all_4_games_8_keepsakes_tier4_ok"] = (
		int(sum.get("touhu_hits", 0)) >= 3
		and int(sum.get("lotus_released", 0)) >= 1
		and int(sum.get("riddles_solved", 0)) == 8
		and int(sum.get("cargo_done", 0)) >= 3
		and int(sum.get("stage_done", 0)) >= 1
		and int(sum.get("keepsake_count", 0)) == 8
		and int(sum.get("prosperity_tier", 0)) == 4
		and bool(fest.get("festival_boost_active", false))
		and save_ok
	)

	# 2) 验证旧版存档遗留坐标（v21西南岛 (-335, 2, 685)）无缝迁回 V5 北门且 8 件百宝藏品完整保留
	_player.global_position = Vector3(-335.0, 2.0, 685.0)
	var gp: Node3D = _ab.get("gameplay") as Node3D
	var migrated := bool(gp.call("migrate_legacy_player_spawn", _player))
	var after_mig := _player.global_position
	var sum_after := _ab.call("qa_get_summary") as Dictionary
	_metrics["migrated_player_pos"] = after_mig
	_checks["legacy_save_spawn_migration_ok"] = (
		migrated
		and after_mig.x >= -40.0 and after_mig.x <= 60.0
		and after_mig.z >= 140.0 and after_mig.z <= 170.0
		and after_mig.y >= 2.5
		and int(sum_after.get("keepsake_count", 0)) == 8
	)

	# 3) 文化词纯度核验
	var forbidden := ["海恩", "摩天轮", "过山车", "扭蛋", "电梯", "冰淇淋", "电脑", "手机", "汽车", "自拍", "P键", "摄影", "钢琴", "管风琴"]
	var texts: Array = _ab.call("qa_get_cultural_texts") as Array
	var leaks: Array[String] = []
	for t in texts:
		for bad in forbidden:
			if bad in str(t):
				leaks.append("%s:%s" % [bad, str(t)])
	_checks["cultural_purity_zero_modern_leaks"] = leaks.is_empty()
	_metrics["cultural_leaks"] = leaks


func _sample_steady_frame_ms() -> void:
	_use_player_default_camera()
	if layer.has_method("teleport"):
		layer.call("teleport", Vector3(LayoutV4.WEST_ST_X, 1.85, 310.0))
	await get_tree().create_timer(0.6).timeout
	var tot := 0.0
	var n := 45
	for _i in range(n):
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		tot += float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_ms := tot / float(n)
	_metrics["steady_avg_frame_ms"] = avg_ms
	_checks["frame_budget_under_62ms"] = (avg_ms < 62.0)


func _verify_log_errors() -> void:
	var err_lines: Array[String] = []
	if FileAccess.file_exists("user://logs/godot.log"):
		var txt := FileAccess.get_file_as_string("user://logs/godot.log")
		for ln in txt.split("\n"):
			if "SCRIPT ERROR:" in ln or "Parse Error:" in ln:
				err_lines.append(ln.strip_edges())
	_metrics["log_error_count"] = err_lines.size()
	_metrics["log_errors"] = err_lines
	_checks["zero_script_errors"] = err_lines.is_empty()


func _snap_and_check_black(filename: String) -> float:
	if DisplayServer.get_name() == "headless":
		return 0.0
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := SHOT_DIR + "/" + filename
	if img != null:
		img.save_png(full)
		if not _shots.has(full):
			_shots.append(full)
	else:
		return 1.0
	var w := img.get_width()
	var h := img.get_height()
	var samples := 0
	var dark := 0
	for y in range(0, h, 8):
		for x in range(0, w, 8):
			samples += 1
			var c := img.get_pixel(x, y)
			if c.r < 0.015 and c.g < 0.015 and c.b < 0.015:
				dark += 1
	var ratio := float(dark) / maxf(1.0, float(samples))
	_metrics["black_" + filename] = ratio
	print("VERIFY_V5 shot=%s pure_black_ratio=%.4f" % [filename, ratio])
	if not filename.begins_with("00_temp_"):
		if ratio > 0.25:
			_checks["no_black_shots"] = false
		elif not _checks.has("no_black_shots"):
			_checks["no_black_shots"] = true
	return ratio


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await RenderingServer.frame_post_draw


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
	var f := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(rep, "\t"))
		f.close()
	print("VERIFY_BAZAAR_V5_DONE all_pass=%s checks=%s" % [str(all_pass), JSON.stringify(_checks)])
	get_tree().quit(0 if all_pass else 2)
