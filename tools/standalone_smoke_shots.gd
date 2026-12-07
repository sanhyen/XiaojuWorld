extends SceneTree
## Read-only Standalone XiaojuWorld.exe Smoke Test & Visual Proof Capturer.
## Lives under renewal/tools/ — NEVER inside project/ or XiaojuWorld.pck.

const BRAIN_DIR := "C:/Users/Sanhyen/.gemini/antigravity/brain/b6f787ac-c393-4e01-bfc7-90861dc95846/"
const WATCHDOG_SEC := 240.0

var _done := false
var _shots: Array[Dictionary] = []


func _initialize() -> void:
	create_timer(WATCHDOG_SEC).timeout.connect(func() -> void:
		if not _done:
			push_error("STANDALONE_SMOKE timeout")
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


func _teleport_and_settle(world: Node, stream: Node, player: CharacterBody3D, pos: Vector3, yaw_deg: float, pitch_deg: float = -8.0) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	for _r in range(28):
		if world != null and world.has_method("prepare_region"):
			world.call("prepare_region", pos, 110.0)
		var ok := true
		if stream != null and stream.has_method("ready_near"):
			ok = bool(stream.call("ready_near", pos, 110.0))
		await process_frame
		if _r >= 10 and ok:
			break
	# Snap player onto floor cleanly via raycast
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 4.0, 0.0), pos - Vector3(0.0, 8.0, 0.0))
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		player.global_position = Vector3(pos.x, (hit["position"] as Vector3).y + 0.06, pos.z)
	player.velocity = Vector3.ZERO
	var cam := root.get_viewport().get_camera_3d()
	if cam != null:
		var pivot := cam.get_parent() as Node3D
		if pivot != null and pivot != player:
			pivot.rotation_degrees.x = pitch_deg
	await _wait_frames(18)


func _snap(filename: String, cam: Camera3D, cam_pos: Vector3, look_at_pt: Vector3, use_override_cam: bool = true) -> void:
	var old_current := cam
	var temp_cam: Camera3D = null
	if use_override_cam:
		temp_cam = Camera3D.new()
		temp_cam.fov = 62.0
		temp_cam.far = 1600.0
		root.add_child(temp_cam)
		temp_cam.global_position = cam_pos
		temp_cam.look_at(look_at_pt, Vector3.UP)
		temp_cam.current = true
	await _wait_frames(8)
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var full_path := BRAIN_DIR + filename
	var err := img.save_png(full_path) if img != null else ERR_CANT_CREATE
	if temp_cam != null:
		if old_current != null and is_instance_valid(old_current):
			old_current.current = true
		temp_cam.queue_free()
	var ok := err == OK and img != null and img.get_width() > 0
	_shots.append({"file": filename, "path": full_path, "ok": ok, "w": img.get_width() if img != null else 0, "h": img.get_height() if img != null else 0})
	print("SMOKE_SHOT %s ok=%s size=%dx%d" % [filename, str(ok), img.get_width() if img != null else 0, img.get_height() if img != null else 0])


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(BRAIN_DIR)
	var packed := ResourceLoader.load("res://scenes/world/main.tscn") as PackedScene
	if packed == null:
		push_error("STANDALONE_SMOKE: cannot load res://scenes/world/main.tscn")
		quit(2)
		return
	var main := packed.instantiate()
	root.add_child(main)
	var layer: Node = null
	for _w in range(200):
		await process_frame
		layer = main.find_child("RenewalLayer", true, false)
		if layer != null and layer.get("npc_story") != null and layer.get("story_ui") != null and layer.get("stream") != null:
			break
	if layer == null:
		push_error("STANDALONE_SMOKE: RenewalLayer missing")
		quit(2)
		return
	if main.has_method("start_game"):
		await main.call("start_game", false)
	await _wait_frames(40)

	var world: Node = layer.get("world")
	var stream: Node = layer.get("stream")
	var player: CharacterBody3D = layer.get("player") as CharacterBody3D
	var npc_story: Node = layer.get("npc_story")
	var story_ui: Node = layer.get("story_ui")
	var photo_cam: Node = layer.get("photo_camera")
	var star_cel: Node = layer.get("star_celebration")
	var cam := root.get_viewport().get_camera_3d()

	# 1) Haifeng Station + Linxi NPC Dialogue (standalone PCK proof)
	await _teleport_and_settle(world, stream, player, Vector3(289.2, 3.8, 250.8), 180.0, -6.0)
	if npc_story != null and npc_story.has_method("open_npc_dialogue"):
		npc_story.call("open_npc_dialogue", "linxi")
	await _wait_frames(10)
	await _snap("smoke_01_haifeng_linxi.png", cam, Vector3(289.2, 5.4, 253.8), Vector3(289.2, 4.7, 247.4), true)
	if story_ui != null and story_ui.has_method("close_all"):
		story_ui.call("close_all")
	await _wait_frames(5)

	# 2) Cleared west_mountain Z08 road (was blocked dead-center by @33660/@47519/@33661)
	await _teleport_and_settle(world, stream, player, Vector3(2.5, 71.2, -375.0), 0.0, -10.0)
	await _snap("smoke_02_west_mtn_z08.png", cam, Vector3(2.5, 73.6, -366.5), Vector3(2.5, 71.3, -378.0), true)

	# 3) Relocated SkyWhale dock (539.5, 34.11, -270.0) clear of azure_cliff road
	await _teleport_and_settle(world, stream, player, Vector3(536.0, 34.5, -270.0), -90.0, -8.0)
	await _snap("smoke_03_sky_whale_dock.png", cam, Vector3(528.0, 38.2, -262.0), Vector3(539.5, 35.0, -270.0), true)

	# 4) Fixed Cell_2_2 floor (210, 0.3, 210)
	await _teleport_and_settle(world, stream, player, Vector3(210.0, 1.0, 210.0), 0.0, -10.0)
	await _snap("smoke_04_cell22_floor.png", cam, Vector3(204.0, 3.6, 218.0), Vector3(212.0, 0.6, 208.0), true)

	# 5) Fixed InterIslandBridge_4 (458.5, 112.14, -486.0)
	await _teleport_and_settle(world, stream, player, Vector3(458.5, 112.5, -486.0), -90.0, -10.0)
	await _snap("smoke_05_bridge4_floor.png", cam, Vector3(466.5, 116.0, -490.5), Vector3(452.0, 112.2, -484.5), true)

	# 6) Moon Island 云礁支径 (499.6, 146.0, -620.0) + StarCelebration + relocated MoonGateRing
	await _teleport_and_settle(world, stream, player, Vector3(499.6, 146.3, -620.0), -90.0, -6.0)
	if star_cel != null and star_cel.has_method("trigger_celebration"):
		star_cel.call("trigger_celebration", Vector3(506.0, 146.2, -620.0))
	await _wait_frames(20)
	await _snap("smoke_06_moon_path_celebration.png", cam, Vector3(492.0, 149.2, -625.5), Vector3(506.0, 149.5, -616.0), true)

	# Verify PhotoCamera capture in isolated profile & StoryUI Album
	if photo_cam != null and photo_cam.has_method("capture_now"):
		var cap: Variant = await photo_cam.call("capture_now")
		print("SMOKE_PHOTO_CAP " + JSON.stringify(cap))

	var all_ok := _shots.size() == 6
	for s in _shots:
		if not bool(s["ok"]):
			all_ok = false
	print("STANDALONE_SMOKE_DONE all_ok=%s shots=%d" % [str(all_ok), _shots.size()])
	_done = true
	quit(0 if all_ok else 1)
