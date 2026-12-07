extends SceneTree
## Read-only Runtime Performance & Streaming Hitch Benchmark Profile.
## Placed under renewal/tools/ so it is NEVER packaged into XiaojuWorld.pck.
##
## Recommended standalone-equivalent invocation:
##   godot --path D:/xiaojuWorld/renewal/project --rendering-method mobile --rendering-driver d3d12 --resolution 1600x900 --script D:/xiaojuWorld/renewal/tools/bench_perf_profile.gd -- --offscreen
##
## Default output:
##   D:/xiaojuWorld/renewal/work/release_20261124_v3/perf_after.json

const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")

const DEFAULT_OUT_PATH := "D:/xiaojuWorld/renewal/work/release_20261124_v3/perf_after.json"
const WATCHDOG_SEC := 300.0
const WARMUP_BOOT_FRAMES := 45
const ROUTE_SETTLE_FRAMES := 24
const ROUTE_MEASURE_FRAMES := 120

var _done: bool = false
var _out_path: String = DEFAULT_OUT_PATH


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			var p: String = a.substr(6).strip_edges()
			if not p.is_empty():
				_out_path = p
	create_timer(WATCHDOG_SEC).timeout.connect(func() -> void:
		if not _done:
			push_error("BENCH_PERF_PROFILE watchdog timeout after %.0fs" % WATCHDOG_SEC)
			quit(3)
	)
	if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--offscreen"):
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_position(Vector2i(-6000, -6000))
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _percentile(sorted_vals: Array[float], pct: float) -> float:
	if sorted_vals.is_empty():
		return 0.0
	var idx: int = clampi(int(ceil(pct * float(sorted_vals.size()))) - 1, 0, sorted_vals.size() - 1)
	return sorted_vals[idx]


func _sample_ground_y(world: Node, fairy_park: Node, pos: Vector3, use_fairy: bool, use_authored_y: bool) -> float:
	if use_authored_y:
		return pos.y
	if use_fairy and fairy_park != null and fairy_park.has_method("sample_island_y"):
		var fy_v: Variant = fairy_park.call("sample_island_y", pos.x, pos.z)
		var fy: float = float(fy_v)
		if fy > -2.0:
			return maxf(fy + 0.15, pos.y)
	if world != null and world.has_method("height_at"):
		var wy_v: Variant = world.call("height_at", pos.x, pos.z)
		var wy: float = float(wy_v)
		if wy > -2.2:
			return wy + 0.15
	return pos.y


func _interp_route_pos(waypoints: PackedVector3Array, frac: float) -> Vector3:
	if waypoints.is_empty():
		return Vector3.ZERO
	if waypoints.size() == 1:
		return waypoints[0]
	var total_len: float = 0.0
	var seg_lens: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(waypoints.size() - 1):
		var d: float = waypoints[i].distance_to(waypoints[i + 1])
		seg_lens.append(d)
		total_len += d
	if total_len <= 0.001:
		return waypoints[0]
	var target: float = clampf(frac, 0.0, 1.0) * total_len
	var accum: float = 0.0
	for i: int in range(seg_lens.size()):
		var sl: float = seg_lens[i]
		if accum + sl >= target or i == seg_lens.size() - 1:
			var t: float = clampf((target - accum) / maxf(sl, 0.001), 0.0, 1.0)
			return waypoints[i].lerp(waypoints[i + 1], t)
		accum += sl
	return waypoints[waypoints.size() - 1]


func _orient_camera(player: CharacterBody3D, pos: Vector3, look_target: Vector3) -> void:
	var flat_dir: Vector3 = look_target - pos
	flat_dir.y = 0.0
	if flat_dir.length_squared() < 0.0001:
		return
	var yaw: float = atan2(-flat_dir.x, -flat_dir.z)
	player.set("yaw", yaw)
	var pivot_v: Variant = player.get("pivot")
	if pivot_v is Node3D:
		var pivot: Node3D = pivot_v as Node3D
		pivot.rotation.y = yaw
		pivot.rotation.x = -0.14


