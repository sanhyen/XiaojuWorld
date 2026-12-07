extends RefCounted
## 沧溟古坊市 V7 · 分区环境声景（<=4 音频通道）、右手随身食饮/定制小物挂件、3.4m 室内柔和变焦与坐席隐身视效

const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")
const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")

const SAMPLE_RATE := 22050


## =====================================================================
## 一、分区 3D/环境声景（西海浪涌、大食坊烟火、水上戏韵、竹苑清泉）
## =====================================================================
static func build_soundscape(owner: Node) -> Dictionary:
	var bank := {}
	bank["port"] = _make_ambient_loop(0.08, 110.0, 0.45)     # 海港风涛与渔船木桨轻拍
	bank["market"] = _make_ambient_loop(0.10, 220.0, 0.25)   # 食坊灶沸锅蒸暖喧
	bank["opera"] = _make_ambient_loop(0.06, 392.0, 0.65)    # 水上丝竹徽音底韵
	bank["bamboo"] = _make_ambient_loop(0.05, 528.0, 0.50)   # 竹林微风与曲水清泉

	var amb_p := AudioStreamPlayer.new()
	amb_p.name = "BazaarZoneAmbience"
	amb_p.volume_db = -18.0
	owner.add_child(amb_p)

	var step_p := AudioStreamPlayer.new()
	step_p.name = "BazaarFootstepSFX"
	step_p.volume_db = -14.0
	owner.add_child(step_p)

	var coin_p := AudioStreamPlayer.new()
	coin_p.name = "BazaarCoinSFX"
	coin_p.volume_db = -10.0
	owner.add_child(coin_p)

	return {
		"bank": bank,
		"amb": amb_p,
		"step": step_p,
		"coin": coin_p,
		"stone_step": _make_click_wav(320.0, 0.055),
		"wood_step": _make_click_wav(195.0, 0.070),
		"coin_wav": _make_chime_wav(1174.66, 1567.98, 0.30),
		"cur_zone": "",
		"step_acc": 0.0,
		"last_pos": Vector3.ZERO,
	}


