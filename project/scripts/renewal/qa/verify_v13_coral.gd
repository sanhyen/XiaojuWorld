extends Node
## Starsea Coral Island runtime acceptance. Evidence stays under the isolated profile.

const SiteClear := preload("res://scripts/renewal/site_clear.gd")
const OUTPUT := "user://verify_v13_coral"
const CENTER := Vector3(225.0, 0.8, 450.0)
const SEAWALK := Vector3(225.0, 0.80, 459.0)
const SEA_Y := -2.4
const DOCK_ID := "island_coral"
const OLD_PLACES := {
	"ISLAND_LOBBY": [Vector2(263.5, 421.0), Vector2(15.0, 12.0), "海上迎宾大堂"],
	"VILLA_0": [Vector2(276.0, 426.0), Vector2(12.0, 10.0), "珊瑚水屋"],
	"VILLA_1": [Vector2(280.0, 441.0), Vector2(12.0, 10.0), "珊瑚水屋"],
	"VILLA_2": [Vector2(280.0, 456.0), Vector2(12.0, 10.0), "珊瑚水屋"],
	"VILLA_3": [Vector2(276.0, 471.0), Vector2(12.0, 10.0), "珊瑚水屋"],
}

var layer: Node
var _land: Node3D
var _buildings: Node3D
var _player: CharacterBody3D
var _space: PhysicsDirectSpaceState3D
var _ray: PhysicsRayQueryParameters3D
var _report := {"checks": {}, "walks": {}, "screenshots": [], "pass": false}
var _render := false
var _survey_only := false


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	_land = layer.get("coral_landscape") as Node3D
	_buildings = layer.get("island_arch_rebuild") as Node3D
	_player = layer.get("player") as CharacterBody3D
	_render = DisplayServer.get_name() != "headless"
	_survey_only = OS.get_cmdline_user_args().has("--coral-survey-only")
	var ready := is_instance_valid(_land) and is_instance_valid(_buildings) and is_instance_valid(_player)
	ready = ready and _land.has_method("terrain_height_at") and _land.has_method("get_boardwalk_routes") \
		and _buildings.has_method("get_coral_villas")
	_record("modules", ready)
	if not ready:
		_finish()
		return

	await layer.main.call("start_game", false)
	await _prepare_island()
	_space = _player.get_world_3d().direct_space_state
	_ray = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, 1, [_player.get_rid()])
	var villas: Array = _buildings.call("get_coral_villas")
	var paths: Array = _land.call("get_boardwalk_routes")
	var dock := _coral_dock()
	_record("three_distinct_villas", _three_distinct_villas(villas))
	_record("terrain_extent_and_support", _terrain_audit())
	_record("legacy_removed", _legacy_audit())
	_record("atlas_and_navigation", _atlas_and_navigation(villas, dock))
	_record("boardwalk_grid", _boardwalk_audit(paths))
	_record("marina_geometry", _marina_audit(dock))
	for villa: Dictionary in villas:
		_record("building_" + str(villa["id"]), _building_audit(villa))

	if _survey_only:
		_finish()
		return
	if _render:
		_hide_hud()
		await _capture_aerial()
	await _record_walk("seawalk_landing_transition", _native_landing_link(paths))
	for path: Dictionary in paths:
		var id := str(path.get("id", "coral_walk"))
		var points: PackedVector3Array = path["points"]
		await _record_walk(id, points)
	for villa: Dictionary in villas:
		var id := str(villa["id"])
		await _record_walk("door_" + id, PackedVector3Array([
			villa["approach"], villa["door"], villa["interior"],
		]))
		if _render and bool(_report["walks"]["door_" + id]["pass"]):
			await _capture_third_person(villa)
	for villa: Dictionary in villas:
		var vid := str(villa["id"])
		if vid == "CORAL_SANDS":
			await _record_walk("residential_CORAL_SANDS", PackedVector3Array([
				villa["interior"],
				Vector3(192.2, 1.85, 471.0),
				Vector3(192.2, 1.85, 468.2),
				Vector3(190.2, 1.85, 468.8),
				Vector3(190.2, 1.85, 473.6),
				Vector3(183.3, 1.85, 473.6),
			]))
			if _render:
				await _capture("interior_sands_bedroom.png", Vector3(192.5, 3.85, 472.2), Vector3(188.0, 2.45, 466.5), 66.0)
		elif vid == "CORAL_TIDE" and villa.has("upper_access"):
			var stair_pts := PackedVector3Array(villa["upper_access"])
			stair_pts.append(Vector3(248.2, 7.20, 474.0))
			stair_pts.append(Vector3(248.5, 7.20, 479.0))
			await _record_walk("stair_CORAL_TIDE", stair_pts)
			if _render:
				await _capture("interior_tide_2f_suite.png", Vector3(247.4, 9.25, 468.2), Vector3(256.2, 8.20, 473.2), 68.0)
	if not dock.is_empty():
		await _test_marina(dock)
	if _render:
		await _capture("haiyin_welcome_spot.png", Vector3(261.2, 2.35, 441.8), Vector3(254.0, 2.40, 432.0), 62.0)
	_record("screenshots", not _render or _report["screenshots"].size() >= 8)
	_finish()


