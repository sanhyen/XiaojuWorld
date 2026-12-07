extends SceneTree
## Full-Map Live Road Obstruction Scanner (Phase 1 Read-Only Discovery)
## Placed under renewal/tools/ so it is NEVER packaged into XiaojuWorld.pck.
##
## Sweeps ALL rebuilt roads & sea_walk corridors across ALL road-bearing Cell_* clusters:
##   - Detector A: Live Physics cylinder sweep along centerline & carriageway lanes
##   - Detector B: Live MultiMeshInstance3D scan (including _B3_* non-foliage buckets)
##   - Detector C: Live standalone MeshInstance3D / Label3D scan + non-cell Renewal/Bay nodes
##
## Outputs:
##   D:/xiaojuWorld/renewal/work/release_20261124_v3/road_obstacles_baseline.json
##   D:/xiaojuWorld/renewal/work/release_20261124_v3/road_obstacles_baseline.txt

const SiteClear = preload("res://scripts/renewal/site_clear.gd")

const OUT_DIR := "D:/xiaojuWorld/renewal/work/release_20261124_v3/"
const STREAM_DIR := "res://assets/world/stream_precision160/"
const CELL_SIZE := 96.0
const WATCHDOG_SEC := 300.0

const IGNORE_COLLIDER_HINTS := [
	"terrain", "road", "supports_", "routesupports", "stationforecourtsupport",
	"renewalentrancesurfaces", "renewalstairsurfaces", "shallowriver", "nearshore",
	"islandterrain", "fairypark", "floatingislandsolids", "seatoriisolids",
	"palacesouthreturnbridge", "skyferrysolids", "coral_landscape", "bayterrain",
]

const GLOBAL_NONCELL_NAMES := [
	"RealityFixtures", "BayVehicles", "BayLife", "TravelPlay",
	"StationRebuild", "CoralLandscape", "IslandArchRebuild",
	"SkyExpansion", "SkyFerry", "SkyGlider", "SkyWhale",
	"SiteFixes", "FairyNaturePark", "RenewalSiteFixes",
]

