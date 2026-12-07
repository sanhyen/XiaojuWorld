extends Node3D
## 河海双栖观光游船系统（任务 C）：
## - 在西/东两条主河最高源头、中游汇流谷地及三大海岛修筑 7 座木石码头并投放常驻观光游舟；
## - 乘舟可从陆地最高端（~96m 云溪源头 / ~70m 青岚源头）按 E 出发，沿河道顺流穿桥入海；
## - 驶出河口后无缝切为星海自由航行模式，可畅游云岫仙山、星夜萤火森屿与星海珊瑚岛；
## - 随时按 F 就近停泊于河岸石阶、海岛码头或平缓海岸安全上岸。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const CoralTerrain = preload("res://scripts/renewal/coral_island_terrain.gd")

const SEA_Y := -2.4
const BOARD_DIST := 11.0
const DOCK_SUMMON_DIST := 25.0
const WORLD_MIN := Vector2(-945.0, -700.0)
const WORLD_MAX := Vector2(736.0, 850.0)
const CORAL_DOCK_TIP := Vector2(196.0, 398.0)

const DOCK_SPECS := [
	{"id": "west_source", "name": "云溪最高源头码头", "kind": "river", "xz": Vector2(16.0, -618.0), "tag": "西河之巅 96m"},
	{"id": "west_cherry", "name": "樱溪谷中转码头", "kind": "river", "xz": Vector2(-504.0, -402.0), "tag": "樱溪上段 51m"},
	{"id": "east_source", "name": "青岚最高源头码头", "kind": "river", "xz": Vector2(301.0, -392.0), "tag": "东河之巅 70m"},
	{"id": "central_garden", "name": "花间溪谷码头", "kind": "river", "xz": Vector2(-184.0, -196.0), "tag": "中游汇流"},
	{"id": "island_fairy", "name": "云岫仙山海湾码头", "kind": "island", "xz": Vector2(-644.0, 326.0), "land_xz": Vector2(-662.0, 322.0), "tag": "云岫仙山"},
	{"id": "island_forest", "name": "星夜萤火森屿码头", "kind": "island", "xz": Vector2(-60.0, 442.0), "land_xz": Vector2(-60.0, 464.0), "tag": "萤火森屿"},
	{"id": "island_coral", "name": "星海珊瑚岛码头", "kind": "island", "xz": CORAL_DOCK_TIP, "land_xz": Vector2(CoralTerrain.DOCK_LANDING.x, CoralTerrain.DOCK_LANDING.z), "land_y": CoralTerrain.DOCK_LANDING.y, "tag": "珊瑚岛"},
	{"id": "haien_south_bay", "name": "海恩院南湾水门游船码头", "kind": "island", "xz": Vector2(525.0, 668.0), "land_xz": Vector2(525.0, 656.0), "land_y": -1.82, "tag": "海恩院"},
	{"id": "bazaar_north_gate", "name": "沧溟西海埠游船码头", "kind": "island", "xz": Vector2(-46.0, 392.0), "land_xz": Vector2(-46.0, 382.0), "land_y": 1.85, "tag": "古坊市"},
	{"id": "bazaar_south_port", "name": "沧溟南港市舶司码头", "kind": "island", "xz": Vector2(58.0, 410.0), "land_xz": Vector2(58.0, 400.0), "land_y": 1.85, "tag": "市舶司"},
	{"id": "bazaar_west_port", "name": "沧溟西湾百味食港码头", "kind": "island", "xz": Vector2(-195.0, 352.0), "land_xz": Vector2(-195.0, 338.0), "land_y": 1.85, "tag": "百味食坊"},
	{"id": "bazaar_moon_theater", "name": "月照水上大戏苑观演码头", "kind": "island", "xz": Vector2(-150.0, 482.0), "land_xz": Vector2(-150.0, 468.0), "land_y": 1.85, "tag": "月照戏苑"},
]

const ISLAND_TARGETS := [
	{"name": "云岫仙山", "pos": Vector3(-770.0, 0.0, 300.0)},
	{"name": "萤火森屿", "pos": Vector3(-60.0, 0.0, 490.0)},
	{"name": "珊瑚岛码头", "pos": Vector3(CORAL_DOCK_TIP.x, SEA_Y, CORAL_DOCK_TIP.y)},
	{"name": "海恩院南湾水门", "pos": Vector3(525.0, SEA_Y, 668.0)},
	{"name": "沧溟元宵古坊市", "pos": Vector3(14.0, SEA_Y, 412.0)},
	{"name": "沧溟百味食港", "pos": Vector3(-195.0, SEA_Y, 354.0)},
	{"name": "月照水上大戏苑", "pos": Vector3(-150.0, SEA_Y, 486.0)},
]

var layer: Node
var player: CharacterBody3D
var active: bool = false
var freeze_motion: bool = false
var in_river: bool = false
var current_dock_id: String = ""

var docks: Array[Dictionary] = []
var boats: Array[Dictionary] = []
var active_boat: Dictionary = {}

var _mats: Dictionary = {}
var _dock_body: StaticBody3D
var _cruise_cam: Camera3D
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.18
var _cam_dist: float = 9.5
var _first_person: bool = false
var _bow_standing: bool = false
var _dragging_look: bool = false
var _recentering: bool = false
var _saved_figure_visible: bool = true
var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _open_water_confirm_until: int = 0
var _river_anchored: bool = false
var _landing_capsule: CapsuleShape3D

var _speed: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0
var _phase: float = 0.0
var _was_in_river: bool = false
var _sea_transition_notified: bool = false
var _board_cooldown: float = 0.0

var _hud_layer: CanvasLayer
var _hud_panel: PanelContainer
var _hud_label: Label
var _toast_text: String = ""
var _toast_timer: float = 0.0


func setup(owner_layer: Node) -> void:
	layer = owner_layer
	player = owner_layer.player as CharacterBody3D
	_init_mats()
	_dock_body = StaticBody3D.new()
	_dock_body.name = "RiverCruiseDockColliders"
	_dock_body.collision_layer = 1
	_dock_body.collision_mask = 0
	add_child(_dock_body)
	_build_docks_and_boats()
	_build_hud()
	print("RIVER_SEA_CRUISE ready docks=%d boats=%d" % [docks.size(), boats.size()])


func _init_mats() -> void:
	for pair in [
		["wood", Color("#7d583d"), 0.78],
		["dark_wood", Color("#4e3626"), 0.84],
		["stone", Color("#8d9298"), 0.88],
		["cloth", Color("#f2ead7"), 0.90],
		["teal", Color("#3b8a84"), 0.66],
		["gold", Color("#e5be62"), 0.36],
	]:
		var m := StandardMaterial3D.new()
		m.albedo_color = pair[1]
		m.roughness = float(pair[2])
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[pair[0]] = m
	var lantern := StandardMaterial3D.new()
	lantern.albedo_color = Color("#fff2bd")
	lantern.emission_enabled = true
	lantern.emission = Color("#ffcf6b")
	lantern.emission_energy_multiplier = 1.5
	lantern.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["lantern"] = lantern


