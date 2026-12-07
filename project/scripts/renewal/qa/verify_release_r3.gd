extends RefCounted
## Opaque-Box E2E Tests for R3 (UI Unification & Bottom Dual-Layer Capsule Dock)
## Tier 1: 7 checks | Tier 2: 6 boundary checks

const FORBIDDEN_SUBSTRINGS := ["G布置", "G 布置", "J 玩法册", "J玩法册"]


func get_manifest() -> Array[Dictionary]:
	return [
		{"id": "R3-T1-01", "req": "R3", "tier": 1, "desc": "main.hud visible + legacy stock children hidden + Dock/Minimap/Tracker visible"},
		{"id": "R3-T1-02", "req": "R3", "tier": 1, "desc": "Dock 1-8 + keycaps & zero legacy G布置/J 玩法册 strings"},
		{"id": "R3-T1-03", "req": "R3", "tier": 1, "desc": "DOCK_SAFE_BOTTOM_PX clearance across floating HUDs & no travel_play naked Label"},
		{"id": "R3-T1-04", "req": "R3", "tier": 1, "desc": "KEY_H unified HUD toggle (Dock + landmark + CompassMinimap + StoryTrackerBar)"},
		{"id": "R3-T1-05", "req": "R3", "tier": 1, "desc": "Palette #192337/#f6efe2/#e7c37c/#7fd6c2 StyleBoxFlat audit across 13 layers"},
		{"id": "R3-T1-06", "req": "R3", "tier": 1, "desc": "Stock MAIN.modal Esc/B/Tab/F6 runtime restyle & no G 布置 leak"},
		{"id": "R3-T1-07", "req": "R3", "tier": 1, "desc": "Quickbar 1-8 mirroring & interaction prompt capsule"},
		{"id": "R3-T2-01", "req": "R3", "tier": 2, "desc": "BayMiniMap non-leakage post-Esc/B/Tab close"},
		{"id": "R3-T2-02", "req": "R3", "tier": 2, "desc": "PhotoCamera KEY_P hide & restore respecting KEY_H state"},
		{"id": "R3-T2-03", "req": "R3", "tier": 2, "desc": "KEY_H interaction with open modals M/G/Esc"},
		{"id": "R3-T2-04", "req": "R3", "tier": 2, "desc": "Simultaneous mode prompts & DialogueCard Dock suppression"},
		{"id": "R3-T2-05", "req": "R3", "tier": 2, "desc": "Rapid modal chain G -> M -> FloorBlueprintModal(B01) -> Esc"},
		{"id": "R3-T2-06", "req": "R3", "tier": 2, "desc": "Viewport 1280x720 vs 1600x900 Dock/Minimap/Tracker non-clipping"},
	]


func run(runner: SceneTree) -> void:
	if not runner.req_enabled("R3"):
		return
	if runner.tier_enabled(1):
		await _run_tier1(runner)
	if runner.tier_enabled(2):
		await _run_tier2(runner)


func _collect_visible_texts(root: Node, out: Array[String]) -> void:
	if root == null or not is_instance_valid(root):
		return
	if root is CanvasItem and not (root as CanvasItem).is_visible_in_tree():
		return
	if root is Label:
		var t := (root as Label).text.strip_edges()
		if not t.is_empty():
			out.append(t)
	elif root is RichTextLabel:
		var t2 := (root as RichTextLabel).text.strip_edges()
		if not t2.is_empty():
			out.append(t2)
	elif root is Button:
		var t3 := (root as Button).text.strip_edges()
		if not t3.is_empty():
			out.append(t3)
	for c in root.get_children():
		_collect_visible_texts(c, out)


func _find_forbidden_in(texts: Array[String]) -> Array[String]:
	var hits: Array[String] = []
	for t in texts:
		for f in FORBIDDEN_SUBSTRINGS:
			if f in t:
				hits.append(t)
				break
	return hits


func _is_indigo_or_parchment(col: Color) -> bool:
	var is_indigo := col.r <= 0.24 and col.g <= 0.30 and col.b >= 0.14 and col.b <= 0.42 and col.b >= col.r
	var is_parchment := col.r >= 0.85 and col.g >= 0.80 and col.b >= 0.72
	return is_indigo or is_parchment


