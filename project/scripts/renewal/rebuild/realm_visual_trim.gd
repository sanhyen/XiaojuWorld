extends RefCounted
## Subtracts localized masonry clearance from the static, indexed island art.

const AREA_EPSILON_SQ := 0.0000000001
static var _triangle := PackedVector3Array([Vector3.RIGHT, Vector3.UP, Vector3.BACK])


class CutSurface:
	var positions: PackedVector3Array
	var normals: PackedVector3Array
	var tangents: PackedFloat32Array
	var colors: PackedColorArray
	var uv: PackedVector2Array
	var uv2: PackedVector2Array

	func _init(arrays: Array) -> void:
		positions = arrays[Mesh.ARRAY_VERTEX]
		if arrays[Mesh.ARRAY_NORMAL] != null:
			normals = arrays[Mesh.ARRAY_NORMAL]
		if arrays[Mesh.ARRAY_TANGENT] != null:
			tangents = arrays[Mesh.ARRAY_TANGENT]
		if arrays[Mesh.ARRAY_COLOR] != null:
			colors = arrays[Mesh.ARRAY_COLOR]
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			uv = arrays[Mesh.ARRAY_TEX_UV]
		if arrays[Mesh.ARRAY_TEX_UV2] != null:
			uv2 = arrays[Mesh.ARRAY_TEX_UV2]

	func add_corner(a: int, b: int, c: int, weights: Vector3) -> int:
		if weights == Vector3.RIGHT:
			return a
		if weights == Vector3.UP:
			return b
		if weights == Vector3.BACK:
			return c
		var vertex := positions.size()
		positions.append(positions[a] * weights.x + positions[b] * weights.y + positions[c] * weights.z)
		if not normals.is_empty():
			normals.append((normals[a] * weights.x + normals[b] * weights.y + normals[c] * weights.z).normalized())
		if not colors.is_empty():
			colors.append(colors[a] * weights.x + colors[b] * weights.y + colors[c] * weights.z)
		if not uv.is_empty():
			uv.append(uv[a] * weights.x + uv[b] * weights.y + uv[c] * weights.z)
		if not uv2.is_empty():
			uv2.append(uv2[a] * weights.x + uv2[b] * weights.y + uv2[c] * weights.z)
		if not tangents.is_empty():
			for i in range(4):
				var value := tangents[4 * a + i] * weights.x + tangents[4 * b + i] * weights.y + tangents[4 * c + i] * weights.z
				tangents.append(value)
		return vertex

	func write_to(arrays: Array, indices: PackedInt32Array) -> void:
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_INDEX] = indices
		if not normals.is_empty():
			arrays[Mesh.ARRAY_NORMAL] = normals
		if not tangents.is_empty():
			arrays[Mesh.ARRAY_TANGENT] = tangents
		if not colors.is_empty():
			arrays[Mesh.ARRAY_COLOR] = colors
		if not uv.is_empty():
			arrays[Mesh.ARRAY_TEX_UV] = uv
		if not uv2.is_empty():
			arrays[Mesh.ARRAY_TEX_UV2] = uv2


static func box(bounds: AABB) -> Dictionary:
	return {"bounds": bounds, "planes": PackedVector4Array([
		Vector4(1, 0, 0, -bounds.end.x), Vector4(-1, 0, 0, bounds.position.x),
		Vector4(0, 1, 0, -bounds.end.y), Vector4(0, -1, 0, bounds.position.y),
		Vector4(0, 0, 1, -bounds.end.z), Vector4(0, 0, -1, bounds.position.z),
	])}


static func ellipse(center: Vector2, radii: Vector2, bottom: float, top: float) -> Dictionary:
	const SIDES := 32
	var planes := PackedVector4Array([Vector4(0, 1, 0, -top), Vector4(0, -1, 0, bottom)])
	for i in range(SIDES):
		var angle := TAU * (float(i) + 0.5) / SIDES
		var normal := Vector2(cos(angle) / radii.x, sin(angle) / radii.y)
		planes.append(Vector4(normal.x, 0.0, normal.y, -normal.dot(center) - cos(PI / SIDES)))
	var bounds := AABB(Vector3(center.x - radii.x, bottom, center.y - radii.y),
		Vector3(2.0 * radii.x, top - bottom, 2.0 * radii.y))
	return {"bounds": bounds, "planes": planes}


