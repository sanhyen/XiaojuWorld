extends Node3D
## 海恩院 v15 四大特色机械与高空游乐设施（全部迁入对应主题区围合院落/场馆 + 无遮挡 360° 自由观景视角）：
## ④ 「海月双层」星海旋转木马（室内玻璃花房双层木马宫 · 潮汐奇幻庭院）
## ⑤ 「乘风帆影」海风海盗船（海港船坞围院 · 逐浪探险港湾，±62° 面海大摆荡）
## ⑥ 「云端听风」30m 高空旋转飞椅（海拔 32m 云境星辰高地）
## ⑦ 「汐光云梯」42m 双模全景跳楼塔（海拔 32m 云境高地，顶达 78m，[1] 柔光观海 / [2] 乘风失重）

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const HaienMats = preload("res://scripts/renewal/haien_park/haien_materials.gd")
const HaienTerrain = preload("res://scripts/renewal/haien_park/haien_terrain_and_paths.gd")
const HaienHero = preload("res://scripts/renewal/haien_park/haien_hero_kit.gd")

var layer: Node
var mats_helper: RefCounted
var audio: Node
var ride_helper: Node
var mats: Dictionary = {}
var _stamp_cb: Callable = Callable()
var _body_struct: StaticBody3D
var _body_rail: StaticBody3D

# 4. 旋转木马
var _carousel_pos := Vector3(476.0, 23.0, 166.0)
var _carousel_rotor: Node3D
var _carousel_horses: Array[Dictionary] = []
var _carousel_music: AudioStreamPlayer3D

# 5. 海盗船
var _pirate_pos := Vector3(668.0, 26.5, 128.0)
var _pirate_pivot: Node3D
var _pirate_seat: Node3D
var _pirate_hull_mesh: Node3D

# 6. 高空飞椅
var _swing_pos := Vector3(594.0, 32.0, 46.0)
var _swing_crown: Node3D
var _swing_chairs: Array[Node3D] = []
var _swing_seat: Node3D

# 7. 双模跳楼塔
var _drop_pos := Vector3(476.0, 32.0, 42.0)
var _drop_gondola: Node3D
var _drop_mode := 0 # 0=柔光观海, 1=乘风失重
var _drop_y := 1.4
var _drop_cycle_t := 0.0

var _time := 0.0
var _riding_id := ""
var _prompt_text := ""
var _e_was_down := false
var _lod_accum := 0.0


var _flat_build_step: int = 0


func step_build(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, p_ride_helper: Node, heights: Dictionary, stamp_cb: Callable) -> bool:
	if _flat_build_step >= 2:
		return true
	if _flat_build_step == 0:
		layer = owner_layer
		mats_helper = p_mats_helper
		audio = p_audio
		ride_helper = p_ride_helper
		_stamp_cb = stamp_cb
		mats = mats_helper.build_all()

		_body_struct = StaticBody3D.new()
		_body_struct.name = "HaienFlatRidesStruct"
		_body_struct.collision_layer = 1
		_body_struct.collision_mask = 0
		add_child(_body_struct)

		_body_rail = StaticBody3D.new()
		_body_rail.name = "HaienFlatRidesCameraSafe"
		_body_rail.collision_layer = 2
		_body_rail.collision_mask = 0
		add_child(_body_rail)

		_carousel_pos = Vector3(HaienTerrain.CAROUSEL_XZ.x, float(heights.get("carousel", 23.0)) + 0.16, HaienTerrain.CAROUSEL_XZ.y)
		_pirate_pos = Vector3(HaienTerrain.PIRATE_XZ.x, float(heights.get("pirate", 26.5)) + 0.18, HaienTerrain.PIRATE_XZ.y)
		_swing_pos = Vector3(HaienTerrain.SWING_XZ.x, float(heights.get("swing", 32.0)) + 0.18, HaienTerrain.SWING_XZ.y)
		_drop_pos = Vector3(HaienTerrain.DROP_TOWER_XZ.x, float(heights.get("drop", 32.0)) + 0.18, HaienTerrain.DROP_TOWER_XZ.y)

		_build_carousel()
		_build_pirate_ship()
		_flat_build_step = 1
		return false
	if _flat_build_step == 1:
		_build_sky_swing()
		_build_drop_tower()
		set_process(true)
		_flat_build_step = 2
		return true
	return true


