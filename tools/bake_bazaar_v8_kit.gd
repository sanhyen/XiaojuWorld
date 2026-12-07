extends SceneTree
## Offline Godot 4.7.2 V8 Bazaar Asset Kit Baker:
## 1) Extracts all 88 existing meshes from the 3 GLB sources (zero regressions).
## 2) Rescales miniature V5/V7 architectural doors, pillars, corridors, qilou arches & 18 trade totems
##    to eliminate the "miniature dollhouse" scale gap relative to the 1.83m player & 3rd-person camera.
## 3) Builds missing meshes (prop_cargo_crates, prop_ember_brazier, prop_lantern_warm) and new V8
##    interior furniture / shopfront / NPC held-prop meshes directly as mobile-safe inline ArrayMeshes.
## 4) Saves compressed to res://data/renewal/bazaar_asset_kit_v5.res (excluded GLBs stay stripped in build_pck.gd).

const GLB_SOURCES: Array[String] = [
	"res://assets/bazaar/bazaar_arch_kit_v2.glb",
	"res://assets/bazaar/bazaar_props_kit_v2.glb",
	"res://assets/bazaar/bazaar_v7_kit.glb",
]
const OUT_RES := "res://data/renewal/bazaar_asset_kit_v5.res"

const MeshLibBase = preload("res://scripts/renewal/mesh_lib.gd")

var _mat_cache: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _make_mat(name_id: String, tex_rel: String, tint: Color, rough: float = 0.85, emit_col: Color = Color(0, 0, 0, 0), emit_e: float = 0.0) -> StandardMaterial3D:
	if _mat_cache.has(name_id):
		return _mat_cache[name_id] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.resource_name = name_id
	m.albedo_color = tint
	m.metallic = 0.0
	m.roughness = maxf(0.78, rough)
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not tex_rel.is_empty():
		var full_p := "res://assets/" + tex_rel
		if FileAccess.file_exists(full_p):
			var img := Image.load_from_file(ProjectSettings.globalize_path(full_p))
			if img != null and not img.is_empty():
				if img.get_width() > 256 or img.get_height() > 256:
					img.resize(mini(256, img.get_width()), mini(256, img.get_height()), Image.INTERPOLATE_BILINEAR)
				img.generate_mipmaps()
				var tex := ImageTexture.create_from_image(img)
				tex.take_over_path("")
				m.albedo_texture = tex
	if emit_col.a > 0.01:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = emit_e
	m.take_over_path("")
	_mat_cache[name_id] = m
	return m


func _palette() -> Dictionary:
	return {
		"wood_dark": _make_mat("V8_WoodDark", "bazaar/textures/wood_darkbrown.png", Color("#765642"), 0.85),
		"wood_warm": _make_mat("V8_WoodWarm", "bazaar/textures/wood_weathered.png", Color("#a27a52"), 0.84),
		"wood_cloud": _make_mat("V8_WoodCloud", "bazaar/textures/wood_cloud_carving.png", Color("#9a6e48"), 0.84),
		"lacquer": _make_mat("V8_LacquerRed", "bazaar/textures/lacquer_vermilion.png", Color("#a83b2c"), 0.82),
		"bamboo": _make_mat("V8_Bamboo", "bazaar/textures/bamboo_weave.png", Color("#bfa874"), 0.86),
		"bamboo_green": _make_mat("V8_BambooGreen", "bazaar/textures/bamboo_weave.png", Color("#588668"), 0.86),
		"bronze": _make_mat("V8_Bronze", "bazaar/textures/bronze_patina.png", Color("#c9a255"), 0.80),
		"iron": _make_mat("V8_Iron", "", Color("#323438"), 0.84),
		"stone": _make_mat("V8_Stone", "bazaar/textures/stone_tide_base.png", Color("#8a8f8d"), 0.88),
		"celadon": _make_mat("V8_Celadon", "yuushya/textures/tile_verdigris.png", Color("#79b8a8"), 0.78),
		"crate": _make_mat("V8_Crate", "yuushya/textures/crate.png", Color("#b8956a"), 0.86),
		"cloth_red": _make_mat("V8_ClothRed", "bazaar/textures/cloth_crimson.png", Color("#b84032"), 0.88),
		"cloth_blue": _make_mat("V8_ClothBlue", "bazaar/textures/cloth_indigo.png", Color("#3b5a7c"), 0.88),
		"cloth_gold": _make_mat("V8_ClothGold", "bazaar/textures/cloth_ochre.png", Color("#dfb256"), 0.88),
		"cloth_ivory": _make_mat("V8_ClothIvory", "bazaar/textures/cloth_ivory.png", Color("#ece3ce"), 0.88),
		"mural": _make_mat("V8_Mural", "bazaar/textures/mural_caihui.png", Color("#d8d0bc"), 0.84),
		"lantern": _make_mat("V8_PaperLantern", "bazaar/textures/paper_lantern.png", Color("#f6e4bc"), 0.84, Color("#ffb852"), 0.0),
		"lantern_red": _make_mat("V8_PaperLanternRed", "bazaar/textures/paper_lantern.png", Color("#d64432"), 0.84, Color("#f04828"), 0.0),
		"ember": _make_mat("V8_EmberGlow", "", Color("#ff7628"), 0.80, Color("#ff6a1c"), 0.65),
	}


