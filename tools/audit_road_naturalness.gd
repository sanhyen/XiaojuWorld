extends SceneTree
## CI 门禁：检查主岛 + 三座离岛道路走廊零树木遮挡、零无柱悬空路灯、零悬空廊道设施、零深水陆生灌木。
## 兼容 --offscreen（完整 GPU + B3/B4 材质）与 --headless -- --restyle=0（CPU MultiMesh.buffer）。
## 通过返回退出码 0；发现违例或超时返回非 0。

const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const RealityCleanerScript = preload("res://scripts/renewal/reality_cleaner.gd")

const RESULT_PATH := "D:/xiaojuWorld/renewal/work/audit_road_naturalness.json"
const OUT_LOG_PATH := "D:/xiaojuWorld/renewal/work/audit_road_naturalness.log"

var _log_lines := PackedStringArray()
var _cleaner: Node = null

func _log(msg: String) -> void:
	_log_lines.append(msg)
	print(msg)

func _finish(code: int, report: Dictionary = {}) -> void:
	var dir_ok: int = DirAccess.make_dir_recursive_absolute("D:/xiaojuWorld/renewal/work")
	if dir_ok == OK or dir_ok == ERR_ALREADY_EXISTS:
		if not report.is_empty():
			var jf := FileAccess.open(RESULT_PATH, FileAccess.WRITE)
			if jf != null:
				jf.store_string(JSON.stringify(report, "\t"))
				jf.close()
		var lf := FileAccess.open(OUT_LOG_PATH, FileAccess.WRITE)
		if lf != null:
			lf.store_string("\n".join(_log_lines))
			lf.close()
	quit(code)

func _initialize() -> void:
	create_timer(300.0).timeout.connect(func() -> void:
		_log("AUDIT_FAIL: watchdog timeout after 300s")
		_finish(3, {"status": "timeout"})
	)
	if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--offscreen"):
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_position(Vector2i(-6000, -6000))
	call_deferred("_run")

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _ensure_cleaner(layer: Node) -> Node:
	for ch in layer.get_children():
		var scr: Variant = ch.get_script()
		if scr is Script and str((scr as Script).resource_path).ends_with("reality_cleaner.gd"):
			return ch
		if str(ch.name) == "RealityCleaner":
			return ch
	var rc: Node = RealityCleanerScript.new()
	rc.name = "RealityCleaner"
	layer.add_child(rc)
	rc.call("setup", layer)
	return rc

