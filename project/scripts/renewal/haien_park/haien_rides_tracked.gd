extends Node3D
## 海恩院 v15 三大立体轨道类游乐设施（3.1× 尺度重布 + 无遮挡 360° 自由观景视角）：
## ① 「逐浪飞驰」临海悬崖过山车（~1,150m 巨环：东海悬挑至 x=722 + 穿行 118m 巨城 1F z=298 瀑布水晶拱门）
## ② 「碧波激流」水晶峡谷漂流（24m 峡谷高落差透明急流滑槽俯冲碧蓝溅浪湖）
## ③ 「云帆环梦」4 站高空环园单轨（西正门主街站 / 118m 城堡 2F 总站 / 云境星辰高地站 / 蔚蓝月牙度假湾站）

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

# 1. 过山车
var _coaster_pts: PackedVector3Array = PackedVector3Array()
var _coaster_len := 0.0
var _coaster_s := 0.0
var _coaster_cars: Array[Node3D] = []
var _coaster_seat_anchor: Node3D
var _coaster_fp_hide: Array[Node3D] = []
var _coaster_station_pos := Vector3(662.0, 26.5, 212.0)
var _coaster_last_splash_t := 0

# 2. 激流勇进
var _flume_pts: PackedVector3Array = PackedVector3Array()
var _flume_len := 0.0
var _flume_s := 0.0
var _flume_boat: Node3D
var _flume_seat_anchor: Node3D
var _flume_fp_hide: Array[Node3D] = []
var _flume_station_pos := Vector3(608.0, 24.5, 376.0)
var _flume_last_splash_t := 0

# 3. 高空单轨（4 站全园大环线）
var _mono_pts: PackedVector3Array = PackedVector3Array()
var _mono_len := 0.0
var _mono_trains: Array[Node3D] = []
var _mono_seat_anchors: Array[Node3D] = []
var _mono_canopies: Array[Node3D] = []
var _mono_s: Array[float] = [0.0, 0.0]
var _mono_stations: Array[Dictionary] = []

var _riding_id := ""
var _riding_train_idx := 0
var _prompt_text := ""
var _e_was_down := false
var _lod_accum := 0.0


var _tracked_build_step: int = 0
var _tracked_heights: Dictionary = {}


func step_build(owner_layer: Node, p_mats_helper: RefCounted, p_audio: Node, p_ride_helper: Node, heights: Dictionary, stamp_cb: Callable) -> bool:
	if _tracked_build_step >= 3:
		return true
	if _tracked_build_step == 0:
		layer = owner_layer
		mats_helper = p_mats_helper
		audio = p_audio
		ride_helper = p_ride_helper
		_stamp_cb = stamp_cb
		_tracked_heights = heights
		mats = mats_helper.build_all()

		_body_struct = StaticBody3D.new()
		_body_struct.name = "HaienTrackedRidesStruct"
		_body_struct.collision_layer = 1
		_body_struct.collision_mask = 0
		add_child(_body_struct)

		_body_rail = StaticBody3D.new()
		_body_rail.name = "HaienTrackedRidesRails"
		_body_rail.collision_layer = 2
		_body_rail.collision_mask = 0
		add_child(_body_rail)

		_coaster_station_pos = Vector3(HaienTerrain.COASTER_STATION_XZ.x, float(heights.get("coaster", 26.5)), HaienTerrain.COASTER_STATION_XZ.y)
		_flume_station_pos = Vector3(HaienTerrain.FLUME_STATION_XZ.x, float(heights.get("flume", 24.5)), HaienTerrain.FLUME_STATION_XZ.y)

		_build_coaster(float(heights.get("palace", 27.5)))
		_tracked_build_step = 1
		return false
	if _tracked_build_step == 1:
		_build_flume(float(_tracked_heights.get("canyon_low", 12.5)))
		_tracked_build_step = 2
		return false
	if _tracked_build_step == 2:
		_build_monorail(float(_tracked_heights.get("palace", 27.5)))
		set_process(true)
		_tracked_build_step = 3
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
	_body_struct.name = "HaienTrackedRidesStruct"
	_body_struct.collision_layer = 1
	_body_struct.collision_mask = 0
	add_child(_body_struct)

	_body_rail = StaticBody3D.new()
	_body_rail.name = "HaienTrackedRidesRails"
	_body_rail.collision_layer = 2
	_body_rail.collision_mask = 0
	add_child(_body_rail)

	_coaster_station_pos = Vector3(HaienTerrain.COASTER_STATION_XZ.x, float(heights.get("coaster", 26.5)), HaienTerrain.COASTER_STATION_XZ.y)
	_flume_station_pos = Vector3(HaienTerrain.FLUME_STATION_XZ.x, float(heights.get("flume", 24.5)), HaienTerrain.FLUME_STATION_XZ.y)

	_build_coaster(float(heights.get("palace", 27.5)))
	_build_flume(float(heights.get("canyon_low", 12.5)))
	_build_monorail(float(heights.get("palace", 27.5)))
	set_process(true)


func get_prompt_text() -> String:
	return _prompt_text


func get_coaster_sample_points() -> PackedVector3Array:
	return _coaster_pts


func qa_board_ride(ride_id: String) -> bool:
	if ride_helper == null or ride_helper.is_riding():
		return false
	if ride_id == "coaster":
		_board_coaster()
		return true
	elif ride_id == "flume":
		_board_flume()
		return true
	elif ride_id == "monorail":
		_board_monorail(0)
		return true
	return false


func qa_dismount() -> void:
	if ride_helper != null and ride_helper.is_riding():
		ride_helper.dismount()


