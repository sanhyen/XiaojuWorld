extends Node
## Batch 1 Pilot Restyle: 云岫仙山 (Mountain Cliffs + Classical Buildings + Bridge + Water + Foliage + Lanterns)
## Protects all original .glb/.scn/.gdc/.pck files by using derived runtime assets & ShaderMaterial overrides.

const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const RealmVisualTrim = preload("res://scripts/renewal/rebuild/realm_visual_trim.gd")
const CENTER := Vector3(-770.0, 0.0, 300.0)

var layer: Node
var enabled := true
var _applied := false
var _mats := {}
var _petals_node: MultiMeshInstance3D

func setup(owner_layer: Node) -> void:
	layer = owner_layer
	for a in OS.get_cmdline_user_args():
		if a == "--restyle=0":
			enabled = false

var _island_restyled := false
var _sky_exp_restyled := false

func apply() -> void:
	if not enabled or _applied or layer == null:
		return
	_applied = true
	_init_materials()
	apply_island_and_sky_late()


func apply_island_and_sky_late() -> void:
	if not enabled or layer == null:
		return
	if _mats.is_empty():
		_init_materials()
	if not _island_restyled and layer.get("sky_island") != null:
		_island_restyled = true
		_restyle_island_preview()
		_restyle_celestial_and_court()
		print("PILOT_RESTYLE_APPLIED 云岫仙山 materials=", _mats.size())
	if not _sky_exp_restyled and layer.get("sky_expansion") != null:
		_sky_exp_restyled = true
		_restyle_sky_expansion_nearby()

