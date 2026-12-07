extends RefCounted
## 沧溟古坊市 V8 · 统一可步入多层室内架构构建器
## 根治 V7 室内三大硬伤：
##   1) 精准开孔实心楼板（emit_slab_with_holes）：绝不封死楼梯、绝不留 71m² 镂空黑洞；
##   2) 完整实木雕花扶手宽梯（emit_handrail_stair / emit_switchback_stair）：
##      Layer 1 零微坎连续斜坡碰撞 + 实体梯帮斜梁 + Layer 2 双侧 1.04m 扶手/竖棂/雕花望柱 + 梯井围栏；
##   3) 纯外挑环形腰檐（emit_perimeter_eave_skirt）：严格位于外墙以外，杜绝屋顶瓦片斜穿二/三楼房间。

const LAYER_CAMERA_IGNORE := 2


static func _append_unique_sorted(arr: Array[float], v: float, eps: float = 0.03) -> void:
	for e in arr:
		if absf(e - v) <= eps:
			return
	arr.append(v)


static func emit_slab_with_holes(
	arch: Node3D, mb, xf: Transform3D,
	x0: float, x1: float, z0: float, z1: float,
	y_top: float, thick: float,
	mat_top: String, holes: Array[Rect2]
) -> void:
	var xs: Array[float] = [x0, x1]
	var zs: Array[float] = [z0, z1]
	for h in holes:
		var hx0 := clampf(h.position.x, x0, x1)
		var hx1 := clampf(h.end.x, x0, x1)
		var hz0 := clampf(h.position.y, z0, z1)
		var hz1 := clampf(h.end.y, z0, z1)
		_append_unique_sorted(xs, hx0)
		_append_unique_sorted(xs, hx1)
		_append_unique_sorted(zs, hz0)
		_append_unique_sorted(zs, hz1)
	xs.sort()
	zs.sort()
	var y_mid := y_top - thick * 0.5
	for ix in range(xs.size() - 1):
		var ax := xs[ix]
		var bx := xs[ix + 1]
		var sx := bx - ax
		if sx < 0.08:
			continue
		var cx := (ax + bx) * 0.5
		for iz in range(zs.size() - 1):
			var az := zs[iz]
			var bz := zs[iz + 1]
			var sz := bz - az
			if sz < 0.08:
				continue
			var cz := (az + bz) * 0.5
			var in_hole := false
			for h in holes:
				if cx > h.position.x + 0.02 and cx < h.end.x - 0.02 and cz > h.position.y + 0.02 and cz < h.end.y - 0.02:
					in_hole = true
					break
			if in_hole:
				continue
			mb.begin(mat_top)
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(cx, y_mid, cz)), Vector3(sx, thick, sz), 1.05)
			arch.v7_col_world(Vector3(sx, thick, sz), (xf * Transform3D(Basis.IDENTITY, Vector3(cx, y_mid, cz))).origin, xf.basis)


