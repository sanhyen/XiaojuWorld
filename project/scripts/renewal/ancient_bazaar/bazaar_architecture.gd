extends Node3D
## 沧溟上元海滨古坊市 V5 · 119 栋全精建古木楼、75 处专型小摊、6 座内院与 8 座藏珍玉台建造器
## 全部细节近景可见：
##   - 青瓦瓦垄、瓦当滴水、檐下椽头、木梁石础、格扇门窗、二楼挑廊、祥云木雕；
##   - 5 栋可步入建筑（松风茶楼 2F、望潮酒楼 3F、云锦布庄 2F、流光花灯坊 2F、百工藏珍大作坊 1F 含 8 座玉台）；
##   - 所有昼夜灯笼材质默认白天关闭，入夜自动切换为上元灯市盛景。

const BazaarMats = preload("res://scripts/renewal/ancient_bazaar/bazaar_materials.gd")
const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")
const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")
const V7Venues = preload("res://scripts/renewal/ancient_bazaar/bazaar_v7_venues.gd")
const InteriorBuilder = preload("res://scripts/renewal/ancient_bazaar/bazaar_interior_builder.gd")
const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")

const LAYER_WORLD := 1
const LAYER_CAMERA_IGNORE := 2

const KEEPSAKE_IDS := [
	"touhu_bronze", "incense_crane", "celadon_lotus", "jade_rabbit_lamp",
	"jade_bi_reunion", "tally_fish", "flower_boat_model", "pipa_pearl",
]

var layer: Node
var mats: Dictionary = {}

var _col_world: StaticBody3D
var _col_props: StaticBody3D

var _total_buildings: int = 0
var _walkin_buildings: int = 0
var _total_stalls: int = 0
var _keepsake_pedestals: int = 0
var _keepsake_nodes: Dictionary = {}
var _prosperity_banners: Array[Node3D] = []

var _steamer_spots: Array[Vector3] = []
var _sugar_spots: Array[Vector3] = []
var _yuanxiao_spots: Array[Vector3] = []
var _sachet_spots: Array[Dictionary] = []
var _lantern_rack_spots: Array[Vector3] = []
var _seat_spots: Array[Dictionary] = []
var _tea_silhouettes: Array[Dictionary] = []
var _interactive_doors: Array[Dictionary] = []
var _signboard_nodes: Array[Node3D] = []
var _v7_indoor_zones: Array[Dictionary] = []
var _v7_lantern_custom_pos: Vector3 = Vector3(24.2, 1.75, 326.0)

var _lantern_warm_xfs: Array[Transform3D] = []
var _lantern_red_xfs: Array[Transform3D] = []
var _lantern_fish_xfs: Array[Transform3D] = []
var _lantern_rabbit_xfs: Array[Transform3D] = []


var _staged_phase: int = -1
var _staged_mb: BazaarMats.ZonedMeshLib
var _staged_kits: Dictionary = {}
var _staged_buildings: Array = []
var _staged_b_idx: int = 0
var _staged_zone_keys: Array = []
var _staged_z_idx: int = 0
var _staged_zone_meshes: Dictionary = {}


func setup(owner_layer: Node, p_mats: Dictionary) -> void:
	layer = owner_layer
	mats = p_mats
	build()


func build() -> void:
	begin_staged_build(layer, mats)
	while not step_staged_build():
		pass


func begin_staged_build(owner_layer: Node, p_mats: Dictionary) -> void:
	if _staged_phase >= 0:
		return
	layer = owner_layer
	mats = p_mats
	_staged_phase = 0


func is_build_done() -> bool:
	return _staged_phase >= 5


func step_staged_build() -> bool:
	if _staged_phase < 0:
		_staged_phase = 0
	if _staged_phase == 0:
		LayoutV4.load_spec()
		BazaarAssetKit.ensure_loaded()

		_col_world = StaticBody3D.new()
		_col_world.name = "BazaarArchWorldCollider"
		_col_world.collision_layer = LAYER_WORLD
		_col_world.collision_mask = 0
		add_child(_col_world)

		_col_props = StaticBody3D.new()
		_col_props.name = "BazaarArchPropsCollider"
		_col_props.collision_layer = LAYER_CAMERA_IGNORE
		_col_props.collision_mask = 0
		add_child(_col_props)

		_staged_mb = BazaarMats.ZonedMeshLib.new()
		_staged_kits = {
			"eaves": [] as Array[Transform3D],
			"corners": [] as Array[Transform3D],
			"ridges": [] as Array[Transform3D],
			"win_open": [] as Array[Transform3D],
			"win_1bay": [] as Array[Transform3D],
			"geshan": [] as Array[Transform3D],
			"corridors": [] as Array[Transform3D],
			"cloud_carve": [] as Array[Transform3D],
			"rails": [] as Array[Transform3D],
			"pillars_wood": [] as Array[Transform3D],
			"pillars_red": [] as Array[Transform3D],
			"caihui": [] as Array[Transform3D],
			"cloth_poles": [] as Array[Transform3D],
			"tea_flags": [] as Array[Transform3D],
			"planks_stack": [] as Array[Transform3D],
			# V8 batched MultiMesh interior & shopfront kits (keeps dc_bazaar <= 330!)
			"newel_posts": [] as Array[Transform3D],
			"screens": [] as Array[Transform3D],
			"bookshelves": [] as Array[Transform3D],
			"med_cabinets": [] as Array[Transform3D],
			"celadon_shelves": [] as Array[Transform3D],
			"tea_tables": [] as Array[Transform3D],
			"silk_racks": [] as Array[Transform3D],
			"lantern_racks": [] as Array[Transform3D],
			"open_counters": [] as Array[Transform3D],
			"umbrella_racks": [] as Array[Transform3D],
			"storyteller_desks": [] as Array[Transform3D],
			"incense_stands": [] as Array[Transform3D],
			"watch_drums": [] as Array[Transform3D],
			"cargo_crates": [] as Array[Transform3D],
		}

		_build_north_paifang_gates()
		_build_opera_stage(_staged_mb, _staged_kits)
		_staged_phase = 10
		return false

	if _staged_phase == 10:
		_build_courtyards_and_touhu_targets(_staged_mb)
		_build_baixi_square_v6(_staged_mb)
		_staged_buildings = LayoutV4.get_buildings()
		_staged_b_idx = 0
		_staged_phase = 1
		return false

	if _staged_phase == 1:
		var end_i := mini(_staged_b_idx + 4, _staged_buildings.size())
		while _staged_b_idx < end_i:
			_build_single_building(_staged_mb, _staged_kits, _staged_buildings[_staged_b_idx] as Dictionary)
			_staged_b_idx += 1
		if _staged_b_idx >= _staged_buildings.size():
			_staged_phase = 2
		return false

	if _staged_phase == 2:
		_build_all_stalls(_staged_mb, _staged_kits)
		_staged_zone_keys = _staged_mb.zones.keys()
		_staged_z_idx = 0
		_staged_zone_meshes = {}
		_staged_phase = 3
		return false

	if _staged_phase == 3:
		var z_end := mini(_staged_z_idx + 2, _staged_zone_keys.size())
		while _staged_z_idx < z_end:
			var k: Variant = _staged_zone_keys[_staged_z_idx]
			var sub_mb: BazaarMats.MeshLibBase = _staged_mb.zones[k]
			var built: ArrayMesh = sub_mb.build(mats)
			if built != null and built.get_surface_count() > 0:
				_staged_zone_meshes[k] = built
			_staged_z_idx += 1
		if _staged_z_idx >= _staged_zone_keys.size():
			_staged_phase = 4
		return false

	if _staged_phase == 4:
		for zn in _staged_zone_meshes.keys():
			var mi := MeshInstance3D.new()
			mi.name = "BazaarV5ArchMesh_" + str(zn)
			mi.mesh = _staged_zone_meshes[zn]
			BazaarMats.tag_mesh(mi, 780.0, true)
			add_child(mi)

		var kits := _staged_kits
		BazaarAssetKit.spawn_multimesh(self, "arch_roof_eave_2m", kits["eaves"], 300.0, false, "Baz5EavesMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_roof_corner_subtle", kits["corners"], 340.0, false, "Baz5CornersMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_ridge_end_plain", kits["ridges"], 340.0, false, "Baz5RidgesMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_lattice_win_shutters", kits["win_open"], 220.0, false, "Baz5WinShuttersMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_lattice_win_1bay", kits["win_1bay"], 220.0, false, "Baz5Win1BayMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_geshan_door_2m", kits["geshan"], 220.0, false, "Baz5GeshanMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_corridor_2f_cantilever", kits["corridors"], 280.0, false, "Baz5Corridors2FMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_cloud_carving_frieze", kits["cloud_carve"], 180.0, false, "Baz5CloudCarveMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_balcony_rail_wood", kits["rails"], 220.0, false, "Baz5RailsMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_pillar_plinth_wood", kits["pillars_wood"], 280.0, false, "Baz5PillarsWoodMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_pillar_plinth_red", kits["pillars_red"], 280.0, false, "Baz5PillarsRedMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_caihui_eave_frieze", kits["caihui"], 180.0, false, "Baz5CaihuiMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_cloth_dry_2f", kits["cloth_poles"], 260.0, false, "Baz5ClothPolesMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_tea_flag", kits["tea_flags"], 280.0, false, "Baz5TeaFlagsMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_shop_planks_stacked", kits["planks_stack"], 180.0, false, "Baz5PlanksStackMM")
		BazaarAssetKit.spawn_multimesh(self, "arch_stair_newel_post", kits["newel_posts"], 360.0, false, "Baz8NewelsMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_screen_carved", kits["screens"], 360.0, false, "Baz8ScreensMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_bookshelf_tall", kits["bookshelves"], 360.0, false, "Baz8BookshelvesMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_medicine_cabinet", kits["med_cabinets"], 360.0, false, "Baz8MedCabinetsMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_celadon_shelf", kits["celadon_shelves"], 360.0, false, "Baz8CeladonShelvesMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_tea_table_set", kits["tea_tables"], 360.0, false, "Baz8TeaTablesMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_silk_rack_tall", kits["silk_racks"], 360.0, false, "Baz8SilkRacksMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_lantern_rack", kits["lantern_racks"], 360.0, false, "Baz8LanternRacksMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_shop_open_counter", kits["open_counters"], 360.0, false, "Baz8OpenCountersMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_umbrella_eave_rack", kits["umbrella_racks"], 360.0, false, "Baz8UmbrellaRacksMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_storyteller_desk", kits["storyteller_desks"], 360.0, false, "Baz8StoryDeskMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_incense_stand", kits["incense_stands"], 360.0, false, "Baz8IncenseMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_watch_drum", kits["watch_drums"], 360.0, false, "Baz8WatchDrumMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_cargo_crates", kits["cargo_crates"], 360.0, false, "Baz8CargoCratesMM")

		BazaarAssetKit.spawn_multimesh(self, "prop_lantern_round", _lantern_warm_xfs, 320.0, false, "Baz5LanternWarmMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_lantern_red", _lantern_red_xfs, 320.0, false, "Baz5LanternRedMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_lantern_fish", _lantern_fish_xfs, 260.0, false, "Baz5LanternFishMM")
		BazaarAssetKit.spawn_multimesh(self, "prop_lantern_rabbit", _lantern_rabbit_xfs, 260.0, false, "Baz5LanternRabbitMM")

		_staged_mb = null
		_staged_kits.clear()
		_staged_zone_keys.clear()
		_staged_zone_meshes.clear()
		_staged_phase = 5
		return true

	return true


func _build_north_paifang_gates() -> void:
	var yu := LayoutV4.DECK_Y_UPPER
	var street_xs := [LayoutV4.WEST_ST_X, LayoutV4.EAST_ST_X, 94.0]
	for i in range(street_xs.size()):
		var sx := float(street_xs[i])
		var pos := Vector3(sx, yu, LayoutV4.Z_MIN + 2.2)
		BazaarAssetKit.spawn_mesh(self, "arch_paifang_3bay", Transform3D(Basis.IDENTITY, pos), 850.0, true, "NorthPaifang_" + str(i))
		for px in [-4.8, -2.9, 2.9, 4.8]:
			_add_col_box(_col_world, Vector3(0.70, 5.2, 0.95), pos + Vector3(px, 2.6, 0.0), Basis.IDENTITY)
	# 西台地北牌坊 (-114, 5.45, 158) + 竹苑北门 (-195, 2.25, 158) + 东界古今林荫门廊 (131.5, 2.35, 236)
	for extra in [
		{"pos": Vector3(-114.0, LayoutV4.DECK_Y_WEST_RIDGE, LayoutV4.Z_MIN + 2.2), "yaw": 0.0, "nm": "WestRidgePaifang"},
		{"pos": Vector3(-195.0, LayoutV4.DECK_Y_BAMBOO, LayoutV4.Z_MIN + 2.2), "yaw": 0.0, "nm": "BambooNorthGate"},
		{"pos": Vector3(131.5, 2.35, 236.0), "yaw": PI * 0.5, "nm": "EastTransitionGate"},
	]:
		var ep: Vector3 = extra["pos"]
		var ey: float = float(extra["yaw"])
		var xf := Transform3D(Basis(Vector3.UP, ey), ep)
		BazaarAssetKit.spawn_mesh(self, "arch_paifang_3bay", xf, 650.0, true, str(extra["nm"]))
		for px in [-4.8, -2.9, 2.9, 4.8]:
			_add_col_box(_col_world, Vector3(0.70, 5.2, 0.95), (xf * Transform3D(Basis.IDENTITY, Vector3(px, 2.6, 0.0))).origin, xf.basis)


func _build_opera_stage(mb: MeshLib, kits: Dictionary) -> void:
	var oc := LayoutV4.get_opera_courtyard()
	if oc.is_empty() or bool(oc.get("inside_tavern", false)):
		return
	var sc_arr: Array = oc.get("stage_center", [29.2, LayoutV4.DECK_Y_LOWER, 312.2])
	var stage_p := Vector3(float(sc_arr[0]), float(sc_arr[1]), float(sc_arr[2]))
	var stage_yaw := float(oc.get("stage_yaw", 0.0))
	var xf := Transform3D(Basis(Vector3.UP, stage_yaw), stage_p)
	var sw := 8.4
	var sd := 6.4
	var base_h := 1.05
	var col_h := 3.65

	mb.begin("wall_brick")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, base_h * 0.5, 0.0)), Vector3(sw, base_h, sd), 0.85)
	mb.begin("shop_floor_wood")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, base_h + 0.05, 0.0)), Vector3(sw - 0.16, 0.10, sd - 0.16), 0.9)
	_add_col_box(_col_world, Vector3(sw, base_h + 0.1, sd), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, base_h * 0.5, 0.0))).origin, xf.basis)

	for si in range(4):
		var y_step := lerpf(0.20, base_h, float(si + 1) / 4.0)
		var x_step := -sw * 0.5 - 1.2 + float(si) * 0.34
		mb.begin("timber_old")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(x_step, y_step * 0.5, 0.0)), Vector3(0.38, y_step, 1.9), 0.9)
	_add_col_box(_col_world, Vector3(1.5, base_h * 0.5, 2.0), (xf * Transform3D(Basis.IDENTITY, Vector3(-sw * 0.5 - 0.7, base_h * 0.25, 0.0))).origin, xf.basis)

	for cx in [-sw * 0.44, sw * 0.44]:
		for cz in [-sd * 0.42, sd * 0.42]:
			(kits["pillars_red"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(cx, base_h, cz)))
			_add_col_box(_col_props, Vector3(0.32, col_h, 0.32), (xf * Transform3D(Basis.IDENTITY, Vector3(cx, base_h + col_h * 0.5, cz))).origin, xf.basis)

	_wall_part(mb, "timber_dark", xf, Vector3(0.0, base_h + col_h * 0.5, -sd * 0.42), Vector3(sw - 0.3, col_h, 0.24))
	mb.begin("opera_backdrop")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, base_h + 1.85, -sd * 0.30)), Vector3(5.2, 3.0, 0.10), 1.0)
	mb.begin("gold_bronze")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, base_h + 3.42, sd * 0.44)), Vector3(6.2, 0.14, 0.14))

	for ex in [-2.8, 0.0, 2.8]:
		(kits["caihui"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(ex, base_h + col_h - 0.28, sd * 0.44)))
		(kits["cloud_carve"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(ex, base_h + col_h - 0.55, sd * 0.44)))
		(kits["eaves"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(ex, base_h + col_h - 0.16, sd * 0.44)))
	var roof_y := base_h + col_h + 0.18
	_emit_tiled_roof(mb, kits, xf, roof_y, sw + 1.2, sd + 1.4, 1.80, true)
	for lx in [-sw * 0.40, sw * 0.40]:
		_lantern_red_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, base_h + 2.85, sd * 0.48)))
	mb.begin("gold_bronze")
	mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, base_h + 1.15, 2.1))).origin,
				(xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, base_h + 1.15, 2.22))).origin, 0.44, 12, true)
	mb.begin("timber_red")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-3.1, base_h + 0.9, 2.16)), Vector3(0.10, 1.8, 0.10))
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-2.1, base_h + 0.9, 2.16)), Vector3(0.10, 1.8, 0.10))
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, base_h + 1.75, 2.16)), Vector3(1.15, 0.12, 0.12))


