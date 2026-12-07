extends SceneTree
## From the project: Godot --headless --script ../tools/bake_stream_mesh_geometry.gd
## Rebuild after changing any source stream_precision160 scene.
## Pass -- --verify-geometry to compare the baked geometry without rewriting it.

const AssetPaths = preload("res://scripts/renewal/site_clear.gd")
const Geometry = preload("res://scripts/renewal/restyle/stream_mesh_geometry.gd")


func _initialize() -> void:
	create_timer(180.0).timeout.connect(func(): quit(3))
	call_deferred("_bake")


func _bake() -> void:
	var verify := "--verify-geometry" in OS.get_cmdline_user_args()
	var dir := ProjectSettings.globalize_path(Geometry.DIRECTORY)
	if not verify and DirAccess.make_dir_recursive_absolute(dir) != OK:
		quit(2)
		return
	var written := {}
	for file in DirAccess.get_files_at(AssetPaths.STREAM_SCENES):
		if file.get_extension() != "scn":
			continue
		var scene := load(AssetPaths.STREAM_SCENES.path_join(file)) as PackedScene
		if scene == null:
			push_error("Cannot load " + file)
			quit(2)
			return
		var state := scene.get_state()
		for i in range(state.get_node_count()):
			for j in range(state.get_node_property_count(i)):
				var value: Variant = state.get_node_property_value(i, j)
				if not value is MultiMesh:
					continue
				var mm := value as MultiMesh
				var mesh := mm.mesh as ArrayMesh
				if mm.use_colors or mesh == null or mesh.get_surface_count() < 2:
					continue
				var path := Geometry.path_for(mesh)
				if path.is_empty() or written.has(path):
					continue
				if verify:
					var baked := Geometry.load_copy(mesh)
					if baked == null or not _matches_geometry(mesh, baked):
						push_error("Geometry differs for " + mesh.resource_path)
						quit(2)
						return
					written[path] = true
					continue
				var copy := mesh.duplicate(false) as ArrayMesh
				if copy == null or copy.get_surface_count() != mesh.get_surface_count():
					push_error("Cannot copy " + mesh.resource_path)
					quit(2)
					return
				# Source materials and shadow meshes are assigned when used.
				# The snapshot only stores the original surface geometry and LODs.
				copy.shadow_mesh = null
				for surface in range(copy.get_surface_count()):
					copy.surface_set_material(surface, null)
				var result := ResourceSaver.save(copy, path, ResourceSaver.FLAG_COMPRESS)
				if result != OK:
					push_error("Cannot bake %s (%d)" % [mesh.resource_path, result])
					quit(2)
					return
				written[path] = true
		await process_frame
	print("STREAM_MESH_GEOMETRY mode=%s meshes=%d" % ["verify" if verify else "bake", written.size()])
	quit(0 if not written.is_empty() else 2)


func _matches_geometry(source: ArrayMesh, baked: ArrayMesh) -> bool:
	var a := ImporterMesh.from_mesh(source)
	var b := ImporterMesh.from_mesh(baked)
	for s in range(source.get_surface_count()):
		if source.surface_get_arrays(s) != baked.surface_get_arrays(s):
			return false
		if source.surface_get_blend_shape_arrays(s) != baked.surface_get_blend_shape_arrays(s):
			return false
		if a.get_surface_lod_count(s) != b.get_surface_lod_count(s):
			return false
		for lod in range(a.get_surface_lod_count(s)):
			if a.get_surface_lod_size(s, lod) != b.get_surface_lod_size(s, lod):
				return false
			if a.get_surface_lod_indices(s, lod) != b.get_surface_lod_indices(s, lod):
				return false
	return true
