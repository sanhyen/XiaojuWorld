#!/usr/bin/env python3
"""
Curate and convert Yuushya Townscape (CC BY-NC-SA 4.0) textures and block models
into Godot-ready PNG textures and a single multi-node GLB kit for XiaojuWorld.
"""

import json
import math
import os
import shutil
import struct
from io import BytesIO
from PIL import Image

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
YUUSHYA_ASSETS = os.path.join(
    REPO_ROOT, "renewal", "work", "yuushya_repo", "common", "src", "main", "resources", "assets", "yuushya"
)
VANILLA_ASSETS = os.path.join(REPO_ROOT, "renewal", "project", "assets", "minecraft_26_3")
OUT_DIR = os.path.join(REPO_ROOT, "renewal", "project", "assets", "yuushya")
OUT_TEX_DIR = os.path.join(OUT_DIR, "textures")
OUT_GLB = os.path.join(OUT_DIR, "yuushya_props_kit.glb")

# Curated seamless textures for MCTex / HaienMats / ThemeBuildings
CURATED_TEXTURES = {
    "grass_natural.png": "block_/grass.png",
    "japanese_wall.png": "block_/japanese_wall.png",
    "pale_bricks.png": "block_/pale_bricks.png",
    "red_bricks.png": "block_/red_bricks.png",
    "black_bricks.png": "block_/black_bricks.png",
    "framed_bricks.png": "block_/framed_bricks.png",
    "embbed_marble_bricks.png": "block_/embbed_marble_bricks.png",
    "embbed_stone_bricks.png": "block_/embbed_stone_bricks.png",
    "columned_sandstone.png": "block_/columned_sandstone.png",
    "crate.png": "block_/crate.png",
    "tatami.png": "block_/tatami.png",
    "roof_top.png": "block/roof_top.png",
    "smooth_sandstone.png": "block/smooth_sandstone.png",
    "birch_planks_warm.png": "block/birch_planks_.png",
    "acacia_planks_dark.png": "block/acacia_planks_.png",
    "brick_sl.png": "block/bricksl.png",
    "sakura_leaves.png": "block/sakura.png",
    "wisteria_leaves.png": "block/wisteria.png",
    "frame_white_outer.png": "block/frame_white_outer.png",
    "frame_white_inner.png": "block/frame_white_inner.png",
    "cream_plaster.png": "0extra_building_block/concrete/cream_concrete.png",
    "white_plaster.png": "0extra_building_block/concrete/white_concrete.png",
    "mink_plaster.png": "0extra_building_block/concrete/mink_concrete.png",
    "light_blue_plaster.png": "0extra_building_block/concrete/light_blue_concrete.png",
    "pink_plaster.png": "0extra_building_block/concrete/pink_concrete.png",
    "floor_oak.png": "0extra_building_block/floor/oak.png",
    "floor_stone_tile.png": "0extra_building_block/floor/stone_glazed_terracotta.png",
    "gray_fabric.png": "0extra_building_block/wool/gray_couch.png",
    "blue_meta_roof.png": "0extra_building_block/blue_meta_roof.png",
    "classical_frame.png": "0extra_building_block/classical_frame.png",
    "classical_frame_elaborate.png": "0extra_building_block/classical_frame_elaborate.png",
    "classical_frame_pattern.png": "0extra_building_block/classical_frame_pattern.png",
    "big_plank.png": "0extra_building_block/big_plank.png",
    "lamp_warm.png": "0extra_building_material/preview/lamp.png",
    "lamp_soft.png": "0extra_building_material/preview/lamp_g.png",
    "lamp_lantern.png": "0extra_building_material/preview/lamp_gs.png",
    "awning_coral.png": "0extra_building_material/preview/rainshed/110.png",
    # v20 V2 Coastal Unified Palette Textures
    "pale_stone.png": "block/pale_stone.png",
    "stone_bricks_warm.png": "block/stone_bricks.png",
    "mossy_stone_bricks.png": "block/mossy_stone_bricks1.png",
    "dark_bricks.png": "block/dark_bricks.png",
    "scarlet_tiles.png": "block/scarlet_tiles.png",
    "park_tile.png": "block/park_tile.png",
    "roof_slate.png": "block/roof.png",
    "cut_sandstone.png": "0extra_building_block/cut_sandstone.png",
    "gray_tiles.png": "0extra_building_block/gray_tiles.png",
    "stone_material.png": "0extra_building_block/stone_material.png",
    "stripped_oak_planks.png": "0extra_building_block/stripped_oak_planks.png",
    "stripped_dark_oak.png": "0extra_building_block/stripped_dark_oak_planks.png",
    "oak_planks_warm.png": "block/oak_planks_.png",
    "spruce_planks_warm.png": "block/spruce_planks.png",
    "tile_verdigris.png": "block/tile_0.png",
    "tile_sand_warm.png": "block/tile_2.png",
}

