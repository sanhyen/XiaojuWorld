extends RefCounted
## Offline copies of streamed multi-surface meshes. Loading geometry uploads
## CPU data without synchronously downloading the source surface from the GPU.

const AssetPaths = preload("res://scripts/renewal/site_clear.gd")
const DIRECTORY := "res://scripts/renewal/rebuild/assets/stream_mesh_geometry/"

static var _scene_sizes: Dictionary[String, int] = {}


static func path_for(mesh: Mesh) -> String:
	if not mesh is ArrayMesh or not mesh.resource_path.begins_with(AssetPaths.STREAM_SCENES):
		return ""
	var scene := mesh.resource_path.get_slice("::", 0)
	if scene == mesh.resource_path:
		return ""
	if not _scene_sizes.has(scene):
		var file := FileAccess.open(scene, FileAccess.READ)
		_scene_sizes[scene] = file.get_length() if file != null else -1
	var size := _scene_sizes[scene]
	if size < 0:
		return ""
	return DIRECTORY.path_join("%s_%d.res" % [mesh.resource_path.sha256_text(), size])


static func load_copy(source: Mesh) -> ArrayMesh:
	var path := path_for(source)
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var copy := ResourceLoader.load(path, "ArrayMesh", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
	if copy == null or copy.get_surface_count() != source.get_surface_count() or copy.get_aabb() != source.get_aabb():
		return null
	copy.shadow_mesh = (source as ArrayMesh).shadow_mesh
	return copy
