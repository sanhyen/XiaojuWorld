extends Node
## 海恩院程序化治愈音效合成器（零外部音频资源依赖）。

const SAMPLE_RATE := 22050
const PENTATONIC_NOTES_HZ := [
	523.25, 587.33, 659.25, 783.99, 880.00,
	1046.50, 1174.66, 1318.51, 1567.98, 1318.51,
	1174.66, 1046.50, 880.00, 783.99, 659.25, 587.33,
]

var _sfx_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _fw_players: Array[AudioStreamPlayer] = []
var _fw_player_cursor := 0
var _chime_wavs: Array[AudioStreamWAV] = []
var _splash_wav: AudioStreamWAV
var _whoosh_wav: AudioStreamWAV
var _fanfare_wav: AudioStreamWAV
var _carousel_wav: AudioStreamWAV
var _fw_launch_wav: AudioStreamWAV
var _fw_boom_wav: AudioStreamWAV
var _built := false


func _ready() -> void:
	pass


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "HaienSfxPlayer"
	_sfx_player.volume_db = -7.0
	add_child(_sfx_player)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "HaienMusicPlayer"
	_music_player.volume_db = -12.0
	add_child(_music_player)

	for fi in range(3):
		var fp := AudioStreamPlayer.new()
		fp.name = "HaienFireworkSfx_%d" % fi
		fp.volume_db = -6.0
		add_child(fp)
		_fw_players.append(fp)

	for hz in PENTATONIC_NOTES_HZ:
		_chime_wavs.append(_make_tone_wav(float(hz), 0.42, 0.28, true))
	_splash_wav = _make_noise_burst_wav(0.68, 0.35)
	_whoosh_wav = _make_noise_burst_wav(0.55, 0.20)
	_fanfare_wav = _make_chord_wav([523.25, 659.25, 783.99, 1046.50], 0.95)
	_carousel_wav = _make_musicbox_loop_wav()
	_fw_launch_wav = _make_fw_launch_wav()
	_fw_boom_wav = _make_fw_boom_wav()


func play_chime(idx: int) -> void:
	_ensure_built()
	if _chime_wavs.is_empty():
		return
	var i := posmod(idx, _chime_wavs.size())
	_sfx_player.stream = _chime_wavs[i]
	_sfx_player.volume_db = -8.0
	_sfx_player.play()


func play_splash() -> void:
	_ensure_built()
	_sfx_player.stream = _splash_wav
	_sfx_player.volume_db = -6.0
	_sfx_player.play()


func play_breeze_whoosh() -> void:
	_ensure_built()
	_sfx_player.stream = _whoosh_wav
	_sfx_player.volume_db = -10.0
	_sfx_player.play()


func play_stamp_fanfare() -> void:
	_ensure_built()
	_sfx_player.stream = _fanfare_wav
	_sfx_player.volume_db = -6.5
	_sfx_player.play()


func play_fanfare() -> void:
	play_stamp_fanfare()


func play_firework_launch() -> void:
	_ensure_built()
	if _fw_players.is_empty() or _fw_launch_wav == null:
		return
	var p := _fw_players[_fw_player_cursor % _fw_players.size()]
	_fw_player_cursor += 1
	p.stream = _fw_launch_wav
	p.volume_db = -10.5
	p.pitch_scale = randf_range(0.92, 1.12)
	p.play()


func play_firework_burst() -> void:
	_ensure_built()
	if _fw_players.is_empty() or _fw_boom_wav == null:
		return
	var p := _fw_players[_fw_player_cursor % _fw_players.size()]
	_fw_player_cursor += 1
	p.stream = _fw_boom_wav
	p.volume_db = -5.5
	p.pitch_scale = randf_range(0.86, 1.14)
	p.play()


func start_carousel_music() -> void:
	_ensure_built()
	if _music_player.playing and _music_player.stream == _carousel_wav:
		return
	_music_player.stream = _carousel_wav
	_music_player.volume_db = -11.5
	_music_player.play()


func stop_carousel_music() -> void:
	if _music_player != null and is_instance_valid(_music_player):
		_music_player.stop()


func _make_tone_wav(freq: float, dur: float, amp: float, bell: bool) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * (6.2 if bell else 3.2)) * minf(1.0, t / 0.012)
		var s := sin(TAU * freq * t) + 0.32 * sin(TAU * freq * 2.0 * t) * exp(-t * 9.0)
		var v := clampi(int(s * env * amp * 32767.0), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	return _wrap_wav(data, false)


func _make_chord_wav(freqs: Array, dur: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var acc := 0.0
		for k in range(freqs.size()):
			var onset := float(k) * 0.08
			if t >= onset:
				var dt := t - onset
				var env := exp(-dt * 3.4) * minf(1.0, dt / 0.015)
				acc += sin(TAU * float(freqs[k]) * dt) * env * 0.25
		var v := clampi(int(acc * 0.85 * 32767.0), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	return _wrap_wav(data, false)


func _make_noise_burst_wav(dur: float, amp: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261128
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		var env := sin(clampf(u, 0.0, 1.0) * PI) * exp(-u * 1.4)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.16)
		var v := clampi(int(lp * env * amp * 32767.0), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	return _wrap_wav(data, false)


func _make_musicbox_loop_wav() -> AudioStreamWAV:
	var notes := [523.25, 659.25, 783.99, 1046.50, 880.0, 783.99, 659.25, 587.33]
	var step_dur := 0.36
	var total_dur := step_dur * float(notes.size())
	var n := int(SAMPLE_RATE * total_dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var step := int(t / step_dur) % notes.size()
		var lt := fmod(t, step_dur)
		var f := float(notes[step])
		var env := exp(-lt * 5.2) * minf(1.0, lt / 0.015)
		var s := sin(TAU * f * lt) + 0.25 * sin(TAU * f * 2.0 * lt)
		var v := clampi(int(s * env * 0.20 * 32767.0), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	return _wrap_wav(data, true)


func _make_fw_launch_wav() -> AudioStreamWAV:
	var dur := 0.65
	var n := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130
	var lp := 0.0
	var hp := 0.0
	var prev_x := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		var env := sin(clampf(u, 0.0, 1.0) * PI) * (1.0 - 0.35 * u)
		var raw := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, lerpf(0.22, 0.48, u))
		hp = 0.90 * (hp + lp - prev_x)
		prev_x = lp
		var whistle := sin(TAU * lerpf(580.0, 1450.0, u) * t) * 0.14
		var s := hp * 0.65 + whistle
		var v := clampi(int(s * env * 0.30 * 32767.0), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	return _wrap_wav(data, false)


func _make_fw_boom_wav() -> AudioStreamWAV:
	var dur := 1.25
	var n := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261131
	var lp := 0.0
	var crackle := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var raw := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.07)
		var boom := (sin(TAU * lerpf(115.0, 48.0, minf(1.0, t * 4.5)) * t) * 0.55 + lp * 0.95) * exp(-t * 5.8)
		var snap := raw * exp(-t * 42.0) * 0.65
		if t > 0.20 and t < 1.12 and rng.randf() < 0.016:
			crackle = rng.randf_range(-1.0, 1.0) * 0.55
		crackle *= 0.86
		var s := boom + snap + crackle * exp(-maxf(0.0, t - 0.20) * 2.2)
		var v := clampi(int(s * 0.52 * 32767.0), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	return _wrap_wav(data, false)


func _wrap_wav(pcm: PackedByteArray, loop: bool) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SAMPLE_RATE
	w.stereo = false
	w.data = pcm
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(pcm.size() / 2)
	return w
