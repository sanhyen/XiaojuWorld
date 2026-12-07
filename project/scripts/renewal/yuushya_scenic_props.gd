extends Node3D
## Mainland & landmark Yuushya Townscape scenic prop layer:
## Enriches all 20 theme buildings (facades, blind back walls, outdoor cafe seating, AC units, wisteria),
## the 12 pocket parks, B01 station forecourt, Flower Castle courtyards, and 202m Observatory Tower
## using batched MultiMeshInstance3D props (zero Cell_* edits, zero Vulkan black faces).

const YuushyaKit = preload("res://scripts/renewal/yuushya_prop_kit.gd")
const BUILDINGS_CFG := "res://data/renewal/buildings_0170.json"

const POCKET_LOTS := [
	{"id": "H14", "cx": -95.0, "fy": 4.6, "cz": 247.0, "w": 10.0, "d": 12.0},
	{"id": "BAKERY", "cx": -110.0, "fy": 4.6, "cz": 229.0, "w": 12.0, "d": 20.0},
	{"id": "LISTENING_EAST", "cx": -80.0, "fy": 4.1, "cz": 184.0, "w": 16.0, "d": 14.0},
	{"id": "THEME_EVERYDAY", "cx": -100.0, "fy": 3.6, "cz": 171.0, "w": 14.0, "d": 12.0},
	{"id": "CRAFT", "cx": -75.0, "fy": 5.6, "cz": 166.0, "w": 10.0, "d": 14.0},
	{"id": "H13", "cx": -140.0, "fy": 4.3, "cz": 185.0, "w": 12.0, "d": 12.0},
	{"id": "THEME_WAITING", "cx": -166.0, "fy": 4.4, "cz": 253.0, "w": 18.0, "d": 14.0},
	{"id": "THEME_FROST", "cx": -316.0, "fy": 8.6, "cz": 6.0, "w": 16.0, "d": 18.0},
	{"id": "THEME_BLOSSOM", "cx": 253.0, "fy": 25.6, "cz": -231.0, "w": 18.0, "d": 14.0},
	{"id": "H10", "cx": 43.0, "fy": 4.1, "cz": 84.0, "w": 10.0, "d": 14.0},
	{"id": "AZURE_VIEW", "cx": 193.0, "fy": 29.2, "cz": -35.0, "w": 18.0, "d": 16.0},
]

var layer: Node
var _batches: Dictionary = {}
var _col_body: StaticBody3D


func setup(owner_layer: Node) -> void:
	layer = owner_layer
	if OS.get_cmdline_user_args().has("--yuushya-props=0"):
		return
	_col_body = StaticBody3D.new()
	_col_body.name = "YuushyaMainlandPropColliders"
	_col_body.collision_layer = 2
	_col_body.collision_mask = 0
	add_child(_col_body)

	_decorate_theme_buildings()
	_decorate_pocket_parks()
	_decorate_b01_station()
	_decorate_castle_courtyards()
	_decorate_observatory_tower()

	var total := 0
	for k in _batches.keys():
		var xfs: Array[Transform3D] = _batches[k]
		var prop_name := str(k).get_slice("|", 1)
		total += xfs.size()
		var prop_vis := 220.0 if (prop_name.begins_with("potted_") or prop_name == "dustbin" or prop_name == "crate_wood" or prop_name.begins_with("ac_unit")) else 360.0
		YuushyaKit.spawn_multimesh(self, prop_name, xfs, prop_vis, false, "MainlandY_" + str(k).replace("|", "_"))
	print("YUUSHYA_SCENIC_PROPS_READY kinds=%d total=%d" % [_batches.size(), total])


func _add(prop_name: String, pos: Vector3, yaw: float = 0.0, sc: float = 1.0, solid_rad: float = 0.0, solid_h: float = 1.2) -> void:
	var gx := int(floor(pos.x / 128.0))
	var gz := int(floor(pos.z / 128.0))
	var key := "%d_%d|%s" % [gx, gz, prop_name]
	if not _batches.has(key):
		var arr: Array[Transform3D] = []
		_batches[key] = arr
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), pos)
	(_batches[key] as Array[Transform3D]).append(xf)
	if solid_rad > 0.01 and _col_body != null:
		var sh := CylinderShape3D.new()
		sh.radius = solid_rad
		sh.height = solid_h
		var cs := CollisionShape3D.new()
		cs.shape = sh
		cs.position = pos + Vector3(0.0, solid_h * 0.5, 0.0)
		_col_body.add_child(cs)


