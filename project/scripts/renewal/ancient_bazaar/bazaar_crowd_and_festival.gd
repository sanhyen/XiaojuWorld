extends Node3D
## 沧溟上元海滨古坊市 V5 · 动态摊贩动作、8人鱼灯巡游、蒸汽粒子、孔明灯/河灯及6×8分桶夜景光源
## 核心特性：
##   1) 严格遵循 V5 四类指定摊贩动作与手持道具：
##      - 蒸笼摊：手持 prop_held_steamer_lid 周期掀盖，并与蒸笼蒸汽颗粒同步爆发；
##      - 糖画摊：手持 prop_held_sugar_ladle 在石板上划弧绘制糖画；
##      - 汤圆摊：手持 prop_held_soup_ladle 搅动沸锅并舀起汤圆；
##      - 花灯摊：手持 prop_held_lantern_craft 编扎整修并与灯架呼应；
##   2) 8 人鱼灯巡游队伍沿 LayoutV4.get_fish_parade_waypoints()（南海埠上岸 → 西街北行 → 横巷四东穿 → 东街南行回港）；
##   3) 晴昼（night_f<=0.15 且 sunset_f<=0.15）所有上元点光源、天灯自发光严格清零，仅留白昼厨房蒸汽与街头烟火；
##   4) 6×8 空间分桶与 bazaar_materials.gd 对齐（NX=6, NZ=8, X∈[-76,134], Z∈[155,415]），每桶静态点光 <= 4（巡游海区 <= 3）。

const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")
const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")
const MatsScript = preload("res://scripts/renewal/ancient_bazaar/bazaar_materials.gd")
const V7Figures = preload("res://scripts/renewal/ancient_bazaar/bazaar_v7_figures.gd")
const SAIL_SILK_SHADER := preload("res://scripts/renewal/ancient_bazaar/bazaar_sail_silk.gdshader")

const BUCKET_NX := MatsScript.ZonedMeshLib.NX
const BUCKET_NZ := MatsScript.ZonedMeshLib.NZ
const BUCKET_X0 := MatsScript.ZonedMeshLib.X_START
const BUCKET_STEP_X := MatsScript.ZonedMeshLib.STEP_X
const BUCKET_Z0 := MatsScript.ZonedMeshLib.Z_START
const BUCKET_STEP_Z := MatsScript.ZonedMeshLib.STEP_Z

var _owner_layer: Node
var _mats: Dictionary = {}
var _rng := RandomNumberGenerator.new()

var _vendor_entries: Array[Dictionary] = []
var _vendor_steamer_entries: Array[Dictionary] = []
var _visitor_entries: Array[Dictionary] = []
var _parade_entries: Array[Dictionary] = []
var _parade_points: Array[Vector3] = []
var _parade_cum_lens: Array[float] = []
var _parade_total_len: float = 0.0
var _parade_s: float = 96.0  # 初始位于海北—横巷四衔接段，游走覆盖西街/横巷/东街/海埠

var _steamer_spots: Array[Vector3] = []
var _steamer_motes: Array[Dictionary] = []
var _steamer_mm: MultiMeshInstance3D

var _sky_lanterns: Array[Dictionary] = []
var _sky_lantern_mm: MultiMeshInstance3D

var _lotus_positions: Array[Vector3] = []
var _lotus_mm: MultiMeshInstance3D

var _festival_lights: Array[Dictionary] = []
var _parade_lights: Array[Dictionary] = []
var _bucket_counts: Dictionary = {}
var _max_lights_per_bucket: int = 0
var _active_lights_count: int = 0

var _night_f: float = 0.0
var _sunset_f: float = 0.0
var _festival_boost_sec: float = 0.0
var _time_acc: float = 0.0

# === V6 《潮埠入夜》千帆灯廊、放灯分镜、酒楼《归舟》与百戏演出状态 ===
var _sail_entries: Array[Dictionary] = []
var _pier_spectators: Array[Dictionary] = []
var _show_sky_lanterns: Array[Dictionary] = []
var _show_active := false
var _show_elapsed := 0.0
var _public_show_timer := 172.0  # 每 180s（3分钟）自动发起公共场次，入夜后不久即可在二楼亲历！
var _tavern_actor: Dictionary = {}
var _tavern_flutist: Dictionary = {}
var _tavern_waiter: Dictionary = {}
var _tavern_balcony_figs: Array[Dictionary] = []
var _baixi_performer: Dictionary = {}
var _baixi_balls: Array[MeshInstance3D] = []
var _baixi_catch_timer := 0.0
var _moon_troupe: Dictionary = {}
var _mobile_peddlers: Array[Dictionary] = []
var _light_refresh_cd := 0.0


func setup(owner_layer: Node, p_mats: Dictionary) -> void:
	_owner_layer = owner_layer
	_mats = p_mats
	_rng.seed = 20260425

	var arch: Node = get_parent().get_node_or_null("BazaarArchitecture") if get_parent() != null else null
	if arch == null and _owner_layer != null:
		arch = _owner_layer.find_child("BazaarArchitecture", true, false)

	_build_vendors(arch)
	_build_visitors(arch)
	_build_fish_parade()
	_build_steamer_steam_mm(arch)
	_build_sky_lanterns_mm()
	_build_lotus_lanterns_mm()
	_build_sail_corridor_v6()
	_build_tavern_life_v6()
	_build_baixi_performance_v6()
	_build_v6_atmospheric_figures()
	_moon_troupe = V7Figures.build_moon_theater_troupe(self)
	_mobile_peddlers = V7Figures.build_mobile_peddlers(self)
	_build_spatial_lights()
	sync_night(0.0, 0.0)


