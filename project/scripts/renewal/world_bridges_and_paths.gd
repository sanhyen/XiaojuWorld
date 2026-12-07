extends Node3D
## 桥梁、护栏与山地台阶连通系统：
## 1) 为所有已有跨河桥/高架路段（valley_arch、garden_bridge、fall_bridge、mouth_bridge、arts 等）补齐实地桥墩、拱腹肋梁与防跌落护栏；
## 2) 在加宽后的东西两条主河流（樱溪碧川 / 青岚星河）增建 10 座造型优雅、可步行骑乘通行的石木拱桥与顺滑引桥引道；
## 3) 为高差台地建筑群（花霞城郭、青岚崖廊、东山艺苑、Z09 崖湾、云顶茶寮）增设稳固山地阶梯与连廊。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const ShallowRivers = preload("res://scripts/renewal/shallow_rivers.gd")
const CACHE_PATH := "res://data/renewal/world_bridges_cache_v11.res"
const CACHE_VER := 4

var layer: Node
var _world: Node
var _mb: MeshLib
var _col_body: StaticBody3D
var _mats: Dictionary = {}
var _river_segs: Array[Dictionary] = []
var _river_lines: Array[Dictionary] = []
var _corridor_segs: Array[Dictionary] = []
var _place_boxes: Array[Dictionary] = []
var _bridge_centers: Array[Vector2] = []
var _river_bridge_links: Array[Dictionary] = []
var _mountain_links: Array[Dictionary] = []
var _col_records: Array = []
var stair_landings: Array[Vector3] = []

var _new_bridges_built := 0
var _piers_built := 0
var _rail_spans_built := 0
var _mountain_links_built := 0
var _river_stairs_built := 0


func setup(p_layer: Node) -> void:
	layer = p_layer
	_world = p_layer.world if p_layer != null else null
	if _world == null:
		return
	_init_materials()


func _init_materials() -> void:
	_mats = {
		"stone": MCTex.get_cached_arch_mat("bridge_stone", {
			"tex": "block/stone_bricks.png", "tint": Color(0.84, 0.85, 0.87), "scale": 1.35, "rough": 0.86,
		}),
		"granite": MCTex.get_cached_arch_mat("bridge_granite", {
			"tex": "block/polished_andesite.png", "tint": Color(0.76, 0.78, 0.81), "scale": 1.45, "rough": 0.78,
		}),
		"slate": MCTex.get_cached_arch_mat("bridge_slate", {
			"tex": "block/deepslate_bricks.png", "tint": Color(0.70, 0.74, 0.80), "scale": 1.35, "rough": 0.84,
		}),
		"wood": MCTex.get_cached_arch_mat("bridge_wood", {
			"tex": "block/spruce_planks.png", "tint": Color(0.86, 0.72, 0.56), "scale": 1.45, "rough": 0.78,
		}),
		"dark_wood": MCTex.get_cached_arch_mat("bridge_dark_wood", {
			"tex": "block/dark_oak_planks.png", "tint": Color(0.68, 0.54, 0.42), "scale": 1.40, "rough": 0.82,
		}),
		"lantern": MCTex.get_cached_arch_mat("bridge_lantern", {
			"tex": "block/lantern.png", "tint": Color(1.0, 0.94, 0.76), "scale": 1.0, "rough": 0.4, "emit": 0.85, "nocull": true,
		}),
	}