func _sanitize_mesh(m: Mesh) -> void:
	var sc := m.get_surface_count()
	for i in range(sc):
		var mat := m.surface_get_material(i)
		if not (mat is StandardMaterial3D):
			continue
		var sm := mat as StandardMaterial3D
		sm.metallic = 0.0
		sm.roughness = maxf(sm.roughness, 0.78)
		sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mname := str(sm.resource_name)
		if mname.find("PaperLanternRed") >= 0 or mname.find("PaperLantern") >= 0 or mname.find("PaperWindow") >= 0:
			sm.emission_enabled = true
			sm.emission_energy_multiplier = 0.0
		elif mname.find("EmberGlow") >= 0:
			sm.emission_enabled = true
			sm.emission_energy_multiplier = 0.55


func _rescale_mesh(src: Mesh, scl: Vector3) -> ArrayMesh:
	var out := ArrayMesh.new()
	var inv_scl := Vector3(1.0 / maxf(0.001, scl.x), 1.0 / maxf(0.001, scl.y), 1.0 / maxf(0.001, scl.z))
	for si in range(src.get_surface_count()):
		var arrays: Array = src.surface_get_arrays(si)
		var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		for i in range(verts.size()):
			var v := verts[i]
			verts[i] = Vector3(v.x * scl.x, v.y * scl.y, v.z * scl.z)
		arrays[Mesh.ARRAY_VERTEX] = verts
		if arrays[Mesh.ARRAY_NORMAL] != null:
			var norms: PackedVector3Array = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
			for i in range(norms.size()):
				var n := norms[i]
				norms[i] = Vector3(n.x * inv_scl.x, n.y * inv_scl.y, n.z * inv_scl.z).normalized()
			arrays[Mesh.ARRAY_NORMAL] = norms
		out.add_surface_from_arrays(src.surface_get_primitive_type(si), arrays)
		var mat := src.surface_get_material(si)
		if mat != null:
			out.surface_set_material(si, mat)
	out.take_over_path("")
	return out


func _build_mesh_from_mb(mb: MeshLibBase, pal: Dictionary) -> ArrayMesh:
	var am := mb.build(pal)
	if am != null:
		am.take_over_path("")
		_sanitize_mesh(am)
	return am


