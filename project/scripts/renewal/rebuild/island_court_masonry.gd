extends RefCounted
## S2 水庭与各级石坪的可见衬砌。池沿、池底和桥口可从同一网格重建碰撞。

const MeshLib := preload("res://scripts/renewal/mesh_lib.gd")
const MCTex := preload("res://scripts/renewal/restyle/mc_tex.gd")
const GARDEN_CENTER := Vector2(34.0, 57.0)
const GARDEN_RADII := Vector2(14.0, 17.0)
const GARDEN_BED_Y := 48.015
const SPRING_CENTER := Vector2(50.7, 36.1)
const SPRING_BED_Y := 48.30
const SPRING_WATER_Y := 48.58
const SPRING_INNER_SIZE := 4.04
const SEGMENTS := 64

var _island: Node3D
var _root: Node3D
var _materials: Dictionary


func build(court: Node3D, island: Node3D) -> void:
	_island = island
	_root = Node3D.new()
	_root.name = "CourtyardMasonry"
	court.add_child(_root)
	_materials = {
		"paving": MCTex.make_arch_mat({"tex": "block/stone_bricks.png", "scale": 1.0, "rough": 0.87}),
		"coping": MCTex.make_arch_mat({"tex": "block/polished_andesite.png", "scale": 0.74, "rough": 0.80}),
		"bed": MCTex.make_arch_mat({"tex": "block/deepslate_bricks.png", "scale": 1.15,
			"tint": Color(0.91, 1.02, 1.05), "rough": 0.89}),
	}
	_back_paving()
	_build_spring()
	_build_garden()
	_join_east_court()
	_back_bridge_joints()


func _back_paving() -> void:
	var mesh := MeshLib.new()
	mesh.begin("paving")
	for node in _island.get_children():
		if node is MeshInstance3D and node.has_meta("paving_collision"):
			var footprint: AABB = node.global_transform * node.get_aabb()
			var center := footprint.get_center()
			center.y = footprint.end.y - 0.15
			# The authored 2 m pavers leave 15 mm joints. Back them with stone
			# just below the finish, leaving the tile relief legible.
			mesh.box(Transform3D(Basis.IDENTITY, center),
				Vector3(footprint.size.x + 0.021, 0.255, footprint.size.z + 0.021))
	_commit(mesh, "PavingUnderlay")


func _build_spring() -> void:
	var floor := MeshLib.new()
	_box(floor, "paving", SPRING_CENTER, 48.022, Vector2(6.48, 6.48), 0.58)
	_commit(floor, "SwordSpringApron", true)
	var basin := MeshLib.new()
	_box(basin, "bed", SPRING_CENTER, SPRING_BED_Y, Vector2(4.76, 4.76), 0.53)
	_commit(basin, "SwordSpringBed", true)
	var walls := MeshLib.new()
	for side: float in [-1.0, 1.0]:
		for band in [["paving", 48.78, 0.50], ["coping", 48.92, 0.14]]:
			_box(walls, band[0], SPRING_CENTER + Vector2(2.20 * side, 0.0),
				band[1], Vector2(0.36, 4.76), band[2])
			_box(walls, band[0], SPRING_CENTER + Vector2(0.0, 2.20 * side),
				band[1], Vector2(4.04, 0.36), band[2])
	_commit(walls, "SwordSpringWallsAndCoping", true)


func _build_garden() -> void:
	var bed := MeshLib.new()
	bed.begin("bed")
	var low := GARDEN_BED_Y - 0.84
	for i in range(SEGMENTS):
		var a := _ellipse(i, 0.86)
		var b := _ellipse(i + 1, 0.86)
		_face(bed, _point(GARDEN_CENTER, GARDEN_BED_Y), _point(a, GARDEN_BED_Y),
			_point(b, GARDEN_BED_Y), Vector3.UP)
		_face(bed, _point(GARDEN_CENTER, low), _point(a, low), _point(b, low), Vector3.DOWN)
		_side(bed, a, b, low, GARDEN_BED_Y, (a + b) * 0.5 - GARDEN_CENTER)
	_commit(bed, "EastWaterGardenBed", true)

	var bank := MeshLib.new()
	for i in range(SEGMENTS):
		var a := _ellipse(i, 0.46)
		var b := _ellipse(i + 1, 0.46)
		var outer_a := _ellipse(i, 1.43)
		var outer_b := _ellipse(i + 1, 1.43)
		bank.begin("paving")
		_wedge(bank, a, b, outer_a, outer_b, low, 48.025)
	_commit(bank, "EastWaterGardenBank", true)

	var coping := MeshLib.new()
	coping.begin("coping")
	for i in range(SEGMENTS):
		var a := _ellipse(i, -0.045)
		var b := _ellipse(i + 1, -0.045)
		var opening := minf(a.x, b.x) <= GARDEN_CENTER.x + 1.75 and maxf(a.x, b.x) >= GARDEN_CENTER.x - 1.75
		var top := 48.026 if opening else 48.30
		_wedge(coping, a, b, _ellipse(i, 0.49), _ellipse(i + 1, 0.49), GARDEN_BED_Y - 0.12, top)
	_commit(coping, "EastWaterGardenCoping", true)


