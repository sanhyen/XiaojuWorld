extends Node
## Comprehensive v11 verification + multi-angle visual screenshot capture:
## A) Deepened rivers (depth >= 2.5m) + swim without forced pullback + water color depth
## B) Abundant waterfront bank stairs (>= 50) walkable from water onto dry bank
## C) High-source river-to-sea cruise boats (west ~96m & east ~70m sources -> bridges -> sea -> islands -> F disembark)
## D) Zero roof/floor/remnant clipping on Showcase + Theme buildings (gable orientation, greenhouse/research, stair wells, lamps)
## E) 200m Grand Observatory Tower (1F -> 180m express elevator + return, spiral stair, guardrails, 360° panoramic view, atlas & 6-floor blueprint)

const SHOT_DIR := "D:/xiaojuWorld/renewal/evidence/shots/v11_upgrades_20261125"

var layer: Node
var checks: Dictionary = {}
var _cam: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	var main: Node = layer.main
	main.call("start_game", false)
	await get_tree().create_timer(2.4).timeout

	var w: Node = layer.world
	var player := layer.get("player") as CharacterBody3D
	var atlas: RefCounted = layer.get("atlas_data")
	var rivers: Node = layer.get("rivers")
	var bnp: Node = layer.get("bridges_and_paths")
	var cruise: Node3D = layer.get("river_cruise")
	var tower: Node3D = layer.get("grand_tower")
	var safety: Node = layer.get("safety")

	# Hide overlays for crisp 3D inspection shots
	for k in ["hud", "menu", "modal"]:
		var n: Variant = main.get(k)
		if n is CanvasItem:
			(n as CanvasItem).visible = false
	for uik in ["story_ui", "compass_minimap", "world_map_ui", "gameplay_guide_ui"]:
		var un: Variant = layer.get(uik)
		if un is CanvasLayer:
			(un as CanvasLayer).visible = false

	_cam = Camera3D.new()
	_cam.fov = 66.0
	_cam.far = 3200.0
	main.add_child(_cam)
	_cam.current = true

	# ---------------------------------------------------------
	# Check D: Buildings roofs, stair holes & original lamp strip
	# ---------------------------------------------------------
	await _prepare(w, Vector3(-142.0, 8.6, 57.0))
	player.global_position = Vector3(-137.8, 6.72, 56.3)
	await _wait_frames(5)
	var mot_hr := PhysicsTestMotionParameters3D.new()
	mot_hr.from = player.global_transform
	mot_hr.motion = Vector3(0.0, 2.8, 0.0)
	var res_hr := PhysicsTestMotionResult3D.new()
	var hit_hr := PhysicsServer3D.body_test_motion(player.get_rid(), mot_hr, res_hr)
	var cm_stair_headroom := not hit_hr
	if hit_hr:
		print("DIAG_CM_HR hit collider=", res_hr.get_collider(), " pos=", res_hr.get_collision_point(), " ppos=", player.global_position)
	player.global_position = Vector3(-137.8, 8.75, 59.7)
	await _wait_frames(4)
	var hit_ex := player.test_move(player.global_transform, Vector3(0.0, 0.0, 0.7))
	player.global_position = Vector3(-137.8, 8.75, 60.2)
	await _wait_frames(3)
	var hit_cross := player.test_move(player.global_transform, Vector3(-4.0, 0.0, 0.0))
	player.global_position = Vector3(-142.0, 8.75, 60.2)
	await _wait_frames(3)
	var hit_balcony := player.test_move(player.global_transform, Vector3(0.0, 0.0, 2.4))
	var cm_stair_exit := (not hit_ex) and (not hit_cross) and (not hit_balcony)
	if not cm_stair_exit:
		print("DIAG_CM_EX hit_ex=", hit_ex, " hit_cross=", hit_cross, " hit_balcony=", hit_balcony)
	checks["castle_material_stair_clear"] = cm_stair_headroom and cm_stair_exit
	player.global_position = Vector3(-142.0, 8.75, 62.6)
	await _wait_frames(4)
	checks["castle_material_2f_clear"] = not player.test_move(player.global_transform, Vector3(3.2, 0.0, 0.0))
	await _cam_shot(w, null, Vector3(-152.0, 14.5, 74.0), Vector3(-142.0, 9.2, 57.0), "01_castle_material_fixed.png")

	await _cam_shot(w, null, Vector3(-215.0, 23.0, -200.0), Vector3(-215.0, 20.5, -215.0), "02_b04_greenhouse_roof.png")
	await _cam_shot(w, null, Vector3(276.0, 22.5, 38.0), Vector3(276.0, 19.0, 20.0), "03_z09_b4_roof_fixed.png")
	await _cam_shot(w, null, Vector3(-112.5, 32.0, 56.0), Vector3(-112.5, 28.0, 10.0), "04_castle_main_roof_stair.png")

	# ---------------------------------------------------------
	# Check A & B: Deepened Rivers & Waterfront Bank Stairs
	# ---------------------------------------------------------
	var r_depth := float(rivers.get("depth")) if rivers != null else 0.0
	var r_stairs := int(bnp.get("_river_stairs_built")) if bnp != null else 0
	checks["river_depth_m"] = r_depth
	checks["river_depth_deepened"] = (r_depth >= 2.5)
	checks["river_stairs_built"] = r_stairs
	checks["river_stairs_abundant"] = (r_stairs >= 50)

	# Test river float & zero forced recovery inside deepened east river
	await _prepare(w, Vector3(272.0, 0.5, 200.0))
	var rec_before := int(safety.get("recover_count")) if safety != null else 0
	player.global_position = Vector3(272.0, -0.8, 200.0)
	await get_tree().create_timer(2.4).timeout
	var rec_after := int(safety.get("recover_count")) if safety != null else 0
	checks["river_swim_no_forced_recover"] = (rec_after == rec_before) and (player.global_position.y > -2.5)
	await _cam_shot(w, player, Vector3(254.0, 14.5, 226.0), Vector3(272.0, 0.5, 198.0), "05_east_river_deep_and_stairs.png")
	await _cam_shot(w, player, Vector3(-460.0, 14.0, 142.0), Vector3(-484.0, 1.5, 114.0), "06_west_river_deep_and_stairs.png")

	# ---------------------------------------------------------
	# Check C: High-Source River-to-Sea Cruise Boats
	# ---------------------------------------------------------
	var dks: Array = cruise.get("docks") as Array if cruise != null else []
	checks["cruise_docks_count"] = dks.size()
	var has_west_src := false
	var has_east_src := false
	for dk in dks:
		if str(dk.get("id", "")) == "west_source":
			has_west_src = (dk["spawn_pos"] as Vector3).y > 85.0
		elif str(dk.get("id", "")) == "east_source":
			has_east_src = (dk["spawn_pos"] as Vector3).y > 60.0
	checks["cruise_high_sources_ready"] = has_west_src and has_east_src

	var west_boarded := bool(cruise.call("board_dock", "west_source")) if cruise != null else false
	checks["cruise_west_boarded"] = west_boarded
	if west_boarded:
		await _wait_frames(8)
		var b_node: Node3D = (cruise.get("active_boat") as Dictionary).get("node") as Node3D
		cruise.set("freeze_motion", true)
		await _prepare(w, b_node.global_position)
		await _cam_shot(w, null, b_node.global_position + Vector3(8.5, 4.2, 10.5), b_node.global_position + Vector3(0.0, 0.5, 0.0), "07_cruise_west_source_96m.png")
		cruise.set("freeze_motion", false)
		# Check mid-stream clearance under low bridge (-475.5, 3.66, 267.5)
		b_node.global_position = Vector3(-477.5, 3.80, 260.0)
		await _prepare(w, b_node.global_position)
		await _wait_frames(10)
		cruise.set("freeze_motion", true)
		await _cam_shot(w, null, Vector3(-482.5, 5.4, 250.0), Vector3(-476.5, 4.2, 266.0), "08_cruise_midstream_bridge.png")
		cruise.set("freeze_motion", false)
		# Move boat to sea approaching twin islands
		b_node.global_position = Vector3(135.0, -2.34, 415.0)
		await _prepare(w, Vector3(185.0, 0.0, 440.0))
		await _wait_frames(15)
		checks["cruise_sea_mode_ok"] = not bool(cruise.get("in_river"))
		await _cam_shot(w, null, Vector3(120.0, 12.0, 395.0), Vector3(210.0, 1.0, 445.0), "09_cruise_sea_islands.png")
		var land_pt: Vector3 = cruise.call("disembark") as Vector3
		checks["cruise_disembark_ok"] = (land_pt != Vector3.INF)

	# ---------------------------------------------------------
	# Check E: 200m Grand Observatory Tower
	# ---------------------------------------------------------
	var t_base := tower.get("base_pos") as Vector3 if tower != null else Vector3.ZERO
	var t_top := float(tower.get("top_deck_y")) if tower != null else 0.0
	var t_crown := float(tower.get("total_height_m")) if tower != null else 0.0
	checks["tower_height_m"] = t_crown
	checks["tower_deck_rise_m"] = t_top - t_base.y
	checks["tower_200m_ok"] = (t_crown >= 198.0 and (t_top - t_base.y) >= 179.5)

	await _prepare(w, t_base)
	await _cam_shot(w, null, t_base + Vector3(95.0, 88.0, 165.0), t_base + Vector3(0.0, 92.0, 0.0), "10_grand_tower_silhouette.png")
	await _cam_shot(w, null, t_base + Vector3(0.0, 4.2, 24.0), t_base + Vector3(0.0, 3.0, 0.0), "11_grand_tower_1f_lobby.png")

	# Ride express panoramic elevator 1F -> 180m top deck!
	await _prepare(w, t_base)
	player.global_position = t_base + Vector3(0.0, 0.25, 0.0)
	if layer != null and layer.get("safety") != null:
		layer.safety.on_post_travel(player.global_position)
	print("DIAG_ELEV_START ppos=", player.global_position, " cab_y=", tower.get("elevator_y"), " t_top=", t_top)
	var ride_up_started := bool(tower.call("ride_to_floor", 5, true)) if tower != null else false
	var arrived_top := false
	if ride_up_started:
		for _t in range(180):
			await get_tree().create_timer(0.1).timeout
			if _t % 20 == 0:
				print("DIAG_ELEV_T=", _t, " state=", tower.get("elevator_state"), " floor=", tower.get("elevator_floor_idx"), " cab_y=", tower.get("elevator_y"), " ppos=", player.global_position)
			if str(tower.get("elevator_state")) == "idle" and int(tower.get("elevator_floor_idx")) == 5:
				print("DIAG_ELEV_DONE ppos=", player.global_position, " t_top=", t_top)
				arrived_top = absf(player.global_position.y - t_top) < 1.5
				break
	checks["tower_elevator_1f_to_top"] = arrived_top

	# Verify 180m deck perimeter guardrail blocks falling off
	player.global_position = Vector3(t_base.x + 18.1, t_top + 0.25, t_base.z)
	await _wait_frames(4)
	var gr_hit := player.test_move(player.global_transform, Vector3(2.2, 0.0, 0.0))
	print("DIAG_GUARD ppos=", player.global_position, " hit=", gr_hit)
	checks["tower_top_guardrail_solid"] = gr_hit

	# Verify spiral stair openings at 1F entry (tangent foot x=r6.3 -> +Z/+Y ramp) and 180m top exit (angle=PI/2, r=6.3 -> r=8.2)
	player.global_position = Vector3(t_base.x + 6.3, t_base.y + 0.15, t_base.z - 1.2)
	await _wait_frames(3)
	var stair_1f_open := not player.test_move(player.global_transform, Vector3(0.0, 0.95, 2.2))
	print("DIAG_STAIR_1F ppos=", player.global_position, " open=", stair_1f_open)
	player.global_position = Vector3(t_base.x, t_top + 0.10, t_base.z + 6.3)
	await _wait_frames(2)
	var stair_top_open := not player.test_move(player.global_transform, Vector3(0.0, 0.05, 2.2))
	print("DIAG_STAIR_TOP ppos=", player.global_position, " open=", stair_top_open)
	checks["tower_spiral_stair_open"] = stair_1f_open and stair_top_open

	# Verify camera far clip >= 2600m
	var pcam := player.get("camera") as Camera3D
	checks["camera_far_m"] = pcam.far if pcam != null else 0.0
	checks["camera_far_2600_ok"] = (pcam != null and pcam.far >= 2600.0)

	# 360° panoramic overview shots from +180m top deck + mid-level terrace
	await _cam_shot(w, null, t_base + Vector3(11.5, 42.4, 12.5), t_base + Vector3(0.0, 40.8, 0.0), "12_grand_tower_mid_terrace.png")
	await _cam_shot(w, null, Vector3(t_base.x, t_top + 3.2, t_base.z + 15.0), Vector3(0.0, 12.0, 220.0), "13_grand_tower_top_360_south.png")
	await _cam_shot(w, null, Vector3(t_base.x - 14.0, t_top + 3.2, t_base.z - 6.0), Vector3(-520.0, 35.0, 120.0), "14_grand_tower_top_360_west.png")

	# Ride express elevator back 180m -> 1F!
	var ride_down_started := bool(tower.call("ride_to_floor", 0, true)) if tower != null else false
	var arrived_1f := false
	if ride_down_started:
		for _t in range(180):
			await get_tree().create_timer(0.1).timeout
			if str(tower.get("elevator_state")) == "idle" and int(tower.get("elevator_floor_idx")) == 0:
				arrived_1f = absf(player.global_position.y - t_base.y) < 1.5
				break
	checks["tower_elevator_top_to_1f"] = arrived_1f

	# Atlas & 6-floor blueprint check
	var pbyid: Dictionary = atlas.get("places_by_id") if atlas != null else {}
	var bp: Dictionary = atlas.call("get_building_blueprint", "GRAND_TOWER") as Dictionary if atlas != null else {}
	checks["atlas_tower_registered"] = pbyid.has("GRAND_TOWER") and pbyid.has("BOAT_WEST_SOURCE") and pbyid.has("BOAT_EAST_SOURCE")
	checks["tower_blueprint_6floors"] = (bp.get("floors", []) as Array).size() == 6

	checks["all_pass"] = (
		bool(checks["castle_material_stair_clear"])
		and bool(checks["castle_material_2f_clear"])
		and bool(checks["river_depth_deepened"])
		and bool(checks["river_stairs_abundant"])
		and bool(checks["river_swim_no_forced_recover"])
		and bool(checks["cruise_high_sources_ready"])
		and bool(checks["cruise_west_boarded"])
		and bool(checks["cruise_sea_mode_ok"])
		and bool(checks["cruise_disembark_ok"])
		and bool(checks["tower_200m_ok"])
		and bool(checks["tower_elevator_1f_to_top"])
		and bool(checks["tower_elevator_top_to_1f"])
		and bool(checks["tower_top_guardrail_solid"])
		and bool(checks["tower_spiral_stair_open"])
		and bool(checks["camera_far_2600_ok"])
		and bool(checks["atlas_tower_registered"])
		and bool(checks["tower_blueprint_6floors"])
	)

	var f := FileAccess.open(SHOT_DIR + "/verify_v11_report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(checks, "\t"))
	f.close()
	print("VERIFY_V11_REPORT ", JSON.stringify(checks))
	get_tree().quit(0 if bool(checks["all_pass"]) else 2)


func _prepare(w: Node, pt: Vector3) -> void:
	if w != null and w.has_method("prepare_region"):
		w.call("prepare_region", pt, 120.0)
	if layer.stream != null and layer.stream.has_method("update_for_position"):
		layer.stream.call("update_for_position", pt)
	await _wait_frames(10)


func _cam_shot(w: Node, player: CharacterBody3D, cam_pos: Vector3, look_at_pt: Vector3, fname: String) -> void:
	if player != null and is_instance_valid(player):
		player.global_position = look_at_pt + Vector3(0.0, 1.0, 0.0)
		player.velocity = Vector3.ZERO
		if layer != null and layer.get("safety") != null:
			layer.safety.on_post_travel(player.global_position)
	await _prepare(w, look_at_pt)
	_cam.global_position = cam_pos
	_cam.look_at(look_at_pt, Vector3.UP)
	_cam.current = true
	await get_tree().create_timer(1.1).timeout
	await _wait_frames(6)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(SHOT_DIR + "/" + fname)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame
