extends Node3D
## Clean native runtime World host (replaces monolithic bake-coupled world.gdc).
## Zero bake-only script preloads; preserves 100% of runtime API, height queries, stream bindings, ambience, and home/gallery features.

const WorldLayout = preload("res://scripts/world_layout.gd")
const TerrainHeight = preload("res://scripts/terrain_height.gd")
const RuntimeBuilder = preload("res://scripts/runtime_builder.gd")
const WorldStream = preload("res://scripts/world_stream.gd")
const AudioMix = preload("res://scripts/audio_mix.gd")
const BaySpawn = preload("res://scripts/bay_spawn.gd")
const WorldLimits = preload("res://scripts/world_limits.gd")
const PrecisionRender = preload("res://scripts/precision_render160.gd")
const TerrainFields = preload("res://scripts/terrain_fields110.gd")

const GALLERY_ORDERS = [
	[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
	[5, 6, 8, 9, 7, 0, 1, 2, 4, 3, 10, 11],
	[3, 10, 11, 2, 4, 0, 1, 7, 5, 6, 8, 9],
]

var spec: Dictionary
var b
var interactions: Array = []
var screens: Dictionary = {}
var building_bounds: Array = []
var terrain_chunks: Array = []
var phase := "streamed"
var water_material: ShaderMaterial
var home_picture: MeshInstance3D
var home_flowers: Node3D
var ambient_sources: Array = []
var venue_lights: Dictionary = {}
var stage_presets: Dictionary = {"B08": 0, "B10": 0}
var night_lights: Array = []
var path_corridors: Array = []
var streamer
var time_index := 0
var home_bouquet := 0
var home_photo_path := "res://assets/media/portrait_01.jpg"
var home_extras: Node3D
var home_card_name := ""
var home_shot_path := ""
var home_lights: Array = []
var home_light_index := 0
var gallery_pictures: Dictionary = {}
var gallery_preset := 0
var terrain_art
var path_art
var layout
var bay_props: Dictionary = {}
var scenic_lamps: Array = []
var scenic_path_builders: Dictionary = {}
var scenic_path_junctions: Dictionary = {}

var observation_original: Dictionary = {}
var observation_meshes: Dictionary = {}
var observation_key := ""


func _exit_tree() -> void:
	for sound in ambient_sources:
		if is_instance_valid(sound):
			sound.stop()
			sound.stream = null
	ambient_sources.clear()


func _ready() -> void:
	spec = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	layout = WorldLayout.new()
	spec = layout.apply(spec)
	terrain_art = TerrainHeight.new(self)
	b = RuntimeBuilder.new(self)
	streamer = WorldStream.new()
	streamer.world = self
	add_child(streamer)
	setup_ambience()


func setup_ambience() -> void:
	AudioMix.setup()
	for item in [
		["sea", Vector3(0, 0, 325), 140.0],
		["wind", surface(-220, -165, 3), 130.0],
		["waterfall", surface(307, -330, 4), 100.0],
		["waterfall", Vector3(299, -1, -32), 64.0, -35.0],
		["waterfall", Vector3(317, -1, 44), 64.0, -35.0],
		["waterfall", Vector3(325, -1, 120), 64.0, -35.0],
	]:
		var path := "res://assets/audio/" + str(item[0]) + ".wav"
		if not ResourceLoader.exists(path):
			continue
		var sound := AudioStreamPlayer3D.new()
		sound.stream = load(path).duplicate()
		sound.bus = "Environment"
		if sound.stream is AudioStreamWAV:
			sound.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			sound.stream.loop_begin = 0
			sound.stream.loop_end = int(sound.stream.get_length() * sound.stream.mix_rate)
		sound.volume_db = -80.0
		sound.set_meta("base_volume", item[3] if item.size() > 3 else -25.0)
		sound.unit_size = 8.0 if item.size() > 3 else 22.0
		sound.max_distance = item[2]
		add_child(sound)
		sound.position = item[1]
		sound.play()
		ambient_sources.append(sound)


func update_ambience(listener: Vector3, delta: float) -> void:
	for sound in ambient_sources:
		if not is_instance_valid(sound):
			continue
		var distance: float = sound.position.distance_to(listener)
		var fade := 1.0 - smoothstep(sound.max_distance - 18.0, sound.max_distance + 18.0, distance)
		var target: float = linear_to_db(maxf(fade, 0.0001)) + float(sound.get_meta("base_volume"))
		sound.volume_db = lerpf(sound.volume_db, target, clampf(delta * 1.8, 0.0, 1.0))


func set_water_horizon_palette(index: int) -> void:
	if water_material == null and streamer != null:
		var sea = streamer.get_node_or_null("AlwaysVisibleWaterAndRoads/BackgroundOcean")
		if sea is MeshInstance3D:
			water_material = sea.material_override as ShaderMaterial
	if water_material != null:
		water_material.set_shader_parameter("horizon_tone", [Color("d6e8df"), Color("edc8a7"), Color("4a6275")][index])


func set_night_lighting(p_time_index: int) -> void:
	for lamp in scenic_lamps:
		if is_instance_valid(lamp) and lamp.material_override is BaseMaterial3D:
			lamp.material_override.emission_energy_multiplier = 0.85 if p_time_index == 2 else 0.35 if p_time_index == 1 else 0.02
	self.time_index = p_time_index
	for light in night_lights:
		if is_instance_valid(light):
			light.light_energy = [0.0, 0.5, 1.4][p_time_index]


func set_venue_lighting(venue: String, index: int) -> void:
	stage_presets[venue] = posmod(index, 3)
	var palettes := [[Color("ffe0ab"), Color("c0dbe3")], [Color("c6acdf"), Color("94cbd3")], [Color("b6cddd"), Color("f1bead")]]
	var lights: Array = venue_lights.get(venue, [])
	for i in lights.size():
		if not is_instance_valid(lights[i]):
			continue
		lights[i].light_color = palettes[stage_presets[venue]][i % 2]
		lights[i].light_energy = [1.8, 2.3, 1.5][stage_presets[venue]]


func set_home_light(index: int) -> void:
	home_light_index = clampi(index, 0, 2)
	for light in home_lights:
		if is_instance_valid(light):
			light.light_energy = [0.32, 0.85, 0.0][home_light_index]


func update_home(bouquet: int, photo_path: String) -> void:
	home_bouquet = bouquet
	home_photo_path = photo_path
	if is_instance_valid(home_picture) and ResourceLoader.exists(photo_path):
		var tex: Texture2D = load(photo_path)
		home_picture.material_override.albedo_texture = tex
		var ratio := float(tex.get_width()) / float(tex.get_height())
		home_picture.mesh.size = Vector2(minf(2.1, 2.0 * ratio), minf(2.0, 2.1 / ratio))
	if is_instance_valid(home_flowers):
		home_flowers.queue_free()
	if not is_instance_valid(home_picture):
		return
	home_flowers = Node3D.new()
	home_picture.get_parent().add_child(home_flowers)
	var builder := RuntimeBuilder.new(home_flowers)
	var p := surface(-235, -171.6, 0.81) if layout == null else Vector3(layout.venues.B12.x + 2.0, layout.venues.B12.floor_y + 0.89, layout.venues.B12.z - 2.6)
	var colors: Array = get_parent().bay.bouquet_palette() if (get_parent() != null and get_parent().get("bay") != null) else []
	builder.bouquet(p, clampi(bouquet, 0, 2), colors)
	builder.finish()
	update_home_memories(home_card_name, home_shot_path)


func update_home_memories(card_name: String, shot_path: String) -> void:
	home_card_name = card_name
	home_shot_path = shot_path
	if is_instance_valid(home_extras):
		home_extras.queue_free()
	if not is_instance_valid(home_picture):
		return
	home_extras = Node3D.new()
	home_picture.get_parent().add_child(home_extras)
	var detail := RuntimeBuilder.new(home_extras)
	var card_pos: Vector3 = surface(-243.9, -166, 1.35) if layout == null else Vector3(layout.venues.B12.x - 6.9, layout.venues.B12.floor_y + 1.43, layout.venues.B12.z + 3.0)
	detail.box(card_pos, Vector3(1.25, 0.85, 0.08), "e1d8be", false, PI / 2.0)
	detail.text3d((card_name + "\n山海旅行纪念\n同人项目原创") if not card_name.is_empty() else "旅行纪念卡展示位", card_pos + Vector3(0.06, 0, 0), 0.0025, "41665d", PI / 2.0)
	for side in [-1, 1]:
		detail.box(card_pos + Vector3(-0.13, -0.66, side * 0.43), Vector3(0.09, 1.35, 0.09), "887158")
		detail.box(card_pos + Vector3(0.2, -1.3, side * 0.43), Vector3(0.5, 0.1, 0.18), "887158")
	var photo_pos: Vector3 = surface(-230.05, -168.5, 1.65) if layout == null else Vector3(layout.venues.B12.x + 6.95, layout.venues.B12.floor_y + 1.73, layout.venues.B12.z + 0.5)
	detail.box(photo_pos, Vector3(1.6, 1.15, 0.08), "6e796c", false, -PI / 2.0)
	for side in [-1, 1]:
		detail.box(photo_pos + Vector3(0.13, -0.8, side * 0.58), Vector3(0.09, 1.68, 0.09), "887158")
		detail.box(photo_pos + Vector3(-0.2, -1.6, side * 0.58), Vector3(0.5, 0.1, 0.18), "887158")
	if not shot_path.is_empty() and FileAccess.file_exists(shot_path):
		var image := Image.load_from_file(ProjectSettings.globalize_path(shot_path))
		if image != null and not image.is_empty():
			if image.get_format() != Image.FORMAT_RGBA8:
				image.convert(Image.FORMAT_RGBA8)
			var picture := MeshInstance3D.new()
			var quad := QuadMesh.new()
			var ratio := float(image.get_width()) / float(image.get_height())
			quad.size = Vector2(minf(1.45, 1.03 * ratio), minf(1.03, 1.45 / ratio))
			picture.mesh = quad
			var mat := StandardMaterial3D.new()
			mat.albedo_texture = ImageTexture.create_from_image(image)
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			picture.material_override = mat
			home_extras.add_child(picture)
			picture.position = photo_pos + Vector3(-0.06, 0, 0)
			picture.rotation.y = -PI / 2.0
		else:
			detail.text3d("风景照片暂不可用", photo_pos + Vector3(-0.06, 0, 0), 0.004, "e4dccb", -PI / 2.0)
	else:
		detail.text3d("我的风景相框", photo_pos + Vector3(-0.06, 0, 0), 0.005, "e4dccb", -PI / 2.0)
	detail.finish()


func set_gallery_preset(index: int) -> void:
	gallery_preset = clampi(index, 0, 3)
	if gallery_pictures.is_empty():
		return
	var assets: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/assets.json"))
	var order: Array = GALLERY_ORDERS[mini(gallery_preset, 2)]
	if layout != null:
		order = []
		for i in 12:
			order.append(1 + posmod(i + gallery_preset * 3, 11))
	for slot in gallery_pictures:
		var picture: MeshInstance3D = gallery_pictures[slot]
		if not is_instance_valid(picture):
			continue
		var texture: Texture2D = load("res://" + str(assets[order[int(slot)]].runtime_path))
		var size: Vector2 = picture.get_meta("gallery_frame_size")
		var ratio := float(texture.get_width()) / float(texture.get_height())
		picture.mesh = picture.mesh.duplicate()
		picture.mesh.size = Vector2(minf(size.x, size.y * ratio), minf(size.y, size.x / ratio))
		picture.material_override = picture.material_override.duplicate()
		picture.material_override.albedo_texture = texture
	for action in interactions:
		if action.id.begins_with("B05_art"):
			var slot := int(str(action.id).trim_prefix("B05_art"))
			action.data.index = order[slot]


func height_at(x: float, z: float) -> float:
	if terrain_art != null:
		return terrain_art.height_at(x, z)
	return legacy_height_at(x, z)


func legacy_height_at(x: float, z: float) -> float:
	if layout != null:
		return layout.height_at(Vector2(x, z))
	var ground := raw_height(x, z)
	for item in spec.get("buildings", []):
		if item.type == "home":
			var home_edge := maxf(absf(x - item.x) - item.w * 0.5 - 0.4, absf(z - item.z) - item.d * 0.5 - 0.4)
			if home_edge < 7.0:
				return lerpf(raw_height(item.x, item.z), ground, smoothstep(0.0, 7.0, home_edge))
			continue
		var edge := maxf(absf(x - item.x) - item.w * 0.5 - 7.0, absf(z - item.z) - item.d * 0.5 - 7.0)
		if edge < 4.0:
			return lerpf(raw_height(item.x, item.z), ground, clampf(edge / 4.0, 0.0, 1.0))
	return ground


func raw_height(x: float, z: float) -> float:
	if layout != null:
		return layout.natural_height(Vector2(x, z))
	var h := land_height(x, z)
	var river_x := 307.0 + 18.0 * sin(z * 0.014)
	var distance := absf(x - river_x)
	if distance < 24.0:
		var incision := 3.3 + river_drop(z)
		h -= incision * (1.0 - clampf((distance - 12.0) / 12.0, 0.0, 1.0))
	return h


func river_drop(z: float) -> float:
	if z < -332.0:
		return 0.0
	return 20.0 * clampf((-z - 150.0) / 182.0, 0.0, 1.0)


func land_height(x: float, z: float) -> float:
	if layout != null:
		return layout.height_at(Vector2(x, z))
	var h := 0.0
	if z < -150.0:
		var t := clampf((-z - 150.0) / 260.0, 0.0, 1.0)
		h = 72.0 * t * t * (3.0 - 2.0 * t)
		h += sin(x * 0.018) * sin(t * PI) * 5.0
	if z > 285.0:
		h -= clampf((z - 285.0) / 50.0, 0.0, 1.0) * 1.8
	var shore := 344.0 + 15.0 * sin(x * 0.017)
	if z > shore:
		h -= minf((z - shore) * 0.14, 12.0)
	return h


func surface(x: float, z: float, offset: float = 0.0) -> Vector3:
	return Vector3(x, height_at(x, z) + offset, z)


func safe_ground_position(desired: Vector3) -> Vector3:
	if layout != null:
		return BaySpawn.resolve(self, desired)
	var ground: float = height_at(desired.x, desired.z)
	for offset in [
		Vector2(0.36, 0), Vector2(-0.36, 0), Vector2(0, 0.36), Vector2(0, -0.36),
		Vector2(-0.25, -0.25), Vector2(-0.25, 0.25), Vector2(0.25, -0.25), Vector2(0.25, 0.25),
	]:
		ground = maxf(ground, height_at(desired.x + offset.x, desired.z + offset.y))
	return Vector3(desired.x, maxf(desired.y, ground + 0.4), desired.z)


func terrain_color_at(x: float, z: float) -> Color:
	if terrain_art != null:
		return terrain_art.grass_color(Vector2(x, z))
	var color := Color("92a879").lerp(Color("748f66"), smoothstep(145.0, 260.0, -z))
	color = color.lerp(Color("8c9b79"), smoothstep(345.0, 410.0, -z))
	color = color.lerp(Color("d7c399"), smoothstep(282.0 + 6.0 * sin(x * 0.025), 302.0 + 6.0 * sin(x * 0.025), z))
	return color.lightened(0.018 * sin(x * 0.067 + sin(z * 0.053)) * sin(z * 0.081))


func nearest_road(p: Vector2) -> Vector2:
	var near := Vector2.ZERO
	var dist := INF
	for route in spec.routes:
		for i in route.size() - 1:
			var a := Vector2(route[i][0], route[i][1])
			var c := Vector2(route[i + 1][0], route[i + 1][1])
			var v := Geometry2D.get_closest_point_to_segment(p, a, c)
			if p.distance_to(v) < dist:
				dist = p.distance_to(v)
				near = v
	return near


func clear_of_paths(p: Vector2, margin: float = 2.0) -> bool:
	for corridor in path_corridors:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, corridor.a, corridor.c)) < corridor.width * 0.5 + margin:
			return false
	return true