func _join_east_court() -> void:
	var path := MeshLib.new()
	path.begin("paving")
	# Between depths 52 and 64 the eastern hall terminates at width 50 m.
	# Close that gap, then taper the connector into the annular bank.
	var start := 51.70
	var finish := 69.0
	var segments := 36
	for i in range(segments):
		var d0 := lerpf(start, finish, float(i) / segments)
		var d1 := lerpf(start, finish, float(i + 1) / segments)
		var w0 := _east_edge_width(d0)
		var w1 := _east_edge_width(d1)
		var end0 := lerpf(50.55, w0 + 0.42, smoothstep(64.15, finish, d0))
		var end1 := lerpf(50.55, w1 + 0.42, smoothstep(64.15, finish, d1))
		_wedge(path, Vector2(w0, d0), Vector2(w1, d1),
			Vector2(end0, d0), Vector2(end1, d1), 47.14, 48.009)
	_commit(path, "EastHallPavingJoin", true)


func _east_edge_width(depth: float) -> float:
	var position := (depth - GARDEN_CENTER.y) / GARDEN_RADII.y
	return GARDEN_CENTER.x + GARDEN_RADII.x * sqrt(maxf(0.0, 1.0 - position * position)) + 0.71


func _back_bridge_joints() -> void:
	var joints := MeshLib.new()
	# The bridge begins and ends over these low, solid masonry shoulders.
	_box(joints, "paving", Vector2(14.04, 14.5), 48.021, Vector2(3.05, 3.35), 0.53)
	_box(joints, "paving", Vector2(26.5, 14.5), 48.017, Vector2(2.6, 3.35), 0.53)
	_box(joints, "paving", Vector2(34.0, 39.3), 48.021, Vector2(3.38, 2.4), 0.52)
	_box(joints, "paving", Vector2(34.0, 76.2), 48.02, Vector2(3.40, 2.2), 0.52)
	_box(joints, "paving", Vector2(16.5, 12.57), 47.982, Vector2(6.8, 0.92), 0.40)
	_box(joints, "paving", Vector2(16.5, 16.51), 47.982, Vector2(6.8, 0.97), 0.40)
	_commit(joints, "MasonryBridgeJoints", true)


func _box(mesh: RefCounted, material: String, center: Vector2, top: float, size: Vector2, thickness: float) -> void:
	mesh.begin(material)
	mesh.box(Transform3D(Basis.IDENTITY, _point(center, top - thickness * 0.5)),
		Vector3(size.y, thickness, size.x))


static func _ellipse(index: int, extra: float) -> Vector2:
	var angle := TAU * float(index % SEGMENTS) / SEGMENTS
	return GARDEN_CENTER + Vector2(cos(angle), sin(angle)) * (GARDEN_RADII + Vector2.ONE * extra)


func _point(at: Vector2, height: float) -> Vector3:
	return _island.wp(at.x, at.y, height)


func _wedge(mesh: RefCounted, a: Vector2, b: Vector2, outer_a: Vector2, outer_b: Vector2, low: float, high: float) -> void:
	_quad(mesh, _point(a, high), _point(b, high), _point(outer_b, high), _point(outer_a, high), Vector3.UP)
	_quad(mesh, _point(a, low), _point(b, low), _point(outer_b, low), _point(outer_a, low), Vector3.DOWN)
	var outward := (a + b) * 0.5 - GARDEN_CENTER
	_side(mesh, outer_a, outer_b, low, high, outward)
	_side(mesh, a, b, low, high, -outward)
	_side(mesh, a, outer_a, low, high, a - b)
	_side(mesh, b, outer_b, low, high, b - a)


func _side(mesh: RefCounted, a: Vector2, b: Vector2, low: float, high: float, outward: Vector2) -> void:
	_quad(mesh, _point(a, low), _point(b, low), _point(b, high), _point(a, high),
		Vector3(-outward.y, 0.0, -outward.x))


func _quad(mesh: RefCounted, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
	_face(mesh, a, b, c, outward)
	_face(mesh, a, c, d, outward)


func _face(mesh: RefCounted, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	if (c - a).cross(b - a).dot(outward) < 0.0:
		mesh.add_tri(a, c, b)
	else:
		mesh.add_tri(a, b, c)


func _commit(geometry: RefCounted, label: String, solid: bool = false) -> void:
	var patch := MeshInstance3D.new()
	patch.name = label
	patch.mesh = geometry.build(_materials)
	patch.set_meta("island_masonry_collision", solid)
	_root.add_child(patch)
	patch.global_position = Vector3.ZERO