func _std_part(col: Color, rough: float = 0.85, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.0
	m.roughness = maxf(rough, 0.78)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit_e
	return m


func _make_part(parent: Node3D, pname: String, size: Vector3, pos: Vector3, mat: Material, vis: float = 340.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = pname
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis
	parent.add_child(mi)
	return mi


func _spawn_articulated_person(
	pname: String,
	pos: Vector3,
	yaw: float,
	robe_col: Color,
	hair_col: Color,
	has_hat: bool = false,
	apron_col: Color = Color(0, 0, 0, 0)
) -> Dictionary:
	return V7Figures.spawn_natural_person(self, pname, pos, yaw, robe_col, hair_col, has_hat, apron_col)


func _build_vendors(arch: Node) -> void:
	_vendor_entries.clear()
	_vendor_steamer_entries.clear()

	var robe_palette: Array[Color] = [
		Color(0.24, 0.34, 0.48),
		Color(0.56, 0.25, 0.20),
		Color(0.36, 0.42, 0.28),
		Color(0.48, 0.38, 0.24),
		Color(0.30, 0.26, 0.40),
		Color(0.62, 0.45, 0.26),
	]

	var stalls := LayoutV4.get_stalls()
	for i in range(stalls.size()):
		var st := stalls[i] as Dictionary
		if bool(st.get("mobile", false)):
			continue
		var kind := str(st.get("kind", "steamer"))
		var sid := str(st.get("id", "ST"))
		var xf := LayoutV4.stall_xf(st)
		var yaw := float(st.get("yaw", 0.0))

		# 按摊位模型重心在柜台后侧安排精确站位（局部 -Z 靠铺面、面朝 +Z 街道）
		var local_pos := Vector3(0.0, 0.0, -0.78)
		var robe: Color = robe_palette[i % robe_palette.size()]
		var apron := Color(0.84, 0.80, 0.72, 1.0)
		var has_hat := (i % 5 == 0)

		match kind:
			"steamer":
				local_pos = Vector3(-0.08, 0.0, -0.78)
				robe = Color(0.26, 0.34, 0.44)
			"sugar":
				local_pos = Vector3(0.10, 0.0, -0.76)
				robe = Color(0.54, 0.34, 0.20)
			"yuanxiao":
				local_pos = Vector3(-0.28, 0.0, -0.78)
				robe = Color(0.46, 0.24, 0.22)
			"lantern":
				local_pos = Vector3(0.0, 0.0, -0.78)
				robe = Color(0.60, 0.24, 0.18)
				apron = Color(0, 0, 0, 0)
			"sachet":
				# 香囊婆婆在布庄/香囊摊旁，使用温和银灰发髻与靛青襦裙
				local_pos = Vector3(-0.28, 0.0, -0.66)
				robe = Color(0.22, 0.32, 0.46)
				apron = Color(0, 0, 0, 0)
			_:
				apron = Color(0.76, 0.72, 0.64, 1.0) if (i % 2 == 0) else Color(0, 0, 0, 0)

		var world_pos := (xf * Transform3D(Basis.IDENTITY, local_pos)).origin
		var hair_c := Color(0.68, 0.68, 0.70) if kind == "sachet" else Color(0.13, 0.11, 0.10)
		var rig := _spawn_articulated_person("Vendor_" + sid + "_" + kind, world_pos, yaw, robe, hair_c, has_hat, apron)

		var arm_r := rig["arm_r"] as Node3D
		var arm_l := rig["arm_l"] as Node3D
		var held_node: Node3D = null

		match kind:
			"steamer":
				held_node = BazaarAssetKit.spawn_mesh(
					arm_r,
					"prop_held_steamer_lid",
					Transform3D(Basis(Vector3.RIGHT, 0.55), Vector3(0.0, -0.44, 0.04)),
					240.0,
					false,
					"HeldSteamerLid_" + sid
				)
			"sugar":
				held_node = BazaarAssetKit.spawn_mesh(
					arm_r,
					"prop_held_sugar_ladle",
					Transform3D(Basis(Vector3.RIGHT, 0.46), Vector3(0.0, -0.44, 0.0)),
					240.0,
					false,
					"HeldSugarLadle_" + sid
				)
			"yuanxiao":
				held_node = BazaarAssetKit.spawn_mesh(
					arm_r,
					"prop_held_soup_ladle",
					Transform3D(Basis(Vector3.RIGHT, 0.52), Vector3(0.0, -0.44, 0.0)),
					240.0,
					false,
					"HeldSoupLadle_" + sid
				)
			"lantern":
				held_node = BazaarAssetKit.spawn_mesh(
					arm_r,
					"prop_held_lantern_craft",
					Transform3D(Basis.IDENTITY, Vector3(0.0, -0.42, 0.04)),
					240.0,
					false,
					"HeldLanternCraft_" + sid
				)

		# 若为香囊摊且有茶座等，补一位坐姿/站姿伙计不影响主角婆婆
		var steam_origin := (xf * Transform3D(Basis.IDENTITY, Vector3(-0.36, 1.94, 0.0))).origin
		var entry := {
			"kind": kind,
			"sid": sid,
			"rig": rig,
			"arm_r": arm_r,
			"arm_l": arm_l,
			"held": held_node,
			"phase": float(i) * 0.79,
			"steam_origin": steam_origin,
			"lid_open": 0.0,
		}
		_vendor_entries.append(entry)
		if kind == "steamer":
			_vendor_steamer_entries.append(entry)

	# 补充茶楼剪影人物与部分巷内作坊工匠
	if arch != null and arch.has_method("get_tea_silhouettes"):
		var sils: Array = arch.call("get_tea_silhouettes")
		for idx in range(sils.size()):
			var d := sils[idx] as Dictionary
			var p: Vector3 = d.get("pos", Vector3.ZERO)
			var syaw: float = float(d.get("yaw", 0.0))
			var trig := _spawn_articulated_person("TeaPatron_" + str(idx), p, syaw, Color(0.28, 0.30, 0.36), Color(0.14, 0.12, 0.11), false)
			# 微倾座姿
			(trig["root"] as Node3D).position.y -= 0.16
			(trig["arm_r"] as Node3D).rotation.x = -0.75
			_vendor_entries.append({
				"kind": "patron_idle",
				"sid": "TP_" + str(idx),
				"rig": trig,
				"arm_r": trig["arm_r"],
				"arm_l": trig["arm_l"],
				"held": null,
				"phase": float(idx) * 1.13,
			})


func _build_visitors(arch: Node) -> void:
	_visitor_entries.clear()

	# 1) 东西主街与五条横巷的巡逛游客（靠街沿摊前步道微偏，避开主街正中线遮挡）
	var routes := [
		{"a": Vector3(-18.2, 2.75, 168.0), "b": Vector3(-18.2, 2.75, 222.0), "speed": 1.15},
		{"a": Vector3(-12.8, 1.75, 236.0), "b": Vector3(-12.8, 1.75, 300.0), "speed": 1.05},
		{"a": Vector3(-18.0, 1.75, 255.0), "b": Vector3(-18.0, 1.75, 318.0), "speed": 1.02},
		{"a": Vector3(-20.0, 1.75, 321.5), "b": Vector3(16.0, 1.75, 321.5), "speed": 0.96},
		{"a": Vector3(39.8, 2.75, 168.0), "b": Vector3(39.8, 2.75, 222.0), "speed": 1.12},
		{"a": Vector3(45.2, 1.75, 236.0), "b": Vector3(45.2, 1.75, 302.0), "speed": 1.04},
		{"a": Vector3(21.5, 1.75, 353.8), "b": Vector3(43.5, 1.75, 353.8), "speed": 0.92},
		{"a": Vector3(60.8, 1.75, 358.0), "b": Vector3(60.8, 1.75, 394.0), "speed": 0.95},
		{"a": Vector3(-12.0, 2.75, 200.5), "b": Vector3(40.0, 2.75, 200.5), "speed": 1.02},
		{"a": Vector3(-12.0, 1.75, 277.5), "b": Vector3(40.0, 2.75, 277.5), "speed": 1.10},
		{"a": Vector3(22.0, 1.75, 396.5), "b": Vector3(56.0, 1.75, 396.5), "speed": 0.90},
		{"a": Vector3(-22.0, 1.75, 353.0), "b": Vector3(5.0, 1.75, 353.0), "speed": 0.92},
		{"a": Vector3(94.0, 2.75, 168.0), "b": Vector3(94.0, 1.75, 265.0), "speed": 1.05},
		{"a": Vector3(-42.5, 1.75, 354.0), "b": Vector3(-42.5, 1.75, 375.0), "speed": 0.88},
	]

	var vis_colors: Array[Color] = [
		Color(0.32, 0.44, 0.56),
		Color(0.64, 0.40, 0.34),
		Color(0.42, 0.50, 0.36),
		Color(0.56, 0.48, 0.30),
		Color(0.38, 0.34, 0.52),
		Color(0.70, 0.54, 0.42),
	]

	var vid := 0
	for r in routes:
		var a: Vector3 = r["a"]
		var b: Vector3 = r["b"]
		var spd: float = float(r["speed"])
		for k in range(2):
			var t0 := 0.18 + float(k) * 0.52
			var p0 := a.lerp(b, t0)
			p0.y = LayoutV4.deck_y_at_xz(Vector2(p0.x, p0.z))
			var dir := (b - a).normalized()
			var yaw := atan2(dir.x, dir.z)
			var rig := _spawn_articulated_person(
				"Visitor_%02d" % vid,
				p0,
				yaw,
				vis_colors[vid % vis_colors.size()],
				Color(0.13, 0.11, 0.10),
				(vid % 6 == 0)
			)
			_visitor_entries.append({
				"rig": rig,
				"a": a,
				"b": b,
				"t": t0,
				"dir": 1.0 if k == 0 else -1.0,
				"speed": spd / maxf(a.distance_to(b), 4.0),
				"phase": float(vid) * 0.63,
				"seated": false,
			})
			vid += 1

	# 2) 望潮酒楼戏台观众现改由 _build_tavern_life_v6() 精准落座于堂内 6 桌 24 席，不再悬空放置
	var opera := LayoutV4.get_opera_courtyard()
	if not bool(opera.get("inside_tavern", false)):
		var stage_c: Vector3 = Vector3(29.2, 1.75, 312.2)
		var sc_arr: Array = opera.get("stage_center", [])
		if sc_arr.size() >= 3:
			stage_c = Vector3(float(sc_arr[0]), float(sc_arr[1]), float(sc_arr[2]))
		for idx in range(8):
			var col_i := idx % 4
			var row_i := idx / 4
			var px := stage_c.x - 4.2 + float(col_i) * 2.8
			var pz := stage_c.z + 6.4 + float(row_i) * 2.4
			var py := LayoutV4.deck_y_at_xz(Vector2(px, pz))
			var look_yaw := atan2(stage_c.x - px, stage_c.z - pz)
			var rig_o := _spawn_articulated_person(
				"OperaAudience_%02d" % idx,
				Vector3(px, py, pz),
				look_yaw,
				vis_colors[(idx + 2) % vis_colors.size()],
				Color(0.14, 0.12, 0.11),
				false
			)
			_visitor_entries.append({
				"rig": rig_o,
				"phase": float(idx) * 0.95,
				"seated": true,
			})

	if arch != null and arch.has_method("get_seat_spots"):
		var seats: Array = arch.call("get_seat_spots")
		for idx in range(mini(seats.size(), 16)):
			var s := seats[idx] as Dictionary
			var sp: Vector3 = s.get("pos", Vector3.ZERO)
			var syaw := float(s.get("yaw", 0.0)) + PI
			var rig_s := _spawn_articulated_person(
				"TeaGuest_%02d" % idx,
				Vector3(sp.x, sp.y - 0.14, sp.z),
				syaw,
				vis_colors[(idx + 1) % vis_colors.size()],
				Color(0.16, 0.13, 0.11),
				false
			)
			_visitor_entries.append({
				"rig": rig_s,
				"phase": float(idx) * 1.15,
				"seated": true,
			})


func _build_fish_parade() -> void:
	_parade_entries.clear()
	_parade_points.clear()
	_parade_cum_lens.clear()
	_parade_total_len = 0.0

	var wps := LayoutV4.get_fish_parade_waypoints()
	for wp_v in wps:
		var wp := wp_v as Array
		if wp.size() >= 3:
			var v := Vector3(float(wp[0]), float(wp[1]), float(wp[2]))
			v.y = LayoutV4.deck_y_at_xz(Vector2(v.x, v.z))
			_parade_points.append(v)

	if _parade_points.size() < 2:
		# 保底回环：南海埠上岸 -> 西街 -> 横巷四 -> 东街回港
		_parade_points = [
			Vector3(-28.0, 1.75, 408.5),
			Vector3(-14.3, 1.75, 406.0),
			Vector3(-14.3, 1.75, 368.0),
			Vector3(-14.3, 1.75, 330.0),
			Vector3(41.3, 1.75, 330.0),
			Vector3(41.3, 1.75, 368.0),
			Vector3(41.3, 1.75, 406.0),
			Vector3(14.0, 1.75, 408.5),
		]

	# 闭合环路累计长度表
	var acc := 0.0
	_parade_cum_lens.append(0.0)
	for i in range(_parade_points.size()):
		var p0 := _parade_points[i]
		var p1 := _parade_points[(i + 1) % _parade_points.size()]
		acc += p0.distance_to(p1)
		_parade_cum_lens.append(acc)
	_parade_total_len = maxf(acc, 1.0)

	# 8 人鱼灯队伍配置：锣手领队 + 前后两人抬大鳌鱼灯 + 五名长杆锦鲤花灯舞手
	var parade_roles := [
		{"role": "gong", "robe": Color(0.68, 0.22, 0.16), "spacing": 0.0},
		{"role": "big_fish_lead", "robe": Color(0.76, 0.28, 0.18), "spacing": 2.3},
		{"role": "big_fish_rear", "robe": Color(0.76, 0.28, 0.18), "spacing": 3.6},
		{"role": "fish_pole", "robe": Color(0.66, 0.34, 0.18), "spacing": 5.8},
		{"role": "fish_pole", "robe": Color(0.24, 0.42, 0.56), "spacing": 8.0},
		{"role": "fish_pole", "robe": Color(0.70, 0.26, 0.24), "spacing": 10.2},
		{"role": "fish_pole", "robe": Color(0.46, 0.30, 0.52), "spacing": 12.4},
		{"role": "fish_pole", "robe": Color(0.68, 0.44, 0.18), "spacing": 14.6},
	]

	for i in range(parade_roles.size()):
		var cfg := parade_roles[i] as Dictionary
		var s := fposmod(_parade_s - float(cfg["spacing"]), _parade_total_len)
		var sample := _sample_parade_path(s)
		var rig := _spawn_articulated_person(
			"FishParade_%02d_%s" % [i, str(cfg["role"])],
			sample["pos"],
			sample["yaw"],
			cfg["robe"],
			Color(0.12, 0.10, 0.09),
			false,
			Color(0.88, 0.72, 0.36, 1.0)
		)
		var arm_l := rig["arm_l"] as Node3D
		var arm_r := rig["arm_r"] as Node3D
		var role := str(cfg["role"])
		var fish_prop: Node3D = null

		match role:
			"gong":
				BazaarAssetKit.spawn_mesh(
					arm_l,
					"prop_parade_gong",
					Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.0, -0.34, 0.08)),
					420.0,
					false,
					"ParadeGong_%02d" % i
				)
			"big_fish_lead":
				fish_prop = BazaarAssetKit.spawn_mesh(
					rig["root"],
					"prop_parade_big_fish",
					Transform3D(Basis.IDENTITY, Vector3(0.0, 1.05, -0.65)),
					540.0,
					false,
					"ParadeBigFish"
				)
			"big_fish_rear":
				pass  # 紧跟主鱼尾杆下配合抬行
			"fish_pole":
				fish_prop = BazaarAssetKit.spawn_mesh(
					arm_r,
					"prop_parade_fish_pole",
					Transform3D(Basis.IDENTITY, Vector3(0.0, -0.30, 0.10)),
					500.0,
					false,
					"ParadeFishPole_%02d" % i
				)

		_parade_entries.append({
			"role": role,
			"spacing": float(cfg["spacing"]),
			"rig": rig,
			"arm_l": arm_l,
			"arm_r": arm_r,
			"fish_prop": fish_prop,
			"phase": float(i) * 0.72,
			"pos": sample["pos"],
		})


