extends RefCounted
## Central registry for verified Minecraft 26.3 vanilla textures & crisp pixel ShaderMaterials.
## Loads original PNGs cleanly from res://assets/minecraft_26_3/ without external .ctex dependence,
## ensuring compatibility both in loose dev and PCKPacker builds.

const BASE_DIR := "res://assets/minecraft_26_3/"
const YUUSHYA_TEX_DIR := "res://assets/yuushya/textures/"
const BAZAAR_TEX_DIR := "res://assets/bazaar/textures/"
const PALETTE_REBALANCE_PATH := "res://data/renewal/palette_rebalance.json"

const SH_ARCH := preload("res://scripts/renewal/restyle/shaders/mc_arch_block.gdshader")
const SH_ARCH_NOCULL := preload("res://scripts/renewal/restyle/shaders/mc_arch_block_nocull.gdshader")
const SH_GLASS := preload("res://scripts/renewal/restyle/shaders/mc_arch_glass.gdshader")
const SH_GLASS_NOCULL := preload("res://scripts/renewal/restyle/shaders/mc_arch_glass_nocull.gdshader")
const SH_TERRAIN := preload("res://scripts/renewal/restyle/shaders/mc_terrain_triplanar.gdshader")
const SH_FOLIAGE := preload("res://scripts/renewal/restyle/shaders/mc_foliage_cutout.gdshader")
const SH_FOLIAGE_BLOCK := preload("res://scripts/renewal/restyle/shaders/mc_foliage_block.gdshader")
const SH_SKY_PETALS := preload("res://scripts/renewal/restyle/shaders/mc_sky_petals.gdshader")
const SH_WATER := preload("res://scripts/renewal/restyle/shaders/mc_water_reimagined.gdshader")
const SH_CASCADE := preload("res://scripts/renewal/restyle/shaders/mc_cascade_reimagined.gdshader")
const SH_CLOUD := preload("res://scripts/renewal/restyle/shaders/mc_cloud_block.gdshader")

const AUTO_STRIP_FRAMES := {
	"block/prismarine.png": 4.0,
	"block/crimson_stem.png": 5.0,
	"block/sea_lantern.png": 5.0,
	"block/lantern.png": 3.0,
	"block/soul_lantern.png": 3.0,
	"block/copper_lantern.png": 3.0,
	"block/water_still.png": 32.0,
	"block/water_flow.png": 32.0,
}

const GRAYSCALE_FOLIAGE_TEX := {
	"block/oak_leaves.png": true,
	"block/spruce_leaves.png": true,
	"block/birch_leaves.png": true,
	"block/dark_oak_leaves.png": true,
	"block/acacia_leaves.png": true,
	"block/mangrove_leaves.png": true,
	"block/grass_block_top.png": true,
	"block/grass_block_side_overlay.png": true,
	"block/short_grass.png": true,
	"block/tall_grass_top.png": true,
	"block/tall_grass_bottom.png": true,
	"block/fern.png": true,
	"block/lily_pad.png": true,
	"block/wildflowers_stem.png": true,
}

static var _tex_cache: Dictionary = {}
static var _mat_registry: Array[ShaderMaterial] = []
static var _arch_cache: Dictionary = {}
static var _glass_cache: Dictionary = {}
static var _foliage_cache: Dictionary = {}
static var _petals_cache: Dictionary = {}
static var _last_night: float = -1.0
static var _last_rain: float = -1.0
static var _last_sunset: float = -1.0
static var _last_sun_dir: Vector3 = Vector3(0.45, 0.55, -0.70)
static var _palette_cfg: Dictionary = {}
static var _palette_loaded: bool = false

