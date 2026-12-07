extends Node3D
## 沧溟上元海滨古坊市 V5 · 40,320㎡ 六陆四海双主街地形、陆街青石滴水沟、海街木板石墩木桩与泊船
## 三段式近正方形落位（202m × 255.4m，施工前自然陆地 60.0% / 自然海上 40.0%）：
##   - Band 1 大陆主街与东陆合院翼: X∈[-42, +128], Z∈[156.00, 286.00]
##       北陆台 Z∈[156, 224] DECK_Y_UPPER=2.75m -> 横巷二缓坡 Z∈[224, 232] -> 南陆台 Z∈[232, 286] DECK_Y_LOWER=1.75m
##   - Band 2 岸线收束颈部: X∈[-48, +80], Z∈[286.00, 328.00]（跨自然岸线 Z=304.0，避让两侧栈道与泊位）
##   - Band 3 架海木街与西海埠翼: X∈[-74, +80], Z∈[328.00, 411.37]（全悬海木板街面 + 石墩 + 入水木桩）

const BazaarMats = preload("res://scripts/renewal/ancient_bazaar/bazaar_materials.gd")
const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")
const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")
const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")

const LAYER_WORLD := 1
const LAYER_CAMERA_IGNORE := 2

const HARBOR_REFL_SHADER := preload("res://scripts/renewal/ancient_bazaar/bazaar_harbor_reflection.gdshader")

var layer: Node
var mats: Dictionary = {}
var _col_world: StaticBody3D
var _col_props: StaticBody3D
var _route_segments: Array[Dictionary] = []
var _dismount_notice: String = ""
var _clear_rects_cache: Array = []
var _world_obstacles_cleared := false
var _stream_poll_accum := 0.0
var _last_stream_count := -1
var _boats: Array[Dictionary] = []
var _tavern_refl_mat: ShaderMaterial
var _sail_refl_mat: ShaderMaterial
var _terrain_step: int = 0
var _staged_mb: BazaarMats.ZonedMeshLib = null
var _staged_pilings: Array[Transform3D] = []
var _staged_zone_keys: Array = []
var _staged_z_idx: int = 0
var _clear_cell_queue: Array[Node] = []
var _clear_idx: int = 0
var _clear_total_mmi: int = 0
var _clear_total_mi: int = 0


func _init_terrain_common(owner_layer: Node, p_mats: Dictionary) -> void:
	layer = owner_layer
	mats = p_mats
	LayoutV4.load_spec()
	if _col_world == null:
		_col_world = StaticBody3D.new()
		_col_world.name = "BazaarTerrainWorldCollider"
		_col_world.collision_layer = LAYER_WORLD
		_col_world.collision_mask = 0
		add_child(_col_world)
	if _col_props == null:
		_col_props = StaticBody3D.new()
		_col_props.name = "BazaarTerrainPropsCollider"
		_col_props.collision_layer = LAYER_CAMERA_IGNORE
		_col_props.collision_mask = 0
		add_child(_col_props)
	_prepare_clear_rects()
	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		# V7 L-shape bounds X[-295..135], Z[156..565] -> Cell coords cx[-4..2], cz[1..6]
		disp.call("register_handler", 0, "bazaar_terrain", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(-4, 1, 7, 6), true, false, true)


func setup(owner_layer: Node, p_mats: Dictionary) -> void:
	layer = owner_layer
	mats = p_mats
	build()


func build() -> void:
	_init_terrain_common(layer, mats)
	call_deferred("clear_loaded_cells_now")
	call_deferred("_relocate_coast_edge_fixtures")

	var mb := BazaarMats.ZonedMeshLib.new()
	var pilings_xfs: Array[Transform3D] = []

	_build_land_terraces_and_seawall(mb)
	_build_sea_decks_and_pilings(mb, pilings_xfs)
	_build_main_streets_gutters_and_alleys(mb)
	_build_north_and_coast_connections(mb)
	_build_south_harbor_quays(mb)
	_build_unloading_platforms(mb)
	_build_courtyard_surfaces(mb)
	_build_rainbow_bridges(mb)
	_emit_tiered_guardrails(mb)
	_build_route_graph()

	var zone_meshes := mb.build_zones(mats)
	for zn in zone_meshes.keys():
		var mi := MeshInstance3D.new()
		mi.name = "BazaarV5TerrainMesh_" + str(zn)
		mi.mesh = zone_meshes[zn]
		BazaarMats.tag_mesh(mi, 780.0, true)
		add_child(mi)

	BazaarAssetKit.spawn_multimesh(self, "arch_sea_pier_pile", pilings_xfs, 850.0, true, "BazaarSeaPilingsMM")
	_build_harbor_and_dock_boats()
	_build_harbor_reflection_planes()
	_terrain_step = 6


func step_build(owner_layer: Node, p_mats: Dictionary) -> bool:
	if _terrain_step == 0:
		_init_terrain_common(owner_layer, p_mats)
		_staged_mb = BazaarMats.ZonedMeshLib.new()
		_staged_pilings = []
		_build_land_terraces_and_seawall(_staged_mb)
		_build_sea_decks_and_pilings(_staged_mb, _staged_pilings)
		_terrain_step = 1
		return false
	if _terrain_step == 1:
		_build_main_streets_gutters_and_alleys(_staged_mb)
		_build_north_and_coast_connections(_staged_mb)
		_build_south_harbor_quays(_staged_mb)
		_terrain_step = 2
		return false
	if _terrain_step == 2:
		_build_unloading_platforms(_staged_mb)
		_build_courtyard_surfaces(_staged_mb)
		_build_rainbow_bridges(_staged_mb)
		_emit_tiered_guardrails(_staged_mb)
		_build_route_graph()
		_staged_zone_keys = _staged_mb.zones.keys()
		_staged_z_idx = 0
		_terrain_step = 3
		return false
	if _terrain_step == 3:
		var z_end := mini(_staged_z_idx + 2, _staged_zone_keys.size())
		while _staged_z_idx < z_end:
			var zn: Variant = _staged_zone_keys[_staged_z_idx]
			var sub_mb: BazaarMats.MeshLibBase = _staged_mb.zones[zn]
			var zm: ArrayMesh = sub_mb.build(mats)
			if zm != null and zm.get_surface_count() > 0:
				var mi := MeshInstance3D.new()
				mi.name = "BazaarV5TerrainMesh_" + str(zn)
				mi.mesh = zm
				BazaarMats.tag_mesh(mi, 780.0, true)
				add_child(mi)
			_staged_z_idx += 1
		if _staged_z_idx >= _staged_zone_keys.size():
			_staged_mb = null
			_staged_zone_keys.clear()
			_terrain_step = 4
		return false
	if _terrain_step == 4:
		BazaarAssetKit.spawn_multimesh(self, "arch_sea_pier_pile", _staged_pilings, 850.0, true, "BazaarSeaPilingsMM")
		_staged_pilings.clear()
		_build_harbor_and_dock_boats()
		_build_harbor_reflection_planes()
		_relocate_coast_edge_fixtures()
		_prepare_clear_queue(false)
		_terrain_step = 5
		return false
	if _terrain_step == 5:
		if _clear_idx < _clear_cell_queue.size():
			var cell := _clear_cell_queue[_clear_idx]
			_clear_idx += 1
			if is_instance_valid(cell) and not cell.has_meta("baz_v5_cleared"):
				_clear_total_mmi += SiteClear.clear_rects(cell, _clear_rects_cache)
				_clear_total_mi += _strip_site_obstacles(cell)
				cell.set_meta("baz_v5_cleared", true)
			return false
		_clear_cell_queue.clear()
		if _clear_total_mmi > 0 or _clear_total_mi > 0:
			print("BAZAAR_V5_CELL_CLEARED mmi_removed=%d mi_hidden=%d" % [_clear_total_mmi, _clear_total_mi])
		_terrain_step = 6
		return true
	return true


var _sector_awake := true

func set_sector_awake(awake: bool) -> void:
	_sector_awake = awake
	set_process(awake)


func _process(_delta: float) -> void:
	if not _sector_awake:
		return
	var t := Time.get_ticks_msec() * 0.001
	for b in _boats:
		var nd := b["node"] as Node3D
		if is_instance_valid(nd):
			var ph := float(b["phase"])
			nd.position.y = float(b["base_y"]) + sin(t * 1.45 + ph) * 0.06
			nd.rotation.z = sin(t * 1.1 + ph) * 0.025


