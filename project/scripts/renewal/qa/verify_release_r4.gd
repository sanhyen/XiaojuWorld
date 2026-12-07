extends RefCounted
## Opaque-Box E2E Tests for R4 (Quest Commission Loop & Real-Road Golden Arrow Guidance)
## Tier 1: 7 structured checks + 10 task probes | Tier 2: 6 boundary checks

const CHAPTER_IDS := ["prologue", "ch1_wheel", "ch2_islands", "ch3_fairy", "ch4_finale"]
const DELIVERY_IDS := ["del_station_forest", "del_station_wheel", "del_station_coral", "del_wheel_fairy", "del_coral_cliff"]


func get_manifest() -> Array[Dictionary]:
	return [
		{"id": "R4-T1-01", "req": "R4", "tier": 1, "desc": "NPC commission card + accept button + banner + AudioStreamWAV chime + guidance active"},
		{"id": "R4-T1-02", "req": "R4", "tier": 1, "desc": "J Journal 可接取/进行中/已完成 tabs & switch across 5 chapters + 5 deliveries"},
		{"id": "R4-T1-03", "req": "R4", "tier": 1, "desc": "Step-advance banner & dynamic re-targeting"},
		{"id": "R4-T1-04", "req": "R4", "tier": 1, "desc": "Real-road golden flowing arrows MultiMeshInstance3D snapped to rebuilt_road_corridors"},
		{"id": "R4-T1-05", "req": "R4", "tier": 1, "desc": "Cyan intermediate/bridge/dock vs gold starlight target + distance label"},
		{"id": "R4-T1-06", "req": "R4", "tier": 1, "desc": "KEY_N guidance toggle hides/restores 3D arrows & markers"},
		{"id": "R4-T1-07", "req": "R4", "tier": 1, "desc": "CompassMinimap & WorldMapUI dashed guidance line sync"},
		{"id": "R4-T2-01", "req": "R4", "tier": 2, "desc": "Decline/defer & pre-accept step trigger non-auto-accept safety"},
		{"id": "R4-T2-02", "req": "R4", "tier": 2, "desc": "Switching across all 5 chapters & 5 deliveries (10 tasks)"},
		{"id": "R4-T2-03", "req": "R4", "tier": 2, "desc": "Cross-river arch bridge A* routing"},
		{"id": "R4-T2-04", "req": "R4", "tier": 2, "desc": "Cross-sea 星潮连桥 routing (suhe <-> haiyin)"},
		{"id": "R4-T2-05", "req": "R4", "tier": 2, "desc": "Ground-to-sky ch4_finale sky_entry dock routing"},
		{"id": "R4-T2-06", "req": "R4", "tier": 2, "desc": "KEY_N blocked in WorldMapUI search LineEdit & PhotoCamera"},
	]


func run(runner: SceneTree) -> void:
	if not runner.req_enabled("R4"):
		return
	if runner.tier_enabled(1):
		await _run_tier1(runner)
	if runner.tier_enabled(2):
		await _run_tier2(runner)


