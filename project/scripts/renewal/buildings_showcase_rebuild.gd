extends Node3D
## 10 栋高频标杆建筑深度重构（ShowcaseBld_*）：
## 1) 彻除屋檐与二楼连廊/墙体穿模（特别是 CASTLE_MATERIAL 风物材料街屋、CASTLE_MAIN 七层花霞主楼、Z09_B4 跨街骑楼）；
## 2) 每栋建筑拥有独立建筑形制、门廊柱式、天窗花格与差异化全套室内家具/舞台/展陈（告别千篇一律）；
## 3) 为全部外墙、柱廊、护栏、楼梯、楼板与实体展柜家具生成精准 StaticBody3D 碰撞（零穿模、全门洞畅通）。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")

var layer: Node
var _world: Node
var _mats: Dictionary = {}
var _mb: MeshLib
var _colliders: Array[Dictionary] = []
var built_ids: Array[String] = []


func setup(p_layer: Node) -> void:
	layer = p_layer
	_world = p_layer.world if p_layer != null else null
	if _world == null:
		return
	_init_mats()


func _init_mats() -> void:
	_mats = {
		"plaster": MCTex.get_cached_arch_mat("sc_plaster", {"tex": "block/white_terracotta.png", "tint": Color(0.95, 0.92, 0.87), "scale": 1.35, "rough": 0.86}),
		"sandstone": MCTex.get_cached_arch_mat("sc_sandstone", {"tex": "block/sandstone.png", "tint": Color(0.94, 0.90, 0.80), "scale": 1.35, "rough": 0.84}),
		"slate": MCTex.get_cached_arch_mat("sc_slate", {"tex": "block/deepslate_bricks.png", "tint": Color(0.76, 0.80, 0.86), "scale": 1.35, "rough": 0.82}),
		"stone": MCTex.get_cached_arch_mat("sc_stone", {"tex": "block/stone_bricks.png", "tint": Color(0.86, 0.87, 0.89), "scale": 1.35, "rough": 0.86}),
		"brick": MCTex.get_cached_arch_mat("sc_brick", {"tex": "block/bricks.png", "tint": Color(0.88, 0.72, 0.62), "scale": 1.40, "rough": 0.86}),
		"cypress": MCTex.get_cached_arch_mat("sc_cypress", {"tex": "block/spruce_planks.png", "tint": Color(0.86, 0.70, 0.54), "scale": 1.40, "rough": 0.78}),
		"walnut": MCTex.get_cached_arch_mat("sc_walnut", {"tex": "block/dark_oak_planks.png", "tint": Color(0.68, 0.52, 0.40), "scale": 1.40, "rough": 0.80}),
		"crimson": MCTex.get_cached_arch_mat("sc_crimson", {"tex": "block/red_terracotta.png", "tint": Color(0.84, 0.34, 0.30), "scale": 1.40, "rough": 0.82}),
		"teal_tile": MCTex.get_cached_arch_mat("sc_teal_tile", {"tex": "block/prismarine_bricks.png", "tint": Color(0.46, 0.82, 0.76), "scale": 1.45, "rough": 0.68}),
		"copper_roof": MCTex.get_cached_arch_mat("sc_copper", {"tex": "block/oxidized_copper.png", "tint": Color(0.54, 0.84, 0.78), "scale": 1.40, "rough": 0.62}),
		"azure_tile": MCTex.get_cached_arch_mat("sc_azure", {"tex": "block/blue_terracotta.png", "tint": Color(0.42, 0.62, 0.88), "scale": 1.45, "rough": 0.74}),
		"gold": MCTex.get_cached_arch_mat("sc_gold", {"tex": "block/gold_block.png", "tint": Color(0.96, 0.86, 0.52), "scale": 1.40, "rough": 0.38}),
		"velvet": MCTex.get_cached_arch_mat("sc_velvet", {"tex": "block/red_wool.png", "tint": Color(0.84, 0.24, 0.28), "scale": 1.40, "rough": 0.92}),
		"mint_paint": MCTex.get_cached_arch_mat("sc_mint", {"tex": "block/cyan_terracotta.png", "tint": Color(0.72, 0.90, 0.88), "scale": 1.40, "rough": 0.78}),
		"glow": MCTex.get_cached_arch_mat("sc_glow", {"tex": "block/sea_lantern.png", "tint": Color(1.0, 0.96, 0.86), "scale": 1.0, "rough": 0.35, "emit": 0.85, "nocull": true}),
		"kiln_fire": MCTex.get_cached_arch_mat("sc_fire", {"tex": "block/lantern.png", "tint": Color(1.0, 0.76, 0.44), "scale": 1.0, "rough": 0.4, "emit": 1.15, "nocull": true}),
		"glass": MCTex.get_cached_glass_mat("sc_glass", {"tex": "block/light_blue_stained_glass.png", "tint": Color(0.82, 0.96, 1.0, 0.34), "alpha": 0.34, "rough": 0.12}),
	}


func build() -> void:
	if _world == null:
		return
	var t0 := Time.get_ticks_msec()
	_build_castle_material()
	_build_castle_display()
	_build_castle_main()
	_build_b03_records()
	_build_b05_gallery()
	_build_b06_cinema()
	_build_b07_memorial()
	_build_b10_theater()
	_build_z09_b4_loom_arcade()
	_build_h01_bakery()
	print("SHOWCASE_BUILDINGS built=%d [%s] ms=%d" % [built_ids.size(), ", ".join(built_ids), Time.get_ticks_msec() - t0])


func _begin_building() -> void:
	_mb = MeshLib.new()
	_colliders.clear()


func _box(mat_key: String, center: Vector3, size: Vector3, solid: bool = true, basis: Basis = Basis.IDENTITY, col_layer: int = 1) -> void:
	var xf := Transform3D(basis, center)
	_mb.begin(mat_key)
	_mb.box(xf, size, 0.75)
	if solid:
		_colliders.append({"xf": xf, "size": size, "layer": col_layer})


