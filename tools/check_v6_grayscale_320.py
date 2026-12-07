import json
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

SHOT_DIR = Path(r"D:\xiaojuWorld\renewal\evidence\shots\v6_chaobu")
OUT_IMG = SHOT_DIR / "fig05_grayscale_320px_audit.png"
OUT_JSON = SHOT_DIR / "grayscale_320_metrics.json"

PANELS = [
    ("01_view1_wharf_first_sight_day.png", "① 码头初见望潮酒楼 (日)"),
    ("02_view2_tavern_entrance_operating.png", "② 酒楼门外2m见戏台 (暮)"),
    ("03_view3_alley_exit_main_sail_night.png", "③ 灯坊出巷仰见主帆 (夜)"),
    ("04_view4_tavern_2f_lookback_pier_night.png", "④ 二层回望放灯埠 (夜)"),
    ("05_view5_opposite_shore_dusk.png", "⑤ 对岸亲水全景 (黄昏)"),
    ("05b_view5_opposite_shore_night.png", "⑤b 对岸亲水全景 (星夜)"),
    ("04a_lookback_a_tavern_2f_to_wharf_day.png", "回望A 酒楼二层认码头 (日)"),
    ("05c_lookback_b_tavern_window_from_shore.png", "回望B 对岸寻二层坐窗 (暮)"),
    ("07_baixi_street_balls_day.png", "百戏场街口见彩球 (日)"),
    ("06a_triptych_tavern_day_nosign.png", "三联无匾① 望潮酒楼 (12m)"),
    ("06b_triptych_cloth_day_nosign.png", "三联无匾② 云锦布庄 (12m)"),
    ("06c_triptych_lantern_day_nosign.png", "三联无匾③ 流光灯坊 (12m)"),
]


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


def analyze_gray(im: Image.Image) -> dict:
    px = list(im.getdata())
    n = max(1, len(px))
    px_sorted = sorted(px)
    mean_v = sum(px) / n
    var_v = sum((v - mean_v) ** 2 for v in px) / n
    std_v = var_v ** 0.5
    p5 = px_sorted[int(0.05 * (n - 1))]
    p50 = px_sorted[int(0.50 * (n - 1))]
    p95 = px_sorted[int(0.95 * (n - 1))]
    white_clip = sum(1 for v in px if v >= 245) / n
    black_crush = sum(1 for v in px if v <= 12) / n
    return {
        "width": im.width,
        "height": im.height,
        "mean": round(mean_v, 1),
        "std": round(std_v, 1),
        "p5": p5,
        "p50": p50,
        "p95": p95,
        "white_clip_ratio": round(white_clip, 4),
        "black_crush_ratio": round(black_crush, 4),
    }


def main():
    cols = 3
    rows = (len(PANELS) + cols - 1) // cols
    cell_w = 320
    cell_h = 180
    pad_x = 18
    pad_y = 38
    margin = 20
    title_h = 48

    canvas_w = margin * 2 + cols * cell_w + (cols - 1) * pad_x
    canvas_h = margin * 2 + title_h + rows * (cell_h + pad_y)
    canvas = Image.new("RGB", (canvas_w, canvas_h), (28, 30, 34))
    draw = ImageDraw.Draw(canvas)
    f_title = load_font(20)
    f_label = load_font(13)
    f_stat = load_font(11)

    draw.text(
        (margin, margin),
        "沧溟古坊市《潮埠入夜》V6 — 320px 灰度明暗层次与主体聚焦抽检",
        fill=(235, 238, 242),
        font=f_title,
    )

    results = {}
    for idx, (fname, label) in enumerate(PANELS):
        r = idx // cols
        c = idx % cols
        x0 = margin + c * (cell_w + pad_x)
        y0 = margin + title_h + r * (cell_h + pad_y)
        src = SHOT_DIR / fname
        if not src.exists():
            draw.rectangle([x0, y0, x0 + cell_w, y0 + cell_h], outline=(180, 60, 60), width=2)
            draw.text((x0 + 8, y0 + 8), f"MISSING: {fname}", fill=(240, 100, 100), font=f_label)
            results[fname] = {"missing": True}
            continue
        im = Image.open(src).convert("L")
        new_h = max(1, int(round(im.height * (cell_w / im.width))))
        im320 = im.resize((cell_w, new_h), Image.Resampling.LANCZOS)
        stats = analyze_gray(im320)
        results[fname] = stats

        # Paste onto canvas
        canvas.paste(im320.convert("RGB"), (x0, y0))
        draw.rectangle([x0, y0, x0 + cell_w - 1, y0 + new_h - 1], outline=(90, 95, 105), width=1)
        draw.text((x0, y0 + new_h + 3), label, fill=(230, 232, 236), font=f_label)
        stat_str = f"μ={stats['mean']} σ={stats['std']} P5-95={stats['p5']}-{stats['p95']} W≥245:{stats['white_clip_ratio']*100:.1f}%"
        draw.text((x0, y0 + new_h + 20), stat_str, fill=(165, 175, 190), font=f_stat)

    canvas.save(OUT_IMG)
    OUT_JSON.write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"SAVED {OUT_IMG} ({canvas_w}x{canvas_h}) and {OUT_JSON}")


if __name__ == "__main__":
    main()