func _sample_parade_path(s_in: float) -> Dictionary:
	var n := _parade_points.size()
	if n < 2:
		return {"pos": Vector3(-14.3, 1.75, 330.0), "yaw": 0.0}
	var s := fposmod(s_in, _parade_total_len)
	for i in range(n):
		var c0 := _parade_cum_lens[i]
		var c1 := _parade_cum_lens[i + 1]
		if s <= c1 or i == n - 1:
			var seg_len := maxf(c1 - c0, 0.001)
			var u := clampf((s - c0) / seg_len, 0.0, 1.0)
			var p0 := _parade_points[i]
			var p1 := _parade_points[(i + 1) % n]
			var pos := p0.lerp(p1, u)
			pos.y = LayoutV4.deck_y_at_xz(Vector2(pos.x, pos.z))
			var dir := p1 - p0
			dir.y = 0.0
			var yaw := atan2(dir.x, dir.z) if dir.length_squared() > 1e-5 else 0.0
			return {"pos": pos, "yaw": yaw}
	return {"pos": _parade_points[0], "yaw": 0.0}


func _build_steamer_steam_mm(arch: Node) -> void:
	_steamer_spots.clear()
	_steamer_motes.clear()
	if arch != null and arch.has_method("get_steamer_spots"):
		_steamer_spots = (arch.call("get_steamer_spots") as Array).duplicate()
	if _steamer_spots.is_empty():
		return

	var motes_per_spot := 8
	var total := _steamer_spots.size() * motes_per_spot
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.17
	sm.height = 0.24
	sm.radial_segments = 6
	sm.rings = 3
	mm.mesh = sm
	mm.instance_count = total

	var steam_mat := StandardMaterial3D.new()
	steam_mat.albedo_color = Color(0.96, 0.96, 0.98, 0.42)
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	steam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	steam_mat.no_depth_test = false

	_steamer_mm = MultiMeshInstance3D.new()
	_steamer_mm.name = "BazaarSteamerSteamMM"
	_steamer_mm.multimesh = mm
	_steamer_mm.material_override = steam_mat
	_steamer_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_steamer_mm.visibility_range_end = 260.0
	add_child(_steamer_mm)

	for si in range(_steamer_spots.size()):
		var origin := _steamer_spots[si]
		for k in range(motes_per_spot):
			var idx := si * motes_per_spot + k
			var phase := float(k) / float(motes_per_spot) + float(si) * 0.13
			_steamer_motes.append({
				"idx": idx,
				"origin": origin,
				"phase": fmod(phase, 1.0),
				"jitter_x": _rng.randf_range(-0.18, 0.18),
				"jitter_z": _rng.randf_range(-0.18, 0.18),
				"speed": _rng.randf_range(0.48, 0.72),
				"spot_idx": si,
			})
			mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, origin))


func _build_sky_lanterns_mm() -> void:
	_sky_lanterns.clear()
	var count := 48
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(0.75, 1.05, 0.75)
	mm.mesh = bm
	mm.instance_count = count

	_sky_lantern_mm = MultiMeshInstance3D.new()
	_sky_lantern_mm.name = "BazaarSkyLanternsMM"
	_sky_lantern_mm.multimesh = mm
	_sky_lantern_mm.material_override = _mats.get("sky_lantern")
	_sky_lantern_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky_lantern_mm.visibility_range_end = 1100.0
	_sky_lantern_mm.visible = false
	add_child(_sky_lantern_mm)

	for i in range(count):
		var base_p := Vector3(
			_rng.randf_range(-62.0, 118.0),
			_rng.randf_range(26.0, 74.0),
			_rng.randf_range(168.0, 428.0)
		)
		var sc := _rng.randf_range(0.75, 1.25)
		_sky_lanterns.append({
			"idx": i,
			"base": base_p,
			"scale": sc,
			"phase": _rng.randf_range(0.0, TAU),
			"rise_rate": _rng.randf_range(0.55, 1.15),
		})
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), base_p))


func _build_lotus_lanterns_mm() -> void:
	_lotus_positions.clear()
	# 南海埠与东西两街水畔浮灯（Z∈[414, 434] 海面）
	var seed_pts := [
		Vector3(-24.0, -2.35, 416.0), Vector3(-16.0, -2.35, 419.5), Vector3(-8.5, -2.35, 415.0),
		Vector3(2.0, -2.35, 421.0),   Vector3(10.0, -2.35, 417.5),  Vector3(18.5, -2.35, 422.5),
		Vector3(28.0, -2.35, 416.5),  Vector3(36.0, -2.35, 420.0),  Vector3(44.5, -2.35, 417.0),
		Vector3(52.0, -2.35, 421.5),  Vector3(-32.0, -2.35, 422.0), Vector3(14.0, -2.35, 428.0),
	]
	for p in seed_pts:
		_lotus_positions.append(p)
	_rebuild_lotus_mm()


func _rebuild_lotus_mm() -> void:
	if is_instance_valid(_lotus_mm):
		_lotus_mm.queue_free()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new()
	cm.top_radius = 0.24
	cm.bottom_radius = 0.14
	cm.height = 0.16
	cm.radial_segments = 8
	mm.mesh = cm
	mm.instance_count = _lotus_positions.size()
	for i in range(_lotus_positions.size()):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _lotus_positions[i]))
	_lotus_mm = MultiMeshInstance3D.new()
	_lotus_mm.name = "BazaarLotusLanternsMM"
	_lotus_mm.multimesh = mm
	_lotus_mm.material_override = _mats.get("lotus_glow")
	_lotus_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lotus_mm.visibility_range_end = 420.0
	add_child(_lotus_mm)


func _light_overlapped_buckets(pos: Vector3, rad: float) -> Array[String]:
	var out: Array[String] = []
	var ix0 := clampi(int(floorf((pos.x - rad - BUCKET_X0) / BUCKET_STEP_X)), 0, BUCKET_NX - 1)
	var ix1 := clampi(int(floorf((pos.x + rad - BUCKET_X0) / BUCKET_STEP_X)), 0, BUCKET_NX - 1)
	var iz0 := clampi(int(floorf((pos.z - rad - BUCKET_Z0) / BUCKET_STEP_Z)), 0, BUCKET_NZ - 1)
	var iz1 := clampi(int(floorf((pos.z + rad - BUCKET_Z0) / BUCKET_STEP_Z)), 0, BUCKET_NZ - 1)
	for ix in range(ix0, ix1 + 1):
		for iz in range(iz0, iz1 + 1):
			var rx0 := BUCKET_X0 + float(ix) * BUCKET_STEP_X
			var rx1 := rx0 + BUCKET_STEP_X
			var rz0 := BUCKET_Z0 + float(iz) * BUCKET_STEP_Z
			var rz1 := rz0 + BUCKET_STEP_Z
			var cx := clampf(pos.x, rx0, rx1)
			var cz := clampf(pos.z, rz0, rz1)
			var dx := pos.x - cx
			var dz := pos.z - cz
			if dx * dx + dz * dz <= rad * rad:
				out.append("BKT_%d_%d" % [ix, iz])
	return out


