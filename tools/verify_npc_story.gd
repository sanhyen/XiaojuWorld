extends SceneTree
## Read-only D3D12 E2E Automated Verification Harness for 《海风星图·寻光之旅》.
## Placed under renewal/tools/ so it is NEVER packaged into XiaojuWorld.pck.
##
## Verifies:
##   (a) All 6 NPCs exist in scene tree, grounded accurately (|npc_y - phys_y| <= 0.05m), zero road corridor encroachment.
##   (b) Prologue dialogue + choice branching + relaxed delivery start + transport-aware arrival completion.
##   (c) photo_camera.capture_now() at a photo spot writes a valid non-empty PNG and loads cleanly in story_ui album.
##   (d) Middle 3 chapters (incl. celestial_realm 3-stamp inheritance) -> NE sky 5-mode arrival recognition
##       -> Finale celebration (star_celebration active) + stardust toggle.
##   (e) Save/reload persistence test on user://save/renewal_v1/story_journal.json.
##   (f) Captures verification screenshots and writes npc_story_verify.json, printing VERIFY_NPC_STORY_DONE.

const OUT_DIR := "D:/xiaojuWorld/renewal/work/release_20261124_v3/"
const SAVE_PATH := "user://save/renewal_v1/story_journal.json"
const WATCHDOG_SEC := 240.0
const REQUIRED_NPCS: Array[String] = ["linxi", "azhe", "suhe", "haiyin", "qinglan", "xingyao"]
const SKY_MODES: Array[String] = ["sky_ferry", "sky_glider", "sky_whale", "travel_play", "sky_expansion"]
const STAR_PRISMS: Array[Vector3] = [
	Vector3(-405.5, 4.15, 276.5),
	Vector3(-398.5, 4.15, 265.0),
	Vector3(-410.0, 4.15, 256.5),
]

var _done: bool = false
var _checks: Array[Dictionary] = []
var _screenshots: Array[Dictionary] = []
var _saved_backup_exists: bool = false
var _saved_backup_text: String = ""


func _initialize() -> void:
	create_timer(WATCHDOG_SEC).timeout.connect(func() -> void:
		if not _done:
			push_error("VERIFY_NPC_STORY watchdog timeout after %.0fs" % WATCHDOG_SEC)
			quit(3)
	)
	if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--offscreen"):
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_position(Vector2i(-6000, -6000))
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _wait_physics(n: int) -> void:
	for _i in range(n):
		await physics_frame


func _wait_seconds(sec: float) -> void:
	await create_timer(sec).timeout
	await process_frame


func _record_check(id: String, passed: bool, detail: Dictionary) -> void:
	_checks.append({
		"id": id,
		"pass": passed,
		"detail": detail,
	})
	print("CHECK [%s] %s %s" % [id, ("PASS" if passed else "FAIL"), JSON.stringify(detail)])


func _v3(v: Variant) -> Vector3:
	if v is Vector3:
		return v as Vector3
	if v is Array and (v as Array).size() >= 3:
		var a: Array = v as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


func _find_module(layer: Node, prop_name: String, script_suffix: String) -> Node:
	if layer == null:
		return null
	var pv: Variant = layer.get(prop_name)
	if pv is Node and is_instance_valid(pv as Node):
		return pv as Node
	for child in layer.get_children():
		var scr: Variant = child.get_script()
		if scr is Script and str((scr as Script).resource_path).ends_with(script_suffix):
			return child
	var main_v: Variant = layer.get("main")
	if main_v is Node:
		for child in (main_v as Node).get_children():
			var scr2: Variant = child.get_script()
			if scr2 is Script and str((scr2 as Script).resource_path).ends_with(script_suffix):
				return child
	return null


func _prepare_spot(layer: Node, world: Node, stream: Node, cleaner: Node, player: CharacterBody3D, pos: Vector3, settle_frames: int = 18) -> void:
	if player != null:
		player.global_position = pos
		player.velocity = Vector3.ZERO
	for _r in range(28):
		if world != null and world.has_method("prepare_region"):
			world.call("prepare_region", pos, 155.0)
		if stream != null and stream.has_method("ready_near"):
			var ok: bool = bool(stream.call("ready_near", pos, 105.0))
			await process_frame
			if ok and _r >= 4:
				break
		else:
			await process_frame
	var hide_v: Variant = layer.get("hide_original")
	if hide_v is Node and (hide_v as Node).has_method("flush_near_budgeted"):
		(hide_v as Node).call("flush_near_budgeted", pos, 140.0, 25000)
	if cleaner != null and cleaner.has_method("flush_now"):
		cleaner.call("flush_now", false)
	await _wait_frames(settle_frames)
	await _wait_physics(4)


