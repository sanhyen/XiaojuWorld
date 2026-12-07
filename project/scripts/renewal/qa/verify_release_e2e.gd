extends SceneTree
## Opaque-Box E2E Test & Offscreen Screenshot Verification Harness
## Covers xiaojuWorld Renewal Formal Release (0170 Update: R1–R5 + Safety) across Tiers 1–4.
##
## Usage (via D:\xiaojuWorld\renewal\tools\probe.sh):
##   Syntax check:
##     bash D:/xiaojuWorld/renewal/tools/probe.sh --headless --probe-check --probe-profile=D:/xiaojuWorld/renewal/work/probe_e2e --probe-script=res://scripts/renewal/qa/verify_release_e2e.gd
##   Self-check:
##     bash D:/xiaojuWorld/renewal/tools/probe.sh --headless --probe-profile=D:/xiaojuWorld/renewal/work/probe_e2e --probe-script=res://scripts/renewal/qa/verify_release_e2e.gd -- --self-check
##   Baseline run:
##     bash D:/xiaojuWorld/renewal/tools/probe.sh --headless --probe-profile=D:/xiaojuWorld/renewal/work/probe_e2e --probe-script=res://scripts/renewal/qa/verify_release_e2e.gd -- --mode=baseline --tier=all --skip-shots --out-dir=D:/xiaojuWorld/renewal/work/probe_e2e/out
##   Strict offscreen + 26 screenshots:
##     bash D:/xiaojuWorld/renewal/tools/probe.sh --probe-pack=D:/xiaojuWorld/renewal/dist/皇家精工全图0170/XiaojuWorld.pck --probe-profile=D:/xiaojuWorld/renewal/work/probe_e2e_pck --probe-script=res://scripts/renewal/qa/verify_release_e2e.gd -- --mode=strict --tier=all --out-dir=D:/xiaojuWorld/renewal/work/probe_e2e_pck/out --shot-dir=D:/xiaojuWorld/renewal/evidence/shots/release_e2e

const HelperR12 = preload("res://scripts/renewal/qa/verify_release_r1_r2.gd")
const HelperR3 = preload("res://scripts/renewal/qa/verify_release_r3.gd")
const HelperR4 = preload("res://scripts/renewal/qa/verify_release_r4.gd")
const HelperR5 = preload("res://scripts/renewal/qa/verify_release_r5.gd")
const HelperT34 = preload("res://scripts/renewal/qa/verify_release_t3_t4.gd")

const DEFAULT_OUT_DIR := "D:/xiaojuWorld/renewal/work/probe_e2e/out"
const DEFAULT_SHOT_DIR := "D:/xiaojuWorld/renewal/evidence/shots/release_e2e"
const DEFAULT_PROJECT_ROOT := "D:/xiaojuWorld/renewal"

var _tiers: Array[int] = [1, 2, 3, 4]
var _reqs: Array[String] = ["R1", "R2", "R3", "R4", "R5", "Safety"]
var _mode: String = "strict" # "baseline" | "strict"
var _self_check: bool = false
var _out_dir: String = DEFAULT_OUT_DIR
var _shot_dir: String = DEFAULT_SHOT_DIR
var _skip_shots: bool = false
var _timeout_sec: float = 720.0
var _project_root: String = DEFAULT_PROJECT_ROOT

var _start_msec: int = 0
var _timed_out: bool = false
var _boot_ok: bool = false
var _godot_log_path: String = ""
var _log_start_offset: int = 0

var _checks: Array[Dictionary] = []
var _shots: Array[Dictionary] = []
var _shot_errors: Array[String] = []
var _logs: Array[String] = []

var _baseline_hashes: Dictionary = {}
var _main: Node = null
var _layer: Node = null
var _world: Node = null
var _stream: Node = null
var _player: CharacterBody3D = null
var _last_prepared_pos: Vector3 = Vector3(1e9, 0.0, 1e9)


func _initialize() -> void:
	_start_msec = Time.get_ticks_msec()
	_parse_args()
	DirAccess.make_dir_recursive_absolute(_out_dir)
	if not _skip_shots and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(_shot_dir)

	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_position(Vector2i(-6000, -6000))
		DisplayServer.window_set_size(Vector2i(1600, 900))

	_godot_log_path = ProjectSettings.globalize_path("user://logs/godot.log")
	if FileAccess.file_exists(_godot_log_path):
		var lf := FileAccess.open(_godot_log_path, FileAccess.READ)
		if lf != null:
			_log_start_offset = lf.get_length()
			lf.close()

	var wd_sec := minf(_timeout_sec, 15.0) if _self_check else _timeout_sec
	create_timer(wd_sec).timeout.connect(_on_watchdog_timeout)
	call_deferred("_start")


