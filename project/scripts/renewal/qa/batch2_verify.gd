extends Node
## Batch 2 verification probe: captures same-camera Before/After shots across mainland terrain,
## roads/bridges, ocean/nearshore/coral/rivers, and sky cloud bridges, plus Day/Sunset/Night/Rain
## and frame-time + floor-ray sanity checks.

const OUT_DIR := "D:/xiaojuWorld/renewal/work/art_restyle_20261113/batch2"

var layer: Node
var tag := "after"
var _cam: Camera3D

func _process(_delta: float) -> void:
	if is_instance_valid(_cam):
		_cam.current = true
	if layer != null and layer.player != null:
		var figure := layer.player.get("figure") as Node3D
		if figure != null:
			figure.visible = false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	await layer.main.call("start_game", false)
	await get_tree().create_timer(2.0).timeout
	for key in ["menu", "hud", "ui"]:
		var n = layer.main.get(key)
		if n is CanvasItem or n is CanvasLayer:
			n.hide()
	if layer.travel_play != null and layer.travel_play.has_method("release_motion_for_travel"):
		layer.travel_play.release_motion_for_travel()
	layer.player.set("enabled", false)
	layer.player.set_physics_process(false)

	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 3500.0
	layer.main.add_child(_cam)
	_cam.current = true
	process_priority = 1000

	var views: Array = [
		["M1_town_road", Vector3(256.0, 15.0, 266.0), Vector3(280.0, 4.0, 234.0), 0, false],
		["M2_mountain_strata", Vector3(-22.0, 62.0, -335.0), Vector3(-14.0, 48.0, -388.0), 0, false],
		["M2b_mountain_terraces", Vector3(115.0, 26.0, -172.0), Vector3(158.0, 22.0, -214.0), 0, false],
		["M3_shallow_river", Vector3(141.0, 6.2, -13.0), Vector3(124.0, 0.5, -28.0), 0, false],
		["M3b_creek_tea_bridge", Vector3(-174.0, 10.0, -201.5), Vector3(-192.0, 2.8, -189.5), 0, false],
		["M4_coral_lagoon_shore", Vector3(228.0, 18.0, 412.0), Vector3(272.0, 0.5, 452.0), 0, false],
		["M5_flower_hill_retaining", Vector3(-214.0, 23.0, -148.0), Vector3(-238.0, 12.0, -178.0), 0, false],
		["M6_sky_cloud_bridge", Vector3(-610.0, 114.0, 138.0), Vector3(-668.0, 91.0, 74.0), 0, false],
	]

	var atm = layer.get("restyle_atmosphere")
	if tag == "after" and atm != null:
		views.append(["M4_coral_lagoon_sunset", Vector3(228.0, 18.0, 412.0), Vector3(272.0, 0.5, 452.0), 1, false])
		views.append(["M1_town_road_night", Vector3(256.0, 15.0, 266.0), Vector3(280.0, 4.0, 234.0), 2, false])
		views.append(["M3_shallow_river_rain", Vector3(141.0, 6.2, -13.0), Vector3(124.0, 0.5, -28.0), 3, true])

	var report: Array[String] = []
	for v in views:
		var name_s := str(v[0])
		var eye: Vector3 = v[1]
		var look: Vector3 = v[2]
		var preset_i: int = int(v[3])
		var rain_b: bool = bool(v[4])
		if atm != null and atm.has_method("apply_preset"):
			atm.apply_preset(preset_i, rain_b)
		layer.world.call("prepare_region", look, 140.0)
		layer.world.call("prepare_region", eye, 110.0)
		layer.teleport(look + Vector3.UP * 3.0)
		_cam.global_position = eye
		_cam.look_at(look, Vector3.UP)
		_cam.current = true
		for i in range(52):
			await get_tree().process_frame
		if layer.stream != null and layer.stream.has_method("ready_near"):
			var wait_frames := 0
			while wait_frames < 160 and not (bool(layer.stream.call("ready_near", look, 140.0)) and bool(layer.stream.call("ready_near", eye, 90.0))):
				await get_tree().process_frame
				wait_frames += 1
		if layer.rivers != null and layer.rivers.has_method("flush_pending"):
			layer.rivers.flush_pending()
		for i in range(15):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "%s/%s_%s.png" % [OUT_DIR, tag, name_s]
		img.save_png(path)
		print("SHOT_SAVED ", path)
		report.append("SHOT %s_%s.png pos=%s look=%s" % [tag, name_s, str(eye), str(look)])

	if atm != null and atm.has_method("apply_preset"):
		atm.apply_preset(0, false)

	# Frame-time sample at M1_town_road (after region streaming settles)
	var perf_look := Vector3(280.0, 4.0, 234.0)
	layer.world.call("prepare_region", perf_look, 140.0)
	_cam.global_position = Vector3(256.0, 15.0, 266.0)
	_cam.look_at(perf_look, Vector3.UP)
	layer.teleport(Vector3(280.0, 7.0, 234.0))
	for i in range(30):
		await get_tree().process_frame
	if layer.stream != null and layer.stream.has_method("ready_near"):
		var pw := 0
		while pw < 140 and not bool(layer.stream.call("ready_near", perf_look, 140.0)):
			await get_tree().process_frame
			pw += 1
	if layer.rivers != null and layer.rivers.has_method("flush_pending"):
		layer.rivers.flush_pending()
	for i in range(15):
		await get_tree().process_frame
	var dts: Array[float] = []
	var t0 := Time.get_ticks_usec()
	for i in range(90):
		await get_tree().process_frame
		var t1 := Time.get_ticks_usec()
		dts.append(float(t1 - t0) / 1000.0)
		t0 = t1
	dts.sort()
	var sum_ms := 0.0
	for ms in dts:
		sum_ms += ms
	var avg_ms := sum_ms / maxf(1.0, float(dts.size()))
	var p99_ms := dts[mini(dts.size() - 1, int(float(dts.size()) * 0.99))]
	var vp: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	report.append("PERF_%s_%dx%d samples=%d avg_ms=%.2f avg_fps=%.1f p99_ms=%.2f low1_fps=%.1f" % [
		tag.to_upper(), vp.x, vp.y, dts.size(), avg_ms, 1000.0 / maxf(0.01, avg_ms), p99_ms, 1000.0 / maxf(0.01, p99_ms)
	])

	# Ray checks on key Batch 2 walkable routes & riverbeds
	var rays := [
		["M1_StationRoad", Vector2(276.0, 250.0)],
		["M1_Bridge", Vector2(265.0, 252.0)],
		["M3_RiverBed", Vector2(138.0, -22.0)],
		["M4_CoralBeach", Vector2(260.0, 435.0)],
		["M5_FlowerHill", Vector2(-235.0, -170.0)],
		["M6_CloudBridge", Vector2(-645.0, 96.0)],
	]
	var space: PhysicsDirectSpaceState3D = layer.player.get_world_3d().direct_space_state
	for r in rays:
		var xz: Vector2 = r[1]
		var pt := Vector3(xz.x, 10.0, xz.y)
		layer.world.call("prepare_region", pt, 60.0)
		if layer.stream != null and layer.stream.has_method("point_ready"):
			var rw := 0
			while rw < 120 and not bool(layer.stream.call("point_ready", pt)):
				await get_tree().process_frame
				rw += 1
		for i in range(6):
			await get_tree().process_frame
		var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, 220.0, xz.y), Vector3(xz.x, -40.0, xz.y))
		q.exclude = [layer.player.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			report.append("FLOOR_RAY %s x=%.1f z=%.1f -> MISS" % [str(r[0]), xz.x, xz.y])
		else:
			var col_name := str(hit.collider.name) if hit.collider is Node else str(hit.collider)
			report.append("FLOOR_RAY %s x=%.1f z=%.1f -> y=%.2f collider=%s" % [str(r[0]), xz.x, xz.y, hit.position.y, col_name])

	var f := FileAccess.open("%s/verify_%s.txt" % [OUT_DIR, tag], FileAccess.WRITE)
	for line in report:
		f.store_line(line)
	f.close()
	print("BATCH2_VERIFY_DONE tag=", tag, " shots=", views.size())
	get_tree().quit()
