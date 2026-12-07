extends Node3D
## 「海恩院」v15 巨型迪士尼级海风主题游乐园总控管理器（约 200,000 m² ≈ 3.1×）。
## 统一装配：
##   - HaienTerrainAndPaths（3.1× 东南填海大半岛、全周物理围墙、西正门/南水门自动感应检票厅、护城河与四向吊桥）
##   - HaienBuildingsAndVenues（海韵迎宾主街 2~3F 商铺与 2 间可入室场馆、5 大区牌楼、单项目围院、玻璃木马宫、深蓝水族廊、星海天象剧场）
##   - HaienCrystalPalace（118m 六层「海恩蔚蓝童话巨城」+ 1F 皇家任务/NPC 中转大厅 + 2F 镜光迷宫 + 3F 管风琴厅 + 4F 空中茶廊 + 5F 烟花控台 + 6F 皇冠云台）
##   - HaienRidesTracked / HaienRidesFlat（7 大立体游乐 + 无遮挡 360° 自由观景视角）
##   - HaienRelaxAndShow（蔚蓝月牙度假湾慢生活、10 枚游园护照与三配色水舞烟花大秀）

const UiTheme = preload("res://scripts/renewal/ui_theme.gd")
const HaienMats = preload("res://scripts/renewal/haien_park/haien_materials.gd")
const HaienAudio = preload("res://scripts/renewal/haien_park/haien_audio.gd")
const HaienRideHelper = preload("res://scripts/renewal/haien_park/haien_ride_helper.gd")
const HaienTerrain = preload("res://scripts/renewal/haien_park/haien_terrain_and_paths.gd")
const HaienVenues = preload("res://scripts/renewal/haien_park/haien_buildings_and_venues.gd")
const HaienPalace = preload("res://scripts/renewal/haien_park/haien_crystal_palace.gd")
const HaienTracked = preload("res://scripts/renewal/haien_park/haien_rides_tracked.gd")
const HaienFlat = preload("res://scripts/renewal/haien_park/haien_rides_flat.gd")
const HaienRelax = preload("res://scripts/renewal/haien_park/haien_relax_and_show.gd")
const HaienNpcSystem = preload("res://scripts/renewal/haien_park/haien_npc_system.gd")
const HaienWayfinding = preload("res://scripts/renewal/haien_park/haien_wayfinding.gd")

var layer: Node
var mats_helper: RefCounted
var audio: Node
var ride_helper: Node
var terrain: Node3D
var venues: Node3D
var palace: Node3D
var tracked: Node3D
var flat: Node3D
var relax: Node3D
var npc_system: Node3D
var wayfinding: Node3D

var _hud_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _atmo_accum := 0.0
var _sleep_accum := 0.0
var _sector_awake := true
var _last_atmo_preset := -99
var _last_night_factor := 0.0
var _last_sunset_factor := 0.0
var _night_lights: Array[Dictionary] = []


var _build_stage: int = 0
var _mount_substep: int = 0
var _heights: Dictionary = {}
var _stamp_cb: Callable = Callable()
var _fw_cb: Callable = Callable()


func is_fully_ready() -> bool:
	return _build_stage >= 7