func _height_at(x: float, z: float) -> float:
	if layer != null and layer.world != null and layer.world.has_method("height_at"):
		var coral := layer.get("coral_landscape") as Node3D
		if is_instance_valid(coral) and coral.has_method("terrain_height_at"):
			return float(coral.call("terrain_height_at", x, z))
		return float(layer.world.call("height_at", x, z))
	return 0.0


func _river_profile(xz: Vector2, bank: bool = false) -> Dictionary:
	if layer != null and layer.get("rivers") != null:
		return layer.rivers.profile(xz, bank)
	return {}


func _build_docks_and_boats() -> void:
	var mb := MeshLib.new()
	for spec in DOCK_SPECS:
		var did := str(spec["id"])
		var dname := str(spec["name"])
		var kind := str(spec["kind"])
		var xz: Vector2 = spec["xz"] as Vector2
		if kind == "river":
			var prof := _river_profile(xz, false)
			if prof.is_empty():
				continue
			var wy := float(prof["water"])
			var flow2: Vector2 = (prof["flow"] as Vector2).normalized()
			var rhalf := float(prof.get("half", 6.5))
			var perp := Vector2(-flow2.y, flow2.x)
			# Pick the gentler dry bank side
			var best_side := 1.0
			var best_score := 1e9
			var best_land_xz := xz + perp * (rhalf + 3.5)
			var best_land_y := wy + 0.5
			for sv in [1.0, -1.0]:
				var p_vec := perp * float(sv)
				var lxz := xz + p_vec * (rhalf + 3.5)
				if not _river_profile(lxz, false).is_empty():
					continue
				var ly := _height_at(lxz.x, lxz.y)
				var diff := ly - wy
				if diff >= -0.25 and diff <= 4.5 and absf(diff - 0.6) < best_score:
					best_score = absf(diff - 0.6)
					best_side = float(sv)
					best_land_xz = lxz
					best_land_y = ly
			var bank_dir2 := perp * best_side
			var pier_tip_xz := xz + bank_dir2 * maxf(2.4, rhalf * 0.45)
			var pier_edge_xz := xz + bank_dir2 * (rhalf + 0.4)
			var pier_y := wy + 0.36
			_emit_pier(mb, pier_tip_xz, pier_edge_xz, best_land_xz, pier_y, maxf(wy + 0.20, best_land_y + 0.05), wy - 3.2)
			var land_pos := Vector3(best_land_xz.x, maxf(wy + 0.25, best_land_y + 0.12), best_land_xz.y)
			var boat_xz := xz + bank_dir2 * maxf(1.2, rhalf * 0.15)
			var boat_pos := Vector3(boat_xz.x, wy + 0.05, boat_xz.y)
			var boat_yaw := atan2(-flow2.x, -flow2.y)
			_add_dock_label(Vector3(pier_tip_xz.x, pier_y + 2.3, pier_tip_xz.y), "%s\n[E 乘舟顺流入海]" % dname)
			docks.append({
				"id": did, "name": dname, "kind": kind,
				"pier_tip": Vector3(pier_tip_xz.x, pier_y, pier_tip_xz.y),
				"landing": land_pos,
				"spawn_pos": boat_pos, "spawn_yaw": boat_yaw,
			})
			_spawn_boat(did, boat_pos, boat_yaw)
		else:
			var lxz: Vector2 = spec["land_xz"] as Vector2
			var ly := maxf(SEA_Y + 0.55, _height_at(lxz.x, lxz.y))
			var is_coral := did == "island_coral"
			var land_y := float(spec.get("land_y", ly + 0.05))
			var dir_to_sea := (xz - lxz).normalized()
			var pier_edge := lxz + dir_to_sea * (lxz.distance_to(xz) * (0.56 if is_coral else 0.45))
			var pier_y := SEA_Y + 0.58
			var pier_tip := Vector3(xz.x, pier_y, xz.y)
			var pier_turn := Vector3(pier_edge.x, pier_y, pier_edge.y)
			var pier_land := Vector3(lxz.x, land_y, lxz.y)
			_emit_pier(mb, xz, pier_edge, lxz, pier_y, land_y, SEA_Y - 2.6, is_coral)
			var land_pos := pier_land if is_coral else pier_land + Vector3.UP * 0.10
			var boat_xz := xz + dir_to_sea * 3.8
			var boat_pos := Vector3(boat_xz.x, SEA_Y + 0.06, boat_xz.y)
			var boat_yaw := atan2(-dir_to_sea.x, -dir_to_sea.y)
			_add_dock_label(Vector3(xz.x, pier_y + 2.3, xz.y), "%s\n[E 登舟航行]" % dname)
			docks.append({
				"id": did, "name": dname, "kind": kind,
				"pier_tip": pier_tip,
				"landing": land_pos,
				"walk_points": PackedVector3Array([pier_tip, pier_turn, pier_land]),
				"spawn_pos": boat_pos, "spawn_yaw": boat_yaw,
			})
			_spawn_boat(did, boat_pos, boat_yaw)

	var dock_mesh := mb.build(_mats)
	if dock_mesh != null and dock_mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "RiverCruiseDocksMesh"
		mi.mesh = dock_mesh
		mi.visibility_range_end = 900.0
		add_child(mi)


func _emit_pier(mb: MeshLib, tip2: Vector2, mid2: Vector2, land2: Vector2,
		pier_y: float, land_y: float, piling_bot: float, coral: bool = false) -> void:
	var seg_a := Vector3(tip2.x, pier_y, tip2.y)
	var seg_b := Vector3(mid2.x, pier_y, mid2.y)
	var seg_c := Vector3(land2.x, land_y, land2.y)
	_pier_span(mb, seg_a, seg_b, 3.0, piling_bot, coral)
	_pier_span(mb, seg_b, seg_c, 3.0, piling_bot, coral)
	# Tip lantern post
	var dir := (seg_a - seg_b)
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	else:
		dir = dir.normalized()
	var side := Vector3(dir.z, 0.0, -dir.x)
	var lpos := seg_a + side * 1.25
	mb.begin("dark_wood")
	mb.box(Transform3D(Basis.IDENTITY, lpos + Vector3(0.0, 0.95, 0.0)), Vector3(0.22, 1.9, 0.22))
	mb.begin("lantern")
	mb.box(Transform3D(Basis.IDENTITY, lpos + Vector3(0.0, 2.02, 0.0)), Vector3(0.32, 0.32, 0.32))


