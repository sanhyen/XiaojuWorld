extends RefCounted
## 沧溟古坊市 V8 · 八大建筑骨架 × 十八行当图腾 × 三大新建 C 档殿堂 & B 档可步入特色专坊
## V8 重大升级：
##   1) 全面接入 InteriorBuilder（bazaar_interior_builder.gd）：精准开孔实心楼板、2.2~2.5m 双侧扶手宽梯、
##      纯外挑环形腰檐（杜绝屋顶穿切室内）与顶层封闭吊顶；
##   2) 全部 C/B 档殿堂纵向挑高放尺（C 档 5.6~6.4m / 4.6~5.0m，B 档 5.2~5.6m / 4.4~4.6m），
##      大殿室内相机臂自动放宽至 4.2~4.6m；
##   3) 所有重复室内家具/望柱/陈设走 kits MultiMesh 合批，严守同屏 Draw Call <= 330 门禁；
##   4) 修正屋脊饰物浮空、骑楼柱挡门与全部缺失材质/缺失网格。

const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")
const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")
const InteriorBuilder = preload("res://scripts/renewal/ancient_bazaar/bazaar_interior_builder.gd")

const LAYER_CAMERA_IGNORE := 2
const INDOOR_PROP_VIS := 115.0
const TOTEM_VIS := 175.0
const ARCH_ACCENT_VIS := 210.0


static func _spawn_prop_ci(arch: Node3D, mesh_name: String, xf: Transform3D, vis_range: float = INDOOR_PROP_VIS, tag: String = "") -> MeshInstance3D:
	var mi := BazaarAssetKit.spawn_mesh(arch, mesh_name, xf, vis_range, false, tag)
	if mi != null:
		mi.layers = LAYER_CAMERA_IGNORE
	return mi


static func _push_kit(kits: Dictionary, key: String, xf: Transform3D) -> void:
	if kits.has(key):
		(kits[key] as Array).append(xf)


## =====================================================================
## 一、8 种建筑体态骨架 × 18 套放大版“一店一相”无字行当图腾
## =====================================================================
static func apply_arch_style_accents(arch: Node3D, mb, kits: Dictionary, xf: Transform3D, b: Dictionary) -> void:
	var style := clampi(int(b.get("arch_style", 0)), 0, 7)
	var w := float(b.get("width", b.get("w", 10.0)))
	var d := float(b.get("depth", b.get("d", 11.0)))
	var floors := int(b.get("floors", 2))
	var f1_h := float(b.get("_actual_f1_h", float(b.get("f1_h", 4.60))))
	var f2_h := float(b.get("_actual_f2_h", float(b.get("f2_h", 3.80))))
	var f3_h := float(b.get("_actual_f3_h", float(b.get("f3_h", 3.40))))
	var hw := w * 0.5
	var hd := d * 0.5
	var role := str(b.get("role", "shop"))
	var base_curb := 0.24 if role in ["shop", "tavern_static", "tea_house_static", "harbor_workshop"] else 0.0
	var roof_y := float(b.get("_actual_roof_y", base_curb + (f1_h if floors <= 1 else (f1_h + f2_h if floors == 2 else f1_h + f2_h + f3_h))))
	var ridge_h := float(b.get("_actual_ridge_h", 1.55))
	var ridge_top := roof_y + ridge_h

	match style:
		0:
			# 0 重檐歇山大殿：主脊饰翼龙吻（精准贴脊零浮空）+ 前檐斗拱
			for sx in [-hw * 0.28, hw * 0.28]:
				BazaarAssetKit.spawn_mesh(arch, "arch_v7_ridge_xieshan",
					xf * Transform3D(Basis.IDENTITY, Vector3(sx, ridge_top + 0.02, 0.0)), ARCH_ACCENT_VIS, false, "V8Arch")
			for cx in [-hw * 0.34, hw * 0.34]:
				BazaarAssetKit.spawn_mesh(arch, "arch_v7_dougong_corbel",
					xf * Transform3D(Basis.IDENTITY, Vector3(cx, f1_h - 0.18, hd + 0.14)), ARCH_ACCENT_VIS, false, "V8Arch")
		1:
			# 1 江南马头阶梯山墙：左右山墙顶冠以分层马头防火墙（按建筑进深缩放匹配）
			var sc_d := clampf(d / 7.5, 1.15, 2.2)
			var b_l := Basis(Vector3.UP, PI * 0.5).scaled(Vector3(sc_d, 1.15, 1.0))
			var b_r := Basis(Vector3.UP, -PI * 0.5).scaled(Vector3(sc_d, 1.15, 1.0))
			BazaarAssetKit.spawn_mesh(arch, "arch_v7_matou_step",
				xf * Transform3D(b_l, Vector3(-hw + 0.16, roof_y - 0.12, 0.0)), ARCH_ACCENT_VIS, false, "V8Arch")
			BazaarAssetKit.spawn_mesh(arch, "arch_v7_matou_step",
				xf * Transform3D(b_r, Vector3(hw - 0.16, roof_y - 0.12, 0.0)), ARCH_ACCENT_VIS, false, "V8Arch")
		2:
			# 2 闽南燕尾红砖曲脊：上翘红砖燕尾脊 + 青砖叠檐（精准贴脊）
			BazaarAssetKit.spawn_mesh(arch, "arch_v7_yanshan_ridge",
				xf * Transform3D(Basis.IDENTITY.scaled(Vector3(clampf(w / 8.5, 1.05, 1.8), 1.12, 1.0)), Vector3(0.0, ridge_top + 0.02, 0.0)),
				ARCH_ACCENT_VIS, false, "V8Arch")
			mb.begin("roof_brick_eave")
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h + 0.14, hd + 0.62)), Vector3(w + 0.9, 0.18, 1.25))
		3:
			# 3 滨海骑楼柱廊拱门：5.6m 宽阔跨度拱券柱廊（立柱外退至 ±2.42m 绝不挡门！）
			if w >= 9.5:
				BazaarAssetKit.spawn_mesh(arch, "arch_v7_qilou_arch",
					xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, hd + 1.05)), ARCH_ACCENT_VIS, false, "V8Arch")
				arch.v7_wall_ci(mb, "stone_dark", xf, Vector3(-2.42, 2.05, hd + 1.05), Vector3(0.50, 4.10, 0.50))
				arch.v7_wall_ci(mb, "stone_dark", xf, Vector3(2.42, 2.05, hd + 1.05), Vector3(0.50, 4.10, 0.50))
		4:
			# 4 彩绘悬挑戏台轩：前檐悬雕彩绘枋梁与莲瓣垂柱
			_spawn_prop_ci(arch, "arch_v7_stage_beam",
				xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h - 0.35, hd + 0.72)), ARCH_ACCENT_VIS, "V8Arch")
			for cx in [-hw * 0.35, 0.0, hw * 0.35]:
				BazaarAssetKit.spawn_mesh(arch, "arch_v7_dougong_corbel",
					xf * Transform3D(Basis.IDENTITY, Vector3(cx, f1_h - 0.10, hd + 0.38)), ARCH_ACCENT_VIS, false, "V8Arch")
		5:
			# 5 竹棚手艺坊：两侧曲竹格栅屏 + 抬高至 3.90m 透气竹编挑棚（绝不遮室外相机）
			for sx in [-hw * 0.38, hw * 0.38]:
				BazaarAssetKit.spawn_mesh(arch, "arch_v7_bamboo_screen",
					xf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.0, hd + 0.32)), ARCH_ACCENT_VIS, false, "V8Arch")
			mb.begin("bamboo_green")
			mb.box(xf * Transform3D(Basis(Vector3.RIGHT, 0.20), Vector3(0.0, 3.92, hd + 1.15)), Vector3(w * 0.82, 0.12, 2.05))
		6:
			# 6 错落悬挑二层阁（斗拱 + 挂布悬旗）
			for cx in [-hw * 0.32, hw * 0.32]:
				BazaarAssetKit.spawn_mesh(arch, "arch_v7_dougong_corbel",
					xf * Transform3D(Basis.IDENTITY, Vector3(cx, f1_h - 0.18, hd + 0.22)), ARCH_ACCENT_VIS, false, "V8Arch")
			mb.begin("timber_warm")
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-hw * 0.38, f1_h + 0.55, hd + 0.85)), Vector3(0.14, 0.14, 1.55))
			mb.begin("cloth_indigo" if int(b.get("trade_totem", 0)) % 2 == 1 else "cloth_crimson")
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-hw * 0.38, f1_h - 0.45, hd + 1.50)), Vector3(0.08, 1.95, 0.82))
		7:
			# 7 八角宝顶 / 重栱行会大坊：屋顶正中立鎏金宝顶（精准贴脊零浮空）+ 三朵重栱
			BazaarAssetKit.spawn_mesh(arch, "arch_v7_octagonal_finial",
				xf * Transform3D(Basis.IDENTITY, Vector3(0.0, ridge_top + 0.02, 0.0)), ARCH_ACCENT_VIS, false, "V8Arch")
			for cx in [-hw * 0.30, 0.0, hw * 0.30]:
				BazaarAssetKit.spawn_mesh(arch, "arch_v7_dougong_corbel",
					xf * Transform3D(Basis.IDENTITY, Vector3(cx, f1_h - 0.12, hd + 0.24)), ARCH_ACCENT_VIS, false, "V8Arch")