func step_mount(owner_layer: Node) -> bool:
	layer = owner_layer
	if _build_stage >= 7:
		return true
	if _mount_substep == 0:
		set_process(false)
		if mats_helper == null:
			mats_helper = HaienMats.new()
		if not mats_helper.step_build_all(2):
			return false
		audio = HaienAudio.new()
		audio.name = "HaienAudio"
		add_child(audio)
		ride_helper = HaienRideHelper.new()
		ride_helper.name = "HaienRideHelper"
		add_child(ride_helper)
		ride_helper.setup(layer)
		relax = HaienRelax.new()
		relax.name = "HaienRelaxAndShow"
		terrain = HaienTerrain.new()
		terrain.name = "HaienTerrainAndPaths"
		add_child(terrain)
		_mount_substep = 1
		return false
	if _mount_substep == 1:
		if not terrain.step_build(layer, mats_helper, audio, Callable(relax, "mark_passport_issued")):
			_build_stage = maxi(_build_stage, terrain._haien_terrain_stage)
			return false
		_build_stage = maxi(_build_stage, 3)
		_heights = terrain.get_pad_heights()
		add_child(relax)
		_stamp_cb = Callable(relax, "mark_stamp")
		_fw_cb = Callable(relax, "trigger_fireworks")
		_mount_substep = 2
		return false
	if _mount_substep == 2:
		if not relax.step_build(layer, mats_helper, audio, ride_helper, _heights):
			return false
		_mount_substep = 3
		return false
	if _mount_substep == 3:
		if venues == null:
			venues = HaienVenues.new()
			venues.name = "HaienBuildingsAndVenues"
			add_child(venues)
		if not venues.step_build(layer, mats_helper, audio, _heights, _stamp_cb):
			return false
		relax.register_venue_interactions(venues.get_lounge_seats(), venues.get_interactive_pois(), venues.get_shop_pois())
		_build_stage = maxi(_build_stage, 4)
		_mount_substep = 4
		return false
	if _mount_substep == 4:
		if npc_system == null:
			npc_system = HaienNpcSystem.new()
			npc_system.name = "HaienNpcSystem"
		if palace == null:
			palace = HaienPalace.new()
			palace.name = "HaienCrystalPalace"
			palace.npc_system = npc_system
			add_child(palace)
		if not palace.step_build(layer, mats_helper, audio, float(_heights.get("palace", 27.5)), ride_helper, _stamp_cb, _fw_cb):
			return false
		_build_stage = maxi(_build_stage, 5)
		_mount_substep = 5
		return false
	if _mount_substep == 5:
		add_child(npc_system)
		npc_system.setup(layer, self, _heights, palace.get_hub_npc_slots())
		_mount_substep = 6
		return false
	if _mount_substep == 6:
		wayfinding = HaienWayfinding.new()
		wayfinding.name = "HaienWayfinding"
		add_child(wayfinding)
		wayfinding.setup(layer, self, mats_helper, _heights)
		_build_stage = maxi(_build_stage, 6)
		_mount_substep = 7
		return false
	if _mount_substep == 7:
		if tracked == null:
			tracked = HaienTracked.new()
			tracked.name = "HaienRidesTracked"
			add_child(tracked)
		if not tracked.step_build(layer, mats_helper, audio, ride_helper, _heights, _stamp_cb):
			return false
		_mount_substep = 8
		return false
	if _mount_substep == 8:
		if flat == null:
			flat = HaienFlat.new()
			flat.name = "HaienRidesFlat"
			add_child(flat)
		if not flat.step_build(layer, mats_helper, audio, ride_helper, _heights, _stamp_cb):
			return false
		_mount_substep = 9
		return false
	if _mount_substep == 9:
		_build_stage = 7
		_build_hud()
		_build_park_night_lights()
		_sync_atmosphere(true)
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("apply_tiered_culling_to_subtree"):
			disp.call("apply_tiered_culling_to_subtree", self, 190.0, 460.0, 2000.0)
		set_process(true)
		print("HAIEN_PARK_READY v20 palace=%s crown=%.0fm routes=%d npcs=%d signposts=%d boards=%d lights=%d" % [
			str(palace.base_pos), palace.CROWN_HEIGHT, terrain.get_route_segments().size(),
			npc_system.get_npc_count(), wayfinding.get_signpost_count(), wayfinding.get_board_count(), _night_lights.size()
		])
		_mount_substep = 10
		return true
	return true


func setup(owner_layer: Node) -> void:
	for s in range(7):
		setup_stage(owner_layer, s)


