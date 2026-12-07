extends Node
## 新版星图、俯视和导览共用的安全传送管线。
## 传送期间升起轻量级 LoadingCurtain，预载流式区块与周边重塑/碰撞，并用螺旋+路面兜底寻找安全落点。

const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")
const LoadingCurtain = preload("res://scripts/renewal/loading_curtain.gd")

var layer: Node
var travelling := false
var last_destination := Vector3.ZERO
var last_success := false
var curtain: CanvasLayer
var extra_markers: Array[Dictionary] = []

var _landing_capsule: CapsuleShape3D
var _curtain_owned := false
const REGION_RADIUS := 184.0
const GROUND_LANDING_RADIUS := 72.0
const GROUND_TRAVEL_TIMEOUT_MS := 8000


func setup(owner_layer: Node) -> void:
	layer = owner_layer
	_ensure_curtain()


func _ensure_curtain() -> void:
	if curtain != null and is_instance_valid(curtain):
		return
	if layer != null and layer.get("loading_curtain") is CanvasLayer:
		curtain = layer.get("loading_curtain") as CanvasLayer
		_curtain_owned = false
		return
	curtain = LoadingCurtain.new()
	curtain.name = "LoadingCurtain"
	add_child(curtain)
	curtain.setup(layer)
	_curtain_owned = true


## 供 @skyislands 等外部模块登记地图传送锚点。
func register_marker(id: String, pos: Vector3, label: String = "", color: Color = Color(0.95, 0.85, 0.55)) -> void:
	var clean_label := label if not label.is_empty() else id
	for i in range(extra_markers.size()):
		if String(extra_markers[i].get("id", "")) == id:
			extra_markers[i] = {"id": id, "pos": pos, "label": clean_label, "color": color}
			return
	extra_markers.append({"id": id, "pos": pos, "label": clean_label, "color": color})


func register_markers(entries: Array) -> void:
	for entry in entries:
		if entry is Dictionary:
			var d := entry as Dictionary
			var id := String(d.get("id", d.get("name", "")))
			if id.is_empty():
				continue
			var pos_v: Variant = d.get("pos", d.get("p", d.get("from", d.get("to", null))))
			var pos := Vector3.ZERO
			if pos_v is Vector3:
				pos = pos_v as Vector3
			elif pos_v is Array and (pos_v as Array).size() >= 3:
				var pa := pos_v as Array
				pos = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
			else:
				pos = Vector3(float(d.get("x", 0.0)), float(d.get("y", 0.0)), float(d.get("z", 0.0)))
			var col := Color(0.95, 0.85, 0.55)
			var col_v: Variant = d.get("color", null)
			if col_v is Color:
				col = col_v as Color
			elif col_v is String and not String(col_v).is_empty():
				col = Color.from_string(String(col_v), col)
			register_marker(id, pos, String(d.get("label", d.get("name", id))), col)


func clear_registered_markers() -> void:
	extra_markers.clear()


func get_registered_markers() -> Array[Dictionary]:
	return extra_markers.duplicate()