func _inspect_scene_invariants(main_node: Node, layer: Node) -> Dictionary:
	var sun_v: Variant = main_node.get("sun")
	var shadow_info: Dictionary = {}
	if sun_v is DirectionalLight3D:
		var sun: DirectionalLight3D = sun_v as DirectionalLight3D
		shadow_info = {
			"shadow_enabled": sun.shadow_enabled,
			"shadow_mode": int(sun.directional_shadow_mode),
			"split_1": snappedf(sun.directional_shadow_split_1, 0.01),
			"max_distance": snappedf(sun.directional_shadow_max_distance, 0.1),
			"fade_start": snappedf(sun.directional_shadow_fade_start, 0.01),
			"blend_splits": sun.directional_shadow_blend_splits,
			"shadow_blur": snappedf(sun.shadow_blur, 0.01),
		}
	var sky_info: Dictionary = {}
	var env_v: Variant = main_node.get("environment")
	if env_v is WorldEnvironment:
		var we: WorldEnvironment = env_v as WorldEnvironment
		if we.environment != null and we.environment.sky != null:
			sky_info = {
				"radiance_size": int(we.environment.sky.radiance_size),
				"process_mode": int(we.environment.sky.process_mode),
				"glow_enabled": we.environment.glow_enabled,
			}
	var total_omnis: int = 0
	var visible_omnis: int = 0
	var active_energy_omnis: int = 0
	var visible_omni_samples: Array[String] = []
	for n: Node in main_node.find_children("*", "OmniLight3D", true, false):
		if n is OmniLight3D:
			var ol: OmniLight3D = n as OmniLight3D
			total_omnis += 1
			if ol.is_visible_in_tree():
				visible_omnis += 1
				if visible_omni_samples.size() < 10:
					visible_omni_samples.append("%s(e=%.2f)" % [str(ol.name), ol.light_energy])
				if ol.light_energy > 0.01:
					active_energy_omnis += 1
	var atm_preset: int = -1
	var atm_v: Variant = layer.get("restyle_atmosphere")
	if atm_v is Node:
		atm_preset = int((atm_v as Node).get("active_preset"))
	return {
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"display_driver": DisplayServer.get_name(),
		"window_size": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"active_preset": atm_preset,
		"frame_budget_default_usec": FrameBudget.DEFAULT_BUDGET_USEC,
		"frame_budget_curtain_usec": FrameBudget.CURTAIN_BUDGET_USEC,
		"directional_shadow": shadow_info,
		"sky": sky_info,
		"omni_lights_total": total_omnis,
		"omni_lights_visible_daytime": visible_omnis,
		"omni_lights_active_energy_daytime": active_energy_omnis,
		"omni_lights_visible_samples": visible_omni_samples,
	}


