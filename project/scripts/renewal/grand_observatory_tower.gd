extends Node3D
## 宏大地标：星穹天海瞭望塔（约 200 米，任务 E）：
## - 选址：主岛中轴北山肩台 (10.0, ground_y, -230.0)，筑造接地八角大台基与迎宾石阶引道；
## - 结构：1F 星海大厅(+0m) + 4 层风格迥异的中转观景夹层(+40m/+80m/+120m/+160m) + 直径 38m 的 360° 全景灯塔顶层(+180m) + 旋转灯塔光束顶冠(+202m)；
## - 双通行：22° 宽阔盘旋观景阶梯贯穿 0→180m 全部楼层；中央全景玻璃观光升降梯支持 1F 按 E 一键直达 180m 顶层及一键返回 1F（并支持 0~5 选层）。

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")

const TOWER_XZ := Vector2(10.0, -230.0)
const FLOOR_HEIGHTS := [0.0, 40.0, 80.0, 120.0, 160.0, 180.0]
const FLOOR_NAMES := [
	"1F 星海大厅 (+0m)",
	"2F 翠林悬廊 (+40m)",
	"3F 碧海观澜 (+80m)",
	"4F 浮云星桥 (+120m)",
	"5F 鎏金天仪 (+160m)",
	"6F 360° 全景灯塔顶层 (+180m)",
]
const FLOOR_RADII := [20.5, 15.2, 13.4, 12.6, 14.8, 19.0]
const SHAFT_R := 3.55
const STAIR_INNER_R := 5.0
const STAIR_OUTER_R := 7.6
const STAIR_MID_R := 6.3
const TURNS_PER_40M := 2.5
const CAB_R := 2.85
const TOP_CROWN_H := 202.0
const ELEV_FAST_SPEED := 40.0
const TELEPORT_DURATION := 1.0
const TELEPORT_SWAP_TIME := 0.48
const TELEPORT_FADE_DURATION := 0.52
const EXT_PORTAL_RADIUS := 22.8
const EXT_PORTAL_ANGLES := [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]
const TOP_NORTH_PORTAL_OFFSET := Vector3(0.0, 180.0, -9.5)

var layer: Node
var player: CharacterBody3D
var base_pos: Vector3 = Vector3(10.0, 30.0, -230.0)
var total_height_m: float = TOP_CROWN_H
var top_deck_y: float = 210.0
var dock_bottom_clearance: float = 148.0

var _mats: Dictionary = {}
var _body: StaticBody3D
var _portal_pillar_body: StaticBody3D
var _beacon_pivot: Node3D
var _cab: AnimatableBody3D
var _cab_door_col: CollisionShape3D
var _cab_door_mesh: MeshInstance3D

var elevator_floor_idx: int = 0
var elevator_state: String = "idle" # idle, moving, boarding
var elevator_y: float = 0.0
var _elev_from_y: float = 0.0
var _elev_to_y: float = 0.0
var _elev_target_idx: int = 0
var _elev_elapsed: float = 0.0
var _elev_duration: float = 4.5
var _elev_riding: bool = false
var _last_cab_y: float = 0.0

var _teleport_active: bool = false
var _teleport_elapsed: float = 0.0
var _teleport_prewarmed: bool = false
var _teleport_swapped: bool = false
var _teleport_target_idx: int = 0
var _teleport_dest: Vector3 = Vector3.ZERO
var _flash_fade_left: float = 0.0

var _portals: Array[Dictionary] = []

var _hud_layer: CanvasLayer
var _flash_rect: ColorRect
var _hud_panel: PanelContainer
var _hud_label: Label
var _btn_fast_ride: Button
var _btn_teleport: Button
var _floor_row: HBoxContainer
var _floor_btns: Array[Button] = []
var _toast_text: String = ""
var _toast_timer: float = 0.0
var _cleared_trees: int = 0
var _disabled_stub_cols: int = 0
var _proc_pre: Node
var _proc_post: Node
var _saved_main_transitioning: bool = false
var _ceiling_guard_active: bool = false
var _assist_jump_held: bool = false


class _TowerMainCeilingPre extends Node:
	var owner_tower: Node3D
	func _process(_delta: float) -> void:
		if owner_tower != null and is_instance_valid(owner_tower):
			owner_tower._on_pre_main_process()


class _TowerMainCeilingPost extends Node:
	var owner_tower: Node3D
	func _process(_delta: float) -> void:
		if owner_tower != null and is_instance_valid(owner_tower):
			owner_tower._on_post_main_process()


func _should_guard_ceiling() -> bool:
	if _teleport_active:
		return true
	if elevator_state == "moving" and _elev_riding:
		return true
	if player == null or not is_instance_valid(player):
		return false
	var p := player.global_position
	if p.y < 175.0:
		return false
	return Vector2(p.x - base_pos.x, p.z - base_pos.z).length() <= 30.0


func _on_pre_main_process() -> void:
	if layer == null or layer.main == null or not _should_guard_ceiling():
		_ceiling_guard_active = false
		return
	_saved_main_transitioning = bool(layer.main.get("transitioning"))
	layer.main.set("transitioning", true)
	_ceiling_guard_active = true


func _on_post_main_process() -> void:
	if _ceiling_guard_active and layer != null and layer.main != null:
		layer.main.set("transitioning", _saved_main_transitioning)
	_ceiling_guard_active = false


func setup(owner_layer: Node) -> void:
	layer = owner_layer
	player = owner_layer.player as CharacterBody3D
	_init_mats()
	_compute_base_pos()
	if layer != null and layer.main != null:
		var main_node := layer.main as Node
		main_node.process_priority = mini(main_node.process_priority, -20)
		var mp: int = main_node.process_priority
		_proc_pre = _TowerMainCeilingPre.new()
		_proc_pre.name = "TowerCeilingGuardPre"
		_proc_pre.process_priority = mp - 1
		_proc_pre.set("owner_tower", self)
		add_child(_proc_pre)
		_proc_post = _TowerMainCeilingPost.new()
		_proc_post.name = "TowerCeilingGuardPost"
		_proc_post.process_priority = mp + 1
		_proc_post.set("owner_tower", self)
		add_child(_proc_post)
	else:
		_proc_pre = _TowerMainCeilingPre.new()
		_proc_pre.name = "TowerCeilingGuardPre"
		_proc_pre.process_priority = -21
		_proc_pre.set("owner_tower", self)
		add_child(_proc_pre)
		_proc_post = _TowerMainCeilingPost.new()
		_proc_post.name = "TowerCeilingGuardPost"
		_proc_post.process_priority = -19
		_proc_post.set("owner_tower", self)
		add_child(_proc_post)
	_body = StaticBody3D.new()
	_body.name = "GrandTowerColliders"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	_portal_pillar_body = StaticBody3D.new()
	_portal_pillar_body.name = "GrandTowerPortalPillarColliders"
	_portal_pillar_body.collision_layer = 2
	_portal_pillar_body.collision_mask = 0
	add_child(_portal_pillar_body)
	_build_tower()
	_build_elevator()
	_build_portals()
	_build_hud()
	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		# Tower clear zone around (10, -230) -> Cell coords cx[-1..0], cz[-3..-2]
		disp.call("register_handler", 0, "grand_observatory_tower", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(-1, -3, 2, 2), false, false, true)
	else:
		_clear_overlapping_foliage()
		if get_tree() != null and not get_tree().node_added.is_connected(_on_node_added):
			get_tree().node_added.connect(_on_node_added)
	print("GRAND_OBSERVATORY_TOWER base=%s top_deck_y=%.2f crown_h=%.1fm cleared=%d stubs=%d" % [
		str(base_pos), top_deck_y, total_height_m, _cleared_trees, _disabled_stub_cols
	])


func _height_at(x: float, z: float) -> float:
	if layer != null and layer.world != null and layer.world.has_method("height_at"):
		return float(layer.world.call("height_at", x, z))
	return 20.0


func _compute_base_pos() -> void:
	var cy := _height_at(TOWER_XZ.x, TOWER_XZ.y)
	var max_rim := cy
	for i in range(12):
		var a := TAU * float(i) / 12.0
		var ry := _height_at(TOWER_XZ.x + cos(a) * 20.0, TOWER_XZ.y + sin(a) * 20.0)
		max_rim = maxf(max_rim, ry)
	var deck_y := maxf(cy + 0.8, max_rim - 0.6)
	base_pos = Vector3(TOWER_XZ.x, deck_y, TOWER_XZ.y)
	top_deck_y = deck_y + float(FLOOR_HEIGHTS[FLOOR_HEIGHTS.size() - 1])
	elevator_y = deck_y
	_last_cab_y = deck_y


func _init_mats() -> void:
	var pairs := [
		["stone", Color("#d8d4ca"), 0.86, 0.0],
		["granite", Color("#8c929c"), 0.80, 0.0],
		["plaster", Color("#f4efe6"), 0.84, 0.0],
		["wood", Color("#8c5e3c"), 0.78, 0.0],
		["jade", Color("#2f7e75"), 0.62, 0.0],
		["crimson", Color("#a63632"), 0.80, 0.0],
		["gold", Color("#e8c366"), 0.34, 0.35],
	]
	for p in pairs:
		var m := StandardMaterial3D.new()
		m.albedo_color = p[1]
		m.roughness = float(p[2])
		m.metallic = float(p[3])
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[p[0]] = m

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.68, 0.90, 0.98, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic = 0.15
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["glass"] = glass

	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("#fff5cc")
	glow.emission_enabled = true
	glow.emission = Color("#ffd573")
	glow.emission_energy_multiplier = 1.65
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["glow"] = glow

	var beacon := StandardMaterial3D.new()
	beacon.albedo_color = Color(1.0, 0.92, 0.62, 0.20)
	beacon.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beacon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon.emission_enabled = true
	beacon.emission = Color(1.0, 0.88, 0.48)
	beacon.emission_energy_multiplier = 2.0
	beacon.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["beam"] = beacon

	var portal_cyan := StandardMaterial3D.new()
	portal_cyan.albedo_color = Color("#8ff7ea")
	portal_cyan.emission_enabled = true
	portal_cyan.emission = Color("#4be3d2")
	portal_cyan.emission_energy_multiplier = 1.85
	portal_cyan.roughness = 0.20
	portal_cyan.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["portal_cyan"] = portal_cyan

	var veil_shader := Shader.new()
	veil_shader.code = """shader_type spatial;
render_mode cull_disabled, blend_mix, unshaded, depth_draw_never;
void fragment() {
	vec2 uv = UV;
	float edge_x = sin(clamp(uv.x, 0.0, 1.0) * 3.14159265);
	float edge_y = sin(clamp(uv.y, 0.0, 1.0) * 3.14159265);
	float wave = 0.5 + 0.5 * sin(uv.y * 18.0 - TIME * 3.2 + sin(uv.x * 9.0 + TIME * 1.4));
	float streak = pow(max(0.0, sin(uv.x * 22.0 + TIME * 1.1) * 0.5 + 0.5), 3.0);
	vec3 col_indigo = vec3(0.22, 0.56, 0.92);
	vec3 col_mint = vec3(0.50, 0.96, 0.88);
	vec3 col_gold = vec3(0.96, 0.82, 0.44);
	vec3 col = mix(col_indigo, col_mint, wave * 0.75 + 0.15);
	col = mix(col, col_gold, streak * 0.55);
	float alpha = edge_x * edge_y * (0.28 + 0.26 * wave + 0.22 * streak);
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.85);
}
"""
	var portal_veil := ShaderMaterial.new()
	portal_veil.shader = veil_shader
	_mats["portal_veil"] = portal_veil


