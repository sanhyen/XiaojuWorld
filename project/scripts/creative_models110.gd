extends RefCounted

var materials: Dictionary = {}
var textures: Dictionary = {}
func material(tone: String, glow: bool = false) -> StandardMaterial3D:
	var key: String = tone + str(glow)
	if materials.has(key): return materials[key]
	var mat:= StandardMaterial3D.new(); mat.albedo_color = Color(tone); mat.roughness = 0.82
	if glow: mat.emission_enabled = true; mat.emission = Color(tone); mat.emission_energy_multiplier = 0.45
	materials[key] = mat; return mat
func box(root: Node3D, p: Vector3, s: Vector3, tone: String, angle: float = 0, glow: bool = false) -> MeshInstance3D:
	var node:= MeshInstance3D.new(); var mesh:= BoxMesh.new(); mesh.size = s; node.mesh = mesh; node.material_override = material(tone, glow); root.add_child(node); node.position = p; node.rotation.z = angle; return node
func cylinder(root: Node3D, p: Vector3, r: float, h: float, tone: String) -> MeshInstance3D:
	var node:= MeshInstance3D.new(); var mesh:= CylinderMesh.new(); mesh.top_radius = r; mesh.bottom_radius = r; mesh.height = h; mesh.radial_segments = 12; node.mesh = mesh; node.material_override = material(tone); root.add_child(node); node.position = p; return node
func leaf(root: Node3D, p: Vector3, tone: String, angle: float = 0):
	var l: MeshInstance3D = box(root, p, Vector3(0.12, 0.24, 0.035), tone, angle); l.rotation.y = 0.18
func photo(root: Node3D, p: Vector3, s: Vector2, variant: Dictionary):
	var path: String = str(variant.get("file", variant.get("photo", ""))); var texture: Texture2D
	if textures.has(path): texture = textures[path]
	elif path.begins_with("res://") and ResourceLoader.exists(path): texture = load(path); textures[path] = texture
	elif not path.is_empty():
		if (path.begins_with("user://") or path.is_absolute_path()) and FileAccess.file_exists(path):
			var pic:= Image.load_from_file(path)
			if pic != null and not pic.is_empty():
				if maxf(pic.get_width(), pic.get_height()) > 768:
					var ratio: float = 768.0 / maxf(pic.get_width(), pic.get_height()); pic.resize(maxi(1, roundi(pic.get_width() * ratio)), maxi(1, roundi(pic.get_height() * ratio)), Image.INTERPOLATE_LANCZOS)
				texture = ImageTexture.create_from_image(pic)
		elif ResourceLoader.exists(path): texture = load(path)
		if texture != null:
			if textures.size() >= 32: textures.erase(textures.keys()[0])
			textures[path] = texture
	if texture != null:
		var crop = variant.get("crop", [])
		if crop is Array and crop.size() == 3 and (crop[0] is int or crop[0] is float) and (crop[1] is int or crop[1] is float) and (crop[2] is int or crop[2] is float) and is_finite(float(crop[0])) and is_finite(float(crop[1])) and is_finite(float(crop[2])):
			var scale_value: float = clampf(float(crop[2]), 0.1, 1); var center: Vector2 = Vector2(crop[0], crop[1]).clamp(Vector2.ONE * scale_value * 0.5, Vector2.ONE * (1 - scale_value * 0.5)); var atlas:= AtlasTexture.new(); atlas.atlas = texture; atlas.region = Rect2((center - Vector2.ONE * scale_value * 0.5) * Vector2(texture.get_size()), Vector2(texture.get_size()) * scale_value); texture = atlas
		var ratio: float = float(texture.get_width()) / maxi(1, texture.get_height()); var width: float = minf(s.x, s.y * ratio)
		var node:= MeshInstance3D.new(); var mesh:= QuadMesh.new(); mesh.size = Vector2(width, width / ratio); node.mesh = mesh; var mat:= StandardMaterial3D.new(); mat.albedo_texture = texture; mat.roughness = 0.85; node.material_override = mat; root.add_child(node); node.position = p
	else:
		box(root, p, Vector3(s.x, s.y, 0.012), "C6C2B7")
		root.set_meta("missing_photo", path)
		var label:= Label3D.new(); label.text = "照片暂不可用"; label.font_size = 24; label.pixel_size = 0.004; label.position = p + Vector3(0, 0, 0.02); label.modulate = Color("4A4944"); root.add_child(label)
		if ResourceLoader.exists("res://assets/fonts/NotoSansSC-Medium.ttf"): label.font = load("res://assets/fonts/NotoSansSC-Medium.ttf")