func _build_spatial_lights() -> void:
	for fl in _festival_lights:
		var l_node := fl["light"] as OmniLight3D
		if is_instance_valid(l_node):
			l_node.queue_free()
	for pl in _parade_lights:
		var p_node := pl["light"] as OmniLight3D
		if is_instance_valid(p_node):
			p_node.queue_free()
	_festival_lights.clear()
	_parade_lights.clear()
	_bucket_counts.clear()
	for ix in range(BUCKET_NX):
		for iz in range(BUCKET_NZ):
			_bucket_counts["BKT_%d_%d" % [ix, iz]] = 0

	var candidates: Array[Dictionary] = []

	# 1) 东西主街与V7新坊主干暖灯
	var z_strip := [168.0, 198.0, 228.0, 258.0, 286.0, 314.0]
	for zi in range(z_strip.size()):
		var z_pt := float(z_strip[zi])
		var xw := -16.5
		var yw := LayoutV4.deck_y_at_xz(Vector2(xw, z_pt)) + 4.10
		candidates.append({
			"pos": Vector3(xw, yw, z_pt),
			"col": Color(1.0, 0.76, 0.44),
			"rad": 14.0,
			"energy": 3.40,
			"atten": 0.56,
			"prio": 6,
		})
		var xe := 43.0
		var ye := LayoutV4.deck_y_at_xz(Vector2(xe, z_pt)) + 4.10
		candidates.append({
			"pos": Vector3(xe, ye, z_pt),
			"col": Color(1.0, 0.78, 0.46),
			"rad": 14.0,
			"energy": 3.20,
			"atten": 0.56,
			"prio": 6,
		})

	# 2) V7 十二万方全城核心主角灯点（严格受 <=72 安置 / <=34 同屏激活 / 每桶 <=4 管控）
	var spine_specs := [
		[Vector3(-10.0, 5.2, 336.5), Color(1.0, 0.70, 0.34), 16.0, 4.80, 10],   # 望潮酒楼首层
		[Vector3(-10.0, 4.6, 347.5), Color(1.0, 0.76, 0.40), 14.0, 4.60, 10],   # 望潮酒楼戏台
		[Vector3(-10.0, 9.2, 353.0), Color(1.0, 0.72, 0.36), 15.0, 4.40, 10],   # 望潮酒楼二层看廊
		[Vector3(20.5, 4.4, 353.8),  Color(1.0, 0.76, 0.42), 13.0, 3.80, 9],    # 灯坊巷与起帆
		[Vector3(34.0, 6.8, 355.0),  Color(1.0, 0.72, 0.36), 14.5, 4.40, 10],   # 千帆主帆
		[Vector3(44.0, 6.2, 354.5),  Color(1.0, 0.76, 0.42), 13.0, 3.60, 8],    # 千帆归帆
		[Vector3(52.0, 4.6, 355.8),  Color(1.0, 0.72, 0.38), 13.5, 3.40, 9],    # 放灯埠
		[Vector3(29.0, 4.8, 326.0),  Color(1.0, 0.74, 0.38), 14.0, 3.30, 8],    # 流光灯坊
		[Vector3(3.0, 5.2, 294.0),   Color(1.0, 0.78, 0.46), 14.0, 3.20, 8],    # 露天百戏大场
		[Vector3(-42.5, 4.4, 366.0), Color(1.0, 0.74, 0.42), 13.5, 2.60, 7],    # 西登岸码头
		[Vector3(16.5, 3.4, 396.5),  Color(0.96, 0.76, 0.48), 13.5, 2.30, 7],   # 对岸观景台
		[Vector3(15.0, 5.8, 176.0),  Color(1.0, 0.80, 0.50), 15.0, 2.50, 7],    # 百工藏珍大作坊
		[Vector3(13.5, 5.2, 257.0),  Color(1.0, 0.78, 0.46), 15.0, 2.30, 6],    # 投壶庭
		[Vector3(94.0, 5.2, 198.0),  Color(1.0, 0.76, 0.46), 15.5, 2.30, 6],    # 极东次街北
		[Vector3(94.0, 5.0, 252.0),  Color(1.0, 0.76, 0.46), 15.5, 2.30, 6],    # 极东次街南
		# V7 新西坊・曲水竹茶苑・百味大食坊・市舶司・月照水上大戏苑・双飞虹桥
		[Vector3(-205.0, 6.2, 205.0), Color(0.92, 0.88, 0.58), 15.5, 3.40, 10], # 浮翠望月竹亭
		[Vector3(-185.0, 5.0, 205.0), Color(1.0, 0.82, 0.52), 14.5, 2.90, 8],  # 竹林曲水东廊
		[Vector3(-114.0, 8.8, 178.0), Color(1.0, 0.78, 0.46), 15.5, 3.20, 8],  # 西台地北街
		[Vector3(-114.0, 8.8, 212.0), Color(1.0, 0.78, 0.46), 15.5, 3.20, 8],  # 西台地十字广场
		[Vector3(-114.0, 8.8, 244.0), Color(1.0, 0.78, 0.46), 15.5, 3.10, 8],  # 西台地南口
		[Vector3(-195.0, 5.4, 308.0), Color(1.0, 0.74, 0.38), 16.5, 4.20, 10], # 百味潮汐大食坊中庭
		[Vector3(-195.0, 4.4, 336.0), Color(1.0, 0.72, 0.40), 14.5, 3.20, 8],  # 西港卸鲜食廊码头
		[Vector3(-158.0, 5.0, 304.0), Color(1.0, 0.74, 0.40), 14.5, 3.50, 9],  # 市舶司货栈亭
		[Vector3(-150.0, 5.6, 434.0), Color(1.0, 0.70, 0.36), 16.5, 4.80, 10], # 月照水上大戏苑主台
		[Vector3(-150.0, 4.8, 462.0), Color(1.0, 0.76, 0.44), 16.0, 3.60, 9],  # 月照戏苑南看台
		[Vector3(-102.0, 7.0, 460.0), Color(1.0, 0.74, 0.42), 13.5, 3.00, 7],  # 西飞虹连屿桥
		[Vector3(-70.0, 7.0, 426.0),  Color(1.0, 0.74, 0.42), 13.5, 3.00, 7],  # 北飞虹连屿桥
	]
	for hs in spine_specs:
		candidates.append({
			"pos": hs[0],
			"col": hs[1],
			"rad": float(hs[2]),
			"energy": float(hs[3]),
			"atten": 0.78,
			"prio": int(hs[4]),
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["prio"]) > int(b["prio"])
	)

	var lid := 0
	for c in candidates:
		if _festival_lights.size() >= 70: # 连同 2 盏鱼灯严格 <= 72 盏总安置门禁！
			break
		var pos: Vector3 = c["pos"]
		var rad := float(c["rad"])
		var buckets := _light_overlapped_buckets(pos, rad)
		# 严格限流每桶静态点光 <= 4（连同移动鱼灯 <= 6，远低于 Mobile 8 盏上限），保证不丢任何主街关键灯池
		var cap := 4
		var ok := true
		for bk in buckets:
			if int(_bucket_counts.get(bk, 0)) >= cap:
				ok = false
				break
		if not ok:
			continue

		for bk in buckets:
			_bucket_counts[bk] = int(_bucket_counts.get(bk, 0)) + 1

		var ol := OmniLight3D.new()
		ol.name = "BazaarNightLight_%02d" % lid
		ol.position = pos
		ol.light_color = c["col"]
		ol.omni_range = rad
		ol.omni_attenuation = float(c.get("atten", 0.78))
		ol.light_energy = 0.0
		ol.shadow_enabled = false
		ol.visible = false
		add_child(ol)
		_festival_lights.append({
			"light": ol,
			"base_energy": float(c["energy"]),
			"buckets": buckets,
		})
		lid += 1

	# 4) 鱼灯队伍领队大鱼灯随行点光（仅夜间点亮）
	if not _parade_entries.is_empty():
		for p_idx in [1, 5]:
			if p_idx < _parade_entries.size():
				var p_entry := _parade_entries[p_idx] as Dictionary
				var p_root := (p_entry["rig"] as Dictionary)["root"] as Node3D
				var pol := OmniLight3D.new()
				pol.name = "ParadeFishOmni_%d" % p_idx
				pol.position = Vector3(0.0, 2.15, -0.3)
				pol.light_color = Color(1.0, 0.58, 0.24)
				pol.omni_range = 10.5
				pol.omni_attenuation = 1.8
				pol.light_energy = 0.0
				pol.shadow_enabled = false
				pol.visible = false
				p_root.add_child(pol)
				_parade_lights.append({
					"light": pol,
					"base_energy": 2.35 if p_idx == 1 else 1.55,
				})

	_max_lights_per_bucket = 0
	for k in _bucket_counts.keys():
		var cnt := int(_bucket_counts[k])
		if cnt > _max_lights_per_bucket:
			_max_lights_per_bucket = cnt


var _sector_awake := true

func set_sector_awake(awake: bool) -> void:
	if _sector_awake == awake:
		return
	_sector_awake = awake
	set_process(awake)
	if not awake:
		for fl in _festival_lights:
			var ol := fl["light"] as OmniLight3D
			if is_instance_valid(ol):
				ol.visible = false
		for pl in _parade_lights:
			var pol := pl["light"] as OmniLight3D
			if is_instance_valid(pol):
				pol.visible = false
	else:
		sync_night(_night_f, _sunset_f)


func _get_player_pos() -> Vector3:
	if _owner_layer != null and _owner_layer.get("player") is Node3D:
		return (_owner_layer.get("player") as Node3D).global_position
	return Vector3(14.0, 2.75, 220.0)


func sync_night(night_f: float, sunset_f: float) -> void:
	_night_f = clampf(night_f, 0.0, 1.0)
	_sunset_f = clampf(sunset_f, 0.0, 1.0)
	_update_active_lights()
	var is_lit := (_night_f > 0.15 or _sunset_f > 0.15)
	if is_instance_valid(_sky_lantern_mm):
		_sky_lantern_mm.visible = (_night_f > 0.18 or _sunset_f > 0.35)

	# 同步六片千帆绢面自发光（白天严格为 0.0）
	var sail_glow := (_sunset_f * 0.62 + _night_f * 0.80) if is_lit else 0.0
	for se in _sail_entries:
		var sm := se["mat"] as ShaderMaterial
		if sm != null:
			var boost_sun := 1.08 if bool(se["has_sun"]) else 1.0
			sm.set_shader_parameter("glow_factor", sail_glow * boost_sun)
			if not _show_active:
				sm.set_shader_parameter("show_wave", -0.5)


