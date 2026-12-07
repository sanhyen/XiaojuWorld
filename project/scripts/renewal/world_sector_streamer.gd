extends Node
## 通用世界分区按需流式调度器与扩展底座（WorldSectorStreamer）。
## - Tier 0：核心基础设施、安全边界、统一 UI 壳、162 处星图全量静态数据与出生点周边必显内容
## - Tier 1：重型远区板块（海恩院/古坊市/云岫仙山/仙泉公园/天空群岛/珊瑚岛/望海塔/花霞主城/山海星轮）
## - 读档提级：启动前核查 precision_v1/progress.json 坐标，若位于任意 Tier 1 板块内则自动升格为 Tier 0
## - 靠近与传送保护：玩家靠近 550~600m 提速装配，跨入未完边界或 M/V/G 传送时拉起 LoadingCurtain 优先装完
## - 后台预留接口：TerrainOverrideRegistry、LAYER_VOXEL (1 << 15)、play_mode 状态机（零可见 UI 改动）

signal sector_mounted(sector_id: String)
signal sector_unregistered(sector_id: String)
signal play_mode_changed(mode: String)

const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")

const SAVE_PATH := "user://save/precision_v1/progress.json"
const DEFAULT_FRAME_BUDGET_USEC := 1500
const DEFAULT_PROXIMITY_M := 580.0
const BOUNDARY_CURTAIN_MARGIN_M := 55.0
const LAYER_VOXEL := 1 << 15

var layer: Node
var _main: Node
var _world: Node
var _player: CharacterBody3D

## sector_id -> Dictionary:
## {id, label, center, bounds, grow_bounds, min_y, max_y, anchors, priority, radius_trigger,
##  deps, steps, step_idx, on_ready, is_ready_fn, state ("pending"|"mounting"|"ready"), promoted}
var _sectors: Dictionary = {}
var _order: Array[String] = []
var _terrain_masks: Array[Dictionary] = []  # {"id", "bounds", "query"}
var _world_started := false
var _spawn_settled := false
var _spawn_frames := 0
var _promoted_ids: Dictionary = {}
var _curtain_busy := false
var _all_flushed := false
var _bg_paused := false
var _play_mode := "roam"
const TIER1_PRELOAD_PATHS := [
	"res://data/renewal/yuushya_props_kit_v10.res",
	"res://scripts/renewal/island_arch_rebuild.gd",
	"res://scripts/renewal/coral_landscape.gd",
	"res://data/renewal/coral_art_cache_v10.res",
	"res://scripts/renewal/haien_park/haien_park_manager.gd",
	"res://data/renewal/haien_hero_kit_v10.res",
	"res://scripts/renewal/ancient_bazaar/bazaar_manager.gd",
	"res://data/renewal/bazaar_asset_kit_v5.res",
	"res://scripts/renewal/castle_main_hub.gd",
	"res://scripts/renewal/grand_observatory_tower.gd",
	"res://scripts/renewal/ferris_wheel.gd",
	"res://data/renewal/island_col_v10.res",
	"res://data/renewal/palace_traversal_s2.scn",
	"res://data/renewal/s1_landform_terraced.scn",
	"res://data/renewal/s2_cliffs_terraced.scn",
	"res://data/renewal/s2_foliage_voxel.scn",
	"res://data/renewal/s2_pool_beds.scn",
	"res://scripts/renewal/fairy_nature_park.gd",
	"res://scripts/renewal/sky_expansion.gd",
	"res://data/renewal/route_art_cache_v11.res",
	"res://data/renewal/sky_island_art_v10.res",
	"res://data/renewal/sky_rock_kit_v10.res",
]

var _mount_cooldown := 0
var _preload_started := false
var _preload_cursor := 0
var _preload_active_path := ""


func load_preloaded(path: String) -> Resource:
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		var r := ResourceLoader.load_threaded_get(path)
		if r != null:
			return r
	return ResourceLoader.load(path)


