extends RefCounted
## 场地清障：把落在指定矩形或道路/车站前的植被/装饰实例从 MultiMesh 中剔除。
## 同时提供 MultiMesh CPU buffer 与 GPU instance 统一读写、颜色/尺寸分类及 B01/路缘清理工具。

const B01_PLAZA_JSON := "res://data/renewal/b01_plaza.json"
const B01_APRON_MIN := Vector3(266.0, 2.6, 226.0)
const B01_APRON_MAX := Vector3(305.8, 6.8, 256.5)
const B01_EGRESS_MIN := Vector3(267.5, 3.0, 242.0)
const B01_EGRESS_MAX := Vector3(303.0, 5.8, 256.0)
const STREAM_SCENES := "res://assets/world/stream_precision160/"
const STREAM_BUFFERS := "res://scripts/renewal/rebuild/assets/stream_multimesh/"
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")

static var _stream_buffer_indices: Dictionary = {}
static var _apron_bounds_cache: Array[Vector3] = []

static func b01_apron_bounds() -> Array[Vector3]:
	if not _apron_bounds_cache.is_empty():
		return _apron_bounds_cache
	var mn := B01_APRON_MIN
	var mx := B01_APRON_MAX
	if FileAccess.file_exists(B01_PLAZA_JSON):
		var f := FileAccess.open(B01_PLAZA_JSON, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				var ab: Dictionary = (parsed as Dictionary).get("apron_bounds", {})
				var amin = ab.get("min", [])
				var amax = ab.get("max", [])
				if amin is Array and amin.size() >= 3 and amax is Array and amax.size() >= 3:
					mn = Vector3(float(amin[0]), float(amin[1]), float(amin[2]))
					mx = Vector3(float(amax[0]), float(amax[1]), float(amax[2]))
	_apron_bounds_cache = [mn, mx]
	return _apron_bounds_cache

static func is_headless_renderer() -> bool:
	return DisplayServer.get_name() == "headless"

static func instance_stride(mm: MultiMesh) -> int:
	if mm == null:
		return 12
	return 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)

static func get_valid_buffer(mm: MultiMesh, allow_gpu_readback: bool = true) -> PackedFloat32Array:
	if mm == null or mm.instance_count <= 0:
		return PackedFloat32Array()
	var count := mm.instance_count * instance_stride(mm)
	var buf: PackedFloat32Array = mm.get_meta("_renewal_cpu_buffer", PackedFloat32Array())
	if buf.size() == count:
		return buf
	if mm.resource_path.begins_with(STREAM_SCENES):
		buf = _read_stream_buffer(mm.resource_path, count)
		if buf.size() == count:
			mm.set_meta("_renewal_cpu_buffer", buf)
			return buf
	if not allow_gpu_readback:
		return PackedFloat32Array()
	var detail := FrameBudget.begin_detail()
	buf = mm.buffer
	FrameBudget.end_detail(detail, "multimesh/read_buffer")
	if buf.size() == count:
		return buf
	return PackedFloat32Array()

static func set_instance_buffer(mm: MultiMesh, data: PackedFloat32Array) -> void:
	var detail := FrameBudget.begin_detail()
	mm.buffer = data
	FrameBudget.end_detail(detail, "multimesh/write_buffer")
	mm.set_meta("_renewal_cpu_buffer", data)

## Use the fitted bounds of a static partition for frustum and distance culling.
static func set_partition_buffer(mm: MultiMesh, data: PackedFloat32Array) -> void:
	set_instance_buffer(mm, data)
	var stride := instance_stride(mm)
	var mesh_bounds := mm.mesh.get_aabb()
	var bounds := read_buffer_transform(data, 0) * mesh_bounds
	for offset in range(stride, data.size(), stride):
		bounds = bounds.merge(read_buffer_transform(data, offset) * mesh_bounds)
	mm.custom_aabb = bounds