func _update_active_lights() -> void:
	var is_lit := (_night_f > 0.15 or _sunset_f > 0.15) and _sector_awake
	var mult := clampf(_night_f * 1.05 + _sunset_f * 0.58, 0.0, 1.25) if is_lit else 0.0
	if is_lit and _festival_boost_sec > 0.0:
		mult *= 1.18

	_active_lights_count = 0
	if not is_lit:
		for fl in _festival_lights:
			var ol := fl["light"] as OmniLight3D
			if is_instance_valid(ol):
				ol.visible = false
				ol.light_energy = 0.0
		for pl in _parade_lights:
			var pol := pl["light"] as OmniLight3D
			if is_instance_valid(pol):
				pol.visible = false
				pol.light_energy = 0.0
		return

	# 入夜按距玩家距离由近及远精选最多 32 盏静态灯（+2 游灯 = 同屏严格 <= 34，>150m 自动熄灭）
	var p_pos := _get_player_pos()
	var ranked: Array[Dictionary] = []
	for i in range(_festival_lights.size()):
		var fl := _festival_lights[i]
		var ol := fl["light"] as OmniLight3D
		if not is_instance_valid(ol):
			continue
		var d2 := ol.position.distance_squared_to(p_pos)
		if d2 <= 22500.0: # 150.0 m^2
			ranked.append({"idx": i, "d2": d2})
		else:
			ol.visible = false
			ol.light_energy = 0.0
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d2"]) < float(b["d2"])
	)
	var active_set := {}
	for k in range(mini(32, ranked.size())):
		active_set[int(ranked[k]["idx"])] = true
	for i in range(_festival_lights.size()):
		var fl := _festival_lights[i]
		var ol := fl["light"] as OmniLight3D
		if not is_instance_valid(ol):
			continue
		var on := active_set.has(i)
		ol.visible = on
		ol.light_energy = float(fl["base_energy"]) * mult if on else 0.0
		if on:
			_active_lights_count += 1

	for pl in _parade_lights:
		var pol := pl["light"] as OmniLight3D
		if is_instance_valid(pol):
			var p_on := pol.global_position.distance_squared_to(p_pos) <= 22500.0
			pol.visible = p_on
			pol.light_energy = float(pl["base_energy"]) * mult if p_on else 0.0
			if p_on:
				_active_lights_count += 1


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_time_acc += dt
	var p_pos := _get_player_pos()
	if _festival_boost_sec > 0.0:
		_festival_boost_sec = maxf(0.0, _festival_boost_sec - dt)
		if _festival_boost_sec == 0.0:
			sync_night(_night_f, _sunset_f)
	if _night_f > 0.15 or _sunset_f > 0.15:
		_light_refresh_cd += dt
		if _light_refresh_cd >= 0.25:
			_light_refresh_cd = 0.0
			_update_active_lights()

	# 1) 四类动态摊贩专业动作（>140m 自动冻结骨骼摆动）
	for ve in _vendor_entries:
		var rig := ve["rig"] as Dictionary
		var root := rig["root"] as Node3D
		if root.position.distance_squared_to(p_pos) > 19600.0:
			continue
		var kind := str(ve["kind"])
		var ph := float(ve["phase"])
		var arm_r := ve["arm_r"] as Node3D
		var arm_l := ve["arm_l"] as Node3D
		var head := rig["head"] as Node3D
		var t := _time_acc + ph

		match kind:
			"steamer":
				# 周期掀开竹笼盖查看热包（与蒸汽同步！）
				var lift_wave := 0.5 + 0.5 * sin(t * 1.45)
				var lift_amt := clampf((lift_wave - 0.35) / 0.65, 0.0, 1.0)
				ve["lid_open"] = lift_amt
				arm_r.rotation.x = lerpf(-0.58, -1.32, lift_amt)
				arm_r.rotation.z = lerpf(-0.10, -0.32, lift_amt)
				arm_l.rotation.x = -0.35 + sin(t * 1.45) * 0.10
				head.rotation.x = 0.18 * lift_amt
			"sugar":
				# 手持糖画铜勺在石板上绕 8 字浇画糖龙/糖鱼
				arm_r.rotation.x = -0.92 + sin(t * 2.5) * 0.16
				arm_r.rotation.z = -0.16 + cos(t * 1.25) * 0.28
				arm_r.rotation.y = sin(t * 1.25) * 0.22
				arm_l.rotation.x = -0.45
				head.rotation.x = 0.22
				head.rotation.y = sin(t * 1.25) * 0.14
			"yuanxiao":
				# 手持长柄铜勺在沸水大锅内循环搅动/舀圆子
				arm_r.rotation.x = -0.96 + sin(t * 2.8) * 0.20
				arm_r.rotation.y = sin(t * 1.4) * 0.30
				arm_r.rotation.z = -0.14 + cos(t * 2.8) * 0.14
				arm_l.rotation.x = -0.62 + sin(t * 1.4) * 0.10
				head.rotation.x = 0.20
			"lantern":
				# 左手托骨、右手编扎与抬灯端详花灯
				var check_w := 0.5 + 0.5 * sin(t * 1.1)
				arm_l.rotation.x = -0.82 + sin(t * 1.8) * 0.10
				arm_r.rotation.x = lerpf(-0.88 + sin(t * 3.1) * 0.16, -1.36, clampf((check_w - 0.6) * 2.5, 0.0, 1.0))
				arm_r.rotation.y = 0.20 * sin(t * 1.9)
				head.rotation.y = sin(t * 1.1) * 0.18
			"sachet":
				arm_l.rotation.x = -0.48 + sin(t * 1.6) * 0.14
				arm_r.rotation.x = -0.52 + cos(t * 1.6) * 0.14
				head.rotation.y = sin(t * 0.8) * 0.16
			_:
				arm_l.rotation.x = -0.22 + sin(t * 1.2) * 0.08
				arm_r.rotation.x = -0.25 + cos(t * 1.3) * 0.10
				head.rotation.y = sin(t * 0.7) * 0.15

	# 2) 蒸笼/汤圆沸锅热蒸汽 MultiMesh（与摊贩掀盖联动）
	if is_instance_valid(_steamer_mm) and not _steamer_motes.is_empty():
		var mm := _steamer_mm.multimesh
		for m in _steamer_motes:
			var sp_idx := int(m["spot_idx"])
			var open_boost := 0.0
			if sp_idx < _vendor_steamer_entries.size():
				open_boost = float(_vendor_steamer_entries[sp_idx]["lid_open"])
			var life := fmod(float(m["phase"]) + _time_acc * (float(m["speed"]) + open_boost * 0.45), 1.0)
			var orig: Vector3 = m["origin"]
			var rise_h := (1.55 + open_boost * 0.95) * life
			var p := orig + Vector3(
				float(m["jitter_x"]) * (0.5 + life * 1.8) + sin(_time_acc * 1.7 + life * 4.0) * 0.08,
				rise_h,
				float(m["jitter_z"]) * (0.5 + life * 1.8)
			)
			var sc := (0.45 + sin(life * PI) * (0.75 + open_boost * 0.55))
			mm.set_instance_transform(int(m["idx"]), Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc * 0.72, sc)), p))

	# 3) 8 人鱼灯巡游队伍推进（沿南海埠 -> 西街 -> 横巷四 -> 东街回港闭环）
	if _parade_total_len > 1.0 and not _parade_entries.is_empty():
		var p_speed := 2.95 if _festival_boost_sec > 0.0 else 2.05
		_parade_s = fposmod(_parade_s + p_speed * dt, _parade_total_len)
		for idx in range(_parade_entries.size()):
			var pe := _parade_entries[idx] as Dictionary
			var s := fposmod(_parade_s - float(pe["spacing"]), _parade_total_len)
			var smp := _sample_parade_path(s)
			var rig := pe["rig"] as Dictionary
			var root := rig["root"] as Node3D
			var pos: Vector3 = smp["pos"]
			var yaw: float = float(smp["yaw"])
			var ph := float(pe["phase"])
			var stride := sin(_time_acc * 6.2 + ph)
			root.position = Vector3(pos.x, pos.y + absf(stride) * 0.04, pos.z)
			root.rotation.y = yaw
			pe["pos"] = root.position
			if pos.distance_squared_to(p_pos) > 19600.0:
				continue

			(rig["leg_l"] as Node3D).rotation.x = stride * 0.42
			(rig["leg_r"] as Node3D).rotation.x = -stride * 0.42

			var role := str(pe["role"])
			var arm_l := pe["arm_l"] as Node3D
			var arm_r := pe["arm_r"] as Node3D
			match role:
				"gong":
					arm_l.rotation.x = -0.78
					arm_r.rotation.x = -0.82 + sin(_time_acc * 5.2) * 0.36
				"big_fish_lead", "big_fish_rear":
					arm_l.rotation.x = -1.25 + stride * 0.10
					arm_r.rotation.x = -1.25 - stride * 0.10
					var fprop := pe["fish_prop"] as Node3D
					if is_instance_valid(fprop):
						fprop.rotation.y = sin(_time_acc * 3.1) * 0.12
						fprop.rotation.z = cos(_time_acc * 3.1) * 0.07
				_:
					arm_l.rotation.x = -0.25 - stride * 0.25
					arm_r.rotation.x = -1.18 + sin(_time_acc * 3.4 + ph) * 0.22
					var fp := pe["fish_prop"] as Node3D
					if is_instance_valid(fp):
						fp.rotation.z = sin(_time_acc * 3.8 + ph) * 0.14

	# 4) 街巷游走/就座群众
	for ve in _visitor_entries:
		var rig := ve["rig"] as Dictionary
		var root := rig["root"] as Node3D
		var ph := float(ve["phase"])
		if bool(ve["seated"]):
			(rig["head"] as Node3D).rotation.y = sin(_time_acc * 0.85 + ph) * 0.18
			(rig["arm_r"] as Node3D).rotation.x = -0.55 + sin(_time_acc * 1.1 + ph) * 0.06
			continue

		var cur_t := float(ve["t"]) + float(ve["dir"]) * float(ve["speed"]) * dt
		if cur_t >= 1.0:
			cur_t = 1.0
			ve["dir"] = -1.0
		elif cur_t <= 0.0:
			cur_t = 0.0
			ve["dir"] = 1.0
		ve["t"] = cur_t

		var a: Vector3 = ve["a"]
		var b: Vector3 = ve["b"]
		var wp := a.lerp(b, cur_t)
		wp.y = LayoutV4.deck_y_at_xz(Vector2(wp.x, wp.z))
		var dir_v := (b - a) * float(ve["dir"])
		root.position = wp
		root.rotation.y = atan2(dir_v.x, dir_v.z)
		if wp.distance_squared_to(p_pos) > 19600.0:
			continue
		var st := sin(_time_acc * 4.8 + ph)
		(rig["leg_l"] as Node3D).rotation.x = st * 0.34
		(rig["leg_r"] as Node3D).rotation.x = -st * 0.34
		(rig["arm_l"] as Node3D).rotation.x = -st * 0.24
		(rig["arm_r"] as Node3D).rotation.x = st * 0.24

	# 5) 夜间漫天孔明灯与南海湾摇曳莲花灯
	if is_instance_valid(_sky_lantern_mm) and _sky_lantern_mm.visible:
		var mm_s := _sky_lantern_mm.multimesh
		for sk in _sky_lanterns:
			var bp: Vector3 = sk["base"]
			var s_ph := float(sk["phase"])
			var lift := fmod(_time_acc * float(sk["rise_rate"]) + s_ph * 4.0, 26.0)
			var p := Vector3(
				bp.x + sin(_time_acc * 0.35 + s_ph) * 2.4,
				bp.y + lift,
				bp.z + cos(_time_acc * 0.28 + s_ph) * 2.2
			)
			var sc := float(sk["scale"])
			mm_s.set_instance_transform(int(sk["idx"]), Transform3D(Basis(Vector3.UP, _time_acc * 0.3 + s_ph).scaled(Vector3.ONE * sc), p))

	if is_instance_valid(_lotus_mm):
		var mm_l := _lotus_mm.multimesh
		for i in range(_lotus_positions.size()):
			var lp := _lotus_positions[i]
			var bob := sin(_time_acc * 1.4 + float(i) * 0.85) * 0.045
			mm_l.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _time_acc * 0.25 + float(i)), Vector3(lp.x, lp.y + bob, lp.z)))

	# 6) V7 放灯 15 秒分镜演出 + 月照水上大戏苑 4 人歌舞+打铁花 + 3 巡街货郎担
	_tick_v6_performances(dt)
	V7Figures.tick_moon_theater(_moon_troupe, dt, _time_acc, p_pos)
	V7Figures.tick_mobile_peddlers(_mobile_peddlers, dt, _time_acc, p_pos)


func trigger_pier_lantern_show(force_night_preview: bool = false) -> void:
	# 演出期间重复触发只播放当前一场，结束后再开放下一场（任务书第4节）
	if _show_active:
		return
	if not force_night_preview and _night_f < 0.12 and _sunset_f < 0.12:
		return
	_show_active = true
	_show_elapsed = 0.0
	_public_show_timer = 0.0
	for sk in _show_sky_lanterns:
		var nd := sk["node"] as Node3D
		if is_instance_valid(nd):
			nd.visible = false