func _add_col_box(xf: Transform3D, size: Vector3, target_body: StaticBody3D = null) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = xf
	(target_body if target_body != null else _body).add_child(cs)


func _add_col_cylinder(pos: Vector3, radius: float, height: float, target_body: StaticBody3D = null) -> void:
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = pos
	(target_body if target_body != null else _body).add_child(cs)


func _add_col_prism(center_xz: Vector3, y_bot: float, y_top: float, radius: float, segs: int) -> void:
	var pts := PackedVector3Array()
	for i in range(segs):
		var a := TAU * float(i) / float(segs)
		# Match MeshLib.cylinder() orientation: d = (-sin(a), 0, cos(a)) * radius
		var dx := -sin(a) * radius
		var dz := cos(a) * radius
		pts.append(Vector3(center_xz.x + dx, y_bot, center_xz.z + dz))
		pts.append(Vector3(center_xz.x + dx, y_top, center_xz.z + dz))
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = sh
	_body.add_child(cs)


func _box(mb: MeshLib, mat: String, xf: Transform3D, size: Vector3, solid: bool = true) -> void:
	mb.begin(mat)
	mb.box(xf, size, 0.35)
	if solid:
		_add_col_box(xf, size)


func _ring_deck(mb: MeshLib, mat: String, y: float, r_in: float, r_out: float, thick: float, segs: int, solid: bool, skip_start: float = -999.0, skip_end: float = -999.0) -> void:
	var step := TAU / float(segs)
	var keep: Array[bool] = []
	keep.resize(segs)
	for i in range(segs):
		var amid := (float(i) + 0.5) * step
		keep[i] = not (skip_start > -100.0 and _angle_in_arc(amid, skip_start, skip_end))
	var y_top := y
	var y_bot := y - thick
	mb.begin(mat)
	for i in range(segs):
		if not keep[i]:
			continue
		var a0 := float(i) * step
		var a1 := float(i + 1) * step
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var prev_kept := keep[(i - 1 + segs) % segs]
		var next_kept := keep[(i + 1) % segs]
		var o0t := base_pos + d0 * r_out + Vector3(0.0, y_top, 0.0)
		var o1t := base_pos + d1 * r_out + Vector3(0.0, y_top, 0.0)
		var o0b := base_pos + d0 * r_out + Vector3(0.0, y_bot, 0.0)
		var o1b := base_pos + d1 * r_out + Vector3(0.0, y_bot, 0.0)
		if r_in <= 0.001:
			var ct := base_pos + Vector3(0.0, y_top, 0.0)
			var cb := base_pos + Vector3(0.0, y_bot, 0.0)
			mb.add_tri(ct, o0t, o1t, 0.35)
			mb.add_tri(cb, o1b, o0b, 0.35)
			mb.add_quad(o0b, o1b, o1t, o0t, 0.35)
			if not prev_kept:
				mb.add_quad(cb, o0b, o0t, ct, 0.35)
			if not next_kept:
				mb.add_quad(cb, ct, o1t, o1b, 0.35)
			if solid:
				var sh := ConvexPolygonShape3D.new()
				sh.points = PackedVector3Array([ct, o0t, o1t, cb, o0b, o1b])
				var cs := CollisionShape3D.new()
				cs.shape = sh
				_body.add_child(cs)
		else:
			var i0t := base_pos + d0 * r_in + Vector3(0.0, y_top, 0.0)
			var i1t := base_pos + d1 * r_in + Vector3(0.0, y_top, 0.0)
			var i0b := base_pos + d0 * r_in + Vector3(0.0, y_bot, 0.0)
			var i1b := base_pos + d1 * r_in + Vector3(0.0, y_bot, 0.0)
			mb.add_quad(i0t, o0t, o1t, i1t, 0.35)
			mb.add_quad(i0b, i1b, o1b, o0b, 0.35)
			mb.add_quad(o0b, o1b, o1t, o0t, 0.35)
			mb.add_quad(i0b, i0t, i1t, i1b, 0.35)
			if not prev_kept:
				mb.add_quad(i0b, o0b, o0t, i0t, 0.35)
			if not next_kept:
				mb.add_quad(i1b, i1t, o1t, o1b, 0.35)
			if solid:
				var sh := ConvexPolygonShape3D.new()
				sh.points = PackedVector3Array([i0t, o0t, o1t, i1t, i0b, o0b, o1b, i1b])
				var cs := CollisionShape3D.new()
				cs.shape = sh
				_body.add_child(cs)


func _angle_in_arc(a: float, s: float, e: float) -> bool:
	var d_tot := fposmod(e - s, TAU)
	var d_a := fposmod(a - s, TAU)
	return d_a <= d_tot


func _ring_railing(mb: MeshLib, rail_mat: String, glass_mat: String, y: float, r: float, segs: int, skip_angles: Array = [], skip_half: float = 0.22) -> void:
	var step := TAU / float(segs)
	for i in range(segs):
		var a0 := float(i) * step
		var a1 := float(i + 1) * step
		var amid := (a0 + a1) * 0.5
		var skip := false
		for sa in skip_angles:
			if absf(fposmod(amid - float(sa) + PI, TAU) - PI) < skip_half:
				skip = true
				break
		if skip:
			continue
		var chord := 2.0 * r * sin(step * 0.5) + 0.08
		var b := Basis(Vector3.UP, -amid)
		var p := base_pos + Vector3(cos(amid) * r, y, sin(amid) * r)
		_box(mb, glass_mat, Transform3D(b, p + Vector3(0.0, 0.63, 0.0)), Vector3(0.10, 1.02, chord), false)
		_box(mb, rail_mat, Transform3D(b, p + Vector3(0.0, 1.14, 0.0)), Vector3(0.18, 0.12, chord + 0.04), false)
		# Taller invisible-safe collider height (1.35m) prevents jumping/clipping off 180m deck
		_add_col_box(Transform3D(b, p + Vector3(0.0, 0.68, 0.0)), Vector3(0.24, 1.36, chord))
		if i % 2 == 0:
			var skip_post := false
			for sa in skip_angles:
				if absf(fposmod(a0 - float(sa) + PI, TAU) - PI) < skip_half * 1.1:
					skip_post = true
					break
			if not skip_post:
				var post_p := base_pos + Vector3(cos(a0) * r, y + 0.53, sin(a0) * r)
				_box(mb, rail_mat, Transform3D(Basis(Vector3.UP, -a0), post_p), Vector3(0.18, 1.26, 0.18), false)


func _sample_forest_cross_y() -> float:
	var target_xz := Vector2(base_pos.x, base_pos.z - 19.7)
	var best_y := -9999.0
	var best_d := 6.0
	if layer != null and layer.world != null and layer.world.has_meta("rebuilt_road_corridors"):
		var corridors: Variant = layer.world.get_meta("rebuilt_road_corridors")
		if corridors is Array:
			for c in corridors:
				if not (c is Dictionary):
					continue
				var pts: Variant = c.get("points", [])
				if not (pts is Array) or (pts as Array).size() < 2:
					continue
				var arr := pts as Array
				for i in range(arr.size() - 1):
					var a := arr[i] as Vector3
					var b := arr[i + 1] as Vector3
					var ab := Vector2(b.x - a.x, b.z - a.z)
					var len_sq := ab.length_squared()
					if len_sq < 0.0001:
						continue
					var t := clampf((target_xz - Vector2(a.x, a.z)).dot(ab) / len_sq, 0.0, 1.0)
					var proj := Vector2(a.x, a.z) + ab * t
					var d := proj.distance_to(target_xz)
					if d < best_d:
						best_d = d
						best_y = lerpf(a.y, b.y, t)
	if best_y > -9000.0:
		return maxf(best_y + 0.03, _height_at(base_pos.x, base_pos.z - 18.2))
	return maxf(_height_at(base_pos.x, base_pos.z - 18.2), base_pos.y + 0.66)


func _build_outward_stair(mb: MeshLib, dir2: Vector2, r_start: float, r_end: float, width: float) -> void:
	var fwd := Vector3(dir2.x, 0.0, dir2.y).normalized()
	var right := Vector3.UP.cross(fwd).normalized()
	var card_b := Basis(right, Vector3.UP, fwd)
	var half_w := width * 0.5

	# Flush edge-matched polygonal bridge from 24-gon 1F deck rim out past r=21.8m plinth to r_slope_start
	var r_slope_start := maxf(r_start, 22.0)
	var lat_v := r_start * sin(PI / 12.0)
	var rad_v := r_start * cos(PI / 12.0)
	var frac_w := clampf(half_w / maxf(0.01, lat_v), 0.0, 1.0)
	var r_edge := lerpf(r_start, rad_v, frac_w)
	var bridge_thick := 0.48

	var p_cr_t := base_pos + fwd * r_start
	var p_lr_t := base_pos + fwd * r_edge - right * half_w
	var p_rr_t := base_pos + fwd * r_edge + right * half_w
	var p_lo_t := base_pos + fwd * r_slope_start - right * half_w
	var p_co_t := base_pos + fwd * r_slope_start
	var p_ro_t := base_pos + fwd * r_slope_start + right * half_w

	var drop_v := Vector3(0.0, -bridge_thick, 0.0)
	var p_cr_b := p_cr_t + drop_v
	var p_lr_b := p_lr_t + drop_v
	var p_rr_b := p_rr_t + drop_v
	var p_lo_b := p_lo_t + drop_v
	var p_co_b := p_co_t + drop_v
	var p_ro_b := p_ro_t + drop_v

	mb.begin("granite")
	mb.add_quad(p_lr_t, p_cr_t, p_co_t, p_lo_t, 0.35)
	mb.add_quad(p_cr_t, p_rr_t, p_ro_t, p_co_t, 0.35)
	mb.add_quad(p_lr_b, p_lo_b, p_co_b, p_cr_b, 0.35)
	mb.add_quad(p_cr_b, p_co_b, p_ro_b, p_rr_b, 0.35)
	mb.add_quad(p_lr_b, p_lr_t, p_lo_t, p_lo_b, 0.35)
	mb.add_quad(p_ro_b, p_ro_t, p_rr_t, p_rr_b, 0.35)
	mb.add_quad(p_lo_b, p_lo_t, p_ro_t, p_ro_b, 0.35)

	var bridge_len := r_slope_start - r_edge + 0.30
	var bridge_mid := base_pos + fwd * ((r_edge + r_slope_start) * 0.5 - 0.10) + Vector3(0.0, -0.252, 0.0)
	_add_col_box(Transform3D(card_b, bridge_mid), Vector3(width, 0.50, bridge_len))

	for sx_v in [-(half_w + 0.12), (half_w + 0.12)]:
		var sx := float(sx_v)
		var hr_c := base_pos + fwd * ((r_edge + r_slope_start) * 0.5) + right * sx + Vector3(0.0, 0.45, 0.0)
		_box(mb, "gold", Transform3D(card_b, hr_c), Vector3(0.24, 1.10, r_slope_start - r_edge + 0.08), true)

	# Sample central terrain around r_end and match TerrainStrata (+0.80m quantized step)
	var end_xz := Vector2(base_pos.x + fwd.x * r_end, base_pos.z + fwd.z * r_end)
	var max_center_y := _height_at(end_xz.x, end_xz.y)
	for off_v in [-1.5, 0.0, 1.5]:
		var off := float(off_v)
		for dr_v in [-0.5, 0.0, 1.0, 1.5]:
			var dr := float(dr_v)
			var sx := end_xz.x + fwd.x * dr + right.x * off
			var sz := end_xz.y + fwd.z * dr + right.z * off
			max_center_y = maxf(max_center_y, _height_at(sx, sz))
	var land_y := minf(base_pos.y - 0.5, max_center_y + 0.84)

	var app_top := base_pos + fwd * r_slope_start
	var app_bot := Vector3(end_xz.x, land_y, end_xz.y)
	var delta := app_bot - app_top
	var flat_len := Vector2(delta.x, delta.z).length()
	var drop := maxf(0.5, app_top.y - app_bot.y)
	var pitch := atan2(drop, maxf(0.1, flat_len))
	var ramp_b := card_b * Basis(Vector3.RIGHT, pitch)
	var app_mid := (app_top + app_bot) * 0.5 - ramp_b.y * 0.45

	# Continuous Layer 1 ramp collider starting outside 21.8m plinth
	_box(mb, "stone", Transform3D(ramp_b, app_mid), Vector3(width, 0.90, delta.length()), true)

	# Level foot landing pad + gentle outer apron down to lower terrain strata
	var pad_len := 2.0
	var pad_mid := app_bot + fwd * (pad_len * 0.5) + Vector3(0.0, -0.45, 0.0)
	_box(mb, "stone", Transform3D(card_b, pad_mid), Vector3(width, 0.90, pad_len + 0.25), true)

	var apron_top := app_bot + fwd * pad_len
	var apron_bot := apron_top + fwd * 1.8 + Vector3(0.0, -0.95, 0.0)
	var ap_d := apron_bot - apron_top
	var ap_pitch := atan2(0.95, 1.8)
	var ap_b := card_b * Basis(Vector3.RIGHT, ap_pitch)
	var ap_mid := (apron_top + apron_bot) * 0.5 - ap_b.y * 0.45
	_box(mb, "granite", Transform3D(ap_b, ap_mid), Vector3(width, 0.90, ap_d.length()), true)

	# Visual granite treads with step rise <= 0.35m
	var steps := maxi(6, ceili(drop / 0.30))
	var tread_depth := flat_len / float(steps) + 0.16
	var step_rise := drop / float(steps)
	for si in range(steps):
		var sp := app_top.lerp(app_bot, (float(si) + 0.5) / float(steps))
		_box(mb, "granite", Transform3D(card_b, sp - Vector3(0.0, step_rise * 0.25, 0.0)), Vector3(width - 0.32, step_rise + 0.08, tread_depth), false)

	# Under-piers supporting elevated bridge span
	for pt_t in [0.35, 0.68]:
		var pp := app_top.lerp(app_bot, pt_t)
		var gy := _height_at(pp.x, pp.z)
		var pier_h := (pp.y - 0.35) - (gy - 1.5)
		if pier_h > 0.8:
			_box(mb, "granite", Transform3D(card_b, Vector3(pp.x, (pp.y - 0.35 + gy - 1.5) * 0.5, pp.z)), Vector3(width - 1.0, pier_h, 1.4), false)

	# Side gold handrails
	for sx_v in [-(half_w + 0.12), (half_w + 0.12)]:
		var sx := float(sx_v)
		_box(mb, "gold", Transform3D(ramp_b, app_mid + right * sx + ramp_b.y * 0.92), Vector3(0.24, 0.95, delta.length()), true)