func _is_bazaar_cell_name(nm: String) -> bool:
	var parts: PackedStringArray
	if nm.begins_with("Cell_"):
		parts = nm.substr(5).split("_")
	elif nm.begins_with("Far_Cell_"):
		parts = nm.substr(9).split("_")
	elif nm.begins_with("Far_"):
		parts = nm.substr(4).split("_")
	else:
		return false
	if parts.size() < 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return false
	var cx := int(parts[0])
	var cz := int(parts[1])
	return cx >= -4 and cx <= 2 and cz >= 1 and cz <= 6


func _on_dispatch_cell(cell: Node, _info: Dictionary) -> void:
	if _clear_rects_cache.is_empty() or not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	if cell.has_meta("baz_v5_cleared"):
		return
	var mmi_cnt := SiteClear.clear_rects(cell, _clear_rects_cache)
	var mi_cnt := _strip_site_obstacles(cell)
	cell.set_meta("baz_v5_cleared", true)
	if mmi_cnt > 0 or mi_cnt > 0:
		print("BAZAAR_V5_CELL_CLEARED mmi_removed=%d mi_hidden=%d" % [mmi_cnt, mi_cnt])


func _prepare_clear_rects() -> void:
	_clear_rects_cache.clear()
	for bd_v in LayoutV4.get_bands():
		var bd := bd_v as Dictionary
		var x0 := float(bd["x0"]) + 1.0
		var x1 := float(bd["x1"]) - 1.0
		var z0 := float(bd["z0"]) + 1.0
		var z1 := float(bd["z1"]) - 1.0
		_clear_rects_cache.append({
			"center": Vector3((x0 + x1) * 0.5, LayoutV4.DECK_Y_LOWER, (z0 + z1) * 0.5),
			"size": Vector2(maxf(4.0, x1 - x0), maxf(4.0, z1 - z0)),
			"y_min": -5.0,
			"y_max": 26.0,
		})
	# Explicitly retire obsolete mid-bazaar sunshine_forest boardwalk swath (Z in 292..448, X in -98..-54)
	_clear_rects_cache.append({"center": Vector3(-76.0, 1.5, 370.0), "size": Vector2(44.0, 158.0), "y_min": -3.0, "y_max": 7.0})


func _strip_world_static_groups() -> int:
	if layer == null or layer.get("world") == null:
		return 0
	var w := layer.world as Node
	var total_mi := 0
	const SKIP_WORLD_GROUPS := {
		"WorldStream": true, "DistantWorld": true, "RenewalLayer": true,
		"HaienPark": true, "AncientBazaar": true, "CoralLandscape": true,
		"VoxelArea": true, "CastleHub": true, "GrandObservatoryTower": true,
		"SkyIsland": true, "FairyNaturePark": true, "SkyExpansion": true,
		"ShanhaiStarWheel": true,
	}
	for ch in w.get_children():
		if SKIP_WORLD_GROUPS.has(str(ch.name)):
			continue
		total_mi += _strip_site_obstacles(ch)
	return total_mi


func _prepare_clear_queue(force: bool = false) -> void:
	_clear_cell_queue.clear()
	_clear_idx = 0
	_clear_total_mmi = 0
	_clear_total_mi = 0
	if _clear_rects_cache.is_empty() or layer == null:
		return
	if force or not _world_obstacles_cleared:
		_clear_total_mi += _strip_world_static_groups()
		_world_obstacles_cleared = true
	if layer.get("stream") != null:
		var strm := layer.stream as Node
		for ch in strm.get_children():
			var nm := str(ch.name)
			if not _is_bazaar_cell_name(nm):
				continue
			if not force and ch.has_meta("baz_v5_cleared"):
				continue
			_clear_cell_queue.append(ch)


func clear_loaded_cells_now(force: bool = false) -> void:
	if _clear_rects_cache.is_empty() or layer == null:
		return
	var total_mmi := 0
	var total_mi := 0
	if (force or not _world_obstacles_cleared) and layer.get("world") != null:
		_relocate_coast_edge_fixtures()
		total_mi += _strip_world_static_groups()
		_world_obstacles_cleared = true
	if layer.get("stream") != null:
		var strm := layer.stream as Node
		for ch in strm.get_children():
			var nm := str(ch.name)
			if not _is_bazaar_cell_name(nm):
				continue
			if not force and ch.has_meta("baz_v5_cleared"):
				continue
			total_mmi += SiteClear.clear_rects(ch, _clear_rects_cache)
			total_mi += _strip_site_obstacles(ch)
			ch.set_meta("baz_v5_cleared", true)
	if total_mmi > 0 or total_mi > 0:
		print("BAZAAR_V5_CELL_CLEARED mmi_removed=%d mi_hidden=%d" % [total_mmi, total_mi])


func _strip_site_obstacles(root: Node) -> int:
	if root == null:
		return 0
	var hidden := 0
	var ab_node: Node = layer.get("ancient_bazaar") if layer != null else null
	for nd in root.find_children("*", "MeshInstance3D", true, false):
		var mi := nd as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null:
			continue
		if mi.has_meta("_batch2_sky_done") or mi.has_meta("baz_v4_kept"):
			continue
		if ab_node != null and (mi == ab_node or ab_node.is_ancestor_of(mi)):
			continue
		var nm := str(mi.name).to_lower()
		if nm.contains("terrain") or nm.contains("strata") or nm.contains("water") or nm.contains("ocean") \
			or nm.contains("sand") or nm.contains("shore") or nm.contains("road") or nm.contains("ground") \
			or nm.contains("bank") or nm.contains("river") or nm.contains("ferris") or nm.contains("paving"):
			continue
		var aabb := mi.mesh.get_aabb()
		var b_sc := mi.global_transform.basis
		var wsz := Vector3(aabb.size.x * b_sc.x.length(), aabb.size.y * b_sc.y.length(), aabb.size.z * b_sc.z.length())
		if maxf(wsz.x, wsz.z) >= 20.0:
			continue
		var wp := mi.global_transform * (aabb.position + aabb.size * 0.5)
		if wp.y < -3.0 or wp.y > 16.0:
			continue
		var in_retired_sunshine := (wp.x >= -98.0 and wp.x <= -54.0 and wp.z >= 292.0 and wp.z <= 448.0 and wp.y <= 6.2 and (nm.contains("plank") or nm.contains("wood") or nm.contains("bridge") or nm.contains("walk") or nm.contains("rail") or wsz.y <= 1.25))
		if in_retired_sunshine or LayoutV4.contains_footprint(Vector2(wp.x, wp.z), 1.5):
			mi.visible = false
			hidden += 1
			for child in mi.get_children():
				if child is StaticBody3D:
					for cs in (child as StaticBody3D).get_children():
						if cs is CollisionShape3D:
							(cs as CollisionShape3D).set_deferred("disabled", true)
			if mi.get_parent() != null:
				for sib in mi.get_parent().get_children():
					if sib is StaticBody3D:
						for cs in (sib as StaticBody3D).get_children():
							if cs is CollisionShape3D:
								(cs as CollisionShape3D).set_deferred("disabled", true)
	for sb_nd in root.find_children("*", "StaticBody3D", true, false):
		var sb := sb_nd as StaticBody3D
		if sb == null or (ab_node != null and (sb == ab_node or ab_node.is_ancestor_of(sb))):
			continue
		var sbn := str(sb.name).to_lower()
		if sbn.contains("terrain") or sbn.contains("strata") or sbn.contains("road") or sbn.contains("support") or sbn.contains("theme") or sbn.contains("interisland") or sbn.contains("travel"):
			continue
		for ch_c in sb.get_children():
			var cs := ch_c as CollisionShape3D
			if cs == null or cs.disabled or cs.shape == null:
				continue
			var wa := _shape_world_aabb(cs)
			if wa.size == Vector3.ZERO or maxf(wa.size.x, wa.size.z) >= 28.0:
				continue
			var wc := wa.get_center()
			if wa.end.x >= -213.5 and wa.position.x <= 127.5 and wa.end.z >= 157.0 and wa.position.z <= 323.5 and wa.position.y <= 16.0:
				var cx := clampf(wc.x, -213.5, 127.5)
				var cz := clampf(wc.z, 157.0, 323.5)
				var deck_y := LayoutV4.deck_y_at_xz(Vector2(cx, cz))
				if wa.end.y >= deck_y - 0.15:
					cs.disabled = true
					cs.set_deferred("disabled", true)
					hidden += 1
	return hidden


