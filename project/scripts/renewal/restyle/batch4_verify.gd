extends Node
## Batch 4 Full-Map Foliage, Player, Animals, Vehicles, Boats & Dynamic Facilities Verification Probe (--renewal-probe=batch4)
## Captures aligned Before (--restyle=0) & After views across all Batch 4 systems,
## runs FLOOR_RAY physics collider checks, audits shared material counts, and benchmarks 1920x1080 FPS.

const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const OUT_DIR := "D:/xiaojuWorld/renewal/work/art_restyle_20261113/batch4"

var layer: Node
var _main: Node
var _world: Node
var _cam: Camera3D
var _player: Node3D
var _stream: Node
var _tag := "after"
var _lines: Array[String] = []
var _player_parked := false


const FLOOR_CHECKS: Array = [
	{"name": "B01_door", "pos": Vector3(280.0, 3.6, 242.4)},
	{"name": "B03_door", "pos": Vector3(-100.0, 3.6, 203.9)},
	{"name": "B04_door", "pos": Vector3(-215.0, 17.6, -209.6)},
	{"name": "B05_door", "pos": Vector3(188.0, 20.6, -216.6)},
	{"name": "B06_door", "pos": Vector3(252.0, 15.6, -194.1)},
	{"name": "B08_door", "pos": Vector3(-240.0, 11.6, -64.1)},
	{"name": "H01_door", "pos": Vector3(-238.0, 4.4, 230.4)},
	{"name": "VILLA_0_door", "pos": Vector3(276.0, -0.8, 431.4)},
	{"name": "CASTLE_MAIN_door", "pos": Vector3(-112.5, 7.4, 22.4)},
	{"name": "LIGHTHOUSE_door", "pos": Vector3(360.0, 9.6, 386.9)},
	{"name": "SUMMIT_TEA_door", "pos": Vector3(-20.0, 71.1, -390.6)},
	{"name": "S2_SeaBridge", "pos": Vector3(-600.0, 5.0, 300.0)},
	{"name": "WHEEL_Deck", "pos": Vector3(-420.0, 7.0, 279.2)},
]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_main = layer.main
	_world = layer.world
	_player = layer.player as Node3D
	_stream = layer.stream
	_run_all()


func _log(msg: String) -> void:
	print(msg)
	_lines.append(msg)


func _set_env_preset(preset_id: int, rain_on: bool) -> void:
	var env_ctrl: Node = _main.get("environment_controls") as Node
	if _main.has_method("set_time"):
		var t_id: int = 0
		if preset_id == 1:
			t_id = 1
		elif preset_id == 2:
			t_id = 2
		_main.call("set_time", t_id)
	if env_ctrl != null and env_ctrl.has_method("set_weather"):
		env_ctrl.call("set_weather", 1 if rain_on else 0)
	if layer.restyle_atmosphere != null:
		layer.restyle_atmosphere.rain_override = 1 if rain_on else 0
		layer.restyle_atmosphere.apply_preset(preset_id, rain_on)


func _hide_player_and_park(eye: Vector3, look: Vector3) -> void:
	if _player == null:
		return
	_player.set_physics_process(false)
	_player.set_process(false)
	_player.visible = false
	if not _player_parked:
		_player_parked = true
		if layer != null and layer.get("safety") != null:
			var sf: Node = layer.get("safety") as Node
			sf.set("enabled", false)
			sf.set_process(false)
			sf.set_physics_process(false)
		for vi in _player.find_children("*", "VisualInstance3D", true, false):
			(vi as VisualInstance3D).visible = false
	var back := Vector3(eye.x - look.x, 0.0, eye.z - look.z)
	if back.length_squared() > 0.001:
		back = back.normalized()
	else:
		back = Vector3.BACK
	_player.global_position = Vector3(eye.x + back.x * 8.0, maxf(eye.y + 18.0, 28.0), eye.z + back.z * 8.0)


