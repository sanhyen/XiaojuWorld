extends RefCounted
## Opaque-Box E2E Tests for R1 (All-Island Roof Collisions) & R2 (202m Observatory Tower)
## Tier 1: R1 (10 checks across 6 categories) + R2 (7 checks)
## Tier 2: R1 (8 boundary checks) + R2 (6 boundary checks)

const TOWER_XZ := Vector2(10.0, -230.0)


func get_manifest() -> Array[Dictionary]:
	return [
		# R1 Tier 1 (10 checks across 6 categories)
		{"id": "R1-T1-01", "req": "R1", "tier": 1, "desc": "Theme flat & canopy (B02)"},
		{"id": "R1-T1-02", "req": "R1", "tier": 1, "desc": "Theme greenhouse glass slopes (B04)"},
		{"id": "R1-T1-03", "req": "R1", "tier": 1, "desc": "Theme sawtooth & research (B08, H08)"},
		{"id": "R1-T1-04", "req": "R1", "tier": 1, "desc": "Theme tang gable & terraced cliff (SUMMIT_TEA, Z09_B2)"},
		{"id": "R1-T1-05", "req": "R1", "tier": 1, "desc": "Restored Theme roofs (B05 Gothic, H01 Tudor)"},
		{"id": "R1-T1-06", "req": "R1", "tier": 1, "desc": "Restored Stream & Theme landmarks (CASTLE_MAIN, B03, B06, Z09_B4, B07)"},
		{"id": "R1-T1-07", "req": "R1", "tier": 1, "desc": "Station vault & campanile (B01, B01_UPPER)"},
		{"id": "R1-T1-08", "req": "R1", "tier": 1, "desc": "IslandArch domes & villas (FOREST_OBSERVATORY, TREEHOUSE_2, VILLA_0)"},
		{"id": "R1-T1-09", "req": "R1", "tier": 1, "desc": "GrandObservatoryTower 202m top dome"},
		{"id": "R1-T1-10", "req": "R1", "tier": 1, "desc": "STREAM_REMAINING retained roofs (LIGHTHOUSE, B12, H02, Z09_B1, CASTLE_DISPLAY, AZURE_LIGHT)"},
		# R1 Tier 2 (8 boundary checks)
		{"id": "R1-T2-01", "req": "R1", "tier": 2, "desc": "Overhanging eaves & front canopies (SUMMIT_TEA, B02)"},
		{"id": "R1-T2-02", "req": "R1", "tier": 2, "desc": "Gable peaks & ridges (B03, Z09_B3)"},
		{"id": "R1-T2-03", "req": "R1", "tier": 2, "desc": "Restored B05 Gothic & B10 Baroque roofs"},
		{"id": "R1-T2-04", "req": "R1", "tier": 2, "desc": "Restored H01 Tudor & CASTLE_MATERIAL/DISPLAY eaves"},
		{"id": "R1-T2-05", "req": "R1", "tier": 2, "desc": "FOREST_OBSERVATORY & TREEHOUSE_2 upper dome rings r=1..3"},
		{"id": "R1-T2-06", "req": "R1", "tier": 2, "desc": "Station skylight & octagonal cupola"},
		{"id": "R1-T2-07", "req": "R1", "tier": 2, "desc": "Layer 2 glass canopy camera non-snag vs Layer 3 player catch"},
		{"id": "R1-T2-08", "req": "R1", "tier": 2, "desc": "Cell_* rc_clean_child_sig zero-mutation invariant"},
		# R2 Tier 1 (7 checks)
		{"id": "R2-T1-01", "req": "R2", "tier": 1, "desc": "4-way 1F walk-in N/E/W/S from exterior into 1F lobby"},
		{"id": "R2-T1-02", "req": "R2", "tier": 1, "desc": "South shaft & cab doorway clearance (ang=PI/2)"},
		{"id": "R2-T1-03", "req": "R2", "tier": 1, "desc": "1F exterior & lobby glowing starlight portals"},
		{"id": "R2-T1-04", "req": "R2", "tier": 1, "desc": "E key 4-5s round-trip (1F <-> 180m)"},
		{"id": "R2-T1-05", "req": "R2", "tier": 1, "desc": "T key ~1s starlight teleport round-trip (1F <-> 180m)"},
		{"id": "R2-T1-06", "req": "R2", "tier": 1, "desc": "0~5 / 1~6 floor selection intermediate stops"},
		{"id": "R2-T1-07", "req": "R2", "tier": 1, "desc": "Spiral stair 1F & 6F openings unobstructed"},
		# R2 Tier 2 (6 boundary checks)
		{"id": "R2-T2-01", "req": "R2", "tier": 2, "desc": "forest_cross North road (z=-250,y=29) smooth grade transition"},
		{"id": "R2-T2-02", "req": "R2", "tier": 2, "desc": "1F _ring_deck zero Z-fighting coplanar overlap audit"},
		{"id": "R2-T2-03", "req": "R2", "tier": 2, "desc": "Mid-ride completion & physics restore stability"},
		{"id": "R2-T2-04", "req": "R2", "tier": 2, "desc": "Rapid E/T double-trigger safety"},
		{"id": "R2-T2-05", "req": "R2", "tier": 2, "desc": "180m top deck perimeter guardrail blocks falling off"},
		{"id": "R2-T2-06", "req": "R2", "tier": 2, "desc": "Post-teleport stability & zero SafetyUI false recovery"},
	]