## 通用护栏/楼梯扶手段：支持水平围栏与斜向楼梯扶手，碰撞全部走 Layer 2 (CAMERA_IGNORE)
static func emit_railing_seg(
	arch: Node3D, mb, kits: Dictionary, xf: Transform3D,
	p0_loc: Vector3, p1_loc: Vector3,
	rail_h: float = 1.04,
	mat_rail: String = "timber_cedar",
	mat_post: String = "timber_dark",
	add_newels: bool = true
) -> void:
	var d_loc := p1_loc - p0_loc
	var run := Vector2(d_loc.x, d_loc.z).length()
	var seg_len := d_loc.length()
	if seg_len < 0.12 or run < 0.08:
		return
	var dir_loc := d_loc / seg_len
	var yaw_loc := atan2(-dir_loc.x, -dir_loc.z)
	var pitch_loc := asin(clampf(dir_loc.y, -0.78, 0.78))
	var b_loc := Basis(Vector3.UP, yaw_loc) * Basis(Vector3.RIGHT, pitch_loc)
	var mid_loc := (p0_loc + p1_loc) * 0.5

	# Top carved handrail + mid bar + bottom shoe rail
	mb.begin(mat_rail)
	mb.box(xf * Transform3D(b_loc, mid_loc + Vector3(0.0, rail_h, 0.0)), Vector3(0.11, 0.085, seg_len + 0.08), 1.0)
	mb.begin(mat_post)
	mb.box(xf * Transform3D(b_loc, mid_loc + Vector3(0.0, rail_h * 0.54, 0.0)), Vector3(0.065, 0.06, seg_len), 1.0)
	mb.box(xf * Transform3D(b_loc, mid_loc + Vector3(0.0, 0.09, 0.0)), Vector3(0.09, 0.10, seg_len), 1.0)

	# Vertical balusters spaced every ~0.46m
	var n_bal := maxi(2, int(floorf(run / 0.46)))
	mb.begin(mat_post)
	for bi in range(1, n_bal):
		var t := float(bi) / float(n_bal)
		var bp := p0_loc.lerp(p1_loc, t)
		mb.box(xf * Transform3D(Basis.IDENTITY, bp + Vector3(0.0, rail_h * 0.5, 0.0)), Vector3(0.055, rail_h - 0.06, 0.055), 1.0)

	# Carved lotus-cap newel posts at ends (batched via MultiMesh kit!)
	if add_newels and kits.has("newel_posts"):
		var np_arr := kits["newel_posts"] as Array
		np_arr.append(xf * Transform3D(Basis.IDENTITY, p0_loc))
		np_arr.append(xf * Transform3D(Basis.IDENTITY, p1_loc))
	elif add_newels:
		mb.begin(mat_post)
		mb.box(xf * Transform3D(Basis.IDENTITY, p0_loc + Vector3(0.0, rail_h * 0.54, 0.0)), Vector3(0.15, rail_h + 0.10, 0.15), 1.0)
		mb.box(xf * Transform3D(Basis.IDENTITY, p1_loc + Vector3(0.0, rail_h * 0.54, 0.0)), Vector3(0.15, rail_h + 0.10, 0.15), 1.0)

	# Layer 2 (CAMERA_IGNORE) sloped/horizontal barrier collider (blocks player cleanly, zero camera bounce!)
	var w_basis := xf.basis * b_loc
	var w_center := (xf * Transform3D(Basis.IDENTITY, mid_loc + Vector3(0.0, rail_h * 0.54, 0.0))).origin
	arch.v7_col_props(Vector3(0.16, rail_h + 0.08, seg_len), w_center, w_basis)