func _on_watchdog_timeout() -> void:
	if _timed_out:
		return
	_timed_out = true
	log_msg("E2E_WATCHDOG_TIMEOUT after %.1fs" % _timeout_sec)
	record_check("HARNESS-TIMEOUT", "Safety", 1, false, {
		"timeout_sec": _timeout_sec,
		"elapsed_s": float(Time.get_ticks_msec() - _start_msec) / 1000.0,
	}, false, 0)
	_save_reports(3)
	quit(3)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--self-check":
			_self_check = true
		elif a == "--skip-shots":
			_skip_shots = true
		elif a.begins_with("--mode="):
			var m := a.substr(7).strip_edges().to_lower()
			if m == "baseline" or m == "strict":
				_mode = m
		elif a.begins_with("--tier=") or a.begins_with("--tiers="):
			var raw := a.substr(7) if a.begins_with("--tier=") else a.substr(8)
			_tiers = _parse_tiers(raw)
		elif a.begins_with("--req=") or a.begins_with("--features="):
			var raw_r := a.substr(6) if a.begins_with("--req=") else a.substr(11)
			_reqs = _parse_reqs(raw_r)
		elif a.begins_with("--out-dir="):
			_out_dir = a.substr(10).replace("\\", "/").trim_suffix("/")
		elif a.begins_with("--shot-dir="):
			_shot_dir = a.substr(11).replace("\\", "/").trim_suffix("/")
		elif a.begins_with("--timeout="):
			_timeout_sec = maxf(30.0, float(a.substr(10)))
		elif a.begins_with("--project-root="):
			_project_root = a.substr(15).replace("\\", "/").trim_suffix("/")


func _parse_tiers(raw: String) -> Array[int]:
	var s := raw.strip_edges().to_lower()
	if s == "all" or s.is_empty():
		return [1, 2, 3, 4]
	var out: Array[int] = []
	for tok in s.split(",", false):
		var t := int(tok.strip_edges())
		if t >= 1 and t <= 4 and not out.has(t):
			out.append(t)
	return out if not out.is_empty() else [1, 2, 3, 4]


func _parse_reqs(raw: String) -> Array[String]:
	var s := raw.strip_edges()
	if s.to_lower() == "all" or s.is_empty():
		return ["R1", "R2", "R3", "R4", "R5", "Safety"]
	var out: Array[String] = []
	for tok in s.split(",", false):
		var t := tok.strip_edges()
		if t.to_lower() == "safety":
			t = "Safety"
		else:
			t = t.to_upper()
		if not t.is_empty() and not out.has(t):
			out.append(t)
	return out if not out.is_empty() else ["R1", "R2", "R3", "R4", "R5", "Safety"]


func tier_enabled(t: int) -> bool:
	return _tiers.has(t)


func req_enabled(r: String) -> bool:
	return _reqs.has(r)


func get_mode() -> String:
	return _mode


func get_project_root() -> String:
	return _project_root


func get_shot_dir() -> String:
	return _shot_dir


func get_out_dir() -> String:
	return _out_dir


func get_skip_shots() -> bool:
	return _skip_shots


func get_baseline_hashes() -> Dictionary:
	return _baseline_hashes


func get_main() -> Node:
	return _main


func find_layer() -> Node:
	return _layer


func get_world() -> Node:
	return _world


func get_stream() -> Node:
	return _stream


func find_player() -> CharacterBody3D:
	return _player


func log_msg(msg: String) -> void:
	print(msg)
	_logs.append(msg)


func record_check(id: String, req: String, tier: int, ok: bool, detail: Dictionary = {}, pre_impl_expected: bool = false, elapsed_ms: int = 0) -> void:
	var status := "PASS"
	if not ok:
		if _mode == "baseline" and pre_impl_expected:
			status = "EXPECTED_FAIL_PRE_IMPL"
		else:
			status = "FAIL"
	var row := {
		"id": id,
		"req": req,
		"tier": tier,
		"status": status,
		"detail": detail,
		"elapsed_ms": elapsed_ms,
	}
	_checks.append(row)
	log_msg("  [%s] %s (%s/T%d, %dms) %s" % [status, id, req, tier, elapsed_ms, JSON.stringify(detail)])


func record_shot_skip(id: String, req: String, tier: int, filename: String) -> void:
	var row := {
		"id": id,
		"req": req,
		"tier": tier,
		"status": "SKIP_HEADLESS_SHOT",
		"detail": {"file": filename, "reason": "headless_or_skip_shots"},
		"elapsed_ms": 0,
	}
	_checks.append(row)
	log_msg("  [SKIP_HEADLESS_SHOT] %s file=%s" % [id, filename])


func _start() -> void:
	if _self_check:
		_run_self_check()
		return
	await _run_e2e()