func setup_stage(owner_layer: Node, st_idx: int) -> void:
	layer = owner_layer
	if st_idx == 0 and _build_stage < 1:
		_build_stage = 1
		set_process(false)
		mats_helper = HaienMats.new()
		mats_helper.build_all()

		audio = HaienAudio.new()
		audio.name = "HaienAudio"
		add_child(audio)

		ride_helper = HaienRideHelper.new()
		ride_helper.name = "HaienRideHelper"
		add_child(ride_helper)
		ride_helper.setup(layer)

		relax = HaienRelax.new()
		relax.name = "HaienRelaxAndShow"

		terrain = HaienTerrain.new()
		terrain.name = "HaienTerrainAndPaths"
		add_child(terrain)
		terrain.setup_stage(layer, mats_helper, audio, Callable(relax, "mark_passport_issued"), 0)
	elif st_idx == 1 and _build_stage < 2:
		if _build_stage < 1:
			setup_stage(owner_layer, 0)
		_build_stage = 2
		terrain.setup_stage(layer, mats_helper, audio, Callable(relax, "mark_passport_issued"), 1)
	elif st_idx == 2 and _build_stage < 3:
		if _build_stage < 2:
			setup_stage(owner_layer, 1)
		_build_stage = 3
		terrain.setup_stage(layer, mats_helper, audio, Callable(relax, "mark_passport_issued"), 2)
		_heights = terrain.get_pad_heights()
		add_child(relax)
		relax.setup(layer, mats_helper, audio, ride_helper, _heights)
		_stamp_cb = Callable(relax, "mark_stamp")
		_fw_cb = Callable(relax, "trigger_fireworks")
	elif st_idx == 3 and _build_stage < 4:
		if _build_stage < 3:
			setup_stage(owner_layer, 2)
		_build_stage = 4
		venues = HaienVenues.new()
		venues.name = "HaienBuildingsAndVenues"
		add_child(venues)
		venues.setup(layer, mats_helper, audio, _heights, _stamp_cb)
		relax.register_venue_interactions(venues.get_lounge_seats(), venues.get_interactive_pois(), venues.get_shop_pois())
	elif st_idx == 4 and _build_stage < 5:
		if _build_stage < 4:
			setup_stage(owner_layer, 3)
		_build_stage = 5
		npc_system = HaienNpcSystem.new()
		npc_system.name = "HaienNpcSystem"

		palace = HaienPalace.new()
		palace.name = "HaienCrystalPalace"
		palace.npc_system = npc_system
		add_child(palace)
		palace.setup(layer, mats_helper, audio, float(_heights.get("palace", 27.5)), ride_helper, _stamp_cb, _fw_cb)
	elif st_idx == 5 and _build_stage < 6:
		if _build_stage < 5:
			setup_stage(owner_layer, 4)
		_build_stage = 6
		add_child(npc_system)
		npc_system.setup(layer, self, _heights, palace.get_hub_npc_slots())

		wayfinding = HaienWayfinding.new()
		wayfinding.name = "HaienWayfinding"
		add_child(wayfinding)
		wayfinding.setup(layer, self, mats_helper, _heights)
	elif st_idx == 6 and _build_stage < 7:
		if _build_stage < 6:
			setup_stage(owner_layer, 5)
		_build_stage = 7
		tracked = HaienTracked.new()
		tracked.name = "HaienRidesTracked"
		add_child(tracked)
		tracked.setup(layer, mats_helper, audio, ride_helper, _heights, _stamp_cb)

		flat = HaienFlat.new()
		flat.name = "HaienRidesFlat"
		add_child(flat)
		flat.setup(layer, mats_helper, audio, ride_helper, _heights, _stamp_cb)

		_build_hud()
		_build_park_night_lights()
		_sync_atmosphere(true)
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("apply_tiered_culling_to_subtree"):
			disp.call("apply_tiered_culling_to_subtree", self, 190.0, 460.0, 2000.0)
		set_process(true)
		print("HAIEN_PARK_READY v20 palace=%s crown=%.0fm routes=%d npcs=%d signposts=%d boards=%d lights=%d" % [
		str(palace.base_pos), palace.CROWN_HEIGHT, terrain.get_route_segments().size(),
		npc_system.get_npc_count(), wayfinding.get_signpost_count(), wayfinding.get_board_count(), _night_lights.size()
	])


func get_npc_system() -> Node:
	return npc_system


func get_wayfinding() -> Node:
	return wayfinding


