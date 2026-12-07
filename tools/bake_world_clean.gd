extends SceneTree
## Step C Offline Static Pre-Clean Baker -> res://assets/world_clean/
## Pre-bakes hide_original, demolition_landscaping, B01/island strip, shallow_rivers terrain cut & river_nature,
## tiered culling (visibility_range_end / cast_shadow), and ConcavePolygonShape3D backface_collision directly into
## clean compressed .scn files, physically removing hidden/empty geometry and disabled colliders.

const SRC_DIR := "res://assets/world/stream_precision160"
const OUT_DIR := "res://assets/world_clean"


func _initialize() -> void:
	create_timer(300.0).timeout.connect(func() -> void:
		push_error("BAKE_WORLD_CLEAN_TIMEOUT")
		quit(3)
	)
	call_deferred("_run")


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	var main: Node = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for _i in 3:
		await process_frame

	var layer := main.get_node_or_null("RenewalLayer")
	var world: Node = layer.get("world")
	var stream: Node = layer.get("stream")
	var hide_orig: Node = layer.get("hide_original")
	var demolisher: Node = hide_orig.get("demolisher") if hide_orig != null else null
	var rivers: Node = layer.get("rivers")
	var disp: Node = layer.get("stream_dispatcher")

	# Also prepare IslandArchRebuild so twin-island shells are stripped offline too
	var iar: Node3D = load("res://scripts/renewal/island_arch_rebuild.gd").new()
	iar.name = "BakeIslandStrip"
	layer.add_child(iar)
	iar.setup(layer)

	# 1. Clean & save global.scn (AlwaysVisibleWaterAndRoads)
	var global_node := stream.get_node_or_null("AlwaysVisibleWaterAndRoads")
	if global_node != null:
		var old_riv := global_node.get_node_or_null("BayConnectedRivers")
		if old_riv != null:
			old_riv.hide()
		var foam := global_node.get_node_or_null("Landscape150RiverFoam")
		if foam != null:
			foam.hide()
		_stamp_and_save(global_node, OUT_DIR + "/global.scn", false)
		print("CLEAN_SAVED global.scn")

	# 2. Clean & save far.scn (DistantWorld)
	var far_root := stream.get_node_or_null("DistantWorld")
	var far_pruned := {"meshes": 0, "mmis": 0, "cols": 0, "bodies": 0}
	if far_root != null:
		if hide_orig != null:
			_drain_hide_original(hide_orig, demolisher, far_root, true)
		iar.strip_islands_before_restyle()
		if rivers != null:
			_clean_rivers_on_subtree(rivers, far_root, true)
		for ch in far_root.get_children():
			if disp != null:
				disp.call("on_cell_restyled", ch, true)
			_apply_backface_recursive(ch)
			_prune_dead_nodes(ch, far_pruned)
		_stamp_and_save(far_root, OUT_DIR + "/far.scn", false)
		print("CLEAN_SAVED far.scn pruned=%s" % JSON.stringify(far_pruned))

	# 3. Clean & save all 224 cell_*.scn
	var manifest = stream.get("manifest")
	var cells: Array = manifest.cells if manifest != null else []
	var total_pruned := {"meshes": 0, "mmis": 0, "cols": 0, "bodies": 0}
	var saved_cells := 0
	for rec in cells:
		var cid := str(rec.id)
		var src_path := SRC_DIR + "/cell_" + cid + ".scn"
		if not ResourceLoader.exists(src_path):
			continue
		var ps: PackedScene = ResourceLoader.load(src_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if ps == null:
			push_error("Cannot load " + src_path)
			continue
		var cell: Node = ps.instantiate()
		stream.add_child(cell)
		# Stage A: hide_original + demolition_landscaping + B01 strip + island strip
		if hide_orig != null:
			_drain_hide_original(hide_orig, demolisher, cell, false)
			if hide_orig.has_method("strip_b01_subtree"):
				var ck := _parse_cell_id(cid)
				if ck.x >= 1 and ck.x <= 4 and ck.y >= 1 and ck.y <= 3:
					hide_orig.call("strip_b01_subtree", cell)
		var ck2 := _parse_cell_id(cid)
		if ck2.x >= 1 and ck2.x <= 3 and ck2.y >= 3 and ck2.y <= 5:
			iar.strip_cell(cell, false)
		# Stage B: shallow_rivers terrain trimming + river_nature pruning
		if rivers != null:
			_clean_rivers_on_subtree(rivers, cell, false)
		# Stage C/D static properties: tiered culling + backface collision
		if disp != null:
			disp.call("on_cell_restyled", cell, false)
		_apply_backface_recursive(cell)
		_prune_dead_nodes(cell, total_pruned)
		_stamp_and_save(cell, OUT_DIR + "/cell_" + cid + ".scn", true)
		stream.remove_child(cell)
		cell.free()
		saved_cells += 1
		if saved_cells % 40 == 0:
			print("CLEAN_PROGRESS %d / %d (%d ms)" % [saved_cells, cells.size(), Time.get_ticks_msec() - t0])

	print("BAKE_WORLD_CLEAN_DONE cells=%d ms=%d far_pruned=%s cells_pruned=%s" % [
		saved_cells, Time.get_ticks_msec() - t0, JSON.stringify(far_pruned), JSON.stringify(total_pruned)
	])
	quit(0)


func _parse_cell_id(cid: String) -> Vector2i:
	var parts := cid.split("_")
	if parts.size() >= 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		return Vector2i(int(parts[0]), int(parts[1]))
	return Vector2i(9999, 9999)


func _drain_hide_original(hide_orig: Node, demolisher: Node, node: Node, is_far: bool) -> void:
	var nm := String(node.name)
	var ck := _parse_cell_id(nm.substr(5) if nm.begins_with("Cell_") else (nm.substr(4) if nm.begins_with("Far_") else ""))
	var info := {
		"id": node.get_instance_id(),
		"ref": weakref(node),
		"name": nm,
		"coord": ck,
		"is_far": is_far,
		"is_roofs": nm.begins_with("FarRealRoofsAndDecks"),
	}
	if hide_orig.has_method("_on_dispatch_cell"):
		hide_orig.call("_on_dispatch_cell", node, info)
	if hide_orig.has_method("flush_near_budgeted"):
		for _i in 200:
			var did := int(hide_orig.call("flush_near_budgeted", Vector3.ZERO, 99999.0, 200000))
			var p_roots: Array = hide_orig.get("_pending_roots")
			var p_meshes: Array = hide_orig.get("_pending_meshes")
			var p_mmis: Array = hide_orig.get("_pending_mmis")
			var p_cols: Array = hide_orig.get("_pending_colliders")
			var p_jobs: Array = hide_orig.get("_mmi_clear_jobs")
			if did == 0 and p_roots.is_empty() and p_meshes.is_empty() and p_mmis.is_empty() and p_cols.is_empty() and p_jobs.is_empty():
				break
	if demolisher != null:
		if demolisher.has_method("_on_dispatch_cell"):
			demolisher.call("_on_dispatch_cell", node, info)
		if demolisher.has_method("flush_all"):
			demolisher.call("flush_all")


func _clean_rivers_on_subtree(rivers: Node, root_n: Node, is_far: bool) -> void:
	var river_cells: Dictionary = rivers.get("_river_cells")
	if is_far:
		for ch in root_n.get_children():
			var cnm := String(ch.name)
			if cnm.begins_with("Far_"):
				var ck := _parse_cell_id(cnm.substr(4))
				if river_cells.has(ck):
					rivers.call("_queue_nature", ch)
					rivers.call("_scan_cell_for_consider", ch)
	else:
		var cnm := String(root_n.name)
		var ck := _parse_cell_id(cnm.substr(5)) if cnm.begins_with("Cell_") else Vector2i(9999, 9999)
		if river_cells.has(ck):
			rivers.call("_queue_nature", root_n)
			rivers.call("_scan_cell_for_consider", root_n)
	# Drain river_nature queue completely
	var nat = rivers.get("nature")
	if nat != null and nat.has_method("process"):
		for _k in 100:
			var q = nat.get("_queue")
			if q is Array and (q as Array).is_empty():
				break
			nat.call("process", 200000)


func _apply_backface_recursive(root_n: Node) -> void:
	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			if cs.shape is ConcavePolygonShape3D:
				var csh := cs.shape as ConcavePolygonShape3D
				var par := cs.get_parent()
				if par != null and not csh.backface_collision:
					var pn := String(par.name)
					if pn.begins_with("Terrain") or pn.begins_with("_MeshInstance3D_") or pn.begins_with("FarStrata") or pn.begins_with("Island"):
						csh.backface_collision = true
		for ch in cur.get_children():
			stack.append(ch)


func _prune_dead_nodes(root_n: Node, stats: Dictionary) -> void:
	# Bottom-up prune: physically remove hidden/empty meshes, empty MMIs, disabled CollisionShapes, and empty StaticBodies
	var children := root_n.get_children()
	for ch in children:
		_prune_dead_nodes(ch, stats)
	for ch in root_n.get_children():
		if ch.has_meta("stream_ref"):
			continue
		if ch is CollisionShape3D and (ch as CollisionShape3D).disabled and ch.get_child_count() == 0:
			root_n.remove_child(ch)
			ch.free()
			stats["cols"] = int(stats["cols"]) + 1
		elif ch is MeshInstance3D and not (ch as MeshInstance3D).visible and ch.get_child_count() == 0:
			root_n.remove_child(ch)
			ch.free()
			stats["meshes"] = int(stats["meshes"]) + 1
		elif ch is MultiMeshInstance3D and ch.get_child_count() == 0:
			var mmi := ch as MultiMeshInstance3D
			if not mmi.visible or mmi.multimesh == null or mmi.multimesh.instance_count == 0:
				root_n.remove_child(ch)
				ch.free()
				stats["mmis"] = int(stats["mmis"]) + 1
		elif ch is StaticBody3D and ch.get_child_count() == 0:
			root_n.remove_child(ch)
			ch.free()
			stats["bodies"] = int(stats["bodies"]) + 1


func _set_owners_recursive(n: Node, owner_root: Node) -> void:
	for ch in n.get_children():
		ch.owner = owner_root
		_set_owners_recursive(ch, owner_root)


func _stamp_and_save(node: Node, out_path: String, _is_cell: bool) -> void:
	node.set_meta("precleaned_v25", true)
	node.set_meta("hide_orig_baked_v25", true)
	node.set_meta("river_cut_baked_v25", true)
	node.set_meta("cull_baked_v25", true)
	node.set_meta("backface_baked_v25", true)
	_set_owners_recursive(node, node)
	var ps := PackedScene.new()
	var perr := ps.pack(node)
	if perr != OK:
		push_error("PackedScene.pack failed %d for %s" % [perr, out_path])
		return
	var serr := ResourceSaver.save(ps, out_path, ResourceSaver.FLAG_COMPRESS)
	if serr != OK:
		push_error("ResourceSaver.save failed %d for %s" % [serr, out_path])