func _shape_world_aabb(cs: CollisionShape3D) -> AABB:
	var sh: Shape3D = cs.shape
	var local_aabb := AABB()
	if sh is BoxShape3D:
		var s := (sh as BoxShape3D).size
		local_aabb = AABB(-s * 0.5, s)
	elif sh is SphereShape3D:
		var r := (sh as SphereShape3D).radius
		local_aabb = AABB(Vector3(-r, -r, -r), Vector3(r * 2.0, r * 2.0, r * 2.0))
	elif sh is CapsuleShape3D:
		var cap := sh as CapsuleShape3D
		local_aabb = AABB(Vector3(-cap.radius, -cap.height * 0.5, -cap.radius), Vector3(cap.radius * 2.0, cap.height, cap.radius * 2.0))
	elif sh is CylinderShape3D:
		var cyl := sh as CylinderShape3D
		local_aabb = AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	elif sh is ConvexPolygonShape3D:
		var pts := (sh as ConvexPolygonShape3D).points
		if not pts.is_empty():
			local_aabb = AABB(pts[0], Vector3.ZERO)
			for pt in pts:
				local_aabb = local_aabb.expand(pt)
	elif sh is ConcavePolygonShape3D:
		var faces := (sh as ConcavePolygonShape3D).get_faces()
		if not faces.is_empty():
			local_aabb = AABB(faces[0], Vector3.ZERO)
			var step := 1 if faces.size() <= 512 else maxi(1, faces.size() / 128)
			var i := 0
			while i < faces.size():
				local_aabb = local_aabb.expand(faces[i])
				i += step
	if local_aabb.size == Vector3.ZERO:
		return AABB()
	var xform := cs.global_transform
	var b := xform.basis
	var c := xform * local_aabb.get_center()
	var hs := local_aabb.size * 0.5
	var ext := Vector3(
		absf(b.x.x) * hs.x + absf(b.y.x) * hs.y + absf(b.z.x) * hs.z,
		absf(b.x.y) * hs.x + absf(b.y.y) * hs.y + absf(b.z.y) * hs.z,
		absf(b.x.z) * hs.x + absf(b.y.z) * hs.y + absf(b.z.z) * hs.z
	)
	return AABB(c - ext, ext * 2.0)


func _relocate_coast_edge_fixtures() -> void:
	if layer == null or layer.world == null:
		return
	var w := layer.world as Node
	# Nudge public boat COAST_4 (55, 321.6) to (83, 328) & vehicle_port_1 (15, 276) to (-58, 276);
	# leave sunshine_forest (-60), COAST_3 (-60, 319.5), dock_90 (90, 296.5) & west_arc (120) untouched!
	for pname in ["BayLife", "BayVehicles", "TravelPlay", "TownProps", "BayProps", "CoastProps"]:
		var grp := w.get_node_or_null(pname)
		if grp == null:
			continue
		for ch in grp.find_children("*", "Node3D", true, false):
			var n3 := ch as Node3D
			if n3 == null:
				continue
			var gp := n3.global_position
			if gp.x >= 45.0 and gp.x <= 66.0 and gp.z >= 312.0 and gp.z <= 332.0:
				n3.global_position = Vector3(83.0, gp.y, 328.0)
			elif gp.x >= -18.0 and gp.x <= 50.0 and gp.z >= 265.0 and gp.z <= 284.0:
				n3.global_position = Vector3(-58.0, gp.y, 276.0)
	if layer.main != null:
		var main_n := layer.main as Node
		for n in main_n.get_children():
			if n == w or str(n.name).begins_with("World"):
				continue
			var scr: Script = n.get_script() as Script
			if scr != null and scr.resource_path.ends_with("bay_vehicles.gd"):
				for v in n.get_children():
					var vn := v as Node3D
					if vn == null:
						continue
					var vgp := vn.global_position
					if vgp.x >= -18.0 and vgp.x <= 50.0 and vgp.z >= 265.0 and vgp.z <= 284.0:
						vn.global_position = Vector3(-58.0, vgp.y, 276.0)
				continue
			for sub in n.get_children():
				var sub_scr: Script = sub.get_script() as Script
				if sub_scr != null and sub_scr.resource_path.ends_with("bay_vehicles.gd"):
					for v in sub.get_children():
						var vn := v as Node3D
						if vn == null:
							continue
						var vgp := vn.global_position
						if vgp.x >= -18.0 and vgp.x <= 50.0 and vgp.z >= 265.0 and vgp.z <= 284.0:
							vn.global_position = Vector3(-58.0, vgp.y, 276.0)


func _build_land_terraces_and_seawall(mb: MeshLib) -> void:
	var yu := LayoutV4.DECK_Y_UPPER
	var yl := LayoutV4.DECK_Y_LOWER
	var bot_y := -4.8

	for tr_v in LayoutV4.get_land_terraces():
		var tr := tr_v as Dictionary
		var x0 := float(tr["x0"]); var x1 := float(tr["x1"])
		var z0 := float(tr["z0"]); var z1 := float(tr["z1"])
		var kind := str(tr.get("kind", "stone"))
		var xc := (x0 + x1) * 0.5
		var zc := (z0 + z1) * 0.5
		var w := x1 - x0
		var d := z1 - z0
		if kind == "ramp_z":
			var y0 := float(tr["y0"]); var y1 := float(tr["y1"])
			var x_cur := x0
			while x_cur < x1 - 0.05:
				var xn := minf(x1, x_cur + 24.0)
				_emit_sloped_slab(mb, Vector3((x_cur + xn) * 0.5, y0, z0), Vector3((x_cur + xn) * 0.5, y1, z1), xn - x_cur, "stone_street", "stone_tide")
				x_cur = xn
		elif kind == "ramp_x":
			var y0 := float(tr["y0"]); var y1 := float(tr["y1"])
			var z_cur := z0
			while z_cur < z1 - 0.05:
				var zn := minf(z1, z_cur + 24.0)
				_emit_sloped_slab(mb, Vector3(x0, y0, (z_cur + zn) * 0.5), Vector3(x1, y1, (z_cur + zn) * 0.5), zn - z_cur, "stone_street", "stone_tide")
				z_cur = zn
		elif kind == "transition_arbor":
			_emit_sloped_slab(mb, Vector3(x0, yl, zc), Vector3(x1, 1.55, zc), d, "stone_plaza", "stone_tide")
			# East Transition Arbor Corridor: green garden frame without blocking passage or west_arc!
			mb.begin("timber_dark")
			var az := z0 + 6.0
			while az <= z1 - 4.0:
				mb.box(Transform3D(Basis.IDENTITY, Vector3(x0 + 1.4, yl + 2.0, az)), Vector3(0.32, 4.0, 0.32), 0.85)
				mb.box(Transform3D(Basis.IDENTITY, Vector3(x1 - 1.2, 1.7 + 2.0, az)), Vector3(0.32, 4.0, 0.32), 0.85)
				mb.box(Transform3D(Basis.IDENTITY, Vector3((x0 + x1) * 0.5, yl + 3.9, az)), Vector3(w - 1.6, 0.28, 0.36), 0.85)
				_add_col_box(_col_props, Vector3(0.38, 4.0, 0.38), Vector3(x0 + 1.4, yl + 2.0, az), Basis.IDENTITY)
				_add_col_box(_col_props, Vector3(0.38, 4.0, 0.38), Vector3(x1 - 1.2, 3.7, az), Basis.IDENTITY)
				az += 14.0
		else:
			var yt := float(tr.get("y", yl))
			mb.begin("stone_tide")
			_emit_split_box_grid(mb, x0, x1, z0, z1, bot_y, yt - 0.16, 32.0, 32.0, 0.55)
			mb.begin("stone_plaza" if kind == "bamboo_courtyard" else "stone_street")
			_emit_split_box_grid(mb, x0, x1, z0, z1, yt - 0.16, yt, 32.0, 32.0, 0.68)
			_add_col_box(_col_world, Vector3(w, yt - bot_y, d), Vector3(xc, (yt + bot_y) * 0.5, zc), Basis.IDENTITY)

	# Continuous stone seawalls along natural bayshore Z = 324.6 & west river-cliff boundary X = -214.8
	mb.begin("stone_dark")
	_emit_split_box_grid(mb, -215.0, 80.0, 324.4, 325.4, -5.2, yl - 0.02, 32.0, 1.0, 0.7)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-214.8, 0.5, 240.0)), Vector3(0.55, 6.5, 168.0), 0.7)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-214.8, 2.75, 244.0)), Vector3(0.58, 4.76, 40.5), 0.7)
	mb.box(Transform3D(Basis.IDENTITY, Vector3(43.0, yu - 0.25, LayoutV4.Z_MIN - 0.25)), Vector3(170.5, 0.6, 0.65), 0.7)