func _new_helper(scr: Variant) -> Variant:
	if scr is GDScript and (scr as GDScript).can_instantiate():
		return (scr as GDScript).new()
	return null


func _run_self_check() -> void:
	log_msg("=== VERIFY_RELEASE_E2E SELF-CHECK ===")
	var h12: Variant = _new_helper(HelperR12)
	var h3: Variant = _new_helper(HelperR3)
	var h4: Variant = _new_helper(HelperR4)
	var h5: Variant = _new_helper(HelperR5)
	var ht34: Variant = _new_helper(HelperT34)
	var helpers_ok := (h12 != null and h3 != null and h4 != null and h5 != null and ht34 != null)
	record_check("SELF-01_helpers_instantiated", "Safety", 1, helpers_ok, {
		"r1_r2": h12 != null,
		"r3": h3 != null,
		"r4": h4 != null,
		"r5": h5 != null,
		"t3_t4": ht34 != null,
	}, false, 0)

	var m12: Array = h12.call("get_manifest") if h12 != null else []
	var m3: Array = h3.call("get_manifest") if h3 != null else []
	var m4: Array = h4.call("get_manifest") if h4 != null else []
	var m5: Array = h5.call("get_manifest") if h5 != null else []
	var mt34: Array = ht34.call("get_manifest") if ht34 != null else []
	var all_m: Array = []
	all_m.append_array(m12)
	all_m.append_array(m3)
	all_m.append_array(m4)
	all_m.append_array(m5)
	all_m.append_array(mt34)

	var tier_counts := {1: 0, 2: 0, 3: 0, 4: 0}
	var req_counts := {}
	var dup_ids := {}
	var seen_ids := {}
	for item in all_m:
		var cid := str(item.get("id", ""))
		if seen_ids.has(cid):
			dup_ids[cid] = true
		seen_ids[cid] = true
		var t := int(item.get("tier", 0))
		tier_counts[t] = int(tier_counts.get(t, 0)) + 1
		var rq := str(item.get("req", ""))
		req_counts[rq] = int(req_counts.get(rq, 0)) + 1

	var registry_ok := (
		int(tier_counts.get(1, 0)) >= 42
		and int(tier_counts.get(2, 0)) >= 37
		and int(tier_counts.get(3, 0)) == 16
		and int(tier_counts.get(4, 0)) == 8
		and dup_ids.is_empty()
	)
	record_check("SELF-02_registry_coverage", "Safety", 1, registry_ok, {
		"tier_counts": tier_counts,
		"req_counts": req_counts,
		"total_registered": all_m.size(),
		"duplicates": dup_ids.keys(),
	}, false, 0)

	var shot_list: Array = ht34.call("get_shot_manifest") if ht34 != null else []
	record_check("SELF-03_shot_manifest_26", "Safety", 1, shot_list.size() == 26, {
		"shot_count": shot_list.size(),
	}, false, 0)

	var safety_counts := collect_safety_snapshot(_project_root, false)
	var counts_ok := (
		int(safety_counts.get("gdc_count", 0)) == 162
		and int(safety_counts.get("remap_count", 0)) == 162
		and int(safety_counts.get("userdata_count", 0)) == 190
		and int(safety_counts.get("usermedia_count", 0)) == 3
	)
	record_check("SELF-04_safety_baseline_counts", "Safety", 1, counts_ok, safety_counts, false, 0)

	var log_errs := scan_godot_log_errors()
	record_check("SELF-05_zero_godot_log_errors", "Safety", 1, log_errs.is_empty(), {
		"error_count": log_errs.size(),
		"errors": log_errs.slice(0, 5),
	}, false, 0)

	var exit_code := _compute_exit_code(log_errs)
	_save_reports(exit_code)
	quit(exit_code)