func _prepare_island() -> void:
	layer.call("teleport", CENTER + Vector3.UP * 2.0)
	_player.reset_physics_interpolation()
	layer.world.call("prepare_region", CENTER, 160.0)
	for i in range(180):
		await get_tree().process_frame
		if i >= 12 and bool(layer.stream.call("ready_near", CENTER, 155.0)):
			break
	if _land.has_method("_sync_cells"):
		_land.call("_sync_cells")
	if _buildings.has_method("_sync_cells"):
		_buildings.call("_sync_cells")
	var batch4: Node = layer.get("batch4_restyle") as Node
	if is_instance_valid(batch4) and batch4.has_method("flush_pending_cells"):
		batch4.call("flush_pending_cells")
	if _land.has_method("_sync_cells"):
		_land.call("_sync_cells")
	await get_tree().physics_frame


func _terrain_audit() -> Dictionary:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var land_samples := 0
	var valid := 0
	var unsupported: Array[String] = []
	for x in range(154, 298, 2):
		for z in range(393, 507, 2):
			var height := _terrain_height(Vector2(x, z))
			if not is_finite(height) or height < SEA_Y + 0.58:
				continue
			var p := Vector3(x, height, z)
			var hit := _cast(p + Vector3.UP * 0.14, p - Vector3.UP * 0.16)
			land_samples += 1
			lo = lo.min(Vector2(x, z))
			hi = hi.max(Vector2(x, z))
			if not hit.is_empty() and absf(float(hit["position"].y) - height) < 0.16:
				valid += 1
			elif unsupported.size() < 12:
				unsupported.append(str(p) + " " + _hit_name(hit))
	var extent := hi - lo if land_samples > 0 else Vector2.ZERO
	return {
		"pass": extent.x >= 116.0 and extent.x <= 146.0 and extent.y >= 83.0 and extent.y <= 111.0 \
			and land_samples >= 1350 and valid >= land_samples * 0.95,
		"land_width_x_m": extent.x, "land_width_z_m": extent.y, "height_samples": land_samples,
		"supported_samples": valid, "unsupported_examples": unsupported,
	}