func travel_to(target:Vector3,label:String) -> void:
	last_success=false
	var bounds:Array=layer.world.get("spec").bay_layout.bounds
	if target.x<float(bounds[0]) or target.x>float(bounds[1]) or target.z<float(bounds[2]) or target.z>float(bounds[3]):
		layer.main.call("notify","请选择世界边界内的地点")
		return
	if travelling:return
	if bool(layer.player.get_meta("sky_lift_attached", false)):return
	if layer.travel_play != null and layer.travel_play.in_flight:return
	if label in ["海风站","安全入口"] and Vector2(target.x-292,target.z-252).length()<10:
		target=Vector3(289.0,3.675,248.0)

	_ensure_curtain()
	travelling=true
	last_success=false
	var player:CharacterBody3D=layer.player
	var boat: Node = player.get("boat_controller")
	FrameBudget.set_curtain_burst(true, FrameBudget.CURTAIN_BUDGET_USEC, GROUND_TRAVEL_TIMEOUT_MS)

	# 1. 原生缆车/滑翔交通态分支
	if layer.travel_play!=null and layer.travel_play.native_transport_active():
		var transport:Node=layer.travel_play.native_transport_controller()
		var old_physics:=transport.is_physics_processing();var old_process:=transport.is_processing()
		transport.set_physics_process(false);transport.set_process(false)
		await curtain.raise_curtain(label, "正在预载目的地…")
		var wss1: Variant = layer.get("world_sector_streamer")
		if wss1 is Node and is_instance_valid(wss1) and wss1.has_method("ensure_sector_at"):
			await wss1.call("ensure_sector_at", target, label)
		layer.world.call("prepare_region",target,REGION_RADIUS)
		var arrival:=await _wait_for_landing(player,target,36)
		transport.set_physics_process(old_physics);transport.set_process(old_process)
		if arrival==Vector3.INF:
			FrameBudget.set_curtain_burst(false)
			await curtain.lower_curtain(0.10)
			travelling=false
			layer.main.call("notify","目的地没有安全落点，已保留当前缆车旅程")
			return
		if not layer.travel_play.release_native_transport_for_travel():
			FrameBudget.set_curtain_burst(false)
			await curtain.lower_curtain(0.10)
			travelling=false
			layer.main.call("notify","请先完成下缆车，再进行旅行")
			return
		_finish_travel(arrival,label)
		await _settle_player_on_floor(player, true)
		FrameBudget.set_curtain_burst(false)
		await curtain.lower_curtain(0.10)
		travelling=false
		return

	# 2. 原生船只分支
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty():
		var boat_physics:=boat.is_physics_processing();var boat_process:=boat.is_processing()
		var rider_physics:=player.is_physics_processing()
		boat.set_physics_process(false);boat.set_process(false);player.set_physics_process(false)
		await curtain.raise_curtain(label, "正在寻找安全靠岸点…")
		var wss2: Variant = layer.get("world_sector_streamer")
		if wss2 is Node and is_instance_valid(wss2) and wss2.has_method("ensure_sector_at"):
			await wss2.call("ensure_sector_at", target, label)
		layer.world.call("prepare_region",target,REGION_RADIUS)
		var dock_landing := await _wait_for_landing(player,target,36)
		boat.set_physics_process(boat_physics);boat.set_process(boat_process);player.set_physics_process(rider_physics)
		if dock_landing == Vector3.INF:
			FrameBudget.set_curtain_burst(false)
			await curtain.lower_curtain(0.10)
			travelling = false
			layer.main.call("notify","没有找到安全上岸点，仍在原船上")
			return
		await boat.call("leave_for_travel")
		if not str(boat.get("kind")).is_empty():
			FrameBudget.set_curtain_burst(false)
			await curtain.lower_curtain(0.10)
			travelling = false
			layer.main.call("notify","离船未完成，请先靠岸下船")
			return
		_finish_travel(dock_landing,label)
		await _settle_player_on_floor(player, true)
		FrameBudget.set_curtain_burst(false)
		await curtain.lower_curtain(0.10)
		travelling = false
		return

	# 3. 常规步行传送分支（全程无阻塞分帧预热）
	var origin:=player.global_position
	if layer.travel_play != null:layer.travel_play.release_motion_for_travel()
	await curtain.raise_curtain(label, "正在预载周边区块与碰撞…")
	var wss3: Variant = layer.get("world_sector_streamer")
	if wss3 is Node and is_instance_valid(wss3) and wss3.has_method("ensure_sector_at"):
		await wss3.call("ensure_sector_at", target, label)
	var has_ext_lock: bool = (layer.travel_play != null and layer.travel_play.has_method("_has_external_physics_lock") and bool(layer.travel_play.call("_has_external_physics_lock", true))) \
		or (layer.overhead != null and bool(layer.overhead.get("enabled")))
	var was_physics: bool = player.is_physics_processing() or not has_ext_lock
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	layer.world.call("prepare_region", target, REGION_RADIUS)
	layer.teleport(target + Vector3(0, 0.35, 0))
	_reset_interpolation_tree(player)

	var landing := await _wait_for_landing(player, target, 36)
	if landing != Vector3.INF:
		_finish_travel(landing, label)
		await _settle_player_on_floor(player, was_physics)
	else:
		layer.teleport(origin)
		_reset_interpolation_tree(player)
		player.set_physics_process(was_physics)
		layer.main.call("notify","此处没有安全落点，请选择附近道路或地点入口")
	FrameBudget.set_curtain_burst(false)
	await curtain.lower_curtain(0.10)
	travelling=false
	print("MAP_TRAVEL success=",last_success," target=",target," arrival=",player.global_position)