static func _make_ambient_loop(amp: float, base_hz: float, mod_hz: float) -> AudioStreamWAV:
	var n := SAMPLE_RATE * 2
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base_hz * 17.0)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := 0.65 + 0.35 * sin(TAU * mod_hz * t)
		var wn := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.90 + wn * 0.10
		var tone := sin(TAU * base_hz * t) * 0.25 + sin(TAU * base_hz * 1.5 * t) * 0.12
		var sample := clampf((lp * 0.72 + tone * 0.28) * env * amp, -0.45, 0.45)
		var iv := clampi(int(sample * 32767.0), -32767, 32767)
		data[i * 2] = iv & 0xFF
		data[i * 2 + 1] = (iv >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SAMPLE_RATE
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	w.data = data
	return w


static func _make_click_wav(hz: float, dur: float) -> AudioStreamWAV:
	var n := int(float(SAMPLE_RATE) * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 48.0)
		var s := (sin(TAU * hz * t) + 0.45 * sin(TAU * hz * 1.7 * t)) * env * 0.28
		var iv := clampi(int(s * 32767.0), -32767, 32767)
		data[i * 2] = iv & 0xFF
		data[i * 2 + 1] = (iv >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SAMPLE_RATE
	w.data = data
	return w


static func _make_chime_wav(f1: float, f2: float, dur: float) -> AudioStreamWAV:
	var n := int(float(SAMPLE_RATE) * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 9.0) * minf(1.0, t / 0.01)
		var f := f1 if t < dur * 0.42 else f2
		var s := sin(TAU * f * t) * env * 0.30
		var iv := clampi(int(s * 32767.0), -32767, 32767)
		data[i * 2] = iv & 0xFF
		data[i * 2 + 1] = (iv >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SAMPLE_RATE
	w.data = data
	return w


static func tick_soundscape(snd: Dictionary, player: Node3D, dt: float) -> void:
	if snd.is_empty() or player == null:
		return
	var p := player.global_position
	var amb := snd["amb"] as AudioStreamPlayer
	var zone := ""
	if LayoutV4.contains_footprint(Vector2(p.x, p.z), 4.0):
		if p.x <= -162.0 and p.z <= 232.0:
			zone = "bamboo"
		elif p.z >= 395.0 and p.x <= -95.0:
			zone = "opera"
		elif p.x <= -135.0 and p.z >= 275.0:
			zone = "port"
		elif p.z >= 332.0:
			zone = "port"
		else:
			zone = "market"

	if zone != str(snd["cur_zone"]):
		snd["cur_zone"] = zone
		if zone == "":
			if amb.playing:
				amb.stop()
		else:
			var bank: Dictionary = snd["bank"]
			if bank.has(zone):
				amb.stream = bank[zone] as AudioStreamWAV
				amb.play()

	var last_p: Vector3 = snd.get("last_pos", p)
	snd["last_pos"] = p
	if zone == "":
		return
	var horiz_d := Vector2(p.x - last_p.x, p.z - last_p.z).length()
	if horiz_d > 0.01 and horiz_d < 3.0 and (player is CharacterBody3D and (player as CharacterBody3D).is_on_floor()):
		var acc := float(snd["step_acc"]) + horiz_d
		if acc >= 0.78:
			acc = 0.0
			var step_p := snd["step"] as AudioStreamPlayer
			var is_wood := (p.z >= 324.0 or (p.x <= -170.0 and p.z >= 325.0))
			step_p.stream = snd["wood_step"] if is_wood else snd["stone_step"]
			step_p.play()
		snd["step_acc"] = acc


static func play_coin_sfx(snd: Dictionary) -> void:
	if snd.is_empty():
		return
	var cp := snd.get("coin") as AudioStreamPlayer
	if cp != null and snd.has("coin_wav"):
		cp.stream = snd["coin_wav"] as AudioStreamWAV
		cp.play()


## =====================================================================
## 二、右手随身食饮 / 定制古风小物挂件与夜间掌灯发光
## =====================================================================
static func apply_right_hand_prop(player: Node3D, mount: Node3D, item_id: String, lantern_light: OmniLight3D, night_f: float) -> String:
	if player == null or mount == null:
		return ""
	for c in mount.get_children():
		if c != lantern_light:
			c.queue_free()

	var id := item_id
	if id.is_empty():
		mount.visible = false
		if lantern_light != null:
			lantern_light.visible = false
		return ""

	var scale_v := 0.92
	var off_v := Vector3(0.0, -0.44, 0.16)
	match id:
		"hand_teacup", "hand_baozi":
			off_v = Vector3(0.0, -0.42, 0.12)
		"hand_tanghulu":
			off_v = Vector3(0.0, -0.44, 0.14)
		"hand_fish_lantern", "hand_rabbit_lantern", "hand_lotus_lantern":
			off_v = Vector3(0.0, -0.52, 0.24)
		"hand_umbrella":
			off_v = Vector3(-0.04, -0.35, 0.10)
			scale_v = 1.05

	var mi := BazaarAssetKit.spawn_mesh(mount, id, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_v), off_v), 120.0, false, "HandItem_" + id)
	mount.visible = (mi != null)
	var is_lantern := (id in ["hand_fish_lantern", "hand_rabbit_lantern", "hand_lotus_lantern"])
	if lantern_light != null:
		lantern_light.visible = is_lantern and (night_f > 0.12)
		lantern_light.light_energy = 1.1 + night_f * 1.35
	return id


## =====================================================================
## 三、V7 全坊 IndoorZone 3.4m 柔和变焦检测 & 坐席主角视觉隐身切换
## =====================================================================
static func update_indoor_camera_zone(player: Node3D, arch: Node3D) -> String:
	if player == null or arch == null or not arch.has_method("get_indoor_zones"):
		return ""
	var p := player.global_position
	var zones: Array = arch.call("get_indoor_zones")
	for zv in zones:
		var z := zv as Dictionary
		var c: Vector3 = z["center"]
		var sz: Vector3 = z["size"]
		var yaw := float(z.get("yaw", 0.0))
		var loc := Basis(Vector3.UP, -yaw) * (p - c)
		if absf(loc.x) <= sz.x * 0.5 and absf(loc.z) <= sz.z * 0.5 and absf(loc.y) <= sz.y * 0.5:
			var arm_lim := float(z.get("max_arm", 3.6))
			player.set_meta("external_indoor_max_arm", arm_lim)
			return str(z.get("id", ""))
	if player.has_meta("external_indoor_max_arm"):
		player.remove_meta("external_indoor_max_arm")
	return ""


static func set_player_visual_visible(player: Node3D, vis: bool) -> void:
	if player == null:
		return
	for ch in player.get_children():
		if ch is MeshInstance3D:
			(ch as MeshInstance3D).visible = vis
		elif ch is Node3D:
			var nm := str(ch.name)
			if nm == "Pivot" or nm == "SpringArm3D" or nm == "CollisionShape3D":
				continue
			for sub in ch.get_children():
				if sub is MeshInstance3D:
					(sub as MeshInstance3D).visible = vis
	player.set_meta("seated_mesh_hidden", not vis)
