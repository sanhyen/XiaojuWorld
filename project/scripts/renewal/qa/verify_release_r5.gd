extends RefCounted
## Opaque-Box E2E Tests for R5 (PBR Roads & 12 Demolished Buildings + Basemaps) & Safety Invariants
## R5: Tier 1 (6 checks) + Tier 2 (6 checks)
## Safety: Tier 1 (5 checks, SAF-T1-04 finalized in runner) + Tier 2 (5 checks)

const DEMOLISHED_LOTS := [
	{"id": "H14", "pos": Vector3(-95.0, 4.6, 247.0)},
	{"id": "BAKERY", "pos": Vector3(-110.0, 4.6, 229.0)},
	{"id": "LISTENING_WEST", "pos": Vector3(-116.5, 3.8, 209.2)},
	{"id": "LISTENING_EAST", "pos": Vector3(-80.0, 4.1, 184.0)},
	{"id": "THEME_EVERYDAY", "pos": Vector3(-100.0, 3.6, 171.0)},
	{"id": "CRAFT", "pos": Vector3(-75.0, 5.6, 166.0)},
	{"id": "H13", "pos": Vector3(-140.0, 4.3, 185.0)},
	{"id": "THEME_WAITING", "pos": Vector3(-166.0, 4.4, 253.0)},
	{"id": "THEME_FROST", "pos": Vector3(-316.0, 8.6, 6.0)},
	{"id": "THEME_BLOSSOM", "pos": Vector3(253.0, 25.6, -231.0)},
	{"id": "H10", "pos": Vector3(43.0, 4.1, 84.0)},
	{"id": "AZURE_VIEW", "pos": Vector3(193.0, 29.2, -35.0)},
]

const TIGHT_NEIGHBORS := [
	{"id": "B02", "pos": Vector3(-110.0, 4.6, 248.0), "probe_y": 24.0, "min_roof_y": 11.5},
	{"id": "B13", "pos": Vector3(57.0, 4.1, 96.0), "probe_y": 24.0, "min_roof_y": 8.0},
	{"id": "B11", "pos": Vector3(-60.0, 5.6, 153.0), "probe_y": 24.0, "min_roof_y": 9.5},
	{"id": "B03", "pos": Vector3(-100.0, 3.6, 197.0), "probe_y": 24.0, "min_roof_y": 11.0},
	{"id": "H12", "pos": Vector3(-139.0, 4.4, 208.0), "probe_y": 24.0, "min_roof_y": 9.0},
]

const ROAD_SAMPLES := [
	{"kind": 0, "id": "coast_west", "pos": Vector3(-80.0, 4.0, 272.0)},
	{"kind": 0, "id": "coast_east", "pos": Vector3(310.0, 5.4, 265.0)},
	{"kind": 1, "id": "plaza_arrival", "pos": Vector3(0.0, 6.5, 81.0)},
	{"kind": 1, "id": "music", "pos": Vector3(-200.0, 10.0, 60.0)},
	{"kind": 2, "id": "landscape150_azure_cliff_003", "pos": Vector3(380.0, 3.66, 120.0)},
	{"kind": 2, "id": "landscape150_west_connect_000", "pos": Vector3(-441.3, 41.0, -298.9)},
]