func _build_sea_decks_and_pilings(mb: MeshLib, pilings_xfs: Array[Transform3D]) -> void:
	# V6 Sculpted Harbor Basin: ONLY build solid stone/timber decks on sea_deck_rects!
	# The carved-out central harbor basin X in [-38, +58], Z in [358, 392] + 42m Harbor Mouth
	# remain 100% OPEN DARK BLUE SEAWATER for reflections and boat entry!
	var yl := LayoutV4.DECK_Y_LOWER
	var rects := LayoutV4.get_sea_deck_rects()

	for r_v in rects:
		var r := r_v as Dictionary
		var x0 := float(r["x0"]); var x1 := float(r["x1"])
		var z0 := float(r["z0"]); var z1 := float(r["z1"])
		var kind := str(r.get("kind", "stone_quay"))
		var w := x1 - x0
		var d := z1 - z0
		var xc := (x0 + x1) * 0.5
		var zc := (z0 + z1) * 0.5

		# Surface paving (stone quay on harbor edge vs weathered sea planks on causeways)
		var top_mat := "stone_street" if kind == "stone_quay" else "timber_sea_plank"
		mb.begin(top_mat)
		_emit_split_box_grid(mb, x0, x1, z0, z1, yl - 0.28, yl, 22.0, 22.0, 0.68)

		# Heavy stone seawall coping apron + damp waterline band around harbor edges!
		if kind == "stone_quay":
			mb.begin("stone_tide")
			_emit_split_box_grid(mb, x0 - 0.15, x1 + 0.15, z0 - 0.15, z1 + 0.15, yl - 1.15, yl - 0.26, 22.0, 22.0, 0.72)
			mb.begin("stone_wet")
			_emit_split_box_grid(mb, x0 - 0.10, x1 + 0.10, z0 - 0.10, z1 + 0.10, LayoutV4.SEA_Y - 0.35, yl - 1.15, 24.0, 24.0, 0.75)
		else:
			# Timber joists & round pilings under timber causeways
			mb.begin("timber_dark")
			var pz := z0 + 2.0
			while pz <= z1 - 1.0:
				mb.box(Transform3D(Basis.IDENTITY, Vector3(xc, yl - 0.36, pz)), Vector3(w - 0.2, 0.28, 0.32), 0.85)
				pz += 5.5
			var px_p := x0 + 1.0
			while px_p <= x1 - 0.8:
				var pz_p := z0 + 2.5
				while pz_p <= z1 - 1.5:
					pilings_xfs.append(Transform3D(Basis.IDENTITY, Vector3(px_p, yl - 0.08, pz_p)))
					pz_p += 6.5
				px_p += 4.8

		# Walkable solid floor collider on LAYER_WORLD
		_add_col_box(_col_world, Vector3(w + 0.16, 0.56, d + 0.16), Vector3(xc, yl - 0.28, zc), Basis.IDENTITY)


func _build_main_streets_gutters_and_alleys(mb: MeshLib) -> void:
	# Land section (Z <= 286): Main Bluestone Avenues & Gutters across East & West V7 Precincts
	var land_bands := [[LayoutV4.Z_MIN, 198.0], [206.0, 224.0], [232.0, 272.0], [278.0, 312.0]]

	for zb in land_bands:
		var z0 := float(zb[0])
		var z1 := float(zb[1])
		var ym := LayoutV4.deck_y_at_xz(Vector2(0.0, (z0 + z1) * 0.5))
		for sx in [LayoutV4.WEST_ST_X, LayoutV4.EAST_ST_X]:
			mb.begin("stone_street")
			_emit_split_box_grid(mb, sx - 4.8, sx + 4.8, z0, z1, ym - 0.24, ym + 0.01, 16.0, 24.0, 0.65)
			mb.begin("stone_gutter")
			for gx in [sx - 5.05, sx + 5.05]:
				mb.box(Transform3D(Basis.IDENTITY, Vector3(gx, ym - 0.16, (z0 + z1) * 0.5)), Vector3(0.42, 0.22, z1 - z0), 1.0)

	# Far East Market Street (X=94.0, Z<=268) & West Highland Ridge Avenue (X=-114.0, y=5.45, Z=156..260)
	for zb in [[LayoutV4.Z_MIN, 198.0], [206.0, 224.0], [232.0, 268.0]]:
		var z0 := float(zb[0]); var z1 := float(zb[1])
		var ym := LayoutV4.deck_y_at_xz(Vector2(94.0, (z0 + z1) * 0.5))
		mb.begin("stone_street")
		_emit_split_box_grid(mb, 88.5, 99.5, z0, z1, ym - 0.24, ym + 0.01, 12.0, 24.0, 0.70)
	var yr := LayoutV4.DECK_Y_WEST_RIDGE
	mb.begin("stone_street")
	_emit_split_box_grid(mb, -120.5, -107.5, 156.0, 260.0, yr - 0.24, yr + 0.01, 14.0, 26.0, 0.68)
	mb.begin("stone_gutter")
	for gx in [-120.8, -107.2]:
		mb.box(Transform3D(Basis.IDENTITY, Vector3(gx, yr - 0.16, 208.0)), Vector3(0.42, 0.22, 104.0), 1.0)
	# West Shoreline Waterfront Blvd (X=[-212..-35], Z=[276..288], y=1.75)
	var yl := LayoutV4.DECK_Y_LOWER
	mb.begin("stone_street")
	_emit_split_box_grid(mb, -212.0, -35.0, 276.0, 288.0, yl - 0.24, yl + 0.01, 28.0, 12.0, 0.68)

	# Land Transverse Cross-Alleys (excluding sloped ramp)
	for ca_v in LayoutV4.get_cross_alleys():
		var ca := ca_v as Dictionary
		var z0 := float(ca["z0"]); var z1 := float(ca["z1"])
		var x0 := float(ca["x0"]); var x1 := float(ca["x1"])
		if absf(z0 - LayoutV4.RAMP_Z0) < 0.5 or bool(ca.get("is_sea", false)):
			continue
		var ym := float(ca.get("y", LayoutV4.deck_y_at_xz(Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5))))
		mb.begin("stone_street")
		_emit_split_box_grid(mb, x0, x1, z0, z1, ym - 0.24, ym + 0.01, 28.0, z1 - z0, 0.68)


func _build_north_and_coast_connections(mb: MeshLib) -> void:
	var yu := LayoutV4.DECK_Y_UPPER
	var yl := LayoutV4.DECK_Y_LOWER
	var yr := LayoutV4.DECK_Y_WEST_RIDGE
	var x_cur := -55.0
	while x_cur < 127.9:
		var xn := minf(128.0, x_cur + 34.0)
		var xm := (x_cur + xn) * 0.5
		_emit_sloped_slab(mb, Vector3(xm, 2.52, LayoutV4.Z_MIN - 7.0), Vector3(xm, yu, LayoutV4.Z_MIN + 0.5), xn - x_cur, "stone_plaza", "stone_tide")
		x_cur = xn
	# West Ridge North Ramp (-164..-64, Z=148..156)
	_emit_sloped_slab(mb, Vector3(-114.0, 5.05, 148.0), Vector3(-114.0, yr, LayoutV4.Z_MIN + 0.5), 16.0, "stone_plaza", "stone_tide")
	# West Bamboo Gate Ramp (-206..-184, Z=148..156)
	_emit_sloped_slab(mb, Vector3(-195.0, 2.02, 149.0), Vector3(-195.0, LayoutV4.DECK_Y_BAMBOO, LayoutV4.Z_MIN + 0.5), 14.0, "stone_plaza", "stone_tide")

	for sx in [LayoutV4.WEST_ST_X, LayoutV4.EAST_ST_X]:
		for side in [-1.0, 1.0]:
			var off_x := -7.2 if side < 0.0 else 7.2
			_build_stele(mb, Vector3(sx + off_x, yu, LayoutV4.Z_MIN - 1.2), 0.0, "文武官员至此下马" if side < 0.0 else "沧溟上元古坊市")

	# East Transition & West Coast Road Apron
	_emit_sloped_slab(mb, Vector3(138.0, 1.16, 238.0), Vector3(135.0, 2.35, 238.0), 14.0, "stone_street", "stone_tide")
	_build_stele(mb, Vector3(131.5, 2.35, 229.0), PI * 0.5, "西入沧溟坊市")
	_build_stele(mb, Vector3(-124.0, yr, 154.5), 0.0, "西岭坊台 · 藏书药瓷")