func _run_e2e() -> void:
	log_msg("=== VERIFY_RELEASE_E2E START (mode=%s tiers=%s reqs=%s headless=%s) ===" % [
		_mode, str(_tiers), str(_reqs), str(DisplayServer.get_name() == "headless")
	])

	# Snapshot immutable safety baselines BEFORE running any test logic
	_baseline_hashes = collect_safety_snapshot(_project_root, true)

	var packed := ResourceLoader.load("res://scenes/world/main.tscn") as PackedScene
	if packed == null:
		record_check("HARNESS-BOOT-SCENE", "Safety", 1, false, {"error": "Failed to load res://scenes/world/main.tscn"}, false, 0)
		_save_reports(2)
		quit(2)
		return

	_main = packed.instantiate()
	root.add_child(_main)

	for _w in range(240):
		await process_frame
		_layer = _main.find_child("RenewalLayer", true, false)
		if _layer != null and _layer.get("stream") != null and _layer.get("world") != null:
			break

	if _layer == null:
		record_check("HARNESS-BOOT-LAYER", "Safety", 1, false, {"error": "RenewalLayer missing after 240 frames"}, false, 0)
		_save_reports(2)
		quit(2)
		return

	if _main.has_method("start_game"):
		await _main.call("start_game", false)
	for _i in range(45):
		await process_frame

	_player = _layer.get("player") as CharacterBody3D
	_world = _layer.get("world") as Node
	_stream = _layer.get("stream") as Node
	if _player == null or _world == null or _stream == null:
		record_check("HARNESS-BOOT-REFS", "Safety", 1, false, {
			"player": _player != null,
			"world": _world != null,
			"stream": _stream != null,
		}, false, 0)
		_save_reports(2)
		quit(2)
		return

	var deadline := Time.get_ticks_msec() + 90000
	while not bool(_player.get("enabled")) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not bool(_player.get("enabled")):
		record_check("HARNESS-BOOT-PLAYER", "Safety", 1, false, {
			"error": "player.enabled stayed false after 90s",
		}, false, Time.get_ticks_msec() - _start_msec)
		_save_reports(2)
		quit(2)
		return

	var atm: Node = _layer.get("restyle_atmosphere") as Node
	if atm != null and atm.has_method("apply_preset"):
		atm.call("apply_preset", 0, false)
		await wait_frames(6)

	_boot_ok = true
	record_check("HARNESS-BOOT-READY", "Safety", 1, true, {
		"spawn": str(_player.global_position),
		"renderer": RenderingServer.get_current_rendering_method(),
	}, false, Time.get_ticks_msec() - _start_msec)

	var h12: Variant = _new_helper(HelperR12)
	var h3: Variant = _new_helper(HelperR3)
	var h4: Variant = _new_helper(HelperR4)
	var h5: Variant = _new_helper(HelperR5)
	var ht34: Variant = _new_helper(HelperT34)
	if h12 == null or h3 == null or h4 == null or h5 == null or ht34 == null:
		record_check("HARNESS-HELPER-COMPILE", "Safety", 1, false, {
			"r1_r2": h12 != null,
			"r3": h3 != null,
			"r4": h4 != null,
			"r5": h5 != null,
			"t3_t4": ht34 != null,
		}, false, 0)
		_save_reports(2)
		quit(2)
		return

	# Tier 1 & Tier 2 by requirement
	if (tier_enabled(1) or tier_enabled(2)) and (req_enabled("R1") or req_enabled("R2")):
		await h12.run(self)
		reset_player_state()

	if (tier_enabled(1) or tier_enabled(2)) and req_enabled("R3"):
		await h3.run(self)
		reset_player_state()

	if (tier_enabled(1) or tier_enabled(2)) and req_enabled("R4"):
		await h4.run(self)
		reset_player_state()

	if (tier_enabled(1) or tier_enabled(2)) and (req_enabled("R5") or req_enabled("Safety")):
		await h5.run(self)
		reset_player_state()

	# Tier 3 & Tier 4 (Pairwise + Walkthroughs + 26 Offscreen Screenshots)
	if tier_enabled(3) or tier_enabled(4):
		await ht34.run(self)
		reset_player_state()

	# Final godot.log error scan
	var log_errs := scan_godot_log_errors()
	record_check("SAF-T1-04_godot_log_zero_errors", "Safety", 1, log_errs.is_empty(), {
		"error_count": log_errs.size(),
		"errors": log_errs.slice(0, 8),
	}, false, 0)

	var exit_code := _compute_exit_code(log_errs)
	_save_reports(exit_code)
	log_msg("VERIFY_RELEASE_E2E_COMPLETE exit_code=%d checks=%d shots=%d shot_errors=%d" % [
		exit_code, _checks.size(), _shots.size(), _shot_errors.size()
	])
	quit(exit_code)


func _compute_exit_code(log_errs: Array[String]) -> int:
	if _timed_out:
		return 3
	if not log_errs.is_empty():
		return 2
	for c in _checks:
		if str(c.get("status", "")) == "FAIL":
			return 1
	if not _shot_errors.is_empty():
		return 1
	return 0