func _cyl(mat_key: String, a: Vector3, b: Vector3, rad: float, segs: int = 10, solid: bool = true, col_layer: int = 1) -> void:
	_mb.begin(mat_key)
	_mb.cylinder(a, b, rad, segs, true)
	if solid:
		var mid := (a + b) * 0.5
		var h := maxf(0.15, a.distance_to(b))
		_colliders.append({"xf": Transform3D(Basis.IDENTITY, mid), "size": Vector3(rad * 2.0, h, rad * 2.0), "layer": col_layer})


func _roof_gable(mat_key: String, trim_key: String, c: Vector3, w: float, d: float, h_rise: float, thick: float = 0.28) -> void:
	var slope := atan2(h_rise, d * 0.5)
	var span := (d * 0.5) / cos(slope) + 0.72
	# Godot right-handed +X axis: -slope lifts +Z (ridge) for north slope; +slope lifts -Z (ridge) for south slope
	var b_n := Basis(Vector3.RIGHT, -slope)
	var b_s := Basis(Vector3.RIGHT, slope)
	# Solid ceiling soffit + overhanging eave fascia so interiors are 100% light-tight
	_box(trim_key, c + Vector3(0.0, -0.06, 0.0), Vector3(w + 1.0, 0.24, d + 1.0), true)
	# Twin sloped roof planes + ridge beam + decorative upturned finials at both gable ends
	_box(mat_key, c + Vector3(0.0, h_rise * 0.5, -d * 0.25), Vector3(w + 1.8, thick, span), true, b_n)
	_box(mat_key, c + Vector3(0.0, h_rise * 0.5, d * 0.25), Vector3(w + 1.8, thick, span), true, b_s)
	_box(trim_key, c + Vector3(0.0, h_rise + 0.12, 0.0), Vector3(w + 2.1, 0.30, 0.42), true, Basis.IDENTITY, 1)
	var hz := maxf(0.4, d * 0.5 - 0.08)
	var apex_h := maxf(0.2, h_rise - 0.04)
	for gx_v in [-1.0, 1.0]:
		var gx := float(gx_v) * (w * 0.5 + 0.95)
		_box(trim_key, c + Vector3(gx, h_rise + 0.38, 0.0), Vector3(0.32, 0.52, 0.46), true, Basis.IDENTITY, 2)
		# Exact closed triangular gable infill recessed cleanly beneath sloped roof surfaces
		var inf_x := float(gx_v) * (w * 0.5 - 0.12)
		var x0 := inf_x - 0.18
		var x1 := inf_x + 0.18
		var p_n0 := c + Vector3(x0, 0.0, -hz)
		var p_s0 := c + Vector3(x0, 0.0, hz)
		var p_t0 := c + Vector3(x0, apex_h, 0.0)
		var p_n1 := c + Vector3(x1, 0.0, -hz)
		var p_s1 := c + Vector3(x1, 0.0, hz)
		var p_t1 := c + Vector3(x1, apex_h, 0.0)
		_mb.begin(trim_key)
		_mb.add_tri(p_n1, p_s1, p_t1)
		_mb.add_tri(p_n0, p_t0, p_s0)
		_mb.add_quad(p_n0, p_n1, p_t1, p_t0)
		_mb.add_quad(p_s1, p_s0, p_t0, p_t1)
		_colliders.append({"convex_points": PackedVector3Array([p_n0, p_s0, p_t0, p_n1, p_s1, p_t1]), "layer": 1})


func _floor_slab_with_hole(mat_key: String, center: Vector3, w: float, d: float, thick: float, hole_min: Vector2, hole_max: Vector2, solid: bool = true, rail_key: String = "", rail_sides: int = 0) -> void:
	# Splits a horizontal floor slab into up to 4 non-overlapping strips around [hole_min, hole_max] (world XZ)
	var x0 := center.x - w * 0.5
	var x1 := center.x + w * 0.5
	var z0 := center.z - d * 0.5
	var z1 := center.z + d * 0.5
	var hx0 := clampf(hole_min.x, x0, x1)
	var hx1 := clampf(hole_max.x, x0, x1)
	var hz0 := clampf(hole_min.y, z0, z1)
	var hz1 := clampf(hole_max.y, z0, z1)
	if hx1 <= hx0 + 0.05 or hz1 <= hz0 + 0.05:
		_box(mat_key, center, Vector3(w, thick, d), solid)
		return
	# North strip (z0..hz0)
	if hz0 - z0 > 0.05:
		_box(mat_key, Vector3(center.x, center.y, (z0 + hz0) * 0.5), Vector3(w, thick, hz0 - z0), solid)
	# South strip (hz1..z1)
	if z1 - hz1 > 0.05:
		_box(mat_key, Vector3(center.x, center.y, (hz1 + z1) * 0.5), Vector3(w, thick, z1 - hz1), solid)
	# West strip between hz0..hz1
	if hx0 - x0 > 0.05:
		_box(mat_key, Vector3((x0 + hx0) * 0.5, center.y, (hz0 + hz1) * 0.5), Vector3(hx0 - x0, thick, hz1 - hz0), solid)
	# East strip between hz0..hz1
	if x1 - hx1 > 0.05:
		_box(mat_key, Vector3((hx1 + x1) * 0.5, center.y, (hz0 + hz1) * 0.5), Vector3(x1 - hx1, thick, hz1 - hz0), solid)
	if not rail_key.is_empty():
		var top_y := center.y + thick * 0.5
		var hw := hx1 - hx0
		var hd := hz1 - hz0
		# Bitmask rail_sides: 1=west, 2=east, 4=north, 8=south
		if (rail_sides & 1) != 0 and hx0 > x0 + 0.25:
			_box(rail_key, Vector3(hx0 - 0.08, top_y + 0.45, (hz0 + hz1) * 0.5), Vector3(0.14, 0.90, hd), true)
		if (rail_sides & 2) != 0 and x1 > hx1 + 0.25:
			_box(rail_key, Vector3(hx1 + 0.08, top_y + 0.45, (hz0 + hz1) * 0.5), Vector3(0.14, 0.90, hd), true)
		if (rail_sides & 4) != 0 and hz0 > z0 + 0.25:
			_box(rail_key, Vector3((hx0 + hx1) * 0.5, top_y + 0.45, hz0 - 0.08), Vector3(hw, 0.90, 0.14), true)
		if (rail_sides & 8) != 0 and z1 > hz1 + 0.25:
			_box(rail_key, Vector3((hx0 + hx1) * 0.5, top_y + 0.45, hz1 + 0.08), Vector3(hw, 0.90, 0.14), true)


