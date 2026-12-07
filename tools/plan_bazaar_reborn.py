#!/usr/bin/env python3
"""
Plan & geometry solver for Cangming Coastal Bazaar V6 — 《潮埠入夜》 Final Design Edition.

Grounded on:
  - D:/xiaojuWorld/renewal/design/沧溟古坊市空间与玩法设计_出图任务书.md
  - D:/xiaojuWorld/renewal/design/沧溟古坊市_潮埠入夜_美术定调.png
  - Survey input: D:/xiaojuWorld/renewal/work/bazaar_v5_survey/cs_bay_survey.json
  - Real measured character baseline (2026-12-03):
      standing_height = 1.83m, shoulder_width = 0.90m, collision_diameter = 0.66m,
      SpringArm3D length = 6.0m, pivot_y = 1.45m, FOV = 65.0 deg.

Key V6 spatial reorganization within the verified 40,320 m2 safe envelope:
  1) Open Harbor Basin carved inside Band 3 sea-half: X in [-38, +58], Z in [358, 392]
     plus open Southwest Harbor Mouth X in [-38, +4], Z in [392, 411.37] for boats.
  2) Wangchao Tavern & Opera Hall (望潮酒楼): 30.0 x 24.0 m = 720 m2 at (-8.0, 1.75, 338.0),
     main 3-bay street gate facing North (-Z, Z=326), open waterfront hall & 2F viewing gallery
     facing South (+Z, Z=350) across the harbor basin. Main ridge height 15.2 m (highest permanent building).
  3) West Landing Wharf (登岸码头): X in [-52, -38], Z in [352, 378] with wet stone steps & moored boat.
     View 1 looks NE across low awnings (<=3.0m) directly at Wangchao Tavern ridge & 2F gallery.
     Lookback A from Tavern 2F gallery looks SW straight back down to the Landing Wharf!
  4) Goods Street (沿街货市, 68m long, 5.5~6m clear walk along X=-15.5, Z in [252, 320]) +
     Yunjin Cloth Shop (云锦布庄 8x14m + 6x8m drying yard) +
     Open-Air Baixi Square (露天百戏场 18x16m, 7m performance ring, >=2m bypass, 3m gap @ 30 deg).
  5) Liuguang Lantern Workshop (流光灯坊 10x14m + 8x10m drying yard) ->
     Narrowed Lantern Alley (灯坊巷, last 8m = 4.0m clear width) ->
     Thousand-Sail Lantern Corridor (千帆灯廊 24x8m, X in [20, 44], Z in [350, 358]:
     4 timber portal frames @ 0/8/16/24m, 8 footings, 6 curved silk sails in 3 pairs,
     6.0m clear walk >= 5.0m, 4.89m worst-case dynamic clear height >= 4.8m) ->
     Lantern-Release Pier (放灯埠 12x8m, X in [44, 56], Z in [350, 358]).
  6) 100% Walkable Opposite-Shore Viewing Route:
     Lantern Pier -> East Causeway (X in [58, 64], Z in [350, 400]) ->
     South Opposite-Shore Viewing Quay (X in [4, 64], Z in [392, 400]),
     distance to Main Sail = 41~45m (within 30~45m spec), cleanly showing Tavern (left) +
     dark blue water separation band (center, X in [7, 20]) + 3 sail pairs (right) +
     Lookback B to the exact Tavern 2F window!
"""

import json
import math
import os
from PIL import Image, ImageDraw, ImageFont

SURVEY_JSON = r"D:\xiaojuWorld\renewal\work\bazaar_v5_survey\cs_bay_survey.json"
OUT_JSON = r"D:\xiaojuWorld\renewal\project\data\renewal\bazaar_v4_layout.json"
OUT_V5_MASTERPLAN = r"D:\xiaojuWorld\renewal\evidence\shots\v5_bazaar\00_bazaar_v5_masterplan.png"

SEA_Y = -2.4
Z_SHORE = 304.0
DECK_Y_UPPER = 2.75
DECK_Y_LOWER = 1.75
RAMP_Z0 = 224.0
RAMP_Z1 = 232.0

WEST_ST_X = -15.5
EAST_ST_X = 42.5


def make_height_sampler(survey: dict):
    xs = survey["xs"]
    zs = survey["zs"]
    gh = survey["grid_height_at"]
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


def deck_y_at_xz(x: float, z: float) -> float:
    if z <= RAMP_Z0:
        return DECK_Y_UPPER
    if z >= RAMP_Z1:
        return DECK_Y_LOWER
    t = (z - RAMP_Z0) / (RAMP_Z1 - RAMP_Z0)
    return DECK_Y_UPPER + (DECK_Y_LOWER - DECK_Y_UPPER) * t


def eval_rect_land_sea(h_at, x0: float, x1: float, z0: float, z1: float, step: float = 0.5):
    nx = max(1, int(round((x1 - x0) / step)))
    nz = max(1, int(round((z1 - z0) / step)))
    dx = (x1 - x0) / nx
    dz = (z1 - z0) / nz
    cell = dx * dz
    land = sea = 0.0
    for iz in range(nz):
        zm = z0 + (iz + 0.5) * dz
        for ix in range(nx):
            xm = x0 + (ix + 0.5) * dx
            if h_at(xm, zm) >= SEA_Y:
                land += cell
            else:
                sea += cell
    return land, sea


def obb_corners(b: dict, pad: float = 0.0):
    hw = b["width"] * 0.5 + pad
    hd = b["depth"] * 0.5 + pad
    cy, sy = math.cos(b["yaw"]), math.sin(b["yaw"])
    return [
        (b["x"] + lx * cy + lz * sy, b["z"] - lx * sy + lz * cy)
        for lx, lz in ((-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd))
    ]


def polys_overlap(a, b) -> bool:
    for poly in (a, b):
        for i in range(len(poly)):
            p0 = poly[i]
            p1 = poly[(i + 1) % len(poly)]
            nx, nz = -(p1[1] - p0[1]), p1[0] - p0[0]
            pa = [p[0] * nx + p[1] * nz for p in a]
            pb = [p[0] * nx + p[1] * nz for p in b]
            if max(pa) <= min(pb) + 1e-4 or max(pb) <= min(pa) + 1e-4:
                return False
    return True


def dist_point_to_bands(px: float, pz: float, bands: list) -> float:
    best = 1e9
    for b in bands:
        dx = max(b["x0"] - px, 0.0, px - b["x1"])
        dz = max(b["z0"] - pz, 0.0, pz - b["z1"])
        best = min(best, math.hypot(dx, dz))
    return best


def polyline_length(pts) -> float:
    tot = 0.0
    for i in range(len(pts) - 1):
        tot += math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][2] - pts[i][2])
    return round(tot, 2)