var _done := false
var _out_tag := "after"
var _bldg_boxes: Array[Dictionary] = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			var t := a.substr(6).strip_edges()
			if not t.is_empty():
				_out_tag = t
	create_timer(WATCHDOG_SEC).timeout.connect(func() -> void:
		if not _done:
			push_error("AUDIT_ALL_ROAD_OBSTACLES watchdog timeout after %.0fs" % WATCHDOG_SEC)
			quit(3)
	)
	if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--offscreen"):
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_position(Vector2i(-6000, -6000))
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _v3(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() >= 3:
		var a := v as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


func _load_bldg_boxes() -> void:
	_bldg_boxes.clear()
	var f := FileAccess.open("res://data/renewal/buildings_0170.json", FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		for b in (parsed as Dictionary).get("buildings", []):
			if b is Dictionary:
				var bd := b as Dictionary
				var c: Array = bd.get("center", [0, 0, 0])
				_bldg_boxes.append({
					"id": str(bd.get("id", "")),
					"cx": float(c[0]),
					"cz": float(c[2]),
					"hx": float(bd.get("w", 0.0)) * 0.5 + 1.2,
					"hz": float(bd.get("d", 0.0)) * 0.5 + 1.2,
				})


func _in_bldg_footprint(x: float, z: float) -> String:
	for b in _bldg_boxes:
		if absf(x - float(b["cx"])) <= float(b["hx"]) and absf(z - float(b["cz"])) <= float(b["hz"]):
			return str(b["id"])
	return ""


func _ignore_collider(col: CollisionObject3D) -> bool:
	var n: Node = col
	for _i in range(4):
		if n == null:
			break
		var low := str(n.name).to_lower()
		for hint in IGNORE_COLLIDER_HINTS:
			if low.contains(hint):
				return true
		n = n.get_parent()
	return false


func _inspect_shape(col: CollisionObject3D, shape_idx: int) -> Dictionary:
	var owner_id: int = col.shape_find_owner(shape_idx)
	var owner_obj: Object = col.shape_owner_get_owner(owner_id)
	var lxf: Transform3D = col.shape_owner_get_transform(owner_id)
	var wxf: Transform3D = col.global_transform * lxf
	var shp: Shape3D = null
	var owner_name := str(col.name)
	if owner_obj is CollisionShape3D:
		var cs := owner_obj as CollisionShape3D
		shp = cs.shape
		owner_name = "%s/%s" % [str(col.name), str(cs.name)]
	elif col.shape_owner_get_shape_count(owner_id) > 0:
		shp = col.shape_owner_get_shape(owner_id, 0)
	var sclass := shp.get_class() if shp != null else "Unknown"
	var ssize := ""
	if shp is BoxShape3D:
		var bs := (shp as BoxShape3D).size
		var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
		ssize = "(%.2f,%.2f,%.2f)" % [bs.x * sc.x, bs.y * sc.y, bs.z * sc.z]
	elif shp is CylinderShape3D:
		var cy := shp as CylinderShape3D
		ssize = "r=%.2f,h=%.2f" % [cy.radius, cy.height]
	elif shp is CapsuleShape3D:
		var cp := shp as CapsuleShape3D
		ssize = "r=%.2f,h=%.2f" % [cp.radius, cp.height]
	elif shp is SphereShape3D:
		ssize = "r=%.2f" % (shp as SphereShape3D).radius
	elif shp is ConcavePolygonShape3D:
		ssize = "faces=%d" % ((shp as ConcavePolygonShape3D).get_faces().size() / 3)
	elif shp is ConvexPolygonShape3D:
		ssize = "pts=%d" % (shp as ConvexPolygonShape3D).points.size()
	return {
		"owner_name": owner_name,
		"shape_class": sclass,
		"shape_size": ssize,
		"shape_wpos": [snappedf(wxf.origin.x, 0.05), snappedf(wxf.origin.y, 0.05), snappedf(wxf.origin.z, 0.05)],
	}


func _node_is_ignored_visual(nm: String) -> bool:
	var low := nm.to_lower()
	return low.begins_with("terrain") or low.begins_with("road") or low.begins_with("water") \
		or low.begins_with("river") or low.begins_with("ocean") or low.begins_with("farstrata") \
		or low.begins_with("nearshore") or low.begins_with("shallowriver") \
		or low.contains("roadrebuild") or low.contains("roadart")


func _classify_mmi_item(mmi_name: String, is_b3_nonveg: bool, sz: Vector3, col: Color, wp: Vector3, dist_xz: float, hw: float, is_bridge: bool, cleaner: Node) -> String:
	if bool(cleaner.call("_is_lantern_instance", mmi_name, col, sz)):
		return "LANTERN_OR_GLOW"
	var low := mmi_name.to_lower()
	if not is_b3_nonveg and cleaner.call("_is_vegetation", mmi_name, col, sz):
		if SiteClear.is_tree_trunk(col, sz):
			return "VEG_TRUNK"
		return "VEG_FOLIAGE"
	if low.contains("_b3_metal_pole") or (maxf(sz.x, sz.z) <= 0.45 and sz.y >= 1.2):
		return "B3_POLE_OR_POST"
	if low.contains("_b3_roof") or low.contains("_roof"):
		return "B3_LOW_ROOF"
	if low.contains("_b3_"):
		var bidx := low.find("_b3_")
		return "B3_" + mmi_name.substr(bidx + 4).to_upper()
	if bool(cleaner.call("_is_boulder_or_rock", mmi_name, col, sz)):
		return "ROCK_OR_BLOCK"
	if SiteClear.is_bark_color(col):
		return "WOOD_PROP_OR_SIGN"
	if is_bridge and dist_xz >= hw - 0.5:
		return "BRIDGE_EDGE_ITEM"
	if not _in_bldg_footprint(wp.x, wp.z).is_empty():
		return "NEAR_BLDG_PROP"
	return "OTHER_MMI_PROP"


func _world_aabb(xf: Transform3D, aabb: AABB) -> AABB:
	var out := AABB()
	var first := true
	for dx in [0.0, aabb.size.x]:
		for dy in [0.0, aabb.size.y]:
			for dz in [0.0, aabb.size.z]:
				var p: Vector3 = xf * (aabb.position + Vector3(dx, dy, dz))
				if first:
					out = AABB(p, Vector3.ZERO)
					first = false
				else:
					out = out.expand(p)
	return out


func _run() -> void:
	var t_start := Time.get_ticks_msec()
	var main_ps := load("res://scenes/world/main.tscn") as PackedScene
	if main_ps == null:
		push_error("Failed to load res://scenes/world/main.tscn")
		quit(2)
		return
	var main_node: Node = main_ps.instantiate()
	root.add_child(main_node)
	await _wait_frames(3)
	if main_node.has_method("start_game"):
		main_node.call("start_game", false)

	var layer: Node = null
	for _w in range(200):
		await process_frame
		layer = main_node.find_child("RenewalLayer", true, false)
		if layer != null and layer.get("batch4_restyle") != null and layer.get("reality_cleaner") != null and layer.get("roads") != null and layer.get("stream") != null:
			break
	if layer == null:
		push_error("RenewalLayer not ready")
		quit(2)
		return

	var player: CharacterBody3D = layer.get("player") as CharacterBody3D
	var world: Node = layer.get("world") as Node
	var stream: Node = layer.get("stream") as Node
	var roads_node: Node = layer.get("roads") as Node
	var cleaner: Node = layer.get("reality_cleaner") as Node
	var hide_orig: Node = layer.get("hide_original") as Node
	var coral: Node = layer.get("coral_landscape") as Node
	var island_arch: Node = layer.get("island_arch_rebuild") as Node
	var surfaces: Node = layer.get("surfaces") as Node
	var sky_island: Node = layer.get("sky_island") as Node
	var batch4: Node = layer.get("batch4_restyle") as Node

	# Wait until initial world build finishes (player enabled or max 120 frames)
	for _i in range(120):
		if player != null and bool(player.get("enabled")) and (roads_node == null or bool(roads_node.get("built"))):
			break
		await process_frame
	await _wait_frames(10)

	if player != null:
		player.set_physics_process(false)
		player.velocity = Vector3.ZERO

	_load_bldg_boxes()
	if cleaner.has_method("_ensure_corridor_index"):
		cleaner.call("_ensure_corridor_index")

	# 1. Collect all road + sea_walk segments
	var corridors: Array = []
	var rebuilt_var: Variant = world.get_meta("rebuilt_road_corridors") if (world != null and world.has_meta("rebuilt_road_corridors")) else null
	if rebuilt_var is Array and not (rebuilt_var as Array).is_empty():
		for rr in (rebuilt_var as Array):
			if rr is Dictionary:
				var rd := rr as Dictionary
				corridors.append({
					"id": str(rd.get("id", "road")),
					"kind": str(rd.get("kind", "road")),
					"width": float(rd.get("width", 4.0)),
					"bridge": bool(rd.get("bridge", false)),
					"points": rd.get("points", []),
					"authored_y": true,
				})
	var spec: Variant = world.get("spec") if world != null else null
	var bay: Dictionary = spec.get("bay_layout") if (spec != null and spec.get("bay_layout") is Dictionary) else {}
	var sw_raw: Variant = bay.get("sea_walk", {})
	var sea_walk: Array = sw_raw.get("routes", []) if sw_raw is Dictionary else (sw_raw if sw_raw is Array else [])
	var sw_w: float = float(sw_raw.get("width", 4.6)) if sw_raw is Dictionary else 4.6
	for sw in sea_walk:
		if sw is Dictionary:
			var sd := sw as Dictionary
			corridors.append({
				"id": str(sd.get("name", sd.get("id", "sea_walk"))),
				"kind": "sea_walk",
				"width": float(sd.get("width", sw_w)),
				"bridge": true,
				"points": sd.get("points", []),
				"authored_y": true,
				"y_off": -2.4,
			})

	# 2. Discover all existing road-bearing cells & map physics segments per cell
	var existing_target_cells: Dictionary = {} # cname -> Vector2i(gx, gz)
	var cell_segments: Dictionary = {} # cname -> Array[Dictionary]
	var total_segments := 0
	for c_item in corridors:
		var pts_var: Variant = c_item["points"]
		var npts: int = pts_var.size() if (pts_var is Array or pts_var is PackedVector3Array) else 0
		var y_off: float = float(c_item.get("y_off", 0.0))
		for i in range(npts - 1):
			var a := _v3(pts_var[i]) + Vector3(0.0, y_off, 0.0)
			var b := _v3(pts_var[i + 1]) + Vector3(0.0, y_off, 0.0)
			var flat_len := Vector2(b.x - a.x, b.z - a.z).length()
			if flat_len < 0.05:
				continue
			total_segments += 1
			var seg := {
				"id": str(c_item["id"]),
				"kind": str(c_item["kind"]),
				"hw": float(c_item["width"]) * 0.5,
				"bridge": bool(c_item["bridge"]),
				"a": a,
				"b": b,
			}
			var steps := maxi(1, ceili(flat_len / 12.0))
			var touched_cells := {}
			for s in range(steps + 1):
				var p := a.lerp(b, float(s) / float(steps))
				var gx := floori(p.x / CELL_SIZE)
				var gz := floori(p.z / CELL_SIZE)
				var cname := "Cell_%d_%d" % [gx, gz]
				if touched_cells.has(cname):
					continue
				touched_cells[cname] = true
				if ResourceLoader.exists("%scell_%d_%d.scn" % [STREAM_DIR, gx, gz]):
					existing_target_cells[cname] = Vector2i(gx, gz)
					if not cell_segments.has(cname):
						cell_segments[cname] = []
					(cell_segments[cname] as Array).append(seg)

	# Group existing target cells into 2x2 spatial clusters
	var clusters: Dictionary = {} # Vector2i(bx, bz) -> Array[Dictionary]
	for cname in existing_target_cells.keys():
		var gxy: Vector2i = existing_target_cells[cname]
		var bk := Vector2i(floori(float(gxy.x) / 2.0), floori(float(gxy.y) / 2.0))
		if not clusters.has(bk):
			clusters[bk] = []
		(clusters[bk] as Array).append({"name": cname, "gx": gxy.x, "gz": gxy.y})

	var cluster_keys := clusters.keys()
	cluster_keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a.x < b.x) if a.x != b.x else (a.y < b.y)
	)

	print("SCAN_PLAN corridors=%d segments=%d target_cells=%d clusters=%d" % [
		corridors.size(), total_segments, existing_target_cells.size(), cluster_keys.size()
	])

	var audited_cells: Dictionary = {}
	var missed_cells: Array[String] = []
	var sweep_cylinder := CylinderShape3D.new()
	sweep_cylinder.radius = 0.34
	sweep_cylinder.height = 1.35

	var det_a_hits: Array[Dictionary] = []
	var det_a_dedup: Dictionary = {}
	var det_b_hits: Array[Dictionary] = []
	var det_c_hits: Array[Dictionary] = []
	var det_global_hits: Array[Dictionary] = []
	var tested_seg_keys: Dictionary = {}

	var space_state: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state

	# 3. Iterate every 2x2 cluster and run full cleanup + Detectors A/B/C
	for bk_idx in range(cluster_keys.size()):
		var bk: Vector2i = cluster_keys[bk_idx]
		var cl_list: Array = clusters[bk]
		var focus := Vector3((bk.x * 2 + 1) * CELL_SIZE, 6.0, (bk.y * 2 + 1) * CELL_SIZE)
		if player != null:
			player.global_position = focus + Vector3(0.0, 14.0, 0.0)
		var pings: Array[Vector3] = [focus]
		for item in cl_list:
			pings.append(Vector3((float(item["gx"]) + 0.5) * CELL_SIZE, 6.0, (float(item["gz"]) + 0.5) * CELL_SIZE))

		var all_loaded := false
		for round_i in range(70):
			if world != null and world.has_method("prepare_region"):
				world.call("prepare_region", focus, 155.0)
			if stream != null and stream.has_method("ready_near"):
				for pt in pings:
					stream.call("ready_near", pt, 155.0)
			await process_frame
			if round_i >= 4 and stream != null:
				all_loaded = true
				for item in cl_list:
					if stream.get_node_or_null(str(item["name"])) == null:
						all_loaded = false
						break
				if all_loaded:
					break

		# Flush all production cleanup & restyle passes synchronously in production order
		if hide_orig != null and hide_orig.has_method("flush_near_budgeted"):
			hide_orig.call("flush_near_budgeted", focus, 180.0, 40000)
			hide_orig.call("flush_near_budgeted", focus, 180.0, 40000)
		if coral != null and coral.has_method("_sync_cells"):
			coral.call("_sync_cells")
		if island_arch != null and island_arch.has_method("_sync_cells"):
			island_arch.call("_sync_cells")
		if surfaces != null and surfaces.has_method("clean_forest_island"):
			surfaces.call("clean_forest_island")
		if sky_island != null and sky_island.has_method("clean_coast_approach"):
			sky_island.call("clean_coast_approach")
		if batch4 != null and batch4.has_method("flush_pending_cells"):
			batch4.call("flush_pending_cells")
		if cleaner != null and cleaner.has_method("flush_now"):
			cleaner.call("flush_now", false)
		await process_frame
		await physics_frame

		# Audit target cells in this cluster PLUS any other newly loaded road-bearing resident cell
		var cells_to_check: Array[Node] = []
		for item in cl_list:
			var cname := str(item["name"])
			if audited_cells.has(cname):
				continue
			var cn: Node = stream.get_node_or_null(cname) if stream != null else null
			if cn != null:
				cells_to_check.append(cn)
			elif not missed_cells.has(cname):
				missed_cells.append(cname)
		if stream != null:
			for ch in stream.get_children():
				var cn_str := str(ch.name)
				if cn_str.begins_with("Cell_") and existing_target_cells.has(cn_str) and not audited_cells.has(cn_str):
					if not cells_to_check.has(ch):
						cells_to_check.append(ch)
						missed_cells.erase(cn_str)

		for cell in cells_to_check:
			var cname := str(cell.name)
			audited_cells[cname] = true

			# Detector A: Physics cylinder sweeps along road segments in this cell
			var segs: Array = cell_segments.get(cname, [])
			for seg in segs:
				var a: Vector3 = seg["a"]
				var b: Vector3 = seg["b"]
				var hw: float = float(seg["hw"])
				var rid: String = str(seg["id"])
				var is_br: bool = bool(seg["bridge"])
				var seg_uid := "%s|%.1f,%.1f->%.1f,%.1f" % [rid, a.x, a.z, b.x, b.z]
				if tested_seg_keys.has(seg_uid):
					continue
				tested_seg_keys[seg_uid] = true
				var d2 := Vector2(b.x - a.x, b.z - a.z)
				var slen := d2.length()
				if slen < 0.05:
					continue
				var dir2 := d2 / slen
				var right := Vector3(-dir2.y, 0.0, dir2.x)
				var lateral_offs: Array[float] = [0.0]
				if hw >= 1.4:
					var side_off := maxf(0.0, hw - 0.65)
					lateral_offs.append(-side_off)
					lateral_offs.append(side_off)
				var n_samp := maxi(1, int(ceil(slen / 2.0)))
				for s_i in range(n_samp + 1):
					var t := float(s_i) / float(n_samp)
					var p_c := a.lerp(b, t)
					for lat in lateral_offs:
						var sp := p_c + right * lat
						var qp := PhysicsShapeQueryParameters3D.new()
						qp.shape = sweep_cylinder
						qp.transform = Transform3D(Basis.IDENTITY, Vector3(sp.x, p_c.y + 0.96, sp.z))
						qp.collide_with_areas = false
						qp.collide_with_bodies = true
						if player != null:
							qp.exclude = [player.get_rid()]
						var cols: Array[Dictionary] = space_state.intersect_shape(qp, 24)
						for hit in cols:
							var col_obj: Variant = hit.get("collider")
							if not (col_obj is CollisionObject3D):
								continue
							var col := col_obj as CollisionObject3D
							if _ignore_collider(col):
								continue
							var s_idx := int(hit.get("shape", 0))
							var dkey := "%d|%d|%s" % [col.get_instance_id(), s_idx, rid]
							if det_a_dedup.has(dkey):
								continue
							det_a_dedup[dkey] = true
							var sinfo := _inspect_shape(col, s_idx)
							det_a_hits.append({
								"cell": cname,
								"road_id": rid,
								"is_bridge": is_br,
								"dist_xz": snappedf(absf(lat), 0.02),
								"lane": "center" if absf(lat) < 0.01 else "side",
								"hw": snappedf(hw, 0.02),
								"road_y": snappedf(p_c.y, 0.02),
								"sample_pos": [snappedf(sp.x, 0.1), snappedf(p_c.y, 0.1), snappedf(sp.z, 0.1)],
								"collider_name": str(col.name),
								"collider_parent": str(col.get_parent().name) if col.get_parent() != null else "",
								"owner_name": str(sinfo["owner_name"]),
								"shape_class": str(sinfo["shape_class"]),
								"shape_size": str(sinfo["shape_size"]),
								"shape_wpos": sinfo["shape_wpos"],
								"bldg_id": _in_bldg_footprint(sp.x, sp.z),
							})

			# Detector B: Visual MultiMeshInstance3D (INCLUDING _B3_* non-foliage buckets!)
			var mmis: Array = cell.find_children("*", "MultiMeshInstance3D", true, false)
			for n_mmi in mmis:
				var mmi := n_mmi as MultiMeshInstance3D
				if mmi == null or not cleaner.call("_samples_batch", mmi):
					continue
				var mname := str(mmi.name)
				if _node_is_ignored_visual(mname):
					continue
				var mm := mmi.multimesh
				var maabb := mm.mesh.get_aabb()
				var msz := maabb.size
				var mcenter := maabb.get_center()
				var buf: PackedFloat32Array = SiteClear.get_valid_buffer(mm)
				var gxf := mmi.global_transform
				var is_b3_nonveg := SiteClear.is_b3_non_foliage_name(mname)
				for idx in range(mm.instance_count):
					var lxf: Transform3D = SiteClear.get_instance_xf(mm, buf, idx)
					var wxf: Transform3D = gxf * lxf
					var wp: Vector3 = wxf * mcenter
					var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
					var sz := Vector3(msz.x * sc.x, msz.y * sc.y, msz.z * sc.z)
					if sz.x <= 0.02 and sz.y <= 0.02 and sz.z <= 0.02:
						continue
					if sz.y <= 0.18 and maxf(sz.x, sz.z) >= 2.5:
						continue
					var bot := wp.y - sz.y * 0.5
					var top := wp.y + sz.y * 0.5
					var corr: Variant = cleaner.call("query_corridor", wp, 2.0)
					if not (corr is Dictionary) or (corr as Dictionary).is_empty():
						continue
					var cd := corr as Dictionary
					var dist_xz := float(cd["dist_xz"])
					var hw := float(cd["hw"])
					var road_y := float(cd["road_y"])
					var is_br := bool(cd.get("elevated", false))
					var rad_xz := maxf(sz.x, sz.z) * 0.5
					if dist_xz - minf(rad_xz, 1.5) > hw - 0.05:
						continue
					if top < road_y + 0.14 or bot > road_y + 2.25:
						continue
					if is_br and dist_xz >= hw - 0.35:
						continue
					var col: Color = SiteClear.get_instance_col(mm, buf, idx)
					var cat := _classify_mmi_item(mname, is_b3_nonveg, sz, col, wp, dist_xz, hw, is_br, cleaner)
					det_b_hits.append({
						"cell": cname,
						"category": cat,
						"mmi_name": mname,
						"is_b3_nonveg": is_b3_nonveg,
						"road_id": str(cd["name"]),
						"is_bridge": is_br,
						"dist_xz": snappedf(dist_xz, 0.02),
						"hw": snappedf(hw, 0.02),
						"road_y": snappedf(road_y, 0.02),
						"wp": [snappedf(wp.x, 0.1), snappedf(wp.y, 0.1), snappedf(wp.z, 0.1)],
						"sz": [snappedf(sz.x, 0.05), snappedf(sz.y, 0.05), snappedf(sz.z, 0.05)],
						"bot": snappedf(bot, 0.05),
						"top": snappedf(top, 0.05),
						"col": col.to_html(false),
						"bldg_id": _in_bldg_footprint(wp.x, wp.z),
					})

			# Detector C: Standalone MeshInstance3D & Label3D inside Cell_*
			for n_mi in cell.find_children("*", "MeshInstance3D", true, false):
				var mi := n_mi as MeshInstance3D
				if mi == null or not mi.visible or mi.mesh == null:
					continue
				if mi.mesh is QuadMesh or mi.mesh is TextMesh:
					continue
				var nm := str(mi.name)
				if _node_is_ignored_visual(nm):
					continue
				var wa := _world_aabb(mi.global_transform, mi.mesh.get_aabb())
				if wa.size.x > 12.0 or wa.size.z > 12.0 or wa.size.length_squared() < 0.001:
					continue
				if wa.size.y <= 0.18 and maxf(wa.size.x, wa.size.z) >= 2.5:
					continue
				var wp := wa.get_center()
				var corr_c: Variant = cleaner.call("query_corridor", wp, 2.0)
				if not (corr_c is Dictionary) or (corr_c as Dictionary).is_empty():
					continue
				var cdc := corr_c as Dictionary
				var dist_xz := float(cdc["dist_xz"])
				var hw := float(cdc["hw"])
				var road_y := float(cdc["road_y"])
				var is_br := bool(cdc.get("elevated", false))
				var rad_xz := maxf(wa.size.x, wa.size.z) * 0.5
				if dist_xz - minf(rad_xz, 1.5) > hw - 0.05:
					continue
				if wa.end.y < road_y + 0.14 or wa.position.y > road_y + 2.25:
					continue
				if is_br and dist_xz >= hw - 0.35:
					continue
				det_c_hits.append({
					"cell": cname,
					"node_type": "MeshInstance3D",
					"node_name": nm,
					"parent_name": str(mi.get_parent().name) if mi.get_parent() != null else "",
					"road_id": str(cdc["name"]),
					"is_bridge": is_br,
					"dist_xz": snappedf(dist_xz, 0.02),
					"hw": snappedf(hw, 0.02),
					"road_y": snappedf(road_y, 0.02),
					"wp": [snappedf(wp.x, 0.1), snappedf(wp.y, 0.1), snappedf(wp.z, 0.1)],
					"sz": [snappedf(wa.size.x, 0.05), snappedf(wa.size.y, 0.05), snappedf(wa.size.z, 0.05)],
					"bot": snappedf(wa.position.y, 0.05),
					"top": snappedf(wa.end.y, 0.05),
					"bldg_id": _in_bldg_footprint(wp.x, wp.z),
				})
			for n_lbl in cell.find_children("*", "Label3D", true, false):
				var lbl := n_lbl as Label3D
				if lbl == null or not lbl.visible:
					continue
				var wp := lbl.global_position
				var corr_l: Variant = cleaner.call("query_corridor", wp, 1.0)
				if corr_l is Dictionary and not (corr_l as Dictionary).is_empty():
					var cdl := corr_l as Dictionary
					var road_y := float(cdl["road_y"])
					if float(cdl["dist_xz"]) <= float(cdl["hw"]) - 0.05 and wp.y >= road_y + 0.14 and wp.y <= road_y + 2.25:
						det_c_hits.append({
							"cell": cname,
							"node_type": "Label3D",
							"node_name": str(lbl.name),
							"text": lbl.text.substr(0, 32),
							"road_id": str(cdl["name"]),
							"is_bridge": bool(cdl.get("elevated", false)),
							"dist_xz": snappedf(float(cdl["dist_xz"]), 0.02),
							"hw": snappedf(float(cdl["hw"]), 0.02),
							"road_y": snappedf(road_y, 0.02),
							"wp": [snappedf(wp.x, 0.1), snappedf(wp.y, 0.1), snappedf(wp.z, 0.1)],
							"bldg_id": _in_bldg_footprint(wp.x, wp.z),
						})

	# 4. Global Non-Cell Scan (RealityFixtures, BayVehicles, BayLife, TravelPlay, Theme_*, StationRebuild, etc.)
	var noncell_roots: Array[Node] = []
	var seen_roots: Dictionary = {}
	for parent_n in [world, layer]:
		if parent_n == null:
			continue
		for ch in parent_n.get_children():
			var sname := str(ch.name)
			if sname.begins_with("Theme_") or GLOBAL_NONCELL_NAMES.has(sname):
				if not seen_roots.has(ch.get_instance_id()):
					seen_roots[ch.get_instance_id()] = true
					noncell_roots.append(ch)
	# Also check direct child cleaner._fixtures_root if RealityFixtures is child of RealityCleaner
	var rc_fix := cleaner.get_node_or_null("RealityFixtures")
	if rc_fix != null and not seen_roots.has(rc_fix.get_instance_id()):
		seen_roots[rc_fix.get_instance_id()] = true
		noncell_roots.append(rc_fix)

	for root_n in noncell_roots:
		var rname := str(root_n.name)
		for n_mi in root_n.find_children("*", "MeshInstance3D", true, false):
			var mi := n_mi as MeshInstance3D
			if mi == null or not mi.visible or mi.mesh == null or mi.mesh is QuadMesh or mi.mesh is TextMesh:
				continue
			if _node_is_ignored_visual(str(mi.name)):
				continue
			var wa := _world_aabb(mi.global_transform, mi.mesh.get_aabb())
			if wa.size.x > 12.0 or wa.size.z > 12.0 or wa.size.length_squared() < 0.001:
				continue
			if wa.size.y <= 0.18 and maxf(wa.size.x, wa.size.z) >= 2.5:
				continue
			var wp := wa.get_center()
			var corr_g: Variant = cleaner.call("query_corridor", wp, 2.0)
			if not (corr_g is Dictionary) or (corr_g as Dictionary).is_empty():
				continue
			var cdg := corr_g as Dictionary
			var dist_xz := float(cdg["dist_xz"])
			var hw := float(cdg["hw"])
			var road_y := float(cdg["road_y"])
			var is_br := bool(cdg.get("elevated", false))
			var rad_xz := maxf(wa.size.x, wa.size.z) * 0.5
			if dist_xz - minf(rad_xz, 1.5) > hw - 0.05:
				continue
			if wa.end.y < road_y + 0.14 or wa.position.y > road_y + 2.25:
				continue
			if is_br and dist_xz >= hw - 0.35:
				continue
			det_global_hits.append({
				"root": rname,
				"node_type": "MeshInstance3D",
				"node_name": str(mi.name),
				"parent_name": str(mi.get_parent().name) if mi.get_parent() != null else "",
				"road_id": str(cdg["name"]),
				"is_bridge": is_br,
				"dist_xz": snappedf(dist_xz, 0.02),
				"hw": snappedf(hw, 0.02),
				"road_y": snappedf(road_y, 0.02),
				"wp": [snappedf(wp.x, 0.1), snappedf(wp.y, 0.1), snappedf(wp.z, 0.1)],
				"sz": [snappedf(wa.size.x, 0.05), snappedf(wa.size.y, 0.05), snappedf(wa.size.z, 0.05)],
				"bot": snappedf(wa.position.y, 0.05),
				"top": snappedf(wa.end.y, 0.05),
				"bldg_id": _in_bldg_footprint(wp.x, wp.z),
			})
		for n_mmi in root_n.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi := n_mmi as MultiMeshInstance3D
			if mmi == null or not cleaner.call("_samples_batch", mmi):
				continue
			var mm := mmi.multimesh
			var maabb := mm.mesh.get_aabb()
			var msz := maabb.size
			var mcenter := maabb.get_center()
			var buf: PackedFloat32Array = SiteClear.get_valid_buffer(mm)
			var gxf := mmi.global_transform
			for idx in range(mm.instance_count):
				var lxf: Transform3D = SiteClear.get_instance_xf(mm, buf, idx)
				var wxf: Transform3D = gxf * lxf
				var wp: Vector3 = wxf * mcenter
				var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
				var sz := Vector3(msz.x * sc.x, msz.y * sc.y, msz.z * sc.z)
				if sz.y <= 0.18 and maxf(sz.x, sz.z) >= 2.5:
					continue
				var corr_gm: Variant = cleaner.call("query_corridor", wp, 2.0)
				if not (corr_gm is Dictionary) or (corr_gm as Dictionary).is_empty():
					continue
				var cdgm := corr_gm as Dictionary
				var dist_xz := float(cdgm["dist_xz"])
				var hw := float(cdgm["hw"])
				var road_y := float(cdgm["road_y"])
				var is_br := bool(cdgm.get("elevated", false))
				var bot := wp.y - sz.y * 0.5
				var top := wp.y + sz.y * 0.5
				var rad_xz := maxf(sz.x, sz.z) * 0.5
				if dist_xz - minf(rad_xz, 1.5) > hw - 0.05:
					continue
				if top < road_y + 0.14 or bot > road_y + 2.25:
					continue
				if is_br and dist_xz >= hw - 0.35:
					continue
				det_global_hits.append({
					"root": rname,
					"node_type": "MultiMeshInstance3D",
					"node_name": str(mmi.name),
					"road_id": str(cdgm["name"]),
					"is_bridge": is_br,
					"dist_xz": snappedf(dist_xz, 0.02),
					"hw": snappedf(hw, 0.02),
					"road_y": snappedf(road_y, 0.02),
					"wp": [snappedf(wp.x, 0.1), snappedf(wp.y, 0.1), snappedf(wp.z, 0.1)],
					"sz": [snappedf(sz.x, 0.05), snappedf(sz.y, 0.05), snappedf(sz.z, 0.05)],
					"bot": snappedf(bot, 0.05),
					"top": snappedf(top, 0.05),
					"bldg_id": _in_bldg_footprint(wp.x, wp.z),
				})

	var elapsed_sec := float(Time.get_ticks_msec() - t_start) / 1000.0
	var coverage_pct := (float(audited_cells.size()) / maxf(1.0, float(existing_target_cells.size()))) * 100.0

	var payload := {
		"elapsed_sec": snappedf(elapsed_sec, 0.1),
		"corridors_count": corridors.size(),
		"segments_count": total_segments,
		"target_cells_count": existing_target_cells.size(),
		"audited_cells_count": audited_cells.size(),
		"coverage_pct": snappedf(coverage_pct, 0.1),
		"missed_cells": missed_cells,
		"cleaner_stats": cleaner.get("stats") if cleaner != null else {},
		"counts": {
			"detector_a_physics": det_a_hits.size(),
			"detector_b_multimesh": det_b_hits.size(),
			"detector_c_cell_nodes": det_c_hits.size(),
			"detector_global_noncell": det_global_hits.size(),
		},
		"detector_a_physics": det_a_hits,
		"detector_b_multimesh": det_b_hits,
		"detector_c_cell_nodes": det_c_hits,
		"detector_global_noncell": det_global_hits,
	}

	DirAccess.make_dir_recursive_absolute(OUT_DIR.trim_suffix("/"))
	var out_json := OUT_DIR + "road_obstacles_" + _out_tag + ".json"
	var out_txt := OUT_DIR + "road_obstacles_" + _out_tag + ".txt"
	var jf := FileAccess.open(out_json, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(payload, "\t"))
		jf.close()

	var summary := _build_text_summary(payload)
	var tf := FileAccess.open(out_txt, FileAccess.WRITE)
	if tf != null:
		tf.store_string(summary)
		tf.close()

	_done = true
	print("AUDIT_ALL_ROAD_OBSTACLES_DONE tag=%s cells=%d/%d (%.1f%%) A=%d B=%d C=%d G=%d elapsed=%.1fs" % [
		_out_tag, audited_cells.size(), existing_target_cells.size(), coverage_pct,
		det_a_hits.size(), det_b_hits.size(), det_c_hits.size(), det_global_hits.size(), elapsed_sec
	])
	quit(0)


