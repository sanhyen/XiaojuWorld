"""
Cartographic Master Polish for Xiaoju World Atlas Basemaps (Day & Night, 2048x2048).

Takes raw Godot 3D orthographic renders + elevation_mask.png and transforms them into
seamless, publication-grade sea-chart aerial basemaps:
  - Eliminates all ocean chunk/plane seams using distance-field bathymetry
  - Paints lush turquoise coastal shelves, coral lagoon glow, sea-chart depth contours,
    and fine shoreline foam/gilded coastal outline
  - Enhances mainland & 云岫仙山 aerial terrain with subtle elevation hillshade relief
    and clean color grading (Mediterranean sea-breeze Day + Starlight Indigo Night)
  - Synthesizes warm golden architectural lantern pools on the Night basemap at key
    landmarks (海风站, 山海星轮, 珊瑚岛, 萤火森屿, 跨海长桥, 云岫仙山, 商店街, 星光广场)
"""

import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(r"D:\xiaojuWorld\renewal")
BAKE_DIR = Path(r"D:\xiaojuWorld\renewal\work\atlas_bake")
OUT_DIR = Path(r"D:\xiaojuWorld\renewal\project\data\renewal")
SIZE = 2048

# Warm golden lantern pools for Night basemap: (world_x, world_z, radius_m, intensity, color_rgb)
NIGHT_GLOWS = [
    # 海风站 · 一克拉星穹汐殿 (strong luminous crystal palace)
    (284.0, 240.0, 72.0, 0.95, (255, 214, 132)),
    (280.0, 235.0, 32.0, 1.00, (255, 240, 195)),
    # 潮汐海岸 & 花音商店街 & 沧溟古坊市 V7 全疆域星夜灯海
    (20.0, 220.0, 88.0, 0.72, (255, 205, 128)),
    (-12.0, 336.0, 85.0, 0.85, (255, 198, 124)),
    (-114.0, 208.0, 72.0, 0.76, (255, 202, 128)),
    (-202.0, 205.0, 56.0, 0.65, (220, 238, 155)),
    (-186.0, 312.0, 78.0, 0.82, (255, 206, 126)),
    (-150.0, 434.0, 82.0, 0.88, (255, 210, 134)),
    (-85.0, 440.0, 44.0, 0.58, (255, 204, 130)),
    (115.0, 265.0, 62.0, 0.58, (255, 206, 136)),
    # 山海星轮摩天轮
    (-420.0, 275.0, 78.0, 0.92, (255, 206, 122)),
    (-420.0, 275.0, 30.0, 0.95, (255, 238, 188)),
    # 东岬灯塔 & 光影艺文 & 声音与舞台
    (295.0, 340.0, 58.0, 0.72, (255, 222, 148)),
    (170.0, -45.0, 65.0, 0.55, (255, 205, 140)),
    (-195.0, 85.0, 65.0, 0.52, (255, 200, 145)),
    # 星海珊瑚岛玻璃海墅
    (252.0, 434.0, 66.0, 0.88, (255, 212, 136)),
    (252.0, 434.0, 28.0, 0.85, (150, 238, 232)),
    # 星夜萤火森屿北欧林屋与观星穹顶
    (-70.0, 482.0, 72.0, 0.86, (255, 212, 128)),
    (-59.0, 514.0, 42.0, 0.72, (165, 224, 255)),
    # 云岫跨海长桥灯廊
    (-520.0, 300.0, 42.0, 0.62, (255, 204, 126)),
    (-575.0, 300.0, 42.0, 0.64, (255, 204, 126)),
    (-630.0, 300.0, 44.0, 0.68, (255, 204, 126)),
    # 云岫仙山：仙泉叠池（青碧光）、山门、洗剑泉、栖霞主殿
    (-690.0, 355.0, 62.0, 0.68, (132, 240, 225)),
    (-765.0, 300.0, 58.0, 0.80, (255, 206, 128)),
    (-804.0, 272.0, 48.0, 0.72, (124, 236, 242)),
    (-856.0, 300.0, 78.0, 0.94, (255, 212, 130)),
    # 东崖唤鲸古钟 & 海镜鸟居
    (539.5, -272.5, 48.0, 0.70, (148, 216, 255)),
    (616.0, -345.0, 50.0, 0.74, (132, 218, 255)),
    # 星穹天海瞭望塔（200m 宏大地标灯塔）
    (10.0, -230.0, 92.0, 0.96, (255, 224, 144)),
    (10.0, -230.0, 38.0, 1.00, (255, 246, 208)),
    # 高源头游船码头
    (16.0, -618.0, 38.0, 0.68, (138, 232, 224)),
    (301.0, -392.0, 38.0, 0.68, (138, 232, 224)),
    # 海恩院 v15（20万㎡ 3.1倍巨园：118m 六层童话巨城、迎宾主街、五大主题区、水族廊、天象剧场与月牙度假湾）
    (568.0, 260.0, 96.0, 0.68, (150, 232, 255)),
    (568.0, 260.0, 44.0, 0.72, (255, 228, 152)),
    (416.0, 260.0, 48.0, 0.56, (255, 214, 134)),
    (464.0, 260.0, 56.0, 0.58, (255, 218, 140)),
    (476.0, 166.0, 52.0, 0.50, (255, 206, 152)),
    (662.0, 212.0, 58.0, 0.52, (148, 232, 250)),
    (536.0, 38.0, 62.0, 0.54, (172, 208, 255)),
    (494.0, 396.0, 58.0, 0.54, (120, 236, 248)),
    (586.0, 474.0, 52.0, 0.44, (132, 238, 234)),
    (646.0, 474.0, 44.0, 0.48, (132, 238, 234)),
    (526.0, 64.0, 42.0, 0.46, (255, 224, 150)),
    (525.0, 624.0, 58.0, 0.52, (255, 216, 138)),
    (600.0, 594.0, 62.0, 0.48, (255, 212, 136)),
    (718.0, 594.0, 38.0, 0.48, (162, 236, 252)),
    # 沧溟元宵古坊市 V5（中南海湾 40,320m² 陆60%海40% · 东西双街、五道横巷、东厢百工院、海北戏院酒楼与南海埠鱼灯）
    (-15.5, 195.0, 48.0, 0.85, (255, 206, 120)),
    (42.5, 195.0, 48.0, 0.85, (255, 206, 120)),
    (14.0, 255.0, 56.0, 0.88, (255, 212, 128)),
    (94.0, 215.0, 46.0, 0.72, (255, 198, 120)),
    (29.2, 322.0, 58.0, 0.94, (255, 208, 122)),
    (-15.5, 368.0, 50.0, 0.88, (255, 194, 114)),
    (42.5, 368.0, 50.0, 0.88, (255, 196, 116)),
    (14.0, 405.0, 54.0, 0.84, (255, 202, 122)),
]


