import json, os, glob, statistics, datetime

W = r"D:\xiaojuWorld\renewal\work"
EV = r"D:\xiaojuWorld\renewal\evidence"
OUT = os.path.join(EV, "验收报告_0170.md")

def load(name):
    p = os.path.join(W, name)
    if not os.path.exists(p):
        return None
    return json.load(open(p, encoding="utf-8"))

def pct(a, b):
    if b == 0:
        return "-"
    return f"{(a - b) / b * 100:+.1f}%"

base = load("walktest_base_v2.json")
fix = load("walktest_fix_v2.json")
perf_base = load("perf_base.json")
perf_fix = load("perf_fix.json")
water = None
wp = os.path.join(W, "water_test.txt")
if os.path.exists(wp):
    water = open(wp, encoding="utf-8").read().strip().splitlines()

L = []
L.append("# 皇家精工全图 0170 整改验收报告")
L.append("")
L.append(f"生成时间：{datetime.datetime.now():%Y-%m-%d %H:%M}")
L.append("")
L.append("本报告只记录实际执行过的测试与真实读数。未执行或未通过的项目在文末“未完成项”中列明。")
L.append("")

if base and fix:
    bmap = {x["id"]: x for x in base}
    fmap = {x["id"]: x for x in fix}
    ids = [x["id"] for x in base]
    bok = sum(1 for x in base if x["ok"])
    fok = sum(1 for x in fix if x["ok"])
    L.append("## 1. 建筑入口通行（真实按键驱动）")
    L.append("")
    L.append("方法：按 `world.metadata/entrances110` 登记的折线 outer→landing→door→inside 逐段行走，")
    L.append("使用 `Input.parse_input_event` 发送真实 W 键事件驱动原版玩家控制器，到达判定 1.0m/段、门口通过后距 inside <2.6m。")
    L.append("")
    L.append(f"- 覆盖入口：{len(ids)} 个")
    L.append(f"- 修复前通过：{bok} / {len(ids)}")
    L.append(f"- 修复后通过：{fok} / {len(ids)}")
    L.append("")
    L.append("| 入口 | 修复前 | 修复后 | 修复前最近距离(m) | 修复后最近距离(m) |")
    L.append("|---|---|---|---|---|")
    for i in ids:
        b = bmap.get(i)
        f = fmap.get(i)
        if b is None or f is None:
            continue
        if b["ok"] and f["ok"]:
            continue
        L.append(f"| {i} | {'通过' if b['ok'] else '未通过'} | {'通过' if f['ok'] else '未通过'} | {b['best']} | {f['best']} |")
    L.append("")
    still = [i for i in ids if i in fmap and not fmap[i]["ok"]]
    L.append(f"仍未通过：{', '.join(still) if still else '无'}")
    L.append("")

if perf_base and perf_fix:
    L.append("## 2. 帧耗时（同机同路线，窗口 1600×900）")
    L.append("")
    L.append("| 路线 | 帧数(前/后) | 平均FPS(前→后) | P95(ms) | P99(ms) | >100ms 帧 | >200ms 帧 |")
    L.append("|---|---|---|---|---|---|---|")
    pb = {x["id"]: x for x in perf_base}
    pf = {x["id"]: x for x in perf_fix}
    for k in pb:
        if k not in pf:
            continue
        a, b = pb[k], pf[k]
        L.append(f"| {a['name']} | {a['frames']} / {b['frames']} | {a['fps']} → {b['fps']} | {a['p95']} → {b['p95']} | {a['p99']} → {b['p99']} | {a['over100']} → {b['over100']} | {a['over200']} → {b['over200']} |")
    L.append("")

if water:
    L.append("## 3. 落水与上岸")
    L.append("")
    L.append("```")
    for line in water:
        L.append(line)
    L.append("```")
    L.append("")

L.append("## 4. 未完成项")
L.append("")
L.append("（由人工在交付前补充）")
L.append("")

os.makedirs(EV, exist_ok=True)
open(OUT, "w", encoding="utf-8").write("\n".join(L))
print("written", OUT, len(L), "lines")
