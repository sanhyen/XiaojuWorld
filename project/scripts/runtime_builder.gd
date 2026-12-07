extends RefCounted
## Lightweight runtime geometry/font builder replacing monolithic bake-time builder.gd.
## Provides font loading and minimal home bouquet / memory display geometry without bake dependencies.

var root: Node3D
var batches: Dictionary = {}
var mats: Dictionary = {}
var box_mesh := BoxMesh.new()
var font: Font
var box_count := 0
var collision_count := 0
var primitive_meshes: Dictionary = {}


func _init(target: Node3D) -> void:
	root = target
	box_mesh.size = Vector3.ONE
	if ResourceLoader.exists("res://assets/fonts/NotoSansSC-Medium.ttf"):
		font = load("res://assets/fonts/NotoSansSC-Medium.ttf")
	elif ResourceLoader.exists("res://assets/fonts/NotoSansSC.ttf"):
		var variation := FontVariation.new()
		variation.base_font = load("res://assets/fonts/NotoSansSC.ttf")
		variation.variation_opentype = {"wght": 500.0}
		font = variation
	else:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC"])
		font = sf


func material(color: String) -> StandardMaterial3D:
	if not mats.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(color)
		m.roughness = 0.86
		mats[color] = m
	return mats[color]


func box(pos: Vector3, size: Vector3, color: String, solid: bool = false, angle: float = 0.0, _surface_kind: String = "") -> void:
	oriented_box(pos, size, color, Basis(Vector3.UP, angle), solid)


func oriented_box(pos: Vector3, size: Vector3, color: String, basis: Basis, solid: bool = false, _surface_kind: String = "") -> void:
	var key := "box"
	if not batches.has(key):
		batches[key] = []
	batches[key].append([Transform3D(basis.scaled_local(size), pos), Color(color)])
	box_count += 1
	if solid and root != null:
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var form := BoxShape3D.new()
		form.size = size
		col.shape = form
		body.add_child(col)
		root.add_child(body)
		body.transform = Transform3D(basis, pos)
		collision_count += 1


func beam(a: Vector3, c: Vector3, width: float, color: String, solid: bool = false) -> void:
	var y: Vector3 = (c - a).normalized()
	var x: Vector3 = Vector3.UP.cross(y).normalized() if absf(y.y) < 0.99 else Vector3.RIGHT
	oriented_box((a + c) * 0.5, Vector3(width, a.distance_to(c), width), color, Basis(x, y, x.cross(y)), solid)


func shape(pos: Vector3, size: Vector3, color: String, kind: String = "pot", angle: float = 0.0, _surface_kind: String = "") -> void:
	if not primitive_meshes.has(kind):
		if kind == "shrub":
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = 8
			sphere.rings = 3
			primitive_meshes[kind] = sphere
		else:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.5
			cyl.bottom_radius = 0.36 if kind == "pot" else 0.5
			cyl.height = 1.0
			cyl.radial_segments = 12
			cyl.rings = 0
			primitive_meshes[kind] = cyl
	if not batches.has(kind):
		batches[kind] = []
	batches[kind].append([Transform3D(Basis(Vector3.UP, angle).scaled_local(size), pos), Color(color)])
	box_count += 1


func bouquet(p: Vector3, index: int, colors: Array = []) -> void:
	shape(p + Vector3(0, 0.16, 0), Vector3(0.24, 0.32, 0.24), "d2c2a5", "pot")
	for i in 5:
		var q := p + Vector3(sin(i * 2.4) * 0.14, 0.48 + (i % 3) * 0.08, cos(i * 2.4) * 0.14)
		beam(p + Vector3(0, 0.22, 0), q, 0.02, "718657")
		var tone: String = colors[i % colors.size()] if not colors.is_empty() else ["c8afca", "e2c797", "92ac7d"][clampi(index, 0, 2)]
		shape(q, Vector3(0.19, 0.15, 0.19), tone, "shrub")


func text3d(words: String, pos: Vector3, size: float = 0.025, color: String = "eee8d7", angle: float = 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font = font
	l.font_size = 48
	l.pixel_size = size
	l.modulate = Color(color)
	l.outline_size = 0
	l.no_depth_test = false
	l.double_sided = false
	l.position = pos
	l.rotation.y = angle
	if root != null:
		root.add_child(l)
	return l


func finish() -> void:
	if root == null:
		batches.clear()
		return
	for key in batches:
		var instances: Array = batches[key]
		if instances.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = box_mesh if key == "box" else primitive_meshes[key]
		mm.instance_count = instances.size()
		for i in instances.size():
			mm.set_instance_transform(i, instances[i][0])
			mm.set_instance_color(i, instances[i][1])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		var m := material("ffffff")
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		node.material_override = m
		root.add_child(node)
	batches.clear()