func interact(id: String, pos: Vector3, title: String, kind: String, payload: Dictionary) -> void:
	interactions.append({"id": id, "pos": pos, "title": title, "kind": kind, "data": payload})


func inside_building(p: Vector3) -> String:
	if layout != null:
		var place: Dictionary = layout.creative_at(p)
		if not place.is_empty():
			return str(place.id)
		for i in 4:
			var x: float = 276.0 + (4.0 if i in [1, 2] else 0.0)
			var z: float = 426.0 + i * 15.0
			if absf(p.x - x) < 4.0 and absf(p.z - z) < 4.0 and p.y >= -1.3 and p.y < 2.8:
				return "VILLA_" + str(i)
		if absf(p.x - 263.5) < 5.7 and absf(p.z - 421.0) < 4.5 and p.y >= -1.2 and p.y < 3.0:
			return "ISLAND_LOBBY"
		for h in layout.config.get("living_houses", []):
			var at: Vector3 = layout.vector(h.center)
			if absf(p.x - at.x) < h.size[0] * 0.5 and absf(p.z - at.z) < h.size[1] * 0.5 and p.y >= at.y - 0.5 and p.y < at.y + 8.0:
				return h.id
	for item in building_bounds:
		if absf(p.x - item.x) < item.w * 0.5 and absf(p.z - item.z) < item.d * 0.5 and p.y >= item.y - 0.5 and p.y < item.y + item.h + 1.0:
			return item.id
		for extra in item.get("extra_bounds", []):
			if absf(p.x - extra.x) < extra.w * 0.5 and absf(p.z - extra.z) < extra.d * 0.5 and p.y >= extra.y - 0.5 and p.y < extra.y + extra.h + 1.0:
				return item.id
	return ""