func _pier_span(mb: MeshLib, p0: Vector3, p1: Vector3, width: float,
		piling_bot: float, coral: bool = false) -> void:
	var delta := p1 - p0
	var flat := Vector2(delta.x, delta.z).length()
	var total := delta.length()
	if total < 0.2:
		return
	var f := Vector3(delta.x, 0.0, delta.z).normalized()
	var right := Vector3.UP.cross(f).normalized()
	var pitch := atan2(delta.y, maxf(0.01, flat))
	var b := Basis(right, Vector3.UP, f) * Basis(Vector3.RIGHT, -pitch)
	var mid := (p0 + p1) * 0.5 - b.y * 0.16
	var xf := Transform3D(b, mid)
	mb.begin("wood")
	mb.box(xf, Vector3(width, 0.32, total + 0.15))
	var sh := BoxShape3D.new()
	sh.size = Vector3(width, 0.34, total + 0.20)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	_dock_body.add_child(cs)
	# The new pier's stone shoes extend below the measured seabed.
	var support_steps := maxi(1, ceili(flat / 4.0)) if coral else 1
	for i in range(support_steps + 1):
		var pt := p0.lerp(p1, float(i) / support_steps)
		for sgn in [-1.0, 1.0]:
			var pp: Vector3 = pt + right * ((width * 0.44) * float(sgn))
			var base := minf(pt.y - 0.3, _height_at(pp.x, pp.z) - 0.28) if coral else piling_bot
			var ph := maxf(0.32 if coral else 1.2, pt.y - base)
			mb.begin("dark_wood")
			mb.box(Transform3D(Basis.IDENTITY, pp - Vector3.UP * ph * 0.5), Vector3(0.26, ph, 0.26))
			if coral:
				mb.begin("stone")
				mb.box(Transform3D(Basis.IDENTITY, pp - Vector3.UP * (ph - 0.36)), Vector3(0.6, 0.72, 0.6))

	if coral:
		_pier_guardrails(mb, p0, p1, width, b, support_steps)


func _pier_guardrails(mb: MeshLib, p0: Vector3, p1: Vector3, width: float, basis: Basis, post_steps: int) -> void:
	var rail_span := p0.distance_to(p1)
	for side: float in [-1.0, 1.0]:
		var offset := basis.x * ((width * 0.5 - 0.10) * side)
		var first := p0 + offset
		var last := p1 + offset
		for rail_y: float in [0.42, 1.02]:
			mb.begin("dark_wood")
			mb.beam(first + Vector3.UP * rail_y, last + Vector3.UP * rail_y, 0.12)
		for i in range(post_steps + 1):
			var pos := first.lerp(last, float(i) / post_steps)
			mb.box(Transform3D(Basis.IDENTITY, pos + Vector3.UP * 0.51), Vector3(0.16, 1.08, 0.16))
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.17, 1.06, rail_span)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.transform = Transform3D(basis, (first + last) * 0.5 + Vector3.UP * 0.53)
		_dock_body.add_child(collider)


func _add_dock_label(pos: Vector3, txt: String) -> void:
	var l := Label3D.new()
	l.text = txt
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 38
	l.pixel_size = 0.0065
	l.modulate = Color("#fff4d8")
	l.outline_size = 7
	l.outline_modulate = Color(0.08, 0.10, 0.16)
	l.visibility_range_end = 75.0
	add_child(l)


var _shared_boat_mesh: ArrayMesh = null


func _get_shared_boat_mesh() -> ArrayMesh:
	if _shared_boat_mesh != null:
		return _shared_boat_mesh
	# Compact height <= 1.38m above waterline so ALL bridges (even 2.04m soffits) clear safely!
	var mb := MeshLib.new()
	mb.begin("wood")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.10, 0.0)), Vector3(1.66, 0.22, 3.9))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.22, -2.18)), Vector3(1.05, 0.26, 0.95))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.22, 2.05)), Vector3(1.30, 0.24, 0.65))
	mb.begin("dark_wood")
	for sx in [-0.82, 0.82]:
		mb.box(Transform3D(Basis.IDENTITY, Vector3(sx, 0.34, 0.0)), Vector3(0.14, 0.42, 3.85))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.34, -2.55)), Vector3(0.55, 0.36, 0.38))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.36, 2.28)), Vector3(1.32, 0.36, 0.14))
	# Cushioned benches
	mb.begin("cloth")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.30, 0.28)), Vector3(1.22, 0.14, 0.68))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.30, -0.78)), Vector3(1.16, 0.14, 0.56))
	# Brass trim & low bow lantern (<= 0.75m above water)
	mb.begin("gold")
	mb.beam(Vector3(-0.82, 0.56, -1.9), Vector3(-0.82, 0.56, 1.9), 0.06)
	mb.beam(Vector3(0.82, 0.56, -1.9), Vector3(0.82, 0.56, 1.9), 0.06)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.56, -2.58)), Vector3(0.14, 0.36, 0.14))
	mb.begin("lantern")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.78, -2.58)), Vector3(0.22, 0.22, 0.22))
	mb.begin("teal")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-0.92, 0.28, -0.2)), Vector3(0.14, 0.06, 1.4))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.92, 0.28, -0.2)), Vector3(0.14, 0.06, 1.4))
	_shared_boat_mesh = mb.build(_mats)
	return _shared_boat_mesh


func _spawn_boat(dock_id: String, pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.name = "CruiseBoat_" + dock_id
	root.position = pos
	root.rotation = Vector3(0.0, yaw, 0.0)
	add_child(root)

	var mi := MeshInstance3D.new()
	mi.mesh = _get_shared_boat_mesh()
	mi.visibility_range_end = 520.0
	root.add_child(mi)

	var cargo_node := _build_boat_cargo_visual()
	root.add_child(cargo_node)

	boats.append({
		"id": dock_id,
		"node": root,
		"dock_pos": pos,
		"dock_yaw": yaw,
		"cargo_node": cargo_node,
	})


func _build_boat_cargo_visual() -> Node3D:
	var holder := Node3D.new()
	holder.name = "CargoVisualRoot"
	holder.position = Vector3(0.0, 0.24, -1.78)
	holder.visible = false
	var mb := MeshLib.new()
	mb.begin("wood")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-0.22, 0.16, 0.0)), Vector3(0.42, 0.32, 0.42))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.22, 0.14, 0.04)), Vector3(0.36, 0.28, 0.36))
	mb.begin("gold")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-0.22, 0.33, 0.0)), Vector3(0.44, 0.04, 0.44))
	mb.begin("teal")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.22, 0.32, 0.04)), Vector3(0.26, 0.12, 0.26))
	mb.begin("lantern")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-0.22, 0.44, 0.0)), Vector3(0.20, 0.20, 0.20))
	var mi := MeshInstance3D.new()
	mi.name = "CargoCrateMesh"
	mi.mesh = mb.build(_mats)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 420.0
	holder.add_child(mi)
	return holder


