extends RefCounted
## Lightweight runtime biome sampler (replaces bake-coupled scenic_biomes130.gdc).

static var spec: Dictionary = {}
static var field: Image
static var texture: Texture2D


static func ready_data() -> void:
	if not spec.is_empty():
		return
	spec = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes_v13.json"))
	texture = load("res://assets/materials/biome_field130.png")
	field = texture.get_image()


static func color_at(p: Vector2) -> Color:
	ready_data()
	var b: Array = spec.bounds
	var uv := Vector2((p.x - b[0]) / b[2], (p.y - b[1]) / b[3])
	var x: float = clampf(uv.x * (field.get_width() - 1), 0.0, float(field.get_width() - 1))
	var y: float = clampf(uv.y * (field.get_height() - 1), 0.0, float(field.get_height() - 1))
	var ix: int = floori(x)
	var iy: int = floori(y)
	var nx: int = mini(ix + 1, field.get_width() - 1)
	var ny: int = mini(iy + 1, field.get_height() - 1)
	var c: Color = field.get_pixel(ix, iy).lerp(field.get_pixel(nx, iy), x - ix).lerp(field.get_pixel(ix, ny).lerp(field.get_pixel(nx, ny), x - ix), y - iy)
	c.a = 1.0
	return c


static func id_at(p: Vector2, height: float = 0.0) -> String:
	ready_data()
	var uv := Vector2((p.x + 672.0) / 1344.0, (p.y + 752.0) / 1504.0)
	var ix: int = clampi(roundi(uv.x * (field.get_width() - 1)), 0, field.get_width() - 1)
	var iy: int = clampi(roundi(uv.y * (field.get_height() - 1)), 0, field.get_height() - 1)
	if p.y < -285.0 and height > 60.0:
		return "E8"
	return "E" + str(clampi(roundi(field.get_pixel(ix, iy).a * 12.0), 1, 12))


static func nearest_region(p: Vector2) -> Dictionary:
	ready_data()
	var result: Dictionary = spec.regions[0]
	var best: float = INF
	for r in spec.regions:
		var d: float = Vector2((p.x - r.x) / r.rx, (p.y - r.z) / r.rz).length()
		if d < best:
			best = d
			result = r
	return result


static func biome(p: Vector2, h: float = 0.0) -> Dictionary:
	ready_data()
	var result: Dictionary = spec.biomes[id_at(p, h)].duplicate(true)
	var r: Dictionary = nearest_region(p)
	if r.has("tree_override"):
		result.trees = r.tree_override
		result.rock = r.rock_override
		result.fog = r.fog_override
	return result


static func bind(material: ShaderMaterial) -> void:
	ready_data()
	material.set_shader_parameter("scenic_biomes_enabled", true)
	material.set_shader_parameter("scenic_biome_field", texture)