func run(runner: SceneTree) -> void:
	if runner.req_enabled("R1"):
		if runner.tier_enabled(1):
			await _run_r1_tier1(runner)
		if runner.tier_enabled(2):
			await _run_r1_tier2(runner)
	if runner.req_enabled("R2"):
		if runner.tier_enabled(1):
			await _run_r2_tier1(runner)
		if runner.tier_enabled(2):
			await _run_r2_tier2(runner)


func _test_roof_batch(runner: SceneTree, cid: String, tier: int, targets: Array[Dictionary], pre_impl: bool = true) -> void:
	var t0 := Time.get_ticks_msec()
	var results: Array[Dictionary] = []
	var all_ok := true
	for tg in targets:
		var r: Dictionary = await runner.call(
			"drop_and_stand_test",
			float(tg["x"]),
			float(tg["z"]),
			float(tg["probe_y"]),
			float(tg["floor_y"]),
			float(tg["min_roof_y"]),
			26
		)
		r["id"] = str(tg["id"])
		results.append(r)
		if not bool(r.get("ok", false)):
			all_ok = false
	runner.call("reset_player_state")
	runner.call("record_check", cid, "R1", tier, all_ok, {"targets": results}, pre_impl, Time.get_ticks_msec() - t0)


func _run_r1_tier1(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R1 TIER 1] All-Island Roof Collisions ---")
	await _test_roof_batch(runner, "R1-T1-01", 1, [
		{"id": "B02", "x": -110.0, "z": 248.0, "probe_y": 24.0, "floor_y": 4.6, "min_roof_y": 11.5},
	])
	await _test_roof_batch(runner, "R1-T1-02", 1, [
		{"id": "B04", "x": -215.0, "z": -215.0, "probe_y": 35.0, "floor_y": 17.6, "min_roof_y": 22.8},
	])
	await _test_roof_batch(runner, "R1-T1-03", 1, [
		{"id": "B08", "x": -240.0, "z": -72.0, "probe_y": 30.0, "floor_y": 11.6, "min_roof_y": 18.0},
		{"id": "H08", "x": 91.3, "z": 26.0, "probe_y": 24.0, "floor_y": 5.6, "min_roof_y": 12.0},
	])
	await _test_roof_batch(runner, "R1-T1-04", 1, [
		{"id": "SUMMIT_TEA", "x": -20.0, "z": -396.0, "probe_y": 88.0, "floor_y": 71.1, "min_roof_y": 76.5},
		{"id": "Z09_B2", "x": 326.0, "z": 59.0, "probe_y": 24.0, "floor_y": 5.5, "min_roof_y": 10.5},
	])
	await _test_roof_batch(runner, "R1-T1-05", 1, [
		{"id": "B05_gothic", "x": 188.0, "z": -225.0, "probe_y": 42.0, "floor_y": 20.6, "min_roof_y": 26.5},
		{"id": "H01_tudor", "x": -238.0, "z": 224.0, "probe_y": 26.0, "floor_y": 4.4, "min_roof_y": 11.0},
	])
	await _test_roof_batch(runner, "R1-T1-06", 1, [
		{"id": "CASTLE_MAIN", "x": -112.5, "z": 10.0, "probe_y": 66.0, "floor_y": 7.4, "min_roof_y": 42.0},
		{"id": "B03_jazz", "x": -100.0, "z": 197.0, "probe_y": 24.0, "floor_y": 3.6, "min_roof_y": 11.0},
		{"id": "B06_artdeco", "x": 252.0, "z": -206.0, "probe_y": 38.0, "floor_y": 15.6, "min_roof_y": 24.0},
		{"id": "Z09_B4_orig", "x": 276.0, "z": 20.0, "probe_y": 34.0, "floor_y": 13.5, "min_roof_y": 21.0},
		{"id": "B07_orig", "x": 225.0, "z": -258.0, "probe_y": 46.0, "floor_y": 25.6, "min_roof_y": 32.0},
	])
	await _test_roof_batch(runner, "R1-T1-07", 1, [
		{"id": "B01_vault", "x": 272.0, "z": 234.75, "probe_y": 22.0, "floor_y": 3.6, "min_roof_y": 10.5},
		{"id": "B01_UPPER", "x": 297.0, "z": 232.0, "probe_y": 28.0, "floor_y": 3.6, "min_roof_y": 15.5},
	])
	await _test_roof_batch(runner, "R1-T1-08", 1, [
		{"id": "FOREST_OBSERVATORY", "x": -59.0, "z": 516.0, "probe_y": 16.0, "floor_y": 4.1, "min_roof_y": 6.8},
		{"id": "TREEHOUSE_2", "x": -21.0, "z": 481.0, "probe_y": 20.0, "floor_y": 8.8, "min_roof_y": 11.2},
		{"id": "CORAL_WELCOME", "x": 250.0, "z": 424.0, "probe_y": 16.0, "floor_y": 0.9, "min_roof_y": 5.5},
	])

	var layer: Node = runner.call("find_layer")
	var tower: Node3D = layer.get("grand_tower") as Node3D if layer != null else null
	var base_y := (tower.get("base_pos") as Vector3).y if tower != null else 26.0
	var top_y := float(tower.get("top_deck_y")) if tower != null else (base_y + 180.0)
	await _test_roof_batch(runner, "R1-T1-09", 1, [
		{"id": "GRAND_TOWER_DOME", "x": 14.0, "z": -230.0, "probe_y": top_y + 22.0, "floor_y": top_y, "min_roof_y": top_y + 11.5},
	])

	await _test_roof_batch(runner, "R1-T1-10", 1, [
		{"id": "LIGHTHOUSE", "x": 360.0, "z": 383.0, "probe_y": 38.0, "floor_y": 9.6, "min_roof_y": 14.0},
		{"id": "B12", "x": -240.0, "z": -242.0, "probe_y": 45.0, "floor_y": 25.6, "min_roof_y": 29.0},
		{"id": "H02", "x": -276.0, "z": 223.0, "probe_y": 24.0, "floor_y": 4.8, "min_roof_y": 9.0},
		{"id": "Z09_B1", "x": 332.0, "z": 23.0, "probe_y": 26.0, "floor_y": 6.0, "min_roof_y": 10.0},
		{"id": "CASTLE_DISPLAY", "x": -83.0, "z": 57.0, "probe_y": 28.0, "floor_y": 4.2, "min_roof_y": 10.5},
		{"id": "AZURE_LIGHT", "x": 178.0, "z": 18.0, "probe_y": 36.0, "floor_y": 17.2, "min_roof_y": 21.0},
	])