func set_cargo_visual(cargo_kind: String) -> void:
	var show_cargo := not cargo_kind.strip_edges().is_empty()
	for b in boats:
		var cn: Variant = b.get("cargo_node")
		if cn is Node3D and is_instance_valid(cn):
			(cn as Node3D).visible = show_cargo


func get_active_boat_pos() -> Vector3:
	if active and not active_boat.is_empty():
		var node := active_boat.get("node") as Node3D
		if is_instance_valid(node):
			return node.global_position
	return Vector3.INF


func _build_hud() -> void:
	const UiTheme := preload("res://scripts/renewal/ui_theme.gd")
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "RiverCruiseHUD"
	_hud_layer.layer = 19
	add_child(_hud_layer)
	_hud_panel = PanelContainer.new()
	_hud_panel.visible = false
	UiTheme.style_panel(_hud_panel, "hud_pill")
	_hud_label = Label.new()
	_hud_label.add_theme_color_override("font_color", UiTheme.COL_CREAM)
	_hud_label.add_theme_font_size_override("font_size", 15)
	_hud_panel.add_child(_hud_label)
	_hud_layer.add_child(_hud_panel)


func _is_blocked_for_board() -> bool:
	if player == null or layer == null:
		return true
	if active:
		return false
	if bool(player.get("seated")) or bool(player.get("program_driven")):
		return true
	if bool(player.get_meta("sky_transport_active", false)) or bool(player.get_meta("tower_elevator_active", false)) or bool(player.get_meta("castle_elevator_active", false)):
		return true
	if layer.travel_play != null and (layer.travel_play.in_flight or layer.travel_play.native_transport_active()):
		return true
	if layer.map_marker != null and layer.map_marker.travelling:
		return true
	var boat: Node = player.get("boat_controller")
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty():
		return true
	return false


func _is_ui_overlay_open() -> bool:
	if layer == null:
		return false
	var main_node: Node = layer.get("main") as Node
	if is_instance_valid(main_node):
		for prop in ["menu", "modal"]:
			var ctrl: Variant = main_node.get(prop)
			if ctrl is CanvasItem and (ctrl as CanvasItem).is_visible_in_tree():
				return true
	var hp: Variant = layer.get("haien_park")
	if is_instance_valid(hp) and hp.get("palace") != null:
		var pal: Variant = hp.get("palace")
		if pal.has_method("is_modal_open") and bool(pal.call("is_modal_open")):
			return true
	for pair in [["world_map_ui", "is_open"], ["gameplay_guide_ui", "is_open"], ["story_ui", "is_blocking_input"], ["photo_camera", "is_viewfinder_active"]]:
		var mod: Variant = layer.get(pair[0])
		if is_instance_valid(mod) and mod.has_method(pair[1]) and bool(mod.call(pair[1])):
			return true
	return false


func _nearest_dock_or_boat() -> Dictionary:
	if player == null:
		return {}
	var p := player.global_position
	var best_b: Dictionary = {}
	var best_d := BOARD_DIST
	for b in boats:
		var node := b["node"] as Node3D
		if not is_instance_valid(node):
			continue
		var d := p.distance_to(node.global_position)
		if d < best_d:
			best_d = d
			best_b = b
	if not best_b.is_empty():
		return {"boat": best_b, "from_dock": false}
	for dk in docks:
		var dp: Vector3 = dk["pier_tip"] as Vector3
		var dl: Vector3 = dk.get("landing", dp) as Vector3
		if p.distance_to(dp) < BOARD_DIST or p.distance_to(dl) < BOARD_DIST:
			var did := str(dk["id"])
			for b in boats:
				if str(b["id"]) == did:
					return {"boat": b, "from_dock": true}
	return {}


func board_dock(dock_id: String) -> bool:
	if active:
		return true
	for b in boats:
		if str(b["id"]) == dock_id:
			var dk := _dock_by_id(dock_id)
			if not dk.is_empty():
				var node := b["node"] as Node3D
				node.global_position = dk["spawn_pos"] as Vector3
				node.rotation = Vector3(0.0, float(dk["spawn_yaw"]), 0.0)
			_enter_boat(b, false)
			return true
	return false


func _dock_by_id(dock_id: String) -> Dictionary:
	for dk in docks:
		if str(dk["id"]) == dock_id:
			return dk
	return {}


func _enter_boat(boat_rec: Dictionary, summon_if_far: bool = false) -> void:
	if player == null or boat_rec.is_empty():
		return
	var node := boat_rec["node"] as Node3D
	if not is_instance_valid(node):
		return
	if summon_if_far:
		var dk := _dock_by_id(str(boat_rec["id"]))
		if not dk.is_empty():
			var sp := dk["spawn_pos"] as Vector3
			if node.global_position.distance_to(sp) > DOCK_SUMMON_DIST:
				node.global_position = sp
				node.rotation = Vector3(0.0, float(dk["spawn_yaw"]), 0.0)
	active = true
	active_boat = boat_rec
	current_dock_id = str(boat_rec["id"])
	_yaw = node.rotation.y
	_pitch = 0.0
	_speed = 0.0
	_bow_standing = false
	_river_anchored = false
	_open_water_confirm_until = 0
	_sea_transition_notified = false
	var prof := _river_profile(Vector2(node.global_position.x, node.global_position.z), false)
	_was_in_river = not prof.is_empty()
	in_river = _was_in_river

	player.set_meta("river_cruise_active", true)
	player.set("program_driven", true)
	player.set("automated_motion", false)
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	_apply_boat_pose()
	_sync_player_seat(node)
	_build_cruise_camera()
	_toast("已登舟启程 · W/S 加减速，A/D 转向，Space 刹停，X 切坐/站姿，E / F 就近靠岸/下船（船留原地）", 4.5)


func _apply_boat_pose() -> void:
	if player == null:
		return
	var node := active_boat.get("node") as Node3D
	if _bow_standing:
		if player.has_method("stand_up"):
			player.call("stand_up")
	else:
		var seat := node.global_transform * Vector3(0.0, 0.12, 0.28) if is_instance_valid(node) else player.global_position
		if player.has_method("sit_at"):
			player.call("sit_at", seat, node.rotation.y if is_instance_valid(node) else _yaw)
		if player.has_method("apply_seated_pose"):
			player.call("apply_seated_pose")


