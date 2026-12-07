extends Node3D
## 《海风星图 · 寻光之旅》望月屿流星雨礼花庆典 + 主角/御剑金色星尘尾迹系统。
## - 全程 GPU MultiMesh 合批绘制，全部关闭阴影投射（cast_shadow = OFF）
## - 庆典与星尘均未激活时自动关闭 _process，零每帧内存分配、零额外渲染开销

const CELEBRATION_DURATION := 28.0
const METEOR_COUNT := 36
const FIREWORK_SHELLS := 6
const SPARKS_PER_SHELL := 24
const FIREWORK_TOTAL := FIREWORK_SHELLS * SPARKS_PER_SHELL
const STARDUST_COUNT := 56

const SHELL_CENTERS: Array[Vector3] = [
	Vector3(512.0, 178.0, -622.0),
	Vector3(474.0, 184.0, -608.0),
	Vector3(546.0, 186.0, -644.0),
	Vector3(496.0, 193.0, -658.0),
	Vector3(528.0, 172.0, -584.0),
	Vector3(458.0, 188.0, -592.0)
]

const SHELL_COLORS: Array[Color] = [
	Color(1.0, 0.88, 0.48),
	Color(1.0, 0.64, 0.74),
	Color(0.58, 0.96, 0.88),
	Color(0.68, 0.84, 1.0),
	Color(0.92, 0.76, 1.0),
	Color(1.0, 0.78, 0.45)
]

var layer: Node = null
var player: CharacterBody3D = null

var _celebration_active: bool = false
var _celebration_elapsed: float = 0.0
var _stardust_enabled: bool = false

# GPU-batched MultiMesh nodes
var _meteor_mmi: MultiMeshInstance3D = null
var _meteor_mm: MultiMesh = null
var _firework_mmi: MultiMeshInstance3D = null
var _firework_mm: MultiMesh = null
var _stardust_mmi: MultiMeshInstance3D = null
var _stardust_mm: MultiMesh = null

# Pre-allocated meteor buffers (zero per-frame allocations)
var _m_pos: PackedVector3Array = PackedVector3Array()
var _m_dir: PackedVector3Array = PackedVector3Array()
var _m_speed: PackedFloat32Array = PackedFloat32Array()
var _m_age: PackedFloat32Array = PackedFloat32Array()
var _m_life: PackedFloat32Array = PackedFloat32Array()
var _m_scale: PackedFloat32Array = PackedFloat32Array()

# Pre-allocated firework buffers
var _fw_shell_age: PackedFloat32Array = PackedFloat32Array()
var _fw_shell_period: PackedFloat32Array = PackedFloat32Array()
var _fw_spark_dir: PackedVector3Array = PackedVector3Array()
var _fw_spark_speed: PackedFloat32Array = PackedFloat32Array()

# Pre-allocated stardust trail buffers
var _sd_pos: PackedVector3Array = PackedVector3Array()
var _sd_vel: PackedVector3Array = PackedVector3Array()
var _sd_age: PackedFloat32Array = PackedFloat32Array()
var _sd_life: PackedFloat32Array = PackedFloat32Array()
var _sd_cursor: int = 0
var _sd_emit_accum: float = 0.0
var _last_player_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _audio: AudioStreamPlayer = null
var _snd_celebrate: AudioStreamWAV = null
var _ready_done: bool = false


func setup(owner_layer: Node) -> void:
	if _ready_done:
		return
	layer = owner_layer
	if layer != null:
		var p_v: Variant = layer.get("player")
		if p_v is CharacterBody3D:
			player = p_v as CharacterBody3D
	_rng.seed = 20261124
	_build_meteors()
	_build_fireworks()
	_build_stardust()
	_build_audio()
	_ready_done = true
	set_process(false)
	print("STAR_CELEBRATION ready meteors=%d fireworks=%d stardust=%d" % [
		METEOR_COUNT, FIREWORK_TOTAL, STARDUST_COUNT
	])