def main():
    with open(SURVEY_JSON, "r", encoding="utf-8") as f:
        survey = json.load(f)
    h_at = make_height_sampler(survey)

    # Maintain exact V5 outer registered safe envelope (40,320.08 m2: 60% land / 40% sea)
    # so zero encroachment occurs on any boardwalk, dock, boat, or neighbor building!
    x0_b1, x1_b1 = -42.0, 128.0
    x0_b2, x1_b2 = -48.0, 80.0
    x0_b3, x1_b3 = -74.0, 80.0

    l2, s2 = eval_rect_land_sea(h_at, x0_b2, x1_b2, 286.0, 328.0)
    z_min = 286.0 - (24192.0 - l2) / (x1_b1 - x0_b1)
    z_max = 328.0 + (16128.0 - s2) / (x1_b3 - x0_b3)
    for _ in range(5):
        l1, s1 = eval_rect_land_sea(h_at, x0_b1, x1_b1, z_min, 286.0)
        l3, s3 = eval_rect_land_sea(h_at, x0_b3, x1_b3, 328.0, z_max)
        z_min -= (24192.0 - (l1 + l2 + l3)) / (x1_b1 - x0_b1)
        z_max += (16128.0 - (s1 + s2 + s3)) / (x1_b3 - x0_b3)
    z_min = round(z_min, 2)
    z_max = round(z_max, 2)

    bands = [
        {"id": "Band1_Mainland", "x0": x0_b1, "x1": x1_b1, "z0": z_min, "z1": 286.0},
        {"id": "Band2_ShoreNeck", "x0": x0_b2, "x1": x1_b2, "z0": 286.0, "z1": 328.0},
        {"id": "Band3_SeaWharf", "x0": x0_b3, "x1": x1_b3, "z0": 328.0, "z1": z_max},
    ]

    tot_area = tot_land = tot_sea = 0.0
    band_stats = []
    for bd in bands:
        bl, bs = eval_rect_land_sea(h_at, bd["x0"], bd["x1"], bd["z0"], bd["z1"], step=0.25)
        ba = (bd["x1"] - bd["x0"]) * (bd["z1"] - bd["z0"])
        tot_area += ba
        tot_land += bl
        tot_sea += bs
        band_stats.append({
            "id": bd["id"],
            "x0": bd["x0"], "x1": bd["x1"], "z0": bd["z0"], "z1": bd["z1"],
            "area_m2": round(ba, 2), "land_m2": round(bl, 2), "sea_m2": round(bs, 2),
        })

    # Verify clearances to all external world infrastructure
    bc = survey.get("bay_constraints", {})
    clearances = {}
    for r in bc.get("sea_walk", {}).get("routes", []):
        rid = r.get("id")
        if rid in ("sunshine_forest", "west_arc", "island_link106"):
            pts = r.get("points", [])
            clearances[f"boardwalk_{rid}"] = round(min(dist_point_to_bands(p[0], p[2], bands) for p in pts), 2)
    for label, ox, oz in [
        ("dock_sunshine_pier", 90.0, 316.5),
        ("dock_sunshine_water", 90.0, 324.5),
        ("boat_COAST_3", -60.0, 319.5),
        ("building_B11_SE", -53.5, 158.5),
        ("building_H11_E", -58.0, 212.0),
        ("building_H05_W", 138.0, 212.0),
        ("dock_island_forest", -60.0, 442.0),
        ("dock_island_coral", 196.0, 398.0),
    ]:
        clearances[label] = round(dist_point_to_bands(ox, oz, bands), 2)

    assert clearances["boardwalk_sunshine_forest"] >= 6.0, clearances
    assert clearances["boardwalk_west_arc"] >= 7.0, clearances
    assert clearances["dock_sunshine_pier"] >= 9.5, clearances
    assert clearances["boat_COAST_3"] >= 7.5, clearances

    # =========================================================================
    # SEA-HALF DECK POLYGONS & OPEN HARBOR WATER BASIN (V6 《潮埠入夜》)
    # =========================================================================
    # Instead of a monolithic sea slab, Band 3 is sculpted into an authentic U/C-shaped harbor!
    # Every sea deck rectangle is strictly walkable on pilings; everything else in Z > 304 is OPEN SEA!
    sea_deck_rects = [
        # 1) North Harbor Quay (supports Tavern 30x24m, Lantern Workshop + Drying Yard + Alley, Fish Market)
        {"id": "DECK_SHORE_NECK", "x0": -48.0, "x1": 66.0, "z0": 304.0, "z1": 328.0, "kind": "timber_quay"},
        # 2) Tavern Quay Platform & South Waterfront Promenade (Z=328..355, X=-42..+8)
        {"id": "DECK_TAVERN_QUAY", "x0": -42.0, "x1": 8.0, "z0": 328.0, "z1": 355.0, "kind": "stone_quay"},
        # 3) Dark-Water Separation Connector (recessed back to Z=350.5 behind the water notch X in [8, 17.5])
        {"id": "DECK_ALLEY_BACK", "x0": 8.0, "x1": 18.0, "z0": 328.0, "z1": 350.5, "kind": "stone_quay"},
        # 4) Lantern-Sail Corridor & Release Pier Quay (X=17.5..64, Z=328..358 — covers Alley Exit @ X=18.5!)
        {"id": "DECK_SAIL_PIER", "x0": 17.5, "x1": 64.0, "z0": 328.0, "z1": 358.0, "kind": "stone_quay"},
        # 5) West Landing Wharf (登岸码头: X=-54..-38, Z=328..380) — protrudes into West side of Harbor Basin!
        {"id": "DECK_WEST_WHARF", "x0": -54.0, "x1": -38.0, "z0": 328.0, "z1": 380.0, "kind": "stone_quay"},
        # 6) East Waterside Promenade Causeway (东岸观灯步道: X=58..64, Z=358..392)
        {"id": "DECK_EAST_CAUSEWAY", "x0": 58.0, "x1": 64.0, "z0": 358.0, "z1": 392.0, "kind": "timber_quay"},
        # 7) South Opposite-Shore Viewing Quay (对岸步行观景点: X=4..64, Z=392..400)
        #    Leaves X in [-38, +4], Z in [392, 411.37] WIDE OPEN as the 42m Harbor Mouth for boats!
        {"id": "DECK_SOUTH_VIEW_QUAY", "x0": 4.0, "x1": 64.0, "z0": 392.0, "z1": 400.0, "kind": "stone_quay"},
    ]

    harbor_basin = {
        "x0": -38.0, "x1": 58.0, "z0": 358.0, "z1": 392.0,
        "water_notch": {"x0": 8.0, "x1": 19.0, "z0": 350.5, "z1": 358.0},
        "harbor_mouth": {"x0": -38.0, "x1": 4.0, "z0": 392.0, "z1": z_max},
        "tavern_reflection_zone": {"x0": -24.0, "x1": 7.0, "z0": 355.5, "z1": 388.0},
        "sail_reflection_zone": {"x0": 20.0, "x1": 46.0, "z0": 358.5, "z1": 390.5},
    }

    # Calculate built sea deck area vs vacated open harbor water inside Band 2/3 sea portion
    sea_deck_area = sum((r["x1"] - r["x0"]) * (r["z1"] - r["z0"]) for r in sea_deck_rects)
    vacated_harbor_water_m2 = round(max(0.0, tot_sea - sea_deck_area), 2)

    # =========================================================================
    # CROSS-ALLEYS & BLOCKS (Mainland preserved cleanly, Coastal/Sea completely redesigned!)
    # =========================================================================
    cross_alleys = [
        {"id": "CA_1", "name": "横巷一 · 北坊作坊巷", "z0": 198.0, "z1": 204.0, "x0": x0_b1, "x1": x1_b1, "is_sea": False},
        {"id": "CA_2", "name": "横巷二 · 叠台缓坡巷", "z0": 224.0, "z1": 232.0, "x0": x0_b1, "x1": x1_b1, "is_sea": False},
        {"id": "CA_3", "name": "横巷三 · 滨海通衢巷", "z0": 272.0, "z1": 280.0, "x0": x0_b1, "x1": x1_b1, "is_sea": False},
        {"id": "CA_4", "name": "横巷四 · 酒楼门前广场", "z0": 316.0, "z1": 326.0, "x0": -48.0, "x1": 64.0, "is_sea": True},
        {"id": "CA_5", "name": "滨水前岸步道 · 观潮长堤", "z0": 350.0, "z1": 358.0, "x0": -38.0, "x1": 64.0, "is_sea": True},
    ]

    blocks = [
        {"id": 1, "name": "北陆上坊段", "z0": 162.0, "z1": 197.5, "is_sea": False},
        {"id": 2, "name": "北陆作坊段", "z0": 204.5, "z1": 223.5, "is_sea": False},
        {"id": 3, "name": "中陆货市北段", "z0": 232.5, "z1": 271.5, "is_sea": False},
        {"id": 4, "name": "沿街货市·布庄·百戏段", "z0": 280.5, "z1": 315.5, "is_sea": False},
        {"id": 5, "name": "望潮酒楼·流光灯坊·千帆灯廊", "z0": 326.0, "z1": 358.0, "is_sea": True},
        {"id": 6, "name": "内港海湾·对岸观灯埠", "z0": 358.0, "z1": 400.0, "is_sea": True},
    ]

    # =========================================================================
    # BUILDINGS (Core 4 Zones + Retained Mainland Street Context, 0 overlaps)
    # =========================================================================
    buildings = []
    bid = 0

    def add_bldg(row_idx, block_id, street, title, bays, x, z, width, depth, yaw, floors, style, role,
                 rear_dock=False, zone_tag="mainland", custom=None):
        nonlocal bid
        is_sea = z > Z_SHORE
        sf_h = h_at(x, z)
        entry = {
            "id": f"BZ_{bid:03d}",
            "row": row_idx,
            "block": block_id,
            "street": street,
            "title": title,
            "bays": bays,
            "x": round(x, 2),
            "y": round(deck_y_at_xz(x, z), 3),
            "z": round(z, 2),
            "width": round(width, 2),
            "depth": round(depth, 2),
            "yaw": round(yaw, 5),
            "floors": floors,
            "style": style,
            "role": role,
            "is_sea": is_sea,
            "seafloor_y": round(sf_h, 2),
            "has_rear_dock": bool(rear_dock),
            "is_vermilion": style in ("tavern", "lantern") or role in ("silk_shop_2f", "tea_house_2f", "workshop_keepsake_1f", "wangchao_tavern_v6"),
            "zone": zone_tag,
        }
        if custom:
            entry.update(custom)
        buildings.append(entry)
        bid += 1
        return entry

    # --- HERO 1: 望潮酒楼 (Wangchao Tavern + Opera Hall, 30.0 x 24.0 m = 720 m2) ---
    # Center (-8.0, 1.75, 338.0), X in [-23, +7], Z in [326, 350].
    # yaw = PI -> local +Z points World -Z (North main 3-bay street entrance @ Z=326.0),
    # local -Z points World +Z (South open harbor hall & 2F viewing gallery @ Z=350.0)!
    # local +X points World -X (West wing, kitchen side door facing West rear alley @ X=-23.0)!
    add_bldg(
        0, 5, "harbor", "望潮酒楼", 5, -8.0, 338.0, 30.0, 24.0, math.pi, 3, "tavern", "wangchao_tavern_v6",
        rear_dock=False, zone_tag="tavern",
        custom={
            "ridge_h": 15.2, "wing_eave_h": 6.8, "f1_h": 4.8, "f2_h": 3.8, "f3_h": 3.2,
            "door_clear_w": 3.2, "door_clear_h": 3.4,
            "stage_w": 8.0, "stage_d": 5.0, "stage_h": 0.8,
            "stair_w": 2.0, "corridor_2f_w": 2.4,
            "triptych_cam_dist": 12.0,
        },
    )

    # --- HERO 2: 云锦布庄 (Yunjin Cloth Shop, 8.0 x 14.0 m + 6.0 x 8.0 m Drying Courtyard) ---
    # Fronts onto Goods Street (West Street X=-21.5), facing East (+X, yaw=+PI/2):
    # Building center X=-28.5, Z=288.0 -> X in [-35.5, -21.5] (depth 14m), Z in [284.0, 292.0] (width 8m)!
    # Drying Courtyard immediately South: X in [-34.0, -24.0], Z in [292.5, 300.5] (10m x 8m, net 6x8m clear)!
    #Wait: check rear logistics alley at X in [-42, -37] (5m wide -> >= 3.0m clear)!
    add_bldg(
        1, 4, "west", "云锦布庄", 3, -28.5, 288.0, 8.0, 14.0, math.pi * 0.5, 2, "cloth", "cloth_shop_v6",
        rear_dock=False, zone_tag="goods_street",
        custom={
            "yard_rect": [-35.0, -27.0, 292.5, 298.5],  # 8.0m x 6.0m drying yard
            "triptych_cam_dist": 12.0,
        },
    )

    # --- HERO 3: 流光灯坊 (Liuguang Lantern Workshop, 10.0 x 14.0 m + 8.0 x 10.0 m Drying Courtyard) ---
    # Fronts onto Cross-Plaza / East Street South (Z=316.0), facing North (-Z, yaw=PI) so 12m triptych camera
    # sits cleanly at Z=304.0 with full unobstructed view!
    # Building center X=22.0, Z=323.0 -> X in [17.0, 27.0] (width 10m), Z in [316.0, 330.0] (depth 14m)!
    # Drying Courtyard (晒灯院 8x10m) immediately South: X in [18.0, 26.0], Z in [330.0, 340.0]!
    # Lantern Alley (灯坊巷) exits Drying Yard South-West -> narrows to exact 4.0m clear width
    # along Z in [340.0, 348.0] (X in [14.0, 18.0]) -> turns East into Thousand-Sail Corridor at (20.0, 354.0)!
    add_bldg(
        0, 5, "lantern_zone", "流光灯坊", 3, 22.0, 323.0, 10.0, 14.0, math.pi, 2, "lantern", "lantern_workshop_v6",
        rear_dock=False, zone_tag="lantern_zone",
        custom={
            "yard_rect": [18.0, 26.0, 330.0, 340.0],  # 8.0m x 10.0m drying courtyard
            "triptych_cam_dist": 12.0,
        },
    )

    # --- COASTAL GOODS STREET SUPPORT SHOPS (Block 4: Z in [280.5, 315.5], low 1~2F keeping Tavern skyline clean!) ---
    # West side of Goods Street (X=-21.5 facade, facing East +X, yaw=+PI/2):
    #   Cloth Shop occupies Z=284..292 + Yard Z=292.5..298.5.
    #   Fish Market (鱼行, deep shed, rear door to West Logistics Alley X=-36!) occupies Z=302..314!
    add_bldg(1, 4, "west", "潮埠鲜鱼行", 3, -27.5, 308.0, 11.0, 11.0, math.pi * 0.5, 1, "fish_market", "fish_market_v6",
             rear_dock=True, zone_tag="goods_street")
    # Small low waterfront bait/basket shed near West Landing Wharf (height <= 3.0m for View 1 foreground!)
    add_bldg(1, 5, "west_wharf", "潮埠渔货棚", 2, -32.5, 349.5, 7.2, 4.6, 0.0, 1, "low_shed", "wharf_low_shed_v6",
             rear_dock=False, zone_tag="goods_street")

    # East side of East Street in Block 4 (Z=284..314, flanking East of Lantern Workshop / Baixi Square):
    # Note: Keep X in [-25, +12], Z in [284, 326] OPEN or low (Baixi Square occupies X in [-6, +12], Z in [286, 302])
    # so Tavern's 15.2m main ridge has clean sky behind it AND Goods Street sees Baixi juggling balls over low eaves!
    add_bldg(4, 4, "east", "松风临街茶楼", 3, 54.0, 294.0, 10.5, 9.5, -math.pi * 0.5, 2, "tea", "tea_house_2f",
             zone_tag="mainland")
    add_bldg(4, 4, "east", "海味干货栈", 2, 54.0, 308.0, 9.6, 9.2, -math.pi * 0.5, 2, "ordinary", "shop",
             zone_tag="mainland")
    add_bldg(3, 4, "east", "东岸渔茶肆", 2, 33.0, 294.0, 9.0, 8.6, math.pi * 0.5, 2, "eatery", "eatery_morning",
             zone_tag="mainland")

    # --- RETAINED MAINLAND BAZAAR (Blocks 1..3, Z in [162, 271.5]) ---
    # Preserves Northern Goods Street continuation, 8-Keepsake Workshop Hall, Touhu Courtyard & East Craft Wing!
    row_cfg = {
        1: {"street": "west", "facade_x": -22.5, "back_dir": -1.0, "yaw": math.pi * 0.5,  "rear_alley": True},
        2: {"street": "west", "facade_x": -8.5,  "back_dir": 1.0,  "yaw": -math.pi * 0.5, "rear_alley": False},
        3: {"street": "east", "facade_x": 35.5,  "back_dir": -1.0, "yaw": math.pi * 0.5,  "rear_alley": False},
        4: {"street": "east", "facade_x": 49.5,  "back_dir": 1.0,  "yaw": -math.pi * 0.5, "rear_alley": True},
    }

    mainland_lots = {
        # Block 1 (Z=162..197.5)
        (1, 1): [("望海首肆", 2, 9.2, 2, "ordinary", "shop"), ("南山竹编社", 2, 9.0, 2, "craft", "craft_bamboo"), ("青岚香粉铺", 1, 8.2, 2, "ordinary", "shop"), ("古韵油纸伞", 2, 9.0, 2, "craft", "craft_umbrella"), ("汇海行栈", 2, 9.2, 2, "ordinary", "shop")],
        (2, 1): [("墨香书斋", 2, 9.0, 2, "ordinary", "shop"), ("百草参药堂", 2, 8.8, 2, "ordinary", "shop"), ("东海纸鸢屋", 1, 8.2, 2, "craft", "craft_kite"), ("玉润青瓷阁", 2, 9.2, 2, "ordinary", "shop"), ("丹青裱画斋", 2, 9.0, 2, "craft", "shop")],
        (3, 1): [("早市拉面馆", 2, 9.2, 2, "eatery", "eatery_morning"), ("老陈大蒸笼", 2, 9.0, 2, "eatery", "eatery_morning"), ("渔家鲜粥庄", 2, 9.2, 2, "eatery", "eatery_morning"), ("双喜酥饼铺", 1, 8.2, 2, "eatery", "eatery_morning"), ("碧海清茶舍", 2, 9.4, 2, "tea", "tea_house_static")],
        (4, 1): [("林记炊饼店", 2, 9.0, 2, "eatery", "eatery_morning"), ("四海海味干货", 2, 9.0, 2, "ordinary", "shop"), ("春和元宵店", 2, 9.0, 2, "eatery", "eatery_morning"), ("福满糖画屋", 1, 8.2, 2, "eatery", "eatery_morning"), ("醉月小酌居", 2, 9.6, 2, "tavern", "tavern_static")],
        # Block 2 (Z=204.5..223.5)
        (1, 2): [("巧竹花笼阁", 2, 9.0, 2, "craft", "craft_bamboo"), ("金箔剪纸社", 1, 8.2, 2, "craft", "shop"), ("流苏织带坊", 2, 8.8, 2, "cloth", "cloth_static")],
        (2, 2): [("云纹染织局", 2, 9.0, 2, "cloth", "cloth_static"), ("白玉珠翠堂", 1, 8.2, 2, "ordinary", "shop"), ("百工藏珍坊东门", 2, 9.0, 2, "craft", "shop")],
        (3, 2): [("八宝甜汤铺", 2, 9.0, 2, "eatery", "eatery_morning"), ("蟹黄汤包馆", 2, 9.2, 2, "eatery", "eatery_morning"), ("松子糖果居", 1, 8.2, 2, "eatery", "eatery_morning")],
        (4, 2): [("山海蜜饯铺", 2, 8.8, 2, "eatery", "eatery_morning"), ("桂花酿酒坊", 1, 8.4, 2, "ordinary", "shop"), ("清风雅茶轩", 2, 9.4, 2, "tea", "tea_house_static")],
        # Block 3 (Z=232.5..271.5 — Goods Street North half)
        (1, 3): [("潮声乐器行", 2, 9.0, 2, "craft", "shop"), ("星彩鱼灯作", 2, 9.2, 2, "lantern", "lantern_static"), ("海门杂货号", 2, 9.0, 2, "ordinary", "shop"), ("百绣香囊居", 2, 8.8, 2, "craft", "shop")],
        (2, 3): [("玲珑锦绣坊", 2, 9.0, 2, "cloth", "cloth_static"), ("胭脂水粉斋", 2, 8.6, 2, "ordinary", "shop"), ("青墨文房阁", 2, 9.0, 2, "ordinary", "shop"), ("古镇茶饼铺", 2, 9.0, 2, "tea", "tea_house_static")],
        (3, 3): [("听泉热食居", 2, 9.2, 2, "eatery", "eatery_morning"), ("海味砂锅坊", 2, 9.4, 2, "eatery", "eatery_morning"), ("三鲜馄饨铺", 2, 9.0, 2, "eatery", "eatery_morning"), ("上元灯茶居", 2, 9.2, 2, "tea", "tea_house_static")],
        (4, 3): [("海港卤味楼", 2, 9.2, 2, "tavern", "tavern_static"), ("酥糖茶食铺", 2, 8.8, 2, "eatery", "eatery_morning"), ("海鲜炭烤居", 2, 9.0, 2, "eatery", "eatery_morning"), ("迎海百货栈", 2, 9.2, 2, "ordinary", "shop")],
    }

    for row_idx in (1, 2, 3, 4):
        rc = row_cfg[row_idx]
        for blk in blocks[:3]:
            items = mainland_lots[(row_idx, blk["id"])]
            z_start, z_end = blk["z0"], blk["z1"]
            avail_z = z_end - z_start
            raw_weights = [1.0 if it[1] == 1 else (1.45 if it[1] == 2 else 1.95) for it in items]
            gap = 0.55
            usable = avail_z - gap * (len(items) - 1)
            w_sum = sum(raw_weights)
            z_cur = z_start
            for k, (title, bays, depth, floors, style, role) in enumerate(items):
                width = usable * raw_weights[k] / w_sum
                zc = z_cur + width * 0.5
                z_cur += width + gap
                cx = rc["facade_x"] + rc["back_dir"] * depth * 0.5
                ztag = "goods_street" if (blk["id"] == 3 and row_idx in (1, 2)) else "mainland"
                add_bldg(row_idx, blk["id"], rc["street"], title, bays, cx, zc, width, depth, rc["yaw"], floors, style, role, False, ztag)

    # Center Spine Retained Craft & Touhu Halls (North Mainland)
    add_bldg(0, 1, "center", "百工藏珍大作坊", 3, 13.5, 180.0, 14.2, 11.2, 0.0, 2, "craft", "workshop_keepsake_1f", zone_tag="mainland")
    add_bldg(0, 2, "center", "青蓝印染作坊", 2, 13.5, 213.5, 12.6, 10.4, math.pi, 2, "cloth", "cloth_static", zone_tag="mainland")
    add_bldg(0, 3, "center", "礼乐投壶雅堂", 2, 13.5, 244.0, 11.8, 9.6, 0.0, 2, "tea", "tea_house_static", zone_tag="mainland")

    # East Mainland Craft Wing (Z in [162, 268], X in [78, 124])
    east_wing_specs = [
        (5, 1, 82.0, math.pi * 0.5, 178.0, [("瓷窑拉坯坊", 8.6, 8.6, 2, "craft", "craft_bamboo"), ("海盐晒制仓", 8.2, 8.6, 2, "ordinary", "shop")]),
        (6, 1, 106.0, -math.pi * 0.5, 178.0, [("松烟制墨坊", 8.6, 8.6, 2, "craft", "shop"), ("竹骨扎灯作", 8.2, 8.6, 2, "lantern", "lantern_static")]),
        (5, 2, 82.0, math.pi * 0.5, 214.0, [("茶焙炒青院", 8.4, 8.6, 2, "tea", "tea_house_static"), ("古法榨油坊", 8.0, 8.6, 2, "ordinary", "shop")]),
        (6, 2, 106.0, -math.pi * 0.5, 214.0, [("织造桑蚕院", 8.4, 8.6, 2, "cloth", "cloth_static"), ("木作鲁班社", 8.0, 8.6, 2, "craft", "harbor_workshop")]),
        (5, 3, 82.0, math.pi * 0.5, 250.0, [("东坊糕团作", 8.6, 8.6, 2, "eatery", "eatery_morning"), ("海船木料行", 8.6, 8.6, 2, "craft", "harbor_workshop")]),
        (6, 3, 106.0, -math.pi * 0.5, 250.0, [("东门客栈楼", 9.0, 9.0, 2, "tavern", "tavern_static"), ("百味酱园坊", 8.4, 8.6, 2, "eatery", "eatery_morning")]),
    ]
    for r_i, b_i, bx, byaw, z_mid, pairs in east_wing_specs:
        off = -5.4
        for title, bw, bd, fl, st_s, rl in pairs:
            add_bldg(r_i, b_i, "east_wing", title, 2, bx, z_mid + off, bw, bd, byaw, fl, st_s, rl, False, "mainland")
            off += 10.8

    # Strict OBB overlap check across ALL buildings!
    obbs = [(b["id"], b["title"], obb_corners(b, -0.05)) for b in buildings]
    overlaps = []
    for i in range(len(obbs)):
        for j in range(i + 1, len(obbs)):
            if polys_overlap(obbs[i][2], obbs[j][2]):
                overlaps.append((obbs[i][0], obbs[i][1], obbs[j][0], obbs[j][1]))
    assert not overlaps, f"BUILDING OVERLAPS DETECTED: {overlaps}"

    # =========================================================================
    # FOUR CORE ZONE SPECIAL SPECS (Baixi Square, Lantern Alley, Thousand-Sail Corridor, Piers)
    # =========================================================================
    baixi_square = {
        "name": "露天百戏场",
        "x0": -6.0, "x1": 12.0, "z0": 286.0, "z1": 302.0,  # 18.0m x 16.0m = 288 m2
        "center": [3.0, DECK_Y_LOWER, 294.0],
        "ring_diameter": 7.0,
        "bypass_min_width": 2.2,
        "entry_gap_width": 3.0,
        "entry_gap_angle_deg": -150.0,  # West-Southwest entrance, offset ~30 deg from performer front (-X)
        "performer_pos": [3.6, DECK_Y_LOWER, 294.0],
        "performer_yaw": -math.pi * 0.5,  # Facing West (-X) toward street & crowd
        "pole_pos": [9.4, DECK_Y_LOWER, 294.0],
        "backdrop_pos": [10.4, DECK_Y_LOWER, 294.0],
        "cart_pos": [8.4, DECK_Y_LOWER, 289.2],
        "benches": [
            {"pos": [-1.4, DECK_Y_LOWER, 298.8], "yaw": 0.25},
            {"pos": [6.2, DECK_Y_LOWER, 299.0], "yaw": -0.30},
        ],
        "spectator_count": 10,
        "ball_peak_y": DECK_Y_LOWER + 4.85,  # Clears 2.8m street eaves cleanly for Goods Street sightline!
    }

    # Lantern Alley (灯坊巷): last 8m narrows strictly to 4.0m clear width before Thousand-Sail Corridor!
    lantern_alley = {
        "name": "灯坊巷",
        "throat_x0": 14.0, "throat_x1": 18.0,   # exact 4.0m clear width
        "throat_z0": 340.0, "throat_z1": 348.0,  # 8.0m narrowed throat
        "exit_turn_pos": [17.8, DECK_Y_LOWER, 353.8],
        "clear_width_m": 4.0,
        "narrow_length_m": 8.0,
    }

    # Thousand-Sail Lantern Corridor (千帆灯廊): 24.0m x 8.0m, X in [20, 44], Z in [350, 358]
    # 4 portal frames at X = 20, 28, 36, 44 (8 timber column footings @ Z=350.6 & Z=357.4 -> 6.0m net clear width >= 5.0m!)
    # 6 curved silk sails in 3 pairs; worst-case dynamic clear height = 5.35 - 0.18(sway) - 0.28(tassel) = 4.89m >= 4.80m!
    sail_corridor = {
        "name": "千帆灯廊",
        "x0": 20.0, "x1": 44.0, "z0": 350.0, "z1": 358.0,
        "length_m": 24.0, "width_m": 8.0,
        "clear_walk_width_m": 6.0,
        "min_static_bottom_m": 5.35,
        "max_sway_drop_m": 0.18,
        "tassel_len_m": 0.28,
        "min_dynamic_clear_h_m": 4.89,
        "portal_xs": [20.0, 28.0, 36.0, 44.0],
        "mast_z_north": 350.6,
        "mast_z_south": 357.4,
        "sails": [
            # Pair 1: 0~7m 起帆 (two narrow sails W=2.2, H=2.6, top~8.05m, staggered 1.5m)
            {"id": "SAIL_1A", "group": 1, "role": "start_front", "x": 22.8, "z": 355.4, "width": 2.2, "height": 2.6, "bottom_y": 5.45, "yaw_deg": 22.0, "has_sun": False},
            {"id": "SAIL_1B", "group": 1, "role": "start_back",  "x": 24.5, "z": 352.4, "width": 2.1, "height": 2.6, "bottom_y": 5.55, "yaw_deg": 16.0, "has_sun": False},
            # Pair 2: 7~16m 满帆 (Hero Main Sail W=4.6, H=5.6, top=10.95m w/ Vermilion Sea-Sun + Shoreward Secondary Sail)
            {"id": "SAIL_2A", "group": 2, "role": "main_hero",   "x": 32.2, "z": 355.3, "width": 4.6, "height": 5.6, "bottom_y": 5.35, "yaw_deg": 10.0, "has_sun": True},
            {"id": "SAIL_2B", "group": 2, "role": "sub_shore",   "x": 29.6, "z": 352.0, "width": 3.0, "height": 3.9, "bottom_y": 5.45, "yaw_deg": 18.0, "has_sun": False},
            # Pair 3: 16~24m 归帆 (two lower wide sails W=3.4, H=2.7, top~8.15m, angled toward Lantern-Release Pier)
            {"id": "SAIL_3A", "group": 3, "role": "return_front","x": 39.2, "z": 355.5, "width": 3.4, "height": 2.7, "bottom_y": 5.45, "yaw_deg": -14.0, "has_sun": False},
            {"id": "SAIL_3B", "group": 3, "role": "return_back", "x": 41.4, "z": 352.6, "width": 3.2, "height": 2.7, "bottom_y": 5.55, "yaw_deg": -22.0, "has_sun": False},
        ],
    }

    lantern_pier = {
        "name": "放灯埠",
        "x0": 44.0, "x1": 56.0, "z0": 350.0, "z1": 358.0,  # 12.0m x 8.0m
        "interact_pos": [50.0, DECK_Y_LOWER, 355.8],
        "water_steps_z0": 358.0, "water_steps_z1": 361.2,
        "spectator_positions": [
            [46.5, DECK_Y_LOWER, 356.2],
            [51.5, DECK_Y_LOWER, 356.4],
            [54.5, DECK_Y_LOWER, 355.8],
        ],
        "launch_positions": [
            [46.5, DECK_Y_LOWER + 1.6, 358.4],
            [51.2, DECK_Y_LOWER + 1.6, 358.6],
            [55.0, DECK_Y_LOWER + 1.6, 358.2],
        ],
        "public_show_interval_sec": 180.0,
    }

    west_landing_wharf = {
        "name": "登岸码头",
        "x0": -54.0, "x1": -38.0, "z0": 352.0, "z1": 378.0,
        "steps_x0": -38.0, "steps_x1": -34.2, "steps_z0": 363.0, "steps_z1": 372.0,
        "view1_stand": [-44.5, DECK_Y_LOWER, 370.5],
        "moored_boat": [-29.0, SEA_Y, 368.0],
    }

    opposite_shore_view = {
        "name": "对岸步行观景点",
        "x0": 4.0, "x1": 64.0, "z0": 392.0, "z1": 400.0,
        "view5_stand": [16.5, DECK_Y_LOWER, 396.2],
        "main_sail_center": [32.0, DECK_Y_LOWER + 8.1, 355.2],
        "dist_to_main_sail_m": round(math.hypot(32.0 - 16.5, 355.2 - 396.2), 2),
        "dist_to_tavern_m": round(math.hypot(-8.0 - 16.5, 350.0 - 396.2), 2),
    }

    # =========================================================================
    # THREE COLOR-CODED ROUTES (Exact waypoints + lengths + narrowest clear width)
    # =========================================================================
    route_logistics_pts = [
        [-46.0, DECK_Y_LOWER, 342.0],  # Unloading wharf
        [-38.5, DECK_Y_LOWER, 342.0],  # Turn into West Rear Alley (3.2m clear)
        [-38.5, DECK_Y_LOWER, 312.0],  # Fish Market rear door
        [-38.5, DECK_Y_LOWER, 334.0],  # Branch to Tavern Kitchen Side Door
        [-24.0, DECK_Y_LOWER, 334.0],  # Tavern Kitchen Side Door
    ]
    route_logistics_lantern_branch = [
        [-38.5, DECK_Y_LOWER, 312.0],
        [-38.5, DECK_Y_LOWER, 276.0],  # CA_3 North service bypass (avoids Baixi crowd & Tavern front!)
        [22.0, DECK_Y_LOWER, 276.0],
        [22.0, DECK_Y_LOWER, 314.0],   # Lantern Workshop north service access
    ]
    route_waterfront_loop_pts = [
        [-44.5, DECK_Y_LOWER, 370.5],  # West Landing Wharf
        [-42.0, DECK_Y_LOWER, 353.5],  # Waterfront corner
        [-22.0, DECK_Y_LOWER, 353.0],  # Start of 14m stall-free Tavern waterfront quay
        [-8.0,  DECK_Y_LOWER, 353.0],  # Center of Tavern waterfront quay
        [5.5,   DECK_Y_LOWER, 353.0],  # East corner of Tavern quay
        [10.0,  DECK_Y_LOWER, 351.0],  # Pass cleanly East of Tavern (X=7..14 open quay)
        [10.0,  DECK_Y_LOWER, 321.0],  # Tavern Front Plaza East
        [-25.5, DECK_Y_LOWER, 321.0],  # Back to street / Cloth Shop rear yard exit
        [-25.5, DECK_Y_LOWER, 295.5],  # Cloth Shop drying yard rear gate
        [-15.5, DECK_Y_LOWER, 295.5],  # Goods Street
        [-15.5, DECK_Y_LOWER, 321.0],  # Tavern Front Plaza
        [-44.5, DECK_Y_LOWER, 353.5],  # Return to Landing Wharf
    ]
    route_opposite_shore_pts = [
        [22.0, DECK_Y_LOWER, 323.0],   # Inside Lantern Workshop
        [22.0, DECK_Y_LOWER, 335.0],   # Drying Courtyard (晒灯院)
        [16.0, DECK_Y_LOWER, 340.0],   # Enter Lantern Alley (4.0m throat)
        [16.0, DECK_Y_LOWER, 348.0],   # Exit narrowed throat
        [17.8, DECK_Y_LOWER, 353.8],   # View 3 Alley Exit
        [28.0, DECK_Y_LOWER, 354.0],   # Under Pair 1 -> Pair 2 Main Sail
        [44.0, DECK_Y_LOWER, 354.0],   # Exit Pair 3
        [50.0, DECK_Y_LOWER, 355.5],   # Lantern-Release Pier (放灯埠)
        [61.0, DECK_Y_LOWER, 355.5],   # Turn South onto East Causeway
        [61.0, DECK_Y_LOWER, 396.0],   # Turn West onto South Viewing Quay
        [16.5, DECK_Y_LOWER, 396.2],   # View 5 Opposite-Shore Viewing Point!
    ]
    routes_v6 = {
        "logistics": {
            "name": "卸货与后勤路线",
            "color": "#E68A2E",
            "narrowest_m": 3.2,
            "cart_width_m": 1.2,
            "main_length_m": polyline_length(route_logistics_pts),
            "points": route_logistics_pts,
            "branch_points": route_logistics_lantern_branch,
        },
        "waterfront_loop": {
            "name": "滨水回路",
            "color": "#38B6CC",
            "narrowest_m": 3.5,
            "stall_free_stretch_m": 14.0,
            "length_m": polyline_length(route_waterfront_loop_pts),
            "points": route_waterfront_loop_pts,
        },
        "opposite_shore_view": {
            "name": "对岸观灯路线",
            "color": "#E04F3E",
            "narrowest_m": 4.0,  # Lantern Alley 4.0m throat; Corridor >= 6.0m; Causeway >= 5.2m
            "length_m": polyline_length(route_opposite_shore_pts),
            "walk_time_sec_at_8_2ms": round(polyline_length(route_opposite_shore_pts) / 8.2, 1),
            "walk_time_sec_stroll_3ms": round(polyline_length(route_opposite_shore_pts) / 3.0, 1),
            "points": route_opposite_shore_pts,
        },
    }

    # =========================================================================
    # STALLS (Preserving all 4 animated signature types, ZERO sightline blockage!)
    # =========================================================================
    west_cycle = ["lantern", "sachet", "umbrella", "bamboo", "cloth_stall", "kite"]
    east_cycle = ["steamer", "sugar", "yuanxiao", "tea_stall", "fish"]
    stalls = []
    sid = 0
    for st_name, x_left, x_right, cycle in (
        ("west", -20.85, -10.15, west_cycle),
        ("east", 37.15, 47.85, east_cycle),
    ):
        for blk in blocks[:3]:
            bz0, bz1 = blk["z0"] + 2.8, blk["z1"] - 2.8
            span = bz1 - bz0
            n_each = 3 if span > 28.0 else 2
            for idx_side, (sx, yaw) in enumerate([(x_left, math.pi * 0.5), (x_right, -math.pi * 0.5)]):
                for m in range(n_each):
                    t = (m + 0.5) / float(n_each)
                    sz = round(bz0 + span * t + (0.8 if idx_side == 1 else -0.5), 2)
                    kind = cycle[(blk["id"] * 3 + m + idx_side) % len(cycle)]
                    if st_name == "east" and blk["id"] == 3 and idx_side == 0 and m == 0:
                        kind = "steamer"
                    elif st_name == "east" and blk["id"] == 3 and idx_side == 1 and m == 0:
                        kind = "sugar"
                    elif st_name == "east" and blk["id"] == 3 and idx_side == 1 and m == 1:
                        kind = "yuanxiao"
                    elif st_name == "west" and blk["id"] == 3 and idx_side == 0 and m == 0:
                        kind = "lantern"
                    stalls.append({
                        "id": f"ST_{sid:02d}",
                        "street": st_name, "block": blk["id"],
                        "side": "left" if idx_side == 0 else "right",
                        "kind": kind, "x": sx, "y": round(deck_y_at_xz(sx, sz), 3),
                        "z": sz, "yaw": round(yaw, 5), "is_sea": False,
                    })
                    sid += 1

    # Carefully placed Block 4 Goods Street stalls (set back 2m at corners, ZERO blockage of Cloth Shop / Baixi / Tavern!)
    coastal_stalls = [
        # West Goods Street (low food & fish stalls, leaving >= 5.5m central walk!)
        ("west", 4, "left",  "fish",        -20.4, 305.0, math.pi * 0.5),
        ("west", 4, "left",  "fish",        -20.4, 311.5, math.pi * 0.5),
        ("west", 4, "right", "steamer",     -10.4, 284.5, -math.pi * 0.5),
        ("west", 4, "right", "yuanxiao",    -10.4, 306.5, -math.pi * 0.5),
        ("west", 4, "right", "sugar",       -10.4, 312.0, -math.pi * 0.5),
        # Wharf foreground fish baskets (low <= 0.8m for View 1 foreground texture)
        ("wharf", 5, "left", "fish",        -39.8, 360.0, math.pi * 0.5),
        # East Street near Tea House
        ("east", 4, "right", "tea_stall",    47.6, 289.0, -math.pi * 0.5),
        ("east", 4, "right", "lantern",      47.6, 302.0, -math.pi * 0.5),
        ("east", 4, "left",  "sachet",       38.2, 294.0, math.pi * 0.5),
    ]
    for st_name, blk_id, side, kind, sx, sz, yaw in coastal_stalls:
        stalls.append({
            "id": f"ST_{sid:02d}", "street": st_name, "block": blk_id, "side": side,
            "kind": kind, "x": sx, "y": round(deck_y_at_xz(sx, sz), 3),
            "z": sz, "yaw": round(yaw, 5), "is_sea": bool(sz > Z_SHORE),
        })
        sid += 1

    # Opera Stage inside Wangchao Tavern (for compatibility with existing point-song gameplay!)
    opera_courtyard = {
        "x0": -16.0, "x1": 0.0, "z0": 334.0, "z1": 348.0,
        "stage_center": [-8.0, DECK_Y_LOWER, 344.5],
        "stage_yaw": math.pi,  # Faces North (-Z) toward Tavern seating hall!
        "floor_y": DECK_Y_LOWER,
        "inside_tavern": True,
    }

    courtyards = [
        {"id": "CY_CRAFT", "name": "百工染织藏珍院", "x0": 3.5, "x1": 23.5, "z0": 164.0, "z1": 197.0, "y": DECK_Y_UPPER, "kind": "craft_yard"},
        {"id": "CY_TOUHU", "name": "礼乐投壶雅集院", "x0": 3.5, "x1": 23.5, "z0": 233.5, "z1": 270.5, "y": DECK_Y_LOWER, "kind": "touhu_yard"},
        {"id": "CY_CLOTH_DRY", "name": "云锦晾布染院", "x0": -35.0, "x1": -27.0, "z0": 292.5, "z1": 298.5, "y": DECK_Y_LOWER, "kind": "cloth_yard"},
        {"id": "CY_BAIXI", "name": "露天百戏场", "x0": -6.0, "x1": 12.0, "z0": 286.0, "z1": 302.0, "y": DECK_Y_LOWER, "kind": "baixi_yard"},
        {"id": "CY_LANTERN_DRY", "name": "流光晒灯院", "x0": 18.0, "x1": 26.0, "z0": 330.0, "z1": 340.0, "y": DECK_Y_LOWER, "kind": "lantern_yard"},
        {"id": "CY_EAST_N", "name": "东陆瓷茶作坊合院", "x0": 87.5, "x1": 100.5, "z0": 168.0, "z1": 194.0, "y": DECK_Y_UPPER, "kind": "east_workshop_yard"},
    ]

    unloading_docks = [
        {"id": "ULD_W1", "side": "west", "x": -54.0, "z": 342.0, "y": -1.10, "deck_x": -51.5, "boat_x": -60.5, "yaw": math.pi * 0.5},
        {"id": "ULD_W2", "side": "west", "x": -54.0, "z": 362.0, "y": -1.10, "deck_x": -51.5, "boat_x": -60.5, "yaw": math.pi * 0.5},
        {"id": "ULD_E1", "side": "east", "x": 64.0,  "z": 344.0, "y": -1.10, "deck_x": 61.5,  "boat_x": 70.5,  "yaw": -math.pi * 0.5},
    ]

    # Harbor boats framed outside sightlines & one arrival sampan moored cleanly at West Landing Wharf
    harbor_boats = [
        {"id": "HB_WHARF_ARRIVE", "x": -30.5, "z": 368.0, "yaw": 0.45, "kind": "fishing_sampan"},
        {"id": "HB_MOUTH_W",      "x": -24.0, "z": 418.0, "yaw": 0.28, "kind": "sail_junk"},
        {"id": "HB_MOUTH_E",      "x": 28.0,  "z": 424.0, "yaw": -0.32, "kind": "sail_junk"},
        {"id": "HB_FAR_SE",       "x": 58.0,  "z": 430.0, "yaw": 0.18, "kind": "fishing_sampan"},
    ]

    # Fish-Lantern Parade closed loop around Goods Street -> Tavern Plaza -> East Street -> CA_3
    fish_parade_waypoints = [
        [-15.5, DECK_Y_LOWER, 321.0],
        [-15.5, DECK_Y_LOWER, 276.0],
        [42.5,  DECK_Y_LOWER, 276.0],
        [42.5,  DECK_Y_LOWER, 321.0],
        [14.0,  DECK_Y_LOWER, 321.0],
    ]

    # =========================================================================
    # FIVE NUMBERED CHARACTER VIEWPOINTS + THREE-SHOP TRIPTYCH + LOOKBACKS
    # =========================================================================
    viewpoints = {
        "v1_wharf_first_sight": [-44.5, DECK_Y_LOWER + 0.1, 370.5],
        "v2_tavern_entrance": [-8.0, DECK_Y_LOWER + 0.1, 323.8],
        "v3_alley_exit_main_sail": [17.8, DECK_Y_LOWER + 0.1, 353.8],
        "v4_tavern_2f_lookback_pier": [-6.5, DECK_Y_LOWER + 4.88, 350.0],
        "v4b_tavern_2f_lookback_wharf": [-14.0, DECK_Y_LOWER + 4.88, 350.0],
        "v5_opposite_shore_panorama": [16.5, DECK_Y_LOWER + 0.1, 396.2],
        # Legacy aliases kept for compatibility
        "north_west_gate": [WEST_ST_X, DECK_Y_UPPER + 0.1, z_min - 2.0],
        "north_east_gate": [EAST_ST_X, DECK_Y_UPPER + 0.1, z_min - 2.0],
        "south_west_quay": [-44.5, DECK_Y_LOWER + 0.1, 370.5],
        "south_east_quay": [16.5, DECK_Y_LOWER + 0.1, 396.2],
        "opera_courtyard": [-8.0, DECK_Y_LOWER + 0.1, 336.0],
        "signature_2f_tea_balcony": [48.8, DECK_Y_LOWER + 3.72, 294.0],
        "signature_3f_tavern_corner": [-6.5, DECK_Y_LOWER + 4.88, 350.0],
        "west_2f_cloth_balcony": [-21.0, DECK_Y_LOWER + 3.72, 288.0],
        "side_alley_pilings": [-44.5, DECK_Y_LOWER + 0.1, 354.0],
        "keepsake_workshop": [13.5, DECK_Y_UPPER + 0.1, 189.0],
        "boat_lookback_sea": [16.0, SEA_Y + 2.8, 430.0],
    }

    # Detailed Four-Zone + Public Road + Water Area Accounting (Section 1 requirement!)
    zone_areas = {
        "zone1_goods_street_and_cloth_m2": round(68.0 * 12.0 + 8.0 * 14.0 + 6.0 * 8.0 + 11.0 * 11.0, 2),
        "zone2_baixi_square_m2": round(18.0 * 16.0, 2),
        "zone3_wangchao_tavern_m2": round(30.0 * 24.0, 2),
        "zone4_lantern_workshop_corridor_pier_m2": round(10.0 * 14.0 + 8.0 * 10.0 + 4.0 * 8.0 + 24.0 * 8.0 + 12.0 * 8.0, 2),
        "sea_deck_built_m2": round(sea_deck_area, 2),
        "harbor_open_water_vacated_m2": vacated_harbor_water_m2,
        "public_roads_and_plazas_m2": round(tot_land - sum(b["width"] * b["depth"] for b in buildings if not b["is_sea"]), 2),
    }

    area_audit = {
        "total_m2": round(tot_area, 2),
        "natural_land_m2": round(tot_land, 2),
        "natural_sea_m2": round(tot_sea, 2),
        "land_pct": round(tot_land / tot_area * 100.0, 3),
        "sea_pct": round(tot_sea / tot_area * 100.0, 3),
        "bbox_w_m": round(max(b["x1"] for b in bands) - min(b["x0"] for b in bands), 2),
        "bbox_l_m": round(z_max - z_min, 2),
        "bands": band_stats,
        "v6_zones": zone_areas,
    }

    spec = {
        "version": 6,
        "design_title": "沧溟古坊市 · 潮埠入夜定稿版",
        "bounds": {
            "x_min": x0_b3, "x_max": x1_b1,
            "z_min": z_min, "z_max": z_max,
            "z_shore": Z_SHORE,
            "ramp_z0": RAMP_Z0, "ramp_z1": RAMP_Z1,
            "bands": bands,
        },
        "area_audit": area_audit,
        "clearances": clearances,
        "deck_y": DECK_Y_LOWER,
        "deck_y_upper": DECK_Y_UPPER,
        "deck_y_lower": DECK_Y_LOWER,
        "sea_y": SEA_Y,
        "sea_deck_rects": sea_deck_rects,
        "harbor_basin": harbor_basin,
        "baixi_square": baixi_square,
        "lantern_alley": lantern_alley,
        "sail_corridor": sail_corridor,
        "lantern_pier": lantern_pier,
        "west_landing_wharf": west_landing_wharf,
        "opposite_shore_view": opposite_shore_view,
        "routes_v6": routes_v6,
        "streets": {
            "west": {"x_center": WEST_ST_X, "x0": -21.5, "x1": -9.5, "name": "沿街货市（西街）"},
            "east": {"x_center": EAST_ST_X, "x0": 35.5, "x1": 49.5, "name": "食肆茶戏东街"},
        },
        "cross_alleys": cross_alleys,
        "blocks": blocks,
        "courtyards": courtyards,
        "opera_courtyard": opera_courtyard,
        "unloading_docks": unloading_docks,
        "harbor_boats": harbor_boats,
        "fish_parade_waypoints": fish_parade_waypoints,
        "viewpoints": viewpoints,
        "buildings": buildings,
        "stalls": stalls,
    }

    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(spec, f, ensure_ascii=False, indent=2)

    print(
        f"BAZAAR_V6_LAYOUT_DONE area={area_audit['total_m2']} "
        f"buildings={len(buildings)} stalls={len(stalls)} overlaps={len(overlaps)} "
        f"harbor_water_vacated={vacated_harbor_water_m2}m2 "
        f"v5_dist_sail={opposite_shore_view['dist_to_main_sail_m']}m "
        f"v5_dist_tavern={opposite_shore_view['dist_to_tavern_m']}m "
        f"opp_route_len={routes_v6['opposite_shore_view']['length_m']}m "
        f"clearances={clearances}"
    )


if __name__ == "__main__":
    main()
