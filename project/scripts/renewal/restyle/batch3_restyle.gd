extends Node
## Batch 3 Full-Map Architectural Restyle:
## - 63 Native Landmarks (A1..A13) + ScenicWindmill130 tower + CreekWaterwheel
## - PrecisionLibrary & craft160 kit meshes (preserving artisan_paint & landscape_painting 100%)
## - Streamed Cell_* voxel_surface (sk=1..5; sk=9 deferred to Batch 4) + one-time BoxMesh|uc=true splitter
##   (ordered safely after HideOriginal/SiteClear, RiverNature.adapt & CoralLandscape._sync_cells, isolating B3_DeferredFoliage)
## - far.scn FarRealRoofsAndDecks (vc=true) + Far_* BoxMesh splitter (SHADOW_CASTING_SETTING_OFF)
## - S2 Untouched visible bridges/CelestialRealm/SevenStars + SkyExpansion SkyRock0..2 + TravelPlay

const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const SH_TERRAIN = preload("res://scripts/renewal/restyle/shaders/mc_mainland_terrain.gdshader")
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")
const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const StreamMeshGeometry = preload("res://scripts/renewal/restyle/stream_mesh_geometry.gd")

const PALETTE_PATH := "res://data/renewal/palette_rebalance.json"
const SOFT_BUDGET_USEC := 950
const SPLIT_ASYNC_THRESHOLD := 0
const MAX_MMI_REBUILDS_PER_FRAME := 3
const MAX_MMI_REBUILDS_BURST := 6
const CORAL_CELL_NAMES := {
	"Cell_1_4": true, "Cell_1_5": true, "Cell_2_4": true,
	"Cell_2_5": true, "Cell_3_4": true, "Cell_3_5": true,
	"Far_1_4": true, "Far_1_5": true, "Far_2_4": true,
	"Far_2_5": true, "Far_3_4": true, "Far_3_5": true,
}


static func _is_coral_cell_name(cname: String) -> bool:
	return CORAL_CELL_NAMES.has(cname)

var layer: Node
var _main: Node
var _world: Node
var _stream: Node
var _mats: Dictionary = {}
var _craft_mesh_variants: Dictionary[String, WeakRef] = {}
var _craft_variant_strong: Array[Mesh] = []
var _cell_wait: Dictionary = {}
var _cell_prev_desc: Dictionary = {}
var _bay_life_root: Node = null
var _bay_life_desc: int = -1
var _bay_life_dirty := true
var _bay_tex_cache: Dictionary = {}
var _scan_timer := 0.0
var _safety_scan_timer := 0.0
var _omni_guard_timer := 0.0
var _omni_late_rescan_done := false
var _restyle_disabled := false
var _facade_mats: Array[ShaderMaterial] = []
var _omni_lights: Array[WeakRef] = []
var _known_omni_ids: Dictionary = {}
var _last_preset: int = -999
var _last_cam_cull_pos: Vector3 = Vector3(1e9, 1e9, 1e9)
var _node_added_connected := false
var _dirty_cells: Dictionary = {}       # cid -> {"ref": WeakRef, "is_far": bool, "is_roofs": bool, "last_frame": int}
var _queued_cell_ids: Dictionary = {}   # cid -> true
var _cell_queue: Array[Dictionary] = [] # {"ref": WeakRef, "cid": int, "is_far": bool, "is_roofs": bool, "pos": Vector3}
var _cell_scan_jobs: Array[Dictionary] = []
var _node_queue: Array[Dictionary] = [] # {"ref": WeakRef, "cid": int, "is_far": bool, "is_coral": bool, "kind": String}
var _split_jobs: Array[Dictionary] = []
var _frame_template_loads := 0
var _frame_mmi_rebuilds := 0
var _cell_pending_cnt: Dictionary = {}  # cid -> int
var _cell_refs: Dictionary = {}         # cid -> WeakRef
var _active_split_cell_id: int = 0
var _active_split_force: bool = true
var _priority_focus: Vector3 = Vector3.ZERO
var _has_priority_focus := false
var _prewarm_mats: Array[Material] = []
var _prewarm_vp: SubViewport = null
var _prewarm_mi: MeshInstance3D = null
var _prewarm_mmi_col: MultiMeshInstance3D = null
var _prewarm_mmi_plain: MultiMeshInstance3D = null
var _prewarm_done := false
var _prewarm_pending_init := false
var _sky_exp_done := false
var _full_mats_ready := false

var _stats: Dictionary = {
	"natv_mi": 0,
	"voxel_mmi": 0,
	"split_mmi": 0,
	"split_buckets": 0,
	"deferred_foliage_inst": 0,
	"craft_mmi": 0,
	"far_roofs": 0,
	"far_split": 0,
	"s2_arch": 0,
	"sky_arch": 0,
	"travel": 0,
	"glass": 0,
}

# Authoritative 63 NATV building footprints (from creative_places110.json + building_style_assignment_v13.json)
const NATV_BUILDINGS: Array = [
	{"id": "B01", "fam": "A1", "cx": 280.0, "cy": 3.6, "cz": 235.0, "hx": 20.0, "hz": 15.0},
	{"id": "B07", "fam": "A6", "cx": 225.0, "cy": 25.6, "cz": -258.0, "hx": 20.0, "hz": 17.0},
	{"id": "B12", "fam": "A7", "cx": -240.0, "cy": 25.6, "cz": -242.0, "hx": 15.5, "hz": 14.0},
	{"id": "B13", "fam": "A4", "cx": 57.0, "cy": 4.1, "cz": 96.0, "hx": 15.0, "hz": 14.0},
	{"id": "B01_UPPER", "fam": "A1", "cx": 297.0, "cy": 3.6, "cz": 232.0, "hx": 14.0, "hz": 14.0},
	{"id": "B04_UPPER", "fam": "A3", "cx": -203.5, "cy": 17.6, "cz": -216.0, "hx": 14.0, "hz": 14.0},
	{"id": "B05_UPPER", "fam": "A6", "cx": 204.0, "cy": 20.6, "cz": -229.0, "hx": 14.0, "hz": 14.0},
	{"id": "B06_UPPER", "fam": "A6", "cx": 271.0, "cy": 15.6, "cz": -213.5, "hx": 14.0, "hz": 14.0},
	{"id": "B07_UPPER", "fam": "A6", "cx": 242.0, "cy": 25.6, "cz": -263.0, "hx": 14.0, "hz": 14.0},
	{"id": "B08_UPPER", "fam": "A5", "cx": -225.0, "cy": 11.6, "cz": -75.5, "hx": 14.0, "hz": 14.0},
	{"id": "B09_UPPER", "fam": "A5", "cx": -216.5, "cy": 10.6, "cz": -10.5, "hx": 14.0, "hz": 14.0},
	{"id": "B10_UPPER", "fam": "A5", "cx": -265.0, "cy": 8.6, "cz": -2.0, "hx": 14.0, "hz": 14.0},
	{"id": "B12_UPPER", "fam": "A7", "cx": -227.5, "cy": 25.6, "cz": -243.5, "hx": 14.0, "hz": 14.0},
	{"id": "B13_UPPER", "fam": "A4", "cx": 69.0, "cy": 4.1, "cz": 95.0, "hx": 14.0, "hz": 14.0},
	{"id": "H02", "fam": "A7", "cx": -276.0, "cy": 4.8, "cz": 223.0, "hx": 16.0, "hz": 15.0},
	{"id": "H04", "fam": "A7", "cx": -345.0, "cy": 3.6, "cz": 239.0, "hx": 16.0, "hz": 15.0},
	{"id": "H05", "fam": "A7", "cx": 145.0, "cy": 7.1, "cz": 212.0, "hx": 15.0, "hz": 14.0},
	{"id": "H06", "fam": "A7", "cx": 190.0, "cy": 6.6, "cz": 238.0, "hx": 16.0, "hz": 14.0},
	{"id": "H09", "fam": "A7", "cx": -44.0, "cy": 4.1, "cz": 90.0, "hx": 14.0, "hz": 15.0},
	{"id": "Z09_B1", "fam": "A9", "cx": 332.0, "cy": 6.0, "cz": 23.0, "hx": 15.0, "hz": 14.5},
	{"id": "Z09_B4", "fam": "A9", "cx": 276.0, "cy": 13.5, "cz": 20.0, "hx": 16.0, "hz": 14.0},
	{"id": "Z09_B5", "fam": "A9", "cx": 255.0, "cy": 21.0, "cz": -15.0, "hx": 14.0, "hz": 14.0},
	{"id": "THEME_POEM", "fam": "A6", "cx": 244.0, "cy": 37.6, "cz": -282.0, "hx": 15.0, "hz": 14.0},
	{"id": "THEME_DAILY", "fam": "A4", "cx": 108.0, "cy": 4.1, "cz": 102.0, "hx": 14.0, "hz": 14.0},
	{"id": "VILLA_0", "fam": "A11", "cx": 276.0, "cy": -0.8, "cz": 426.0, "hx": 14.0, "hz": 14.0},
	{"id": "VILLA_1", "fam": "A11", "cx": 280.0, "cy": -0.8, "cz": 441.0, "hx": 14.0, "hz": 14.0},
	{"id": "VILLA_2", "fam": "A11", "cx": 280.0, "cy": -0.8, "cz": 456.0, "hx": 14.0, "hz": 14.0},
	{"id": "VILLA_3", "fam": "A11", "cx": 276.0, "cy": -0.8, "cz": 471.0, "hx": 14.0, "hz": 14.0},
	{"id": "ISLAND_LOBBY", "fam": "A11", "cx": 263.5, "cy": -0.7, "cz": 421.0, "hx": 15.5, "hz": 14.0},
	{"id": "TREEHOUSE_1", "fam": "A12", "cx": -44.0, "cy": 6.8, "cz": 480.0, "hx": 14.0, "hz": 14.0},
	{"id": "TREEHOUSE_2", "fam": "A12", "cx": -21.0, "cy": 8.8, "cz": 481.0, "hx": 14.0, "hz": 14.0},
	{"id": "TREEHOUSE_3", "fam": "A12", "cx": -39.0, "cy": 7.6, "cz": 501.0, "hx": 14.0, "hz": 14.0},
	{"id": "TREEHOUSE_4", "fam": "A12", "cx": -17.0, "cy": 8.6, "cz": 501.0, "hx": 14.0, "hz": 14.0},
	{"id": "FOREST_LODGE", "fam": "A12", "cx": -75.0, "cy": 1.4, "cz": 471.0, "hx": 14.0, "hz": 14.0},
	{"id": "FOREST_OBSERVATORY", "fam": "A12", "cx": -59.0, "cy": 4.1, "cz": 516.0, "hx": 14.0, "hz": 14.0},
	{"id": "AZURE_LIGHT", "fam": "A2", "cx": 178.0, "cy": 17.2, "cz": 18.0, "hx": 18.0, "hz": 16.0},
	{"id": "AZURE_WEAVE", "fam": "A2", "cx": 154.0, "cy": 9.2, "cz": 84.0, "hx": 17.0, "hz": 15.0},
	{"id": "AZURE_WATER", "fam": "A2", "cx": 223.0, "cy": 9.2, "cz": 126.0, "hx": 19.0, "hz": 17.0},
	{"id": "AZURE_GLASS", "fam": "A2", "cx": 359.0, "cy": 3.2, "cz": 162.0, "hx": 20.0, "hz": 15.0},
	{"id": "AZURE_TIDE", "fam": "A2", "cx": 385.0, "cy": 3.2, "cz": 246.0, "hx": 17.0, "hz": 15.0},
	{"id": "AZURE_MODEL", "fam": "A2", "cx": 347.0, "cy": 3.2, "cz": 289.0, "hx": 20.0, "hz": 17.0},
	{"id": "AZURE_SAIL", "fam": "A2", "cx": 193.0, "cy": 2.8, "cz": 267.0, "hx": 17.0, "hz": 14.0},
	{"id": "CASTLE_MATERIAL", "fam": "A10", "cx": -142.0, "cy": 4.2, "cz": 57.0, "hx": 15.0, "hz": 14.0},
	{"id": "CASTLE_DISPLAY", "fam": "A10", "cx": -83.0, "cy": 4.2, "cz": 57.0, "hx": 15.0, "hz": 14.0},
	{"id": "CASTLE_TEA", "fam": "A10", "cx": -145.0, "cy": 5.8, "cz": 35.0, "hx": 14.0, "hz": 14.0},
	{"id": "CABLE_LOWER", "fam": "A8", "cx": -288.0, "cy": 13.9, "cz": -116.0, "hx": 18.0, "hz": 15.0},
	{"id": "CABLE_UPPER", "fam": "A8", "cx": -60.0, "cy": 70.1, "cz": -358.0, "hx": 18.0, "hz": 15.0},
	{"id": "LIGHTHOUSE", "fam": "A13", "cx": 360.0, "cy": 9.6, "cz": 383.0, "hx": 14.0, "hz": 14.0},
	{"id": "CREEK_TEA", "fam": "A13", "cx": -194.0, "cy": 3.3, "cz": -190.0, "hx": 14.0, "hz": 14.0},
]


var _pool_center := Vector3.INF
var _pool_size := Vector2.ZERO
var _pool_surface: ShaderMaterial
var _nb_cx := PackedFloat32Array()
var _nb_cz := PackedFloat32Array()
var _nb_hx := PackedFloat32Array()
var _nb_hz := PackedFloat32Array()
var _nb_fam := PackedStringArray()
var _nb_min_x := INF
var _nb_max_x := -INF
var _nb_min_z := INF
var _nb_max_z := -INF


func _init_natv_lookup() -> void:
	var cnt: int = NATV_BUILDINGS.size()
	_nb_cx.resize(cnt)
	_nb_cz.resize(cnt)
	_nb_hx.resize(cnt)
	_nb_hz.resize(cnt)
	_nb_fam.resize(cnt)
	_nb_min_x = INF
	_nb_max_x = -INF
	_nb_min_z = INF
	_nb_max_z = -INF
	for i in range(cnt):
		var b: Dictionary = NATV_BUILDINGS[i]
		var cx: float = float(b["cx"])
		var cz: float = float(b["cz"])
		var hx: float = float(b["hx"])
		var hz: float = float(b["hz"])
		_nb_cx[i] = cx
		_nb_cz[i] = cz
		_nb_hx[i] = hx
		_nb_hz[i] = hz
		_nb_fam[i] = String(b["fam"])
		_nb_min_x = minf(_nb_min_x, cx - hx)
		_nb_max_x = maxf(_nb_max_x, cx + hx)
		_nb_min_z = minf(_nb_min_z, cz - hz)
		_nb_max_z = maxf(_nb_max_z, cz + hz)


func setup(owner_layer: Node) -> void:
	if OS.get_cmdline_user_args().has("--restyle=0"):
		_restyle_disabled = true
		return
	layer = owner_layer
	_main = layer.main
	_world = layer.world
	_stream = layer.stream
	_init_natv_lookup()
	var bay: Dictionary = _world.get("spec").get("bay_layout", {})
	var pool: Dictionary = bay.get("play_pool", {})
	if not pool.is_empty():
		var center: Array = pool.center
		_pool_center = Vector3(center[0], float(center[1]) + float(bay.sea_y) + 0.01, center[2])
		_pool_size = Vector2(pool.size[0], pool.size[1])
		_pool_surface = ShaderMaterial.new()
		_pool_surface.shader = preload("res://scripts/renewal/restyle/shaders/play_pool_water.gdshader")
	_init_core_materials()