static func spawn_trade_totem(arch: Node3D, xf: Transform3D, b: Dictionary) -> void:
	var idx := clampi(int(b.get("trade_totem", 0)), 0, 17)
	var w := float(b.get("width", b.get("w", 10.0)))
	var d := float(b.get("depth", b.get("d", 11.0)))
	var door_w := float(b.get("door_w", 3.6))
	var hw := w * 0.5
	var hd := d * 0.5
	var mesh_name := "totem_%02d" % idx
	var side_sign := 1.0 if (hash(str(b.get("id", ""))) % 2 == 0) else -1.0
	var sx := clampf(hw - 1.15, door_w * 0.5 + 1.35, maxf(hw - 0.75, door_w * 0.5 + 1.45)) * side_sign
	var totem_xf := xf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.0, hd + 1.55))
	BazaarAssetKit.spawn_mesh(arch, mesh_name, totem_xf, TOTEM_VIS, false, "TradeTotem")
	arch.v7_col_props(Vector3(1.55, 1.9, 1.15), (totem_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.95, 0.0))).origin, xf.basis)
	if idx in [0, 1, 2]:
		arch.v7_register_steamer((totem_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.35, 0.0))).origin)


## =====================================================================
## 二、五大可步入旗舰 C/B 档殿堂群（V8 全楼层推翻精装 + 扶手宽梯 + 无穿切腰檐）
## =====================================================================
static func build_food_hall_v7(arch: Node3D, mb, kits: Dictionary, b: Dictionary) -> void:
	# 【旗舰 C ①】百味潮汐大食坊 (-195, 1.75, 308), 36m × 28m, F1=6.0m / F2=4.8m
	# 1F 8 座抬高明档 + 中庭堂食大桌 + 宋大厨；对称 2.5m 宽双侧实木扶手宏阔直梯通 2F 观港食廊（精准开孔零遮挡！）
	var xf := LayoutV4.building_xf(b)
	var w := float(b.get("width", 36.0))
	var d := float(b.get("depth", 28.0))
	var hw := w * 0.5   # 18.0
	var hd := d * 0.5   # 14.0
	var f1_h := 6.00
	var f2_h := 4.80
	var y2 := f1_h
	var total_h := f1_h + f2_h
	var wt := 0.38

	arch.v7_register_indoor(str(b.get("id", "BZ_057")), str(b.get("title", "百味潮汐大食坊")),
		xf.origin + Vector3(0.0, total_h * 0.5, 0.0), Vector3(w - 0.8, total_h + 1.0, d - 0.8), float(b.get("yaw", 0.0)), 4.6)

	# 1F 全青石铺装
	mb.begin("stone_slab")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.06, 0.0)), Vector3(w, 0.12, d), 1.4)
	arch.v7_col_world(Vector3(w, 0.14, d), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.07, 0.0))).origin, xf.basis)

	# 东西外墙（各开 5.0m × 4.4m 宽阔大门）
	for sx_v in [-1.0, 1.0]:
		var sx := float(sx_v)
		var wx := sx * (hw - wt * 0.5)
		arch.v7_wall(mb, "wall_qingzhuan", xf, Vector3(wx, f1_h * 0.5, -8.25), Vector3(wt, f1_h, 11.5))
		arch.v7_wall(mb, "wall_qingzhuan", xf, Vector3(wx, f1_h * 0.5, 8.25), Vector3(wt, f1_h, 11.5))
		arch.v7_wall_ci(mb, "timber_dark", xf, Vector3(wx, 4.40 + (f1_h - 4.40) * 0.5, 0.0), Vector3(wt, f1_h - 4.40, 5.1))

	# 南北主立面（各开 5.6m × 4.4m 宏阔主门 + 暖杏夯土墙 + 全通高朱柱）
	for sz_v in [-1.0, 1.0]:
		var sz := float(sz_v)
		var wz := sz * (hd - wt * 0.5)
		arch.v7_wall(mb, "wall_brick", xf, Vector3(-10.4, 0.65, wz), Vector3(15.2, 1.30, wt))
		arch.v7_wall(mb, "wall_brick", xf, Vector3(10.4, 0.65, wz), Vector3(15.2, 1.30, wt))
		arch.v7_wall(mb, "wall_plaster_warm", xf, Vector3(-10.4, 1.30 + (f1_h - 1.30) * 0.5, wz), Vector3(15.2, f1_h - 1.30, wt))
		arch.v7_wall(mb, "wall_plaster_warm", xf, Vector3(10.4, 1.30 + (f1_h - 1.30) * 0.5, wz), Vector3(15.2, f1_h - 1.30, wt))
		arch.v7_wall_ci(mb, "timber_red", xf, Vector3(0.0, 4.40 + (f1_h - 4.40) * 0.5, wz), Vector3(5.7, f1_h - 4.40, wt))
		for px in [-hw + 1.0, -5.8, -2.9, 2.9, 5.8, hw - 1.0]:
			arch.v7_pillar(kits, absf(px) < 6.0, xf * Transform3D(Basis.IDENTITY, Vector3(px, 0.08, sz * (hd + 0.34))))
			mb.begin("timber_red" if absf(px) < 6.0 else "timber_dark")
			mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(px, 4.2, sz * (hd + 0.34)))).origin,
				(xf * Transform3D(Basis.IDENTITY, Vector3(px, f1_h + 0.05, sz * (hd + 0.34)))).origin, 0.18, 8, true)

	# 巨型竹蒸笼皇冠 + 抬高店招
	BazaarAssetKit.spawn_mesh(arch, "prop_steamer_crown",
		xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h + 0.50, -hd - 0.45)), 240.0, false, "FoodHallCrown")
	arch.v7_register_steamer((xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h + 2.35, -hd - 0.45))).origin)
	arch.v7_sign(mb, xf, Vector3(0.0, 4.65, -hd - 0.60), "百味潮汐大食坊")
	arch.v7_sign(mb, xf, Vector3(0.0, 4.65, hd + 0.60), "百味潮汐 · 渔港食廊")

	# 1F 环绕式 8 座明档（靠东西墙 X=±15.2，棚檐抬高至 3.65m 绝不压头，中间留出宽敞堂食与宏阔楼梯！）
	var stall_idx := 0
	for sx_v in [-1.0, 1.0]:
		var sx := float(sx_v)
		var cx := sx * 15.2
		for sz_off in [-9.6, -4.6, 4.6, 9.6]:
			mb.begin("timber_warm")
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(cx, 0.50, sz_off)), Vector3(2.4, 1.00, 3.6))
			arch.v7_col_props(Vector3(2.5, 1.02, 3.7), (xf * Transform3D(Basis.IDENTITY, Vector3(cx, 0.51, sz_off))).origin, xf.basis)
			arch.v7_wall_ci(mb, "cloth_ochre" if stall_idx % 2 == 0 else "cloth_crimson",
				xf, Vector3(cx - sx * 0.45, 3.65, sz_off), Vector3(2.6, 0.36, 3.8))
			arch.v7_register_lantern("warm", xf * Transform3D(Basis.IDENTITY, Vector3(cx - sx * 1.15, 3.35, sz_off)))
			arch.v7_register_steamer((xf * Transform3D(Basis.IDENTITY, Vector3(cx, 1.35, sz_off))).origin)
			stall_idx += 1

	# 1F 中庭 6 组精致茶食大桌（MultiMesh 合批 + 长凳 + 坐席）
	for tx in [-5.8, 0.0, 5.8]:
		for tz in [-4.2, 4.2]:
			_push_kit(kits, "tea_tables", xf * Transform3D(Basis.IDENTITY, Vector3(tx, 0.12, tz)))
			arch.v7_col_props(Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(tx, 0.54, tz))).origin, xf.basis)
			mb.begin("timber_warm")
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(tx - 1.32, 0.34, tz)), Vector3(0.46, 0.48, 0.96))
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(tx + 1.32, 0.34, tz)), Vector3(0.46, 0.48, 0.96))
			var sp := (xf * Transform3D(Basis.IDENTITY, Vector3(tx - 1.32, 0.56, tz))).origin
			arch.v7_register_seat("FD_%d_%d" % [int(tx), int(tz)], "百味潮汐堂食席", sp, float(b.get("yaw", 0.0)) + PI * 0.5)

	# 2F 回字形观港食廊：精准开孔楼板（中庭挑空 + 东西对称双直梯井，零封死、零镂空！）
	var holes: Array[Rect2] = [
		Rect2(-9.0, -7.8, 18.0, 15.6),       # 中央挑空大中庭
		Rect2(-12.2, -9.0, 3.0, 16.8),       # 西梯井（X∈[-12.2..-9.2], Z∈[-9.0..+7.8]）
		Rect2(9.2, -9.0, 3.0, 16.8),         # 东梯井（X∈[+9.2..+12.2], Z∈[-9.0..+7.8]）
	]
	InteriorBuilder.emit_slab_with_holes(arch, mb, xf, -hw + 0.12, hw - 0.12, -hd + 0.12, hd - 0.12, y2, 0.28, "wood_floor", holes)

	# 对称双侧 2.5m 宽实木扶手宏阔直梯（run=16.2m, rise=5.88m -> 19.9° 极缓坡直上 2F 北廊 Z=-9.0！）
	for sx_s in [-1.0, 1.0]:
		var sx := float(sx_s)
		var st_x := sx * 10.7
		InteriorBuilder.emit_handrail_stair(arch, mb, kits, xf,
			Vector3(st_x, 0.12, 7.2), Vector3(st_x, y2, -9.0), 2.50, 22, true, true, "timber_warm", "timber_cedar")
		# 梯井外侧防护栏（X=±12.2, Z∈[-9.0..+7.8]）与南端封口栏（Z=+7.8），北端 Z=-9.0 敞开出梯！
		InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(sx * 12.2, y2, -9.0), Vector3(sx * 12.2, y2, 7.8), 1.04, "timber_cedar", "timber_dark", true)
		InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(sx * 9.2, y2, 7.8), Vector3(sx * 12.2, y2, 7.8), 1.04, "timber_cedar", "timber_dark", false)

	# 2F 中央挑空四边实木护栏 (Layer 2)
	InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(-9.0, y2, -7.8), Vector3(9.0, y2, -7.8), 1.04, "timber_red", "timber_dark", true)
	InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(-9.0, y2, 7.8), Vector3(9.0, y2, 7.8), 1.04, "timber_red", "timber_dark", true)
	InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(-9.0, y2, -7.8), Vector3(-9.0, y2, 7.8), 1.04, "timber_red", "timber_dark", false)
	InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(9.0, y2, -7.8), Vector3(9.0, y2, 7.8), 1.04, "timber_red", "timber_dark", false)

	# 2F「观港食廊」全精装家具：南北各 4 组茶食雅席 + 雕花屏风 + 彩灯架 + 暖灯
	for bz_z in [-11.4, 10.8]:
		for bz_x in [-7.2, -2.4, 2.4, 7.2]:
			_push_kit(kits, "tea_tables", xf * Transform3D(Basis.IDENTITY, Vector3(bz_x, y2, bz_z)))
			arch.v7_col_props(Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(bz_x, y2 + 0.42, bz_z))).origin, xf.basis)
			mb.begin("timber_warm")
			mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(bz_x, y2 + 0.24, bz_z + (1.05 if bz_z < 0.0 else -1.05))), Vector3(1.15, 0.46, 0.46))
			if absf(bz_x) <= 7.5 and bz_z > 0.0:
				arch.v7_register_seat("FD2_%d" % int(bz_x), "大食坊二层观港食廊",
					(xf * Transform3D(Basis.IDENTITY, Vector3(bz_x, y2 + 0.48, bz_z - 1.05))).origin, float(b.get("yaw", 0.0)))
	for sx_sc in [-14.8, 14.8]:
		_push_kit(kits, "screens", xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(sx_sc, y2, 0.0)))
		_push_kit(kits, "lantern_racks", xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(sx_sc, y2, -6.2)))
		_push_kit(kits, "lantern_racks", xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(sx_sc, y2, 6.2)))
		arch.v7_register_lantern("warm", xf * Transform3D(Basis.IDENTITY, Vector3(sx_sc, total_h - 0.85, 0.0)))
	for lx2 in [-6.0, 0.0, 6.0]:
		arch.v7_register_lantern("red", xf * Transform3D(Basis.IDENTITY, Vector3(lx2, total_h - 0.85, -10.5)))
		arch.v7_register_lantern("red", xf * Transform3D(Basis.IDENTITY, Vector3(lx2, total_h - 0.85, 10.5)))

	# 2F 外墙窗 + 纯外挑腰檐（绝不穿切 2F 室内！）+ 顶层吊顶 + 暖陶大屋顶
	for sx in [-1.0, 1.0]:
		arch.v7_wall(mb, "wall_plaster_warm", xf, Vector3(sx * (hw - wt * 0.5), y2 + f2_h * 0.5, 0.0), Vector3(wt, f2_h, d))
		mb.begin("window_warm")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(sx * (hw + 0.05), y2 + 2.25, 0.0)), Vector3(0.08, 2.2, 12.0), 1.0)
	for sz in [-1.0, 1.0]:
		arch.v7_wall(mb, "wall_plaster_warm", xf, Vector3(0.0, y2 + f2_h * 0.5, sz * (hd - wt * 0.5)), Vector3(w, f2_h, wt))
		mb.begin("window_warm")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y2 + 2.25, sz * (hd + 0.05))), Vector3(18.0, 2.2, 0.08), 1.0)

	InteriorBuilder.emit_perimeter_eave_skirt(mb, xf, y2 - 0.12, w, d, 1.85, 0.58, "roof_tile_warm_clay")
	mb.begin("timber_cedar")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, total_h - 0.12, 0.0)), Vector3(w + 0.2, 0.24, d + 0.2), 1.0)
	arch.v7_col_world(Vector3(w, 0.24, d), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, total_h - 0.12, 0.0))).origin, xf.basis)
	arch.v7_roof_mat(mb, kits, xf, total_h, w + 2.0, d + 2.0, 3.1, true, "roof_tile_warm_clay")

	# 南侧渔船靠岸卸鲜秤鱼场景
	var quay_y := LayoutV4.DECK_Y_LOWER
	mb.begin("timber_dark")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-200.0, quay_y + 1.20, 333.5)), Vector3(0.16, 2.4, 0.16))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-192.0, quay_y + 1.20, 333.5)), Vector3(0.16, 2.4, 0.16))
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-196.0, quay_y + 2.40, 333.5)), Vector3(8.4, 0.14, 0.16))
	BazaarAssetKit.spawn_mesh(arch, "totem_04", Transform3D(Basis.IDENTITY, Vector3(-189.0, quay_y, 332.5)), TOTEM_VIS, false, "FoodQuayFish")
	arch.v7_register_door("food_hall_v7", (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -hd - 1.5))).origin)


