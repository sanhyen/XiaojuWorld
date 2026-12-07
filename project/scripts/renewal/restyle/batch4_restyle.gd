extends Node
## Batch 4 Full-Map Foliage, Player, Animals, Vehicles, Boats & Dynamic Facilities Restyle:
## 1. Global Foliage & B3_DeferredFoliage (SphereMesh, CylinderMesh, ArrayMesh, BoxMesh, sk=9 bamboo,
##    SkyExpansion BlossomCrown/PineCrown/FallingBlossomPetals, S2_moss/pine/soil/flower, PlazaPlantingMesh)
## 2. Player Figure (12 native BoxMesh parts + 6 S2 clothing/hair detail BoxMeshes via scaled_local material_override)
## 3. Animals (38 child Node3Ds: Cows, Spotted Cows, Sheep, Rabbits + gull_batch_0..4 & butterfly_batch_0..2)
## 4. Vehicles (BayVehicles 14 bicycles & cargo tricycles, 329 MeshInstance3Ds)
## 5. Boats (ShallowBoatAdapter active/moored/free/public models + 43 dock/toy/origami children + dynamic node_added)
## 6. Gondola (PairedForestGondola110 2 cabins) & Windmill (ScenicWindmill130 4 spinning blades)

const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")
const SiteClear = preload("res://scripts/renewal/site_clear.gd")

const PALETTE_PATH := "res://data/renewal/palette_rebalance.json"
const SOFT_BUDGET_USEC := 800
const SPLIT_ASYNC_THRESHOLD := 0
const MAX_MMI_REBUILDS_PER_FRAME := 2
const MAX_MMI_REBUILDS_BURST := 4

var layer: Node
var _main: Node
var _world: Node
var _stream: Node
var _mats: Dictionary = {}
var _scan_timer := 0.0
var _restyle_disabled := false
var _player_styled := false
var _pending_dynamic: Array[WeakRef] = []
var _cell_queue: Array[Dictionary] = []
var _queued_cell_ids: Dictionary = {}
var _node_queue: Array[Dictionary] = []
var _split_jobs: Array[Dictionary] = []
var _frame_mmi_rebuilds := 0
var _styling_cell_id: int = 0
var _active_split_force := true
var _priority_focus := Vector3.ZERO
var _has_priority_focus := false
var _animal_roots_cached := false
var _animal_roots: Array[WeakRef] = []
var _full_palette_ready := false

var _stats: Dictionary = {
	"near_foliage_mmi": 0,
	"far_foliage_mmi": 0,
	"foliage_buckets": 0,
	"foliage_inst": 0,
	"bamboo": 0,
	"sky_foliage": 0,
	"s2_foliage": 0,
	"player_parts": 0,
	"animal_meshes": 0,
	"animal_batches": 0,
	"vehicle_meshes": 0,
	"boat_meshes": 0,
	"gondola_meshes": 0,
	"windmill_blades": 0,
	"windmill_struct": 0,
	"wheel_meshes": 0,
}


func setup(p_layer: Node) -> void:
	layer = p_layer
	_main = layer.main
	_world = layer.world
	_stream = layer.stream
	_restyle_disabled = OS.get_cmdline_user_args().has("--restyle=0")
	if _restyle_disabled:
		return
	_init_player_palette()


func _init_player_palette() -> void:
	_mats["pl_skin"] = MCTex.get_cached_arch_mat("B4_pl_skin", {
		"tex": "block/white_terracotta.png", "tint": Color(0.98, 0.84, 0.74),
		"scale": 4.0, "rough": 0.82, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_hair"] = MCTex.get_cached_arch_mat("B4_pl_hair", {
		"tex": "block/dark_oak_planks.png", "tint": Color(0.34, 0.29, 0.27),
		"scale": 4.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_eye"] = MCTex.get_cached_arch_mat("B4_pl_eye", {
		"tex": "block/black_concrete.png", "tint": Color(0.15, 0.15, 0.18),
		"scale": 4.0, "rough": 0.45, "spec": 0.45, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_jacket"] = MCTex.get_cached_arch_mat("B4_pl_jacket", {
		"tex": "block/white_wool.png", "tint": Color(0.86, 0.80, 0.88),
		"scale": 4.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_pants"] = MCTex.get_cached_arch_mat("B4_pl_pants", {
		"tex": "block/cyan_terracotta.png", "tint": Color(0.46, 0.56, 0.62),
		"scale": 4.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_pack"] = MCTex.get_cached_arch_mat("B4_pl_pack", {
		"tex": "block/bamboo_planks.png", "tint": Color(0.64, 0.68, 0.58),
		"scale": 4.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_collar"] = MCTex.get_cached_arch_mat("B4_pl_collar", {
		"tex": "block/white_wool.png", "tint": Color(0.95, 0.92, 0.86),
		"scale": 4.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_trim"] = MCTex.get_cached_arch_mat("B4_pl_trim", {
		"tex": "block/purple_wool.png", "tint": Color(0.62, 0.52, 0.66),
		"scale": 4.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_strap"] = MCTex.get_cached_arch_mat("B4_pl_strap", {
		"tex": "block/stripped_oak_log.png", "tint": Color(0.76, 0.70, 0.54),
		"scale": 4.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})


func _ensure_full_palette() -> void:
	if _full_palette_ready:
		return
	_full_palette_ready = true
	_init_palette()