func _save_reports(exit_code: int) -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var counts := {"PASS": 0, "FAIL": 0, "EXPECTED_FAIL_PRE_IMPL": 0, "SKIP_HEADLESS_SHOT": 0}
	var by_req := {}
	for c in _checks:
		var st := str(c.get("status", "FAIL"))
		counts[st] = int(counts.get(st, 0)) + 1
		var rq := str(c.get("req", "Unknown"))
		if not by_req.has(rq):
			by_req[rq] = {"PASS": 0, "FAIL": 0, "EXPECTED_FAIL_PRE_IMPL": 0, "SKIP_HEADLESS_SHOT": 0}
		by_req[rq][st] = int(by_req[rq].get(st, 0)) + 1

	var elapsed_s := float(Time.get_ticks_msec() - _start_msec) / 1000.0
	var report := {
		"mode": _mode,
		"self_check": _self_check,
		"tiers": _tiers,
		"reqs": _reqs,
		"headless": DisplayServer.get_name() == "headless",
		"exit_code": exit_code,
		"elapsed_s": snappedf(elapsed_s, 0.01),
		"counts": counts,
		"by_req": by_req,
		"shots_count": _shots.size(),
		"shots": _shots,
		"shot_errors": _shot_errors,
		"godot_log_path": _godot_log_path,
		"checks": _checks,
	}
	var json_path := _out_dir + "/e2e_report.json"
	var jf := FileAccess.open(json_path, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(report, "\t"))
		jf.close()

	var lines: Array[String] = []
	lines.append("=== xiaojuWorld Renewal E2E Report ===")
	lines.append("mode=%s tiers=%s reqs=%s exit_code=%d elapsed=%.2fs" % [_mode, str(_tiers), str(_reqs), exit_code, elapsed_s])
	lines.append("counts: PASS=%d FAIL=%d EXPECTED_FAIL_PRE_IMPL=%d SKIP_HEADLESS_SHOT=%d" % [
		int(counts["PASS"]), int(counts["FAIL"]), int(counts["EXPECTED_FAIL_PRE_IMPL"]), int(counts["SKIP_HEADLESS_SHOT"])
	])
	lines.append("shots=%d shot_errors=%d" % [_shots.size(), _shot_errors.size()])
	for r_key in by_req.keys():
		lines.append("  %s: %s" % [str(r_key), JSON.stringify(by_req[r_key])])
	for c in _checks:
		if str(c.get("status", "")) != "PASS":
			lines.append("  [%s] %s (%s/T%d): %s" % [
				str(c.get("status")), str(c.get("id")), str(c.get("req")), int(c.get("tier")), JSON.stringify(c.get("detail"))
			])
	var sum_path := _out_dir + "/e2e_summary.txt"
	var sf := FileAccess.open(sum_path, FileAccess.WRITE)
	if sf != null:
		sf.store_string("\n".join(lines) + "\n")
		sf.close()


# ---------------------------------------------------------------------------
# Shared Runtime, Input, Physics, Raycast, Screenshot & Safety Helpers
# ---------------------------------------------------------------------------

func wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func wait_physics(n: int) -> void:
	for _i in range(n):
		await physics_frame


func set_viewport_size(sz: Vector2i) -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(sz)
		await wait_frames(4)


func press_key(code: Key, down: bool, ui_push: bool = false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	if ui_push:
		root.push_input(ev, true)
	else:
		Input.parse_input_event(ev)


func tap_key(code: Key, ui_push: bool = true) -> void:
	press_key(code, true, ui_push)
	await process_frame
	await physics_frame
	press_key(code, false, ui_push)
	await process_frame


func release_all_keys() -> void:
	for code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_SHIFT, KEY_SPACE, KEY_E, KEY_T, KEY_Y, KEY_H, KEY_N, KEY_P, KEY_M, KEY_G, KEY_J, KEY_B, KEY_TAB, KEY_ESCAPE]:
		press_key(code, false, false)


func safe_teleport(pos: Vector3) -> void:
	if _layer != null and _layer.has_method("teleport"):
		_layer.call("teleport", pos)
	elif _player != null:
		_player.global_position = pos
		_player.velocity = Vector3.ZERO
	if _player != null:
		_player.reset_physics_interpolation()
	if _layer != null and _layer.get("safety") != null and _layer.get("safety").has_method("on_post_travel"):
		_layer.get("safety").call("on_post_travel", pos)