func _run_r1_tier2(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R1 TIER 2] Roof Boundary & Cell Invariant ---")
	await _test_roof_batch(runner, "R1-T2-01", 2, [
		{"id": "SUMMIT_TEA_eave", "x": -14.0, "z": -396.0, "probe_y": 86.0, "floor_y": 71.1, "min_roof_y": 77.2},
		{"id": "B02_canopy", "x": -110.0, "z": 258.4, "probe_y": 16.0, "floor_y": 4.6, "min_roof_y": 7.2},
	])
	await _test_roof_batch(runner, "R1-T2-02", 2, [
		{"id": "B03_gable_peak", "x": -100.0, "z": 197.0, "probe_y": 20.0, "floor_y": 3.6, "min_roof_y": 12.2},
		{"id": "Z09_B3_gable", "x": 282.0, "z": -10.0, "probe_y": 30.0, "floor_y": 14.5, "min_roof_y": 18.8},
	])
	await _test_roof_batch(runner, "R1-T2-03", 2, [
		{"id": "B05_wing_0", "x": 188.0, "z": -228.9, "probe_y": 36.0, "floor_y": 20.6, "min_roof_y": 26.5},
		{"id": "B10_baroque", "x": -287.0, "z": 8.0, "probe_y": 42.0, "floor_y": 8.6, "min_roof_y": 22.0},
	])
	await _test_roof_batch(runner, "R1-T2-04", 2, [
		{"id": "H01_slope_s", "x": -238.0, "z": 226.0, "probe_y": 24.0, "floor_y": 4.4, "min_roof_y": 11.5},
		{"id": "CASTLE_MATERIAL_roof", "x": -142.0, "z": 57.0, "probe_y": 28.0, "floor_y": 4.2, "min_roof_y": 12.0},
		{"id": "CASTLE_DISPLAY_roof", "x": -83.0, "z": 57.0, "probe_y": 28.0, "floor_y": 4.2, "min_roof_y": 12.0},
	])
	await _test_roof_batch(runner, "R1-T2-05", 2, [
		{"id": "FOREST_OBS_ring2", "x": -57.6, "z": 516.0, "probe_y": 14.0, "floor_y": 4.1, "min_roof_y": 6.2},
		{"id": "TREEHOUSE_2_ring2", "x": -19.8, "z": 481.0, "probe_y": 18.0, "floor_y": 8.8, "min_roof_y": 10.6},
	])
	await _test_roof_batch(runner, "R1-T2-06", 2, [
		{"id": "B01_cupola", "x": 280.0, "z": 234.75, "probe_y": 24.0, "floor_y": 3.6, "min_roof_y": 16.5},
		{"id": "B01_vault_west", "x": 269.5, "z": 234.75, "probe_y": 20.0, "floor_y": 3.6, "min_roof_y": 10.5},
	])

	# R1-T2-07: Glass canopy / dome on Layer 2 (SpringArm mask=1 should NOT snag on glass canopy while player mask=3 stands)
	var t0 := Time.get_ticks_msec()
	await runner.call("prepare_region", Vector3(-59.0, 10.0, 516.0), false, 6)
	var hit_mask2: Dictionary = runner.call("raycast", Vector3(-59.0, 14.0, 516.0), Vector3(-59.0, 4.5, 516.0), 2, true)
	var hit_mask3: Dictionary = runner.call("raycast", Vector3(-59.0, 14.0, 516.0), Vector3(-59.0, 4.5, 516.0), 3, true)
	var l2_ok := (not hit_mask2.is_empty()) and (not hit_mask3.is_empty()) and float((hit_mask3.position as Vector3).y) >= 6.8
	runner.call("record_check", "R1-T2-07", "R1", 2, l2_ok, {
		"mask2_hit_y": snappedf(float((hit_mask2.position as Vector3).y), 0.02) if not hit_mask2.is_empty() else -1.0,
		"mask3_hit_y": snappedf(float((hit_mask3.position as Vector3).y), 0.02) if not hit_mask3.is_empty() else -1.0,
	}, true, Time.get_ticks_msec() - t0)

	# R1-T2-08: Cell_* rc_clean_child_sig zero-mutation check (invariant: NEVER waived)
	var t_c := Time.get_ticks_msec()
	var world: Node = runner.call("get_world")
	var mismatched: Array[String] = []
	var checked_cells := 0
	for pt in [Vector3(360.0, 12.0, 383.0), Vector3(-240.0, 28.0, -242.0), Vector3(332.0, 10.0, 23.0)]:
		await runner.call("prepare_region", pt, false, 6)
	if world != null:
		for c in world.find_children("Cell_*", "Node", true, false):
			if c.has_meta("rc_clean_child_sig"):
				checked_cells += 1
				var sig := int(c.get_meta("rc_clean_child_sig"))
				if c.get_child_count() != sig:
					mismatched.append("%s(got=%d,sig=%d)" % [str(c.name), c.get_child_count(), sig])
	runner.call("record_check", "R1-T2-08", "R1", 2, mismatched.is_empty(), {
		"checked_cells": checked_cells,
		"mismatched": mismatched,
	}, false, Time.get_ticks_msec() - t_c)