static func build_cargo_office_v7(arch: Node3D, mb, kits: Dictionary, b: Dictionary) -> void:
	# 市舶司货栈亭 (-158, 1.75, 304), 14m × 14m, F1=5.2m 通高朱柱（彻底消除屋顶悬空与白板！）
	var xf := LayoutV4.building_xf(b)
	var w := float(b.get("width", 14.0))
	var d := float(b.get("depth", 14.0))
	var f1_h := 5.20
	var hw := w * 0.5
	var hd := d * 0.5
	arch.v7_register_indoor(str(b.get("id", "BZ_049")), str(b.get("title", "市舶司货栈亭")),
		xf.origin + Vector3(0.0, 2.6, 0.0), Vector3(w - 0.8, 5.4, d - 0.8), float(b.get("yaw", 0.0)), 4.0)
	mb.begin("stone_slab")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.06, 0.0)), Vector3(w, 0.12, d), 1.2)
	arch.v7_col_world(Vector3(w, 0.14, d), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.07, 0.0))).origin, xf.basis)

	for sx in [-hw + 1.0, hw - 1.0]:
		for sz in [-hd + 1.0, -2.2, 2.2, hd - 1.0]:
			arch.v7_pillar(kits, true, xf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.10, sz)))
			mb.begin("timber_red")
			mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(sx, 4.1, sz))).origin,
				(xf * Transform3D(Basis.IDENTITY, Vector3(sx, f1_h + 0.06, sz))).origin, 0.17, 8, true)

	# 围矮青砖墙 + 市舶司公案 + 雕花海图屏风 + 实体木货箱（prop_cargo_crates 已补齐！）
	arch.v7_wall(mb, "wall_qingzhuan", xf, Vector3(-3.8, 0.56, -hd + 0.35), Vector3(5.6, 1.12, 0.32))
	arch.v7_wall(mb, "wall_qingzhuan", xf, Vector3(3.8, 0.56, -hd + 0.35), Vector3(5.6, 1.12, 0.32))
	mb.begin("timber_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-2.4, 0.50, -2.2)), Vector3(3.2, 1.00, 1.05))
	arch.v7_col_props(Vector3(3.3, 1.02, 1.12), (xf * Transform3D(Basis.IDENTITY, Vector3(-2.4, 0.50, -2.2))).origin, xf.basis)
	_push_kit(kits, "screens", xf * Transform3D(Basis.IDENTITY, Vector3(-2.4, 0.12, -4.4)))
	_push_kit(kits, "incense_stands", xf * Transform3D(Basis.IDENTITY, Vector3(0.4, 0.12, -4.2)))

	for p in [Vector3(4.2, 0.12, -3.5), Vector3(4.2, 0.12, 3.2), Vector3(-4.2, 0.12, 3.5)]:
		_push_kit(kits, "cargo_crates", xf * Transform3D(Basis.IDENTITY, p))
		arch.v7_col_props(Vector3(1.9, 1.35, 1.3), (xf * Transform3D(Basis.IDENTITY, p + Vector3(0, 0.68, 0))).origin, xf.basis)

	arch.v7_register_lantern("red", xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h - 0.85, 0.0)))
	mb.begin("timber_dark")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h - 0.08, 0.0)), Vector3(w + 0.4, 0.18, d + 0.4), 1.0)
	arch.v7_roof_mat(mb, kits, xf, f1_h, w + 2.0, d + 2.0, 2.50, true, "roof_tile")
	arch.v7_sign(mb, xf, Vector3(0.0, 4.35, hd + 0.58), "市舶司货栈")
	arch.v7_register_door("cargo_office", (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, hd + 1.2))).origin)


