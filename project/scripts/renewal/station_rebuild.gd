extends Node3D
## Rebuild Haifeng Station (海风站 B01 + B01_UPPER) in Crystal Belle-Époque style
## 「一克拉星穹汐殿 · Crystal Starlight Opera-Terminal」 with Ju Jingyi (鞠婧祎) motifs,
## seamless forecourt/portico ground continuity matching b01_plaza.json, 2 consolidated
## ArrayMeshes (StationOpaqueMesh + StationGlassMesh), and primitive Layer 1/2 colliders.

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")

const PLAZA_CFG_PATH := "res://data/renewal/b01_plaza.json"
const STATION_CACHE_PATH := "res://data/renewal/station_rebuild_cache_v1.res"
const LAYER_STRUCTURAL := 1
const LAYER_CAMERA_IGNORE := 2

var layer: Node
var _built := false
var _cfg: Dictionary = {}
var _opaque_mi: MeshInstance3D
var _glass_mi: MeshInstance3D
var _structural_body: StaticBody3D
var _decor_body: StaticBody3D
var _rec_struct_cols: Array = []
var _rec_decor_cols: Array = []
var _rec_plaques: Array = []
var _recording := false


func setup(p_layer: Node) -> void:
	layer = p_layer
	name = "StationRebuild"
	add_to_group("station_rebuild")
	set_meta("station_rebuild", true)
	_load_plaza_config()


func _station_cache_key() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([Engine.get_version_info()["hex"]]))
	for path in [get_script().resource_path, PLAZA_CFG_PATH]:
		var fh := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"
		digest.update(fh.to_utf8_buffer())
	return digest.finish().hex_encode().substr(0, 24)


func _try_build_from_cache(mats: Dictionary) -> bool:
	if OS.get_cmdline_user_args().has("--bake-station") or not ResourceLoader.exists(STATION_CACHE_PATH):
		return false
	var res := ResourceLoader.load(STATION_CACHE_PATH)
	if res == null or str(res.get_meta("station_key", "")) != _station_cache_key():
		return false
	var op_surfs: Array = res.get_meta("op_surfs", [])
	var gl_surfs: Array = res.get_meta("gl_surfs", [])
	if op_surfs.is_empty():
		return false
	var opaque_mesh := ArrayMesh.new()
	for s in op_surfs:
		var sd := s as Dictionary
		var arr: Array = sd.get("arrays", [])
		if arr.is_empty():
			continue
		var si := opaque_mesh.get_surface_count()
		opaque_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mk := str(sd.get("key", ""))
		if mats.has(mk):
			opaque_mesh.surface_set_material(si, mats[mk])
	var glass_mesh := ArrayMesh.new()
	for s in gl_surfs:
		var sd := s as Dictionary
		var arr: Array = sd.get("arrays", [])
		if arr.is_empty():
			continue
		var si := glass_mesh.get_surface_count()
		glass_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mk := str(sd.get("key", ""))
		if mats.has(mk):
			glass_mesh.surface_set_material(si, mats[mk])
	for col_pair in [[_structural_body, res.get_meta("struct_cols", [])], [_decor_body, res.get_meta("decor_cols", [])]]:
		var body: StaticBody3D = col_pair[0] as StaticBody3D
		for cd_raw in (col_pair[1] as Array):
			var cd := cd_raw as Dictionary
			if cd.has("convex"):
				_add_convex_col(body, cd["convex"] as PackedVector3Array)
			else:
				_add_box_col(body, cd["pos"] as Vector3, cd["sz"] as Vector3, cd["basis"] as Basis)
	for pl_raw in (res.get_meta("plaques", []) as Array):
		var pd := pl_raw as Dictionary
		_add_label_plaque(str(pd["name"]), pd["pos"] as Vector3, str(pd["text"]), int(pd["px"]), pd["col"] as Color)
	_build_gallery_quads_only()
	_build_accent_lights()
	_attach_station_meshes(opaque_mesh, glass_mesh)
	return true


func _attach_station_meshes(opaque_mesh: ArrayMesh, glass_mesh: ArrayMesh) -> void:
	_opaque_mi = MeshInstance3D.new()
	_opaque_mi.name = "StationOpaqueMesh"
	_opaque_mi.mesh = opaque_mesh
	_opaque_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_opaque_mi.add_to_group("station_rebuild")
	_opaque_mi.set_meta("station_rebuild", true)
	_opaque_mi.set_meta("b3_mi_done", true)
	_opaque_mi.set_meta("b4_done", true)
	add_child(_opaque_mi)

	_glass_mi = MeshInstance3D.new()
	_glass_mi.name = "StationGlassMesh"
	_glass_mi.mesh = glass_mesh
	_glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glass_mi.add_to_group("station_rebuild")
	_glass_mi.set_meta("station_rebuild", true)
	_glass_mi.set_meta("b3_mi_done", true)
	_glass_mi.set_meta("b4_done", true)
	add_child(_glass_mi)


func build() -> void:
	if _built:
		return
	_built = true
	var mats := _create_materials()

	_structural_body = StaticBody3D.new()
	_structural_body.name = "StationBodyStructural"
	_structural_body.collision_layer = LAYER_STRUCTURAL
	_structural_body.collision_mask = 0
	_structural_body.add_to_group("station_rebuild")
	_structural_body.set_meta("station_rebuild", true)
	add_child(_structural_body)

	_decor_body = StaticBody3D.new()
	_decor_body.name = "StationBodyDecorCameraIgnore"
	_decor_body.collision_layer = LAYER_CAMERA_IGNORE
	_decor_body.collision_mask = 0
	_decor_body.add_to_group("station_rebuild")
	_decor_body.set_meta("station_rebuild", true)
	add_child(_decor_body)

	if _try_build_from_cache(mats):
		return

	_recording = OS.get_cmdline_user_args().has("--bake-station")
	_rec_struct_cols.clear()
	_rec_decor_cols.clear()
	_rec_plaques.clear()
	var ml_opaque := MeshLib.new()
	var ml_glass := MeshLib.new()

	_build_ground_and_portico(ml_opaque, ml_glass)
	_build_concourse_hull_and_vault(ml_opaque, ml_glass)
	_build_starlight_compass_and_stage(ml_opaque)
	_build_campanile_tower(ml_opaque, ml_glass)
	_build_east_vehicle_awning(ml_opaque, ml_glass)
	_build_monuments_and_plaques(ml_opaque)
	_build_gallery_displays(ml_opaque)
	_build_accent_lights()

	var opaque_mesh: ArrayMesh = ml_opaque.build(mats)
	var glass_mesh: ArrayMesh = ml_glass.build(mats)
	if _recording:
		var mat_to_key := {}
		for k in mats.keys():
			mat_to_key[mats[k]] = str(k)
		var op_surfs: Array = []
		for si in range(opaque_mesh.get_surface_count()):
			op_surfs.append({"key": str(mat_to_key.get(opaque_mesh.surface_get_material(si), "")), "arrays": opaque_mesh.surface_get_arrays(si)})
		var gl_surfs: Array = []
		for si in range(glass_mesh.get_surface_count()):
			gl_surfs.append({"key": str(mat_to_key.get(glass_mesh.surface_get_material(si), "")), "arrays": glass_mesh.surface_get_arrays(si)})
		var cres := Resource.new()
		cres.set_meta("station_key", _station_cache_key())
		cres.set_meta("op_surfs", op_surfs)
		cres.set_meta("gl_surfs", gl_surfs)
		cres.set_meta("struct_cols", _rec_struct_cols)
		cres.set_meta("decor_cols", _rec_decor_cols)
		cres.set_meta("plaques", _rec_plaques)
		var serr := ResourceSaver.save(cres, STATION_CACHE_PATH, ResourceSaver.FLAG_COMPRESS)
		print("STATION_CACHE_SAVED err=%d op=%d gl=%d sc=%d dc=%d" % [serr, op_surfs.size(), gl_surfs.size(), _rec_struct_cols.size(), _rec_decor_cols.size()])
	_attach_station_meshes(opaque_mesh, glass_mesh)