func _build_north_approach(mb: MeshLib) -> void:
	var road_y := _sample_forest_cross_y()
	if road_y <= base_pos.y + 0.05:
		return
	var width := 6.0
	var r_outer := 18.2
	var r_mid := 16.2
	var r_inner := 13.0
	var dy := road_y - base_pos.y
	# Level stone landing flush with forest_cross south curb (bridges over r=16..17 TerrainStrata bump)
	var land_center := base_pos + Vector3(0.0, dy - 0.375, -(r_outer + r_mid) * 0.5)
	_box(mb, "stone", Transform3D(Basis.IDENTITY, land_center), Vector3(width, 0.75, r_outer - r_mid), true)
	# Gentle descending ramp from r=16.2 (road_y) inward to r=13.0 (base_pos.y)
	var app_top := base_pos + Vector3(0.0, dy, -r_mid)
	var app_bot := base_pos + Vector3(0.0, 0.0, -r_inner)
	var delta := app_bot - app_top
	var flat_len := Vector2(delta.x, delta.z).length()
	var pitch := atan2(dy, maxf(0.1, flat_len))
	var fwd := Vector3(0.0, 0.0, 1.0)
	var right := Vector3(1.0, 0.0, 0.0)
	var ramp_b := Basis(right, Vector3.UP, fwd) * Basis(Vector3.RIGHT, pitch)
	var app_mid := (app_top + app_bot) * 0.5 - ramp_b.y * 0.45
	_box(mb, "stone", Transform3D(ramp_b, app_mid), Vector3(width, 0.90, delta.length()), true)
	var steps := maxi(4, ceili(dy / 0.22))
	var tread_depth := flat_len / float(steps) + 0.14
	var step_rise := dy / float(steps)
	for si in range(steps):
		var sp := app_top.lerp(app_bot, (float(si) + 0.5) / float(steps))
		_box(mb, "granite", Transform3D(Basis.IDENTITY, sp - Vector3(0.0, step_rise * 0.25, 0.0)), Vector3(width - 0.32, step_rise + 0.08, tread_depth), false)
	for sx in [-(width * 0.5 + 0.12), (width * 0.5 + 0.12)]:
		_box(mb, "gold", Transform3D(Basis.IDENTITY, base_pos + Vector3(sx, dy + 0.45, -(r_outer + r_inner) * 0.5)), Vector3(0.24, 0.92, r_outer - r_inner), true)


