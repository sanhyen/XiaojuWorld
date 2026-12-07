extends RefCounted
## 沧溟上元海滨古坊市 V5 · 6×8 共 48 分桶与昼古港/夜灯市分阶材质库
## 核心改进：
##   1) 晴昼时，窗纸、灯笼、戏台彩灯自发光严格清零（0.0），保证白天走入就是纯正中国古代海港市镇；
##   2) 入夜与暮色时，仅点亮窗纸微光、酒楼朱红纱灯与灯铺/鱼灯队花灯，建筑墙瓦 emit_night 严格为 0.0；
##   3) 新增海街木板（timber_sea_plank）、青石滴水沟（stone_gutter）、祥云木雕（wood_cloud_carving）、格扇门（geshan_door）；
##   4) 分桶扩展至 X∈[-76,+134]（6 格 × 35m）、Z∈[155,415]（8 格 × 32.5m），每桶有效动态点光 <= 4 盏。

const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const MeshLibBase = preload("res://scripts/renewal/mesh_lib.gd")


class BazaarMeshLib extends MeshLibBase:
	func add_tri(a: Vector3, b: Vector3, c: Vector3, uv_scale: float = 1.0) -> void:
		var n := (c - a).cross(b - a)
		if n.length_squared() < 1e-12:
			return
		n = n.normalized()
		var st := _st()
		st.set_normal(n)
		st.set_uv(Vector2(a.x, a.z) * uv_scale)
		st.add_vertex(a)
		st.set_normal(n)
		st.set_uv(Vector2(b.x, b.z) * uv_scale)
		st.add_vertex(b)
		st.set_normal(n)
		st.set_uv(Vector2(c.x, c.z) * uv_scale)
		st.add_vertex(c)


class ZonedMeshLib extends BazaarMeshLib:
	const NX := 10
	const NZ := 10
	const X_START := -300.0
	const STEP_X := 43.5
	const Z_START := 154.0
	const STEP_Z := 42.0
	var zones: Dictionary = {}
	var _mat_key: String = "default"

	func _init() -> void:
		for ix in range(NX):
			for iz in range(NZ):
				zones["BKT_%d_%d" % [ix, iz]] = BazaarMeshLib.new()

	func begin(mat_key: String) -> void:
		_mat_key = mat_key

	func _zone_for(p: Vector3) -> String:
		var ix := clampi(int(floorf((p.x - X_START) / STEP_X)), 0, NX - 1)
		var iz := clampi(int(floorf((p.z - Z_START) / STEP_Z)), 0, NZ - 1)
		return "BKT_%d_%d" % [ix, iz]

	func box(xf: Transform3D, size: Vector3, uv_scale: float = 1.0) -> void:
		var mb: MeshLibBase = zones[_zone_for(xf.origin)]
		mb.begin(_mat_key)
		mb.box(xf, size, uv_scale)

	func beam(a: Vector3, b: Vector3, thickness: float, up_hint: Vector3 = Vector3.UP, uv_scale: float = 1.0) -> void:
		var mb: MeshLibBase = zones[_zone_for((a + b) * 0.5)]
		mb.begin(_mat_key)
		mb.beam(a, b, thickness, up_hint, uv_scale)

	func cylinder(a: Vector3, b: Vector3, rad: float, segs: int = 8, capped: bool = true) -> void:
		var mb: MeshLibBase = zones[_zone_for((a + b) * 0.5)]
		mb.begin(_mat_key)
		mb.cylinder(a, b, rad, segs, capped)

	func build_zones(mat_lib: Dictionary) -> Dictionary:
		var out: Dictionary = {}
		for k in zones.keys():
			var mb: MeshLibBase = zones[k]
			var built: ArrayMesh = mb.build(mat_lib)
			if built != null and built.get_surface_count() > 0:
				out[k] = built
		return out