# Curated 3D props: node_name -> model path relative to yuushya/models/
CURATED_MODELS = {
    "street_lamp_modern": "extra_building_material/street_lamp_0.json",
    "street_lamp_park": "extra_building_material/street_light.json",
    "medieval_street_light": "extra_building_material/euro_style/medieval_street_light.json",
    "medieval_lamp_post": "extra_building_material/euro_style/medieval_lamp_post.json",
    "oriental_lantern": "extra_building_material/oriental_lantern.json",
    "goth_lantern": "extra_building_material/oriental_lantern_.json",
    "bench_wood": "extra_building_material/chair/bandeng1.json",
    "bench_wood_alt": "extra_building_material/chair/bandeng2.json",
    "chair_birch": "extra_building_material/chair/chair2.json",
    "chair_oak": "extra_building_material/chair/chairoak.json",
    "chair_cafe": "extra_building_material/chair/chair1.json",
    "table_oak": "extra_building_material/table/oak.json",
    "table_marble": "extra_building_material/table/marble.json",
    "table_birch": "extra_building_material/table/birch.json",
    "umbrella_blue": "extra_building_material/umbrella_blue.json",
    "umbrella_orange": "extra_building_material/umbrella_orange.json",
    "umbrella_red": "extra_building_material/umbrella_red.json",
    "umbrella_pole": "extra_building_material/umbrella_pole.json",
    "rain_shed_stripe": "extra_building_material/rain_shed/rain_shed_0.json",
    "rain_shed_blue": "extra_building_material/rain_shed/rain_shed_2.json",
    "rain_shed_mint": "extra_building_material/rain_shed/rain_shed_4.json",
    "window_white": "extra_building_material/windows_white.json",
    "window_oak": "extra_building_material/windows_oak.json",
    "vending_drink": "extra_building_material/vending_0.json",
    "vending_blue": "extra_building_material/vending_machine_blue_h.json",
    "vending_red": "extra_building_material/vending_machine_red_h.json",
    "shelf_drinks": "extra_building_material/grocery/shelf_drinks.json",
    "shelf_candy": "extra_building_material/grocery/shelf_candy.json",
    "shelf_books": "extra_building_material/grocery/shelf_books.json",
    "display_cabinet": "extra_building_material/display_cabinet_none.json",
    "coffee_machine": "extra_building_material/coffee_machine.json",
    "ac_unit": "extra_building_material/airc.json",
    "ac_unit_alt": "extra_building_material/airc2.json",
    "dustbin": "extra_building_material/dustbin1.json",
    "crate_wood": "extra_building_material/crate.json",
    "bicycle_classic": "extra_building_material/bicycle190.json",
    "potted_allium": "extra_building_material/flower_pot/potted_allium.json",
    "potted_cornflower": "extra_building_material/flower_pot/potted_cornflower.json",
    "potted_bamboo": "extra_building_material/flower_pot/potted_bamboo.json",
    "potted_fern": "extra_building_material/flower_pot/potted_fern.json",
    "sakura_cluster": "extra_building_material/tree/sakura.json",
    "oak_blooming": "extra_building_material/tree/leaves_oak_blooming_0.json",
    "wisteria_vine": "extra_building_material/wisteria_0.json",
    "sign_street": "extra_building_material/sign/sign_12.json",
    "cat_calico": "extra_building_material/calico.json",
    "easel_art": "extra_building_material/easel.json",
    # v20 Extended Architectural, Foliage, Retaining Wall & Shop Interior Props
    "euro_fence": "extra_building_material/euro_style/classical_fence.json",
    "euro_win_top_round": "extra_building_material/euro_style/classical_white_window_top_round.json",
    "euro_win_bottom": "extra_building_material/euro_style/classical_white_window_bottom.json",
    "euro_win_side": "extra_building_material/euro_style/classical_white_window_sideway_frame.json",
    "euro_door_top": "extra_building_material/euro_style/classical_white_door_top.json",
    "euro_ridge_mid": "extra_building_material/euro_style/classical_white_ridge_middle.json",
    "euro_half_round_arch": "extra_building_material/euro_style/classical_half_round_windows_frame_top.json",
    "window_cyan": "extra_building_material/windows_cyan.json",
    "window_red": "extra_building_material/windows_red.json",
    "window_white_open": "extra_building_material/windows_white_open.json",
    "window_cyan_open": "extra_building_material/windows_cyan_open.json",
    "door_shop_1": "extra_building_material/door/door1.json",
    "door_shop_2": "extra_building_material/door/door2.json",
    "door_shop_3": "extra_building_material/door/door3.json",
    "door_shop_5": "extra_building_material/door/door_1.json",
    "rain_shed_1": "extra_building_material/rain_shed/rain_shed_1.json",
    "rain_shed_3": "extra_building_material/rain_shed/rain_shed_3.json",
    "rain_shed_5": "extra_building_material/rain_shed/rain_shed_5.json",
    "wide_shed_1": "extra_building_material/wide_rainshed/1_middle.json",
    "wide_shed_2": "extra_building_material/wide_rainshed/2_middle.json",
    "wide_shed_3": "extra_building_material/wide_rainshed/3_middle.json",
    "sakura_medium": "extra_building_material/tree/sakura_medium.json",
    "sakura_small": "extra_building_material/tree/sakura_small.json",
    "oak_leaves_full": "extra_building_material/tree/leaves_oak.json",
    "oak_leaves_medium": "extra_building_material/tree/leaves_oak_medium.json",
    "maple_leaves_medium": "extra_building_material/tree/leaves_maple_medium.json",
    "tree_trunk_0": "extra_building_material/tree/trunk_0.json",
    "tree_trunk_1": "extra_building_material/tree/trunk_1.json",
    "bush_evergreen": "extra_building_material/plants/evergreen.json",
    "bush_blooming": "extra_building_material/plants/blooming_evergreen.json",
    "plant_fern": "extra_building_material/plants/fern.json",
    "tulip_pink": "extra_building_material/plants/pink_tulip.json",
    "tulip_orange": "extra_building_material/plants/orange_tulip.json",
    "tulip_white": "extra_building_material/plants/white_tulip.json",
    "wall_vine": "extra_building_material/plants/vine.json",
    "wall_vine_large": "extra_building_material/plants/large_vine.json",
    "hanging_cherry": "extra_building_material/hanging_pot/cherry.json",
    "hanging_tulip": "extra_building_material/hanging_pot/tulip.json",
    "hanging_daisy": "extra_building_material/hanging_pot/daisy.json",
    "hanging_azure": "extra_building_material/hanging_pot/azure.json",
    "wall_pot_fern": "extra_building_material/flower_pot/potted_fern_wall_middle.json",
    "potted_blue_orchid": "extra_building_material/flower_pot/potted_blue_orchid.json",
    "potted_orange_tulip": "extra_building_material/flower_pot/potted_orange_tulip.json",
    "potted_pink_tulip": "extra_building_material/flower_pot/potted_pink_tulip.json",
    "bench_oak_mid": "extra_building_material/chair/bench/oak_bench_middle.json",
    "couch_blue_mid": "extra_building_material/chair/couch_cm/blue_middle.json",
    "chair_outside": "extra_building_material/chair/chair4.json",
    "books_stack": "extra_building_material/books.json",
    "books_side": "extra_building_material/books_side.json",
    "books_shelf_3": "extra_building_material/shelf/3_books/0.json",
    "coffee_cup": "extra_building_material/coffee_cup_a.json",
    "chocolate_cake": "extra_building_material/chocolate_cake.json",
    "milktea_cup": "extra_building_material/milktea.json",
    "seasalt_tea_cup": "extra_building_material/seasalt_tea.json",
    "ice_cream_tub": "extra_building_material/food/ice_cream_container.json",
    "wine_basket": "extra_building_material/food/wine_basket.json",
    "apple_prop": "extra_building_material/food/apple.json",
    "electric_piano": "extra_building_material/electric_piano.json",
    "guitar_prop": "extra_building_material/guitar.json",
    "round_clock_prop": "extra_building_material/round_clock.json",
    "wall_clock_prop": "extra_building_material/clock.json",
    "desk_lamp": "extra_building_material/desk_lamp.json",
    "table_lamp": "extra_building_material/table_lamp.json",
    "ceiling_lamp_1": "extra_building_material/lighting/ceiling_lamp_1.json",
    "ceiling_lamp_goth": "extra_building_material/lighting/ceiling_lamp_goth.json",
    "ceiling_lamp_round": "extra_building_material/lighting/round_ceiling_lamp_1.json",
    "hanging_street_light": "extra_building_material/hanging_street_light.json",
    "painting_p0": "extra_building_material/painting/p0.json",
    "painting_p2": "extra_building_material/painting/p2.json",
    "painting_p5": "extra_building_material/painting/p5.json",
    "painting_m0": "extra_building_material/painting/m0.json",
    "flower_painting": "extra_building_material/flower_painting.json",
    "crate_horiz": "extra_building_material/crate_horizontal.json",
    "wooden_barrel": "extra_building_material/crash_barrel.json",
    "retaining_wall_solid": "extra_building_material/retaining_wall/retaining_wall.json",
    "retaining_wall_carved": "extra_building_material/retaining_wall/half_carved_retaining_wall_0.json",
    "iron_fence_tall": "extra_building_material/fence/black_tall_iron_fence.json",
    "stone_fence_wall": "extra_building_material/fence/stone_fence.json",
}

