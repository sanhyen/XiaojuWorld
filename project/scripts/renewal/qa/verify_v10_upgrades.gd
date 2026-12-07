extends Node
## Comprehensive verification + visual screenshot capture for v10 upgrades:
## 1) FloorBlueprintModal replaces old show_map / FloorPlan120 jump + 83 creative_places coverage
## 2) Showcase 10 buildings exterior + distinct interiors + zero eave/wall clipping colliders
## 3) Theme_15 remaining buildings have real outer wall colliders
## 4) Zero thin-sheet roads / valley_arch solid soffit + piers + guardrails + 10 new river bridges + mountain stairs
## 5) Widened abundant East & West main rivers (depth 1.42m, gentle banks)
## 6) AZURE_WATER / cliff defect retaining masonry & balustrades

const SHOT_DIR := "D:/xiaojuWorld/renewal/evidence/shots/v10_upgrades_20261125"

var layer: Node
var checks: Dictionary = {}
var _cam: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	var main: Node = layer.main
	main.call("start_game", false)
	await get_tree().create_timer(2.4).timeout

	var atlas: RefCounted = layer.get("atlas_data")
	var wmap: CanvasLayer = layer.get("world_map_ui")
	var player := layer.get("player") as CharacterBody3D
	var w: Node = layer.world

	# ---------------------------------------------------------
	# Check 1: Blueprint Modal coverage + replaces old FloorPlan120 jump
	# ---------------------------------------------------------
	var spec: Dictionary = w.get("spec") as Dictionary
	var cp: Array = spec.get("bay_layout", {}).get("creative_places", [])
	var bp_ok := 0
	for item in cp:
		if item is Dictionary:
			var pid := str((item as Dictionary).get("id", ""))
			var bp: Variant = atlas.call("get_building_blueprint", pid)
			if bp is Dictionary and not (bp as Dictionary).is_empty() and ((bp as Dictionary).get("floors", []) as Array).size() >= 1:
				bp_ok += 1
	checks["blueprint_places_total"] = cp.size()
	checks["blueprint_places_ok"] = bp_ok
	checks["blueprint_all_covered"] = (cp.size() >= 80 and bp_ok == cp.size())

	wmap.call("open_map", "CASTLE_MAIN")
	await _wait_frames(10)
	var places_by_id: Dictionary = atlas.get("places_by_id")
	if places_by_id.has("CASTLE_MAIN"):
		wmap.call("_open_floor_blueprint", places_by_id["CASTLE_MAIN"])
		await _wait_frames(8)
	var bp_modal: Control = wmap.get("_blueprint_modal") as Control
	var stock_modal: Control = main.get("modal") as Control
	checks["blueprint_modal_opens"] = (bp_modal != null and bp_modal.visible)
	checks["stock_map_never_opened"] = (stock_modal == null or not stock_modal.is_visible_in_tree())
	if bp_modal != null and bp_modal.visible:
		bp_modal.set("_active_floor_idx", 1)
		bp_modal.call("_refresh")
		await _wait_frames(8)
		await _save_shot("01_blueprint_castle_main_2f.png")
		bp_modal.call("close_modal")
		await _wait_frames(4)
	wmap.call("close_map")
	await _wait_frames(6)

	# ---------------------------------------------------------
	# Check 2: Bridges, Piers, Links & Showcase Buildings stats
	# ---------------------------------------------------------
	var bnp: Node = layer.get("bridges_and_paths")
	var scb: Node = layer.get("showcase_buildings")
	var tdf: Node = layer.get("terrain_fixer")
	checks["bridges_built"] = int(bnp.get("_new_bridges_built")) if bnp != null else 0
	checks["piers_built"] = int(bnp.get("_piers_built")) if bnp != null else 0
	checks["links_built"] = int(bnp.get("_mountain_links_built")) if bnp != null else 0
	checks["showcase_built"] = (scb.get("built_ids") as Array).size() if scb != null else 0
	checks["terrain_walls_built"] = int(tdf.get("_walls_added")) if tdf != null else 0
	checks["showcase_10_ready"] = int(checks["showcase_built"]) == 10
	checks["bridges_10_ready"] = int(checks["bridges_built"]) >= 10
	checks["terrain_repairs_ready"] = int(checks["terrain_walls_built"]) >= 40

	# ---------------------------------------------------------
	# Check 3: Wall Colliders Block Clipping (Showcase + Remaining Theme_)
	# ---------------------------------------------------------
	var col_blocked := 0
	var door_pass := 0
	# Showcase CASTLE_MATERIAL back wall vs front door (prepare region so Cell_-2_0 streams + strips!)
	if w.has_method("prepare_region"):
		w.call("prepare_region", Vector3(-142.0, 6.0, 57.0), 110.0)
	if layer.stream != null and layer.stream.has_method("update_for_position"):
		layer.stream.call("update_for_position", Vector3(-142.0, 6.0, 57.0))
	await _wait_frames(14)
	player.global_position = Vector3(-142.0, 4.35, 55.0)
	await _wait_frames(6)
	if player.test_move(player.global_transform, Vector3(0.0, 0.0, -5.0)):
		col_blocked += 1
	player.global_position = Vector3(-142.0, 4.35, 65.5)
	await _wait_frames(4)
	if not player.test_move(player.global_transform, Vector3(0.0, 0.0, -4.5)):
		door_pass += 1
	# Showcase CASTLE_MATERIAL 2F walkway clear (no clipping eave!)
	player.global_position = Vector3(-142.0, 8.75, 62.6)
	await _wait_frames(4)
	var walk_2f_clear := not player.test_move(player.global_transform, Vector3(3.2, 0.0, 0.0))
	checks["castle_material_2f_clear"] = walk_2f_clear

	# Showcase B03 side wall vs front door
	if w.has_method("prepare_region"):
		w.call("prepare_region", Vector3(-100.0, 4.0, 197.0), 110.0)
	if layer.stream != null and layer.stream.has_method("update_for_position"):
		layer.stream.call("update_for_position", Vector3(-100.0, 4.0, 197.0))
	await _wait_frames(10)
	player.global_position = Vector3(-100.0, 3.75, 197.0)
	await _wait_frames(4)
	if player.test_move(player.global_transform, Vector3(-12.0, 0.0, 0.0)):
		col_blocked += 1
	# Remaining Theme_ building B02 side wall
	player.global_position = Vector3(-110.0, 4.75, 248.0)
	await _wait_frames(4)
	if player.test_move(player.global_transform, Vector3(-13.0, 0.0, 0.0)):
		col_blocked += 1

	checks["wall_collisions_active"] = (col_blocked >= 3)
	checks["doorway_entry_clear"] = (door_pass >= 1)

	# ---------------------------------------------------------
	# Check 4: Capture visual verification screenshots across ALL hotspot areas
	# ---------------------------------------------------------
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
	main.add_child(_cam)
	_cam.current = true

	await _cam_shot(w, player, Vector3(-148.0, 12.2, 72.0), Vector3(-142.0, 8.8, 57.0), "02_castle_material_2f_fixed.png")
	await _cam_shot(w, player, Vector3(-100.0, 4.4, 200.5), Vector3(-102.0, 4.6, 193.5), "03_b03_records_inside.png")
	await _cam_shot(w, player, Vector3(276.0, 18.5, 36.0), Vector3(276.0, 16.5, 20.0), "04_z09_b4_arcade_loom.png")
	await _cam_shot(w, player, Vector3(252.0, 18.2, -201.5), Vector3(252.0, 18.8, -216.0), "05_b06_cinema_inside.png")
	await _cam_shot(w, player, Vector3(-232.0, 10.6, 236.0), Vector3(-238.0, 7.6, 224.0), "06_h01_bakery_terrace.png")
	await _cam_shot(w, player, Vector3(-191.0, 7.2, -181.0), Vector3(-184.0, 4.6, -194.0), "07_valley_arch_fixed.png")
	await _cam_shot(w, player, Vector3(258.0, 12.5, 222.0), Vector3(272.0, 3.0, 196.0), "08_east_harbor_river_bridge.png")
	await _cam_shot(w, player, Vector3(-462.0, 13.0, 134.0), Vector3(-486.0, 3.0, 112.0), "09_west_widened_river_bridge.png")
	await _cam_shot(w, player, Vector3(239.0, 13.5, 139.0), Vector3(223.0, 7.8, 124.0), "10_azure_water_cliff_fixed.png")
	await _cam_shot(w, player, Vector3(-112.5, 9.5, 72.0), Vector3(-112.5, 16.0, 16.0), "11_castle_main_and_stair.png")

	checks["all_pass"] = (
		bool(checks["blueprint_all_covered"])
		and bool(checks["blueprint_modal_opens"])
		and bool(checks["stock_map_never_opened"])
		and bool(checks["showcase_10_ready"])
		and bool(checks["bridges_10_ready"])
		and bool(checks["terrain_repairs_ready"])
		and bool(checks["castle_material_2f_clear"])
		and bool(checks["wall_collisions_active"])
		and bool(checks["doorway_entry_clear"])
	)

	var out_json := SHOT_DIR + "/verify_v10_report.json"
	var f := FileAccess.open(out_json, FileAccess.WRITE)
	f.store_string(JSON.stringify(checks, "\t"))
	f.close()
	print("VERIFY_V10_REPORT ", JSON.stringify(checks))
	get_tree().quit(0 if bool(checks["all_pass"]) else 2)


func _cam_shot(w: Node, player: CharacterBody3D, cam_pos: Vector3, look_at_pt: Vector3, fname: String) -> void:
	if is_instance_valid(player):
		player.global_position = look_at_pt + Vector3(0.0, 1.0, 0.0)
	if w != null and w.has_method("prepare_region"):
		w.call("prepare_region", look_at_pt, 120.0)
	if layer.stream != null and layer.stream.has_method("update_for_position"):
		layer.stream.call("update_for_position", look_at_pt)
	_cam.global_position = cam_pos
	_cam.look_at(look_at_pt, Vector3.UP)
	await get_tree().create_timer(1.35).timeout
	await _wait_frames(8)
	await _save_shot(fname)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _save_shot(fname: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(SHOT_DIR + "/" + fname)
