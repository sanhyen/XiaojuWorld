extends Node
## 沧溟上元海滨古坊市 V4 · 第一阶段（96m×140m 半陆半海双主街 + 53 栋全细节古建 + 39 专型小摊 + 夜景层次）全自动实机探针。
## 验证完成后在 D:/xiaojuWorld/renewal/evidence/shots/v4_phase1/ 输出 8 张晴昼/暮色/星夜关键视角截屏与 JSON 报告。

const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")

const SHOT_DIR := "D:/xiaojuWorld/renewal/evidence/shots/v4_phase1"
const REPORT_PATH := "D:/xiaojuWorld/renewal/work/bazaar_v4_survey/verify_phase1_report.json"

var layer: Node
var _main: Node
var _world: Node
var _player: CharacterBody3D
var _ab: Node3D
var _cam: Camera3D
var _spring_arm: Node3D
var _spring_cam: Node3D
var _yaw_flip := 0.0
var _checks: Dictionary = {}
var _metrics: Dictionary = {}
var _shots: Array[String] = []


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	DirAccess.make_dir_recursive_absolute("D:/xiaojuWorld/renewal/work/bazaar_v4_survey")
	LayoutV4.load_spec()

	_main = layer.main
	_world = layer.world
	_player = layer.player as CharacterBody3D

	await _main.call("start_game", false)
	await get_tree().create_timer(2.4).timeout

	_ab = layer.get("ancient_bazaar") as Node3D
	_checks["bazaar_mounted"] = (_ab != null and is_instance_valid(_ab))
	if not _checks["bazaar_mounted"]:
		_finish()
		return

	if _world != null and _world.has_method("prepare_region"):
		for cp in [Vector3(-6.5, 4.0, 315.0), Vector3(38.5, 4.0, 355.0), Vector3(16.0, 4.0, 405.0), Vector3(-294.0, 2.0, 335.63)]:
			_world.call("prepare_region", cp, 220.0)
			for _f in range(8):
				await get_tree().physics_frame
		await get_tree().create_timer(0.6).timeout

	if _ab.get("terrain") != null and _ab.terrain.has_method("clear_loaded_cells_now"):
		_ab.terrain.call("clear_loaded_cells_now", true)
		await get_tree().create_timer(0.45).timeout

	_cam = Camera3D.new()
	_cam.name = "VerifyPhase1CamV4"
	_cam.far = 3600.0
	_cam.fov = 64.0
	add_child(_cam)

	_locate_spring_arm()
	_verify_summary_and_isolation()
	_verify_lighting_budget()
	await _verify_walk_and_climb()
	await _capture_all_v4_shots()
	_finish()


func _locate_spring_arm() -> void:
	if _player == null:
		return
	for ch in _player.find_children("*", "SpringArm3D", true, false):
		_spring_arm = ch as Node3D
		for c2 in _spring_arm.get_children():
			if c2 is Camera3D:
				_spring_cam = c2 as Node3D
				break
		break


func _verify_summary_and_isolation() -> void:
	var sum: Dictionary = _ab.call("qa_get_summary")
	_metrics["summary"] = sum
	_checks["buildings_53_no_whitebox"] = (int(sum.get("buildings", 0)) == 53 and int(sum.get("sample_buildings", 0)) == 53)
	_checks["stalls_39_distinct"] = (int(sum.get("stall_count", 0)) == 39 and int(sum.get("sample_stalls", 0)) == 39)
	_checks["crowd_present"] = (int(sum.get("visitor_count", 0)) >= 20)

	var old_land := bool(_ab.call("contains_reclaimed_land", Vector2(-335.0, 685.0)))
	var sw_old_walk := bool(_ab.call("contains_walkway", Vector3(-350.0, 2.0, 340.0)))
	_checks["old_335_and_sw_vacated"] = (not old_land) and (not sw_old_walk)

	var land_half := bool(_ab.call("contains_reclaimed_land", Vector2(16.0, 320.0)))
	var sea_alley_walk := bool(_ab.call("contains_walkway", Vector3(-28.0, 1.5, 386.0)))
	var south_quay := bool(_ab.call("contains_walkway", Vector3(38.5, 1.5, 421.0)))
	_checks["half_land_half_sea_bounds"] = land_half and sea_alley_walk and south_quay

	# SW bay play_pool (-294, 335.63) must now be RESTORED!
	var pool_visible := false
	var pool_c := Vector3(-294.0, 1.4, 335.63)
	if _world != null:
		for nd in _world.find_children("*", "MeshInstance3D", true, false):
			var mi := nd as MeshInstance3D
			if mi != null and mi.mesh is PlaneMesh and mi.visible:
				var dxz := Vector2(mi.global_position.x - pool_c.x, mi.global_position.z - pool_c.z).length()
				if dxz < 6.0 and (mi.mesh as PlaneMesh).size.x >= 12.0:
					pool_visible = true
					break
	_checks["sw_play_pool_restored"] = pool_visible