func _build_tower() -> void:
	var mb := MeshLib.new()

	# 1. Grounded monumental octagonal plinth + 4-way ground-connected approaches (E, S, W, N)
	var min_rim := base_pos.y
	for i in range(12):
		var a := TAU * float(i) / 12.0
		min_rim = minf(min_rim, _height_at(base_pos.x + cos(a) * 23.0, base_pos.z + sin(a) * 23.0))
	var plinth_bot := min_rim - 14.0
	var plinth_h := base_pos.y - 0.12 - plinth_bot
	mb.begin("granite")
	mb.cylinder(Vector3(base_pos.x, plinth_bot, base_pos.z), Vector3(base_pos.x, base_pos.y - 0.12, base_pos.z), 21.8, 16, true)
	_add_col_cylinder(Vector3(base_pos.x, base_pos.y - 0.12 - plinth_h * 0.5, base_pos.z), 21.8, plinth_h)

	_build_outward_stair(mb, Vector2(1.0, 0.0), 20.5, 30.0, 6.0)   # East
	_build_outward_stair(mb, Vector2(-1.0, 0.0), 20.5, 40.0, 6.0)  # West
	_build_outward_stair(mb, Vector2(0.0, 1.0), 20.5, 49.0, 6.0)   # South
	_build_north_approach(mb)                                      # North -> forest_cross

	# 2. Central Panoramic Glass Elevator Shaft (0m .. 190m)
	for i in range(8):
		var ang := TAU * float(i) / 8.0 + PI / 8.0
		var rx := cos(ang) * SHAFT_R
		var rz := sin(ang) * SHAFT_R
		_box(mb, "gold", Transform3D(Basis(Vector3.UP, -ang), base_pos + Vector3(rx, 95.90, rz)), Vector3(0.32, 192.20, 0.32), true)
	# Glass shaft panels (leave south doorway gap at ang ~ PI/2 on floors, solid mullions elsewhere)
	for seg_y in range(0, 180, 12):
		for i in range(8):
			var a0 := TAU * float(i) / 8.0 + PI / 8.0
			var a1 := TAU * float(i + 1) / 8.0 + PI / 8.0
			var amid := (a0 + a1) * 0.5
			# Leave south portal open at each floor level for elevator boarding
			var is_door_side := absf(fposmod(amid - PI * 0.5 + PI, TAU) - PI) < 0.45
			var is_floor_band := false
			for fh in FLOOR_HEIGHTS:
				if float(seg_y) < float(fh) + 3.4 and float(seg_y) + 12.0 > float(fh) - 0.1:
					is_floor_band = true
					break
			if is_door_side and is_floor_band:
				continue
			var chord := 2.0 * SHAFT_R * sin(PI / 8.0) - 0.16
			var p := base_pos + Vector3(cos(amid) * SHAFT_R, float(seg_y) + 6.0, sin(amid) * SHAFT_R)
			_box(mb, "glass", Transform3D(Basis(Vector3.UP, -amid), p), Vector3(0.10, 11.6, chord), false)
			_add_col_box(Transform3D(Basis(Vector3.UP, -amid), p), Vector3(0.18, 11.8, chord))

	# 3. 1F Star-Sea Grand Lobby (+0m .. +14m)
	_ring_deck(mb, "stone", 0.0, 3.1, FLOOR_RADII[0], 0.48, 24, true)
	# 16 perimeter colonnade columns with 4 wide 6.4m arched portals at N/S/E/W
	for i in range(16):
		var a := TAU * float(i) / 16.0
		var near_portal := false
		for pa in [0.0, PI * 0.5, PI, PI * 1.5]:
			if absf(fposmod(a - pa + PI, TAU) - PI) < 0.24:
				near_portal = true
				break
		if near_portal:
			continue
		var p := base_pos + Vector3(cos(a) * 18.8, 6.90, sin(a) * 18.8)
		_box(mb, "plaster", Transform3D(Basis(Vector3.UP, -a), p), Vector3(1.1, 14.0, 1.1), true)
		_box(mb, "gold", Transform3D(Basis(Vector3.UP, -a), p + Vector3(0.0, 6.6, 0.0)), Vector3(1.4, 0.7, 1.4), false)
	# 1F perimeter glass bays between non-portal columns + 4 open N/E/S/W portals
	_ring_railing(mb, "gold", "glass", 0.0, 20.1, 32, [0.0, PI * 0.5, PI, PI * 1.5], 0.22)
	_ring_deck(mb, "jade", 14.0, 7.8, 19.6, 0.65, 24, true)

	# 4. 8 Sweeping Buttress Ribs connecting levels 0m -> 180m for monumental silhouette
	for i in range(8):
		var ang := TAU * float(i) / 8.0 + PI / 8.0
		var dir2 := Vector3(cos(ang), 0.0, sin(ang))
		var tan2 := Vector3(-sin(ang), 0.0, cos(ang))
		for fi in range(FLOOR_HEIGHTS.size() - 1):
			var y0 := float(FLOOR_HEIGHTS[fi]) - 0.18
			var y1 := float(FLOOR_HEIGHTS[fi + 1]) - 0.18
			var r0 := float(FLOOR_RADII[fi]) - 1.2
			var r1 := float(FLOOR_RADII[fi + 1]) - 1.2
			var p0 := base_pos + dir2 * r0 + Vector3(0.0, y0, 0.0)
			var p1 := base_pos + dir2 * r1 + Vector3(0.0, y1, 0.0)
			mb.begin("stone" if fi % 2 == 0 else "granite")
			mb.beam(p0, p1, 0.95, Vector3.UP, 0.35)
			mb.begin("gold")
			mb.beam(p0 + dir2 * 0.32, p1 + dir2 * 0.32, 0.24, Vector3.UP, 0.35)
			var rv := p1 - p0
			var rl := rv.length()
			if rl > 0.2:
				var rfwd := rv / rl
				var rup := tan2.cross(rfwd).normalized()
				_add_col_box(Transform3D(Basis(tan2, rup, -rfwd), (p0 + p1) * 0.5), Vector3(0.95, 0.95, rl), _portal_pillar_body)

	# 5. Four Distinct Mid-Level Viewing Mezzanines (+40m, +80m, +120m, +160m)
	# Track arrival angle of spiral stair at each floor so slot matches seamlessly
	var cur_angle := 0.0 # Stair starts at angle 0.0 (East) at 0m
	for fi in range(1, 5):
		var fy := float(FLOOR_HEIGHTS[fi])
		var prev_fy := float(FLOOR_HEIGHTS[fi - 1])
		var turns := ((fy - prev_fy) / 40.0) * TURNS_PER_40M
		var arr_angle := fposmod(cur_angle + turns * TAU, TAU)
		var slot_start := arr_angle - deg_to_rad(75.0)
		var slot_end := arr_angle + deg_to_rad(6.0)
		var r_out := float(FLOOR_RADII[fi])

		# Inner elevator lobby ring (3.1..5.0) + outer observation deck (7.7..r_out) + radial bridge outside slot
		_ring_deck(mb, "stone", fy, 3.1, 5.0, 0.48, 24, true)
		_ring_deck(mb, "stone" if fi != 1 else "wood", fy, 7.7, r_out, 0.48, 24, true)
		_ring_deck(mb, "granite", fy, 5.0, 7.7, 0.48, 24, true, slot_start, slot_end)
		_ring_railing(mb, "gold", "glass", fy, r_out - 0.22, 28)
		# 楼梯井内圈 (r=5.06) 与外圈 (r=7.66) 按悬空开口区间加装防坠护栏，并在悬空起始端封边（仅留出踏步平接导出段）
		_add_slot_guardrails(mb, fy, slot_start, slot_end, arr_angle - deg_to_rad(10.0), arr_angle + deg_to_rad(6.5), true)

		# Distinct thematic architecture per level!
		match fi:
			1:
				# +40m 翠林悬廊层: 4 cantilevered cypress timber garden balconies + 3-sided safety guardrails (Layer 2)
				for k in range(4):
					var ka := float(k) * PI * 0.5 + PI * 0.25
					var kb := Basis(Vector3.UP, -ka)
					var bp := base_pos + Vector3(cos(ka) * (r_out + 2.6), fy - 0.22, sin(ka) * (r_out + 2.6))
					_box(mb, "wood", Transform3D(kb, bp), Vector3(5.2, 0.44, 6.2), true)
					_box(mb, "jade", Transform3D(kb, bp + Vector3(0.0, 4.4, 0.0)), Vector3(5.6, 0.35, 6.6), false)
					mb.begin("glass")
					mb.box(Transform3D(kb, bp + kb * Vector3(2.48, 0.72, 0.0)), Vector3(0.16, 1.12, 6.0), 0.35)
					_add_col_box(Transform3D(kb, bp + kb * Vector3(2.48, 0.72, 0.0)), Vector3(0.24, 1.24, 6.0), _portal_pillar_body)
					for sz in [-2.95, 2.95]:
						mb.box(Transform3D(kb, bp + kb * Vector3(0.0, 0.72, sz)), Vector3(5.0, 1.12, 0.16), 0.35)
						_add_col_box(Transform3D(kb, bp + kb * Vector3(0.0, 0.72, sz)), Vector3(5.0, 1.24, 0.24), _portal_pillar_body)
					for sx in [-2.1, 2.1]:
						for sz in [-2.6, 2.6]:
							_box(mb, "wood", Transform3D(kb, bp + kb * Vector3(sx, 2.15, sz)), Vector3(0.28, 4.50, 0.28), true)
					_box(mb, "glow", Transform3D(kb, bp + Vector3(0.0, 4.0, 0.0)), Vector3(0.8, 0.35, 0.8), false)
			2:
				# +80m 碧海观澜厅: 4 glass-floored sea-view cantilevers + turquoise arched glazing
				for k in range(4):
					var ka := float(k) * PI * 0.5
					var kb := Basis(Vector3.UP, -ka)
					var bp := base_pos + Vector3(cos(ka) * (r_out + 2.5), fy - 0.18, sin(ka) * (r_out + 2.5))
					_box(mb, "glass", Transform3D(kb, bp), Vector3(5.0, 0.36, 5.4), true)
					_box(mb, "jade", Transform3D(kb, bp + kb * Vector3(2.4, 0.68, 0.0)), Vector3(0.18, 1.2, 5.4), true)
					for sz in [-2.6, 2.6]:
						_box(mb, "jade", Transform3D(kb, bp + kb * Vector3(0.0, 0.68, sz)), Vector3(5.0, 1.2, 0.18), true)
				for i in range(12):
					var ga := TAU * float(i) / 12.0
					_box(mb, "jade", Transform3D(Basis(Vector3.UP, -ga), base_pos + Vector3(cos(ga) * (r_out - 0.8), fy + 4.45, sin(ga) * (r_out - 0.8))), Vector3(0.55, 9.10, 0.55), true)
			3:
				# +120m 浮云星桥阁: airy gold-and-white cloud colonnade + 4 octagonal sky pods (with side safety guardrails!)
				for k in range(4):
					var ka := float(k) * PI * 0.5 + PI * 0.25
					var kb := Basis(Vector3.UP, -ka)
					var bp := base_pos + Vector3(cos(ka) * (r_out + 2.4), fy - 0.20, sin(ka) * (r_out + 2.4))
					_box(mb, "plaster", Transform3D(kb, bp), Vector3(4.8, 0.40, 5.6), true)
					_box(mb, "gold", Transform3D(kb, bp + Vector3(0.0, 0.65, 0.0) + kb * Vector3(2.25, 0.0, 0.0)), Vector3(0.20, 1.2, 5.6), true)
					mb.begin("gold")
					for sz in [-2.68, 2.68]:
						mb.box(Transform3D(kb, bp + Vector3(0.0, 0.65, 0.0) + kb * Vector3(0.0, 0.0, sz)), Vector3(4.6, 1.15, 0.18), 0.35)
						_add_col_box(Transform3D(kb, bp + Vector3(0.0, 0.65, 0.0) + kb * Vector3(0.0, 0.0, sz)), Vector3(4.6, 1.24, 0.24), _portal_pillar_body)
					_box(mb, "glow", Transform3D(kb, bp + kb * Vector3(1.8, 1.3, 0.0)), Vector3(0.32, 0.32, 0.32), false)
				mb.begin("gold")
				mb.ring(base_pos + Vector3(0.0, fy + 8.5, 0.0), Vector3.UP, r_out - 0.4, 0.28, 32, 6)
			4:
				# +160m 鎏金天仪廊: flared crimson-and-gold armillary ring terrace supporting top deck
				for i in range(16):
					var ga := TAU * float(i) / 16.0
					var gp := base_pos + Vector3(cos(ga) * (r_out - 0.8), fy + 4.95, sin(ga) * (r_out - 0.8))
					_box(mb, "crimson", Transform3D(Basis(Vector3.UP, -ga), gp), Vector3(0.62, 10.10, 0.62), true)
				mb.begin("gold")
				mb.ring(base_pos + Vector3(0.0, fy + 6.2, 0.0), Vector3(0.35, 0.90, 0.22), r_out + 2.2, 0.32, 48, 6)
				mb.ring(base_pos + Vector3(0.0, fy + 6.2, 0.0), Vector3(-0.35, 0.90, 0.22), r_out + 1.4, 0.26, 48, 6)
		cur_angle = arr_angle

	# 6. Top 360-degree Panoramic Lighthouse Deck at +180m (38m diameter / R = 19.0m!)
	# Ensure a clear solid radial landing bridge at South (PI*0.5 +- 10 deg) so stepping out of elevator South never drops into the stairwell hole!
	var top_y := float(FLOOR_HEIGHTS[5])
	var top_turns := ((top_y - float(FLOOR_HEIGHTS[4])) / 40.0) * TURNS_PER_40M
	var top_arr := fposmod(cur_angle + top_turns * TAU, TAU)
	var top_slot_s := top_arr - deg_to_rad(75.0)
	var top_slot_e := top_arr - deg_to_rad(8.0)
	var top_r := float(FLOOR_RADII[5])
	_ring_deck(mb, "stone", top_y, 3.1, 5.0, 0.56, 32, true)
	_ring_deck(mb, "stone", top_y, 7.7, top_r, 0.56, 32, true)
	_ring_deck(mb, "granite", top_y, 5.0, 7.7, 0.56, 32, true, top_slot_s, top_slot_e)
	_add_slot_guardrails(mb, top_y, top_slot_s, top_slot_e, top_arr - deg_to_rad(10.0), top_arr + deg_to_rad(4.0), false)
	# Outer 360-degree unobstructed open-air balustrade at R=18.8m (zero visual obstruction, 1.36m safe collider!)
	_ring_railing(mb, "gold", "glass", top_y, top_r - 0.22, 40)

	# Inner glass rotunda ring (R = 12.6m) with 4 wide open archways to outer 360° skywalk terrace
	var rot_r := 12.6
	for i in range(16):
		var a := TAU * float(i) / 16.0
		var is_arch := false
		for pa in [0.0, PI * 0.5, PI, PI * 1.5]:
			if absf(fposmod(a - pa + PI, TAU) - PI) < 0.26:
				is_arch = true
				break
		var p := base_pos + Vector3(cos(a) * rot_r, top_y + 6.40, sin(a) * rot_r)
		_box(mb, "gold", Transform3D(Basis(Vector3.UP, -a), p), Vector3(0.42, 13.0, 0.42), true)
		if not is_arch:
			var a_next := TAU * float(i + 1) / 16.0
			var amid := (a + a_next) * 0.5
			var chord := 2.0 * rot_r * sin(PI / 16.0) - 0.2
			var gp := base_pos + Vector3(cos(amid) * rot_r, top_y + 6.5, sin(amid) * rot_r)
			_box(mb, "glass", Transform3D(Basis(Vector3.UP, -amid), gp), Vector3(0.10, 12.6, chord), false)
			_add_col_box(Transform3D(Basis(Vector3.UP, -amid), gp), Vector3(0.22, 12.6, chord), _portal_pillar_body)
	# 4 Brass panoramic telescopes on outer 360° terrace
	for k in range(4):
		var ta := float(k) * PI * 0.5
		var tb := Basis(Vector3.UP, -ta)
		var tp := base_pos + Vector3(cos(ta) * (top_r - 1.5), top_y, sin(ta) * (top_r - 1.5))
		_box(mb, "granite", Transform3D(tb, tp + Vector3(0.0, 0.50, 0.0)), Vector3(0.45, 1.20, 0.45), true)
		_box(mb, "gold", Transform3D(tb * Basis(Vector3.RIGHT, 0.12), tp + Vector3(0.0, 1.22, 0.0)), Vector3(0.24, 0.24, 1.15), false)

	# Lighthouse dome roof (+193m .. +202m) + Fresnel lantern core (all solid on Layer 1)
	_ring_deck(mb, "jade", top_y + 13.0, 0.0, rot_r + 1.2, 0.65, 24, true)
	mb.begin("jade")
	mb.cylinder(base_pos + Vector3(0.0, top_y + 13.0, 0.0), base_pos + Vector3(0.0, top_y + 16.8, 0.0), 6.2, 16, true)
	_add_col_prism(base_pos, base_pos.y + top_y + 13.0, base_pos.y + top_y + 16.8, 6.2, 16)
	mb.begin("glow")
	mb.cylinder(base_pos + Vector3(0.0, top_y + 16.8, 0.0), base_pos + Vector3(0.0, top_y + 19.6, 0.0), 3.4, 16, true)
	_add_col_prism(base_pos, base_pos.y + top_y + 16.8, base_pos.y + top_y + 19.6, 3.4, 16)
	mb.begin("gold")
	mb.cylinder(base_pos + Vector3(0.0, top_y + 19.6, 0.0), base_pos + Vector3(0.0, top_y + 22.2, 0.0), 0.35, 10, true)
	_add_col_prism(base_pos, base_pos.y + top_y + 19.6, base_pos.y + top_y + 22.2, 0.35, 10)

	# 7. Continuous 22-degree Spiral Staircase (0m -> 180m)
	_build_spiral_stairs(mb)

	# Commit static tower mesh (visibility_range_end = 0.0 so ALWAYS visible across entire world!)
	var mesh := mb.build(_mats)
	if mesh != null and mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "GrandObservatoryTowerMesh"
		mi.mesh = mesh
		mi.visibility_range_end = 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)

	# 8. Slowly rotating 360-degree twin golden lighthouse beams at +198m
	_beacon_pivot = Node3D.new()
	_beacon_pivot.name = "LighthouseBeams"
	_beacon_pivot.position = base_pos + Vector3(0.0, top_y + 18.2, 0.0)
	add_child(_beacon_pivot)
	var bmb := MeshLib.new()
	bmb.begin("beam")
	bmb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 82.0)), Vector3(5.6, 4.2, 160.0))
	bmb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -82.0)), Vector3(5.6, 4.2, 160.0))
	var bmi := MeshInstance3D.new()
	bmi.mesh = bmb.build(_mats)
	bmi.visibility_range_end = 0.0
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon_pivot.add_child(bmi)

	# Ground signage at 1F south entrance
	_add_label(base_pos + Vector3(0.0, 3.8, 17.5), "星穹天海瞭望塔 · 202m\n[E 4.5s全景直达180m · T 1s星光瞬移 · 绕梯攀登]")


