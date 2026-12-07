extends Node3D
## 星海珊瑚岛陆地、潮池、滨岸景观与环岛曲折木栈道网络。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const Terrain := preload("res://scripts/renewal/coral_island_terrain.gd")

const CLOSE_CELL := "Cell_2_4"
const FAR_CELL := "Far_2_4"
const CORAL_CELL_PATHS := [
	"Cell_1_4", "Cell_2_4", "Cell_3_4", "Cell_1_5", "Cell_2_5", "Cell_3_5",
	"DistantWorld/Far_1_4", "DistantWorld/Far_2_4", "DistantWorld/Far_3_4",
	"DistantWorld/Far_1_5", "DistantWorld/Far_2_5", "DistantWorld/Far_3_5",
]
const PALETTE := {
	"wood": Color("#7c563f"),
	"cedar": Color("#a9774d"),
	"stone": Color("#b9ac92"),
	"rock": Color("#7f7a67"),
	"light_rock": Color("#b2aa92"),
	"leaf": Color("#4d7c46"),
	"deep_leaf": Color("#346343"),
	"grass": Color("#7c9350"),
	"palm": Color("#836348"),
	"frond": Color("#3e8b53"),
	"young_leaf": Color("#6ea14c"),
	"flower": Color("#df7e72"),
	"flower_gold": Color("#eec162"),
	"flower_white": Color("#fff2d4"),
	"sandstone": Color("#d4c59e"),
	"linen": Color("#f3e9d2"),
	"lantern_glow": Color("#ffdd99"),
}

var layer: Node
var _geometry: RefCounted
var _mats := {}
var restyle_enabled := not ("--restyle=0" in OS.get_cmdline_user_args())
var _scan_in := 0.0
var hidden_instances := 0
var cleared_shapes := 0
var _routes: Array[Dictionary] = []
var _segments: Array[Dictionary] = []
var _native_landing: PackedVector3Array
var _seawalk_segs: Array[Dictionary] = []
var _retired_roads_hidden := false
var _legacy_props_hidden := false
const CORAL_CACHE_PATH := "res://data/renewal/coral_art_cache_v10.res"
const CORAL_CACHE_VER := 1


func _build_mats() -> Dictionary:
	if not restyle_enabled:
		var mats := {}
		for key in PALETTE:
			var m := StandardMaterial3D.new()
			m.albedo_color = PALETTE[key]
			m.roughness = 0.89
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			if key == "lantern_glow":
				m.emission_enabled = true
				m.emission = Color("#ffc872")
				m.emission_energy_multiplier = 1.1
			mats[key] = m
		return mats
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("#ffe5ad")
	glow.emission_enabled = true
	glow.emission = Color("#ffbe62")
	glow.emission_energy_multiplier = 1.35
	glow.roughness = 0.35
	return {
		"wood": MCTex.get_cached_arch_mat("coral_wood", {
			"tex": "block/spruce_log.png", "cap_tex": "block/spruce_log_top.png", "cap_axis_mode": 0,
			"tint": Color(0.95, 0.90, 0.85), "scale": 1.5, "rough": 0.85, "spec": 0.22,
			"space_mode": 0, "damp_mode": 0,
		}),
		"cedar": MCTex.get_cached_arch_mat("coral_cedar_louver", {
			"tex": "block/acacia_planks.png", "cap_tex": "block/stripped_jungle_log.png", "cap_axis_mode": 0,
			"tint": Color(0.94, 0.82, 0.68), "scale": 1.35, "rough": 0.80, "spec": 0.22,
			"space_mode": 0, "damp_mode": 0,
		}),
		"stone": MCTex.get_cached_arch_mat("coral_stone", {
			"tex": "block/sandstone.png", "cap_tex": "block/sandstone_top.png", "cap_axis_mode": 0,
			"tint": Color(0.98, 0.95, 0.90), "scale": 1.25, "rough": 0.90, "spec": 0.20,
			"space_mode": 0, "damp_mode": 0,
		}),
		"rock": MCTex.get_cached_arch_mat("coral_rock", {
			"tex": "block/andesite.png",
			"tint": Color(0.94, 0.93, 0.89), "scale": 1.1, "rough": 0.94, "spec": 0.16,
			"space_mode": 0, "damp_mode": 0,
		}),
		"light_rock": MCTex.get_cached_arch_mat("coral_light_rock", {
			"tex": "block/polished_andesite.png",
			"tint": Color(1.0, 0.98, 0.94), "scale": 1.1, "rough": 0.86, "spec": 0.24,
			"space_mode": 0, "damp_mode": 0,
		}),
		"leaf": MCTex.get_cached_arch_mat("coral_leaf", {
			"tex": "block/azalea_leaves.png",
			"tint": Color(1.08, 1.12, 0.98), "scale": 1.8, "rough": 0.86, "spec": 0.18,
			"scissor": false, "space_mode": 0, "damp_mode": 0,
		}),
		"deep_leaf": MCTex.get_cached_arch_mat("coral_deep_leaf", {
			"tex": "block/jungle_leaves.png",
			"tint": Color(0.56, 0.82, 0.48), "scale": 1.6, "rough": 0.88, "spec": 0.16,
			"scissor": false, "space_mode": 0, "damp_mode": 0,
		}),
		"grass": MCTex.get_cached_arch_mat("coral_grass", {
			"tex": "block/moss_block.png",
			"tint": Color(0.98, 1.02, 0.92), "scale": 1.8, "rough": 0.90, "spec": 0.16,
			"scissor": false, "space_mode": 0, "damp_mode": 0,
		}),
		"palm": _plain(PALETTE.palm),
		"frond": _plain(PALETTE.frond),
		"young_leaf": _plain(PALETTE.young_leaf),
		"flower": _plain(PALETTE.flower),
		"flower_gold": _plain(PALETTE.flower_gold),
		"flower_white": _plain(PALETTE.flower_white),
		"sandstone": _plain(PALETTE.sandstone),
		"linen": _plain(PALETTE.linen),
		"lantern_glow": glow,
	}


var _mat_step_idx: int = 0
var _mat_step_dict: Dictionary = {}


func _build_mats_step(batch_size: int = 3) -> bool:
	if not restyle_enabled:
		_mats = _build_mats()
		return true
	if _mat_step_idx == 0:
		_mat_step_dict = {}
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Color("#ffe5ad")
		glow.emission_enabled = true
		glow.emission = Color("#ffbe62")
		glow.emission_energy_multiplier = 1.35
		glow.roughness = 0.35
		for k in ["palm", "frond", "young_leaf", "flower", "flower_gold", "flower_white", "sandstone", "linen"]:
			_mat_step_dict[k] = _plain(PALETTE[k])
		_mat_step_dict["lantern_glow"] = glow
		_mat_step_idx = 1
		return false
	var specs := [
		["wood", "coral_wood", {"tex": "block/spruce_log.png", "cap_tex": "block/spruce_log_top.png", "cap_axis_mode": 0, "tint": Color(0.95, 0.90, 0.85), "scale": 1.5, "rough": 0.85, "spec": 0.22, "space_mode": 0, "damp_mode": 0}],
		["cedar", "coral_cedar_louver", {"tex": "block/acacia_planks.png", "cap_tex": "block/stripped_jungle_log.png", "cap_axis_mode": 0, "tint": Color(0.94, 0.82, 0.68), "scale": 1.35, "rough": 0.80, "spec": 0.22, "space_mode": 0, "damp_mode": 0}],
		["stone", "coral_stone", {"tex": "block/sandstone.png", "cap_tex": "block/sandstone_top.png", "cap_axis_mode": 0, "tint": Color(0.98, 0.95, 0.90), "scale": 1.25, "rough": 0.90, "spec": 0.20, "space_mode": 0, "damp_mode": 0}],
		["rock", "coral_rock", {"tex": "block/andesite.png", "tint": Color(0.94, 0.93, 0.89), "scale": 1.1, "rough": 0.94, "spec": 0.16, "space_mode": 0, "damp_mode": 0}],
		["light_rock", "coral_light_rock", {"tex": "block/polished_andesite.png", "tint": Color(1.0, 0.98, 0.94), "scale": 1.1, "rough": 0.86, "spec": 0.24, "space_mode": 0, "damp_mode": 0}],
		["leaf", "coral_leaf", {"tex": "block/azalea_leaves.png", "tint": Color(1.08, 1.12, 0.98), "scale": 1.8, "rough": 0.86, "spec": 0.18, "scissor": false, "space_mode": 0, "damp_mode": 0}],
		["deep_leaf", "coral_deep_leaf", {"tex": "block/jungle_leaves.png", "tint": Color(0.56, 0.82, 0.48), "scale": 1.6, "rough": 0.88, "spec": 0.16, "scissor": false, "space_mode": 0, "damp_mode": 0}],
		["grass", "coral_grass", {"tex": "block/moss_block.png", "tint": Color(0.98, 1.02, 0.92), "scale": 1.8, "rough": 0.90, "spec": 0.16, "scissor": false, "space_mode": 0, "damp_mode": 0}],
	]
	var si := _mat_step_idx - 1
	var end_i := mini(si + batch_size, specs.size())
	while si < end_i:
		var sp: Array = specs[si]
		_mat_step_dict[str(sp[0])] = MCTex.get_cached_arch_mat(str(sp[1]), sp[2] as Dictionary)
		si += 1
	_mat_step_idx = si + 1
	if si >= specs.size():
		_mats = _mat_step_dict
		_mat_step_dict = {}
		return true
	return false