static func build_water_theater_v7(arch: Node3D, mb, kits: Dictionary, b: Dictionary) -> void:
	# 【旗舰 C ②】月照水上大戏苑 (-150, 1.75, 428), 38m × 30m, F1=6.4m / F2=5.0m
	# 后台东西对称 2.4m 宽双跑扶手明梯直登 2F 贵宾看厢（精准开孔零遮挡 + 纯外挑腰檐 + 琉璃翠瓦大顶！）
	var xf := LayoutV4.building_xf(b)
	var w := float(b.get("width", 38.0))
	var d := float(b.get("depth", 30.0))
	var hw := w * 0.5   # 19.0
	var hd := d * 0.5   # 15.0
	var f1_h := 6.40
	var f2_h := 5.00
	var y2 := f1_h
	var total_h := f1_h + f2_h

	arch.v7_register_indoor(str(b.get("id", "BZ_058")), str(b.get("title", "月照水上大戏苑")),
		xf.origin + Vector3(0.0, total_h * 0.5, 0.0), Vector3(w - 1.0, total_h + 1.0, d - 1.0), 0.0, 4.6)

	# 1F 主戏台地坪与 0.44m 演武台（零立柱遮挡）
	mb.begin("wood_floor")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.08, 0.0)), Vector3(w, 0.16, d), 1.6)
	arch.v7_col_world(Vector3(w, 0.16, d), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.08, 0.0))).origin, xf.basis)
	mb.begin("timber_red")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.28, 6.0)), Vector3(24.0, 0.44, 15.5), 1.4)
	arch.v7_col_world(Vector3(24.0, 0.44, 15.5), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.28, 6.0))).origin, xf.basis)
	InteriorBuilder.emit_handrail_stair(arch, mb, kits, xf, Vector3(-13.8, 0.16, 6.0), Vector3(-11.8, 0.50, 6.0), 3.6, 3, false, false, "timber_warm", "timber_red")
	InteriorBuilder.emit_handrail_stair(arch, mb, kits, xf, Vector3(13.8, 0.16, 6.0), Vector3(11.8, 0.50, 6.0), 3.6, 3, false, false, "timber_warm", "timber_red")

	# 后台金漆松月大屏风 (Layer 2)
	arch.v7_wall_ci(mb, "wall_plaster", xf, Vector3(0.0, 3.20, -4.0), Vector3(16.0, 5.40, 0.36))
	mb.begin("cloth_ochre")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.20, -3.78)), Vector3(13.8, 4.50, 0.08))
	arch.v7_wall_ci(mb, "timber_bamboo_jade", xf, Vector3(-5.2, 3.10, -3.72), Vector3(1.2, 4.0, 0.10))
	arch.v7_wall_ci(mb, "timber_bamboo_jade", xf, Vector3(5.2, 3.10, -3.72), Vector3(1.2, 4.0, 0.10))

	# 1F 外墙与北门 (6.4m × 4.6m)
	for sx in [-1.0, 1.0]:
		arch.v7_wall(mb, "wall_qingzhuan", xf, Vector3(sx * (hw - 0.35), f1_h * 0.5, -5.5), Vector3(0.45, f1_h, 19.0))
	arch.v7_wall(mb, "wall_plaster", xf, Vector3(-12.6, f1_h * 0.5, -hd + 0.35), Vector3(12.8, f1_h, 0.40))
	arch.v7_wall(mb, "wall_plaster", xf, Vector3(12.6, f1_h * 0.5, -hd + 0.35), Vector3(12.8, f1_h, 0.40))
	arch.v7_wall_ci(mb, "timber_red", xf, Vector3(0.0, 4.60 + (f1_h - 4.60) * 0.5, -hd + 0.35), Vector3(6.5, f1_h - 4.60, 0.40))

	# 全通高朱漆龙柱（台前 18m 零遮挡）
	for px in [-15.8, -9.8, 9.8, 15.8]:
		for pz in [-4.5, 13.6]:
			if absf(px) < 12.0 and pz > 0.0:
				continue
			arch.v7_pillar(kits, true, xf * Transform3D(Basis.IDENTITY, Vector3(px, 0.14, pz)))
			mb.begin("timber_red")
			mb.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(px, 4.2, pz))).origin,
				(xf * Transform3D(Basis.IDENTITY, Vector3(px, total_h, pz))).origin, 0.20, 8, true)

	for bx in [-6.2, 0.0, 6.2]:
		_spawn_prop_ci(arch, "arch_v7_stage_beam", xf * Transform3D(Basis.IDENTITY, Vector3(bx, f1_h - 0.35, 13.2)), ARCH_ACCENT_VIS, "MoonStageBeam")
		arch.v7_register_lantern("red", xf * Transform3D(Basis.IDENTITY, Vector3(bx, f1_h - 0.90, 13.4)))

	# 2F「月照贵宾看厢」：精准开孔 U 形楼板 + 东西双跑扶手明梯（100% 畅通直达！）
	var holes: Array[Rect2] = [
		Rect2(-11.4, -3.6, 22.8, 18.2),      # 正台挑空大井
		Rect2(-18.4, -14.4, 5.6, 10.8),      # 西后台双跑梯井（出口在 Z=-3.6 畅通上西翼看厢！）
		Rect2(12.8, -14.4, 5.6, 10.8),       # 东后台双跑梯井（出口在 Z=-3.6 畅通上东翼看厢！）
	]
	InteriorBuilder.emit_slab_with_holes(arch, mb, xf, -hw + 0.40, hw - 0.40, -hd + 0.40, hd - 1.20, y2, 0.28, "wood_floor", holes)

	for side_s in [-1.0, 1.0]:
		var s := float(side_s)
		var x_in := s * 14.1
		var x_out := s * 16.9
		# Flight 1: Z=-3.6 -> Z=-11.6 (run=8.0m, rise=3.12m, pitch=21.3 deg!), Mid-landing Z∈[-14.2..-11.6], Flight 2: Z=-11.6 -> Z=-3.6 (y2)
		InteriorBuilder.emit_switchback_stair(arch, mb, kits, xf, x_in, x_out, -3.6, -11.6, 0.16, y2, 2.40, 2.60, "wood_floor", "timber_red")
		# 梯井内侧长栏（|X|=12.8）+ Flight 1 出口挡栏（Z=-3.6, |X|∈[12.8..15.5]），Flight 2 出口 |X|∈[15.5..18.4] 畅开！
		InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(s * 12.8, y2, -14.2), Vector3(s * 12.8, y2, -3.6), 1.04, "timber_red", "timber_dark", true)
		InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(s * 12.8, y2, -3.6), Vector3(s * 15.5, y2, -3.6), 1.04, "timber_red", "timber_dark", true)
		# 2F 东西翼看戏护栏（|X|=11.4, Z∈[-3.6..+13.6]）+ 翼端南护栏
		InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(s * 11.4, y2, -3.6), Vector3(s * 11.4, y2, 13.6), 1.04, "timber_red", "timber_dark", true)
		InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(s * 11.4, y2, 13.6), Vector3(s * 18.4, y2, 13.6), 1.04, "timber_red", "timber_dark", false)
		InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(s * 18.4, y2, -3.6), Vector3(s * 18.4, y2, 13.6), 1.04, "timber_red", "timber_dark", false)

	# 2F 中北包厢正对戏台栏杆
	InteriorBuilder.emit_railing_seg(arch, mb, kits, xf, Vector3(-11.4, y2, -3.6), Vector3(11.4, y2, -3.6), 1.04, "timber_red", "timber_dark", true)

	# 2F 贵宾看厢全精装（8 组茶酒雅桌 + 屏风 + 彩灯架 + 8 处 2F 赏戏坐席！）
	for wz in [1.0, 7.2]:
		for side_s in [-1.0, 1.0]:
			var s := float(side_s)
			_push_kit(kits, "tea_tables", xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * 14.6, y2, wz)))
			arch.v7_col_props(Vector3(1.24, 0.86, 1.68), (xf * Transform3D(Basis.IDENTITY, Vector3(s * 14.6, y2 + 0.42, wz))).origin, xf.basis)
			arch.v7_register_seat("MOON_2F_%s_%d" % ["W" if s < 0.0 else "E", int(wz)], "月照戏苑二层贵宾厢",
				(xf * Transform3D(Basis.IDENTITY, Vector3(s * 13.1, y2 + 0.48, wz))).origin, -s * PI * 0.5)
	for nx in [-6.8, 0.0, 6.8]:
		_push_kit(kits, "tea_tables", xf * Transform3D(Basis.IDENTITY, Vector3(nx, y2, -7.8)))
		arch.v7_col_props(Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(nx, y2 + 0.42, -7.8))).origin, xf.basis)
		arch.v7_register_seat("MOON_2F_N_%d" % int(nx), "月照戏苑二层正厢座",
			(xf * Transform3D(Basis.IDENTITY, Vector3(nx, y2 + 0.48, -6.4))).origin, PI)
	_push_kit(kits, "screens", xf * Transform3D(Basis.IDENTITY, Vector3(-6.8, y2, -11.4)))
	_push_kit(kits, "screens", xf * Transform3D(Basis.IDENTITY, Vector3(6.8, y2, -11.4)))
	_push_kit(kits, "lantern_racks", xf * Transform3D(Basis.IDENTITY, Vector3(-10.2, y2, -11.2)))
	_push_kit(kits, "lantern_racks", xf * Transform3D(Basis.IDENTITY, Vector3(10.2, y2, -11.2)))
	for lx in [-14.6, 0.0, 14.6]:
		arch.v7_register_lantern("red", xf * Transform3D(Basis.IDENTITY, Vector3(lx, total_h - 0.90, -8.0)))
	arch.v7_register_lantern("red", xf * Transform3D(Basis.IDENTITY, Vector3(-14.6, total_h - 0.90, 6.0)))
	arch.v7_register_lantern("red", xf * Transform3D(Basis.IDENTITY, Vector3(14.6, total_h - 0.90, 6.0)))

	# 2F 外墙 + 纯外挑腰檐（绝不切入 2F！）+ 顶层吊顶 + 翠绿琉璃瓦重檐大顶
	arch.v7_wall(mb, "wall_plaster", xf, Vector3(0.0, y2 + f2_h * 0.5, -hd + 0.35), Vector3(w, f2_h, 0.40))
	for sx in [-1.0, 1.0]:
		arch.v7_wall(mb, "wall_timber_board", xf, Vector3(sx * (hw - 0.35), y2 + f2_h * 0.5, -5.5), Vector3(0.42, f2_h, 19.0))
	InteriorBuilder.emit_perimeter_eave_skirt(mb, xf, y2 - 0.12, w, d, 2.00, 0.62, "roof_tile_glaze_green")
	mb.begin("timber_cedar")
	mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, total_h - 0.14, 0.0)), Vector3(w + 0.4, 0.26, d + 0.4), 1.0)
	arch.v7_col_world(Vector3(w, 0.26, d), (xf * Transform3D(Basis.IDENTITY, Vector3(0.0, total_h - 0.14, 0.0))).origin, xf.basis)
	arch.v7_roof_mat(mb, kits, xf, total_h, w + 2.6, d + 2.6, 3.4, true, "roof_tile_glaze_green")
	arch.v7_sign(mb, xf, Vector3(0.0, 5.75, 14.35), "月照水上大戏苑")

	# 三向水岸环形阶梯看台 + 坐席 + 双座实模打铁花熔炉
	var by := LayoutV4.DECK_Y_LOWER
	for row_i in range(2):
		var rz := 458.5 + float(row_i) * 4.2
		var ry := by + float(row_i) * 0.42
		mb.begin("stone_slab")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(-150.0, ry * 0.5, rz)), Vector3(68.0, ry, 2.8))
		arch.v7_col_world(Vector3(68.0, ry, 2.8), Vector3(-150.0, ry * 0.5, rz), Basis.IDENTITY)
		for bx in [-176.0, -162.0, -144.0, -128.0]:
			mb.begin("timber_warm")
			mb.box(Transform3D(Basis.IDENTITY, Vector3(bx, ry + 0.25, rz)), Vector3(5.2, 0.48, 0.72))
			arch.v7_col_props(Vector3(5.2, 0.48, 0.72), Vector3(bx, ry + 0.25, rz), Basis.IDENTITY)
			arch.v7_register_seat("MOON_S_%d_%d" % [row_i, int(absf(bx))], "月照戏苑水岸席",
				Vector3(bx, ry + 0.48, rz), 0.0)
	for wing_x in [-212.0, -112.0]:
		var wyaw := -PI * 0.35 if wing_x < -150.0 else PI * 0.35
		for wz in [424.0, 438.0]:
			mb.begin("timber_warm")
			mb.box(Transform3D(Basis(Vector3.UP, wyaw), Vector3(wing_x, by + 0.25, wz)), Vector3(4.2, 0.48, 0.72))
			arch.v7_col_props(Vector3(4.2, 0.48, 0.72), Vector3(wing_x, by + 0.25, wz), Basis(Vector3.UP, wyaw))
			arch.v7_register_seat("MOON_W_%d_%d" % [int(absf(wing_x)), int(wz)], "月照戏苑翼席",
				Vector3(wing_x, by + 0.48, wz), wyaw)
	for fx in [-174.0, -126.0]:
		mb.begin("stone_dark")
		mb.box(Transform3D(Basis.IDENTITY, Vector3(fx, by + 0.45, 434.0)), Vector3(1.5, 0.90, 1.5))
		BazaarAssetKit.spawn_mesh(arch, "prop_ember_brazier", Transform3D(Basis.IDENTITY, Vector3(fx, by + 0.90, 434.0)), 170.0, false, "IronFireBrazier")
	arch.v7_register_door("water_theater_v7", Vector3(-150.0, by, 456.0))


