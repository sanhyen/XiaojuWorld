extends SceneTree

## Run with --bake-spawn-ribbons after -- to regenerate the clipped spawn meshes.
const Batch2 = preload("res://scripts/renewal/restyle/batch2_restyle.gd")

func _initialize() -> void:
	create_timer(120.0).timeout.connect(func(): quit(3))
	call_deferred("_bake")

func _bake() -> void:
	if not OS.get_cmdline_user_args().has("--bake-spawn-ribbons"):
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Batch2.RIBBON_CACHE)) != OK:
		quit(2)
		return
	var scene := load("res://scenes/world/main.tscn") as PackedScene
	var main := scene.instantiate()
	root.add_child(main)
	var layer: Node
	for i in range(120):
		await process_frame
		layer = main.get_node_or_null("RenewalLayer")
		if layer != null and layer.get("batch4_restyle") != null:
			break
	if layer == null:
		quit(2)
		return
	var batch := layer.get_node_or_null("Batch2Restyle")
	if batch == null:
		quit(2)
		return
	for name in ["cell_2_2", "cell_3_2"]:
		var pack := load("res://assets/world/stream_precision160/" + name + ".scn") as PackedScene
		var cell := pack.instantiate()
		root.add_child(cell)
		for ribbon in cell.find_children("ContinuousRibbon*", "MeshInstance3D", true, false):
			batch._clip_overlapping_ribbon_mesh(ribbon)
		cell.queue_free()
		await process_frame
	var files := DirAccess.get_files_at(Batch2.RIBBON_CACHE)
	print("SPAWN_RIBBON_CACHE count=", files.size())
	quit(0 if not files.is_empty() else 2)
