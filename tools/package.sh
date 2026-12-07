#!/usr/bin/env bash
# 构建独立运行包：原版 EXE + 新 PCK + 隔离存档 + 个人媒体副本
set -euo pipefail
ROOT="D:/xiaojuWorld"
REL="$ROOT/renewal"
SRC_PKG="$ROOT/builds/皇家精工全图0160b"
OUT="$REL/dist/皇家精工全图0170"
GODOT="/d/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"

echo "[1/5] 打包 PCK"
rm -f "$REL/dist/XiaojuWorld.pck"
"$GODOT" --headless --path "$REL/project" --script "res://../tools/build_pck.gd" -- \
  "$REL/project" "$REL/dist/XiaojuWorld.pck" \
  "res://project.binary=$REL/project/_project.binary.bak" > "$REL/work/pack.log" 2>&1
tail -2 "$REL/work/pack.log"

echo "[2/5] 准备输出目录"
if [ -d "$OUT" ]; then
  mv "$OUT" "${OUT}_prev"
  echo "旧目录已改名为 _prev"
fi
mkdir -p "$OUT"

echo "[3/5] 复制 EXE 与 PCK"
cp "$SRC_PKG/XiaojuWorld.exe" "$OUT/XiaojuWorld.exe"
cp "$REL/dist/XiaojuWorld.pck" "$OUT/XiaojuWorld.pck"

echo "[4/5] 复制个人资料（只读副本，不改动原件）"
cp -r "$SRC_PKG/userdata" "$OUT/userdata"
cp -r "$SRC_PKG/UserMedia" "$OUT/UserMedia"

echo "[5/5] 写入启动脚本与说明"
cp "$REL/tools/启动皇家精工0170.cmd" "$OUT/启动皇家精工.cmd"
cp "$REL/tools/启动皇家精工0170.ps1" "$OUT/启动皇家精工.ps1"
cp "$REL/tools/先读我_游览说明_0170.md" "$OUT/先读我_游览说明.md"
ls -la "$OUT"