func setup(p_layer: Node) -> void:
	layer = p_layer
	if layer != null:
		_main = layer.get("main") as Node
		_world = layer.get("world") as Node
		_player = layer.get("player") as CharacterBody3D


func _start_threaded_preloads() -> void:
	if _preload_started:
		return
	_preload_started = true
	_preload_cursor = 0
	_preload_active_path = ""
	_pump_threaded_preloads()


func _pump_threaded_preloads() -> void:
	if not _preload_active_path.is_empty():
		var st := ResourceLoader.load_threaded_get_status(_preload_active_path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_preload_active_path = ""
	while _preload_cursor < TIER1_PRELOAD_PATHS.size():
		var p := str(TIER1_PRELOAD_PATHS[_preload_cursor])
		_preload_cursor += 1
		if ResourceLoader.exists(p):
			var st := ResourceLoader.load_threaded_get_status(p)
			if st != ResourceLoader.THREAD_LOAD_LOADED and st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				ResourceLoader.load_threaded_request(p, "", false)
			_preload_active_path = p
			return


# ==============================================================================
# 未来扩展后台预留接口（零 UI 侵扰）
# ==============================================================================

func get_voxel_collision_layer() -> int:
	return LAYER_VOXEL


func get_play_mode() -> String:
	return _play_mode


func set_play_mode(mode: String) -> void:
	var clean := mode if mode in ["roam", "sandbox_build"] else "roam"
	if clean == _play_mode:
		return
	_play_mode = clean
	play_mode_changed.emit(_play_mode)


func register_terrain_mask(mask_id: String, bounds_xz: Rect2, query: Callable) -> void:
	unregister_terrain_mask(mask_id)
	_terrain_masks.append({
		"id": mask_id,
		"bounds": bounds_xz,
		"query": query,
	})


func unregister_terrain_mask(mask_id: String) -> void:
	for i in range(_terrain_masks.size() - 1, -1, -1):
		if str(_terrain_masks[i]["id"]) == mask_id:
			_terrain_masks.remove_at(i)


func is_reclaimed_land(xz: Vector2) -> bool:
	for entry in _terrain_masks:
		var r: Rect2 = entry["bounds"] as Rect2
		if r.has_area() and not r.has_point(xz):
			continue
		var cb: Callable = entry["query"] as Callable
		if cb.is_valid() and bool(cb.call(xz)):
			return true
	return false


func extend_world_bounds(extra: Dictionary) -> void:
	if layer != null and layer.has_method("extend_world_bounds"):
		layer.call("extend_world_bounds", extra)


# ==============================================================================
# 分区注册与存档出生点提级
# ==============================================================================

func register_sector(def: Dictionary) -> void:
	var sid := str(def.get("id", ""))
	if sid.is_empty():
		return
	var bounds: Rect2 = def.get("bounds", Rect2()) as Rect2
	var steps_arr: Array[Callable] = []
	var raw_steps: Variant = def.get("steps", [])
	if raw_steps is Array:
		for s in (raw_steps as Array):
			if s is Callable and (s as Callable).is_valid():
				steps_arr.append(s as Callable)
	var single_fn: Variant = def.get("mount_fn", Callable())
	if steps_arr.is_empty() and single_fn is Callable and (single_fn as Callable).is_valid():
		steps_arr.append(single_fn as Callable)

	var anchors: Array[Vector3] = []
	var raw_anchors: Variant = def.get("anchors", [])
	if raw_anchors is Array:
		for a in (raw_anchors as Array):
			if a is Vector3:
				anchors.append(a as Vector3)

	var deps: Array[String] = []
	var raw_deps: Variant = def.get("deps", [])
	if raw_deps is Array:
		for d in (raw_deps as Array):
			deps.append(str(d))

	var prereqs: Array[String] = []
	var raw_pre: Variant = def.get("prereqs", [])
	if raw_pre is Array:
		for p in (raw_pre as Array):
			var ps := str(p)
			if not ps.is_empty():
				prereqs.append(ps)

	var rec := {
		"id": sid,
		"label": str(def.get("label", sid)),
		"center": def.get("center", Vector3.ZERO) as Vector3,
		"bounds": bounds,
		"min_y": float(def.get("min_y", -9999.0)),
		"max_y": float(def.get("max_y", 9999.0)),
		"anchors": anchors,
		"priority": int(def.get("priority", 100)),
		"radius_trigger": float(def.get("radius_trigger", DEFAULT_PROXIMITY_M)),
		"deps": deps,
		"prereqs": prereqs,
		"steps": steps_arr,
		"step_idx": 0,
		"on_ready": def.get("on_ready_fn", Callable()) as Callable,
		"is_ready_fn": def.get("is_ready_fn", Callable()) as Callable,
		"state": "pending",
		"promoted": _promoted_ids.has(sid),
		"ambient_only": bool(def.get("ambient_only", false)),
		"defer_while_moving": bool(def.get("defer_while_moving", false)),
	}
	_sectors[sid] = rec
	if not _order.has(sid):
		_order.append(sid)
	_sort_order()


func unregister_sector(sid: String) -> void:
	if _sectors.has(sid):
		_sectors.erase(sid)
		_order.erase(sid)
		sector_unregistered.emit(sid)


func _sort_order() -> void:
	_order.sort_custom(func(a: String, b: String) -> bool:
		var pa := int((_sectors.get(a, {}) as Dictionary).get("priority", 100))
		var pb := int((_sectors.get(b, {}) as Dictionary).get("priority", 100))
		return pa < pb
	)


func is_sector_ready(sid: String) -> bool:
	if not _sectors.has(sid):
		return false
	var rec: Dictionary = _sectors[sid]
	if str(rec["state"]) == "ready":
		return true
	var fn: Callable = rec["is_ready_fn"]
	if fn.is_valid() and bool(fn.call()):
		rec["state"] = "ready"
		return true
	return false


func promote_sector(sid: String) -> void:
	if _promoted_ids.has(sid):
		return
	_promoted_ids[sid] = true
	if _sectors.has(sid):
		var rec: Dictionary = _sectors[sid]
		rec["promoted"] = true
		for dep in (rec["deps"] as Array):
			promote_sector(str(dep))


func check_save_spawn_promotion() -> Array[String]:
	var promoted: Array[String] = []
	if not FileAccess.file_exists(SAVE_PATH):
		return promoted
	var txt := FileAccess.get_file_as_string(SAVE_PATH)
	if txt.is_empty():
		return promoted
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return promoted
	var raw_payload: Variant = (parsed as Dictionary).get("payload", parsed)
	if raw_payload is String:
		raw_payload = JSON.parse_string(raw_payload as String)
	if not (raw_payload is Dictionary):
		return promoted
	var payload := raw_payload as Dictionary
	var pos_arr: Variant = payload.get("position", [])
	if not (pos_arr is Array) or (pos_arr as Array).size() < 3:
		return promoted
	var arr := pos_arr as Array
	var saved_pos := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	if Vector2(saved_pos.x - 289.0, saved_pos.z - 248.0).length() > 180.0:
		promote_sector("far_infra")
		promoted.append("far_infra")
	for sid in _order:
		if _matches_pos(_sectors[sid] as Dictionary, saved_pos, 35.0):
			promote_sector(sid)
			promoted.append(sid)
	if not promoted.is_empty():
		print("SECTOR_SAVE_PROMOTED pos=%s sectors=%s" % [str(saved_pos), ",".join(promoted)])
	return promoted


func mount_tier0_promoted_sync() -> void:
	for sid in _order:
		var rec: Dictionary = _sectors[sid]
		if bool(rec["promoted"]) or _promoted_ids.has(sid):
			mount_sector_sync(sid)


func mount_sector_sync(sid: String) -> void:
	if not _sectors.has(sid):
		return
	var rec: Dictionary = _sectors[sid]
	if is_sector_ready(sid):
		return
	for dep in (rec["deps"] as Array):
		mount_sector_sync(str(dep))
	rec["state"] = "mounting"
	var steps: Array = rec["steps"]
	var idx: int = int(rec["step_idx"])
	var guard := 0
	while idx < steps.size() and guard < 400:
		guard += 1
		var cb: Callable = steps[idx] as Callable
		var advance := true
		if cb.is_valid():
			var res: Variant = cb.call()
			if res is bool and not (res as bool):
				advance = false
		if advance:
			idx += 1
			rec["step_idx"] = idx
	_finalize_sector(rec)


func _prereqs_ready(rec: Dictionary) -> bool:
	var prereqs: Array = rec.get("prereqs", [])
	for p in prereqs:
		var ps := str(p)
		if ps.is_empty() or not ResourceLoader.exists(ps):
			continue
		var st := ResourceLoader.load_threaded_get_status(ps)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return true


func _step_sector_once(rec: Dictionary) -> bool:
	for dep in (rec["deps"] as Array):
		var dep_id := str(dep)
		if _sectors.has(dep_id) and not is_sector_ready(dep_id):
			var drec: Dictionary = _sectors[dep_id]
			return _step_sector_once(drec)
	if str(rec["state"]) == "ready":
		return false
	if str(rec["state"]) == "finalizing":
		_finalize_sector(rec)
		return true
	if not _prereqs_ready(rec):
		return false
	rec["state"] = "mounting"
	var steps: Array = rec["steps"]
	var idx: int = int(rec["step_idx"])
	if idx < steps.size():
		var cb: Callable = steps[idx] as Callable
		var advance := true
		if cb.is_valid():
			var res: Variant = cb.call()
			if res is bool and not (res as bool):
				advance = false
		if advance:
			idx += 1
			rec["step_idx"] = idx
	if idx >= steps.size():
		rec["state"] = "finalizing"
	return true


func _finalize_sector(rec: Dictionary) -> void:
	var sid := str(rec["id"])
	if str(rec["state"]) == "ready":
		return
	rec["state"] = "ready"
	var on_r: Callable = rec["on_ready"]
	if on_r.is_valid():
		on_r.call()
	_sync_cross_sector_systems(sid)
	sector_mounted.emit(sid)
	print("SECTOR_MOUNTED id=%s label=%s" % [sid, str(rec["label"])])


func _mounted_node_for_sector(sid: String) -> Node:
	if layer == null:
		return null
	match sid:
		"twin_islands": return layer.get("coral_landscape") as Node
		"haien_park": return layer.get("haien_park") as Node
		"ancient_bazaar": return layer.get("ancient_bazaar") as Node
		"castle_hub": return layer.get("castle_hub") as Node
		"grand_tower": return layer.get("grand_tower") as Node
		"ferris_wheel": return layer.get("wheel") as Node
		"sky_island": return layer.get("sky_island") as Node
		"fairy_nature_park": return layer.get("fairy_nature_park") as Node
		"sky_expansion": return layer.get("sky_expansion") as Node
	return null


func _sync_cross_sector_systems(sid: String) -> void:
	if layer == null:
		return
	if sid == "world_life":
		var b4w: Variant = layer.get("batch4_restyle")
		if b4w is Node and is_instance_valid(b4w) and b4w.has_method("on_external_sector_mounted"):
			b4w.call("on_external_sector_mounted", layer.get("main"), sid)
		return
	if sid == "scenic_ambience":
		return
	if sid == "sky_island":
		var pr: Variant = layer.get("pilot_restyle")
		if pr is Node and is_instance_valid(pr) and pr.has_method("apply_island_and_sky_late"):
			pr.call("apply_island_and_sky_late")
	elif sid == "sky_expansion":
		var b2: Variant = layer.get("batch2_restyle")
		if b2 is Node and is_instance_valid(b2) and b2.has_method("apply_sky_expansion_late"):
			b2.call("apply_sky_expansion_late")
	if sid in ["haien_park", "ancient_bazaar", "sky_island", "sky_expansion"]:
		var atmo: Variant = layer.get("restyle_atmosphere")
		if atmo is Node and is_instance_valid(atmo) and atmo.has_method("resync_active_preset"):
			atmo.call("resync_active_preset")
	var mounted_node := _mounted_node_for_sector(sid)
	var b3: Variant = layer.get("batch3_restyle")
	if b3 is Node and is_instance_valid(b3) and b3.has_method("on_external_sector_mounted"):
		b3.call("on_external_sector_mounted", mounted_node, sid)
	var b4: Variant = layer.get("batch4_restyle")
	if b4 is Node and is_instance_valid(b4) and b4.has_method("on_external_sector_mounted"):
		b4.call("on_external_sector_mounted", mounted_node, sid)
	if sid in ["twin_islands", "haien_park", "ancient_bazaar"]:
		var rg: Variant = layer.get("road_guidance")
		if rg is Node and is_instance_valid(rg) and rg.has_method("refresh_sector_routes"):
			rg.call("refresh_sector_routes")


# ==============================================================================
# 传送按需补齐 & 全量解锁（供 map_marker / overhead_view / QA 使用）
# ==============================================================================

func find_sectors_for_pos(world_pos: Vector3, margin: float = 120.0) -> Array[String]:
	var hits: Array[String] = []
	for sid in _order:
		var rec: Dictionary = _sectors[sid]
		if not is_sector_ready(sid) and _matches_pos(rec, world_pos, margin):
			hits.append(sid)
	return hits


func ensure_sector_at(world_pos: Vector3, label: String = "") -> void:
	if layer != null:
		var thm: Variant = layer.get("themes")
		if thm is Node and is_instance_valid(thm) and thm.has_method("flush_all"):
			thm.call("flush_all")
		var rds: Variant = layer.get("roads")
		if rds is Node and is_instance_valid(rds) and rds.has_method("ensure_support_near"):
			rds.call("ensure_support_near", world_pos, 240.0)
		var rvs: Variant = layer.get("rivers")
		if rvs is Node and is_instance_valid(rvs) and rvs.has_method("flush_all_colliders"):
			rvs.call("flush_all_colliders")
	var targets := find_sectors_for_pos(world_pos, 140.0)
	if targets.is_empty():
		return
	var curtain: Variant = layer.get("loading_curtain") if layer != null else null
	var showed_curtain := false
	if curtain is CanvasLayer and is_instance_valid(curtain) and not bool(curtain.get("_shown")):
		var title := label if not label.is_empty() else str((_sectors[targets[0]] as Dictionary).get("label", "目标板块"))
		await curtain.call("raise_curtain", title, "正在按需装配周边景致…")
		showed_curtain = true
	var t0 := Time.get_ticks_msec()
	for sid in targets:
		mount_sector_sync(sid)
		await get_tree().process_frame
	var dt := Time.get_ticks_msec() - t0
	if dt < 280 and showed_curtain:
		await get_tree().process_frame
	if showed_curtain and curtain is CanvasLayer and is_instance_valid(curtain):
		await curtain.call("lower_curtain", 0.12)


func ensure_all_ready() -> void:
	if layer != null:
		var thm: Variant = layer.get("themes")
		if thm is Node and is_instance_valid(thm) and thm.has_method("flush_all"):
			thm.call("flush_all")
		var rds: Variant = layer.get("roads")
		if rds is Node and is_instance_valid(rds) and rds.has_method("flush_all_supports"):
			rds.call("flush_all_supports")
		var rvs: Variant = layer.get("rivers")
		if rvs is Node and is_instance_valid(rvs) and rvs.has_method("flush_all_colliders"):
			rvs.call("flush_all_colliders")
	if _all_flushed:
		return
	for sid in _order:
		if not is_sector_ready(sid):
			mount_sector_sync(sid)
	_all_flushed = true
	var sd: Variant = layer.get("stream_dispatcher") if layer != null else null
	if sd is Node and is_instance_valid(sd) and sd.has_method("flush_all"):
		sd.call("flush_all")


# ==============================================================================
# 空间判定与后台微预算渐进装配
# ==============================================================================

func _matches_pos(rec: Dictionary, pos: Vector3, margin: float) -> bool:
	if bool(rec.get("ambient_only", false)):
		return false
	var min_y := float(rec["min_y"])
	var max_y := float(rec["max_y"])
	if min_y > -9000.0 and pos.y < min_y - 25.0:
		return false
	if max_y < 9000.0 and pos.y > max_y:
		return false
	var r: Rect2 = rec["bounds"] as Rect2
	if r.has_area():
		var grown := r.grow(margin)
		if grown.has_point(Vector2(pos.x, pos.z)):
			return true
	for a in (rec["anchors"] as Array):
		var av := a as Vector3
		if Vector2(pos.x - av.x, pos.z - av.z).length() <= float(rec["radius_trigger"]) + margin * 0.25:
			return true
	var c := rec["center"] as Vector3
	return Vector2(pos.x - c.x, pos.z - c.z).length() <= margin


func _dist_xz_to_sector(rec: Dictionary, ppos: Vector3) -> float:
	var best := INF
	var r: Rect2 = rec["bounds"] as Rect2
	if r.has_area():
		var dx := 0.0
		if ppos.x < r.position.x:
			dx = r.position.x - ppos.x
		elif ppos.x > r.end.x:
			dx = ppos.x - r.end.x
		var dz := 0.0
		if ppos.z < r.position.y:
			dz = r.position.y - ppos.z
		elif ppos.z > r.end.y:
			dz = ppos.z - r.end.y
		best = minf(best, sqrt(dx * dx + dz * dz))
	for a in (rec["anchors"] as Array):
		var av := a as Vector3
		best = minf(best, Vector2(ppos.x - av.x, ppos.z - av.z).length())
	if best == INF:
		var c := rec["center"] as Vector3
		best = Vector2(ppos.x - c.x, ppos.z - c.z).length()
	if ppos.y < float(rec["min_y"]) - 30.0:
		best = maxf(best, (float(rec["min_y"]) - ppos.y) * 7.5)
	return best


func get_sector_states() -> Dictionary:
	var out := {}
	for sid in _order:
		var rec: Dictionary = _sectors[sid]
		out[sid] = {
			"state": str(rec["state"]),
			"step": int(rec["step_idx"]),
			"total_steps": (rec["steps"] as Array).size(),
			"promoted": bool(rec["promoted"]),
		}
	return out


func _process(_delta: float) -> void:
	if _bg_paused or _all_flushed or layer == null:
		return
	if _main == null:
		_main = layer.get("main") as Node
	if _player == null:
		_player = layer.get("player") as CharacterBody3D
	if _main == null or not bool(_main.get("active_game")):
		return
	if _player == null or not is_instance_valid(_player) or not bool(_player.get("enabled")):
		return

	if not _spawn_settled:
		_spawn_frames += 1
		# First frame after player becomes enabled (including Continue teleport):
		if _spawn_frames == 1:
			var first_hits := find_sectors_for_pos(_player.global_position, 0.0)
			if not first_hits.is_empty():
				for sid in first_hits:
					var rec: Dictionary = _sectors[sid]
					if _matches_pos(rec, _player.global_position, 0.0):
						mount_sector_sync(sid)
		# Wait ~25 frames for opening frame & shader settle before background Tier 1 slices begin
		if _spawn_frames < 25:
			return
		_spawn_settled = true
		_start_threaded_preloads()

	if _curtain_busy:
		return

	var ppos := _player.global_position
	var vel_xz2 := _player.velocity.x * _player.velocity.x + _player.velocity.z * _player.velocity.z
	var key_moving := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D)
	var is_moving := vel_xz2 > 0.25 or key_moving
	var vel_lead := _player.velocity * 1.4 if vel_xz2 > 9.0 else Vector3.ZERO
	var probe_pos := ppos + Vector3(vel_lead.x, 0.0, vel_lead.z)

	# 1. If player crosses closely into an unmounted sector boundary (moving or flying fast), raise lightweight curtain
	for sid in _order:
		var rec: Dictionary = _sectors[sid]
		if is_sector_ready(sid):
			continue
		if _matches_pos(rec, ppos, BOUNDARY_CURTAIN_MARGIN_M):
			_curtain_busy = true
			call_deferred("_raise_curtain_and_mount", sid, str(rec["label"]))
			return

	# 2. Throttle background Tier 1 slicing smoothly under ~1.5ms budget
	_pump_threaded_preloads()
	if _mount_cooldown > 0:
		_mount_cooldown -= 1
		return
	if not FrameBudget.has_budget(300, DEFAULT_FRAME_BUDGET_USEC, "sector_streamer"):
		return

	# Pick nearest unmounted sector (within proximity trigger first, then priority order)
	var best_sid := ""
	var best_score := INF
	var best_dist := INF
	for sid in _order:
		var rec: Dictionary = _sectors[sid]
		if is_sector_ready(sid):
			continue
		if bool(rec.get("ambient_only", false)):
			if is_moving and (bool(rec.get("defer_while_moving", false)) or sid == "world_life"):
				continue
			var ascore := -1000.0 + float(rec["priority"])
			if ascore < best_score:
				best_score = ascore
				best_sid = sid
				best_dist = 0.0
			continue
		var d := minf(_dist_xz_to_sector(rec, ppos), _dist_xz_to_sector(rec, probe_pos))
		var trig := float(rec["radius_trigger"])
		# While actively walking, don't block main thread on background builds unless closely approaching sector boundary (<95m)
		if is_moving and d > 95.0:
			continue
		var score := d if d <= trig else (10000.0 + float(rec["priority"]) * 100.0 + d * 0.1)
		if score < best_score:
			best_score = score
			best_sid = sid
			best_dist = d

	if best_sid.is_empty():
		var any_pending := false
		for sid in _order:
			if not is_sector_ready(sid):
				any_pending = true
				break
		if not any_pending:
			_all_flushed = true
		return

	var span := FrameBudget.begin_span()
	var did_work := _step_sector_once(_sectors[best_sid] as Dictionary)
	var spent := FrameBudget.end_span(span, "sector_streamer")
	if not did_work:
		_mount_cooldown = 2
	elif spent > 35000:
		_mount_cooldown = 8 if is_moving else 3
	elif spent > 15000:
		_mount_cooldown = 5 if is_moving else 2
	elif spent > 5000:
		_mount_cooldown = 3 if is_moving else 1
	else:
		_mount_cooldown = 1


func _raise_curtain_and_mount(sid: String, label: String) -> void:
	if not _sectors.has(sid) or is_sector_ready(sid):
		_curtain_busy = false
		return
	var curtain: Variant = layer.get("loading_curtain") if layer != null else null
	var showed := false
	if curtain is CanvasLayer and is_instance_valid(curtain):
		await curtain.call("raise_curtain", label, "正在装载前方景区…")
		showed = true
	mount_sector_sync(sid)
	await get_tree().process_frame
	if showed and curtain is CanvasLayer and is_instance_valid(curtain):
		await curtain.call("lower_curtain", 0.12)
	_curtain_busy = false
