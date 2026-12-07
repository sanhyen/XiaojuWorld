extends RefCounted
## Lightweight runtime style data table (replaces bake-coupled scenic_styles130.gdc).

static var families: Dictionary = {}
static var assignments: Dictionary = {}
static var pilot_families: Array = []


static func load_data() -> void:
	if not families.is_empty():
		return
	families = JSON.parse_string(FileAccess.get_file_as_string("res://data/architecture_styles_v13.json")).families
	assignments = JSON.parse_string(FileAccess.get_file_as_string("res://data/building_style_assignment_v13.json")).buildings


static func style(id: String) -> Dictionary:
	load_data()
	if not assignments.has(id):
		return {}
	var row: Dictionary = assignments[id]
	var result: Dictionary = families[row.family].duplicate(true)
	if not pilot_families.is_empty() and row.family not in pilot_families:
		return {}
	if not str(row.subtype).is_empty():
		result.merge(result.subtypes[row.subtype], true)
	if not str(row.wall_override).is_empty():
		result.wall.color = [row.wall_override]
	if not str(row.roof_override).is_empty():
		result.roof.color = [row.roof_override]
	if not str(row.accent_override).is_empty():
		result.trim = row.accent_override
	result.merge({"id": id, "family": row.family, "rank": row.rank, "subtype": row.subtype, "lamp": families[row.family].lamp}, true)
	return result


static func muted(tone: String) -> String:
	var c := Color(tone)
	if c.s > 0.55:
		c = Color.from_hsv(c.h, 0.55, c.v)
	return c.to_html(false)