func reset_player_state() -> void:
	release_all_keys()
	if _layer == null or _player == null:
		return
	var pc: Variant = _layer.get("photo_camera")
	if is_instance_valid(pc) and pc.has_method("is_viewfinder_active") and bool(pc.call("is_viewfinder_active")):
		pc.call("set_viewfinder_active", false)
	var sui: Variant = _layer.get("story_ui")
	if is_instance_valid(sui):
		if sui.has_method("is_dialogue_visible") and bool(sui.call("is_dialogue_visible")):
			sui.call("close_dialogue")
		if sui.has_method("is_journal_open") and bool(sui.call("is_journal_open")) and sui.has_method("_close_journal"):
			sui.call("_close_journal")
	var wmap: Variant = _layer.get("world_map_ui")
	if is_instance_valid(wmap) and wmap.has_method("is_open") and bool(wmap.call("is_open")) and wmap.has_method("close_map"):
		wmap.call("close_map")
	var gguide: Variant = _layer.get("gameplay_guide_ui")
	if is_instance_valid(gguide) and gguide.has_method("is_open") and bool(gguide.call("is_open")) and gguide.has_method("close_guide"):
		gguide.call("close_guide")
	var ov: Variant = _layer.get("overhead")
	if is_instance_valid(ov) and bool(ov.get("enabled")) and ov.has_method("set_enabled"):
		ov.call("set_enabled", false)
	var sky: Node = _layer.get("sky_expansion") as Node
	if sky != null:
		var g: Variant = sky.get("glider")
		if is_instance_valid(g) and g.has_method("is_active") and bool(g.call("is_active")):
			g.call("cancel_flight")
		var w: Variant = sky.get("whale")
		if is_instance_valid(w) and w.has_method("is_riding") and bool(w.call("is_riding")) and w.has_method("handle_ride_key"):
			w.call("handle_ride_key", KEY_ESCAPE)
		var f: Variant = sky.get("ferry")
		if is_instance_valid(f) and f.has_method("is_riding") and bool(f.call("is_riding")):
			f.call("exit_ferry")
	var travel: Node = _layer.get("travel_play") as Node
	if travel != null and bool(travel.get("in_flight")):
		travel.call("_end_flight", travel.get("flight_from"), true)
	var cruise: Node = _layer.get("river_cruise") as Node
	if cruise != null and bool(cruise.get("active")) and cruise.has_method("disembark"):
		cruise.call("disembark")
	if _main != null:
		for ui_key in ["modal", "menu"]:
			var ctrl: Variant = _main.get(ui_key)
			if ctrl is Control and (ctrl as Control).visible:
				(ctrl as Control).visible = false
	for ch in _layer.get_children():
		if ch != null and ch.has_method("close_modal"):
			ch.call("close_modal")
	if _player.has_meta("sky_lift_attached"):
		_player.remove_meta("sky_lift_attached")
	if _player.has_meta("sky_transport_active"):
		_player.remove_meta("sky_transport_active")
	if _player.has_meta("tower_elevator_active"):
		_player.remove_meta("tower_elevator_active")
	if _player.has_meta("river_cruise_active"):
		_player.remove_meta("river_cruise_active")
	_player.velocity = Vector3.ZERO
	_player.set("program_driven", false)
	_player.set("automated_motion", false)
	_player.set("enabled", true)
	_player.set("seated", false)
	_player.set_physics_process(true)


func prepare_region(pos: Vector3, teleport_first: bool = true, phys_frames: int = 10) -> void:
	release_all_keys()
	var same_zone := (
		_last_prepared_pos.distance_to(pos) <= 55.0
		and _stream != null
		and _stream.has_method("ready_near")
		and bool(_stream.call("ready_near", pos, 160.0))
	)
	if same_zone:
		if teleport_first:
			safe_teleport(pos)
		await wait_frames(2)
		_player.set("enabled", true)
		_player.set_physics_process(true)
		await wait_physics(mini(phys_frames, 4))
		return
	# Drain any pending shallow_rivers Cell_* nature adaptation before streaming old cells out
	var riv_pre: Node = _layer.get("rivers") as Node if _layer != null else null
	if riv_pre != null and _player != null and _player.global_position.distance_to(pos) > 80.0:
		for _np in range(8):
			var np_dict: Variant = riv_pre.get("_nature_pending")
			if not (np_dict is Dictionary) or (np_dict as Dictionary).is_empty():
				break
			await process_frame
	if teleport_first:
		safe_teleport(pos)
	if _world != null and _world.has_method("prepare_region"):
		_world.call("prepare_region", pos, 160.0)
	for i in range(48):
		if _stream != null and _stream.has_method("ready_near"):
			var ok := bool(_stream.call("ready_near", pos, 160.0))
			if i >= 4 and ok:
				break
		await process_frame
	for mod_name in ["coral_landscape", "island_arch_rebuild"]:
		var m: Variant = _layer.get(mod_name)
		if is_instance_valid(m) and (m as Object).has_method("_sync_cells"):
			(m as Object).call("_sync_cells")
	var ho: Node = _layer.get("hide_original") as Node
	if ho != null and ho.has_method("flush_near_budgeted"):
		ho.call("flush_near_budgeted", pos, 160.0, 8000)
	var src_node: Node = _layer.get("stream_roof_collisions") as Node
	if src_node != null and src_node.has_method("flush_now"):
		src_node.call("flush_now")
	var b4: Node = _layer.get("batch4_restyle") as Node
	if b4 != null and b4.has_method("flush_pending_cells"):
		b4.call("flush_pending_cells")
	var roads: Node = _layer.get("roads") as Node
	if roads != null and roads.has_method("flush_near_budgeted"):
		roads.call("flush_near_budgeted", pos, 160.0, 0)
	var riv: Node = _layer.get("rivers") as Node
	if riv != null and riv.has_method("flush_pending"):
		riv.call("flush_pending")
	if teleport_first:
		safe_teleport(pos)
	_last_prepared_pos = pos
	_player.set("enabled", true)
	_player.set_physics_process(true)
	await wait_physics(phys_frames)