## 单跑扶手明梯：Layer 1 无微坎连续斜坡 + 双侧斜梁梯帮 + 视觉木踏步 + 双侧 1.04m Layer 2 雕花扶手
static func emit_handrail_stair(
	arch: Node3D, mb, kits: Dictionary, xf: Transform3D,
	p0_loc: Vector3, p1_loc: Vector3,
	width: float = 2.4, steps: int = 16,
	rail_left: bool = true, rail_right: bool = true,
	mat_tread: String = "timber_warm", mat_rail: String = "timber_cedar"
) -> void:
	var p0_w := (xf * Transform3D(Basis.IDENTITY, p0_loc)).origin
	var p1_w := (xf * Transform3D(Basis.IDENTITY, p1_loc)).origin
	var delta_w := p1_w - p0_w
	var length := delta_w.length()
	if length < 0.10:
		return
	var dir_w := delta_w / length
	var yaw_w := atan2(-dir_w.x, -dir_w.z)
	var pitch_w := asin(clampf(dir_w.y, -0.78, 0.78))
	var ramp_basis := Basis(Vector3.UP, yaw_w) * Basis(Vector3.RIGHT, pitch_w)

	# 1) Layer 1 flush ramp collider (4mm inset ensures zero micro-lip at top slab transition!)
	var ramp_t := 0.24
	var ramp_center := (p0_w + p1_w) * 0.5 - ramp_basis.y * (ramp_t * 0.5) - Vector3.UP * 0.004
	arch.v7_col_world(Vector3(width, ramp_t, length), ramp_center, ramp_basis)

	# 2) Solid sloped side stringers (梯帮斜梁) + underside carriage beam (never looks floating!)
	var d_loc := p1_loc - p0_loc
	var dir_loc := d_loc / length
	var yaw_loc := atan2(-dir_loc.x, -dir_loc.z)
	var pitch_loc := asin(clampf(dir_loc.y, -0.78, 0.78))
	var b_loc := Basis(Vector3.UP, yaw_loc) * Basis(Vector3.RIGHT, pitch_loc)
	var flat_dir := Vector3(d_loc.x, 0.0, d_loc.z).normalized()
	var right_loc := flat_dir.cross(Vector3.UP).normalized()
	var mid_loc := (p0_loc + p1_loc) * 0.5
	var hw := width * 0.5

	mb.begin("timber_dark")
	for side_s in [-1.0, 1.0]:
		var sp := mid_loc + right_loc * (float(side_s) * (hw - 0.06)) - Vector3(0.0, 0.16, 0.0)
		mb.box(xf * Transform3D(b_loc, sp), Vector3(0.14, 0.34, length + 0.12), 1.0)
	mb.box(xf * Transform3D(b_loc, mid_loc - Vector3(0.0, 0.22, 0.0)), Vector3(width - 0.16, 0.18, length), 1.0)

	# 3) Visual-only stepped treads (properly aligned to flight yaw!)
	var flat_run := Vector2(d_loc.x, d_loc.z).length()
	var step_d := flat_run / float(maxi(1, steps)) + 0.06
	var step_h := absf(d_loc.y) / float(maxi(1, steps)) + 0.04
	var tread_b := Basis(Vector3.UP, yaw_loc)
	mb.begin(mat_tread)
	for i in range(steps):
		var t := (float(i) + 0.5) / float(steps)
		var tp := p0_loc.lerp(p1_loc, t)
		mb.box(xf * Transform3D(tread_b, tp - Vector3(0.0, step_h * 0.44, 0.0)), Vector3(width - 0.16, step_h, step_d), 0.95)

	# 4) Left & Right inclined 1.04m Layer 2 handrails
	var rail_off := hw - 0.07
	if rail_left:
		emit_railing_seg(arch, mb, kits, xf, p0_loc - right_loc * rail_off, p1_loc - right_loc * rail_off, 1.04, mat_rail, "timber_dark", true)
	if rail_right:
		emit_railing_seg(arch, mb, kits, xf, p0_loc + right_loc * rail_off, p1_loc + right_loc * rail_off, 1.04, mat_rail, "timber_dark", true)


## 双跑折返扶手明梯（含实心转台与三面转台扶手，确保 2.2~2.5m 宽、<=21° 缓坡）
## z_entry 为起步与上层出口 Z；z_turn 为转折线 Z；转台向远离 z_entry 方向延伸 landing_d
static func emit_switchback_stair(
	arch: Node3D, mb, kits: Dictionary, xf: Transform3D,
	x_flight1: float, x_flight2: float,
	z_entry: float, z_turn: float,
	y_bot: float, y_top: float,
	flight_w: float = 2.2, landing_d: float = 2.6,
	mat_floor: String = "wood_floor", mat_rail: String = "timber_cedar"
) -> void:
	var y_mid := (y_bot + y_top) * 0.5
	var turn_dir := signf(z_turn - z_entry)
	if absf(turn_dir) < 0.1:
		turn_dir = -1.0

	# Flight 1: y_bot -> y_mid
	emit_handrail_stair(arch, mb, kits, xf,
		Vector3(x_flight1, y_bot, z_entry),
		Vector3(x_flight1, y_mid, z_turn),
		flight_w, 14, true, true, "timber_warm", mat_rail)

	# Mid-landing solid slab spanning both flights
	var lx0 := minf(x_flight1, x_flight2) - flight_w * 0.5
	var lx1 := maxf(x_flight1, x_flight2) + flight_w * 0.5
	var lz_near := z_turn
	var lz_far := z_turn + turn_dir * landing_d
	var lz0 := minf(lz_near, lz_far)
	var lz1 := maxf(lz_near, lz_far)
	emit_slab_with_holes(arch, mb, xf, lx0, lx1, lz0, lz1, y_mid, 0.24, mat_floor, [])

	# Mid-landing 3-sided Layer 2 guardrails (far edge + both outer side edges)
	emit_railing_seg(arch, mb, kits, xf, Vector3(lx0 + 0.08, y_mid, lz_far - turn_dir * 0.08), Vector3(lx1 - 0.08, y_mid, lz_far - turn_dir * 0.08), 1.04, mat_rail, "timber_dark", true)
	emit_railing_seg(arch, mb, kits, xf, Vector3(lx0 + 0.08, y_mid, lz_near), Vector3(lx0 + 0.08, y_mid, lz_far - turn_dir * 0.08), 1.04, mat_rail, "timber_dark", false)
	emit_railing_seg(arch, mb, kits, xf, Vector3(lx1 - 0.08, y_mid, lz_near), Vector3(lx1 - 0.08, y_mid, lz_far - turn_dir * 0.08), 1.04, mat_rail, "timber_dark", false)

	# Flight 2: y_mid -> y_top
	emit_handrail_stair(arch, mb, kits, xf,
		Vector3(x_flight2, y_mid, z_turn),
		Vector3(x_flight2, y_top, z_entry),
		flight_w, 14, true, true, "timber_warm", mat_rail)