func _load_plaza_config() -> void:
	_cfg = {
		"y_veranda": 3.7,
		"y_hall": 3.6,
		"y_vehicle_pad": 3.67,
		"y_trench_south": 3.61,
		"portico": {"min_x": 266.8, "max_x": 293.8, "min_z": 241.5, "max_z": 248.8, "y": 3.7},
		"threshold": {"min_x": 276.6, "max_x": 283.4, "min_z": 241.5, "max_z": 243.5, "y_north": 3.6, "y_south": 3.7},
		"spawn_clear": {"center": [289.0, 3.7, 248.0], "radius": 3.5},
		"z01_podium": {"center": [294.5, 3.61, 252.0], "size": [1.4, 1.4]},
		"rd_tour_town": {"stela_pos": [284.0, 3.695, 250.3]},
	}
	if not FileAccess.file_exists(PLAZA_CFG_PATH):
		return
	var raw := FileAccess.get_file_as_string(PLAZA_CFG_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		for k in parsed.keys():
			_cfg[k] = parsed[k]


func _create_materials() -> Dictionary:
	return {
		"quartz_brick": MCTex.get_cached_arch_mat("B01_quartz_brick", {
			"tex": "block/quartz_bricks.png",
			"cap_tex": "block/quartz_block_top.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.99, 0.99, 1.0),
			"rough": 0.76,
			"spec": 0.30,
		}),
		"quartz_pillar": MCTex.get_cached_arch_mat("B01_quartz_pillar", {
			"tex": "block/quartz_pillar_side.png",
			"cap_tex": "block/quartz_pillar_top.png",
			"cap_axis_mode": 0,
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(1.0, 0.995, 0.99),
			"rough": 0.74,
			"spec": 0.32,
		}),
		"calcite": MCTex.get_cached_arch_mat("B01_calcite", {
			"tex": "block/calcite.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.98, 0.985, 1.0),
			"rough": 0.76,
			"spec": 0.26,
		}),
		"sandstone_plinth": MCTex.get_cached_arch_mat("B01_sandstone_plinth", {
			"tex": "block/sandstone.png",
			"cap_tex": "block/sandstone_top.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.97, 0.94, 0.89),
			"rough": 0.78,
			"spec": 0.22,
			"damp_mode": 1.0,
		}),
		"sandstone_cut": MCTex.get_cached_arch_mat("B01_sandstone_cut", {
			"tex": "block/cut_sandstone.png",
			"cap_tex": "block/sandstone_top.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.98, 0.95, 0.90),
			"rough": 0.74,
			"spec": 0.24,
		}),
		"floor_diorite": MCTex.get_cached_arch_mat("B01_floor_diorite", {
			"tex": "block/polished_diorite.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.96, 0.97, 0.99),
			"rough": 0.74,
			"spec": 0.30,
		}),
		"floor_star_blue": MCTex.get_cached_arch_mat("B01_floor_star_blue", {
			"tex": "block/light_blue_terracotta.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.76, 0.90, 1.0),
			"rough": 0.74,
			"spec": 0.30,
		}),
		"floor_star_white": MCTex.get_cached_arch_mat("B01_floor_star_white", {
			"tex": "block/white_terracotta.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.98, 0.96, 0.94),
			"rough": 0.74,
			"spec": 0.28,
		}),
		"floor_wood": MCTex.get_cached_arch_mat("B01_floor_wood", {
			"tex": "block/birch_planks.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.96, 0.92, 0.86),
			"rough": 0.76,
			"spec": 0.24,
		}),
		"gold_trim": MCTex.get_cached_arch_mat("B01_gold_trim", {
			"tex": "block/gold_block.png",
			"scale": 1.2,
			"space_mode": 0.0,
			"tint": Color(1.0, 0.90, 0.62),
			"metal": 0.0,
			"rough": 0.74,
			"spec": 0.36,
		}),
		"copper_trim": MCTex.get_cached_arch_mat("B01_copper_trim", {
			"tex": "block/cut_copper.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.86, 0.68, 0.56),
			"metal": 0.0,
			"rough": 0.76,
			"spec": 0.32,
		}),
		"copper_aged": MCTex.get_cached_arch_mat("B01_copper_aged", {
			"tex": "block/exposed_cut_copper.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.68, 0.82, 0.78),
			"metal": 0.0,
			"rough": 0.78,
			"spec": 0.30,
		}),
		"froglight_warm": MCTex.get_cached_arch_mat("B01_froglight_warm", {
			"tex": "block/ochre_froglight_side.png",
			"cap_tex": "block/ochre_froglight_top.png",
			"scale": 1.2,
			"space_mode": 0.0,
			"tint": Color(1.0, 0.96, 0.84),
			"rough": 0.35,
			"emit": 0.95,
			"emit_night": 1.25,
			"emit_col": Color(1.0, 0.86, 0.54),
		}),
		"froglight_pearl": MCTex.get_cached_arch_mat("B01_froglight_pearl", {
			"tex": "block/pearlescent_froglight_side.png",
			"scale": 1.2,
			"space_mode": 0.0,
			"tint": Color(0.92, 0.97, 1.0),
			"rough": 0.30,
			"emit": 1.05,
			"emit_night": 1.35,
			"emit_col": Color(0.74, 0.90, 1.0),
		}),
		"sea_lantern": MCTex.get_cached_arch_mat("B01_sea_lantern", {
			"tex": "block/sea_lantern.png",
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.84, 0.96, 1.0),
			"rough": 0.25,
			"emit": 1.15,
			"emit_night": 1.55,
			"emit_col": Color(0.68, 0.92, 1.0),
		}),
		"glass_azure": MCTex.get_cached_glass_mat("B01_glass_azure", {
			"tex": "block/light_blue_stained_glass.png",
			"nocull": true,
			"scale": 0.8,
			"space_mode": 0.0,
			"tint": Color(0.72, 0.90, 1.0, 0.34),
			"alpha": 0.34,
			"rough": 0.12,
			"spec": 0.62,
			"emit": 0.14,
			"emit_night": 0.42,
			"emit_col": Color(0.62, 0.86, 1.0),
		}),
		"glass_clear": MCTex.get_cached_glass_mat("B01_glass_clear", {
			"tex": "block/white_stained_glass.png",
			"nocull": true,
			"scale": 0.8,
			"space_mode": 0.0,
			"tint": Color(0.95, 0.98, 1.0, 0.24),
			"alpha": 0.24,
			"rough": 0.10,
			"spec": 0.66,
			"emit": 0.10,
			"emit_night": 0.28,
			"emit_col": Color(0.90, 0.95, 1.0),
		}),
		"glass_ice": MCTex.get_cached_glass_mat("B01_glass_ice", {
			"tex": "block/blue_ice.png",
			"nocull": true,
			"scale": 1.0,
			"space_mode": 0.0,
			"tint": Color(0.64, 0.86, 1.0, 0.44),
			"alpha": 0.44,
			"rough": 0.14,
			"spec": 0.64,
			"emit": 0.28,
			"emit_night": 0.65,
			"emit_col": Color(0.56, 0.86, 1.0),
		}),
	}


func _add_box_col(body: StaticBody3D, pos: Vector3, sz: Vector3, basis_in: Basis = Basis.IDENTITY) -> void:
	if _recording:
		var rec := {"pos": pos, "sz": sz, "basis": basis_in}
		if body == _structural_body:
			_rec_struct_cols.append(rec)
		else:
			_rec_decor_cols.append(rec)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	cs.shape = shape
	cs.position = pos
	cs.transform.basis = basis_in
	body.add_child(cs)


func _add_convex_col(body: StaticBody3D, pts: PackedVector3Array) -> void:
	if body == null or pts.size() < 4:
		return
	if _recording:
		var rec := {"convex": pts}
		if body == _structural_body:
			_rec_struct_cols.append(rec)
		else:
			_rec_decor_cols.append(rec)
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	cs.shape = shape
	body.add_child(cs)


func _add_beam_col(body: StaticBody3D, a: Vector3, b: Vector3, width: float) -> void:
	var dir := b - a
	var length := dir.length()
	if body == null or length < 0.001:
		return
	var y := dir / length
	var x := Vector3.UP.cross(y)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT.cross(y)
	if x.length_squared() < 1e-6:
		x = Vector3.FORWARD.cross(y)
	x = x.normalized()
	var z := x.cross(y).normalized()
	_add_box_col(body, (a + b) * 0.5, Vector3(width, length, width), Basis(x, y, z))


func _add_ramp_collider(body: StaticBody3D, start: Vector3, dir_xz: Vector3, horiz_len: float, rise_y: float, width: float) -> void:
	var d := Vector3(dir_xz.x, 0.0, dir_xz.z).normalized()
	var side := d.cross(Vector3.UP).normalized()
	var diag := sqrt(horiz_len * horiz_len + rise_y * rise_y)
	var fwd_slope := (d * horiz_len + Vector3.UP * rise_y).normalized()
	var up_norm := side.cross(fwd_slope).normalized()
	var z_ax := side.cross(up_norm).normalized()
	var bas := Basis(side, up_norm, z_ax)
	var thick := 0.24
	var mid := start + d * (horiz_len * 0.5) + Vector3.UP * (rise_y * 0.5) - up_norm * (thick * 0.5)
	_add_box_col(body, mid, Vector3(width, thick, diag), bas)


func _box_bounds(ml: MeshLib, min_v: Vector3, max_v: Vector3) -> void:
	var ctr := (min_v + max_v) * 0.5
	var sz := (max_v - min_v).abs()
	ml.box(Transform3D(Basis.IDENTITY, ctr), sz)


