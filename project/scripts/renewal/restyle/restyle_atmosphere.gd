extends Node
## Complementary Reimagined r5.9.3 atmosphere, sky, shadow, fog, night lighting & rain controller.

const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const SH_SKY = preload("res://scripts/renewal/restyle/shaders/reimagined_sky.gdshader")
const SH_RAIN = preload("res://scripts/renewal/restyle/shaders/mc_rain_drop.gdshader")

var layer: Node
var _main: Node
var _sun: DirectionalLight3D
var _env_node: WorldEnvironment
var _env: Environment
var _sky_mat: ShaderMaterial
var _env_ctrl: Node
var _water_surfaces: Array[MeshInstance3D] = []

var active_preset := 0 # 0=noon, 1=sunset, 2=night, 3=rain


func resync_active_preset() -> void:
	if active_preset == 0 and not _applied_rain:
		return
	_applied_preset = -999
	apply_preset(active_preset, _applied_rain)
var rain_override := -1 # -1 follow env_ctrl/preset, 0 force off, 1 force on
var _last_weather := -1
var _last_native_time := -1
var _applied_preset := -1
var _applied_rain := false
var _env_drift_accum := 0.12
const ENV_DRIFT_INTERVAL := 0.12
var _guard_ready := false
var _guard_tonemap_mode := Environment.TONE_MAPPER_ACES
var _guard_tonemap_exposure := 1.00
var _guard_tonemap_white := 5.5
var _guard_amb_col := Color(0.58, 0.74, 0.90)
var _guard_amb_energy := 0.52
var _guard_amb_sky := 0.70
var _guard_fog_col := Color(0.60, 0.80, 0.94)
var _guard_fog_begin := 165.0
var _guard_fog_end := 1320.0
var _guard_fog_curve := 1.25
var _guard_fog_density := 1.0
var _guard_fog_sky := 0.18
var _guard_hor_lin := Vector3(0.318, 0.604, 0.871)
var _guard_sdir := Vector3(0.45, 0.55, -0.70)
var _pilot_lights: Array[OmniLight3D] = []
var _last_pilot_mult := 0.0
var _pilot_cull_accum := 0.0
var _rain_upgraded := false
var _rain_extra_drops: Array[Vector3] = []
var _rain_mm: MultiMeshInstance3D
var _rain_veil: Node3D
var _rain_veil_mat: ShaderMaterial

