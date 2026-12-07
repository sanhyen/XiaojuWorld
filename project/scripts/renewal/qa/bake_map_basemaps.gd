extends Node
## 4x4 密集正射分块烘焙 2048x2048 晴昼 / 星夜无缝航拍底图。
## 每块 440x440m 单独设流式中心、同步刷满 batch2/batch3/batch4/hide_original/reality_cleaner/shallow_rivers，并做陆内背景蓝洞自检。
## 用法：-- --renewal-probe=bake_map --offscreen

const CENTER_X := -140.0
const CENTER_Z := 20.0
const SPAN := 1760.0
const HALF_SPAN := 880.0
const GRID_DIV := 4
const TILE_PX := 512
const TILE_SPAN := SPAN / float(GRID_DIV)
const IMG_SIZE := 2048
const OUT_DIR := "D:/xiaojuWorld/renewal/work/atlas_bake"
const DEMOLISHED_BUILDING_IDS := [
	"H14", "BAKERY", "LISTENING_WEST", "LISTENING_EAST",
	"THEME_EVERYDAY", "CRAFT", "H13", "THEME_WAITING",
	"THEME_FROST", "THEME_BLOSSOM", "H10", "AZURE_VIEW",
	"CASTLE_PAPER", "CASTLE_CLOTH",
]