func trigger_baixi_catch() -> void:
	_baixi_catch_timer = 5.5


func _tick_v6_performances(dt: float) -> void:
	var is_lit := (_night_f > 0.15 or _sunset_f > 0.15)
	# 入夜/黄昏自动每 180 秒由岸边人物发起公共放灯场次（酒楼二层观众无需下楼即可亲历图④！）
	if is_lit and not _show_active:
		_public_show_timer += dt
		if _public_show_timer >= 180.0:
			trigger_pier_lantern_show(false)

	# --- A. 15秒三段式放灯分镜（0~3s 三看客举灯 -> 3~7s 三组帆依次波纹亮起 -> 7~15s 10盏孔明灯三批升空） ---
	if _show_active:
		_show_elapsed += dt
		var base_glow := maxf(0.95, _sunset_f * 0.92 + _night_f * 1.25)
		# 0~3s: 3 pier spectators raise lanterns sequentially
		for idx in range(_pier_spectators.size()):
			var ps := _pier_spectators[idx] as Dictionary
			var start_t := float(idx) * 0.95
			var lift := clampf((_show_elapsed - start_t) / 1.0, 0.0, 1.0)
			if _show_elapsed > 14.0:
				lift *= clampf((16.5 - _show_elapsed) / 2.5, 0.0, 1.0)
			var ar := ps["arm_r"] as Node3D
			var al := ps["arm_l"] as Node3D
			if is_instance_valid(ar):
				ar.rotation.x = lerpf(-0.35, -1.65, lift)
			if is_instance_valid(al):
				al.rotation.x = lerpf(-0.25, -1.35, lift)

		# 3~7s: Sail Groups 1 -> 2 -> 3 brighten sequentially with wave sweeping up bamboo ribs!
		for se in _sail_entries:
			var grp := int(se["group"])
			var sm := se["mat"] as ShaderMaterial
			if sm == null:
				continue
			var g_start := 3.0 + float(grp - 1) * 1.25
			var g_prog := (_show_elapsed - g_start) / 1.55
			var sun_m := 1.15 if bool(se["has_sun"]) else 1.0
			if g_prog >= 0.0 and g_prog <= 1.4:
				sm.set_shader_parameter("show_wave", clampf(g_prog, -0.2, 1.3))
				sm.set_shader_parameter("glow_factor", base_glow * sun_m * (1.0 + 0.45 * sin(clampf(g_prog, 0.0, 1.0) * PI)))
			elif _show_elapsed > g_start + 1.55 and _show_elapsed < 15.5:
				sm.set_shader_parameter("show_wave", -0.5)
				sm.set_shader_parameter("glow_factor", base_glow * sun_m * 1.18)
			else:
				sm.set_shader_parameter("show_wave", -0.5)
				sm.set_shader_parameter("glow_factor", base_glow * sun_m)

		# 7~15s: 10 Kongming Sky Lanterns lift off in 3 batches from the 3 pier launch spots!
		for sk in _show_sky_lanterns:
			var nd := sk["node"] as Node3D
			if not is_instance_valid(nd):
				continue
			var l_t := float(sk["launch_t"])
			if _show_elapsed >= l_t and _show_elapsed <= 18.0:
				var age := _show_elapsed - l_t
				nd.visible = true
				var origin: Vector3 = sk["origin"]
				var drift_x := float(sk["drift_x"])
				var drift_z := float(sk["drift_z"])
				var rate := float(sk["rise_rate"])
				nd.position = origin + Vector3(
					drift_x * age + sin(_time_acc * 1.1 + l_t) * 0.45,
					age * rate,
					drift_z * age + cos(_time_acc * 0.9 + l_t) * 0.35
				)
				nd.rotation.y = _time_acc * 0.35 + l_t
			else:
				nd.visible = false

		if _show_elapsed >= 17.5:
			_show_active = false
			_show_elapsed = 0.0
			for sk in _show_sky_lanterns:
				var nd := sk["node"] as Node3D
				if is_instance_valid(nd):
					nd.visible = false
			sync_night(_night_f, _sunset_f)

	# --- B. 望潮酒楼 45 秒首演《归舟》（二楼吹笛 -> 持桨入场 -> 鼓点应和 -> 向水廊行礼） + 绕桌伙计 ---
	if not _tavern_actor.is_empty():
		var t45 := fmod(_time_acc, 45.0)
		var arig := _tavern_actor["rig"] as Dictionary
		var aroot := arig["root"] as Node3D
		var base_p: Vector3 = _tavern_actor["base_pos"]
		if is_instance_valid(aroot):
			var sweep := sin(t45 * 0.42) * 1.45
			aroot.position = base_p + Vector3(sweep, 0.0, cos(t45 * 0.28) * 0.55)
			# 末尾 38~45s 转身向南侧水廊行礼
			var target_yaw := 0.0 if t45 >= 38.0 else PI + sin(t45 * 0.5) * 0.35
			aroot.rotation.y = target_yaw
			(arig["arm_r"] as Node3D).rotation.x = -1.05 + sin(_time_acc * 2.4) * 0.45
			(arig["arm_l"] as Node3D).rotation.x = -0.85 + cos(_time_acc * 2.4) * 0.35
			(arig["leg_l"] as Node3D).rotation.x = sin(_time_acc * 3.2) * 0.26
			(arig["leg_r"] as Node3D).rotation.x = -sin(_time_acc * 3.2) * 0.26

	if not _tavern_flutist.is_empty():
		var frig := _tavern_flutist["rig"] as Dictionary
		(frig["arm_r"] as Node3D).rotation.x = -1.18 + sin(_time_acc * 2.0) * 0.08
		(frig["arm_l"] as Node3D).rotation.x = -1.12 - sin(_time_acc * 2.0) * 0.08
		(frig["head"] as Node3D).rotation.z = sin(_time_acc * 1.3) * 0.12

	if not _tavern_waiter.is_empty():
		# 伙计绕 6 桌外缘上菜，严格不横穿戏台正中视线！
		var wrig := _tavern_waiter["rig"] as Dictionary
		var wroot := wrig["root"] as Node3D
		var wpts: Array = _tavern_waiter["pts"]
		var w_idx_f := fmod(_time_acc * 0.22, float(wpts.size()))
		var i0: int = int(floorf(w_idx_f)) % wpts.size()
		var i1: int = (i0 + 1) % wpts.size()
		var frac: float = w_idx_f - floorf(w_idx_f)
		var p0: Vector3 = wpts[i0]
		var p1: Vector3 = wpts[i1]
		var wp := p0.lerp(p1, frac)
		var dvec := p1 - p0
		wroot.position = wp
		if dvec.length_squared() > 0.01:
			wroot.rotation.y = atan2(dvec.x, dvec.z)
		(wrig["arm_r"] as Node3D).rotation.x = -1.15
		(wrig["leg_l"] as Node3D).rotation.x = sin(_time_acc * 5.2) * 0.32
		(wrig["leg_r"] as Node3D).rotation.x = -sin(_time_acc * 5.2) * 0.32

	for bf in _tavern_balcony_figs:
		var brig := bf["rig"] as Dictionary
		var ph := float(bf["phase"])
		(brig["head"] as Node3D).rotation.y = sin(_time_acc * 0.65 + ph) * 0.25
		(brig["arm_r"] as Node3D).rotation.x = -0.85 + sin(_time_acc * 0.9 + ph) * 0.22

	# --- C. 露天百戏场 20 秒循环（5s 招客 -> 8s 递进抛三彩球至 4.85m 越过街棚 -> 7s 向玩家递球/谢场） ---
	if not _baixi_performer.is_empty() and _baixi_balls.size() == 3:
		if _baixi_catch_timer > 0.0:
			_baixi_catch_timer = maxf(0.0, _baixi_catch_timer - dt)
		var prig := _baixi_performer["rig"] as Dictionary
		var proot := prig["root"] as Node3D
		var p_origin: Vector3 = _baixi_performer["origin"]
		var t20 := fmod(_time_acc, 20.0)
		if _baixi_catch_timer > 0.0 and _owner_layer != null and _owner_layer.get("player") != null:
			var pl := _owner_layer.get("player") as Node3D
			var to_p := pl.global_position - p_origin
			proot.rotation.y = atan2(to_p.x, to_p.z)
		else:
			proot.rotation.y = -PI * 0.5 + sin(_time_acc * 0.8) * 0.25

		(prig["arm_l"] as Node3D).rotation.x = -1.25 + sin(_time_acc * 5.5) * 0.45
		(prig["arm_r"] as Node3D).rotation.x = -1.25 - sin(_time_acc * 5.5) * 0.45
		# High visible juggling arcs (peaking at Y_rel = 5.25m so Goods Street sees them clearly above 2.8m awnings!)
		var peak_h := 5.25 if (t20 >= 3.0 and t20 <= 17.0) else 3.45
		for bi in range(3):
			var phase := fposmod(_time_acc * 1.15 + float(bi) / 3.0, 1.0)
			var arc_y := 1.45 + sin(phase * PI) * (peak_h - 1.45)
			var side_z := cos(phase * TAU) * 0.85
			var fwd_x := -0.35 + sin(phase * TAU) * 0.30
			_baixi_balls[bi].position = p_origin + Vector3(fwd_x, arc_y, side_z)


