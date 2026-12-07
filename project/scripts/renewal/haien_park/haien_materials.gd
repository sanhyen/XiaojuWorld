extends RefCounted
## 海恩院 v15 共享 PBR/着色器材质库与流式 Restyle 免疫标记工具。
## 严格遵循 Vulkan Forward Mobile 零黑面规则：所有 MCTex 建筑块材质均设置 cap_tex、metallic=0.0、rough>=0.72。

const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const SH_WATERFALL := preload("res://shaders/haien_waterfall.gdshader")
const SH_CRYSTAL_DOME := preload("res://shaders/haien_crystal_dome.gdshader")

var mats: Dictionary = {}
var _dome_mat: ShaderMaterial
var _fall_mat: ShaderMaterial
var _lagoon_mat: ShaderMaterial
var _build_started: bool = false
var _build_done: bool = false
var _build_keys: Array = []
var _build_idx: int = 0
var _arch_defs_cache: Dictionary = {}


func _get_arch_defs() -> Dictionary:
	if not _arch_defs_cache.is_empty():
		return _arch_defs_cache
	_arch_defs_cache = {
		"white_stone": ["yuushya/pale_stone.png", "block/quartz_block_top.png", Color(0.92, 0.89, 0.82), 1.30, 0.86, 0.20],
		"castle_marble": ["yuushya/embbed_marble_bricks.png", "block/quartz_block_top.png", Color(0.95, 0.93, 0.88), 1.25, 0.82, 0.22],
		"quartz_trim": ["yuushya/classical_frame_elaborate.png", "block/quartz_pillar_top.png", Color(0.94, 0.92, 0.87), 1.20, 0.80, 0.24],
		"plaza_stone": ["yuushya/stone_bricks_warm.png", "yuushya/smooth_sandstone.png", Color(0.88, 0.85, 0.80), 1.40, 0.88, 0.18],
		"plaza_warm_brick": ["yuushya/park_tile.png", "yuushya/smooth_sandstone.png", Color(0.88, 0.82, 0.74), 1.35, 0.86, 0.18],
		"plaza_slate": ["yuushya/stone_bricks_warm.png", "yuushya/stone_material.png", Color(0.82, 0.85, 0.87), 1.35, 0.88, 0.18],
		"plaza_timber_walk": ["yuushya/birch_planks_warm.png", "yuushya/stripped_oak_planks.png", Color(0.89, 0.80, 0.66), 1.30, 0.84, 0.18],
		"wet_stone": ["yuushya/stone_material.png", "yuushya/stone_bricks_warm.png", Color(0.66, 0.72, 0.70), 1.35, 0.88, 0.22],
		"harbor_brick": ["yuushya/red_bricks.png", "yuushya/stone_bricks_warm.png", Color(0.88, 0.66, 0.56), 1.25, 0.86, 0.18],
		"copper_verdigris": ["yuushya/tile_verdigris.png", "block/prismarine.png", Color(0.64, 0.79, 0.73), 1.25, 0.78, 0.26],
		"slate_roof": ["yuushya/gray_tiles.png", "yuushya/stone_material.png", Color(0.62, 0.72, 0.84), 1.25, 0.78, 0.24],
		"terracotta_roof": ["yuushya/red_bricks.png", "yuushya/red_bricks.png", Color(0.92, 0.64, 0.52), 1.25, 0.84, 0.18],
		"sand_timber": ["yuushya/stripped_oak_planks.png", "yuushya/oak_planks_warm.png", Color(0.88, 0.77, 0.64), 1.25, 0.82, 0.18],
		"wrought_iron": ["yuushya/dark_bricks.png", "yuushya/gray_tiles.png", Color(0.56, 0.62, 0.66), 1.35, 0.80, 0.26],
		"sea_tile": ["yuushya/tile_verdigris.png", "block/prismarine.png", Color(0.64, 0.79, 0.73), 1.25, 0.78, 0.28],
		"castle_spire_blue": ["yuushya/tile_verdigris.png", "yuushya/tile_verdigris.png", Color(0.32, 0.56, 0.86), 1.20, 0.76, 0.28],
		"iron_fence": ["yuushya/dark_bricks.png", "yuushya/gray_tiles.png", Color(0.46, 0.54, 0.58), 1.40, 0.80, 0.26],
		"fortress_stone": ["yuushya/stone_material.png", "yuushya/pale_stone.png", Color(0.82, 0.83, 0.80), 1.30, 0.86, 0.18],
		"shop_coral": ["yuushya/pink_plaster.png", "yuushya/cream_plaster.png", Color(0.86, 0.68, 0.62), 1.25, 0.85, 0.18],
		"shop_butter": ["yuushya/cream_plaster.png", "yuushya/cream_plaster.png", Color(0.92, 0.86, 0.72), 1.25, 0.85, 0.18],
		"shop_mint": ["yuushya/light_blue_plaster.png", "yuushya/white_plaster.png", Color(0.72, 0.84, 0.80), 1.25, 0.85, 0.18],
		"shop_brick_pale": ["yuushya/smooth_sandstone.png", "yuushya/pale_stone.png", Color(0.93, 0.87, 0.77), 1.25, 0.86, 0.18],
		"shop_brick_red": ["yuushya/red_bricks.png", "yuushya/smooth_sandstone.png", Color(0.86, 0.64, 0.56), 1.25, 0.86, 0.18],
		"shop_japanese": ["yuushya/pale_bricks.png", "yuushya/cream_plaster.png", Color(0.90, 0.86, 0.79), 1.25, 0.86, 0.18],
		"window_frame": ["yuushya/classical_frame.png", "yuushya/classical_frame.png", Color(0.92, 0.90, 0.86), 1.0, 0.80, 0.22],
		"awning_coral": ["yuushya/pink_plaster.png", "yuushya/pink_plaster.png", Color(0.84, 0.54, 0.48), 1.25, 0.86, 0.16],
		"dark_timber": ["yuushya/oak_planks_warm.png", "yuushya/floor_oak.png", Color(0.76, 0.62, 0.48), 1.25, 0.84, 0.18],
		"wood_deck": ["yuushya/birch_planks_warm.png", "yuushya/birch_planks_warm.png", Color(0.86, 0.79, 0.69), 1.25, 0.82, 0.20],
		"warm_wood": ["yuushya/spruce_planks_warm.png", "yuushya/crate.png", Color(0.82, 0.71, 0.58), 1.25, 0.82, 0.18],
		"gold_brass": ["block/gold_block.png", "block/gold_block.png", Color(0.84, 0.72, 0.44), 1.25, 0.76, 0.28],
		"steel_white": ["yuushya/white_plaster.png", "block/quartz_block_top.png", Color(0.89, 0.90, 0.91), 1.25, 0.78, 0.26],
		"aqua_metal": ["yuushya/light_blue_plaster.png", "yuushya/light_blue_plaster.png", Color(0.56, 0.77, 0.80), 1.25, 0.76, 0.26],
		"coral_accent": ["yuushya/pink_plaster.png", "yuushya/pink_plaster.png", Color(0.83, 0.58, 0.52), 1.25, 0.84, 0.20],
		"cloth_sail": ["yuushya/cream_plaster.png", "yuushya/white_plaster.png", Color(0.92, 0.89, 0.83), 1.30, 0.88, 0.16],
		"grass_garden": ["yuushya/grass_natural.png", "yuushya/grass_natural.png", Color(0.76, 0.84, 0.71), 1.40, 0.92, 0.14],
		"hedge_green": ["block/moss_block.png", "block/moss_block.png", Color(0.62, 0.76, 0.58), 1.40, 0.90, 0.14],
		"planetarium_dome": ["yuushya/tile_verdigris.png", "yuushya/gray_tiles.png", Color(0.36, 0.56, 0.86), 1.25, 0.78, 0.24],
		"velvet_royal": ["block/blue_wool.png", "block/blue_wool.png", Color(0.46, 0.62, 0.86), 1.25, 0.88, 0.16],
	}
	return _arch_defs_cache