func _wait_for_landing(player: CharacterBody3D, target: Vector3, max_frames: int) -> Vector3:
	if _landing_capsule == null:
		_landing_capsule = CapsuleShape3D.new()
		_landing_capsule.radius = 0.33
		_landing_capsule.height = 1.65

	var start_ms := Time.get_ticks_msec()
	var settled_phys := 0
	var tree := get_tree()
	var is_sky_target := _is_floating_island_destination(target)
	var wait_radius := 56.0 if is_sky_target else REGION_RADIUS
	var first_deadline := start_ms + (700 if is_sky_target else 3200)
	var hard_deadline := start_ms + (1150 if is_sky_target else GROUND_TRAVEL_TIMEOUT_MS)
	var total_steps := maxi(max_frames * 15, 600)
	var phase := ""
	var hide: Node = layer.get("hide_original") as Node
	var ground_ready := false
	for step in range(total_steps):
		if tree != null:
			await tree.process_frame
		# Prewarm the full viewing radius while the curtain is up. Readiness
		# depends on the landing area, where collision can affect the player.
		var stream_ready := true
		if layer.stream != null and layer.stream.has_method("ready_near"):
			var landing_radius := wait_radius if is_sky_target else GROUND_LANDING_RADIUS
			stream_ready = bool(layer.stream.call("ready_near", target, landing_radius))
		var obstacles_pending := false
		if not is_sky_target and stream_ready and is_instance_valid(hide):
			obstacles_pending = not bool(hide.call("prepare_landing_collisions", target, GROUND_LANDING_RADIUS))
		var pending_work := _flush_near_subsystems(target, wait_radius)
		ground_ready = stream_ready and not obstacles_pending
		var now := Time.get_ticks_msec()
		if not is_sky_target and now - start_ms < 450:
			pending_work = _landing_art_pending(target) or pending_work
		if not is_sky_target and not ground_ready and now >= hard_deadline:
			print("MAP_TRAVEL_NOT_READY target=", target, " region=", stream_ready, " collision_cleanup_pending=", obstacles_pending)
			return Vector3.INF
		var required_wait := not ground_ready if not is_sky_target else not stream_ready
		if now < hard_deadline and (now - start_ms < 60 or required_wait or (pending_work and now < first_deadline)):
			settled_phys = 0
			if not stream_ready and phase != "stream":
				phase = "stream"
				curtain.update_status("正在加载地形与碰撞…")
			elif stream_ready and phase != "cleanup":
				phase = "cleanup"
				curtain.update_status("正在整理落点周边道路…")
			continue
		if phase != "validate":
			phase = "validate"
			curtain.update_status("正在校验安全落点…")
		# Wait 2 physics ticks after stream settles so PhysicsServer3D shapes sync
		if settled_phys < 2 and step < total_steps - 4:
			settled_phys += 1
			if tree != null:
				await tree.physics_frame
			continue
		var found := _find_safe_landing(player, target)
		if found != Vector3.INF:
			return found
		if now >= hard_deadline:
			break
	return _find_safe_landing(player, target) if is_sky_target or ground_ready else Vector3.INF


func _is_floating_island_destination(target: Vector3) -> bool:
	var sky_exp: Node = layer.get("sky_expansion") as Node
	if sky_exp == null:
		return false
	var island_landing: Vector3 = sky_exp.call("landing", Vector2(target.x, target.z))
	if island_landing != Vector3.INF and absf(target.y - island_landing.y) <= 32.0:
		return true
	if target.y > 85.0:
		# Recognize NE floating-island docks (sky_whale_dock, sky_west_landing, sky_cloud6_dock,
		# sky_moon_south, sky_ferry_pier, sky_star_dais), palace galleries, and Conn 2 relay platforms,
		# while keeping ground mountains (e.g. mountain_north_slope y~59m) on the ground landing path.
		if target.x >= 70.0 and target.x <= 640.0 and target.z <= -375.0 and target.z >= -740.0:
			return true
		if sky_exp.has_method("contains_extra") and bool(sky_exp.call("contains_extra", target)):
			return true
		if layer.get("surfaces") != null and layer.surfaces.has_method("contains") and bool(layer.surfaces.call("contains", target)):
			return true
	return false