func _sync_player_seat(boat_node: Node3D) -> void:
	if player == null or boat_node == null:
		return
	if player.is_physics_processing():
		player.set_physics_process(false)
	var local_off := Vector3(0.0, 0.24, -1.35) if _bow_standing else Vector3(0.0, 0.12, 0.28)
	var seat := boat_node.global_transform * local_off
	player.global_position = seat
	player.global_rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO
	var fig: Variant = player.get("figure")
	if fig is Node3D:
		var fn := fig as Node3D
		fn.global_basis = boat_node.global_transform.basis
		fn.position = fn.basis * Vector3(0.0, 0.0 if _bow_standing else -0.12, 0.0)


func disembark(allow_water_drop: bool = false) -> Vector3:
	if not active or player == null:
		return Vector3.INF
	var node := active_boat.get("node") as Node3D
	var boat_pos := node.global_position if is_instance_valid(node) else player.global_position
	var boat_basis := node.global_transform.basis if is_instance_valid(node) else Basis(Vector3.UP, _yaw)
	var dry := _find_nearest_dry_landing(boat_pos)
	var landing := Vector3.INF
	var in_water_drop := false
	if dry["pos"] != Vector3.INF:
		landing = dry["pos"] as Vector3
	elif allow_water_drop:
		var side := boat_basis.x.normalized()
		landing = Vector3(boat_pos.x + side.x * 2.4, SEA_Y - 0.12, boat_pos.z + side.z * 2.4)
		in_water_drop = true
	else:
		var cdk := _dock_by_id(current_dock_id)
		landing = ((cdk["landing"] as Vector3) + Vector3.UP * 0.15) if not cdk.is_empty() else Vector3(289.0, 6.2, 248.0)

	# 离开后小舟保持停泊在当前位置（与大世界船只一致），仅归零速度并摆平俯仰
	if is_instance_valid(node):
		node.rotation = Vector3(0.0, _yaw, 0.0)
	_speed = 0.0
	_river_anchored = false
	_open_water_confirm_until = 0

	active = false
	in_river = false
	_bow_standing = false
	_board_cooldown = 0.6
	_drop_cruise_camera()
	player.remove_meta("river_cruise_active")
	player.set_meta("river_cruise_disembark_until_ms", Time.get_ticks_msec() + 350)
	player.set("program_driven", false)
	player.set("enabled", true)
	var fig: Variant = player.get("figure")
	if fig is Node3D:
		var fn := fig as Node3D
		fn.basis = Basis.IDENTITY
		fn.position = Vector3.ZERO
	if player.has_method("stand_up"):
		player.call("stand_up")
	player.set_physics_process(true)
	if landing != Vector3.INF:
		player.global_position = landing
	player.velocity = Vector3.ZERO
	if player.has_method("reset_jump_state"):
		player.call("reset_jump_state")
	if not in_water_drop and layer != null and layer.get("safety") != null and landing != Vector3.INF:
		layer.safety.on_post_travel(landing)
	active_boat = {}
	if in_water_drop:
		_toast("已离船下水（游舟停泊在旁，游近按 E/F 可再登船）", 4.0)
	else:
		_toast("已就近靠岸停泊（游舟留在当前水面，靠近按 E/F 可再次登船）", 4.0)
	return landing


func _try_interactive_disembark() -> void:
	if not active or player == null:
		return
	var node := active_boat.get("node") as Node3D
	var boat_pos := node.global_position if is_instance_valid(node) else player.global_position
	var dry := _find_nearest_dry_landing(boat_pos)
	if dry["pos"] != Vector3.INF:
		disembark(false)
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms <= _open_water_confirm_until:
		disembark(true)
		return
	_speed = 0.0
	_river_anchored = true
	_open_water_confirm_until = now_ms + 3200
	var dir_hint := _nearest_land_bearing(boat_pos)
	_toast("⚓ 深水区已原地抛锚停船（最近陆地：%s）· 3 秒内再按 [E/F] 下水游泳，或继续航行靠岸" % dir_hint, 3.6)


func _nearest_land_bearing(origin: Vector3) -> String:
	var best_name := "大陆主岸"
	var best_pos := Vector3(289.0, 0.0, 248.0)
	var best_d := Vector2(origin.x - best_pos.x, origin.z - best_pos.z).length()
	for isl in ISLAND_TARGETS:
		var ip := isl["pos"] as Vector3
		var d := Vector2(origin.x - ip.x, origin.z - ip.z).length()
		if d < best_d:
			best_d = d
			best_pos = ip
			best_name = str(isl["name"])
	for dk in docks:
		var lp := dk["landing"] as Vector3
		var d := Vector2(origin.x - lp.x, origin.z - lp.z).length()
		if d < best_d:
			best_d = d
			best_pos = lp
			best_name = str(dk["name"])
	var v := Vector2(best_pos.x - origin.x, best_pos.z - origin.z)
	var card := "正前"
	if v.length_squared() > 0.1:
		var ns := "北" if v.y < -0.25 else ("南" if v.y > 0.25 else "")
		var ew := "西" if v.x < -0.25 else ("东" if v.x > 0.25 else "")
		card = (ew + ns) if not (ew + ns).is_empty() else "附近"
	return "%s方向 · %s %.0fm" % [card, best_name, best_d]


func _find_landing(origin: Vector3) -> Vector3:
	var dry := _find_nearest_dry_landing(origin)
	if dry["pos"] != Vector3.INF:
		return dry["pos"] as Vector3
	var cdk := _dock_by_id(current_dock_id)
	if not cdk.is_empty():
		return (cdk["landing"] as Vector3) + Vector3.UP * 0.15
	return Vector3(289.0, 6.2, 248.0)