func _build_spiral_stairs(mb: MeshLib) -> void:
	# Total turns: 180m / 40m * 2.5 = 11.25 turns; slope = atan(40 / (2.5 * 2*PI*6.3)) = 22.0 deg
	var total_rise := float(FLOOR_HEIGHTS[FLOOR_HEIGHTS.size() - 1])
	var total_turns := (total_rise / 40.0) * TURNS_PER_40M
	var segs := 270 # ~2.0m arc per segment -> buttery smooth ramp
	var total_angle := total_turns * TAU
	var stair_w := STAIR_OUTER_R - STAIR_INNER_R
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := t0 * total_angle
		var a1 := t1 * total_angle
		var amid := (a0 + a1) * 0.5
		var y0 := t0 * total_rise
		var y1 := t1 * total_rise + (0.04 if i == segs - 1 else 0.0)
		var p0 := base_pos + Vector3(cos(a0) * STAIR_MID_R, y0, sin(a0) * STAIR_MID_R)
		var p1 := base_pos + Vector3(cos(a1) * STAIR_MID_R, y1, sin(a1) * STAIR_MID_R)
		var d := p1 - p0
		var flat := Vector2(d.x, d.z).length()
		var f := Vector3(d.x, 0.0, d.z).normalized()
		var right := Vector3.UP.cross(f).normalized()
		var pitch := atan2(d.y, maxf(0.01, flat))
		var b := Basis(right, Vector3.UP, f) * Basis(Vector3.RIGHT, -pitch)
		var mid := (p0 + p1) * 0.5 - b.y * 0.16
		# Continuous inclined ramp collider + soffit
		_box(mb, "stone", Transform3D(b, mid), Vector3(stair_w, 0.32, d.length() + 0.12), true)
		# Crisp granite visual tread every segment
		_box(mb, "granite", Transform3D(Basis(Vector3.UP, -amid), (p0 + p1) * 0.5 + Vector3(0.0, 0.08, 0.0)), Vector3(stair_w - 0.18, 0.22, flat + 0.14), false)
		# 内侧扶手全线连续防护不留口；外侧仅在贴近楼层平接区 |y_mid - fh| < 0.72m 处精准留出登台出口
		var y_mid := (y0 + y1) * 0.5
		var near_outer_exit := false
		for fh in FLOOR_HEIGHTS:
			if absf(y_mid - float(fh)) < 0.72:
				near_outer_exit = true
				break
		for sgn_v in [-1.0, 1.0]:
			if float(sgn_v) > 0.0 and near_outer_exit:
				continue
			var off := right * ((stair_w * 0.5 - 0.08) * float(sgn_v))
			_box(mb, "glass", Transform3D(b, (p0 + p1) * 0.5 + off + Vector3(0.0, 0.55, 0.0)), Vector3(0.08, 1.0, d.length() + 0.05), false)
			_box(mb, "gold", Transform3D(b, (p0 + p1) * 0.5 + off + Vector3(0.0, 1.08, 0.0)), Vector3(0.14, 0.10, d.length() + 0.08), false)
			_add_col_box(Transform3D(b, (p0 + p1) * 0.5 + off + Vector3(0.0, 0.65, 0.0)), Vector3(0.18, 1.30, d.length() + 0.08))


func _add_slot_guardrails(mb: MeshLib, fy: float, slot_s: float, slot_e: float, exit_s: float, exit_e: float, allow_outer_exit: bool) -> void:
	# 内环电梯厅防坠护栏（覆蓋整个楼梯井悬空弧段 slot_s..slot_e）与外环观景台沿口防坠护栏
	var segs := 12
	var arc_tot := fposmod(slot_e - slot_s, TAU)
	for r_mode in [0, 1]:
		var r := 5.06 if r_mode == 0 else 7.66
		for si in range(segs):
			var a0 := slot_s + arc_tot * float(si) / float(segs)
			var a1 := slot_s + arc_tot * float(si + 1) / float(segs)
			var amid := (a0 + a1) * 0.5
			if r_mode == 1 and allow_outer_exit and _angle_in_arc(amid, exit_s, exit_e):
				continue
			var chord := 2.0 * r * sin(arc_tot / float(segs) * 0.5) + 0.08
			var b := Basis(Vector3.UP, -amid)
			var p := base_pos + Vector3(cos(amid) * r, fy, sin(amid) * r)
			_box(mb, "glass", Transform3D(b, p + Vector3(0.0, 0.56, 0.0)), Vector3(0.10, 1.02, chord), false)
			_box(mb, "gold", Transform3D(b, p + Vector3(0.0, 1.10, 0.0)), Vector3(0.18, 0.10, chord + 0.04), false)
			_add_col_box(Transform3D(b, p + Vector3(0.0, 0.65, 0.0)), Vector3(0.24, 1.32, chord))
	# 楼梯井开孔后缘 (a = slot_s) 径向横栏 (r = 5.05..7.65)，防止从实体楼板后退掉入梯井
	var rs := Vector3(cos(slot_s), 0.0, sin(slot_s))
	var ts := Vector3(-sin(slot_s), 0.0, cos(slot_s))
	var sb := Basis(ts, Vector3.UP, -rs)
	var sp := base_pos + rs * 6.35 + Vector3(0.0, fy, 0.0)
	_box(mb, "glass", Transform3D(sb, sp + Vector3(0.0, 0.56, 0.0)), Vector3(0.10, 1.02, 2.65), false)
	_box(mb, "gold", Transform3D(sb, sp + Vector3(0.0, 1.10, 0.0)), Vector3(0.18, 0.10, 2.70), false)
	_add_col_box(Transform3D(sb, sp + Vector3(0.0, 0.65, 0.0)), Vector3(0.24, 1.32, 2.70))


func _build_elevator() -> void:
	_cab = AnimatableBody3D.new()
	_cab.name = "PanoramicElevatorCab"
	_cab.sync_to_physics = false
	_cab.position = base_pos
	add_child(_cab)

	# Floor slab collider (CylinderShape3D + South threshold sill bridging CAB_R..3.10m with zero gap)
	var fl_sh := CylinderShape3D.new()
	fl_sh.radius = 3.05
	fl_sh.height = 0.36
	var fl_cs := CollisionShape3D.new()
	fl_cs.shape = fl_sh
	fl_cs.position = Vector3(0.0, -0.18, 0.0)
	_cab.add_child(fl_cs)
	var sill_sh := BoxShape3D.new()
	sill_sh.size = Vector3(2.4, 0.36, 0.65)
	var sill_cs := CollisionShape3D.new()
	sill_cs.shape = sill_sh
	sill_cs.position = Vector3(0.0, -0.18, 2.95)
	_cab.add_child(sill_cs)

	# Cab glass walls on 7/8 sides + south sliding safety gate (+PI/8 pillar phase leaves South doorway clear)
	var mb := MeshLib.new()
	mb.begin("granite")
	mb.cylinder(Vector3(0.0, -0.36, 0.0), Vector3(0.0, 0.0, 0.0), CAB_R, 16, true)
	mb.begin("gold")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.06, 2.88)), Vector3(2.2, 0.12, 0.42))
	mb.cylinder(Vector3(0.0, 3.2, 0.0), Vector3(0.0, 3.45, 0.0), CAB_R + 0.1, 16, true)
	for i in range(8):
		var a := TAU * float(i) / 8.0 + PI / 8.0
		var p := Vector3(cos(a) * (CAB_R - 0.1), 1.6, sin(a) * (CAB_R - 0.1))
		mb.begin("gold")
		mb.box(Transform3D(Basis(Vector3.UP, -a), p), Vector3(0.18, 3.2, 0.18))
		var a1 := TAU * float(i + 1) / 8.0 + PI / 8.0
		var amid := (a + a1) * 0.5
		if absf(fposmod(amid - PI * 0.5 + PI, TAU) - PI) < 0.45:
			continue
		var chord := 2.0 * (CAB_R - 0.1) * sin(PI / 8.0) - 0.12
		var gp := Vector3(cos(amid) * (CAB_R - 0.1), 1.4, sin(amid) * (CAB_R - 0.1))
		mb.begin("glass")
		mb.box(Transform3D(Basis(Vector3.UP, -amid), gp), Vector3(0.08, 2.7, chord))
		var gsh := BoxShape3D.new()
		gsh.size = Vector3(0.18, 2.8, chord)
		var gcs := CollisionShape3D.new()
		gcs.shape = gsh
		gcs.transform = Transform3D(Basis(Vector3.UP, -amid), gp)
		_cab.add_child(gcs)
	mb.begin("glow")
	mb.ring(Vector3(0.0, 3.15, 0.0), Vector3.UP, CAB_R - 0.35, 0.10, 24, 6)

	var cab_mi := MeshInstance3D.new()
	cab_mi.mesh = mb.build(_mats)
	cab_mi.visibility_range_end = 360.0
	cab_mi.visibility_range_end_margin = 30.0
	_cab.add_child(cab_mi)

	# South boarding door mesh & collider (closed only while moving!)
	var d_mb := MeshLib.new()
	d_mb.begin("glass")
	d_mb.box(Transform3D(Basis.IDENTITY, Vector3.ZERO), Vector3(2.2, 2.2, 0.08))
	_cab_door_mesh = MeshInstance3D.new()
	_cab_door_mesh.mesh = d_mb.build(_mats)
	_cab_door_mesh.position = Vector3(0.0, 1.15, CAB_R - 0.15)
	_cab_door_mesh.visible = false
	_cab.add_child(_cab_door_mesh)

	var dsh := BoxShape3D.new()
	dsh.size = Vector3(2.3, 2.4, 0.2)
	_cab_door_col = CollisionShape3D.new()
	_cab_door_col.shape = dsh
	_cab_door_col.position = Vector3(0.0, 1.2, CAB_R - 0.15)
	_cab_door_col.disabled = true
	_cab.add_child(_cab_door_col)


func _add_label(pos: Vector3, txt: String) -> void:
	var l := Label3D.new()
	l.text = txt
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 42
	l.pixel_size = 0.007
	l.modulate = Color("#fff3d4")
	l.outline_size = 8
	l.outline_modulate = Color(0.08, 0.10, 0.18)
	l.visibility_range_end = 65.0
	add_child(l)


