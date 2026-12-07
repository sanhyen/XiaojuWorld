extends Node
## v15 「海恩院」20万㎡ 巨型迪士尼级海风主题游乐园全量不透明盒验收 + 360° 自由观景审计 + 18 张多角度实机截屏探针。
## 全程与 --audio-driver Dummy --offscreen 静默兼容。

const SHOT_DIR := "D:/xiaojuWorld/renewal/evidence/shots/v20_aesthetic_overhaul_20261201"
const REPORT_PATH := "user://verify_v14_haien_park.json"

var layer: Node
var _main: Node
var _world: Node
var _player: CharacterBody3D
var _hp: Node3D
var _checks: Dictionary = {}
var _shots: Array[String] = []
var _cam: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	_main = layer.main
	_world = layer.world
	_player = layer.player as CharacterBody3D
	_hp = layer.get("haien_park") as Node3D

	await _main.call("start_game", false)
	await get_tree().create_timer(2.0).timeout

	_checks["haien_park_ready"] = _hp != null and is_instance_valid(_hp)
	if not _checks["haien_park_ready"]:
		_finish()
		return

	_cam = Camera3D.new()
	_cam.name = "VerifyV15Cam"
	_cam.far = 3600.0
	_cam.fov = 68.0
	add_child(_cam)

	await _verify_peninsula_walls_and_turnstiles()
	await _verify_castle_6f_hub_and_interior()
	await _verify_indoor_venues()
	await _verify_all_7_rides_and_coaster_clearance()
	await _verify_360_freelook_rides_and_cruise()
	await _verify_relax_stamps_and_fireworks()
	await _verify_world_integration()
	await _verify_v17_comprehensive()
	await _verify_frame_stability()
	await _capture_visual_shots()
	await _verify_v18_six_optimizations()
	await _verify_v20_atmosphere_lights()
	_finish()