func build() -> void:
	if _world == null:
		return
	var t0 := Time.get_ticks_msec()
	_col_body = StaticBody3D.new()
	_col_body.name = "WorldBridgeColliders"
	_col_body.collision_layer = 1
	_col_body.collision_mask = 0
	add_child(_col_body)

	if _try_load_cache(t0):
		return

	_mb = MeshLib.new()
	_col_records.clear()
	_river_bridge_links.clear()
	_mountain_links.clear()

	var spec: Variant = _world.get("spec")
	var bay: Dictionary = (spec as Dictionary).get("bay_layout", {}) if spec is Dictionary else {}
	_index_rivers(bay)
	_index_places(bay)
	_index_corridors()

	_enhance_existing_bridges()
	_build_scenic_river_bridges()
	_build_river_access_stairs()
	_build_mountain_connectors()
	_world.set_meta("river_bridge_links", _river_bridge_links)
	_world.set_meta("mountain_path_links", _mountain_links)

	var mesh := _mb.build(_mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "WorldBridgeMesh"
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		_save_cache(mesh)

	print("WORLD_BRIDGES_AND_PATHS bridges=%d piers=%d rails=%d links=%d river_stairs=%d ms=%d cached=false" % [
		_new_bridges_built, _piers_built, _rail_spans_built, _mountain_links_built, _river_stairs_built, Time.get_ticks_msec() - t0
	])


func _try_load_cache(t0: int) -> bool:
	if not ResourceLoader.exists(CACHE_PATH):
		return false
	var res := ResourceLoader.load(CACHE_PATH)
	if res == null or not res.has_meta("wb_cache"):
		return false
	var dv: Variant = res.get_meta("wb_cache")
	if not (dv is Dictionary):
		return false
	var d := dv as Dictionary
	if int(d.get("ver", 0)) != CACHE_VER:
		return false
	var mesh := d.get("mesh", null) as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		return false
	for si in range(mesh.get_surface_count()):
		var sn := mesh.surface_get_name(si)
		if _mats.has(sn):
			mesh.surface_set_material(si, _mats[sn])
	var mi := MeshInstance3D.new()
	mi.name = "WorldBridgeMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	var cols: Array = d.get("cols", [])
	for c_raw in cols:
		var cd := c_raw as Dictionary
		var sh := BoxShape3D.new()
		sh.size = cd["sz"] as Vector3
		var cs := CollisionShape3D.new()
		cs.shape = sh
		cs.transform = cd["xf"] as Transform3D
		_col_body.add_child(cs)
	_new_bridges_built = int(d.get("bridges", 0))
	_piers_built = int(d.get("piers", 0))
	_rail_spans_built = int(d.get("rails", 0))
	_mountain_links_built = int(d.get("links", 0))
	_river_stairs_built = int(d.get("river_stairs", 0))
	stair_landings.clear()
	var sl_raw: Variant = d.get("stair_landings", [])
	if sl_raw is Array:
		for v in (sl_raw as Array):
			if v is Vector3:
				stair_landings.append(v as Vector3)
	_river_bridge_links.clear()
	var rbl_raw: Variant = d.get("river_bridge_links", [])
	if rbl_raw is Array:
		for item in (rbl_raw as Array):
			if item is Dictionary:
				var ld := (item as Dictionary).duplicate()
				var pts_typed: Array[Vector3] = []
				var raw_pts: Variant = ld.get("points", [])
				if raw_pts is Array:
					for pv in (raw_pts as Array):
						if pv is Vector3:
							pts_typed.append(pv as Vector3)
				ld["points"] = pts_typed
				_river_bridge_links.append(ld)
	_mountain_links.clear()
	var ml_raw: Variant = d.get("mountain_links", [])
	if ml_raw is Array:
		for item in (ml_raw as Array):
			if item is Dictionary:
				var mld := (item as Dictionary).duplicate()
				var pts_m: Array[Vector3] = []
				var raw_m: Variant = mld.get("points", [])
				if raw_m is Array:
					for pv in (raw_m as Array):
						if pv is Vector3:
							pts_m.append(pv as Vector3)
				mld["points"] = pts_m
				_mountain_links.append(mld)
	_world.set_meta("river_bridge_links", _river_bridge_links)
	_world.set_meta("mountain_path_links", _mountain_links)
	print("WORLD_BRIDGES_AND_PATHS bridges=%d piers=%d rails=%d links=%d river_stairs=%d ms=%d cached=true" % [
		_new_bridges_built, _piers_built, _rail_spans_built, _mountain_links_built, _river_stairs_built, Time.get_ticks_msec() - t0
	])
	return true


func _save_cache(mesh: ArrayMesh) -> void:
	var save_mesh := mesh.duplicate() as ArrayMesh
	for si in range(save_mesh.get_surface_count()):
		save_mesh.surface_set_material(si, null)
	var res := Resource.new()
	res.set_meta("wb_cache", {
		"ver": CACHE_VER,
		"mesh": save_mesh,
		"cols": _col_records,
		"bridges": _new_bridges_built,
		"piers": _piers_built,
		"rails": _rail_spans_built,
		"links": _mountain_links_built,
		"river_stairs": _river_stairs_built,
		"stair_landings": stair_landings,
		"river_bridge_links": _river_bridge_links,
		"mountain_links": _mountain_links,
	})
	var err := ResourceSaver.save(res, CACHE_PATH, ResourceSaver.FLAG_COMPRESS)
	if err == OK:
		print("WORLD_BRIDGES_CACHED path=%s cols=%d" % [CACHE_PATH, _col_records.size()])


func get_corridor_segments() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rb in _river_bridge_links:
		var d := rb.duplicate()
		d["kind"] = "bridge"
		d["elevated"] = true
		d["label"] = str(rb.get("id", "river_bridge"))
		out.append(d)
	for ml in _mountain_links:
		var md := ml.duplicate()
		md["kind"] = "mountain_stair"
		md["elevated"] = true
		md["label"] = str(ml.get("id", "mountain_stair"))
		out.append(md)
	return out


func _height_at(x: float, z: float) -> float:
	if _world != null and _world.has_method("height_at"):
		return float(_world.call("height_at", x, z))
	return 0.0


func _index_rivers(bay: Dictionary) -> void:
	_river_segs.clear()
	_river_lines.clear()
	var rivers: Variant = bay.get("rivers", [])
	if not (rivers is Array):
		return
	for rv in (rivers as Array):
		if not (rv is Dictionary):
			continue
		var r := rv as Dictionary
		var rid := str(r.get("id", ""))
		var w := ShallowRivers.expanded_river_width(rid, float(r.get("width", 6.0)))
		var pts: Variant = r.get("points", [])
		if not (pts is Array):
			continue
		var arr := pts as Array
		var line_pts: Array[Vector3] = []
		for p_raw in arr:
			if p_raw is Array and (p_raw as Array).size() >= 3:
				line_pts.append(Vector3(float(p_raw[0]), float(p_raw[1]), float(p_raw[2])))
		if line_pts.size() >= 2:
			_river_lines.append({"id": rid, "points": line_pts, "half": w * 0.5})
		for i in range(arr.size() - 1):
			var pa: Array = arr[i]
			var pb: Array = arr[i + 1]
			_river_segs.append({
				"id": rid,
				"a3": Vector3(float(pa[0]), float(pa[1]), float(pa[2])),
				"b3": Vector3(float(pb[0]), float(pb[1]), float(pb[2])),
				"a": Vector2(float(pa[0]), float(pa[2])),
				"b": Vector2(float(pb[0]), float(pb[2])),
				"half": w * 0.5,
			})


func _river_info_at(p: Vector2) -> Dictionary:
	var best_d := 1e9
	var best_seg: Dictionary = {}
	for seg in _river_segs:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var h: float = float(seg["half"])
		if p.x < minf(a.x, b.x) - h - 2.0 or p.x > maxf(a.x, b.x) + h + 2.0:
			continue
		if p.y < minf(a.y, b.y) - h - 2.0 or p.y > maxf(a.y, b.y) + h + 2.0:
			continue
		var near := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_to(near)
		if d <= h + 1.4 and d < best_d:
			best_d = d
			var t := clampf(a.distance_to(near) / maxf(0.01, a.distance_to(b)), 0.0, 1.0)
			var wy := lerpf(float((seg["a3"] as Vector3).y), float((seg["b3"] as Vector3).y), t)
			best_seg = {"seg": seg, "dist": d, "water_y": wy, "half": h}
	return best_seg


func _index_places(bay: Dictionary) -> void:
	_place_boxes.clear()
	var cp: Variant = bay.get("creative_places", [])
	if cp is Array:
		for raw in (cp as Array):
			if not (raw is Dictionary):
				continue
			var d := raw as Dictionary
			var ca: Array = d.get("center", [])
			var sa: Array = d.get("size", [14.0, 12.0])
			if ca.size() < 3:
				continue
			var pos := Vector2(float(ca[0]), float(ca[2]))
			var hs := Vector2(float(sa[0]) * 0.5 + 1.8, float(sa[1]) * 0.5 + 1.8)
			_place_boxes.append({"c": pos, "hs": hs, "y": float(ca[1])})


func _inside_place_or_door(p: Vector2) -> bool:
	for pb in _place_boxes:
		var c: Vector2 = pb["c"]
		var hs: Vector2 = pb["hs"]
		if absf(p.x - c.x) <= hs.x and absf(p.y - c.y) <= hs.y:
			return true
	return false


func _index_corridors() -> void:
	_corridor_segs.clear()
	var cors: Variant = _world.get_meta("rebuilt_road_corridors", [])
	if not (cors is Array):
		return
	for ci in range((cors as Array).size()):
		var c := (cors as Array)[ci] as Dictionary
		var pts: Array = c.get("points", [])
		var hw := float(c.get("width", 4.0)) * 0.5 + 0.15
		for si in range(pts.size() - 1):
			var pa := pts[si] as Vector3
			var pb := pts[si + 1] as Vector3
			_corridor_segs.append({
				"cid": ci,
				"rid": str(c.get("id", "")),
				"a": Vector2(pa.x, pa.z),
				"b": Vector2(pb.x, pb.z),
				"ya": pa.y,
				"yb": pb.y,
				"half": hw,
			})


func _near_other_road(p: Vector2, own_cid: int, y_ref: float) -> bool:
	for seg in _corridor_segs:
		if int(seg["cid"]) == own_cid:
			continue
		var h := float(seg["half"]) + 1.0
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		if p.x < minf(a.x, b.x) - h or p.x > maxf(a.x, b.x) + h:
			continue
		if p.y < minf(a.y, b.y) - h or p.y > maxf(a.y, b.y) + h:
			continue
		var near := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(near) <= h:
			var ym := 0.5 * (float(seg["ya"]) + float(seg["yb"]))
			if absf(ym - y_ref) < 2.2:
				return true
	return false


func _add_col_box(xf: Transform3D, size: Vector3) -> void:
	_col_records.append({"xf": xf, "sz": size})
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	_col_body.add_child(cs)


func _basis_from_dir(fwd: Vector3) -> Basis:
	var f := Vector3(fwd.x, 0.0, fwd.z)
	if f.length_squared() < 1e-6:
		return Basis.IDENTITY
	f = f.normalized()
	var right := Vector3.UP.cross(f).normalized()
	return Basis(right, Vector3.UP, f)


func _add_oriented_box(mat_key: String, center: Vector3, basis: Basis, size: Vector3, add_col: bool = true, uv_sc: float = 0.75) -> void:
	var xf := Transform3D(basis, center)
	_mb.begin(mat_key)
	_mb.box(xf, size, uv_sc)
	if add_col:
		_add_col_box(xf, size)


func _add_sloped_slab(mat_key: String, p0: Vector3, p1: Vector3, width: float, thick: float, add_col: bool = true) -> void:
	var delta := p1 - p0
	var flat_len := Vector2(delta.x, delta.z).length()
	var total_len := delta.length()
	if total_len < 0.05:
		return
	var mid := (p0 + p1) * 0.5
	var f := Vector3(delta.x, 0.0, delta.z).normalized() if flat_len > 0.001 else Vector3.FORWARD
	var right := Vector3.UP.cross(f).normalized()
	var pitch := atan2(delta.y, maxf(0.001, flat_len))
	var b := Basis(right, Vector3.UP, f) * Basis(Vector3.RIGHT, -pitch)
	var center := mid - b.y * (thick * 0.5)
	_add_oriented_box(mat_key, center, b, Vector3(width, thick, total_len + 0.08), add_col, 0.85)


func _add_guardrail_span(p0: Vector3, p1: Vector3, wood_mode: bool = true, with_post0: bool = true) -> void:
	var delta := p1 - p0
	var length := delta.length()
	if length < 0.25:
		return
	var dir := delta.normalized()
	var post_mat := "dark_wood" if wood_mode else "slate"
	var rail_mat := "wood" if wood_mode else "granite"
	if with_post0:
		var p_xf := Transform3D(Basis.IDENTITY, p0 + Vector3(0.0, 0.46, 0.0))
		_mb.begin(post_mat)
		_mb.box(p_xf, Vector3(0.18, 0.96, 0.18), 1.0)
	_mb.begin(rail_mat)
	_mb.beam(p0 + Vector3(0.0, 0.86, 0.0), p1 + Vector3(0.0, 0.86, 0.0), 0.13, Vector3.UP, 1.0)
	_mb.beam(p0 + Vector3(0.0, 0.45, 0.0), p1 + Vector3(0.0, 0.45, 0.0), 0.09, Vector3.UP, 1.0)
	var f_xz := Vector3(dir.x, 0.0, dir.z)
	if f_xz.length_squared() > 1e-4:
		f_xz = f_xz.normalized()
		var pitch := atan2(delta.y, Vector2(delta.x, delta.z).length())
		var b := _basis_from_dir(f_xz) * Basis(Vector3.RIGHT, -pitch)
		_add_col_box(Transform3D(b, (p0 + p1) * 0.5 + Vector3(0.0, 0.48, 0.0)), Vector3(0.22, 0.96, length))


func _add_pier(xz: Vector2, top_y: float, radius: float = 0.52) -> void:
	var ground_y := _height_at(xz.x, xz.y)
	var bot_y := minf(ground_y, minf(-2.8, top_y - 8.5)) - 1.8
	if top_y - bot_y < 0.5:
		return
	var h := top_y - bot_y
	var cy := (top_y + bot_y) * 0.5
	_add_oriented_box("stone", Vector3(xz.x, cy, xz.y), Basis.IDENTITY, Vector3(radius * 2.0, h, radius * 2.0), true, 0.65)
	_add_oriented_box("slate", Vector3(xz.x, minf(top_y - 0.15, ground_y + 0.55), xz.y), Basis.IDENTITY, Vector3(radius * 2.55, 0.95, radius * 2.55), false, 0.70)
	_piers_built += 1


func _enhance_existing_bridges() -> void:
	var cors: Variant = _world.get_meta("rebuilt_road_corridors", [])
	if not (cors is Array):
		return
	for ci in range((cors as Array).size()):
		var c := (cors as Array)[ci] as Dictionary
		var rid := str(c.get("id", ""))
		var is_br := bool(c.get("bridge", false))
		var pts: Array = c.get("points", [])
		if pts.size() < 2:
			continue
		if rid == "landscape150_sky_footbridge":
			continue
		var half := float(c.get("width", 4.0)) * 0.5 + 0.15
		var wood_style := ("cherry" in rid or "forest" in rid or "garden" in rid)

		var acc_pier_dist := 0.0
		var acc_rail_dist := 0.0
		var prev_rail_ok := false
		for i in range(pts.size() - 1):
			var p0 := pts[i] as Vector3
			var p1 := pts[i + 1] as Vector3
			var seg_len := p0.distance_to(p1)
			var mid := (p0 + p1) * 0.5
			var mid2 := Vector2(mid.x, mid.z)
			var rinfo := _river_info_at(mid2)
			var over_r := not rinfo.is_empty()
			var gh := _height_at(mid.x, mid.z)
			var drop := mid.y - gh

			# A. Guardrails on real bridges, over-river crossings, and high steep drops (> 2.8m)
			var need_rail := (is_br and drop > 0.95) or (over_r and drop > 0.85) or drop > 3.2
			if need_rail and not _inside_place_or_door(mid2) and not _near_other_road(mid2, ci, mid.y):
				var f := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z).normalized()
				if f.length_squared() > 0.5:
					var side := Vector3(f.z, 0.0, -f.x)
					for sgn in [-1.0, 1.0]:
						var off: Vector3 = side * ((half - 0.16) * sgn)
						_add_guardrail_span(p0 + off, p1 + off, wood_style, not prev_rail_ok or acc_rail_dist >= 4.5)
					_rail_spans_built += 1
					acc_rail_dist += seg_len
					if acc_rail_dist >= 4.5:
						acc_rail_dist = 0.0
						if i % 6 == 0:
							for sgn_l in [-1.0, 1.0]:
								var lpos: Vector3 = mid + side * ((half - 0.16) * sgn_l) + Vector3(0.0, 1.02, 0.0)
								_add_oriented_box("lantern", lpos, Basis.IDENTITY, Vector3(0.24, 0.28, 0.24), false, 1.0)
					prev_rail_ok = true
			else:
				prev_rail_ok = false
				acc_rail_dist = 0.0

			# B. Grounded piers on real elevated bridges & river bridges (clear of water channel center!)
			if over_r:
				_bridge_centers.append(mid2)
			if (is_br or over_r) and drop > 1.8:
				acc_pier_dist += seg_len
				var center_river_clear := true
				if over_r:
					var rdist := float(rinfo.get("dist", 99.0))
					var rhalf := float(rinfo.get("half", 6.0))
					if rdist < rhalf * 0.72:
						center_river_clear = false
				if center_river_clear and (acc_pier_dist >= 10.5 or i == 1 or i == pts.size() - 2):
					acc_pier_dist = 0.0
					var f2 := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z).normalized()
					if f2.length_squared() > 0.5:
						var side2 := Vector3(f2.z, 0.0, -f2.x)
						var pier_off := maxf(0.8, half - 0.55)
						for sgn_p in [-1.0, 1.0]:
							var p_xz := Vector2(mid.x + side2.x * pier_off * sgn_p, mid.z + side2.z * pier_off * sgn_p)
							_add_pier(p_xz, mid.y - 0.36, 0.48)
						# Cross beam cap tying twin piers tightly beneath deck soffit
						_mb.begin("slate")
						_mb.beam(
							Vector3(mid.x - side2.x * pier_off, mid.y - 0.52, mid.z - side2.z * pier_off),
							Vector3(mid.x + side2.x * pier_off, mid.y - 0.52, mid.z + side2.z * pier_off),
							0.38, Vector3.UP, 0.8
						)


