extends RefCounted

const AREA := Rect2(310.0, 274.0, 62.0, 60.0)
const PIXELS_PER_METER := 8.0
const MIN_HEIGHT := -4.0
const HEIGHT_RANGE := 24.0
const COV_CACHE_PATH := "res://data/renewal/cape_paving_cov_v1.res"


static func coverage(groups: Array) -> ImageTexture:
	if not OS.get_cmdline_user_args().has("--bake-cape-cov") and ResourceLoader.exists(COV_CACHE_PATH):
		var cres := ResourceLoader.load(COV_CACHE_PATH)
		if cres != null and cres.has_meta("cov_img"):
			var cimg := cres.get_meta("cov_img") as Image
			if cimg != null:
				return ImageTexture.create_from_image(cimg)
	var dimensions := Vector2i(AREA.size * PIXELS_PER_METER)
	var image := Image.create_empty(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
	for group in groups:
		var vertices: PackedVector3Array = group.get("v", PackedVector3Array())
		var indices: PackedInt32Array = group.get("i", PackedInt32Array())
		for i in range(0, indices.size(), 3):
			var a := vertices[indices[i]]
			var b := vertices[indices[i + 1]]
			var c := vertices[indices[i + 2]]
			var a2 := Vector2(a.x, a.z)
			var b2 := Vector2(b.x, b.z)
			var c2 := Vector2(c.x, c.z)
			var bounds := Rect2(a2, Vector2.ZERO).expand(b2).expand(c2)
			if not AREA.intersects(bounds):
				continue
			var area := (b2 - a2).cross(c2 - a2)
			if absf(area) < 0.0001:
				continue
			var low := Vector2i(((bounds.position - AREA.position) * PIXELS_PER_METER).floor()).max(Vector2i.ZERO)
			var high := Vector2i(((bounds.end - AREA.position) * PIXELS_PER_METER).ceil()).min(dimensions)
			for z in range(low.y, high.y):
				for x in range(low.x, high.x):
					var p := AREA.position + (Vector2(x, z) + Vector2(0.5, 0.5)) / PIXELS_PER_METER
					var u := (p - a2).cross(c2 - a2) / area
					var v := (b2 - a2).cross(p - a2) / area
					if minf(u, v) < 0.0 or u + v > 1.0:
						continue
					var y := a.y + (b.y - a.y) * u + (c.y - a.y) * v
					var encoded_y := clampf((y - MIN_HEIGHT) / HEIGHT_RANGE, 0.0, 1.0)
					var previous := image.get_pixel(x, z)
					if previous.a == 0.0 or encoded_y >= previous.r:
						image.set_pixel(x, z, Color(encoded_y, 0.0, 0.0, 1.0))
	return ImageTexture.create_from_image(image)