func _build_sail_corridor_v6() -> void:
	# 千帆灯廊 (24m x 8m): 4道门架 (0/8/16/24m, 8处柱脚), 6片曲面绢帆, 6.0m净宽>=5.0m, 4.89m动态净高>=4.8m!
	var sc := LayoutV4.get_sail_corridor()
	if sc.is_empty():
		return
	var yl := LayoutV4.DECK_Y_LOWER
	var portal_xs: Array = sc.get("portal_xs", [20.0, 28.0, 36.0, 44.0])
	var zn := float(sc.get("mast_z_north", 350.6))
	var zs := float(sc.get("mast_z_south", 357.4))
	var mast_hs := [9.0, 11.8, 11.8, 9.0]

	var mb := MatsScript.BazaarMeshLib.new()
	var col_body := StaticBody3D.new()
	col_body.name = "SailCorridorMastPropsCol"
	col_body.collision_layer = 2  # LAYER_CAMERA_IGNORE: player collides cleanly, SpringArm never jolts!
	col_body.collision_mask = 0
	add_child(col_body)

	# 1) Four Timber Portal Frames (8 carved stone footings + 8 timber masts + stepped crossbeams + longitudinal cables)
	for i in range(portal_xs.size()):
		var mx := float(portal_xs[i])
		var mh := float(mast_hs[mini(i, mast_hs.size() - 1)])
		for mz_v in [zn, zs]:
			var mz: float = float(mz_v)
			# Carved Stone Drum Plinth (抱鼓石座 0.70m)
			mb.begin("stone_plinth")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(mx, yl + 0.28, mz)), Vector3(0.72, 0.56, 0.72), 0.85)
			mb.begin("stone_tide")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(mx, yl + 0.08, mz)), Vector3(0.88, 0.16, 0.88), 0.85)
			# Heavy Cedar Timber Mast (木桅)
			mb.begin("timber_dark")
			mb.cylinder(Vector3(mx, yl + 0.52, mz), Vector3(mx, yl + mh, mz), 0.17, 8, true)
			# Side-tied rope cleats on outer edge of mast (zero walkway encroachment!)
			mb.begin("bamboo_green")
			var cleat_z: float = (mz - 0.22) if mz < 354.0 else (mz + 0.22)
			mb.cylinder(Vector3(mx, yl + 1.2, cleat_z), Vector3(mx, yl + mh - 0.6, cleat_z), 0.03, 6, true)
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(0.76, 4.0, 0.76)
			cs.shape = bx
			cs.position = Vector3(mx, yl + 2.0, mz)
			col_body.add_child(cs)
		# Overhead Portal Crossbeam (横杆) + projecting timber tenon ends + diagonal knee braces
		mb.begin("timber_dark")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(mx, yl + mh - 0.45, (zn + zs) * 0.5)), Vector3(0.28, 0.30, zs - zn + 1.4), 0.85)
		mb.begin("timber_old")
		mb.beam(Vector3(mx, yl + mh - 1.55, zn), Vector3(mx, yl + mh - 0.45, zn + 1.15), 0.14)
		mb.beam(Vector3(mx, yl + mh - 1.55, zs), Vector3(mx, yl + mh - 0.45, zs - 1.15), 0.14)

	# Longitudinal overhead tie-beams & rigging cables linking the 4 portal frames
	mb.begin("timber_old")
	for i in range(portal_xs.size() - 1):
		var x0 := float(portal_xs[i])
		var x1 := float(portal_xs[i + 1])
		var h0 := float(mast_hs[i]) - 0.45
		var h1 := float(mast_hs[i + 1]) - 0.45
		for mz_v2 in [zn, zs]:
			var mz2: float = float(mz_v2)
			mb.beam(Vector3(x0, yl + h0, mz2), Vector3(x1, yl + h1, mz2), 0.13)

	var frame_mi := MeshInstance3D.new()
	frame_mi.name = "ThousandSailPortalFrames"
	frame_mi.mesh = mb.build(_mats)
	MatsScript.tag_mesh(frame_mi, 780.0, true)
	add_child(frame_mi)

	# 2) Six Curved 3D Silk Sails (六片曲面绢帆: subdivided billowed mesh + bamboo ribs + 0.28m tassels!)
	_sail_entries.clear()
	var sails: Array = sc.get("sails", [])
	for si in range(sails.size()):
		var sd := sails[si] as Dictionary
		var sw := float(sd["width"])
		var sh := float(sd["height"])
		var bot_y := yl + float(sd["bottom_y"])
		var sx := float(sd["x"])
		var sz := float(sd["z"])
		var yaw := deg_to_rad(float(sd["yaw_deg"]))
		var has_sun := bool(sd.get("has_sun", false))
		var grp := int(sd.get("group", 1))

		var smat := ShaderMaterial.new()
		smat.shader = SAIL_SILK_SHADER
		smat.set_shader_parameter("has_sun", 1.0 if has_sun else 0.0)
		smat.set_shader_parameter("glow_factor", 0.0)
		smat.set_shader_parameter("show_wave", -0.5)
		smat.set_shader_parameter("sway_amp", 0.14)
		smat.set_shader_parameter("sway_phase", float(si) * 1.15)
		smat.set_shader_parameter("rib_count", 5.0 if has_sun else 3.0)

		var sail_mesh := _make_curved_sail_mesh(sw, sh, 10, 12, 0.72 if has_sun else 0.45)
		var smi := MeshInstance3D.new()
		smi.name = "SailSilk_" + str(sd["id"])
		smi.mesh = sail_mesh
		smi.material_override = smat
		smi.position = Vector3(sx, bot_y, sz)
		smi.rotation.y = yaw
		MatsScript.tag_mesh(smi, 780.0, false)
		add_child(smi)

		# Suspension lines up to portal beam + 3 short bottom tassels (0.28m -> min clearance 4.89m >= 4.80m!)
		var rig_mb := MatsScript.BazaarMeshLib.new()
		rig_mb.begin("bamboo_green")
		for tx_v in [-sw * 0.42, 0.0, sw * 0.42]:
			var tx: float = float(tx_v)
			rig_mb.cylinder(Vector3(tx, sh, 0.0), Vector3(tx, sh + 0.85, 0.0), 0.024, 6, true)
		rig_mb.begin("silk_red")
		for tx_v2 in [-sw * 0.38, 0.0, sw * 0.38]:
			var tx2: float = float(tx_v2)
			rig_mb.cylinder(Vector3(tx2, 0.0, 0.0), Vector3(tx2, -0.28, 0.0), 0.028, 6, true)
		var rmi := MeshInstance3D.new()
		rmi.name = "SailRig_" + str(sd["id"])
		rmi.mesh = rig_mb.build(_mats)
		MatsScript.tag_mesh(rmi, 700.0, false)
		smi.add_child(rmi)

		_sail_entries.append({
			"id": str(sd["id"]),
			"group": grp,
			"has_sun": has_sun,
			"node": smi,
			"mat": smat,
		})

	# 3) Pier Spectators (3 figures at Lantern-Release Pier who raise lanterns in 0~3s!) & 10 Show Kongming Sky Lanterns!
	_pier_spectators.clear()
	_show_sky_lanterns.clear()
	var lp := LayoutV4.get_lantern_pier()
	var sp_pts: Array = lp.get("spectator_positions", [])
	for pi in range(sp_pts.size()):
		var pa: Array = sp_pts[pi]
		var ppos := Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
		var srig := _spawn_articulated_person("PierSpectator_%d" % pi, ppos, 0.0, Color(0.28 + 0.08 * pi, 0.34, 0.42), Color(0.12, 0.10, 0.09), pi == 1)
		var arm_r := srig["arm_r"] as Node3D
		BazaarAssetKit.spawn_mesh(arm_r, "prop_lantern_round", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.65), Vector3(0.0, -0.46, 0.14)), 480.0, false, "PierHeldLantern")
		_pier_spectators.append({"rig": srig, "arm_r": arm_r, "arm_l": srig["arm_l"]})

	var launch_pts: Array = lp.get("launch_positions", [[46.5, yl + 1.6, 358.4], [51.2, yl + 1.6, 358.6], [55.0, yl + 1.6, 358.2]])
	var k_mat: Material = _mats.get("sky_lantern")
	for ki in range(10):
		var la: Array = launch_pts[ki % launch_pts.size()]
		var orig := Vector3(float(la[0]) + float((ki % 3) - 1) * 0.6, float(la[1]), float(la[2]))
		var knode := Node3D.new()
		knode.name = "ShowKongming_%02d" % ki
		knode.position = orig
		knode.visible = false
		var kmi := MeshInstance3D.new()
		var kcm := CylinderMesh.new()
		kcm.top_radius = 0.34
		kcm.bottom_radius = 0.20
		kcm.height = 0.62
		kcm.radial_segments = 8
		kmi.mesh = kcm
		kmi.material_override = k_mat
		kmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kmi.visibility_range_end = 900.0
		knode.add_child(kmi)
		add_child(knode)
		var batch := ki / 4  # 3 staggered launch waves across 7~12s!
		_show_sky_lanterns.append({
			"node": knode,
			"origin": orig,
			"launch_t": 7.0 + float(batch) * 1.6 + float(ki % 4) * 0.45,
			"rise_rate": 1.65 + float(ki % 3) * 0.32,
			"drift_x": 0.25 + float((ki % 5) - 2) * 0.14,
			"drift_z": 0.45 + float(ki % 3) * 0.18,
		})