func _legacy_audit() -> Dictionary:
	var old_labels: Array[String] = []
	var old_collisions: Array[String] = []
	var visible_shells: Array[String] = []
	var old_interactions: Array[String] = []
	var interactions: Variant = layer.world.get("interactions")
	if interactions is Array:
		for interaction in interactions:
			if not interaction is Dictionary:
				continue
			var id := str(interaction.get("id", ""))
			if id == "ISLAND_LOBBY" or id.begins_with("ISLAND_LOBBY_") \
					or id.begins_with("VILLA_") or id.begins_with("INFO_VILLA_WADE_"):
				old_interactions.append(id)
	for label: Label3D in layer.world.find_children("*", "Label3D", true, false):
		if not label.is_visible_in_tree() or not Rect2(170, 405, 128, 90).has_point(_xz(label.global_position)):
			continue
		for old_id: String in OLD_PLACES:
			if str(label.name).contains(old_id) or label.text.contains(OLD_PLACES[old_id][2]):
				old_labels.append(label.text)
				break

	var coral_cells := 0
	for path: String in ["Cell_1_4", "Cell_1_5", "Cell_2_4", "Cell_2_5", "Cell_3_4", "Cell_3_5",
			"DistantWorld/Far_1_4", "DistantWorld/Far_1_5", "DistantWorld/Far_2_4",
			"DistantWorld/Far_2_5", "DistantWorld/Far_3_4", "DistantWorld/Far_3_5"]:
		var cell: Node = layer.stream.get_node_or_null(NodePath(path))
		if not is_instance_valid(cell):
			continue
		coral_cells += 1
		var far := path.begins_with("DistantWorld/")
		_audit_legacy_geometry(cell, far, visible_shells)
		for legacy_id: String in OLD_PLACES:
			var footprint: Array = OLD_PLACES[legacy_id]
			var midpoint: Vector2 = footprint[0]
			var half: Vector2 = footprint[1] * 0.43
			# Sample above the new terrain to detect surviving walls, floors and roofs.
			for x in range(-2, 3):
				for z in range(-2, 3):
					var q := midpoint + Vector2(x, z) * half / 2.0
					var hit := _cast(Vector3(q.x, 8.6, q.y), Vector3(q.x, 1.1, q.y), 3)
					var body: Node = hit.get("collider") as Node
					if is_instance_valid(body) and cell.is_ancestor_of(body) and not _hit_name(hit).to_lower().contains("terrain"):
						old_collisions.append(legacy_id + " " + _hit_name(hit))
	var distant: Node = layer.stream.get_node_or_null("DistantWorld")
	if is_instance_valid(distant):
		for batch in distant.get_children():
			if str(batch.name).begins_with("FarRealRoofsAndDecks"):
				_audit_legacy_geometry(batch, true, visible_shells)
	return {
		"pass": coral_cells >= 1 and old_labels.is_empty() and old_collisions.is_empty() \
			and visible_shells.is_empty() and old_interactions.is_empty(),
		"stream_cells_observed": coral_cells, "old_labels": old_labels, "old_collisions": old_collisions,
		"old_visuals": visible_shells, "old_interactions": old_interactions,
	}


func _audit_legacy_geometry(cell: Node, far: bool, leftovers: Array[String]) -> void:
	if not _buildings.has_method("_is_legacy_shell_piece"):
		return
	var area := AABB(Vector3(175.0, -2.0, 406.0), Vector3(118.0, 12.0, 84.0))
	for node: GeometryInstance3D in cell.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree() or not area.intersects(node.global_transform * node.get_aabb()):
			continue
		var low := str(node.name).to_lower()
		if low.contains("terrain") or low.contains("strata") or low.contains("water") or low.contains("foliage") \
				or low.contains("bark") or low.contains("shore") or low.contains("road"):
			continue
		if node is MeshInstance3D:
			var bounds: AABB = node.global_transform * node.get_aabb()
			if _is_old_shell(bounds, Color.WHITE, false, node.name, far):
				leftovers.append(str(node.get_path()))
		elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null:
			var mesh: MultiMesh = node.multimesh
			var buffer := SiteClear.get_valid_buffer(mesh, false)
			if buffer.is_empty():
				continue
			var local_bounds := mesh.mesh.get_aabb()
			for i in range(mesh.instance_count):
				var shape_xf := node.global_transform * SiteClear.get_instance_xf(mesh, buffer, i)
				var instance_bounds: AABB = shape_xf * local_bounds
				if not area.intersects(instance_bounds):
					continue
				var color := SiteClear.get_instance_col(mesh, buffer, i)
				if _is_old_shell(instance_bounds, color, mesh.use_colors, node.name, far):
					leftovers.append("%s[%d]" % [node.get_path(), i])
					break