func _build_ground_and_portico(ml_op: MeshLib, ml_gl: MeshLib) -> void:
	var y_hall := float(_cfg.get("y_hall", 3.60))
	var y_ver := float(_cfg.get("y_veranda", 3.70))
	var p: Dictionary = _cfg.get("portico", {}) as Dictionary
	var p_min_x := float(p.get("min_x", 266.8))
	var p_max_x := float(p.get("max_x", 293.8))
	var p_min_z := float(p.get("min_z", 241.5))
	var p_max_z := float(p.get("max_z", 248.8))

	# 1. Concourse Slab (1F, top at Y_HALL = 3.600m) + structural floor collider
	ml_op.begin("floor_diorite")
	_box_bounds(ml_op, Vector3(p_min_x, y_hall - 0.34, 227.3), Vector3(p_max_x, y_hall, p_min_z))
	_add_box_col(_structural_body, Vector3((p_min_x + p_max_x) * 0.5, y_hall - 0.17, (227.3 + p_min_z) * 0.5), Vector3(p_max_x - p_min_x, 0.34, p_min_z - 227.3))

	# 2. Portico Veranda Slab (top at Y_VERANDA = 3.700m), stepped away at central 1:20 threshold ramp
	# Wait: keep full south veranda deck flush at y=3.70m except threshold notch z=241.5..243.5 at x=276.6..283.4
	ml_op.begin("sandstone_cut")
	_box_bounds(ml_op, Vector3(p_min_x, y_ver - 0.38, p_min_z), Vector3(276.6, y_ver, p_max_z))
	_box_bounds(ml_op, Vector3(283.4, y_ver - 0.38, p_min_z), Vector3(p_max_x, y_ver, p_max_z))
	_box_bounds(ml_op, Vector3(276.6, y_ver - 0.38, 243.5), Vector3(283.4, y_ver, p_max_z))
	# Veranda outer curb trim (warm sandstone bevel along south/west/east)
	ml_op.begin("sandstone_plinth")
	_box_bounds(ml_op, Vector3(p_min_x, y_ver - 0.38, p_max_z - 0.30), Vector3(p_max_x, y_ver - 0.002, p_max_z))
	_add_box_col(_structural_body, Vector3((p_min_x + 276.6) * 0.5, y_ver - 0.19, (p_min_z + p_max_z) * 0.5), Vector3(276.6 - p_min_x, 0.38, p_max_z - p_min_z))
	_add_box_col(_structural_body, Vector3((283.4 + p_max_x) * 0.5, y_ver - 0.19, (p_min_z + p_max_z) * 0.5), Vector3(p_max_x - 283.4, 0.38, p_max_z - p_min_z))
	_add_box_col(_structural_body, Vector3(280.0, y_ver - 0.19, (243.5 + p_max_z) * 0.5), Vector3(6.8, 0.38, p_max_z - 243.5))

	# 3. Seamless 1:20 Threshold Ramp (x=276.6..283.4, z=241.5 [y=3.60] -> z=243.5 [y=3.70])
	# Also mirror on East Portico Opening (x=284.8..288.6) so spawn lane straight walk in has 1:20 slope!
	for ramp_x in [[276.6, 283.4], [284.8, 288.6]]:
		var rx0 := float(ramp_x[0])
		var rx1 := float(ramp_x[1])
		var w := rx1 - rx0
		var cx := (rx0 + rx1) * 0.5
		ml_op.begin("floor_diorite")
		var d := Vector3(0.0, 0.0, 1.0)
		var side := d.cross(Vector3.UP).normalized()
		var diag := sqrt(2.0 * 2.0 + 0.10 * 0.10)
		var fwd := (d * 2.0 + Vector3.UP * 0.10).normalized()
		var up_n := side.cross(fwd).normalized()
		var bas := Basis(side, up_n, side.cross(up_n).normalized())
		var top_mid := Vector3(cx, 3.65, 242.5)
		ml_op.box(Transform3D(bas, top_mid - up_n * 0.12), Vector3(w, 0.24, diag))
		_add_ramp_collider(_structural_body, Vector3(cx, y_hall, 241.5), d, 2.0, y_ver - y_hall, w)

	# 4. Grand South Colonnade Piers along z = 245.6 (100% outside spawn radius 3.5m @ (289.0, 248.0) and x=288.3 lane!)
	var pier_xs := [268.0, 273.5, 276.8, 283.2, 293.0]
	for px in pier_xs:
		_add_fluted_pier(ml_op, Vector3(px, y_ver, 245.6), 4.25, 0.84, true)
	# 5. Twin Champagne-Gold Portico Architraves + Arch Spans (y=7.95..9.1m)
	ml_op.begin("quartz_brick")
	_box_bounds(ml_op, Vector3(267.2, 7.95, 245.10), Vector3(293.6, 8.70, 246.12))
	ml_op.begin("gold_trim")
	_box_bounds(ml_op, Vector3(267.1, 7.82, 245.05), Vector3(293.7, 7.96, 246.18))
	_box_bounds(ml_op, Vector3(267.1, 8.70, 245.05), Vector3(293.7, 8.86, 246.22))
	_add_box_col(_decor_body, Vector3(280.4, 8.34, 245.6), Vector3(26.6, 1.04, 1.15))

	# Portico Bays Arches between piers (central bay 276.8..283.2 arches up higher to y=7.95)
	_add_arch_span_x(ml_op, 268.0, 273.5, 245.6, 6.45, 1.30, 0.24)
	_add_arch_span_x(ml_op, 273.5, 276.8, 245.6, 6.75, 1.00, 0.22)
	_add_arch_span_x(ml_op, 276.8, 283.2, 245.6, 6.35, 1.55, 0.28)
	_add_arch_span_x(ml_op, 283.2, 293.0, 245.6, 6.15, 1.75, 0.28)

	# 6. Cantilevered Crystal Portico Canopy Marquee (z=242.0..247.6, y >= 7.55m, ZERO ground posts south of 246.0!)
	ml_op.begin("copper_trim")
	var beam_xs := [268.0, 270.8, 273.5, 276.8, 283.2, 286.6, 290.0, 293.0]
	for bx in beam_xs:
		ml_op.beam(Vector3(bx, 7.90, 242.1), Vector3(bx, 7.55, 247.55), 0.16)
	ml_op.begin("gold_trim")
	_box_bounds(ml_op, Vector3(267.2, 7.46, 247.42), Vector3(293.6, 7.62, 247.64))
	# Cantilever glass skylight sheets over portico (GlassMesh)
	ml_gl.begin("glass_azure")
	_box_bounds(ml_gl, Vector3(267.3, 7.72, 242.15), Vector3(293.5, 7.80, 245.4))
	ml_gl.begin("glass_clear")
	_box_bounds(ml_gl, Vector3(267.3, 7.60, 245.4), Vector3(293.5, 7.68, 247.48))
	_add_box_col(_decor_body, Vector3(280.4, 7.76, 243.775), Vector3(26.2, 0.14, 3.25))
	_add_box_col(_decor_body, Vector3(280.4, 7.64, 246.44), Vector3(26.2, 0.14, 2.08))
	_add_box_col(_decor_body, Vector3(280.4, 7.54, 247.53), Vector3(26.4, 0.16, 0.22))

	# 7. Grand Crystal Opera Pediment & "1-Carat Crescent-Butterfly Rose Window" at center (x=280.0, y=10.6, z=245.92)
	ml_op.begin("quartz_brick")
	_box_bounds(ml_op, Vector3(274.2, 8.86, 245.35), Vector3(277.3, 11.4, 245.95))
	_box_bounds(ml_op, Vector3(282.7, 8.86, 245.35), Vector3(285.8, 11.4, 245.95))
	_box_bounds(ml_op, Vector3(276.8, 12.6, 245.35), Vector3(283.2, 13.3, 245.95))
	ml_op.begin("gold_trim")
	ml_op.beam(Vector3(274.0, 11.3, 245.65), Vector3(280.0, 14.3, 245.65), 0.24)
	ml_op.beam(Vector3(286.0, 11.3, 245.65), Vector3(280.0, 14.3, 245.65), 0.24)
	_add_beam_col(_decor_body, Vector3(274.0, 11.3, 245.65), Vector3(280.0, 14.3, 245.65), 0.24)
	_add_beam_col(_decor_body, Vector3(286.0, 11.3, 245.65), Vector3(280.0, 14.3, 245.65), 0.24)
	_box_bounds(ml_op, Vector3(279.7, 14.1, 245.45), Vector3(280.3, 14.9, 245.85))
	_add_box_col(_decor_body, Vector3(280.0, 14.5, 245.65), Vector3(0.60, 0.80, 0.40))
	ml_op.begin("sea_lantern")
	ml_op.box(Transform3D(Basis(Vector3.FORWARD, PI * 0.25), Vector3(280.0, 15.15, 245.65)), Vector3(0.45, 0.45, 0.28))
	_add_box_col(_decor_body, Vector3(280.0, 15.15, 245.65), Vector3(0.45, 0.45, 0.28), Basis(Vector3.FORWARD, PI * 0.25))

	# Rose window motif (visible from plaza & concourse!)
	_build_butterfly_crescent_rose(ml_op, ml_gl, Vector3(280.0, 10.75, 245.65), 2.20)
	_add_box_col(_decor_body, Vector3(280.0, 11.4, 245.65), Vector3(11.8, 5.2, 0.85))


