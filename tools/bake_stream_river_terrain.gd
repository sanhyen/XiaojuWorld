extends SceneTree
## From the project: Godot --headless --script ../tools/bake_stream_river_terrain.gd -- --restyle=0
## Rebuilds streamed river cuts and records terrain that needs no cut.

const SiteClear = preload("res://scripts/renewal/site_clear.gd")


func _initialize() -> void:
	create_timer(240.0).timeout.connect(func(): quit(3))
	call_deferred("_bake")


func _bake() -> void:
	if DisplayServer.get_name() != "headless":
		push_error("Use --headless for the terrain bake")
		quit(2)
		return
	var main_scene := load("res://scenes/world/main.tscn") as PackedScene
	if main_scene == null:
		quit(2)
		return
	var main := main_scene.instantiate()
	root.add_child(main)
	var rivers: Node
	for i in range(180):
		await process_frame
		var layer := main.get_node_or_null("RenewalLayer")
		if layer != null:
			rivers = layer.get("rivers") as Node
			if is_instance_valid(rivers):
				break
	if rivers == null:
		push_error("Shallow rivers did not initialize")
		quit(2)
		return
	rivers.set("_stream_terrain_unchanged", {})
	var staging := Node3D.new()
	staging.name = "RiverTerrainBake"
	root.add_child(staging)
	var scenes := 0
	for file in DirAccess.get_files_at(SiteClear.STREAM_SCENES):
		if file.get_extension() != "scn":
			continue
		var packed := load(SiteClear.STREAM_SCENES.path_join(file)) as PackedScene
		if packed == null:
			push_error("Cannot load " + file)
			quit(2)
			return
		var scene := packed.instantiate()
		if file.begins_with("cell_"):
			scene.name = "Cell_" + file.get_basename().trim_prefix("cell_")
		staging.add_child(scene)
		rivers.bake_stream_terrain(scene)
		scene.free()
		scenes += 1
		await process_frame
	var result: Error = rivers.save_stream_terrain_results()
	print("STREAM_RIVER_TERRAIN scenes=%d unchanged=%d code=%d" % [
		scenes, rivers.get("_stream_terrain_unchanged").size(), result,
	])
	quit(0 if result == OK and scenes > 0 else 2)