func _build_coaster(palace_y: float) -> void:
	var ty := palace_y + 5.2 # 城堡南翼 1F 拓宽瀑布水晶拱门轨道高 (z = 298.0，全断面 >= 3m 纯净净空)
	var sy := _coaster_station_pos.y + 1.8
	# ~1,150m 巨型临海悬崖过山车闭环（零穿模重校）：
	# 海港站台出发 -> 攀升 66m 东海悬崖顶峰 -> 越过东围墙外海俯冲 (y>=35.5 高出围墙与悬崖台地) ->
	# 穿行 118m 巨城 1F z=298 拓宽瀑布水晶拱门 -> 水族廊上空大回环返站！
	var wps := PackedVector3Array([
		Vector3(662.0, sy, 212.0),         # 海港堡垒发车站
		Vector3(668.0, 44.0, 174.0),       # 缓坡链条攀升
		Vector3(694.0, 66.0, 134.0),       # 66m 东海悬崖顶峰（避开海盗船）
		Vector3(730.0, 50.0, 174.0),       # 东海面悬挑俯冲起始 (越过 x=720 东围墙)
		Vector3(730.0, 35.5, 248.0),       # 东海低谷段（高于东围墙 30.9m 与悬崖台 26.5m，零擦碰！）
		Vector3(716.0, 48.0, 318.0),       # 东海跃升海浪驼峰
		Vector3(664.0, 38.0, 322.0),       # 转向对准城堡 1F 南翼瀑布拱门
		Vector3(628.0, ty, 298.0),         # 东入口冲入巨城瀑布拱门
		Vector3(568.0, ty, 298.0),         # 巨城 1F 瀑布拱门正中心 (x=568, z=298)
		Vector3(506.0, ty, 298.0),         # 西出口穿出瀑布拱门
		Vector3(492.0, 43.0, 344.0),       # 水族廊上空大弧弯
		Vector3(552.0, 50.0, 358.0),       # 峡谷高空翻越驼峰
		Vector3(636.0, 38.0, 338.0),       # 东返程高架折弯
		Vector3(662.0, sy + 2.5, 266.0),   # 缓冲制动段回站
	])
	_coaster_pts = _resample_closed_spline(wps, 380)
	_coaster_len = _polyline_length(_coaster_pts)

	var mb := MeshLib.new()
	var n := _coaster_pts.size()
	for i in range(n):
		var p0 := _coaster_pts[i]
		var p1 := _coaster_pts[(i + 1) % n]
		var fwd := (p1 - p0).normalized()
		var right := fwd.cross(Vector3.UP)
		right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
		mb.begin("steel_white")
		mb.beam(p0 + right * 0.68, p1 + right * 0.68, 0.18)
		mb.beam(p0 - right * 0.68, p1 - right * 0.68, 0.18)
		mb.begin("aqua_metal")
		mb.beam((p0 + p1) * 0.5 - Vector3(0, 0.38, 0), (p0 + p1) * 0.5 - right * 0.68, 0.14)
		mb.beam((p0 + p1) * 0.5 - Vector3(0, 0.38, 0), (p0 + p1) * 0.5 + right * 0.68, 0.14)
		# 避开巨城瀑布拱门及所有建筑/道路禁区后落地立柱并补 Layer-2 碰撞
		if i % 6 == 0 and (absf(p0.x - 568.0) > 58.0 or absf(p0.z - 298.0) > 16.0) and _is_pillar_clear(Vector2(p0.x, p0.z)):
			var bot_y := HaienTerrain.SEABED_Y if p0.x > 708.0 else 4.0
			if p0.y - bot_y > 2.2:
				mb.begin("white_stone")
				mb.cylinder(Vector3(p0.x, bot_y, p0.z), p0 - Vector3(0, 0.90, 0), 0.32, 6, true)
				_add_col_rail_cyl(Vector2(p0.x, p0.z), bot_y, p0.y - 0.90, 0.36)

	var mesh := mb.build(mats)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "HaienCoasterTrackMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1650.0, true)
		add_child(mi)

	# 3 节海浪微体素流线过山车列车（含 Blender 雕塑船首/流线壳体 + 低矮半透风挡 + 专属头枕座椅）
	_coaster_cars.clear()
	_coaster_fp_hide.clear()
	for ci in range(3):
		var car := Node3D.new()
		car.name = "CoasterCar_%d" % ci
		HaienHero.spawn_mesh(car, "coaster_car_front" if ci == 0 else "coaster_car_mid", Transform3D.IDENTITY, 1100.0, true)
		var cb := MeshLib.new()
		cb.begin("gold_brass")
		cb.beam(Vector3(-0.56, 0.76, -0.18), Vector3(0.56, 0.76, -0.18), 0.06)
		var cm := cb.build(mats)
		if cm != null:
			var cmi := MeshInstance3D.new()
			cmi.mesh = cm
			HaienMats.tag_mesh(cmi, 1100.0, false)
			car.add_child(cmi)
		# 低矮半透风挡（仅第一人称时隐藏，第三人称完整保留流线座舱外观）
		var ws_b := MeshLib.new()
		ws_b.begin("crystal_dome")
		ws_b.box(Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0.0, 0.82, -0.78)), Vector3(1.42, 0.36, 0.08), 0.35)
		var ws_m := ws_b.build(mats)
		if ws_m != null:
			var ws_mi := MeshInstance3D.new()
			ws_mi.name = "CoasterWindshield_%d" % ci
			ws_mi.mesh = ws_m
			HaienMats.tag_mesh(ws_mi, 900.0, false)
			car.add_child(ws_mi)
			if ci == 0:
				_coaster_fp_hide.append(ws_mi)
		if ci == 0:
			_coaster_seat_anchor = Node3D.new()
			_coaster_seat_anchor.name = "CoasterSeatAnchor"
			_coaster_seat_anchor.position = Vector3(0.0, 0.14, 0.25)
			car.add_child(_coaster_seat_anchor)
		add_child(car)
		_coaster_cars.append(car)

	_add_ride_sign(_coaster_station_pos + Vector3(-5.0, 2.8, 0.0), "①「逐浪飞驰」临海悬崖过山车\n[E 登乘 · 跨东海悬挑 & 穿巨城瀑布]")