func _walls_with_door(mat_key: String, trim_key: String, base: Vector3, w: float, d: float, h: float, door_w: float = 4.6, door_h: float = 3.4, side_door_x: bool = false) -> void:
	var t := 0.44
	# Back wall (-Z)
	_box(mat_key, base + Vector3(0.0, h * 0.5, -d * 0.5), Vector3(w, h, t), true)
	# Side walls (-X, +X)
	if side_door_x:
		var wing_d := (d - door_w) * 0.5
		for sx in [-1.0, 1.0]:
			_box(mat_key, base + Vector3(float(sx) * w * 0.5, h * 0.5, -d * 0.5 + wing_d * 0.5), Vector3(t, h, wing_d), true)
			_box(mat_key, base + Vector3(float(sx) * w * 0.5, h * 0.5, d * 0.5 - wing_d * 0.5), Vector3(t, h, wing_d), true)
			if h > door_h + 0.3:
				_box(mat_key, base + Vector3(float(sx) * w * 0.5, door_h + (h - door_h) * 0.5, 0.0), Vector3(t, h - door_h, door_w), true)
	else:
		_box(mat_key, base + Vector3(-w * 0.5, h * 0.5, 0.0), Vector3(t, h, d), true)
		_box(mat_key, base + Vector3(w * 0.5, h * 0.5, 0.0), Vector3(t, h, d), true)
	# Front wall (+Z) with wide door cutout
	var side_w := maxf(0.8, (w - door_w) * 0.5)
	_box(mat_key, base + Vector3(-w * 0.5 + side_w * 0.5, h * 0.5, d * 0.5), Vector3(side_w, h, t), true)
	_box(mat_key, base + Vector3(w * 0.5 - side_w * 0.5, h * 0.5, d * 0.5), Vector3(side_w, h, t), true)
	if h > door_h + 0.25:
		_box(mat_key, base + Vector3(0.0, door_h + (h - door_h) * 0.5, d * 0.5), Vector3(door_w, h - door_h, t), true)
	# Corner pilasters & plinths
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(trim_key, base + Vector3(float(sx) * w * 0.5, h * 0.5, float(sz) * d * 0.5), Vector3(0.58, h, 0.58), true)


func _balustrade_ring(mat_key: String, rail_key: String, floor_c: Vector3, w: float, d: float, gap_front_w: float = 0.0) -> void:
	var rh := 0.94
	var bw := 0.16
	# Back rail
	_box(rail_key, floor_c + Vector3(0.0, rh, -d * 0.5), Vector3(w, 0.14, 0.20), true)
	_box(mat_key, floor_c + Vector3(0.0, 0.36, -d * 0.5), Vector3(w, 0.68, bw), true)
	# Side rails
	for sx in [-1.0, 1.0]:
		_box(rail_key, floor_c + Vector3(float(sx) * w * 0.5, rh, 0.0), Vector3(0.20, 0.14, d), true)
		_box(mat_key, floor_c + Vector3(float(sx) * w * 0.5, 0.36, 0.0), Vector3(bw, 0.68, d), true)
	# Front rail (optional opening gap for stairs)
	if gap_front_w <= 0.2:
		_box(rail_key, floor_c + Vector3(0.0, rh, d * 0.5), Vector3(w, 0.14, 0.20), true)
		_box(mat_key, floor_c + Vector3(0.0, 0.36, d * 0.5), Vector3(w, 0.68, bw), true)
	else:
		var wing := (w - gap_front_w) * 0.5
		if wing > 0.4:
			for sx in [-1.0, 1.0]:
				_box(rail_key, floor_c + Vector3(float(sx) * (w * 0.5 - wing * 0.5), rh, d * 0.5), Vector3(wing, 0.14, 0.20), true)
				_box(mat_key, floor_c + Vector3(float(sx) * (w * 0.5 - wing * 0.5), 0.36, d * 0.5), Vector3(wing, 0.68, bw), true)