var mats: Dictionary = {}
var _window_warm_mat: ShaderMaterial
var _lantern_warm_mat: StandardMaterial3D
var _lantern_red_mat: StandardMaterial3D
var _lantern_riddle_mat: StandardMaterial3D
var _lotus_glow_mat: StandardMaterial3D
var _spark_gold_mat: StandardMaterial3D
var _sky_lantern_mat: StandardMaterial3D
var _stage_glow_mat: StandardMaterial3D


var _mat_build_started: bool = false
var _mat_build_done: bool = false
var _mat_build_keys: Array = []
var _mat_build_idx: int = 0
var _baz_defs_cache: Dictionary = {}


func _get_baz_defs() -> Dictionary:
	if not _baz_defs_cache.is_empty():
		return _baz_defs_cache
	_baz_defs_cache = {
		"stone_plaza": ["bazaar/stone_wet_slab.png", "bazaar/stone_tide_base.png", Color(0.84, 0.85, 0.82), 0.72, 0.88, 0.14],
		"stone_street": ["bazaar/stone_wet_slab.png", "bazaar/stone_tide_base.png", Color(0.82, 0.85, 0.86), 0.65, 0.86, 0.14],
		"stone_gutter": ["bazaar/stone_gutter.png", "bazaar/stone_tide_base.png", Color(0.76, 0.82, 0.84), 1.40, 0.82, 0.18],
		"stone_dark": ["bazaar/stone_tide_base.png", "yuushya/stone_material.png", Color(0.60, 0.65, 0.65), 1.30, 0.90, 0.12],
		"stone_tide": ["bazaar/stone_tide_base.png", "bazaar/stone_tide_base.png", Color("#596A68").lightened(0.28), 1.25, 0.88, 0.14],
		"stone_wet": ["bazaar/stone_tide_base.png", "bazaar/stone_wet_slab.png", Color("#596A68").darkened(0.18), 1.10, 0.78, 0.22],
		"stone_plinth": ["yuushya/pale_stone.png", "yuushya/smooth_sandstone.png", Color(0.86, 0.84, 0.79), 1.25, 0.86, 0.14],
		"rammed_earth": ["yuushya/smooth_sandstone.png", "yuushya/smooth_sandstone.png", Color("#D2C2A2"), 0.85, 0.92, 0.08],
		"roof_tile": ["bazaar/tile_qinghui.png", "bazaar/tile_qinghui.png", Color("#46565B").lightened(0.45), 0.95, 0.86, 0.14],
		"timber_red": ["bazaar/lacquer_vermilion.png", "bazaar/lacquer_vermilion.png", Color("#8E3B2E").lightened(0.24), 1.20, 0.82, 0.14],
		"timber_dark": ["bazaar/wood_darkbrown.png", "bazaar/wood_darkbrown.png", Color("#624333").lightened(0.62), 1.20, 0.85, 0.14],
		"timber_old": ["bazaar/wood_weathered.png", "bazaar/wood_weathered.png", Color("#624333").lightened(0.66), 1.20, 0.85, 0.14],
		"timber_warm": ["yuushya/oak_planks_warm.png", "yuushya/birch_planks_warm.png", Color("#8F6748").lightened(0.22), 1.25, 0.84, 0.14],
		"timber_sea_plank": ["bazaar/timber_sea_planks.png", "bazaar/wood_weathered.png", Color(0.92, 0.87, 0.80), 0.72, 0.88, 0.12],
		"wood_cloud_carving": ["bazaar/wood_cloud_carving.png", "bazaar/wood_darkbrown.png", Color(0.92, 0.86, 0.78), 1.25, 0.84, 0.14],
		"geshan_door": ["bazaar/geshan_door.png", "bazaar/wood_weathered.png", Color(0.92, 0.88, 0.82), 1.00, 0.86, 0.12],
		"wall_plaster": ["bazaar/plaster_lime_white.png", "bazaar/plaster_lime_white.png", Color("#C8BBA3").lightened(0.14), 1.20, 0.91, 0.06],
		"wall_brick": ["bazaar/wall_qingzhuan.png", "bazaar/stone_tide_base.png", Color(0.86, 0.89, 0.90), 1.25, 0.89, 0.12],
		"mural_caihui": ["bazaar/mural_caihui.png", "bazaar/wood_darkbrown.png", Color(0.92, 0.88, 0.82), 1.0, 0.84, 0.14],
		"gold_bronze": ["bazaar/bronze_patina.png", "bazaar/bronze_patina.png", Color(0.90, 0.78, 0.46), 1.20, 0.80, 0.18],
		"celadon": ["yuushya/tile_verdigris.png", "yuushya/tile_verdigris.png", Color(0.62, 0.82, 0.76), 1.20, 0.80, 0.18],
		"bamboo_green": ["bazaar/bamboo_weave.png", "bazaar/bamboo_weave.png", Color(0.84, 0.78, 0.58), 1.25, 0.88, 0.12],
		"silk_red": ["bazaar/cloth_crimson.png", "bazaar/cloth_crimson.png", Color("#AA4937").lightened(0.28), 1.25, 0.88, 0.10],
		"silk_ochre": ["bazaar/cloth_ochre.png", "bazaar/cloth_ochre.png", Color("#A36949").lightened(0.28), 1.25, 0.88, 0.10],
		"silk_gold": ["bazaar/cloth_ochre.png", "bazaar/cloth_ivory.png", Color("#E8D7AB"), 1.25, 0.88, 0.10],
		"silk_teal": ["bazaar/cloth_indigo.png", "bazaar/cloth_indigo.png", Color("#344D65").lightened(0.32), 1.25, 0.88, 0.10],
		"silk_indigo": ["bazaar/cloth_indigo.png", "bazaar/cloth_indigo.png", Color("#344D65").lightened(0.28), 1.25, 0.88, 0.10],
		"cloth_ivory": ["bazaar/cloth_ivory.png", "bazaar/cloth_ivory.png", Color("#E8D7AB"), 1.25, 0.88, 0.10],
		"shop_floor_wood": ["yuushya/floor_oak.png", "bazaar/wood_weathered.png", Color(0.76, 0.62, 0.46), 1.25, 0.86, 0.12],
		"shop_wall_warm": ["yuushya/cream_plaster.png", "bazaar/wood_weathered.png", Color("#E6D8BF"), 1.20, 0.90, 0.10],
		"opera_backdrop": ["bazaar/cloth_ochre.png", "bazaar/cloth_crimson.png", Color("#C89B62"), 1.15, 0.88, 0.10],
		# V8: Repair all 9 previously missing material keys (eliminating blank-white surfaces)
		"wood_floor": ["yuushya/floor_oak.png", "yuushya/oak_planks_warm.png", Color(0.84, 0.69, 0.52), 1.15, 0.85, 0.12],
		"stone_slab": ["bazaar/stone_wet_slab.png", "bazaar/stone_tide_base.png", Color(0.84, 0.86, 0.85), 0.72, 0.86, 0.14],
		"wall_qingzhuan": ["bazaar/wall_qingzhuan.png", "bazaar/stone_tide_base.png", Color(0.84, 0.87, 0.89), 1.25, 0.89, 0.12],
		"roof_brick_eave": ["bazaar/wall_qingzhuan.png", "bazaar/tile_qinghui.png", Color(0.72, 0.64, 0.60), 1.15, 0.88, 0.12],
		"cloth_crimson": ["bazaar/cloth_crimson.png", "bazaar/cloth_crimson.png", Color("#B64A38").lightened(0.24), 1.25, 0.88, 0.10],
		"cloth_indigo": ["bazaar/cloth_indigo.png", "bazaar/cloth_indigo.png", Color("#344D65").lightened(0.30), 1.25, 0.88, 0.10],
		"cloth_ochre": ["bazaar/cloth_ochre.png", "bazaar/cloth_ochre.png", Color("#C48A4D").lightened(0.18), 1.25, 0.88, 0.10],
		"plaster_white": ["yuushya/pale_stone.png", "yuushya/smooth_sandstone.png", Color("#EDE6D8"), 1.15, 0.88, 0.10],
		"lacquer_red": ["bazaar/lacquer_vermilion.png", "bazaar/lacquer_vermilion.png", Color("#983A2C").lightened(0.22), 1.20, 0.82, 0.14],
		# V8: Multi-palette ancient architectural differentiation (zero daytime emission, matte mobile-safe)
		"roof_tile_glaze_green": ["yuushya/tile_verdigris.png", "bazaar/tile_qinghui.png", Color("#4B7A6F").lightened(0.16), 1.05, 0.82, 0.16],
		"roof_tile_warm_clay": ["yuushya/scarlet_tiles.png", "bazaar/roof_coastal_tile.png", Color("#9A5B47").lightened(0.18), 1.05, 0.86, 0.12],
		"wall_plaster_warm": ["yuushya/cream_plaster.png", "yuushya/smooth_sandstone.png", Color("#DFC8A6"), 1.15, 0.91, 0.08],
		"wall_timber_board": ["yuushya/spruce_planks_warm.png", "bazaar/wood_darkbrown.png", Color("#7C563C").lightened(0.24), 1.20, 0.86, 0.12],
		"timber_cedar": ["yuushya/birch_planks_warm.png", "yuushya/oak_planks_warm.png", Color("#B28458"), 1.20, 0.84, 0.12],
		"timber_bamboo_jade": ["bazaar/bamboo_weave.png", "yuushya/tile_verdigris.png", Color("#5B876C"), 1.20, 0.85, 0.12],
		"screen_lattice": ["bazaar/geshan_door.png", "bazaar/wood_cloud_carving.png", Color("#8A6240").lightened(0.18), 1.15, 0.85, 0.12],
	}
	return _baz_defs_cache


