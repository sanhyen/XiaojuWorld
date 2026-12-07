#!/usr/bin/env python3
"""
Offline Blender 4.5.15 procedural hero mesh generator for XiaojuWorld Haien Park v20.
Produces sculpted faceted micro-voxel/low-poly coastal meshes coherent with the
16x16 pixel-art world while obeying Vulkan Forward Mobile anti-black-face rules:
  - metallic = 0.0
  - roughness in [0.76, 0.90]
  - flat-faceted clean normals, single multi-node GLB (export_yup=True).

Usage:
  blender.exe --background --python D:/xiaojuWorld/renewal/tools/build_haien_hero_glb.py
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "renewal", "project", "assets", "haien")
OUT_GLB = os.path.join(OUT_DIR, "haien_hero_kit.glb")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, rgba, rough: float = 0.82, emit_rgb=None, emit_strength: float = 0.0, alpha: float = 1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    r, g, b = rgba[0], rgba[1], rgba[2]
    bsdf.inputs["Base Color"].default_value = (r, g, b, alpha)
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = max(0.76, min(0.95, rough))
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.28
    if "Alpha" in bsdf.inputs and alpha < 0.99:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else mat.blend_method
    if emit_rgb is not None and emit_strength > 0.0 and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (emit_rgb[0], emit_rgb[1], emit_rgb[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    return mat


def init_palette():
    return {
        "ivory": make_mat("HaienHero_Ivory", (0.91, 0.88, 0.82), 0.80),
        "limestone": make_mat("HaienHero_Limestone", (0.87, 0.82, 0.75), 0.84),
        "whale_ivory": make_mat("HaienHero_WhaleIvory", (0.94, 0.93, 0.89), 0.78),
        "whale_belly": make_mat("HaienHero_WhaleBelly", (0.85, 0.91, 0.92), 0.80),
        "whale_aqua": make_mat("HaienHero_WhaleAqua", (0.42, 0.74, 0.78), 0.78),
        "whale_eye": make_mat("HaienHero_WhaleEye", (0.14, 0.19, 0.26), 0.82),
        "slate_blue": make_mat("HaienHero_SlateBlue", (0.26, 0.35, 0.44), 0.78),
        "indigo_dome": make_mat("HaienHero_IndigoDome", (0.18, 0.24, 0.38), 0.80),
        "verdigris": make_mat("HaienHero_Verdigris", (0.40, 0.52, 0.47), 0.80),
        "terracotta": make_mat("HaienHero_Terracotta", (0.68, 0.41, 0.34), 0.84),
        "coral_cushion": make_mat("HaienHero_CoralCushion", (0.80, 0.51, 0.45), 0.84),
        "butter": make_mat("HaienHero_Butter", (0.88, 0.79, 0.60), 0.82),
        "sand_timber": make_mat("HaienHero_SandTimber", (0.72, 0.59, 0.44), 0.82),
        "dark_timber": make_mat("HaienHero_DarkTimber", (0.40, 0.29, 0.22), 0.84),
        "brass": make_mat("HaienHero_Brass", (0.78, 0.64, 0.36), 0.76),
        "wrought_iron": make_mat("HaienHero_WroughtIron", (0.20, 0.26, 0.29), 0.80),
        "sail_cloth": make_mat("HaienHero_SailCloth", (0.93, 0.90, 0.83), 0.88),
        "glow_amber": make_mat("HaienHero_GlowAmber", (0.98, 0.84, 0.54), 0.78, (0.98, 0.82, 0.48), 0.85),
        "glow_aqua": make_mat("HaienHero_GlowAqua", (0.64, 0.92, 0.96), 0.78, (0.48, 0.88, 0.96), 0.85),
        "glass_clear": make_mat("HaienHero_GlassClear", (0.74, 0.90, 0.96), 0.78, alpha=0.22),
    }


def create_mesh_obj(name: str, mat_list):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m in mat_list:
        obj.data.materials.append(m)
    return obj


def finalize_bmesh(obj, bm: bmesh.types.BMesh):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = False  # crisp faceted voxel-coherent shading
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def add_box(bm: bmesh.types.BMesh, center, size, mat_idx: int, rot_euler=(0.0, 0.0, 0.0), loc_basis=None):
    sx, sy, sz = size
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    scale_m = Matrix.Diagonal((sx, sy, sz, 1.0))
    if loc_basis is not None:
        rot_m = loc_basis.to_4x4()
    else:
        from mathutils import Euler
        rot_m = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    xf = Matrix.Translation(Vector(center)) @ rot_m @ scale_m
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    for v in verts:
        for f in v.link_faces:
            f.material_index = mat_idx


def add_prism_loft(bm: bmesh.types.BMesh, sections, mat_idx: int, closed_caps: bool = True):
    """
    sections: list of list of Vector (each section must have identical vertex count >= 3)
    """
    if len(sections) < 2:
        return
    n_ring = len(sections[0])
    rings = []
    for sec in sections:
        ring = [bm.verts.new(Vector(p)) for p in sec]
        rings.append(ring)
    for si in range(len(rings) - 1):
        r0 = rings[si]
        r1 = rings[si + 1]
        for j in range(n_ring):
            jn = (j + 1) % n_ring
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = mat_idx
            except ValueError:
                pass
    if closed_caps:
        try:
            f0 = bm.faces.new(list(reversed(rings[0])))
            f0.material_index = mat_idx
        except ValueError:
            pass
        try:
            f1 = bm.faces.new(rings[-1])
            f1.material_index = mat_idx
        except ValueError:
            pass


def add_oct_section(center, rx: float, rz: float, forward_axis: str = "Y"):
    cx, cy, cz = center
    pts = []
    for i in range(8):
        a = (i + 0.5) * math.tau / 8.0
        ca = math.cos(a)
        sa = math.sin(a)
        if forward_axis == "Y":
            pts.append((cx + ca * rx, cy, cz + sa * rz))
        else:
            pts.append((cx, cy + ca * rx, cz + sa * rz))
    return pts


def add_cyl(bm: bmesh.types.BMesh, p0, p1, r0: float, r1: float, segs: int, mat_idx: int):
    v0 = Vector(p0)
    v1 = Vector(p1)
    dv = v1 - v0
    length = dv.length
    if length < 1e-4:
        return
    z_axis = dv.normalized()
    ref = Vector((0, 0, 1)) if abs(z_axis.z) < 0.92 else Vector((1, 0, 0))
    x_axis = ref.cross(z_axis).normalized()
    y_axis = z_axis.cross(x_axis).normalized()
    sec0 = []
    sec1 = []
    for i in range(segs):
        a = i * math.tau / segs
        d = x_axis * math.cos(a) + y_axis * math.sin(a)
        sec0.append(v0 + d * r0)
        sec1.append(v1 + d * r1)
    add_prism_loft(bm, [sec0, sec1], mat_idx, True)


def build_beluga_whale(name: str, body_mat_key: str, pal):
    # Godot forward -Z = Blender +Y. Rider eye height at (0, 2.00) -> head stays z_bl <= 1.15!
    mats = [pal[body_mat_key], pal["whale_belly"], pal["brass"], pal["coral_cushion"], pal["whale_eye"], pal["glow_amber"]]
    obj = create_mesh_obj(name, mats)
    bm = bmesh.new()

    # Main segmented octagonal torso loft along Y_bl [-1.18 .. +1.24]
    profile = [
        (-1.18, 0.14, 0.10, 0.62),
        (-0.88, 0.24, 0.18, 0.56),
        (-0.48, 0.42, 0.34, 0.56),
        (0.00, 0.50, 0.42, 0.58),
        (0.46, 0.48, 0.42, 0.62),
        (0.84, 0.42, 0.40, 0.72),  # iconic rounded beluga melon
        (1.08, 0.30, 0.28, 0.66),
        (1.26, 0.16, 0.12, 0.50),  # short snout
    ]
    sections = [add_oct_section((0.0, y, z), rx, rz, "Y") for (y, rx, rz, z) in profile]
    add_prism_loft(bm, sections, 0, True)

    # Lower creamy-aqua belly keel plate
    add_box(bm, (0.0, 0.10, 0.22), (0.64, 1.38, 0.18), 1)
    add_box(bm, (0.0, 0.66, 0.32), (0.56, 0.72, 0.22), 1, rot_euler=(0.22, 0.0, 0.0))

    # Pectoral flippers (angled out & back)
    for sx in (-1.0, 1.0):
        add_box(bm, (sx * 0.58, 0.24, 0.42), (0.54, 0.42, 0.10), 0, rot_euler=(0.12, sx * -0.22, sx * -0.35))
        add_box(bm, (sx * 0.78, 0.12, 0.34), (0.28, 0.28, 0.08), 0, rot_euler=(0.08, sx * -0.35, sx * -0.45))

    # Paired tail flukes
    for sx in (-1.0, 1.0):
        add_box(bm, (sx * 0.32, -1.24, 0.62), (0.62, 0.34, 0.09), 0, rot_euler=(0.05, 0.0, sx * 0.28))

    # Eyes & brass brow lamp on melon
    for sx in (-1.0, 1.0):
        add_box(bm, (sx * 0.40, 0.88, 0.64), (0.08, 0.12, 0.10), 4)
    add_box(bm, (0.0, 0.98, 1.04), (0.22, 0.20, 0.14), 5)
    add_box(bm, (0.0, 0.90, 0.96), (0.28, 0.24, 0.08), 2)

    # Vintage brass + coral saddle & stirrups
    add_box(bm, (0.0, -0.04, 0.97), (0.72, 0.68, 0.14), 3)
    add_box(bm, (0.0, -0.32, 1.06), (0.66, 0.16, 0.18), 3)
    add_box(bm, (0.0, 0.26, 1.03), (0.62, 0.14, 0.14), 2)
    for sx in (-1.0, 1.0):
        add_box(bm, (sx * 0.44, 0.00, 0.68), (0.06, 0.10, 0.56), 2)
        add_box(bm, (sx * 0.46, 0.00, 0.42), (0.14, 0.16, 0.06), 2)

    finalize_bmesh(obj, bm)


def build_pirate_ship_hull(pal):
    # Ships swings around Z-axis; +X = Bow! Matches _pirate_pivot at (0, -12.6, 0) + local z_bl.
    # Total L <= 14.3m ([-7.1, 7.2]), W <= 3.9m, H <= 5.6m (clears A-frame and deck!)
    mats = [pal["dark_timber"], pal["sand_timber"], pal["brass"], pal["sail_cloth"], pal["glow_amber"], pal["wrought_iron"]]
    obj = create_mesh_obj("pirate_ship_hull", mats)
    bm = bmesh.new()

    # Sculpted curved hull cross-sections along X [-6.8 .. +7.0]
    hull_stations = [
        (-6.8, 1.05, 1.55, 0.95),
        (-5.2, 1.48, 1.72, 0.35),
        (-2.6, 1.80, 1.60, 0.00),
        (0.0, 1.88, 1.55, -0.06),
        (2.6, 1.80, 1.60, 0.00),
        (5.2, 1.42, 1.72, 0.36),
        (6.8, 0.55, 1.92, 0.95),
    ]
    hull_secs = []
    for (x, hw, hh, z0) in hull_stations:
        # 6-point boat hull U-section (flat keel -> chine -> flared sheer)
        sec = [
            (x, -hw * 0.34, z0),
            (x, -hw * 0.86, z0 + hh * 0.46),
            (x, -hw, z0 + hh),
            (x, hw, z0 + hh),
            (x, hw * 0.86, z0 + hh * 0.46),
            (x, hw * 0.34, z0),
        ]
        hull_secs.append(sec)
    add_prism_loft(bm, hull_secs, 0, True)

    # Walkable sand-timber deck & upturned bow/stern deck caps
    add_box(bm, (0.0, 0.0, 1.38), (11.2, 3.05, 0.22), 1)
    add_box(bm, (-5.7, 0.0, 2.02), (2.4, 2.68, 0.26), 1, rot_euler=(0.0, -0.22, 0.0))
    add_box(bm, (5.7, 0.0, 2.02), (2.4, 2.38, 0.26), 1, rot_euler=(0.0, 0.22, 0.0))

    # Gunwale trim rails & exposed hull ribs
    for sy in (-1.0, 1.0):
        for rx in (-4.4, -2.2, 0.0, 2.2, 4.4):
            add_box(bm, (rx, sy * 1.78, 0.95), (0.28, 0.22, 1.55), 2, rot_euler=(sy * -0.14, 0.0, 0.0))
        add_box(bm, (0.0, sy * 1.82, 1.78), (10.6, 0.22, 0.28), 2)

    # Stern captain cabin windows (at -X, keeps clear of +X bow seat)
    add_box(bm, (-6.2, 0.0, 2.55), (1.75, 2.50, 1.05), 0)
    add_box(bm, (-6.2, 0.0, 3.16), (1.92, 2.66, 0.20), 2)
    for wy in (-0.75, 0.0, 0.75):
        add_box(bm, (-7.10, wy, 2.58), (0.08, 0.46, 0.54), 4)
        add_box(bm, (-6.2, wy * 1.7, 2.58), (0.68, 2.54, 0.48), 4)

    # Upturned bowsprit & bow figure lantern (+X = bow, kept below eye z=2.66 at x=4.2)
    add_box(bm, (7.0, 0.0, 2.25), (1.45, 0.28, 0.28), 2, rot_euler=(0.0, -0.34, 0.0))
    add_box(bm, (7.55, 0.0, 2.55), (0.28, 0.30, 0.36), 4)

    # Central mast + furled upper yard & triangular crow's nest well within swing gap
    add_cyl(bm, (0.0, 0.0, 1.35), (0.0, 0.0, 8.6), 0.24, 0.16, 8, 1)
    add_cyl(bm, (0.0, -1.65, 6.4), (0.0, 1.65, 6.4), 0.14, 0.14, 8, 0)
    add_box(bm, (0.22, 0.0, 5.4), (0.24, 2.95, 2.15), 3)
    add_box(bm, (0.0, 0.0, 7.6), (1.05, 1.05, 0.42), 2)

    finalize_bmesh(obj, bm)


def build_coaster_cars(pal):
    # Forward -Z_godot = +Y_bl. FP camera sits around (0, 0.25_godot->-0.25_bl, 1.62_godot).
    # Keep nose <= 0.68m tall so forward FP ray at z_bl = 1.62 is 100% clear!
    mats = [pal["ivory"], pal["slate_blue"], pal["coral_cushion"], pal["brass"], pal["glow_aqua"], pal["glow_amber"]]
    for variant, fname in ((0, "coaster_car_front"), (1, "coaster_car_mid")):
        obj = create_mesh_obj(fname, mats)
        bm = bmesh.new()
        # Streamlined tapered fuselage side walls & floor chassis
        add_box(bm, (0.0, 0.0, 0.16), (1.68, 2.74, 0.18), 0)
        for sx in (-1.0, 1.0):
            add_box(bm, (sx * 0.78, -0.02, 0.48), (0.16, 2.66, 0.56), 1)
            add_box(bm, (sx * 0.82, 0.00, 0.78), (0.20, 2.48, 0.10), 3)  # brass belt trim
        if variant == 0:
            # Sleek tapered beluga nose cone at +Y_bl (<= 0.66m height!)
            nose_secs = [
                add_oct_section((0.0, 0.65, 0.40), 0.84, 0.30, "Y"),
                add_oct_section((0.0, 1.12, 0.38), 0.70, 0.26, "Y"),
                add_oct_section((0.0, 1.46, 0.34), 0.42, 0.18, "Y"),
            ]
            add_prism_loft(bm, nose_secs, 0, True)
            # Nose twin eyes / aqua headlights
            for sx in (-1.0, 1.0):
                add_box(bm, (sx * 0.42, 1.38, 0.42), (0.24, 0.16, 0.14), 4)
        else:
            add_box(bm, (0.0, 1.24, 0.46), (1.62, 0.24, 0.50), 1)
        # Rear bulkhead & warm taillight strip
        add_box(bm, (0.0, -1.26, 0.50), (1.58, 0.24, 0.54), 1)
        add_box(bm, (0.0, -1.39, 0.54), (1.16, 0.08, 0.14), 5)
        # Interior sculpted bucket seat + restraint bar (-Y_bl back)
        add_box(bm, (0.0, -0.22, 0.42), (1.08, 0.72, 0.16), 2)
        add_box(bm, (0.0, -0.58, 0.86), (1.04, 0.18, 0.76), 2, rot_euler=(-0.10, 0.0, 0.0))
        add_box(bm, (0.0, -0.60, 1.30), (0.58, 0.18, 0.22), 0)
        add_box(bm, (0.0, 0.18, 0.76), (1.12, 0.10, 0.10), 3)
        for sx in (-1.0, 1.0):
            add_box(bm, (sx * 0.56, -0.20, 0.66), (0.12, 0.62, 0.22), 3)
        finalize_bmesh(obj, bm)


def build_monorail_cars(pal):
    # monorail_car_front: 7.6m lower car body + 3 rows seats + tapered whale ends
    # monorail_car_mid: matching panoramic arched canopy & window mullions (mounted in _mono_canopies!)
    mats_hull = [pal["ivory"], pal["slate_blue"], pal["coral_cushion"], pal["brass"], pal["glow_aqua"], pal["glow_amber"]]
    obj_h = create_mesh_obj("monorail_car_front", mats_hull)
    bm_h = bmesh.new()
    add_box(bm_h, (0.0, 0.0, 0.48), (2.36, 7.60, 0.26), 0)
    add_box(bm_h, (0.0, 0.0, 0.34), (2.10, 7.20, 0.22), 1)
    for sx in (-1.0, 1.0):
        add_box(bm_h, (sx * 1.10, 0.0, 0.88), (0.18, 7.45, 0.64), 0)
        add_box(bm_h, (sx * 1.20, 0.0, 1.14), (0.08, 7.45, 0.12), 3)
    # Tapered front & rear end aprons
    for end_s in (1.0, -1.0):
        add_box(bm_h, (0.0, end_s * 3.72, 0.86), (2.16, 0.36, 0.68), 1)
        add_box(bm_h, (0.0, end_s * 3.92, 0.90), (1.46, 0.14, 0.20), 4 if end_s > 0 else 5)
    # 3 interior passenger seat rows (seat rows aligned to Y_bl = +1.85, -0.05, -1.95 -> Godot z = -1.85, +0.05, +1.95!)
    for idx_r, yr in enumerate((1.85, -0.05, -1.95)):
        m_i = 1 if idx_r == 0 else 2
        add_box(bm_h, (0.0, yr, 0.78), (1.26, 0.68, 0.16), m_i)
        add_box(bm_h, (0.0, yr - 0.40, 1.22), (1.24, 0.14, 0.74), m_i, rot_euler=(-0.08, 0.0, 0.0))
        for sx in (-1.0, 1.0):
            add_box(bm_h, (sx * 0.64, yr, 1.00), (0.10, 0.56, 0.20), 3)
    finalize_bmesh(obj_h, bm_h)

    mats_can = [pal["glass_clear"], pal["ivory"], pal["brass"], pal["slate_blue"]]
    obj_c = create_mesh_obj("monorail_car_mid", mats_can)
    bm_c = bmesh.new()
    # Curved roof canopy & slender corner mullions (FP mode hides this mesh cleanly!)
    for sx in (-1.0, 1.0):
        for ym in (-3.4, -1.1, 1.1, 3.4):
            add_box(bm_c, (sx * 1.06, ym, 1.82), (0.14, 0.18, 1.26), 1)
        add_box(bm_c, (sx * 1.06, 0.0, 1.82), (0.08, 6.85, 1.16), 0)
    for end_s in (-1.0, 1.0):
        add_box(bm_c, (0.0, end_s * 3.55, 1.82), (2.06, 0.08, 1.16), 0)
    # Cambered slate-blue & ivory crown roof
    add_box(bm_c, (0.0, 0.0, 2.48), (2.22, 7.25, 0.18), 1)
    add_box(bm_c, (0.0, 0.0, 2.64), (1.68, 6.50, 0.18), 3)
    add_box(bm_c, (0.0, 0.0, 2.56), (2.28, 7.30, 0.08), 2)
    finalize_bmesh(obj_c, bm_c)


def build_flume_raft(pal):
    # Forward -Z_godot = +Y_bl. Total width ~1.9m, length ~3.15m, height ~1.0m.
    mats = [pal["sand_timber"], pal["dark_timber"], pal["ivory"], pal["brass"], pal["whale_aqua"]]
    obj = create_mesh_obj("flume_raft", mats)
    bm = bmesh.new()
    # Pointed faceted boat loft along Y_bl [-1.45 .. +1.62]
    secs = [
        add_oct_section((0.0, -1.42, 0.36), 0.72, 0.24, "Y"),
        add_oct_section((0.0, -0.75, 0.38), 0.90, 0.28, "Y"),
        add_oct_section((0.0, 0.35, 0.38), 0.90, 0.28, "Y"),
        add_oct_section((0.0, 1.08, 0.42), 0.68, 0.26, "Y"),
        add_oct_section((0.0, 1.58, 0.52), 0.24, 0.18, "Y"),
    ]
    add_prism_loft(bm, secs, 0, True)
    # Outer dark timber rubbing strake & aqua splash fender
    for sx in (-1.0, 1.0):
        add_box(bm, (sx * 0.84, -0.10, 0.58), (0.14, 2.55, 0.22), 1)
        add_box(bm, (sx * 0.92, -0.10, 0.42), (0.10, 2.40, 0.14), 4)
    # Interior bench seat & brass grab rail
    add_box(bm, (0.0, -0.20, 0.44), (1.14, 0.74, 0.16), 2)
    add_box(bm, (0.0, -0.58, 0.84), (1.10, 0.18, 0.72), 2, rot_euler=(-0.10, 0.0, 0.0))
    add_box(bm, (0.0, 0.24, 0.78), (1.22, 0.10, 0.10), 3)
    for sx in (-1.0, 1.0):
        add_box(bm, (sx * 0.62, 0.24, 0.62), (0.08, 0.10, 0.34), 3)
    finalize_bmesh(obj, bm)


def build_swing_crown_canopy(pal):
    # Scalloped 16-petal tent crown, radius 10.2m, height 6.0m
    mats = [pal["sail_cloth"], pal["slate_blue"], pal["brass"], pal["glow_amber"], pal["coral_cushion"]]
    obj = create_mesh_obj("swing_crown_canopy", mats)
    bm = bmesh.new()
    segs = 16
    r_outer = 10.3
    r_mid = 6.6
    r_top = 1.6
    # Outer scalloped rim frieze + alternating tent petals
    for i in range(segs):
        a0 = i * math.tau / segs
        a1 = (i + 1) * math.tau / segs
        am = (a0 + a1) * 0.5
        p0_out = Vector((math.cos(a0) * r_outer, math.sin(a0) * r_outer, 0.85))
        p1_out = Vector((math.cos(a1) * r_outer, math.sin(a1) * r_outer, 0.85))
        p0_mid = Vector((math.cos(a0) * r_mid, math.sin(a0) * r_mid, 2.75))
        p1_mid = Vector((math.cos(a1) * r_mid, math.sin(a1) * r_mid, 2.75))
        p0_top = Vector((math.cos(a0) * r_top, math.sin(a0) * r_top, 4.75))
        p1_top = Vector((math.cos(a1) * r_top, math.sin(a1) * r_top, 4.75))
        petal_mat = 0 if i % 2 == 0 else (1 if i % 4 == 1 else 4)
        for qpts in ((p0_out, p1_out, p1_mid, p0_mid), (p0_mid, p1_mid, p1_top, p0_top)):
            vs = [bm.verts.new(p) for p in qpts]
            try:
                f = bm.faces.new(vs)
                f.material_index = petal_mat
            except ValueError:
                pass
        # Brass radial ridge rib
        add_cyl(bm, p0_out, p0_top, 0.09, 0.07, 6, 2)
        # Scalloped valance flap + warm amber festoon bulb
        val_p = Vector((math.cos(am) * (r_outer + 0.08), math.sin(am) * (r_outer + 0.08), 0.36))
        chord = 2.0 * r_outer * math.sin(math.pi / segs) * 0.94
        add_box(bm, val_p, (0.16, chord, 0.88), 1 if i % 2 == 0 else 4, rot_euler=(0.0, 0.0, am))
        add_box(bm, (math.cos(a0) * (r_outer + 0.12), math.sin(a0) * (r_outer + 0.12), 0.62), (0.22, 0.22, 0.26), 3)
    # Apex spire crown
    add_cyl(bm, (0.0, 0.0, 4.7), (0.0, 0.0, 6.2), 1.4, 0.25, 12, 2)
    add_box(bm, (0.0, 0.0, 6.4), (0.72, 0.72, 0.85), 3)
    finalize_bmesh(obj, bm)


def build_swing_chair(pal):
    # Origin at seat pan level (mounts at (0, -9.36, 0) in swing chair node).
    # Backrest at -Y_bl (+Z_godot) so rider faces +Y_bl (-Z_godot)!
    mats = [pal["coral_cushion"], pal["ivory"], pal["brass"], pal["wrought_iron"]]
    obj = create_mesh_obj("swing_chair", mats)
    bm = bmesh.new()
    add_box(bm, (0.0, 0.0, 0.02), (0.98, 0.88, 0.18), 0)
    add_box(bm, (0.0, -0.40, 0.48), (0.94, 0.16, 0.82), 0, rot_euler=(-0.12, 0.0, 0.0))
    for sx in (-1.0, 1.0):
        add_box(bm, (sx * 0.48, -0.02, 0.34), (0.10, 0.78, 0.16), 1)
        add_box(bm, (sx * 0.46, -0.10, 0.68), (0.06, 0.06, 0.65), 2)
    add_box(bm, (0.0, 0.36, 0.38), (0.94, 0.08, 0.08), 2)
    add_box(bm, (0.0, -0.10, 1.02), (0.92, 0.10, 0.10), 2)
    finalize_bmesh(obj, bm)


def build_ribbed_dome(name: str, shell_mat_key: str, rib_mat_key: str, pal, radius: float, height: float, segs: int, has_oculus: bool = True):
    mats = [pal[shell_mat_key], pal[rib_mat_key], pal["glass_clear"], pal["glow_amber"]]
    obj = create_mesh_obj(name, mats)
    bm = bmesh.new()
    rings = 5
    for ri in range(rings):
        t0 = ri / float(rings)
        t1 = (ri + 1) / float(rings)
        a0 = t0 * math.pi * 0.48
        a1 = t1 * math.pi * 0.48
        r0 = max(1.4 if has_oculus else 0.1, radius * math.cos(a0))
        r1 = max(1.4 if has_oculus else 0.1, radius * math.cos(a1))
        z0 = height * math.sin(a0)
        z1 = height * math.sin(a1)
        for si in range(segs):
            p0 = si * math.tau / segs
            p1 = (si + 1) * math.tau / segs
            v00 = bm.verts.new((math.cos(p0) * r0, math.sin(p0) * r0, z0))
            v10 = bm.verts.new((math.cos(p1) * r0, math.sin(p1) * r0, z0))
            v11 = bm.verts.new((math.cos(p1) * r1, math.sin(p1) * r1, z1))
            v01 = bm.verts.new((math.cos(p0) * r1, math.sin(p0) * r1, z1))
            try:
                f = bm.faces.new((v00, v10, v11, v01))
                f.material_index = 2 if (has_oculus and ri == rings - 1 and si % 2 == 0) else 0
            except ValueError:
                pass
            if ri < rings:
                add_cyl(bm, v00.co, v01.co, 0.18, 0.14, 6, 1)
    # Equator belt ring & skylight lantern cupola
    for si in range(segs):
        p0 = si * math.tau / segs
        p1 = (si + 1) * math.tau / segs
        add_cyl(bm, (math.cos(p0) * (radius + 0.15), math.sin(p0) * (radius + 0.15), 0.15),
                (math.cos(p1) * (radius + 0.15), math.sin(p1) * (radius + 0.15), 0.15), 0.24, 0.24, 6, 1)
    if has_oculus:
        top_z = height * math.sin(math.pi * 0.48)
        top_r = max(1.45, radius * math.cos(math.pi * 0.48))
        add_cyl(bm, (0, 0, top_z - 0.1), (0, 0, top_z + 0.8), top_r + 0.2, top_r, segs, 1)
        add_cyl(bm, (0, 0, top_z + 0.8), (0, 0, top_z + 1.9), top_r * 0.45, 0.18, segs, 1)
        add_box(bm, (0, 0, top_z + 2.15), (0.45, 0.45, 0.55), 3)
    finalize_bmesh(obj, bm)


def build_orrery_astrolabe(pal):
    mats = [pal["brass"], pal["ivory"], pal["glow_aqua"], pal["glow_amber"]]
    obj = create_mesh_obj("orrery_astrolabe", mats)
    bm = bmesh.new()
    # Sculpted plinth
    add_cyl(bm, (0, 0, 0.0), (0, 0, 0.6), 1.45, 1.10, 12, 1)
    add_cyl(bm, (0, 0, 0.6), (0, 0, 1.2), 0.72, 0.52, 10, 0)
    # Three interlocking bronze armillary rings centered at z=2.8
    for tilt, rad in (((0.0, 0.0, 0.0), 1.75), ((0.55, 0.25, 0.0), 1.55), ((-0.45, 0.65, 0.3), 1.35)):
        from mathutils import Euler
        rm = Euler(tilt, "XYZ").to_matrix()
        segs = 20
        for i in range(segs):
            a0 = i * math.tau / segs
            a1 = (i + 1) * math.tau / segs
            q0 = Vector((0, 0, 2.85)) + rm @ Vector((math.cos(a0) * rad, math.sin(a0) * rad, 0.0))
            q1 = Vector((0, 0, 2.85)) + rm @ Vector((math.cos(a1) * rad, math.sin(a1) * rad, 0.0))
            add_cyl(bm, q0, q1, 0.09, 0.09, 6, 0)
    # Central celestial globe & cardinal star points
    add_box(bm, (0, 0, 2.85), (0.68, 0.68, 0.68), 3, rot_euler=(0.4, 0.4, 0.4))
    add_box(bm, (1.45, 0, 2.85), (0.34, 0.34, 0.34), 2)
    add_cyl(bm, (0, 0, 1.15), (0, 0, 4.95), 0.08, 0.05, 8, 0)
    finalize_bmesh(obj, bm)


def build_shell_stage_canopy(pal):
    # Open half-fan scallop canopy opening toward -Y_bl (+Z_godot beach viewer!)
    mats = [pal["ivory"], pal["coral_cushion"], pal["brass"], pal["glow_amber"]]
    obj = create_mesh_obj("shell_stage_canopy", mats)
    bm = bmesh.new()
    ribs = 11
    rad = 4.6
    base_z = 3.2
    for i in range(ribs):
        t0 = i / float(ribs)
        t1 = (i + 1) / float(ribs)
        a0 = -0.15 + t0 * (math.pi + 0.30)  # spans +X through +Y_bl (-Z_godot rear) to -X!
        a1 = -0.15 + t1 * (math.pi + 0.30)
        p_rear0 = Vector((math.cos(a0) * rad, math.sin(a0) * 3.4, base_z))
        p_rear1 = Vector((math.cos(a1) * rad, math.sin(a1) * 3.4, base_z))
        p_crest0 = Vector((math.cos(a0) * rad * 0.92, math.sin(a0) * 1.4, base_z + 2.35))
        p_crest1 = Vector((math.cos(a1) * rad * 0.92, math.sin(a1) * 1.4, base_z + 2.35))
        vs = [bm.verts.new(p) for p in (p_rear0, p_rear1, p_crest1, p_crest0)]
        try:
            f = bm.faces.new(vs)
            f.material_index = 1 if i % 2 == 0 else 0
        except ValueError:
            pass
        # Top cap toward front lip
        vs2 = [bm.verts.new(p) for p in (p_crest0, p_crest1, Vector((0.0, 0.4, base_z + 2.6)))]
        try:
            f2 = bm.faces.new(vs2)
            f2.material_index = 0 if i % 2 == 0 else 1
        except ValueError:
            pass
        add_cyl(bm, p_rear0, p_crest0, 0.10, 0.08, 6, 2)
        add_box(bm, p_crest0, (0.24, 0.24, 0.28), 3)
    finalize_bmesh(obj, bm)


def build_arch_medallion_crest(pal):
    mats = [pal["limestone"], pal["brass"], pal["slate_blue"], pal["glow_aqua"]]
    obj = create_mesh_obj("arch_medallion_crest", mats)
    bm = bmesh.new()
    # Sculpted crest plate centered at z=1.2, normal along +/-Y_bl
    add_cyl(bm, (0, -0.25, 1.25), (0, 0.25, 1.25), 1.35, 1.35, 12, 0)
    add_cyl(bm, (0, -0.32, 1.25), (0, 0.32, 1.25), 1.05, 1.05, 12, 2)
    # Brass anchor & compass star relief
    add_box(bm, (0.0, 0.0, 1.25), (0.24, 0.72, 1.65), 1)
    add_box(bm, (0.0, 0.0, 1.65), (0.95, 0.72, 0.22), 1)
    add_box(bm, (0.0, 0.0, 0.65), (1.15, 0.72, 0.26), 1)
    add_box(bm, (0.0, 0.0, 1.25), (0.48, 0.78, 0.48), 3, rot_euler=(0.0, math.pi * 0.25, 0.0))
    finalize_bmesh(obj, bm)


def build_castle_spire_finial(pal):
    mats = [pal["brass"], pal["ivory"], pal["glow_amber"]]
    obj = create_mesh_obj("castle_spire_finial", mats)
    bm = bmesh.new()
    add_cyl(bm, (0, 0, 0.0), (0, 0, 0.55), 0.95, 0.75, 12, 0)
    add_cyl(bm, (0, 0, 0.55), (0, 0, 1.45), 0.78, 0.46, 12, 1)
    add_cyl(bm, (0, 0, 1.45), (0, 0, 4.10), 0.28, 0.04, 8, 0)
    add_box(bm, (0, 0, 2.25), (0.76, 0.76, 0.76), 0, rot_euler=(0.0, 0.0, math.pi * 0.25))
    add_box(bm, (0, 0, 4.30), (0.52, 0.52, 0.68), 2, rot_euler=(0.0, 0.0, math.pi * 0.25))
    finalize_bmesh(obj, bm)


def main():
    clear_scene()
    os.makedirs(OUT_DIR, exist_ok=True)
    pal = init_palette()

    build_beluga_whale("beluga_whale_ivory", "whale_ivory", pal)
    build_beluga_whale("beluga_whale_aqua", "whale_aqua", pal)
    build_pirate_ship_hull(pal)
    build_coaster_cars(pal)
    build_monorail_cars(pal)
    build_flume_raft(pal)
    build_swing_crown_canopy(pal)
    build_swing_chair(pal)
    build_ribbed_dome("jellyfish_dome_shell", "verdigris", "brass", pal, radius=14.4, height=6.6, segs=12, has_oculus=True)
    build_ribbed_dome("planetarium_dome_shell", "indigo_dome", "brass", pal, radius=14.6, height=9.8, segs=16, has_oculus=True)
    build_orrery_astrolabe(pal)
    build_shell_stage_canopy(pal)
    build_arch_medallion_crest(pal)
    build_castle_spire_finial(pal)

    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_materials="EXPORT",
        use_selection=False,
    )
    print(f"HERO_GLB_BUILT: {OUT_GLB} size={os.path.getsize(OUT_GLB)} bytes, objects={len(bpy.data.objects)}")


if __name__ == "__main__":
    main()