func _init_materials() -> void:
	_mats["terrain"] = MCTex.make_terrain_mat(true, 1.0)
	_mats["terrain_auto"] = MCTex.make_terrain_mat(false, 1.0)

	# Architectural stone: light stone_bricks paving/stairs, polished_andesite trim, deepslate_bricks retaining walls
	_mats["stone"] = MCTex.make_arch_mat({"tex": "block/stone_bricks.png", "scale": 1.0, "rough": 0.88, "variation": 0.05})
	_mats["stone_light"] = MCTex.make_arch_mat({"tex": "block/polished_andesite.png", "scale": 1.0, "rough": 0.78, "specular": 0.30, "variation": 0.04})
	_mats["stone_dark"] = MCTex.make_arch_mat({"tex": "block/deepslate_bricks.png", "scale": 1.0, "rough": 0.86, "variation": 0.05})

	# Timber columns/beams (with concentric end-cap rings) & plank woodwork
	_mats["wood_pillar"] = MCTex.make_arch_mat({
		"tex": "block/stripped_crimson_stem.png",
		"cap_tex": "block/stripped_crimson_stem_top.png",
		"cap_axis_mode": 0,
		"scale": 1.0,
		"tint": Color(0.92, 0.78, 0.72),
		"rough": 0.80,
		"variation": 0.03
	})
	_mats["wood_dark"] = MCTex.make_arch_mat({
		"tex": "block/stripped_dark_oak_log.png",
		"cap_tex": "block/stripped_dark_oak_log_top.png",
		"cap_axis_mode": 0,
		"scale": 1.0,
		"rough": 0.82,
		"variation": 0.04
	})
	_mats["wood_planks"] = MCTex.make_arch_mat({"tex": "block/spruce_planks.png", "scale": 1.0, "rough": 0.84, "variation": 0.04})
	_mats["wood_deck"] = MCTex.make_arch_mat({"tex": "block/oak_planks.png", "scale": 1.0, "rough": 0.85, "local_space": false, "variation": 0.04})
	_mats["wood_rail"] = MCTex.make_arch_mat({"tex": "block/dark_oak_planks.png", "scale": 1.0, "rough": 0.84, "local_space": false, "variation": 0.03})

	# Plaster walls & shoji windows
	_mats["plaster"] = MCTex.make_arch_mat({
		"tex": "block/white_concrete_powder.png",
		"scale": 1.0,
		"tint": Color(0.99, 0.96, 0.90),
		"rough": 0.92,
		"plaster_damp": true,
		"variation": 0.03
	})
	_mats["paper"] = MCTex.make_arch_mat({
		"tex": "block/ochre_froglight_side.png",
		"scale": 1.4,
		"tint": Color(1.0, 0.94, 0.78),
		"rough": 0.75,
		"emit": 0.25,
		"emit_night": 1.35,
		"emit_col": Color(1.0, 0.78, 0.42),
		"variation": 0.02
	})

	# Classical roof tiles & jade-copper ridges & gold trim
	_mats["tile"] = MCTex.make_arch_mat({
		"tex": "block/deepslate_tiles.png",
		"scale": 1.25,
		"tint": Color(0.86, 0.98, 1.0),
		"rough": 0.70,
		"specular": 0.38,
		"variation": 0.05
	})
	_mats["tile_ridge"] = MCTex.make_arch_mat({
		"tex": "block/oxidized_cut_copper.png",
		"scale": 1.4,
		"tint": Color(0.90, 1.0, 0.96),
		"rough": 0.62,
		"metal": 0.22,
		"variation": 0.04
	})
	_mats["jade_deep"] = MCTex.make_arch_mat({
		"tex": "block/dark_prismarine.png",
		"scale": 1.2,
		"rough": 0.74,
		"variation": 0.04
	})
	_mats["gold"] = MCTex.make_arch_mat({
		"tex": "block/gold_block.png",
		"scale": 1.6,
		"metal": 0.84,
		"rough": 0.24,
		"specular": 0.75,
		"variation": 0.03
	})

	# Animated lanterns (full-tile sea_lantern 5 frames & crisp warm redstone_lamp_on)
	_mats["lantern"] = MCTex.make_arch_mat({
		"tex": "block/redstone_lamp_on.png",
		"scale": 2.4,
		"frames": 1.0,
		"scissor": false,
		"tint": Color(1.0, 0.90, 0.72),
		"emit": 0.70,
		"emit_night": 1.50,
		"emit_col": Color(1.0, 0.74, 0.36),
		"variation": 0.0
	})
	_mats["soul_lantern"] = MCTex.make_arch_mat({
		"tex": "block/sea_lantern.png",
		"scale": 2.4,
		"frames": 5.0,
		"fps": 2.2,
		"scissor": false,
		"tint": Color(0.84, 0.98, 1.0),
		"emit": 0.68,
		"emit_night": 1.50,
		"emit_col": Color(0.42, 0.94, 1.0),
		"variation": 0.0
	})

	# Foliage, Water, Cascade, Clouds
	_mats["spruce_leaves"] = MCTex.make_foliage_mat("block/spruce_leaves.png", Color(0.36, 0.66, 0.28), 0.032)
	_mats["cherry_leaves"] = MCTex.make_foliage_mat("block/cherry_leaves.png", Color(1.0, 1.0, 1.0), 0.040)
	_mats["water_pool"] = MCTex.make_water_mat(Color(0.24, 0.72, 0.78), 0.42, 1.0)
	_mats["cascade"] = MCTex.make_cascade_mat()
	_mats["foam"] = MCTex.make_arch_mat({
		"tex": "block/water_flow.png",
		"scale": 1.2,
		"frames": 32.0,
		"fps": 10.0,
		"tint": Color(0.88, 0.96, 1.0),
		"emit": 0.25,
		"rough": 0.25,
		"variation": 0.0
	})