func _decorate_theme_buildings() -> void:
	if not FileAccess.file_exists(BUILDINGS_CFG):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILDINGS_CFG))
	if not (parsed is Dictionary):
		return
	var blds: Array = (parsed as Dictionary).get("buildings", []) as Array
	for idx in range(blds.size()):
		var b: Dictionary = blds[idx] as Dictionary
		var ca: Array = b.get("center", []) as Array
		if ca.size() < 3:
			continue
		var c := Vector3(float(ca[0]), float(b.get("floor_y", ca[1])), float(ca[2]))
		var w := float(b.get("w", 14.0))
		var d := float(b.get("d", 12.0))
		var h := float(b.get("h", 7.0))
		var da: Array = b.get("door", []) as Array
		var door_pos := Vector3(float(da[0]), c.y, float(da[2])) if da.size() >= 3 else (c + Vector3(0.0, 0.0, d * 0.5 + 0.5))
		var front_sign := 1.0 if door_pos.z >= c.z else -1.0
		var face_yaw := 0.0 if front_sign > 0.0 else PI
		var front_z := c.z + (d * 0.5 + 0.72) * front_sign
		var back_wall_z := c.z - (d * 0.5 + 0.40) * front_sign
		var back_prop_z := c.z - (d * 0.5 + 0.78) * front_sign
		var back_shed_z := c.z - (d * 0.5 + 1.05) * front_sign
		var side_wall_x_off := w * 0.5 + 0.40
		var theme := str(b.get("interior", ""))

		# Door-flanking flower pots & warm lanterns (keep doorway +-2.2m clear)
		_add("potted_allium" if idx % 2 == 0 else "potted_cornflower", Vector3(door_pos.x - 2.35, c.y, front_z), face_yaw, 0.85)
		_add("potted_cornflower" if idx % 2 == 0 else "potted_bamboo", Vector3(door_pos.x + 2.35, c.y, front_z), face_yaw, 0.85)
		_add("oriental_lantern", Vector3(door_pos.x - 2.45, c.y + 2.6, front_z - 0.25 * front_sign), face_yaw, 0.62)
		_add("oriental_lantern", Vector3(door_pos.x + 2.45, c.y + 2.6, front_z - 0.25 * front_sign), face_yaw, 0.62)

		# Back & side wall architectural windows, awnings & lived-in details (breaks up flat walls like B02)
		var win_k := "window_white" if idx % 2 == 0 else "window_oak"
		var shed_k := "rain_shed_blue" if idx % 2 == 0 else "rain_shed_stripe"
		for wx_s: float in [-1.0, 1.0]:
			var wx_back := c.x + wx_s * (w * 0.24)
			_add(win_k, Vector3(wx_back, c.y + 1.85, back_wall_z), face_yaw + PI, 1.85)
			_add(shed_k, Vector3(wx_back, c.y + 3.45, back_shed_z), face_yaw + PI, 1.85)
		for sx_s: float in [-1.0, 1.0]:
			var s_yaw := PI * 0.5 if sx_s > 0.0 else -PI * 0.5
			_add(win_k, Vector3(c.x + sx_s * side_wall_x_off, c.y + 1.85, c.z), s_yaw, 1.85)
		_add("ac_unit" if idx % 2 == 0 else "ac_unit_alt", Vector3(c.x - w * 0.36, c.y + 1.9, back_prop_z), face_yaw + PI, 1.0)
		_add("ac_unit_alt" if idx % 2 == 0 else "ac_unit", Vector3(c.x + w * 0.36, c.y + 1.9, back_prop_z), face_yaw + PI, 1.0)
		_add("crate_wood", Vector3(c.x - w * 0.36, c.y, back_prop_z - 0.45 * front_sign), face_yaw + PI, 0.85)
		_add("dustbin", Vector3(c.x + w * 0.36, c.y, back_prop_z - 0.45 * front_sign), face_yaw + PI, 0.90)
		_add("potted_fern", Vector3(c.x - w * 0.5 - 0.72, c.y, c.z - d * 0.28), -PI * 0.5, 0.88)
		_add("wisteria_vine", Vector3(c.x + w * 0.22, c.y + minf(h - 0.6, 4.2), front_z + 0.15 * front_sign), face_yaw, 0.95)
		_add("wisteria_vine", Vector3(c.x - w * 0.22, c.y + minf(h - 0.6, 4.2), front_z + 0.15 * front_sign), face_yaw, 0.95)

		# Theme-specific outdoor seating / street props offset to side of entrance
		var side_x := c.x + w * 0.34
		if theme in ["cafe_bar", "teahouse", "bakery", "belvedere"]:
			var tbl_p := Vector3(side_x, c.y, front_z + 1.45 * front_sign)
			_add("table_marble" if theme == "cafe_bar" else "table_oak", tbl_p, face_yaw, 0.85, 0.45, 0.9)
			_add("umbrella_pole", tbl_p + Vector3(0, 0.85, 0), face_yaw, 1.45)
			_add("umbrella_blue" if idx % 2 == 0 else "umbrella_orange", tbl_p + Vector3(0, 2.15, 0), face_yaw + 0.2, 0.92)
			_add("chair_cafe", tbl_p + Vector3(-0.90, 0, 0), PI * 0.5, 0.85)
			_add("chair_birch", tbl_p + Vector3(0.90, 0, 0), -PI * 0.5, 0.85)
		elif theme in ["gallery", "atelier", "record_wall", "darkroom"]:
			_add("easel_art", Vector3(side_x, c.y, front_z + 0.85 * front_sign), face_yaw - 0.3, 0.95)
			_add("bench_wood", Vector3(c.x - w * 0.34, c.y, front_z + 1.15 * front_sign), face_yaw, 1.15, 0.55, 0.8)
		else:
			_add("bench_wood_alt", Vector3(side_x, c.y, front_z + 1.15 * front_sign), face_yaw, 1.15, 0.55, 0.8)
			if idx % 2 == 0:
				_add("vending_blue" if idx % 4 == 0 else "vending_red", Vector3(c.x - w * 0.38, c.y, front_z + 0.45 * front_sign), face_yaw, 0.92, 0.55, 1.8)
			else:
				_add("bicycle_classic", Vector3(c.x - w * 0.38, c.y, front_z + 1.05 * front_sign), face_yaw + 0.5, 0.92)