func step_build_all(batch_size: int = 5) -> bool:
	if _mat_build_done:
		return true
	var restyle_off := OS.get_cmdline_user_args().has("--restyle=0")
	if restyle_off:
		build_all()
		_mat_build_done = true
		return true
	if not _mat_build_started:
		_mat_build_started = true
		_mat_build_keys = _get_baz_defs().keys()
		_mat_build_idx = 0
	var defs := _get_baz_defs()
	if _mat_build_idx < _mat_build_keys.size():
		var end_i := mini(_mat_build_idx + batch_size, _mat_build_keys.size())
		while _mat_build_idx < end_i:
			var k := str(_mat_build_keys[_mat_build_idx])
			var d: Array = defs[k]
			mats[k] = MCTex.get_cached_arch_mat("bazaarV5_" + k, {
				"tex": d[0], "cap_tex": d[1], "cap_axis_mode": 0,
				"tint": d[2], "scale": d[3], "metallic": 0.0, "rough": d[4], "spec": d[5],
				"emit": 0.0, "emit_night": 0.0,
				"space_mode": 1, "damp_mode": 0, "nocull": true,
			})
			_mat_build_idx += 1
		return false
	_window_warm_mat = MCTex.get_cached_arch_mat("bazaarV5_win_warm", {
		"tex": "bazaar/paper_window.png", "cap_tex": "bazaar/paper_lantern.png", "cap_axis_mode": 0,
		"tint": Color(0.96, 0.90, 0.76), "scale": 1.10, "metallic": 0.0, "rough": 0.85, "spec": 0.12,
		"emit": 0.0, "emit_night": 0.96, "emit_col": Color(1.0, 0.76, 0.38),
		"space_mode": 1, "damp_mode": 0, "nocull": true,
	})
	mats["window_warm"] = _window_warm_mat
	_finish_lanterns()
	_mat_build_done = true
	return true


