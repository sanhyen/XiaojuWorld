extends SceneTree
## Lossless offline baker: converts all runtime GLTFDocument-parsed GLB files
## into native Godot compressed .scn / .res resources (ZERO mesh decimation).
## Usage:
##   Godot_console --headless --path D:/xiaojuWorld/renewal/project \
##     --script D:/xiaojuWorld/renewal/tools/bake_glb_kits.gd

func _initialize() -> void:
	call_deferred("_run")


func _set_owners(node: Node, root_node: Node) -> void:
	for ch in node.get_children():
		ch.owner = root_node
		_set_owners(ch, root_node)


func _bake_glb_to_scn(glb_path: String, out_scn: String) -> bool:
	var t0 := Time.get_ticks_msec()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var bytes := FileAccess.get_file_as_bytes(glb_path)
	if bytes.is_empty():
		push_error("BAKE_GLB missing bytes: " + glb_path)
		return false
	var err := doc.append_from_buffer(bytes, "", state)
	if err != OK:
		push_error("BAKE_GLB parse error %d for %s" % [err, glb_path])
		return false
	var root_node: Node3D = doc.generate_scene(state)
	if root_node == null:
		push_error("BAKE_GLB null scene: " + glb_path)
		return false
	_set_owners(root_node, root_node)
	var packed := PackedScene.new()
	var perr := packed.pack(root_node)
	root_node.free()
	if perr != OK:
		push_error("BAKE_GLB pack error %d for %s" % [perr, out_scn])
		return false
	var serr := ResourceSaver.save(packed, out_scn, ResourceSaver.FLAG_COMPRESS)
	if serr != OK:
		push_error("BAKE_GLB save error %d for %s" % [serr, out_scn])
		return false
	var sz := FileAccess.get_file_as_bytes(out_scn).size()
	print("BAKE_SCN ok %s -> %s (%.2f MB, %d ms)" % [glb_path, out_scn, sz / 1048576.0, Time.get_ticks_msec() - t0])
	return true


func _extract_kit_meshes(glb_paths: Array[String], sanitize_mode: String) -> Dictionary:
	var meshes := {}
	for glb_path in glb_paths:
		var bytes := FileAccess.get_file_as_bytes(glb_path)
		if bytes.is_empty():
			push_error("BAKE_KIT missing bytes: " + glb_path)
			return {}
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_buffer(bytes, "", state)
		if err != OK:
			push_error("BAKE_KIT parse error %d for %s" % [err, glb_path])
			return {}
		var root_node: Node3D = doc.generate_scene(state)
		if root_node == null:
			return {}
		for node in root_node.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi != null and mi.mesh != null:
				var m: Mesh = mi.mesh
				_sanitize_mesh(m, sanitize_mode)
				meshes[str(mi.name)] = m
		root_node.free()
	return meshes


func _sanitize_mesh(m: Mesh, mode: String) -> void:
	if mode == "none":
		return
	var sc := m.get_surface_count()
	for i in range(sc):
		var mat := m.surface_get_material(i)
		if not (mat is StandardMaterial3D):
			continue
		var sm := mat as StandardMaterial3D
		if mode == "yuushya":
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			sm.metallic = 0.0
			sm.roughness = maxf(sm.roughness, 0.80)
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		elif mode == "haien":
			sm.metallic = 0.0
			sm.roughness = maxf(sm.roughness, 0.76)
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		elif mode == "bazaar":
			sm.metallic = 0.0
			sm.roughness = maxf(sm.roughness, 0.78)
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
			var mname := str(sm.resource_name)
			if mname.find("PaperLanternRed") >= 0 or mname.find("PaperLantern") >= 0 or mname.find("PaperWindow") >= 0:
				sm.emission_enabled = true
				sm.emission_energy_multiplier = 0.0
			elif mname.find("EmberGlow") >= 0:
				sm.emission_enabled = true
				sm.emission_energy_multiplier = 0.55


func _bake_kit_to_res(glb_paths: Array[String], out_res: String, meta_key: String, sanitize_mode: String) -> bool:
	var t0 := Time.get_ticks_msec()
	var meshes := _extract_kit_meshes(glb_paths, sanitize_mode)
	if meshes.is_empty():
		return false
	var res := Resource.new()
	res.set_meta(meta_key, meshes)
	var err := ResourceSaver.save(res, out_res, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("BAKE_KIT save error %d for %s" % [err, out_res])
		return false
	var sz := FileAccess.get_file_as_bytes(out_res).size()
	print("BAKE_KIT ok %s (meshes=%d, %.2f MB, %d ms)" % [out_res, meshes.size(), sz / 1048576.0, Time.get_ticks_msec() - t0])
	return true


func _run() -> void:
	var only_bazaar := "--only-bazaar" in OS.get_cmdline_user_args()
	var ok := true
	if not only_bazaar:
		# 1. Scene GLBs (lossless PackedScene)
		ok = _bake_glb_to_scn("res://scripts/renewal/rebuild/assets/palace_traversal_20261107.glb", "res://data/renewal/palace_traversal_s2.scn") and ok
		ok = _bake_glb_to_scn("res://assets/renewal/models/s1_landform_terraced.glb", "res://data/renewal/s1_landform_terraced.scn") and ok
		ok = _bake_glb_to_scn("res://assets/renewal/models/s2_cliffs_terraced.glb", "res://data/renewal/s2_cliffs_terraced.scn") and ok
		ok = _bake_glb_to_scn("res://assets/renewal/models/s2_foliage_voxel.glb", "res://data/renewal/s2_foliage_voxel.scn") and ok
		ok = _bake_glb_to_scn("res://assets/renewal/models/s2_pool_beds.glb", "res://data/renewal/s2_pool_beds.scn") and ok

		# 2. Kit GLBs (sanitized mesh dictionaries)
		ok = _bake_kit_to_res(["res://assets/yuushya/yuushya_props_kit.glb"], "res://data/renewal/yuushya_props_kit_v10.res", "kit_meshes", "yuushya") and ok
		ok = _bake_kit_to_res(["res://assets/haien/haien_hero_kit.glb"], "res://data/renewal/haien_hero_kit_v10.res", "kit_meshes", "haien") and ok
	ok = _bake_kit_to_res([
		"res://assets/bazaar/bazaar_arch_kit_v2.glb",
		"res://assets/bazaar/bazaar_props_kit_v2.glb",
		"res://assets/bazaar/bazaar_v7_kit.glb",
	], "res://data/renewal/bazaar_asset_kit_v5.res", "kit_meshes", "bazaar") and ok
	if not only_bazaar:
		ok = _bake_kit_to_res(["res://scripts/renewal/rebuild/assets/sky_rock_kit_20261107.glb"], "res://data/renewal/sky_rock_kit_v10.res", "kit_meshes", "none") and ok

	print("BAKE_ALL_GLB_DONE ok=%s" % str(ok))
	quit(0 if ok else 2)