func setup(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, p_ride_helper: Node, heights: Dictionary, stamp_cb: Callable) -> void:
	layer = owner_layer
	mats_helper = p_mats_helper
	audio = p_audio
	ride_helper = p_ride_helper
	_stamp_cb = stamp_cb
	mats = mats_helper.build_all()

	_body_struct = StaticBody3D.new()
	_body_struct.name = "HaienFlatRidesStruct"
	_body_struct.collision_layer = 1
	_body_struct.collision_mask = 0
	add_child(_body_struct)

	_body_rail = StaticBody3D.new()
	_body_rail.name = "HaienFlatRidesCameraSafe"
	_body_rail.collision_layer = 2
	_body_rail.collision_mask = 0
	add_child(_body_rail)

	_carousel_pos = Vector3(HaienTerrain.CAROUSEL_XZ.x, float(heights.get("carousel", 23.0)) + 0.16, HaienTerrain.CAROUSEL_XZ.y)
	_pirate_pos = Vector3(HaienTerrain.PIRATE_XZ.x, float(heights.get("pirate", 26.5)) + 0.18, HaienTerrain.PIRATE_XZ.y)
	_swing_pos = Vector3(HaienTerrain.SWING_XZ.x, float(heights.get("swing", 32.0)) + 0.18, HaienTerrain.SWING_XZ.y)
	_drop_pos = Vector3(HaienTerrain.DROP_TOWER_XZ.x, float(heights.get("drop", 32.0)) + 0.18, HaienTerrain.DROP_TOWER_XZ.y)

	_build_carousel()
	_build_pirate_ship()
	_build_sky_swing()
	_build_drop_tower()
	set_process(true)


func _add_col_cyl(body: StaticBody3D, pos: Vector3, rad: float, h: float) -> void:
	var sh := CylinderShape3D.new()
	sh.radius = rad
	sh.height = h
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)


func _add_col_box(body: StaticBody3D, xf: Transform3D, size: Vector3) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	body.add_child(cs)


func _add_col_beam(body: StaticBody3D, a: Vector3, b: Vector3, rad: float) -> void:
	var v := b - a
	var l := v.length()
	if l < 0.05:
		return
	var up := v / l
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right := ref.cross(up).normalized()
	var fwd := right.cross(up).normalized()
	_add_col_box(body, Transform3D(Basis(right, up, -fwd), (a + b) * 0.5), Vector3(rad * 2.0, l, rad * 2.0))


func get_prompt_text() -> String:
	return _prompt_text


func qa_board_ride(ride_id: String) -> bool:
	if ride_helper == null or ride_helper.is_riding():
		return false
	match ride_id:
		"carousel":
			_board_carousel()
			return true
		"pirate":
			_board_pirate()
			return true
		"swing":
			_board_swing()
			return true
		"drop":
			_board_drop()
			return true
	return false


func qa_dismount() -> void:
	if ride_helper != null and ride_helper.is_riding():
		ride_helper.dismount()


