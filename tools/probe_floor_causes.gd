extends SceneTree
## Read-only diagnostic probe for Phase 1B floor/road clip-through root causes.

const GAME_SCENE := "res://scenes/world/main.tscn"
const PROBE_OUT := "D:/xiaojuWorld/renewal/work/release_20261124_v3/probe_floor_causes.txt"

var _lines: Array[String] = []
var _done := false


func _initialize() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		if not _done:
			push_error("PROBE watchdog timeout")
			quit(3)
	)
	if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--offscreen"):
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_position(Vector2i(-6000, -6000))
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	call_deferred("_run_probe")


func _log(s: String) -> void:
	_lines.append(s)
	print(s)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _ray_all_phys(space: PhysicsDirectSpaceState3D, ex: Array[RID], x: float, z: float, y_hi: float = 200.0, y_lo: float = -40.0) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var cur_y := y_hi
	var ex_cur := ex.duplicate()
	for _k in range(12):
		if cur_y <= y_lo:
			break
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, cur_y, z), Vector3(x, y_lo, z), 0xFFFFFFFF, ex_cur)
		q.collide_with_areas = false
		q.hit_from_inside = true
		var r := space.intersect_ray(q)
		if r.is_empty():
			break
		var p: Vector3 = r["position"]
		var n: Vector3 = r["normal"]
		var col: Variant = r.get("collider")
		var rid: RID = r.get("rid", RID())
		var cname := ""
		var pname := ""
		var layer_bits := 0
		if col is Node:
			cname = str((col as Node).name)
			if (col as Node).get_parent() != null:
				pname = str((col as Node).get_parent().name)
		if col is CollisionObject3D:
			layer_bits = (col as CollisionObject3D).collision_layer
		hits.append({
			"y": snappedf(p.y, 0.001), "ny": snappedf(n.y, 0.001),
			"col": cname, "parent": pname, "layer": layer_bits,
		})
		if rid.is_valid():
			ex_cur.append(rid)
		cur_y = p.y - 0.02
	return hits