func _decorate_pocket_parks() -> void:
	for i in range(POCKET_LOTS.size()):
		var lot: Dictionary = POCKET_LOTS[i]
		var lcx := float(lot["cx"])
		var lcz := float(lot["cz"])
		if lcx >= -215.0 and lcx <= -55.0 and lcz >= 156.0 and lcz <= 325.0:
			continue # Covered by V7 Ancient Bazaar West Land expansion
		var c := Vector3(float(lot["cx"]), float(lot["fy"]), float(lot["cz"]))
		var hw := float(lot["w"]) * 0.5 - 1.6
		var hd := float(lot["d"]) * 0.5 - 1.6
		_add("bench_wood", c + Vector3(-hw * 0.55, 0.0, 0.0), PI * 0.5, 1.20, 0.55, 0.8)
		_add("bench_wood_alt", c + Vector3(hw * 0.55, 0.0, 0.0), -PI * 0.5, 1.20, 0.55, 0.8)
		_add("sakura_cluster" if i % 2 == 0 else "oak_blooming", c + Vector3(-hw * 0.72, 0.0, -hd * 0.72), float(i) * 0.7, 1.05)
		_add("oak_blooming" if i % 2 == 0 else "sakura_cluster", c + Vector3(hw * 0.72, 0.0, hd * 0.72), float(i) * 1.1, 1.05)
		_add("potted_allium", c + Vector3(hw * 0.65, 0.0, -hd * 0.65), 0.0, 0.88)
		_add("potted_cornflower", c + Vector3(-hw * 0.65, 0.0, hd * 0.65), 0.0, 0.88)
		_add("medieval_lamp_post", c + Vector3(-hw * 0.82, 0.0, 0.0), 0.0, 1.05)
		_add("medieval_street_light", c + Vector3(-hw * 0.82, 2.15, 0.0), 0.0, 0.95)
		if i % 3 == 0:
			_add("cat_calico", c + Vector3(-hw * 0.45, 0.0, hd * 0.45), 0.8, 0.85)


