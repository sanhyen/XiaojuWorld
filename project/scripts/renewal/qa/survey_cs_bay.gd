extends Node
## 中南海湾施工前高精度地形与既有障碍物勘测探针（V5 第一步）：
## 按 2.0 m 网格调用 world.call("height_at", x, z) 采集纯自然地形高程，
## 并导出 bay_layout 中的 shore / sea_walk / boat_docks / public_boats / roads / living_houses / creative_places。

const OUT_PATH := "D:/xiaojuWorld/renewal/work/bazaar_v5_survey/cs_bay_survey.json"
const SEA_Y := -2.4

var layer: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("D:/xiaojuWorld/renewal/work/bazaar_v5_survey")
	var main: Node = layer.main
	main.call("start_game", false)
	await get_tree().create_timer(2.0).timeout

	var w: Node = layer.world
	if w != null and w.has_method("prepare_region"):
		for cx in [-60.0, 20.0, 100.0]:
			for cz in [180.0, 280.0, 380.0]:
				w.call("prepare_region", Vector3(cx, 6.0, cz), 220.0)
				for _f in range(4):
					await get_tree().physics_frame

	var xs: Array[float] = []
	var zs: Array[float] = []
	var x := -110.0
	while x <= 160.01:
		xs.append(snappedf(x, 0.1))
		x += 2.0
	var z := 130.0
	while z <= 450.01:
		zs.append(snappedf(z, 0.1))
		z += 2.0

	var grid_h: Array = []
	for zv in zs:
		var row_h: Array = []
		for xv in xs:
			var h := float(w.call("height_at", xv, zv)) if w != null and w.has_method("height_at") else SEA_Y
			row_h.append(snappedf(h, 0.001))
		grid_h.append(row_h)

	var bay_constraints := {}
	var spec: Variant = w.get("spec") if w != null else null
	if spec is Dictionary and (spec as Dictionary).get("bay_layout") is Dictionary:
		var bay := (spec as Dictionary).get("bay_layout") as Dictionary
		for key in ["shore", "sea_walk", "boat_docks", "public_boats", "living_houses", "creative_places", "terraces"]:
			if bay.has(key):
				bay_constraints[key] = bay[key]
		var cs_roads: Array = []
		for rd in (bay.get("roads", []) as Array):
			if rd is Dictionary:
				var pts: Array = (rd as Dictionary).get("points", [])
				for p in pts:
					if p is Array and p.size() >= 3 and float(p[0]) >= -120.0 and float(p[0]) <= 170.0 and float(p[2]) >= 120.0 and float(p[2]) <= 450.0:
						cs_roads.append(rd)
						break
		bay_constraints["cs_roads"] = cs_roads

	var out := {
		"sea_y": SEA_Y,
		"xs": xs,
		"zs": zs,
		"grid_height_at": grid_h,
		"bay_constraints": bay_constraints,
	}
	var f := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out))
		f.close()
	print("SURVEY_CS_BAY_DONE xs=%d zs=%d out=%s" % [xs.size(), zs.size(), OUT_PATH])
	get_tree().quit(0)