const PILOT_LIGHT_SPOTS := [
	# SeaBridge warm beacon spacing
	{"pos": Vector3(-565, 6.2, 300), "col": Color(1.0, 0.76, 0.42), "energy": 3.4, "range": 18.0},
	{"pos": Vector3(-605, 6.2, 300), "col": Color(1.0, 0.76, 0.42), "energy": 3.4, "range": 18.0},
	{"pos": Vector3(-645, 7.2, 300), "col": Color(1.0, 0.76, 0.42), "energy": 3.6, "range": 20.0},
	# Lower approach & Mountain Gate flanking lanterns
	{"pos": Vector3(-730, 38.0, 300), "col": Color(1.0, 0.78, 0.44), "energy": 3.6, "range": 20.0},
	{"pos": Vector3(-764, 52.8, 293.8), "col": Color(1.0, 0.76, 0.38), "energy": 5.2, "range": 24.0},
	{"pos": Vector3(-764, 52.8, 306.2), "col": Color(1.0, 0.76, 0.38), "energy": 5.2, "range": 24.0},
	{"pos": Vector3(-772, 53.5, 300), "col": Color(1.0, 0.80, 0.48), "energy": 4.5, "range": 22.0},
	# Court & Sword Spring blue-teal soul lantern accents + amber walkway lamps
	{"pos": Vector3(-778, 51.0, 294.6), "col": Color(0.55, 0.94, 0.96), "energy": 3.2, "range": 16.0},
	{"pos": Vector3(-778, 51.0, 305.4), "col": Color(0.55, 0.94, 0.96), "energy": 3.2, "range": 16.0},
	{"pos": Vector3(-806, 51.0, 264.0), "col": Color(0.55, 0.94, 0.96), "energy": 3.5, "range": 18.0},
	# Main Hall terrace entrance & wing porch eaves warmth
	{"pos": Vector3(-852, 68.5, 294.8), "col": Color(1.0, 0.78, 0.42), "energy": 5.5, "range": 26.0},
	{"pos": Vector3(-852, 68.5, 305.2), "col": Color(1.0, 0.78, 0.42), "energy": 5.5, "range": 26.0},
	{"pos": Vector3(-854, 67.5, 286.0), "col": Color(1.0, 0.76, 0.40), "energy": 4.0, "range": 18.0},
	{"pos": Vector3(-854, 67.5, 314.0), "col": Color(1.0, 0.76, 0.40), "energy": 4.0, "range": 18.0},
	{"pos": Vector3(-862, 68.0, 300.0), "col": Color(1.0, 0.82, 0.48), "energy": 4.8, "range": 24.0},
	# Tingyun Pavilion
	{"pos": Vector3(-850, 52.4, 265.0), "col": Color(1.0, 0.76, 0.42), "energy": 3.8, "range": 18.0},
	# Coral Island modern glass villa pier & lobby
	{"pos": Vector3(263.5, 1.8, 424.0), "col": Color(1.0, 0.80, 0.48), "energy": 4.2, "range": 20.0},
	{"pos": Vector3(240.0, 2.2, 438.0), "col": Color(1.0, 0.78, 0.46), "energy": 3.8, "range": 18.0},
	# Forest Island Nordic lodge & glass dome observatory
	{"pos": Vector3(-75.0, 3.8, 470.0), "col": Color(1.0, 0.76, 0.42), "energy": 4.2, "range": 20.0},
	{"pos": Vector3(-59.0, 6.2, 514.0), "col": Color(0.78, 0.90, 1.0), "energy": 3.8, "range": 18.0},
	# Whale Bell Stations (Qinglan East Cliff & Moon East Dais)
	{"pos": Vector3(539.5, 36.2, -272.5), "col": Color(0.62, 0.90, 1.0), "energy": 4.4, "range": 20.0},
	{"pos": Vector3(530.2, 149.2, -615.3), "col": Color(0.68, 0.92, 1.0), "energy": 4.6, "range": 22.0},
	# Fairy Nature Park terraced spring pools
	{"pos": Vector3(-713.0, 6.2, 357.5), "col": Color(0.72, 0.96, 0.92), "energy": 3.6, "range": 18.0},
	{"pos": Vector3(-663.5, 4.8, 417.5), "col": Color(0.76, 0.96, 0.90), "energy": 3.6, "range": 18.0},
]

func setup(owner_layer: Node) -> void:
	layer = owner_layer
	_main = layer.main
	_sun = _main.get("sun") as DirectionalLight3D
	_env_node = _main.get("environment") as WorldEnvironment
	_env_ctrl = _main.get("environment_controls")
	_last_native_time = int(layer.world.get("time_index"))
	process_priority = 100 # reconcile after native regional fog and light processing
	if _env_node != null:
		_env = _env_node.environment
		if _env != null:
			_guard_fog_density = _env.fog_density
	_init_sky()
	_spawn_pilot_lights()
	_upgrade_local_rain()
	apply_preset(0, false)

func _init_sky() -> void:
	if _env == null:
		return
	if _env.sky == null:
		_env.sky = Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SH_SKY
	_sky_mat.set_shader_parameter("sun_tex", MCTex.tex("environment/celestial/sun.png", false))
	_sky_mat.set_shader_parameter("moon_tex", MCTex.tex("environment/celestial/moon/full_moon.png", false))
	_sky_mat.set_shader_parameter("cloud_tex", MCTex.tex("environment/clouds.png", false))
	_sky_mat.set_shader_parameter("radiance_decode", 1.0)
	_env.sky.sky_material = _sky_mat
	_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	_env.background_mode = Environment.BG_SKY
	# Strict crisp texture preservation: disable motion blur and large DOF
	var cam_attr: CameraAttributes = _env_node.camera_attributes
	if cam_attr is CameraAttributesPractical:
		(cam_attr as CameraAttributesPractical).dof_blur_far_enabled = false
		(cam_attr as CameraAttributesPractical).dof_blur_near_enabled = false
	elif cam_attr == null:
		var pa := CameraAttributesPractical.new()
		pa.dof_blur_far_enabled = false
		pa.dof_blur_near_enabled = false
		_env_node.camera_attributes = pa
	# ACES Filmic tonemap + soft sunlit bloom & luminous atmospheric grading
	var cfg := MCTex.get_palette_config()
	var glob_cfg: Dictionary = cfg.get("global", {}) as Dictionary
	_guard_tonemap_mode = Environment.TONE_MAPPER_ACES
	_guard_tonemap_exposure = float(glob_cfg.get("tonemap_exposure", 1.00))
	_guard_tonemap_white = float(glob_cfg.get("tonemap_white", 5.5))
	_env.tonemap_mode = _guard_tonemap_mode
	_env.tonemap_exposure = _guard_tonemap_exposure
	_env.tonemap_white = _guard_tonemap_white
	_env.glow_enabled = true
	_env.glow_normalized = true
	_env.glow_intensity = 0.28
	_env.glow_strength = 0.86
	_env.glow_bloom = 0.09
	_env.glow_hdr_threshold = 1.08
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.adjustment_enabled = true
	_env.adjustment_brightness = 1.00
	_env.adjustment_contrast = 1.06
	_env.adjustment_saturation = 1.12
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = 0.70