func _build_courtyards_and_touhu_targets(mb: MeshLib) -> void:
	# 1) North Craft & Keepsake Courtyard (CY_CRAFT): Moon Gate + Dye Vats + Rockery + Porcelain Rack
	var yu := LayoutV4.DECK_Y_UPPER
	var yl := LayoutV4.DECK_Y_LOWER
	BazaarAssetKit.spawn_mesh(self, "arch_moon_gate", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.6, yu, 193.0)), 520.0, true, "CraftMoonGate")
	_add_col_box(_col_world, Vector3(0.5, 3.2, 1.6), Vector3(3.6, yu + 1.6, 191.15), Basis.IDENTITY)
	_add_col_box(_col_world, Vector3(0.5, 3.2, 1.6), Vector3(3.6, yu + 1.6, 194.85), Basis.IDENTITY)
	BazaarAssetKit.spawn_mesh(self, "prop_courtyard_rockery", Transform3D(Basis.IDENTITY, Vector3(19.5, yu, 192.0)), 420.0, true, "CraftRockery")
	_add_col_box(_col_props, Vector3(1.8, 1.4, 1.4), Vector3(19.5, yu + 0.7, 192.0), Basis.IDENTITY)
	for dv_p in [Vector3(7.0, yu, 210.0), Vector3(9.2, yu, 210.0), Vector3(18.0, yu, 216.0)]:
		BazaarAssetKit.spawn_mesh(self, "prop_dye_vat", Transform3D(Basis.IDENTITY, dv_p), 380.0, false, "DyeVat")
		_add_col_box(_col_props, Vector3(1.1, 0.8, 1.1), dv_p + Vector3(0.0, 0.4, 0.0), Basis.IDENTITY)

	# 2) Middle Touhu Courtyard (CY_TOUHU, center around (13.5, yl, 258.0)): Moon Gate + Bronze Touhu Pot & Celadon Vase!
	BazaarAssetKit.spawn_mesh(self, "arch_moon_gate", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.6, yl, 260.0)), 520.0, true, "TouhuMoonGate")
	_add_col_box(_col_world, Vector3(0.5, 3.2, 1.6), Vector3(3.6, yl + 1.6, 258.15), Basis.IDENTITY)
	_add_col_box(_col_world, Vector3(0.5, 3.2, 1.6), Vector3(3.6, yl + 1.6, 261.85), Basis.IDENTITY)
	var th_base := Vector3(13.5, yl, 257.0)
	# Bronze Touhu Pot target (-4.0, 0, 5.2 from stand) + Celadon Vase (+3.0, 0, 5.2 from stand)
	var pot_p := th_base + Vector3(-4.0, 0.0, 5.2)
	var vase_p := th_base + Vector3(3.0, 0.0, 5.2)
	mb.begin("stone_plinth")
	mb.box(Transform3D(Basis.IDENTITY, pot_p + Vector3(0.0, 0.45, 0.0)), Vector3(0.95, 0.90, 0.95))
	mb.box(Transform3D(Basis.IDENTITY, vase_p + Vector3(0.0, 0.45, 0.0)), Vector3(0.95, 0.90, 0.95))
	mb.begin("gold_bronze")
	mb.cylinder(pot_p + Vector3(0.0, 0.90, 0.0), pot_p + Vector3(0.0, 1.78, 0.0), 0.24, 10, true)
	mb.begin("celadon")
	mb.cylinder(vase_p + Vector3(0.0, 0.90, 0.0), vase_p + Vector3(0.0, 1.72, 0.0), 0.22, 10, true)
	_add_col_box(_col_props, Vector3(1.0, 1.8, 1.0), pot_p + Vector3(0.0, 0.9, 0.0), Basis.IDENTITY)
	_add_col_box(_col_props, Vector3(1.0, 1.8, 1.0), vase_p + Vector3(0.0, 0.9, 0.0), Basis.IDENTITY)

	# 3) East Mainland Courtyards (CY_EAST_N / CY_EAST_S): Kiln Porcelain Displays + Dye Vats + Tea Tables + Rockery
	BazaarAssetKit.spawn_mesh(self, "prop_kiln_display", Transform3D(Basis.IDENTITY, Vector3(94.0, yu, 178.0)), 380.0, false, "EastKilnRackN")
	BazaarAssetKit.spawn_mesh(self, "prop_courtyard_rockery", Transform3D(Basis.IDENTITY, Vector3(94.0, yu, 186.0)), 420.0, true, "EastRockN")
	BazaarAssetKit.spawn_mesh(self, "prop_dye_vat", Transform3D(Basis.IDENTITY, Vector3(91.5, yl, 248.0)), 380.0, false, "EastVatS")
	BazaarAssetKit.spawn_mesh(self, "prop_stall_tea_table", Transform3D(Basis.IDENTITY, Vector3(96.0, yl, 254.0)), 380.0, false, "EastTeaS")

	# 4) Prosperity Tier Decorative Silk Banners along main street gateways (hidden at tier 0, shown progressively 1..4)
	var b_spots := [
		Vector3(LayoutV4.WEST_ST_X, yu + 4.8, 168.0),
		Vector3(LayoutV4.EAST_ST_X, yu + 4.8, 168.0),
		Vector3(LayoutV4.WEST_ST_X, yl + 4.8, 290.0),
		Vector3(LayoutV4.EAST_ST_X, yl + 4.8, 290.0),
	]
	for i in range(b_spots.size()):
		var b_node := Node3D.new()
		b_node.name = "ProsperityBanner_%d" % i
		b_node.position = b_spots[i]
		b_node.visible = false
		var bmb := BazaarMats.BazaarMeshLib.new()
		bmb.begin("silk_red" if i % 2 == 0 else "silk_gold")
		bmb.box(Transform3D(Basis.IDENTITY, Vector3(-6.2, 0.0, 0.0)), Vector3(0.45, 1.9, 0.14))
		bmb.box(Transform3D(Basis.IDENTITY, Vector3(6.2, 0.0, 0.0)), Vector3(0.45, 1.9, 0.14))
		var bmi := MeshInstance3D.new()
		bmi.mesh = bmb.build(mats)
		BazaarMats.tag_mesh(bmi, 520.0, false)
		b_node.add_child(bmi)
		add_child(b_node)
		_prosperity_banners.append(b_node)


func _build_all_buildings(mb: MeshLib, kits: Dictionary) -> void:
	for b_var in LayoutV4.get_buildings():
		_build_single_building(mb, kits, b_var as Dictionary)


func _build_single_building(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	_total_buildings += 1
	var role := str(b.get("role", "shop"))
	if role == "wangchao_tavern_v6":
		_walkin_buildings += 1
		_build_wangchao_tavern_v6(mb, kits, b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "cloth_shop_v6":
		_walkin_buildings += 1
		_build_cloth_shop_v6(mb, kits, b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "lantern_workshop_v6":
		_walkin_buildings += 1
		_build_lantern_workshop_v6(mb, kits, b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "food_hall_v7":
		_walkin_buildings += 1
		V7Venues.build_food_hall_v7(self, mb, kits, b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "cargo_office":
		_walkin_buildings += 1
		V7Venues.build_cargo_office_v7(self, mb, kits, b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "water_theater_v7":
		_walkin_buildings += 1
		V7Venues.build_water_theater_v7(self, mb, kits, b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "bamboo_teahouse_v7":
		_walkin_buildings += 1
		V7Venues.build_bamboo_teahouse_v7(self, mb, kits, b)
		V7Venues.spawn_trade_totem(self, Transform3D(Basis.IDENTITY, Vector3(-177.0, LayoutV4.DECK_Y_BAMBOO, 205.0)), b)
	elif role in ["bookstore_hall", "apothecary_hall", "celadon_hall"]:
		_walkin_buildings += 1
		V7Venues.build_b_tier_specialty_v7(self, mb, kits, b)
	elif role == "fish_market_v6":
		_build_fish_market_v6(mb, kits, b)
		V7Venues.apply_arch_style_accents(self, mb, kits, LayoutV4.building_xf(b), b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "wharf_low_shed_v6":
		_build_wharf_low_shed_v6(mb, kits, b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "tea_house_2f":
		_walkin_buildings += 1
		_build_walkable_tea_house_2f(mb, kits, b)
		V7Venues.apply_arch_style_accents(self, mb, kits, LayoutV4.building_xf(b), b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "tavern_3f_corner":
		_walkin_buildings += 1
		_build_walkable_tavern_3f(mb, kits, b)
		V7Venues.apply_arch_style_accents(self, mb, kits, LayoutV4.building_xf(b), b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "silk_shop_2f":
		_walkin_buildings += 1
		_build_walkable_cloth_shop_2f(mb, kits, b)
		V7Venues.apply_arch_style_accents(self, mb, kits, LayoutV4.building_xf(b), b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "lantern_shop_2f":
		_walkin_buildings += 1
		_build_walkable_lantern_shop_2f(mb, kits, b)
		V7Venues.apply_arch_style_accents(self, mb, kits, LayoutV4.building_xf(b), b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	elif role == "workshop_keepsake_1f":
		_walkin_buildings += 1
		_build_walkable_workshop_keepsake_hall(mb, kits, b)
		V7Venues.apply_arch_style_accents(self, mb, kits, LayoutV4.building_xf(b), b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)
	else:
		_build_detailed_standard_shop(mb, kits, b)
		V7Venues.apply_arch_style_accents(self, mb, kits, LayoutV4.building_xf(b), b)
		V7Venues.spawn_trade_totem(self, LayoutV4.building_xf(b), b)


func _build_detailed_standard_shop(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	# V8 “一店一相”多色板真实建筑构型 + 代表性行业 1.9~2.15m 半敞开退进式明厨/悬伞/药柜前厅！
	var xf := LayoutV4.building_xf(b)
	var w := float(b["width"])
	var d := float(b["depth"])
	var hw := w * 0.5
	var hd := d * 0.5
	var bays := int(b.get("bays", 2))
	var floors := int(b.get("floors", 2))
	var tg := str(b.get("trade_group", LayoutV4.classify_trade_group(b)))
	var totem_i := int(b.get("trade_totem", 0))
	var role := str(b.get("role", "shop"))
	var has_rear := bool(b.get("has_rear_dock", false))

	# 1. 按 8 大业态分化建筑高度、屋瓦色板、墙体材质、柱色与前厅进深（彻底打破 46 栋齐平方盒子！）
	var f1_h := 4.65
	var f2_h := 3.75
	var f3_h := 3.40 if floors >= 3 else 0.0
	var roof_mat := "roof_tile"
	var body_wall_mat := "wall_plaster"
	var skirt_mat := "wall_brick"
	var gable_mat := "wall_plaster"
	var use_red_pillar := false
	var recess := 1.45
	var ridge_h := 1.55
	var lift_corners := false
	var has_corridor_2f := (bays >= 3)

	match tg:
		"eatery_steamer":
			f1_h = 4.65; f2_h = 3.65
			roof_mat = "roof_tile_warm_clay"
			body_wall_mat = "wall_plaster_warm"
			skirt_mat = "wall_qingzhuan"
			gable_mat = "wall_plaster_warm"
			use_red_pillar = true
			recess = 2.15 # 半敞开明厨/蒸笼/拉面退进式前厅！
			ridge_h = 1.48
			has_corridor_2f = (int(b.get("block", 1)) % 2 == 0)
		"tavern_wine":
			f1_h = 4.95; f2_h = 4.15
			roof_mat = "roof_tile_glaze_green"
			body_wall_mat = "wall_timber_board"
			skirt_mat = "stone_dark"
			gable_mat = "wall_timber_board"
			use_red_pillar = true
			recess = 1.75
			ridge_h = 1.98
			lift_corners = true
			has_corridor_2f = true
		"tea_bamboo":
			f1_h = 4.75; f2_h = 3.90
			roof_mat = "roof_tile_glaze_green"
			body_wall_mat = "wall_plaster"
			skirt_mat = "timber_bamboo_jade"
			gable_mat = "wall_plaster"
			use_red_pillar = false
			recess = 2.00 # 半敞开竹青茶席前厅
			ridge_h = 1.82
			lift_corners = true
			has_corridor_2f = true
		"cloth_umbrella":
			f1_h = 4.70; f2_h = 3.85
			roof_mat = "roof_tile"
			body_wall_mat = "wall_plaster"
			skirt_mat = "wall_brick"
			gable_mat = "wall_plaster"
			use_red_pillar = (totem_i == 5)
			recess = 2.00 # 半敞开悬伞/绸布陈列前厅
			ridge_h = 1.62
			has_corridor_2f = true
		"lantern_craft":
			f1_h = 4.75; f2_h = 3.85
			roof_mat = "roof_tile_warm_clay"
			body_wall_mat = "wall_plaster_warm"
			skirt_mat = "wall_brick"
			gable_mat = "wall_plaster_warm"
			use_red_pillar = true
			recess = 1.90
			ridge_h = 1.70
			lift_corners = (totem_i == 9)
			has_corridor_2f = true
		"book_medicine":
			f1_h = 4.75; f2_h = 4.05
			roof_mat = "roof_tile"
			body_wall_mat = "wall_qingzhuan" # 苏式青砖老字号立面！
			skirt_mat = "stone_dark"
			gable_mat = "wall_qingzhuan"
			use_red_pillar = (totem_i == 8)
			recess = 1.90 # 药堂百子药柜 / 书斋高书架透视前厅
			ridge_h = 1.75
			has_corridor_2f = (bays >= 3)
		"celadon_jade":
			f1_h = 4.85; f2_h = 4.00
			roof_mat = "roof_tile_glaze_green"
			body_wall_mat = "wall_plaster"
			skirt_mat = "celadon" # 天青釉陶裙墙极具辨识度！
			gable_mat = "wall_plaster"
			use_red_pillar = false
			recess = 1.90
			ridge_h = 1.85
			lift_corners = true
			has_corridor_2f = true
		"fish_harbor":
			f1_h = 4.55; f2_h = 3.55
			roof_mat = "roof_tile_warm_clay"
			body_wall_mat = "wall_timber_board"
			skirt_mat = "stone_tide"
			gable_mat = "wall_timber_board"
			use_red_pillar = false
			recess = 1.85
			ridge_h = 1.42
			has_corridor_2f = false
		_:
			f1_h = 4.65; f2_h = 3.75

	var total_h := f1_h + f2_h + f3_h
	var curb_h := 0.24
	var y2 := curb_h + f1_h
	var roof_y := curb_h + total_h
	b["_actual_f1_h"] = f1_h
	b["_actual_f2_h"] = f2_h
	b["_actual_roof_y"] = roof_y
	b["_actual_ridge_h"] = ridge_h

	# 2. 台基、业态色板裙墙与退进后主墙（半敞开前厅形成真实 1.85~2.15m 阴影纵深！）
	mb.begin("stone_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, curb_h * 0.5, 0.0)), Vector3(w, curb_h, d), 0.75)
	mb.begin(skirt_mat)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, curb_h + 0.52, -recess * 0.5)), Vector3(w - 0.10, 1.04, d - recess), 0.85)
	mb.begin(body_wall_mat)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, curb_h + 1.04 + (f1_h - 1.04) * 0.5, -recess * 0.5)),
		Vector3(w - 0.12, f1_h - 1.04, d - recess), 0.85)
	# 半敞开前厅左右侧壁与木地板，让前厅成为真实凹入空间！
	mb.begin("wood_floor" if tg != "fish_harbor" else "stone_wet")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, curb_h + 0.02, hd - recess * 0.5)), Vector3(w - 0.24, 0.06, recess), 0.9)
	mb.begin(body_wall_mat)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-hw + 0.18, curb_h + f1_h * 0.5, hd - recess * 0.5)), Vector3(0.28, f1_h, recess), 0.85)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(hw - 0.18, curb_h + f1_h * 0.5, hd - recess * 0.5)), Vector3(0.28, f1_h, recess), 0.85)

	# 3. 通高前廊立柱（已放尺至 4.45m + 顶接梁零悬空）+ 祥云木雕挂落
	var n_cols := maxi(2, bays + 1)
	var p_arr: Array = kits["pillars_red"] if use_red_pillar else kits["pillars_wood"]
	for i in range(n_cols):
		var px := lerpf(-hw + 0.36, hw - 0.36, float(i) / float(n_cols - 1))
		p_arr.append(xf * Transform3D(Basis.IDENTITY, Vector3(px, curb_h, hd - 0.24)))
		_add_col_box(_col_props, Vector3(0.32, f1_h, 0.32), (xf * Transform3D(Basis.IDENTITY, Vector3(px, curb_h + f1_h * 0.5, hd - 0.24))).origin, xf.basis)
	var n_eave := maxi(2, ceili(w / 2.2))
	for k in range(n_eave):
		var ex := lerpf(-hw + 1.0, hw - 1.0, float(k) / float(maxi(1, n_eave - 1)))
		(kits["cloud_carve"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(ex, y2 - 0.36, hd - 0.20)))

	# 4. 行业专属 1F 半敞开明厨/橱窗前厅 + 放尺 3.2×3.4m 格扇门
	var front_z := hd - recess + 0.12
	var porch_z := hd - recess * 0.48
	if tg == "eatery_steamer":
		# 暖色彩绸挑檐 + 半敞开木灶明档柜台（路过一眼看见蒸笼/面锅/热气！）+ 左侧放尺格扇门
		mb.begin("cloth_crimson" if totem_i % 2 == 0 else "cloth_ochre")
		mb.box(xf * Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(0.0, 3.88, hd + 0.65)), Vector3(w * 0.88, 0.10, 1.65), 1.0)
		(kits["open_counters"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.35, curb_h, porch_z)))
		_add_col_box(_col_props, Vector3(3.1, 1.05, 1.0), (xf * Transform3D(Basis.IDENTITY, Vector3(-1.35, curb_h + 0.52, porch_z))).origin, xf.basis)
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(hw - 2.2, curb_h, front_z)))
		_steamer_spots.append((xf * Transform3D(Basis.IDENTITY, Vector3(-1.35, curb_h + 1.55, porch_z))).origin)
	elif tg == "cloth_umbrella":
		# 彩绸雨棚 + 悬伞架(伞/风筝铺)或锦缎高匹架(布庄绣坊)外露前厅 + 格扇门
		mb.begin("cloth_indigo" if totem_i % 2 == 1 else "cloth_crimson")
		mb.box(xf * Transform3D(Basis(Vector3.RIGHT, 0.20), Vector3(0.0, 3.92, hd + 0.60)), Vector3(w * 0.86, 0.10, 1.55), 1.0)
		if totem_i in [5, 6]:
			(kits["umbrella_racks"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.2, curb_h + 1.10, hd + 0.10)))
		else:
			(kits["silk_racks"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h, porch_z)))
			_add_col_box(_col_props, Vector3(2.5, 2.3, 0.7), (xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h + 1.15, porch_z))).origin, xf.basis)
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(hw - 2.3, curb_h, front_z)))
	elif tg == "tea_bamboo":
		# 半敞开竹青茶座前厅（直接露出精致八仙茶桌与茶具）+ 格扇门
		(kits["tea_tables"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.5, curb_h, porch_z)))
		_add_col_box(_col_props, Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(-1.5, curb_h + 0.42, porch_z))).origin, xf.basis)
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(hw - 2.3, curb_h, front_z)))
		(kits["tea_flags"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-hw + 0.70, y2 + 0.15, hd + 0.22)))
	elif tg == "book_medicine":
		# 药堂透出百子药柜 / 书画铺透出高书架！
		if totem_i == 8:
			(kits["med_cabinets"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h, front_z + 0.35)))
			_add_col_box(_col_props, Vector3(2.8, 2.4, 0.65), (xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h + 1.2, front_z + 0.35))).origin, xf.basis)
		else:
			(kits["bookshelves"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h, front_z + 0.35)))
			_add_col_box(_col_props, Vector3(2.4, 2.5, 0.65), (xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h + 1.25, front_z + 0.35))).origin, xf.basis)
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(hw - 2.3, curb_h, front_z)))
	elif tg == "celadon_jade":
		(kits["celadon_shelves"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h, front_z + 0.35)))
		_add_col_box(_col_props, Vector3(2.4, 2.4, 0.60), (xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h + 1.2, front_z + 0.35))).origin, xf.basis)
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(hw - 2.3, curb_h, front_z)))
	elif tg == "lantern_craft":
		(kits["lantern_racks"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h, porch_z)))
		_add_col_box(_col_props, Vector3(2.5, 2.4, 0.60), (xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, curb_h + 1.2, porch_z))).origin, xf.basis)
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(hw - 2.3, curb_h, front_z)))
		for lx in [-hw * 0.42, 0.0, hw * 0.42]:
			_lantern_fish_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 3.85, hd - 0.05)))
	elif tg == "tavern_wine":
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.75, curb_h, front_z)))
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(1.75, curb_h, front_z)))
		(kits["planks_stack"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-hw + 0.9, curb_h, porch_z)))
		(kits["tea_flags"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(hw - 0.70, y2 + 0.25, hd + 0.25)))
	else:
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.7, curb_h, front_z)))
		(kits["geshan"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(1.7, curb_h, front_z)))

	# 5. 二楼主体 + 多色板腰带 + 放尺 1.85m 挑廊与格窗
	mb.begin(body_wall_mat)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y2 + f2_h * 0.5, 0.0)), Vector3(w - 0.08, f2_h, d), 0.85)
	mb.begin("celadon" if tg == "celadon_jade" else ("timber_bamboo_jade" if tg == "tea_bamboo" else "timber_dark"))
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y2 + 0.10, 0.0)), Vector3(w + 0.22, 0.24, d + 0.22))
	for px in [-hw + 0.22, hw - 0.22]:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(px, y2 + f2_h * 0.5, hd + 0.04)), Vector3(0.22, f2_h, 0.12))

	for k in range(n_eave):
		var ex := lerpf(-hw + 1.0, hw - 1.0, float(k) / float(maxi(1, n_eave - 1)))
		(kits["eaves"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(ex, y2 - 0.26, hd + 0.04)))

	if has_corridor_2f:
		var n_cor := maxi(2, int(round(w / 2.5)))
		for k in range(n_cor):
			var wx := lerpf(-hw + 1.35, hw - 1.35, float(k) / float(maxi(1, n_cor - 1)))
			(kits["corridors"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(wx, y2 + 0.04, hd + 0.02)))
			(kits["win_open"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(wx, y2 + 0.98, hd + 0.08)))
	else:
		for wx in [-w * 0.25, w * 0.25]:
			var warr: Array = kits["win_open"] if (tg in ["eatery_steamer", "lantern_craft"]) else kits["win_1bay"]
			warr.append(xf * Transform3D(Basis.IDENTITY, Vector3(wx, y2 + 0.98, hd + 0.08)))

	if tg == "cloth_umbrella":
		(kits["cloth_poles"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y2 + 1.95, hd + 0.85)))
	elif tg == "tea_bamboo":
		_tea_silhouettes.append({"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y2 + 0.45, hd + 0.45))).origin, "yaw": float(b["yaw"])})

	if floors >= 3:
		var y3 := y2 + f2_h
		var w3 := w * 0.88
		var d3 := d * 0.84
		mb.begin(body_wall_mat)
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y3 + f3_h * 0.5, 0.0)), Vector3(w3, f3_h, d3), 0.85)
		mb.begin("timber_dark")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y3 + 0.08, 0.0)), Vector3(w + 0.16, 0.20, d + 0.16))
		(kits["win_open"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y3 + 0.95, d3 * 0.5 + 0.08)))

	# 6. 多色板坡屋顶（青灰瓦 / 翠琉璃瓦 / 暖陶瓦）+ 酒楼彩绘额枋
	var rw := w * 0.92 if floors >= 3 else w + 0.65
	var rd := d * 0.88 if floors >= 3 else d + 0.75
	_emit_tiled_roof(mb, kits, xf, roof_y, rw, rd, ridge_h, lift_corners, roof_mat, gable_mat)
	if tg == "tavern_wine":
		(kits["caihui"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, roof_y - 0.36, rd * 0.5 - 0.35)))

	# 7. 抬高灯笼与店招（>= 3.70m，彻底高于室外相机眼高 2.64~3.50m，告别低矮俯视小人国感！）
	var lan_y := 3.75
	if tg in ["tavern_wine", "eatery_steamer", "cloth_umbrella"] or use_red_pillar:
		for lx in [-hw * 0.40, hw * 0.40]:
			_lantern_red_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, lan_y, hd + 0.10)))
	else:
		for lx in [-hw * 0.36, hw * 0.36]:
			_lantern_warm_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, lan_y, hd + 0.10)))

	if has_rear:
		mb.begin("timber_dark")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.55, -hd - 0.06)), Vector3(2.4, 2.8, 0.14))
		mb.begin("window_warm")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.65, -hd - 0.02)), Vector3(1.4, 1.6, 0.08))
		_lantern_warm_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, 3.45, -hd - 0.25)))

	_spawn_signboard(mb, xf, Vector3(0.0, 3.95, hd + 0.26), str(b["title"]))

	var bz := float(b["z"])
	var yaw_f := float(b["yaw"])
	var south_gx := -hw if yaw_f > 0.0 else hw
	var south_gyaw := -PI * 0.5 if yaw_f > 0.0 else PI * 0.5
	var north_gx := hw if yaw_f > 0.0 else -hw
	var north_gyaw := PI * 0.5 if yaw_f > 0.0 else -PI * 0.5
	var add_south_gable := (bz + hw > 400.0)
	var add_north_gable := (bz - hw < 168.0)
	for ca in LayoutV4.get_cross_alleys():
		if absf((bz + hw) - float(ca["z0"])) < 3.5:
			add_south_gable = true
		if absf((bz - hw) - float(ca["z1"])) < 3.5:
			add_north_gable = true
	if add_south_gable:
		(kits["win_1bay"] as Array).append(xf * Transform3D(Basis(Vector3.UP, south_gyaw), Vector3(south_gx + signf(south_gx) * 0.08, y2 + 0.95, 0.0)))
	if add_north_gable:
		(kits["win_1bay"] as Array).append(xf * Transform3D(Basis(Vector3.UP, north_gyaw), Vector3(north_gx + signf(north_gx) * 0.08, y2 + 0.95, 0.0)))

	_add_col_box(_col_world, Vector3(w, total_h, d - recess), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, curb_h + total_h * 0.5, -recess * 0.5))).origin, xf.basis)


