extends RefCounted
## 沧溟古坊市 V8 · 大陆同级 1.78~2.12m 头身比古装人物工厂、6 位重点剧情 NPC、月照大戏苑 4 人歌舞+打铁花、3 巡街货郎担
## 架构优化（V8.1 6-部位顶点色合批）：
##   - 保持严格对齐主角 (1.83m) 与大陆主线 NPC 的完整细节（靴履/双腿/交领/玉带/分层下裳/褙子/披风/围裙/顶发后发/眉眼/长须/宋制冠帽）；
##   - 按 6 个可动骨骼部位（躯干长袍 / 头冠须发 / 左臂 / 右臂 / 左腿 / 右腿）通过 SurfaceTool 合并为 6 个顶点色 ArrayMesh，
##     共享同一 Mobile 安全材质（SPECULAR_DISABLED + CULL_DISABLED + vertex_color_use_as_albedo），每人 Draw Call 从 ~32 锐减至 6！
##   - 仅重点 NPC 躯干与头部投射阴影，并统一挂载 _batch2_sky_done/b3_mi_done/b4_done 风格化免疫标记。

const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")
const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")

static var _vcol_mat: StandardMaterial3D
static var _mat_cache: Dictionary = {}

const _CUBE_FACES := [
	# +Z (front)
	{"n": Vector3(0, 0, 1), "v": [Vector3(-0.5, -0.5, 0.5), Vector3(0.5, -0.5, 0.5), Vector3(0.5, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5)]},
	# -Z (back)
	{"n": Vector3(0, 0, -1), "v": [Vector3(0.5, -0.5, -0.5), Vector3(-0.5, -0.5, -0.5), Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5)]},
	# +X (right)
	{"n": Vector3(1, 0, 0), "v": [Vector3(0.5, -0.5, 0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(0.5, 0.5, 0.5)]},
	# -X (left)
	{"n": Vector3(-1, 0, 0), "v": [Vector3(-0.5, -0.5, -0.5), Vector3(-0.5, -0.5, 0.5), Vector3(-0.5, 0.5, 0.5), Vector3(-0.5, 0.5, -0.5)]},
	# +Y (top)
	{"n": Vector3(0, 1, 0), "v": [Vector3(-0.5, 0.5, 0.5), Vector3(0.5, 0.5, 0.5), Vector3(0.5, 0.5, -0.5), Vector3(-0.5, 0.5, -0.5)]},
	# -Y (bottom)
	{"n": Vector3(0, -1, 0), "v": [Vector3(-0.5, -0.5, -0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, -0.5, 0.5), Vector3(-0.5, -0.5, 0.5)]},
]


static func _get_vcol_mat() -> StandardMaterial3D:
	if _vcol_mat != null:
		return _vcol_mat
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.86
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_vcol_mat = m
	return m


static func get_mat(col: Color, rough: float = 0.86, emit_e: float = 0.0) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f" % [col.to_html(true), rough, emit_e]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit_e
	_mat_cache[key] = m
	return m


static func _tag_immune(mi: GeometryInstance3D, vis: float, cast_sh: bool) -> void:
	mi.visibility_range_end = vis
	mi.visibility_range_end_margin = 20.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)


static func _push_box(arr: Array, sz: Vector3, pos: Vector3, col: Color, rot: Vector3 = Vector3.ZERO) -> void:
	arr.append({"sz": sz, "pos": pos, "col": col, "rot": rot})


static func _commit_merged(parent: Node3D, nm: String, boxes: Array, vis: float, cast_sh: bool) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b_v in boxes:
		var b := b_v as Dictionary
		var sz: Vector3 = b["sz"]
		var pos: Vector3 = b["pos"]
		var col: Color = b["col"]
		var rot: Vector3 = b["rot"]
		var basis := Basis.from_euler(rot) if rot != Vector3.ZERO else Basis.IDENTITY
		st.set_color(col)
		for f_v in _CUBE_FACES:
			var f := f_v as Dictionary
			var n: Vector3 = (basis * (f["n"] as Vector3)).normalized()
			var vs: Array = f["v"]
			var p0: Vector3 = pos + basis * ((vs[0] as Vector3) * sz)
			var p1: Vector3 = pos + basis * ((vs[1] as Vector3) * sz)
			var p2: Vector3 = pos + basis * ((vs[2] as Vector3) * sz)
			var p3: Vector3 = pos + basis * ((vs[3] as Vector3) * sz)
			st.set_normal(n)
			st.add_vertex(p0)
			st.set_normal(n)
			st.add_vertex(p1)
			st.set_normal(n)
			st.add_vertex(p2)
			st.set_normal(n)
			st.add_vertex(p0)
			st.set_normal(n)
			st.add_vertex(p2)
			st.set_normal(n)
			st.add_vertex(p3)
	var mesh := st.commit()
	var mat := _get_vcol_mat()
	if mesh != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	_tag_immune(mi, vis, cast_sh)
	parent.add_child(mi)
	return mi


