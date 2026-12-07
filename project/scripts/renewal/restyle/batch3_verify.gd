extends Node
## Batch 3 Full-Map Architectural Restyle Verification Probe (--renewal-probe=batch3)
## Captures aligned Before (--restyle=0) & After views across all Batch 3 architectural systems,
## runs FLOOR_RAY physics collider checks, audits shared material counts, and benchmarks 1920x1080 FPS.

const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const OUT_DIR := "D:/xiaojuWorld/renewal/work/art_restyle_20261113/batch3"

var layer: Node
var _main: Node
var _cam: Camera3D
var _player: Node3D
var _stream: Node
var _tag := "after"
var _lines: Array[String] = []

const SHOTS: Array = [
	{
		"name": "B3_01_station_B01_A1",
		"eye": Vector3(280.0, 9.2, 266.0),
		"look": Vector3(283.0, 6.8, 234.0),
		"preset": 0,
		"rain": false,
	},
	{
		"name": "B3_02_street_night_B03_A3",
		"eye": Vector3(-100.0, 7.5, 224.0),
		"look": Vector3(-102.0, 5.8, 197.0),
		"preset": 2,
		"rain": false,
	},
	{
		"name": "B3_03_harbor_night_B08_A5",
		"eye": Vector3(-240.0, 16.0, -45.0),
		"look": Vector3(-235.0, 13.5, -73.0),
		"preset": 2,
		"rain": false,
	},
	{
		"name": "B3_04_brick_cinema_B05_B06_A6",
		"eye": Vector3(222.0, 23.0, -182.0),
		"look": Vector3(244.0, 18.5, -210.0),
		"preset": 0,
		"rain": false,
	},
	{
		"name": "B3_05_farm_houses_H01_H02_A7",
		"eye": Vector3(-254.0, 9.5, 252.0),
		"look": Vector3(-256.0, 6.2, 223.0),
		"preset": 0,
		"rain": false,
	},
	{
		"name": "B3_06_coral_villas_A11",
		"eye": Vector3(252.0, 8.2, 446.0),
		"look": Vector3(278.0, 3.2, 444.0),
		"preset": 0,
		"rain": false,
	},
	{
		"name": "B3_07_castle_main_A10_sunset",
		"eye": Vector3(-112.5, 14.0, 44.0),
		"look": Vector3(-112.5, 10.8, 10.0),
		"preset": 1,
		"rain": false,
	},
	{
		"name": "B3_08_precision_library_interior",
		"eye": Vector3(280.0, 5.3, 240.5),
		"look": Vector3(280.0, 6.8, 231.0),
		"preset": 0,
		"rain": false,
	},
	{
		"name": "B3_09_lighthouse_A13_sunset",
		"eye": Vector3(342.0, 15.5, 404.0),
		"look": Vector3(360.0, 14.8, 383.0),
		"preset": 1,
		"rain": false,
	},
	{
		"name": "B3_10_summit_tea_cable_A8",
		"eye": Vector3(-38.0, 76.5, -372.0),
		"look": Vector3(-22.0, 73.2, -395.0),
		"preset": 0,
		"rain": false,
	},
	{
		"name": "B3_11_sky_garden_skyrock",
		"eye": Vector3(-866.0, 114.5, 558.0),
		"look": Vector3(-892.75, 107.0, 535.0),
		"preset": 0,
		"rain": false,
	},
	{
		"name": "B3_12_rain_street_B04_A3",
		"eye": Vector3(-215.0, 22.0, -189.0),
		"look": Vector3(-209.0, 18.8, -215.0),
		"preset": 3,
		"rain": true,
	},
	{
		"name": "B3_13_s2_bridge_travel",
		"eye": Vector3(-555.0, 12.5, 322.0),
		"look": Vector3(-605.0, 7.5, 300.0),
		"preset": 0,
		"rain": false,
	},
]

const FLOOR_CHECKS: Array = [
	{"name": "B01_door", "pos": Vector3(280.0, 3.6, 242.4)},
	{"name": "B03_door", "pos": Vector3(-100.0, 3.6, 203.9)},
	{"name": "B04_door", "pos": Vector3(-215.0, 17.6, -209.6)},
	{"name": "B05_door", "pos": Vector3(188.0, 20.6, -216.6)},
	{"name": "B06_door", "pos": Vector3(252.0, 15.6, -194.1)},
	{"name": "B08_door", "pos": Vector3(-240.0, 11.6, -64.1)},
	{"name": "H01_door", "pos": Vector3(-238.0, 4.4, 230.4)},
	{"name": "VILLA_0_door", "pos": Vector3(276.0, -0.8, 431.4)},
	{"name": "CASTLE_MAIN_door", "pos": Vector3(-112.5, 7.4, 22.4)},
	{"name": "LIGHTHOUSE_door", "pos": Vector3(360.0, 9.6, 386.9)},
	{"name": "SUMMIT_TEA_door", "pos": Vector3(-20.0, 71.1, -390.6)},
	{"name": "S2_SeaBridge", "pos": Vector3(-600.0, 5.0, 300.0)},
]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_main = layer.main
	_player = layer.player as Node3D
	_stream = layer.stream
	_run_all()