func _build_walkable_tea_house_2f(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	# 【旗舰 B】松风茶楼 (16×14m, 2F: F1=5.4m / F2=4.4m)
	# V8 重构：彻底消灭 V5 畸形楼梯与 71m² 二楼镂空黑洞，落地 2.2m 双跑扶手明梯 + 100% 实心 2F + 2.2m 挑廊 + 评书雅座！
	var info := InteriorBuilder.build_standard_b_tier_2f_hall(self, mb, kits, b, {
		"f1_h": 5.40, "f2_h": 4.40, "door_w": 4.60, "door_h": 4.00,
		"has_rear_door": false, "has_front_balcony": true,
		"wall_mat": "wall_plaster", "lower_mat": "wall_brick",
		"roof_mat": "roof_tile_glaze_green", "rail_mat": "timber_bamboo_jade",
		"is_red_pillar": true, "max_arm": 3.6,
	})
	var xf: Transform3D = info["xf"]
	var hw: float = float(info["hw"])
	var hd: float = float(info["hd"])
	var y2: float = float(info["y2"])
	(kits["tea_flags"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-hw + 0.85, y2 + 0.35, hd + 0.30)))

	# 1F：4 组茶桌长凳 + 后墙博古屏风（全部 x <= +1.2，完全避开东侧扶手梯）
	for tx in [-5.2, -1.6]:
		for tz in [-2.8, 2.2]:
			(kits["tea_tables"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(tx, 0.12, tz)))
			_add_col_box(_col_props, Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(tx, 0.54, tz))).origin, xf.basis)
	(kits["screens"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.4, 0.12, -hd + 1.1)))
	_seat_spots.append({"id": "TEA_1F", "label": "松风茶楼首层茶席", "name": "松风茶楼首层茶席",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-5.2, 0.52, 3.3))).origin, "yaw": float(b.get("yaw", 0.0))})

	# 2F：评书醒木讲台 + 4 组临街品茗雅座 + 2.2m 挑廊观景席
	(kits["storyteller_desks"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.4, y2, -hd + 1.8)))
	_add_col_box(_col_props, Vector3(1.85, 1.16, 1.0), (xf * Transform3D(Basis.IDENTITY, Vector3(-3.4, y2 + 0.58, -hd + 1.8))).origin, xf.basis)
	(kits["screens"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.4, y2, -hd + 0.8)))
	for tx2 in [-5.2, -1.4]:
		for tz2 in [-1.2, 3.0]:
			(kits["tea_tables"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(tx2, y2, tz2)))
			_add_col_box(_col_props, Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(tx2, y2 + 0.42, tz2))).origin, xf.basis)
	_seat_spots.append({"id": "TEA_2F_BAL", "label": "松风茶楼二楼观街雅座", "name": "松风茶楼二楼雅座",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, y2 + 0.48, hd + 0.9))).origin, "yaw": float(b.get("yaw", 0.0))})
	_seat_spots.append({"id": "TEA_2F_STORY", "label": "松风茶楼二楼评书听茶座", "name": "松风茶楼二楼评书座",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-5.2, y2 + 0.48, 0.0))).origin, "yaw": float(b.get("yaw", 0.0)) + PI})
	_tea_silhouettes.append({"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-1.8, y2 + 0.06, hd + 0.5))).origin, "yaw": float(b.get("yaw", 0.0))})
	b["_actual_roof_y"] = float(info["total_h"])
	b["_actual_ridge_h"] = 2.45


func _build_walkable_tavern_3f(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	var xf := LayoutV4.building_xf(b)
	var w := float(b["width"])
	var d := float(b["depth"])
	var hw := w * 0.5
	var hd := d * 0.5
	var wt := 0.34
	var f1_h := 3.55
	var f2_h := 3.25
	var f3_h := 3.10

	mb.begin("shop_floor_wood")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.02, 0.0)), Vector3(w - 0.1, 0.06, d - 0.1), 0.9)

	_wall_part(mb, "timber_dark", xf, Vector3(0.0, f1_h * 0.5, -hd + wt * 0.5), Vector3(w, f1_h, wt))
	_wall_part(mb, "wall_plaster", xf, Vector3(-hw + wt * 0.5, f1_h * 0.5, 0.0), Vector3(wt, f1_h, d))
	_wall_part(mb, "wall_plaster", xf, Vector3(hw - wt * 0.5, f1_h * 0.5, 0.0), Vector3(wt, f1_h, d))
	var wing_w := maxf(1.0, (w - 3.4) * 0.5)
	_wall_part(mb, "timber_dark", xf, Vector3(-hw + wing_w * 0.5, f1_h * 0.5, hd - wt * 0.5), Vector3(wing_w, f1_h, wt))
	_wall_part(mb, "timber_dark", xf, Vector3(hw - wing_w * 0.5, f1_h * 0.5, hd - wt * 0.5), Vector3(wing_w, f1_h, wt))
	_wall_part(mb, "timber_red", xf, Vector3(0.0, 3.15, hd - wt * 0.5), Vector3(3.6, 0.80, wt))

	for px in [-hw + 0.35, -1.75, 1.75, hw - 0.35]:
		(kits["pillars_red"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(px, 0.02, hd + 0.35)))
	(kits["cloud_carve"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h - 0.45, hd + 0.35)))

	BazaarAssetKit.spawn_mesh(self, "prop_stall_tea_table", xf * Transform3D(Basis.IDENTITY, Vector3(-hw + 1.8, 0.05, 0.4)), 350.0, false, "Tav1FTable")
	_add_col_box(_col_props, Vector3(1.3, 0.78, 1.4), (xf * Transform3D(Basis.IDENTITY, Vector3(-hw + 1.8, 0.40, 0.4))).origin, xf.basis)
	_emit_climbable_switchback(mb, xf, hw, hd, wt, f1_h, 0.0)

	var bal_d := 1.05
	_wall_part(mb, "timber_warm", xf, Vector3(bal_d * 0.5, f1_h - 0.08, hd + bal_d * 0.5), Vector3(w + bal_d, 0.16, bal_d))
	_wall_part(mb, "timber_warm", xf, Vector3(hw + bal_d * 0.5, f1_h - 0.08, 0.0), Vector3(bal_d, 0.16, d))

	_wall_part(mb, "timber_dark", xf, Vector3(0.0, f1_h + f2_h * 0.5, -hd + wt * 0.5), Vector3(w, f2_h, wt))
	_wall_part(mb, "wall_plaster", xf, Vector3(-hw + wt * 0.5, f1_h + f2_h * 0.5, 0.0), Vector3(wt, f2_h, d))
	_wall_part(mb, "timber_dark", xf, Vector3(hw - wt * 0.5, f1_h + f2_h * 0.5, -hd * 0.5), Vector3(wt, f2_h, d * 0.45))
	var f2w_r := maxf(0.8, w - 5.2)
	_wall_part(mb, "timber_dark", xf, Vector3(-hw + f2w_r * 0.5, f1_h + f2_h * 0.5, hd - wt * 0.5), Vector3(f2w_r, f2_h, wt))
	_wall_part(mb, "timber_dark", xf, Vector3(0.0, f1_h + f2_h - 0.35, hd - wt * 0.5), Vector3(w, 0.70, wt))
	_emit_climbable_switchback(mb, xf, hw, hd, wt, f2_h, f1_h)

	var n_front := maxi(3, ceili(w / 2.0))
	for k in range(n_front):
		var rx := lerpf(-hw + 0.5, hw + 0.25, float(k) / float(n_front - 1))
		(kits["rails"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(rx, f1_h + 0.02, hd + bal_d - 0.10)))
		(kits["eaves"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(rx, f1_h - 0.25, hd + 0.02)))
	for k in range(3):
		var rz := lerpf(-hd + 1.2, hd - 0.4, float(k) / 2.0)
		(kits["rails"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(hw + bal_d - 0.10, f1_h + 0.02, rz)))
	_add_col_box(_col_world, Vector3(w + bal_d, 0.95, 0.18), (xf * Transform3D(Basis.IDENTITY, Vector3(bal_d * 0.5, f1_h + 0.48, hd + bal_d - 0.10))).origin, xf.basis)
	_add_col_box(_col_world, Vector3(0.18, 0.95, d + bal_d), (xf * Transform3D(Basis.IDENTITY, Vector3(hw + bal_d - 0.10, f1_h + 0.48, bal_d * 0.5))).origin, xf.basis)

	var y3 := f1_h + f2_h
	var w3 := w * 0.88
	var d3 := d * 0.84
	_wall_part(mb, "timber_dark", xf, Vector3(0.0, y3 + f3_h * 0.5, -d3 * 0.5 + wt * 0.5), Vector3(w3, f3_h, wt))
	_wall_part(mb, "timber_dark", xf, Vector3(-w3 * 0.5 + wt * 0.5, y3 + f3_h * 0.5, 0.0), Vector3(wt, f3_h, d3))
	_wall_part(mb, "timber_dark", xf, Vector3(0.0, y3 + f3_h - 0.30, d3 * 0.5 - wt * 0.5), Vector3(w3, 0.60, wt))
	for px in [-w3 * 0.42, 0.0, w3 * 0.42]:
		(kits["pillars_wood"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(px, y3, d3 * 0.5 - 0.15)))
		(kits["rails"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(px, y3 + 0.02, hd - 0.10)))
		(kits["eaves"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(px, y3 - 0.22, hd + 0.02)))
		(kits["caihui"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(px, y3 + f3_h - 0.36, d3 * 0.5)))
	_add_col_box(_col_world, Vector3(w, 0.95, 0.18), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y3 + 0.48, hd - 0.10))).origin, xf.basis)
	_seat_spots.append({"name": "望潮酒楼二楼看戏座", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(hw + 0.45, f1_h + 0.05, hd - 0.4))).origin, "yaw": float(b["yaw"])})
	_seat_spots.append({"name": "望潮酒楼三楼观海座", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y3 + 0.05, d3 * 0.5 + 0.3))).origin, "yaw": float(b["yaw"])})
	_tea_silhouettes.append({"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(hw + 0.45, f1_h + 0.05, hd - 1.2))).origin, "yaw": wrapf(float(b["yaw"]) + PI * 0.5, -PI, PI)})

	var roof_y := y3 + f3_h
	mb.begin("timber_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, roof_y - 0.08, 0.0)), Vector3(w3 + 0.4, 0.18, d3 + 0.4))
	_emit_tiled_roof(mb, kits, xf, roof_y, w3 + 1.0, d3 + 1.2, 1.90, true)

	for lx in [-hw * 0.58, -1.6, 1.6, hw * 0.58]:
		_lantern_red_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 2.75, hd + 0.45)))
	_lantern_red_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(hw + 0.5, f1_h + 2.4, 0.8)))
	_spawn_signboard(mb, xf, Vector3(0.0, 3.28, hd + 0.48), str(b["title"]))
	_interactive_doors.append({"role": "tavern_3f_corner", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, hd + 0.5))).origin})


