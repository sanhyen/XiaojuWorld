extends Node
## 离屏记录云岫仙山地面、池底、桥面及实际步行。报告和图像写入隔离档案。

const OUTPUT := "user://verify_v13_island"
const Masonry := preload("res://scripts/renewal/rebuild/island_court_masonry.gd")
const SHOTS := [
	["01_spring_arrival", Vector3(44, 29, 50.1), Vector3(50.7, 36.5, 48.4)],
	["02_spring_wall_and_bed", Vector3(52.2, 31, 50.3), Vector3(50.7, 36.1, 48.55)],
	["03_east_garden_from_spring", Vector3(46, 39, 51.5), Vector3(33.5, 53, 47.85)],
	["04_east_garden_from_pavilion", Vector3(44, 77, 51.5), Vector3(36, 61, 47.85)],
	["05_courtyard_bridge", Vector3(12.5, 10.3, 50.9), Vector3(22, 14.5, 48)],
	["06_cloud_bridge", Vector3(34, 77.1, 50.9), Vector3(34, 61, 48.5)],
	["07_gate_apron", Vector3(-10.5, 9, 50.7), Vector3(1, 2, 48.2)],
	["08_star_terrace", Vector3(12.5, 73.7, 67.0), Vector3(16, 78, 64)],
	["09_realm_overview", Vector3(94, -43, 124), Vector3(0, 38, 46)],
	["10_star_stair_landing", Vector3(0, 70.4, 63.9), Vector3(0, 76.5, 63.8)],
]