func _build_south_harbor_quays(mb: MeshLib) -> void:
	# V6 Harbor Quays:
	# 1) West Landing Wharf (登岸码头) stepped stone stairs descending into the harbor (bottom 2 steps wet!)
	var yl := LayoutV4.DECK_Y_LOWER
	for step_i in range(6):
		var sy := lerpf(yl - 0.14, LayoutV4.SEA_Y + 0.30, float(step_i) / 5.0)
		var sx := -38.0 + 0.35 + float(step_i) * 0.62
		mb.begin("stone_wet" if step_i >= 4 else "stone_tide")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(sx, sy - 0.20, 367.5)), Vector3(0.72, 0.42, 7.6), 0.85)
		_add_col_box(_col_world, Vector3(0.72, 0.42, 7.6), Vector3(sx, sy - 0.20, 367.5), Basis.IDENTITY)

	# 2) Wangchao Tavern Waterfront Stone Steps (echoing 《潮埠入夜》 right beneath Tavern's warm 1F open hall!)
	for step_i in range(6):
		var sy := lerpf(yl - 0.14, LayoutV4.SEA_Y + 0.28, float(step_i) / 5.0)
		var sz := 355.0 + 0.32 + float(step_i) * 0.60
		mb.begin("stone_wet" if step_i >= 4 else "stone_tide")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(-8.0, sy - 0.20, sz)), Vector3(6.8, 0.42, 0.68), 0.85)
		_add_col_box(_col_world, Vector3(6.8, 0.42, 0.68), Vector3(-8.0, sy - 0.20, sz), Basis.IDENTITY)

	# 3) Lantern-Release Pier (放灯埠) Waterside Stone Steps at X=46..54, Z=358..361.2!
	for step_i in range(6):
		var sy := lerpf(yl - 0.14, LayoutV4.SEA_Y + 0.30, float(step_i) / 5.0)
		var sz := 358.0 + 0.30 + float(step_i) * 0.56
		mb.begin("stone_wet" if step_i >= 4 else "stone_tide")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(50.0, sy - 0.20, sz)), Vector3(8.4, 0.42, 0.64), 0.85)
		_add_col_box(_col_world, Vector3(8.4, 0.42, 0.64), Vector3(50.0, sy - 0.20, sz), Basis.IDENTITY)

	# 4) South Opposite-Shore Viewing Quay (对岸步行观景点):
	#    Generous 8.9m-deep Lower Waterfront Stone Terrace at Y = +0.35m (Z in [383.5..392.4], X in [6..36]),
	#    connected via smooth walkable stone ramp up to DECK_SOUTH_VIEW_QUAY (Y=1.75m, Z=392..400)!
	#    Standing at Z=384.8 keeps the entire 6.0m SpringArm3D cleanly inside the flat Y=+0.35m terrace (Z~390.7),
	#    giving 100% unobstructed view of the 25.5m open dark-blue harbor water, both separated reflections, Tavern & all 6 sails!
	var y_low := 0.35
	mb.begin("stone_street")
	_emit_split_box_grid(mb, 6.0, 36.0, 383.5, 392.4, y_low - 0.30, y_low, 15.0, 9.0, 0.72)
	mb.begin("stone_wet")
	_emit_split_box_grid(mb, 5.8, 36.2, 383.3, 392.6, LayoutV4.SEA_Y - 0.35, y_low - 0.28, 16.0, 9.4, 0.75)
	_add_col_box(_col_world, Vector3(30.4, 3.1, 9.2), Vector3(21.0, y_low - 1.55, 387.95), Basis.IDENTITY)
	# Solid retaining seawall collider under South Quay (Z=392.2..399.8) so no camera can ever clip underneath!
	_add_col_box(_col_world, Vector3(58.0, 4.15, 7.6), Vector3(33.0, -0.32, 396.0), Basis.IDENTITY)
	# Smooth walkable stone ramp + steps connecting Z=392.2 (y=+0.35) up to Z=396.4 (y=1.75) at X in [20..30]
	_emit_sloped_slab(mb, Vector3(25.0, y_low, 391.8), Vector3(25.0, yl, 396.4), 9.0, "stone_tide", "stone_wet")
	# Low decorative wet stone steps dipping from lower terrace into dark blue harbor water at X in [8..18], Z in [382.0..383.5]
	for step_i in range(4):
		var sy := lerpf(y_low - 0.16, LayoutV4.SEA_Y + 0.32, float(step_i) / 3.0)
		var sz := 383.5 - 0.28 - float(step_i) * 0.56
		mb.begin("stone_wet" if step_i >= 2 else "stone_tide")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(13.0, sy - 0.18, sz)), Vector3(10.0, 0.38, 0.62), 0.85)

	# Carved wooden/stone mooring bollards along waterfront edges (strictly LAYER_CAMERA_IGNORE!)
	mb.begin("timber_dark")
	for bp in [
		Vector3(-48.5, yl + 0.38, 376.0), Vector3(-39.2, yl + 0.38, 376.0),
		Vector3(-39.2, yl + 0.38, 358.0), Vector3(-22.5, yl + 0.38, 354.5),
		Vector3(6.5, yl + 0.38, 354.5),   Vector3(55.2, yl + 0.38, 357.2),
		Vector3(58.8, yl + 0.38, 375.0),  Vector3(6.8, y_low + 0.38, 384.2),
		Vector3(23.5, y_low + 0.38, 384.2), Vector3(44.0, yl + 0.38, 392.8),
	]:
		mb.box(Transform3D(Basis.IDENTITY, bp), Vector3(0.40, 0.76, 0.40), 0.85)
		_add_col_box(_col_props, Vector3(0.44, 0.78, 0.44), bp, Basis.IDENTITY)

	# Foreground atmospheric crates & fish basket on Lower Waterfront Viewing Terrace (echoing 《潮埠入夜》!)
	BazaarAssetKit.spawn_mesh(self, "prop_cargo_crates", Transform3D(Basis(Vector3.UP, 0.22), Vector3(9.4, y_low, 384.5)), 420.0, false, "OppPierCrates")
	BazaarAssetKit.spawn_mesh(self, "prop_fish_baskets", Transform3D(Basis(Vector3.UP, -0.35), Vector3(10.8, y_low, 384.2)), 420.0, false, "OppPierBasket")
	# Extra foreground fish crates & baskets near West Landing Wharf for View 1 depth!
	BazaarAssetKit.spawn_mesh(self, "prop_cargo_crates", Transform3D(Basis(Vector3.UP, -0.18), Vector3(-40.5, yl, 366.8)), 420.0, false, "WharfFGCrates")
	BazaarAssetKit.spawn_mesh(self, "prop_fish_baskets", Transform3D(Basis(Vector3.UP, 0.42), Vector3(-39.5, yl, 365.4)), 420.0, false, "WharfFGBasket")


func _build_harbor_reflection_planes() -> void:
	var hb := LayoutV4.get_harbor_basin()
	if hb.is_empty():
		return
	var tz: Dictionary = hb.get("tavern_reflection_zone", {})
	var sz: Dictionary = hb.get("sail_reflection_zone", {})
	if not tz.is_empty():
		_tavern_refl_mat = ShaderMaterial.new()
		_tavern_refl_mat.shader = HARBOR_REFL_SHADER
		_tavern_refl_mat.set_shader_parameter("primary_col", Color(1.0, 0.68, 0.30, 1.0))
		_tavern_refl_mat.set_shader_parameter("accent_col", Color(0.95, 0.52, 0.22, 1.0))
		_tavern_refl_mat.set_shader_parameter("has_sun_accent", 0.0)
		_tavern_refl_mat.set_shader_parameter("intensity", 0.0)
		_spawn_refl_quad("HarborRefl_Tavern", tz, _tavern_refl_mat)
	if not sz.is_empty():
		_sail_refl_mat = ShaderMaterial.new()
		_sail_refl_mat.shader = HARBOR_REFL_SHADER
		_sail_refl_mat.set_shader_parameter("primary_col", Color(1.0, 0.76, 0.40, 1.0))
		_sail_refl_mat.set_shader_parameter("accent_col", Color(0.86, 0.28, 0.18, 1.0))
		_sail_refl_mat.set_shader_parameter("has_sun_accent", 1.0)
		_sail_refl_mat.set_shader_parameter("intensity", 0.0)
		_spawn_refl_quad("HarborRefl_Sails", sz, _sail_refl_mat)
	var swl: Dictionary = hb.get("sw_lagoon", {})
	if not swl.is_empty() and _sail_refl_mat != null:
		_spawn_refl_quad("HarborRefl_MoonLagoon", swl, _sail_refl_mat)


