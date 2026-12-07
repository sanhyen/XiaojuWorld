extends Node
## Clean native streamed world cell loader (VanillaCellStreamer).
## Auto-uses statically pre-cleaned assets/world_clean when present, falling back cleanly to stream_precision160.

const WIDE_VIEW_ORTHO_SIZE := 320.0
const CLEAN_STREAM_FOLDER := "res://assets/world_clean"

var folder := "res://assets/world/stream_precision160"
var world
var manifest
var records: Dictionary = {}
var loaded: Dictionary = {}
var pending: Dictionary = {}
var failures: Dictionary = {}
var far_root: Node3D
var far_cells: Dictionary = {}
var far_lod_schema := 0
var wide_view_lod := false
var foci: Array[Vector3] = [Vector3(32, 17, 93)]
var urgent: Array[Vector3] = []
var load_radius := 184.0
var unload_radius := 268.0
var requests_per_tick := 1
var update_elapsed := 0.0
var load_events := 0
var unload_events := 0
var peak_cells := 0
var instantiate_ms: Array = []
var last_error := ""
var background_loading := true
var far_box_faces = preload("res://scripts/far_box_faces110.gd").new()
var opaque_order = preload("res://scripts/opaque_order110.gd").new()


func shutdown() -> void:
	set_process(false)
	opaque_order.clear()
	if RenderingServer.frame_pre_draw.is_connected(update_far_box_faces):
		RenderingServer.frame_pre_draw.disconnect(update_far_box_faces)
	if background_loading:
		for id in pending:
			var path: String = records[id].path
			var status := ResourceLoader.load_threaded_get_status(path)
			if status in [ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED]:
				ResourceLoader.load_threaded_get(path)
	pending.clear()
	urgent.clear()


func _exit_tree() -> void:
	shutdown()


func _ready() -> void:
	if world.layout != null:
		folder = world.layout.config.stream_folder
	var use_clean := ResourceLoader.exists(CLEAN_STREAM_FOLDER + "/far.scn") and not OS.get_cmdline_user_args().has("--raw-world=1")
	background_loading = DisplayServer.get_name() != "headless"
	manifest = load(folder + "/manifest.tres")
	if manifest == null:
		last_error = "世界资源清单缺失"
		push_error(last_error)
		return
	world.interactions = manifest.interactions.duplicate(true)
	world.building_bounds = manifest.building_bounds.duplicate(true)
	world.path_corridors = manifest.path_corridors.duplicate(true)
	preload("res://scripts/creative_registry110.gd").apply(world, manifest.authored_counts)
	for record in manifest.cells:
		var rec: Dictionary = record.duplicate() if use_clean else record
		if use_clean:
			var clean_cell := CLEAN_STREAM_FOLDER + "/cell_" + str(rec.id) + ".scn"
			if ResourceLoader.exists(clean_cell):
				rec["path"] = clean_cell
		records[rec.id] = rec
	var global_path := (CLEAN_STREAM_FOLDER + "/global.scn") if (use_clean and ResourceLoader.exists(CLEAN_STREAM_FOLDER + "/global.scn")) else (folder + "/global.scn")
	var far_path := (CLEAN_STREAM_FOLDER + "/far.scn") if use_clean else (folder + "/far.scn")
	var global_scene: PackedScene = load(global_path)
	add_child(global_scene.instantiate())
	var far_scene: PackedScene = load(far_path)
	far_root = far_scene.instantiate()
	add_child(far_root)
	far_lod_schema = int(far_root.get_meta("far_lod_schema", 0))
	far_box_faces.bind(far_root)
	RenderingServer.frame_pre_draw.connect(update_far_box_faces)
	for id in records:
		var cell: Node3D = far_root.get_node_or_null("Far_" + id)
		if cell != null:
			far_cells[id] = cell
	print("STREAM_READY %d cells; detail is not resident (clean=%s)" % [records.size(), str(use_clean)])


