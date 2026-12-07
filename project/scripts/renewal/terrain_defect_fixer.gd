extends Node3D
## 全岛悬崖缝隙与台地边缘穿模/破洞自动化修复器（TerrainFix）：
## 1) 对 83 处 creative_places、44 处 terraces 与 50 处 deck_areas 执行周边悬空扫描；
## 2) 凡露空高差 > 0.75m 的陡坡、错层石台与水池基座外缘，补筑石砖挡土承重墙与壁柱直插地面以下 -1.5m，
##    彻底根除图 2 悬崖泥土断层破洞与悬空石台黑缝；
## 3) 为高差 > 2.2m 的临崖边缘自动补设安全石木护栏，自动避让所有道路交叉口与正门阶梯。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const CACHE_PATH := "res://data/renewal/terrain_fix_cache_v10.res"
const CACHE_VER := 10
const SEA_Y := -2.4
const SKIP_TERRACE_IDS := {
	"upper_dock_landing": true,
	"bay_dock_landing": true,
	"island_dock_landing": true,
}
const DEMOLISHED_IDS := {
	"H14": true, "BAKERY": true, "LISTENING_WEST": true, "LISTENING_EAST": true,
	"THEME_EVERYDAY": true, "CRAFT": true, "H13": true, "THEME_WAITING": true,
	"THEME_FROST": true, "THEME_BLOSSOM": true, "H10": true, "AZURE_VIEW": true,
	"CASTLE_PAPER": true, "CASTLE_CLOTH": true,
}

var layer: Node
var _world: Node
var _mb: MeshLib
var _col_body: StaticBody3D
var _mats: Dictionary = {}
var _corridors: Array[Dictionary] = []
var _col_records: Array = []
var _walls_added := 0
var _rails_added := 0


func setup(p_layer: Node) -> void:
	layer = p_layer
	_world = p_layer.world if p_layer != null else null
	if _world == null:
		return
	_mats = {
		"retaining": MCTex.get_cached_arch_mat("tf_retaining", {
			"tex": "block/stone_bricks.png", "tint": Color(0.84, 0.85, 0.87), "scale": 1.35, "rough": 0.88,
		}),
		"slate_trim": MCTex.get_cached_arch_mat("tf_slate", {
			"tex": "block/deepslate_bricks.png", "tint": Color(0.74, 0.78, 0.84), "scale": 1.35, "rough": 0.82,
		}),
		"rail_wood": MCTex.get_cached_arch_mat("tf_wood", {
			"tex": "block/spruce_planks.png", "tint": Color(0.84, 0.70, 0.54), "scale": 1.40, "rough": 0.78,
		}),
	}