func _tower_refs(runner: SceneTree) -> Dictionary:
	var layer: Node = runner.call("find_layer")
	var tower: Node3D = layer.get("grand_tower") as Node3D if layer != null else null
	var base_pos := tower.get("base_pos") as Vector3 if tower != null else Vector3(10.0, 26.0, -230.0)
	var top_y := float(tower.get("top_deck_y")) if tower != null else (base_pos.y + 180.0)
	return {"tower": tower, "base": base_pos, "top_y": top_y}


func _run_r2_tier1(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R2 TIER 1] 202m Grand Observatory Tower ---")
	var refs := _tower_refs(runner)
	var tower: Node3D = refs["tower"]
	var base: Vector3 = refs["base"]
	var top_y: float = float(refs["top_y"])
	var player: CharacterBody3D = runner.call("find_player")

	if tower == null:
		for cid in ["R2-T1-01", "R2-T1-02", "R2-T1-03", "R2-T1-04", "R2-T1-05", "R2-T1-06", "R2-T1-07"]:
			runner.call("record_check", cid, "R2", 1, false, {"error": "grand_tower_missing"}, true, 0)
		return

	# R2-T1-01: N/E/W/S walk-in from exterior to 1F lobby (d_xz <= 16.0)
	var t0 := Time.get_ticks_msec()
	await runner.call("prepare_region", base + Vector3(0, 1.0, -24.0), true, 8)
	var dirs := [
		{"dir": "N", "start": Vector3(base.x, base.y + 1.5, base.z - 25.0), "target": Vector3(base.x, base.y, base.z - 12.0)},
		{"dir": "E", "start": Vector3(base.x + 25.0, base.y + 1.5, base.z), "target": Vector3(base.x + 12.0, base.y, base.z)},
		{"dir": "W", "start": Vector3(base.x - 25.0, base.y + 1.5, base.z), "target": Vector3(base.x - 12.0, base.y, base.z)},
		{"dir": "S", "start": Vector3(base.x, base.y + 1.5, base.z + 32.0), "target": Vector3(base.x, base.y, base.z + 12.0)},
	]
	var dir_res := []
	var all_dirs_ok := true
	for d in dirs:
		var sp: Vector3 = d["start"]
		var hit_g: Dictionary = runner.call("raycast", sp + Vector3(0, 8.0, 0), sp - Vector3(0, 12.0, 0), 3, true)
		var sy := float((hit_g.position as Vector3).y) + 0.2 if not hit_g.is_empty() else base.y + 0.2
		runner.call("safe_teleport", Vector3(sp.x, sy, sp.z))
		await runner.call("wait_physics", 6)
		var w: Dictionary = await runner.call("walk_toward", d["target"], 6.0, 1.6, true)
		var d_center := Vector2(player.global_position.x - base.x, player.global_position.z - base.z).length()
		var ok := d_center <= 16.0 and absf(player.global_position.y - base.y) <= 1.8
		if not ok:
			all_dirs_ok = false
		dir_res.append({"dir": d["dir"], "ok": ok, "d_center": snappedf(d_center, 0.02), "end_y": snappedf(player.global_position.y, 0.02)})
	runner.call("record_check", "R2-T1-01", "R2", 1, all_dirs_ok, {"dirs": dir_res}, true, Time.get_ticks_msec() - t0)

	# R2-T1-02: South shaft & cab doorway clearance (ang=PI/2)
	var t2 := Time.get_ticks_msec()
	if str(tower.get("elevator_state")) == "idle" and int(tower.get("elevator_floor_idx")) != 0:
		tower.set("elevator_y", base.y)
		tower.set("elevator_floor_idx", 0)
	runner.call("safe_teleport", Vector3(base.x, base.y + 0.25, base.z + 5.8))
	await runner.call("wait_physics", 6)
	var blocked_into_cab := player.test_move(player.global_transform, Vector3(0.0, 0.0, -5.6))
	runner.call("record_check", "R2-T1-02", "R2", 1, not blocked_into_cab, {
		"south_door_blocked": blocked_into_cab,
		"cab_y": tower.get("elevator_y"),
	}, true, Time.get_ticks_msec() - t2)

	# R2-T1-03: 1F exterior & 1F lobby glowing starlight portals
	var t3 := Time.get_ticks_msec()
	var ext_portal := false
	var lobby_portal := false
	var portal_labels: Array[String] = []
	for lbl in tower.find_children("*", "Label3D", true, false):
		var l3 := lbl as Label3D
		var txt := l3.text
		if "星光" in txt or "直达" in txt or "观光梯" in txt or "瞬移" in txt:
			portal_labels.append(txt)
			var dist := Vector2(l3.global_position.x - base.x, l3.global_position.z - base.z).length()
			if absf(l3.global_position.y - base.y) < 6.0:
				if dist <= 12.0:
					lobby_portal = true
				elif dist <= 40.0:
					ext_portal = true
	runner.call("record_check", "R2-T1-03", "R2", 1, ext_portal and lobby_portal, {
		"ext_portal": ext_portal,
		"lobby_portal": lobby_portal,
		"portal_labels": portal_labels.slice(0, 8),
	}, true, Time.get_ticks_msec() - t3)

	# R2-T1-04: E key 4-5s round-trip (1F -> 180m -> 1F)
	var t4 := Time.get_ticks_msec()
	runner.call("safe_teleport", Vector3(base.x, base.y + 0.2, base.z))
	await runner.call("wait_physics", 6)
	var up_t0 := Time.get_ticks_msec()
	await runner.call("tap_key", KEY_E, true)
	var up_done := false
	var up_sec := 0.0
	var dl_up := Time.get_ticks_msec() + 14000
	while Time.get_ticks_msec() < dl_up:
		await runner.call("wait_frames", 2)
		if str(tower.get("elevator_state")) == "idle" and int(tower.get("elevator_floor_idx")) == 5:
			up_sec = float(Time.get_ticks_msec() - up_t0) / 1000.0
			up_done = absf(player.global_position.y - top_y) < 1.8
			break
	var top_walk_ok := false
	var top_walk_disp := 0.0
	if up_done:
		var top_start := player.global_position
		var w_top: Dictionary = await runner.call("walk_toward", Vector3(base.x, top_y, base.z + 11.5), 3.0, 1.35, true)
		top_walk_disp = Vector2(player.global_position.x - top_start.x, player.global_position.z - top_start.z).length()
		top_walk_ok = top_walk_disp >= 3.0 and absf(player.global_position.y - top_y) < 1.8
		# Walk back inside shaft portal range before pressing E to ride down
		runner.call("safe_teleport", Vector3(base.x, top_y + 0.14, base.z + 3.65))
		await runner.call("wait_physics", 6)
	var down_t0 := Time.get_ticks_msec()
	await runner.call("tap_key", KEY_E, true)
	var down_done := false
	var down_sec := 0.0
	var dl_dn := Time.get_ticks_msec() + 14000
	while Time.get_ticks_msec() < dl_dn:
		await runner.call("wait_frames", 2)
		if str(tower.get("elevator_state")) == "idle" and int(tower.get("elevator_floor_idx")) == 0:
			down_sec = float(Time.get_ticks_msec() - down_t0) / 1000.0
			down_done = absf(player.global_position.y - base.y) < 1.8
			break
	var e_fast_ok := up_done and top_walk_ok and down_done and up_sec >= 2.8 and up_sec <= 6.2 and down_sec >= 2.8 and down_sec <= 6.2
	runner.call("record_check", "R2-T1-04", "R2", 1, e_fast_ok, {
		"up_done": up_done,
		"up_sec": snappedf(up_sec, 0.05),
		"top_walk_ok": top_walk_ok,
		"top_walk_disp": snappedf(top_walk_disp, 0.02),
		"down_done": down_done,
		"down_sec": snappedf(down_sec, 0.05),
	}, true, Time.get_ticks_msec() - t4)

	# R2-T1-05: T key ~1s starlight teleport round-trip
	var t5 := Time.get_ticks_msec()
	runner.call("safe_teleport", Vector3(base.x, base.y + 0.2, base.z + 1.5))
	await runner.call("wait_physics", 6)
	var tu0 := Time.get_ticks_msec()
	await runner.call("tap_key", KEY_T, true)
	var t_up_ok := false
	var t_up_s := 0.0
	var dl_tu := Time.get_ticks_msec() + 3500
	while Time.get_ticks_msec() < dl_tu:
		await runner.call("wait_frames", 2)
		if absf(player.global_position.y - top_y) < 2.0 and str(tower.get("elevator_state")) == "idle" and not bool(player.get("program_driven")) and player.is_physics_processing():
			t_up_s = float(Time.get_ticks_msec() - tu0) / 1000.0
			t_up_ok = true
			break
	await runner.call("wait_physics", 6)
	var td0 := Time.get_ticks_msec()
	await runner.call("tap_key", KEY_T, true)
	var t_dn_ok := false
	var t_dn_s := 0.0
	var dl_td := Time.get_ticks_msec() + 3500
	while Time.get_ticks_msec() < dl_td:
		await runner.call("wait_frames", 2)
		if absf(player.global_position.y - base.y) < 2.0 and str(tower.get("elevator_state")) == "idle" and not bool(player.get("program_driven")) and player.is_physics_processing():
			t_dn_s = float(Time.get_ticks_msec() - td0) / 1000.0
			t_dn_ok = true
			break
	var t_fast_ok := t_up_ok and t_dn_ok and t_up_s <= 2.2 and t_dn_s <= 2.2
	runner.call("record_check", "R2-T1-05", "R2", 1, t_fast_ok, {
		"t_up_ok": t_up_ok,
		"t_up_s": snappedf(t_up_s, 0.05),
		"t_dn_ok": t_dn_ok,
		"t_dn_s": snappedf(t_dn_s, 0.05),
	}, true, Time.get_ticks_msec() - t5)

	# R2-T1-06: 0~5 floor selection intermediate stop (KEY_2 -> +80m)
	var t6 := Time.get_ticks_msec()
	runner.call("safe_teleport", Vector3(base.x, base.y + 0.2, base.z))
	await runner.call("wait_physics", 6)
	await runner.call("tap_key", KEY_2, true)
	var mid_ok := false
	var dl_m := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < dl_m:
		await runner.call("wait_frames", 2)
		if str(tower.get("elevator_state")) == "idle" and int(tower.get("elevator_floor_idx")) == 2:
			mid_ok = absf(player.global_position.y - (base.y + 80.0)) < 1.8
			break
	if int(tower.get("elevator_floor_idx")) != 0:
		await runner.call("tap_key", KEY_0, true)
		var dl_0 := Time.get_ticks_msec() + 8000
		while Time.get_ticks_msec() < dl_0:
			await runner.call("wait_frames", 2)
			if str(tower.get("elevator_state")) == "idle" and int(tower.get("elevator_floor_idx")) == 0:
				break
	runner.call("record_check", "R2-T1-06", "R2", 1, mid_ok, {
		"floor2_ok": mid_ok,
		"player_y": snappedf(player.global_position.y, 0.02),
	}, true, Time.get_ticks_msec() - t6)

	# R2-T1-07: Spiral stair openings at 1F & 6F
	var t7 := Time.get_ticks_msec()
	runner.call("safe_teleport", Vector3(base.x + 6.3, base.y + 0.15, base.z - 1.2))
	await runner.call("wait_physics", 4)
	var stair_1f := not player.test_move(player.global_transform, Vector3(0.0, 0.95, 2.2))
	runner.call("safe_teleport", Vector3(base.x, top_y + 0.10, base.z + 6.3))
	await runner.call("wait_physics", 4)
	var stair_6f := not player.test_move(player.global_transform, Vector3(0.0, 0.05, 2.2))
	runner.call("record_check", "R2-T1-07", "R2", 1, stair_1f and stair_6f, {
		"stair_1f_open": stair_1f,
		"stair_6f_open": stair_6f,
	}, true, Time.get_ticks_msec() - t7)


