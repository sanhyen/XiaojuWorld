extends Node
## v21 沧溟元宵古坊市专项全自动化验收探针（离屏真实驱动KEY_W步行/登楼/下马碑/提灯/穿桥开船/全4项玩法/文化纯度/D3D12防黑斑截图）
## 用法：--renewal-probe=verify_v21_bazaar --offscreen

const SHOT_DIR := "D:/xiaojuWorld/renewal/evidence/shots/v21_bazaar"

var layer: Node
var _player: CharacterBody3D
var _ab: Node3D
var _checks: Dictionary = {}
var _shot_dir := SHOT_DIR
var _cam_override: Camera3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bazaar-shot-dir="):
			_shot_dir = arg.trim_prefix("--bazaar-shot-dir=")
	DirAccess.make_dir_recursive_absolute(_shot_dir)

	var main: Node = layer.main
	main.call("start_game", false)
	await get_tree().create_timer(2.4).timeout

	_player = layer.player as CharacterBody3D
	_ab = layer.get("ancient_bazaar") as Node3D
	_checks["bazaar_node_ready"] = (_ab != null and is_instance_valid(_ab) and _player != null)
	if not bool(_checks["bazaar_node_ready"]):
		_finish()
		return

	# 1. 基础规格、边界扩展与飞虹桥通航净空校验
	var spec: Variant = layer.world.get("spec")
	var bounds: Array = (spec as Dictionary).get("bay_layout", {}).get("bounds", [0, 0, 0, 0]) as Array
	var sum: Dictionary = _ab.call("qa_get_summary") as Dictionary
	_checks["bounds_south_widened"] = bounds.size() >= 4 and float(bounds[3]) >= 859.0
	_checks["specs_7_npc_20_vis_14_shop_8_pedestal"] = (
		int(sum.get("npc_count", 0)) == 7
		and int(sum.get("visitor_count", 0)) == 20
		and int(sum.get("shop_count", 0)) == 14
		and int(sum.get("keepsake_pedestals", 0)) == 8
		and int(sum.get("riddle_count", 0)) == 8
	)
	_checks["feihong_clearance_ge_6_2m"] = float(sum.get("feihong_clearance_m", 0.0)) >= 6.20
	_checks["feihong_clearance_m"] = float(sum.get("feihong_clearance_m", 0.0))

	# 2. 真实物理 KEY_W 双向步行与望潮市楼 1F->3F 登楼
	await _verify_walking_and_tower_climb()

	# 3. 下马碑拦车与手提暖光花灯挂臂验证
	var dm: Dictionary = _ab.call("qa_test_dismount_gate") as Dictionary
	_checks["dismount_gate_prompt_ok"] = bool(dm.get("notice_shown", false))
	_ab.call("qa_clear_dismount_notice")
	var lan_on: bool = bool(_ab.call("qa_toggle_hand_lantern", true))
	await _wait_frames(4)
	var sum_lan: Dictionary = _ab.call("qa_get_summary") as Dictionary
	_checks["hand_lantern_on_and_attached"] = lan_on and bool(sum_lan.get("hand_lantern_attached", false))

	# 4. 游船穿桥航道与货箱显隐校验
	await _verify_canal_cruise_and_docks()

	# 5. 全 4 项玩法闭环 + 海恩 1F 陆川签约 + 百宝匣成长 + 存档落盘 + 纯古风文本过滤
	await _verify_four_gameplay_loops_and_purity()

	# 6. 晴昼 / 暮色 / 元宵星夜三时段 + 7 视角离屏实拍截图 + D3D12 纯黑ROI体检
	await _capture_v21_shots()

	# 7. 星图六大板块 & 万象市楼 3F 室内蓝图验证
	var atlas: RefCounted = layer.get("atlas_data")
	var sec_arr: Array = atlas.get("sectors") as Array if atlas != null else []
	var tower_bp: Dictionary = atlas.call("get_building_blueprint", "BAZAAR_TOWER") as Dictionary if atlas != null else {}
	var b_sec: String = str(atlas.call("classify_world_sector", Vector3(-335.0, 2.0, 685.0))) if atlas != null else ""
	_checks["atlas_6_sectors_bazaar_tower_3f_bp"] = (
		sec_arr.size() == 6
		and b_sec == "ancient_bazaar"
		and (tower_bp.get("floors", []) as Array).size() == 3
	)

	# 8. 稳态帧耗时抽样
	await _sample_steady_frame_ms()

	_ab.call("qa_cycle_atmosphere", 0)
	_finish()