static func _spawn_kit_prop(parent: Node3D, mesh_key: String, pos: Vector3, vis: float, nm: String, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var basis := Basis.from_euler(rot).scaled(scl)
	var mi := BazaarAssetKit.spawn_mesh(parent, mesh_key, Transform3D(basis, pos), vis, false, nm)
	if mi != null:
		_tag_immune(mi, vis, false)
	return mi


## 生成与主角 (1.83m) 及大陆剧情 NPC 同级比例的精致古装人物（裸高 1.785m，肩宽 0.73m，头宽 0.38m，仅 6 个合批 Draw Call！）
static func spawn_natural_person(
	parent: Node3D,
	pname: String,
	pos: Vector3,
	yaw: float,
	robe_col: Color,
	hair_col: Color = Color(0.14, 0.11, 0.10),
	has_hat: bool = false,
	apron_col: Color = Color(0, 0, 0, 0),
	head_style: String = "",
	sash_col: Color = Color(0.76, 0.58, 0.30),
	scale_h: float = 1.0,
	opts: Dictionary = {}
) -> Dictionary:
	var root := Node3D.new()
	root.name = pname
	root.position = pos
	root.rotation.y = yaw
	if not is_equal_approx(scale_h, 1.0):
		root.scale = Vector3.ONE * scale_h
	parent.add_child(root)

	var is_hero := bool(opts.get("hero", false))
	var cast_body_sh := bool(opts.get("cast_shadow", is_hero))
	var vis_main := 220.0 if is_hero else 128.0

	var skin_col: Color = opts.get("skin_col", Color(0.95, 0.80, 0.68)) as Color
	var pants_col: Color = opts.get("pants_col", robe_col.darkened(0.26)) as Color
	var shoe_col: Color = opts.get("shoe_col", Color(0.18, 0.14, 0.12)) as Color
	var trim_col: Color = opts.get("trim_col", robe_col.lightened(0.18)) as Color
	var skirt_col: Color = opts.get("skirt_col", robe_col.darkened(0.12)) as Color
	var eye_col := Color(0.10, 0.09, 0.10)
	var gold_col := Color("#e8c36c")
	var jade_col := Color("#54a88e")
	var white_col := Color("#f4efe4")
	var dark_cap_col := Color("#1f222a")

	# 1) 双腿与贴地靴履（各合批为 1 Draw Call）
	var leg_l := Node3D.new()
	leg_l.name = "LegL"
	leg_l.position = Vector3(0.115, 0.78, 0.0)
	root.add_child(leg_l)
	var leg_boxes: Array = []
	_push_box(leg_boxes, Vector3(0.15, 0.66, 0.16), Vector3(0.0, -0.35, 0.0), pants_col)
	_push_box(leg_boxes, Vector3(0.16, 0.12, 0.22), Vector3(0.0, -0.72, 0.02), shoe_col)
	_commit_merged(leg_l, "LegLMerged", leg_boxes, vis_main, false)

	var leg_r := Node3D.new()
	leg_r.name = "LegR"
	leg_r.position = Vector3(-0.115, 0.78, 0.0)
	root.add_child(leg_r)
	_commit_merged(leg_r, "LegRMerged", leg_boxes, vis_main, false)

	# 2) 宋明交领长袍躯干 + 玉带 + 下裳 + 褙子/披风/围裙（整体合批为 1 Draw Call！）
	var torso_boxes: Array = []
	_push_box(torso_boxes, Vector3(0.44, 0.60, 0.25), Vector3(0.0, 1.08, 0.0), robe_col)
	_push_box(torso_boxes, Vector3(0.11, 0.50, 0.268), Vector3(0.0, 1.08, 0.006), trim_col)
	_push_box(torso_boxes, Vector3(0.32, 0.09, 0.272), Vector3(0.0, 1.35, 0.005), trim_col)
	if is_hero:
		_push_box(torso_boxes, Vector3(0.18, 0.16, 0.025), Vector3(0.0, 1.15, 0.132), sash_col)
	_push_box(torso_boxes, Vector3(0.47, 0.11, 0.278), Vector3(0.0, 0.84, 0.0), sash_col)
	_push_box(torso_boxes, Vector3(0.10, 0.34, 0.04), Vector3(0.0, 0.64, 0.138), sash_col)
	if is_hero:
		_push_box(torso_boxes, Vector3(0.075, 0.09, 0.03), Vector3(0.14, 0.68, 0.142), jade_col)

	var short_robe := bool(opts.get("short_robe", false))
	if short_robe:
		_push_box(torso_boxes, Vector3(0.47, 0.34, 0.27), Vector3(0.0, 0.64, 0.0), skirt_col)
	else:
		_push_box(torso_boxes, Vector3(0.48, 0.44, 0.28), Vector3(0.0, 0.58, 0.0), skirt_col)
		_push_box(torso_boxes, Vector3(0.52, 0.24, 0.30), Vector3(0.0, 0.30, 0.0), skirt_col)
		if is_hero:
			_push_box(torso_boxes, Vector3(0.535, 0.055, 0.31), Vector3(0.0, 0.20, 0.0), sash_col)

	if opts.has("beizi_col"):
		var bzc: Color = opts["beizi_col"] as Color
		_push_box(torso_boxes, Vector3(0.15, 0.96, 0.286), Vector3(0.165, 0.84, 0.004), bzc)
		_push_box(torso_boxes, Vector3(0.15, 0.96, 0.286), Vector3(-0.165, 0.84, 0.004), bzc)
		_push_box(torso_boxes, Vector3(0.47, 0.96, 0.06), Vector3(0.0, 0.84, -0.135), bzc)
	if opts.has("cloak_col"):
		var clkc: Color = opts["cloak_col"] as Color
		_push_box(torso_boxes, Vector3(0.56, 0.12, 0.31), Vector3(0.0, 1.34, -0.015), clkc)
		_push_box(torso_boxes, Vector3(0.50, 0.94, 0.08), Vector3(0.0, 0.86, -0.17), clkc)
	if apron_col.a > 0.1:
		_push_box(torso_boxes, Vector3(0.36, 0.64, 0.045), Vector3(0.0, 0.58, 0.152), apron_col)
		_push_box(torso_boxes, Vector3(0.28, 0.28, 0.04), Vector3(0.0, 1.04, 0.145), apron_col)
	if opts.has("towel_col"):
		_push_box(torso_boxes, Vector3(0.14, 0.34, 0.30), Vector3(0.20, 1.24, 0.02), opts["towel_col"] as Color)
	_commit_merged(root, "TorsoMerged", torso_boxes, vis_main, cast_body_sh)

	# 3) 双臂宽袖（肩宽 0.73m，各合批为 1 Draw Call！）
	var arm_boxes: Array = []
	_push_box(arm_boxes, Vector3(0.14, 0.54, 0.15), Vector3(0.0, -0.23, 0.0), robe_col)
	_push_box(arm_boxes, Vector3(0.165, 0.09, 0.175), Vector3(0.0, -0.44, 0.0), trim_col)
	_push_box(arm_boxes, Vector3(0.12, 0.11, 0.12), Vector3(0.0, -0.52, 0.02), skin_col)
	if bool(opts.get("water_sleeves", false)):
		_push_box(arm_boxes, Vector3(0.14, 0.44, 0.16), Vector3(0.0, -0.66, 0.02), white_col)

	var arm_l := Node3D.new()
	arm_l.name = "ArmL"
	arm_l.position = Vector3(0.295, 1.30, 0.0)
	root.add_child(arm_l)
	_commit_merged(arm_l, "ArmLMerged", arm_boxes, vis_main, false)

	var arm_r := Node3D.new()
	arm_r.name = "ArmR"
	arm_r.position = Vector3(-0.295, 1.30, 0.0)
	root.add_child(arm_r)
	var arm_r_boxes := arm_boxes.duplicate()
	if str(opts.get("extra_staff", "")) == "elder":
		_push_box(arm_r_boxes, Vector3(0.055, 1.48, 0.055), Vector3(0.0, -0.18, 0.16), Color("#6b4932"))
		_push_box(arm_r_boxes, Vector3(0.14, 0.18, 0.14), Vector3(0.0, 0.36, 0.20), Color("#d49844"))
	_commit_merged(arm_r, "ArmRMerged", arm_r_boxes, vis_main, false)

	# 4) 头部 + 完整顶发/后发 + 眉眼 + 胡须 + 宋明冠帽（整体合批为 1 Draw Call！）
	var head := Node3D.new()
	head.name = "HeadPivot"
	head.position = Vector3(0.0, 1.57, 0.0)
	root.add_child(head)

	var head_boxes: Array = []
	_push_box(head_boxes, Vector3(0.38, 0.38, 0.38), Vector3.ZERO, skin_col)
	_push_box(head_boxes, Vector3(0.405, 0.15, 0.405), Vector3(0.0, 0.14, -0.005), hair_col)
	_push_box(head_boxes, Vector3(0.40, 0.24, 0.12), Vector3(0.0, 0.02, -0.15), hair_col)
	if bool(opts.get("long_hair", false)):
		_push_box(head_boxes, Vector3(0.36, 0.46, 0.10), Vector3(0.0, -0.26, -0.16), hair_col)
	_push_box(head_boxes, Vector3(0.05, 0.055, 0.025), Vector3(0.085, 0.0, 0.192), eye_col)
	_push_box(head_boxes, Vector3(0.05, 0.055, 0.025), Vector3(-0.085, 0.0, 0.192), eye_col)

	if opts.has("beard_col"):
		var bdc: Color = opts["beard_col"] as Color
		_push_box(head_boxes, Vector3(0.24, 0.048, 0.045), Vector3(0.0, -0.085, 0.195), bdc)
		_push_box(head_boxes, Vector3(0.21, 0.28, 0.075), Vector3(0.0, -0.25, 0.175), bdc)
		_push_box(head_boxes, Vector3(0.13, 0.16, 0.06), Vector3(0.0, -0.42, 0.165), bdc)

	var hs := head_style
	if hs == "":
		hs = "straw" if has_hat else "bun"
	_append_headgear_boxes(head_boxes, hs, robe_col, hair_col, sash_col, trim_col, gold_col, jade_col, white_col, dark_cap_col)
	_commit_merged(head, "HeadMerged", head_boxes, vis_main, cast_body_sh)

	return {
		"root": root,
		"head": head,
		"arm_l": arm_l,
		"arm_r": arm_r,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"base_y": pos.y,
	}


static func _append_headgear_boxes(
	boxes: Array, hs: String,
	robe_col: Color, hair_col: Color, sash_col: Color, trim_col: Color,
	gold_col: Color, jade_col: Color, white_col: Color, dark_cap_col: Color
) -> void:
	match hs:
		"futou", "official_cap":
			_push_box(boxes, Vector3(0.42, 0.16, 0.42), Vector3(0.0, 0.24, -0.005), dark_cap_col)
			_push_box(boxes, Vector3(0.32, 0.11, 0.30), Vector3(0.0, 0.35, -0.03), dark_cap_col)
			_push_box(boxes, Vector3(0.43, 0.04, 0.43), Vector3(0.0, 0.19, -0.005), gold_col)
			_push_box(boxes, Vector3(1.06, 0.036, 0.068), Vector3(0.0, 0.22, -0.10), dark_cap_col)
		"chef_hat":
			_push_box(boxes, Vector3(0.43, 0.075, 0.43), Vector3(0.0, 0.20, 0.0), sash_col)
			_push_box(boxes, Vector3(0.42, 0.24, 0.42), Vector3(0.0, 0.34, 0.0), white_col)
			_push_box(boxes, Vector3(0.46, 0.10, 0.46), Vector3(0.0, 0.44, 0.0), white_col)
		"hairpin", "lady_bun":
			_push_box(boxes, Vector3(0.22, 0.16, 0.22), Vector3(0.0, 0.26, -0.03), hair_col)
			_push_box(boxes, Vector3(0.11, 0.11, 0.14), Vector3(0.21, 0.10, -0.03), hair_col)
			_push_box(boxes, Vector3(0.11, 0.11, 0.14), Vector3(-0.21, 0.10, -0.03), hair_col)
			_push_box(boxes, Vector3(0.48, 0.034, 0.034), Vector3(0.0, 0.28, -0.03), gold_col)
			_push_box(boxes, Vector3(0.055, 0.08, 0.055), Vector3(0.23, 0.24, -0.02), sash_col)
			_push_box(boxes, Vector3(0.055, 0.08, 0.055), Vector3(-0.23, 0.24, -0.02), sash_col)
		"scholar", "scholar_crown":
			_push_box(boxes, Vector3(0.16, 0.14, 0.16), Vector3(0.0, 0.26, -0.02), hair_col)
			_push_box(boxes, Vector3(0.20, 0.11, 0.20), Vector3(0.0, 0.27, -0.02), gold_col)
			_push_box(boxes, Vector3(0.36, 0.028, 0.028), Vector3(0.0, 0.29, -0.02), jade_col)
			_push_box(boxes, Vector3(0.05, 0.30, 0.025), Vector3(0.07, 0.05, -0.22), trim_col)
			_push_box(boxes, Vector3(0.05, 0.30, 0.025), Vector3(-0.07, 0.05, -0.22), trim_col)
		"bamboo_bun", "tea_scholar":
			_push_box(boxes, Vector3(0.36, 0.18, 0.36), Vector3(0.0, 0.25, -0.01), robe_col)
			_push_box(boxes, Vector3(0.24, 0.10, 0.24), Vector3(0.0, 0.35, -0.02), jade_col)
			_push_box(boxes, Vector3(0.40, 0.03, 0.03), Vector3(0.0, 0.31, -0.01), gold_col)
		"opera_crown":
			_push_box(boxes, Vector3(0.43, 0.15, 0.41), Vector3(0.0, 0.24, 0.0), gold_col)
			_push_box(boxes, Vector3(0.34, 0.14, 0.26), Vector3(0.0, 0.35, 0.02), jade_col)
			_push_box(boxes, Vector3(0.11, 0.11, 0.06), Vector3(0.0, 0.33, 0.18), sash_col)
			_push_box(boxes, Vector3(0.36, 0.045, 0.04), Vector3(0.0, 0.17, 0.205), white_col)
			_push_box(boxes, Vector3(0.04, 0.42, 0.04), Vector3(0.17, 0.46, -0.06), gold_col, Vector3(-0.28, 0.0, -0.35))
			_push_box(boxes, Vector3(0.04, 0.42, 0.04), Vector3(-0.17, 0.46, -0.06), gold_col, Vector3(-0.28, 0.0, 0.35))
		"oldcap":
			_push_box(boxes, Vector3(0.43, 0.15, 0.43), Vector3(0.0, 0.24, -0.005), dark_cap_col)
			_push_box(boxes, Vector3(0.45, 0.06, 0.45), Vector3(0.0, 0.19, -0.005), trim_col)
			_push_box(boxes, Vector3(0.09, 0.075, 0.04), Vector3(0.0, 0.21, 0.215), jade_col)
		"straw":
			var straw_col := Color("#c49d5e")
			_push_box(boxes, Vector3(0.76, 0.05, 0.76), Vector3(0.0, 0.21, 0.0), straw_col)
			_push_box(boxes, Vector3(0.48, 0.09, 0.48), Vector3(0.0, 0.27, 0.0), straw_col)
			_push_box(boxes, Vector3(0.22, 0.08, 0.22), Vector3(0.0, 0.34, 0.0), straw_col)
		"jin":
			_push_box(boxes, Vector3(0.41, 0.12, 0.41), Vector3(0.0, 0.22, -0.005), robe_col)
			_push_box(boxes, Vector3(0.42, 0.04, 0.42), Vector3(0.0, 0.18, -0.005), sash_col)
		_:
			_push_box(boxes, Vector3(0.18, 0.13, 0.18), Vector3(0.0, 0.25, -0.02), hair_col)
			_push_box(boxes, Vector3(0.20, 0.04, 0.20), Vector3(0.0, 0.21, -0.02), sash_col)


## 生成重点剧情 NPC / 具名功能 NPC（6 部位合批 + 烘焙独立持物）
static func spawn_hero_npc(parent: Node3D, def: Dictionary) -> Dictionary:
	var nid := str(def.get("id", "npc"))
	var robe_col := Color.from_string(str(def.get("coat", "#3a5c7a")), Color("#3a5c7a"))
	var sash_col := Color.from_string(str(def.get("acc", "#e8c878")), Color("#e8c878"))
	var hair_col := Color.from_string(str(def.get("hair", "#221c1a")), Color("#221c1a"))
	var apron_hex := str(def.get("apron", ""))
	var apron_col := Color.from_string(apron_hex, Color(0, 0, 0, 0)) if not apron_hex.is_empty() else Color(0, 0, 0, 0)
	var prop_kind := str(def.get("prop", ""))

	var opts: Dictionary = {
		"hero": true,
		"cast_shadow": true,
		"short_robe": bool(def.get("short_robe", false)),
		"long_hair": bool(def.get("long_hair", false)),
		"water_sleeves": bool(def.get("water_sleeves", false)),
		"extra_staff": "elder" if prop_kind == "staff" else "",
	}
	if not str(def.get("trim", "")).is_empty():
		opts["trim_col"] = Color.from_string(str(def["trim"]), robe_col.lightened(0.2))
	if not str(def.get("skirt", "")).is_empty():
		opts["skirt_col"] = Color.from_string(str(def["skirt"]), robe_col.darkened(0.14))
	if not str(def.get("beizi", "")).is_empty():
		opts["beizi_col"] = Color.from_string(str(def["beizi"]), robe_col)
	if not str(def.get("cloak", "")).is_empty():
		opts["cloak_col"] = Color.from_string(str(def["cloak"]), robe_col.darkened(0.15))
	if not str(def.get("towel", "")).is_empty():
		opts["towel_col"] = Color.from_string(str(def["towel"]), Color("#f2ece0"))
	if not str(def.get("beard", "")).is_empty():
		opts["beard_col"] = Color.from_string(str(def["beard"]), Color("#edf0f4"))
	if not str(def.get("skin", "")).is_empty():
		opts["skin_col"] = Color.from_string(str(def["skin"]), Color("#f4cfb4"))

	var rig := spawn_natural_person(
		parent,
		"HeroNPC_" + nid,
		Vector3.ZERO,
		0.0,
		robe_col,
		hair_col,
		false,
		apron_col,
		str(def.get("hat", "scholar")),
		sash_col,
		float(def.get("scale_h", 1.0)),
		opts
	)

	var arm_r := rig["arm_r"] as Node3D
	var arm_l := rig["arm_l"] as Node3D
	arm_r.rotation.x = -0.36
	match prop_kind:
		"tally":
			_spawn_kit_prop(arm_r, "prop_npc_tally", Vector3(0.0, -0.52, 0.14), 140.0, "NpcTally")
		"ladle":
			_spawn_kit_prop(arm_r, "prop_npc_ladle", Vector3(0.0, -0.50, 0.18), 140.0, "NpcLadle", Vector3(0.45, 0.0, 0.0))
		"ruler":
			_spawn_kit_prop(arm_r, "prop_npc_ruler", Vector3(0.0, -0.50, 0.16), 140.0, "NpcRuler", Vector3(0.30, 0.0, 0.0))
			_spawn_kit_prop(arm_l, "hand_fan", Vector3(0.0, -0.48, 0.12), 130.0, "NpcFanL")
		"lantern":
			_spawn_kit_prop(arm_r, "hand_fish_lantern", Vector3(0.0, -0.54, 0.20), 150.0, "NpcLantern")
		"teacup_scroll":
			_spawn_kit_prop(arm_r, "hand_teacup", Vector3(0.0, -0.50, 0.14), 140.0, "NpcTeacup")
			arm_l.rotation.x = -0.22
			_spawn_kit_prop(arm_l, "prop_npc_scroll", Vector3(0.0, -0.50, 0.14), 140.0, "NpcPoemScroll")
		"pipa":
			arm_r.rotation.x = -0.52
			_spawn_kit_prop(arm_r, "prop_npc_pipa", Vector3(0.14, -0.34, 0.18), 150.0, "NpcPipa", Vector3(0.15, 0.25, -0.28))
		"arrow":
			_spawn_kit_prop(arm_r, "prop_npc_arrow", Vector3(0.0, -0.48, 0.16), 140.0, "NpcArrow", Vector3(0.4, 0.0, 0.0))
		"scroll":
			_spawn_kit_prop(arm_r, "prop_npc_scroll", Vector3(0.0, -0.50, 0.14), 140.0, "NpcScroll")
		"fan":
			_spawn_kit_prop(arm_r, "hand_fan", Vector3(0.0, -0.50, 0.16), 140.0, "NpcFan")
	return rig


## =====================================================================
## 月照水上大戏苑 4 人精细乐舞演出 + 水上打铁花金色火花粒子池
## =====================================================================
static func build_moon_theater_troupe(parent: Node3D) -> Dictionary:
	var wt := LayoutV4.get_water_theater()
	if wt.is_empty():
		return {}
	var sc_a: Array = wt.get("stage_center", [-150.0, 1.75, 428.0])
	var stage_p := Vector3(float(sc_a[0]), float(sc_a[1]) + 0.52, float(sc_a[2]) + 4.5)

	var actors: Array[Dictionary] = []
	var specs := [
		{"name": "MoonActor_Huadan",  "off": Vector3(-2.4, 0.0, 1.8),  "yaw": 0.15,   "col": Color("#B83B35"), "sash": Color("#E8C468"), "head": "opera_crown", "ws": true},
		{"name": "MoonActor_Qingyi",  "off": Vector3(2.4, 0.0, 1.8),   "yaw": -0.15,  "col": Color("#46757E"), "sash": Color("#E6DFC8"), "head": "hairpin", "ws": true},
		{"name": "MoonActor_Wusheng", "off": Vector3(0.0, 0.0, -0.6),  "yaw": 0.0,    "col": Color("#2E4668"), "sash": Color("#DFA43D"), "head": "scholar_crown", "ws": false},
		{"name": "MoonActor_Drummer", "off": Vector3(-8.0, 0.0, -1.6), "yaw": 0.45,   "col": Color("#784E3A"), "sash": Color("#D88C40"), "head": "jin", "ws": false},
	]
	for i in range(specs.size()):
		var sp := specs[i] as Dictionary
		var wp := stage_p + (sp["off"] as Vector3)
		var rig := spawn_natural_person(parent, str(sp["name"]), wp, float(sp["yaw"]),
			sp["col"] as Color, Color(0.11, 0.09, 0.09), false, Color(0, 0, 0, 0), str(sp["head"]), sp["sash"] as Color, 1.02,
			{"water_sleeves": bool(sp["ws"])})
		if i == 0 or i == 1:
			_spawn_kit_prop(rig["arm_r"] as Node3D, "hand_fan", Vector3(0.0, -0.50, 0.16), 140.0, "StageFan")
		elif i == 2:
			var rb_boxes: Array = []
			_push_box(rb_boxes, Vector3(0.07, 0.56, 0.04), Vector3(0.0, -0.62, 0.08), Color("#E6C068"))
			_commit_merged(rig["arm_r"] as Node3D, "SleeveRibbon", rb_boxes, 140.0, false)
		actors.append({"rig": rig, "base": wp, "idx": i, "yaw": float(sp["yaw"])})

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := BoxMesh.new()
	sm.size = Vector3(0.14, 0.34, 0.14)
	mm.mesh = sm
	mm.instance_count = 48
	var spark_mat := get_mat(Color(1.0, 0.72, 0.22), 0.4, 3.2)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "MoonIronFireSparksMM"
	mmi.multimesh = mm
	mmi.material_override = spark_mat
	_tag_immune(mmi, 260.0, false)
	mmi.visible = false
	parent.add_child(mmi)

	var sparks: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	for si in range(48):
		var origin := Vector3(-174.0 if si < 24 else -126.0, 2.85, 434.0)
		sparks.append({
			"idx": si,
			"origin": origin,
			"phase": rng.randf(),
			"vx": rng.randf_range(-3.6, 3.6),
			"vy": rng.randf_range(6.2, 11.8),
			"vz": rng.randf_range(-3.6, 3.6),
		})

	return {"actors": actors, "spark_mmi": mmi, "sparks": sparks, "fire_sec": 0.0}


static func tick_moon_theater(troupe: Dictionary, dt: float, time_acc: float, player_pos: Vector3) -> void:
	if troupe.is_empty():
		return
	var fire_sec := maxf(0.0, float(troupe.get("fire_sec", 0.0)) - dt)
	troupe["fire_sec"] = fire_sec
	var actors: Array = troupe.get("actors", [])
	for a in actors:
		var rig := a["rig"] as Dictionary
		var root := rig["root"] as Node3D
		if root.position.distance_squared_to(player_pos) > 19600.0:
			continue
		var idx := int(a["idx"])
		var base: Vector3 = a["base"]
		var byaw := float(a["yaw"])
		var boost := 1.45 if fire_sec > 0.0 else 1.0
		var ph := float(idx) * 1.4
		if idx < 3:
			var sway := sin(time_acc * 1.65 * boost + ph)
			root.position = base + Vector3(sin(time_acc * 0.9 + ph) * 1.15, absf(sway) * 0.05, cos(time_acc * 0.7 + ph) * 0.55)
			root.rotation.y = byaw + sway * 0.45
			(rig["arm_r"] as Node3D).rotation.x = -1.05 + sin(time_acc * 2.8 * boost + ph) * 0.42
			(rig["arm_l"] as Node3D).rotation.x = -0.82 + cos(time_acc * 2.4 * boost + ph) * 0.35
			(rig["leg_l"] as Node3D).rotation.x = sway * 0.25
			(rig["leg_r"] as Node3D).rotation.x = -sway * 0.25
		else:
			(rig["arm_r"] as Node3D).rotation.x = -0.85 + sin(time_acc * 6.5 * boost) * 0.45
			(rig["arm_l"] as Node3D).rotation.x = -0.85 - sin(time_acc * 6.5 * boost) * 0.45
			(rig["head"] as Node3D).rotation.x = sin(time_acc * 3.2) * 0.14

	var spark_mmi := troupe.get("spark_mmi") as MultiMeshInstance3D
	if is_instance_valid(spark_mmi):
		spark_mmi.visible = (fire_sec > 0.0)
		if spark_mmi.visible:
			var mm := spark_mmi.multimesh
			var sparks: Array = troupe.get("sparks", [])
			for s in sparks:
				var life := fmod(time_acc * 1.15 + float(s["phase"]), 1.0)
				var org: Vector3 = s["origin"]
				var p := Vector3(
					org.x + float(s["vx"]) * life,
					org.y + float(s["vy"]) * life - 5.2 * life * life,
					org.z + float(s["vz"]) * life
				)
				var sc := clampf(1.3 - life, 0.1, 1.2)
				mm.set_instance_transform(int(s["idx"]), Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), p))


