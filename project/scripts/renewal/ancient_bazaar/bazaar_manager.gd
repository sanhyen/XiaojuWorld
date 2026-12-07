extends Node3D
## 沧溟元宵古坊市总控管理器：挂载于 world 下「AncientBazaar」，统筹地形桥梁、古建、节庆人群、玩法及与星图/海恩院联动

const BazaarMatsScript = preload("res://scripts/renewal/ancient_bazaar/bazaar_materials.gd")
const TerrainScript = preload("res://scripts/renewal/ancient_bazaar/bazaar_terrain_and_bridges.gd")
const ArchScript = preload("res://scripts/renewal/ancient_bazaar/bazaar_architecture.gd")
const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")
const FestivalScript = preload("res://scripts/renewal/ancient_bazaar/bazaar_crowd_and_festival.gd")
const GameplayScript = preload("res://scripts/renewal/ancient_bazaar/bazaar_gameplay_and_npcs.gd")
const UiTheme = preload("res://scripts/renewal/ui_theme.gd")

var layer: Node
var mat_lib: RefCounted
var mats: Dictionary = {}

var terrain: Node3D
var arch: Node3D
var festival: Node3D
var gameplay: Node3D

var _hud_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _atmo_accum := 0.0
var _sleep_accum := 0.0
var _sector_awake := true
var _last_night := -1.0
var _last_sunset := -1.0


var _build_stage: int = 0
var _mount_substep: int = 0


func is_fully_ready() -> bool:
	return _build_stage >= 3


func setup(owner_layer: Node) -> void:
	for s in range(3):
		setup_stage(owner_layer, s)


func setup_stage(owner_layer: Node, st_idx: int) -> void:
	layer = owner_layer
	if st_idx == 0 and _build_stage < 1:
		_build_stage = 1
		set_process(false)
		mat_lib = BazaarMatsScript.new()
		mats = mat_lib.build_all()

		terrain = TerrainScript.new()
		terrain.name = "BazaarTerrainAndBridges"
		add_child(terrain)
		terrain.setup(layer, mats)
	elif st_idx == 1 and _build_stage < 2:
		if _build_stage < 1:
			setup_stage(owner_layer, 0)
		_build_stage = 2
		arch = ArchScript.new()
		arch.name = "BazaarArchitecture"
		add_child(arch)
		arch.setup(layer, mats)
	elif st_idx == 2 and _build_stage < 3:
		if _build_stage < 2:
			setup_stage(owner_layer, 1)
		_build_stage = 3
		festival = FestivalScript.new()
		festival.name = "BazaarFestivalCrowd"
		add_child(festival)
		festival.setup(layer, mats)

		gameplay = GameplayScript.new()
		gameplay.name = "BazaarGameplayAndNPCs"
		add_child(gameplay)
		gameplay.setup(layer, terrain, arch, festival, mats)

		_build_hud()
		_sync_atmosphere(true)
		set_process(true)
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("apply_tiered_culling_to_subtree"):
			disp.call("apply_tiered_culling_to_subtree", self, 160.0, 320.0, 760.0)
		var arch_s: Dictionary = arch.get_summary()
		var fest_s: Dictionary = festival.get_festival_status()
		print("ANCIENT_BAZAAR_V7_READY zone=CENTER_SOUTH_BAY area=120700m2 buildings=%d sample=%d stalls=%d npcs=%d visitors=%d parade=%d max_lights_per_bucket=%d" % [
		int(arch_s.get("shop_count", 0)),
		int(arch_s.get("sample_buildings", 0)),
		int(arch_s.get("stall_count", 0)),
		int(gameplay.get_progress_snapshot().get("npc_count", 0)),
		int(fest_s.get("visitor_count", 0)),
		int(fest_s.get("parade_count", 0)),
		int(fest_s.get("max_lights_per_bucket", 0)),
	])


func step_arch_build(owner_layer: Node) -> bool:
	layer = owner_layer
	if _build_stage < 1:
		setup_stage(owner_layer, 0)
	if arch == null:
		arch = ArchScript.new()
		arch.name = "BazaarArchitecture"
		add_child(arch)
		arch.begin_staged_build(layer, mats)
		return false
	if not arch.step_staged_build():
		return false
	_build_stage = maxi(_build_stage, 2)
	return true