func get_manifest() -> Array[Dictionary]:
	return [
		# R5 Tier 1 (6 checks)
		{"id": "R5-T1-01", "req": "R5", "tier": 1, "desc": "3 road classes RoadRebuild0/1/2 PBR shader audit (no specular_disabled, normal/rough/AO)"},
		{"id": "R5-T1-02", "req": "R5", "tier": 1, "desc": "3 road classes sample surface raycast flushness (no floating gaps)"},
		{"id": "R5-T1-03", "req": "R5", "tier": 1, "desc": "12 demolished buildings vertical clear & horizontal air-wall clear"},
		{"id": "R5-T1-04", "req": "R5", "tier": 1, "desc": "Pocket-park landscaping presence on demolished lots"},
		{"id": "R5-T1-05", "req": "R5", "tier": 1, "desc": "atlas_data.places_by_id & get_building_blueprint exclusion for 12 IDs"},
		{"id": "R5-T1-06", "req": "R5", "tier": 1, "desc": "2048x2048 day/night basemap PNGs & map_basemap_meta.json validation"},
		# R5 Tier 2 (6 checks)
		{"id": "R5-T2-01", "req": "R5", "tier": 2, "desc": "5 tight neighbors B02/B13/B11/B03/H12 intact solid roof/wall colliders"},
		{"id": "R5-T2-02", "req": "R5", "tier": 2, "desc": "12 lots 4-quadrant +-2.5m zero-remnant collider sweep"},
		{"id": "R5-T2-03", "req": "R5", "tier": 2, "desc": "12 lots Label3D zero-remnant sweep"},
		{"id": "R5-T2-04", "req": "R5", "tier": 2, "desc": "Rain preset PBR wetness response on RoadRebuild0/1/2"},
		{"id": "R5-T2-05", "req": "R5", "tier": 2, "desc": "Godot 4 fragment shader no-return compliance check"},
		{"id": "R5-T2-06", "req": "R5", "tier": 2, "desc": "rebuilt_road_corridors / river_bridge_links / sea_bridge_links metadata contract"},
		# Safety Tier 1 (5 checks)
		{"id": "SAF-T1-01", "req": "Safety", "tier": 1, "desc": "162 .gdc + 162 .gd.remap baseline count"},
		{"id": "SAF-T1-02", "req": "Safety", "tier": 1, "desc": "190 dist userdata files count"},
		{"id": "SAF-T1-03", "req": "Safety", "tier": 1, "desc": "3 dist UserMedia files count"},
		{"id": "SAF-T1-04", "req": "Safety", "tier": 1, "desc": "user://logs/godot.log zero runtime errors"},
		{"id": "SAF-T1-05", "req": "Safety", "tier": 1, "desc": "Core RenewalLayer & stock world/player/stream integrity"},
		# Safety Tier 2 (5 checks)
		{"id": "SAF-T2-01", "req": "Safety", "tier": 2, "desc": "162 .gdc + .gd.remap SHA-256 post-run immutability"},
		{"id": "SAF-T2-02", "req": "Safety", "tier": 2, "desc": "190 dist userdata SHA-256 post-run immutability"},
		{"id": "SAF-T2-03", "req": "Safety", "tier": 2, "desc": "3 dist UserMedia SHA-256 post-run immutability"},
		{"id": "SAF-T2-04", "req": "Safety", "tier": 2, "desc": "Probe profile isolation (user:// isolated from dist userdata)"},
		{"id": "SAF-T2-05", "req": "Safety", "tier": 2, "desc": "Dist XiaojuWorld.pck & LATEST_BUILD.txt presence check"},
	]


func run(runner: SceneTree) -> void:
	if runner.req_enabled("R5"):
		if runner.tier_enabled(1):
			await _run_r5_tier1(runner)
		if runner.tier_enabled(2):
			await _run_r5_tier2(runner)
	if runner.req_enabled("Safety"):
		if runner.tier_enabled(1):
			_run_safety_tier1(runner)
		if runner.tier_enabled(2):
			_run_safety_tier2(runner)


func _find_road_container(world: Node, roads: Node, idx: int) -> Node:
	var c: Node = world.get_node_or_null("RoadRebuild%d" % idx) if world != null else null
	if c == null and roads != null:
		c = roads.get_node_or_null("RoadRebuild%d" % idx)
	return c


