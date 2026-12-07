#!/usr/bin/env python3
"""
Generate all architectural & engineering drawings required by:
  D:/xiaojuWorld/renewal/design/沧溟古坊市空间与玩法设计_出图任务书.md

Outputs into D:/xiaojuWorld/renewal/evidence/shots/v6_chaobu/:
  1. fig01_masterplan_1_500.png       — 1:500 Masterplan (north, shoreline, scale bar, 4 zones,
                                        vacated harbor water, 3 color-coded routes + lengths + narrowest
                                        widths + 1.2m cart swept turn, 5 numbered viewpoints + sightlines)
  2. fig02_baixi_1_100.png            — 1:100 Open-Air Baixi Square detail (7m ring, ball arc, 10 spectators,
                                        3m entry gap @ 30 deg, >=2m bypass, logistics alley & street ball sightline)
  3. fig03_tavern_sections_1_100.png  — 1:100 Wangchao Tavern Longitudinal (门-堂-台-水廊) & 2F Cross Section
                                        with real character height 1.83m, camera sightlines, railings & columns
  4. fig04_sail_corridor_clearance_section.png — Thousand-Sail Corridor Elevation/Section + 2 enlarged joinery
                                                 nodes + 4.89m dynamic clearance >= 4.8m & 6.0m width >= 5.0m
Also updates D:/xiaojuWorld/renewal/evidence/shots/v5_bazaar/00_bazaar_v5_masterplan.png.
"""

import json
import math
import os
from PIL import Image, ImageDraw, ImageFont

LAYOUT_JSON = r"D:\xiaojuWorld\renewal\project\data\renewal\bazaar_v4_layout.json"
SURVEY_JSON = r"D:\xiaojuWorld\renewal\work\bazaar_v5_survey\cs_bay_survey.json"
OUT_DIR = r"D:\xiaojuWorld\renewal\evidence\shots\v6_chaobu"
OUT_V5_MP = r"D:\xiaojuWorld\renewal\evidence\shots\v5_bazaar\00_bazaar_v5_masterplan.png"


def load_font(sz: int):
    for p in (r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\simhei.ttf", r"C:\Windows\Fonts\arial.ttf"):
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, sz)
            except Exception:
                pass
    return ImageFont.load_default()


def obb_corners(b: dict):
    hw = b["width"] * 0.5
    hd = b["depth"] * 0.5
    cy, sy = math.cos(b["yaw"]), math.sin(b["yaw"])
    return [
        (b["x"] + lx * cy + lz * sy, b["z"] - lx * sy + lz * cy)
        for lx, lz in ((-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd))
    ]


def draw_rect_norm(draw, pa, pb, **kw):
    x0, y0 = pa; x1, y1 = pb
    draw.rectangle([(min(x0, x1), min(y0, y1)), (max(x0, x1), max(y0, y1))], **kw)

def draw_dashed_line(draw, p0, p1, fill, width=2, dash=8, gap=6):
    x0, y0 = p0
    x1, y1 = p1
    dist = math.hypot(x1 - x0, y1 - y0)
    if dist < 1e-3:
        return
    dx, dy = (x1 - x0) / dist, (y1 - y0) / dist
    cur = 0.0
    while cur < dist:
        nxt = min(dist, cur + dash)
        draw.line([(x0 + dx * cur, y0 + dy * cur), (x0 + dx * nxt, y0 + dy * nxt)], fill=fill, width=width)
        cur += dash + gap


def draw_arrow(draw, p0, p1, fill, width=3, head=10):
    draw.line([p0, p1], fill=fill, width=width)
    ang = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
    a1 = ang + math.pi * 0.82
    a2 = ang - math.pi * 0.82
    draw.polygon([
        p1,
        (p1[0] + math.cos(a1) * head, p1[1] + math.sin(a1) * head),
        (p1[0] + math.cos(a2) * head, p1[1] + math.sin(a2) * head),
    ], fill=fill)


def make_height_sampler(survey: dict):
    xs, zs, gh = survey["xs"], survey["zs"], survey["grid_height_at"]
    x0, dx = xs[0], xs[1] - xs[0]
    z0, dz = zs[0], zs[1] - zs[0]
    nx, nz = len(xs), len(zs)

    def h_at(x: float, z: float) -> float:
        fx = max(0.0, min(nx - 1.0001, (x - x0) / dx))
        fz = max(0.0, min(nz - 1.0001, (z - z0) / dz))
        ix, iz = int(fx), int(fz)
        tx, tz = fx - ix, fz - iz
        return ((gh[iz][ix] * (1.0 - tx) + gh[iz][ix + 1] * tx) * (1.0 - tz)
                + (gh[iz + 1][ix] * (1.0 - tx) + gh[iz + 1][ix + 1] * tx) * tz)
    return h_at


