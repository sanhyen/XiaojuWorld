#!/usr/bin/env bash
# 不可见探针运行器
#
# 目的：跑验收/截图时不在用户屏幕上弹窗口。
#   - 用不带控制台的 Godot 可执行文件 → 没有黑框
#   - --position -6000,-6000 → 渲染窗口在屏幕外
#   - --offscreen（用户参数）→ 运行时再设 NO_FOCUS + 无边框兜底
#
# 输出：探针自己的结果文件在 user:// 下；引擎 print 在 user://logs/godot.log
#
# 用法：
#   bash renewal/tools/probe.sh --renewal-probe=shot "--shot=...;out=user://x.png"
#   bash renewal/tools/probe.sh --headless --renewal-probe=themeaabb

set -u

ROOT="D:/xiaojuWorld/renewal"
GODOT_DIR="/d/Godot_v4.7.2-stable_win64.exe"
GODOT_NOCON="$GODOT_DIR/Godot_v4.7.2-stable_win64.exe"
export APPDATA="$ROOT/work/testprofile"

HEADLESS=0
ARGS=()
ENGINE_ARGS=()
PACKED=0
RUNTIME=""
PATH_ARGS=(--path .)
PROJECT="$ROOT/project"
for a in "$@"; do
	if [ "$a" = "--headless" ]; then
		HEADLESS=1
	elif [[ "$a" == --probe-pack=* ]]; then
		ENGINE_ARGS+=(--main-pack "${a#--probe-pack=}")
		PACKED=1
	elif [[ "$a" == --probe-profile=* ]]; then
		export APPDATA="${a#--probe-profile=}"
	elif [[ "$a" == --probe-project=* ]]; then
		PROJECT="${a#--probe-project=}"
	elif [[ "$a" == --probe-exe=* ]]; then
		GODOT_NOCON="${a#--probe-exe=}"
	elif [[ "$a" == --probe-runtime=* ]]; then
		RUNTIME="${a#--probe-runtime=}"
		GODOT_NOCON="$RUNTIME/XiaojuWorld.exe"
		PATH_ARGS=()
	elif [[ "$a" == --probe-frames=* ]]; then
		ENGINE_ARGS+=(--quit-after "${a#--probe-frames=}")
	elif [[ "$a" == --probe-script=* ]]; then
		ENGINE_ARGS+=(--script "${a#--probe-script=}")
	elif [ "$a" = "--probe-check" ]; then
		ENGINE_ARGS+=(--check-only)
	else
		ARGS+=("$a")
	fi
done

cd "$PROJECT" || exit 1
if [ "$PACKED" = "1" ]; then
	# 隔离源码目录，避免缺失资源从工程文件系统补读而造成假通过。
	mkdir -p "$ROOT/work/pack_probe_empty"
	cd "$ROOT/work/pack_probe_empty" || exit 1
fi
if [ -n "$RUNTIME" ]; then
	cd "$RUNTIME" || exit 1
fi

if [ "$HEADLESS" = "1" ]; then
	exec "$GODOT_NOCON" --headless --audio-driver Dummy "${PATH_ARGS[@]}" "${ENGINE_ARGS[@]}" -- "${ARGS[@]}"
else
	exec "$GODOT_NOCON" --audio-driver Dummy "${PATH_ARGS[@]}" "${ENGINE_ARGS[@]}" --resolution 1280x720 --position -6000,-6000 -- "${ARGS[@]}" --offscreen
fi