func _build_text_summary(p: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append("=== FULL-MAP ROAD OBSTACLE AUDIT (%s) ===" % _out_tag.to_upper())
	lines.append("elapsed=%.1fs corridors=%d segments=%d target_cells=%d audited_cells=%d coverage=%.1f%%" % [
		float(p["elapsed_sec"]), int(p["corridors_count"]), int(p["segments_count"]),
		int(p["target_cells_count"]), int(p["audited_cells_count"]), float(p["coverage_pct"])
	])
	if not (p["missed_cells"] as Array).is_empty():
		lines.append("MISSED_CELLS=" + str(p["missed_cells"]))
	lines.append("CLEANER_STATS=" + JSON.stringify(p["cleaner_stats"]))
	lines.append("COUNTS=" + JSON.stringify(p["counts"]))

	# Group Detector A by collider_parent / collider_name / owner prefix
	lines.append("\n--- [DETECTOR A] PHYSICS OBSTRUCTIONS (%d) ---" % (p["detector_a_physics"] as Array).size())
	var grp_a := {}
	var roads_a := {}
	for item in (p["detector_a_physics"] as Array):
		var d := item as Dictionary
		var key := "%s | %s | %s" % [str(d["collider_parent"]), str(d["collider_name"]), str(d["shape_class"])]
		if not grp_a.has(key):
			grp_a[key] = []
		(grp_a[key] as Array).append(d)
		var rk := str(d["road_id"])
		roads_a[rk] = int(roads_a.get(rk, 0)) + 1
	_append_grouped_section(lines, grp_a, roads_a)

	# Group Detector B by category
	lines.append("\n--- [DETECTOR B] MULTIMESH VISUAL OBSTRUCTIONS (%d) ---" % (p["detector_b_multimesh"] as Array).size())
	var grp_b := {}
	var roads_b := {}
	for item in (p["detector_b_multimesh"] as Array):
		var d := item as Dictionary
		var key := str(d["category"])
		if not grp_b.has(key):
			grp_b[key] = []
		(grp_b[key] as Array).append(d)
		var rk := str(d["road_id"])
		roads_b[rk] = int(roads_b.get(rk, 0)) + 1
	_append_grouped_section(lines, grp_b, roads_b)

	# Group Detector C
	lines.append("\n--- [DETECTOR C] STANDALONE CELL MESH/LABEL OBSTRUCTIONS (%d) ---" % (p["detector_c_cell_nodes"] as Array).size())
	var grp_c := {}
	var roads_c := {}
	for item in (p["detector_c_cell_nodes"] as Array):
		var d := item as Dictionary
		var key := "%s | %s | %s" % [str(d["node_type"]), str(d.get("parent_name", "")), str(d["node_name"])]
		if not grp_c.has(key):
			grp_c[key] = []
		(grp_c[key] as Array).append(d)
		var rk := str(d["road_id"])
		roads_c[rk] = int(roads_c.get(rk, 0)) + 1
	_append_grouped_section(lines, grp_c, roads_c)

	# Group Global non-cell
	lines.append("\n--- [DETECTOR GLOBAL] NON-CELL MODULE OBSTRUCTIONS (%d) ---" % (p["detector_global_noncell"] as Array).size())
	var grp_g := {}
	var roads_g := {}
	for item in (p["detector_global_noncell"] as Array):
		var d := item as Dictionary
		var key := "%s | %s | %s" % [str(d["root"]), str(d["node_type"]), str(d["node_name"])]
		if not grp_g.has(key):
			grp_g[key] = []
		(grp_g[key] as Array).append(d)
		var rk := str(d["road_id"])
		roads_g[rk] = int(roads_g.get(rk, 0)) + 1
	_append_grouped_section(lines, grp_g, roads_g)

	return "\n".join(lines) + "\n"


func _append_grouped_section(lines: Array[String], grp: Dictionary, roads_cnt: Dictionary) -> void:
	var keys := grp.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		return (grp[a] as Array).size() > (grp[b] as Array).size()
	)
	for k in keys:
		var arr: Array = grp[k]
		lines.append("  CATEGORY [%s] count=%d" % [str(k), arr.size()])
		for i in range(mini(15, arr.size())):
			lines.append("    #%d %s" % [i + 1, JSON.stringify(arr[i])])
	var rkeys := roads_cnt.keys()
	rkeys.sort_custom(func(a: Variant, b: Variant) -> bool:
		return int(roads_cnt[a]) > int(roads_cnt[b])
	)
	var top_r: Array[String] = []
	for i in range(mini(20, rkeys.size())):
		top_r.append("%s:%d" % [str(rkeys[i]), int(roads_cnt[rkeys[i]])])
	lines.append("  TOP_ROADS=" + ", ".join(top_r))