func _tri_hits_at(meshes: Array[MeshInstance3D], x: float, z: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var orig := Vector3(x, 260.0, z)
	var dir := Vector3.DOWN
	for mi in meshes:
		if not is_instance_valid(mi) or not mi.visible or mi.mesh == null:
			continue
		var inv := mi.global_transform.affine_inverse()
		var ro := inv * orig
		var rd := (inv.basis * dir).normalized()
		var aabb := mi.get_aabb().grow(1.0)
		var min_xz := Vector2(aabb.position.x, aabb.position.z)
		var max_xz := Vector2(aabb.end.x, aabb.end.z)
		if ro.x < min_xz.x or ro.x > max_xz.x or ro.z < min_xz.y or ro.z > max_xz.y:
			continue
		var xf := mi.global_transform
		var pn: String = str(mi.get_parent().name) if mi.get_parent() != null else ""
		for s in range(mi.mesh.get_surface_count()):
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.is_empty():
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var cnt := idx.size() if not idx.is_empty() else verts.size()
			for i in range(0, cnt - 2, 3):
				var i0 := idx[i] if not idx.is_empty() else i
				var i1 := idx[i + 1] if not idx.is_empty() else i + 1
				var i2 := idx[i + 2] if not idx.is_empty() else i + 2
				var a := verts[i0]
				var b := verts[i1]
				var c := verts[i2]
				var hit: Variant = Geometry3D.ray_intersects_triangle(ro, rd, a, b, c)
				if hit == null:
					hit = Geometry3D.ray_intersects_triangle(ro, rd, a, c, b)
				if hit is Vector3:
					var wp: Vector3 = xf * (hit as Vector3)
					out.append({"y": snappedf(wp.y, 0.001), "mesh": str(mi.name), "parent": pn, "surf": s})
	out.sort_custom(func(u: Dictionary, v: Dictionary) -> bool: return float(u["y"]) > float(v["y"]))
	return out


func _flush_pt(pt: Vector3, world: Node, stream: Node, hide_orig: Node, coral: Node, island_arch: Node, surfaces: Node, sky_island: Node, rivers_node: Node, batch4: Node, cleaner: Node) -> void:
	for _r in range(35):
		if world != null and world.has_method("prepare_region"):
			world.call("prepare_region", pt, 150.0)
		var ok := true
		if stream != null and stream.has_method("ready_near"):
			ok = bool(stream.call("ready_near", pt, 150.0))
		await process_frame
		if _r >= 4 and ok:
			break
	if hide_orig != null:
		if hide_orig.has_method("strip_b01_before_restyle"):
			hide_orig.call("strip_b01_before_restyle")
		for _i in range(4):
			if hide_orig.has_method("has_pending") and not bool(hide_orig.call("has_pending")):
				break
			if hide_orig.has_method("flush_near_budgeted"):
				hide_orig.call("flush_near_budgeted", pt, 160.0, 200000)
	if batch4 != null:
		if batch4.has_method("flush_near_budgeted"):
			for _i in range(4):
				if batch4.has_method("has_pending") and not bool(batch4.call("has_pending")):
					break
				batch4.call("flush_near_budgeted", pt, 160.0, 200000)
		elif batch4.has_method("flush_pending"):
			batch4.call("flush_pending")
	if rivers_node != null and rivers_node.has_method("flush_pending"):
		rivers_node.call("flush_pending")
	if coral != null and coral.has_method("sync_stream_near"):
		coral.call("sync_stream_near", pt, 160.0)
	if island_arch != null and island_arch.has_method("sync_stream_near"):
		island_arch.call("sync_stream_near", pt, 160.0)
	if surfaces != null and surfaces.has_method("sync_supports"):
		surfaces.call("sync_supports", pt, 160.0)
	if sky_island != null and sky_island.has_method("sync_stream_near"):
		sky_island.call("sync_stream_near", pt, 160.0)
	if cleaner != null:
		if cleaner.has_method("prepare_landing"):
			for _i in range(8):
				if bool(cleaner.call("prepare_landing", pt, 160.0)):
					break
		elif cleaner.has_method("flush_near_budgeted"):
			for _i in range(8):
				if cleaner.has_method("has_pending") and not bool(cleaner.call("has_pending")):
					break
				cleaner.call("flush_near_budgeted", pt, 160.0, 200000)
	await process_frame
	await physics_frame


func _collect_meshes(roots: Array[Node], rect: Rect2) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for rt in roots:
		if rt == null or not is_instance_valid(rt):
			continue
		for ch in rt.find_children("*", "MeshInstance3D", true, false):
			var mi := ch as MeshInstance3D
			if mi == null or not mi.visible or mi.mesh == null:
				continue
			var n := str(mi.name)
			if n.begins_with("Far"):
				continue
			var wa := mi.global_transform * mi.get_aabb()
			var r := Rect2(wa.position.x, wa.position.z, wa.size.x, wa.size.z)
			if r.intersects(rect, true):
				out.append(mi)
	return out


func _inspect_cell_colliders(stream: Node, cname: String) -> void:
	var cn := stream.get_node_or_null(cname) if stream != null else null
	if cn == null:
		_log("CELL %s: NOT IN STREAM" % cname)
		return
	var cols := cn.find_children("*", "CollisionShape3D", true, false)
	var mis := cn.find_children("*", "MeshInstance3D", true, false)
	_log("CELL %s: children=%d meshes=%d cols=%d" % [cname, cn.get_child_count(), mis.size(), cols.size()])
	for ch in cols:
		var cs := ch as CollisionShape3D
		var p := cs.get_parent()
		var pnm := str(p.name) if p != null else ""
		var gp := p.get_parent() if p != null else null
		var gpnm := str(gp.name) if gp != null else ""
		var lname := 0
		if p is CollisionObject3D:
			lname = (p as CollisionObject3D).collision_layer
		var sc := cs.shape.get_class() if cs.shape != null else "NULL"
		var extra := ""
		if cs.shape is ConcavePolygonShape3D:
			var cps := cs.shape as ConcavePolygonShape3D
			extra = "faces=%d bf=%s rp=%s" % [cps.get_faces().size() / 3, str(cps.backface_collision), str(cps.resource_path)]
		elif cs.shape is BoxShape3D:
			extra = "box=%s" % str((cs.shape as BoxShape3D).size)
		if pnm.begins_with("Terrain") or gpnm.begins_with("Terrain") or cs.name.contains("Terrain") or sc == "NULL" or cols.size() <= 40:
			_log("  COL %s/%s/%s dis=%s layer=%d shape=%s %s" % [gpnm, pnm, cs.name, str(cs.disabled), lname, sc, extra])
	for mch in mis:
		var mi := mch as MeshInstance3D
		if str(mi.name).begins_with("Terrain"):
			var wa := mi.global_transform * mi.get_aabb()
			_log("  VIS %s/%s vis=%s aabb=%s" % [mi.get_parent().name if mi.get_parent() else "", mi.name, str(mi.visible), str(wa)])


func _run_probe() -> void:
	var main_ps := load(GAME_SCENE) as PackedScene
	if main_ps == null:
		push_error("Failed to load main.tscn")
		quit(2)
		return
	var main := main_ps.instantiate()
	root.add_child(main)
	await _wait_frames(3)
	if main.has_method("start_game"):
		main.call("start_game", false)

	var layer: Node = null
	for _w in range(200):
		await process_frame
		layer = main.find_child("RenewalLayer", true, false)
		if layer != null and layer.get("batch4_restyle") != null and layer.get("reality_cleaner") != null and layer.get("roads") != null and layer.get("stream") != null:
			break
	if layer == null:
		push_error("RenewalLayer not ready")
		quit(2)
		return

	var player := layer.get("player") as CharacterBody3D
	var world := layer.get("world") as Node
	var stream := layer.get("stream") as Node
	var roads_node := layer.get("roads") as Node
	var cleaner := layer.get("reality_cleaner") as Node
	var hide_orig := layer.get("hide_original") as Node
	var coral := layer.get("coral_landscape") as Node
	var island_arch := layer.get("island_arch_rebuild") as Node
	var surfaces := layer.get("surfaces") as Node
	var sky_island := layer.get("sky_island") as Node
	var rivers_node := layer.get("rivers") as Node
	var travel_play := layer.get("travel_play") as Node
	var safety := layer.get("safety") as Node
	var batch4 := layer.get("batch4_restyle") as Node
	for _i in range(140):
		if player != null and bool(player.get("enabled")) and (roads_node == null or bool(roads_node.get("built"))):
			break
		await process_frame
	await _wait_frames(8)
	if player != null:
		player.set_physics_process(false)
	if safety != null:
		safety.set("enabled", false)

	var space: PhysicsDirectSpaceState3D = get_root().world_3d.direct_space_state
	var ex: Array[RID] = []
	if player != null:
		ex.append(player.get_rid())

	_log("=== 1. CELL_2_2, CELL_3_2, CELL_3_-4 & MISSED CELLS ===")
	await _flush_pt(Vector3(240, 6, 240), world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
	_inspect_cell_colliders(stream, "Cell_2_2")
	for pt in [Vector2(210, 210), Vector2(234, 210), Vector2(280, 250)]:
		_log("  RAY (%s): phys=%s" % [str(pt), str(_ray_all_phys(space, ex, pt.x, pt.y))])
	await _flush_pt(Vector3(336, 6, 240), world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
	_inspect_cell_colliders(stream, "Cell_3_2")

	await _flush_pt(Vector3(336, 32, -336), world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
	_inspect_cell_colliders(stream, "Cell_3_-4")
	for pt in [Vector2(318, -330), Vector2(330, -306), Vector2(306.2, -325.6)]:
		var m := _collect_meshes([world, layer], Rect2(pt.x - 10, pt.y - 10, 20, 20))
		_log("  C3_-4 (%s): api=%.2f phys=%s tri=%s" % [str(pt), float(world.call("height_at", pt.x, pt.y)), str(_ray_all_phys(space, ex, pt.x, pt.y)), str(_tri_hits_at(m, pt.x, pt.y))])

	for mc in [["Cell_-3_-1", Vector3(-240, 10, -48)], ["Cell_6_-1", Vector3(624, 10, -48)], ["Cell_6_-4", Vector3(624, 10, -336)]]:
		await _flush_pt(mc[1], world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
		var n := stream.get_node_or_null(mc[0])
		_log("  MISSED_CHECK %s: node=%s children=%d api_center=%.2f" % [mc[0], str(n), n.get_child_count() if n else -1, float(world.call("height_at", (mc[1] as Vector3).x, (mc[1] as Vector3).z))])

	_log("\n=== 2. ROAD_REBUILD MISMATCHES & GAPS ===")
	var road_probes := [
		["east_mountain_sink", Vector2(273.1, -317.8), "east_mountain"],
		["hamlet_loop_nof", Vector2(-290.4, 290.0), "hamlet_loop"],
		["azure_view_nof", Vector2(186.9, -66.9), "creative110_azure_view"],
		["azure_view_sink", Vector2(181.0, -65.8), "creative110_azure_view"],
		["arts_nof_bed", Vector2(150.9, -3.4), "arts"],
		["arts_nof_gap", Vector2(159.5, -25.6), "arts"],
		["arts_buried", Vector2(174.9, -63.5), "arts"],
		["z09_north_nof", Vector2(235.6, -62.4), "z09_north"],
		["z09_north_miss", Vector2(233.0, -65.5), "z09_north"],
		["flower_dock_buried", Vector2(-202.5, -187.8), "flower_dock_access"],
		["cherry_loop_norm", Vector2(-461.9, -395.6), "landscape150_cherry_loop_027"],
		["east_mtn_cherryridge", Vector2(88.5, -338.5), "east_mountain"],
	]
	for rp in road_probes:
		var lbl: String = rp[0]
		var pt: Vector2 = rp[1]
		var rid: String = rp[2]
		await _flush_pt(Vector3(pt.x, 20, pt.y), world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
		var sr_rid: Dictionary = roads_node.call("sample_road_surface", pt.x, pt.y, [rid])
		var sr_any: Dictionary = roads_node.call("sample_road_surface", pt.x, pt.y, [])
		var meshes := _collect_meshes([world, layer], Rect2(pt.x - 8, pt.y - 8, 16, 16))
		var tris := _tri_hits_at(meshes, pt.x, pt.y)
		var phys := _ray_all_phys(space, ex, pt.x, pt.y)
		_log("  %s (%.1f,%.1f) rid=%s:" % [lbl, pt.x, pt.y, rid])
		_log("    sample(rid)=%s sample(any)=%s api=%.2f" % [str(sr_rid), str(sr_any), float(world.call("height_at", pt.x, pt.y))])
		_log("    vis_tris=%s" % str(tris.slice(0, 6)))
		_log("    phys_all=%s" % str(phys.slice(0, 6)))

	_log("\n=== 3. INTERISLANDBRIDGE_4 & SPECIAL REGIONS ===")
	if travel_play != null:
		var tp_links: Array = travel_play.get("links")
		_log("  travel_play.links.size=%d" % tp_links.size())
		if tp_links.size() >= 4:
			_log("  links[3]=%s" % str(tp_links[3]))
		for ch in travel_play.find_children("*", "CollisionShape3D", true, false):
			var cs := ch as CollisionShape3D
			var pnm := str(cs.get_parent().name) if cs.get_parent() else ""
			if "Bridge4" in pnm or "Palace" in pnm:
				_log("  TP col %s dis=%s pos=%s shape=%s" % [pnm, str(cs.disabled), str(cs.global_position), cs.shape.get_class() if cs.shape else "null"])
	await _flush_pt(Vector3(466, 112, -500), world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
	for pt in [Vector2(458.5, -486.0), Vector2(461.0, -486.0), Vector2(483.5, -497.6), Vector2(446.0, -500.0)]:
		var m := _collect_meshes([layer], Rect2(pt.x - 10, pt.y - 10, 20, 20))
		_log("  BRIDGE4 (%.1f,%.1f): phys=%s tri=%s" % [pt.x, pt.y, str(_ray_all_phys(space, ex, pt.x, pt.y, 130, 90)), str(_tri_hits_at(m, pt.x, pt.y).slice(0, 4))])

	_log("\n=== 4. RIVER BANK & FOREST/CORAL/FAIRY ===")
	for rp in [Vector2(294.0, -198.0), Vector2(307.0, 150.0), Vector2(-22.0, 484.0), Vector2(-630.0, 325.0), Vector2(224.0, 482.0)]:
		await _flush_pt(Vector3(rp.x, 10, rp.y), world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
		var m := _collect_meshes([world, layer], Rect2(rp.x - 10, rp.y - 10, 20, 20))
		_log("  SPEC (%.1f,%.1f): api=%.2f phys=%s tri=%s" % [rp.x, rp.y, float(world.call("height_at", rp.x, rp.y)), str(_ray_all_phys(space, ex, rp.x, rp.y).slice(0, 4)), str(_tri_hits_at(m, rp.x, rp.y).slice(0, 4))])

	DirAccess.make_dir_recursive_absolute("D:/xiaojuWorld/renewal/work/release_20261124_v3")
	var f := FileAccess.open(PROBE_OUT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines))
		f.close()
	_log("PROBE_DONE lines=%d" % _lines.size())
	_done = true
	quit(0)