func _log(msg: String) -> void:
	print(msg)
	_lines.append(msg)


func _set_env_preset(preset_id: int, rain_on: bool) -> void:
	var env_ctrl: Node = _main.get("environment_controls") as Node
	if _main.has_method("set_time"):
		var t_id: int = 0
		if preset_id == 1:
			t_id = 1
		elif preset_id == 2:
			t_id = 2
		_main.call("set_time", t_id)
	if env_ctrl != null and env_ctrl.has_method("set_weather"):
		env_ctrl.call("set_weather", 1 if rain_on else 0)
	if layer.restyle_atmosphere != null:
		layer.restyle_atmosphere.rain_override = 1 if rain_on else 0
		layer.restyle_atmosphere.apply_preset(preset_id, rain_on)


var _player_parked := false

func _hide_player_and_park(eye: Vector3, look: Vector3) -> void:
	if _player == null:
		return
	_player.set_physics_process(false)
	_player.set_process(false)
	_player.visible = false
	if not _player_parked:
		_player_parked = true
		if layer != null and layer.get("safety") != null:
			var sf: Node = layer.get("safety") as Node
			sf.set("enabled", false)
			sf.set_process(false)
			sf.set_physics_process(false)
		for vi in _player.find_children("*", "VisualInstance3D", true, false):
			(vi as VisualInstance3D).visible = false
	var back := Vector3(eye.x - look.x, 0.0, eye.z - look.z)
	if back.length_squared() > 0.001:
		back = back.normalized()
	else:
		back = Vector3.BACK
	_player.global_position = Vector3(eye.x + back.x * 8.0, maxf(eye.y + 18.0, 28.0), eye.z + back.z * 8.0)


func _flush_river_nature_safe() -> void:
	if layer == null:
		return
	var riv: Node = layer.get("rivers") as Node
	if riv == null:
		return
	var np: Variant = riv.get("_nature_pending")
	var nat: Variant = riv.get("nature")
	if np is Dictionary:
		var dict := np as Dictionary
		for k in dict.keys():
			var row: Variant = dict[k]
			if row is Dictionary and (row as Dictionary).has("ref"):
				var ref: WeakRef = (row as Dictionary)["ref"] as WeakRef
				var cell: Node3D = ref.get_ref() as Node3D if ref != null else null
				if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
					dict.erase(k)
				elif nat != null and nat.has_method("adapt"):
					dict.erase(k)
					nat.adapt(cell)
			else:
				dict.erase(k)


func _settle_region(eye: Vector3, look: Vector3, rad: float = 160.0) -> void:
	_hide_player_and_park(eye, look)
	var mid := (eye + look) * 0.5
	for _i in range(36):
		_hide_player_and_park(eye, look)
		_flush_river_nature_safe()
		if _stream != null and _stream.has_method("prepare_region"):
			_stream.call("prepare_region", eye, rad)
			_stream.call("prepare_region", look, rad)
			_stream.call("prepare_region", mid, rad)
		await get_tree().process_frame
		if _i >= 12 and _stream != null and _stream.has_method("ready_near"):
			var r1: bool = bool(_stream.call("ready_near", eye, minf(rad, 140.0)))
			var r2: bool = bool(_stream.call("ready_near", look, minf(rad, 140.0)))
			if r1 and r2:
				break
	_flush_river_nature_safe()
	# Force CoralLandscape and Batch3Restyle to flush any newly loaded cells immediately
	var cl: Node = layer.get("coral_landscape") as Node
	if cl != null and cl.has_method("_sync_cells"):
		cl.call("_sync_cells")
	var b3: Node = layer.get("batch3_restyle") as Node
	if b3 != null and b3.has_method("flush_pending_cells"):
		b3.call("flush_pending_cells")
	for _j in range(6):
		_hide_player_and_park(eye, look)
		_flush_river_nature_safe()
		await get_tree().process_frame


func _sanitize_lights_for_preset(preset_id: int) -> void:
	if _main == null:
		return
	var is_night := (preset_id == 2)
	for node in _main.find_children("*", "OmniLight3D", true, false):
		var lgt := node as OmniLight3D
		if lgt == null or not is_instance_valid(lgt):
			continue
		if not is_night:
			lgt.visible = false
		else:
			lgt.visible = (lgt.light_energy > 0.005)
			if lgt.omni_range <= 7.5:
				lgt.omni_range = minf(lgt.omni_range, 2.5)