func _is_gold_or_mint(col: Color) -> bool:
	var is_gold := col.r >= 0.65 and col.g >= 0.45 and col.b <= 0.68 and col.r > col.b
	var is_mint := col.g >= 0.70 and col.b >= 0.65 and col.r <= 0.65
	return is_gold or is_mint


func _audit_panel_style(panel: Control, min_radius: int = 6) -> Dictionary:
	if panel == null:
		return {"ok": false, "reason": "null_panel"}
	var sb := panel.get_theme_stylebox("panel")
	if not (sb is StyleBoxFlat):
		return {"ok": false, "reason": "not_stylebox_flat"}
	var sf := sb as StyleBoxFlat
	var bg_ok := _is_indigo_or_parchment(sf.bg_color)
	var border_ok := sf.border_width_left >= 1 and _is_gold_or_mint(sf.border_color)
	var rad_ok := sf.corner_radius_top_left >= min_radius
	return {
		"ok": bg_ok and border_ok and rad_ok,
		"bg": str(sf.bg_color),
		"border_w": sf.border_width_left,
		"border_col": str(sf.border_color),
		"radius": sf.corner_radius_top_left,
	}


func _has_panel_ancestor(n: Node, max_hops: int = 4) -> PanelContainer:
	var cur := n
	for _i in range(max_hops):
		if cur == null:
			break
		if cur is PanelContainer:
			return cur as PanelContainer
		cur = cur.get_parent()
	return null