func _build_scenic_river_bridges() -> void:
	# 19 arched cross-river bridges linking opposite banks across ALL mainland river trunks (clearing cruise boats safely)
	var specs: Array[Dictionary] = [
		# West Main River & Upper Cloud Stream (樱溪碧川 / 北岭云溪)
		{"name": "WestCloudUpper", "center": Vector2(-160.0, -568.0), "width": 4.4, "wood": true},
		{"name": "WestCloudHighBridge", "center": Vector2(-340.0, -514.0), "width": 4.4, "wood": true},
		{"name": "WestSakuraPass", "center": Vector2(-504.0, -365.0), "width": 4.4, "wood": true},
		{"name": "WestCherryMid", "center": Vector2(-504.0, -180.0), "width": 4.6, "wood": true},
		{"name": "WestSakuraCoastBridge", "center": Vector2(-501.0, -40.0), "width": 4.6, "wood": true},
		{"name": "WestWarmBay", "center": Vector2(-482.0, 115.0), "width": 4.6, "wood": false},
		{"name": "WestEstuaryWalk", "center": Vector2(-480.0, 295.0), "width": 4.6, "wood": false},
		# East Main River & Navigation Canal (青岚星河 / 中心运河 / 瀑布溪谷)
		{"name": "EastUpperWaterfall", "center": Vector2(303.0, -345.0), "width": 4.4, "wood": true},
		{"name": "EastNorthernPine", "center": Vector2(312.0, -210.0), "width": 4.6, "wood": true},
		{"name": "EastMidNorthGallery", "center": Vector2(311.0, -85.0), "width": 4.6, "wood": false},
		{"name": "EastZ09CoastBridge", "center": Vector2(314.0, 42.0), "width": 4.8, "wood": false},
		{"name": "NavUpperCreek", "center": Vector2(-191.0, -242.0), "width": 4.6, "wood": true},
		{"name": "EastMiddleValley", "center": Vector2(-105.0, -118.0), "width": 4.8, "wood": false},
		{"name": "EastArtsCanal", "center": Vector2(55.0, -50.0), "width": 4.8, "wood": false},
		{"name": "NavCentralStarlight", "center": Vector2(142.0, -18.0), "width": 4.8, "wood": false},
		{"name": "NavAzureLightCross", "center": Vector2(206.0, 38.0), "width": 4.8, "wood": false},
		{"name": "NavSouthHarborCanal", "center": Vector2(295.0, 148.0), "width": 4.8, "wood": false},
		{"name": "EastHarborPromenade", "center": Vector2(272.0, 200.0), "width": 5.2, "wood": false},
		{"name": "EastAzureGorge", "center": Vector2(555.0, -40.0), "width": 4.2, "wood": false},
	]
	for sp in specs:
		var target := sp["center"] as Vector2
		var seg := _nearest_river_segment(target)
		if seg.is_empty():
			continue
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var near := Geometry2D.get_closest_point_to_segment(target, a, b)
		var rdir := (b - a).normalized()
		var cross_dir2 := Vector2(-rdir.y, rdir.x).normalized()
		var rhalf := float(seg["half"])
		var t_seg := clampf(a.distance_to(near) / maxf(0.01, a.distance_to(b)), 0.0, 1.0)
		var water_y := lerpf(float((seg["a3"] as Vector3).y), float((seg["b3"] as Vector3).y), t_seg)
		var span_half := rhalf + 4.8
		var p_l2 := near - cross_dir2 * span_half
		var p_r2 := near + cross_dir2 * span_half
		var hl := _height_at(p_l2.x, p_l2.y)
		var hr := _height_at(p_r2.x, p_r2.y)
		var base_deck_y := maxf(water_y + 3.45, maxf(hl, hr) + 0.40)
		var w := float(sp["width"])
		var wood := bool(sp["wood"])
		_bridge_centers.append(near)
		var full_pts := _emit_arched_bridge(near, cross_dir2, span_half, base_deck_y, hl, hr, w, wood)
		_river_bridge_links.append({
			"id": str(sp["name"]),
			"points": full_pts,
			"width": w,
		})
		_new_bridges_built += 1