func _aim_camera_at(layer: Node, player: CharacterBody3D, from_pos: Vector3, target: Vector3) -> void:
	var dir: Vector3 = target - (from_pos + Vector3(0.0, 1.6, 0.0))
	if dir.length_squared() < 0.01:
		return
	var yaw: float = atan2(-dir.x, -dir.z)
	if player != null:
		player.global_position = from_pos
		player.set("yaw", yaw)
		var pivot_v: Variant = player.get("pivot")
		if pivot_v is Node3D:
			(pivot_v as Node3D).rotation.y = yaw
	var cam: Camera3D = null
	var cam_v: Variant = layer.get("cam")
	if cam_v is Camera3D and is_instance_valid(cam_v as Camera3D):
		cam = cam_v as Camera3D
	elif root.get_camera_3d() != null:
		cam = root.get_camera_3d()
	if cam != null:
		cam.global_position = from_pos + Vector3(0.0, 1.75, 0.0)
		cam.look_at(target, Vector3.UP)


func _save_screenshot(filename: String) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(OUT_DIR.trim_suffix("/"))
	var full_path: String = OUT_DIR + filename
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var ok: bool = false
	var w: int = 0
	var h: int = 0
	if img != null and not img.is_empty():
		w = img.get_width()
		h = img.get_height()
		ok = (img.save_png(full_path) == OK) and FileAccess.file_exists(full_path)
	var rec: Dictionary = {"file": filename, "path": full_path, "ok": ok, "width": w, "height": h}
	_screenshots.append(rec)
	print("SHOT %s ok=%s size=%dx%d" % [filename, str(ok), w, h])
	return rec


func _backup_and_clear_save() -> void:
	var abs_save: String = ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(abs_save):
		var f: FileAccess = FileAccess.open(abs_save, FileAccess.READ)
		if f != null:
			_saved_backup_exists = true
			_saved_backup_text = f.get_as_text()
			f.close()
		DirAccess.remove_absolute(abs_save)


func _restore_backup_save() -> void:
	if not _saved_backup_exists:
		return
	var abs_save: String = ProjectSettings.globalize_path(SAVE_PATH)
	var f: FileAccess = FileAccess.open(abs_save, FileAccess.WRITE)
	if f != null:
		f.store_string(_saved_backup_text)
		f.close()


func _collect_npc_rids(node: Node, out: Array[RID]) -> void:
	if node is CollisionObject3D:
		out.append((node as CollisionObject3D).get_rid())
	for c in node.get_children():
		_collect_npc_rids(c, out)


func _probe_ground_y(space: PhysicsDirectSpaceState3D, pos: Vector3, exclude: Array[RID]) -> Dictionary:
	var cur_top: float = pos.y + 2.6
	var bottom_y: float = pos.y - 6.0
	for _pierce in range(4):
		var q := PhysicsRayQueryParameters3D.create(Vector3(pos.x, cur_top, pos.z), Vector3(pos.x, bottom_y, pos.z), 1, exclude)
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			return {"hit": false, "y": -9999.0}
		var hp: Vector3 = hit["position"] as Vector3
		var hn: Vector3 = hit["normal"] as Vector3
		if hn.y >= 0.50:
			return {"hit": true, "y": hp.y, "ny": hn.y}
		cur_top = hp.y - 0.25
	return {"hit": false, "y": -9999.0}


func _get_snapshot(npc_story: Node) -> Dictionary:
	if npc_story != null and npc_story.has_method("get_journal_snapshot"):
		var raw: Variant = npc_story.call("get_journal_snapshot")
		if raw is Dictionary:
			return raw as Dictionary
	return {}


func _find_chapter(snap: Dictionary, ch_id: String) -> Dictionary:
	var arr_v: Variant = snap.get("chapters", [])
	if arr_v is Array:
		for item in (arr_v as Array):
			if item is Dictionary and str((item as Dictionary).get("id", "")) == ch_id:
				return item as Dictionary
	return {}


func _find_step_done(ch: Dictionary, step_id: String) -> bool:
	var steps_v: Variant = ch.get("steps", [])
	if steps_v is Array:
		for st in (steps_v as Array):
			if st is Dictionary and str((st as Dictionary).get("id", "")) == step_id:
				return bool((st as Dictionary).get("done", false))
	return false


func _find_delivery(snap: Dictionary, del_id: String) -> Dictionary:
	var arr_v: Variant = snap.get("deliveries", [])
	if arr_v is Array:
		for item in (arr_v as Array):
			if item is Dictionary and str((item as Dictionary).get("id", "")) == del_id:
				return item as Dictionary
	return {}


func _find_photo_spot(npc_story: Node, spot_id: String) -> Dictionary:
	if npc_story != null and npc_story.has_method("get_photo_spots"):
		var raw: Variant = npc_story.call("get_photo_spots")
		if raw is Array:
			for item in (raw as Array):
				if item is Dictionary and str((item as Dictionary).get("id", "")) == spot_id:
					return item as Dictionary
	return {}