EMISSIVE_KEYS = ("lamp", "lantern", "light_glow", "vending_dec")


def load_model_recursive(rel_path: str, seen=None):
    if seen is None:
        seen = set()
    if rel_path.startswith("yuushya:"):
        rel_path = rel_path[len("yuushya:"):]
    elif rel_path.startswith("minecraft:"):
        rel_path = rel_path[len("minecraft:"):]
    if not rel_path.endswith(".json"):
        rel_path += ".json"
    if rel_path in seen:
        return {"textures": {}, "elements": []}
    seen.add(rel_path)

    full = os.path.join(YUUSHYA_ASSETS, "models", rel_path)
    if not os.path.exists(full):
        return {"textures": {}, "elements": []}
    with open(full, "r", encoding="utf-8") as f:
        data = json.load(f)

    merged_tex = {}
    merged_elems = []
    parent = data.get("parent")
    if parent and parent not in ("block/block", "minecraft:block/block", "builtin/generated"):
        pdata = load_model_recursive(parent, seen)
        merged_tex.update(pdata.get("textures", {}))
        merged_elems = list(pdata.get("elements", []))

    merged_tex.update(data.get("textures", {}))
    if "elements" in data and data["elements"]:
        merged_elems = list(data["elements"])
    return {"textures": merged_tex, "elements": merged_elems}


