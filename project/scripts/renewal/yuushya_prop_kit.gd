extends RefCounted
## Runtime loader & MultiMesh batch instancer for curated Yuushya Townscape GLB props.
## Uses GLTFDocument.append_from_buffer for 100% compatibility in both loose dev and PCKPacker builds.

const KIT_PATH := "res://assets/yuushya/yuushya_props_kit.glb"
const KIT_CACHE_PATH := "res://data/renewal/yuushya_props_kit_v10.res"

static var _meshes: Dictionary = {}
static var _loaded := false


static func ensure_loaded() -> Dictionary:
	if _loaded:
		return _meshes
	_loaded = true
	if ResourceLoader.exists(KIT_CACHE_PATH):
		var cres := ResourceLoader.load(KIT_CACHE_PATH)
		if cres != null and cres.has_meta("kit_meshes"):
			var km: Variant = cres.get_meta("kit_meshes")
			if km is Dictionary and not (km as Dictionary).is_empty():
				_meshes = (km as Dictionary).duplicate()
				print("YUUSHYA_KIT_LOADED props=%d" % _meshes.size())
				return _meshes
	var bytes := FileAccess.get_file_as_bytes(KIT_PATH)
	if bytes.is_empty():
		push_warning("YUUSHYA_KIT missing bytes: " + KIT_PATH)
		return _meshes
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(bytes, "", state)
	if err != OK:
		push_warning("YUUSHYA_KIT GLTF parse err=%d" % err)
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
	print("YUUSHYA_KIT_LOADED props=%d" % _meshes.size())
	return _meshes


static func get_mesh(prop_name: String) -> Mesh:
	ensure_loaded()
	return _meshes.get(prop_name, null) as Mesh


static func _sanitize_mesh_materials(m: Mesh) -> void:
	var sc := m.get_surface_count()
	for i in range(sc):
		var mat := m.surface_get_material(i)
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			sm.metallic = 0.0
			sm.roughness = maxf(sm.roughness, 0.80)
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED


static func spawn_multimesh(
	parent: Node,
	prop_name: String,
	transforms: Array[Transform3D],
	vis_range: float = 420.0,
	cast_shadow: bool = false,
	node_name: String = ""
) -> MultiMeshInstance3D:
	if parent == null or transforms.is_empty():
		return null
	var m := get_mesh(prop_name)
	if m == null:
		return null
	var base_name := node_name if node_name != "" else ("Yuushya_" + prop_name)
	if transforms.size() <= 64:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = base_name
		mmi.multimesh = mm
		mmi.visibility_range_end = vis_range
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta("_batch2_sky_done", true)
		mmi.set_meta("b3_mi_done", true)
		mmi.set_meta("b4_done", true)
		mmi.set_meta("demo_mmi_done", true)
		mmi.set_meta("ho_mmi_done", true)
		mmi.set_meta("castle_cleared", true)
		mmi.set_meta("tower_cleared", true)
		parent.add_child(mmi)
		return mmi
	var buckets := {}
	for xf in transforms:
		var k := Vector2i(floori(xf.origin.x / 128.0), floori(xf.origin.z / 128.0))
		if not buckets.has(k):
			buckets[k] = []
		(buckets[k] as Array).append(xf)
	var first_mmi: MultiMeshInstance3D = null
	var idx := 0
	for k in buckets.keys():
		var arr: Array = buckets[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = arr.size()
		for i in range(arr.size()):
			mm.set_instance_transform(i, arr[i] as Transform3D)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = base_name if idx == 0 else ("%s_%d" % [base_name, idx])
		mmi.multimesh = mm
		mmi.visibility_range_end = vis_range
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta("_batch2_sky_done", true)
		mmi.set_meta("b3_mi_done", true)
		mmi.set_meta("b4_done", true)
		mmi.set_meta("demo_mmi_done", true)
		mmi.set_meta("ho_mmi_done", true)
		mmi.set_meta("castle_cleared", true)
		mmi.set_meta("tower_cleared", true)
		parent.add_child(mmi)
		if first_mmi == null:
			first_mmi = mmi
		idx += 1
	return first_mmi