func _build_concourse_hull_and_vault(ml_op: MeshLib, ml_gl: MeshLib) -> void:
	# Main Concourse Hall: x=267.2..292.8, z=227.4..242.0, interior clear up to y=12.6m
	# Corner & Wall Piers (avoiding preserved @9502 bay_arrival.svg at 271.8,228.58 & @9486 life_02.jpg at 288.0,228.30!)
	var concourse_piers := [
		Vector2(267.6, 227.8), Vector2(267.6, 232.6), Vector2(267.6, 237.4), Vector2(267.6, 241.9),
		Vector2(276.6, 241.9), Vector2(283.4, 241.9), Vector2(289.0, 241.9), Vector2(292.4, 241.9),
		Vector2(276.0, 227.6), Vector2(284.2, 227.6), Vector2(292.4, 227.8),
	]
	for p2 in concourse_piers:
		_add_fluted_pier(ml_op, Vector3(p2.x, 3.60, p2.y), 4.85, 0.72, false)

	# North Inner Wall recessed cleanly at z = 227.45..227.85 behind bay_arrival.svg (228.58) & life_02.jpg (228.30)
	ml_op.begin("calcite")
	_box_bounds(ml_op, Vector3(267.4, 3.60, 227.35), Vector3(276.0, 8.45, 227.75))
	_box_bounds(ml_op, Vector3(284.2, 3.60, 227.35), Vector3(292.6, 8.45, 227.75))
	# North Central Tri-Lancet Garden View Window Wall (low sill y=3.6..4.45 + header y=7.9..8.45, glass between)
	ml_op.begin("sandstone_cut")
	_box_bounds(ml_op, Vector3(276.0, 3.60, 227.35), Vector3(284.2, 4.45, 227.80))
	ml_op.begin("quartz_brick")
	_box_bounds(ml_op, Vector3(276.0, 7.90, 227.35), Vector3(284.2, 8.55, 227.80))
	ml_op.begin("gold_trim")
	_box_bounds(ml_op, Vector3(278.5, 4.45, 227.50), Vector3(278.7, 7.90, 227.72))
	_box_bounds(ml_op, Vector3(281.5, 4.45, 227.50), Vector3(281.7, 7.90, 227.72))
	ml_gl.begin("glass_clear")
	_box_bounds(ml_gl, Vector3(276.1, 4.45, 227.55), Vector3(284.1, 7.90, 227.64))
	_add_box_col(_structural_body, Vector3(280.0, 6.0, 227.55), Vector3(25.2, 4.9, 0.50))

	# West Arcade Gallery Wall (x=267.45, z=227.8..241.9) - backing our illuminated portrait/poster gallery!
	ml_op.begin("calcite")
	_box_bounds(ml_op, Vector3(267.25, 3.60, 227.8), Vector3(267.75, 8.45, 241.9))
	ml_op.begin("sandstone_cut")
	_box_bounds(ml_op, Vector3(267.72, 3.60, 227.9), Vector3(267.92, 4.42, 241.7))
	_add_box_col(_structural_body, Vector3(267.5, 6.0, 234.85), Vector3(0.55, 4.9, 14.2))

	# South Concourse Screen Flanking Bays: ONLY x=267.6..276.5 & x=289.1..292.4, leaving TWO grand open portals:
	# Central Portal x=276.6..283.4 (6.8m) + East Portico Portal x=283.6..288.8 (5.2m -> clear straight-in walk from spawn!)
	ml_op.begin("calcite")
	_box_bounds(ml_op, Vector3(267.8, 3.60, 241.72), Vector3(276.5, 4.45, 242.12))
	_box_bounds(ml_op, Vector3(267.8, 7.45, 241.72), Vector3(276.5, 8.45, 242.12))
	_box_bounds(ml_op, Vector3(289.1, 3.60, 241.72), Vector3(292.3, 8.45, 242.12))
	ml_gl.begin("glass_clear")
	_box_bounds(ml_gl, Vector3(268.0, 4.45, 241.88), Vector3(276.3, 7.45, 241.96))
	_add_box_col(_structural_body, Vector3(272.15, 6.0, 241.92), Vector3(8.7, 4.9, 0.45))
	_add_box_col(_structural_body, Vector3(290.7, 6.0, 241.92), Vector3(3.2, 4.9, 0.45))
	# South Portal Lintels high above y=7.65m (leaving VenueExit_B01 at y=6.30m completely readable!)
	ml_op.begin("quartz_brick")
	_box_bounds(ml_op, Vector3(276.5, 7.65, 241.70), Vector3(289.1, 8.45, 242.15))
	ml_op.begin("gold_trim")
	_box_bounds(ml_op, Vector3(276.5, 7.52, 241.68), Vector3(289.1, 7.66, 242.18))

	# Concourse Perimeter Cornice Beams (y=8.45..9.05m) + Vaulted Hammerbeam Skylight Barrel Roof (y=8.9..12.8m)
	ml_op.begin("quartz_brick")
	_box_bounds(ml_op, Vector3(267.2, 8.45, 227.3), Vector3(292.8, 9.05, 227.95))
	_box_bounds(ml_op, Vector3(267.2, 8.45, 241.65), Vector3(292.8, 9.05, 242.20))
	_box_bounds(ml_op, Vector3(267.2, 8.45, 227.3), Vector3(267.9, 9.05, 242.20))
	_box_bounds(ml_op, Vector3(292.0, 8.45, 227.3), Vector3(292.8, 9.05, 242.20))
	_add_box_col(_structural_body, Vector3(280.0, 8.75, 227.625), Vector3(25.6, 0.60, 0.65))
	_add_box_col(_structural_body, Vector3(280.0, 8.75, 241.925), Vector3(25.6, 0.60, 0.55))
	_add_box_col(_structural_body, Vector3(267.55, 8.75, 234.75), Vector3(0.70, 0.60, 14.90))
	_add_box_col(_structural_body, Vector3(292.4, 8.75, 234.75), Vector3(0.80, 0.60, 14.90))

	# Barrel vault ribs along X (spanning z=227.6..241.9, crest at z=234.75, y=12.6m)
	var rib_xs := [267.6, 271.1, 274.6, 278.1, 281.9, 285.4, 288.9, 292.4]
	var rib_segs := 10
	var z_c := 234.75
	var rz := 7.15
	var y_base := 9.05
	var rise := 3.55
	ml_op.begin("gold_trim")
	for rx in rib_xs:
		for i in range(rib_segs):
			var a0 := PI * float(i) / float(rib_segs)
			var a1 := PI * float(i + 1) / float(rib_segs)
			var p0 := Vector3(rx, y_base + sin(a0) * rise, z_c - cos(a0) * rz)
			var p1 := Vector3(rx, y_base + sin(a1) * rise, z_c - cos(a1) * rz)
			ml_op.beam(p0, p1, 0.22)
	# Ridge purlins + crystal skylights spanning adjacent ribs (bypassing central cupola opening x=276.2..283.8, z=230.9..238.6)
	ml_op.begin("copper_trim")
	for k in range(1, rib_segs):
		var a := PI * float(k) / float(rib_segs)
		var pz := z_c - cos(a) * rz
		var py := y_base + sin(a) * rise
		var in_cupola_z := absf(pz - 234.75) < 3.6
		if in_cupola_z:
			ml_op.beam(Vector3(267.6, py, pz), Vector3(276.2, py, pz), 0.14)
			ml_op.beam(Vector3(283.8, py, pz), Vector3(292.4, py, pz), 0.14)
		else:
			ml_op.beam(Vector3(267.6, py, pz), Vector3(292.4, py, pz), 0.14)

	# Translucent Barrel Vault Glass Skin (around octagonal cupola opening)
	ml_gl.begin("glass_azure")
	_add_barrel_shell(ml_gl, 267.6, 276.2, z_c, rz, y_base, rise, 10, _decor_body)
	_add_barrel_shell(ml_gl, 283.8, 292.4, z_c, rz, y_base, rise, 10, _decor_body)
	ml_gl.begin("glass_clear")
	_add_barrel_band(ml_gl, 276.2, 283.8, z_c, rz, y_base, rise, 0, 3, 10, _decor_body)
	_add_barrel_band(ml_gl, 276.2, 283.8, z_c, rz, y_base, rise, 7, 10, 10, _decor_body)

	# Octagonal Starlight Lantern Cupola over atrium center (ctr = (280.0, 234.75), y = 11.8..18.4m)
	_build_starlight_cupola(ml_op, ml_gl, Vector3(280.0, 11.85, 234.75))


func _build_starlight_compass_and_stage(ml_op: MeshLib) -> void:
	# 1. Flush "星汐罗盘" Starlight Compass Medallion at (280.0, 3.603, 236.5) — zero vertical lip!
	var cc := Vector3(280.0, 3.603, 236.5)
	ml_op.begin("floor_star_blue")
	ml_op.disc(cc, 3.70, 0.008, 16)
	ml_op.begin("floor_star_white")
	ml_op.disc(cc + Vector3(0, 0.002, 0), 2.55, 0.008, 16)
	ml_op.begin("gold_trim")
	ml_op.ring(cc + Vector3(0, 0.005, 0), Vector3.UP, 3.65, 0.06, 32, 4)
	ml_op.ring(cc + Vector3(0, 0.005, 0), Vector3.UP, 2.50, 0.05, 24, 4)
	# 8-pointed compass star rays + 1-carat core
	for i in range(8):
		var ang := float(i) * PI * 0.25
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var r_len := 3.45 if (i % 2 == 0) else 2.25
		ml_op.box(Transform3D(Basis(Vector3.UP, -ang), cc + dir * (r_len * 0.5) + Vector3(0, 0.006, 0)), Vector3(r_len, 0.008, 0.14 if (i % 2 == 0) else 0.09))
	ml_op.begin("froglight_pearl")
	ml_op.disc(cc + Vector3(0, 0.007, 0), 0.72, 0.008, 8)

	# 2. Starlight Acoustic Micro-Stage Alcove (centered at x=280.0, z=229.4, gentle 0.10m crescent dais)
	var sc := Vector3(280.0, 3.65, 229.4)
	ml_op.begin("floor_wood")
	ml_op.disc(sc, 2.25, 0.10, 16)
	ml_op.begin("gold_trim")
	ml_op.ring(Vector3(sc.x, 3.702, sc.z), Vector3.UP, 2.24, 0.05, 24, 4)
	# Graceful Idol Microphone Stand Silhouette on North Rim (Layer 2 decor)
	ml_op.begin("gold_trim")
	ml_op.cylinder(Vector3(280.0, 3.70, 228.55), Vector3(280.0, 5.15, 228.55), 0.04, 8, true)
	ml_op.begin("froglight_warm")
	ml_op.box(Transform3D(Basis(Vector3.FORWARD, PI * 0.25), Vector3(280.0, 5.26, 228.55)), Vector3(0.16, 0.16, 0.16))
	_add_box_col(_decor_body, Vector3(280.0, 3.65, 229.4), Vector3(4.3, 0.10, 4.3))


