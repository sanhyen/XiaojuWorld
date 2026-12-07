extends "res://scripts/scenic_map130.gd"
## Draw the stock minimap with only the road segments that can enter its view.
## The original clipping, line order, route guidance and marker logic stay in the base script.

var _layout: Dictionary = {}
var _road_segments: Array[Dictionary] = []
var _walk_segments: Array[Dictionary] = []


func draw_base() -> void:
	if not mini or size.x <= 0.0:
		super.draw_base()
		return
	var layout: Dictionary = spec.bay_layout
	if not is_same(_layout, layout):
		_layout = layout
		_road_segments = _segments(layout.roads, true)
		_walk_segments = _segments(layout.sea_walk.routes, false)

	var view := _world_view()
	var local_layout := layout.duplicate()
	var local_walk: Dictionary = layout.sea_walk.duplicate()
	local_layout.roads = _visible_segments(_road_segments, view)
	local_walk.routes = _visible_segments(_walk_segments, view)
	local_layout.sea_walk = local_walk
	var source := spec
	spec = source.duplicate()
	spec.bay_layout = local_layout
	super.draw_base()
	spec = source


func _world_view() -> Rect2:
	var scale := size.x / 320.0
	var half_size := size / (2.0 * scale)
	if rotate_with_camera:
		var c := absf(cos(yaw))
		var s := absf(sin(yaw))
		half_size = Vector2(c * half_size.x + s * half_size.y, s * half_size.x + c * half_size.y)
	var center := Vector2(player_pos.x, player_pos.z)
	return Rect2(center - half_size, 2.0 * half_size).grow(4.0 / scale)


func _segments(paths: Array, is_road: bool) -> Array[Dictionary]:
	var segments: Array[Dictionary] = []
	for path in paths:
		if is_road and float(path.width) < 2.4:
			continue
		var points: Array = path.points
		for i in range(points.size() - 1):
			var a := Vector2(float(points[i][0]), float(points[i][2]))
			var b := Vector2(float(points[i + 1][0]), float(points[i + 1][2]))
			var segment := {"points": [points[i], points[i + 1]]}
			if is_road:
				segment["width"] = path.width
			segments.append({"bounds": Rect2(a, Vector2.ZERO).expand(b), "path": segment})
	return segments


func _visible_segments(segments: Array[Dictionary], view: Rect2) -> Array:
	var result: Array = []
	for segment in segments:
		if view.intersects(segment.bounds, true):
			result.append(segment.path)
	return result