func _decorate_b01_station() -> void:
	# B01 Haifeng Station portico & east forecourt (strictly avoiding spawn_clear [289, 3.7, 248] and threshold)
	var y_ver := 3.70
	_add("potted_cornflower", Vector3(270.0, y_ver, 247.4), 0.0, 0.90)
	_add("potted_allium", Vector3(273.5, y_ver, 247.4), 0.0, 0.90)
	_add("potted_bamboo", Vector3(267.5, y_ver, 244.5), PI * 0.5, 0.95)
	_add("bench_wood", Vector3(271.5, y_ver, 245.5), 0.0, 1.25, 0.55, 0.8)
	_add("vending_blue", Vector3(293.8, y_ver, 244.5), -PI * 0.5, 0.95, 0.55, 1.8)
	_add("sign_street", Vector3(293.8, y_ver, 248.8), -PI * 0.25, 1.25)
	_add("potted_allium", Vector3(291.5, y_ver, 243.5), 0.0, 0.90)
	_add("potted_allium", Vector3(293.8, y_ver, 242.5), 0.0, 0.90)
	_add("potted_cornflower", Vector3(280.2, y_ver, 249.6), 0.0, 0.95)
	_add("potted_allium", Vector3(283.8, y_ver, 249.6), 0.0, 0.95)
	_add("bench_wood_alt", Vector3(282.0, y_ver, 249.8), 0.0, 1.25)
	_add("dustbin", Vector3(293.8, y_ver, 246.2), -PI * 0.5, 0.90)


func _decorate_castle_courtyards() -> void:
	for sx in [-144.0, -84.0]:
		var c := Vector3(sx, 7.4, 10.0)
		for ang_i in range(4):
			var a := PI * 0.25 + float(ang_i) * PI * 0.5
			var rp := c + Vector3(cos(a) * 6.5, 0.0, sin(a) * 6.5)
			_add("sakura_cluster" if ang_i % 2 == 0 else "oak_blooming", rp, a, 1.05)
			var bp := c + Vector3(cos(a + 0.35) * 4.2, 0.0, sin(a + 0.35) * 4.2)
			_add("bench_wood", bp, -a, 1.20, 0.55, 0.8)
		_add("table_marble", c + Vector3(0.0, 0.0, 4.5), 0.0, 0.90, 0.45, 0.9)
		_add("umbrella_pole", c + Vector3(0.0, 0.85, 4.5), 0.0, 1.50)
		_add("umbrella_blue" if sx < -100.0 else "umbrella_orange", c + Vector3(0.0, 2.20, 4.5), 0.2, 0.95)


func _decorate_observatory_tower() -> void:
	if layer == null:
		return
	var base_p := Vector3(10.0, 26.0, -230.0)
	var top_y := 206.0
	if layer.grand_tower != null and is_instance_valid(layer.grand_tower):
		var base_v: Variant = layer.grand_tower.get("base_pos")
		var top_v: Variant = layer.grand_tower.get("top_deck_y")
		if base_v is Vector3:
			base_p = base_v as Vector3
			top_y = float(top_v) if top_v != null else (base_p.y + 180.0)
	elif layer.world != null and layer.world.has_method("height_at"):
		base_p.y = float(layer.world.call("height_at", 10.0, -230.0))
		top_y = base_p.y + 180.0
	# 1F octagonal plinth corners (r=18.2m, clear of portals)
	for i in range(4):
		var a := float(i) * PI * 0.5
		var p1 := base_p + Vector3(cos(a) * 18.2, 0.0, sin(a) * 18.2)
		_add("potted_allium" if i % 2 == 0 else "potted_cornflower", p1, a, 0.95)
		_add("bench_wood_alt", base_p + Vector3(cos(a + 0.22) * 16.5, 0.0, sin(a + 0.22) * 16.5), -a, 1.20)
	# +180m Panorama Deck perimeter benches & bamboo planters (r=16.5m)
	for i in range(4):
		var a := PI * 0.25 + float(i) * PI * 0.5
		var pt := Vector3(base_p.x + cos(a) * 16.2, top_y, base_p.z + sin(a) * 16.2)
		_add("bench_wood", pt, -a + PI, 1.20)
		_add("potted_bamboo", Vector3(base_p.x + cos(a + 0.22) * 17.2, top_y, base_p.z + sin(a + 0.22) * 17.2), a, 0.95)