func _run() -> void:
	var main_ps: PackedScene = load("res://scenes/world/main.tscn")
	if main_ps == null:
		_log("AUDIT_FAIL: cannot load res://scenes/world/main.tscn")
		_finish(2)
		return
	var main_node: Node = main_ps.instantiate()
	root.add_child(main_node)
	await _wait_frames(3)
	if main_node.has_method("start_game"):
		main_node.call("start_game", false)
	await _wait_frames(8)

	var layer: Node = main_node.get_node_or_null("RenewalLayer")
	if layer == null:
		for ch in main_node.get_children():
			if ch.get("world") != null and ch.get("stream") != null:
				layer = ch
				break
	if layer == null:
		_log("AUDIT_FAIL: RenewalLayer not found")
		_finish(2)
		return

	_cleaner = _ensure_cleaner(layer)
	var world: Node = layer.get("world")
	var stream: Node = layer.get("stream")
	var player: Node3D = layer.get("player") as Node3D
	if player != null:
		player.set_physics_process(false)
	var coral: Node = layer.get("coral_landscape")
	var surfaces: Node = layer.get("surfaces")
	var sky_island: Node = layer.get("sky_island")

	var metrics := new_metrics()
	var audited_cells: Dictionary = {}

	# 分批驻留流式加载：避免 world_stream LRU (~20 格) 同时挤出远离主角的区域
	var batches: Array[Dictionary] = [
		{
			"name": "mainland_b01_east",
			"focus": Vector3(280.0, 4.0, 235.0),
			"pings": [Vector3(280.0, 4.0, 235.0), Vector3(388.0, 4.0, 357.0)],
			"require_all": ["Cell_2_2"],
			"require_any": ["Cell_2_1", "Cell_3_3"],
		},
		{
			"name": "mainland_west_mouth",
			"focus": Vector3(85.0, 5.0, 292.0),
			"pings": [Vector3(120.0, 4.0, 296.0), Vector3(45.0, 5.0, 290.0)],
			"require_all": [],
			"require_any": ["Cell_0_2", "Cell_1_2", "Cell_0_3"],
		},
		{
			"name": "mainland_coast_west",
			"focus": Vector3(-200.0, 4.0, 280.0),
			"pings": [Vector3(-200.0, 4.0, 280.0), Vector3(-110.0, 4.0, 285.0)],
			"require_all": [],
			"require_any": ["Cell_-2_2", "Cell_-2_3", "Cell_-1_2"],
		},
		{
			"name": "coral_island",
			"focus": Vector3(225.0, 2.0, 455.0),
			"pings": [Vector3(200.0, 2.0, 446.0), Vector3(255.0, 2.0, 455.0), Vector3(225.0, 2.0, 474.0)],
			"require_all": ["Cell_1_4", "Cell_2_4"],
			"require_any": [],
		},
		{
			"name": "forest_island",
			"focus": Vector3(-48.0, 2.0, 495.0),
			"pings": [Vector3(-60.0, 2.0, 461.0), Vector3(-48.0, 2.0, 495.0), Vector3(-48.0, 2.0, 515.0)],
			"require_all": ["Cell_-1_4", "Cell_-1_5"],
			"require_any": [],
		},
		{
			"name": "cloud_palace",
			"focus": Vector3(-495.0, 4.0, 300.0),
			"pings": [Vector3(-495.0, 4.0, 300.0), Vector3(-455.0, 4.0, 300.0), Vector3(-545.0, 4.0, 300.0)],
			"require_all": [],
			"require_any": ["Cell_-5_3", "Cell_-5_2", "Cell_-4_3", "Cell_-4_2"],
		},
	]

	for batch in batches:
		var bname: String = str(batch["name"])
		_log("AUDIT_BATCH " + bname)
		var focus: Vector3 = batch["focus"]
		if player != null:
			player.global_position = focus + Vector3(0.0, 12.0, 0.0)
		var pings: Array = batch["pings"]
		var req_all: Array = batch["require_all"]
		var req_any: Array = batch["require_any"]
		var ready_ok: bool = false
		for round_i in range(95):
			if stream != null and stream.has_method("ready_near"):
				for pt in pings:
					stream.call("ready_near", pt, 145.0)
			await process_frame
			if round_i >= 8 and stream != null:
				var all_ok: bool = true
				for rn in req_all:
					if stream.get_node_or_null(str(rn)) == null:
						all_ok = false
						break
				var any_ok: bool = req_any.is_empty()
				for rn2 in req_any:
					if stream.get_node_or_null(str(rn2)) != null:
						any_ok = true
						break
				if all_ok and any_ok:
					ready_ok = true
					break
		if not ready_ok:
			(metrics["missing_batches"] as Array).append(bname)
			_log("AUDIT_WARN: batch %s missing required cells" % bname)

		await _wait_frames(8)
		await physics_frame

		if coral != null and coral.has_method("_sync_cells"):
			coral.call("_sync_cells")
		if surfaces != null and surfaces.has_method("clean_forest_island"):
			surfaces.call("clean_forest_island")
		if sky_island != null and sky_island.has_method("clean_coast_approach"):
			sky_island.call("clean_coast_approach")
		var restyle: Node = layer.get("batch4_restyle")
		if restyle != null:
			restyle.flush_pending_cells()
		if _cleaner != null and _cleaner.has_method("flush_now"):
			_cleaner.call("flush_now", "--restyle=0" in OS.get_cmdline_user_args())
		# Sample the same residence set that was just processed.
		audit_loaded_cells(world, stream, audited_cells, metrics, _cleaner, root.world_3d.direct_space_state)

	var clean_stats: Dictionary = _cleaner.get("stats") if _cleaner != null and _cleaner.get("stats") is Dictionary else {}
	var report := {
		"renderer": DisplayServer.get_name(),
		"restyle_off": "--restyle=0" in OS.get_cmdline_user_args(),
		"cleaner_stats": clean_stats,
		"violations": metrics,
	}
	var fail_total: int = int(metrics["trees_on_road"]) \
		+ int(metrics["orphan_floating_lanterns"]) \
		+ int(metrics["ungrounded_corridor_props"]) \
		+ int(metrics["deep_water_shrubs"]) \
		+ int(metrics["b01_apron_obstacles"]) \
		+ (metrics["missing_batches"] as Array).size()
	if int(metrics["cells_checked"]) < 8:
		fail_total += 1
		(metrics["samples"] as Array).append("COVERAGE cells_checked=%d < 8" % int(metrics["cells_checked"]))

	report["total_violations"] = fail_total
	_log("AUDIT_SUMMARY %s" % JSON.stringify(report))
	if fail_total > 0:
		_log("AUDIT_FAIL: total_violations=%d" % fail_total)
		_finish(1, report)
		return
	_log("AUDIT_PASS: total_violations=0 across mainland and 3 islands (cells=%d)" % int(metrics["cells_checked"]))
	_finish(0, report)

