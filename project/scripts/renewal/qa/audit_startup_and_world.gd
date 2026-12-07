extends Node
## Deep geometry audit probe:
## 1. Locate all pools, glass rails, red pavilions & terrain/cliff drop seams around platforms.
## 2. Inspect exact node trees & AABBs inside all 10 showcase buildings (esp. CASTLE_MATERIAL).
## 3. Measure floating road gaps (all corridors).

var layer: Node


func _ready() -> void:
	var main: Node = layer.main
	main.call("start_game", false)
	await get_tree().create_timer(2.0).timeout

	var w: Node = layer.world
	var report := {
		"interesting_meshes": [],
		"cliff_voids": [],
		"showcase_nodes": {},
		"floating_roads_count": 0,
		"floating_roads_top30": [],
	}

	var showcase_targets := {
		"CASTLE_MATERIAL": Vector3(-142.0, 4.2, 57.0),
		"CASTLE_DISPLAY": Vector3(-83.0, 4.2, 57.0),
		"CASTLE_MAIN": Vector3(-112.5, 7.4, 10.0),
		"B03": Vector3(-100.0, 3.6, 197.0),
		"B05": Vector3(188.0, 20.6, -225.0),
		"B06": Vector3(252.0, 15.6, -206.0),
		"B07": Vector3(225.0, 25.6, -258.0),
		"B10": Vector3(-287.0, 8.6, 8.0),
		"Z09_B4": Vector3(276.0, 13.5, 20.0),
		"H01": Vector3(-238.0, 4.4, 224.0),
	}
	for k in showcase_targets:
		report["showcase_nodes"][k] = []

	var load_spots: Array[Vector3] = [
		Vector3(223.0, 9.2, 126.0),
		Vector3(178.0, 17.2, 18.0),
		Vector3(193.0, 29.2, -35.0),
		Vector3(-294.0, 3.8, 335.6),
		Vector3(-112.5, 7.4, 10.0),
		Vector3(-142.0, 4.2, 57.0),
		Vector3(-100.0, 3.6, 197.0),
		Vector3(215.0, 20.0, -230.0),
		Vector3(-287.0, 8.6, 8.0),
		Vector3(276.0, 13.5, 20.0),
		Vector3(-238.0, 4.4, 224.0),
	]
	for sp in load_spots:
		if w != null and w.has_method("prepare_region"):
			w.call("prepare_region", sp, 120.0)
	await get_tree().create_timer(2.4).timeout

	# Also force nearby stream cells active by moving player briefly to AZURE_WATER and CASTLE_MATERIAL
	if is_instance_valid(layer.player):
		for tp in [Vector3(223.0, 11.0, 126.0), Vector3(-142.0, 6.0, 57.0), Vector3(-294.0, 5.5, 335.6)]:
			layer.player.global_position = tp
			if layer.stream != null and layer.stream.has_method("update_for_position"):
				layer.stream.call("update_for_position", tp)
			await get_tree().create_timer(0.8).timeout

	var pool_probes: Array[Dictionary] = []
	for n in w.find_children("*", "", true, false):
		if not (n is VisualInstance3D or n is CollisionShape3D):
			continue
		var gp: Vector3 = (n as Node3D).global_position
		var nm := str(n.name)
		var par_nm := str(n.get_parent().name) if n.get_parent() != null else ""
		var aabb_pos := gp
		var aabb_size := Vector3.ZERO
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var ga: AABB = mi.global_transform * mi.get_aabb()
			aabb_pos = ga.get_center()
			aabb_size = ga.size
			var low := nm.to_lower()
			var plow := par_nm.to_lower()
			if ("pool" in low or "pool" in plow or "azure" in low or "rail" in low or "pavilion" in low or "terr" in low or "deck" in low) and not ("nearshore" in low or "ocean" in low or "river" in low):
				if pool_probes.size() < 80:
					pool_probes.append({
						"name": nm, "parent": par_nm,
						"center": [snappedf(aabb_pos.x, 0.1), snappedf(aabb_pos.y, 0.1), snappedf(aabb_pos.z, 0.1)],
						"size": [snappedf(aabb_size.x, 0.1), snappedf(aabb_size.y, 0.1), snappedf(aabb_size.z, 0.1)],
					})
			if aabb_pos.distance_to(Vector3(223.0, 9.2, 126.0)) < 35.0 and not nm.begins_with("Road") and not nm.begins_with("Terrain"):
				if (report["interesting_meshes"] as Array).size() < 60:
					(report["interesting_meshes"] as Array).append({
						"zone": "AZURE_WATER_35m", "type": n.get_class(), "name": nm, "parent": par_nm,
						"vis": mi.visible,
						"center": [snappedf(aabb_pos.x, 0.1), snappedf(aabb_pos.y, 0.1), snappedf(aabb_pos.z, 0.1)],
						"size": [snappedf(aabb_size.x, 0.1), snappedf(aabb_size.y, 0.1), snappedf(aabb_size.z, 0.1)],
					})
		for sk in showcase_targets:
			var tc: Vector3 = showcase_targets[sk]
			if Vector2(aabb_pos.x - tc.x, aabb_pos.z - tc.z).length() < 24.0:
				var arr: Array = report["showcase_nodes"][sk]
				if arr.size() < 45 and not ("Terrain" in nm or "Road" in nm or "ShallowRiver" in nm):
					var is_vis := true
					if n is CanvasItem or n is Node3D:
						if n is VisualInstance3D:
							is_vis = (n as VisualInstance3D).visible
					arr.append({
						"type": n.get_class(), "name": nm, "parent": par_nm,
						"vis": is_vis,
						"center": [snappedf(aabb_pos.x, 0.1), snappedf(aabb_pos.y, 0.1), snappedf(aabb_pos.z, 0.1)],
						"size": [snappedf(aabb_size.x, 0.1), snappedf(aabb_size.y, 0.1), snappedf(aabb_size.z, 0.1)],
					})
	report["pool_probes"] = pool_probes

	# Check cliff edge voids around all AZURE_*, CASTLE_*, Z09_*, creative_places
	var space: PhysicsDirectSpaceState3D = layer.player.get_world_3d().direct_space_state
	var spec: Dictionary = w.get("spec")
	var cp: Array = spec.get("bay_layout", {}).get("creative_places", [])
	for item in cp:
		if not (item is Dictionary):
			continue
		var pid := str(item.get("id", ""))
		var ca: Array = item.get("center", [])
		var sa: Array = item.get("size", [14, 12])
		if ca.size() < 3:
			continue
		var c := Vector3(float(ca[0]), float(ca[1]), float(ca[2]))
		var hw := float(sa[0]) * 0.5 + 3.5
		var hd := float(sa[1]) * 0.5 + 3.5
		var max_drop := 0.0
		var worst_off := Vector3.ZERO
		var arr_d: Array[Vector3] = [
			Vector3(hw, 0, 0), Vector3(-hw, 0, 0), Vector3(0, 0, hd), Vector3(0, 0, -hd),
			Vector3(hw, 0, hd), Vector3(-hw, 0, hd), Vector3(hw, 0, -hd), Vector3(-hw, 0, -hd),
		]
		for d in arr_d:
			var p_chk: Vector3 = c + d
			var rq := PhysicsRayQueryParameters3D.create(Vector3(p_chk.x, c.y + 1.5, p_chk.z), Vector3(p_chk.x, -20.0, p_chk.z), 1)
			var hit := space.intersect_ray(rq)
			var hy := float(hit["position"].y) if not hit.is_empty() else -12.0
			var drop := c.y - hy
			if drop > max_drop:
				max_drop = drop
				worst_off = p_chk
		if max_drop > 3.2:
			(report["cliff_voids"] as Array).append({
				"id": pid, "name": str(item.get("name", "")),
				"place_y": snappedf(c.y, 0.1),
				"max_drop": snappedf(max_drop, 0.1),
				"at": [snappedf(worst_off.x, 0.1), snappedf(c.y, 0.1), snappedf(worst_off.z, 0.1)],
			})
	(report["cliff_voids"] as Array).sort_custom(func(a, b): return float(a["max_drop"]) > float(b["max_drop"]))

	var out_path := "D:/xiaojuWorld/renewal/work/atlas_bake/audit_world_report.json"
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "\t"))
	f.close()
	print("DEEP_AUDIT_DONE interesting=%d pools=%d cliffs=%d" % [
		(report["interesting_meshes"] as Array).size(), pool_probes.size(), (report["cliff_voids"] as Array).size()
	])
	get_tree().quit(0)