func _npc_pos(npc_story: Node, npc_id: String, fallback: Vector3) -> Vector3:
	if npc_story != null and npc_story.has_method("get_npc_ground_pos"):
		var pv: Variant = npc_story.call("get_npc_ground_pos", npc_id)
		if pv is Vector3 and (pv as Vector3) != Vector3.ZERO:
			return pv as Vector3
	if npc_story != null and npc_story.has_method("get_npc_nodes"):
		var raw: Variant = npc_story.call("get_npc_nodes")
		if raw is Array:
			var want: String = npc_id.to_lower()
			for item in (raw as Array):
				if item is Node3D and is_instance_valid(item as Node3D):
					var n3: Node3D = item as Node3D
					var mid: String = str(n3.get_meta("npc_id", str(n3.name))).to_lower()
					if mid == want or mid.contains(want):
						return n3.global_position
	return fallback


func _talk_and_pick(npc_story: Node, story_ui: Node, npc_id: String, choice_idx: int = 0) -> Dictionary:
	var open_v: Variant = npc_story.call("open_npc_dialogue", npc_id)
	var d0: Dictionary = open_v as Dictionary if open_v is Dictionary else {}
	var node_id: String = str(d0.get("node_id", ""))
	var res_v: Variant = npc_story.call("choose_dialogue_option", npc_id, node_id, choice_idx)
	var d1: Dictionary = res_v as Dictionary if res_v is Dictionary else {}
	if story_ui != null and story_ui.has_method("close_all"):
		story_ui.call("close_all")
	return {"open": d0, "reply": d1}


func _capture_spot(layer: Node, world: Node, stream: Node, cleaner: Node, player: CharacterBody3D, npc_story: Node, photo_cam: Node, spot_id: String) -> Dictionary:
	var spot: Dictionary = _find_photo_spot(npc_story, spot_id)
	if spot.is_empty():
		return {"ok": false, "error": "spot_not_found", "spot_id": spot_id}
	var sp_pos: Vector3 = _v3(spot.get("spot_pos", Vector3.ZERO))
	var look_t: Vector3 = _v3(spot.get("look_target", sp_pos + Vector3.FORWARD * 10.0))
	await _prepare_spot(layer, world, stream, cleaner, player, sp_pos, 14)
	_aim_camera_at(layer, player, sp_pos, look_t)
	await _wait_frames(8)
	var opened_here: bool = false
	if photo_cam.has_method("is_viewfinder_active") and not bool(photo_cam.call("is_viewfinder_active")):
		photo_cam.call("toggle_viewfinder")
		opened_here = true
		await _wait_frames(3)
	var cap_v: Variant = await photo_cam.call("capture_now")
	var cap: Dictionary = cap_v as Dictionary if cap_v is Dictionary else {}
	if opened_here and photo_cam.has_method("is_viewfinder_active") and bool(photo_cam.call("is_viewfinder_active")):
		photo_cam.call("toggle_viewfinder")
	await _wait_frames(3)
	return cap