func _build_walkable_cloth_shop_2f(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	var xf := LayoutV4.building_xf(b)
	_build_walkable_simple_2f(mb, kits, xf, b, true)
	(kits["cloth_poles"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.2, 5.15, float(b["depth"]) * 0.5 + 0.08)))
	BazaarAssetKit.spawn_mesh(self, "prop_stall_cloth", xf * Transform3D(Basis.IDENTITY, Vector3(-1.5, 0.05, 0.6)), 350.0, false, "SilkFloorRack")
	_add_col_box(_col_props, Vector3(1.5, 0.9, 0.8), (xf * Transform3D(Basis.IDENTITY, Vector3(-1.5, 0.45, 0.6))).origin, xf.basis)
	_interactive_doors.append({"role": "silk_shop_2f", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, float(b["depth"]) * 0.5 + 0.5))).origin})


func _build_walkable_lantern_shop_2f(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	var xf := LayoutV4.building_xf(b)
	_build_walkable_simple_2f(mb, kits, xf, b, false)
	var hd := float(b["depth"]) * 0.5
	mb.begin("timber_old")
	for px in [-3.2, 3.2]:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(px, 3.30, hd + 0.82)), Vector3(0.08, 0.08, 1.80))
	for lx in [-4.2, -2.5, -0.8, 0.8, 2.5, 4.2]:
		_lantern_fish_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 2.85, hd + 0.30)))
		_lantern_rabbit_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx * 0.88, 2.40, hd + 0.65)))
		_lantern_warm_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx * 0.78, 5.95, hd + 0.55)))
	for lz in [hd + 1.05, hd + 1.55]:
		_lantern_fish_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.2, 2.96, lz)))
		_lantern_warm_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(3.2, 2.96, lz)))
	_interactive_doors.append({"role": "lantern_shop_2f", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, hd + 0.5))).origin})


func _build_walkable_workshop_keepsake_hall(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	# 【旗舰 B】百工藏珍大作坊 (16×18m, 2F: F1=5.6m / F2=4.6m)
	# V8 重构：拆除假 2F 实心盒，新建东侧 2.2m 双跑扶手明梯通 2F「沧溟风物藏珍阁」，
	# 1F 完整保留 8 座汉白玉藏珍展台（真汉白玉材质，避开东侧楼梯井留宽敞展道）！
	var info := InteriorBuilder.build_standard_b_tier_2f_hall(self, mb, kits, b, {
		"f1_h": 5.60, "f2_h": 4.60, "door_w": 5.00, "door_h": 4.00,
		"has_rear_door": false, "has_front_balcony": true,
		"wall_mat": "wall_plaster", "lower_mat": "wall_qingzhuan",
		"floor1_mat": "stone_plaza", "floor2_mat": "wood_floor",
		"roof_mat": "roof_tile", "rail_mat": "timber_cedar",
		"is_red_pillar": true, "max_arm": 3.8,
	})
	var xf: Transform3D = info["xf"]
	var hd: float = float(info["hd"])
	var y2: float = float(info["y2"])

	# 1F：8 座分层汉白玉精工展台（两列排布在 x=-5.6 与 x=-0.2，中间留 4.0m 展厅正道且完全避开东侧扶手梯 x>=+2.6！）
	_keepsake_pedestals = 0
	for ki in range(KEEPSAKE_IDS.size()):
		var kid: String = KEEPSAKE_IDS[ki]
		var col_i := ki % 4
		var px := -5.6 if ki < 4 else -0.4
		var pz := lerpf(-6.0, 4.2, float(col_i) / 3.0)
		var ped_xf := xf * Transform3D(Basis.IDENTITY, Vector3(px, 0.12, pz))
		mb.begin("plaster_white")
		mb.box(ped_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.15, 0.0)), Vector3(1.24, 0.30, 1.24))
		mb.box(ped_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.65, 0.0)), Vector3(0.86, 0.72, 0.86))
		mb.begin("gold_bronze")
		mb.box(ped_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.03, 0.0)), Vector3(0.78, 0.06, 0.78))
		_add_col_box(_col_props, Vector3(1.20, 1.08, 1.20), (ped_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.54, 0.0))).origin, xf.basis)

		var k_node := Node3D.new()
		k_node.name = "KeepsakeArtifact_" + kid
		k_node.transform = ped_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.08, 0.0))
		k_node.visible = false
		var kmb := BazaarMats.BazaarMeshLib.new()
		kmb.begin("gold_bronze" if (ki % 2 == 0) else "celadon")
		kmb.cylinder(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.44, 0.0), 0.19, 10, true)
		kmb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.50, 0.0)), Vector3(0.24, 0.16, 0.24))
		var kmi := MeshInstance3D.new()
		kmi.mesh = kmb.build(mats)
		kmi.layers = LAYER_CAMERA_IGNORE
		BazaarMats.tag_mesh(kmi, 105.0, false)
		k_node.add_child(kmi)
		add_child(k_node)
		_keepsake_nodes[kid] = k_node
		_keepsake_pedestals += 1

	# 2F「沧溟风物藏珍阁」：高书架 + 青瓷博古架 + 屏风 + 藏珍卷轴御案（[E] 翻阅全坊繁华志）
	(kits["bookshelves"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-5.2, y2, -hd + 1.0)))
	(kits["celadon_shelves"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.8, y2, -hd + 1.0)))
	(kits["screens"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-6.4, y2, 0.5)))
	(kits["storyteller_desks"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2, 0.8)))
	_add_col_box(_col_props, Vector3(1.85, 1.16, 1.0), (xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2 + 0.58, 0.8))).origin, xf.basis)
	(kits["tea_tables"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2, 4.8)))
	_seat_spots.append({"id": "BG_2F", "label": "藏珍阁二层阅志席", "name": "藏珍阁二层阅志席",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2 + 0.48, 6.0))).origin, "yaw": float(b.get("yaw", 0.0))})
	_interactive_doors.append({"role": "baigong_chronicle_2f", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2, 1.8))).origin})
	b["_actual_roof_y"] = float(info["total_h"])
	b["_actual_ridge_h"] = 2.45