func _build_flume(canyon_low_y: float) -> void:
	var sy := _flume_station_pos.y + 1.8 # 26.3m，完全高出峡谷台地顶面与站亭屋檐
	var pool_y := canyon_low_y + 0.45
	# 碧波水晶峡谷漂流（零穿模重校）：完全绕避东移后的荧光水母馆 (646,12.5,474) 与上峡谷实心台地！
	var wps := PackedVector3Array([
		Vector3(608.0, sy, 376.0),           # 峡谷木石船站出发
		Vector3(642.0, sy + 7.5, 366.0),     # 缓升水渠
		Vector3(656.0, sy + 12.5, 404.0),    # 38.8m 峡谷悬瀑最高点
		Vector3(626.0, sy + 10.5, 444.0),    # 俯冲闸口（俯瞰整个南湾度假区！）
		Vector3(600.0, pool_y + 4.5, 468.0), # 24m 急流俯冲段
		Vector3(576.0, pool_y, 474.0),       # 溅浪终池（距水母馆 > 18m 纯净安全距离）
		Vector3(536.0, pool_y + 2.5, 456.0), # 西弯弧绕出峡谷台地
		Vector3(532.0, sy + 1.2, 412.0),     # 西外侧提升段（位于 x=544 台地外侧）
		Vector3(572.0, sy + 1.8, 348.0),     # 高架北转（y=28.1 高出上峡谷台地 3.6m）
		Vector3(606.0, sy + 0.6, 354.0),     # 从北侧入站，彻底避开西侧检票亭 (x=596)
	])
	_flume_pts = _resample_closed_spline(wps, 180)
	_flume_len = _polyline_length(_flume_pts)

	var mb := MeshLib.new()
	var n := _flume_pts.size()
	for i in range(n):
		var p0 := _flume_pts[i]
		var p1 := _flume_pts[(i + 1) % n]
		var fwd := (p1 - p0).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd).normalized()
		var seg_len := p0.distance_to(p1) + 0.16
		var mid := (p0 + p1) * 0.5
		var b := Basis(right, up, -fwd)
		mb.begin("lagoon_water")
		mb.box(Transform3D(b, mid + Vector3(0, 0.14, 0)), Vector3(2.4, 0.24, seg_len), 0.25)
		mb.begin("glass_rail")
		mb.box(Transform3D(b, mid + right * 1.28 + Vector3(0, 0.45, 0)), Vector3(0.14, 0.72, seg_len), 0.35)
		mb.box(Transform3D(b, mid - right * 1.28 + Vector3(0, 0.45, 0)), Vector3(0.14, 0.72, seg_len), 0.35)
		mb.begin("white_stone")
		mb.box(Transform3D(b, mid - Vector3(0, 0.22, 0)), Vector3(2.7, 0.32, seg_len), 0.35)
		if i % 6 == 0 and p0.y > pool_y + 1.6 and _is_pillar_clear(Vector2(p0.x, p0.z)):
			mb.cylinder(Vector3(p0.x, pool_y - 2.0, p0.z), p0 - Vector3(0, 0.35, 0), 0.30, 6, true)
			_add_col_rail_cyl(Vector2(p0.x, p0.z), pool_y - 2.0, p0.y - 0.35, 0.34)

	var mesh := mb.build(mats)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "HaienFlumeTrackMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1250.0, true)
		add_child(mi)

	_flume_boat = Node3D.new()
	_flume_boat.name = "HaienFlumeBoat"
	_flume_fp_hide.clear()
	HaienHero.spawn_mesh(_flume_boat, "flume_raft", Transform3D.IDENTITY, 1100.0, true)
	var fb := MeshLib.new()
	fb.begin("gold_brass")
	fb.beam(Vector3(-0.62, 0.78, -0.24), Vector3(0.62, 0.78, -0.24), 0.06)
	var fm := fb.build(mats)
	if fm != null:
		var fmi := MeshInstance3D.new()
		fmi.mesh = fm
		HaienMats.tag_mesh(fmi, 1050.0, false)
		_flume_boat.add_child(fmi)
	_flume_seat_anchor = Node3D.new()
	_flume_seat_anchor.name = "FlumeSeatAnchor"
	_flume_seat_anchor.position = Vector3(0.0, 0.14, 0.20)
	_flume_boat.add_child(_flume_seat_anchor)
	add_child(_flume_boat)

	_add_ride_sign(_flume_station_pos + Vector3(-4.5, 2.8, 0.0), "②「碧波激流」水晶峡谷漂流\n[E 乘贝壳舟 · 24m 峡谷悬瀑俯冲]")