def draw_masterplan(spec: dict, survey: dict):
    h_at = make_height_sampler(survey)
    W, H = 1920, 1760
    img = Image.new("RGBA", (W, H), (22, 32, 44, 255))
    draw = ImageDraw.Draw(img, "RGBA")

    f_title = load_font(28)
    f_sub = load_font(16)
    f_lbl = load_font(15)
    f_sm = load_font(13)

    # Coordinate window focused cleanly on the entire bazaar + surrounding bay
    x_min_w, x_max_w = -96.0, 146.0  # 242m
    z_min_w, z_max_w = 144.0, 442.0  # 298m
    px0, py0 = 60.0, 110.0
    map_w, map_h = 1320.0, 1580.0
    scale = min(map_w / (x_max_w - x_min_w), map_h / (z_max_w - z_min_w))  # ~5.3 px/m

    def p2(x, z):
        return (px0 + (x - x_min_w) * scale, py0 + (z - z_min_w) * scale)

    # 1. Pre-construction natural land vs deep harbor sea
    sea_y = spec["sea_y"]
    for x in range(int(x_min_w), int(x_max_w), 2):
        for z in range(int(z_min_w), int(z_max_w), 2):
            is_land = h_at(x, z) >= sea_y
            col = (196, 187, 156, 255) if is_land else (28, 66, 94, 255)
            draw.rectangle([p2(x, z), p2(x + 2, z + 2)], fill=col)

    # 2. V5 registered envelope dashed outline (showing vacated open harbor water!)
    for bd in spec["bounds"]["bands"]:
        a = p2(bd["x0"], bd["z0"])
        b = p2(bd["x1"], bd["z1"])
        if bd["z1"] <= 304.0:
            draw.rectangle([a, b], fill=(162, 154, 140, 225), outline=(230, 198, 120, 220), width=2)
        else:
            # Show vacated envelope boundary in cyan dashed lines
            draw_dashed_line(draw, (a[0], a[1]), (b[0], a[1]), (110, 210, 225, 190), 2)
            draw_dashed_line(draw, (b[0], a[1]), (b[0], b[1]), (110, 210, 225, 190), 2)
            draw_dashed_line(draw, (b[0], b[1]), (a[0], b[1]), (110, 210, 225, 190), 2)
            draw_dashed_line(draw, (a[0], b[1]), (a[0], a[1]), (110, 210, 225, 190), 2)
            if bd["z0"] < 304.0:
                draw.rectangle([p2(bd["x0"], bd["z0"]), p2(bd["x1"], 304.0)], fill=(162, 154, 140, 225))

    # 3. Pre-construction natural shoreline Z=304
    draw_dashed_line(draw, p2(x_min_w, 304.0), p2(x_max_w, 304.0), (255, 240, 175, 220), 2, 10, 6)
    draw.text(p2(-92.0, 299.5), "施工前自然岸线 Z=304.0m", fill=(255, 240, 175, 255), font=f_sm)

    # 4. Sculpted V6 Sea Decks (strictly over pilings; harbor basin stays OPEN DARK BLUE WATER!)
    for r in spec["sea_deck_rects"]:
        fill_c = (122, 114, 104, 240) if r["kind"] == "stone_quay" else (130, 102, 78, 235)
        draw.rectangle([p2(r["x0"], r["z0"]), p2(r["x1"], r["z1"])], fill=fill_c, outline=(228, 214, 180, 230), width=2)
    # 4b. Lower Opposite-Shore Waterfront Terrace (Y=+0.35m, X in [6..36], Z in [383.5..392.4]) + Smooth Ramp (X in [20..30], Z in [391.8..396.4])
    draw.rectangle([p2(6.0, 383.5), p2(36.0, 392.4)], fill=(138, 132, 120, 242), outline=(235, 222, 188, 240), width=2)
    draw.rectangle([p2(20.5, 391.8), p2(29.5, 396.4)], fill=(152, 144, 130, 240), outline=(235, 222, 188, 210), width=1)
    draw.text(p2(7.0, 385.5), "亲水低台 Y=+0.35m", fill=(255, 245, 215, 240), font=f_sm)

    # Label Open Harbor Basin & Dark-Water Reflection Separation Band
    hb = spec["harbor_basin"]
    rz_t = hb["tavern_reflection_zone"]
    rz_s = hb["sail_reflection_zone"]
    draw.rectangle([p2(rz_t["x0"], rz_t["z0"]), p2(rz_t["x1"], rz_t["z1"])], fill=(235, 165, 78, 42), outline=(235, 165, 78, 130), width=1)
    draw.rectangle([p2(rz_s["x0"], rz_s["z0"]), p2(rz_s["x1"], rz_s["z1"])], fill=(235, 115, 72, 48), outline=(235, 115, 72, 140), width=1)
    draw.text(p2(-20.0, 370.0), "酒楼暖光倒影区", fill=(255, 215, 145, 230), font=f_sm)
    draw.text(p2(22.0, 372.0), "千帆灯影倒影区", fill=(255, 185, 135, 230), font=f_sm)
    draw.text(p2(8.0, 360.0), "深蓝留白水带", fill=(150, 225, 255, 240), font=f_sm)
    draw.text(p2(-26.0, 400.0), "内港船道口 (42m 宽)", fill=(165, 230, 255, 230), font=f_lbl)

    # 5. External Boardwalks from survey
    bc = survey.get("bay_constraints", {})
    for rid in ("sunshine_forest", "west_arc"):
        for r in bc.get("sea_walk", {}).get("routes", []):
            if r.get("id") == rid:
                pts = [p2(q[0], q[2]) for q in r["points"]]
                draw.line(pts, fill=(210, 145, 86, 230), width=6)

    # 6. Main streets & Cross-Alleys
    draw.rectangle([p2(-21.5, spec["bounds"]["z_min"]), p2(-9.5, 326.0)], fill=(104, 110, 116, 240))
    draw.rectangle([p2(35.5, spec["bounds"]["z_min"]), p2(49.5, 316.0)], fill=(104, 110, 116, 240))
    for ca in spec["cross_alleys"]:
        draw.rectangle([p2(ca["x0"], ca["z0"]), p2(ca["x1"], ca["z1"])], fill=(116, 122, 128, 195))

    # 7. Highlight Four Core Functional Zones
    # Baixi Square
    bx = spec["baixi_square"]
    draw.rectangle([p2(bx["x0"], bx["z0"]), p2(bx["x1"], bx["z1"])], fill=(196, 174, 132, 235), outline=(235, 195, 95, 255), width=2)
    bc_px = p2(bx["center"][0], bx["center"][2])
    r_px = bx["ring_diameter"] * 0.5 * scale
    draw.ellipse([bc_px[0] - r_px, bc_px[1] - r_px, bc_px[0] + r_px, bc_px[1] + r_px], fill=(224, 206, 166, 255), outline=(140, 82, 52, 255), width=2)
    draw.text(p2(bx["x0"] + 1.0, bx["z0"] + 1.0), "② 露天百戏场 18×16m", fill=(60, 38, 22, 255), font=f_sm)

    # Cloth Shop Drying Courtyard & Lantern Drying Courtyard
    for cy in spec["courtyards"]:
        if cy["kind"] in ("cloth_yard", "lantern_yard"):
            col_f = (66, 98, 128, 210) if cy["kind"] == "cloth_yard" else (182, 152, 92, 210)
            draw.rectangle([p2(cy["x0"], cy["z0"]), p2(cy["x1"], cy["z1"])], fill=col_f, outline=(245, 230, 185, 240), width=2)

    # Lantern Alley 4m throat
    la = spec["lantern_alley"]
    draw.rectangle([p2(la["throat_x0"], la["throat_z0"]), p2(la["throat_x1"], la["throat_z1"])], fill=(82, 74, 66, 235), outline=(255, 200, 110, 255), width=2)

    # Thousand-Sail Corridor (6 sails + 8 timber mast footings)
    sc = spec["sail_corridor"]
    draw.rectangle([p2(sc["x0"], sc["z0"]), p2(sc["x1"], sc["z1"])], fill=(142, 122, 96, 235), outline=(255, 198, 108, 255), width=2)
    for px_m in sc["portal_xs"]:
        for mz in (sc["mast_z_north"], sc["mast_z_south"]):
            mp = p2(px_m, mz)
            draw.ellipse([mp[0] - 4, mp[1] - 4, mp[0] + 4, mp[1] + 4], fill=(98, 62, 42, 255), outline=(255, 220, 150, 255))
    for s in sc["sails"]:
        sp = p2(s["x"], s["z"])
        hw = s["width"] * 0.5 * scale
        ang = math.radians(s["yaw_deg"])
        p_a = (sp[0] - math.cos(ang) * hw, sp[1] - math.sin(ang) * hw)
        p_b = (sp[0] + math.cos(ang) * hw, sp[1] + math.sin(ang) * hw)
        scol = (224, 88, 62, 255) if s["has_sun"] else (246, 226, 174, 255)
        draw.line([p_a, p_b], fill=scol, width=6 if s["has_sun"] else 4)

    # Lantern-Release Pier
    lp = spec["lantern_pier"]
    draw.rectangle([p2(lp["x0"], lp["z0"]), p2(lp["x1"], lp["z1"])], fill=(164, 134, 96, 235), outline=(255, 178, 92, 255), width=2)

    # 8. Buildings
    for b in spec["buildings"]:
        pts = [p2(c[0], c[1]) for c in obb_corners(b)]
        role = b["role"]
        if role == "wangchao_tavern_v6":
            col = (158, 56, 44, 245)
        elif role == "cloth_shop_v6":
            col = (52, 77, 101, 245)
        elif role == "lantern_workshop_v6":
            col = (178, 114, 54, 245)
        elif b["is_vermilion"]:
            col = (142, 72, 58, 220)
        else:
            col = (214, 206, 190, 225)
        draw.polygon(pts, fill=col, outline=(38, 42, 46, 255))

    # Label Hero Buildings
    draw.text(p2(-20.0, 335.0), "望潮酒楼 30×24m\n(脊高15.2m)", fill=(255, 242, 205, 255), font=f_lbl)
    draw.text(p2(-35.0, 286.0), "布庄 8×14", fill=(235, 245, 255, 255), font=f_sm)
    draw.text(p2(17.5, 320.0), "灯坊 10×14", fill=(255, 245, 220, 255), font=f_sm)
    draw.text(p2(22.0, 344.5), "千帆灯廊 24×8m (六帆八柱)", fill=(255, 232, 165, 255), font=f_sm)
    draw.text(p2(44.5, 346.5), "放灯埠 12×8", fill=(255, 220, 145, 255), font=f_sm)
    draw.text(p2(-53.0, 366.0), "登岸\n码头", fill=(255, 240, 200, 255), font=f_sm)

    # 9. Three Color-Coded Routes (Logistics, Waterfront Loop, Opposite-Shore Viewing Route)
    rv = spec["routes_v6"]
    # Logistics (Orange) + 1.2m Cart Swept Turn Envelope at (-38.5, 342) and (-38.5, 334)
    log_pts = [p2(q[0], q[2]) for q in rv["logistics"]["points"]]
    draw.line(log_pts, fill=(230, 138, 46, 240), width=4)
    log_br = [p2(q[0], q[2]) for q in rv["logistics"]["branch_points"]]
    draw_dashed_line(draw, log_br[0], log_br[1], (230, 138, 46, 220), 3)
    draw_dashed_line(draw, log_br[1], log_br[2], (230, 138, 46, 220), 3)
    draw_dashed_line(draw, log_br[2], log_br[3], (230, 138, 46, 220), 3)
    # 1.2m cart swept turn arc at (-38.5, 334)
    ct = p2(-38.5, 334.0)
    rc_px = 2.1 * scale
    draw.ellipse([ct[0] - rc_px, ct[1] - rc_px, ct[0] + rc_px, ct[1] + rc_px], outline=(255, 175, 65, 230), width=2)

    # Waterfront Loop (Cyan)
    wf_pts = [p2(q[0], q[2]) for q in rv["waterfront_loop"]["points"]]
    draw.line(wf_pts, fill=(56, 182, 204, 240), width=4)

    # Opposite-Shore Walkable Route (Vermilion Red)
    op_pts = [p2(q[0], q[2]) for q in rv["opposite_shore_view"]["points"]]
    draw.line(op_pts, fill=(228, 78, 62, 255), width=5)

    # 10. Five Numbered Viewpoints & Sightline Arrows
    vp_defs = [
        ("①", spec["viewpoints"]["v1_wharf_first_sight"], (-8.0, 338.0), "① 码头初见酒楼"),
        ("②", spec["viewpoints"]["v2_tavern_entrance"],   (-8.0, 344.5), "② 入门初见戏台"),
        ("③", spec["viewpoints"]["v3_alley_exit_main_sail"], (32.0, 355.2), "③ 出巷仰见主帆"),
        ("④", spec["viewpoints"]["v4_tavern_2f_lookback_pier"], (50.0, 356.0), "④ 二层回望埠头"),
        ("⑤", spec["viewpoints"]["v5_opposite_shore_panorama"], (12.0, 352.0), "⑤ 对岸步行全景"),
    ]
    for badge, pos, tgt, _label in vp_defs:
        p_cam = p2(pos[0], pos[2])
        p_tgt = p2(tgt[0], tgt[1])
        # Shorten arrow to readable sightline ray
        dx, dy = p_tgt[0] - p_cam[0], p_tgt[1] - p_cam[1]
        d = max(1.0, math.hypot(dx, dy))
        p_end = (p_cam[0] + dx / d * min(d, 110.0), p_cam[1] + dy / d * min(d, 110.0))
        draw_arrow(draw, p_cam, p_end, (255, 240, 110, 240), width=3, head=11)
        draw.ellipse([p_cam[0] - 13, p_cam[1] - 13, p_cam[0] + 13, p_cam[1] + 13], fill=(22, 34, 48, 255), outline=(255, 232, 96, 255), width=3)
        draw.text((p_cam[0] - 7, p_cam[1] - 9), badge, fill=(255, 240, 120, 255), font=f_lbl)

    # Also draw Lookback A dashed sightline from Tavern 2F (-14, 350) -> West Wharf (-44.5, 370.5)
    draw_dashed_line(draw, p2(-14.0, 350.0), p2(-44.5, 370.5), (140, 245, 215, 230), 2, 7, 5)
    # And Lookback B dashed sightline from Opposite Shore (16.5, 396.2) -> Tavern 2F Window (-8, 350)
    draw_dashed_line(draw, p2(16.5, 396.2), p2(-8.0, 350.0), (255, 210, 130, 230), 2, 7, 5)

    # 11. North Arrow & Graphic Scale Bar (1:500)
    nx, ny = 1315, 160
    draw.polygon([(nx, ny - 34), (nx + 14, ny + 10), (nx, ny), (nx - 14, ny + 10)], fill=(255, 242, 200, 255))
    draw.text((nx - 8, ny + 16), "N (北 -Z)", fill=(255, 242, 200, 255), font=f_sm)

    sx0, sy0 = 80, 1715
    bar_50m = 50.0 * scale
    for k in range(5):
        c = (245, 240, 225, 255) if k % 2 == 0 else (55, 65, 78, 255)
        draw.rectangle([sx0 + k * (bar_50m / 5.0), sy0, sx0 + (k + 1) * (bar_50m / 5.0), sy0 + 12], fill=c, outline=(240, 235, 220, 255))
    draw.text((sx0, sy0 - 20), "0", fill=(240, 235, 220, 255), font=f_sm)
    draw.text((sx0 + bar_50m * 0.5 - 10, sy0 - 20), "25m", fill=(240, 235, 220, 255), font=f_sm)
    draw.text((sx0 + bar_50m - 12, sy0 - 20), "50m (1:500 试绘比例尺)", fill=(240, 235, 220, 255), font=f_sm)

    # 12. Right-Side Legend & Quantitative Audit Panel
    rx = 1410
    draw.rectangle([rx - 15, 110, W - 30, 1700], fill=(16, 25, 36, 240), outline=(88, 118, 146, 220), width=2)
    cy_t = 132
    draw.text((rx, cy_t), "沧溟古坊市 V6 · 1:500 总平面核验表", fill=(255, 232, 168, 255), font=f_sub); cy_t += 36

    aa = spec["area_audit"]
    za = aa["v6_zones"]
    lines = [
        ("【范围与陆海腾退核算】", (150, 220, 250, 255)),
        (f"登记总范围: {aa['total_m2']:.2f} ㎡ (现岸外框零越界)", (230, 234, 238, 255)),
        (f"施工前自然陆地: {aa['natural_land_m2']:.2f} ㎡ (60.0%)", (230, 234, 238, 255)),
        (f"施工前自然海域: {aa['natural_sea_m2']:.2f} ㎡ (40.0%)", (230, 234, 238, 255)),
        (f"内港腾退开放水域: {za['harbor_open_water_vacated_m2']:.2f} ㎡", (130, 235, 215, 255)),
        (f"架海石木码头占地: {za['sea_deck_built_m2']:.2f} ㎡", (230, 234, 238, 255)),
        (f"建筑总数: {len(spec['buildings'])} 栋 | 摊位: {len(spec['stalls'])} 座 | 重叠: 0", (230, 234, 238, 255)),
        ("", None),
        ("【四大核心区占地】", (150, 220, 250, 255)),
        (f"1. 沿街货市+云锦布庄(8×14+6×8院)+鱼行: {za['zone1_goods_street_and_cloth_m2']:.0f} ㎡", (230, 234, 238, 255)),
        (f"2. 露天百戏场 (18×16m, 7m演区): {za['zone2_baixi_square_m2']:.0f} ㎡", (230, 234, 238, 255)),
        (f"3. 望潮酒楼连戏院 (30×24m, 脊15.2m): {za['zone3_wangchao_tavern_m2']:.0f} ㎡", (255, 200, 160, 255)),
        (f"4. 灯坊+晒灯院+4m巷+千帆灯廊+放灯埠: {za['zone4_lantern_workshop_corridor_pier_m2']:.0f} ㎡", (255, 225, 150, 255)),
        ("", None),
        ("【三条三色路线实测】", (150, 220, 250, 255)),
        (f"■ 橙线·卸货后勤: 主段 {rv['logistics']['main_length_m']}m | 最窄 {rv['logistics']['narrowest_m']}m", (245, 168, 80, 255)),
        ("   1.2m 道具车转弯扫掠半径 2.1m 避开正门与百戏", (200, 205, 210, 255)),
        (f"■ 青线·滨水回路: 全长 {rv['waterfront_loop']['length_m']}m | 最窄 {rv['waterfront_loop']['narrowest_m']}m", (92, 215, 235, 255)),
        ("   酒楼临水段保留 14m 连续无摊观景岸线", (200, 205, 210, 255)),
        (f"■ 朱线·对岸观灯: 全长 {rv['opposite_shore_view']['length_m']}m | 最窄 {rv['opposite_shore_view']['narrowest_m']}m", (248, 122, 108, 255)),
        (f"   实走耗时: {rv['opposite_shore_view']['walk_time_sec_at_8_2ms']}s (8.2m/s) / {rv['opposite_shore_view']['walk_time_sec_stroll_3ms']}s (漫步)", (200, 205, 210, 255)),
        (f"   观景点距主帆: {spec['opposite_shore_view']['dist_to_main_sail_m']}m (目标 30~45m)", (160, 245, 180, 255)),
        ("", None),
        ("【五个编号机位与双回望】", (150, 220, 250, 255)),
        ("① 登岸码头初见望潮酒楼 (47.8m, 东北向)", (255, 240, 145, 255)),
        ("② 望潮酒楼正门外 2m 初见戏台与侧梯", (255, 240, 145, 255)),
        ("③ 灯坊 4m 窄巷出口仰见起帆与主帆海日", (255, 240, 145, 255)),
        ("④ 酒楼二层水廊回望放灯埠与升起天灯", (255, 240, 145, 255)),
        ("⑤ 对岸步行观景点全景 (楼|暗水|三组帆影)", (255, 240, 145, 255)),
        ("◇ 回望 A (青虚线): 酒楼二层认出登岸码头", (145, 245, 215, 255)),
        ("◇ 回望 B (金虚线): 海边/对岸回头认出二层坐窗", (255, 215, 140, 255)),
        ("", None),
        ("【周边设施安全净距】", (150, 220, 250, 255)),
        (f"西栈道 sunshine_forest: {spec['clearances']['boardwalk_sunshine_forest']}m (>=6m)", (165, 235, 175, 255)),
        (f"东栈道 west_arc: {spec['clearances']['boardwalk_west_arc']}m (>=7m)", (165, 235, 175, 255)),
        (f"阳光沙岸船点: {spec['clearances']['dock_sunshine_pier']}m | COAST_3: {spec['clearances']['boat_COAST_3']}m", (165, 235, 175, 255)),
        ("实测角色: 高1.83m | 碰撞Ø0.66m | 镜头距6.0m FOV65°", (225, 210, 175, 255)),
    ]
    for txt, col in lines:
        if txt:
            draw.text((rx, cy_t), txt, fill=col, font=f_sm)
            cy_t += 29
        else:
            cy_t += 12

    draw.text((60, 22), "沧溟古坊市《潮埠入夜》定稿总平面图 (1:500) · 四区落位、内港留白、三色动线与五机位", fill=(255, 242, 204, 255), font=f_title)
    draw.text((60, 62), "基线: v22 V5 现岸安全外框 (40,320.08㎡) | 角色实测 1.83m / 碰撞Ø0.66m / SpringArm 6.0m / FOV 65°", fill=(168, 214, 238, 255), font=f_sub)

    os.makedirs(OUT_DIR, exist_ok=True)
    out_p = os.path.join(OUT_DIR, "fig01_masterplan_1_500.png")
    img.save(out_p)
    os.makedirs(os.path.dirname(OUT_V5_MP), exist_ok=True)
    img.save(OUT_V5_MP)
    print("WROTE", out_p)