func _restyle_island_preview() -> void:
	var preview: Node3D = layer.get("sky_island") as Node3D
	if preview == null:
		return

	# 1. Replace S1_FullIslandLandform visual mesh while keeping S1_FullIslandLandform_col intact!
	var s1 := preview.get_node_or_null("S1_FullIslandLandform")
	if s1 is MeshInstance3D:
		var s1_glb := _load_glb("res://assets/renewal/models/s1_landform_terraced.glb")
		if s1_glb != null:
			for mi in s1_glb.find_children("*", "MeshInstance3D", true, false):
				var m3 := mi as MeshInstance3D
				m3.material_override = _mats["terrain"]
				m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s1_glb.name = "S1_Landform_Terraced"
			s1_glb.position = CENTER
			preview.add_child(s1_glb)
			(s1 as MeshInstance3D).visible = false

	# 2. Style SeaBridge / CoastApproach / CoastJoin + add lanterns on bridge posts
	for ch in preview.get_children():
		if ch is MeshInstance3D:
			var nm := str(ch.name)
			if nm.ends_with("Deck") or nm == "GateApron":
				(ch as MeshInstance3D).material_override = _mats["wood_deck"]
			elif nm.ends_with("Rail"):
				(ch as MeshInstance3D).material_override = _mats["wood_rail"]
			elif nm.ends_with("Post"):
				(ch as MeshInstance3D).material_override = _mats["wood_dark"]
			elif nm.ends_with("Pier"):
				(ch as MeshInstance3D).material_override = _mats["stone"]

	_add_seabridge_lanterns(preview)

	# 3. Override AuthoredGateSlice (palace_traversal_20261107.glb) visuals + mount derived cliffs & voxel leaves
	var slice := preview.get_node_or_null("AuthoredGateSlice")
	if slice == null:
		return

	var hide_orig := ["S2_rock", "S2_rock_light", "S2_moss", "S2_soil", "S2_pine", "S2_pine_light", "S2_flower"]
	for nm in hide_orig:
		var n := slice.find_child(nm, true, false)
		if n is Node3D:
			(n as Node3D).visible = false

	var arch_map := {
		"S2_stone": "stone",
		"S2_stone_light": "stone_light",
		"S2_stone_dark": "stone_dark",
		"S2_wood": "wood_pillar",
		"S2_wood_light": "wood_planks",
		"S2_plaster": "plaster",
		"S2_tile": "tile",
		"S2_tile_light": "tile_ridge",
		"S2_gold": "gold",
		"GateInscription": "gold",
		"S2_water": "water_pool",
		"S2_cascade": "cascade",
		"S2_foam": "foam",
	}
	var island_cull := {
		"S2_tile": 1750.0,
		"S2_tile_light": 1750.0,
		"S2_wood": 1350.0,
		"S2_plaster": 1350.0,
		"S2_stone": 1350.0,
		"S2_stone_light": 1350.0,
		"S2_gold": 780.0,
		"S2_wood_light": 680.0,
		"S2_stone_dark": 680.0,
		"GateInscription": 650.0,
		"S2_water": 650.0,
		"S2_cascade": 720.0,
		"S2_foam": 520.0,
	}
	for nm in arch_map.keys():
		var mi := slice.find_child(nm, true, false)
		if mi is MeshInstance3D:
			var g := mi as MeshInstance3D
			g.material_override = _mats[arch_map[nm]]
			if island_cull.has(nm):
				g.visibility_range_end = float(island_cull[nm])
				g.visibility_range_end_margin = 55.0

	# The two western pools continue to use their authored gravel bed.
	_add_pool_pebble_bed(slice)

	var cliffs := _load_glb("res://assets/renewal/models/s2_cliffs_terraced.glb")
	if cliffs != null:
		cliffs.name = "S2_Cliffs_Terraced"
		for mi in cliffs.find_children("*", "MeshInstance3D", true, false):
			var c_mi := mi as MeshInstance3D
			c_mi.material_override = _mats["terrain"]
			c_mi.visibility_range_end = 1950.0
			c_mi.visibility_range_end_margin = 90.0
		slice.add_child(cliffs)

	var foliage := _load_glb("res://assets/renewal/models/s2_foliage_voxel.glb")
	if foliage != null:
		foliage.name = "S2_Foliage_Voxel"
		var sp := foliage.find_child("S2_SpruceLeaves_Voxel", true, false)
		if sp is MeshInstance3D:
			var sp_mi := sp as MeshInstance3D
			sp_mi.material_override = _mats["spruce_leaves"]
			sp_mi.visibility_range_end = 920.0
			sp_mi.visibility_range_end_margin = 60.0
		var ch := foliage.find_child("S2_CherryLeaves_Voxel", true, false)
		if ch is MeshInstance3D:
			var ch_mi := ch as MeshInstance3D
			ch_mi.material_override = _mats["cherry_leaves"]
			ch_mi.visibility_range_end = 920.0
			ch_mi.visibility_range_end_margin = 60.0
		slice.add_child(foliage)
	_trim_island_court_intrusions(slice)


