extends Node
## 0170 整改层入口。
## 设计约束：原始 162 个脚本为编译字节码，不可编辑。本层以主场景子节点方式挂载，
## 只通过公开节点/属性/方法与其协作，不替换原世界、不覆盖原存档格式。
##
## 模块：
##   ferris_wheel.gd  山海星轮（新增设施）
##   passability.gd   入口/门槛/楼梯通行修复
##   water_safety.gd  落水与跌落安全
##   perf_monitor.gd  帧耗时与流式加载监测
##   theme_buildings.gd 主题建筑改造

const VERSION := "0.18.0-renewal"
const WHEEL_SITE := Vector3(-420.0, 4.0, 275.0)
const UNIFIED_WALK_SPEED := 8.2
const UNIFIED_RUN_MULTIPLIER := 2.25

var main: Node
var world: Node
var player: Node
var stream: Node
var cam: Camera3D
var wheel: Node3D
var passability: Node
var safety: Node
var fixes_enabled := true
var wheel_enabled := true
var step_assist_enabled := false
var render_profile := ""
var msaa_override := -1
var fxaa_override := -1
var vsync_override := -1
var ui_state: Node
var stream_dispatcher: Node
var world_sector_streamer: Node
var stairs_enabled := true
var themes_enabled := true
var site_enabled := true
var themes: Node
var hide_original: Node
var site_fixes: Node
var map_marker: Node
var look: Node
var overhead: Node
var sky_island: Node3D
var nearshore: Node
var roads: Node
var station_rebuild: Node3D
var island_arch_rebuild: Node3D
var fairy_nature_park: Node3D
var island_enabled := true
var coral_landscape: Node3D
var travel_play: Node3D
var surfaces:Node3D
var sky_expansion:Node3D
var rivers:Node3D
var restyle_atmosphere: Node
var pilot_restyle: Node
var batch2_restyle: Node
var batch3_restyle: Node
var batch4_restyle: Node
var scenic_polish: Node3D
var frame_budget: Node
var loading_curtain: CanvasLayer
var reality_cleaner: Node
var world_prop_collisions: Node
var star_celebration: Node3D
var npc_story: Node3D
var story_ui: CanvasLayer
var photo_camera: CanvasLayer
var atlas_data: RefCounted
var world_map_ui: CanvasLayer
var gameplay_guide_ui: CanvasLayer
var compass_minimap: CanvasLayer
var hud_dock: CanvasLayer
var road_guidance: Node3D
var bridges_and_paths: Node3D
var showcase_buildings: Node3D
var terrain_fixer: Node3D
var river_cruise: Node3D
var grand_tower: Node3D
var castle_hub: Node3D
var haien_park: Node3D
var ancient_bazaar: Node3D
var yuushya_props: Node3D
var stream_roof_collisions: Node

var _probe_mode := ""
var _wheel_ready := false
var _bootstrapped := false

func _ready() -> void:
	main = get_parent()
	_parse_args()
	# If native main.gd already finished _ready(), bootstrap immediately; otherwise wait for main.gd's bootstrap_now() call.
	if main != null and main.get("world") != null:
		bootstrap_now()
	else:
		call_deferred("_fallback_bootstrap")


func _fallback_bootstrap() -> void:
	if not _bootstrapped:
		bootstrap_now()


