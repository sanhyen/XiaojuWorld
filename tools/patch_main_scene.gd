extends SceneTree
## 幂等地把整改层节点挂到主场景（二进制 .scn）上。
const MAIN_SCENE := "res://.godot/exported/133200997/export-57e18eefd1a28040c04db14c98ec0646-main.scn"
const LAYER_SCRIPT := "res://scripts/renewal/renewal_layer.gd"

func _init() -> void:
	var ps: PackedScene = load(MAIN_SCENE)
	var root: Node = ps.instantiate()
	var existing := root.get_node_or_null("RenewalLayer")
	if existing != null:
		print("already patched")
		root.free()
		quit()
		return
	var layer := Node.new()
	layer.name = "RenewalLayer"
	layer.set_script(load(LAYER_SCRIPT))
	root.add_child(layer)
	layer.owner = root
	var out := PackedScene.new()
	var e := out.pack(root)
	print("pack=", e)
	var se := ResourceSaver.save(out, MAIN_SCENE)
	print("save=", se)
	root.free()
	quit()
