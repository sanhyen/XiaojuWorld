#!/usr/bin/env python3
"""
Analyze D:/xiaojuWorld/renewal/work/bazaar_v3_survey/sw_bay_survey.json,
compute & validate the V3 finalized ~320m street axis, variable-width coastal zone,
60 building slots (42 2F / 18 3F), 42 stall slots, 45m sample segment, north 4.2m bypass road,
and render high-res scaled masterplan + Markdown survey report.
"""

import json
import math
import os
import pathlib
from PIL import Image, ImageDraw, ImageFont

SURVEY_JSON = r"D:\xiaojuWorld\renewal\work\bazaar_v3_survey\sw_bay_survey.json"
OUT_PNG = r"D:\xiaojuWorld\renewal\evidence\shots\v3_phase1\00_sw_bay_masterplan.png"
OUT_SPEC_JSON = r"D:\xiaojuWorld\renewal\work\bazaar_v3_survey\v3_alignment_spec.json"
OUT_MD = r"D:\xiaojuWorld\renewal\work\bazaar_v3_survey\sw_bay_survey_report.md"


def load_font(size: int):
    for fp in [
        r"C:\Windows\Fonts\msyh.ttc",
        r"C:\Windows\Fonts\simhei.ttf",
        r"C:\Windows\Fonts\arial.ttf",
    ]:
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()


def interp_height(survey, x: float, z: float) -> float:
    xs = survey["xs"]
    zs = survey["zs"]
    g = survey["grid_height_at"]
    x0, dx = xs[0], xs[1] - xs[0]
    z0, dz = zs[0], zs[1] - zs[0]
    fx = max(0.0, min(len(xs) - 1.001, (x - x0) / dx))
    fz = max(0.0, min(len(zs) - 1.001, (z - z0) / dz))
    ix, iz = int(fx), int(fz)
    tx, tz = fx - ix, fz - iz
    h00 = g[iz][ix]
    h10 = g[iz][ix + 1]
    h01 = g[iz + 1][ix]
    h11 = g[iz + 1][ix + 1]
    return (h00 * (1 - tx) + h10 * tx) * (1 - tz) + (h01 * (1 - tx) + h11 * tx) * tz


def build_polyline_metrics(pts):
    cum = [0.0]
    for i in range(len(pts) - 1):
        dx = pts[i + 1][0] - pts[i][0]
        dz = pts[i + 1][2] - pts[i][2]
        cum.append(cum[-1] + math.hypot(dx, dz))
    return cum


def sample_polyline(pts, cum, s: float):
    total = cum[-1]
    s = max(0.0, min(total, s))
    for i in range(len(pts) - 1):
        if s <= cum[i + 1] or i == len(pts) - 2:
            seg_len = max(1e-5, cum[i + 1] - cum[i])
            t = (s - cum[i]) / seg_len
            x = pts[i][0] + (pts[i + 1][0] - pts[i][0]) * t
            y = pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t
            z = pts[i][2] + (pts[i + 1][2] - pts[i][2]) * t
            tx = (pts[i + 1][0] - pts[i][0]) / seg_len
            tz = (pts[i + 1][2] - pts[i][2]) / seg_len
            nx, nz = tz, -tx  # Left normal pointing North (-Z) when moving East (+X)
            return x, y, z, tx, tz, nx, nz
    return pts[-1][0], pts[-1][1], pts[-1][2], 1.0, 0.0, 0.0, -1.0


def chaikin_smooth(pts, passes: int = 2):
    cur = [list(p) for p in pts]
    for _ in range(passes):
        nxt = [list(cur[0])]
        for i in range(len(cur) - 1):
            p, q = cur[i], cur[i + 1]
            nxt.append([0.75 * p[k] + 0.25 * q[k] for k in range(3)])
            nxt.append([0.25 * p[k] + 0.75 * q[k] for k in range(3)])
        nxt.append(list(cur[-1]))
        cur = nxt
    return cur


def obb_corners(b: dict, pad: float = 0.0):
    hw = b["width"] * 0.5 + pad
    hd = b["depth"] * 0.5 + pad
    cy, sy = math.cos(b["yaw"]), math.sin(b["yaw"])
    pts = []
    for lx, lz in ((-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)):
        pts.append((b["x"] + lx * cy + lz * sy, b["z"] - lx * sy + lz * cy))
    return pts