func is_celebration_active() -> bool:
	return _celebration_active


func is_playing() -> bool:
	return _celebration_active


func is_stardust_enabled() -> bool:
	return _stardust_enabled


func play_celebration() -> void:
	if not _ready_done:
		return
	_celebration_active = true
	_celebration_elapsed = 0.0
	for i in range(METEOR_COUNT):
		_reset_meteor(i, true)
	for s in range(FIREWORK_SHELLS):
		_fw_shell_age[s] = -float(s) * 0.55
		_fw_shell_period[s] = 3.2 + float(s % 3) * 0.65
	if is_instance_valid(_meteor_mmi):
		_meteor_mmi.visible = true
	if is_instance_valid(_firework_mmi):
		_firework_mmi.visible = true
	if is_instance_valid(_audio):
		_ensure_celebrate_wav()
		if _snd_celebrate != null:
			_audio.stream = _snd_celebrate
			_audio.volume_db = -5.0
			_audio.play()
	set_process(true)


func set_stardust_enabled(enabled: bool) -> void:
	_stardust_enabled = enabled
	if not _ready_done:
		return
	if is_instance_valid(_stardust_mmi):
		_stardust_mmi.visible = enabled
	if not enabled:
		_hide_all_stardust()
		_has_last_pos = false
		if not _celebration_active:
			set_process(false)
	else:
		_has_last_pos = false
		set_process(true)


func _process(delta: float) -> void:
	if not _ready_done:
		set_process(false)
		return
	if player == null and layer != null:
		var p_v: Variant = layer.get("player")
		if p_v is CharacterBody3D:
			player = p_v as CharacterBody3D

	if _celebration_active:
		_step_celebration(delta)
	if _stardust_enabled:
		_step_stardust(delta)
	if not _celebration_active and not _stardust_enabled:
		set_process(false)


# ----------------------------------------------------------------
# Builders (all cast_shadow = OFF, restyle skip metas set)
# ----------------------------------------------------------------

func _make_unshaded_color_mat(alpha_mul: float = 1.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1.0, 1.0, 1.0, alpha_mul)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


func _build_meteors() -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(0.18, 0.18, 10.5)

	_meteor_mm = MultiMesh.new()
	_meteor_mm.transform_format = MultiMesh.TRANSFORM_3D
	_meteor_mm.use_colors = true
	_meteor_mm.mesh = mesh
	_meteor_mm.instance_count = METEOR_COUNT

	_m_pos.resize(METEOR_COUNT)
	_m_dir.resize(METEOR_COUNT)
	_m_speed.resize(METEOR_COUNT)
	_m_age.resize(METEOR_COUNT)
	_m_life.resize(METEOR_COUNT)
	_m_scale.resize(METEOR_COUNT)

	var zero_xf: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for i in range(METEOR_COUNT):
		_meteor_mm.set_instance_transform(i, zero_xf)
		_meteor_mm.set_instance_color(i, Color(1.0, 0.94, 0.72, 0.0))

	_meteor_mmi = MultiMeshInstance3D.new()
	_meteor_mmi.name = "CelebrationMeteors"
	_meteor_mmi.multimesh = _meteor_mm
	_meteor_mmi.material_override = _make_unshaded_color_mat(0.95)
	_meteor_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_meteor_mmi.extra_cull_margin = 160.0
	_meteor_mmi.visible = false
	_meteor_mmi.set_meta("_batch2_sky_done", true)
	_meteor_mmi.set_meta("b3_mi_done", true)
	_meteor_mmi.set_meta("b4_done", true)
	add_child(_meteor_mmi)