func _nearest_river_segment(p: Vector2) -> Dictionary:
	var best_d := 1e9
	var best_seg: Dictionary = {}
	for seg in _river_segs:
		var near := Geometry2D.get_closest_point_to_segment(p, seg["a"] as Vector2, seg["b"] as Vector2)
		var d := p.distance_to(near)
		if d < best_d:
			best_d = d
			best_seg = seg
	return best_seg if best_d < 85.0 else {}


func _emit_arched_bridge(center2: Vector2, cross2: Vector2, span_half: float, deck_y: float, ground_l: float, ground_r: float, width: float, wood: bool) -> Array[Vector3]:
	var segs := 8
	var crown := 1.65
	var dir3 := Vector3(cross2.x, 0.0, cross2.y).normalized()
	var side3 := Vector3(dir3.z, 0.0, -dir3.x)
	var deck_mat := "wood" if wood else "granite"
	var trim_mat := "dark_wood" if wood else "slate"

	var pts: Array[Vector3] = []
	for i in range(segs + 1):
		var u := -1.0 + 2.0 * float(i) / float(segs)
		var xz := center2 + cross2 * (u * span_half)
		var y := deck_y + crown * (1.0 - u * u)
		pts.append(Vector3(xz.x, y, xz.y))

	for i in range(segs):
		var p0 := pts[i]
		var p1 := pts[i + 1]
		_add_sloped_slab(deck_mat, p0, p1, width, 0.54, true)
		for sgn_v in [-1.0, 1.0]:
			var sgn := float(sgn_v)
			var off: Vector3 = side3 * ((width * 0.5 - 0.14) * sgn)
			_add_guardrail_span(p0 + off, p1 + off, wood, true)
			# Decorative under-arch stringer rib
			if i == 1 or i == segs - 2:
				_add_sloped_slab(trim_mat, p0 + off * 0.92 - Vector3(0, 0.42, 0), p1 + off * 0.92 - Vector3(0, 0.42, 0), 0.36, 0.42, false)
			if i == 0 or i == segs - 1:
				var post_p := p0 if i == 0 else p1
				var lx: Vector3 = post_p + off + Vector3(0.0, 1.05, 0.0)
				_add_oriented_box("lantern", lx, Basis.IDENTITY, Vector3(0.28, 0.34, 0.28), false, 1.0)
		if (i == 0 or i == segs - 1):
			var abut := pts[1] if i == 0 else pts[segs - 1]
			for sgn_av in [-1.0, 1.0]:
				var sgn_a := float(sgn_av)
				var aoff: Vector3 = side3 * ((width * 0.5 - 0.55) * sgn_a)
				_add_pier(Vector2(abut.x + aoff.x, abut.z + aoff.z), abut.y - 0.35, 0.55)

	# Sloped approach ramps smoothly tying bridge deck ends into shore soil
	var g_pt_l := pts[0]
	var g_pt_r := pts[segs]
	for end_side_v in [-1.0, 1.0]:
		var end_side := float(end_side_v)
		var end_pt := pts[0] if end_side < 0.0 else pts[segs]
		var out_dir := -dir3 if end_side < 0.0 else dir3
		var target_g := ground_l if end_side < 0.0 else ground_r
		var drop := end_pt.y - target_g
		var ramp_len := clampf(maxf(5.5, absf(drop) * 3.8), 5.5, 20.0)
		var g_pt := end_pt + out_dir * ramp_len
		var g_shore_y := _height_at(g_pt.x, g_pt.z)
		g_pt.y = g_shore_y - 0.05
		if end_side < 0.0:
			g_pt_l = Vector3(g_pt.x, g_shore_y, g_pt.z)
		else:
			g_pt_r = Vector3(g_pt.x, g_shore_y, g_pt.z)
		var mid_steps := 3
		for ri in range(mid_steps):
			var r0 := end_pt.lerp(g_pt, float(ri) / float(mid_steps))
			var r1 := end_pt.lerp(g_pt, float(ri + 1) / float(mid_steps))
			_add_sloped_slab("stone", r0, r1, width, 0.55, true)
			# Grounded retaining wing walls along approach ramp
			var rh := r0.y - _height_at(r0.x, r0.z)
			if rh > 0.35:
				for sgn_wv in [-1.0, 1.0]:
					var sgn_w := float(sgn_wv)
					var wpos: Vector3 = (r0 + r1) * 0.5 + side3 * ((width * 0.5 - 0.22) * sgn_w) - Vector3(0, rh * 0.5 + 0.3, 0)
					_add_oriented_box("stone", wpos, _basis_from_dir(out_dir), Vector3(0.45, rh + 1.0, r0.distance_to(r1) + 0.1), false, 0.7)
	var full_pts: Array[Vector3] = [g_pt_l]
	full_pts.append_array(pts)
	full_pts.append(g_pt_r)
	return full_pts