static func get_palette_config() -> Dictionary:
	if _palette_loaded:
		return _palette_cfg
	_palette_loaded = true
	if FileAccess.file_exists(PALETTE_REBALANCE_PATH):
		var raw := FileAccess.get_file_as_string(PALETTE_REBALANCE_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			_palette_cfg = parsed as Dictionary
	return _palette_cfg

static func _rebalance_color(c_in: Variant, sat_scale: float, val_scale: float, max_sat: float) -> Color:
	var c: Color = c_in if c_in is Color else Color.WHITE
	if c.s <= 0.002 and is_equal_approx(val_scale, 1.0):
		return c
	var out := Color.from_hsv(c.h, clampf(c.s * sat_scale, 0.0, max_sat), clampf(c.v * val_scale, 0.0, 1.0), c.a)
	return out

static func tex(rel_path: String, mipmaps: bool = true) -> Texture2D:
	var key := "%s|%s" % [rel_path, str(mipmaps)]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var full := BASE_DIR + rel_path
	if rel_path.begins_with("yuushya/"):
		full = YUUSHYA_TEX_DIR + rel_path.substr(8)
	elif rel_path.begins_with("bazaar/"):
		full = BAZAAR_TEX_DIR + rel_path.substr(7)
	var bytes := FileAccess.get_file_as_bytes(full)
	if bytes.is_empty():
		push_warning("MC_TEX missing bytes: " + full)
		return null
	var img := Image.new()
	var err := img.load_png_from_buffer(bytes)
	if err != OK:
		push_warning("MC_TEX png decode err=%d path=%s" % [err, full])
		return null
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	if mipmaps:
		img.generate_mipmaps()
	var itex := ImageTexture.create_from_image(img)
	_tex_cache[key] = itex
	return itex

static func register_mat(mat: ShaderMaterial) -> ShaderMaterial:
	if mat != null and not _mat_registry.has(mat):
		_mat_registry.append(mat)
	if mat != null:
		if _last_night >= 0.0:
			mat.set_shader_parameter("night_factor", _last_night)
		if _last_rain >= 0.0:
			mat.set_shader_parameter("rain_factor", _last_rain)
		if _last_sunset >= 0.0:
			mat.set_shader_parameter("sunset_factor", _last_sunset)
		mat.set_shader_parameter("sun_dir", _last_sun_dir)
	return mat

static func _resolve_frames(t_path: String, opts: Dictionary) -> float:
	if opts.has("frames"):
		return maxf(1.0, float(opts.get("frames", 1.0)))
	if AUTO_STRIP_FRAMES.has(t_path):
		return float(AUTO_STRIP_FRAMES[t_path])
	return 1.0

static func _apply_space_opts(m: ShaderMaterial, opts: Dictionary) -> void:
	if opts.has("space_mode"):
		var sm := float(opts.get("space_mode", 0.0))
		m.set_shader_parameter("space_mode", sm)
		m.set_shader_parameter("use_local_space", sm < 1.5)
	elif opts.has("local_space"):
		var ls := bool(opts.get("local_space", true))
		m.set_shader_parameter("use_local_space", ls)
		m.set_shader_parameter("space_mode", 0.0 if ls else 2.0)
	else:
		m.set_shader_parameter("use_local_space", true)
		m.set_shader_parameter("space_mode", 0.0)

static func update_env(night_f: float, rain_f: float, sunset_f: float = 0.0, sun_dir: Vector3 = Vector3.ZERO) -> void:
	var dir_changed := sun_dir.length_squared() > 0.01 and not _last_sun_dir.is_equal_approx(sun_dir.normalized())
	if sun_dir.length_squared() > 0.01:
		_last_sun_dir = sun_dir.normalized()
	if not dir_changed and is_equal_approx(_last_night, night_f) and is_equal_approx(_last_rain, rain_f) and is_equal_approx(_last_sunset, sunset_f):
		return
	_last_night = night_f
	_last_rain = rain_f
	_last_sunset = sunset_f
	var alive: Array[ShaderMaterial] = []
	for m in _mat_registry:
		if is_instance_valid(m):
			m.set_shader_parameter("night_factor", night_f)
			m.set_shader_parameter("rain_factor", rain_f)
			m.set_shader_parameter("sunset_factor", sunset_f)
			m.set_shader_parameter("sun_dir", _last_sun_dir)
			alive.append(m)
	_mat_registry = alive

static func make_arch_mat(opts: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var nocull := bool(opts.get("nocull", opts.get("cull_disabled", false)))
	m.shader = SH_ARCH_NOCULL if nocull else SH_ARCH
	var t_path := str(opts.get("tex", "block/stone_bricks.png"))
	var frames := _resolve_frames(t_path, opts)
	var mips := frames <= 1.5 and not bool(opts.get("no_mip", false))
	m.set_shader_parameter("albedo_tex", tex(t_path, mips))
	var cap_path := str(opts.get("cap_tex", ""))
	var cap_axis := int(opts.get("cap_axis_mode", opts.get("cap_mode", 0)))
	if cap_path != "":
		m.set_shader_parameter("cap_tex", tex(cap_path, true))
		m.set_shader_parameter("use_cap_tex", true)
		m.set_shader_parameter("cap_axis_mode", cap_axis)
	else:
		m.set_shader_parameter("use_cap_tex", false)
		m.set_shader_parameter("cap_axis_mode", cap_axis)
	var cfg := get_palette_config()
	var arch_cfg: Dictionary = cfg.get("architecture", {}) as Dictionary
	var emit_v := float(opts.get("emit", 0.0))
	var sat_sc := float(arch_cfg.get("tint_saturation_scale", 0.82)) if emit_v < 0.25 else 0.92
	var val_sc := float(arch_cfg.get("tint_value_scale", 0.95)) if emit_v < 0.25 else 1.0
	var max_s := float(arch_cfg.get("max_saturation", 0.62)) if emit_v < 0.25 else 0.78
	if opts.has("cap_tint"):
		var cap_t := _rebalance_color(opts.get("cap_tint", Color.WHITE), sat_sc, val_sc, max_s)
		m.set_shader_parameter("cap_tint_color", cap_t)
		m.set_shader_parameter("use_cap_tint", true)
	else:
		m.set_shader_parameter("use_cap_tint", false)
	_apply_space_opts(m, opts)
	m.set_shader_parameter("block_scale", float(opts.get("scale", 1.0)))
	m.set_shader_parameter("tint_color", _rebalance_color(opts.get("tint", Color.WHITE), sat_sc, val_sc, max_s))
	m.set_shader_parameter("albedo_saturation", float(arch_cfg.get("shader_albedo_saturation", 0.86)))
	m.set_shader_parameter("albedo_gain", float(arch_cfg.get("shader_albedo_gain", 0.95)))
	m.set_shader_parameter("metallic_val", float(opts.get("metal", opts.get("metallic", 0.0))))
	m.set_shader_parameter("roughness_val", float(opts.get("rough", 0.85)))
	m.set_shader_parameter("specular_val", float(opts.get("specular", opts.get("spec", 0.25))))
	m.set_shader_parameter("anim_frames", frames)
	m.set_shader_parameter("anim_fps", float(opts.get("fps", 2.0)))
	m.set_shader_parameter("emission_base", float(opts.get("emit", 0.0)))
	m.set_shader_parameter("emission_night_boost", float(opts.get("emit_night", 0.0)))
	m.set_shader_parameter("emission_color", opts.get("emit_col", Color(1.0, 0.78, 0.42)))
	var has_plaster := bool(opts.get("plaster_damp", false))
	var damp_val := float(opts.get("damp_mode", 1.0 if has_plaster else 0.0))
	if opts.has("damp_mode") and not opts.has("plaster_damp"):
		has_plaster = damp_val >= 0.5 and damp_val < 1.5
	m.set_shader_parameter("plaster_damp", has_plaster)
	m.set_shader_parameter("damp_mode", damp_val)
	m.set_shader_parameter("block_variation", float(opts.get("variation", 0.04)))
	m.set_shader_parameter("vcol_strength", float(opts.get("vcol_strength", 0.0)))
	return register_mat(m)

static func make_glass_mat(opts: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var nocull := bool(opts.get("nocull", opts.get("cull_disabled", false)))
	m.shader = SH_GLASS_NOCULL if nocull else SH_GLASS
	var t_path := str(opts.get("tex", "block/glass.png"))
	var mips := not bool(opts.get("no_mip", false))
	m.set_shader_parameter("albedo_tex", tex(t_path, mips))
	_apply_space_opts(m, opts)
	m.set_shader_parameter("block_scale", float(opts.get("scale", 1.0)))
	var tint_val = opts.get("tint", Color.WHITE)
	m.set_shader_parameter("tint_color", tint_val)
	var fallback_a := 0.28
	if tint_val is Color and tint_val.a < 0.999:
		fallback_a = tint_val.a
	m.set_shader_parameter("alpha_val", clampf(float(opts.get("alpha", fallback_a)), 0.12, 0.48))
	m.set_shader_parameter("roughness_val", float(opts.get("rough", 0.12)))
	m.set_shader_parameter("specular_val", float(opts.get("specular", opts.get("spec", 0.58))))
	m.set_shader_parameter("vcol_strength", float(opts.get("vcol_strength", 0.0)))
	m.set_shader_parameter("emission_base", float(opts.get("emit", 0.0)))
	m.set_shader_parameter("emission_night_boost", float(opts.get("emit_night", 0.0)))
	m.set_shader_parameter("emission_color", opts.get("emit_col", Color(1.0, 0.80, 0.48)))
	return register_mat(m)

static func get_cached_arch_mat(cache_key: String, opts: Dictionary) -> ShaderMaterial:
	var nocull := bool(opts.get("nocull", opts.get("cull_disabled", false)))
	var eff_key := (cache_key + "|nc") if (cache_key != "" and nocull) else cache_key
	if eff_key != "" and _arch_cache.has(eff_key):
		var cached: ShaderMaterial = _arch_cache[eff_key]
		if is_instance_valid(cached):
			return register_mat(cached)
	var mat := make_arch_mat(opts)
	if eff_key != "":
		_arch_cache[eff_key] = mat
	return mat

static func get_cached_glass_mat(cache_key: String, opts: Dictionary) -> ShaderMaterial:
	var nocull := bool(opts.get("nocull", opts.get("cull_disabled", false)))
	var eff_key := (cache_key + "|nc") if (cache_key != "" and nocull) else cache_key
	if eff_key != "" and _glass_cache.has(eff_key):
		var cached: ShaderMaterial = _glass_cache[eff_key]
		if is_instance_valid(cached):
			return register_mat(cached)
	var mat := make_glass_mat(opts)
	if eff_key != "":
		_glass_cache[eff_key] = mat
	return mat

static func _default_foliage_core_tint(t_path: String) -> Color:
	if t_path.find("cherry") != -1 or t_path.find("pink") != -1:
		return Color(0.72, 0.40, 0.52)
	if t_path.find("azalea") != -1 or t_path.find("bamboo") != -1 or t_path.find("moss") != -1:
		return Color(0.32, 0.46, 0.22)
	return Color(0.46, 0.48, 0.46)

static func _make_foliage_block_mat(opts: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_FOLIAGE_BLOCK
	var t_path := str(opts.get("tex", "block/oak_leaves.png"))
	var mips := not bool(opts.get("no_mip", false))
	m.set_shader_parameter("albedo_tex", tex(t_path, mips))
	var cap_path := str(opts.get("cap_tex", ""))
	var default_cap_axis := 1 if cap_path != "" else 0
	var cap_axis := int(opts.get("cap_axis_mode", opts.get("cap_mode", default_cap_axis)))
	if cap_path != "":
		m.set_shader_parameter("cap_tex", tex(cap_path, mips))
		m.set_shader_parameter("use_cap_tex", true)
		m.set_shader_parameter("cap_axis_mode", cap_axis)
	else:
		m.set_shader_parameter("use_cap_tex", false)
		m.set_shader_parameter("cap_axis_mode", cap_axis)
	var cfg := get_palette_config()
	var fol_cfg: Dictionary = cfg.get("foliage", {}) as Dictionary
	var f_sat := float(fol_cfg.get("tint_saturation_scale", 0.80))
	var f_val := float(fol_cfg.get("tint_value_scale", 0.94))
	var f_maxs := float(fol_cfg.get("max_saturation", 0.62))
	var vg_scale := float(fol_cfg.get("vcol_gain_scale", 0.88))
	var cl_scale := float(fol_cfg.get("crown_lift_scale", 0.78))
	if opts.has("cap_tint"):
		m.set_shader_parameter("cap_tint_color", _rebalance_color(opts.get("cap_tint", Color.WHITE), f_sat, f_val, f_maxs))
		m.set_shader_parameter("use_cap_tint", true)
	else:
		m.set_shader_parameter("use_cap_tint", false)
	m.set_shader_parameter("space_mode", float(opts.get("space_mode", 1.0)))
	m.set_shader_parameter("block_scale", float(opts.get("scale", opts.get("block_scale", 1.0))))
	m.set_shader_parameter("tint_color", _rebalance_color(opts.get("tint", Color.WHITE), f_sat, f_val, f_maxs))
	var alpha_core_val := 1.0
	if opts.has("use_alpha_core"):
		alpha_core_val = 1.0 if bool(opts.get("use_alpha_core")) else 0.0
	elif opts.has("alpha_core"):
		alpha_core_val = 1.0 if bool(opts.get("alpha_core")) else 0.0
	m.set_shader_parameter("use_alpha_core", alpha_core_val)
	m.set_shader_parameter("alpha_core_thresh", float(opts.get("alpha_core_thresh", 0.38)))
	var core_in: Color = opts.get("core_tint", _default_foliage_core_tint(t_path))
	m.set_shader_parameter("core_tint", _rebalance_color(core_in, f_sat, f_val, f_maxs))
	m.set_shader_parameter("core_darken", float(opts.get("core_darken", 0.52)))
	m.set_shader_parameter("vcol_strength", float(opts.get("vcol_strength", 1.0)))
	var auto_vmode := 0 if GRAYSCALE_FOLIAGE_TEX.has(t_path) else 1
	m.set_shader_parameter("vcol_mode", int(opts.get("vcol_mode", auto_vmode)))
	m.set_shader_parameter("vcol_gain", float(opts.get("vcol_gain", 1.15)) * vg_scale)
	m.set_shader_parameter("vcol_hue_keep", float(opts.get("vcol_hue_keep", 0.22)))
	m.set_shader_parameter("roughness_val", float(opts.get("rough", opts.get("roughness", 0.86))))
	m.set_shader_parameter("specular_val", float(opts.get("specular", opts.get("spec", 0.18))))
	m.set_shader_parameter("block_variation", float(opts.get("variation", opts.get("block_variation", 0.05))))
	m.set_shader_parameter("crown_lift", float(opts.get("crown_lift", 0.16)) * cl_scale)
	m.set_shader_parameter("albedo_saturation", float(fol_cfg.get("shader_albedo_saturation", 0.82)))
	m.set_shader_parameter("albedo_gain", float(fol_cfg.get("shader_albedo_gain", 0.92)))
	m.set_shader_parameter("emission_base", float(opts.get("emit", 0.0)))
	m.set_shader_parameter("emission_night_boost", float(opts.get("emit_night", 0.0)))
	m.set_shader_parameter("emission_color", opts.get("emit_col", Color(1.0, 0.82, 0.55)))
	return register_mat(m)

static func get_cached_foliage_mat(cache_key: String, opts: Dictionary = {}) -> ShaderMaterial:
	if cache_key != "" and _foliage_cache.has(cache_key):
		var cached: ShaderMaterial = _foliage_cache[cache_key]
		if is_instance_valid(cached):
			return register_mat(cached)
	var mat := _make_foliage_block_mat(opts)
	if cache_key != "":
		_foliage_cache[cache_key] = mat
	return mat

static func make_petals_mat(opts: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_SKY_PETALS
	var t_path := str(opts.get("tex", "block/cherry_leaves.png"))
	m.set_shader_parameter("petal_tex", tex(t_path, false))
	var cfg := get_palette_config()
	var p_cfg: Dictionary = cfg.get("petals", {}) as Dictionary
	var p_tint := _rebalance_color(
		opts.get("tint", Color(0.92, 0.72, 0.79)),
		float(p_cfg.get("tint_saturation_scale", 0.78)),
		float(p_cfg.get("tint_value_scale", 0.92)),
		float(p_cfg.get("max_saturation", 0.58))
	)
	m.set_shader_parameter("tint_color", p_tint)
	m.set_shader_parameter("uv_scale", float(opts.get("scale", opts.get("uv_scale", 0.5))))
	m.set_shader_parameter("emission_night_boost", float(opts.get("emit_night", 0.18)))
	return register_mat(m)

static func get_cached_petals_mat(cache_key: String = "sky_petals", opts: Dictionary = {}) -> ShaderMaterial:
	if cache_key != "" and _petals_cache.has(cache_key):
		var cached: ShaderMaterial = _petals_cache[cache_key]
		if is_instance_valid(cached):
			return register_mat(cached)
	var mat := make_petals_mat(opts)
	if cache_key != "":
		_petals_cache[cache_key] = mat
	return mat

static func make_terrain_mat(use_vertex_masks: bool = true, block_scale: float = 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_TERRAIN
	m.set_shader_parameter("grass_top_tex", tex("block/grass_block_top.png", true))
	m.set_shader_parameter("grass_side_overlay_tex", tex("block/grass_block_side_overlay.png", true))
	m.set_shader_parameter("dirt_tex", tex("block/dirt.png", true))
	m.set_shader_parameter("coarse_dirt_tex", tex("block/coarse_dirt.png", true))
	m.set_shader_parameter("sand_tex", tex("block/sand.png", true))
	m.set_shader_parameter("gravel_tex", tex("block/gravel.png", true))
	m.set_shader_parameter("stone_tex", tex("block/stone.png", true))
	m.set_shader_parameter("andesite_tex", tex("block/andesite.png", true))
	m.set_shader_parameter("cobble_tex", tex("block/cobblestone.png", true))
	m.set_shader_parameter("deepslate_tex", tex("block/deepslate.png", true))
	m.set_shader_parameter("ore_coal_tex", tex("block/coal_ore.png", true))
	m.set_shader_parameter("ore_iron_tex", tex("block/iron_ore.png", true))
	m.set_shader_parameter("biome_grass_tint", Color(0.34, 0.52, 0.22))
	m.set_shader_parameter("use_vertex_masks", use_vertex_masks)
	m.set_shader_parameter("block_scale", block_scale)
	return register_mat(m)

static func make_foliage_mat(arg1: Variant = {}, tint: Color = Color.WHITE, sway: float = 0.03) -> ShaderMaterial:
	if arg1 is Dictionary:
		return _make_foliage_block_mat(arg1)
	var m := ShaderMaterial.new()
	m.shader = SH_FOLIAGE
	m.set_shader_parameter("leaf_tex", tex(str(arg1), true))
	var cfg := get_palette_config()
	var fol_cfg: Dictionary = cfg.get("foliage", {}) as Dictionary
	var re_tint := _rebalance_color(
		tint,
		float(fol_cfg.get("tint_saturation_scale", 0.80)),
		float(fol_cfg.get("tint_value_scale", 0.94)),
		float(fol_cfg.get("max_saturation", 0.62))
	)
	m.set_shader_parameter("biome_tint", re_tint)
	m.set_shader_parameter("sway_strength", sway)
	return register_mat(m)

static func make_water_mat(tint: Color = Color(0.18, 0.54, 0.58), alpha: float = 0.56, scale: float = 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_WATER
	m.set_shader_parameter("water_tex", tex("block/water_still.png", false))
	var cal_tint := _rebalance_color(tint, 1.02, 1.05, 0.82)
	m.set_shader_parameter("water_tint", cal_tint)
	m.set_shader_parameter("water_alpha", alpha)
	m.set_shader_parameter("block_scale", scale)
	return register_mat(m)

static func make_cascade_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_CASCADE
	m.set_shader_parameter("flow_tex", tex("block/water_flow.png", false))
	return register_mat(m)

static func make_cloud_mat(density: float = 0.75) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_CLOUD
	m.set_shader_parameter("cloud_tex", tex("environment/clouds.png", false))
	m.set_shader_parameter("density", density)
	return register_mat(m)