func _build_monorail(palace_y: float) -> void:
	# 4 站全园高空环梦单轨（全线外绕 0 穿模重校：绝不穿过木马宫、主街商铺、海盗船/灯塔、水母馆或观海阁！）
	var p2_y := palace_y + 16.0 # 43.5m（城堡 2F 总站）
	_mono_stations = [
		{"id": "main_gate", "name": "奇幻庭院主街站", "pos": Vector3(438.0, 30.5, 204.0), "ground": Vector3(438.0, 23.0, 186.0), "ramp_edge": Vector3(438.0, 30.5, 199.0), "switch_mid": Vector3(438.0, 26.8, 192.0), "open_sides": ["north", "east", "west"]},
		{"id": "castle_2f", "name": "118m巨城2F总站", "pos": Vector3(514.0, p2_y, 260.0), "ground": Vector3(522.0, p2_y, 260.0), "ramp_edge": Vector3(522.0, p2_y, 260.0), "switch_mid": Vector3(522.0, p2_y, 260.0)},
		{"id": "highland", "name": "云境星辰高地站", "pos": Vector3(562.0, 41.0, 96.0), "ground": Vector3(578.0, 32.0, 102.0), "ramp_edge": Vector3(567.0, 41.0, 96.0), "switch_mid": Vector3(588.0, 36.5, 98.0), "open_sides": ["east", "south"]},
		{"id": "resort_bay", "name": "蔚蓝月牙度假湾站", "pos": Vector3(576.0, 18.5, 566.0), "ground": Vector3(596.0, 4.2, 578.0), "ramp_edge": Vector3(581.0, 18.5, 566.0), "switch_mid": Vector3(596.0, 11.4, 570.0), "open_sides": ["east", "south"]},
	]
	var wps := PackedVector3Array([
		Vector3(514.0, p2_y, 260.0),         # 站2：巨城 2F 总站
		Vector3(478.0, 43.5, 212.0),         # 贴主街北缘之外越过
		Vector3(438.0, 30.5, 204.0),         # 站1：奇幻庭院主街站 (远避主街商铺 z>=230)
		Vector3(436.0, 39.0, 148.0),         # 沿木马宫与八音盒屋西外缘绕过 (x=436)
		Vector3(452.0, 42.5, 100.0),         # 跨过奇幻庭院西北转角
		Vector3(562.0, 41.0, 96.0),          # 站3：云境星辰高地站
		Vector3(646.0, 44.0, 88.0),          # 绕行飞椅与海盗船之间安全走廊
		Vector3(712.0, 46.0, 142.0),         # 沿港湾东侧外缘高空绕避灯塔与海盗船
		Vector3(712.0, 44.0, 264.0),         # 高空外绕港湾集市屋 (x=712, y=44 > 屋顶 39)
		Vector3(700.0, 40.0, 368.0),         # 俯瞰水晶峡谷东段
		Vector3(686.0, 26.0, 498.0),         # 绕避水母馆与度假湾东店
		Vector3(576.0, 18.5, 566.0),         # 站4：蔚蓝月牙度假湾站 (距观海阁 50m!)
		Vector3(462.0, 24.0, 520.0),         # 掠过西沙滩
		Vector3(454.0, 33.5, 396.0),         # 沿水族廊西侧高空走廊 (x=454, 距馆 40m)
		Vector3(454.0, 37.5, 314.0),         # 彻底绕开主街南排商铺 (z>=294)
		Vector3(500.0, 42.5, 294.0),         # 西南爬升优雅接驳城堡 2F 总站
	])
	_mono_pts = _resample_closed_spline(wps, 320)
	_mono_len = _polyline_length(_mono_pts)

	var mb := MeshLib.new()
	var n := _mono_pts.size()
	for i in range(n):
		var p0 := _mono_pts[i]
		var p1 := _mono_pts[(i + 1) % n]
		var fwd := (p1 - p0).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd).normalized()
		var mid := (p0 + p1) * 0.5
		var seg_l := p0.distance_to(p1) + 0.16
		var b := Basis(right, up, -fwd)
		mb.begin("steel_white")
		mb.box(Transform3D(b, mid - Vector3(0, 0.38, 0)), Vector3(1.15, 0.72, seg_l), 0.35)
		mb.begin("glow_aqua")
		mb.box(Transform3D(b, mid - Vector3(0, 0.78, 0)), Vector3(0.42, 0.14, seg_l), 0.35)
		if i % 9 == 0 and _is_pillar_clear(Vector2(p0.x, p0.z)):
			mb.begin("white_stone")
			mb.cylinder(Vector3(p0.x, 0.0, p0.z), p0 - Vector3(0, 0.72, 0), 0.45, 8, true)
			_add_col_rail_cyl(Vector2(p0.x, p0.z), 0.0, p0.y - 0.72, 0.50)

	# 构建非城堡 2F 的 3 座显性地面入口门廊 + ≤15° 宽阔折返登站缓坡 + 顶台带护栏候车大厅
	for sd in _mono_stations:
		if str(sd["id"]) != "castle_2f":
			_build_station_pad_and_ramp(mb, sd)

	var mesh := mb.build(mats)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "HaienMonorailMesh"
		mi.mesh = mesh
		HaienMats.tag_mesh(mi, 1650.0, true)
		add_child(mi)

	# 2 列云帆流线全景观光单轨（带独立透明顶篷与 3 排专属观景座椅；第一人称仅隐藏顶篷，第三人称透明可见乘客观景）
	_mono_s = [0.0, _mono_len * 0.5]
	_mono_trains.clear()
	_mono_seat_anchors.clear()
	_mono_canopies.clear()
	for ti in range(2):
		var tr := Node3D.new()
		tr.name = "MonorailTrain_%d" % ti
		HaienHero.spawn_mesh(tr, "monorail_car_front", Transform3D.IDENTITY, 1300.0, true)

		# 透明流线顶篷与窗肋（独立节点：第一人称隐藏，第三人称透出车内乘客）
		var canopy_nd := Node3D.new()
		canopy_nd.name = "MonorailCanopy_%d" % ti
		HaienHero.spawn_mesh(canopy_nd, "monorail_car_mid", Transform3D.IDENTITY, 1300.0, true)
		var cb := MeshLib.new()
		cb.begin("crystal_dome")
		cb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 1.85, -3.45)), Vector3(1.98, 1.05, 0.08), 0.35)
		cb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 1.85, 3.45)), Vector3(1.98, 1.05, 0.08), 0.35)
		cb.box(Transform3D(Basis.IDENTITY, Vector3(-1.02, 1.85, 0.0)), Vector3(0.08, 1.05, 6.75), 0.35)
		cb.box(Transform3D(Basis.IDENTITY, Vector3(1.02, 1.85, 0.0)), Vector3(0.08, 1.05, 6.75), 0.35)
		var cm2 := cb.build(mats)
		if cm2 != null:
			var cmi2 := MeshInstance3D.new()
			cmi2.mesh = cm2
			HaienMats.tag_mesh(cmi2, 1300.0, false)
			canopy_nd.add_child(cmi2)
		tr.add_child(canopy_nd)
		_mono_canopies.append(canopy_nd)

		var sa := Node3D.new()
		sa.name = "MonorailSeatAnchor_%d" % ti
		sa.position = Vector3(0.0, 0.52, -1.91)
		tr.add_child(sa)
		_mono_seat_anchors.append(sa)
		add_child(tr)
		_mono_trains.append(tr)

	for sd in _mono_stations:
		_add_ride_sign((sd["pos"] as Vector3) + Vector3(0, 5.2, 0), "③「云帆环梦」高空单轨 · %s\n[E 乘全景单轨环游全园]" % str(sd["name"]))
		if str(sd["id"]) != "castle_2f":
			var gp: Vector3 = sd["ground"]
			_add_ride_sign(gp + Vector3(0, 5.2, 0), "✦ 空中单轨站入口 · %s ✦\n顺缓坡步行上站 OR 按 [E] 星光直达电梯登车" % str(sd["name"]))