var layer: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var main: Node = layer.main
	main.call("start_game", false)
	await get_tree().create_timer(2.0).timeout

	for key in ["menu", "hud", "modal"]:
		var n: Variant = main.get(key)
		if n is CanvasItem:
			(n as CanvasItem).visible = false
	for uik in ["story_ui", "compass_minimap", "world_map_ui", "gameplay_guide_ui"]:
		var un: Variant = layer.get(uik)
		if un is CanvasLayer:
			(un as CanvasLayer).visible = false

	var wss: Variant = layer.get("world_sector_streamer")
	if wss != null and wss.has_method("ensure_all_ready"):
		wss.call("ensure_all_ready")
	var th: Variant = layer.get("themes")
	if th != null and th.has_method("flush_all"):
		th.call("flush_all")
	var env_ctrl: Variant = main.get("environment_controls")
	if env_ctrl is Node:
		(env_ctrl as Node).set_process(false)

	# 临时隐藏天空群岛、高空云层、高空 NPC/标识与浮空云路（避免投影、浮标或云幕遮挡地面）
	for sky_key in ["sky_expansion", "sky_glider", "sky_ferry", "sky_whale", "scenic_polish", "star_celebration"]:
		var sn: Variant = layer.get(sky_key)
		if sn is Node3D:
			(sn as Node3D).visible = false
	var ns_node: Variant = layer.get("npc_story")
	if ns_node is Node:
		for ch in (ns_node as Node).get_children():
			if ch is Node3D and (ch as Node3D).global_position.y >= 45.0:
				(ch as Node3D).visible = false
	var tp_node: Variant = layer.get("travel_play")
	if tp_node is Node:
		for ch in (tp_node as Node).get_children():
			if ch is Label3D and (ch as Node3D).global_position.y >= 45.0:
				(ch as Node3D).visible = false
	var surf_n: Variant = layer.get("surfaces")
	if surf_n is Node:
		for ch in (surf_n as Node).get_children():
			if ch is Node3D and str(ch.name).begins_with("CloudEdge"):
				(ch as Node3D).visible = false
			elif ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null:
				var smi := ch as MeshInstance3D
				var hidden_mat := StandardMaterial3D.new()
				hidden_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				hidden_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
				hidden_mat.no_depth_test = false
				for si in range(smi.mesh.get_surface_count()):
					var sname: String = ""
					if smi.mesh is ArrayMesh:
						sname = str((smi.mesh as ArrayMesh).surface_get_name(si)).to_lower()
					if "cloud" in sname:
						smi.set_surface_override_material(si, hidden_mat)

	var vp := SubViewport.new()
	vp.size = Vector2i(TILE_PX, TILE_PX)
	vp.world_3d = get_viewport().world_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	vp.use_hdr_2d = false
	add_child(vp)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = TILE_SPAN
	cam.near = 1.0
	cam.far = 1200.0
	vp.add_child(cam)
	cam.make_current()

	var env_node: WorldEnvironment = main.get("environment") as WorldEnvironment
	var env: Environment = env_node.environment if env_node != null else null
	var sun: DirectionalLight3D = main.get("sun") as DirectionalLight3D
	var atmo: Node = layer.get("restyle_atmosphere") as Node
	if atmo != null:
		atmo.set_process(false)

	var w: Node = layer.world
	var streamer: Variant = w.get("streamer") if w != null else null
	if streamer != null:
		streamer.set("background_loading", false)
		streamer.set("wide_view_lod", false)
		streamer.set("load_radius", 800.0)
		streamer.set("unload_radius", 2400.0)
		var fr: Variant = streamer.get("far_root")
		if fr is Node3D:
			(fr as Node3D).visible = false
		if streamer is Node:
			var dw: Node = (streamer as Node).get_node_or_null("DistantWorld")
			if dw is Node3D:
				(dw as Node3D).visible = false

	_export_elevation_mask(w, OUT_DIR + "/elevation_mask.png")
	_clear_visibility_culling(w)
	_clear_visibility_culling(layer)

	var day_full := Image.create(IMG_SIZE, IMG_SIZE, false, Image.FORMAT_RGBA8)
	var night_full := Image.create(IMG_SIZE, IMG_SIZE, false, Image.FORMAT_RGBA8)

	var tiles: Array[Dictionary] = []
	for iz in range(GRID_DIV):
		for ix in range(GRID_DIV):
			var cx: float = CENTER_X - HALF_SPAN + (float(ix) + 0.5) * TILE_SPAN
			var cz: float = CENTER_Z - HALF_SPAN + (float(iz) + 0.5) * TILE_SPAN
			tiles.append({"ix": ix, "iz": iz, "cx": cx, "cz": cz})

	var void_hits := 0
	for t: Dictionary in tiles:
		var cx := float(t["cx"])
		var cz := float(t["cz"])
		var ix := int(t["ix"])
		var iz := int(t["iz"])
		var focus := Vector3(cx, 12.0, cz)
		var sub_foci: Array = []
		for dz_off in [-150.0, 0.0, 150.0]:
			for dx_off in [-150.0, 0.0, 150.0]:
				sub_foci.append(Vector3(cx + dx_off, 12.0, cz + dz_off))
		if streamer != null and streamer.has_method("set_foci"):
			streamer.call("set_foci", sub_foci)
		for sf in sub_foci:
			if streamer != null and streamer.has_method("prepare"):
				await streamer.call("prepare", sf, 180.0)
			elif w != null and w.has_method("prepare_region"):
				w.call("prepare_region", sf, 220.0)
		for _wt in range(18):
			var all_ready := true
			if streamer != null and streamer.has_method("ready_near"):
				for sf in sub_foci:
					if not bool(streamer.call("ready_near", sf, 170.0)):
						all_ready = false
						break
			if all_ready:
				break
			await get_tree().process_frame

		await _flush_all_subsystems(focus)
		_clear_visibility_culling(w)
		_clear_visibility_culling(layer)

		cam.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(cx, 380.0, cz))

		# 晴昼拍片
		var b2: Variant = layer.find_child("Batch2Restyle", true, false)
		if b2 != null and b2.has_method("_update_night_lights"):
			b2.call("_update_night_lights", 0.0)
		if atmo != null and atmo.has_method("apply_preset"):
			atmo.call("apply_preset", 0, false)
		if env != null:
			env.fog_enabled = false
			env.volumetric_fog_enabled = false
			env.fog_density = 0.0
			env.glow_enabled = false
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.sdfgi_enabled = false
			env.ssr_enabled = false
			env.adjustment_enabled = false
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.18, 0.50, 0.64)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_sky_contribution = 0.0
			env.ambient_light_energy = 0.80
			env.ambient_light_color = Color(0.76, 0.86, 0.96)
		if sun != null:
			sun.rotation_degrees = Vector3(-54.0, -34.0, 0.0)
			sun.light_energy = 1.42
			sun.light_color = Color(1.0, 0.98, 0.92)
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 1400.0
			sun.directional_shadow_fade_start = 0.95
			sun.shadow_enabled = true
		for _i in range(5):
			await RenderingServer.frame_post_draw
		var tile_day := vp.get_texture().get_image()
		tile_day.convert(Image.FORMAT_RGBA8)
		var tile_void := _count_inland_bg_void_px(tile_day, cx, cz)
		void_hits += tile_void
		day_full.blit_rect(tile_day, Rect2i(0, 0, TILE_PX, TILE_PX), Vector2i(ix * TILE_PX, iz * TILE_PX))

		# 星夜拍片
		if b2 != null and b2.has_method("_update_night_lights"):
			b2.call("_update_night_lights", 1.0)
		if atmo != null and atmo.has_method("apply_preset"):
			atmo.call("apply_preset", 2, false)
		if env != null:
			env.fog_enabled = false
			env.volumetric_fog_enabled = false
			env.fog_density = 0.0
			env.glow_enabled = false
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.sdfgi_enabled = false
			env.ssr_enabled = false
			env.adjustment_enabled = false
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.055, 0.098, 0.165)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_sky_contribution = 0.0
			env.ambient_light_energy = 0.64
			env.ambient_light_color = Color(0.36, 0.48, 0.72)
		if sun != null:
			sun.rotation_degrees = Vector3(-58.0, 28.0, 0.0)
			sun.light_energy = 0.62
			sun.light_color = Color(0.62, 0.76, 0.98)
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 1400.0
			sun.directional_shadow_fade_start = 0.95
			sun.shadow_enabled = true
		for _i in range(5):
			await RenderingServer.frame_post_draw
		var tile_night := vp.get_texture().get_image()
		tile_night.convert(Image.FORMAT_RGBA8)
		night_full.blit_rect(tile_night, Rect2i(0, 0, TILE_PX, TILE_PX), Vector2i(ix * TILE_PX, iz * TILE_PX))
		print("BAKE_MAP tile=(%d,%d) center=(%.0f,%.0f) void_hits=%d done" % [ix, iz, cx, cz, tile_void])

	day_full.save_png(OUT_DIR + "/raw_day.png")
	night_full.save_png(OUT_DIR + "/raw_night.png")
	_export_meta()
	print("BAKE_MAP_TILED_DONE total_inland_void_hits=%d" % void_hits)
	if void_hits > 25:
		push_error("BAKE_MAP inland background void pixels detected: %d" % void_hits)
		get_tree().quit(3)
		return
	get_tree().quit(0)