func _build_carousel() -> void:
	var root := Node3D.new()
	root.name = "HaienCarousel"
	root.position = _carousel_pos
	add_child(root)

	var mb := MeshLib.new()
	mb.begin("castle_marble")
	mb.cylinder(Vector3(0, 0.0, 0), Vector3(0, 0.45, 0), 11.4, 24, true)
	mb.cylinder(Vector3(0, 0.4, 0), Vector3(0, 10.2, 0), 1.7, 14, true)
	_add_col_cyl(_body_struct, _carousel_pos + Vector3(0, 0.22, 0), 11.4, 0.46)
	_add_col_cyl(_body_struct, _carousel_pos + Vector3(0, 5.3, 0), 1.80, 10.4)
	# 防撞入旋转木马内盘与立柱群的柔顺 Layer-2 围栏环带（外缘留出登乘观景台阶）
	_add_col_cyl(_body_rail, _carousel_pos + Vector3(0, 1.3, 0), 9.6, 2.2)
	mb.begin("sea_tile")
	mb.cylinder(Vector3(0, 9.6, 0), Vector3(0, 10.15, 0), 11.2, 24, true)
	mb.begin("gold_brass")
	mb.ring(Vector3(0, 9.6, 0), Vector3.UP, 11.25, 0.16, 24, 5)
	var bm := mb.build(mats)
	if bm != null:
		var bmi := MeshInstance3D.new()
		bmi.mesh = bm
		HaienMats.tag_mesh(bmi, 1100.0, true)
		root.add_child(bmi)
	HaienHero.spawn_mesh(root, "swing_crown_canopy", Transform3D(Basis.IDENTITY.scaled(Vector3(1.06, 0.65, 1.06)), Vector3(0, 9.85, 0)), 1300.0, true)

	_carousel_rotor = Node3D.new()
	_carousel_rotor.name = "CarouselRotor"
	root.add_child(_carousel_rotor)

	var rb := MeshLib.new()
	rb.begin("wood_deck")
	rb.cylinder(Vector3(0, 0.45, 0), Vector3(0, 0.72, 0), 9.8, 20, true)
	rb.cylinder(Vector3(0, 4.9, 0), Vector3(0, 5.18, 0), 7.5, 18, true)
	rb.begin("gold_brass")
	rb.ring(Vector3(0, 5.2, 0), Vector3.UP, 7.5, 0.14, 24, 6)
	rb.ring(Vector3(0, 9.7, 0), Vector3.UP, 10.0, 0.16, 24, 6)
	var rm := rb.build(mats)
	if rm != null:
		var rmi := MeshInstance3D.new()
		rmi.mesh = rm
		HaienMats.tag_mesh(rmi, 1000.0, true)
		_carousel_rotor.add_child(rmi)

	for layer_i in [0, 1]:
		var cnt := 10 if layer_i == 0 else 6
		var rad := 7.4 if layer_i == 0 else 5.3
		var base_h := 1.4 if layer_i == 0 else 5.8
		for i in range(cnt):
			var a := TAU * float(i) / float(cnt)
			var h_node := Node3D.new()
			h_node.position = Vector3(cos(a) * rad, base_h, sin(a) * rad)
			h_node.rotation.y = -a
			var hb := MeshLib.new()
			hb.begin("gold_brass")
			hb.cylinder(Vector3(0, -0.7, 0), Vector3(0, 3.6, 0), 0.08, 6, true)
			var hm := hb.build(mats)
			if hm != null:
				var hmi := MeshInstance3D.new()
				hmi.mesh = hm
				HaienMats.tag_mesh(hmi, 850.0, false)
				h_node.add_child(hmi)
			HaienHero.spawn_mesh(h_node, "beluga_whale_ivory" if i % 2 == 0 else "beluga_whale_aqua", Transform3D.IDENTITY, 850.0, false)
			_carousel_rotor.add_child(h_node)
			_carousel_horses.append({"node": h_node, "base_y": base_h, "phase": float(i) * 0.8 + float(layer_i) * 1.5})

	_carousel_music = AudioStreamPlayer3D.new()
	_carousel_music.max_distance = 44.0
	_carousel_music.volume_db = -14.0
	_carousel_music.position = _carousel_pos + Vector3(0, 4.0, 0)
	if audio != null and audio.has_method("get_carousel_stream"):
		_carousel_music.stream = audio.call("get_carousel_stream")
	add_child(_carousel_music)
	if _carousel_music.stream != null:
		_carousel_music.play()

	_add_sign(_carousel_pos + Vector3(0, 11.4, 15.2), "④「海月双层」玻璃花房旋转木马宫\n[E 乘骑白鲸座骑]")