func _build_walkable_simple_2f(mb: MeshLib, kits: Dictionary, xf: Transform3D, b: Dictionary, is_cloth: bool) -> void:
	var w := float(b["width"])
	var d := float(b["depth"])
	var hw := w * 0.5
	var hd := d * 0.5
	var wt := 0.34
	var f1_h := 3.55
	var f2_h := 3.15

	mb.begin("shop_floor_wood")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.02, 0.0)), Vector3(w - 0.1, 0.06, d - 0.1), 0.9)
	_wall_part(mb, "wall_plaster", xf, Vector3(0.0, f1_h * 0.5, -hd + wt * 0.5), Vector3(w, f1_h, wt))
	_wall_part(mb, "wall_plaster", xf, Vector3(-hw + wt * 0.5, f1_h * 0.5, 0.0), Vector3(wt, f1_h, d))
	_wall_part(mb, "wall_plaster", xf, Vector3(hw - wt * 0.5, f1_h * 0.5, 0.0), Vector3(wt, f1_h, d))
	var wing_w := maxf(1.0, (w - 3.2) * 0.5)
	_wall_part(mb, "wall_plaster", xf, Vector3(-hw + wing_w * 0.5, f1_h * 0.5, hd - wt * 0.5), Vector3(wing_w, f1_h, wt))
	_wall_part(mb, "wall_plaster", xf, Vector3(hw - wing_w * 0.5, f1_h * 0.5, hd - wt * 0.5), Vector3(wing_w, f1_h, wt))
	_wall_part(mb, "timber_red", xf, Vector3(0.0, 3.15, hd - wt * 0.5), Vector3(3.4, 0.80, wt))
	for px in [-hw + 0.35, -1.65, 1.65, hw - 0.35]:
		(kits["pillars_red"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(px, 0.02, hd + 0.32)))
	(kits["cloud_carve"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h - 0.45, hd + 0.32)))

	_emit_climbable_switchback(mb, xf, hw, hd, wt, f1_h, 0.0)

	var bal_d := 1.05
	_wall_part(mb, "timber_warm", xf, Vector3(0.0, f1_h - 0.08, hd + bal_d * 0.5), Vector3(w - 0.08, 0.16, bal_d))
	_wall_part(mb, "wall_plaster", xf, Vector3(0.0, f1_h + f2_h * 0.5, -hd + wt * 0.5), Vector3(w, f2_h, wt))
	_wall_part(mb, "wall_plaster", xf, Vector3(-hw + wt * 0.5, f1_h + f2_h * 0.5, 0.0), Vector3(wt, f2_h, d))
	_wall_part(mb, "wall_plaster", xf, Vector3(hw - wt * 0.5, f1_h + f2_h * 0.5, 0.0), Vector3(wt, f2_h, d))
	var f2w := maxf(0.9, (w - 4.4) * 0.5)
	_wall_part(mb, "wall_plaster", xf, Vector3(-hw + f2w * 0.5, f1_h + f2_h * 0.5, hd - wt * 0.5), Vector3(f2w, f2_h, wt))
	_wall_part(mb, "wall_plaster", xf, Vector3(hw - f2w * 0.5, f1_h + f2_h * 0.5, hd - wt * 0.5), Vector3(f2w, f2_h, wt))
	_wall_part(mb, "timber_dark", xf, Vector3(0.0, f1_h + f2_h - 0.35, hd - wt * 0.5), Vector3(4.6, 0.70, wt))

	var n_eave := maxi(3, ceili(w / 2.0))
	for k in range(n_eave):
		var rx := lerpf(-hw + 1.0, hw - 1.0, float(k) / float(n_eave - 1))
		(kits["rails"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(rx, f1_h + 0.02, hd + bal_d - 0.10)))
		(kits["eaves"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(rx, f1_h - 0.25, hd + 0.02)))
	(kits["win_open"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-hw + 1.25, f1_h + 0.88, hd + 0.08)))
	(kits["win_open"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(hw - 1.25, f1_h + 0.88, hd + 0.08)))
	_add_col_box(_col_world, Vector3(w, 0.95, 0.16), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h + 0.48, hd + bal_d - 0.10))).origin, xf.basis)
	_add_col_box(_col_world, Vector3(0.16, 0.95, bal_d), (xf * Transform3D(Basis.IDENTITY, Vector3(-hw + 0.1, f1_h + 0.48, hd + bal_d * 0.5))).origin, xf.basis)
	_add_col_box(_col_world, Vector3(0.16, 0.95, bal_d), (xf * Transform3D(Basis.IDENTITY, Vector3(hw - 0.1, f1_h + 0.48, hd + bal_d * 0.5))).origin, xf.basis)

	var roof_y := f1_h + f2_h
	mb.begin("timber_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, roof_y - 0.08, 0.0)), Vector3(w, 0.16, d))
	_emit_tiled_roof(mb, kits, xf, roof_y, w + 0.7, d + 1.1, 1.50, not is_cloth)
	_spawn_signboard(mb, xf, Vector3(0.0, 3.25, hd + 0.45), str(b["title"]))


func _emit_climbable_switchback(mb: MeshLib, xf: Transform3D, hw: float, hd: float, wt: float, floor_h: float, base_y: float) -> void:
	var f1_x := hw - 1.12
	var stair_w := 1.45
	var mid_y := base_y + floor_h * 0.5
	var top_y := base_y + floor_h
	_emit_climbable_stair(mb, xf, Vector3(f1_x, base_y, 1.4), Vector3(f1_x, mid_y, -2.5), stair_w, 10)
	var lx0 := -0.45
	var lx1 := hw - wt
	_wall_part(mb, "shop_floor_wood", xf, Vector3((lx0 + lx1) * 0.5, mid_y - 0.06, -3.15), Vector3(lx1 - lx0, 0.16, 1.30))
	_emit_climbable_stair(mb, xf, Vector3(0.32, mid_y, -2.5), Vector3(0.32, top_y, 1.4), stair_w, 10)

	var west_slab_w := hw - 0.45
	_wall_part(mb, "shop_floor_wood", xf, Vector3(-hw + west_slab_w * 0.5, top_y - 0.08, 0.0), Vector3(west_slab_w, 0.18, hd * 2.0))
	var front_d := hd - 1.4
	_wall_part(mb, "shop_floor_wood", xf, Vector3((-0.45 + hw) * 0.5, top_y - 0.08, 1.4 + front_d * 0.5), Vector3(hw + 0.45, 0.18, front_d))
	_wall_part(mb, "timber_old", xf, Vector3(-0.45, top_y + 0.46, -1.2), Vector3(0.12, 0.92, 4.6))


func _emit_climbable_stair(mb: MeshLib, xf: Transform3D, p0_loc: Vector3, p1_loc: Vector3, width: float, steps: int) -> void:
	var p0 := (xf * Transform3D(Basis.IDENTITY, p0_loc)).origin
	var p1 := (xf * Transform3D(Basis.IDENTITY, p1_loc)).origin
	var delta := p1 - p0
	var length := delta.length()
	if length < 0.05:
		return
	var dir := delta / length
	var yaw := atan2(-dir.x, -dir.z)
	var pitch := asin(clampf(dir.y, -0.8, 0.8))
	var ramp_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	# 零微坎数学对齐：厚 0.22m 的斜面沿自身法线 -Y 下沉半厚并下压 4mm，确保顶部前缘顶面 Y 严格 <= p1.y
	var ramp_t := 0.22
	var ramp_center := (p0 + p1) * 0.5 - ramp_basis.y * (ramp_t * 0.5) - Vector3.UP * 0.004
	_add_col_box(_col_world, Vector3(width, ramp_t, length), ramp_center, ramp_basis)
	mb.begin("timber_warm")
	for i in range(steps):
		var t := (float(i) + 0.5) / float(steps)
		var tp := p0_loc.lerp(p1_loc, t)
		var step_d := Vector2(delta.x, delta.z).length() / float(steps) + 0.08
		var step_h := absf(delta.y) / float(steps) + 0.06
		mb.box(xf * Transform3D(Basis.IDENTITY, tp - Vector3(0.0, step_h * 0.42, 0.0)), Vector3(width, step_h, step_d), 0.9)


func v7_wall(mb: MeshLib, mat_key: String, xf: Transform3D, loc: Vector3, sz: Vector3) -> void:
	_wall_part(mb, mat_key, xf, loc, sz)


func v7_wall_ci(mb: MeshLib, mat_key: String, xf: Transform3D, loc: Vector3, sz: Vector3) -> void:
	_wall_part_cam_ignore(mb, mat_key, xf, loc, sz)


func v7_col_world(sz: Vector3, pos: Vector3, basis: Basis) -> void:
	_add_col_box(_col_world, sz, pos, basis)


func v7_col_props(sz: Vector3, pos: Vector3, basis: Basis) -> void:
	_add_col_box(_col_props, sz, pos, basis)


func v7_roof(mb: MeshLib, kits: Dictionary, xf: Transform3D, top_y: float, w: float, d: float, overhang_h: float, is_vermilion: bool) -> void:
	_emit_tiled_roof(mb, kits, xf, top_y, w, d, overhang_h, is_vermilion, "roof_tile", "wall_plaster")


func v7_roof_mat(mb: MeshLib, kits: Dictionary, xf: Transform3D, top_y: float, w: float, d: float, overhang_h: float, is_vermilion: bool, roof_mat: String = "roof_tile", gable_mat: String = "wall_plaster") -> void:
	_emit_tiled_roof(mb, kits, xf, top_y, w, d, overhang_h, is_vermilion, roof_mat, gable_mat)


func v7_stair(mb: MeshLib, xf: Transform3D, p0_loc: Vector3, p1_loc: Vector3, width: float, steps: int) -> void:
	_emit_climbable_stair(mb, xf, p0_loc, p1_loc, width, steps)


func v7_sign(mb: MeshLib, xf: Transform3D, loc: Vector3, plaque: String) -> void:
	_spawn_signboard(mb, xf, loc, plaque)


func v7_pillar(kits: Dictionary, is_vermilion: bool, xf: Transform3D) -> void:
	var key := "pillars_red" if is_vermilion else "pillars_wood"
	if kits.has(key):
		(kits[key] as Array).append(xf)


func v7_register_indoor(bid: String, title: String, center: Vector3, size: Vector3, yaw: float, max_arm: float = 3.6) -> void:
	_v7_indoor_zones.append({"id": bid, "title": title, "center": center, "size": size, "yaw": yaw, "max_arm": max_arm})


func v7_register_seat(sid: String, label: String, pos: Vector3, yaw: float) -> void:
	_seat_spots.append({"id": sid, "label": label, "pos": pos, "yaw": yaw})


func v7_register_steamer(pos: Vector3) -> void:
	_steamer_spots.append(pos)


func v7_register_lantern(kind: String, xf: Transform3D) -> void:
	match kind:
		"red": _lantern_red_xfs.append(xf)
		"fish": _lantern_fish_xfs.append(xf)
		"rabbit": _lantern_rabbit_xfs.append(xf)
		_: _lantern_warm_xfs.append(xf)


func v7_register_door(role: String, pos: Vector3) -> void:
	_interactive_doors.append({"role": role, "pos": pos})


func get_indoor_zones() -> Array[Dictionary]:
	return _v7_indoor_zones


func get_lantern_custom_table_pos() -> Vector3:
	return _v7_lantern_custom_pos


func get_interactive_doors() -> Array[Dictionary]:
	return _interactive_doors


func _emit_tiled_roof(
	mb: MeshLib, kits: Dictionary, xf: Transform3D,
	roof_y: float, w: float, d: float, ridge_h: float, lift_corners: bool,
	roof_mat: String = "roof_tile", gable_mat: String = "wall_plaster"
) -> void:
	var slope_run := d * 0.52
	var pitch := atan2(ridge_h, slope_run * 0.92)
	var slope_len := hypot(slope_run, ridge_h) + 0.18

	mb.begin(roof_mat)
	var bf := Basis(Vector3.RIGHT, pitch)
	var bb := Basis(Vector3.RIGHT, -pitch)
	mb.box(xf * Transform3D(bf, Vector3(0.0, roof_y + ridge_h * 0.48, d * 0.25)), Vector3(w, 0.18, slope_len), 0.9)
	mb.box(xf * Transform3D(bb, Vector3(0.0, roof_y + ridge_h * 0.48, -d * 0.25)), Vector3(w, 0.18, slope_len), 0.9)

	# Dense cylindrical 筒瓦 tile ribs + circular 瓦当 discs along eave lip!
	var n_ribs := maxi(8, int(floor(w / 0.38)))
	for ri in range(n_ribs):
		var rx := lerpf(-w * 0.46, w * 0.46, float(ri) / float(n_ribs - 1))
		mb.begin(roof_mat)
		mb.box(xf * Transform3D(bf, Vector3(rx, roof_y + ridge_h * 0.48 + 0.10, d * 0.25)), Vector3(0.11, 0.09, slope_len + 0.05), 0.9)
		mb.box(xf * Transform3D(bb, Vector3(rx, roof_y + ridge_h * 0.48 + 0.10, -d * 0.25)), Vector3(0.11, 0.09, slope_len + 0.05), 0.9)
		# Wadang eave-end cap disc + drip tip at front eave
		mb.begin("stone_plinth")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(rx, roof_y + 0.05, d * 0.5 + 0.08)), Vector3(0.13, 0.13, 0.06))

	# Exposed square wooden rafter ends (椽头) jutting under front eave!
	mb.begin("timber_old")
	for ki in range(n_ribs):
		var rx := lerpf(-w * 0.44, w * 0.44, float(ki) / float(n_ribs - 1))
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(rx, roof_y - 0.06, d * 0.5 + 0.08)), Vector3(0.08, 0.10, 0.50), 0.9)

	mb.begin(gable_mat)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, roof_y + ridge_h * 0.36, 0.0)), Vector3(w - 0.55, ridge_h * 0.72, d * 0.44), 0.85)
	mb.begin("timber_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, roof_y + ridge_h + 0.06, 0.0)), Vector3(w + 0.18, 0.22, 0.28), 0.9)

	var ox := maxf(1.0, w * 0.5 - 0.65)
	var oz := maxf(1.0, d * 0.5 - 0.65)
	if lift_corners:
		var sc := Basis.IDENTITY.scaled(Vector3.ONE * 0.88)
		(kits["corners"] as Array).append(xf * Transform3D(sc, Vector3(ox, roof_y - 0.12, oz)))
		(kits["corners"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5) * sc, Vector3(ox, roof_y - 0.12, -oz)))
		(kits["corners"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI) * sc, Vector3(-ox, roof_y - 0.12, -oz)))
		(kits["corners"] as Array).append(xf * Transform3D(Basis(Vector3.UP, -PI * 0.5) * sc, Vector3(-ox, roof_y - 0.12, oz)))
	else:
		(kits["ridges"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-w * 0.46, roof_y + ridge_h + 0.12, 0.0)))
		(kits["ridges"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI), Vector3(w * 0.46, roof_y + ridge_h + 0.12, 0.0)))


func _build_all_stalls(_mb: MeshLib, _kits: Dictionary) -> void:
	var stall_xfs := {
		"steamer": [] as Array[Transform3D],
		"sugar": [] as Array[Transform3D],
		"yuanxiao": [] as Array[Transform3D],
		"sachet": [] as Array[Transform3D],
		"lantern": [] as Array[Transform3D],
		"umbrella": [] as Array[Transform3D],
		"bamboo": [] as Array[Transform3D],
		"cloth_stall": [] as Array[Transform3D],
		"fish": [] as Array[Transform3D],
		"tea": [] as Array[Transform3D],
	}
	for st_var in LayoutV4.get_stalls():
		var st := st_var as Dictionary
		_total_stalls += 1
		if bool(st.get("mobile", false)):
			continue
		var xf := LayoutV4.stall_xf(st)
		var kind := str(st.get("kind", "steamer"))

		match kind:
			"steamer":
				(stall_xfs["steamer"] as Array[Transform3D]).append(xf)
				_steamer_spots.append((xf * Transform3D(Basis.IDENTITY, Vector3(-0.36, 1.94, 0.0))).origin)
				_add_col_box(_col_props, Vector3(2.2, 0.95, 1.0), (xf * Transform3D(Basis.IDENTITY, Vector3(0.15, 0.48, 0.0))).origin, xf.basis)
			"sugar":
				(stall_xfs["sugar"] as Array[Transform3D]).append(xf)
				_sugar_spots.append(xf.origin)
				_add_col_box(_col_props, Vector3(1.5, 0.90, 0.85), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.45, 0.0))).origin, xf.basis)
			"yuanxiao":
				(stall_xfs["yuanxiao"] as Array[Transform3D]).append(xf)
				_yuanxiao_spots.append(xf.origin)
				_steamer_spots.append((xf * Transform3D(Basis.IDENTITY, Vector3(-0.56, 1.24, 0.0))).origin)
				_add_col_box(_col_props, Vector3(2.1, 0.92, 0.95), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.46, 0.0))).origin, xf.basis)
			"sachet":
				(stall_xfs["sachet"] as Array[Transform3D]).append(xf)
				_sachet_spots.append({"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-0.28, 0.05, -0.62))).origin, "yaw": float(st["yaw"])})
				_add_col_box(_col_props, Vector3(1.4, 0.82, 0.8), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.41, 0.0))).origin, xf.basis)
			"lantern":
				(stall_xfs["lantern"] as Array[Transform3D]).append(xf)
				_lantern_rack_spots.append(xf.origin)
				_lantern_warm_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.55, 0.3)))
				_lantern_rabbit_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(0.45, 1.45, 0.25)))
				_add_col_box(_col_props, Vector3(1.85, 0.85, 0.9), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.0))).origin, xf.basis)
			"umbrella":
				(stall_xfs["umbrella"] as Array[Transform3D]).append(xf)
				_add_col_box(_col_props, Vector3(1.5, 0.80, 0.8), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.40, 0.0))).origin, xf.basis)
			"bamboo":
				(stall_xfs["bamboo"] as Array[Transform3D]).append(xf)
				_add_col_box(_col_props, Vector3(1.65, 0.75, 0.9), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.38, 0.0))).origin, xf.basis)
			"cloth_stall":
				(stall_xfs["cloth_stall"] as Array[Transform3D]).append(xf)
				_add_col_box(_col_props, Vector3(1.55, 0.85, 0.85), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.0))).origin, xf.basis)
			"fish":
				(stall_xfs["fish"] as Array[Transform3D]).append(xf)
				(stall_xfs["fish"] as Array[Transform3D]).append(xf * Transform3D(Basis(Vector3.UP, 0.35), Vector3(0.95, 0.0, 0.15)))
				_add_col_box(_col_props, Vector3(1.6, 0.65, 0.8), (xf * Transform3D(Basis.IDENTITY, Vector3(0.45, 0.32, 0.0))).origin, xf.basis)
			"ramen":
				(stall_xfs["yuanxiao"] as Array[Transform3D]).append(xf)
				_steamer_spots.append((xf * Transform3D(Basis.IDENTITY, Vector3(-0.4, 1.30, 0.0))).origin)
				_add_col_box(_col_props, Vector3(2.1, 0.92, 0.95), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.46, 0.0))).origin, xf.basis)
			"kite", "fan":
				(stall_xfs["umbrella"] as Array[Transform3D]).append(xf)
				_add_col_box(_col_props, Vector3(1.5, 0.85, 0.85), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.0))).origin, xf.basis)
			"celadon":
				(_kits["celadon_shelves"] as Array).append(xf)
				_add_col_box(_col_props, Vector3(2.4, 2.2, 0.65), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.10, 0.0))).origin, xf.basis)
			"apothecary":
				(_kits["med_cabinets"] as Array).append(xf)
				_add_col_box(_col_props, Vector3(2.6, 2.2, 0.70), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.10, 0.0))).origin, xf.basis)
			"bookstore", "painting":
				(_kits["bookshelves"] as Array).append(xf)
				_add_col_box(_col_props, Vector3(2.3, 2.2, 0.65), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.10, 0.0))).origin, xf.basis)
			"cosmetics":
				(stall_xfs["sachet"] as Array[Transform3D]).append(xf)
				_add_col_box(_col_props, Vector3(1.4, 0.82, 0.8), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.41, 0.0))).origin, xf.basis)
			"music":
				(stall_xfs["bamboo"] as Array[Transform3D]).append(xf)
				_add_col_box(_col_props, Vector3(1.65, 0.85, 0.9), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.0))).origin, xf.basis)
			_:
				(stall_xfs["tea"] as Array[Transform3D]).append(xf)
				_add_col_box(_col_props, Vector3(1.35, 0.78, 1.4), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.39, 0.0))).origin, xf.basis)
				_seat_spots.append({"name": "临街茶座", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.64))).origin, "yaw": float(st["yaw"])})
	BazaarAssetKit.spawn_multimesh(self, "prop_stall_steamer", stall_xfs["steamer"], 350.0, false, "StallSteamMM")
	BazaarAssetKit.spawn_multimesh(self, "prop_stall_sugar", stall_xfs["sugar"], 350.0, false, "StallSugarMM")
	BazaarAssetKit.spawn_multimesh(self, "prop_stall_yuanxiao", stall_xfs["yuanxiao"], 350.0, false, "StallYuanxiaoMM")
	BazaarAssetKit.spawn_multimesh(self, "prop_stall_sachet", stall_xfs["sachet"], 350.0, false, "StallSachetMM")
	BazaarAssetKit.spawn_multimesh(self, "prop_stall_lantern_rack", stall_xfs["lantern"], 380.0, false, "StallLanternMM")
	BazaarAssetKit.spawn_multimesh(self, "prop_stall_umbrella", stall_xfs["umbrella"], 350.0, false, "StallUmbrellaMM")
	BazaarAssetKit.spawn_multimesh(self, "prop_stall_bamboo_craft", stall_xfs["bamboo"], 350.0, false, "StallBambooMM")
	BazaarAssetKit.spawn_multimesh(self, "prop_stall_cloth", stall_xfs["cloth_stall"], 350.0, false, "StallClothMM")
	BazaarAssetKit.spawn_multimesh(self, "prop_fish_baskets", stall_xfs["fish"], 220.0, false, "StallFishMM")
	BazaarAssetKit.spawn_multimesh(self, "prop_stall_tea_table", stall_xfs["tea"], 350.0, false, "StallTeaMM")


func _spawn_signboard(_mb: MeshLib, xf: Transform3D, loc: Vector3, plaque: String) -> void:
	var w_sign := clampf(1.6 + float(plaque.length()) * 0.16, 2.0, 3.8)
	var snode := Node3D.new()
	snode.name = "Signboard_" + plaque
	snode.transform = xf * Transform3D(Basis.IDENTITY, loc)
	add_child(snode)
	_signboard_nodes.append(snode)

	var smb := BazaarMats.BazaarMeshLib.new()
	smb.begin("timber_dark")
	smb.box(Transform3D.IDENTITY, Vector3(w_sign, 0.56, 0.12))
	smb.begin("gold_bronze")
	smb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.29, 0.0)), Vector3(w_sign + 0.06, 0.06, 0.14))
	smb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.29, 0.0)), Vector3(w_sign + 0.06, 0.06, 0.14))
	var smi := MeshInstance3D.new()
	smi.mesh = smb.build(mats)
	BazaarMats.tag_mesh(smi, 180.0, false)
	snode.add_child(smi)

	var lbl := Label3D.new()
	lbl.text = plaque
	lbl.font_size = 44
	lbl.pixel_size = 0.0054
	lbl.modulate = Color("#eed39c")
	lbl.shaded = true
	lbl.outline_modulate = Color("#24140d")
	lbl.outline_size = 6
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.position = Vector3(0.0, 0.0, 0.08)
	lbl.visibility_range_end = 90.0
	snode.add_child(lbl)