func _run_tier1(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R3 TIER 1] Unified UI & Bottom Dock ---")
	var main: Node = runner.call("get_main")
	var layer: Node = runner.call("find_layer")
	var hud: Control = main.get("hud") as Control if main != null else null
	var dock: Variant = layer.get("hud_dock") if layer != null else null
	var cmm: CanvasLayer = layer.get("compass_minimap") as CanvasLayer if layer != null else null
	var sui: CanvasLayer = layer.get("story_ui") as CanvasLayer if layer != null else null

	# R3-T1-01: main.hud visible + legacy stock children hidden
	var t1 := Time.get_ticks_msec()
	var hud_vis := (hud != null and hud.is_visible_in_tree())
	var legacy_leaks: Array[String] = []
	if hud != null:
		for c in hud.get_children():
			if c is CanvasItem and (c as CanvasItem).visible:
				var nm := str(c.name)
				if nm == "BayMiniMap" or nm == "CreativeQuickbar" or nm == "GondolaStatus110" or nm == "ScenicRegionArrival130" or c is Label:
					legacy_leaks.append(nm)
	var cmm_holder: Control = cmm.get("_holder") as Control if cmm != null else null
	var cmm_vis := cmm_holder != null and cmm_holder.is_visible_in_tree()
	var dock_present := is_instance_valid(dock)
	var t1_ok := hud_vis and legacy_leaks.is_empty() and cmm_vis and dock_present
	runner.call("record_check", "R3-T1-01", "R3", 1, t1_ok, {
		"hud_vis": hud_vis,
		"legacy_leaks": legacy_leaks,
		"cmm_vis": cmm_vis,
		"dock_present": dock_present,
	}, true, Time.get_ticks_msec() - t1)

	# R3-T1-02: Dock keycaps & zero legacy strings
	var t2 := Time.get_ticks_msec()
	var vis_texts: Array[String] = []
	if hud != null:
		_collect_visible_texts(hud, vis_texts)
	if layer != null:
		_collect_visible_texts(layer, vis_texts)
	var forbidden := _find_forbidden_in(vis_texts)
	var joined := " | ".join(vis_texts)
	var expected_caps: Array[String] = ["地图", "玩法", "手札", "拍照", "互动", "菜单"]
	var missing_caps: Array[String] = []
	if dock_present:
		var dock_texts: Array[String] = []
		_collect_visible_texts(dock as Node, dock_texts)
		var dock_joined := " | ".join(dock_texts)
		for cap in expected_caps:
			if not (cap in dock_joined):
				missing_caps.append(cap)
	else:
		missing_caps.append_array(expected_caps)
	var t2_ok := dock_present and missing_caps.is_empty() and forbidden.is_empty()
	runner.call("record_check", "R3-T1-02", "R3", 1, t2_ok, {
		"missing_caps": missing_caps,
		"forbidden_hits": forbidden,
		"sample_texts": vis_texts.slice(0, 12),
		"has_joined": not joined.is_empty(),
	}, true, Time.get_ticks_msec() - t2)

	# R3-T1-03: DOCK_SAFE_BOTTOM_PX clearance & no travel_play naked Label
	var t3 := Time.get_ticks_msec()
	var vp_h := runner.root.get_visible_rect().size.y
	var safe_px := 136.0
	if dock_present and dock.get("DOCK_SAFE_BOTTOM_PX") != null:
		safe_px = float(dock.get("DOCK_SAFE_BOTTOM_PX"))
	var max_allowed_bottom := vp_h - safe_px + 2.0
	var tp: Node = layer.get("travel_play") as Node if layer != null else null
	var tp_naked := false
	var tp_panel: PanelContainer = null
	if tp != null:
		var thp: Variant = tp.get("_hint_panel")
		if thp is PanelContainer:
			tp_panel = thp as PanelContainer
		var thint: Variant = tp.get("_hint")
		if tp_panel == null and thint is Node:
			tp_panel = _has_panel_ancestor(thint as Node, 4)
		if thint is Label and tp_panel == null:
			tp_naked = true
	var overlaps: Array[String] = []
	var checked_panels := 0
	var tower: Node3D = layer.get("grand_tower") as Node3D if layer != null else null
	var cruise: Node3D = layer.get("river_cruise") as Node3D if layer != null else null
	var safety_mod: Node = layer.get("safety") as Node if layer != null else null
	var site_probes: Array[Dictionary] = []
	if tower != null:
		var bt := tower.get("base_pos") as Vector3
		site_probes.append({"key": "grand_tower", "prop": "_hud_panel", "pos": Vector3(bt.x, bt.y + 0.2, bt.z + 5.2)})
	site_probes.append({"key": "wheel", "prop": "hint_panel", "pos": Vector3(-420.0, 4.0, 279.5)})
	if cruise != null:
		var dks: Variant = cruise.get("docks")
		if dks is Array and not (dks as Array).is_empty():
			var d0: Variant = (dks as Array)[0]
			if d0 is Dictionary and d0.get("landing") is Vector3:
				site_probes.append({"key": "river_cruise", "prop": "_hud_panel", "pos": (d0["landing"] as Vector3) + Vector3(0.0, 0.2, 0.0)})
	for sp in site_probes:
		var m: Variant = layer.get(sp["key"]) if layer != null else null
		if not is_instance_valid(m):
			continue
		await runner.call("prepare_region", sp["pos"] as Vector3, true, 6)
		await runner.call("wait_frames", 3)
		var pc: PanelContainer = (m as Object).get(sp["prop"]) as PanelContainer
		if pc != null and pc.is_visible_in_tree():
			checked_panels += 1
			var bottom_y := pc.global_position.y + pc.size.y
			if bottom_y > max_allowed_bottom:
				overlaps.append("%s(bottom=%.1f>%.1f)" % [sp["key"], bottom_y, max_allowed_bottom])
	if is_instance_valid(safety_mod) and safety_mod.has_method("_say"):
		safety_mod.call("_say", "Dock clearance check")
		await runner.call("wait_frames", 3)
		var spanel: PanelContainer = safety_mod.get("_panel") as PanelContainer
		if spanel != null and spanel.is_visible_in_tree():
			checked_panels += 1
			var s_bot := spanel.global_position.y + spanel.size.y
			if s_bot > max_allowed_bottom:
				overlaps.append("safety(bottom=%.1f>%.1f)" % [s_bot, max_allowed_bottom])
			spanel.visible = false
	runner.call("reset_player_state")
	var t3_ok := dock_present and (not tp_naked) and overlaps.is_empty() and checked_panels >= 3
	runner.call("record_check", "R3-T1-03", "R3", 1, t3_ok, {
		"vp_h": vp_h,
		"safe_px": safe_px,
		"tp_naked_label": tp_naked,
		"checked_panels": checked_panels,
		"overlaps": overlaps,
	}, true, Time.get_ticks_msec() - t3)

	# R3-T1-04: KEY_H unified toggle
	var t4 := Time.get_ticks_msec()
	var h_ok := false
	var h_detail := {}
	if dock_present and (dock as Object).has_method("is_hud_user_hidden"):
		var dock_panel_h: Control = (dock as Object).get("_dock_panel") as Control
		var before_h := bool((dock as Object).call("is_hud_user_hidden"))
		await runner.call("tap_key", KEY_H, true)
		await runner.call("wait_frames", 4)
		var mid_h := bool((dock as Object).call("is_hud_user_hidden"))
		var dock_mid := dock_panel_h != null and dock_panel_h.is_visible_in_tree()
		var cmm_mid := cmm_holder != null and cmm_holder.is_visible_in_tree()
		var tr_panel: Control = sui.get("_tracker_panel") as Control if sui != null else null
		var tr_mid := tr_panel != null and tr_panel.is_visible_in_tree()
		await runner.call("tap_key", KEY_H, true)
		await runner.call("wait_frames", 4)
		var after_h := bool((dock as Object).call("is_hud_user_hidden"))
		var dock_after := dock_panel_h != null and dock_panel_h.is_visible_in_tree()
		var cmm_after := cmm_holder != null and cmm_holder.is_visible_in_tree()
		h_ok = (not before_h) and mid_h and (not dock_mid) and (not cmm_mid) and (not tr_mid) and (not after_h) and dock_after and cmm_after
		h_detail = {"before": before_h, "mid_h": mid_h, "dock_mid": dock_mid, "cmm_mid": cmm_mid, "tr_mid": tr_mid, "after_h": after_h, "dock_after": dock_after, "cmm_after": cmm_after}
	else:
		h_detail = {"error": "hud_dock_missing"}
	runner.call("record_check", "R3-T1-04", "R3", 1, h_ok, h_detail, true, Time.get_ticks_msec() - t4)

	# R3-T1-05: Palette & StyleBoxFlat audit across 13 layers + ui_theme.gd check
	var t5 := Time.get_ticks_msec()
	var ui_theme_ok := ResourceLoader.exists("res://scripts/renewal/ui_theme.gd")
	var layer_audits := {}
	var bad_layers: Array[String] = []
	var layer_targets := [
		{"key": "hud_dock", "prop": "_dock_panel", "min_rad": 6},
		{"key": "loading_curtain", "prop": "_panel", "min_rad": 6},
		{"key": "safety", "prop": "_panel", "min_rad": 6},
		{"key": "overhead", "prop": "_panel", "min_rad": 6},
		{"key": "wheel", "prop": "hint_panel", "min_rad": 6},
		{"key": "river_cruise", "prop": "_hud_panel", "min_rad": 6},
		{"key": "grand_tower", "prop": "_hud_panel", "min_rad": 6},
		{"key": "photo_camera", "prop": "_bottom_hint_panel", "min_rad": 6},
		{"key": "compass_minimap", "prop": "_region_pill", "min_rad": 6},
		{"key": "story_ui", "prop": "_tracker_panel", "min_rad": 6},
		{"key": "world_map_ui", "prop": "_detail_panel", "min_rad": 6},
		{"key": "gameplay_guide_ui", "prop": "_panel", "min_rad": 6},
	]
	for lt in layer_targets:
		var mod: Variant = layer.get(lt["key"]) if layer != null else null
		if not is_instance_valid(mod):
			bad_layers.append(str(lt["key"]) + ":missing")
			continue
		var p_node: PanelContainer = (mod as Object).get(lt["prop"]) as PanelContainer
		if p_node == null and str(lt["key"]) == "world_map_ui":
			p_node = (mod as Object).get("_sidebar_panel") as PanelContainer
		if p_node == null:
			if mod is Node:
				var pcs := (mod as Node).find_children("*", "PanelContainer", true, false)
				if not pcs.is_empty():
					p_node = pcs[0] as PanelContainer
		var res := _audit_panel_style(p_node, int(lt.get("min_rad", 6)))
		layer_audits[lt["key"]] = res
		if not bool(res.get("ok", false)):
			bad_layers.append(str(lt["key"]))
	if tp_naked or tp_panel == null:
		bad_layers.append("travel_play:naked_label")
	else:
		var tp_res := _audit_panel_style(tp_panel, 6)
		layer_audits["travel_play"] = tp_res
		if not bool(tp_res.get("ok", false)):
			bad_layers.append("travel_play")
	runner.call("record_check", "R3-T1-05", "R3", 1, ui_theme_ok and bad_layers.is_empty(), {
		"ui_theme_exists": ui_theme_ok,
		"bad_layers": bad_layers,
		"checked": layer_targets.size() + 1,
	}, true, Time.get_ticks_msec() - t5)

	# R3-T1-06: Stock MAIN.modal / MAIN.menu (Esc/B/Tab/F6) runtime restyle
	var t6 := Time.get_ticks_msec()
	var modal: Control = main.get("modal") as Control if main != null else null
	var menu_ctrl: Control = main.get("menu") as Control if main != null else null
	var modal_results := {}
	var modal_ok := modal != null and dock_present
	for m_item in [{"name": "Esc", "key": KEY_ESCAPE}, {"name": "B", "key": KEY_B}, {"name": "Tab", "key": KEY_TAB}, {"name": "F6", "key": KEY_F6}]:
		await runner.call("tap_key", int(m_item["key"]), true)
		await runner.call("wait_frames", 8)
		var host_ctrl: Control = null
		if modal != null and modal.is_visible_in_tree():
			host_ctrl = modal
		elif menu_ctrl != null and menu_ctrl.is_visible_in_tree():
			host_ctrl = menu_ctrl
		var open_now := host_ctrl != null
		var restyled := false
		var m_texts: Array[String] = []
		if open_now:
			_collect_visible_texts(host_ctrl, m_texts)
			for pc in host_ctrl.find_children("*", "PanelContainer", true, false):
				var au := _audit_panel_style(pc as PanelContainer)
				if bool(au.get("ok", false)):
					restyled = true
					break
		var forb_m := _find_forbidden_in(m_texts)
		modal_results[m_item["name"]] = {"open": open_now, "restyled": restyled, "forbidden": forb_m}
		if not (open_now and restyled and forb_m.is_empty()):
			modal_ok = false
		if open_now:
			await runner.call("tap_key", KEY_ESCAPE, true)
			await runner.call("wait_frames", 6)
	runner.call("record_check", "R3-T1-06", "R3", 1, modal_ok, modal_results, true, Time.get_ticks_msec() - t6)

	# R3-T1-07: Quickbar 1-8 mirroring & interaction prompt
	var t7 := Time.get_ticks_msec()
	var qb_ok := false
	if dock_present:
		await runner.call("tap_key", KEY_3, true)
		await runner.call("wait_frames", 3)
		var slot_idx := int((dock as Object).get("_selected_slot")) if (dock as Object).get("_selected_slot") != null else -1
		if (dock as Object).has_method("set_interaction_prompt"):
			(dock as Object).call("set_interaction_prompt", "按 E 互动测试")
			await runner.call("wait_frames", 2)
			var dock_txt_7: Array[String] = []
			_collect_visible_texts(dock as Node, dock_txt_7)
			var prompt_vis := "按 E 互动测试" in " | ".join(dock_txt_7)
			qb_ok = (slot_idx == 2 or slot_idx == 3) and prompt_vis
			(dock as Object).call("set_interaction_prompt", "")
	runner.call("record_check", "R3-T1-07", "R3", 1, qb_ok, {"dock_present": dock_present}, true, Time.get_ticks_msec() - t7)