func _build_fireworks() -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.28
	mesh.height = 0.56
	mesh.radial_segments = 5
	mesh.rings = 3

	_firework_mm = MultiMesh.new()
	_firework_mm.transform_format = MultiMesh.TRANSFORM_3D
	_firework_mm.use_colors = true
	_firework_mm.mesh = mesh
	_firework_mm.instance_count = FIREWORK_TOTAL

	_fw_shell_age.resize(FIREWORK_SHELLS)
	_fw_shell_period.resize(FIREWORK_SHELLS)
	_fw_spark_dir.resize(FIREWORK_TOTAL)
	_fw_spark_speed.resize(FIREWORK_TOTAL)

	var zero_xf: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for i in range(FIREWORK_TOTAL):
		# Golden-angle Fibonacci sphere distribution per shell for symmetrical blooms
		var local_i: int = i % SPARKS_PER_SHELL
		var fy: float = 1.0 - (float(local_i) + 0.5) / float(SPARKS_PER_SHELL) * 2.0
		var rad_xy: float = sqrt(maxf(0.0, 1.0 - fy * fy))
		var theta: float = float(local_i) * 2.3999632 + float(i / SPARKS_PER_SHELL) * 0.7
		_fw_spark_dir[i] = Vector3(cos(theta) * rad_xy, fy, sin(theta) * rad_xy).normalized()
		_fw_spark_speed[i] = 10.0 + _rng.randf_range(-1.8, 3.2)
		_firework_mm.set_instance_transform(i, zero_xf)
		_firework_mm.set_instance_color(i, Color(1.0, 0.9, 0.6, 0.0))

	_firework_mmi = MultiMeshInstance3D.new()
	_firework_mmi.name = "CelebrationFireworks"
	_firework_mmi.multimesh = _firework_mm
	_firework_mmi.material_override = _make_unshaded_color_mat(0.95)
	_firework_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_firework_mmi.extra_cull_margin = 160.0
	_firework_mmi.visible = false
	_firework_mmi.set_meta("_batch2_sky_done", true)
	_firework_mmi.set_meta("b3_mi_done", true)
	_firework_mmi.set_meta("b4_done", true)
	add_child(_firework_mmi)


func _build_stardust() -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.085
	mesh.height = 0.17
	mesh.radial_segments = 4
	mesh.rings = 2

	_stardust_mm = MultiMesh.new()
	_stardust_mm.transform_format = MultiMesh.TRANSFORM_3D
	_stardust_mm.use_colors = true
	_stardust_mm.mesh = mesh
	_stardust_mm.instance_count = STARDUST_COUNT

	_sd_pos.resize(STARDUST_COUNT)
	_sd_vel.resize(STARDUST_COUNT)
	_sd_age.resize(STARDUST_COUNT)
	_sd_life.resize(STARDUST_COUNT)

	for i in range(STARDUST_COUNT):
		_sd_age[i] = 99.0
		_sd_life[i] = 1.0

	_stardust_mmi = MultiMeshInstance3D.new()
	_stardust_mmi.name = "PlayerGoldenStardust"
	_stardust_mmi.multimesh = _stardust_mm
	_stardust_mmi.material_override = _make_unshaded_color_mat(0.92)
	_stardust_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stardust_mmi.extra_cull_margin = 48.0
	_stardust_mmi.visible = false
	_stardust_mmi.set_meta("_batch2_sky_done", true)
	_stardust_mmi.set_meta("b3_mi_done", true)
	_stardust_mmi.set_meta("b4_done", true)
	add_child(_stardust_mmi)
	_hide_all_stardust()


func _build_audio() -> void:
	_audio = AudioStreamPlayer.new()
	_audio.name = "CelebrationSFX"
	add_child(_audio)


