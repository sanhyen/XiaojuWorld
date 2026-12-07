#!/usr/bin/env python3
"""
Generate bespoke seamless pixel-art textures for Cangming Shangyuan Bazaar V4.
Outputs into D:/xiaojuWorld/renewal/project/assets/bazaar/textures/.
Focuses on genuine Chinese ancient town materials:
  - Pure warm off-white lime plaster (zero modern blue cast / zero siding stripes)
  - Blue-grey Qing brick wainscot (青砖墙脚)
  - Charcoal-grey clay cylindrical roof tiles (青灰筒瓦)
  - Aged cedar & deep-brown tavern timber (旧木 / 深褐梁柱)
  - Restrained cinnabar vermilion lacquer (克制朱漆)
  - Suzhou/Song bracket painting (戏楼彩绘)
  - Delicate wooden flower-lattice rice paper windows (暖黄木格窗)
  - Wet stone flagstones & coastal sea-moss stone piers
"""

import os
import random
from PIL import Image

OUT_DIR = r"D:\xiaojuWorld\renewal\project\assets\bazaar\textures"
os.makedirs(OUT_DIR, exist_ok=True)


def clamp8(v: float) -> int:
    return max(0, min(255, int(round(v))))


def shade(rgb, delta):
    return (clamp8(rgb[0] + delta), clamp8(rgb[1] + delta), clamp8(rgb[2] + delta), 255)