def resolve_tex_ref(ref: str, tex_map: dict) -> str:
    depth = 0
    while ref.startswith("#") and depth < 12:
        key = ref[1:]
        if key not in tex_map:
            return ""
        ref = tex_map[key]
        depth += 1
    return ref


def find_texture_png(tex_ref: str) -> str:
    if not tex_ref:
        return ""
    clean = tex_ref
    is_mc = False
    if clean.startswith("yuushya:"):
        clean = clean[len("yuushya:"):]
    elif clean.startswith("minecraft:"):
        clean = clean[len("minecraft:"):]
        is_mc = True

    candidates = []
    if not is_mc:
        candidates.append(os.path.join(YUUSHYA_ASSETS, "textures", clean + ".png"))
    candidates.append(os.path.join(VANILLA_ASSETS, clean + ".png"))
    if is_mc:
        candidates.append(os.path.join(YUUSHYA_ASSETS, "textures", clean + ".png"))
    for c in candidates:
        if os.path.exists(c):
            return c
    return ""


def rot_vec(v, axis: str, angle_deg: float, origin, rescale: bool):
    if abs(angle_deg) < 1e-6:
        return v
    rad = math.radians(angle_deg)
    c = math.cos(rad)
    s = math.sin(rad)
    dx = v[0] - origin[0]
    dy = v[1] - origin[1]
    dz = v[2] - origin[2]

    if axis == "x":
        ny = dy * c - dz * s
        nz = dy * s + dz * c
        nx = dx
        if rescale:
            scale = 1.0 / max(0.2, abs(c))
            ny *= scale
            nz *= scale
    elif axis == "y":
        nx = dx * c + dz * s
        nz = -dx * s + dz * c
        ny = dy
        if rescale:
            scale = 1.0 / max(0.2, abs(c))
            nx *= scale
            nz *= scale
    else:  # z
        nx = dx * c - dy * s
        ny = dx * s + dy * c
        nz = dz
        if rescale:
            scale = 1.0 / max(0.2, abs(c))
            nx *= scale
            ny *= scale
    return (nx + origin[0], ny + origin[1], nz + origin[2])