func _build_pirate_ship() -> void:
	var root := Node3D.new()
	root.name = "HaienPirateShip"
	root.position = _pirate_pos
	root.rotation.y = 0.0 # 面向浩瀚东海大摆荡！
	add_child(root)

	var mb := MeshLib.new()
	mb.begin("wet_stone")
	for sx_f in [-7.4, 7.4]:
		for sz_f in [-3.8, 3.8]:
			mb.cylinder(Vector3(sx_f, 0.0, sz_f), Vector3(sx_f, 1.1, sz_f), 1.05, 8, true)
	mb.begin("steel_white")
	for sx in [-1.0, 1.0]:
		mb.beam(Vector3(-7.4, 0.0, sx * 3.8), Vector3(0.0, 16.0, sx * 1.8), 0.58)
		mb.beam(Vector3(7.4, 0.0, sx * 3.8), Vector3(0.0, 16.0, sx * 1.8), 0.58)
		_add_col_beam(_body_struct, _pirate_pos + Vector3(-7.4, 0.0, sx * 3.8), _pirate_pos + Vector3(0.0, 16.0, sx * 1.8), 0.58)
		_add_col_beam(_body_struct, _pirate_pos + Vector3(7.4, 0.0, sx * 3.8), _pirate_pos + Vector3(0.0, 16.0, sx * 1.8), 0.58)
	mb.begin("wrought_iron")
	for sx in [-1.0, 1.0]:
		var p_l0 := Vector3(-7.4 * 0.72, 4.5, sx * 3.24)
		var p_r0 := Vector3(7.4 * 0.72, 4.5, sx * 3.24)
		var p_l1 := Vector3(-7.4 * 0.36, 10.2, sx * 2.52)
		var p_r1 := Vector3(7.4 * 0.36, 10.2, sx * 2.52)
		mb.beam(p_l0, p_r1, 0.22)
		mb.beam(p_r0, p_l1, 0.22)
		mb.beam(p_l0, p_r0, 0.24)
	mb.begin("steel_white")
	mb.cylinder(Vector3(0, 16.0, -2.5), Vector3(0, 16.0, 2.5), 0.48, 8, true)
	mb.begin("wood_deck")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 0)), Vector3(17.5, 0.5, 10.0), 0.35)
	_add_col_box(_body_struct, Transform3D(Basis.IDENTITY, _pirate_pos + Vector3(0, 0.25, 0)), Vector3(17.5, 0.5, 10.0))
	# 摆荡安全护区（南北两侧护栏防止误穿船体摆区，西侧留敞开登船口）
	for sz: float in [-4.5, 4.5]:
		_add_col_box(_body_rail, Transform3D(Basis.IDENTITY, _pirate_pos + Vector3(0, 1.25, sz)), Vector3(16.0, 1.6, 0.55))
	var sm := mb.build(mats)
	if sm != null:
		var smi := MeshInstance3D.new()
		smi.mesh = sm
		HaienMats.tag_mesh(smi, 1300.0, true)
		root.add_child(smi)

	_pirate_pivot = Node3D.new()
	_pirate_pivot.position = Vector3(0, 16.0, 0)
	root.add_child(_pirate_pivot)

	var hb := MeshLib.new()
	hb.begin("steel_white")
	hb.beam(Vector3(0, 0, -1.6), Vector3(0, -12.4, -1.6), 0.28)
	hb.beam(Vector3(0, 0, 1.6), Vector3(0, -12.4, 1.6), 0.28)
	# 船舱专属排座（含面向 +X 船首的座椅靠背与压杠）
	hb.begin("coral_accent")
	hb.box(Transform3D(Basis.IDENTITY, Vector3(4.2, -11.18, 0.0)), Vector3(0.76, 0.18, 2.2), 0.35)
	hb.box(Transform3D(Basis.IDENTITY, Vector3(3.84, -10.74, 0.0)), Vector3(0.18, 0.76, 2.2), 0.35)
	hb.begin("gold_brass")
	hb.beam(Vector3(4.56, -10.80, -1.0), Vector3(4.56, -10.80, 1.0), 0.08)
	var hm := hb.build(mats)
	if hm != null:
		var hmi := MeshInstance3D.new()
		hmi.mesh = hm
		HaienMats.tag_mesh(hmi, 1250.0, true)
		_pirate_pivot.add_child(hmi)
		_pirate_hull_mesh = hmi
	HaienHero.spawn_mesh(_pirate_pivot, "pirate_ship_hull", Transform3D(Basis.IDENTITY, Vector3(0, -13.10, 0)), 1250.0, true)

	_pirate_seat = Node3D.new()
	_pirate_seat.position = Vector3(4.2, -11.44, 0.0)
	_pirate_pivot.add_child(_pirate_seat)

	_add_sign(_pirate_pos + Vector3(-11.5, 4.5, 0.0), "⑤「乘风帆影」海风海盗大帆船\n[E 登船面海摆荡 ±62°]")