static func apply(instance: MeshInstance3D, authored_origin: Node3D, regions: Array[Dictionary]) -> int:
	if instance == null or not (instance.mesh is ArrayMesh) or regions.is_empty():
		return 0
	var source := instance.mesh as ArrayMesh
	var to_authored := authored_origin.global_transform.affine_inverse() * instance.global_transform
	var global_bounds := to_authored * source.get_aabb()
	var bounds: AABB = regions.front()["bounds"]
	for region in regions:
		bounds = bounds.merge(region["bounds"])
	if not bounds.intersects(global_bounds):
		return 0
	var surfaces: Array[Array] = []
	var removed := 0
	for surface in range(source.get_surface_count()):
		var primitive := source.surface_get_primitive_type(surface)
		var arrays := source.surface_get_arrays(surface)
		if primitive == Mesh.PRIMITIVE_TRIANGLES:
			removed += _subtract_surface(arrays, to_authored, bounds, regions)
		surfaces.append(arrays)
	if removed == 0:
		return 0
	var authored_mesh := ArrayMesh.new()
	authored_mesh.resource_name = source.resource_name
	for surface in range(surfaces.size()):
		var arrays := surfaces[surface]
		if arrays[Mesh.ARRAY_INDEX] != null and arrays[Mesh.ARRAY_INDEX].is_empty():
			continue
		authored_mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
		authored_mesh.surface_set_material(authored_mesh.get_surface_count() - 1, source.surface_get_material(surface))
	instance.mesh = authored_mesh
	instance.set_meta("realm_visual_trimmed_triangles", removed)
	return removed


static func _subtract_surface(arrays: Array, to_authored: Transform3D, bounds: AABB, regions: Array[Dictionary]) -> int:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var source_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var indexed := not source_indices.is_empty()
	var output_indices := PackedInt32Array()
	var patch := CutSurface.new(arrays)
	var removed := 0
	for i in range(0, source_indices.size() if indexed else vertices.size(), 3):
		var ia := source_indices[i] if indexed else i
		var ib := source_indices[i + 1] if indexed else i + 1
		var ic := source_indices[i + 2] if indexed else i + 2
		var a := to_authored * vertices[ia]
		var b := to_authored * vertices[ib]
		var c := to_authored * vertices[ic]
		var lower := a.min(b).min(c)
		var upper := a.max(b).max(c)
		var triangle_bounds := AABB(lower, upper - lower).grow(0.0001)
		if not bounds.intersects(triangle_bounds):
			output_indices.append(ia)
			output_indices.append(ib)
			output_indices.append(ic)
			continue
		var kept: Array[PackedVector3Array] = [_triangle]
		var changed := false
		for region in regions:
			var region_bounds: AABB = region["bounds"]
			if kept.is_empty() or not region_bounds.intersects(triangle_bounds):
				continue
			var next: Array[PackedVector3Array] = []
			for polygon in kept:
				changed = _subtract_polygon(polygon, a, b, c, region["planes"], next) or changed
			kept = next
		if not changed:
			output_indices.append(ia)
			output_indices.append(ib)
			output_indices.append(ic)
			continue
		removed += 1
		for polygon in kept:
			for k in range(1, polygon.size() - 1):
				var wa := polygon[0]
				var wb := polygon[k]
				var wc := polygon[k + 1]
				if (wb - wa).cross(wc - wa).length_squared() < AREA_EPSILON_SQ:
					continue
				output_indices.append(patch.add_corner(ia, ib, ic, wa))
				output_indices.append(patch.add_corner(ia, ib, ic, wb))
				output_indices.append(patch.add_corner(ia, ib, ic, wc))
	if removed > 0:
		patch.write_to(arrays, output_indices)
	return removed


static func _subtract_polygon(source: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		planes: PackedVector4Array, kept: Array[PackedVector3Array]) -> bool:
	# Work in barycentric coordinates so new vertices retain all source shading attributes.
	var inside := source
	var outside_parts: Array[PackedVector3Array] = []
	for plane in planes:
		var normal := Vector3(plane.x, plane.y, plane.z)
		var distances := Vector3(normal.dot(a), normal.dot(b), normal.dot(c)) + Vector3.ONE * plane.w
		var next_inside := PackedVector3Array()
		var outside := PackedVector3Array()
		var previous := inside[-1]
		var previous_side := distances.dot(previous)
		for vertex in inside:
			var side := distances.dot(vertex)
			if (side > 0.0) != (previous_side > 0.0):
				var seam := previous.lerp(vertex, previous_side / (previous_side - side))
				next_inside.append(seam)
				outside.append(seam)
			if side > 0.0:
				outside.append(vertex)
			else:
				next_inside.append(vertex)
			previous = vertex
			previous_side = side
		if next_inside.size() < 3:
			# This polygon missed the convex volume, including when the planes cut its bbox.
			kept.append(source)
			return false
		if outside.size() >= 3:
			outside_parts.append(outside)
		inside = next_inside
	kept.append_array(outside_parts)
	return true