func _build_campanile_tower(ml_op: MeshLib, ml_gl: MeshLib) -> void:
	# East Starlight Campanile Clocktower (B01_UPPER, ctr=(297.0, 232.0), 1F=3.60, 2F=7.40, 3F=10.50, Crown=22.2m)
	# 1F floor extension (3.60m) + corner piers (leaving ADD_B01_LOUNGE_0 at 295.5, 3.6, 232.5 completely open!)
	ml_op.begin("floor_diorite")
	_box_bounds(ml_op, Vector3(292.6, 3.26, 227.6), Vector3(301.4, 3.60, 236.4))
	_add_box_col(_structural_body, Vector3(297.0, 3.43, 232.0), Vector3(8.8, 0.34, 8.8))

	var tower_corners := [
		Vector2(293.0, 228.0), Vector2(301.0, 228.0),
		Vector2(293.0, 236.0), Vector2(301.0, 236.0),
	]
	for c2 in tower_corners:
		_add_fluted_pier(ml_op, Vector3(c2.x, 3.60, c2.y), 10.60, 0.96, true)

	# 2F Deck (y = 7.400m): x=292.8..301.2, z=227.8..236.8 (plus Skybridge west to 290.4!)
	ml_op.begin("floor_diorite")
	_box_bounds(ml_op, Vector3(292.8, 7.14, 227.8), Vector3(301.2, 7.40, 237.0))
	_add_box_col(_structural_body, Vector3(297.0, 7.27, 232.4), Vector3(8.4, 0.26, 9.2))
	# 2F Crystal Skybridge & Arcade Landing (x=290.4..293.0, z=229.8..233.2, y=7.400m)
	ml_op.begin("floor_wood")
	_box_bounds(ml_op, Vector3(290.4, 7.14, 229.8), Vector3(293.0, 7.40, 233.2))
	ml_op.begin("gold_trim")
	_box_bounds(ml_op, Vector3(290.4, 7.40, 229.75), Vector3(293.0, 8.32, 229.85))
	# 天桥西缘防坠护栏（x=290.42）与 2F 平台天桥北侧外缘护栏（x=292.85, z=227.8..229.85）
	_box_bounds(ml_op, Vector3(290.40, 7.40, 229.80), Vector3(290.52, 8.32, 233.20))
	_box_bounds(ml_op, Vector3(292.85, 7.40, 227.80), Vector3(292.98, 8.32, 229.85))
	_add_box_col(_structural_body, Vector3(291.7, 7.27, 231.5), Vector3(2.6, 0.26, 3.4))
	_add_box_col(_decor_body, Vector3(291.7, 7.86, 229.80), Vector3(2.6, 0.92, 0.12))
	_add_box_col(_decor_body, Vector3(290.46, 7.86, 231.50), Vector3(0.14, 0.92, 3.4))
	_add_box_col(_decor_body, Vector3(292.92, 7.86, 228.82), Vector3(0.14, 0.92, 2.05))

	# Stair 1: Main Concourse East Arcade Stair (x=290.6..292.2, z=240.4 [y=3.60] -> z=232.8 [y=7.40])
	_add_stair_flight(ml_op, Vector3(291.4, 3.60, 240.4), Vector3(0.0, 0.0, -1.0), 16, 0.2375, 0.475, 1.56)
	# Stair 2: Exterior East Plaza Forecourt Campanile Stair (x=297.6..299.6, z=242.6 [y=3.67] -> z=237.0 [y=7.40], clear of SE pier 301.0)
	_add_stair_flight(ml_op, Vector3(298.6, 3.67, 242.6), Vector3(0.0, 0.0, -1.0), 16, 0.2331, 0.350, 2.00)

	# 2F Ornate Gold Balustrades (Layer 2 camera-ignore, leaving stair mouths at x=297.5..299.7 unobstructed!)
	ml_op.begin("gold_trim")
	# West 2F edge south of skybridge
	_box_bounds(ml_op, Vector3(292.85, 7.40, 233.2), Vector3(292.98, 8.32, 236.8))
	# South 2F edge west & east of exterior stair arrival (stair mouth x=297.5..299.7)
	_box_bounds(ml_op, Vector3(292.9, 7.40, 236.82), Vector3(297.45, 8.32, 236.96))
	_box_bounds(ml_op, Vector3(299.75, 7.40, 236.82), Vector3(301.14, 8.32, 236.96))
	# East 2F edge
	_box_bounds(ml_op, Vector3(301.0, 7.40, 228.0), Vector3(301.14, 8.32, 236.8))
	_add_box_col(_decor_body, Vector3(295.18, 7.86, 236.89), Vector3(4.55, 0.92, 0.16))
	_add_box_col(_decor_body, Vector3(300.45, 7.86, 236.89), Vector3(1.40, 0.92, 0.16))
	_add_box_col(_decor_body, Vector3(292.92, 7.86, 235.0), Vector3(0.14, 0.92, 3.6))
	_add_box_col(_decor_body, Vector3(301.07, 7.86, 232.4), Vector3(0.14, 0.92, 8.8))

	# 2F North Wall behind lounge (for idol poster display!)
	ml_op.begin("calcite")
	_box_bounds(ml_op, Vector3(293.5, 7.40, 227.85), Vector3(300.5, 10.25, 228.15))
	_add_box_col(_structural_body, Vector3(297.0, 8.82, 228.0), Vector3(7.0, 2.85, 0.30))

	# Stair 3: Campanile Internal Switchback Stair (2F 7.40 -> 3F 10.50, x=299.00..300.30, z=234.8 -> 229.0, clear of NE pier)
	_add_stair_flight(ml_op, Vector3(299.65, 7.40, 234.8), Vector3(0.0, 0.0, -1.0), 14, 0.2214, 0.4143, 1.30)

	# 3F Stargazing Clock Deck (top y = 10.500m, clear stairwell cutout at x=298.9..300.5, z=229.0..235.8!)
	ml_op.begin("floor_diorite")
	_box_bounds(ml_op, Vector3(292.8, 10.26, 227.8), Vector3(298.9, 10.50, 236.2))
	_box_bounds(ml_op, Vector3(298.9, 10.26, 227.8), Vector3(300.6, 10.50, 229.0))
	_add_box_col(_structural_body, Vector3(295.85, 10.38, 232.0), Vector3(6.1, 0.24, 8.4))
	_add_box_col(_structural_body, Vector3(299.75, 10.38, 228.4), Vector3(1.7, 0.24, 1.2))
	# 3F Perimeter & Stairwell Guardrail (Layer 2: 补全北侧、顶梯井东侧及西/南全周防坠护栏)
	ml_op.begin("gold_trim")
	_box_bounds(ml_op, Vector3(292.85, 10.50, 228.0), Vector3(292.98, 11.45, 236.0))
	_box_bounds(ml_op, Vector3(292.9, 10.50, 236.02), Vector3(301.1, 11.45, 236.15))
	_box_bounds(ml_op, Vector3(298.80, 10.50, 229.0), Vector3(298.92, 11.45, 235.6))
	_box_bounds(ml_op, Vector3(292.85, 10.50, 227.80), Vector3(300.65, 11.45, 227.94))
	_box_bounds(ml_op, Vector3(300.50, 10.50, 227.80), Vector3(300.64, 11.45, 229.15))
	_add_box_col(_decor_body, Vector3(292.92, 10.97, 232.0), Vector3(0.14, 0.95, 8.0))
	_add_box_col(_decor_body, Vector3(297.0, 10.97, 236.08), Vector3(8.2, 0.95, 0.14))
	_add_box_col(_decor_body, Vector3(298.86, 10.97, 232.3), Vector3(0.14, 0.95, 6.6))
	_add_box_col(_decor_body, Vector3(296.75, 10.97, 227.87), Vector3(7.8, 0.95, 0.16))
	_add_box_col(_decor_body, Vector3(300.57, 10.97, 228.48), Vector3(0.16, 0.95, 1.35))

	# Upper Campanile Belfry & 4 Luminous Clock Faces (y=13.8..18.0m) + Spire (y=18.0..22.2m)
	ml_op.begin("quartz_brick")
	_box_bounds(ml_op, Vector3(292.7, 13.80, 227.7), Vector3(301.3, 14.35, 236.3))
	_box_bounds(ml_op, Vector3(293.0, 17.65, 228.0), Vector3(301.0, 18.20, 236.0))
	_add_box_col(_structural_body, Vector3(297.0, 14.075, 232.0), Vector3(8.6, 0.55, 8.6))
	_add_box_col(_structural_body, Vector3(297.0, 17.925, 232.0), Vector3(8.0, 0.55, 8.0))
	for c2 in tower_corners:
		_add_fluted_pier(ml_op, Vector3(c2.x, 14.35, c2.y), 3.30, 0.88, false)
	# Open Arch Spans on all 4 Belfry faces
	_add_arch_span_x(ml_op, 293.0, 301.0, 236.0, 14.35, 2.85, 0.24)
	_add_arch_span_x(ml_op, 293.0, 301.0, 228.0, 14.35, 2.85, 0.24)
	# Luminous Four-Faced Starlight Clock Dials at y = 15.85m
	var dial_ctr := Vector3(297.0, 15.85, 232.0)
	for axis: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT, Vector3.LEFT]:
		var dpos: Vector3 = dial_ctr + axis * 4.02
		ml_op.begin("gold_trim")
		ml_op.ring(dpos, axis, 1.38, 0.10, 24, 5)
		ml_op.begin("froglight_warm")
		ml_op.cylinder(dpos - axis * 0.08, dpos + axis * 0.08, 1.26, 16, true)
		# Clock hands in copper/gold
		ml_op.begin("copper_trim")
		var perp: Vector3 = Vector3.UP.cross(axis).normalized()
		ml_op.beam(dpos + axis * 0.11, dpos + axis * 0.11 + Vector3.UP * 0.85, 0.08)
		ml_op.beam(dpos + axis * 0.11, dpos + axis * 0.11 + perp * 0.58, 0.08)

	# Octagonal Glass Lantern Drum + Tapered Champagne-Copper & Ice Spire (y=18.2..22.2m)
	ml_op.begin("quartz_brick")
	_box_bounds(ml_op, Vector3(294.2, 18.20, 229.2), Vector3(299.8, 18.65, 234.8))
	_add_box_col(_structural_body, Vector3(297.0, 18.425, 232.0), Vector3(5.6, 0.45, 5.6))
	ml_gl.begin("glass_ice")
	_box_bounds(ml_gl, Vector3(294.6, 18.65, 229.6), Vector3(299.4, 20.10, 234.4))
	_add_box_col(_decor_body, Vector3(297.0, 19.375, 232.0), Vector3(4.8, 1.45, 4.8))
	ml_op.begin("copper_aged")
	var apex := Vector3(297.0, 21.85, 232.0)
	var spire_crns := [Vector2(294.2, 229.2), Vector2(299.8, 229.2), Vector2(299.8, 234.8), Vector2(294.2, 234.8)]
	for crn in spire_crns:
		ml_op.beam(Vector3(crn.x, 18.65, crn.y), apex, 0.22)
	for sj in range(spire_crns.size()):
		var c_a: Vector2 = spire_crns[sj]
		var c_b: Vector2 = spire_crns[(sj + 1) % spire_crns.size()]
		var p_a := Vector3(c_a.x, 18.65, c_a.y)
		var p_b := Vector3(c_b.x, 18.65, c_b.y)
		var sn := (p_b - p_a).cross(apex - p_a)
		if sn.dot((p_a + p_b + apex) / 3.0 - Vector3(297.0, 18.65, 232.0)) < 0.0:
			sn = -sn
		sn = sn.normalized()
		_add_convex_col(_structural_body, PackedVector3Array([p_a, p_b, apex, p_a - sn * 0.16, p_b - sn * 0.16, apex - sn * 0.16]))
	ml_op.begin("gold_trim")
	ml_op.cylinder(Vector3(297.0, 20.0, 232.0), Vector3(297.0, 22.35, 232.0), 0.10, 8, true)
	_add_box_col(_decor_body, Vector3(297.0, 21.175, 232.0), Vector3(0.22, 2.35, 0.22))
	ml_op.begin("sea_lantern")
	ml_op.box(Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(297.0, 22.45, 232.0)), Vector3(0.42, 0.42, 0.42))
	_add_box_col(_decor_body, Vector3(297.0, 22.45, 232.0), Vector3(0.42, 0.42, 0.42), Basis(Vector3.UP, PI * 0.25))


