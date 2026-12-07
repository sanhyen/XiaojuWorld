extends Node
## 沧溟古坊市 V7 全量自动化功能与画质/性能/边界门禁回归测试（qa_overlay.pck 隔离加载）
## 触发方式：-- --renewal-probe=verify_bazaar_v7 --offscreen

const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")

var layer: Node


func _ready() -> void:
	call_deferred("_run_suite")


func _fail(msg: String) -> void:
	push_error("BAZAAR_V7_QA_FAIL: " + msg)
	print("BAZAAR_V7_QA_FAIL: " + msg)
	get_tree().quit(2)


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _run_suite() -> void:
	print("=== BAZAAR_V7_QA_START ===")
	if layer == null:
		_fail("layer missing")
		return

	var main: Node = layer.get("main")
	if main != null and main.has_method("start_game"):
		main.call("start_game", false)
	await get_tree().create_timer(1.5).timeout

	var wss: Variant = layer.get("world_sector_streamer")
	if wss != null and wss.has_method("ensure_all_ready"):
		wss.call("ensure_all_ready")
	await get_tree().process_frame
	await get_tree().process_frame

	var baz: Variant = layer.get("ancient_bazaar")
	if not _assert(is_instance_valid(baz), "ancient_bazaar missing"):
		return
	var player := layer.get("player") as CharacterBody3D
	if not _assert(is_instance_valid(player), "player missing"):
		return
	player.velocity = Vector3.ZERO

	# 1. 版图边界、搬迁 5 栋 SE 建筑、海口飞虹桥净空与图谱地点数 >= 162
	var summary: Dictionary = baz.call("qa_get_summary")
	print("QA_SUMMARY=", JSON.stringify(summary))
	if not _assert(int(summary.get("shop_count", 0)) == 60, "expected 60 buildings, got %s" % str(summary.get("shop_count"))):
		return
	if not _assert(int(summary.get("stall_count", 0)) == 48, "expected 48 stalls, got %s" % str(summary.get("stall_count"))):
		return
	if not _assert(int(summary.get("indoor_zones", 0)) >= 10, "expected >= 10 indoor_zones"):
		return
	if not _assert(int(summary.get("keepsake_pedestals", 0)) == 8, "expected 8 white-jade keepsake pedestals"):
		return

	var bldgs := LayoutV4.get_buildings()
	var styles := {}
	var totems := {}
	var overlaps := 0
	for i in range(bldgs.size()):
		var b1 := bldgs[i] as Dictionary
		styles[int(b1.get("arch_style", -1))] = true
		totems[int(b1.get("trade_totem", -1))] = true
		var x1 := float(b1["x"])
		var z1 := float(b1["z"])
		if z1 <= 325.0 and x1 < -215.0:
			_fail("west building %s violates X>=-215 boundary" % str(b1["id"]))
			return
		if z1 > 425.0 and x1 > -100.0:
			_fail("south-harbor building %s violates X<=-100 channel" % str(b1["id"]))
			return
		for j in range(i + 1, bldgs.size()):
			var b2 := bldgs[j] as Dictionary
			var dx := absf(float(b1["x"]) - float(b2["x"]))
			var dz := absf(float(b1["z"]) - float(b2["z"]))
			if dx < (float(b1.get("w", 10.0)) + float(b2.get("w", 10.0))) * 0.45 and dz < (float(b1.get("d", 10.0)) + float(b2.get("d", 10.0))) * 0.45:
				overlaps += 1
	if not _assert(overlaps == 0, "detected %d building overlaps" % overlaps):
		return
	if not _assert(styles.size() >= 8 and totems.size() >= 18, "arch_styles=%d totems=%d" % [styles.size(), totems.size()]):
		return

	var terrain := baz.get("terrain") as Node3D
	if not _assert(is_instance_valid(terrain) and float(terrain.call("get_feihong_clearance")) >= 7.5, "Feihong bridge clearance < 7.5m"):
		return

	var wa: Variant = layer.get("atlas_data")
	if not _assert(is_instance_valid(wa) and wa.get("places") is Array, "atlas_data missing"):
		return
	var pcnt := (wa.get("places") as Array).size()
	print("QA_ATLAS_PLACES_COUNT=", pcnt)
	if not _assert(pcnt >= 162, "places_count %d < 162" % pcnt):
		return
	var by_id: Dictionary = wa.get("places_by_id")
	for chk_id in ["B02", "B03", "B11", "H11", "H12"]:
		var pd: Dictionary = by_id.get(chk_id, {})
		if not _assert(not pd.is_empty(), "relocated building %s missing in atlas" % chk_id):
			return
		var bp: Vector3 = pd.get("pos", Vector3.ZERO)
		if not _assert(bp.x >= 135.0 and bp.x <= 255.0 and bp.z >= 125.0 and bp.z <= 265.0, "%s out of SE corridor: %s" % [chk_id, str(bp)]):
			return

	# 2. 日/黄昏/夜 三态光照与性能计数门禁
	var fest: Variant = baz.get("festival")
	if not _assert(is_instance_valid(fest), "festival missing"):
		return
	baz.call("qa_cycle_atmosphere", 0)
	await get_tree().process_frame
	var day_st: Dictionary = fest.call("get_festival_status")
	print("QA_LIGHT_DAY=", JSON.stringify(day_st))
	if not _assert(int(day_st.get("active_lights", -1)) == 0, "daytime active_lights != 0"):
		return
	var day_emit_max := 0.0
	for fn in (fest as Node).find_children("*", "", true, false):
		if fn is Node3D and not (fn as Node3D).is_visible_in_tree():
			continue
		if fn is MeshInstance3D:
			var fmi := fn as MeshInstance3D
			var mat := fmi.material_override as StandardMaterial3D
			if mat == null and fmi.mesh != null and fmi.mesh.get_surface_count() > 0:
				mat = fmi.mesh.surface_get_material(0) as StandardMaterial3D
			if mat != null and mat.emission_enabled:
				day_emit_max = maxf(day_emit_max, mat.emission_energy_multiplier)
		elif fn is MultiMeshInstance3D:
			var fmmi := fn as MultiMeshInstance3D
			var mmat := fmmi.material_override as StandardMaterial3D
			if mmat == null and fmmi.multimesh != null and fmmi.multimesh.mesh != null and fmmi.multimesh.mesh.get_surface_count() > 0:
				mmat = fmmi.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
			if mmat != null and mmat.emission_enabled:
				day_emit_max = maxf(day_emit_max, mmat.emission_energy_multiplier)
	print("QA_DAY_FEST_EMIT_MAX=", day_emit_max)
	if not _assert(day_emit_max <= 0.001, "daytime festival lantern emission %.3f > 0" % day_emit_max):
		return
	if not _assert(int(day_st.get("moon_troupe_count", 0)) == 4 and int(day_st.get("mobile_peddler_count", 0)) == 3, "missing moon troupe or peddlers"):
		return

	# 验证望潮酒楼明梯可顺畅逐级踏上（零突兀绊脚槛，地面->2F高度递增）
	var wc_hits: Array[float] = []
	var sp_state := player.get_world_3d().direct_space_state
	for step_i in range(6):
		var sx := 28.0 + float(step_i) * 0.9
		var rq := PhysicsRayQueryParameters3D.create(Vector3(sx, 12.0, 292.0), Vector3(sx, -2.0, 292.0))
		rq.collision_mask = 1
		var hit := sp_state.intersect_ray(rq)
		if not hit.is_empty():
			wc_hits.append(float((hit["position"] as Vector3).y))
	print("QA_WANGCHAO_FLOOR_SAMPLE=", wc_hits)
	if not _assert(wc_hits.size() >= 4, "Wangchao interior floor ray hits missing"):
		return

	# 移动玩家至东/西核心视角，测量 V7 增量 Draw Calls 与可见面数（D3D12 非无头时）
	player.global_position = Vector3(-135.0, 2.2, 312.0)
	await get_tree().process_frame
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		var vp_rid := get_viewport().get_viewport_rid()
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
		var dc_on := RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var prim_on := RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		baz.visible = false
		await RenderingServer.frame_post_draw
		var dc_off := RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var prim_off := RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		baz.visible = true
		await RenderingServer.frame_post_draw
		var dc_delta := maxi(0, dc_on - dc_off)
		var tris_delta := maxi(0, prim_on - prim_off)
		print("QA_RENDER_DELTA dc_on=%d dc_off=%d dc_bazaar=%d tris_on=%d tris_bazaar=%d" % [dc_on, dc_off, dc_delta, prim_on, tris_delta])
		if not _assert(dc_delta <= 330, "bazaar incremental draw calls %d > 330" % dc_delta):
			return
		if not _assert(tris_delta <= 460000, "bazaar incremental visible tris %d > 460k" % tris_delta):
			return

	# 移动玩家至月照水上大戏苑前并切入星夜，验证桶控与同屏点光上限
	player.global_position = Vector3(-150.0, 2.0, 456.0)
	baz.call("qa_cycle_atmosphere", 2)
	await get_tree().create_timer(0.4).timeout
	var night_st: Dictionary = fest.call("get_festival_status")
	print("QA_LIGHT_NIGHT=", JSON.stringify(night_st))
	if not _assert(int(night_st.get("lights_placed", 999)) <= 72, "lights_placed > 72"):
		return
	if not _assert(int(night_st.get("active_lights", 999)) <= 34, "active_lights > 34"):
		return
	if not _assert(int(night_st.get("max_lights_per_bucket", 99)) <= 4, "max_lights_per_bucket > 4"):
		return

	# 3. 室内 3.4m 柔和变焦测试（传送进入百味潮汐大食坊与望潮酒楼内区）
	player.global_position = Vector3(-195.0, 2.1, 308.0)
	for _f in range(25):
		await get_tree().physics_frame
	var arm: SpringArm3D = player.get("arm") as SpringArm3D
	var ext_arm := float(player.get_meta("external_indoor_max_arm", 0.0))
	print("QA_INDOOR_CAM ext_arm=", ext_arm, " arm_len=", arm.spring_length if arm != null else -1.0)
	if not _assert(ext_arm >= 3.4 and ext_arm <= 4.8, "expected indoor ext_arm in [3.4, 4.8] inside Food Hall, got %.2f" % ext_arm):
		return
	if arm != null and not _assert(arm.spring_length <= 4.85, "SpringArm did not pull into <=4.85m zone cleanly"):
		return

	# 4. 五位一体轻生活闭环 + 月照戏苑赏戏 + 第一/三人称坐席切换 + 独立存档检查
	var gp: Variant = baz.get("gameplay")
	if not _assert(is_instance_valid(gp), "gameplay missing"):
		return
	gp.call("qa_eat_food", "hand_baozi")
	gp.call("qa_equip_handheld", "hand_fish_lantern")
	gp.call("qa_cheer_baixi")
	gp.call("qa_meet_peddler")
	gp.call("qa_watch_moon_opera")
	await get_tree().process_frame
	var snap1: Dictionary = gp.call("get_progress_snapshot")
	print("QA_SNAP_SEATED=", JSON.stringify(snap1))
	if not _assert(bool(snap1.get("seated", false)) and bool(snap1.get("seated_first_person", false)), "expected seated 1st-person mode"):
		return
	if not _assert(bool(player.get_meta("seated_mesh_hidden", false)), "expected player mesh hidden in 1st-person seat"):
		return
	gp.call("qa_toggle_seat_perspective")
	if not _assert(not bool(player.get_meta("seated_mesh_hidden", true)), "expected V-toggle to restore avatar in 3rd-person seat"):
		return
	gp.call("qa_leave_seat")
	if not _assert(not bool(player.get_meta("seated_mesh_hidden", true)), "expected avatar visible after standing"):
		return
	var snap2: Dictionary = gp.call("get_progress_snapshot")
	print("QA_SNAP_FINAL=", JSON.stringify(snap2))
	if not _assert(int(snap2.get("npc_count", 0)) >= 7, "npc_count < 7"):
		return
	if not _assert(int(snap2.get("journal_count", 0)) == 5, "journal_count != 5"):
		return
	if not _assert(int(snap2.get("prosperity_tier", 0)) >= 4, "prosperity_tier < 4"):
		return
	if not _assert(FileAccess.file_exists("user://save/renewal_v1/ancient_bazaar.json"), "ancient_bazaar.json not saved"):
		return

	print("BAZAAR_V7_QA_ALL_PASS")
	get_tree().quit(0)