func _spawn_pilot_lights() -> void:
	var holder := Node3D.new()
	holder.name = "PilotLanternLights"
	layer.add_child(holder)
	for spot in PILOT_LIGHT_SPOTS:
		var omni := OmniLight3D.new()
		omni.position = spot["pos"]
		omni.light_color = spot["col"]
		omni.light_energy = 0.0
		omni.omni_range = spot["range"]
		omni.omni_attenuation = 1.35
		omni.shadow_enabled = false
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 65.0
		omni.distance_fade_length = 25.0
		omni.visible = false
		holder.add_child(omni)
		_pilot_lights.append(omni)

func _upgrade_local_rain() -> void:
	if _rain_veil == null:
		_rain_veil = Node3D.new()
		_rain_veil.name = "CameraRainVeil"
		_rain_veil.visible = false
		layer.add_child(_rain_veil)
		_rain_veil_mat = ShaderMaterial.new()
		_rain_veil_mat.shader = SH_RAIN
		_rain_veil_mat.set_shader_parameter("rain_tex", MCTex.tex("environment/rain.png", false))
		for rad in [6.5, 12.5]:
			var ring := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = rad
			cyl.bottom_radius = rad
			cyl.height = 18.0
			cyl.radial_segments = 18
			cyl.rings = 1
			cyl.cap_top = false
			cyl.cap_bottom = false
			ring.mesh = cyl
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.material_override = _rain_veil_mat
			_rain_veil.add_child(ring)

	if _rain_upgraded or _env_ctrl == null:
		return
	var lr: Variant = _env_ctrl.get("rain")
	if lr is MultiMeshInstance3D:
		_rain_mm = lr as MultiMeshInstance3D
		_rain_mm.material_override = _rain_veil_mat
		_rain_upgraded = true