## =====================================================================
## 3 位巡街货郎担（可交互限量风物摊）
## =====================================================================
static func build_mobile_peddlers(parent: Node3D) -> Array[Dictionary]:
	var peddlers: Array[Dictionary] = []
	var titles := {
		"peddler_toy": "风筝货郎张阿三",
		"peddler_snack": "麦芽糖郎陈二娃",
		"peddler_lantern": "花灯挑担李四伯",
	}
	for st_v in LayoutV4.get_stalls():
		var st := st_v as Dictionary
		if not bool(st.get("mobile", false)):
			continue
		var pts_raw: Array = st.get("patrol_points", [])
		if pts_raw.size() < 2:
			continue
		var pts: Array[Vector3] = []
		for pr in pts_raw:
			var arr := pr as Array
			pts.append(Vector3(float(arr[0]), float(arr[1]), float(arr[2])))
		var kind := str(st.get("kind", "peddler_toy"))
		var pid := str(st.get("id", "ST_45"))
		var rig := spawn_natural_person(parent, "Peddler_" + pid, pts[0], float(st.get("yaw", 0.0)),
			Color("#685A4A"), Color(0.14, 0.12, 0.11), true, Color("#D8CEB6"), "straw", Color("#984432"), 1.0,
			{"short_robe": true})
		_spawn_kit_prop(rig["root"] as Node3D, "prop_yoke_peddler", Vector3(0.0, 0.05, 0.0), 140.0, "Yoke_" + pid)
		peddlers.append({
			"id": pid,
			"kind": kind,
			"title": str(titles.get(kind, "巡街货郎担")),
			"pts": pts,
			"seg_idx": 0,
			"seg_t": 0.0,
			"dir": 1,
			"pos": pts[0],
			"rig": rig,
		})
	return peddlers