func raycast(from_pos: Vector3, to_pos: Vector3, mask: int = 3, exclude_player: bool = true) -> Dictionary:
	if _player == null or _player.get_world_3d() == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(from_pos, to_pos, mask)
	if exclude_player:
		var excl: Array[RID] = []
		excl.append(_player.get_rid())
		q.exclude = excl
	return _player.get_world_3d().direct_space_state.intersect_ray(q)


func drop_and_stand_test(x: float, z: float, top_probe_y: float, floor_y: float, min_roof_y: float, phys_frames: int = 28) -> Dictionary:
	await prepare_region(Vector3(x, top_probe_y + 2.0, z), false, 6)
	var hit := raycast(Vector3(x, top_probe_y, z), Vector3(x, floor_y + 0.6, z), 3, true)
	if hit.is_empty():
		return {
			"ok": false,
			"reason": "ray_miss",
			"x": x,
			"z": z,
			"top_probe_y": top_probe_y,
			"floor_y": floor_y,
		}
	var hy := float((hit.position as Vector3).y)
	if hy < min_roof_y:
		return {
			"ok": false,
			"reason": "fell_through_to_interior_or_ground",
			"hit_y": snappedf(hy, 0.02),
			"min_roof_y": snappedf(min_roof_y, 0.02),
			"collider": str(hit.get("collider")),
		}
	var drop_pos := Vector3(x, hy + 0.85, z)
	safe_teleport(drop_pos)
	_player.set("enabled", true)
	_player.set_physics_process(true)
	await wait_physics(phys_frames)
	var end_y := _player.global_position.y
	var on_floor := _player.is_on_floor()
	var stood_ok := on_floor and end_y >= hy - 0.22 and end_y <= hy + 1.15
	return {
		"ok": stood_ok,
		"hit_y": snappedf(hy, 0.02),
		"end_y": snappedf(end_y, 0.02),
		"on_floor": on_floor,
		"collider": str((hit.collider as Node).name) if hit.get("collider") is Node else str(hit.get("collider")),
	}


func walk_toward(target: Vector3, max_sec: float, tol: float = 1.35, sprint: bool = true, stop_cond: Callable = Callable()) -> Dictionary:
	var start_pos := _player.global_position
	var deadline := Time.get_ticks_msec() + int(max_sec * 1000.0)
	var min_dist := Vector2(target.x - start_pos.x, target.z - start_pos.z).length()
	var stuck_ticks := 0
	var last_p := start_pos
	var stopped_by_cond := false
	press_key(KEY_W, true, false)
	if sprint:
		press_key(KEY_SHIFT, true, false)
	while Time.get_ticks_msec() < deadline:
		if stop_cond.is_valid() and bool(stop_cond.call()):
			stopped_by_cond = true
			break
		var p := _player.global_position
		var d2 := Vector2(target.x - p.x, target.z - p.z)
		var dist := d2.length()
		min_dist = minf(min_dist, dist)
		if dist <= tol:
			break
		_player.set("yaw", atan2(-d2.x, -d2.y))
		await physics_frame
		if _player.global_position.distance_to(last_p) < 0.012:
			stuck_ticks += 1
		else:
			stuck_ticks = 0
		last_p = _player.global_position
		if stuck_ticks > 65:
			break
	press_key(KEY_W, false, false)
	if sprint:
		press_key(KEY_SHIFT, false, false)
	await wait_physics(8)
	var end_p := _player.global_position
	var end_dist := Vector2(target.x - end_p.x, target.z - end_p.z).length()
	return {
		"reached": end_dist <= tol or stopped_by_cond,
		"end_dist_xz": snappedf(end_dist, 0.02),
		"min_dist_xz": snappedf(min_dist, 0.02),
		"end_y": snappedf(end_p.y, 0.02),
		"on_floor": _player.is_on_floor(),
		"stuck_ticks": stuck_ticks,
	}


