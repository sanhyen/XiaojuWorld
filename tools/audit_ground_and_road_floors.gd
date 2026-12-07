extends SceneTree
## Full-Map Live Road & Terrain Underground Clip-Through Audit (Phase 1B Discovery — Read-Only)
## Placed under renewal/tools/ so it is NEVER packaged into XiaojuWorld.pck.
##
## Outputs:
##   D:/xiaojuWorld/renewal/work/release_20261124_v3/ground_floor_baseline.json
##   D:/xiaojuWorld/renewal/work/release_20261124_v3/ground_floor_baseline.txt

const STREAM_DIR := "res://assets/world/stream_precision160/"
const OUT_DIR := "D:/xiaojuWorld/renewal/work/release_20261124_v3/"
const CELL_SIZE := 96.0
const VIS_GRID_SIZE := 16.0
const WATCHDOG_SEC := 540.0

const F4_REGRESSION_POINTS := [
	{"src": "REGRESSION", "label": "Cell_2_2_a", "x": 210.0, "z": 210.0, "kind": "terrain", "ref_y": 0.30},
	{"src": "REGRESSION", "label": "Cell_2_2_b", "x": 234.0, "z": 210.0, "kind": "terrain", "ref_y": 0.20},
	{"src": "REGRESSION", "label": "Cell_3_-4", "x": 318.0, "z": -330.0, "kind": "terrain", "ref_y": 32.80},
	{"src": "REGRESSION", "label": "east_0_bank_a", "x": 294.0, "z": -198.0, "kind": "terrain", "ref_y": 15.60},
	{"src": "REGRESSION", "label": "east_0_bank_b", "x": 306.2, "z": -325.6, "kind": "river", "ref_y": 55.40},
	{"src": "REGRESSION", "label": "arts", "x": 159.5, "z": -25.6, "kind": "road", "road_id": "arts", "ref_y": 9.40},
	{"src": "REGRESSION", "label": "creative110_azure_view", "x": 186.9, "z": -66.9, "kind": "road", "road_id": "creative110_azure_view", "ref_y": 26.14},
	{"src": "REGRESSION", "label": "east_mountain", "x": 273.1, "z": -317.8, "kind": "road", "road_id": "east_mountain", "ref_y": 40.53},
	{"src": "REGRESSION", "label": "hamlet_loop", "x": -290.4, "z": 290.0, "kind": "road", "road_id": "hamlet_loop", "ref_y": 3.17},
	{"src": "REGRESSION", "label": "InterIslandBridge_4_a", "x": 458.5, "z": -486.0, "kind": "bridge", "ref_y": 112.15},
	{"src": "REGRESSION", "label": "InterIslandBridge_4_b", "x": 446.0, "z": -483.5, "kind": "bridge", "ref_y": 112.15},
]