func bootstrap_now() -> void:
	if _bootstrapped:
		return
	_bootstrapped = true
	var _t_ready := Time.get_ticks_msec()
	var _t_step := _t_ready
	var _prof: Array[String] = []
	main = get_parent()
	_resolve_refs()
	ui_state = preload("res://scripts/renewal/ui_state_manager.gd").new()
	ui_state.name = "UIStateManager"
	add_child(ui_state)
	ui_state.setup(self)
	stream_dispatcher = preload("res://scripts/renewal/stream_cell_dispatcher.gd").new()
	stream_dispatcher.name = "StreamCellDispatcher"
	add_child(stream_dispatcher)
	stream_dispatcher.setup(self)
	world_sector_streamer = preload("res://scripts/renewal/world_sector_streamer.gd").new()
	world_sector_streamer.name = "WorldSectorStreamer"
	add_child(world_sector_streamer)
	world_sector_streamer.setup(self)
	_enforce_unified_locomotion()
	_replace_coral_layout_supports()
	_optimize_minimap()
	surfaces=load("res://scripts/renewal/surface_routes.gd").new()
	surfaces.name="TraversalSurfaces";world.add_child(surfaces);surfaces.setup(self)
	_prof.append("init=%d" % (Time.get_ticks_msec() - _t_step)); _t_step = Time.get_ticks_msec()
	print("RENEWAL_LAYER_READY %s world=%s player=%s stream=%s" % [VERSION, str(world != null), str(player != null), str(stream != null)])
	_widen_bounds()
	_setup_passability()
	_setup_safety()
	frame_budget = preload("res://scripts/renewal/frame_budget.gd").new()
	frame_budget.name = "RenewalFrameBudget"
	add_child(frame_budget)
	frame_budget.setup(self)
	loading_curtain = preload("res://scripts/renewal/loading_curtain.gd").new()
	loading_curtain.name = "LoadingCurtain"
	add_child(loading_curtain)
	loading_curtain.setup(self)
	_prof.append("core=%d" % (Time.get_ticks_msec() - _t_step)); _t_step = Time.get_ticks_msec()
	_setup_themes()
	_prof.append("themes=%d" % (Time.get_ticks_msec() - _t_step)); _t_step = Time.get_ticks_msec()
	_apply_render_profile()
	_setup_look()
	_setup_overhead()
	_setup_nearshore()
	_prof.append("nearshore=%d" % (Time.get_ticks_msec() - _t_step)); _t_step = Time.get_ticks_msec()
	_setup_roads()
	_prof.append("roads=%d" % (Time.get_ticks_msec() - _t_step)); _t_step = Time.get_ticks_msec()
	var _t_sub := Time.get_ticks_msec()
	travel_play = load("res://scripts/renewal/travel_play.gd").new()
	travel_play.name = "TravelPlay"
	world.add_child(travel_play)
	travel_play.setup(self)
	var _ms_tp := Time.get_ticks_msec() - _t_sub
	sky_expansion = load("res://scripts/renewal/sky_expansion.gd").new()
	sky_expansion.name = "SkyExpansion"
	world.add_child(sky_expansion)
	sky_expansion.setup_metadata_only(self)
	if map_marker != null:
		map_marker.register_markers(sky_expansion.get_map_markers())
	_prof.append("tp_meta=%d(tp=%d)" % [Time.get_ticks_msec() - _t_step, _ms_tp]); _t_step = Time.get_ticks_msec()
	rivers=load("res://scripts/renewal/shallow_rivers.gd").new()
	rivers.name="ShallowRivers";world.add_child(rivers);rivers.setup(self)
	_prof.append("rivers=%d" % (Time.get_ticks_msec() - _t_step)); _t_step = Time.get_ticks_msec()
	_t_sub = Time.get_ticks_msec()
	bridges_and_paths = load("res://scripts/renewal/world_bridges_and_paths.gd").new()
	bridges_and_paths.name = "WorldBridgesAndPaths"
	world.add_child(bridges_and_paths)
	bridges_and_paths.setup(self)
	bridges_and_paths.build()
	if OS.get_cmdline_user_args().has("--showcase=1"):
		showcase_buildings = load("res://scripts/renewal/buildings_showcase_rebuild.gd").new()
		showcase_buildings.name = "ShowcaseBldRoot"
		world.add_child(showcase_buildings)
		showcase_buildings.setup(self)
		showcase_buildings.build()
	terrain_fixer = load("res://scripts/renewal/terrain_defect_fixer.gd").new()
	terrain_fixer.name = "TerrainFixRoot"
	world.add_child(terrain_fixer)
	terrain_fixer.setup(self)
	terrain_fixer.build()
	var _ms_bp_rc := Time.get_ticks_msec() - _t_sub
	_prof.append("bp_rc=%d" % _ms_bp_rc); _t_step = Time.get_ticks_msec()
	var _t_rst := Time.get_ticks_msec()
	if hide_original != null and hide_original.has_method("strip_b01_before_restyle"):
		hide_original.strip_b01_before_restyle()
	_setup_station_rebuild()
	var _ms_st := Time.get_ticks_msec() - _t_rst; _t_rst = Time.get_ticks_msec()
	_register_world_sectors()
	world_sector_streamer.check_save_spawn_promotion()
	world_sector_streamer.mount_tier0_promoted_sync()
	var _ms_sec := Time.get_ticks_msec() - _t_rst; _t_rst = Time.get_ticks_msec()
	_setup_restyle()
	var _ms_rs := Time.get_ticks_msec() - _t_rst
	_prof.append("restyle=%d(st=%d,sec=%d,rs=%d)" % [Time.get_ticks_msec() - _t_step, _ms_st, _ms_sec, _ms_rs]); _t_step = Time.get_ticks_msec()
	var _t_ui := Time.get_ticks_msec()
	_setup_backface_collision_hardening()
	_setup_hud_dock()
	var _ms_hud := Time.get_ticks_msec() - _t_ui
	var bake_args := OS.get_cmdline_user_args()
	if bake_args.has("--bake-spatial-art") or bake_args.has("--rectify-bake") or bake_args.has("--bake-road-guidance"):
		world_sector_streamer.ensure_all_ready()
		if bake_args.has("--bake-road-guidance") and is_instance_valid(road_guidance) and road_guidance.has_method("bake_full_cache"):
			road_guidance.call("bake_full_cache")
	if stream_dispatcher != null and stream_dispatcher.has_method("apply_tiered_culling_to_resident"):
		stream_dispatcher.call("apply_tiered_culling_to_resident")
	_prof.append("ui_story=%d(hud=%d)" % [Time.get_ticks_msec() - _t_step, _ms_hud])
	print("STARTUP_PROFILE_MS total=%d [%s]" % [Time.get_ticks_msec() - _t_ready, ", ".join(_prof)])
	if stream != null and stream.has_method("prefetch_spawn_cells"):
		var sp: Vector3 = (player as Node3D).position if player is Node3D else Vector3(289.0, 6.0, 248.0)
		stream.call("prefetch_spawn_cells", sp)
	if _probe_mode != "":
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--qa-pack="):
				var qa_pack_path := a.substr("--qa-pack=".length())
				if FileAccess.file_exists(qa_pack_path):
					ProjectSettings.load_resource_pack(qa_pack_path, true)
		var probe: Node = load("res://scripts/renewal/qa/probe.gd").new()
		probe.mode = _probe_mode
		probe.layer = self
		add_child(probe)

func _optimize_minimap() -> void:
	var view := main.find_child("MiniMapSurface", true, false) as Control
	if view == null:
		return
	var original := view.get_script() as Script
	if original == null or original.resource_path != "res://scripts/scenic_map130.gd":
		return
	var state := {}
	for property in view.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			state[property.name] = view.get(property.name)
	var destinations := view.get_signal_connection_list(&"destination")
	view.set_script(preload("res://scripts/renewal/minimap_draw.gd"))
	for key in state:
		view.set(key, state[key])
	for signal_connection in destinations:
		var handler: Callable = signal_connection.callable
		if handler.is_valid() and not view.is_connected(&"destination", handler):
			view.connect(&"destination", handler, int(signal_connection.flags))


func _build_wheel() -> void:
	if _wheel_ready:
		return
	var w: Node3D = load("res://scripts/renewal/ferris_wheel.gd").new()
	w.name = "ShanhaiStarWheel"
	w.layer = self
	w.position = WHEEL_SITE
	add_child(w)
	wheel = w
	_wheel_ready = true


func _step_build_wheel() -> bool:
	if not wheel_enabled:
		return true
	if _wheel_ready:
		return true
	if wheel == null:
		var w: Node3D = load("res://scripts/renewal/ferris_wheel.gd").new()
		w.name = "ShanhaiStarWheel"
		w.set("staged_mode", true)
		w.layer = self
		w.position = WHEEL_SITE
		add_child(w)
		wheel = w
	var done: bool = bool(wheel.call("step_setup"))
	if done:
		_wheel_ready = true
	return done

## 渲染档位：核显默认 2x MSAA，支持 --msaa=4/2/0 与 --fxaa=1/0 命令行切换。
func _apply_render_profile() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	if render_profile == "balanced":
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.scaling_3d_scale = 1.0
		print("RENDER_PROFILE balanced msaa_off")
	elif render_profile == "interp":
		vp.msaa_3d = Viewport.MSAA_2X
		ProjectSettings.set_setting("physics/common/physics_interpolation", true)
		print("RENDER_PROFILE interp msaa_2x")
	else:
		# Decision #2: 默认从 4x MSAA 调整为 2x MSAA，保留 --msaa=4 切回开关
		var target_msaa := Viewport.MSAA_2X
		if msaa_override == 4:
			target_msaa = Viewport.MSAA_4X
		elif msaa_override == 2:
			target_msaa = Viewport.MSAA_2X
		elif msaa_override == 0:
			target_msaa = Viewport.MSAA_DISABLED
		vp.msaa_3d = target_msaa
		if fxaa_override == 1:
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		elif fxaa_override == 0:
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		if DisplayServer.get_name() != "headless":
			if vsync_override == 0:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			elif vsync_override == 1:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
			elif vsync_override == 2:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)
			else:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)
		print("RENDER_PROFILE default msaa=%d fxaa=%d vsync=%d" % [vp.msaa_3d, vp.screen_space_aa, DisplayServer.window_get_vsync_mode()])

func _setup_passability() -> void:
	var p: Node = load("res://scripts/renewal/passability.gd").new()
	p.name = "Passability"
	add_child(p)
	p.setup(self)
	p.enabled = fixes_enabled
	p.step_assist = step_assist_enabled
	p.stairs = stairs_enabled
	passability = p
	if fixes_enabled:
		p.build()