func is_sheltered(p: Vector3) -> bool:
	if not inside_building(p).is_empty():
		return true
	if layout != null:
		for item in layout.config.get("shelters", []):
			if absf(p.x - item.x) < item.w * 0.5 and absf(p.z - item.z) < item.d * 0.5 and p.y >= item.y - 0.5 and p.y <= item.y + item.h:
				return true
	return false


func within_pier(p: Vector3) -> bool:
	if layout != null:
		return absf(p.x) < 5.5 and p.z >= layout.shore_z(0) - 4.0 and p.z <= 367.5 and p.y >= -0.85
	return WorldLimits.within_pier(p)


func prepare_region(point: Vector3, radius: float = 110.0) -> bool:
	if streamer == null:
		return true
	return await streamer.prepare(point, radius)


func region_ready(point: Vector3) -> bool:
	return streamer == null or streamer.point_ready(point)


func bind_stream_nodes(cell: Node, loading: bool) -> void:
	observation_key = "stream_changed_" + str(Time.get_ticks_usec())
	var stack: Array[Node] = [cell]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for ch in node.get_children():
			stack.append(ch)
		if node is MeshInstance3D and node.has_meta("scenic_lamp_color"):
			var lamp := node as MeshInstance3D
			if loading:
				if lamp.material_override != null:
					lamp.material_override = lamp.material_override.duplicate()
					if lamp.material_override is BaseMaterial3D:
						lamp.material_override.emission_energy_multiplier = 0.85 if time_index == 2 else 0.35 if time_index == 1 else 0.02
				scenic_lamps.append(lamp)
			else:
				scenic_lamps.erase(lamp)
		if loading and node is Light3D and node.has_meta("precision160_lantern"):
			(node as Light3D).distance_fade_shadow = 14.0
		if loading and node is GeometryInstance3D and node.has_meta("craft160"):
			PrecisionRender.apply(node)
		if loading and node.has_meta("stream_terrain") and node is GeometryInstance3D and (node as GeometryInstance3D).material_override is ShaderMaterial:
			var sm := (node as GeometryInstance3D).material_override as ShaderMaterial
			sm.render_priority = 120
			TerrainFields.bind(sm)
		if not node.has_meta("stream_ref"):
			continue
		var ref: String = str(node.get_meta("stream_ref"))
		if ref.begins_with("prop:"):
			var id: String = ref.trim_prefix("prop:")
			if loading:
				bay_props[id] = node
			elif bay_props.get(id) == node:
				bay_props.erase(id)
		elif ref.begins_with("screen:"):
			var id := ref.trim_prefix("screen:")
			if loading:
				screens[id] = node
			elif screens.get(id) == node:
				screens.erase(id)
		elif ref.begins_with("venue:"):
			var id := ref.trim_prefix("venue:")
			if not venue_lights.has(id):
				venue_lights[id] = []
			if loading:
				venue_lights[id].append(node)
			else:
				venue_lights[id].erase(node)
		elif ref == "night":
			if loading:
				night_lights.append(node)
			else:
				night_lights.erase(node)
		elif ref == "home_picture":
			if loading:
				home_picture = node
			elif home_picture == node:
				home_picture = null
		elif ref == "home_light":
			if loading:
				home_lights.append(node)
			else:
				home_lights.erase(node)
		elif ref.begins_with("gallery:"):
			var slot := int(ref.trim_prefix("gallery:"))
			if loading:
				gallery_pictures[slot] = node
			else:
				gallery_pictures.erase(slot)
	if loading:
		set_night_lighting(time_index)
		set_home_light(home_light_index)
		for id in venue_lights:
			set_venue_lighting(id, int(stage_presets.get(id, 0)))
		if is_instance_valid(home_picture) and cell.is_ancestor_of(home_picture):
			update_home(home_bouquet, home_photo_path)
		if not gallery_pictures.is_empty():
			set_gallery_preset(gallery_preset)


