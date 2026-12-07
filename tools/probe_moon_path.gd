extends SceneTree
## Read-only targeted verifier for #86: 云礁支径 (497.2..502.0, -620.0) & MoonGateRing (502, 149, -602).

const WATCHDOG_SEC := 120.0
const TEST_XS: Array[float] = [497.2, 498.4, 499.6, 500.8, 502.0]
const TEST_Z := -620.0

var _done := false


func _initialize() -> void:
	create_timer(WATCHDOG_SEC).timeout.connect(func() -> void:
		if not _done:
			push_error("PROBE_MOON_PATH timeout")
			quit(3)
	)
	call_deferred("_run")


func _collect_vis_tris(root_node: Node, rect: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if not mi.visible or mi.mesh == null:
			continue
		var nm := str(mi.name)
		var pnm := str(mi.get_parent().name) if mi.get_parent() != null else ""
		if not (nm.begins_with("IslandArt") or pnm == "SkyIslandArt" or nm == "MoonGateRing"):
			continue
		var xf := mi.global_transform
		var ab := xf * mi.mesh.get_aabb()
		var r2 := Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z)
		if not r2.intersects(rect):
			continue
		var tris := PackedVector3Array()
		for s in range(mi.mesh.get_surface_count()):
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.is_empty():
				continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if vs.is_empty():
				continue
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			if idx.is_empty():
				for k in range(0, vs.size() - 2, 3):
					tris.append(xf * vs[k])
					tris.append(xf * vs[k + 1])
					tris.append(xf * vs[k + 2])
			else:
				for k in range(0, idx.size() - 2, 3):
					tris.append(xf * vs[idx[k]])
					tris.append(xf * vs[idx[k + 1]])
					tris.append(xf * vs[idx[k + 2]])
		out.append({"name": nm, "parent": pnm, "tris": tris, "aabb": ab})
	return out