func _tag_portal_mi(mi: MeshInstance3D) -> void:
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	mi.visibility_range_end = 260.0
	mi.visibility_range_end_margin = 20.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_portal_arch(id: String, zone: String, floor_idx: int, pos: Vector3, yaw: float, has_dais: bool, label_txt: String) -> void:
	var b := Basis(Vector3.UP, yaw)
	var mb := MeshLib.new()
	var arch_base_y := 0.0
	if has_dais:
		arch_base_y = 0.12
		mb.begin("granite")
		mb.cylinder(pos + Vector3(0.0, -2.5, 0.0), pos + Vector3(0.0, -0.02, 0.0), 1.75, 20, true)
		_add_col_cylinder(pos + Vector3(0.0, -1.26, 0.0), 1.75, 2.48)
		mb.begin("stone")
		mb.cylinder(pos + Vector3(0.0, -0.20, 0.0), pos + Vector3(0.0, arch_base_y, 0.0), 1.45, 20, true)
		_add_col_cylinder(pos + Vector3(0.0, -0.04, 0.0), 1.45, 0.32)

	var half_w := 1.55 if has_dais else 1.75
	var pillar_h := 3.70 if has_dais else 3.80
	var pillar_cy := arch_base_y + (1.85 if has_dais else 1.80)
	for sx_v in [-half_w, half_w]:
		var sx := float(sx_v)
		var px_pos := pos + b * Vector3(sx, pillar_cy, 0.0)
		mb.begin("gold")
		mb.box(Transform3D(b, px_pos), Vector3(0.24, pillar_h, 0.24), 0.35)
		_add_col_box(Transform3D(b, px_pos), Vector3(0.26, pillar_h, 0.26), _portal_pillar_body)
		var trim_x := sx - signf(sx) * 0.15
		mb.begin("portal_cyan")
		mb.box(Transform3D(b, pos + b * Vector3(trim_x, arch_base_y + 1.75, 0.0)), Vector3(0.08, 3.30, 0.10), 0.35)

	mb.begin("gold")
	mb.box(Transform3D(b, pos + b * Vector3(0.0, arch_base_y + 3.78, 0.0)), Vector3(half_w * 2.0 + 0.56, 0.26, 0.34), 0.35)
	mb.begin("glow")
	mb.box(Transform3D(b, pos + b * Vector3(0.0, arch_base_y + 4.02, 0.0)), Vector3(1.20, 0.22, 0.24), 0.35)
	mb.begin("portal_cyan")
	mb.ring(pos + Vector3(0.0, arch_base_y + 0.042, 0.0), Vector3.UP, half_w - 0.14, 0.020, 28, 6)

	var arch_mesh := mb.build(_mats)
	if arch_mesh != null and arch_mesh.get_surface_count() > 0:
		var arch_mi := MeshInstance3D.new()
		arch_mi.name = "PortalArch_" + id
		arch_mi.mesh = arch_mesh
		_tag_portal_mi(arch_mi)
		add_child(arch_mi)

	var qm := QuadMesh.new()
	qm.size = Vector2(half_w * 2.0 - 0.28, 3.42)
	var veil_mi := MeshInstance3D.new()
	veil_mi.name = "PortalVeil_" + id
	veil_mi.mesh = qm
	veil_mi.transform = Transform3D(b, pos + b * Vector3(0.0, arch_base_y + 1.85, 0.0))
	veil_mi.material_override = _mats["portal_veil"]
	_tag_portal_mi(veil_mi)
	add_child(veil_mi)

	var ring_pivot := Node3D.new()
	ring_pivot.name = "PortalRingPivot_" + id
	ring_pivot.transform = Transform3D(b, pos + b * Vector3(0.0, arch_base_y + 2.05, 0.0))
	add_child(ring_pivot)
	var tm := TorusMesh.new()
	tm.inner_radius = 1.02
	tm.outer_radius = 1.16
	tm.rings = 24
	tm.ring_segments = 8
	var ring_mi := MeshInstance3D.new()
	ring_mi.name = "PortalRing_" + id
	ring_mi.mesh = tm
	ring_mi.rotation.x = PI * 0.5
	ring_mi.material_override = _mats["portal_cyan"]
	_tag_portal_mi(ring_mi)
	ring_pivot.add_child(ring_mi)

	var lbl := Label3D.new()
	lbl.name = "PortalLabel_" + id
	lbl.text = label_txt
	lbl.position = pos + Vector3(0.0, arch_base_y + 4.65, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 40
	lbl.pixel_size = 0.007
	lbl.modulate = Color("#fff3d4")
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.08, 0.10, 0.18)
	lbl.visibility_range_end = 75.0
	add_child(lbl)

	_portals.append({
		"id": id,
		"zone": zone,
		"floor": floor_idx,
		"pos": pos + Vector3(0.0, arch_base_y, 0.0),
		"ring": ring_pivot,
		"veil": veil_mi,
	})


func _build_portals() -> void:
	_portals.clear()
	var ext_ids := ["ext_se", "ext_sw", "ext_nw", "ext_ne"]
	for i in range(EXT_PORTAL_ANGLES.size()):
		var a := float(EXT_PORTAL_ANGLES[i])
		var dir := Vector3(cos(a), 0.0, sin(a))
		var px := base_pos.x + dir.x * EXT_PORTAL_RADIUS
		var pz := base_pos.z + dir.z * EXT_PORTAL_RADIUS
		var py := _height_at(px, pz)
		_build_portal_arch(
			ext_ids[i],
			"ext_1f",
			0,
			Vector3(px, py, pz),
			atan2(dir.x, dir.z),
			true,
			"✦ 星光直达门 · 全景高速观光梯\n[E] 4.5s全景直达180m | [T] 1s星光瞬移"
		)

	_build_portal_arch(
		"lobby_1f_south",
		"lobby_1f",
		0,
		base_pos + Vector3(0.0, 0.0, 4.35),
		0.0,
		false,
		"✦ 全景高速观光梯 / 星光直达门\n[E] 4.5s直达180m | [T] 1s瞬移 | [0~5/6] 选层"
	)

	var top_y := float(FLOOR_HEIGHTS[5])
	_build_portal_arch(
		"top_180_south",
		"top_180",
		5,
		base_pos + Vector3(0.0, top_y, 4.35),
		0.0,
		false,
		"✦ 星光返程门 · 全景观光梯 (+180m)\n[E] 4.5s全景直回 1F | [T] 1s星光瞬回 1F"
	)

	_build_portal_arch(
		"top_180_north",
		"top_180",
		5,
		base_pos + TOP_NORTH_PORTAL_OFFSET,
		0.0,
		false,
		"✦ 星光返程门 (+180m)\n[E] 4.5s全景直回 1F | [T] 1s星光瞬回 1F"
	)


func get_portal_positions() -> Dictionary:
	var out := {}
	for p in _portals:
		out[str(p.get("id", ""))] = {
			"zone": str(p.get("zone", "")),
			"floor": int(p.get("floor", 0)),
			"pos": p.get("pos", Vector3.ZERO),
		}
	return out


func get_ascent_state() -> Dictionary:
	return {
		"elevator_state": elevator_state,
		"elevator_floor_idx": elevator_floor_idx,
		"elevator_y": elevator_y,
		"teleport_active": _teleport_active,
		"teleport_elapsed": _teleport_elapsed,
		"dock_bottom_clearance": dock_bottom_clearance,
		"portal_count": _portals.size(),
	}


func _make_hud_btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


func _style_hud_button(btn: Button, bg: Color, border: Color, font_col: Color) -> void:
	btn.add_theme_stylebox_override("normal", _make_hud_btn_style(bg, border))
	btn.add_theme_stylebox_override("hover", _make_hud_btn_style(bg.lightened(0.12), border))
	btn.add_theme_stylebox_override("pressed", _make_hud_btn_style(bg.darkened(0.12), border))
	btn.add_theme_stylebox_override("focus", _make_hud_btn_style(bg, border))
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", font_col)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_font_size_override("font_size", 14)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "GrandTowerHUD"
	_hud_layer.layer = 19
	add_child(_hud_layer)

	_flash_rect = ColorRect.new()
	_flash_rect.name = "TowerStarlightFlash"
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(0.10, 0.14, 0.24, 0.0)
	_flash_rect.visible = false
	_hud_layer.add_child(_flash_rect)

	const UiTheme := preload("res://scripts/renewal/ui_theme.gd")
	_hud_panel = PanelContainer.new()
	_hud_panel.name = "TowerPromptPanel"
	_hud_panel.visible = false
	UiTheme.style_panel(_hud_panel, "hud_pill")

	var vbox := VBoxContainer.new()
	vbox.name = "TowerPromptVBox"
	vbox.add_theme_constant_override("separation", 6)
	_hud_panel.add_child(vbox)

	var row := HBoxContainer.new()
	row.name = "TowerPromptRow"
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)

	_hud_label = Label.new()
	_hud_label.name = "TowerPromptLabel"
	_hud_label.add_theme_color_override("font_color", Color("#f8f1e2"))
	_hud_label.add_theme_font_size_override("font_size", 15)
	row.add_child(_hud_label)

	_btn_fast_ride = Button.new()
	_btn_fast_ride.name = "TowerFastRideButton"
	_btn_fast_ride.text = "E · 4.5s全景直达"
	_btn_fast_ride.focus_mode = Control.FOCUS_NONE
	_style_hud_button(_btn_fast_ride, Color(0.16, 0.23, 0.36, 0.96), Color("#e7c37c"), Color("#f8f1e2"))
	_btn_fast_ride.pressed.connect(_on_btn_fast_ride_pressed)
	row.add_child(_btn_fast_ride)

	_btn_teleport = Button.new()
	_btn_teleport.name = "TowerTeleportButton"
	_btn_teleport.text = "⚡ T · 1s星光瞬移"
	_btn_teleport.focus_mode = Control.FOCUS_NONE
	_style_hud_button(_btn_teleport, Color(0.14, 0.32, 0.34, 0.96), Color("#7fd6c2"), Color("#e8fff9"))
	_btn_teleport.pressed.connect(_on_btn_teleport_pressed)
	row.add_child(_btn_teleport)

	_floor_row = HBoxContainer.new()
	_floor_row.name = "TowerFloorRow"
	_floor_row.add_theme_constant_override("separation", 6)
	_floor_row.visible = false
	vbox.add_child(_floor_row)

	_floor_btns.clear()
	for fi in range(FLOOR_HEIGHTS.size()):
		var fb := Button.new()
		fb.name = "TowerFloorButton_%dF" % (fi + 1)
		fb.text = "%dF(%d)" % [fi + 1, fi]
		fb.focus_mode = Control.FOCUS_NONE
		_style_hud_button(fb, Color(0.13, 0.18, 0.29, 0.94), Color("#c4a86e"), Color("#f8f1e2"))
		var target_i := fi
		fb.pressed.connect(func() -> void: _on_btn_floor_pressed(target_i))
		_floor_row.add_child(fb)
		_floor_btns.append(fb)

	_hud_layer.add_child(_hud_panel)


func _on_btn_fast_ride_pressed() -> void:
	if _is_input_blocked() or elevator_state == "moving" or _teleport_active:
		return
	var ctx := _detect_portal_context()
	if ctx.zone == "none":
		return
	_trigger_fast_ride(ctx)


func _on_btn_teleport_pressed() -> void:
	if _is_input_blocked() or elevator_state == "moving" or _teleport_active:
		return
	var ctx := _detect_portal_context()
	if ctx.zone == "none":
		return
	var target := 0 if int(ctx.floor) == FLOOR_HEIGHTS.size() - 1 else FLOOR_HEIGHTS.size() - 1
	starlight_teleport_to_floor(target)