func _trim_island_court_intrusions(slice: Node3D) -> void:
	# The imported mesh's X is cross-island width and negative Z is depth.
	var masonry: Array[Dictionary] = [
		RealmVisualTrim.box(AABB(Vector3(47.475, 47.70, -39.325), Vector3(6.45, 2.30, 6.45))),
		RealmVisualTrim.ellipse(Vector2(34.0, -57.0), Vector2(15.4, 18.4), 47.70, 50.0),
		RealmVisualTrim.box(AABB(Vector3(12.4, 47.70, -16.98), Vector3(14.6, 2.30, 4.87))),
		RealmVisualTrim.box(AABB(Vector3(32.25, 47.70, -43.0), Vector3(3.5, 2.30, 4.35))),
		RealmVisualTrim.box(AABB(Vector3(32.25, 47.70, -76.4), Vector3(3.5, 2.30, 4.60))),
	]
	# A single cherry was rooted in the middle bridge's new approach. Remove its
	# whole stem and crown as a unit so the overhanging canopy keeps no orphaned foliage.
	var tree_clearance := RealmVisualTrim.box(AABB(Vector3(10.82, 48.53, -19.42), Vector3(6.90, 7.01, 7.77)))
	var stair_rise := 16.0 / 28.0
	var stair_foliage := RealmVisualTrim.box(AABB(Vector3(-4.07, 58.9, -76.25), Vector3(8.14, 7.35, 8.25)))
	var foliage_planes: PackedVector4Array = stair_foliage["planes"]
	foliage_planes.append(Vector4(0.0, -1.0, -stair_rise, 48.0 - stair_rise * 48.0 - 0.20))
	stair_foliage["planes"] = foliage_planes
	var planted_surfaces: Array[Dictionary] = masonry.duplicate()
	planted_surfaces.append(stair_foliage)
	var vegetation: Array[Dictionary] = masonry.duplicate()
	vegetation.append(tree_clearance)
	vegetation.append(stair_foliage)
	var trimmed := 0
	var cliff_mi := slice.find_child("S2_Cliffs_Voxel", true, false) as MeshInstance3D
	if cliff_mi != null:
		cliff_mi.visibility_range_end = 1950.0
		cliff_mi.visibility_range_end_margin = 90.0
	trimmed += RealmVisualTrim.apply(cliff_mi, slice, masonry)
	for part_name in ["S2_soil", "S2_moss", "S2_flower", "S2_SpruceLeaves_Voxel"]:
		var part := slice.find_child(part_name, true, false) as MeshInstance3D
		trimmed += RealmVisualTrim.apply(part, slice, planted_surfaces)
	for part_name in ["S2_wood", "S2_CherryLeaves_Voxel"]:
		var part := slice.find_child(part_name, true, false) as MeshInstance3D
		trimmed += RealmVisualTrim.apply(part, slice, vegetation)
	var stone_clearances: Array[Dictionary] = []
	# Clear stone relief that protrudes into the level pool. Keep the full
	# bridge and balustrades at its center and the coping around the rim.
	for plane: Vector4 in [Vector4(1, 0, 0, -32.18), Vector4(-1, 0, 0, 35.82)]:
		var edge := RealmVisualTrim.ellipse(Vector2(34.0, -57.0), Vector2(13.93, 16.93), 48.019, 48.95)
		var planes: PackedVector4Array = edge["planes"]
		planes.append(plane)
		edge["planes"] = planes
		stone_clearances.append(edge)
	# The terrace facade crosses the upper stair before its last tread.
	# Clip the portion above the stair line, keeping the stair and side walls.
	var stair_end := RealmVisualTrim.box(AABB(Vector3(-4.07, 62.35, -76.02), Vector3(8.14, 1.77, 2.16)))
	var stair_planes: PackedVector4Array = stair_end["planes"]
	stair_planes.append(Vector4(0.0, -1.0, -stair_rise, 48.0 - stair_rise * 48.0 + 0.045))
	stair_end["planes"] = stair_planes
	stone_clearances.append(stair_end)
	for part_name in ["S2_stone", "S2_stone_light", "S2_stone_dark"]:
		trimmed += RealmVisualTrim.apply(slice.find_child(part_name, true, false) as MeshInstance3D, slice, stone_clearances)
	var old_bed := slice.find_child("S2_PoolPebbleBed_Mesh", true, false) as MeshInstance3D
	var east_bed: Array[Dictionary] = [RealmVisualTrim.box(AABB(
		Vector3(19.8, 47.50, -74.2), Vector3(28.4, 0.10, 34.4)))]
	var obsolete_bed_triangles := RealmVisualTrim.apply(old_bed, slice, east_bed)
	print("REALM_VISUAL_TRIM affected_triangles=", trimmed, " replaced_east_bed_triangles=", obsolete_bed_triangles)