func _clear_visibility_culling(root_n: Node) -> void:
	if root_n == null:
		return
	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is GeometryInstance3D:
			var gi := cur as GeometryInstance3D
			if gi.visibility_range_end > 0.0:
				gi.visibility_range_end = 0.0
			if gi.visibility_range_begin > 0.0:
				gi.visibility_range_begin = 0.0
			gi.visibility_range_end_margin = 0.0
		for ch in cur.get_children():
			stack.append(ch)


func _export_elevation_mask(w: Node, out_path: String) -> void:
	var m_res := 256
	var img := Image.create(m_res, m_res, false, Image.FORMAT_RGBA8)
	var min_x := CENTER_X - HALF_SPAN
	var min_z := CENTER_Z - HALF_SPAN
	var sky_isl: Variant = layer.get("sky_island")
	var space: PhysicsDirectSpaceState3D = w.get_viewport().world_3d.direct_space_state if w != null else null
	for py in range(m_res):
		var wz := min_z + (float(py) + 0.5) / float(m_res) * SPAN
		for px in range(m_res):
			var wx := min_x + (float(px) + 0.5) / float(m_res) * SPAN
			var h := -2.4
			if w != null and wx >= -560.0 and wx <= 460.0 and wz >= -760.0 and wz <= 580.0:
				h = float(w.call("height_at", wx, wz))
			var fairy_g := 0.0
			if wx >= -960.0 and wx <= -590.0 and wz >= 135.0 and wz <= 465.0 and space != null:
				var in_sky: bool = (sky_isl != null and sky_isl.has_method("contains_land") and bool(sky_isl.call("contains_land", Vector3(wx, 0.0, wz))))
				if in_sky or (wx >= -765.0 and wz >= 315.0):
					var q := PhysicsRayQueryParameters3D.create(Vector3(wx, 125.0, wz), Vector3(wx, -2.0, wz))
					q.collision_mask = 1
					var res: Dictionary = space.intersect_ray(q)
					if not res.is_empty():
						var hy := float(res["position"].y)
						if hy > h:
							h = hy
						if wx >= -765.0 and wx <= -600.0 and wz >= 315.0 and wz <= 445.0 and hy > -0.45:
							fairy_g = 1.0
			var r := clampf((h + 2.4) / 106.0, 0.0, 1.0)
			var a := clampf((h + 0.45) / 0.85, 0.0, 1.0)
			img.set_pixel(px, py, Color(r, fairy_g, 0.0, a))
	img.save_png(out_path)
	print("BAKE_MAP_ELEVATION_MASK_SAVED ", out_path)