func _landing_art_pending(target: Vector3) -> bool:
	if layer.get("batch4_restyle") == null or layer.stream == null:
		return false
	var center := Vector2i(floori(target.x / 96.0), floori(target.z / 96.0))
	var cell: Node = layer.stream.get_node_or_null("Cell_%d_%d" % [center.x, center.y])
	if cell != null and not cell.has_meta("b4_cell_done"):
		return true
	return false


func _flush_near_subsystems(center: Vector3, radius: float) -> bool:
	if layer == null:
		return false
	var pending := false
	var ho: Node = layer.get("hide_original") as Node
	if ho != null:
		if ho.has_method("flush_near_budgeted"):
			ho.call("flush_near_budgeted", center, radius, 4500)
		if ho.has_method("has_pending"):
			pending = bool(ho.call("has_pending")) or pending
	var riv: Node = layer.get("rivers") as Node
	if riv != null and riv.has_method("flush_near_budgeted"):
		pending = bool(riv.call("flush_near_budgeted", center, radius, 2500)) or pending
	var b3: Node = layer.get("batch3_restyle") as Node
	if b3 != null:
		if b3.has_method("flush_near_budgeted"):
			pending = bool(b3.call("flush_near_budgeted", center, radius, 4500)) or pending
		if b3.has_method("has_near_pending"):
			pending = bool(b3.call("has_near_pending", center, radius)) or pending
	var b4: Node = layer.get("batch4_restyle") as Node
	if b4 != null:
		if b4.has_method("flush_near_budgeted"):
			pending = bool(b4.call("flush_near_budgeted", center, radius, 3000)) or pending
		if b4.has_method("has_near_pending"):
			pending = bool(b4.call("has_near_pending", center, radius)) or pending
	var rc: Node = layer.get("reality_cleaner") as Node
	if rc != null and rc.has_method("has_near_pending"):
		pending = bool(rc.call("has_near_pending", center, radius)) or pending
	return pending


func _find_safe_landing(player: CharacterBody3D, target: Vector3) -> Vector3:
	var space := player.get_world_3d().direct_space_state
	var candidates := _build_candidate_positions(target)
	var fallback_tight := Vector3.INF
	var yaw := float(player.get("yaw"))
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	for at in candidates:
		var preferred := _landing_candidate(space, player, at, target, forward)
		if preferred != Vector3.INF:
			return preferred
	# Keep the original view when possible. Face an open lane at a fallback
	# destination so the player never starts looking straight into an obstacle.
	for at in candidates:
		var pos := _landing_candidate(space, player, at, target, Vector3.ZERO)
		if pos == Vector3.INF:
			continue
		for heading in [right, -right, -forward]:
			if _lane_walkable(space, player, pos, heading):
				var new_yaw := atan2(-heading.x, -heading.z)
				player.set("yaw", new_yaw)
				var pivot := player.get("pivot") as Node3D
				if pivot != null:
					pivot.rotation.y = new_yaw
				return pos
		if fallback_tight == Vector3.INF:
			fallback_tight = pos
	return fallback_tight


func _landing_candidate(space: PhysicsDirectSpaceState3D, player: CharacterBody3D, at: Vector3, target: Vector3, forward: Vector3) -> Vector3:
	var ground := _probe_ground_surface(space, player, at, target)
	if ground == Vector3.INF:
		return Vector3.INF
	var pos := ground + Vector3(0.0, 0.02, 0.0)
	if _is_in_water(pos) or not _has_solid_footing(space, player, ground) or not _capsule_clear(space, player, pos):
		return Vector3.INF
	if _count_free_move_dirs(player, pos) < 3:
		return Vector3.INF
	if forward != Vector3.ZERO and not _lane_walkable(space, player, pos, forward):
		return Vector3.INF
	return pos