func _collect_all_text(node: Node, out: Array[String]) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is Label:
		out.append((node as Label).text)
	elif node is RichTextLabel:
		out.append((node as RichTextLabel).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		_collect_all_text(c, out)


func _find_accept_button(node: Node) -> Button:
	if node == null or not is_instance_valid(node):
		return null
	if node is Button:
		var b := node as Button
		if b.is_visible_in_tree() and ("接受任务" in b.text or "✦ 接受" in b.text):
			return b
	for c in node.get_children():
		var hit := _find_accept_button(c)
		if hit != null:
			return hit
	return null


func _min_dist_to_roads(pt: Vector3, corridors: Array) -> float:
	var best := 1e9
	for c in corridors:
		var pts: Variant = c.get("points") if c is Dictionary else null
		if not (pts is Array):
			continue
		for p in (pts as Array):
			if p is Vector3:
				var d := Vector2(pt.x - (p as Vector3).x, pt.z - (p as Vector3).z).length()
				if d < best:
					best = d
	return best


func _run_tier1(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R4 TIER 1] Quest Loop & Road Guidance ---")
	var layer: Node = runner.call("find_layer")
	var world: Node = runner.call("get_world")
	var story: Node = layer.get("npc_story") as Node if layer != null else null
	var sui: CanvasLayer = layer.get("story_ui") as CanvasLayer if layer != null else null
	var rg: Node = layer.get("road_guidance") as Node if layer != null else null

	# R4-T1-01: NPC commission confirmation card + ✦ 接受任务 + chime + guidance active
	var t1 := Time.get_ticks_msec()
	var card_ok := false
	var detail1 := {}
	if story != null and sui != null:
		await runner.call("prepare_region", Vector3(-416.0, 4.2, 268.0), true, 8)
		story.call("open_npc_dialogue", "azhe")
		await runner.call("wait_frames", 8)
		var ui_texts: Array[String] = []
		_collect_all_text(sui, ui_texts)
		var joined := " | ".join(ui_texts)
		var accept_btn := _find_accept_button(sui)
		var has_card := ("接受任务" in joined) and (accept_btn != null)
		var audio_found := false
		for n in story.find_children("*", "AudioStreamPlayer", true, false) + sui.find_children("*", "AudioStreamPlayer", true, false):
			var asp := n as AudioStreamPlayer
			if asp.stream is AudioStreamWAV:
				audio_found = true
				break
		var accepted_ok := false
		var guidance_active := false
		if accept_btn != null:
			accept_btn.emit_signal("pressed")
			await runner.call("wait_frames", 8)
			var st: Variant = story.get("_state")
			if st is Dictionary and (st as Dictionary).get("chapters") is Dictionary:
				var ch1: Dictionary = ((st as Dictionary)["chapters"] as Dictionary).get("ch1_wheel", {})
				accepted_ok = bool(ch1.get("accepted", false))
			if story.has_method("get_active_guidance_state"):
				var gs: Variant = story.call("get_active_guidance_state")
				guidance_active = (gs is Dictionary) and bool((gs as Dictionary).get("active", false))
		if sui.has_method("is_dialogue_visible") and bool(sui.call("is_dialogue_visible")):
			sui.call("close_dialogue")
		card_ok = has_card and audio_found and accepted_ok and guidance_active
		detail1 = {
			"has_commission_card": has_card,
			"has_wav_chime": audio_found,
			"accepted_ok": accepted_ok,
			"guidance_active": guidance_active,
		}
	runner.call("record_check", "R4-T1-01", "R4", 1, card_ok, detail1, true, Time.get_ticks_msec() - t1)

	# R4-T1-02: J Journal 可接取 / 进行中 / 已完成 tabs & task probes
	var t2 := Time.get_ticks_msec()
	var j_ok := false
	var detail2 := {}
	if sui != null and story != null:
		await runner.call("tap_key", KEY_J, true)
		await runner.call("wait_frames", 8)
		var j_open := bool(sui.call("is_journal_open")) if sui.has_method("is_journal_open") else false
		var j_texts: Array[String] = []
		_collect_all_text(sui, j_texts)
		var j_joined := " | ".join(j_texts)
		var has_groups := ("可接取" in j_joined) and ("进行中" in j_joined) and ("已完成" in j_joined)
		# Check all 10 tasks appear across Journal / story snapshot
		var snap: Dictionary = story.call("get_journal_snapshot") if story.has_method("get_journal_snapshot") else {}
		var ch_cnt := (snap.get("chapters", []) as Array).size()
		var del_cnt := (snap.get("deliveries", []) as Array).size()
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 5)
		j_ok = j_open and has_groups and ch_cnt == 5 and del_cnt == 5
		detail2 = {"j_open": j_open, "has_groups": has_groups, "chapters": ch_cnt, "deliveries": del_cnt}
	runner.call("record_check", "R4-T1-02", "R4", 1, j_ok, detail2, true, Time.get_ticks_msec() - t2)

	# R4-T1-03: Step-advance banner & dynamic re-targeting
	var t3 := Time.get_ticks_msec()
	var step_ok := false
	var detail3 := {}
	if story != null and story.has_method("get_active_guidance_state"):
		# Ensure ch2_islands accepted and track it, then advance visit_suhe -> check_fireflies
		if story.has_method("accept_chapter"):
			story.call("accept_chapter", "ch2_islands")
		if story.has_method("set_active_tracked_quest"):
			story.call("set_active_tracked_quest", "ch2_islands")
		await runner.call("wait_frames", 6)
		var gs_before: Dictionary = story.call("get_active_guidance_state")
		var wps_before: Array = gs_before.get("waypoints", [])
		var t_before := str(wps_before[-1].get("pos", "")) if not wps_before.is_empty() else ""
		story.call("_mark_step_done", "ch2_islands", "visit_suhe")
		story.call("_mark_step_done", "ch2_islands", "check_fireflies")
		if story.has_method("refresh_guidance"):
			story.call("refresh_guidance")
		await runner.call("wait_frames", 6)
		var gs_after: Dictionary = story.call("get_active_guidance_state")
		var wps_after: Array = gs_after.get("waypoints", [])
		var t_after := str(wps_after[-1].get("pos", "")) if not wps_after.is_empty() else ""
		step_ok = bool(gs_after.get("active", false)) and (not t_after.is_empty()) and (t_before != t_after)
		detail3 = {"before_target": t_before, "after_target": t_after}
	runner.call("record_check", "R4-T1-03", "R4", 1, step_ok, detail3, true, Time.get_ticks_msec() - t3)

	# R4-T1-04: Real-road golden flowing arrows snapped to rebuilt_road_corridors
	var t4 := Time.get_ticks_msec()
	var arrow_ok := false
	var detail4 := {}
	if story != null and rg != null and world != null:
		await runner.call("prepare_region", Vector3(289.2, 3.7, 247.4), true, 8)
		story.call("start_delivery", "del_station_wheel")
		await runner.call("wait_frames", 12)
		var corridors: Array = world.get_meta("rebuilt_road_corridors") if world.has_meta("rebuilt_road_corridors") else []
		var rpts: Array = rg.call("get_active_route_points") if rg.has_method("get_active_route_points") else []
		var mmis := rg.find_children("*", "MultiMeshInstance3D", true, false)
		var mm_cnt := 0
		for mn in mmis:
			var mmi := mn as MultiMeshInstance3D
			if mmi != null and mmi.multimesh != null and mmi.is_visible_in_tree():
				mm_cnt += mmi.multimesh.visible_instance_count
		var max_road_err := 0.0
		for i in range(mini(rpts.size(), 30)):
			var idx := int(float(i) / float(maxi(1, mini(rpts.size(), 30))) * float(rpts.size()))
			var pt := rpts[idx] as Vector3
			var d := _min_dist_to_roads(pt, corridors)
			max_road_err = maxf(max_road_err, d)
		arrow_ok = (rpts.size() >= 6) and (mm_cnt >= 4) and (not corridors.is_empty()) and (max_road_err <= 8.0)
		detail4 = {"route_pts": rpts.size(), "mm_visible": mm_cnt, "max_road_dist": snappedf(max_road_err, 0.05)}
	runner.call("record_check", "R4-T1-04", "R4", 1, arrow_ok, detail4, true, Time.get_ticks_msec() - t4)

	# R4-T1-05: Cyan intermediate/bridge/dock vs gold starlight target + distance label
	var t5 := Time.get_ticks_msec()
	var markers_ok := false
	var detail5 := {}
	if rg != null and rg.has_method("get_active_markers"):
		var mk: Array = rg.call("get_active_markers")
		var has_target := false
		var has_dist_lbl := false
		for m in mk:
			if typeof(m) == TYPE_DICTIONARY and str(m.get("kind", "")) == "target":
				has_target = true
		for lbl in rg.find_children("*", "Label3D", true, false):
			var ltxt := (lbl as Label3D).text
			if "m" in ltxt and ltxt.length() >= 2:
				has_dist_lbl = true
				break
		markers_ok = has_target and has_dist_lbl
		detail5 = {"marker_count": mk.size(), "has_target": has_target, "has_dist_lbl": has_dist_lbl}
	runner.call("record_check", "R4-T1-05", "R4", 1, markers_ok, detail5, true, Time.get_ticks_msec() - t5)

	# R4-T1-06: KEY_N guidance toggle
	var t6 := Time.get_ticks_msec()
	var n_ok := false
	var detail6 := {}
	if story != null and story.has_method("is_guidance_enabled") and rg != null:
		var before_n := bool(story.call("is_guidance_enabled"))
		await runner.call("tap_key", KEY_N, true)
		await runner.call("wait_frames", 6)
		var off_n := bool(story.call("is_guidance_enabled"))
		var mmis2 := rg.find_children("*", "MultiMeshInstance3D", true, false)
		var hidden_3d := true
		for mn2 in mmis2:
			if (mn2 as CanvasItem) != null or (mn2 is Node3D and (mn2 as Node3D).is_visible_in_tree()):
				if mn2 is Node3D and (mn2 as Node3D).is_visible_in_tree():
					hidden_3d = false
		await runner.call("tap_key", KEY_N, true)
		await runner.call("wait_frames", 6)
		var on_n := bool(story.call("is_guidance_enabled"))
		var shown_3d := false
		for mn3 in mmis2:
			if mn3 is Node3D and (mn3 as Node3D).is_visible_in_tree():
				shown_3d = true
				break
		n_ok = before_n and (not off_n) and hidden_3d and on_n and shown_3d
		detail6 = {"before": before_n, "off": off_n, "hidden_3d": hidden_3d, "restored": on_n and shown_3d}
	runner.call("record_check", "R4-T1-06", "R4", 1, n_ok, detail6, true, Time.get_ticks_msec() - t6)

	# R4-T1-07: CompassMinimap & WorldMapUI dashed guidance sync
	var t7 := Time.get_ticks_msec()
	var cmm: CanvasLayer = layer.get("compass_minimap") as CanvasLayer if layer != null else null
	var wmap: CanvasLayer = layer.get("world_map_ui") as CanvasLayer if layer != null else null
	var sync_ok := false
	if cmm != null and wmap != null and rg != null and rg.has_method("get_active_route_points"):
		var ov: Variant = cmm.get("_overlay")
		var cv: Variant = wmap.get("_canvas")
		var cmm_has := cmm.has_method("_draw_guidance_route") or (ov is Object and (ov as Object).has_method("_draw_guidance_route")) or str(cmm.get_script().source_code).contains("get_active_route_points")
		var wmap_has := wmap.has_method("_draw_guidance_route") or (cv is Object and (cv as Object).has_method("_draw_guidance_route")) or str(wmap.get_script().source_code).contains("get_active_route_points")
		var pts_on := not (rg.call("get_active_route_points") as Array).is_empty()
		sync_ok = cmm_has and wmap_has and pts_on
	runner.call("record_check", "R4-T1-07", "R4", 1, sync_ok, {"sync_ok": sync_ok}, true, Time.get_ticks_msec() - t7)
	runner.call("reset_player_state")