func _b(mb: MeshLibBase, mat_key: String, pos: Vector3, sz: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	mb.begin(mat_key)
	var b := Basis.from_euler(rot)
	mb.box(Transform3D(b, pos), sz, 1.0)


func _c(mb: MeshLibBase, mat_key: String, a: Vector3, b: Vector3, r: float, segs: int = 10) -> void:
	mb.begin(mat_key)
	mb.cylinder(a, b, r, segs, true)


func _add_v8_custom_meshes(meshes: Dictionary) -> void:
	var pal := _palette()

	# 1) Missing prop_lantern_warm -> duplicate of prop_lantern_round (daytime emission=0)
	if meshes.has("prop_lantern_round"):
		var dup_m := (meshes["prop_lantern_round"] as Mesh).duplicate(true) as Mesh
		_sanitize_mesh(dup_m)
		dup_m.take_over_path("")
		meshes["prop_lantern_warm"] = dup_m

	# 2) Missing prop_cargo_crates (shipping crates + rope + oilcloth tarp)
	var mb := MeshLibBase.new()
	_b(mb, "crate", Vector3(-0.52, 0.44, 0.0), Vector3(0.95, 0.88, 0.90))
	_b(mb, "crate", Vector3(0.52, 0.40, 0.10), Vector3(0.88, 0.80, 0.86), Vector3(0, 0.14, 0))
	_b(mb, "crate", Vector3(-0.08, 1.18, -0.05), Vector3(0.86, 0.68, 0.78), Vector3(0, -0.18, 0))
	_b(mb, "wood_dark", Vector3(-0.52, 0.89, 0.0), Vector3(0.98, 0.05, 0.10))
	_b(mb, "cloth_blue", Vector3(0.45, 0.84, 0.12), Vector3(0.96, 0.08, 0.90), Vector3(0.05, 0.14, -0.06))
	_c(mb, "bronze", Vector3(0.85, 0.0, -0.35), Vector3(0.85, 0.68, -0.35), 0.24, 10)
	meshes["prop_cargo_crates"] = _build_mesh_from_mb(mb, pal)

	# 3) Missing prop_ember_brazier (bronze tripod iron-flower furnace)
	mb = MeshLibBase.new()
	for i in range(3):
		var a := float(i) * TAU / 3.0
		_c(mb, "iron", Vector3(cos(a) * 0.56, 0.0, sin(a) * 0.56), Vector3(cos(a) * 0.36, 0.88, sin(a) * 0.36), 0.075, 8)
	_c(mb, "bronze", Vector3(0, 0.72, 0), Vector3(0, 1.24, 0), 0.58, 14)
	_c(mb, "iron", Vector3(0, 1.18, 0), Vector3(0, 1.32, 0), 0.64, 14)
	_c(mb, "ember", Vector3(0, 1.22, 0), Vector3(0, 1.38, 0), 0.46, 12)
	meshes["prop_ember_brazier"] = _build_mesh_from_mb(mb, pal)

	# 4) arch_stair_newel_post (carved wooden lotus-cap stair newel)
	mb = MeshLibBase.new()
	_b(mb, "stone", Vector3(0, 0.07, 0), Vector3(0.28, 0.14, 0.28))
	_b(mb, "wood_dark", Vector3(0, 0.58, 0), Vector3(0.18, 0.90, 0.18))
	_b(mb, "wood_cloud", Vector3(0, 1.06, 0), Vector3(0.24, 0.10, 0.24))
	_c(mb, "bronze", Vector3(0, 1.11, 0), Vector3(0, 1.24, 0), 0.085, 8)
	meshes["arch_stair_newel_post"] = _build_mesh_from_mb(mb, pal)

	# 5) prop_screen_carved (3-panel folding carved ink-painting screen)
	mb = MeshLibBase.new()
	for idx in range(-1, 2):
		var px := float(idx) * 0.88
		var yaw := float(idx) * -0.24
		var p := Vector3(px, 1.18, absf(float(idx)) * 0.14)
		_b(mb, "wood_dark", p, Vector3(0.86, 2.30, 0.08), Vector3(0, yaw, 0))
		_b(mb, "cloth_ivory", p + Vector3(0, 0.12, 0.015), Vector3(0.72, 1.56, 0.09), Vector3(0, yaw, 0))
		_b(mb, "mural", p + Vector3(0, 0.12, 0.02), Vector3(0.64, 1.32, 0.095), Vector3(0, yaw, 0))
		_b(mb, "wood_cloud", p + Vector3(0, -0.88, 0.01), Vector3(0.74, 0.36, 0.095), Vector3(0, yaw, 0))
	meshes["prop_screen_carved"] = _build_mesh_from_mb(mb, pal)

	# 6) prop_bookshelf_tall (Song mahogany tall bookcase with scrolls & volumes)
	mb = MeshLibBase.new()
	_b(mb, "wood_dark", Vector3(0, 1.32, -0.24), Vector3(2.36, 2.64, 0.08))
	for sx in [-1.14, 0.0, 1.14]:
		_b(mb, "wood_dark", Vector3(sx, 1.32, 0.0), Vector3(0.10, 2.64, 0.56))
	for sy in [0.12, 0.72, 1.32, 1.92, 2.58]:
		_b(mb, "wood_warm", Vector3(0, sy, 0.0), Vector3(2.36, 0.08, 0.56))
	for row_y in [0.92, 1.52, 2.12]:
		for bx in [-0.88, -0.58, -0.28, 0.28, 0.58, 0.88]:
			var mk := "cloth_blue" if int(round((bx + row_y) * 10.0)) % 2 == 0 else "cloth_ivory"
			_b(mb, mk, Vector3(bx, row_y, 0.04), Vector3(0.22, 0.34, 0.34))
			_b(mb, "cloth_gold", Vector3(bx, row_y + 0.18, 0.04), Vector3(0.20, 0.04, 0.32))
	meshes["prop_bookshelf_tall"] = _build_mesh_from_mb(mb, pal)

	# 7) prop_medicine_cabinet (百子药柜 with bronze pulls & top porcelain jars)
	mb = MeshLibBase.new()
	_b(mb, "wood_dark", Vector3(0, 1.24, -0.04), Vector3(2.80, 2.48, 0.58))
	_b(mb, "wood_cloud", Vector3(0, 2.52, 0.0), Vector3(2.94, 0.14, 0.68))
	for r in range(5):
		for c in range(6):
			var dx := -1.08 + float(c) * 0.432
			var dy := 0.34 + float(r) * 0.44
			_b(mb, "wood_warm", Vector3(dx, dy, 0.27), Vector3(0.36, 0.36, 0.05))
			_b(mb, "bronze", Vector3(dx, dy, 0.305), Vector3(0.08, 0.06, 0.03))
	for jx in [-0.90, -0.30, 0.30, 0.90]:
		_c(mb, "celadon", Vector3(jx, 2.59, 0.0), Vector3(jx, 3.02, 0.0), 0.14, 10)
		_c(mb, "lacquer", Vector3(jx, 3.02, 0.0), Vector3(jx, 3.09, 0.0), 0.11, 10)
	meshes["prop_medicine_cabinet"] = _build_mesh_from_mb(mb, pal)

	# 8) prop_celadon_shelf (博古架 with celadon & bronze artifacts)
	mb = MeshLibBase.new()
	_b(mb, "wood_dark", Vector3(0, 0.08, 0.0), Vector3(2.40, 0.16, 0.52))
	_b(mb, "wood_dark", Vector3(0, 2.48, 0.0), Vector3(2.44, 0.12, 0.54))
	for sx in [-1.14, -0.38, 0.38, 1.14]:
		_b(mb, "wood_dark", Vector3(sx, 1.28, 0.0), Vector3(0.09, 2.40, 0.48))
	for sy in [0.68, 1.28, 1.88]:
		_b(mb, "wood_warm", Vector3(0, sy, 0.0), Vector3(2.36, 0.07, 0.48))
	for px in [-0.76, 0.0, 0.76]:
		_c(mb, "celadon", Vector3(px, 0.72, 0.0), Vector3(px, 1.16, 0.0), 0.14, 10)
		_c(mb, "celadon", Vector3(px, 1.32, 0.0), Vector3(px, 1.72, 0.0), 0.12, 10)
		_c(mb, "bronze" if px == 0.0 else "celadon", Vector3(px, 1.92, 0.0), Vector3(px, 2.34, 0.0), 0.13, 10)
	meshes["prop_celadon_shelf"] = _build_mesh_from_mb(mb, pal)

	# 9) prop_tea_table_set (eight-immortal tea table + celadon teapot + 4 cups)
	mb = MeshLibBase.new()
	_b(mb, "wood_dark", Vector3(0, 0.80, 0), Vector3(1.62, 0.09, 1.18))
	_b(mb, "wood_cloud", Vector3(0, 0.70, 0), Vector3(1.46, 0.12, 1.02))
	for lx in [-0.70, 0.70]:
		for lz in [-0.48, 0.48]:
			_b(mb, "wood_dark", Vector3(lx, 0.38, lz), Vector3(0.11, 0.76, 0.11))
	_c(mb, "celadon", Vector3(0.0, 0.84, 0.0), Vector3(0.0, 1.04, 0.0), 0.12, 10)
	for cx in [-0.34, 0.34]:
		for cz in [-0.24, 0.24]:
			_c(mb, "celadon", Vector3(cx, 0.84, cz), Vector3(cx, 0.94, cz), 0.055, 8)
	meshes["prop_tea_table_set"] = _build_mesh_from_mb(mb, pal)

	# 10) prop_silk_rack_tall (tall brocade silk bolt display rack)
	mb = MeshLibBase.new()
	for sx in [-1.20, 1.20]:
		_b(mb, "wood_dark", Vector3(sx, 1.22, 0.0), Vector3(0.12, 2.44, 0.56))
	_b(mb, "wood_cloud", Vector3(0, 2.42, 0.0), Vector3(2.58, 0.14, 0.32))
	_c(mb, "bamboo", Vector3(-1.24, 2.18, 0.0), Vector3(1.24, 2.18, 0.0), 0.045, 8)
	_c(mb, "bamboo", Vector3(-1.24, 1.20, 0.0), Vector3(1.24, 1.20, 0.0), 0.045, 8)
	var cols := ["cloth_red", "cloth_blue", "cloth_gold", "cloth_ivory"]
	for i in range(4):
		var bx := -0.78 + float(i) * 0.52
		_b(mb, cols[i], Vector3(bx, 1.56, 0.05), Vector3(0.38, 1.28, 0.09))
		_b(mb, cols[(i + 2) % 4], Vector3(bx, 0.64, -0.05), Vector3(0.38, 1.06, 0.09))
	meshes["prop_silk_rack_tall"] = _build_mesh_from_mb(mb, pal)

	# 11) prop_lantern_rack (gallery lantern frame with 3 daytime-matte / nighttime-glow lanterns)
	mb = MeshLibBase.new()
	for sx in [-1.22, 1.22]:
		_b(mb, "lacquer", Vector3(sx, 1.26, 0.0), Vector3(0.12, 2.52, 0.42))
	_b(mb, "lacquer", Vector3(0, 2.48, 0.0), Vector3(2.64, 0.14, 0.30))
	_b(mb, "wood_warm", Vector3(0, 0.44, 0.0), Vector3(2.40, 0.08, 0.48))
	for i in range(3):
		var lx := -0.74 + float(i) * 0.74
		_c(mb, "wood_dark", Vector3(lx, 2.42, 0.0), Vector3(lx, 2.02, 0.0), 0.02, 6)
		_c(mb, "lantern_red" if i == 1 else "lantern", Vector3(lx, 1.52, 0.0), Vector3(lx, 2.02, 0.0), 0.22, 10)
		_c(mb, "bronze", Vector3(lx, 1.46, 0.0), Vector3(lx, 1.54, 0.0), 0.16, 10)
		_c(mb, "bronze", Vector3(lx, 2.00, 0.0), Vector3(lx, 2.08, 0.0), 0.16, 10)
	meshes["prop_lantern_rack"] = _build_mesh_from_mb(mb, pal)

	# 12) prop_shop_open_counter (semi-open storefront wooden service counter + overhead spice/steamer rack)
	mb = MeshLibBase.new()
	_b(mb, "wood_warm", Vector3(0, 0.48, 0.0), Vector3(3.00, 0.96, 0.88))
	_b(mb, "wood_dark", Vector3(0, 0.99, 0.04), Vector3(3.16, 0.09, 0.98))
	for sx in [-1.36, 1.36]:
		_b(mb, "wood_dark", Vector3(sx, 1.62, -0.28), Vector3(0.10, 1.26, 0.10))
	_b(mb, "wood_warm", Vector3(0, 2.22, -0.28), Vector3(2.96, 0.08, 0.44))
	for bx in [-0.90, -0.30, 0.30, 0.90]:
		_c(mb, "bamboo", Vector3(bx, 1.04, 0.05), Vector3(bx, 1.46, 0.05), 0.22, 10)
	meshes["prop_shop_open_counter"] = _build_mesh_from_mb(mb, pal)

	# 13) prop_umbrella_eave_rack (row of colorful open oil-paper umbrellas)
	mb = MeshLibBase.new()
	_b(mb, "bamboo_green", Vector3(0, 1.05, 0.0), Vector3(3.20, 0.10, 0.12))
	var ucols := ["cloth_red", "cloth_gold", "cloth_blue", "cloth_ivory", "cloth_red"]
	for i in range(5):
		var ux := -1.20 + float(i) * 0.60
		var uy := 1.32 + float(i % 2) * 0.32
		_c(mb, "bamboo", Vector3(ux, uy - 0.55, -0.18), Vector3(ux, uy + 0.15, 0.28), 0.025, 6)
		_c(mb, ucols[i], Vector3(ux, uy + 0.02, 0.16), Vector3(ux, uy + 0.24, 0.34), 0.44, 12)
	meshes["prop_umbrella_eave_rack"] = _build_mesh_from_mb(mb, pal)

	# 14) prop_storyteller_desk (Song teahouse storyteller desk with cloth skirt & gavel)
	mb = MeshLibBase.new()
	_b(mb, "wood_dark", Vector3(0, 0.56, 0.0), Vector3(1.72, 1.12, 0.90))
	_b(mb, "cloth_red", Vector3(0, 0.50, 0.46), Vector3(1.62, 0.96, 0.05))
	_b(mb, "cloth_gold", Vector3(0, 0.54, 0.49), Vector3(0.68, 0.48, 0.03))
	_b(mb, "wood_warm", Vector3(0, 1.14, 0.0), Vector3(1.84, 0.08, 0.98))
	_b(mb, "wood_dark", Vector3(-0.32, 1.21, 0.15), Vector3(0.22, 0.07, 0.09)) # 醒木
	_c(mb, "celadon", Vector3(0.36, 1.18, 0.12), Vector3(0.36, 1.34, 0.12), 0.07, 8)
	meshes["prop_storyteller_desk"] = _build_mesh_from_mb(mb, pal)

	# 15) prop_incense_stand (bronze tripod censer on rosewood stand)
	mb = MeshLibBase.new()
	_b(mb, "wood_dark", Vector3(0, 0.46, 0.0), Vector3(0.66, 0.92, 0.66))
	_b(mb, "wood_cloud", Vector3(0, 0.95, 0.0), Vector3(0.76, 0.08, 0.76))
	_c(mb, "bronze", Vector3(0, 0.99, 0.0), Vector3(0, 1.28, 0.0), 0.20, 12)
	_c(mb, "ember", Vector3(0, 1.28, 0.0), Vector3(0, 1.33, 0.0), 0.13, 10)
	meshes["prop_incense_stand"] = _build_mesh_from_mb(mb, pal)

	# 16) prop_watch_drum (Wangchao Tavern 3F Song city watch drum 更鼓)
	mb = MeshLibBase.new()
	for sx in [-0.72, 0.72]:
		_b(mb, "wood_dark", Vector3(sx, 0.98, 0.0), Vector3(0.18, 1.96, 0.26))
		_b(mb, "wood_dark", Vector3(sx, 0.10, 0.0), Vector3(0.24, 0.20, 1.18))
	_b(mb, "wood_cloud", Vector3(0, 1.98, 0.0), Vector3(1.88, 0.18, 0.28))
	_c(mb, "lacquer", Vector3(0, 1.18, -0.34), Vector3(0, 1.18, 0.34), 0.56, 16)
	_c(mb, "cloth_ivory", Vector3(0, 1.18, -0.37), Vector3(0, 1.18, 0.37), 0.48, 16)
	_c(mb, "bronze", Vector3(0, 1.18, -0.35), Vector3(0, 1.18, -0.33), 0.57, 16)
	_c(mb, "bronze", Vector3(0, 1.18, 0.33), Vector3(0, 1.18, 0.35), 0.57, 16)
	meshes["prop_watch_drum"] = _build_mesh_from_mb(mb, pal)

	# 17) Genuine NPC held props (fixes pipa/scroll/tally/ladle/ruler/arrow mismatches!)
	mb = MeshLibBase.new()
	_b(mb, "wood_warm", Vector3(0, 0.0, 0.0), Vector3(0.24, 0.38, 0.08))
	_b(mb, "wood_dark", Vector3(0, 0.32, 0.0), Vector3(0.07, 0.32, 0.05))
	_b(mb, "cloth_gold", Vector3(0, 0.0, 0.045), Vector3(0.05, 0.42, 0.015))
	meshes["prop_npc_pipa"] = _build_mesh_from_mb(mb, pal)

	mb = MeshLibBase.new()
	_b(mb, "wood_dark", Vector3(0, 0.04, 0.0), Vector3(0.14, 0.32, 0.04))
	_b(mb, "bronze", Vector3(0, 0.14, 0.025), Vector3(0.10, 0.10, 0.02))
	_b(mb, "cloth_red", Vector3(0, -0.18, 0.0), Vector3(0.05, 0.16, 0.03))
	meshes["prop_npc_tally"] = _build_mesh_from_mb(mb, pal)

	mb = MeshLibBase.new()
	_c(mb, "cloth_ivory", Vector3(-0.18, 0.0, 0.0), Vector3(0.18, 0.0, 0.0), 0.05, 10)
	_c(mb, "wood_dark", Vector3(-0.22, 0.0, 0.0), Vector3(-0.18, 0.0, 0.0), 0.035, 8)
	_c(mb, "wood_dark", Vector3(0.18, 0.0, 0.0), Vector3(0.22, 0.0, 0.0), 0.035, 8)
	_b(mb, "cloth_blue", Vector3(0.0, 0.0, 0.0), Vector3(0.06, 0.11, 0.11))
	meshes["prop_npc_scroll"] = _build_mesh_from_mb(mb, pal)

	mb = MeshLibBase.new()
	_c(mb, "wood_warm", Vector3(0, -0.10, 0), Vector3(0, 0.42, 0), 0.02, 8)
	_c(mb, "bronze", Vector3(0, 0.42, 0.08), Vector3(0, 0.48, 0.08), 0.09, 10)
	meshes["prop_npc_ladle"] = _build_mesh_from_mb(mb, pal)

	mb = MeshLibBase.new()
	_b(mb, "bronze", Vector3(0, 0.18, 0), Vector3(0.045, 0.46, 0.015))
	_b(mb, "cloth_red", Vector3(0.06, 0.12, 0), Vector3(0.10, 0.24, 0.08))
	meshes["prop_npc_ruler"] = _build_mesh_from_mb(mb, pal)

	mb = MeshLibBase.new()
	_c(mb, "bamboo", Vector3(0, -0.20, 0), Vector3(0, 0.56, 0), 0.014, 6)
	_c(mb, "bronze", Vector3(0, 0.56, 0), Vector3(0, 0.64, 0), 0.025, 6)
	_b(mb, "cloth_red", Vector3(0, -0.16, 0), Vector3(0.08, 0.12, 0.02))
	meshes["prop_npc_arrow"] = _build_mesh_from_mb(mb, pal)


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var meshes: Dictionary = {}
	for glb_path in GLB_SOURCES:
		var bytes := FileAccess.get_file_as_bytes(glb_path)
		if bytes.is_empty():
			push_error("BAKE_V8_KIT missing GLB: " + glb_path)
			quit(2)
			return
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_buffer(bytes, "", state)
		if err != OK:
			push_error("BAKE_V8_KIT parse error=%d path=%s" % [err, glb_path])
			quit(2)
			return
		var root_node: Node3D = doc.generate_scene(state)
		if root_node == null:
			quit(2)
			return
		for node in root_node.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi != null and mi.mesh != null:
				var m: Mesh = mi.mesh.duplicate(true) as Mesh
				_sanitize_mesh(m)
				m.take_over_path("")
				meshes[str(mi.name)] = m
		root_node.free()

	# Rescale miniature legacy V5/V7 architectural elements to match 1.83m player & V8 grand proportions
	var rescale_table := {
		"arch_geshan_door_2m": Vector3(3.20 / 2.02, 3.40 / 2.38, 1.08),
		"arch_pillar_plinth_wood": Vector3(1.36, 4.45 / 3.48, 1.36),
		"arch_pillar_plinth_red": Vector3(1.36, 4.45 / 3.48, 1.36),
		"arch_corridor_2f_cantilever": Vector3(1.22, 3.35 / 2.55, 1.85 / 1.12),
		"arch_v7_qilou_arch": Vector3(5.60 / 3.70, 4.10 / 3.43, 1.15),
		"arch_lattice_win_1bay": Vector3(1.22, 1.24, 1.05),
		"arch_lattice_win_shutters": Vector3(1.22, 1.24, 1.05),
	}
	for ti in range(18):
		rescale_table["totem_%02d" % ti] = Vector3(1.42, 1.34, 1.42)

	var rescaled_cnt := 0
	for k in rescale_table.keys():
		if meshes.has(k):
			meshes[k] = _rescale_mesh(meshes[k] as Mesh, rescale_table[k] as Vector3)
			rescaled_cnt += 1

	_add_v8_custom_meshes(meshes)

	var res := Resource.new()
	res.set_meta("kit_meshes", meshes)
	var serr := ResourceSaver.save(res, OUT_RES, ResourceSaver.FLAG_COMPRESS)
	if serr != OK:
		push_error("BAKE_V8_KIT save error=%d" % serr)
		quit(2)
		return
	var sz := FileAccess.get_file_as_bytes(OUT_RES).size()
	print("BAKE_V8_KIT_OK out=%s meshes=%d rescaled=%d size=%.2fMB ms=%d" % [
		OUT_RES, meshes.size(), rescaled_cnt, sz / 1048576.0, Time.get_ticks_msec() - t0
	])
	quit(0)
