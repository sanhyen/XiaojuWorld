extends SceneTree
## Re-bakes overlapping res://assets/world_clean/ cells and patches any spanning world_clean cells
## (including cell_0_0.scn / global.scn / far.scn) so:
##   1) Legacy B02/B03/B11/H11/H12 colliders (in SHOWCASE_FULL_STRIP_IDS) are stripped & pruned;
##   2) Original terrain vertices & ConcavePolygonShape3D faces strictly inside V7 Bazaar Land
##      are smoothly depressed below LayoutV4.deck_y_at_xz - 0.45m so ZERO grass mounds ever
##      poke through Bazaar stone terraces/ramps while preserving exterior green hills (incl. H05 slope).

const SRC_DIR := "res://assets/world/stream_precision160"
const OUT_DIR := "res://assets/world_clean"

const OVERLAP_CELLS: Array[String] = [
	"-3_1", "-3_2", "-3_3",
	"-2_1", "-2_2", "-2_3",
	"-1_1", "-1_2", "-1_3",
	"0_1", "0_2", "0_3",
	"1_1", "1_2", "1_3",
	"2_1", "2_2", "2_3",
]

var _LayoutV4: Script


func _initialize() -> void:
	create_timer(240.0).timeout.connect(func() -> void:
		push_error("CUT_BAZAAR_TERRAIN_TIMEOUT")
		quit(3)
	)
	call_deferred("_run")


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	_LayoutV4 = load("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd") as Script
	_LayoutV4.call("load_spec")

	var main: Node = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for _i in 3:
		await process_frame

	var layer := main.get_node_or_null("RenewalLayer")
	var stream: Node = layer.get("stream")
	var hide_orig: Node = layer.get("hide_original")
	var demolisher: Node = hide_orig.get("demolisher") if hide_orig != null else null
	var rivers: Node = layer.get("rivers")
	var disp: Node = layer.get("stream_dispatcher")
	var iar: Node3D = load("res://scripts/renewal/island_arch_rebuild.gd").new()
	iar.name = "BakeIslandStrip"
	layer.add_child(iar)
	iar.setup(layer)

	# 1. Check global.scn (AlwaysVisibleWaterAndRoads)
	var global_node := stream.get_node_or_null("AlwaysVisibleWaterAndRoads")
	if global_node != null:
		var gres := _depress_subtree(global_node)
		if gres[0] > 0 or gres[1] > 0:
			_stamp_and_save(global_node, OUT_DIR + "/global.scn")
			print("CUT_BAZAAR_GLOBAL verts=%d cols=%d" % [gres[0], gres[1]])

	# 2. Check far.scn (DistantWorld)
	var far_root := stream.get_node_or_null("DistantWorld")
	var far_verts := 0
	var far_cols := 0
	if far_root != null:
		far_root.remove_meta("precleaned_v25")
		if hide_orig != null:
			_drain_hide(hide_orig, demolisher, far_root, true)
		iar.strip_islands_before_restyle()
		if rivers != null:
			_clean_rivers(rivers, far_root, true)
		for ch in far_root.get_children():
			if disp != null:
				disp.call("on_cell_restyled", ch, true)
			_apply_backface_recursive(ch)
			var res := _depress_subtree(ch)
			far_verts += res[0]
			far_cols += res[1]
			_prune_dead(ch)
		_stamp_and_save(far_root, OUT_DIR + "/far.scn")
		print("CUT_BAZAAR_FAR verts=%d cols=%d" % [far_verts, far_cols])

	# 3. Re-clean & depress overlapping cell_*.scn from authoritative stream_precision160 source
	var tot_v := far_verts
	var tot_c := far_cols
	var tot_pruned_cols := 0
	var overlap_set := {}
	for cid in OVERLAP_CELLS:
		overlap_set["cell_" + cid + ".scn"] = true
		var src_path: String = SRC_DIR + "/cell_" + str(cid) + ".scn"
		if not ResourceLoader.exists(src_path):
			continue
		var ps: PackedScene = ResourceLoader.load(src_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if ps == null:
			continue
		var cell: Node = ps.instantiate()
		stream.add_child(cell)
		if hide_orig != null:
			_drain_hide(hide_orig, demolisher, cell, false)
			var ck := _parse_cell_id(cid)
			if hide_orig.has_method("strip_b01_subtree") and ck.x >= 1 and ck.x <= 4 and ck.y >= 1 and ck.y <= 3:
				hide_orig.call("strip_b01_subtree", cell)
		if rivers != null:
			_clean_rivers(rivers, cell, false)
		if disp != null:
			disp.call("on_cell_restyled", cell, false)
		_apply_backface_recursive(cell)
		var res := _depress_subtree(cell)
		tot_v += res[0]
		tot_c += res[1]
		tot_pruned_cols += _prune_dead(cell)
		_stamp_and_save(cell, OUT_DIR + "/cell_" + cid + ".scn")
		stream.remove_child(cell)
		cell.free()
		print("CUT_BAZAAR_CELL cell=%s depressed_verts=%d depressed_col_faces=%d" % [cid, res[0], res[1]])

	# 4. Scan all remaining world_clean/cell_*.scn (specifically catches Cell_0_0 spanning ground chunks!)
	var d := DirAccess.open(ProjectSettings.globalize_path(OUT_DIR))
	if d != null:
		d.list_dir_begin()
		var fn := d.get_next()
		while fn != "":
			if fn.begins_with("cell_") and fn.ends_with(".scn") and not overlap_set.has(fn):
				var cpath: String = OUT_DIR + "/" + fn
				var ps2: PackedScene = ResourceLoader.load(cpath, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
				if ps2 != null:
					var c2: Node = ps2.instantiate()
					stream.add_child(c2)
					var res2 := _depress_subtree(c2)
					if res2[0] > 0 or res2[1] > 0:
						tot_v += res2[0]
						tot_c += res2[1]
						_stamp_and_save(c2, cpath)
						print("CUT_BAZAAR_SPANNING file=%s depressed_verts=%d depressed_col_faces=%d" % [fn, res2[0], res2[1]])
					stream.remove_child(c2)
					c2.free()
			fn = d.get_next()
		d.list_dir_end()

	print("CUT_BAZAAR_TERRAIN_DONE total_verts=%d total_col_faces=%d pruned=%d ms=%d" % [
		tot_v, tot_c, tot_pruned_cols, Time.get_ticks_msec() - t0
	])
	quit(0)


func _inside_cut_zone(wx: float, wz: float) -> float:
	if wx < -214.2 or wz < 156.8 or wz > 324.4:
		return 99999.0
	if wx <= 127.8:
		return float(_LayoutV4.call("deck_y_at_xz", Vector2(wx, wz))) - 0.45
	if wx <= 134.2 and wz >= 176.5 and wz <= 281.5:
		if wz >= 194.0 and wz <= 230.0 and wx > 129.5:
			return 99999.0
		return 2.35 - 0.45
	return 99999.0


func _is_terrain_mesh(mi: MeshInstance3D) -> bool:
	var nm := String(mi.name).to_lower()
	if nm.begins_with("terrain") or nm.begins_with("farstrata") or nm.begins_with("ground") or nm.begins_with("shore") or nm.begins_with("sand"):
		return true
	if nm.begins_with("_meshinstance3d_") and mi.mesh != null:
		var aabb := mi.mesh.get_aabb()
		var b := mi.global_transform.basis
		var wx := aabb.size.x * b.x.length()
		var wz := aabb.size.z * b.z.length()
		if maxf(wx, wz) >= 6.0:
			return true
	return false


func _depress_subtree(root_n: Node) -> Array[int]:
	var v_cnt := 0
	var c_cnt := 0
	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.visible and mi.mesh != null and _is_terrain_mesh(mi):
				var xf := mi.global_transform
				var inv := xf.affine_inverse()
				var new_mesh := ArrayMesh.new()
				var changed := false
				for si in range(mi.mesh.get_surface_count()):
					var arrays: Array = mi.mesh.surface_get_arrays(si)
					var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
					var s_changed := false
					for i in range(verts.size()):
						var wp := xf * verts[i]
						var cap_y := _inside_cut_zone(wp.x, wp.z)
						if cap_y < 9000.0 and wp.y > cap_y:
							wp.y = cap_y
							verts[i] = inv * wp
							s_changed = true
							v_cnt += 1
					arrays[Mesh.ARRAY_VERTEX] = verts
					new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
					var mat := mi.mesh.surface_get_material(si)
					if mat != null:
						new_mesh.surface_set_material(si, mat)
					if s_changed:
						changed = true
				if changed:
					new_mesh.take_over_path("")
					mi.mesh = new_mesh
		elif cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			if not cs.disabled and cs.shape is ConcavePolygonShape3D:
				var csh := cs.shape as ConcavePolygonShape3D
				var faces := csh.get_faces().duplicate()
				if not faces.is_empty():
					var xf := cs.global_transform
					var inv := xf.affine_inverse()
					var f_changed := false
					for i in range(faces.size()):
						var wp := xf * faces[i]
						var cap_y := _inside_cut_zone(wp.x, wp.z)
						if cap_y < 9000.0 and wp.y > cap_y:
							wp.y = cap_y
							faces[i] = inv * wp
							f_changed = true
							c_cnt += 1
					if f_changed:
						var nc := ConcavePolygonShape3D.new()
						nc.set_faces(faces)
						nc.backface_collision = true
						nc.take_over_path("")
						cs.shape = nc
		for ch in cur.get_children():
			stack.append(ch)
	return [v_cnt, c_cnt]


func _parse_cell_id(cid: String) -> Vector2i:
	var parts := cid.split("_")
	if parts.size() >= 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		return Vector2i(int(parts[0]), int(parts[1]))
	return Vector2i(9999, 9999)


func _drain_hide(hide_orig: Node, demolisher: Node, node: Node, is_far: bool) -> void:
	var nm := String(node.name)
	var ck := _parse_cell_id(nm.substr(5) if nm.begins_with("Cell_") else (nm.substr(4) if nm.begins_with("Far_") else ""))
	var info := {"id": node.get_instance_id(), "ref": weakref(node), "name": nm, "coord": ck, "is_far": is_far, "is_roofs": nm.begins_with("FarRealRoofsAndDecks")}
	if hide_orig.has_method("_on_dispatch_cell"):
		hide_orig.call("_on_dispatch_cell", node, info)
	if hide_orig.has_method("flush_near_budgeted"):
		for _i in 200:
			var did := int(hide_orig.call("flush_near_budgeted", Vector3.ZERO, 99999.0, 200000))
			if did == 0 and (hide_orig.get("_pending_roots") as Array).is_empty() and (hide_orig.get("_pending_meshes") as Array).is_empty() and (hide_orig.get("_pending_mmis") as Array).is_empty() and (hide_orig.get("_pending_colliders") as Array).is_empty() and (hide_orig.get("_mmi_clear_jobs") as Array).is_empty():
				break
	if demolisher != null:
		if demolisher.has_method("_on_dispatch_cell"):
			demolisher.call("_on_dispatch_cell", node, info)
		if demolisher.has_method("flush_all"):
			demolisher.call("flush_all")


func _clean_rivers(rivers: Node, root_n: Node, is_far: bool) -> void:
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


func _prune_dead(root_n: Node) -> int:
	var cnt := 0
	for ch in root_n.get_children():
		cnt += _prune_dead(ch)
	for ch in root_n.get_children():
		if ch.has_meta("stream_ref"):
			continue
		if ch is CollisionShape3D and (ch as CollisionShape3D).disabled and ch.get_child_count() == 0:
			root_n.remove_child(ch); ch.free(); cnt += 1
		elif ch is MeshInstance3D and not (ch as MeshInstance3D).visible and ch.get_child_count() == 0:
			root_n.remove_child(ch); ch.free(); cnt += 1
		elif ch is MultiMeshInstance3D and ch.get_child_count() == 0:
			var mmi := ch as MultiMeshInstance3D
			if not mmi.visible or mmi.multimesh == null or mmi.multimesh.instance_count == 0:
				root_n.remove_child(ch); ch.free(); cnt += 1
		elif ch is StaticBody3D and ch.get_child_count() == 0:
			root_n.remove_child(ch); ch.free(); cnt += 1
	return cnt


func _set_owners(n: Node, owner_root: Node) -> void:
	for ch in n.get_children():
		ch.owner = owner_root
		_set_owners(ch, owner_root)


func _stamp_and_save(node: Node, out_path: String) -> void:
	node.set_meta("precleaned_v25", true)
	node.set_meta("hide_orig_baked_v25", true)
	node.set_meta("river_cut_baked_v25", true)
	node.set_meta("cull_baked_v25", true)
	node.set_meta("backface_baked_v25", true)
	_set_owners(node, node)
	var ps := PackedScene.new()
	if ps.pack(node) == OK:
		ResourceSaver.save(ps, out_path, ResourceSaver.FLAG_COMPRESS)