func apply_preset(preset_idx: int, rain_on: bool) -> void:
	var eff_rain := rain_on or preset_idx == 3
	if _guard_ready and preset_idx == _applied_preset and eff_rain == _applied_rain:
		_sync_water_horizon()
		return
	active_preset = preset_idx
	_applied_preset = preset_idx
	_applied_rain = eff_rain
	_env_drift_accum = 0.0
	var r_f := 1.0 if eff_rain else 0.0
	var noon_f := 1.0 if preset_idx == 0 else 0.0
	var sunset_f := 1.0 if preset_idx == 1 else 0.0
	var night_f := 1.0 if preset_idx == 2 else 0.0

	if _sun != null:
		if preset_idx == 0:
			_sun.rotation_degrees = Vector3(-30.0, -38.0, 0.0)
			_sun.light_color = Color(1.0, 0.955, 0.865)
			_sun.light_energy = lerpf(1.28, 0.54, r_f)
		elif preset_idx == 1:
			_sun.rotation_degrees = Vector3(-11.0, -70.0, 0.0)
			_sun.light_color = Color(1.0, 0.54, 0.26)
			_sun.light_energy = lerpf(1.36, 0.46, r_f)
		elif preset_idx == 2:
			_sun.rotation_degrees = Vector3(-44.0, 138.0, 0.0)
			_sun.light_color = Color(0.54, 0.70, 0.98)
			_sun.light_energy = lerpf(0.46, 0.24, r_f)
		else:
			_sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
			_sun.light_color = Color(0.70, 0.76, 0.86)
			_sun.light_energy = 0.54
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_split_1 = 0.22
		_sun.directional_shadow_max_distance = 90.0
		_sun.directional_shadow_fade_start = 0.80
		_sun.directional_shadow_blend_splits = false
		_sun.shadow_blur = 1.0

	var sdir := Vector3(0.45, 0.55, -0.70)
	if _sun != null:
		# DirectionalLight shines along -basis.z, so sun sits at +basis.z
		var sxf: Transform3D = _sun.global_transform if _sun.is_inside_tree() else _sun.transform
		sdir = sxf.basis.z.normalized()
	_guard_sdir = sdir

	if _env != null:
		var amb_col := Color(0.58, 0.74, 0.90)
		var amb_energy := 0.52
		var amb_sky := 0.70
		var hor_col := Color(0.60, 0.80, 0.94)
		var fog_begin := lerpf(165.0, 52.0, r_f)
		var fog_end := lerpf(1320.0, 420.0, r_f)
		var fog_sky := lerpf(0.18, 0.58, r_f)
		var rain_hor := Color(0.58, 0.64, 0.70)
		var rain_amb := Color(0.48, 0.54, 0.60)
		if preset_idx == 0:
			amb_col = Color(0.58, 0.74, 0.90).lerp(rain_amb, r_f)
			amb_energy = lerpf(0.52, 0.50, r_f)
			amb_sky = lerpf(0.70, 0.50, r_f)
			hor_col = Color(0.60, 0.80, 0.94).lerp(rain_hor, r_f)
		elif preset_idx == 1:
			amb_col = Color(0.72, 0.54, 0.58).lerp(rain_amb, r_f)
			amb_energy = lerpf(0.54, 0.50, r_f)
			amb_sky = lerpf(0.70, 0.50, r_f)
			hor_col = Color(0.95, 0.62, 0.42).lerp(rain_hor, r_f)
			fog_begin = lerpf(145.0, 52.0, r_f)
			fog_end = lerpf(1150.0, 420.0, r_f)
			fog_sky = lerpf(0.24, 0.58, r_f)
		elif preset_idx == 2:
			amb_col = Color(0.18, 0.26, 0.44).lerp(Color(0.14, 0.20, 0.32), r_f)
			amb_energy = lerpf(0.42, 0.36, r_f)
			amb_sky = lerpf(0.70, 0.45, r_f)
			hor_col = Color(0.11, 0.18, 0.34).lerp(Color(0.18, 0.20, 0.26), r_f)
			fog_begin = lerpf(135.0, 52.0, r_f)
			fog_end = lerpf(1050.0, 420.0, r_f)
			fog_sky = lerpf(0.20, 0.52, r_f)
		else:
			amb_col = rain_amb
			amb_energy = 0.54
			amb_sky = 0.50
			hor_col = rain_hor
			fog_begin = 52.0
			fog_end = 420.0
			fog_sky = 0.58

		var hor_lin: Color = hor_col.srgb_to_linear()
		_guard_amb_col = amb_col
		_guard_amb_energy = amb_energy
		_guard_amb_sky = amb_sky
		_guard_fog_col = hor_col
		_guard_fog_begin = fog_begin
		_guard_fog_end = fog_end
		_guard_fog_curve = 1.25
		_guard_fog_sky = fog_sky
		_guard_hor_lin = Vector3(hor_lin.r, hor_lin.g, hor_lin.b)
		_guard_ready = true

		_apply_env_guard()
		if _sky_mat != null:
			_sky_mat.set_shader_parameter("horizon_color", hor_col)

	if _sky_mat != null:
		_sky_mat.set_shader_parameter("sun_dir", sdir)
		_sky_mat.set_shader_parameter("noon_factor", noon_f)
		_sky_mat.set_shader_parameter("sunset_factor", sunset_f)
		_sky_mat.set_shader_parameter("night_factor", night_f)
		_sky_mat.set_shader_parameter("rain_factor", r_f)

	MCTex.update_env(night_f, r_f, sunset_f, sdir)
	var sp: Variant = layer.get("scenic_polish") if layer != null else null
	if sp != null and sp.has_method("sync_atmosphere"):
		sp.call("sync_atmosphere", preset_idx, sdir, night_f, sunset_f, r_f)

	# Drive dynamic pilot lantern lights smoothly (subtle warm fill in rain, warmer in sunset, glowing at night)
	# Hide zero-energy lights completely so daytime frames never evaluate 24 inactive OmniLight3Ds.
	var light_mult := maxf(night_f * 1.25, maxf(sunset_f * 0.48, r_f * 0.35))
	_last_pilot_mult = light_mult
	_sync_pilot_light_visibility()

	# Trigger vanilla rain controller when raining
	if _env_ctrl != null and _env_ctrl.has_method("set_weather"):
		var target_w := 1 if r_f > 0.5 else 0
		if int(_env_ctrl.get("weather")) != target_w:
			_env_ctrl.call("set_weather", target_w)
		_last_weather = target_w
	if _rain_mm != null:
		_rain_mm.visible = r_f > 0.5
	if _rain_veil != null:
		_rain_veil.visible = r_f > 0.1
		if _rain_veil_mat != null:
			_rain_veil_mat.set_shader_parameter("night_factor", night_f)
		if _rain_veil != null and _rain_veil.visible and get_viewport() != null:
			var cam := get_viewport().get_camera_3d()
			if cam != null:
				_rain_veil.global_position = cam.global_position