func make(id: String, variant: Dictionary = {}) -> Node3D:
	var root:= Node3D.new(); root.name = "Work_" + id
	var tone: String = ["8aa8a2", "bd9baf", "d4bb85"][posmod(int(variant.get("tone", 0)), 3)]
	match id:
		"everyday_cover", "legacy_frame":
			box(root, Vector3(0, 0.35, 0), Vector3(0.7, 0.7, 0.07), "e6dbc1"); box(root, Vector3(0, 0.35, 0.041), Vector3(0.58, 0.58, 0.025), tone)
			var disc: MeshInstance3D = cylinder(root, Vector3(0, 0.35, 0.067), 0.23, 0.025, "344b49"); disc.rotation.x = PI * 0.5; cylinder(root, Vector3(0, 0.35, 0.085), 0.07, 0.02, "e2c68f").rotation.x = PI * 0.5
			for i in 3: box(root, Vector3(-0.22 + i * 0.22, 0.08, 0.06), Vector3(0.13, 0.025, 0.015), "f1e4c7")
		"record_stand":
			for x in [-0.49, 0.49]: box(root, Vector3(x, 0.5, 0), Vector3(0.08, 1, 0.42), "947956"); box(root, Vector3(x, 0.08, 0), Vector3(0.2, 0.08, 0.5), "705a44")
			for y in [0.18, 0.6]: box(root, Vector3(0, y, 0), Vector3(1.13, 0.08, 0.45), "a58b65")
			for i in 3:
				var cover: Node3D = make("everyday_cover", {"tone": i}); root.add_child(cover); cover.position = Vector3(-0.34 + i * 0.34, 0.22, 0); cover.scale = Vector3.ONE * 0.44
		"street_box":
			box(root, Vector3(0, 0.07, 0), Vector3(1.1, 0.14, 0.7), "a48b67"); box(root, Vector3(0, 0.15, 0.2), Vector3(1, 0.03, 0.15), "7d8e8c")
			for i in 3:
				var p:= Vector3(-0.33 + i * 0.33, 0.33 + i % 2 * 0.1, -0.1); box(root, p, Vector3(0.25, 0.36 + i % 2 * 0.2, 0.28), ["d1bdb0", "9eb8af", "e2d2ab"][i]); box(root, p + Vector3(0, 0.2 + i % 2 * 0.1, 0), Vector3(0.3, 0.07, 0.34), "697e74")
				for j in 2: box(root, p + Vector3(0, -0.07 + j * 0.14, 0.15), Vector3(0.1, 0.07, 0.015), "f4db9e", 0, true)
		"street_lamp":
			cylinder(root, Vector3(0, 0.08, 0), 0.22, 0.16, "8d826a"); cylinder(root, Vector3(0, 0.7, 0), 0.045, 1.3, "6d7868"); box(root, Vector3(0, 1.27, 0), Vector3(0.45, 0.07, 0.42), "756c50"); box(root, Vector3(0, 1.35, 0), Vector3(0.28, 0.24, 0.28), "f4dca0", 0, true); box(root, Vector3(0, 1.5, 0), Vector3(0.4, 0.06, 0.4), "667b70")
		"poem_journal", "star_bookmark", "legacy_bookmark":
			var bookmark: bool = id != "poem_journal"; box(root, Vector3(0, 0.04, 0), Vector3(0.18 if bookmark else 0.55, 0.08, 0.6 if bookmark else 0.75), tone)
			box(root, Vector3(0, 0.086, 0), Vector3(0.14 if bookmark else 0.48, 0.015, 0.53 if bookmark else 0.68), "f3e6cb")
			for i in 5: box(root, Vector3(0, 0.1, -0.21 + i * 0.09), Vector3(0.11 if bookmark else 0.32, 0.008, 0.014), "a29880")
			for angle in [0, PI * 0.5]: box(root, Vector3(0.0, 0.105, -0.08), Vector3(0.06, 0.018, 0.2), "c4aa71").rotation.y = angle + PI * 0.25
		"frost_light":
			for x in [-0.62, 0.62]: box(root, Vector3(x, 0.79, 0), Vector3(0.055, 1.58, 0.055), "697b7d"); box(root, Vector3(x, 0.04, 0), Vector3(0.45, 0.08, 0.6), "8c9b95")
			box(root, Vector3(0, 1.55, 0), Vector3(1.5, 0.07, 0.07), "6c8182")
			for i in 3:
				box(root, Vector3(-0.45 + i * 0.45, 1.4, 0.0), Vector3(0.25, 0.24, 0.28), "7b8594"); box(root, Vector3(-0.45 + i * 0.45, 1.37, 0.15), Vector3(0.18, 0.14, 0.03), ["d4bddd", "c4d9e5", "e8d2a3"][i], 0, true)
		"mini_stage":
			var stage: Dictionary = variant.get("stage_choices", {}); var colors: Array = ["B99362", "9575A4", "769EAA"]
			box(root, Vector3(0, 0.16, 0), Vector3(1.5, 0.32, 1), "a58c6b"); box(root, Vector3(0, 0.4, -0.39), Vector3(1.45, 0.07, 0.12), "e0d0b2")
			for x in [-0.66, 0.66]: box(root, Vector3(x, 0.58, -0.36), Vector3(0.08, 0.8, 0.08), "70696b")
			for i in 8: box(root, Vector3(-0.57 + i * 0.16, 0.63, -0.37), Vector3(0.15, 0.47, 0.045), colors[clampi(int(stage.get("curtain", 0)), 0, 2)] if not stage.is_empty() else "c0b3ca" if i % 2 else "a3b5c4")
			for i in 4: box(root, Vector3(-0.52 + i * 0.35, 0.335, 0.12), Vector3(0.27, 0.025, 0.3), colors[clampi(int(stage.get("lighting", 0)), 0, 2)] if not stage.is_empty() else ["bbccda", "d3bfd6"][i % 2], 0, true)
		"flower_screen", "castle_screen":
			for x in [-0.74, 0.74]: box(root, Vector3(x, 0.88, 0), Vector3(0.09, 1.76, 0.22), "8c7456"); box(root, Vector3(x, 0.06, 0), Vector3(0.25, 0.12, 0.35), "806848")
			for y in [0.22, 1.65]: box(root, Vector3(0, y, 0), Vector3(1.5, 0.07, 0.08), "987c57")
			box(root, Vector3(0, 0.94, 0), Vector3(1.32, 1.3, 0.035), "dddbc2")
			for i in 5: box(root, Vector3(-0.53 + i * 0.265, 0.94, 0.04), Vector3(0.025, 1.3, 0.025), "a08e6e")
			if id == "flower_screen":
				for i in 7:
					var p:= Vector3(sin(i * 2.399) * 0.45, 0.43 + i * 0.14, 0.065); leaf(root, p, "9caf87", i * 0.6); box(root, p + Vector3(0.1, 0.05, 0.025), Vector3(0.12, 0.12, 0.05), ["dfb2bf", "d5bd79", "d6d8c2"][i % 3], PI * 0.25)
		"flower_token":
			box(root, Vector3(0, 0.45, 0), Vector3(0.035, 0.55, 0.025), "c4ad80"); box(root, Vector3(0, 0.31, 0), Vector3(0.36, 0.36, 0.05), "c8b39a", PI * 0.25)
			for i in 5:
				var a: float = i * TAU / 5; box(root, Vector3(sin(a) * 0.1, 0.31 + cos(a) * 0.1, 0.045), Vector3(0.12, 0.12, 0.035), "e5bfcb", a)
			for x in [-0.08, 0.08]: box(root, Vector3(x, 0.09, 0.02), Vector3(0.045, 0.18, 0.025), "bba5c0", x)
		"photo_print", "travel_frame", "legacy_photo", "forest_print", "glass_tile":
			var s:= Vector2(0.55, 0.7) if id in ["photo_print", "legacy_photo"] else Vector2(0.8, 0.95) if id == "travel_frame" else Vector2(0.65, 0.85)
			box(root, Vector3(0, s.y * 0.5, 0), Vector3(s.x, s.y, 0.04), "b99c76" if id == "travel_frame" else "e9dfc7")
			if id == "forest_print":
				for i in 5: leaf(root, Vector3(sin(i * 2) * 0.18, 0.18 + i * 0.12, 0.04), ["718d6c", "9aa47c", "607c70"][i % 3], sin(i) * 0.6)
			elif id == "glass_tile":
				for i in 9: box(root, Vector3(-0.2 + i % 3 * 0.2, 0.2 + (i / 3) * 0.2, 0.04), Vector3(0.18, 0.18, 0.035), ["82c8c3", "b0d7cf", "9cbacb", "d7b8be"][i % 4], i * 0.05)
			else: photo(root, Vector3(0, s.y * 0.51, 0.028), s * Vector2(0.85, 0.84), variant)
		"coral_lamp":
			cylinder(root, Vector3(0, 0.07, 0), 0.27, 0.14, "a9916c")
			for i in 5:
				var p:= Vector3(sin(i * 2.4) * 0.16, 0.37 + i % 2 * 0.13, cos(i * 2.4) * 0.13); box(root, p, Vector3(0.12, 0.5, 0.12), ["98d6cd", "b8cddc", "d9b6c2"][i % 3], sin(i) * 0.35, true)
			cylinder(root, Vector3(0, 0.24, 0), 0.14, 0.18, "f2d5a5")
		"drift_chime", "legacy_windchime", "legacy_house_chime":
			box(root, Vector3(0, 0.95, 0), Vector3(0.8, 0.1, 0.15), "a28a65", 0.06)
			for i in 5:
				var y: float = 0.55 - absf(i - 2) * 0.06; box(root, Vector3(-0.32 + i * 0.16, (y + 0.92) * 0.5, 0), Vector3(0.012, 0.92 - y, 0.012), "bda57c"); cylinder(root, Vector3(-0.32 + i * 0.16, y, 0), 0.07, 0.22, "eadbc2")
		"tidal_pack", "leaf_pack", "woodbuckle_pack", "starter_basic_pack":
			var pack_tone: String = {"tidal_pack": "8fb5b7", "leaf_pack": "a2b18b", "woodbuckle_pack": "b49b7c", "starter_basic_pack": "d3c6a3"} [id]
			box(root, Vector3(0, 0.33, 0), Vector3(0.48, 0.6, 0.24), pack_tone); box(root, Vector3(0, 0.52, 0.14), Vector3(0.5, 0.18, 0.035), "e8ddbc"); box(root, Vector3(0, 0.24, 0.15), Vector3(0.34, 0.2, 0.06), pack_tone)
			for x in [-0.16, 0.16]: box(root, Vector3(x, 0.34, -0.16), Vector3(0.055, 0.52, 0.05), "887b5f"); box(root, Vector3(x, 0.46, 0.175), Vector3(0.055, 0.12, 0.03), "9e8058")
			if id == "leaf_pack":
				for i in 3: leaf(root, Vector3(-0.11 + i * 0.11, 0.27, 0.19), "627e5e", i * 0.4 - 0.4)
			elif id == "tidal_pack":
				for i in 3: box(root, Vector3(0, 0.18 + i * 0.06, 0.19), Vector3(0.28, 0.018, 0.018), "dbe9dc", sin(i) * 0.1)
			match str(variant.get("pattern_style", "")):
				"海湾波纹":
					for i in 5: box(root, Vector3(-0.12 + i * 0.06, 0.36 + sin(i * 1.4) * 0.018, 0.19), Vector3(0.075, 0.018, 0.018), "e6ead0", sin(i * 1.4) * 0.25)
				"林间叶脉":
					for i in 3: leaf(root, Vector3(-0.09 + i * 0.09, 0.35, 0.19), "627e5e", i * 0.4 - 0.4)
				"城郭窗纹":
					for i in 3: box(root, Vector3(-0.09 + i * 0.09, 0.34, 0.19), Vector3(0.018, 0.15, 0.018), "896f50"); box(root, Vector3(0, 0.28 + i * 0.06, 0.19), Vector3(0.22, 0.018, 0.018), "896f50")
		"woodgrain_lamp", "paper_lamp", "legacy_lamp":
			box(root, Vector3(0, 0.06, 0), Vector3(0.6, 0.12, 0.5), "a48a65"); box(root, Vector3(0, 0.43, 0), Vector3(0.42, 0.6, 0.34), "efdeb6", 0, true)
			for x in [-0.23, 0.23]:
				for z in [-0.18, 0.18]: box(root, Vector3(x, 0.43, z), Vector3(0.045, 0.65, 0.045), "8d7558")
			box(root, Vector3(0, 0.77, 0), Vector3(0.57, 0.07, 0.45), "967e5c")
			if id == "woodgrain_lamp":
				for i in 4: box(root, Vector3(-0.14 + i * 0.095, 0.44, 0.19), Vector3(0.02, 0.53, 0.018), "ab9474", sin(i) * 0.04)
		"castle_table":
			box(root, Vector3(0, 0.6, 0), Vector3(1.6, 0.1, 1.0), "a98d67")
			for x in [-0.62, 0.62]:
				for z in [-0.34, 0.34]: box(root, Vector3(x, 0.29, z), Vector3(0.1, 0.58, 0.1), "816949")
			for x in [-0.62, 0.62]: box(root, Vector3(x, 0.18, 0), Vector3(0.08, 0.06, 0.75), "907451")
		"castle_cushion":
			box(root, Vector3(0, 0.075, 0), Vector3(0.75, 0.15, 0.75), tone); box(root, Vector3(0, 0.16, 0), Vector3(0.68, 0.035, 0.68), "d7cbb4"); box(root, Vector3(0, 0.18, 0), Vector3(0.055, 0.02, 0.055), tone)
		"flower_stand":
			for x in [-0.51, 0.51]: box(root, Vector3(x, 0.68, 0), Vector3(0.08, 1.36, 0.5), "a38b62")
			for i in 3:
				box(root, Vector3(0, 0.18 + i * 0.5, 0), Vector3(1.15, 0.07, 0.6), "aa946e")
				for j in 2:
					cylinder(root, Vector3(-0.28 + j * 0.56, 0.32 + i * 0.5, 0), 0.12, 0.22, "ba9b7c"); leaf(root, Vector3(-0.28 + j * 0.56, 0.5 + i * 0.5, 0), "8aa079", j * 0.3)
		"water_garden":
			box(root, Vector3(0, 0.07, 0), Vector3(1.2, 0.14, 0.9), "c4bca3")
			for i in 3:
				box(root, Vector3(-0.38 + i * 0.38, 0.18 + i * 0.14, 0), Vector3(0.34, 0.24 + i * 0.28, 0.72), "ded9c2"); box(root, Vector3(-0.38 + i * 0.38, 0.31 + i * 0.28, 0.0), Vector3(0.28, 0.018, 0.64), "94cac5", 0, true)
		"bay_model":
			box(root, Vector3(0, 0.07, 0), Vector3(1.4, 0.14, 1), "a9cfc7"); box(root, Vector3(0, 0.16, -0.18), Vector3(1.34, 0.1, 0.55), "e3d9b9")
			var pattern: Array = variant.get("pattern", [])
			if pattern.size() == 9:
				for i in 9:
					var p:= Vector3(-0.45 + i % 3 * 0.45, 0.17, -0.3 + (i / 3) * 0.3); var part: int = int(pattern[i]); box(root, p, Vector3(0.42, 0.06, 0.27), ["95c8c3", "e9dfbf", "99af8c", "e8dec4", "c9d4b1"][posmod(part, 5)])
					if part == 3: box(root, p + Vector3.UP * 0.18, Vector3(0.23, 0.32, 0.19), "f1e8d3"); box(root, p + Vector3.UP * 0.37, Vector3(0.25, 0.05, 0.22), "8dafb1")
					elif part == 2: box(root, p + Vector3.UP * 0.1, Vector3(0.3, 0.2, 0.21), "98ab8c")
					elif part == 4: box(root, p + Vector3.UP * 0.2, Vector3(0.045, 0.4, 0.045), "9c8562"); box(root, p + Vector3.UP * 0.42, Vector3(0.3, 0.08, 0.24), "86a17a")
			else:
				for i in 5:
					var p:= Vector3(-0.5 + i * 0.25, 0.3 + i % 2 * 0.12, -0.28); box(root, p, Vector3(0.2, 0.25 + i % 2 * 0.24, 0.23), "eee5cf"); box(root, p + Vector3(0, 0.16 + i % 2 * 0.12, 0), Vector3(0.21, 0.07, 0.25), "91b3b6")
		"sail_flag":
			cylinder(root, Vector3(0, 0.06, 0), 0.17, 0.12, "b29b77"); cylinder(root, Vector3(0, 0.55, 0), 0.027, 1.1, "8b7759")
			for i in 6: box(root, Vector3(0.05 + i * 0.055, 0.93 - i * 0.055, 0), Vector3(0.13, 0.12, 0.028), tone)
			box(root, Vector3(0.12, 0.48, 0), Vector3(0.4, 0.04, 0.04), "b0a07d")
		"legacy_bouquet":
			var palette: Array = variant.get("colors", ["e5bac7", "e4c576", "a9c4dc", "b5a2d6", "f3ecdc"])
			if palette.is_empty(): palette = ["e5bac7"]
			for i in 7:
				box(root, Vector3(sin(i * 2.4) * 0.12, 0.21, cos(i * 2.4) * 0.12), Vector3(0.018, 0.42, 0.018), "7a916e")
				var color = palette[i % palette.size()]; var color_word: String = ["f4b8c4", "f2c14e", "6ba4d6", "9b7ede", "faf6f0"][posmod(int(color), 5)] if color is int or color is float else str(color)
				box(root, Vector3(sin(i * 2.4) * 0.17, 0.48 + i % 2 * 0.05, cos(i * 2.4) * 0.17), Vector3(0.18, 0.18, 0.18), color_word, PI * 0.25)
			box(root, Vector3(0, 0.16, 0), Vector3(0.27, 0.27, 0.27), "d6c19c")
		"legacy_pottery":
			var shape: int = int(variant.get("shape", 0)); var glaze: int = int(variant.get("glaze", 0)); cylinder(root, Vector3(0, 0.12, 0), 0.17, 0.24, ["8cbdb7", "d9afbd", "738ba8"][posmod(glaze, 3)]); cylinder(root, Vector3(0, 0.32 if shape == 0 else 0.2, 0), 0.12 if shape == 0 else 0.24, 0.24 if shape == 0 else 0.12, ["8cbdb7", "d9afbd", "738ba8"][posmod(glaze, 3)])
		"legacy_conchbox":
			box(root, Vector3(0, 0.08, 0), Vector3(0.55, 0.16, 0.45), "b39c77")
			for i in 5: cylinder(root, Vector3(-0.15 + i * 0.065, 0.25 - i * 0.015, 0), 0.16 - i * 0.02, 0.18, "e5d2b3")
		"legacy_bread", "legacy_harvest":
			box(root, Vector3(0, 0.1, 0), Vector3(0.7, 0.2, 0.5), "b29a72")
			for i in 5: cylinder(root, Vector3(-0.24 + i % 3 * 0.22, 0.26 + i / 3 * 0.12, 0), 0.12, 0.16, "dcb172" if id == "legacy_bread" else "c7a27a")
		"legacy_wax": cylinder(root, Vector3(0, 0.08, 0), 0.23, 0.16, "ead8bb"); leaf(root, Vector3(0, 0.18, 0), "baa0b5", 0.4)
		"legacy_fruit", "legacy_drink": cylinder(root, Vector3(0, 0.15, 0), 0.13, 0.3, "e9dec4"); cylinder(root, Vector3(0, 0.31, 0), 0.115, 0.012, "c8ad7a")
		_:
			box(root, Vector3(0, 0.15, 0), Vector3(0.32, 0.3, 0.28), "b4a184")
	if variant.has("tone") and not id.begins_with("legacy_"): apply_palette(root, int(variant.tone))
	return root

func apply_palette(root: Node3D, index: int):
	var palette: Color = [Color("93b9b4"), Color("c79daf"), Color("d7be86")][posmod(index, 3)]
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var source: Material = node.material_override

		if not source is StandardMaterial3D or source.albedo_texture != null: continue
		var key: String = "palette:" + source.albedo_color.to_html() + ":" + str(index) + ":" + str(source.emission_enabled)
		if not materials.has(key):
			var copy: StandardMaterial3D = source.duplicate(); copy.albedo_color = source.albedo_color.lerp(palette, 0.36)
			if copy.emission_enabled: copy.emission = source.emission.lerp(palette, 0.22)
			materials[key] = copy
		node.material_override = materials[key]