func _build_mountain_connectors() -> void:
	# 1. 花霞城郭：南市集前坪 (-112.5, 4.2, 65.0) 连通城郭主楼前院 (-112.5, 7.4, 25.0) 的宽阔石阶御道
	_build_stepped_promenade("CastleGrandStair", [
		Vector3(-112.5, 4.22, 65.5),
		Vector3(-112.5, 5.20, 52.0),
		Vector3(-112.5, 6.40, 38.0),
		Vector3(-112.5, 7.42, 24.5),
	], 5.6, true)

	# 2. 青岚崖廊：串接青岚观海平台 -> 晴岬折光馆 -> 帆影织染坊 -> 阶水庭园 的山地护栏石道
	_build_stepped_promenade("AzureCliffPromenade", [
		Vector3(193.0, 29.2, -23.0),
		Vector3(182.0, 23.5, -4.0),
		Vector3(178.0, 17.2, 8.5),
	], 3.4, true)
	_build_stepped_promenade("AzureMidTrail", [
		Vector3(178.0, 17.2, 30.0),
		Vector3(165.0, 13.0, 56.0),
		Vector3(154.0, 9.2, 74.0),
	], 3.4, true)
	_build_stepped_promenade("AzureSouthWalk", [
		Vector3(154.0, 9.2, 95.0),
		Vector3(188.0, 9.2, 114.0),
		Vector3(212.0, 9.2, 126.0),
	], 3.6, true)

	# 3. 东山艺苑：光影画廊 <-> 拾光纪念馆 <-> 星幕影院 山脊漫步石阶
	_build_stepped_promenade("EastHillsGalleryToMemorial", [
		Vector3(201.0, 20.6, -225.0),
		Vector3(214.0, 23.2, -242.0),
		Vector3(225.0, 25.6, -248.0),
	], 3.8, true)
	_build_stepped_promenade("EastHillsMemorialToCinema", [
		Vector3(236.0, 25.6, -248.0),
		Vector3(244.0, 20.6, -226.0),
		Vector3(252.0, 15.6, -218.0),
	], 3.8, true)

	# 4. Z09 崖湾叠台：跨街骑楼织染屋 -> 叠台陶艺工坊 & 半山茶室连通石阶
	_build_stepped_promenade("Z09Switchback", [
		Vector3(286.0, 13.5, 22.0),
		Vector3(304.0, 9.8, 38.0),
		Vector3(320.0, 5.5, 54.0),
	], 3.4, true)

	# 5. 云间山顶：上站台 -> 云间茶寮 -> 山顶观星广场 山脊步道
	_build_stepped_promenade("SummitRidgeWalk", [
		Vector3(-48.0, 70.2, -364.0),
		Vector3(-34.0, 70.8, -382.0),
		Vector3(-20.0, 71.1, -388.0),
		Vector3(-4.0, 72.5, -385.0),
	], 3.8, true)

	# 6. 东山星夜手札高台：拾光纪念馆 (B07) 顺山势直上星夜手札间 (THEME_POEM, ~21°)
	_build_stepped_promenade("EastHillsSummitPoem", [
		Vector3(225.0, 25.6, -245.0),
		Vector3(236.0, 31.8, -264.0),
		Vector3(245.5, 37.6, -278.5),
	], 3.6, true)

	# 7. Z09 崖顶-半山顺接石阶：崖顶观景阁/引水钟塔 <-> 跨街骑楼织染屋 (Z09_B4, ~17°)
	_build_stepped_promenade("Z09UpperMidTerrace", [
		Vector3(256.5, 19.6, 15.0),
		Vector3(265.0, 16.8, 12.0),
		Vector3(275.0, 13.8, 10.0),
	], 3.6, true)

	# 8. 云间山脊西段衔接：山脊观星步道 <-> 西山顶缆车站外坪 (~10°)
	_build_stepped_promenade("CloudWestRidgeConnect", [
		Vector3(-34.0, 70.8, -382.0),
		Vector3(-48.0, 69.2, -372.0),
		Vector3(-56.0, 68.4, -366.0),
	], 3.6, true)