func _on_btn_floor_pressed(target_idx: int) -> void:
	if _is_input_blocked() or elevator_state == "moving" or _teleport_active:
		return
	var ctx := _detect_portal_context()
	if ctx.zone == "none":
		return
	_rehome_idle_cab(int(ctx.floor))
	ride_to_floor(target_idx, true)


func _detect_portal_context() -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {"zone": "none", "floor": -1, "portal_id": ""}
	var near_floor := _player_near_shaft()
	if near_floor >= 0:
		var z := "shaft_mid"
		if near_floor == 0:
			z = "lobby_1f"
		elif near_floor == FLOOR_HEIGHTS.size() - 1:
			z = "top_180"
		return {"zone": z, "floor": near_floor, "portal_id": "shaft_%d" % near_floor}
	var p := player.global_position
	for pt in _portals:
		var ppos := pt.get("pos", Vector3.ZERO) as Vector3
		var d_xz := Vector2(p.x - ppos.x, p.z - ppos.z).length()
		var dy := absf(p.y - ppos.y)
		var max_r := 4.5 if str(pt.get("zone", "")) == "top_180" else 3.8
		if d_xz <= max_r and dy < 4.0:
			return {
				"zone": str(pt.get("zone", "ext_1f")),
				"floor": int(pt.get("floor", 0)),
				"portal_id": str(pt.get("id", "")),
			}
	return {"zone": "none", "floor": -1, "portal_id": ""}


func _player_near_shaft() -> int:
	if player == null or not is_instance_valid(player):
		return -1
	var p := player.global_position
	var d_xz := Vector2(p.x - base_pos.x, p.z - base_pos.z).length()
	if d_xz > 7.8:
		return -1
	var rel_y := p.y - base_pos.y
	var best_i := -1
	var best_dy := 4.5
	for i in range(FLOOR_HEIGHTS.size()):
		var dy := absf(rel_y - float(FLOOR_HEIGHTS[i]))
		if dy < best_dy:
			best_dy = dy
			best_i = i
	return best_i


func _is_input_blocked() -> bool:
	if player == null or not is_instance_valid(player):
		return true
	if player.get("enabled") != null and not bool(player.get("enabled")):
		return true
	if bool(player.get("seated")):
		return true
	if bool(player.get_meta("river_cruise_active", false)):
		return true
	if bool(player.get_meta("sky_transport_active", false)):
		return true
	if layer != null:
		var tp: Variant = layer.get("travel_play")
		if tp != null and bool(tp.get("in_flight")):
			return true
		var m_node: Variant = layer.get("main")
		if m_node != null:
			for k in ["menu", "modal"]:
				var ci: Variant = m_node.get(k)
				if ci is CanvasItem and (ci as CanvasItem).visible:
					return true
		var lc: Variant = layer.get("loading_curtain")
		if lc != null and lc.has_method("is_active") and bool(lc.call("is_active")):
			return true
		var su: Variant = layer.get("story_ui")
		if su != null and su.has_method("is_blocking_input") and bool(su.call("is_blocking_input")):
			return true
		var wm: Variant = layer.get("world_map_ui")
		if wm != null and wm.has_method("is_open") and bool(wm.call("is_open")):
			return true
		var gg: Variant = layer.get("gameplay_guide_ui")
		if gg != null and gg.has_method("is_open") and bool(gg.call("is_open")):
			return true
		var pc: Variant = layer.get("photo_camera")
		if pc != null and pc.has_method("is_viewfinder_active") and bool(pc.call("is_viewfinder_active")):
			return true
		var ov: Variant = layer.get("overhead")
		if ov != null and bool(ov.get("enabled")):
			return true
	return false


func _rehome_idle_cab(floor_idx: int) -> void:
	if elevator_state != "idle":
		return
	var idx := clampi(floor_idx, 0, FLOOR_HEIGHTS.size() - 1)
	if idx == elevator_floor_idx:
		return
	elevator_floor_idx = idx
	elevator_y = base_pos.y + float(FLOOR_HEIGHTS[idx])
	_last_cab_y = elevator_y
	if _cab != null:
		_cab.position = Vector3(base_pos.x, elevator_y, base_pos.z)


func _trigger_fast_ride(ctx: Dictionary) -> void:
	var near_floor := int(ctx.get("floor", 0))
	var target := 0 if near_floor == FLOOR_HEIGHTS.size() - 1 else FLOOR_HEIGHTS.size() - 1
	_rehome_idle_cab(near_floor)
	ride_to_floor(target, true)


func ride_to_floor(target_idx: int, instant_board: bool = true) -> bool:
	var idx := clampi(target_idx, 0, FLOOR_HEIGHTS.size() - 1)
	if elevator_state == "moving" or _teleport_active:
		return false
	if instant_board and player != null:
		player.global_position = Vector3(base_pos.x, elevator_y + 0.14, base_pos.z)
		player.velocity = Vector3.ZERO
	_elev_target_idx = idx
	_elev_from_y = elevator_y
	_elev_to_y = base_pos.y + float(FLOOR_HEIGHTS[idx])
	var dist := absf(_elev_to_y - _elev_from_y)
	if dist < 0.5:
		elevator_floor_idx = idx
		return true
	_elev_duration = clampf(dist / ELEV_FAST_SPEED, 1.6, 4.5)
	_elev_elapsed = 0.0
	_flash_fade_left = 0.0
	if _flash_rect != null:
		_flash_rect.color.a = 0.0
		_flash_rect.visible = false
	elevator_state = "moving"
	_elev_riding = instant_board or (player != null and Vector2(player.global_position.x - base_pos.x, player.global_position.z - base_pos.z).length() <= CAB_R + 0.6 and absf(player.global_position.y - elevator_y) < 3.2)
	if _elev_riding and player != null:
		player.set_meta("tower_elevator_active", true)
		player.set("program_driven", true)
		player.set("automated_motion", false)
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
	_cab_door_mesh.visible = true
	_cab_door_col.disabled = false
	_toast("星穹观光梯极速启程 (%.1fs) → %s" % [_elev_duration, FLOOR_NAMES[idx]], 3.5)
	return true


func starlight_teleport_to_floor(target_idx: int) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if _teleport_active or elevator_state == "moving":
		return false
	var idx := clampi(target_idx, 0, FLOOR_HEIGHTS.size() - 1)
	var dest := base_pos + Vector3(0.0, float(FLOOR_HEIGHTS[idx]) + 0.14, 4.2)
	if idx == 0:
		dest = base_pos + Vector3(0.0, 0.14, 5.2)
	elif idx == FLOOR_HEIGHTS.size() - 1:
		dest = base_pos + Vector3(0.0, float(FLOOR_HEIGHTS[idx]) + 0.14, 4.4)
	_teleport_active = true
	_teleport_elapsed = 0.0
	_teleport_prewarmed = false
	_teleport_swapped = false
	_flash_fade_left = 0.0
	_teleport_target_idx = idx
	_teleport_dest = dest
	player.set_meta("tower_elevator_active", true)
	player.set("program_driven", true)
	player.set("automated_motion", false)
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	if _flash_rect != null:
		_flash_rect.color = Color(0.10, 0.15, 0.28, 0.0)
		_flash_rect.visible = true
	_toast("✦ 星光瞬移启动 (1.0s) → %s" % FLOOR_NAMES[idx], 1.5)
	return true


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if _is_input_blocked():
		return
	var ctx := _detect_portal_context()
	if ctx.zone == "none":
		return
	if k.keycode == KEY_E:
		if elevator_state == "moving" or _teleport_active:
			return
		_trigger_fast_ride(ctx)
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_T:
		if elevator_state == "moving" or _teleport_active:
			return
		var target := 0 if int(ctx.floor) == FLOOR_HEIGHTS.size() - 1 else FLOOR_HEIGHTS.size() - 1
		starlight_teleport_to_floor(target)
		get_viewport().set_input_as_handled()
		return
	if str(ctx.zone) in ["lobby_1f", "shaft_mid", "top_180"]:
		var key_map := {
			KEY_0: 0, KEY_KP_0: 0,
			KEY_1: 1, KEY_KP_1: 1,
			KEY_2: 2, KEY_KP_2: 2,
			KEY_3: 3, KEY_KP_3: 3,
			KEY_4: 4, KEY_KP_4: 4,
			KEY_5: 5, KEY_KP_5: 5,
			KEY_6: 5, KEY_KP_6: 5,
		}
		if key_map.has(k.keycode):
			if elevator_state == "moving" or _teleport_active:
				return
			_rehome_idle_cab(int(ctx.floor))
			ride_to_floor(int(key_map[k.keycode]), true)
			get_viewport().set_input_as_handled()
			return


func _physics_process(delta: float) -> void:
	if _beacon_pivot != null:
		_beacon_pivot.rotation.y = fmod(_beacon_pivot.rotation.y + delta * 0.28, TAU)
	for pt in _portals:
		var rp: Variant = pt.get("ring", null)
		if rp is Node3D and is_instance_valid(rp):
			(rp as Node3D).rotate_object_local(Vector3.BACK, delta * 0.85)
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)

	if _teleport_active:
		_teleport_elapsed += delta
		if player != null and is_instance_valid(player):
			if player.is_physics_processing():
				player.set_physics_process(false)
			player.velocity = Vector3.ZERO
		var a_in := clampf(_teleport_elapsed / TELEPORT_SWAP_TIME, 0.0, 1.0)
		if _flash_rect != null:
			_flash_rect.color = Color(0.11, 0.16, 0.30, a_in * 0.88)
			_flash_rect.visible = true
		if not _teleport_prewarmed and _teleport_elapsed >= TELEPORT_SWAP_TIME * 0.5:
			_teleport_prewarmed = true
			if layer != null and layer.world != null and layer.world.has_method("prepare_region"):
				layer.world.call("prepare_region", _teleport_dest, 100.0)
			if layer != null and layer.stream != null and layer.stream.has_method("update_for_position"):
				layer.stream.call("update_for_position", _teleport_dest)
		if _teleport_elapsed >= TELEPORT_SWAP_TIME:
			_teleport_active = false
			_teleport_swapped = true
			_flash_fade_left = TELEPORT_FADE_DURATION
			if _flash_rect != null:
				_flash_rect.color = Color(0.92, 0.78, 0.46, 0.78)
				_flash_rect.visible = true
			if player != null and is_instance_valid(player):
				player.remove_meta("tower_elevator_active")
				player.set("program_driven", false)
				player.set("automated_motion", false)
				player.set_physics_process(true)
				player.global_position = _teleport_dest
				player.velocity = Vector3.ZERO
				if player.has_method("reset_jump_state"):
					player.call("reset_jump_state")
				if layer != null and layer.get("safety") != null:
					layer.safety.on_post_travel(player.global_position)
			_toast("✦ 星光瞬移抵达 %s" % FLOOR_NAMES[_teleport_target_idx], 3.0)
	elif _flash_fade_left > 0.0:
		_flash_fade_left = maxf(0.0, _flash_fade_left - delta)
		if _flash_rect != null:
			var a_out := clampf(_flash_fade_left / TELEPORT_FADE_DURATION, 0.0, 1.0)
			_flash_rect.color = Color(0.92, 0.78, 0.46, a_out * 0.78)
			_flash_rect.visible = (_flash_fade_left > 0.001)

	if elevator_state == "moving":
		_elev_elapsed += delta
		var u := clampf(_elev_elapsed / maxf(0.1, _elev_duration), 0.0, 1.0)
		var s := u * u * (3.0 - 2.0 * u)
		elevator_y = lerpf(_elev_from_y, _elev_to_y, s)
		_last_cab_y = elevator_y
		_cab.position = Vector3(base_pos.x, elevator_y, base_pos.z)
		if _elev_riding and player != null:
			if player.is_physics_processing():
				player.set_physics_process(false)
			var p := player.global_position
			# Pin player Y directly onto rising/descending cab deck to prevent gravity drift during 40m/s ascent
			p.y = elevator_y + 0.08
			# Keep player centered inside glass cab during fast ascent/descent
			var off_xz := Vector2(p.x - base_pos.x, p.z - base_pos.z)
			if off_xz.length() > CAB_R - 0.85:
				off_xz = off_xz.normalized() * (CAB_R - 0.85)
				p.x = base_pos.x + off_xz.x
				p.z = base_pos.z + off_xz.y
			player.global_position = p
			player.velocity = Vector3.ZERO
		if u >= 1.0:
			elevator_state = "idle"
			elevator_floor_idx = _elev_target_idx
			var was_riding := _elev_riding
			_elev_riding = false
			if player != null:
				player.remove_meta("tower_elevator_active")
				if was_riding:
					player.set("program_driven", false)
					player.set("automated_motion", false)
					player.set("enabled", true)
					player.set_physics_process(true)
					# Exit cab cleanly onto South open stone lobby (just outside CAB_R=2.85, inside top_180_south / lobby_1f_south arch)
					player.global_position = Vector3(base_pos.x, _elev_to_y + 0.14, base_pos.z + 3.65)
					player.velocity = Vector3.ZERO
					if player.has_method("reset_jump_state"):
						player.call("reset_jump_state")
				if layer != null and layer.world != null and layer.world.has_method("prepare_region"):
					layer.world.call("prepare_region", player.global_position, 100.0)
				if layer != null and layer.stream != null and layer.stream.has_method("update_for_position"):
					layer.stream.call("update_for_position", player.global_position)
				if layer != null and layer.get("safety") != null:
					layer.safety.on_post_travel(player.global_position)
			_cab_door_mesh.visible = false
			_cab_door_col.disabled = true
			_toast("已抵达 %s" % FLOOR_NAMES[elevator_floor_idx], 3.0)

	_assist_high_deck_walk(delta)
	_update_hud()