func _ensure_celebrate_wav() -> void:
	if _snd_celebrate != null:
		return
	var rate: int = 22050
	var dur: float = 1.15
	var count: int = int(dur * float(rate))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	var freqs: Array[float] = [523.25, 659.25, 783.99, 1046.50, 1318.51]
	for i in range(count):
		var t: float = float(i) / float(rate)
		var sig: float = 0.0
		for k in range(freqs.size()):
			var on: float = t - float(k) * 0.08
			if on >= 0.0:
				var env: float = sin(PI * minf(1.0, on / 0.04)) * exp(-on * 2.2)
				sig += sin(TAU * freqs[k] * on) * env * 0.22
		pcm.encode_s16(i * 2, clampi(int(sig * 24000.0), -32767, 32767))
	_snd_celebrate = AudioStreamWAV.new()
	_snd_celebrate.mix_rate = rate
	_snd_celebrate.format = AudioStreamWAV.FORMAT_16_BITS
	_snd_celebrate.data = pcm


# ----------------------------------------------------------------
# Per-Frame Steppers (zero heap allocations)
# ----------------------------------------------------------------

func _reset_meteor(idx: int, stagger: bool) -> void:
	# 75% over Moon Island (512, 165..215, -622), 25% over bay horizon so visible everywhere
	var center: Vector3 = Vector3(512.0, 196.0, -622.0) if (idx % 4 != 0) else Vector3(260.0, 158.0, 40.0)
	var span_xz: float = 125.0 if (idx % 4 != 0) else 240.0
	var start: Vector3 = center + Vector3(
		_rng.randf_range(-span_xz, span_xz),
		_rng.randf_range(-10.0, 28.0),
		_rng.randf_range(-span_xz, span_xz)
	)
	var dir: Vector3 = Vector3(_rng.randf_range(-0.82, -0.52), _rng.randf_range(-0.46, -0.26), _rng.randf_range(0.35, 0.65)).normalized()
	_m_pos[idx] = start
	_m_dir[idx] = dir
	_m_speed[idx] = _rng.randf_range(44.0, 68.0)
	_m_life[idx] = _rng.randf_range(1.6, 3.0)
	_m_age[idx] = _rng.randf_range(0.0, _m_life[idx]) if stagger else 0.0
	_m_scale[idx] = _rng.randf_range(0.75, 1.35)


func _step_celebration(delta: float) -> void:
	_celebration_elapsed += delta
	if _celebration_elapsed >= CELEBRATION_DURATION:
		_celebration_active = false
		if is_instance_valid(_meteor_mmi):
			_meteor_mmi.visible = false
		if is_instance_valid(_firework_mmi):
			_firework_mmi.visible = false
		return

	var master_fade: float = 1.0
	if _celebration_elapsed < 1.0:
		master_fade = _celebration_elapsed
	elif _celebration_elapsed > CELEBRATION_DURATION - 2.5:
		master_fade = clampf((CELEBRATION_DURATION - _celebration_elapsed) / 2.5, 0.0, 1.0)

	# Update Meteors
	for i in range(METEOR_COUNT):
		var age: float = _m_age[i] + delta
		var life: float = _m_life[i]
		if age >= life:
			_reset_meteor(i, false)
			age = 0.0
			life = _m_life[i]
		_m_age[i] = age
		var dir: Vector3 = _m_dir[i]
		var pos: Vector3 = _m_pos[i] + dir * (_m_speed[i] * age)
		var u: float = age / maxf(0.01, life)
		var alpha: float = sin(PI * clampf(u, 0.0, 1.0)) * master_fade
		var sc: float = _m_scale[i] * (0.65 + 0.35 * alpha)
		var b: Basis = Basis.looking_at(dir, Vector3.UP).scaled(Vector3(sc, sc, sc * 1.15))
		_meteor_mm.set_instance_transform(i, Transform3D(b, pos))
		var col: Color = Color(0.84, 0.96, 1.0, alpha) if (i % 3 == 0) else Color(1.0, 0.92, 0.66, alpha)
		_meteor_mm.set_instance_color(i, col)

	# Update Fireworks
	var zero_xf: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for s in range(FIREWORK_SHELLS):
		var sage: float = _fw_shell_age[s] + delta
		var period: float = _fw_shell_period[s]
		if sage >= period:
			sage -= period
		_fw_shell_age[s] = sage
		var center: Vector3 = SHELL_CENTERS[s]
		var base_col: Color = SHELL_COLORS[s]
		var base_idx: int = s * SPARKS_PER_SHELL
		if sage < 0.0:
			for k in range(SPARKS_PER_SHELL):
				_firework_mm.set_instance_transform(base_idx + k, zero_xf)
			continue
		var norm_t: float = clampf(sage / maxf(0.01, period * 0.78), 0.0, 1.0)
		var alive: bool = norm_t < 1.0
		var alpha_fw: float = (1.0 - norm_t * norm_t) * master_fade if alive else 0.0
		var drag_t: float = 1.0 - exp(-sage * 1.85)
		var grav_drop: float = 3.2 * sage * sage
		for k in range(SPARKS_PER_SHELL):
			var idx: int = base_idx + k
			if not alive or alpha_fw <= 0.01:
				_firework_mm.set_instance_transform(idx, zero_xf)
				continue
			var spark_p: Vector3 = center + _fw_spark_dir[idx] * (_fw_spark_speed[idx] * drag_t) - Vector3(0.0, grav_drop, 0.0)
			var sc_fw: float = lerpf(1.35, 0.28, norm_t)
			_firework_mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY.scaled(Vector3(sc_fw, sc_fw, sc_fw)), spark_p))
			var col_fw: Color = base_col.lerp(Color(1.0, 0.98, 0.88), (1.0 - norm_t) * 0.45)
			col_fw.a = alpha_fw
			_firework_mm.set_instance_color(idx, col_fw)