def rot_norm(n, axis: str, angle_deg: float):
    if abs(angle_deg) < 1e-6:
        return n
    v = rot_vec(n, axis, angle_deg, (0.0, 0.0, 0.0), False)
    ln = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    if ln < 1e-8:
        return n
    return (v[0] / ln, v[1] / ln, v[2] / ln)


FACE_SPECS = {
    "north": ((0, 0, -1), lambda x0, y0, z0, x1, y1, z1: [(x1, y1, z0), (x1, y0, z0), (x0, y0, z0), (x0, y1, z0)],
              lambda x0, y0, z0, x1, y1, z1: (16 - x1, 16 - y1, 16 - x0, 16 - y0)),
    "south": ((0, 0, 1), lambda x0, y0, z0, x1, y1, z1: [(x0, y1, z1), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1)],
              lambda x0, y0, z0, x1, y1, z1: (x0, 16 - y1, x1, 16 - y0)),
    "west": ((-1, 0, 0), lambda x0, y0, z0, x1, y1, z1: [(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)],
             lambda x0, y0, z0, x1, y1, z1: (z0, 16 - y1, z1, 16 - y0)),
    "east": ((1, 0, 0), lambda x0, y0, z0, x1, y1, z1: [(x1, y1, z1), (x1, y0, z1), (x1, y0, z0), (x1, y1, z0)],
             lambda x0, y0, z0, x1, y1, z1: (16 - z1, 16 - y1, 16 - z0, 16 - y0)),
    "up": ((0, 1, 0), lambda x0, y0, z0, x1, y1, z1: [(x0, y1, z0), (x0, y1, z1), (x1, y1, z1), (x1, y1, z0)],
           lambda x0, y0, z0, x1, y1, z1: (x0, z0, x1, z1)),
    "down": ((0, -1, 0), lambda x0, y0, z0, x1, y1, z1: [(x0, y0, z1), (x0, y0, z0), (x1, y0, z0), (x1, y0, z1)],
             lambda x0, y0, z0, x1, y1, z1: (x0, 16 - z1, x1, 16 - z0)),
}