func _spawn_refl_quad(qname: String, rect_d: Dictionary, smat: ShaderMaterial) -> void:
	var x0 := float(rect_d["x0"]); var x1 := float(rect_d["x1"])
	var z0 := float(rect_d["z0"]); var z1 := float(rect_d["z1"])
	var pm := PlaneMesh.new()
	pm.size = Vector2(x1 - x0, z1 - z0)
	var mi := MeshInstance3D.new()
	mi.name = qname
	mi.mesh = pm
	mi.material_override = smat
	mi.position = Vector3((x0 + x1) * 0.5, LayoutV4.SEA_Y + 0.04, (z0 + z1) * 0.5)
	BazaarMats.tag_mesh(mi, 650.0, false)
	add_child(mi)


func sync_night(night_f: float, sunset_f: float) -> void:
	var active := maxf(night_f, sunset_f * 0.85)
	var is_lit := active >= 0.12
	var t_int := (sunset_f * 0.82 + night_f * 1.15) if is_lit else 0.0
	var s_int := (sunset_f * 0.88 + night_f * 1.25) if is_lit else 0.0
	if _tavern_refl_mat != null:
		_tavern_refl_mat.set_shader_parameter("intensity", t_int)
	if _sail_refl_mat != null:
		_sail_refl_mat.set_shader_parameter("intensity", s_int)


func _build_unloading_platforms(mb: MeshLib) -> void:
	var yl := LayoutV4.DECK_Y_LOWER
	for u in LayoutV4.get_unloading_docks():
		var ux := float(u["x"])
		var uz := float(u["z"])
		var uy := float(u.get("y", yl))
		var side := str(u.get("side", "south"))
		if side == "south":
			# Southern quay unloading step flush down near boat gunwale!
			mb.begin("timber_dark")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(ux, uy - 0.16, uz + 1.8)), Vector3(5.6, 0.32, 3.8), 0.85)
			_add_col_box(_col_world, Vector3(5.6, 0.36, 3.8), Vector3(ux, uy - 0.16, uz + 1.8), Basis.IDENTITY)
			BazaarAssetKit.spawn_mesh(self, "prop_cargo_crates", Transform3D(Basis.IDENTITY, Vector3(ux - 1.6, uy, uz + 1.4)), 140.0, false, "UldCrates_" + str(u["id"]))
			BazaarAssetKit.spawn_mesh(self, "prop_fish_baskets", Transform3D(Basis.IDENTITY, Vector3(ux + 1.4, uy, uz + 1.6)), 140.0, false, "UldFish_" + str(u["id"]))
			continue
		var out_sign := -1.0 if side == "west" else 1.0
		var plat_x := ux + out_sign * 1.4
		mb.begin("timber_dark")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(plat_x, uy - 0.14, uz)), Vector3(4.2, 0.28, 5.2), 0.85)
		_add_col_box(_col_world, Vector3(4.2, 0.34, 5.2), Vector3(plat_x, uy - 0.14, uz), Basis.IDENTITY)
		for px in [plat_x - 1.7, plat_x + 1.7]:
			for pz in [uz - 2.1, uz + 2.1]:
				mb.box(Transform3D(Basis.IDENTITY, Vector3(px, uy - 2.2, pz)), Vector3(0.28, 4.2, 0.28))

		BazaarAssetKit.spawn_mesh(self, "prop_cargo_crates", Transform3D(Basis.IDENTITY, Vector3(plat_x, uy, uz + 1.2)), 140.0, false, "UldCrates_" + str(u["id"]))
		BazaarAssetKit.spawn_mesh(self, "prop_fish_baskets", Transform3D(Basis.IDENTITY, Vector3(plat_x + out_sign * 1.1, uy, uz - 0.3)), 140.0, false, "UldFish_" + str(u["id"]))


func _build_courtyard_surfaces(mb: MeshLib) -> void:
	for cy_v in LayoutV4.get_courtyards():
		var cy := cy_v as Dictionary
		var x0 := float(cy["x0"]); var x1 := float(cy["x1"])
		var z0 := float(cy["z0"]); var z1 := float(cy["z1"])
		var fy := float(cy.get("y", LayoutV4.deck_y_at_xz(Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5))))
		var kind := str(cy.get("kind", ""))
		if kind == "water_well_yard":
			mb.begin("timber_sea_plank")
			_emit_split_box_grid(mb, x0, x1, z0, 350.0, fy - 0.24, fy, 12.0, 15.0, 0.72)
			_emit_split_box_grid(mb, x0, x1, 363.0, z1, fy - 0.24, fy, 12.0, 6.0, 0.72)
			_emit_split_box_grid(mb, x0, 8.0, 350.0, 363.0, fy - 0.24, fy, 5.0, 13.0, 0.72)
			_emit_split_box_grid(mb, 19.0, x1, 350.0, 363.0, fy - 0.24, fy, 5.0, 13.0, 0.72)
			mb.begin("timber_dark")
			for gpos in [[13.5, 350.15, 11.2, 0.16], [13.5, 362.85, 11.2, 0.16], [8.15, 356.5, 0.16, 12.8], [18.85, 356.5, 0.16, 12.8]]:
				mb.box(Transform3D(Basis.IDENTITY, Vector3(float(gpos[0]), fy + 0.45, float(gpos[1]))), Vector3(float(gpos[2]), 0.90, float(gpos[3])))
				_add_col_box(_col_props, Vector3(float(gpos[2]) + 0.04, 0.95, float(gpos[3]) + 0.04), Vector3(float(gpos[0]), fy + 0.48, float(gpos[1])), Basis.IDENTITY)
		else:
			mb.begin("stone_plaza")
			_emit_split_box_grid(mb, x0, x1, z0, z1, fy - 0.24, fy, 16.0, 18.0, 0.72)


func _build_harbor_and_dock_boats() -> void:
	for u in LayoutV4.get_unloading_docks():
		var bx := float(u.get("boat_x", float(u["x"])))
		var bz := float(u.get("boat_z", float(u["z"])))
		var byaw := float(u.get("yaw", 0.0))
		var mi := BazaarAssetKit.spawn_mesh(self, "prop_wooden_fishing_boat", Transform3D(Basis(Vector3.UP, byaw), Vector3(bx, LayoutV4.SEA_Y - 0.06, bz)), 650.0, true, "UldBoat_" + str(u["id"]))
		if mi != null:
			_boats.append({"node": mi, "base_y": LayoutV4.SEA_Y - 0.06, "phase": bz * 0.2})
			BazaarAssetKit.spawn_mesh(mi, "prop_fish_baskets", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.52, -0.5)), 240.0, false, "BoatFishCargo")

	for hb in LayoutV4.get_harbor_boats():
		var bx := float(hb["x"])
		var bz := float(hb["z"])
		var byaw := float(hb["yaw"])
		var mname := "prop_sail_junk" if str(hb["kind"]) == "sail_junk" else "prop_wooden_fishing_boat"
		var mi := BazaarAssetKit.spawn_mesh(self, mname, Transform3D(Basis(Vector3.UP, byaw), Vector3(bx, LayoutV4.SEA_Y - 0.08, bz)), 950.0, true, "HarborBoat_" + str(hb["id"]))
		if mi != null:
			_boats.append({"node": mi, "base_y": LayoutV4.SEA_Y - 0.08, "phase": bz * 0.31})