def draw_baixi_detail(spec: dict):
    W, H = 1400, 1080
    img = Image.new("RGBA", (W, H), (24, 32, 42, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_t = load_font(24)
    f_s = load_font(15)
    f_sm = load_font(13)

    bx = spec["baixi_square"]
    # World region: X in [-24, +16] (40m), Z in [280, 310] (30m)
    x0_w, z0_w = -24.0, 280.0
    sc = 30.0  # 30 px / m (1:100 crisp architectural scale)
    ox, oy = 110.0, 120.0

    def p2(x, z):
        return (ox + (x - x0_w) * sc, oy + (z - z0_w) * sc)

    # Background Goods Street (X in [-21.5, -9.5]) & Side Lane
    draw.rectangle([p2(-21.5, 280.0), p2(-9.5, 310.0)], fill=(96, 104, 112, 255))
    draw.text(p2(-20.5, 282.0), "沿街货市主通行带\n(净宽 5.5~6.0m)", fill=(235, 240, 245, 255), font=f_s)

    # Low stalls between Goods Street & Baixi (height 2.8m)
    draw.rectangle([p2(-10.8, 282.0), p2(-7.8, 286.5)], fill=(154, 118, 76, 255), outline=(45, 35, 28, 255), width=2)
    draw.text(p2(-10.6, 283.2), "矮棚 2.8m", fill=(255, 244, 215, 255), font=f_sm)
    draw.rectangle([p2(-10.8, 303.5), p2(-7.8, 308.5)], fill=(154, 118, 76, 255), outline=(45, 35, 28, 255), width=2)
    draw.text(p2(-10.6, 305.0), "食摊 2.8m", fill=(255, 244, 215, 255), font=f_sm)

    # Baixi Square 18x16m (X in [-6, 12], Z in [286, 302])
    draw.rectangle([p2(bx["x0"], bx["z0"]), p2(bx["x1"], bx["z1"])], fill=(176, 162, 134, 255), outline=(242, 206, 120, 255), width=3)

    # Outer >= 2.2m bypass walkway shaded cleanly
    draw.rectangle([p2(bx["x0"] + 2.2, bx["z0"] + 2.2), p2(bx["x1"] - 2.2, bx["z1"] - 2.2)], fill=(192, 178, 146, 255), outline=(110, 175, 210, 220), width=2)
    draw.text(p2(-5.5, 286.6), "外围连续绕行带 (净宽 >= 2.2m，满员可穿街)", fill=(32, 66, 88, 255), font=f_sm)

    # Central 7m rammed-earth ring
    cx, cz = bx["center"][0], bx["center"][2]
    cp = p2(cx, cz)
    rr = 3.5 * sc
    draw.ellipse([cp[0] - rr, cp[1] - rr, cp[0] + rr, cp[1] + rr], fill=(228, 214, 182, 255), outline=(148, 86, 52, 255), width=3)
    draw.text((cp[0] - 58, cp[1] + rr - 26), "浅色夯土演区 Ø7.0m", fill=(92, 52, 28, 255), font=f_sm)

    # Performer & Ball Juggling Envelope (3 colored balls: ochre-red, gamboge, off-white)
    pp = p2(bx["performer_pos"][0], bx["performer_pos"][2])
    draw.ellipse([pp[0] - 12, pp[1] - 12, pp[0] + 12, pp[1] + 12], fill=(170, 73, 55, 255), outline=(255, 235, 190, 255), width=2)
    draw.text((pp[0] - 28, pp[1] + 16), "艺人(赭红腰带)", fill=(90, 28, 20, 255), font=f_sm)
    # Ball arc envelope
    br = 1.65 * sc
    draw_dashed_line(draw, (pp[0] - br, pp[1]), (pp[0] + br, pp[1]), (210, 95, 45, 230), 2)
    for off, col in [((-22, -26), (178, 72, 52, 255)), ((0, -38), (225, 178, 56, 255)), ((22, -22), (242, 236, 222, 255))]:
        draw.ellipse([pp[0] + off[0] - 7, pp[1] + off[1] - 7, pp[0] + off[0] + 7, pp[1] + off[1] + 7], fill=col, outline=(40, 30, 25, 255))
    draw.text((pp[0] - 58, pp[1] - 62), "三彩球抛高至 4.85m\n(高出街棚 2.0m)", fill=(120, 42, 24, 255), font=f_sm)

    # 10 Spectators around arc leaving 3.0m entrance gap centered at -150 deg (30 deg off performer front -X)
    gap_deg = bx["entry_gap_angle_deg"]
    for i in range(10):
        ang_deg = -110.0 + i * 26.5  # covers -110 to +128.5 deg, leaving wide 3.0m opening on WSW (-150 deg)
        rad = math.radians(ang_deg)
        sx = cx + math.cos(rad) * 4.4
        sz = cz + math.sin(rad) * 4.4
        sp = p2(sx, sz)
        draw.ellipse([sp[0] - 9, sp[1] - 9, sp[0] + 9, sp[1] + 9], fill=(78, 92, 108, 255), outline=(235, 230, 215, 255), width=2)
    # Mark 3m entry gap
    g1 = p2(cx + math.cos(math.radians(-170)) * 4.4, cz + math.sin(math.radians(-170)) * 4.4)
    g2 = p2(cx + math.cos(math.radians(-128)) * 4.4, cz + math.sin(math.radians(-128)) * 4.4)
    draw.line([g1, g2], fill=(64, 198, 128, 255), width=4)
    draw.text((g1[0] - 110, g1[1] - 8), "人群入口缺口 3.0m\n(偏离正面 30°)", fill=(32, 118, 72, 255), font=f_sm)

    # Old Indigo Backdrop, Tall Acrobatic Pole, Prop Cart, 2 Benches
    bdp = p2(bx["backdrop_pos"][0], bx["backdrop_pos"][2])
    draw.rectangle([bdp[0] - 8, bdp[1] - 75, bdp[0] + 8, bdp[1] + 75], fill=(52, 77, 101, 255), outline=(220, 230, 240, 255), width=2)
    draw.text((bdp[0] - 28, bdp[1] + 82), "旧靛布后台", fill=(215, 232, 248, 255), font=f_sm)
    pol = p2(bx["pole_pos"][0], bx["pole_pos"][2])
    draw.ellipse([pol[0] - 8, pol[1] - 8, pol[0] + 8, pol[1] + 8], fill=(120, 74, 42, 255), outline=(255, 220, 150, 255), width=2)
    draw.text((pol[0] - 18, pol[1] - 28), "高竿7.2m", fill=(75, 42, 20, 255), font=f_sm)
    crt = p2(bx["cart_pos"][0], bx["cart_pos"][2])
    draw.rectangle([crt[0] - 24, crt[1] - 15, crt[0] + 24, crt[1] + 15], fill=(132, 92, 56, 255), outline=(42, 30, 20, 255), width=2)
    draw.text((crt[0] - 20, crt[1] - 8), "道具车", fill=(255, 240, 210, 255), font=f_sm)
    for bnc in bx["benches"]:
        bp = p2(bnc["pos"][0], bnc["pos"][2])
        draw.rectangle([bp[0] - 22, bp[1] - 7, bp[0] + 22, bp[1] + 7], fill=(118, 84, 54, 255), outline=(35, 25, 18, 255))

    # Street Alley Sightline seeing the Colored Balls over the 2.8m Stall Roof!
    eye_st = p2(-15.5, 285.0)
    draw.ellipse([eye_st[0] - 9, eye_st[1] - 9, eye_st[0] + 9, eye_st[1] + 9], fill=(255, 224, 88, 255), outline=(30, 30, 30, 255), width=2)
    draw_arrow(draw, eye_st, (pp[0], pp[1] - 32), (255, 232, 96, 240), width=3, head=11)
    draw.text((eye_st[0] - 48, eye_st[1] + 14), "货街巷口望见彩球视线\n(球顶4.85m越过2.8m棚顶)", fill=(255, 240, 150, 255), font=f_sm)

    # Adjacent Logistics Alley (West of Cloth Shop & North CA_3 at Z=276)
    draw.text(p2(-23.0, 307.0), "注: 后勤路线经西后巷(X=-38.5)及北横巷CA_3(Z=276)绕行，完全避开百戏围观圈与酒楼正门。", fill=(245, 196, 128, 255), font=f_s)
    draw.text((60, 26), "露天百戏场 1:100 局部平面与巷口彩球视线图 (18.0m × 16.0m)", fill=(255, 240, 200, 255), font=f_t)
    draw.text((60, 62), "单轮20秒演出: 5s招客锣声 -> 8s递进抛三彩球 -> 7s向玩家递球/谢场 | 10名看客 + 3.0m偏角入口 + >=2.2m外围绕行带", fill=(168, 214, 236, 255), font=f_s)

    out_p = os.path.join(OUT_DIR, "fig02_baixi_1_100.png")
    img.save(out_p)
    print("WROTE", out_p)


def draw_tavern_sections(spec: dict):
    W, H = 1860, 1140
    img = Image.new("RGBA", (W, H), (22, 30, 40, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_t = load_font(24)
    f_s = load_font(15)
    f_sm = load_font(13)

    draw.text((48, 22), "望潮酒楼 (30.0m × 24.0m) 1:100 纵剖面（正门—堂座—戏台—临水廊）与二层侧席横剖视线图", fill=(255, 240, 200, 255), font=f_t)
    draw.text((48, 56), "依据实测角色高 1.83m / 坐姿眼高 1.18m / 默认 SpringArm 6.0m FOV 65° 定标 | 脊高 15.2m、两翼檐高 6.8m", fill=(168, 214, 236, 255), font=f_s)

    # ---- LEFT PANEL: LONGITUDINAL SECTION (Z: 320 -> 358, 38m span; Y: -2.4 -> 18.0m) ----
    sc = 25.0  # 25 px / m
    lx0, ly0 = 75.0, 920.0  # ground Y=1.75m sits at ly0

    def pl(dm, ym):
        # dm = distance South from Z=321 (正门 at dm=5.0, 戏台 front at dm=21.0, back at dm=26.0, 水廊 at dm=29.0..31.5)
        return (lx0 + dm * sc, ly0 - ym * sc)

    # Water & Quay Foundation
    draw_rect_norm(draw, pl(29.0, -4.15), pl(37.5, -2.0), fill=(28, 66, 98, 255))
    draw.line([pl(29.0, -4.15), pl(37.5, -4.15)], fill=(120, 205, 245, 255), width=2)
    draw.text(pl(31.8, -3.5), "内港水面\nSEA_Y=-2.4", fill=(155, 225, 255, 255), font=f_sm)
    draw_rect_norm(draw, pl(0.0, -1.2), pl(33.0, 0.0), fill=(104, 98, 90, 255), outline=(210, 200, 180, 255), width=2)

    # Tavern 1F Floor & 4.8m Clear Ceiling (partial atrium open over hall dm=10..23!)
    # Zones: dm=5..9 Welcome (4m), dm=9..21 Dining Hall (12m), dm=21..29 Stage & Waterfront Colonnade (8m)
    draw_rect_norm(draw, pl(5.0, 0.0), pl(29.0, 4.8), fill=(64, 48, 38, 185), outline=(215, 188, 148, 230), width=2)
    # Entrance doorway 3.4m clear height at dm=5.0
    draw_rect_norm(draw, pl(4.8, 0.0), pl(5.3, 3.4), fill=(22, 30, 40, 255))
    draw_rect_norm(draw, pl(4.8, 3.4), pl(5.3, 4.8), fill=(142, 54, 44, 255))
    draw.text(pl(2.4, 3.7), "正门净高3.4m\n净宽3.2m", fill=(255, 215, 160, 255), font=f_sm)

    # 2F Floor (front gallery dm=5..10, side atrium void dm=10..23, waterfront gallery dm=26..31.2!)
    draw_rect_norm(draw, pl(5.0, 4.8), pl(10.0, 5.05), fill=(122, 86, 56, 255), outline=(230, 205, 170, 255))
    draw_rect_norm(draw, pl(26.0, 4.8), pl(31.2, 5.05), fill=(122, 86, 56, 255), outline=(230, 205, 170, 255))
    # 2F Balcony Rail (0.98m high) at waterfront edge dm=31.0
    draw_rect_norm(draw, pl(30.9, 5.05), pl(31.15, 6.03), fill=(158, 92, 54, 255))
    draw.text(pl(26.5, 6.8), "二层临水看廊\n(含停留凹位)", fill=(255, 230, 170, 255), font=f_sm)

    # 3F Floor & Private Room (Y=8.6..11.8)
    draw_rect_norm(draw, pl(8.0, 8.6), pl(26.5, 8.85), fill=(122, 86, 56, 255), outline=(230, 205, 170, 255))
    draw_rect_norm(draw, pl(8.0, 8.85), pl(26.5, 11.8), fill=(58, 46, 40, 180), outline=(200, 176, 140, 220), width=2)
    draw.text(pl(14.5, 10.3), "三层小雅间 & 观海廊", fill=(235, 224, 196, 255), font=f_sm)

    # Grand Song-style Main Roof (wide horizontal ridge at Y=15.2m!)
    draw.polygon([pl(4.0, 11.8), pl(17.0, 15.2), pl(30.8, 11.8)], fill=(70, 86, 91, 240), outline=(210, 225, 232, 255))
    draw.line([pl(17.0, 0.0), pl(17.0, 15.2)], fill=(160, 175, 190, 110), width=1)
    draw.text(pl(17.4, 14.8), "主脊高 15.2m (全区最高常设建筑)", fill=(255, 236, 172, 255), font=f_s)

    # Opera Stage (8x5m, height 0.80m, dm=21.0..26.0) + Actor (1.83m) holding Oar
    draw_rect_norm(draw, pl(21.0, 0.0), pl(26.0, 0.80), fill=(138, 96, 62, 255), outline=(245, 220, 170, 255), width=2)
    draw.text(pl(21.5, 0.55), "戏台 8×5×0.8m", fill=(255, 242, 210, 255), font=f_sm)
    # Actor at dm=22.4 (feet 0.80, head 2.63)
    draw_rect_norm(draw, pl(22.2, 0.80), pl(22.6, 2.63), fill=(176, 68, 52, 255), outline=(255, 235, 200, 255))
    draw.line([pl(22.1, 1.3), pl(22.9, 2.9)], fill=(235, 195, 125, 255), width=3)  # Oar
    draw.text(pl(22.8, 2.95), "《归舟》持桨演员", fill=(255, 220, 165, 255), font=f_sm)

    # Dining Tables (h=0.76m, seat h=0.43m, front row 3.8m from stage -> dm=17.2 and dm=12.8)
    for tdm in (12.8, 17.2):
        draw_rect_norm(draw, pl(tdm - 0.65, 0.0), pl(tdm + 0.65, 0.76), fill=(116, 78, 48, 255), outline=(230, 200, 155, 255))
        draw_rect_norm(draw, pl(tdm - 1.15, 0.0), pl(tdm - 0.80, 0.43), fill=(96, 64, 42, 255))
        # Seated guest (head at 1.32m, eye at 1.18m)
        draw_rect_norm(draw, pl(tdm - 1.10, 0.43), pl(tdm - 0.85, 1.35), fill=(78, 112, 146, 255))

    # Entrance character (1.83m) at dm=3.0 (2m outside door!) + Sightline to stage & 1F seated sightline
    draw_rect_norm(draw, pl(2.8, 0.0), pl(3.2, 1.83), fill=(242, 224, 162, 255))
    draw_dashed_line(draw, pl(3.0, 1.55), pl(22.4, 2.45), (255, 235, 105, 240), 2)
    draw_dashed_line(draw, pl(3.0, 1.55), pl(22.4, 0.85), (255, 235, 105, 180), 2)
    draw.text(pl(0.5, 2.1), "②门外2m\n视线直达台口", fill=(255, 240, 130, 255), font=f_sm)

    # 1F Front Row Seated Sightline (dm=16.2, eye 1.18m -> actor head 2.63m & feet 0.80m)
    draw_dashed_line(draw, pl(16.2, 1.18), pl(22.4, 2.60), (115, 238, 195, 240), 2)
    draw_dashed_line(draw, pl(16.2, 1.18), pl(22.4, 0.80), (115, 238, 195, 240), 2)
    draw.text(pl(14.5, 2.3), "前席距台3.8m\n头部+脚步全可见", fill=(130, 245, 205, 255), font=f_sm)

    # 2F Waterfront Viewer (1.83m) looking out at Harbor Pier & Rising Kongming Lanterns
    draw_rect_norm(draw, pl(29.8, 5.05), pl(30.2, 6.88), fill=(242, 224, 162, 255))
    draw_arrow(draw, pl(30.0, 6.60), pl(36.8, 4.4), (255, 188, 92, 245), 3, 10)
    draw_arrow(draw, pl(30.0, 6.60), pl(36.8, 9.6), (255, 220, 120, 220), 2, 9)
    draw.text(pl(32.0, 7.6), "④望埠头举灯 & 升空天灯", fill=(255, 220, 130, 255), font=f_sm)

    # Dimension ticks along bottom
    for d0, d1, lbl in [(5.0, 9.0, "迎客 4m"), (9.0, 21.0, "堂座 12m (6桌24席)"), (21.0, 29.0, "台口及后台 8m")]:
        y_dim = ly0 + 48
        draw.line([(lx0 + d0 * sc, y_dim), (lx0 + d1 * sc, y_dim)], fill=(210, 220, 230, 255), width=2)
        draw.text((lx0 + (d0 + d1) * 0.5 * sc - 42, y_dim + 8), lbl, fill=(220, 230, 238, 255), font=f_sm)

    # ---- RIGHT PANEL: CROSS SECTION (Width 30m: 6m Wing + 18m Hall + 6m Wing) ----
    rx0, ry0 = 1090.0, 920.0
    scx = 22.0  # 22 px / m

    def px(xm, ym):
        return (rx0 + (xm + 15.0) * scx, ry0 - ym * scx)

    # Ground deck
    draw_rect_norm(draw, px(-16.5, -1.0), px(16.5, 0.0), fill=(104, 98, 90, 255), outline=(210, 200, 180, 255))
    # 1F Central Hall 18m (-9..+9) + Two 6m Wings (-15..-9, +9..+15)
    draw_rect_norm(draw, px(-15.0, 0.0), px(15.0, 4.8), fill=(64, 48, 38, 185), outline=(215, 188, 148, 230), width=2)
    # Two lower side wing roofs (eave 6.8m, ridge 8.8m)
    draw.polygon([px(-16.0, 6.8), px(-12.0, 8.8), px(-9.0, 6.8)], fill=(70, 86, 91, 240), outline=(200, 215, 225, 255))
    draw.polygon([px(9.0, 6.8), px(12.0, 8.8), px(16.0, 6.8)], fill=(70, 86, 91, 240), outline=(200, 215, 225, 255))
    draw.text(px(-15.8, 9.5), "低翼檐高 6.8m", fill=(210, 225, 235, 255), font=f_sm)
    draw.text(px(9.8, 9.5), "低翼檐高 6.8m", fill=(210, 225, 235, 255), font=f_sm)

    # 2F Side Galleries + 2.4m rear corridors & open central atrium (-6.5..+6.5)
    draw_rect_norm(draw, px(-15.0, 4.8), px(-6.5, 5.05), fill=(122, 86, 56, 255))
    draw_rect_norm(draw, px(6.5, 4.8), px(15.0, 5.05), fill=(122, 86, 56, 255))
    # Railings & columns along atrium edge
    draw_rect_norm(draw, px(-6.65, 5.05), px(-6.45, 5.95), fill=(168, 102, 58, 255))
    draw_rect_norm(draw, px(6.45, 5.05), px(6.65, 5.95), fill=(168, 102, 58, 255))
    draw_rect_norm(draw, px(-9.1, 0.0), px(-8.8, 11.8), fill=(116, 62, 46, 255))
    draw_rect_norm(draw, px(8.8, 0.0), px(9.1, 11.8), fill=(116, 62, 46, 255))
    # 3F & Main Wide Horizontal Roof (15.2m)
    draw_rect_norm(draw, px(-9.5, 8.6), px(9.5, 11.8), fill=(58, 46, 40, 185), outline=(200, 176, 140, 220), width=2)
    draw.polygon([px(-11.2, 11.8), px(-6.0, 15.2), px(6.0, 15.2), px(11.2, 11.8)], fill=(70, 86, 91, 240), outline=(215, 230, 238, 255))
    draw.text(px(-4.5, 15.8), "宽平主脊 15.2m (翼角轻挑)", fill=(255, 236, 172, 255), font=f_s)

    # Stage in center (-4..+4, h=0.8m) + Actor & Side Entrance Marker
    draw_rect_norm(draw, px(-4.0, 0.0), px(4.0, 0.8), fill=(138, 96, 62, 255), outline=(245, 220, 170, 255), width=2)
    draw_rect_norm(draw, px(-0.2, 0.8), px(0.2, 2.63), fill=(176, 68, 52, 255))
    draw.ellipse([px(-3.9, 1.5)[0] - 6, px(-3.9, 1.5)[1] - 6, px(-3.9, 1.5)[0] + 6, px(-3.9, 1.5)[1] + 6], fill=(255, 210, 95, 255))
    draw.text(px(-4.6, 2.8), "台侧出场口", fill=(255, 215, 130, 255), font=f_sm)

    # 2F Side Gallery Seated Viewer (x=+7.2, eye 5.05+1.18=6.23m) + Front-Row Head + Sightlines to Stage & Entrance!
    draw_rect_norm(draw, px(7.0, 5.05), px(7.4, 6.40), fill=(242, 224, 162, 255))
    draw_dashed_line(draw, px(7.1, 6.23), px(0.0, 1.80), (118, 242, 198, 245), 2)
    draw_dashed_line(draw, px(7.1, 6.23), px(-3.9, 1.50), (255, 215, 115, 245), 2)
    draw.text(px(7.5, 7.6), "二层侧席 (36°侧向)\n后方2.4m走廊不挡视线\n同时看见台口与出场口", fill=(155, 245, 215, 255), font=f_sm)

    # Left 2F Staircase & Waiter Aisle Notes
    draw.text(px(-14.6, 3.2), "双跑楼梯\n净宽 2.0m\n转台 2.4×2.4", fill=(240, 225, 185, 255), font=f_sm)
    for x0, x1, lbl in [(-15.0, -9.0, "西翼 6m"), (-9.0, 9.0, "中堂挑空 18m"), (9.0, 15.0, "东翼 6m")]:
        y_dim = ry0 + 48
        draw.line([px(x0, 0.0)[0], y_dim, px(x1, 0.0)[0], y_dim], fill=(210, 220, 230, 255), width=2)
        draw.text((px((x0 + x1) * 0.5, 0.0)[0] - 32, y_dim + 8), lbl, fill=(220, 230, 238, 255), font=f_sm)

    out_p = os.path.join(OUT_DIR, "fig03_tavern_sections_1_100.png")
    img.save(out_p)
    print("WROTE", out_p)


def draw_sail_clearance(spec: dict):
    W, H = 1860, 1120
    img = Image.new("RGBA", (W, H), (20, 29, 42, 255))
    draw = ImageDraw.Draw(img, "RGBA")
    f_t = load_font(24)
    f_s = load_font(15)
    f_sm = load_font(13)

    sc_d = spec["sail_corridor"]
    draw.text((48, 22), "千帆灯廊 (24.0m × 8.0m) 净空支撑立面/剖面与节点放大图", fill=(255, 240, 200, 255), font=f_t)
    draw.text((48, 56), "四道门架 (0/8/16/24m, 八处柱脚) | 六片弧形绢帆 | 净宽 6.0m (>=5.0m) | 含摆动0.18m与垂穗0.28m最低动态净高 4.89m (>=4.8m)", fill=(168, 214, 236, 255), font=f_s)

    # ---- LEFT: LONGITUDINAL ELEVATION (0..28m x 0..13m) ----
    s_px = 36.0
    ex0, ey0 = 80.0, 930.0

    def pe(xm, ym):
        return (ex0 + xm * s_px, ey0 - ym * s_px)

    # Stone quay ground
    draw_rect_norm(draw, pe(-2.0, -1.0), pe(30.0, 0.0), fill=(112, 108, 100, 255), outline=(220, 214, 198, 255), width=2)

    # 4 Timber Portal Frames at 0, 8, 16, 24m
    mast_hs = [9.0, 11.8, 11.8, 9.0]
    for i, mx in enumerate([0.0, 8.0, 16.0, 24.0]):
        mh = mast_hs[i]
        # Stone plinth base (石座)
        draw_rect_norm(draw, pe(mx - 0.35, 0.0), pe(mx + 0.35, 0.55), fill=(156, 152, 144, 255), outline=(50, 50, 52, 255))
        # Timber mast (木桅)
        draw_rect_norm(draw, pe(mx - 0.16, 0.55), pe(mx + 0.16, mh), fill=(108, 72, 48, 255), outline=(45, 30, 22, 255))
        draw.text(pe(mx - 0.5, -0.7), f"门架{i+1}\n({int(mx)}m)", fill=(235, 225, 200, 255), font=f_sm)

    # Overhead longitudinal cables / beams
    draw.line([pe(0.0, 8.6), pe(8.0, 11.4)], fill=(175, 138, 92, 255), width=4)
    draw.line([pe(8.0, 11.4), pe(16.0, 11.4)], fill=(175, 138, 92, 255), width=5)
    draw.line([pe(16.0, 11.4), pe(24.0, 8.6)], fill=(175, 138, 92, 255), width=4)

    # Draw 3 Sail Pairs (6 sails) with curved bamboo ribs & vermilion sea-sun on Main Sail!
    sail_draws = [
        (2.8, 5.45, 1.8, 2.4, False, "起帆 1A/1B\n顶7.85m"),
        (4.4, 5.55, 1.8, 2.4, False, ""),
        (12.0, 5.35, 4.2, 5.5, True, "满帆主帆 2A\n顶10.85m 海日朱"),
        (9.8, 5.45, 2.8, 3.8, False, "副帆 2B"),
        (19.2, 5.45, 3.0, 2.5, False, "归帆 3A/3B\n顶7.95m"),
        (21.2, 5.55, 3.0, 2.5, False, ""),
    ]
    for sx, sbot, sw, sh, has_sun, lbl in sail_draws:
        top = sbot + sh
        col_fill = (242, 220, 168, 235) if has_sun else (232, 212, 168, 175)
        draw_rect_norm(draw, pe(sx - sw * 0.5, sbot), pe(sx + sw * 0.5, top), fill=col_fill, outline=(146, 98, 58, 255), width=2)
        # Bamboo horizontal ribs (竹肋)
        n_ribs = 5 if has_sun else 3
        for r_i in range(1, n_ribs):
            ry = sbot + sh * (r_i / float(n_ribs))
            draw.line([pe(sx - sw * 0.5, ry), pe(sx + sw * 0.5, ry)], fill=(138, 96, 54, 230), width=2)
        if has_sun:
            sc_c = pe(sx, sbot + sh * 0.58)
            sr = 1.05 * s_px
            draw.ellipse([sc_c[0] - sr, sc_c[1] - sr, sc_c[0] + sr, sc_c[1] + sr], fill=(170, 73, 55, 240))
        # Hanging tassels (0.28m) + worst-case sway dashed envelope (-0.18m)
        for tx in (sx - sw * 0.38, sx, sx + sw * 0.38):
            draw.line([pe(tx, sbot), pe(tx, sbot - 0.28)], fill=(178, 84, 58, 235), width=2)
        if lbl:
            draw.text(pe(sx - 1.2, top + 0.9), lbl, fill=(255, 232, 172, 255), font=f_sm)

    # Dynamic Clearance Red Datum Line at Y = 4.89m (>= 4.80m!)
    draw_dashed_line(draw, pe(-1.5, 4.89), pe(26.5, 4.89), (98, 245, 168, 255), 3, 10, 6)
    draw.text(pe(-1.0, 5.25), "最不利动态净高 = 4.89m >= 4.80m (主帆底5.35 - 摆动0.18 - 垂穗0.28)", fill=(112, 248, 176, 255), font=f_s)

    # Real Character (1.83m) walking under Main Sail
    draw_rect_norm(draw, pe(11.8, 0.0), pe(12.2, 1.83), fill=(242, 224, 162, 255), outline=(40, 35, 30, 255))
    draw.text(pe(12.5, 1.9), "真实角色 1.83m", fill=(255, 242, 195, 255), font=f_sm)

    # ---- RIGHT TOP: CROSS SECTION THROUGH MAIN PORTAL (Width 8.0m, Clear Walk 6.0m >= 5.0m) ----
    cx0, cy0 = 1230.0, 620.0
    sc_c = 44.0

    def pc(zm, ym):
        return (cx0 + zm * sc_c, cy0 - ym * sc_c)

    draw_rect_norm(draw, pc(-1.0, -0.8), pc(9.5, 0.0), fill=(112, 108, 100, 255), outline=(220, 214, 198, 255), width=2)
    # Two masts at z=0.6 & z=7.4 (center-to-center 6.8m, clear width between stone plinths & tied ropes = 6.0m!)
    for mz in (0.6, 7.4):
        draw_rect_norm(draw, pc(mz - 0.35, 0.0), pc(mz + 0.35, 0.55), fill=(156, 152, 144, 255), outline=(45, 45, 48, 255))
        draw_rect_norm(draw, pc(mz - 0.16, 0.55), pc(mz + 0.16, 11.6), fill=(108, 72, 48, 255), outline=(45, 30, 22, 255))
    # Crossbeam at 11.2m
    draw_rect_norm(draw, pc(0.1, 11.1), pc(7.9, 11.45), fill=(96, 62, 42, 255), outline=(220, 190, 145, 255))
    # Curved Main Sail belly profile (arc bulging windward!)
    arc_pts = []
    for k in range(13):
        t = k / 12.0
        yy = 5.35 + t * 5.50
        zz = 4.6 + math.sin(t * math.pi) * 1.15
        arc_pts.append(pc(zz, yy))
    draw.line(arc_pts, fill=(242, 218, 162, 255), width=7)
    # Suspension lines from crossbeam to sail top & side tie-back ropes to mast
    draw.line([pc(4.6, 11.1), pc(4.6, 10.85)], fill=(215, 185, 130, 255), width=3)
    draw.line([pc(7.4, 5.1), pc(4.6, 5.35)], fill=(215, 185, 130, 255), width=2)
    draw.text(pc(1.4, 12.2), "横剖面: 连续通行净宽 6.0m >= 5.0m", fill=(255, 236, 172, 255), font=f_s)
    # Dimension arrow for 6.0m clear width
    draw_arrow(draw, pc(1.0, 2.2), pc(7.0, 2.2), (110, 245, 175, 255), 3, 9)
    draw_arrow(draw, pc(7.0, 2.2), pc(1.0, 2.2), (110, 245, 175, 255), 3, 9)
    draw.text(pc(2.5, 2.65), "净宽 6.0m (绳索收于架侧)", fill=(125, 248, 185, 255), font=f_sm)
    draw_rect_norm(draw, pc(3.8, 0.0), pc(4.2, 1.83), fill=(242, 224, 162, 255))

    # ---- RIGHT BOTTOM: TWO ENLARGED JOINERY DETAILS (Top Suspension Node & Bottom Stone Footing Node) ----
    # Node A: Top Crossbeam + Suspension Point + Bamboo Rib + Sail Hem
    draw.rectangle([1180, 690, 1500, 1060], fill=(28, 38, 52, 255), outline=(140, 175, 205, 255), width=2)
    draw.text((1198, 704), "节点放大 A · 顶部横杆/吊点/篾肋", fill=(255, 232, 168, 255), font=f_s)
    draw.rectangle([1210, 750, 1470, 786], fill=(108, 72, 48, 255), outline=(225, 195, 150, 255), width=2)
    draw.text((1225, 760), "原木横杆 + 榫卯木销", fill=(255, 240, 210, 255), font=f_sm)
    draw.ellipse([1326, 786, 1354, 814], outline=(220, 188, 118, 255), width=4)  # Iron/rope ring
    draw.line([(1340, 814), (1340, 870)], fill=(224, 194, 134, 255), width=4)
    draw.rectangle([1245, 870, 1435, 1020], fill=(238, 218, 170, 240), outline=(156, 102, 58, 255), width=3)
    draw.rectangle([1242, 870, 1438, 884], fill=(158, 120, 66, 255))  # Top bamboo rib
    draw.rectangle([1242, 946, 1438, 958], fill=(158, 120, 66, 255))  # Mid bamboo rib
    draw.text((1258, 898), "素绢帆面 + 浅赭叠缝\n分节弧形竹篾肋", fill=(78, 48, 26, 255), font=f_sm)

    # Node B: Bottom Timber Mast + Carved Stone Plinth + Cleat Rope Tie-Back
    draw.rectangle([1520, 690, 1830, 1060], fill=(28, 38, 52, 255), outline=(140, 175, 205, 255), width=2)
    draw.text((1538, 704), "节点放大 B · 木桅/石座/收绳柱脚", fill=(255, 232, 168, 255), font=f_s)
    draw.rectangle([1635, 750, 1705, 930], fill=(108, 72, 48, 255), outline=(220, 190, 150, 255), width=2)
    draw.rectangle([1610, 930, 1730, 995], fill=(148, 146, 138, 255), outline=(55, 55, 58, 255), width=2)
    draw.rectangle([1560, 995, 1790, 1030], fill=(98, 102, 100, 255), outline=(200, 200, 195, 255), width=2)
    # Rope tied cleanly to mast side cleat (never invading walkway!)
    draw.line([(1705, 815), (1735, 815), (1735, 895), (1705, 895)], fill=(224, 194, 134, 255), width=4)
    draw.text((1715, 790), "灯绳收于架侧\n零侵入净宽", fill=(165, 240, 185, 255), font=f_sm)
    draw.text((1540, 948), "抱鼓石座\nØ0.70m", fill=(235, 235, 230, 255), font=f_sm)

    out_p = os.path.join(OUT_DIR, "fig04_sail_corridor_clearance_section.png")
    img.save(out_p)
    print("WROTE", out_p)


def main():
    with open(LAYOUT_JSON, "r", encoding="utf-8") as f:
        spec = json.load(f)
    with open(SURVEY_JSON, "r", encoding="utf-8") as f:
        survey = json.load(f)
    os.makedirs(OUT_DIR, exist_ok=True)
    draw_masterplan(spec, survey)
    draw_baixi_detail(spec)
    draw_tavern_sections(spec)
    draw_sail_clearance(spec)
    print("ALL_V6_BLUEPRINTS_DONE")


if __name__ == "__main__":
    main()