func _is_old_shell(bounds: AABB, color: Color, has_color: bool, node_name: String, far: bool) -> bool:
	return bool(_buildings.call("_is_legacy_shell_piece", bounds.get_center(), bounds.size.abs(), color, has_color, node_name, far))


func _three_distinct_villas(villas: Array) -> bool:
	if villas.size() != 3:
		return false
	var ids := {}
	var quadrants := {}
	for villa: Dictionary in villas:
		var id := str(villa["id"])
		var delta: Vector2 = _xz(villa["center"]) - _xz(CENTER)
		var quadrant := Vector2i(signi(roundi(delta.x)), signi(roundi(delta.y)))
		if id.is_empty() or OLD_PLACES.has(id) or ids.has(id) or quadrants.has(quadrant):
			return false
		ids[id] = true
		quadrants[quadrant] = true
	return true


func _building_audit(villa: Dictionary) -> Dictionary:
	var center: Vector3 = villa["center"]
	var door: Vector3 = villa["door"]
	var outward: Vector3 = villa["outward"]
	var interior: Vector3 = villa["interior"]
	var roof_probe: Vector3 = villa["roof_probe"]
	var right := Vector3.UP.cross(outward).normalized()
	var relief := center.y - _terrain_height(_xz(center))
	var failures: Array[String] = []
	var min_ceiling := INF
	var walkable_floor := 0
	var door_samples := 0
	for span in [-1.0, 0.0, 1.0]:
		for depth in [0.0, 1.0]:
			var p: Vector3 = interior + right * span - outward * depth
			var floor_hit := _cast(p + Vector3.UP * 0.20, p - Vector3.UP * 0.15)
			if not floor_hit.is_empty() and _buildings.is_ancestor_of(floor_hit["collider"]):
				walkable_floor += 1
			else:
				failures.append("floor " + str(p) + " " + _hit_name(floor_hit))
			var ceiling := _cast(p + Vector3.UP * 0.18, p + Vector3.UP * 12.0)
			if not ceiling.is_empty() and _buildings.is_ancestor_of(ceiling["collider"]):
				min_ceiling = minf(min_ceiling, float(ceiling["position"].y) - center.y)
			else:
				failures.append("ceiling " + str(p) + " " + _hit_name(ceiling))

	for col in range(-4, 5):
		for height: float in [0.12, 0.8, 1.5, 2.2, 2.9, 3.60]:
			var ray_at := door + right * (col * 0.4) + Vector3.UP * height
			var hit := _cast(ray_at + outward * 0.65, ray_at - outward * 0.65, 3)
			door_samples += 1
			if not hit.is_empty():
				failures.append("opening " + str(ray_at) + " " + _hit_name(hit))
	var roof := _cast(roof_probe + Vector3.UP * 22.0, roof_probe + Vector3.UP * 4.55)
	var roof_owner := _hit_name(roof)
	var roof_is_structural := not roof.is_empty() and _buildings.is_ancestor_of(roof["collider"]) \
		and roof_owner.to_lower().contains("roof") and (int(roof["collider"].collision_layer) & 1) != 0
	var expected := float(villa["clear_height"])
	return {
		"pass": failures.is_empty() and walkable_floor == 6 and door_samples == 54 and roof_is_structural \
			and relief >= 0.60 and relief <= 1.20 and min_ceiling >= maxf(4.6, expected - 0.05),
		"floor_over_terrain_m": relief, "ceiling_clearance_m": min_ceiling if is_finite(min_ceiling) else null,
		"opening_width_tested_m": 3.2, "opening_height_tested_m": 3.6,
		"floor_support_samples": walkable_floor, "door_clear_samples": door_samples,
		"roof_collision_layer_1": roof_is_structural, "roof": roof_owner,
		"failures": failures.slice(0, 15),
	}