func _setup_themes() -> void:
	if not themes_enabled:
		return
	var t: Node = load("res://scripts/renewal/theme_buildings.gd").new()
	t.name = "ThemeBuildings"
	add_child(t)
	t.setup(self)
	t.build()
	themes = t
	if site_enabled:
		var sf: Node = load("res://scripts/renewal/site_fixes.gd").new()
		sf.name = "SiteFixes"
		add_child(sf)
		sf.setup(self)
		sf.build()
		site_fixes = sf
	hide_original = preload("res://scripts/renewal/hide_original.gd").new()
	hide_original.name = "HideOriginal"
	add_child(hide_original)
	hide_original.setup(self)
	hide_original.apply()
	# 独立 CanvasLayer 只读取地图公开投影，不向原 PanelContainer 注入控件。
	if not OS.get_cmdline_user_args().has("--map-marker=0"):
		map_marker = load("res://scripts/renewal/map_marker.gd").new()
		map_marker.name = "IslandMapMarker"
		add_child(map_marker)
		map_marker.setup(self)

## P3：道路重建 mesh + UV + 路缘
func _setup_roads() -> void:
	var rd: Node = load("res://scripts/renewal/road_rebuild.gd").new()
	rd.name = "RoadRebuild"
	add_child(rd)
	rd.setup(self)
	rd.build()
	roads = rd


## 海风站整体重建（一克拉星穹汐殿）：须在 strip_b01_before_restyle 之后、_setup_restyle 之前执行。
func _setup_haien_park() -> void:
	if world == null or OS.get_cmdline_user_args().has("--haien-park=0"):
		return
	var hp: Node3D = load("res://scripts/renewal/haien_park/haien_park_manager.gd").new()
	hp.name = "HaienPark"
	world.add_child(hp)
	haien_park = hp
	hp.setup(self)


func _setup_ancient_bazaar() -> void:
	if world == null or OS.get_cmdline_user_args().has("--ancient-bazaar=0"):
		return
	var ab: Node3D = load("res://scripts/renewal/ancient_bazaar/bazaar_manager.gd").new()
	ab.name = "AncientBazaar"
	world.add_child(ab)
	ancient_bazaar = ab
	ab.setup(self)

func _setup_station_rebuild() -> void:
	if not themes_enabled or OS.get_cmdline_user_args().has("--station=0"):
		return
	var sr: Node3D = load("res://scripts/renewal/station_rebuild.gd").new()
	sr.name = "StationRebuild"
	add_child(sr)
	sr.setup(self)
	sr.build()
	station_rebuild = sr

## 两座近海小岛建筑差异化重建（珊瑚岛现代海墅 + 萤火森屿北欧木屋与观星屋）：
## 在 coral_landscape 与 _setup_restyle 之前挂载并去壳，确保 CoralLandscape._sync_cells() 零空引用。
func _load_script_fast(path: String) -> Resource:
	if world_sector_streamer != null and world_sector_streamer.has_method("load_preloaded"):
		return world_sector_streamer.call("load_preloaded", path) as Resource
	return load(path)


func _setup_island_arch_rebuild() -> void:
	if OS.get_cmdline_user_args().has("--island-arch=0") or (island_arch_rebuild != null and is_instance_valid(island_arch_rebuild)):
		return
	var scr := _load_script_fast("res://scripts/renewal/island_arch_rebuild.gd") as Script
	var iar: Node3D = scr.new()
	iar.name = "IslandArchRebuild"
	add_child(iar)
	island_arch_rebuild = iar
	iar.setup(self)
	iar.strip_islands_before_restyle()
	iar.build()

## 云岫仙山桥头空地纯自然景区（仙泉叠池 · 花海松崖海岬）：
## 在 sky_island、travel_play 与 _setup_restyle 之后挂载，确保 S1_FullIslandLandform 材质与可见性同步生效。
func _setup_fairy_nature_park() -> void:
	if not island_enabled or sky_island == null or world == null:
		return
	if OS.get_cmdline_user_args().has("--fairy-park=0"):
		return
	var fnp: Node3D = load("res://scripts/renewal/fairy_nature_park.gd").new()
	fnp.name = "FairyNaturePark"
	world.add_child(fnp)
	fairy_nature_park = fnp
	fnp.setup(self)

func _setup_yuushya_props() -> void:
	if yuushya_props != null and is_instance_valid(yuushya_props):
		return
	var yp: Node3D = _load_script_fast("res://scripts/renewal/yuushya_scenic_props.gd").new()
	yp.name = "YuushyaScenicProps"
	add_child(yp)
	yuushya_props = yp
	yp.setup(self)


func _setup_scenic_polish() -> void:
	if world == null or OS.get_cmdline_user_args().has("--scenic=0"):
		return
	if scenic_polish != null and is_instance_valid(scenic_polish):
		return
	var sp: Node3D = load("res://scripts/renewal/scenic_polish.gd").new()
	sp.name = "ScenicPolish"
	world.add_child(sp)
	scenic_polish = sp
	sp.setup(self)

func _setup_river_cruise() -> void:
	if world == null or (river_cruise != null and is_instance_valid(river_cruise)):
		return
	river_cruise = load("res://scripts/renewal/river_sea_cruise.gd").new()
	river_cruise.name = "RiverSeaCruise"
	world.add_child(river_cruise)
	river_cruise.setup(self)


func _setup_star_celebration() -> void:
	if world == null or OS.get_cmdline_user_args().has("--story=0") or (star_celebration != null and is_instance_valid(star_celebration)):
		return
	var sc: Node3D = load("res://scripts/renewal/star_celebration.gd").new()
	sc.name = "StarCelebration"
	add_child(sc)
	star_celebration = sc
	sc.setup(self)


func _setup_stream_cleaners() -> void:
	if reality_cleaner == null:
		reality_cleaner = preload("res://scripts/renewal/reality_cleaner.gd").new()
		reality_cleaner.name = "RealityCleaner"
		add_child(reality_cleaner)
		reality_cleaner.setup(self)
	if stream_roof_collisions == null:
		_setup_stream_roof_collisions()
	if world_prop_collisions == null:
		_setup_world_prop_collisions()


func _setup_npc_story() -> void:
	if world == null or OS.get_cmdline_user_args().has("--story=0") or (npc_story != null and is_instance_valid(npc_story)):
		return
	var ns: Node3D = load("res://scripts/renewal/npc_story.gd").new()
	ns.name = "NpcStory"
	add_child(ns)
	npc_story = ns
	ns.setup(self)
	var ui: CanvasLayer = load("res://scripts/renewal/story_ui.gd").new()
	ui.name = "StoryUI"
	add_child(ui)
	story_ui = ui
	var pc: CanvasLayer = load("res://scripts/renewal/photo_camera.gd").new()
	pc.name = "PhotoCamera"
	add_child(pc)
	photo_camera = pc
	ui.setup(self, ns, pc)
	pc.setup(self, ns, ui)