func _build_stepped_promenade(tag: String, waypoints: Array[Vector3], width: float, with_rails: bool) -> void:
	if waypoints.size() < 2:
		return
	var link_pts := waypoints.duplicate()
	_mountain_links.append({"id": tag, "points": link_pts, "width": width})
	for wi in range(waypoints.size() - 1):
		var a := waypoints[wi]
		var b := waypoints[wi + 1]
		var seg_len := Vector2(b.x - a.x, b.z - a.z).length()
		var sub := maxi(2, ceili(seg_len / 4.0))
		var dir3 := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var side3 := Vector3(dir3.z, 0.0, -dir3.x)
		for si in range(sub):
			var p0 := a.lerp(b, float(si) / float(sub))
			var p1 := a.lerp(b, float(si + 1) / float(sub))
			_add_sloped_slab("granite", p0, p1, width, 0.65, true)
			var mid := (p0 + p1) * 0.5
			var drop := mid.y - _height_at(mid.x, mid.z)
			if drop > 0.45:
				_add_oriented_box("stone", Vector3(mid.x, mid.y - drop * 0.5 - 0.35, mid.z), _basis_from_dir(dir3), Vector3(width - 0.15, drop + 0.8, p0.distance_to(p1)), true, 0.65)
			if with_rails:
				for sgn_rv in [-1.0, 1.0]:
					var sgn := float(sgn_rv)
					var off: Vector3 = side3 * ((width * 0.5 - 0.16) * sgn)
					_add_guardrail_span(p0 + off, p1 + off, false, true)
	_mountain_links_built += 1