func _add_pool_pebble_bed(slice: Node3D) -> void:
	# Mount exact polygon-matched gravel/cobble pool bottoms right underneath S2_water basins!
	var bed_glb := _load_glb("res://assets/renewal/models/s2_pool_beds.glb")
	if bed_glb != null:
		bed_glb.name = "S2_PoolPebbleBed"
		var bmat := MCTex.make_arch_mat({
			"tex": "block/gravel.png",
			"scale": 1.0,
			"tint": Color(1.06, 1.08, 1.00),
			"rough": 0.92,
			"variation": 0.08
		})
		for mi in bed_glb.find_children("*", "MeshInstance3D", true, false):
			var b_mi := mi as MeshInstance3D
			b_mi.material_override = bmat
			b_mi.visibility_range_end = 560.0
			b_mi.visibility_range_end_margin = 40.0
			b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slice.add_child(bed_glb)

func _add_seabridge_lanterns(preview: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "SeaBridgeLanterns"
	preview.add_child(holder)
	var w_node: Node = layer.get("world") as Node
	for x in [-565.0, -605.0, -645.0]:
		var y := 3.06
		if w_node != null:
			y = float(w_node.call("height_at", -552.0, 300.0)) + 0.06
		var t := clampf((x - (-552.0)) / (-647.0 - (-552.0)), 0.0, 1.0)
		var deck_y := lerpf(y, 4.0, t)
		for side in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var pbox := BoxMesh.new()
			pbox.size = Vector3(0.24, 2.2, 0.24)
			post.mesh = pbox
			post.position = Vector3(x, deck_y + 1.1, 300.0 + side * 3.85)
			post.material_override = _mats["wood_dark"]
			holder.add_child(post)

			var arm := MeshInstance3D.new()
			var abox := BoxMesh.new()
			abox.size = Vector3(0.16, 0.16, 0.65)
			arm.mesh = abox
			arm.position = Vector3(x, deck_y + 2.15, 300.0 + side * 3.60)
			arm.material_override = _mats["wood_dark"]
			holder.add_child(arm)

			var lamp := MeshInstance3D.new()
			var lbox := BoxMesh.new()
			lbox.size = Vector3(0.38, 0.50, 0.38)
			lamp.mesh = lbox
			lamp.position = Vector3(x, deck_y + 1.82, 300.0 + side * 3.32)
			lamp.material_override = _mats["lantern"]
			holder.add_child(lamp)

func _restyle_celestial_and_court() -> void:
	var preview: Node3D = layer.get("sky_island") as Node3D
	if preview == null:
		return
	var realm := preview.get_node_or_null("CelestialRealm")
	if realm == null:
		return

	# Remap MeshLib surface materials on CelestialRealmArt, CourtArchitecture, PavilionTimber, SevenStars
	var key_to_mat := {
		"stone": _mats["stone"],
		"base": _mats["stone_light"],
		"shadow": _mats["stone_dark"],
		"wood": _mats["wood_dark"],
		"jade": _mats["tile_ridge"],
		"jade_deep": _mats["jade_deep"],
		"gold": _mats["gold"],
		"paper": _mats["paper"],
		"amber": _mats["lantern"],
		"cloud": _mats["soul_lantern"],
		"light": _mats["soul_lantern"],
		"water": _mats["water_pool"],
	}

	var realm_mats = realm.get("_mats")
	var art := realm.get_node_or_null("CelestialRealmArt")
	if art is MeshInstance3D and realm_mats is Dictionary:
		_remap_mesh_surfaces_by_dict(art as MeshInstance3D, realm_mats, key_to_mat)

	var court := realm.get_node_or_null("CloudCourt")
	if court != null:
		var court_mats = court.get("_mats")
		if court_mats is Dictionary:
			for nm in ["CourtArchitecture", "PavilionTimber"]:
				var mi := court.get_node_or_null(nm)
				if mi is MeshInstance3D:
					_remap_mesh_surfaces_by_dict(mi as MeshInstance3D, court_mats, key_to_mat)
		for ch in court.get_children():
			if ch is MeshInstance3D:
				var mi := ch as MeshInstance3D
				var old_m: Material = mi.get_active_material(0)
				var is_cloud := str(mi.name).begins_with("ValleyCloud") or (old_m is ShaderMaterial and (old_m as ShaderMaterial).shader != null and (old_m as ShaderMaterial).shader.resource_path.ends_with("cloud_sea.gdshader"))
				if is_cloud:
					var dens := 0.72
					if old_m is ShaderMaterial:
						var dv: Variant = (old_m as ShaderMaterial).get_shader_parameter("density")
						if dv != null:
							dens = float(dv)
					mi.material_override = MCTex.make_cloud_mat(dens)
		# Style bell chime & star formation cleanly
		var chime := court.get_node_or_null("CloudChime/ChimeTubes")
		if chime is MeshInstance3D:
			(chime as MeshInstance3D).material_override = _mats["gold"]

func _remap_mesh_surfaces_by_dict(mi: MeshInstance3D, src_dict: Dictionary, target_map: Dictionary) -> void:
	if mi.mesh == null:
		return
	for s in range(mi.mesh.get_surface_count()):
		var smat := mi.mesh.surface_get_material(s)
		if smat == null:
			continue
		for k in src_dict.keys():
			if src_dict[k] == smat and target_map.has(k):
				mi.set_surface_override_material(s, target_map[k])
				break

func _restyle_sky_expansion_nearby() -> void:
	# Also ensure visible sky bridge/deck beside pilot panorama isn't flat grey plastic
	var exp: Node3D = layer.get("sky_expansion") as Node3D
	if exp == null:
		return
	var mats_v = exp.get("_mats")
	if mats_v is Dictionary:
		var sky_map := {
			"rock": _mats["terrain_auto"],
			"rock_light": _mats["terrain_auto"],
			"grass": _mats["terrain_auto"],
			"sand": MCTex.make_arch_mat({"tex": "block/sand.png", "scale": 1.0, "local_space": false}),
			"wood": _mats["wood_dark"],
			"jade": _mats["tile_ridge"],
			"pink": _mats["cherry_leaves"],
			"leaf": _mats["spruce_leaves"],
			"gold": _mats["gold"],
			"water": _mats["water_pool"],
		}
		var iart := exp.find_child("SkyIslandArt", true, false)
		if iart != null:
			for mi in iart.find_children("*", "MeshInstance3D", true, false):
				_remap_mesh_surfaces_by_dict(mi as MeshInstance3D, mats_v, sky_map)

	# And texture TraversalSurfaces stone/wood/cloud bridges
	var surf: Node3D = layer.get("surfaces") as Node3D
	if surf != null:
		var smats = surf.get("_mats")
		if smats is Dictionary:
			var surf_map := {
				"stone": _mats["stone"],
				"wood": _mats["wood_deck"],
				"edge": _mats["wood_dark"],
				"jade": _mats["tile_ridge"],
				"gold": _mats["gold"],
				"light": _mats["soul_lantern"],
			}
			for mi in surf.find_children("*", "MeshInstance3D", true, false):
				_remap_mesh_surfaces_by_dict(mi as MeshInstance3D, smats, surf_map)

func _load_glb(res_path: String) -> Node3D:
	var baked_scn := "res://data/renewal/" + res_path.get_file().get_basename() + ".scn"
	if ResourceLoader.exists(baked_scn):
		var packed: PackedScene = null
		if ResourceLoader.load_threaded_get_status(baked_scn) == ResourceLoader.THREAD_LOAD_LOADED:
			packed = ResourceLoader.load_threaded_get(baked_scn) as PackedScene
		else:
			packed = ResourceLoader.load(baked_scn) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				return inst
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(res_path, state)
	if err != OK:
		push_warning("PILOT_RESTYLE failed to load derived GLB: %s err=%d" % [res_path, err])
		return null
	return doc.generate_scene(state)
