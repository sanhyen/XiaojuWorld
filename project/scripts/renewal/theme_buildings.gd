extends Node
## 20 栋主题建筑重建（0170）
##
## 用原世界自带的构建器 world.b（box / oriented_box / beam / glass / text3d / picture / planter / lamp
## / table / shelf）绘制，因此材质、网格批次、碰撞与原世界同源，风格一致而不另造一套低模。
## 每栋至少改变：主轮廓、入口构图、立面开窗、材质体系，并重建室内主题；原 ID、用途、互动、楼层保留。
##
## 参数：--themes=B05,B09  仅生成指定栋（样板验证）；默认全部 20 栋。

const CONFIG := "res://data/renewal/buildings_0170.json"
const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")

const ARCH_PRESETS := {
	"tb_wall_med_sandstone": {"tex": "block/sandstone.png", "tint": Color(0.98, 0.94, 0.86), "scale": 1.25, "rough": 0.90, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_wall_quartz_bricks": {"tex": "block/quartz_bricks.png", "tint": Color(0.90, 0.88, 0.82), "scale": 1.25, "rough": 0.84, "spec": 0.26, "space_mode": 0, "damp_mode": 0},
	"tb_wall_jazz_brick": {"tex": "block/bricks.png", "tint": Color(0.74, 0.48, 0.44), "scale": 1.35, "rough": 0.90, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_wall_calcite": {"tex": "block/calcite.png", "tint": Color(0.94, 0.92, 0.86), "scale": 1.25, "rough": 0.88, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_wall_limewash": {"tex": "block/calcite.png", "tint": Color(0.98, 0.96, 0.92), "scale": 1.25, "rough": 0.92, "spec": 0.16, "space_mode": 0, "damp_mode": 0},
	"tb_wall_studio_plaster": {"tex": "block/white_terracotta.png", "tint": Color(0.92, 0.88, 0.80), "scale": 1.25, "rough": 0.90, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_wall_spruce_amber": {"tex": "block/spruce_planks.png", "tint": Color(1.0, 0.82, 0.62), "scale": 1.35, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_wall_limestone": {"tex": "block/cut_sandstone.png", "tint": Color(0.96, 0.92, 0.84), "scale": 1.25, "rough": 0.88, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_wall_gothic_stone": {"tex": "block/stone_bricks.png", "tint": Color(0.94, 0.90, 0.84), "scale": 1.25, "rough": 0.90, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_wall_artdeco_navy": {"tex": "block/blue_terracotta.png", "tint": Color(0.76, 0.82, 0.96), "scale": 1.25, "rough": 0.84, "spec": 0.28, "space_mode": 0, "damp_mode": 0},
	"tb_wall_falu_red": {"tex": "block/red_terracotta.png", "tint": Color(0.94, 0.66, 0.56), "scale": 1.25, "rough": 0.88, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_wall_alpine_spruce": {"tex": "block/spruce_planks.png", "tint": Color(0.94, 0.78, 0.62), "scale": 1.35, "rough": 0.86, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_wall_herbarium_birch": {"tex": "block/birch_planks.png", "tint": Color(0.94, 0.92, 0.84), "scale": 1.30, "rough": 0.86, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_wall_ochre": {"tex": "block/yellow_terracotta.png", "tint": Color(1.0, 0.88, 0.66), "scale": 1.25, "rough": 0.88, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_wall_red_brick": {"tex": "block/bricks.png", "tint": Color(0.88, 0.62, 0.54), "scale": 1.35, "rough": 0.90, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_wall_tang_stucco": {"tex": "block/white_terracotta.png", "tint": Color(0.98, 0.94, 0.84), "scale": 1.25, "rough": 0.90, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_wall_packed_mud": {"tex": "block/packed_mud.png", "tint": Color(0.96, 0.90, 0.82), "scale": 1.25, "rough": 0.92, "spec": 0.16, "space_mode": 0, "damp_mode": 0},

	"tb_roof_terracotta_tile": {"tex": "block/bricks.png", "tint": Color(0.96, 0.72, 0.60), "scale": 1.50, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_roof_copper_dome": {"tex": "block/oxidized_copper.png", "tint": Color(0.78, 0.88, 0.96), "scale": 1.35, "rough": 0.64, "metallic": 0.35, "spec": 0.44, "space_mode": 0, "damp_mode": 0},
	"tb_roof_deepslate": {"tex": "block/deepslate_tiles.png", "tint": Color(0.88, 0.86, 0.84), "scale": 1.50, "rough": 0.84, "spec": 0.24, "space_mode": 0, "damp_mode": 0},
	"tb_roof_verdigris": {"tex": "block/oxidized_cut_copper.png", "tint": Color(0.92, 0.98, 0.94), "scale": 1.40, "rough": 0.64, "metallic": 0.32, "spec": 0.42, "space_mode": 0, "damp_mode": 0},
	"tb_roof_jiangnan": {"tex": "block/deepslate_tiles.png", "tint": Color(0.82, 0.86, 0.84), "scale": 1.55, "rough": 0.82, "spec": 0.24, "space_mode": 0, "damp_mode": 0},
	"tb_roof_studio_zinc": {"tex": "block/weathered_cut_copper.png", "tint": Color(0.84, 0.90, 0.86), "scale": 1.40, "rough": 0.66, "metallic": 0.30, "spec": 0.40, "space_mode": 0, "damp_mode": 0},
	"tb_roof_dark_oak": {"tex": "block/dark_oak_planks.png", "tint": Color(0.92, 0.84, 0.78), "scale": 1.45, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_roof_paris_slate": {"tex": "block/black_concrete.png", "tint": Color(0.88, 0.92, 1.0), "scale": 1.35, "rough": 0.78, "spec": 0.30, "space_mode": 0, "damp_mode": 0},
	"tb_roof_russet_tile": {"tex": "block/bricks.png", "tint": Color(0.86, 0.56, 0.48), "scale": 1.50, "rough": 0.86, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_roof_sage_slate": {"tex": "block/mossy_stone_bricks.png", "tint": Color(0.86, 0.94, 0.82), "scale": 1.35, "rough": 0.88, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_roof_chestnut": {"tex": "block/brown_terracotta.png", "tint": Color(0.94, 0.74, 0.64), "scale": 1.40, "rough": 0.86, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_roof_tang_jade": {"tex": "block/dark_prismarine.png", "tint": Color(0.82, 0.90, 0.84), "scale": 1.50, "rough": 0.78, "spec": 0.28, "space_mode": 0, "damp_mode": 0},
	"tb_roof_clay_tile": {"tex": "block/terracotta.png", "tint": Color(0.92, 0.74, 0.62), "scale": 1.45, "rough": 0.86, "spec": 0.20, "space_mode": 0, "damp_mode": 0},

	"tb_trim_cut_sandstone": {"tex": "block/cut_sandstone.png", "tint": Color(0.94, 0.89, 0.80), "scale": 1.40, "rough": 0.86, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_trim_brass": {"tex": "block/cut_copper.png", "tint": Color(0.96, 0.84, 0.56), "scale": 1.40, "rough": 0.44, "metallic": 0.45, "spec": 0.52, "space_mode": 0, "damp_mode": 0},
	"tb_trim_deepslate": {"tex": "block/polished_deepslate.png", "tint": Color(0.88, 0.86, 0.86), "scale": 1.40, "rough": 0.80, "spec": 0.26, "space_mode": 0, "damp_mode": 0},
	"tb_trim_weathered_copper": {"tex": "block/weathered_cut_copper.png", "tint": Color(0.90, 0.96, 0.92), "scale": 1.40, "rough": 0.60, "metallic": 0.34, "spec": 0.44, "space_mode": 0, "damp_mode": 0},
	"tb_trim_jiangnan": {"tex": "block/gray_terracotta.png", "tint": Color(0.90, 0.92, 0.90), "scale": 1.45, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_trim_copper": {"tex": "block/copper_grate.png", "tint": Color(0.96, 0.80, 0.64), "scale": 1.40, "rough": 0.50, "metallic": 0.42, "spec": 0.48, "space_mode": 0, "damp_mode": 0},
	"tb_trim_spruce": {"tex": "block/stripped_spruce_log.png", "tint": Color(0.94, 0.86, 0.76), "scale": 1.45, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_trim_gray_slate": {"tex": "block/gray_concrete.png", "tint": Color(0.92, 0.94, 0.98), "scale": 1.40, "rough": 0.80, "spec": 0.28, "space_mode": 0, "damp_mode": 0},
	"tb_trim_ivory": {"tex": "block/white_terracotta.png", "tint": Color(0.98, 0.95, 0.90), "scale": 1.35, "rough": 0.86, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_trim_cinnabar": {"tex": "block/red_terracotta.png", "tint": Color(0.92, 0.62, 0.52), "scale": 1.40, "rough": 0.80, "spec": 0.24, "space_mode": 0, "damp_mode": 0},
	"tb_trim_ceramic_teal": {"tex": "block/cyan_terracotta.png", "tint": Color(0.68, 0.90, 0.94), "scale": 1.40, "rough": 0.76, "spec": 0.30, "space_mode": 0, "damp_mode": 0},

	"tb_frame_spruce": {"tex": "block/spruce_planks.png", "tint": Color(0.94, 0.88, 0.78), "scale": 1.40, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_frame_stone_bricks": {"tex": "block/stone_bricks.png", "tint": Color(0.84, 0.87, 0.90), "scale": 1.35, "rough": 0.88, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_frame_dark_oak": {"tex": "block/dark_oak_planks.png", "tint": Color(0.94, 0.88, 0.82), "scale": 1.45, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_frame_botanical_iron": {"tex": "block/green_terracotta.png", "tint": Color(0.80, 0.94, 0.86), "scale": 1.35, "rough": 0.68, "metallic": 0.22, "spec": 0.34, "space_mode": 0, "damp_mode": 0},
	"tb_frame_walnut": {"tex": "block/oak_planks.png", "tint": Color(0.78, 0.70, 0.58), "scale": 1.40, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_frame_smooth_stone": {"tex": "block/smooth_stone.png", "tint": Color(0.94, 0.90, 0.82), "scale": 1.35, "rough": 0.84, "spec": 0.24, "space_mode": 0, "damp_mode": 0},
	"tb_frame_ashlar": {"tex": "block/polished_andesite.png", "tint": Color(0.88, 0.84, 0.78), "scale": 1.35, "rough": 0.86, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_frame_pewter": {"tex": "block/gray_concrete.png", "tint": Color(0.90, 0.92, 0.96), "scale": 1.35, "rough": 0.62, "metallic": 0.28, "spec": 0.40, "space_mode": 0, "damp_mode": 0},
	"tb_frame_birch_ivory": {"tex": "block/birch_planks.png", "tint": Color(0.98, 0.95, 0.90), "scale": 1.40, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_frame_iron_slate": {"tex": "block/deepslate_bricks.png", "tint": Color(0.84, 0.86, 0.88), "scale": 1.35, "rough": 0.78, "spec": 0.28, "space_mode": 0, "damp_mode": 0},
	"tb_frame_lacquer": {"tex": "block/mangrove_planks.png", "tint": Color(0.92, 0.68, 0.56), "scale": 1.40, "rough": 0.74, "spec": 0.28, "space_mode": 0, "damp_mode": 0},
	"tb_frame_sandstone": {"tex": "block/sandstone.png", "tint": Color(0.92, 0.86, 0.76), "scale": 1.35, "rough": 0.88, "spec": 0.20, "space_mode": 0, "damp_mode": 0},

	"tb_acc_harbor_teal": {"tex": "block/cyan_terracotta.png", "tint": Color(0.54, 0.82, 0.94), "scale": 1.40, "rough": 0.78, "spec": 0.28, "space_mode": 0, "damp_mode": 0},
	"tb_acc_brass_metal": {"tex": "block/gold_block.png", "tint": Color(0.94, 0.82, 0.52), "scale": 1.40, "rough": 0.40, "metallic": 0.50, "spec": 0.55, "space_mode": 0, "damp_mode": 0},
	"tb_acc_moss": {"tex": "block/moss_block.png", "tint": Color(0.78, 0.96, 0.80), "scale": 1.50, "rough": 0.90, "spec": 0.16, "space_mode": 0, "damp_mode": 0},
	"tb_acc_dark_timber": {"tex": "block/stripped_dark_oak_log.png", "tint": Color(0.94, 0.88, 0.82), "scale": 1.40, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_acc_terracotta": {"tex": "block/terracotta.png", "tint": Color(0.96, 0.74, 0.58), "scale": 1.40, "rough": 0.86, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_acc_rose_stone": {"tex": "block/red_terracotta.png", "tint": Color(0.84, 0.62, 0.72), "scale": 1.40, "rough": 0.82, "spec": 0.24, "space_mode": 0, "damp_mode": 0},
	"tb_acc_oak_honey": {"tex": "block/oak_planks.png", "tint": Color(0.98, 0.90, 0.76), "scale": 1.40, "rough": 0.82, "spec": 0.24, "space_mode": 0, "damp_mode": 0},
	"tb_acc_packed_mud": {"tex": "block/packed_mud.png", "tint": Color(0.96, 0.86, 0.72), "scale": 1.40, "rough": 0.90, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_acc_cinnabar": {"tex": "block/crimson_planks.png", "tint": Color(0.96, 0.72, 0.64), "scale": 1.40, "rough": 0.78, "spec": 0.26, "space_mode": 0, "damp_mode": 0},
	"tb_acc_ceramic_glaze": {"tex": "block/cyan_glazed_terracotta.png", "tint": Color(0.86, 0.96, 0.98), "scale": 1.35, "rough": 0.58, "spec": 0.42, "space_mode": 0, "damp_mode": 0},

	"tb_plinth_sandstone": {"tex": "block/cut_sandstone.png", "tint": Color(0.88, 0.84, 0.76), "scale": 1.25, "rough": 0.92, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_stone_bricks": {"tex": "block/stone_bricks.png", "tint": Color(0.82, 0.84, 0.86), "scale": 1.25, "rough": 0.92, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_deepslate": {"tex": "block/deepslate_bricks.png", "tint": Color(0.88, 0.88, 0.90), "scale": 1.25, "rough": 0.90, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_mossy": {"tex": "block/mossy_stone_bricks.png", "tint": Color(0.88, 0.94, 0.86), "scale": 1.25, "rough": 0.92, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_andesite": {"tex": "block/andesite.png", "tint": Color(0.90, 0.90, 0.88), "scale": 1.25, "rough": 0.92, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_polished_andesite": {"tex": "block/polished_andesite.png", "tint": Color(0.92, 0.92, 0.90), "scale": 1.25, "rough": 0.86, "spec": 0.24, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_cobble": {"tex": "block/cobblestone.png", "tint": Color(0.90, 0.88, 0.84), "scale": 1.25, "rough": 0.94, "spec": 0.16, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_chiseled_stone": {"tex": "block/chiseled_stone_bricks.png", "tint": Color(0.90, 0.88, 0.84), "scale": 1.25, "rough": 0.90, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_brick": {"tex": "block/bricks.png", "tint": Color(0.88, 0.64, 0.56), "scale": 1.35, "rough": 0.92, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_tuff": {"tex": "block/tuff_bricks.png", "tint": Color(0.92, 0.92, 0.88), "scale": 1.25, "rough": 0.92, "spec": 0.18, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_granite": {"tex": "block/granite.png", "tint": Color(0.94, 0.86, 0.80), "scale": 1.25, "rough": 0.90, "spec": 0.20, "space_mode": 0, "damp_mode": 0},
	"tb_plinth_mud_bricks": {"tex": "block/mud_bricks.png", "tint": Color(0.94, 0.88, 0.80), "scale": 1.25, "rough": 0.92, "spec": 0.18, "space_mode": 0, "damp_mode": 0},

	"tb_floor_spruce": {"tex": "block/spruce_planks.png", "tint": Color(0.94, 0.88, 0.80), "scale": 1.40, "rough": 0.84, "spec": 0.22, "space_mode": 0, "damp_mode": 0},
	"tb_floor_dark_oak": {"tex": "block/dark_oak_planks.png", "tint": Color(0.94, 0.88, 0.82), "scale": 1.40, "rough": 0.82, "spec": 0.24, "space_mode": 0, "damp_mode": 0},
	"tb_int_wood": {"tex": "block/oak_planks.png", "tint": Color(0.96, 0.90, 0.82), "scale": 1.50, "rough": 0.78, "spec": 0.26, "space_mode": 0, "damp_mode": 0},
	"tb_int_cloth_warm": {"tex": "block/red_wool.png", "tint": Color(0.94, 0.78, 0.72), "scale": 1.50, "rough": 0.95, "spec": 0.10, "space_mode": 0, "damp_mode": 0},
	"tb_int_cloth_cool": {"tex": "block/cyan_wool.png", "tint": Color(0.84, 0.94, 0.96), "scale": 1.50, "rough": 0.95, "spec": 0.10, "space_mode": 0, "damp_mode": 0},
	"tb_int_cloth_ivory": {"tex": "block/light_gray_wool.png", "tint": Color(0.98, 0.96, 0.92), "scale": 1.50, "rough": 0.95, "spec": 0.10, "space_mode": 0, "damp_mode": 0},
	"tb_int_lantern": {"tex": "block/ochre_froglight_side.png", "tint": Color(1.0, 0.92, 0.76), "scale": 1.40, "rough": 0.45, "spec": 0.35, "emit": 0.38, "emit_night": 0.95, "emit_col": Color(1.0, 0.78, 0.42), "space_mode": 0, "damp_mode": 0},
}

const GLASS_PRESETS := {
	"tb_glass_harbor": {"tex": "block/light_blue_stained_glass.png", "tint": Color(0.84, 0.94, 1.0), "alpha": 0.28, "scale": 1.25, "rough": 0.12, "spec": 0.58, "emit_night": 0.48, "emit_col": Color(1.0, 0.80, 0.48), "space_mode": 0},
	"tb_glass_sky_cool": {"tex": "block/light_blue_stained_glass.png", "tint": Color(0.84, 0.95, 1.0), "alpha": 0.26, "scale": 1.25, "rough": 0.12, "spec": 0.58, "emit_night": 0.36, "emit_col": Color(0.86, 0.90, 1.0), "space_mode": 0},
	"tb_glass_amber": {"tex": "block/glass.png", "tint": Color(0.98, 0.86, 0.60), "alpha": 0.30, "scale": 1.25, "rough": 0.12, "spec": 0.58, "emit_night": 0.58, "emit_col": Color(1.0, 0.76, 0.40), "space_mode": 0},
	"tb_glass_greenhouse": {"tex": "block/white_stained_glass.png", "tint": Color(0.88, 0.98, 0.94), "alpha": 0.24, "scale": 1.25, "rough": 0.10, "spec": 0.62, "emit_night": 0.36, "emit_col": Color(0.94, 0.96, 0.80), "space_mode": 0},
	"tb_glass_warm_lattice": {"tex": "block/glass.png", "tint": Color(0.98, 0.90, 0.72), "alpha": 0.28, "scale": 1.25, "rough": 0.12, "spec": 0.58, "emit_night": 0.54, "emit_col": Color(1.0, 0.78, 0.44), "space_mode": 0},
	"tb_glass_rose": {"tex": "block/light_blue_stained_glass.png", "tint": Color(0.88, 0.76, 0.96), "alpha": 0.32, "scale": 1.25, "rough": 0.12, "spec": 0.58, "emit_night": 0.46, "emit_col": Color(0.98, 0.80, 0.92), "space_mode": 0},
	"tb_glass_atelier": {"tex": "block/white_stained_glass.png", "tint": Color(0.96, 0.96, 0.98), "alpha": 0.26, "scale": 1.25, "rough": 0.12, "spec": 0.58, "emit_night": 0.48, "emit_col": Color(1.0, 0.84, 0.56), "space_mode": 0},
	"tb_glass_darkroom": {"tex": "block/tinted_glass.png", "tint": Color(0.80, 0.88, 0.96), "alpha": 0.32, "scale": 1.25, "rough": 0.12, "spec": 0.58, "emit_night": 0.44, "emit_col": Color(1.0, 0.68, 0.46), "space_mode": 0},
}

const DEFAULT_STYLE := {
	"wall": "tb_wall_med_sandstone", "roof": "tb_roof_terracotta_tile", "roof_trim": "tb_trim_cut_sandstone",
	"frame": "tb_frame_spruce", "accent": "tb_acc_harbor_teal", "plinth_stone": "tb_plinth_sandstone",
	"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
	"glass": "tb_glass_warm_lattice", "lantern": "tb_int_lantern",
}

const BUILDING_STYLES := {
	"B02": {
		"wall": "tb_wall_med_sandstone", "roof": "tb_roof_terracotta_tile", "roof_trim": "tb_trim_cut_sandstone",
		"frame": "tb_frame_spruce", "accent": "tb_acc_harbor_teal", "plinth_stone": "tb_plinth_sandstone",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_cool",
		"glass": "tb_glass_harbor", "lantern": "tb_int_lantern",
	},
	"AZURE_VIEW": {
		"wall": "tb_wall_quartz_bricks", "roof": "tb_roof_copper_dome", "roof_trim": "tb_trim_brass",
		"frame": "tb_frame_stone_bricks", "accent": "tb_acc_brass_metal", "plinth_stone": "tb_plinth_stone_bricks",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_cool",
		"glass": "tb_glass_sky_cool", "lantern": "tb_int_lantern",
	},
	"B03": {
		"wall": "tb_wall_jazz_brick", "roof": "tb_roof_deepslate", "roof_trim": "tb_trim_deepslate",
		"frame": "tb_frame_dark_oak", "accent": "tb_acc_brass_metal", "plinth_stone": "tb_plinth_deepslate",
		"floor_wood": "tb_floor_dark_oak", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
		"glass": "tb_glass_amber", "lantern": "tb_int_lantern",
	},
	"B04": {
		"wall": "tb_wall_calcite", "roof": "tb_roof_verdigris", "roof_trim": "tb_trim_weathered_copper",
		"frame": "tb_frame_botanical_iron", "accent": "tb_acc_moss", "plinth_stone": "tb_plinth_mossy",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_cool",
		"glass": "tb_glass_greenhouse", "lantern": "tb_int_lantern",
	},
	"B11": {
		"wall": "tb_wall_limewash", "roof": "tb_roof_jiangnan", "roof_trim": "tb_trim_jiangnan",
		"frame": "tb_frame_dark_oak", "accent": "tb_acc_dark_timber", "plinth_stone": "tb_plinth_andesite",
		"floor_wood": "tb_floor_dark_oak", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_ivory",
		"glass": "tb_glass_warm_lattice", "lantern": "tb_int_lantern",
	},
	"B08": {
		"wall": "tb_wall_studio_plaster", "roof": "tb_roof_studio_zinc", "roof_trim": "tb_trim_copper",
		"frame": "tb_frame_walnut", "accent": "tb_acc_terracotta", "plinth_stone": "tb_plinth_polished_andesite",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_ivory",
		"glass": "tb_glass_harbor", "lantern": "tb_int_lantern",
	},
	"B09": {
		"wall": "tb_wall_spruce_amber", "roof": "tb_roof_dark_oak", "roof_trim": "tb_trim_spruce",
		"frame": "tb_frame_dark_oak", "accent": "tb_acc_brass_metal", "plinth_stone": "tb_plinth_cobble",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
		"glass": "tb_glass_warm_lattice", "lantern": "tb_int_lantern",
	},
	"B10": {
		"wall": "tb_wall_limestone", "roof": "tb_roof_paris_slate", "roof_trim": "tb_trim_gray_slate",
		"frame": "tb_frame_smooth_stone", "accent": "tb_acc_brass_metal", "plinth_stone": "tb_plinth_chiseled_stone",
		"floor_wood": "tb_floor_dark_oak", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
		"glass": "tb_glass_amber", "lantern": "tb_int_lantern",
	},
	"B05": {
		"wall": "tb_wall_gothic_stone", "roof": "tb_roof_deepslate", "roof_trim": "tb_trim_deepslate",
		"frame": "tb_frame_ashlar", "accent": "tb_acc_rose_stone", "plinth_stone": "tb_plinth_chiseled_stone",
		"floor_wood": "tb_floor_dark_oak", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
		"glass": "tb_glass_rose", "lantern": "tb_int_lantern",
	},
	"B06": {
		"wall": "tb_wall_artdeco_navy", "roof": "tb_roof_paris_slate", "roof_trim": "tb_trim_gray_slate",
		"frame": "tb_frame_pewter", "accent": "tb_acc_brass_metal", "plinth_stone": "tb_plinth_deepslate",
		"floor_wood": "tb_floor_dark_oak", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
		"glass": "tb_glass_harbor", "lantern": "tb_int_lantern",
	},
	"H01": {
		"wall": "tb_wall_limewash", "roof": "tb_roof_russet_tile", "roof_trim": "tb_frame_dark_oak",
		"frame": "tb_frame_dark_oak", "accent": "tb_plinth_brick", "plinth_stone": "tb_plinth_brick",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
		"glass": "tb_glass_warm_lattice", "lantern": "tb_int_lantern",
	},
	"H03": {
		"wall": "tb_wall_falu_red", "roof": "tb_roof_deepslate", "roof_trim": "tb_trim_ivory",
		"frame": "tb_frame_birch_ivory", "accent": "tb_trim_ivory", "plinth_stone": "tb_plinth_andesite",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_ivory",
		"glass": "tb_glass_atelier", "lantern": "tb_int_lantern",
	},
	"H07": {
		"wall": "tb_wall_alpine_spruce", "roof": "tb_roof_dark_oak", "roof_trim": "tb_trim_spruce",
		"frame": "tb_frame_dark_oak", "accent": "tb_acc_oak_honey", "plinth_stone": "tb_plinth_cobble",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
		"glass": "tb_glass_warm_lattice", "lantern": "tb_int_lantern",
	},
	"H08": {
		"wall": "tb_wall_herbarium_birch", "roof": "tb_roof_sage_slate", "roof_trim": "tb_frame_spruce",
		"frame": "tb_frame_walnut", "accent": "tb_acc_packed_mud", "plinth_stone": "tb_plinth_tuff",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_cool",
		"glass": "tb_glass_greenhouse", "lantern": "tb_int_lantern",
	},
	"H11": {
		"wall": "tb_wall_ochre", "roof": "tb_roof_chestnut", "roof_trim": "tb_acc_brass_metal",
		"frame": "tb_frame_dark_oak", "accent": "tb_acc_brass_metal", "plinth_stone": "tb_plinth_granite",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
		"glass": "tb_glass_warm_lattice", "lantern": "tb_int_lantern",
	},
	"H12": {
		"wall": "tb_wall_red_brick", "roof": "tb_trim_gray_slate", "roof_trim": "tb_roof_paris_slate",
		"frame": "tb_frame_iron_slate", "accent": "tb_trim_copper", "plinth_stone": "tb_plinth_deepslate",
		"floor_wood": "tb_floor_dark_oak", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_ivory",
		"glass": "tb_glass_darkroom", "lantern": "tb_int_lantern",
	},
	"SUMMIT_TEA": {
		"wall": "tb_wall_tang_stucco", "roof": "tb_roof_tang_jade", "roof_trim": "tb_trim_cinnabar",
		"frame": "tb_frame_lacquer", "accent": "tb_acc_cinnabar", "plinth_stone": "tb_plinth_stone_bricks",
		"floor_wood": "tb_floor_dark_oak", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_warm",
		"glass": "tb_glass_warm_lattice", "lantern": "tb_int_lantern",
	},
	"Z09_B2": {
		"wall": "tb_wall_packed_mud", "roof": "tb_roof_chestnut", "roof_trim": "tb_trim_ceramic_teal",
		"frame": "tb_frame_spruce", "accent": "tb_acc_ceramic_glaze", "plinth_stone": "tb_plinth_mud_bricks",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_cool",
		"glass": "tb_glass_harbor", "lantern": "tb_int_lantern",
	},
	"Z09_B3": {
		"wall": "tb_wall_limewash", "roof": "tb_roof_jiangnan", "roof_trim": "tb_trim_jiangnan",
		"frame": "tb_frame_dark_oak", "accent": "tb_trim_spruce", "plinth_stone": "tb_plinth_andesite",
		"floor_wood": "tb_floor_dark_oak", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_ivory",
		"glass": "tb_glass_warm_lattice", "lantern": "tb_int_lantern",
	},
	"Z09_B6": {
		"wall": "tb_wall_limestone", "roof": "tb_roof_clay_tile", "roof_trim": "tb_trim_ceramic_teal",
		"frame": "tb_frame_sandstone", "accent": "tb_acc_harbor_teal", "plinth_stone": "tb_plinth_sandstone",
		"floor_wood": "tb_floor_spruce", "interior_wood": "tb_int_wood", "interior_cloth": "tb_int_cloth_cool",
		"glass": "tb_glass_harbor", "lantern": "tb_int_lantern",
	},
}

var layer: Node
var enabled_ids: Array = []
var built: Array[String] = []
var container: Node3D
var mb: RefCounted
var bodies: Array = []
var palette_glass := ""
var restyle_enabled := not ("--restyle=0" in OS.get_cmdline_user_args())
var _door_x := 0.0
var _front_openings: Array[Rect2] = []
var _bake_themes: bool = OS.get_cmdline_user_args().has("--bake-themes")
var _pending_label: Dictionary = {}
var _cache_entries: Array = []
var _recording_cache: bool = false
var _pending_entries: Array[Dictionary] = []
const SPAWN_NEAR_THEME_IDS := {"B02": true, "B03": true, "B04": true, "B05": true, "B06": true}
const THEME_CACHE_PATH := "res://data/renewal/theme_buildings_cache_v1.res"
const WALL_THICKNESS := 0.50
const SHOWCASE_IDS := []
const DEMOLISHED_IDS := [
	"H14", "BAKERY", "LISTENING_WEST", "LISTENING_EAST",
	"THEME_EVERYDAY", "CRAFT", "H13", "THEME_WAITING",
	"THEME_FROST", "THEME_BLOSSOM", "H10", "AZURE_VIEW",
]

func setup(p_layer: Node) -> void:
	layer = p_layer
	container = Node3D.new()
	container.name = "RenewalThemeBuildings"
	layer.world.add_child(container)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--themes="):
			enabled_ids = Array(a.substr(9).split(","))

func _cache_key() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([restyle_enabled, Engine.get_version_info()["hex"]]))
	for path in [get_script().resource_path, CONFIG]:
		var fh := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"
		digest.update(fh.to_utf8_buffer())
	return digest.finish().hex_encode().substr(0, 24)


func build() -> void:
	if container == null or layer.world == null:
		return
	var key := _cache_key()
	if not _bake_themes and restyle_enabled and enabled_ids.is_empty() and ResourceLoader.exists(THEME_CACHE_PATH):
		var res := ResourceLoader.load(THEME_CACHE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
		if res != null and str(res.get_meta("theme_key", "")) == key:
			var entries: Variant = res.get_meta("entries", [])
			if entries is Array and not (entries as Array).is_empty():
				var sync_all := OS.get_cmdline_user_args().has("--themes-sync=1") or DisplayServer.get_name() == "headless"
				for raw_e in (entries as Array):
					if raw_e is Dictionary:
						var ed := raw_e as Dictionary
						var eid := str(ed.get("id", ""))
						if sync_all or SPAWN_NEAR_THEME_IDS.has(eid):
							_spawn_from_cache(ed)
						else:
							_pending_entries.append(ed)
				print("THEMES_BUILT %d (cached, deferred=%d): %s" % [built.size(), _pending_entries.size(), ", ".join(built)])
				return

	var f := FileAccess.open(CONFIG, FileAccess.READ)
	if f == null:
		push_error("theme config missing")
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return
	_recording_cache = restyle_enabled and enabled_ids.is_empty()
	_cache_entries.clear()
	for cfg in data["buildings"]:
		var id := str(cfg["id"])
		if SHOWCASE_IDS.has(id) or DEMOLISHED_IDS.has(id):
			continue
		if enabled_ids.size() > 0 and not enabled_ids.has(id):
			continue
		_draw(cfg)
		built.append(id)
	if _recording_cache and _bake_themes and not _cache_entries.is_empty():
		var res := Resource.new()
		res.set_meta("theme_key", key)
		res.set_meta("entries", _cache_entries)
		var st := ResourceSaver.save(res, THEME_CACHE_PATH, ResourceSaver.FLAG_COMPRESS)
		print("THEMES_CACHE_SAVED status=%s count=%d" % [error_string(st), _cache_entries.size()])
	_recording_cache = false
	_cache_entries.clear()
	print("THEMES_BUILT %d: %s" % [built.size(), ", ".join(built)])

# ---------------------------------------------------------------- 基础绘制
# 使用自有 MeshLib（与摩天轮同源）：语义角色 + 颜色 hex 作材质分组键（S_<role>_<hex>），
# 最后合并为一个 ArrayMesh，每种角色+材质一个 surface；不覆盖原碰撞与互动。

func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func _key(col: String, role: String = "wall") -> String:
	return "S_%s_%s" % [role, col]

func _box(pos: Vector3, size: Vector3, col: String, solid: bool = false, kind: String = "wall", col_layer: int = 0) -> void:
	var role := kind
	if role == "stone":
		role = "plinth_stone"
	elif role == "floor":
		role = "floor_wood"
	mb.begin(_key(col, role))
	mb.box(Transform3D(Basis.IDENTITY, pos), size)
	if solid:
		var resolved_layer := col_layer if col_layer > 0 else (2 if (role == "glass" or role == "roof_trim") else 1)
		bodies.append({"xf": Transform3D(Basis.IDENTITY, pos), "size": size, "layer": resolved_layer})

func _beam(a: Vector3, c: Vector3, width: float, col: String, solid: bool = false, role: String = "frame", col_layer: int = 0) -> void:
	mb.begin(_key(col, role))
	mb.beam(a, c, width)
	if solid:
		var dir := c - a
		var length := dir.length()
		if length >= 0.0001:
			var y := dir / length
			var x := Vector3.UP.cross(y)
			if x.length_squared() < 1e-6:
				x = Vector3.RIGHT.cross(y)
			if x.length_squared() < 1e-6:
				x = Vector3.FORWARD.cross(y)
			x = x.normalized()
			var z := x.cross(y).normalized()
			var xf := Transform3D(Basis(x, y, z), (a + c) * 0.5)
			var resolved_layer := col_layer if col_layer > 0 else (2 if (role == "roof_trim" or role == "glass" or role == "accent") else 1)
			bodies.append({"xf": xf, "size": Vector3(width, length, width), "layer": resolved_layer})

func _glass(pos: Vector3, size: Vector3) -> void:
	mb.begin(_key(palette_glass, "glass"))
	mb.box(Transform3D(Basis.IDENTITY, pos), size)

func _slab(pos: Vector3, size: Vector3, col: String, angle: float, solid: bool = false, role: String = "roof", trim_col: String = "", trim_role: String = "roof_trim", axis: Vector3 = Vector3.RIGHT, col_layer: int = 0) -> void:
	var rot := Transform3D(Basis(axis.normalized(), angle), pos)
	mb.begin(_key(col, role))
	mb.box(rot, size)
	if solid:
		var resolved_layer := col_layer if col_layer > 0 else (2 if (role == "glass" or role == "roof_trim") else 1)
		bodies.append({"xf": rot, "size": size, "layer": resolved_layer})
	# 瓦垄：沿坡向排布的细条，给屋面加出瓦片的节奏。
	var tcol := trim_col if trim_col != "" else col
	mb.begin(_key(tcol, trim_role))
	if absf(axis.z) > 0.5:
		# 绕 Z 轴倾斜（东西向斜坡）：瓦垄沿 X 坡向，纵向沿 Z 分布
		var span_z: float = size.z
		var nz: int = int(maxf(3.0, floor(span_z / 0.55)))
		var wz: float = span_z / float(nz)
		for i in range(nz):
			var lz := -span_z * 0.5 + wz * (float(i) + 0.5)
			var bar := Transform3D(rot.basis, rot.origin + rot.basis * Vector3(0.0, size.y * 0.5 + 0.035, lz))
			mb.box(bar, Vector3(size.x * 0.97, 0.07, wz * 0.32))
		for sx in [-1.0, 1.0]:
			var lip := Transform3D(rot.basis, rot.origin + rot.basis * Vector3(float(sx) * size.x * 0.49, size.y * 0.5 + 0.05, 0.0))
			mb.box(lip, Vector3(size.x * 0.045, 0.09, size.z))
	else:
		var span: float = size.x
		var n: int = int(maxf(3.0, floor(span / 0.55)))
		var w: float = span / float(n)
		for i in range(n):
			var lx := -span * 0.5 + w * (float(i) + 0.5)
			var bar := Transform3D(rot.basis, rot.origin + rot.basis * Vector3(lx, size.y * 0.5 + 0.035, 0.0))
			mb.box(bar, Vector3(w * 0.32, 0.07, size.z * 0.97))
		# 檐口压边：坡面两端各加一条横向凸起，收住瓦垄末端
		for sz in [-1.0, 1.0]:
			var lip := Transform3D(rot.basis, rot.origin + rot.basis * Vector3(0.0, size.y * 0.5 + 0.05, float(sz) * size.z * 0.49))
			mb.box(lip, Vector3(size.x, 0.09, size.z * 0.045))
func _text(words: String, pos: Vector3, size: float, col: String) -> void:
	_pending_label = {"words": words, "pos": pos, "size": size, "col": col}
	_spawn_label(words, pos, col)


func _spawn_label(words: String, pos: Vector3, col: String) -> void:
	var l := Label3D.new()
	l.text = words
	l.font_size = 48
	l.pixel_size = 0.006
	l.modulate = Color.from_string("#" + col, Color.WHITE)
	l.outline_size = 6
	l.outline_modulate = Color(0.1, 0.1, 0.1)
	l.position = pos
	l.rotation = Vector3(0, PI, 0)
	l.visibility_range_end = 180.0
	container.add_child(l)

## 半圆拱（XY 平面，底边在 y=0）
func _arch(c: Vector3, r: float, width: float, col: String, segs: int = 9, role: String = "frame") -> void:
	for i in range(segs):
		var a0 := PI * float(i) / float(segs)
		var a1 := PI * float(i + 1) / float(segs)
		var p0 := c + Vector3(cos(a0) * r, sin(a0) * r, 0)
		var p1 := c + Vector3(cos(a1) * r, sin(a1) * r, 0)
		_beam(p0, p1, width, col, false, role)

## 尖拱（哥特）：两段直线交于尖顶
func _pointed(c: Vector3, r: float, h: float, width: float, col: String, role: String = "frame") -> void:
	_beam(c + Vector3(-r, 0, 0), c + Vector3(0, h, 0), width, col, false, role)
	_beam(c + Vector3(0, h, 0), c + Vector3(r, 0, 0), width, col, false, role)

## 穹顶 / 圆塔：逐层收分的环带
func _dome_band(c: Vector3, r: float, y: float, col: String, segs: int = 12, thick: float = 0.45, role: String = "roof", solid: bool = false, col_layer: int = 0) -> void:
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := c + Vector3(cos(a0) * r, y, sin(a0) * r)
		var p1 := c + Vector3(cos(a1) * r, y, sin(a1) * r)
		_beam(p0, p1, thick, col, solid, role, col_layer)

# ---------------------------------------------------------------- 通用构件

func _walls(base: Vector3, w: float, d: float, h: float, P: Dictionary, door_x: float) -> void:
	var wall := str(P["wall"])
	var t := WALL_THICKNESS
	_box(base + Vector3(-w * 0.5, h * 0.5, 0), Vector3(t, h, d), wall, true, "wall")
	_box(base + Vector3(w * 0.5, h * 0.5, 0), Vector3(t, h, d), wall, true, "wall")
	_box(base + Vector3(0, h * 0.5, -d * 0.5), Vector3(w, h, t), wall, true, "wall")
	# 依门窗开口的边界拆分实体墙段。窗框放在墙洞内侧，留下可见侧壁。
	var dx := clampf(door_x - base.x, -w * 0.5 + 3.0, w * 0.5 - 3.0)
	var facade := Rect2(-w * .5, 0, w, h)
	_front_openings.append(Rect2(dx - 2.5, 0, 5.0, 3.4))
	var xs: Array[float] = [facade.position.x, facade.end.x]
	var ys: Array[float] = [0.0, h]
	for i in range(_front_openings.size()):
		var opening := _front_openings[i].intersection(facade)
		_front_openings[i] = opening
		if opening.has_area():
			xs.append(opening.position.x)
			xs.append(opening.end.x)
			ys.append(opening.position.y)
			ys.append(opening.end.y)
	xs.sort()
	ys.sort()
	for i in range(xs.size()-1):
		for j in range(ys.size()-1):
			var size := Vector2(xs[i+1]-xs[i], ys[j+1]-ys[j])
			if size.x < .005 or size.y < .005:
				continue
			var mid := Vector2(xs[i],ys[j]) + size*.5
			var is_open := false
			for opening in _front_openings:
				if opening.has_point(mid):
					is_open = true
					break
			if not is_open:
				_box(base+Vector3(mid.x,mid.y,d*.5),Vector3(size.x,size.y,t),wall,true,"wall")
	# 墙裙沿侧墙与背墙连续，正面保留门洞。
	for side in [-1.0,1.0]:
		_box(base+Vector3(side*w*0.5,0.4,0),Vector3(0.46,0.8,d),str(P["frame"]),false,"plinth_stone")
	_box(base+Vector3(0,0.4,-d*0.5),Vector3(w,0.8,0.46),str(P["frame"]),false,"plinth_stone")

## 立面开窗：style 决定窗型，是 20 栋差异化的四项之一
func _windows(base: Vector3, w: float, d: float, h: float, P: Dictionary, style: String) -> void:
	var frame := str(P["frame"])
	var glass := str(P["glass"])
	var fy := base.y
	var n := maxi(2, int(w / 4.0))
	for i in range(n):
		var x := base.x - w * 0.5 + w * (float(i) + 0.5) / float(n)
		var z := base.z + d * 0.5 - 0.11
		var cy := fy + h * 0.55
		var dimensions := Vector2(1.6,1.8)
		match style:
			"grid": dimensions = Vector2(2.4,2.2)
			"lattice": dimensions = Vector2(1.8,1.8)
			"tall": dimensions = Vector2(0.7,3.2)
			"ribbon":
				dimensions = Vector2(3.0,0.8)
				cy = fy+h*0.7
			"round": dimensions = Vector2(2.0,2.0)
			"pointed": dimensions = Vector2(1.5,2.6)
		# 低窗不能横跨原入口。
		if absf(x-_door_x) < 2.5+dimensions.x*0.5 and cy-dimensions.y*0.5 < fy+3.4:
			continue
		_front_openings.append(Rect2(x-base.x-dimensions.x*.5,cy-fy-dimensions.y*.5,dimensions.x,dimensions.y))
		if style not in ["round","pointed"]:
			for side in [-1.0,1.0]:
				_box(Vector3(x+side*(dimensions.x*0.5+0.06),cy,z+0.06),Vector3(0.14,dimensions.y+0.28,0.20),frame,false,"frame")
				_box(Vector3(x,cy+side*(dimensions.y*0.5+0.06),z+0.06),Vector3(dimensions.x+0.28,0.14,0.20),frame,false,"frame")
		_box(Vector3(x,cy-dimensions.y*0.5-0.08,z+0.19),Vector3(dimensions.x+0.32,0.16,0.57),frame,false,"frame")
		match style:
			"round":
				_box(Vector3(x, cy, z), Vector3(2.0, 2.0, 0.12), glass, true, "glass")
				_arch(Vector3(x, cy - 0.2, z + 0.06), 1.05, 0.14, frame, 9, "frame")
				_box(Vector3(x, cy - 1.05, z + 0.04), Vector3(2.2, 0.16, 0.16), frame, false, "frame")
			"pointed":
				_box(Vector3(x, cy, z), Vector3(1.5, 2.6, 0.12), glass, true, "glass")
				_pointed(Vector3(x, cy - 0.9, z + 0.06), 0.85, 2.1, 0.16, frame, "frame")
			"tall":
				_box(Vector3(x, cy, z), Vector3(0.7, 3.2, 0.12), glass, true, "glass")
				_box(Vector3(x, cy, z + 0.06), Vector3(0.12, 3.3, 0.16), frame, false, "frame")
			"grid":
				_box(Vector3(x, cy, z), Vector3(2.4, 2.2, 0.1), glass, true, "glass")
				for k in range(3):
					_box(Vector3(x - 0.8 + k * 0.8, cy, z + 0.06), Vector3(0.09, 2.2, 0.14), frame, false, "frame")
				_box(Vector3(x, cy, z + 0.06), Vector3(2.4, 0.09, 0.14), frame, false, "frame")
			"ribbon":
				_box(Vector3(x, fy + h * 0.7, z), Vector3(3.0, 0.8, 0.12), glass, true, "glass")
			"lattice":
				_box(Vector3(x, cy, z), Vector3(1.8, 1.8, 0.1), glass, true, "glass")
				for k in range(-1, 2):
					_box(Vector3(x + k * 0.55, cy, z + 0.06), Vector3(0.08, 1.8, 0.14), frame, false, "frame")
					_box(Vector3(x, cy + k * 0.55, z + 0.06), Vector3(1.8, 0.08, 0.14), frame, false, "frame")
			_:
				_box(Vector3(x, cy, z), Vector3(1.6, 1.8, 0.12), glass, true, "glass")

## 入口构图：style 决定门廊/挑檐/柱式
func _portico(base: Vector3, w: float, d: float, h: float, P: Dictionary, style: String, door_x: float) -> void:
	var frame := str(P["frame"])
	var accent := str(P["accent"])
	var roof := str(P["roof"])
	var dx := clampf(door_x - base.x, -w * 0.4, w * 0.4)
	var p := base + Vector3(dx, 0, d * 0.5)
	match style:
		"colonnade":
			for i in range(5):
				var x := base.x - w * 0.4 + w * 0.8 * float(i) / 4.0
				if absf(x - door_x) < 1.85:
					continue
				_box(Vector3(x, base.y + 1.7, p.z + 2.6), Vector3(0.4, 3.4, 0.4), frame, true, "frame")
			_box(Vector3(base.x, base.y + 3.5, p.z + 2.0), Vector3(w * 0.85, 0.35, 5.2), roof, true, "roof", 1)
		"arched":
			_arch(p + Vector3(0, 1.6, 0.5), 1.9, 0.4, frame, 9, "frame")
			_box(p + Vector3(-1.9, 0.8, 0.5), Vector3(0.45, 1.6, 0.45), frame, true, "frame")
			_box(p + Vector3(1.9, 0.8, 0.5), Vector3(0.45, 1.6, 0.45), frame, true, "frame")
			_box(p + Vector3(0, 3.5, 1.6), Vector3(4.6, 0.3, 3.4), accent, true, "accent", 2)
		"canopy":
			_box(p + Vector3(0, 3.3, 1.3), Vector3(6.0, 0.28, 2.8), roof, true, "roof", 1)
			for s in [-1.0, 1.0]:
				_box(p + Vector3(s * 2.7, 1.6, 2.4), Vector3(0.22, 3.2, 0.22), accent, true, "accent")
		"gable":
			_box(p + Vector3(0, 3.6, 1.6), Vector3(5.4, 0.3, 3.6), roof, true, "roof", 1)
			_beam(p + Vector3(-2.7, 3.6, 1.6), p + Vector3(0, 4.8, 1.6), 0.22, frame, true, "frame", 2)
			_beam(p + Vector3(0, 4.8, 1.6), p + Vector3(2.7, 3.6, 1.6), 0.22, frame, true, "frame", 2)
		"steps":
			for i in range(4):
				_box(p + Vector3(0, 0.12 * float(i), 1.0 + float(i) * 0.6), Vector3(5.0, 0.24, 1.0), frame, true, "plinth_stone")
		_:
			_box(p + Vector3(0, 3.2, 0.9), Vector3(4.6, 0.28, 2.0), accent, true, "accent", 2)

## 室内主题：在原互动位置附近重建主题陈设，不覆盖原互动数据（全室内家具陈设补齐 Layer-2 防穿模且不弹相机）
func _interior(base: Vector3, w: float, d: float, h: float, P: Dictionary, kind: String) -> void:
	var accent := str(P["accent"])
	var frame := str(P["frame"])
	var wall := str(P["wall"])
	var y := base.y
	match kind:
		"cafe_bar", "bakery", "darkroom", "souvenir", "teahouse":
			_box(Vector3(base.x - w * 0.22, y + 0.6, base.z - d * 0.1), Vector3(w * 0.42, 1.2, 1.4), frame, true, "interior_wood", 2)
			for i in range(3):
				_box(Vector3(base.x + w * 0.12, y + 0.45, base.z - d * 0.25 + i * 1.8), Vector3(1.2, 0.9, 1.0), accent, true, "interior_cloth", 2)
			if restyle_enabled:
				_box(Vector3(base.x - w * 0.22, y + 1.55, base.z - d * 0.1), Vector3(0.46, 0.36, 0.46), accent, false, "lantern")
		"gallery", "herbarium", "record_wall", "workshop", "kiln", "atelier":
			for i in range(4):
				_box(Vector3(base.x - w * 0.32 + i * (w * 0.2), y + 1.5, base.z - d * 0.34), Vector3(1.6, 2.2, 0.22), wall, true, "interior_wood", 2)
				_box(Vector3(base.x - w * 0.32 + i * (w * 0.2), y + 1.5, base.z - d * 0.34 + 0.14), Vector3(1.2, 1.6, 0.1), accent, false, "interior_cloth")
			if restyle_enabled:
				_box(Vector3(base.x, y + minf(2.6, h * 0.72), base.z - d * 0.12), Vector3(0.60, 0.32, 0.60), accent, false, "lantern")
		"cinema", "theatre", "musicbox", "studio":
			for i in range(4):
				for j in range(2):
					_box(Vector3(base.x - w * 0.28 + i * 2.0, y + 0.45, base.z - d * 0.28 + j * 1.6), Vector3(1.5, 0.9, 1.0), accent, true, "interior_cloth", 2)
			_box(Vector3(base.x, y + 0.5, base.z + d * 0.3), Vector3(w * 0.6, 1.0, 1.2), frame, true, "interior_wood", 2)
			if restyle_enabled:
				_box(Vector3(base.x, y + minf(2.6, h * 0.72), base.z), Vector3(0.75, 0.32, 0.75), accent, false, "lantern")
		"fireplace":
			_box(Vector3(base.x - w * 0.3, y + 1.1, base.z - d * 0.3), Vector3(2.2, 2.2, 1.0), frame, true, "plinth_stone", 2)
			_box(Vector3(base.x - w * 0.3, y + 1.0, base.z - d * 0.3 + 0.55), Vector3(1.2, 1.2, 0.14), accent, false, "lantern")
		"belvedere", "telescope", "flower_beds":
			for i in range(5):
				_box(Vector3(base.x - w * 0.36 + i * (w * 0.18), y + 0.45, base.z + d * 0.22), Vector3(1.4, 0.9, 1.2), accent, true, "interior_cloth", 2)
			if restyle_enabled:
				_box(Vector3(base.x, y + minf(2.5, h * 0.70), base.z + d * 0.12), Vector3(0.48, 0.34, 0.48), accent, false, "lantern")
		_:
			_box(Vector3(base.x, y + 0.6, base.z - d * 0.18), Vector3(w * 0.3, 1.2, 1.4), frame, true, "interior_wood", 2)
			if restyle_enabled:
				_box(Vector3(base.x, y + 1.55, base.z - d * 0.18), Vector3(0.46, 0.36, 0.46), accent, false, "lantern")

# ---------------------------------------------------------------- 主轮廓

func _gable(base: Vector3, w: float, d: float, h: float, rise: float, P: Dictionary, upturned: bool = false) -> void:
	var roof := str(P["roof"])
	var frame := str(P["frame"])
	var wall := str(P["wall"])
	var slope := atan2(rise, d * 0.5)
	var span := (d * 0.5) / cos(slope) + 0.6
	# Godot right-handed +X axis: -slope lifts +Z (ridge) for north slope; +slope lifts -Z (ridge) for south slope
	_slab(base + Vector3(0, h + rise * 0.5, -d * 0.25), Vector3(w + 2.8, 0.34, span + 1.2), roof, -slope, true, "roof", roof, "roof_trim", Vector3.RIGHT, 1)
	_slab(base + Vector3(0, h + rise * 0.5, d * 0.25), Vector3(w + 2.8, 0.34, span + 1.2), roof, slope, true, "roof", roof, "roof_trim", Vector3.RIGHT, 1)
	_box(base + Vector3(0, h + rise, 0), Vector3(w + 1.4, 0.24, 0.4), frame, true, "roof_trim", 1)
	# Closed triangular gable end walls beneath the sloped roof planes
	var hz := maxf(0.4, d * 0.5 - 0.15)
	var apex_y := h + rise - 0.08
	for sx in [-1.0, 1.0]:
		var gx := float(sx) * (w * 0.5 - 0.12)
		var x0 := gx - 0.16
		var x1 := gx + 0.16
		var pn0 := base + Vector3(x0, h - 0.1, -hz)
		var ps0 := base + Vector3(x0, h - 0.1, hz)
		var pt0 := base + Vector3(x0, apex_y, 0.0)
		var pn1 := base + Vector3(x1, h - 0.1, -hz)
		var ps1 := base + Vector3(x1, h - 0.1, hz)
		var pt1 := base + Vector3(x1, apex_y, 0.0)
		mb.begin(_key(wall, "wall"))
		mb.add_tri(pn1, ps1, pt1)
		mb.add_tri(pn0, pt0, ps0)
		mb.add_quad(pn0, pn1, pt1, pt0)
		mb.add_quad(ps1, ps0, pt0, pt1)
		bodies.append({"convex_points": PackedVector3Array([pn0, ps0, pt0, pn1, ps1, pt1]), "layer": 1})
	if upturned:
		for sx in [-1.0,1.0]:
			for sz in [-1.0,1.0]:
				var corner := base+Vector3(sx*(w*0.5+1.2),h-0.5,sz*(d*0.5+0.6))
				for i in range(4):
					var t0 := float(i)/4.0
					var t1 := float(i+1)/4.0
					var a := corner+Vector3(sx*1.1*t0,0.75*t0*t0,sz*0.65*t0)
					var b := corner+Vector3(sx*1.1*t1,0.75*t1*t1,sz*0.65*t1)
					_beam(a,b,0.18,roof,true,"roof_trim",2)

func _flat(base: Vector3, w: float, d: float, h: float, P: Dictionary) -> void:
	var roof := str(P["roof"])
	var frame := str(P["frame"])
	_box(base + Vector3(0, h + 0.15, 0), Vector3(w + 2.6, 0.34, d + 2.6), roof, true, "roof", 1)
	for s in [-1.0, 1.0]:
		_box(base + Vector3(s * w * 0.5, h + 0.7, 0), Vector3(0.3, 1.1, d + 2.6), frame, true, "roof_trim", 2)
		_box(base + Vector3(0, h + 0.7, s * d * 0.5), Vector3(w + 2.6, 1.1, 0.3), frame, true, "roof_trim", 2)

func _saw(base: Vector3, w: float, d: float, h: float, P: Dictionary, count: int) -> void:
	var roof := str(P["roof"])
	var glass := str(P["glass"])
	var step := d / float(count)
	for i in range(count):
		# 相对偏移（不能带 base.z，否则与 base 相加会翻倍）
		var dz := -d * 0.5 + step * (float(i) + 0.5)
		_slab(base + Vector3(0, h + 0.6, dz - step * 0.25), Vector3(w, 0.22, step * 1.05), roof, -0.42, true, "roof", roof, "roof_trim", Vector3.RIGHT, 1)
		_box(base + Vector3(0, h + 0.35, dz + step * 0.34), Vector3(w, 0.9, 0.12), glass, true, "glass", 2)
		_box(base + Vector3(0, h - 0.12, dz + step * 0.28), Vector3(w, 0.22, step * 0.34), roof, true, "roof", 1)

func _spire(base: Vector3, h: float, r: float, P: Dictionary, levels: int = 7) -> void:
	var wall := str(P["wall"])
	var roof := str(P["roof"])
	var accent := str(P["accent"])
	# 实体塔身，保证远景可辨
	_box(base + Vector3(0, h * 0.5, 0), Vector3(r * 1.7, h, r * 1.7), wall, true, "wall", 1)
	for i in range(levels):
		var t := float(i) / float(levels)
		var rr := r * (1.0 - t * 0.86)
		_dome_band(base, rr, h + t * r * 2.6, roof, 8, 0.6, "roof", true, 1)
	_box(base + Vector3(0, h + r * 2.6, 0), Vector3(0.5, 1.8, 0.5), accent, true, "accent", 2)

func _dome(base: Vector3, h: float, r: float, P: Dictionary) -> void:
	var roof := str(P["roof"])
	var accent := str(P["accent"])
	for i in range(6):
		var t := float(i) / 6.0
		var rr := r * sqrt(maxf(0.05, 1.0 - t * t))
		_dome_band(base, rr, h + t * r * 0.85, roof, 14, 0.45, "roof", true, 1)
	mb.begin(_key(roof, "roof"))
	var disc_ctr := base + Vector3(0, h + r * 0.85, 0)
	mb.disc(disc_ctr, r * 0.56, 0.45, 14)
	var disc_pts := PackedVector3Array()
	var disc_r := maxf(r * 0.58, r * 0.553)
	for di in range(14):
		var da := TAU * float(di) / 14.0
		disc_pts.append(disc_ctr + Vector3(cos(da) * disc_r, -0.225, sin(da) * disc_r))
		disc_pts.append(disc_ctr + Vector3(cos(da) * disc_r, 0.225, sin(da) * disc_r))
	bodies.append({"convex_points": disc_pts, "layer": 1})
	_box(base + Vector3(0, h + r * 0.9, 0), Vector3(0.4, 1.2, 0.4), accent, true, "accent", 2)

# ---------------------------------------------------------------- 逐栋绘制

func _draw(cfg: Dictionary) -> void:
	var id := str(cfg["id"])
	var c := _v(cfg["center"])
	var w := float(cfg["w"]); var d := float(cfg["d"]); var h := float(cfg["h"])
	var fy := float(cfg["floor_y"])
	var P: Dictionary = cfg["palette"]
	var arch := str(cfg["archetype"])
	mb = MeshLib.new()
	bodies = []
	palette_glass = str(P["glass"])
	var root := Node3D.new()
	root.name = "Theme_" + id
	container.add_child(root)
	# 外壳外扩 1.4m、抬高 0.6m，把原建筑整体罩住：主轮廓由新屋顶决定，
	# 正面做深门廊，玩家穿过门廊进入原入口，原楼面与互动完全保留。
	w += 2.8
	d += 2.8
	h += 2.0
	var base := Vector3(c.x, fy, c.z)
	var door_x := c.x
	if cfg.get("door") != null:
		door_x = float(cfg["door"][0])
	_door_x = door_x
	var wall := str(P["wall"]); var roof := str(P["roof"])
	var frame := str(P["frame"]); var accent := str(P["accent"]); var glass := str(P["glass"])

	# 楼板（提供可站立碰撞）
	_box(base + Vector3(0, 0.06, 0), Vector3(w - 0.5, 0.24, d - 0.5), frame, true, "floor")
	_front_openings.clear()

	match arch:
		"arcade":
			_flat(base + Vector3(0, -1.0, 0), w, d, h - 1.0, P)
			for i in range(6):
				var x := base.x - w * 0.42 + w * 0.84 * float(i) / 5.0
				_box(Vector3(x, fy + 1.6, base.z + d * 0.5 + 2.2), Vector3(0.42, 3.2, 0.42), wall, true, "frame")
				_arch(Vector3(x + w * 0.084, fy + 3.2, base.z + d * 0.5 + 2.2), w * 0.084, 0.22, accent, 6, "accent")
			_box(Vector3(base.x, fy + 3.6, base.z + d * 0.5 + 1.6), Vector3(w * 0.95, 0.32, 5.0), roof, true, "roof", 1)
			_windows(base, w, d, h, P, "round")
			_portico(base, w, d, h, P, "canopy", door_x)
		"jazz":
			_saw(base, w, d, h, P, 3)
			for i in range(7):
				_box(Vector3(base.x - w * 0.44 + i * (w * 0.145), fy + h * 0.55, base.z + d * 0.5 + 0.16), Vector3(0.18, h * 0.8, 0.18), accent, false, "accent")
			_arch(Vector3(door_x, fy + 1.9, base.z + d * 0.5 + 0.4), 2.1, 0.35, frame, 9, "frame")
			_windows(base, w, d, h, P, "ribbon")
			_portico(base, w, d, h, P, "canopy", door_x)
		"greenhouse":
			_slab(base + Vector3(-w * 0.25, h + 1.22, 0), Vector3(w * 0.56, 0.10, d + 0.6), glass, 0.48, true, "glass", frame, "frame", Vector3.BACK, 2)
			_slab(base + Vector3(w * 0.25, h + 1.22, 0), Vector3(w * 0.56, 0.10, d + 0.6), glass, -0.48, true, "glass", frame, "frame", Vector3.BACK, 2)
			_slab(base + Vector3(-w * 0.25, h + 1.32, 0), Vector3(w * 0.6, 0.2, d + 1.0), frame, 0.48, true, "frame", frame, "frame", Vector3.BACK, 2)
			_slab(base + Vector3(w * 0.25, h + 1.32, 0), Vector3(w * 0.6, 0.2, d + 1.0), frame, -0.48, true, "frame", frame, "frame", Vector3.BACK, 2)
			for i in range(5):
				_box(Vector3(base.x - w * 0.4 + i * (w * 0.2), fy + h * 0.6, base.z + d * 0.5 + 0.2), Vector3(0.16, h, 0.16), frame, false, "frame")
			_windows(base, w, d, h, P, "grid")
			_portico(base, w, d, h, P, "arched", door_x)
		"gothic":
			_box(base + Vector3(0, h + 0.12, 0), Vector3(w + 0.6, 0.36, d + 0.6), roof, true, "roof", 1)
			var th := h * 1.55
			_pointed(base + Vector3(0, h, d * 0.5 + 0.3), w * 0.42, th - h, 0.5, roof, "roof_trim")
			_spire(base + Vector3(-w * 0.34, 0, 0), h, 2.4, P, 6)
			_spire(base + Vector3(w * 0.34, 0, 0), h, 2.4, P, 6)
			for i in range(4):
				_box(Vector3(base.x - w * 0.45 + i * (w * 0.3), fy + h * 0.6, base.z + d * 0.5 + 0.8), Vector3(0.8, h * 1.2, 1.6), wall, true, "wall")
			_windows(base, w, d, h, P, "pointed")
			_portico(base, w, d, h, P, "arched", door_x)
		"artdeco":
			for i in range(3):
				var s := 1.0 - float(i) * 0.22
				_box(base + Vector3(0, h + 0.5 + float(i) * 1.5, 0), Vector3(w * s, 1.5, d * s), wall, true, "wall", 1)
				_box(base + Vector3(0, h + 1.3 + float(i) * 1.5, 0), Vector3(w * s + 0.5, 0.24, d * s + 0.5), accent, true, "accent", 2)
			for i in range(9):
				_box(Vector3(base.x - w * 0.42 + i * (w * 0.105), fy + h * 0.6, base.z + d * 0.5 + 0.2), Vector3(0.16, h * 0.9, 0.18), accent, false, "accent")
			_windows(base, w, d, h, P, "tall")
			_portico(base, w, d, h, P, "canopy", door_x)
		"folded":
			_saw(base, w, d, h, P, 5)
			for i in range(6):
				_box(Vector3(base.x - w * 0.42 + i * (w * 0.17), fy + h * 0.55, base.z - d * 0.5 - 0.2), Vector3(0.2, h * 0.9, 0.2), frame, false, "frame")
			_windows(base, w, d, h, P, "ribbon")
			_portico(base, w, d, h, P, "canopy", door_x)
		"guitar":
			_box(base + Vector3(-w * 0.18, h * 0.72, 0), Vector3(w * 0.52, h * 0.55, d * 0.82), wall, true, "wall")
			_box(base + Vector3(w * 0.24, h * 0.58, 0), Vector3(w * 0.42, h * 0.42, d * 0.68), wall, true, "wall")
			_flat(base, w, d, h, P)
			for i in range(5):
				_beam(base + Vector3(-w * 0.42, 0.5 + i * 0.7, d * 0.5 + 0.3),
					  base + Vector3(w * 0.42, 0.5 + i * 0.7, d * 0.5 + 0.3), 0.06, accent, false, "accent")
			_windows(base, w, d, h, P, "round")
			_portico(base, w, d, h, P, "arched", door_x)
		"baroque":
			_box(base + Vector3(0, h - 0.08, 0), Vector3(w + 0.8, 0.32, d + 0.8), roof, true, "roof", 1)
			_dome(base + Vector3(0, h, 0), 0.0, w * 0.36, P)
			for i in range(6):
				var x := base.x - w * 0.42 + i * (w * 0.168)
				_box(Vector3(x, fy + h * 0.55, base.z + d * 0.5 + 0.7), Vector3(0.55, h * 1.05, 0.55), wall, true, "wall")
			_arch(Vector3(door_x, fy + 2.0, base.z + d * 0.5 + 1.2), 2.6, 0.5, accent, 9, "accent")
			_windows(base, w, d, h, P, "round")
			_portico(base, w, d, h, P, "colonnade", door_x)
		"jiangnan":
			_gable(base, w, d, h, 1.7, P, true)
			_box(base + Vector3(0, h * 0.6, d * 0.5 + 0.8), Vector3(w * 0.9, 0.24, 2.0), frame, true, "frame", 2)
			for i in range(4):
				_box(Vector3(base.x - w * 0.36 + i * (w * 0.24), fy + h * 0.3, base.z + d * 0.5 + 1.7), Vector3(0.2, h * 0.6, 0.2), frame, true, "frame")
			for s in [-1.0, 1.0]:
				_box(base + Vector3(s * w * 0.5, h + 0.9, 0), Vector3(0.5, 1.8, d + 0.8), wall, true, "wall", 1)
			_windows(base, w, d, h, P, "lattice")
			_portico(base, w, d, h, P, "gable", door_x)
		"tudor":
			_gable(base, w, d, h, 3.2, P)
			for i in range(4):
				var x := base.x - w * 0.4 + i * (w * 0.26)
				_box(Vector3(x, fy + h * 0.5, base.z + d * 0.5 + 0.22), Vector3(0.28, h, 0.3), frame, false, "frame")
				# x 已是绝对坐标，不能再加 base.x
				_beam(Vector3(x - w * 0.13, fy + 0.3, base.z + d * 0.5 + 0.24),
					  Vector3(x + w * 0.13, fy + h * 0.75, base.z + d * 0.5 + 0.24), 0.22, frame, false, "frame")
			_box(base + Vector3(w * 0.3, h + 2.6, -d * 0.2), Vector3(1.2, 3.4, 1.2), accent, true, "plinth_stone")
			_windows(base, w, d, h, P, "lattice")
			_portico(base, w, d, h, P, "gable", door_x)
		"nordic":
			_slab(base + Vector3(0, h + 1.5, 0), Vector3(w + 1.0, 0.3, d + 1.0), roof, -0.42, true, "roof", roof, "roof_trim", Vector3.RIGHT, 1)
			_box(base + Vector3(-w * 0.3, h + 2.4, -d * 0.15), Vector3(w * 0.35, 1.8, d * 0.6), glass, true, "glass", 2)
			for i in range(5):
				_box(Vector3(base.x - w * 0.4 + i * (w * 0.2), fy + h * 0.55, base.z + d * 0.5 + 0.2), Vector3(0.18, h, 0.2), frame, false, "frame")
			_windows(base, w, d, h, P, "tall")
			_portico(base, w, d, h, P, "gable", door_x)
		"alpine":
			_gable(base, w * 0.94, d, h, 2.0, P)
			_box(base + Vector3(0, h + 0.3, d * 0.5 + 1.4), Vector3(w + 2.6, 0.3, 3.6), roof, true, "roof", 1)
			for i in range(7):
				_box(Vector3(base.x - w * 0.44 + i * (w * 0.146), fy + h * 0.42, base.z + d * 0.5 + 2.4), Vector3(0.22, 1.0, 0.22), frame, false, "frame")
			_box(base + Vector3(0, 0.35, 0), Vector3(w + 0.6, 0.7, d + 0.6), frame, true, "stone")
			_windows(base, w, d, h, P, "grid")
			_portico(base, w, d, h, P, "steps", door_x)
		"research":
			_slab(base + Vector3(-w * 0.22, h + 0.9, 0), Vector3(w * 0.62, 0.22, d + 1.0), glass, 0.45, true, "glass", frame, "frame", Vector3.BACK, 2)
			_flat(base + Vector3(w * 0.28, 0, 0), w * 0.42, d, h, P)
			_box(base + Vector3(0, 1.0, d * 0.5 + 2.2), Vector3(w * 0.9, 0.24, 4.0), frame, true, "floor")
			for i in range(5):
				_box(Vector3(base.x - w * 0.4 + i * (w * 0.2), fy + 1.7, base.z + d * 0.5 + 4.0), Vector3(0.16, 1.4, 0.16), frame, false, "frame")
			_windows(base, w, d, h, P, "grid")
			_portico(base, w, d, h, P, "canopy", door_x)
		"toytheatre":
			_dome(base + Vector3(-w * 0.3, h, 0), 0.0, 2.6, P)
			_box(base + Vector3(-w * 0.25, h + 0.15, 0), Vector3(w * 0.5, 0.34, d + 2.6), roof, true, "roof", 1)
			_flat(base + Vector3(w * 0.2, 0, 0), w * 0.5, d, h, P)
			for i in range(3):
				_dome_band(base + Vector3(w * 0.26, 0, d * 0.5 + 0.3), 0.9 + float(i) * 0.35, 1.2 + float(i) * 0.9, accent, 10, 0.45, "accent")
			_windows(base, w, d, h, P, "round")
			_portico(base, w, d, h, P, "arched", door_x)
		"brick":
			_saw(base, w, d, h, P, 4)
			_box(base + Vector3(0, 0.4, 0), Vector3(w + 0.4, 0.8, d + 0.4), frame, true, "stone")
			_box(base + Vector3(door_x - base.x, 1.7, d * 0.5 + 1.0), Vector3(3.6, 3.4, 2.0), glass, false, "glass")
			_windows(base, w, d, h, P, "grid")
			_portico(base, w, d, h, P, "canopy", door_x)
		"cliff":
			for i in range(3):
				var s := 1.0 - float(i) * 0.18
				_box(base + Vector3(0, 0.6 + float(i) * 1.5, 0), Vector3(w * s, 1.5, d * s), wall, true, "wall")
				_box(base + Vector3(0, 1.4 + float(i) * 1.5, 0), Vector3(w * s + 0.4, 0.22, d * s + 0.4), accent, true, "accent", 2)
			_flat(base, w, d, h, P)
			_box(base + Vector3(w * 0.32, h + 2.0, -d * 0.25), Vector3(1.4, 3.2, 1.4), frame, true, "plinth_stone")
			_windows(base, w, d, h, P, "lattice")
			_portico(base, w, d, h, P, "steps", door_x)
		"courtyard":
			_gable(base, w, d, h, 1.5, P, true)
			_box(base + Vector3(0, 1.0, d * 0.5 + 3.0), Vector3(w * 0.8, 0.3, 6.0), frame, true, "floor")
			for s in [-1.0, 1.0]:
				_box(base + Vector3(s * w * 0.36, 1.8, d * 0.5 + 3.0), Vector3(0.3, 1.6, 6.0), wall, true, "wall", 1)
			_windows(base, w, d, h, P, "lattice")
			_portico(base, w, d, h, P, "gable", door_x)
		"terrace":
			_flat(base, w, d, h, P)
			for i in range(2):
				_box(base + Vector3(0, 0.4 + float(i) * 2.0, d * 0.5 + float(i) * 3.0), Vector3(w + float(i) * 1.5, 0.3, 4.0), frame, true, "plinth_stone")
			for i in range(5):
				_arch(base + Vector3(-w * 0.4 + i * (w * 0.2), 4.2, d * 0.5 + 0.4), w * 0.1, 0.24, wall, 9, "frame")
			_windows(base, w, d, h, P, "round")
			_portico(base, w, d, h, P, "colonnade", door_x)
		"tang":
			_gable(base, w, d, h, 1.4, P, true)
			_box(base + Vector3(0, h + 0.25, 0), Vector3(w + 4.0, 0.35, d + 4.0), roof, true, "roof", 1)
			for s in [-1.0, 1.0]:
				for t in [-1.0, 1.0]:
					_box(base + Vector3(s * (w * 0.5 + 1.4), h * 0.5, t * (d * 0.5 + 1.4)), Vector3(0.5, h, 0.5), frame, true, "frame")
			_box(base + Vector3(0, 0.25, 0), Vector3(w + 5.0, 0.5, d + 5.0), frame, true, "stone")
			_windows(base, w, d, h, P, "lattice")
			_portico(base, w, d, h, P, "colonnade", door_x)
		"observatory":
			_box(base + Vector3(0, 1.0, 0), Vector3(w + 2.0, 2.0, d + 2.0), frame, true, "stone")
			var tower_h := h * 1.8
			_box(base + Vector3(0, tower_h * 0.5, 0), Vector3(w * 0.52, tower_h, d * 0.52), wall, true, "wall")
			for i in range(5):
				_dome_band(base, w * 0.42 + 0.6, tower_h - 1.0 + float(i) * 0.25, accent, 14, 0.45, "accent", true, 2)
			_dome(base + Vector3(0, tower_h, 0), 0.0, 3.4, P)
			for i in range(4):
				_box(Vector3(base.x - w * 0.18 + i * (w * 0.12), fy + tower_h * 0.6, base.z + d * 0.26 + 0.2), Vector3(0.5, tower_h * 0.5, 0.12), glass, false, "glass")
			_windows(base, w, d, h, P, "tall")
			_portico(base, w, d, h, P, "steps", door_x)
		_:
			_gable(base, w, d, h, 1.6, P)
			_windows(base, w, d, h, P, "grid")

	_interior(base, w, d, h, P, str(cfg["interior"]))
	_text(id, base + Vector3(0, 3.4, d * 0.5 + 0.45), 0.14, accent)
	_walls(base, w, d, h, P, door_x)
	_commit(root, id)

func _resolve_key_material(id: String, ks: String) -> Material:
	var sep := ks.rfind("_")
	var role := ks.substr(2, sep - 2) if (ks.begins_with("S_") and sep > 2) else "wall"
	var hex := ks.substr(sep + 1) if sep >= 0 else ks.substr(2)
	var style: Dictionary = BUILDING_STYLES.get(id, DEFAULT_STYLE)
	if not restyle_enabled:
		var m := StandardMaterial3D.new()
		var col := Color.from_string("#" + hex, Color(0.8, 0.8, 0.8))
		if role == "glass":
			col.a = 0.32
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.1
		else:
			m.roughness = 0.88
		m.albedo_color = col
		return m
	if role == "glass":
		var preset_id := str(style.get("glass", DEFAULT_STYLE["glass"]))
		return MCTex.get_cached_glass_mat(preset_id, GLASS_PRESETS.get(preset_id, GLASS_PRESETS[DEFAULT_STYLE["glass"]]))
	var preset_id := str(style.get(role, DEFAULT_STYLE.get(role, DEFAULT_STYLE["wall"])))
	return MCTex.get_cached_arch_mat(preset_id, ARCH_PRESETS.get(preset_id, ARCH_PRESETS[DEFAULT_STYLE["wall"]]))


func _attach_bodies(root: Node3D, id: String, body_list: Array) -> void:
	if body_list.is_empty():
		return
	var col_struct := StaticBody3D.new()
	col_struct.name = "ThemeCollider_" + id
	col_struct.collision_layer = 1
	col_struct.collision_mask = 0
	var col_decor := StaticBody3D.new()
	col_decor.name = "ThemeColliderDecor_" + id
	col_decor.collision_layer = 2
	col_decor.collision_mask = 0
	var struct_cnt := 0
	var decor_cnt := 0
	for b_raw in body_list:
		var bd := b_raw as Dictionary
		var layer_idx := int(bd.get("layer", 1))
		var target_body := col_decor if layer_idx == 2 else col_struct
		var cs := CollisionShape3D.new()
		if bd.has("convex_points"):
			var csh := ConvexPolygonShape3D.new()
			csh.points = bd["convex_points"] as PackedVector3Array
			cs.shape = csh
		else:
			var sh := BoxShape3D.new()
			sh.size = bd["size"] as Vector3
			cs.shape = sh
			cs.transform = bd.get("xf", Transform3D(Basis.IDENTITY, bd.get("pos", Vector3.ZERO))) as Transform3D
		target_body.add_child(cs)
		if layer_idx == 2:
			decor_cnt += 1
		else:
			struct_cnt += 1
	if struct_cnt > 0:
		root.add_child(col_struct)
	else:
		col_struct.free()
	if decor_cnt > 0:
		root.add_child(col_decor)
	else:
		col_decor.free()


func flush_all() -> void:
	if _pending_entries.is_empty():
		return
	for ed in _pending_entries:
		_spawn_from_cache(ed)
	_pending_entries.clear()


func _process(_delta: float) -> void:
	if _pending_entries.is_empty():
		return
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D):
		return
	if layer != null and layer.player != null:
		var pv: Vector3 = (layer.player as CharacterBody3D).velocity
		if pv.x * pv.x + pv.z * pv.z > 0.25:
			return
	var ed: Dictionary = _pending_entries.pop_front()
	_spawn_from_cache(ed)


func _spawn_from_cache(entry: Dictionary) -> void:
	var id := str(entry.get("id", ""))
	if id.is_empty():
		return
	var root := Node3D.new()
	root.name = "Theme_" + id
	container.add_child(root)
	var mesh := ArrayMesh.new()
	var surf_list: Array = entry.get("surfaces", [])
	for s_raw in surf_list:
		var sd := s_raw as Dictionary
		var arrays: Array = sd.get("arrays", [])
		var ks := str(sd.get("key", ""))
		if arrays.is_empty():
			continue
		var sidx := mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(sidx, _resolve_key_material(id, ks))
	var mi := MeshInstance3D.new()
	mi.name = "Facade_" + id
	mi.mesh = mesh
	mi.visibility_range_end = 1050.0
	mi.visibility_range_end_margin = 50.0
	root.add_child(mi)
	var body_list: Array = entry.get("bodies", [])
	_attach_bodies(root, id, body_list)
	var lbl: Variant = entry.get("label", {})
	if lbl is Dictionary and not (lbl as Dictionary).is_empty():
		var ld := lbl as Dictionary
		_spawn_label(str(ld.get("words", id)), ld.get("pos", Vector3.ZERO) as Vector3, str(ld.get("col", "ffffff")))
	built.append(id)


func _commit(root: Node3D, id: String) -> void:
	var mats := {}
	var keys: Array = mb.groups.keys()
	for k in keys:
		var ks := str(k)
		mats[k] = _resolve_key_material(id, ks)
	var mesh: ArrayMesh = mb.build(mats)
	if _recording_cache:
		var surf_recs: Array = []
		var mat_to_key := {}
		for k in keys:
			mat_to_key[mats[k]] = str(k)
		for si in range(mesh.get_surface_count()):
			var smat := mesh.surface_get_material(si)
			surf_recs.append({
				"key": str(mat_to_key.get(smat, "")),
				"arrays": mesh.surface_get_arrays(si),
			})
		_cache_entries.append({
			"id": id,
			"surfaces": surf_recs,
			"bodies": bodies.duplicate(true),
			"label": _pending_label.duplicate(true),
		})
	_pending_label.clear()
	var mi := MeshInstance3D.new()
	mi.name = "Facade_" + id
	mi.mesh = mesh
	mi.visibility_range_end = 1050.0
	mi.visibility_range_end_margin = 50.0
	root.add_child(mi)
	_attach_bodies(root, id, bodies)
