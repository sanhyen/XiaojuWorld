extends RefCounted
## 100% precision_v1/progress.json + progress.bak compatible SaveService.
## Preserves {version, checksum (SHA-256 of UTF-8 payload), payload}, legacy directory import,
## and all 35+ schema keys + unknown-key passthrough, while caching layout JSON and supporting extended world bounds.

const WorldLimits = preload("res://scripts/world_limits.gd")

static var _cached_layout: Dictionary = {}

var directory := "user://save"
var last_error := ""
var import_directory := ""
var imported_legacy := false
var import_source_checksum := ""
var import_source_file := ""


static func _get_layout_cfg() -> Dictionary:
	if _cached_layout.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_layout_bay_v1.json"))
		if raw is Dictionary:
			_cached_layout = raw as Dictionary
	return _cached_layout


func configure_palace() -> void:
	directory = "user://save/precision_v1"
	import_directory = ""
	if FileAccess.file_exists(directory + "/progress.json") or FileAccess.file_exists(directory + "/progress.bak"):
		return
	for candidate in [
		"user://save/landscape_v1", "user://save/palace_v1", "user://save/scenic_v1",
		"user://save/design_v1", "user://save/creative_v1", "user://save/dual_island_v1",
		"user://save/bay_v2", "user://save/bay_v1", "user://save",
	]:
		if not decode(candidate + "/progress.json").is_empty() or not decode(candidate + "/progress.bak").is_empty():
			import_directory = candidate
			break


func write(state: Dictionary) -> bool:
	last_error = ""
	if FileAccess.file_exists(directory) or FileAccess.file_exists(directory.get_base_dir()):
		last_error = "存档目录被普通文件占用"
		return false
	DirAccess.make_dir_recursive_absolute(directory)
	var payload := JSON.stringify(state)
	var envelope := JSON.stringify({"version": 1, "checksum": payload.sha256_text(), "payload": payload})
	var file := FileAccess.open(directory + "/progress.tmp", FileAccess.WRITE)
	if file == null:
		last_error = "无法创建临时存档"
		return false
	file.store_string(envelope)
	file.flush()
	file.close()
	if decode(directory + "/progress.tmp").is_empty():
		last_error = "临时存档校验失败"
		return false
	if not decode(directory + "/progress.json").is_empty():
		var copy_error := DirAccess.copy_absolute(directory + "/progress.json", directory + "/progress.bak")
		if copy_error != OK:
			last_error = "备份失败，保留原存档"
			return false
	var err := DirAccess.rename_absolute(directory + "/progress.tmp", directory + "/progress.json")
	if err != OK:
		last_error = "替换存档失败，原存档与临时文件保留"
		return false
	return true


func decode(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var parsed = parser.data
	if not parsed is Dictionary:
		return {}
	if parsed.get("version", -1) != 1:
		return {}
	var payload = parsed.get("payload", "")
	if not payload is String:
		return {}
	if payload.sha256_text() != parsed.get("checksum", ""):
		return {}
	var value = JSON.parse_string(payload)
	if not value is Dictionary:
		return {}
	if not value.get("position", null) is Array or value.position.size() != 3:
		return {}
	for n in value.position:
		if not (n is float or n is int) or not is_finite(n):
			return {}
	var p := Vector3(value.position[0], value.position[1], value.position[2])
	if str(value.get("world_revision", "")) in ["bay_v1", "bay_v2"]:
		var layout_cfg := _get_layout_cfg()
		var bounds: Array = layout_cfg.get("bounds", [-640.0, 640.0, -720.0, 720.0])
		var min_x := minf(float(bounds[0]), -980.0)
		var max_x := maxf(float(bounds[1]), 760.0)
		var min_z := minf(float(bounds[2]), -760.0)
		var max_z := maxf(float(bounds[3]), 880.0)
		if p.x < min_x or p.x > max_x or p.z < min_z or p.z > max_z or p.y < -20.0 or p.y > 360.0:
			return {}
	elif absf(p.x) > 475.0 or p.z < -455.0 or (p.z > 355.0 and not WorldLimits.within_pier(p)):
		return {}
	if not value.get("stamps", []) is Array or not value.get("photos", []) is Array:
		return {}
	for field in ["discovered", "shots"]:
		if not value.get(field, []) is Array:
			return {}
	if not value.get("cards", []) is Array:
		return {}
	var valid_cards: Array = ["Z01", "Z02", "Z03", "Z04", "Z05", "Z06", "Z07", "Z08", "Z09", "Z09_NEST"]
	if str(value.get("world_revision", "")) == "bay_v2":
		var cfg := _get_layout_cfg()
		for view in cfg.get("hidden_views", []):
			valid_cards.append(view.card)
		for id in cfg.get("valid_travel_cards106", []):
			valid_cards.append(id)
	for id in value.get("cards", []):
		if not id is String or id not in valid_cards:
			return {}
	for field in ["home_card", "home_shot"]:
		if not value.get(field, "") is String:
			return {}
	if not (value.get("gallery_preset", 0) is int or value.get("gallery_preset", 0) is float) or int(value.get("gallery_preset", 0)) not in ([0, 1, 2, 3] if str(value.get("world_revision", "")) == "bay_v2" else [0, 1, 2]):
		return {}
	if not (value.get("home_light", 0) is int or value.get("home_light", 0) is float) or int(value.get("home_light", 0)) not in [0, 1, 2]:
		return {}
	for field in ["bouquet", "home_photo", "pb_page", "time"]:
		if not (value.get(field, 0) is int or value.get(field, 0) is float):
			return {}
	if int(value.get("bouquet", 0)) not in [0, 1, 2] or int(value.get("time", 0)) not in [0, 1, 2]:
		return {}
	if not (value.get("weather", 0) is int or value.get("weather", 0) is float) or int(value.get("weather", 0)) not in [0, 1, 2]:
		return {}
	var safe = value.get("safe_point", [0, 1, 80])
	if not safe is Array or safe.size() != 3:
		return {}
	for n in safe:
		if not (n is float or n is int) or not is_finite(n):
			return {}
	for key in ["map_favorites", "map_recent"]:
		if value.has(key):
			if not value[key] is Array:
				return {}
			for id in value[key]:
				if not id is String:
					return {}
			if value[key].size() > (5 if key == "map_recent" else 284):
				return {}
	return value


func read() -> Dictionary:
	imported_legacy = false
	import_source_checksum = ""
	import_source_file = ""
	last_error = ""
	var state := decode(directory + "/progress.json")
	if not state.is_empty():
		return state
	state = decode(directory + "/progress.bak")
	if not state.is_empty():
		last_error = "主存档异常，已读取备份。"
	elif not import_directory.is_empty() and not FileAccess.file_exists(directory + "/progress.json") and not FileAccess.file_exists(directory + "/progress.bak"):
		import_source_file = import_directory + "/progress.json"
		state = decode(import_source_file)
		if state.is_empty():
			import_source_file = import_directory + "/progress.bak"
			state = decode(import_source_file)
		if not state.is_empty():
			import_source_checksum = FileAccess.get_sha256(import_source_file)
			imported_legacy = true
			last_error = "将导入旧版旅行；原存档保持不变。"
	if state.is_empty():
		last_error = "没有可用存档。"
	return state
