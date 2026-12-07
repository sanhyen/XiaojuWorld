extends SceneTree

# Builds a Godot 4 PCK from a project directory using PCKPacker.
# usage: godot --headless --script ../tools/build_pck.gd -- <project_dir> <output_pck> [--qa-overlay=<qa_pck>] [res://path=source]

func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	var raw_args := OS.get_cmdline_user_args()
	var pos_args: Array[String] = []
	var qa_overlay_pck := ""
	for a in raw_args:
		if a.begins_with("--qa-overlay="):
			qa_overlay_pck = a.substr("--qa-overlay=".length())
		else:
			pos_args.append(a)
	if pos_args.size() < 2:
		print("usage: -- <project_dir> <output_pck> [--qa-overlay=<qa_pck>] [res://path=source]")
		quit(2)
		return
	var root_dir: String = pos_args[0].replace("\\", "/").trim_suffix("/")
	var out_pck: String = pos_args[1]
	var files := _collect(root_dir)
	if files.is_empty():
		push_error("No project files to pack: " + root_dir)
		quit(2)
		return
	var pck := PCKPacker.new()
	var err := pck.pck_start(out_pck, 32)
	if err != OK:
		print("pck_start failed: ", err)
		quit(3)
		return
	var qa_pck: PCKPacker = null
	if not qa_overlay_pck.is_empty():
		qa_pck = PCKPacker.new()
		var qerr := qa_pck.pck_start(qa_overlay_pck, 32)
		if qerr != OK:
			push_error("qa_pck start failed: %d" % qerr)
			quit(3)
			return

	files.sort()
	var added := 0
	var qa_added := 0
	var skipped_legacy := 0
	var dead_or_baked_assets := {
		"scripts/renewal/rebuild/assets/palace_collision_20261107.glb": true,
		"scripts/renewal/rebuild/assets/palace_art_release.glb": true,
		"scripts/renewal/rebuild/assets/palace_world.glb": true,
		"scripts/renewal/rebuild/assets/mountain_gate.glb": true,
		"data/renewal/road_layout_cache.res": true,
		"data/renewal/road_snap_cache.res": true,
		"data/renewal/world_bridges_cache_v10.res": true,
		# Raw GLBs superseded by lossless baked native Godot .scn/.res caches (verify cache exists before skipping)
		"scripts/renewal/rebuild/assets/palace_traversal_20261107.glb": "data/renewal/palace_traversal_s2.scn",
		"scripts/renewal/rebuild/assets/sky_rock_kit_20261107.glb": "data/renewal/sky_rock_kit_v10.res",
		"assets/renewal/models/s1_landform_terraced.glb": "data/renewal/s1_landform_terraced.scn",
		"assets/renewal/models/s2_cliffs_terraced.glb": "data/renewal/s2_cliffs_terraced.scn",
		"assets/renewal/models/s2_foliage_voxel.glb": "data/renewal/s2_foliage_voxel.scn",
		"assets/renewal/models/s2_pool_beds.glb": "data/renewal/s2_pool_beds.scn",
		"assets/yuushya/yuushya_props_kit.glb": "data/renewal/yuushya_props_kit_v10.res",
		"assets/haien/haien_hero_kit.glb": "data/renewal/haien_hero_kit_v10.res",
		"assets/bazaar/bazaar_arch_kit_v2.glb": "data/renewal/bazaar_asset_kit_v5.res",
		"assets/bazaar/bazaar_props_kit_v2.glb": "data/renewal/bazaar_asset_kit_v5.res",
		"assets/bazaar/bazaar_v7_kit.glb": "data/renewal/bazaar_asset_kit_v5.res",
		"data/renewal/road_geom_cache_v10.res": "data/renewal/road_geom_near_v10.res",
		"scripts/renewal/rebuild/assets/river_patches/bed_chunks_pack_v11.res": "scripts/renewal/rebuild/assets/river_patches/bed_chunks_near_v11.res",
		"scripts/renewal/rebuild/assets/river_patches/water_chunks_pack_v11.res": "scripts/renewal/rebuild/assets/river_patches/water_chunks_near_v11.res",
		"scripts/renewal/rebuild/assets/river_patches/bed_colliders_v11.res": "scripts/renewal/rebuild/assets/river_patches/bed_colliders_near_v11.res",
		"data/renewal/mc_tex_pack_v1.res": true,
	}
	var qa_only_files := {
		"scripts/renewal/restyle/batch3_verify.gd": true,
		"scripts/renewal/restyle/batch4_verify.gd": true,
	}

	var has_world_clean := FileAccess.file_exists(root_dir + "/assets/world_clean/far.scn")
	var has_bed_cells_meta := FileAccess.file_exists(root_dir + "/scripts/renewal/rebuild/assets/river_patches/bed_cells_meta_v11.res")
	for f in files:
		var rel := f.substr(root_dir.length() + 1)
		# Godot/app_userdata can be created under the project by local test runs.
		if rel.begins_with("probe/") or rel.begins_with("Godot/") or rel == "project.godot" or rel.ends_with(".bak"):
			continue
		if has_world_clean and rel.begins_with("assets/world/stream_precision160/") and rel.ends_with(".scn"):
			skipped_legacy += 1
			continue
		if has_bed_cells_meta and rel in [
			"scripts/renewal/rebuild/assets/river_patches/bed_v11.res",
			"scripts/renewal/rebuild/assets/river_patches/bed_tinted_union_v11.res",
			"scripts/renewal/rebuild/assets/river_patches/water_v11.res",
		]:
			skipped_legacy += 1
			continue
		if rel.begins_with("scripts/renewal/qa/") or qa_only_files.has(rel):
			if qa_pck != null:
				var qe := qa_pck.add_file("res://" + rel, f)
				if qe != OK:
					push_error("Cannot add %s to QA PCK (%d)" % [rel, qe])
					quit(4)
					return
				qa_added += 1
			else:
				skipped_legacy += 1
			continue
		if dead_or_baked_assets.has(rel):
			var replacement: Variant = dead_or_baked_assets[rel]
			if replacement is bool and bool(replacement):
				skipped_legacy += 1
				continue
			if replacement is String and FileAccess.file_exists(root_dir + "/" + str(replacement)):
				skipped_legacy += 1
				continue
		if rel.begins_with("scripts/renewal/rebuild/assets/river_patches/"):
			var bname := rel.get_file()
			var has_river_packs := FileAccess.file_exists(root_dir + "/scripts/renewal/rebuild/assets/river_patches/bed_chunks_pack_v11.res") and FileAccess.file_exists(root_dir + "/scripts/renewal/rebuild/assets/river_patches/water_chunks_pack_v11.res")
			var is_old_river := (
				bname == "bed.res" or bname == "water.res" or bname == "sea_mask.res"
				or bname.match("nature_*_v3.json") or bname.match("nature_*_v3_*.bin")
				or (has_river_packs and (bname.begins_with("bed_chunks_union_v11_") or bname.begins_with("water_chunks_v11_")))
				or ((bname.begins_with("bed_") or bname.begins_with("water_") or bname.begins_with("sea_mask_")
					or bname.begins_with("sea_openings_") or bname.begins_with("stream_terrain_unchanged_"))
					and not bname.contains("v11"))
			)
			if is_old_river:
				skipped_legacy += 1
				continue
		var e := pck.add_file("res://" + rel, f)
		if e != OK:
			push_error("Cannot add %s to PCK (%d)" % [rel, e])
			quit(4)
			return
		added += 1

	var has_proj_bin := false
	for extra_v in pos_args.slice(2):
		var extra: String = str(extra_v)
		var parts: PackedStringArray = extra.split("=", true, 1)
		if parts.size() != 2:
			push_error("Invalid PCK path mapping: " + extra)
			quit(2)
			return
		if parts[0] == "res://project.binary":
			has_proj_bin = true
		var e := pck.add_file(parts[0], parts[1])
		if e != OK:
			push_error("Cannot add %s to PCK (%d)" % [parts[0], e])
			quit(4)
			return
		added += 1
		print("extra ", parts[0], " -> ", e)

	# Guardrail: always ensure res://project.binary is packed so --main-pack / XiaojuWorld.exe can boot main_scene.
	if not has_proj_bin:
		var pb_src := ""
		if FileAccess.file_exists(root_dir + "/project.binary"):
			pb_src = root_dir + "/project.binary"
		elif FileAccess.file_exists(root_dir + "/_project.binary.bak"):
			pb_src = root_dir + "/_project.binary.bak"
		if pb_src.is_empty():
			push_error("Missing res://project.binary (neither project.binary nor _project.binary.bak found)")
			quit(2)
			return
		var pe := pck.add_file("res://project.binary", pb_src)
		if pe != OK:
			push_error("Cannot add auto res://project.binary (%d)" % pe)
			quit(4)
			return
		added += 1
		print("extra res://project.binary -> ", pe, " (auto from ", pb_src, ")")

	print("packing %d files (skipped_legacy=%d, qa_overlay=%d) -> %s" % [added, skipped_legacy, qa_added, out_pck])
	var fe := pck.flush(true)
	print("flush=", fe)
	var qfe := OK
	if qa_pck != null:
		qfe = qa_pck.flush(true)
		print("qa_flush=%d path=%s files=%d" % [qfe, qa_overlay_pck, qa_added])
	quit(0 if (fe == OK and qfe == OK) else 4)


func _collect(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if n != "." and n != "..":
			var p := dir + "/" + n
			if d.current_is_dir():
				out.append_array(_collect(p))
			else:
				out.append(p)
		n = d.get_next()
	d.list_dir_end()
	return out