func capture_shot(cam_pos: Vector3, look_target: Vector3, filename: String, fov: float = 64.0, hide_ui: bool = true) -> bool:
	if DisplayServer.get_name() == "headless" or _skip_shots:
		return true
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	var vis_restore: Array[CanvasItem] = []
	var cl_restore: Array[CanvasLayer] = []
	if hide_ui and _main != null:
		for key in ["menu", "hud", "ui"]:
			var n: Variant = _main.get(key)
			if n is CanvasItem and (n as CanvasItem).visible:
				vis_restore.append(n as CanvasItem)
				(n as CanvasItem).visible = false
		for root_n in [_layer, _world]:
			if root_n != null:
				for cl_v in root_n.find_children("*", "CanvasLayer", true, false):
					var cl := cl_v as CanvasLayer
					if cl != null and cl.visible and str(cl.name) != "LoadingCurtain":
						cl.visible = false
						cl_restore.append(cl)
				if _layer != null:
					for uik in ["story_ui", "compass_minimap", "world_map_ui", "gameplay_guide_ui", "hud_dock"]:
						var un: Variant = _layer.get(uik)
						if un is CanvasLayer and (un as CanvasLayer).visible:
							(un as CanvasLayer).visible = false
							cl_restore.append(un as CanvasLayer)

	var orig_cam := root.get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = fov
	cam.far = 2600.0
	root.add_child(cam)
	cam.make_current()
	cam.global_position = cam_pos
	var dir := look_target - cam_pos
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	cam.look_at(look_target, up)

	await wait_frames(6)
	await RenderingServer.frame_post_draw
	var ok := _save_viewport_png(filename)

	if is_instance_valid(orig_cam):
		orig_cam.make_current()
	cam.queue_free()
	for ci in vis_restore:
		if is_instance_valid(ci):
			ci.visible = true
	for cl in cl_restore:
		if is_instance_valid(cl):
			cl.visible = true
	return ok


func capture_current_view(filename: String) -> bool:
	if DisplayServer.get_name() == "headless" or _skip_shots:
		return true
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	await wait_frames(6)
	await RenderingServer.frame_post_draw
	return _save_viewport_png(filename)


func _save_viewport_png(filename: String) -> bool:
	var tex := root.get_texture()
	var img: Image = tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		_shot_errors.append(filename + ":empty_image")
		return false
	var path := _shot_dir + "/" + filename
	var err := img.save_png(path)
	if err != OK:
		_shot_errors.append("%s:save_err(%d)" % [filename, err])
		return false
	_shots.append({"file": filename, "path": path, "size": str(img.get_size())})
	log_msg("  [SHOT_OK] %s (%s) -> %s" % [filename, str(img.get_size()), path])
	return true


func scan_godot_log_errors() -> Array[String]:
	var errs: Array[String] = []
	if _godot_log_path.is_empty() or not FileAccess.file_exists(_godot_log_path):
		return errs
	var f := FileAccess.open(_godot_log_path, FileAccess.READ)
	if f == null:
		return errs
	var flen := f.get_length()
	if _log_start_offset > 0 and _log_start_offset <= flen:
		f.seek(_log_start_offset)
	var tail := f.get_as_text()
	f.close()
	for line in tail.split("\n", false):
		var s := line.strip_edges()
		if s.is_empty():
			continue
		if "SCRIPT ERROR:" in s or "ERROR:" in s or "Shader compilation failed" in s or "Compile Error" in s:
			errs.append(s)
	return errs


func collect_safety_snapshot(project_root: String, compute_hashes: bool) -> Dictionary:
	var scripts_dir := project_root + "/project/scripts"
	var userdata_dir := project_root + "/dist/皇家精工全图0170/userdata"
	var usermedia_dir := project_root + "/dist/皇家精工全图0170/UserMedia"

	var gdc_files: Array[String] = []
	var remap_files: Array[String] = []
	_walk_dir_files(scripts_dir, func(p: String) -> void:
		if p.ends_with(".gdc"):
			gdc_files.append(p)
		elif p.ends_with(".gd.remap"):
			remap_files.append(p)
	)
	var userdata_files: Array[String] = []
	_walk_dir_files(userdata_dir, func(p: String) -> void:
		userdata_files.append(p)
	)
	var usermedia_files: Array[String] = []
	_walk_dir_files(usermedia_dir, func(p: String) -> void:
		usermedia_files.append(p)
	)

	var hashes := {}
	if compute_hashes:
		for group_arr in [gdc_files, remap_files, userdata_files, usermedia_files]:
			for fp in group_arr:
				hashes[fp] = FileAccess.get_sha256(fp)

	return {
		"gdc_count": gdc_files.size(),
		"remap_count": remap_files.size(),
		"userdata_count": userdata_files.size(),
		"usermedia_count": usermedia_files.size(),
		"hashes": hashes,
	}


func _walk_dir_files(dir_path: String, cb: Callable) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			var full := dir_path + "/" + fn
			if da.current_is_dir():
				_walk_dir_files(full, cb)
			else:
				cb.call(full)
		fn = da.get_next()
	da.list_dir_end()