func _color_max_diff(a: Color, b: Color) -> float:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))

func _sync_water_horizon() -> void:
	if _main == null:
		return
	var main_world: Node = _main.get("world") as Node
	if main_world == null:
		return
	if _water_surfaces.is_empty():
		for nm in ["BackgroundOcean", "CoastalWaterContinuity130", "NearshoreBand"]:
			var mi := main_world.find_child(nm, true, false) as MeshInstance3D
			if mi != null:
				_water_surfaces.append(mi)
	for mi in _water_surfaces:
		if is_instance_valid(mi):
			var m: Material = mi.get_active_material(0)
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("horizon_tone", _guard_hor_lin)
				(m as ShaderMaterial).set_shader_parameter("sun_dir", _guard_sdir)

func _apply_env_guard() -> void:
	if _env == null:
		return
	_env.tonemap_mode = _guard_tonemap_mode
	_env.tonemap_exposure = _guard_tonemap_exposure
	_env.tonemap_white = _guard_tonemap_white
	_env.glow_enabled = true
	_env.glow_normalized = true
	_env.glow_intensity = 0.28
	_env.glow_strength = 0.86
	_env.glow_bloom = 0.09
	_env.glow_hdr_threshold = 1.08
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.adjustment_enabled = true
	_env.adjustment_brightness = 1.00
	_env.adjustment_contrast = 1.06
	_env.adjustment_saturation = 1.12
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = _guard_amb_sky
	_env.ambient_light_color = _guard_amb_col
	_env.ambient_light_energy = _guard_amb_energy
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_density = _guard_fog_density
	_env.fog_light_color = _guard_fog_col
	_env.fog_depth_begin = _guard_fog_begin
	_env.fog_depth_end = _guard_fog_end
	_env.fog_depth_curve = _guard_fog_curve
	_env.fog_sky_affect = _guard_fog_sky
	_sync_water_horizon()