func _find_nearest_dry_landing(origin: Vector3) -> Dictionary:
	var best := Vector3.INF
	var best_d := 34.0
	var fallback := Vector3.INF
	var fallback_d := 34.0

	# 1. Nearby waterfront stairs
	var bnp: Variant = layer.get("bridges_and_paths") if layer != null else null
	if bnp != null:
		var landings: Variant = bnp.get("stair_landings")
		if landings is Array:
			for lv in (landings as Array):
				if lv is Vector3:
					var lp := lv as Vector3
					var d := origin.distance_to(lp)
					if d < best_d:
						best_d = d
						best = lp + Vector3.UP * 0.10

	# 2. Nearby docks (landing / pier_tip)
	for dk in docks:
		var lp: Vector3 = dk["landing"] as Vector3
		var d := origin.distance_to(lp)
		if dk["id"] == "island_coral":
			var tip: Vector3 = dk["pier_tip"]
			var d_tip := Vector2(origin.x - tip.x, origin.z - tip.z).length()
			if d_tip <= 11.0:
				d = minf(d, d_tip + 1.5)
		if d < best_d:
			best_d = d
			best = lp + Vector3.UP * 0.12

	# 3. River shore if in river
	if layer != null and layer.get("rivers") != null and not _river_profile(Vector2(origin.x, origin.z), false).is_empty():
		var rs: Vector3 = layer.rivers.river_shore(player)
		if rs != Vector3.INF:
			var d := origin.distance_to(rs)
			if d < best_d:
				best_d = d
				best = rs

	# 4. 360° radial dry ground / reclaimed seawall / island landing raycast around current boat
	var space := player.get_world_3d().direct_space_state
	for rad: float in [2.5, 4.5, 7.0, 10.0, 13.5, 17.5, 22.0, 27.0, 32.0]:
		for ai in range(24):
			var ang := TAU * float(ai) / 24.0
			var xz := Vector2(origin.x + cos(ang) * rad, origin.z + sin(ang) * rad)
			if not _river_profile(xz, false).is_empty():
				continue
			for top_off: float in [4.8, 11.5]:
				var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, origin.y + top_off, xz.y), Vector3(xz.x, origin.y - 6.0, xz.y), 1, [player.get_rid()])
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					continue
				var hp: Vector3 = hit["position"] as Vector3
				var hn: Vector3 = hit["normal"] as Vector3
				if hn.y < 0.62 or hp.y < SEA_Y + 0.18 or hp.y > origin.y + 8.5:
					continue
				var hdist := Vector2(origin.x - hp.x, origin.z - hp.z).length()
				if layer.safety == null or layer.safety._valid_safe(hp):
					if hdist < best_d:
						best_d = hdist
						best = hp + Vector3.UP * 0.12
					break
				elif _is_dry_landing_clear(space, hp):
					if hdist < fallback_d:
						fallback_d = hdist
						fallback = hp + Vector3.UP * 0.14
					break
	if best != Vector3.INF:
		return {"pos": best, "dist": best_d}
	return {"pos": fallback, "dist": fallback_d}


func _is_dry_landing_clear(space: PhysicsDirectSpaceState3D, hp: Vector3) -> bool:
	var cq := PhysicsRayQueryParameters3D.create(hp + Vector3.UP * 0.45, hp - Vector3.UP * 0.65, 1, [player.get_rid()])
	var chit := space.intersect_ray(cq)
	if chit.is_empty() or (chit["normal"] as Vector3).y < 0.62:
		return false
	var side_ok := 0
	for off in [Vector3(0.28, 0.0, 0.0), Vector3(-0.28, 0.0, 0.0), Vector3(0.0, 0.0, 0.28), Vector3(0.0, 0.0, -0.28)]:
		var sq := PhysicsRayQueryParameters3D.create(hp + off + Vector3.UP * 0.45, hp + off - Vector3.UP * 0.65, 1, [player.get_rid()])
		var shit := space.intersect_ray(sq)
		if not shit.is_empty() and (shit["normal"] as Vector3).y >= 0.62:
			side_ok += 1
	if side_ok < 2:
		return false
	if _landing_capsule == null:
		_landing_capsule = CapsuleShape3D.new()
		_landing_capsule.radius = 0.30
		_landing_capsule.height = 1.50
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _landing_capsule
	query.collision_mask = 3
	query.transform = Transform3D(Basis.IDENTITY, hp + Vector3.UP * 1.08)
	query.exclude = [player.get_rid()]
	return space.intersect_shape(query, 1).is_empty()


func _build_cruise_camera() -> void:
	if _cruise_cam != null:
		return
	var us: Variant = layer.get("ui_state") if layer != null else null
	if us != null and us.has_method("acquire_cursor"):
		us.call("acquire_cursor", "river_sea_cruise", Input.MOUSE_MODE_CAPTURED, 40, false)
	else:
		_saved_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var fig: Variant = player.get("figure") if player != null else null
	if fig is Node3D:
		_saved_figure_visible = (fig as Node3D).visible
	_cruise_cam = Camera3D.new()
	_cruise_cam.name = "RiverCruiseCamera"
	_cruise_cam.fov = 72.0
	_cruise_cam.near = 0.08
	_cruise_cam.far = 4200.0
	add_child(_cruise_cam)
	_cam_yaw = _yaw
	_cam_pitch = -0.14 if not _first_person else -0.04
	_cam_dist = 9.5
	_dragging_look = false
	_recentering = false
	_cruise_cam.current = true


func _drop_cruise_camera() -> void:
	if player != null:
		var fig: Variant = player.get("figure")
		if fig is Node3D:
			(fig as Node3D).visible = _saved_figure_visible
	if _cruise_cam != null:
		var us: Variant = layer.get("ui_state") if layer != null else null
		if us != null and us.has_method("release_cursor"):
			us.call("release_cursor", "river_sea_cruise")
		else:
			Input.mouse_mode = _saved_mouse_mode
		_cruise_cam.queue_free()
		_cruise_cam = null
	_dragging_look = false
	_recentering = false


func set_first_person(fp: bool) -> void:
	_first_person = fp
	if _first_person:
		_cam_pitch = clampf(_cam_pitch, -0.85, 0.85)
	else:
		_cam_pitch = clampf(_cam_pitch, -1.05, 0.45)
	var fig: Variant = player.get("figure") if player != null else null
	if fig is Node3D:
		(fig as Node3D).visible = not _first_person
	if active and not active_boat.is_empty():
		var node := active_boat.get("node") as Node3D
		if is_instance_valid(node):
			_update_cruise_camera(node)


func add_look_delta(dyaw: float, dpitch: float = 0.0) -> void:
	_recentering = false
	_cam_yaw = wrapf(_cam_yaw + dyaw, -PI, PI)
	var max_p := 0.95 if _first_person else 0.45
	_cam_pitch = clampf(_cam_pitch + dpitch, -1.05, max_p)


func recenter_look(instant: bool = false) -> void:
	if instant:
		_cam_yaw = _yaw
		_cam_pitch = -0.04 if _first_person else -0.18
		_recentering = false
	else:
		_recentering = true


func get_cam_yaw() -> float:
	return _cam_yaw


func get_camera() -> Camera3D:
	return _cruise_cam


func _update_cruise_camera(boat_node: Node3D) -> void:
	if _cruise_cam == null or boat_node == null:
		return
	var fig: Variant = player.get("figure") if player != null else null
	if fig is Node3D:
		(fig as Node3D).visible = not _first_person
	if _first_person:
		# 无遮挡船首观海第一人称：位于船首前方高处，避开顶篷与船舷，支持 360° 自由环视
		var boat_fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		_cruise_cam.global_position = boat_node.global_position + boat_fwd * 2.15 + Vector3.UP * 1.72
		var look_basis := Basis(Vector3.UP, _cam_yaw) * Basis(Vector3.RIGHT, _cam_pitch)
		_cruise_cam.global_basis = look_basis
		return
	var target := boat_node.global_position + Vector3(0.0, 1.35, 0.0)
	var offset := Vector3(
		sin(_cam_yaw) * cos(_cam_pitch),
		-sin(_cam_pitch),
		cos(_cam_yaw) * cos(_cam_pitch)
	) * _cam_dist
	var cam_pos := target + offset
	if cam_pos.y < boat_node.global_position.y + 0.65:
		cam_pos.y = boat_node.global_position.y + 0.65
	_cruise_cam.global_position = cam_pos
	_cruise_cam.look_at(target, Vector3.UP)