func _key_down(code: Key) -> bool:
	return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code)


func _assist_high_deck_walk(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if elevator_state != "idle" or _teleport_active or _is_input_blocked():
		return
	var ppos := player.global_position
	if ppos.y < 178.0 or Vector2(ppos.x - base_pos.x, ppos.z - base_pos.z).length() > 26.0:
		return
	if not bool(player.get("water_edge_blocked")):
		return
	var fwd_in := float(_key_down(KEY_W) or _key_down(KEY_UP)) - float(_key_down(KEY_S) or _key_down(KEY_DOWN))
	var right_in := float(_key_down(KEY_D) or _key_down(KEY_RIGHT)) - float(_key_down(KEY_A) or _key_down(KEY_LEFT))
	var jump_now := _key_down(KEY_SPACE)
	var jump_trig := jump_now and not _assist_jump_held
	_assist_jump_held = jump_now
	if absf(fwd_in) < 0.01 and absf(right_in) < 0.01 and not jump_trig and player.is_on_floor():
		player.set("water_edge_blocked", false)
		return
	var yaw := float(player.get("yaw"))
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var wish := fwd * fwd_in + right * right_in
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	var spd := float(player.get("walk_speed")) if player.get("walk_speed") != null else 9.36
	if _key_down(KEY_SHIFT) or bool(player.get("run_latched")):
		var mult := float(player.get("run_multiplier")) if player.get("run_multiplier") != null else 2.0
		spd *= mult
	player.velocity.x = wish.x * spd
	player.velocity.z = wish.z * spd
	if player.is_on_floor():
		if jump_trig:
			player.velocity.y = 8.4
		else:
			player.velocity.y = minf(player.velocity.y, 0.0)
	else:
		player.velocity.y -= 24.0 * delta
	player.move_and_slide()
	player.set("water_edge_blocked", false)


func _toast(msg: String, sec: float = 3.0) -> void:
	_toast_text = msg
	_toast_timer = sec


func _update_hud() -> void:
	if _hud_panel == null:
		return
	if _is_input_blocked() and not _teleport_active and elevator_state != "moving":
		_hud_panel.visible = false
		return
	if _toast_timer > 0.0:
		_hud_label.text = _toast_text
		_btn_fast_ride.visible = false
		_btn_teleport.visible = false
		_floor_row.visible = false
		_hud_panel.visible = true
	else:
		var ctx := _detect_portal_context()
		var zone := str(ctx.get("zone", "none"))
		if zone != "none" and elevator_state != "moving" and not _teleport_active:
			var cur_fl := int(ctx.get("floor", 0))
			var is_top := cur_fl == FLOOR_HEIGHTS.size() - 1
			if zone == "ext_1f":
				_hud_label.text = "✦ 星光直达门 · 全景高速观光梯 (1F 广场)"
				_btn_fast_ride.text = "E · 4.5s全景直达180m"
				_btn_teleport.text = "⚡ T · 1s星光瞬移180m"
				_floor_row.visible = false
			elif is_top:
				_hud_label.text = "✦ 星光返程门 [%s]" % FLOOR_NAMES[cur_fl]
				_btn_fast_ride.text = "E · 4.5s全景直回1F"
				_btn_teleport.text = "⚡ T · 1s星光瞬回1F"
				_floor_row.visible = true
			else:
				_hud_label.text = "✦ 全景高速观光梯 [%s]" % FLOOR_NAMES[cur_fl]
				_btn_fast_ride.text = "E · 4.5s全景直达180m"
				_btn_teleport.text = "⚡ T · 1s星光瞬移180m"
				_floor_row.visible = true
			_btn_fast_ride.visible = true
			_btn_teleport.visible = true
			_hud_panel.visible = true
		else:
			_hud_panel.visible = false
	if _hud_panel.visible:
		var vp := get_viewport().get_visible_rect().size
		_hud_panel.reset_size()
		_hud_panel.position = Vector2(vp.x * 0.5 - _hud_panel.size.x * 0.5, vp.y - _hud_panel.size.y - dock_bottom_clearance)


func _is_in_tower_clear_zone(wp: Vector3) -> bool:
	if Vector2(wp.x - TOWER_XZ.x, wp.z - TOWER_XZ.y).length() < 27.5:
		return true
	if absf(wp.x - TOWER_XZ.x) < 5.5 and wp.z >= TOWER_XZ.y - 24.0 and wp.z <= TOWER_XZ.y + 53.0:
		return true
	if absf(wp.z - TOWER_XZ.y) < 5.5 and wp.x >= TOWER_XZ.x - 42.0 and wp.x <= TOWER_XZ.x + 34.0:
		return true
	return false


func _is_in_stub_clear_zone(wp: Vector3) -> bool:
	if Vector2(wp.x - TOWER_XZ.x, wp.z - TOWER_XZ.y).length() < 20.0:
		return true
	if absf(wp.x - TOWER_XZ.x) < 4.5 and wp.z >= TOWER_XZ.y - 22.0 and wp.z <= TOWER_XZ.y + 51.0:
		return true
	if absf(wp.z - TOWER_XZ.y) < 4.5 and wp.x >= TOWER_XZ.x - 40.5 and wp.x <= TOWER_XZ.x + 32.0:
		return true
	return false


func _has_cell_ancestor(n: Node) -> bool:
	var cur := n.get_parent()
	while cur != null:
		if String(cur.name).begins_with("Cell_"):
			return true
		cur = cur.get_parent()
	return false


func _clear_overlapping_foliage() -> void:
	if layer == null or layer.world == null:
		return
	for node in layer.world.find_children("*", "MultiMeshInstance3D", true, false):
		_strip_foliage_mmi(node as MultiMeshInstance3D)
	for node in layer.world.find_children("*", "StaticBody3D", true, false):
		_disable_stub_body(node as StaticBody3D)


func _on_dispatch_cell(cell: Node, _info: Dictionary) -> void:
	_scan_cell_node(cell)


func _on_node_added(node: Node) -> void:
	if layer == null or layer.world == null or not layer.world.is_ancestor_of(node):
		return
	if layer.is_ancestor_of(node):
		return
	if node is MultiMeshInstance3D:
		call_deferred("_strip_foliage_mmi", node)
	elif node is StaticBody3D:
		call_deferred("_disable_stub_body", node)
	elif String(node.name).begins_with("Cell_"):
		call_deferred("_scan_cell_node", node)


func _scan_cell_node(cell: Node) -> void:
	if not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	for node in cell.find_children("*", "MultiMeshInstance3D", true, false):
		_strip_foliage_mmi(node as MultiMeshInstance3D)
	for node in cell.find_children("*", "StaticBody3D", true, false):
		_disable_stub_body(node as StaticBody3D)


func _disable_stub_body(sb: StaticBody3D) -> void:
	if sb == null or not is_instance_valid(sb) or not sb.is_inside_tree():
		return
	if sb == _body or sb == _portal_pillar_body or sb == _cab:
		return
	if sb.has_meta("tower_stub_checked"):
		return
	sb.set_meta("tower_stub_checked", true)
	var nm := String(sb.name).to_lower()
	for pfx in ["terrain", "support_", "road", "water", "river", "sea"]:
		if nm.begins_with(pfx):
			return
	if not _has_cell_ancestor(sb):
		return
	for ch in sb.get_children():
		if not (ch is CollisionShape3D):
			continue
		var cs := ch as CollisionShape3D
		if cs.disabled or not (cs.shape is BoxShape3D):
			continue
		var bsz := (cs.shape as BoxShape3D).size
		if maxf(bsz.x, maxf(bsz.y, bsz.z)) >= 5.0:
			continue
		var wp := cs.global_position
		if not _is_in_stub_clear_zone(wp):
			continue
		var top_y := wp.y + bsz.y * 0.5
		var bot_y := wp.y - bsz.y * 0.5
		if top_y > base_pos.y + 0.05 and bot_y < base_pos.y + 3.5:
			cs.disabled = true
			_disabled_stub_cols += 1


func _strip_foliage_mmi(mmi: MultiMeshInstance3D) -> void:
	if not is_instance_valid(mmi) or not mmi.is_inside_tree() or mmi.multimesh == null:
		return
	if mmi.has_meta("tower_cleared"):
		return
	mmi.set_meta("tower_cleared", true)
	var mm := mmi.multimesh
	if mm.instance_count <= 0:
		return
	var site_clear := preload("res://scripts/renewal/site_clear.gd")
	if not mm.has_meta("_renewal_cpu_buffer") and not mm.resource_path.begins_with(site_clear.STREAM_SCENES):
		return
	var local_aabb := mm.custom_aabb if mm.custom_aabb.size != Vector3.ZERO else mmi.get_aabb()
	var c := mmi.global_transform * local_aabb.get_center()
	var ext := local_aabb.size.length() * 0.5 + 56.0
	if Vector2(c.x - TOWER_XZ.x, c.z - TOWER_XZ.y).length() > ext:
		return
	var buf := site_clear.get_valid_buffer(mm, false)
	if buf.is_empty():
		return
	var stride := site_clear.instance_stride(mm)
	var kept := PackedInt32Array()
	var gx := mmi.global_transform
	var removed := 0
	for i in range(mm.instance_count):
		var off := i * stride
		var wp := gx * Vector3(buf[off + 3], buf[off + 7], buf[off + 11])
		if _is_in_tower_clear_zone(wp):
			removed += 1
		else:
			kept.append(i)
	if removed > 0:
		_cleared_trees += removed
		site_clear.apply_mmi_edits(mmi, kept, {}, false, local_aabb)