func _near_bridge_center(p: Vector2, min_dist: float) -> bool:
	var md2 := min_dist * min_dist
	for bc in _bridge_centers:
		if p.distance_squared_to(bc) < md2:
			return true
	return false


func _near_any_road(p: Vector2, y_ref: float, min_dist: float) -> bool:
	for seg in _corridor_segs:
		var h := float(seg["half"]) + min_dist
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		if p.x < minf(a.x, b.x) - h or p.x > maxf(a.x, b.x) + h:
			continue
		if p.y < minf(a.y, b.y) - h or p.y > maxf(a.y, b.y) + h:
			continue
		var near := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(near) <= h:
			var ym := 0.5 * (float(seg["ya"]) + float(seg["yb"]))
			if absf(ym - y_ref) < 2.4:
				return true
	return false


func _build_river_access_stairs() -> void:
	# Generate abundant waterfront stone stairs on both left & right banks of all river channels
	stair_landings.clear()
	_river_stairs_built = 0
	var placed_pts: Array[Vector2] = []
	for line in _river_lines:
		var pts: Array = line["points"]
		var rhalf := float(line["half"])
		var rid := str(line["id"])
		var total_len := 0.0
		var cum_lens: Array[float] = [0.0]
		for i in range(pts.size() - 1):
			var p0 := pts[i] as Vector3
			var p1 := pts[i + 1] as Vector3
			total_len += Vector2(p1.x - p0.x, p1.z - p0.z).length()
			cum_lens.append(total_len)
		if total_len < 36.0:
			continue
		var spacing := 36.0 if rid in ["east", "navigation", "landscape150_cherry_stream", "landscape150_cloud_stream"] else 32.0
		var s := 26.0
		while s < total_len - 20.0:
			var seg_i := 0
			while seg_i < cum_lens.size() - 2 and cum_lens[seg_i + 1] < s:
				seg_i += 1
			var p0 := pts[seg_i] as Vector3
			var p1 := pts[seg_i + 1] as Vector3
			var hlen := Vector2(p1.x - p0.x, p1.z - p0.z).length()
			var seg_slope := absf(p1.y - p0.y) / maxf(0.1, hlen)
			if seg_slope <= 0.24:
				var seg_s0 := cum_lens[seg_i]
				var seg_s1 := cum_lens[seg_i + 1]
				var t := clampf((s - seg_s0) / maxf(0.01, seg_s1 - seg_s0), 0.0, 1.0)
				var center3 := p0.lerp(p1, t)
				var center2 := Vector2(center3.x, center3.z)
				var dir2 := Vector2(p1.x - p0.x, p1.z - p0.z).normalized()
				var water_y := center3.y
				if not _near_bridge_center(center2, 13.5):
					for side_v in [-1.0, 1.0]:
						var sgn := float(side_v)
						var perp2 := Vector2(-dir2.y, dir2.x) * sgn
						_try_emit_bank_stair(center2, perp2, rhalf, water_y, placed_pts)
			s += spacing