func _build_station_pad_and_ramp(mb: MeshLib, sd: Dictionary) -> void:
	var st_id := str(sd.get("id", "main_gate"))
	var top_p: Vector3 = sd["pos"]
	var edge_p: Vector3 = sd["ramp_edge"]
	var mid_p: Vector3 = sd["switch_mid"]
	var ground_p: Vector3 = sd["ground"]
	var dy := absf(top_p.y - ground_p.y)

	var col_mat := "quartz_trim"
	var roof_mat := "terracotta_roof"
	var trim_mat := "shop_coral"
	var deck_mat := "castle_marble"
	match st_id:
		"castle_2f":
			col_mat = "quartz_trim"
			roof_mat = "slate_roof"
			trim_mat = "gold_brass"
			deck_mat = "castle_marble"
		"main_gate":
			col_mat = "white_stone"
			roof_mat = "terracotta_roof"
			trim_mat = "shop_coral"
			deck_mat = "plaza_stone"
		"highland":
			col_mat = "wrought_iron"
			roof_mat = "slate_roof"
			trim_mat = "white_stone"
			deck_mat = "plaza_slate"
		"resort_bay":
			col_mat = "sand_timber"
			roof_mat = "copper_verdigris"
			trim_mat = "warm_wood"
			deck_mat = "plaza_timber_walk"

	# 顶部高架候车大厅（11.2m × 11.2m 实心平台 + 四站差异化坡屋顶/檐口 + 登乘地砖圆环）
	mb.begin(deck_mat)
	var pad_xf := Transform3D(Basis.IDENTITY, top_p + Vector3(0, -0.35, 0))
	mb.box(pad_xf, Vector3(11.2, 0.70, 11.2), 0.35)
	_add_col_box(pad_xf, Vector3(11.2, 0.70, 11.2))
	mb.begin(trim_mat)
	mb.box(Transform3D(Basis.IDENTITY, top_p + Vector3(0, -0.78, 0)), Vector3(11.6, 0.22, 11.6), 0.35)
	mb.begin("plaza_slate")
	mb.ring(top_p + Vector3(0, 0.04, 0), Vector3.UP, 2.8, 0.16, 24, 5)
	for sx: float in [-4.9, 4.9]:
		for sz: float in [-4.9, 4.9]:
			mb.begin(col_mat)
			mb.cylinder(top_p + Vector3(sx, 0, sz), top_p + Vector3(sx, 4.2, sz), 0.32, 8, true)
			mb.begin("wet_stone")
			mb.box(Transform3D(Basis.IDENTITY, top_p + Vector3(sx, 0.35, sz)), Vector3(0.95, 0.70, 0.95), 0.35)
	mb.begin(trim_mat)
	mb.box(Transform3D(Basis.IDENTITY, top_p + Vector3(0, 4.35, 0)), Vector3(11.8, 0.55, 11.8), 0.35)
	mb.begin(roof_mat)
	mb.box(Transform3D(Basis.IDENTITY, top_p + Vector3(0, 4.95, 0)), Vector3(12.2, 0.45, 12.2), 0.35)
	mb.box(Transform3D(Basis.IDENTITY, top_p + Vector3(0, 5.45, 0)), Vector3(8.4, 0.55, 8.4), 0.35)
	if st_id == "castle_2f":
		HaienHero.spawn_mesh(self, "castle_spire_finial", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.72), top_p + Vector3(0, 5.7, 0)), 1400.0, true)
	elif st_id == "highland":
		HaienHero.spawn_mesh(self, "orrery_astrolabe", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.68), top_p + Vector3(0, 5.7, 0)), 1400.0, false)

	# 地面醒目「高空单轨星光入口拱门」+ 升降传送光圈
	mb.begin("plaza_slate")
	mb.cylinder(ground_p, ground_p + Vector3(0, 0.14, 0), 3.4, 16, true)
	mb.begin("gold_brass")
	mb.ring(ground_p + Vector3(0, 0.20, 0), Vector3.UP, 2.4, 0.14, 20, 5)
	for sx: float in [-2.6, 2.6]:
		mb.begin(col_mat)
		mb.cylinder(ground_p + Vector3(sx, 0, 0), ground_p + Vector3(sx, 4.2, 0), 0.34, 8, true)
		mb.begin("gold_brass")
		mb.box(Transform3D(Basis.IDENTITY, ground_p + Vector3(sx, 4.5, 0)), Vector3(0.55, 0.45, 0.55), 0.35)
	mb.begin(roof_mat)
	mb.box(Transform3D(Basis.IDENTITY, ground_p + Vector3(0, 4.25, 0)), Vector3(6.6, 0.75, 1.3), 0.35)

	# 顶部高架候车大厅四边玻璃+鎏金实体护栏（仅精准留出与步行引桥接驳的 4.4m 入口净宽，其余整周全防坠封闭）
	var top_p2 := Vector2(top_p.x, top_p.z)
	var edge_p2 := Vector2(edge_p.x, edge_p.z)
	var mid_p2 := Vector2(mid_p.x, mid_p.z)
	var ground_p2 := Vector2(ground_p.x, ground_p.z)
	var pad_seg_cnt := 10
	for side_def in [
		[top_p + Vector3(-5.45, 0.55, -5.45), top_p + Vector3(5.45, 0.55, -5.45)],
		[top_p + Vector3(-5.45, 0.55, 5.45), top_p + Vector3(5.45, 0.55, 5.45)],
		[top_p + Vector3(-5.45, 0.55, -5.45), top_p + Vector3(-5.45, 0.55, 5.45)],
		[top_p + Vector3(5.45, 0.55, -5.45), top_p + Vector3(5.45, 0.55, 5.45)],
	]:
		var pa: Vector3 = side_def[0]
		var pb: Vector3 = side_def[1]
		var sv := pb - pa
		var slen := sv.length()
		var sdir := sv / maxf(0.01, slen)
		var syaw := atan2(sdir.x, sdir.z)
		var sbasis := Basis(Vector3.UP, syaw)
		var sub_l := slen / float(pad_seg_cnt)
		for si in range(pad_seg_cnt):
			var smid := pa.lerp(pb, (float(si) + 0.5) / float(pad_seg_cnt))
			var q2 := Vector2(smid.x, smid.z)
			if dy > 4.2:
				var c_r := Geometry2D.get_closest_point_to_segment(q2, edge_p2, mid_p2)
				if q2.distance_to(c_r) < 2.15 and q2.distance_to(top_p2) >= 4.2:
					continue
			else:
				var c_g := Geometry2D.get_closest_point_to_segment(q2, edge_p2, ground_p2)
				if q2.distance_to(c_g) < 2.15 and q2.distance_to(top_p2) >= 4.2:
					continue
			var rsz := Vector3(0.16, 1.1, sub_l + 0.08)
			mb.begin("glass_rail")
			mb.box(Transform3D(sbasis, smid), rsz, 0.35)
			mb.begin("gold_brass")
			mb.box(Transform3D(sbasis, smid + Vector3(0, 0.56, 0)), Vector3(0.22, 0.12, sub_l + 0.12), 0.35)
			_add_col_rail_box(Transform3D(sbasis, smid), rsz + Vector3(0.14, 0.14, 0.08))

	# 从站台边缘 edge_p 折返经 mid_p 落至 ground_p 的 ≤15° 缓坡引桥（带折返休息台、防坠护栏与发光指引箭头）
	if dy > 4.2:
		_emit_walk_ramp(mb, edge_p, mid_p, 4.4)
		mb.begin("castle_marble")
		var land_xf := Transform3D(Basis.IDENTITY, mid_p + Vector3(0, -0.35, 0))
		mb.box(land_xf, Vector3(6.4, 0.70, 6.4), 0.35)
		_add_col_box(land_xf, Vector3(6.4, 0.70, 6.4))
		# 折返转台四边按斜坡接驳口动态留口，其余边缘全封闭防坠护栏（玻璃栏板+鎏金顶扶手+Layer-2碰撞）
		var mid_seg_cnt := 8
		for lside in [
			[mid_p + Vector3(-3.08, 0.55, -3.08), mid_p + Vector3(3.08, 0.55, -3.08)],
			[mid_p + Vector3(-3.08, 0.55, 3.08), mid_p + Vector3(3.08, 0.55, 3.08)],
			[mid_p + Vector3(-3.08, 0.55, -3.08), mid_p + Vector3(-3.08, 0.55, 3.08)],
			[mid_p + Vector3(3.08, 0.55, -3.08), mid_p + Vector3(3.08, 0.55, 3.08)],
		]:
			var lpa: Vector3 = lside[0]
			var lpb: Vector3 = lside[1]
			var lsv := lpb - lpa
			var lslen := lsv.length()
			var lsdir := lsv / maxf(0.01, lslen)
			var lsyaw := atan2(lsdir.x, lsdir.z)
			var lsbasis := Basis(Vector3.UP, lsyaw)
			var lsub_l := lslen / float(mid_seg_cnt)
			for li in range(mid_seg_cnt):
				var lmid := lpa.lerp(lpb, (float(li) + 0.5) / float(mid_seg_cnt))
				var lq2 := Vector2(lmid.x, lmid.z)
				var c_in := Geometry2D.get_closest_point_to_segment(lq2, edge_p2, mid_p2)
				var c_out := Geometry2D.get_closest_point_to_segment(lq2, mid_p2, ground_p2)
				if lq2.distance_to(c_in) < 2.22 or lq2.distance_to(c_out) < 2.22:
					continue
				var lrsz := Vector3(0.16, 1.1, lsub_l + 0.08)
				mb.begin("glass_rail")
				mb.box(Transform3D(lsbasis, lmid), lrsz, 0.35)
				mb.begin("gold_brass")
				mb.box(Transform3D(lsbasis, lmid + Vector3(0, 0.56, 0)), Vector3(0.22, 0.12, lsub_l + 0.12), 0.35)
				_add_col_rail_box(Transform3D(lsbasis, lmid), lrsz + Vector3(0.14, 0.14, 0.08))
		_emit_walk_ramp(mb, mid_p, ground_p, 4.4)
		mb.begin("white_stone")
		mb.cylinder(Vector3(mid_p.x, minf(ground_p.y - 1.5, 0.0), mid_p.z), mid_p - Vector3(0, 0.4, 0), 0.75, 8, true)
		_add_col_rail_cyl(Vector2(mid_p.x, mid_p.z), minf(ground_p.y - 1.5, 0.0), mid_p.y - 0.4, 0.78)
	else:
		_emit_walk_ramp(mb, edge_p, ground_p, 4.4)
	mb.begin("white_stone")
	mb.cylinder(Vector3(top_p.x, minf(ground_p.y - 2.0, 0.0), top_p.z), top_p - Vector3(0, 0.5, 0), 1.0, 8, true)
	_add_col_rail_cyl(Vector2(top_p.x, top_p.z), minf(ground_p.y - 2.0, 0.0), top_p.y - 0.5, 1.05)