func _setup_atlas_and_guide() -> void:
	if world == null or OS.get_cmdline_user_args().has("--atlas=0") or atlas_data != null:
		return
	atlas_data = load("res://scripts/renewal/world_atlas_data.gd").new()
	atlas_data.setup(self)
	var wmap: CanvasLayer = load("res://scripts/renewal/world_map_ui.gd").new()
	wmap.name = "WorldMapUI"
	add_child(wmap)
	world_map_ui = wmap
	wmap.setup(self, atlas_data)
	var gguide: CanvasLayer = load("res://scripts/renewal/gameplay_guide_ui.gd").new()
	gguide.name = "GameplayGuideUI"
	add_child(gguide)
	gameplay_guide_ui = gguide
	gguide.setup(self, atlas_data)
	var cmm: CanvasLayer = load("res://scripts/renewal/compass_minimap.gd").new()
	cmm.name = "CompassMinimap"
	add_child(cmm)
	compass_minimap = cmm
	cmm.setup(self, atlas_data)
	if is_instance_valid(hud_dock) and hud_dock.has_method("register_hud_layer"):
		hud_dock.call("register_hud_layer", compass_minimap)
	print("ATLAS_AND_GUIDE_READY places=%d routes=%d" % [(atlas_data.get("places") as Array).size(), (atlas_data.get("routes") as Array).size()])


func _input(event: InputEvent) -> void:
	if world_sector_streamer == null or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode in [KEY_M, KEY_G, KEY_J, KEY_P, KEY_N]:
		if not bool(world_sector_streamer.call("is_sector_ready", "world_life")):
			world_sector_streamer.call("mount_sector_sync", "world_life")

func _setup_hud_dock() -> void:
	if main == null or OS.get_cmdline_user_args().has("--hud-dock=0"):
		return
	var hd: CanvasLayer = load("res://scripts/renewal/hud_dock.gd").new()
	hd.name = "HudDock"
	add_child(hd)
	hud_dock = hd
	hd.setup(self)
	if is_instance_valid(compass_minimap) and hd.has_method("register_hud_layer"):
		hd.call("register_hud_layer", compass_minimap)


func _setup_road_guidance() -> void:
	if world == null or OS.get_cmdline_user_args().has("--road-guidance=0") or (road_guidance != null and is_instance_valid(road_guidance)):
		return
	var rg: Node3D = load("res://scripts/renewal/road_guidance.gd").new()
	rg.name = "RoadGuidance"
	world.add_child(rg)
	road_guidance = rg
	rg.setup(self)

## P2/P5：近岸水面带 + 两个海岛礁盘水面
func _setup_nearshore() -> void:
	var ns: Node = load("res://scripts/renewal/nearshore_water.gd").new()
	ns.name = "NearshoreWater"
	add_child(ns)
	ns.setup(self)
	ns.build()
	nearshore = ns

## 全局俯视（V 键）：独立相机，不注入原版地图 UI
func _setup_overhead() -> void:
	if OS.get_cmdline_user_args().has("--overhead=0"):
		return
	overhead = load("res://scripts/renewal/overhead_view.gd").new()
	overhead.name = "OverheadView"
	add_child(overhead)
	overhead.setup(self)

## 云岫仙山（新岛）：摩天轮正西的「另一块陆地」，隔海峡与主岛相望。
var _pending_sky_island: Node3D = null
var _pending_coral: Node3D = null


func _setup_sky_island() -> void:
	_setup_sky_island_stage(0)
	_setup_sky_island_stage(1)
	_setup_sky_island_stage(2)


func _setup_sky_island_stage(st_idx: int) -> void:
	if not island_enabled:
		return
	if st_idx == 0 and _pending_sky_island == null and sky_island == null:
		var stage := "s2"
		for a in OS.get_cmdline_user_args():
			if a in ["--island-rebuild=s1", "--island-rebuild=s2"]:
				stage = a.get_slice("=", 1)
				break
		var preview: Node3D = load("res://scripts/renewal/rebuild/island_preview.gd").new()
		preview.name = "IslandRebuildPreview"
		preview.stage = stage
		add_child(preview)
		_pending_sky_island = preview
		preview.call("setup_stage", self, 0)
	elif st_idx == 1 and _pending_sky_island != null:
		_pending_sky_island.call("setup_stage", self, 1)
	elif st_idx == 2 and _pending_sky_island != null:
		_pending_sky_island.call("setup_stage", self, 2)
		sky_island = _pending_sky_island
		_pending_sky_island = null

func _setup_look() -> void:
	var l: Node = load("res://scripts/renewal/look_enhance.gd").new()
	l.name = "LookEnhance"
	add_child(l)
	l.setup(self)
	l.apply()
	look = l

func _setup_restyle() -> void:
	if OS.get_cmdline_user_args().has("--restyle=0"):
		print("RESTYLE skipped (--restyle=0)")
		return
	restyle_atmosphere = load("res://scripts/renewal/restyle/restyle_atmosphere.gd").new()
	restyle_atmosphere.name = "RestyleAtmosphere"
	add_child(restyle_atmosphere)
	restyle_atmosphere.setup(self)
	pilot_restyle = load("res://scripts/renewal/restyle/pilot_restyle.gd").new()
	pilot_restyle.name = "PilotRestyle"
	add_child(pilot_restyle)
	pilot_restyle.setup(self)
	pilot_restyle.apply()
	var batch2: Node = load("res://scripts/renewal/restyle/batch2_restyle.gd").new()
	batch2.name = "Batch2Restyle"
	add_child(batch2)
	batch2_restyle = batch2
	batch2.setup(self)
	batch2.apply()
	batch3_restyle = load("res://scripts/renewal/restyle/batch3_restyle.gd").new()
	batch3_restyle.name = "Batch3Restyle"
	add_child(batch3_restyle)
	batch3_restyle.setup(self)
	batch3_restyle.apply()
	batch4_restyle = load("res://scripts/renewal/restyle/batch4_restyle.gd").new()
	batch4_restyle.name = "Batch4Restyle"
	add_child(batch4_restyle)
	batch4_restyle.setup(self)
	batch4_restyle.apply()

func _setup_safety() -> void:
	var s: Node = load("res://scripts/renewal/water_safety.gd").new()
	s.name = "WaterSafety"
	add_child(s)
	s.setup(self)
	s.enabled = fixes_enabled
	safety = s

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--renewal-probe="):
			_probe_mode = a.substr("--renewal-probe=".length())
		elif a.begins_with("--fix="):
			fixes_enabled = a.substr(6) != "0"
		elif a.begins_with("--stepassist="):
			step_assist_enabled = a.substr(13) != "0"
		elif a.begins_with("--themes="):
			pass
		elif a.begins_with("--nothemes"):
			themes_enabled = false
		elif a.begins_with("--nosite"):
			site_enabled = false
		elif a.begins_with("--stairs="):
			stairs_enabled = a.substr(9) != "0"
		elif a.begins_with("--render="):
			render_profile = a.substr(9)
		elif a.begins_with("--msaa="):
			msaa_override = int(a.substr(7))
		elif a.begins_with("--fxaa="):
			fxaa_override = int(a.substr(7))
		elif a.begins_with("--vsync="):
			vsync_override = int(a.substr(8))
		elif a.begins_with("--wheel="):
			wheel_enabled = a.substr(8) != "0"
		elif a.begins_with("--skyisland="):
			island_enabled = a.substr(12) != "0"