def world_to_px(wx: float, wz: float, meta: dict) -> tuple[float, float]:
    u = (wx - meta["min_x"]) / meta["span"]
    v = (wz - meta["min_z"]) / meta["span"]
    return u * SIZE, v * SIZE


def build_distance_field(land_bool: np.ndarray) -> np.ndarray:
    """Fast approximate Euclidean distance transform (in pixels at 512px grid) using multi-scale blurs."""
    # Use PIL blur cascade on 512x512 grid to create silky smooth coastal bathymetry distance
    h, w = land_bool.shape
    mask_u8 = (land_bool.astype(np.uint8) * 255)
    im = Image.fromarray(mask_u8, mode="L")
    # Accumulate blurred fields at multiple radii to get an ultra-smooth organic bathymetry proxy
    radii = [3, 8, 18, 36, 72, 120]
    weights = [0.28, 0.24, 0.20, 0.14, 0.09, 0.05]
    acc = np.zeros((h, w), dtype=np.float32)
    for r, wt in zip(radii, weights):
        b = np.asarray(im.filter(ImageFilter.GaussianBlur(radius=r)), dtype=np.float32) / 255.0
        acc += b * wt
    # Also compute a clean narrow coastal ring field
    b_near = np.asarray(im.filter(ImageFilter.GaussianBlur(radius=4)), dtype=np.float32) / 255.0
    b_mid = np.asarray(im.filter(ImageFilter.GaussianBlur(radius=16)), dtype=np.float32) / 255.0
    return acc, b_near, b_mid


def compute_hillshade(elev_norm: np.ndarray, land_mask: np.ndarray) -> np.ndarray:
    """Subtle cartographic relief shading from elevation heightfield."""
    # Smooth slightly to remove 256->2048 stepping
    im_e = Image.fromarray(np.clip(elev_norm * 255.0, 0, 255).astype(np.uint8), mode="L")
    im_e = im_e.filter(ImageFilter.GaussianBlur(radius=4))
    e = np.asarray(im_e, dtype=np.float32) / 255.0 * 106.0
    gy, gx = np.gradient(e)
    # Northwest sunlit hillshade (azimuth 315 deg, elevation 52 deg)
    lx, ly, lz = -0.52, -0.52, 0.68
    nx, ny, nz = -gx * 1.45, -gy * 1.45, np.ones_like(gx)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    dot = (nx * lx + ny * ly + nz * lz) / nlen
    shade = np.clip((dot - 0.68) * 1.15, -0.22, 0.22)
    return shade * land_mask


