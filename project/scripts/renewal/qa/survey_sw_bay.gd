extends Node
## 西南海湾实地勘测探针（V3 第一阶段第一步）：
## 1) 实测 x∈[-510, -110], z∈[215, 425] 按 5m 网格的地形高程 height_at、水深及物理表面命中高度；
## 2) 沿 V2 初始建议街轴与 shore 岸线按 2m 细采样；
## 3) 导出范围内既有建筑、山海星轮、农田/牧场、play_pool、船点、航道与路网约束。

const OUT_PATH := "D:/xiaojuWorld/renewal/work/bazaar_v3_survey/sw_bay_survey.json"
const SEA_Y := -2.4

var layer: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("D:/xiaojuWorld/renewal/work/bazaar_v3_survey")
	var main: Node = layer.main
	main.call("start_game", false)
	await get_tree().create_timer(2.4).timeout

	var w: Node = layer.world
	if w != null and w.has_method("prepare_region"):
		for cx in [-460.0, -340.0, -210.0]:
			w.call("prepare_region", Vector3(cx, 6.0, 320.0), 260.0)
			for _f in range(6):
				await get_tree().physics_frame

	var space := get_viewport().world_3d.direct_space_state if get_viewport() != null and get_viewport().world_3d != null else null

	# 1. 5m 网格采样
	var xs: Array[float] = []
	var zs: Array[float] = []
	var x := -510.0
	while x <= -110.0:
		xs.append(x)
		x += 5.0
	var z := 215.0
	while z <= 425.0:
		zs.append(z)
		z += 5.0

	var grid_h: Array = []
	var grid_ray: Array = []
	for zv in zs:
		var row_h: Array = []
		var row_r: Array = []
		for xv in xs:
			var h := float(w.call("height_at", xv, zv)) if w != null and w.has_method("height_at") else SEA_Y
			row_h.append(snappedf(h, 0.001))
			var ry := -999.0
			if space != null:
				var q := PhysicsRayQueryParameters3D.create(Vector3(xv, 80.0, zv), Vector3(xv, -25.0, zv), 1)
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					ry = snappedf((hit["position"] as Vector3).y, 0.001)
			row_r.append(ry)
		grid_h.append(row_h)
		grid_ray.append(row_r)

	# 2. V2 初始建议轴线 2m 细采样
	var v2_pts := [
		Vector2(-460.0, 320.0),
		Vector2(-425.0, 330.0),
		Vector2(-378.0, 356.0),
		Vector2(-310.0, 334.0),
		Vector2(-240.0, 313.0),
		Vector2(-170.0, 300.0),
	]
	var axis_samples: Array = []
	var cum_s := 0.0
	for i in range(v2_pts.size() - 1):
		var a: Vector2 = v2_pts[i]
		var b: Vector2 = v2_pts[i + 1]
		var seg_len := a.distance_to(b)
		var steps := maxi(1, int(ceil(seg_len / 2.0)))
		for k in range(steps):
			var t := float(k) / float(steps)
			var pt := a.lerp(b, t)
			var h := float(w.call("height_at", pt.x, pt.y))
			var slope_n := float(w.call("height_at", pt.x, pt.y - 6.0))
			var slope_s := float(w.call("height_at", pt.x, pt.y + 6.0))
			axis_samples.append({
				"s": snappedf(cum_s + seg_len * t, 0.1),
				"x": snappedf(pt.x, 0.1),
				"z": snappedf(pt.y, 0.1),
				"h": snappedf(h, 0.001),
				"depth_m": snappedf(maxf(0.0, SEA_Y - h), 0.001),
				"h_north_6m": snappedf(slope_n, 0.001),
				"h_south_6m": snappedf(slope_s, 0.001),
			})
		cum_s += seg_len

	# 3. 既有 bay_layout 约束过滤导出
	var bay_constraints := {}
	var spec: Variant = w.get("spec") if w != null else null
	if spec is Dictionary and (spec as Dictionary).get("bay_layout") is Dictionary:
		var bay := (spec as Dictionary).get("bay_layout") as Dictionary
		for key in ["shore", "farm", "pasture", "play_pool", "boat_docks", "public_boats", "rivers"]:
			if bay.has(key):
				bay_constraints[key] = bay[key]
		var sw_roads: Array = []
		for rd in (bay.get("roads", []) as Array):
			if rd is Dictionary:
				var pts: Array = (rd as Dictionary).get("points", [])
				for p in pts:
					if p is Array and p.size() >= 3 and float(p[0]) >= -530.0 and float(p[0]) <= -110.0 and float(p[2]) >= 200.0 and float(p[2]) <= 430.0:
						sw_roads.append(rd)
						break
		bay_constraints["sw_roads"] = sw_roads
		var sw_terraces: Array = []
		for tr in (bay.get("terraces", []) as Array):
			if tr is Dictionary and (tr as Dictionary).get("center") is Array:
				var c := (tr as Dictionary).get("center") as Array
				if c.size() >= 2 and float(c[0]) >= -530.0 and float(c[0]) <= -110.0 and float(c[1]) >= 190.0 and float(c[1]) <= 430.0:
					sw_terraces.append(tr)
		bay_constraints["sw_terraces"] = sw_terraces

	# 4. 关键既有点高程
	var landmarks := {
		"wheel_center": [-420.0, 275.0, float(w.call("height_at", -420.0, 275.0))],
		"wheel_south_edge": [-420.0, 290.0, float(w.call("height_at", -420.0, 290.0))],
		"pasture_south_edge": [-316.0, 288.5, float(w.call("height_at", -316.0, 288.5))],
		"farm_south_edge": [-270.0, 291.0, float(w.call("height_at", -270.0, 291.0))],
		"play_pool_center": [-294.0, 335.63, float(w.call("height_at", -294.0, 335.63))],
		"west_headland": [-375.0, 378.0, float(w.call("height_at", -375.0, 378.0))],
		"dock_xijia_land": [-392.0, 364.60, float(w.call("height_at", -392.0, 364.60))],
		"dock_xijia_pier": [-392.0, 384.60, float(w.call("height_at", -392.0, 384.60))],
		"dock_tianyuan_land": [-235.0, 322.12, float(w.call("height_at", -235.0, 322.12))],
		"dock_tianyuan_pier": [-235.0, 342.12, float(w.call("height_at", -235.0, 342.12))],
		"cherry_mouth": [-480.0, 355.0, float(w.call("height_at", -480.0, 355.0))],
	}

	var out := {
		"sea_y": SEA_Y,
		"xs": xs,
		"zs": zs,
		"grid_height_at": grid_h,
		"grid_ray_y": grid_ray,
		"v2_axis_samples": axis_samples,
		"landmarks": landmarks,
		"bay_constraints": bay_constraints,
	}
	var f := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()
	print("SURVEY_SW_BAY_DONE xs=%d zs=%d axis=%d out=%s" % [xs.size(), zs.size(), axis_samples.size(), OUT_PATH])
	get_tree().quit(0)
