extends SceneTree
func _init() -> void:
	var path := "res://.godot/exported/133200997/export-57e18eefd1a28040c04db14c98ec0646-main.scn"
	var ps := load(path)
	print("loaded: ", ps)
	var inst = ps.instantiate()
	print("root: ", inst.name, " class=", inst.get_class(), " script=", inst.get_script())
	print("children=", inst.get_child_count())
	for p in inst.get_property_list():
		if p.usage & PROPERTY_USAGE_STORAGE:
			print("  prop ", p.name, "=", str(inst.get(p.name)).substr(0, 60))
	print("packed scene state ok")
	inst.free()
	quit()