func _ray_vis(meshes: Array[Dictionary], x: float, z: float, min_y: float, max_y: float) -> Dictionary:
	var best_y := -9999.0
	var best_nm := ""
	var ro := Vector3(x, max_y, z)
	var rd := Vector3(0.0, -1.0, 0.0)
	for m in meshes:
		if str(m["name"]) == "MoonGateRing":
			continue
		var ab: AABB = m["aabb"]
		if x < ab.position.x - 0.1 or x > ab.end.x + 0.1 or z < ab.position.z - 0.1 or z > ab.end.z + 0.1:
			continue
		var tris: PackedVector3Array = m["tris"]
		for k in range(0, tris.size() - 2, 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(ro, rd, tris[k], tris[k + 1], tris[k + 2])
			if hit != null:
				var hp: Vector3 = hit
				if hp.y >= min_y and hp.y <= max_y and hp.y > best_y:
					best_y = hp.y
					best_nm = str(m["name"])
	return {"hit": best_y > -9000.0, "y": best_y, "mesh": best_nm}


func _run() -> void:
	var packed := ResourceLoader.load("res://scenes/world/main.tscn") as PackedScene
	if packed == null:
		push_error("Cannot load main.tscn")
		quit(2)
		return
	var main := packed.instantiate()
	root.add_child(main)
	var layer: Node = null
	for _w in range(180):
		await process_frame
		layer = main.find_child("RenewalLayer", true, false)
		if layer != null and layer.get("sky_expansion") != null and layer.get("reality_cleaner") != null:
			break
	if main.has_method("start_game"):
		await main.call("start_game", false)
	for _i in range(25):
		await process_frame

	var world: Node = layer.get("world")
	var player: CharacterBody3D = layer.get("player") as CharacterBody3D
	var cleaner: Node = layer.get("reality_cleaner")
	var cp := Vector3(500.0, 146.5, -620.0)
	for _r in range(15):
		if world != null and world.has_method("prepare_region"):
			world.call("prepare_region", cp, 90.0)
		await process_frame
	await physics_frame
	await physics_frame

	var space := player.get_world_3d().direct_space_state
	var excl: Array[RID] = [player.get_rid()]
	var meshes := _collect_vis_tris(world, Rect2(488.0, -632.0, 28.0, 38.0))
	var ring_node: Node3D = world.find_child("MoonGateRing", true, false) as Node3D

	var all_ok := true
	var pts_report: Array[Dictionary] = []
	for x in TEST_XS:
		var vr := _ray_vis(meshes, x, TEST_Z, 140.0, 156.0)
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 154.0, TEST_Z), Vector3(x, 136.0, TEST_Z))
		q.exclude = excl
		var ph := space.intersect_ray(q)
		var vis_y: float = float(vr["y"]) if bool(vr["hit"]) else -9999.0
		var phys_y: float = (ph["position"] as Vector3).y if not ph.is_empty() else -9999.0
		var diff: float = absf(vis_y - phys_y)
		var col_nm := str((ph["collider"] as Node).name) if (not ph.is_empty() and ph["collider"] is Node) else ""
		var pt_ok := bool(vr["hit"]) and (not ph.is_empty()) and diff <= 0.05 and absf(phys_y - 146.0) <= 0.15
		if not pt_ok:
			all_ok = false
		pts_report.append({
			"x": x, "z": TEST_Z,
			"vis_y": snappedf(vis_y, 0.001), "vis_mesh": str(vr["mesh"]),
			"phys_y": snappedf(phys_y, 0.001), "collider": col_nm,
			"diff": snappedf(diff, 0.001), "ok": pt_ok,
		})

	# Player drop & walk check along 云礁支径 (497.2 -> 502.0, z=-620.0)
	player.global_position = Vector3(497.2, 146.35, TEST_Z)
	player.velocity = Vector3.ZERO
	for _i in range(25):
		await physics_frame
	var idle_y := player.global_position.y
	var idle_floor := player.is_on_floor()
	var min_walk_y := idle_y
	var walk_floor := true
	for _i in range(45):
		player.velocity.x = 2.6
		player.velocity.z = 0.0
		await physics_frame
		min_walk_y = minf(min_walk_y, player.global_position.y)
		if not player.is_on_floor():
			walk_floor = false
	var walk_ok := idle_floor and walk_floor and min_walk_y >= 145.90 and absf(idle_y - 146.0) <= 0.12
	if not walk_ok:
		all_ok = false

	# Check MoonGateRing exists & off-corridor at ~(502, 149, -602)
	var ring_pos := Vector3(502.0, 149.0, -602.0)
	var ring_found := ring_node != null
	if ring_found:
		var rab := ring_node.global_transform * (ring_node as MeshInstance3D).mesh.get_aabb()
		ring_pos = rab.get_center()
	var ring_corridor: Variant = cleaner.call("query_corridor", Vector3(ring_pos.x, 146.0, ring_pos.z), 0.6) if (cleaner != null and cleaner.has_method("query_corridor")) else null
	var ring_clear := ring_found and (ring_corridor == null or (ring_corridor is Dictionary and (ring_corridor as Dictionary).is_empty()))
	if not ring_clear:
		all_ok = false

	var out := {
		"all_ok": all_ok,
		"points": pts_report,
		"walk": {
			"idle_y": snappedf(idle_y, 0.001),
			"idle_floor": idle_floor,
			"min_walk_y": snappedf(min_walk_y, 0.001),
			"end_x": snappedf(player.global_position.x, 0.02),
			"walk_floor": walk_floor,
			"ok": walk_ok,
		},
		"moon_gate_ring": {
			"found": ring_found,
			"center": [snappedf(ring_pos.x, 0.02), snappedf(ring_pos.y, 0.02), snappedf(ring_pos.z, 0.02)],
			"corridor_hit": ring_corridor,
			"clear": ring_clear,
		},
	}
	var f := FileAccess.open("D:/xiaojuWorld/renewal/work/release_20261124_v3/moon_path_verify.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()
	print("PROBE_MOON_PATH_DONE " + JSON.stringify(out))
	_done = true
	quit(0 if all_ok else 1)