static func new_metrics() -> Dictionary:
	return {
		"cells_checked": 0,
		"cells_audited": [],
		"trees_on_road": 0,
		"orphan_floating_lanterns": 0,
		"ungrounded_corridor_props": 0,
		"deep_water_shrubs": 0,
		"b01_apron_obstacles": 0,
		"missing_batches": [],
		"samples": [],
		"samples_by_type": {"B01": [], "ROAD": [], "LANTERN": [], "WATER": [], "PROP": []},
	}

static func _record_sample(out: Dictionary, kind: String, msg: String) -> void:
	var samples: Array = out["samples"]
	if samples.size() < 25:
		samples.append(msg)
	var by_t: Dictionary = out["samples_by_type"]
	var arr: Array = by_t.get(kind, [])
	if arr.size() < 12:
		arr.append(msg)
		by_t[kind] = arr

static func audit_loaded_cells(world: Node, stream: Node, audited_cells: Dictionary, out: Dictionary, _cleaner: Node, space_state: PhysicsDirectSpaceState3D) -> void:
	if stream == null:
		return
	var checked_names: Array = out["cells_audited"]
	var cells: Array[Node] = []
	for c in stream.get_children():
		var cname: String = str(c.name)
		if cname.begins_with("Cell_") and not audited_cells.has(cname):
			cells.append(c)

	var is_headless: bool = SiteClear.is_headless_renderer()
	var restyle_off: bool = "--restyle=0" in OS.get_cmdline_user_args()

	for cell in cells:
		audited_cells[str(cell.name)] = true
		out["cells_checked"] = int(out["cells_checked"]) + 1
		checked_names.append(str(cell.name))
		var poles: Array[Dictionary] = _cleaner.call("_collect_poles", cell) if _cleaner != null and _cleaner.has_method("_collect_poles") else []
		var mmis: Array = cell.find_children("*", "MultiMeshInstance3D", true, false)
		for n in mmis:
			var mmi: MultiMeshInstance3D = n as MultiMeshInstance3D
			if not _cleaner._samples_batch(mmi):
				continue
			var node_name: String = str(mmi.name)
			# headless 无 --restyle=0 时，batch3 生成的 _B3_ split 在 Dummy RenderingServer 下全在 (0,0,0)
			if is_headless and not restyle_off and node_name.contains("_B3_"):
				continue
			var mm: MultiMesh = mmi.multimesh
			var buf: PackedFloat32Array = SiteClear.get_valid_buffer(mm)
			var gxf: Transform3D = mmi.global_transform
			var msz: Vector3 = mm.mesh.get_aabb().size
			var is_b3_nonveg: bool = SiteClear.is_b3_non_foliage_name(node_name)

			for i in range(mm.instance_count):
				var lxf: Transform3D = SiteClear.get_instance_xf(mm, buf, i)
				var wxf: Transform3D = gxf * lxf
				var wp: Vector3 = wxf.origin
				var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
				var sz := Vector3(msz.x * sc.x, msz.y * sc.y, msz.z * sc.z)
				var col: Color = SiteClear.get_instance_col(mm, buf, i)
				var bot: float = wp.y - sz.y * 0.5
				var top: float = wp.y + sz.y * 0.5

				# 1. 路边灯笼核查（无柱且悬空 > 0.10m 且未被 RealityCleaner 生成支撑）
				if bool(_cleaner.call("_is_lantern_instance", node_name, col, sz)):
					var lcorr: Variant = _cleaner.call("query_corridor", wp, 12.0)
					if lcorr is Dictionary and not (lcorr as Dictionary).is_empty():
						var has_pole: bool = bool(_cleaner.call("_has_pole_support", poles, wp, bot))
						var has_rc: bool = bool(_cleaner.call("is_lantern_supported", wp))
						if not has_pole and not has_rc:
							var gs_l: Dictionary = _cleaner.call("_ground_sample", space_state, wp, 6.5)
							var gap_l: float = bot - float(gs_l["y"])
							if gap_l > 0.10:
								out["orphan_floating_lanterns"] = int(out["orphan_floating_lanterns"]) + 1
								_record_sample(out, "LANTERN", "LANTERN %s/%s[%d] wp=%s gap=%.2f sz=%s col=%s" % [cell.name, node_name, i, str(wp), gap_l, str(sz), col.to_html(false)])
					continue

				if is_b3_nonveg or _cleaner._is_bay_reef(mmi, wp, col, sz):
					continue

				var is_veg: bool = _cleaner._is_vegetation(node_name, col, sz)
				var is_rock: bool = bool(_cleaner.call("_is_boulder_or_rock", node_name, col, sz))

				# 2. B01 前广场与出入口
				if SiteClear.is_apron_vegetation(wp, col, sz):
					out["b01_apron_obstacles"] = int(out["b01_apron_obstacles"]) + 1
					_record_sample(out, "B01", "B01 %s/%s[%d] wp=%s sz=%s col=%s" % [cell.name, node_name, i, str(wp), str(sz), col.to_html(false)])
					continue

				# 3. 道路走廊障碍（主岛 + 珊瑚岛 + 森林岛 + 云岫仙山）
				if is_veg or is_rock:
					var corr: Variant = _cleaner.call("query_corridor", wp, 1.0)
					if corr is Dictionary and not (corr as Dictionary).is_empty():
						var cd: Dictionary = corr
						if float(cd["dist_xz"]) <= float(cd["hw"]) + 0.65 and top >= float(cd["road_y"]) - 0.15 and bot <= float(cd["road_y"]) + 3.2:
							if is_veg and _cleaner._on_planter(space_state, wp, sz, bot, float(cd["road_y"])):
								continue
							out["trees_on_road"] = int(out["trees_on_road"]) + 1
							_record_sample(out, "ROAD", "ROAD %s/%s[%d] road=%s wp=%s ry=%.2f bot=%.2f top=%.2f dist=%.2f hw=%.2f sz=%s col=%s" % [cell.name, node_name, i, str(cd["name"]), str(wp), float(cd["road_y"]), bot, top, float(cd["dist_xz"]), float(cd["hw"]), str(sz), col.to_html(false)])
							continue

				# 4. 深水陆生灌木
				if is_veg and bot <= -2.35:
					var gh: float = float(world.call("height_at", wp.x, wp.z))
					if gh < -2.75 and not SiteClear.is_coral_reef_flora(wp.y, gh, col, sz):
						var gs_w: Dictionary = _cleaner.call("_ground_sample", space_state, wp, 3.0)
						if float(gs_w["y"]) < -2.75:
							out["deep_water_shrubs"] = int(out["deep_water_shrubs"]) + 1
							_record_sample(out, "WATER", "WATER %s/%s[%d] wp=%s gh=%.2f gy=%.2f sz=%s col=%s" % [cell.name, node_name, i, str(wp), gh, float(gs_w["y"]), str(sz), col.to_html(false)])
							continue

				# 5. 廊道旁悬空可落地物件
				if bool(_cleaner.call("_is_groundable_prop", node_name, col, sz)):
					var pc: Variant = _cleaner.call("query_corridor", wp, 12.0)
					if pc is Dictionary and not (pc as Dictionary).is_empty():
						var gs_p: Dictionary = _cleaner.call("_ground_sample", space_state, wp, 5.0)
						var gap_p: float = bot - float(gs_p["y"])
						if gap_p > 0.04 and gap_p <= 3.5:
							out["ungrounded_corridor_props"] = int(out["ungrounded_corridor_props"]) + 1
							_record_sample(out, "PROP", "PROP %s/%s[%d] wp=%s gap=%.2f gy=%.2f sz=%s col=%s" % [cell.name, node_name, i, str(wp), gap_p, float(gs_p["y"]), str(sz), col.to_html(false)])
