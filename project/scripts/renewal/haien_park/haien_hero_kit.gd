extends RefCounted
## 海恩院 v20 自制 Blender 微体素英雄件加载与实例化器。
## 通过 GLTFDocument.append_from_buffer 加载 res://assets/haien/haien_hero_kit.glb，
## 自动按 Vulkan Forward Mobile 规则清洗材质（metallic=0.0, roughness>=0.76）。

const KIT_PATH := "res://assets/haien/haien_hero_kit.glb"
const KIT_CACHE_PATH := "res://data/renewal/haien_hero_kit_v10.res"

static var _meshes: Dictionary = {}
static var _loaded := false


static func ensure_loaded() -> Dictionary:
	if _loaded:
		return _meshes
	_loaded = true
	if ResourceLoader.exists(KIT_CACHE_PATH):
		var cres: Resource = null
		if ResourceLoader.load_threaded_get_status(KIT_CACHE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
			cres = ResourceLoader.load_threaded_get(KIT_CACHE_PATH)
		else:
			cres = ResourceLoader.load(KIT_CACHE_PATH)
		if cres != null and cres.has_meta("kit_meshes"):
			var km: Variant = cres.get_meta("kit_meshes")
			if km is Dictionary and not (km as Dictionary).is_empty():
				_meshes = (km as Dictionary).duplicate()
				print("HAIEN_HERO_KIT_LOADED meshes=%d" % _meshes.size())
				return _meshes
	var bytes := FileAccess.get_file_as_bytes(KIT_PATH)
	if bytes.is_empty():
		push_warning("HAIEN_HERO_KIT missing bytes: " + KIT_PATH)
		return _meshes
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(bytes, "", state)
	if err != OK:
		push_warning("HAIEN_HERO_KIT GLTF parse err=%d" % err)
		return _meshes
	var root: Node3D = doc.generate_scene(state)
	if root == null:
		return _meshes
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.mesh != null:
			var m: Mesh = mi.mesh
			_sanitize_mesh_materials(m)
			_meshes[str(mi.name)] = m
	root.free()
	print("HAIEN_HERO_KIT_LOADED meshes=%d" % _meshes.size())
	return _meshes


static func get_mesh(mesh_name: String) -> Mesh:
	ensure_loaded()
	return _meshes.get(mesh_name, null) as Mesh


static func _sanitize_mesh_materials(m: Mesh) -> void:
	var sc := m.get_surface_count()
	for i in range(sc):
		var mat := m.surface_get_material(i)
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			sm.metallic = 0.0
			sm.roughness = maxf(sm.roughness, 0.76)
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED


static func spawn_mesh(
	parent: Node,
	mesh_name: String,
	xf: Transform3D = Transform3D.IDENTITY,
	vis_range: float = 1200.0,
	cast_shadow: bool = true,
	node_name: String = ""
) -> MeshInstance3D:
	if parent == null:
		return null
	var m := get_mesh(mesh_name)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = node_name if node_name != "" else ("HaienHero_" + mesh_name)
	mi.mesh = m
	mi.transform = xf
	mi.visibility_range_end = vis_range
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	mi.set_meta("demo_mmi_done", true)
	mi.set_meta("ho_mmi_done", true)
	mi.set_meta("castle_cleared", true)
	mi.set_meta("tower_cleared", true)
	parent.add_child(mi)
	return mi