func _lane_walkable(space: PhysicsDirectSpaceState3D, player: CharacterBody3D, start: Vector3, forward: Vector3) -> bool:
	var foot := start
	for _step in range(5):
		var ahead := foot + forward * 0.44
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			ahead + Vector3.UP * 0.42, ahead - Vector3.UP * 0.52, 1, [player.get_rid()]))
		if hit.is_empty() or hit.normal.y < 0.68:
			return false
		var supported: Vector3 = hit.position + Vector3.UP * 0.03
		if _is_in_water(supported) or not _capsule_clear(space, player, supported):
			return false
		var raised := Vector3.UP * 0.16
		var body_at := Transform3D(Basis.IDENTITY, foot + raised)
		if player.test_move(body_at, supported - foot):
			return false
		foot = supported
	return true


func _build_candidate_positions(target: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = [target]
	var radii: Array[float] = [1.5, 3.0, 5.0, 8.0, 12.0, 17.0, 23.0, 30.0]
	for r_idx in range(radii.size()):
		var r: float = radii[r_idx]
		var steps := 8 if r <= 3.0 else 12
		for a_idx in range(steps):
			var ang: float = TAU * float(a_idx) / float(steps) + float(r_idx) * 0.25
			out.append(Vector3(target.x + cos(ang) * r, target.y, target.z + sin(ang) * r))
	# Fallback onto nearest road / walking route if click landed in creek, river, dense forest or cliff
	var near_road := _nearest_road_point(target, 55.0)
	if near_road != Vector3.INF:
		out.append(near_road)
		for d in [Vector3(1.5, 0, 0), Vector3(-1.5, 0, 0), Vector3(0, 0, 1.5), Vector3(0, 0, -1.5)]:
			out.append(near_road + d)
	if layer != null and layer.get("passability") != null:
		var routes: Variant = layer.passability.get("walking_routes")
		if routes is Array:
			var best_route_p := Vector3.INF
			var best_d2 := 45.0 * 45.0
			for row in (routes as Array):
				var a: Vector3 = row["a"]
				var b: Vector3 = row["b"]
				var a2 := Vector2(a.x, a.z)
				var b2 := Vector2(b.x, b.z)
				var near2 := Geometry2D.get_closest_point_to_segment(Vector2(target.x, target.z), a2, b2)
				var d2 := near2.distance_squared_to(Vector2(target.x, target.z))
				if d2 < best_d2:
					best_d2 = d2
					var t := a2.distance_to(near2) / maxf(0.001, a2.distance_to(b2))
					best_route_p = Vector3(near2.x, lerpf(a.y, b.y, t), near2.y)
			if best_route_p != Vector3.INF:
				out.append(best_route_p)
	return out


func _nearest_road_point(target: Vector3, max_radius: float) -> Vector3:
	if layer == null or layer.world == null:
		return Vector3.INF
	var spec: Variant = layer.world.get("spec")
	if not (spec is Dictionary):
		return Vector3.INF
	var bay: Variant = (spec as Dictionary).get("bay_layout", {})
	if not (bay is Dictionary):
		return Vector3.INF
	var roads_v: Variant = (bay as Dictionary).get("roads", [])
	if not (roads_v is Array):
		return Vector3.INF
	var t2 := Vector2(target.x, target.z)
	var best2 := Vector2.ZERO
	var best_y := target.y
	var best_d2 := max_radius * max_radius
	var found := false
	for rd in (roads_v as Array):
		var pts: Array = rd.get("points", []) if rd is Dictionary else []
		for i in range(pts.size() - 1):
			var pa: Array = pts[i]
			var pb: Array = pts[i + 1]
			var a2 := Vector2(float(pa[0]), float(pa[2]))
			var b2 := Vector2(float(pb[0]), float(pb[2]))
			var near2 := Geometry2D.get_closest_point_to_segment(t2, a2, b2)
			var d2 := near2.distance_squared_to(t2)
			if d2 < best_d2:
				best_d2 = d2
				var seg_len := maxf(0.001, a2.distance_to(b2))
				var t := a2.distance_to(near2) / seg_len
				best2 = near2
				best_y = lerpf(float(pa[1]), float(pb[1]), t)
				found = true
	if not found:
		return Vector3.INF
	return Vector3(best2.x, best_y + 0.5, best2.y)


func _probe_ground_surface(space: PhysicsDirectSpaceState3D, player: CharacterBody3D, at: Vector3, target: Vector3) -> Vector3:
	var terrain_h := float(layer.world.call("height_at", at.x, at.z))
	if layer.coral_landscape != null:
		terrain_h = layer.coral_landscape.terrain_height_at(at.x, at.z)
	var top_y := maxf(at.y, terrain_h) + 28.0
	var cur_top := top_y
	var bottom_y := -12.0
	var ex: Array[RID] = [player.get_rid()]
	# Pierce up to 3 overhead canopies/arches if first hit is a steep/narrow overhead foliage crown
	for _pierce in range(4):
		if cur_top <= bottom_y + 0.5:
			break
		var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, cur_top, at.z), Vector3(at.x, bottom_y, at.z), 1, ex)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return Vector3.INF
		var hp: Vector3 = hit.position
		var hn: Vector3 = hit.normal
		var col: Variant = hit.get("collider")
		var is_foliage_hit := false
		if col is Node:
			var low := String((col as Node).name).to_lower()
			if low.contains("tree") or low.contains("leaf") or low.contains("foliage") or low.contains("canopy") or low.contains("bush") or low.contains("lamp") or low.contains("lantern"):
				is_foliage_hit = true
		if hn.y >= 0.72 and hp.y >= -2.0 and not is_foliage_hit:
			# If user clicked ground and hit an overhead canopy/bridge roof well above terrain, pierce down first
			if absf(target.y - terrain_h) <= 3.0 and hp.y > terrain_h + 3.5:
				cur_top = hp.y - 0.35
				continue
			# If well above terrain and outside buildings/sky islands, verify solid footing rather than tree crown!
			if hp.y > terrain_h + 2.2 and not _has_solid_footing(space, player, hp):
				cur_top = hp.y - 0.35
				continue
			return hp
		cur_top = hp.y - 0.35
	return Vector3.INF