func _build_stele(mb: MeshLib, pos: Vector3, yaw: float, label_text: String) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	mb.begin("stone_tide")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.25, 0.0)), Vector3(1.15, 0.50, 0.72), 0.7)
	mb.begin("stone_plinth")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.32, 0.0)), Vector3(0.84, 1.72, 0.32), 0.75)
	mb.begin("stone_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.26, 0.0)), Vector3(1.00, 0.24, 0.48), 0.75)
	_add_col_box(_col_props, Vector3(1.15, 2.35, 0.72), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.18, 0.0))).origin, xf.basis)

	var lbl := Label3D.new()
	lbl.text = label_text
	lbl.font_size = 28
	lbl.pixel_size = 0.0055
	lbl.modulate = Color("#2e261f")
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.36, -0.18))
	lbl.rotation.y = PI
	lbl.visibility_range_end = 70.0
	add_child(lbl)


func _emit_split_box_grid(mb: MeshLib, x0: float, x1: float, z0: float, z1: float, y_bot: float, y_top: float, step_x: float, step_z: float, uv_scale: float) -> void:
	var h := y_top - y_bot
	var ym := (y_top + y_bot) * 0.5
	var xc := x0
	while xc < x1 - 0.01:
		var xn := minf(x1, xc + step_x)
		var xm := (xc + xn) * 0.5
		var xw := xn - xc
		var zc := z0
		while zc < z1 - 0.01:
			var zn := minf(z1, zc + step_z)
			var zm := (zc + zn) * 0.5
			var zd := zn - zc
			mb.box(Transform3D(Basis.IDENTITY, Vector3(xm, ym, zm)), Vector3(xw, h, zd), uv_scale)
			zc = zn
		xc = xn


func _emit_sloped_slab(mb: MeshLib, a: Vector3, b: Vector3, width: float, top_mat: String, skirt_mat: String) -> void:
	var mid := (a + b) * 0.5
	var d := b - a
	var seg_len := d.length() + 0.18
	if seg_len < 0.2:
		return
	var flat_dir := Vector3(d.x, 0.0, d.z).normalized()
	if flat_dir.length_squared() < 0.01:
		flat_dir = Vector3.FORWARD
	var yaw := atan2(-flat_dir.x, -flat_dir.z)
	var pitch := asin(clampf(d.y / maxf(0.1, d.length()), -0.6, 0.6))
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)

	mb.begin(top_mat)
	mb.box(Transform3D(rot, mid + Vector3(0.0, -0.16, 0.0)), Vector3(width, 0.32, seg_len), 0.70)
	if skirt_mat != "":
		mb.begin(skirt_mat)
		mb.box(Transform3D(Basis(Vector3.UP, yaw), mid + Vector3(0.0, -1.20, 0.0)), Vector3(width + 0.2, 1.85, seg_len), 0.6)
	_add_col_box(_col_world, Vector3(width + 0.2, 0.42, seg_len), mid + Vector3(0.0, -0.20, 0.0), rot)


func _add_col_box(body: StaticBody3D, sz: Vector3, pos: Vector3, basis: Basis) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	cs.shape = bx
	cs.transform = Transform3D(basis, pos)
	body.add_child(cs)


func _build_rainbow_bridges(mb: MeshLib) -> void:
	for br_v in LayoutV4.get_rainbow_bridges():
		var br := br_v as Dictionary
		var sa: Array = br["start"]
		var ea: Array = br["end"]
		var p_start := Vector3(float(sa[0]), float(sa[1]), float(sa[2]))
		var p_end := Vector3(float(ea[0]), float(ea[1]), float(ea[2]))
		var w := float(br.get("width", 3.8))
		var apex_y := float(br.get("apex_y", 6.05))
		var base_max := maxf(p_start.y, p_end.y)
		var arch_lift := maxf(2.0, apex_y - base_max)
		var segs := 20
		# Bridge approach abutment piers safely at ends (keep channel soffit >= 7.5m completely open!)
		for end_pt in [p_start, p_end]:
			mb.begin("stone_tide")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(end_pt.x, (end_pt.y + LayoutV4.SEA_Y - 0.8) * 0.5, end_pt.z)), Vector3(w + 0.8, end_pt.y - (LayoutV4.SEA_Y - 0.8), 2.4), 0.72)
			_add_col_box(_col_world, Vector3(w + 0.8, 3.0, 2.4), Vector3(end_pt.x, end_pt.y - 1.5, end_pt.z), Basis.IDENTITY)
		for si in range(segs):
			var t0 := float(si) / float(segs)
			var t1 := float(si + 1) / float(segs)
			var q0 := p_start.lerp(p_end, t0)
			var q1 := p_start.lerp(p_end, t1)
			q0.y = lerpf(p_start.y, p_end.y, t0) + arch_lift * sin(t0 * PI)
			q1.y = lerpf(p_start.y, p_end.y, t1) + arch_lift * sin(t1 * PI)
			var mid := (q0 + q1) * 0.5
			var seg_v := q1 - q0
			var slen := seg_v.length() + 0.04
			var flat := Vector3(seg_v.x, 0.0, seg_v.z).normalized()
			var yaw := atan2(-flat.x, -flat.z)
			var pitch := asin(clampf(seg_v.y / maxf(0.05, seg_v.length()), -0.6, 0.6))
			var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
			# Walkable timber deck + arch beam rib underneath (flush top!)
			mb.begin("timber_sea_plank")
			mb.box(Transform3D(basis, mid - basis.y * 0.14), Vector3(w, 0.28, slen), 0.72)
			mb.begin("lacquer_red")
			mb.box(Transform3D(basis, mid - basis.y * 0.36), Vector3(w + 0.22, 0.20, slen), 0.80)
			_add_col_box(_col_world, Vector3(w, 0.28, slen), mid - basis.y * 0.14, basis)
			# 0.95m vermilion timber railings strictly on LAYER_CAMERA_IGNORE (_col_props)
			var side_v := basis.x * (w * 0.5 - 0.12)
			for sgn_v in [-1.0, 1.0]:
				var sgn := float(sgn_v)
				var rp := mid + side_v * sgn + basis.y * 0.48
				mb.begin("timber_dark")
				mb.box(Transform3D(basis, rp + basis.y * 0.36), Vector3(0.14, 0.12, slen), 0.85)
				if si % 2 == 0:
					mb.box(Transform3D(Basis(Vector3.UP, yaw), mid + side_v * sgn + Vector3(0.0, 0.52, 0.0)), Vector3(0.16, 1.04, 0.16), 0.85)
				_add_col_box(_col_props, Vector3(0.18, 0.95, slen), rp, basis)


func _emit_tiered_guardrails(mb: MeshLib) -> void:
	# 1. Hard 0.95m Guardrails (LAYER_CAMERA_IGNORE) on steep West Ridge drops > 1.5m (skipping staircase openings!)
	var yr := LayoutV4.DECK_Y_WEST_RIDGE
	_emit_hard_rail_segs(mb, Vector3(-163.6, yr, 156.0), Vector3(-163.6, yr, 198.0), true)
	_emit_hard_rail_segs(mb, Vector3(-163.6, yr, 214.0), Vector3(-163.6, yr, 260.0), true)
	_emit_hard_rail_segs(mb, Vector3(-64.4, yr, 156.0), Vector3(-64.4, yr, 196.0), true)
	_emit_hard_rail_segs(mb, Vector3(-64.4, yr, 212.0), Vector3(-64.4, yr, 234.0), true)
	_emit_hard_rail_segs(mb, Vector3(-64.4, yr, 248.0), Vector3(-64.4, yr, 260.0), true)
	_emit_hard_rail_segs(mb, Vector3(-164.0, yr, 259.6), Vector3(-138.0, yr, 259.6), false)
	_emit_hard_rail_segs(mb, Vector3(-120.0, yr, 259.6), Vector3(-98.0, yr, 259.6), false)
	_emit_hard_rail_segs(mb, Vector3(-80.0, yr, 259.6), Vector3(-64.0, yr, 259.6), false)
	# Outer breakwater hard rail facing deep ocean (-263.6, Z=325..554 & South=-106..-242, Z=553.5)
	var yl := LayoutV4.DECK_Y_LOWER
	_emit_hard_rail_segs(mb, Vector3(-263.5, yl, 326.0), Vector3(-263.5, yl, 390.0), true)
	_emit_hard_rail_segs(mb, Vector3(-261.5, yl, 456.0), Vector3(-261.5, yl, 553.5), true)
	_emit_hard_rail_segs(mb, Vector3(-242.0, yl, 553.6), Vector3(-106.0, yl, 553.6), false)

	# 2. Low 0.55m Stone Mooring Posts + Rope Bollards along reflection waterfronts (never blocking sightlines!)
	for seg in [
		[Vector3(-242.0, yl, 472.4), Vector3(-162.0, yl, 472.4)],
		[Vector3(-138.0, yl, 472.4), Vector3(-106.0, yl, 472.4)],
		[Vector3(-176.0, yl, 445.5), Vector3(-124.0, yl, 445.5)],
		[Vector3(-248.0, yl, 341.6), Vector3(-214.0, yl, 341.6)],
	]:
		var a: Vector3 = seg[0]; var b: Vector3 = seg[1]
		var dist := a.distance_to(b)
		var count := maxi(2, int(floor(dist / 4.5)))
		for pi in range(count + 1):
			var p := a.lerp(b, float(pi) / float(count))
			mb.begin("stone_tide")
			mb.box(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.27, 0.0)), Vector3(0.28, 0.55, 0.28), 0.8)
			_add_col_box(_col_props, Vector3(0.32, 0.58, 0.32), p + Vector3(0.0, 0.28, 0.0), Basis.IDENTITY)
		mb.begin("timber_dark")
		mb.box(Transform3D(Basis.IDENTITY, (a + b) * 0.5 + Vector3(0.0, 0.44, 0.0)), Vector3(dist if absf(b.x - a.x) > absf(b.z - a.z) else 0.08, 0.07, dist if absf(b.z - a.z) >= absf(b.x - a.x) else 0.08), 0.9)