func _input(event: InputEvent) -> void:
	if _is_ui_overlay_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if active:
			if kc == KEY_E or kc == KEY_F:
				_try_interactive_disembark()
				get_viewport().set_input_as_handled()
				return
			elif kc == KEY_X:
				_bow_standing = not _bow_standing
				_apply_boat_pose()
				_toast("已切换至船首观海站姿" if _bow_standing else "已切换至船舱安坐姿", 2.5)
				get_viewport().set_input_as_handled()
				return
			elif kc == KEY_V:
				set_first_person(not _first_person)
				get_viewport().set_input_as_handled()
				return
			elif kc == KEY_R:
				recenter_look(false)
				get_viewport().set_input_as_handled()
				return
		elif (kc == KEY_E or kc == KEY_F) and _board_cooldown <= 0.0 and not _is_blocked_for_board():
			var pick := _nearest_dock_or_boat()
			if not pick.is_empty():
				_enter_boat(pick["boat"] as Dictionary, bool(pick.get("from_dock", false)))
				get_viewport().set_input_as_handled()
				return
	if not active or _cruise_cam == null:
		return
	if event is InputEventMouseButton:
		var mb_ev := event as InputEventMouseButton
		if mb_ev.button_index == MOUSE_BUTTON_LEFT or mb_ev.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_look = mb_ev.pressed
			if mb_ev.pressed and mb_ev.button_index == MOUSE_BUTTON_LEFT:
				var us: Variant = layer.get("ui_state") if layer != null else null
				if us != null and us.has_method("request_capture"):
					us.call("request_capture", "river_sea_cruise")
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mb_ev.pressed and mb_ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist = clampf(_cam_dist - 1.0, 5.0, 22.0)
			get_viewport().set_input_as_handled()
		elif mb_ev.pressed and mb_ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist = clampf(_cam_dist + 1.0, 5.0, 22.0)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _dragging_look:
			var mm := event as InputEventMouseMotion
			_recentering = false
			_cam_yaw = wrapf(_cam_yaw - mm.relative.x * 0.0034, -PI, PI)
			var max_p := 0.95 if _first_person else 0.45
			_cam_pitch = clampf(_cam_pitch - mm.relative.y * 0.0030, -1.05, max_p)
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_phase += delta
	if _board_cooldown > 0.0:
		_board_cooldown = maxf(0.0, _board_cooldown - delta)
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
	if not active:
		_update_idle_hud()
		return
	var node := active_boat.get("node") as Node3D
	if not is_instance_valid(node):
		disembark()
		return

	if freeze_motion:
		_sync_player_seat(node)
		_update_active_hud(node)
		return
	_step_cruise(node, delta)
	_sync_player_seat(node)
	_update_cruise_camera(node)
	_update_active_hud(node)


func _key_down(code: Key) -> bool:
	return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code)


func _step_cruise(node: Node3D, delta: float) -> void:
	var pos := node.global_position
	var pos2 := Vector2(pos.x, pos.z)
	var prof := _river_profile(pos2, false)
	var throttle := float(_key_down(KEY_W)) - float(_key_down(KEY_S))
	var steer := float(_key_down(KEY_A)) - float(_key_down(KEY_D))
	var slow_cruise := _key_down(KEY_SHIFT)
	var braking := _key_down(KEY_SPACE)
	# 方向键自由 360° 观景环视（不与 WASD 操舵冲突，绝不强行回正）
	var look_yaw := float(_key_down(KEY_LEFT)) - float(_key_down(KEY_RIGHT))
	var look_pitch := float(_key_down(KEY_UP)) - float(_key_down(KEY_DOWN))
	if absf(look_yaw) > 0.01 or absf(look_pitch) > 0.01:
		_recentering = false
		_cam_yaw = wrapf(_cam_yaw + look_yaw * 1.9 * delta, -PI, PI)
		var max_p := 0.95 if _first_person else 0.45
		_cam_pitch = clampf(_cam_pitch + look_pitch * 1.2 * delta, -1.05, max_p)
	elif _recentering:
		_cam_yaw = lerp_angle(_cam_yaw, _yaw, minf(1.0, delta * 8.0))
		var target_p := -0.04 if _first_person else -0.18
		_cam_pitch = lerpf(_cam_pitch, target_p, minf(1.0, delta * 8.0))
		if absf(angle_difference(_cam_yaw, _yaw)) < 0.015 and absf(_cam_pitch - target_p) < 0.015:
			_cam_yaw = _yaw
			_cam_pitch = target_p
			_recentering = false

	if not prof.is_empty():
		in_river = true
		_was_in_river = true
		var wy := float(prof["water"])
		var flow2: Vector2 = (prof["flow"] as Vector2).normalized()
		var ahead_prof := _river_profile(pos2 + flow2 * 4.0, false)
		var slope := 0.0
		if not ahead_prof.is_empty():
			slope = maxf(0.0, (wy - float(ahead_prof["water"])) / 4.0)
		if braking:
			_river_anchored = true
			_speed = move_toward(_speed, 0.0, delta * 24.0)
		elif absf(throttle) > 0.05:
			_river_anchored = false
			var max_riv_fwd := 5.5 if slow_cruise else 16.5
			_speed = clampf(_speed + throttle * 16.0 * delta, -4.5, max_riv_fwd)
		elif _river_anchored:
			_speed = move_toward(_speed, 0.0, delta * 18.0)
		else:
			var drift_spd := clampf(6.2 + slope * 34.0, 3.8, 5.5 if slow_cruise else 14.5)
			_speed = move_toward(_speed, drift_spd, delta * 10.0)

		var flow_yaw := atan2(-flow2.x, -flow2.y)
		if braking or _river_anchored or _speed <= 1.2 or absf(throttle) > 0.05:
			_yaw += steer * 1.35 * delta
		else:
			var desired_yaw := flow_yaw + steer * 0.65
			var rhalf := float(prof.get("half", 6.5))
			var rdist := float(prof.get("distance", 0.0))
			if rdist > rhalf * 0.58 and absf(steer) < 0.05 and layer != null and layer.get("rivers") != null:
				var left_probe := _river_profile(pos2 + Vector2(-flow2.y, flow2.x) * 2.5, false)
				var right_probe := _river_profile(pos2 - Vector2(-flow2.y, flow2.x) * 2.5, false)
				var ld := float(left_probe.get("distance", 99.0)) if not left_probe.is_empty() else 99.0
				var rd := float(right_probe.get("distance", 99.0)) if not right_probe.is_empty() else 99.0
				if ld < rd:
					desired_yaw += 0.35
				elif rd < ld:
					desired_yaw -= 0.35
			_yaw = lerp_angle(_yaw, desired_yaw, minf(1.0, delta * 4.2))
		var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var next_pos := pos + fwd * (_speed * delta)
		var next_prof := _river_profile(Vector2(next_pos.x, next_pos.z), false)
		var target_y := (float(next_prof["water"]) if not next_prof.is_empty() else wy) + 0.05
		var target_pitch := clampf(-atan2(slope, 1.0) * 0.85, -0.45, 0.45)
		_pitch = lerpf(_pitch, target_pitch, minf(1.0, delta * 8.0))
		next_pos.y = lerpf(pos.y, target_y, minf(1.0, delta * 28.0))
		next_pos.y = clampf(next_pos.y, target_y - 0.12, target_y + 0.18)
		node.global_position = next_pos
		node.rotation = Vector3(_pitch, _yaw, sin(_phase * 2.3) * 0.025)
	else:
		in_river = false
		_river_anchored = false
		if _was_in_river and not _sea_transition_notified:
			_sea_transition_notified = true
			_toast("已顺流冲出河口进入星海！WASD 自由航行，Space 刹停，E / F 就近靠岸", 4.5)
		_was_in_river = false
		_yaw += steer * 1.45 * delta
		var max_sea_fwd := 5.5 if slow_cruise else 18.5
		var target_sea_spd := clampf(_speed + throttle * 16.0 * delta, -6.0, max_sea_fwd)
		if absf(throttle) < 0.05:
			target_sea_spd = move_toward(_speed, 0.0, delta * 6.0)
		if braking:
			target_sea_spd = move_toward(_speed, 0.0, delta * 26.0)
			if absf(target_sea_spd) < 0.08:
				target_sea_spd = 0.0
		_speed = target_sea_spd
		var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var cand := pos + fwd * (_speed * delta)
		cand.x = clampf(cand.x, WORLD_MIN.x, WORLD_MAX.x)
		cand.z = clampf(cand.z, WORLD_MIN.y, WORLD_MAX.y)
		if not _is_water_navigable(Vector2(cand.x, cand.z)):
			var try_x := Vector2(cand.x, pos.z)
			var try_z := Vector2(pos.x, cand.z)
			if _is_water_navigable(try_x):
				cand.z = pos.z
			elif _is_water_navigable(try_z):
				cand.x = pos.x
			else:
				cand.x = pos.x
				cand.z = pos.z
				_speed = 0.0
		var bob := sin(_phase * 2.2) * 0.04
		cand.y = lerpf(pos.y, SEA_Y + 0.06 + bob, minf(1.0, delta * 4.5))
		_pitch = lerpf(_pitch, clampf(_speed * 0.008, -0.08, 0.12), minf(1.0, delta * 4.0))
		node.global_position = cand
		node.rotation = Vector3(_pitch, _yaw, sin(_phase * 1.9) * 0.03 + steer * 0.05)