func _emit_walk_ramp(mb: MeshLib, a: Vector3, b: Vector3, w: float) -> void:
	var seg_v := b - a
	var seg_l := seg_v.length()
	if seg_l < 0.2:
		return
	var fwd := seg_v / seg_l
	var right := fwd.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	var up := right.cross(fwd).normalized()
	var bs := Basis(right, up, -fwd)
	var mid := (a + b) * 0.5
	var xf := Transform3D(bs, mid + Vector3(0, -0.22, 0))
	mb.begin("castle_marble")
	mb.box(xf, Vector3(w, 0.44, seg_l + 0.5), 0.35)
	_add_col_box(xf, Vector3(w, 0.44, seg_l + 0.5))
	# 路面中央素雅青石嵌条拼花
	mb.begin("plaza_slate")
	var strip_cnt := maxi(2, int(seg_l / 4.5))
	for si in range(strip_cnt):
		var sp := a.lerp(b, (float(si) + 0.5) / float(strip_cnt))
		mb.box(Transform3D(bs, sp + Vector3(0, 0.02, 0)), Vector3(1.15, 0.04, 0.95), 0.35)
	for s: float in [-1.0, 1.0]:
		var rp := mid + right * (w * 0.5 - 0.14) * s + Vector3(0, 0.52, 0)
		mb.begin("glass_rail")
		mb.box(Transform3D(bs, rp), Vector3(0.14, 0.95, seg_l), 0.35)
		mb.begin("gold_brass")
		mb.box(Transform3D(bs, rp + Vector3(0, 0.50, 0)), Vector3(0.20, 0.12, seg_l), 0.35)
		var rsh := BoxShape3D.new()
		rsh.size = Vector3(0.24, 1.1, seg_l)
		var rcs := CollisionShape3D.new()
		rcs.shape = rsh
		rcs.transform = Transform3D(bs, rp)
		_body_rail.add_child(rcs)


func _process(delta: float) -> void:
	var p := _player()
	var dist_to_park := p.global_position.distance_to(Vector3(568.0, 27.5, 260.0)) if p != null else 0.0
	var sim_dt := delta
	if dist_to_park > 420.0 and _riding_id.is_empty():
		_lod_accum += delta
		if _lod_accum < 0.08:
			return
		sim_dt = _lod_accum
		_lod_accum = 0.0

	_step_coaster(sim_dt)
	_step_flume(sim_dt)
	_step_monorail(sim_dt)
	_update_interaction_and_camera()


func _step_coaster(dt: float) -> void:
	if _coaster_pts.is_empty():
		return
	var cur := _sample_pos_dir(_coaster_pts, _coaster_len, _coaster_s)
	var cur_y := float((cur["pos"] as Vector3).y)
	var spd := clampf(16.0 + (66.0 - cur_y) * 0.36, 12.5, 34.0)
	_coaster_s = fmod(_coaster_s + spd * dt, _coaster_len)

	for ci in range(_coaster_cars.size()):
		var cs := fmod(_coaster_s - float(ci) * 3.2 + _coaster_len, _coaster_len)
		var res := _sample_pos_dir(_coaster_pts, _coaster_len, cs)
		var pos: Vector3 = res["pos"]
		var fwd: Vector3 = res["dir"]
		var bank := clampf((res["curv"] as float) * 24.0, -0.55, 0.55)
		var right := fwd.cross(Vector3.UP)
		right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
		var up := right.cross(fwd).normalized()
		var b := Basis(right, up, -fwd).rotated(fwd, bank)
		_coaster_cars[ci].global_transform = Transform3D(b, pos)

	if _riding_id == "coaster" and cur_y < 32.0 and Time.get_ticks_msec() - _coaster_last_splash_t > 5500:
		_coaster_last_splash_t = Time.get_ticks_msec()
		if audio != null:
			audio.play_breeze_whoosh()