func prefetch_spawn_cells(default_pos: Vector3 = Vector3(289.0, 6.0, 248.0)) -> void:
	if not background_loading or manifest == null:
		return
	var spawn_pt := default_pos
	var save_path := "user://save/precision_v1/progress.json"
	if FileAccess.file_exists(save_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if parsed is Dictionary:
			var raw_p: Variant = (parsed as Dictionary).get("payload", parsed)
			if raw_p is String:
				raw_p = JSON.parse_string(raw_p as String)
			if raw_p is Dictionary:
				var pa: Variant = (raw_p as Dictionary).get("position", [])
				if pa is Array and (pa as Array).size() >= 3:
					spawn_pt = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
	foci = [spawn_pt]
	var near_cands: Array = []
	for id in records:
		if loaded.has(id) or pending.has(id):
			continue
		var d := distance_to_cell(spawn_pt, records[id])
		if d <= 52.0:
			near_cands.append([d, id])
	near_cands.sort_custom(func(a, b): return a[0] < b[0])
	for item in near_cands.slice(0, 4):
		var cid: String = item[1]
		if ResourceLoader.load_threaded_request(records[cid].path, "PackedScene", false, ResourceLoader.CACHE_MODE_IGNORE) == OK:
			pending[cid] = true


func refresh_cell_visibility(id: String) -> void:
	if loaded.has(id):
		loaded[id].visible = not wide_view_lod
	var far: Node3D = far_cells.get(id)
	if far != null:
		far.visible = wide_view_lod or not loaded.has(id)


func update_view_lod() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var requested: bool = far_lod_schema >= 2 and camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL and camera.size >= WIDE_VIEW_ORTHO_SIZE
	if requested == wide_view_lod:
		return
	wide_view_lod = requested
	for id in records:
		refresh_cell_visibility(id)


func distance_to_cell(point: Vector3, record: Dictionary) -> float:
	var center: Vector3 = record.center
	return Vector2(maxf(absf(point.x - center.x) - 48.0, 0.0), maxf(absf(point.z - center.z) - 48.0, 0.0)).length()


func wanted_distance(record: Dictionary) -> float:
	var distance := INF
	for point in foci:
		distance = minf(distance, distance_to_cell(point, record))
	for point in urgent:
		distance = minf(distance, distance_to_cell(point, record))
	return distance


func set_foci(points: Array) -> void:
	foci.clear()
	for point in points:
		if point is Vector3:
			foci.append(point)


func _process(delta: float) -> void:
	if manifest == null:
		return
	update_view_lod()
	var is_urgent := not urgent.is_empty()
	var main_node: Node = world.get_parent() if world != null else null
	var p_node: Variant = main_node.get("player") if main_node != null else null
	var game_active := main_node != null and (bool(main_node.get("active_game")) or (p_node is Node and bool(p_node.get("enabled"))))
	if not is_urgent and not game_active:
		return
	var inst_budget := 4 if is_urgent else 1
	var inst_count := 0
	for id in pending.keys():
		var path: String = records[id].path
		var status := ResourceLoader.load_threaded_get_status(path) if background_loading else ResourceLoader.THREAD_LOAD_LOADED
		if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			last_error = "无法读取世界区域 " + id
			failures[id] = last_error
			pending.erase(id)
			push_error(last_error)
			continue
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			continue
		var scene: PackedScene = ResourceLoader.load_threaded_get(path) if background_loading else ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
		pending.erase(id)
		if wanted_distance(records[id]) > unload_radius:
			continue
		var start := Time.get_ticks_usec()
		var cell := scene.instantiate()
		add_child(cell)
		loaded[id] = cell
		world.bind_stream_nodes(cell, true)
		refresh_cell_visibility(id)
		opaque_order.bind_cell(cell, str(id))
		load_events += 1
		peak_cells = maxi(peak_cells, loaded.size())
		instantiate_ms.append((Time.get_ticks_usec() - start) / 1000.0)
		inst_count += 1
		if inst_count >= inst_budget:
			break
	update_elapsed += delta
	if not is_urgent and update_elapsed < 0.12:
		return
	update_elapsed = 0.0
	var candidates: Array = []
	var unloaded_this_tick := false
	for id in records:
		var distance := wanted_distance(records[id])
		if distance <= load_radius and not loaded.has(id) and not pending.has(id) and not failures.has(id):
			candidates.append([distance, id])
		elif distance > unload_radius and loaded.has(id) and pending.is_empty() and not is_urgent:
			opaque_order.unbind_cell(str(id))
			var cell: Node = loaded[id]
			world.bind_stream_nodes(cell, false)
			remove_child(cell)
			cell.queue_free()
			loaded.erase(id)
			unload_events += 1
			refresh_cell_visibility(id)
			unloaded_this_tick = true
	if unloaded_this_tick:
		return
	candidates.sort_custom(func(a, b): return a[0] < b[0])
	var max_req := 4 if is_urgent else requests_per_tick
	for index in mini(maxi(0, max_req - pending.size()), candidates.size()):
		var id: String = candidates[index][1]
		var error := ResourceLoader.load_threaded_request(records[id].path, "PackedScene", false, ResourceLoader.CACHE_MODE_IGNORE) if background_loading else OK
		if error == OK:
			pending[id] = true
		else:
			last_error = "区域加载请求失败 " + id
			failures[id] = last_error
			push_error(last_error)


func update_far_box_faces() -> void:
	if is_inside_tree() and far_root != null:
		var camera: Camera3D = get_viewport().get_camera_3d()
		far_box_faces.update(camera)
		opaque_order.update(camera)


func point_ready(point: Vector3) -> bool:
	var id := "%d_%d" % [floori(point.x / 96.0), floori(point.z / 96.0)]
	return (not records.has(id)) or loaded.has(id)


func ready_near(point: Vector3, radius: float) -> bool:
	for id in records:
		if distance_to_cell(point, records[id]) <= radius and not loaded.has(id):
			return false
	return true


func prepare(point: Vector3, radius: float = 110.0) -> bool:
	if manifest == null:
		return false
	for id in failures.keys():
		if distance_to_cell(point, records[id]) <= load_radius:
			failures.erase(id)
	urgent.append(point)
	# Immediately queue nearest urgent cells without waiting for next timer tick
	var init_cands: Array = []
	for id in records:
		var d := distance_to_cell(point, records[id])
		if d <= radius and not loaded.has(id) and not pending.has(id) and not failures.has(id):
			init_cands.append([d, id])
	init_cands.sort_custom(func(a, b): return a[0] < b[0])
	for item in init_cands.slice(0, 4):
		var cid: String = item[1]
		var err := ResourceLoader.load_threaded_request(records[cid].path, "PackedScene", false, ResourceLoader.CACHE_MODE_IGNORE) if background_loading else OK
		if err == OK:
			pending[cid] = true
	var deadline := Time.get_ticks_msec() + 30000
	while not ready_near(point, radius):
		var relevant_failure := false
		for id in failures:
			if distance_to_cell(point, records[id]) <= radius:
				relevant_failure = true
				break
		if Time.get_ticks_msec() > deadline or relevant_failure:
			urgent.erase(point)
			last_error = "区域准备未完成，请重试"
			return false
		await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	urgent.erase(point)
	return true


func diagnostics() -> Dictionary:
	return {
		"total_cells": records.size(),
		"loaded_cells": loaded.size(),
		"pending_cells": pending.size(),
		"loaded_ids": loaded.keys(),
		"load_events": load_events,
		"unload_events": unload_events,
		"peak_cells": peak_cells,
		"load_radius": load_radius,
		"unload_radius": unload_radius,
		"errors": failures,
		"background_loading": background_loading,
		"far_lod_schema": far_lod_schema,
		"wide_view_lod": wide_view_lod,
		"far_lod_counts": far_root.get_meta("far_lod_counts", {}) if far_root != null else {},
		"far_box_faces110": far_box_faces.diagnostics(),
		"static_memory_bytes": OS.get_static_memory_usage(),
	}