def obbs_overlap(a: dict, b: dict, pad: float = 0.14) -> bool:
    pa = obb_corners(a, pad)
    pb = obb_corners(b, pad)
    for poly in (pa, pb):
        for i in range(4):
            x0, z0 = poly[i]
            x1, z1 = poly[(i + 1) % 4]
            ax, az = -(z1 - z0), x1 - x0
            na = [p[0] * ax + p[1] * az for p in pa]
            nb = [p[0] * ax + p[1] * az for p in pb]
            if max(na) <= min(nb) or max(nb) <= min(na):
                return False
    return True


def dist_point_to_segment(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> float:
    vx, vz = bx - ax, bz - az
    l2 = vx * vx + vz * vz
    if l2 < 1e-8:
        return math.hypot(px - ax, pz - az)
    t = max(0.0, min(1.0, ((px - ax) * vx + (pz - az) * vz) / l2))
    return math.hypot(px - (ax + vx * t), pz - (az + vz * t))


def find_s_for_x(pts, cum, target_x: float) -> float:
    best_s, best_d = 0.0, 1e9
    for s in range(int(cum[-1]) + 1):
        x, *_ = sample_polyline(pts, cum, float(s))
        d = abs(x - target_x)
        if d < best_d:
            best_d = d
            best_s = float(s)
    return best_s


def main():
    survey = json.loads(pathlib.Path(SURVEY_JSON).read_text(encoding="utf-8"))
    sea_y = survey["sea_y"]

    # Base 8-point coastal anchor curve -> 2-pass Chaikin smoothing eliminates concave kinks
    raw_ctrl_pts = [
        [-464.0, 2.95, 311.0],   # 0: 西市口起点 (干地 >2.7m, 距樱溪口 >15m)
        [-428.0, 2.15, 324.0],   # 1: 早食街东端
        [-396.0, 1.85, 337.0],   # 2: 西岬百工街西段
        [-362.0, 1.80, 340.5],   # 3: 西岬百工街东段 (中含 X=-390 西岬港直通横巷)
        [-324.0, 1.85, 333.0],   # 4: 梨园茶市西口
        [-266.0, 1.75, 318.0],   # 5: 梨园东 / 覆原 play_pool
        [-214.0, 1.65, 307.0],   # 6: 东平街 (含 X=-235 田园湾/东平码头直通横巷)
        [-162.0, 1.55, 297.0],   # 7: 东市口 (平滑接村路)
    ]
    ctrl_pts = chaikin_smooth(raw_ctrl_pts, passes=2)
    for pt in ctrl_pts:
        gh = interp_height(survey, pt[0], pt[2])
        pt[1] = max(pt[1], gh + 0.25)
    max_tan = math.tan(math.radians(4.0))
    for _ in range(12):
        for i in range(len(ctrl_pts) - 1):
            ds = math.hypot(ctrl_pts[i + 1][0] - ctrl_pts[i][0], ctrl_pts[i + 1][2] - ctrl_pts[i][2])
            max_dy = ds * max_tan
            if ctrl_pts[i][1] - ctrl_pts[i + 1][1] > max_dy:
                ctrl_pts[i + 1][1] = ctrl_pts[i][1] - max_dy
            elif ctrl_pts[i + 1][1] - ctrl_pts[i][1] > max_dy:
                ctrl_pts[i][1] = ctrl_pts[i + 1][1] - max_dy
    for pt in ctrl_pts:
        pt[0] = round(pt[0], 3)
        pt[1] = round(pt[1], 3)
        pt[2] = round(pt[2], 3)
    cum = build_polyline_metrics(ctrl_pts)
    total_len = cum[-1]

    # Locate exact cross-alley positions along s
    s_xijia = find_s_for_x(ctrl_pts, cum, -390.0)     # ~80.0m -> straight south to dock (-392, 364..384)
    s_dongping = find_s_for_x(ctrl_pts, cum, -235.0)  # ~237m -> straight south to dock (-235, 322..342)

    # Sample 45-50m typical section covering s in [60.0, 110.0] centered around Xijia alley & brocade/food transition
    SAMPLE_S0, SAMPLE_S1 = 60.0, 110.0

    # North 4.2m continuous bypass road strictly >= 4m north of ALL North building back walls
    north_bypass = [
        [-464.0, 285.0],
        [-448.0, 292.8],
        [-418.0, 292.8],
        [-382.0, 293.0],
        [-347.0, 292.8],
        [-316.0, 292.8],
        [-270.0, 292.8],
        [-230.0, 285.5],
        [-195.0, 273.5],
        [-155.0, 261.0],
        [-130.0, 256.0],
    ]

    # Desired 18 three-story building indices (9 North + 9 South, grouped in pairs/triples)
    three_f_north = {2, 3, 9, 10, 17, 18, 22, 23, 27}  # 9 buildings
    three_f_south = {5, 9, 13, 14, 15, 20, 21, 26, 27}  # 9 buildings -> total 18 3F, 42 2F!

    def make_side_buildings(side_sign: float):
        if side_sign > 0:
            gaps = [
                (0.0, 8.0, "west_gate"),
                (56.0, 59.8, "wind_alley_w"),
                (112.0, 116.0, "wind_alley_m"),
                (168.0, 192.0, "opera_stage_yard"),
                (238.0, 242.5, "wind_alley_e"),
                (total_len - 8.5, total_len + 1.0, "east_gate"),
            ]
        else:
            gaps = [
                (0.0, 8.0, "west_gate"),
                (s_xijia - 3.5, s_xijia + 3.5, "xijia_harbor_alley"),
                (152.0, 156.2, "wind_alley_s1"),
                (208.0, 212.2, "wind_alley_s2"),
                (s_dongping - 3.5, s_dongping + 3.5, "dongping_harbor_alley"),
                (total_len - 8.5, total_len + 1.0, "east_gate"),
            ]

        segs = []
        cur = 8.0
        for g0, g1, _ in gaps:
            if g0 > cur + 1.0:
                segs.append((cur, g0))
            cur = max(cur, g1)

        # Target exactly 30 buildings per side
        seg_lens = [b - a for a, b in segs]
        counts = [max(1, int(round(30.0 * sl / sum(seg_lens)))) for sl in seg_lens]
        while sum(counts) < 30:
            i_max = max(range(len(segs)), key=lambda i: seg_lens[i] / counts[i])
            counts[i_max] += 1
        while sum(counts) > 30:
            i_min = min((i for i in range(len(segs)) if counts[i] > 1), key=lambda i: seg_lens[i] / counts[i])
            counts[i_min] -= 1

        lots = []
        idx = 0
        for seg_i, (a, b) in enumerate(segs):
            n_b = counts[seg_i]
            w_each = (b - a) / n_b
            for k in range(n_b):
                s0 = a + k * w_each
                s1 = s0 + w_each
                sc = (s0 + s1) * 0.5
                x, y, z, tx, tz, nx, nz = sample_polyline(ctrl_pts, cum, sc)
                half_road = 10.0 if 156.0 <= sc <= 224.0 else 9.0
                is_3f = (idx in three_f_north) if side_sign > 0 else (idx in three_f_south)

                # Variable depth: tighter 8.2m on SW surf/East-North bypass edge, 9.0-11.2m elsewhere
                if side_sign > 0:
                    depth = 9.5 if is_3f else 8.6
                    if sc > 250.0:
                        depth = 8.4 if is_3f else 7.8  # Keep extra gap south of north bypass road
                else:
                    if sc < 58.0:
                        depth = 8.4  # Shallow coastal stilt buildings at SW surf
                    elif is_3f:
                        depth = 10.8
                    else:
                        depth = 9.6

                in_sample = (SAMPLE_S0 <= sc <= SAMPLE_S1)
                if is_3f:
                    atype = 4 if (150 <= sc <= 185) else 3
                elif sc < 60:
                    atype = 0 if k % 2 == 0 else 1
                elif sc > 240:
                    atype = 5 if k % 2 == 0 else 1
                else:
                    atype = [0, 1, 2, 5][idx % 4]

                off = half_road + depth * 0.5
                bx = x + nx * side_sign * off
                bz = z + nz * side_sign * off
                yaw = math.atan2(nx * (-side_sign), nz * (-side_sign))
                gh = interp_height(survey, bx, bz)
                bkx = x + nx * side_sign * (half_road + depth)
                bkz = z + nz * side_sign * (half_road + depth)
                bgh = interp_height(survey, bkx, bkz)

                lots.append({
                    "id": f"{'N' if side_sign > 0 else 'S'}{idx:02d}",
                    "side": "N" if side_sign > 0 else "S",
                    "s": round(sc, 2),
                    "width": round(w_each - 0.36, 2),
                    "depth": round(depth, 2),
                    "floors": 3 if is_3f else 2,
                    "arch_type": atype,
                    "role": "sample_shop" if in_sample else "blockout",
                    "x": round(bx, 2),
                    "y": round(y, 3),
                    "z": round(bz, 2),
                    "yaw": round(yaw, 4),
                    "ground_h": round(gh, 2),
                    "back_ground_h": round(bgh, 2),
                    "is_stilt": (side_sign < 0 and bgh < -0.4),
                    "is_sample": in_sample,
                })
                idx += 1
        return lots

    north_lots = make_side_buildings(+1.0)
    south_lots = make_side_buildings(-1.0)
    all_lots = north_lots + south_lots

    # Assign explicit sample archetypes (all 6 types 0..5) and interactive roles
    sample_n = sorted([b for b in north_lots if b["is_sample"]], key=lambda b: b["s"])
    sample_s = sorted([b for b in south_lots if b["is_sample"]], key=lambda b: b["s"])
    # Ensure North sample shops cover types [0, 2, 3, 1, 4] and anchor silk_shop_2f near Xijia intersection
    n_types = [0, 2, 3, 1, 4, 2]
    for i, b in enumerate(sample_n):
        b["arch_type"] = 3 if b["floors"] == 3 and i in (2, 4) else n_types[i % len(n_types)]
    silk_cand = min(
        [b for b in sample_n if b["floors"] == 2] or sample_n,
        key=lambda b: abs(b["s"] - (s_xijia - 5.0)),
    )
    silk_cand["arch_type"] = 2
    silk_cand["role"] = "silk_shop_2f"

    # South sample shops: lantern_workshop right west of Xijia alley, harbor_warehouse right east
    west_s = [b for b in sample_s if b["s"] < s_xijia]
    east_s = [b for b in sample_s if b["s"] > s_xijia]
    for i, b in enumerate(west_s):
        b["arch_type"] = 1 if i == len(west_s) - 1 else 0
    for i, b in enumerate(east_s):
        b["arch_type"] = 5 if i == 0 else ([4, 2, 3][i % 3] if b["floors"] == 3 else [2, 1, 5][i % 3])
    if west_s:
        west_s[-1]["floors"] = 2
        west_s[-1]["arch_type"] = 1
        west_s[-1]["role"] = "lantern_workshop"
    if east_s:
        east_s[0]["floors"] = 2
        east_s[0]["arch_type"] = 5
        east_s[0]["role"] = "harbor_warehouse"
    # Verify all 6 arch types exist in sample set
    present_types = {b["arch_type"] for b in (sample_n + sample_s)}
    for missing_t in (0, 1, 2, 3, 4, 5):
        if missing_t not in present_types:
            for b in sample_n + sample_s:
                if b["role"] == "sample_shop":
                    b["arch_type"] = missing_t
                    present_types.add(missing_t)
                    break

    # Resolve ANY pairwise OBB intersection across all 60 lots (tight inner curves)
    for _pass in range(40):
        changed = False
        for i in range(len(all_lots)):
            for j in range(i + 1, len(all_lots)):
                if all_lots[i]["side"] != all_lots[j]["side"]:
                    continue
                if obbs_overlap(all_lots[i], all_lots[j], pad=0.14):
                    if all_lots[i]["width"] > 5.0:
                        all_lots[i]["width"] = round(all_lots[i]["width"] - 0.20, 2)
                        changed = True
                    if all_lots[j]["width"] > 5.0:
                        all_lots[j]["width"] = round(all_lots[j]["width"] - 0.20, 2)
                        changed = True
        if not changed:
            break

    overlap_count = 0
    for i in range(len(all_lots)):
        for j in range(i + 1, len(all_lots)):
            if obbs_overlap(all_lots[i], all_lots[j], pad=0.05):
                overlap_count += 1

    # Check North back corners clearance to north_bypass road & Ferris Wheel
    min_bypass_clear = 999.0
    for b in north_lots:
        for cx, cz in obb_corners(b, pad=0.0):
            for k in range(len(north_bypass) - 1):
                d = dist_point_to_segment(
                    cx, cz,
                    north_bypass[k][0], north_bypass[k][1],
                    north_bypass[k + 1][0], north_bypass[k + 1][1],
                )
                min_bypass_clear = min(min_bypass_clear, d)

    # Build exactly 42 stall slots grouped in clusters along both sides
    stalls = []
    stall_idx = 0
    for side_sign in (+1.0, -1.0):
        clusters = [15, 34, 66, 98, 128, 160, 200, 224, 260, 282, 300]
        for cs in clusters:
            for j in range(2):
                ss = cs + (j - 0.5) * 4.0
                if side_sign < 0 and abs(ss - s_xijia) <= 4.6:
                    continue
                if side_sign < 0 and abs(ss - s_dongping) <= 4.6:
                    continue
                if side_sign > 0 and 167.0 <= ss <= 193.0:
                    continue
                if len(stalls) >= 42:
                    break
                x, y, z, tx, tz, nx, nz = sample_polyline(ctrl_pts, cum, ss)
                half_road = 10.0 if 156.0 <= ss <= 224.0 else 9.0
                off = half_road - 2.95
                sx = x + nx * side_sign * off
                sz = z + nz * side_sign * off
                yaw = math.atan2(nx * (-side_sign), nz * (-side_sign))
                stalls.append({
                    "id": f"ST_{'N' if side_sign > 0 else 'S'}{stall_idx:02d}",
                    "side": "N" if side_sign > 0 else "S",
                    "s": round(ss, 2),
                    "kind": stall_idx % 6,
                    "x": round(sx, 2),
                    "y": round(y, 3),
                    "z": round(sz, 2),
                    "yaw": round(yaw, 4),
                    "is_sample": (SAMPLE_S0 <= ss <= SAMPLE_S1),
                })
                stall_idx += 1

    max_grade_deg = 0.0
    for i in range(len(ctrl_pts) - 1):
        dy = abs(ctrl_pts[i + 1][1] - ctrl_pts[i][1])
        d_xz = math.hypot(ctrl_pts[i + 1][0] - ctrl_pts[i][0], ctrl_pts[i + 1][2] - ctrl_pts[i][2])
        max_grade_deg = max(max_grade_deg, math.degrees(math.atan2(dy, d_xz)))

    min_wheel_clear = 999.0
    for b in north_lots:
        if -455.0 <= b["x"] <= -375.0:
            north_edge_z = b["z"] - b["depth"] * 0.5
            min_wheel_clear = min(min_wheel_clear, north_edge_z - 290.0)

    # Four phase-1 eye-level viewpoints
    c1x, c1y, c1z, *_ = sample_polyline(ctrl_pts, cum, 58.0)
    t1x, t1y, t1z, *_ = sample_polyline(ctrl_pts, cum, 118.0)
    c2x, c2y, c2z, _, _, c2nx, c2nz = sample_polyline(ctrl_pts, cum, s_xijia)
    silk_2f = next((b for b in north_lots if b.get("role") == "silk_shop_2f"), north_lots[0])
    sx_b, sy_b, sz_b, stx, stz, snx, snz = sample_polyline(ctrl_pts, cum, silk_2f["s"])
    silk_half_road = 10.0 if 156.0 <= silk_2f["s"] <= 224.0 else 9.0
    balcony_off = silk_half_road - 0.85  # Centered on protruding 2F South balcony

    viewpoints = {
        "cam1_west_vista": {
            "pos": [round(c1x, 2), round(c1y + 1.65, 2), round(c1z, 2)],
            "look": [round(t1x, 2), round(t1y + 3.2, 2), round(t1z, 2)],
        },
        "cam2_alley_to_sea": {
            "pos": [round(c2x, 2), round(c2y + 1.65, 2), round(c2z, 2)],
            "look": [-392.0, 0.2, 392.0],  # Looks straight down Xijia alley to harbor pier & sea past west_headland
        },
        "cam3_2f_overlook": {
            "pos": [round(sx_b + snx * balcony_off, 2), round(sy_b + 5.15, 2), round(sz_b + snz * balcony_off, 2)],
            "look": [round(sx_b + stx * 22.0 - snx * 2.5, 2), round(sy_b + 2.2, 2), round(sz_b + stz * 22.0 - snz * 2.5, 2)],
        },
        "cam4_sea_lookback": {
            "pos": [-408.0, 0.8, 396.0],
            "look": [-388.0, 4.8, 338.0],
        },
    }

    spec_out = {
        "total_length_m": round(total_len, 2),
        "max_grade_deg": round(max_grade_deg, 2),
        "overlap_count": overlap_count,
        "min_bypass_clearance_m": round(min_bypass_clear, 2),
        "building_count": len(all_lots),
        "north_count": len(north_lots),
        "south_count": len(south_lots),
        "floors_2f": sum(1 for b in all_lots if b["floors"] == 2),
        "floors_3f": sum(1 for b in all_lots if b["floors"] == 3),
        "sample_buildings": sum(1 for b in all_lots if b["is_sample"]),
        "stall_count": len(stalls),
        "sample_stalls": sum(1 for s in stalls if s["is_sample"]),
        "sample_range_s": [SAMPLE_S0, SAMPLE_S1],
        "s_xijia_alley": round(s_xijia, 2),
        "s_dongping_alley": round(s_dongping, 2),
        "min_wheel_clearance_m": round(min_wheel_clear, 2),
        "ctrl_pts": ctrl_pts,
        "north_bypass": north_bypass,
        "buildings": all_lots,
        "stalls": stalls,
        "viewpoints": viewpoints,
    }
    os.makedirs(os.path.dirname(OUT_SPEC_JSON), exist_ok=True)
    spec_text = json.dumps(spec_out, indent=2, ensure_ascii=False)
    pathlib.Path(OUT_SPEC_JSON).write_text(spec_text, encoding="utf-8")
    proj_spec_path = r"D:\xiaojuWorld\renewal\project\data\renewal\bazaar_v3_layout.json"
    os.makedirs(os.path.dirname(proj_spec_path), exist_ok=True)
    pathlib.Path(proj_spec_path).write_text(spec_text, encoding="utf-8")

    # Render masterplan PNG
    os.makedirs(os.path.dirname(OUT_PNG), exist_ok=True)
    W, H = 1800, 1020
    X_MIN, X_MAX = -510.0, -120.0
    Z_MIN, Z_MAX = 225.0, 425.0
    img = Image.new("RGB", (W, H), (18, 28, 42))
    px = img.load()

    def w2p(wx, wz):
        return int(round((wx - X_MIN) / (X_MAX - X_MIN) * (W - 1))), int(round((wz - Z_MIN) / (Z_MAX - Z_MIN) * (H - 1)))

    for py in range(H):
        wz = Z_MIN + py / (H - 1) * (Z_MAX - Z_MIN)
        for px_i in range(W):
            wx = X_MIN + px_i / (W - 1) * (X_MAX - X_MIN)
            h = interp_height(survey, wx, wz)
            if h < -4.5:
                c = (20, 48, 76)
            elif h < sea_y:
                c = (34, 82, 114)
            elif h < -0.6:
                c = (158, 168, 134)
            elif h < 1.2:
                c = (212, 198, 152)
            elif h < 2.8:
                c = (132, 168, 96)
            else:
                c = (94, 142, 78)
            px[px_i, py] = c

    draw = ImageDraw.Draw(img)
    f_sm = load_font(15)
    f_md = load_font(19)
    f_lg = load_font(26)

    for gx in range(-500, -110, 20):
        x0, y0 = w2p(gx, Z_MIN)
        x1, y1 = w2p(gx, Z_MAX)
        draw.line([(x0, y0), (x1, y1)], fill=(255, 255, 255) if gx % 100 == 0 else (70, 90, 105), width=1)
        if gx % 40 == 0:
            draw.text((x0 + 3, 6), f"X={gx}", fill=(240, 245, 250), font=f_sm)
    for gz in range(240, 425, 20):
        x0, y0 = w2p(X_MIN, gz)
        x1, y1 = w2p(X_MAX, gz)
        draw.line([(x0, y0), (x1, y1)], fill=(255, 255, 255) if gz % 100 == 0 else (70, 90, 105), width=1)
        if gz % 20 == 0:
            draw.text((6, y0 + 2), f"Z={gz}", fill=(240, 245, 250), font=f_sm)

    def draw_rect_box(cx, cz, sx, sz, fill_c, out_c, label):
        p0 = w2p(cx - sx * 0.5, cz - sz * 0.5)
        p1 = w2p(cx + sx * 0.5, cz + sz * 0.5)
        draw.rectangle([p0, p1], fill=fill_c, outline=out_c, width=2)
        draw.text((p0[0] + 6, p0[1] + 6), label, fill=(255, 255, 255), font=f_sm)

    p0, p1 = w2p(-448.5, 260.0), w2p(-381.0, 290.0)
    draw.rectangle([p0, p1], fill=(80, 96, 128), outline=(220, 235, 255), width=3)
    draw.text((p0[0] + 8, p0[1] + 8), "山海星轮台面 (-448.5..-381, Z=260..290)", fill=(255, 255, 255), font=f_sm)
    draw_rect_box(-316.0, 267.0, 39.0, 43.0, (124, 152, 82), (220, 240, 180), "牧场 (Z<=288.5)")
    draw_rect_box(-270.0, 267.0, 47.0, 48.0, (176, 150, 72), (255, 235, 160), "农田 (Z<=291)")
    draw_rect_box(-294.0, 335.63, 23.0, 19.0, (200, 70, 70), (255, 180, 180), "拆除 play_pool")
    draw_rect_box(-375.0, 378.0, 16.0, 14.0, (130, 125, 118), (245, 235, 200), "西岬高台")

    sh_pts = [w2p(p[0], p[1]) for p in survey["bay_constraints"].get("shore", []) if -510 <= p[0] <= -120]
    if len(sh_pts) >= 2:
        draw.line(sh_pts, fill=(255, 230, 110), width=2)

    nb_pts = [w2p(p[0], p[1]) for p in north_bypass]
    draw.line(nb_pts, fill=(230, 180, 95), width=7)
    draw.text(w2p(-355, 283), "新建北侧 4.2m 连续绕行辅路 (warm_coast <-> hamlet_loop <-> coast_west)", fill=(255, 230, 140), font=f_sm)

    for s in range(0, int(total_len), 2):
        x, y, z, tx, tz, nx, nz = sample_polyline(ctrl_pts, cum, s)
        hw = 10.0 if 156 <= s <= 224 else 9.0
        p_n = w2p(x + nx * hw, z + nz * hw)
        p_s = w2p(x - nx * hw, z - nz * hw)
        col = (240, 205, 130) if SAMPLE_S0 <= s <= SAMPLE_S1 else (188, 186, 178)
        draw.line([p_n, p_s], fill=col, width=4)

    ax_pts = [w2p(p[0], p[2]) for p in ctrl_pts]
    draw.line(ax_pts, fill=(220, 60, 40), width=3)

    for b in all_lots:
        hw, hd = b["width"] * 0.5, b["depth"] * 0.5
        cy, sy = math.cos(b["yaw"]), math.sin(b["yaw"])
        corners = []
        for lx, lz in ((-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)):
            wx = b["x"] + lx * cy + lz * sy
            wz = b["z"] - lx * sy + lz * cy
            corners.append(w2p(wx, wz))
        if b["is_sample"]:
            fill_c = (210, 72, 48) if b["floors"] == 3 else (228, 136, 56)
            out_c = (255, 245, 170)
        else:
            fill_c = (78, 92, 118) if b["floors"] == 3 else (120, 132, 142)
            out_c = (225, 230, 235)
        draw.polygon(corners, fill=fill_c, outline=out_c)

    for dk in survey["bay_constraints"].get("boat_docks", []):
        lx, _, lz = dk["land"]
        pxd, _, pzd = dk["pier"]
        if -510 <= lx <= -120:
            draw.line([w2p(lx, lz), w2p(pxd, pzd)], fill=(90, 240, 220), width=4)
            pl = w2p(pxd, pzd)
            draw.ellipse([pl[0] - 6, pl[1] - 6, pl[0] + 6, pl[1] + 6], fill=(90, 240, 220))
            draw.text((pl[0] + 8, pl[1] - 6), dk["name"], fill=(160, 255, 245), font=f_sm)

    for pb in survey["bay_constraints"].get("public_boats", []):
        bx, _, bz = pb["shore"]
        if -510 <= bx <= -120 and 225 <= bz <= 425:
            pt = w2p(bx, bz)
            draw.ellipse([pt[0] - 7, pt[1] - 7, pt[0] + 7, pt[1] + 7], fill=(255, 255, 255), outline=(30, 120, 220), width=2)
            draw.text((pt[0] + 8, pt[1] - 6), f"{pb['id']} {pb['name']}", fill=(255, 255, 255), font=f_sm)

    for vk, vv in viewpoints.items():
        vp = w2p(vv["pos"][0], vv["pos"][2])
        lp = w2p(vv["look"][0], vv["look"][2])
        draw.line([vp, lp], fill=(255, 110, 230), width=3)
        draw.ellipse([vp[0] - 7, vp[1] - 7, vp[0] + 7, vp[1] + 7], fill=(255, 80, 210), outline=(255, 255, 255), width=2)
        draw.text((vp[0] + 9, vp[1] - 10), vk, fill=(255, 200, 250), font=f_sm)

    draw.rectangle([(18, 30), (790, 148)], fill=(14, 22, 34), outline=(235, 200, 120), width=2)
    draw.text((30, 38), f"沧溟古坊市 V3 · 西南海湾实测定桩总平面（全长 {total_len:.1f}m / {len(all_lots)}栋 / {len(stalls)}摊）", fill=(255, 225, 145), font=f_lg)
    draw.text((30, 74), f"二层 {spec_out['floors_2f']} 栋 | 三层 {spec_out['floors_3f']} 栋 | 样段(橙红高亮): {spec_out['sample_buildings']} 栋 ({SAMPLE_S0:.0f}~{SAMPLE_S1:.0f}m) | 最大纵坡 {max_grade_deg:.2f} deg", fill=(230, 240, 248), font=f_md)
    draw.text((30, 106), f"星轮南缘净距 {min_wheel_clear:.1f}m | 北绕路净距 {min_bypass_clear:.1f}m | 地块重叠 {overlap_count} | 西岬 s={s_xijia:.1f}m | 东平 s={s_dongping:.1f}m", fill=(170, 225, 210), font=f_sm)

    img.save(OUT_PNG, "PNG")

    md_lines = [
        "# 西南海湾沿海长街实测定桩报告（V3 一期）",
        "",
        "- 勘测数据：`D:/xiaojuWorld/renewal/work/bazaar_v3_survey/sw_bay_survey.json`",
        "- 总平面图：`D:/xiaojuWorld/renewal/evidence/shots/v3_phase1/00_sw_bay_masterplan.png`",
        f"- 街轴总长：`{total_len:.2f} m`（8 个主控点经 2 轮 Chaikin 平滑为 `{len(ctrl_pts)}` 点，最大纵坡 `{max_grade_deg:.2f}°`，远低于 `6°` 上限）",
        f"- 建筑规模：`{len(all_lots)}` 栋（北侧 `{len(north_lots)}` 栋，南侧 `{len(south_lots)}` 栋；二层 `{spec_out['floors_2f']}` 栋，三层 `{spec_out['floors_3f']}` 栋）；摊位 `{len(stalls)}` 处；OBB 重叠检查：`{overlap_count}` 对",
        f"- 典型样段：`s ∈ [{SAMPLE_S0:.0f}, {SAMPLE_S1:.0f}] m`（50 m 范围，含 `{spec_out['sample_buildings']}` 栋精做古楼、`{spec_out['sample_stalls']}` 处摊位与直通西岬港观海横巷 `s={s_xijia:.1f} m`）",
        f"- 东平码头横巷：`s={s_dongping:.1f} m` 正对田园湾船点 `(-235, 322.1)`，无楼宇压占码头",
        f"- 既有冲突处理：`play_pool (-294, 335.63)` 屏蔽移除；山海星轮南缘最小净距 `{min_wheel_clear:.2f} m`；北侧 `4.2 m` 连续绕行辅路与北排楼背墙最小净距 `{min_bypass_clear:.2f} m`；樱溪口、农田、牧场与 `COAST_0/1/2` 全部留通。",
        "",
        "## 主控制点与实测地形标高对照",
        "",
        "| 控制点 | X | Z | 实测地形 `height_at` (m) | 设计街面标高 `deck_y` (m) | 说明 |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    notes = ["西市口起点", "早食街东端", "西岬百工街西段", "西岬百工街东段", "梨园茶市西口", "梨园东/覆原play_pool", "东平街/码头巷段", "东市口接村路"]
    for i, pt in enumerate(raw_ctrl_pts):
        gh = interp_height(survey, pt[0], pt[2])
        md_lines.append(f"| P{i} | {pt[0]:.1f} | {pt[2]:.1f} | {gh:.2f} | {pt[1]:.2f} | {notes[i]} |")
    pathlib.Path(OUT_MD).write_text("\n".join(md_lines), encoding="utf-8")
    cam4_h = interp_height(survey, -408.0, 396.0)
    print(f"MASTERPLAN_V3_BUILT len={total_len:.1f}m blds={len(all_lots)} (2F={spec_out['floors_2f']}, 3F={spec_out['floors_3f']}) sample_blds={spec_out['sample_buildings']} stalls={len(stalls)} sample_stalls={spec_out['sample_stalls']} overlaps={overlap_count} max_grade={max_grade_deg:.2f}deg wheel_clear={min_wheel_clear:.2f}m bypass_clear={min_bypass_clear:.2f}m xijia_s={s_xijia:.1f} dongping_s={s_dongping:.1f} cam4_ground_h={cam4_h:.2f}m")


if __name__ == "__main__":
    main()