static func build_bamboo_teahouse_v7(arch: Node3D, mb, kits: Dictionary, b: Dictionary) -> void:
	# 【旗舰 C ③】浮翠竹林曲水茶苑 (X∈[-214..-176], Z∈[188..222], y=2.25m)
	# V8 重塑：碧绿锦鲤池 + Ø13.6m 双层八角望月茶亭(F1=5.4m/F2=4.4m，8 根通高 1F/2F 竹青立柱)
	# + 亭南室外双跑扶手观竹明梯直登 2F 入口缺口（零撞头、零穿檐！）+ 2F 紫檀茶席/香炉/屏风/顾清茶
	var base_y := LayoutV4.DECK_Y_BAMBOO # 2.25
	var f1_h := 5.40
	var f2_h := 4.40
	var y2 := base_y + f1_h
	var y_top := y2 + f2_h

	arch.v7_register_indoor(str(b.get("id", "BZ_059")), str(b.get("title", "浮翠竹林曲水茶苑")),
		Vector3(-195.0, base_y + 5.2, 205.0), Vector3(36.0, 11.2, 33.0), 0.0, 4.2)

	# 1. 江南海滨庭院石墙（严守 X=-214 隔断西侧 H01 绿地缓冲）
	arch.v7_wall(mb, "wall_plaster", Transform3D.IDENTITY, Vector3(-214.0, base_y + 1.80, 205.0), Vector3(0.42, 3.60, 34.0))
	arch.v7_wall(mb, "roof_tile_glaze_green", Transform3D.IDENTITY, Vector3(-214.0, base_y + 3.70, 205.0), Vector3(0.78, 0.26, 34.6))
	arch.v7_wall(mb, "wall_plaster", Transform3D.IDENTITY, Vector3(-202.0, base_y + 1.70, 188.5), Vector3(24.0, 3.40, 0.36))
	arch.v7_wall(mb, "wall_plaster", Transform3D.IDENTITY, Vector3(-208.5, base_y + 1.70, 221.8), Vector3(11.0, 3.40, 0.36))
	arch.v7_sign(mb, Transform3D.IDENTITY, Vector3(-176.2, base_y + 4.15, 205.0), "浮翠竹林曲水茶苑")

	# 2. 碧绿曲水锦鲤池 + 4 组游弋锦鲤 + 九曲石桥
	mb.begin("stone_dark")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-190.5, base_y - 0.18, 205.0)), Vector3(12.8, 0.24, 16.6), 1.4)
	mb.begin("river_water")
	mb.box(Transform3D(Basis.IDENTITY, Vector3(-190.5, base_y - 0.04, 205.0)), Vector3(11.8, 0.05, 15.6), 2.0)
	for kp in [Vector3(-193.2, base_y - 0.01, 200.5), Vector3(-188.2, base_y - 0.01, 203.0),
				Vector3(-192.5, base_y - 0.01, 209.5), Vector3(-187.5, base_y - 0.01, 211.0)]:
		BazaarAssetKit.spawn_mesh(arch, "prop_koi_cluster", Transform3D(Basis(Vector3.UP, kp.z * 0.4), kp), INDOOR_PROP_VIS, false, "GardenKoi")

	var bridge_segs := [
		[Vector3(-196.8, base_y + 0.14, 204.0), Vector3(3.4, 0.28, 2.0)],
		[Vector3(-194.2, base_y + 0.14, 205.8), Vector3(2.8, 0.28, 2.0)],
		[Vector3(-191.5, base_y + 0.14, 204.2), Vector3(3.2, 0.28, 2.0)],
		[Vector3(-188.6, base_y + 0.14, 206.0), Vector3(3.0, 0.28, 2.0)],
		[Vector3(-185.6, base_y + 0.14, 204.8), Vector3(3.4, 0.28, 2.0)],
	]
	for seg in bridge_segs:
		mb.begin("stone_slab")
		mb.box(Transform3D(Basis.IDENTITY, seg[0]), seg[1], 1.1)
		arch.v7_col_world(seg[1], seg[0], Basis.IDENTITY)

	# 3. 摇曳翠竹林阵（南区避让亭南楼梯区 X∈[-208..-202], Z∈[211..221]）
	var bamboo_coords := [
		Vector2(-211.5, 192.0), Vector2(-208.5, 194.5), Vector2(-204.0, 191.2), Vector2(-198.5, 192.5),
		Vector2(-192.0, 191.5), Vector2(-184.0, 192.2), Vector2(-211.8, 199.0), Vector2(-211.5, 212.5),
		Vector2(-211.0, 218.0), Vector2(-196.5, 218.2), Vector2(-186.5, 217.2),
		Vector2(-182.0, 213.5), Vector2(-181.5, 197.0),
	]
	for i in range(bamboo_coords.size()):
		var bc: Vector2 = bamboo_coords[i]
		for sub in range(3):
			var ox := cos(float(sub) * 2.1 + float(i)) * 0.65
			var oz := sin(float(sub) * 2.1 + float(i)) * 0.65
			var h := 4.8 + float((i + sub) % 4) * 0.85
			mb.begin("bamboo_green")
			mb.cylinder(Vector3(bc.x + ox, base_y, bc.y + oz), Vector3(bc.x + ox + 0.08, base_y + h, bc.y + oz), 0.08, 6, true)
			mb.box(Transform3D(Basis(Vector3.UP, float(sub)), Vector3(bc.x + ox, base_y + h - 0.35, bc.y + oz)), Vector3(1.5, 0.78, 1.4))
			arch.v7_col_props(Vector3(0.28, h, 0.28), Vector3(bc.x + ox, base_y + h * 0.5, bc.y + oz), Basis.IDENTITY)

	# 4. 宏阔双层八角望月茶亭 (-205, base_y, 204.5), 边长 12.6m, F1=5.4m / F2=4.4m
	var px := -205.0
	var pz := 204.5
	var pav_xf := Transform3D(Basis.IDENTITY, Vector3(px, base_y, pz))
	mb.begin("stone_slab")
	mb.cylinder(Vector3(px, base_y, pz), Vector3(px, base_y + 0.24, pz), 6.8, 8, true)
	arch.v7_col_world(Vector3(12.6, 0.24, 12.6), Vector3(px, base_y + 0.12, pz), Basis.IDENTITY)

	# 8 根通高 1F + 2F 竹青立柱（贯通至 2F 顶棚 y_top，零悬空！）
	for ai in range(8):
		var a := float(ai) * PI * 0.25 + PI * 0.125
		var cx := cos(a) * 5.6
		var cz := sin(a) * 5.6
		mb.begin("timber_bamboo_jade")
		mb.cylinder(Vector3(px + cx, base_y + 0.22, pz + cz), Vector3(px + cx, y2 - 0.10, pz + cz), 0.18, 10, true)
		mb.cylinder(Vector3(px + cx * 0.94, y2, pz + cz * 0.94), Vector3(px + cx * 0.94, y_top, pz + cz * 0.94), 0.15, 10, true)
		arch.v7_col_props(Vector3(0.38, f1_h + f2_h, 0.38), Vector3(px + cx, base_y + (f1_h + f2_h) * 0.5, pz + cz), Basis.IDENTITY)

	# 1F 亭心紫檀茶席 + 青铜香炉
	_push_kit(kits, "tea_tables", Transform3D(Basis.IDENTITY, Vector3(px, base_y + 0.24, pz)))
	arch.v7_col_props(Vector3(1.68, 0.86, 1.24), Vector3(px, base_y + 0.66, pz), Basis.IDENTITY)
	_push_kit(kits, "incense_stands", Transform3D(Basis.IDENTITY, Vector3(px - 2.4, base_y + 0.24, pz - 1.8)))
	arch.v7_register_seat("BMB_1F_E", "竹林曲水一楼茶案", Vector3(px + 1.5, base_y + 0.62, pz), PI * 0.5)

	# 2F 实心八角楼板 (12.4 × 12.4m, y = y2) + 四面围栏（南侧 X∈[-204.8..-202.2] 留 2.6m 豁口正接扶手梯！）
	InteriorBuilder.emit_slab_with_holes(arch, mb, pav_xf, -6.2, 6.2, -6.2, 6.2, f1_h, 0.28, "wood_floor", [])
	# North, West, East, and split South railings (gap at local x ∈ [+0.1..+2.7] where Flight 2 arrives!)
	InteriorBuilder.emit_railing_seg(arch, mb, kits, pav_xf, Vector3(-6.0, f1_h, -6.0), Vector3(6.0, f1_h, -6.0), 1.04, "timber_bamboo_jade", "timber_dark", true)
	InteriorBuilder.emit_railing_seg(arch, mb, kits, pav_xf, Vector3(-6.0, f1_h, -6.0), Vector3(-6.0, f1_h, 6.0), 1.04, "timber_bamboo_jade", "timber_dark", false)
	InteriorBuilder.emit_railing_seg(arch, mb, kits, pav_xf, Vector3(6.0, f1_h, -6.0), Vector3(6.0, f1_h, 6.0), 1.04, "timber_bamboo_jade", "timber_dark", false)
	InteriorBuilder.emit_railing_seg(arch, mb, kits, pav_xf, Vector3(-6.0, f1_h, 6.0), Vector3(0.0, f1_h, 6.0), 1.04, "timber_bamboo_jade", "timber_dark", true)
	InteriorBuilder.emit_railing_seg(arch, mb, kits, pav_xf, Vector3(2.8, f1_h, 6.0), Vector3(6.0, f1_h, 6.0), 1.04, "timber_bamboo_jade", "timber_dark", true)

	# 亭南室外双跑扶手观竹梯（严格在 2F 楼板南缘 Z=+6.2 外侧攀升，100% 零顶板遮挡！）
	# Flight 1: local (-1.3, 0.12, +6.3) -> (-1.3, 2.76, +12.9) (run=6.6m, rise=2.64m, pitch=21.8°!)
	# Mid-landing: local x∈[-2.5..+2.6], z∈[+12.9..+15.3] (2.4m deep, world Z∈[217.4..219.8] inside wall Z=221.8!)
	# Flight 2: local (+1.4, 2.76, +12.9) -> (+1.4, 5.40, +6.2) arriving squarely inside 2.8m South rail gap!
	InteriorBuilder.emit_switchback_stair(arch, mb, kits, pav_xf, -1.3, 1.4, 6.2, 12.9, 0.12, f1_h, 2.20, 2.40, "wood_floor", "timber_bamboo_jade")

	# 2F「望月茶亭二层」全精装：紫檀茶案、焚香炉、书画屏风、暖灯、双观景席 + 互动焚香点
	_push_kit(kits, "tea_tables", Transform3D(Basis.IDENTITY, Vector3(px - 0.6, y2, pz - 0.4)))
	arch.v7_col_props(Vector3(1.68, 0.86, 1.24), Vector3(px - 0.6, y2 + 0.42, pz - 0.4), Basis.IDENTITY)
	_push_kit(kits, "incense_stands", Transform3D(Basis.IDENTITY, Vector3(px - 3.6, y2, pz - 3.0)))
	_push_kit(kits, "screens", Transform3D(Basis(Vector3.UP, 0.35), Vector3(px - 3.4, y2, pz - 4.2)))
	arch.v7_register_seat("BMB_2F_VIEW", "望月茶亭二层观景席", Vector3(px + 1.2, y2 + 0.48, pz - 0.4), -PI * 0.5)
	arch.v7_register_seat("BMB_2F_TEA", "望月茶亭二层品茗席", Vector3(px - 2.2, y2 + 0.48, pz - 0.4), PI * 0.5)
	arch.v7_register_door("bamboo_incense_2f", Vector3(px - 3.0, y2, pz - 2.4))
	arch.v7_register_lantern("warm", Transform3D(Basis.IDENTITY, Vector3(px, y_top - 0.85, pz)))
	arch.v7_register_lantern("warm", Transform3D(Basis.IDENTITY, Vector3(px, y2 - 0.78, pz)))

	# 纯外挑腰檐（亭南楼梯口 X∈[-2.6..+2.9] 精准断檐，零瓦片切入室外楼梯！）+ 2F 暖杉木吊顶 + 翠绿琉璃瓦攒尖顶 + 鎏金宝顶
	InteriorBuilder.emit_perimeter_eave_skirt(mb, pav_xf, f1_h - 0.10, 12.6, 12.6, 1.50, 0.52, "roof_tile_glaze_green", Vector2(-2.6, 2.9))
	mb.begin("timber_cedar")
	mb.box(pav_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, f1_h + f2_h - 0.10, 0.0)), Vector3(12.6, 0.20, 12.6), 1.0)
	arch.v7_roof_mat(mb, kits, pav_xf, f1_h + f2_h, 14.0, 14.0, 2.6, true, "roof_tile_glaze_green")
	BazaarAssetKit.spawn_mesh(arch, "arch_v7_octagonal_finial",
		Transform3D(Basis.IDENTITY, Vector3(px, y_top + 2.65, pz)), ARCH_ACCENT_VIS, false, "BambooFinial")

	# 5. 东侧题诗长廊（X = -179.0, Z∈[190..220]）含竹屏与真暖灯
	arch.v7_wall(mb, "wood_floor", Transform3D.IDENTITY, Vector3(-179.0, base_y + 0.08, 205.0), Vector3(4.6, 0.16, 28.0))
	for sz in [194.0, 202.0, 210.0, 217.0]:
		arch.v7_pillar(kits, false, Transform3D(Basis.IDENTITY, Vector3(-180.8, base_y + 0.12, sz)))
		arch.v7_pillar(kits, false, Transform3D(Basis.IDENTITY, Vector3(-177.2, base_y + 0.12, sz)))
		if sz != 202.0:
			BazaarAssetKit.spawn_mesh(arch, "arch_v7_bamboo_screen", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-177.2, base_y, sz)), INDOOR_PROP_VIS, false, "PoemScreen")
		var lx := Transform3D(Basis.IDENTITY, Vector3(-179.0, base_y + 3.65, sz))
		arch.v7_register_lantern("warm", lx)
	arch.v7_roof_mat(mb, kits, Transform3D.IDENTITY, base_y + 4.35, 5.4, 29.0, 1.20, false, "roof_tile_glaze_green")
	arch.v7_register_door("bamboo_teahouse_v7", Vector3(-180.5, base_y, 205.0))


