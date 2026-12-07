extends RefCounted
## 沧溟上元海滨古坊市 V5 · Blender GLB 模块化古建件、专型摊贩、手持动作道具与鱼灯巡游加载器
## 严格执行：
##   1) Mobile 安全红线（metallic=0.0, roughness>=0.78, CULL_DISABLED）；
##   2) 白天走进去如古代海港市镇：纸窗与纸灯笼晴昼 emission=0.0，入夜才逐级亮起上元灯火！

const ARCH_KIT_PATH := "res://assets/bazaar/bazaar_arch_kit_v2.glb"
const PROPS_KIT_PATH := "res://assets/bazaar/bazaar_props_kit_v2.glb"
const KIT_CACHE_PATH := "res://data/renewal/bazaar_asset_kit_v5.res"

static var _meshes: Dictionary = {}
static var _glow_lantern_mats: Array[StandardMaterial3D] = []
static var _glow_red_mats: Array[StandardMaterial3D] = []
static var _glow_window_mats: Array[StandardMaterial3D] = []
static var _glow_ember_mats: Array[StandardMaterial3D] = []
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
				for m_v in _meshes.values():
					if m_v is Mesh:
						_sanitize_mesh_materials(m_v as Mesh)
				print("BAZAAR_ASSET_KIT_V5_LOADED meshes=%d" % _meshes.size())
				return _meshes
	_load_glb(ARCH_KIT_PATH)
	_load_glb(PROPS_KIT_PATH)
	print("BAZAAR_ASSET_KIT_V5_LOADED meshes=%d" % _meshes.size())
	return _meshes


static func _load_glb(res_path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(res_path)
	if bytes.is_empty():
		push_warning("BAZAAR_ASSET_KIT_V5 missing bytes: " + res_path)
		return
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(bytes, "", state)
	if err != OK:
		push_warning("BAZAAR_ASSET_KIT_V5 parse error=%d path=%s" % [err, res_path])
		return
	var root: Node3D = doc.generate_scene(state)
	if root == null:
		return
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.mesh != null:
			var m: Mesh = mi.mesh
			_sanitize_mesh_materials(m)
			_meshes[str(mi.name)] = m
	root.free()


static func _sanitize_mesh_materials(m: Mesh) -> void:
	var sc := m.get_surface_count()
	for i in range(sc):
		var mat := m.surface_get_material(i)
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			sm.metallic = 0.0
			sm.roughness = maxf(sm.roughness, 0.78)
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
			var mname := str(sm.resource_name)
			if mname.find("PaperLanternRed") >= 0:
				sm.emission_enabled = true
				sm.emission_energy_multiplier = 0.0
				if not _glow_red_mats.has(sm):
					_glow_red_mats.append(sm)
			elif mname.find("PaperLantern") >= 0:
				sm.emission_enabled = true
				sm.emission_energy_multiplier = 0.0
				if not _glow_lantern_mats.has(sm):
					_glow_lantern_mats.append(sm)
			elif mname.find("PaperWindow") >= 0:
				sm.emission_enabled = true
				sm.emission_energy_multiplier = 0.0
				if not _glow_window_mats.has(sm):
					_glow_window_mats.append(sm)
			elif mname.find("EmberGlow") >= 0:
				sm.emission_enabled = true
				sm.emission_energy_multiplier = 0.55
				if not _glow_ember_mats.has(sm):
					_glow_ember_mats.append(sm)


static func get_mesh(mesh_name: String) -> Mesh:
	ensure_loaded()
	return _meshes.get(mesh_name, null) as Mesh


static func sync_night(night_f: float, sunset_f: float) -> void:
	ensure_loaded()
	# Strictly 0.0 during clear day! Only light up at dusk/night!
	var active_f := maxf(night_f, sunset_f * 0.65)
	var is_lit := active_f >= 0.12
	var win_e := (sunset_f * 0.65 + night_f * 1.45) if is_lit else 0.0
	var red_e := (sunset_f * 0.95 + night_f * 1.65) if is_lit else 0.0
	var lan_e := (sunset_f * 1.05 + night_f * 1.85) if is_lit else 0.0
	for sm in _glow_window_mats:
		if sm != null:
			sm.emission_energy_multiplier = win_e
	for sm in _glow_red_mats:
		if sm != null:
			sm.emission_energy_multiplier = red_e
	for sm in _glow_lantern_mats:
		if sm != null:
			sm.emission_energy_multiplier = lan_e
	for sm in _glow_ember_mats:
		if sm != null:
			sm.emission_energy_multiplier = 0.55 + sunset_f * 0.45 + night_f * 0.65


static func _tag_node(gi: GeometryInstance3D, vis_range: float, cast_shadow: bool) -> void:
	gi.visibility_range_end = vis_range
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi.set_meta("_batch2_sky_done", true)
	gi.set_meta("b3_mi_done", true)
	gi.set_meta("b4_done", true)
	gi.set_meta("demo_mmi_done", true)
	gi.set_meta("ho_mmi_done", true)
	gi.set_meta("castle_cleared", true)
	gi.set_meta("tower_cleared", true)


static func spawn_mesh(
	parent: Node,
	mesh_name: String,
	xf: Transform3D = Transform3D.IDENTITY,
	vis_range: float = 900.0,
	cast_shadow: bool = false,
	node_name: String = ""
) -> MeshInstance3D:
	if parent == null:
		return null
	var m := get_mesh(mesh_name)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = node_name if node_name != "" else mesh_name
	mi.mesh = m
	mi.transform = xf
	_tag_node(mi, vis_range, cast_shadow)
	parent.add_child(mi)
	return mi


static func spawn_multimesh(
	parent: Node,
	mesh_name: String,
	transforms: Array[Transform3D],
	vis_range: float = 900.0,
	cast_shadow: bool = false,
	node_name: String = ""
) -> MultiMeshInstance3D:
	if parent == null or transforms.is_empty():
		return null
	var m := get_mesh(mesh_name)
	if m == null:
		return null
	var base_name := node_name if node_name != "" else (mesh_name + "_MM")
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
		_tag_node(mmi, vis_range, cast_shadow)
		parent.add_child(mmi)
		return mmi
	# 超过 64 实例按 128m 空间分桶，确保远距视锥与 visibility_range_end 精准剔除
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
		_tag_node(mmi, vis_range, cast_shadow)
		parent.add_child(mmi)
		if first_mmi == null:
			first_mmi = mmi
		idx += 1
	return first_mmi