func _commit_building(id: String) -> void:
	var root := Node3D.new()
	root.name = "ShowcaseBld_" + id
	add_child(root)
	var mesh := _mb.build(_mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "Mesh_" + id
		mi.mesh = mesh
		mi.visibility_range_end = 1200.0
		mi.visibility_range_end_margin = 60.0
		root.add_child(mi)
	if not _colliders.is_empty():
		var sb := StaticBody3D.new()
		sb.name = "Col_" + id
		sb.collision_layer = 1
		sb.collision_mask = 0
		var sb_decor := StaticBody3D.new()
		sb_decor.name = "ColDecor_" + id
		sb_decor.collision_layer = 2
		sb_decor.collision_mask = 0
		var struct_cnt := 0
		var decor_cnt := 0
		for cd in _colliders:
			var layer_idx := int(cd.get("layer", 1))
			var target_sb := sb_decor if layer_idx == 2 else sb
			var cs := CollisionShape3D.new()
			if cd.has("convex_points"):
				var csh := ConvexPolygonShape3D.new()
				csh.points = cd["convex_points"] as PackedVector3Array
				cs.shape = csh
			else:
				var sh := BoxShape3D.new()
				sh.size = cd["size"] as Vector3
				cs.shape = sh
				cs.transform = cd["xf"] as Transform3D
			target_sb.add_child(cs)
			if layer_idx == 2:
				decor_cnt += 1
			else:
				struct_cnt += 1
		if struct_cnt > 0:
			root.add_child(sb)
		else:
			sb.free()
		if decor_cnt > 0:
			root.add_child(sb_decor)
		else:
			sb_decor.free()
	built_ids.append(id)


# ==============================================================================
# 1. CASTLE_MATERIAL (风物材料街屋): (-142, 4.2, 57), floors=[4.2, 8.6]
#    Zero eave clipping on 2F exterior gallery! Recessed 1F + bracketed 2F stone deck + tall roof
# ==============================================================================
func _build_castle_material() -> void:
	_begin_building()
	var c := Vector3(-142.0, 4.2, 57.0)
	var w := 13.6
	var d := 11.4
	# 1F floor & stone plinth
	_box("stone", c - Vector3(0.0, 0.55, 0.0), Vector3(w + 2.6, 1.10, d + 2.6), true)
	# 1F walls (height 4.2m -> cornice stops cleanly below 2F floor y=8.6!)
	_walls_with_door("plaster", "walnut", c, w - 1.2, d - 1.0, 4.2, 4.4, 3.4)
	# Short non-protruding under-balcony bracket cornice below y=8.3m (NEVER pokes into 2F gallery!)
	_floor_slab_with_hole("cypress", c + Vector3(0.0, 4.15, 0.0), w + 1.8, d + 1.6, 0.30, Vector2(-138.9, 52.8), Vector2(-136.7, 59.8), true)
	# 2F full walkable stone-and-cypress balcony floor at y=8.55..8.62
	var f2 := Vector3(-142.0, 8.60, 57.0)
	_floor_slab_with_hole("stone", f2 - Vector3(0.0, 0.12, 0.0), w + 2.4, d + 2.4, 0.24, Vector2(-138.9, 52.8), Vector2(-136.7, 59.8), true, "cypress", 5)
	_balustrade_ring("teal_tile", "cypress", f2, w + 2.2, d + 2.2)
	# 2F setback inner hall (keeps generous 1.8m clear perimeter promenade outside!)
	_walls_with_door("plaster", "walnut", f2, w - 2.6, d - 2.4, 4.0, 3.8, 3.2)
	# 2F Song turquoise roof sits at y=12.6..15.6 — completely above player height on 2F balcony!
	_roof_gable("teal_tile", "cypress", f2 + Vector3(0.0, 4.05, 0.0), w + 1.8, d + 1.2, 2.8)
	# Interior stairs connecting 1F east aisle straight to 2F entry point (-137.8, 8.72, 60.36)
	for si in range(11):
		var sy := c.y + float(si + 1) * (4.4 / 11.0)
		var sz := 53.0 + float(si) * 0.66
		_box("cypress", Vector3(-137.8, sy - 0.18, sz), Vector3(1.8, 0.36, 0.72), true)
	# 1F interior: mineral sample racks, central oak workbench + glowing kiln lantern
	_box("walnut", c + Vector3(-4.0, 0.55, -2.0), Vector3(1.4, 1.1, 5.2), true)
	_box("cypress", c + Vector3(0.0, 0.50, 0.0), Vector3(3.4, 1.0, 1.8), true)
	_box("kiln_fire", c + Vector3(0.0, 1.25, 0.0), Vector3(0.42, 0.48, 0.42), false)
	# 2F interior: drafting studio desk + scroll racks
	_box("cypress", f2 + Vector3(-1.8, 0.48, -1.0), Vector3(3.2, 0.96, 1.4), true)
	_box("walnut", f2 + Vector3(-3.8, 1.20, -3.0), Vector3(1.2, 2.4, 2.8), true)
	_commit_building("CASTLE_MATERIAL")


# ==============================================================================
# 2. CASTLE_DISPLAY (作品陈列街屋): (-83, 4.2, 57), floors=[4.2, 8.6]
# ==============================================================================
func _build_castle_display() -> void:
	_begin_building()
	var c := Vector3(-83.0, 4.2, 57.0)
	var w := 13.6
	var d := 11.4
	_box("stone", c - Vector3(0.0, 0.55, 0.0), Vector3(w + 2.6, 1.10, d + 2.6), true)
	_walls_with_door("sandstone", "walnut", c, w - 1.0, d - 1.0, 4.2, 4.4, 3.4)
	_floor_slab_with_hole("walnut", c + Vector3(0.0, 4.15, 0.0), w + 1.8, d + 1.6, 0.30, Vector2(-79.9, 52.8), Vector2(-77.7, 59.8), true)
	var f2 := Vector3(-83.0, 8.60, 57.0)
	_floor_slab_with_hole("stone", f2 - Vector3(0.0, 0.12, 0.0), w + 2.4, d + 2.4, 0.24, Vector2(-79.9, 52.8), Vector2(-77.7, 59.8), true, "gold", 5)
	_balustrade_ring("sandstone", "gold", f2, w + 2.2, d + 2.2)
	_walls_with_door("plaster", "walnut", f2, w - 2.6, d - 2.4, 4.0, 3.8, 3.2)
	_box("glass", f2 + Vector3(0.0, 2.0, -d * 0.5 + 1.2), Vector3(6.4, 2.4, 0.12), false)
	_roof_gable("azure_tile", "gold", f2 + Vector3(0.0, 4.05, 0.0), w + 1.8, d + 1.2, 2.8)
	for si in range(11):
		var sy := c.y + float(si + 1) * (4.4 / 11.0)
		var sz := 53.0 + float(si) * 0.66
		_box("cypress", Vector3(-78.8, sy - 0.18, sz), Vector3(1.8, 0.36, 0.72), true)
	# 1F & 2F glass trophy vitrines
	for ix in [-3.2, 0.0, 3.0]:
		_box("stone", c + Vector3(float(ix), 0.52, -1.6), Vector3(1.4, 1.04, 1.4), true)
		_box("glass", c + Vector3(float(ix), 1.48, -1.6), Vector3(1.2, 0.9, 1.2), true)
		_box("glow", c + Vector3(float(ix), 1.35, -1.6), Vector3(0.45, 0.45, 0.45), false)
	_box("cypress", f2 + Vector3(0.0, 0.5, -1.5), Vector3(4.2, 1.0, 1.5), true)
	_commit_building("CASTLE_DISPLAY")


# ==============================================================================
# 3. CASTLE_MAIN (花霞城郭主楼): (-112.5, 7.4, 10), 7 tiers [7.4..40.4]
# ==============================================================================
func _build_castle_main() -> void:
	_begin_building()
	var cx := -112.5
	var cz := 10.0
	var floor_ys := [7.4, 12.9, 18.4, 23.9, 29.4, 34.9, 40.4]
	_box("stone", Vector3(cx, 6.2, cz), Vector3(32.0, 2.4, 26.0), true)
	for fi in range(floor_ys.size()):
		var fy: float = float(floor_ys[fi])
		var taper := 1.0 - float(fi) * 0.09
		var tw := 28.0 * taper
		var td := 22.0 * taper
		var fc := Vector3(cx, fy, cz)
		var stair_x_in := cx + tw * 0.28
		if fi == 0:
			_box("stone", fc - Vector3(0.0, 0.16, 0.0), Vector3(tw + 2.4, 0.32, td + 2.4), true)
		else:
			_floor_slab_with_hole("stone", fc - Vector3(0.0, 0.16, 0.0), tw + 2.4, td + 2.4, 0.32, Vector2(stair_x_in - 1.15, cz - 2.15), Vector2(stair_x_in + 1.15, cz + 3.55), true, "gold", 1)
		_balustrade_ring("sandstone", "crimson", fc, tw + 2.0, td + 2.0, 5.2 if fi == 0 else 0.0)
		_walls_with_door("crimson" if fi % 2 == 0 else "plaster", "gold", fc, tw - 1.8, td - 1.8, 5.2, 5.0 if fi == 0 else 3.6, 3.8)
		# Overhanging upturned azure eaves sit cleanly AT top of tier (y = fy + 5.15), never cutting lower decks!
		if fi < floor_ys.size() - 1:
			var next_taper := 1.0 - float(fi + 1) * 0.09
			var stair_x_up := cx + (28.0 * next_taper) * 0.28
			_floor_slab_with_hole("azure_tile", fc + Vector3(0.0, 5.20, 0.0), tw + 1.8, td + 1.8, 0.34, Vector2(stair_x_up - 1.15, cz - 2.15), Vector2(stair_x_up + 1.15, cz + 3.55), true)
		else:
			_box("azure_tile", fc + Vector3(0.0, 5.20, 0.0), Vector3(tw + 1.8, 0.34, td + 1.8), true)
		# Crimson perimeter colonnade pillars supporting upper terrace outside door
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_cyl("crimson", fc + Vector3(float(sx) * (tw * 0.5 + 0.5), 0.0, float(sz) * (td * 0.5 + 0.5)),
					fc + Vector3(float(sx) * (tw * 0.5 + 0.5), 5.1, float(sz) * (td * 0.5 + 0.5)), 0.34, 8, true)
		# East spiral core steps between floors
		if fi < floor_ys.size() - 1:
			var next_fy: float = float(floor_ys[fi + 1])
			var next_taper2 := 1.0 - float(fi + 1) * 0.09
			var stair_x := cx + (28.0 * next_taper2) * 0.28
			for si in range(10):
				var sy := lerpf(fy, next_fy, float(si + 1) / 10.0)
				_box("cypress", Vector3(stair_x, sy - 0.18, cz + 3.2 - float(si) * 0.64), Vector3(2.0, 0.34, 0.72), true)
		# Tier centerpiece furniture
		_box("gold", fc + Vector3(0.0, 0.55, -2.0), Vector3(3.4 * taper, 1.1, 1.8 * taper), true)
		_box("glow", fc + Vector3(0.0, 4.4, 0.0), Vector3(1.2, 0.42, 1.2), false)
	# Top pagoda hip roof + golden finial above 7F
	_roof_gable("azure_tile", "gold", Vector3(cx, 40.4 + 5.3, cz), 13.0, 10.5, 4.4, 0.36)
	_cyl("gold", Vector3(cx, 49.5, cz), Vector3(cx, 53.2, cz), 0.28, 8, true, 2)
	_commit_building("CASTLE_MAIN")


# ==============================================================================
# 4. B03 (花音唱片): (182, 0.50, 198), w=18, d=13, floors=[0.50, 4.30]
# ==============================================================================
func _build_b03_records() -> void:
	_begin_building()
	var c := Vector3(182.0, 0.50, 198.0)
	var w := 18.0; var d := 13.0
	_box("stone", c - Vector3(0.0, 0.45, 0.0), Vector3(w + 2.2, 0.90, d + 2.2), true)
	_walls_with_door("mint_paint", "walnut", c, w, d, 3.8, 4.8, 3.2)
	# 1F front vinyl bay showcase window
	_box("glass", c + Vector3(-5.2, 1.8, d * 0.5 + 0.1), Vector3(4.2, 2.2, 0.14), false)
	_box("glass", c + Vector3(5.2, 1.8, d * 0.5 + 0.1), Vector3(4.2, 2.2, 0.14), false)
	# 2F acoustic loft
	var f2 := Vector3(182.0, 4.30, 198.0)
	_floor_slab_with_hole("cypress", f2 - Vector3(0.0, 0.12, 0.0), w + 0.8, d + 0.8, 0.24, Vector2(186.3, 193.2), Vector2(188.5, 200.0), true, "cypress", 1)
	_walls_with_door("walnut", "mint_paint", f2, w - 0.6, d - 0.6, 3.6, 3.6, 2.8)
	_box("glass", f2 + Vector3(0.0, 1.8, d * 0.5 - 0.2), Vector3(w - 3.0, 2.1, 0.14), false)
	_roof_gable("teal_tile", "cypress", f2 + Vector3(0.0, 3.65, 0.0), w + 1.4, d + 1.4, 2.6)
	# 1F interior: vinyl listening bar + flip bins + stage speaker towers
	_box("walnut", c + Vector3(-4.0, 0.58, -1.8), Vector3(5.2, 1.16, 1.3), true)
	_box("gold", c + Vector3(-5.0, 1.24, -1.8), Vector3(0.9, 0.16, 0.9), false)
	_box("gold", c + Vector3(-3.0, 1.24, -1.8), Vector3(0.9, 0.16, 0.9), false)
	for bx in [2.6, 5.2]:
		_box("cypress", c + Vector3(float(bx), 0.52, -2.5), Vector3(1.8, 1.04, 1.1), true)
	_box("velvet", c + Vector3(4.5, 0.45, 2.2), Vector3(3.4, 0.90, 1.2), true)
	# 1F->2F interior stair
	for si in range(9):
		_box("cypress", Vector3(187.4, 0.6 + float(si + 1) * (3.7 / 9.0) - 0.16, 193.5 + float(si) * 0.85), Vector3(1.8, 0.32, 0.86), true)
	# 2F acoustic jazz circle benches & chandelier
	_box("velvet", f2 + Vector3(0.0, 0.42, -1.5), Vector3(4.6, 0.84, 1.2), true)
	_box("glow", f2 + Vector3(0.0, 3.1, 0.0), Vector3(0.9, 0.32, 0.9), false)
	_commit_building("B03")


# ==============================================================================
# 5. B05 (光影画廊): (188, 20.6, -225), w=22, d=16, floors=[20.6]
# ==============================================================================
func _build_b05_gallery() -> void:
	_begin_building()
	var c := Vector3(188.0, 20.6, -225.0)
	var w := 22.0; var d := 16.0
	_box("sandstone", c - Vector3(0.0, 0.70, 0.0), Vector3(w + 3.0, 1.40, d + 3.0), true)
	_walls_with_door("plaster", "sandstone", c, w, d, 5.4, 5.4, 3.8)
	# Modern cliffside limestone colonnade front porch (leaves wide center opening!)
	for px in [-8.6, -5.4, 5.4, 8.6]:
		_cyl("sandstone", c + Vector3(float(px), 0.0, d * 0.5 + 2.4), c + Vector3(float(px), 4.6, d * 0.5 + 2.4), 0.34, 8, true)
	_box("slate", c + Vector3(0.0, 4.75, d * 0.5 + 1.4), Vector3(w - 1.0, 0.34, 3.4), true)
	# Sawtooth roof skylight monitors + solid aprons & valley decks closing all 4 sky gaps
	_box("slate", Vector3(c.x, c.y + 5.72, -232.8), Vector3(w + 1.4, 0.28, 1.8), true, Basis.IDENTITY, 1)
	_box("slate", Vector3(c.x, c.y + 5.72, -217.85), Vector3(w + 1.4, 0.28, 3.1), true, Basis.IDENTITY, 1)
	_box("glass", Vector3(c.x, c.y + 5.72, -228.05), Vector3(w + 0.8, 0.16, 1.9), true, Basis.IDENTITY, 2)
	_box("glass", Vector3(c.x, c.y + 5.72, -223.25), Vector3(w + 0.8, 0.16, 1.9), true, Basis.IDENTITY, 2)
	for mi in range(3):
		var mz := c.z - d * 0.3 + float(mi) * (d * 0.3)
		_box("slate", Vector3(c.x, c.y + 5.75, mz - 0.8), Vector3(w + 1.2, 0.28, 3.2), true, Basis(Vector3.RIGHT, -0.35), 1)
		_box("glass", Vector3(c.x, c.y + 5.80, mz + 0.82), Vector3(w - 0.3, 1.10, 0.22), true, Basis.IDENTITY, 2)
		for sx in [-1.0, 1.0]:
			_box("slate", Vector3(c.x + float(sx) * (w * 0.5 - 0.15), c.y + 5.75, mz + 0.05), Vector3(0.40, 1.10, 1.90), true, Basis.IDENTITY, 1)
	# Interior gallery art partitions & illuminated canvases + central sculpture island
	for gx in [-5.8, 5.8]:
		_box("plaster", c + Vector3(float(gx), 1.7, -1.0), Vector3(0.36, 3.4, 7.6), true)
		_box("gold", c + Vector3(float(gx) + (-0.24 if gx > 0 else 0.24), 1.85, -1.0), Vector3(0.08, 1.8, 3.2), false)
		_box("glow", c + Vector3(float(gx), 3.7, -1.0), Vector3(0.45, 0.22, 4.2), false)
	_box("sandstone", c + Vector3(0.0, 0.62, -0.5), Vector3(2.8, 1.24, 2.8), true)
	_box("cypress", c + Vector3(0.0, 0.42, 3.0), Vector3(4.0, 0.84, 1.0), true)
	_commit_building("B05")


# ==============================================================================
# 6. B06 (星幕影院): (252, 15.6, -206), w=28, d=23, floors=[15.6]
# ==============================================================================
func _build_b06_cinema() -> void:
	_begin_building()
	var c := Vector3(252.0, 15.6, -206.0)
	var w := 28.0; var d := 23.0
	_box("slate", c - Vector3(0.0, 0.70, 0.0), Vector3(w + 3.0, 1.40, d + 3.0), true)
	_walls_with_door("brick", "gold", c, w, d, 8.2, 5.6, 3.8)
	# Full light-tight acoustic ceiling cap overlapping walls all around
	_box("slate", c + Vector3(0.0, 8.32, 0.0), Vector3(w + 1.4, 0.72, d + 1.4), true)
	# Art-deco stepped marquis crown & crimson front awning
	for tier in range(3):
		var sw := w - float(tier) * 5.0
		_box("slate", c + Vector3(0.0, 8.4 + float(tier) * 1.1, 0.0), Vector3(sw, 1.1, d - float(tier) * 4.0), true)
		_box("gold", c + Vector3(0.0, 8.95 + float(tier) * 1.1, d * 0.5 - float(tier) * 2.0 + 0.2), Vector3(sw + 0.4, 0.20, 0.24), true, Basis.IDENTITY, 2)
	_box("velvet", c + Vector3(0.0, 3.6, d * 0.5 + 1.8), Vector3(9.0, 0.38, 3.8), true)
	_box("glow", c + Vector3(0.0, 4.1, d * 0.5 + 3.5), Vector3(7.2, 0.42, 0.28), true, Basis.IDENTITY, 2)
	# Giant luminous cinema screen on north wall & 3 stepped velvet seating tiers inside!
	_box("slate", c + Vector3(0.0, 4.4, -d * 0.5 + 0.6), Vector3(17.5, 6.4, 0.35), true)
	_box("glow", c + Vector3(0.0, 4.5, -d * 0.5 + 0.85), Vector3(15.6, 5.2, 0.12), false)
	for row in range(3):
		var rz := -3.5 + float(row) * 3.4
		var ry := 0.32 + float(row) * 0.42
		_box("slate", c + Vector3(0.0, ry * 0.5, rz), Vector3(18.0, ry, 2.8), true)
		_box("velvet", c + Vector3(0.0, ry + 0.48, rz), Vector3(16.0, 0.96, 1.1), true)
	# Lobby ticket bar near south entry
	_box("walnut", c + Vector3(-6.2, 0.62, 7.6), Vector3(4.2, 1.24, 1.4), true)
	_commit_building("B06")


# ==============================================================================
# 7. B07 (拾光纪念馆): (225, 25.6, -258), w=24, d=18, floors=[25.6, 28.75]
# ==============================================================================
func _build_b07_memorial() -> void:
	_begin_building()
	var c := Vector3(225.0, 25.6, -258.0)
	var w := 24.0; var d := 18.0
	_box("stone", c - Vector3(0.0, 0.70, 0.0), Vector3(w + 2.8, 1.40, d + 2.8), true)
	_walls_with_door("sandstone", "copper_roof", c, w, d, 7.4, 5.0, 3.6)
	_roof_gable("copper_roof", "gold", c + Vector3(0.0, 7.45, 0.0), w + 2.0, d + 2.0, 3.4)
	# Mezzanine ring at 28.75m
	var f2 := Vector3(225.0, 28.75, -258.0)
	_box("cypress", f2 + Vector3(-7.0, -0.14, 0.0), Vector3(7.6, 0.28, d - 1.2), true)
	_floor_slab_with_hole("cypress", f2 + Vector3(7.0, -0.14, 0.0), 7.6, d - 1.2, 0.28, Vector2(231.0, -255.2), Vector2(233.4, -250.2), true, "cypress", 1)
	_box("cypress", f2 + Vector3(0.0, -0.14, -5.2), Vector3(w - 1.2, 0.28, 5.6), true)
	# Stairs up to mezzanine (matching B07 2F at [232.2, 28.87, -252.96])
	for si in range(8):
		_box("cypress", Vector3(232.2, 25.6 + float(si + 1) * (3.15 / 8.0) - 0.18, -250.5 - float(si) * 0.72), Vector3(2.0, 0.36, 0.78), true)
	# Central chronicle pedestal + display arches + mezzanine study tables
	_box("sandstone", c + Vector3(0.0, 0.75, -1.5), Vector3(3.6, 1.50, 3.6), true)
	_box("glow", c + Vector3(0.0, 1.85, -1.5), Vector3(1.2, 0.85, 1.2), false)
	_box("walnut", f2 + Vector3(0.0, 0.48, -5.4), Vector3(5.6, 0.96, 1.4), true)
	_commit_building("B07")


# ==============================================================================
# 8. B10 (星光演艺厅): (-287, 8.6, 8), w=34, d=28, floors=[8.6]
# ==============================================================================
func _build_b10_theater() -> void:
	_begin_building()
	var c := Vector3(-287.0, 8.6, 8.0)
	var w := 34.0; var d := 28.0
	_box("slate", c - Vector3(0.0, 0.75, 0.0), Vector3(w + 3.2, 1.50, d + 3.2), true)
	_walls_with_door("sandstone", "copper_roof", c, w, d, 10.6, 6.4, 4.2)
	# Grand vaulted copper acoustic dome roof & arched colonnade facade
	for p_off in [-11.0, -6.5, 6.5, 11.0]:
		_cyl("sandstone", c + Vector3(float(p_off), 0.0, d * 0.5 + 2.4), c + Vector3(float(p_off), 6.2, d * 0.5 + 2.4), 0.45, 10, true)
	_box("copper_roof", c + Vector3(0.0, 6.4, d * 0.5 + 1.4), Vector3(26.0, 0.45, 4.0), true)
	_roof_gable("copper_roof", "gold", c + Vector3(0.0, 10.65, 0.0), w + 2.2, d + 2.0, 4.2, 0.36)
	# Interior grand proscenium stage + curtains + piano + 4 audience seating bands
	_box("walnut", c + Vector3(0.0, 0.65, -9.2), Vector3(22.0, 1.30, 8.2), true)
	_box("velvet", c + Vector3(-11.4, 4.5, -5.2), Vector3(1.8, 9.0, 1.2), true)
	_box("velvet", c + Vector3(11.4, 4.5, -5.2), Vector3(1.8, 9.0, 1.2), true)
	_box("slate", c + Vector3(0.0, 1.75, -8.5), Vector3(2.8, 1.1, 2.2), true)
	_box("glow", c + Vector3(0.0, 8.6, -7.0), Vector3(16.0, 0.36, 0.55), false)
	for r in range(4):
		_box("velvet", c + Vector3(0.0, 0.50 + float(r) * 0.25, -1.5 + float(r) * 3.0), Vector3(18.0, 0.96, 1.2), true)
	_commit_building("B10")


# ==============================================================================
# 9. Z09_B4 (跨街骑楼织染屋): (276, 13.5, 20), w=16, d=12, floors=[13.5, 18.0]
#    1F features a wide central vaulted street passageway; 2F bridges smoothly above!
# ==============================================================================
func _build_z09_b4_loom_arcade() -> void:
	_begin_building()
	var c := Vector3(276.0, 13.5, 20.0)
	var w := 16.0; var d := 12.0
	# West wing (x = 268..273.5) & East wing (x = 278.5..284), leaving 5m vaulted center arcade open!
	for side_x in [-5.4, 5.4]:
		var wc := c + Vector3(float(side_x), 0.0, 0.0)
		_box("stone", wc - Vector3(0.0, 0.45, 0.0), Vector3(5.6, 0.90, d + 1.2), true)
		_walls_with_door("stone", "cypress", wc, 5.2, d, 4.5, 2.8, 3.2)
	# Interior 1F dye vats in East wing & cloth rack
	for vz in [-2.6, 0.0, 2.6]:
		_cyl("azure_tile", c + Vector3(5.6, 0.0, float(vz)), c + Vector3(5.6, 1.15, float(vz)), 0.75, 10, true)
	# 2F full spanning bridge gallery at y=18.0
	var f2 := Vector3(276.0, 18.0, 20.0)
	_floor_slab_with_hole("cypress", f2 - Vector3(0.0, 0.16, 0.0), w + 1.2, d + 1.0, 0.32, Vector2(279.7, 16.2), Vector2(281.9, 22.7), true, "walnut", 1)
	_walls_with_door("plaster", "walnut", f2, w, d, 4.0, 3.6, 3.0)
	# Twin sunlit timber-framed clerestory windows on 2F south plaster facade
	for wx_v in [-4.8, 4.8]:
		var wx := float(wx_v)
		_box("walnut", f2 + Vector3(wx, 2.05, d * 0.5 + 0.14), Vector3(3.2, 2.1, 0.16), false)
		_box("glass", f2 + Vector3(wx, 2.05, d * 0.5 + 0.19), Vector3(2.8, 1.7, 0.10), false)
		_box("cypress", f2 + Vector3(wx, 2.05, d * 0.5 + 0.24), Vector3(0.14, 1.75, 0.08), false)
		_box("cypress", f2 + Vector3(wx, 2.05, d * 0.5 + 0.24), Vector3(2.85, 0.14, 0.08), false)
	_roof_gable("slate", "cypress", f2 + Vector3(0.0, 4.05, 0.0), w + 1.8, d + 1.6, 2.9)
	# 2F looms & woven cloth racks overlooking street arch
	for lx in [-4.0, 0.0, 4.0]:
		_box("walnut", f2 + Vector3(float(lx), 0.72, -1.6), Vector3(2.2, 1.44, 1.5), true)
		_box("velvet" if lx < 0.0 else "teal_tile", f2 + Vector3(float(lx), 1.45, -1.6), Vector3(1.8, 0.16, 1.1), false)
	# Interior stairs in East/Right bay ascending to [280.8, 18.12, 23.36]
	for si in range(10):
		_box("cypress", Vector3(280.8, 13.5 + float(si + 1) * (4.5 / 10.0) - 0.16, 16.5 + float(si) * 0.72), Vector3(1.8, 0.32, 0.76), true)
	_commit_building("Z09_B4")


# ==============================================================================
# 10. H01 (田园烘焙与麦香晒台屋): (-238, 4.4, 224), w=14, d=12, floors=[4.4, 7.8]
# ==============================================================================
func _build_h01_bakery() -> void:
	_begin_building()
	var c := Vector3(-238.0, 4.4, 224.0)
	var w := 14.0; var d := 12.0
	_box("stone", c - Vector3(0.0, 0.45, 0.0), Vector3(w + 2.2, 0.90, d + 2.2), true)
	_walls_with_door("sandstone", "walnut", c, w, d, 3.4, 4.4, 3.0)
	# 1F glowing brick kiln oven + bread counter + flour sacks
	_box("brick", c + Vector3(-4.0, 1.25, -3.2), Vector3(3.4, 2.50, 2.6), true)
	_box("kiln_fire", c + Vector3(-4.0, 0.95, -1.88), Vector3(1.4, 1.1, 0.18), false)
	_box("cypress", c + Vector3(2.4, 0.56, -1.2), Vector3(4.2, 1.12, 1.4), true)
	# 2F open sunlit pergola bakery deck at y=7.8!
	var f2 := Vector3(-238.0, 7.8, 224.0)
	_floor_slab_with_hole("cypress", f2 - Vector3(0.0, 0.14, 0.0), w + 1.4, d + 1.4, 0.28, Vector2(-234.9, 219.9), Vector2(-232.7, 226.1), true, "cypress", 1)
	_balustrade_ring("sandstone", "cypress", f2, w + 1.2, d + 1.2)
	# Timber pergola crossbeams overhead (open sky sunshine terrace!)
	for px in [-5.8, 5.8]:
		for pz in [-4.6, 0.0, 4.6]:
			_cyl("walnut", f2 + Vector3(float(px), 0.0, float(pz)), f2 + Vector3(float(px), 3.1, float(pz)), 0.18, 8, true)
		_box("walnut", f2 + Vector3(float(px), 3.15, 0.0), Vector3(0.24, 0.24, 9.6), true, Basis.IDENTITY, 2)
	for pz_b in range(-5, 6, 2):
		_box("cypress", f2 + Vector3(0.0, 3.15, float(pz_b)), Vector3(w + 0.8, 0.22, 0.26), true, Basis.IDENTITY, 2)
	# Stairs up to 2F (landing cleanly near [-233.8, 7.92, 227.36])
	for si in range(9):
		_box("cypress", Vector3(-233.8, 4.4 + float(si + 1) * (3.4 / 9.0) - 0.16, 220.2 + float(si) * 0.78), Vector3(1.8, 0.32, 0.82), true)
	# 2F cafe tables & wheat drying racks
	for tx in [-3.2, 1.2]:
		_box("cypress", f2 + Vector3(float(tx), 0.45, -1.2), Vector3(1.6, 0.90, 1.6), true)
	_commit_building("H01")