func _flush_river_nature_safe() -> void:
	if layer == null:
		return
	var riv: Node = layer.get("rivers") as Node
	if riv == null:
		return
	var np: Variant = riv.get("_nature_pending")
	var nat: Variant = riv.get("nature")
	if np is Dictionary:
		var dict := np as Dictionary
		for k in dict.keys():
			var row: Variant = dict[k]
			if row is Dictionary and (row as Dictionary).has("ref"):
				var ref: WeakRef = (row as Dictionary)["ref"] as WeakRef
				var cell: Node3D = ref.get_ref() as Node3D if ref != null else null
				if cell == null or not is_instance_valid(cell) or not cell.is_inside_tree():
					dict.erase(k)
				elif nat != null and nat.has_method("adapt"):
					dict.erase(k)
					nat.adapt(cell)
			else:
				dict.erase(k)


func _flush_all_restyles() -> void:
	var cl: Node = layer.get("coral_landscape") as Node
	if cl != null and cl.has_method("_sync_cells"):
		cl.call("_sync_cells")
	var b3: Node = layer.get("batch3_restyle") as Node
	if b3 != null and b3.has_method("flush_pending_cells"):
		b3.call("flush_pending_cells")
	var b4: Node = layer.get("batch4_restyle") as Node
	if b4 != null and b4.has_method("flush_pending_cells"):
		b4.call("flush_pending_cells")


func _settle_region(eye: Vector3, look: Vector3, rad: float = 160.0) -> void:
	_hide_player_and_park(eye, look)
	var mid := (eye + look) * 0.5
	for _i in range(36):
		_hide_player_and_park(eye, look)
		_flush_river_nature_safe()
		if _stream != null and _stream.has_method("prepare_region"):
			_stream.call("prepare_region", eye, rad)
			_stream.call("prepare_region", look, rad)
			_stream.call("prepare_region", mid, rad)
		await get_tree().process_frame
		if _i >= 12 and _stream != null and _stream.has_method("ready_near"):
			var r1: bool = bool(_stream.call("ready_near", eye, minf(rad, 140.0)))
			var r2: bool = bool(_stream.call("ready_near", look, minf(rad, 140.0)))
			if r1 and r2:
				break
	_flush_river_nature_safe()
	_flush_all_restyles()
	for _j in range(6):
		_hide_player_and_park(eye, look)
		_flush_river_nature_safe()
		_flush_all_restyles()
		await get_tree().process_frame


func _sanitize_lights_for_preset(preset_id: int) -> void:
	if _main == null:
		return
	var is_night := (preset_id == 2)
	for node in _main.find_children("*", "OmniLight3D", true, false):
		var lgt := node as OmniLight3D
		if lgt == null or not is_instance_valid(lgt):
			continue
		if not is_night:
			lgt.visible = false
		else:
			lgt.visible = (lgt.light_energy > 0.005)
			if lgt.omni_range <= 7.5:
				lgt.omni_range = minf(lgt.omni_range, 2.5)


func _capture_shot(sname: String, eye: Vector3, look: Vector3, preset: int = 0, rain_on: bool = false, keep_player_visible: bool = false) -> void:
	_set_env_preset(preset, rain_on)
	_cam.global_position = eye
	_cam.look_at(look, Vector3.UP)
	if not keep_player_visible:
		await _settle_region(eye, look)
	else:
		_flush_river_nature_safe()
		_flush_all_restyles()
	_set_env_preset(preset, rain_on)
	_flush_all_restyles()
	_sanitize_lights_for_preset(preset)
	if not keep_player_visible:
		_hide_player_and_park(eye, look)
	_cam.global_position = eye
	_cam.look_at(look, Vector3.UP)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var img: Image = get_viewport().get_texture().get_image()
	var out_path := "%s/%s_%s.png" % [OUT_DIR, _tag, sname]
	var err := img.save_png(out_path)
	_log("SHOT %s saved=%s err=%d size=%dx%d eye=%s look=%s" % [sname, out_path, err, img.get_width(), img.get_height(), str(eye), str(look)])