func _build_sky_swing() -> void:
	var root := Node3D.new()
	root.name = "HaienSkySwing"
	root.position = _swing_pos
	add_child(root)

	var mb := MeshLib.new()
	mb.begin("castle_marble")
	mb.cylinder(Vector3(0, 0, 0), Vector3(0, 32.0, 0), 1.75, 14, true)
	mb.begin("sea_tile")
	mb.cylinder(Vector3(0, 0, 0), Vector3(0, 1.2, 0), 6.8, 16, true)
	_add_col_cyl(_body_struct, _swing_pos + Vector3(0, 16.0, 0), 1.82, 32.0)
	_add_col_cyl(_body_struct, _swing_pos + Vector3(0, 0.65, 0), 6.85, 1.30)
	mb.begin("glow_aqua")
	mb.ring(Vector3(0, 18.0, 0), Vector3.UP, 2.1, 0.16, 20, 6)
	var sm := mb.build(mats)
	if sm != null:
		var smi := MeshInstance3D.new()
		smi.mesh = sm
		HaienMats.tag_mesh(smi, 1450.0, true)
		root.add_child(smi)

	_swing_crown = Node3D.new()
	_swing_crown.position = Vector3(0, 26.0, 0)
	root.add_child(_swing_crown)
	HaienHero.spawn_mesh(_swing_crown, "swing_crown_canopy", Transform3D.IDENTITY, 1450.0, true)

	for i in range(16):
		var a := TAU * float(i) / 16.0
		var ch := Node3D.new()
		ch.position = Vector3(cos(a) * 8.8, 0.0, sin(a) * 8.8)
		ch.rotation.y = -a
		var chb := MeshLib.new()
		chb.begin("gold_brass")
		chb.cylinder(Vector3(-0.42, 0, 0), Vector3(-0.42, -8.55, 0), 0.045, 5, true)
		chb.cylinder(Vector3(0.42, 0, 0), Vector3(0.42, -8.55, 0), 0.045, 5, true)
		var chm := chb.build(mats)
		if chm != null:
			var chmi := MeshInstance3D.new()
			chmi.mesh = chm
			HaienMats.tag_mesh(chmi, 1200.0, false)
			ch.add_child(chmi)
		HaienHero.spawn_mesh(ch, "swing_chair", Transform3D(Basis.IDENTITY, Vector3(0, -9.44, 0)), 1200.0, false)
		_swing_crown.add_child(ch)
		_swing_chairs.append(ch)
		if i == 0:
			_swing_seat = Node3D.new()
			_swing_seat.position = Vector3(0, -9.62, 0.02)
			ch.add_child(_swing_seat)

	_add_sign(_swing_pos + Vector3(0, 5.2, 15.5), "⑥「云端听风」30m 高空旋转飞椅\n[E 乘风升空 360° 瞰海]")