var _done := false
var _out_tag := "after"
var _mesh_caches: Dictionary = {} # instance_id -> Dictionary

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			var t := a.substr(6).strip_edges()
			if not t.is_empty():
				_out_tag = t
	create_timer(WATCHDOG_SEC).timeout.connect(func() -> void:
		if not _done:
			push_error("AUDIT_GROUND_AND_ROAD_FLOORS watchdog timeout after %.0fs" % WATCHDOG_SEC)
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


func _classify_ground_mesh(mi: MeshInstance3D) -> String:
	var nm := str(mi.name)
	var low := nm.to_lower()
	var p := mi.get_parent()
	var pnm := str(p.name) if p != null else ""
	var plow := pnm.to_lower()
	if nm.begins_with("FarStrata_") or nm.begins_with("DistantIsland") or pnm == "DistantWorld":
		return "far"
	if nm.begins_with("Paving_") or pnm.begins_with("RoadRebuild"):
		return "road"
	if nm == "TravelRoutes":
		return "bridge"
	if nm.begins_with("ContinuousRibbon") or low.contains("shallowriverbed"):
		return "near"
	if nm.begins_with("TerrainPartition110_") or nm.begins_with("TerrainStrata_") or nm.begins_with("SiteFixMesh"):
		return "near"
	if low.contains("s1_fullislandlandform") or low.contains("s1_landform_terraced") or nm.begins_with("SeaBridge") \
		or nm.begins_with("CoastApproach") or nm.begins_with("CoastJoin") or nm == "GateApron" \
		or plow.contains("fairynaturepark") or low.contains("rockandtrail"):
		return "island_fairy"
	if plow.contains("skyislandart") or nm.begins_with("IslandArt") or nm.begins_with("WhaleGround") \
		or nm.begins_with("WhaleSky") or nm.begins_with("NorthMtnLaunch") or plow.contains("traversalsurfaces"):
		return "sky"
	if nm.begins_with("Coral") or nm.begins_with("Forest") or plow.contains("traversalsurfaces"):
		return "island_small"
	return ""


func _get_or_build_mesh_cache(mi: MeshInstance3D, cls: String) -> Dictionary:
	if mi == null or not is_instance_valid(mi) or not mi.is_visible_in_tree() or mi.mesh == null:
		return {}
	var mid := mi.get_instance_id()
	var mres_id := mi.mesh.get_instance_id()
	var xf := mi.global_transform
	if _mesh_caches.has(mid):
		var c: Dictionary = _mesh_caches[mid]
		if int(c["mres_id"]) == mres_id and (c["xf"] as Transform3D).is_equal_approx(xf):
			return c
	var faces := PackedVector3Array()
	# RoadRebuild Paving_* puts deck in surface 0 and hanging skirt in surface 1; query surface 0 only.
	if cls == "road" and mi.mesh is ArrayMesh and mi.mesh.get_surface_count() >= 1:
		var arr := (mi.mesh as ArrayMesh).surface_get_arrays(0)
		if not arr.is_empty():
			var sv: Variant = arr[Mesh.ARRAY_VERTEX]
			var si: Variant = arr[Mesh.ARRAY_INDEX]
			if sv is PackedVector3Array:
				var sverts := sv as PackedVector3Array
				if si is PackedInt32Array and not (si as PackedInt32Array).is_empty():
					var sidx := si as PackedInt32Array
					faces.resize(sidx.size())
					for fi in range(sidx.size()):
						faces[fi] = sverts[sidx[fi]]
				else:
					faces = sverts
	else:
		faces = mi.mesh.get_faces()
	if faces.is_empty():
		var empty_c := {"mres_id": mres_id, "xf": xf, "cls": cls, "name": str(mi.name), "empty": true}
		_mesh_caches[mid] = empty_c
		return empty_c
	var wverts := PackedVector3Array()
	wverts.resize(faces.size())
	var buckets: Dictionary = {} # Vector2i -> Array[int] (tri start indices in wverts)
	var minx := 1e9
	var maxx := -1e9
	var minz := 1e9
	var maxz := -1e9
	for t in range(0, faces.size() - 2, 3):
		var a := xf * faces[t]
		var b := xf * faces[t + 1]
		var cv := xf * faces[t + 2]
		wverts[t] = a
		wverts[t + 1] = b
		wverts[t + 2] = cv
		var tminx := minf(a.x, minf(b.x, cv.x))
		var tmaxx := maxf(a.x, maxf(b.x, cv.x))
		var tminz := minf(a.z, minf(b.z, cv.z))
		var tmaxz := maxf(a.z, maxf(b.z, cv.z))
		minx = minf(minx, tminx)
		maxx = maxf(maxx, tmaxx)
		minz = minf(minz, tminz)
		maxz = maxf(maxz, tmaxz)
		var gx0 := floori(tminx / VIS_GRID_SIZE)
		var gx1 := floori(tmaxx / VIS_GRID_SIZE)
		var gz0 := floori(tminz / VIS_GRID_SIZE)
		var gz1 := floori(tmaxz / VIS_GRID_SIZE)
		for gx in range(gx0, gx1 + 1):
			for gz in range(gz0, gz1 + 1):
				var bk := Vector2i(gx, gz)
				if not buckets.has(bk):
					buckets[bk] = PackedInt32Array()
				var arr: PackedInt32Array = buckets[bk]
				arr.append(t)
				buckets[bk] = arr
	var cache := {
		"mres_id": mres_id,
		"xf": xf,
		"cls": cls,
		"name": str(mi.name),
		"empty": false,
		"wverts": wverts,
		"buckets": buckets,
		"rect": Rect2(minx - 0.5, minz - 0.5, (maxx - minx) + 1.0, (maxz - minz) + 1.0),
	}
	_mesh_caches[mid] = cache
	return cache


func _collect_vis_meshes_near(world_node: Node, layer_node: Node, rect: Rect2, allow_classes: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for root_n in [world_node, layer_node]:
		if root_n == null:
			continue
		for ch in root_n.find_children("*", "MeshInstance3D", true, false):
			var mi := ch as MeshInstance3D
			if mi == null or not mi.is_visible_in_tree() or mi.mesh == null:
				continue
			var uid := mi.get_instance_id()
			if seen.has(uid):
				continue
			seen[uid] = true
			var cls := _classify_ground_mesh(mi)
			if cls.is_empty() or not allow_classes.has(cls):
				continue
			var cache := _get_or_build_mesh_cache(mi, cls)
			if cache.is_empty() or bool(cache.get("empty", true)):
				continue
			var mrect: Rect2 = cache["rect"]
			if mrect.intersects(rect):
				out.append(cache)
	return out


func _raycast_vis_caches(caches: Array[Dictionary], x: float, z: float, min_y: float, max_y: float, prefer_nearest: bool = false, target_y: float = 0.0) -> Dictionary:
	var bk := Vector2i(floori(x / VIS_GRID_SIZE), floori(z / VIS_GRID_SIZE))
	var found_hit := false
	var best_y := -1e9
	var best_err := 1e9
	var best_ny := 1.0
	var best_mesh := ""
	var best_cls := ""
	var p := Vector2(x, z)
	for c in caches:
		var rect: Rect2 = c["rect"]
		if not rect.has_point(p):
			continue
		var buckets: Dictionary = c["buckets"]
		if not buckets.has(bk):
			continue
		var tris: PackedInt32Array = buckets[bk]
		var wverts: PackedVector3Array = c["wverts"]
		for k in range(tris.size()):
			var ti := tris[k]
			var a := wverts[ti]
			var b := wverts[ti + 1]
			var cv := wverts[ti + 2]
			if x < minf(a.x, minf(b.x, cv.x)) - 0.01 or x > maxf(a.x, maxf(b.x, cv.x)) + 0.01:
				continue
			if z < minf(a.z, minf(b.z, cv.z)) - 0.01 or z > maxf(a.z, maxf(b.z, cv.z)) + 0.01:
				continue
			var v0x := b.x - a.x
			var v0z := b.z - a.z
			var v1x := cv.x - a.x
			var v1z := cv.z - a.z
			var denom := v0x * v1z - v0z * v1x
			if absf(denom) < 1e-6:
				continue
			var inv_d := 1.0 / denom
			var v2x := x - a.x
			var v2z := z - a.z
			var v := (v2x * v1z - v2z * v1x) * inv_d
			if v < -0.0008 or v > 1.0008:
				continue
			var w := (v0x * v2z - v0z * v2x) * inv_d
			if w < -0.0008 or (v + w) > 1.0008:
				continue
			var u := 1.0 - v - w
			var hy := u * a.y + v * b.y + w * cv.y
			if hy < min_y or hy > max_y:
				continue
			var err := absf(hy - target_y)
			var take := false
			if not found_hit:
				take = true
			elif prefer_nearest:
				if err < best_err - 1e-4 or (absf(err - best_err) <= 1e-4 and hy > best_y):
					take = true
			elif hy > best_y:
				take = true
			if take:
				var fn := (cv - a).cross(b - a)
				var fl := fn.length()
				var ny := absf(fn.y) / fl if fl > 1e-5 else 1.0
				found_hit = true
				best_y = hy
				best_err = err
				best_ny = ny
				best_mesh = str(c["name"])
				best_cls = str(c["cls"])
	if found_hit:
		return {"hit": true, "y": best_y, "ny": best_ny, "mesh": best_mesh, "cls": best_cls}
	return {"hit": false, "y": -9999.0, "ny": 0.0, "mesh": "", "cls": ""}


func _phys_down(space_state: PhysicsDirectSpaceState3D, exclude_rids: Array[RID], x: float, z: float, top_y: float, bot_y: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, top_y, z), Vector3(x, bot_y, z), 1, exclude_rids)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var hit := space_state.intersect_ray(q)
	if hit.is_empty():
		return {"hit": false, "y": -9999.0, "ny": 0.0, "collider": "", "parent": ""}
	var col_obj: Variant = hit.get("collider")
	var cname := str((col_obj as Node).name) if col_obj is Node else str(col_obj)
	var pname := str((col_obj as Node).get_parent().name) if (col_obj is Node and (col_obj as Node).get_parent() != null) else ""
	return {
		"hit": true,
		"y": (hit["position"] as Vector3).y,
		"ny": (hit["normal"] as Vector3).y,
		"collider": cname,
		"parent": pname,
	}


func _flush_cluster(focus: Vector3, radius: float, hide_orig: Node, coral: Node, island_arch: Node, surfaces: Node, sky_island: Node, rivers: Node, batch4: Node, cleaner: Node) -> void:
	if hide_orig != null and hide_orig.has_method("flush_near_budgeted"):
		hide_orig.call("flush_near_budgeted", focus, radius, 40000)
		hide_orig.call("flush_near_budgeted", focus, radius, 40000)
	if coral != null and coral.has_method("_sync_cells"):
		coral.call("_sync_cells")
	if island_arch != null and island_arch.has_method("_sync_cells"):
		island_arch.call("_sync_cells")
	if surfaces != null and surfaces.has_method("clean_forest_island"):
		surfaces.call("clean_forest_island")
	if sky_island != null and sky_island.has_method("clean_coast_approach"):
		sky_island.call("clean_coast_approach")
	if rivers != null and rivers.has_method("flush_pending"):
		rivers.call("flush_pending")
	if batch4 != null and batch4.has_method("flush_pending_cells"):
		batch4.call("flush_pending_cells")
	if cleaner != null and cleaner.has_method("flush_now"):
		cleaner.call("flush_now", false)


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
	var sky_exp: Node = layer.get("sky_expansion") as Node
	var rivers_node: Node = layer.get("rivers") as Node
	var travel_play: Node = layer.get("travel_play") as Node
	var fairy_park: Node = layer.get("fairy_nature_park") as Node
	var safety: Node = layer.get("safety") as Node
	var batch4: Node = layer.get("batch4_restyle") as Node

	for _i in range(140):
		if player != null and bool(player.get("enabled")) and (roads_node == null or bool(roads_node.get("built"))):
			break
		await process_frame
	await _wait_frames(8)

	if player != null:
		player.set_physics_process(false)
		player.velocity = Vector3.ZERO
	if safety != null:
		safety.set("enabled", false)

	var exclude_rids: Array[RID] = []
	if player != null:
		exclude_rids.append(player.get_rid())

	# 1. Gather all corridors (roads, sea_walk, surface_routes, travel_play bridges)
	var corridors: Array[Dictionary] = []
	var rebuilt_var: Variant = world.get_meta("rebuilt_road_corridors") if (world != null and world.has_meta("rebuilt_road_corridors")) else null
	if rebuilt_var is Array:
		for rr in (rebuilt_var as Array):
			if rr is Dictionary:
				var rd := rr as Dictionary
				corridors.append({
					"id": str(rd.get("id", "road")),
					"kind": "road_rebuilt",
					"width": float(rd.get("width", 4.0)),
					"bridge": bool(rd.get("bridge", false)),
					"points": rd.get("points", []),
					"y_off": 0.0,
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
				"y_off": -2.4,
			})
	if surfaces != null and surfaces.get("paths") is Array:
		for row_s in (surfaces.get("paths") as Array):
			if row_s is Dictionary:
				var srd := row_s as Dictionary
				if str(srd.get("kind", "")) == "legacy":
					continue
				corridors.append({
					"id": str(srd.get("label", srd.get("kind", "surface"))),
					"kind": "surface_" + str(srd.get("kind", "route")),
					"width": float(srd.get("width", 3.5)),
					"bridge": true,
					"points": srd.get("points", []),
					"y_off": 0.0,
				})
	if travel_play != null and travel_play.get("links") is Array:
		var tp_links: Array = travel_play.get("links")
		var bw := float(travel_play.get("BRIDGE_WIDTH")) if travel_play.get("BRIDGE_WIDTH") != null else 3.0
		for li in range(tp_links.size()):
			var pts_v: Variant = tp_links[li]
			corridors.append({
				"id": "InterIslandBridge_%d" % (li + 1),
				"kind": "travel_bridge",
				"width": bw,
				"bridge": true,
				"points": pts_v,
				"y_off": 0.0,
			})

	# Map road segments to grid cells
	var cell_road_segs: Dictionary = {} # cname -> Array[Dictionary]
	var road_cells: Dictionary = {}
	for corr in corridors:
		var pts_v: Variant = corr["points"]
		var npts: int = pts_v.size() if (pts_v is Array or pts_v is PackedVector3Array) else 0
		var y_off: float = float(corr["y_off"])
		for i in range(npts - 1):
			var a := _v3(pts_v[i]) + Vector3(0.0, y_off, 0.0)
			var b := _v3(pts_v[i + 1]) + Vector3(0.0, y_off, 0.0)
			var flat_len := Vector2(b.x - a.x, b.z - a.z).length()
			if flat_len < 0.05:
				continue
			var seg := {
				"id": str(corr["id"]),
				"kind": str(corr["kind"]),
				"hw": float(corr["width"]) * 0.5,
				"bridge": bool(corr["bridge"]),
				"a": a,
				"b": b,
			}
			var steps := maxi(1, ceili(flat_len / 12.0))
			var seen_c := {}
			for s in range(steps + 1):
				var p := a.lerp(b, float(s) / float(steps))
				var gx := floori(p.x / CELL_SIZE)
				var gz := floori(p.z / CELL_SIZE)
				var cname := "Cell_%d_%d" % [gx, gz]
				if seen_c.has(cname):
					continue
				seen_c[cname] = true
				road_cells[cname] = Vector2i(gx, gz)
				if not cell_road_segs.has(cname):
					cell_road_segs[cname] = []
				(cell_road_segs[cname] as Array).append(seg)

	# 2. Discover ALL existing stream cell_*.scn that contain land OR roads OR Fairy/Coral/Forest island
	var land_cells: Dictionary = {} # cname -> Vector2i
	for gx in range(-9, 9):
		for gz in range(-9, 9):
			var cname := "Cell_%d_%d" % [gx, gz]
			if not ResourceLoader.exists("%scell_%d_%d.scn" % [STREAM_DIR, gx, gz]):
				continue
			var has_content := road_cells.has(cname)
			var x0 := float(gx) * CELL_SIZE
			var z0 := float(gz) * CELL_SIZE
			if not has_content and world != null:
				for ix in range(6):
					for iz in range(6):
						var tx := x0 + (float(ix) + 0.5) * (CELL_SIZE / 6.0)
						var tz := z0 + (float(iz) + 0.5) * (CELL_SIZE / 6.0)
						if float(world.call("height_at", tx, tz)) > -2.30:
							has_content = true
							break
					if has_content:
						break
			if not has_content and fairy_park != null and fairy_park.has_method("sample_island_y"):
				for ix in range(4):
					for iz in range(4):
						var tx2 := x0 + (float(ix) + 0.5) * (CELL_SIZE / 4.0)
						var tz2 := z0 + (float(iz) + 0.5) * (CELL_SIZE / 4.0)
						if float(fairy_park.call("sample_island_y", tx2, tz2)) > -2.30:
							has_content = true
							break
					if has_content:
						break
			if has_content:
				land_cells[cname] = Vector2i(gx, gz)

	var clusters: Dictionary = {} # Vector2i(bx, bz) -> Array[Dictionary]
	for cname in land_cells.keys():
		var gxy: Vector2i = land_cells[cname]
		var bk := Vector2i(floori(float(gxy.x) / 2.0), floori(float(gxy.y) / 2.0))
		if not clusters.has(bk):
			clusters[bk] = []
		(clusters[bk] as Array).append({"name": cname, "gx": gxy.x, "gz": gxy.y})

	var cluster_keys := clusters.keys()
	cluster_keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a.x < b.x) if a.x != b.x else (a.y < b.y)
	)
	print("FLOOR_SCAN_PLAN corridors=%d land_cells=%d road_cells=%d clusters=%d" % [
		corridors.size(), land_cells.size(), road_cells.size(), cluster_keys.size()
	])

	var audited_cells: Dictionary = {}
	var missed_cells: Array[String] = []
	var road_anomalies: Array[Dictionary] = []
	var terrain_anomalies: Array[Dictionary] = []
	var tested_seg_uids: Dictionary = {}
	var road_samples_count := 0
	var terrain_samples_count := 0
	var seam_samples_count := 0

	# Backface collision inventory across all streamed cells (deduped by node path)
	var concave_seen: Dictionary = {}
	var concave_bf_false: Dictionary = {}
	var concave_bf_true: Dictionary = {}

	var space_state: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var near_classes: Array[String] = ["near", "road", "island_small"]
	var far_classes: Array[String] = ["far"]
	var road_only_classes: Array[String] = ["road"]
	var road_classes: Array[String] = ["road", "bridge", "sky", "island_small", "island_fairy"]

	# 3. Iterate every 2x2 land cluster
	for bk in cluster_keys:
		var cl_list: Array = clusters[bk]
		var focus := Vector3((float((bk as Vector2i).x) * 2.0 + 1.0) * CELL_SIZE, 6.0, (float((bk as Vector2i).y) * 2.0 + 1.0) * CELL_SIZE)
		if player != null:
			player.global_position = focus + Vector3(0.0, 20.0, 0.0)
		var pings: Array[Vector3] = [focus]
		for item in cl_list:
			pings.append(Vector3((float(item["gx"]) + 0.5) * CELL_SIZE, 6.0, (float(item["gz"]) + 0.5) * CELL_SIZE))

		for round_i in range(65):
			if world != null and world.has_method("prepare_region"):
				world.call("prepare_region", focus, 155.0)
			var ready_all := true
			if stream != null and stream.has_method("ready_near"):
				for pt in pings:
					if not bool(stream.call("ready_near", pt, 155.0)):
						ready_all = false
			await process_frame
			if round_i >= 3 and stream != null:
				var present := true
				for item in cl_list:
					if stream.get_node_or_null(str(item["name"])) == null:
						present = false
						break
				if present and ready_all:
					break

		_flush_cluster(focus, 180.0, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
		await process_frame
		await physics_frame

		var cl_rect := Rect2(float((bk as Vector2i).x) * 2.0 * CELL_SIZE - 24.0, float((bk as Vector2i).y) * 2.0 * CELL_SIZE - 24.0, CELL_SIZE * 2.0 + 48.0, CELL_SIZE * 2.0 + 48.0)
		var vis_near := _collect_vis_meshes_near(world, layer, cl_rect, near_classes)
		var vis_far := _collect_vis_meshes_near(world, layer, cl_rect, far_classes)
		var vis_road_only := _collect_vis_meshes_near(world, layer, cl_rect, road_only_classes)
		var vis_roads := _collect_vis_meshes_near(world, layer, cl_rect, road_classes)

		# Record ConcavePolygonShape3D backface_collision status on loaded cells
		if stream != null:
			for ch in stream.get_children():
				_scan_concave_inventory(ch, concave_seen, concave_bf_false, concave_bf_true)
		_scan_concave_inventory(world, concave_seen, concave_bf_false, concave_bf_true)

		for item in cl_list:
			var cname := str(item["name"])
			if audited_cells.has(cname):
				continue
			var cn: Node = stream.get_node_or_null(cname) if stream != null else null
			if cn == null:
				missed_cells.append(cname)
				continue
			audited_cells[cname] = true
			var gx := int(item["gx"])
			var gz := int(item["gz"])
			var cx0 := float(gx) * CELL_SIZE
			var cz0 := float(gz) * CELL_SIZE

			# --- F1: All roads/bridges intersecting this cell ---
			var segs: Array = cell_road_segs.get(cname, [])
			for seg in segs:
				var a: Vector3 = seg["a"]
				var b: Vector3 = seg["b"]
				var hw: float = float(seg["hw"])
				var rid: String = str(seg["id"])
				var rkind: String = str(seg["kind"])
				var is_br: bool = bool(seg["bridge"])
				var seg_uid := "%s|%s|%.1f,%.1f->%.1f,%.1f" % [rkind, rid, a.x, a.z, b.x, b.z]
				if tested_seg_uids.has(seg_uid):
					continue
				tested_seg_uids[seg_uid] = true
				var d2 := Vector2(b.x - a.x, b.z - a.z)
				var slen := d2.length()
				if slen < 0.05:
					continue
				var dir2 := d2 / slen
				var right := Vector3(-dir2.y, 0.0, dir2.x)
				var lateral_offs: Array[float] = [0.0]
				if hw >= 1.35:
					var loff := maxf(0.0, hw - 0.45)
					lateral_offs.append(-loff)
					lateral_offs.append(loff)
				var n_samp := maxi(1, int(ceil(slen / 2.5)))
				for s_i in range(n_samp + 1):
					var t := float(s_i) / float(n_samp)
					var pc := a.lerp(b, t)
					for lat in lateral_offs:
						var sp := pc + right * lat
						road_samples_count += 1
						var lane_str := "center" if absf(lat) < 0.01 else "side"
						var vis_y := pc.y
						var vis_src := rkind
						if rkind == "road_rebuilt":
							var vr_road := _raycast_vis_caches(vis_road_only, sp.x, sp.z, pc.y - 6.0, pc.y + 8.0, true, pc.y)
							if bool(vr_road["hit"]):
								vis_y = float(vr_road["y"])
								vis_src = str(vr_road["mesh"])
							elif roads_node != null and roads_node.has_method("sample_road_surface"):
								var sr: Dictionary = roads_node.call("sample_road_surface", sp.x, sp.z, [rid])
								if bool(sr.get("hit", false)):
									vis_y = float(sr["y"])
									vis_src = "RoadRebuild_sample"
						elif rkind == "travel_bridge":
							var vr_br := _raycast_vis_caches(vis_roads, sp.x, sp.z, pc.y - 2.0, pc.y + 0.55)
							if bool(vr_br["hit"]):
								vis_y = float(vr_br["y"])
								vis_src = str(vr_br["mesh"])
						else:
							var vr := _raycast_vis_caches(vis_roads, sp.x, sp.z, pc.y - 3.0, pc.y + 3.0)
							if bool(vr["hit"]):
								vis_y = float(vr["y"])
								vis_src = str(vr["mesh"])

						var ph := _phys_down(space_state, exclude_rids, sp.x, sp.z, vis_y + 1.8, vis_y - 16.0)
						if not bool(ph["hit"]) or float(ph["y"]) < vis_y - 1.0:
							road_anomalies.append({
								"kind": "ROAD_NO_FLOOR",
								"road_id": rid, "corridor_kind": rkind, "is_bridge": is_br, "cell": cname, "lane": lane_str,
								"x": snappedf(sp.x, 0.1), "z": snappedf(sp.z, 0.1),
								"vis_y": snappedf(vis_y, 0.02), "vis_src": vis_src,
								"phys_y": snappedf(float(ph["y"]), 0.02) if bool(ph["hit"]) else -9999.0,
								"diff": snappedf(vis_y - float(ph["y"]), 0.02) if bool(ph["hit"]) else 99.0,
								"norm_y": snappedf(float(ph["ny"]), 0.02),
								"collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
							})
						else:
							var py := float(ph["y"])
							var pny := float(ph["ny"])
							var diff := vis_y - py
							if diff > 0.14:
								road_anomalies.append({
									"kind": "ROAD_SINK_UNDER_VISUAL",
									"road_id": rid, "corridor_kind": rkind, "is_bridge": is_br, "cell": cname, "lane": lane_str,
									"x": snappedf(sp.x, 0.1), "z": snappedf(sp.z, 0.1),
									"vis_y": snappedf(vis_y, 0.02), "vis_src": vis_src,
									"phys_y": snappedf(py, 0.02), "diff": snappedf(diff, 0.02),
									"norm_y": snappedf(pny, 0.02),
									"collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
								})
							elif -diff > 0.30 and pny >= 0.55:
								road_anomalies.append({
									"kind": "ROAD_BURIED_UNDER_PHYSICS",
									"road_id": rid, "corridor_kind": rkind, "is_bridge": is_br, "cell": cname, "lane": lane_str,
									"x": snappedf(sp.x, 0.1), "z": snappedf(sp.z, 0.1),
									"vis_y": snappedf(vis_y, 0.02), "vis_src": vis_src,
									"phys_y": snappedf(py, 0.02), "diff": snappedf(diff, 0.02),
									"norm_y": snappedf(pny, 0.02),
									"collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
								})
							elif pny < 0.45 and lane_str == "center":
								road_anomalies.append({
									"kind": "ROAD_BAD_NORMAL",
									"road_id": rid, "corridor_kind": rkind, "is_bridge": is_br, "cell": cname, "lane": lane_str,
									"x": snappedf(sp.x, 0.1), "z": snappedf(sp.z, 0.1),
									"vis_y": snappedf(vis_y, 0.02), "vis_src": vis_src,
									"phys_y": snappedf(py, 0.02), "diff": snappedf(diff, 0.02),
									"norm_y": snappedf(pny, 0.02),
									"collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
								})

			# --- F2a: Mainland 12m interior grid + 96m cell boundary seams ---
			var sample_pts: Array[Dictionary] = []
			for ix in range(8):
				for iz in range(8):
					var px := cx0 + (float(ix) + 0.5) * 12.0
					var pz := cz0 + (float(iz) + 0.5) * 12.0
					var api_h := float(world.call("height_at", px, pz))
					if api_h > -2.25:
						sample_pts.append({"x": px, "z": pz, "api_y": api_h, "seam": false})
			for k in range(12):
				var off := (float(k) + 0.5) * 8.0
				for edge_pt in [
					Vector2(cx0 + 0.08, cz0 + off),
					Vector2(cx0 + CELL_SIZE - 0.08, cz0 + off),
					Vector2(cx0 + off, cz0 + 0.08),
					Vector2(cx0 + off, cz0 + CELL_SIZE - 0.08),
				]:
					var eh := float(world.call("height_at", edge_pt.x, edge_pt.y))
					if eh > -2.20:
						sample_pts.append({"x": edge_pt.x, "z": edge_pt.y, "api_y": eh, "seam": true})

			for pt in sample_pts:
				var sx := float(pt["x"])
				var sz := float(pt["z"])
				var api_y := float(pt["api_y"])
				var is_seam := bool(pt["seam"])
				terrain_samples_count += 1
				if is_seam:
					seam_samples_count += 1
				var max_v := api_y + 28.0
				var min_v := api_y - 16.0
				var vr_near := _raycast_vis_caches(vis_near, sx, sz, min_v, max_v)
				var vr_far := _raycast_vis_caches(vis_far, sx, sz, min_v, max_v)
				var vis_y := float(vr_near["y"]) if bool(vr_near["hit"]) else (float(vr_far["y"]) if bool(vr_far["hit"]) else -9999.0)
				var vis_mesh := str(vr_near["mesh"]) if bool(vr_near["hit"]) else (str(vr_far["mesh"]) if bool(vr_far["hit"]) else "")
				var far_y := float(vr_far["y"]) if bool(vr_far["hit"]) else -9999.0
				var top_probe := maxf(api_y, vis_y) + 14.0
				var ph := _phys_down(space_state, exclude_rids, sx, sz, top_probe, api_y - 25.0)
				var ph_hit := bool(ph["hit"])
				var py := float(ph["y"])
				var pny := float(ph["ny"])
				var region := "seam_96m" if is_seam else "mainland"

				# Also detect if FarStrata sits above near collider!
				var highest_vis := maxf(vis_y, far_y)
				var highest_mesh := str(vr_far["mesh"]) if (far_y > vis_y + 0.22 and bool(vr_far["hit"])) else vis_mesh

				if not ph_hit and (vis_y > -2.20 or api_y > -2.0):
					terrain_anomalies.append({
						"kind": "TERRAIN_SEAM_HOLE" if is_seam else "TERRAIN_NO_FLOOR",
						"region": region, "cell": cname, "is_seam": is_seam,
						"x": snappedf(sx, 0.1), "z": snappedf(sz, 0.1),
						"api_y": snappedf(api_y, 0.02), "vis_y": snappedf(highest_vis, 0.02), "vis_mesh": highest_mesh,
						"vis_near_y": snappedf(vis_y, 0.02), "vis_far_y": snappedf(far_y, 0.02),
						"phys_y": -9999.0, "vis_minus_phys": 99.0, "api_minus_phys": 99.0,
						"norm_y": 0.0, "collider": "", "collider_parent": "",
					})
				elif ph_hit:
					if pny < 0.0:
						terrain_anomalies.append({
							"kind": "TERRAIN_NEGATIVE_NORMAL",
							"region": region, "cell": cname, "is_seam": is_seam,
							"x": snappedf(sx, 0.1), "z": snappedf(sz, 0.1),
							"api_y": snappedf(api_y, 0.02), "vis_y": snappedf(highest_vis, 0.02), "vis_mesh": highest_mesh,
							"vis_near_y": snappedf(vis_y, 0.02), "vis_far_y": snappedf(far_y, 0.02),
							"phys_y": snappedf(py, 0.02), "vis_minus_phys": snappedf(highest_vis - py, 0.02) if highest_vis > -9000.0 else 0.0,
							"api_minus_phys": snappedf(api_y - py, 0.02), "norm_y": snappedf(pny, 0.03),
							"collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
						})
					elif highest_vis > -9000.0 and highest_vis - py > 0.22:
						terrain_anomalies.append({
							"kind": "TERRAIN_SEAM_HOLE" if is_seam else "TERRAIN_VIS_ABOVE_PHYS",
							"region": region, "cell": cname, "is_seam": is_seam,
							"x": snappedf(sx, 0.1), "z": snappedf(sz, 0.1),
							"api_y": snappedf(api_y, 0.02), "vis_y": snappedf(highest_vis, 0.02), "vis_mesh": highest_mesh,
							"vis_near_y": snappedf(vis_y, 0.02), "vis_far_y": snappedf(far_y, 0.02),
							"phys_y": snappedf(py, 0.02), "vis_minus_phys": snappedf(highest_vis - py, 0.02),
							"api_minus_phys": snappedf(api_y - py, 0.02), "norm_y": snappedf(pny, 0.03),
							"collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
						})
					elif api_y - py > 0.75:
						var rv_prof: Variant = rivers_node.call("profile", Vector2(sx, sz), false) if (rivers_node != null and rivers_node.has_method("profile")) else {}
						var in_riv := (rv_prof is Dictionary) and not (rv_prof as Dictionary).is_empty()
						var in_b01 := sx >= 265.0 and sx <= 305.0 and sz >= 235.0 and sz <= 258.0
						if not in_riv and not in_b01:
							terrain_anomalies.append({
								"kind": "TERRAIN_API_ABOVE_PHYS",
								"region": region, "cell": cname, "is_seam": is_seam,
								"x": snappedf(sx, 0.1), "z": snappedf(sz, 0.1),
								"api_y": snappedf(api_y, 0.02), "vis_y": snappedf(highest_vis, 0.02), "vis_mesh": highest_mesh,
								"vis_near_y": snappedf(vis_y, 0.02), "vis_far_y": snappedf(far_y, 0.02),
								"phys_y": snappedf(py, 0.02), "vis_minus_phys": snappedf(highest_vis - py, 0.02) if highest_vis > -9000.0 else 0.0,
								"api_minus_phys": snappedf(api_y - py, 0.02), "norm_y": snappedf(pny, 0.03),
								"collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
							})

	# 4. Special regions audit: Coral Island, Forest Island, Fairy Island, Sky Islands, and all 7 Rivers
	await _audit_special_regions(world, layer, stream, hide_orig, coral, island_arch, surfaces, sky_island, sky_exp, rivers_node, fairy_park, batch4, cleaner, space_state, exclude_rids, terrain_anomalies)

	# 5. Live CharacterBody3D Drop & Walk Reproduction on Worst Anomalies + Explicit Regressions (Detector F4)
	var drop_tests := await _run_f4_drop_tests(player, world, layer, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, roads_node, batch4, cleaner, space_state, exclude_rids, road_anomalies, terrain_anomalies)

	# Gather F3 metadata
	var p_props := {}
	if player != null:
		var cap_r := 0.0
		var cap_h := 0.0
		for ch in player.find_children("*", "CollisionShape3D", true, false):
			var cs := ch as CollisionShape3D
			if cs != null and cs.shape is CapsuleShape3D:
				cap_r = (cs.shape as CapsuleShape3D).radius
				cap_h = (cs.shape as CapsuleShape3D).height
		p_props = {
			"collision_layer": player.collision_layer,
			"collision_mask": player.collision_mask,
			"safe_margin": snappedf(player.safe_margin, 0.001),
			"floor_snap_length": snappedf(player.floor_snap_length, 0.01),
			"floor_max_angle_deg": snappedf(rad_to_deg(player.floor_max_angle), 0.1),
			"motion_mode": player.motion_mode,
			"capsule_radius": cap_r,
			"capsule_height": cap_h,
		}
	var far_cols := 0
	var dw := stream.get_node_or_null("DistantWorld") if stream != null else null
	if dw != null:
		far_cols = dw.find_children("*", "CollisionShape3D", true, false).size()

	var road_stats := {}
	if roads_node != null:
		var groups_v: Variant = roads_node.get("groups")
		var sup_chunks := 0
		var art_chunks := 0
		if groups_v is Array:
			for g in (groups_v as Array):
				if g is Dictionary:
					sup_chunks += (g.get("support_chunks", {}) as Dictionary).size()
					art_chunks += (g.get("art_chunks", {}) as Dictionary).size()
		road_stats = {
			"snap_baked": bool(roads_node.get("_snap_baked")),
			"seam_repairs_count": (roads_node.get("seam_repairs") as Array).size() if roads_node.get("seam_repairs") is Array else 0,
			"support_chunks": sup_chunks,
			"art_chunks": art_chunks,
			"repaired_paths_count": (roads_node.get("repaired_paths") as Array).size() if roads_node.get("repaired_paths") is Array else 0,
		}

	var elapsed_sec := float(Time.get_ticks_msec() - t_start) / 1000.0
	var payload := {
		"elapsed_sec": snappedf(elapsed_sec, 0.1),
		"land_cells_target": land_cells.size(),
		"audited_cells": audited_cells.size(),
		"missed_cells": missed_cells,
		"corridors_checked": corridors.size(),
		"road_samples": road_samples_count,
		"terrain_samples": terrain_samples_count,
		"seam_samples": seam_samples_count,
		"counts": {
			"road_anomalies": road_anomalies.size(),
			"terrain_anomalies": terrain_anomalies.size(),
			"f4_drop_tests": drop_tests.size(),
		},
		"road_stats": road_stats,
		"player_physics": p_props,
		"far_world_colliders": far_cols,
		"concave_backface_false": concave_bf_false,
		"concave_backface_true": concave_bf_true,
		"road_anomalies": road_anomalies,
		"terrain_anomalies": terrain_anomalies,
		"f4_drop_tests": drop_tests,
	}

	DirAccess.make_dir_recursive_absolute(OUT_DIR.trim_suffix("/"))
	var out_json := OUT_DIR + "ground_floor_" + _out_tag + ".json"
	var out_txt := OUT_DIR + "ground_floor_" + _out_tag + ".txt"
	var jf := FileAccess.open(out_json, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(payload, "\t"))
		jf.close()
	var tf := FileAccess.open(out_txt, FileAccess.WRITE)
	if tf != null:
		tf.store_string(_build_summary_text(payload))
		tf.close()

	_done = true
	print("AUDIT_GROUND_AND_ROAD_FLOORS_DONE tag=%s cells=%d/%d road_anom=%d terrain_anom=%d f4=%d elapsed=%.1fs" % [
		_out_tag, audited_cells.size(), land_cells.size(), road_anomalies.size(), terrain_anomalies.size(), drop_tests.size(), elapsed_sec
	])
	quit(0)


func _scan_concave_inventory(node: Node, seen: Dictionary, bf_false: Dictionary, bf_true: Dictionary) -> void:
	if node == null or not is_instance_valid(node):
		return
	for ch in node.find_children("*", "CollisionShape3D", true, false):
		var cs := ch as CollisionShape3D
		if cs == null or cs.disabled or not (cs.shape is ConcavePolygonShape3D):
			continue
		var iid := cs.get_instance_id()
		if seen.has(iid):
			continue
		seen[iid] = true
		var p := cs.get_parent()
		var pnm := str(p.name) if p != null else ""
		var gp := p.get_parent() if p != null else null
		var gpnm := str(gp.name) if gp != null else ""
		var tag := pnm
		if pnm.begins_with("_MeshInstance3D_"):
			tag = "_MeshInstance3D_*_col"
		elif pnm.begins_with("Support_"):
			tag = "RoadWalkingSupport/Support_*"
		elif pnm.begins_with("Seams_"):
			tag = "RoadVertexSeams/Seams_*"
		elif pnm.begins_with("StaticBody3D") or pnm.begins_with("@StaticBody3D"):
			if gpnm.begins_with("TerrainStrata") or gpnm.begins_with("TerrainPartition"):
				tag = gpnm.get_slice("_", 0)
			else:
				tag = "@StaticBody3D(in_%s)" % gpnm.get_slice("_", 0)
		elif pnm.begins_with("Terrain"):
			tag = pnm.get_slice("_", 0)
		elif pnm.is_empty():
			tag = "Unnamed_" + gpnm.get_slice("_", 0)
		var shp := cs.shape as ConcavePolygonShape3D
		if shp.backface_collision:
			bf_true[tag] = int(bf_true.get(tag, 0)) + 1
		else:
			bf_false[tag] = int(bf_false.get(tag, 0)) + 1


func _stream_and_flush_region(cp: Vector3, rad: float, world: Node, stream: Node, hide_orig: Node, coral: Node, island_arch: Node, surfaces: Node, sky_island: Node, rivers_node: Node, batch4: Node, cleaner: Node) -> void:
	for _r in range(25):
		if world != null and world.has_method("prepare_region"):
			world.call("prepare_region", cp, rad)
		var ok := true
		if stream != null and stream.has_method("ready_near"):
			ok = bool(stream.call("ready_near", cp, rad))
		await process_frame
		if _r >= 3 and ok:
			break
	_flush_cluster(cp, rad, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
	await process_frame
	await physics_frame


func _audit_special_regions(world: Node, layer: Node, stream: Node, hide_orig: Node, coral: Node, island_arch: Node, surfaces: Node, sky_island: Node, sky_exp: Node, rivers_node: Node, fairy_park: Node, batch4: Node, cleaner: Node, space_state: PhysicsDirectSpaceState3D, exclude_rids: Array[RID], terrain_anomalies: Array[Dictionary]) -> void:
	# 1) Coral Island (220..295, 405..490) — stream immediately before auditing so later islands don't unload it
	await _stream_and_flush_region(Vector3(265.0, 2.0, 445.0), 120.0, world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
	var coral_rect := Rect2(215, 400, 85, 95)
	var vc := _collect_vis_meshes_near(world, layer, coral_rect, ["near", "island_small", "road"])
	for x in range(224, 294, 6):
		for z in range(410, 486, 6):
			var api_y := float(world.call("height_at", float(x), float(z)))
			if api_y <= -2.25:
				continue
			var vr := _raycast_vis_caches(vc, float(x), float(z), -4.0, 14.0)
			var vis_y := float(vr["y"]) if bool(vr["hit"]) else api_y
			var ph := _phys_down(space_state, exclude_rids, float(x), float(z), maxf(vis_y, api_y) + 6.0, -6.0)
			_check_special_hit(terrain_anomalies, "coral_island", "Coral", float(x), float(z), api_y, vis_y, str(vr["mesh"]), ph)

	# 2) Forest Island (-110..5, 450..535) — stream immediately before auditing
	await _stream_and_flush_region(Vector3(-55.0, 4.0, 492.0), 120.0, world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
	var forest_rect := Rect2(-115, 445, 125, 95)
	var vf := _collect_vis_meshes_near(world, layer, forest_rect, ["near", "island_small", "road"])
	for x in range(-106, 2, 6):
		for z in range(454, 530, 6):
			var api_y := float(world.call("height_at", float(x), float(z)))
			if api_y <= -2.25:
				continue
			var vr := _raycast_vis_caches(vf, float(x), float(z), -4.0, 18.0)
			var vis_y := float(vr["y"]) if bool(vr["hit"]) else api_y
			var ph := _phys_down(space_state, exclude_rids, float(x), float(z), maxf(vis_y, api_y) + 6.0, -6.0)
			_check_special_hit(terrain_anomalies, "forest_island", "Forest", float(x), float(z), api_y, vis_y, str(vr["mesh"]), ph)

	# 3) Fairy Island (S1_FullIslandLandform & FairyNaturePark) (-955..-585, 140..465)
	await _stream_and_flush_region(Vector3(-770.0, 10.0, 300.0), 220.0, world, stream, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
	var fairy_rect := Rect2(-965, 135, 390, 340)
	var vs1 := _collect_vis_meshes_near(world, layer, fairy_rect, ["island_fairy"])
	var has_s1_fn := fairy_park != null and fairy_park.has_method("sample_island_y")
	for x in range(-950, -585, 10):
		for z in range(145, 460, 10):
			var sy := float(fairy_park.call("sample_island_y", float(x), float(z))) if has_s1_fn else -99.0
			var vr := _raycast_vis_caches(vs1, float(x), float(z), -4.0, 68.0)
			var vis_y := float(vr["y"]) if bool(vr["hit"]) else sy
			if sy <= -2.20 and (not bool(vr["hit"]) or vis_y <= -2.20):
				continue
			var ref_y := maxf(sy, vis_y)
			var ph := _phys_down(space_state, exclude_rids, float(x), float(z), ref_y + 10.0, -6.0)
			_check_special_hit(terrain_anomalies, "fairy_island", "FairyIsland", float(x), float(z), ref_y, vis_y, str(vr["mesh"]), ph)

	# 4) Sky Islands (SkyExpansion major islands & satellites)
	if sky_exp != null and sky_exp.get("islands") is Array:
		var sky_all_meshes := _collect_vis_meshes_near(world, layer, Rect2(-1050, -760, 1800, 1500), ["sky"])
		for isl in (sky_exp.get("islands") as Array):
			if not (isl is Dictionary):
				continue
			var id_s := str((isl as Dictionary).get("id", "sky"))
			var p: Vector3 = (isl as Dictionary).get("p", Vector3.ZERO)
			var rv: Vector2 = (isl as Dictionary).get("r", Vector2(10, 10))
			for gx in range(-2, 3):
				for gz in range(-2, 3):
					var u := Vector2(float(gx) * 0.35, float(gz) * 0.35)
					if u.length() > 0.85:
						u = u.normalized() * 0.84
					var px := p.x + u.x * rv.x
					var pz := p.z + u.y * rv.y
					var vr := _raycast_vis_caches(sky_all_meshes, px, pz, p.y - 4.0, p.y + 4.0)
					var vis_y := float(vr["y"]) if bool(vr["hit"]) else p.y
					var ph := _phys_down(space_state, exclude_rids, px, pz, p.y + 4.0, p.y - 12.0)
					_check_special_hit(terrain_anomalies, "sky_" + id_s, "SkyIsland", px, pz, p.y, vis_y, str(vr["mesh"]), ph)

	# 5) All 7 Shallow Rivers + Banks (centerline, ±half, ±(half+0.7), ±(half+1.5))
	if rivers_node != null and rivers_node.get("channels") is Array:
		var r_rect := Rect2(-600, -600, 1400, 1400)
		var vr_all := _collect_vis_meshes_near(world, layer, r_rect, ["near", "road"])
		for ch in (rivers_node.get("channels") as Array):
			if not (ch is Dictionary):
				continue
			var chd := ch as Dictionary
			var a: Vector3 = chd["a"]
			var b: Vector3 = chd["b"]
			var half: float = float(chd["half"])
			var dir2 := Vector2(b.x - a.x, b.z - a.z).normalized()
			var side2 := Vector2(-dir2.y, dir2.x)
			var steps := maxi(2, ceili(a.distance_to(b) / 8.0))
			for s_i in range(steps + 1):
				var mid := a.lerp(b, float(s_i) / float(steps))
				var lat_list: Array[float] = [0.0, -half, half, -(half + 0.7), (half + 0.7), -(half + 1.5), (half + 1.5)]
				for lat in lat_list:
					var px: float = mid.x + side2.x * lat
					var pz: float = mid.z + side2.y * lat
					var prof: Dictionary = rivers_node.call("profile", Vector2(px, pz), false) if rivers_node.has_method("profile") else {}
					var bed_y := float(prof.get("bed", mid.y - 0.6))
					var vr := _raycast_vis_caches(vr_all, px, pz, bed_y - 16.0, bed_y + 24.0)
					var vis_y := float(vr["y"]) if bool(vr["hit"]) else bed_y
					var ph := _phys_down(space_state, exclude_rids, px, pz, maxf(vis_y, bed_y) + 14.0, bed_y - 20.0)
					if not bool(ph["hit"]) or float(ph["y"]) < bed_y - 0.65:
						terrain_anomalies.append({
							"kind": "RIVER_BANK_HOLE",
							"region": "river", "cell": str(chd.get("key", "river")), "is_seam": false,
							"x": snappedf(px, 0.1), "z": snappedf(pz, 0.1),
							"api_y": snappedf(bed_y, 0.02), "vis_y": snappedf(vis_y, 0.02), "vis_mesh": str(vr["mesh"]),
							"vis_near_y": snappedf(vis_y, 0.02), "vis_far_y": -9999.0,
							"phys_y": snappedf(float(ph["y"]), 0.02) if bool(ph["hit"]) else -9999.0,
							"vis_minus_phys": snappedf(vis_y - float(ph["y"]), 0.02) if bool(ph["hit"]) else 99.0,
							"api_minus_phys": snappedf(bed_y - float(ph["y"]), 0.02) if bool(ph["hit"]) else 99.0,
							"norm_y": snappedf(float(ph["ny"]), 0.03),
							"collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
						})
					elif bool(vr["hit"]) and vis_y - float(ph["y"]) > 0.28:
						terrain_anomalies.append({
							"kind": "TERRAIN_VIS_ABOVE_PHYS",
							"region": "river", "cell": str(chd.get("key", "river")), "is_seam": false,
							"x": snappedf(px, 0.1), "z": snappedf(pz, 0.1),
							"api_y": snappedf(bed_y, 0.02), "vis_y": snappedf(vis_y, 0.02), "vis_mesh": str(vr["mesh"]),
							"vis_near_y": snappedf(vis_y, 0.02), "vis_far_y": -9999.0,
							"phys_y": snappedf(float(ph["y"]), 0.02),
							"vis_minus_phys": snappedf(vis_y - float(ph["y"]), 0.02),
							"api_minus_phys": snappedf(bed_y - float(ph["y"]), 0.02),
							"norm_y": snappedf(float(ph["ny"]), 0.03),
							"collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
						})


func _check_special_hit(out: Array[Dictionary], region: String, cell: String, x: float, z: float, ref_y: float, vis_y: float, vis_mesh: String, ph: Dictionary) -> void:
	var ph_hit := bool(ph["hit"])
	var py := float(ph["y"])
	var pny := float(ph["ny"])
	if not ph_hit:
		out.append({
			"kind": "TERRAIN_NO_FLOOR", "region": region, "cell": cell, "is_seam": false,
			"x": snappedf(x, 0.1), "z": snappedf(z, 0.1),
			"api_y": snappedf(ref_y, 0.02), "vis_y": snappedf(vis_y, 0.02), "vis_mesh": vis_mesh,
			"vis_near_y": snappedf(vis_y, 0.02), "vis_far_y": -9999.0,
			"phys_y": -9999.0, "vis_minus_phys": 99.0, "api_minus_phys": 99.0,
			"norm_y": 0.0, "collider": "", "collider_parent": "",
		})
	elif vis_y - py > 0.25:
		out.append({
			"kind": "TERRAIN_VIS_ABOVE_PHYS", "region": region, "cell": cell, "is_seam": false,
			"x": snappedf(x, 0.1), "z": snappedf(z, 0.1),
			"api_y": snappedf(ref_y, 0.02), "vis_y": snappedf(vis_y, 0.02), "vis_mesh": vis_mesh,
			"vis_near_y": snappedf(vis_y, 0.02), "vis_far_y": -9999.0,
			"phys_y": snappedf(py, 0.02), "vis_minus_phys": snappedf(vis_y - py, 0.02),
			"api_minus_phys": snappedf(ref_y - py, 0.02),
			"norm_y": snappedf(pny, 0.03), "collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
		})
	elif pny < 0.0:
		out.append({
			"kind": "TERRAIN_NEGATIVE_NORMAL", "region": region, "cell": cell, "is_seam": false,
			"x": snappedf(x, 0.1), "z": snappedf(z, 0.1),
			"api_y": snappedf(ref_y, 0.02), "vis_y": snappedf(vis_y, 0.02), "vis_mesh": vis_mesh,
			"vis_near_y": snappedf(vis_y, 0.02), "vis_far_y": -9999.0,
			"phys_y": snappedf(py, 0.02), "vis_minus_phys": snappedf(vis_y - py, 0.02),
			"api_minus_phys": snappedf(ref_y - py, 0.02),
			"norm_y": snappedf(pny, 0.03), "collider": str(ph["collider"]), "collider_parent": str(ph["parent"]),
		})


func _measure_regression_vis_y(item: Dictionary, world: Node, layer: Node, roads_node: Node) -> float:
	var x := float(item["x"])
	var z := float(item["z"])
	var ref_y := float(item.get("ref_y", 0.0))
	var kind := str(item.get("kind", "terrain"))
	var rect := Rect2(x - 16.0, z - 16.0, 32.0, 32.0)
	if kind == "road":
		var vis_r := _collect_vis_meshes_near(world, layer, rect, ["road"])
		var vr_r := _raycast_vis_caches(vis_r, x, z, ref_y - 8.0, ref_y + 8.0, true, ref_y)
		if bool(vr_r["hit"]):
			return float(vr_r["y"])
		var rid := str(item.get("road_id", ""))
		if roads_node != null and roads_node.has_method("sample_road_surface"):
			var sr: Dictionary = roads_node.call("sample_road_surface", x, z, [rid] if not rid.is_empty() else [])
			if bool(sr.get("hit", false)):
				return float(sr["y"])
		return ref_y
	if kind == "bridge":
		var vis_b := _collect_vis_meshes_near(world, layer, rect, ["bridge"])
		var vr_b := _raycast_vis_caches(vis_b, x, z, ref_y - 2.0, ref_y + 0.55)
		if bool(vr_b["hit"]):
			return float(vr_b["y"])
		return ref_y
	var api_y := float(world.call("height_at", x, z)) if world != null else ref_y
	var vis_n := _collect_vis_meshes_near(world, layer, rect, ["near", "road", "island_small"])
	var vr_n := _raycast_vis_caches(vis_n, x, z, minf(api_y, ref_y) - 16.0, maxf(api_y, ref_y) + 28.0)
	if bool(vr_n["hit"]):
		return float(vr_n["y"])
	if api_y > -2.5:
		return api_y
	return ref_y


func _run_f4_drop_tests(player: CharacterBody3D, world: Node, layer: Node, stream: Node, hide_orig: Node, coral: Node, island_arch: Node, surfaces: Node, sky_island: Node, rivers_node: Node, roads_node: Node, batch4: Node, cleaner: Node, _space: PhysicsDirectSpaceState3D, _ex: Array[RID], road_anom: Array[Dictionary], terr_anom: Array[Dictionary]) -> Array[Dictionary]:
	if player == null:
		return []
	var chosen: Array[Dictionary] = []
	for rp in F4_REGRESSION_POINTS:
		var reg := (rp as Dictionary).duplicate()
		reg["is_regression"] = true
		chosen.append(reg)

	# Collect candidates prioritizing NO_FLOOR then largest vis_minus_phys across distinct regions/roads
	var pool: Array[Dictionary] = []
	for a in road_anom:
		pool.append({"src": "road_" + str(a["kind"]), "label": str(a["road_id"]), "x": float(a["x"]), "z": float(a["z"]), "vis_y": float(a["vis_y"]), "score": 100.0 + float(a["diff"]) if a["kind"] == "ROAD_NO_FLOOR" else float(a["diff"]), "is_regression": false})
	for a in terr_anom:
		if a["kind"] in ["TERRAIN_NO_FLOOR", "TERRAIN_SEAM_HOLE", "TERRAIN_VIS_ABOVE_PHYS", "RIVER_BANK_HOLE", "TERRAIN_NEGATIVE_NORMAL"]:
			pool.append({"src": str(a["kind"]), "label": str(a["region"]) + ":" + str(a["cell"]), "x": float(a["x"]), "z": float(a["z"]), "vis_y": maxf(float(a["vis_y"]), float(a["api_y"])), "score": 120.0 + float(a["vis_minus_phys"]) if a["kind"] in ["TERRAIN_NO_FLOOR", "RIVER_BANK_HOLE"] else float(a["vis_minus_phys"]), "is_regression": false})
	pool.sort_custom(func(u: Dictionary, v: Dictionary) -> bool: return float(u["score"]) > float(v["score"]))

	var chosen_anom: Array[Dictionary] = []
	for item in pool:
		var ix := float(item["x"])
		var iz := float(item["z"])
		var too_close := false
		for r in F4_REGRESSION_POINTS:
			if Vector2(ix - float(r["x"]), iz - float(r["z"])).length() < 4.0:
				too_close = true
				break
		if too_close:
			continue
		for c in chosen_anom:
			if Vector2(ix - float(c["x"]), iz - float(c["z"])).length() < 24.0:
				too_close = true
				break
		if not too_close:
			chosen_anom.append(item)
			if chosen_anom.size() >= 12:
				break
	chosen.append_array(chosen_anom)

	var out: Array[Dictionary] = []
	for item in chosen:
		var x := float(item["x"])
		var z := float(item["z"])
		var is_reg := bool(item.get("is_regression", false))
		var rough_y := float(item.get("vis_y", item.get("ref_y", 10.0)))
		var stream_p := Vector3(x, rough_y + 20.0, z)
		player.set_physics_process(false)
		player.velocity = Vector3.ZERO
		player.global_position = stream_p
		for _r in range(25):
			if world != null and world.has_method("prepare_region"):
				world.call("prepare_region", stream_p, 150.0)
			var ok := true
			if stream != null and stream.has_method("ready_near"):
				ok = bool(stream.call("ready_near", stream_p, 150.0))
			await process_frame
			if _r >= 3 and ok:
				break
		_flush_cluster(stream_p, 160.0, hide_orig, coral, island_arch, surfaces, sky_island, rivers_node, batch4, cleaner)
		await process_frame
		await physics_frame

		var vy := _measure_regression_vis_y(item, world, layer, roads_node) if is_reg else float(item["vis_y"])
		var start_p := Vector3(x, vy + 0.35, z)
		player.global_position = start_p
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("enabled", true)
		player.set_physics_process(true)
		for _f in range(30):
			await physics_frame
		var idle_y := player.global_position.y
		var on_floor_idle := player.is_on_floor()

		var ev_w := InputEventKey.new()
		ev_w.keycode = KEY_W
		ev_w.physical_keycode = KEY_W
		ev_w.pressed = true
		Input.parse_input_event(ev_w)
		for _f in range(20):
			await physics_frame
		ev_w.pressed = false
		Input.parse_input_event(ev_w)
		for _f in range(4):
			await physics_frame

		var end_p := player.global_position
		var clip_depth := vy - end_p.y
		out.append({
			"regression": is_reg,
			"src": str(item["src"]),
			"label": str(item["label"]),
			"x": snappedf(x, 0.1),
			"z": snappedf(z, 0.1),
			"vis_y": snappedf(vy, 0.02),
			"idle_y": snappedf(idle_y, 0.02),
			"after_walk_y": snappedf(end_p.y, 0.02),
			"on_floor_idle": on_floor_idle,
			"on_floor_walk": player.is_on_floor(),
			"clip_below_vis": snappedf(clip_depth, 0.02),
			"fell_underground": clip_depth > 0.35 or end_p.y < -3.0,
		})
	player.set_physics_process(false)
	return out


func _build_summary_text(p: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append("=== FULL-MAP GROUND & ROAD FLOOR INTEGRITY AUDIT (%s) ===" % _out_tag.to_upper())
	lines.append("elapsed=%.1fs cells=%d/%d corridors=%d road_samples=%d terrain_samples=%d (seams=%d)" % [
		float(p["elapsed_sec"]), int(p["audited_cells"]), int(p["land_cells_target"]),
		int(p["corridors_checked"]), int(p["road_samples"]), int(p["terrain_samples"]), int(p["seam_samples"])
	])
	if not (p["missed_cells"] as Array).is_empty():
		lines.append("MISSED_CELLS=" + str(p["missed_cells"]))
	lines.append("COUNTS=" + JSON.stringify(p["counts"]))
	lines.append("ROAD_STATS=" + JSON.stringify(p["road_stats"]))
	lines.append("PLAYER_PHYSICS=" + JSON.stringify(p["player_physics"]))
	lines.append("FAR_WORLD_COLLIDERS=" + str(p["far_world_colliders"]))
	lines.append("CONCAVE_BACKFACE_FALSE=" + JSON.stringify(p["concave_backface_false"]))
	lines.append("CONCAVE_BACKFACE_TRUE=" + JSON.stringify(p["concave_backface_true"]))

	lines.append("\n--- [F1] ROAD FLOOR ANOMALIES (%d) ---" % (p["road_anomalies"] as Array).size())
	var grp_r := {}
	for row in (p["road_anomalies"] as Array):
		var d := row as Dictionary
		var k := "%s | %s" % [str(d["kind"]), str(d["corridor_kind"])]
		if not grp_r.has(k): grp_r[k] = []
		(grp_r[k] as Array).append(d)
	for k in grp_r.keys():
		var arr: Array = grp_r[k]
		lines.append("  [%s] count=%d" % [str(k), arr.size()])
		for i in range(mini(12, arr.size())):
			lines.append("    #%d %s" % [i + 1, JSON.stringify(arr[i])])

	lines.append("\n--- [F2] TERRAIN / ISLAND / RIVER FLOOR ANOMALIES (%d) ---" % (p["terrain_anomalies"] as Array).size())
	var grp_t := {}
	for row in (p["terrain_anomalies"] as Array):
		var d := row as Dictionary
		var k := "%s | %s | %s" % [str(d["kind"]), str(d["region"]), str(d["vis_mesh"]).get_slice("_", 0)]
		if not grp_t.has(k): grp_t[k] = []
		(grp_t[k] as Array).append(d)
	for k in grp_t.keys():
		var arr: Array = grp_t[k]
		lines.append("  [%s] count=%d" % [str(k), arr.size()])
		for i in range(mini(10, arr.size())):
			lines.append("    #%d %s" % [i + 1, JSON.stringify(arr[i])])

	lines.append("\n--- [F4] LIVE PLAYER DROP & WALK TESTS (%d) ---" % (p["f4_drop_tests"] as Array).size())
	for dt in (p["f4_drop_tests"] as Array):
		lines.append("  " + JSON.stringify(dt))

	return "\n".join(lines) + "\n"