func _is_water_navigable(xz: Vector2) -> bool:
	if not _river_profile(xz, false).is_empty():
		return true
	if _height_at(xz.x, xz.y) > SEA_Y + 0.20:
		return false
	if layer != null:
		var wss: Variant = layer.get("world_sector_streamer")
		if wss is Node and is_instance_valid(wss) and wss.has_method("is_reclaimed_land"):
			if bool(wss.call("is_reclaimed_land", xz)):
				return false
	if layer != null and layer.get("sky_island") != null and layer.sky_island.has_method("contains_land"):
		if bool(layer.sky_island.call("contains_land", Vector3(xz.x, 0.0, xz.y))):
			return false
	if layer != null and layer.get("haien_park") != null and layer.haien_park.has_method("contains_reclaimed_land"):
		if bool(layer.haien_park.call("contains_reclaimed_land", xz)):
			return false
	if layer != null and layer.get("ancient_bazaar") != null and layer.ancient_bazaar.has_method("contains_reclaimed_land"):
		if bool(layer.ancient_bazaar.call("contains_reclaimed_land", xz)):
			return false
	return true


func _toast(msg: String, sec: float = 3.5) -> void:
	_toast_text = msg
	_toast_timer = sec


func _update_idle_hud() -> void:
	if _hud_panel == null:
		return
	if _toast_timer > 0.0:
		_hud_label.text = _toast_text
		_hud_panel.visible = true
	elif not _is_blocked_for_board():
		var pick := _nearest_dock_or_boat()
		if not pick.is_empty():
			var boat_d: Dictionary = pick["boat"] as Dictionary
			var dk := _dock_by_id(str(boat_d["id"]))
			var nm := str(dk.get("name", "观光游舟"))
			_hud_label.text = "⚓ %s · 按 E / F 上船驾驶" % nm
			_hud_panel.visible = true
		else:
			_hud_panel.visible = false
	else:
		_hud_panel.visible = false
	if _hud_panel.visible:
		_position_hud()


func _update_active_hud(node: Node3D) -> void:
	if _hud_panel == null:
		return
	var mode_str := "河道漂行" if in_river else "星海航行"
	var p := node.global_position
	var nearest_isl := ""
	var nearest_dist := 1e9
	for isl in ISLAND_TARGETS:
		var ip := isl["pos"] as Vector3
		var d := Vector2(p.x - ip.x, p.z - ip.z).length()
		if d < nearest_dist:
			nearest_dist = d
			nearest_isl = "%s %.0fm" % [str(isl["name"]), d]
	var view_str := "船首第一人称" if _first_person else ("船首站姿" if _bow_standing else "船舱坐姿")
	var base_txt := "⛵ %s（%s）· 航速 %.1fm/s · 最近目的地: %s | W/S 加减速 · A/D 转向 · Space 刹停 · Shift 慢速 · X 站坐 · V 视角 · E / F 靠岸停船" % [
		mode_str, view_str, absf(_speed), nearest_isl
	]
	_hud_label.text = ("%s\n%s" % [_toast_text, base_txt]) if _toast_timer > 0.0 else base_txt
	_hud_panel.visible = true
	_position_hud()


func _position_hud() -> void:
	var vp := get_viewport().get_visible_rect().size
	_hud_panel.reset_size()
	_hud_panel.position = Vector2(vp.x * 0.5 - _hud_panel.size.x * 0.5, vp.y - _hud_panel.size.y - 148.0)