func _build_drop_tower() -> void:
	var root := Node3D.new()
	root.name = "HaienDropTower"
	root.position = _drop_pos
	add_child(root)

	var mb := MeshLib.new()
	mb.begin("wet_stone")
	mb.cylinder(Vector3(0, 0, 0), Vector3(0, 0.55, 0), 3.6, 12, true)
	mb.begin("steel_white")
	for sx in [-1.8, 1.8]:
		for sz in [-1.8, 1.8]:
			mb.cylinder(Vector3(sx, 0, sz), Vector3(sx * 0.7, 42.0, sz * 0.7), 0.34, 8, true)
			_add_col_beam(_body_struct, _drop_pos + Vector3(sx, 0, sz), _drop_pos + Vector3(sx * 0.7, 42.0, sz * 0.7), 0.42)
	_add_col_cyl(_body_struct, _drop_pos + Vector3(0, 0.28, 0), 3.4, 0.65)
	_add_col_cyl(_body_rail, _drop_pos + Vector3(0, 1.2, 0), 2.9, 2.4)
	mb.begin("wrought_iron")
	for h in range(4, 38, 6):
		var h0 := float(h)
		var h1 := float(h + 6)
		var k0 := lerpf(1.0, 0.7, h0 / 42.0) * 1.8
		var k1 := lerpf(1.0, 0.7, h1 / 42.0) * 1.8
		for side: float in [-1.0, 1.0]:
			mb.beam(Vector3(-k0, h0, side * k0), Vector3(k1, h1, side * k1), 0.14)
			mb.beam(Vector3(k0, h0, side * k0), Vector3(-k1, h1, side * k1), 0.14)
			mb.beam(Vector3(side * k0, h0, -k0), Vector3(side * k1, h1, k1), 0.14)
			mb.beam(Vector3(side * k0, h0, k0), Vector3(side * k1, h1, -k1), 0.14)
	for h in range(4, 42, 6):
		mb.begin("aqua_metal")
		mb.ring(Vector3(0, float(h), 0), Vector3.UP, lerpf(2.55, 1.9, float(h) / 42.0), 0.14, 12, 5)
	mb.begin("quartz_trim")
	mb.cylinder(Vector3(0, 41.6, 0), Vector3(0, 42.8, 0), 2.15, 12, true)
	var sm := mb.build(mats)
	if sm != null:
		var smi := MeshInstance3D.new()
		smi.mesh = sm
		HaienMats.tag_mesh(smi, 1500.0, true)
		root.add_child(smi)
	HaienHero.spawn_mesh(root, "castle_spire_finial", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.85), Vector3(0, 42.6, 0)), 1500.0, false)

	_drop_gondola = Node3D.new()
	_drop_gondola.position = Vector3(0, 1.4, 0)
	root.add_child(_drop_gondola)

	var gb := MeshLib.new()
	gb.begin("gold_brass")
	gb.ring(Vector3(0, 0, 0), Vector3.UP, 4.7, 0.55, 20, 6)
	gb.begin("sand_timber")
	gb.ring(Vector3(0, 0.45, 0), Vector3.UP, 4.2, 0.18, 20, 4)
	gb.begin("crystal_dome")
	gb.ring(Vector3(0, 1.1, 0), Vector3.UP, 4.7, 0.25, 20, 6)
	# 外环 8 座观景座椅（朝外 +Z 等径向方向）
	for si in range(8):
		var sa := TAU * float(si) / 8.0
		var sdir := Vector3(sin(sa), 0.0, cos(sa))
		var sb := Basis(sdir.cross(Vector3.UP).normalized(), Vector3.UP, -sdir)
		gb.begin("coral_accent")
		gb.box(Transform3D(sb, sdir * 4.80 + Vector3(0.0, 0.28, 0.0)), Vector3(1.0, 0.18, 0.72), 0.35)
		gb.box(Transform3D(sb, sdir * 4.46 + Vector3(0.0, 0.72, 0.0)), Vector3(0.96, 0.78, 0.16), 0.35)
	var gm := gb.build(mats)
	if gm != null:
		var gmi := MeshInstance3D.new()
		gmi.mesh = gm
		HaienMats.tag_mesh(gmi, 1300.0, true)
		_drop_gondola.add_child(gmi)

	_add_sign(_drop_pos + Vector3(0, 5.2, 14.5), "⑦「汐光云梯」78m 海拔双模跳楼塔\n[E 乘座舱 · 1 柔光观海 / 2 乘风失重]")


func _process(delta: float) -> void:
	var p := _player()
	var d := p.global_position.distance_to(Vector3(568.0, 27.5, 260.0)) if p != null else 0.0
	var sim_dt := delta
	if d > 420.0 and _riding_id.is_empty():
		_lod_accum += delta
		if _lod_accum < 0.08:
			return
		sim_dt = _lod_accum
		_lod_accum = 0.0

	_time += sim_dt
	_step_carousel(sim_dt)
	_step_pirate(sim_dt)
	_step_swing(sim_dt)
	_step_drop_tower(sim_dt)
	_update_interaction_and_camera()