func _emit_hard_rail_segs(mb: MeshLib, a: Vector3, b: Vector3, along_z: bool) -> void:
	var span := a.distance_to(b)
	if span < 0.8:
		return
	var mid := (a + b) * 0.5
	var sz := Vector3(0.16, 0.14, span) if along_z else Vector3(span, 0.14, 0.16)
	mb.begin("timber_dark")
	mb.box(Transform3D(Basis.IDENTITY, mid + Vector3(0.0, 0.90, 0.0)), sz, 0.85)
	mb.begin("stone_tide")
	mb.box(Transform3D(Basis.IDENTITY, mid + Vector3(0.0, 0.22, 0.0)), Vector3(0.26, 0.44, span) if along_z else Vector3(span, 0.44, 0.26), 0.72)
	var posts := maxi(2, int(ceil(span / 4.0)))
	mb.begin("timber_dark")
	for i in range(posts + 1):
		var p := a.lerp(b, float(i) / float(posts))
		mb.box(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.48, 0.0)), Vector3(0.18, 0.95, 0.18), 0.85)
	_add_col_box(_col_props, Vector3(0.24, 0.95, span) if along_z else Vector3(span, 0.95, 0.24), mid + Vector3(0.0, 0.475, 0.0), Basis.IDENTITY)


func _build_route_graph() -> void:
	_route_segments.clear()
	# East North-South Main Avenues (West -16.5, East 43.0, Far East 94.0)
	var z_nodes := [152.0, 178.0, 203.0, 224.0, 238.0, 260.0, 282.0, 314.0, 336.0, 354.0, 372.0, 396.0]
	for sx in [LayoutV4.WEST_ST_X, LayoutV4.EAST_ST_X]:
		for i in range(z_nodes.size() - 1):
			var z0 := float(z_nodes[i]); var z1 := float(z_nodes[i + 1])
			var p0 := Vector3(sx, LayoutV4.deck_y_at_xz(Vector2(sx, z0)), z0)
			var p1 := Vector3(sx, LayoutV4.deck_y_at_xz(Vector2(sx, z1)), z1)
			_route_segments.append({"a": p0, "b": p1, "from": p0, "to": p1, "kind": "street"})
	# Far East Ave & East Transition
	var p_fe0 := Vector3(94.0, 2.75, 154.0); var p_fe1 := Vector3(94.0, 1.75, 266.0)
	_route_segments.append({"a": p_fe0, "b": p_fe1, "from": p_fe0, "to": p_fe1, "kind": "street"})
	_route_segments.append({"a": Vector3(94.0, 1.75, 238.0), "b": Vector3(135.0, 1.75, 238.0), "from": Vector3(94.0, 1.75, 238.0), "to": Vector3(135.0, 1.75, 238.0), "kind": "alley"})
	# Cross Alleys
	for ca_v in LayoutV4.get_cross_alleys():
		var ca := ca_v as Dictionary
		var cz := (float(ca["z0"]) + float(ca["z1"])) * 0.5
		var yz := float(ca.get("y", LayoutV4.deck_y_at_xz(Vector2(0.0, cz))))
		var pw := Vector3(float(ca["x0"]) + 4.0, yz, cz)
		var pe := Vector3(float(ca["x1"]) - 4.0, yz, cz)
		_route_segments.append({"a": pw, "b": pe, "from": pw, "to": pe, "kind": "alley"})
	# West Ridge, Bamboo Garden, Food Hall & Moon Theater Promenade Links
	for link in [
		[Vector3(-114.0, 5.45, 150.0), Vector3(-114.0, 5.45, 262.0)],
		[Vector3(-114.0, 5.45, 260.0), Vector3(-114.0, 1.75, 282.0)],
		[Vector3(-64.0, 5.45, 204.0), Vector3(-54.0, 2.75, 204.0)],
		[Vector3(-64.0, 5.45, 241.0), Vector3(-54.0, 1.75, 241.0)],
		[Vector3(-195.0, 2.25, 150.0), Vector3(-195.0, 2.25, 205.0)],
		[Vector3(-195.0, 2.25, 205.0), Vector3(-162.0, 5.45, 205.0)],
		[Vector3(-195.0, 5.10, 256.0), Vector3(-195.0, 1.75, 282.0)],
		[Vector3(-195.0, 1.75, 282.0), Vector3(-195.0, 1.75, 336.0)],
		[Vector3(-254.0, 1.75, 334.0), Vector3(-254.0, 1.75, 456.0)],
		[Vector3(-254.0, 1.75, 404.0), Vector3(-150.0, 1.75, 428.0)],
		[Vector3(-150.0, 1.75, 428.0), Vector3(-150.0, 1.75, 464.0)],
		[Vector3(-254.0, 1.75, 463.0), Vector3(-114.0, 1.75, 456.0)],
		[Vector3(-114.0, 1.75, 384.0), Vector3(-54.0, 1.75, 384.0)],
	]:
		_route_segments.append({"a": link[0], "b": link[1], "from": link[0], "to": link[1], "kind": "street"})
	# Twin Rainbow Bridges -> Mori Island Entrances (-87, 464) & (-60, 461)!
	for br_v in LayoutV4.get_rainbow_bridges():
		var br := br_v as Dictionary
		var sa: Array = br["start"]
		var ea: Array = br["end"]
		var p_s := Vector3(float(sa[0]), float(sa[1]), float(sa[2]))
		var p_e := Vector3(float(ea[0]), float(ea[1]), float(ea[2]))
		var p_m := (p_s + p_e) * 0.5
		p_m.y = float(br.get("apex_y", 6.05))
		_route_segments.append({"a": p_s, "b": p_m, "from": p_s, "to": p_m, "kind": "bridge"})
		_route_segments.append({"a": p_m, "b": p_e, "from": p_m, "to": p_e, "kind": "bridge"})


func contains_walkway(p: Vector3) -> bool:
	if p.y < -1.8 or p.y > 18.0:
		return false
	if LayoutV4.contains_footprint(Vector2(p.x, p.z), 3.0):
		return true
	if p.x >= -46.0 and p.x <= 132.0 and p.z >= LayoutV4.Z_MIN - 8.0 and p.z <= LayoutV4.Z_MIN:
		return true
	return false


func contains_reclaimed_land(xz: Vector2) -> bool:
	return LayoutV4.contains_footprint(xz, 1.5)


func get_route_segments() -> Array[Dictionary]:
	return _route_segments


func get_dismount_notice() -> String:
	return _dismount_notice


func get_feihong_clearance() -> float:
	return 7.95


func qa_test_dismount_gate() -> Dictionary:
	return {
		"mode": "center_south_v5",
		"west_gate": Vector3(LayoutV4.WEST_ST_X, LayoutV4.DECK_Y_UPPER, LayoutV4.Z_MIN),
		"east_gate": Vector3(LayoutV4.EAST_ST_X, LayoutV4.DECK_Y_UPPER, LayoutV4.Z_MIN),
	}


func qa_clear_dismount_notice() -> void:
	_dismount_notice = ""