func _check_env_drift() -> void:
	if _sun != null:
		# Re-lock tuned 2-split directional shadows if native .gdc time/region code resets them to 4-splits / split_1=0.1.
		if _sun.directional_shadow_mode != DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS:
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		if absf(_sun.directional_shadow_split_1 - 0.22) > 0.01:
			_sun.directional_shadow_split_1 = 0.22
		if absf(_sun.directional_shadow_max_distance - 90.0) > 1.0:
			_sun.directional_shadow_max_distance = 90.0
		if absf(_sun.directional_shadow_fade_start - 0.80) > 0.02:
			_sun.directional_shadow_fade_start = 0.80
		if _sun.directional_shadow_blend_splits:
			_sun.directional_shadow_blend_splits = false
		if absf(_sun.shadow_blur - 1.0) > 0.02:
			_sun.shadow_blur = 1.0
	if not _guard_ready or _env == null:
		return
	# The native regional controller can write ambient and fog each frame.
	# Correct only changed values to avoid uploading unrelated material and tone settings.
	if _env.tonemap_mode != _guard_tonemap_mode:
		_env.tonemap_mode = _guard_tonemap_mode
	if absf(_env.tonemap_exposure - _guard_tonemap_exposure) > 0.015:
		_env.tonemap_exposure = _guard_tonemap_exposure
	if absf(_env.tonemap_white - _guard_tonemap_white) > 0.05:
		_env.tonemap_white = _guard_tonemap_white
	if not _env.glow_enabled:
		_env.glow_enabled = true
	if not _env.adjustment_enabled:
		_env.adjustment_enabled = true
	if absf(_env.adjustment_saturation - 1.12) > 0.02 or absf(_env.adjustment_brightness - 1.00) > 0.02:
		_env.adjustment_brightness = 1.00
		_env.adjustment_contrast = 1.06
		_env.adjustment_saturation = 1.12
	if _env.ambient_light_source != Environment.AMBIENT_SOURCE_SKY:
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	if absf(_env.ambient_light_sky_contribution - _guard_amb_sky) > 0.02:
		_env.ambient_light_sky_contribution = _guard_amb_sky
	if _color_max_diff(_env.ambient_light_color, _guard_amb_col) > 0.015:
		_env.ambient_light_color = _guard_amb_col
	if absf(_env.ambient_light_energy - _guard_amb_energy) > 0.015:
		_env.ambient_light_energy = _guard_amb_energy
	if not _env.fog_enabled:
		_env.fog_enabled = true
	if _env.fog_mode != Environment.FOG_MODE_DEPTH:
		_env.fog_mode = Environment.FOG_MODE_DEPTH
	if absf(_env.fog_density - _guard_fog_density) > 0.01:
		_env.fog_density = _guard_fog_density
	if _color_max_diff(_env.fog_light_color, _guard_fog_col) > 0.015:
		_env.fog_light_color = _guard_fog_col
	var eff_fog_begin := _guard_fog_begin
	var eff_fog_end := _guard_fog_end
	if active_preset != 3 and not _applied_rain and layer != null and is_instance_valid(layer.get("player")):
		var py := (layer.get("player") as Node3D).global_position.y
		if py > 95.0:
			var alt_t := clampf((py - 95.0) / 110.0, 0.0, 1.0)
			eff_fog_begin = lerpf(_guard_fog_begin, 420.0, alt_t)
			eff_fog_end = lerpf(_guard_fog_end, 2650.0, alt_t)
	if absf(_env.fog_depth_begin - eff_fog_begin) > 1.0:
		_env.fog_depth_begin = eff_fog_begin
	if absf(_env.fog_depth_end - eff_fog_end) > 2.0:
		_env.fog_depth_end = eff_fog_end
	if absf(_env.fog_depth_curve - _guard_fog_curve) > 0.02:
		_env.fog_depth_curve = _guard_fog_curve
	if absf(_env.fog_sky_affect - _guard_fog_sky) > 0.02:
		_env.fog_sky_affect = _guard_fog_sky

func _sync_pilot_light_visibility() -> void:
	if _pilot_lights.is_empty():
		return
	var has_cam := false
	var cam_pos := Vector3.ZERO
	if get_viewport() != null:
		var vcam := get_viewport().get_camera_3d()
		if vcam != null and is_instance_valid(vcam):
			has_cam = true
			cam_pos = vcam.global_position
	var max_d2 := 420.0 * 420.0
	for i in range(_pilot_lights.size()):
		var omni: OmniLight3D = _pilot_lights[i]
		if not is_instance_valid(omni):
			continue
		var base_e := float(PILOT_LIGHT_SPOTS[i]["energy"])
		var energy := base_e * _last_pilot_mult
		omni.light_energy = energy
		if energy <= 0.01:
			omni.visible = false
		else:
			omni.visible = (not has_cam) or (cam_pos.distance_squared_to(omni.global_position) <= max_d2)


func _process(delta: float) -> void:
	_pilot_cull_accum += delta
	if _pilot_cull_accum >= 0.50:
		_pilot_cull_accum = 0.0
		if _last_pilot_mult > 0.01:
			_sync_pilot_light_visibility()
	if _rain_veil != null and _rain_veil.visible and get_viewport() != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_rain_veil.global_position = cam.global_position
	_env_drift_accum += delta
	if _env_drift_accum < ENV_DRIFT_INTERVAL:
		return
	_env_drift_accum = 0.0
	if _sun == null or _env_ctrl == null:
		_check_env_drift()
		return
	var cur_w := int(_env_ctrl.get("weather"))
	var native_time := int(layer.world.get("time_index"))
	if native_time != _last_native_time or cur_w != _last_weather:
		# Detect vanilla main.set_time(...) changes and re-map cleanly to Complementary presets
		var det_p := active_preset
		if native_time != _last_native_time:
			var rx := _sun.rotation_degrees.x
			if _sun.light_energy < 0.35:
				det_p = 2
			elif absf(rx) < 22.0 or (_sun.light_color.r - _sun.light_color.b) > 0.25:
				det_p = 1
			else:
				det_p = 0
		_last_native_time = native_time
		apply_preset(det_p, cur_w > 0)
	# The native regional controller blends fog and ambient continuously.
	# Reconcile at ~8 Hz to prevent per-frame RenderingServer environment churn.
	_check_env_drift()