func get_route_segments() -> Array[Dictionary]:
	return terrain.get_route_segments() if is_instance_valid(terrain) else []


func contains_walkway(pos: Vector3) -> bool:
	return terrain.contains_walkway(pos) if is_instance_valid(terrain) else false


func contains_reclaimed_land(xz: Vector2) -> bool:
	return terrain.contains_reclaimed_land(xz) if is_instance_valid(terrain) else false


func get_ride_helper() -> Node:
	return ride_helper


func get_palace_info() -> Dictionary:
	if palace == null:
		return {}
	return {
		"base_pos": palace.base_pos,
		"floors": palace.get_floor_world_positions(),
		"tunnel_center": palace.get_tunnel_world_center(),
		"monorail_station": palace.get_monorail_station_pos(),
		"crown_height": palace.CROWN_HEIGHT,
		"hub_npc_slots": palace.get_hub_npc_slots(),
	}


func get_venue_info() -> Dictionary:
	return venues.get_venue_info() if is_instance_valid(venues) else {}


func get_turnstile_states() -> Array[Dictionary]:
	return terrain.get_turnstile_states() if is_instance_valid(terrain) else []


func register_hub_npc(slot_id: String, npc_def: Dictionary) -> bool:
	return palace.register_hub_npc(slot_id, npc_def) if is_instance_valid(palace) else false


func unregister_hub_npc(slot_id: String) -> bool:
	return palace.unregister_hub_npc(slot_id) if is_instance_valid(palace) else false


func clear_gate_notice() -> void:
	if is_instance_valid(terrain):
		terrain.clear_gate_notice()


func get_coaster_sample_points() -> PackedVector3Array:
	return tracked.get_coaster_sample_points() if is_instance_valid(tracked) else PackedVector3Array()


func get_xiyin_pos() -> Vector3:
	return palace.get_xiyin_pos() if is_instance_valid(palace) else Vector3(554.5, 27.5, 246.5)


func get_piano_tile_pos(idx: int) -> Vector3:
	return relax.get_piano_tile_pos(idx) if is_instance_valid(relax) else Vector3.ZERO


func get_stamp_state() -> Dictionary:
	return relax.get_stamp_summary() if is_instance_valid(relax) else {}


func trigger_fireworks(theme_idx: int = -1) -> void:
	_set_sector_awake(true)
	if is_instance_valid(relax):
		relax.trigger_fireworks(theme_idx)


func stop_fireworks() -> void:
	if is_instance_valid(relax):
		relax.stop_fireworks()


func is_fireworks_active() -> bool:
	return relax.is_fireworks_active() if is_instance_valid(relax) else false


func qa_board_ride(ride_id: String) -> bool:
	_set_sector_awake(true)
	if ride_id in ["coaster", "flume", "monorail"] and is_instance_valid(tracked):
		return tracked.qa_board_ride(ride_id)
	if ride_id in ["carousel", "pirate", "swing", "drop"] and is_instance_valid(flat):
		return flat.qa_board_ride(ride_id)
	if ride_id == "lounger" and is_instance_valid(relax):
		return relax.qa_sit_lounger(0)
	if ride_id == "lounge_2f" and is_instance_valid(relax):
		return relax.qa_sit_lounge_seat(4)
	return false


func qa_dismount_all() -> void:
	if is_instance_valid(tracked):
		tracked.qa_dismount()
	if is_instance_valid(flat):
		flat.qa_dismount()
	if is_instance_valid(relax):
		relax.qa_dismount_relax()


func qa_ride_elevator(floor_idx: int) -> void:
	_set_sector_awake(true)
	if is_instance_valid(palace):
		palace.qa_ride_elevator_to(floor_idx)


func qa_trigger_turnstile(gate_id: String) -> bool:
	return terrain.qa_trigger_turnstile(gate_id) if is_instance_valid(terrain) else false


func qa_solve_maze() -> bool:
	return palace.qa_solve_maze() if is_instance_valid(palace) else false


func qa_play_organ_harmony() -> bool:
	return palace.qa_play_organ_harmony() if is_instance_valid(palace) else false