func _run() -> void:
	var t_start: int = Time.get_ticks_msec()
	_backup_and_clear_save()

	var main_ps: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	if main_ps == null:
		push_error("Failed to load res://scenes/world/main.tscn")
		_restore_backup_save()
		quit(2)
		return
	var main_node: Node = main_ps.instantiate()
	root.add_child(main_node)
	await _wait_frames(4)
	if main_node.has_method("start_game"):
		main_node.call("start_game", false)

	var layer: Node = null
	var npc_story: Node = null
	var story_ui: Node = null
	var photo_cam: Node = null
	var star_celeb: Node = null
	for _w in range(240):
		await process_frame
		layer = main_node.find_child("RenewalLayer", true, false)
		if layer != null:
			npc_story = _find_module(layer, "npc_story", "/npc_story.gd")
			story_ui = _find_module(layer, "story_ui", "/story_ui.gd")
			photo_cam = _find_module(layer, "photo_camera", "/photo_camera.gd")
			star_celeb = _find_module(layer, "star_celebration", "/star_celebration.gd")
			if npc_story != null and story_ui != null and photo_cam != null and layer.get("world") != null and layer.get("player") != null:
				break

	if layer == null or npc_story == null or story_ui == null or photo_cam == null:
		_record_check("modules_mounted", false, {
			"layer": layer != null,
			"npc_story": npc_story != null,
			"story_ui": story_ui != null,
			"photo_camera": photo_cam != null,
			"star_celebration": star_celeb != null,
		})
		_write_report_and_quit(t_start)
		return

	var player: CharacterBody3D = layer.get("player") as CharacterBody3D
	var world: Node = layer.get("world") as Node
	var stream: Node = layer.get("stream") as Node
	var cleaner: Node = layer.get("reality_cleaner") as Node

	# Wait for player enabled and world ready
	for _i in range(140):
		if player != null and bool(player.get("enabled")):
			break
		await process_frame
	await _wait_frames(12)

	if player != null:
		player.set_physics_process(false)
		player.velocity = Vector3.ZERO
	if cleaner != null and cleaner.has_method("_ensure_corridor_index"):
		cleaner.call("_ensure_corridor_index")

	_record_check("modules_mounted", true, {
		"npc_story": str(npc_story.name),
		"story_ui": str(story_ui.name),
		"photo_camera": str(photo_cam.name),
		"star_celebration": str(star_celeb.name) if star_celeb != null else "missing",
	})

	# ==========================================================================
	# (a) All 6 NPCs exist, grounded accurately (|npc_y - phys_y| <= 0.05m), zero road encroachment
	# ==========================================================================
	var npc_nodes: Array[Node3D] = []
	if npc_story.has_method("get_npc_nodes"):
		var raw_npcs: Variant = npc_story.call("get_npc_nodes")
		if raw_npcs is Array:
			for n in (raw_npcs as Array):
				if n is Node3D and is_instance_valid(n as Node3D):
					npc_nodes.append(n as Node3D)

	var found_ids: Dictionary = {}
	var grounding_rows: Array[Dictionary] = []
	var grounding_all_ok: bool = not npc_nodes.is_empty()
	var corridor_all_ok: bool = true
	var space_state: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state

	for npc_node in npc_nodes:
		var raw_id: String = str(npc_node.get_meta("npc_id", str(npc_node.name))).to_lower()
		for req_id in REQUIRED_NPCS:
			if raw_id.contains(req_id):
				found_ids[req_id] = true

		var pos0: Vector3 = npc_node.global_position
		await _prepare_spot(layer, world, stream, cleaner, player, pos0 + Vector3(0.0, 0.5, 2.5), 14)
		# Give npc_story throttled snap loop (>= 0.6s) time to snap onto streamed floor
		await _wait_seconds(0.65)
		await _wait_physics(3)

		var npc_pos: Vector3 = npc_node.global_position
		var ex: Array[RID] = []
		if player != null:
			ex.append(player.get_rid())
		_collect_npc_rids(npc_node, ex)

		var probe: Dictionary = _probe_ground_y(space_state, npc_pos, ex)
		var hit_ok: bool = bool(probe.get("hit", false))
		var phys_y: float = float(probe.get("y", -9999.0))
		var err_y: float = absf(npc_pos.y - phys_y) if hit_ok else 999.0
		var grounded_ok: bool = hit_ok and err_y <= 0.05
		if not grounded_ok:
			grounding_all_ok = false

		var road_encroach: bool = false
		var road_info: Dictionary = {}
		if cleaner != null and cleaner.has_method("query_corridor") and npc_pos.y < 80.0:
			var corr_v: Variant = cleaner.call("query_corridor", npc_pos, 2.0)
			if corr_v is Dictionary and not (corr_v as Dictionary).is_empty():
				var cd: Dictionary = corr_v as Dictionary
				var dist_xz: float = float(cd.get("dist_xz", 999.0))
				var hw: float = float(cd.get("hw", 0.0))
				road_info = {"road": str(cd.get("name", "")), "dist_xz": snappedf(dist_xz, 0.02), "hw": snappedf(hw, 0.02)}
				if dist_xz <= hw + 0.50:
					road_encroach = true
					corridor_all_ok = false

		grounding_rows.append({
			"name": str(npc_node.name),
			"npc_id": raw_id,
			"pos": [snappedf(npc_pos.x, 0.02), snappedf(npc_pos.y, 0.03), snappedf(npc_pos.z, 0.02)],
			"phys_y": snappedf(phys_y, 0.03) if hit_ok else -9999.0,
			"err_y": snappedf(err_y, 0.04),
			"grounded_ok": grounded_ok,
			"road_encroach": road_encroach,
			"road_info": road_info,
		})

	var all_6_found: bool = found_ids.size() >= REQUIRED_NPCS.size()
	_record_check("a_npcs_exist_6", all_6_found and npc_nodes.size() >= 6, {
		"node_count": npc_nodes.size(),
		"found_ids": found_ids.keys(),
		"required": REQUIRED_NPCS,
	})
	_record_check("a_npcs_grounding_and_corridor", grounding_all_ok and corridor_all_ok, {
		"grounding_all_ok": grounding_all_ok,
		"corridor_all_ok": corridor_all_ok,
		"npcs": grounding_rows,
	})

	# ==========================================================================
	# (b) Prologue dialogue + choice branching + relaxed delivery + transport-aware completion
	# ==========================================================================
	var tracker_node: Node = story_ui.find_child("StoryTrackerBar", true, false)
	var tracker_ctrl: Control = tracker_node as Control if tracker_node is Control else null
	var tracker_layout_ok: bool = (
		tracker_ctrl != null
		and tracker_ctrl.offset_right <= -254.0
		and tracker_ctrl.size.x <= 475.0
	)

	var linxi_pos: Vector3 = _npc_pos(npc_story, "linxi", Vector3(289.2, 3.70, 247.4))
	await _prepare_spot(layer, world, stream, cleaner, player, linxi_pos + Vector3(0.0, 0.1, 3.2), 18)
	_aim_camera_at(layer, player, linxi_pos + Vector3(0.2, 0.1, 3.4), linxi_pos + Vector3(0.0, 1.35, 0.0))
	await _wait_frames(8)

	var dlg_open_v: Variant = npc_story.call("open_npc_dialogue", "linxi")
	var dlg_open: Dictionary = dlg_open_v as Dictionary if dlg_open_v is Dictionary else {}
	await _wait_frames(3)
	var ui_auto_shown: bool = bool(story_ui.call("is_dialogue_visible")) if story_ui.has_method("is_dialogue_visible") else false
	if not ui_auto_shown and story_ui.has_method("show_dialogue") and not dlg_open.is_empty():
		story_ui.call("show_dialogue", dlg_open)
		await _wait_frames(3)
	var dlg_visible_now: bool = bool(story_ui.call("is_dialogue_visible")) if story_ui.has_method("is_dialogue_visible") else false

	# Screenshot 1: NPC Dialogue Card with Linxi at Haifeng Station
	await _save_screenshot("npc_story_dialogue.png")

	var choices_arr: Array = dlg_open.get("choices", []) as Array if dlg_open.get("choices") is Array else []
	var dlg_reply_v: Variant = npc_story.call("choose_dialogue_option", "linxi", str(dlg_open.get("node_id", "prologue_intro")), 0)
	var dlg_reply: Dictionary = dlg_reply_v as Dictionary if dlg_reply_v is Dictionary else {}
	if story_ui.has_method("close_all"):
		story_ui.call("close_all")
	await _wait_frames(3)

	var snap_after_intro: Dictionary = _get_snapshot(npc_story)
	var pro_ch: Dictionary = _find_chapter(snap_after_intro, "prologue")
	var talk_linxi_done: bool = _find_step_done(pro_ch, "talk_linxi")

	# Start delivery del_station_forest (or verify already started by choice 0)
	var deliv_started: bool = bool(npc_story.call("start_delivery", "del_station_forest"))
	if npc_story.has_method("set_debug_transport"):
		npc_story.call("set_debug_transport", "bike")
	var suhe_pos: Vector3 = _npc_pos(npc_story, "suhe", Vector3(-72.0, 1.45, 477.5))
	await _prepare_spot(layer, world, stream, cleaner, player, suhe_pos + Vector3(0.0, 0.1, 1.8), 12)
	await _wait_seconds(0.45)
	var snap_deliv: Dictionary = _get_snapshot(npc_story)
	var del_row: Dictionary = _find_delivery(snap_deliv, "del_station_forest")
	if str(del_row.get("status", "")) != "completed":
		_talk_and_pick(npc_story, story_ui, "suhe", 0)
		await _wait_frames(4)
		snap_deliv = _get_snapshot(npc_story)
		del_row = _find_delivery(snap_deliv, "del_station_forest")

	var deliv_done: bool = str(del_row.get("status", "")) == "completed"
	var deliv_tr: String = str(del_row.get("completed_transport", ""))
	var postcard_ok: bool = not str(del_row.get("postcard_body", "")).strip_edges().is_empty()
	_record_check("b_prologue_branch_and_delivery", (
		bool(dlg_open.get("ok", false))
		and choices_arr.size() >= 2
		and dlg_visible_now
		and tracker_layout_ok
		and talk_linxi_done
		and deliv_started
		and deliv_done
		and not deliv_tr.is_empty()
		and postcard_ok
	), {
		"ui_auto_shown": ui_auto_shown,
		"tracker_layout_ok": tracker_layout_ok,
		"tracker_offset_right": tracker_ctrl.offset_right if tracker_ctrl != null else 0.0,
		"tracker_width": snappedf(tracker_ctrl.size.x, 0.1) if tracker_ctrl != null else 0.0,
		"choices_count": choices_arr.size(),
		"reply_text_len": str(dlg_reply.get("text", "")).length(),
		"talk_linxi_done": talk_linxi_done,
		"deliv_started": deliv_started,
		"deliv_status": str(del_row.get("status", "")),
		"completed_transport": deliv_tr,
		"postcard_ok": postcard_ok,
	})

	# ==========================================================================
	# (c) photo_camera.capture_now() writes valid non-empty PNG + loads in story_ui album
	# ==========================================================================
	var cap_wheel: Dictionary = await _capture_spot(layer, world, stream, cleaner, player, npc_story, photo_cam, "photo_star_wheel")
	var wheel_path: String = str(cap_wheel.get("path", ""))
	var wheel_abs: String = ProjectSettings.globalize_path(wheel_path) if not wheel_path.is_empty() else ""
	var disk_exists: bool = not wheel_abs.is_empty() and FileAccess.file_exists(wheel_abs)
	var disk_img: Image = Image.load_from_file(wheel_abs) if disk_exists else null
	var disk_img_ok: bool = disk_img != null and not disk_img.is_empty() and disk_img.get_width() > 0 and disk_img.get_height() > 0

	story_ui.call("open_journal", 1)
	await _wait_frames(6)
	var album_tex_cnt: int = int(story_ui.call("get_loaded_album_texture_count")) if story_ui.has_method("get_loaded_album_texture_count") else 0

	# Screenshot 2: 《海风星图手札》 Real-Photo Album showing live captured thumbnail
	await _save_screenshot("npc_story_album.png")

	story_ui.call("close_all")
	await _wait_frames(3)

	_record_check("c_photo_capture_and_album", (
		bool(cap_wheel.get("ok", false))
		and str(cap_wheel.get("photo_id", "")) == "photo_star_wheel"
		and disk_exists
		and disk_img_ok
		and album_tex_cnt >= 1
	), {
		"capture_res": cap_wheel,
		"disk_exists": disk_exists,
		"img_w": disk_img.get_width() if disk_img != null else 0,
		"img_h": disk_img.get_height() if disk_img != null else 0,
		"album_loaded_textures": album_tex_cnt,
	})

	# ==========================================================================
	# (d) Middle 3 chapters (incl. celestial_realm inheritance) -> 5 sky entry modes -> Finale celebration + stardust
	# ==========================================================================
	# Ch1: Tide Star Wheel (azhe + ferris_wheel ride + photo_star_wheel + 3 prisms)
	var azhe_pos: Vector3 = _npc_pos(npc_story, "azhe", Vector3(-416.0, 4.00, 266.0))
	await _prepare_spot(layer, world, stream, cleaner, player, azhe_pos + Vector3(1.5, 0.1, 1.5), 14)
	_talk_and_pick(npc_story, story_ui, "azhe", 0)
	var wheel_v: Variant = layer.get("wheel")
	if wheel_v is Node:
		var wheel_node: Node = wheel_v as Node
		wheel_node.set("riding", true)
		wheel_node.set("state", "riding")
		wheel_node.set("ride_elapsed", 15.0)
		wheel_node.set("ride_total", 15.0)
		await _wait_seconds(0.45)
		wheel_node.set("riding", false)
		wheel_node.set("state", "idle")
	for prism_p in STAR_PRISMS:
		player.global_position = prism_p
		await _wait_seconds(0.45)
	_talk_and_pick(npc_story, story_ui, "azhe", 0)
	await _wait_frames(4)

	# Ch2: Twin Islands (suhe + fireflies + haiyin + photo_coral_villa)
	await _prepare_spot(layer, world, stream, cleaner, player, suhe_pos + Vector3(0.0, 0.1, 1.8), 12)
	_talk_and_pick(npc_story, story_ui, "suhe", 0)
	await _wait_frames(4)
	_talk_and_pick(npc_story, story_ui, "suhe", 0)
	var haiyin_pos: Vector3 = _npc_pos(npc_story, "haiyin", Vector3(260.0, 1.35, 427.5))
	await _prepare_spot(layer, world, stream, cleaner, player, haiyin_pos + Vector3(0.0, 0.1, 2.0), 14)
	_talk_and_pick(npc_story, story_ui, "haiyin", 0)
	await _capture_spot(layer, world, stream, cleaner, player, npc_story, photo_cam, "photo_coral_villa")
	_talk_and_pick(npc_story, story_ui, "haiyin", 0)
	await _wait_frames(4)

	# Ch3: Fairy Mountain (qinglan + celestial_realm 3-stamp sync inheritance + photo_fairy_spring)
	var celestial_inherited: bool = false
	var sky_isl_v: Variant = layer.get("sky_island")
	var realm_node: Node = null
	if sky_isl_v is Node:
		var sky_isl: Node = sky_isl_v as Node
		var rv_c: Variant = sky_isl.get("celestial_realm")
		var rv: Variant = rv_c if rv_c is Node else sky_isl.get("realm")
		if rv is Node:
			realm_node = rv as Node
		else:
			for ch in sky_isl.find_children("*", "", true, false):
				var sc: Variant = ch.get_script()
				if sc is Script and str((sc as Script).resource_path).ends_with("/celestial_realm.gd"):
					realm_node = ch
					break
	var saved_celestial_stamps: Dictionary = {}
	if realm_node != null:
		var st_v: Variant = realm_node.get("stamps")
		if st_v is Dictionary:
			saved_celestial_stamps = (st_v as Dictionary).duplicate(true)
		realm_node.set("stamps", {"gate": true, "spring": true, "stars": true})

	var qinglan_pos: Vector3 = _npc_pos(npc_story, "qinglan", Vector3(-664.0, 4.10, 308.0))
	await _prepare_spot(layer, world, stream, cleaner, player, qinglan_pos + Vector3(1.5, 0.1, 1.5), 14)
	_talk_and_pick(npc_story, story_ui, "qinglan", 0)
	await _wait_seconds(0.45)
	var snap_ch3_mid: Dictionary = _get_snapshot(npc_story)
	celestial_inherited = _find_step_done(_find_chapter(snap_ch3_mid, "ch3_fairy"), "celestial_stamps")
	await _capture_spot(layer, world, stream, cleaner, player, npc_story, photo_cam, "photo_fairy_spring")
	_talk_and_pick(npc_story, story_ui, "qinglan", 0)
	await _wait_frames(6)

	# Restore in-memory celestial_realm stamps if modified
	if realm_node != null:
		realm_node.set("stamps", saved_celestial_stamps)

	var snap_3ch: Dictionary = _get_snapshot(npc_story)
	var stamps_3_ok: bool = int(snap_3ch.get("region_stamps_count", 0)) >= 3
	_record_check("d1_middle_3_chapters_and_celestial_inherit", stamps_3_ok and celestial_inherited, {
		"region_stamps_count": int(snap_3ch.get("region_stamps_count", 0)),
		"celestial_realm_found": realm_node != null,
		"celestial_inherited": celestial_inherited,
		"ch1_status": str(_find_chapter(snap_3ch, "ch1_wheel").get("status", "")),
		"ch2_status": str(_find_chapter(snap_3ch, "ch2_islands").get("status", "")),
		"ch3_status": str(_find_chapter(snap_3ch, "ch3_fairy").get("status", "")),
	})

	# NE Sky 5-Mode Arrival Recognition on Moon Island
	var moon_pos: Vector3 = _npc_pos(npc_story, "xingyao_sky", Vector3(512.0, 146.15, -622.0))
	await _prepare_spot(layer, world, stream, cleaner, player, moon_pos + Vector3(-2.5, 0.2, 2.5), 18)
	var sky_modes_results: Dictionary = {}
	var all_5_sky_ok: bool = true
	for mode in SKY_MODES:
		if npc_story.has_method("set_debug_sky_entry"):
			npc_story.call("set_debug_sky_entry", mode)
		await _wait_frames(4)
		var x_dlg_v: Variant = npc_story.call("open_npc_dialogue", "xingyao")
		var x_dlg: Dictionary = x_dlg_v as Dictionary if x_dlg_v is Dictionary else {}
		if story_ui.has_method("close_all"):
			story_ui.call("close_all")
		var s_now: Dictionary = _get_snapshot(npc_story)
		var key_ok: bool = str(s_now.get("sky_entry_key", "")) == mode
		var tag_str: String = str(x_dlg.get("transport_tag", ""))
		var body_str: String = str(x_dlg.get("greeting", "")) + " " + str(x_dlg.get("text", ""))
		var mode_ok: bool = key_ok and (not tag_str.is_empty() or body_str.length() > 20)
		sky_modes_results[mode] = {
			"ok": mode_ok,
			"sky_entry_key": str(s_now.get("sky_entry_key", "")),
			"transport_tag": tag_str,
		}
		if not mode_ok:
			all_5_sky_ok = false

	_record_check("d2_ne_sky_5_modes_recognition", all_5_sky_ok, sky_modes_results)

	# Finale acceptance + Moon Island group photo + Celebration + Stardust Toggle
	_talk_and_pick(npc_story, story_ui, "xingyao", 0)
	await _wait_frames(4)
	var cap_moon: Dictionary = await _capture_spot(layer, world, stream, cleaner, player, npc_story, photo_cam, "photo_moon_island")
	await _wait_frames(6)
	npc_story.call("trigger_celebration")
	npc_story.call("toggle_stardust", true)
	await _wait_frames(18)

	var snap_finale: Dictionary = _get_snapshot(npc_story)
	var celeb_active: bool = false
	if star_celeb != null:
		if star_celeb.has_method("is_playing"):
			celeb_active = bool(star_celeb.call("is_playing"))
		elif star_celeb.get("active") != null:
			celeb_active = bool(star_celeb.get("active"))
		elif star_celeb.get("playing") != null:
			celeb_active = bool(star_celeb.get("playing"))
		elif star_celeb is Node3D:
			celeb_active = (star_celeb as Node3D).visible
	var stardust_on: bool = bool(snap_finale.get("stardust_enabled", false))
	var finale_done: bool = bool(snap_finale.get("finale_completed", false))
	var comm_v: Variant = snap_finale.get("commemorative_card", {})
	var comm_unlocked: bool = (comm_v is Dictionary) and bool((comm_v as Dictionary).get("unlocked", false))

	# Frame Moon Island + Xingyao + Sky Fireworks/Meteors for Screenshot 3
	_aim_camera_at(layer, player, Vector3(516.5, 146.5, -616.5), Vector3(506.0, 154.0, -622.0))
	await _wait_frames(14)
	await _save_screenshot("npc_story_celebration.png")

	# Also test toggling stardust off and back on cleanly
	npc_story.call("toggle_stardust", false)
	var stardust_off_ok: bool = not bool(_get_snapshot(npc_story).get("stardust_enabled", true))
	npc_story.call("toggle_stardust", true)
	var stardust_re_on_ok: bool = bool(_get_snapshot(npc_story).get("stardust_enabled", false))

	_record_check("d3_finale_celebration_and_stardust", (
		bool(cap_moon.get("ok", false))
		and finale_done
		and celeb_active
		and stardust_on
		and stardust_off_ok
		and stardust_re_on_ok
		and comm_unlocked
	), {
		"moon_photo_ok": bool(cap_moon.get("ok", false)),
		"finale_completed": finale_done,
		"star_celebration_active": celeb_active,
		"stardust_enabled": stardust_on,
		"stardust_toggle_cycle_ok": stardust_off_ok and stardust_re_on_ok,
		"commemorative_unlocked": comm_unlocked,
	})

	# ==========================================================================
	# (e) Save / Reload Persistence Test on user://save/renewal_v1/story_journal.json
	# ==========================================================================
	await _wait_frames(4)
	var abs_save: String = ProjectSettings.globalize_path(SAVE_PATH)
	var save_exists: bool = FileAccess.file_exists(abs_save)
	var save_parsed: Dictionary = {}
	if save_exists:
		var sf: FileAccess = FileAccess.open(abs_save, FileAccess.READ)
		if sf != null:
			var pv: Variant = JSON.parse_string(sf.get_as_text())
			sf.close()
			if pv is Dictionary:
				save_parsed = pv as Dictionary

	var snap_before_reload: Dictionary = _get_snapshot(npc_story)
	var reload_match: bool = false
	var reload_detail: Dictionary = {}
	if save_exists and not save_parsed.is_empty():
		# Instantiate a fresh npc_story instance to verify cold reload from story_journal.json
		var fresh_scr: Script = load("res://scripts/renewal/npc_story.gd") as Script
		if fresh_scr != null:
			var fresh_node: Node = fresh_scr.new()
			fresh_node.name = "NpcStoryReloadProbe"
			if fresh_node.has_method("_load_data"):
				fresh_node.call("_load_data")
			if fresh_node.has_method("_init_default_state"):
				fresh_node.call("_init_default_state")
			if fresh_node.has_method("_load_journal"):
				fresh_node.call("_load_journal")
			elif fresh_node.has_method("_load_save"):
				fresh_node.call("_load_save")
			var fresh_snap: Dictionary = _get_snapshot(fresh_node)
			var b_stamps: int = int(snap_before_reload.get("region_stamps_count", -1))
			var f_stamps: int = int(fresh_snap.get("region_stamps_count", -2))
			var b_photos: int = int(snap_before_reload.get("photos_count", -1))
			var f_photos: int = int(fresh_snap.get("photos_count", -2))
			var b_deliv: int = int(snap_before_reload.get("deliveries_completed", -1))
			var f_deliv: int = int(fresh_snap.get("deliveries_completed", -2))
			var b_fin: bool = bool(snap_before_reload.get("finale_completed", false))
			var f_fin: bool = bool(fresh_snap.get("finale_completed", false))
			var b_dust: bool = bool(snap_before_reload.get("stardust_enabled", false))
			var f_dust: bool = bool(fresh_snap.get("stardust_enabled", false))
			reload_match = (b_stamps == f_stamps and b_photos == f_photos and b_deliv == f_deliv and b_fin == f_fin and b_dust == f_dust)
			reload_detail = {
				"before": {"stamps": b_stamps, "photos": b_photos, "deliveries": b_deliv, "finale": b_fin, "stardust": b_dust},
				"reloaded": {"stamps": f_stamps, "photos": f_photos, "deliveries": f_deliv, "finale": f_fin, "stardust": f_dust},
			}
			fresh_node.free()

	_record_check("e_save_reload_persistence", save_exists and not save_parsed.is_empty() and reload_match, {
		"save_path": SAVE_PATH,
		"abs_save_path": abs_save,
		"save_exists": save_exists,
		"save_keys": save_parsed.keys(),
		"reload_match": reload_match,
		"reload_detail": reload_detail,
	})

	_write_report_and_quit(t_start)