func _find_bamboo_view() -> Array[Vector3]:
	var probe_pt := Vector3(-82.0, 6.0, 38.0)
	await _settle_region(probe_pt + Vector3(6.5, 4.0, 7.5), probe_pt, 180.0)
	for cname in ["Cell_-1_0", "Cell_-1_-1", "Cell_-2_0", "Cell_-2_-1"]:
		var cell: Node = _main.find_child(cname, true, false)
		if cell == null:
			continue
		for ch in cell.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi := ch as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null or mmi.multimesh.instance_count <= 0:
				continue
			var mat: Material = mmi.material_override
			if mat == null and mmi.multimesh.mesh != null and mmi.multimesh.mesh.get_surface_count() > 0:
				mat = mmi.multimesh.mesh.surface_get_material(0)
			var is_bamb := false
			if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
				var sp := (mat as ShaderMaterial).shader.resource_path
				if sp.ends_with("voxel_surface.gdshader"):
					var sk_v: Variant = (mat as ShaderMaterial).get_shader_parameter("surface_kind")
					if typeof(sk_v) == TYPE_INT and int(sk_v) == 9:
						is_bamb = true
				elif sp.ends_with("mc_foliage_block.gdshader"):
					var tx_v: Variant = (mat as ShaderMaterial).get_shader_parameter("albedo_tex")
					if tx_v == null:
						tx_v = (mat as ShaderMaterial).get_shader_parameter("foliage_tex")
					if tx_v is Texture2D and (tx_v as Texture2D).resource_path.ends_with("bamboo_stalk.png"):
						is_bamb = true
			if is_bamb:
				var wp: Vector3 = mmi.global_transform * mmi.multimesh.get_instance_transform(0).origin
				return [wp + Vector3(6.5, 2.8, 7.5), wp + Vector3(0.0, 2.0, 0.0)]
	return [Vector3(-71.1, 9.9, 47.8), Vector3(-77.6, 8.8, 40.3)]


func _find_windmill_view() -> Array[Vector3]:
	var probe_pt := Vector3(28.0, 15.1, 281.6)
	await _settle_region(probe_pt + Vector3(9.5, 2.2, 12.5), probe_pt, 180.0)
	var wm: Node3D = _main.find_child("ScenicWindmill130", true, false) as Node3D
	if wm != null:
		wm.set_process(false)
		wm.set_physics_process(false)
		var wp: Vector3 = wm.global_position
		return [wp + Vector3(9.5, 2.2, 12.5), wp + Vector3(0.0, -0.5, 0.0)]
	return [Vector3(37.5, 17.3, 294.1), Vector3(28.0, 14.6, 281.6)]


func _find_node_by_script_suffix(suffix: String) -> Node:
	if _main == null:
		return null
	for n in _main.find_children("*", "Node", true, false):
		var scr: Script = n.get_script() as Script
		if scr != null and scr.resource_path.ends_with(suffix):
			return n
	return null