func _finish_lanterns() -> void:
	# All lanterns start at 0.0 daytime emission (authentic daytime seaport -> luminous night lantern fair!)
	_lantern_warm_mat = _emissive_mat(Color("#f5e5c2"), Color("#ffb64a"), 0.0, true)
	_lantern_red_mat = _emissive_mat(Color("#c44636"), Color("#eb4022"), 0.0, true)
	_lantern_riddle_mat = _emissive_mat(Color("#f5dca8"), Color("#ff9f3c"), 0.0, true)
	_lotus_glow_mat = _emissive_mat(Color("#f2c6cf"), Color("#ff8da6"), 0.0, true)
	_spark_gold_mat = _emissive_mat(Color("#ffe9a6"), Color("#ff9d2b"), 0.0, true)
	_sky_lantern_mat = _emissive_mat(Color("#ffd996"), Color("#ff8f34"), 0.0, true)
	_stage_glow_mat = _emissive_mat(Color("#f5e4bc"), Color("#ffbe54"), 0.0, true)

	mats["lantern_warm"] = _lantern_warm_mat
	mats["lantern_red"] = _lantern_red_mat
	mats["lantern_riddle"] = _lantern_riddle_mat
	mats["lotus_glow"] = _lotus_glow_mat
	mats["spark_gold"] = _spark_gold_mat
	mats["sky_lantern"] = _sky_lantern_mat
	mats["stage_glow"] = _stage_glow_mat
	mats["foam_white"] = _foam_mat()
	mats["river_water"] = _pond_water_mat()