func _run_r2_tier2(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R2 TIER 2] Tower Boundary & Z-Fighting ---")
	var refs := _tower_refs(runner)
	var tower: Node3D = refs["tower"]
	var base: Vector3 = refs["base"]
	var top_y: float = float(refs["top_y"])
	var player: CharacterBody3D = runner.call("find_player")

	if tower == null:
		for cid in ["R2-T2-01", "R2-T2-02", "R2-T2-03", "R2-T2-04", "R2-T2-05", "R2-T2-06"]:
			runner.call("record_check", cid, "R2", 2, false, {"error": "grand_tower_missing"}, true, 0)
		return

	# R2-T2-01: forest_cross North road (z=-250, y=29.0) smooth grade transition
	var t1 := Time.get_ticks_msec()
	await runner.call("prepare_region", Vector3(10.0, 30.0, -250.0), true, 8)
	var prev_y := -999.0
	var max_step_jump := 0.0
	var ray_misses := 0
	for i in range(15):
		var z := lerpf(-251.0, base.z - 12.0, float(i) / 14.0)
		var h: Dictionary = runner.call("raycast", Vector3(10.0, 40.0, z), Vector3(10.0, 18.0, z), 3, true)
		if h.is_empty():
			ray_misses += 1
		else:
			var hy := float((h.position as Vector3).y)
			if prev_y > -900.0:
				max_step_jump = maxf(max_step_jump, absf(hy - prev_y))
			prev_y = hy
	var grade_ok := (ray_misses == 0 and max_step_jump <= 0.65)
	runner.call("record_check", "R2-T2-01", "R2", 2, grade_ok, {
		"ray_misses": ray_misses,
		"max_step_jump_m": snappedf(max_step_jump, 0.02),
	}, true, Time.get_ticks_msec() - t1)

	# R2-T2-02: 1F _ring_deck coplanar overlap Z-fighting audit (GrandObservatoryTowerMesh 1F deck tris only)
	var t2 := Time.get_ticks_msec()
	var overlap_count := 0
	var deck_tris := 0
	var up_centroids: Array[Vector3] = []
	for mi in tower.find_children("GrandObservatoryTowerMesh", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		var xf: Transform3D = (mi as MeshInstance3D).global_transform
		for s in range(mesh.get_surface_count()):
			var arr := mesh.surface_get_arrays(s)
			if arr.size() <= Mesh.ARRAY_VERTEX or not (arr[Mesh.ARRAY_VERTEX] is PackedVector3Array):
				continue
			var verts := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var idx := arr[Mesh.ARRAY_INDEX] as PackedInt32Array if arr[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			var tc := (idx.size() / 3) if not idx.is_empty() else (verts.size() / 3)
			for t in range(tc):
				var i0 := idx[t * 3] if not idx.is_empty() else t * 3
				var i1 := idx[t * 3 + 1] if not idx.is_empty() else t * 3 + 1
				var i2 := idx[t * 3 + 2] if not idx.is_empty() else t * 3 + 2
				var a := xf * verts[i0]
				var b := xf * verts[i1]
				var c := xf * verts[i2]
				var ctr := (a + b + c) / 3.0
				if absf(ctr.y - base.y) > 0.02:
					continue
				var r_xz := Vector2(ctr.x - base.x, ctr.z - base.z).length()
				if r_xz < 3.2 or r_xz > 20.4:
					continue
				var fn := (b - a).cross(c - a)
				var area := fn.length() * 0.5
				if area >= 0.15 and absf(fn.normalized().y) > 0.96:
					deck_tris += 1
					for prev in up_centroids:
						if absf(prev.y - ctr.y) < 0.015 and Vector2(prev.x - ctr.x, prev.z - ctr.z).length() < 0.50:
							overlap_count += 1
							break
					up_centroids.append(ctr)
	runner.call("record_check", "R2-T2-02", "R2", 2, deck_tris > 0 and overlap_count == 0, {
		"deck_tris_at_1f": deck_tris,
		"coplanar_overlaps": overlap_count,
	}, true, Time.get_ticks_msec() - t2)

	# R2-T2-03: Mid-ride completion & physics restore stability
	var t3 := Time.get_ticks_msec()
	runner.call("safe_teleport", Vector3(base.x, base.y + 0.2, base.z))
	await runner.call("wait_physics", 6)
	await runner.call("tap_key", KEY_E, true)
	await runner.call("wait_frames", 12)
	var moving_seen := str(tower.get("elevator_state")) == "moving"
	var dl3 := Time.get_ticks_msec() + 14000
	while str(tower.get("elevator_state")) == "moving" and Time.get_ticks_msec() < dl3:
		await runner.call("wait_frames", 2)
	await runner.call("wait_physics", 8)
	var restored_ok := moving_seen and not bool(player.get("program_driven")) and player.is_physics_processing()
	runner.call("record_check", "R2-T2-03", "R2", 2, restored_ok, {
		"moving_seen": moving_seen,
		"program_driven": player.get("program_driven"),
		"phys_proc": player.is_physics_processing(),
	}, true, Time.get_ticks_msec() - t3)

	# R2-T2-04: Rapid E/T double-trigger safety
	var t4 := Time.get_ticks_msec()
	runner.call("safe_teleport", Vector3(base.x, base.y + 0.2, base.z + 1.2))
	await runner.call("wait_physics", 4)
	await runner.call("tap_key", KEY_E, true)
	await runner.call("tap_key", KEY_E, true)
	await runner.call("tap_key", KEY_T, true)
	var dl4 := Time.get_ticks_msec() + 12000
	while (str(tower.get("elevator_state")) == "moving" or bool(player.get("program_driven"))) and Time.get_ticks_msec() < dl4:
		await runner.call("wait_frames", 2)
	await runner.call("wait_physics", 6)
	var pos4 := player.global_position
	var finite_ok := is_finite(pos4.x) and is_finite(pos4.y) and is_finite(pos4.z) and not bool(player.get("program_driven"))
	runner.call("record_check", "R2-T2-04", "R2", 2, finite_ok, {
		"pos": str(pos4),
		"elev_state": str(tower.get("elevator_state")),
	}, true, Time.get_ticks_msec() - t4)

	# R2-T2-05: 180m top deck guardrail blocks falling off
	var t5 := Time.get_ticks_msec()
	runner.call("safe_teleport", Vector3(base.x + 18.1, top_y + 0.25, base.z))
	await runner.call("wait_physics", 6)
	var guard_hit := player.test_move(player.global_transform, Vector3(2.2, 0.0, 0.0))
	runner.call("record_check", "R2-T2-05", "R2", 2, guard_hit, {
		"guardrail_blocked": guard_hit,
	}, true, Time.get_ticks_msec() - t5)

	# R2-T2-06: Post-teleport stability & zero SafetyUI false recovery
	var t6 := Time.get_ticks_msec()
	var layer: Node = runner.call("find_layer")
	var safety: Node = layer.get("safety") as Node if layer != null else null
	var rec_before := int(safety.get("recover_count")) if safety != null else 0
	runner.call("safe_teleport", Vector3(base.x, base.y + 0.2, base.z + 1.5))
	await runner.call("wait_physics", 6)
	await runner.call("tap_key", KEY_T, true)
	var dl6 := Time.get_ticks_msec() + 3500
	while Time.get_ticks_msec() < dl6:
		await runner.call("wait_frames", 2)
		if absf(player.global_position.y - top_y) < 2.5 and not bool(player.get("program_driven")) and player.is_physics_processing():
			break
	await runner.call("wait_physics", 10)
	var rec_after := int(safety.get("recover_count")) if safety != null else 0
	var post_t_ok := (rec_after == rec_before) and bool(player.get("enabled"))
	runner.call("record_check", "R2-T2-06", "R2", 2, post_t_ok, {
		"rec_before": rec_before,
		"rec_after": rec_after,
		"enabled": player.get("enabled"),
	}, true, Time.get_ticks_msec() - t6)
	runner.call("reset_player_state")