## Scene resources ship immutable. A prebuilt CPU copy avoids synchronous GPU
## readbacks when multiple cleanup passes inspect a newly streamed MultiMesh.
static func _read_stream_buffer(resource_path: String, count: int) -> PackedFloat32Array:
	var parts := resource_path.split("::", false, 1)
	if parts.size() != 2:
		return PackedFloat32Array()
	var scene := parts[0]
	var snapshot_path := STREAM_BUFFERS + scene.get_file().get_basename() + ".bin"
	if not _stream_buffer_indices.has(scene):
		var index := {}
		var snapshot := FileAccess.open(snapshot_path, FileAccess.READ)
		var source := FileAccess.open(scene, FileAccess.READ)
		if snapshot != null and source != null and snapshot.get_64() == source.get_length():
			var entries = snapshot.get_var()
			if entries is Dictionary:
				var payload := snapshot.get_buffer(snapshot.get_length() - snapshot.get_position())
				index = {"payload": payload, "entries": entries}
		_stream_buffer_indices[scene] = index
	var index: Dictionary = _stream_buffer_indices[scene]
	if index.is_empty():
		return PackedFloat32Array()
	var entry: Vector2i = index.entries.get(parts[1], Vector2i(-1, 0))
	var payload: PackedByteArray = index.payload
	if entry.x < 0 or entry.y != count or entry.x + count * 4 > payload.size():
		return PackedFloat32Array()
	return payload.slice(entry.x, entry.x + count * 4).to_float32_array()

static func read_buffer_transform(buf: PackedFloat32Array, offset: int) -> Transform3D:
	var bx := Vector3(buf[offset], buf[offset + 4], buf[offset + 8])
	var by := Vector3(buf[offset + 1], buf[offset + 5], buf[offset + 9])
	var bz := Vector3(buf[offset + 2], buf[offset + 6], buf[offset + 10])
	var org := Vector3(buf[offset + 3], buf[offset + 7], buf[offset + 11])
	return Transform3D(Basis(bx, by, bz), org)

static func write_buffer_transform(buf: PackedFloat32Array, offset: int, xf: Transform3D) -> void:
	var b: Basis = xf.basis
	buf[offset] = b.x.x
	buf[offset + 1] = b.y.x
	buf[offset + 2] = b.z.x
	buf[offset + 3] = xf.origin.x
	buf[offset + 4] = b.x.y
	buf[offset + 5] = b.y.y
	buf[offset + 6] = b.z.y
	buf[offset + 7] = xf.origin.y
	buf[offset + 8] = b.x.z
	buf[offset + 9] = b.y.z
	buf[offset + 10] = b.z.z
	buf[offset + 11] = xf.origin.z

static func get_instance_xf(mm: MultiMesh, buf: PackedFloat32Array, idx: int) -> Transform3D:
	if not buf.is_empty():
		var stride: int = instance_stride(mm)
		return read_buffer_transform(buf, idx * stride)
	return mm.get_instance_transform(idx)

static func get_instance_col(mm: MultiMesh, buf: PackedFloat32Array, idx: int) -> Color:
	if mm == null or not mm.use_colors:
		return Color.WHITE
	if not buf.is_empty():
		var o: int = idx * instance_stride(mm)
		return Color(buf[o + 12], buf[o + 13], buf[o + 14], buf[o + 15])
	return mm.get_instance_color(idx)