func set_signboards_visible(vis: bool) -> void:
	for sn in _signboard_nodes:
		if is_instance_valid(sn):
			sn.visible = vis


func _wall_part(mb: MeshLib, mat_key: String, xf: Transform3D, loc: Vector3, sz: Vector3) -> void:
	mb.begin(mat_key)
	mb.box(xf * Transform3D(Basis.IDENTITY, loc), sz, 0.85)
	_add_col_box(_col_world, sz, (xf * Transform3D(Basis.IDENTITY, loc)).origin, xf.basis)


func _add_col_box(body: StaticBody3D, sz: Vector3, pos: Vector3, basis: Basis) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	cs.shape = bx
	cs.transform = Transform3D(basis, pos)
	body.add_child(cs)


func get_steamer_spots() -> Array[Vector3]:
	return _steamer_spots


func get_seat_spots() -> Array[Dictionary]:
	return _seat_spots


func get_sugar_spots() -> Array[Vector3]:
	return _sugar_spots


func get_yuanxiao_spots() -> Array[Vector3]:
	return _yuanxiao_spots


func get_sachet_spots() -> Array[Dictionary]:
	return _sachet_spots


func get_lantern_rack_spots() -> Array[Vector3]:
	return _lantern_rack_spots


func get_tea_silhouettes() -> Array[Dictionary]:
	return _tea_silhouettes


func get_summary() -> Dictionary:
	return {
		"shop_count": _total_buildings,
		"sample_buildings": _total_buildings,
		"walkin_buildings": _walkin_buildings,
		"stall_count": _total_stalls,
		"sample_stalls": _total_stalls,
		"keepsake_pedestals": _keepsake_pedestals,
		"seat_count": _seat_spots.size(),
		"interactive_doors": _interactive_doors.size(),
		"indoor_zones": _v7_indoor_zones.size(),
	}


func set_keepsakes_unlocked(ids: Array) -> void:
	for k in _keepsake_nodes.keys():
		var nd: Node3D = _keepsake_nodes[k]
		if is_instance_valid(nd):
			nd.visible = (str(k) in ids)


func set_prosperity_tier(tier: int) -> void:
	for i in range(_prosperity_banners.size()):
		var b_node := _prosperity_banners[i]
		if is_instance_valid(b_node):
			b_node.visible = (i < tier)


static func hypot(a: float, b: float) -> float:
	return sqrt(a * a + b * b)


# ==============================================================================
# V6 《潮埠入夜》五大核心建筑与场地生成器
# ==============================================================================

func _wall_part_cam_ignore(mb: MeshLib, mat_key: String, xf: Transform3D, loc: Vector3, sz: Vector3) -> void:
	mb.begin(mat_key)
	mb.box(xf * Transform3D(Basis.IDENTITY, loc), sz, 0.85)
	_add_col_box(_col_props, sz, (xf * Transform3D(Basis.IDENTITY, loc)).origin, xf.basis)


func _build_baixi_square_v6(mb: MeshLib) -> void:
	# 【旧 2 升级 V7】露天百戏大场 (24x20m)：双柱悬挑彩幡木戏棚 + 兵器/锣鼓/木轮道具车 + 观演长凳
	var bx := LayoutV4.get_baixi_square()
	if bx.is_empty():
		return
	var c_arr: Array = bx.get("center", [3.0, LayoutV4.DECK_Y_LOWER, 294.0])
	var c := Vector3(float(c_arr[0]), float(c_arr[1]), float(c_arr[2]))
	var r := float(bx.get("ring_diameter", 9.0)) * 0.5

	# 1) 9.0m 浅色夯土圆台 (平顺衔接零微坎)
	mb.begin("rammed_earth")
	mb.cylinder(c + Vector3(0.0, -0.02, 0.0), c + Vector3(0.0, 0.035, 0.0), r, 24, true)
	mb.begin("stone_tide")
	for si in range(24):
		var a0 := float(si) * TAU / 24.0
		var a1 := float(si + 1) * TAU / 24.0
		var pm := c + Vector3(cos((a0 + a1) * 0.5) * (r + 0.14), 0.025, sin((a0 + a1) * 0.5) * (r + 0.14))
		mb.box(Transform3D(Basis(Vector3.UP, -(a0 + a1) * 0.5), pm), Vector3(0.28, 0.05, 0.96), 0.8)

	# 2) 双柱悬挑彩幡木戏棚 (东侧后台 bdp)
	var bdp_arr: Array = bx.get("backdrop_pos", [11.6, c.y, 294.0])
	var bdp := Vector3(float(bdp_arr[0]), float(bdp_arr[1]), float(bdp_arr[2]))
	mb.begin("timber_red")
	for dz in [-3.4, 3.4]:
		mb.box(Transform3D(Basis.IDENTITY, bdp + Vector3(0.0, 2.35, dz)), Vector3(0.26, 4.70, 0.26))
		mb.box(Transform3D(Basis.IDENTITY, bdp + Vector3(-1.35, 4.35, dz)), Vector3(2.90, 0.20, 0.20)) # 悬挑梁
	mb.box(Transform3D(Basis.IDENTITY, bdp + Vector3(0.0, 4.55, 0.0)), Vector3(0.26, 0.22, 7.2))
	mb.begin("roof_tile")
	mb.box(Transform3D(Basis(Vector3.FORWARD, -0.18), bdp + Vector3(-1.2, 4.75, 0.0)), Vector3(3.4, 0.16, 7.8))
	mb.begin("silk_red")
	mb.box(Transform3D(Basis.IDENTITY, bdp + Vector3(-2.5, 4.05, 0.0)), Vector3(0.08, 0.85, 6.8), 1.0)
	mb.begin("silk_indigo")
	mb.box(Transform3D(Basis.IDENTITY, bdp + Vector3(-0.08, 2.05, 0.0)), Vector3(0.08, 3.6, 6.3), 1.0)
	_add_col_box(_col_props, Vector3(0.40, 4.5, 7.0), bdp + Vector3(0.0, 2.25, 0.0), Basis.IDENTITY)
	BazaarAssetKit.spawn_mesh(self, "arch_v7_stage_beam", Transform3D(Basis(Vector3.UP, PI * 0.5), bdp + Vector3(-1.2, 4.10, 0.0)), 140.0, false, "BaixiBeam")
	# 兵器架与锣鼓
	mb.begin("timber_dark")
	mb.box(Transform3D(Basis.IDENTITY, bdp + Vector3(-0.6, 0.90, -2.5)), Vector3(0.25, 1.80, 1.2))
	mb.begin("silk_red")
	mb.cylinder(bdp + Vector3(-0.65, 0.65, 2.5), bdp + Vector3(-0.45, 1.05, 2.5), 0.36, 10, true)

	# 3) 高竿杂技木杆 (7.2m)
	var pp_arr: Array = bx.get("pole_pos", [10.4, c.y, 294.0])
	var pp := Vector3(float(pp_arr[0]), float(pp_arr[1]), float(pp_arr[2]))
	mb.begin("stone_plinth")
	mb.box(Transform3D(Basis.IDENTITY, pp + Vector3(0.0, 0.22, 0.0)), Vector3(0.62, 0.44, 0.62))
	mb.begin("timber_old")
	mb.cylinder(pp + Vector3(0.0, 0.40, 0.0), pp + Vector3(0.0, 7.20, 0.0), 0.085, 8, true)
	mb.begin("silk_red")
	mb.box(Transform3D(Basis.IDENTITY, pp + Vector3(-0.55, 6.75, 0.0)), Vector3(1.05, 0.36, 0.04))
	_add_col_box(_col_props, Vector3(0.65, 3.0, 0.65), pp + Vector3(0.0, 1.5, 0.0), Basis.IDENTITY)

	# 4) 木轮道具车与观演长凳
	var cp_arr: Array = bx.get("cart_pos", [9.4, c.y, 288.2])
	var cp := Vector3(float(cp_arr[0]), float(cp_arr[1]), float(cp_arr[2]))
	mb.begin("timber_old")
	mb.box(Transform3D(Basis.IDENTITY, cp + Vector3(0.0, 0.56, 0.0)), Vector3(1.65, 0.46, 1.05))
	mb.box(Transform3D(Basis.IDENTITY, cp + Vector3(-1.15, 0.52, -0.36)), Vector3(0.85, 0.09, 0.09))
	mb.box(Transform3D(Basis.IDENTITY, cp + Vector3(-1.15, 0.52, 0.36)), Vector3(0.85, 0.09, 0.09))
	mb.begin("timber_dark")
	for wz in [-0.56, 0.56]:
		mb.cylinder(cp + Vector3(0.0, 0.36, wz - 0.05), cp + Vector3(0.0, 0.36, wz + 0.05), 0.36, 10, true)
	_add_col_box(_col_props, Vector3(1.8, 0.95, 1.2), cp + Vector3(0.0, 0.48, 0.0), Basis.IDENTITY)

	for bnc_v in bx.get("benches", []):
		var bnc := bnc_v as Dictionary
		var ba: Array = bnc.get("pos", [0.0, c.y, 299.6])
		var bp := Vector3(float(ba[0]), float(ba[1]), float(ba[2]))
		var byaw := float(bnc.get("yaw", 0.0))
		var bxf := Transform3D(Basis(Vector3.UP, byaw), bp)
		mb.begin("timber_warm")
		mb.box(bxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.0)), Vector3(1.75, 0.08, 0.40))
		mb.begin("timber_dark")
		mb.box(bxf * Transform3D(Basis.IDENTITY, Vector3(-0.68, 0.20, 0.0)), Vector3(0.10, 0.40, 0.34))
		mb.box(bxf * Transform3D(Basis.IDENTITY, Vector3(0.68, 0.20, 0.0)), Vector3(0.10, 0.40, 0.34))
		_add_col_box(_col_props, Vector3(1.8, 0.46, 0.44), bp + Vector3(0.0, 0.23, 0.0), bxf.basis)
		_seat_spots.append({"name": "百戏场观演长凳", "pos": bp + Vector3(0.0, 0.45, 0.0), "yaw": PI})