func _step_stardust(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var ppos: Vector3 = player.global_position
	var moved_dist: float = ppos.distance_to(_last_player_pos) if _has_last_pos else 0.0
	_last_player_pos = ppos
	_has_last_pos = true

	var in_sword_flight: bool = false
	if layer != null:
		var tp_v: Variant = layer.get("travel_play")
		if tp_v is Node and is_instance_valid(tp_v) and bool((tp_v as Node).get("in_flight")):
			in_sword_flight = true

	var speed: float = moved_dist / maxf(0.001, delta)
	var emit_rate: float = 28.0 if in_sword_flight else (14.0 if speed > 0.45 else 2.2)
	_sd_emit_accum += delta * emit_rate
	while _sd_emit_accum >= 1.0:
		_sd_emit_accum -= 1.0
		var idx: int = _sd_cursor
		_sd_cursor = (_sd_cursor + 1) % STARDUST_COUNT
		var spread: float = 0.45 if in_sword_flight else 0.28
		var y_off: float = _rng.randf_range(0.15, 0.72) if in_sword_flight else _rng.randf_range(0.08, 0.34)
		_sd_pos[idx] = ppos + Vector3(_rng.randf_range(-spread, spread), y_off, _rng.randf_range(-spread, spread))
		_sd_vel[idx] = Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(0.35, 0.95), _rng.randf_range(-0.35, 0.35))
		_sd_age[idx] = 0.0
		_sd_life[idx] = _rng.randf_range(0.85, 1.45)

	var zero_xf: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for i in range(STARDUST_COUNT):
		var age: float = _sd_age[i] + delta
		_sd_age[i] = age
		var life: float = _sd_life[i]
		if age >= life:
			_stardust_mm.set_instance_transform(i, zero_xf)
			continue
		var u: float = age / maxf(0.01, life)
		var pos: Vector3 = _sd_pos[i] + _sd_vel[i] * age
		var sc: float = sin(PI * clampf(u, 0.0, 1.0)) * 1.15
		_stardust_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), pos))
		var col: Color = Color(1.0, 0.89, 0.52, (1.0 - u) * 0.90)
		_stardust_mm.set_instance_color(i, col)


func _hide_all_stardust() -> void:
	if _stardust_mm == null:
		return
	var zero_xf: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for i in range(STARDUST_COUNT):
		_sd_age[i] = 99.0
		_stardust_mm.set_instance_transform(i, zero_xf)