func _step_flume(dt: float) -> void:
	if _flume_pts.is_empty() or _flume_boat == null:
		return
	var cur := _sample_pos_dir(_flume_pts, _flume_len, _flume_s)
	var fwd: Vector3 = cur["dir"]
	var spd := 21.0 if fwd.y < -0.15 else 8.8
	_flume_s = fmod(_flume_s + spd * dt, _flume_len)
	var res := _sample_pos_dir(_flume_pts, _flume_len, _flume_s)
	var pos: Vector3 = res["pos"]
	var d: Vector3 = res["dir"]
	var right := d.cross(Vector3.UP).normalized()
	var up := right.cross(d).normalized()
	_flume_boat.global_transform = Transform3D(Basis(right, up, -d), pos)

	if _riding_id == "flume" and pos.y < 14.5 and Time.get_ticks_msec() - _flume_last_splash_t > 6000:
		_flume_last_splash_t = Time.get_ticks_msec()
		if audio != null:
			audio.play_splash()


func _step_monorail(dt: float) -> void:
	if _mono_pts.is_empty():
		return
	for ti in range(_mono_trains.size()):
		_mono_s[ti] = fmod(_mono_s[ti] + 15.5 * dt, _mono_len)
		var res := _sample_pos_dir(_mono_pts, _mono_len, _mono_s[ti])
		var pos: Vector3 = res["pos"]
		var fwd: Vector3 = res["dir"]
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd).normalized()
		_mono_trains[ti].global_transform = Transform3D(Basis(right, up, -fwd), pos)


func _update_interaction_and_camera() -> void:
	_prompt_text = ""
	var p := _player()
	if p == null or ride_helper == null:
		return

	var e_down := Input.is_key_pressed(KEY_E)
	var e_just := e_down and not _e_was_down
	_e_was_down = e_down

	if not _riding_id.is_empty():
		if _riding_id == "coaster" and not _coaster_cars.is_empty():
			var lead := _coaster_cars[0]
			var fwd := -lead.global_transform.basis.z
			var sp := _coaster_seat_anchor.global_position if is_instance_valid(_coaster_seat_anchor) else (lead.global_position + Vector3(0.0, 0.14, 0.25))
			ride_helper.update_pose(sp, fwd, lead.global_transform.basis.y, 7.2, 1.48, 0.35, 0.35)
			_prompt_text = "①「逐浪飞驰」过山车 · 鼠标/A·D 自由 360° 环视（人随视角转）· [V] 切视角 · [R] 回正 · [E/F] 返站"
		elif _riding_id == "flume" and _flume_boat != null:
			var fwd := -_flume_boat.global_transform.basis.z
			var sp := _flume_seat_anchor.global_position if is_instance_valid(_flume_seat_anchor) else (_flume_boat.global_position + Vector3(0.0, 0.14, 0.20))
			ride_helper.update_pose(sp, fwd, _flume_boat.global_transform.basis.y, 6.5, 1.46, 0.35, 0.28)
			_prompt_text = "②「碧波激流」漂流 · 鼠标/A·D 自由 360° 环视（人随视角转）· [V] 切视角 · [R] 回正 · [E/F] 返站"
		elif _riding_id == "monorail" and _riding_train_idx < _mono_trains.size():
			var tr := _mono_trains[_riding_train_idx]
			var fwd := -tr.global_transform.basis.z
			var sa := _mono_seat_anchors[_riding_train_idx] if _riding_train_idx < _mono_seat_anchors.size() else null
			var sp := sa.global_position if is_instance_valid(sa) else (tr.global_position + Vector3(0.0, 0.52, -1.85))
			ride_helper.update_pose(sp, fwd, tr.global_transform.basis.y, 8.8, 1.50, 0.45, 0.16)
			_prompt_text = "③「云帆环梦」4站高空单轨 · 鼠标/A·D 自由 360° 环视（人随视角转）· [V] 切视角 · [R] 回正 · [E/F] 就近下站"

		if e_just or Input.is_key_pressed(KEY_F):
			var exit_p := _coaster_station_pos + Vector3(-5.0, 0.3, 0.0)
			if _riding_id == "flume":
				exit_p = _flume_station_pos + Vector3(-4.5, 0.3, 0.0)
			elif _riding_id == "monorail":
				exit_p = _nearest_monorail_station_pos(_mono_trains[_riding_train_idx].global_position)
			_riding_id = ""
			ride_helper.dismount(exit_p)
		return

	if ride_helper.is_riding():
		return

	var pp := p.global_position
	if pp.distance_to(_coaster_station_pos) <= 13.5:
		_prompt_text = "①「逐浪飞驰」临海悬崖过山车 · 按 [E] 登车出发"
		if e_just:
			_board_coaster()
		return
	if pp.distance_to(_flume_station_pos) <= 11.0:
		_prompt_text = "②「碧波激流」水晶峡谷漂流 · 按 [E] 乘贝壳舟出发"
		if e_just:
			_board_flume()
		return
	for i in range(_mono_stations.size()):
		var sp: Vector3 = _mono_stations[i]["pos"]
		var gp: Vector3 = _mono_stations[i]["ground"]
		if pp.distance_to(sp) <= 9.5:
			_prompt_text = "③「云帆环梦」高空单轨（%s）· 按 [E] 乘全景单轨环游全园" % str(_mono_stations[i]["name"])
			if e_just:
				_board_monorail(i)
			return
		if str(_mono_stations[i]["id"]) != "castle_2f" and pp.distance_to(gp) <= 6.2:
			_prompt_text = "✦ 空中单轨入口（%s）· 按 [E] 星光电梯直达高架站台" % str(_mono_stations[i]["name"])
			if e_just:
				p.global_position = sp + Vector3(0, 0.4, 0)
				p.velocity = Vector3.ZERO
				if layer != null and layer.get("safety") != null and layer.safety.has_method("on_post_travel"):
					layer.safety.call("on_post_travel", p.global_position)
				if audio != null:
					audio.play_chime(10)
			return


