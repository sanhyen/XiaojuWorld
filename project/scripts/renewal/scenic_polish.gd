extends Node3D
## 轻量大气美学增强层（「极致的美」）：
##   1. SkyCloudSeaMist : 68 朵羽毛状浮云绕仙山崖肩与东北浮空岛基底缓缓飘浮（1 次 GPU 合批）
##   2. AmbientMotes    : 120 粒相机周围光尘 / 昼间落樱瓣 / 夜间流萤（1 次 GPU 合批）
##   3. SoaringBirds    : 32 只高空展翼海鸥与仙鹤绕主湾、双岛、仙山与浮空岛盘旋（1 次 GPU 合批）
##   4. ScenicSunbeams  : 8 束柔化丁达尔金光柱点缀核心地标（近距/夜间/雨天自动淡出，1 次 GPU 合批）
## 零物理碰撞体、关闭投影、仅 4 个绘制批次。

const CLOUDS_COUNT := 44
const MOTES_COUNT := 84
const BIRDS_COUNT := 32

var layer: Node
var _built := false
var _motes_mmi: MultiMeshInstance3D
var _beams_mi: MeshInstance3D
var _mote_center := Vector3.ZERO
var _cached_cam: Camera3D = null
var _cam_check_accum := 0.0
var _cloud_mat: ShaderMaterial
var _mote_mat: ShaderMaterial
var _bird_mat: ShaderMaterial
var _beam_mat: ShaderMaterial


func setup(owner_layer: Node) -> void:
	if _built:
		return
	_built = true
	layer = owner_layer
	_build_cloud_sea_mist()
	_build_ambient_motes()
	_build_soaring_birds()
	_build_sunbeams()

	var atm: Variant = layer.get("restyle_atmosphere") if layer != null else null
	if atm != null:
		var preset := int(atm.get("active_preset"))
		var nf := 1.0 if preset == 2 else 0.0
		var sf := 1.0 if preset == 1 else 0.0
		var rf := 1.0 if preset == 3 else 0.0
		var sd: Variant = atm.get("_guard_sdir")
		var sdir: Vector3 = sd if sd is Vector3 else Vector3(0.45, 0.55, -0.70)
		sync_atmosphere(preset, sdir, nf, sf, rf)

	print("SCENIC_POLISH_READY ", JSON.stringify({
		"cloud_wisps": CLOUDS_COUNT,
		"motes": MOTES_COUNT,
		"birds": BIRDS_COUNT,
		"sunbeams": 8,
	}))


func sync_atmosphere(_preset_idx: int, _sun_dir: Vector3, night_f: float, sunset_f: float, rain_f: float) -> void:
	var nf := clampf(night_f, 0.0, 1.0)
	var sf := clampf(sunset_f, 0.0, 1.0)
	var rf := clampf(rain_f, 0.0, 1.0)
	for mat in [_cloud_mat, _mote_mat, _bird_mat, _beam_mat]:
		if mat != null:
			mat.set_shader_parameter("night_factor", nf)
			mat.set_shader_parameter("sunset_factor", sf)
			mat.set_shader_parameter("rain_factor", rf)
	if is_instance_valid(_beams_mi):
		_beams_mi.visible = (nf < 0.90 and rf < 0.90)
	if is_instance_valid(_motes_mmi):
		_motes_mmi.visible = (rf < 0.85)


func _process(delta: float) -> void:
	if not is_instance_valid(_motes_mmi) or not _motes_mmi.visible:
		return
	_cam_check_accum += delta
	if _cam_check_accum < 0.20:
		return
	_cam_check_accum = 0.0
	if _cached_cam == null or not is_instance_valid(_cached_cam) or not _cached_cam.current:
		var vp := get_viewport()
		_cached_cam = vp.get_camera_3d() if vp != null else null
	if _cached_cam == null:
		return
	var cp := _cached_cam.global_position
	if _mote_center == Vector3.ZERO or cp.distance_squared_to(_mote_center) > 144.0:
		_mote_center = cp
		_motes_mmi.global_position = _mote_center


func _tag(n: Node) -> void:
	n.set_meta("_batch2_sky_done", true)
	n.set_meta("b3_mi_done", true)
	n.set_meta("b4_done", true)


