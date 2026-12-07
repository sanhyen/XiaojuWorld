extends CanvasLayer
## 圆形「星海罗盘」右上角常驻小地图（CanvasLayer = 27）。
## - 隐藏原版方形小地图控件而不修改任何 .gdc 字节码
## - 复用共享 2048x2048 晴昼/星夜高清航拍底图（支持云岫仙山与昼夜同步）
## - 默认随镜头视角旋转（前方朝上），点击外圈 N 钮一键切换「上北下南固定」
## - 边缘实时显示活跃主线/送件目标指引箭头；底部胶囊显示当前区域名
## - 点击罗盘本体直接开启新版 M 键「山海星图」；拍照、弹窗或主菜单时自动隐藏

const DISC_SIZE := 210.0
const PAD_RIGHT := 20.0
const PAD_TOP := 14.0
const COL_INDIGO := Color(0.082, 0.122, 0.196, 0.94)
const COL_GOLD := Color("#e7c37c")
const COL_CREAM := Color("#f6efe2")
const COL_MINT := Color("#7fd6c2")

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D tex_day : filter_linear_mipmap;
uniform sampler2D tex_night : filter_linear_mipmap;
uniform float night_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec2 center_uv = vec2(0.5, 0.5);
uniform float uv_radius = 0.095;
uniform float rot_rad = 0.0;
uniform vec4 ocean_day : source_color = vec4(0.18, 0.44, 0.56, 1.0);
uniform vec4 ocean_night : source_color = vec4(0.055, 0.098, 0.175, 1.0);

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p);
	float alpha = 1.0 - smoothstep(0.472, 0.488, r);
	if (alpha <= 0.001) {
		discard;
	}
	float c = cos(rot_rad);
	float s = sin(rot_rad);
	vec2 rp = vec2(p.x * c - p.y * s, p.x * s + p.y * c);
	vec2 suv = center_uv + rp * (uv_radius * 2.0);

	vec4 bg = mix(ocean_day, ocean_night, night_mix);
	vec4 col = bg;
	if (suv.x >= 0.0 && suv.x <= 1.0 && suv.y >= 0.0 && suv.y <= 1.0) {
		vec4 cd = texture(tex_day, suv);
		vec4 cn = texture(tex_night, suv);
		col = mix(cd, cn, night_mix);
	}
	// 轻微中心十字海图经纬线
	float cross_line = (abs(p.x) < 0.003 || abs(p.y) < 0.003) ? 0.07 : 0.0;
	col.rgb += vec3(0.92, 0.80, 0.52) * cross_line;
	// 玻璃表镜微暗角与柔和内高光
	float vig = smoothstep(0.28, 0.48, r);
	col.rgb = mix(col.rgb, col.rgb * vec3(0.72, 0.78, 0.88), vig * 0.42);
	float glass = smoothstep(0.42, 0.10, length(p - vec2(-0.14, -0.16))) * 0.06;
	col.rgb += vec3(0.88, 0.94, 1.0) * glass;
	COLOR = vec4(col.rgb, alpha);
}
"""

var owner_layer: Node
var atlas: RefCounted

var _built := false
var _root: Control
var _holder: Control
var _disc: ColorRect
var _disc_mat: ShaderMaterial
var _overlay: CompassOverlay
var _north_btn: Button
var _region_pill: PanelContainer
var _region_lbl: Label

var _rotate_with_camera := true
var _night_mix := 0.0
var _cur_rot_rad := 0.0
var _cur_world_radius := 165.0
var _stock_minimap_hidden := false
var _region_timer := 0.0
var _tex_synced := false


func _ready() -> void:
	self.layer = 27
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p_owner_layer: Node, shared_atlas: RefCounted) -> void:
	self.owner_layer = p_owner_layer
	atlas = shared_atlas
	self.layer = 27
	if atlas != null:
		_rotate_with_camera = bool(atlas.get("prefs").get("minimap_rotate", true))
	if not _built:
		_build_ui()
	_sync_textures()
	_hide_stock_minimap()


func _build_ui() -> void:
	_built = true
	_root = Control.new()
	_root.name = "CompassMinimapRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_holder = Control.new()
	_holder.name = "CompassHolder"
	_holder.anchor_left = 1.0
	_holder.anchor_right = 1.0
	_holder.anchor_top = 0.0
	_holder.anchor_bottom = 0.0
	_holder.offset_right = -PAD_RIGHT
	_holder.offset_left = -(PAD_RIGHT + DISC_SIZE)
	_holder.offset_top = PAD_TOP
	_holder.offset_bottom = PAD_TOP + DISC_SIZE + 38.0
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_holder)

	# 圆形着色器地图盘
	_disc = ColorRect.new()
	_disc.name = "CompassDisc"
	_disc.position = Vector2.ZERO
	_disc.size = Vector2(DISC_SIZE, DISC_SIZE)
	_disc.mouse_filter = Control.MOUSE_FILTER_STOP
	_disc.tooltip_text = "点击打开「山海星图」大地图 [M]"
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_disc_mat = ShaderMaterial.new()
	_disc_mat.shader = sh
	_disc.material = _disc_mat
	_disc.gui_input.connect(_on_disc_input)
	_holder.add_child(_disc)

	# 矢量罗盘外环 + 标点 + 玩家光锥 + 边缘任务指向
	_overlay = CompassOverlay.new()
	_overlay.name = "CompassOverlay"
	_overlay.host = self
	_overlay.position = Vector2.ZERO
	_overlay.size = Vector2(DISC_SIZE, DISC_SIZE)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.add_child(_overlay)

	# 可点击的 N 指针切换钮
	_north_btn = Button.new()
	_north_btn.name = "NorthToggleBtn"
	_north_btn.text = "N"
	_north_btn.focus_mode = Control.FOCUS_NONE
	_north_btn.size = Vector2(26.0, 26.0)
	_north_btn.add_theme_font_size_override("font_size", 12)
	_north_btn.tooltip_text = "点击切换「随视角旋转 / 上北下南固定」"
	_north_btn.pressed.connect(_toggle_rotate_mode)
	_holder.add_child(_north_btn)
	_style_north_btn()

	const UiTheme := preload("res://scripts/renewal/ui_theme.gd")
	# 底部当前区域胶囊
	_region_pill = PanelContainer.new()
	_region_pill.name = "RegionNamePill"
	_region_pill.position = Vector2(3.0, DISC_SIZE + 6.0)
	_region_pill.size = Vector2(DISC_SIZE - 6.0, 28.0)
	_region_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_region_pill.tooltip_text = "点击打开「山海星图」大地图 [M]"
	_region_pill.add_theme_stylebox_override("panel", UiTheme.make_box(UiTheme.COL_INDIGO_GLASS, Color(0.906, 0.765, 0.486, 0.60), 12, 10, 3))
	_region_pill.gui_input.connect(_on_disc_input)
	_holder.add_child(_region_pill)

	_region_lbl = Label.new()
	_region_lbl.text = "✦ 海风站 · 一克拉星穹汐殿"
	_region_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_region_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_region_lbl.clip_text = true
	_region_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_region_lbl.add_theme_font_size_override("font_size", 12)
	_region_lbl.add_theme_color_override("font_color", COL_CREAM)
	_region_pill.add_child(_region_lbl)


func _style_north_btn() -> void:
	if _north_btn == null:
		return
	var s := StyleBoxFlat.new()
	s.bg_color = Color("#1d324c") if _rotate_with_camera else Color("#b58438")
	s.border_color = COL_GOLD if _rotate_with_camera else COL_CREAM
	s.set_border_width_all(1)
	s.set_corner_radius_all(13)
	s.set_content_margin_all(0)
	_north_btn.add_theme_stylebox_override("normal", s)
	var h := s.duplicate() as StyleBoxFlat
	h.bg_color = Color("#2e4f76") if _rotate_with_camera else Color("#d4a14f")
	_north_btn.add_theme_stylebox_override("hover", h)
	_north_btn.add_theme_color_override("font_color", COL_GOLD if _rotate_with_camera else Color("#1c1712"))


func _sync_textures() -> void:
	if atlas == null or _disc_mat == null:
		return
	var td: Variant = atlas.get("tex_day")
	var tn: Variant = atlas.get("tex_night")
	if td is Texture2D:
		_disc_mat.set_shader_parameter("tex_day", td)
		_tex_synced = true
	if tn is Texture2D:
		_disc_mat.set_shader_parameter("tex_night", tn)
	elif td is Texture2D:
		_disc_mat.set_shader_parameter("tex_night", td)


var _stock_minimap_node: Control = null


func _hide_stock_minimap() -> void:
	if owner_layer == null or owner_layer.get("main") == null:
		return
	if _stock_minimap_node != null and is_instance_valid(_stock_minimap_node):
		_stock_minimap_node.visible = false
		_stock_minimap_node.modulate.a = 0.0
		return
	var root_node: Node = get_tree().root if get_tree() != null else owner_layer.main
	var surf := root_node.find_child("MiniMapSurface", true, false) as Control
	if surf == null:
		return
	var hud: Variant = owner_layer.main.get("hud")
	var target: Control = surf
	var cur: Node = surf.get_parent()
	while cur is Control and cur != hud and cur != owner_layer.main:
		var c := cur as Control
		# 只要不是全屏容器（宽 < 560 且高 < 560），就上溯到右上角小地图外框
		if c.size.x < 560.0 and c.size.y < 560.0:
			target = c
			cur = cur.get_parent()
		else:
			break
	_stock_minimap_node = target
	target.visible = false
	target.modulate.a = 0.0
	target.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surf.visible = false
	surf.modulate.a = 0.0
	surf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stock_minimap_hidden = true
	print("COMPASS_MINIMAP hid stock minimap=%s size=%s" % [str(target.get_path()), str(target.size)])


func _should_be_visible() -> bool:
	if owner_layer == null or owner_layer.get("main") == null:
		return false
	var main_node: Node = owner_layer.main
	if not bool(main_node.get("active_game")):
		return false
	var menu: Variant = main_node.get("menu")
	if menu is Control and (menu as Control).is_visible_in_tree():
		return false
	var hud: Variant = main_node.get("hud")
	if hud is CanvasItem and not (hud as CanvasItem).is_visible_in_tree():
		return false
	var modal: Variant = main_node.get("modal")
	if modal is Control and (modal as Control).is_visible_in_tree():
		return false
	var ov: Variant = owner_layer.get("overhead")
	if ov != null and bool(ov.get("enabled")):
		return false
	var pc: Variant = owner_layer.get("photo_camera")
	if pc != null and pc.has_method("is_viewfinder_active") and bool(pc.call("is_viewfinder_active")):
		return false
	var sui: Variant = owner_layer.get("story_ui")
	if sui != null and sui.has_method("is_blocking_input") and bool(sui.call("is_blocking_input")):
		return false
	var wmap: Variant = owner_layer.get("world_map_ui")
	if wmap != null and wmap.has_method("is_open") and bool(wmap.call("is_open")):
		return false
	var gguide: Variant = owner_layer.get("gameplay_guide_ui")
	if gguide != null and gguide.has_method("is_open") and bool(gguide.call("is_open")):
		return false
	var hp: Variant = owner_layer.get("haien_park")
	if is_instance_valid(hp) and hp.get("palace") != null and hp.get("palace").has_method("is_modal_open") and bool(hp.get("palace").call("is_modal_open")):
		return false
	return true


func _process(delta: float) -> void:
	if not _built:
		return
	if not _tex_synced and atlas != null:
		if atlas.has_method("ensure_basemaps_loaded"):
			atlas.call("ensure_basemaps_loaded", false)
		_sync_textures()
	_hide_stock_minimap()
	var vis := _should_be_visible()
	if _holder.visible != vis:
		_holder.visible = vis
	if not vis or atlas == null or owner_layer == null:
		return

	var ppos := Vector3(289.0, 3.7, 248.0)
	if owner_layer.get("player") is Node3D:
		ppos = (owner_layer.player as Node3D).global_position

	# 相机朝向（在 XZ 平面中前方向量，-Z 为北）
	var cam_yaw := _get_camera_yaw()
	_cur_rot_rad = -cam_yaw if _rotate_with_camera else 0.0
	_cur_world_radius = 240.0 if ppos.y >= 70.0 else 165.0

	var target_night := 1.0 if bool(atlas.call("should_use_night_theme")) else 0.0
	_night_mix = lerpf(_night_mix, target_night, clampf(delta * 4.0, 0.0, 1.0))

	var span := maxf(1.0, float(atlas.get("basemap_meta").get("span", 1760.0)))
	var cuv: Vector2 = atlas.call("world_to_basemap_uv", Vector2(ppos.x, ppos.z))
	_disc_mat.set_shader_parameter("center_uv", cuv)
	_disc_mat.set_shader_parameter("uv_radius", _cur_world_radius / span)
	_disc_mat.set_shader_parameter("rot_rad", _cur_rot_rad)
	_disc_mat.set_shader_parameter("night_mix", _night_mix)

	# 定位 N 指针钮在罗盘外环上
	var center := Vector2(DISC_SIZE * 0.5, DISC_SIZE * 0.5)
	var north_dir := Vector2(0.0, -1.0).rotated(-_cur_rot_rad)
	var n_pos := center + north_dir * (DISC_SIZE * 0.5 - 3.0) - _north_btn.size * 0.5
	_north_btn.position = n_pos

	_region_timer -= delta
	if _region_timer <= 0.0:
		_region_timer = 0.28
		var rname := str(atlas.call("get_current_region_label", ppos))
		_region_lbl.text = "✦ " + rname

	_overlay.queue_redraw()


func _get_camera_yaw() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var fwd := -cam.global_transform.basis.z
		if Vector2(fwd.x, fwd.z).length_squared() > 0.0001:
			# 北 (-Z) -> 0 rad, 东 (+X) -> +PI/2
			return atan2(fwd.x, -fwd.z)
	if owner_layer != null and owner_layer.get("player") is Node3D:
		var pfwd := -(owner_layer.player as Node3D).global_transform.basis.z
		return atan2(pfwd.x, -pfwd.z)
	return 0.0


func _toggle_rotate_mode() -> void:
	_rotate_with_camera = not _rotate_with_camera
	if atlas != null:
		atlas.call("set_minimap_rotate", _rotate_with_camera)
	_style_north_btn()
	var sui: Variant = owner_layer.get("story_ui") if owner_layer != null else null
	if sui != null and sui.has_method("show_toast"):
		sui.call("show_toast", "小地图已切换为：随视角旋转（前方朝上）" if _rotate_with_camera else "小地图已切换为：上北下南固定")


func _on_disc_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			if owner_layer != null:
				var wmap: Variant = owner_layer.get("world_map_ui")
				if wmap != null and wmap.has_method("open_map"):
					wmap.call("open_map", "")


func project_world_to_disc(world_xz: Vector2, player_xz: Vector2) -> Vector2:
	var d := world_xz - player_xz
	var rel := Vector2(d.x, d.y) / maxf(1.0, _cur_world_radius)
	var rotated := rel.rotated(-_cur_rot_rad)
	return Vector2(DISC_SIZE * 0.5, DISC_SIZE * 0.5) + rotated * (DISC_SIZE * 0.472)


class CompassOverlay extends Control:
	var host: CanvasLayer = null

	func _draw() -> void:
		if host == null or host.owner_layer == null or host.atlas == null:
			return
		var sz := size.x
		var c := Vector2(sz * 0.5, sz * 0.5)
		var r_inner := sz * 0.472
		var ppos := Vector3(289.0, 3.7, 248.0)
		if host.owner_layer.get("player") is Node3D:
			ppos = (host.owner_layer.player as Node3D).global_position
		var pxz := Vector2(ppos.x, ppos.z)

		# 1. 高空模式时绘出附近天空岛柔和轮廓
		if ppos.y >= 62.0:
			var sky_rows: Array = []
			if host.owner_layer.get("sky_expansion") != null:
				sky_rows = host.owner_layer.sky_expansion.islands
			else:
				var sky_scr: Script = load("res://scripts/renewal/sky_expansion.gd") as Script
				if sky_scr != null:
					sky_rows = sky_scr.get("ISLANDS") as Array
			for row in sky_rows:
				var sp: Vector2 = host.project_world_to_disc(Vector2(row.p.x, row.p.z), pxz)
				if sp.distance_to(c) < r_inner + 14.0:
					var rad := clampf(row.r.x / host._cur_world_radius * r_inner, 3.0, 26.0)
					draw_circle(sp, rad, Color(0.58, 0.85, 0.86, 0.28))
					draw_arc(sp, rad, 0.0, TAU, 20, Color(0.92, 0.84, 0.62, 0.55), 1.0, true)

		# 1.2 海面三岛跨海连桥与主干大道（雷达视野内清晰可见）
		_draw_sea_bridges(pxz, c, r_inner)

		# 1.5 实修路网鎏金指引折线（与 RoadGuidance 实时同步）
		var guide_target: Vector2 = _draw_guidance_route(pxz, c, r_inner)

		# 2. 附近 NPC 标点 & 活跃主线边缘指向箭头
		var story: Variant = host.owner_layer.get("npc_story")
		var active_target := guide_target
		var active_col := Color("#ffe58a")
		if story != null and is_instance_valid(story) and story.has_method("get_map_markers"):
			var markers: Variant = story.call("get_map_markers")
			if markers is Array:
				var best_d := INF
				for item in (markers as Array):
					if not (item is Dictionary):
						continue
					var d := item as Dictionary
					var mpos: Vector3 = d.get("pos", Vector3.ZERO) as Vector3
					var mp: Vector2 = host.project_world_to_disc(Vector2(mpos.x, mpos.z), pxz)
					var col: Color = d.get("color", Color("#f2d68a")) as Color
					var is_act := bool(d.get("is_active_quest", false))
					var dist_c := mp.distance_to(c)
					if dist_c <= r_inner - 7.0:
						if is_act:
							draw_arc(mp, 6.2, 0.0, TAU, 16, Color(1.0, 0.88, 0.45, 0.85), 1.6, true)
						draw_circle(mp, 3.6, col)
						draw_arc(mp, 4.0, 0.0, TAU, 12, Color("#fff6de"), 1.0, true)
					if is_act:
						var wd := Vector2(mpos.x, mpos.z).distance_to(pxz)
						if wd < best_d:
							best_d = wd
							active_target = mp
							active_col = Color("#7bf7d6") if str(d.get("status", "")) == "?" else Color("#ffe58a")

		# 3. 玩家中心朝向光锥与箭头
		var cam_yaw: float = host._get_camera_yaw()
		var arrow_rot: float = 0.0 if host._rotate_with_camera else cam_yaw
		var cone_pts := PackedVector2Array([c])
		for i in range(9):
			var a := -PI * 0.5 + arrow_rot + lerpf(-0.48, 0.48, float(i) / 8.0)
			cone_pts.append(c + Vector2(cos(a), sin(a)) * 30.0)
		draw_colored_polygon(cone_pts, Color(0.95, 0.86, 0.58, 0.22))
		var fwd := Vector2(0.0, -1.0).rotated(arrow_rot)
		var side := Vector2(1.0, 0.0).rotated(arrow_rot)
		var tri := PackedVector2Array([
			c + fwd * 8.5,
			c - fwd * 5.2 + side * 5.6,
			c - fwd * 2.4,
			c - fwd * 5.2 - side * 5.6,
		])
		draw_colored_polygon(tri, Color("#fff7dc"))
		tri.append(tri[0])
		draw_polyline(tri, Color("#24314a"), 1.3, true)

		# 4. 精致双环星海罗盘表圈与 24 刻度
		draw_arc(c, r_inner + 3.0, 0.0, TAU, 72, Color(0.075, 0.112, 0.184, 0.94), 6.5, true)
		draw_arc(c, r_inner + 0.5, 0.0, TAU, 72, Color(0.906, 0.765, 0.486, 0.85), 1.6, true)
		draw_arc(c, r_inner + 6.0, 0.0, TAU, 72, Color(0.906, 0.765, 0.486, 0.45), 1.0, true)
		for i in range(24):
			var ang: float = TAU * float(i) / 24.0 - float(host._cur_rot_rad)
			var is_card := (i % 6 == 0)
			var r0 := r_inner + (0.8 if is_card else 2.2)
			var r1 := r_inner + 5.6
			var dir := Vector2(cos(ang), sin(ang))
			draw_line(c + dir * r0, c + dir * r1, Color(0.92, 0.80, 0.52, 0.82 if is_card else 0.38), 1.4 if is_card else 0.9, true)

		# 5. 若活跃主线目标在圈外，绘制边缘呼吸金色指向箭头
		if active_target != Vector2.INF and active_target.distance_to(c) > r_inner - 4.0:
			var tdir := (active_target - c).normalized()
			var tside := Vector2(-tdir.y, tdir.x)
			var pulse := 1.0 + 0.15 * sin(float(Time.get_ticks_msec()) * 0.006)
			var tip := c + tdir * (r_inner + 2.5)
			var base := c + tdir * (r_inner - 8.0 * pulse)
			var ptr := PackedVector2Array([tip, base + tside * 5.2, base - tside * 5.2])
			draw_colored_polygon(ptr, active_col)
			ptr.append(ptr[0])
			draw_polyline(ptr, Color(0.10, 0.14, 0.22, 0.90), 1.2, true)


	func _draw_sea_bridges(pxz: Vector2, center_px: Vector2, r_inner: float) -> void:
		if host == null or host.owner_layer == null or host.owner_layer.get("world") == null:
			return
		var spec_v: Variant = host.owner_layer.world.get("spec")
		var seg_chains: Array = [
			[Vector2(-660.0, 300.0), Vector2(-440.0, 300.0)],
			[Vector2(294.0, 252.0), Vector2(316.0, 257.0), Vector2(392.0, 258.5), Vector2(416.0, 260.0)],
			[Vector2(390.0, 357.4), Vector2(408.0, 332.0), Vector2(412.0, 372.0), Vector2(418.0, 412.0), Vector2(436.0, 396.0)],
			[Vector2(525.0, 624.0), Vector2(525.0, 668.0)],
		]
		if spec_v is Dictionary and (spec_v as Dictionary).has("bay_layout"):
			var sw: Dictionary = ((spec_v as Dictionary)["bay_layout"] as Dictionary).get("sea_walk", {})
			for rt in sw.get("routes", []):
				if rt is Dictionary:
					var ch: Array[Vector2] = []
					for p_r in (rt as Dictionary).get("points", []):
						if p_r is Array and (p_r as Array).size() >= 3:
							ch.append(Vector2(float(p_r[0]), float(p_r[2])))
					if ch.size() >= 2:
						seg_chains.append(ch)
		for ch in seg_chains:
			for i in range((ch as Array).size() - 1):
				var p0: Vector2 = host.project_world_to_disc((ch as Array)[i], pxz)
				var p1: Vector2 = host.project_world_to_disc((ch as Array)[i + 1], pxz)
				if p0.distance_to(center_px) > r_inner and p1.distance_to(center_px) > r_inner:
					continue
				if p0.distance_to(center_px) > r_inner - 2.0:
					p0 = center_px + (p0 - center_px).normalized() * (r_inner - 2.0)
				if p1.distance_to(center_px) > r_inner - 2.0:
					p1 = center_px + (p1 - center_px).normalized() * (r_inner - 2.0)
				draw_line(p0, p1, Color(0.95, 0.84, 0.56, 0.72), 2.0, true)


	func _draw_guidance_route(pxz: Vector2, center_px: Vector2, r_inner: float) -> Vector2:
		if host == null or host.owner_layer == null:
			return Vector2.INF
		var rg_v: Variant = host.owner_layer.get("road_guidance")
		var has_custom: bool = rg_v != null and is_instance_valid(rg_v) and rg_v.has_method("has_custom_destination") and bool(rg_v.call("has_custom_destination"))
		var story_v: Variant = host.owner_layer.get("npc_story")
		if not has_custom and story_v != null and is_instance_valid(story_v) and story_v.has_method("is_guidance_enabled"):
			if not bool(story_v.call("is_guidance_enabled")):
				return Vector2.INF
		if rg_v == null or not is_instance_valid(rg_v) or not rg_v.has_method("get_active_route_points"):
			return Vector2.INF
		var pts_v: Variant = rg_v.call("get_active_route_points")
		if not (pts_v is Array):
			return Vector2.INF
		var pts: Array = pts_v as Array
		if pts.size() < 2:
			return Vector2.INF
		var prev_pt := Vector2.ZERO
		var has_prev := false
		for idx in range(pts.size()):
			var wp_v: Variant = pts[idx]
			if not (wp_v is Vector3):
				continue
			var wp: Vector3 = wp_v as Vector3
			var sp: Vector2 = host.project_world_to_disc(Vector2(wp.x, wp.z), pxz)
			if has_prev:
				var seg_len: float = prev_pt.distance_to(sp)
				if seg_len >= 1.0 and (prev_pt.distance_to(center_px) <= r_inner + 40.0 or sp.distance_to(center_px) <= r_inner + 40.0):
					if idx % 2 == 0 or seg_len >= 8.0:
						var p0: Vector2 = prev_pt
						var p1: Vector2 = sp
						if p0.distance_to(center_px) > r_inner - 2.0:
							p0 = center_px + (p0 - center_px).normalized() * (r_inner - 2.0)
						if p1.distance_to(center_px) > r_inner - 2.0:
							p1 = center_px + (p1 - center_px).normalized() * (r_inner - 2.0)
						draw_line(p0, p1, Color("#f5d478"), 2.2, true)
			prev_pt = sp
			has_prev = true
		var last_wp: Vector3 = pts[pts.size() - 1] as Vector3
		return host.project_world_to_disc(Vector2(last_wp.x, last_wp.z), pxz)