func _inspect_road_shader(mat: Material) -> Dictionary:
	if not (mat is ShaderMaterial):
		return {"ok": false, "reason": "not_shader_material"}
	var sm := mat as ShaderMaterial
	if sm.shader == null:
		return {"ok": false, "reason": "null_shader"}
	var code := sm.shader.code
	var has_spec_dis := "specular_disabled" in code
	var has_unshaded := "unshaded" in code
	var has_normal := ("NORMAL_MAP" in code) or ("NORMAL =" in code) or ("NORMAL=" in code)
	var has_rough := "ROUGHNESS" in code
	var has_spec := "SPECULAR" in code
	var has_rain := ("rain_factor" in code) or ("wet_strength" in code)
	var ok := (not has_spec_dis) and (not has_unshaded) and has_normal and has_rough and has_spec and has_rain
	return {
		"ok": ok,
		"path": sm.shader.resource_path,
		"specular_disabled": has_spec_dis,
		"has_normal": has_normal,
		"has_rough": has_rough,
		"has_spec": has_spec,
		"has_rain": has_rain,
	}


func _load_png_size(res_path: String) -> Vector2i:
	if not FileAccess.file_exists(res_path):
		return Vector2i.ZERO
	var bytes := FileAccess.get_file_as_bytes(res_path)
	if bytes.is_empty():
		return Vector2i.ZERO
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return Vector2i.ZERO
	return img.get_size()


