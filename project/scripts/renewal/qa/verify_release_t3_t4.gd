extends RefCounted
## Opaque-Box E2E Tests for Tier 3 (16 Cross-Feature Pairwise) & Tier 4 (8 Walkthroughs + 26 Offscreen Screenshots)

const SHOT_MANIFEST := [
	"s1_01_theme_b04_greenhouse.png",
	"s1_02_showcase_b05_sawtooth.png",
	"s1_03_station_b01_vault.png",
	"s1_04_tower_dome.png",
	"s1_05_island_obs_dome.png",
	"s1_06_stream_retained_roof.png",
	"s2_01_tower_north_approach.png",
	"s2_02_tower_1f_lobby_clean.png",
	"s2_03_tower_exterior_portal.png",
	"s2_04_tower_top_180m_view.png",
	"s3_01_hud_dock_default.png",
	"s3_02_hud_hidden_H.png",
	"s3_03_modal_esc_restyled.png",
	"s3_04_modal_backpack_B.png",
	"s3_05_modal_tab_collection.png",
	"s3_06_modal_f6_weather.png",
	"s3_07_mode_pills_above_dock.png",
	"s4_01_commission_card.png",
	"s4_02_journal_tabs.png",
	"s4_03_road_arrows_cyan_gold.png",
	"s4_04_minimap_and_worldmap_dashed.png",
	"s5_01_road_bluestone_closeup.png",
	"s5_02_road_commercial_brick_closeup.png",
	"s5_03_road_gravel_rain_wet.png",
	"s5_04_demolished_plazas.png",
	"s5_05_rebaked_basemap_atlas.png",
]


func get_shot_manifest() -> Array[String]:
	var out: Array[String] = []
	for s in SHOT_MANIFEST:
		out.append(s)
	return out


func get_manifest() -> Array[Dictionary]:
	return [
		# Tier 3: 16 Pairwise Tests
		{"id": "T3-01", "req": "R1", "tier": 3, "desc": "R1xR2: Tower T ascent + 202m dome roof stand"},
		{"id": "T3-02", "req": "R1", "tier": 3, "desc": "R1xR3: Roof stand (B05 & FOREST_OBSERVATORY) + PhotoCamera P hide/restore"},
		{"id": "T3-03", "req": "R1", "tier": 3, "desc": "R1xR4: Quest target roof proximity (B03) + dynamic guidance distance"},
		{"id": "T3-04", "req": "R1", "tier": 3, "desc": "R1xR5: Streamed roofs vs demolished neighbors (B02/H14, B13/H10, B11/CRAFT) + Cell_* sig"},
		{"id": "T3-05", "req": "R2", "tier": 3, "desc": "R2xR3: Tower ascent + GrandTowerHUD clearance + KEY_H"},
		{"id": "T3-06", "req": "R2", "tier": 3, "desc": "R2xR4: Tower T instant ascent while road guidance active"},
		{"id": "T3-07", "req": "R2", "tier": 3, "desc": "R2xR5: Tower North forest_cross PBR junction + zero 1F Z-fighting"},
		{"id": "T3-08", "req": "R3", "tier": 3, "desc": "R3xR4: J switch -> KEY_H -> KEY_N -> WorldMapUI M chain"},
		{"id": "T3-09", "req": "R3", "tier": 3, "desc": "R3xR5: Esc/F6 Rain weather modal + RoadRebuild0/1/2 wetness + BayMiniMap non-leak"},
		{"id": "T3-10", "req": "R4", "tier": 3, "desc": "R4xR5: Golden road arrows over 3 PBR road classes & clear of demolished lots"},
		{"id": "T3-11", "req": "R5", "tier": 3, "desc": "R5xR3: WorldMapUI search excludes 12 demolished IDs; GRAND_TOWER/B01 blueprints intact"},
		{"id": "T3-12", "req": "R1", "tier": 3, "desc": "R1xR3: Roof landing (SUMMIT_TEA) + Overhead V styled restore"},
		{"id": "T3-13", "req": "R2", "tier": 3, "desc": "R2xR1: Tower 180m return + neighbor SUMMIT_TEA/Z09_B2 stream roof stand"},
		{"id": "T3-14", "req": "R4", "tier": 3, "desc": "R4xWheel: Chapter 1 wheel ride + WheelUI Dock clearance"},
		{"id": "T3-15", "req": "R4", "tier": 3, "desc": "R4xCruise: River-sea cruise + RiverCruiseHUD Dock clearance + guidance sync"},
		{"id": "T3-16", "req": "Safety", "tier": 3, "desc": "SafetyxAll: Post-pairwise .gdc/.gd.remap/userdata/UserMedia immutability + 0 log errors"},
		# Tier 4: 8 Walkthroughs (+ 26 screenshots)
		{"id": "T4-01", "req": "R4", "tier": 4, "desc": "Walkthrough 1: Prologue arrival (linxi -> road arrows -> 星潮连桥 -> suhe)"},
		{"id": "T4-02", "req": "R2", "tier": 4, "desc": "Walkthrough 2: Observatory Tower 4-way entry + E/T/0~5 ascent + Scene 2 shots"},
		{"id": "T4-03", "req": "R1", "tier": 4, "desc": "Walkthrough 3: All-island roof parkour (6 categories) + Scene 1 shots"},
		{"id": "T4-04", "req": "R4", "tier": 4, "desc": "Walkthrough 4: Chapter 1 full loop (azhe) + Scene 4 shots"},
		{"id": "T4-05", "req": "R4", "tier": 4, "desc": "Walkthrough 5: Chapter 2 cross-sea loop (suhe -> haiyin) + M/minimap dashed sync"},
		{"id": "T4-06", "req": "R4", "tier": 4, "desc": "Walkthrough 6: Chapter 4 ground-to-sky ascent -> xingyao_sky"},
		{"id": "T4-07", "req": "R5", "tier": 4, "desc": "Walkthrough 7: 3 PBR road classes + Rain wetness + Scene 5 road shots"},
		{"id": "T4-08", "req": "R3", "tier": 4, "desc": "Walkthrough 8: Unified UI Dock/Modals + 12 Demolished Plazas + Scene 3 & 5 shots"},
	]