func _has_solid_footing(space: PhysicsDirectSpaceState3D, player: CharacterBody3D, ground: Vector3) -> bool:
	var ok := 0
	var ex: Array[RID] = [player.get_rid()]
	for off in [Vector3(0.32, 0, 0), Vector3(-0.32, 0, 0), Vector3(0, 0, 0.32), Vector3(0, 0, -0.32)]:
		var p: Vector3 = ground + (off as Vector3)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.45, 0), p - Vector3(0, 0.45, 0), 1, ex)
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.normal.y >= 0.68 and absf((hit.position as Vector3).y - ground.y) <= 0.32:
			ok += 1
	return ok >= 3


func _is_in_water(pos: Vector3) -> bool:
	if pos.y < -2.0:
		return true
	if layer != null and layer.get("rivers") != null:
		var prof: Dictionary = layer.rivers.profile(Vector2(pos.x, pos.z), false)
		if not prof.is_empty() and pos.y < float(prof.get("water", -99.0)) + 0.12:
			return true
	return false


func _capsule_clear(space: PhysicsDirectSpaceState3D, player: CharacterBody3D, pos: Vector3) -> bool:
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = _landing_capsule
	body.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 0.90, 0.0))
	body.exclude = [player.get_rid()]
	return space.intersect_shape(body, 1).is_empty()


func _count_free_move_dirs(player: CharacterBody3D, pos: Vector3) -> int:
	var xf := Transform3D(Basis.IDENTITY, pos)
	var boat: Node = player.get("boat_controller")
	var mounted: bool = is_instance_valid(boat) and not str(boat.get("kind")).is_empty()
	var space := player.get_world_3d().direct_space_state
	var free := 0
	for d in [Vector3(0.45, 0, 0), Vector3(-0.45, 0, 0), Vector3(0, 0, 0.45), Vector3(0, 0, -0.45)]:
		if mounted:
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = _landing_capsule
			q.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 0.90, 0.0) + d)
			q.exclude = [player.get_rid()]
			if space.intersect_shape(q, 1).is_empty():
				free += 1
		elif not player.test_move(xf, d):
			free += 1
	return free