func _benchmark_route(
	route_name: String,
	waypoints: PackedVector3Array,
	use_fairy: bool,
	use_authored_y: bool,
	player: CharacterBody3D,
	world: Node,
	fairy_park: Node,
	vp_rid: RID
) -> Dictionary:
	var start_pos: Vector3 = waypoints[0]
	var sy: float = _sample_ground_y(world, fairy_park, start_pos, use_fairy, use_authored_y)
	start_pos.y = sy
	player.global_position = start_pos
	player.velocity = Vector3.ZERO
	var next_hint: Vector3 = waypoints[1] if waypoints.size() > 1 else (start_pos + Vector3(0.0, 0.0, -10.0))
	_orient_camera(player, start_pos, next_hint)
	if world != null and world.has_method("prepare_region"):
		world.call("prepare_region", start_pos, 150.0)
	await _wait_frames(ROUTE_SETTLE_FRAMES)

	FrameBudget.set_trace_frames(true)
	FrameBudget.reset_stats()

	var frame_ms: Array[float] = []
	var vis_draws_sum: float = 0.0
	var vis_draws_max: int = 0
	var vis_objs_sum: float = 0.0
	var vis_objs_max: int = 0
	var vis_prims_sum: float = 0.0
	var vis_prims_max: int = 0
	var sh_draws_sum: float = 0.0
	var sh_draws_max: int = 0
	var sh_objs_sum: float = 0.0
	var sh_objs_max: int = 0
	var sh_prims_sum: float = 0.0
	var sh_prims_max: int = 0
	var gpu_ms_sum: float = 0.0
	var gpu_ms_max: float = 0.0
	var cpu_ms_sum: float = 0.0
	var cpu_ms_max: float = 0.0
	var gt_33: int = 0
	var gt_50: int = 0
	var gt_100: int = 0

	var prev_usec: int = Time.get_ticks_usec()
	for f_idx: int in range(ROUTE_MEASURE_FRAMES):
		var frac: float = float(f_idx) / float(maxi(1, ROUTE_MEASURE_FRAMES - 1))
		var ahead_frac: float = minf(1.0, frac + 0.06)
		var pos: Vector3 = _interp_route_pos(waypoints, frac)
		var look_pt: Vector3 = _interp_route_pos(waypoints, ahead_frac)
		pos.y = _sample_ground_y(world, fairy_park, pos, use_fairy, use_authored_y)
		player.global_position = pos
		player.velocity = Vector3.ZERO
		_orient_camera(player, pos, look_pt)

		await process_frame

		var now_usec: int = Time.get_ticks_usec()
		var dt_ms: float = float(now_usec - prev_usec) * 0.001
		prev_usec = now_usec
		frame_ms.append(dt_ms)
		if dt_ms > 33.33:
			gt_33 += 1
		if dt_ms > 50.0:
			gt_50 += 1
		if dt_ms > 100.0:
			gt_100 += 1

		var v_dc: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var v_ob: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
		var v_pr: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		var s_dc: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var s_ob: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
		var s_pr: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		var r_gpu: float = RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		var r_cpu: float = RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)

		vis_draws_sum += float(v_dc)
		vis_draws_max = maxi(vis_draws_max, v_dc)
		vis_objs_sum += float(v_ob)
		vis_objs_max = maxi(vis_objs_max, v_ob)
		vis_prims_sum += float(v_pr)
		vis_prims_max = maxi(vis_prims_max, v_pr)
		sh_draws_sum += float(s_dc)
		sh_draws_max = maxi(sh_draws_max, s_dc)
		sh_objs_sum += float(s_ob)
		sh_objs_max = maxi(sh_objs_max, s_ob)
		sh_prims_sum += float(s_pr)
		sh_prims_max = maxi(sh_prims_max, s_pr)
		gpu_ms_sum += r_gpu
		gpu_ms_max = maxf(gpu_ms_max, r_gpu)
		cpu_ms_sum += r_cpu
		cpu_ms_max = maxf(cpu_ms_max, r_cpu)

	var fb_stats: Dictionary = FrameBudget.get_stats()
	var sorted_ms: Array[float] = frame_ms.duplicate()
	sorted_ms.sort()
	var sum_ms: float = 0.0
	for v: float in frame_ms:
		sum_ms += v
	var count_f: float = float(maxi(1, frame_ms.size()))
	var avg_ms: float = sum_ms / count_f
	var avg_fps: float = 1000.0 / maxf(avg_ms, 0.001)
	var max_ms: float = sorted_ms[sorted_ms.size() - 1] if not sorted_ms.is_empty() else 0.0

	return {
		"route": route_name,
		"frames": frame_ms.size(),
		"avg_ms": snappedf(avg_ms, 0.01),
		"avg_fps": snappedf(avg_fps, 0.1),
		"p50_ms": snappedf(_percentile(sorted_ms, 0.50), 0.01),
		"p95_ms": snappedf(_percentile(sorted_ms, 0.95), 0.01),
		"p99_ms": snappedf(_percentile(sorted_ms, 0.99), 0.01),
		"max_ms": snappedf(max_ms, 0.01),
		"gt_33ms": gt_33,
		"gt_50ms": gt_50,
		"gt_100ms": gt_100,
		"render_visible": {
			"draw_calls_avg": snappedf(vis_draws_sum / count_f, 0.1),
			"draw_calls_max": vis_draws_max,
			"objects_avg": snappedf(vis_objs_sum / count_f, 0.1),
			"objects_max": vis_objs_max,
			"primitives_avg": int(round(vis_prims_sum / count_f)),
			"primitives_max": vis_prims_max,
		},
		"render_shadow": {
			"draw_calls_avg": snappedf(sh_draws_sum / count_f, 0.1),
			"draw_calls_max": sh_draws_max,
			"objects_avg": snappedf(sh_objs_sum / count_f, 0.1),
			"objects_max": sh_objs_max,
			"primitives_avg": int(round(sh_prims_sum / count_f)),
			"primitives_max": sh_prims_max,
		},
		"render_time_ms": {
			"gpu_avg": snappedf(gpu_ms_sum / count_f, 0.01),
			"gpu_max": snappedf(gpu_ms_max, 0.01),
			"cpu_avg": snappedf(cpu_ms_sum / count_f, 0.01),
			"cpu_max": snappedf(cpu_ms_max, 0.01),
		},
		"frame_budget": {
			"max_recorded_usec": int(fb_stats.get("max_recorded_usec", 0)),
			"overrun_frames": int(fb_stats.get("overrun_frames", 0)),
			"tag_max_usec": fb_stats.get("tag_max_usec", {}),
			"tag_total_usec": fb_stats.get("tag_total_usec", {}),
			"detail_max_usec": fb_stats.get("detail_max_usec", {}),
		},
	}