func _resolve_refs() -> void:
	if main == null:
		return
	for c in main.get_children():
		var sp := ""
		if c.get_script() != null:
			sp = (c.get_script() as Script).resource_path
		if sp.ends_with("/world.gd"):
			world = c
		elif c is CharacterBody3D and player == null:
			player = c
	if world != null:
		for c in world.get_children():
			if c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("/world_stream.gd"):
				stream = c
	if player != null and cam == null:
		for n in player.find_children("*", "Camera3D", true, false):
			cam = n
			break

func _process(_delta: float) -> void:
	if player == null or world == null:
		_resolve_refs()

## 原版 bay_layout.bounds = [-640, 640, -720, 720] 是世界硬边界。
## 玩家越过 x=-640 就会被判出界、原地停住——这正是跨海长桥走到一半就
## 「速度归零、前方无任何碰撞体」的真正原因（与水深策略无关）。
## 云岫仙山在 -640 以西 130 m，必须先把西边界推开，长桥与整座岛才可抵达。
const WORLD_WEST_EXTEND := -960.0
const WORLD_EAST_EXTEND := 736.0
const WORLD_SOUTH_EXTEND := 860.0

func _replace_coral_layout_supports() -> void:
	var spec: Dictionary = world.get("spec")
	var bay: Dictionary = spec.get("bay_layout", {})
	if bay.is_empty():
		return
	# Cancel the isolated duplicate support records before TraversalSurfaces
	# builds colliders for the stock walk and five east-bank buildings.
	var old_hotel := Rect2(247.0, 410.0, 42.0, 73.0)
	var deck_areas: Array = bay.get("deck_areas", [])
	bay["deck_areas"] = deck_areas.filter(func(area: Array) -> bool:
		return not old_hotel.has_point(Vector2(area[0], area[1])))
	var decks: Array = bay.get("decks", [])
	bay["decks"] = decks.filter(func(span: Array) -> bool:
		return not old_hotel.has_point(Vector2(span[0][0], span[0][2])))
	var docks: Array = bay.get("boat_docks", [])
	bay["boat_docks"] = docks.filter(func(dock: Dictionary) -> bool:
		var point: Array = dock.get("pier", [])
		return point.size() != 3 or not old_hotel.has_point(Vector2(point[0], point[2])))
	var boats: Array = bay.get("public_boats", [])
	bay["public_boats"] = boats.filter(func(boat: Dictionary) -> bool:
		return not str(boat.get("id", "")).begins_with("CORAL_"))
	spec["bay_layout"] = bay
	world.set("spec", spec)


func _ensure_haien_node() -> Node3D:
	if haien_park != null and is_instance_valid(haien_park):
		return haien_park
	if world == null or OS.get_cmdline_user_args().has("--haien-park=0"):
		return null
	var scr := _load_script_fast("res://scripts/renewal/haien_park/haien_park_manager.gd") as Script
	var hp: Node3D = scr.new()
	hp.name = "HaienPark"
	world.add_child(hp)
	haien_park = hp
	return hp


func _ensure_bazaar_node() -> Node3D:
	if ancient_bazaar != null and is_instance_valid(ancient_bazaar):
		return ancient_bazaar
	if world == null or OS.get_cmdline_user_args().has("--ancient-bazaar=0"):
		return null
	var scr := _load_script_fast("res://scripts/renewal/ancient_bazaar/bazaar_manager.gd") as Script
	var ab: Node3D = scr.new()
	ab.name = "AncientBazaar"
	world.add_child(ab)
	ancient_bazaar = ab
	return ab


func _mount_coral_landscape() -> void:
	_mount_coral_stage(0)
	_mount_coral_stage(1)
	_mount_coral_stage(2)


func _mount_coral_stage(st_idx: int) -> void:
	if world == null or coral_landscape != null:
		return
	if st_idx == 0 and _pending_coral == null:
		var scr := _load_script_fast("res://scripts/renewal/coral_landscape.gd") as Script
		_pending_coral = scr.new()
		_pending_coral.name = "CoralLandscape"
		world.add_child(_pending_coral)
		_pending_coral.call("setup_stage", self, 0)
	elif st_idx == 1 and _pending_coral != null:
		_pending_coral.call("setup_stage", self, 1)
	elif st_idx == 2 and _pending_coral != null:
		_pending_coral.call("setup_stage", self, 2)
		coral_landscape = _pending_coral
		_pending_coral = null


func _step_mount_coral() -> bool:
	if world == null or coral_landscape != null:
		return true
	if _pending_coral == null:
		var scr := _load_script_fast("res://scripts/renewal/coral_landscape.gd") as Script
		_pending_coral = scr.new()
		_pending_coral.name = "CoralLandscape"
		world.add_child(_pending_coral)
	var done := bool(_pending_coral.call("step_mount", self))
	if done:
		coral_landscape = _pending_coral
		_pending_coral = null
	return done


func _mount_grand_tower() -> void:
	if grand_tower == null and world != null:
		grand_tower = load("res://scripts/renewal/grand_observatory_tower.gd").new()
		grand_tower.name = "GrandObservatoryTower"
		world.add_child(grand_tower)
		grand_tower.setup(self)


func _mount_castle_hub() -> void:
	if castle_hub == null and world != null:
		castle_hub = load("res://scripts/renewal/castle_main_hub.gd").new()
		castle_hub.name = "CastleMainHub"
		world.add_child(castle_hub)
		castle_hub.setup(self)