def build_glb():
    os.makedirs(OUT_TEX_DIR, exist_ok=True)

    # 1. Copy curated seamless textures
    copied = 0
    for out_name, rel_src in CURATED_TEXTURES.items():
        src = os.path.join(YUUSHYA_ASSETS, "textures", rel_src)
        if not os.path.exists(src):
            print(f"WARN missing curated texture: {src}")
            continue
        dst = os.path.join(OUT_TEX_DIR, out_name)
        im = Image.open(src).convert("RGBA")
        if os.path.exists(src + ".mcmeta") and im.height > im.width and im.height % im.width == 0:
            im = im.crop((0, 0, im.width, im.width))
        im.save(dst, "PNG")
        copied += 1
    print(f"Copied {copied}/{len(CURATED_TEXTURES)} curated textures to {OUT_TEX_DIR}")

    # Write CC BY-NC-SA 4.0 attribution file
    attr_path = os.path.join(OUT_DIR, "ATTRIBUTION.txt")
    with open(attr_path, "w", encoding="utf-8") as f:
        f.write(
            "Yuushya Townscape Assets Attribution (CC BY-NC-SA 4.0)\n"
            "Source: https://gitee.com/yuushyatownscape/yuushya-townscape\n"
            "Website: https://yuushya.com/t/\n"
            "Authors: GeometryCoco & Yuushya Townscape Contributors\n"
            "License: CC BY-NC-SA 4.0 (NonCommercial - ShareAlike)\n"
            "Included textures and converted 3D prop meshes under assets/yuushya/ are\n"
            "licensed under CC BY-NC-SA 4.0 for non-commercial free use in XiaojuWorld.\n"
        )

    # 2. Build multi-mesh GLB
    tex_registry = {}  # png_path -> mat_idx
    materials = []
    images_bytes = []
    textures_json = []

    def get_material_idx(png_path: str) -> int:
        if png_path in tex_registry:
            return tex_registry[png_path]

        im = Image.open(png_path).convert("RGBA")
        if os.path.exists(png_path + ".mcmeta") and im.height > im.width and im.height % im.width == 0:
            im = im.crop((0, 0, im.width, im.width))

        # Check alpha mode
        alphas = [px[3] for px in im.getdata()]
        has_zero = any(a < 16 for a in alphas)
        has_partial = any(16 <= a < 245 for a in alphas)
        if has_partial:
            alpha_mode = "BLEND"
        elif has_zero:
            alpha_mode = "MASK"
        else:
            alpha_mode = "OPAQUE"

        buf = BytesIO()
        im.save(buf, format="PNG")
        png_data = buf.getvalue()

        img_idx = len(images_bytes)
        images_bytes.append(png_data)
        tex_idx = len(textures_json)
        textures_json.append({"sampler": 0, "source": img_idx})

        fname = os.path.basename(png_path).lower()
        is_emissive = any(k in fname for k in EMISSIVE_KEYS) and "pole" not in fname and "post" not in fname
        mat = {
            "name": os.path.splitext(os.path.basename(png_path))[0],
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": tex_idx},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.86,
            },
            "doubleSided": True,
        }
        if alpha_mode == "MASK":
            mat["alphaMode"] = "MASK"
            mat["alphaCutoff"] = 0.5
        elif alpha_mode == "BLEND":
            mat["alphaMode"] = "BLEND"
        if is_emissive:
            mat["emissiveTexture"] = {"index": tex_idx}
            mat["emissiveFactor"] = [0.75, 0.72, 0.62]

        mat_idx = len(materials)
        materials.append(mat)
        tex_registry[png_path] = mat_idx
        return mat_idx

    bin_chunks = bytearray()
    buffer_views = []
    accessors = []
    meshes = []
    nodes = []

    def append_bin(data: bytes, target=None) -> int:
        # 4-byte align
        while len(bin_chunks) % 4 != 0:
            bin_chunks.append(0)
        offset = len(bin_chunks)
        bin_chunks.extend(data)
        bv = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target is not None:
            bv["target"] = target
        idx = len(buffer_views)
        buffer_views.append(bv)
        return idx

    built_props = 0
    for prop_name, rel_model in CURATED_MODELS.items():
        mdata = load_model_recursive(rel_model)
        elems = mdata.get("elements", [])
        tex_map = mdata.get("textures", {})
        if not elems:
            print(f"WARN empty elements for {prop_name} ({rel_model})")
            continue

        # Group geometry by material_idx
        by_mat = {}
        for el in elems:
            f_pt = el.get("from", [0, 0, 0])
            t_pt = el.get("to", [16, 16, 16])
            x0, y0, z0 = float(f_pt[0]), float(f_pt[1]), float(f_pt[2])
            x1, y1, z1 = float(t_pt[0]), float(t_pt[1]), float(t_pt[2])

            rot = el.get("rotation")
            r_angle = float(rot.get("angle", 0.0)) if rot else 0.0
            r_axis = str(rot.get("axis", "y")) if rot else "y"
            r_orig_raw = rot.get("origin", [8, 8, 8]) if rot else [8, 8, 8]
            r_orig = ((r_orig_raw[0] - 8.0) / 16.0, r_orig_raw[1] / 16.0, (r_orig_raw[2] - 8.0) / 16.0)
            r_rescale = bool(rot.get("rescale", False)) if rot else False

            faces = el.get("faces", {})
            for fname, fobj in faces.items():
                if fname not in FACE_SPECS:
                    continue
                tref = resolve_tex_ref(str(fobj.get("texture", "")), tex_map)
                png = find_texture_png(tref)
                if not png:
                    continue
                mat_idx = get_material_idx(png)

                base_norm, corner_fn, def_uv_fn = FACE_SPECS[fname]
                raw_corners = corner_fn(x0, y0, z0, x1, y1, z1)
                pts = [((c[0] - 8.0) / 16.0, c[1] / 16.0, (c[2] - 8.0) / 16.0) for c in raw_corners]
                pts = [rot_vec(p, r_axis, r_angle, r_orig, r_rescale) for p in pts]
                nrm = rot_norm(base_norm, r_axis, r_angle)

                uv_raw = fobj.get("uv")
                if uv_raw and len(uv_raw) == 4:
                    u0, v0, u1, v1 = [float(u) for u in uv_raw]
                else:
                    u0, v0, u1, v1 = def_uv_fn(x0, y0, z0, x1, y1, z1)
                uvs = [
                    (u0 / 16.0, v0 / 16.0),
                    (u0 / 16.0, v1 / 16.0),
                    (u1 / 16.0, v1 / 16.0),
                    (u1 / 16.0, v0 / 16.0),
                ]
                frot = int(fobj.get("rotation", 0)) % 360
                if frot == 90:
                    uvs = [uvs[1], uvs[2], uvs[3], uvs[0]]
                elif frot == 180:
                    uvs = [uvs[2], uvs[3], uvs[0], uvs[1]]
                elif frot == 270:
                    uvs = [uvs[3], uvs[0], uvs[1], uvs[2]]

                bucket = by_mat.setdefault(mat_idx, {"pos": [], "nrm": [], "uv": [], "idx": []})
                base_v = len(bucket["pos"])
                for p, uv in zip(pts, uvs):
                    bucket["pos"].append(p)
                    bucket["nrm"].append(nrm)
                    bucket["uv"].append(uv)
                bucket["idx"].extend([base_v, base_v + 1, base_v + 2, base_v, base_v + 2, base_v + 3])

        if not by_mat:
            print(f"WARN no resolved geometry for {prop_name}")
            continue

        # Normalize prop pivot: center XZ and sit bottom flush at Y=0.0
        all_xs = [p[0] for b in by_mat.values() for p in b["pos"]]
        all_ys = [p[1] for b in by_mat.values() for p in b["pos"]]
        all_zs = [p[2] for b in by_mat.values() for p in b["pos"]]
        cx = 0.5 * (min(all_xs) + max(all_xs))
        cz = 0.5 * (min(all_zs) + max(all_zs))
        miny = min(all_ys)
        for b in by_mat.values():
            b["pos"] = [(p[0] - cx, p[1] - miny, p[2] - cz) for p in b["pos"]]

        primitives = []
        for mat_idx, b in by_mat.items():
            pos_bytes = b"".join(struct.pack("<fff", *p) for p in b["pos"])
            nrm_bytes = b"".join(struct.pack("<fff", *n) for n in b["nrm"])
            uv_bytes = b"".join(struct.pack("<ff", *u) for u in b["uv"])
            idx_bytes = b"".join(struct.pack("<I", i) for i in b["idx"])

            xs = [p[0] for p in b["pos"]]
            ys = [p[1] for p in b["pos"]]
            zs = [p[2] for p in b["pos"]]

            bv_pos = append_bin(pos_bytes, 34962)
            bv_nrm = append_bin(nrm_bytes, 34962)
            bv_uv = append_bin(uv_bytes, 34962)
            bv_idx = append_bin(idx_bytes, 34963)

            acc_pos = len(accessors)
            accessors.append({
                "bufferView": bv_pos, "componentType": 5126, "count": len(b["pos"]),
                "type": "VEC3", "min": [min(xs), min(ys), min(zs)], "max": [max(xs), max(ys), max(zs)],
            })
            acc_nrm = len(accessors)
            accessors.append({
                "bufferView": bv_nrm, "componentType": 5126, "count": len(b["nrm"]), "type": "VEC3",
            })
            acc_uv = len(accessors)
            accessors.append({
                "bufferView": bv_uv, "componentType": 5126, "count": len(b["uv"]), "type": "VEC2",
            })
            acc_idx = len(accessors)
            accessors.append({
                "bufferView": bv_idx, "componentType": 5125, "count": len(b["idx"]), "type": "SCALAR",
            })
            primitives.append({
                "attributes": {"POSITION": acc_pos, "NORMAL": acc_nrm, "TEXCOORD_0": acc_uv},
                "indices": acc_idx,
                "material": mat_idx,
            })

        mesh_idx = len(meshes)
        meshes.append({"name": prop_name, "primitives": primitives})
        nodes.append({"name": prop_name, "mesh": mesh_idx})
        built_props += 1

    # Append embedded PNG images into binary buffer
    images_json = []
    for png_data in images_bytes:
        bv_img = append_bin(png_data, None)
        images_json.append({"bufferView": bv_img, "mimeType": "image/png"})

    while len(bin_chunks) % 4 != 0:
        bin_chunks.append(0)

    gltf = {
        "asset": {"version": "2.0", "generator": "XiaojuWorld-Yuushya-Converter"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": materials,
        "textures": textures_json,
        "images": images_json,
        "samplers": [{"magFilter": 9728, "minFilter": 9986, "wrapS": 10497, "wrapT": 10497}],
        "bufferViews": buffer_views,
        "accessors": accessors,
        "buffers": [{"byteLength": len(bin_chunks)}],
    }

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_chunks)
    with open(OUT_GLB, "wb") as out:
        out.write(struct.pack("<III", 0x46546C67, 2, total_len))
        out.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        out.write(json_bytes)
        out.write(struct.pack("<II", len(bin_chunks), 0x004E4942))
        out.write(bin_chunks)

    print(f"Built {OUT_GLB}: {built_props}/{len(CURATED_MODELS)} props, {len(materials)} materials, {total_len} bytes")


if __name__ == "__main__":
    build_glb()