func _flush_all_subsystems(focus: Vector3) -> void:
	var sd: Variant = layer.get("stream_dispatcher")
	if sd != null and sd.has_method("flush_all"):
		sd.call("flush_all")
	var ho: Variant = layer.get("hide_original")
	if ho != null and ho.has_method("flush_demolition"):
		ho.call("flush_demolition")
	if ho != null and ho.has_method("flush_near_budgeted"):
		ho.call("flush_near_budgeted", focus, 500.0, 60000)
	var b2: Variant = layer.find_child("Batch2Restyle", true, false)
	if b2 != null and b2.has_method("flush_pending"):
		b2.call("flush_pending", 100000)
	var riv: Variant = layer.get("rivers")
	if riv != null and riv.has_method("flush_pending"):
		riv.call("flush_pending")
	var b3: Variant = layer.get("batch3_restyle")
	if b3 != null and b3.has_method("flush_pending_cells"):
		b3.call("flush_pending_cells")
	var b4: Variant = layer.get("batch4_restyle")
	if b4 != null and b4.has_method("flush_pending_cells"):
		b4.call("flush_pending_cells")
	var rc: Variant = layer.get("reality_cleaner")
	if rc != null and rc.has_method("flush_now"):
		rc.call("flush_now", true)
	for _pf in range(3):
		await get_tree().process_frame
	if ho != null and ho.has_method("flush_demolition"):
		ho.call("flush_demolition")
	if b2 != null and b2.has_method("flush_pending"):
		b2.call("flush_pending", 100000)
	for _pf in range(4):
		await get_tree().process_frame


func _count_inland_bg_void_px(img: Image, cx: float, cz: float) -> int:
	# Check inland bounding region [-520..300] x [-520..220] for flat sky/clear-bg [22,151,193] holes
	var x_min := cx - TILE_SPAN * 0.5
	var z_min := cz - TILE_SPAN * 0.5
	var hits := 0
	for py in range(0, TILE_PX, 2):
		var wz := z_min + (float(py) / float(TILE_PX)) * TILE_SPAN
		if wz < -520.0 or wz > 220.0:
			continue
		for px in range(0, TILE_PX, 2):
			var wx := x_min + (float(px) / float(TILE_PX)) * TILE_SPAN
			if wx < -520.0 or wx > 300.0:
				continue
			var c := img.get_pixel(px, py)
			if absf(c.r8 - 22) <= 5 and absf(c.g8 - 151) <= 5 and absf(c.b8 - 193) <= 5:
				hits += 4
	return hits


func _export_meta() -> void:
	var meta := {
		"center_x": CENTER_X,
		"center_z": CENTER_Z,
		"span": SPAN,
		"size_px": IMG_SIZE,
		"min_x": CENTER_X - SPAN * 0.5,
		"max_x": CENTER_X + SPAN * 0.5,
		"min_z": CENTER_Z - SPAN * 0.5,
		"max_z": CENTER_Z + SPAN * 0.5,
		"demolished_excluded": DEMOLISHED_BUILDING_IDS,
	}
	var f := FileAccess.open("D:/xiaojuWorld/renewal/project/data/renewal/map_basemap_meta.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "\t"))
	f.close()
	var f2 := FileAccess.open(OUT_DIR + "/meta.json", FileAccess.WRITE)
	f2.store_string(JSON.stringify(meta, "\t"))
	f2.close()