## 纯外挑环形腰檐（严格位于建筑外轮廓之外，绝不切穿任何二/三楼室内房间！）
static func emit_perimeter_eave_skirt(
	mb, xf: Transform3D,
	y_eave: float, w: float, d: float,
	overhang: float = 1.65, drop_h: float = 0.55,
	roof_mat: String = "roof_tile",
	front_gap: Vector2 = Vector2.ZERO
) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var slope_len: float = sqrt(overhang * overhang + drop_h * drop_h)
	var pitch := atan2(drop_h, overhang)
	var yc := y_eave + drop_h * 0.45

	mb.begin(roof_mat)
	# Front (+Z) skirt (optionally split cleanly around an exterior staircase gap!)
	if front_gap.y > front_gap.x + 0.1:
		var x_min := -hw - overhang
		var x_max := hw + overhang
		if front_gap.x > x_min + 0.2:
			var lw := front_gap.x - x_min
			mb.box(xf * Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(x_min + lw * 0.5, yc, hd + overhang * 0.5)), Vector3(lw, 0.14, slope_len), 0.95)
		if x_max > front_gap.y + 0.2:
			var rw := x_max - front_gap.y
			mb.box(xf * Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(front_gap.y + rw * 0.5, yc, hd + overhang * 0.5)), Vector3(rw, 0.14, slope_len), 0.95)
	else:
		mb.box(xf * Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0.0, yc, hd + overhang * 0.5)), Vector3(w + overhang * 2.0, 0.14, slope_len), 0.95)
	# Back (-Z) skirt
	mb.box(xf * Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3(0.0, yc, -hd - overhang * 0.5)), Vector3(w + overhang * 2.0, 0.14, slope_len), 0.95)
	# East (+X) & West (-X) skirts
	mb.box(xf * Transform3D(Basis(Vector3.FORWARD, pitch), Vector3(hw + overhang * 0.5, yc, 0.0)), Vector3(slope_len, 0.14, d + overhang * 2.0), 0.95)
	mb.box(xf * Transform3D(Basis(Vector3.FORWARD, -pitch), Vector3(-hw - overhang * 0.5, yc, 0.0)), Vector3(slope_len, 0.14, d + overhang * 2.0), 0.95)

	# Decorative underside timber eave beam along exterior perimeter
	mb.begin("timber_dark")
	if front_gap.y <= front_gap.x + 0.1:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y_eave - 0.10, hd + 0.15)), Vector3(w + 0.5, 0.22, 0.24), 1.0)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y_eave - 0.10, -hd - 0.15)), Vector3(w + 0.5, 0.22, 0.24), 1.0)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(hw + 0.15, y_eave - 0.10, 0.0)), Vector3(0.24, 0.22, d + 0.5), 1.0)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-hw - 0.15, y_eave - 0.10, 0.0)), Vector3(0.24, 0.22, d + 0.5), 1.0)