func _run() -> void:
	var t_boot: int = Time.get_ticks_msec()
	var main_ps: PackedScene = load("res://scenes/world/main.tscn") as PackedScene
	if main_ps == null:
		push_error("Failed to load res://scenes/world/main.tscn")
		quit(2)
		return
	var main_node: Node = main_ps.instantiate()
	root.add_child(main_node)
	await _wait_frames(3)
	if main_node.has_method("start_game"):
		main_node.call("start_game", false)

	var layer: Node = null
	for _w: int in range(240):
		await process_frame
		layer = main_node.find_child("RenewalLayer", true, false)
		if layer != null and layer.get("batch4_restyle") != null and layer.get("reality_cleaner") != null and layer.get("roads") != null and layer.get("stream") != null:
			break
	if layer == null:
		push_error("RenewalLayer not ready")
		quit(2)
		return

	var player: CharacterBody3D = layer.get("player") as CharacterBody3D
	var world: Node = layer.get("world") as Node
	var roads_node: Node = layer.get("roads") as Node
	var fairy_park: Node = layer.get("fairy_nature_park") as Node
	var safety: Node = layer.get("safety") as Node

	for _i: int in range(160):
		if player != null and bool(player.get("enabled")) and (roads_node == null or bool(roads_node.get("built"))):
			break
		await process_frame

	if player == null:
		push_error("Player missing")
		quit(2)
		return

	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	if safety != null:
		safety.set("enabled", false)

	var vp_rid: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)

	# Global warm-up so shader prewarm & initial boot settle cleanly
	await _wait_frames(WARMUP_BOOT_FRAMES)

	var invariants: Dictionary = _inspect_scene_invariants(main_node, layer)

	# 4 key traversal routes covering dense town, 96m cell+river crossing, fairy park flowers, and sky islands
	var route_defs: Array[Dictionary] = [
		{
			"name": "dense_street",
			"use_fairy": false,
			"use_authored_y": false,
			"waypoints": PackedVector3Array([
				Vector3(282.0, 4.0, 250.0),
				Vector3(220.0, 5.0, 244.0),
				Vector3(145.0, 7.0, 212.0),
				Vector3(57.0, 4.5, 96.0),
				Vector3(-95.0, 5.0, 229.0),
			]),
		},
		{
			"name": "creek_cross",
			"use_fairy": false,
			"use_authored_y": false,
			"waypoints": PackedVector3Array([
				Vector3(36.0, 4.5, 48.0),
				Vector3(96.0, 4.5, 48.0),
				Vector3(156.0, 7.5, 48.0),
				Vector3(156.0, 7.5, 112.0),
				Vector3(96.0, 4.5, 112.0),
			]),
		},
		{
			"name": "fairy_park",
			"use_fairy": true,
			"use_authored_y": false,
			"waypoints": PackedVector3Array([
				Vector3(-648.0, 5.0, 300.0),
				Vector3(-713.0, 6.2, 358.0),
				Vector3(-664.0, 5.0, 418.0),
				Vector3(-724.0, 12.0, 345.0),
				Vector3(-764.0, 53.0, 300.0),
			]),
		},
		{
			"name": "sky_islands",
			"use_fairy": false,
			"use_authored_y": true,
			"waypoints": PackedVector3Array([
				Vector3(466.0, 114.0, -496.0),
				Vector3(458.0, 115.0, -545.0),
				Vector3(490.0, 149.0, -620.0),
				Vector3(528.0, 150.0, -620.0),
				Vector3(402.0, 130.0, -532.0),
			]),
		},
	]

	var routes_out: Dictionary = {}
	var agg_avg_ms: float = 0.0
	var agg_p95_max: float = 0.0
	var agg_p99_max: float = 0.0
	var agg_max_ms: float = 0.0
	var agg_gt33: int = 0
	var agg_gt50: int = 0
	var agg_gt100: int = 0
	var agg_vis_dc: float = 0.0
	var agg_sh_dc: float = 0.0

	for rdef: Dictionary in route_defs:
		var rname: String = str(rdef["name"])
		var wps: PackedVector3Array = rdef["waypoints"] as PackedVector3Array
		var res: Dictionary = await _benchmark_route(
			rname,
			wps,
			bool(rdef["use_fairy"]),
			bool(rdef["use_authored_y"]),
			player,
			world,
			fairy_park,
			vp_rid
		)
		routes_out[rname] = res
		agg_avg_ms += float(res["avg_ms"])
		agg_p95_max = maxf(agg_p95_max, float(res["p95_ms"]))
		agg_p99_max = maxf(agg_p99_max, float(res["p99_ms"]))
		agg_max_ms = maxf(agg_max_ms, float(res["max_ms"]))
		agg_gt33 += int(res["gt_33ms"])
		agg_gt50 += int(res["gt_50ms"])
		agg_gt100 += int(res["gt_100ms"])
		var rv: Dictionary = res["render_visible"] as Dictionary
		var rs: Dictionary = res["render_shadow"] as Dictionary
		agg_vis_dc += float(rv["draw_calls_avg"])
		agg_sh_dc += float(rs["draw_calls_avg"])

	var n_routes: float = float(maxi(1, route_defs.size()))
	var overall_avg_ms: float = agg_avg_ms / n_routes
	var report: Dictionary = {
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"elapsed_sec": snappedf(float(Time.get_ticks_msec() - t_boot) * 0.001, 0.1),
		"invariants": invariants,
		"summary": {
			"overall_avg_ms": snappedf(overall_avg_ms, 0.01),
			"overall_avg_fps": snappedf(1000.0 / maxf(overall_avg_ms, 0.001), 0.1),
			"worst_p95_ms": snappedf(agg_p95_max, 0.01),
			"worst_p99_ms": snappedf(agg_p99_max, 0.01),
			"worst_max_ms": snappedf(agg_max_ms, 0.01),
			"total_gt_33ms": agg_gt33,
			"total_gt_50ms": agg_gt50,
			"total_gt_100ms": agg_gt100,
			"avg_visible_draw_calls": snappedf(agg_vis_dc / n_routes, 0.1),
			"avg_shadow_draw_calls": snappedf(agg_sh_dc / n_routes, 0.1),
		},
		"routes": routes_out,
	}

	var out_dir: String = _out_path.get_base_dir()
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(out_dir)
	var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.flush()
		f.close()
	else:
		push_error("BENCH_PERF_PROFILE failed to write: " + _out_path)
		quit(2)
		return

	var sum_d: Dictionary = report["summary"] as Dictionary
	var sh_inv: Dictionary = invariants.get("directional_shadow", {}) as Dictionary
	print("BENCH_PERF_DONE avg_fps=%.1f avg_ms=%.2f worst_p95=%.2f worst_p99=%.2f worst_max=%.2f gt33=%d gt50=%d gt100=%d vis_dc=%.1f sh_dc=%.1f sh_mode=%d split1=%.2f omni_vis=%d omni_act=%d out=%s" % [
		float(sum_d["overall_avg_fps"]),
		float(sum_d["overall_avg_ms"]),
		float(sum_d["worst_p95_ms"]),
		float(sum_d["worst_p99_ms"]),
		float(sum_d["worst_max_ms"]),
		int(sum_d["total_gt_33ms"]),
		int(sum_d["total_gt_50ms"]),
		int(sum_d["total_gt_100ms"]),
		float(sum_d["avg_visible_draw_calls"]),
		float(sum_d["avg_shadow_draw_calls"]),
		int(sh_inv.get("shadow_mode", -1)),
		float(sh_inv.get("split_1", 0.0)),
		int(invariants.get("omni_lights_visible_daytime", -1)),
		int(invariants.get("omni_lights_active_energy_daytime", -1)),
		_out_path,
	])
	_done = true
	quit(0)