func qa_trigger_planetarium_show() -> void:
	if is_instance_valid(venues):
		venues.qa_trigger_planetarium_show()


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HaienParkHUD"
	_hud_layer.layer = 20
	add_child(_hud_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.name = "HaienPromptPill"
	_prompt_panel.visible = false
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -310.0
	_prompt_panel.offset_right = 310.0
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


func _dist_to_haien_rect(pos: Vector3) -> float:
	var cx := clampf(pos.x, 406.0, 724.0)
	var cz := clampf(pos.z, -20.0, 650.0)
	return Vector2(pos.x - cx, pos.z - cz).length()


func _min_active_dist() -> float:
	var best := INF
	if layer != null and layer.get("player") is Node3D and is_instance_valid(layer.player):
		best = minf(best, _dist_to_haien_rect((layer.player as Node3D).global_position))
	var vp := get_viewport()
	if vp != null:
		var vcam := vp.get_camera_3d()
		if vcam != null and is_instance_valid(vcam):
			best = minf(best, _dist_to_haien_rect(vcam.global_position))
	return best


func _is_sector_busy() -> bool:
	if is_instance_valid(ride_helper) and ride_helper.has_method("is_riding") and bool(ride_helper.call("is_riding")):
		return true
	if is_fireworks_active():
		return true
	if is_instance_valid(palace):
		if palace.is_modal_open() or str(palace.get("elevator_state")) == "moving":
			return true
	return false


func _set_sector_awake(awake: bool) -> void:
	if _sector_awake == awake:
		return
	_sector_awake = awake
	for sub in [venues, npc_system, wayfinding, tracked, flat, relax, palace]:
		if is_instance_valid(sub):
			sub.set_process(awake)
	if awake:
		_sync_atmosphere(true)
	else:
		_update_park_night_lights(_last_night_factor, _last_sunset_factor)
		if _prompt_panel != null:
			_prompt_panel.visible = false


func _process(delta: float) -> void:
	_sleep_accum += delta
	if _sleep_accum >= 0.35:
		_sleep_accum = 0.0
		var d := _min_active_dist()
		var busy := _is_sector_busy()
		if _sector_awake and not busy and d > 430.0:
			_set_sector_awake(false)
		elif not _sector_awake and (busy or d < 380.0):
			_set_sector_awake(true)

	_sync_atmosphere(false)
	_atmo_accum += delta
	if _atmo_accum >= 0.45:
		_atmo_accum = 0.0
		_sync_atmosphere(true)

	if not _sector_awake:
		return

	var txt := ""
	if is_instance_valid(tracked) and not tracked.get_prompt_text().is_empty():
		txt = tracked.get_prompt_text()
	elif is_instance_valid(flat) and not flat.get_prompt_text().is_empty():
		txt = flat.get_prompt_text()
	elif is_instance_valid(palace) and not palace.get_prompt_text().is_empty():
		txt = palace.get_prompt_text()
	elif is_instance_valid(npc_system) and not npc_system.get_prompt_text().is_empty():
		txt = npc_system.get_prompt_text()
	elif is_instance_valid(wayfinding) and not wayfinding.get_prompt_text().is_empty():
		txt = wayfinding.get_prompt_text()
	elif is_instance_valid(venues) and not venues.get_prompt_text().is_empty():
		txt = venues.get_prompt_text()
	elif is_instance_valid(relax) and not relax.get_prompt_text().is_empty():
		txt = relax.get_prompt_text()
	elif is_instance_valid(terrain) and not terrain.get_gate_notice().is_empty():
		txt = terrain.get_gate_notice()

	var ui_hidden := false
	if layer != null and layer.get("hud_dock") != null and layer.hud_dock.has_method("is_hud_user_hidden"):
		ui_hidden = bool(layer.hud_dock.call("is_hud_user_hidden"))
	if layer != null and layer.get("world_map_ui") != null and layer.world_map_ui.has_method("is_open") and bool(layer.world_map_ui.call("is_open")):
		ui_hidden = true
	if layer != null and layer.get("story_ui") != null and layer.story_ui.has_method("is_blocking_input") and bool(layer.story_ui.call("is_blocking_input")):
		ui_hidden = true
	if is_instance_valid(palace) and palace.is_modal_open():
		ui_hidden = true

	if _prompt_panel != null:
		_prompt_panel.visible = (not txt.is_empty()) and (not ui_hidden)
		if _prompt_panel.visible:
			_prompt_label.text = txt


func _sync_atmosphere(force: bool = false) -> void:
	var night_f := 0.0
	var sunset_f := 0.0
	var cp := 0
	if layer != null and layer.get("restyle_atmosphere") != null:
		var atm: Node = layer.restyle_atmosphere
		var ap: Variant = atm.get("active_preset")
		if ap != null:
			cp = int(ap)
		elif atm.get("_cur_preset") != null:
			cp = int(atm.get("_cur_preset"))
		if atm.get("night_factor") != null:
			night_f = float(atm.get("night_factor"))
		elif cp == 1:
			night_f = 0.35
			sunset_f = 1.0
		elif cp == 2:
			night_f = 1.0
		elif cp == 3:
			night_f = 0.25
	if not force and cp == _last_atmo_preset and absf(night_f - _last_night_factor) < 0.01 and absf(sunset_f - _last_sunset_factor) < 0.01:
		return
	_last_atmo_preset = cp
	_last_night_factor = night_f
	_last_sunset_factor = sunset_f
	if mats_helper != null:
		mats_helper.update_time_uniforms(night_f, sunset_f)
	if is_instance_valid(relax):
		relax.set_night_factor(night_f)
	_update_park_night_lights(night_f, sunset_f)


func _build_park_night_lights() -> void:
	var pal_y := float(palace.base_pos.y) if palace != null else 27.5
	var spot_defs := [
		# 西正门拱门 & 迎宾主街暖琥珀池化光网
		[Vector3(414.0, 12.2, 253.0), Color("#ffd28a"), 4.2, 22.0, "warm"],
		[Vector3(414.0, 12.2, 267.0), Color("#ffd28a"), 4.2, 22.0, "warm"],
		[Vector3(440.0, 16.5, 254.0), Color("#ffd28a"), 3.8, 22.0, "warm"],
		[Vector3(464.0, 22.8, 260.0), Color("#ffd898"), 4.6, 26.0, "warm"],
		[Vector3(484.0, 25.6, 266.0), Color("#ffd28a"), 3.8, 22.0, "warm"],
		[Vector3(506.0, pal_y + 4.8, 260.0), Color("#ffd690"), 5.0, 28.0, "warm"],
		# 城堡西/北/南/东护城河吊桥 & 1F 大厅中庭 + 2F~5F 外立面洗墙补光 + 6F 皇冠星光
		[Vector3(524.0, pal_y + 5.2, 260.0), Color("#ffd28a"), 4.8, 26.0, "warm"],
		[Vector3(568.0, pal_y + 5.2, 214.0), Color("#ffd28a"), 4.4, 24.0, "warm"],
		[Vector3(568.0, pal_y + 5.2, 308.0), Color("#ffd28a"), 4.4, 24.0, "warm"],
		[Vector3(614.0, pal_y + 5.2, 260.0), Color("#ffd28a"), 4.4, 24.0, "warm"],
		[Vector3(568.0, pal_y + 7.5, 260.0), Color("#ffdca0"), 4.8, 30.0, "warm"],
		[Vector3(528.0, pal_y + 26.0, 260.0), Color("#ffe2b4"), 5.2, 46.0, "warm"],
		[Vector3(568.0, pal_y + 30.0, 298.0), Color("#ffe2b4"), 5.0, 46.0, "warm"],
		[Vector3(568.0, pal_y + 30.0, 222.0), Color("#ffe2b4"), 5.0, 46.0, "warm"],
		[Vector3(568.0, pal_y + 58.0, 260.0), Color("#a8dcff"), 5.4, 48.0, "cool"],
		[Vector3(568.0, pal_y + 92.0, 260.0), Color("#7ee2f2"), 4.6, 30.0, "cool"],
		# Zone 1 奇幻庭院木马宫 & 八音盒屋
		[Vector3(476.0, 28.5, 166.0), Color("#ffd494"), 4.4, 24.0, "warm"],
		[Vector3(458.0, 26.8, 134.0), Color("#ffd28a"), 3.8, 20.0, "warm"],
		# Zone 2 港湾集市 / 过山车站 / 望海灯塔顶室
		[Vector3(668.0, 31.0, 174.0), Color("#ffd28a"), 4.6, 26.0, "warm"],
		[Vector3(654.0, 31.2, 212.0), Color("#ffd28a"), 4.2, 24.0, "warm"],
		[Vector3(678.0, 41.0, 118.0), Color("#ffe29e"), 5.5, 32.0, "warm"],
		# Zone 3 碧波峡谷水景 / 水母馆 / 温泉汤池（清冷海青 + 暖浴池光）
		[Vector3(494.0, 25.0, 396.0), Color("#79dceb"), 4.2, 24.0, "cool"],
		[Vector3(646.0, 19.5, 474.0), Color("#79dceb"), 4.4, 24.0, "cool"],
		[Vector3(542.0, 16.5, 472.0), Color("#ffd28a"), 3.8, 22.0, "warm"],
		# Zone 4 云境高地日晷广场 & 天象馆
		[Vector3(526.0, 36.5, 64.0), Color("#ffd894"), 4.4, 26.0, "warm"],
		[Vector3(536.0, 39.0, 44.0), Color("#86dcf4"), 4.2, 24.0, "cool"],
		# Zone 5 度假湾 2F 观海阁 / 贝壳舞台 / 南湾码头
		[Vector3(626.0, 11.2, 550.0), Color("#ffd898"), 4.4, 24.0, "warm"],
		[Vector3(534.0, 8.2, 564.0), Color("#ffd490"), 4.0, 22.0, "warm"],
		[Vector3(525.0, 7.6, 636.0), Color("#ffd28a"), 4.2, 24.0, "warm"],
	]
	for idx in range(spot_defs.size()):
		var sd: Array = spot_defs[idx]
		var ol := OmniLight3D.new()
		ol.name = "HaienNightLight_%02d" % idx
		ol.position = sd[0] as Vector3
		ol.light_color = sd[1] as Color
		ol.light_energy = 0.0
		ol.omni_range = float(sd[3])
		ol.omni_attenuation = 1.4
		ol.shadow_enabled = false
		ol.distance_fade_enabled = true
		ol.distance_fade_begin = 155.0 if (ol.position.y > pal_y + 18.0) else 95.0
		ol.distance_fade_length = 40.0
		ol.visible = false
		add_child(ol)
		_night_lights.append({"node": ol, "energy": float(sd[2]), "kind": str(sd[4])})


func _update_park_night_lights(night_f: float, sunset_f: float) -> void:
	var active := (night_f > 0.01 or sunset_f > 0.01) and _sector_awake
	for item in _night_lights:
		var ol := item["node"] as OmniLight3D
		if not is_instance_valid(ol):
			continue
		if not active:
			ol.visible = false
			ol.light_energy = 0.0
		else:
			ol.visible = true
			var base_e := float(item["energy"])
			var mult := maxf(night_f, sunset_f * (0.48 if str(item["kind"]) == "warm" else 0.18))
			ol.light_energy = base_e * mult


func get_night_light_stats() -> Dictionary:
	if _min_active_dist() <= 430.0:
		_set_sector_awake(true)
	_sync_atmosphere(true)
	var vis_cnt := 0
	for item in _night_lights:
		var ol := item["node"] as OmniLight3D
		if is_instance_valid(ol) and ol.visible and ol.light_energy > 0.05:
			vis_cnt += 1
	return {
		"total": _night_lights.size(),
		"visible": vis_cnt,
		"night_factor": _last_night_factor,
		"sunset_factor": _last_sunset_factor,
		"preset": _last_atmo_preset,
	}
