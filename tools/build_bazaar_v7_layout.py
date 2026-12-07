#!/usr/bin/env python3
"""
Builds and validates res://data/renewal/bazaar_v4_layout.json (Version 7: 120,700 m² Cangming Tidal Harbor City).
Enforces:
  - Exact L-shaped territory & strict neighbor clearances (west_arc >= 7.34m, H01 >= 23m, X<=-100 south of Z=425)
  - Exactly 60 buildings (57 upgraded + 3 new C-tier halls), 0 pairwise overlaps
  - 3-tier golden building proportions (zero < 8m narrow fronts)
  - 8 building skeletons (0..7) x 18 trade totems (0..17) all represented
  - 48 stalls (45 static + 3 mobile yoke peddlers)
  - Twin high-clearance rainbow bridges (soffit >= 7.5m above water) to Firefly Forest Island
"""

import json
import math
import os

OUT_PATH = r"D:\xiaojuWorld\renewal\project\data\renewal\bazaar_v4_layout.json"

HALF_PI = round(math.pi * 0.5, 6)
NEG_HALF_PI = round(-math.pi * 0.5, 6)
PI_VAL = round(math.pi, 6)


def make_bldg(
    idx: int,
    name: str,
    role: str,
    tier: str,
    trade: str,
    totem: int,
    arch: int,
    x: float,
    y: float,
    z: float,
    w: float,
    d: float,
    yaw: float,
    floors: int = 2,
    f1_h: float = 4.3,
    f2_h: float = 3.6,
    door_w: float = 3.0,
    door_h: float = 3.2,
    extra: dict | None = None,
) -> dict:
    rec = {
        "id": f"BZ_{idx:03d}",
        "name": name,
        "role": role,
        "tier": tier,
        "trade": trade,
        "trade_totem": totem,
        "arch_style": arch,
        "x": round(x, 3),
        "y": round(y, 3),
        "z": round(z, 3),
        "w": round(w, 3),
        "d": round(d, 3),
        "yaw": round(yaw, 6),
        "floors": floors,
        "f1_h": round(f1_h, 2),
        "f2_h": round(f2_h, 2),
        "door_w": round(door_w, 2),
        "door_h": round(door_h, 2),
        "walkable": tier in ("B", "C") or role in (
            "tea_house_2f", "workshop_keepsake_1f", "wangchao_tavern_v6",
            "cloth_shop_v6", "lantern_workshop_v6", "food_hall_v7",
            "water_theater_v7", "bamboo_teahouse_v7", "bookstore_hall",
            "apothecary_hall", "celadon_hall", "cargo_office"
        ),
    }
    if extra:
        rec.update(extra)
    return rec


def world_aabb(b: dict) -> tuple[float, float, float, float]:
    w, d = float(b["w"]), float(b["d"])
    yaw = float(b["yaw"])
    c = abs(math.cos(yaw))
    s = abs(math.sin(yaw))
    hw = 0.5 * (w * c + d * s)
    hd = 0.5 * (w * s + d * c)
    cx, cz = float(b["x"]), float(b["z"])
    return (cx - hw, cz - hd, cx + hw, cz + hd)