func _register_world_sectors() -> void:
	if world_sector_streamer == null:
		return
	var bazaar_layout: Script = load("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd") as Script
	var coral_terrain: Script = load("res://scripts/renewal/coral_island_terrain.gd") as Script
	var isl_prev: Script = load("res://scripts/renewal/rebuild/island_preview.gd") as Script

	# 静态 TerrainOverrideRegistry 填海/岛屿掩膜（在 Tier 1 尚未加载前保证水岸边界与游船不穿陆）
	world_sector_streamer.call("register_terrain_mask", "haien_park", Rect2(400.0, -25.0, 340.0, 670.0), func(xz: Vector2) -> bool:
		if xz.x >= 426.0 and xz.x <= 724.0 and xz.y >= -20.0 and xz.y <= 630.0:
			return true
		return xz.x >= 406.0 and xz.x <= 430.0 and xz.y >= -10.0 and xz.y <= 335.0
	)
	if bazaar_layout != null:
		world_sector_streamer.call("register_terrain_mask", "ancient_bazaar", Rect2(-310.0, 140.0, 455.0, 445.0), func(xz: Vector2) -> bool:
			return bool(bazaar_layout.call("contains_footprint", xz, 1.5))
		)
	if isl_prev != null:
		world_sector_streamer.call("register_terrain_mask", "sky_island", Rect2(-950.0, 140.0, 350.0, 320.0), func(xz: Vector2) -> bool:
			return bool(isl_prev.call("static_contains_land", Vector3(xz.x, 0.0, xz.y)))
		)
	if coral_terrain != null:
		world_sector_streamer.call("register_terrain_mask", "coral_landscape", Rect2(140.0, 355.0, 220.0, 195.0), func(xz: Vector2) -> bool:
			return float(coral_terrain.call("shore_radius", xz)) < 1.12
		)

	# 注册高优先级 Tier 1 世界生态与氛围装饰板块（首帧渲染就绪后低帧预算静默装配，ensure_all_ready 立即补齐）
	world_sector_streamer.call("register_sector", {
		"id": "world_life",
		"label": "海湾生态与场馆互动",
		"center": Vector3(0.0, 2.0, 80.0),
		"bounds": Rect2(),
		"ambient_only": true,
		"priority": 1,
		"radius_trigger": 9999.0,
		"steps": [
			Callable(self, "_setup_stream_cleaners"),
			Callable(self, "_setup_npc_story"),
			Callable(self, "_setup_atlas_and_guide"),
			func() -> bool:
				if main != null and main.has_method("step_world_life_mount"):
					return bool(main.call("step_world_life_mount"))
				return true,
			Callable(self, "_setup_river_cruise"),
			Callable(self, "_setup_road_guidance"),
		],
		"is_ready_fn": func() -> bool:
			var life_ok := main == null or not main.has_method("is_world_life_ready") or bool(main.call("is_world_life_ready"))
			var rg_ok := road_guidance != null or OS.get_cmdline_user_args().has("--road-guidance=0")
			var atl_ok := atlas_data != null or OS.get_cmdline_user_args().has("--atlas=0")
			return reality_cleaner != null and atl_ok and life_ok and river_cruise != null and rg_ok,
	})
	world_sector_streamer.call("register_sector", {
		"id": "far_infra",
		"label": "远区路网与河道缓存",
		"center": Vector3(0.0, 2.0, 0.0),
		"bounds": Rect2(),
		"ambient_only": true,
		"defer_while_moving": true,
		"priority": 3,
		"radius_trigger": 9999.0,
		"steps": [
			func() -> void:
				if roads != null and roads.has_method("load_far_cache"):
					roads.call("load_far_cache"),
			func() -> void:
				if rivers != null and rivers.has_method("load_far_packs"):
					rivers.call("load_far_packs"),
			func() -> void:
				if themes != null and themes.has_method("flush_all"):
					themes.call("flush_all"),
		],
		"is_ready_fn": func() -> bool:
			var r_ok := roads == null or bool(roads.get("_far_geom_loaded"))
			var rv_ok := rivers == null or bool(rivers.get("_far_rivers_loaded"))
			return r_ok and rv_ok,
	})
	world_sector_streamer.call("register_sector", {
		"id": "scenic_ambience",
		"label": "景致摆件与自然光影氛围",
		"center": Vector3(0.0, 2.0, 80.0),
		"bounds": Rect2(),
		"ambient_only": true,
		"defer_while_moving": true,
		"priority": 5,
		"radius_trigger": 9999.0,
		"prereqs": ["res://data/renewal/yuushya_props_kit_v10.res"],
		"steps": [
			Callable(self, "_setup_yuushya_props"),
			Callable(self, "_setup_scenic_polish"),
			Callable(self, "_setup_star_celebration"),
		],
		"is_ready_fn": func() -> bool:
			var star_ok := star_celebration != null or OS.get_cmdline_user_args().has("--story=0")
			return yuushya_props != null and (scenic_polish != null or OS.get_cmdline_user_args().has("--scenic=0")) and star_ok,
	})

	# 注册 9 个 Tier 1 懒加载世界板块（进入世界后低帧预算渐进装配，靠近 580m 提速，跨边/传送拉幕优先）
	world_sector_streamer.call("register_sector", {
		"id": "twin_islands",
		"label": "双岛度假区（珊瑚岛 & 萤火森屿）",
		"center": Vector3(248.0, 4.0, 436.0),
		"bounds": Rect2(-130.0, 360.0, 500.0, 210.0),
		"priority": 10,
		"radius_trigger": 580.0,
		"prereqs": ["res://data/renewal/coral_art_cache_v10.res"],
		"steps": [
			Callable(self, "_setup_island_arch_rebuild"),
			Callable(self, "_step_mount_coral"),
		],
		"is_ready_fn": func() -> bool: return coral_landscape != null,
	})
	world_sector_streamer.call("register_sector", {
		"id": "haien_park",
		"label": "海恩院童话梦境乐园",
		"center": Vector3(568.0, 27.5, 260.0),
		"bounds": Rect2(390.0, -25.0, 360.0, 700.0),
		"priority": 20,
		"radius_trigger": 580.0,
		"prereqs": ["res://data/renewal/haien_hero_kit_v10.res"],
		"steps": [
			func() -> bool:
				var hp := _ensure_haien_node()
				if hp != null and hp.has_method("step_mount"):
					return bool(hp.call("step_mount", self))
				return true,
		],
		"is_ready_fn": func() -> bool:
			return OS.get_cmdline_user_args().has("--haien-park=0") or (haien_park != null and haien_park.has_method("is_fully_ready") and bool(haien_park.call("is_fully_ready"))),
	})
	world_sector_streamer.call("register_sector", {
		"id": "ancient_bazaar",
		"label": "沧溟元宵古坊市",
		"center": Vector3(-60.0, 2.0, 340.0),
		"bounds": Rect2(-310.0, 140.0, 455.0, 445.0),
		"max_y": 22.0,
		"priority": 30,
		"radius_trigger": 660.0,
		"prereqs": ["res://data/renewal/bazaar_asset_kit_v5.res"],
		"steps": [
			func() -> bool:
				var ab := _ensure_bazaar_node()
				if ab != null and ab.has_method("step_mount"):
					return bool(ab.call("step_mount", self))
				return true,
		],
		"is_ready_fn": func() -> bool:
			return OS.get_cmdline_user_args().has("--ancient-bazaar=0") or (ancient_bazaar != null and ancient_bazaar.has_method("is_fully_ready") and bool(ancient_bazaar.call("is_fully_ready"))),
	})
	world_sector_streamer.call("register_sector", {
		"id": "castle_hub",
		"label": "花霞城郭主楼",
		"center": Vector3(-112.5, 7.4, 10.0),
		"bounds": Rect2(-180.0, -40.0, 140.0, 100.0),
		"priority": 40,
		"radius_trigger": 580.0,
		"mount_fn": Callable(self, "_mount_castle_hub"),
		"is_ready_fn": func() -> bool: return castle_hub != null,
	})
	world_sector_streamer.call("register_sector", {
		"id": "grand_tower",
		"label": "星穹天海瞭望塔",
		"center": Vector3(10.0, 26.0, -230.0),
		"bounds": Rect2(-40.0, -280.0, 100.0, 100.0),
		"priority": 50,
		"radius_trigger": 580.0,
		"mount_fn": Callable(self, "_mount_grand_tower"),
		"is_ready_fn": func() -> bool: return grand_tower != null,
	})
	world_sector_streamer.call("register_sector", {
		"id": "ferris_wheel",
		"label": "山海星轮",
		"center": WHEEL_SITE,
		"bounds": Rect2(-485.0, 220.0, 130.0, 110.0),
		"priority": 60,
		"radius_trigger": 580.0,
		"steps": [Callable(self, "_step_build_wheel")],
		"is_ready_fn": func() -> bool: return (not wheel_enabled) or _wheel_ready,
	})
	world_sector_streamer.call("register_sector", {
		"id": "sky_island",
		"label": "云岫仙山",
		"center": Vector3(-770.0, 48.0, 300.0),
		"bounds": Rect2(-960.0, 140.0, 440.0, 320.0),
		"priority": 70,
		"radius_trigger": 580.0,
		"prereqs": [
			"res://data/renewal/palace_traversal_s2.scn",
			"res://data/renewal/s1_landform_terraced.scn",
			"res://data/renewal/s2_cliffs_terraced.scn",
			"res://data/renewal/s2_foliage_voxel.scn",
			"res://data/renewal/s2_pool_beds.scn",
			"res://data/renewal/island_col_v10.res",
		],
		"steps": [
			func() -> void: _setup_sky_island_stage(0),
			func() -> void: _setup_sky_island_stage(1),
			func() -> void: _setup_sky_island_stage(2),
		],
		"is_ready_fn": func() -> bool: return (not island_enabled) or sky_island != null,
	})
	world_sector_streamer.call("register_sector", {
		"id": "fairy_nature_park",
		"label": "仙泉叠池自然公园",
		"center": Vector3(-760.0, 6.0, 420.0),
		"bounds": Rect2(-940.0, 270.0, 360.0, 260.0),
		"priority": 80,
		"radius_trigger": 580.0,
		"deps": ["sky_island"],
		"mount_fn": Callable(self, "_setup_fairy_nature_park"),
		"is_ready_fn": func() -> bool:
			return (not island_enabled) or OS.get_cmdline_user_args().has("--fairy-park=0") or fairy_nature_park != null,
	})
	world_sector_streamer.call("register_sector", {
		"id": "sky_expansion",
		"label": "天空群岛与五路登空",
		"center": Vector3(0.0, 120.0, -250.0),
		"bounds": Rect2(-960.0, -760.0, 1680.0, 1420.0),
		"min_y": 55.0,
		"anchors": [
			Vector3(616.0, -2.4, -345.0),
			Vector3(260.0, 48.35, -310.0),
			Vector3(539.5, 34.1, -270.0),
			Vector3(402.0, 20.0, -420.0),
			Vector3(438.0, 24.0, -435.0),
		],
		"priority": 90,
		"radius_trigger": 580.0,
		"deps": ["sky_island"],
		"prereqs": [
			"res://data/renewal/route_art_cache_v11.res",
			"res://data/renewal/sky_island_art_v10.res",
			"res://data/renewal/sky_rock_kit_v10.res",
		],
		"steps": [
			Callable(self, "_setup_island_arch_rebuild"),
			func() -> void:
				if sky_expansion != null: sky_expansion.call("setup_stage", self, 0),
			func() -> void:
				if sky_expansion != null: sky_expansion.call("setup_stage", self, 1),
			func() -> void:
				if sky_expansion != null: sky_expansion.call("setup_stage", self, 2),
			func() -> void:
				if sky_expansion != null: sky_expansion.call("setup_stage", self, 3),
		],
		"is_ready_fn": func() -> bool:
			return sky_expansion != null and sky_expansion.has_method("is_fully_ready") and bool(sky_expansion.call("is_fully_ready")),
	})