func _build_wangchao_tavern_v6(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	# 【旗舰 C ④】望潮酒楼 36.0m(W) × 28.0m(D) · 三层宏阔旗舰戏楼 (F1=6.0m / F2=4.8m / F3=4.4m)
	# V8 重构：彻底取消 2.7m 矮侧翼、修复 2F→3F 被封死楼梯与中层屋顶穿切 3F 的 Bug，
	# 1F→2F 东西双跑扶手明梯 + 2F→3F 西翼双跑扶手明梯直登 3F「摘星观港阁」（配更鼓/茶席/屏风/香炉），全三层实心开孔精装！
	var xf := LayoutV4.building_xf(b)
	var w := float(b.get("width", 36.0))
	var d := float(b.get("depth", 28.0))
	var hw := w * 0.5   # 18.0
	var hd := d * 0.5   # 14.0
	var f1_h := 6.00
	var f2_h := 4.80
	var f3_h := 4.40
	var y2 := f1_h          # 6.00
	var y3 := y2 + f2_h     # 10.80
	var y_roof := y3 + f3_h # 15.20
	var wt := 0.38
	v7_register_indoor(str(b.get("id", "BZ_000")), str(b.get("title", "望潮酒楼")),
		xf.origin + Vector3(0.0, y_roof * 0.5, 0.0), Vector3(w + 1.0, y_roof + 1.2, d + 4.8), float(b.get("yaw", PI)), 4.6)

	# === 1. GROUND FLOOR SLAB & PLINTH ===
	mb.begin("stone_tide")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.08, 0.0)), Vector3(w + 0.6, 0.16, d + 0.6), 0.75)
	mb.begin("shop_floor_wood")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.17, 0.0)), Vector3(w - 0.1, 0.06, d - 0.1), 0.85)
	_add_col_box(_col_world, Vector3(w, 0.20, d), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.10, 0.0))).origin, xf.basis)

	# === 2. NORTH MAIN STREET FACADE (Local Z = +14.0, Clear Grand Door 5.4m W × 4.4m H) ===
	_wall_part(mb, "wall_brick", xf, Vector3(-10.35, 0.65, hd - wt * 0.5), Vector3(15.3, 1.30, wt))
	_wall_part(mb, "wall_brick", xf, Vector3(10.35, 0.65, hd - wt * 0.5), Vector3(15.3, 1.30, wt))
	_wall_part(mb, "wall_timber_board", xf, Vector3(-10.35, 1.30 + (f1_h - 1.30) * 0.5, hd - wt * 0.5), Vector3(15.3, f1_h - 1.30, wt))
	_wall_part(mb, "wall_timber_board", xf, Vector3(10.35, 1.30 + (f1_h - 1.30) * 0.5, hd - wt * 0.5), Vector3(15.3, f1_h - 1.30, wt))
	mb.begin("window_warm")
	for wx in [-14.2, -9.2, 9.2, 14.2]:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(wx, 2.75, hd + 0.04)), Vector3(2.8, 2.2, 0.08), 1.0)
	_wall_part_cam_ignore(mb, "timber_red", xf, Vector3(0.0, 4.40 + (f1_h - 4.40) * 0.5, hd - wt * 0.5), Vector3(5.6, f1_h - 4.40, wt))
	mb.begin("geshan_door")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-2.65, 2.15, hd - 0.85)), Vector3(0.10, 4.20, 1.40), 1.0)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(2.65, 2.15, hd - 0.85)), Vector3(0.10, 4.20, 1.40), 1.0)
	for px in [-14.5, -8.5, -2.85, 2.85, 8.5, 14.5]:
		(kits["pillars_red"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(px, 0.16, hd + 0.44)))
		mb.begin("timber_red")
		mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(px, 4.3, hd + 0.44))).origin,
			(xf * Transform3D(Basis.IDENTITY, Vector3(px, f1_h + 0.05, hd + 0.44))).origin, 0.18, 8, true)
		_add_col_box(_col_props, Vector3(0.36, f1_h, 0.36), (xf * Transform3D(Basis.IDENTITY, Vector3(px, f1_h * 0.5, hd + 0.44))).origin, xf.basis)
	for ex in [-7.5, -3.0, 0.0, 3.0, 7.5]:
		(kits["cloud_carve"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(ex, f1_h - 0.45, hd + 0.42)))
	_spawn_signboard(mb, xf, Vector3(0.0, 4.95, hd + 0.62), "望潮酒楼")

	# === 3. EAST & WEST 1F OUTER WALLS ===
	_wall_part(mb, "wall_brick", xf, Vector3(-hw + wt * 0.5, 0.65, 0.0), Vector3(wt, 1.30, d))
	_wall_part(mb, "wall_plaster_warm", xf, Vector3(-hw + wt * 0.5, 1.30 + (f1_h - 1.30) * 0.5, 0.0), Vector3(wt, f1_h - 1.30, d))
	_wall_part(mb, "wall_plaster_warm", xf, Vector3(hw - wt * 0.5, f1_h * 0.5, -5.2), Vector3(wt, f1_h, 17.6))
	_wall_part(mb, "wall_plaster_warm", xf, Vector3(hw - wt * 0.5, f1_h * 0.5, 10.4), Vector3(wt, f1_h, 7.2))
	_wall_part_cam_ignore(mb, "timber_dark", xf, Vector3(hw - wt * 0.5, 4.20 + (f1_h - 4.20) * 0.5, 5.2), Vector3(wt, f1_h - 4.20, 3.2))
	mb.begin("window_warm")
	for wz_g in [-8.5, -2.5, 9.6]:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(hw + 0.04, 2.80, wz_g)), Vector3(0.08, 2.1, 2.8), 1.0)
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-hw - 0.04, 2.80, wz_g)), Vector3(0.08, 2.1, 2.8), 1.0)

	# === 4. SOUTH OPEN HARBOR COLONNADE (Local Z = -14.0 -> 21m 敞开柱廊零中柱) ===
	_wall_part(mb, "wall_timber_board", xf, Vector3(-14.25, f1_h * 0.5, -hd + wt * 0.5), Vector3(7.5, f1_h, wt))
	_wall_part(mb, "wall_timber_board", xf, Vector3(14.25, f1_h * 0.5, -hd + wt * 0.5), Vector3(7.5, f1_h, wt))
	for px in [-10.5, -5.25, 5.25, 10.5]:
		(kits["pillars_red"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(px, 0.16, -hd + 0.18)))
		mb.begin("timber_red")
		mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(px, 4.3, -hd + 0.18))).origin,
			(xf * Transform3D(Basis.IDENTITY, Vector3(px, f1_h + 0.05, -hd + 0.18))).origin, 0.18, 8, true)
		_add_col_box(_col_props, Vector3(0.36, f1_h, 0.36), (xf * Transform3D(Basis.IDENTITY, Vector3(px, f1_h * 0.5, -hd + 0.18))).origin, xf.basis)
	mb.begin("timber_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h - 0.25, -hd + 0.18)), Vector3(21.6, 0.50, 0.36))
	mb.begin("silk_red")
	for cx_c in [-9.8, -5.8, 5.8, 9.8]:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(cx_c, 3.85, -hd + 0.24)), Vector3(1.25, 3.6, 0.10))

	# === 5. 1F INTERIOR: 6 张八仙酒席(24席，兼容原有 12 位坐席宾客) + 藻井大戏台 + 侧幕乐师席 ===
	for row_z in [1.6, 6.2]:
		for col_x in [-6.8, 0.0, 6.8]:
			var tp := Vector3(col_x, 0.20, row_z)
			(kits["tea_tables"] as Array).append(xf * Transform3D(Basis.IDENTITY, tp))
			_add_col_box(_col_props, Vector3(1.65, 0.84, 1.24), (xf * Transform3D(Basis.IDENTITY, tp + Vector3(0.0, 0.42, 0.0))).origin, xf.basis)
			mb.begin("timber_warm")
			for so in [Vector3(0.0, 0.0, 0.94), Vector3(0.0, 0.0, -0.94), Vector3(-1.05, 0.0, 0.0), Vector3(1.05, 0.0, 0.0)]:
				mb.box(xf * Transform3D(Basis.IDENTITY, tp + so + Vector3(0.0, 0.41, 0.0)), Vector3(0.44, 0.06, 0.44))
				mb.box(xf * Transform3D(Basis.IDENTITY, tp + so + Vector3(0.0, 0.20, 0.0)), Vector3(0.28, 0.38, 0.28))
	for side_lx in [-10.2, 10.2]:
		_lantern_warm_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(side_lx, f1_h - 0.85, 2.5)))
	_seat_spots.append({"id": "WC_1F_FRONT", "label": "望潮酒楼首层前席看戏座", "name": "望潮酒楼首层前席看戏座",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.24, 2.60))).origin, "yaw": 0.0})

	# 戏台 (10.0m W x 5.8m D x 0.80m H) + 藻井大梁 + 松云屏风
	mb.begin("timber_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18 + 0.38, -7.8)), Vector3(10.0, 0.76, 5.8), 0.85)
	mb.begin("wood_floor")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18 + 0.79, -7.8)), Vector3(9.92, 0.08, 5.72), 0.9)
	_add_col_box(_col_world, Vector3(10.0, 0.84, 5.8), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18 + 0.40, -7.8))).origin, xf.basis)
	mb.begin("timber_warm")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-6.8, 0.18 + 0.36, -7.8)), Vector3(3.0, 0.72, 3.6))
	var stage_beam_mi := BazaarAssetKit.spawn_mesh(self, "arch_v7_stage_beam",
		xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h - 0.38, -5.2)), 120.0, false, "WangchaoAlgaeCeiling")
	if stage_beam_mi != null:
		stage_beam_mi.layers = LAYER_CAMERA_IGNORE
	mb.begin("opera_backdrop")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.98 + 1.65, -10.4)), Vector3(6.8, 3.3, 0.18), 1.0)
	mb.begin("timber_red")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-3.45, 0.98 + 1.7, -10.4)), Vector3(0.20, 3.4, 0.22))
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(3.45, 0.98 + 1.7, -10.4)), Vector3(0.20, 3.4, 0.22))
	mb.begin("stage_glow")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.96, -4.88)), Vector3(9.2, 0.08, 0.10))

	# === 6. 1F→2F 对称 2.4m 宽双跑实木扶手明梯（东西各一座，20.9° 缓坡直通 2F 北廊；南缘止于 Z=+0.2，为西翼 2F→3F 留出 2.8m 宽阔衔接广场！） ===
	for side_s_v in [-1.0, 1.0]:
		var side_s: float = float(side_s_v)
		var sx_in: float = side_s * 13.2
		var sx_out: float = side_s * 16.0
		InteriorBuilder.emit_switchback_stair(self, mb, kits, xf, sx_in, sx_out, 10.4, 2.8, 0.20, y2, 2.40, 2.50, "wood_floor", "timber_cedar")

	# === 7. SECOND FLOOR (Y = 6.00m, 全幅 36×28m 宏阔 4.8m 净高 + 2.4m 南临水挑廊，彻底消除 2.7m 矮侧翼！) ===
	var f2_holes: Array[Rect2] = [
		Rect2(-8.0, -9.8, 16.0, 18.8),        # 中央挑空看戏大井
		Rect2(-17.4, 0.2, 5.6, 10.2),         # 西侧 1F→2F 梯井（出口在 Z=+10.4, X∈[-17.4..-14.6]；Z∈[-2.6..+0.2] 留 2.8m 宽平台衔接 2F→3F！）
		Rect2(11.8, 0.2, 5.6, 10.2),          # 东侧 1F→2F 梯井（出口在 Z=+10.4, X∈[+14.6..+17.4]）
	]
	InteriorBuilder.emit_slab_with_holes(self, mb, xf, -hw + 0.12, hw - 0.12, -hd - 2.40, hd - 0.12, y2, 0.28, "wood_floor", f2_holes)

	# 2F 中央挑空四边实木护栏 + 东西梯井护栏 (全部 Layer 2)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-8.0, y2, -9.8), Vector3(8.0, y2, -9.8), 1.04, "timber_cedar", "timber_dark", true)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-8.0, y2, 9.0), Vector3(8.0, y2, 9.0), 1.04, "timber_cedar", "timber_dark", true)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-8.0, y2, -9.8), Vector3(-8.0, y2, 9.0), 1.04, "timber_cedar", "timber_dark", false)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(8.0, y2, -9.8), Vector3(8.0, y2, 9.0), 1.04, "timber_cedar", "timber_dark", false)
	for side_s_v in [-1.0, 1.0]:
		var s: float = float(side_s_v)
		InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(s * 11.8, y2, 0.2), Vector3(s * 11.8, y2, 10.4), 1.04, "timber_cedar", "timber_dark", true)
		InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(s * 11.8, y2, 0.2), Vector3(s * 17.4, y2, 0.2), 1.04, "timber_cedar", "timber_dark", false)
		InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(s * 11.8, y2, 10.4), Vector3(s * 14.6, y2, 10.4), 1.04, "timber_cedar", "timber_dark", true)

	# 2F 南临水 2.4m 观景挑廊全围栏 + 廊柱
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-hw + 0.20, y2, -hd - 2.30), Vector3(hw - 0.20, y2, -hd - 2.30), 1.04, "timber_red", "timber_dark", true)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-hw + 0.20, y2, -hd), Vector3(-hw + 0.20, y2, -hd - 2.30), 1.04, "timber_red", "timber_dark", false)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(hw - 0.20, y2, -hd), Vector3(hw - 0.20, y2, -hd - 2.30), 1.04, "timber_red", "timber_dark", false)
	mb.begin("timber_red")
	for bpx in [-15.0, -9.0, -3.0, 3.0, 9.0, 15.0]:
		mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(bpx, y2, -hd - 2.25))).origin,
			(xf * Transform3D(Basis.IDENTITY, Vector3(bpx, y3, -hd - 2.25))).origin, 0.14, 8, true)

	# 2F 全高 4.8m 外墙（北/东/西实墙 + 宽暖窗，南面全敞通往临水挑廊）
	_wall_part(mb, "wall_plaster_warm", xf, Vector3(0.0, y2 + f2_h * 0.5, hd - wt * 0.5), Vector3(w, f2_h, wt))
	_wall_part(mb, "wall_plaster_warm", xf, Vector3(-hw + wt * 0.5, y2 + f2_h * 0.5, 0.0), Vector3(wt, f2_h, d))
	_wall_part(mb, "wall_plaster_warm", xf, Vector3(hw - wt * 0.5, y2 + f2_h * 0.5, 0.0), Vector3(wt, f2_h, d))
	mb.begin("window_warm")
	for wx_n in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(wx_n, y2 + 2.25, hd + 0.05)), Vector3(3.2, 2.2, 0.08), 1.0)
	for wz_s in [-8.0, 0.0, 8.0]:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-hw - 0.05, y2 + 2.25, wz_s)), Vector3(0.08, 2.2, 3.4), 1.0)
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(hw + 0.05, y2 + 2.25, wz_s)), Vector3(0.08, 2.2, 3.4), 1.0)

	# 2F 全精装雅座与屏风：南临水雅席 + 东翼看戏茶桌 + 屏风 + 暖灯
	for tx2 in [-6.0, 0.0, 6.0]:
		(kits["tea_tables"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(tx2, y2, -12.0)))
		_add_col_box(_col_props, Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(tx2, y2 + 0.42, -12.0))).origin, xf.basis)
	for tz2 in [-7.6, -4.0]:
		(kits["tea_tables"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(14.2, y2, tz2)))
		_add_col_box(_col_props, Vector3(1.24, 0.86, 1.68), (xf * Transform3D(Basis.IDENTITY, Vector3(14.2, y2 + 0.42, tz2))).origin, xf.basis)
	(kits["screens"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(16.6, y2, -6.0)))
	(kits["screens"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-4.5, y2, 12.6)))
	(kits["screens"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(4.5, y2, 12.6)))
	(kits["lantern_racks"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y2, 12.4)))
	_seat_spots.append({"id": "WC_2F_SIDE", "label": "望潮酒楼二层东席看戏座", "name": "望潮酒楼二层侧席看戏座",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(12.6, y2 + 0.48, -4.0))).origin, "yaw": PI * 0.5})
	_seat_spots.append({"id": "WC_2F_HARBOR", "label": "望潮酒楼二层临水看灯座", "name": "望潮酒楼二层临水看灯座",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y2 + 0.48, -15.0))).origin, "yaw": 0.0})

	# === 8. 2F→3F 西翼双跑实木扶手明梯（位于 X∈[-17.4..-11.8], Z∈[-12.2..-2.6]，完全避开 1F→2F 梯井！） ===
	# Flight 1: (-13.2, y2, -2.6) -> (-13.2, y2+2.4, -9.4) [run=6.8m, pitch=19.4°!], Mid-landing Z∈[-12.2..-9.4], Flight 2: (-16.0, y2+2.4, -9.4) -> (-16.0, y3, -2.6)
	InteriorBuilder.emit_switchback_stair(self, mb, kits, xf, -13.2, -16.0, -2.6, -9.4, y2, y3, 2.40, 2.80, "wood_floor", "timber_cedar")

	# === 9. THIRD FLOOR「摘星观港阁」 (Y = 10.80m -> 15.20m, 精准开孔实心楼板 + 零屋顶穿切！) ===
	var f3_holes: Array[Rect2] = [
		Rect2(-17.4, -12.3, 5.6, 9.7),        # 西翼 2F→3F 梯井（出口在 Z=-2.6, X∈[-17.4..-14.6] 直入宽阔北/中厅！）
	]
	InteriorBuilder.emit_slab_with_holes(self, mb, xf, -hw + 0.40, hw - 0.40, -hd - 2.00, 6.40, y3, 0.28, "wood_floor", f3_holes)
	# 3F 梯井护栏（西/南/东三面 + Flight 1 出口挡栏，留出 Flight 2 出口 X∈[-17.4..-14.6], Z=-2.6 畅通！）
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-11.8, y3, -12.3), Vector3(-11.8, y3, -2.6), 1.04, "timber_cedar", "timber_dark", true)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-17.4, y3, -12.3), Vector3(-11.8, y3, -12.3), 1.04, "timber_cedar", "timber_dark", false)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-14.6, y3, -2.6), Vector3(-11.8, y3, -2.6), 1.04, "timber_cedar", "timber_dark", true)
	# 3F 四面观港挑廊护栏
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-hw + 0.50, y3, -hd - 1.90), Vector3(hw - 0.50, y3, -hd - 1.90), 1.04, "timber_red", "timber_dark", true)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(-hw + 0.50, y3, -hd - 1.90), Vector3(-hw + 0.50, y3, 6.20), 1.04, "timber_red", "timber_dark", false)
	InteriorBuilder.emit_railing_seg(self, mb, kits, xf, Vector3(hw - 0.50, y3, -hd - 1.90), Vector3(hw - 0.50, y3, 6.20), 1.04, "timber_red", "timber_dark", false)
	# 3F 阁楼外墙（北墙实墙 + 东西侧半开放朱柱，南面全敞眺望千帆灯廊与月照湾！）
	_wall_part(mb, "wall_timber_board", xf, Vector3(0.0, y3 + f3_h * 0.5, 6.20), Vector3(w - 1.0, f3_h, wt))
	mb.begin("window_warm")
	for wx3 in [-9.0, 0.0, 9.0]:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(wx3, y3 + 2.10, 6.45)), Vector3(4.2, 2.1, 0.08), 1.0)
	mb.begin("timber_red")
	for px3 in [-15.2, -7.6, 0.0, 7.6, 15.2]:
		for pz3 in [-13.8, 5.6]:
			mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(px3, y3, pz3))).origin,
				(xf * Transform3D(Basis.IDENTITY, Vector3(px3, y_roof, pz3))).origin, 0.16, 8, true)

	# 3F「摘星观港阁」全精装：宋韵大更鼓（[E] 鸣鼓祈福/终章互动）+ 双香炉 + 4 组观港茶席 + 屏风 + 暖灯
	(kits["watch_drums"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y3, -5.2)))
	_add_col_box(_col_props, Vector3(1.9, 2.1, 1.3), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y3 + 1.05, -5.2))).origin, xf.basis)
	_interactive_doors.append({"role": "wangchao_drum_3f", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y3, -3.4))).origin})
	(kits["incense_stands"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.2, y3, -5.2)))
	(kits["incense_stands"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(3.2, y3, -5.2)))
	(kits["screens"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-6.0, y3, 4.8)))
	(kits["screens"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(6.0, y3, 4.8)))
	for tx3 in [-7.2, 7.2]:
		for tz3 in [-9.8, -1.8]:
			(kits["tea_tables"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(tx3, y3, tz3)))
			_add_col_box(_col_props, Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(tx3, y3 + 0.42, tz3))).origin, xf.basis)
	_seat_spots.append({"id": "WC_3F_STAR", "label": "望潮酒楼三层摘星观港座", "name": "望潮酒楼三层观海座",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y3 + 0.48, -14.2))).origin, "yaw": 0.0})

	# === 10. 纯外挑重檐腰檐（y2 与 y3 严格外挑，绝不穿入 2F/3F 房间！）+ 3F 封闭吊顶 + 翠绿琉璃瓦重檐大顶 ===
	InteriorBuilder.emit_perimeter_eave_skirt(mb, xf, y2 - 0.12, w, d, 1.90, 0.60, "roof_tile_glaze_green")
	InteriorBuilder.emit_perimeter_eave_skirt(mb, xf, y3 - 0.12, w, d, 1.75, 0.56, "roof_tile_glaze_green")
	mb.begin("timber_cedar")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y_roof - 0.14, -4.6)), Vector3(w + 0.2, 0.28, 22.8), 1.0)
	_add_col_box(_col_world, Vector3(w, 0.28, 22.8), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y_roof - 0.14, -4.6))).origin, xf.basis)
	_emit_tiled_roof(mb, kits, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -4.6)), y_roof, w + 2.4, 24.4, 3.80, true, "roof_tile_glaze_green", "wall_timber_board")

	for lx in [-9.0, -3.4, 3.4, 9.0]:
		_lantern_red_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 4.45, hd + 0.60)))
		_lantern_warm_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 4.35, -hd - 0.18)))
		_lantern_warm_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, y2 + 3.85, -hd - 2.00)))
		_lantern_red_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx, y3 + 3.55, -hd - 1.60)))
	_interactive_doors.append({"role": "wangchao_tavern_v6", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, hd + 0.8))).origin})