func _run_tier2(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R4 TIER 2] Quest & Pathfinding Boundary Cases ---")
	var layer: Node = runner.call("find_layer")
	var story: Node = layer.get("npc_story") as Node if layer != null else null
	var sui: CanvasLayer = layer.get("story_ui") as CanvasLayer if layer != null else null
	var rg: Node = layer.get("road_guidance") as Node if layer != null else null
	var wmap: CanvasLayer = layer.get("world_map_ui") as CanvasLayer if layer != null else null
	var pc: CanvasLayer = layer.get("photo_camera") as CanvasLayer if layer != null else null

	# R4-T2-01: Decline/defer & pre-accept step trigger non-auto-accept safety
	var t1 := Time.get_ticks_msec()
	var safety_ok := false
	var detail1 := {}
	if story != null and sui != null:
		var st: Dictionary = story.get("_state")
		var chs: Dictionary = st.get("chapters", {})
		if chs.has("ch3_fairy"):
			(chs["ch3_fairy"] as Dictionary)["accepted"] = false
			((chs["ch3_fairy"] as Dictionary).get("steps", {}) as Dictionary)["talk_qinglan"] = false
			((chs["ch3_fairy"] as Dictionary).get("steps", {}) as Dictionary)["photo_fairy"] = false
		await runner.call("prepare_region", Vector3(-664.0, 4.2, 310.0), true, 6)
		story.call("open_npc_dialogue", "qinglan")
		await runner.call("wait_frames", 6)
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 5)
		var after_esc := bool((chs.get("ch3_fairy", {}) as Dictionary).get("accepted", true))
		# Trigger step progress BEFORE accepting ch3_fairy
		story.call("_mark_step_done", "ch3_fairy", "photo_fairy")
		var after_step := bool((chs.get("ch3_fairy", {}) as Dictionary).get("accepted", true))
		safety_ok = (not after_esc) and (not after_step)
		detail1 = {"accepted_after_esc": after_esc, "accepted_after_pre_step": after_step}
	runner.call("record_check", "R4-T2-01", "R4", 2, safety_ok, detail1, true, Time.get_ticks_msec() - t1)

	# R4-T2-02: Switching across all 5 chapters & 5 deliveries (10 tasks)
	var t2 := Time.get_ticks_msec()
	var all_10_ok := false
	var task_results := {}
	if story != null and rg != null and story.has_method("set_active_tracked_quest") and rg.has_method("get_active_route_points"):
		all_10_ok = true
		for cid in CHAPTER_IDS:
			story.call("set_active_tracked_quest", cid)
			await runner.call("wait_frames", 4)
			var pts: Array = rg.call("get_active_route_points")
			task_results[cid] = pts.size()
			if pts.size() < 2:
				all_10_ok = false
		for did in DELIVERY_IDS:
			story.call("start_delivery", did)
			await runner.call("wait_frames", 4)
			var pts2: Array = rg.call("get_active_route_points")
			task_results[did] = pts2.size()
			if pts2.size() < 2:
				all_10_ok = false
	runner.call("record_check", "R4-T2-02", "R4", 2, all_10_ok, {"tasks": task_results}, true, Time.get_ticks_msec() - t2)

	# R4-T2-03: Cross-river arch bridge routing
	var t3 := Time.get_ticks_msec()
	var river_ok := false
	var detail3 := {}
	if story != null and rg != null and rg.has_method("get_active_route_points"):
		await runner.call("prepare_region", Vector3(-150.0, 4.0, -118.0), true, 6)
		story.call("start_delivery", "del_station_wheel")
		await runner.call("wait_frames", 6)
		var pts: Array = rg.call("get_active_route_points")
		var mks: Array = rg.call("get_active_markers") if rg.has_method("get_active_markers") else []
		var bridge_mk := false
		for m in mks:
			if typeof(m) == TYPE_DICTIONARY and str(m.get("kind", "")) == "bridge":
				bridge_mk = true
		river_ok = pts.size() >= 4 and bridge_mk
		detail3 = {"pts": pts.size(), "bridge_marker": bridge_mk}
	runner.call("record_check", "R4-T2-03", "R4", 2, river_ok, detail3, true, Time.get_ticks_msec() - t3)

	# R4-T2-04: Cross-sea 星潮连桥 routing (haiyin <-> suhe)
	var t4 := Time.get_ticks_msec()
	var sea_ok := false
	var detail4 := {}
	if story != null and rg != null and rg.has_method("get_active_route_points"):
		await runner.call("prepare_region", Vector3(248.5, 2.0, 436.0), true, 6)
		if story.has_method("set_active_tracked_quest"):
			story.call("set_active_tracked_quest", "ch2_islands")
		await runner.call("wait_frames", 6)
		var pts: Array = rg.call("get_active_route_points")
		var min_y := 999.0
		for p in pts:
			if p is Vector3:
				min_y = minf(min_y, (p as Vector3).y)
		sea_ok = pts.size() >= 4 and min_y > -0.8
		detail4 = {"pts": pts.size(), "min_y": snappedf(min_y, 0.02)}
	runner.call("record_check", "R4-T2-04", "R4", 2, sea_ok, detail4, true, Time.get_ticks_msec() - t4)

	# R4-T2-05: Ground-to-sky ch4_finale sky_entry dock routing
	var t5 := Time.get_ticks_msec()
	var sky_ok := false
	var detail5 := {}
	if story != null and rg != null and story.has_method("set_active_tracked_quest") and rg.has_method("get_active_markers"):
		var st5: Variant = story.get("_state")
		var saved_done := {}
		if st5 is Dictionary and (st5 as Dictionary).get("chapters") is Dictionary:
			var chs5 := (st5 as Dictionary)["chapters"] as Dictionary
			for stamp_id in ["ch1_wheel", "ch2_islands", "ch3_fairy"]:
				if chs5.has(stamp_id) and chs5[stamp_id] is Dictionary:
					saved_done[stamp_id] = bool((chs5[stamp_id] as Dictionary).get("completed", false))
					(chs5[stamp_id] as Dictionary)["completed"] = true
		await runner.call("prepare_region", Vector3(289.2, 3.7, 247.4), true, 6)
		story.call("set_active_tracked_quest", "ch4_finale")
		await runner.call("wait_frames", 6)
		var mks: Array = rg.call("get_active_markers")
		var has_sky_dock := false
		for m in mks:
			if typeof(m) == TYPE_DICTIONARY and (str(m.get("kind", "")) == "sky_entry" or str(m.get("kind", "")) == "dock"):
				has_sky_dock = true
		if st5 is Dictionary and (st5 as Dictionary).get("chapters") is Dictionary:
			var chs5_r := (st5 as Dictionary)["chapters"] as Dictionary
			for k_s in saved_done.keys():
				(chs5_r[k_s] as Dictionary)["completed"] = saved_done[k_s]
		sky_ok = has_sky_dock
		detail5 = {"has_sky_dock": has_sky_dock, "markers": mks.size()}
	runner.call("record_check", "R4-T2-05", "R4", 2, sky_ok, detail5, true, Time.get_ticks_msec() - t5)

	# R4-T2-06: KEY_N blocked in WorldMapUI search LineEdit & PhotoCamera
	var t6 := Time.get_ticks_msec()
	var guard_ok := false
	if story != null and story.has_method("is_guidance_enabled") and wmap != null and pc != null:
		var before_n := bool(story.call("is_guidance_enabled"))
		await runner.call("tap_key", KEY_M, true)
		await runner.call("wait_frames", 6)
		var se: LineEdit = wmap.get("_search_edit") as LineEdit
		if se != null:
			se.grab_focus()
			await runner.call("wait_frames", 2)
			await runner.call("tap_key", KEY_N, true)
			await runner.call("wait_frames", 3)
		var after_search_n := bool(story.call("is_guidance_enabled"))
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 5)
		await runner.call("tap_key", KEY_P, true)
		await runner.call("wait_frames", 4)
		await runner.call("tap_key", KEY_N, true)
		await runner.call("wait_frames", 3)
		var after_photo_n := bool(story.call("is_guidance_enabled"))
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 4)
		guard_ok = (after_search_n == before_n) and (after_photo_n == before_n)
	runner.call("record_check", "R4-T2-06", "R4", 2, guard_ok, {"guard_ok": guard_ok}, true, Time.get_ticks_msec() - t6)
	runner.call("reset_player_state")