static func tick_mobile_peddlers(peddlers: Array[Dictionary], dt: float, time_acc: float, player_pos: Vector3) -> void:
	for pe in peddlers:
		var pts: Array[Vector3] = pe["pts"]
		if pts.size() < 2:
			continue
		var seg_i := int(pe["seg_idx"])
		var d_dir := int(pe["dir"])
		var nxt_i := seg_i + d_dir
		if nxt_i >= pts.size() or nxt_i < 0:
			d_dir = -d_dir
			pe["dir"] = d_dir
			nxt_i = clampi(seg_i + d_dir, 0, pts.size() - 1)
		var a := pts[seg_i]
		var b := pts[nxt_i]
		var seg_len := maxf(0.5, a.distance_to(b))
		var t := float(pe["seg_t"]) + (1.45 * dt) / seg_len
		if t >= 1.0:
			pe["seg_idx"] = nxt_i
			pe["seg_t"] = 0.0
			t = 0.0
		else:
			pe["seg_t"] = t
		var wp := a.lerp(b, t)
		wp.y = LayoutV4.deck_y_at_xz(Vector2(wp.x, wp.z))
		pe["pos"] = wp

		var rig := pe["rig"] as Dictionary
		var root := rig["root"] as Node3D
		root.position = wp
		var dir_v := b - a
		if dir_v.length_squared() > 0.01:
			root.rotation.y = atan2(dir_v.x, dir_v.z)
		if wp.distance_squared_to(player_pos) > 19600.0:
			continue
		var st := sin(time_acc * 4.4 + float(seg_i))
		(rig["leg_l"] as Node3D).rotation.x = st * 0.34
		(rig["leg_r"] as Node3D).rotation.x = -st * 0.34
		(rig["arm_r"] as Node3D).rotation.x = -0.75 + st * 0.08
		(rig["arm_l"] as Node3D).rotation.x = -0.75 - st * 0.08