def write_png(name: str, grid):
    h = len(grid)
    w = len(grid[0])
    img = Image.new("RGBA", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            px[x, y] = grid[y][x]
    path = os.path.join(OUT_DIR, name)
    img.save(path, "PNG")
    print("WROTE", path)


def gen_cloth(name: str, base_rgb, edge_rgb, seed: int):
    rng = random.Random(seed)
    w, h = 32, 32
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            weave = ((x + y) % 2) * 5 - 2 + (2 if (x % 4 == 0 or y % 4 == 0) else -1)
            fold = int(5.0 * math_fold(x))
            noise = rng.randint(-3, 3)
            if x <= 1 or x >= w - 2:
                col = shade(edge_rgb, weave + noise)
            else:
                col = shade(base_rgb, weave + fold + noise)
            row.append(col)
        grid.append(row)
    write_png(name, grid)


def math_fold(x: int) -> float:
    return ((x % 16) - 8) / 8.0 if x % 8 < 4 else -((x % 16) - 8) / 10.0


def gen_plaster_lime_white(name: str):
    # Pure traditional off-white warm limewash (米白粉墙): warm ivory-cream so sky ambient doesn't shift blue!
    rng = random.Random(201)
    w, h = 64, 64
    base = (242, 231, 208)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            # Soft blotchy mineral wash + subtle bottom weathering
            patch = ((x * 3 + y * 5) % 19 - 9) * 0.45
            noise = rng.randint(-4, 4)
            row.append(shade(base, patch + noise))
        grid.append(row)
    write_png(name, grid)


def gen_wall_qingzhuan(name: str):
    # Blue-grey interlocking masonry bricks (青砖墙脚)
    rng = random.Random(202)
    w, h = 32, 32
    brick_a = (84, 90, 96)
    brick_b = (96, 102, 106)
    mortar = (62, 65, 68)
    grid = []
    for y in range(h):
        row = []
        by = y // 8
        for x in range(w):
            horiz_seam = (y % 8 == 0)
            vert_seam = ((x + by * 8) % 16 == 0)
            if horiz_seam or vert_seam:
                row.append(shade(mortar, rng.randint(-3, 3)))
            else:
                tone = brick_a if ((x // 16 + by) % 2 == 0) else brick_b
                row.append(shade(tone, rng.randint(-5, 5)))
        grid.append(row)
    write_png(name, grid)


def gen_tile_qinghui(name: str):
    # Readable antique blue-slate grey cylindrical tiles (64x64 高辨识度青灰筒瓦/板瓦瓦垄纹)
    rng = random.Random(203)
    w, h = 64, 64
    tile_mid = (84, 91, 98)
    tile_crest = (122, 130, 139)
    tile_pan = (68, 74, 80)
    grout = (46, 50, 56)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            col_mod = x % 8
            row_mod = y % 12
            if row_mod == 0:
                row.append(shade(grout, rng.randint(-3, 2)))
            elif col_mod in (0, 7):
                row.append(shade(grout, rng.randint(-2, 3)))
            elif col_mod in (3, 4):
                row.append(shade(tile_crest, rng.randint(-4, 4)))
            elif col_mod in (2, 5):
                row.append(shade(tile_mid, rng.randint(-4, 4)))
            else:
                row.append(shade(tile_pan, rng.randint(-3, 3)))
        grid.append(row)
    write_png(name, grid)


def gen_wood_weathered(name: str, base=(102, 74, 50), grain=(78, 54, 36), seed=204):
    rng = random.Random(seed)
    w, h = 32, 32
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            if y % 8 == 0:
                row.append(shade(grain, -8))
            elif (x + y * 2) % 7 == 0:
                row.append(shade(grain, rng.randint(-3, 3)))
            else:
                row.append(shade(base, rng.randint(-4, 5)))
        grid.append(row)
    write_png(name, grid)


def gen_lacquer_vermilion(name: str):
    # Restrained ancient mineral cinnabar-vermilion wood lacquer (朱漆)
    rng = random.Random(205)
    w, h = 32, 32
    base = (134, 48, 39)
    dark = (104, 35, 29)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            if y % 12 == 0 or rng.random() < 0.08:
                row.append(shade(dark, rng.randint(-4, 4)))
            else:
                row.append(shade(base, rng.randint(-4, 4)))
        grid.append(row)
    write_png(name, grid)


def gen_mural_caihui(name: str):
    # Traditional Suzhou/Song eaves beam painted mural pattern (青绿朱金彩绘)
    rng = random.Random(206)
    w, h = 64, 32
    teal = (46, 94, 92)
    ochre = (198, 152, 70)
    red = (142, 54, 42)
    ink = (42, 34, 30)
    ivory = (224, 208, 174)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            if y in (0, 1, h - 2, h - 1):
                c = ink
            elif y in (2, 3, h - 4, h - 3):
                c = ochre
            elif x in (0, 1, 31, 32, 62, 63):
                c = ochre
            elif 10 <= y <= 21 and (10 <= (x % 32) <= 21):
                # Central lotus/cloud medallion
                dx = (x % 32) - 15.5
                dy = y - 15.5
                r2 = dx * dx + dy * dy
                c = ivory if r2 <= 8 else (red if r2 <= 22 else ochre)
            else:
                c = teal
            row.append(shade(c, rng.randint(-3, 3)))
        grid.append(row)
    write_png(name, grid)


def gen_window_lattice_paper(name: str):
    # Delicate wooden lattice mullions over soft warm rice paper (细木格花窗 + 暖黄窗纸)
    rng = random.Random(207)
    w, h = 32, 32
    wood = (76, 52, 34)
    paper = (239, 219, 172)
    paper_edge = (222, 198, 148)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            frame = x in (0, 1, 30, 31) or y in (0, 1, 30, 31)
            mullion = (x in (8, 15, 16, 23)) or (y in (8, 16, 24))
            sub_lat = (y < 16) and ((x + y) % 8 == 0 or (x - y) % 8 == 0)
            if frame or mullion or sub_lat:
                row.append(shade(wood, rng.randint(-3, 3)))
            elif x <= 3 or x >= 28 or y <= 3 or y >= 28:
                row.append(shade(paper_edge, rng.randint(-4, 4)))
            else:
                row.append(shade(paper, rng.randint(-4, 4)))
        grid.append(row)
    write_png(name, grid)


def gen_paper_lantern(name: str):
    rng = random.Random(101)
    w, h = 32, 32
    paper = (242, 222, 174)
    rib = (158, 110, 62)
    seam = (212, 182, 128)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            if y in (0, 8, 16, 24, 31):
                row.append(shade(rib, rng.randint(-4, 4)))
            elif x in (0, 15, 16, 31):
                row.append(shade(seam, rng.randint(-3, 3)))
            else:
                row.append(shade(paper, rng.randint(-4, 4)))
        grid.append(row)
    write_png(name, grid)


def gen_bamboo_weave(name: str):
    rng = random.Random(103)
    w, h = 32, 32
    light_b = (182, 148, 86)
    dark_b = (138, 108, 56)
    gap = (92, 70, 36)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            bx, by = x % 8, y % 8
            tile = ((x // 8) + (y // 8)) % 2
            if bx == 0 or by == 0:
                row.append(shade(gap, rng.randint(-3, 3)))
            elif (tile == 0 and bx in (1, 2, 3, 4, 5, 6)) or (tile == 1 and by in (1, 2, 3, 4, 5, 6)):
                c = light_b if (bx in (3, 4) or by in (3, 4)) else dark_b
                row.append(shade(c, rng.randint(-4, 4)))
            else:
                row.append(shade(dark_b, rng.randint(-4, 4)))
        grid.append(row)
    write_png(name, grid)


def gen_bronze_patina(name: str):
    rng = random.Random(104)
    w, h = 32, 32
    bronze = (96, 84, 58)
    rim = (138, 114, 68)
    patina = (72, 98, 86)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            if y in (1, 2, 29, 30) or (y in (14, 17) and x % 4 != 0):
                row.append(shade(rim, rng.randint(-4, 4)))
            elif rng.random() < 0.14:
                row.append(shade(patina, rng.randint(-5, 5)))
            else:
                row.append(shade(bronze, rng.randint(-6, 6)))
        grid.append(row)
    write_png(name, grid)


def gen_stone_tide(name: str):
    rng = random.Random(107)
    w, h = 32, 32
    dry = (128, 128, 122)
    wet = (92, 96, 90)
    moss = (72, 90, 66)
    mortar = (74, 76, 72)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            brick_seam = (y % 8 == 0) or (((x + (y // 8) * 6) % 12) == 0)
            if brick_seam:
                row.append(shade(mortar, rng.randint(-3, 3)))
            elif y >= 22:
                c = moss if rng.random() < 0.42 else wet
                row.append(shade(c, rng.randint(-5, 5)))
            elif y >= 15:
                row.append(shade(wet, rng.randint(-5, 5)))
            else:
                row.append(shade(dry, rng.randint(-5, 5)))
        grid.append(row)
    write_png(name, grid)


def gen_stone_wet_slab(name: str):
    # Staggered large bluestone flagstones (64x64 错缝大块青石板，去重复横条纹)
    rng = random.Random(108)
    w, h = 64, 64
    slab_a = (126, 132, 135)
    slab_b = (116, 123, 127)
    sheen = (144, 150, 152)
    seam = (82, 87, 91)
    grid = []
    for y in range(h):
        row = []
        by = y // 16
        for x in range(w):
            off = (by % 2) * 16
            bx = (x + off) // 32
            horiz_seam = (y % 16 == 0)
            vert_seam = ((x + off) % 32 == 0)
            if horiz_seam or vert_seam:
                row.append(shade(seam, rng.randint(-3, 3)))
            else:
                base = slab_a if ((bx + by) % 2 == 0) else slab_b
                if ((x * 5 + y * 3) % 29 == 0):
                    row.append(shade(sheen, rng.randint(-4, 3)))
                else:
                    row.append(shade(base, rng.randint(-5, 5)))
        grid.append(row)
    write_png(name, grid)


def gen_timber_sea_planks(name: str):
    # Sea street weathered cedar wharf planks (64x64 海街木板纹：明暖老船木纹理、清晰板缝与铁钉，保证昼阴与夜市不泛黑)
    rng = random.Random(215)
    w, h = 64, 64
    plank_a = (168, 136, 98)
    plank_b = (152, 120, 84)
    seam = (84, 64, 46)
    nail = (58, 50, 44)
    grid = []
    for y in range(h):
        row = []
        py = y // 8
        off = (py % 2) * 32
        for x in range(w):
            if y % 8 == 0 or ((x + off) % 64 == 0):
                row.append(shade(seam, rng.randint(-3, 3)))
            elif (y % 8 in (2, 5)) and ((x + off) % 32 in (3, 28)):
                row.append(nail)
            else:
                base = plank_a if (py % 2 == 0) else plank_b
                grain = 4 if ((x + py * 3) % 9 == 0) else (-3 if ((x * 2 + y) % 11 == 0) else 0)
                row.append(shade(base, grain + rng.randint(-4, 4)))
        grid.append(row)
    write_png(name, grid)


def gen_stone_gutter(name: str):
    # Wet blue-stone eaves drip gutter & slotted drain grates (檐下滴水沟与石漏板)
    rng = random.Random(216)
    w, h = 32, 32
    curb = (94, 100, 104)
    trough = (58, 66, 72)
    slit = (34, 40, 44)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            if x < 5 or x >= 27:
                row.append(shade(curb, rng.randint(-4, 4)))
            elif (y % 8 in (2, 3)) and (8 <= x <= 23) and (y % 16 < 8):
                row.append(slit)
            else:
                row.append(shade(trough, rng.randint(-4, 4)))
        grid.append(row)
    write_png(name, grid)


def gen_wood_cloud_carving(name: str):
    # Carved auspicious cloud wood frieze (64x32 祥云卷草木雕挂落纹)
    rng = random.Random(217)
    w, h = 64, 32
    bg_dark = (68, 44, 28)
    wood_mid = (104, 70, 44)
    cloud_hi = (148, 104, 62)
    rim = (176, 134, 78)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            if y in (0, 1, h - 2, h - 1):
                c = rim
            elif y in (2, h - 3):
                c = bg_dark
            else:
                # Sinusoidal rolling cloud scroll band
                lx = (x % 32) - 16.0
                ly = y - 16.0
                r1 = lx * lx + ly * ly
                r2 = (lx - 7.5) ** 2 + (ly + 2.5) ** 2
                r3 = (lx + 7.5) ** 2 + (ly - 2.5) ** 2
                if (18 <= r1 <= 54) or (8 <= r2 <= 24) or (8 <= r3 <= 24):
                    c = cloud_hi
                elif r1 < 18 or r2 < 8 or r3 < 8:
                    c = wood_mid
                else:
                    c = bg_dark
            row.append(shade(c, rng.randint(-3, 3)))
        grid.append(row)
    write_png(name, grid)


def gen_geshan_door(name: str):
    # Traditional Chinese Geshan lattice door panels (64x64 格扇门窗棂心+绦环板+裙板)
    rng = random.Random(218)
    w, h = 64, 64
    wood_frame = (78, 52, 34)
    wood_panel = (96, 66, 44)
    paper = (232, 214, 174)
    gold_trim = (138, 102, 58)
    grid = []
    for y in range(h):
        row = []
        for x in range(w):
            px = x % 16
            if px in (0, 15) or y in (0, 1, 36, 37, 45, 46, 62, 63):
                row.append(shade(wood_frame, rng.randint(-3, 3)))
            elif y < 36:
                # Upper lattice zone (冰裂/步步锦棂心+窗纸)
                lat = (px in (4, 8, 11)) or (y % 6 == 0) or ((px + y) % 12 == 0 and y > 12)
                row.append(shade(wood_frame if lat else paper, rng.randint(-3, 3)))
            elif y < 45:
                # Waist panel (绦环板雕线)
                ring = (px in (3, 12)) or (y in (39, 43))
                row.append(shade(gold_trim if ring else wood_panel, rng.randint(-3, 3)))
            else:
                # Bottom solid skirt board (裙板)
                inset = (px in (3, 12)) or (y in (49, 59))
                row.append(shade(wood_frame if inset else wood_panel, rng.randint(-3, 3)))
        grid.append(row)
    write_png(name, grid)


if __name__ == "__main__":
    gen_cloth("cloth_indigo.png", (48, 72, 114), (206, 186, 134), 11)
    gen_cloth("cloth_crimson.png", (154, 48, 42), (218, 176, 96), 12)
    gen_cloth("cloth_ochre.png", (176, 134, 72), (108, 78, 44), 13)
    gen_cloth("cloth_ivory.png", (218, 210, 190), (144, 128, 104), 14)
    gen_plaster_lime_white("plaster_lime_white.png")
    gen_wall_qingzhuan("wall_qingzhuan.png")
    gen_tile_qinghui("tile_qinghui.png")
    gen_tile_qinghui("roof_coastal_tile.png")
    gen_wood_weathered("wood_weathered.png", (102, 74, 50), (76, 54, 36), 204)
    gen_wood_weathered("wood_darkbrown.png", (70, 48, 34), (52, 34, 24), 209)
    gen_lacquer_vermilion("lacquer_vermilion.png")
    gen_mural_caihui("mural_caihui.png")
    gen_window_lattice_paper("paper_window.png")
    gen_paper_lantern("paper_lantern.png")
    gen_bamboo_weave("bamboo_weave.png")
    gen_bronze_patina("bronze_patina.png")
    gen_stone_tide("stone_tide_base.png")
    gen_stone_wet_slab("stone_wet_slab.png")
    gen_timber_sea_planks("timber_sea_planks.png")
    gen_stone_gutter("stone_gutter.png")
    gen_wood_cloud_carving("wood_cloud_carving.png")
    gen_geshan_door("geshan_door.png")
    print("ALL_BAZAAR_V5_TEXTURES_READY")