func _make_curved_sail_mesh(w: float, h: float, seg_x: int, seg_y: int, bulge: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iy in range(seg_y):
		var v0 := float(iy) / float(seg_y)
		var v1 := float(iy + 1) / float(seg_y)
		var y0 := (1.0 - v0) * h
		var y1 := (1.0 - v1) * h
		var b0 := sin(v0 * PI) * bulge
		var b1 := sin(v1 * PI) * bulge
		# Slight downward taper (narrower top, gracefully fuller curved foot like Song junk sails in 《潮埠入夜》!)
		var w0 := w * lerpf(0.84, 1.04, v0)
		var w1 := w * lerpf(0.84, 1.04, v1)
		for ix in range(seg_x):
			var u0 := float(ix) / float(seg_x)
			var u1 := float(ix + 1) / float(seg_x)
			var x00 := (u0 - 0.5) * w0
			var x10 := (u1 - 0.5) * w0
			var x01 := (u0 - 0.5) * w1
			var x11 := (u1 - 0.5) * w1
			var z00 := b0 * (0.75 + 0.25 * sin(u0 * PI))
			var z10 := b0 * (0.75 + 0.25 * sin(u1 * PI))
			var z01 := b1 * (0.75 + 0.25 * sin(u0 * PI))
			var z11 := b1 * (0.75 + 0.25 * sin(u1 * PI))
			var p00 := Vector3(x00, y0, z00)
			var p10 := Vector3(x10, y0, z10)
			var p01 := Vector3(x01, y1, z01)
			var p11 := Vector3(x11, y1, z11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


func _build_tavern_life_v6() -> void:
	var tav := LayoutV4.find_building_by_role("wangchao_tavern_v6")
	if tav.is_empty():
		return
	var xf := LayoutV4.building_xf(tav)

	# 1) 望潮酒楼戏台《归舟》持桨演员与侧席吹笛伴奏
	var actor_p := (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.98, -7.8))).origin
	var arig := _spawn_articulated_person("TavernActor_Guizhou", actor_p, PI, Color("#344D65"), Color(0.12, 0.10, 0.10), false)
	var oar_m := _std_part(Color("#A87E52"), 0.84)
	_make_part(arig["arm_r"] as Node3D, "OarShaft", Vector3(0.06, 1.95, 0.06), Vector3(0.0, -0.55, 0.14), oar_m, 220.0)
	_make_part(arig["arm_r"] as Node3D, "OarBlade", Vector3(0.22, 0.56, 0.04), Vector3(0.0, -1.45, 0.14), oar_m, 220.0)
	_tavern_actor = {"rig": arig, "base_pos": actor_p}

	var flute_p := (xf * Transform3D(Basis.IDENTITY, Vector3(-6.8, 0.92, -7.8))).origin
	var frig := _spawn_articulated_person("TavernFlutist_1F", flute_p, -PI * 0.25, Color("#C8BBA3"), Color(0.12, 0.10, 0.10), false)
	var flute_m := _std_part(Color("#8F9E68"), 0.82)
	_make_part(frig["arm_r"] as Node3D, "BambooFlute", Vector3(0.68, 0.04, 0.04), Vector3(0.24, -0.32, 0.18), flute_m, 200.0)
	_tavern_flutist = {"rig": frig}

	# 3) 上菜伙计（绕 6 桌外侧通道行走，绝不横穿 6 席正前方观演视线！）
	var w_world: Array[Vector3] = [
		(xf * Transform3D(Basis.IDENTITY, Vector3(13.2, 0.20, 5.2))).origin,
		(xf * Transform3D(Basis.IDENTITY, Vector3(10.0, 0.20, 5.2))).origin,
		(xf * Transform3D(Basis.IDENTITY, Vector3(10.0, 0.20, 9.2))).origin,
		(xf * Transform3D(Basis.IDENTITY, Vector3(-10.0, 0.20, 9.2))).origin,
		(xf * Transform3D(Basis.IDENTITY, Vector3(-10.0, 0.20, 2.5))).origin,
		(xf * Transform3D(Basis.IDENTITY, Vector3(-10.0, 0.20, 9.2))).origin,
		(xf * Transform3D(Basis.IDENTITY, Vector3(10.0, 0.20, 9.2))).origin,
	]
	var wrig := _spawn_articulated_person("TavernWaiter_1F", w_world[0], 0.0, Color("#5A6870"), Color(0.13, 0.11, 0.10), false, Color(0.88, 0.84, 0.76, 1.0))
	_make_part(wrig["arm_r"] as Node3D, "WaiterTray", Vector3(0.46, 0.04, 0.34), Vector3(0.0, -0.40, 0.16), _std_part(Color("#7C5638"), 0.85), 180.0)
	_tavern_waiter = {"rig": wrig, "pts": w_world}

	# 4) 12 位坐席茶客（匹配 V7 6 桌 [1.6, 6.2] x [-6.8, 0.0, 6.8]）
	var guest_cols := [Color("#4A5C6A"), Color("#6E5844"), Color("#546252"), Color("#7B5548"), Color("#5D5868"), Color("#7A684C")]
	var gi := 0
	for rz in [1.6, 6.2]:
		for cx in [-6.8, 0.0, 6.8]:
			for side_o in [Vector3(-0.92, 0.05, 0.0), Vector3(0.92, 0.05, 0.0)]:
				var gp := (xf * Transform3D(Basis.IDENTITY, Vector3(cx, 0.18, rz) + side_o)).origin
				var grig := _spawn_articulated_person("TavernGuest_%02d" % gi, gp, 0.0, guest_cols[gi % guest_cols.size()], Color(0.14, 0.12, 0.11), false)
				(grig["root"] as Node3D).position.y -= 0.18
				_visitor_entries.append({"rig": grig, "phase": float(gi) * 0.8, "seated": true})
				gi += 1

	# 5) 2 Active Figures on the 2F South Waterfront Gallery (readable in View 1 & View 5; placed in West/Center bay leaving East bay clear for View 4!)
	_tavern_balcony_figs.clear()
	for bfi in range(2):
		var bx_loc := 0.2 if bfi == 0 else 2.8
		var bp := (xf * Transform3D(Basis.IDENTITY, Vector3(bx_loc, 6.02, -13.2))).origin
		var bcol := Color("#3E566E") if bfi == 0 else Color("#B67560")
		var brig := _spawn_articulated_person("TavernBalconyFig_%d" % bfi, bp, 0.0, bcol, Color(0.12, 0.10, 0.10), false)
		_tavern_balcony_figs.append({"rig": brig, "phase": float(bfi) * 1.6})


func _build_baixi_performance_v6() -> void:
	var bx := LayoutV4.get_baixi_square()
	if bx.is_empty():
		return
	var pa: Array = bx.get("performer_pos", [3.6, LayoutV4.DECK_Y_LOWER, 294.0])
	var pp := Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
	var ca: Array = bx.get("center", [3.0, LayoutV4.DECK_Y_LOWER, 294.0])
	var cc := Vector3(float(ca[0]), float(ca[1]), float(ca[2]))

	# 1 Performer with low-saturation robe + single vivid ochre-red sash (#AA4937)!
	var prig := _spawn_articulated_person("BaixiPerformer", pp, -PI * 0.5, Color("#6E685C"), Color(0.12, 0.10, 0.09), false)
	_make_part(prig["root"] as Node3D, "PerformerRedSash", Vector3(0.47, 0.16, 0.29), Vector3(0.0, 0.90, 0.0), _std_part(Color("#AA4937"), 0.82), 280.0)
	_baixi_performer = {"rig": prig, "origin": pp}

	# 3 Colored Juggling Balls: Vivid Vermilion, Bright Gamboge Gold, Crisp Azure (readable above 2.8m street eaves!)
	_baixi_balls.clear()
	var ball_cols := [Color("#D93824"), Color("#F0B820"), Color("#2A88C8")]
	for bi in range(3):
		var bmi := MeshInstance3D.new()
		bmi.name = "BaixiBall_%d" % bi
		var sm := SphereMesh.new()
		sm.radius = 0.28
		sm.height = 0.56
		sm.radial_segments = 10
		sm.rings = 6
		bmi.mesh = sm
		bmi.material_override = _std_part(ball_cols[bi], 0.78)
		bmi.position = pp + Vector3(-0.3, 2.4 + float(bi) * 0.8, float(bi - 1) * 0.5)
		bmi.visibility_range_end = 360.0
		add_child(bmi)
		_baixi_balls.append(bmi)

	# 10 Spectators in muted tones around 7m ring leaving 3.0m WSW gap (offset ~30 deg from performer front)
	var mut_cols := [Color("#4D5B66"), Color("#635B50"), Color("#565E52"), Color("#6A584E"), Color("#525560")]
	for si in range(10):
		var ang_deg := -110.0 + float(si) * 26.5
		var rad := deg_to_rad(ang_deg)
		var sp := cc + Vector3(cos(rad) * 4.35, 0.0, sin(rad) * 4.35)
		var look_y := atan2(pp.x - sp.x, pp.z - sp.z)
		var srig := _spawn_articulated_person("BaixiSpectator_%02d" % si, sp, look_y, mut_cols[si % mut_cols.size()], Color(0.14, 0.12, 0.11), si == 3)
		_visitor_entries.append({"rig": srig, "phase": float(si) * 0.7, "seated": true})


func _build_v6_atmospheric_figures() -> void:
	var yl := LayoutV4.DECK_Y_LOWER
	var y_low := 0.35
	# 1) Two Seated Onlookers on Lower Waterfront Viewing Terrace (echoing 《潮埠入夜》 foreground!)
	var f1 := _spawn_articulated_person("OppPierViewer_A", Vector3(11.8, y_low - 0.14, 384.6), PI * 0.92, Color("#3B4552"), Color(0.12, 0.10, 0.10), false)
	var f2 := _spawn_articulated_person("OppPierViewer_B", Vector3(13.8, y_low - 0.22, 384.4), PI * 0.96, Color("#323842"), Color(0.12, 0.10, 0.10), true)
	_visitor_entries.append({"rig": f1, "phase": 0.4, "seated": true})
	_visitor_entries.append({"rig": f2, "phase": 1.7, "seated": true})

	# 2) Lantern-Holding Pedestrian beneath Sail Pair 1 (View 3 scale & story cue!)
	var lp_fig := _spawn_articulated_person("SailCorridorLanternWalker", Vector3(23.2, yl, 353.8), PI * 0.5, Color("#4C5A68"), Color(0.12, 0.10, 0.10), false)
	BazaarAssetKit.spawn_mesh(lp_fig["arm_r"] as Node3D, "prop_lantern_round", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.65), Vector3(0.0, -0.45, 0.16)), 480.0, false, "CorridorWalkerLantern")
	_visitor_entries.append({"rig": lp_fig, "phase": 2.2, "seated": true})


func spawn_lotus_lantern(at_pos: Vector3) -> void:
	_lotus_positions.append(Vector3(at_pos.x, -2.34, at_pos.z))
	_rebuild_lotus_mm()


func trigger_festival_celebration(sec: float = 18.0) -> void:
	_festival_boost_sec = maxf(_festival_boost_sec, sec)
	if not _moon_troupe.is_empty():
		_moon_troupe["fire_sec"] = maxf(float(_moon_troupe.get("fire_sec", 0.0)), sec)
	sync_night(_night_f, _sunset_f)


func trigger_moon_fireworks(dur: float = 14.0) -> void:
	if not _moon_troupe.is_empty():
		_moon_troupe["fire_sec"] = maxf(float(_moon_troupe.get("fire_sec", 0.0)), dur)


func get_mobile_peddlers() -> Array[Dictionary]:
	return _mobile_peddlers


func get_festival_status() -> Dictionary:
	var parade_pos: Array[Vector3] = []
	for pe in _parade_entries:
		parade_pos.append(pe.get("pos", Vector3.ZERO))
	var anim_vendor_counts := {"steamer": 0, "sugar": 0, "yuanxiao": 0, "lantern": 0}
	for ve in _vendor_entries:
		var k := str(ve["kind"])
		if anim_vendor_counts.has(k):
			anim_vendor_counts[k] = int(anim_vendor_counts[k]) + 1
	return {
		"parade_count": _parade_entries.size(),
		"parade_positions": parade_pos,
		"parade_s": _parade_s,
		"festival_boost_active": _festival_boost_sec > 0.0,
		"vendor_count": _vendor_entries.size(),
		"animated_vendor_counts": anim_vendor_counts,
		"visitor_count": _visitor_entries.size(),
		"lights_count": _festival_lights.size(),
		"lights_placed": _festival_lights.size() + _parade_lights.size(),
		"active_lights": _active_lights_count,
		"max_lights_per_bucket": _max_lights_per_bucket,
		"steamer_motes": _steamer_motes.size(),
		"moon_troupe_count": (_moon_troupe.get("actors", []) as Array).size(),
		"mobile_peddler_count": _mobile_peddlers.size(),
	}