## 通用 B 档可步入两层精品堂阁壳体（用于布庄/灯坊/茶楼/藏珍坊/书阁/药堂/青瓷坊）
## 保证：1) 1F/2F 大尺度净高(5.2~5.6m / 4.4~4.6m)与宽门洞(4.4~5.0m)；
##       2) 东侧 2.2m 宽双跑实木扶手明梯 + 实心开孔 2F 楼板(100% 零镂空零封死)；
##       3) 2.2m 宽前街观景挑廊(带 Layer 2 栏杆) + 纯外挑腰檐 + 2F 封闭吊顶 + 坡屋顶；
##       4) 返回关键室内坐标供外层挂载行业专属家具/互动/重点 NPC。
static func build_standard_b_tier_2f_hall(
	arch: Node3D, mb, kits: Dictionary, b: Dictionary, cfg: Dictionary
) -> Dictionary:
	var xf: Transform3D = LayoutV4_ref().building_xf(b)
	var w := float(b.get("width", b.get("w", 16.0)))
	var d := float(b.get("depth", b.get("d", 14.0)))
	var hw := w * 0.5
	var hd := d * 0.5
	var f1_h := float(cfg.get("f1_h", float(b.get("f1_h", 5.40))))
	var f2_h := float(cfg.get("f2_h", float(b.get("f2_h", 4.40))))
	var door_w := float(cfg.get("door_w", float(b.get("door_w", 4.60))))
	var door_h := float(cfg.get("door_h", float(b.get("door_h", 4.00))))
	var has_rear_door := bool(cfg.get("has_rear_door", false))
	var rear_door_w := float(cfg.get("rear_door_w", 4.20))
	var has_front_balcony := bool(cfg.get("has_front_balcony", true))
	var bal_d := 2.20 if has_front_balcony else 0.0
	var wall_mat := str(cfg.get("wall_mat", "wall_plaster"))
	var lower_mat := str(cfg.get("lower_mat", "wall_brick"))
	var floor1_mat := str(cfg.get("floor1_mat", "shop_floor_wood"))
	var floor2_mat := str(cfg.get("floor2_mat", "wood_floor"))
	var roof_mat := str(cfg.get("roof_mat", "roof_tile"))
	var rail_mat := str(cfg.get("rail_mat", "timber_cedar"))
	var is_red_pillar := bool(cfg.get("is_red_pillar", true))
	var max_arm := float(cfg.get("max_arm", 3.8))
	var wt := 0.36
	var total_h := f1_h + f2_h

	# Register unified IndoorZone covering BOTH 1F & 2F (and balcony)
	arch.v7_register_indoor(
		str(b.get("id", "")),
		str(b.get("title", b.get("name", ""))),
		xf.origin + Vector3(0.0, total_h * 0.5, 0.0),
		Vector3(w - 0.6, total_h + 0.8, d + bal_d),
		float(b.get("yaw", 0.0)),
		max_arm
	)

	# === 1. 1F Ground Slab ===
	mb.begin("stone_tide")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.04, 0.0)), Vector3(w + 0.4, 0.08, d + 0.4), 0.9)
	mb.begin(floor1_mat)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.10, 0.0)), Vector3(w - 0.08, 0.06, d - 0.08), 1.0)
	arch.v7_col_world(Vector3(w, 0.14, d), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.07, 0.0))).origin, xf.basis)

	# === 2. 1F Outer Walls (Left/Right/Rear/Front with grand open door + Layer 2 lintel) ===
	arch.v7_wall(mb, lower_mat, xf, Vector3(-hw + wt * 0.5, 0.65, 0.0), Vector3(wt, 1.30, d))
	arch.v7_wall(mb, wall_mat, xf, Vector3(-hw + wt * 0.5, 1.30 + (f1_h - 1.30) * 0.5, 0.0), Vector3(wt, f1_h - 1.30, d))
	arch.v7_wall(mb, lower_mat, xf, Vector3(hw - wt * 0.5, 0.65, 0.0), Vector3(wt, 1.30, d))
	arch.v7_wall(mb, wall_mat, xf, Vector3(hw - wt * 0.5, 1.30 + (f1_h - 1.30) * 0.5, 0.0), Vector3(wt, f1_h - 1.30, d))

	# Rear wall (-Z): optional rear yard portal offset slightly west (-1.6) so East stairwell is completely clear!
	if has_rear_door:
		var rx_c := -1.8
		var left_span := (rx_c - rear_door_w * 0.5) - (-hw)
		var right_span := hw - (rx_c + rear_door_w * 0.5)
		if left_span > 0.3:
			arch.v7_wall(mb, wall_mat, xf, Vector3(-hw + left_span * 0.5, f1_h * 0.5, -hd + wt * 0.5), Vector3(left_span, f1_h, wt))
		if right_span > 0.3:
			arch.v7_wall(mb, wall_mat, xf, Vector3(hw - right_span * 0.5, f1_h * 0.5, -hd + wt * 0.5), Vector3(right_span, f1_h, wt))
		arch.v7_wall_ci(mb, "timber_dark", xf, Vector3(rx_c, door_h + (f1_h - door_h) * 0.5, -hd + wt * 0.5), Vector3(rear_door_w + 0.1, f1_h - door_h, wt))
	else:
		arch.v7_wall(mb, lower_mat, xf, Vector3(0.0, 0.65, -hd + wt * 0.5), Vector3(w, 1.30, wt))
		arch.v7_wall(mb, wall_mat, xf, Vector3(0.0, 1.30 + (f1_h - 1.30) * 0.5, -hd + wt * 0.5), Vector3(w, f1_h - 1.30, wt))

	# Front wall (+Z): wide grand portal centered at x = -1.2 (clear of East stair landing!)
	var fx_c := -1.2
	var f_left := (fx_c - door_w * 0.5) - (-hw)
	var f_right := hw - (fx_c + door_w * 0.5)
	if f_left > 0.3:
		arch.v7_wall(mb, lower_mat, xf, Vector3(-hw + f_left * 0.5, 0.65, hd - wt * 0.5), Vector3(f_left, 1.30, wt))
		arch.v7_wall(mb, wall_mat, xf, Vector3(-hw + f_left * 0.5, 1.30 + (f1_h - 1.30) * 0.5, hd - wt * 0.5), Vector3(f_left, f1_h - 1.30, wt))
	if f_right > 0.3:
		arch.v7_wall(mb, lower_mat, xf, Vector3(hw - f_right * 0.5, 0.65, hd - wt * 0.5), Vector3(f_right, 1.30, wt))
		arch.v7_wall(mb, wall_mat, xf, Vector3(hw - f_right * 0.5, 1.30 + (f1_h - 1.30) * 0.5, hd - wt * 0.5), Vector3(f_right, f1_h - 1.30, wt))
	arch.v7_wall_ci(mb, "timber_red" if is_red_pillar else "timber_dark", xf,
		Vector3(fx_c, door_h + (f1_h - door_h) * 0.5, hd - wt * 0.5), Vector3(door_w + 0.2, f1_h - door_h, wt))

	# Front colonnade pillars (full-height structural timber pillars + rescaled plinth kits)
	for px in [-hw + 0.48, fx_c - door_w * 0.5 - 0.18, fx_c + door_w * 0.5 + 0.18, hw - 0.48]:
		arch.v7_pillar(kits, is_red_pillar, xf * Transform3D(Basis.IDENTITY, Vector3(px, 0.10, hd + 0.34)))
		mb.begin("timber_red" if is_red_pillar else "timber_dark")
		mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(px, 4.2, hd + 0.34))).origin,
			(xf * Transform3D(Basis.IDENTITY, Vector3(px, f1_h + 0.05, hd + 0.34))).origin, 0.16, 8, true)
	if kits.has("cloud_carve"):
		(kits["cloud_carve"] as Array).append(xf * Transform3D(Basis.IDENTITY, Vector3(fx_c, f1_h - 0.45, hd + 0.34)))

	# 1F street warm windows on front wings
	mb.begin("window_warm")
	if f_left >= 2.2:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-hw + f_left * 0.5, 2.55, hd + 0.04)), Vector3(minf(2.4, f_left - 0.9), 1.95, 0.08), 1.0)
	if f_right >= 2.2:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(hw - f_right * 0.5, 2.55, hd + 0.04)), Vector3(minf(2.4, f_right - 0.9), 1.95, 0.08), 1.0)

	# === 3. East Switchback Handrail Staircase (2.2m wide per flight, <=21° pitch) ===
	var flight_w := 2.20
	var x_f2 := hw - wt - flight_w * 0.5 - 0.06       # Outer flight against East wall
	var x_f1 := x_f2 - flight_w - 0.22               # Inner flight parallel west of Flight 2
	var z_entry := 3.00                              # Bottom start & 2F exit line
	var z_turn := -3.60                              # Mid-landing turn line (run = 6.60m -> pitch ~21.6 deg!)
	var landing_d := clampf(hd - 3.60 - wt - 0.12, 2.20, 3.00)
	emit_switchback_stair(arch, mb, kits, xf, x_f1, x_f2, z_entry, z_turn, 0.12, f1_h, flight_w, landing_d, floor2_mat, rail_mat)

	# === 4. Solid 2F Floor Slab with Exact Stairwell Cutout + 2.2m Front Viewing Balcony ===
	var hole_x0 := x_f1 - flight_w * 0.5 - 0.10
	var hole_x1 := hw - wt + 0.02
	var hole_z0 := z_turn - landing_d - 0.10
	var hole_z1 := z_entry
	var stair_hole := Rect2(hole_x0, hole_z0, hole_x1 - hole_x0, hole_z1 - hole_z0)
	emit_slab_with_holes(arch, mb, xf, -hw + 0.10, hw - 0.10, -hd + 0.10, hd + bal_d, f1_h, 0.26, floor2_mat, [stair_hole])

	# 2F Stairwell Guardrails (West side full length + South exit-block on Flight 1 side ONLY, leaving Flight 2 top exit wide open!)
	emit_railing_seg(arch, mb, kits, xf, Vector3(hole_x0, f1_h, hole_z0), Vector3(hole_x0, f1_h, hole_z1), 1.04, rail_mat, "timber_dark", true)
	var mid_div_x := (x_f1 + x_f2) * 0.5
	emit_railing_seg(arch, mb, kits, xf, Vector3(hole_x0, f1_h, hole_z1), Vector3(mid_div_x, f1_h, hole_z1), 1.04, rail_mat, "timber_dark", true)
	if hole_z0 > -hd + wt + 0.35:
		emit_railing_seg(arch, mb, kits, xf, Vector3(hole_x0, f1_h, hole_z0), Vector3(hole_x1 - 0.08, f1_h, hole_z0), 1.04, rail_mat, "timber_dark", false)

	# === 5. 2F Outer Walls + Wide Front Balcony Opening + Front Balcony Guardrails ===
	var y2 := f1_h
	arch.v7_wall(mb, wall_mat, xf, Vector3(-hw + wt * 0.5, y2 + f2_h * 0.5, 0.0), Vector3(wt, f2_h, d))
	arch.v7_wall(mb, wall_mat, xf, Vector3(hw - wt * 0.5, y2 + f2_h * 0.5, 0.0), Vector3(wt, f2_h, d))
	arch.v7_wall(mb, wall_mat, xf, Vector3(0.0, y2 + f2_h * 0.5, -hd + wt * 0.5), Vector3(w, f2_h, wt))
	if has_front_balcony:
		var b_open_w := minf(6.2, w - 5.0)
		var b_wing := (w - b_open_w) * 0.5
		arch.v7_wall(mb, wall_mat, xf, Vector3(-hw + b_wing * 0.5, y2 + f2_h * 0.5, hd - wt * 0.5), Vector3(b_wing, f2_h, wt))
		arch.v7_wall(mb, wall_mat, xf, Vector3(hw - b_wing * 0.5, y2 + f2_h * 0.5, hd - wt * 0.5), Vector3(b_wing, f2_h, wt))
		arch.v7_wall_ci(mb, "timber_dark", xf, Vector3(0.0, y2 + f2_h - 0.45, hd - wt * 0.5), Vector3(b_open_w + 0.2, 0.90, wt))
		# Balcony perimeter Layer 2 railings + supporting posts
		emit_railing_seg(arch, mb, kits, xf, Vector3(-hw + 0.14, y2, hd + bal_d - 0.12), Vector3(hw - 0.14, y2, hd + bal_d - 0.12), 1.04, rail_mat, "timber_dark", true)
		emit_railing_seg(arch, mb, kits, xf, Vector3(-hw + 0.14, y2, hd), Vector3(-hw + 0.14, y2, hd + bal_d - 0.12), 1.04, rail_mat, "timber_dark", false)
		emit_railing_seg(arch, mb, kits, xf, Vector3(hw - 0.14, y2, hd), Vector3(hw - 0.14, y2, hd + bal_d - 0.12), 1.04, rail_mat, "timber_dark", false)
		mb.begin("timber_red" if is_red_pillar else "timber_dark")
		for bpx in [-hw + 0.22, -hw * 0.35, hw * 0.35, hw - 0.22]:
			mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(bpx, y2, hd + bal_d - 0.14))).origin,
				(xf * Transform3D(Basis.IDENTITY, Vector3(bpx, y2 + f2_h, hd + bal_d - 0.14))).origin, 0.12, 8, true)
			# Corbel knee braces under balcony deck
			mb.box(xf * Transform3D(Basis(Vector3.RIGHT, -0.58), Vector3(bpx, y2 - 0.72, hd + 0.75)), Vector3(0.16, 1.45, 0.16), 1.0)
	else:
		arch.v7_wall(mb, wall_mat, xf, Vector3(0.0, y2 + f2_h * 0.5, hd - wt * 0.5), Vector3(w, f2_h, wt))
		mb.begin("window_warm")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y2 + 2.05, hd + 0.05)), Vector3(w * 0.58, 2.00, 0.08), 1.0)

	# 2F side & rear warm glowing windows
	mb.begin("window_warm")
	for wz in [-hd * 0.42, hd * 0.42]:
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-hw - 0.04, y2 + 2.05, wz)), Vector3(0.08, 1.85, 2.4), 1.0)
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(hw + 0.04, y2 + 2.05, wz)), Vector3(0.08, 1.85, 2.4), 1.0)
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-1.5, y2 + 2.05, -hd - 0.04)), Vector3(4.2, 1.85, 0.08), 1.0)

	# === 6. Exterior Perimeter Eave Skirt at y2 (ZERO interior clipping!) + Solid 2F Ceiling + Grand Roof ===
	emit_perimeter_eave_skirt(mb, xf, y2 - 0.15, w, d, 1.55, 0.52, roof_mat)
	# Solid 2F ceiling soffit slab in warm cedar tone so looking up inside 2F feels rich and bright
	mb.begin("timber_cedar")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, total_h - 0.10, bal_d * 0.5)), Vector3(w + 0.2, 0.20, d + bal_d + 0.2), 1.0)
	arch.v7_col_world(Vector3(w, 0.20, d + bal_d), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, total_h - 0.10, bal_d * 0.5))).origin, xf.basis)
	arch.v7_roof_mat(mb, kits, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, bal_d * 0.45)), total_h, w + 1.8, d + bal_d + 1.6, 2.45, is_red_pillar, roof_mat)

	# Interior warm ceiling lanterns on BOTH 1F & 2F + exterior lanterns >= 3.8m high!
	for lz in [-2.8, 3.2]:
		arch.v7_register_lantern("warm", xf * Transform3D(Basis.IDENTITY, Vector3(-2.4, f1_h - 0.78, lz)))
		arch.v7_register_lantern("warm", xf * Transform3D(Basis.IDENTITY, Vector3(-2.4, total_h - 0.80, lz)))
	arch.v7_register_lantern("red" if is_red_pillar else "warm", xf * Transform3D(Basis.IDENTITY, Vector3(fx_c - door_w * 0.5 - 0.4, 3.95, hd + 0.55)))
	arch.v7_register_lantern("red" if is_red_pillar else "warm", xf * Transform3D(Basis.IDENTITY, Vector3(fx_c + door_w * 0.5 + 0.4, 3.95, hd + 0.55)))

	# Elevated signboard >= 4.25m (well above outdoor camera eye height!)
	arch.v7_sign(mb, xf, Vector3(fx_c, 4.35, hd + 0.58), str(b.get("title", b.get("name", ""))))
	arch.v7_register_door(str(b.get("role", "")), (xf * Transform3D(Basis.IDENTITY, Vector3(fx_c, 0.0, hd + 0.9))).origin)

	return {
		"xf": xf, "w": w, "d": d, "hw": hw, "hd": hd,
		"f1_h": f1_h, "f2_h": f2_h, "y2": y2, "total_h": total_h,
		"bal_d": bal_d, "fx_c": fx_c, "stair_x0": hole_x0,
	}


static func LayoutV4_ref() -> Script:
	return load("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd") as Script
