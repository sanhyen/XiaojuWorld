extends SceneTree

## From the project: Godot --headless --script ../tools/bake_stream_multimeshes.gd
## Rebuild after changing any source stream_precision160 scene.
const SiteClear = preload("res://scripts/renewal/site_clear.gd")

func _initialize() -> void:
	create_timer(180).timeout.connect(func(): quit(3))
	call_deferred("_bake")

func _bake() -> void:
	var output := ProjectSettings.globalize_path(SiteClear.STREAM_BUFFERS)
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(2)
		return
	var scenes := 0
	var buffers := 0
	var bytes := 0
	for file in DirAccess.get_files_at(SiteClear.STREAM_SCENES):
		if file.get_extension() != "scn":
			continue
		var scene_path := SiteClear.STREAM_SCENES + file
		var source := FileAccess.open(scene_path, FileAccess.READ)
		var scene := load(scene_path) as PackedScene
		if source == null or scene == null:
			push_error("Cannot load " + scene_path)
			quit(2)
			return
		var index := {}
		var content: Array[PackedByteArray] = []
		var offset := 0
		var state := scene.get_state()
		for i in range(state.get_node_count()):
			for prop in range(state.get_node_property_count(i)):
				var value = state.get_node_property_value(i, prop)
				if not value is MultiMesh:
					continue
				var mm: MultiMesh = value
				if not mm.resource_path.begins_with(scene_path + "::") or mm.instance_count <= 0:
					continue
				var id := mm.resource_path.get_slice("::", 1)
				if index.has(id):
					continue
				var data := mm.buffer
				if data.size() != mm.instance_count * SiteClear.instance_stride(mm):
					push_error("Unexpected MultiMesh layout " + mm.resource_path)
					quit(2)
					return
				var payload := data.to_byte_array()
				index[id] = Vector2i(offset, data.size())
				content.append(payload)
				offset += payload.size()
		if index.is_empty():
			continue
		var snapshot := FileAccess.open(output.path_join(file.get_basename() + ".bin"), FileAccess.WRITE)
		if snapshot == null:
			push_error("Cannot write instance snapshot for " + scene_path)
			quit(2)
			return
		snapshot.store_64(source.get_length())
		snapshot.store_var(index)
		for buffer in content:
			snapshot.store_buffer(buffer)
		snapshot.flush()
		if snapshot.get_error() != OK:
			push_error("Failed writing instance snapshot for " + scene_path)
			quit(2)
			return
		scenes += 1
		buffers += index.size()
		bytes += offset
		await process_frame
	print("STREAM_MULTIMESH_BAKE scenes=%d buffers=%d payload_bytes=%d" % [scenes, buffers, bytes])
	quit(0 if scenes > 0 and buffers > 0 else 2)