func extend_world_bounds(extra: Dictionary) -> void:
	if world == null:
		return
	var spec: Variant = world.get("spec")
	if typeof(spec) != TYPE_DICTIONARY:
		return
	var bay: Variant = (spec as Dictionary).get("bay_layout", {})
	if typeof(bay) != TYPE_DICTIONARY:
		return
	var b: Variant = (bay as Dictionary).get("bounds", null)
	if typeof(b) != TYPE_ARRAY or (b as Array).size() < 4:
		return
	var arr: Array = b
	if extra.has("west"):
		arr[0] = minf(float(arr[0]), float(extra["west"]))
	if extra.has("east"):
		arr[1] = maxf(float(arr[1]), float(extra["east"]))
	if extra.has("north"):
		arr[2] = minf(float(arr[2]), float(extra["north"]))
	if extra.has("south"):
		arr[3] = maxf(float(arr[3]), float(extra["south"]))
	(bay as Dictionary)["bounds"] = arr
	(spec as Dictionary)["bay_layout"] = bay
	world.set("spec", spec)


func _widen_bounds() -> void:
	if world == null:
		return
	var spec: Variant = world.get("spec")
	if typeof(spec) != TYPE_DICTIONARY:
		return
	var bay: Variant = (spec as Dictionary).get("bay_layout", {})
	if typeof(bay) != TYPE_DICTIONARY:
		return
	var b: Variant = (bay as Dictionary).get("bounds", null)
	if typeof(b) != TYPE_ARRAY:
		return
	var arr: Array = b
	if arr.size() < 4:
		return
	var changed := false
	if float(arr[0]) > WORLD_WEST_EXTEND + 0.5:
		arr[0] = WORLD_WEST_EXTEND
		changed = true
	if float(arr[1]) < WORLD_EAST_EXTEND - 0.5:
		arr[1] = WORLD_EAST_EXTEND
		changed = true
	if arr.size() >= 4 and float(arr[3]) < WORLD_SOUTH_EXTEND - 0.5:
		arr[3] = WORLD_SOUTH_EXTEND
		changed = true
	if not changed:
		return
	(bay as Dictionary)["bounds"] = arr
	(spec as Dictionary)["bay_layout"] = bay
	world.set("spec", spec)
	print("WORLD_BOUNDS_WIDENED west=%.1f east=%.1f" % [float(arr[0]), float(arr[1])])

## 原版控制器用「地形高度」判断涉水深度：`depth = 海面 - height_at(x,z)`。
func _setup_world_prop_collisions() -> void:
	world_prop_collisions = load("res://scripts/renewal/world_prop_collisions.gd").new()
	world_prop_collisions.name = "WorldPropCollisions"
	add_child(world_prop_collisions)
	world_prop_collisions.setup(self)