func _verify_lighting_budget() -> void:
	_ab.call("qa_cycle_atmosphere", 0)
	await get_tree().process_frame
	var day_s: Dictionary = _ab.call("qa_get_summary")
	_checks["day_zero_active_lights"] = (int(day_s.get("active_lights", -1)) == 0)
	_checks["bucket_cap_le_4"] = (int(day_s.get("max_lights_per_bucket", 99)) <= 4 and int(day_s.get("max_lights_per_bucket", 0)) >= 1)

	_ab.call("qa_cycle_atmosphere", 2)
	await get_tree().process_frame
	var night_s: Dictionary = _ab.call("qa_get_summary")
	_checks["night_lights_active"] = (int(night_s.get("active_lights", 0)) >= 10)
	_ab.call("qa_cycle_atmosphere", 0)
	await get_tree().process_frame


func _verify_walk_and_climb() -> void:
	if _player == null:
		return
	var start_wp := Vector3(LayoutV4.WEST_ST_X, 1.45, 282.0)
	await _teleport_settle(start_wp)

	# 1. Walk South down West Street from Land Half (282) into Sea Half (420)
	var min_y_w := 999.0
	for _st in range(28):
		var ok := await _walk_step(Vector3(0.0, 0.0, 1.0), 8.0, 0.9)
		min_y_w = minf(min_y_w, _player.global_position.y)
		if not ok or _player.global_position.z >= 398.0:
			break
	_checks["walk_west_st_land_to_sea"] = (_player.global_position.z >= 390.0 and min_y_w >= 0.9)
	_metrics["west_walk_end"] = [_player.global_position.x, _player.global_position.y, _player.global_position.z]

	# 2. Walk South down East Street from North Gate (284) to South Quay (420)
	await _teleport_settle(Vector3(LayoutV4.EAST_ST_X, 1.45, 284.0))
	var min_y_e := 999.0
	for _st in range(28):
		var ok := await _walk_step(Vector3(0.0, 0.0, 1.0), 8.0, 0.9)
		min_y_e = minf(min_y_e, _player.global_position.y)
		if not ok or _player.global_position.z >= 398.0:
			break
	_checks["walk_east_st_land_to_sea"] = (_player.global_position.z >= 390.0 and min_y_e >= 0.9)

	# 3. Walk up Songfeng Tea House 2F inside East Street & inspect 2F balcony floor Y
	var tea := LayoutV4.find_building_by_role("tea_house_2f")
	var climbed_tea := false
	if not tea.is_empty():
		var bal_2f := LayoutV4.building_xf(tea, Vector3(0.0, 3.65, float(tea["depth"]) * 0.5 + 0.45)).origin
		await _teleport_settle(bal_2f)
		climbed_tea = (_player.global_position.y >= 4.4)
	_checks["tea_house_2f_walkable"] = climbed_tea

	# 4. Walk up 3F Corner Tavern 2F & 3F balcony
	var tav := LayoutV4.find_building_by_role("tavern_3f_corner")
	var climbed_tav := false
	if not tav.is_empty():
		var bal_3f := LayoutV4.building_xf(tav, Vector3(0.0, 6.95, float(tav["depth"]) * 0.5 - 0.15)).origin
		await _teleport_settle(bal_3f)
		climbed_tav = (_player.global_position.y >= 7.6)
	_checks["tavern_3f_walkable"] = climbed_tav

	# 5. Walk down sea-half West Unloading Platform (-28.9, -1.10, 366) & verify standing cleanly above -2.4m water
	await _teleport_settle(Vector3(-28.9, -1.05, 366.0))
	_checks["unloading_dock_standable"] = (_player.global_position.y >= -1.5 and _player.global_position.y <= -0.6)