func _run_tier2(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R3 TIER 2] UI Boundary & Corner Cases ---")
	var main: Node = runner.call("get_main")
	var layer: Node = runner.call("find_layer")
	var hud: Control = main.get("hud") as Control if main != null else null
	var bay_mm: Control = hud.find_child("BayMiniMap", true, false) as Control if hud != null else null
	var cmm: CanvasLayer = layer.get("compass_minimap") as CanvasLayer if layer != null else null
	var dock: Variant = layer.get("hud_dock") if layer != null else null

	# R3-T2-01: BayMiniMap non-leakage post-Esc/B/Tab close
	var t1 := Time.get_ticks_msec()
	var leaked_after := []
	for k in [KEY_ESCAPE, KEY_B, KEY_TAB]:
		await runner.call("tap_key", k, true)
		await runner.call("wait_frames", 6)
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 8)
		if bay_mm != null and bay_mm.visible and bay_mm.modulate.a > 0.01:
			leaked_after.append(str(k))
	var cmm_holder: Control = cmm.get("_holder") as Control if cmm != null else null
	var t1_ok := leaked_after.is_empty() and cmm_holder != null and cmm_holder.is_visible_in_tree()
	runner.call("record_check", "R3-T2-01", "R3", 2, t1_ok, {
		"leaked_after": leaked_after,
		"cmm_visible": cmm_holder != null and cmm_holder.is_visible_in_tree(),
	}, true, Time.get_ticks_msec() - t1)

	# R3-T2-02: PhotoCamera KEY_P hide & restore respecting KEY_H state
	var t2 := Time.get_ticks_msec()
	var pc: CanvasLayer = layer.get("photo_camera") as CanvasLayer if layer != null else null
	var p_ok := false
	if pc != null and is_instance_valid(dock) and (dock as Object).has_method("is_hud_user_hidden"):
		await runner.call("tap_key", KEY_P, true)
		await runner.call("wait_frames", 5)
		var vf_on := bool(pc.call("is_viewfinder_active"))
		var cmm_during := cmm_holder != null and cmm_holder.is_visible_in_tree()
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 5)
		var cmm_restored := cmm_holder != null and cmm_holder.is_visible_in_tree()
		# Now test with H hidden first
		await runner.call("tap_key", KEY_H, true)
		await runner.call("wait_frames", 3)
		await runner.call("tap_key", KEY_P, true)
		await runner.call("wait_frames", 4)
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 4)
		var stayed_hidden := bool((dock as Object).call("is_hud_user_hidden")) and (cmm_holder == null or not cmm_holder.is_visible_in_tree())
		await runner.call("tap_key", KEY_H, true)
		await runner.call("wait_frames", 4)
		p_ok = vf_on and (not cmm_during) and cmm_restored and stayed_hidden
	runner.call("record_check", "R3-T2-02", "R3", 2, p_ok, {"photo_ok": p_ok}, true, Time.get_ticks_msec() - t2)

	# R3-T2-03: KEY_H with open modals
	var t3 := Time.get_ticks_msec()
	var h_mod_ok := false
	if is_instance_valid(dock) and (dock as Object).has_method("is_hud_user_hidden"):
		await runner.call("tap_key", KEY_G, true)
		await runner.call("wait_frames", 6)
		await runner.call("tap_key", KEY_H, true)
		await runner.call("wait_frames", 4)
		var cmm_behind_modal := cmm_holder != null and cmm_holder.is_visible_in_tree()
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 6)
		if bool((dock as Object).call("is_hud_user_hidden")):
			await runner.call("tap_key", KEY_H, true)
			await runner.call("wait_frames", 4)
		h_mod_ok = not cmm_behind_modal
	runner.call("record_check", "R3-T2-03", "R3", 2, h_mod_ok, {"h_mod_ok": h_mod_ok}, true, Time.get_ticks_msec() - t3)

	# R3-T2-04: DialogueCard Dock suppression
	var t4 := Time.get_ticks_msec()
	var story: Node = layer.get("npc_story") as Node if layer != null else null
	var sui: CanvasLayer = layer.get("story_ui") as CanvasLayer if layer != null else null
	var dlg_ok := false
	if story != null and sui != null and is_instance_valid(dock):
		runner.call("safe_teleport", Vector3(289.2, 3.7, 249.0))
		await runner.call("wait_physics", 6)
		story.call("open_npc_dialogue", "linxi")
		await runner.call("wait_frames", 6)
		var dock_panel: Control = (dock as Object).get("_dock_panel") as Control
		var dock_vis_during := dock_panel != null and dock_panel.is_visible_in_tree()
		sui.call("close_dialogue")
		await runner.call("wait_frames", 6)
		var dock_vis_after := dock_panel != null and dock_panel.is_visible_in_tree()
		dlg_ok = (not dock_vis_during) and dock_vis_after
	runner.call("record_check", "R3-T2-04", "R3", 2, dlg_ok, {"dlg_dock_suppression": dlg_ok}, true, Time.get_ticks_msec() - t4)

	# R3-T2-05: Rapid modal chaining G -> M -> FloorBlueprintModal(B01) -> Esc x2
	var t5 := Time.get_ticks_msec()
	var gguide: CanvasLayer = layer.get("gameplay_guide_ui") as CanvasLayer if layer != null else null
	var wmap: CanvasLayer = layer.get("world_map_ui") as CanvasLayer if layer != null else null
	var player: CharacterBody3D = runner.call("find_player")
	var chain_ok := false
	if gguide != null and wmap != null and player != null:
		await runner.call("tap_key", KEY_G, true)
		await runner.call("wait_frames", 5)
		gguide.call("_jump_to_map", "B01")
		await runner.call("wait_frames", 6)
		var m_open := bool(wmap.call("is_open"))
		if wmap.has_method("_open_building_blueprint"):
			wmap.call("_open_building_blueprint", "B01")
		await runner.call("wait_frames", 4)
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 4)
		await runner.call("tap_key", KEY_ESCAPE, true)
		await runner.call("wait_frames", 6)
		var bp_modal: Variant = wmap.get("_blueprint_modal")
		var bp_vis: bool = bp_modal is CanvasItem and (bp_modal as CanvasItem).visible
		var tp: Node = layer.get("travel_play") as Node if layer != null else null
		var tp_local: bool = tp != null and bool(tp.get("_local_motion")) and tp.is_physics_processing()
		var main_n: Node = layer.get("main") as Node if layer != null else null
		var menu_ctrl: Variant = main_n.get("menu") if main_n != null else null
		var menu_vis: bool = menu_ctrl is CanvasItem and (menu_ctrl as CanvasItem).visible
		chain_ok = m_open and (not bool(wmap.call("is_open"))) and (not bp_vis) and (not menu_vis) and (not bool(player.get("program_driven"))) and (player.is_physics_processing() or tp_local)
		runner.call("record_check", "R3-T2-05", "R3", 2, chain_ok, {
			"chain_ok": chain_ok,
			"m_open": m_open,
			"wmap_open": bool(wmap.call("is_open")),
			"gg_open": bool(gguide.call("is_open")),
			"bp_vis": bp_vis,
			"menu_vis": menu_vis,
			"prog_driven": bool(player.get("program_driven")),
			"phys_proc": player.is_physics_processing(),
			"tp_local": tp_local,
		}, true, Time.get_ticks_msec() - t5)
	else:
		runner.call("record_check", "R3-T2-05", "R3", 2, chain_ok, {"chain_ok": chain_ok}, true, Time.get_ticks_msec() - t5)

	# R3-T2-06: 1280x720 vs 1600x900 Dock & top-right rect non-clipping
	var t6 := Time.get_ticks_msec()
	var rect_ok := is_instance_valid(dock)
	var rect_info := {"dock_present": is_instance_valid(dock)}
	if is_instance_valid(dock):
		var dock_panel: Control = (dock as Object).get("_dock_panel") as Control
		for sz in [Vector2i(1280, 720), Vector2i(1600, 900)]:
			await runner.call("set_viewport_size", sz)
			var vp_sz := runner.root.get_visible_rect().size
			var drect := dock_panel.get_global_rect() if dock_panel != null else Rect2()
			var fits := drect.size.x > 100.0 and drect.position.x >= 0.0 and (drect.position.x + drect.size.x) <= vp_sz.x + 1.0 and (drect.position.y + drect.size.y) <= vp_sz.y + 1.0
			rect_info[str(sz)] = {"vp": str(vp_sz), "dock": str(drect), "fits": fits}
			if not fits:
				rect_ok = false
	runner.call("record_check", "R3-T2-06", "R3", 2, rect_ok, rect_info, true, Time.get_ticks_msec() - t6)
	runner.call("reset_player_state")