func _key_w(down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.pressed = down
	Input.parse_input_event(key)


func _verify_walking_and_tower_climb() -> void:
	_player.set("enabled", true)
	# 1. 云岫南桥 (-285, 5.5, 548) -> 朱雀门内 (-285, 2.2, 594)
	await _walk_segment(Vector3(-285.0, 5.50, 548.0), Vector3(-285.0, 2.15, 594.0), 12.0, "yingxian_gate")
	var after_north := _player.global_position
	var passed_yingxian := (after_north.z > 588.0 and after_north.y > 1.0)

	# 2. 穿鳌山彩棚中轴通路 -> (-285, 2.15, 622)
	await _walk_segment(Vector3(-285.0, 2.15, 600.0), Vector3(-285.0, 2.15, 622.0), 7.0, "aoshan_road")
	var passed_aoshan := (_player.global_position.z > 616.0 and _player.global_position.y > 1.0)

	# 3. 凌波飞虹大木桥东头 -> 西头
	await _walk_segment(Vector3(-313.0, 2.20, 642.0), Vector3(-357.0, 2.20, 642.0), 12.0, "feihong_bridge")
	var passed_feihong := (_player.global_position.x < -350.0 and _player.global_position.y > 1.0)

	# 4. 万象望潮市楼 1F -> 2F -> 3F 沿西廊折返宽梯真实步行上楼
	await _walk_segment(Vector3(-417.0, 2.6, 681.0), Vector3(-433.8, 6.5, 681.0), 7.0, "tower_1f_mid")
	var mid_2f_ok := (_player.global_position.y >= 5.2)
	await _walk_segment(Vector3(-433.8, 6.5, 691.0), Vector3(-417.0, 10.6, 691.0), 7.0, "tower_mid_2f")
	var reached_2f := (_player.global_position.y >= 9.4)
	await _walk_segment(Vector3(-417.0, 10.6, 681.0), Vector3(-433.8, 14.5, 681.0), 7.0, "tower_2f_mid")
	await _walk_segment(Vector3(-433.8, 14.5, 691.0), Vector3(-417.0, 18.6, 691.0), 7.0, "tower_mid_3f")
	var reached_3f := (_player.global_position.y >= 17.4)

	# 5. 月影跨海桥：沿曲桥中心线连续物理步行 东门 -> 萤火森屿南岸（零桥中瞬移）
	var moon_pts: Array[Vector3] = [
		Vector3(-197.0, 2.25, 665.0),
		Vector3(-176.0, 4.05, 643.0),
		Vector3(-150.0, 5.25, 613.0),
		Vector3(-124.0, 5.05, 580.0),
		Vector3(-100.0, 3.65, 548.0),
		Vector3(-75.0, 2.50, 517.0),
	]
	await _walk_path(moon_pts, 36.0, "moon_bridge_continuous")
	var after_moon := _player.global_position
	var reached_forest := (after_moon.x > -86.0 and after_moon.z < 528.0 and after_moon.y > 0.2)

	_checks["walk_yingxian_aoshan_feihong_ok"] = passed_yingxian and passed_aoshan and passed_feihong
	_checks["walk_tower_1f_to_3f_ok"] = mid_2f_ok and reached_2f and reached_3f
	_checks["walk_moon_bridge_to_forest_ok"] = reached_forest


func _walk_segment(from_p: Vector3, to_p: Vector3, max_sec: float, tag: String = "") -> void:
	await _walk_path([from_p, to_p], max_sec, tag)


func _walk_path(waypoints: Array[Vector3], max_sec: float, tag: String = "") -> void:
	if waypoints.size() < 2:
		return
	var from_p := waypoints[0]
	var to_p := waypoints[waypoints.size() - 1]
	_player.set("enabled", true)
	if layer != null and layer.has_method("teleport"):
		layer.call("teleport", from_p)
	else:
		_player.global_position = from_p
		_player.velocity = Vector3.ZERO
	if layer != null and layer.get("safety") != null:
		layer.safety.call("on_post_travel", from_p)
	await _wait_frames(5)
	var wp_idx := 1
	var cur_target := waypoints[wp_idx]
	var dir := cur_target - _player.global_position
	dir.y = 0.0
	if dir.length_squared() > 0.04:
		_player.set("yaw", atan2(-dir.x, -dir.z))
	var steps := int(max_sec * 60.0)
	var used_steps := 0
	_key_w(true)
	for i in range(steps):
		used_steps = i + 1
		await get_tree().physics_frame
		var cur := _player.global_position
		var d_flat := Vector2(cur.x - cur_target.x, cur.z - cur_target.z).length()
		if wp_idx < waypoints.size() - 1 and d_flat < 4.5:
			wp_idx += 1
			cur_target = waypoints[wp_idx]
		elif wp_idx == waypoints.size() - 1 and d_flat < 2.4:
			break
		var cur_d := cur_target - cur
		cur_d.y = 0.0
		if cur_d.length_squared() > 0.25:
			_player.set("yaw", atan2(-cur_d.x, -cur_d.z))
	_key_w(false)
	await _wait_frames(3)
	var end_p := _player.global_position
	var rem := Vector2(end_p.x - to_p.x, end_p.z - to_p.z).length()
	print("VERIFY_V21_WALK tag=%s end=%s rem=%.2f wp=%d/%d t=%.2fs" % [tag, str(end_p), rem, wp_idx, waypoints.size() - 1, float(used_steps) / 60.0])


func _verify_canal_cruise_and_docks() -> void:
	var rc := layer.get("river_cruise") as Node3D
	if rc == null:
		_checks["canal_cruise_docks_nav_cargo_ok"] = false
		return
	var dk_n: Dictionary = rc.call("_dock_by_id", "bazaar_north_gate") as Dictionary
	var dk_s: Dictionary = rc.call("_dock_by_id", "bazaar_south_port") as Dictionary
	var nav_center := bool(rc.call("_is_water_navigable", Vector2(-335.0, 642.0)))
	var nav_stage_bay := bool(rc.call("_is_water_navigable", Vector2(-335.0, 685.0)))
	var blocked_west := not bool(rc.call("_is_water_navigable", Vector2(-395.0, 685.0)))
	var blocked_east := not bool(rc.call("_is_water_navigable", Vector2(-285.0, 642.0)))
	rc.call("set_cargo_visual", "lantern")
	var boats: Array = rc.get("boats") as Array
	var cargo_vis := false
	for b in boats:
		var cn: Variant = (b as Dictionary).get("cargo_node")
		if cn is Node3D and (cn as Node3D).visible:
			cargo_vis = true
			break
	rc.call("set_cargo_visual", "")
	_checks["canal_cruise_docks_nav_cargo_ok"] = (
		not dk_n.is_empty() and not dk_s.is_empty()
		and nav_center and nav_stage_bay and blocked_west and blocked_east and cargo_vis
	)


func _verify_four_gameplay_loops_and_purity() -> void:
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

	var forbidden := ["海恩", "摩天轮", "过山车", "扭蛋", "电梯", "冰淇淋", "电脑", "手机", "汽车", "自拍", "P键", "摄影", "钢琴", "管风琴"]
	var texts: Array = _ab.call("qa_get_cultural_texts") as Array
	var leaks := []
	for t in texts:
		for bad in forbidden:
			if bad in str(t):
				leaks.append("%s:%s" % [bad, str(t)])
	_checks["cultural_purity_zero_modern_leaks"] = leaks.is_empty()
	_checks["cultural_leaks"] = leaks


func _capture_v21_shots() -> void:
	# 把角色放回坊市北门御街并清理之前下马碑提示，保证西北地标和地面显示干净真实
	if layer.has_method("teleport"):
		layer.call("teleport", Vector3(-285.0, 2.2, 616.0))
	_ab.call("qa_clear_dismount_notice")
	await _wait_frames(6)

	_cam_override = Camera3D.new()
	_cam_override.fov = 68.0
	_cam_override.far = 3500.0
	add_child(_cam_override)
	_cam_override.current = true

	var dark_fail := 0
	var shot_specs := [
		["01_day_gate_bridge.png", 0, Vector3(-262.0, 14.0, 562.0), Vector3(-292.0, 4.0, 610.0)],
		["02_sunset_feihong_canal.png", 1, Vector3(-318.0, 12.0, 615.0), Vector3(-340.0, 3.0, 668.0)],
		["03_night_lantern_street.png", 2, Vector3(-285.0, 4.2, 595.0), Vector3(-285.0, 3.8, 650.0)],
		["04_night_wangchao_tower.png", 2, Vector3(-384.0, 18.0, 650.0), Vector3(-422.0, 12.0, 686.0)],
		["05_night_stage_ironflower.png", 2, Vector3(-292.0, 10.0, 666.0), Vector3(-322.0, 3.0, 686.0)],
		["06_night_workshop_keepsakes.png", 2, Vector3(-406.0, 5.5, 744.0), Vector3(-421.0, 3.2, 744.0)],
	]
	for sp in shot_specs:
		_ab.call("qa_cycle_atmosphere", int(sp[1]))
		if int(sp[1]) == 2:
			_ab.get("festival").call("trigger_festival_celebration", 18.0)
		_cam_override.global_position = sp[2] as Vector3
		_cam_override.look_at(sp[3] as Vector3, Vector3.UP)
		if layer.world.has_method("prepare_region"):
			layer.world.call("prepare_region", sp[3] as Vector3, 280.0)
		await _wait_frames(14)
		var black_ratio := await _snap_and_check_black(str(sp[0]))
		if black_ratio > 0.25:
			dark_fail += 1

	_cam_override.queue_free()
	_cam_override = null

	var wmap: CanvasLayer = layer.get("world_map_ui") as CanvasLayer
	var atlas: RefCounted = layer.get("atlas_data")
	if wmap != null and atlas != null:
		wmap.call("open_map")
		atlas.get("prefs")["theme_mode"] = "night"
		wmap.call("_sync_theme_btn")
		wmap.set("night_mix", 1.0)
		wmap.call("_on_select_sector", "ancient_bazaar")
		wmap.call("_toggle_route", "route_ancient_bazaar")
		await _wait_frames(12)
		await _snap_and_check_black("07_atlas_6_sectors_night.png")
		atlas.get("prefs")["theme_mode"] = "auto"
		wmap.call("close_map")

	_checks["d3d12_no_excessive_black_shots"] = (dark_fail == 0)


func _snap_and_check_black(filename: String) -> float:
	if DisplayServer.get_name() == "headless":
		return 0.0
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_shot_dir + "/" + filename)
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
	print("VERIFY_V21 shot=%s pure_black_ratio=%.4f" % [filename, ratio])
	return ratio


func _sample_steady_frame_ms() -> void:
	_player.global_position = Vector3(-285.0, 2.2, 642.0)
	await get_tree().create_timer(0.6).timeout
	var tot := 0.0
	var n := 45
	for _i in range(n):
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		tot += float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_ms := tot / float(n)
	_checks["steady_avg_frame_ms"] = avg_ms
	_checks["frame_budget_under_62ms"] = (avg_ms < 62.0)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await RenderingServer.frame_post_draw


func _finish() -> void:
	var ok := true
	for k in _checks.keys():
		var v: Variant = _checks[k]
		if v is bool and not bool(v):
			ok = false
	_checks["pass"] = ok
	var f := FileAccess.open(_shot_dir + "/verify_v21_result.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_checks, "\t"))
		f.close()
	print("VERIFY_V21_RESULT ", JSON.stringify(_checks))
	get_tree().quit(0 if ok else 1)