func step_mount(owner_layer: Node) -> bool:
	layer = owner_layer
	if _build_stage >= 3:
		return true
	if _mount_substep == 0:
		set_process(false)
		if mat_lib == null:
			mat_lib = BazaarMatsScript.new()
		if not mat_lib.step_build_all(2):
			return false
		mats = mat_lib.mats
		if terrain == null:
			terrain = TerrainScript.new()
			terrain.name = "BazaarTerrainAndBridges"
			add_child(terrain)
		if not terrain.step_build(layer, mats):
			return false
		_build_stage = maxi(_build_stage, 1)
		_mount_substep = 1
		return false
	if _mount_substep == 1:
		if not step_arch_build(owner_layer):
			return false
		_mount_substep = 2
		return false
	if _mount_substep == 2:
		if festival == null:
			festival = FestivalScript.new()
			festival.name = "BazaarFestivalCrowd"
			add_child(festival)
			festival.setup(layer, mats)
		_mount_substep = 3
		return false
	if _mount_substep == 3:
		if gameplay == null:
			gameplay = GameplayScript.new()
			gameplay.name = "BazaarGameplayAndNPCs"
			add_child(gameplay)
			gameplay.setup(layer, terrain, arch, festival, mats)
		_mount_substep = 4
		return false
	if _mount_substep == 4:
		_build_stage = 3
		_build_hud()
		_sync_atmosphere(true)
		set_process(true)
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("apply_tiered_culling_to_subtree"):
			disp.call("apply_tiered_culling_to_subtree", self, 160.0, 320.0, 760.0)
		var arch_s: Dictionary = arch.get_summary()
		var fest_s: Dictionary = festival.get_festival_status()
		print("ANCIENT_BAZAAR_V7_READY zone=CENTER_SOUTH_BAY area=120700m2 buildings=%d sample=%d stalls=%d npcs=%d visitors=%d parade=%d max_lights_per_bucket=%d" % [
			int(arch_s.get("shop_count", 0)),
			int(arch_s.get("sample_buildings", 0)),
			int(arch_s.get("stall_count", 0)),
			int(gameplay.get_progress_snapshot().get("npc_count", 0)),
			int(fest_s.get("visitor_count", 0)),
			int(fest_s.get("parade_count", 0)),
			int(fest_s.get("max_lights_per_bucket", 0)),
		])
		_mount_substep = 5
		return true
	return true


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "AncientBazaarHUD"
	_hud_layer.layer = 20
	add_child(_hud_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.name = "BazaarPromptPill"
	_prompt_panel.visible = false
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -330.0
	_prompt_panel.offset_right = 330.0
	_prompt_panel.offset_top = -194.0
	_prompt_panel.offset_bottom = -152.0
	UiTheme.style_panel(_prompt_panel, "hud_pill")
	_hud_layer.add_child(_prompt_panel)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", UiTheme.COL_CREAM)
	_prompt_panel.add_child(_prompt_label)


func _dist_to_bazaar_rect(pos: Vector3) -> float:
	# V7 L-shaped distance: East+Transition [-55..135]x[156..412], West[-215..-55]x[156..325], SW[-295..-55]x[325..565]
	var d_e := Vector2(pos.x - clampf(pos.x, -55.0, 135.0), pos.z - clampf(pos.z, 156.0, 412.0)).length()
	var d_w := Vector2(pos.x - clampf(pos.x, -215.0, -55.0), pos.z - clampf(pos.z, 156.0, 325.0)).length()
	var d_sw := Vector2(pos.x - clampf(pos.x, -295.0, -55.0), pos.z - clampf(pos.z, 325.0, 565.0)).length()
	return minf(d_e, minf(d_w, d_sw))


func _min_active_dist() -> float:
	var best := INF
	if layer != null and layer.get("player") is Node3D and is_instance_valid(layer.player):
		best = minf(best, _dist_to_bazaar_rect((layer.player as Node3D).global_position))
	var vp := get_viewport()
	if vp != null:
		var vcam := vp.get_camera_3d()
		if vcam != null and is_instance_valid(vcam):
			best = minf(best, _dist_to_bazaar_rect(vcam.global_position))
	return best


func _set_sector_awake(awake: bool) -> void:
	if _sector_awake == awake:
		return
	_sector_awake = awake
	if is_instance_valid(terrain) and terrain.has_method("set_sector_awake"):
		terrain.call("set_sector_awake", awake)
	if is_instance_valid(festival) and festival.has_method("set_sector_awake"):
		festival.call("set_sector_awake", awake)
	if is_instance_valid(gameplay) and gameplay.has_method("set_sector_awake"):
		gameplay.call("set_sector_awake", awake)
	if awake:
		_sync_atmosphere(true)
	elif _prompt_panel != null:
		_prompt_panel.visible = false


func _process(delta: float) -> void:
	_sleep_accum += delta
	if _sleep_accum >= 0.35:
		_sleep_accum = 0.0
		var d := _min_active_dist()
		var busy := is_modal_open()
		if _sector_awake and not busy and d > 450.0:
			_set_sector_awake(false)
		elif not _sector_awake and (busy or d < 400.0):
			_set_sector_awake(true)

	_atmo_accum += delta
	if _atmo_accum >= 0.45:
		_atmo_accum = 0.0
		_sync_atmosphere(false)

	if not _sector_awake:
		return

	var txt := ""
	if is_instance_valid(gameplay) and not gameplay.get_prompt_text().is_empty():
		txt = gameplay.get_prompt_text()
	elif is_instance_valid(terrain) and not terrain.get_dismount_notice().is_empty():
		txt = terrain.get_dismount_notice()

	var ui_hidden := false
	if layer != null and layer.get("hud_dock") != null and layer.hud_dock.has_method("is_hud_user_hidden"):
		ui_hidden = bool(layer.hud_dock.call("is_hud_user_hidden"))
	if layer != null and layer.get("world_map_ui") != null and layer.world_map_ui.has_method("is_open") and bool(layer.world_map_ui.call("is_open")):
		ui_hidden = true
	if layer != null and layer.get("story_ui") != null and layer.story_ui.has_method("is_blocking_input") and bool(layer.story_ui.call("is_blocking_input")):
		ui_hidden = true

	if _prompt_panel != null:
		_prompt_panel.visible = (not txt.is_empty()) and (not ui_hidden)
		if _prompt_panel.visible:
			_prompt_label.text = txt


func _sync_atmosphere(force: bool) -> void:
	var night_f := 0.0
	var sunset_f := 0.0
	if layer != null and layer.get("restyle_atmosphere") != null:
		var atm: Node = layer.restyle_atmosphere
		var cp := int(atm.get("active_preset"))
		if atm.get("night_factor") != null:
			night_f = float(atm.get("night_factor"))
		elif cp == 1:
			night_f = 0.35; sunset_f = 1.0
		elif cp == 2:
			night_f = 1.0
		elif cp == 3:
			night_f = 0.25
		if cp == 1:
			sunset_f = 1.0
	if not force and absf(night_f - _last_night) < 0.02 and absf(sunset_f - _last_sunset) < 0.02:
		return
	_last_night = night_f
	_last_sunset = sunset_f
	BazaarAssetKit.sync_night(night_f, sunset_f)
	if mat_lib != null and mat_lib.has_method("sync_night"):
		mat_lib.call("sync_night", night_f, sunset_f)
	if is_instance_valid(terrain) and terrain.has_method("sync_night"):
		terrain.call("sync_night", night_f, sunset_f)
	if is_instance_valid(festival) and festival.has_method("sync_night"):
		festival.call("sync_night", night_f, sunset_f)
	if is_instance_valid(gameplay) and gameplay.has_method("sync_night"):
		gameplay.call("sync_night", night_f)


# ================== 外部系统对接接口 ==================

func contains_walkway(p: Vector3) -> bool:
	return terrain.contains_walkway(p) if is_instance_valid(terrain) else false


func contains_reclaimed_land(xz: Vector2) -> bool:
	return terrain.contains_reclaimed_land(xz) if is_instance_valid(terrain) else false


func get_route_segments() -> Array[Dictionary]:
	if is_instance_valid(terrain):
		return terrain.get_route_segments()
	var empty: Array[Dictionary] = []
	return empty


func is_modal_open() -> bool:
	return gameplay.is_modal_open() if is_instance_valid(gameplay) else false


func get_progress_snapshot() -> Dictionary:
	return gameplay.get_progress_snapshot() if is_instance_valid(gameplay) else {}


func receive_haien_cargo_delivery() -> bool:
	if is_instance_valid(gameplay) and gameplay.has_method("notify_cargo_arrived"):
		return bool(gameplay.call("notify_cargo_arrived", "haien_south_bay"))
	return false


# ================== QA 探针钩子 ==================

func qa_get_summary() -> Dictionary:
	var d: Dictionary = gameplay.get_progress_snapshot() if is_instance_valid(gameplay) else {}
	var arch_s: Dictionary = arch.get_summary() if is_instance_valid(arch) else {}
	var fest_s: Dictionary = festival.get_festival_status() if is_instance_valid(festival) else {}
	d["shop_count"] = int(arch_s.get("shop_count", 0))
	d["buildings"] = int(arch_s.get("shop_count", 0))
	d["sample_buildings"] = int(arch_s.get("sample_buildings", 0))
	d["stall_count"] = int(arch_s.get("stall_count", 0))
	d["sample_stalls"] = int(arch_s.get("sample_stalls", 0))
	d["keepsake_pedestals"] = int(arch_s.get("keepsake_pedestals", 0))
	d["indoor_zones"] = int(arch_s.get("indoor_zones", 0))
	d["visitor_count"] = int(fest_s.get("visitor_count", 0))
	d["lights_count"] = int(fest_s.get("lights_count", 0))
	d["active_lights"] = int(fest_s.get("active_lights", 0))
	d["max_lights_per_bucket"] = int(fest_s.get("max_lights_per_bucket", 0))
	d["feihong_clearance_m"] = terrain.get_feihong_clearance() if is_instance_valid(terrain) else 0.0
	return d


func qa_toggle_hand_lantern(on: bool) -> bool:
	return bool(gameplay.toggle_hand_lantern(1 if on else 0)) if is_instance_valid(gameplay) else false


func qa_cycle_atmosphere(preset_idx: int) -> int:
	_set_sector_awake(true)
	var r := int(gameplay.cycle_atmosphere(preset_idx)) if is_instance_valid(gameplay) else 0
	_sync_atmosphere(true)
	return r


func qa_test_dismount_gate() -> Dictionary:
	return terrain.qa_test_dismount_gate() if is_instance_valid(terrain) else {}


func qa_clear_dismount_notice() -> void:
	if is_instance_valid(terrain) and terrain.has_method("qa_clear_dismount_notice"):
		terrain.qa_clear_dismount_notice()


func qa_play_touhu_hit() -> void:
	if is_instance_valid(gameplay):
		gameplay.qa_play_touhu_hit()


func qa_release_lotus() -> void:
	if is_instance_valid(gameplay):
		gameplay.qa_release_lotus()


func qa_solve_riddle(idx: int) -> void:
	if is_instance_valid(gameplay):
		gameplay.qa_solve_riddle(idx)


func qa_accept_and_complete_cargo(order_id: String) -> void:
	if is_instance_valid(gameplay):
		gameplay.qa_accept_and_complete_cargo(order_id)


func qa_complete_stage_song(song_id: String) -> void:
	if is_instance_valid(gameplay):
		gameplay.qa_complete_stage_song(song_id)


func qa_get_cultural_texts() -> Array[String]:
	if is_instance_valid(gameplay):
		return gameplay.get_cultural_corpus_texts()
	var empty: Array[String] = []
	return empty


func qa_trigger_pier_show() -> void:
	_set_sector_awake(true)
	if is_instance_valid(festival) and festival.has_method("trigger_pier_lantern_show"):
		festival.call("trigger_pier_lantern_show", true)


func qa_set_signboards_visible(vis: bool) -> void:
	if is_instance_valid(arch) and arch.has_method("set_signboards_visible"):
		arch.call("set_signboards_visible", vis)
	if is_instance_valid(gameplay) and gameplay.has_method("set_npc_labels_visible"):
		gameplay.call("set_npc_labels_visible", vis)