func _boardwalk_audit(paths: Array) -> Dictionary:
	var maximum_slope := 0.0
	var samples := 0
	var missing := 0
	var grade := 0
	var submerged_segments := 0
	var horizontal_distance := 0.0
	var problems: Array[String] = []
	var ids := PackedStringArray()
	for path: Dictionary in paths:
		var id := str(path["id"])
		var points: PackedVector3Array = path["points"]
		var width := float(path["width"])
		ids.append(id)
		for i in range(points.size() - 1):
			var a := points[i]
			var b := points[i + 1]
			var run := _xz(a).distance_to(_xz(b))
			if run < 0.015:
				grade += 1
				continue
			horizontal_distance += run
			maximum_slope = maxf(maximum_slope, rad_to_deg(atan2(absf(b.y - a.y), run)))
			if _terrain_height(_xz((a + b) * 0.5)) < SEA_Y:
				submerged_segments += 1
			var sides := (b - a).cross(Vector3.UP).normalized()
			var divisions := maxi(1, ceili(run / 0.72))
			for k in range(divisions):
				for lateral: float in [-0.25, 0.0, 0.25]:
					var p := a.lerp(b, (float(k) + 0.5) / divisions) + sides * width * lateral
					var hit := _cast(p + Vector3.UP * 0.80, p - Vector3.UP * 0.85)
					samples += 1
					var missing_support := hit.is_empty()
					var wrong_grade := not missing_support and (absf(float(hit["position"].y) - p.y) > 0.20 \
						or float(hit["normal"].y) < cos(deg_to_rad(23.0)))
					if missing_support:
						missing += 1
					elif wrong_grade:
						grade += 1
					if (missing_support or wrong_grade) and problems.size() < 20:
						problems.append(id + " " + str(p) + " " + _hit_name(hit) + " " + str(hit.get("position", "")))
	return {
		"pass": paths.size() >= 4 and samples >= 300 and missing == 0 and grade == 0 and maximum_slope <= 20.0 \
			and submerged_segments >= 1,
		"paths": ids, "horizontal_m": snappedf(horizontal_distance, 0.01), "maximum_grade_deg": maximum_slope,
		"over_water_segments": submerged_segments, "samples": samples, "missing": missing, "off_grade": grade,
		"examples": problems,
	}


func _atlas_and_navigation(villas: Array, dock: Dictionary) -> Dictionary:
	var atlas: RefCounted = layer.get("atlas_data") as RefCounted
	var guidance: Node = layer.get("road_guidance") as Node
	var failed: Array[String] = []
	var layouts := {}
	var connections := {}
	if atlas == null or guidance == null or dock.is_empty():
		return {"pass": false, "failure": "atlas, guidance or marina missing"}
	var places: Dictionary = atlas.get("places_by_id")
	for old_id: String in OLD_PLACES:
		if places.has(old_id) or not (atlas.call("get_building_blueprint", old_id) as Dictionary).is_empty():
			failed.append(old_id + " remains in the atlas")
	var harbor: Vector3 = dock["landing"]
	var targets: Array[Dictionary] = [{"id": DOCK_ID, "at": harbor}]
	for villa: Dictionary in villas:
		var id := str(villa["id"])
		var place: Dictionary = places.get(id, {})
		var blueprint: Dictionary = atlas.call("get_building_blueprint", id)
		var floors: Array = blueprint.get("floors", [])
		var safe: Vector3 = place.get("safe", Vector3.INF)
		var floor_support := _cast(safe + Vector3.UP * 0.8, safe - Vector3.UP * 0.8) if safe.is_finite() else {}
		if place.is_empty() or floors.is_empty() or floor_support.is_empty() \
				or _xz(safe).distance_to(_xz(villa["door"])) > 12.0:
			failed.append(id + " atlas landing or blueprint missing")
		else:
			var first_floor: Dictionary = floors.front()
			var named := str(first_floor.get("title", ""))
			if named.is_empty() or layouts.has(named) or (first_floor.get("rooms", []) as Array).is_empty():
				failed.append(id + " blueprint lacks differentiated floor details")
			layouts[named] = true
		targets.append({"id": id, "at": villa["approach"]})
	for target: Dictionary in targets:
		var id := str(target["id"])
		var into: Vector3 = target["at"]
		var walk: Dictionary = guidance.call("_find_astar_path", SEAWALK, into)
		var points: Array = walk.get("points", [])
		var used_graph := bool(walk.get("used_graph", false))
		var uses_boardwalk := bool(walk.get("uses_coral_boardwalk", false))
		connections[id] = {"waypoints": points.size(), "used_graph": used_graph, "uses_boardwalk": uses_boardwalk}
		if not used_graph or not uses_boardwalk or points.size() < 3:
			failed.append(id + " A* fallback or misses boardwalk")
	return {"pass": failed.is_empty(), "failures": failed, "routes_from_seawalk": connections,
		"distinct_blueprints": layouts.keys()}