var layer: Node
var _island: Node3D
var _player: CharacterBody3D
var _samples := {}
var _shots: Array[String] = []
var _walks := {}


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	_island = layer.sky_island
	_player = layer.player
	if not is_instance_valid(_island) or _island.stage != "s2":
		push_error("VERIFY_V13_ISLAND requires the s2 island")
		get_tree().quit(2)
		return
	await layer.main.call("start_game", false)
	await get_tree().physics_frame
	# Authored units are width, depth, elevation. The pool and dry terrace
	# overlap in XZ in the baseline, so measure them at their own design heights.
	_floor_grid("gate_apron", Rect2(-3.4, 4.0, 6.8, 10.0), 48.0, 0.25)
	_floor_grid("courtyard_stone_bridge", Rect2(11.5, 13.6, 16.0, 1.8), 48.02, 0.10)
	_floor_grid("sword_spring_approach", Rect2(42.0, 32.0, 5.5, 7.5), 48.0, 0.20)
	_floor_grid("sword_spring_basin", Rect2(48.85, 34.25, 3.7, 3.7), Masonry.SPRING_BED_Y, 0.15,
		48.75, Callable(), Callable(), "SwordSpringBed")
	_floor_grid("sword_spring_outer_coping", Rect2(52.84, 34.25, 0.13, 3.7), 48.92, 0.12,
		49.2, Callable(), Callable(), "SwordSpringWallsAndCoping")
	_floor_grid("east_water_garden_bed", Rect2(20.0, 40.0, 28.0, 34.0), Masonry.GARDEN_BED_Y, 0.26,
		48.10, _is_wet_interior, Callable(), "EastWaterGardenBed")
	_floor_grid("east_garden_spring_bank", Rect2(38.0, 38.2, 9.6, 1.65), 48.0, 0.15)
	_floor_grid("east_garden_east_coping", Rect2(48.06, 55.5, 0.16, 3.0), 48.30, 0.10,
		48.6, Callable(), Callable(), "EastWaterGardenCoping")
	_floor_grid("east_hall_paving_join", Rect2(49.70, 54.0, 0.45, 9.6), 48.01, 0.10)
	_floor_grid("cloud_bridge", Rect2(33.1, 42.0, 1.8, 30.0), 48.68, 0.15)
	_floor_grid("cloud_bridge_south_ramp", Rect2(33.05, 38.74, 1.9, 2.7), 48.02, 0.13, INF,
		Callable(), _ramp_height.bind(Vector2(38.6, 48.025), Vector2(41.56, 48.69)))
	_floor_grid("cloud_bridge_north_ramp", Rect2(33.05, 72.56, 1.9, 3.42), 48.02, 0.13, INF,
		Callable(), _ramp_height.bind(Vector2(72.44, 48.69), Vector2(76.12, 48.025)))
	_floor_grid("cloud_pavilion_apron", Rect2(33.0, 76.0, 3.5, 2.9), 48.0, 0.15)
	_floor_grid("star_terrace", Rect2(8.0, 76.0, 9.5, 7.0), 64.0, 0.25)
	_floor_grid("star_stair_landing", Rect2(-1.2, 73.85, 2.4, 2.45), 64.0, 0.10,
		INF, Callable(), _ramp_height.bind(Vector2(48.0, 48.0), Vector2(76.0, 64.0)))
	_floor_grid("west_practice_court", Rect2(-44.5, 19.0, 12.0, 18.0), 48.0, 0.35)
	if not OS.get_cmdline_user_args().has("--island-survey-only"):
		await _walk("gate_to_middle", Vector3(0, 5, 48), Vector3(0, 13, 48))
		await _walk("stone_bridge_to_spring_bank", Vector3(11.8, 14.5, 48), Vector3(28.4, 14.5, 48))
		await _walk("spring_approach", Vector3(43, 31.5, 48), Vector3(43, 39, 48))
		await _walk("east_hall_paving_join", Vector3(49.85, 54.2, 48.01), Vector3(49.85, 62.7, 48.01))
		await _walk("cloud_bridge_and_ends", Vector3(34, 38.6, 48), Vector3(34, 76.5, 48))
		await _walk("star_stair_to_terrace", Vector3(0, 70.5, 60.86), Vector3(0, 78, 64))
		await _walk("star_terrace", Vector3(9, 79.5, 64), Vector3(18.5, 79.5, 64))
	if DisplayServer.get_name() != "headless":
		await _capture_views()
	var survey_only := OS.get_cmdline_user_args().has("--island-survey-only")
	var passed := true
	for row: Dictionary in _samples.values():
		passed = passed and row["points"] > 0 and row["missing"] == 0 and row["out_of_grade"] == 0
	for walk: Dictionary in _walks.values():
		passed = passed and walk["pass"]
	passed = passed and (DisplayServer.get_name() == "headless" or _shots.size() == SHOTS.size())
	var report := {
		"pass": passed, "survey_only": survey_only, "samples": _samples,
		"walks": _walks, "screenshots": _shots,
	}
	var output := FileAccess.open(OUTPUT.path_join("result.json"), FileAccess.WRITE)
	if output != null:
		output.store_string(JSON.stringify(report, "\t"))
		output.close()
	print("VERIFY_V13_ISLAND ", JSON.stringify(report))
	get_tree().quit(0 if output != null and (passed or survey_only) else 1)


func _floor_grid(label: String, region: Rect2, elevation: float, stride: float, ray_top: float = INF,
		filter: Callable = Callable(), grade: Callable = Callable(), required_shape := "") -> void:
	var columns := ceili(region.size.x / stride)
	var rows := ceili(region.size.y / stride)
	var space := _player.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, 1, [_player.get_rid()])
	var missing := 0
	var out_of_grade := 0
	var lowest := INF
	var highest := -INF
	var culprits := {}
	var total := 0
	var samples: Array[Dictionary] = []
	for i in range(columns + 1):
		for j in range(rows + 1):
			var w := lerpf(region.position.x, region.end.x, float(i) / columns)
			var d := lerpf(region.position.y, region.end.y, float(j) / rows)
			var point := Vector2(w, d)
			if filter.is_valid() and not filter.call(point):
				continue
			total += 1
			var expected: float = grade.call(point) if grade.is_valid() else elevation
			var start_y := ray_top if is_finite(ray_top) else expected + 0.36
			ray.from = _island.wp(w, d, start_y)
			ray.to = _island.wp(w, d, expected - 1.10)
			var hit := space.intersect_ray(ray)
			var shape_name := ""
			var height_error := INF
			if hit.is_empty():
				missing += 1
			else:
				var height: float = hit.position.y
				height_error = height - expected
				lowest = minf(lowest, height)
				highest = maxf(highest, height)
				var body: CollisionObject3D = hit.collider
				var owner: Node = body.shape_owner_get_owner(body.shape_find_owner(hit.shape))
				shape_name = str(body.name) + "/" + str(owner.name)
				culprits[shape_name] = culprits.get(shape_name, 0) + 1
				var wrong_shape := not required_shape.is_empty() and not shape_name.ends_with(required_shape)
				if absf(height_error) > 0.12 or hit.normal.y < 0.86 or wrong_shape:
					out_of_grade += 1
				else:
					continue
			if samples.size() < 24:
				samples.append({
					"width": w, "depth": d, "expected_y": expected,
					"delta_y": height_error if is_finite(height_error) else null, "shape": shape_name,
				})
	_samples[label] = {
		"points": total, "missing": missing, "out_of_grade": out_of_grade,
		"min_y": lowest if is_finite(lowest) else null, "max_y": highest if is_finite(highest) else null,
		"shapes": culprits, "examples": samples,
	}