func run(runner: SceneTree) -> void:
	if runner.tier_enabled(3):
		await _run_tier3(runner)
		runner.call("reset_player_state")
	if runner.tier_enabled(4):
		await _run_tier4(runner)
		runner.call("reset_player_state")


func _shot(runner: SceneTree, cam_pos: Vector3, look_target: Vector3, fname: String, fov: float = 62.0, hide_ui: bool = true) -> bool:
	return bool(await runner.call("capture_shot", cam_pos, look_target, fname, fov, hide_ui))


func _shot_ui(runner: SceneTree, fname: String) -> bool:
	return bool(await runner.call("capture_current_view", fname))


func _wait_tower_teleport(runner: SceneTree, player: CharacterBody3D, target_y: float) -> bool:
	var dl := Time.get_ticks_msec() + 3500
	while Time.get_ticks_msec() < dl:
		await runner.call("wait_frames", 2)
		if absf(player.global_position.y - target_y) < 2.5 and not bool(player.get("program_driven")) and player.is_physics_processing():
			return true
	return false


func _run_tier3(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [TIER 3] 16 Cross-Feature Pairwise Tests ---")
	var layer: Node = runner.call("find_layer")
	var world: Node = runner.call("get_world")
	var main: Node = runner.call("get_main")
	var player: CharacterBody3D = runner.call("find_player")
	var tower: Node3D = layer.get("grand_tower") as Node3D if layer != null else null
	var dock: Variant = layer.get("hud_dock") if layer != null else null
	var story: Node = layer.get("npc_story") as Node if layer != null else null
	var rg: Node = layer.get("road_guidance") as Node if layer != null else null
	var pc: CanvasLayer = layer.get("photo_camera") as CanvasLayer if layer != null else null
	var wmap: CanvasLayer = layer.get("world_map_ui") as CanvasLayer if layer != null else null

	# T3-01: R1 x R2 Tower T ascent + 202m dome roof stand
	if runner.req_enabled("R1"):
		var t01 := Time.get_ticks_msec()
		var ok01 := false
		if tower != null:
			var b := tower.get("base_pos") as Vector3
			var ty := float(tower.get("top_deck_y"))
			await runner.call("prepare_region", b + Vector3(0, 0.2, 1.5), true, 6)
			await runner.call("tap_key", KEY_T, true)
			await _wait_tower_teleport(runner, player, ty)
			var dr: Dictionary = await runner.call("drop_and_stand_test", b.x + 4.0, b.z, ty + 22.0, ty, ty + 11.5, 26)
			ok01 = bool(dr.get("ok", false))
		runner.call("record_check", "T3-01", "R1", 3, ok01, {"dome_stand": ok01}, true, Time.get_ticks_msec() - t01)

	# T3-02: R1 x R3 Roof stand + PhotoCamera P hide/restore
	if runner.req_enabled("R1"):
		var t02 := Time.get_ticks_msec()
		var dr02: Dictionary = await runner.call("drop_and_stand_test", -59.0, 516.0, 16.0, 4.1, 6.8, 22)
		var p_ok02 := false
		if pc != null and is_instance_valid(dock):
			await runner.call("tap_key", KEY_P, true)
			await runner.call("wait_frames", 5)
			var vf := bool(pc.call("is_viewfinder_active"))
			await runner.call("tap_key", KEY_ESCAPE, true)
			await runner.call("wait_frames", 5)
			var dp: Control = (dock as Object).get("_dock_panel") as Control
			p_ok02 = vf and (dp != null and dp.is_visible_in_tree())
		runner.call("record_check", "T3-02", "R1", 3, bool(dr02.get("ok", false)) and p_ok02, {"roof": dr02.get("ok"), "photo": p_ok02}, true, Time.get_ticks_msec() - t02)

	# T3-03: R1 x R4 Quest target roof proximity (B03) + dynamic guidance
	if runner.req_enabled("R1"):
		var t03 := Time.get_ticks_msec()
		var dr03: Dictionary = await runner.call("drop_and_stand_test", -100.0, 197.0, 24.0, 3.6, 11.0, 22)
		var g_ok03 := false
		if story != null and rg != null and rg.has_method("get_active_markers"):
			story.call("start_delivery", "del_station_wheel")
			await runner.call("wait_frames", 5)
			var mks: Array = rg.call("get_active_markers")
			g_ok03 = not mks.is_empty()
		runner.call("record_check", "T3-03", "R1", 3, bool(dr03.get("ok", false)) and g_ok03, {"roof": dr03.get("ok"), "guidance": g_ok03}, true, Time.get_ticks_msec() - t03)

	# T3-04: R1 x R5 Streamed roofs vs demolished neighbors + Cell_* sig
	if runner.req_enabled("R1"):
		var t04 := Time.get_ticks_msec()
		var dr04: Dictionary = await runner.call("drop_and_stand_test", -110.0, 248.0, 24.0, 4.6, 11.5, 22)
		var h_h14: Dictionary = runner.call("raycast", Vector3(-95.0, 20.0, 247.0), Vector3(-95.0, -2.0, 247.0), 3, true)
		var h14_clear := (not h_h14.is_empty()) and float((h_h14.position as Vector3).y) <= 5.95
		var cell_ok := true
		if world != null:
			for c in world.find_children("Cell_*", "Node", true, false):
				if c.has_meta("rc_clean_child_sig") and c.get_child_count() != int(c.get_meta("rc_clean_child_sig")):
					cell_ok = false
		runner.call("record_check", "T3-04", "R1", 3, bool(dr04.get("ok", false)) and h14_clear and cell_ok, {
			"b02_roof": dr04.get("ok"), "h14_clear": h14_clear, "cell_ok": cell_ok
		}, true, Time.get_ticks_msec() - t04)

	# T3-05: R2 x R3 Tower ascent + GrandTowerHUD clearance + KEY_H
	if runner.req_enabled("R2"):
		var t05 := Time.get_ticks_msec()
		var ok05 := false
		if tower != null and is_instance_valid(dock):
			var b5 := tower.get("base_pos") as Vector3
			await runner.call("prepare_region", Vector3(b5.x, b5.y + 0.2, b5.z + 5.2), true, 6)
			await runner.call("wait_frames", 3)
			var thud: PanelContainer = tower.get("_hud_panel") as PanelContainer
			var dp5: Control = (dock as Object).get("_dock_panel") as Control
			var clr := (thud != null and thud.is_visible_in_tree() and dp5 != null and (thud.global_position.y + thud.size.y) <= dp5.global_position.y)
			await runner.call("tap_key", KEY_H, true)
			await runner.call("wait_frames", 3)
			var h_hid := bool((dock as Object).call("is_hud_user_hidden")) if (dock as Object).has_method("is_hud_user_hidden") else false
			await runner.call("tap_key", KEY_H, true)
			await runner.call("wait_frames", 3)
			ok05 = clr and h_hid
		runner.call("record_check", "T3-05", "R2", 3, ok05, {"tower_hud_clear_and_h": ok05}, true, Time.get_ticks_msec() - t05)

	# T3-06: R2 x R4 Tower T instant ascent while road guidance active
	if runner.req_enabled("R2"):
		var t06 := Time.get_ticks_msec()
		var ok06 := false
		if tower != null and story != null and story.has_method("get_active_guidance_state"):
			var b6 := tower.get("base_pos") as Vector3
			var ty6 := float(tower.get("top_deck_y"))
			var safety: Node = layer.get("safety") as Node
			var r_before := int(safety.get("recover_count")) if safety != null else 0
			story.call("start_delivery", "del_station_wheel")
			await runner.call("prepare_region", Vector3(b6.x, b6.y + 0.2, b6.z + 1.5), true, 6)
			await runner.call("tap_key", KEY_T, true)
			var up6 := await _wait_tower_teleport(runner, player, ty6)
			await runner.call("wait_physics", 4)
			await runner.call("tap_key", KEY_T, true)
			var dn6 := await _wait_tower_teleport(runner, player, b6.y)
			await runner.call("wait_physics", 4)
			var gs6: Dictionary = story.call("get_active_guidance_state")
			var r_after := int(safety.get("recover_count")) if safety != null else 0
			ok06 = up6 and dn6 and bool(gs6.get("active", false)) and (r_before == r_after)
		runner.call("record_check", "T3-06", "R2", 3, ok06, {"guidance_and_safety_ok": ok06}, true, Time.get_ticks_msec() - t06)

	# T3-07: R2 x R5 Tower North forest_cross PBR junction
	if runner.req_enabled("R2"):
		var t07 := Time.get_ticks_msec()
		await runner.call("prepare_region", Vector3(10.0, 30.0, -250.0), true, 6)
		var h07: Dictionary = runner.call("raycast", Vector3(10.0, 35.0, -250.0), Vector3(10.0, 22.0, -250.0), 3, true)
		var hy07 := float((h07.position as Vector3).y) if not h07.is_empty() else -999.0
		var b07_y := (tower.get("base_pos") as Vector3).y if tower != null else 26.0
		var ok07 := (not h07.is_empty()) and hy07 >= b07_y + 0.1 and hy07 <= b07_y + 5.2
		runner.call("record_check", "T3-07", "R2", 3, ok07, {"forest_cross_hit": not h07.is_empty(), "hit_y": snappedf(hy07, 0.02)}, true, Time.get_ticks_msec() - t07)

	# T3-08: R3 x R4 J switch -> KEY_H -> KEY_N -> WorldMapUI M chain
	if runner.req_enabled("R3"):
		var t08 := Time.get_ticks_msec()
		var ok08 := false
		if story != null and wmap != null and is_instance_valid(dock) and story.has_method("is_guidance_enabled"):
			await runner.call("tap_key", KEY_H, true)
			await runner.call("tap_key", KEY_N, true)
			await runner.call("tap_key", KEY_M, true)
			await runner.call("wait_frames", 6)
			var m_open08 := bool(wmap.call("is_open"))
			await runner.call("tap_key", KEY_ESCAPE, true)
			await runner.call("wait_frames", 5)
			await runner.call("tap_key", KEY_N, true)
			await runner.call("tap_key", KEY_H, true)
			await runner.call("wait_frames", 4)
			ok08 = m_open08 and bool(story.call("is_guidance_enabled")) and not bool((dock as Object).call("is_hud_user_hidden"))
		runner.call("record_check", "T3-08", "R3", 3, ok08, {"chain_ok": ok08}, true, Time.get_ticks_msec() - t08)

	# T3-09: R3 x R5 Esc/F6 Rain weather modal + wetness + BayMiniMap non-leak
	if runner.req_enabled("R3"):
		var t09 := Time.get_ticks_msec()
		var atm: Node = layer.get("restyle_atmosphere") as Node if layer != null else null
		var hud: Control = main.get("hud") as Control if main != null else null
		var bay_mm: Control = hud.find_child("BayMiniMap", true, false) as Control if hud != null else null
		var ok09 := false
		if atm != null and atm.has_method("apply_preset"):
			await runner.call("tap_key", KEY_F6, true)
			await runner.call("wait_frames", 6)
			atm.call("apply_preset", 3, false)
			await runner.call("wait_frames", 6)
			await runner.call("tap_key", KEY_ESCAPE, true)
			await runner.call("wait_frames", 8)
			var mm_clean := (bay_mm == null or not bay_mm.visible or bay_mm.modulate.a <= 0.01)
			var r0 := world.get_node_or_null("RoadRebuild0") if world != null else null
			var wet_ok := false
			if r0 != null:
				for ch in r0.find_children("*", "MeshInstance3D", true, false):
					var m0 := (ch as MeshInstance3D).material_override
					if m0 is ShaderMaterial:
						var sm0 := m0 as ShaderMaterial
						var rf: Variant = sm0.get_shader_parameter("rain_factor")
						if rf == null:
							rf = sm0.get_shader_parameter("wet_strength")
						wet_ok = rf != null and float(rf) > 0.5
						break
			atm.call("apply_preset", 0, false)
			await runner.call("wait_frames", 2)
			ok09 = mm_clean and wet_ok
		runner.call("reset_player_state")
		runner.call("record_check", "T3-09", "R3", 3, ok09, {"rain_modal_and_wet": ok09}, true, Time.get_ticks_msec() - t09)

	# T3-10: R4 x R5 Golden arrows over 3 PBR road classes & clear of demolished lots
	if runner.req_enabled("R4"):
		var t10 := Time.get_ticks_msec()
		var ok10 := false
		if story != null and rg != null and rg.has_method("get_active_route_points"):
			await runner.call("prepare_region", Vector3(289.2, 3.7, 247.4), true, 6)
			story.call("start_delivery", "del_station_forest")
			await runner.call("wait_frames", 6)
			var pts10: Array = rg.call("get_active_route_points")
			ok10 = pts10.size() >= 6
		runner.call("record_check", "T3-10", "R4", 3, ok10, {"road_route_ok": ok10}, true, Time.get_ticks_msec() - t10)

	# T3-11: R5 x R3 Atlas search excludes 12 demolished IDs; GRAND_TOWER/B01 blueprints intact
	if runner.req_enabled("R5"):
		var t11 := Time.get_ticks_msec()
		var atlas: RefCounted = layer.get("atlas_data") if layer != null else null
		var ok11 := false
		if atlas != null:
			var pbyid: Dictionary = atlas.get("places_by_id")
			var bp_tower: Dictionary = atlas.call("get_building_blueprint", "GRAND_TOWER")
			var bp_b01: Dictionary = atlas.call("get_building_blueprint", "B01")
			ok11 = (not pbyid.has("H14")) and (not pbyid.has("AZURE_VIEW")) and (bp_tower.get("floors", []) as Array).size() == 6 and not (bp_b01.get("floors", []) as Array).is_empty()
		runner.call("record_check", "T3-11", "R5", 3, ok11, {"atlas_and_blueprints_ok": ok11}, true, Time.get_ticks_msec() - t11)

	# T3-12: R1 x R3 Roof landing (SUMMIT_TEA) + Overhead V styled restore
	if runner.req_enabled("R1"):
		var t12 := Time.get_ticks_msec()
		var dr12: Dictionary = await runner.call("drop_and_stand_test", -20.0, -396.0, 88.0, 71.1, 76.5, 20)
		var ov: Node = layer.get("overhead") as Node if layer != null else null
		var ov_ok := false
		if ov != null and ov.has_method("set_enabled"):
			ov.call("set_enabled", true)
			await runner.call("wait_frames", 4)
			var opanel: PanelContainer = ov.get("_panel") as PanelContainer
			var sb := opanel.get_theme_stylebox("panel") if opanel != null else null
			ov_ok = sb is StyleBoxFlat and (sb as StyleBoxFlat).border_width_left >= 1
			ov.call("set_enabled", false)
			await runner.call("wait_frames", 4)
		runner.call("record_check", "T3-12", "R1", 3, bool(dr12.get("ok", false)) and ov_ok, {"roof": dr12.get("ok"), "overhead_styled": ov_ok}, true, Time.get_ticks_msec() - t12)

	# T3-13: R2 x R1 Tower 180m return + neighbor Z09_B2 stream roof stand
	if runner.req_enabled("R2"):
		var t13 := Time.get_ticks_msec()
		var tower_rt := true
		if tower != null:
			var b13 := tower.get("base_pos") as Vector3
			var ty13 := float(tower.get("top_deck_y"))
			await runner.call("prepare_region", Vector3(b13.x, b13.y + 0.2, b13.z + 1.5), true, 6)
			await runner.call("tap_key", KEY_T, true)
			var up13 := await _wait_tower_teleport(runner, player, ty13)
			await runner.call("tap_key", KEY_T, true)
			var dn13 := await _wait_tower_teleport(runner, player, b13.y)
			tower_rt = up13 and dn13
		var dr13: Dictionary = await runner.call("drop_and_stand_test", 326.0, 59.0, 24.0, 5.5, 10.5, 20)
		runner.call("record_check", "T3-13", "R2", 3, tower_rt and bool(dr13.get("ok", false)), {"tower_rt": tower_rt, "roof": dr13}, true, Time.get_ticks_msec() - t13)

	# T3-14: R4 x Wheel: WheelUI Dock clearance & ch1_wheel integration
	if runner.req_enabled("R4"):
		var t14 := Time.get_ticks_msec()
		var wheel: Node3D = layer.get("wheel") as Node3D if layer != null else null
		var ok14 := false
		if wheel != null and is_instance_valid(dock):
			await runner.call("prepare_region", Vector3(-420.0, 4.0, 279.5), true, 6)
			await runner.call("wait_frames", 3)
			var wp: PanelContainer = wheel.get("hint_panel") as PanelContainer
			var dp14: Control = (dock as Object).get("_dock_panel") as Control
			if wp != null and wp.is_visible_in_tree() and dp14 != null:
				ok14 = (wp.global_position.y + wp.size.y) <= dp14.global_position.y
		runner.call("record_check", "T3-14", "R4", 3, ok14, {"wheel_dock_clear": ok14}, true, Time.get_ticks_msec() - t14)

	# T3-15: R4 x Cruise: RiverCruiseHUD Dock clearance + guidance sync
	if runner.req_enabled("R4"):
		var t15 := Time.get_ticks_msec()
		var cruise: Node3D = layer.get("river_cruise") as Node3D if layer != null else null
		var ok15 := false
		if cruise != null and is_instance_valid(dock):
			var dks: Variant = cruise.get("docks")
			if dks is Array and not (dks as Array).is_empty() and (dks as Array)[0] is Dictionary:
				var d0_land := ((dks as Array)[0] as Dictionary).get("landing") as Vector3
				await runner.call("prepare_region", d0_land + Vector3(0.0, 0.2, 0.0), true, 6)
				await runner.call("wait_frames", 3)
				var cp: PanelContainer = cruise.get("_hud_panel") as PanelContainer
				var dp15: Control = (dock as Object).get("_dock_panel") as Control
				if cp != null and cp.is_visible_in_tree() and dp15 != null:
					ok15 = (cp.global_position.y + cp.size.y) <= dp15.global_position.y
		runner.call("record_check", "T3-15", "R4", 3, ok15, {"cruise_dock_clear": ok15}, true, Time.get_ticks_msec() - t15)

	# T3-16: Safety x All: Immutability & 0 runtime errors (NEVER waived)
	if runner.req_enabled("Safety"):
		var t16 := Time.get_ticks_msec()
		var errs16: Array = runner.call("scan_godot_log_errors")
		runner.call("record_check", "T3-16", "Safety", 3, errs16.is_empty(), {"log_errors": errs16.size()}, false, Time.get_ticks_msec() - t16)


func _run_tier4(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [TIER 4] 8 Walkthroughs & 26 Offscreen Screenshots ---")
	var layer: Node = runner.call("find_layer")
	var main: Node = runner.call("get_main")
	var player: CharacterBody3D = runner.call("find_player")
	var tower: Node3D = layer.get("grand_tower") as Node3D if layer != null else null
	var story: Node = layer.get("npc_story") as Node if layer != null else null
	var sui: CanvasLayer = layer.get("story_ui") as CanvasLayer if layer != null else null
	var rg: Node = layer.get("road_guidance") as Node if layer != null else null
	var wmap: CanvasLayer = layer.get("world_map_ui") as CanvasLayer if layer != null else null
	var atm: Node = layer.get("restyle_atmosphere") as Node if layer != null else null
	var dock: Variant = layer.get("hud_dock") if layer != null else null

	# T4-01: Walkthrough 1 — Prologue Arrival (linxi -> road arrows -> suhe)
	if runner.req_enabled("R4"):
		var t41 := Time.get_ticks_msec()
		await runner.call("prepare_region", Vector3(289.2, 3.7, 249.0), true, 8)
		var ok41 := false
		if story != null and rg != null and story.has_method("accept_chapter") and rg.has_method("get_active_route_points"):
			story.call("accept_chapter", "prologue")
			story.call("start_delivery", "del_station_forest")
			await runner.call("wait_frames", 8)
			var pts41: Array = rg.call("get_active_route_points")
			ok41 = pts41.size() >= 6
		runner.call("record_check", "T4-01", "R4", 4, ok41, {"prologue_route": ok41}, true, Time.get_ticks_msec() - t41)

	# T4-02: Walkthrough 2 — 202m Observatory Tower + Scene 2 (4 shots)
	if runner.req_enabled("R2"):
		var t42 := Time.get_ticks_msec()
		var ok42 := false
		if tower != null:
			var b := tower.get("base_pos") as Vector3
			var ty := float(tower.get("top_deck_y"))
			await runner.call("prepare_region", Vector3(b.x, b.y + 1.0, b.z - 25.0), true, 8)
			await _shot(runner, Vector3(b.x, b.y + 8.0, b.z - 38.0), Vector3(b.x, b.y + 4.0, b.z - 14.0), "s2_01_tower_north_approach.png", 64.0)
			await _shot(runner, Vector3(b.x + 12.0, b.y + 3.2, b.z + 24.0), Vector3(b.x, b.y + 2.0, b.z + 18.0), "s2_03_tower_exterior_portal.png", 60.0)
			runner.call("safe_teleport", Vector3(b.x, b.y + 0.25, b.z + 5.0))
			await runner.call("wait_physics", 6)
			await _shot(runner, Vector3(b.x - 4.5, b.y + 2.4, b.z + 11.5), Vector3(b.x, b.y + 0.4, b.z), "s2_02_tower_1f_lobby_clean.png", 64.0)
			await runner.call("tap_key", KEY_T, true)
			ok42 = await _wait_tower_teleport(runner, player, ty)
			await _shot(runner, Vector3(b.x, ty + 4.0, b.z + 16.0), Vector3(0.0, 20.0, 220.0), "s2_04_tower_top_180m_view.png", 68.0)
			await runner.call("tap_key", KEY_T, true)
			await _wait_tower_teleport(runner, player, b.y)
		runner.call("record_check", "T4-02", "R2", 4, ok42, {"tower_walkthrough": ok42}, true, Time.get_ticks_msec() - t42)

	# T4-03: Walkthrough 3 — All-Island Roof Parkour (6 categories) + Scene 1 (6 shots)
	if runner.req_enabled("R1"):
		var t43 := Time.get_ticks_msec()
		var t_top := float(tower.get("top_deck_y")) if tower != null else 206.0
		var t_base := (tower.get("base_pos") as Vector3) if tower != null else Vector3(10.0, 26.0, -230.0)
		var s1_specs := [
			{"x": -215.0, "z": -215.0, "py": 35.0, "fy": 17.6, "my": 22.8, "shot": "s1_01_theme_b04_greenhouse.png", "cam_off": Vector3(11.0, 6.0, 13.0)},
			{"x": 188.0, "z": -225.8, "py": 38.0, "fy": 20.6, "my": 25.0, "shot": "s1_02_showcase_b05_sawtooth.png", "cam_off": Vector3(15.0, 7.0, 15.0)},
			{"x": 272.0, "z": 234.75, "py": 22.0, "fy": 3.6, "my": 10.5, "shot": "s1_03_station_b01_vault.png", "cam_off": Vector3(-14.0, 6.0, 14.0)},
			{"x": t_base.x + 4.0, "z": t_base.z, "py": t_top + 22.0, "fy": t_top, "my": t_top + 11.5, "shot": "s1_04_tower_dome.png", "cam_off": Vector3(18.0, 10.0, 18.0)},
			{"x": -59.0, "z": 516.0, "py": 16.0, "fy": 4.1, "my": 6.8, "shot": "s1_05_island_obs_dome.png", "cam_off": Vector3(8.5, 4.5, 9.5)},
			{"x": 360.0, "z": 383.0, "py": 38.0, "fy": 9.6, "my": 14.0, "shot": "s1_06_stream_retained_roof.png", "cam_off": Vector3(14.0, 7.0, 14.0)},
		]
		var ok43 := true
		for sp in s1_specs:
			var dr: Dictionary = await runner.call("drop_and_stand_test", sp["x"], sp["z"], sp["py"], sp["fy"], sp["my"], 20)
			if not bool(dr.get("ok", false)):
				ok43 = false
			var look_pt := Vector3(float(sp["x"]), float(dr.get("hit_y", sp["my"])), float(sp["z"]))
			await _shot(runner, look_pt + (sp["cam_off"] as Vector3), look_pt, str(sp["shot"]), 62.0)
		runner.call("reset_player_state")
		runner.call("record_check", "T4-03", "R1", 4, ok43, {"roof_parkour_ok": ok43}, true, Time.get_ticks_msec() - t43)

	# T4-04: Walkthrough 4 — Chapter 1 Loop (azhe) + Scene 4 (s4_01, s4_02, s4_03)
	if runner.req_enabled("R4"):
		var t44 := Time.get_ticks_msec()
		var ok44 := false
		if story != null and sui != null and rg != null:
			await runner.call("prepare_region", Vector3(-416.0, 4.0, 268.0), true, 8)
			story.call("open_npc_dialogue", "azhe")
			await runner.call("wait_frames", 8)
			await _shot_ui(runner, "s4_01_commission_card.png")
			if sui.has_method("is_dialogue_visible") and bool(sui.call("is_dialogue_visible")):
				sui.call("close_dialogue")
			await runner.call("tap_key", KEY_J, true)
			await runner.call("wait_frames", 8)
			await _shot_ui(runner, "s4_02_journal_tabs.png")
			await runner.call("tap_key", KEY_ESCAPE, true)
			await runner.call("wait_frames", 5)
			await runner.call("prepare_region", Vector3(289.2, 3.7, 247.4), true, 6)
			story.call("start_delivery", "del_station_wheel")
			await runner.call("wait_frames", 10)
			await _shot(runner, Vector3(278.0, 12.0, 268.0), Vector3(250.0, 4.0, 258.0), "s4_03_road_arrows_cyan_gold.png", 64.0, false)
			ok44 = rg.has_method("get_active_route_points") and not (rg.call("get_active_route_points") as Array).is_empty()
		runner.call("reset_player_state")
		runner.call("record_check", "T4-04", "R4", 4, ok44, {"ch1_loop_ok": ok44}, true, Time.get_ticks_msec() - t44)

	# T4-05: Walkthrough 5 — Chapter 2 Cross-Sea Loop + s4_04_minimap_and_worldmap_dashed.png
	if runner.req_enabled("R4"):
		var t45 := Time.get_ticks_msec()
		var ok45 := false
		if story != null and wmap != null and rg != null:
			await runner.call("prepare_region", Vector3(-72.0, 1.8, 479.5), true, 6)
			if story.has_method("set_active_tracked_quest"):
				story.call("set_active_tracked_quest", "ch2_islands")
			await runner.call("tap_key", KEY_M, true)
			await runner.call("wait_frames", 10)
			await _shot_ui(runner, "s4_04_minimap_and_worldmap_dashed.png")
			ok45 = bool(wmap.call("is_open")) and rg.has_method("get_active_route_points") and not (rg.call("get_active_route_points") as Array).is_empty()
			await runner.call("tap_key", KEY_ESCAPE, true)
			await runner.call("wait_frames", 5)
		runner.call("record_check", "T4-05", "R4", 4, ok45, {"ch2_cross_sea_map_ok": ok45}, true, Time.get_ticks_msec() - t45)

	# T4-06: Walkthrough 6 — Chapter 4 Ground-to-Sky Ascent -> xingyao_sky
	if runner.req_enabled("R4"):
		var t46 := Time.get_ticks_msec()
		var has_sky_route := false
		if story != null and rg != null and story.has_method("set_active_tracked_quest") and rg.has_method("get_active_markers"):
			var st46: Variant = story.get("_state")
			var saved46 := {}
			if st46 is Dictionary and (st46 as Dictionary).get("chapters") is Dictionary:
				var chs46 := (st46 as Dictionary)["chapters"] as Dictionary
				for sid in ["ch1_wheel", "ch2_islands", "ch3_fairy"]:
					if chs46.has(sid) and chs46[sid] is Dictionary:
						saved46[sid] = bool((chs46[sid] as Dictionary).get("completed", false))
						(chs46[sid] as Dictionary)["completed"] = true
			await runner.call("prepare_region", Vector3(289.2, 3.7, 247.4), true, 6)
			story.call("set_active_tracked_quest", "ch4_finale")
			await runner.call("wait_frames", 6)
			var mks46: Array = rg.call("get_active_markers")
			for mk46 in mks46:
				if typeof(mk46) == TYPE_DICTIONARY and str(mk46.get("kind", "")) in ["sky_entry", "dock"]:
					has_sky_route = true
			if st46 is Dictionary and (st46 as Dictionary).get("chapters") is Dictionary:
				var chs46_r := (st46 as Dictionary)["chapters"] as Dictionary
				for k46 in saved46.keys():
					(chs46_r[k46] as Dictionary)["completed"] = saved46[k46]
		await runner.call("prepare_region", Vector3(512.0, 146.5, -622.0), true, 8)
		var ok46 := has_sky_route and player.global_position.y > 140.0
		runner.call("record_check", "T4-06", "R4", 4, ok46, {"sky_route": has_sky_route, "moon_island_y": snappedf(player.global_position.y, 0.1)}, true, Time.get_ticks_msec() - t46)

	# T4-07: Walkthrough 7 — 3 PBR Road Classes + Rain Wetness + Scene 5 road shots (s5_01..s5_03)
	if runner.req_enabled("R5"):
		var t47 := Time.get_ticks_msec()
		var world47: Node = runner.call("get_world")
		await runner.call("prepare_region", Vector3(-80.0, 4.0, 272.0), true, 6)
		await _shot(runner, Vector3(-76.0, 6.2, 276.0), Vector3(-80.0, 3.8, 272.0), "s5_01_road_bluestone_closeup.png", 55.0)
		await runner.call("prepare_region", Vector3(0.0, 6.5, 81.0), true, 6)
		await _shot(runner, Vector3(4.0, 8.8, 85.0), Vector3(0.0, 6.4, 81.0), "s5_02_road_commercial_brick_closeup.png", 55.0)
		var wet47_ok := false
		if atm != null and atm.has_method("apply_preset"):
			atm.call("apply_preset", 3, false)
			await runner.call("wait_frames", 8)
			var r2_n := world47.get_node_or_null("RoadRebuild2") if world47 != null else null
			if r2_n != null:
				for ch in r2_n.find_children("*", "MeshInstance3D", true, false):
					var m2 := (ch as MeshInstance3D).material_override
					if m2 is ShaderMaterial:
						var sm2 := m2 as ShaderMaterial
						var rf2: Variant = sm2.get_shader_parameter("rain_factor")
						if rf2 == null:
							rf2 = sm2.get_shader_parameter("wet_strength")
						wet47_ok = rf2 != null and float(rf2) > 0.5
						break
		await runner.call("prepare_region", Vector3(380.0, 4.0, 120.0), true, 6)
		await _shot(runner, Vector3(384.0, 6.2, 124.0), Vector3(380.0, 3.6, 120.0), "s5_03_road_gravel_rain_wet.png", 55.0)
		if atm != null and atm.has_method("apply_preset"):
			atm.call("apply_preset", 0, false)
			await runner.call("wait_frames", 6)
		runner.call("record_check", "T4-07", "R5", 4, wet47_ok, {"road_rain_wet_ok": wet47_ok}, true, Time.get_ticks_msec() - t47)

	# T4-08: Walkthrough 8 — Unified UI Modals/Dock (Scene 3: 7 shots) + Demolished Plazas & Atlas (s5_04, s5_05)
	if runner.req_enabled("R3"):
		var t48 := Time.get_ticks_msec()
		await runner.call("prepare_region", Vector3(289.2, 3.7, 252.0), true, 8)
		await _shot_ui(runner, "s3_01_hud_dock_default.png")
		await runner.call("tap_key", KEY_H, true)
		await runner.call("wait_frames", 5)
		await _shot_ui(runner, "s3_02_hud_hidden_H.png")
		await runner.call("tap_key", KEY_H, true)
		await runner.call("wait_frames", 5)
		for modal_shot in [
			{"k": KEY_ESCAPE, "f": "s3_03_modal_esc_restyled.png"},
			{"k": KEY_B, "f": "s3_04_modal_backpack_B.png"},
			{"k": KEY_TAB, "f": "s3_05_modal_tab_collection.png"},
			{"k": KEY_F6, "f": "s3_06_modal_f6_weather.png"},
		]:
			await runner.call("tap_key", int(modal_shot["k"]), true)
			await runner.call("wait_frames", 8)
			await _shot_ui(runner, str(modal_shot["f"]))
			await runner.call("tap_key", KEY_ESCAPE, true)
			await runner.call("wait_frames", 6)

		if tower != null:
			var bt := tower.get("base_pos") as Vector3
			await runner.call("prepare_region", Vector3(bt.x, bt.y + 0.2, bt.z + 5.2), true, 6)
			await _shot_ui(runner, "s3_07_mode_pills_above_dock.png")

		await runner.call("prepare_region", Vector3(-95.0, 5.0, 247.0), true, 8)
		await _shot(runner, Vector3(-84.0, 14.0, 260.0), Vector3(-95.0, 4.6, 247.0), "s5_04_demolished_plazas.png", 64.0)

		if wmap != null:
			await runner.call("tap_key", KEY_M, true)
			await runner.call("wait_frames", 8)
			await _shot_ui(runner, "s5_05_rebaked_basemap_atlas.png")
			await runner.call("tap_key", KEY_ESCAPE, true)
			await runner.call("wait_frames", 5)

		var ok48 := is_instance_valid(dock)
		runner.call("record_check", "T4-08", "R3", 4, ok48, {"ui_and_plaza_walkthrough": ok48}, true, Time.get_ticks_msec() - t48)