func _coral_dock() -> Dictionary:
	var cruise: Node = layer.get("river_cruise") as Node
	if not is_instance_valid(cruise):
		return {}
	for record: Dictionary in cruise.get("docks"):
		if str(record["id"]) == DOCK_ID:
			return record
	return {}


func _marina_audit(dock: Dictionary) -> Dictionary:
	if dock.is_empty():
		return {"pass": false, "failure": "dock missing"}
	var tip: Vector3 = dock["pier_tip"]
	var land: Vector3 = dock["landing"]
	var boat: Vector3 = dock["spawn_pos"]
	var probes: Array[Dictionary] = []
	var valid := true
	for p: Vector3 in [tip, land, SEAWALK]:
		var support := _cast(p + Vector3.UP * 0.9, p - Vector3.UP * 0.55)
		var ok := not support.is_empty()
		probes.append({"position": str(p), "on_support": ok, "collision": _hit_name(support)})
		valid = valid and ok
	var navigable := bool(layer.river_cruise.call("_is_water_navigable", _xz(boat)))
	var points: PackedVector3Array = dock.get("walk_points", PackedVector3Array())
	var highest_grade := 0.0
	for i in range(points.size() - 1):
		var run := _xz(points[i]).distance_to(_xz(points[i + 1]))
		highest_grade = maxf(highest_grade, rad_to_deg(atan2(absf(points[i + 1].y - points[i].y), run)))
	return {"pass": valid and navigable and points.size() >= 3 and highest_grade <= 20.0,
		"walkable_pier_land_and_seawalk": probes, "max_pier_grade_deg": highest_grade,
		"water_at_boat": navigable, "boat_position": str(boat)}