def make_sea_pattern(size: int) -> np.ndarray:
    """Delicate diagonal wave shimmer + soft parchment-cartography micro grain."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    w1 = np.sin(xx * 0.045 + yy * 0.025 + np.sin(yy * 0.012) * 2.0) * 0.5 + 0.5
    w2 = np.sin(xx * 0.018 - yy * 0.032) * 0.5 + 0.5
    pat = (w1 * 0.6 + w2 * 0.4 - 0.5) * 0.032
    return pat


def add_night_lanterns(img_arr: np.ndarray, meta: dict) -> np.ndarray:
    """Add warm golden architectural light pools on the night basemap."""
    out = img_arr.copy()
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    px_per_m = SIZE / float(meta["span"])
    for wx, wz, rad_m, inten, col in NIGHT_GLOWS:
        cx, cy = world_to_px(wx, wz, meta)
        rad_px = rad_m * px_per_m
        # Bounding box slice for speed
        x0 = max(0, int(cx - rad_px * 1.35))
        x1 = min(SIZE, int(cx + rad_px * 1.35) + 1)
        y0 = max(0, int(cy - rad_px * 1.35))
        y1 = min(SIZE, int(cy + rad_px * 1.35) + 1)
        if x0 >= x1 or y0 >= y1:
            continue
        dx = (xx[y0:y1, x0:x1] - cx) / rad_px
        dy = (yy[y0:y1, x0:x1] - cy) / rad_px
        r2 = dx * dx + dy * dy
        glow = np.exp(-r2 * 2.6) * inten * 0.62 + np.exp(-r2 * 14.0) * inten * 0.42
        glow = np.clip(glow, 0.0, 1.0)[..., None]
        rgb = np.array(col, dtype=np.float32) / 255.0
        # Screen-like luminous blend
        patch = out[y0:y1, x0:x1]
        out[y0:y1, x0:x1] = np.clip(patch + rgb * glow * (1.0 - patch * 0.35), 0.0, 1.0)
    return out


def polish_basemaps() -> None:
    meta = json.loads((BAKE_DIR / "meta.json").read_text(encoding="utf-8"))
    day_im = Image.open(BAKE_DIR / "raw_day.png").convert("RGB").resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    night_im = Image.open(BAKE_DIR / "raw_night.png").convert("RGB").resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    mask_im = Image.open(BAKE_DIR / "elevation_mask.png").convert("RGBA")

    # Upscale elevation mask smoothly
    mask_512 = np.asarray(mask_im.resize((512, 512), Image.Resampling.BICUBIC), dtype=np.float32) / 255.0
    elev_2048 = np.asarray(mask_im.split()[0].resize((SIZE, SIZE), Image.Resampling.BICUBIC), dtype=np.float32) / 255.0
    fairy_2048 = np.asarray(mask_im.split()[1].resize((SIZE, SIZE), Image.Resampling.BICUBIC), dtype=np.float32) / 255.0
    land_a_2048 = np.asarray(mask_im.split()[3].resize((SIZE, SIZE), Image.Resampling.BICUBIC), dtype=np.float32) / 255.0

    # Protect cross-sea bridges, 3-island SeaWalk connectors, B01->Haien avenue & docks
    bm_im = Image.fromarray(np.zeros((512, 512), dtype=np.uint8), mode="L")
    draw = ImageDraw.Draw(bm_im)
    def w2s(wx: float, wz: float) -> tuple[float, float]:
        u = (wx - meta["min_x"]) / meta["span"]
        v = (wz - meta["min_z"]) / meta["span"]
        return u * 512.0, v * 512.0
    # Cross-sea bridge to 云岫仙山 (narrow crisp stone ribbon)
    draw.line([w2s(-660, 300), w2s(-440, 300)], fill=255, width=3)
    # All 3-island sea_walk connectors & Coral Island boardwalks from world_layout_bay_v1.json
    layout_p = ROOT / "project" / "data" / "world_layout_bay_v1.json"
    if layout_p.exists():
        try:
            bay_data = json.loads(layout_p.read_text(encoding="utf-8"))
            for rt in bay_data.get("sea_walk", {}).get("routes", []):
                pts = [w2s(float(p[0]), float(p[2])) for p in rt.get("points", []) if len(p) >= 3]
                if len(pts) >= 2:
                    draw.line(pts, fill=255, width=3)
            for rr in bay_data.get("roads", []):
                if str(rr.get("id", "")) in ("coast_east", "shore_walk_east"):
                    pts = [w2s(float(p[0]), float(p[2])) for p in rr.get("points", []) if len(p) >= 3]
                    if len(pts) >= 2:
                        draw.line(pts, fill=255, width=3)
        except Exception as exc:
            print("WARN sea_walk load:", exc)
    # Sea Torii pier
    draw.line([w2s(595, -345), w2s(620, -345)], fill=255, width=2)
    # Haien Park v16: B01->West Gate avenue, NW/N/SW gates, East Glass Pier & extended South Cruise Pier
    draw.line([w2s(294, 252), w2s(316, 257), w2s(392, 258.5), w2s(416, 260)], fill=255, width=3)
    draw.line([w2s(396, 120), w2s(384, 132), w2s(388, 160), w2s(407, 152), w2s(416, 152)], fill=255, width=2)
    draw.line([w2s(396, 120), w2s(396, 24), w2s(424, -20), w2s(468, -26), w2s(508, -12)], fill=255, width=2)
    draw.line([w2s(390, 357.4), w2s(408, 332), w2s(412, 372), w2s(418, 412), w2s(436, 396)], fill=255, width=3)
    draw.line([w2s(672, 588), w2s(724, 594)], fill=255, width=3)
    draw.ellipse([w2s(718, 588), w2s(730, 600)], fill=255)
    draw.line([w2s(525, 624), w2s(525, 670)], fill=255, width=3)
    # 云岫北桥 & 云岫南桥
    draw.line([w2s(-686, 394), w2s(-510, 414), w2s(-306, 462), w2s(-263.5, 502), w2s(-240.5, 502), w2s(-114, 496), w2s(-99.5, 465.8), w2s(-83, 472)], fill=255, width=3)
    draw.line([w2s(-707, 459), w2s(-518, 511), w2s(-290, 566), w2s(-104, 560), w2s(-82, 517)], fill=255, width=3)
    draw.line([w2s(-38, 509), w2s(-13, 515), w2s(65, 505), w2s(146, 470), w2s(204, 449)], fill=255, width=3)
    # 沧溟古坊市 V5 东西入海主街与五道横巷 + 海埠码头连线
    draw.line([w2s(-15.5, 156), w2s(-15.5, 411.37)], fill=255, width=4)
    draw.line([w2s(42.5, 156), w2s(42.5, 411.37)], fill=255, width=4)
    draw.line([w2s(-46.0, 409.5), w2s(-46.0, 417.5)], fill=255, width=2)
    draw.line([w2s(58.0, 409.5), w2s(58.0, 417.5)], fill=255, width=2)
    for cz in (201.0, 228.0, 278.0, 330.0, 371.5):
        draw.line([w2s(-15.5, cz), w2s(42.5, cz)], fill=255, width=2)
    bridge_2048 = np.asarray(bm_im.resize((SIZE, SIZE), Image.Resampling.BILINEAR), dtype=np.float32) / 255.0

    # Refresh Coral Island land mask from v13 expanded terrain profile (coral_island_terrain.gd)
    coral_512, coral_elev_512 = compute_coral_mask(meta, 512)
    coral_2048, coral_elev_2048 = compute_coral_mask(meta, SIZE)
    in_coral_512 = coral_in_box_mask(meta, 512)
    in_coral_2048 = coral_in_box_mask(meta, SIZE)
    mask_512_a = np.where(in_coral_512, coral_512, mask_512[..., 3])
    land_a_2048 = np.where(in_coral_2048, coral_2048, land_a_2048)
    elev_2048 = np.where(in_coral_2048 & (coral_2048 > 0.1), np.maximum(elev_2048, coral_elev_2048), elev_2048)

    # Merge Haien Park v15 reclaimed 3.1x SE peninsula footprint into both bathymetry (512) & final land alpha (2048)
    haien_512 = compute_haien_peninsula_mask(meta, 512)
    haien_2048 = compute_haien_peninsula_mask(meta, SIZE)
    mask_512_a = np.maximum(mask_512_a, haien_512)
    land_a_2048 = np.maximum(land_a_2048, haien_2048)

    # Merge Ancient Bazaar V5 (Central-South Bay 40,320 m2, 60% land / 40% sea pilings)
    bazaar_512 = compute_ancient_bazaar_mask(meta, 512)
    bazaar_2048 = compute_ancient_bazaar_mask(meta, SIZE)
    mask_512_a = np.maximum(mask_512_a, bazaar_512)
    land_a_2048 = np.maximum(land_a_2048, bazaar_2048)

    # Crisp land boolean at 512 for bathymetry distance field
    land_512 = (mask_512_a > 0.72) | (mask_512[..., 1] > 0.35)
    bathy_512, near_512, mid_512 = build_distance_field(land_512)
    bathy = np.asarray(Image.fromarray(np.clip(bathy_512 * 255, 0, 255).astype(np.uint8)).resize((SIZE, SIZE), Image.Resampling.BICUBIC), dtype=np.float32) / 255.0
    near_f = np.asarray(Image.fromarray(np.clip(near_512 * 255, 0, 255).astype(np.uint8)).resize((SIZE, SIZE), Image.Resampling.BICUBIC), dtype=np.float32) / 255.0
    mid_f = np.asarray(Image.fromarray(np.clip(mid_512 * 255, 0, 255).astype(np.uint8)).resize((SIZE, SIZE), Image.Resampling.BICUBIC), dtype=np.float32) / 255.0

    # Clean smooth land blend weight (1.0 on land/bridges, 0.0 on open ocean)
    land_w = np.clip((land_a_2048 - 0.56) / 0.24, 0.0, 1.0)
    land_w = np.maximum(land_w, np.clip(fairy_2048 * 1.4, 0.0, 1.0))
    land_w = np.maximum(land_w, np.clip(bridge_2048 * 1.2, 0.0, 1.0))
    land_w_im = Image.fromarray(np.clip(land_w * 255, 0, 255).astype(np.uint8), mode="L").filter(ImageFilter.GaussianBlur(radius=1.5))
    land_w = np.asarray(land_w_im, dtype=np.float32) / 255.0

    # Detect shoreline ring (right around land_w ~ 0.5)
    shore_ring = np.exp(-((land_w - 0.50) / 0.22) ** 2)
    shallow_shelf = np.clip(near_f * 1.45, 0.0, 1.0) * (1.0 - land_w)
    lagoon_halo = np.clip(mid_f * 1.35, 0.0, 1.0) * (1.0 - land_w)

    # Bathymetric delicate contour rings in ocean
    contours = np.zeros((SIZE, SIZE), dtype=np.float32)
    for lvl, width in [(0.74, 0.011), (0.54, 0.010), (0.36, 0.009), (0.20, 0.008), (0.09, 0.007)]:
        contours = np.maximum(contours, np.exp(-((bathy - lvl) / width) ** 2))
    contours *= (1.0 - land_w)

    # Subtle outer vignette for cartographic framing
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    nx = (xx / SIZE - 0.5) * 2.0
    ny = (yy / SIZE - 0.5) * 2.0
    rad_v = np.sqrt(nx * nx + ny * ny)
    outer_vig = np.clip((rad_v - 0.62) / 0.85, 0.0, 1.0)

    sea_pat = make_sea_pattern(SIZE)
    hillshade = compute_hillshade(elev_2048, land_w)

    # ==================== DAY BASEMAP ====================
    day_raw = np.asarray(day_im, dtype=np.float32) / 255.0
    # Slightly lift contrast & warm sunlight clarity on land
    day_land = np.clip((day_raw - 0.48) * 1.14 + 0.50, 0.0, 1.0)
    # Gentle warm saturation boost
    luma = day_land[..., 0] * 0.299 + day_land[..., 1] * 0.587 + day_land[..., 2] * 0.114
    day_land = np.clip(luma[..., None] + (day_land - luma[..., None]) * 1.24, 0.0, 1.0)
    # Apply subtle 3D hillshade relief
    day_land = np.clip(day_land * (1.0 + hillshade[..., None] * 0.95), 0.0, 1.0)
    # Slight warm sunlight tint
    day_land[..., 0] = np.clip(day_land[..., 0] * 1.03, 0.0, 1.0)
    day_land[..., 1] = np.clip(day_land[..., 1] * 1.01, 0.0, 1.0)

    # Seamless Mediterranean-海风 cartographic ocean
    deep_day = np.array([0.145, 0.365, 0.495], dtype=np.float32)
    mid_day = np.array([0.215, 0.505, 0.625], dtype=np.float32)
    shelf_day = np.array([0.365, 0.725, 0.755], dtype=np.float32)
    foam_day = np.array([0.88, 0.95, 0.94], dtype=np.float32)

    t_mid = np.clip(bathy * 1.35, 0.0, 1.0)[..., None]
    day_sea = deep_day * (1.0 - t_mid) + mid_day * t_mid
    day_sea = day_sea * (1.0 - lagoon_halo[..., None] * 0.52) + shelf_day * (lagoon_halo[..., None] * 0.52)
    day_sea = day_sea * (1.0 - shallow_shelf[..., None] * 0.58) + np.array([0.46, 0.80, 0.80], dtype=np.float32) * (shallow_shelf[..., None] * 0.58)
    day_sea = np.clip(day_sea + sea_pat[..., None] * 0.75, 0.0, 1.0)
    # Bathymetry rings + gentle outer deep-sea vignette
    day_sea = day_sea * (1.0 - contours[..., None] * 0.16) + np.array([0.74, 0.91, 0.93], dtype=np.float32) * (contours[..., None] * 0.16)
    day_sea = day_sea * (1.0 - outer_vig[..., None] * 0.24)

    day_final = day_sea * (1.0 - land_w[..., None]) + day_land * land_w[..., None]
    # Crisp luminous coastal shoreline highlight + warm-cream inner edge
    day_final = day_final * (1.0 - shore_ring[..., None] * 0.34) + foam_day * (shore_ring[..., None] * 0.34)
    day_final = np.clip(day_final, 0.0, 1.0)

    # ==================== NIGHT BASEMAP ====================
    # Derive night land from BOTH day_land (crisp detail & zero dark fog holes) + night_raw mood!
    night_raw = np.asarray(night_im, dtype=np.float32) / 255.0
    # Moonlit deep indigo-emerald grading from crisp day detail blended with actual night capture
    night_from_day = np.empty_like(day_land)
    night_from_day[..., 0] = day_land[..., 0] * 0.34 + 0.035
    night_from_day[..., 1] = day_land[..., 1] * 0.44 + 0.055
    night_from_day[..., 2] = day_land[..., 2] * 0.62 + 0.095
    night_land = np.clip(night_from_day * 0.68 + night_raw * 0.32 * 1.25, 0.0, 1.0)
    night_land = np.clip(night_land * (1.0 + hillshade[..., None] * 0.85), 0.0, 1.0)

    deep_night = np.array([0.048, 0.082, 0.148], dtype=np.float32)
    mid_night = np.array([0.075, 0.135, 0.228], dtype=np.float32)
    shelf_night = np.array([0.115, 0.255, 0.345], dtype=np.float32)
    rim_night = np.array([0.42, 0.72, 0.78], dtype=np.float32)

    night_sea = deep_night * (1.0 - t_mid) + mid_night * t_mid
    night_sea = night_sea * (1.0 - lagoon_halo[..., None] * 0.48) + shelf_night * (lagoon_halo[..., None] * 0.48)
    night_sea = night_sea * (1.0 - shallow_shelf[..., None] * 0.45) + np.array([0.16, 0.36, 0.44], dtype=np.float32) * (shallow_shelf[..., None] * 0.45)
    night_sea = np.clip(night_sea + sea_pat[..., None] * 0.35, 0.0, 1.0)
    # Delicate gold-silver bathymetry contours at night
    night_sea = night_sea * (1.0 - contours[..., None] * 0.18) + np.array([0.48, 0.62, 0.78], dtype=np.float32) * (contours[..., None] * 0.18)
    night_sea = night_sea * (1.0 - outer_vig[..., None] * 0.30)

    night_final = night_sea * (1.0 - land_w[..., None]) + night_land * land_w[..., None]
    night_final = night_final * (1.0 - shore_ring[..., None] * 0.24) + rim_night * (shore_ring[..., None] * 0.24)
    # Add warm golden architectural lantern glow pools!
    night_final = add_night_lanterns(night_final, meta)
    night_final = np.clip(night_final, 0.0, 1.0)

    _assert_no_inland_blue_voids(day_raw, day_final, night_final, meta)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    Image.fromarray((day_final * 255.0).astype(np.uint8), mode="RGB").save(OUT_DIR / "map_basemap_day.png", optimize=True)
    Image.fromarray((night_final * 255.0).astype(np.uint8), mode="RGB").save(OUT_DIR / "map_basemap_night.png", optimize=True)
    print("POLISHED BASEMAPS SAVED:", OUT_DIR / "map_basemap_day.png", OUT_DIR / "map_basemap_night.png")


def compute_haien_peninsula_mask(meta: dict, res: int) -> np.ndarray:
    """Analytic land alpha for Haien Park v15 3.1x reclaimed SE peninsula matching haien_terrain_and_paths.gd."""
    im = Image.fromarray(np.zeros((res, res), dtype=np.uint8), mode="L")
    dr = ImageDraw.Draw(im)
    min_x, min_z, span = float(meta["min_x"]), float(meta["min_z"]), float(meta["span"])

    def w2p(wx: float, wz: float) -> tuple[float, float]:
        return (wx - min_x) / span * res, (wz - min_z) / span * res

    # Outer reclaimed terrace perimeter (matches wall_runs + 4m coastal terrace rim, keeping SW channel open)
    poly_world = [
        (412.0, 236.0),
        (412.0, 104.0),
        (432.0, 56.0),
        (432.0, -16.0),
        (642.0, -16.0),
        (724.0, 78.0),
        (724.0, 318.0),
        (712.0, 414.0),
        (716.0, 516.0),
        (716.0, 598.0),
        (702.0, 634.0),
        (434.0, 632.0),
        (434.0, 516.0),
        (432.0, 334.0),
        (412.0, 282.0),
    ]
    dr.polygon([w2p(x, z) for x, z in poly_world], fill=255)
    # West Main Ticket Plaza forecourt & B01 avenue + external 5-gate coastal connectors
    dr.rectangle([w2p(396.0, 236.0), w2p(420.0, 284.0)], fill=255)
    pw = max(2, int(round(res / 256.0)))
    dr.line([w2p(294.0, 252.0), w2p(316.0, 257.0), w2p(392.0, 258.5), w2p(416.0, 260.0)], fill=255, width=pw + 1)
    dr.line([w2p(408.0, 332.0), w2p(400.0, 296.0), w2p(392.0, 256.0)], fill=255, width=pw)
    dr.line([w2p(396.0, 120.0), w2p(394.0, 188.0), w2p(392.0, 256.0)], fill=255, width=pw)
    dr.line([w2p(396.0, 120.0), w2p(398.0, 146.0), w2p(416.0, 152.0)], fill=255, width=pw)
    dr.line([w2p(396.0, 120.0), w2p(396.0, 24.0), w2p(424.0, -20.0), w2p(468.0, -26.0), w2p(508.0, -12.0)], fill=255, width=pw)
    dr.line([w2p(390.0, 357.4), w2p(408.0, 332.0), w2p(412.0, 372.0), w2p(418.0, 412.0), w2p(436.0, 396.0)], fill=255, width=pw)
    blur_r = 1.2 if res >= 1024 else 0.6
    im = im.filter(ImageFilter.GaussianBlur(radius=blur_r))
    return np.asarray(im, dtype=np.float32) / 255.0


def compute_ancient_bazaar_mask(meta: dict, res: int) -> np.ndarray:
    """Analytic land alpha for V7 Ancient Bazaar (120,700 m2 L-shaped coastal city + twin rainbow bridges)."""
    im = Image.fromarray(np.zeros((res, res), dtype=np.uint8), mode="L")
    dr = ImageDraw.Draw(im)
    min_x, min_z, span = float(meta["min_x"]), float(meta["min_z"]), float(meta["span"])

    def w2p(wx: float, wz: float) -> tuple[float, float]:
        return (wx - min_x) / span * res, (wz - min_z) / span * res

    # East Main Terraces + West Land Expansion (strictly stops at X >= -215)
    dr.rectangle([w2p(-215.0, 156.0), w2p(135.0, 286.0)], fill=255)
    dr.rectangle([w2p(-215.0, 286.0), w2p(80.0, 332.0)], fill=255)
    # East Wing Harbor Piers (keeping Harbor Basin & Sea Bridge Notch visible as water!)
    dr.rectangle([w2p(-55.0, 332.0), w2p(-38.0, 384.0)], fill=255)
    dr.rectangle([w2p(-42.0, 332.0), w2p(64.0, 358.0)], fill=255)
    dr.rectangle([w2p(58.0, 358.0), w2p(64.0, 392.0)], fill=255)
    dr.rectangle([w2p(4.0, 392.0), w2p(64.0, 402.0)], fill=255)
    # SW Food Wharf, Outer Breakwater, Moon Stage Island & Crescent Stands (strictly <= -100 south of Z=425)
    dr.rectangle([w2p(-252.0, 325.0), w2p(-155.0, 342.0)], fill=255)
    dr.rectangle([w2p(-110.0, 325.0), w2p(-55.0, 342.0)], fill=255)
    dr.rectangle([w2p(-264.0, 325.0), w2p(-248.0, 456.0)], fill=255)
    dr.rectangle([w2p(-178.0, 402.0), w2p(-122.0, 446.0)], fill=255)
    dr.rectangle([w2p(-248.0, 396.0), w2p(-176.0, 412.0)], fill=255)
    dr.rectangle([w2p(-124.0, 376.0), w2p(-55.0, 392.0)], fill=255)
    dr.rectangle([w2p(-248.0, 412.0), w2p(-194.0, 464.0)], fill=255)
    dr.rectangle([w2p(-248.0, 454.0), w2p(-104.0, 472.0)], fill=255)
    dr.rectangle([w2p(-262.0, 456.0), w2p(-242.0, 554.0)], fill=255)
    dr.rectangle([w2p(-242.0, 538.0), w2p(-106.0, 554.0)], fill=255)
    dr.rectangle([w2p(-122.0, 392.0), w2p(-104.0, 454.0)], fill=255)
    # Inner Harbor Notch & Cruise Aprons + Twin Rainbow Bridges
    dr.rectangle([w2p(8.0, 350.0), w2p(18.0, 358.0)], fill=0)
    pw = max(2, int(round(res / 260.0)))
    dr.line([w2p(-114.0, 456.0), w2p(-87.0, 464.0)], fill=255, width=pw + 2)
    dr.line([w2p(-78.0, 392.0), w2p(-60.0, 461.0)], fill=255, width=pw + 2)
    blur_r = 1.0 if res >= 1024 else 0.5
    im = im.filter(ImageFilter.GaussianBlur(radius=blur_r))
    return np.asarray(im, dtype=np.float32) / 255.0


def coral_in_box_mask(meta: dict, res: int) -> np.ndarray:
    min_x, span = float(meta["min_x"]), float(meta["span"])
    min_z = float(meta["min_z"])
    xs = min_x + (np.arange(res, dtype=np.float32) + 0.5) / res * span
    zs = min_z + (np.arange(res, dtype=np.float32) + 0.5) / res * span
    bx = (xs >= 145.0) & (xs <= 305.0)
    bz = (zs >= 395.0) & (zs <= 510.0)
    return bz[:, None] & bx[None, :]


def compute_coral_mask(meta: dict, res: int) -> tuple[np.ndarray, np.ndarray]:
    """Analytic Coral Island v13 land alpha & normalized elevation matching coral_island_terrain.gd."""
    min_x, span = float(meta["min_x"]), float(meta["span"])
    min_z = float(meta["min_z"])
    xs = min_x + (np.arange(res, dtype=np.float32) + 0.5) / res * span
    zs = min_z + (np.arange(res, dtype=np.float32) + 0.5) / res * span
    ix = np.where((xs >= 145.0) & (xs <= 305.0))[0]
    iz = np.where((zs >= 395.0) & (zs <= 510.0))[0]
    alpha = np.zeros((res, res), dtype=np.float32)
    elev = np.zeros((res, res), dtype=np.float32)
    if len(ix) == 0 or len(iz) == 0:
        return alpha, elev
    gx, gz = np.meshgrid(xs[ix], zs[iz])
    cx, cz = 225.0, 450.0
    ux, uz = (gx - cx) / 68.5, (gz - cz) / 43.5
    ang = np.arctan2(uz, ux)
    d_sb = np.arctan2(np.sin(ang - np.pi * 0.5), np.cos(ang - np.pi * 0.5))
    sb = np.exp(-((d_sb / 1.12) ** 2))
    hc = np.exp(-((d_sb / 0.24) ** 2))
    warp = (
        1.0 + 0.042 * np.cos(ang * 2.0) + 0.032 * np.sin(ang * 3.0 - 0.32)
        + 0.018 * np.cos(ang * 5.0 + 0.38) + 0.34 * sb - 0.04 * hc
    )
    radial = np.sqrt(ux * ux + uz * uz) / warp

    def smstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
        t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)

    rel_x, rel_z = gx - cx, gz - cz
    dunes = np.sin(rel_x * 0.09 + 0.3) * np.cos(rel_z * 0.11 - 0.2) * 0.22 + np.cos((rel_x - rel_z) * 0.16) * 0.10
    center_lift = 0.36 * (1.0 - smstep(0.0, 0.72, radial))
    terr = 1.08 + center_lift + dunes - 3.55 * smstep(0.66, 0.995, radial) - 2.25 * smstep(0.99, 1.18, radial)
    west_head = np.exp(-((gx - 163.0) / 10.5) ** 2 - ((gz - 443.0) / 7.5) ** 2)
    east_head = np.exp(-((gx - 284.0) / 10.0) ** 2 - ((gz - 447.0) / 8.0) ** 2)
    terr = terr + 1.18 * west_head + 1.10 * east_head
    for px_c, pz_c, rx_p, rz_p in [(170.5, 456.0, 6.8, 4.4), (276.0, 459.0, 7.4, 5.0)]:
        rr = np.sqrt(((gx - px_c) / rx_p) ** 2 + ((gz - pz_c) / rz_p) ** 2)
        terr = terr + (-2.56 - terr) * (1.0 - smstep(0.45, 1.20, rr))
    for px_c, pz_c, hw_p, hd_p, py_c in [(250.0, 424.0, 12.2, 9.6, 0.96), (193.0, 471.0, 12.6, 10.0, 0.96), (252.0, 470.0, 11.4, 11.4, 1.00)]:
        rm = np.maximum(np.abs(gx - px_c) / hw_p, np.abs(gz - pz_c) / hd_p)
        terr = terr + (py_c - terr) * (1.0 - smstep(0.76, 1.22, rm))
    chan_x = 1.0 - smstep(3.5, 11.5, np.abs(gx - 225.0))
    chan_z = smstep(460.0, 466.0, gz) * (1.0 - smstep(490.0, 504.0, gz))
    ramp_deck = (-2.65 - 0.25) * np.clip((gz - 462.0) / 14.0, 0.0, 1.0) + 0.25
    chan_mask = (gz >= 460.0) & (gz <= 504.0)
    terr = np.where(chan_mask, terr + (np.minimum(terr, ramp_deck - 0.35) - terr) * (chan_x * chan_z), terr)

    sub_alpha = np.clip((terr - (-0.45)) / 0.85, 0.0, 1.0)
    sub_alpha = np.where(radial > 1.15, 0.0, sub_alpha)
    sub_elev = np.clip((terr + 2.4) / 30.0, 0.0, 1.0)
    alpha[np.ix_(iz, ix)] = sub_alpha
    elev[np.ix_(iz, ix)] = sub_elev
    return alpha, elev


def _assert_no_inland_blue_voids(day_raw: np.ndarray, day_final: np.ndarray, night_final: np.ndarray, meta: dict) -> None:
    """CI gate: ensure mainland interior & castle core have no sky-void / missing-chunk blue patches."""
    h, w, _ = day_final.shape
    min_x = float(meta.get("min_x", -1020.0))
    max_x = float(meta.get("max_x", 740.0))
    min_z = float(meta.get("min_z", -860.0))
    max_z = float(meta.get("max_z", 900.0))

    def wx0(wx: float) -> int:
        return int(np.clip((wx - min_x) / (max_x - min_x) * w, 0, w - 1))

    def wz0(wz: float) -> int:
        return int(np.clip((wz - min_z) / (max_z - min_z) * h, 0, h - 1))

    # 1) Landlocked Castle & Central Mainland ROI [-260..40, -40..115] (south of North Creek z<=-45 and east of West River x<=-285)
    x0, x1 = wx0(-260.0), wx0(40.0)
    z0, z1 = wz0(-40.0), wz0(115.0)
    roi_day = day_final[z0:z1, x0:x1]
    roi_blue = (roi_day[..., 2] > roi_day[..., 0] + 0.25) & (roi_day[..., 2] > roi_day[..., 1] + 0.08)
    blue_cnt = int(roi_blue.sum())

    # 2) Raw sky-clear color leak [22/255, 151/255, 193/255] across entire mainland [-520..300, -520..220]
    mx0, mx1 = wx0(-520.0), wx0(300.0)
    mz0, mz1 = wz0(-520.0), wz0(220.0)
    mroi = day_raw[mz0:mz1, mx0:mx1]
    sky_rgb = np.array([22.0 / 255.0, 151.0 / 255.0, 193.0 / 255.0], dtype=np.float32)
    sky_void = np.all(np.abs(mroi - sky_rgb[None, None, :]) < 0.03, axis=-1)
    void_cnt = int(sky_void.sum())

    # 3) Night basemap pure black clear leak check in castle ROI
    roi_night = night_final[z0:z1, x0:x1]
    night_dark_void = int(np.all(roi_night < 0.03, axis=-1).sum())

    print(f"BASEMAP_CI_GATE castle_blue_px={blue_cnt} inland_sky_void_px={void_cnt} castle_black_px={night_dark_void}")
    if blue_cnt > 120 or void_cnt > 40 or night_dark_void > 80:
        raise RuntimeError(
            f"Basemap inland void CI gate failed: castle_blue={blue_cnt}, inland_sky_void={void_cnt}, castle_black={night_dark_void}"
        )


if __name__ == "__main__":
    polish_basemaps()