func _board_coaster() -> void:
	_coaster_s = 0.0
	var exit_p := _coaster_station_pos + Vector3(-5.0, 0.3, 0.0)
	var hide_nodes: Array = _coaster_fp_hide.duplicate()
	if ride_helper.board("coaster", "逐浪飞驰过山车", _coaster_station_pos + Vector3(0, 1.5, 0), exit_p, true, Callable(self, "_on_dismounted"), hide_nodes, true):
		_riding_id = "coaster"
		if audio != null:
			audio.play_breeze_whoosh()
		if _stamp_cb.is_valid():
			_stamp_cb.call("coaster")


func _board_flume() -> void:
	_flume_s = 0.0
	var exit_p := _flume_station_pos + Vector3(-4.5, 0.3, 0.0)
	var hide_nodes: Array = _flume_fp_hide.duplicate()
	if ride_helper.board("flume", "碧波激流水上漂流", _flume_station_pos + Vector3(0, 1.2, 0), exit_p, true, Callable(self, "_on_dismounted"), hide_nodes, true):
		_riding_id = "flume"
		if audio != null:
			audio.play_splash()
		if _stamp_cb.is_valid():
			_stamp_cb.call("flume")


func _board_monorail(station_idx: int) -> void:
	_riding_train_idx = 0
	var st_pos: Vector3 = _mono_stations[station_idx]["pos"]
	_mono_s[0] = _closest_s(_mono_pts, st_pos)
	var hide_nodes: Array = [_mono_canopies[0]] if not _mono_canopies.is_empty() else []
	if ride_helper.board("monorail", "云帆环梦高空单轨", st_pos + Vector3(0, 1.6, 0), st_pos + Vector3(0, 0.3, 0), true, Callable(self, "_on_dismounted"), hide_nodes, true):
		_riding_id = "monorail"
		if audio != null:
			audio.play_chime(10)
		if _stamp_cb.is_valid():
			_stamp_cb.call("monorail")


func _on_dismounted() -> void:
	_riding_id = ""


func _nearest_monorail_station_pos(pos: Vector3) -> Vector3:
	var best: Vector3 = _mono_stations[0]["pos"]
	var best_d := 1e9
	for sd in _mono_stations:
		var sp: Vector3 = sd["pos"]
		var d := pos.distance_to(sp)
		if d < best_d:
			best_d = d
			best = sp + Vector3(0, 0.35, 0)
	return best


func _resample_closed_spline(ctrl: PackedVector3Array, samples: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := ctrl.size()
	if n < 3:
		return ctrl
	for i in range(samples):
		var u := float(i) / float(samples) * float(n)
		var idx := int(floorf(u)) % n
		var t: float = u - floorf(u)
		var p0 := ctrl[(idx - 1 + n) % n]
		var p1 := ctrl[idx]
		var p2 := ctrl[(idx + 1) % n]
		var p3 := ctrl[(idx + 2) % n]
		out.append(_catmull_rom(p0, p1, p2, p3, t))
	return out


func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


func _polyline_length(pts: PackedVector3Array) -> float:
	var total := 0.0
	var n := pts.size()
	for i in range(n):
		total += pts[i].distance_to(pts[(i + 1) % n])
	return maxf(1.0, total)


func _sample_pos_dir(pts: PackedVector3Array, total_len: float, s: float) -> Dictionary:
	var n := pts.size()
	var rem := fmod(maxf(0.0, s), total_len)
	for i in range(n):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var seg := a.distance_to(b)
		if rem <= seg or i == n - 1:
			var t := clampf(rem / maxf(0.001, seg), 0.0, 1.0)
			var pos := a.lerp(b, t)
			var dir := (b - a).normalized()
			var prev_d := (a - pts[(i - 1 + n) % n]).normalized()
			var curv := prev_d.cross(dir).y
			return {"pos": pos, "dir": dir, "curv": curv}
		rem -= seg
	return {"pos": pts[0], "dir": Vector3.FORWARD, "curv": 0.0}


func _closest_s(pts: PackedVector3Array, target: Vector3) -> float:
	var best_s := 0.0
	var best_d := 1e9
	var accum := 0.0
	var n := pts.size()
	for i in range(n):
		var d := pts[i].distance_to(target)
		if d < best_d:
			best_d = d
			best_s = accum
		accum += pts[i].distance_to(pts[(i + 1) % n])
	return best_s


func _add_ride_sign(pos: Vector3, txt: String) -> void:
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


func _is_pillar_clear(xz: Vector2) -> bool:
	# 避开主街轴线、主建筑、室内馆与休闲阁，避免柱体扎穿屋顶或挡路
	if xz.x >= 412.0 and xz.x <= 518.0 and absf(xz.y - 260.0) <= 34.0:
		return false
	for zone in [
		[476.0, 166.0, 21.0], # 木马宫
		[458.0, 134.0, 11.0], # 八音盒屋
		[494.0, 396.0, 22.0], # 水族廊
		[536.0, 38.0, 18.0],  # 天象馆
		[646.0, 474.0, 16.0], # 水母馆
		[626.0, 550.0, 16.0], # 海汐观海阁
		[678.0, 118.0, 11.0], # 灯塔
		[668.0, 128.0, 13.0], # 海盗船
		[680.0, 246.0, 10.0], # 港湾铺1
		[696.0, 268.0, 10.0], # 港湾铺2
		[506.0, 536.0, 10.0], # 湾铺1
		[548.0, 536.0, 10.0], # 湾铺2
		[676.0, 540.0, 10.0], # 湾铺3
		[476.0, 82.0, 10.0],  # 云端咖啡屋
	]:
		if xz.distance_to(Vector2(float(zone[0]), float(zone[1]))) < float(zone[2]):
			return false
	return true


func _add_col_rail_box(xf: Transform3D, size: Vector3) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	_body_rail.add_child(cs)


func _add_col_rail_cyl(xz: Vector2, y0: float, y1: float, rad: float) -> void:
	var h := maxf(0.4, y1 - y0)
	var sh := CylinderShape3D.new()
	sh.radius = rad
	sh.height = h
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = Vector3(xz.x, (y0 + y1) * 0.5, xz.y)
	_body_rail.add_child(cs)


func _add_col_box(xf: Transform3D, size: Vector3) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	_body_struct.add_child(cs)


func _player() -> CharacterBody3D:
	if layer != null:
		return layer.player as CharacterBody3D
	return null