func _build_east_vehicle_awning(ml_op: MeshLib, ml_gl: MeshLib) -> void:
	# Cantilevered Vehicle Conservatory Canopy over VEHICLE_0_bike (298,246) & scooter (302,246)
	# Rear piers strictly along z=243.1, zero columns inside vehicle pad z=243.45..248.3!
	# East pier shifted from x=304.2 to x=305.2 to stay clear of B01_annex_approach (x=302.8, hw=1.4).
	_add_fluted_pier(ml_op, Vector3(296.4, 3.67, 243.1), 3.70, 0.48, false)
	_add_fluted_pier(ml_op, Vector3(305.2, 3.67, 243.1), 3.70, 0.48, false)
	ml_op.begin("gold_trim")
	_box_bounds(ml_op, Vector3(295.8, 7.22, 242.95), Vector3(305.6, 7.45, 243.25))
	for ax in [296.4, 299.2, 302.2, 305.2]:
		ml_op.beam(Vector3(ax, 7.36, 243.1), Vector3(ax, 7.05, 248.3), 0.14)
	_box_bounds(ml_op, Vector3(295.8, 6.98, 248.20), Vector3(305.6, 7.12, 248.42))
	ml_gl.begin("glass_azure")
	_box_bounds(ml_gl, Vector3(295.9, 7.20, 243.20), Vector3(305.5, 7.28, 248.25))
	_add_box_col(_decor_body, Vector3(300.7, 7.20, 245.7), Vector3(9.8, 0.40, 5.4))


func _build_monuments_and_plaques(ml_op: MeshLib) -> void:
	# 1. Z01 Sandstone Podium at (294.5, 3.61, 252.0), size 1.4x1.4m (Layer 2 collar framing Z01)
	var zp: Dictionary = _cfg.get("z01_podium", {}) as Dictionary
	var zc_arr: Array = zp.get("center", [294.5, 3.61, 252.0])
	var zc := Vector3(float(zc_arr[0]), float(zc_arr[1]), float(zc_arr[2]))
	ml_op.begin("sandstone_cut")
	ml_op.box(Transform3D(Basis.IDENTITY, zc + Vector3(0, 0.04, 0)), Vector3(1.40, 0.08, 1.40))
	ml_op.begin("gold_trim")
	ml_op.box(Transform3D(Basis.IDENTITY, zc + Vector3(0, 0.085, 0)), Vector3(1.24, 0.02, 1.24))
	_add_box_col(_decor_body, zc + Vector3(0, 0.04, 0), Vector3(1.40, 0.08, 1.40))

	# 2. Relocated Slim Layer-2 RD_TOUR_TOWN Curb Stela at (284.0, 3.695, 250.3)
	var rd_cfg: Dictionary = _cfg.get("rd_tour_town", {}) as Dictionary
	var sp_arr: Array = rd_cfg.get("stela_pos", [284.0, 3.695, 250.3])
	var sp := Vector3(float(sp_arr[0]), float(sp_arr[1]), float(sp_arr[2]))
	ml_op.begin("sandstone_cut")
	ml_op.box(Transform3D(Basis.IDENTITY, sp + Vector3(0, 0.14, 0)), Vector3(0.76, 0.28, 0.42))
	ml_op.begin("quartz_pillar")
	ml_op.box(Transform3D(Basis.IDENTITY, sp + Vector3(0, 1.15, 0)), Vector3(0.56, 1.75, 0.22))
	ml_op.begin("gold_trim")
	ml_op.box(Transform3D(Basis.IDENTITY, sp + Vector3(0, 2.08, 0)), Vector3(0.68, 0.12, 0.28))
	ml_op.begin("froglight_pearl")
	ml_op.box(Transform3D(Basis(Vector3.FORWARD, PI * 0.25), sp + Vector3(0, 2.26, 0)), Vector3(0.24, 0.24, 0.14))
	_add_box_col(_decor_body, sp + Vector3(0, 1.10, 0), Vector3(0.64, 2.20, 0.30))

	_add_label_plaque("StelaTourLabel", sp + Vector3(0, 1.42, 0.13), "海风小镇导览", 56, Color(0.99, 0.95, 0.80))
	_add_label_plaque("StelaTourHint", sp + Vector3(0, 1.05, 0.13), "湾畔环线 · 按 [F] 打开导览", 34, Color(0.78, 0.92, 1.0))

	# 3. Crisp Exterior Architrave & Campanile Plaques (mounted onto stone frieze, zero floating boxes!)
	_add_label_plaque("MainTitlePlaque", Vector3(280.0, 8.32, 246.22), "海风站 · 一克拉星穹汐殿", 84, Color(1.0, 0.96, 0.84))
	_add_label_plaque("SubTitlePlaque", Vector3(280.0, 7.66, 246.22), "HAIFENG STARLIGHT TERMINAL  ·  KIKU BAY", 34, Color(0.82, 0.93, 1.0))
	_add_label_plaque("WayfindingLeft", Vector3(270.8, 7.22, 246.18), "← 星光广场 · 西侧步道   |   旅行规划馆 →", 36, Color(0.98, 0.97, 0.94))
	_add_label_plaque("CampanilePlaque", Vector3(297.0, 14.08, 236.38), "观星钟楼  ·  2F星穹廊 / 3F星芒钟台", 42, Color(1.0, 0.95, 0.82))