## 按保留索引和可选局部变换覆写重建 MultiMesh；兼容 --headless (buffer) 与 GPU 模式。
static func apply_mmi_edits(mmi: MultiMeshInstance3D, keep_indices: PackedInt32Array, xf_overrides: Dictionary = {}, allow_gpu_readback: bool = true, source_bounds: AABB = AABB()) -> Dictionary:
	if mmi == null or mmi.multimesh == null:
		return {"removed": 0, "modified": 0}
	var mm: MultiMesh = mmi.multimesh
	var old_count: int = mm.instance_count
	if keep_indices.size() == old_count and xf_overrides.is_empty():
		return {"removed": 0, "modified": 0}
	if keep_indices.is_empty():
		var empty_mm := MultiMesh.new()
		empty_mm.transform_format = mm.transform_format
		empty_mm.use_colors = mm.use_colors
		empty_mm.use_custom_data = mm.use_custom_data
		empty_mm.mesh = mm.mesh
		empty_mm.instance_count = 0
		mmi.multimesh = empty_mm
		mmi.visible = false
		return {"removed": old_count, "modified": 0}
	var buf: PackedFloat32Array = get_valid_buffer(mm, allow_gpu_readback)
	if buf.is_empty() and not allow_gpu_readback:
		return {"removed": 0, "modified": 0}
	var stride: int = instance_stride(mm)
	var source_indices: PackedInt32Array = mm.get_meta("site_clear_source_indices", PackedInt32Array())
	var track_indices := not source_indices.is_empty() or keep_indices.size() != old_count
	var nm := MultiMesh.new()
	nm.transform_format = mm.transform_format
	nm.use_colors = mm.use_colors
	nm.use_custom_data = mm.use_custom_data
	nm.mesh = mm.mesh
	nm.instance_count = keep_indices.size()
	if keep_indices.size() > 0:
		if not buf.is_empty():
			var detail := FrameBudget.begin_detail()
			var out_buf := _copy_kept_instances(buf, stride, keep_indices)
			if not xf_overrides.is_empty():
				for j in range(keep_indices.size()):
					var src: int = keep_indices[j]
					if xf_overrides.has(src):
						write_buffer_transform(out_buf, j * stride, xf_overrides[src])
			FrameBudget.end_detail(detail, "multimesh/copy_kept")
			if xf_overrides.is_empty() and source_bounds.has_surface():
				# Removing instances preserves the validity of the source bounds.
				set_instance_buffer(nm, out_buf)
				nm.custom_aabb = source_bounds
			elif nm.mesh != null and out_buf.size() >= stride:
				set_partition_buffer(nm, out_buf)
			else:
				set_instance_buffer(nm, out_buf)
		else:
			for j in range(keep_indices.size()):
				var src: int = keep_indices[j]
				var xf: Transform3D = xf_overrides[src] if xf_overrides.has(src) else get_instance_xf(mm, buf, src)
				nm.set_instance_transform(j, xf)
				if mm.use_colors:
					nm.set_instance_color(j, get_instance_col(mm, buf, src))
				if mm.use_custom_data:
					nm.set_instance_custom_data(j, mm.get_instance_custom_data(src))
	if track_indices:
		var indices := keep_indices
		if not source_indices.is_empty():
			indices = PackedInt32Array()
			indices.resize(keep_indices.size())
			for j in range(keep_indices.size()):
				indices[j] = source_indices[keep_indices[j]]
		nm.set_meta("site_clear_source_indices", indices)
	nm.set_meta("site_clear_edited", true)
	var old_visible_count := mm.visible_instance_count
	if old_visible_count >= 0:
		var visible_count := 0
		for i in keep_indices:
			if i < old_visible_count:
				visible_count += 1
		nm.visible_instance_count = visible_count
	mmi.multimesh = nm
	return {"removed": old_count - keep_indices.size(), "modified": xf_overrides.size()}