func _run_all() -> void:
	if _player != null:
		_player.set_physics_process(false)
		_player.set_process(false)
		_player.visible = false
		for vi in _player.find_children("*", "VisualInstance3D", true, false):
			(vi as VisualInstance3D).visible = false
	# Hide HUD for clean visual verification shots
	for ch in _main.get_children():
		if ch is CanvasLayer:
			(ch as CanvasLayer).visible = false
	for ch in layer.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false
	var tp: Node = _main.find_child("TravelPlay", true, false)
	if tp != null:
		for ch in tp.get_children():
			if ch is CanvasLayer:
				(ch as CanvasLayer).visible = false

	# Create dedicated verification camera
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.near = 0.10
	_cam.far = 4000.0
	add_child(_cam)
	_cam.make_current()

	await get_tree().process_frame
	await get_tree().process_frame

	_log("=== BATCH 3 VERIFY START tag=%s ===" % _tag)

	# 1. Capture all 13 landmark / weather / time-of-day shots
	for s in SHOTS:
		var sname: String = String(s["name"])
		var eye: Vector3 = s["eye"]
		var look: Vector3 = s["look"]
		var preset: int = int(s["preset"])
		var rain_on: bool = bool(s["rain"])

		_set_env_preset(preset, rain_on)
		_cam.global_position = eye
		_cam.look_at(look, Vector3.UP)
		await _settle_region(eye, look)
		_set_env_preset(preset, rain_on)
		var b3_post: Node = layer.get("batch3_restyle") as Node
		if b3_post != null and b3_post.has_method("flush_pending_cells"):
			b3_post.call("flush_pending_cells")
		_sanitize_lights_for_preset(preset)
		_hide_player_and_park(eye, look)
		_cam.global_position = eye
		_cam.look_at(look, Vector3.UP)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw

		var img: Image = get_viewport().get_texture().get_image()
		var out_path := "%s/%s_%s.png" % [OUT_DIR, _tag, sname]
		var err := img.save_png(out_path)
		_log("SHOT %s saved=%s err=%d size=%dx%d" % [sname, out_path, err, img.get_width(), img.get_height()])

	# 2. FLOOR_RAY Physics Collider Verification (lightweight 60m point_ready check)
	_set_env_preset(0, false)
	var space: PhysicsDirectSpaceState3D = _cam.get_world_3d().direct_space_state
	for fc in FLOOR_CHECKS:
		var fname: String = String(fc["name"])
		var p: Vector3 = fc["pos"]
		if _stream != null and _stream.has_method("prepare_region"):
			_stream.call("prepare_region", p, 60.0)
		if _stream != null and _stream.has_method("point_ready"):
			var rw := 0
			while rw < 60 and not bool(_stream.call("point_ready", p)):
				_flush_river_nature_safe()
				await get_tree().process_frame
				rw += 1
		await get_tree().physics_frame
		await get_tree().physics_frame
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 15.0, 0.0), p + Vector3(0.0, -15.0, 0.0))
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			_log("FLOOR_RAY %s hit=false y=nan" % fname)
		else:
			var hy: float = (hit["position"] as Vector3).y
			_log("FLOOR_RAY %s hit=true y=%.3f" % [fname, hy])

	# 3. Material Registry & Batch 3 Stats Audit
	var b3_node: Node = layer.get("batch3_restyle") as Node
	var b3_mat_count: int = 0
	var b3_stats_str := "{}"
	if b3_node != null:
		var bm: Variant = b3_node.get("_mats")
		if typeof(bm) == TYPE_DICTIONARY:
			b3_mat_count = (bm as Dictionary).size()
		var bs: Variant = b3_node.get("_stats")
		if typeof(bs) == TYPE_DICTIONARY:
			b3_stats_str = JSON.stringify(bs)
	_log("BATCH3_MAT_AUDIT total_registered=%d b3_palette=%d stats=%s" % [MCTex._mat_registry.size(), b3_mat_count, b3_stats_str])

	# 4. 1920x1080 Performance Benchmark (Mainland Station/Town & S2 Island)
	var perf_views: Array = [
		{"zone": "mainland_town", "eye": Vector3(256.0, 15.0, 266.0), "look": Vector3(280.0, 4.0, 234.0)},
		{"zone": "s2_island", "eye": Vector3(-745.0, 44.0, 300.0), "look": Vector3(-790.0, 54.0, 300.0)},
	]
	var perf_tag := "PERF_BEFORE" if _tag == "before" else "PERF_AFTER"
	for pv in perf_views:
		var zname: String = String(pv["zone"])
		var p_eye: Vector3 = pv["eye"]
		var p_look: Vector3 = pv["look"]
		await _settle_region(p_eye, p_look, 140.0)
		_cam.global_position = p_eye
		_cam.look_at(p_look, Vector3.UP)
		for _w in range(25):
			await get_tree().process_frame
		var t0: int = Time.get_ticks_usec()
		var n_frames: int = 45
		for _f in range(n_frames):
			await get_tree().process_frame
		var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		var avg_ms: float = dt_ms / float(n_frames)
		var est_fps: float = 1000.0 / maxf(avg_ms, 0.001)
		var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var objs: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		_log("%s zone=%s res=1920x1080 avg_ms=%.2f est_fps=%.1f draw_calls=%d primitives=%d objects=%d" % [
			perf_tag, zname, avg_ms, est_fps, dc, prims, objs
		])

	_log("=== BATCH 3 VERIFY COMPLETE tag=%s ===" % _tag)
	var report_path := "%s/verify_%s.txt" % [OUT_DIR, _tag]
	var fa := FileAccess.open(report_path, FileAccess.WRITE)
	if fa != null:
		fa.store_string("\n".join(_lines) + "\n")
		fa.close()
	print("BATCH3_REPORT_WRITTEN ", report_path)
	get_tree().quit()