func _init_core_materials() -> void:
	_mats["beacon_sea_lantern"] = MCTex.get_cached_arch_mat("B3_beacon_sea_lantern", {
		"tex": "block/sea_lantern.png", "cap_tex": "block/sea_lantern.png",
		"tint": Color(0.92, 0.98, 1.0), "scale": 0.5, "rough": 0.38,
		"emit": 1.40, "emit_night": 2.10, "emit_col": Color(0.76, 0.96, 1.0),
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.20,
	})
	_mats["travel_deck"] = MCTex.get_cached_arch_mat("B3_travel_deck", {
		"tex": "block/oak_planks.png", "cap_tex": "block/stripped_oak_log.png",
		"tint": Color(0.96, 0.90, 0.80), "scale": 0.5, "rough": 0.84,
		"space_mode": 2.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["travel_stone"] = MCTex.get_cached_arch_mat("B3_travel_stone", {
		"tex": "block/stone_bricks.png", "cap_tex": "block/polished_andesite.png",
		"tint": Color(0.94, 0.94, 0.90), "scale": 0.5, "rough": 0.86,
		"space_mode": 2.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["travel_wood"] = MCTex.get_cached_arch_mat("B3_travel_wood", {
		"tex": "block/spruce_planks.png", "cap_tex": "block/spruce_log.png",
		"tint": Color(0.92, 0.84, 0.74), "scale": 0.5, "rough": 0.84,
		"space_mode": 2.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})


func _ensure_full_materials() -> void:
	if _full_mats_ready:
		return
	_full_mats_ready = true
	_init_materials()


func _init_materials() -> void:
	# 1. Streamed Cell_* voxel_surface (sk=1..5; sk=9 bamboo deferred to Batch 4)
	_mats["vox_1"] = MCTex.get_cached_arch_mat("B3_vox_wood", {
		"tex": "block/oak_planks.png", "cap_tex": "block/spruce_planks.png",
		"tint": Color(1.04, 1.00, 0.94), "scale": 0.5, "rough": 0.84,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.70,
	})
	_mats["vox_2"] = MCTex.get_cached_arch_mat("B3_vox_plaster", {
		"tex": "block/white_terracotta.png", "cap_tex": "block/calcite.png",
		"tint": Color(1.04, 1.02, 0.98), "scale": 0.5, "rough": 0.88,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.78,
	})
	_mats["vox_3"] = MCTex.get_cached_arch_mat("B3_vox_slate", {
		"tex": "block/deepslate_bricks.png", "cap_tex": "block/polished_deepslate.png",
		"tint": Color(1.12, 1.12, 1.15), "scale": 0.5, "rough": 0.76,
		"space_mode": 1.0, "cap_axis_mode": 3, "damp_mode": 0.0, "vcol_strength": 0.36,
	})
	_mats["vox_4"] = MCTex.get_cached_arch_mat("B3_vox_stone", {
		"tex": "block/stone_bricks.png", "cap_tex": "block/polished_andesite.png",
		"tint": Color(1.04, 1.03, 1.00), "scale": 0.5, "rough": 0.86,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.68,
	})
	_mats["vox_5"] = MCTex.get_cached_arch_mat("B3_vox_fabric", {
		"tex": "block/white_wool.png", "cap_tex": "block/white_wool.png",
		"tint": Color(1.02, 1.01, 0.98), "scale": 0.5, "rough": 0.92,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.80,
	})

	# 2. Shared Architectural Family Materials (space_mode=1.0 scaled_local for Box/Cylinder/Prism)
	# Reuse vox_2 for white plaster, vox_4 for stone plinth, vox_1 for oak deck to keep material count compact!
	_mats["wall_white_plaster"] = _mats["vox_2"]
	_mats["stone_plinth"] = _mats["vox_4"]
	_mats["wood_oak_deck"] = _mats["vox_1"]

	_mats["wall_calcite"] = MCTex.get_cached_arch_mat("B3_wall_calcite", {
		"tex": "block/calcite.png", "cap_tex": "block/quartz_bricks.png",
		"tint": Color(1.02, 1.01, 0.98), "scale": 0.5, "rough": 0.84,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.70,
	})
	_mats["wall_sandstone"] = MCTex.get_cached_arch_mat("B3_wall_sandstone", {
		"tex": "block/sandstone.png", "cap_tex": "block/cut_sandstone.png",
		"tint": Color(1.02, 0.98, 0.90), "scale": 0.5, "rough": 0.86,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.65,
	})
	_mats["wall_cut_sandstone"] = MCTex.get_cached_arch_mat("B3_wall_cut_sandstone", {
		"tex": "block/cut_sandstone.png", "cap_tex": "block/sandstone_top.png",
		"tint": Color(1.00, 0.97, 0.90), "scale": 0.5, "rough": 0.86,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.65,
	})
	_mats["wall_tuff"] = MCTex.get_cached_arch_mat("B3_wall_tuff", {
		"tex": "block/tuff_bricks.png", "cap_tex": "block/polished_andesite.png",
		"tint": Color(1.04, 1.05, 1.06), "scale": 0.5, "rough": 0.86,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.55,
	})
	_mats["wall_brick"] = MCTex.get_cached_arch_mat("B3_wall_brick", {
		"tex": "block/bricks.png", "cap_tex": "block/stone_bricks.png",
		"tint": Color(1.04, 0.96, 0.92), "scale": 0.5, "rough": 0.86,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.38,
	})
	_mats["wall_spruce_log"] = MCTex.get_cached_arch_mat("B3_wall_spruce_log", {
		"tex": "block/spruce_log.png", "cap_tex": "block/stripped_spruce_log.png",
		"tint": Color(1.08, 1.02, 0.94), "scale": 0.5, "rough": 0.84,
		"space_mode": 1.0, "cap_axis_mode": 2, "damp_mode": 0.0, "vcol_strength": 0.35,
	})
	_mats["wall_mud_brick"] = MCTex.get_cached_arch_mat("B3_wall_mud_brick", {
		"tex": "block/mud_bricks.png", "cap_tex": "block/packed_mud.png",
		"tint": Color(1.04, 0.98, 0.92), "scale": 0.5, "rough": 0.88,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.45,
	})
	_mats["wall_bamboo"] = MCTex.get_cached_arch_mat("B3_wall_bamboo", {
		"tex": "block/bamboo_planks.png", "cap_tex": "block/bamboo_mosaic.png",
		"tint": Color(1.02, 0.98, 0.88), "scale": 0.5, "rough": 0.82,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.48,
	})
	_mats["wall_oak_log"] = MCTex.get_cached_arch_mat("B3_wall_oak_log", {
		"tex": "block/oak_log.png", "cap_tex": "block/oak_log_top.png",
		"tint": Color(1.06, 1.00, 0.92), "scale": 0.5, "rough": 0.86,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.38,
	})
	_mats["wall_white_concrete"] = MCTex.get_cached_arch_mat("B3_wall_white_concrete", {
		"tex": "block/white_concrete.png", "cap_tex": "block/calcite.png",
		"tint": Color(1.02, 1.02, 1.00), "scale": 0.5, "rough": 0.82,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.72,
	})

	# Roofs
	_mats["roof_copper"] = MCTex.get_cached_arch_mat("B3_roof_copper", {
		"tex": "block/oxidized_cut_copper.png", "cap_tex": "block/dark_prismarine.png",
		"tint": Color(0.96, 1.02, 1.00), "scale": 0.5, "rough": 0.72,
		"space_mode": 1.0, "cap_axis_mode": 3, "damp_mode": 0.0, "vcol_strength": 0.38,
	})
	_mats["roof_terracotta"] = MCTex.get_cached_arch_mat("B3_roof_terracotta", {
		"tex": "block/terracotta.png", "cap_tex": "block/bricks.png",
		"tint": Color(1.04, 0.96, 0.90), "scale": 0.5, "rough": 0.82,
		"space_mode": 1.0, "cap_axis_mode": 3, "damp_mode": 0.0, "vcol_strength": 0.38,
	})
	_mats["roof_deepslate"] = _mats["vox_3"]
	_mats["roof_andesite"] = MCTex.get_cached_arch_mat("B3_roof_andesite", {
		"tex": "block/andesite.png", "cap_tex": "block/light_gray_terracotta.png",
		"tint": Color(1.02, 1.00, 0.96), "scale": 0.5, "rough": 0.84,
		"space_mode": 1.0, "cap_axis_mode": 3, "damp_mode": 0.0, "vcol_strength": 0.55,
	})
	_mats["roof_dark_oak"] = MCTex.get_cached_arch_mat("B3_roof_dark_oak", {
		"tex": "block/dark_oak_planks.png", "cap_tex": "block/spruce_planks.png",
		"tint": Color(1.10, 1.04, 0.96), "scale": 0.5, "rough": 0.82,
		"space_mode": 1.0, "cap_axis_mode": 3, "damp_mode": 0.0, "vcol_strength": 0.35,
	})
	_mats["roof_prismarine"] = MCTex.get_cached_arch_mat("B3_roof_prismarine", {
		"tex": "block/dark_prismarine.png", "cap_tex": "block/weathered_cut_copper.png",
		"tint": Color(0.98, 1.04, 1.00), "scale": 0.5, "rough": 0.72,
		"space_mode": 1.0, "cap_axis_mode": 3, "damp_mode": 0.0, "vcol_strength": 0.36,
	})
	_mats["roof_thatch"] = MCTex.get_cached_arch_mat("B3_roof_thatch", {
		"tex": "block/hay_block_side.png", "cap_tex": "block/hay_block_top.png",
		"tint": Color(0.98, 0.92, 0.78), "scale": 0.5, "rough": 0.90,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.42,
	})
	_mats["roof_moss"] = MCTex.get_cached_arch_mat("B3_roof_moss", {
		"tex": "block/moss_block.png", "cap_tex": "block/spruce_planks.png",
		"tint": Color(0.98, 1.02, 0.94), "scale": 0.5, "rough": 0.90,
		"space_mode": 1.0, "cap_axis_mode": 3, "damp_mode": 0.0, "vcol_strength": 0.38,
	})

	# Wood, Trim, Poles, Lanterns
	_mats["wood_spruce"] = MCTex.get_cached_arch_mat("B3_wood_spruce", {
		"tex": "block/spruce_planks.png", "cap_tex": "block/stripped_spruce_log.png",
		"tint": Color(1.04, 0.98, 0.92), "scale": 0.5, "rough": 0.84,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.48,
	})
	_mats["wood_crimson"] = MCTex.get_cached_arch_mat("B3_wood_crimson", {
		"tex": "block/crimson_planks.png", "cap_tex": "block/red_terracotta.png",
		"tint": Color(1.02, 0.78, 0.72), "scale": 0.5, "rough": 0.78,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.35,
	})
	_mats["trim_azure"] = MCTex.get_cached_arch_mat("B3_trim_azure", {
		"tex": "block/blue_terracotta.png", "cap_tex": "block/cyan_terracotta.png",
		"tint": Color(0.96, 1.02, 1.06), "scale": 0.5, "rough": 0.82,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.40,
	})
	_mats["trim_red"] = MCTex.get_cached_arch_mat("B3_trim_red", {
		"tex": "block/red_terracotta.png", "cap_tex": "block/bricks.png",
		"tint": Color(1.04, 0.88, 0.84), "scale": 0.5, "rough": 0.82,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.36,
	})
	_mats["metal_pole"] = MCTex.get_cached_arch_mat("B3_metal_pole", {
		"tex": "block/polished_deepslate.png", "cap_tex": "block/iron_block.png",
		"tint": Color(0.92, 0.96, 0.98), "scale": 0.5, "rough": 0.52, "metal": 0.45,
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.30,
	})
	_mats["lantern_glow"] = MCTex.get_cached_arch_mat("B3_lantern_glow", {
		"tex": "block/glowstone.png", "cap_tex": "block/ochre_froglight_side.png",
		"tint": Color(1.0, 0.94, 0.78), "scale": 0.5, "rough": 0.42,
		"emit": 1.35, "emit_night": 1.95, "emit_col": Color(1.0, 0.80, 0.44),
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.25,
	})
	_mats["beacon_sea_lantern"] = MCTex.get_cached_arch_mat("B3_beacon_sea_lantern", {
		"tex": "block/sea_lantern.png", "cap_tex": "block/sea_lantern.png",
		"tint": Color(0.92, 0.98, 1.0), "scale": 0.5, "rough": 0.38,
		"emit": 1.40, "emit_night": 2.10, "emit_col": Color(0.76, 0.96, 1.0),
		"space_mode": 1.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.20,
	})

	# 3. PrecisionLibrary & craft160 (space_mode=0.0 mesh_vertex)
	_mats["pl_stone_dark"] = MCTex.get_cached_arch_mat("B3_pl_stone_dark", {
		"tex": "block/deepslate_tiles.png", "cap_tex": "block/polished_deepslate.png",
		"tint": Color(0.86, 0.94, 0.92), "scale": 0.55, "rough": 0.76,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_tile_cyan"] = MCTex.get_cached_arch_mat("B3_pl_tile_cyan", {
		"tex": "block/oxidized_cut_copper.png", "cap_tex": "block/dark_prismarine.png",
		"tint": Color(0.88, 0.96, 0.92), "scale": 0.55, "rough": 0.68,
		"space_mode": 0.0, "cap_axis_mode": 3, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_stone_light"] = MCTex.get_cached_arch_mat("B3_pl_stone_light", {
		"tex": "block/polished_andesite.png", "cap_tex": "block/stone_bricks.png",
		"tint": Color(0.96, 0.94, 0.88), "scale": 0.55, "rough": 0.84,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_wood_dark"] = MCTex.get_cached_arch_mat("B3_pl_wood_dark", {
		"tex": "block/dark_oak_planks.png", "cap_tex": "block/stripped_dark_oak_log.png",
		"tint": Color(0.96, 0.88, 0.82), "scale": 0.55, "rough": 0.78,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_wood_warm"] = MCTex.get_cached_arch_mat("B3_pl_wood_warm", {
		"tex": "block/spruce_planks.png", "cap_tex": "block/stripped_spruce_log.png",
		"tint": Color(0.96, 0.90, 0.82), "scale": 0.55, "rough": 0.80,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_wood_red"] = MCTex.get_cached_arch_mat("B3_pl_wood_red", {
		"tex": "block/crimson_planks.png", "cap_tex": "block/stripped_mangrove_log.png",
		"tint": Color(0.96, 0.64, 0.56), "scale": 0.55, "rough": 0.74,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_porcelain"] = MCTex.get_cached_arch_mat("B3_pl_porcelain", {
		"tex": "block/quartz_block_side.png", "cap_tex": "block/calcite.png",
		"tint": Color(0.96, 0.94, 0.88), "scale": 0.55, "rough": 0.54, "spec": 0.35,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_linen"] = MCTex.get_cached_arch_mat("B3_pl_linen", {
		"tex": "block/white_wool.png", "cap_tex": "block/white_wool.png",
		"tint": Color(0.94, 0.88, 0.76), "scale": 0.55, "rough": 0.92,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_gold"] = MCTex.get_cached_arch_mat("B3_pl_gold", {
		"tex": "block/gold_block.png", "cap_tex": "block/gold_block.png",
		"tint": Color(0.96, 0.86, 0.58), "scale": 0.55, "rough": 0.38, "metal": 0.65,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_copper"] = MCTex.get_cached_arch_mat("B3_pl_copper", {
		"tex": "block/cut_copper.png", "cap_tex": "block/cut_copper.png",
		"tint": Color(0.92, 0.82, 0.64), "scale": 0.55, "rough": 0.50, "metal": 0.45,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["pl_celadon"] = MCTex.get_cached_arch_mat("B3_pl_celadon", {
		"tex": "block/prismarine_bricks.png", "cap_tex": "block/oxidized_cut_copper.png",
		"tint": Color(0.84, 0.95, 0.90), "scale": 0.55, "rough": 0.70,
		"space_mode": 0.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})

	# 4. far.scn FarRealRoofsAndDecks (ArrayMesh, vcol=true) + TravelRoutes (space_mode=2.0 world)
	_mats["far_roof_deck"] = MCTex.get_cached_arch_mat("B3_far_roof_deck", {
		"tex": "block/polished_andesite.png", "cap_tex": "block/stone_bricks.png",
		"tint": Color(1.04, 1.02, 0.98), "scale": 0.45, "rough": 0.86,
		"space_mode": 2.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.82,
	})
	_mats["travel_deck"] = MCTex.get_cached_arch_mat("B3_travel_deck", {
		"tex": "block/oak_planks.png", "cap_tex": "block/stripped_oak_log.png",
		"tint": Color(0.96, 0.90, 0.80), "scale": 0.5, "rough": 0.84,
		"space_mode": 2.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["travel_stone"] = MCTex.get_cached_arch_mat("B3_travel_stone", {
		"tex": "block/stone_bricks.png", "cap_tex": "block/polished_andesite.png",
		"tint": Color(0.94, 0.94, 0.90), "scale": 0.5, "rough": 0.86,
		"space_mode": 2.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})
	_mats["travel_wood"] = MCTex.get_cached_arch_mat("B3_travel_wood", {
		"tex": "block/spruce_planks.png", "cap_tex": "block/spruce_log.png",
		"tint": Color(0.92, 0.84, 0.74), "scale": 0.5, "rough": 0.84,
		"space_mode": 2.0, "cap_axis_mode": 0, "damp_mode": 0.0, "vcol_strength": 0.0,
	})

	# 5. Translucent Glass (NEVER opaque! alpha clamped in [0.12..0.48])
	_mats["glass_clear"] = MCTex.get_cached_glass_mat("B3_glass_clear", {
		"tex": "block/glass.png", "tint": Color(0.78, 0.92, 0.94, 0.26), "alpha": 0.26,
		"scale": 0.5, "rough": 0.08, "spec": 0.88,
		"emit": 0.02, "emit_night": 0.42, "emit_col": Color(1.0, 0.82, 0.50),
		"space_mode": 1.0, "vcol_strength": 0.15,
	})
	_mats["glass_azure"] = MCTex.get_cached_glass_mat("B3_glass_azure", {
		"tex": "block/light_blue_stained_glass.png", "tint": Color(0.74, 0.90, 0.98, 0.28), "alpha": 0.28,
		"scale": 0.5, "rough": 0.08, "spec": 0.88,
		"emit": 0.03, "emit_night": 0.46, "emit_col": Color(0.95, 0.84, 0.56),
		"space_mode": 1.0, "vcol_strength": 0.15,
	})
	_apply_palette_rebalance()


func _apply_palette_rebalance() -> void:
	var cfg := MCTex.get_palette_config()
	if cfg.is_empty():
		return
	# Note: "architecture" / "foliage" / "petals" are already applied inside MCTex;
	# only apply explicit optional "batch3" overrides here to avoid double-scaling.
	var b3_raw: Variant = cfg.get("batch3", null)
	if not (b3_raw is Dictionary):
		return
	var b3_cfg := b3_raw as Dictionary
	var sat_scale: float = float(b3_cfg.get("saturation_scale", 1.0))
	var val_scale: float = float(b3_cfg.get("value_scale", 1.0))
	var tints_raw: Variant = b3_cfg.get("tints", {})
	var tints: Dictionary = tints_raw if tints_raw is Dictionary else {}
	for k in _mats.keys():
		var mat: Variant = _mats[k]
		if not (mat is ShaderMaterial):
			continue
		var smat := mat as ShaderMaterial
		var param_name := "tint_color"
		var cur_v: Variant = smat.get_shader_parameter("tint_color")
		if not (cur_v is Color):
			param_name = "tint"
			cur_v = smat.get_shader_parameter("tint")
		if cur_v is Color:
			var col := cur_v as Color
			if absf(sat_scale - 1.0) > 0.001 or absf(val_scale - 1.0) > 0.001:
				col = Color.from_hsv(col.h, clampf(col.s * sat_scale, 0.0, 1.0), clampf(col.v * val_scale, 0.0, 2.0), col.a)
			var override_c: Variant = tints.get(str(k), tints.get(smat.resource_name, null))
			if override_c is Array and (override_c as Array).size() >= 3:
				var arr := override_c as Array
				col = Color(float(arr[0]), float(arr[1]), float(arr[2]), col.a)
			elif override_c is String:
				col = Color.from_string(str(override_c), col)
			smat.set_shader_parameter(param_name, col)


func apply() -> void:
	if _restyle_disabled or _main == null:
		return
	_connect_tree_hooks()
	if layer != null and layer.get("sky_island") != null:
		_ensure_full_materials()
		_restyle_s2_untouched()
	if layer.get("sky_expansion") != null and layer.get("sky_expansion").has_method("is_fully_ready") and bool(layer.get("sky_expansion").call("is_fully_ready")):
		_ensure_full_materials()
		_sky_exp_done = true
		_restyle_sky_expansion()
	_restyle_travel_play()
	if _main.get("bay") != null:
		_ensure_full_materials()
		_restyle_bay_life()
	_cache_theme_facades()
	_sanitize_theme_facades()
	_prewarm_pending_init = true
	print("BATCH3_RESTYLE_APPLIED ", JSON.stringify(_stats))


func on_external_sector_mounted(mounted_node: Node = null, sid: String = "") -> void:
	if _restyle_disabled or _main == null:
		return
	_ensure_full_materials()
	if not _sky_exp_done and (sid == "sky_expansion" or sid.is_empty()) and layer != null and layer.get("sky_expansion") != null:
		_sky_exp_done = true
		_restyle_sky_expansion()
	if mounted_node != null and is_instance_valid(mounted_node):
		_register_omni_lights_in(mounted_node)
		if sid == "twin_islands" or sid == "haien_park" or sid.is_empty():
			_sanitize_theme_facades()
	else:
		var w: Node = layer.get("world") as Node if layer != null else null
		if w != null:
			_register_omni_lights_in(w)
		if layer != null and layer.get("sky_island") is Node:
			_register_omni_lights_in(layer.get("sky_island") as Node)
		_sanitize_theme_facades()
	_sanitize_omni_lights()


func _process(delta: float) -> void:
	if _restyle_disabled or _stream == null:
		return
	_connect_tree_hooks()
	if _prewarm_pending_init and _main != null and bool(_main.get("active_game")):
		var p_node := layer.get("player") as CharacterBody3D if layer != null else null
		var moving := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D)
		if p_node != null and (p_node.velocity.x * p_node.velocity.x + p_node.velocity.z * p_node.velocity.z) > 0.25:
			moving = true
		if not moving:
			_prewarm_pending_init = false
			_ensure_full_materials()
			_init_prewarm_materials()
			_enqueue_resident_stream_cells()
			_register_omni_lights_in(_main)
			_omni_late_rescan_done = true
			_sanitize_omni_lights()
	var cur_preset := 0
	if layer != null and layer.get("restyle_atmosphere") != null:
		cur_preset = int(layer.restyle_atmosphere.get("active_preset"))
	if cur_preset != _last_preset:
		_last_preset = cur_preset
		_sanitize_theme_facades()
		_sanitize_omni_lights()
	elif cur_preset == 2 and get_viewport() != null:
		var vcam := get_viewport().get_camera_3d()
		if vcam != null and is_instance_valid(vcam) and vcam.global_position.distance_squared_to(_last_cam_cull_pos) > 256.0:
			_sanitize_omni_lights()

	_step_shader_prewarm()
	_flush_river_nature_pending(true)

	if has_pending_work():
		_drain_work(SOFT_BUDGET_USEC, false)

	_scan_timer += delta
	if _scan_timer >= 0.05:
		_scan_timer = 0.0
		_check_dirty_cells(false)
		if _bay_life_dirty:
			_restyle_bay_life()

	_safety_scan_timer += delta
	if _safety_scan_timer >= 1.25:
		_safety_scan_timer = 0.0
		_enqueue_resident_stream_cells()

	_omni_guard_timer += delta
	if _omni_guard_timer >= 0.50:
		_omni_guard_timer = 0.0
		if not _omni_late_rescan_done and _main != null:
			_omni_late_rescan_done = true
			_register_omni_lights_in(_main)
		_sanitize_omni_lights()


## Force immediate settlement & restyling of all currently resident cells (used by batch3_verify.gd after ready_near).
func flush_pending_cells() -> void:
	_flush_river_nature_pending(false)
	if _restyle_disabled or _stream == null:
		return
	if layer != null:
		var cl: Node = layer.get("coral_landscape") as Node
		if cl != null and cl.has_method("_sync_cells"):
			cl.call("_sync_cells")
		var riv: Node = layer.get("rivers") as Node
		if riv != null and riv.has_method("flush_pending"):
			riv.call("flush_pending")
	_scan_loaded_world(true)
	_drain_work(0, true)
	_restyle_bay_life()
	_sanitize_theme_facades()
	_sanitize_omni_lights()


func has_pending_work() -> bool:
	return not _cell_queue.is_empty() or not _cell_scan_jobs.is_empty() or not _node_queue.is_empty() or not _split_jobs.is_empty()


func has_near_pending(center: Vector3, radius: float) -> bool:
	var r2 := (radius + 140.0) * (radius + 140.0)
	for row in _dirty_cells.values():
		var ref: WeakRef = row.get("ref") as WeakRef
		var n: Node = ref.get_ref() as Node if ref != null else null
		if n is Node3D and is_instance_valid(n):
			var gp := (n as Node3D).global_position
			var dx := gp.x - center.x
			var dz := gp.z - center.z
			if dx * dx + dz * dz <= r2:
				return true
	for item in _cell_queue:
		var p: Vector3 = item.get("pos", Vector3.ZERO)
		var dx := p.x - center.x
		var dz := p.z - center.z
		if dx * dx + dz * dz <= r2:
			return true
	return not _cell_scan_jobs.is_empty() or not _node_queue.is_empty() or not _split_jobs.is_empty()


func flush_near_budgeted(center: Vector3, radius: float, max_usec: int = 2500) -> bool:
	if _restyle_disabled or _stream == null:
		return false
	_has_priority_focus = true
	_priority_focus = center
	_enqueue_resident_stream_cells(center, radius + 140.0)
	_check_dirty_cells(true, center, radius + 140.0)
	_flush_river_nature_pending(true, center, radius + 140.0, max_usec)
	_drain_work(max_usec, false)
	_has_priority_focus = false
	return has_near_pending(center, radius)


func _can_adapt_river_nature_fast(cell: Node3D) -> bool:
	var cname := String(cell.name)
	if cname.begins_with("Far_"):
		return false
	return FileAccess.file_exists("res://scripts/renewal/rebuild/assets/river_patches/nature_%s_v5.json" % cname)


func _flush_river_nature_pending(budgeted: bool = true, focus: Vector3 = Vector3.ZERO, focus_r: float = -1.0, max_usec: int = SOFT_BUDGET_USEC) -> void:
	if layer == null:
		return
	var riv: Node = layer.get("rivers") as Node
	if riv == null:
		return
	var np: Variant = riv.get("_nature_pending")
	if not (np is Dictionary):
		return
	var dict := np as Dictionary
	if dict.is_empty():
		return
	var nat: Variant = riv.get("nature")
	var span := FrameBudget.begin_span() if budgeted else 0
	var done := 0
	for k in dict.keys():
		if budgeted:
			if done >= 1 or not FrameBudget.has_budget(600, max_usec, "batch3"):
				break
		var row: Variant = dict[k]
		if row is Dictionary and (row as Dictionary).has("ref"):
			var ref: WeakRef = (row as Dictionary)["ref"] as WeakRef
			var cell: Node3D = ref.get_ref() as Node3D if ref != null else null
			if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
				dict.erase(k)
			elif cell.has_meta("b3_nature_done"):
				dict.erase(k)
			elif focus_r > 0.0 and _cell_world_pos(cell).distance_to(focus) > focus_r:
				continue
			elif nat != null and nat.has_method("adapt"):
				dict.erase(k)
				cell.set_meta("b3_nature_done", true)
				if budgeted and not _can_adapt_river_nature_fast(cell):
					continue
				if not nat.has_method("relevant") or bool(nat.relevant(cell)):
					var detail := FrameBudget.begin_detail()
					nat.adapt(cell)
					FrameBudget.end_detail(detail, "batch3/river")
					done += 1
					if budgeted:
						break
		else:
			dict.erase(k)
	if budgeted:
		FrameBudget.end_span(span, "batch3")


func _ensure_river_nature_adapted(cell_node: Node, force_all: bool = true) -> void:
	if layer == null or not (cell_node is Node3D) or not cell_node.is_inside_tree():
		return
	if cell_node.has_meta("b3_nature_done"):
		return
	cell_node.set_meta("b3_nature_done", true)
	var cell3d := cell_node as Node3D
	var riv: Node = layer.get("rivers") as Node
	if riv == null:
		return
	var np: Variant = riv.get("_nature_pending")
	if np is Dictionary:
		(np as Dictionary).erase(cell_node.get_instance_id())
	if not force_all and not _can_adapt_river_nature_fast(cell3d):
		return
	var nat: Variant = riv.get("nature")
	if nat != null and nat.has_method("adapt"):
		if not nat.has_method("relevant") or bool(nat.relevant(cell3d)):
			var detail := FrameBudget.begin_detail()
			nat.adapt(cell3d)
			FrameBudget.end_detail(detail, "batch3/river")


func _cache_theme_facades() -> void:
	_facade_mats.clear()
	if layer == null:
		return
	var w: Node = layer.get("world") as Node
	if w == null:
		return
	var seen: Dictionary = {}
	for node in w.find_children("Facade_*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or _is_station_protected(mi):
			continue
		for s in range(mi.mesh.get_surface_count()):
			var m: Material = mi.get_active_material(s)
			if m is ShaderMaterial:
				var sm := m as ShaderMaterial
				if sm.shader != null and sm.shader.resource_path.get_file() == "mc_arch_block.gdshader":
					var mid: int = sm.get_instance_id()
					if not seen.has(mid):
						seen[mid] = true
						_facade_mats.append(sm)


func _sanitize_theme_facades() -> void:
	if _facade_mats.is_empty():
		_cache_theme_facades()
	for sm in _facade_mats:
		if sm != null and is_instance_valid(sm):
			sm.set_shader_parameter("rain_factor", 0.0)
			sm.set_shader_parameter("metallic_val", 0.0)
			sm.set_shader_parameter("specular_val", 0.0)
			sm.set_shader_parameter("roughness_val", 0.90)


func _register_omni_lights_in(root: Node) -> void:
	if root == null:
		return
	for node in root.find_children("*", "OmniLight3D", true, false):
		var lgt := node as OmniLight3D
		if lgt == null or not is_instance_valid(lgt):
			continue
		var lid: int = lgt.get_instance_id()
		if not _known_omni_ids.has(lid):
			_known_omni_ids[lid] = true
			_omni_lights.append(weakref(lgt))


func _sanitize_omni_lights() -> void:
	var is_night := false
	if layer != null and layer.get("restyle_atmosphere") != null:
		is_night = (int(layer.restyle_atmosphere.get("active_preset")) == 2)
		_last_preset = int(layer.restyle_atmosphere.get("active_preset"))
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var has_cam := (cam != null and is_instance_valid(cam))
	var cam_pos := cam.global_position if has_cam else Vector3.ZERO
	if has_cam:
		_last_cam_cull_pos = cam_pos
	var active: Array[WeakRef] = []
	var cell_candidates: Array[Dictionary] = []
	_known_omni_ids.clear()
	for wr in _omni_lights:
		if wr == null:
			continue
		var lgt := wr.get_ref() as OmniLight3D
		if lgt == null or not is_instance_valid(lgt):
			continue
		active.append(wr)
		_known_omni_ids[lgt.get_instance_id()] = true
		var p_nm := str(lgt.get_parent().name) if lgt.get_parent() != null else ""
		if p_nm == "BazaarFestivalLights":
			_sanitize_omni_light(lgt, is_night, has_cam, cam_pos)
		elif p_nm == "PilotLanternLights":
			var p_in := (not has_cam) or (cam_pos.distance_squared_to(lgt.global_position) <= 135.0 * 135.0)
			lgt.visible = p_in and (lgt.light_energy > 0.01)
		else:
			if lgt.has_meta("demolished_light") or not is_night or lgt.light_energy <= 0.005:
				lgt.visible = false
			else:
				var d2 := cam_pos.distance_squared_to(lgt.global_position) if has_cam else 0.0
				if (not has_cam) or d2 <= 85.0 * 85.0:
					cell_candidates.append({"light": lgt, "d2": d2})
				else:
					lgt.visible = false
	if cell_candidates.size() > 48:
		cell_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d2"]) < float(b["d2"]))
	for ci in range(cell_candidates.size()):
		var clgt: OmniLight3D = cell_candidates[ci]["light"]
		if ci < 48:
			_sanitize_omni_light(clgt, is_night, has_cam, cam_pos)
		else:
			clgt.visible = false
	_omni_lights = active


func _sanitize_omni_light(light: OmniLight3D, is_night: bool, has_cam: bool = false, cam_pos: Vector3 = Vector3.ZERO) -> void:
	if light.has_meta("demolished_light"):
		light.visible = false
		return
	var p_nm := str(light.get_parent().name) if light.get_parent() != null else ""
	if p_nm == "BazaarFestivalLights":
		light.shadow_enabled = false
		light.distance_fade_enabled = false
		light.visible = (light.light_energy > 0.01)
		return
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 55.0
	light.distance_fade_length = 20.0
	if p_nm == "PilotLanternLights":
		light.visible = (light.light_energy > 0.01)
		return
	var in_range := (not has_cam) or (cam_pos.distance_squared_to(light.global_position) <= 85.0 * 85.0)
	light.visible = is_night and in_range and light.light_energy > 0.005
	if is_night and light.omni_range <= 7.5:
		light.omni_range = minf(light.omni_range, 2.5)


func _connect_tree_hooks() -> void:
	if _node_added_connected or get_tree() == null:
		return
	_node_added_connected = true
	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		disp.call("register_handler", 2, "batch3_restyle", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(), true, true, false)
		if not get_tree().node_added.is_connected(_on_tree_light_added):
			get_tree().node_added.connect(_on_tree_light_added)
		return
	if not get_tree().node_added.is_connected(_on_tree_node_added):
		get_tree().node_added.connect(_on_tree_node_added)


func _on_dispatch_cell(cell: Node, info: Dictionary) -> void:
	if _restyle_disabled or not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	if cell.has_meta("b3_cell_done"):
		return
	_mark_cell_dirty(cell, bool(info.get("is_far", false)), bool(info.get("is_roofs", false)))


func _on_tree_light_added(node: Node) -> void:
	if _restyle_disabled:
		return
	if node is OmniLight3D:
		var lgt := node as OmniLight3D
		var oid := lgt.get_instance_id()
		if not _known_omni_ids.has(oid):
			_known_omni_ids[oid] = true
			_omni_lights.append(weakref(lgt))
		var vcam := get_viewport().get_camera_3d() if get_viewport() != null else null
		var hcam := (vcam != null and is_instance_valid(vcam))
		_sanitize_omni_light(lgt, _last_preset == 2, hcam, vcam.global_position if hcam else Vector3.ZERO)
		return
	if _bay_life_root != null and is_instance_valid(_bay_life_root) and (node is MeshInstance3D or node is MultiMeshInstance3D):
		if node == _bay_life_root or _bay_life_root.is_ancestor_of(node):
			_bay_life_dirty = true


func _on_tree_node_added(node: Node) -> void:
	if _restyle_disabled:
		return
	if node is OmniLight3D:
		var lgt := node as OmniLight3D
		var oid := lgt.get_instance_id()
		if not _known_omni_ids.has(oid):
			_known_omni_ids[oid] = true
			_omni_lights.append(weakref(lgt))
		var vcam := get_viewport().get_camera_3d() if get_viewport() != null else null
		var hcam := (vcam != null and is_instance_valid(vcam))
		_sanitize_omni_light(lgt, _last_preset == 2, hcam, vcam.global_position if hcam else Vector3.ZERO)
		return
	# O(1) type-check fast-reject BEFORE any .name / str() / parent walk / meta lookup
	var is_target_leaf := (node is MeshInstance3D) or (node is MultiMeshInstance3D)
	if not is_target_leaf:
		if not (node is Node3D) or _stream == null:
			return
		var dp: Node = node.get_parent()
		if dp != _stream and (dp == null or dp.get_parent() != _stream):
			return
	if node.has_meta("b3_split_done") or node.has_meta("b3_mi_done") or node.has_meta("b3_deferred_foliage") or node.has_meta("b4_done"):
		return
	if _bay_life_root == null and _main != null:
		_bay_life_root = _main.get("bay") as Node
	if _bay_life_root != null and is_instance_valid(_bay_life_root):
		if node == _bay_life_root or _bay_life_root.is_ancestor_of(node):
			_bay_life_dirty = true
			return
	if _stream == null:
		return
	if _stream != node and not _stream.is_ancestor_of(node):
		return
	if _is_station_protected(node):
		return
	var nm_check := String(node.name)
	if nm_check.contains("_B3_") or nm_check.contains("_B4") or nm_check == "B3ShaderPrewarmVP":
		return
	# Walk up at most 6 hops to find owning Cell_* / Far_* / FarRealRoofsAndDecks*
	var cur: Node = node
	for _hop in range(6):
		if cur == null or cur == _stream:
			break
		var p: Node = cur.get_parent()
		var nm: String = String(cur.name)
		if p == _stream and nm.begins_with("Cell_"):
			_mark_cell_dirty(cur, false, false)
			return
		if p != null and p.name == "DistantWorld":
			if nm.begins_with("Far_"):
				_mark_cell_dirty(cur, true, false)
				return
			if nm.begins_with("FarRealRoofsAndDecks"):
				_mark_cell_dirty(cur, true, true)
				return
		cur = p


func _mark_cell_dirty(cell: Node, is_far: bool, is_roofs: bool) -> void:
	if not is_instance_valid(cell):
		return
	if node_is_b3_internal(cell):
		return
	var cid: int = cell.get_instance_id()
	if not _dirty_cells.has(cid):
		_dirty_cells[cid] = {
			"ref": weakref(cell),
			"is_far": is_far,
			"is_roofs": is_roofs,
			"last_frame": Engine.get_process_frames(),
			"wait": 0,
		}
	else:
		var row: Dictionary = _dirty_cells[cid]
		row["last_frame"] = Engine.get_process_frames()


func node_is_b3_internal(_n: Node) -> bool:
	return false


func _is_station_protected(node: Node) -> bool:
	var cur := node
	for _hop in range(8):
		if cur == null or not is_instance_valid(cur):
			break
		var nm := String(cur.name)
		if nm == "StationRebuild" or nm == "IslandArchRebuild" or nm == "FairyNaturePark" or nm == "SkyWhale" or nm == "CastleMainHub" or cur.is_in_group("station_rebuild") or cur.has_meta("station_rebuild") or cur.is_in_group("island_arch_rebuild") or cur.has_meta("island_arch_rebuild") or cur.is_in_group("castle_main_hub") or cur.has_meta("castle_main_hub"):
			return true
		cur = cur.get_parent()
	return false


func _is_b01_monument_pos(wpos: Vector3) -> bool:
	if absf(wpos.x - 294.5) <= 1.25 and absf(wpos.z - 252.0) <= 1.25:
		return true
	if absf(wpos.x - 283.3) <= 1.15 and absf(wpos.z - 243.75) <= 0.65 and wpos.y <= 5.5:
		return true
	return false


func _enqueue_resident_stream_cells(focus: Vector3 = Vector3.ZERO, focus_r: float = -1.0) -> void:
	if _stream == null:
		return
	var use_focus: bool = focus_r > 0.0
	var r2: float = focus_r * focus_r
	for c in _stream.get_children():
		var cname: String = String(c.name)
		if cname.begins_with("Cell_"):
			if use_focus and c is Node3D:
				var gp := _cell_world_pos(c)
				var dx := gp.x - focus.x
				var dz := gp.z - focus.z
				if dx * dx + dz * dz > r2:
					continue
			var cc := c.get_child_count()
			if cc <= 0:
				continue
			if c.has_meta("b3_cell_done"):
				continue
			_mark_cell_dirty(c, false, false)
		elif cname == "DistantWorld":
			for fc in c.get_children():
				var fname: String = String(fc.name)
				var fcc := fc.get_child_count()
				if fcc <= 0:
					continue
				if fname.begins_with("FarRealRoofsAndDecks"):
					if fc.has_meta("b3_cell_done"):
						continue
					_mark_cell_dirty(fc, true, true)
				elif fname.begins_with("Far_"):
					if use_focus and fc is Node3D:
						var fgp := _cell_world_pos(fc)
						var fdx := fgp.x - focus.x
						var fdz := fgp.z - focus.z
						if fdx * fdx + fdz * fdz > r2:
							continue
					if fc.has_meta("b3_cell_done"):
						continue
					_mark_cell_dirty(fc, true, false)


func _check_dirty_cells(force_near: bool = false, focus: Vector3 = Vector3.ZERO, focus_r: float = -1.0) -> void:
	if _dirty_cells.is_empty():
		return
	var fnow: int = Engine.get_process_frames()
	var to_erase: Array[int] = []
	for cid in _dirty_cells.keys():
		var row: Dictionary = _dirty_cells[cid]
		var wr: WeakRef = row.get("ref") as WeakRef
		var cell: Node = wr.get_ref() as Node if wr != null else null
		if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
			to_erase.append(cid)
			continue
		if _queued_cell_ids.has(cid):
			to_erase.append(cid)
			continue
		var is_far: bool = bool(row.get("is_far", false))
		var is_roofs: bool = bool(row.get("is_roofs", false))
		var near_hit := false
		if force_near and focus_r > 0.0 and cell is Node3D:
			var gp := _cell_world_pos(cell)
			near_hit = Vector2(gp.x - focus.x, gp.z - focus.z).length() <= focus_r
		if not near_hit:
			if fnow - int(row.get("last_frame", fnow)) < 2:
				continue
			var cname: String = String(cell.name)
			if _is_coral_cell_name(cname) and int(row.get("wait", 0)) < 45:
				var coral_ok := true
				for ch in cell.get_children():
					if ch is MultiMeshInstance3D:
						if not ch.has_meta("coral_art_checked"):
							coral_ok = false
						break
				if not coral_ok:
					row["wait"] = int(row.get("wait", 0)) + 1
					continue
		to_erase.append(cid)
		_enqueue_cell(cell, is_far, is_roofs)
	for cid in to_erase:
		_dirty_cells.erase(cid)


func _cell_world_pos(cell: Node) -> Vector3:
	if cell == null:
		return Vector3.ZERO
	var nm := String(cell.name)
	if nm.begins_with("Cell_") or nm.begins_with("Far_"):
		var parts := nm.split("_")
		if parts.size() == 3 and parts[1].is_valid_int() and parts[2].is_valid_int():
			return Vector3((float(int(parts[1])) + 0.5) * 96.0, 0.0, (float(int(parts[2])) + 0.5) * 96.0)
	if cell is Node3D:
		return (cell as Node3D).global_position
	return Vector3.ZERO


func _far_cell_needs_b3(cell: Node) -> bool:
	for ch in cell.get_children():
		var nm := String(ch.name)
		if not nm.begins_with("FarStrata_"):
			return true
	return false


func _enqueue_cell(cell: Node, is_far: bool, is_roofs: bool) -> void:
	if not is_instance_valid(cell):
		return
	_ensure_full_materials()
	if is_far and not is_roofs and not _far_cell_needs_b3(cell):
		cell.set_meta("b3_cell_done", true)
		cell.set_meta("b3_direct_cc", cell.get_child_count())
		var disp_f: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp_f != null and disp_f.has_method("on_cell_restyled"):
			disp_f.call("on_cell_restyled", cell, true)
		var b4_f: Variant = layer.get("batch4_restyle") if layer != null else null
		if b4_f != null and b4_f.has_method("on_b3_cell_done"):
			b4_f.call("on_b3_cell_done", cell, true)
		return
	var cid: int = cell.get_instance_id()
	if _queued_cell_ids.has(cid):
		return
	_queued_cell_ids[cid] = true
	_cell_refs[cid] = weakref(cell)
	var pos := _cell_world_pos(cell)
	_cell_queue.append({
		"ref": weakref(cell),
		"cid": cid,
		"is_far": is_far,
		"is_roofs": is_roofs,
		"pos": pos,
	})


func _focus_pos() -> Vector3:
	if _has_priority_focus:
		return _priority_focus
	if layer != null and layer.get("player") is Node3D and is_instance_valid(layer.player):
		return (layer.player as Node3D).global_position
	return Vector3.ZERO


func _pop_nearest_cell() -> Dictionary:
	if _cell_queue.size() <= 1:
		return _cell_queue.pop_back()
	var focus := _focus_pos()
	var best_idx := 0
	var best_d2 := INF
	for i in range(_cell_queue.size()):
		var p: Vector3 = _cell_queue[i].get("pos", Vector3.ZERO)
		var dx := p.x - focus.x
		var dz := p.z - focus.z
		var d2 := dx * dx + dz * dz
		if _has_priority_focus and bool(_cell_queue[i].get("is_far", false)):
			d2 += 1000000.0
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	var chosen: Dictionary = _cell_queue[best_idx]
	_cell_queue.remove_at(best_idx)
	return chosen


func _create_cell_scan_job(cell: Node, cid: int, is_far: bool, is_roofs: bool) -> Dictionary:
	var already_done: bool = cell.has_meta("b3_cell_done")
	if already_done:
		cell.remove_meta("b4_cell_done")
		cell.remove_meta("b3_cell_done")
	cell.set_meta("b3_direct_cc", cell.get_child_count())
	# +1 sentinel keeps cid alive until traversal finishes even if early items complete first.
	_cell_pending_cnt[cid] = int(_cell_pending_cnt.get(cid, 0)) + 1
	return {
		"cell_ref": weakref(cell),
		"cid": cid,
		"is_far": is_far,
		"is_roofs": is_roofs,
		"is_coral": _is_coral_cell_name(String(cell.name)),
		"stack": [cell],
	}


func _step_cell_scan_job(job: Dictionary, deadline_usec: int, force_all: bool) -> bool:
	var cwr: WeakRef = job.get("cell_ref") as WeakRef
	var cell: Node = cwr.get_ref() as Node if cwr != null else null
	var cid: int = int(job.get("cid", 0))
	if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
		_on_cell_item_done(cid)
		return true
	var is_far: bool = bool(job.get("is_far", false))
	var is_roofs: bool = bool(job.get("is_roofs", false))
	var is_coral_cell: bool = bool(job.get("is_coral", false))
	var stack: Array = job["stack"]
	var items_added := 0
	var visited := 0
	while not stack.is_empty():
		var raw_cur: Variant = stack.pop_back()
		if not is_instance_valid(raw_cur):
			continue
		var cur := raw_cur as Node
		if cur == null:
			continue
		var children: Array = cur.get_children()
		for i in range(children.size() - 1, -1, -1):
			var raw_ch: Variant = children[i]
			if not is_instance_valid(raw_ch):
				continue
			var ch := raw_ch as Node
			if ch == null:
				continue
			if ch is CollisionShape3D or ch is Area3D or ch is Label3D:
				continue
			if ch.has_meta("station_rebuild") or ch.is_in_group("station_rebuild") or ch.has_meta("island_arch_rebuild") or ch.is_in_group("island_arch_rebuild") or ch.has_meta("castle_main_hub") or ch.is_in_group("castle_main_hub") or String(ch.name) in ["StationRebuild", "IslandArchRebuild", "FairyNaturePark", "SkyWhale", "CastleMainHub"]:
				continue
			if ch is OmniLight3D:
				var lgt := ch as OmniLight3D
				var oid := lgt.get_instance_id()
				if not _known_omni_ids.has(oid):
					_known_omni_ids[oid] = true
					_omni_lights.append(weakref(lgt))
					_sanitize_omni_light(lgt, _last_preset == 2)
				continue
			if is_roofs:
				if ch is MeshInstance3D:
					var rmi := ch as MeshInstance3D
					rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if rmi.visibility_range_end <= 0.0:
						rmi.visibility_range_end = 540.0
					_node_queue.append({"ref": weakref(ch), "cid": cid, "is_far": true, "is_coral": false, "kind": "far_roof"})
					items_added += 1
				stack.append(ch)
			elif not is_far and ch.name == "ScenicWindmill130":
				_node_queue.append({"ref": weakref(ch), "cid": cid, "is_far": false, "is_coral": is_coral_cell, "kind": "windmill"})
				items_added += 1
			elif not is_far and ch.name == "CreekWaterwheel":
				_node_queue.append({"ref": weakref(ch), "cid": cid, "is_far": false, "is_coral": is_coral_cell, "kind": "waterwheel"})
				items_added += 1
			else:
				if ch is MultiMeshInstance3D:
					var cmmi := ch as MultiMeshInstance3D
					if is_far:
						cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						if cmmi.visibility_range_end <= 0.0:
							cmmi.visibility_range_end = 360.0
					if cmmi.visible and not cmmi.has_meta("b3_split_done") and not cmmi.has_meta("b3_mi_done") and not cmmi.has_meta("b3_deferred_foliage") and not String(cmmi.name).contains("_B3_"):
						_node_queue.append({"ref": weakref(ch), "cid": cid, "is_far": is_far, "is_coral": is_coral_cell, "kind": "mmi"})
						items_added += 1
				elif ch is MeshInstance3D:
					var cmi := ch as MeshInstance3D
					if is_far:
						cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						if cmi.visibility_range_end <= 0.0:
							cmi.visibility_range_end = 360.0
					if cmi.visible and not cmi.has_meta("b3_mi_done") and not String(cmi.name).contains("_B3_") and cmi.mesh != null:
						if cmi.mesh is QuadMesh or cmi.mesh is TextMesh:
							cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
							if not is_far and cmi.visibility_range_end <= 0.0:
								cmi.visibility_range_end = 95.0 if (cmi.mesh is TextMesh) else 120.0
						else:
							_node_queue.append({"ref": weakref(ch), "cid": cid, "is_far": is_far, "is_coral": is_coral_cell, "kind": "mi"})
							items_added += 1
				stack.append(ch)
		visited += 1
		if not force_all and (visited & 63) == 0 and Time.get_ticks_usec() >= deadline_usec - 150 and not stack.is_empty():
			if items_added > 0:
				_cell_pending_cnt[cid] = int(_cell_pending_cnt.get(cid, 0)) + items_added
			return false
	if items_added > 0:
		_cell_pending_cnt[cid] = int(_cell_pending_cnt.get(cid, 0)) + items_added
	_on_cell_item_done(cid)
	return true


func _on_cell_item_done(cid: int) -> void:
	if cid == 0 or not _cell_pending_cnt.has(cid):
		return
	var rem: int = int(_cell_pending_cnt[cid]) - 1
	if rem > 0:
		_cell_pending_cnt[cid] = rem
		return
	_cell_pending_cnt.erase(cid)
	_queued_cell_ids.erase(cid)
	var wr: Variant = _cell_refs.get(cid, null)
	_cell_refs.erase(cid)
	if wr is WeakRef:
		var cell: Node = (wr as WeakRef).get_ref() as Node
		if cell != null and is_instance_valid(cell) and cell.is_inside_tree():
			cell.set_meta("b3_cell_done", true)
			cell.set_meta("b3_direct_cc", cell.get_child_count())
			var gp_c: Node = cell.get_parent()
			var is_far_c: bool = gp_c != null and gp_c.name == &"DistantWorld"
			var disp_c: Variant = layer.get("stream_dispatcher") if layer != null else null
			if disp_c != null and disp_c.has_method("on_cell_restyled"):
				disp_c.call("on_cell_restyled", cell, is_far_c)
			var b4: Variant = layer.get("batch4_restyle") if layer != null else null
			if b4 != null and b4.has_method("on_b3_cell_done"):
				b4.call("on_b3_cell_done", cell, is_far_c)


func _mmi_rebuild_cap() -> int:
	return MAX_MMI_REBUILDS_BURST if FrameBudget.is_burst_active() else MAX_MMI_REBUILDS_PER_FRAME


func _drain_work(soft_cap_usec: int, force_all: bool) -> void:
	var span := FrameBudget.begin_span() if not force_all else 0
	var deadline_usec := (Time.get_ticks_usec() + mini(soft_cap_usec, FrameBudget.remaining_usec(soft_cap_usec, "batch3"))) if not force_all else 0
	if not force_all and deadline_usec <= span + FrameBudget.MIN_STEP_USEC:
		FrameBudget.end_span(span, "batch3")
		return
	_frame_template_loads = 0
	_frame_mmi_rebuilds = 0
	var rebuild_cap := _mmi_rebuild_cap()
	var steps := 0
	while has_pending_work():
		if not force_all and steps > 0 and Time.get_ticks_usec() >= deadline_usec - 200:
			break
		steps += 1
		if not _split_jobs.is_empty():
			var job: Dictionary = _split_jobs[0]
			if not force_all and _frame_mmi_rebuilds >= rebuild_cap and String(job.get("phase", "")) == "build":
				break
			var detail := FrameBudget.begin_detail()
			var done_job := _step_split_job(job, deadline_usec, force_all)
			FrameBudget.end_detail(detail, "batch3/split")
			if done_job:
				_split_jobs.pop_front()
				_on_cell_item_done(int(job.get("cid", 0)))
			continue
		if not _node_queue.is_empty():
			if not force_all and (_frame_template_loads >= 1 or _frame_mmi_rebuilds >= rebuild_cap) and String(_node_queue[0].get("kind", "")) == "mmi":
				if _cell_queue.is_empty() or _cell_scan_jobs.size() > 2:
					break
			else:
				var item: Dictionary = _node_queue.pop_front()
				var wr: WeakRef = item.get("ref") as WeakRef
				var n: Node = wr.get_ref() as Node if wr != null else null
				var cid: int = int(item.get("cid", 0))
				if n != null and is_instance_valid(n) and n.is_inside_tree():
					var kind: String = String(item.get("kind", ""))
					var detail := FrameBudget.begin_detail()
					var is_far: bool = bool(item.get("is_far", false))
					var is_coral: bool = bool(item.get("is_coral", false))
					if kind == "far_roof":
						var mi := n as MeshInstance3D
						if mi.mesh != null and not (mi.mesh is QuadMesh):
							mi.material_override = _mats["far_roof_deck"]
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
							if mi.visibility_range_end <= 0.0:
								mi.visibility_range_end = 360.0
							_stats["far_roofs"] = int(_stats["far_roofs"]) + 1
					elif kind == "windmill":
						_restyle_windmill(n)
					elif kind == "waterwheel":
						_restyle_waterwheel(n)
					elif kind == "mi":
						var mi := n as MeshInstance3D
						if is_far and mi.name.begins_with("FarRealRoofsAndDecks"):
							if not mi.has_meta("b3_mi_done"):
								mi.material_override = _mats["far_roof_deck"]
								mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
								mi.set_meta("b3_mi_done", true)
								_stats["far_roofs"] = int(_stats["far_roofs"]) + 1
						elif not (is_far and mi.name.begins_with("FarStrata")):
							_restyle_cell_mi(mi)
							if is_far:
								mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif kind == "mmi":
						var mmi := n as MultiMeshInstance3D
						if not is_far or (mmi.multimesh != null and mmi.multimesh.mesh != null and not (mmi.multimesh.mesh is QuadMesh)):
							_active_split_cell_id = cid
							_active_split_force = force_all
							_restyle_cell_mmi(mmi, is_far, is_coral)
							_active_split_cell_id = 0
							_active_split_force = true
					FrameBudget.end_detail(detail, "batch3/item_" + kind)
				_on_cell_item_done(cid)
				continue
		if not _cell_scan_jobs.is_empty():
			var sjob: Dictionary = _cell_scan_jobs[0]
			var detail := FrameBudget.begin_detail()
			var done_scan := _step_cell_scan_job(sjob, deadline_usec, force_all)
			FrameBudget.end_detail(detail, "batch3/cell_items")
			if done_scan:
				_cell_scan_jobs.pop_front()
			continue
		if not _cell_queue.is_empty():
			var cell_row: Dictionary = _pop_nearest_cell()
			var cwr: WeakRef = cell_row.get("ref") as WeakRef
			var cell: Node = cwr.get_ref() as Node if cwr != null else null
			var cid: int = int(cell_row.get("cid", 0))
			if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
				_queued_cell_ids.erase(cid)
				_cell_refs.erase(cid)
				continue
			var is_far: bool = bool(cell_row.get("is_far", false))
			var is_roofs: bool = bool(cell_row.get("is_roofs", false))
			if not is_roofs and not is_far and not cell.has_meta("b3_nature_done"):
				if not force_all and (steps > 1 or Time.get_ticks_usec() >= deadline_usec - 350):
					_cell_queue.push_front(cell_row)
					break
				_ensure_river_nature_adapted(cell, force_all)
				if not force_all and Time.get_ticks_usec() >= deadline_usec - 150:
					_cell_scan_jobs.append(_create_cell_scan_job(cell, cid, is_far, is_roofs))
					break
			var scan_job := _create_cell_scan_job(cell, cid, is_far, is_roofs)
			var detail := FrameBudget.begin_detail()
			var done_scan := _step_cell_scan_job(scan_job, deadline_usec, force_all)
			FrameBudget.end_detail(detail, "batch3/cell_items")
			if not done_scan:
				_cell_scan_jobs.append(scan_job)
	if not force_all:
		FrameBudget.end_span(span, "batch3")


func _init_prewarm_materials() -> void:
	_prewarm_mats.clear()
	_prewarm_done = false
	var seen: Dictionary = {}
	for m in _mats.values():
		if m is Material:
			var id := (m as Material).get_instance_id()
			if not seen.has(id):
				seen[id] = true
				_prewarm_mats.append(m as Material)
	if _pool_surface is Material:
		var pid := (_pool_surface as Material).get_instance_id()
		if not seen.has(pid):
			seen[pid] = true
			_prewarm_mats.append(_pool_surface as Material)


func _make_prewarm_mmi(box: BoxMesh, use_colors: bool, pos: Vector3) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.mesh = box
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, pos))
	if use_colors:
		mm.set_instance_color(0, Color(0.85, 0.85, 0.85, 1.0))
	mm.custom_aabb = AABB(pos - Vector3.ONE, Vector3(2.0, 2.0, 2.0))
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mmi


func _step_shader_prewarm() -> void:
	if _prewarm_done:
		return
	if DisplayServer.get_name() == "headless" or RenderingServer.get_rendering_device() == null:
		_prewarm_mats.clear()
		_prewarm_done = true
		return
	if _prewarm_mats.is_empty():
		if _prewarm_vp != null and is_instance_valid(_prewarm_vp):
			_prewarm_vp.queue_free()
		_prewarm_vp = null
		_prewarm_mi = null
		_prewarm_mmi_col = null
		_prewarm_mmi_plain = null
		_prewarm_done = true
		return
	if not FrameBudget.has_budget(250, SOFT_BUDGET_USEC, "batch3"):
		return
	if _prewarm_vp == null:
		_prewarm_vp = SubViewport.new()
		_prewarm_vp.name = "B3ShaderPrewarmVP"
		_prewarm_vp.size = Vector2i(4, 4)
		_prewarm_vp.own_world_3d = true
		_prewarm_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_prewarm_vp)
		var cam := Camera3D.new()
		cam.position = Vector3(0.0, 0.0, 3.0)
		_prewarm_vp.add_child(cam)
		var sun := DirectionalLight3D.new()
		sun.shadow_enabled = true
		_prewarm_vp.add_child(sun)
		var box := BoxMesh.new()
		box.size = Vector3(0.5, 0.5, 0.5)
		_prewarm_mi = MeshInstance3D.new()
		_prewarm_mi.mesh = box
		_prewarm_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_prewarm_vp.add_child(_prewarm_mi)
		_prewarm_mmi_col = _make_prewarm_mmi(box, true, Vector3(-0.6, 0.0, 0.0))
		_prewarm_vp.add_child(_prewarm_mmi_col)
		_prewarm_mmi_plain = _make_prewarm_mmi(box, false, Vector3(0.6, 0.0, 0.0))
		_prewarm_vp.add_child(_prewarm_mmi_plain)
	var span := FrameBudget.begin_span()
	var mat: Material = _prewarm_mats.pop_back()
	if _prewarm_mi != null and is_instance_valid(_prewarm_mi):
		_prewarm_mi.material_override = mat
	if _prewarm_mmi_col != null and is_instance_valid(_prewarm_mmi_col):
		_prewarm_mmi_col.material_override = mat
	if _prewarm_mmi_plain != null and is_instance_valid(_prewarm_mmi_plain):
		_prewarm_mmi_plain.material_override = mat
	if _prewarm_vp != null and is_instance_valid(_prewarm_vp):
		_prewarm_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	FrameBudget.end_span(span, "batch3")


func _scan_loaded_world(force_now: bool) -> void:
	if _stream == null:
		return
	if _bay_life_dirty or force_now:
		_restyle_bay_life()
	_enqueue_resident_stream_cells()
	if force_now:
		for cid in _dirty_cells.keys():
			var row: Dictionary = _dirty_cells[cid]
			var wr: WeakRef = row.get("ref") as WeakRef
			var cell: Node = wr.get_ref() as Node if wr != null else null
			if cell != null and is_instance_valid(cell) and cell.is_inside_tree():
				_enqueue_cell(cell, bool(row.get("is_far", false)), bool(row.get("is_roofs", false)))
		_dirty_cells.clear()
		_drain_work(0, true)


func _count_descendants(node: Node) -> int:
	var n: int = node.get_child_count()
	for ch in node.get_children():
		n += _count_descendants(ch)
	return n


func _is_cell_settled(cell_node: Node, cname: String, desc_cnt: int) -> bool:
	if desc_cnt <= 0:
		return false
	var cid: int = cell_node.get_instance_id()
	var prev: int = int(_cell_prev_desc.get(cid, -1))
	_cell_prev_desc[cid] = desc_cnt
	if prev != desc_cnt:
		_cell_wait[cid] = 1
		return false
	var w: int = int(_cell_wait.get(cid, 0)) + 1
	_cell_wait[cid] = w
	if w < 2:
		return false
	# On Cell_2_4 / Far_2_4, wait for CoralLandscape._sync_cells() to tag coral_art_checked first
	if _is_coral_cell_name(cname) and w < 45:
		for ch in cell_node.get_children():
			if ch is MultiMeshInstance3D:
				if not ch.has_meta("coral_art_checked"):
					return false
				break
	return true


func _find_family(wx: float, wz: float) -> String:
	if wx < _nb_min_x or wx > _nb_max_x or wz < _nb_min_z or wz > _nb_max_z:
		return "DEF"
	var best_fam := "DEF"
	var best_d2 := 999999.0
	var cnt: int = _nb_cx.size()
	for i in range(cnt):
		var dx: float = absf(wx - _nb_cx[i])
		if dx > _nb_hx[i]:
			continue
		var dz: float = absf(wz - _nb_cz[i])
		if dz > _nb_hz[i]:
			continue
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_fam = _nb_fam[i]
	return best_fam


func _canonical_bucket_key(bkey: String) -> String:
	var us := bkey.find("_")
	if us <= 0:
		return bkey
	var fam := bkey.substr(0, us)
	var role := bkey.substr(us + 1)
	match role:
		"roof":
			match fam:
				"A1", "A4", "A8", "A9", "A10", "A11", "A12":
					return bkey
				"A2", "A7":
					return "A2_roof"
				_:
					return "DEF_roof"
		"wall":
			match fam:
				"A3", "A4", "A5", "A6", "A8", "A9", "A11", "A12", "A13":
					return bkey
				"A2", "A10":
					return "A2_wall"
				_:
					return "DEF_wall"
		"wood":
			match fam:
				"A10", "A11":
					return bkey
				"A8", "A12":
					return "A8_wood"
				_:
					return "DEF_wood"
		"deck":
			return "DEF_deck"
		"trim":
			match fam:
				"A2", "A11":
					return bkey
				"A1", "A10":
					return "A1_trim"
				"A6", "A13":
					return "A6_trim"
				_:
					return "DEF_trim"
	return bkey


func _fam_mat(fam: String, role: String) -> ShaderMaterial:
	match role:
		"roof":
			match fam:
				"A1": return _mats["roof_copper"]
				"A2", "A7": return _mats["roof_terracotta"]
				"A3", "A5", "A6", "A13": return _mats["roof_deepslate"]
				"A4": return _mats["roof_andesite"]
				"A8": return _mats["roof_dark_oak"]
				"A9": return _mats["wall_mud_brick"]
				"A10": return _mats["roof_prismarine"]
				"A11": return _mats["roof_thatch"]
				"A12": return _mats["roof_moss"]
				_: return _mats["roof_deepslate"]
		"wall":
			match fam:
				"A1", "A7": return _mats["wall_white_plaster"]
				"A2", "A10": return _mats["wall_calcite"]
				"A3": return _mats["wall_sandstone"]
				"A4": return _mats["wall_cut_sandstone"]
				"A5": return _mats["wall_tuff"]
				"A6": return _mats["wall_brick"]
				"A8": return _mats["wall_spruce_log"]
				"A9": return _mats["wall_mud_brick"]
				"A11": return _mats["wall_bamboo"]
				"A12": return _mats["wall_oak_log"]
				"A13": return _mats["wall_white_concrete"]
				_: return _mats["wall_white_plaster"]
		"wood":
			match fam:
				"A10": return _mats["wood_crimson"]
				"A11": return _mats["wall_bamboo"]
				"A8", "A12": return _mats["wall_spruce_log"]
				_: return _mats["wood_spruce"]
		"deck":
			return _mats["wood_oak_deck"]
		"trim":
			match fam:
				"A1", "A10": return _mats["roof_copper"]
				"A2": return _mats["trim_azure"]
				"A6", "A13": return _mats["trim_red"]
				"A11": return _mats["roof_terracotta"]
				_: return _mats["wood_spruce"]
		_:
			return _mats["stone_plinth"]


func _is_protected_texture(tpath: String) -> bool:
	if tpath == "":
		return false
	var low := tpath.to_lower()
	if low.contains("artisan_paint") or low.contains("landscape_painting"):
		return true
	if low.contains("assets/media/") or low.contains("assets/maps/"):
		return true
	return false


func _is_protected_shader(smat: ShaderMaterial) -> bool:
	if smat == null or smat.shader == null:
		return true
	var sp := smat.shader.resource_path.get_file().to_lower()
	if sp.begins_with("mc_") or sp.begins_with("reimagined_"):
		return true
	if sp in ["gauze_bay.gdshader", "coastal_water.gdshader", "wish_reflection_bay.gdshader", "path_paving_079.gdshader", "terrain_strata.gdshader", "sky_petals.gdshader", "cliff_surface.gdshader", "realm_wall.gdshader"]:
		return true
	return false


func _restyle_stream_cell(cell_node: Node) -> void:
	var is_coral_cell: bool = _is_coral_cell_name(String(cell_node.name))
	_walk_stream_cell(cell_node, is_coral_cell)


func _walk_stream_cell(node: Node, is_coral_cell: bool) -> void:
	var snapshot: Array = node.get_children().duplicate()
	for ch in snapshot:
		if ch is CollisionShape3D or ch is Area3D or ch is Label3D:
			continue
		if ch.name == "ScenicWindmill130":
			_restyle_windmill(ch)
			continue
		if ch.name == "CreekWaterwheel":
			_restyle_waterwheel(ch)
			continue
		if ch is MultiMeshInstance3D:
			_restyle_cell_mmi(ch as MultiMeshInstance3D, false, is_coral_cell)
		elif ch is MeshInstance3D:
			_restyle_cell_mi(ch as MeshInstance3D)
		_walk_stream_cell(ch, is_coral_cell)


func _restyle_windmill(wm_node: Node) -> void:
	for ch in wm_node.get_children():
		if ch is CollisionShape3D or ch is Area3D or ch is Label3D:
			continue
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if mi.mesh != null:
				# Leave the 4 spinning blades (@64486..@64489, elevated thin BoxMeshes at y >= 13.0) to Batch 4
				var aabb := mi.mesh.get_aabb().size
				var mx := maxf(aabb.x, maxf(aabb.y, aabb.z))
				var mn := minf(aabb.x, minf(aabb.y, aabb.z))
				if mi.position.y >= 12.5 and mx >= 3.0 and mn <= 0.45:
					continue
				_restyle_cell_mi(mi)
		_restyle_windmill(ch)


func _restyle_waterwheel(ww_node: Node) -> void:
	for ch in ww_node.get_children():
		if ch is CollisionShape3D or ch is Area3D or ch is Label3D:
			continue
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if mi.mesh != null and not mi.has_meta("b3_mi_done"):
				mi.material_override = _mats["wood_spruce"]
				mi.set_meta("b3_mi_done", true)
				_stats["natv_mi"] = int(_stats["natv_mi"]) + 1
		elif ch is MultiMeshInstance3D:
			var mmi := ch as MultiMeshInstance3D
			if not mmi.has_meta("b3_split_done") and mmi.multimesh != null and mmi.multimesh.mesh != null:
				mmi.material_override = _mats["wood_spruce"]
				mmi.set_meta("b3_split_done", true)
				_stats["voxel_mmi"] = int(_stats["voxel_mmi"]) + 1
		_restyle_waterwheel(ch)


func _restyle_bay_life() -> void:
	if _main == null:
		return
	_ensure_full_materials()
	if _bay_life_root == null or not is_instance_valid(_bay_life_root):
		for c in _main.get_children():
			var scr: Script = c.get_script() as Script
			if scr != null and scr.resource_path.ends_with("bay_life.gd"):
				_bay_life_root = c
				_bay_life_dirty = true
				break
	if _bay_life_root == null or not _bay_life_dirty:
		return
	_bay_life_dirty = false
	_walk_bay_life(_bay_life_root)


func _walk_bay_life(node: Node) -> void:
	for ch in node.get_children():
		if ch is CollisionShape3D or ch is Area3D or ch is Label3D or ch is AudioStreamPlayer3D or ch is MultiMeshInstance3D:
			continue
		var nl := ch.name.to_lower()
		if nl.contains("gull"):
			continue
		if ch is MeshInstance3D:
			_restyle_cell_mi(ch as MeshInstance3D, true)
		_walk_bay_life(ch)


func _restyle_cell_mi(mi: MeshInstance3D, is_bay_life: bool = false) -> void:
	if _is_station_protected(mi) or _is_b01_monument_pos(mi.global_position):
		return
	if mi.has_meta("b3_mi_done") or not mi.visible or mi.mesh == null or mi.mesh is QuadMesh or mi.mesh is TextMesh:
		return
	if _pool_size.x > 0.0 and mi.mesh is PlaneMesh:
		var plane := mi.mesh as PlaneMesh
		if plane.size.is_equal_approx(_pool_size) and mi.global_position.distance_squared_to(_pool_center) < 0.0025:
			if _pool_surface != null:
				mi.material_override = _pool_surface
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mi.visible = false
			mi.set_meta("b3_mi_done", true)
			return
	var nlow := mi.name.to_lower()
	if not is_bay_life and (nlow.begins_with("terrain") or nlow.begins_with("pathpaving") or nlow.contains("ribbon") or nlow.contains("water")):
		return
	# Skip intentional tiny vinyl record discs (matches audit_coverage.gd vinyl_disc check)
	if mi.mesh is CylinderMesh:
		var csz := mi.mesh.get_aabb().size
		if csz.y <= 0.05 and maxf(csz.x, csz.z) <= 0.60:
			return
	var pnorm := mi.get_parent().name.to_lower() if mi.get_parent() != null else ""
	var sc := mi.mesh.get_surface_count()
	for s in range(sc):
		var mat: Material = mi.get_surface_override_material(s)
		if mat == null and mi.material_override != null:
			mat = mi.material_override
		if mat == null:
			mat = mi.mesh.surface_get_material(s)
		if mat == null:
			continue
		if mat is ShaderMaterial:
			var smat := mat as ShaderMaterial
			if _is_protected_shader(smat):
				continue
			if smat.shader.resource_path.get_file() == "voxel_surface.gdshader":
				var sk: int = int(smat.get_shader_parameter("surface_kind"))
				if sk >= 1 and sk <= 5:
					mi.set_surface_override_material(s, _mats["vox_" + str(sk)])
					_stats["natv_mi"] = int(_stats["natv_mi"]) + 1
			continue
		if not (mat is StandardMaterial3D):
			continue
		var sm := mat as StandardMaterial3D
		var tpath := sm.albedo_texture.resource_path if sm.albedo_texture != null else ""
		if _is_protected_texture(tpath):
			continue
		if tpath != "" and not tpath.to_lower().contains("precision_library"):
			continue
		if is_bay_life:
			var std_rep: StandardMaterial3D = _make_bay_life_std(sm, nlow, pnorm)
			if mi.material_override != null:
				mi.material_override = std_rep
			else:
				mi.set_surface_override_material(s, std_rep)
			_stats["natv_mi"] = int(_stats["natv_mi"]) + 1
			continue
		var col: Color = sm.albedo_color
		# Translucent window glass -> mc_arch_glass (NEVER opaque!)
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or col.a < 0.95:
			var gmat: ShaderMaterial = _mats["glass_azure"] if (col.b > col.r * 1.15) else _mats["glass_clear"]
			if mi.material_override != null:
				mi.material_override = gmat
			else:
				mi.set_surface_override_material(s, gmat)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_stats["glass"] = int(_stats["glass"]) + 1
			continue
		if sm.emission_enabled and sm.emission_energy_multiplier > 0.05:
			var lmat: ShaderMaterial = _mats["beacon_sea_lantern"] if (col.b > 0.85 and col.g > 0.85) else _mats["lantern_glow"]
			if mi.material_override != null:
				mi.material_override = lmat
			else:
				mi.set_surface_override_material(s, lmat)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_stats["natv_mi"] = int(_stats["natv_mi"]) + 1
			continue
		var mi_wpos: Vector3 = mi.global_transform * mi.get_aabb().get_center()
		var rep: ShaderMaterial = _map_craft_or_natv_std(sm, mi_wpos, mi.mesh.get_aabb().size)
		if rep != null:
			if mi.material_override != null:
				mi.material_override = rep
			else:
				mi.set_surface_override_material(s, rep)
			_stats["natv_mi"] = int(_stats["natv_mi"]) + 1
	var mi_sz: Vector3 = mi.mesh.get_aabb().size
	var sc_max := maxf(absf(mi.scale.x), maxf(absf(mi.scale.y), absf(mi.scale.z)))
	var max_dim := maxf(mi_sz.x, maxf(mi_sz.y, mi_sz.z)) * maxf(sc_max, 0.01)
	if is_bay_life or max_dim <= 3.5:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mi.visibility_range_end <= 0.0:
		if is_bay_life or max_dim <= 1.2:
			mi.visibility_range_end = 65.0
		elif max_dim <= 3.5:
			mi.visibility_range_end = 110.0
		elif not nlow.begins_with("far"):
			mi.visibility_range_end = 185.0
	mi.set_meta("b3_mi_done", true)


func _bay_tex(rel_path: String) -> Texture2D:
	if _bay_tex_cache.has(rel_path):
		return _bay_tex_cache[rel_path] as Texture2D
	var t: Texture2D = MCTex.tex(rel_path)
	if t != null and t.resource_path == "":
		t.resource_path = "res://assets/minecraft_26_3/" + rel_path
	_bay_tex_cache[rel_path] = t
	return t


func _make_bay_life_std(sm: StandardMaterial3D, nlow: String, pnorm: String) -> StandardMaterial3D:
	var rep := sm.duplicate(false) as StandardMaterial3D
	var col: Color = sm.albedo_color
	var hex := col.to_html(false).to_lower()
	var tex_rel := "block/white_concrete.png"
	if nlow.contains("waterstream"):
		tex_rel = "block/packed_ice.png"
		rep.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or col.a < 0.95:
		tex_rel = "block/glass.png"
	elif sm.emission_enabled or nlow.contains("streetlamp") or hex == "ead7a3" or hex == "f2d89e":
		tex_rel = "block/glowstone.png"
	elif pnorm.contains("curtain") or nlow.contains("curtain"):
		tex_rel = "block/white_wool.png"
	elif nlow.contains("printpaper") or nlow.contains("journalpage"):
		tex_rel = "block/calcite.png"
	elif nlow.contains("vinyl") and not nlow.contains("@"):
		tex_rel = "block/polished_deepslate.png"
	elif col.h * 360.0 >= 14.0 and col.h * 360.0 <= 44.0 and col.s >= 0.20 and col.v < 0.75:
		tex_rel = "block/birch_planks.png"
	elif col.v < 0.36 and col.s < 0.25:
		tex_rel = "block/polished_andesite.png"
	rep.albedo_texture = _bay_tex(tex_rel)
	rep.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	rep.uv1_triplanar = true
	rep.uv1_scale = Vector3(0.5, 0.5, 0.5)
	return rep


func _map_craft_or_natv_std(sm: StandardMaterial3D, wpos: Vector3, sz: Vector3) -> ShaderMaterial:
	var tfile := sm.albedo_texture.resource_path.get_file().to_lower() if sm.albedo_texture != null else ""
	var col: Color = sm.albedo_color
	var hex := col.to_html(false).to_lower()
	if tfile.contains("precision_library_stone"):
		if hex.begins_with("214d"):
			return _mats["pl_stone_dark"]
		elif hex.begins_with("427e"):
			return _mats["pl_tile_cyan"]
		return _mats["pl_stone_light"]
	elif tfile.contains("precision_library_wood"):
		if hex.begins_with("3923"):
			return _mats["pl_wood_dark"]
		elif hex.begins_with("7953"):
			return _mats["pl_wood_warm"]
		return _mats["pl_wood_red"]
	elif tfile.contains("precision_library_porcelain"):
		return _mats["pl_porcelain"]
	elif tfile.contains("precision_library_linen"):
		return _mats["pl_linen"]
	# Untextured StandardMaterial3D
	if hex == "c6a25e":
		return _mats["pl_gold"]
	elif hex == "9b8554":
		return _mats["pl_copper"]
	elif hex == "6e9c87":
		return _mats["pl_celadon"]
	elif hex == "598f82":
		return _mats["pl_tile_cyan"]
	elif hex == "efd3a0":
		return _mats["lantern_glow"]
	var h: float = col.h * 360.0
	var s: float = col.s
	var v: float = col.v
	if h >= 72.0 and h <= 170.0 and s >= 0.16:
		return null
	var fam := _find_family(wpos.x, wpos.z)
	if v < 0.36 and s < 0.25:
		return _fam_mat(fam, "roof")
	if h >= 14.0 and h <= 44.0 and s >= 0.24 and v < 0.66:
		if sz.y <= 0.38 and maxf(sz.x, sz.z) >= 1.5:
			return _fam_mat(fam, "deck")
		return _fam_mat(fam, "wood")
	if h >= 345.0 or (h <= 22.0 and s >= 0.35):
		if fam == "A13":
			return _mats["trim_red"]
		return _fam_mat(fam, "roof" if sz.y < maxf(sz.x, sz.z) * 0.45 else "wall")
	if h >= 175.0 and h <= 225.0 and s >= 0.20:
		return _mats["trim_azure"] if fam == "A2" else _fam_mat(fam, "roof")
	if s < 0.12 and v >= 0.42 and v <= 0.74:
		return _mats["stone_plinth"]
	return _fam_mat(fam, "wall")


func _restyle_cell_mmi(mmi: MultiMeshInstance3D, is_far: bool, is_coral_cell: bool) -> void:
	if _is_station_protected(mmi) or mmi.multimesh == null or mmi.multimesh.mesh == null:
		return
	if mmi.has_meta("b3_split_done") or mmi.has_meta("b3_mi_done") or mmi.has_meta("b3_deferred_foliage"):
		return
	var mm: MultiMesh = mmi.multimesh
	var mesh: Mesh = mm.mesh
	if mesh is QuadMesh or mesh is TextMesh:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mmi.visibility_range_end <= 0.0:
			mmi.visibility_range_end = 360.0 if is_far else 120.0
		return
	var sc: int = mesh.get_surface_count()
	if mmi.material_override == null and not mm.use_colors and sc > 1:
		_restyle_multisurf_craft_mmi(mmi, mm, mesh, sc, is_far)
		return
	var mat: Material = mmi.material_override
	if mat == null and sc > 0:
		mat = mesh.surface_get_material(0)
	if mat == null:
		return
	if mat is ShaderMaterial:
		var smat := mat as ShaderMaterial
		if _is_protected_shader(smat):
			return
		if smat.shader.resource_path.get_file() == "voxel_surface.gdshader":
			var sk: int = int(smat.get_shader_parameter("surface_kind"))
			# sk=9 in cell_-1_5 is thin green bamboo -> leave untouched for Batch 4
			if sk >= 1 and sk <= 5:
				mmi.material_override = _mats["vox_" + str(sk)]
				if is_far or sk == 5 or (sk == 1 and mm.instance_count > 32):
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if mmi.visibility_range_end <= 0.0:
					if is_far:
						mmi.visibility_range_end = 360.0
					elif sk == 5:
						mmi.visibility_range_end = 100.0
					else:
						mmi.visibility_range_end = 185.0
				mmi.set_meta("b3_split_done", true)
				_stats["voxel_mmi"] = int(_stats["voxel_mmi"]) + 1
		return
	if not (mat is StandardMaterial3D):
		return
	var sm := mat as StandardMaterial3D
	var tpath := sm.albedo_texture.resource_path if sm.albedo_texture != null else ""
	if _is_protected_texture(tpath):
		if is_far:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mmi.visibility_range_end <= 0.0:
			mmi.visibility_range_end = 360.0 if is_far else 185.0
		return
	# 1. PrecisionLibrary & craft160 MMIs (use_colors == false)
	if not mm.use_colors:
		if tpath != "" and not tpath.to_lower().contains("precision_library"):
			if is_far:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mmi.visibility_range_end <= 0.0:
				mmi.visibility_range_end = 360.0 if is_far else 185.0
			return
		var aabb_sz: Vector3 = mesh.get_aabb().size
		var rep: Material = _resolve_mmi_std_mat(mmi, mm, sm, aabb_sz)
		if rep != null:
			mmi.material_override = rep
			var max_sz := maxf(aabb_sz.x, maxf(aabb_sz.y, aabb_sz.z))
			if is_far or max_sz <= 3.5 or rep == _mats["glass_clear"] or rep == _mats["lantern_glow"]:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mmi.visibility_range_end <= 0.0:
				if is_far:
					mmi.visibility_range_end = 360.0
				elif max_sz <= 1.5:
					mmi.visibility_range_end = 75.0
				elif max_sz <= 3.5:
					mmi.visibility_range_end = 115.0
				else:
					mmi.visibility_range_end = 185.0
			mmi.set_meta("b3_split_done", true)
			if rep == _mats["glass_clear"]:
				_stats["glass"] = int(_stats["glass"]) + 1
			else:
				_stats["craft_mmi"] = int(_stats["craft_mmi"]) + 1
		return

	# 2. MultiMesh with use_colors == true
	if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.albedo_color.a < 0.95:
		mmi.material_override = _mats["glass_clear"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not is_far and mmi.visibility_range_end <= 0.0:
			mmi.visibility_range_end = 120.0
		mmi.set_meta("b3_split_done", true)
		_stats["glass"] = int(_stats["glass"]) + 1
		return
	if sm.emission_enabled and sm.emission_energy_multiplier > 0.05:
		mmi.material_override = _mats["lantern_glow"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not is_far and mmi.visibility_range_end <= 0.0:
			mmi.visibility_range_end = 95.0
		mmi.set_meta("b3_split_done", true)
		_stats["split_mmi"] = int(_stats["split_mmi"]) + 1
		return
	if is_far and mmi.name == "FarMergedPrimitive" and mesh is ArrayMesh:
		mmi.material_override = _bucket_mat("DEF_wall")
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mmi.visibility_range_end <= 0.0:
			mmi.visibility_range_end = 360.0
		mmi.set_meta("b3_split_done", true)
		_stats["far_split"] = int(_stats["far_split"]) + 1
		return

	# SphereMesh / ArrayMesh with uc=true are 100% tree canopies / flower crowns -> tag for Batch 4
	if mesh is SphereMesh or mesh is ArrayMesh:
		mmi.set_meta("b3_deferred_foliage", true)
		mmi.add_to_group("B3_DeferredFoliage")
		_stats["deferred_foliage_inst"] = int(_stats["deferred_foliage_inst"]) + mm.instance_count
		return
	# CylinderMesh with uc=true: check if wood pole or conifer crown/planter
	if mesh is CylinderMesh:
		_handle_cylinder_uc_mmi(mmi, sm)
		return
	# BoxMesh with uc=true: one-time split into architectural buckets + B3_DeferredFoliage
	if mesh is BoxMesh:
		_split_box_uc_mmi(mmi, sm, is_far, is_coral_cell)


func _resolve_mmi_std_mat(mmi: MultiMeshInstance3D, mm: MultiMesh, sm: StandardMaterial3D, aabb_sz: Vector3) -> Material:
	if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.albedo_color.a < 0.95:
		return _mats["glass_clear"]
	if sm.emission_enabled and sm.emission_energy_multiplier > 0.05:
		return _mats["lantern_glow"]
	var mmi_wpos := mmi.global_transform * mmi.get_aabb().get_center()
	if mm.instance_count > 0 and (mm.has_meta("_renewal_cpu_buffer") or mm.resource_path.begins_with(SiteClear.STREAM_SCENES)):
		var data := SiteClear.get_valid_buffer(mm, false)
		if not data.is_empty():
			mmi_wpos = mmi.global_transform * SiteClear.get_instance_xf(mm, data, 0).origin
	return _map_craft_or_natv_std(sm, mmi_wpos, aabb_sz)


func _restyle_multisurf_craft_mmi(mmi: MultiMeshInstance3D, mm: MultiMesh, mesh: Mesh, sc: int, is_far: bool) -> void:
	var aabb_sz: Vector3 = mesh.get_aabb().size
	var materials: Array[Material] = []
	var any_changed := false
	for s in range(sc):
		var smat: Material = mesh.surface_get_material(s)
		materials.append(smat)
		if smat == null:
			continue
		var rep_s: Material = null
		if smat is ShaderMaterial:
			var shmat := smat as ShaderMaterial
			if _is_protected_shader(shmat):
				continue
			if shmat.shader.resource_path.get_file() == "voxel_surface.gdshader":
				var sk: int = int(shmat.get_shader_parameter("surface_kind"))
				if sk >= 1 and sk <= 5:
					rep_s = _mats["vox_" + str(sk)]
		elif smat is StandardMaterial3D:
			var st := smat as StandardMaterial3D
			var tp := st.albedo_texture.resource_path if st.albedo_texture != null else ""
			if _is_protected_texture(tp):
				continue
			if tp != "" and not tp.to_lower().contains("precision_library"):
				continue
			rep_s = _resolve_mmi_std_mat(mmi, mm, st, aabb_sz)
		if rep_s != null:
			materials[s] = rep_s
			any_changed = true
	if not any_changed:
		return
	var variant_mesh := _craft_mesh_variant(mesh, materials, _active_split_force)
	var installed := false
	if variant_mesh != null:
		var detail := FrameBudget.begin_detail()
		installed = _install_craft_variant(mmi, mm, variant_mesh, _active_split_force)
		FrameBudget.end_detail(detail, "batch3/mesh_bind")
	if not installed:
		# Live-gameplay fallback with zero GPU mesh/buffer readback: bind primary replacement material.
		var fallback_mat: Material = null
		for m in materials:
			if m is ShaderMaterial:
				fallback_mat = m
				break
		if fallback_mat != null:
			mmi.material_override = fallback_mat
	var max_sz := maxf(aabb_sz.x, maxf(aabb_sz.y, aabb_sz.z))
	if is_far or max_sz <= 3.5:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mmi.visibility_range_end <= 0.0:
		if is_far:
			mmi.visibility_range_end = 360.0
		elif max_sz <= 1.5:
			mmi.visibility_range_end = 75.0
		elif max_sz <= 3.5:
			mmi.visibility_range_end = 115.0
		else:
			mmi.visibility_range_end = 185.0
	mmi.set_meta("b3_split_done", true)
	_stats["craft_mmi"] = int(_stats["craft_mmi"]) + 1


# Keep already-uploaded MultiMeshes immutable. Rebinding their mesh can make
# the renderer read instance data back to rebuild the bounding box.
func _install_craft_variant(mmi: MultiMeshInstance3D, mm: MultiMesh, mesh: Mesh, allow_rebind: bool = true) -> bool:
	if not mm.has_meta("_renewal_cpu_buffer") and not mm.resource_path.begins_with(SiteClear.STREAM_SCENES):
		if not allow_rebind:
			return false
		mm.mesh = mesh
		return true
	var buffer := SiteClear.get_valid_buffer(mm, false)
	if buffer.is_empty():
		if not allow_rebind:
			return false
		mm.mesh = mesh
		return true
	var replacement := MultiMesh.new()
	replacement.resource_name = mm.resource_name
	replacement.transform_format = mm.transform_format
	replacement.use_colors = mm.use_colors
	replacement.use_custom_data = mm.use_custom_data
	replacement.physics_interpolation_quality = mm.physics_interpolation_quality
	replacement.custom_aabb = mm.custom_aabb
	replacement.mesh = mesh
	replacement.instance_count = mm.instance_count
	for key in mm.get_meta_list():
		if key != &"_renewal_cpu_buffer":
			replacement.set_meta(key, mm.get_meta(key))
	SiteClear.set_instance_buffer(replacement, buffer)
	replacement.visible_instance_count = mm.visible_instance_count
	mmi.multimesh = replacement
	_frame_mmi_rebuilds += 1
	return true


func _craft_mesh_variant(source: Mesh, materials: Array[Material], allow_gpu_duplicate: bool = true) -> Mesh:
	var src_key := source.resource_path if not source.resource_path.is_empty() else str(source.get_instance_id())
	var ids := PackedStringArray([src_key])
	for material in materials:
		ids.append(str(material.get_instance_id()) if material != null else "0")
	var key := "/".join(ids)
	var cached: WeakRef = _craft_mesh_variants.get(key)
	if cached != null:
		var mesh := cached.get_ref() as Mesh
		if mesh != null:
			return mesh
	var detail := FrameBudget.begin_detail()
	var copy: Mesh = StreamMeshGeometry.load_copy(source)
	FrameBudget.end_detail(detail, "batch3/mesh_template")
	if copy != null:
		_frame_template_loads += 1
	if copy == null:
		if not allow_gpu_duplicate:
			return null
		detail = FrameBudget.begin_detail()
		copy = source.duplicate(false) as Mesh
		FrameBudget.end_detail(detail, "batch3/mesh_copy")
		_frame_template_loads += 1
		if copy == null:
			return null
	for s in range(materials.size()):
		copy.surface_set_material(s, materials[s])
	_craft_mesh_variants[key] = weakref(copy)
	_craft_variant_strong.append(copy)
	if _craft_variant_strong.size() > 640:
		_craft_variant_strong.pop_front()
	return copy


func _handle_cylinder_uc_mmi(mmi: MultiMeshInstance3D, _sm: StandardMaterial3D) -> void:
	var mm: MultiMesh = mmi.multimesh
	var ic: int = mm.instance_count
	if ic <= 0:
		return
	var data := PackedFloat32Array()
	if mm.has_meta("_renewal_cpu_buffer") or mm.resource_path.begins_with(SiteClear.STREAM_SCENES):
		data = SiteClear.get_valid_buffer(mm, false)
	var c0: Color = SiteClear.get_instance_col(mm, data, 0) if not data.is_empty() else Color(0.45, 0.30, 0.18, 1.0)
	var h: float = c0.h * 360.0
	var s: float = c0.s
	var xf0: Transform3D = SiteClear.get_instance_xf(mm, data, 0) if not data.is_empty() else Transform3D.IDENTITY
	var sy: float = xf0.basis.y.length()
	var sx: float = xf0.basis.x.length()
	# Tall brown wood pole (e.g. 786449ff 0.42x9.02x0.42) vs conifer/planter
	if sy > sx * 3.0 and not (h >= 70.0 and h <= 175.0 and s >= 0.14):
		mmi.material_override = _mats["wall_spruce_log"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mmi.visibility_range_end <= 0.0:
			mmi.visibility_range_end = 135.0
		mmi.set_meta("b3_split_done", true)
		_stats["split_mmi"] = int(_stats["split_mmi"]) + 1
	else:
		mmi.set_meta("b3_deferred_foliage", true)
		mmi.add_to_group("B3_DeferredFoliage")
		_stats["deferred_foliage_inst"] = int(_stats["deferred_foliage_inst"]) + ic


func _classify_box_instance(col: Color, sx: float, sy: float, sz: float, wx: float, wz: float, is_far: bool) -> String:
	var h: float = col.h * 360.0
	var s: float = col.s
	var v: float = col.v
	var mx: float = maxf(sx, maxf(sy, sz))
	var mn: float = minf(sx, minf(sy, sz))
	var xz_max: float = maxf(sx, sz)
	var xz_min: float = minf(sx, sz)

	# 1. Warm bright small lantern cubes
	if v >= 0.88 and h >= 32.0 and h <= 58.0 and s >= 0.18 and s <= 0.48 and mx <= 1.25:
		return "lantern_glow"

	# Protect B01 plaza monument markers (Z01 stamp & P140_BOARD_Z01) from foliage classification
	if absf(wx - 294.5) <= 1.25 and absf(wz - 252.0) <= 1.25:
		return "DEF_wall" if is_far else "stone_plinth"
	if absf(wx - 283.3) <= 1.15 and absf(wz - 243.75) <= 0.65:
		return "DEF_wall" if is_far else "stone_plinth"

	# 2. Foliage / Tree Canopies / Cherry Blossoms / Bamboo Stalks / Wildflowers -> B3_DeferredFoliage
	if h >= 72.0 and h <= 188.0 and s >= 0.10:
		var is_arch_plate: bool = (xz_max >= 2.2 and xz_min <= 0.36 and (h > 148.0 or s < 0.24))
		var is_teal_roof: bool = (sy <= 0.45 and xz_max >= 2.2 and h >= 152.0)
		var is_pylon: bool = (sy >= 8.0 and s < 0.22)
		if not is_arch_plate and not is_teal_roof and not is_pylon:
			return "foliage"
	if (h >= 305.0 or h <= 24.0) and s >= 0.08 and v >= 0.62:
		var is_pink_wall: bool = (xz_max >= 2.8 and xz_min <= 0.35 and sy >= 1.8)
		if not is_pink_wall:
			return "foliage"
	if h >= 8.0 and h <= 36.0 and s >= 0.28 and v >= 0.44:
		if sx >= 0.48 and sy >= 0.42 and sz >= 0.48 and mx <= 4.8 and mn >= 0.40 and sy > xz_max * 0.35:
			return "foliage"
	if mx <= 0.85 and mn <= 0.22 and s >= 0.22 and v >= 0.48:
		return "foliage"

	# 3. For distant Far_* cells, keep bucket count ultra-compact (at most DEF_roof vs DEF_wall) for 60/35+ FPS
	if is_far:
		if v < 0.42 and s < 0.26:
			return "DEF_roof"
		return "DEF_wall"

	# 4. Tall vertical cableway pylons or dark iron streetlamp poles in close cells
	if sy >= 8.0 and s < 0.22:
		return "metal_pole"
	if v < 0.42 and s < 0.34 and sy > xz_max * 2.4 and xz_max <= 0.65:
		return "metal_pole"

	# 5. Architectural surfaces in close Cell_* (lookup building family if near a NATV footprint)
	# Canonicalize bucket keys by resolved ShaderMaterial to eliminate redundant split draw calls.
	var fam: String = _find_family(wx, wz)
	if v < 0.40 and s < 0.26:
		return _canonical_bucket_key(fam + "_roof")
	if h >= 160.0 and h <= 228.0 and s >= 0.14:
		if sy < xz_max * 0.48 or v < 0.56:
			return _canonical_bucket_key(fam + "_roof")
		return _canonical_bucket_key(fam + "_trim")
	if (h >= 348.0 or h <= 26.0) and s >= 0.28:
		if sy < xz_max * 0.48:
			return _canonical_bucket_key(fam + "_roof")
		return _canonical_bucket_key(fam + "_wall")
	if h >= 15.0 and h <= 45.0 and s >= 0.22 and v < 0.68:
		if sy <= 0.36 and xz_max >= 1.2:
			return "DEF_deck"
		return _canonical_bucket_key(fam + "_wood")
	if s < 0.13 and v >= 0.40 and v <= 0.75:
		return "stone_plinth"
	return _canonical_bucket_key(fam + "_wall")


func _bucket_mat(bkey: String) -> ShaderMaterial:
	if bkey == "lantern_glow":
		return _mats["lantern_glow"]
	if bkey == "metal_pole":
		return _mats["metal_pole"]
	if bkey == "stone_plinth":
		return _mats["stone_plinth"]
	var us := bkey.find("_")
	if us > 0:
		var fam := bkey.substr(0, us)
		var role := bkey.substr(us + 1)
		return _fam_mat(fam, role)
	return _mats["wall_white_plaster"]


func _apply_b3_bucket_perf(target_mmi: MultiMeshInstance3D, bkey: String, is_far: bool, n_inst: int, max_dim: float, orig_cast: GeometryInstance3D.ShadowCastingSetting) -> void:
	if is_far or bkey == "lantern_glow" or bkey == "stone_plinth" or bkey == "metal_pole" or bkey.ends_with("_trim") or bkey.ends_with("_deck") or bkey.ends_with("_wood") or n_inst > 24 or max_dim < 3.0:
		target_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		target_mmi.cast_shadow = orig_cast
	if target_mmi.visibility_range_end <= 0.0:
		if is_far:
			target_mmi.visibility_range_end = 360.0
		elif bkey == "lantern_glow" or bkey == "metal_pole" or bkey.ends_with("_trim") or max_dim <= 1.5:
			target_mmi.visibility_range_end = 80.0
		elif bkey == "stone_plinth" or bkey.ends_with("_deck") or bkey.ends_with("_wood") or max_dim <= 3.0:
			target_mmi.visibility_range_end = 120.0
		else:
			target_mmi.visibility_range_end = 185.0


func _split_box_uc_mmi(orig: MultiMeshInstance3D, orig_mat: StandardMaterial3D, is_far: bool, is_coral_cell: bool) -> void:
	orig.set_meta("b3_split_done", true)
	var mm: MultiMesh = orig.multimesh
	var ic: int = mm.instance_count
	if ic <= 0:
		return

	var job := {
		"orig": orig,
		"orig_mat": orig_mat,
		"mm": mm,
		"ic": ic,
		"orig_aabb": AABB(),
		"buf": PackedFloat32Array(),
		"buf_loaded": false,
		"stride": 0,
		"gtransform": orig.global_transform,
		"is_far": is_far,
		"is_coral_cell": is_coral_cell,
		"buckets": {},
		"max_dim": {},
		"idx": 0,
		"phase": "classify",
		"keys": [],
		"k_idx": 0,
		"cid": 0,
	}

	if not _active_split_force and ic > SPLIT_ASYNC_THRESHOLD:
		var cid := _active_split_cell_id
		job["cid"] = cid
		if cid != 0:
			_cell_pending_cnt[cid] = int(_cell_pending_cnt.get(cid, 0)) + 1
		_split_jobs.append(job)
		return

	_step_split_job(job, 0, true)


func _step_split_job(job: Dictionary, deadline_usec: int, force_all: bool) -> bool:
	var orig_v: Variant = job.get("orig")
	var mm_v: Variant = job.get("mm")
	if not is_instance_valid(orig_v) or not is_instance_valid(mm_v):
		return true
	var orig := orig_v as MultiMeshInstance3D
	var mm := mm_v as MultiMesh
	if orig == null or mm == null or not orig.is_inside_tree():
		return true
	if int(job["k_idx"]) == 0 and mm != orig.multimesh:
		# Cleanup may compact the source while this job is yielding.
		mm = orig.multimesh
		if mm == null or mm.mesh == null or mm.instance_count == 0:
			return true
		job["mm"] = mm
		job["buf"] = PackedFloat32Array()
		job["buf_loaded"] = false
		job["ic"] = mm.instance_count
		job["stride"] = 0
		job["orig_aabb"] = AABB()
		job["buckets"] = {}
		job["max_dim"] = {}
		job["idx"] = 0
		job["phase"] = "classify"
		job.erase("build_buffer")
		job.erase("build_bounds")
		job.erase("build_j")
		job.erase("build_sub_mm")
	if not bool(job.get("buf_loaded", false)):
		var loaded_buf := SiteClear.get_valid_buffer(mm, force_all)
		var loaded_ic: int = int(job["ic"])
		var loaded_stride: int = 0
		if loaded_buf.size() > 0 and loaded_ic > 0 and (loaded_buf.size() % loaded_ic) == 0:
			loaded_stride = loaded_buf.size() / loaded_ic
		job["buf"] = loaded_buf
		job["stride"] = loaded_stride
		job["orig_aabb"] = mm.get_aabb() if loaded_stride == 0 else AABB()
		job["buf_loaded"] = true
		if not force_all and loaded_stride == 0:
			# Zero live GPU readback: avoid per-instance mm.get_instance_transform() stalls on D3D12.
			var fb_far: bool = bool(job["is_far"])
			var fb_key: String = "DEF_wall" if fb_far else "stone_plinth"
			orig.material_override = _bucket_mat(fb_key)
			_apply_b3_bucket_perf(orig, fb_key, fb_far, loaded_ic, 2.5, orig.cast_shadow)
			if fb_far:
				_stats["far_split"] = int(_stats["far_split"]) + 1
			else:
				_stats["split_mmi"] = int(_stats["split_mmi"]) + 1
			_stats["split_buckets"] = int(_stats["split_buckets"]) + 1
			return true
		if not force_all and Time.get_ticks_usec() >= deadline_usec:
			return false
	var ic: int = int(job["ic"])
	var stride: int = int(job["stride"])
	var buf: PackedFloat32Array = job["buf"]
	var buckets: Dictionary = job["buckets"]
	var max_dim_map: Dictionary = job["max_dim"]
	var gtransform: Transform3D = job["gtransform"]
	var is_far: bool = bool(job["is_far"])
	var is_coral_cell: bool = bool(job["is_coral_cell"])
	var orig_mat_v: Variant = job.get("orig_mat")
	var orig_mat: Material = orig_mat_v as Material if is_instance_valid(orig_mat_v) else null

	if String(job["phase"]) == "classify":
		var i: int = int(job["idx"])
		while i < ic:
			if stride >= 16:
				var off: int = i * stride
				var bx_x: float = buf[off + 0]
				var by_x: float = buf[off + 1]
				var bz_x: float = buf[off + 2]
				var ox: float = buf[off + 3]
				var bx_y: float = buf[off + 4]
				var by_y: float = buf[off + 5]
				var bz_y: float = buf[off + 6]
				var oy: float = buf[off + 7]
				var bx_z: float = buf[off + 8]
				var by_z: float = buf[off + 9]
				var bz_z: float = buf[off + 10]
				var oz: float = buf[off + 11]
				var sx: float = sqrt(bx_x * bx_x + bx_y * bx_y + bx_z * bx_z)
				var sy: float = sqrt(by_x * by_x + by_y * by_y + by_z * by_z)
				var sz: float = sqrt(bz_x * bz_x + bz_y * bz_y + bz_z * bz_z)
				if sx >= 0.001 and sy >= 0.001 and sz >= 0.001:
					var col := Color(buf[off + 12], buf[off + 13], buf[off + 14], buf[off + 15])
					var wx: float = gtransform.origin.x + ox
					var wz: float = gtransform.origin.z + oz
					var bkey: String = _classify_box_instance(col, sx, sy, sz, wx, wz, is_far)
					if not buckets.has(bkey):
						buckets[bkey] = []
						max_dim_map[bkey] = 0.0
					(buckets[bkey] as Array).append(i)
					var inst_md := maxf(sx, maxf(sy, sz))
					if inst_md > float(max_dim_map[bkey]):
						max_dim_map[bkey] = inst_md
			else:
				var xf: Transform3D = mm.get_instance_transform(i)
				var sx: float = xf.basis.x.length()
				var sy: float = xf.basis.y.length()
				var sz: float = xf.basis.z.length()
				if sx >= 0.001 and sy >= 0.001 and sz >= 0.001:
					var col: Color = mm.get_instance_color(i)
					var wpos: Vector3 = gtransform * xf.origin
					var bkey: String = _classify_box_instance(col, sx, sy, sz, wpos.x, wpos.z, is_far)
					if not buckets.has(bkey):
						buckets[bkey] = []
						max_dim_map[bkey] = 0.0
					(buckets[bkey] as Array).append(i)
					var inst_md2 := maxf(sx, maxf(sy, sz))
					if inst_md2 > float(max_dim_map[bkey]):
						max_dim_map[bkey] = inst_md2
			i += 1
			if not force_all and (i & 63) == 0 and Time.get_ticks_usec() >= deadline_usec:
				job["idx"] = i
				return false
		job["idx"] = i

		if buckets.is_empty():
			orig.material_override = _bucket_mat("DEF_wall" if is_far else "stone_plinth")
			if is_far:
				orig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return true

		if buckets.size() == 1:
			var only_key: String = buckets.keys()[0]
			if only_key == "foliage":
				orig.set_meta("b3_deferred_foliage", true)
				orig.add_to_group("B3_DeferredFoliage")
				_stats["deferred_foliage_inst"] = int(_stats["deferred_foliage_inst"]) + ic
			else:
				orig.material_override = _bucket_mat(only_key)
				_apply_b3_bucket_perf(orig, only_key, is_far, ic, float(max_dim_map.get(only_key, 2.5)), orig.cast_shadow)
				if is_far:
					_stats["far_split"] = int(_stats["far_split"]) + 1
				else:
					_stats["split_mmi"] = int(_stats["split_mmi"]) + 1
				_stats["split_buckets"] = int(_stats["split_buckets"]) + 1
			return true

		job["phase"] = "build"
		job["keys"] = buckets.keys()
		job["k_idx"] = 0
		if not force_all and (Time.get_ticks_usec() >= deadline_usec or _frame_mmi_rebuilds >= _mmi_rebuild_cap()):
			return false

	var parent: Node = orig.get_parent()
	var keys: Array = job["keys"]
	var k_idx: int = int(job["k_idx"])
	var orig_aabb: AABB = job["orig_aabb"]
	while k_idx < keys.size():
		var bkey: String = String(keys[k_idx])
		var idxs: Array = buckets[bkey]
		var n_inst: int = idxs.size()
		if n_inst > 0:
			var sub_mm: MultiMesh
			if stride >= 16:
				var sub_buf: PackedFloat32Array = job.get("build_buffer", PackedFloat32Array())
				var start_j := int(job.get("build_j", 0))
				var bounds: AABB = job.get("build_bounds", AABB())
				if sub_buf.size() != n_inst * stride:
					sub_buf = PackedFloat32Array()
					sub_buf.resize(n_inst * stride)
					start_j = 0
				job.erase("build_buffer")
				job.erase("build_bounds")
				job.erase("build_j")
				var mesh_bounds := mm.mesh.get_aabb()
				for j in range(start_j, n_inst):
					if not force_all and (j & 31) == 0 and Time.get_ticks_usec() >= deadline_usec:
						job["k_idx"] = k_idx
						job["build_buffer"] = sub_buf
						job["build_bounds"] = bounds
						job["build_j"] = j
						return false
					var offset := int(idxs[j]) * stride
					var dst := j * stride
					var inst_bounds := SiteClear.read_buffer_transform(buf, offset) * mesh_bounds
					bounds = inst_bounds if j == 0 else bounds.merge(inst_bounds)
					for f in range(stride):
						sub_buf[dst + f] = buf[offset + f]
				sub_mm = MultiMesh.new()
				sub_mm.transform_format = mm.transform_format
				sub_mm.use_colors = mm.use_colors
				sub_mm.use_custom_data = mm.use_custom_data
				sub_mm.mesh = mm.mesh
				sub_mm.instance_count = n_inst
				SiteClear.set_instance_buffer(sub_mm, sub_buf)
				sub_mm.custom_aabb = bounds
			else:
				var saved_mm_v: Variant = job.get("build_sub_mm", null)
				var start_j := int(job.get("build_j", 0))
				if saved_mm_v is MultiMesh:
					sub_mm = saved_mm_v as MultiMesh
				else:
					sub_mm = MultiMesh.new()
					sub_mm.transform_format = mm.transform_format
					sub_mm.use_colors = mm.use_colors
					sub_mm.use_custom_data = mm.use_custom_data
					sub_mm.mesh = mm.mesh
					sub_mm.instance_count = n_inst
					start_j = 0
				job.erase("build_sub_mm")
				job.erase("build_j")
				for j in range(start_j, n_inst):
					if not force_all and (j & 31) == 0 and Time.get_ticks_usec() >= deadline_usec:
						job["k_idx"] = k_idx
						job["build_sub_mm"] = sub_mm
						job["build_j"] = j
						return false
					var src_i := int(idxs[j])
					sub_mm.set_instance_transform(j, mm.get_instance_transform(src_i))
					sub_mm.set_instance_color(j, mm.get_instance_color(src_i))
					if mm.use_custom_data:
						sub_mm.set_instance_custom_data(j, mm.get_instance_custom_data(src_i))
				sub_mm.custom_aabb = orig_aabb
			if mm.visible_instance_count >= 0:
				var visible_count := 0
				for i in idxs:
					if i < mm.visible_instance_count:
						visible_count += 1
				sub_mm.visible_instance_count = visible_count

			var target_mmi: MultiMeshInstance3D
			if k_idx == 0:
				target_mmi = orig
				target_mmi.multimesh = sub_mm
				target_mmi.set_meta("b3_split_done", true)
				if is_coral_cell:
					target_mmi.set_meta("coral_art_checked", true)
			else:
				target_mmi = MultiMeshInstance3D.new()
				target_mmi.name = "%s_B3_%s" % [orig.name, "DeferredFoliage" if bkey == "foliage" else bkey]
				target_mmi.transform = orig.transform
				target_mmi.visible = orig.visible
				target_mmi.layers = orig.layers
				target_mmi.gi_mode = orig.gi_mode
				target_mmi.visibility_range_begin = orig.visibility_range_begin
				target_mmi.visibility_range_end = orig.visibility_range_end
				target_mmi.multimesh = sub_mm
				target_mmi.set_meta("b3_split_done", true)
				if orig.has_meta("ho_mmi_done"):
					target_mmi.set_meta("ho_mmi_done", true)
				if is_coral_cell:
					target_mmi.set_meta("coral_art_checked", true)
				if bkey == "foliage":
					target_mmi.set_meta("b3_deferred_foliage", true)
				parent.add_child(target_mmi)

			if bkey == "foliage":
				target_mmi.material_override = orig_mat
				target_mmi.cast_shadow = orig.cast_shadow
				target_mmi.set_meta("b3_deferred_foliage", true)
				target_mmi.add_to_group("B3_DeferredFoliage")
				_stats["deferred_foliage_inst"] = int(_stats["deferred_foliage_inst"]) + n_inst
			else:
				target_mmi.material_override = _bucket_mat(bkey)
				_apply_b3_bucket_perf(target_mmi, bkey, is_far, n_inst, float(max_dim_map.get(bkey, 2.5)), orig.cast_shadow)
				_stats["split_buckets"] = int(_stats["split_buckets"]) + 1
			_frame_mmi_rebuilds += 1
		k_idx += 1
		if not force_all and k_idx < keys.size() and (_frame_mmi_rebuilds >= _mmi_rebuild_cap() or Time.get_ticks_usec() >= deadline_usec):
			job["k_idx"] = k_idx
			return false

	if is_far:
		_stats["far_split"] = int(_stats["far_split"]) + 1
	else:
		_stats["split_mmi"] = int(_stats["split_mmi"]) + 1
	return true


func _restyle_far_roofs_and_decks(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and not (mi.mesh is QuadMesh):
			mi.material_override = _mats["far_roof_deck"]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.visibility_range_end <= 0.0:
				mi.visibility_range_end = 360.0
			_stats["far_roofs"] = int(_stats["far_roofs"]) + 1
	for ch in node.get_children():
		_restyle_far_roofs_and_decks(ch)


func _restyle_far_cell(far_node: Node) -> void:
	var is_coral_cell: bool = _is_coral_cell_name(String(far_node.name))
	_walk_far_cell(far_node, is_coral_cell)


func _walk_far_cell(node: Node, is_coral_cell: bool) -> void:
	var snapshot: Array = node.get_children().duplicate()
	for ch in snapshot:
		if ch is CollisionShape3D or ch is Area3D or ch is Label3D:
			continue
		if ch is MultiMeshInstance3D:
			var mmi := ch as MultiMeshInstance3D
			if mmi.multimesh != null and mmi.multimesh.mesh != null and not (mmi.multimesh.mesh is QuadMesh):
				_restyle_cell_mmi(mmi, true, is_coral_cell)
		elif ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if mi.name.begins_with("FarRealRoofsAndDecks"):
				if not mi.has_meta("b3_mi_done"):
					mi.material_override = _mats["far_roof_deck"]
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.set_meta("b3_mi_done", true)
					_stats["far_roofs"] = int(_stats["far_roofs"]) + 1
			elif not mi.name.begins_with("FarStrata"):
				_restyle_cell_mi(mi)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_walk_far_cell(ch, is_coral_cell)


func _restyle_s2_untouched() -> void:
	var s2: Node = _main.find_child("IslandRebuildPreview", true, false)
	if s2 == null:
		return
	_walk_s2(s2)


func _walk_s2(n: Node) -> void:
	if _is_station_protected(n):
		return
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var in_seven_stars: bool = (mi.get_parent() != null and mi.get_parent().name == "SevenStars")
		if not mi.has_meta("b3_mi_done") and (mi.visible or in_seven_stars) and mi.mesh != null and not (mi.mesh is QuadMesh):
			var sc: int = mi.mesh.get_surface_count()
			for s in range(sc):
				var mat: Material = mi.get_surface_override_material(s)
				if mat == null and mi.material_override != null:
					mat = mi.material_override
				if mat == null:
					mat = mi.mesh.surface_get_material(s)
				if mat is StandardMaterial3D:
					var sm := mat as StandardMaterial3D
					var rname := sm.resource_name
					if rname in ["S2_moss", "S2_pine", "S2_soil", "S2_flower"]:
						continue
					var hex := sm.albedo_color.to_html(false).to_lower()
					var rep: ShaderMaterial = null
					if hex in ["83cfc4", "95edd7"] or sm.emission_enabled or in_seven_stars:
						rep = _mats["beacon_sea_lantern"]
					elif hex in ["6e6b5c", "6e7369"]:
						rep = _mats["roof_deepslate"]
					elif hex in ["8c8775", "969180", "a8a391"]:
						rep = _mats["stone_plinth"]
					if rep != null:
						if mi.material_override != null:
							mi.material_override = rep
						else:
							mi.set_surface_override_material(s, rep)
						_stats["s2_arch"] = int(_stats["s2_arch"]) + 1
	for ch in n.get_children():
		_walk_s2(ch)


func _restyle_sky_expansion() -> void:
	var sky_exp: Node = _main.find_child("SkyExpansion", true, false)
	if sky_exp == null:
		return
	var sky_rock_mat: ShaderMaterial = null
	if layer != null:
		for ch in layer.get_children():
			if ch.name == "Batch2Restyle":
				var b2_mats: Variant = ch.get("_mats")
				if typeof(b2_mats) == TYPE_DICTIONARY and (b2_mats as Dictionary).has("terrain_sky"):
					sky_rock_mat = (b2_mats as Dictionary)["terrain_sky"] as ShaderMaterial
				break
	if sky_rock_mat == null:
		sky_rock_mat = ShaderMaterial.new()
		sky_rock_mat.shader = SH_TERRAIN
		sky_rock_mat.set_shader_parameter("top_tex", MCTex.tex("block/moss_block.png"))
		sky_rock_mat.set_shader_parameter("dirt_tex", MCTex.tex("block/calcite.png"))
		sky_rock_mat.set_shader_parameter("steep_tex", MCTex.tex("block/calcite.png"))
		sky_rock_mat.set_shader_parameter("SteepAltTex", MCTex.tex("block/polished_andesite.png"))
		sky_rock_mat.set_shader_parameter("sand_tex", MCTex.tex("block/calcite.png"))
		sky_rock_mat.set_shader_parameter("top_tint", Vector3(0.70, 0.88, 0.56))
		sky_rock_mat.set_shader_parameter("steep_tint", Vector3(0.95, 0.96, 0.98))
		sky_rock_mat.set_shader_parameter("tex_scale", 0.5)
		sky_rock_mat.set_shader_parameter("use_strata_vcol", 0.0)
		MCTex.register_mat(sky_rock_mat)

	for ch in sky_exp.get_children():
		if _is_station_protected(ch) or ch.has_meta("b3_mi_done"):
			continue
		if ch is MultiMeshInstance3D:
			var mmi := ch as MultiMeshInstance3D
			var mat: Material = mmi.material_override
			if mat == null and mmi.multimesh != null and mmi.multimesh.mesh != null and mmi.multimesh.mesh.get_surface_count() > 0:
				mat = mmi.multimesh.mesh.surface_get_material(0)
			if mat is StandardMaterial3D:
				var hex := (mat as StandardMaterial3D).albedo_color.to_html(false).to_lower()
				if hex == "a6b1ac" or ch.name.begins_with("SkyRock"):
					mmi.material_override = sky_rock_mat
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					_stats["sky_arch"] = int(_stats["sky_arch"]) + 1
		elif ch.name in ["SpringGardenArt", "MoonGalleryArt"]:
			_walk_sky_garden_arch(ch)


func _walk_sky_garden_arch(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_surface_override_material(s)
				if mat == null:
					mat = mi.mesh.surface_get_material(s)
				if mat is StandardMaterial3D:
					var sm := mat as StandardMaterial3D
					var rep := _map_craft_or_natv_std(sm, mi.global_position, mi.mesh.get_aabb().size)
					if rep != null:
						mi.set_surface_override_material(s, rep)
						_stats["sky_arch"] = int(_stats["sky_arch"]) + 1
	for ch in n.get_children():
		_walk_sky_garden_arch(ch)


func _restyle_travel_play() -> void:
	var tp: Node = _main.find_child("TravelPlay", true, false)
	if tp == null:
		return
	for ch in tp.get_children():
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if mi.mesh == null:
				continue
			if mi.name == "TravelRoutes":
				var sc: int = mi.mesh.get_surface_count()
				if sc >= 1:
					mi.set_surface_override_material(0, _mats["travel_deck"])
				if sc >= 2:
					mi.set_surface_override_material(1, _mats["travel_stone"])
				if sc >= 3:
					mi.set_surface_override_material(2, _mats["travel_wood"])
				if sc >= 4:
					mi.set_surface_override_material(3, _mats["beacon_sea_lantern"])
				_stats["travel"] = int(_stats["travel"]) + sc
			elif mi.mesh is PrismMesh:
				mi.material_override = _mats["beacon_sea_lantern"]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_stats["travel"] = int(_stats["travel"]) + 1