func _build_cloud_sea_mist() -> void:
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 0.85
	sph.radial_segments = 10
	sph.rings = 4

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = sph
	mm.instance_count = CLOUDS_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 202611241

	# Cluster wisps beneath NE Floating Islands (y=104..134m) & Fairy Mountain cliff shoulders (y=22..44m)
	for i in range(CLOUDS_COUNT):
		var pos: Vector3
		var sc: Vector3
		if i < 26:
			var anchors := [
				Vector3(466.0, 108.0, -495.0),
				Vector3(490.0, 132.0, -620.0),
				Vector3(398.0, 124.0, -532.0),
				Vector3(548.0, 126.0, -560.0),
			]
			var anc: Vector3 = anchors[i % anchors.size()]
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(16.0, 68.0)
			pos = anc + Vector3(cos(ang) * rad, rng.randf_range(-8.0, 6.0), sin(ang) * rad)
			var sx := rng.randf_range(12.0, 26.0)
			var sy := rng.randf_range(3.2, 6.2)
			var sz := rng.randf_range(10.0, 22.0)
			sc = Vector3(sx, sy, sz)
		else:
			var f_anchors := [
				Vector3(-765.0, 32.0, 290.0),
				Vector3(-820.0, 36.0, 240.0),
				Vector3(-710.0, 25.0, 345.0),
			]
			var anc2: Vector3 = f_anchors[i % f_anchors.size()]
			var ang2 := rng.randf_range(0.0, TAU)
			var rad2 := rng.randf_range(18.0, 56.0)
			pos = anc2 + Vector3(cos(ang2) * rad2, rng.randf_range(-5.0, 7.0), sin(ang2) * rad2)
			sc = Vector3(rng.randf_range(11.0, 21.0), rng.randf_range(2.6, 4.8), rng.randf_range(9.0, 18.0))

		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(sc)
		mm.set_instance_transform(i, Transform3D(basis, pos))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.7, 1.3), rng.randf_range(0.65, 1.0), 1.0))

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;
uniform float night_factor = 0.0;
uniform float sunset_factor = 0.0;
uniform float rain_factor = 0.0;
varying float v_phase;
varying float v_opa;
void vertex() {
	v_phase = INSTANCE_CUSTOM.r * 6.283;
	float spd = INSTANCE_CUSTOM.g;
	v_opa = INSTANCE_CUSTOM.b;
	vec3 wp_off = vec3(sin(TIME * 0.14 * spd + v_phase) * 0.22, cos(TIME * 0.18 * spd + v_phase) * 0.09, cos(TIME * 0.12 * spd + v_phase) * 0.22);
	VERTEX += wp_off;
}
void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float soft = ndv * sqrt(ndv);
	float top_glow = clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 day_c = mix(vec3(0.84, 0.91, 0.98), vec3(1.0, 0.99, 1.0), top_glow);
	vec3 sun_c = mix(vec3(0.84, 0.52, 0.46), vec3(1.0, 0.78, 0.52), top_glow);
	vec3 night_c = vec3(0.10, 0.16, 0.28);
	vec3 rain_c = vec3(0.42, 0.48, 0.55);
	vec3 col = mix(day_c, sun_c, sunset_factor);
	col = mix(col, night_c, night_factor);
	col = mix(col, rain_c, rain_factor * 0.75);
	float cam_d = length(VERTEX);
	float near_fade = smoothstep(8.0, 26.0, cam_d);
	ALBEDO = col;
	ALPHA = clamp(soft * 0.24 * v_opa * near_fade, 0.0, 0.34);
}
"""
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = sh

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SkyCloudSeaMist"
	mmi.multimesh = mm
	mmi.material_override = _cloud_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 760.0
	mmi.extra_cull_margin = 30.0
	_tag(mmi)
	add_child(mmi)


func _build_ambient_motes() -> void:
	var sph := SphereMesh.new()
	sph.radius = 0.08
	sph.height = 0.11
	sph.radial_segments = 5
	sph.rings = 2

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = sph
	mm.instance_count = MOTES_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 202611242
	for i in range(MOTES_COUNT):
		var pos := Vector3(rng.randf_range(-22.0, 22.0), rng.randf_range(-4.0, 14.0), rng.randf_range(-22.0, 22.0))
		var sc := rng.randf_range(0.65, 1.45)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc * 0.55, sc)), pos))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.6, 1.5), 1.0 if (i % 3 == 0) else 0.0, 1.0))

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;
uniform float night_factor = 0.0;
uniform float sunset_factor = 0.0;
uniform float rain_factor = 0.0;
varying float v_blink;
varying float v_kind;
void vertex() {
	float ph = INSTANCE_CUSTOM.r * 6.283;
	float spd = INSTANCE_CUSTOM.g;
	v_kind = INSTANCE_CUSTOM.b;
	vec3 drift = vec3(
		sin(TIME * 0.55 * spd + ph) * 1.4 + TIME * 0.35 * v_kind,
		sin(TIME * 0.72 * spd + ph * 1.7) * 0.85,
		cos(TIME * 0.48 * spd + ph * 1.3) * 1.4
	);
	drift.x = mod(drift.x + 22.0, 44.0) - 22.0;
	VERTEX += drift;
	v_blink = 0.45 + 0.55 * sin(TIME * (1.8 * spd) + ph * 3.0);
}
void fragment() {
	vec3 day_col = mix(vec3(1.0, 0.94, 0.72), vec3(1.0, 0.78, 0.86), v_kind);
	vec3 sun_col = vec3(1.0, 0.78, 0.48);
	vec3 firefly_col = mix(vec3(0.62, 0.98, 0.66), vec3(1.0, 0.90, 0.45), v_kind);
	vec3 col = mix(day_col, sun_col, sunset_factor);
	col = mix(col, firefly_col, night_factor);
	float base_a = mix(0.32, 0.86, night_factor) * (0.45 + 0.55 * v_blink) * (1.0 - rain_factor * 0.85);
	ALBEDO = col * mix(1.05, 1.65, night_factor);
	ALPHA = clamp(base_a, 0.0, 0.90);
}
"""
	_mote_mat = ShaderMaterial.new()
	_mote_mat.shader = sh

	_motes_mmi = MultiMeshInstance3D.new()
	_motes_mmi.name = "AmbientMotes"
	_motes_mmi.multimesh = mm
	_motes_mmi.material_override = _mote_mat
	_motes_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes_mmi.visibility_range_end = 55.0
	_motes_mmi.extra_cull_margin = 28.0
	_tag(_motes_mmi)
	add_child(_motes_mmi)