func _build_gallery_displays(ml_op: MeshLib) -> void:
	# Frame preserved native exhibits on north wall cleanly from behind (no z-fighting, no text blocked!)
	_add_display_frame_only(ml_op, Vector3(271.80, 5.85, 228.48), 3.82, 3.50, Vector3.BACK)
	_add_display_frame_only(ml_op, Vector3(288.00, 5.90, 228.20), 2.08, 2.80, Vector3.BACK)

	# 24h Lit Curated Ju Jingyi Portrait & Stage Gallery Panels
	var panels := [
		# West Gallery Arcade (facing +X into main concourse)
		{"path": "res://assets/media/portrait_07.jpg", "pos": Vector3(267.86, 5.75, 230.6), "w": 1.65, "h": 2.20, "n": Vector3.RIGHT},
		{"path": "res://assets/media/bay_life/poster_sunset.jpg", "pos": Vector3(267.86, 5.75, 234.8), "w": 2.15, "h": 1.62, "n": Vector3.RIGHT},
		{"path": "res://assets/media/bay_life/poster_wall_stage.jpg", "pos": Vector3(267.86, 5.75, 239.0), "w": 2.15, "h": 1.62, "n": Vector3.RIGHT},
		# South Entrance Interior Wing (facing -Z inside hall)
		{"path": "res://assets/media/portrait_01.jpg", "pos": Vector3(273.0, 5.65, 241.66), "w": 1.65, "h": 2.20, "n": Vector3.FORWARD},
		{"path": "res://assets/media/bay_life/poster_rehearsal.jpg", "pos": Vector3(290.7, 5.65, 241.66), "w": 2.10, "h": 1.58, "n": Vector3.FORWARD},
		# South Portico Exterior Showcase (facing +Z welcoming visitors off Canal Bridge!)
		{"path": "res://assets/media/portrait_03.jpg", "pos": Vector3(273.5, 5.65, 242.18), "w": 1.65, "h": 2.20, "n": Vector3.BACK},
		# 2F Clocktower Gallery Surprise (facing +Z at ADD_B01_LOUNGE_3!)
		{"path": "res://assets/media/bay_life/poster_moon_episode8.jpg", "pos": Vector3(296.6, 8.95, 228.22), "w": 2.25, "h": 1.68, "n": Vector3.BACK},
	]
	for idx in range(panels.size()):
		var item: Dictionary = panels[idx]
		var tpath := String(item["path"])
		var tex: Texture2D = ResourceLoader.load(tpath) as Texture2D
		if tex == null:
			continue
		var pos: Vector3 = item["pos"]
		var w: float = float(item["w"])
		var h: float = float(item["h"])
		var norm: Vector3 = item["n"]
		_add_display_frame_only(ml_op, pos - norm * 0.03, w, h, norm)

		var qm := QuadMesh.new()
		qm.size = Vector2(w, h)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		var mi := MeshInstance3D.new()
		mi.name = "StationGallery_%02d" % idx
		mi.mesh = qm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = pos + norm * 0.02
		var look_yaw := atan2(norm.x, norm.z)
		mi.rotation.y = look_yaw
		mi.add_to_group("station_rebuild")
		mi.set_meta("station_rebuild", true)
		mi.set_meta("b3_mi_done", true)
		mi.set_meta("b4_done", true)
		add_child(mi)


func _add_display_frame_only(ml_op: MeshLib, pos: Vector3, w: float, h: float, norm: Vector3) -> void:
	var n := norm.normalized()
	var right := Vector3.UP.cross(n).normalized()
	var bas := Basis(right, Vector3.UP, n)
	var pad := 0.14
	ml_op.begin("gold_trim")
	ml_op.box(Transform3D(bas, pos - n * 0.02), Vector3(w + pad * 2.0, h + pad * 2.0, 0.06))
	ml_op.begin("froglight_warm")
	ml_op.box(Transform3D(bas, pos + Vector3.UP * (h * 0.5 + pad * 0.7) + n * 0.02), Vector3(w * 0.72, 0.06, 0.08))


func _add_fluted_pier(ml_op: MeshLib, base_pos: Vector3, height: float, width: float, with_lantern: bool) -> void:
	var h_plinth := 0.72
	var h_cap := 0.42
	var h_shaft := maxf(0.4, height - h_plinth - h_cap)
	ml_op.begin("sandstone_plinth")
	ml_op.box(Transform3D(Basis.IDENTITY, base_pos + Vector3(0, h_plinth * 0.5, 0)), Vector3(width * 1.18, h_plinth, width * 1.18))
	ml_op.begin("quartz_pillar")
	ml_op.box(Transform3D(Basis.IDENTITY, base_pos + Vector3(0, h_plinth + h_shaft * 0.5, 0)), Vector3(width, h_shaft, width))
	ml_op.begin("gold_trim")
	ml_op.box(Transform3D(Basis.IDENTITY, base_pos + Vector3(0, height - h_cap * 0.5, 0)), Vector3(width * 1.16, h_cap, width * 1.16))
	if with_lantern:
		ml_op.begin("froglight_warm")
		ml_op.box(Transform3D(Basis.IDENTITY, base_pos + Vector3(0, 2.35, 0)), Vector3(width * 1.05, 0.24, width * 1.05))
	_add_box_col(_structural_body, base_pos + Vector3(0, height * 0.5, 0), Vector3(width, height, width))


func _add_arch_span_x(ml_op: MeshLib, x0: float, x1: float, z: float, y_spring: float, rise: float, thick: float) -> void:
	var cx := (x0 + x1) * 0.5
	var rx := (x1 - x0) * 0.5
	var segs := 10
	ml_op.begin("gold_trim")
	for i in range(segs):
		var a0 := PI * float(i) / float(segs)
		var a1 := PI * float(i + 1) / float(segs)
		var p0 := Vector3(cx - cos(a0) * rx, y_spring + sin(a0) * rise, z)
		var p1 := Vector3(cx - cos(a1) * rx, y_spring + sin(a1) * rise, z)
		ml_op.beam(p0, p1, thick)
	ml_op.begin("quartz_brick")
	ml_op.box(Transform3D(Basis.IDENTITY, Vector3(cx, y_spring + rise + 0.10, z)), Vector3(0.42, 0.48, thick * 1.25))


func _add_stair_flight(ml_op: MeshLib, start: Vector3, dir_xz: Vector3, steps: int, rise: float, run: float, width: float) -> void:
	var d := Vector3(dir_xz.x, 0.0, dir_xz.z).normalized()
	var total_len := float(steps) * run
	var total_rise := float(steps) * rise
	var side := d.cross(Vector3.UP).normalized()
	ml_op.begin("sandstone_cut")
	ml_op.stair_run(start, d, steps, rise, run, width)
	# Warm glowing riser/stringer accents + champagne-gold handrail
	ml_op.begin("gold_trim")
	for s_sign: float in [-1.0, 1.0]:
		var off: Vector3 = side * (s_sign * (width * 0.5 + 0.06))
		ml_op.beam(start + off + Vector3(0, 0.92, 0), start + d * total_len + Vector3(0, total_rise + 0.92, 0) + off, 0.08)
		ml_op.cylinder(start + off, start + off + Vector3(0, 0.96, 0), 0.06, 8, true)
		ml_op.cylinder(start + d * total_len + Vector3(0, total_rise, 0) + off, start + d * total_len + Vector3(0, total_rise + 0.96, 0) + off, 0.06, 8, true)
	# Smooth Layer-1 walkable ramp collider + Layer-2 stringer/handrail safety barriers
	_add_ramp_collider(_structural_body, start, d, total_len, total_rise, width)
	var slope_len := sqrt(total_len * total_len + total_rise * total_rise) + 0.24
	var fwd_s := (d * total_len + Vector3(0.0, total_rise, 0.0)).normalized()
	var up_s := side.cross(fwd_s).normalized()
	var rail_basis := Basis(side, up_s, -fwd_s)
	for s_sign: float in [-1.0, 1.0]:
		var off: Vector3 = side * (s_sign * (width * 0.5 + 0.06))
		var rmid := start + off + d * (total_len * 0.5) + Vector3(0.0, total_rise * 0.5 + 0.52, 0.0)
		_add_box_col(_decor_body, rmid, Vector3(0.22, 1.12, slope_len), rail_basis)


func _add_barrel_shell(ml_gl: MeshLib, x0: float, x1: float, z_c: float, rz: float, y_base: float, rise: float, segs: int, col_body: StaticBody3D = null) -> void:
	_add_barrel_band(ml_gl, x0, x1, z_c, rz, y_base, rise, 0, segs, segs, col_body)


func _add_barrel_band(ml_gl: MeshLib, x0: float, x1: float, z_c: float, rz: float, y_base: float, rise: float, i_start: int, i_end: int, segs: int, col_body: StaticBody3D = null) -> void:
	for i in range(i_start, i_end):
		var a0 := PI * float(i) / float(segs)
		var a1 := PI * float(i + 1) / float(segs)
		var p0 := Vector3(x0, y_base + sin(a0) * rise, z_c - cos(a0) * rz)
		var p1 := Vector3(x1, y_base + sin(a0) * rise, z_c - cos(a0) * rz)
		var p2 := Vector3(x1, y_base + sin(a1) * rise, z_c - cos(a1) * rz)
		var p3 := Vector3(x0, y_base + sin(a1) * rise, z_c - cos(a1) * rz)
		ml_gl.add_quad(p0, p1, p2, p3, 0.5)
		if col_body != null:
			var p_bot := (p0 + p1) * 0.5
			var p_top := (p2 + p3) * 0.5
			var span_v := p_top - p_bot
			var seg_len := span_v.length()
			if seg_len >= 0.01:
				var z_ax := span_v / seg_len
				var x_ax := Vector3.RIGHT
				var y_ax := z_ax.cross(x_ax).normalized()
				if y_ax.y < 0.0:
					y_ax = -y_ax
				z_ax = x_ax.cross(y_ax).normalized()
				_add_box_col(col_body, (p_bot + p_top) * 0.5, Vector3(absf(x1 - x0), 0.16, seg_len), Basis(x_ax, y_ax, z_ax))