func set_observation_cutaway(focus: Vector3, enabled: bool) -> void:
	var p: Dictionary = layout.creative_at(focus) if layout != null else {}
	var level: int = 0
	if not p.is_empty():
		for i in p.floors.size():
			if focus.y >= float(p.floors[i]) - 0.4:
				level = i
	var key: String = (str(p.get("id", "")) + str(level)) if enabled else ""
	if key == observation_key:
		return
	observation_key = key
	for id in observation_original.keys():
		var pair: Array = observation_original[id]
		if is_instance_valid(pair[0]):
			pair[0].multimesh = pair[1]
		else:
			observation_original.erase(id)
	for id in observation_meshes.keys():
		var pair: Array = observation_meshes[id]
		if is_instance_valid(pair[0]):
			pair[0].visible = pair[1]
		else:
			observation_meshes.erase(id)
	if key.is_empty() or p.is_empty():
		return
	var source: Node = streamer if streamer != null else self
	var nodes: Array = source.find_children("*", "MultiMeshInstance3D", true, false)
	var ceiling: float = float(p.floors[level]) + 2.5
	for node in source.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or node.has_meta("stream_terrain"):
			continue
		var bounds: AABB = node.global_transform * node.get_aabb()
		var middle: Vector3 = bounds.get_center()
		if absf(middle.x - p.center[0]) > p.size[0] * 0.5 + 2.0 or absf(middle.z - p.center[2]) > p.size[1] * 0.5 + 2.0 or bounds.position.y < ceiling - 0.2:
			continue
		var id: int = node.get_instance_id()
		if not observation_meshes.has(id):
			observation_meshes[id] = [node, node.visible]
		node.visible = false
	for node in nodes:
		if not is_instance_valid(node) or node.multimesh == null:
			continue
		if node.get_parent() == (streamer.far_root if streamer != null else null):
			continue
		var mm: MultiMesh = node.multimesh
		var bounds: AABB = node.global_transform * mm.get_aabb()
		if focus.x < bounds.position.x - 25.0 or focus.x > bounds.end.x + 25.0 or focus.z < bounds.position.z - 25.0 or focus.z > bounds.end.z + 25.0:
			continue
		var id: int = node.get_instance_id()
		if not observation_original.has(id):
			observation_original[id] = [node, mm]
		var copy: MultiMesh = observation_original[id][1].duplicate()
		var count := 0
		for i in copy.instance_count:
			var transform: Transform3D = copy.get_instance_transform(i)
			var v: Vector3 = node.global_transform * transform.origin
			if absf(v.x - p.center[0]) < p.size[0] * 0.5 + 2.0 and absf(v.z - p.center[2]) < p.size[1] * 0.5 + 2.0 and v.y + transform.basis.get_scale().y * 0.5 > ceiling:
				transform.basis = Basis.IDENTITY.scaled(Vector3.ZERO)
				copy.set_instance_transform(i, transform)
				count += 1
		if count > 0:
			node.multimesh = copy


func transport_obstacle_height(p: Vector2) -> Dictionary:
	var roof: float = height_at(p.x, p.y)
	for record in layout.near(layout.creative_index, p):
		var place: Dictionary = record.place
		if str(place.id).begins_with("CABLE_"):
			continue
		if absf(p.x - place.center[0]) < place.size[0] * 0.5 + 2.0 and absf(p.y - place.center[2]) < place.size[1] * 0.5 + 2.0:
			roof = maxf(roof, float(place.floors[-1]) + 7.5)
	return {"roof": roof, "canopy": height_at(p.x, p.y) + (10.0 if p.y < -100.0 else 7.0)}