func _build_soaring_birds() -> void:
	# 10-triangle sculpted V-wing seabird / sky-crane mesh with wingtip taper
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose := Vector3(0.0, 0.0, -0.45)
	var tail := Vector3(0.0, 0.0, 0.48)
	var tail_l := Vector3(-0.22, 0.02, 0.52)
	var tail_r := Vector3(0.22, 0.02, 0.52)
	var wing_ml := Vector3(-0.48, 0.06, -0.05)
	var wing_mr := Vector3(0.48, 0.06, -0.05)
	var wing_tl := Vector3(-1.05, 0.14, 0.22)
	var wing_tr := Vector3(1.05, 0.14, 0.22)
	var back_mid := Vector3(0.0, 0.04, 0.12)

	var tris := [
		[nose, wing_ml, back_mid],
		[wing_ml, wing_tl, back_mid],
		[nose, back_mid, wing_mr],
		[wing_mr, back_mid, wing_tr],
		[back_mid, tail_l, tail],
		[back_mid, tail, tail_r],
	]
	for t in tris:
		for v in t:
			st.add_vertex(v)
	st.generate_normals()
	var bird_mesh := st.commit()

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = bird_mesh
	mm.instance_count = BIRDS_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 202611243
	var flocks := [
		Vector3(120.0, 44.0, 355.0),
		Vector3(232.0, 32.0, 452.0),
		Vector3(-720.0, 42.0, 370.0),
		Vector3(490.0, 152.0, -550.0),
	]
	for i in range(BIRDS_COUNT):
		var anchor: Vector3 = flocks[i % flocks.size()] + Vector3(rng.randf_range(-18.0, 18.0), rng.randf_range(-4.0, 9.0), rng.randf_range(-18.0, 18.0))
		var sc := rng.randf_range(0.95, 1.45)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), anchor))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.75, 1.25), rng.randf_range(26.0, 56.0), 1.0))

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform float night_factor = 0.0;
uniform float sunset_factor = 0.0;
uniform float rain_factor = 0.0;
void vertex() {
	float ph = INSTANCE_CUSTOM.r * 6.283;
	float spd = INSTANCE_CUSTOM.g;
	float orbit_r = INSTANCE_CUSTOM.b;
	float wing_x = abs(VERTEX.x);
	float flap = sin(TIME * (6.4 * spd) + ph) * wing_x * 0.42;
	vec3 lv = VERTEX + vec3(0.0, flap, 0.0);

	float ang = TIME * (0.24 * spd) + ph;
	float cs = cos(ang);
	float sn = sin(ang);
	// Face tangent direction along circular sky orbit
	vec3 rot_v = vec3(lv.x * cs + lv.z * sn, lv.y, -lv.x * sn + lv.z * cs);
	rot_v += vec3(cs * orbit_r, sin(TIME * 0.55 + ph) * 1.8, sn * orbit_r);
	VERTEX = rot_v;
}
void fragment() {
	vec3 day_c = vec3(0.95, 0.96, 0.98);
	vec3 sun_c = vec3(1.0, 0.86, 0.72);
	vec3 night_c = vec3(0.32, 0.42, 0.62);
	vec3 col = mix(day_c, sun_c, sunset_factor);
	col = mix(col, night_c, night_factor);
	col *= mix(1.0, 0.72, rain_factor);
	ALBEDO = col;
	ROUGHNESS = 0.65;
	EMISSION = col * mix(0.06, 0.20, night_factor);
}
"""
	_bird_mat = ShaderMaterial.new()
	_bird_mat.shader = sh

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SoaringBirds"
	mmi.multimesh = mm
	mmi.material_override = _bird_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 650.0
	mmi.extra_cull_margin = 65.0
	_tag(mmi)
	add_child(mmi)


func _build_sunbeams() -> void:
	# 8 subtle slanted Tyndall light-shaft cones over scenic landmarks merged into 1 draw call
	var anchors := [
		Vector3(490.0, 146.0, -620.0),
		Vector3(466.0, 114.0, -496.0),
		Vector3(-748.0, 48.0, 272.0),
		Vector3(232.0, 12.0, 452.0),
		Vector3(-59.0, 12.0, 514.0),
		Vector3(535.0, 42.0, -276.0),
		Vector3(-560.0, 12.0, 300.0),
		Vector3(180.0, 96.0, -428.0),
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ray_tilt := Vector3(-0.34, 1.0, 0.28).normalized()
	var right_ax := ray_tilt.cross(Vector3.UP).normalized()
	if right_ax.length_squared() < 0.01:
		right_ax = Vector3.RIGHT
	var fwd_ax := right_ax.cross(ray_tilt).normalized()
	var segs := 10

	for a in anchors:
		var base_c: Vector3 = a - Vector3(0.0, 4.0, 0.0)
		var top_c: Vector3 = base_c + ray_tilt * 58.0
		var r_bot := 7.2
		var r_top := 15.5
		for s in range(segs):
			var th0 := TAU * float(s) / float(segs)
			var th1 := TAU * float(s + 1) / float(segs)
			var dir0 := right_ax * cos(th0) + fwd_ax * sin(th0)
			var dir1 := right_ax * cos(th1) + fwd_ax * sin(th1)
			var b0 := base_c + dir0 * r_bot
			var b1 := base_c + dir1 * r_bot
			var t0 := top_c + dir0 * r_top
			var t1 := top_c + dir1 * r_top
			st.set_uv(Vector2(float(s) / float(segs), 0.0)); st.add_vertex(b0)
			st.set_uv(Vector2(float(s + 1) / float(segs), 1.0)); st.add_vertex(t1)
			st.set_uv(Vector2(float(s + 1) / float(segs), 0.0)); st.add_vertex(b1)
			st.set_uv(Vector2(float(s) / float(segs), 0.0)); st.add_vertex(b0)
			st.set_uv(Vector2(float(s) / float(segs), 1.0)); st.add_vertex(t0)
			st.set_uv(Vector2(float(s + 1) / float(segs), 1.0)); st.add_vertex(t1)
	st.generate_normals()

	var sh := Shader.new()
	# Strictly zero return inside fragment(); cull_back cuts mobile cone overdraw in half
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;
uniform float night_factor = 0.0;
uniform float sunset_factor = 0.0;
uniform float rain_factor = 0.0;
varying vec3 v_wp;
void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float vfade = smoothstep(0.0, 0.24, UV.y) * (1.0 - smoothstep(0.68, 1.0, UV.y));
	float ndv = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.75);
	float dist = length(CAMERA_POSITION_WORLD - v_wp);
	float near_fade = smoothstep(24.0, 56.0, dist);
	float far_fade = 1.0 - smoothstep(380.0, 680.0, dist);
	float vis = (1.0 - night_factor * 0.98) * (1.0 - rain_factor * 0.95);
	vec3 col = mix(vec3(1.0, 0.94, 0.78), vec3(1.0, 0.66, 0.36), sunset_factor);
	ALBEDO = col;
	ALPHA = clamp(vfade * ndv * near_fade * far_fade * vis * mix(0.092, 0.145, sunset_factor), 0.0, 0.17);
}
"""
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = sh

	_beams_mi = MeshInstance3D.new()
	_beams_mi.name = "ScenicSunbeams"
	_beams_mi.mesh = st.commit()
	_beams_mi.material_override = _beam_mat
	_beams_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beams_mi.visibility_range_end = 680.0
	_tag(_beams_mi)
	add_child(_beams_mi)