static func build_b_tier_specialty_v7(arch: Node3D, mb, kits: Dictionary, b: Dictionary) -> void:
	# B 档三座特色中铺（16×14m, F1=5.2m / F2=4.4m）：全部改用 InteriorBuilder 实心开孔楼板 + 2.2m 双跑扶手明梯！
	# 彻底根治楼梯悬空、挡路实心墙、2m 无栏深坑、白板贴图与 2F 零家具。
	var role := str(b.get("role", ""))
	var cfg := {
		"f1_h": 5.20, "f2_h": 4.40, "door_w": 4.40, "door_h": 3.90,
		"has_rear_door": false, "has_front_balcony": true, "max_arm": 3.6,
	}
	if role == "bookstore_hall":
		cfg["wall_mat"] = "wall_brick"
		cfg["lower_mat"] = "stone_dark"
		cfg["roof_mat"] = "roof_tile"
		cfg["rail_mat"] = "timber_dark"
		cfg["is_red_pillar"] = false
	elif role == "apothecary_hall":
		cfg["wall_mat"] = "wall_plaster_warm"
		cfg["lower_mat"] = "wall_qingzhuan"
		cfg["roof_mat"] = "roof_tile_warm_clay"
		cfg["rail_mat"] = "timber_cedar"
		cfg["is_red_pillar"] = true
	else: # celadon_hall
		cfg["wall_mat"] = "wall_plaster"
		cfg["lower_mat"] = "wall_qingzhuan"
		cfg["roof_mat"] = "roof_tile_glaze_green"
		cfg["rail_mat"] = "timber_bamboo_jade"
		cfg["is_red_pillar"] = false

	var info := InteriorBuilder.build_standard_b_tier_2f_hall(arch, mb, kits, b, cfg)
	var xf: Transform3D = info["xf"]
	var hd: float = float(info["hd"])
	var y2: float = float(info["y2"])

	# 1F & 2F 行业专属精装陈设（全部在 x ∈ [-6.5..+1.5]，绝不侵占东侧楼梯井 x >= +2.6！）
	if role == "bookstore_hall":
		for sx in [-5.4, -2.4, 0.6]:
			_push_kit(kits, "bookshelves", xf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.12, -hd + 1.0)))
			arch.v7_col_props(Vector3(2.4, 2.6, 0.6), (xf * Transform3D(Basis.IDENTITY, Vector3(sx, 1.42, -hd + 1.0))).origin, xf.basis)
		_push_kit(kits, "tea_tables", xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, 0.12, 0.6)))
		arch.v7_col_props(Vector3(1.68, 0.86, 1.24), (xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, 0.54, 0.6))).origin, xf.basis)
		# 2F 藏书阅览厅
		for sx in [-5.2, -1.6]:
			_push_kit(kits, "bookshelves", xf * Transform3D(Basis.IDENTITY, Vector3(sx, y2, -hd + 1.0)))
			arch.v7_col_props(Vector3(2.4, 2.6, 0.6), (xf * Transform3D(Basis.IDENTITY, Vector3(sx, y2 + 1.30, -hd + 1.0))).origin, xf.basis)
		_push_kit(kits, "screens", xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-6.4, y2, 0.8)))
		_push_kit(kits, "tea_tables", xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2, 1.4)))
		arch.v7_register_seat("BOOK_2F", "云笈书阁二层阅览案", (xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2 + 0.48, 2.6))).origin, float(b.get("yaw", 0.0)))
	elif role == "apothecary_hall":
		for sx in [-5.0, -1.6]:
			_push_kit(kits, "med_cabinets", xf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.12, -hd + 1.0)))
			arch.v7_col_props(Vector3(2.8, 2.5, 0.65), (xf * Transform3D(Basis.IDENTITY, Vector3(sx, 1.38, -hd + 1.0))).origin, xf.basis)
		mb.begin("timber_dark")
		mb.box(xf * Transform3D(Basis.IDENTITY, Vector3(-3.2, 0.58, 0.6)), Vector3(4.4, 0.96, 0.95))
		arch.v7_col_props(Vector3(4.5, 0.98, 1.0), (xf * Transform3D(Basis.IDENTITY, Vector3(-3.2, 0.58, 0.6))).origin, xf.basis)
		_push_kit(kits, "incense_stands", xf * Transform3D(Basis.IDENTITY, Vector3(-6.0, 0.12, 2.6)))
		# 2F 炮制药阁与问诊雅座
		for sx in [-5.0, -1.6]:
			_push_kit(kits, "med_cabinets", xf * Transform3D(Basis.IDENTITY, Vector3(sx, y2, -hd + 1.0)))
		_push_kit(kits, "tea_tables", xf * Transform3D(Basis.IDENTITY, Vector3(-3.2, y2, 1.4)))
		_push_kit(kits, "incense_stands", xf * Transform3D(Basis.IDENTITY, Vector3(-5.8, y2, 1.4)))
		arch.v7_register_seat("MED_2F", "百草药堂二层问诊茶席", (xf * Transform3D(Basis.IDENTITY, Vector3(-3.2, y2 + 0.48, 2.6))).origin, float(b.get("yaw", 0.0)))
	else: # celadon_hall
		for sx in [-5.4, -2.4, 0.6]:
			_push_kit(kits, "celadon_shelves", xf * Transform3D(Basis.IDENTITY, Vector3(sx, 0.12, -hd + 1.0)))
			arch.v7_col_props(Vector3(2.4, 2.5, 0.58), (xf * Transform3D(Basis.IDENTITY, Vector3(sx, 1.36, -hd + 1.0))).origin, xf.basis)
		_push_kit(kits, "tea_tables", xf * Transform3D(Basis.IDENTITY, Vector3(-3.2, 0.12, 1.0)))
		# 2F 赏瓷雅集阁
		for sx in [-5.2, -1.6]:
			_push_kit(kits, "celadon_shelves", xf * Transform3D(Basis.IDENTITY, Vector3(sx, y2, -hd + 1.0)))
		_push_kit(kits, "screens", xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-6.4, y2, 0.8)))
		_push_kit(kits, "tea_tables", xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2, 1.4)))
		arch.v7_register_seat("CEL_2F", "青瓷大坊二层赏瓷席", (xf * Transform3D(Basis.IDENTITY, Vector3(-3.0, y2 + 0.48, 2.6))).origin, float(b.get("yaw", 0.0)))

	b["_actual_roof_y"] = float(info["total_h"])
	b["_actual_ridge_h"] = 2.45
	apply_arch_style_accents(arch, mb, kits, xf, b)
	spawn_trade_totem(arch, xf, b)