func _write_report_and_quit(t_start: int) -> void:
	_restore_backup_save()
	var elapsed_sec: float = float(Time.get_ticks_msec() - t_start) / 1000.0
	var passed_cnt: int = 0
	var failed_ids: Array[String] = []
	for c in _checks:
		if bool(c.get("pass", false)):
			passed_cnt += 1
		else:
			failed_ids.append(str(c.get("id", "")))
	var all_pass: bool = (passed_cnt == _checks.size()) and (_checks.size() > 0)

	var report: Dictionary = {
		"all_pass": all_pass,
		"passed": passed_cnt,
		"total": _checks.size(),
		"failed_ids": failed_ids,
		"elapsed_sec": snappedf(elapsed_sec, 0.1),
		"screenshots": _screenshots,
		"checks": _checks,
	}

	DirAccess.make_dir_recursive_absolute(OUT_DIR.trim_suffix("/"))
	var out_json: String = OUT_DIR + "npc_story_verify.json"
	var jf: FileAccess = FileAccess.open(out_json, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(report, "\t"))
		jf.close()

	_done = true
	print("VERIFY_NPC_STORY_DONE pass=%s checks=%d/%d failed=%s elapsed=%.1fs report=%s" % [
		str(all_pass), passed_cnt, _checks.size(), str(failed_ids), elapsed_sec, out_json
	])
	quit(0 if all_pass else 1)