func build_all() -> Dictionary:
	if _mat_build_done and not mats.is_empty():
		return mats

	var restyle_off := OS.get_cmdline_user_args().has("--restyle=0")
	if not restyle_off:
		var arch_defs := _get_baz_defs()
		for k in arch_defs.keys():
			if mats.has(k):
				continue
			var d: Array = arch_defs[k]
			mats[k] = MCTex.get_cached_arch_mat("bazaarV5_" + str(k), {
				"tex": d[0], "cap_tex": d[1], "cap_axis_mode": 0,
				"tint": d[2], "scale": d[3], "metallic": 0.0, "rough": d[4], "spec": d[5],
				"emit": 0.0, "emit_night": 0.0,
				"space_mode": 1, "damp_mode": 0, "nocull": true,
			})
		# Strictly 0.0 emission in daytime; only night/dusk illuminates rice-paper windows!
		_window_warm_mat = MCTex.get_cached_arch_mat("bazaarV5_win_warm", {
			"tex": "bazaar/paper_window.png", "cap_tex": "bazaar/paper_lantern.png", "cap_axis_mode": 0,
			"tint": Color(0.96, 0.90, 0.76), "scale": 1.10, "metallic": 0.0, "rough": 0.85, "spec": 0.12,
			"emit": 0.0, "emit_night": 0.96, "emit_col": Color(1.0, 0.76, 0.38),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		mats["window_warm"] = _window_warm_mat
	else:
		for pair in [
			["stone_plaza", Color("#c6beb0"), 0.88],
			["stone_street", Color("#7c8084"), 0.86],
			["stone_gutter", Color("#4e565c"), 0.82],
			["stone_dark", Color("#565b5e"), 0.90],
			["stone_tide", Color("#596A68"), 0.88],
			["stone_wet", Color("#3E4C4B"), 0.78],
			["stone_plinth", Color("#d2cbbd"), 0.86],
			["rammed_earth", Color("#D2C2A2"), 0.92],
			["roof_tile", Color("#46565B"), 0.86],
			["timber_red", Color("#883027"), 0.82],
			["timber_dark", Color("#624333"), 0.86],
			["timber_old", Color("#6f4f3c"), 0.86],
			["timber_warm", Color("#9c764e"), 0.84],
			["timber_sea_plank", Color("#74573d"), 0.88],
			["wood_cloud_carving", Color("#7f5434"), 0.84],
			["geshan_door", Color("#664830"), 0.86],
			["wall_plaster", Color("#C8BBA3"), 0.91],
			["wall_brick", Color("#575c62"), 0.89],
			["mural_caihui", Color("#34615e"), 0.84],
			["gold_bronze", Color("#ba9244"), 0.80],
			["celadon", Color("#74b0a2"), 0.80],
			["bamboo_green", Color("#8c7c48"), 0.88],
			["silk_red", Color("#AA4937"), 0.88],
			["silk_ochre", Color("#A36949"), 0.88],
			["silk_gold", Color("#E8D7AB"), 0.88],
			["silk_teal", Color("#344D65"), 0.88],
			["silk_indigo", Color("#344D65"), 0.88],
			["cloth_ivory", Color("#e2dac8"), 0.88],
			["shop_floor_wood", Color("#7a5c3e"), 0.86],
			["shop_wall_warm", Color("#ebe1cd"), 0.90],
			["opera_backdrop", Color("#8f342a"), 0.88],
			["wood_floor", Color("#987654"), 0.85],
			["stone_slab", Color("#8e9494"), 0.86],
			["wall_qingzhuan", Color("#5f666c"), 0.89],
			["roof_brick_eave", Color("#6a5852"), 0.88],
			["cloth_crimson", Color("#aa4434"), 0.88],
			["cloth_indigo", Color("#344d65"), 0.88],
			["cloth_ochre", Color("#c48a4d"), 0.88],
			["plaster_white", Color("#ebe4d6"), 0.88],
			["lacquer_red", Color("#8e3428"), 0.82],
			["roof_tile_glaze_green", Color("#4b7a6f"), 0.82],
			["roof_tile_warm_clay", Color("#9a5b47"), 0.86],
			["wall_plaster_warm", Color("#dfc8a6"), 0.91],
			["wall_timber_board", Color("#7c563c"), 0.86],
			["timber_cedar", Color("#b28458"), 0.84],
			["timber_bamboo_jade", Color("#5b876c"), 0.85],
			["screen_lattice", Color("#8a6240"), 0.85],
		]:
			mats[pair[0]] = _std_mat(pair[1], float(pair[2]))
		mats["window_warm"] = _emissive_mat(Color("#f0d8a8"), Color("#ffb852"), 0.0, false)

	_finish_lanterns()
	_mat_build_done = true
	return mats


func sync_night(night_f: float, sunset_f: float) -> void:
	# Daytime (night < 0.12 and sunset < 0.12): strictly 0.0 emission!
	var active_f := maxf(night_f, sunset_f * 0.65)
	var is_lit := active_f >= 0.12
	var boost := (sunset_f * 0.72 + night_f * 1.25) if is_lit else 0.0
	if _lantern_warm_mat != null:
		_lantern_warm_mat.emission_energy_multiplier = 0.85 * boost
	if _lantern_red_mat != null:
		_lantern_red_mat.emission_energy_multiplier = 0.92 * boost
	if _lantern_riddle_mat != null:
		_lantern_riddle_mat.emission_energy_multiplier = 1.05 * boost
	if _lotus_glow_mat != null:
		_lotus_glow_mat.emission_energy_multiplier = 1.10 * boost
	if _spark_gold_mat != null:
		_spark_gold_mat.emission_energy_multiplier = (1.60 + night_f * 1.65) if is_lit else 0.0
	if _sky_lantern_mat != null:
		_sky_lantern_mat.emission_energy_multiplier = (0.85 + night_f * 1.25) if is_lit else 0.0
	if _stage_glow_mat != null:
		_stage_glow_mat.emission_energy_multiplier = 0.72 * boost


static func _std_mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.0
	m.roughness = maxf(0.78, rough)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _emissive_mat(albedo: Color, emit_col: Color, energy: float, nocull: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = 0.0
	m.roughness = 0.82
	m.emission_enabled = true
	m.emission = emit_col
	m.emission_energy_multiplier = energy
	if nocull:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _foam_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.96, 0.98, 0.42)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _pond_water_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.44, 0.42, 0.82)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.0
	m.roughness = 0.82
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func tag_mesh(gi: GeometryInstance3D, vis_range: float = 1400.0, cast_shadow: bool = true) -> void:
	if gi == null:
		return
	gi.visibility_range_end = vis_range
	if vis_range > 0.0:
		gi.visibility_range_end_margin = 45.0
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi.set_meta("_batch2_sky_done", true)
	gi.set_meta("b3_mi_done", true)
	gi.set_meta("b4_done", true)
	gi.set_meta("demo_mmi_done", true)
	gi.set_meta("ho_mmi_done", true)
	gi.set_meta("castle_cleared", true)
	gi.set_meta("tower_cleared", true)
