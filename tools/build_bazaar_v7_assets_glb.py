#!/usr/bin/env python3
"""
Blender 4.5.15 headless generator for V7 Ancient Bazaar extra modular kit:
  Output: D:/xiaojuWorld/renewal/project/assets/bazaar/bazaar_v7_kit.glb
Contains:
  - 8 Arch Silhouette Skeleton parts (arch_v7_*)
  - 18 Distinct Signless Trade Totem assemblies (totem_00..17_*)
  - V7 Landmark props (prop_steamer_crown, prop_koi_cluster, prop_yoke_peddler)
  - 9 Handheld eat/drink/keepsake props (hand_*)
  - Natural 1.83m-proportioned figure parts (fig_*)
Strictly reuses existing PNG textures in assets/bazaar/textures/ (zero bloat).
All materials use roughness >= 0.78 (matte wood/plaster/cloth) or metallic/ceramics cleanly named for bake_glb_kits sanitize("bazaar").
"""

import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

TEX_DIR = r"D:\xiaojuWorld\renewal\project\assets\bazaar\textures"
OUT_GLB = r"D:\xiaojuWorld\renewal\project\assets\bazaar\bazaar_v7_kit.glb"

_MAT_CACHE = {}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MAT_CACHE.clear()


def get_tex_mat(name: str, tex_file: str | None = None, tint=(1.0, 1.0, 1.0), rough: float = 0.84, emit: float = 0.0, alpha: float = 1.0):
    if name in _MAT_CACHE:
        return _MAT_CACHE[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.25
    if alpha < 0.99:
        bsdf.inputs["Alpha"].default_value = alpha
    if emit > 0.0 and "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (tint[0], tint[1], tint[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit
    img_path = os.path.join(TEX_DIR, tex_file) if tex_file else ""
    if tex_file and os.path.isfile(img_path):
        img = bpy.data.images.load(img_path, check_existing=True)
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs["B"].default_value = (tint[0], tint[1], tint[2], 1.0)
        nt.links.new(tex.outputs["Color"], mix.inputs["A"])
        nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (tint[0], tint[1], tint[2], 1.0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    _MAT_CACHE[name] = mat
    return mat


def init_materials():
    return {
        "dark_wood": get_tex_mat("Mat_V7_DarkWood", "wood_darkbrown.png", (1.0, 0.96, 0.92), 0.82),
        "warm_wood": get_tex_mat("Mat_V7_WarmWood", "wood_weathered.png", (1.0, 0.95, 0.88), 0.82),
        "carved_wood": get_tex_mat("Mat_V7_CarvedWood", "wood_cloud_carving.png", (1.0, 0.92, 0.84), 0.80),
        "lacquer": get_tex_mat("Mat_V7_LacquerRed", "lacquer_vermilion.png", (0.94, 0.34, 0.26), 0.78),
        "bamboo": get_tex_mat("Mat_V7_Bamboo", "bamboo_weave.png", (0.98, 0.94, 0.78), 0.82),
        "bamboo_green": get_tex_mat("Mat_V7_BambooGreen", "bamboo_weave.png", (0.48, 0.78, 0.52), 0.82),
        "roof_tile": get_tex_mat("Mat_V7_RoofTile", "roof_coastal_tile.png", (0.92, 0.95, 0.98), 0.80),
        "roof_brick": get_tex_mat("Mat_V7_BrickTile", "tile_qinghui.png", (0.86, 0.48, 0.42), 0.82),
        "plaster": get_tex_mat("Mat_V7_Plaster", "plaster_lime_white.png", (1.0, 0.98, 0.94), 0.86),
        "qingzhuan": get_tex_mat("Mat_V7_Qingzhuan", "wall_qingzhuan.png", (0.94, 0.96, 1.0), 0.85),
        "stone": get_tex_mat("Mat_V7_Stone", "stone_tide_base.png", (0.95, 0.94, 0.92), 0.86),
        "jade": get_tex_mat("Mat_V7_Celadon", "stone_wet_slab.png", (0.68, 0.90, 0.80), 0.78),
        "bronze": get_tex_mat("Mat_V7_Bronze", "bronze_patina.png", (0.95, 0.82, 0.46), 0.78),
        "cloth_red": get_tex_mat("Mat_V7_ClothRed", "cloth_crimson.png", (0.95, 0.28, 0.25), 0.88),
        "cloth_blue": get_tex_mat("Mat_V7_ClothBlue", "cloth_indigo.png", (0.28, 0.48, 0.78), 0.88),
        "cloth_ivory": get_tex_mat("Mat_V7_ClothIvory", "cloth_ivory.png", (0.98, 0.95, 0.88), 0.88),
        "cloth_gold": get_tex_mat("Mat_V7_ClothOchre", "cloth_ochre.png", (0.96, 0.78, 0.34), 0.88),
        "lantern": get_tex_mat("Mat_V7_PaperLantern", "paper_lantern.png", (1.0, 0.86, 0.62), 0.78),
        "skin": get_tex_mat("Mat_V7_Skin", None, (0.96, 0.82, 0.72), 0.84),
        "hair": get_tex_mat("Mat_V7_Hair", None, (0.12, 0.10, 0.11), 0.82),
        "caihui": get_tex_mat("Mat_V7_Caihui", "mural_caihui.png", (1.0, 0.96, 0.90), 0.80),
        "koi": get_tex_mat("Mat_V7_Koi", "cloth_ochre.png", (1.0, 0.48, 0.16), 0.78),
    }


def make_mesh(name: str, build_fn, mats: dict):
    bm = bmesh.new()
    mat_slots = []

    def slot_of(m):
        if m not in mat_slots:
            mat_slots.append(m)
        return mat_slots.index(m)

    def add_box(pos, size, rot_euler=(0.0, 0.0, 0.0), mat=None):
        s_idx = slot_of(mat or mats["warm_wood"])
        m_rot = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
        m_scl = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        m_trn = Matrix.Translation(Vector(pos))
        ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m_trn @ m_rot @ m_scl)
        for v in ret["verts"]:
            for f in v.link_faces:
                f.material_index = s_idx

    def add_cyl(pos, rad_top, rad_bot, depth, segs=10, rot_euler=(0.0, 0.0, 0.0), mat=None):
        s_idx = slot_of(mat or mats["warm_wood"])
        m_rot = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
        m_trn = Matrix.Translation(Vector(pos))
        ret = bmesh.ops.create_cone(
            bm, cap_ends=True, cap_tris=False, segments=segs,
            radius1=rad_bot, radius2=rad_top, depth=depth, matrix=m_trn @ m_rot
        )
        for v in ret["verts"]:
            for f in v.link_faces:
                f.material_index = s_idx

    build_fn(add_box, add_cyl, mats)

    # Generate simple planar box UVs cleanly
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if ay >= ax and ay >= az:
                loop[uv_layer].uv = (co.x * 0.5 + 0.5, co.z * 0.5 + 0.5)
            elif ax >= az:
                loop[uv_layer].uv = (co.z * 0.5 + 0.5, co.y * 0.5 + 0.5)
            else:
                loop[uv_layer].uv = (co.x * 0.5 + 0.5, co.y * 0.5 + 0.5)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in mat_slots:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def build_arch_skeleton_parts(mats):
    # Note: Blender Z-up -> Godot Y-up! Build in Blender (X, Y=depth, Z=height)!

    # 1. arch_v7_ridge_xieshan: ornamental winged ridge beam + upturned chiwen finials
    def f_xieshan(box, cyl, m):
        box((0, 0, 0.14), (2.4, 0.24, 0.22), mat=m["roof_tile"])
        for sx in (-1.15, 1.15):
            box((sx, 0, 0.42), (0.34, 0.28, 0.52), (0, -0.35 if sx > 0 else 0.35, 0), mat=m["bronze"])
            box((sx * 1.06, 0, 0.72), (0.22, 0.18, 0.24), mat=m["cloth_gold"])

    # 2. arch_v7_matou_step: Jiangnan stepped horse-head fire-gable endwall cap
    def f_matou(box, cyl, m):
        box((0, 0, 0.40), (0.32, 3.6, 0.80), mat=m["plaster"])
        box((0, 0, 0.84), (0.42, 3.75, 0.16), mat=m["roof_tile"])
        box((0, 0, 1.25), (0.32, 2.2, 0.90), mat=m["plaster"])
        box((0, 0, 1.72), (0.42, 2.35, 0.16), mat=m["roof_tile"])
        box((0, 0, 2.02), (0.32, 1.1, 0.65), mat=m["plaster"])
        box((0, 0, 2.38), (0.44, 1.28, 0.18), mat=m["roof_tile"])

    # 3. arch_v7_yanshan_ridge: Minnan swallowtail curved red-brick roof ridge
    def f_yanshan(box, cyl, m):
        for i in range(-4, 5):
            x = i * 0.32
            z = 0.08 + (abs(x) ** 1.7) * 0.28
            ang = -0.35 * (x / 1.3)
            box((x, 0, z), (0.36, 0.22, 0.18), (0, ang, 0), mat=m["roof_brick"])

    # 4. arch_v7_octagonal_finial: Golden lotus finial spire for octagonal tea pavilion
    def f_finial(box, cyl, m):
        cyl((0, 0, 0.20), 0.36, 0.46, 0.40, 8, mat=m["stone"])
        cyl((0, 0, 0.60), 0.22, 0.34, 0.42, 8, mat=m["bronze"])
        cyl((0, 0, 1.02), 0.06, 0.20, 0.46, 8, mat=m["cloth_gold"])

    # 5. arch_v7_qilou_arch: Waterfront arcade masonry pilaster + carved arch spandrel
    def f_qilou(box, cyl, m):
        box((-1.6, 0, 1.6), (0.48, 0.48, 3.2), mat=m["qingzhuan"])
        box((1.6, 0, 1.6), (0.48, 0.48, 3.2), mat=m["qingzhuan"])
        box((0, 0, 3.15), (3.7, 0.52, 0.56), mat=m["plaster"])
        box((-0.95, 0, 2.65), (1.1, 0.42, 0.55), (0, 0.45, 0), mat=m["qingzhuan"])
        box((0.95, 0, 2.65), (1.1, 0.42, 0.55), (0, -0.45, 0), mat=m["qingzhuan"])

    # 6. arch_v7_stage_beam: Painted opera tie-beam + lotus pendant
    def f_beam(box, cyl, m):
        box((0, 0, 0.18), (4.6, 0.30, 0.34), mat=m["caihui"])
        for sx in (-1.4, 0.0, 1.4):
            cyl((sx, 0, -0.18), 0.14, 0.06, 0.38, 8, mat=m["lacquer"])

    # 7. arch_v7_bamboo_screen: Curved bamboo decorative trellis screen
    def f_screen(box, cyl, m):
        box((0, 0, 1.25), (2.4, 0.10, 2.5), mat=m["bamboo"])
        for x in (-1.15, 0.0, 1.15):
            cyl((x, 0, 1.3), 0.06, 0.06, 2.6, 8, mat=m["bamboo_green"])

    # 8. arch_v7_dougong_corbel: Stepped multi-bracket eave corbel
    def f_corbel(box, cyl, m):
        box((0, 0, 0.10), (0.28, 0.46, 0.18), mat=m["dark_wood"])
        box((0, 0.08, 0.28), (0.34, 0.72, 0.18), mat=m["lacquer"])
        box((0, 0.18, 0.46), (0.38, 0.96, 0.18), mat=m["caihui"])

    for nm, fn in [
        ("arch_v7_ridge_xieshan", f_xieshan),
        ("arch_v7_matou_step", f_matou),
        ("arch_v7_yanshan_ridge", f_yanshan),
        ("arch_v7_octagonal_finial", f_finial),
        ("arch_v7_qilou_arch", f_qilou),
        ("arch_v7_stage_beam", f_beam),
        ("arch_v7_bamboo_screen", f_screen),
        ("arch_v7_dougong_corbel", f_corbel),
    ]:
        make_mesh(nm, fn, mats)


def build_18_trade_totems(mats):
    # Each totem sits near sidewalk origin Z=0..2.8m, cleanly recognizable even without signage!

    # 00: Baozi Steamer Stack (包子蒸笼栈)
    def t00(box, cyl, m):
        box((0, 0, 0.42), (1.45, 0.95, 0.84), mat=m["qingzhuan"])
        box((0, 0, 0.86), (1.52, 1.02, 0.08), mat=m["dark_wood"])
        for i in range(5):
            cyl((-0.34, 0, 1.05 + i * 0.24), 0.34, 0.34, 0.22, 12, mat=m["bamboo"])
        cyl((-0.34, 0, 2.20), 0.32, 0.35, 0.08, 12, mat=m["bamboo"])
        for i in range(4):
            cyl((0.36, 0, 1.05 + i * 0.24), 0.30, 0.30, 0.22, 12, mat=m["bamboo"])
        cyl((0.36, 0, 1.95), 0.28, 0.31, 0.08, 12, mat=m["bamboo"])

    # 01: Giant Ramen Blue-White Bowl (拉面青花碗架)
    def t01(box, cyl, m):
        box((0, 0, 0.45), (1.30, 0.85, 0.90), mat=m["warm_wood"])
        cyl((0, 0, 1.18), 0.62, 0.34, 0.56, 14, mat=m["cloth_ivory"])
        cyl((0, 0, 1.42), 0.64, 0.62, 0.08, 14, mat=m["cloth_blue"])
        cyl((0, 0, 1.44), 0.50, 0.50, 0.06, 12, mat=m["cloth_gold"])
        cyl((0.12, 0.05, 1.75), 0.03, 0.02, 0.95, 6, (0.28, -0.35, 0), mat=m["lacquer"])
        cyl((0.22, -0.05, 1.75), 0.03, 0.02, 0.95, 6, (0.22, -0.25, 0), mat=m["lacquer"])

    # 02: Yuanxiao Lantern Tree + Cauldron (元宵串灯灶)
    def t02(box, cyl, m):
        box((0, 0, 0.42), (1.1, 0.9, 0.84), mat=m["stone"])
        cyl((0, 0, 0.92), 0.38, 0.46, 0.36, 12, mat=m["bronze"])
        cyl((0, 0, 1.08), 0.34, 0.34, 0.05, 12, mat=m["cloth_ivory"])
        box((-0.55, 0, 1.25), (0.12, 0.12, 2.5), mat=m["lacquer"])
        box((0.0, 0, 2.45), (1.2, 0.12, 0.12), mat=m["lacquer"])
        for x in (-0.15, 0.25, 0.58):
            cyl((x, 0, 2.05), 0.17, 0.17, 0.34, 10, mat=m["lantern"])

    # 03: Sugar-Painting & Tanghulu Stand (糖画冰糖葫芦架)
    def t03(box, cyl, m):
        box((0, 0, 0.42), (1.3, 0.85, 0.84), mat=m["warm_wood"])
        cyl((-0.32, 0.08, 1.35), 0.42, 0.42, 0.06, 12, (math.pi * 0.5, 0, 0), mat=m["cloth_gold"])
        cyl((0.36, 0, 1.35), 0.08, 0.12, 1.10, 8, mat=m["bamboo"])
        for a in range(6):
            ang = a * 0.55 - 1.35
            cyl((0.36 + math.sin(ang) * 0.22, 0, 1.72 + math.cos(ang) * 0.16), 0.09, 0.09, 0.36, 8, (0, ang, 0), mat=m["cloth_red"])

    # 04: Fishery Drying Rack + Fish Tub (鱼干渔槽渔网)
    def t04(box, cyl, m):
        cyl((-0.45, 0, 0.38), 0.46, 0.40, 0.72, 12, mat=m["warm_wood"])
        cyl((-0.45, 0, 0.72), 0.42, 0.42, 0.06, 12, mat=m["cloth_blue"])
        box((0.35, 0, 1.15), (0.10, 0.10, 2.3), mat=m["dark_wood"])
        box((1.05, 0, 1.15), (0.10, 0.10, 2.3), mat=m["dark_wood"])
        box((0.70, 0, 2.15), (0.95, 0.08, 0.08), mat=m["bamboo"])
        for fx in (0.45, 0.70, 0.95):
            box((fx, 0, 1.72), (0.14, 0.05, 0.42), mat=m["bronze"])

    # 05: Oil-Paper Umbrella Tree (油纸伞架)
    def t05(box, cyl, m):
        cyl((0, 0, 0.85), 0.07, 0.10, 1.70, 8, mat=m["dark_wood"])
        cyl((0, 0, 1.80), 0.04, 0.82, 0.46, 10, mat=m["cloth_red"])
        cyl((-0.55, 0.12, 1.15), 0.03, 0.56, 0.32, 10, (0.2, -0.3, 0), mat=m["cloth_gold"])
        cyl((0.55, 0.12, 1.25), 0.03, 0.56, 0.32, 10, (-0.2, 0.3, 0), mat=m["cloth_blue"])

    # 06: Sand-Swallow Kite Board (沙燕风筝匾)
    def t06(box, cyl, m):
        box((-0.6, 0, 1.2), (0.10, 0.10, 2.4), mat=m["bamboo"])
        box((0.6, 0, 1.2), (0.10, 0.10, 2.4), mat=m["bamboo"])
        box((0, 0, 1.55), (1.35, 0.08, 1.45), mat=m["bamboo_green"])
        box((0, 0.08, 1.75), (0.92, 0.05, 0.65), (0, 0, 0.4), mat=m["cloth_red"])
        box((0, 0.08, 1.20), (0.68, 0.05, 0.55), (0, 0, -0.3), mat=m["cloth_blue"])

    # 07: Celadon Bogu Shelf (青瓷花窗博古台)
    def t07(box, cyl, m):
        box((0, 0, 1.15), (1.5, 0.52, 2.3), mat=m["dark_wood"])
        for z in (0.55, 1.15, 1.75):
            box((0, 0, z), (1.42, 0.56, 0.08), mat=m["carved_wood"])
        for x, z in ((-0.4, 0.85), (0.35, 0.85), (0.0, 1.45), (-0.35, 2.05), (0.35, 2.05)):
            cyl((x, 0, z), 0.11, 0.16, 0.44, 10, mat=m["jade"])

    # 08: Apothecary Hundred-Drawer Cabinet (百子药柜悬壶)
    def t08(box, cyl, m):
        box((0, 0, 1.15), (1.5, 0.58, 2.3), mat=m["dark_wood"])
        for r in range(4):
            for c in range(4):
                box((-0.5 + c * 0.34, 0.28, 0.45 + r * 0.45), (0.28, 0.06, 0.36), mat=m["carved_wood"])
        cyl((0.0, 0.36, 2.52), 0.16, 0.24, 0.42, 10, mat=m["bronze"])
        cyl((0.0, 0.36, 2.80), 0.10, 0.16, 0.22, 10, mat=m["cloth_gold"])

    # 09: Music Pipa & Guzheng Stand (琵琶古琴展架)
    def t09(box, cyl, m):
        box((0, 0, 0.55), (1.6, 0.60, 0.12), mat=m["dark_wood"])
        box((-0.6, 0, 0.30), (0.14, 0.50, 0.56), mat=m["dark_wood"])
        box((0.6, 0, 0.30), (0.14, 0.50, 0.56), mat=m["dark_wood"])
        box((0, 0, 0.72), (1.7, 0.42, 0.12), mat=m["lacquer"])
        box((-0.45, 0.1, 1.45), (0.48, 0.12, 0.85), (0.12, 0, 0), mat=m["warm_wood"])
        box((-0.45, 0.1, 2.15), (0.12, 0.10, 0.72), mat=m["dark_wood"])

    # 10: Bookstore Scroll Cylinders (书轴竹简阁)
    def t10(box, cyl, m):
        box((0, 0, 1.05), (1.45, 0.54, 2.1), mat=m["dark_wood"])
        for c in range(5):
            cyl((-0.48 + c * 0.24, 0.10, 1.55), 0.07, 0.07, 0.72, 8, mat=m["cloth_ivory"] if c % 2 == 0 else m["cloth_blue"])
        box((0, 0.15, 0.65), (1.1, 0.35, 0.42), mat=m["bamboo"])

    # 11: Painting Easel & Hanging Scroll (水墨画架)
    def t11(box, cyl, m):
        box((-0.45, 0, 1.15), (0.09, 0.09, 2.3), (0.15, 0, 0), mat=m["dark_wood"])
        box((0.45, 0, 1.15), (0.09, 0.09, 2.3), (-0.15, 0, 0), mat=m["dark_wood"])
        box((0, 0.08, 1.35), (1.1, 0.06, 1.45), (0.1, 0, 0), mat=m["cloth_ivory"])
        box((0, 0.12, 1.35), (0.90, 0.05, 1.15), (0.1, 0, 0), mat=m["caihui"])

    # 12: Gold-Foil Mounting & Seal Table (装裱金匣)
    def t12(box, cyl, m):
        box((0, 0, 0.45), (1.5, 0.85, 0.90), mat=m["carved_wood"])
        box((-0.36, 0, 1.02), (0.58, 0.52, 0.24), mat=m["cloth_gold"])
        box((0.38, 0, 1.08), (0.44, 0.44, 0.36), mat=m["lacquer"])
        box((0, 0.22, 1.42), (0.28, 0.28, 0.44), mat=m["bronze"])

    # 13: Paper-Cut Lattice Crimson Window (剪纸窗花屏)
    def t13(box, cyl, m):
        box((-0.7, 0, 1.2), (0.12, 0.12, 2.4), mat=m["dark_wood"])
        box((0.7, 0, 1.2), (0.12, 0.12, 2.4), mat=m["dark_wood"])
        box((0, 0, 2.35), (1.52, 0.14, 0.14), mat=m["dark_wood"])
        box((0, 0, 1.45), (1.28, 0.08, 1.45), mat=m["lantern"])
        cyl((0, 0.06, 1.45), 0.48, 0.48, 0.04, 12, (math.pi * 0.5, 0, 0), mat=m["cloth_red"])

    # 14: Woven Bamboo Hats & Baskets (竹编斗笠篾篓)
    def t14(box, cyl, m):
        cyl((-0.38, 0, 0.42), 0.38, 0.26, 0.84, 10, mat=m["bamboo"])
        cyl((0.42, 0, 0.36), 0.32, 0.24, 0.72, 10, mat=m["bamboo"])
        box((0, 0, 1.25), (0.10, 0.10, 2.5), mat=m["bamboo_green"])
        cyl((0, 0.14, 2.10), 0.05, 0.56, 0.28, 12, (0.3, 0, 0), mat=m["bamboo"])
        cyl((0, 0.14, 1.55), 0.05, 0.48, 0.24, 12, (0.3, 0, 0), mat=m["bamboo"])

    # 15: Cosmetics Vanity & Bronze Mirror (胭脂妆奁盒)
    def t15(box, cyl, m):
        box((0, 0, 0.44), (1.3, 0.80, 0.88), mat=m["lacquer"])
        box((0, 0, 1.06), (0.86, 0.56, 0.40), mat=m["caihui"])
        cyl((0, -0.05, 1.55), 0.34, 0.34, 0.06, 14, (math.pi * 0.5, 0, 0), mat=m["bronze"])
        cyl((-0.28, 0.22, 0.96), 0.14, 0.14, 0.12, 10, mat=m["cloth_red"])
        cyl((0.28, 0.22, 0.96), 0.14, 0.14, 0.12, 10, mat=m["cloth_ivory"])

    # 16: Winery Ceramic Vat & Wine Banner (酒坛青幌)
    def t16(box, cyl, m):
        for sx, sz in ((-0.42, 0.42), (0.42, 0.42), (0.0, 1.08)):
            cyl((sx, 0, sz), 0.24, 0.36, 0.78, 12, mat=m["stone"])
            cyl((sx, 0, sz + 0.42), 0.20, 0.24, 0.12, 10, mat=m["cloth_red"])
        box((0.78, 0, 1.45), (0.08, 0.08, 2.9), (0, -0.18, 0), mat=m["bamboo"])
        box((1.12, 0, 2.15), (0.58, 0.05, 1.15), (0, -0.18, 0), mat=m["cloth_blue"])

    # 17: Silk Dyeing Scaffold & Cloth Drapes (锦缎晾绸高架)
    def t17(box, cyl, m):
        box((-0.95, 0, 1.55), (0.12, 0.12, 3.1), mat=m["dark_wood"])
        box((0.95, 0, 1.55), (0.12, 0.12, 3.1), mat=m["dark_wood"])
        box((0, 0, 3.05), (2.15, 0.12, 0.12), mat=m["bamboo"])
        for x, mt in ((-0.56, m["cloth_blue"]), (0.0, m["cloth_red"]), (0.56, m["cloth_gold"])):
            box((x, 0.04, 1.95), (0.44, 0.05, 2.15), mat=mt)

    fns = [t00, t01, t02, t03, t04, t05, t06, t07, t08, t09, t10, t11, t12, t13, t14, t15, t16, t17]
    for i, fn in enumerate(fns):
        make_mesh(f"totem_{i:02d}", fn, mats)


def build_landmarks_handhelds_and_figures(mats):
    # Giant Steamer Arch Finial for 百味潮汐大食坊
    def f_steamer_crown(box, cyl, m):
        cyl((0, 0, 0.35), 1.45, 1.55, 0.70, 16, mat=m["bamboo"])
        cyl((0, 0, 1.05), 1.38, 1.44, 0.68, 16, mat=m["bamboo"])
        cyl((0, 0, 1.58), 1.30, 1.38, 0.35, 16, mat=m["bamboo"])
        cyl((0, 0, 1.85), 0.32, 0.42, 0.32, 12, mat=m["bronze"])

    # Swimming Koi Cluster for 曲水茶苑
    def f_koi_cluster(box, cyl, m):
        for sx, sy, yaw in ((-0.25, -0.15, 0.2), (0.28, 0.18, -0.6), (0.0, -0.35, 1.1)):
            cyl((sx, sy, 0.0), 0.04, 0.10, 0.48, 8, (math.pi * 0.5, 0, yaw), mat=m["koi"])

    # Roaming Peddler Yoke (扁担货郎担)
    def f_yoke_peddler(box, cyl, m):
        box((0, 0, 1.25), (1.85, 0.07, 0.06), mat=m["bamboo"])
        for sx in (-0.75, 0.75):
            cyl((sx, 0, 0.65), 0.34, 0.26, 0.46, 10, mat=m["bamboo"])
            cyl((sx, 0, 1.02), 0.02, 0.02, 0.48, 6, mat=m["cloth_red"])

    # 9 Handheld Food & Keepsakes (right-hand scaled!)
    def f_hand_teacup(box, cyl, m):
        cyl((0, 0, 0.05), 0.06, 0.04, 0.09, 10, mat=m["jade"])

    def f_hand_baozi(box, cyl, m):
        cyl((0, 0, 0.05), 0.05, 0.07, 0.08, 10, mat=m["cloth_ivory"])

    def f_hand_tanghulu(box, cyl, m):
        cyl((0, 0, 0.14), 0.012, 0.012, 0.32, 6, mat=m["bamboo"])
        for z in (0.18, 0.24, 0.30):
            cyl((0, 0, z), 0.032, 0.032, 0.055, 8, mat=m["cloth_red"])

    def f_hand_fish_lantern(box, cyl, m):
        cyl((0, 0, 0.22), 0.02, 0.02, 0.42, 6, (0.35, 0, 0), mat=m["bamboo"])
        cyl((0, 0.22, 0.12), 0.12, 0.18, 0.36, 10, (math.pi * 0.5, 0, 0), mat=m["lantern"])
        box((0, 0.42, 0.12), (0.04, 0.16, 0.16), mat=m["cloth_red"])

    def f_hand_rabbit_lantern(box, cyl, m):
        cyl((0, 0, 0.18), 0.12, 0.13, 0.22, 10, mat=m["cloth_ivory"])
        for x in (-0.05, 0.05):
            box((x, 0, 0.34), (0.03, 0.03, 0.16), mat=m["lantern"])

    def f_hand_lotus_lantern(box, cyl, m):
        cyl((0, 0, 0.06), 0.16, 0.16, 0.04, 10, mat=m["bamboo_green"])
        cyl((0, 0, 0.14), 0.14, 0.09, 0.14, 10, mat=m["lantern"])

    def f_hand_fan(box, cyl, m):
        box((0, 0, 0.14), (0.28, 0.02, 0.22), (0.2, 0, 0), mat=m["cloth_ivory"])
        box((0, 0, 0.04), (0.04, 0.02, 0.12), mat=m["dark_wood"])

    def f_hand_sachet(box, cyl, m):
        cyl((0, 0, 0.06), 0.06, 0.08, 0.11, 8, mat=m["cloth_red"])
        cyl((0, 0, -0.04), 0.02, 0.02, 0.10, 6, mat=m["cloth_gold"])

    def f_hand_umbrella(box, cyl, m):
        cyl((0, 0, 0.32), 0.015, 0.015, 0.65, 6, mat=m["bamboo"])
        cyl((0, 0, 0.62), 0.03, 0.48, 0.22, 12, mat=m["cloth_red"])

    # Natural 1.83m-matched garment/headgear figure subparts
    def f_fig_robe_skirt(box, cyl, m):
        cyl((0, 0, 0.34), 0.16, 0.24, 0.68, 10, mat=m["cloth_ivory"])

    def f_fig_hair_bun(box, cyl, m):
        cyl((0, 0, 0.0), 0.11, 0.12, 0.14, 10, mat=m["hair"])
        cyl((0, -0.02, 0.10), 0.06, 0.07, 0.10, 8, mat=m["hair"])
        box((0.0, -0.02, 0.12), (0.22, 0.02, 0.02), mat=m["cloth_gold"])

    def f_fig_scholar_hat(box, cyl, m):
        cyl((0, 0, 0.02), 0.12, 0.13, 0.14, 8, mat=m["cloth_blue"])
        box((-0.18, 0, 0.02), (0.14, 0.06, 0.03), mat=m["dark_wood"])
        box((0.18, 0, 0.02), (0.14, 0.06, 0.03), mat=m["dark_wood"])

    def f_fig_straw_hat(box, cyl, m):
        cyl((0, 0, 0.04), 0.04, 0.28, 0.14, 12, mat=m["bamboo"])

    for nm, fn in [
        ("prop_steamer_crown", f_steamer_crown),
        ("prop_koi_cluster", f_koi_cluster),
        ("prop_yoke_peddler", f_yoke_peddler),
        ("hand_teacup", f_hand_teacup),
        ("hand_baozi", f_hand_baozi),
        ("hand_tanghulu", f_hand_tanghulu),
        ("hand_fish_lantern", f_hand_fish_lantern),
        ("hand_rabbit_lantern", f_hand_rabbit_lantern),
        ("hand_lotus_lantern", f_hand_lotus_lantern),
        ("hand_fan", f_hand_fan),
        ("hand_sachet", f_hand_sachet),
        ("hand_umbrella", f_hand_umbrella),
        ("fig_robe_skirt", f_fig_robe_skirt),
        ("fig_hair_bun", f_fig_hair_bun),
        ("fig_scholar_hat", f_fig_scholar_hat),
        ("fig_straw_hat", f_fig_straw_hat),
    ]:
        make_mesh(nm, fn, mats)


def export_glb():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_texcoords=True,
        export_normals=True,
    )
    print("EXPORTED_V7_GLB:", OUT_GLB, "objs=", len(bpy.context.scene.objects))


def main():
    reset_scene()
    mats = init_materials()
    build_arch_skeleton_parts(mats)
    build_18_trade_totems(mats)
    build_landmarks_handhelds_and_figures(mats)
    export_glb()


if __name__ == "__main__":
    main()