func step_build_all(batch_size: int = 2) -> bool:
	if _build_done:
		return true
	var restyle_off := OS.get_cmdline_user_args().has("--restyle=0")
	if restyle_off:
		build_all()
		_build_done = true
		return true
	if not _build_started:
		_build_started = true
		_build_keys = _get_arch_defs().keys()
		_build_idx = 0
	var defs := _get_arch_defs()
	if _build_idx < _build_keys.size():
		var end_i := mini(_build_idx + batch_size, _build_keys.size())
		while _build_idx < end_i:
			var k := str(_build_keys[_build_idx])
			var d: Array = defs[k]
			mats[k] = MCTex.get_cached_arch_mat("haien20_" + k, {
				"tex": d[0], "cap_tex": d[1], "cap_axis_mode": 0,
				"tint": d[2], "scale": d[3], "metallic": 0.0, "rough": d[4], "spec": d[5],
				"space_mode": 1, "damp_mode": 0, "nocull": true,
			})
			_build_idx += 1
		return false
	var non_arch_idx := _build_idx - _build_keys.size()
	if non_arch_idx == 0:
		mats["glass_rail"] = MCTex.get_cached_glass_mat("haien20_glass_rail", {
			"tex": "block/light_blue_stained_glass.png",
			"tint": Color(0.76, 0.92, 0.96, 0.18), "alpha": 0.18, "scale": 1.15, "rough": 0.10, "spec": 0.48,
			"space_mode": 1, "nocull": true,
		})
		mats["glass_floor"] = MCTex.get_cached_glass_mat("haien20_glass_floor", {
			"tex": "block/light_blue_stained_glass.png",
			"tint": Color(0.56, 0.86, 0.94, 0.30), "alpha": 0.30, "scale": 1.15, "rough": 0.12, "spec": 0.52,
			"space_mode": 1, "nocull": true,
		})
		_build_idx += 1
		return false
	if non_arch_idx == 1:
		mats["aquarium_glass"] = MCTex.get_cached_glass_mat("haien20_aquarium_glass", {
			"tex": "block/light_blue_stained_glass.png",
			"tint": Color(0.36, 0.80, 0.94, 0.26), "alpha": 0.26, "scale": 1.10, "rough": 0.10, "spec": 0.54,
			"space_mode": 1, "nocull": true,
		})
		mats["lounge_curtain_glass"] = MCTex.get_cached_glass_mat("haien20_lounge_glass", {
			"tex": "block/glass.png",
			"tint": Color(0.86, 0.95, 0.98, 0.13), "alpha": 0.13, "scale": 1.05, "rough": 0.08, "spec": 0.45,
			"space_mode": 1, "nocull": true,
		})
		_build_idx += 1
		return false
	if non_arch_idx == 2:
		mats["glow_gold"] = MCTex.get_cached_arch_mat("haien20_glow_gold", {
			"tex": "yuushya/lamp_warm.png", "cap_tex": "yuushya/lamp_warm.png", "cap_axis_mode": 0,
			"tint": Color(0.96, 0.89, 0.74), "scale": 1.0, "metallic": 0.0, "rough": 0.78, "spec": 0.24,
			"emit": 0.26, "emit_night": 1.15, "emit_col": Color(1.0, 0.84, 0.54),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		mats["window_pane"] = MCTex.get_cached_arch_mat("haien20_window_pane", {
			"tex": "yuushya/frame_white_inner.png", "cap_tex": "yuushya/frame_white_inner.png", "cap_axis_mode": 0,
			"tint": Color(0.84, 0.90, 0.94), "scale": 1.0, "metallic": 0.0, "rough": 0.78, "spec": 0.24,
			"emit": 0.12, "emit_night": 0.95, "emit_col": Color(1.0, 0.86, 0.58),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		_build_idx += 1
		return false
	if non_arch_idx == 3:
		mats["glow_aqua"] = MCTex.get_cached_arch_mat("haien20_glow_aqua", {
			"tex": "yuushya/lamp_soft.png", "cap_tex": "yuushya/lamp_soft.png", "cap_axis_mode": 0,
			"tint": Color(0.74, 0.92, 0.95), "scale": 1.0, "metallic": 0.0, "rough": 0.78, "spec": 0.24,
			"emit": 0.24, "emit_night": 1.10, "emit_col": Color(0.48, 0.88, 0.96),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		mats["glow_coral"] = MCTex.get_cached_arch_mat("haien20_glow_coral", {
			"tex": "yuushya/lamp_soft.png", "cap_tex": "yuushya/lamp_soft.png", "cap_axis_mode": 0,
			"tint": Color(0.94, 0.80, 0.74), "scale": 1.0, "metallic": 0.0, "rough": 0.80, "spec": 0.22,
			"emit": 0.22, "emit_night": 1.05, "emit_col": Color(0.98, 0.66, 0.54),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		mats["rose_window"] = MCTex.get_cached_arch_mat("haien20_rose_window", {
			"tex": "yuushya/frame_white_inner.png", "cap_tex": "yuushya/lamp_warm.png", "cap_axis_mode": 0,
			"tint": Color(0.84, 0.88, 0.94), "scale": 1.0, "metallic": 0.0, "rough": 0.76, "spec": 0.28,
			"emit": 0.22, "emit_night": 0.98, "emit_col": Color(0.76, 0.86, 0.98),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		_build_idx += 1
		return false
	_finish_shader_and_foliage_mats(false)
	_build_done = true
	return true


func _finish_shader_and_foliage_mats(restyle_off: bool) -> void:
	_dome_mat = ShaderMaterial.new()
	_dome_mat.shader = SH_CRYSTAL_DOME
	mats["crystal_dome"] = _dome_mat

	_fall_mat = ShaderMaterial.new()
	_fall_mat.shader = SH_WATERFALL
	mats["waterfall"] = _fall_mat

	_lagoon_mat = ShaderMaterial.new()
	_lagoon_mat.shader = SH_WATERFALL
	_lagoon_mat.set_shader_parameter("flow_speed", 0.35)
	_lagoon_mat.set_shader_parameter("base_color", Color(0.24, 0.76, 0.88, 0.76))
	_lagoon_mat.set_shader_parameter("foam_color", Color(0.84, 0.98, 1.0, 0.88))
	mats["lagoon_water"] = _lagoon_mat

	mats["beam_soft"] = _beam_mat(Color(0.72, 0.94, 1.0, 0.16), Color(0.52, 0.88, 1.0))
	mats["sand_clean"] = _std_mat(Color("#f2e4c2"), 0.92, 0.0)
	if not restyle_off:
		mats["leaf_palm"] = MCTex.get_cached_arch_mat("haien19_leaf_palm", {
			"tex": "yuushya/grass_natural.png", "cap_tex": "yuushya/grass_natural.png", "cap_axis_mode": 0,
			"tint": Color(0.64, 0.86, 0.56), "scale": 1.45, "metallic": 0.0, "rough": 0.84, "spec": 0.18,
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
	else:
		mats["leaf_palm"] = _std_mat(Color("#4c9658"), 0.84, 0.0)
	mats["flower_blue"] = _std_mat(Color("#76beee"), 0.80, 0.0)
	mats["flower_white"] = _std_mat(Color("#fff4ea"), 0.82, 0.0)


func _finish_non_arch_mats(restyle_off: bool) -> void:
	if not restyle_off:
		mats["glass_rail"] = MCTex.get_cached_glass_mat("haien20_glass_rail", {
			"tex": "block/light_blue_stained_glass.png",
			"tint": Color(0.76, 0.92, 0.96, 0.18), "alpha": 0.18, "scale": 1.15, "rough": 0.10, "spec": 0.48,
			"space_mode": 1, "nocull": true,
		})
		mats["glass_floor"] = MCTex.get_cached_glass_mat("haien20_glass_floor", {
			"tex": "block/light_blue_stained_glass.png",
			"tint": Color(0.56, 0.86, 0.94, 0.30), "alpha": 0.30, "scale": 1.15, "rough": 0.12, "spec": 0.52,
			"space_mode": 1, "nocull": true,
		})
		mats["aquarium_glass"] = MCTex.get_cached_glass_mat("haien20_aquarium_glass", {
			"tex": "block/light_blue_stained_glass.png",
			"tint": Color(0.36, 0.80, 0.94, 0.26), "alpha": 0.26, "scale": 1.10, "rough": 0.10, "spec": 0.54,
			"space_mode": 1, "nocull": true,
		})
		mats["lounge_curtain_glass"] = MCTex.get_cached_glass_mat("haien20_lounge_glass", {
			"tex": "block/glass.png",
			"tint": Color(0.86, 0.95, 0.98, 0.13), "alpha": 0.13, "scale": 1.05, "rough": 0.08, "spec": 0.45,
			"space_mode": 1, "nocull": true,
		})
		mats["glow_gold"] = MCTex.get_cached_arch_mat("haien20_glow_gold", {
			"tex": "yuushya/lamp_warm.png", "cap_tex": "yuushya/lamp_warm.png", "cap_axis_mode": 0,
			"tint": Color(0.96, 0.89, 0.74), "scale": 1.0, "metallic": 0.0, "rough": 0.78, "spec": 0.24,
			"emit": 0.26, "emit_night": 1.15, "emit_col": Color(1.0, 0.84, 0.54),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		mats["window_pane"] = MCTex.get_cached_arch_mat("haien20_window_pane", {
			"tex": "yuushya/frame_white_inner.png", "cap_tex": "yuushya/frame_white_inner.png", "cap_axis_mode": 0,
			"tint": Color(0.84, 0.90, 0.94), "scale": 1.0, "metallic": 0.0, "rough": 0.78, "spec": 0.24,
			"emit": 0.12, "emit_night": 0.95, "emit_col": Color(1.0, 0.86, 0.58),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		mats["glow_aqua"] = MCTex.get_cached_arch_mat("haien20_glow_aqua", {
			"tex": "yuushya/lamp_soft.png", "cap_tex": "yuushya/lamp_soft.png", "cap_axis_mode": 0,
			"tint": Color(0.74, 0.92, 0.95), "scale": 1.0, "metallic": 0.0, "rough": 0.78, "spec": 0.24,
			"emit": 0.24, "emit_night": 1.10, "emit_col": Color(0.48, 0.88, 0.96),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		mats["glow_coral"] = MCTex.get_cached_arch_mat("haien20_glow_coral", {
			"tex": "yuushya/lamp_soft.png", "cap_tex": "yuushya/lamp_soft.png", "cap_axis_mode": 0,
			"tint": Color(0.94, 0.80, 0.74), "scale": 1.0, "metallic": 0.0, "rough": 0.80, "spec": 0.22,
			"emit": 0.22, "emit_night": 1.05, "emit_col": Color(0.98, 0.66, 0.54),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
		mats["rose_window"] = MCTex.get_cached_arch_mat("haien20_rose_window", {
			"tex": "yuushya/frame_white_inner.png", "cap_tex": "yuushya/lamp_warm.png", "cap_axis_mode": 0,
			"tint": Color(0.84, 0.88, 0.94), "scale": 1.0, "metallic": 0.0, "rough": 0.76, "spec": 0.28,
			"emit": 0.22, "emit_night": 0.98, "emit_col": Color(0.76, 0.86, 0.98),
			"space_mode": 1, "damp_mode": 0, "nocull": true,
		})
	else:
		mats["glass_rail"] = _std_glass(Color(0.76, 0.92, 0.96, 0.18))
		mats["glass_floor"] = _std_glass(Color(0.56, 0.86, 0.94, 0.30))
		mats["aquarium_glass"] = _std_glass(Color(0.36, 0.80, 0.94, 0.26))
		mats["lounge_curtain_glass"] = _std_glass(Color(0.86, 0.95, 0.98, 0.13))
		mats["glow_gold"] = _emissive_mat(Color("#f4e2b8"), Color("#f8ca72"), 1.15)
		mats["window_pane"] = _emissive_mat(Color("#dce6ee"), Color("#ffd890"), 0.40)
		mats["glow_aqua"] = _emissive_mat(Color("#bfeaf0"), Color("#68cddb"), 1.05)
		mats["glow_coral"] = _emissive_mat(Color("#edc8be"), Color("#e8927c"), 1.00)
		mats["rose_window"] = _emissive_mat(Color("#d4def2"), Color("#9cb6e8"), 0.98)
	_finish_shader_and_foliage_mats(restyle_off)


func build_all() -> Dictionary:
	if _build_done and not mats.is_empty():
		return mats
	var restyle_off := OS.get_cmdline_user_args().has("--restyle=0")
	if not restyle_off:
		var arch_defs := _get_arch_defs()
		for k in arch_defs.keys():
			if mats.has(k):
				continue
			var d: Array = arch_defs[k]
			mats[k] = MCTex.get_cached_arch_mat("haien20_" + k, {
				"tex": d[0], "cap_tex": d[1], "cap_axis_mode": 0,
				"tint": d[2], "scale": d[3], "metallic": 0.0, "rough": d[4], "spec": d[5],
				"space_mode": 1, "damp_mode": 0, "nocull": true,
			})
	else:
		for pair in [
			["white_stone", Color("#ded2be"), 0.84, 0.0],
			["castle_marble", Color("#e8dfce"), 0.80, 0.0],
			["quartz_trim", Color("#efe7d8"), 0.78, 0.0],
			["plaza_stone", Color("#c6c1b7"), 0.86, 0.0],
			["plaza_warm_brick", Color("#c7b69e"), 0.86, 0.0],
			["plaza_slate", Color("#878e91"), 0.86, 0.0],
			["plaza_timber_walk", Color("#a88660"), 0.84, 0.0],
			["wet_stone", Color("#435451"), 0.88, 0.0],
			["harbor_brick", Color("#8c5646"), 0.86, 0.0],
			["copper_verdigris", Color("#668378"), 0.78, 0.0],
			["slate_roof", Color("#3c5062"), 0.78, 0.0],
			["terracotta_roof", Color("#a3604e"), 0.84, 0.0],
			["sand_timber", Color("#b99770"), 0.82, 0.0],
			["wrought_iron", Color("#2d3b40"), 0.80, 0.0],
			["sea_tile", Color("#5e7f74"), 0.78, 0.0],
			["castle_spire_blue", Color("#425a70"), 0.76, 0.0],
			["iron_fence", Color("#2d3b40"), 0.80, 0.0],
			["fortress_stone", Color("#9ca09d"), 0.86, 0.0],
			["shop_coral", Color("#c98476"), 0.84, 0.0],
			["shop_butter", Color("#dec99a"), 0.84, 0.0],
			["shop_mint", Color("#94b8b0"), 0.84, 0.0],
			["shop_brick_pale", Color("#d1c3ae"), 0.86, 0.0],
			["shop_brick_red", Color("#915b4a"), 0.86, 0.0],
			["shop_japanese", Color("#ddd3c2"), 0.86, 0.0],
			["window_frame", Color("#e5dfd4"), 0.80, 0.0],
			["awning_coral", Color("#ba6e60"), 0.86, 0.0],
			["dark_timber", Color("#644c3d"), 0.82, 0.0],
			["wood_deck", Color("#d8c29e"), 0.80, 0.0],
			["warm_wood", Color("#b2875c"), 0.82, 0.0],
			["gold_brass", Color("#ceb068"), 0.76, 0.0],
			["steel_white", Color("#dfe4e8"), 0.78, 0.0],
			["aqua_metal", Color("#5c9ea6"), 0.76, 0.0],
			["coral_accent", Color("#c87c6e"), 0.82, 0.0],
			["cloth_sail", Color("#ebe4d5"), 0.88, 0.0],
			["grass_garden", Color("#64865a"), 0.90, 0.0],
			["hedge_green", Color("#496e48"), 0.90, 0.0],
			["planetarium_dome", Color("#314262"), 0.82, 0.0],
			["velvet_royal", Color("#38568c"), 0.86, 0.0],
		]:
			mats[pair[0]] = _std_mat(pair[1], float(pair[2]), float(pair[3]))
	_finish_non_arch_mats(restyle_off)
	_build_done = true
	return mats


func update_time_uniforms(night_f: float, sunset_f: float = 0.0) -> void:
	if _dome_mat != null:
		_dome_mat.set_shader_parameter("night_factor", night_f)
		_dome_mat.set_shader_parameter("sunset_factor", sunset_f)
	if _fall_mat != null:
		_fall_mat.set_shader_parameter("night_factor", night_f)
	if _lagoon_mat != null:
		_lagoon_mat.set_shader_parameter("night_factor", night_f)


static func tag_mesh(mi: GeometryInstance3D, vis_range: float = 1400.0, cast_shadow: bool = true) -> void:
	if mi == null:
		return
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_range
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)


func _std_mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _std_glass(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.14
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _emissive_mat(col: Color, emit_col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = emit_col
	m.emission_energy_multiplier = energy
	m.roughness = 0.25
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _beam_mat(col: Color, emit_col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = emit_col
	m.emission_energy_multiplier = 1.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
