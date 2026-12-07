#!/usr/bin/env python3
"""
Offline Blender 4.5.15 generator for Cangming Shangyuan Coastal Bazaar (V5 · 40,320 m2):
  Outputs:
    1. D:/xiaojuWorld/renewal/project/assets/bazaar/bazaar_arch_kit_v2.glb
    2. D:/xiaojuWorld/renewal/project/assets/bazaar/bazaar_props_kit_v2.glb

Coordinate convention:
  - Blender Z is Up -> Godot Y Up.
  - Blender -Y is Street Forward (+Z_godot), so placing with Transform3D(Basis.IDENTITY, ...)
    faces +Z_godot cleanly with zero extra PI flip!
  - All materials follow Mobile safety: Metallic=0.0, Roughness in [0.78, 0.92].
  - Daytime emission defaults to 0.0 on paper lanterns/windows; runtime sync_night() lights them at dusk/night!
"""

import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

OUT_DIR = r"D:\xiaojuWorld\renewal\project\assets\bazaar"
TEX_DIR = os.path.join(OUT_DIR, "textures")
ARCH_GLB = os.path.join(OUT_DIR, "bazaar_arch_kit_v2.glb")
PROPS_GLB = os.path.join(OUT_DIR, "bazaar_props_kit_v2.glb")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, tex_file: str = "", rgba=(0.8, 0.8, 0.8), rough: float = 0.86,
             emit_rgb=None, emit_strength: float = 0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = max(0.78, min(0.94, rough))
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.16

    tex_path = os.path.join(TEX_DIR, tex_file) if tex_file else ""
    if tex_path and os.path.exists(tex_path):
        tex_node = nt.nodes.new("ShaderNodeTexImage")
        tex_node.image = bpy.data.images.load(tex_path, check_existing=True)
        tex_node.interpolation = "Closest"
        nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
        if emit_rgb is not None and "Emission Color" in bsdf.inputs:
            nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = emit_strength
    else:
        bsdf.inputs["Base Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
        if emit_rgb is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (emit_rgb[0], emit_rgb[1], emit_rgb[2], 1.0)
            bsdf.inputs["Emission Strength"].default_value = emit_strength
    return mat


def init_palette():
    return {
        "tile": make_mat("Baz4_RoofTile", "tile_qinghui.png", (0.34, 0.37, 0.40), 0.86),
        "tile_cap": make_mat("Baz4_RoofWadang", "", (0.44, 0.48, 0.52), 0.84),
        "wood_old": make_mat("Baz4_WoodOld", "wood_weathered.png", (0.40, 0.29, 0.20), 0.86),
        "wood_dark": make_mat("Baz4_WoodDark", "wood_darkbrown.png", (0.27, 0.19, 0.13), 0.86),
        "wood_warm": make_mat("Baz4_WoodWarm", "", (0.58, 0.42, 0.27), 0.84),
        "wood_cloud": make_mat("Baz4_WoodCloudCarving", "wood_cloud_carving.png", (0.52, 0.36, 0.22), 0.84),
        "geshan": make_mat("Baz4_GeshanDoor", "geshan_door.png", (0.44, 0.31, 0.20), 0.85),
        "vermilion": make_mat("Baz4_Vermilion", "lacquer_vermilion.png", (0.53, 0.19, 0.15), 0.82),
        "mural": make_mat("Baz4_CaihuiMural", "mural_caihui.png", (0.20, 0.40, 0.38), 0.84),
        "plaster": make_mat("Baz4_Plaster", "plaster_lime_white.png", (0.95, 0.91, 0.82), 0.90),
        "brick": make_mat("Baz4_Qingzhuan", "wall_qingzhuan.png", (0.35, 0.38, 0.40), 0.88),
        "stone_tide": make_mat("Baz4_StoneTide", "stone_tide_base.png", (0.48, 0.49, 0.46), 0.88),
        "stone_slab": make_mat("Baz4_StoneSlab", "stone_wet_slab.png", (0.53, 0.55, 0.56), 0.84),
        "stone_plinth": make_mat("Baz4_StonePlinth", "", (0.74, 0.72, 0.67), 0.86),
        "cloth_indigo": make_mat("Baz4_ClothIndigo", "cloth_indigo.png", (0.19, 0.28, 0.45), 0.88),
        "cloth_crimson": make_mat("Baz4_ClothCrimson", "cloth_crimson.png", (0.60, 0.19, 0.17), 0.88),
        "cloth_ochre": make_mat("Baz4_ClothOchre", "cloth_ochre.png", (0.69, 0.53, 0.28), 0.88),
        "cloth_ivory": make_mat("Baz4_ClothIvory", "cloth_ivory.png", (0.85, 0.82, 0.75), 0.88),
        "cloth_jade": make_mat("Baz4_ClothJade", "", (0.28, 0.54, 0.45), 0.88),
        # Daytime default emission=0.0; runtime sync_night boosts them cleanly after sunset!
        "paper_lantern": make_mat("Baz4_PaperLantern", "paper_lantern.png", (0.94, 0.87, 0.72), 0.84, (0.98, 0.78, 0.42), 0.0),
        "paper_red": make_mat("Baz4_PaperLanternRed", "paper_lantern.png", (0.82, 0.26, 0.19), 0.84, (0.95, 0.32, 0.16), 0.0),
        "paper_window": make_mat("Baz4_PaperWindow", "paper_window.png", (0.90, 0.83, 0.69), 0.84, (0.98, 0.78, 0.42), 0.0),
        "bamboo": make_mat("Baz4_Bamboo", "bamboo_weave.png", (0.71, 0.58, 0.34), 0.86),
        "bronze": make_mat("Baz4_Bronze", "bronze_patina.png", (0.48, 0.38, 0.22), 0.80),
        "celadon": make_mat("Baz4_Celadon", "", (0.50, 0.68, 0.62), 0.78),
        "iron": make_mat("Baz4_Iron", "", (0.19, 0.20, 0.22), 0.84),
        "sugar_amber": make_mat("Baz4_SugarAmber", "", (0.85, 0.55, 0.16), 0.78),
        "fish_silver": make_mat("Baz4_FishSilver", "", (0.64, 0.73, 0.79), 0.78),
        "food_white": make_mat("Baz4_FoodWhite", "", (0.95, 0.92, 0.85), 0.86),
        "ember_glow": make_mat("Baz4_EmberGlow", "", (0.95, 0.42, 0.14), 0.80, (1.0, 0.46, 0.14), 0.85),
    }


def create_mesh_obj(name: str, mat_list):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m in mat_list:
        obj.data.materials.append(m)
    return obj


def finalize_bmesh(obj, bm: bmesh.types.BMesh, uv_scale: float = 0.8):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        f.smooth = False
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * uv_scale, co.y * uv_scale
            elif ax >= ay and ax >= az:
                u, v = co.y * uv_scale, co.z * uv_scale
            else:
                u, v = co.x * uv_scale, co.z * uv_scale
            loop[uv_layer].uv = (u, v)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def add_box(bm, center, size, mat_idx: int, rot_euler=(0.0, 0.0, 0.0)):
    sx, sy, sz = size
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    scale_m = Matrix.Diagonal((sx, sy, sz, 1.0))
    rot_m = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    xf = Matrix.Translation(Vector(center)) @ rot_m @ scale_m
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    for v in verts:
        for f in v.link_faces:
            f.material_index = mat_idx


def add_cyl(bm, p0, p1, r0: float, r1: float, segs: int, mat_idx: int):
    v0 = Vector(p0)
    v1 = Vector(p1)
    dv = v1 - v0
    length = dv.length
    if length < 1e-4:
        return
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r0, radius2=r1, depth=length
    )
    verts = res["verts"]
    rot_q = Vector((0, 0, 1)).rotation_difference(dv.normalized())
    xf = Matrix.Translation((v0 + v1) * 0.5) @ rot_q.to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    for v in verts:
        for f in v.link_faces:
            f.material_index = mat_idx