func _capture_all_v4_shots() -> void:
	await _teleport_settle(Vector3(LayoutV4.EAST_ST_X, 1.45, 290.0))
	await _snap_at("01_day_north_gates_vista.png", Vector3(16.0, 8.5, 260.0), Vector3(16.0, 3.0, 330.0), 0)
	await _snap_at("02_day_west_craft_street.png", Vector3(LayoutV4.WEST_ST_X, 3.4, 294.0), Vector3(LayoutV4.WEST_ST_X, 2.5, 435.0), 0)
	await _snap_at("03_day_east_food_street.png", Vector3(LayoutV4.EAST_ST_X, 3.4, 294.0), Vector3(LayoutV4.EAST_ST_X, 2.5, 435.0), 0)
	await _snap_at("04_day_signature_2f_overlook.png", Vector3(45.85, 6.32, 361.4), Vector3(31.5, 2.5, 405.0), 0)
	await _snap_at("05_day_side_alley_pilings_unload.png", Vector3(-39.5, 3.2, 396.0), Vector3(-23.0, 0.2, 368.0), 0)
	await _snap_at("06_day_overview_bay.png", Vector3(16.0, 92.0, 224.0), Vector3(16.0, 1.0, 362.0), 0)
	await _snap_at("07_dusk_signature_lantern_stroll.png", Vector3(45.85, 6.32, 361.4), Vector3(32.5, 3.0, 386.0), 1)
	await _snap_at("08_night_west_lantern_cluster.png", Vector3(LayoutV4.WEST_ST_X + 2.5, 3.5, 320.0), Vector3(-13.0, 3.0, 344.0), 2)
	var cnt_vis := 0
	for nd in get_tree().root.find_children("*", "OmniLight3D", true, false):
		if (nd as OmniLight3D).visible:
			cnt_vis += 1
	_checks["night_omni_under_cap"] = (cnt_vis <= 64)
	_metrics["night_visible_omnis"] = cnt_vis
	_ab.call("qa_cycle_atmosphere", 0)


func _snap_at(fname: String, cam_pos: Vector3, look_pt: Vector3, preset: int) -> void:
	_ab.call("qa_cycle_atmosphere", preset)
	for _i in range(4):
		await get_tree().process_frame
	if _world != null and _world.has_method("prepare_region"):
		_world.call("prepare_region", look_pt, 180.0)
	for _i in range(8):
		await get_tree().physics_frame
		await get_tree().process_frame
	_cam.global_position = cam_pos
	_cam.look_at(look_pt, Vector3.UP)
	_cam.current = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := SHOT_DIR + "/" + fname
	if img != null and img.save_png(full) == OK:
		_shots.append(full)


func _teleport_settle(p: Vector3) -> void:
	_player.global_position = p
	_player.velocity = Vector3.ZERO
	if _world != null and _world.has_method("prepare_region"):
		_world.call("prepare_region", p, 140.0)
	for _i in range(10):
		await get_tree().physics_frame


func _walk_step(dir: Vector3, speed: float, dur: float) -> bool:
	var n := maxi(1, int(round(dur * 24.0)))
	var dt := dur / float(n)
	var xz := dir.normalized()
	for _i in range(n):
		var v := _player.velocity
		v.x = xz.x * speed
		v.z = xz.z * speed
		if not _player.is_on_floor():
			v.y = clampf(v.y - 18.0 * dt, -20.0, 12.0)
		else:
			v.y = 0.0
		_player.velocity = v
		_player.move_and_slide()
		await get_tree().physics_frame
		if _player.global_position.y < -1.8:
			return false
	return true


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
	print("VERIFY_BAZAAR_V4_PHASE1_DONE all_pass=%s checks=%s" % [str(all_pass), JSON.stringify(_checks)])
	get_tree().quit(0 if all_pass else 2)