func _native_landing_link(paths: Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	var bay: Dictionary = layer.world.get("spec").get("bay_layout", {})
	for route: Dictionary in bay.get("sea_walk", {}).get("routes", []):
		if route.get("id") == "island_landing":
			for p: Array in route.get("points", []):
				result.append(Vector3(p[0], float(p[1]) + SEA_Y, p[2]))
			break
	if result.is_empty():
		return result
	for branch: Dictionary in paths:
		var bid := str(branch.get("id", ""))
		if bid == "harbor_axis" or bid == "welcome":
			var branch_points: PackedVector3Array = branch["points"]
			if branch_points.size() >= 2 and branch_points[0].distance_to(result[-1]) < 0.12:
				result.append_array(branch_points.slice(1, mini(3, branch_points.size())))
				return result
	return PackedVector3Array()


func _record_walk(id: String, points: PackedVector3Array) -> void:
	var row := await _walk(points)
	_report["walks"][id] = row
	print("CORAL_WALK ", id, " ", JSON.stringify(row))


func _walk(points: PackedVector3Array) -> Dictionary:
	if points.size() < 2:
		return {"pass": false, "failure": "empty path"}
	await _settle(points[0])
	var before_recovery := int(layer.safety.get("recover_count")) if layer.safety != null else 0
	var grounded := 0
	var ticks := 0
	var stopped_at := -1
	var traversed := 0.0
	var previous := _player.global_position
	_key(KEY_W, true)
	for waypoint in range(1, points.size()):
		var target := points[waypoint]
		var min_dist := _xz(_player.global_position).distance_to(_xz(target))
		var budget := maxi(80, ceili(min_dist * 60.0 / 2.0))
		var stagnant := 0
		var reached := false
		for frame in range(budget):
			var offset := _xz(target - _player.global_position)
			if offset.length() <= 0.52 and absf(target.y - _player.global_position.y) <= 0.43:
				reached = true
				break
			_player.set("yaw", atan2(-offset.x, -offset.y))
			await get_tree().physics_frame
			ticks += 1
			grounded += int(_player.is_on_floor())
			var moved := _xz(_player.global_position).distance_to(_xz(previous))
			traversed += moved
			stagnant = stagnant + 1 if moved < 0.014 else 0
			previous = _player.global_position
			if stagnant > 80:
				break
		if not reached:
			stopped_at = waypoint
			break
	_key(KEY_W, false)
	await get_tree().physics_frame
	var ground_ratio := float(grounded) / maxi(1, ticks)
	var recovery := int(layer.safety.get("recover_count")) - before_recovery if layer.safety != null else 0
	return {
		"pass": stopped_at == -1 and ground_ratio >= 0.87 and recovery == 0,
		"waypoints": points.size(), "stopped_at": stopped_at, "expected": str(points[stopped_at] if stopped_at >= 0 else points[-1]),
		"arrived": str(_player.global_position), "distance_m": snappedf(traversed, 0.01),
		"grounded_ratio": snappedf(ground_ratio, 0.001), "water_rescues": recovery,
		"blockers": _blocking_contacts(),
	}


func _test_marina(dock: Dictionary) -> void:
	var pier: Vector3 = dock["pier_tip"]
	var shore: Vector3 = dock["landing"]
	var cruise: Node = layer.river_cruise
	var points: PackedVector3Array = dock.get("walk_points", PackedVector3Array())
	if points.size() < 2:
		# Follow the live deck's vertical grade instead of interpolating the two ramps.
		for step in range(9):
			var p := shore.lerp(pier, float(step) / 8.0)
			var support := _cast(p + Vector3.UP * 2.0, p - Vector3.UP * 2.0)
			if not support.is_empty():
				points.append(support["position"])
	if not points.is_empty() and _xz(points[0]).distance_to(_xz(pier)) < _xz(points[-1]).distance_to(_xz(pier)):
		points.reverse()
	await _record_walk("marina_pier", points)
	if _render:
		await _capture("05_coral_marina.png", pier + Vector3(-21.0, 20.0, -25.0), shore + Vector3(8.0, 0.5, 4.0), 59.0)
	if not bool(_report["walks"]["marina_pier"]["pass"]):
		_record("marina_board_and_land", false)
		return
	await _press(KEY_E)
	var boarded := bool(cruise.get("active")) and str(cruise.get("current_dock_id")) == DOCK_ID
	if not boarded:
		_record("marina_board_and_land", {"pass": false, "boarding": false})
		return
	await _press(KEY_F)
	for i in range(12):
		await get_tree().physics_frame
	var ashore := not bool(cruise.get("active")) and _xz(_player.global_position).distance_to(_xz(shore)) < 4.0
	_record("marina_board_and_land", {"pass": boarded and ashore, "boarding": boarded, "landing": ashore,
		"landed_at": str(_player.global_position)})


func _settle(pos: Vector3) -> void:
	_key(KEY_W, false)
	_player.set("enabled", true)
	layer.call("teleport", pos + Vector3.UP * 0.18)
	_player.reset_physics_interpolation()
	for i in range(15):
		await get_tree().physics_frame


func _blocking_contacts() -> Array[String]:
	var out: Array[String] = []
	for i in range(_player.get_slide_collision_count()):
		var contact := _player.get_slide_collision(i)
		var object := contact.get_collider() as Node
		if object != null and contact.get_normal().y < 0.65:
			out.append(str(object.get_path()) + " " + str(contact.get_normal()))
	return out


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _press(code: Key) -> void:
	_key(code, true)
	await get_tree().process_frame
	_key(code, false)
	await get_tree().process_frame


func _terrain_height(point: Vector2) -> float:
	return float(_land.call("terrain_height_at", point.x, point.y))


func _cast(from: Vector3, to: Vector3, mask := 1) -> Dictionary:
	_ray.from = from
	_ray.to = to
	_ray.collision_mask = mask
	return _space.intersect_ray(_ray)


func _hit_name(hit: Dictionary) -> String:
	var body := hit.get("collider") as CollisionObject3D
	if not is_instance_valid(body):
		return ""
	var shape: Node = body.shape_owner_get_owner(body.shape_find_owner(hit["shape"]))
	return str(body.get_path()) + ("/" + str(shape.name) if is_instance_valid(shape) else "")


func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _hide_hud() -> void:
	for ui in [layer.main.get("hud"), layer.get("hud_dock"), layer.get("compass_minimap"), layer.get("story_ui")]:
		if ui is CanvasItem or ui is CanvasLayer:
			ui.hide()


func _capture_aerial() -> void:
	await _capture("01_coral_aerial.png", Vector3(222.0, 118.0, 545.0), CENTER, 56.0)
	await _capture("02_coral_west_lagoon.png", Vector3(154.0, 24.0, 502.0), Vector3(196.0, 2.5, 462.0), 58.0)
	await _capture("03_coral_east_harbor.png", Vector3(292.0, 24.0, 506.0), Vector3(244.0, 2.5, 456.0), 58.0)
	await _capture("04_coral_north_dock.png", Vector3(185.0, 22.0, 385.0), Vector3(236.0, 2.5, 426.0), 58.0)


func _capture_third_person(villa: Dictionary) -> void:
	var id := str(villa["id"]).to_lower()
	var outward: Vector3 = villa["outward"]
	var right := Vector3.UP.cross(outward).normalized()
	var player_pos := _player.global_position
	_player.set("yaw", atan2(outward.x, outward.z))
	var eye := player_pos + outward * 2.34 + right * 1.16 + Vector3.UP * 2.10
	var look := player_pos - outward * 3.4 + Vector3.UP * 1.30
	await _capture("interior_" + id + ".png", eye, look, 65.0)


func _capture(file: String, at: Vector3, target: Vector3, fov: float) -> void:
	var original := get_viewport().get_camera_3d()
	var shot := Camera3D.new()
	shot.fov = fov
	shot.far = 1300.0
	add_child(shot)
	shot.global_position = at
	shot.look_at(target, Vector3.UP)
	shot.make_current()
	for i in range(7):
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if not image.is_empty() and image.save_png(OUTPUT.path_join(file)) == OK:
		_report["screenshots"].append(file)
	if is_instance_valid(original):
		original.make_current()
	shot.queue_free()


func _record(id: String, value: Variant) -> void:
	_report["checks"][id] = value


func _finish() -> void:
	var passed := true
	for group in [_report["checks"], _report["walks"]]:
		for id: String in group:
			var check: Variant = group[id]
			var ok := bool(check.get("pass", false)) if check is Dictionary else bool(check)
			passed = passed and ok
			if not ok:
				print("CORAL_FAIL ", id, " ", JSON.stringify(check))
	_report["pass"] = passed
	_report["survey_only"] = _survey_only
	var writer := FileAccess.open(OUTPUT.path_join("result.json"), FileAccess.WRITE)
	if writer != null:
		writer.store_string(JSON.stringify(_report, "\t"))
		writer.close()
	print("VERIFY_V13_CORAL pass=", passed, " checks=", _report["checks"].size(), " walks=", _report["walks"].size(),
		" shots=", _report["screenshots"].size())
	get_tree().quit(0 if passed and writer != null else 1)