func _step_carousel(dt: float) -> void:
	if _carousel_rotor != null:
		_carousel_rotor.rotate_y(dt * 0.42)
	for hd in _carousel_horses:
		var hn := hd["node"] as Node3D
		if is_instance_valid(hn):
			hn.position.y = float(hd["base_y"]) + sin(_time * 2.2 + float(hd["phase"])) * 0.36


func _step_pirate(_dt: float) -> void:
	if _pirate_pivot != null:
		_pirate_pivot.rotation.z = sin(_time * 0.92) * 1.08


func _step_swing(dt: float) -> void:
	if _swing_crown != null:
		_swing_crown.rotate_y(dt * 0.78)
		_swing_crown.position.y = 22.0 + sin(_time * 0.35) * 5.2
		_swing_crown.rotation.z = sin(_time * 0.42) * 0.14
	for ch in _swing_chairs:
		if is_instance_valid(ch):
			ch.rotation.z = 0.32


func _step_drop_tower(dt: float) -> void:
	_drop_cycle_t += dt
	var cyc := fmod(_drop_cycle_t, 18.0)
	if _drop_mode == 0:
		if cyc < 7.0:
			_drop_y = lerpf(1.4, 39.5, cyc / 7.0)
		elif cyc < 12.0:
			_drop_y = 39.5
		else:
			_drop_y = lerpf(39.5, 1.4, (cyc - 12.0) / 6.0)
	else:
		if cyc < 9.0:
			_drop_y = lerpf(1.4, 40.2, cyc / 9.0)
		elif cyc < 11.2:
			_drop_y = 40.2
		elif cyc < 13.0:
			var t := (cyc - 11.2) / 1.8
			_drop_y = lerpf(40.2, 2.2, t * t)
		else:
			_drop_y = lerpf(2.2, 1.4, (cyc - 13.0) / 5.0)
	if _drop_gondola != null:
		_drop_gondola.position.y = _drop_y
		_drop_gondola.rotate_y(dt * (0.48 if _drop_mode == 0 else 0.16))


func _update_interaction_and_camera() -> void:
	_prompt_text = ""
	var p := _player()
	if p == null or ride_helper == null:
		return
	var e_down := Input.is_key_pressed(KEY_E)
	var e_just := e_down and not _e_was_down
	_e_was_down = e_down

	if not _riding_id.is_empty():
		match _riding_id:
			"carousel":
				if not _carousel_horses.is_empty():
					var hn := _carousel_horses[0]["node"] as Node3D
					var fwd := -hn.global_transform.basis.z
					ride_helper.update_pose(hn.global_position + Vector3(0, 0.62, 0.08), fwd, Vector3.UP, 7.6, 1.38, 0.45, 0.0)
				_prompt_text = "④「海月双层」木马宫 · 鼠标/A·D 自由 360° 环视（人随视角转）· [V] 切视角 · [R] 回正 · [E/F] 下马"
			"pirate":
				if _pirate_seat != null:
					var fwd := _pirate_seat.global_transform.basis.x
					ride_helper.update_pose(_pirate_seat.global_position, fwd, _pirate_seat.global_transform.basis.y, 11.5, 1.50, 0.55, 0.25)
				_prompt_text = "⑤「乘风帆影」海盗船 · 鼠标/A·D 自由 360° 环视（人随视角转）· [V] 切视角 · [R] 回正 · [E/F] 下船"
			"swing":
				if _swing_seat != null:
					var fwd := -_swing_seat.global_transform.basis.z
					ride_helper.update_pose(_swing_seat.global_position, fwd, _swing_seat.global_transform.basis.y, 11.0, 1.32, 0.45, 0.0)
				_prompt_text = "⑥「云端听风」高空飞椅 · 鼠标/A·D 自由 360° 环视（人随视角转）· [V] 切视角 · [R] 回正 · [E/F] 返台"
			"drop":
				if Input.is_key_pressed(KEY_1):
					_drop_mode = 0
				elif Input.is_key_pressed(KEY_2):
					_drop_mode = 1
				if _drop_gondola != null:
					var out_dir := _drop_gondola.global_transform.basis.z.normalized()
					var seat := _drop_gondola.global_position + out_dir * 4.80 + Vector3(0.0, 0.02, 0.0)
					ride_helper.update_pose(seat, out_dir, Vector3.UP, 13.0, 1.45, 0.55, 0.0)
				var m_str := "柔光观海" if _drop_mode == 0 else "乘风失重"
				_prompt_text = "⑦「汐光云梯」（%s）· [1] 观海 / [2] 失重 · 鼠标/A·D 自由环视 · [V] 切视角 · [E/F] 返台" % m_str

		if e_just or Input.is_key_pressed(KEY_F):
			var ex := _carousel_pos + Vector3(0, 0.4, 15.0)
			if _riding_id == "pirate":
				ex = _pirate_pos + Vector3(-11.5, 0.4, 0.0)
			elif _riding_id == "swing":
				ex = _swing_pos + Vector3(0, 0.4, 13.5)
			elif _riding_id == "drop":
				ex = _drop_pos + Vector3(0, 0.4, 12.5)
			_riding_id = ""
			ride_helper.dismount(ex)
		return

	if ride_helper.is_riding():
		return

	var pp := p.global_position
	if pp.distance_to(_carousel_pos) <= 16.5:
		_prompt_text = "④「海月双层」木马宫 · 按 [E] 乘骑白鲸座骑"
		if e_just:
			_board_carousel()
		return
	if pp.distance_to(_pirate_pos) <= 16.5:
		_prompt_text = "⑤「乘风帆影」海风海盗船 · 按 [E] 登船观海摆荡"
		if e_just:
			_board_pirate()
		return
	if pp.distance_to(_swing_pos) <= 15.5:
		_prompt_text = "⑥「云端听风」30m 高空旋转飞椅 · 按 [E] 乘风升空"
		if e_just:
			_board_swing()
		return
	if pp.distance_to(_drop_pos) <= 14.5:
		_prompt_text = "⑦「汐光云梯」双模全景跳楼塔 · 按 [E] 乘座舱登顶（1 观海 / 2 失重）"
		if e_just:
			_board_drop()
		return