func _build_starlight_cupola(ml_op: MeshLib, ml_gl: MeshLib, base_ctr: Vector3) -> void:
	# Octagonal lantern drum y=11.85..15.2m + spire dome to y=18.2m + suspended chandelier
	var sides := 8
	var r_drum := 4.45
	var y_top_drum := base_ctr.y + 3.25
	var apex := Vector3(base_ctr.x, base_ctr.y + 6.40, base_ctr.z)
	for i in range(sides):
		var a0 := TAU * float(i) / float(sides) + PI * 0.125
		var a1 := TAU * float(i + 1) / float(sides) + PI * 0.125
		var c0 := Vector3(base_ctr.x + cos(a0) * r_drum, base_ctr.y, base_ctr.z + sin(a0) * r_drum)
		var c1 := Vector3(base_ctr.x + cos(a1) * r_drum, base_ctr.y, base_ctr.z + sin(a1) * r_drum)
		var t0 := Vector3(c0.x, y_top_drum, c0.z)
		var t1 := Vector3(c1.x, y_top_drum, c1.z)
		ml_op.begin("gold_trim")
		ml_op.beam(c0, c1, 0.24)
		ml_op.beam(c0, t0, 0.22)
		ml_op.beam(t0, t1, 0.22)
		ml_op.begin("copper_aged")
		ml_op.beam(t0, apex, 0.20)
		ml_gl.begin("glass_ice")
		ml_gl.add_quad(c0, c1, t1, t0, 0.6)
		ml_gl.begin("glass_azure")
		ml_gl.add_tri(t0, t1, apex, 0.6)
		# Drum glass wall collider (Layer 2)
		var seg_mid := (c0 + c1) * 0.5 + Vector3(0.0, (y_top_drum - base_ctr.y) * 0.5, 0.0)
		var tang := (c1 - c0).normalized()
		var out_n := Vector3((c0.x + c1.x) * 0.5 - base_ctr.x, 0.0, (c0.z + c1.z) * 0.5 - base_ctr.z).normalized()
		_add_box_col(_decor_body, seg_mid, Vector3(c0.distance_to(c1) + 0.12, y_top_drum - base_ctr.y, 0.20), Basis(tang, Vector3.UP, out_n))
		# Sloped pyramid dome face collider (Layer 2)
		var n := (t1 - t0).cross(apex - t0)
		if n.dot((t0 + t1 + apex) / 3.0 - base_ctr) < 0.0:
			n = -n
		n = n.normalized()
		_add_convex_col(_decor_body, PackedVector3Array([t0, t1, apex, t0 - n * 0.16, t1 - n * 0.16, apex - n * 0.16]))

	ml_op.begin("froglight_pearl")
	ml_op.box(Transform3D(Basis(Vector3.UP, PI * 0.25), apex + Vector3(0, 0.35, 0)), Vector3(0.55, 0.90, 0.55))
	_add_box_col(_decor_body, apex + Vector3(0, 0.35, 0), Vector3(0.55, 0.90, 0.55), Basis(Vector3.UP, PI * 0.25))
	# Suspended Starlight Ring Chandelier hanging down to y = 12.1m inside atrium
	var ch_pos := Vector3(base_ctr.x, 12.25, base_ctr.z)
	ml_op.begin("gold_trim")
	ml_op.ring(ch_pos, Vector3.UP, 2.35, 0.08, 24, 5)
	ml_op.ring(ch_pos + Vector3(0, 0.70, 0), Vector3.UP, 1.35, 0.06, 20, 4)
	ml_op.begin("froglight_warm")
	for i in range(8):
		var a := TAU * float(i) / 8.0
		ml_op.box(Transform3D(Basis.IDENTITY, ch_pos + Vector3(cos(a) * 2.35, -0.18, sin(a) * 2.35)), Vector3(0.22, 0.30, 0.22))


func _build_butterfly_crescent_rose(ml_op: MeshLib, ml_gl: MeshLib, ctr: Vector3, rad: float) -> void:
	ml_op.begin("gold_trim")
	ml_op.ring(ctr, Vector3.FORWARD, rad, 0.13, 32, 6)
	ml_op.ring(ctr, Vector3.FORWARD, rad * 0.58, 0.08, 24, 5)
	# Crescent moon + butterfly wing tracery spokes
	for i in range(12):
		var a := TAU * float(i) / 12.0
		ml_op.beam(ctr + Vector3(cos(a) * rad * 0.58, sin(a) * rad * 0.58, 0), ctr + Vector3(cos(a) * rad, sin(a) * rad, 0), 0.07)
	for side_x in [-1.0, 1.0]:
		var wing_top := ctr + Vector3(side_x * rad * 0.36, rad * 0.26, 0)
		var wing_bot := ctr + Vector3(side_x * rad * 0.30, -rad * 0.24, 0)
		ml_op.ring(wing_top, Vector3.FORWARD, rad * 0.24, 0.05, 16, 4)
		ml_op.ring(wing_bot, Vector3.FORWARD, rad * 0.18, 0.05, 16, 4)
	# 1-Carat Iridescent Crystal Heart
	ml_op.begin("froglight_pearl")
	ml_op.box(Transform3D(Basis(Vector3.FORWARD, PI * 0.25), ctr), Vector3(0.56, 0.56, 0.18))
	ml_gl.begin("glass_ice")
	ml_gl.cylinder(ctr - Vector3(0, 0, 0.03), ctr + Vector3(0, 0, 0.03), rad * 0.96, 20, true)


func _build_accent_lights() -> void:
	var light_defs := [
		{"pos": Vector3(280.0, 6.9, 244.6), "col": Color(1.0, 0.90, 0.72), "energy": 1.4, "range": 14.0},
		{"pos": Vector3(280.0, 9.6, 235.0), "col": Color(0.84, 0.93, 1.0), "energy": 1.8, "range": 18.0},
		{"pos": Vector3(270.0, 6.8, 234.8), "col": Color(1.0, 0.92, 0.78), "energy": 1.1, "range": 10.0},
		{"pos": Vector3(297.0, 15.8, 232.0), "col": Color(1.0, 0.88, 0.65), "energy": 1.5, "range": 14.0},
	]
	for idx in range(light_defs.size()):
		var d: Dictionary = light_defs[idx]
		var lgt := OmniLight3D.new()
		lgt.name = "StationAccentLight_%d" % idx
		lgt.position = d["pos"]
		lgt.light_color = d["col"]
		lgt.light_energy = float(d["energy"])
		lgt.omni_range = float(d["range"])
		lgt.shadow_enabled = false
		lgt.add_to_group("station_rebuild")
		lgt.set_meta("station_rebuild", true)
		add_child(lgt)


func _build_gallery_quads_only() -> void:
	var panels := [
		{"path": "res://assets/media/portrait_07.jpg", "pos": Vector3(267.86, 5.75, 230.6), "w": 1.65, "h": 2.20, "n": Vector3.RIGHT},
		{"path": "res://assets/media/bay_life/poster_sunset.jpg", "pos": Vector3(267.86, 5.75, 234.8), "w": 2.15, "h": 1.62, "n": Vector3.RIGHT},
		{"path": "res://assets/media/bay_life/poster_wall_stage.jpg", "pos": Vector3(267.86, 5.75, 239.0), "w": 2.15, "h": 1.62, "n": Vector3.RIGHT},
		{"path": "res://assets/media/portrait_01.jpg", "pos": Vector3(273.0, 5.65, 241.66), "w": 1.65, "h": 2.20, "n": Vector3.FORWARD},
		{"path": "res://assets/media/bay_life/poster_rehearsal.jpg", "pos": Vector3(290.7, 5.65, 241.66), "w": 2.10, "h": 1.58, "n": Vector3.FORWARD},
		{"path": "res://assets/media/portrait_03.jpg", "pos": Vector3(273.5, 5.65, 242.18), "w": 1.65, "h": 2.20, "n": Vector3.BACK},
		{"path": "res://assets/media/bay_life/poster_moon_episode8.jpg", "pos": Vector3(296.6, 8.95, 228.22), "w": 2.25, "h": 1.68, "n": Vector3.BACK},
	]
	for idx in range(panels.size()):
		var item: Dictionary = panels[idx]
		var tex: Texture2D = ResourceLoader.load(String(item["path"])) as Texture2D
		if tex == null:
			continue
		var pos: Vector3 = item["pos"]
		var w: float = float(item["w"])
		var h: float = float(item["h"])
		var norm: Vector3 = item["n"]
		var qm := QuadMesh.new()
		qm.size = Vector2(w, h)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		var mi := MeshInstance3D.new()
		mi.name = "StationGallery_%02d" % idx
		mi.mesh = qm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = pos + norm * 0.02
		mi.rotation.y = atan2(norm.x, norm.z)
		mi.add_to_group("station_rebuild")
		mi.set_meta("station_rebuild", true)
		mi.set_meta("b3_mi_done", true)
		mi.set_meta("b4_done", true)
		add_child(mi)


func _add_label_plaque(node_name: String, pos: Vector3, text_str: String, px_size: int, col: Color) -> void:
	if _recording:
		_rec_plaques.append({"name": node_name, "pos": pos, "text": text_str, "px": px_size, "col": col})
	var lbl := Label3D.new()
	lbl.name = node_name
	lbl.position = pos
	lbl.text = text_str
	lbl.font_size = px_size
	lbl.pixel_size = 0.0085
	lbl.modulate = col
	lbl.outline_modulate = Color(0.08, 0.11, 0.16, 0.92)
	lbl.outline_size = 8
	lbl.shaded = false
	lbl.double_sided = true
	lbl.add_to_group("station_rebuild")
	lbl.set_meta("station_rebuild", true)
	add_child(lbl)