func _settle_player_on_floor(player: CharacterBody3D, restore_physics: bool) -> void:
	_reset_interpolation_tree(player)
	player.set_physics_process(true)
	var tree := get_tree()
	if tree != null:
		for _i in range(10):
			player.velocity = Vector3(0.0, -4.0, 0.0)
			await tree.physics_frame
			player.velocity.x = 0.0
			player.velocity.z = 0.0
			if not player.is_on_floor():
				player.velocity.y = -4.0
				player.move_and_slide()
			if player.is_on_floor():
				break
	player.velocity = Vector3.ZERO
	player.set_physics_process(restore_physics)


func _reset_interpolation_tree(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	if root is Node3D:
		(root as Node3D).reset_physics_interpolation()
	for c in root.get_children():
		if c is Node3D:
			(c as Node3D).reset_physics_interpolation()


func _finish_travel(landing: Vector3, label: String) -> void:
	layer.teleport(landing)
	_reset_interpolation_tree(layer.player)
	last_destination = landing
	last_success = true
	layer.main.call("close_modal")
	if layer.safety != null:
		layer.safety.safe_point = landing
		layer.safety.has_safe = true
		if layer.safety.has_method("on_post_travel"):
			layer.safety.call("on_post_travel", landing)
	layer.main.call("notify","已抵达 · "+label)


class StoryMarkerOverlay extends Control:
	var marker: Node = null

	func _draw() -> void:
		if marker == null or marker.get("layer") == null or marker.get("map_view") == null:
			return
		var owner_layer: Node = marker.get("layer") as Node
		if owner_layer == null:
			return
		var story_v: Variant = owner_layer.get("npc_story")
		if not (story_v is Node) or not is_instance_valid(story_v):
			return
		var story: Node = story_v as Node
		if not story.has_method("get_map_markers"):
			return
		var markers_v: Variant = story.call("get_map_markers")
		if not (markers_v is Array):
			return
		var font: Font = ThemeDB.fallback_font
		var pulse: float = sin(float(Time.get_ticks_msec()) * 0.0045)
		var clip_rect: Rect2 = Rect2(Vector2(-24.0, -24.0), size + Vector2(48.0, 48.0))
		for item in (markers_v as Array):
			if not (item is Dictionary):
				continue
			var d: Dictionary = item as Dictionary
			var pos_v: Variant = d.get("pos", null)
			if not (pos_v is Vector3):
				continue
			var pos: Vector3 = pos_v as Vector3
			var pt: Vector2 = marker.call("project", Vector2(pos.x, pos.z)) as Vector2
			if not clip_rect.has_point(pt):
				continue
			var col_v: Variant = d.get("color", Color(0.95, 0.84, 0.54))
			var col: Color = col_v as Color if col_v is Color else Color(0.95, 0.84, 0.54)
			var status_sym: String = str(d.get("status", ""))
			var is_active: bool = bool(d.get("is_active_quest", false))
			var label_txt: String = str(d.get("label", ""))

			if is_active:
				var ring_col: Color = Color(0.48, 0.95, 0.88, 0.85) if status_sym == "?" else Color(1.0, 0.85, 0.42, 0.88)
				draw_arc(pt, 9.6 + pulse * 2.0, 0.0, TAU, 22, ring_col, 2.0, true)
				draw_arc(pt, 13.0 + pulse * 2.4, 0.0, TAU, 22, Color(ring_col.r, ring_col.g, ring_col.b, 0.35), 1.2, true)

			draw_circle(pt, 5.2, col)
			draw_arc(pt, 5.8, 0.0, TAU, 18, Color("#fff6de"), 1.6, true)

			var tag: String = label_txt if status_sym.is_empty() else "%s %s" % [label_txt, status_sym]
			if not tag.is_empty():
				var text_pos: Vector2 = pt + Vector2(9.0, 4.5)
				draw_string(font, text_pos + Vector2(1.0, 1.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.08, 0.10, 0.16, 0.85))
				var txt_col: Color = Color("#ffe58a") if is_active else Color("#fff5dc")
				draw_string(font, text_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, txt_col)