def add_hollow_ring(bm, center_xy, z0: float, z1: float, r_outer: float, r_inner: float, segs: int, mat_idx: int):
    cx, cy = center_xy
    bot_out, bot_in, top_out, top_in = [], [], [], []
    for i in range(segs):
        a = i * math.tau / segs
        ca, sa = math.cos(a), math.sin(a)
        bot_out.append(bm.verts.new((cx + ca * r_outer, cy + sa * r_outer, z0)))
        bot_in.append(bm.verts.new((cx + ca * r_inner, cy + sa * r_inner, z0)))
        top_out.append(bm.verts.new((cx + ca * r_outer, cy + sa * r_outer, z1)))
        top_in.append(bm.verts.new((cx + ca * r_inner, cy + sa * r_inner, z1)))
    for i in range(segs):
        inext = (i + 1) % segs
        for tup in (
            (bot_out[i], bot_out[inext], top_out[inext], top_out[i]),
            (top_in[i], top_in[inext], bot_in[inext], bot_in[i]),
            (top_out[i], top_out[inext], top_in[inext], top_in[i]),
            (bot_in[i], bot_in[inext], bot_out[inext], bot_out[i]),
        ):
            try:
                f = bm.faces.new(tup)
                f.material_index = mat_idx
            except ValueError:
                pass


# ==============================================================================
# 1. Architectural Kit v2 (Street forward = -Y_blender -> +Z_godot)
# ==============================================================================