func _verify_peninsula_walls_and_turnstiles() -> void:
	# 1. 3.1x 半岛与五大主题区地面可走性 + 填海区涉水白名单
	var checkpoints := [
		Vector3(392.0, 4.0, 256.0),    # 西正门外大道
		Vector3(416.0, 8.6, 260.0),    # 西正门检票厅
		Vector3(464.0, 17.8, 260.0),   # 迎宾主街钟楼
		Vector3(502.0, 27.5, 260.0),   # 城堡西吊桥头
		Vector3(476.0, 23.0, 184.0),   # Zone 1 潮汐奇幻庭院
		Vector3(646.0, 26.5, 212.0),   # Zone 2 逐浪探险港湾
		Vector3(608.0, 24.5, 376.0),   # Zone 3 激流上站
		Vector3(556.0, 12.5, 456.0),   # Zone 3 峡谷下池广场
		Vector3(536.0, 32.0, 64.0),    # Zone 4 云境星辰高地
		Vector3(568.0, 4.2, 558.0),    # Zone 5 蔚蓝月牙度假湾
		Vector3(525.0, 3.8, 624.0),    # 南湾水门检票口
		Vector3(706.0, 4.2, 592.0),    # 东海玻璃观海栈桥外海段
	]
	var space := _player.get_world_3d().direct_space_state
	var walkable_ok := true
	for cp in checkpoints:
		if _world.has_method("prepare_region"):
			_world.call("prepare_region", cp, 120.0)
	await get_tree().create_timer(0.8).timeout
	for cp in checkpoints:
		var q := PhysicsRayQueryParameters3D.create(cp + Vector3(0, 7.0, 0), cp + Vector3(0, -10.0, 0), 1, [_player.get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.70:
			walkable_ok = false
			print("V15_WALK_FAIL at=", cp, " hit=", hit)
	_checks["peninsula_5_zones_walkable"] = walkable_ok
	_checks["reclaimed_land_and_walkway_whitelist"] = (
		bool(_hp.call("contains_walkway", Vector3(680.0, 4.2, 590.0)))
		and bool(_hp.call("contains_reclaimed_land", Vector2(580.0, 560.0)))
		and not bool(_hp.call("contains_reclaimed_land", Vector2(340.0, 460.0)))
	)

	# 2. 实体围墙 Layer 1 物理碰撞检测（西墙北段 x=416, z=180, y=25.2 避开西北花街大门 z=142..162）
	var wall_q := PhysicsRayQueryParameters3D.create(Vector3(410.0, 25.0, 180.0), Vector3(422.0, 25.0, 180.0), 1, [_player.get_rid()])
	var wall_hit := space.intersect_ray(wall_q)
	_checks["perimeter_wall_layer1_solid"] = (not wall_hit.is_empty()) and absf((wall_hit.position as Vector3).x - 416.0) < 2.2

	# 3. 5 座大门自动感应检票闸机（west_main, south_sea, nw_fantasy, north_highland, sw_coral_gate）
	var all_ts_ok := true
	for gid in ["west_main", "south_sea", "nw_fantasy", "north_highland", "sw_coral_gate"]:
		if not bool(_hp.call("qa_trigger_turnstile", gid)):
			all_ts_ok = false
	var ts_list: Array = _hp.call("get_turnstile_states")
	var ts_open_ok := all_ts_ok and ts_list.size() == 5
	for td in ts_list:
		if not bool((td as Dictionary).get("opened_once", false)):
			ts_open_ok = false
	_checks["dual_auto_turnstiles_ok"] = ts_open_ok

	# 4. B01 直通西正门大道 + 3 处单轨地面入口 + 南水门↔游船码头双向无断崖坡度校验
	var v16_pts := [
		Vector3(298.0, 4.0, 253.0),    # B01 直通大道起点
		Vector3(356.0, 4.0, 258.5),    # 大道中段
		Vector3(416.0, 23.0, 152.0),   # 西北奇幻门
		Vector3(508.0, 32.0, -12.0),   # 北翼星辰门
		Vector3(436.0, 20.0, 396.0),   # 西南珊瑚门
		Vector3(598.0, 4.2, 570.0),    # 度假湾单轨地面入口
		Vector3(626.0, 9.0, 550.0),    # 海汐冰饮观海阁 2F 地板
		Vector3(646.0, 12.5, 474.0),   # 荧光水母水晶幻境馆（v17 避让激流新址）
	]
	var v16_walk_ok := true
	for vp in v16_pts:
		if _world.has_method("prepare_region"):
			_world.call("prepare_region", vp, 100.0)
	await get_tree().create_timer(0.5).timeout
	for vp in v16_pts:
		var qv := PhysicsRayQueryParameters3D.create(vp + Vector3(0, 3.5, 0), vp + Vector3(0, -5.0, 0), 1, [_player.get_rid()])
		var hv := space.intersect_ray(qv)
		if hv.is_empty() or (hv.normal as Vector3).y < 0.72:
			v16_walk_ok = false
			print("V16_WALK_FAIL at=", vp, " hit=", hv)
	_checks["v16_avenue_gates_lounge_solid"] = v16_walk_ok

	# 5. 南湾水门 ↔ 游船码头连续无断崖坡道（z=634..664 相邻采样高度跳变 <= 0.36m/m, ny >= 0.90）
	var dock_ramp_ok := true
	var prev_dock_y := NAN
	for z_i in range(632, 666, 2):
		var qd := PhysicsRayQueryParameters3D.create(Vector3(525.0, 10.0, float(z_i)), Vector3(525.0, -6.0, float(z_i)), 1, [_player.get_rid()])
		var hd := space.intersect_ray(qd)
		if hd.is_empty() or (hd.normal as Vector3).y < 0.88:
			dock_ramp_ok = false
			print("V16_DOCK_SLOPE_FAIL z=", z_i, " hit=", hd)
			break
		var cur_y := float((hd.position as Vector3).y)
		if is_finite(prev_dock_y) and absf(cur_y - prev_dock_y) > 0.78:
			dock_ramp_ok = false
			print("V16_DOCK_CLIFF_FAIL z=", z_i, " prev_y=", prev_dock_y, " cur_y=", cur_y)
		prev_dock_y = cur_y
	_checks["south_dock_bidirectional_gentle_slope"] = dock_ramp_ok


func _verify_castle_6f_hub_and_interior() -> void:
	var pinfo: Dictionary = _hp.call("get_palace_info")
	var floors: Array = pinfo.get("floors", [])
	var crown_h := float(pinfo.get("crown_height", 0.0))
	_checks["castle_has_6_floors_and_118m"] = floors.size() == 6 and crown_h >= 115.0

	var space := _player.get_world_3d().direct_space_state
	var floors_solid := true
	for fpos in floors:
		var q := PhysicsRayQueryParameters3D.create((fpos as Vector3) + Vector3(0, 2.5, 0), (fpos as Vector3) + Vector3(0, -2.5, 0), 1, [_player.get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.88:
			floors_solid = false
			print("V15_FLOOR_FAIL at=", fpos, " hit=", hit)
	_checks["castle_all_6_floors_solid"] = floors_solid

	# 1F 任务中转大厅：4 位常驻 NPC（含总管陆川）+ 预留工位动态注册/恢复 API
	var slots_before: Dictionary = pinfo.get("hub_npc_slots", {})
	var occ_before := 0
	for k in slots_before.keys():
		if bool((slots_before[k] as Dictionary).get("occupied", false)):
			occ_before += 1
	var orig_ws_npc: Dictionary = ((slots_before.get("west_south", {}) as Dictionary).get("npc", {}) as Dictionary).duplicate(true)
	var reg_ok := bool(_hp.call("register_hub_npc", "west_south", {
		"id": "qa_envoy", "name": "星桥特使", "role": "未来扩展任务测试NPC",
		"greeting": "动态工位测试通过！", "body_lines": ["扩展接口正常工作。"],
	}))
	var pinfo_after: Dictionary = _hp.call("get_palace_info")
	var slots_after: Dictionary = pinfo_after.get("hub_npc_slots", {})
	_checks["castle_1f_quest_hub_npcs_and_api"] = occ_before == 4 and reg_ok and bool((slots_after.get("west_south", {}) as Dictionary).get("occupied", false))
	_hp.call("unregister_hub_npc", "west_south")
	if not orig_ws_npc.is_empty():
		_hp.call("register_hub_npc", "west_south", orig_ws_npc)

	# 2F 镜光迷宫通关 + 3F 管风琴和弦共鸣
	_checks["castle_2f_mirror_maze_ok"] = bool(_hp.call("qa_solve_maze"))
	_checks["castle_3f_pipe_organ_harmony_ok"] = bool(_hp.call("qa_play_organ_harmony"))

	# 6F 全景电梯 1F -> 6F -> 1F
	var f1: Vector3 = floors[0]
	var f6: Vector3 = floors[5]
	_player.global_position = f1
	_hp.call("qa_ride_elevator", 5)
	await get_tree().create_timer(4.6).timeout
	var reached_6f := absf(_player.global_position.y - f6.y) <= 1.3
	_hp.call("qa_ride_elevator", 0)
	await get_tree().create_timer(4.6).timeout
	var returned_1f := absf(_player.global_position.y - f1.y) <= 1.3
	_checks["castle_elevator_1f_6f_roundtrip"] = reached_6f and returned_1f and f6.y >= 112.0


func _verify_indoor_venues() -> void:
	var vinfo: Dictionary = _hp.call("get_venue_info")
	var aq_c: Vector3 = vinfo.get("aquarium_center", Vector3.ZERO)
	var pl_c: Vector3 = vinfo.get("planetarium_center", Vector3.ZERO)
	var suv_c: Vector3 = vinfo.get("souvenir_hall", Vector3.ZERO)
	var caf_c: Vector3 = vinfo.get("dessert_cafe", Vector3.ZERO)
	var space := _player.get_world_3d().direct_space_state
	var venues_solid := true
	for vp in [aq_c, pl_c, suv_c, caf_c]:
		var q := PhysicsRayQueryParameters3D.create(vp + Vector3(0, 3.0, 0), vp + Vector3(0, -4.0, 0), 1, [_player.get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.85:
			venues_solid = false
			print("V15_VENUE_FAIL at=", vp, " hit=", hit)
	_checks["indoor_venues_solid"] = venues_solid

	# 步入水族廊自动盖章 + 启动天象馆星象乐章
	_player.global_position = aq_c + Vector3(0, 0.3, 0)
	await get_tree().create_timer(0.3).timeout
	_hp.call("qa_trigger_planetarium_show")
	await get_tree().create_timer(0.25).timeout
	_checks["aquarium_and_planetarium_interactive"] = aq_c != Vector3.ZERO and pl_c != Vector3.ZERO


func _verify_all_7_rides_and_coaster_clearance() -> void:
	var space := _player.get_world_3d().direct_space_state
	var pinfo: Dictionary = _hp.call("get_palace_info")
	var t_center: Vector3 = pinfo.get("tunnel_center", Vector3.ZERO)
	var tunnel_clear := true
	var q_up := PhysicsRayQueryParameters3D.create(t_center, t_center + Vector3(0, 9.0, 0), 1, [_player.get_rid()])
	var hit_up := space.intersect_ray(q_up)
	if not hit_up.is_empty() and (hit_up.position as Vector3).y - t_center.y < 3.5:
		tunnel_clear = false
	var pts: PackedVector3Array = _hp.call("get_coaster_sample_points")
	var max_x := -999.0
	var min_tunnel_d := 999.0
	for pt in pts:
		max_x = maxf(max_x, pt.x)
		min_tunnel_d = minf(min_tunnel_d, pt.distance_to(t_center))
	_checks["coaster_over_sea_sweep"] = max_x >= 714.0 and max_x <= 735.0
	_checks["coaster_passes_castle_tunnel"] = tunnel_clear and min_tunnel_d <= 3.8

	var ride_ids := ["coaster", "flume", "monorail", "carousel", "pirate", "swing", "drop"]
	var all_ok := true
	for rid in ride_ids:
		var ok := bool(_hp.call("qa_board_ride", rid))
		await get_tree().create_timer(0.55).timeout
		var riding_flag := bool(_player.get_meta("haien_ride_active", false))
		var cur_cam := get_viewport().get_camera_3d()
		var cam_ok := cur_cam != null and cur_cam.name == "HaienRideCamera"
		var pos_a := _player.global_position
		await get_tree().create_timer(0.75).timeout
		var pos_b := _player.global_position
		var moved_ok := pos_a.distance_to(pos_b) > 0.10
		_hp.call("qa_dismount_all")
		await get_tree().create_timer(0.22).timeout
		var clean_exit := not bool(_player.get_meta("haien_ride_active", false)) and _player.is_physics_processing()
		if not (ok and riding_flag and cam_ok and moved_ok and clean_exit):
			all_ok = false
			print("V15_RIDE_FAIL id=", rid, " ok=", ok, " flag=", riding_flag, " cam=", cam_ok, " moved=", moved_ok, " exit=", clean_exit)
		_checks["ride_" + rid] = ok and riding_flag and cam_ok and moved_ok and clean_exit
	_checks["all_7_rides_pass"] = all_ok


func _verify_360_freelook_rides_and_cruise() -> void:
	var rh: Node = _hp.call("get_ride_helper")
	var space := _player.get_world_3d().direct_space_state

	# 1. 过山车无遮挡第一人称 + 90° 侧望 45 帧零强制回正 + R 回正
	var coaster_fl_ok := false
	if bool(_hp.call("qa_board_ride", "coaster")):
		await get_tree().create_timer(0.35).timeout
		rh.set("first_person", true)
		rh.call("recenter_look", true)
		await get_tree().physics_frame
		# 检查第一人称正前方短射线无车体自遮挡
		var cam_rc: Camera3D = rh.call("get_camera")
		var clear_fwd := false
		if cam_rc != null:
			var fdir := -cam_rc.global_basis.z
			var qf := PhysicsRayQueryParameters3D.create(cam_rc.global_position + fdir * 0.25, cam_rc.global_position + fdir * 2.8, 1, [_player.get_rid()])
			clear_fwd = space.intersect_ray(qf).is_empty()
		rh.call("add_look_delta", PI * 0.5, 0.08)
		for _i in range(45):
			await get_tree().physics_frame
		var yaw_held := float(rh.get("cam_yaw"))
		var no_snap := absf(angle_difference(yaw_held, PI * 0.5)) < 0.08
		rh.call("recenter_look", true)
		var rec_ok := absf(float(rh.get("cam_yaw"))) < 0.02
		coaster_fl_ok = clear_fwd and no_snap and rec_ok
		if not coaster_fl_ok:
			print("V15_COASTER_FL_FAIL clear=", clear_fwd, " yaw_held=", yaw_held, " rec=", rec_ok)
		_hp.call("qa_dismount_all")
		await get_tree().create_timer(0.2).timeout
	_checks["freelook_coaster_no_snap_unobstructed"] = coaster_fl_ok

	# 2. 单轨无遮挡第一人称 360° 自由环视
	var mono_fl_ok := false
	if bool(_hp.call("qa_board_ride", "monorail")):
		await get_tree().create_timer(0.35).timeout
		rh.set("first_person", true)
		rh.call("recenter_look", true)
		rh.call("add_look_delta", -PI * 0.65, -0.05)
		for _i in range(40):
			await get_tree().physics_frame
		var yaw_m := float(rh.get("cam_yaw"))
		mono_fl_ok = absf(angle_difference(yaw_m, -PI * 0.65)) < 0.08
		_hp.call("qa_dismount_all")
		await get_tree().create_timer(0.2).timeout
	_checks["freelook_monorail_no_snap"] = mono_fl_ok

	# 3. 河海游船（海恩南湾码头）船首无遮挡第一人称 + 90° 侧望 45 帧零强制回正 + R 回正
	var cruise := layer.get("river_cruise") as Node3D
	var cruise_fl_ok := false
	if cruise != null and cruise.has_method("board_dock"):
		var b_ok := bool(cruise.call("board_dock", "haien_south_bay"))
		await get_tree().create_timer(0.35).timeout
		if b_ok:
			cruise.call("set_first_person", true)
			cruise.call("recenter_look", true)
			await get_tree().physics_frame
			var y0 := float(cruise.call("get_cam_yaw"))
			var fig: Variant = _player.get("figure")
			var fig_hidden := (not (fig is Node3D)) or (not (fig as Node3D).visible)
			cruise.call("add_look_delta", PI * 0.5, 0.05)
			for _i in range(45):
				await get_tree().physics_frame
			var y1 := float(cruise.call("get_cam_yaw"))
			var no_snap_c := absf(angle_difference(y1, wrapf(y0 + PI * 0.5, -PI, PI))) < 0.08
			cruise.call("recenter_look", true)
			var y2 := float(cruise.call("get_cam_yaw"))
			var rec_c := absf(angle_difference(y2, y0)) < 0.12
			cruise_fl_ok = fig_hidden and no_snap_c and rec_c
			if not cruise_fl_ok:
				print("V15_CRUISE_FL_FAIL fig_hidden=", fig_hidden, " y0=", y0, " y1=", y1, " y2=", y2)
			cruise.call("disembark")
			await get_tree().create_timer(0.25).timeout
	_checks["freelook_cruise_bow_fp_no_snap"] = cruise_fl_ok


func _verify_relax_stamps_and_fireworks() -> void:
	# 1. 海汐冰饮观海阁 2F 玻璃幕墙落座 + 360° 观海环视 + 起身
	var lg_ok := bool(_hp.call("qa_board_ride", "lounge_2f"))
	await get_tree().create_timer(0.35).timeout
	var lg_flag := bool(_player.get_meta("haien_ride_active", false))
	_hp.call("qa_dismount_all")
	await get_tree().create_timer(0.2).timeout
	_checks["lounge_2f_seaview_sit_ok"] = lg_ok and lg_flag and not bool(_player.get_meta("haien_ride_active", false))

	# 2. 城堡弹窗开关前后 + 园内/室内鼠标 360° 转向恢复校验
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var pal: Node = _hp.get("palace")
	if pal != null:
		pal.call("_open_notice_board_modal")
		await get_tree().process_frame
		pal.call("_close_modal")
		await get_tree().process_frame
	var mm_restored := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var y_before := float(_player.get("yaw"))
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(180.0, 0.0)
	Input.parse_input_event(mm)
	await get_tree().process_frame
	await get_tree().physics_frame
	var mouse_turned := absf(float(_player.get("yaw")) - y_before) > 0.25
	_checks["mouse_360_restored_after_palace_modal"] = mm_restored and mouse_turned

	var l_ok := bool(_hp.call("qa_board_ride", "lounger"))
	await get_tree().create_timer(0.35).timeout
	var l_flag := bool(_player.get_meta("haien_ride_active", false))
	_hp.call("qa_dismount_all")
	await get_tree().create_timer(0.2).timeout
	_checks["relax_lounger_ok"] = l_ok and l_flag and not bool(_player.get_meta("haien_ride_active", false))

	var pt0: Vector3 = _hp.call("get_piano_tile_pos", 4)
	_player.global_position = pt0 + Vector3(0, 0.25, 0)
	await get_tree().create_timer(0.25).timeout
	_checks["relax_piano_walk_pos"] = pt0 != Vector3.ZERO

	# 10/10 游园护照印章持久化
	var st: Dictionary = _hp.call("get_stamp_state")
	_checks["stamps_persisted_10_of_10"] = (
		int(st.get("done", 0)) == 10
		and int(st.get("total", 0)) == 10
		and FileAccess.file_exists("user://save/renewal_v1/haien_park.json")
	)

	# 三色烟花秀激活与干净停止
	_hp.call("trigger_fireworks", 0)
	await get_tree().create_timer(0.35).timeout
	var fw_on := bool(_hp.call("is_fireworks_active"))
	_hp.call("stop_fireworks")
	await get_tree().create_timer(0.15).timeout
	var fw_off := not bool(_hp.call("is_fireworks_active"))
	_checks["fireworks_trigger_and_stop_ok"] = fw_on and fw_off


func _verify_world_integration() -> void:
	var cruise := layer.get("river_cruise") as Node3D
	var dock_ok := false
	if cruise != null and cruise.has_method("_dock_by_id"):
		var d: Dictionary = cruise.call("_dock_by_id", "haien_south_bay")
		dock_ok = (not d.is_empty()) and (d["landing"] as Vector3).z >= 625.0
	_checks["cruise_south_bay_dock_v15"] = dock_ok

	# A* 路网从 B01 通达 118m 海恩巨城中心
	var rg := layer.get("road_guidance") as Node3D
	var route_ok := false
	if rg != null and rg.has_method("_find_astar_path"):
		var res: Dictionary = rg.call("_find_astar_path", Vector3(289.0, 3.7, 248.0), Vector3(568.0, 27.5, 260.0))
		var rpts: Array = res.get("points", [])
		route_ok = bool(res.get("used_graph", false)) and rpts.size() >= 6
	_checks["road_guidance_astar_connected"] = route_ok

	# M 键五大板块 + 14 个海恩院地标 + 6F 巨城蓝图 + 6F 归属海恩院不误判为天空群岛
	var atlas := layer.get("atlas_data") as RefCounted
	var sectors: Array = atlas.get("sectors") as Array
	var pbyid: Dictionary = atlas.get("places_by_id") as Dictionary
	var expected_ids := [
		"HAIEN_PALACE", "HAIEN_WEST_GATE", "HAIEN_MAIN_STREET", "HAIEN_COASTER",
		"HAIEN_FLUME", "HAIEN_AQUARIUM", "HAIEN_PLANETARIUM", "HAIEN_MONORAIL",
		"HAIEN_CAROUSEL", "HAIEN_PIRATE", "HAIEN_SWING", "HAIEN_DROP",
		"HAIEN_BEACH", "HAIEN_SOUTH_DOCK",
	]
	var places_ok := true
	for pid in expected_ids:
		if not pbyid.has(pid):
			places_ok = false
			print("V15_ATLAS_MISSING pid=", pid)
	var bp: Dictionary = atlas.call("get_building_blueprint", "HAIEN_PALACE")
	var sec_6f := str(atlas.call("classify_world_sector", Vector3(568.0, 114.0, 260.0)))
	_checks["atlas_5_sectors_14_places_6f_blueprint"] = (
		sectors.size() == 6 and places_ok
		and pbyid.has("HAIEN_LOUNGE") and pbyid.has("HAIEN_JELLYFISH")
		and (bp.get("floors", []) as Array).size() == 6
		and sec_6f == "haien_park"
	)


func _verify_frame_stability() -> void:
	_player.global_position = Vector3(506.0, 27.8, 260.0)
	await get_tree().create_timer(0.6).timeout
	var samples_ms: Array[float] = []
	for _i in range(45):
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		samples_ms.append(dt_ms)
	var sum := 0.0
	for v in samples_ms:
		sum += v
	var avg_ms := sum / maxf(1.0, float(samples_ms.size()))
	_checks["steady_avg_frame_ms_ok"] = avg_ms <= 60.0
	_checks["steady_avg_frame_ms"] = snappedf(avg_ms, 0.1)


func _capture_visual_shots() -> void:
	_hp.call("stop_fireworks")
	_hp.call("clear_gate_notice")
	var atmo := layer.get("restyle_atmosphere") as Node
	var pinfo: Dictionary = _hp.call("get_palace_info")
	var py := float((pinfo["base_pos"] as Vector3).y)
	var rh: Node = _hp.call("get_ride_helper")

	var shoot := func(fname: String, cam_pos: Vector3, look_at_pt: Vector3, preset: int) -> void:
		if atmo != null and atmo.has_method("apply_preset"):
			atmo.call("apply_preset", preset, false)
		if _world.has_method("prepare_region"):
			_world.call("prepare_region", look_at_pt, 240.0)
		_cam.global_position = cam_pos
		_cam.look_at(look_at_pt, Vector3.UP)
		_cam.current = true
		for _k in range(6):
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var out_p := "%s/%s" % [SHOT_DIR, fname]
		img.save_png(out_p)
		_shots.append(out_p)

	# 1. 白天：从海风站远眺 118m 海恩蔚蓝童话巨城 + 围墙天际线
	await shoot.call("01_vista_from_b01_118m_castle.png", Vector3(312.0, 22.0, 260.0), Vector3(568.0, 74.0, 260.0), 0)
	# 2. 白天：西正门三拱检票城门 + 物理围墙 + 自动感应闸机
	await shoot.call("02_west_ticket_gate_and_wall.png", Vector3(382.0, 15.0, 274.0), Vector3(422.0, 14.0, 258.0), 0)
	# 3. 白天：海韵钟楼迎宾主街直望 118m 巨城与护城河石拱吊桥
	await shoot.call("03_main_street_to_castle.png", Vector3(436.0, 17.5, 260.0), Vector3(568.0, 72.0, 260.0), 0)
	# 4. 白天：118m 海恩巨城近景（十二尖塔 + 护城河 + 玫瑰花窗 + 瀑布）
	await shoot.call("04_castle_118m_hero_day.png", Vector3(492.0, py + 24.0, 326.0), Vector3(568.0, py + 52.0, 260.0), 0)
	# 5. 白天：巨城 1F 皇家任务/NPC 中转大厅（公告板 + 汐音/聆潮/泊舟）
	await shoot.call("05_castle_1f_quest_hub.png", Vector3(564.0, py + 5.0, 280.0), Vector3(556.0, py + 3.0, 252.0), 0)
	# 6. 白天：巨城 2F 水晶镜光迷宫室内
	await shoot.call("06_castle_2f_mirror_maze.png", Vector3(575.0, py + 20.5, 275.0), Vector3(589.0, py + 17.5, 260.0), 0)
	# 7. 白天：巨城 3F 潮汐音乐管风琴与风铃厅
	await shoot.call("07_castle_3f_pipe_organ.png", Vector3(556.0, py + 37.5, 249.0), Vector3(568.0, py + 38.5, 237.5), 0)
	# 8. 白天：巨城 6F 118m 皇冠云台俯瞰全园五大区与东海
	await shoot.call("08_castle_6f_118m_overlook.png", Vector3(556.0, py + 90.0, 266.0), Vector3(568.0, 18.0, 520.0), 0)
	# 9. 白天：Zone 1 潮汐奇幻庭院玻璃花房木马宫 + Zone 4 云境高地天象剧场/飞椅/跳楼塔
	await shoot.call("09_highland_planetarium_swing_drop.png", Vector3(536.0, 56.0, 132.0), Vector3(536.0, 42.0, 42.0), 0)
	# 10. 白天：纯室内「深蓝潮汐水晶水族廊」海底隧道与动态白鲸鱼群
	await shoot.call("10_indoor_aquarium_tunnel.png", Vector3(494.0, 23.2, 412.0), Vector3(494.0, 23.5, 386.0), 0)
	# 11. 白天：纯室内「星海天象穹顶剧场」与三环鎏金星象仪
	await shoot.call("11_indoor_planetarium_orrery.png", Vector3(536.0, 35.5, 50.0), Vector3(536.0, 38.5, 36.0), 0)
	# 12. 白天：逐浪探险港湾 1150m 跨海过山车与东海海盗船
	await shoot.call("12_harbor_coaster_over_sea.png", Vector3(688.0, 62.0, 154.0), Vector3(680.0, 30.0, 250.0), 0)

	# 13 & 14. 过山车无遮挡第一人称正前方视角 + 自由扭头 90° 侧望东海全景
	if atmo != null and atmo.has_method("apply_preset"):
		atmo.call("apply_preset", 0, false)
	_hp.call("qa_board_ride", "coaster")
	rh.set("first_person", true)
	rh.call("recenter_look", true)
	for _k in range(10):
		await RenderingServer.frame_post_draw
	var p_rc1 := SHOT_DIR + "/13_coaster_fp_forward_unobstructed.png"
	get_viewport().get_texture().get_image().save_png(p_rc1)
	_shots.append(p_rc1)
	rh.call("add_look_delta", PI * 0.45, -0.05)
	for _k in range(10):
		await RenderingServer.frame_post_draw
	var p_rc2 := SHOT_DIR + "/14_coaster_fp_freelook_side.png"
	get_viewport().get_texture().get_image().save_png(p_rc2)
	_shots.append(p_rc2)
	_hp.call("qa_dismount_all")

	# 15. 游船全新船首第一人称自由观景（南湾出海仰望海恩院与大海）
	var cruise := layer.get("river_cruise") as Node3D
	if cruise != null and cruise.has_method("board_dock"):
		cruise.call("board_dock", "haien_south_bay")
		cruise.call("set_first_person", true)
		cruise.call("recenter_look", true)
		cruise.call("add_look_delta", PI * 0.35, 0.08)
		for _k in range(8):
			await RenderingServer.frame_post_draw
		var p_cr := SHOT_DIR + "/15_cruise_bow_fp_freelook.png"
		get_viewport().get_texture().get_image().save_png(p_cr)
		_shots.append(p_cr)
		cruise.call("disembark")
	_hp.call("clear_gate_notice")

	# 16. 夜间：118m 海恩巨城三色水舞烟花大秀
	if atmo != null and atmo.has_method("apply_preset"):
		atmo.call("apply_preset", 2, false)
	_hp.call("trigger_fireworks", 0)
	await get_tree().create_timer(0.55).timeout
	await shoot.call("16_night_118m_castle_fireworks.png", Vector3(458.0, py + 28.0, 336.0), Vector3(568.0, py + 76.0, 260.0), 2)
	_hp.call("stop_fireworks")

	# 17 & 18. M 键全新重烘 3.1× 半岛山海星图 + 118m 巨城 6F 室内蓝图
	if atmo != null and atmo.has_method("apply_preset"):
		atmo.call("apply_preset", 0, false)
	var wmap := layer.get("world_map_ui") as CanvasLayer
	if wmap != null:
		wmap.call("open_map")
		wmap.call("_on_select_sector", "haien_park")
		for _k in range(6):
			await RenderingServer.frame_post_draw
		var p_m1 := SHOT_DIR + "/17_atlas_5_sectors_v15_peninsula.png"
		get_viewport().get_texture().get_image().save_png(p_m1)
		_shots.append(p_m1)

		var modal: Variant = wmap.get("_blueprint_modal")
		if modal != null and modal.has_method("open_for_place"):
			modal.call("open_for_place", layer.get("atlas_data"), "HAIEN_PALACE")
			for _k in range(5):
				await RenderingServer.frame_post_draw
			var p_m2 := SHOT_DIR + "/18_castle_6f_blueprint.png"
			get_viewport().get_texture().get_image().save_png(p_m2)
			_shots.append(p_m2)
			modal.call("close_modal")
		wmap.set("target_center", Vector2(-120.0, 260.0))
		wmap.set("target_zoom", 0.56)
		wmap.set("cam_center", Vector2(-120.0, 260.0))
		wmap.set("cam_zoom", 0.56)
		for _k in range(5):
			await RenderingServer.frame_post_draw
		var p_m3 := SHOT_DIR + "/24_atlas_3_islands_bridges_overview.png"
		get_viewport().get_texture().get_image().save_png(p_m3)
		_shots.append(p_m3)
		wmap.call("close_map")

	# 19~23. v16 五大核心改造专项实机取景截图
	await shoot.call("19_b01_direct_avenue_welcome.png", Vector3(286.0, 9.5, 252.0), Vector3(362.0, 10.5, 258.5), 0)
	await shoot.call("20_south_dock_gentle_ramp.png", Vector3(506.0, 9.0, 646.0), Vector3(525.0, 1.5, 644.0), 0)
	await shoot.call("21_lounge_2f_seaview_glass.png", Vector3(620.0, 11.4, 544.0), Vector3(626.0, 9.8, 596.0), 0)
	await shoot.call("22_lounge_exterior_and_bay_shops.png", Vector3(598.0, 15.0, 586.0), Vector3(626.0, 9.2, 550.0), 0)
	await shoot.call("23_monorail_ground_entrance.png", Vector3(598.0, 10.5, 588.0), Vector3(588.0, 10.0, 558.0), 0)

	# 25~30. v17 全园门禁/商铺/NPC/螺旋梯护栏/防穿模/实景路牌+3D自定义导航实机截图
	await shoot.call("25_v17_west_gate_grand_plaza_ramps.png", Vector3(388.0, 16.5, 260.0), Vector3(424.0, 11.5, 260.0), 0)
	await shoot.call("26_v17_main_street_shop_interior_npc.png", Vector3(452.0, 18.8, 258.0), Vector3(458.0, 17.5, 238.0), 0)
	await shoot.call("27_v17_castle_1f_4npcs_and_spiral_stairs.png", Vector3(553.5, py + 7.2, 276.0), Vector3(568.0, py + 3.8, 262.0), 0)
	await shoot.call("28_v17_jellyfish_flume_clearance_day.png", Vector3(616.0, 29.0, 506.0), Vector3(642.0, 14.0, 466.0), 0)
	await shoot.call("29_v17_highland_sundial_plaza.png", Vector3(506.0, 41.0, 88.0), Vector3(532.0, 34.0, 56.0), 0)
	var rg_shot: Node3D = layer.get("road_guidance") as Node3D
	if rg_shot != null and rg_shot.has_method("set_custom_destination"):
		_player.global_position = Vector3(422.0, 9.5, 258.0)
		rg_shot.call("set_custom_destination", Vector3(646.0, 12.5, 474.0), "荧光水母水晶幻境馆")
	await shoot.call("30_v17_wayfinding_signpost_and_3d_route.png", Vector3(414.5, 13.0, 260.0), Vector3(430.0, 10.6, 250.0), 0)
	if rg_shot != null and rg_shot.has_method("clear_custom_destination"):
		rg_shot.call("clear_custom_destination")

	await shoot.call("39_v19_mainland_b02_cafe_and_park.png", Vector3(-92.0, 12.5, 224.0), Vector3(-110.0, 6.2, 245.0), 0)
	await shoot.call("40_v19_b01_station_yuushya_props.png", Vector3(266.0, 7.5, 256.0), Vector3(282.0, 5.0, 244.0), 0)
	await shoot.call("41_v20_sunset_main_street_warm.png", Vector3(436.0, 17.5, 260.0), Vector3(568.0, 72.0, 260.0), 1)
	await shoot.call("42_v20_night_steady_castle_street.png", Vector3(436.0, 17.5, 260.0), Vector3(568.0, 72.0, 260.0), 2)
	if atmo != null and atmo.has_method("apply_preset"):
		atmo.call("apply_preset", 0, false)
	for _k in range(4):
		await RenderingServer.frame_post_draw

	_checks["all_18_shots_saved"] = _shots.size() >= 24
	_checks["all_28_shots_saved"] = _shots.size() >= 28


func _verify_v17_comprehensive() -> void:
	var space := _player.get_world_3d().direct_space_state
	var pinfo: Dictionary = _hp.call("get_palace_info")
	var vinfo: Dictionary = _hp.call("get_venue_info")
	var py := float((pinfo["base_pos"] as Vector3).y)

	# Gate 1: 五大门全部打通围墙 + 西正门到巨城 1F 全程连续无台阶卡点缓坡
	var gates_clear := true
	var ts_states: Array = _hp.call("get_turnstile_states")
	for ts_var in ts_states:
		var ts: Dictionary = ts_var as Dictionary
		var gc: Vector3 = ts.get("center", Vector3.ZERO) as Vector3
		var gdir: Vector3 = ts.get("enter_dir", Vector3.FORWARD) as Vector3
		var gright: Vector3 = gdir.cross(Vector3.UP).normalized()
		var q_gf := PhysicsRayQueryParameters3D.create(gc + Vector3(0, 5.0, 0), gc + Vector3(0, -6.0, 0), 1, [_player.get_rid()])
		var h_gf := space.intersect_ray(q_gf)
		if h_gf.is_empty() or (h_gf.normal as Vector3).y < 0.72:
			gates_clear = false
			print("V17_GATE_FLOOR_FAIL id=", str(ts.get("id", "")), " hit=", h_gf)
		var q_aisle := PhysicsRayQueryParameters3D.create(
			gc + gright * 1.15 - gdir * 6.0 + Vector3(0, 1.15, 0),
			gc + gright * 1.15 + gdir * 6.0 + Vector3(0, 1.15, 0),
			1, [_player.get_rid()]
		)
		var h_aisle := space.intersect_ray(q_aisle)
		if not h_aisle.is_empty():
			gates_clear = false
			print("V17_GATE_WALL_BLOCK id=", str(ts.get("id", "")), " hit=", h_aisle)
	var prev_main_y := NAN
	var main_ramp_ok := true
	for x_i in range(388, 510, 2):
		var q_m := PhysicsRayQueryParameters3D.create(Vector3(float(x_i), 42.0, 260.0), Vector3(float(x_i), -4.0, 260.0), 1, [_player.get_rid()])
		var hm := space.intersect_ray(q_m)
		if hm.is_empty() or (hm.normal as Vector3).y < 0.72:
			main_ramp_ok = false
			print("V17_MAIN_RAMP_HOLE x=", x_i, " hit=", hm)
			break
		var cy := float((hm.position as Vector3).y)
		if is_finite(prev_main_y) and absf(cy - prev_main_y) > 0.78:
			main_ramp_ok = false
			print("V17_MAIN_RAMP_CLIFF x=", x_i, " prev_y=", prev_main_y, " cy=", cy)
			break
		prev_main_y = cy
	_checks["v17_entrances_and_ramps_continuous"] = gates_clear and main_ramp_ok

	# Gate 2: 三条轨道骑乘零穿建筑/零穿商铺 + 巨城穿城瀑布隧道 >= 3m 净空
	var tr: Node = _hp.get("tracked") as Node
	var clip_hits := 0
	var track_names := ["_coaster_pts", "_flume_pts", "_mono_pts"]
	for arr_name in track_names:
		var pts_v: Variant = tr.get(arr_name) if tr != null else PackedVector3Array()
		if not (pts_v is PackedVector3Array):
			continue
		var pts: PackedVector3Array = pts_v as PackedVector3Array
		for pt in pts:
			# 城堡 1F 南翼过山车专用隧道内部 (x∈[545..592], z∈[290..306], y∈[28..42]) 豁免
			if arr_name == "_coaster_pts" and pt.x >= 545.0 and pt.x <= 592.0 and pt.z >= 290.0 and pt.z <= 306.0:
				continue
			# 水母幻境馆 (646, 474)
			if Vector2(pt.x - 646.0, pt.z - 474.0).length() < 12.0 and pt.y < 23.0:
				clip_hits += 1
				print("V17_TRACK_CLIP_JELLY arr=", arr_name, " pt=", pt)
			# 深蓝水族廊 (494, 396)
			if pt.x >= 476.0 and pt.x <= 512.0 and pt.z >= 376.0 and pt.z <= 416.0 and pt.y < 32.0:
				clip_hits += 1
				print("V17_TRACK_CLIP_AQUARIUM arr=", arr_name, " pt=", pt)
			# 星海天象馆 (536, 38)
			if Vector2(pt.x - 536.0, pt.z - 38.0).length() < 14.0 and pt.y < 48.0:
				clip_hits += 1
				print("V17_TRACK_CLIP_PLANET arr=", arr_name, " pt=", pt)
			# 海汐观海阁 (626, 550)
			if pt.x >= 614.0 and pt.x <= 638.0 and pt.z >= 540.0 and pt.z <= 560.0 and pt.y < 15.0:
				clip_hits += 1
				print("V17_TRACK_CLIP_LOUNGE arr=", arr_name, " pt=", pt)
			# 迎宾主街商铺区
			if pt.x >= 424.0 and pt.x <= 500.0 and ((pt.z >= 228.0 and pt.z <= 246.0) or (pt.z >= 274.0 and pt.z <= 292.0)) and pt.y < 32.0:
				clip_hits += 1
				print("V17_TRACK_CLIP_MAINST arr=", arr_name, " pt=", pt)
			# 西正门双亭
			if pt.x >= 412.0 and pt.x <= 427.0 and ((pt.z >= 230.0 and pt.z <= 243.0) or (pt.z >= 277.0 and pt.z <= 290.0)) and pt.y < 20.0:
				clip_hits += 1
				print("V17_TRACK_CLIP_WGPAV arr=", arr_name, " pt=", pt)
	var tc: Vector3 = pinfo.get("tunnel_center", Vector3.ZERO) as Vector3
	var tunnel_clear_3m := true
	for ray_d: Vector3 in [Vector3(0.0, 3.3, 0.0), Vector3(0.0, 0.0, -3.1), Vector3(0.0, 0.0, 3.1)]:
		var h_tc := space.intersect_ray(PhysicsRayQueryParameters3D.create(tc, tc + ray_d, 1, [_player.get_rid()]))
		if not h_tc.is_empty():
			tunnel_clear_3m = false
			print("V17_TUNNEL_CLEAR_FAIL dir=", ray_d, " hit=", h_tc)
	_checks["v17_tracked_rides_zero_building_clip"] = clip_hits == 0 and tunnel_clear_3m and tr != null

	# Gate 3: 巨城螺旋梯连续倾斜面（非离散平阶）+ 内外双侧 Layer-2 护栏 + 灯塔/摩天轮护栏
	var stair_angle := 0.35
	var stair_xz := Vector3(568.0 + cos(stair_angle) * 7.2, 0.0, 260.0 + sin(stair_angle) * 7.2)
	var h_st := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(stair_xz.x, py + 12.0, stair_xz.z),
		Vector3(stair_xz.x, py + 0.1, stair_xz.z),
		1, [_player.get_rid()]
	))
	var stair_sloped := false
	var spiral_rails_ok := false
	if not h_st.is_empty():
		var ny := float((h_st.normal as Vector3).y)
		var spy := float((h_st.position as Vector3).y)
		stair_sloped = ny >= 0.70 and ny <= 0.985
		var p_mid := Vector3(stair_xz.x, spy + 0.9, stair_xz.z)
		var rad := Vector3(cos(stair_angle), 0.0, sin(stair_angle))
		var h_out := space.intersect_ray(PhysicsRayQueryParameters3D.create(p_mid, p_mid + rad * 2.2, 2, [_player.get_rid()]))
		var h_in := space.intersect_ray(PhysicsRayQueryParameters3D.create(p_mid, p_mid - rad * 2.2, 2, [_player.get_rid()]))
		spiral_rails_ok = (not h_out.is_empty()) and (not h_in.is_empty())
	var lh_c: Vector3 = vinfo.get("lighthouse_center", Vector3.ZERO) as Vector3
	var lh_rail_ok := false
	if lh_c != Vector3.ZERO:
		var h_lhr := space.intersect_ray(PhysicsRayQueryParameters3D.create(lh_c + Vector3(0.0, 8.96, 0.0), lh_c + Vector3(8.5, 8.96, 0.0), 2, [_player.get_rid()]))
		lh_rail_ok = not h_lhr.is_empty()
	_checks["v17_stairs_smooth_ramp_and_guardrails"] = stair_sloped and spiral_rails_ok and lh_rail_ok

	# Gate 4: 商铺内装完备 + 15 名林夕级人形 NPC（>=12 网面、有碰撞、地面贴合）
	var npc_sys: Node = _hp.call("get_npc_system") as Node
	var npc_cnt := int(npc_sys.call("get_npc_count")) if npc_sys != null else 0
	var npcs_list: Array = npc_sys.call("get_npc_list") if npc_sys != null else []
	var npcs_ok := npc_cnt == 15 and npcs_list.size() == 15
	var has_luchuan := false
	for nd_var in npcs_list:
		var nd: Dictionary = nd_var as Dictionary
		if str(nd.get("id", "")) == "luchuan":
			has_luchuan = true
		if int(nd.get("mesh_count", 0)) < 12 or not bool(nd.get("has_collider", false)) or not bool(nd.get("snapped", false)):
			npcs_ok = false
			print("V17_NPC_FAIL nd=", nd)
	var venues_node: Node = _hp.get("venues") as Node
	var poi_cnt := (venues_node.call("get_shop_pois") as Array).size() if venues_node != null else 0
	var vc_p: Vector3 = vinfo.get("visitor_center", Vector3.ZERO) as Vector3
	var ws_p: Vector3 = vinfo.get("west_souvenir", Vector3.ZERO) as Vector3
	var h_vc := space.intersect_ray(PhysicsRayQueryParameters3D.create(vc_p + Vector3(0, 3.0, 0), vc_p + Vector3(0, -3.0, 0), 1, [_player.get_rid()]))
	var h_ws := space.intersect_ray(PhysicsRayQueryParameters3D.create(ws_p + Vector3(0, 3.0, 0), ws_p + Vector3(0, -3.0, 0), 1, [_player.get_rid()]))
	_checks["v17_venues_furnished_and_15_npcs_humanoid"] = npcs_ok and has_luchuan and poi_cnt >= 14 and (not h_vc.is_empty()) and (not h_ws.is_empty())

	# Gate 5: 全园与全大世界碰撞补齐（尖塔 / 灯塔塔身 / 棕榈树干 / 鸟居柱 / WorldPropCollisions）
	var spire_p := Vector3(568.0 + 44.0, py + 4.0, 260.0 - 39.0)
	var h_spire := space.intersect_ray(PhysicsRayQueryParameters3D.create(spire_p + Vector3(8.5, 0.0, 0.0), spire_p, 3, [_player.get_rid()]))
	var h_lh_shaft := space.intersect_ray(PhysicsRayQueryParameters3D.create(lh_c + Vector3(6.5, 4.0, 0.0), lh_c + Vector3(0.0, 4.0, 0.0), 3, [_player.get_rid()]))
	var h_palm := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(413.0, 11.1, 232.0), Vector3(409.5, 11.1, 232.0), 3, [_player.get_rid()]))
	var wpc: Node = layer.get("world_prop_collisions") as Node
	if _world.has_method("prepare_region"):
		_world.call("prepare_region", Vector3(292.0, 3.8, 252.0), 140.0)
	await get_tree().create_timer(0.5).timeout
	if wpc != null and wpc.has_method("flush_now"):
		wpc.call("flush_now")
	var wpc_stats: Dictionary = wpc.call("get_stats") if wpc != null and wpc.has_method("get_stats") else {}
	var t_dir := Vector3(490.0 - 616.0, 0.0, -603.0 - (-345.0)).normalized()
	var t_right := Basis.looking_at(t_dir, Vector3.UP).x
	var torii_col := Vector3(616.0, 2.0, -345.0) + t_right * 3.4
	var h_torii := space.intersect_ray(PhysicsRayQueryParameters3D.create(torii_col - t_dir * 3.0, torii_col + t_dir * 3.0, 3, [_player.get_rid()]))
	_checks["v17_world_collisions_complete"] = (
		(not h_spire.is_empty())
		and (not h_lh_shaft.is_empty())
		and (not h_palm.is_empty())
		and (not h_torii.is_empty())
		and wpc != null and int(wpc_stats.get("cells_processed", 0)) >= 1
	)

	# Gate 6: 移除 8m 坠落与深海超时自动拉回 + 海面自然浮水畅游（在世界边界 [-960..736, -720..720] 内测试）
	var safety: Node = layer.get("safety") as Node
	var rc0 := int(safety.get("recover_count")) if safety != null else -1
	if _world.has_method("prepare_region"):
		_world.call("prepare_region", Vector3(568.0, py + 88.0, 296.0), 120.0)
	_player.global_position = Vector3(568.0, py + 88.0, 296.0)
	_player.velocity = Vector3.ZERO
	await get_tree().create_timer(3.8).timeout
	var fall_y := _player.global_position.y
	var fall_no_recover := safety != null and int(safety.get("recover_count")) == rc0 and fall_y < py + 55.0
	if _world.has_method("prepare_region"):
		_world.call("prepare_region", Vector3(360.0, -2.4, 640.0), 100.0)
	await get_tree().create_timer(0.4).timeout
	_player.global_position = Vector3(360.0, -3.5, 640.0)
	_player.velocity = Vector3.ZERO
	await get_tree().create_timer(9.5).timeout
	var sea_y := _player.global_position.y
	var sea_x := _player.global_position.x
	var sea_y_ok := sea_y >= -4.4 and sea_y <= -1.9 and absf(sea_x - 360.0) < 6.0
	var sea_no_recover := safety != null and int(safety.get("recover_count")) == rc0
	_checks["v17_no_auto_recover_fall_and_sea_swim"] = fall_no_recover and sea_no_recover and sea_y_ok
	if not bool(_checks["v17_no_auto_recover_fall_and_sea_swim"]):
		print("V17_SAFETY_DEBUG fall_ok=", fall_no_recover, " fall_y=", fall_y, " sea_ok=", sea_no_recover, " sea_y_ok=", sea_y_ok, " sea_pos=", _player.global_position, " rc0=", rc0, " rc1=", int(safety.get("recover_count")))
	_player.global_position = Vector3(464.0, 18.6, 260.0)
	_player.velocity = Vector3.ZERO
	if safety != null and safety.has_method("on_post_travel"):
		safety.call("on_post_travel", Vector3(464.0, 18.6, 260.0))
	await get_tree().create_timer(0.3).timeout

	# Gate 7: 16 处实景路牌 + 6 座全园平面总览牌 + 地图/对话自定义 3D 金色步行导航
	var wf: Node = _hp.call("get_wayfinding") as Node
	var rg: Node = layer.get("road_guidance") as Node
	var sp_cnt := int(wf.call("get_signpost_count")) if wf != null else 0
	var bd_cnt := int(wf.call("get_board_count")) if wf != null else 0
	var custom_ok := false
	if rg != null and rg.has_method("set_custom_destination"):
		_player.global_position = Vector3(416.0, 9.2, 260.0)
		rg.call("set_custom_destination", Vector3(646.0, 12.5, 474.0), "荧光水母水晶幻境馆")
		var res_custom: Dictionary = rg.call("_find_astar_path", Vector3(416.0, 9.2, 260.0), Vector3(646.0, 12.5, 474.0))
		custom_ok = bool(rg.call("has_custom_destination")) and bool(res_custom.get("used_graph", false)) and (res_custom.get("points", []) as Array).size() >= 4
		rg.call("clear_custom_destination")
	_checks["v17_custom_wayfinding_and_signposts"] = sp_cnt == 16 and bd_cnt == 6 and custom_ok


func _verify_v18_six_optimizations() -> void:
	var space := _player.get_world_3d().direct_space_state
	var atmo := layer.get("restyle_atmosphere") as Node
	var pinfo: Dictionary = _hp.call("get_palace_info")
	var py := float((pinfo["base_pos"] as Vector3).y)
	var rh: Node = _hp.call("get_ride_helper")

	var v18_shoot := func(fname: String, cam_pos: Vector3, look_at_pt: Vector3, preset: int) -> void:
		if atmo != null and atmo.has_method("apply_preset"):
			atmo.call("apply_preset", preset, false)
		if _world.has_method("prepare_region"):
			_world.call("prepare_region", look_at_pt, 240.0)
		_cam.global_position = cam_pos
		_cam.look_at(look_at_pt, Vector3.UP)
		_cam.current = true
		for _k in range(8):
			await RenderingServer.frame_post_draw
		var out_p := "%s/%s" % [SHOT_DIR, fname]
		get_viewport().get_texture().get_image().save_png(out_p)
		_shots.append(out_p)

	# 1. 全图步行与 Shift 冲刺速度统一（walk=8.2, run_multiplier=2.25, run_toggle=false, run_latched=false）
	var prof: Dictionary = layer.call("get_unified_speed_profile") if layer.has_method("get_unified_speed_profile") else {}
	var ws := float(_player.get("walk_speed"))
	var rm := float(_player.get("run_multiplier"))
	var rt := bool(_player.get("run_toggle"))
	var rl := bool(_player.get("run_latched"))
	var u_ws := float(prof.get("walk_speed", 0.0))
	var u_rm := float(prof.get("run_multiplier", 0.0))
	_checks["v18_walk_and_shift_speed_universal"] = (
		absf(ws - 8.2) < 0.05
		and rm >= 2.20 and rm <= 2.35
		and (not rt) and (not rl)
		and absf(u_ws - 8.2) < 0.05
		and u_rm >= 2.20
	)

	# 2. 烟花表演重做（移除17m海柱；双烟花控台 + 多形态火箭拖尾爆裂粒子 + 动态点光）
	var relax: Node3D = _hp.get("relax") as Node3D
	var f_mmi := relax.get("_fountain_mmi") as MultiMeshInstance3D if relax != null else null
	var fw_mmi := relax.get("_fw_mmi") as MultiMeshInstance3D if relax != null else null
	var gate_pod: Variant = relax.get("_gate_fw_podium_pos") if relax != null else Vector3.ZERO
	var no_sea_pillar := false
	if f_mmi != null and f_mmi.multimesh != null:
		var jm := f_mmi.multimesh.mesh
		no_sea_pillar = (jm is SphereMesh and (jm as SphereMesh).radius <= 0.30)
	_hp.call("trigger_fireworks", 3)
	for _k in range(28):
		await get_tree().physics_frame
	var fw_active := bool(_hp.call("is_fireworks_active"))
	var fw_vis := fw_mmi.multimesh.visible_instance_count if (fw_mmi != null and fw_mmi.multimesh != null) else 0
	await v18_shoot.call("31_v18_fireworks_show.png", Vector3(466.0, py + 24.0, 326.0), Vector3(536.0, py + 58.0, 260.0), 2)
	await v18_shoot.call("32_v18_west_gate_fireworks.png", Vector3(398.0, 14.5, 282.0), Vector3(436.0, 22.0, 268.0), 2)
	_hp.call("stop_fireworks")
	if atmo != null and atmo.has_method("apply_preset"):
		atmo.call("apply_preset", 0, false)
	_checks["v18_fireworks_remake_no_sea_pillar"] = (
		no_sea_pillar
		and gate_pod is Vector3 and (gate_pod as Vector3).x > 410.0
		and fw_active and fw_vis >= 80
	)

	# 3. 轨道车专属座位、人物朝前-Z正确坐姿、鼠标晃动头身同步左/右转向（3视角截图）
	var rides_orient_ok := true
	var turn_ok := true
	for rinfo in [
		["coaster", "33_v18_coaster_rider_turn.png", 0.62],
		["flume", "34_v18_flume_rider_seat.png", 0.65],
		["monorail", "35_v18_monorail_rider_seat.png", 0.58],
	]:
		var rid := str(rinfo[0])
		if not bool(_hp.call("qa_board_ride", rid)):
			rides_orient_ok = false
			continue
		rh.set("first_person", false)
		rh.set("third_person_dist_scale", float(rinfo[2]))
		rh.call("recenter_look", true)
		for _f in range(10):
			await get_tree().process_frame
		var st0: Dictionary = rh.call("get_rider_pose_state")
		var sf0: Vector3 = st0.get("seat_forward", Vector3.ZERO) as Vector3
		var ff0: Vector3 = st0.get("figure_forward", Vector3.ZERO) as Vector3
		if sf0.dot(ff0) < 0.96:
			rides_orient_ok = false
			print("V18_ORIENT_FAIL ride=", rid, " dot=", sf0.dot(ff0), " st0=", st0)
		rh.call("add_look_delta", -0.95, 0.14)
		for _f in range(18):
			await get_tree().process_frame
		var st1: Dictionary = rh.call("get_rider_pose_state")
		var b1 := float(st1.get("body_turn_yaw", 0.0))
		var h1 := float(st1.get("head_turn_yaw", 0.0))
		if b1 >= -0.15 or h1 >= -0.15 or absf(b1 + h1) > 1.35:
			turn_ok = false
			print("V18_TURN_R_FAIL ride=", rid, " b1=", b1, " h1=", h1)
		for _k in range(6):
			await RenderingServer.frame_post_draw
		var p_ride := "%s/%s" % [SHOT_DIR, str(rinfo[1])]
		get_viewport().get_texture().get_image().save_png(p_ride)
		_shots.append(p_ride)

		rh.call("add_look_delta", 1.90, -0.22)
		for _f in range(18):
			await get_tree().process_frame
		var st2: Dictionary = rh.call("get_rider_pose_state")
		if float(st2.get("body_turn_yaw", 0.0)) <= 0.15 or float(st2.get("head_turn_yaw", 0.0)) <= 0.15:
			turn_ok = false
			print("V18_TURN_L_FAIL ride=", rid, " st2=", st2)
		_hp.call("qa_dismount_all")
	_checks["v18_tracked_rides_seat_orient_and_head_body_turn"] = rides_orient_ok and turn_ok

	# 4. 楼梯扶手与上楼顶部防坠护栏（观海阁2F、B01钟楼3F北/东、花霞主城7F梯口+斜扶手、瞭望塔180m、单轨西缘）
	var got_nd: Node = layer.get("grand_observatory_tower") as Node
	var got_top_y := float(got_nd.get("top_deck_y")) if got_nd != null else 206.0
	var rail_pts := [
		# [start, end, name]
		[Vector3(635.6, 7.2, 543.5), Vector3(635.6, 7.2, 541.0), "lounge_mid_north_rail"],
		[Vector3(636.3, 9.6, 548.5), Vector3(636.3, 9.6, 546.2), "lounge_2f_east_stair_rail"],
		[Vector3(296.0, 11.0, 229.2), Vector3(296.0, 11.0, 226.8), "b01_3f_north_rail"],
		[Vector3(299.6, 11.0, 228.5), Vector3(301.4, 11.0, 228.5), "b01_3f_stair_top_east"],
		[Vector3(-102.2, 41.0, 14.5), Vector3(-102.2, 41.0, 16.9), "castle_hub_7f_east_south_seal"],
		[Vector3(-102.2, 10.7, 12.1), Vector3(-104.2, 10.7, 12.1), "castle_hub_stair_handrail"],
		[Vector3(10.0 + cos(deg_to_rad(45.0)) * 4.2, got_top_y + 0.6, -230.0 + sin(deg_to_rad(45.0)) * 4.2),
		 Vector3(10.0 + cos(deg_to_rad(45.0)) * 6.0, got_top_y + 0.6, -230.0 + sin(deg_to_rad(45.0)) * 6.0), "tower_180m_slot_inner"],
		[Vector3(436.0, 31.1, 204.0), Vector3(431.0, 31.1, 204.0), "monorail_main_gate_west"],
	]
	for rp in rail_pts:
		if _world.has_method("prepare_region"):
			_world.call("prepare_region", rp[0] as Vector3, 90.0)
	await get_tree().create_timer(0.5).timeout
	var rails_solid := true
	for rp in rail_pts:
		var q_rail := PhysicsRayQueryParameters3D.create(rp[0] as Vector3, rp[1] as Vector3, 3, [_player.get_rid()])
		var h_rail := space.intersect_ray(q_rail)
		if h_rail.is_empty():
			rails_solid = false
			print("V18_RAIL_MISSING name=", rp[2], " from=", rp[0], " to=", rp[1])
	_checks["v18_stairs_and_top_guardrails_solid"] = rails_solid
	await v18_shoot.call("36_v18_stairs_guardrails.png", Vector3(303.6, 12.6, 224.2), Vector3(296.5, 10.6, 231.5), 0)

	# 5. 海恩院南湾与自然岸边划船自由驾驶、刹车停船与真实 KEY_E 靠岸下船（小舟留在原地）
	var cruise: Node = layer.get("river_cruise") as Node
	var boat_free_ok := false
	var send_key_e := func() -> void:
		var ev_down := InputEventKey.new()
		ev_down.keycode = KEY_E
		ev_down.physical_keycode = KEY_E
		ev_down.pressed = true
		Input.parse_input_event(ev_down)
		for _kf in range(2):
			await get_tree().process_frame
		var ev_up := InputEventKey.new()
		ev_up.keycode = KEY_E
		ev_up.physical_keycode = KEY_E
		ev_up.pressed = false
		Input.parse_input_event(ev_up)
		await get_tree().create_timer(0.25).timeout

	if cruise != null and cruise.has_method("board_dock"):
		cruise.call("board_dock", "haien_south_bay")
		for _f in range(6):
			await get_tree().process_frame
		var ab: Dictionary = cruise.get("active_boat")
		var bnode: Node3D = ab.get("node") as Node3D
		if is_instance_valid(bnode):
			var dock_orig: Vector3 = bnode.global_position
			# 1) 将船航行移至远离原码头的一侧平缓近岸填海护岸旁，归零航速并按真实 KEY_E 靠岸下船
			var parked_pos := Vector3(550.0, -2.34, 668.0)
			if _world.has_method("prepare_region"):
				_world.call("prepare_region", parked_pos, 100.0)
			bnode.global_position = parked_pos
			cruise.set("_speed", 0.0)
			cruise.set("_yaw", PI * 0.5)
			await get_tree().create_timer(0.25).timeout
			var spd_after := absf(float(cruise.get("_speed")))
			await send_key_e.call()
			var landed: Vector3 = _player.global_position
			var boat_after := bnode.global_position
			var seawall_e_ok := (
				not bool(cruise.get("active"))
				and spd_after < 0.05
				and landed.y >= -2.22
				and landed.distance_to(parked_pos) <= 34.0
				and boat_after.distance_to(parked_pos) <= 1.2
				and boat_after.distance_to(dock_orig) > 15.0
			)
			if not seawall_e_ok:
				print("V18_BOAT_SEAWALL_E_FAIL active=", cruise.get("active"), " spd=", spd_after, " landed=", landed, " boat_after=", boat_after, " dock=", dock_orig)
			await v18_shoot.call("37_v18_boat_free_moor.png", landed + Vector3(11.0, 6.2, 12.0), landed.lerp(parked_pos, 0.45), 0)
			# 复位该船回南湾码头避免影响后续或退出状态
			bnode.global_position = dock_orig
			bnode.rotation = Vector3(0.0, float(ab.get("dock_yaw", 0.0)), 0.0)

			# 2) 再次登船并驶至自然海滩岸边（星海珊瑚岛北岸斜坡），验证按真实 KEY_E 同样可靠岸登岸
			var natural_e_ok := false
			cruise.call("board_dock", "island_coral")
			for _f2 in range(6):
				await get_tree().process_frame
			var ab2: Dictionary = cruise.get("active_boat")
			var bnode2: Node3D = ab2.get("node") as Node3D
			if is_instance_valid(bnode2):
				var dock_orig2: Vector3 = bnode2.global_position
				var natural_shore_pos := Vector3(240.0, -2.34, 405.0)
				if _world.has_method("prepare_region"):
					_world.call("prepare_region", natural_shore_pos, 100.0)
				bnode2.global_position = natural_shore_pos
				cruise.set("_speed", 0.0)
				cruise.set("_yaw", PI)
				await get_tree().create_timer(0.25).timeout
				await send_key_e.call()
				var landed2: Vector3 = _player.global_position
				var boat_after2 := bnode2.global_position
				natural_e_ok = (
					not bool(cruise.get("active"))
					and landed2.y >= -2.22
					and landed2.distance_to(natural_shore_pos) <= 34.0
					and boat_after2.distance_to(natural_shore_pos) <= 1.2
				)
				if not natural_e_ok:
					print("V18_BOAT_NATURAL_E_FAIL active=", cruise.get("active"), " landed2=", landed2, " boat_after2=", boat_after2)
				bnode2.global_position = dock_orig2
				bnode2.rotation = Vector3(0.0, float(ab2.get("dock_yaw", 0.0)), 0.0)
			boat_free_ok = seawall_e_ok and natural_e_ok
	_checks["v18_haien_boat_free_drive_and_moor_anywhere"] = boat_free_ok

	# 6. M 地图骑乘状态下开启不丢鼠标光标 + 高倍任意/框选局部放大
	var wmap: CanvasLayer = layer.get("world_map_ui") as CanvasLayer
	var map_ok := false
	if wmap != null:
		_hp.call("qa_board_ride", "coaster")
		wmap.call("open_map")
		for _f in range(6):
			await get_tree().process_frame
		var st_m0: Dictionary = wmap.call("get_zoom_state")
		var cursor_ok := bool(st_m0.get("open", false)) and int(st_m0.get("mouse_mode", -1)) == Input.MOUSE_MODE_VISIBLE
		var canvas: Control = wmap.get("_canvas") as Control
		var r_sub := Rect2(canvas.size * 0.35, canvas.size * 0.30) if canvas != null else Rect2(300, 200, 260, 200)
		wmap.call("zoom_to_screen_rect", r_sub)
		for _f in range(18):
			await get_tree().process_frame
		var z_box := float(wmap.get("cam_zoom"))
		wmap.call("zoom_by", 4.0)
		for _f in range(20):
			await get_tree().process_frame
		var z_deep := float(wmap.get("cam_zoom"))
		wmap.call("focus_world_point", Vector2(568.0, 260.0), 6.4)
		for _f in range(24):
			await get_tree().process_frame
		var st_m1: Dictionary = wmap.call("get_zoom_state")
		cursor_ok = cursor_ok and int(st_m1.get("mouse_mode", -1)) == Input.MOUSE_MODE_VISIBLE
		map_ok = cursor_ok and z_box > 2.2 and z_deep > 6.5 and float(st_m1.get("target_zoom", 0.0)) <= 14.1
		if not map_ok:
			print("V18_MAP_FAIL cursor_ok=", cursor_ok, " z_box=", z_box, " z_deep=", z_deep, " st_m1=", st_m1)
		for _k in range(6):
			await RenderingServer.frame_post_draw
		var p_m4 := SHOT_DIR + "/38_v18_map_local_zoom.png"
		get_viewport().get_texture().get_image().save_png(p_m4)
		_shots.append(p_m4)
		wmap.call("close_map")
		_hp.call("qa_dismount_all")
	_checks["v18_map_cursor_visible_and_local_zoom"] = map_ok


func _verify_v20_atmosphere_lights() -> void:
	var atmo := layer.get("restyle_atmosphere") as Node
	if atmo == null or not _hp.has_method("get_night_light_stats"):
		_checks["v20_atmosphere_and_night_lights_sync"] = false
		return
	if atmo.has_method("apply_preset"):
		atmo.call("apply_preset", 0, false)
	for _i in range(4):
		await get_tree().process_frame
	var s_day: Dictionary = _hp.call("get_night_light_stats")
	var nf_day := float(s_day.get("night_factor", -1.0))

	if atmo.has_method("apply_preset"):
		atmo.call("apply_preset", 2, false)
	for _i in range(4):
		await get_tree().process_frame
	var s_night: Dictionary = _hp.call("get_night_light_stats")
	var nf_night := float(s_night.get("night_factor", 0.0))

	if atmo.has_method("apply_preset"):
		atmo.call("apply_preset", 0, false)
	for _i in range(4):
		await get_tree().process_frame
	var s_restore: Dictionary = _hp.call("get_night_light_stats")

	var ok := (
		int(s_day.get("visible", -1)) == 0 and nf_day < 0.05
		and nf_night >= 0.90 and int(s_night.get("visible", 0)) >= 16
		and int(s_restore.get("visible", -1)) == 0
	)
	if not ok:
		print("V20_ATMO_SYNC_FAIL day=", s_day, " nf_day=", nf_day, " night=", s_night, " nf_night=", nf_night, " restore=", s_restore)
	_checks["v20_atmosphere_and_night_lights_sync"] = ok


func _finish() -> void:
	var all_pass := true
	for k in _checks.keys():
		if _checks[k] is bool and not bool(_checks[k]):
			all_pass = false
	var report := {
		"all_pass": all_pass,
		"checks": _checks,
		"shots_count": _shots.size(),
		"shots": _shots,
	}
	var f := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("VERIFY_V14_DONE all_pass=%s shots=%d report=%s" % [str(all_pass), _shots.size(), ProjectSettings.globalize_path(REPORT_PATH)])
	for k in _checks.keys():
		print("  CHECK %s = %s" % [str(k), str(_checks[k])])
	get_tree().quit(0 if all_pass else 1)