func _is_wet_interior(point: Vector2) -> bool:
	var offset := (point - Masonry.GARDEN_CENTER) / Masonry.GARDEN_RADII
	return offset.length_squared() <= 0.97 * 0.97


func _ramp_height(point: Vector2, first: Vector2, last: Vector2) -> float:
	return lerpf(first.y, last.y, clampf(inverse_lerp(first.x, last.x, point.y), 0.0, 1.0))


func _walk(id: String, start: Vector3, finish: Vector3) -> void:
	_player.set("enabled", true)
	layer.teleport(_island.wp(start.x, start.y, start.z + 0.07))
	for i in range(12):
		await get_tree().physics_frame
	var origin := _player.global_position
	var target: Vector3 = _island.wp(finish.x, finish.y, finish.z)
	var horizontal := Vector3(target.x - origin.x, 0.0, target.z - origin.z)
	var length := horizontal.length()
	var forward := horizontal.normalized()
	_player.set("yaw", atan2(-forward.x, -forward.z))
	var travel := 0.0
	var lowest := origin.y
	var last_progress := 0.0
	var last_progress_tick := 0
	_key_w(true)
	for i in range(900):
		await get_tree().physics_frame
		var position := _player.global_position
		travel = (position - origin).dot(forward)
		lowest = minf(lowest, position.y)
		if travel > last_progress + 0.08:
			last_progress = travel
			last_progress_tick = i
		if travel >= length - 0.35 or lowest < minf(start.z, finish.z) - 0.28 or i - last_progress_tick > 120:
			break
	_key_w(false)
	_walks[id] = {
		"pass": travel >= length - 0.35 and lowest >= minf(start.z, finish.z) - 0.28,
		"intended_m": length, "travelled_m": travel, "min_y": lowest,
	}


func _key_w(down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.pressed = down
	Input.parse_input_event(key)


func _capture_views() -> void:
	_player.set_process(false)
	_player.set_physics_process(false)
	layer.teleport(_island.wp(44, 32, 48.0))
	_player.hide()
	for module in [layer.hud_dock, layer.compass_minimap, layer.story_ui]:
		if module is CanvasLayer:
			module.hide()
	var hud: Control = layer.main.get("hud") as Control
	if is_instance_valid(hud):
		hud.hide()
	var camera := Camera3D.new()
	camera.fov = 68.0
	camera.far = 1200.0
	_island.add_child(camera)
	for row: Array in SHOTS:
		var eye: Vector3 = row[1]
		var target: Vector3 = row[2]
		camera.global_position = _island.wp(eye.x, eye.y, eye.z)
		camera.look_at(_island.wp(target.x, target.y, target.z))
		camera.make_current()
		for frame in range(4):
			await RenderingServer.frame_post_draw
		var filename: String = row[0] + ".png"
		if get_viewport().get_texture().get_image().save_png(OUTPUT.path_join(filename)) == OK:
			_shots.append(filename)