def build_arch_kit():
    clear_scene()
    p = init_palette()

    # 1) arch_roof_eave_2m:
    #    Close-up visible Chinese roof eave: curved dual-tier roof slope,
    #    8 raised cylindrical 筒瓦 tile ribs, 8 carved circular 瓦当 eave-end discs,
    #    7 triangular 滴水 drip tiles between ribs, and 8 exposed square 椽头 rafters +飞椽!
    obj = create_mesh_obj("arch_roof_eave_2m", [p["tile"], p["tile_cap"], p["wood_dark"], p["wood_old"]])
    bm = bmesh.new()
    for ymid, zmid, dy, tilt in (
        (-0.34, 0.46, 0.74, 0.44),
        (-0.98, 0.22, 0.68, 0.22),
    ):
        add_box(bm, (0.0, ymid, zmid), (2.02, dy, 0.11), 0, rot_euler=(tilt, 0.0, 0.0))
        for ri in range(8):
            rx = -0.875 + ri * 0.25
            add_cyl(bm, (rx, ymid + dy * 0.44, zmid + math.sin(tilt) * dy * 0.44 + 0.065),
                    (rx, ymid - dy * 0.48, zmid - math.sin(tilt) * dy * 0.48 + 0.065),
                    0.052, 0.052, 6, 0)
    # 8 circular 瓦当 end-discs along the outer eave edge (-Y = -1.32, Z = 0.21)
    for ri in range(8):
        rx = -0.875 + ri * 0.25
        add_cyl(bm, (rx, -1.30, 0.21), (rx, -1.36, 0.20), 0.064, 0.064, 8, 1)
        add_cyl(bm, (rx, -1.35, 0.21), (rx, -1.38, 0.21), 0.032, 0.032, 6, 1)  # Relief boss
    # 7 triangular 滴水 drip lips hanging between adjacent 瓦当
    for di in range(7):
        dx = -0.75 + di * 0.25
        add_box(bm, (dx, -1.33, 0.12), (0.08, 0.05, 0.09), 1, rot_euler=(0.0, 0.785, 0.0))
    # 8 exposed square 椽头 (rafter ends) + upper飞椽 jutting beneath eave
    for ki in range(8):
        rx = -0.875 + ki * 0.25
        add_box(bm, (rx, -0.58, 0.18), (0.082, 1.24, 0.092), 3, rot_euler=(0.28, 0.0, 0.0))
    # Eave purlin + tie beam + fascia
    add_box(bm, (0.0, -0.04, 0.40), (2.02, 0.16, 0.18), 2)
    add_box(bm, (0.0, -1.24, 0.14), (2.02, 0.12, 0.07), 2)
    finalize_bmesh(obj, bm, 1.0)

    # 2) arch_roof_corner_subtle: Restrained lifted corner eave for Tea House, Tavern & Opera Stage
    obj = create_mesh_obj("arch_roof_corner_subtle", [p["tile"], p["tile_cap"], p["wood_dark"], p["wood_old"]])
    bm = bmesh.new()
    add_box(bm, (0.46, -0.46, 0.18), (1.18, 1.18, 0.11), 0, rot_euler=(0.18, 0.18, 0.0))
    add_box(bm, (0.74, -0.74, 0.29), (0.70, 0.70, 0.10), 0, rot_euler=(0.10, 0.10, -0.18))
    add_cyl(bm, (0.05, -0.05, 0.26), (1.06, -1.06, 0.42), 0.068, 0.048, 6, 0)
    add_cyl(bm, (1.02, -1.02, 0.41), (1.10, -1.10, 0.43), 0.062, 0.062, 8, 1)
    for ang in (-0.32, 0.0, 0.32):
        a = -0.785 + ang
        add_box(bm, (math.cos(a) * 0.58, math.sin(a) * 0.58, 0.08), (0.08, 0.96, 0.08), 3, rot_euler=(0.14, 0.0, a + 1.57))
    finalize_bmesh(obj, bm, 1.0)

    # 3) arch_ridge_end_plain: Classical gable ridge end cap
    obj = create_mesh_obj("arch_ridge_end_plain", [p["tile"], p["stone_plinth"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.12), (0.30, 0.28, 0.26), 0)
    add_box(bm, (0.04, 0.0, 0.29), (0.20, 0.22, 0.15), 1)
    finalize_bmesh(obj, bm, 1.0)

    # 4) arch_lattice_win_shutters: Propped-open wooden lattice window shutters
    obj = create_mesh_obj("arch_lattice_win_shutters", [p["wood_dark"], p["wood_old"], p["paper_window"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.02, 0.68), (1.88, 0.06, 1.18), 2)
    add_box(bm, (-0.95, -0.02, 0.68), (0.10, 0.12, 1.32), 0)
    add_box(bm, (0.95, -0.02, 0.68), (0.10, 0.12, 1.32), 0)
    add_box(bm, (0.0, -0.04, 1.30), (2.02, 0.14, 0.11), 0)
    add_box(bm, (0.0, -0.04, 0.06), (2.02, 0.16, 0.11), 0)
    for sx in (-0.60, 0.0, 0.60):
        add_box(bm, (sx, -0.26, 0.94), (0.56, 0.05, 0.72), 1, rot_euler=(-0.62, 0.0, 0.0))
        add_box(bm, (sx, -0.26, 0.94), (0.44, 0.02, 0.56), 2, rot_euler=(-0.62, 0.0, 0.0))
        add_cyl(bm, (sx, -0.05, 0.22), (sx, -0.44, 0.72), 0.018, 0.018, 6, 1)
    finalize_bmesh(obj, bm, 0.9)

    # 5) arch_lattice_win_1bay: Closed lattice flower-grid window
    obj = create_mesh_obj("arch_lattice_win_1bay", [p["wood_dark"], p["paper_window"]])
    bm = bmesh.new()
    add_box(bm, (0.0, -0.01, 0.66), (1.82, 0.06, 1.16), 1)
    add_box(bm, (-0.93, -0.03, 0.66), (0.10, 0.12, 1.28), 0)
    add_box(bm, (0.93, -0.03, 0.66), (0.10, 0.12, 1.28), 0)
    add_box(bm, (0.0, -0.03, 1.27), (1.98, 0.14, 0.10), 0)
    add_box(bm, (0.0, -0.03, 0.06), (1.98, 0.16, 0.10), 0)
    for mx in (-0.45, 0.0, 0.45):
        add_box(bm, (mx, -0.04, 0.66), (0.055, 0.08, 1.14), 0)
    for my in (0.42, 0.90):
        add_box(bm, (0.0, -0.04, my), (1.80, 0.07, 0.055), 0)
    finalize_bmesh(obj, bm, 0.9)

    # 6) arch_geshan_door_2m (NEW): Traditional 4-leaf Chinese Geshan lattice doors
    #    Bottom solid skirt panel + waist panel + upper carved lattice mullions + inner rice paper!
    obj = create_mesh_obj("arch_geshan_door_2m", [p["wood_dark"], p["wood_old"], p["geshan"], p["paper_window"]])
    bm = bmesh.new()
    # Outer door frame (2.0m wide x 2.38m tall)
    add_box(bm, (-0.96, -0.02, 1.19), (0.09, 0.14, 2.38), 0)
    add_box(bm, (0.96, -0.02, 1.19), (0.09, 0.14, 2.38), 0)
    add_box(bm, (0.0, -0.02, 2.35), (2.02, 0.16, 0.10), 0)
    add_box(bm, (0.0, -0.02, 0.05), (2.02, 0.16, 0.10), 0)  # Wooden threshold sill
    for leaf_i in range(4):
        lx = -0.69 + leaf_i * 0.46
        # Leaf vertical stiles
        add_box(bm, (lx - 0.19, -0.02, 1.19), (0.045, 0.07, 2.22), 0)
        add_box(bm, (lx + 0.19, -0.02, 1.19), (0.045, 0.07, 2.22), 0)
        # Solid bottom skirt board (裙板 z=0.10..0.72)
        add_box(bm, (lx, -0.01, 0.41), (0.36, 0.045, 0.62), 1)
        add_box(bm, (lx, -0.03, 0.74), (0.40, 0.065, 0.05), 0)
        # Waist panel (绦环板 z=0.76..0.96)
        add_box(bm, (lx, -0.01, 0.86), (0.36, 0.045, 0.18), 2)
        add_box(bm, (lx, -0.03, 0.97), (0.40, 0.065, 0.05), 0)
        # Upper rice paper backing + fine lattice muntins (棂心 z=1.00..2.26)
        add_box(bm, (lx, 0.01, 1.63), (0.35, 0.02, 1.24), 3)
        for mx in (-0.09, 0.0, 0.09):
            add_box(bm, (lx + mx, -0.025, 1.63), (0.024, 0.045, 1.22), 0)
        for mz in (1.24, 1.50, 1.76, 2.02):
            add_box(bm, (lx, -0.025, mz), (0.35, 0.045, 0.024), 0)
    finalize_bmesh(obj, bm, 1.0)

    # 7) arch_balcony_rail_wood: Weathered dark-brown wooden gallery railing
    obj = create_mesh_obj("arch_balcony_rail_wood", [p["wood_dark"], p["wood_old"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.09), (2.00, 0.16, 0.14), 0)
    add_box(bm, (0.0, -0.06, 0.94), (2.04, 0.13, 0.09), 1)
    add_box(bm, (0.0, -0.03, 0.56), (1.96, 0.08, 0.06), 1)
    for kx in (-0.92, -0.62, -0.31, 0.0, 0.31, 0.62, 0.92):
        add_box(bm, (kx, -0.02, 0.52), (0.065, 0.075, 0.80), 0)
    for bx in (-0.82, 0.82):
        add_box(bm, (bx, 0.24, -0.22), (0.11, 0.58, 0.12), 0, rot_euler=(-0.65, 0.0, 0.0))
    finalize_bmesh(obj, bm, 1.0)

    # 8) arch_corridor_2f_cantilever (NEW): Complete 2F cantilevered overhanging corridor
    #    Features cantilevered wood floor joists, curved corbel struts (撑拱), plank deck & carved rail!
    obj = create_mesh_obj("arch_corridor_2f_cantilever", [p["wood_dark"], p["wood_old"], p["wood_cloud"]])
    bm = bmesh.new()
    # Cantilever floor deck (2.02m wide, protruding -1.10m over street!)
    add_box(bm, (0.0, -0.55, 0.04), (2.02, 1.12, 0.10), 1)
    # 3 protruding beam joists underneath deck
    for jx in (-0.84, 0.0, 0.84):
        add_box(bm, (jx, -0.56, -0.09), (0.12, 1.16, 0.16), 0)
        # Diagonal carved brace strut (牛腿撑拱) anchoring into wall below
        add_box(bm, (jx, -0.44, -0.44), (0.11, 0.86, 0.13), 2, rot_euler=(-0.68, 0.0, 0.0))
    # Front balustrade railing + slim upper corridor posts
    add_box(bm, (0.0, -1.04, 0.14), (2.02, 0.14, 0.10), 0)
    add_box(bm, (0.0, -1.08, 0.92), (2.04, 0.12, 0.08), 1)
    add_box(bm, (0.0, -1.05, 0.52), (1.96, 0.08, 0.06), 1)
    for kx in (-0.90, -0.60, -0.30, 0.0, 0.30, 0.60, 0.90):
        add_box(bm, (kx, -1.05, 0.52), (0.065, 0.075, 0.78), 0)
    for px in (-0.94, 0.94):
        add_cyl(bm, (px, -1.02, 0.08), (px, -1.02, 2.55), 0.075, 0.070, 8, 0)
    finalize_bmesh(obj, bm, 1.0)

    # 9) arch_cloud_carving_frieze (NEW): 3D multi-layered auspicious cloud wood carving (祥云木雕挂落/雀替)
    obj = create_mesh_obj("arch_cloud_carving_frieze", [p["wood_cloud"], p["wood_dark"], p["wood_warm"]])
    bm = bmesh.new()
    # Top lintel beam + bottom carved sill
    add_box(bm, (0.0, -0.06, 0.36), (2.02, 0.12, 0.09), 1)
    add_box(bm, (0.0, -0.06, 0.04), (2.02, 0.09, 0.06), 1)
    # Center sculpted cloud plaque + 3D raised scroll curls
    add_box(bm, (0.0, -0.04, 0.20), (1.92, 0.05, 0.26), 0)
    for cx in (-0.72, -0.24, 0.24, 0.72):
        add_cyl(bm, (cx, -0.08, 0.20), (cx, -0.11, 0.20), 0.10, 0.08, 8, 2)
        add_cyl(bm, (cx - 0.10, -0.07, 0.18), (cx - 0.10, -0.10, 0.18), 0.065, 0.055, 8, 2)
        add_cyl(bm, (cx + 0.10, -0.07, 0.22), (cx + 0.10, -0.10, 0.22), 0.065, 0.055, 8, 2)
    # Corner 3D carved brackets (雀替)
    for sx in (-0.86, 0.86):
        add_box(bm, (sx, -0.10, -0.14), (0.24, 0.10, 0.32), 0)
        add_cyl(bm, (sx * 0.92, -0.13, -0.10), (sx * 0.92, -0.16, -0.10), 0.07, 0.05, 8, 2)
    finalize_bmesh(obj, bm, 1.0)

    # 10) arch_pillar_plinth_wood & arch_pillar_plinth_red:
    #     Square footing stone + octagonal carved drum stone plinth (石础) + tapered round pillar + top wood beam & 雀替!
    for mname, col_mat in (("arch_pillar_plinth_wood", p["wood_dark"]), ("arch_pillar_plinth_red", p["vermilion"])):
        obj = create_mesh_obj(mname, [col_mat, p["stone_plinth"], p["wood_dark"], p["wood_cloud"]])
        bm = bmesh.new()
        add_box(bm, (0.0, 0.0, 0.05), (0.48, 0.48, 0.10), 1)                    # Square stone pad
        add_cyl(bm, (0.0, 0.0, 0.10), (0.0, 0.0, 0.30), 0.22, 0.17, 8, 1)       # Drum stone plinth (鼓形石础)
        add_cyl(bm, (0.0, 0.0, 0.30), (0.0, 0.0, 3.40), 0.13, 0.118, 10, 0)     # Round wooden column
        add_box(bm, (0.0, 0.0, 3.36), (0.86, 0.22, 0.24), 2)                    # Top wood beam segment (木梁)
        for qx in (-0.28, 0.28):
            add_box(bm, (qx, -0.02, 3.12), (0.24, 0.10, 0.22), 3)               # Carved corner bracket (雀替)
        finalize_bmesh(obj, bm, 1.0)

    # 11) arch_caihui_eave_frieze: Opera stage / tavern bracket & painted mural band
    obj = create_mesh_obj("arch_caihui_eave_frieze", [p["mural"], p["wood_dark"], p["vermilion"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.18), (2.00, 0.18, 0.34), 0)
    for dx in (-0.66, 0.0, 0.66):
        add_box(bm, (dx, -0.14, 0.34), (0.28, 0.32, 0.10), 2)
        add_box(bm, (dx, -0.24, 0.44), (0.42, 0.48, 0.10), 1)
    finalize_bmesh(obj, bm, 1.0)

    # 12) arch_sea_pier_pile: Extended 12.2m heavy granite stone pier + thick wooden piling + cross bracing
    #     Reaches cleanly down to seafloor (y = -11.5m below deck y = +1.75m)!
    obj = create_mesh_obj("arch_sea_pier_pile", [p["stone_tide"], p["wood_dark"], p["wood_old"]])
    bm = bmesh.new()
    # Heavy masonry stone pier around waterline (-2.4m -> z in [-5.8..-2.2] relative to deck)
    add_box(bm, (0.0, 0.0, -4.40), (0.76, 0.76, 4.40), 0)
    add_box(bm, (0.0, 0.0, -2.15), (0.86, 0.86, 0.22), 0)
    # Thick round timber piling rising from stone pier up to underside of sea-street beams + deeper lower post
    add_cyl(bm, (0.0, 0.0, -11.5), (0.0, 0.0, -4.5), 0.21, 0.21, 10, 1)
    add_cyl(bm, (0.0, 0.0, -2.20), (0.0, 0.0, 0.05), 0.20, 0.19, 10, 1)
    # Cross timber tie beam & diagonal X-brace
    add_box(bm, (0.0, 0.0, -1.05), (1.45, 0.14, 0.15), 2, rot_euler=(0.0, 0.46, 0.0))
    add_box(bm, (0.0, 0.0, -1.05), (1.45, 0.14, 0.15), 2, rot_euler=(0.0, -0.46, 0.0))
    finalize_bmesh(obj, bm, 0.8)

    # 13) arch_moon_gate (NEW): Traditional whitewashed courtyard Moon Gate with Qing-tile coping
    obj = create_mesh_obj("arch_moon_gate", [p["plaster"], p["brick"], p["tile"], p["stone_plinth"]])
    bm = bmesh.new()
    # Flanking courtyard wall piers (total 5.2m wide, 2.2m center moon opening)
    add_box(bm, (-1.85, 0.0, 0.45), (1.50, 0.46, 0.90), 1)
    add_box(bm, (1.85, 0.0, 0.45), (1.50, 0.46, 0.90), 1)
    add_box(bm, (-1.85, 0.0, 1.95), (1.50, 0.42, 2.10), 0)
    add_box(bm, (1.85, 0.0, 1.95), (1.50, 0.42, 2.10), 0)
    add_box(bm, (0.0, 0.0, 2.75), (2.20, 0.42, 0.65), 0)
    # Stone threshold & tiled coping ridge
    add_box(bm, (0.0, 0.0, 0.10), (2.30, 0.56, 0.20), 3)
    add_box(bm, (0.0, -0.18, 3.16), (5.50, 0.45, 0.12), 2, rot_euler=(0.35, 0.0, 0.0))
    add_box(bm, (0.0, 0.18, 3.16), (5.50, 0.45, 0.12), 2, rot_euler=(-0.35, 0.0, 0.0))
    finalize_bmesh(obj, bm, 1.0)

    # 14) arch_cloth_dry_2f
    obj = create_mesh_obj("arch_cloth_dry_2f", [p["bamboo"], p["wood_dark"], p["cloth_indigo"], p["cloth_crimson"]])
    bm = bmesh.new()
    add_cyl(bm, (-1.15, 0.0, 0.10), (-1.15, -0.95, 0.36), 0.04, 0.04, 8, 1)
    add_cyl(bm, (1.15, 0.0, 0.10), (1.15, -0.95, 0.36), 0.04, 0.04, 8, 1)
    add_cyl(bm, (-1.35, -0.88, 0.34), (1.35, -0.88, 0.34), 0.038, 0.038, 8, 0)
    add_box(bm, (-0.52, -0.90, -0.68), (0.84, 0.05, 1.98), 2, rot_euler=(0.05, 0.0, 0.0))
    add_box(bm, (0.50, -0.92, -0.52), (0.80, 0.05, 1.66), 3, rot_euler=(-0.06, 0.0, 0.0))
    finalize_bmesh(obj, bm, 1.0)

    # 15) arch_tea_flag
    obj = create_mesh_obj("arch_tea_flag", [p["bamboo"], p["cloth_indigo"], p["cloth_ivory"]])
    bm = bmesh.new()
    add_cyl(bm, (0.0, 0.0, 0.0), (0.0, -1.65, 0.72), 0.032, 0.024, 8, 0)
    add_box(bm, (0.0, -1.32, -0.18), (0.04, 0.62, 1.38), 1, rot_euler=(0.12, 0.0, 0.0))
    add_box(bm, (0.0, -1.32, 0.18), (0.05, 0.44, 0.44), 2, rot_euler=(0.12, 0.0, 0.0))
    finalize_bmesh(obj, bm, 1.0)

    # 16) arch_paifang_3bay
    obj = create_mesh_obj("arch_paifang_3bay", [p["wood_dark"], p["vermilion"], p["stone_plinth"], p["tile"], p["wood_old"], p["celadon"]])
    bm = bmesh.new()
    pillar_xs = (-4.8, -2.9, 2.9, 4.8)
    pillar_hs = (4.6, 5.8, 5.8, 4.6)
    for px, ph in zip(pillar_xs, pillar_hs):
        add_box(bm, (px, 0.0, 0.35), (0.64, 0.95, 0.70), 2)
        add_cyl(bm, (px, 0.0, 0.70), (px, 0.0, ph), 0.18, 0.16, 10, 0 if abs(px) > 3.5 else 1)
    add_box(bm, (0.0, 0.0, 4.75), (6.10, 0.34, 0.32), 1)
    add_box(bm, (0.0, 0.0, 5.38), (6.10, 0.28, 0.26), 0)
    add_box(bm, (0.0, 0.0, 5.06), (2.20, 0.24, 0.48), 5)
    for sx in (-3.85, 3.85):
        add_box(bm, (sx, 0.0, 3.85), (2.05, 0.26, 0.26), 0)
        add_box(bm, (sx, 0.0, 4.35), (2.05, 0.22, 0.20), 4)
    for (cx, w_roof, h_roof, d_roof) in ((0.0, 7.2, 6.00, 2.2), (-3.85, 2.8, 4.72, 1.8), (3.85, 2.8, 4.72, 1.8)):
        for side_s in (-1.0, 1.0):
            add_box(bm, (cx, side_s * d_roof * 0.28, h_roof + 0.22), (w_roof, d_roof * 0.62, 0.13), 3,
                    rot_euler=(-side_s * 0.42, 0.0, 0.0))
        add_box(bm, (cx, 0.0, h_roof + 0.56), (w_roof + 0.16, 0.24, 0.22), 3)
    finalize_bmesh(obj, bm, 1.0)

    # 17) arch_shop_planks_stacked
    obj = create_mesh_obj("arch_shop_planks_stacked", [p["wood_old"], p["wood_dark"]])
    bm = bmesh.new()
    for i in range(4):
        add_box(bm, (i * 0.07, 0.0, 0.92), (0.05, 0.46, 1.82), i % 2, rot_euler=(0.0, -0.06 * i, 0.0))
    finalize_bmesh(obj, bm, 1.0)

    bpy.ops.export_scene.gltf(
        filepath=ARCH_GLB, export_format="GLB", export_yup=True,
        export_apply=True, export_normals=True, export_materials="EXPORT", use_selection=False,
    )
    print(f"ARCH_KIT_V2_BUILT: {ARCH_GLB} bytes={os.path.getsize(ARCH_GLB)} objs={len(bpy.data.objects)}")


# ==============================================================================
# 2. Craft-Driven Stalls, Vendor Held Props, Fish Parade & Courtyard Props
# ==============================================================================

def build_props_kit():
    clear_scene()
    p = init_palette()

    # 1) prop_stall_steamer: Brick stove + 5-tier bamboo steamer tower (open top w/ buns; lid held by animated vendor!)
    obj = create_mesh_obj("prop_stall_steamer", [p["brick"], p["iron"], p["bamboo"], p["food_white"], p["wood_old"], p["ember_glow"]])
    bm = bmesh.new()
    add_box(bm, (-0.36, 0.0, 0.42), (1.06, 0.88, 0.84), 0)
    add_box(bm, (-0.36, -0.45, 0.24), (0.36, 0.06, 0.28), 5)
    add_cyl(bm, (-0.36, 0.0, 0.84), (-0.36, 0.0, 0.96), 0.42, 0.46, 12, 1)
    for tier in range(5):
        z0 = 0.96 + tier * 0.20
        add_hollow_ring(bm, (-0.36, 0.0), z0, z0 + 0.19, 0.36, 0.30, 12, 2)
    for bx, by in ((-0.46, -0.08), (-0.26, -0.08), (-0.36, 0.10), (-0.34, -0.18)):
        add_box(bm, (bx, by, 1.90), (0.14, 0.14, 0.11), 3)
    add_box(bm, (0.68, 0.0, 0.42), (0.94, 0.78, 0.84), 4)
    add_cyl(bm, (0.68, 0.0, 0.85), (0.68, 0.0, 1.32), 0.26, 0.26, 10, 2)
    finalize_bmesh(obj, bm, 1.2)

    # 2) prop_stall_sugar: Smooth light stone slab + amber sugar fish/dragon + copper pot + straw skewer rack
    obj = create_mesh_obj("prop_stall_sugar", [p["wood_old"], p["stone_plinth"], p["bronze"], p["sugar_amber"], p["bamboo"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.41), (1.42, 0.72, 0.82), 0)
    add_box(bm, (-0.14, -0.02, 0.85), (0.84, 0.62, 0.08), 1)
    add_box(bm, (-0.18, -0.04, 0.90), (0.34, 0.16, 0.025), 3, rot_euler=(0.0, 0.0, 0.3))
    add_box(bm, (0.02, -0.08, 0.90), (0.16, 0.24, 0.025), 3, rot_euler=(0.0, 0.0, -0.5))
    add_hollow_ring(bm, (0.46, 0.05), 0.82, 1.04, 0.17, 0.13, 10, 2)
    add_box(bm, (0.46, 0.05, 0.88), (0.24, 0.24, 0.05), 3)  # Molten sugar inside pot
    add_cyl(bm, (-0.64, -0.24, 0.82), (-0.64, -0.24, 1.22), 0.09, 0.11, 8, 4)
    for sx, sy, ang in ((-0.68, -0.26, 0.22), (-0.60, -0.22, -0.18), (-0.64, -0.18, 0.12)):
        add_cyl(bm, (sx, sy, 1.18), (sx + math.sin(ang) * 0.22, sy - 0.08, 1.56), 0.012, 0.012, 6, 4)
        add_box(bm, (sx + math.sin(ang) * 0.24, sy - 0.09, 1.60), (0.16, 0.03, 0.16), 3)
    finalize_bmesh(obj, bm, 1.2)

    # 3) prop_stall_yuanxiao: Deep boiling pot w/ floating yuanxiao + filling jars + flour bamboo tray + stacked bowls
    obj = create_mesh_obj("prop_stall_yuanxiao", [p["brick"], p["iron"], p["bamboo"], p["food_white"], p["bronze"], p["stone_tide"]])
    bm = bmesh.new()
    add_box(bm, (-0.56, 0.0, 0.42), (0.90, 0.82, 0.84), 0)
    add_hollow_ring(bm, (-0.56, 0.0), 0.84, 1.18, 0.34, 0.27, 12, 1)
    # Floating white yuanxiao balls in hot broth inside deep pot!
    add_cyl(bm, (-0.56, 0.0, 1.00), (-0.56, 0.0, 1.05), 0.27, 0.27, 12, 3)
    for bx, by in ((-0.62, -0.08), (-0.48, 0.04), (-0.58, 0.11), (-0.46, -0.10)):
        add_cyl(bm, (bx, by, 1.05), (bx, by, 1.11), 0.045, 0.045, 8, 3)
    add_box(bm, (0.52, 0.0, 0.42), (1.16, 0.82, 0.84), 4)
    add_hollow_ring(bm, (0.36, -0.02), 0.84, 0.96, 0.38, 0.33, 14, 2)
    add_cyl(bm, (0.36, -0.02, 0.84), (0.36, -0.02, 0.88), 0.34, 0.34, 14, 3)
    for yx, yy in ((0.24, -0.10), (0.38, 0.06), (0.48, -0.12), (0.28, 0.12), (0.42, 0.16)):
        add_cyl(bm, (yx, yy, 0.88), (yx, yy, 0.95), 0.045, 0.045, 8, 3)
    add_cyl(bm, (0.86, 0.16, 0.84), (0.86, 0.16, 1.12), 0.12, 0.10, 10, 4)
    for bi in range(4):
        add_hollow_ring(bm, (0.86, -0.22), 0.84 + bi * 0.075, 0.91 + bi * 0.075, 0.105, 0.075, 10, 5)
    finalize_bmesh(obj, bm, 1.3)

    # 4) prop_stall_sachet
    obj = create_mesh_obj("prop_stall_sachet", [p["wood_old"], p["wood_warm"], p["bamboo"], p["cloth_crimson"], p["cloth_indigo"], p["cloth_ochre"], p["cloth_jade"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.38), (1.30, 0.62, 0.76), 0)
    for sx in (-0.56, 0.56):
        add_box(bm, (sx, -0.16, 1.24), (0.07, 0.07, 0.96), 0)
    add_cyl(bm, (-0.64, -0.16, 1.66), (0.64, -0.16, 1.66), 0.025, 0.025, 8, 2)
    add_cyl(bm, (-0.64, -0.16, 1.26), (0.64, -0.16, 1.26), 0.025, 0.025, 8, 2)
    for k, hx in enumerate((-0.44, -0.22, 0.0, 0.22, 0.44)):
        add_box(bm, (hx, -0.16, 1.48), (0.11, 0.06, 0.14), 3 + (k % 4))
        add_box(bm, (hx, -0.16, 1.08), (0.11, 0.06, 0.14), 3 + ((k + 2) % 4))
    add_box(bm, (-0.28, 0.62, 0.34), (0.44, 0.36, 0.07), 1)
    for lx, ly in ((-0.44, 0.48), (-0.12, 0.48), (-0.44, 0.76), (-0.12, 0.76)):
        add_box(bm, (lx, ly, 0.16), (0.06, 0.06, 0.32), 0)
    add_hollow_ring(bm, (0.36, 0.58), 0.0, 0.28, 0.22, 0.18, 10, 2)
    finalize_bmesh(obj, bm, 1.3)

    # 5) prop_stall_lantern_rack: Tall ascending bamboo rack + fish/rabbit lanterns + half-woven bamboo ribs
    obj = create_mesh_obj("prop_stall_lantern_rack", [p["bamboo"], p["wood_old"], p["paper_lantern"], p["paper_red"], p["cloth_crimson"], p["cloth_ochre"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.39), (1.76, 0.78, 0.78), 1)
    add_hollow_ring(bm, (-0.40, -0.05), 0.78, 1.04, 0.17, 0.155, 8, 0)
    add_hollow_ring(bm, (0.32, 0.05), 0.78, 0.98, 0.14, 0.125, 8, 0)
    for px in (-0.82, 0.82):
        add_cyl(bm, (px, -0.22, 0.76), (px, -0.22, 2.95), 0.036, 0.028, 8, 0)
    add_cyl(bm, (-0.98, -0.22, 2.86), (0.98, -0.22, 2.86), 0.034, 0.034, 8, 0)
    add_cyl(bm, (-0.94, -0.22, 1.72), (0.94, -0.22, 1.72), 0.030, 0.030, 8, 0)
    add_box(bm, (-0.42, -0.22, 2.48), (0.48, 0.20, 0.26), 2)
    add_box(bm, (-0.72, -0.22, 2.48), (0.18, 0.06, 0.30), 3)
    add_box(bm, (0.38, -0.22, 2.50), (0.28, 0.22, 0.24), 5)
    for cx, mat_l in ((-0.52, 2), (0.0, 3), (0.52, 2)):
        add_cyl(bm, (cx, -0.22, 1.24), (cx, -0.22, 1.56), 0.12, 0.15, 8, mat_l)
    finalize_bmesh(obj, bm, 1.4)

    # 6) prop_stall_umbrella
    obj = create_mesh_obj("prop_stall_umbrella", [p["wood_old"], p["bamboo"], p["cloth_crimson"], p["cloth_ivory"], p["cloth_jade"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.36), (1.42, 0.66, 0.72), 0)
    add_cyl(bm, (-0.48, -0.05, 0.72), (-0.48, -0.35, 1.65), 0.025, 0.025, 6, 1)
    add_cyl(bm, (-0.48, -0.35, 1.65), (-0.48, -0.45, 1.82), 0.52, 0.04, 10, 2)
    add_cyl(bm, (0.42, 0.08, 0.72), (0.48, -0.22, 1.48), 0.025, 0.025, 6, 1)
    add_cyl(bm, (0.48, -0.22, 1.48), (0.50, -0.30, 1.65), 0.46, 0.04, 10, 3)
    add_hollow_ring(bm, (0.02, 0.14), 0.72, 1.18, 0.16, 0.13, 8, 1)
    for ux in (-0.04, 0.06):
        add_cyl(bm, (ux, 0.14, 0.75), (ux + 0.04, 0.08, 1.62), 0.055, 0.02, 8, 4)
    finalize_bmesh(obj, bm, 1.2)

    # 7) prop_stall_bamboo_craft
    obj = create_mesh_obj("prop_stall_bamboo_craft", [p["bamboo"], p["wood_old"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.32), (1.60, 0.78, 0.64), 1)
    add_hollow_ring(bm, (-0.46, 0.0), 0.64, 1.06, 0.22, 0.18, 10, 0)
    add_hollow_ring(bm, (0.12, -0.10), 0.64, 0.80, 0.28, 0.24, 12, 0)
    add_cyl(bm, (0.54, 0.05, 0.64), (0.54, 0.05, 0.86), 0.28, 0.03, 10, 0)
    add_hollow_ring(bm, (-0.46, -0.45), 0.0, 0.46, 0.20, 0.16, 10, 0)
    finalize_bmesh(obj, bm, 1.4)

    # 8) prop_stall_cloth
    obj = create_mesh_obj("prop_stall_cloth", [p["wood_old"], p["cloth_indigo"], p["cloth_crimson"], p["cloth_ochre"], p["cloth_ivory"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.40), (1.50, 0.74, 0.80), 0)
    for i, bx in enumerate((-0.48, -0.16, 0.16, 0.48)):
        add_cyl(bm, (bx, -0.16, 0.82), (bx, 0.16, 1.38), 0.11, 0.11, 10, 1 + i)
    finalize_bmesh(obj, bm, 1.2)

    # 9) prop_stall_tea_table
    obj = create_mesh_obj("prop_stall_tea_table", [p["wood_old"], p["wood_warm"], p["iron"], p["celadon"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.72), (1.28, 0.82, 0.07), 1)
    for lx, ly in ((-0.52, -0.32), (0.52, -0.32), (-0.52, 0.32), (0.52, 0.32)):
        add_box(bm, (lx, ly, 0.34), (0.09, 0.09, 0.68), 0)
    for by in (-0.64, 0.64):
        add_box(bm, (0.0, by, 0.42), (1.22, 0.30, 0.07), 1)
        for lx in (-0.48, 0.48):
            add_box(bm, (lx, by, 0.20), (0.08, 0.22, 0.40), 0)
    add_cyl(bm, (-0.18, 0.0, 0.76), (-0.18, 0.0, 0.94), 0.11, 0.08, 10, 2)
    for cx, cy in ((0.18, -0.12), (0.24, 0.14)):
        add_cyl(bm, (cx, cy, 0.76), (cx, cy, 0.84), 0.045, 0.055, 8, 3)
    finalize_bmesh(obj, bm, 1.2)

    # 10) prop_fish_baskets
    obj = create_mesh_obj("prop_fish_baskets", [p["bamboo"], p["fish_silver"]])
    bm = bmesh.new()
    for cx, cy in ((-0.34, 0.0), (0.34, 0.06)):
        add_hollow_ring(bm, (cx, cy), 0.04, 0.56, 0.28, 0.23, 12, 0)
        add_cyl(bm, (cx, cy, 0.0), (cx, cy, 0.05), 0.26, 0.28, 12, 0)
        add_box(bm, (cx, cy, 0.44), (0.34, 0.12, 0.08), 1, rot_euler=(0.0, 0.25, 0.4))
    finalize_bmesh(obj, bm, 1.5)

    # 11) prop_peddler_yoke
    obj = create_mesh_obj("prop_peddler_yoke", [p["wood_warm"], p["wood_dark"], p["cloth_crimson"], p["paper_lantern"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 1.06), (2.06, 0.08, 0.06), 0)
    for sx in (-0.80, 0.80):
        add_box(bm, (sx, 0.0, 0.27), (0.56, 0.46, 0.54), 1)
        add_box(bm, (sx, 0.0, 0.79), (0.04, 0.04, 0.54), 0)
        add_box(bm, (sx, 0.0, 0.59), (0.24, 0.24, 0.16), 2 if sx < 0 else 3)
    finalize_bmesh(obj, bm, 1.2)

    # 12) prop_shop_hearth_inside
    obj = create_mesh_obj("prop_shop_hearth_inside", [p["brick"], p["iron"], p["ember_glow"], p["wood_warm"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.46), (1.90, 0.90, 0.92), 0)
    add_box(bm, (0.0, -0.46, 0.28), (0.52, 0.06, 0.34), 2)
    add_cyl(bm, (-0.42, 0.0, 0.92), (-0.42, 0.0, 1.12), 0.38, 0.42, 12, 1)
    add_cyl(bm, (0.48, 0.0, 0.92), (0.48, 0.0, 1.06), 0.26, 0.26, 10, 3)
    finalize_bmesh(obj, bm, 1.0)

    # 13) prop_wooden_fishing_boat & 14) prop_sail_junk
    obj = create_mesh_obj("prop_wooden_fishing_boat", [p["wood_dark"], p["wood_warm"], p["bamboo"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.18), (1.75, 5.40, 0.44), 0)
    add_box(bm, (0.0, -3.15, 0.32), (1.10, 1.35, 0.46), 0, rot_euler=(0.14, 0.0, 0.0))
    add_box(bm, (0.0, 3.15, 0.30), (1.20, 1.30, 0.44), 0, rot_euler=(-0.12, 0.0, 0.0))
    for sx in (-0.82, 0.82):
        add_box(bm, (sx, 0.0, 0.56), (0.14, 5.20, 0.36), 1)
    add_cyl(bm, (0.0, 0.30, 1.02), (0.0, 1.90, 1.02), 0.72, 0.72, 8, 2)
    finalize_bmesh(obj, bm, 0.9)

    obj = create_mesh_obj("prop_sail_junk", [p["wood_dark"], p["wood_warm"], p["cloth_ochre"], p["paper_red"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.28), (2.75, 8.80, 0.85), 0)
    add_box(bm, (0.0, -5.00, 0.58), (1.75, 2.20, 0.85), 0, rot_euler=(0.16, 0.0, 0.0))
    add_box(bm, (0.0, 5.00, 0.78), (2.10, 2.00, 1.15), 1)
    add_cyl(bm, (0.0, -0.60, 0.65), (0.0, -0.60, 7.60), 0.13, 0.08, 8, 1)
    add_box(bm, (0.0, -0.80, 4.40), (0.10, 3.60, 4.10), 2, rot_euler=(0.0, 0.0, 0.08))
    add_cyl(bm, (0.0, 4.95, 2.05), (0.0, 4.95, 2.55), 0.24, 0.24, 8, 3)
    finalize_bmesh(obj, bm, 0.8)

    # 15..18) Lanterns
    for lname, m_paper in (("prop_lantern_round", p["paper_lantern"]), ("prop_lantern_red", p["paper_red"])):
        obj = create_mesh_obj(lname, [m_paper, p["wood_dark"], p["bamboo"]])
        bm = bmesh.new()
        add_cyl(bm, (0.0, 0.0, 0.08), (0.0, 0.0, 0.50), 0.16, 0.21, 10, 0)
        add_cyl(bm, (0.0, 0.0, 0.50), (0.0, 0.0, 0.56), 0.14, 0.12, 10, 1)
        add_cyl(bm, (0.0, 0.0, 0.02), (0.0, 0.0, 0.08), 0.12, 0.14, 10, 1)
        add_cyl(bm, (0.0, 0.0, -0.16), (0.0, 0.0, 0.02), 0.04, 0.02, 8, 2)
        finalize_bmesh(obj, bm, 1.8)

    obj = create_mesh_obj("prop_lantern_fish", [p["paper_lantern"], p["paper_red"], p["bamboo"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.20), (0.58, 0.22, 0.28), 0)
    add_box(bm, (-0.36, 0.0, 0.20), (0.20, 0.06, 0.34), 1)
    add_box(bm, (0.24, 0.0, 0.26), (0.14, 0.25, 0.14), 1)
    finalize_bmesh(obj, bm, 1.8)

    obj = create_mesh_obj("prop_lantern_rabbit", [p["paper_lantern"], p["cloth_crimson"], p["wood_warm"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.16), (0.26, 0.38, 0.24), 0)
    add_box(bm, (0.0, -0.22, 0.28), (0.20, 0.20, 0.18), 0)
    add_box(bm, (-0.06, -0.20, 0.44), (0.055, 0.07, 0.17), 1, rot_euler=(0.14, 0.0, 0.0))
    add_box(bm, (0.06, -0.20, 0.44), (0.055, 0.07, 0.17), 1, rot_euler=(0.14, 0.0, 0.0))
    add_box(bm, (0.0, 0.0, 0.02), (0.20, 0.32, 0.05), 2)
    finalize_bmesh(obj, bm, 1.8)

    # 19..22) V5 Animated Vendor Held Props (Steamer lid, Sugar-painting copper ladle, Yuanxiao scoop, Half-woven lantern)
    obj = create_mesh_obj("prop_held_steamer_lid", [p["bamboo"], p["wood_dark"]])
    bm = bmesh.new()
    add_cyl(bm, (0.0, -0.18, 0.0), (0.0, -0.18, 0.14), 0.33, 0.09, 12, 0)
    add_box(bm, (0.0, -0.18, 0.16), (0.14, 0.05, 0.06), 1)
    finalize_bmesh(obj, bm, 1.5)

    obj = create_mesh_obj("prop_held_sugar_ladle", [p["bronze"], p["wood_old"]])
    bm = bmesh.new()
    add_cyl(bm, (0.0, 0.0, 0.0), (0.0, -0.44, -0.06), 0.015, 0.013, 8, 1)  # Handle
    add_cyl(bm, (0.0, -0.46, -0.08), (0.0, -0.46, -0.01), 0.065, 0.078, 10, 0)  # Copper sugar spoon cup
    finalize_bmesh(obj, bm, 1.8)

    obj = create_mesh_obj("prop_held_soup_ladle", [p["bronze"], p["bamboo"]])
    bm = bmesh.new()
    add_cyl(bm, (0.0, 0.0, 0.0), (0.0, -0.52, -0.08), 0.016, 0.014, 8, 1)
    add_cyl(bm, (0.0, -0.54, -0.11), (0.0, -0.54, -0.04), 0.085, 0.10, 10, 0)
    finalize_bmesh(obj, bm, 1.8)

    obj = create_mesh_obj("prop_held_lantern_craft", [p["bamboo"], p["paper_lantern"], p["paper_red"]])
    bm = bmesh.new()
    add_cyl(bm, (0.0, -0.18, 0.0), (0.0, -0.18, 0.28), 0.11, 0.14, 8, 1)
    add_hollow_ring(bm, (0.0, -0.18), 0.02, 0.26, 0.145, 0.135, 8, 0)
    add_box(bm, (0.0, -0.18, -0.05), (0.04, 0.04, 0.12), 2)
    finalize_bmesh(obj, bm, 1.8)

    # 23..25) V5 Fish-Lantern Parade Props (Big lead fish dragon lantern, Pole fish lantern, Brass gong)
    obj = create_mesh_obj("prop_parade_big_fish", [p["bamboo"], p["paper_lantern"], p["paper_red"], p["cloth_ochre"]])
    bm = bmesh.new()
    # Two vertical carrying poles + giant glowing red-gold fish body (~1.95m long along Y)
    add_cyl(bm, (0.0, -0.65, -0.45), (0.0, -0.65, 1.05), 0.026, 0.024, 8, 0)
    add_cyl(bm, (0.0, 0.55, -0.45), (0.0, 0.55, 1.05), 0.026, 0.024, 8, 0)
    add_box(bm, (0.0, -0.05, 1.18), (0.48, 1.25, 0.58), 2)
    add_box(bm, (0.0, -0.82, 1.22), (0.38, 0.42, 0.46), 1)  # Fish head
    add_box(bm, (0.0, 0.84, 1.18), (0.10, 0.55, 0.68), 2)   # Flowing tail fin
    add_box(bm, (0.0, -0.05, 1.56), (0.08, 0.72, 0.24), 3)  # Dorsal crest
    finalize_bmesh(obj, bm, 1.5)

    obj = create_mesh_obj("prop_parade_fish_pole", [p["bamboo"], p["paper_lantern"], p["paper_red"]])
    bm = bmesh.new()
    add_cyl(bm, (0.0, -0.10, -0.25), (0.0, -0.28, 1.35), 0.020, 0.016, 8, 0)
    add_box(bm, (0.0, -0.28, 1.48), (0.28, 0.78, 0.34), 1)
    add_box(bm, (0.0, 0.22, 1.48), (0.06, 0.30, 0.40), 2)
    add_box(bm, (0.0, -0.28, 1.70), (0.06, 0.38, 0.14), 2)
    finalize_bmesh(obj, bm, 1.6)

    obj = create_mesh_obj("prop_parade_gong", [p["bronze"], p["wood_dark"], p["cloth_crimson"]])
    bm = bmesh.new()
    add_cyl(bm, (0.0, -0.22, 0.0), (0.0, -0.26, 0.0), 0.24, 0.24, 14, 0)
    add_cyl(bm, (0.0, -0.25, 0.0), (0.0, -0.27, 0.0), 0.08, 0.06, 10, 0)
    add_cyl(bm, (0.0, -0.24, 0.24), (0.0, -0.12, 0.36), 0.015, 0.015, 6, 1)
    finalize_bmesh(obj, bm, 1.4)

    # 26..28) Courtyard & Workshop Props (Dye vat, Kiln porcelain shelf, Taihu rockery)
    obj = create_mesh_obj("prop_dye_vat", [p["stone_tide"], p["cloth_indigo"], p["cloth_crimson"]])
    bm = bmesh.new()
    add_hollow_ring(bm, (0.0, 0.0), 0.0, 0.72, 0.56, 0.44, 14, 0)
    add_cyl(bm, (0.0, 0.0, 0.02), (0.0, 0.0, 0.54), 0.45, 0.45, 14, 1)
    add_box(bm, (0.0, -0.48, 0.66), (0.38, 0.10, 0.46), 1)
    finalize_bmesh(obj, bm, 1.2)

    obj = create_mesh_obj("prop_kiln_display", [p["wood_old"], p["celadon"], p["stone_plinth"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.85), (1.50, 0.46, 0.06), 0)
    add_box(bm, (0.0, 0.0, 1.45), (1.50, 0.46, 0.06), 0)
    for sx in (-0.68, 0.68):
        add_box(bm, (sx, 0.0, 0.90), (0.08, 0.44, 1.80), 0)
    for px in (-0.42, 0.0, 0.42):
        add_cyl(bm, (px, 0.0, 0.88), (px, 0.0, 1.24), 0.09, 0.11, 10, 1)
        add_cyl(bm, (px, 0.0, 1.48), (px, 0.0, 1.76), 0.10, 0.07, 10, 2 if px == 0.0 else 1)
    finalize_bmesh(obj, bm, 1.2)

    obj = create_mesh_obj("prop_courtyard_rockery", [p["stone_plinth"], p["stone_tide"]])
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.24), (1.80, 1.40, 0.48), 1)
    add_box(bm, (-0.18, 0.08, 1.05), (0.78, 0.64, 1.25), 0, rot_euler=(0.08, -0.14, 0.22))
    add_box(bm, (0.34, -0.12, 0.85), (0.58, 0.54, 0.88), 0, rot_euler=(-0.10, 0.16, -0.18))
    finalize_bmesh(obj, bm, 1.0)

    bpy.ops.export_scene.gltf(
        filepath=PROPS_GLB, export_format="GLB", export_yup=True,
        export_apply=True, export_normals=True, export_materials="EXPORT", use_selection=False,
    )
    print(f"PROPS_KIT_V2_BUILT: {PROPS_GLB} bytes={os.path.getsize(PROPS_GLB)} objs={len(bpy.data.objects)}")


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    build_arch_kit()
    build_props_kit()


if __name__ == "__main__":
    main()
