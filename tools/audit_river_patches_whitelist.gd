extends SceneTree
## Read-only audit: computes the exact whitelist of files in
## res://scripts/renewal/rebuild/assets/river_patches/ that are actually referenced
## across all 226 stream scenes (Cell_* and far.scn) and current river/route caches.
## Usage:
##   Godot_console --headless --path D:/xiaojuWorld/renewal/project \
##     --script D:/xiaojuWorld/renewal/tools/audit_river_patches_whitelist.gd -- \
##     --restyle=0 --out=D:/xiaojuWorld/renewal/work/perf_refactor_20261204/river_patches_whitelist.json

const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const CACHE_DIR := "res://scripts/renewal/rebuild/assets/river_patches/"

var _out_path := "D:/xiaojuWorld/renewal/work/perf_refactor_20261204/river_patches_whitelist.json"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_path = a.substr(6)
	create_timer(240.0).timeout.connect(func() -> void:
		push_error("WHITELIST_AUDIT_TIMEOUT")
		quit(3)
	)
	call_deferred("_run")


func _run() -> void:
	var main_scene := load("res://scenes/world/main.tscn") as PackedScene
	if main_scene == null:
		push_error("Cannot load main.tscn")
		quit(2)
		return
	var main := main_scene.instantiate()
	root.add_child(main)
	var layer: Node = null
	var rivers: Node = null
	for _i in range(180):
		await process_frame
		layer = main.get_node_or_null("RenewalLayer")
		if layer != null:
			rivers = layer.get("rivers") as Node
			if is_instance_valid(rivers):
				break
	if rivers == null:
		push_error("ShallowRivers not initialized")
		quit(2)
		return

	var keep := {}
	# 1. Fixed v11 river / mask / metadata assets
	for fixed_name in [
		"bed_v11.res",
		"water_v11.res",
		"bed_tinted_union_v11.res",
		"bed_colliders_v11.res",
		"sea_mask_v11.res",
		"stream_terrain_unchanged_v11.json",
	]:
		if FileAccess.file_exists(CACHE_DIR + fixed_name):
			keep[fixed_name] = "fixed_v11"

	# 2. Scan existing sea_openings_v11_* and nature_*_v5*
	var dir := DirAccess.open(CACHE_DIR)
	if dir == null:
		push_error("Cannot open " + CACHE_DIR)
		quit(2)
		return
	var all_files: Array[String] = []
	dir.list_dir_begin()
	var fn := dir.get_next()
	while fn != "":
		if not dir.current_is_dir():
			all_files.append(fn)
		fn = dir.get_next()
	dir.list_dir_end()

	for f in all_files:
		if f.begins_with("sea_openings_v11_") and f.ends_with(".res"):
			keep[f] = "sea_openings_v11"
		elif f.begins_with("nature_") and (f.ends_with("_v5.json") or f.contains("_v5_")):
			keep[f] = "river_nature_v5"

	# 3. Compute exact shallow_rivers.gd signatures across ALL stream_precision160/*.scn
	#    (matches shallow_rivers.gd L561-580 and bake_stream_river_terrain.gd L41-56)
	var staging := Node3D.new()
	staging.name = "WhitelistAuditStaging"
	root.add_child(staging)
	var scenes_checked := 0
	var hash_hits := 0
	var hash_nodes_checked := 0
	var stream_files := DirAccess.get_files_at(SiteClear.STREAM_SCENES)
	for sfile in stream_files:
		if sfile.get_extension() != "scn":
			continue
		var packed := load(SiteClear.STREAM_SCENES.path_join(sfile)) as PackedScene
		if packed == null:
			continue
		var scene := packed.instantiate()
		if sfile.begins_with("cell_"):
			scene.name = "Cell_" + sfile.get_basename().trim_prefix("cell_")
		staging.add_child(scene)
		for tname in ["MeshInstance3D", "CollisionShape3D"]:
			for node in scene.find_children("*", tname, true, false):
				if not bool(rivers.call("_terrain", node)):
					continue
				var resource: Resource = node.mesh if node is MeshInstance3D else node.shape
				if resource == null:
					continue
				hash_nodes_checked += 1
				var orig_rp := str(resource.resource_path)
				if orig_rp.is_empty():
					orig_rp = str(resource.get_meta("_orig_resource_path", node.get_meta("_orig_resource_path", "")))
				var scope := str(rivers.call("_node_cache_scope", node))
				var identity: String = ("river_mesh_v11|" if node is MeshInstance3D else "river_v11|") + orig_rp + "|" + scope + "|" + str(node.global_transform)
				var sig := identity.sha256_text()
				var fname := sig + ".res"
				if FileAccess.file_exists(CACHE_DIR + fname):
					if not keep.has(fname):
						keep[fname] = "river_terrain_v11:" + sfile
						hash_hits += 1
		staging.remove_child(scene)
		scene.free()
		scenes_checked += 1

	# 4. Also check currently resident world nodes (e.g., DistantWorld / Far_* / loaded terrain)
	var world: Node = layer.get("world")
	if world != null:
		for tname in ["MeshInstance3D", "CollisionShape3D"]:
			for node in world.find_children("*", tname, true, false):
				if not bool(rivers.call("_terrain", node)):
					continue
				var resource: Resource = node.mesh if node is MeshInstance3D else node.shape
				if resource == null:
					continue
				var orig_rp := str(resource.resource_path)
				if orig_rp.is_empty():
					orig_rp = str(resource.get_meta("_orig_resource_path", node.get_meta("_orig_resource_path", "")))
				var scope := str(rivers.call("_node_cache_scope", node))
				var identity: String = ("river_mesh_v11|" if node is MeshInstance3D else "river_v11|") + orig_rp + "|" + scope + "|" + str(node.global_transform)
				var sig := identity.sha256_text()
				var fname := sig + ".res"
				if FileAccess.file_exists(CACHE_DIR + fname) and not keep.has(fname):
					keep[fname] = "river_terrain_v11:world_live"
					hash_hits += 1

	var prune: Array[String] = []
	for f in all_files:
		if not keep.has(f):
			prune.append(f)
	prune.sort()
	var keep_keys := keep.keys()
	keep_keys.sort()

	var report := {
		"scenes_checked": scenes_checked,
		"hash_nodes_checked": hash_nodes_checked,
		"total_files": all_files.size(),
		"keep_count": keep.size(),
		"hash_hits": hash_hits,
		"prune_count": prune.size(),
		"keep": keep,
		"prune": prune,
	}
	var out_f := FileAccess.open(_out_path, FileAccess.WRITE)
	if out_f != null:
		out_f.store_string(JSON.stringify(report, "\t"))
		out_f.close()
	print("RIVER_WHITELIST_AUDIT scenes=%d total=%d keep=%d (hash_hits=%d) prune=%d" % [
		scenes_checked, all_files.size(), keep.size(), hash_hits, prune.size()
	])
	quit(0)