func _plain(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.89
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


var _coral_stage: int = 0
var _coral_mount_step: int = 0
var _coral_cached_dict: Dictionary = {}
var _coral_built_land: Dictionary = {}
var _staged_art_mesh: ArrayMesh = null
var _staged_sync_idx: int = 0
var _staged_iar: Node = null


func is_fully_ready() -> bool:
	return _coral_stage >= 3


func step_mount(owner_layer: Node) -> bool:
	layer = owner_layer
	if _coral_stage >= 3:
		return true
	if _coral_mount_step == 0:
		if not _build_mats_step(2):
			return false
		_collect_seawalk_segs()
		_coral_mount_step = 10
		return false
	if _coral_mount_step == 10:
		if restyle_enabled:
			MCTex.tex("block/sand.png")
			MCTex.tex("block/moss_block.png")
		_coral_mount_step = 11
		return false
	if _coral_mount_step == 11:
		_coral_stage = 1
		var bake_art := OS.get_cmdline_user_args().has("--bake-spatial-art") or OS.get_cmdline_user_args().has("--rectify-bake")
		_coral_cached_dict = {}
		if not bake_art and ResourceLoader.exists(CORAL_CACHE_PATH):
			var cres: Resource = null
			if ResourceLoader.load_threaded_get_status(CORAL_CACHE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
				cres = ResourceLoader.load_threaded_get(CORAL_CACHE_PATH)
			else:
				cres = ResourceLoader.load(CORAL_CACHE_PATH)
			if cres != null and cres.has_meta("coral_cache_v1"):
				var dv: Variant = cres.get_meta("coral_cache_v1")
				if dv is Dictionary and int((dv as Dictionary).get("ver", 0)) == CORAL_CACHE_VER:
					_coral_cached_dict = dv as Dictionary
		var terrain_mesh: ArrayMesh = null
		var terrain_shape: ConcavePolygonShape3D = null
		if not _coral_cached_dict.is_empty():
			terrain_mesh = _coral_cached_dict.get("land_mesh", null) as ArrayMesh
			terrain_shape = _coral_cached_dict.get("land_shape", null) as ConcavePolygonShape3D
		_coral_built_land = _build_landform(terrain_mesh, terrain_shape)
		_coral_mount_step = 12
		return false
	if _coral_mount_step == 12:
		_build_boardwalk()
		_coral_mount_step = 1
		return false
	if _coral_mount_step == 1:
		_staged_art_mesh = _prepare_art_geometry_step()
		_shore_clusters()
		_coral_mount_step = 2
		return false
	if _coral_mount_step == 2:
		if not _step_plant_pockets(6):
			return false
		_coral_mount_step = 3
		return false
	if _coral_mount_step == 3:
		_build_lookouts()
		_coral_mount_step = 4
		return false
	if _coral_mount_step == 4:
		_finish_art_stage(_staged_art_mesh)
		_staged_art_mesh = null
		_coral_stage = maxi(_coral_stage, 2)
		_coral_mount_step = 5
		return false
	if _coral_mount_step == 5:
		if not _step_hide_retired_coral_roads():
			return false
		_staged_sync_idx = 0
		_staged_iar = _find_island_arch()
		_coral_mount_step = 6
		return false
	if _coral_mount_step == 6:
		var stream: Node = layer.stream if layer != null else null
		while stream != null and _staged_sync_idx < CORAL_CELL_PATHS.size():
			var cpath: String = CORAL_CELL_PATHS[_staged_sync_idx]
			_staged_sync_idx += 1
			var cell: Node = stream.get_node_or_null(cpath)
			if cell == null:
				continue
			if _sync_single_cell(cell, _staged_iar, cpath.begins_with("DistantWorld/")):
				return false
		_staged_iar = null
		_coral_stage = 3
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("register_handler"):
			disp.call("register_handler", 0, "coral_landscape", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(1, 4, 3, 2), true, false, false)
		print("CORAL_ISLAND_V13 routes=", _routes.size(), " segments=", _segments.size())
		_coral_mount_step = 7
		return true
	return true


func _prepare_art_geometry_step() -> ArrayMesh:
	var art_mesh: ArrayMesh = null
	if not _coral_cached_dict.is_empty():
		var cm := _coral_cached_dict.get("art_mesh", null) as ArrayMesh
		if cm != null:
			art_mesh = cm
			var snames: Array = _coral_cached_dict.get("art_surf_names", [])
			for si in range(mini(art_mesh.get_surface_count(), snames.size())):
				var mk := str(snames[si])
				if _mats.has(mk):
					art_mesh.surface_set_material(si, _mats[mk])
	_geometry = MeshLib.new()
	_geometry.dry_run = (art_mesh != null)
	return art_mesh


func _finish_art_stage(art_mesh: ArrayMesh) -> void:
	var bake_art := OS.get_cmdline_user_args().has("--bake-spatial-art") or OS.get_cmdline_user_args().has("--rectify-bake")
	if art_mesh == null:
		art_mesh = _geometry.build(_mats)
	_geometry = null
	var mesh := MeshInstance3D.new()
	mesh.name = "CoralArtGeometry"
	mesh.mesh = art_mesh
	if restyle_enabled:
		mesh.set_meta("b3_mi_done", true)
		mesh.set_meta("b4_done", true)
		mesh.set_meta("_batch2_sky_done", true)
	add_child(mesh)
	var footing_cache: Array = _coral_cached_dict.get("footings", []) if not _coral_cached_dict.is_empty() else []
	var built_footings := _build_seawalk_footings(footing_cache)
	if bake_art:
		var art_names: Array[String] = []
		for si in range(art_mesh.get_surface_count()):
			art_names.append(art_mesh.surface_get_name(si))
			art_mesh.surface_set_material(si, null)
		var land_m := _coral_built_land["mesh"] as ArrayMesh
		for si in range(land_m.get_surface_count()):
			land_m.surface_set_material(si, null)
		var f_pack: Array = []
		for frow in built_footings:
			var fm := frow["mesh"] as ArrayMesh
			var fnames: Array[String] = []
			for si in range(fm.get_surface_count()):
				fnames.append(fm.surface_get_name(si))
				fm.surface_set_material(si, null)
			f_pack.append({"mesh": fm, "names": fnames})
		var sres := Resource.new()
		sres.set_meta("coral_cache_v1", {
			"ver": CORAL_CACHE_VER,
			"land_mesh": land_m,
			"land_shape": _coral_built_land["shape"],
			"art_mesh": art_mesh,
			"art_surf_names": art_names,
			"footings": f_pack,
		})
		var serr := ResourceSaver.save(sres, CORAL_CACHE_PATH, ResourceSaver.FLAG_COMPRESS)
		print("CORAL_ART_CACHE_BAKED err=%d footings=%d" % [serr, f_pack.size()])
		for si in range(art_mesh.get_surface_count()):
			var mk := art_names[si]
			if _mats.has(mk):
				art_mesh.surface_set_material(si, _mats[mk])
		if _coral_built_land.has("material"):
			for si in range(land_m.get_surface_count()):
				land_m.surface_set_material(si, _coral_built_land["material"])
		for frow in built_footings:
			var fm := frow["mesh"] as ArrayMesh
			for si in range(fm.get_surface_count()):
				var mk := fm.surface_get_name(si)
				if _mats.has(mk):
					fm.surface_set_material(si, _mats[mk])
	_coral_cached_dict = {}
	_coral_built_land = {}


func setup(owner_layer: Node) -> void:
	setup_stage(owner_layer, 0)
	setup_stage(owner_layer, 1)
	setup_stage(owner_layer, 2)


func setup_stage(owner_layer: Node, st_idx: int) -> void:
	layer = owner_layer
	if st_idx == 0 and _coral_stage < 1:
		_coral_stage = 1
		_collect_seawalk_segs()
		_mats = _build_mats()
		var bake_art := OS.get_cmdline_user_args().has("--bake-spatial-art") or OS.get_cmdline_user_args().has("--rectify-bake")
		_coral_cached_dict = {}
		if not bake_art and ResourceLoader.exists(CORAL_CACHE_PATH):
			var cres: Resource = null
			if ResourceLoader.load_threaded_get_status(CORAL_CACHE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
				cres = ResourceLoader.load_threaded_get(CORAL_CACHE_PATH)
			else:
				cres = ResourceLoader.load(CORAL_CACHE_PATH)
			if cres != null and cres.has_meta("coral_cache_v1"):
				var dv: Variant = cres.get_meta("coral_cache_v1")
				if dv is Dictionary and int((dv as Dictionary).get("ver", 0)) == CORAL_CACHE_VER:
					_coral_cached_dict = dv as Dictionary
		var terrain_mesh: ArrayMesh = null
		var terrain_shape: ConcavePolygonShape3D = null
		if not _coral_cached_dict.is_empty():
			terrain_mesh = _coral_cached_dict.get("land_mesh", null) as ArrayMesh
			terrain_shape = _coral_cached_dict.get("land_shape", null) as ConcavePolygonShape3D
		_coral_built_land = _build_landform(terrain_mesh, terrain_shape)
		_build_boardwalk()
	elif st_idx == 1 and _coral_stage < 2:
		if _coral_stage < 1:
			setup_stage(owner_layer, 0)
		_coral_stage = 2
		var art_mesh := _prepare_art_geometry_step()
		_shore_clusters()
		_plant_pockets()
		_build_lookouts()
		_finish_art_stage(art_mesh)
	elif st_idx == 2 and _coral_stage < 3:
		if _coral_stage < 2:
			setup_stage(owner_layer, 1)
		_coral_stage = 3
		_hide_retired_coral_roads()
		_sync_cells()
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("register_handler"):
			disp.call("register_handler", 0, "coral_landscape", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(1, 4, 3, 2), true, false, false)
		print("CORAL_ISLAND_V13 routes=", _routes.size(), " segments=", _segments.size())


func terrain_height_at(x: float, z: float) -> float:
	return Terrain.profile(Vector2(x, z), _terrain_h(x, z))


func contains_land(point: Vector3) -> bool:
	var at := Vector2(point.x, point.z)
	if point.x >= 193.0 and point.x <= 203.0 and point.z >= 395.5 and point.z <= 423.0 and point.y >= -2.4 and point.y <= 2.4:
		return true
	return Terrain.shore_radius(at) < 1.12 and terrain_height_at(point.x, point.z) > -3.72 \
		and point.y >= terrain_height_at(point.x, point.z) - 0.45


func get_boardwalk_routes() -> Array[Dictionary]:
	return _routes.duplicate(true)


func get_route_segments() -> Array[Dictionary]:
	return _segments.duplicate(true)


func _collect_seawalk_segs() -> void:
	_seawalk_segs.clear()
	if layer == null or layer.world == null:
		return
	var spec: Variant = layer.world.get("spec")
	if spec == null:
		return
	var bay: Variant = spec.get("bay_layout")
	if not (bay is Dictionary):
		return
	var sea_y := float((bay as Dictionary).get("sea_y", Terrain.SEA_Y))
	for r in (bay as Dictionary).get("sea_walk", {}).get("routes", []):
		if not (r is Dictionary):
			continue
		var pts: Array = (r as Dictionary).get("points", [])
		for i in range(pts.size() - 1):
			var a := _to_v3(pts[i]) + Vector3.UP * sea_y
			var b := _to_v3(pts[i + 1]) + Vector3.UP * sea_y
			_seawalk_segs.append({"a": a, "b": b})


func _near_seawalk(wp: Vector3, horiz_pad: float = 4.8, vert_pad: float = 7.5) -> bool:
	var p2 := Vector2(wp.x, wp.z)
	for seg in _seawalk_segs:
		var a: Vector3 = seg["a"]
		var b: Vector3 = seg["b"]
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var closest := Geometry2D.get_closest_point_to_segment(p2, a2, b2)
		if p2.distance_to(closest) <= horiz_pad:
			var t := clampf(a2.distance_to(closest) / maxf(0.001, a2.distance_to(b2)), 0.0, 1.0)
			var sy := lerpf(a.y, b.y, t)
			if absf(wp.y - sy) <= vert_pad:
				return true
	return false


func _build_landform(cached_mesh: ArrayMesh = null, cached_shape: ConcavePolygonShape3D = null) -> Dictionary:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/coral_island_ground.gdshader")
	if restyle_enabled:
		var sand_tex := MCTex.tex("block/sand.png")
		var grass_tex := MCTex.tex("block/moss_block.png")
		if sand_tex != null and grass_tex != null:
			material.set_shader_parameter("sand_tex", sand_tex)
			material.set_shader_parameter("grass_tex", grass_tex)
			material.set_shader_parameter("use_textures", true)
	var terrain_mesh: ArrayMesh = cached_mesh
	var shape: ConcavePolygonShape3D = cached_shape
	if terrain_mesh == null or shape == null:
		const ANGLE_STEPS := 160
		const RADIAL_STEPS := 48
		var rows: Array[PackedVector3Array] = []
		for ring in range(RADIAL_STEPS + 1):
			var ratio := 1.24 * float(ring) / RADIAL_STEPS
			var row := PackedVector3Array()
			for i in range(ANGLE_STEPS):
				var angle := TAU * float(i) / ANGLE_STEPS
				var point := Terrain.CENTER + Vector2(cos(angle), sin(angle)) * Terrain.LAND_RADII * ratio * Terrain.shore_warp(angle)
				row.append(Vector3(point.x, terrain_height_at(point.x, point.y), point.y))
			rows.append(row)
		var builder := MeshLib.new()
		builder.begin("land")
		for ring in range(RADIAL_STEPS):
			for i in range(ANGLE_STEPS):
				var next := (i + 1) % ANGLE_STEPS
				var a := rows[ring][i]
				var b := rows[ring + 1][i]
				var c := rows[ring + 1][next]
				if ring == 0:
					builder.add_tri(a, b, c)
				else:
					builder.add_quad(a, b, c, rows[ring][next])
		terrain_mesh = builder.build({"land": material})
		shape = terrain_mesh.create_trimesh_shape()
	else:
		for si in range(terrain_mesh.get_surface_count()):
			terrain_mesh.surface_set_material(si, material)
	var island := MeshInstance3D.new()
	island.name = "CoralIslandLandform"
	island.mesh = terrain_mesh
	island.set_meta("b3_mi_done", true)
	island.set_meta("b4_done", true)
	island.set_meta("_batch2_sky_done", true)
	add_child(island)
	var body := StaticBody3D.new()
	body.name = "CoralIslandGround"
	body.collision_layer = 1
	body.collision_mask = 0
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return {"mesh": terrain_mesh, "shape": shape, "material": material}


func _box(material: String, p: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	_geometry.begin(material)
	_geometry.box(Transform3D(basis, p), size)


func _beam(material: String, a: Vector3, b: Vector3, width: float) -> void:
	_geometry.begin(material)
	_geometry.beam(a, b, width)


func _shore_clusters() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42106
	# Scenic coastal boulders & tide-pool stone rings outside boardwalk & building pads.
	for point in [
		Vector2(180.0, 420.0), Vector2(166.0, 439.0), Vector2(167.0, 466.0),
		Vector2(211.0, 411.0), Vector2(243.0, 407.0), Vector2(272.0, 419.0),
		Vector2(283.0, 435.0), Vector2(281.0, 468.0), Vector2(262.0, 485.0),
		Vector2(216.0, 476.0), Vector2(197.0, 483.0), Vector2(236.0, 456.0),
	]:
		for j in range(7):
			var p: Vector2 = point + Vector2(rng.randf_range(-3.2, 3.2), rng.randf_range(-2.6, 2.6))
			var h: float = terrain_height_at(p.x, p.y)
			if h < -1.85 or h > 4.0:
				continue
			var wp := Vector3(p.x, h, p.y)
			if _near_new_walk(wp, 1.65) or _in_villa_clearance(p, 1.6):
				continue
			var s := rng.randf_range(0.32, 1.38) if j < 3 else rng.randf_range(0.22, 0.52)
			_rock(wp, s, rng)
			if j % 2 == 0:
				for k in range(7):
					var a := rng.randf() * TAU
					var root := wp + Vector3(cos(a) * s * 0.55, 0.04, sin(a) * s * 0.55)
					var end := root + Vector3(cos(a) * 0.28, rng.randf_range(0.24, 0.48), sin(a) * 0.28)
					if not _geometry.dry_run:
						_beam("grass" if k % 3 == 0 else "leaf", root, end, 0.048)


func _rock(p: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	var lower: Array[Vector3] = []
	var upper: Array[Vector3] = []
	for i in range(7):
		var angle := TAU * float(i) / 7.0
		var v := Vector3(cos(angle), 0, sin(angle) * 0.72)
		lower.append(p + v * radius * rng.randf_range(0.8, 1.1) - Vector3.UP * 0.15)
		upper.append(p + v * radius * 0.61 + Vector3.UP * radius * rng.randf_range(0.32, 0.66))
	for i in range(7):
		var j := (i + 1) % 7
		_geometry.begin("rock")
		_geometry.add_quad(lower[j], upper[j], upper[i], lower[i])
		_geometry.begin("light_rock")
		_geometry.add_tri(upper[i], upper[j], p + Vector3.UP * radius * 0.56)
	if radius >= 0.45:
		_add_support_box(p + Vector3(0.0, radius * 0.24, 0.0), Vector3(radius * 1.45, radius * 0.70, radius * 1.15), 2)


func _add_support_box(center: Vector3, size: Vector3, col_layer: int = 1) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = col_layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	body.global_position = center


func _terrain_h(x: float, z: float) -> float:
	if layer != null and layer.world != null and layer.world.has_method("height_at"):
		return float(layer.world.call("height_at", x, z))
	return -2.4


func _terrain_fast(x: float, z: float) -> float:
	return Terrain.profile(Vector2(x, z), -5.0)


func _build_boardwalk() -> void:
	# Shared exact junctions prevent height cracks and disconnected navigation edges.
	var landing := Terrain.SEA_WALK_ARRIVAL                        # (225.0, 0.80, 459.0)
	var hub_y := maxf(_terrain_fast(225.0, 452.5) + 0.24, 1.82)
	var hub_c := Vector3(225.0, hub_y, 452.5)
	var meadow_join := Vector3(217.5, maxf(_terrain_fast(217.5, 447.0) + 0.24, 1.66), 447.0)
	var star_link := Vector3(204.0, maxf(_terrain_fast(204.0, 449.0) + 0.18, 1.46), 449.0)
	var welcome_split := Vector3(247.0, maxf(_terrain_fast(247.0, 439.8) + 0.24, 1.20), 439.8)
	var welcome_app := Vector3(250.0, 0.90, 436.2)
	var sands_split := Vector3(210.5, maxf(_terrain_fast(210.5, 474.5) + 0.24, 1.28), 474.5)
	var sands_app := Vector3(207.0, 0.92, 471.0)
	var tide_split := Vector3(234.5, maxf(_terrain_fast(234.5, 474.5) + 0.24, 1.20), 474.5)
	var tide_app := Vector3(237.2, 0.90, 470.0)
	var cove_north := Vector3(208.0, maxf(_terrain_fast(208.0, 423.5) + 0.24, 1.32), 423.5)
	var west_hub := Vector3(170.5, maxf(_terrain_fast(170.5, 445.5) + 0.24, 1.32), 445.5)
	var east_hub := Vector3(281.0, maxf(_terrain_fast(281.0, 442.0) + 0.24, 1.38), 442.0)

	# 交汇节点留白开口：彻底避免多条栈道以锐角交汇时侧栏跨过相邻步道面板
	for hub in [
		[landing, Vector2(4.4, 4.4)],
		[hub_c, Vector2(4.4, 4.4)],
		[meadow_join, Vector2(3.6, 3.6)],
		[welcome_split, Vector2(4.0, 4.0)],
		[sands_split, Vector2(3.8, 3.8)],
		[tide_split, Vector2(3.5, 3.5)],
		[cove_north, Vector2(4.2, 4.2)],
		[west_hub, Vector2(3.4, 3.4)],
		[east_hub, Vector2(3.4, 3.4)],
	]:
		layer.surfaces.open_areas.append({"p": hub[0], "r": hub[1]})

	# 1. 南湾登岛迎宾中轴与东侧迎宾阁观景露台 (避开 EntryRamp)
	_route("harbor_axis", "珊瑚湾登岛长廊", 4.0, [
		landing, Vector3(225.0, (landing.y + hub_y) * 0.5, 455.6), hub_c,
	])
	_route("welcome", "珊瑚迎宾茶居栈道", 3.4, [
		hub_c, Vector3(232.0, maxf(_terrain_fast(232.0, 448.0) + 0.22, 1.56), 448.0),
		Vector3(240.0, maxf(_terrain_fast(240.0, 444.5) + 0.22, 1.28), 444.5),
		welcome_split, Vector3(248.8, 1.02, 437.8), welcome_app,
	])
	_route("welcome_terrace", "迎宾东侧海景栈台", 3.3, [
		welcome_split, Vector3(253.8, 1.08, 440.4), Vector3(261.2, 1.00, 438.4),
	])

	# 2. 中央椰林沙丘曲径 + 星潮连桥接驳 + 北湾游船码头段
	_route("center_meadow", "椰影沙丘曲廊", 3.4, [
		hub_c, meadow_join,
		Vector3(211.0, maxf(_terrain_fast(211.0, 439.0) + 0.22, 1.56), 439.0),
		Vector3(209.0, maxf(_terrain_fast(209.0, 430.5) + 0.22, 1.38), 430.5),
		cove_north,
	])
	_route("star_bridge_link", "星潮连桥西段栈道", 3.4, [
		meadow_join,
		Vector3(210.5, maxf(_terrain_fast(210.5, 448.2) + 0.22, 1.54), 448.2),
		star_link,
	])
	_route("dock", "北湾游船码头接驳", 3.3, [
		cove_north, Vector3(203.8, 1.10, 421.6), Terrain.DOCK_LANDING,
	])

	# 3. 北岸白沙长弧 + 西北海岬弯道
	_route("northwest_arc", "椰风白沙西北弯廊", 3.4, [
		west_hub, Vector3(172.0, 1.30, 435.5), Vector3(179.0, 1.26, 426.5),
		Vector3(190.0, 1.20, 421.5), Vector3(199.5, 1.26, 424.5), cove_north,
	])
	_route("northeast_arc", "月白北湾绕岛栈道", 3.4, [
		cove_north, Vector3(219.0, 1.24, 413.5), Vector3(233.0, 1.14, 409.5),
		Vector3(250.0, 1.10, 410.0), Vector3(265.0, 1.18, 416.5),
		Vector3(275.5, 1.32, 428.0), east_hub,
	])

	# 4. 东岸浅海潮池跨水曲桥 & 观潮海墅引道
	_route("east_tide_bridge", "东岸潮池凌波曲桥", 3.2, [
		east_hub, Vector3(279.2, 1.08, 450.0), Vector3(276.0, 0.94, 459.0),
		Vector3(273.5, 1.02, 468.0), Vector3(268.0, 1.24, 477.5),
		Vector3(259.0, 1.22, 482.5), Vector3(245.0, 1.12, 480.0), tide_split,
	])
	_route("tide", "观潮双层海墅栈道", 3.4, [
		tide_split, Vector3(235.8, 1.04, 471.8), tide_app,
	])

	# 5. 南湾双翼曲廊 + 东西潮池闭环 + 两端海岬挑台
	_route("south_east_cove", "南湾迎潮曲廊", 3.4, [
		tide_split,
		Vector3(233.5, maxf(_terrain_fast(233.5, 466.0) + 0.22, 1.18), 466.0),
		Vector3(233.0, maxf(_terrain_fast(233.0, 455.2) + 0.22, 1.56), 455.2),
		hub_c,
	])
	_route("south_west_cove", "南湾白沙曲廊", 3.4, [
		hub_c,
		Vector3(217.0, maxf(_terrain_fast(217.0, 455.2) + 0.22, 1.56), 455.2),
		Vector3(216.5, maxf(_terrain_fast(216.5, 466.5) + 0.22, 1.30), 466.5),
		sands_split,
	])
	_route("sands", "白沙海滨居所栈道", 3.4, [
		sands_split, Vector3(208.5, 1.08, 472.5), sands_app,
	])
	_route("west_tide_bridge", "西湾日落潮池曲桥", 3.2, [
		sands_split, Vector3(205.5, 1.14, 479.0), Vector3(194.0, 1.18, 483.5),
		Vector3(181.5, 1.12, 478.0), Vector3(174.0, 0.96, 468.5),
		Vector3(170.5, 0.92, 456.0), west_hub,
	])
	_route("cape", "东岬礁池观海挑台", 3.7, [
		east_hub, Vector3(285.2, 1.38, 444.8), Terrain.HIGH_CAPE,
	])
	_route("headland", "西岬日落观海挑台", 3.7, [
		west_hub, Vector3(164.0, 1.42, 446.3), Terrain.WEST_LOOKOUT,
	])

	_native_landing = PackedVector3Array([
		Vector3(225.0, -0.60, 474.0),
		Vector3(225.0, -0.58, 469.0),
		Vector3(225.0, 0.55, 465.5),
		Vector3(225.0, 0.86, 463.6),
		Vector3(225.0, 0.80, 459.0),
	])
	layer.surfaces.add_path(_native_landing, 4.4, "legacy", "SeaWalk 珊瑚岛登陆台", false, false)


func _route(id: String, label: String, width: float, points: Array) -> void:
	var line := PackedVector3Array()
	for i in range(points.size() - 1):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var prev: Vector3 = points[maxi(0, i - 1)]
		var next: Vector3 = points[mini(points.size() - 1, i + 2)]
		var count := maxi(1, ceili(a.distance_to(b) / 2.2))
		for index in range(count):
			var weight := float(index) / count
			var vertex := a.cubic_interpolate(b, prev, next, weight)
			var base_y := lerpf(a.y, b.y, smoothstep(0.0, 1.0, weight))
			if index > 0:
				var gh := maxf(_terrain_fast(vertex.x, vertex.z),
					maxf(_terrain_fast(vertex.x + 0.9, vertex.z), _terrain_fast(vertex.x - 0.9, vertex.z)))
				gh = maxf(gh, maxf(_terrain_fast(vertex.x, vertex.z + 0.9), _terrain_fast(vertex.x, vertex.z - 0.9)))
				if gh > -0.25:
					base_y = maxf(base_y, gh + 0.22)
			vertex.y = base_y
			line.append(vertex)
	line.append(points.back())
	# Smooth interior height transitions & enforce <= 13.5 deg grade per segment.
	for _pass in range(2):
		for k in range(1, line.size() - 1):
			var smoothed_y := (line[k - 1].y + line[k].y * 2.0 + line[k + 1].y) * 0.25
			var v := line[k]
			var gh := maxf(_terrain_fast(v.x, v.z),
				maxf(_terrain_fast(v.x + 0.9, v.z), _terrain_fast(v.x - 0.9, v.z)))
			gh = maxf(gh, maxf(_terrain_fast(v.x, v.z + 0.9), _terrain_fast(v.x, v.z - 0.9)))
			if gh > -0.25:
				smoothed_y = maxf(smoothed_y, gh + 0.20)
			line[k].y = smoothed_y
	var max_tan := tan(deg_to_rad(13.5))
	for _slope_pass in range(4):
		for k in range(1, line.size() - 1):
			var prev_run := Vector2(line[k].x - line[k - 1].x, line[k].z - line[k - 1].z).length()
			var next_run := Vector2(line[k + 1].x - line[k].x, line[k + 1].z - line[k].z).length()
			var lo := maxf(line[k - 1].y - prev_run * max_tan, line[k + 1].y - next_run * max_tan)
			var hi := minf(line[k - 1].y + prev_run * max_tan, line[k + 1].y + next_run * max_tan)
			if lo <= hi:
				line[k].y = clampf(line[k].y, lo, hi)
	_routes.append({"id": id, "points": line, "width": width})
	for i in range(line.size() - 1):
		_segments.append({"a": line[i], "b": line[i + 1], "width": width, "tag": label})
	layer.surfaces.add_path(line, width, "wood", label, true, true)


func _build_lookouts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 450411
	var lamp_positions: Array[Vector3] = []
	for route in _routes:
		var points: PackedVector3Array = route["points"]
		var width: float = route["width"]
		var next_post := 2.4
		var next_lamp := 5.5
		var traveled := 0.0
		for i in range(points.size() - 1):
			var a := points[i]
			var b := points[i + 1]
			var distance := a.distance_to(b)
			if distance < 0.05:
				continue
			var tangent := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			var right := Vector3.UP.cross(tangent).normalized()
			while next_post <= traveled + distance:
				var p := a.lerp(b, (next_post - traveled) / distance)
				var ground := terrain_height_at(p.x, p.z)
				var deck_y := p.y - 0.14
				if deck_y - ground > 0.22:
					for side in [-1.0, 1.0]:
						_footing(p + right * (width * 0.36 * side), deck_y)
				if next_post >= next_lamp and ground > -2.1:
					var lamp_base := p + right * (width * 0.44)
					if not _near_any(lamp_positions, lamp_base, 9.5):
						lamp_positions.append(lamp_base)
						_add_deck_lamp(lamp_base)
					next_lamp = next_post + 11.5
				next_post += 3.0
			traveled += distance

	# 东西两端海岸观景花架挑台（开放顶梁，无低垂碰撞体遮挡视域）
	for lookout in [
		[Terrain.WEST_LOOKOUT, -1.0],
		[Terrain.HIGH_CAPE, 1.0],
	]:
		var tip: Vector3 = lookout[0]
		var side: float = lookout[1]
		var hub := tip + Vector3(side * 2.5, 0.002, 0)
		_box("cedar", hub + Vector3.DOWN * 0.18, Vector3(5.8, 0.36, 6.2))
		_add_support_box(hub + Vector3.DOWN * 0.18, Vector3(5.8, 0.36, 6.2))
		for offset in [-2.75, 2.75]:
			_box("wood", hub + Vector3(0, 0.56, offset), Vector3(5.76, 0.12, 0.14))
			_add_support_box(hub + Vector3(0, 0.50, offset), Vector3(5.76, 1.00, 0.16))
			_footing(hub + Vector3(side * 1.8, 0, offset * 0.68), hub.y - 0.18)
		_box("wood", hub + Vector3(side * 2.8, 0.56, 0), Vector3(0.14, 0.12, 5.50))
		_add_support_box(hub + Vector3(side * 2.8, 0.50, 0), Vector3(0.16, 1.00, 5.50))
		for offset in [-2.55, 0.0, 2.55]:
			_box("wood", hub + Vector3(side * 2.72, 0.48, offset), Vector3(0.18, 0.96, 0.18))
		# 两侧立柱 + 高挑海岛遮阳木格栅 pergola（净高 3.35m）
		for gx in [-2.2, 2.2]:
			for gz in [-2.5, 2.5]:
				var col_pos := hub + Vector3(gx * 0.65 + side * 0.4, 1.68, gz)
				_box("wood", col_pos, Vector3(0.20, 3.36, 0.20))
				_add_support_box(hub + Vector3(gx * 0.65 + side * 0.4, 0.9, gz), Vector3(0.24, 1.8, 0.24), 2)
		for z_beam in [-2.5, -1.65, -0.8, 0.05, 0.9, 1.75, 2.5]:
			_box("cedar", hub + Vector3(side * 0.4, 3.40, z_beam), Vector3(4.6, 0.14, 0.18))
		_box("cedar", hub + Vector3(-1.35 + side * 0.4, 3.32, 0.0), Vector3(0.18, 0.18, 5.35))
		_box("cedar", hub + Vector3(1.35 + side * 0.4, 3.32, 0.0), Vector3(0.18, 0.18, 5.35))
		# 观景长凳与暖灯
		_box("sandstone", hub + Vector3(side * 1.0, 0.20, -1.95), Vector3(1.55, 0.40, 0.46))
		_box("linen", hub + Vector3(side * 1.0, 0.44, -1.95), Vector3(1.60, 0.10, 0.52))
		_add_support_box(hub + Vector3(side * 1.0, 0.25, -1.95), Vector3(1.60, 0.50, 0.52), 2)
		_box("sandstone", hub + Vector3(side * 1.0, 0.20, 1.95), Vector3(1.55, 0.40, 0.46))
		_box("linen", hub + Vector3(side * 1.0, 0.44, 1.95), Vector3(1.60, 0.10, 0.52))
		_add_support_box(hub + Vector3(side * 1.0, 0.25, 1.95), Vector3(1.60, 0.50, 0.52), 2)
		_add_deck_lamp(hub + Vector3(side * 2.5, 0.0, -2.5))

	for pool in Terrain.TIDE_POOLS:
		for i in range(16):
			var angle := TAU * float(i) / 16.0
			var xz: Vector2 = pool[0] + Vector2(cos(angle), sin(angle)) * pool[1] * 1.05
			var p := Vector3(xz.x, terrain_height_at(xz.x, xz.y) - 0.05, xz.y)
			if not _near_new_walk(p, 1.25):
				_rock(p, rng.randf_range(0.45, 1.25), rng)
		for i in range(5):
			var angle := rng.randf() * TAU
			var dist := rng.randf_range(0.2, 0.72)
			var xz: Vector2 = pool[0] + Vector2(cos(angle), sin(angle)) * pool[1] * dist
			var p := Vector3(xz.x, terrain_height_at(xz.x, xz.y), xz.y)
			if not _near_new_walk(p, 1.2):
				_rock(p, rng.randf_range(0.30, 0.68), rng)


func _add_deck_lamp(at: Vector3) -> void:
	_box("wood", at + Vector3.UP * 0.48, Vector3(0.14, 0.96, 0.14))
	_box("cedar", at + Vector3.UP * 1.04, Vector3(0.24, 0.06, 0.24))
	_box("lantern_glow", at + Vector3.UP * 0.92, Vector3(0.15, 0.18, 0.15))
	_box("cedar", at + Vector3.UP * 0.82, Vector3(0.20, 0.05, 0.20))
	_add_support_box(at + Vector3.UP * 0.56, Vector3(0.24, 1.12, 0.24), 2)


func _footing(at: Vector3, top: float) -> void:
	var bed := terrain_height_at(at.x, at.z)
	if top - bed < 0.16:
		return
	var bottom := bed - 0.40
	var collar := minf(top - 0.05, bed + 0.72)
	_box("stone", Vector3(at.x, (bottom + collar) * 0.5, at.z), Vector3(0.86, collar - bottom, 0.86))
	_add_support_box(Vector3(at.x, (bottom + collar) * 0.5, at.z), Vector3(0.88, collar - bottom, 0.88), 2)
	if top - collar > 0.10:
		_box("palm", Vector3(at.x, (top + collar) * 0.5, at.z), Vector3(0.32, top - collar + 0.08, 0.32))


var _plant_rng: RandomNumberGenerator = null
var _plant_trees: Array[Vector3] = []
var _plant_pt_idx: int = 0
const PLANT_POINTS := [
	Vector2(178.0, 424.0), Vector2(184.0, 442.0), Vector2(198.0, 412.0), Vector2(215.0, 421.0),
	Vector2(228.0, 423.0), Vector2(236.0, 434.0), Vector2(265.0, 435.0), Vector2(272.0, 447.0),
	Vector2(269.0, 464.0), Vector2(260.0, 486.0), Vector2(215.0, 477.0), Vector2(193.0, 482.0),
	Vector2(180.0, 456.0), Vector2(212.0, 443.0), Vector2(235.0, 455.0), Vector2(260.0, 412.0),
	Vector2(226.0, 405.0), Vector2(169.0, 434.0),
]


func _step_plant_pockets(points_per_step: int = 6) -> bool:
	if _plant_rng == null:
		_plant_rng = RandomNumberGenerator.new()
		_plant_rng.seed = 125813
		_plant_trees.clear()
		_plant_pt_idx = 0
	var end_i := mini(_plant_pt_idx + points_per_step, PLANT_POINTS.size())
	while _plant_pt_idx < end_i:
		_plant_pocket_for_point(PLANT_POINTS[_plant_pt_idx], _plant_rng, _plant_trees)
		_plant_pt_idx += 1
	if _plant_pt_idx >= PLANT_POINTS.size():
		_plant_rng = null
		_plant_trees.clear()
		return true
	return false


func _plant_pockets() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 125813
	var tree_positions: Array[Vector3] = []
	for point in PLANT_POINTS:
		_plant_pocket_for_point(point, rng, tree_positions)


func _plant_pocket_for_point(point: Vector2, rng: RandomNumberGenerator, tree_positions: Array[Vector3]) -> void:
	for i in range(4):
		var at: Vector2 = point + Vector2(rng.randf_range(-3.8, 3.8), rng.randf_range(-3.6, 3.6))
		var p := Vector3(at.x, terrain_height_at(at.x, at.y), at.y)
		if p.y < -1.15 or _near_new_walk(p, 2.35) or _in_villa_clearance(at, 2.1):
			continue
		if _near_any(tree_positions, p, 3.1):
			continue
		tree_positions.append(p)
		if i % 3 == 0:
			_coastal_canopy_tree(p, rng.randf_range(3.2, 4.9), rng.randf() * TAU, rng)
		else:
			_palm(p, rng.randf_range(3.8, 6.8), rng.randf() * TAU)
	for i in range(28):
		var at: Vector2 = point + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-5.5, 5.5))
		if _geometry.dry_run:
			if i % 9 == 0:
				rng.randf_range(0.55, 0.95)
				rng.randf()
			else:
				rng.randf_range(0.24, 0.52)
				rng.randf_range(0.08, 0.16)
			continue
		var p := Vector3(at.x, terrain_height_at(at.x, at.y), at.y)
		if p.y < -1.75 or _near_new_walk(p, 0.75) or _in_villa_clearance(at, 0.95):
			continue
		if i % 9 == 0:
			_pandanus_tuft(p, rng.randf_range(0.55, 0.95), rng.randf() * TAU)
		else:
			var height := rng.randf_range(0.24, 0.52)
			var top := p + Vector3.UP * height
			_beam("young_leaf" if i % 2 == 0 else "grass", p - Vector3.UP * 0.04, top, 0.036)
			var fmat := "flower" if i % 3 == 0 else ("flower_gold" if i % 3 == 1 else "flower_white")
			_geometry.begin(fmat)
			_geometry.disc(top, rng.randf_range(0.08, 0.16), 0.056, 6)


func _palm(base: Vector3, height: float, angle: float) -> void:
	var lean := Vector3(cos(angle), 0.0, sin(angle))
	var first := base - Vector3.UP * 0.12
	for i in range(1, 6):
		var t := float(i) / 5.0
		var top := base + Vector3.UP * height * t + lean * height * 0.22 * t * t
		_geometry.begin("palm")
		_geometry.cylinder(first, top, lerpf(0.26, 0.16, t), 8)
		first = top
	for i in range(9):
		var radial := angle + TAU * float(i) / 9.0
		var direction := Vector3(cos(radial), 0.0, sin(radial))
		var width := direction.cross(Vector3.UP)
		var middle := first + direction * (height * 0.30) + Vector3.UP * height * 0.11
		var end := first + direction * (height * 0.56) - Vector3.UP * height * 0.16
		_geometry.begin("frond" if i % 3 else "young_leaf")
		_geometry.add_tri(first, middle + width * 0.36, end)
		_geometry.add_tri(first, end, middle - width * 0.36)
	_add_support_box(base + Vector3.UP * (height * 0.28), Vector3(0.48, height * 0.62, 0.48))


func _coastal_canopy_tree(base: Vector3, height: float, angle: float, rng: RandomNumberGenerator) -> void:
	var fork := base + Vector3(cos(angle) * 0.22, height * 0.48, sin(angle) * 0.22)
	_geometry.begin("wood")
	_geometry.cylinder(base - Vector3.UP * 0.10, fork, 0.22, 7)
	for b in range(3):
		var ba := angle + TAU * float(b) / 3.0 + rng.randf_range(-0.25, 0.25)
		var b_dir := Vector3(cos(ba), 0.0, sin(ba))
		var tip := fork + b_dir * rng.randf_range(0.95, 1.55) + Vector3.UP * (height * rng.randf_range(0.32, 0.46))
		_geometry.begin("wood")
		_geometry.cylinder(fork, tip, 0.13, 6)
		var leaf_mat := "deep_leaf" if b % 2 == 0 else "leaf"
		_geometry.begin(leaf_mat)
		_geometry.disc(tip, rng.randf_range(1.15, 1.55), 0.72, 7)
		_geometry.disc(tip + Vector3.UP * 0.38, rng.randf_range(0.75, 1.05), 0.46, 7)
	_add_support_box(base + Vector3.UP * (height * 0.26), Vector3(0.48, height * 0.54, 0.48))


func _pandanus_tuft(base: Vector3, radius: float, rot: float) -> void:
	for i in range(7):
		var a := rot + TAU * float(i) / 7.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := dir.cross(Vector3.UP)
		var p0 := base + Vector3.UP * 0.05
		var p1 := base + dir * (radius * 0.55) + Vector3.UP * (radius * 0.45)
		var p2 := base + dir * radius + Vector3.UP * (radius * 0.18)
		_geometry.begin("frond" if i % 2 == 0 else "young_leaf")
		_geometry.add_tri(p0, p1 + side * 0.14, p2)
		_geometry.add_tri(p0, p2, p1 - side * 0.14)


func _in_villa_clearance(point: Vector2, extra: float) -> bool:
	for i in range(3):
		var pad: Array = Terrain.PADS[i]
		var offset: Vector2 = (point - pad[0]).abs()
		var radii: Vector2 = pad[1]
		if offset.x <= radii.x + extra and offset.y <= radii.y + extra:
			return true
	return false


func _near_new_walk(at: Vector3, padding: float) -> bool:
	var point := Vector2(at.x, at.z)
	for segment: Dictionary in _segments:
		var a: Vector3 = segment["a"]
		var b: Vector3 = segment["b"]
		var closest := Geometry2D.get_closest_point_to_segment(point, Vector2(a.x, a.z), Vector2(b.x, b.z))
		if point.distance_to(closest) <= float(segment["width"]) * 0.5 + padding:
			return true
	return false


## 为全部 5 条 SeaWalk 环湾栈道生成分片可视化距离剔除的水线石质桥墩与岸端桥台（杜绝远距离孤立立柱）。
func _build_seawalk_footings(cached_footings: Array = []) -> Array:
	var out_rows: Array = []
	if not cached_footings.is_empty():
		var container := Node3D.new()
		container.name = "SeaWalkFootings"
		add_child(container)
		for idx in range(cached_footings.size()):
			var frow := cached_footings[idx] as Dictionary
			var built := frow.get("mesh", null) as ArrayMesh
			if built == null or built.get_surface_count() == 0:
				continue
			var fnames: Array = frow.get("names", [])
			for si in range(mini(built.get_surface_count(), fnames.size())):
				var mk := str(fnames[si])
				if _mats.has(mk):
					built.surface_set_material(si, _mats[mk])
			var mi := MeshInstance3D.new()
			mi.name = "SeaWalkFootings_%d" % idx
			mi.mesh = built
			mi.visibility_range_end = 138.0
			mi.visibility_range_end_margin = 16.0
			if restyle_enabled:
				mi.set_meta("b3_mi_done", true)
				mi.set_meta("b4_done", true)
				mi.set_meta("_batch2_sky_done", true)
			container.add_child(mi)
			out_rows.append({"mesh": built})
		return out_rows
	if layer == null or layer.world == null:
		return out_rows
	var spec: Variant = layer.world.get("spec")
	if spec == null:
		return out_rows
	var bay: Variant = spec.get("bay_layout")
	if not (bay is Dictionary):
		return out_rows
	var sw_raw: Variant = (bay as Dictionary).get("sea_walk", {})
	if not (sw_raw is Dictionary):
		return out_rows
	var routes: Array = (sw_raw as Dictionary).get("routes", [])
	if routes.is_empty():
		return out_rows

	var container := Node3D.new()
	container.name = "SeaWalkFootings"
	add_child(container)

	var pier_positions: Array[Vector3] = []
	var abutment_positions: Array[Vector3] = []
	var chunk_buckets: Dictionary = {}

	for r in routes:
		if not (r is Dictionary):
			continue
		var pts: Array = (r as Dictionary).get("points", [])
		if pts.size() < 2:
			continue
		var p_first: Vector3 = _to_v3(pts[0]) - Vector3(0.0, 2.4, 0.0)
		var p_last: Vector3 = _to_v3(pts[pts.size() - 1]) - Vector3(0.0, 2.4, 0.0)
		var dir0: Vector3 = ((_to_v3(pts[1]) - _to_v3(pts[0])) * Vector3(1, 0, 1)).normalized()
		var dir1: Vector3 = ((_to_v3(pts[pts.size() - 1]) - _to_v3(pts[pts.size() - 2])) * Vector3(1, 0, 1)).normalized()
		_maybe_add_shore_abutment_chunked(chunk_buckets, abutment_positions, p_first, dir0)
		_maybe_add_shore_abutment_chunked(chunk_buckets, abutment_positions, p_last, dir1)

		var accum: float = 0.0
		var next_pier: float = 7.0
		for i in range(pts.size() - 1):
			var a: Vector3 = _to_v3(pts[i]) - Vector3(0.0, 2.4, 0.0)
			var b: Vector3 = _to_v3(pts[i + 1]) - Vector3(0.0, 2.4, 0.0)
			var seg_len: float = a.distance_to(b)
			if seg_len < 0.05:
				continue
			var tang: Vector3 = ((b - a) * Vector3(1, 0, 1)).normalized()
			var right: Vector3 = tang.cross(Vector3.UP).normalized()
			while next_pier <= accum + seg_len:
				var t: float = clampf((next_pier - accum) / seg_len, 0.0, 1.0)
				var p: Vector3 = a.lerp(b, t)
				_add_seawalk_pier_pair_chunked(chunk_buckets, pier_positions, p, right)
				next_pier += 14.0
			accum += seg_len

	var idx := 0
	for ck: Vector2i in chunk_buckets.keys():
		var ml: RefCounted = chunk_buckets[ck]
		var built: ArrayMesh = ml.build(_mats)
		if built == null or built.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "SeaWalkFootings_%d" % idx
		idx += 1
		mi.mesh = built
		# 匹配流式 Cell 可见范围，防止远端桥面卸载后露出水下光杆桩柱
		mi.visibility_range_end = 138.0
		mi.visibility_range_end_margin = 16.0
		if restyle_enabled:
			mi.set_meta("b3_mi_done", true)
			mi.set_meta("b4_done", true)
			mi.set_meta("_batch2_sky_done", true)
		container.add_child(mi)
		out_rows.append({"mesh": built})
	return out_rows


func _footing_bucket(buckets: Dictionary, p: Vector3) -> RefCounted:
	var ck := Vector2i(int(floor(p.x / 36.0)), int(floor(p.z / 36.0)))
	if not buckets.has(ck):
		buckets[ck] = MeshLib.new()
	return buckets[ck]


func _to_v3(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() >= 3:
		var arr: Array = v
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO


func _near_any(list: Array[Vector3], p: Vector3, min_d: float) -> bool:
	var p2 := Vector2(p.x, p.z)
	for q in list:
		if p2.distance_to(Vector2(q.x, q.z)) < min_d:
			return true
	return false


func _maybe_add_shore_abutment_chunked(buckets: Dictionary, cache: Array[Vector3], p: Vector3, tangent: Vector3) -> void:
	if tangent.length_squared() < 0.01 or _near_any(cache, p, 3.0):
		return
	var gh: float = _terrain_h(p.x, p.z)
	if absf(p.y - gh) > 2.2 and gh < -1.8:
		return
	cache.append(p)
	var ml: RefCounted = _footing_bucket(buckets, p)
	var right: Vector3 = tangent.cross(Vector3.UP).normalized()
	var frame := Basis(right, Vector3.UP, tangent)
	var top_y: float = p.y - 0.08
	var bot_y: float = minf(top_y, gh) - 0.45
	var h: float = maxf(0.45, top_y - bot_y)
	ml.begin("stone")
	ml.box(Transform3D(frame, Vector3(p.x, (top_y + bot_y) * 0.5, p.z)), Vector3(5.0, h, 2.2))
	ml.begin("light_rock")
	for side in [-2.42, 2.42]:
		var wp: Vector3 = p + right * side
		ml.box(Transform3D(frame, Vector3(wp.x, (top_y + 0.36 + bot_y) * 0.5, wp.z)), Vector3(0.44, top_y + 0.36 - bot_y, 2.3))


func _add_seawalk_pier_pair_chunked(buckets: Dictionary, cache: Array[Vector3], p: Vector3, right: Vector3) -> void:
	if right.length_squared() < 0.01 or _near_any(cache, p, 4.5):
		return
	cache.append(p)
	var ml: RefCounted = _footing_bucket(buckets, p)
	for side in [-1.85, 1.85]:
		var pp: Vector3 = p + right * side
		var gh: float = _terrain_h(pp.x, pp.z)
		var deck_under: float = p.y - 0.14
		if deck_under - gh < 0.35:
			continue
		var foot_bot: float = gh - 0.48
		if gh < -1.95:
			var sub_top: float = minf(deck_under - 0.08, -2.05)
			var sub_h: float = maxf(0.35, sub_top - foot_bot)
			ml.begin("rock")
			ml.box(Transform3D(Basis.IDENTITY, Vector3(pp.x, (foot_bot + sub_top) * 0.5, pp.z)), Vector3(0.96, sub_h, 0.96))
			ml.begin("light_rock")
			var col_y: float = clampf(-2.35, foot_bot + 0.22, deck_under - 0.12)
			ml.box(Transform3D(Basis.IDENTITY, Vector3(pp.x, col_y, pp.z)), Vector3(0.84, 0.34, 0.84))
		if deck_under > foot_bot + 0.25:
			ml.begin("stone")
			ml.box(Transform3D(Basis.IDENTITY, Vector3(pp.x, (foot_bot + deck_under) * 0.5, pp.z)), Vector3(0.56, deck_under - foot_bot, 0.56))


func _collect_coral_road_roots() -> Array[Node]:
	var roots: Array[Node] = []
	if layer == null:
		return roots
	var strm: Node = layer.stream
	if strm != null:
		for cpath in CORAL_CELL_PATHS:
			var cell: Node = strm.get_node_or_null(cpath)
			if cell != null:
				roots.append(cell)
		for extra_p in ["Cell_3_6", "DistantWorld/Far_3_6"]:
			var ex: Node = strm.get_node_or_null(extra_p)
			if ex != null:
				roots.append(ex)
	if layer.world != null:
		const SKIP_SCAN := {
			"WorldStream": true, "DistantWorld": true, "RenewalLayer": true,
			"HaienPark": true, "AncientBazaar": true, "CoralLandscape": true,
			"VoxelArea": true, "CastleHub": true, "GrandObservatoryTower": true,
			"SkyIsland": true, "FairyNaturePark": true, "SkyExpansion": true,
			"ShanhaiStarWheel": true,
		}
		for ch in layer.world.get_children():
			if SKIP_SCAN.has(str(ch.name)):
				continue
			roots.append(ch)
	return roots


var _road_hide_roots: Array[Node] = []
var _road_hide_idx: int = 0
var _road_hide_found: bool = false


func _step_hide_retired_coral_roads() -> bool:
	if layer == null or layer.world == null:
		return true
	if _road_hide_roots.is_empty():
		_hide_legacy_world_props()
		if _retired_roads_hidden:
			return true
		_road_hide_roots = _collect_coral_road_roots()
		_road_hide_idx = 0
		_road_hide_found = false
	var step_end := mini(_road_hide_idx + 3, _road_hide_roots.size())
	while _road_hide_idx < step_end:
		var rroot := _road_hide_roots[_road_hide_idx]
		_road_hide_idx += 1
		if not is_instance_valid(rroot):
			continue
		for node in rroot.find_children("Paving_3_6", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null:
				continue
			_road_hide_found = true
			var wa := mi.global_transform * mi.get_aabb()
			if wa.position.x >= 175.0 and wa.end.x <= 275.0 and wa.position.z >= 415.0 and wa.end.z <= 485.0 and wa.end.y <= 1.25:
				mi.visible = false
				mi.set_meta("b3_mi_done", true)
				hidden_instances += 1
		for rr in rroot.find_children("Road*", "StaticBody3D", true, false):
			var body := rr as StaticBody3D
			if body == null:
				continue
			for cs_node in body.get_children():
				var cs := cs_node as CollisionShape3D
				if cs == null or cs.disabled or cs.shape == null:
					continue
				var gp := cs.global_position
				if gp.x >= 182.0 and gp.x <= 268.0 and gp.z >= 418.0 and gp.z <= 478.0 and gp.y <= 1.25:
					cs.set_deferred("disabled", true)
					cleared_shapes += 1
	if _road_hide_idx >= _road_hide_roots.size():
		if _road_hide_found:
			_retired_roads_hidden = true
		_road_hide_roots.clear()
		return true
	return false


func _hide_retired_coral_roads() -> void:
	if layer == null or layer.world == null:
		return
	_hide_legacy_world_props()
	if _retired_roads_hidden:
		return
	var found_road := false
	for rroot in _collect_coral_road_roots():
		for node in rroot.find_children("Paving_3_6", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null:
				continue
			found_road = true
			var wa := mi.global_transform * mi.get_aabb()
			if wa.position.x >= 175.0 and wa.end.x <= 275.0 and wa.position.z >= 415.0 and wa.end.z <= 485.0 and wa.end.y <= 1.25:
				mi.visible = false
				mi.set_meta("b3_mi_done", true)
				hidden_instances += 1
		for rr in rroot.find_children("Road*", "StaticBody3D", true, false):
			var body := rr as StaticBody3D
			if body == null:
				continue
			for cs_node in body.get_children():
				var cs := cs_node as CollisionShape3D
				if cs == null or cs.disabled or cs.shape == null:
					continue
				var gp := cs.global_position
				if gp.x >= 182.0 and gp.x <= 268.0 and gp.z >= 418.0 and gp.z <= 478.0 and gp.y <= 1.25:
					cs.set_deferred("disabled", true)
					cleared_shapes += 1
	if found_road:
		_retired_roads_hidden = true


func _hide_legacy_world_props() -> void:
	if _legacy_props_hidden:
		return
	var root := layer.get_parent() if layer != null else null
	if root == null:
		return
	_legacy_props_hidden = true
	for ch in root.get_children():
		if ch == layer or ch == layer.world or ch is CharacterBody3D or ch is Camera3D:
			continue
		var cname := String(ch.name).to_lower()
		if cname.contains("terrain") or cname.contains("ocean") or cname.contains("water"):
			continue
		for target in ch.find_children("*", "Node", true, false):
			var nm := String(target.name)
			if nm == "C110_GLASS_CORAL" or nm == "Workshop_coral":
				if target is Node3D:
					(target as Node3D).visible = false
				for cs in target.find_children("*", "CollisionShape3D", true, false):
					(cs as CollisionShape3D).set_deferred("disabled", true)
				continue
			if target is MeshInstance3D:
				var mi := target as MeshInstance3D
				if not mi.visible or mi.mesh == null:
					continue
				var wp := (mi.global_transform * mi.get_aabb()).get_center()
				if wp.x >= 165.0 and wp.x <= 295.0 and wp.z >= 412.0 and wp.z <= 490.0 and wp.y >= -1.5 and wp.y <= 12.0:
					mi.visible = false
					hidden_instances += 1
			elif target is CollisionShape3D:
				var cs := target as CollisionShape3D
				if cs.disabled:
					continue
				var p := cs.global_position
				if p.x >= 165.0 and p.x <= 295.0 and p.z >= 412.0 and p.z <= 490.0 and p.y >= -1.5 and p.y <= 12.0:
					cs.set_deferred("disabled", true)
					cleared_shapes += 1


func _on_dispatch_cell(_cell: Node, _info: Dictionary) -> void:
	_sync_cells()


func _process(delta: float) -> void:
	_scan_in -= delta
	if _scan_in <= 0.0:
		_scan_in = 3.0
		_hide_retired_coral_roads()
		if layer == null or layer.get("stream_dispatcher") == null:
			_sync_cells()


func _find_island_arch() -> Node:
	if layer != null:
		var direct: Variant = layer.get("island_arch_rebuild")
		if direct is Node and is_instance_valid(direct):
			return direct as Node
		var on_layer := layer.get_node_or_null("IslandArchRebuild")
		if on_layer != null:
			return on_layer
		var w: Variant = layer.get("world")
		if w is Node and is_instance_valid(w):
			var on_world := (w as Node).get_node_or_null("IslandArchRebuild")
			if on_world != null:
				return on_world
	if is_inside_tree():
		var tree := get_tree()
		if tree != null:
			return tree.get_first_node_in_group("island_arch_rebuild")
	return null


func _sync_single_cell(cell: Node, iar: Node, is_far: bool) -> bool:
	var pass_tag: String = "b4" if cell.has_meta("b4_cell_done") else ("b3" if cell.has_meta("b3_cell_done") else "raw")
	var already_orig: bool = cell.has_meta("coral_orig_done")
	var cc: int = cell.get_child_count()
	if already_orig and str(cell.get_meta("coral_last_tag", "")) == pass_tag and int(cell.get_meta("coral_last_cc", -1)) == cc:
		return false
	# 对全 6 个 Coral 区域流式 Cell & Far_Cell 均执行旧物件清理，并早于 coral_art_checked 标记。
	if iar != null and iar.has_method("strip_cell"):
		var st: Dictionary = iar.call("strip_cell", cell, is_far)
		hidden_instances += int(st.get("removed_inst", 0))
		cleared_shapes += int(st.get("disabled_col", 0))
	var stripped_crowns: Array[Vector2] = []
	for m in cell.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi: MultiMeshInstance3D = m as MultiMeshInstance3D
		if mmi == null:
			continue
		var m_tag: String = str(mmi.get_meta("coral_clean_tag", ""))
		if m_tag == pass_tag and already_orig:
			continue
		mmi.set_meta("coral_art_checked", true)
		mmi.set_meta("coral_clean_tag", pass_tag)
		_filter_batch(mmi, stripped_crowns)
	if not is_far:
		_disable_coral_legacy_colliders(cell, stripped_crowns)
	if not stripped_crowns.is_empty():
		hidden_instances += SiteClear.strip_trunks_near_points(cell, stripped_crowns, 1.35)
	cell.set_meta("coral_orig_done", true)
	cell.set_meta("coral_last_tag", pass_tag)
	cell.set_meta("coral_last_cc", cc)
	return true


func _sync_cells() -> void:
	if layer == null:
		return
	var stream: Node = layer.stream
	if stream == null:
		return
	var iar: Node = _find_island_arch()
	for cpath in CORAL_CELL_PATHS:
		var cell: Node = stream.get_node_or_null(cpath)
		if cell == null:
			continue
		_sync_single_cell(cell, iar, cpath.begins_with("DistantWorld/"))


func _is_coral_bay_floating_junk(wp: Vector3, bot: float, sz: Vector3, col: Color, gh: float) -> bool:
	if wp.x < 152.0 or wp.x > 304.0 or wp.z < 394.0 or wp.z > 504.0:
		return false
	if _near_seawalk(wp, 4.6, 3.8):
		return false
	if gh >= -2.45 or wp.y >= 0.25:
		return false
	if SiteClear.is_coral_reef_flora(wp.y, gh, col, sz) or SiteClear.is_balustrade_or_sign_piece(col, sz):
		return false
	if sz.x >= 3.0 and sz.z >= 3.0 and sz.y <= 0.45:
		return false
	if bot - gh > 0.08:
		return true
	if gh < -2.75 and bot <= -2.35 and SiteClear.is_vegetation_instance("", col, sz):
		return true
	return false


func _is_retired_coral_surface_prop(wp: Vector3, sz: Vector3, col: Color, node_name: String) -> bool:
	var point := Vector2(wp.x, wp.z)
	var radial := Terrain.shore_radius(point)
	if radial >= 1.18:
		return false
	if _near_seawalk(wp, 4.6, 3.8):
		return false
	var low := node_name.to_lower()
	if low.begins_with("terrain") or low.begins_with("farstrata") or low.contains("roadrebuild"):
		return false
	if SiteClear.is_coral_reef_flora(wp.y, _terrain_fast(wp.x, wp.z), col, sz):
		return false
	# 清除扩建新岛陆面及浅湾内遗留方块树冠、黑褐高柱 (如 10m 765745 柱)、踏步石板 (f5ebd6) 及矮桩
	if wp.y >= -2.30 and wp.y <= 14.5:
		if SiteClear.is_vegetation_instance(node_name, col, sz) or SiteClear.is_tree_trunk(col, sz) or SiteClear.is_bark_color(col):
			return true
		if col.to_html(false).to_lower() == "765745" and sz.y >= 1.4:
			return true
		if col.to_html(false).to_lower() == "f5ebd6" and maxf(sz.x, sz.z) >= 1.2 and sz.y <= 0.65:
			return true
		if wp.y >= -2.20 and maxf(sz.x, sz.z) <= 18.0 and sz.y <= 13.5:
			return true
	return false


func _on_coral_stone_path(wp: Vector3, sz: Vector3) -> bool:
	var p2 := Vector2(wp.x, wp.z)
	var segs: Array = [
		[Vector2(225.0, 474.0), Vector2(225.0, 459.0), 2.3, -0.60, 0.80],
		[Vector2(225.0, 459.0), Vector2(222.0, 434.0), 1.4, 0.80, -0.20],
	]
	for s in segs:
		var a2: Vector2 = s[0]
		var b2: Vector2 = s[1]
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(p2, a2, b2)
		if p2.distance_to(near) <= float(s[2]) + 0.72:
			var t: float = clampf(a2.distance_to(near) / maxf(0.001, a2.distance_to(b2)), 0.0, 1.0)
			var ry: float = lerpf(float(s[3]), float(s[4]), t)
			if wp.y + sz.y * 0.5 >= ry - 0.15 and wp.y - sz.y * 0.5 <= ry + 3.2:
				return true
	return false


func _filter_batch(node: MultiMeshInstance3D, stripped_crowns: Array[Vector2] = []) -> void:
	var source := node.multimesh
	if source == null or source.mesh == null or source.instance_count == 0:
		return
	var node_name: String = str(node.name)
	var nlow := node_name.to_lower()
	if nlow.begins_with("terrain") or nlow.begins_with("farstrata") or nlow.contains("roadrebuild"):
		return
	if not source.has_meta("_renewal_cpu_buffer") and not source.resource_path.begins_with(SiteClear.STREAM_SCENES):
		return
	var aabb := source.mesh.get_aabb()
	var in_range := Rect2(142.0, 388.0, 175.0, 130.0)
	var buf: PackedFloat32Array = SiteClear.get_valid_buffer(source, false)
	if buf.is_empty():
		return
	var gxf: Transform3D = node.global_transform
	var keep := PackedInt32Array()
	for i in range(source.instance_count):
		var local := SiteClear.get_instance_xf(source, buf, i)
		var wxf: Transform3D = gxf * local
		var wp: Vector3 = wxf.origin
		var point := Vector2(wp.x, wp.z)
		if not in_range.has_point(point):
			keep.append(i)
			continue
		var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
		var sz := Vector3(aabb.size.x * sc.x, aabb.size.y * sc.y, aabb.size.z * sc.z)
		var col: Color = SiteClear.get_instance_col(source, buf, i)
		var gh: float = _terrain_h(wp.x, wp.z)
		var is_veg := SiteClear.is_vegetation_instance(node_name, col, sz) or SiteClear.is_tree_trunk(col, sz) or SiteClear.is_bark_color(col)
		if is_veg and not SiteClear.is_coral_reef_flora(wp.y, gh, col, sz):
			if sz.y >= 0.45:
				stripped_crowns.append(Vector2(wp.x, wp.z))
			continue
		if _is_coral_bay_floating_junk(wp, wp.y - sz.y * 0.5, sz, col, gh):
			continue
		if _is_retired_coral_surface_prop(wp, sz, col, node_name):
			if sz.y >= 0.45:
				stripped_crowns.append(Vector2(wp.x, wp.z))
			continue
		keep.append(i)
	if keep.size() == source.instance_count:
		return
	var res: Dictionary = SiteClear.apply_mmi_edits(node, keep, {}, false, source.custom_aabb if source.custom_aabb.size != Vector3.ZERO else node.get_aabb())
	hidden_instances += int(res.get("removed", 0))
	if keep.is_empty():
		node.hide()


func _disable_coral_legacy_colliders(cell: Node, crowns: Array[Vector2]) -> void:
	for node in cell.find_children("*", "CollisionShape3D", true, false):
		var shape := node as CollisionShape3D
		if shape == null or shape.disabled or shape.shape == null:
			continue
		var parent := shape.get_parent()
		if not (parent is StaticBody3D):
			continue
		var pnorm := String(parent.name).to_lower()
		if pnorm.begins_with("terrain") or pnorm.contains("road") or pnorm.contains("coral") or pnorm.contains("seawalk"):
			continue
		var p := shape.global_position
		if p.x < 146.0 or p.x > 304.0 or p.z < 394.0 or p.z > 502.0:
			continue
		# SeaWalk 登岛台下方原版体素台阶碰撞由平滑斜坡接管
		if absf(p.x - 225.0) <= 4.5 and p.z >= 462.0 and p.z <= 470.5 and p.y >= -1.0 and p.y <= 1.25:
			shape.set_deferred("disabled", true)
			cleared_shapes += 1
			continue
		if _near_seawalk(p, 4.6, 3.8):
			continue
		var point := Vector2(p.x, p.z)
		var radial := Terrain.shore_radius(point)
		if radial < 1.15 and p.y >= -2.35 and p.y <= 14.5:
			if shape.shape is BoxShape3D:
				var size: Vector3 = (shape.shape as BoxShape3D).size
				if size.x <= 18.0 and size.z <= 18.0 and size.y <= 13.5:
					shape.set_deferred("disabled", true)
					cleared_shapes += 1
					continue
			for crown in crowns:
				if crown.distance_to(point) <= 1.35:
					shape.set_deferred("disabled", true)
					cleared_shapes += 1
					break