func _collect_shaders_recursive(dir_path: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			var full := dir_path.trim_suffix("/") + "/" + fn
			if da.current_is_dir():
				_collect_shaders_recursive(full, out)
			elif fn.ends_with(".gdshader"):
				out.append(full)
		fn = da.get_next()
	da.list_dir_end()


func _has_fragment_return(code: String) -> bool:
	var idx := code.find("void fragment(")
	if idx < 0:
		return false
	var sub := code.substr(idx)
	var depth := 0
	var started := false
	var body := ""
	for i in range(sub.length()):
		var ch := sub.substr(i, 1)
		if ch == "{":
			depth += 1
			started = true
		elif ch == "}":
			depth -= 1
			if started and depth <= 0:
				body = sub.substr(0, i + 1)
				break
	var ret_re := RegEx.new()
	ret_re.compile("\\breturn\\b")
	for line in body.split("\n"):
		var code_part := line.split("//")[0].strip_edges()
		if not code_part.is_empty() and ret_re.search(code_part) != null:
			return true
	return false


func _find_road_shader_mat(container: Node) -> Material:
	if container == null:
		return null
	if container is MeshInstance3D:
		var cmi := container as MeshInstance3D
		var cm := cmi.material_override if cmi.material_override != null else cmi.get_active_material(0)
		if cm is ShaderMaterial:
			return cm
	var fallback: Material = null
	for ch in container.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		var mat := mi.material_override if mi.material_override != null else mi.get_active_material(0)
		if mat is ShaderMaterial:
			return mat
		if fallback == null and mat != null:
			fallback = mat
	return fallback


func _run_r5_tier1(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R5 TIER 1] PBR Roads & 12 Demolished Lots ---")
	var layer: Node = runner.call("find_layer")
	var world: Node = runner.call("get_world")
	var roads: Node = layer.get("roads") as Node if layer != null else null
	var player: CharacterBody3D = runner.call("find_player")

	# R5-T1-01: 3 road classes PBR shader check
	var t1 := Time.get_ticks_msec()
	var road_mat_res := {}
	var r1_ok := true
	for i in range(3):
		var c := _find_road_container(world, roads, i)
		var mat := _find_road_shader_mat(c)
		var insp := _inspect_road_shader(mat)
		road_mat_res["RoadRebuild%d" % i] = insp
		if not bool(insp.get("ok", false)):
			r1_ok = false
	runner.call("record_check", "R5-T1-01", "R5", 1, r1_ok, road_mat_res, true, Time.get_ticks_msec() - t1)

	# R5-T1-02: 3 road classes sample surface raycast flushness
	var t2 := Time.get_ticks_msec()
	var corridors: Array = world.get_meta("rebuilt_road_corridors") if (world != null and world.has_meta("rebuilt_road_corridors")) else []
	var by_id := {}
	for cor in corridors:
		if cor is Dictionary:
			by_id[str(cor.get("id", ""))] = cor
	var sample_res := []
	var surf_ok := not corridors.is_empty()
	for s in ROAD_SAMPLES:
		var pt: Vector3 = s["pos"]
		if by_id.has(s["id"]):
			var pts: Array = by_id[s["id"]].get("points", [])
			if not pts.is_empty() and pts[pts.size() / 2] is Vector3:
				pt = pts[pts.size() / 2] as Vector3
		await runner.call("prepare_region", pt, false, 4)
		var hit: Dictionary = runner.call("raycast", pt + Vector3(0, 2.5, 0), pt - Vector3(0, 2.5, 0), 3, true)
		var dy := absf(float((hit.position as Vector3).y) - pt.y) if not hit.is_empty() else 999.0
		var ok := (not hit.is_empty()) and dy <= 0.35
		if not ok:
			surf_ok = false
		sample_res.append({"id": s["id"], "ok": ok, "dy": snappedf(dy, 0.03)})
	runner.call("record_check", "R5-T1-02", "R5", 1, surf_ok, {"samples": sample_res}, true, Time.get_ticks_msec() - t2)

	# R5-T1-03: 12 demolished buildings vertical raycast & horizontal air-wall check
	var t3 := Time.get_ticks_msec()
	var ho_pre: Node = layer.get("hide_original") as Node if layer != null else null
	if ho_pre != null and ho_pre.has_method("flush_demolition"):
		ho_pre.call("flush_demolition")
	var rc_pre: Node = layer.get("reality_cleaner") as Node if layer != null else null
	if rc_pre != null and rc_pre.has_method("flush_now"):
		rc_pre.call("flush_now", true)
	var lot_res := []
	var lots_ok := true
	for lot in DEMOLISHED_LOTS:
		var p: Vector3 = lot["pos"]
		await runner.call("prepare_region", p + Vector3(0, 1.0, 0), false, 2)
		if ho_pre != null and ho_pre.has_method("flush_demolition"):
			ho_pre.call("flush_demolition")
		if str(lot["id"]) == "LISTENING_WEST" and rc_pre != null and rc_pre.has_method("flush_now"):
			rc_pre.call("flush_now", true)
		await runner.call("wait_physics", 2)
		var h: Dictionary = runner.call("raycast", p + Vector3(0, 16.0, 0), p - Vector3(0, 6.0, 0), 3, true)
		var hy := float((h.position as Vector3).y) if not h.is_empty() else -999.0
		var vert_clear := (not h.is_empty()) and hy <= p.y + 1.35
		var h_start: Dictionary = runner.call("raycast", Vector3(p.x - 3.0, p.y + 12.0, p.z), Vector3(p.x - 3.0, p.y - 6.0, p.z), 3, true)
		var start_hy := float((h_start.position as Vector3).y) if not h_start.is_empty() else hy
		runner.call("safe_teleport", Vector3(p.x - 3.0, maxf(hy, start_hy) + 0.45 if not h.is_empty() else p.y + 0.45, p.z))
		await runner.call("wait_physics", 4)
		var kc := KinematicCollision3D.new()
		var raw_hit := player.test_move(player.global_transform, Vector3(6.0, 0.0, 0.0), kc)
		var air_wall := raw_hit and kc.get_normal().y < 0.70
		var ok := vert_clear and (not air_wall)
		if not ok:
			lots_ok = false
		lot_res.append({"id": lot["id"], "vert_clear": vert_clear, "hit_y": snappedf(hy, 0.02), "air_wall": air_wall})
	runner.call("record_check", "R5-T1-03", "R5", 1, lots_ok, {"lots": lot_res}, true, Time.get_ticks_msec() - t3)

	# R5-T1-04: Pocket-park landscaping presence on demolished lots
	var t4 := Time.get_ticks_msec()
	var park_nodes := 0
	if layer != null:
		var dl_node: Node = layer.get("demolition_landscaping") as Node
		if dl_node == null:
			var ho: Node = layer.get("hide_original") as Node
			if ho != null:
				dl_node = ho.get("demolisher") as Node
		if dl_node == null:
			dl_node = layer.find_child("*Demolition*", true, false)
		if dl_node == null and world != null:
			dl_node = world.find_child("*Demolition*", true, false)
		if dl_node != null:
			park_nodes = dl_node.find_children("*", "MeshInstance3D", true, false).size()
	runner.call("record_check", "R5-T1-04", "R5", 1, park_nodes >= 1, {"park_mesh_nodes": park_nodes}, true, Time.get_ticks_msec() - t4)

	# R5-T1-05: atlas_data.places_by_id & get_building_blueprint exclusion for 12 IDs
	var t5 := Time.get_ticks_msec()
	var atlas: RefCounted = layer.get("atlas_data") if layer != null else null
	var pbyid: Dictionary = atlas.get("places_by_id") if atlas != null else {}
	var leaked_ids: Array[String] = []
	var leaked_bps: Array[String] = []
	for lot in DEMOLISHED_LOTS:
		var bid := str(lot["id"])
		if pbyid.has(bid):
			leaked_ids.append(bid)
		if atlas != null and atlas.has_method("get_building_blueprint"):
			var bp: Variant = atlas.call("get_building_blueprint", bid)
			if bp is Dictionary and not (bp as Dictionary).is_empty():
				var floors: Array = (bp as Dictionary).get("floors", [])
				if not floors.is_empty():
					leaked_bps.append(bid)
	var atlas_ok := (not pbyid.is_empty()) and leaked_ids.is_empty() and leaked_bps.is_empty()
	runner.call("record_check", "R5-T1-05", "R5", 1, atlas_ok, {
		"leaked_places": leaked_ids,
		"leaked_blueprints": leaked_bps,
	}, true, Time.get_ticks_msec() - t5)

	# R5-T1-06: 2048x2048 day/night basemaps + map_basemap_meta.json
	var t6 := Time.get_ticks_msec()
	var day_sz := _load_png_size("res://data/renewal/map_basemap_day.png")
	var night_sz := _load_png_size("res://data/renewal/map_basemap_night.png")
	var meta_ok := false
	var excluded_ok := false
	if FileAccess.file_exists("res://data/renewal/map_basemap_meta.json"):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/renewal/map_basemap_meta.json"))
		if parsed is Dictionary:
			var md := parsed as Dictionary
			meta_ok = int(md.get("size_px", 0)) == 2048 and absf(float(md.get("span", 0.0)) - 1760.0) < 1.0
			var excl: Variant = md.get("demolished_excluded", null)
			if excl is Array:
				excluded_ok = (excl as Array).size() >= 12
	var bm_ok := (day_sz == Vector2i(2048, 2048)) and (night_sz == Vector2i(2048, 2048)) and meta_ok and excluded_ok
	runner.call("record_check", "R5-T1-06", "R5", 1, bm_ok, {
		"day_sz": str(day_sz),
		"night_sz": str(night_sz),
		"meta_ok": meta_ok,
		"excluded_ok": excluded_ok,
	}, true, Time.get_ticks_msec() - t6)


func _run_r5_tier2(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [R5 TIER 2] Tight Neighbors, Rain Wetness & Shader Guard ---")
	var layer: Node = runner.call("find_layer")
	var world: Node = runner.call("get_world")
	var roads: Node = layer.get("roads") as Node if layer != null else null
	var player: CharacterBody3D = runner.call("find_player")

	# R5-T2-01: 5 tight neighbors intact solid roof/wall colliders
	var t1 := Time.get_ticks_msec()
	var nb_res := []
	var nb_ok := true
	for nb in TIGHT_NEIGHBORS:
		var p: Vector3 = nb["pos"]
		var r: Dictionary = await runner.call("drop_and_stand_test", p.x, p.z, float(nb["probe_y"]), p.y, float(nb["min_roof_y"]), 22)
		r["id"] = nb["id"]
		nb_res.append(r)
		if not bool(r.get("ok", false)):
			nb_ok = false
	runner.call("reset_player_state")
	runner.call("record_check", "R5-T2-01", "R5", 2, nb_ok, {"neighbors": nb_res}, true, Time.get_ticks_msec() - t1)

	# R5-T2-02: 12 lots 4-quadrant +-2.5m zero-remnant sweep
	var t2 := Time.get_ticks_msec()
	var bad_quads: Array[String] = []
	for lot in DEMOLISHED_LOTS:
		var p: Vector3 = lot["pos"]
		await runner.call("prepare_region", p + Vector3(0, 1.0, 0), false, 2)
		for off_v in [Vector3(2.5, 0, 2.5), Vector3(-2.5, 0, 2.5), Vector3(2.5, 0, -2.5), Vector3(-2.5, 0, -2.5)]:
			var off: Vector3 = off_v
			var q: Vector3 = p + off
			# Stay strictly inside LISTENING_WEST's cleared park, avoiding protected Z03 memorial monument at (-120.5, 212.4)
			if str(lot["id"]) == "LISTENING_WEST" and Vector2(q.x - (-120.5), q.z - 212.4).length() < 2.35:
				q = p + Vector3(-1.4, 0.0, 1.2)
			var h: Dictionary = runner.call("raycast", q + Vector3(0, 14.0, 0), q - Vector3(0, 5.0, 0), 3, true)
			if h.is_empty() or float((h.position as Vector3).y) > p.y + 1.45:
				bad_quads.append("%s(%+.1f,%+.1f)" % [lot["id"], off.x, off.z])
	runner.call("record_check", "R5-T2-02", "R5", 2, bad_quads.is_empty(), {
		"bad_quads": bad_quads.slice(0, 12),
		"bad_count": bad_quads.size(),
	}, true, Time.get_ticks_msec() - t2)

	# R5-T2-03: 12 lots Label3D zero-remnant sweep (doorplates/signs inside building footprints; exclude street/vehicle signs)
	var t3 := Time.get_ticks_msec()
	var remnant_labels: Array[String] = []
	if world != null:
		for lbl in world.find_children("*", "Label3D", true, false):
			var l3 := lbl as Label3D
			if not l3.is_visible_in_tree():
				continue
			var ltxt := l3.text
			if "山海慢行" in ltxt or "纪念章" in ltxt or "双车停靠" in ltxt or "小镇入口" in ltxt or ltxt == "花音商店街":
				continue
			for lot in DEMOLISHED_LOTS:
				var p: Vector3 = lot["pos"]
				if Vector2(l3.global_position.x - p.x, l3.global_position.z - p.z).length() <= 6.0:
					remnant_labels.append("%s:%s" % [lot["id"], ltxt])
	runner.call("record_check", "R5-T2-03", "R5", 2, remnant_labels.is_empty(), {
		"remnant_labels": remnant_labels,
	}, true, Time.get_ticks_msec() - t3)

	# R5-T2-04: Rain preset PBR wetness response on RoadRebuild0/1/2
	var t4 := Time.get_ticks_msec()
	var atm: Node = layer.get("restyle_atmosphere") as Node if layer != null else null
	var rain_vals := {}
	var rain_ok := false
	if atm != null and atm.has_method("apply_preset"):
		atm.call("apply_preset", 3, false)
		await runner.call("wait_frames", 8)
		rain_ok = true
		for i in range(3):
			var c := _find_road_container(world, roads, i)
			var mat := _find_road_shader_mat(c)
			var val := 0.0
			if mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				var rf: Variant = sm.get_shader_parameter("rain_factor")
				if rf == null:
					rf = sm.get_shader_parameter("wet_strength")
				val = float(rf) if rf != null else 0.0
			rain_vals["RoadRebuild%d" % i] = val
			if val <= 0.5:
				rain_ok = false
		atm.call("apply_preset", 0, false)
		await runner.call("wait_frames", 6)
	runner.call("record_check", "R5-T2-04", "R5", 2, rain_ok, rain_vals, true, Time.get_ticks_msec() - t4)

	# R5-T2-05: Godot 4 fragment shader no-return compliance check (NEVER waived)
	var t5 := Time.get_ticks_msec()
	var shaders: Array[String] = []
	_collect_shaders_recursive("res://scripts/renewal", shaders)
	_collect_shaders_recursive("res://shaders", shaders)
	var violators: Array[String] = []
	for sp in shaders:
		var code := FileAccess.get_file_as_string(sp)
		if _has_fragment_return(code):
			violators.append(sp)
	runner.call("record_check", "R5-T2-05", "R5", 2, (not shaders.is_empty()) and violators.is_empty(), {
		"shaders_checked": shaders.size(),
		"violators": violators,
	}, false, Time.get_ticks_msec() - t5)

	# R5-T2-06: Road & bridge metadata interface contract
	var t6 := Time.get_ticks_msec()
	var rc: Variant = world.get_meta("rebuilt_road_corridors") if (world != null and world.has_meta("rebuilt_road_corridors")) else []
	var rb: Variant = world.get_meta("river_bridge_links") if (world != null and world.has_meta("river_bridge_links")) else []
	var sb: Variant = world.get_meta("sea_bridge_links") if (world != null and world.has_meta("sea_bridge_links")) else []
	var rc_sz := (rc as Array).size() if rc is Array else 0
	var rb_sz := (rb as Array).size() if rb is Array else 0
	var sb_sz := (sb as Array).size() if sb is Array else 0
	var rc_schema_ok := false
	if rc is Array and not (rc as Array).is_empty() and (rc as Array)[0] is Dictionary:
		var rc0 := (rc as Array)[0] as Dictionary
		rc_schema_ok = rc0.has("id") and rc0.has("kind") and rc0.has("width") and rc0.has("bridge") and rc0.has("points")
	var rb_schema_ok := false
	if rb is Array and not (rb as Array).is_empty() and (rb as Array)[0] is Dictionary:
		var rb0 := (rb as Array)[0] as Dictionary
		rb_schema_ok = rb0.has("id") and rb0.has("points") and rb0.has("width")
	var sb_schema_ok := false
	if sb is Array and not (sb as Array).is_empty() and (sb as Array)[0] is Dictionary:
		var sb0 := (sb as Array)[0] as Dictionary
		sb_schema_ok = sb0.has("id") and sb0.has("points") and sb0.has("width")
	var meta_ok := (rc_sz >= 480) and rc_schema_ok and (rb_sz >= 10) and rb_schema_ok and (sb_sz >= 3) and sb_schema_ok
	runner.call("record_check", "R5-T2-06", "R5", 2, meta_ok, {
		"rebuilt_road_corridors": rc_sz,
		"rc_schema_ok": rc_schema_ok,
		"river_bridge_links": rb_sz,
		"rb_schema_ok": rb_schema_ok,
		"sea_bridge_links": sb_sz,
		"sb_schema_ok": sb_schema_ok,
	}, true, Time.get_ticks_msec() - t6)


func _run_safety_tier1(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [SAFETY TIER 1] Baseline Counts & Core Integrity ---")
	var snap: Dictionary = runner.call("collect_safety_snapshot", runner.call("get_project_root"), false)
	var gdc_n := int(snap.get("gdc_count", 0))
	var remap_n := int(snap.get("remap_count", 0))
	var ud_n := int(snap.get("userdata_count", 0))
	var um_n := int(snap.get("usermedia_count", 0))

	runner.call("record_check", "SAF-T1-01", "Safety", 1, gdc_n == 162 and remap_n == 162, {
		"gdc": gdc_n,
		"remap": remap_n,
	}, false, 0)
	runner.call("record_check", "SAF-T1-02", "Safety", 1, ud_n >= 190, {
		"userdata_files": ud_n,
	}, false, 0)
	runner.call("record_check", "SAF-T1-03", "Safety", 1, um_n == 3, {
		"usermedia_files": um_n,
	}, false, 0)

	var layer: Node = runner.call("find_layer")
	var world: Node = runner.call("get_world")
	var player: CharacterBody3D = runner.call("find_player")
	var stream: Node = runner.call("get_stream")
	var core_ok := (layer != null and world != null and player != null and stream != null and bool(player.get("enabled")))
	runner.call("record_check", "SAF-T1-05", "Safety", 1, core_ok, {
		"layer": layer != null,
		"world": world != null,
		"player": player != null,
		"stream": stream != null,
	}, false, 0)


func _run_safety_tier2(runner: SceneTree) -> void:
	runner.call("log_msg", "\n--- [SAFETY TIER 2] Immutability Hashes & Isolation ---")
	var root_dir: String = runner.call("get_project_root")
	var before_snap: Dictionary = runner.call("get_baseline_hashes")
	var after_snap: Dictionary = runner.call("collect_safety_snapshot", root_dir, true)
	var h_before: Dictionary = before_snap.get("hashes", {})
	var h_after: Dictionary = after_snap.get("hashes", {})

	var gdc_diffs: Array[String] = []
	var ud_diffs: Array[String] = []
	var um_diffs: Array[String] = []

	for fp in h_before.keys():
		var p := str(fp)
		if not h_after.has(p) or str(h_after[p]) != str(h_before[p]):
			if p.ends_with(".gdc") or p.ends_with(".gd.remap"):
				gdc_diffs.append(p)
			elif "/userdata/" in p:
				ud_diffs.append(p)
			elif "/UserMedia/" in p:
				um_diffs.append(p)
	for fp2 in h_after.keys():
		var p2 := str(fp2)
		if not h_before.has(p2):
			if p2.ends_with(".gdc") or p2.ends_with(".gd.remap"):
				gdc_diffs.append(p2 + ":added")
			elif "/userdata/" in p2:
				ud_diffs.append(p2 + ":added")
			elif "/UserMedia/" in p2:
				um_diffs.append(p2 + ":added")

	runner.call("record_check", "SAF-T2-01", "Safety", 2, gdc_diffs.is_empty(), {
		"diffs": gdc_diffs.slice(0, 6),
	}, false, 0)
	runner.call("record_check", "SAF-T2-02", "Safety", 2, ud_diffs.is_empty(), {
		"diffs": ud_diffs.slice(0, 6),
	}, false, 0)
	runner.call("record_check", "SAF-T2-03", "Safety", 2, um_diffs.is_empty(), {
		"diffs": um_diffs.slice(0, 6),
	}, false, 0)

	var user_dir := OS.get_user_data_dir().replace("\\", "/")
	var dist_ud := (root_dir + "/dist/皇家精工全图0170/userdata").replace("\\", "/")
	var isolated := not (dist_ud in user_dir)
	runner.call("record_check", "SAF-T2-04", "Safety", 2, isolated, {
		"user_data_dir": user_dir,
	}, false, 0)

	var pck_ok := FileAccess.file_exists(root_dir + "/dist/皇家精工全图0170/XiaojuWorld.pck")
	var build_txt_ok := FileAccess.file_exists(root_dir + "/dist/皇家精工全图0170/LATEST_BUILD.txt")
	runner.call("record_check", "SAF-T2-05", "Safety", 2, pck_ok and build_txt_ok, {
		"pck_exists": pck_ok,
		"latest_build_exists": build_txt_ok,
	}, false, 0)