func _run_all() -> void:
	if _player != null:
		_player.set_physics_process(false)
		_player.set_process(false)
		_player.visible = false
		for vi in _player.find_children("*", "VisualInstance3D", true, false):
			(vi as VisualInstance3D).visible = false
	# Hide HUD for clean visual verification shots
	for ch in _main.get_children():
		if ch is CanvasLayer:
			(ch as CanvasLayer).visible = false
	for ch in layer.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false
	var tp: Node = _main.find_child("TravelPlay", true, false)
	if tp != null:
		for ch in tp.get_children():
			if ch is CanvasLayer:
				(ch as CanvasLayer).visible = false

	# Freeze Ferris wheel rotor angle so Before & After shots align identically
	var wheel: Node = layer.get("wheel") as Node
	if wheel != null:
		wheel.set_process(false)
		wheel.set_physics_process(false)
		wheel.set("angle", 0.0)
		if wheel.has_method("_update_wheel"):
			wheel.call("_update_wheel", 0.0)

	# Create dedicated verification camera
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.near = 0.10
	_cam.far = 4000.0
	add_child(_cam)
	_cam.make_current()

	await get_tree().process_frame
	await get_tree().process_frame

	_log("=== BATCH 4 VERIFY START tag=%s ===" % _tag)

	# 1. B4_01: Mainland forest / town mixed trees & flowerbeds
	await _capture_shot("B4_01_mainland_trees_town", Vector3(256.0, 15.0, 266.0), Vector3(280.0, 4.0, 234.0), 0, false)

	# 2. B4_02: Cell_-1_5 Bamboo grove (sk=9 bamboo_stalk) & blossoms
	var bamb_v := await _find_bamboo_view()
	await _capture_shot("B4_02_bamboo_cherry_grove", bamb_v[0], bamb_v[1], 0, false)

	# 3. B4_03: SkyExpansion BlossomCrown (#d59fab -> cherry_leaves) & FallingBlossomPetals
	await _capture_shot("B4_03_sky_blossom_petals", Vector3(-666.0, 93.2, 74.0), Vector3(-684.0, 93.0, 58.0), 0, false)

	# 4. B4_04: SkyExpansion PineCrown (#3f6e56 -> spruce_leaves)
	await _capture_shot("B4_04_sky_pine_crowns", Vector3(-866.0, 109.2, 539.0), Vector3(-886.0, 109.0, 522.0), 0, false)

	# 5. B4_05: S2 IslandRebuildPreview foliage (S2_moss, S2_pine, S2_soil, S2_flower)
	var s2_prev: Node = _main.find_child("IslandRebuildPreview", true, false)
	if s2_prev != null:
		for ch in s2_prev.find_children("*", "MeshInstance3D", true, false):
			var mi := ch as MeshInstance3D
			if mi != null and (String(mi.name) == "S2_moss" or String(mi.name) == "S2_soil" or String(mi.name) == "S2_flower"):
				mi.visible = true
	await _capture_shot("B4_05_s2_island_foliage", Vector3(-750.0, 52.0, 314.0), Vector3(-772.0, 48.5, 300.0), 0, false)

	# 6. B4_06: ShanhaiStarWheel (ferris_wheel.gd wheel, cabins, fixed CanopyMesh, PlazaPlantingMesh)
	await _capture_shot("B4_06_ferris_wheel_plaza", Vector3(-378.0, 18.0, 312.0), Vector3(-420.0, 22.0, 275.0), 0, false)

	# 7. B4_07: ScenicWindmill130 tower & 4 spinning blades (white_wool + oak_planks)
	var wm_v := await _find_windmill_view()
	await _capture_shot("B4_07_windmill_blades", wm_v[0], wm_v[1], 0, false)

	# 8. B4_08: PairedForestGondola110 cabin & translucent glass windows
	var gond_state: Array = []
	var gond_node: Node = _main.find_child("PairedForestGondola110", true, false)
	var gond_v: Array[Vector3] = [Vector3(-271.5, 19.2, -135.2), Vector3(-277.8, 17.6, -129.0)]
	if gond_node != null:
		gond_node.set_process(false)
		gond_node.set_physics_process(false)
		var cabs: Array[Node3D] = []
		for ch in gond_node.get_children():
			if ch is Node3D and (String(ch.name).contains("缆车") or ch.find_child("EnclosedCabinBody", true, false) != null):
				cabs.append(ch as Node3D)
		if cabs.size() >= 1:
			var cab0: Node3D = cabs[0]
			gond_state.append({"node": cab0, "xf": cab0.global_transform, "vis": cab0.visible})
			cab0.visible = true
			# Slide cabin 16m out along the cable line toward cab1 so the station canopy never blocks the shot
			var cable_dir := Vector3(0.707, 0.16, -0.707).normalized()
			if cabs.size() >= 2:
				var diff: Vector3 = cabs[1].global_position - cab0.global_position
				if diff.length() > 1.0:
					cable_dir = diff.normalized()
			cab0.global_position = cab0.global_position + cable_dir * 16.0
			var cp: Vector3 = cab0.global_position
			var side: Vector3 = Vector3(-cable_dir.z, 0.0, cable_dir.x).normalized()
			gond_v = [cp + side * 6.0 + Vector3(0.0, 1.4, 0.0) - cable_dir * 2.2, cp + Vector3(0.0, 1.1, 0.0)]
	await _settle_region(gond_v[0], gond_v[1], 160.0)
	_hide_player_and_park(gond_v[0], gond_v[1])
	await _capture_shot("B4_08_forest_gondola_cabin", gond_v[0], gond_v[1], 0, false, true)
	for gs in gond_state:
		var gn: Node3D = gs["node"] as Node3D
		if is_instance_valid(gn):
			gn.global_transform = gs["xf"]
			gn.visible = bool(gs["vis"])

	# 9. B4_09: Player Figure (PLAYER_FIGURE 18 BoxMesh parts close-up)
	var p_spot := Vector3(282.0, 3.65, 250.0)
	var p_eye := Vector3(282.55, 4.75, 252.15)
	var p_look := Vector3(282.0, 4.35, 250.0)
	await _settle_region(p_eye, p_look, 120.0)
	if _player != null:
		_player.global_position = p_spot
		_player.rotation = Vector3.ZERO
		_player.visible = true
		var fig: Node3D = _player.get("figure") as Node3D
		if fig != null:
			fig.visible = true
			fig.rotation = Vector3(0.0, deg_to_rad(156.0), 0.0)
			var kids: Array = fig.get_children()
			for idx in range(kids.size()):
				if kids[idx] is VisualInstance3D:
					# Keep standing legs visible; sitting shins (7,8) stay hidden when standing
					(kids[idx] as VisualInstance3D).visible = (idx != 7 and idx != 8)
					for sub in kids[idx].get_children():
						if sub is VisualInstance3D:
							(sub as VisualInstance3D).visible = true
	await _capture_shot("B4_09_player_figure_closeup", p_eye, p_look, 0, false, true)
	_hide_player_and_park(p_eye, p_look)

	# 10. B4_10: Animals (Cows, Spotted Cows, Sheep, Rabbits close-up)
	var an_eye := Vector3(280.0, 4.95, 255.6)
	var an_look := Vector3(280.0, 4.05, 250.5)
	await _settle_region(an_eye, an_look, 120.0)
	_hide_player_and_park(an_eye, an_look)
	var staged_animals: Array[Dictionary] = []
	var animals_node: Node = _find_node_by_script_suffix("bay_animals.gd")
	if animals_node != null:
		animals_node.set_process(false)
		animals_node.set_physics_process(false)
		if animals_node.get_parent() != null:
			animals_node.get_parent().set_process(false)
			animals_node.get_parent().set_physics_process(false)
		var an_kids: Array[Node3D] = []
		for ch in animals_node.get_children():
			if ch is Node3D and not (ch is MultiMeshInstance3D) and ch.get_child_count() >= 8:
				an_kids.append(ch as Node3D)
		var sz_an: int = an_kids.size()
		var pick_indices := [0, mini(1, sz_an - 1), maxi(0, sz_an - 3), maxi(0, sz_an - 1)]
		var offsets := [Vector3(-2.1, 0.0, 0.0), Vector3(-0.65, 0.0, 0.25), Vector3(0.85, 0.0, -0.1), Vector3(2.0, 0.0, 0.3)]
		for k in range(pick_indices.size()):
			var idx: int = pick_indices[k]
			if idx >= 0 and idx < an_kids.size():
				var an: Node3D = an_kids[idx]
				staged_animals.append({"node": an, "xf": an.global_transform, "vis": an.visible})
				an.visible = true
				an.global_position = Vector3(280.0, 3.65, 250.5) + offsets[k]
				an.rotation = Vector3(0.0, deg_to_rad(152.0 + float(k) * 18.0), 0.0)
	await _capture_shot("B4_10_animals_closeup", an_eye, an_look, 0, false, true)
	for item in staged_animals:
		var an_n: Node3D = item["node"] as Node3D
		if is_instance_valid(an_n):
			an_n.global_transform = item["xf"]
			an_n.visible = bool(item["vis"])

	# 11. B4_11: BayVehicles (Bicycles & Cargo Tricycles close-up)
	var veh_eye := Vector3(280.0, 5.05, 255.8)
	var veh_look := Vector3(280.0, 4.0, 251.0)
	await _settle_region(veh_eye, veh_look, 120.0)
	_hide_player_and_park(veh_eye, veh_look)
	var staged_vehicles: Array[Dictionary] = []
	var veh_node: Node = _find_node_by_script_suffix("bay_vehicles.gd")
	if veh_node != null:
		veh_node.set_process(false)
		veh_node.set_physics_process(false)
		if veh_node.get_parent() != null:
			veh_node.get_parent().set_process(false)
			veh_node.get_parent().set_physics_process(false)
		var v_kids: Array[Node3D] = []
		for ch in veh_node.get_children():
			if ch is Node3D:
				v_kids.append(ch as Node3D)
		var v_picks := [0, mini(2, v_kids.size() - 1), mini(8, v_kids.size() - 1)]
		var v_offs := [Vector3(-2.1, 0.0, 0.0), Vector3(0.15, 0.0, 0.25), Vector3(2.25, 0.0, -0.1)]
		for k in range(v_picks.size()):
			var idx: int = v_picks[k]
			if idx >= 0 and idx < v_kids.size():
				var vn: Node3D = v_kids[idx]
				staged_vehicles.append({"node": vn, "xf": vn.global_transform, "vis": vn.visible})
				vn.visible = true
				vn.global_position = Vector3(280.0, 3.65, 251.0) + v_offs[k]
				vn.rotation = Vector3(0.0, deg_to_rad(32.0 - float(k) * 20.0), 0.0)
	await _capture_shot("B4_11_vehicles_closeup", veh_eye, veh_look, 0, false, true)
	for item in staged_vehicles:
		var vn_n: Node3D = item["node"] as Node3D
		if is_instance_valid(vn_n):
			vn_n.global_transform = item["xf"]
			vn_n.visible = bool(item["vis"])

	# 12. B4_12: Boats (ShallowBoatAdapter moored rowboat & sailboat at south bay pier)
	var boat_eye := Vector3(286.2, 0.6, 343.6)
	var boat_look := Vector3(281.0, -1.8, 349.0)
	await _settle_region(boat_eye, boat_look, 120.0)
	_hide_player_and_park(boat_eye, boat_look)
	var boat_vis_saved: Array[Dictionary] = []
	var boat_adapter: Node = _find_node_by_script_suffix("shallow_boat_adapter.gd")
	if boat_adapter != null:
		boat_adapter.set_process(false)
		boat_adapter.set_physics_process(false)
		for ch in boat_adapter.get_children():
			if ch is Node3D:
				var bn := ch as Node3D
				if bn.global_position.distance_to(Vector3(281.0, -2.35, 349.0)) < 14.0:
					boat_vis_saved.append({"node": bn, "vis": bn.visible})
					bn.visible = true
	await _capture_shot("B4_12_boats_closeup", boat_eye, boat_look, 0, false, boat_vis_saved.size() > 0)
	for item in boat_vis_saved:
		var bn_n: Node3D = item["node"] as Node3D
		if is_instance_valid(bn_n):
			bn_n.visible = bool(item["vis"])

	# 13. B4_13: Night Ferris Wheel & Plaza Foliage (warm froglight cabin lamps & night foliage)
	await _capture_shot("B4_13_wheel_night_foliage", Vector3(-378.0, 18.0, 312.0), Vector3(-420.0, 22.0, 275.0), 2, false)

	# 2. FLOOR_RAY Physics Collider Verification (lightweight 60m point_ready check)
	_set_env_preset(0, false)
	var space: PhysicsDirectSpaceState3D = _cam.get_world_3d().direct_space_state
	for fc in FLOOR_CHECKS:
		var fname: String = String(fc["name"])
		var p: Vector3 = fc["pos"]
		if _stream != null and _stream.has_method("prepare_region"):
			_stream.call("prepare_region", p, 60.0)
		if _stream != null and _stream.has_method("point_ready"):
			var rw := 0
			while rw < 60 and not bool(_stream.call("point_ready", p)):
				_flush_river_nature_safe()
				await get_tree().process_frame
				rw += 1
		await get_tree().physics_frame
		await get_tree().physics_frame
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 15.0, 0.0), p + Vector3(0.0, -15.0, 0.0))
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			_log("FLOOR_RAY %s hit=false y=nan" % fname)
		else:
			var hy: float = (hit["position"] as Vector3).y
			_log("FLOOR_RAY %s hit=true y=%.3f" % [fname, hy])

	# 3. Material Registry & Batch 4 Stats Audit
	var b4_node: Node = layer.get("batch4_restyle") as Node
	var b4_mat_count: int = 0
	var b4_stats_str := "{}"
	if b4_node != null:
		var bm: Variant = b4_node.get("_mats")
		if typeof(bm) == TYPE_DICTIONARY:
			b4_mat_count = (bm as Dictionary).size()
		var bs: Variant = b4_node.get("_stats")
		if typeof(bs) == TYPE_DICTIONARY:
			b4_stats_str = JSON.stringify(bs)
	_log("BATCH4_MAT_AUDIT total_registered=%d b4_palette=%d stats=%s" % [MCTex._mat_registry.size(), b4_mat_count, b4_stats_str])

	# 4. 1920x1080 Performance Benchmark (Mainland Station/Town & S2 Island)
	var perf_views: Array = [
		{"zone": "mainland_town", "eye": Vector3(256.0, 15.0, 266.0), "look": Vector3(280.0, 4.0, 234.0)},
		{"zone": "s2_island", "eye": Vector3(-745.0, 44.0, 300.0), "look": Vector3(-790.0, 54.0, 300.0)},
	]
	var perf_tag := "PERF_BEFORE" if _tag == "before" else "PERF_AFTER"
	for pv in perf_views:
		var zname: String = String(pv["zone"])
		var pf_eye: Vector3 = pv["eye"]
		var pf_look: Vector3 = pv["look"]
		await _settle_region(pf_eye, pf_look, 140.0)
		_cam.global_position = pf_eye
		_cam.look_at(pf_look, Vector3.UP)
		for _w in range(25):
			await get_tree().process_frame
		var t0: int = Time.get_ticks_usec()
		var n_frames: int = 45
		for _f in range(n_frames):
			await get_tree().process_frame
		var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		var avg_ms: float = dt_ms / float(n_frames)
		var est_fps: float = 1000.0 / maxf(avg_ms, 0.001)
		var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var objs: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		_log("%s zone=%s res=1920x1080 avg_ms=%.2f est_fps=%.1f draw_calls=%d primitives=%d objects=%d" % [
			perf_tag, zname, avg_ms, est_fps, dc, prims, objs
		])

	_log("=== BATCH 4 VERIFY COMPLETE tag=%s ===" % _tag)
	var report_path := "%s/verify_%s.txt" % [OUT_DIR, _tag]
	var fa := FileAccess.open(report_path, FileAccess.WRITE)
	if fa != null:
		fa.store_string("\n".join(_lines) + "\n")
		fa.close()
	print("BATCH4_REPORT_WRITTEN ", report_path)
	get_tree().quit()