func _board_carousel() -> void:
	if ride_helper.board("carousel", "海月双层旋转木马", _carousel_pos + Vector3(7.4, 2.2, 0), _carousel_pos + Vector3(0, 0.4, 15.0), true, Callable(self, "_on_dismounted"), [], true):
		_riding_id = "carousel"
		if audio != null:
			audio.play_chime(6)
		if _stamp_cb.is_valid():
			_stamp_cb.call("carousel")


func _board_pirate() -> void:
	if ride_helper.board("pirate", "乘风帆影海盗船", _pirate_pos + Vector3(4.2, 4.0, 0), _pirate_pos + Vector3(-11.5, 0.4, 0.0), true, Callable(self, "_on_dismounted"), [], true):
		_riding_id = "pirate"
		if audio != null:
			audio.play_breeze_whoosh()
		if _stamp_cb.is_valid():
			_stamp_cb.call("pirate")


func _board_swing() -> void:
	if ride_helper.board("swing", "云端听风高空飞椅", _swing_pos + Vector3(8.8, 12.0, 0), _swing_pos + Vector3(0, 0.4, 13.5), true, Callable(self, "_on_dismounted")):
		_riding_id = "swing"
		if audio != null:
			audio.play_breeze_whoosh()
		if _stamp_cb.is_valid():
			_stamp_cb.call("swing")


func _board_drop() -> void:
	_drop_cycle_t = 0.0
	if ride_helper.board("drop", "汐光云梯双模跳楼塔", _drop_pos + Vector3(0, 2.5, 4.7), _drop_pos + Vector3(0, 0.4, 12.5), true, Callable(self, "_on_dismounted")):
		_riding_id = "drop"
		if audio != null:
			audio.play_chime(11)
		if _stamp_cb.is_valid():
			_stamp_cb.call("drop")


func _on_dismounted() -> void:
	_riding_id = ""


func _add_sign(pos: Vector3, txt: String) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.font_size = 26
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color("#fff4cf")
	lbl.outline_modulate = Color("#162844")
	lbl.outline_size = 4
	lbl.visibility_range_end = 24.0
	lbl.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	lbl.position = pos
	add_child(lbl)


func _player() -> CharacterBody3D:
	if layer != null:
		return layer.player as CharacterBody3D
	return null