func _init_palette() -> void:
	# 1. Foliage & Bark Palette (mc_foliage_block.gdshader — opaque single-pass, zero discard, Early-Z intact)
	# Note: no_mip=true keeps 16x16 cutout leaf alpha crisp at Mip 0 so inner-canopy core holes never blur out.
	_mats["fol_oak"] = MCTex.get_cached_foliage_mat("B4_fol_oak", {
		"tex": "block/oak_leaves.png", "scale": 1.35, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.80, 0.95, 0.78), "core_darken": 0.74,
		"vcol_strength": 1.0, "vcol_mode": 0, "vcol_gain": 1.22,
		"rough": 0.86, "spec": 0.18, "variation": 0.09, "crown_lift": 0.22,
	})
	_mats["fol_spruce"] = MCTex.get_cached_foliage_mat("B4_fol_spruce", {
		"tex": "block/spruce_leaves.png", "scale": 1.35, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.76, 0.94, 0.82), "core_darken": 0.76,
		"vcol_strength": 1.0, "vcol_mode": 0, "vcol_gain": 1.28,
		"rough": 0.88, "spec": 0.16, "variation": 0.09, "crown_lift": 0.18,
	})
	_mats["fol_birch"] = MCTex.get_cached_foliage_mat("B4_fol_birch", {
		"tex": "block/birch_leaves.png", "scale": 1.35, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.88, 0.92, 0.72), "core_darken": 0.74,
		"vcol_strength": 1.0, "vcol_mode": 0, "vcol_gain": 1.22,
		"rough": 0.86, "spec": 0.18, "variation": 0.09, "crown_lift": 0.22,
	})
	_mats["fol_cherry"] = MCTex.get_cached_foliage_mat("B4_fol_cherry", {
		"tex": "block/cherry_leaves.png", "scale": 1.35, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.88, 0.58, 0.70), "core_darken": 0.68,
		"vcol_strength": 0.85, "vcol_mode": 1, "vcol_gain": 1.12, "vcol_hue_keep": 0.32,
		"rough": 0.84, "spec": 0.20, "variation": 0.09, "crown_lift": 0.22,
	})
	_mats["fol_azalea"] = MCTex.get_cached_foliage_mat("B4_fol_azalea", {
		"tex": "block/azalea_leaves.png", "scale": 1.45, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.72, 0.92, 0.68), "core_darken": 0.68,
		"vcol_strength": 0.82, "vcol_mode": 1, "vcol_gain": 1.12, "vcol_hue_keep": 0.30,
		"rough": 0.86, "spec": 0.18, "variation": 0.09, "crown_lift": 0.20,
	})
	_mats["fol_azalea_flower"] = MCTex.get_cached_foliage_mat("B4_fol_azalea_flower", {
		"tex": "block/flowering_azalea_leaves.png", "scale": 1.45, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.80, 0.86, 0.70), "core_darken": 0.68,
		"vcol_strength": 0.85, "vcol_mode": 1, "vcol_gain": 1.14, "vcol_hue_keep": 0.38,
		"rough": 0.84, "spec": 0.20, "variation": 0.09, "crown_lift": 0.22,
	})
	_mats["fol_moss"] = MCTex.get_cached_foliage_mat("B4_fol_moss", {
		"tex": "block/moss_block.png", "scale": 1.40, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": false,
		"vcol_strength": 0.70, "vcol_mode": 1, "vcol_gain": 1.08, "vcol_hue_keep": 0.24,
		"rough": 0.90, "spec": 0.14, "variation": 0.07, "crown_lift": 0.14,
	})
	_mats["fol_flower"] = MCTex.get_cached_foliage_mat("B4_fol_flower", {
		"tex": "block/flowering_azalea_leaves.png", "scale": 1.65, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.82, 0.90, 0.74), "core_darken": 0.70,
		"vcol_strength": 0.92, "vcol_mode": 1, "vcol_gain": 1.20, "vcol_hue_keep": 0.68,
		"rough": 0.82, "spec": 0.20, "variation": 0.09, "crown_lift": 0.22,
	})
	_mats["bark_oak"] = MCTex.get_cached_foliage_mat("B4_bark_oak", {
		"tex": "block/oak_log.png", "cap_tex": "block/oak_log_top.png", "cap_axis_mode": 1,
		"scale": 1.10, "space_mode": 1.0, "no_mip": true, "use_alpha_core": false,
		"vcol_strength": 0.55, "vcol_mode": 1, "vcol_gain": 1.06, "vcol_hue_keep": 0.18,
		"rough": 0.88, "spec": 0.16, "variation": 0.05, "crown_lift": 0.06,
	})
	_mats["bark_spruce"] = MCTex.get_cached_foliage_mat("B4_bark_spruce", {
		"tex": "block/spruce_log.png", "cap_tex": "block/spruce_log_top.png", "cap_axis_mode": 1,
		"scale": 1.10, "space_mode": 1.0, "no_mip": true, "use_alpha_core": false,
		"vcol_strength": 0.55, "vcol_mode": 1, "vcol_gain": 1.06, "vcol_hue_keep": 0.18,
		"rough": 0.88, "spec": 0.16, "variation": 0.05, "crown_lift": 0.06,
	})
	_mats["bamboo_stalk"] = MCTex.get_cached_foliage_mat("B4_bamboo_stalk", {
		"tex": "block/bamboo_stalk.png", "cap_tex": "block/bamboo_block_top.png", "cap_axis_mode": 1,
		"scale": 1.25, "space_mode": 1.0, "no_mip": true, "use_alpha_core": false,
		"vcol_strength": 0.55, "vcol_mode": 1, "vcol_gain": 1.10, "vcol_hue_keep": 0.18,
		"rough": 0.82, "spec": 0.22, "variation": 0.05, "crown_lift": 0.12,
	})

	# SkyExpansion dedicated crown & petal materials (use_colors == false on SkyExpansion crowns)
	_mats["sky_crown_cherry"] = MCTex.get_cached_foliage_mat("B4_sky_crown_cherry", {
		"tex": "block/cherry_leaves.png", "scale": 1.35, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.88, 0.58, 0.70), "core_darken": 0.68,
		"vcol_strength": 0.0, "vcol_mode": 1, "tint": Color(1.02, 0.94, 0.98),
		"rough": 0.84, "spec": 0.20, "variation": 0.09, "crown_lift": 0.22,
	})
	_mats["sky_crown_spruce"] = MCTex.get_cached_foliage_mat("B4_sky_crown_spruce", {
		"tex": "block/spruce_leaves.png", "scale": 1.35, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.76, 0.94, 0.82), "core_darken": 0.76,
		"vcol_strength": 0.0, "vcol_mode": 0, "tint": Color(0.42, 0.70, 0.52),
		"rough": 0.86, "spec": 0.18, "variation": 0.09, "crown_lift": 0.20,
	})
	_mats["sky_petals"] = MCTex.get_cached_petals_mat("B4_sky_petals", {
		"tex": "block/cherry_leaves.png", "tint": Color(0.98, 0.76, 0.84),
		"scale": 0.5, "emit_night": 0.18,
	})

	# S2 Untouched Vegetation (S2_moss, S2_pine, S2_soil, S2_flower)
	_mats["s2_moss"] = MCTex.get_cached_foliage_mat("B4_s2_moss", {
		"tex": "block/moss_block.png", "scale": 1.25, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": false, "vcol_strength": 0.0, "vcol_mode": 1,
		"tint": Color(0.92, 0.98, 0.86), "rough": 0.90, "spec": 0.14, "variation": 0.07,
	})
	_mats["s2_pine"] = MCTex.get_cached_foliage_mat("B4_s2_pine", {
		"tex": "block/spruce_leaves.png", "scale": 1.35, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.76, 0.94, 0.82), "core_darken": 0.76,
		"vcol_strength": 0.0, "vcol_mode": 0, "tint": Color(0.42, 0.68, 0.50), "variation": 0.09,
	})
	_mats["s2_soil"] = MCTex.get_cached_arch_mat("B4_s2_soil", {
		"tex": "block/coarse_dirt.png", "cap_tex": "block/grass_block_top.png", "cap_axis_mode": 0,
		"tint": Color(0.90, 0.84, 0.76), "scale": 1.25, "rough": 0.92, "space_mode": 0.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["s2_flower"] = MCTex.get_cached_foliage_mat("B4_s2_flower", {
		"tex": "block/flowering_azalea_leaves.png", "scale": 1.45, "space_mode": 0.0, "no_mip": true,
		"use_alpha_core": true, "core_tint": Color(0.84, 0.62, 0.76), "core_darken": 0.68,
		"vcol_strength": 0.0, "vcol_mode": 1, "tint": Color(1.02, 0.90, 0.94), "variation": 0.09,
	})

	# 2. Player Figure Palette (space_mode = 1.0 scaled_local so limb animations never swim)
	_mats["pl_skin"] = MCTex.get_cached_arch_mat("B4_pl_skin", {
		"tex": "block/white_terracotta.png", "tint": Color(0.98, 0.84, 0.74),
		"scale": 4.0, "rough": 0.82, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_hair"] = MCTex.get_cached_arch_mat("B4_pl_hair", {
		"tex": "block/dark_oak_planks.png", "tint": Color(0.34, 0.29, 0.27),
		"scale": 4.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_eye"] = MCTex.get_cached_arch_mat("B4_pl_eye", {
		"tex": "block/black_concrete.png", "tint": Color(0.15, 0.15, 0.18),
		"scale": 4.0, "rough": 0.45, "spec": 0.45, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_jacket"] = MCTex.get_cached_arch_mat("B4_pl_jacket", {
		"tex": "block/white_wool.png", "tint": Color(0.86, 0.80, 0.88),
		"scale": 4.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_pants"] = MCTex.get_cached_arch_mat("B4_pl_pants", {
		"tex": "block/cyan_terracotta.png", "tint": Color(0.46, 0.56, 0.62),
		"scale": 4.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_pack"] = MCTex.get_cached_arch_mat("B4_pl_pack", {
		"tex": "block/bamboo_planks.png", "tint": Color(0.64, 0.68, 0.58),
		"scale": 4.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_collar"] = MCTex.get_cached_arch_mat("B4_pl_collar", {
		"tex": "block/white_wool.png", "tint": Color(0.95, 0.92, 0.86),
		"scale": 4.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_trim"] = MCTex.get_cached_arch_mat("B4_pl_trim", {
		"tex": "block/purple_wool.png", "tint": Color(0.62, 0.52, 0.66),
		"scale": 4.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["pl_strap"] = MCTex.get_cached_arch_mat("B4_pl_strap", {
		"tex": "block/stripped_oak_log.png", "tint": Color(0.76, 0.70, 0.54),
		"scale": 4.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})

	# 3. Animals Palette (space_mode = 1.0 scaled_local)
	_mats["an_white_wool"] = MCTex.get_cached_arch_mat("B4_an_white_wool", {
		"tex": "block/white_wool.png", "tint": Color(0.96, 0.94, 0.90),
		"scale": 3.5, "rough": 0.90, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["an_cream_wool"] = MCTex.get_cached_arch_mat("B4_an_cream_wool", {
		"tex": "block/white_wool.png", "tint": Color(0.88, 0.82, 0.70),
		"scale": 3.5, "rough": 0.90, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["an_brown_wool"] = MCTex.get_cached_arch_mat("B4_an_brown_wool", {
		"tex": "block/brown_wool.png", "tint": Color(0.84, 0.70, 0.54),
		"scale": 3.5, "rough": 0.88, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["an_spot_dark"] = MCTex.get_cached_arch_mat("B4_an_spot_dark", {
		"tex": "block/brown_terracotta.png", "tint": Color(0.72, 0.58, 0.46),
		"scale": 3.5, "rough": 0.88, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["an_skin_gray"] = MCTex.get_cached_arch_mat("B4_an_skin_gray", {
		"tex": "block/light_gray_terracotta.png", "tint": Color(0.86, 0.80, 0.74),
		"scale": 3.5, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["an_pink_ear"] = MCTex.get_cached_arch_mat("B4_an_pink_ear", {
		"tex": "block/pink_wool.png", "tint": Color(0.94, 0.78, 0.80),
		"scale": 4.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["an_eye"] = MCTex.get_cached_arch_mat("B4_an_eye", {
		"tex": "block/black_concrete.png", "tint": Color(0.18, 0.20, 0.18),
		"scale": 4.0, "rough": 0.45, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["an_batch_uc"] = MCTex.get_cached_arch_mat("B4_an_batch_uc", {
		"tex": "block/white_wool.png", "tint": Color(1.0, 1.0, 1.0),
		"scale": 4.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "vcol_strength": 0.95, "no_mip": true,
	})

	# 4. Vehicles Palette (space_mode = 1.0 scaled_local)
	_mats["veh_tire"] = MCTex.get_cached_arch_mat("B4_veh_tire", {
		"tex": "block/black_concrete.png", "cap_tex": "block/polished_deepslate.png", "cap_axis_mode": 0,
		"tint": Color(0.28, 0.28, 0.30), "scale": 3.0, "rough": 0.90, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["veh_metal"] = MCTex.get_cached_arch_mat("B4_veh_metal", {
		"tex": "block/iron_block.png", "tint": Color(0.84, 0.86, 0.88),
		"scale": 2.5, "metal": 0.42, "rough": 0.48, "spec": 0.45, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["veh_wood"] = MCTex.get_cached_arch_mat("B4_veh_wood", {
		"tex": "block/oak_planks.png", "cap_tex": "block/stripped_oak_log.png", "cap_axis_mode": 0,
		"tint": Color(0.94, 0.86, 0.74), "scale": 2.5, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["veh_body_cream"] = MCTex.get_cached_arch_mat("B4_veh_body_cream", {
		"tex": "block/quartz_block_side.png", "tint": Color(0.96, 0.92, 0.84),
		"scale": 2.5, "rough": 0.76, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["veh_body_teal"] = MCTex.get_cached_arch_mat("B4_veh_body_teal", {
		"tex": "block/oxidized_cut_copper.png", "tint": Color(0.86, 0.94, 0.92),
		"scale": 2.5, "rough": 0.72, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["veh_body_red"] = MCTex.get_cached_arch_mat("B4_veh_body_red", {
		"tex": "block/red_terracotta.png", "tint": Color(0.92, 0.56, 0.48),
		"scale": 2.5, "rough": 0.76, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["veh_canopy"] = MCTex.get_cached_arch_mat("B4_veh_canopy", {
		"tex": "block/white_wool.png", "tint": Color(0.96, 0.94, 0.90),
		"scale": 2.5, "rough": 0.88, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["veh_lamp"] = MCTex.get_cached_arch_mat("B4_veh_lamp", {
		"tex": "block/glowstone.png", "tint": Color(1.0, 0.92, 0.68),
		"scale": 3.0, "rough": 0.42, "emit": 1.25, "emit_night": 2.4, "emit_col": Color(1.0, 0.82, 0.46),
		"space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["veh_glass"] = MCTex.get_cached_glass_mat("B4_veh_glass", {
		"tex": "block/light_blue_stained_glass.png", "tint": Color(0.76, 0.90, 0.96, 0.26),
		"alpha": 0.26, "scale": 2.0, "rough": 0.08, "spec": 0.85, "space_mode": 1.0, "no_mip": true,
	})

	# 5. Boats, Gondola & Windmill Palette (space_mode = 1.0 scaled_local)
	_mats["boat_hull"] = MCTex.get_cached_arch_mat("B4_boat_hull", {
		"tex": "block/spruce_planks.png", "cap_tex": "block/spruce_log.png", "cap_axis_mode": 0,
		"tint": Color(0.92, 0.82, 0.70), "scale": 2.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["boat_hull_mmi"] = MCTex.get_cached_arch_mat("B4_boat_hull_mmi", {
		"tex": "block/white_wool.png", "cap_tex": "block/white_wool.png", "cap_axis_mode": 0,
		"tint": Color(1.0, 1.0, 1.0), "scale": 2.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "vcol_strength": 1.0, "no_mip": true,
	})
	_mats["boat_deck"] = MCTex.get_cached_arch_mat("B4_boat_deck", {
		"tex": "block/oak_planks.png", "cap_tex": "block/stripped_oak_log.png", "cap_axis_mode": 0,
		"tint": Color(0.96, 0.88, 0.76), "scale": 2.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["boat_trim"] = MCTex.get_cached_arch_mat("B4_boat_trim", {
		"tex": "block/dark_oak_planks.png", "tint": Color(0.84, 0.76, 0.68),
		"scale": 2.0, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["boat_sail"] = MCTex.get_cached_arch_mat("B4_boat_sail", {
		"tex": "block/white_wool.png", "tint": Color(0.96, 0.95, 0.92),
		"scale": 2.0, "rough": 0.88, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["boat_paper"] = MCTex.get_cached_arch_mat("B4_boat_paper", {
		"tex": "block/calcite.png", "tint": Color(0.98, 0.96, 0.92),
		"scale": 2.5, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["gondola_roof"] = MCTex.get_cached_arch_mat("B4_gondola_roof", {
		"tex": "block/dark_prismarine.png", "tint": Color(0.88, 0.96, 0.92),
		"scale": 2.0, "rough": 0.76, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["gondola_wood"] = MCTex.get_cached_arch_mat("B4_gondola_wood", {
		"tex": "block/spruce_planks.png", "tint": Color(0.94, 0.86, 0.74),
		"scale": 2.0, "rough": 0.84, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["gondola_post"] = MCTex.get_cached_arch_mat("B4_gondola_post", {
		"tex": "block/iron_block.png", "tint": Color(0.92, 0.90, 0.84),
		"scale": 2.0, "metal": 0.35, "rough": 0.52, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["gondola_glass"] = MCTex.get_cached_glass_mat("B4_gondola_glass", {
		"tex": "block/light_blue_stained_glass.png", "tint": Color(0.74, 0.90, 0.96, 0.24),
		"alpha": 0.24, "scale": 1.5, "rough": 0.08, "spec": 0.86, "space_mode": 1.0, "no_mip": true,
	})
	_mats["windmill_blade"] = MCTex.get_cached_arch_mat("B4_windmill_blade", {
		"tex": "block/white_wool.png", "cap_tex": "block/oak_planks.png", "cap_axis_mode": 0,
		"tint": Color(0.96, 0.92, 0.84), "scale": 1.5, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["windmill_nacelle"] = MCTex.get_cached_arch_mat("B4_windmill_nacelle", {
		"tex": "block/white_wool.png", "cap_tex": "block/smooth_stone.png", "cap_axis_mode": 0,
		"tint": Color(0.95, 0.90, 0.80), "scale": 1.25, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats["windmill_legs"] = MCTex.get_cached_arch_mat("B4_windmill_legs", {
		"tex": "block/oak_planks.png", "cap_tex": "block/spruce_log.png", "cap_axis_mode": 0,
		"tint": Color(0.92, 0.86, 0.74), "scale": 1.25, "rough": 0.86, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_apply_palette_rebalance()


func _apply_palette_rebalance() -> void:
	var cfg := MCTex.get_palette_config()
	if cfg.is_empty():
		return
	# Note: "foliage" / "architecture" / "petals" are already applied inside MCTex;
	# only apply explicit optional "batch4" overrides here to avoid double-scaling.
	var b4_raw: Variant = cfg.get("batch4", null)
	if not (b4_raw is Dictionary):
		return
	var b4_cfg := b4_raw as Dictionary
	var vcol_gain_scale: float = float(b4_cfg.get("vcol_gain_scale", 1.0))
	var vcol_gain_abs: Variant = b4_cfg.get("vcol_gain", null)
	var crown_lift_scale: float = float(b4_cfg.get("crown_lift_scale", 1.0))
	var crown_lift_abs: Variant = b4_cfg.get("crown_lift", null)
	var sat_scale: float = float(b4_cfg.get("saturation_scale", 1.0))
	var params_raw: Variant = b4_cfg.get("params", {})
	var params_map: Dictionary = params_raw if params_raw is Dictionary else {}
	for k in _mats.keys():
		var mat: Variant = _mats[k]
		if not (mat is ShaderMaterial):
			continue
		var smat := mat as ShaderMaterial
		var ks := str(k)
		if ks.begins_with("fol_") or ks.begins_with("sky_") or ks.begins_with("bamboo") or ks.begins_with("s2_"):
			var vg: Variant = smat.get_shader_parameter("vcol_gain")
			if vg != null:
				var fvg := float(vg)
				if vcol_gain_abs != null and ks.begins_with("fol_"):
					fvg = float(vcol_gain_abs)
				elif absf(vcol_gain_scale - 1.0) > 0.001:
					fvg *= vcol_gain_scale
				smat.set_shader_parameter("vcol_gain", clampf(fvg, 0.4, 2.0))
			var cl: Variant = smat.get_shader_parameter("crown_lift")
			if cl != null:
				var fcl := float(cl)
				if crown_lift_abs != null and ks.begins_with("fol_"):
					fcl = float(crown_lift_abs)
				elif absf(crown_lift_scale - 1.0) > 0.001:
					fcl *= crown_lift_scale
				smat.set_shader_parameter("crown_lift", clampf(fcl, 0.0, 0.5))
		if absf(sat_scale - 1.0) > 0.001:
			var ct: Variant = smat.get_shader_parameter("core_tint")
			if ct is Color:
				var col := ct as Color
				smat.set_shader_parameter("core_tint", Color.from_hsv(col.h, clampf(col.s * sat_scale, 0.0, 1.0), col.v, col.a))
		var per: Variant = params_map.get(ks, params_map.get(smat.resource_name, null))
		if per is Dictionary:
			for pkey in (per as Dictionary).keys():
				smat.set_shader_parameter(String(pkey), (per as Dictionary)[pkey])


func apply() -> void:
	if _restyle_disabled or _main == null:
		return
	_restyle_player_figure()
	if _main.get("bay") != null:
		_ensure_full_palette()
		_restyle_animals()
		_restyle_vehicles()
		_restyle_boats()
	if _main.get("transport") != null:
		_ensure_full_palette()
		_restyle_gondola()
	if layer != null and layer.get("sky_island") != null:
		_ensure_full_palette()
		_restyle_s2_foliage()
	if layer != null and layer.get("wheel") != null:
		_ensure_full_palette()
		_restyle_wheel_foliage()
	if get_tree() != null and not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	print("BATCH4_RESTYLE_APPLIED ", JSON.stringify(_stats))


func on_external_sector_mounted(_mounted_node: Node = null, sid: String = "") -> void:
	if _restyle_disabled or _main == null:
		return
	_ensure_full_palette()
	if sid == "world_life":
		_restyle_animals()
		_restyle_vehicles()
		_restyle_boats()
		_restyle_gondola()
		return
	if sid.is_empty() or sid == "sky_expansion":
		_restyle_sky_expansion_foliage()
	if sid.is_empty() or sid == "sky_island":
		_restyle_s2_foliage()
	if sid.is_empty() or sid == "ferris_wheel":
		_restyle_wheel_foliage()


func _process(delta: float) -> void:
	if _restyle_disabled or _stream == null:
		return
	if not _player_styled:
		_restyle_player_figure()
	if not _pending_dynamic.is_empty():
		_flush_dynamic_nodes(true)
	if has_pending_work():
		_drain_work(SOFT_BUDGET_USEC, false)
	_scan_timer += delta
	if _scan_timer < 1.5:
		return
	_scan_timer = 0.0
	_scan_loaded_world(false)


func on_b3_cell_done(cell: Node, is_far: bool) -> void:
	if _restyle_disabled or not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	if cell.has_meta("b4_cell_done"):
		return
	var cname := String(cell.name)
	if cname.begins_with("Cell_") or cname.begins_with("Far_"):
		_ensure_full_palette()
		_enqueue_cell(cell, is_far)


## Force immediate settlement & restyling of all currently resident cells (used by batch4_verify.gd after ready_near).
func flush_pending_cells() -> void:
	if _restyle_disabled or _stream == null:
		return
	_ensure_full_palette()
	if layer != null:
		var b3: Node = layer.get("batch3_restyle") as Node
		if b3 != null and b3.has_method("flush_pending_cells"):
			b3.call("flush_pending_cells")
	_restyle_player_figure()
	_restyle_animals()
	_restyle_vehicles()
	_restyle_boats()
	_restyle_gondola()
	_restyle_sky_expansion_foliage()
	_restyle_s2_foliage()
	_restyle_wheel_foliage()
	var wm: Node = _main.find_child("ScenicWindmill130", true, false) if _main != null else null
	if wm != null:
		_restyle_windmill_blades(wm)
	if not _pending_dynamic.is_empty():
		_flush_dynamic_nodes(false)
	_scan_loaded_world(true)
	_drain_work(0, true)


func has_pending_work() -> bool:
	return not _cell_queue.is_empty() or not _node_queue.is_empty() or not _split_jobs.is_empty()


func has_near_pending(center: Vector3, radius: float) -> bool:
	var r2 := (radius + 140.0) * (radius + 140.0)
	for item in _cell_queue:
		var p: Vector3 = item.get("pos", Vector3.ZERO)
		var dx := p.x - center.x
		var dz := p.z - center.z
		if dx * dx + dz * dz <= r2:
			return true
	return not _node_queue.is_empty() or not _split_jobs.is_empty()


func flush_near_budgeted(center: Vector3, radius: float, max_usec: int = 2500) -> bool:
	if _restyle_disabled or _stream == null:
		return false
	_has_priority_focus = true
	_priority_focus = center
	if not _pending_dynamic.is_empty():
		_flush_dynamic_nodes(true, max_usec)
	_scan_loaded_world(false, center, radius + 140.0)
	_drain_work(max_usec, false)
	_has_priority_focus = false
	return has_near_pending(center, radius)


func _is_station_protected(node: Node) -> bool:
	var cur := node
	for _hop in range(8):
		if cur == null or not is_instance_valid(cur):
			break
		if cur.name == "StationRebuild" or cur.is_in_group("station_rebuild") or cur.has_meta("station_rebuild") or cur.name == "CastleMainHub" or cur.has_meta("castle_main_hub"):
			return true
		cur = cur.get_parent()
	return false


func _is_b01_monument_pos(wx: float, wz: float) -> bool:
	if absf(wx - 294.5) <= 1.25 and absf(wz - 252.0) <= 1.25:
		return true
	if absf(wx - 283.3) <= 1.15 and absf(wz - 243.75) <= 0.65:
		return true
	return false


func _on_node_added(node: Node) -> void:
	# O(1) type-check fast-reject BEFORE any .name / str() / parent walk / meta lookup
	if _restyle_disabled or not (node is MeshInstance3D or node is MultiMeshInstance3D):
		return
	if node.has_meta("b4_done"):
		return
	if _stream != null and _stream.is_ancestor_of(node):
		return
	if _is_station_protected(node):
		return
	if String(node.name).contains("_B4"):
		return
	var p: Node = node.get_parent()
	var hops := 0
	while p != null and hops < 5:
		var pn := String(p.name)
		if pn.contains("Boat") or pn.contains("boat") or pn.contains("Vessel") or pn == "ScenicWindmill130" or pn == "PairedForestGondola110":
			_pending_dynamic.append(weakref(node))
			return
		var scr: Script = p.get_script() as Script
		if scr != null and scr.resource_path.ends_with("shallow_boat_adapter.gd"):
			_pending_dynamic.append(weakref(node))
			return
		p = p.get_parent()
		hops += 1


func _flush_dynamic_nodes(budgeted: bool = true, max_usec: int = 900) -> void:
	var span := FrameBudget.begin_span() if budgeted else 0
	var deadline := (Time.get_ticks_usec() + mini(max_usec, FrameBudget.remaining_usec(max_usec, "batch4"))) if budgeted else 0
	if budgeted and deadline <= span + FrameBudget.MIN_STEP_USEC:
		FrameBudget.end_span(span, "batch4")
		return
	var count := 0
	while not _pending_dynamic.is_empty():
		if budgeted and count > 0 and Time.get_ticks_usec() >= deadline:
			break
		count += 1
		var wr: WeakRef = _pending_dynamic.pop_back()
		if wr == null:
			continue
		var n := wr.get_ref() as Node
		if n == null or not is_instance_valid(n) or not n.is_inside_tree():
			continue
		var p: Node = n.get_parent()
		if p != null and p.name == "ScenicWindmill130":
			_restyle_windmill_blades(p)
		elif p != null and p.name.contains("Gondola") and n is MeshInstance3D:
			_style_gondola_mi(n as MeshInstance3D)
		else:
			_walk_boat_node(n)
	if budgeted:
		FrameBudget.end_span(span, "batch4")


# ------------------------------------------------------------------------------
# 1. Global Foliage & B3_DeferredFoliage (Cell_*, DistantWorld/Far_*, sk=9, SkyExpansion, S2)
# ------------------------------------------------------------------------------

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


func _enqueue_cell(cell: Node, is_far: bool) -> void:
	if not is_instance_valid(cell):
		return
	var cid: int = cell.get_instance_id()
	if _queued_cell_ids.has(cid):
		return
	_queued_cell_ids[cid] = true
	var pos := _cell_world_pos(cell)
	_cell_queue.append({"ref": weakref(cell), "cid": cid, "is_far": is_far, "pos": pos})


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
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	var chosen: Dictionary = _cell_queue[best_idx]
	_cell_queue.remove_at(best_idx)
	return chosen


func _collect_foliage_cell_items(cell: Node, is_far: bool) -> void:
	var stack: Array = [cell]
	while not stack.is_empty():
		var raw_cur: Variant = stack.pop_back()
		if not is_instance_valid(raw_cur):
			continue
		var cur := raw_cur as Node
		if cur == null:
			continue
		var children := cur.get_children()
		for i in range(children.size() - 1, -1, -1):
			var raw_ch: Variant = children[i]
			if not is_instance_valid(raw_ch):
				continue
			var ch := raw_ch as Node
			if ch == null or _is_station_protected(ch):
				continue
			if ch is CollisionShape3D or ch is Area3D or ch is Label3D:
				continue
			if ch.name == "ScenicWindmill130":
				_node_queue.append({"ref": weakref(ch), "is_far": is_far, "kind": "windmill"})
				continue
			if ch is MultiMeshInstance3D:
				if not ch.has_meta("b4_done") and not ch.has_meta("b4_queued"):
					ch.set_meta("b4_queued", true)
					_node_queue.append({"ref": weakref(ch), "is_far": is_far, "kind": "mmi"})
			elif ch is MeshInstance3D:
				if not ch.has_meta("b4_done") and not ch.has_meta("b4_queued"):
					ch.set_meta("b4_queued", true)
					_node_queue.append({"ref": weakref(ch), "is_far": is_far, "kind": "mi"})
			stack.append(ch)


func _scan_loaded_world(force_all: bool = false, focus: Vector3 = Vector3.ZERO, focus_r: float = -1.0) -> void:
	if _stream == null:
		return
	var use_focus: bool = focus_r > 0.0
	var r2: float = focus_r * focus_r
	for c in _stream.get_children():
		var cname: String = c.name
		if cname.begins_with("Cell_"):
			# Strictly wait until Batch 3 has finished splitting & tagging this cell
			if not c.has_meta("b3_cell_done") or c.has_meta("b4_cell_done"):
				continue
			if use_focus and c is Node3D:
				var gp := _cell_world_pos(c)
				var dx := gp.x - focus.x
				var dz := gp.z - focus.z
				if dx * dx + dz * dz > r2:
					continue
			_enqueue_cell(c, false)
		elif cname == "DistantWorld":
			for fc in c.get_children():
				var fname: String = fc.name
				if fname.begins_with("Far_"):
					if not fc.has_meta("b3_cell_done") or fc.has_meta("b4_cell_done"):
						continue
					if use_focus and fc is Node3D:
						var fgp := _cell_world_pos(fc)
						var fdx := fgp.x - focus.x
						var fdz := fgp.z - focus.z
						if fdx * fdx + fdz * fdz > r2:
							continue
					_enqueue_cell(fc, true)
	# Safety sweep for any B3_DeferredFoliage MMIs in settled cells (or added after b4_cell_done)
	if get_tree() != null:
		for n in get_tree().get_nodes_in_group("B3_DeferredFoliage"):
			if not (n is MultiMeshInstance3D):
				continue
			var mmi := n as MultiMeshInstance3D
			if mmi.has_meta("b4_done") or mmi.has_meta("b4_queued") or not is_instance_valid(mmi) or not mmi.is_inside_tree():
				continue
			var anc: Node = mmi.get_parent()
			var cell: Node = null
			var hops := 0
			while anc != null and hops < 5:
				if anc.has_meta("b3_cell_done"):
					cell = anc
					break
				anc = anc.get_parent()
				hops += 1
			if cell == null or not cell.has_meta("b4_cell_done"):
				continue
			var gp: Node = cell.get_parent()
			var is_far: bool = gp != null and gp.name == "DistantWorld"
			mmi.set_meta("b4_queued", true)
			_node_queue.append({"ref": weakref(mmi), "is_far": is_far, "kind": "mmi"})
	if force_all:
		_drain_work(0, true)


func _mmi_rebuild_cap() -> int:
	return MAX_MMI_REBUILDS_BURST if FrameBudget.is_burst_active() else MAX_MMI_REBUILDS_PER_FRAME


func _drain_work(soft_cap_usec: int, force_all: bool) -> void:
	var span := FrameBudget.begin_span() if not force_all else 0
	var deadline_usec := (Time.get_ticks_usec() + mini(soft_cap_usec, FrameBudget.remaining_usec(soft_cap_usec, "batch4"))) if not force_all else 0
	if not force_all and deadline_usec <= span + FrameBudget.MIN_STEP_USEC:
		FrameBudget.end_span(span, "batch4")
		return
	_frame_mmi_rebuilds = 0
	var rebuild_cap := _mmi_rebuild_cap()
	var steps := 0
	while has_pending_work():
		if _split_jobs.is_empty() and _node_queue.is_empty():
			_complete_styling_cell()
		if not force_all and steps > 0 and Time.get_ticks_usec() >= deadline_usec:
			break
		steps += 1
		if not _split_jobs.is_empty():
			var job: Dictionary = _split_jobs[0]
			if not force_all and _frame_mmi_rebuilds >= rebuild_cap and String(job.get("phase", "")).begins_with("build"):
				break
			var done_job := false
			if String(job.get("kind", "")) == "gap":
				done_job = _step_gap_split_job(job, deadline_usec, force_all)
			else:
				done_job = _step_deferred_split_job(job, deadline_usec, force_all)
			if done_job:
				_split_jobs.pop_front()
			continue
		if not _node_queue.is_empty():
			if not force_all and _frame_mmi_rebuilds >= rebuild_cap and String(_node_queue[0].get("kind", "")) == "mmi":
				break
			var item: Dictionary = _node_queue.pop_front()
			var wr: WeakRef = item.get("ref") as WeakRef
			var n: Node = wr.get_ref() as Node if wr != null else null
			if n != null and is_instance_valid(n) and n.is_inside_tree():
				n.remove_meta("b4_queued")
				var kind: String = String(item.get("kind", ""))
				var is_far: bool = bool(item.get("is_far", false))
				if kind == "windmill":
					_restyle_windmill_blades(n)
				elif kind == "mmi":
					_active_split_force = force_all
					_restyle_cell_foliage_mmi(n as MultiMeshInstance3D, is_far)
					_active_split_force = true
				elif kind == "mi":
					_restyle_cell_foliage_mi(n as MeshInstance3D, is_far)
			continue
		if not _cell_queue.is_empty():
			var crow: Dictionary = _pop_nearest_cell()
			var cwr: WeakRef = crow.get("ref") as WeakRef
			var cell: Node = cwr.get_ref() as Node if cwr != null else null
			var cid: int = int(crow.get("cid", 0))
			if cell != null and is_instance_valid(cell) and cell.is_inside_tree() and not cell.has_meta("b4_cell_done"):
				_styling_cell_id = cid
				_collect_foliage_cell_items(cell, bool(crow.get("is_far", false)))
			else:
				_queued_cell_ids.erase(cid)
	if _split_jobs.is_empty() and _node_queue.is_empty():
		_complete_styling_cell()
	if not force_all:
		FrameBudget.end_span(span, "batch4")

func _complete_styling_cell() -> void:
	if _styling_cell_id == 0:
		return
	var cell := instance_from_id(_styling_cell_id) as Node
	_queued_cell_ids.erase(_styling_cell_id)
	_styling_cell_id = 0
	if is_instance_valid(cell) and cell.is_inside_tree() and cell.has_meta("b3_cell_done"):
		cell.set_meta("b4_cell_done", true)
		var disp_c: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp_c != null and disp_c.has_method("on_cell_restyled"):
			var gp_c: Node = cell.get_parent()
			disp_c.call("on_cell_restyled", cell, gp_c != null and gp_c.name == &"DistantWorld")


func _restyle_foliage_cell(cell_node: Node, is_far: bool) -> void:
	_walk_foliage_cell(cell_node, is_far)


func _walk_foliage_cell(node: Node, is_far: bool) -> void:
	if _is_station_protected(node):
		return
	var snapshot: Array = node.get_children().duplicate()
	for ch in snapshot:
		if _is_station_protected(ch):
			continue
		if ch is CollisionShape3D or ch is Area3D or ch is Label3D:
			continue
		if ch.name == "ScenicWindmill130":
			_restyle_windmill_blades(ch)
			continue
		if ch is MultiMeshInstance3D:
			_restyle_cell_foliage_mmi(ch as MultiMeshInstance3D, is_far)
		elif ch is MeshInstance3D:
			_restyle_cell_foliage_mi(ch as MeshInstance3D, is_far)
		_walk_foliage_cell(ch, is_far)


func _restyle_cell_foliage_mi(mi: MeshInstance3D, is_far: bool) -> void:
	if _is_station_protected(mi) or _is_b01_monument_pos(mi.global_position.x, mi.global_position.z):
		return
	if mi.mesh == null or mi.mesh is QuadMesh or mi.has_meta("b4_done"):
		return
	var nlow := mi.name.to_lower()
	if nlow.begins_with("terrain") or nlow.begins_with("pathpaving") or nlow.contains("ribbon") or nlow.contains("water"):
		return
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
			if smat.shader != null and smat.shader.resource_path.get_file() == "voxel_surface.gdshader":
				var sk: int = int(smat.get_shader_parameter("surface_kind"))
				if sk == 9:
					mi.set_surface_override_material(s, _mats["bamboo_stalk"])
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if not is_far and mi.visibility_range_end <= 0.0:
						mi.visibility_range_end = 135.0
					mi.set_meta("b4_done", true)
					_stats["bamboo"] = int(_stats["bamboo"]) + 1
			continue
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			if sm.albedo_texture != null:
				continue
			var col: Color = sm.albedo_color
			var h: float = col.h * 360.0
			if h >= 68.0 and h <= 175.0 and col.s >= 0.15:
				var h_sz := mi.mesh.get_aabb().size.y
				var rep: ShaderMaterial = _mats["fol_moss"] if h_sz <= 0.35 else (_mats["fol_azalea"] if col.v > 0.45 else _mats["fol_spruce"])
				if mi.material_override != null:
					mi.material_override = rep
				else:
					mi.set_surface_override_material(s, rep)
				if is_far or h_sz < 2.8:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if not is_far and mi.visibility_range_end <= 0.0:
					mi.visibility_range_end = 90.0 if h_sz < 1.2 else 145.0
				mi.set_meta("b4_done", true)


func _restyle_cell_foliage_mmi(mmi: MultiMeshInstance3D, is_far: bool) -> void:
	if _is_station_protected(mmi) or mmi.has_meta("b4_done"):
		return
	# If Batch 3 split this BoxMesh MMI into _wall/_roof, check if any 0.22 < mn <= mx <= 1.18
	# green bush or flower cubes fell through Batch 3's `mx > 1.15 or mn <= 0.22` gap.
	if mmi.has_meta("b3_split_done") and not mmi.has_meta("b3_deferred_foliage"):
		if not is_far:
			_rescue_b3_foliage_gap_mmi(mmi)
		return
	var mm: MultiMesh = mmi.multimesh
	if mm == null or mm.mesh == null or mm.instance_count <= 0:
		return
	var mesh: Mesh = mm.mesh
	if mesh is QuadMesh:
		return

	var mat: Material = mmi.material_override
	if mat == null and mesh.get_surface_count() > 0:
		mat = mesh.surface_get_material(0)
	if mat == null:
		return

	# 1. sk=9 bamboo MultiMesh (voxel_surface.gdshader surface_kind == 9)
	if mat is ShaderMaterial:
		var smat := mat as ShaderMaterial
		if smat.shader != null and smat.shader.resource_path.get_file() == "voxel_surface.gdshader":
			var sk: int = int(smat.get_shader_parameter("surface_kind"))
			if sk == 9:
				mmi.material_override = _mats["bamboo_stalk"]
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if mmi.visibility_range_end <= 0.0:
					mmi.visibility_range_end = 300.0 if is_far else 135.0
				mmi.set_meta("b4_done", true)
				_stats["bamboo"] = int(_stats["bamboo"]) + 1
		return

	if not (mat is StandardMaterial3D):
		return
	var sm := mat as StandardMaterial3D
	if sm.albedo_texture != null:
		return

	# 2. Untextured green StandardMaterial3D MMI with use_colors == false
	if not mm.use_colors:
		var col: Color = sm.albedo_color
		var h: float = col.h * 360.0
		if h >= 68.0 and h <= 175.0 and (col.s >= 0.15 or (col.g > col.r and col.g > col.b and col.s >= 0.085)):
			mmi.material_override = _mats["fol_azalea"] if col.v > 0.45 else _mats["fol_spruce"]
			var m_h := mesh.get_aabb().size.y
			if is_far or m_h < 2.8 or mm.instance_count > 48:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mmi.visibility_range_end <= 0.0:
				if is_far:
					mmi.visibility_range_end = 300.0
				else:
					mmi.visibility_range_end = 90.0 if m_h < 1.2 else 140.0
			mmi.set_meta("b4_done", true)
			if is_far:
				_stats["far_foliage_mmi"] = int(_stats["far_foliage_mmi"]) + 1
			else:
				_stats["near_foliage_mmi"] = int(_stats["near_foliage_mmi"]) + 1
			_stats["foliage_inst"] = int(_stats["foliage_inst"]) + mm.instance_count
		return

	# 3. Deferred Foliage MMIs with use_colors == true (SphereMesh, ArrayMesh, CylinderMesh, BoxMesh)
	if not mmi.has_meta("b3_deferred_foliage") and not mmi.is_in_group("B3_DeferredFoliage"):
		return

	_style_or_split_deferred_foliage_mmi(mmi, is_far)


func _rescue_b3_foliage_gap_mmi(orig: MultiMeshInstance3D) -> void:
	if orig.name.contains("lantern_glow") or orig.name.contains("_metal_pole") or orig.name.contains("_stone_plinth") or orig.name.contains("_B4_wm"):
		return
	if orig.material_override is ShaderMaterial:
		var sm_ov := orig.material_override as ShaderMaterial
		var eb: Variant = sm_ov.get_shader_parameter("emission_base")
		if sm_ov.resource_name == "B3_lantern_glow" or (eb != null and float(eb) > 0.05):
			return
	var mm: MultiMesh = orig.multimesh
	if mm == null or mm.mesh == null or not (mm.mesh is BoxMesh) or not mm.use_colors:
		return
	var ic: int = mm.instance_count
	if ic <= 0:
		return
	var buf := SiteClear.get_valid_buffer(mm, _active_split_force)
	if buf.size() == 0 or (buf.size() % ic) != 0:
		return
	var stride: int = buf.size() / ic
	if stride < 16:
		return

	var keep_idxs := PackedInt32Array()
	var fol_buckets: Dictionary = {}
	var job := {
		"kind": "gap",
		"orig": orig,
		"mm": mm,
		"ic": ic,
		"buf": buf,
		"stride": stride,
		"keep_idxs": keep_idxs,
		"fol_buckets": fol_buckets,
		"idx": 0,
		"phase": "classify",
		"keys": [],
		"k_idx": 0,
		"reuse_orig": false,
	}
	if not _active_split_force and ic > SPLIT_ASYNC_THRESHOLD:
		orig.set_meta("b4_done", true)
		_split_jobs.append(job)
		return
	_step_gap_split_job(job, 0, true)


func _step_gap_split_job(job: Dictionary, deadline_usec: int, force_all: bool) -> bool:
	var orig_v: Variant = job.get("orig")
	var mm_v: Variant = job.get("mm")
	if not is_instance_valid(orig_v) or not is_instance_valid(mm_v):
		return true
	var orig := orig_v as MultiMeshInstance3D
	var mm := mm_v as MultiMesh
	if orig == null or mm == null or not orig.is_inside_tree():
		return true
	var ic: int = int(job["ic"])
	var stride: int = int(job["stride"])
	var buf: PackedFloat32Array = job["buf"]
	var keep_idxs: PackedInt32Array = job["keep_idxs"]
	var fol_buckets: Dictionary = job["fol_buckets"]

	if String(job["phase"]) == "classify":
		var i: int = int(job["idx"])
		while i < ic:
			var off: int = i * stride
			var sx: float = sqrt(buf[off + 0] * buf[off + 0] + buf[off + 1] * buf[off + 1] + buf[off + 2] * buf[off + 2])
			var sy: float = sqrt(buf[off + 4] * buf[off + 4] + buf[off + 5] * buf[off + 5] + buf[off + 6] * buf[off + 6])
			var sz: float = sqrt(buf[off + 8] * buf[off + 8] + buf[off + 9] * buf[off + 9] + buf[off + 10] * buf[off + 10])
			var mx: float = maxf(sx, maxf(sy, sz))
			var mn: float = minf(sx, minf(sy, sz))
			var col := Color(buf[off + 12], buf[off + 13], buf[off + 14], buf[off + 15])
			var h: float = col.h * 360.0
			var s: float = col.s
			var v: float = col.v
			var wp: Vector3 = orig.global_transform * Vector3(buf[off + 3], buf[off + 7], buf[off + 11])
			var is_monument: bool = _is_b01_monument_pos(wp.x, wp.z)
			var is_lantern_col: bool = (h >= 26.0 and h <= 65.0 and v >= 0.72)
			var is_gap_bush: bool = not is_monument and not is_lantern_col and (mn > 0.20 and mx <= 1.20 and (mx / maxf(mn, 0.01)) <= 2.8) and (
				(h >= 66.0 and h <= 168.0 and s >= 0.18) or
				((h >= 265.0 or h <= 25.0) and s >= 0.20 and v >= 0.52 and mx <= 0.90)
			)
			if is_gap_bush:
				var bkey: String = _classify_foliage_instance(col, sx, sy, sz, false, false)
				if not fol_buckets.has(bkey):
					fol_buckets[bkey] = []
				(fol_buckets[bkey] as Array).append(i)
			else:
				keep_idxs.append(i)
			i += 1
			if not force_all and (i & 63) == 0 and Time.get_ticks_usec() >= deadline_usec:
				job["idx"] = i
				job["keep_idxs"] = keep_idxs
				return false
		job["idx"] = i
		job["keep_idxs"] = keep_idxs
		if fol_buckets.is_empty():
			return true

		orig.set_meta("b4_done", true)
		var reuse_orig_for_first := keep_idxs.is_empty()
		job["reuse_orig"] = reuse_orig_for_first
		job["keys"] = fol_buckets.keys()
		job["k_idx"] = 0
		job["phase"] = "build" if reuse_orig_for_first else "build_keep"
		if not force_all and (_frame_mmi_rebuilds >= _mmi_rebuild_cap() or Time.get_ticks_usec() >= deadline_usec):
			return false

	if String(job["phase"]) == "build_keep":
		var n_keep: int = keep_idxs.size()
		var keep_buf: PackedFloat32Array = job.get("keep_buf", PackedFloat32Array())
		var start_j: int = int(job.get("keep_j", 0))
		var keep_bounds: AABB = job.get("keep_bounds", AABB())
		if keep_buf.size() != n_keep * stride:
			keep_buf = PackedFloat32Array()
			keep_buf.resize(n_keep * stride)
			start_j = 0
		job.erase("keep_buf")
		job.erase("keep_bounds")
		job.erase("keep_j")
		var keep_mesh_bounds := mm.mesh.get_aabb()
		for j in range(start_j, n_keep):
			if not force_all and (j & 31) == 0 and Time.get_ticks_usec() >= deadline_usec:
				job["keep_buf"] = keep_buf
				job["keep_bounds"] = keep_bounds
				job["keep_j"] = j
				return false
			var src_off: int = keep_idxs[j] * stride
			var dst_off: int = j * stride
			var inst_b := SiteClear.read_buffer_transform(buf, src_off) * keep_mesh_bounds
			keep_bounds = inst_b if j == 0 else keep_bounds.merge(inst_b)
			for f in range(stride):
				keep_buf[dst_off + f] = buf[src_off + f]
		var keep_mm := MultiMesh.new()
		keep_mm.transform_format = MultiMesh.TRANSFORM_3D
		keep_mm.use_colors = mm.use_colors
		keep_mm.use_custom_data = mm.use_custom_data
		keep_mm.mesh = mm.mesh
		keep_mm.instance_count = n_keep
		SiteClear.set_instance_buffer(keep_mm, keep_buf)
		keep_mm.custom_aabb = keep_bounds
		orig.multimesh = keep_mm
		_frame_mmi_rebuilds += 1
		job["phase"] = "build"
		if not force_all and (_frame_mmi_rebuilds >= _mmi_rebuild_cap() or Time.get_ticks_usec() >= deadline_usec):
			return false

	var parent: Node = orig.get_parent()
	var keys: Array = job["keys"]
	var k_idx: int = int(job["k_idx"])
	var reuse_orig: bool = bool(job["reuse_orig"])
	while k_idx < keys.size():
		var bkey: String = String(keys[k_idx])
		var idxs: Array = fol_buckets[bkey]
		var n_inst: int = idxs.size()
		if n_inst > 0:
			var sub_buf: PackedFloat32Array = job.get("build_buffer", PackedFloat32Array())
			var start_j: int = int(job.get("build_j", 0))
			var bounds: AABB = job.get("build_bounds", AABB())
			if sub_buf.size() != n_inst * stride:
				sub_buf = PackedFloat32Array()
				sub_buf.resize(n_inst * stride)
				start_j = 0
			job.erase("build_buffer")
			job.erase("build_bounds")
			job.erase("build_j")
			var sub_mesh_bounds := mm.mesh.get_aabb()
			for j in range(start_j, n_inst):
				if not force_all and (j & 31) == 0 and Time.get_ticks_usec() >= deadline_usec:
					job["k_idx"] = k_idx
					job["build_buffer"] = sub_buf
					job["build_bounds"] = bounds
					job["build_j"] = j
					return false
				var src_off: int = int(idxs[j]) * stride
				var dst_off: int = j * stride
				var inst_b := SiteClear.read_buffer_transform(buf, src_off) * sub_mesh_bounds
				bounds = inst_b if j == 0 else bounds.merge(inst_b)
				for f in range(stride):
					sub_buf[dst_off + f] = buf[src_off + f]
			var sub_mm := MultiMesh.new()
			sub_mm.transform_format = MultiMesh.TRANSFORM_3D
			sub_mm.use_colors = mm.use_colors
			sub_mm.use_custom_data = mm.use_custom_data
			sub_mm.mesh = mm.mesh
			sub_mm.instance_count = n_inst
			SiteClear.set_instance_buffer(sub_mm, sub_buf)
			sub_mm.custom_aabb = bounds

			var target_mmi: MultiMeshInstance3D
			if reuse_orig and k_idx == 0:
				target_mmi = orig
				target_mmi.multimesh = sub_mm
				target_mmi.set_meta("b3_split_done", true)
				target_mmi.set_meta("b4_done", true)
			else:
				target_mmi = MultiMeshInstance3D.new()
				target_mmi.name = "%s_B4Gap_%s" % [orig.name, bkey]
				target_mmi.transform = orig.transform
				target_mmi.visible = orig.visible
				target_mmi.layers = orig.layers
				target_mmi.gi_mode = orig.gi_mode
				target_mmi.visibility_range_begin = orig.visibility_range_begin
				target_mmi.visibility_range_end = orig.visibility_range_end
				target_mmi.multimesh = sub_mm
				target_mmi.set_meta("b3_split_done", true)
				target_mmi.set_meta("b4_done", true)
				if orig.has_meta("ho_mmi_done"):
					target_mmi.set_meta("ho_mmi_done", true)
				parent.add_child(target_mmi)

			target_mmi.material_override = _foliage_bucket_mat(bkey)
			target_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if target_mmi.visibility_range_end <= 0.0:
				target_mmi.visibility_range_end = 85.0 if (bkey == "fol_flower" or bkey == "fol_moss") else 115.0
			_stats["foliage_buckets"] = int(_stats["foliage_buckets"]) + 1
			_stats["foliage_inst"] = int(_stats["foliage_inst"]) + n_inst
			_frame_mmi_rebuilds += 1
		k_idx += 1
		if not force_all and k_idx < keys.size() and (_frame_mmi_rebuilds >= _mmi_rebuild_cap() or Time.get_ticks_usec() >= deadline_usec):
			job["k_idx"] = k_idx
			return false
	return true


func _classify_foliage_instance(col: Color, sx: float, sy: float, sz: float, is_cylinder: bool, is_sphere: bool) -> String:
	var h: float = col.h * 360.0
	var s: float = col.s
	var v: float = col.v
	var xz_max: float = maxf(sx, sz)
	var mx: float = maxf(sx, maxf(sy, sz))

	# 1. Tree Trunks / Bark (tall vertical brown cylinders or boxes)
	if not is_sphere and sy > xz_max * 1.22 and h >= 8.0 and h <= 48.0 and s >= 0.16 and v < 0.72:
		if v < 0.36:
			return "bark_spruce"
		return "bark_oak"

	# 2. Pink Cherry Blossoms / Peach / Floral Crowns
	if (h >= 285.0 or h <= 25.0) and s >= 0.07 and v >= 0.52:
		if not is_sphere and mx <= 0.75 and sy <= 0.30:
			return "fol_flower"
		return "fol_cherry"

	# 3. Small Ground Flowers / Planter Blooms
	if mx <= 0.92 and sy <= 0.85 and (h < 70.0 or h > 168.0) and s >= 0.16:
		return "fol_flower"

	# 4. Dark Pine / Spruce Conifer Crowns
	if is_cylinder and h >= 70.0 and h <= 188.0:
		return "fol_spruce"
	if h >= 118.0 and h <= 190.0 and v < 0.48:
		return "fol_spruce"

	# 5. Golden / Autumn Birch Canopies
	if h >= 26.0 and h < 72.0 and s >= 0.18 and v >= 0.48:
		return "fol_birch"

	# 6. Medium Azalea Shrubs / Bushes
	if not is_sphere and mx <= 1.85 and h >= 72.0 and h <= 148.0:
		return "fol_azalea"

	return "fol_oak"


func _foliage_bucket_mat(bkey: String) -> ShaderMaterial:
	if _mats.has(bkey):
		return _mats[bkey]
	return _mats["fol_oak"]


func _apply_foliage_perf_budget(target_mmi: MultiMeshInstance3D, bkey: String, max_sy: float, n_inst: int, is_sph: bool, orig_cast: GeometryInstance3D.ShadowCastingSetting) -> void:
	var allow_shadow := is_sph and max_sy >= 3.2 and n_inst <= 24 and (bkey == "fol_oak" or bkey == "fol_spruce" or bkey == "fol_birch" or bkey == "fol_cherry")
	if allow_shadow:
		target_mmi.cast_shadow = orig_cast
	else:
		target_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if target_mmi.visibility_range_end <= 0.0:
		if bkey == "fol_flower" or bkey == "fol_moss" or max_sy < 0.9:
			target_mmi.visibility_range_end = 60.0
		elif bkey == "fol_azalea" or max_sy < 1.8:
			target_mmi.visibility_range_end = 85.0
		elif bkey.begins_with("bark_"):
			target_mmi.visibility_range_end = 110.0
		else:
			target_mmi.visibility_range_end = 140.0


func _style_or_split_deferred_foliage_mmi(orig: MultiMeshInstance3D, is_far: bool) -> void:
	orig.set_meta("b4_done", true)
	if orig.is_in_group("B3_DeferredFoliage"):
		orig.remove_from_group("B3_DeferredFoliage")
	var mm: MultiMesh = orig.multimesh
	var ic: int = mm.instance_count
	if ic <= 0:
		return
	var mesh: Mesh = mm.mesh
	var is_cyl: bool = mesh is CylinderMesh
	var is_sph: bool = (mesh is SphereMesh) or (mesh is ArrayMesh)

	# Ultra-compact Far_* path: zero extra draw calls, SHADOW_CASTING_SETTING_OFF
	if is_far:
		orig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if orig.visibility_range_end <= 0.0:
			orig.visibility_range_end = 300.0
		var data := SiteClear.get_valid_buffer(mm, _active_split_force)
		var best_key := "fol_oak"
		if not data.is_empty():
			var counts: Dictionary = {}
			var step: int = maxi(1, ic / 24)
			var best_cnt := -1
			var idx := 0
			while idx < ic:
				var c: Color = SiteClear.get_instance_col(mm, data, idx)
				var xf: Transform3D = SiteClear.get_instance_xf(mm, data, idx)
				var k: String = _classify_foliage_instance(c, xf.basis.x.length(), xf.basis.y.length(), xf.basis.z.length(), is_cyl, is_sph)
				var nv: int = int(counts.get(k, 0)) + 1
				counts[k] = nv
				if nv > best_cnt:
					best_cnt = nv
					best_key = k
				idx += step
		orig.material_override = _foliage_bucket_mat(best_key)
		_stats["far_foliage_mmi"] = int(_stats["far_foliage_mmi"]) + 1
		_stats["foliage_buckets"] = int(_stats["foliage_buckets"]) + 1
		_stats["foliage_inst"] = int(_stats["foliage_inst"]) + ic
		return

	# Near Cell_* path: defer buffer load cleanly inside _step_deferred_split_job (zero live GPU readback)
	var job := {
		"kind": "deferred",
		"orig": orig,
		"mm": mm,
		"ic": ic,
		"is_cyl": is_cyl,
		"is_sph": is_sph,
		"orig_aabb": AABB(),
		"buf": PackedFloat32Array(),
		"buf_loaded": false,
		"stride": 0,
		"buckets": {},
		"max_sy": {},
		"idx": 0,
		"phase": "classify",
		"keys": [],
		"k_idx": 0,
	}
	if not _active_split_force and ic > SPLIT_ASYNC_THRESHOLD:
		_split_jobs.append(job)
		return
	_step_deferred_split_job(job, 0, true)


func _step_deferred_split_job(job: Dictionary, deadline_usec: int, force_all: bool) -> bool:
	var orig_v: Variant = job.get("orig")
	var mm_v: Variant = job.get("mm")
	if not is_instance_valid(orig_v) or not is_instance_valid(mm_v):
		return true
	var orig := orig_v as MultiMeshInstance3D
	var mm := mm_v as MultiMesh
	if orig == null or mm == null or not orig.is_inside_tree():
		return true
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
			# No CPU buffer available during live gameplay: apply default foliage material without GPU readback stall
			orig.material_override = _foliage_bucket_mat("fol_oak")
			_apply_foliage_perf_budget(orig, "fol_oak", 2.0, loaded_ic, bool(job["is_sph"]), orig.cast_shadow)
			_stats["near_foliage_mmi"] = int(_stats["near_foliage_mmi"]) + 1
			_stats["foliage_buckets"] = int(_stats["foliage_buckets"]) + 1
			_stats["foliage_inst"] = int(_stats["foliage_inst"]) + loaded_ic
			return true
		if not force_all and Time.get_ticks_usec() >= deadline_usec:
			return false
	var ic: int = int(job["ic"])
	var is_cyl: bool = bool(job["is_cyl"])
	var is_sph: bool = bool(job["is_sph"])
	var buf: PackedFloat32Array = job["buf"]
	var stride: int = int(job["stride"])
	var buckets: Dictionary = job["buckets"]
	var max_sy_per_bucket: Dictionary = job["max_sy"]

	if String(job["phase"]) == "classify":
		var i: int = int(job["idx"])
		while i < ic:
			if stride >= 16:
				var off: int = i * stride
				var bx_x: float = buf[off + 0]
				var by_x: float = buf[off + 1]
				var bz_x: float = buf[off + 2]
				var bx_y: float = buf[off + 4]
				var by_y: float = buf[off + 5]
				var bz_y: float = buf[off + 6]
				var bx_z: float = buf[off + 8]
				var by_z: float = buf[off + 9]
				var bz_z: float = buf[off + 10]
				var sx: float = sqrt(bx_x * bx_x + bx_y * bx_y + bx_z * bx_z)
				var sy: float = sqrt(by_x * by_x + by_y * by_y + by_z * by_z)
				var sz: float = sqrt(bz_x * bz_x + bz_y * bz_y + bz_z * bz_z)
				if sx >= 0.001 and sy >= 0.001 and sz >= 0.001:
					var col := Color(buf[off + 12], buf[off + 13], buf[off + 14], buf[off + 15])
					var bkey: String = _classify_foliage_instance(col, sx, sy, sz, is_cyl, is_sph)
					if not buckets.has(bkey):
						buckets[bkey] = []
						max_sy_per_bucket[bkey] = 0.0
					(buckets[bkey] as Array).append(i)
					if sy > float(max_sy_per_bucket[bkey]):
						max_sy_per_bucket[bkey] = sy
			else:
				var xf: Transform3D = mm.get_instance_transform(i)
				var sx: float = xf.basis.x.length()
				var sy: float = xf.basis.y.length()
				var sz: float = xf.basis.z.length()
				if sx >= 0.001 and sy >= 0.001 and sz >= 0.001:
					var col: Color = mm.get_instance_color(i)
					var bkey: String = _classify_foliage_instance(col, sx, sy, sz, is_cyl, is_sph)
					if not buckets.has(bkey):
						buckets[bkey] = []
						max_sy_per_bucket[bkey] = 0.0
					(buckets[bkey] as Array).append(i)
					if sy > float(max_sy_per_bucket[bkey]):
						max_sy_per_bucket[bkey] = sy
			i += 1
			if not force_all and (i & 63) == 0 and Time.get_ticks_usec() >= deadline_usec:
				job["idx"] = i
				return false
		job["idx"] = i

		if buckets.is_empty():
			return true

		if buckets.size() == 1:
			var only_key: String = buckets.keys()[0]
			orig.material_override = _foliage_bucket_mat(only_key)
			var m_sy: float = float(max_sy_per_bucket.get(only_key, 1.0))
			_apply_foliage_perf_budget(orig, only_key, m_sy, ic, is_sph, orig.cast_shadow)
			_stats["near_foliage_mmi"] = int(_stats["near_foliage_mmi"]) + 1
			_stats["foliage_buckets"] = int(_stats["foliage_buckets"]) + 1
			_stats["foliage_inst"] = int(_stats["foliage_inst"]) + ic
			return true

		job["phase"] = "build"
		job["keys"] = buckets.keys()
		job["k_idx"] = 0
		if not force_all and (_frame_mmi_rebuilds >= _mmi_rebuild_cap() or Time.get_ticks_usec() >= deadline_usec):
			return false

	var parent: Node = orig.get_parent()
	var keys: Array = job["keys"]
	var k_idx: int = int(job["k_idx"])
	while k_idx < keys.size():
		var bkey: String = String(keys[k_idx])
		var idxs: Array = buckets[bkey]
		var n_inst: int = idxs.size()
		if n_inst > 0:
			var sub_mm: MultiMesh
			if stride >= 16:
				var sub_buf: PackedFloat32Array = job.get("build_buffer", PackedFloat32Array())
				var start_j: int = int(job.get("build_j", 0))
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
					var src_off: int = int(idxs[j]) * stride
					var dst_off: int = j * stride
					var inst_b := SiteClear.read_buffer_transform(buf, src_off) * mesh_bounds
					bounds = inst_b if j == 0 else bounds.merge(inst_b)
					for f in range(stride):
						sub_buf[dst_off + f] = buf[src_off + f]
				sub_mm = MultiMesh.new()
				sub_mm.transform_format = MultiMesh.TRANSFORM_3D
				sub_mm.use_colors = mm.use_colors
				sub_mm.use_custom_data = mm.use_custom_data
				sub_mm.mesh = mm.mesh
				sub_mm.instance_count = n_inst
				SiteClear.set_instance_buffer(sub_mm, sub_buf)
				sub_mm.custom_aabb = bounds
			else:
				sub_mm = MultiMesh.new()
				sub_mm.transform_format = MultiMesh.TRANSFORM_3D
				sub_mm.use_colors = mm.use_colors
				sub_mm.use_custom_data = mm.use_custom_data
				sub_mm.mesh = mm.mesh
				sub_mm.instance_count = n_inst
				for j in range(n_inst):
					var src_i: int = int(idxs[j])
					sub_mm.set_instance_transform(j, mm.get_instance_transform(src_i))
					sub_mm.set_instance_color(j, mm.get_instance_color(src_i))
					if mm.use_custom_data:
						sub_mm.set_instance_custom_data(j, mm.get_instance_custom_data(src_i))
				sub_mm.custom_aabb = job["orig_aabb"]

			var target_mmi: MultiMeshInstance3D
			if k_idx == 0:
				target_mmi = orig
				target_mmi.multimesh = sub_mm
				target_mmi.set_meta("b3_split_done", true)
				target_mmi.set_meta("b4_done", true)
			else:
				target_mmi = MultiMeshInstance3D.new()
				target_mmi.name = "%s_B4_%s" % [orig.name, bkey]
				target_mmi.transform = orig.transform
				target_mmi.visible = orig.visible
				target_mmi.layers = orig.layers
				target_mmi.gi_mode = orig.gi_mode
				target_mmi.visibility_range_begin = orig.visibility_range_begin
				target_mmi.visibility_range_end = orig.visibility_range_end
				target_mmi.multimesh = sub_mm
				target_mmi.set_meta("b3_split_done", true)
				target_mmi.set_meta("b4_done", true)
				if orig.has_meta("ho_mmi_done"):
					target_mmi.set_meta("ho_mmi_done", true)
				parent.add_child(target_mmi)

			target_mmi.material_override = _foliage_bucket_mat(bkey)
			var b_sy: float = float(max_sy_per_bucket.get(bkey, 1.0))
			_apply_foliage_perf_budget(target_mmi, bkey, b_sy, n_inst, is_sph, orig.cast_shadow)
			_stats["foliage_buckets"] = int(_stats["foliage_buckets"]) + 1
			_stats["foliage_inst"] = int(_stats["foliage_inst"]) + n_inst
			_frame_mmi_rebuilds += 1
		k_idx += 1
		if not force_all and k_idx < keys.size() and (_frame_mmi_rebuilds >= _mmi_rebuild_cap() or Time.get_ticks_usec() >= deadline_usec):
			job["k_idx"] = k_idx
			return false

	_stats["near_foliage_mmi"] = int(_stats["near_foliage_mmi"]) + 1
	return true


func _restyle_sky_expansion_foliage() -> void:
	var sky_exp: Node = _main.find_child("SkyExpansion", true, false)
	if sky_exp == null:
		return
	for ch in sky_exp.get_children():
		if ch is MultiMeshInstance3D:
			var mmi := ch as MultiMeshInstance3D
			if mmi.has_meta("b4_sky_done"):
				continue
			if ch.name == "FallingBlossomPetals":
				mmi.material_override = _mats["sky_petals"]
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if mmi.visibility_range_end <= 0.0:
					mmi.visibility_range_end = 150.0
				mmi.set_meta("b4_sky_done", true)
				_stats["sky_foliage"] = int(_stats["sky_foliage"]) + 1
				continue
			var mat: Material = mmi.material_override
			if mat == null and mmi.multimesh != null and mmi.multimesh.mesh != null and mmi.multimesh.mesh.get_surface_count() > 0:
				mat = mmi.multimesh.mesh.surface_get_material(0)
			if mat is StandardMaterial3D:
				var col := (mat as StandardMaterial3D).albedo_color
				var hex := col.to_html(false).to_lower()
				if hex == "d59fab" or (col.r > col.g + 0.12 and col.b > 0.45):
					mmi.material_override = _mats["sky_crown_cherry"]
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if mmi.visibility_range_end <= 0.0:
						mmi.visibility_range_end = 360.0
					mmi.set_meta("b4_sky_done", true)
					_stats["sky_foliage"] = int(_stats["sky_foliage"]) + 1
				elif hex == "3f6e56" or (col.g > col.r + 0.06 and col.g > col.b):
					mmi.material_override = _mats["sky_crown_spruce"]
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if mmi.visibility_range_end <= 0.0:
						mmi.visibility_range_end = 360.0
					mmi.set_meta("b4_sky_done", true)
					_stats["sky_foliage"] = int(_stats["sky_foliage"]) + 1


func _restyle_s2_foliage() -> void:
	var s2: Node = _main.find_child("IslandRebuildPreview", true, false)
	if s2 == null:
		return
	_walk_s2_foliage(s2)


func _walk_s2_foliage(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and not (mi.mesh is QuadMesh) and not mi.has_meta("b4_s2_done"):
			var nm := String(mi.name)
			var sc: int = mi.mesh.get_surface_count()
			for s in range(sc):
				var mat: Material = mi.get_surface_override_material(s)
				if mat == null and mi.material_override != null:
					mat = mi.material_override
				if mat == null:
					mat = mi.mesh.surface_get_material(s)
				var rname := ""
				if mat is StandardMaterial3D:
					rname = (mat as StandardMaterial3D).resource_name
				var rep: ShaderMaterial = null
				var make_vis := false
				if rname == "S2_moss" or nm == "S2_moss":
					rep = _mats["s2_moss"]
					make_vis = true
				elif rname == "S2_pine" or nm == "S2_pine" or nm == "S2_pine_light":
					rep = _mats["s2_pine"]
				elif rname == "S2_soil" or nm == "S2_soil":
					rep = _mats["s2_soil"]
					make_vis = true
				elif rname == "S2_flower" or nm == "S2_flower":
					rep = _mats["s2_flower"]
					make_vis = true
				if rep != null:
					if make_vis:
						mi.visible = true
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.material_override = rep
					mi.set_meta("b4_s2_done", true)
					_stats["s2_foliage"] = int(_stats["s2_foliage"]) + 1
					break
	for ch in n.get_children():
		_walk_s2_foliage(ch)


func _restyle_wheel_foliage() -> void:
	var wheel: Node = layer.get("wheel") as Node if layer != null else null
	if wheel == null:
		wheel = _main.find_child("ShanhaiStarWheel", true, false)
	if wheel == null:
		return
	var pm: Node = wheel.find_child("PlazaPlantingMesh", true, false)
	if pm is MeshInstance3D:
		var mi := pm as MeshInstance3D
		if not mi.has_meta("b4_done"):
			mi.material_override = _mats["fol_azalea_flower"]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.visibility_range_end <= 0.0:
				mi.visibility_range_end = 110.0
			mi.set_meta("b4_done", true)
			_stats["wheel_meshes"] = int(_stats["wheel_meshes"]) + 1


# ------------------------------------------------------------------------------
# 2. Player Figure (12 native BoxMesh parts + 6 S2 clothing/hair detail BoxMeshes)
# ------------------------------------------------------------------------------

func _restyle_player_figure() -> void:
	if layer == null or layer.player == null:
		return
	var fig: Node3D = layer.player.get("figure") as Node3D
	if fig == null:
		return
	var kids: Array[MeshInstance3D] = []
	for c in fig.get_children():
		if c is MeshInstance3D:
			kids.append(c as MeshInstance3D)
	if kids.size() < 12:
		return

	# Native 12 BoxMesh order: 0=torso, 1=head, 2=hair, 3=eye_l, 4=eye_r, 5=thigh_l, 6=thigh_r, 7=shin_l, 8=shin_r, 9=arm_l, 10=arm_r, 11=pack
	var role_map: Array[String] = [
		"pl_jacket", "pl_skin", "pl_hair", "pl_eye", "pl_eye",
		"pl_pants", "pl_pants", "pl_pants", "pl_pants",
		"pl_jacket", "pl_jacket", "pl_pack"
	]
	var count := 0
	for i in range(kids.size()):
		var mi: MeshInstance3D = kids[i]
		if i < role_map.size():
			mi.material_override = _mats[role_map[i]]
		else:
			var dcol := _get_mi_std_color(mi, Color(0.92, 0.88, 0.81))
			if dcol.v > 0.80:
				mi.material_override = _mats["pl_collar"]
			elif dcol.v < 0.35:
				mi.material_override = _mats["pl_hair"]
			else:
				mi.material_override = _mats["pl_trim"]
		count += 1
		# Style any attached S2 clothing/hair detail child BoxMeshes (e.g. collar, hem, tie, bangs, strap)
		for sub in mi.get_children():
			if sub is MeshInstance3D:
				var smi := sub as MeshInstance3D
				if i == 2:
					smi.material_override = _mats["pl_hair"]
				elif i == 11:
					smi.material_override = _mats["pl_strap"]
				else:
					var scol := _get_mi_std_color(smi, Color(0.92, 0.88, 0.81))
					if scol.v > 0.80:
						smi.material_override = _mats["pl_collar"]
					else:
						smi.material_override = _mats["pl_trim"]
				count += 1

	_player_styled = true
	_stats["player_parts"] = count


func _get_mi_std_color(mi: MeshInstance3D, fallback: Color) -> Color:
	if mi.material_override is StandardMaterial3D:
		return (mi.material_override as StandardMaterial3D).albedo_color
	if mi.mesh != null and mi.mesh.get_surface_count() > 0:
		var m: Material = mi.mesh.surface_get_material(0)
		if m is StandardMaterial3D:
			return (m as StandardMaterial3D).albedo_color
	return fallback


# ------------------------------------------------------------------------------
# 3. Animals (38 child Node3Ds + 8 farm animals + gull_batch_0..4 & butterfly_batch_0..2)
# ------------------------------------------------------------------------------

func _restyle_animals() -> void:
	if _main == null:
		return
	if not _animal_roots_cached:
		_animal_roots_cached = true
		for n in _main.find_children("*", "Node3D", true, false):
			var scr: Script = n.get_script() as Script
			if scr == null:
				continue
			var sp: String = scr.resource_path
			if sp.ends_with("bay_animals.gd") or sp.ends_with("bay_village.gd"):
				_animal_roots.append(weakref(n))
	for wr in _animal_roots:
		var n: Node = wr.get_ref() as Node if wr != null else null
		if n == null or not is_instance_valid(n):
			continue
		var scr: Script = n.get_script() as Script
		if scr == null:
			continue
		var sp: String = scr.resource_path
		if sp.ends_with("bay_animals.gd"):
			for ch in n.get_children():
				if ch is MultiMeshInstance3D:
					_walk_animals(ch, true)
				elif ch is Node3D:
					_walk_animals(ch, ch.get_child_count() < 10)
		elif sp.ends_with("bay_village.gd"):
			for ch in n.get_children():
				if ch is MultiMeshInstance3D and ch.name == "LivingCropField":
					var mmi := ch as MultiMeshInstance3D
					if not mmi.has_meta("b4_done"):
						mmi.material_override = _mats["fol_azalea"]
						mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						mmi.set_meta("b4_done", true)
						_stats["near_foliage_mmi"] = int(_stats["near_foliage_mmi"]) + 1
				elif ch is Node3D and ch.get_child_count() >= 6:
					_walk_animals(ch)


func _walk_animals(n: Node, keep_std: bool = false) -> void:
	if n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh != null and mmi.multimesh.use_colors and not mmi.has_meta("b4_an_done"):
			# Keep StandardMaterial3D on bay_animals batches (bay_animals.gd reads/writes .albedo_color per frame)
			var sm_batch: StandardMaterial3D
			if mmi.material_override is StandardMaterial3D:
				sm_batch = (mmi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				sm_batch = StandardMaterial3D.new()
				sm_batch.vertex_color_use_as_albedo = true
			sm_batch.albedo_texture = MCTex.tex("block/white_wool.png", false)
			sm_batch.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sm_batch.uv1_scale = Vector3(2.0, 2.0, 2.0)
			sm_batch.roughness = 0.86
			mmi.material_override = sm_batch
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.set_meta("b4_an_done", true)
			_stats["animal_batches"] = int(_stats["animal_batches"]) + 1
	elif n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and not mi.has_meta("b4_an_done"):
			if keep_std:
				var src_mat: Material = mi.material_override
				if src_mat == null and mi.mesh.get_surface_count() > 0:
					src_mat = mi.mesh.surface_get_material(0)
				if src_mat is StandardMaterial3D:
					var sm_k := (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					sm_k.albedo_texture = MCTex.tex("block/white_wool.png", false)
					sm_k.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
					sm_k.uv1_scale = Vector3(2.0, 2.0, 2.0)
					mi.material_override = sm_k
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if mi.visibility_range_end <= 0.0:
						mi.visibility_range_end = 85.0
					mi.set_meta("b4_an_done", true)
					_stats["animal_meshes"] = int(_stats["animal_meshes"]) + 1
					for ch in n.get_children():
						_walk_animals(ch, keep_std)
					return
			var col := _get_mi_std_color(mi, Color(0.90, 0.88, 0.84))
			var h: float = col.h * 360.0
			var s: float = col.s
			var v: float = col.v
			if v < 0.34:
				mi.material_override = _mats["an_eye"]
			elif (h >= 320.0 or h <= 24.0) and s >= 0.10 and v >= 0.65:
				mi.material_override = _mats["an_pink_ear"]
			else:
				mi.material_override = _get_animal_coat_mat(col)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.visibility_range_end <= 0.0:
				mi.visibility_range_end = 85.0
			mi.set_meta("b4_an_done", true)
			_stats["animal_meshes"] = int(_stats["animal_meshes"]) + 1
	for ch in n.get_children():
		_walk_animals(ch, keep_std)


func _get_animal_coat_mat(col: Color) -> ShaderMaterial:
	var hx: String = col.to_html(false).to_lower()
	var key := "an_col_" + hx
	if _mats.has(key):
		return _mats[key]
	var tint := Color(minf(col.r * 1.06, 1.0), minf(col.g * 1.05, 1.0), minf(col.b * 1.03, 1.0))
	var mat: ShaderMaterial = MCTex.get_cached_arch_mat("B4_" + key, {
		"tex": "block/white_wool.png", "tint": tint,
		"scale": 3.5, "rough": 0.88, "space_mode": 1.0, "damp_mode": 0.0, "no_mip": true,
	})
	_mats[key] = mat
	return mat


# ------------------------------------------------------------------------------
# 4. Vehicles (BayVehicles: 14 bicycles & cargo tricycles, 329 MeshInstance3Ds)
# ------------------------------------------------------------------------------

func _restyle_vehicles() -> void:
	if _main == null:
		return
	for n in _main.find_children("*", "Node3D", true, false):
		var scr: Script = n.get_script() as Script
		if scr != null and scr.resource_path.ends_with("bay_vehicles.gd"):
			_walk_vehicles(n)


func _walk_vehicles(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and not mi.has_meta("b4_veh_done"):
			_style_vehicle_mi(mi)
	for ch in n.get_children():
		_walk_vehicles(ch)


func _style_vehicle_mi(mi: MeshInstance3D) -> void:
	var mat: Material = mi.material_override
	if mat == null and mi.mesh.get_surface_count() > 0:
		mat = mi.mesh.surface_get_material(0)
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		var col: Color = sm.albedo_color
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.visibility_range_end <= 0.0:
			mi.visibility_range_end = 85.0
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or col.a < 0.95:
			mi.material_override = _mats["veh_glass"]
			mi.set_meta("b4_veh_done", true)
			_stats["vehicle_meshes"] = int(_stats["vehicle_meshes"]) + 1
			return
		if sm.emission_enabled and sm.emission_energy_multiplier > 0.05:
			mi.material_override = _mats["veh_lamp"]
			mi.set_meta("b4_veh_done", true)
			_stats["vehicle_meshes"] = int(_stats["vehicle_meshes"]) + 1
			return
		var h: float = col.h * 360.0
		var s: float = col.s
		var v: float = col.v
		if v < 0.34:
			mi.material_override = _mats["veh_tire"]
		elif s < 0.16 and v >= 0.34 and v < 0.78:
			mi.material_override = _mats["veh_metal"]
		elif h >= 16.0 and h <= 46.0 and s >= 0.22 and v < 0.76:
			mi.material_override = _mats["veh_wood"]
		elif h >= 145.0 and h <= 220.0 and s >= 0.16:
			mi.material_override = _mats["veh_body_teal"]
		elif (h >= 340.0 or h <= 22.0) and s >= 0.25:
			mi.material_override = _mats["veh_body_red"]
		elif v >= 0.82:
			mi.material_override = _mats["veh_canopy"]
		else:
			mi.material_override = _mats["veh_body_cream"]
		mi.set_meta("b4_veh_done", true)
		_stats["vehicle_meshes"] = int(_stats["vehicle_meshes"]) + 1


# ------------------------------------------------------------------------------
# 5. Boats (ShallowBoatAdapter + moored/free/public models + 43 dock/toy/origami children)
# ------------------------------------------------------------------------------

func _restyle_boats() -> void:
	var roots: Array[Node] = []
	if layer != null and layer.player != null:
		var boat: Node = layer.player.get("boat_controller") as Node
		if boat != null and is_instance_valid(boat):
			roots.append(boat)
			var active_model: Node = boat.get("model") as Node
			if active_model != null and is_instance_valid(active_model):
				roots.append(active_model)
			var moored: Variant = boat.get("moored")
			if moored is Array:
				for m in (moored as Array):
					if m is Node and is_instance_valid(m):
						roots.append(m as Node)
			var free_m: Variant = boat.get("free_models")
			if free_m is Array:
				for m in (free_m as Array):
					if m is Node and is_instance_valid(m):
						roots.append(m as Node)
			var pub_m: Variant = boat.get("public_models")
			if pub_m is Dictionary:
				for m in (pub_m as Dictionary).values():
					if m is Node and is_instance_valid(m):
						roots.append(m as Node)
	if _main != null:
		for n in _main.find_children("*", "Node3D", true, false):
			var scr: Script = n.get_script() as Script
			if scr != null and scr.resource_path.ends_with("shallow_boat_adapter.gd"):
				if not roots.has(n):
					roots.append(n)

	for r in roots:
		_walk_boat_node(r)


func _walk_boat_node(n: Node) -> void:
	if n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh != null and not mmi.has_meta("b4_boat_done"):
			mmi.material_override = _mats["boat_hull_mmi"]
			mmi.set_meta("b4_boat_done", true)
			_stats["boat_meshes"] = int(_stats["boat_meshes"]) + 1
	elif n is MeshInstance3D:
		_style_boat_mi(n as MeshInstance3D)
	for ch in n.get_children():
		_walk_boat_node(ch)


func _style_boat_mi(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null or mi.has_meta("b4_boat_done"):
		return
	var mat: Material = mi.material_override
	if mat == null and mi.mesh.get_surface_count() > 0:
		mat = mi.mesh.surface_get_material(0)
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		var col: Color = sm.albedo_color
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or col.a < 0.95:
			mi.material_override = _mats["veh_glass"]
		elif sm.emission_enabled and sm.emission_energy_multiplier > 0.05:
			mi.material_override = _mats["veh_lamp"]
		elif col.v >= 0.80 and col.s < 0.20:
			var sz := mi.mesh.get_aabb().size
			if maxf(sz.x, maxf(sz.y, sz.z)) <= 0.65:
				mi.material_override = _mats["boat_paper"]
			else:
				mi.material_override = _mats["boat_sail"]
		elif col.v < 0.38:
			mi.material_override = _mats["boat_trim"]
		elif col.v < 0.56:
			mi.material_override = _mats["boat_hull"]
		else:
			mi.material_override = _mats["boat_deck"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.visibility_range_end <= 0.0:
			mi.visibility_range_end = 120.0
		mi.set_meta("b4_boat_done", true)
		_stats["boat_meshes"] = int(_stats["boat_meshes"]) + 1


# ------------------------------------------------------------------------------
# 6. Gondola (PairedForestGondola110) & Windmill (ScenicWindmill130 4 blades)
# ------------------------------------------------------------------------------

func _restyle_gondola() -> void:
	var gond: Node = _main.find_child("PairedForestGondola110", true, false)
	if gond == null:
		return
	_walk_gondola(gond)


func _walk_gondola(n: Node) -> void:
	if n is MeshInstance3D:
		_style_gondola_mi(n as MeshInstance3D)
	for ch in n.get_children():
		_walk_gondola(ch)


func _style_gondola_mi(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null or mi.has_meta("b4_gondola_done"):
		return
	var mat: Material = mi.material_override
	if mat == null and mi.mesh.get_surface_count() > 0:
		mat = mi.mesh.surface_get_material(0)
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		var col: Color = sm.albedo_color
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or col.a < 0.95:
			mi.material_override = _mats["gondola_glass"]
		elif sm.emission_enabled and sm.emission_energy_multiplier > 0.05:
			mi.material_override = _mats["veh_lamp"]
		else:
			var h: float = col.h * 360.0
			if h >= 135.0 and h <= 210.0 and col.s >= 0.14:
				mi.material_override = _mats["gondola_roof"]
			elif h >= 14.0 and h <= 46.0 and col.s >= 0.20:
				mi.material_override = _mats["gondola_wood"]
			else:
				mi.material_override = _mats["gondola_post"]
		mi.set_meta("b4_gondola_done", true)
		_stats["gondola_meshes"] = int(_stats["gondola_meshes"]) + 1


func _restyle_windmill_blades(wm_node: Node) -> void:
	for ch in wm_node.get_children():
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if mi.mesh == null or mi.has_meta("b4_blade_done"):
				continue
			var aabb := mi.mesh.get_aabb().size
			var mx := maxf(aabb.x, maxf(aabb.y, aabb.z))
			var mn := minf(aabb.x, minf(aabb.y, aabb.z))
			if mi.global_position.y >= 11.5 and mx >= 2.5 and mn <= 0.65:
				mi.material_override = _mats["windmill_blade"]
				mi.set_meta("b4_blade_done", true)
				_stats["windmill_blades"] = int(_stats["windmill_blades"]) + 1
	_restyle_windmill_structure(wm_node)


func _restyle_windmill_structure(wm_node: Node) -> void:
	if not (wm_node is Node3D):
		return
	var parent: Node = wm_node.get_parent()
	if parent == null:
		return
	var wm_pos: Vector3 = (wm_node as Node3D).global_position
	var snapshot: Array = parent.get_children().duplicate()
	for ch in snapshot:
		if not (ch is MultiMeshInstance3D):
			continue
		var orig := ch as MultiMeshInstance3D
		if orig.has_meta("b4_wm_done") or orig.name.contains("_B4_wm"):
			continue
		var mm: MultiMesh = orig.multimesh
		if mm == null or mm.mesh == null or not (mm.mesh is BoxMesh) or not mm.use_colors:
			continue
		var ic: int = mm.instance_count
		if ic <= 0:
			continue
		var buf := SiteClear.get_valid_buffer(mm, false)
		if buf.size() == 0 or (buf.size() % ic) != 0:
			continue
		var stride: int = buf.size() / ic
		if stride < 16:
			continue
		var gt: Transform3D = orig.global_transform
		var keep_idxs := PackedInt32Array()
		var nac_idxs := PackedInt32Array()
		var leg_idxs := PackedInt32Array()
		for i in range(ic):
			var off: int = i * stride
			var wp: Vector3 = gt * Vector3(buf[off + 3], buf[off + 7], buf[off + 11])
			var d_xz: float = Vector2(wp.x - wm_pos.x, wp.z - wm_pos.z).length()
			if d_xz > 6.5:
				keep_idxs.append(i)
				continue
			var sx: float = sqrt(buf[off + 0] * buf[off + 0] + buf[off + 1] * buf[off + 1] + buf[off + 2] * buf[off + 2])
			var sy: float = sqrt(buf[off + 4] * buf[off + 4] + buf[off + 5] * buf[off + 5] + buf[off + 6] * buf[off + 6])
			var sz: float = sqrt(buf[off + 8] * buf[off + 8] + buf[off + 9] * buf[off + 9] + buf[off + 10] * buf[off + 10])
			var mx: float = maxf(sx, maxf(sy, sz))
			if wp.y >= 11.0 and mx >= 2.0 and mx <= 5.0 and sy >= 1.5:
				nac_idxs.append(i)
			elif sy >= 8.0 and wp.y >= 2.0 and wp.y <= 12.0:
				leg_idxs.append(i)
			else:
				keep_idxs.append(i)
		if nac_idxs.is_empty() and leg_idxs.is_empty():
			continue
		orig.set_meta("b4_wm_done", true)
		var orig_aabb: AABB = mm.get_aabb()
		if not keep_idxs.is_empty():
			orig.multimesh = _slice_mm_buffer(mm, buf, stride, keep_idxs, orig_aabb)
		if not nac_idxs.is_empty():
			var nac_mmi := _spawn_wm_sub_mmi(orig, parent, "wm_nacelle", _slice_mm_buffer(mm, buf, stride, nac_idxs, orig_aabb), _mats["windmill_nacelle"])
			if keep_idxs.is_empty() and leg_idxs.is_empty():
				nac_mmi.set_meta("b4_wm_done", true)
			_stats["windmill_struct"] = int(_stats["windmill_struct"]) + nac_idxs.size()
		if not leg_idxs.is_empty():
			_spawn_wm_sub_mmi(orig, parent, "wm_legs", _slice_mm_buffer(mm, buf, stride, leg_idxs, orig_aabb), _mats["windmill_legs"])
			_stats["windmill_struct"] = int(_stats["windmill_struct"]) + leg_idxs.size()
		if keep_idxs.is_empty():
			orig.visible = false


func _slice_mm_buffer(mm: MultiMesh, buf: PackedFloat32Array, stride: int, idxs: PackedInt32Array, aabb: AABB) -> MultiMesh:
	var n_inst: int = idxs.size()
	var sub_mm := MultiMesh.new()
	sub_mm.transform_format = MultiMesh.TRANSFORM_3D
	sub_mm.use_colors = mm.use_colors
	sub_mm.use_custom_data = mm.use_custom_data
	sub_mm.mesh = mm.mesh
	sub_mm.instance_count = n_inst
	var sub_buf := PackedFloat32Array()
	sub_buf.resize(n_inst * stride)
	for j in range(n_inst):
		var src_off: int = idxs[j] * stride
		var dst_off: int = j * stride
		for f in range(stride):
			sub_buf[dst_off + f] = buf[src_off + f]
	SiteClear.set_instance_buffer(sub_mm, sub_buf)
	sub_mm.custom_aabb = aabb
	return sub_mm


func _spawn_wm_sub_mmi(orig: MultiMeshInstance3D, parent: Node, tag: String, sub_mm: MultiMesh, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var target := MultiMeshInstance3D.new()
	target.name = "%s_B4_%s" % [orig.name, tag]
	target.transform = orig.transform
	target.visible = orig.visible
	target.layers = orig.layers
	target.gi_mode = orig.gi_mode
	target.visibility_range_begin = orig.visibility_range_begin
	target.visibility_range_end = orig.visibility_range_end
	target.multimesh = sub_mm
	target.material_override = mat
	target.cast_shadow = orig.cast_shadow
	target.set_meta("b3_split_done", true)
	target.set_meta("b4_done", true)
	target.set_meta("b4_wm_done", true)
	target.set_meta("ho_mmi_done", true)
	parent.add_child(target)
	return target