func _try_emit_bank_stair(center2: Vector2, perp2: Vector2, rhalf: float, water_y: float, placed_pts: Array[Vector2]) -> void:
	var mid_check := center2 + perp2 * (rhalf + 2.0)
	if _inside_place_or_door(mid_check):
		return
	for pp in placed_pts:
		if pp.distance_squared_to(mid_check) < 16.0 * 16.0:
			return
	var best_dist := -1.0
	var best_land_y := 0.0
	var d_scan := rhalf + 2.2
	while d_scan <= rhalf + 12.0:
		var cand2 := center2 + perp2 * d_scan
		var r_other := _river_info_at(cand2)
		if r_other.is_empty():
			var ly := _height_at(cand2.x, cand2.y)
			if ly >= water_y + 0.12 and ly - water_y <= 5.6:
				best_dist = d_scan
				best_land_y = ly
				break
		d_scan += 1.6
	if best_dist < 0.0:
		return
	var land_pt2 := center2 + perp2 * best_dist
	if _inside_place_or_door(land_pt2) or _near_bridge_center(land_pt2, 11.5) or _near_any_road(land_pt2, best_land_y, 2.2):
		return
	var bed_y := water_y - 2.35
	var total_rise := best_land_y - (bed_y - 0.15)
	if total_rise < 1.2 or total_rise > 8.2:
		return
	# Gentle walkable slope <= 24.5 deg (tan <= 0.455)
	var req_run := maxf(total_rise / 0.44, 5.4)
	var dist_bot := clampf(best_dist - req_run, 2.4, rhalf * 0.65)
	var dist_top := maxf(best_dist, dist_bot + req_run)
	var top_xz := center2 + perp2 * dist_top
	if not _river_info_at(top_xz).is_empty() or _inside_place_or_door(top_xz):
		return
	var top_land_y := _height_at(top_xz.x, top_xz.y)
	if absf(top_land_y - best_land_y) > 2.2 or top_land_y < water_y + 0.08:
		return
	var p_bot := Vector3(center2.x + perp2.x * dist_bot, bed_y - 0.15, center2.y + perp2.y * dist_bot)
	var p_top := Vector3(top_xz.x, top_land_y + 0.04, top_xz.y)
	var actual_run := Vector2(p_top.x - p_bot.x, p_top.z - p_bot.z).length()
	var actual_rise := p_top.y - p_bot.y
	if actual_run < 3.0 or actual_rise / actual_run > 0.49:
		return

	var out3 := Vector3(perp2.x, 0.0, perp2.y).normalized()
	var side3 := Vector3(out3.z, 0.0, -out3.x)
	var b_dir := _basis_from_dir(out3)
	var stair_w := 3.2

	# 1. Smooth inclined structural stone ramp + single continuous ramp collider (0 snagging)
	_add_sloped_slab("stone", p_bot, p_top, stair_w, 0.68, true)

	# 2. Visual granite step treads along the ramp
	var steps := clampi(roundi(actual_rise / 0.24), 7, 26)
	var step_run := actual_run / float(steps)
	for si in range(steps):
		var frac := (float(si) + 0.5) / float(steps)
		var sp := p_bot.lerp(p_top, frac)
		_add_oriented_box("granite", sp + Vector3(0.0, 0.08, 0.0), b_dir, Vector3(stair_w - 0.34, 0.22, step_run + 0.14), false, 0.9)

	# 3. Grounded stone foundation cheeks on both edges so steps never float above bank slope
	var mid3 := (p_bot + p_top) * 0.5
	var cheek_h := maxf(1.2, actual_rise + 1.4)
	for sgn_cv in [-1.0, 1.0]:
		var coff: Vector3 = side3 * ((stair_w * 0.5 - 0.14) * float(sgn_cv))
		_add_oriented_box("slate", mid3 + coff - Vector3(0.0, cheek_h * 0.28, 0.0), b_dir, Vector3(0.28, cheek_h * 0.72, actual_run + 0.4), false, 0.75)

	# 4. Top stone landing pad + dual warm stone lanterns for clear visibility from river
	var pad_center := p_top + out3 * 1.05
	var pad_ground := _height_at(pad_center.x, pad_center.z)
	var pad_h := maxf(0.9, (p_top.y - pad_ground) + 1.1)
	_add_oriented_box("granite", pad_center - Vector3(0.0, pad_h * 0.5 - 0.02, 0.0), b_dir, Vector3(stair_w + 0.3, pad_h, 2.1), true, 0.85)
	for sgn_lv in [-1.0, 1.0]:
		var lbase := p_top + out3 * 0.35 + side3 * ((stair_w * 0.5 + 0.15) * float(sgn_lv))
		_add_oriented_box("slate", lbase + Vector3(0.0, 0.42, 0.0), Basis.IDENTITY, Vector3(0.32, 0.88, 0.32), false, 1.0)
		_add_oriented_box("lantern", lbase + Vector3(0.0, 0.98, 0.0), Basis.IDENTITY, Vector3(0.28, 0.28, 0.28), false, 1.0)

	placed_pts.append(mid_check)
	stair_landings.append(p_top + out3 * 0.9 + Vector3(0.0, 0.10, 0.0))
	_river_stairs_built += 1