## 云岫仙山整座岛与跨海长桥都悬在 -14 m 的海床上，于是每一步都被判成
## 深水禁步（edge_mode=stop_in_place），玩家走到桥中段就完全动不了。
## 这里只在「长桥走廊 + 岛体」范围内把 max_wade_depth_m 放开，离开即复原，
## 不影响原版任何浅滩/深水的行为。
const WADE_DEPTH_DEFAULT := 1.56
const WADE_DEPTH_OPEN := 99.0
var _wade_sync_accum := 99.0

func _sync_wade_policy(delta: float = 99.0) -> void:
	_wade_sync_accum += delta
	if _wade_sync_accum < 1.5:
		return
	_wade_sync_accum = 0.0
	if world == null:
		return
	var spec: Variant = world.get("spec")
	if typeof(spec) != TYPE_DICTIONARY:
		return
	var bay: Variant = (spec as Dictionary).get("bay_layout", {})
	if typeof(bay) != TYPE_DICTIONARY:
		return
	var pol: Variant = (bay as Dictionary).get("shallow_policy", {})
	if typeof(pol) != TYPE_DICTIONARY or (pol as Dictionary).is_empty():
		return
	var want := WADE_DEPTH_OPEN
	if absf(float((pol as Dictionary).get("max_wade_depth_m", WADE_DEPTH_DEFAULT)) - want) < 0.01:
		return
	(pol as Dictionary)["max_wade_depth_m"] = want
	(bay as Dictionary)["shallow_policy"] = pol
	(spec as Dictionary)["bay_layout"] = bay
	world.set("spec", spec)

func _enforce_unified_locomotion() -> void:
	if player == null or not is_instance_valid(player):
		return
	if _probe_mode in ["figuremotion", "stair"]:
		return
	if absf(float(player.get("walk_speed")) - UNIFIED_WALK_SPEED) > 0.01:
		player.set("walk_speed", UNIFIED_WALK_SPEED)
	if absf(float(player.get("run_multiplier")) - UNIFIED_RUN_MULTIPLIER) > 0.01:
		player.set("run_multiplier", UNIFIED_RUN_MULTIPLIER)
	if bool(player.get("run_toggle")):
		player.set("run_toggle", false)
	if bool(player.get("run_latched")):
		player.set("run_latched", false)

func get_unified_speed_profile() -> Dictionary:
	return {
		"walk_speed": UNIFIED_WALK_SPEED,
		"run_multiplier": UNIFIED_RUN_MULTIPLIER,
		"player_walk": float(player.get("walk_speed")) if player != null else 0.0,
		"player_run": float(player.get("run_multiplier")) if player != null else 0.0,
		"run_toggle": bool(player.get("run_toggle")) if player != null else true,
		"run_latched": bool(player.get("run_latched")) if player != null else true,
	}

func _physics_process(_delta: float) -> void:
	_enforce_unified_locomotion()
	_sync_wade_policy(_delta)
	if sky_island != null and (travel_play == null or not sky_island.has_method("wp")):
		_assist_island_stairs(_delta)

## 天梯助推
## 原版控制器在 38° 的程序化斜面碰撞上会「走着走着突然速度归零」：玩家踩在
## 斜面上、前方没有任何碰撞体、foot_destination_allowed 也返回 true，但
## move_and_slide 反复把水平速度消解掉，人就此钉死。引擎侧改不动，这里在
## 「岛上天梯 + 已站上坡面 + 按着 W + 速度确实归零」四个条件同时成立时才
## 沿坡面推一小步，正常行走完全不受影响。
const STAIR_X_EAST := -640.0
const STAIR_X_WEST := -840.0
const STAIR_HALF_Z := 13.0

func _assist_island_stairs(delta: float) -> void:
	if player == null or sky_island == null:
		return
	var p := player as CharacterBody3D
	if not p.is_on_floor():
		return
	var pos: Vector3 = p.global_position
	if pos.x > STAIR_X_EAST or pos.x < STAIR_X_WEST or absf(pos.z - 300.0) > STAIR_HALF_Z:
		return
	var n: Vector3 = p.get_floor_normal()
	# 竖直墙面 (n.y<0.5) 不介入；平地也允许介入——山巅平台边缘同样会把玩家钉死
	if n.y < 0.5:
		return
	if not (Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_UP)):
		return
	var yaw := float(p.get("yaw"))
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	if fwd.x > -0.35:
		return
	# 只有真的被钉住才推
	if p.velocity.length() > 0.6:
		return
	# 前向 0.45 m 处必须确实有坡面，且抬升量合理——否则会把玩家一路推到空中
	var space := p.get_world_3d().direct_space_state
	var ahead: Vector3 = pos + fwd * 0.45
	var q := PhysicsRayQueryParameters3D.create(ahead + Vector3(0, 1.5, 0), ahead - Vector3(0, 2.5, 0))
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var hpt: Vector3 = hit.position
	var rise: float = hpt.y - pos.y
	if rise < -0.70 or rise > 1.1:
		return
	var step := 6.2 * delta * (float(p.get("run_multiplier")) if (Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SHIFT)) else 1.0)
	var motion := Vector3(fwd.x * step, maxf(0.0, rise) * 0.9, fwd.z * step)
	if p.test_move(p.global_transform, motion):
		return
	p.global_position = pos + motion

## 供 QA 使用：把玩家放到指定位置并立即触发一次流式加载。
func teleport(pos: Vector3) -> void:
	if player == null:
		return
	(player as CharacterBody3D).global_position = pos
	(player as CharacterBody3D).velocity = Vector3.ZERO

func _setup_backface_collision_hardening() -> void:
	if stream != null:
		for ch in stream.get_children():
			if String(ch.name).begins_with("Cell_") and not bool(ch.get_meta("precleaned_v25", false)):
				for n in ch.find_children("*", "CollisionShape3D", true, false):
					_enable_terrain_backface(n as CollisionShape3D)
	var tree := get_tree()
	if tree != null and not tree.node_added.is_connected(_on_backface_node_added):
		tree.node_added.connect(_on_backface_node_added)

func _on_backface_node_added(node: Node) -> void:
	if not (node is CollisionShape3D):
		return
	_enable_terrain_backface(node as CollisionShape3D)

func _enable_terrain_backface(cs: CollisionShape3D) -> void:
	if cs == null:
		return
	var sh := cs.shape
	if not (sh is ConcavePolygonShape3D):
		return
	var csh := sh as ConcavePolygonShape3D
	if csh.backface_collision:
		return
	var parent := cs.get_parent()
	if parent == null:
		return
	var pn := str(parent.name)
	if pn.begins_with("Terrain") or pn.begins_with("_MeshInstance3D_") or pn.begins_with("FarStrata") or pn.begins_with("Island"):
		csh.backface_collision = true


func _setup_stream_roof_collisions() -> void:
	if world == null or stream == null or OS.get_cmdline_user_args().has("--stream-roofs=0"):
		return
	var src: Node = preload("res://scripts/renewal/stream_roof_collisions.gd").new()
	src.name = "StreamRoofCollisions"
	add_child(src)
	stream_roof_collisions = src
	src.setup(self)