func _build_cloth_shop_v6(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	# 【旗舰 B】云锦布庄 (16×18m, 2F: F1=5.6m / F2=4.6m) + 晾布染院
	# V8 重构：拆除假 2F 实心盒，新建东侧 2.2m 双跑扶手明梯（真正兑现温娘子“东侧双跑木梯登临二楼观街挑廊”！），
	# 1F 织布机/高锦缎架/柜台 + 无阻通染院；2F 云锦绣房/古镜屏风/随身配饰精选台 + 温娘子！
	var info := InteriorBuilder.build_standard_b_tier_2f_hall(self, mb, kits, b, {
		"f1_h": 5.60, "f2_h": 4.60, "door_w": 4.80, "door_h": 4.00,
		"has_rear_door": true, "rear_door_w": 4.20, "has_front_balcony": true,
		"wall_mat": "wall_plaster", "lower_mat": "wall_brick",
		"roof_mat": "roof_tile", "rail_mat": "timber_cedar",
		"is_red_pillar": false, "max_arm": 3.8,
	})
	var xf: Transform3D = info["xf"]
	var hd: float = float(info["hd"])
	var y2: float = float(info["y2"])

	# 1F：西翼织布机 + 锦缎匹架 + 账台（x <= +1.0，中央留宽通道直通后门染院）
	mb.begin("timber_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-4.6, 0.56, 3.8)), Vector3(4.2, 0.92, 0.90))
	_add_col_box(_col_props, Vector3(4.3, 0.96, 0.96), (xf * Transform3D(Basis.IDENTITY, Vector3(-4.6, 0.56, 3.8))).origin, xf.basis)
	var bolt_mats: Array[String] = ["silk_indigo", "silk_ochre", "cloth_ivory", "silk_red"]
	for bi in range(4):
		mb.begin(bolt_mats[bi])
		mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(-5.9 + float(bi) * 0.85, 1.02, 3.75))).origin,
					(xf * Transform3D(Basis.IDENTITY, Vector3(-5.9 + float(bi) * 0.85, 1.60, 3.75))).origin, 0.16, 10, true)
	mb.begin("timber_warm")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-4.8, 0.80, -3.2)), Vector3(2.4, 1.48, 1.56))
	mb.begin("silk_indigo")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-4.8, 1.15, -3.2)), Vector3(1.9, 0.05, 1.20))
	_add_col_box(_col_props, Vector3(2.5, 1.52, 1.65), (xf * Transform3D(Basis.IDENTITY, Vector3(-4.8, 0.80, -3.2))).origin, xf.basis)
	(kits["silk_racks"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-6.8, 0.12, 0.2)))
	(kits["silk_racks"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-6.8, 0.12, -5.8)))

	# 2F「云锦绣房」：3 座高锦缎匹架 + 雕花试妆屏风 + 茶案香炉 + 配饰精选互动台（折扇/香囊/油纸伞）+ 观街挑廊座
	for sr_z in [-5.6, -1.6, 2.4]:
		(kits["silk_racks"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-6.6, y2, sr_z)))
		_add_col_box(_col_props, Vector3(0.75, 2.4, 2.6), (xf * Transform3D(Basis.IDENTITY, Vector3(-6.6, y2 + 1.2, sr_z))).origin, xf.basis)
	(kits["screens"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.2, y2, -hd + 1.3)))
	(kits["tea_tables"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2, 0.6)))
	_add_col_box(_col_props, Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2 + 0.42, 0.6))).origin, xf.basis)
	(kits["incense_stands"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-0.4, y2, -5.2)))
	_seat_spots.append({"id": "CLOTH_2F_BAL", "label": "云锦布庄二楼观街绣廊", "name": "云锦布庄二楼观街绣廊",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, y2 + 0.48, hd + 1.0))).origin, "yaw": float(b.get("yaw", PI * 0.5))})
	_interactive_doors.append({"role": "cloth_accessories_2f", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2, 1.8))).origin})
	# 外悬挂绸横杆（贴二楼挑廊外侧）
	(kits["cloth_poles"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-3.2, y2 + 2.4, hd + 2.25)))

	# 晾布染院 (CT_YUNJIN: X∈[-51.5..-44.5], Z∈[284..302])
	var y_c := float(b["y"])
	for rx_d in [-50.5, -47.8, -45.2]:
		mb.begin("timber_old")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(rx_d, y_c + 1.85, 286.5)), Vector3(0.14, 3.70, 0.14))
		mb.box(Transform3D(Basis.IDENTITY, Vector3(rx_d, y_c + 1.85, 291.5)), Vector3(0.14, 3.70, 0.14))
		mb.box(Transform3D(Basis.IDENTITY, Vector3(rx_d, y_c + 3.65, 289.0)), Vector3(0.12, 0.12, 5.2))
		mb.begin("silk_indigo" if int(absf(rx_d)) % 2 == 1 else "cloth_ivory")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(rx_d, y_c + 2.65, 289.0)), Vector3(0.06, 1.95, 4.2), 1.0)
		_add_col_box(_col_props, Vector3(0.24, 3.6, 0.24), Vector3(rx_d, y_c + 1.80, 286.5), Basis.IDENTITY)
		_add_col_box(_col_props, Vector3(0.24, 3.6, 0.24), Vector3(rx_d, y_c + 1.80, 291.5), Basis.IDENTITY)
	for dv_p in [Vector3(-50.5, y_c, 297.5), Vector3(-47.8, y_c, 298.8), Vector3(-45.2, y_c, 297.8)]:
		BazaarAssetKit.spawn_mesh(self, "prop_dye_vat", Transform3D(Basis.IDENTITY, dv_p), 115.0, false, "ClothYardVat")
		_add_col_box(_col_props, Vector3(1.05, 0.80, 1.05), dv_p + Vector3(0.0, 0.40, 0.0), Basis.IDENTITY)
	_wall_part(mb, "wall_plaster", Transform3D.IDENTITY, Vector3(-48.0, y_c + 1.25, 302.6), Vector3(9.5, 2.50, 0.30))
	b["_actual_roof_y"] = float(info["total_h"])
	b["_actual_ridge_h"] = 2.45


func _build_lantern_workshop_v6(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	# 【旗舰 B】流光灯坊 (18×18m, 2F: F1=5.6m / F2=4.6m) + 晒灯院 + 6m 宽灯坊巷
	# V8 重构：升级为完整真 2F！1F 保留 3 台递进制灯工案（修复漂浮坐标）+ 一层定制台 + 后通晒灯院；
	# 东侧 2.2m 双跑扶手明梯直登 2F「千灯陈列阁」（3 座彩灯陈列架 + 二楼随身花灯定制台 + 陆明盏 + 2.2m 赏灯挑廊）！
	var info := InteriorBuilder.build_standard_b_tier_2f_hall(self, mb, kits, b, {
		"f1_h": 5.60, "f2_h": 4.60, "door_w": 4.80, "door_h": 4.00,
		"has_rear_door": true, "rear_door_w": 4.40, "has_front_balcony": true,
		"wall_mat": "wall_plaster_warm", "lower_mat": "wall_brick",
		"roof_mat": "roof_tile_warm_clay", "rail_mat": "timber_red",
		"is_red_pillar": true, "max_arm": 3.8,
	})
	var xf: Transform3D = info["xf"]
	var hd: float = float(info["hd"])
	var y2: float = float(info["y2"])

	# 1F：西翼 3 台递进制灯工案 (X=-5.6) + 中心旁随身花灯定制台 (X=+1.0, 避开东侧扶手梯 x>=+3.6!)
	var tbl_zs := [4.6, 0.0, -4.6]
	for ti in range(3):
		var tz := float(tbl_zs[ti])
		mb.begin("timber_warm")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-5.6, 0.52, tz)), Vector3(2.4, 0.88, 1.20))
		_add_col_box(_col_props, Vector3(2.45, 0.92, 1.25), (xf * Transform3D(Basis.IDENTITY, Vector3(-5.6, 0.52, tz))).origin, xf.basis)
		if ti == 0:
			mb.begin("bamboo_green")
			for rx in [-6.1, -5.6, -5.1]:
				mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(rx, 1.26, tz)), Vector3(0.05, 0.60, 0.60))
				mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(rx, 1.26, tz)), Vector3(0.42, 0.05, 0.60))
		elif ti == 1:
			mb.begin("bamboo_green")
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-5.6, 1.30, tz)), Vector3(1.5, 0.72, 0.08))
			mb.begin("cloth_ivory")
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-5.9, 1.30, tz + 0.05)), Vector3(0.76, 0.66, 0.05))
			mb.begin("silk_ochre")
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-5.1, 1.26, tz + 0.06)), Vector3(0.18, 0.64, 0.06))
		else:
			_lantern_warm_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(-5.9, 1.32, tz)))
			_lantern_fish_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(-5.2, 1.38, tz)))

	# 1F 定制展示台 (X=+1.0, Z=0.0)
	mb.begin("timber_red")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(1.0, 0.54, 0.0)), Vector3(2.4, 0.92, 1.35))
	_add_col_box(_col_props, Vector3(2.5, 0.96, 1.40), (xf * Transform3D(Basis.IDENTITY, Vector3(1.0, 0.54, 0.0))).origin, xf.basis)
	BazaarAssetKit.spawn_mesh(self, "hand_fish_lantern", xf * Transform3D(Basis.IDENTITY, Vector3(0.5, 1.02, 0.0)), 95.0, false, "CustomFishLantern")
	BazaarAssetKit.spawn_mesh(self, "hand_rabbit_lantern", xf * Transform3D(Basis.IDENTITY, Vector3(1.0, 1.02, 0.2)), 95.0, false, "CustomRabbitLantern")
	BazaarAssetKit.spawn_mesh(self, "hand_lotus_lantern", xf * Transform3D(Basis.IDENTITY, Vector3(1.5, 1.02, -0.1)), 95.0, false, "CustomLotusLantern")
	_v7_lantern_custom_pos = (xf * Transform3D(Basis.IDENTITY, Vector3(1.0, 0.12, 0.0))).origin
	_interactive_doors.append({"role": "lantern_custom_table", "pos": _v7_lantern_custom_pos})

	# 2F「千灯陈列阁」：3 座彩灯陈列架 + 二楼定制工案（6 项定制直达）+ 赏灯茶席 + 鱼兔悬灯海
	for lr_z in [-5.6, -1.2, 3.2]:
		(kits["lantern_racks"] as Array).append(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-7.0, y2, lr_z)))
		_add_col_box(_col_props, Vector3(0.65, 2.4, 2.6), (xf * Transform3D(Basis.IDENTITY, Vector3(-7.0, y2 + 1.2, lr_z))).origin, xf.basis)
	(kits["screens"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, y2, -hd + 1.4)))
	mb.begin("timber_red")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, y2 + 0.46, 0.2)), Vector3(2.6, 0.92, 1.30))
	_add_col_box(_col_props, Vector3(2.7, 0.96, 1.36), (xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, y2 + 0.46, 0.2))).origin, xf.basis)
	_interactive_doors.append({"role": "lantern_custom_table_2f", "pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, y2, 1.4))).origin})
	(kits["tea_tables"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, y2, 4.8)))
	_seat_spots.append({"id": "LANT_2F_BAL", "label": "流光灯坊二楼赏灯挑廊", "name": "流光灯坊二楼赏灯挑廊",
		"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(-2.6, y2 + 0.48, hd + 1.0))).origin, "yaw": float(b.get("yaw", PI))})
	for lx2 in [-5.2, -2.0, 1.2]:
		_lantern_fish_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx2, y2 + 3.45, -1.5)))
		_lantern_rabbit_xfs.append(xf * Transform3D(Basis.IDENTITY, Vector3(lx2, y2 + 3.40, 4.2)))

	# DRYING COURTYARD (V7 晒灯院) + LANTERN ALLEY (6m 灯坊巷)
	var y_c := float(b["y"])
	mb.begin("timber_old")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(22.0, y_c + 3.2, 342.0)), Vector3(0.18, 6.4, 0.18))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(26.8, y_c + 3.2, 342.0)), Vector3(0.18, 6.4, 0.18))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(24.4, y_c + 6.2, 342.0)), Vector3(5.2, 0.16, 0.18))
	mb.begin("bamboo_green")
	for r_y in [2.0, 3.0, 4.0, 5.0, 6.0]:
		var bulge := sin((r_y - 2.0) / 4.0 * PI) * 0.65
		mb.box(Transform3D(Basis.IDENTITY, Vector3(24.4, y_c + r_y, 342.0 + bulge)), Vector3(4.2, 0.08, 0.08))
	mb.begin("cloth_ivory")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(23.5, y_c + 4.0, 342.35)), Vector3(2.2, 3.8, 0.06))
	mb.begin("silk_red")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(24.0, y_c + 4.3, 342.42)), Vector3(0.95, 0.95, 0.04))
	_add_col_box(_col_props, Vector3(5.0, 6.2, 0.8), Vector3(24.4, y_c + 3.1, 342.0), Basis.IDENTITY)

	_wall_part(mb, "wall_plaster", Transform3D.IDENTITY, Vector3(30.0, y_c + 1.35, 341.5), Vector3(0.30, 2.70, 12.0))
	_wall_part(mb, "wall_plaster", Transform3D.IDENTITY, Vector3(25.0, y_c + 1.35, 347.5), Vector3(10.0, 2.70, 0.30))

	var la := LayoutV4.get_lantern_alley()
	var ax0 := float(la.get("throat_x0", 11.0))
	var ax1 := float(la.get("throat_x1", 17.0))
	var az0 := float(la.get("throat_z0", 338.0))
	var az1 := float(la.get("throat_z1", 349.0))
	_wall_part(mb, "wall_plaster", Transform3D.IDENTITY, Vector3(ax0 - 0.16, y_c + 1.85, (az0 + az1) * 0.5), Vector3(0.32, 3.70, az1 - az0))
	_wall_part(mb, "wall_plaster", Transform3D.IDENTITY, Vector3(ax1 + 0.16, y_c + 1.85, (az0 + az1) * 0.5), Vector3(0.32, 3.70, az1 - az0))
	mb.begin("roof_tile")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(ax0 - 0.16, y_c + 3.78, (az0 + az1) * 0.5)), Vector3(0.70, 0.18, az1 - az0 + 0.4))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(ax1 + 0.16, y_c + 3.78, (az0 + az1) * 0.5)), Vector3(0.70, 0.18, az1 - az0 + 0.4))
	b["_actual_roof_y"] = float(info["total_h"])
	b["_actual_ridge_h"] = 2.45


func _build_fish_market_v6(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	# 潮埠鲜鱼行: V8 抬高至 4.45m 宏阔敞开海港鱼棚（消除旧 3.1m 压头感），暖陶瓦 + 湿石鱼槽 + 后门直通后勤巷
	var xf := LayoutV4.building_xf(b)
	var w := float(b["width"])
	var d := float(b["depth"])
	var hw := w * 0.5
	var hd := d * 0.5
	var h := 4.45
	mb.begin("stone_wet")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 0.0)), Vector3(w, 0.10, d), 0.85)
	_wall_part(mb, "wall_brick", xf, Vector3(-hw + 0.18, h * 0.5, 0.0), Vector3(0.34, h, d))
	_wall_part(mb, "wall_brick", xf, Vector3(hw - 0.18, h * 0.5, 0.0), Vector3(0.34, h, d))
	_wall_part(mb, "wall_plaster_warm", xf, Vector3(-hw + 2.1, h * 0.5, -hd + 0.18), Vector3(4.2, h, 0.34))
	_wall_part(mb, "wall_plaster_warm", xf, Vector3(hw - 2.1, h * 0.5, -hd + 0.18), Vector3(4.2, h, 0.34))
	for px in [-hw + 0.40, -2.0, 2.0, hw - 0.40]:
		(kits["pillars_wood"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(px, 0.04, hd - 0.25)))
	_emit_tiled_roof(mb, kits, xf, h, w + 0.9, d + 1.5, 1.45, false, "roof_tile_warm_clay", "wall_plaster_warm")
	for fx in [-2.8, 0.0, 2.8]:
		BazaarAssetKit.spawn_mesh(self, "prop_fish_baskets", xf * Transform3D(Basis.IDENTITY, Vector3(fx, 0.10, hd - 1.2)), 260.0, false, "FishMktBasket")
	_spawn_signboard(mb, xf, Vector3(0.0, 3.85, hd + 0.32), str(b["title"]))
	b["_actual_roof_y"] = h
	b["_actual_ridge_h"] = 1.45


func _build_wharf_low_shed_v6(mb: MeshLib, kits: Dictionary, b: Dictionary) -> void:
	# 潮埠渔货棚: V8 抬高至 3.85m 敞开海木渔棚（远低于望潮酒楼 19m 脊高且高过室外相机眼高！）
	var xf := LayoutV4.building_xf(b)
	var w := float(b["width"])
	var d := float(b["depth"])
	var hw := w * 0.5
	var hd := d * 0.5
	var h := 3.85
	mb.begin("timber_old")
	for px in [-hw + 0.30, 0.0, hw - 0.30]:
		for pz in [-hd + 0.30, hd - 0.30]:
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(px, h * 0.5, pz)), Vector3(0.22, h, 0.22))
			_add_col_box(_col_props, Vector3(0.26, h, 0.26), (xf * Transform3D(Basis.IDENTITY, Vector3(px, h * 0.5, pz))).origin, xf.basis)
	mb.begin("cloth_ivory")
	mb.box(xf * Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.0, h + 0.14, 0.0)), Vector3(w + 0.5, 0.10, d + 0.6), 1.0)
	(kits["cargo_crates"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(-1.8, 0.02, 0.2)))
	BazaarAssetKit.spawn_mesh(self, "prop_fish_baskets", xf * Transform3D(Basis.IDENTITY, Vector3(1.6, 0.02, 0.4)), 260.0, false, "WharfShedFish")
	_add_col_box(_col_props, Vector3(1.9, 1.35, 1.3), (xf * Transform3D(Basis.IDENTITY, Vector3(-1.8, 0.68, 0.2))).origin, xf.basis)