static func _copy_kept_instances(data: PackedFloat32Array, stride: int, keep: PackedInt32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := keep.size()
	var first := 0
	while first < count:
		var source := keep[first]
		var end := first + 1
		while end < count and keep[end] == source + (end - first):
			end += 1
		out.append_array(data.slice(source * stride, (source + end - first) * stride))
		first = end
	return out


static func rebuild_multimesh_filtered(mmi: MultiMeshInstance3D, keep_indices: PackedInt32Array, xf_overrides: Dictionary = {}) -> int:
	var res: Dictionary = apply_mmi_edits(mmi, keep_indices, xf_overrides)
	return int(res.get("removed", 0))

static func is_b3_non_foliage_name(node_name: String) -> bool:
	var low: String = node_name.to_lower()
	return low.contains("_b3_") and not (
		low.contains("_b3_deferredfoliage") or low.contains("_b3_foliage")
		or low.contains("_b4_fol_") or low.contains("_b4_bark_") or low.contains("_b4gap_"))

static func is_tree_trunk(col: Color, sz: Vector3) -> bool:
	return is_bark_color(col) and sz.y >= 0.55 and maxf(sz.x, sz.z) <= 1.25 \
		and minf(sz.x, sz.z) >= maxf(sz.x, sz.z) * 0.55 \
		and not is_balustrade_or_sign_piece(col, sz) \
		and col.to_html(false) not in ["854b3b", "5e4232", "71583f", "806345", "8a7653", "654732", "9a7a56"]

static func is_lantern_glow_color(c: Color) -> bool:
	return absf(c.r - 0.957) < 0.04 and absf(c.g - 0.839) < 0.04 and absf(c.b - 0.627) < 0.05

static func is_balustrade_or_sign_piece(col: Color, sz: Vector3) -> bool:
	# 桥与海滨步道栏杆立柱 (如 0.17x1.3x0.17 col=6e786a，排除高大褐色树干)
	if sz.x <= 0.28 and sz.z <= 0.28 and sz.y >= 0.85 and absf(sz.x - sz.z) <= 0.09 and (not is_bark_color(col) or sz.y <= 1.48):
		return true
	# 细长栏杆扶手与景区木牌面板 (如 3.8x0.8x0.14 col=537a68)
	if minf(sz.x, sz.z) <= 0.25 and maxf(sz.x, sz.z) >= 1.15 and sz.y >= 0.30 and sz.y <= 1.65:
		return true
	# SeaWalk/栈桥石质/混凝土承台桩柱 (0.6xHx0.6 col=a3a28b，排除深棕木质树干)
	if sz.x >= 0.45 and sz.z >= 0.45 and sz.y >= 1.40 and not is_bark_color(col) and absf(col.r - col.g) < 0.09 and absf(col.g - col.b) < 0.14 and col.r > 0.35:
		return true
	return false

static func is_green_foliage_color(c: Color) -> bool:
	return c.g > 0.18 and c.g >= c.r + 0.02 and c.g >= c.b - 0.03 and (c.g - minf(c.r, c.b)) >= 0.06

static func is_flower_color(c: Color, sz: Vector3) -> bool:
	if is_lantern_glow_color(c):
		return false
	if maxf(sz.x, sz.z) > 1.8 or sz.y > 1.8:
		return false
	# 粉/洋红/紫红花卉
	if c.r >= 0.52 and c.b >= 0.38 and c.r >= c.g + 0.08:
		return true
	# 暖黄/橘红矮花簇
	if c.r >= 0.65 and c.g >= 0.42 and c.b <= 0.42 and maxf(sz.x, sz.z) <= 1.25 and sz.y <= 0.95:
		return true
	# 珊瑚岛灌木顶端白花团及无染色纯白植物簇（由外部 is_b3_non_foliage_name 保护建筑构件）
	if c.r >= 0.88 and c.g >= 0.88 and c.b >= 0.88 and maxf(sz.x, sz.z) <= 1.25 and sz.y <= 1.45:
		return true
	return false

static func is_bark_color(c: Color) -> bool:
	return c.r > c.g + 0.03 and c.g > c.b + 0.015 and c.r >= 0.22 and c.r <= 0.74 and c.b <= 0.45

## 识别误归类到 _B3_DeferredFoliage / _B4_fol_* 中的旧路灯杆 (3b5354) 与灯罩/支架 (a8bdb2)。
static func is_misclassified_road_fixture(col: Color, sz: Vector3) -> bool:
	var hex: String = col.to_html(false).to_lower()
	# 暗铁旧路灯杆 (0.15, 4.2, 0.15) col=3b5354
	if (hex == "3b5354" or (absf(col.r - 0.231) < 0.035 and absf(col.g - 0.325) < 0.035 and absf(col.b - 0.329) < 0.035)) \
		and maxf(sz.x, sz.z) <= 0.35 and sz.y >= 1.50 and sz.y <= 5.20:
		return true
	# 旧路灯罩/挑臂面板 (0.7, 0.55, 0.1) col=a8bdb2
	if (hex == "a8bdb2" or (absf(col.r - 0.659) < 0.035 and absf(col.g - 0.741) < 0.035 and absf(col.b - 0.698) < 0.035)) \
		and minf(sz.x, sz.z) <= 0.25 and maxf(sz.x, sz.z) <= 1.05 and sz.y >= 0.25 and sz.y <= 0.90:
		return true
	return false

## 识别直接侵占开放非桥道路（且位于全部建筑与室外楼梯之外）的旧 MultiMesh 路障杂物。
## 注意：严格排除宽大平板地面/屋顶/建筑主墙，仅匹配路边柱、栏杆、长椅、牌柱与误入道路的小件。
static func is_open_road_blocking_mmi_prop(node_name: String, col: Color, sz: Vector3) -> bool:
	if is_lantern_glow_color(col):
		return false
	# 绝不误删宽大地面/甲板平板或大型建筑结构/风车立腿
	if sz.y <= 0.25 and maxf(sz.x, sz.z) >= 2.0:
		return false
	var is_pole_shape: bool = maxf(sz.x, sz.z) <= 0.80 and sz.y >= 0.25 and sz.y <= 18.0
	var is_rail_shape: bool = minf(sz.x, sz.z) <= 0.35 and maxf(sz.x, sz.z) <= 20.0 and sz.y >= 0.15 and sz.y <= 2.40
	if not is_pole_shape and not is_rail_shape and (maxf(sz.x, sz.z) > 6.5 or sz.y > 4.6):
		return false
	var low: String = node_name.to_lower()
	if low.contains("_roof") or low.contains("_b4_wm_legs") or low.contains("_b3_window_glass"):
		return false
	# 1) 误分类的 3b5354 路灯杆与 a8bdb2 灯罩（无论在 _B3_DeferredFoliage / _B4_fol_* 或原始 MMI）
	if is_misclassified_road_fixture(col, sz):
		return true
	var hex: String = col.to_html(false).to_lower()
	var is_b3_nonveg: bool = is_b3_non_foliage_name(node_name)
	# 2) 棕色 5e4232 路边立柱与栏杆件（包括被 batch3 归入 _B3_DEF_wall / _B3_A*_wall 的实例）
	if hex == "5e4232":
		if maxf(sz.x, sz.z) <= 0.50 and sz.y >= 0.20 and sz.y <= 18.0:
			return true
		if minf(sz.x, sz.z) <= 0.30 and maxf(sz.x, sz.z) <= 18.0 and sz.y >= 0.15 and sz.y <= 1.60:
			return true
	# 3) _B3_* 非植被桶中极少数明确的独立木杆/花簇/栅栏件（配合外部道路中线及建筑保护框校验）
	if is_b3_nonveg:
		if hex in ["6d5741", "5e4232", "72553c", "765745", "9d3e32", "ffffff"] and maxf(sz.x, sz.z) <= 0.50 and sz.y >= 0.35 and sz.y <= 18.0:
			return true
		if hex in ["5e4232", "72553c", "765745", "6d5741", "806345", "9e8862", "9d3e32", "e8d49a", "967e5c", "c9b695", "d8cdb4", "ffffff"] and minf(sz.x, sz.z) <= 0.30 and maxf(sz.x, sz.z) <= 18.0 and sz.y >= 0.15 and sz.y <= 1.60:
			return true
		if hex == "faf6f0" and maxf(sz.x, sz.z) <= 0.45 and sz.y <= 0.25:
			return true
		return false
	# 4) 原始/植被桶中独立细杆、农田栅栏、栏杆横条与花茎/树皮细枝
	if low.contains("_b3_deferredfoliage") or low.contains("_b4_fol_") or low.contains("_b4_bark_"):
		if maxf(sz.x, sz.z) <= 0.20 and sz.y <= 0.95:
			return true
	if hex in ["6d5741", "967650", "854b3b", "806345", "6e786a", "aa8863", "9e8862", "77634f", "72553c", "765745", "795e42", "8e7753", "684a35", "9d3e32", "e8d49a", "967e5c", "c9b695", "d8cdb4", "8c795e", "cec6b3", "c7b997", "eee6d5", "ffffff", "ddd2b8", "e3cfaa"]:
		if maxf(sz.x, sz.z) <= 0.80 and sz.y >= 0.25 and sz.y <= 18.0:
			return true
		if minf(sz.x, sz.z) <= 0.35 and maxf(sz.x, sz.z) <= 20.0 and sz.y >= 0.15 and sz.y <= 2.40:
			return true
	# 5) 原始 MMI 中侵占开放道路的旧长椅、路牌面板、矮墙、纪念章/展示台与地面小杂物
	if hex == "ffffff" and maxf(sz.x, sz.z) <= 6.00 and sz.y <= 2.30 and minf(sz.x, sz.z) <= 1.25:
		return true
	if hex in ["647e70", "8c857b"] and minf(sz.x, sz.z) <= 0.45 and maxf(sz.x, sz.z) >= 2.00 and maxf(sz.x, sz.z) <= 5.50 and sz.y >= 0.50 and sz.y <= 0.95:
		return true
	if hex in ["c8b89b", "58796f"] and maxf(sz.x, sz.z) <= 1.45 and sz.y >= 0.50 and sz.y <= 1.85:
		return true
	if hex == "e8ddc8" and maxf(sz.x, sz.z) >= 2.20 and maxf(sz.x, sz.z) <= 3.20 and minf(sz.x, sz.z) <= 0.90 and sz.y >= 0.80 and sz.y <= 1.50:
		return true
	if hex in ["aaa18c", "eee2c9"] and maxf(sz.x, sz.z) <= 0.70 and sz.y <= 0.45:
		return true
	return false

static func is_coral_reef_flora(wp_y: float, ground_h: float, col: Color, sz: Vector3) -> bool:
	if wp_y >= -2.68:
		return false
	if is_green_foliage_color(col):
		return false
	var bot: float = wp_y - sz.y * 0.5
	var gap: float = absf(bot - ground_h)
	if gap <= 0.35 and (col.r >= 0.68 or col.b >= 0.66) and maxf(sz.x, sz.z) <= 1.25 and sz.y <= 1.25:
		return true
	return false

static func is_vegetation_instance(node_name: String, col: Color, sz: Vector3) -> bool:
	if is_b3_non_foliage_name(node_name):
		return false
	if is_lantern_glow_color(col):
		return false
	if is_balustrade_or_sign_piece(col, sz):
		return false
	var low: String = node_name.to_lower()
	if low.contains("_b4_fol_") or low.contains("_b4_bark_") or low.contains("_b4gap_") \
		or low.contains("foliage") or low.contains("shrub") or low.contains("bush") or low.contains("flower"):
		return true
	if is_green_foliage_color(col):
		return true
	if is_flower_color(col, sz):
		return true
	return false

static func is_apron_vegetation(wp: Vector3, col: Color, sz: Vector3) -> bool:
	var apron := b01_apron_bounds()
	return AABB(apron[0], apron[1] - apron[0]).has_point(wp) \
		and not is_balustrade_or_sign_piece(col, sz) \
		and (is_green_foliage_color(col) or is_flower_color(col, sz) or is_tree_trunk(col, sz))

static func clear_rect(world: Node, center: Vector3, size: Vector2, y_min: float, y_max: float) -> int:
	if world == null:
		return 0
	return clear_rects(world, [{"center": center, "size": size, "y_min": y_min, "y_max": y_max}])

## 批量版：一次遍历处理多个场地矩形，避免每栋都全图扫描。
## rects 元素：{"center":Vector3, "size":Vector2, "y_min":float, "y_max":float}
static func clear_rects(world: Node, rects: Array, name_filter: Array = []) -> int:
	var removed: int = 0
	if world == null or rects.size() == 0:
		return 0
	var nodes: Array = world.find_children("*", "MultiMeshInstance3D", true, false)
	for n in nodes:
		if name_filter.size() > 0:
			var low: String = str(n.name).to_lower()
			var hit_name: bool = false
			for f in name_filter:
				if low.contains(str(f)):
					hit_name = true
					break
			if not hit_name:
				continue
		var mmi: MultiMeshInstance3D = n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.instance_count == 0:
			continue
		var mm: MultiMesh = mmi.multimesh
		var buf: PackedFloat32Array = get_valid_buffer(mm)
		var xf: Transform3D = mmi.global_transform
		var keep := PackedInt32Array()
		var changed: bool = false
		for i in range(mm.instance_count):
			var local_xf: Transform3D = get_instance_xf(mm, buf, i)
			var wp: Vector3 = xf * local_xf.origin
			var hit: bool = false
			for r in rects:
				var c: Vector3 = r["center"]
				var sz: Vector2 = r["size"]
				if wp.x > c.x - sz.x * 0.5 and wp.x < c.x + sz.x * 0.5 \
					and wp.z > c.z - sz.y * 0.5 and wp.z < c.z + sz.y * 0.5 \
					and wp.y > float(r["y_min"]) and wp.y < float(r["y_max"]):
					hit = true
					break
			if hit:
				changed = true
			else:
				keep.append(i)
		if changed:
			removed += rebuild_multimesh_filtered(mmi, keep)
	return removed

## 清理 B01 出发站台前广场、门前台阶周围粉花/杂草/小型路牌阻碍物，以及道路重建边缘小杂物。
static func clear_b01_and_road_edges(world_or_stream: Node, corridor_fn: Callable = Callable()) -> int:
	if world_or_stream == null:
		return 0
	var removed: int = 0
	var roots: Array[Node] = []
	if str(world_or_stream.name).begins_with("Cell_"):
		roots.append(world_or_stream)
	else:
		var has_stream_cells: bool = false
		for ch in world_or_stream.get_children():
			if str(ch.name).begins_with("Cell_"):
				has_stream_cells = true
				break
		for cname in ["Cell_2_1", "Cell_2_2", "Cell_3_1", "Cell_3_2"]:
			var c: Node = world_or_stream.get_node_or_null(cname)
			if c != null:
				roots.append(c)
		if roots.is_empty() and not has_stream_cells:
			roots.append(world_or_stream)
	for root in roots:
		var mmis: Array = root.find_children("*", "MultiMeshInstance3D", true, false)
		for n in mmis:
			var mmi: MultiMeshInstance3D = n as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null or mmi.multimesh.instance_count == 0:
				continue
			var node_name: String = str(mmi.name)
			if is_b3_non_foliage_name(node_name):
				continue
			var mm: MultiMesh = mmi.multimesh
			if mm.mesh == null:
				continue
			var buf: PackedFloat32Array = get_valid_buffer(mm)
			var gxf: Transform3D = mmi.global_transform
			var mesh_sz: Vector3 = mm.mesh.get_aabb().size
			var keep := PackedInt32Array()
			var changed: bool = false
			for i in range(mm.instance_count):
				var lxf: Transform3D = get_instance_xf(mm, buf, i)
				var wxf: Transform3D = gxf * lxf
				var wp: Vector3 = wxf.origin
				var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
				var sz := Vector3(mesh_sz.x * sc.x, mesh_sz.y * sc.y, mesh_sz.z * sc.z)
				var col: Color = get_instance_col(mm, buf, i)
				var strip_it: bool = false
				if is_apron_vegetation(wp, col, sz):
					strip_it = true
				elif corridor_fn.is_valid() and is_vegetation_instance(node_name, col, sz):
					var res: Variant = corridor_fn.call(wp)
					if res is Dictionary and not res.is_empty():
						var dist_xz: float = float(res.get("dist_xz", 999.0))
						var hw: float = float(res.get("hw", 0.0))
						var road_y: float = float(res.get("road_y", wp.y))
						var bot: float = wp.y - sz.y * 0.5
						var top: float = wp.y + sz.y * 0.5
						if dist_xz <= hw + 0.65 and top >= road_y - 0.15 and bot <= road_y + 3.2:
							strip_it = true
				if strip_it:
					changed = true
				else:
					keep.append(i)
			if changed:
				removed += rebuild_multimesh_filtered(mmi, keep)
		# 禁用 B01 门前广场步出通道上残留的微型花丛/牌柱碰撞体，保留建筑本体及 Z01 纪念章台柱碰撞。
		var bodies: Array = root.find_children("*", "StaticBody3D", true, false)
		for bn in bodies:
			var sb: StaticBody3D = bn as StaticBody3D
			if sb == null:
				continue
			var sbn: String = str(sb.name)
			if sbn.begins_with("SiteFix") or sbn.begins_with("Station") or sbn.begins_with("Road"):
				continue
			for child in sb.get_children():
				var cs: CollisionShape3D = child as CollisionShape3D
				if cs == null or cs.disabled or not (cs.shape is BoxShape3D):
					continue
				var pos: Vector3 = cs.global_position
				if Vector2(pos.x - 294.5, pos.z - 252.0).length() < 0.95:
					continue
				if pos.x >= B01_EGRESS_MIN.x and pos.x <= B01_EGRESS_MAX.x \
					and pos.z >= B01_EGRESS_MIN.z and pos.z <= B01_EGRESS_MAX.z \
					and pos.y >= B01_EGRESS_MIN.y and pos.y <= B01_EGRESS_MAX.y:
					var bs: Vector3 = (cs.shape as BoxShape3D).size
					if maxf(bs.x, bs.z) <= 0.85 and bs.y <= 1.75:
						cs.set_deferred("disabled", true)
						removed += 1
	return removed

## 根据已清除树冠的 XZ 坐标，剔除下方残留且非栏杆/标志牌的树干实例。
static func strip_trunks_near_points(root: Node, crown_xz: Array[Vector2], radius: float = 1.25) -> int:
	if root == null or crown_xz.is_empty():
		return 0
	var removed: int = 0
	var mmis: Array = root.find_children("*", "MultiMeshInstance3D", true, false)
	for n in mmis:
		var mmi: MultiMeshInstance3D = n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null or mmi.multimesh.instance_count == 0:
			continue
		var node_name: String = str(mmi.name)
		if is_b3_non_foliage_name(node_name):
			continue
		var mm: MultiMesh = mmi.multimesh
		var buf: PackedFloat32Array = get_valid_buffer(mm)
		var gxf: Transform3D = mmi.global_transform
		var msz: Vector3 = mm.mesh.get_aabb().size
		var keep := PackedInt32Array()
		var changed: bool = false
		for i in range(mm.instance_count):
			var lxf: Transform3D = get_instance_xf(mm, buf, i)
			var wxf: Transform3D = gxf * lxf
			var wp: Vector3 = wxf.origin
			var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
			var sz := Vector3(msz.x * sc.x, msz.y * sc.y, msz.z * sc.z)
			var col: Color = get_instance_col(mm, buf, i)
			var kill_trunk: bool = false
			if is_tree_trunk(col, sz):
				var p2 := Vector2(wp.x, wp.z)
				for cr in crown_xz:
					if p2.distance_to(cr) <= radius:
						kill_trunk = true
						break
			if kill_trunk:
				changed = true
			else:
				keep.append(i)
		if changed:
			removed += rebuild_multimesh_filtered(mmi, keep)
	return removed