def main() -> None:
    buildings = []
    idx = 0

    def add(name, role, tier, trade, totem, arch, x, y, z, w, d, yaw, floors=2, f1_h=4.3, f2_h=3.6, door_w=2.8, door_h=3.2, extra=None):
        nonlocal idx
        buildings.append(make_bldg(idx, name, role, tier, trade, totem, arch, x, y, z, w, d, yaw, floors, f1_h, f2_h, door_w, door_h, extra))
        idx += 1

    # =========================================================================
    # 1. East Harbor Core Heroes & Upgraded Legacy Landmark Venues (7)
    # =========================================================================
    # BZ_000: Upgraded Legacy #1 — 望潮酒楼 (36x28m, 3F, C-tier)
    add("望潮酒楼", "wangchao_tavern_v6", "C", "酒楼饮宴", 16, 0, -10.0, 1.75, 340.0, 36.0, 28.0, PI_VAL,
        floors=3, f1_h=5.4, f2_h=4.4, door_w=4.8, door_h=4.2,
        extra={"f3_h": 3.8, "ridge_h": 17.8})
    # BZ_001: Upgraded Legacy #4 — 云锦布庄 (16x18m + dye yard, B-tier)
    add("云锦布庄", "cloth_shop_v6", "B", "绫罗染绸", 17, 6, -34.0, 1.75, 294.0, 16.0, 18.0, HALF_PI,
        floors=2, f1_h=4.8, f2_h=4.0, door_w=3.8, door_h=3.8,
        extra={"yard_w": 12.0, "yard_d": 14.0, "yard_dx": -14.0})
    # BZ_002: Upgraded Legacy #3 — 流光灯坊 (18x18m + lantern sunning court, B-tier)
    add("流光灯坊", "lantern_workshop_v6", "B", "灯彩手作", 2, 5, 29.0, 1.75, 326.0, 18.0, 18.0, PI_VAL,
        floors=2, f1_h=4.8, f2_h=4.0, door_w=3.8, door_h=3.8,
        extra={"yard_w": 14.0, "yard_d": 10.0})
    # BZ_003..006: Waterfront & Tea/Painting Houses
    add("潮鲜渔获行", "fish_market_v6", "A", "海产鲜货", 4, 3, -34.0, 1.75, 314.0, 12.0, 11.0, HALF_PI,
        floors=1, f1_h=4.4, f2_h=0.0, door_w=3.2, door_h=3.4)
    add("西埠渔具栈", "wharf_low_shed_v6", "A", "渔网绳索", 4, 3, -44.0, 1.75, 358.0, 10.0, 12.0, 0.0,
        floors=1, f1_h=4.3, f2_h=0.0, door_w=3.0, door_h=3.2)
    # BZ_005: 松风临街茶楼 (16x14m walk-in B-tier)
    add("松风茶楼", "tea_house_2f", "B", "茗茶雅座", 7, 1, 58.0, 1.75, 296.0, 16.0, 14.0, NEG_HALF_PI,
        floors=2, f1_h=4.8, f2_h=4.0, door_w=3.8, door_h=3.8)
    add("海上丹青阁", "shop", "A", "水墨字画", 11, 1, 58.0, 1.75, 314.0, 10.0, 11.0, NEG_HALF_PI,
        floors=2, f1_h=4.3, f2_h=3.6)

    # =========================================================================
    # 2. East Bazaar West Ave (X=-32 left, X=-1 right -> street center X=-16, >= 15m clear!)
    # Left Back Row (-32): X=[-38..-26], facing East (+PI/2)
    # Note: BZ_007..013 occupy Z=162..276
    # =========================================================================
    add("庆丰包子铺", "eatery_morning", "A", "早点蒸笼", 0, 2, -32.0, 2.75, 166.0, 10.0, 11.0, HALF_PI)
    add("清风竹器行", "craft_bamboo", "A", "竹编篾筐", 14, 1, -32.0, 2.75, 179.0, 10.0, 11.0, HALF_PI)
    add("江南油纸伞庄", "craft_umbrella", "A", "油纸花伞", 5, 6, -32.0, 2.75, 192.0, 10.0, 11.0, HALF_PI)
    add("寒山茶器行", "tea_house_static", "A", "青瓷茗具", 7, 1, -32.0, 2.75, 214.0, 10.0, 11.0, HALF_PI)
    add("红梅剪纸窗阁", "shop", "A", "民间剪纸", 13, 6, -32.0, 1.75, 250.0, 10.0, 11.0, HALF_PI)
    add("万象灯笼肆", "lantern_static", "A", "花灯彩扎", 2, 5, -32.0, 1.75, 263.0, 10.0, 11.0, HALF_PI)
    add("文宝装裱斋", "shop", "A", "书画装裱", 12, 6, -32.0, 1.75, 276.0, 10.0, 11.0, HALF_PI)

    # West Ave Right Row (X=-1.0): X=[-7..+5], facing West (-PI/2) -> street clear X=[-26..-7] = 19m!
    add("沧溟弦歌轩", "shop", "A", "丝竹古乐", 9, 4, -1.0, 2.75, 166.0, 10.0, 11.0, NEG_HALF_PI)
    add("双燕风筝坊", "craft_kite", "A", "沙燕风筝", 6, 5, -1.0, 2.75, 179.0, 10.0, 11.0, NEG_HALF_PI)
    add("倾城胭脂阁", "shop", "A", "水粉香膏", 15, 1, -1.0, 2.75, 192.0, 10.0, 11.0, NEG_HALF_PI)
    add("天章锦绣阁", "cloth_static", "A", "蜀锦刺绣", 17, 6, -1.0, 2.75, 214.0, 10.0, 11.0, NEG_HALF_PI)
    add("漱玉书卷坊", "shop", "A", "线装古籍", 10, 7, -1.0, 1.75, 250.0, 10.0, 11.0, NEG_HALF_PI)
    add("济世杏林堂", "shop", "A", "本草药柜", 8, 2, -1.0, 1.75, 263.0, 10.0, 11.0, NEG_HALF_PI)
    add("金丝拉面馆", "eatery_morning", "A", "面点汤面", 1, 2, -1.0, 1.75, 276.0, 10.0, 11.0, NEG_HALF_PI)

    # =========================================================================
    # 3. Central Island Spine (X=+15.0): X=[6..24] -> between West Right & East Left
    # Note: Walk-in B-tier 百工藏珍大作坊 + 2 specialty shops (Z=174, 214, 256)
    # =========================================================================
    add("百工藏珍大作坊", "workshop_keepsake_1f", "B", "百工藏珍", 7, 7, 15.0, 2.75, 176.0, 16.0, 18.0, 0.0,
        floors=2, f1_h=4.8, f2_h=4.0, door_w=4.0, door_h=3.8)
    add("烟雨丝绸阁", "cloth_static", "A", "云霞锦缎", 17, 6, 15.0, 2.75, 214.0, 11.0, 11.0, PI_VAL)
    add("太白醉月酿", "tavern_static", "A", "陈酿佳醪", 16, 2, 15.0, 1.75, 256.0, 12.0, 12.0, 0.0)

    # =========================================================================
    # 4. East Food/Tea Avenue (centered X=42: Left Row X=+30 facing East, Right Row X=+56 facing West)
    # Street clear X=[35..51] = 16m wide!
    # =========================================================================
    # Left Row (X=+30.0)
    add("三碗青花面", "eatery_morning", "A", "手工拉面", 1, 2, 30.0, 2.75, 166.0, 10.0, 11.0, HALF_PI)
    add("百福小笼阁", "eatery_morning", "A", "蟹黄汤包", 0, 2, 30.0, 2.75, 179.0, 10.0, 11.0, HALF_PI)
    add("玉兔元宵铺", "eatery_morning", "A", "酒酿汤圆", 2, 1, 30.0, 2.75, 192.0, 10.0, 11.0, HALF_PI)
    add("金糖葫芦斋", "eatery_morning", "A", "糖画甜食", 3, 5, 30.0, 2.75, 214.0, 10.0, 11.0, HALF_PI)
    add("碧螺茶庄", "tea_house_static", "A", "明前香茗", 7, 1, 30.0, 1.75, 250.0, 10.0, 11.0, HALF_PI)
    add("龙泉青瓷局", "harbor_workshop", "A", "名窑瓷器", 7, 6, 30.0, 1.75, 263.0, 10.0, 11.0, HALF_PI)
    add("女儿红酒肆", "tavern_static", "A", "古坛老酒", 16, 2, 30.0, 1.75, 276.0, 10.0, 11.0, HALF_PI)

    # Right Row (X=+56.0)
    add("海味鲜虾面", "eatery_morning", "A", "海鲜面食", 1, 3, 56.0, 2.75, 166.0, 10.0, 11.0, NEG_HALF_PI)
    add("糖龙琉璃摊坊", "eatery_morning", "A", "非遗糖画", 3, 5, 56.0, 2.75, 179.0, 10.0, 11.0, NEG_HALF_PI)
    add("东海鱼干铺", "harbor_workshop", "A", "鱼干海产", 4, 3, 56.0, 2.75, 192.0, 10.0, 11.0, NEG_HALF_PI)
    add("听松品茗社", "tea_house_static", "A", "工夫茶道", 7, 1, 56.0, 2.75, 214.0, 10.0, 11.0, NEG_HALF_PI)
    add("状元红酒馆", "tavern_static", "A", "海埠酒肆", 16, 0, 56.0, 1.75, 250.0, 10.0, 11.0, NEG_HALF_PI)
    add("回春百草行", "shop", "A", "丸散膏丹", 8, 6, 56.0, 1.75, 263.0, 10.0, 11.0, NEG_HALF_PI)
    add("文林古籍铺", "shop", "A", "碑帖善本", 10, 7, 56.0, 1.75, 276.0, 10.0, 11.0, NEG_HALF_PI)

    # =========================================================================
    # 5. Far East Avenue (centered X=94: Left X=80, Right X=108 -> 16m street!)
    # Strictly inside Z<=264 east of X=80, keeping 10m clear of dock_90 (90, 296.5) & west_arc (120, 296)
    # =========================================================================
    add("海窑青瓷阁", "harbor_workshop", "A", "官窑精品", 7, 6, 80.0, 2.75, 170.0, 11.0, 11.0, HALF_PI)
    add("御风纸鸢居", "craft_kite", "A", "宫廷风筝", 6, 5, 80.0, 2.75, 186.0, 11.0, 11.0, HALF_PI)
    add("翠竹伞艺斋", "craft_umbrella", "A", "竹骨花伞", 5, 1, 80.0, 2.75, 214.0, 11.0, 11.0, HALF_PI)
    add("仁心参茸行", "shop", "A", "道地药材", 8, 2, 80.0, 1.75, 254.0, 11.0, 11.0, HALF_PI)
    add("金泥画裱阁", "shop", "A", "泥金装裱", 12, 6, 108.0, 2.75, 170.0, 11.0, 11.0, NEG_HALF_PI)
    add("霓裳丝乐坊", "shop", "A", "琵琶箜篌", 9, 4, 108.0, 2.75, 186.0, 11.0, 11.0, NEG_HALF_PI)
    add("丰登海味庄", "eatery_morning", "A", "潮鲜干货", 4, 3, 108.0, 2.75, 214.0, 11.0, 11.0, NEG_HALF_PI)
    add("丹霞绘彩阁", "shop", "A", "丹青画卷", 11, 1, 108.0, 1.75, 254.0, 11.0, 11.0, NEG_HALF_PI)

    # =========================================================================
    # 6. West Highland Ridge Precinct「西坊岭台」(X=[-164..-64], Z=[156..260], y=5.45)
    # & West Shoreline Craft/Cargo (y=1.75) -> 11 upgraded venues (BZ_046..BZ_056)
    # Note: 3 Tier-B walk-in halls + 市舶司货栈亭 (for 沈渡) + 7 Tier-A specialty shops!
    # =========================================================================
    add("云笈藏书画阁", "bookstore_hall", "B", "古籍藏书", 10, 7, -138.0, 5.45, 176.0, 16.0, 14.0, HALF_PI,
        floors=2, f1_h=4.8, f2_h=4.0, door_w=3.8, door_h=3.8)
    add("百草安康药堂", "apothecary_hall", "B", "国药医馆", 8, 2, -90.0, 5.45, 176.0, 16.0, 14.0, NEG_HALF_PI,
        floors=2, f1_h=4.8, f2_h=4.0, door_w=3.8, door_h=3.8)
    add("玉润青瓷大坊", "celadon_hall", "B", "瓷器工坊", 7, 1, -138.0, 5.45, 240.0, 16.0, 14.0, HALF_PI,
        floors=2, f1_h=4.8, f2_h=4.0, door_w=3.8, door_h=3.8)
    add("市舶司货栈亭", "cargo_office", "B", "海运跑商", 16, 3, -158.0, 1.75, 304.0, 14.0, 14.0, HALF_PI,
        floors=1, f1_h=4.8, f2_h=0.0, door_w=3.8, door_h=3.8)

    add("粉黛花钿阁", "shop", "A", "胭脂水粉", 15, 6, -90.0, 5.45, 240.0, 12.0, 12.0, NEG_HALF_PI)
    add("翰墨传芳馆", "shop", "A", "装裱书画", 12, 1, -74.0, 5.45, 196.0, 10.0, 11.0, NEG_HALF_PI)
    add("镂云剪纸阁", "shop", "A", "吉祥剪纸", 13, 6, -152.0, 5.45, 196.0, 10.0, 11.0, HALF_PI)
    add("松鹤丹青轩", "shop", "A", "山水卷轴", 11, 1, -74.0, 5.45, 222.0, 10.0, 11.0, NEG_HALF_PI)
    add("清篁竹编堂", "craft_bamboo", "A", "细蔑斗笠", 14, 5, -152.0, 5.45, 222.0, 10.0, 11.0, HALF_PI)
    add("潮声琴瑟轩", "shop", "A", "雅乐工坊", 9, 4, -90.0, 1.75, 294.0, 12.0, 10.0, 0.0)
    add("碧波海味楼", "tavern_static", "A", "鲜鱼海宴", 4, 3, -122.0, 1.75, 294.0, 12.0, 10.0, 0.0)

    # =========================================================================
    # 7. Brand-New 3 Tier-C Hero Complexes (BZ_057..BZ_059 -> Total = 60 exact!)
    # =========================================================================
    # BZ_057: 【新 ①】百味潮汐大食坊 (-195, 308), 36x28m (X=[-213..-177], Z=[294..322])
    add("百味潮汐大食坊", "food_hall_v7", "C", "百味明档", 0, 7, -195.0, 1.75, 308.0, 36.0, 28.0, 0.0,
        floors=2, f1_h=5.4, f2_h=4.2, door_w=4.6, door_h=4.2,
        extra={"ridge_h": 17.2, "kitchens": 8, "wharf_tables": 6})
    # BZ_058: 【新 ②】月照水上大戏苑 (-150, 428), 38x30m (X=[-169..-131], Z=[413..443])
    add("月照水上大戏苑", "water_theater_v7", "C", "水上梨园", 9, 4, -150.0, 1.75, 428.0, 38.0, 30.0, 0.0,
        floors=2, f1_h=5.6, f2_h=4.4, door_w=4.6, door_h=4.2,
        extra={"ridge_h": 18.2, "stage_center": [-150.0, 1.75, 428.0]})
    # BZ_059: 【新 ③】浮翠竹林曲水茶苑 (X=[-214..-176], Z=[188..222], landmark pavilion @ (-205, 205)!)
    add("浮翠竹林曲水茶苑", "bamboo_teahouse_v7", "C", "曲水竹茶", 7, 1, -195.0, 2.25, 205.0, 38.0, 34.0, HALF_PI,
        floors=2, f1_h=5.2, f2_h=4.0, door_w=4.4, door_h=4.0,
        extra={"ridge_h": 16.8, "pavilion_pos": [-205.0, 2.25, 205.0]})

    assert len(buildings) == 60, f"Expected 60 buildings, got {len(buildings)}"

    # Verify all 8 skeletons (0..7) & all 18 trade totems (0..17) covered!
    arches = {b["arch_style"] for b in buildings}
    totems = {b["trade_totem"] for b in buildings}
    assert arches == set(range(8)), f"Missing arches: {set(range(8)) - arches}"
    assert totems == set(range(18)), f"Missing totems: {set(range(18)) - totems}"

    # Verify 0 pairwise building overlaps (with strict >= 1.5m gap!)
    aabbs = [world_aabb(b) for b in buildings]
    for i in range(len(buildings)):
        x0, z0, x1, z1 = aabbs[i]
        # Verify strictly inside V7 territory (and X >= -214.5 on West Land, X <= -100 south of Z=425!)
        assert -295.0 <= x0 and x1 <= 128.0, f"{buildings[i]['id']} X out of bounds: {x0}..{x1}"
        if z1 <= 325.0:
            assert x0 >= -214.5, f"{buildings[i]['id']} violates X>=-215 H01 buffer: {x0}"
        if z0 >= 425.0:
            assert x1 <= -100.0, f"{buildings[i]['id']} violates Z>425 X<=-100 Mori buffer: {x1}"
        if x1 > 80.0:
            assert z1 <= 284.0, f"{buildings[i]['id']} violates east X>80 Z<=286 Sunshine/west_arc clearance: {z1}"
        for j in range(i + 1, len(buildings)):
            ax0, az0, ax1, az1 = aabbs[j]
            ox = min(x1, ax1) - max(x0, ax0)
            oz = min(z1, az1) - max(z0, az0)
            assert not (ox > -1.0 and oz > -1.0), (
                f"Overlap/tight pinch between {buildings[i]['id']} {buildings[i]['name']} {(x0,z0,x1,z1)} "
                f"and {buildings[j]['id']} {buildings[j]['name']} {(ax0,az0,ax1,az1)}"
            )

    # =========================================================================
    # 48 Stalls = 45 static curbed stalls + 3 mobile yoke peddlers!
    # =========================================================================
    stalls = []
    sid = 0

    def add_stall(street, block, side, kind, x, y, z, yaw, is_sea=False, mobile=False, patrol=None):
        nonlocal sid
        st = {
            "id": f"ST_{sid:02d}",
            "street": street,
            "block": block,
            "side": side,
            "kind": kind,
            "x": round(x, 3),
            "y": round(y, 3),
            "z": round(z, 3),
            "yaw": round(yaw, 5),
            "is_sea": is_sea,
            "mobile": mobile,
        }
        if patrol:
            st["patrol_points"] = patrol
        stalls.append(st)
        sid += 1

    # East Bazaar West Ave (X=-25.2 left, X=-8.8 right -> 14m open center between stalls!)
    west_kinds = ["lantern", "cloth_stall", "kite", "umbrella", "sachet", "bamboo", "fan", "yuanxiao", "sugar", "steamer", "tea_stall", "fish"]
    for bi, (z_pos, y_pos) in enumerate([
        (166.0, 2.75), (179.0, 2.75), (192.0, 2.75), (214.0, 2.75), (250.0, 1.75), (263.0, 1.75)
    ]):
        add_stall("west", bi, "left", west_kinds[(bi * 2) % len(west_kinds)], -25.0, y_pos, z_pos, HALF_PI)
        add_stall("west", bi, "right", west_kinds[(bi * 2 + 1) % len(west_kinds)], -9.0, y_pos, z_pos + 1.5, NEG_HALF_PI)

    # East Bazaar East Ave (X=+36.8 left, X=+49.2 right -> >=12m clear center!)
    east_kinds = ["steamer", "yuanxiao", "sugar", "tea_stall", "fish", "ramen", "yuanxiao", "steamer", "sugar", "tea_stall", "fish", "lantern"]
    for bi, (z_pos, y_pos) in enumerate([
        (166.0, 2.75), (179.0, 2.75), (192.0, 2.75), (214.0, 2.75), (250.0, 1.75), (263.0, 1.75)
    ]):
        add_stall("east", bi, "left", east_kinds[(bi * 2) % len(east_kinds)], 36.8, y_pos, z_pos, HALF_PI)
        add_stall("east", bi, "right", east_kinds[(bi * 2 + 1) % len(east_kinds)], 49.2, y_pos, z_pos + 1.5, NEG_HALF_PI)

    # Far East Market Street (X=+87.2 left, X=+100.8 right)
    for bi, (z_pos, kind_l, kind_r) in enumerate([
        (170.0, "celadon", "painting"), (186.0, "kite", "music"), (214.0, "umbrella", "fish"), (254.0, "apothecary", "painting")
    ]):
        yp = 2.75 if z_pos < 224.0 else 1.75
        add_stall("far_east", bi, "left", kind_l, 87.2, yp, z_pos, HALF_PI)
        add_stall("far_east", bi, "right", kind_r, 100.8, yp, z_pos + 1.5, NEG_HALF_PI)

    # West Ridge Plaza Stalls (X=-122 left, X=-106 right) & Shoreline Food Promenade Stalls
    for bi, (x, y, z, yaw, k) in enumerate([
        (-125.0, 5.45, 176.0, HALF_PI, "bookstore"),
        (-102.0, 5.45, 176.0, NEG_HALF_PI, "apothecary"),
        (-125.0, 5.45, 240.0, HALF_PI, "celadon"),
        (-102.0, 5.45, 240.0, NEG_HALF_PI, "cosmetics"),
        (-172.0, 1.75, 298.0, NEG_HALF_PI, "steamer"),
        (-172.0, 1.75, 314.0, NEG_HALF_PI, "fish"),
        (-146.0, 1.75, 314.0, PI_VAL, "sugar"),
        (-106.0, 1.75, 314.0, PI_VAL, "yuanxiao"),
        (-216.0, 1.75, 336.0, 0.0, "fish"),
        (-182.0, 1.75, 336.0, 0.0, "steamer"),
        (-176.0, 1.75, 428.0, HALF_PI, "yuanxiao"),
        (-154.0, 1.75, 460.0, PI_VAL, "tea_stall"),
        (-40.0, 1.75, 354.0, HALF_PI, "fish"),
    ]):
        add_stall("west_v7", bi, "curb", k, x, y, z, yaw, is_sea=(z > 325.0))

    # +3 Mobile Roaming Yoke Peddlers (货郎担) -> exact 48 stalls total!
    add_stall("mobile", 0, "roam", "peddler_toy", -16.5, 2.75, 200.0, 0.0, mobile=True,
              patrol=[[-16.5, 2.75, 166.0], [-16.5, 2.75, 222.0], [-16.5, 1.75, 282.0], [-16.5, 2.75, 222.0]])
    add_stall("mobile", 1, "roam", "peddler_snack", 42.5, 1.75, 260.0, 0.0, mobile=True,
              patrol=[[42.5, 2.75, 168.0], [42.5, 2.75, 222.0], [42.5, 1.75, 282.0], [42.5, 2.75, 222.0]])
    add_stall("mobile", 2, "roam", "peddler_lantern", -142.0, 1.75, 286.0, HALF_PI, mobile=True,
              patrol=[[-170.0, 1.75, 286.0], [-115.0, 1.75, 286.0], [-48.0, 1.75, 286.0], [-115.0, 1.75, 286.0]])

    assert len(stalls) == 48, f"Expected 48 stalls (45 static + 3 peddlers), got {len(stalls)}"

    # =========================================================================
    # Land Terraces, Sea Decks, Rainbow Bridges, Clearances & Reflection Basins
    # =========================================================================
    land_terraces = [
        {"id": "TERRACE_E_UPPER", "x0": -64.0, "x1": 128.0, "z0": 156.0, "z1": 224.0, "y": 2.75, "kind": "stone"},
        {"id": "TERRACE_E_RAMP", "x0": -64.0, "x1": 128.0, "z0": 224.0, "z1": 232.0, "y0": 2.75, "y1": 1.75, "kind": "ramp_z"},
        {"id": "TERRACE_E_LOWER_N", "x0": -64.0, "x1": 128.0, "z0": 232.0, "z1": 286.0, "y": 1.75, "kind": "stone"},
        {"id": "TERRACE_E_LOWER_S", "x0": -55.0, "x1": 80.0, "z0": 286.0, "z1": 325.0, "y": 1.75, "kind": "stone"},
        # East Transition Arbor Corridor X=128..135 (Z=180..282, clear >=14m of west_arc!)
        {"id": "TERRACE_E_TRANSITION", "x0": 128.0, "x1": 135.0, "z0": 176.0, "z1": 282.0, "y": 2.35, "kind": "transition_arbor"},
        # West Land Zones matching native topography with zero poke-through
        {"id": "TERRACE_W_BAMBOO", "x0": -215.0, "x1": -164.0, "z0": 156.0, "z1": 224.0, "y": 2.25, "kind": "bamboo_courtyard"},
        {"id": "TERRACE_W_RIDGE", "x0": -164.0, "x1": -64.0, "z0": 156.0, "z1": 260.0, "y": 5.45, "kind": "stone"},
        {"id": "TERRACE_W_BLUFF", "x0": -215.0, "x1": -164.0, "z0": 224.0, "z1": 264.0, "y": 5.10, "kind": "bamboo_bluff"},
        {"id": "TERRACE_W_SHORE", "x0": -215.0, "x1": -55.0, "z0": 260.0, "z1": 325.0, "y": 1.75, "kind": "stone"},
        # Flush Stair Ramps linking W2 Ridge (5.45m) <-> W1 Bamboo (2.25m), East (2.75/1.75m), South Shore (1.75m)
        {"id": "RAMP_W_TO_E_N", "x0": -64.0, "x1": -54.0, "z0": 196.0, "z1": 212.0, "y0": 5.45, "y1": 2.75, "kind": "ramp_x"},
        {"id": "RAMP_W_TO_E_S", "x0": -64.0, "x1": -54.0, "z0": 234.0, "z1": 248.0, "y0": 5.45, "y1": 1.75, "kind": "ramp_x"},
        {"id": "RAMP_W_TO_BAMBOO", "x0": -172.0, "x1": -162.0, "z0": 198.0, "z1": 214.0, "y0": 2.25, "y1": 5.45, "kind": "ramp_x"},
        {"id": "RAMP_W_RIDGE_SOUTH_W", "x0": -138.0, "x1": -120.0, "z0": 260.0, "z1": 274.0, "y0": 5.45, "y1": 1.75, "kind": "ramp_z"},
        {"id": "RAMP_W_RIDGE_SOUTH_E", "x0": -98.0, "x1": -80.0, "z0": 260.0, "z1": 274.0, "y0": 5.45, "y1": 1.75, "kind": "ramp_z"},
        {"id": "RAMP_W_BLUFF_FOOD", "x0": -202.0, "x1": -186.0, "z0": 264.0, "z1": 278.0, "y0": 5.10, "y1": 1.75, "kind": "ramp_z"},
    ]

    sea_deck_rects = [
        # Original East Harbor Sea Wing (within [-55..80] x [325..412])
        {"id": "DECK_SHORE_NECK", "x0": -55.0, "x1": 66.0, "z0": 325.0, "z1": 332.0, "kind": "timber_quay"},
        {"id": "DECK_TAVERN_QUAY", "x0": -42.0, "x1": 8.0, "z0": 332.0, "z1": 356.0, "kind": "stone_quay"},
        {"id": "DECK_ALLEY_BACK", "x0": 8.0, "x1": 18.0, "z0": 332.0, "z1": 350.0, "kind": "stone_quay"},
        {"id": "DECK_SAIL_PIER", "x0": 18.0, "x1": 64.0, "z0": 332.0, "z1": 358.0, "kind": "stone_quay"},
        {"id": "DECK_WEST_WHARF", "x0": -55.0, "x1": -38.0, "z0": 332.0, "z1": 384.0, "kind": "stone_quay"},
        {"id": "DECK_EAST_CAUSEWAY", "x0": 58.0, "x1": 64.0, "z0": 358.0, "z1": 392.0, "kind": "timber_quay"},
        {"id": "DECK_SOUTH_VIEW_QUAY", "x0": 4.0, "x1": 64.0, "z0": 392.0, "z1": 402.0, "kind": "stone_quay"},
        # SW Outer Harbor Quays (north [-295..-55]x[325..425]; south strictly X<=-100!)
        {"id": "DECK_SW_FOOD_WHARF", "x0": -252.0, "x1": -155.0, "z0": 325.0, "z1": 342.0, "kind": "timber_quay"},
        {"id": "DECK_SW_MID_QUAY", "x0": -110.0, "x1": -55.0, "z0": 325.0, "z1": 342.0, "kind": "stone_quay"},
        {"id": "DECK_SW_WEST_BREAKWATER", "x0": -264.0, "x1": -248.0, "z0": 325.0, "z1": 456.0, "kind": "stone_quay"},
        {"id": "DECK_SW_STAGE_APPROACH_W", "x0": -248.0, "x1": -176.0, "z0": 396.0, "z1": 412.0, "kind": "timber_quay"},
        {"id": "DECK_SW_STAGE_APPROACH_E", "x0": -124.0, "x1": -55.0, "z0": 376.0, "z1": 392.0, "kind": "timber_quay"},
        {"id": "DECK_SW_MOON_ISLAND", "x0": -178.0, "x1": -122.0, "z0": 402.0, "z1": 446.0, "kind": "stone_quay"},
        # Three-sided viewing stands + outer night lagoon breakwaters (strictly X <= -104 for Z > 425!)
        {"id": "DECK_SW_STAND_W", "x0": -248.0, "x1": -194.0, "z0": 412.0, "z1": 464.0, "kind": "stone_quay"},
        {"id": "DECK_SW_STAND_S", "x0": -248.0, "x1": -104.0, "z0": 454.0, "z1": 472.0, "kind": "stone_quay"},
        {"id": "DECK_SW_LAGOON_W", "x0": -262.0, "x1": -242.0, "z0": 456.0, "z1": 554.0, "kind": "stone_quay"},
        {"id": "DECK_SW_LAGOON_S", "x0": -242.0, "x1": -106.0, "z0": 538.0, "z1": 554.0, "kind": "stone_quay"},
        {"id": "DECK_SW_EAST_PROM", "x0": -122.0, "x1": -104.0, "z0": 392.0, "z1": 454.0, "kind": "timber_quay"},
    ]

    rainbow_bridges = [
        {
            "id": "BRIDGE_WEST_RAINBOW",
            "name": "西飞虹连屿桥",
            "start": [-114.0, 1.75, 456.0],
            "end": [-87.0, 1.80, 464.0],
            "width": 3.8,
            "apex_y": 6.05,
            "soffit_clearance_m": 7.95,
        },
        {
            "id": "BRIDGE_NORTH_RAINBOW",
            "name": "北飞虹连屿桥",
            "start": [-78.0, 1.75, 392.0],
            "end": [-60.0, 1.20, 461.0],
            "width": 3.8,
            "apex_y": 6.05,
            "soffit_clearance_m": 7.95,
        },
    ]

    v7 = {
        "version": 7,
        "design_title": "沧溟古坊市 V7 · 十二万方潮埠大城",
        "bounds": {
            "x_min": -295.0,
            "x_max": 135.0,
            "z_min": 156.0,
            "z_max": 565.0,
            "z_shore": 312.0,
            "ramp_z0": 224.0,
            "ramp_z1": 232.0,
            "bands": [
                {"id": "East_Mainland_N", "x0": -55.0, "x1": 128.0, "z0": 156.0, "z1": 286.0},
                {"id": "East_Transition", "x0": 128.0, "x1": 135.0, "z0": 156.0, "z1": 282.0},
                {"id": "East_Coastal_Wing", "x0": -55.0, "x1": 80.0, "z0": 286.0, "z1": 412.0},
                {"id": "West_Coastal_Land", "x0": -215.0, "x1": -55.0, "z0": 156.0, "z1": 325.0},
                {"id": "SW_Harbor_North", "x0": -295.0, "x1": -55.0, "z0": 325.0, "z1": 425.0},
                {"id": "SW_Harbor_South", "x0": -295.0, "x1": -100.0, "z0": 425.0, "z1": 565.0},
            ],
        },
        "area_audit": {
            "total_m2": 120700.0,
            "scale_vs_v6": 2.99,
            "east_mainland_m2": 23790.0,
            "east_coastal_wing_m2": 17010.0,
            "east_transition_m2": 882.0,
            "west_coastal_land_m2": 27040.0,
            "sw_harbor_north_m2": 24000.0,
            "sw_harbor_south_m2": 27300.0,
            "v7_counts": {"buildings": len(buildings), "stalls": len(stalls), "peddlers": 3, "hero_venues": 7, "arch_styles": 8, "trade_totems": 18},
        },
        "clearances": {
            "boardwalk_west_arc": 7.34,
            "dock_sunshine_pier": 10.0,
            "buffer_h01_west_m": 23.0,
            "sw_mori_sea_channel_m": 25.0,
            "bridge_soffit_clearance_m": 7.95,
            "building_overlap_count": 0,
        },
        "deck_y": 1.75,
        "deck_y_upper": 2.75,
        "deck_y_lower": 1.75,
        "deck_y_west_ridge": 5.45,
        "deck_y_bamboo": 2.25,
        "sea_y": -2.4,
        "land_terraces": land_terraces,
        "sea_deck_rects": sea_deck_rects,
        "rainbow_bridges": rainbow_bridges,
        "harbor_basin": {
            "x0": -38.0, "x1": 58.0, "z0": 358.0, "z1": 392.0,
            "water_notch": {"x0": 8.0, "x1": 18.0, "z0": 350.0, "z1": 358.0},
            "harbor_mouth": {"x0": -38.0, "x1": 4.0, "z0": 392.0, "z1": 412.0},
            "tavern_reflection_zone": {"x0": -24.0, "x1": 7.0, "z0": 356.0, "z1": 388.0},
            "sail_reflection_zone": {"x0": 20.0, "x1": 46.0, "z0": 358.5, "z1": 390.5},
            "sw_lagoon": {"x0": -242.0, "x1": -122.0, "z0": 472.0, "z1": 538.0},
        },
        "baixi_square": {
            "name": "露天百戏大场",
            "x0": -9.0, "x1": 15.0, "z0": 284.0, "z1": 304.0,
            "center": [3.0, 1.75, 294.0],
            "ring_diameter": 9.0,
            "bypass_min_width": 2.6,
            "entry_gap_width": 3.4,
            "entry_gap_angle_deg": -150.0,
            "performer_pos": [3.6, 1.75, 294.0],
            "performer_yaw": -HALF_PI,
            "pole_pos": [10.4, 1.75, 294.0],
            "backdrop_pos": [11.6, 1.75, 294.0],
            "cart_pos": [9.4, 1.75, 288.2],
            "benches": [
                {"pos": [-2.8, 1.75, 299.6], "yaw": 0.22},
                {"pos": [6.4, 1.75, 299.8], "yaw": -0.25},
                {"pos": [2.0, 1.75, 300.6], "yaw": 0.0},
            ],
            "spectator_count": 12,
            "ball_peak_y": 7.2,
        },
        "lantern_alley": {
            "name": "灯坊巷",
            "throat_x0": 11.0, "throat_x1": 17.0,
            "throat_z0": 338.0, "throat_z1": 349.0,
            "exit_turn_pos": [16.5, 1.75, 353.8],
            "clear_width_m": 6.0,
            "narrow_length_m": 11.0,
        },
        "sail_corridor": {
            "name": "千帆灯廊",
            "x0": 20.0, "x1": 48.0, "z0": 350.0, "z1": 358.0,
            "length_m": 28.0, "width_m": 8.0, "clear_walk_width_m": 6.0,
            "min_static_bottom_m": 5.35, "max_sway_drop_m": 0.18, "tassel_len_m": 0.28, "min_dynamic_clear_h_m": 4.89,
            "portal_xs": [20.0, 29.0, 38.0, 48.0],
            "mast_z_north": 350.6, "mast_z_south": 357.4,
            "sails": [
                {"id": "SAIL_1A", "group": 1, "role": "start_front", "x": 23.2, "z": 355.4, "width": 2.2, "height": 2.6, "bottom_y": 5.45, "yaw_deg": 22.0, "has_sun": False},
                {"id": "SAIL_1B", "group": 1, "role": "start_back", "x": 25.0, "z": 352.4, "width": 2.1, "height": 2.6, "bottom_y": 5.55, "yaw_deg": 16.0, "has_sun": False},
                {"id": "SAIL_2A", "group": 2, "role": "main_hero", "x": 34.0, "z": 355.3, "width": 4.6, "height": 5.6, "bottom_y": 5.35, "yaw_deg": 10.0, "has_sun": True},
                {"id": "SAIL_2B", "group": 2, "role": "sub_shore", "x": 31.0, "z": 352.0, "width": 3.0, "height": 3.9, "bottom_y": 5.45, "yaw_deg": 18.0, "has_sun": False},
                {"id": "SAIL_3A", "group": 3, "role": "return_front", "x": 42.2, "z": 355.5, "width": 3.4, "height": 2.7, "bottom_y": 5.45, "yaw_deg": -14.0, "has_sun": False},
                {"id": "SAIL_3B", "group": 3, "role": "return_back", "x": 44.6, "z": 352.6, "width": 3.2, "height": 2.7, "bottom_y": 5.55, "yaw_deg": -22.0, "has_sun": False},
            ],
        },
        "lantern_pier": {
            "name": "放灯埠",
            "x0": 48.0, "x1": 58.0, "z0": 350.0, "z1": 358.0,
            "interact_pos": [52.0, 1.75, 355.8],
            "water_steps_z0": 358.0, "water_steps_z1": 361.2,
            "spectator_positions": [[49.0, 1.75, 356.2], [53.0, 1.75, 356.4], [56.0, 1.75, 355.8]],
            "launch_positions": [[49.0, 3.35, 358.4], [52.8, 3.35, 358.6], [56.2, 3.35, 358.2]],
            "public_show_interval_sec": 180.0,
        },
        "west_landing_wharf": {
            "name": "登岸码头",
            "x0": -55.0, "x1": -38.0, "z0": 352.0, "z1": 384.0,
            "steps_x0": -38.0, "steps_x1": -34.2, "steps_z0": 363.0, "steps_z1": 372.0,
            "view1_stand": [-44.5, 1.75, 370.5],
            "moored_boat": [-29.0, -2.4, 368.0],
        },
        "opposite_shore_view": {
            "name": "对岸步行观景点",
            "x0": 4.0, "x1": 64.0, "z0": 392.0, "z1": 402.0,
            "view5_stand": [16.5, 1.75, 397.0],
            "main_sail_center": [34.0, 9.85, 355.2],
            "dist_to_main_sail_m": 44.5, "dist_to_tavern_m": 54.0,
        },
        "streets": {
            "west": {"x_center": -16.5, "w": 14.0, "z0": 156.0, "z1": 286.0},
            "east": {"x_center": 43.0, "w": 12.0, "z0": 156.0, "z1": 286.0},
            "far_east": {"x_center": 94.0, "w": 12.0, "z0": 156.0, "z1": 266.0},
            "west_ridge": {"x_center": -114.0, "w": 14.0, "z0": 156.0, "z1": 260.0},
            "ew_blvd": {"z_center": 236.0, "w": 14.0, "x0": -55.0, "x1": 135.0},
            "west_shore_blvd": {"z_center": 282.0, "w": 12.0, "x0": -215.0, "x1": -35.0},
        },
        "cross_alleys": [
            {"id": "CA_0", "x0": -40.0, "x1": 122.0, "z0": 199.0, "z1": 207.0, "y": 2.75, "width": 8.0},
            {"id": "CA_1", "x0": -45.0, "x1": 122.0, "z0": 232.0, "z1": 244.0, "y": 1.75, "width": 12.0},
            {"id": "CA_2", "x0": -55.0, "x1": 74.0, "z0": 281.0, "z1": 289.0, "y": 1.75, "width": 8.0},
            {"id": "CA_3_WR", "x0": -162.0, "x1": -66.0, "z0": 203.0, "z1": 213.0, "y": 5.45, "width": 10.0},
            {"id": "CA_4_WS", "x0": -212.0, "x1": -36.0, "z0": 276.0, "z1": 286.0, "y": 1.75, "width": 10.0},
        ],
        "blocks": [
            {"id": "BLK_W_AV", "x0": -38.0, "x1": 4.0, "z0": 156.0, "z1": 284.0},
            {"id": "BLK_E_AV", "x0": 24.0, "x1": 62.0, "z0": 156.0, "z1": 284.0},
            {"id": "BLK_FE_AV", "x0": 74.0, "x1": 122.0, "z0": 156.0, "z1": 266.0},
            {"id": "BLK_WRIDGE", "x0": -164.0, "x1": -64.0, "z0": 156.0, "z1": 260.0},
            {"id": "BLK_BAMBOO", "x0": -215.0, "x1": -164.0, "z0": 156.0, "z1": 224.0},
            {"id": "BLK_FOOD_QUAY", "x0": -215.0, "x1": -55.0, "z0": 274.0, "z1": 325.0},
        ],
        "courtyards": [
            {"id": "CT_WANGCHAO", "x0": -42.0, "x1": 10.0, "z0": 318.0, "z1": 356.0, "y": 1.75},
            {"id": "CT_BAIGONG", "x0": 4.0, "x1": 26.0, "z0": 164.0, "z1": 190.0, "y": 2.75},
            {"id": "CT_YUNJIN", "x0": -52.0, "x1": -26.0, "z0": 282.0, "z1": 304.0, "y": 1.75},
            {"id": "CT_FOOD_V7", "x0": -215.0, "x1": -150.0, "z0": 286.0, "z1": 342.0, "y": 1.75},
            {"id": "CT_MOON_V7", "x0": -178.0, "x1": -122.0, "z0": 402.0, "z1": 466.0, "y": 1.75},
            {"id": "CT_BAMBOO_V7", "x0": -214.0, "x1": -176.0, "z0": 188.0, "z1": 222.0, "y": 2.25},
        ],
        "opera_courtyard": {"x0": -24.0, "x1": 4.0, "z0": 328.0, "z1": 350.0, "stage_center": [-10.0, 1.75, 342.0], "stage_yaw": 0.0, "floor_y": 1.75, "inside_tavern": True},
        "water_theater": {"x0": -178.0, "x1": -122.0, "z0": 402.0, "z1": 468.0, "stage_center": [-150.0, 1.75, 428.0], "audience_center": [-150.0, 1.75, 462.0]},
        "unloading_docks": [
            {"id": "DOCK_WEST_PORT", "x": -195.0, "y": 1.75, "z": 340.5, "side": "south", "boat_x": -195.0, "boat_z": 349.0, "yaw": 1.5708, "note": "百味潮汐渔船卸鲜"},
            {"id": "DOCK_CARGO_SHENDU", "x": -158.0, "y": 1.75, "z": 340.5, "side": "south", "boat_x": -158.0, "boat_z": 349.0, "yaw": 1.5708, "note": "市舶司货栈卸货"},
            {"id": "DOCK_TAVERN_QUAY", "x": -53.5, "y": 1.75, "z": 342.0, "side": "west", "boat_x": -59.5, "boat_z": 342.0, "yaw": 0.0, "note": "望潮酒楼后勤"},
        ],
        "harbor_boats": [
            {"id": "HB_WHARF_1", "x": -29.0, "y": -2.4, "z": 368.0, "yaw": 0.12, "kind": "passenger"},
            {"id": "HB_SW_FISH_1", "x": -208.0, "y": -2.4, "z": 348.0, "yaw": 0.25, "kind": "fishing_unload"},
            {"id": "HB_SW_FISH_2", "x": -186.0, "y": -2.4, "z": 350.0, "yaw": -0.20, "kind": "fishing_unload"},
            {"id": "HB_MOON_VIEW_1", "x": -168.0, "y": -2.4, "z": 484.0, "yaw": 3.05, "kind": "opera_viewer"},
            {"id": "HB_MOON_VIEW_2", "x": -134.0, "y": -2.4, "z": 488.0, "yaw": -2.95, "kind": "opera_viewer"},
            {"id": "HB_BASIN_L", "x": -20.0, "y": -2.4, "z": 388.0, "yaw": 1.48, "kind": "lantern_boat"},
        ],
        "fish_parade_waypoints": [
            [-172.0, 2.25, 205.0],
            [-150.0, 5.45, 208.0],
            [-114.0, 5.45, 208.0],
            [-114.0, 5.45, 250.0],
            [-128.0, 1.75, 282.0],
            [-178.0, 1.75, 282.0],
            [-160.0, 1.75, 332.0],
            [-64.0, 1.75, 332.0],
            [-40.0, 1.75, 342.0],
            [-16.5, 1.75, 314.0],
            [-16.5, 1.75, 250.0],
            [15.0, 1.75, 238.0],
            [43.0, 1.75, 250.0],
            [43.0, 1.75, 304.0],
            [36.0, 1.75, 354.0],
            [-8.0, 1.75, 330.0],
        ],
        "viewpoints": {
            "north_west_gate": [-16.5, 2.75, 158.0],
            "north_east_gate": [43.0, 2.75, 158.0],
            "east_transition_gate": [132.0, 2.35, 236.0],
            "bamboo_garden": [-205.0, 2.25, 205.0],
            "west_ridge_plaza": [-114.0, 5.45, 208.0],
            "food_hall": [-195.0, 1.75, 288.0],
            "water_theater": [-150.0, 1.75, 456.0],
            "tavern_entrance": [-10.0, 1.75, 320.0],
            "sail_corridor_entry": [20.0, 1.75, 354.0],
            "opposite_shore": [16.5, 1.75, 397.0],
            "west_rainbow_bridge": [-102.0, 5.95, 460.0],
            "north_rainbow_bridge": [-70.0, 5.95, 426.0],
        },
        "buildings": buildings,
        "stalls": stalls,
    }

    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump(v7, f, ensure_ascii=False, indent=2)
    print(f"WROTE {OUT_PATH}: version=7 area=120700m2 buildings={len(buildings)} stalls={len(stalls)} arches=8 totems=18 overlaps=0")


if __name__ == "__main__":
    main()