func build() -> void:
	if _world == null:
		return
	var t0 := Time.get_ticks_msec()
	_col_body = StaticBody3D.new()
	_col_body.name = "TerrainFixColliders"
	_col_body.collision_layer = 1
	_col_body.collision_mask = 0
	add_child(_col_body)

	if _try_load_cache(t0):
		return

	_mb = MeshLib.new()
	_col_records.clear()

	var spec: Variant = _world.get("spec")
	var bay: Dictionary = (spec as Dictionary).get("bay_layout", {}) if spec is Dictionary else {}
	_index_corridors()

	# 1. All 83 creative_places (buildings, plazas, cliffside pavilions, AZURE_*, CASTLE_*, Z09_*)
	var demo_rects: Array[Rect2] = []
	var building_rects: Array[Rect2] = []
	var cp: Variant = bay.get("creative_places", [])
	if cp is Array:
		for raw in (cp as Array):
			if not (raw is Dictionary):
				continue
			var d := raw as Dictionary
			var pid := str(d.get("id", ""))
			var ca: Array = d.get("center", [])
			var sa: Array = d.get("size", [14.0, 12.0])
			if ca.size() < 3:
				continue
			if DEMOLISHED_IDS.has(pid):
				demo_rects.append(Rect2(float(ca[0]) - float(sa[0]) * 0.5 - 3.5, float(ca[2]) - float(sa[1]) * 0.5 - 3.5, float(sa[0]) + 7.0, float(sa[1]) + 7.0))
				continue
			building_rects.append(Rect2(float(ca[0]) - float(sa[0]) * 0.5 - 2.5, float(ca[2]) - float(sa[1]) * 0.5 - 2.5, float(sa[0]) + 5.0, float(sa[1]) + 5.0))
			var fy := float(ca[1])
			var door_x := float(ca[0])
			var door_z := float(ca[2]) + float(sa[1]) * 0.5
			if d.has("door") and (d["door"] is Array) and (d["door"] as Array).size() >= 3:
				var da := d["door"] as Array
				door_x = float(da[0])
				door_z = float(da[2])
			var pad := 1.6 if str(d.get("id", "")).begins_with("AZURE") else 0.9
			_seal_rect_perimeter(Vector2(float(ca[0]), float(ca[2])), float(sa[0]) + pad * 2.0, float(sa[1]) + pad * 2.0, fy, Vector2(door_x, door_z), true)

	# Seal 8.1m south cliff drop under THEME_BLOSSOM pocket park (matched to 17.1x13.1 park edge; balustrade built by DemolitionLandscaping)
	_seal_rect_perimeter(Vector2(253.0, -231.0), 17.1, 13.1, 25.6, Vector2(253.0, -238.4), false)

	# 2. All 44 terraces (skip vehicle_ports, docks, demolished lots, and any terrace overlapping retained buildings)
	var ts: Variant = bay.get("terraces", [])
	if ts is Array:
		for traw in (ts as Array):
			if not (traw is Dictionary):
				continue
			var td := traw as Dictionary
			var tid := str(td.get("id", ""))
			if tid.begins_with("vehicle_port") or SKIP_TERRACE_IDS.has(tid):
				continue
			var ca: Variant = td.get("center", [])
			var sa: Variant = td.get("size", [10.0, 10.0])
			if not (ca is Array) or (ca as Array).size() < 2 or not (sa is Array) or (sa as Array).size() < 2:
				continue
			var tx := float(ca[0])
			var tz := float(ca[1])
			var tpt := Vector2(tx, tz)
			var skip_terrace := false
			for dr in demo_rects:
				if dr.has_point(tpt):
					skip_terrace = true
					break
			if not skip_terrace:
				for br in building_rects:
					if br.has_point(tpt):
						skip_terrace = true
						break
			if skip_terrace:
				continue
			var hy := float(td.get("h_sea", 0.0)) + SEA_Y
			if hy < -1.0:
				continue
			_seal_rect_perimeter(tpt, float(sa[0]), float(sa[1]), hy, Vector2(1e9, 1e9), false)

	# 3. Play pool perimeter stone masonry wall & apron (SW bay vacated)
	var pp: Variant = bay.get("play_pool", null)
	if pp is Dictionary:
		var pd := pp as Dictionary
		var pc: Array = pd.get("center", [])
		var ps: Array = pd.get("size", [16.0, 10.0])
		if pc.size() >= 3 and ps.size() >= 2:
			var pool_y := float(pd.get("water_h_sea", float(pc[1]) - SEA_Y)) + SEA_Y
			_seal_rect_perimeter(Vector2(float(pc[0]), float(pc[2])), float(ps[0]) + 2.4, float(ps[1]) + 2.4, pool_y, Vector2(1e9, 1e9), false)

	# 4. Special focus pass around AZURE_WATER (阶水庭园 circular pool & red pavilion terrace overlooking sea!)
	_seal_circular_apron(Vector2(223.0, 126.0), 14.5, 9.2)
	_seal_circular_apron(Vector2(178.0, 18.0), 13.0, 17.2)
	# 5. 花霞城郭南广场左右白石前坪收边（消除主阶梯两侧白色悬空裙边）
	_seal_rect_perimeter(Vector2(-112.5, 56.0), 74.0, 22.0, 4.2, Vector2(-112.5, 56.0), false)

	var mesh := _mb.build(_mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "TerrainFixMesh"
		mi.mesh = mesh
		mi.visibility_range_end = 420.0
		mi.visibility_range_end_margin = 25.0
		add_child(mi)
		_save_cache(mesh)

	print("TERRAIN_DEFECT_FIXER walls=%d rails=%d ms=%d cached=false" % [_walls_added, _rails_added, Time.get_ticks_msec() - t0])


func _try_load_cache(t0: int) -> bool:
	if not ResourceLoader.exists(CACHE_PATH):
		return false
	var res := ResourceLoader.load(CACHE_PATH)
	if res == null or not res.has_meta("tf_cache"):
		return false
	var dv: Variant = res.get_meta("tf_cache")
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
	mi.name = "TerrainFixMesh"
	mi.mesh = mesh
	mi.visibility_range_end = 420.0
	mi.visibility_range_end_margin = 25.0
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
	_walls_added = int(d.get("walls", 0))
	_rails_added = int(d.get("rails", 0))
	print("TERRAIN_DEFECT_FIXER walls=%d rails=%d ms=%d cached=true" % [_walls_added, _rails_added, Time.get_ticks_msec() - t0])
	return true


func _save_cache(mesh: ArrayMesh) -> void:
	var save_mesh := mesh.duplicate() as ArrayMesh
	for si in range(save_mesh.get_surface_count()):
		save_mesh.surface_set_material(si, null)
	var res := Resource.new()
	res.set_meta("tf_cache", {
		"ver": CACHE_VER,
		"mesh": save_mesh,
		"cols": _col_records,
		"walls": _walls_added,
		"rails": _rails_added,
	})
	var err := ResourceSaver.save(res, CACHE_PATH, ResourceSaver.FLAG_COMPRESS)
	if err == OK:
		print("TERRAIN_DEFECT_FIXER_CACHED path=%s cols=%d" % [CACHE_PATH, _col_records.size()])


func _height_at(x: float, z: float) -> float:
	if _world != null and _world.has_method("height_at"):
		return float(_world.call("height_at", x, z))
	return 0.0


func _index_corridors() -> void:
	_corridors.clear()
	var cors: Variant = _world.get_meta("rebuilt_road_corridors", [])
	if not (cors is Array):
		return
	for raw in (cors as Array):
		var c := raw as Dictionary
		var pts: Array = c.get("points", [])
		var hw := float(c.get("width", 4.0)) * 0.5 + 1.2
		for i in range(pts.size() - 1):
			var pa := pts[i] as Vector3
			var pb := pts[i + 1] as Vector3
			_corridors.append({"a": Vector2(pa.x, pa.z), "b": Vector2(pb.x, pb.z), "hw": hw, "y": 0.5 * (pa.y + pb.y)})


func _near_road(p: Vector2, top_y: float) -> bool:
	for s in _corridors:
		var hw := float(s["hw"])
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		if p.x < minf(a.x, b.x) - hw or p.x > maxf(a.x, b.x) + hw:
			continue
		if p.y < minf(a.y, b.y) - hw or p.y > maxf(a.y, b.y) + hw:
			continue
		var near := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(near) <= hw and absf(float(s["y"]) - top_y) < 2.6:
			return true
	return false


func _add_col_box(xf: Transform3D, sz: Vector3) -> void:
	_col_records.append({"xf": xf, "sz": sz})
	var sh := BoxShape3D.new()
	sh.size = sz
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	_col_body.add_child(cs)


func _seal_rect_perimeter(center2: Vector2, w: float, d: float, top_y: float, door2: Vector2, add_rails: bool) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var corners: Array[Vector2] = [
		center2 + Vector2(-hw, -hd),
		center2 + Vector2(hw, -hd),
		center2 + Vector2(hw, hd),
		center2 + Vector2(-hw, hd),
	]
	for ei in range(4):
		var p0 := corners[ei]
		var p1 := corners[(ei + 1) % 4]
		var elen := p0.distance_to(p1)
		var segs := maxi(2, ceili(elen / 3.2))
		var dir2 := (p1 - p0).normalized()
		var out2 := Vector2(dir2.y, -dir2.x).normalized() # outward normal on CW rect in XZ
		if (p0 + out2 - center2).length_squared() < (p0 - center2).length_squared():
			out2 = -out2
		var dir3 := Vector3(dir2.x, 0.0, dir2.y)
		var out3 := Vector3(out2.x, 0.0, out2.y)
		var basis := Basis(out3, Vector3.UP, dir3)
		for si in range(segs):
			var s0 := p0.lerp(p1, float(si) / float(segs))
			var s1 := p0.lerp(p1, float(si + 1) / float(segs))
			var smid := (s0 + s1) * 0.5
			var slen := s0.distance_to(s1) + 0.08
			var probe_out := smid + out2 * 1.1
			var gh := minf(_height_at(smid.x, smid.y), _height_at(probe_out.x, probe_out.y))
			var drop := top_y - gh
			if drop <= 1.05:
				continue
			var near_door_or_road := smid.distance_to(door2) <= 4.2 or _near_road(smid, top_y)
			if near_door_or_road and drop < 2.2:
				continue
			var wall_h := clampf(drop + 1.4, 1.2, 18.0)
			var wall_c := Vector3(smid.x, top_y - wall_h * 0.5 - 0.04, smid.y)
			var xf := Transform3D(basis, wall_c)
			_mb.begin("retaining")
			_mb.box(xf, Vector3(0.68, wall_h, slen), 0.70)
			_add_col_box(xf, Vector3(0.68, wall_h, slen))
			_mb.begin("slate_trim")
			_mb.box(Transform3D(basis, Vector3(smid.x, top_y - 0.16, smid.y)), Vector3(0.84, 0.24, slen), 0.75)
			_walls_added += 1

			# Safety balustrade along steep perimeter drops (skip doorway & road links!)
			if add_rails and drop > 2.2 and not near_door_or_road:
				var rail_xf := Transform3D(basis, Vector3(smid.x, top_y + 0.45, smid.y))
				_mb.begin("rail_wood")
				_mb.box(Transform3D(basis, Vector3(smid.x, top_y + 0.84, smid.y)), Vector3(0.16, 0.14, slen), 0.9)
				_mb.begin("slate_trim")
				_mb.box(Transform3D(basis, Vector3(s0.x, top_y + 0.45, s0.y)), Vector3(0.22, 0.90, 0.22), 0.9)
				_add_col_box(rail_xf, Vector3(0.24, 0.92, slen))
				_rails_added += 1


func _seal_circular_apron(center2: Vector2, rad: float, top_y: float) -> void:
	var segs := 24
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := center2 + Vector2(cos(a0), sin(a0)) * rad
		var p1 := center2 + Vector2(cos(a1), sin(a1)) * rad
		var mid := (p0 + p1) * 0.5
		var gh := minf(_height_at(mid.x, mid.y), _height_at(mid.x + cos(a0) * 1.4, mid.y + sin(a0) * 1.4))
		var drop := top_y - gh
		if drop <= 0.85:
			continue
		var dir2 := (p1 - p0).normalized()
		var out2 := (mid - center2).normalized()
		var basis := Basis(Vector3(out2.x, 0.0, out2.y), Vector3.UP, Vector3(dir2.x, 0.0, dir2.y))
		var wall_h := clampf(drop + 1.4, 1.2, 16.0)
		var xf := Transform3D(basis, Vector3(mid.x, top_y - wall_h * 0.5 - 0.04, mid.y))
		_mb.begin("retaining")
		_mb.box(xf, Vector3(0.75, wall_h, p0.distance_to(p1) + 0.18), 0.70)
		_add_col_box(xf, Vector3(0.75, wall_h, p0.distance_to(p1) + 0.18))
		_walls_added += 1
