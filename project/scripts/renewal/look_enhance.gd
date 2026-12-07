extends Node
## 质感增强：色调与海水可选；P4 远、近景坡面分色默认开启。
##
## 三项都实测出副作用，因此改成「默认不动、按需开启」：
##   - 色调：ACES + white=6.0 + Glow + 雾 1.00→0.35 → 整体偏亮、刺眼（--look-tone=1）
##   - 水面：菲涅尔把地平线色混进 ALBEDO → 海面发白像一层牛奶（--look-water=1，已修正）
##   - 地形：草色偏移未排除沙地 → 沙滩被染成黄绿（--terrain=1，已修正）
## P4 只替换材质，不修改地形、顶点色或碰撞。

const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")

const LAYER_WORLD := 1
const LAYER_CAMERA_IGNORE := 2

var layer: Node
var enabled := true
var tone_enabled := false
var water_enabled := false
var applied := false
var _interp_check_at := 0
var _interp_checked := false
var _terrain_enabled := true
var _node_hooked := false
var _pending_cam_bodies: Array[WeakRef] = []
var _pending_cam_roots: Array[WeakRef] = []
var _queued_body_ids: Dictionary = {}
var cam_filtered_count := 0
var _canopy_spans: Array[Dictionary] = []
var _canopy_camera_blend := 0.0
var _camera_pivot_y := 1.45
# 水面可调参数（-1 表示用 shader 默认值）
var _water_normal := -1.0
var _water_fresnel := -1.0
var _water_sky := -1.0

# 可调参数（集中在此，便于逐项对比）
const TONEMAP := Environment.TONE_MAPPER_ACES
const EXPOSURE := 1.05
const WHITE := 6.0
const GLOW_INTENSITY := 0.55
const GLOW_BLOOM := 0.06
const GLOW_THRESHOLD := 1.15
const CAM_FOV := 62.0
const CAM_NEAR := 0.1
const ARM_MARGIN := 0.12
const SHADOW_DIST := 120.0
var _reinforce_tick := 0
var _cached_arm: SpringArm3D = null
var _cached_cam: Node3D = null
var _cached_fig: Node3D = null
var _free_left_drag := false
var _free_right_drag := false

func setup(p_layer: Node) -> void:
	layer = p_layer
	for a in OS.get_cmdline_user_args():
		if a == "--look=0":
			enabled = false
		elif a == "--look-tone=1":
			tone_enabled = true
		elif a == "--look-water=1":
			water_enabled = true
		elif a == "--terrain=1":
			_terrain_enabled = true
		elif a == "--terrain=0":
			_terrain_enabled = false
		elif a.begins_with("--water-normal="):
			_water_normal = float(a.substr("--water-normal=".length()))
		elif a.begins_with("--water-fresnel="):
			_water_fresnel = float(a.substr("--water-fresnel=".length()))
		elif a.begins_with("--water-sky="):
			_water_sky = float(a.substr("--water-sky=".length()))

func apply() -> void:
	if not enabled or applied:
		return
	applied = true
	# 色调与水面默认不改，保持原版观感
	if tone_enabled:
		_apply_environment()
	else:
		print("LOOK_ENV skipped (原版色调；需要时加 --look-tone=1)")
	_apply_camera()
	_cache_canopy_spans()
	_apply_shadow()
	_apply_interpolation()
	if water_enabled:
		_apply_water()
	else:
		print("LOOK_WATER skipped (原版水面；需要时加 --look-water=1)")
	_apply_terrain()

func _apply_environment() -> void:
	var main: Node = layer.main
	var env_node = main.get("environment")
	if not (env_node is WorldEnvironment):
		print("LOOK_ENV missing")
		return
	var e: Environment = (env_node as WorldEnvironment).environment
	if e == null:
		return
	var before := "tone=%d glow=%s fog=%.2f" % [e.tonemap_mode, str(e.glow_enabled), e.fog_density]
	e.tonemap_mode = TONEMAP
	e.tonemap_exposure = EXPOSURE
	e.tonemap_white = WHITE
	e.glow_enabled = true
	e.glow_intensity = GLOW_INTENSITY
	e.glow_strength = 1.0
	e.glow_bloom = GLOW_BLOOM
	e.glow_hdr_threshold = GLOW_THRESHOLD
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# Godot 4 的 glow_levels 是 7 个独立属性，收敛为 2 级中层辉光兼顾柔和氛围与核显性能
	var levels := [0.0, 0.0, 0.85, 0.95, 0.0, 0.0, 0.0]
	for i in range(7):
		e.set("glow_levels/%d" % (i + 1), levels[i])
	# 雾：保留原版风格，只把过浓的密度收到有层次的区间
	if e.fog_density > 0.9:
		e.fog_density = 0.35
	print("LOOK_ENV before(%s) after(tone=%d glow=%s fog=%.2f)" % [before, e.tonemap_mode, str(e.glow_enabled), e.fog_density])

func _apply_camera() -> void:
	var p = layer.player
	if p == null:
		return
	if p is CharacterBody3D:
		(p as CharacterBody3D).collision_mask |= LAYER_CAMERA_IGNORE
	var pivot := p.get("pivot") as Node3D
	if pivot != null:
		_camera_pivot_y = pivot.position.y
	var arm = p.get("arm")
	if arm is SpringArm3D:
		var sa := arm as SpringArm3D
		sa.margin = ARM_MARGIN
		sa.collision_mask = LAYER_WORLD
		if p is CollisionObject3D:
			sa.add_excluded_object((p as CollisionObject3D).get_rid())
	_setup_camera_occlusion_filters()
	var cam = p.get("camera")
	if cam is Camera3D:
		var c := cam as Camera3D
		c.fov = CAM_FOV
		c.near = CAM_NEAR
		c.far = 4000.0
		print("LOOK_CAM set fov=%.1f near=%.2f far=%.0f arm_margin=%.2f mask=%d" % [c.fov, c.near, c.far, ARM_MARGIN, LAYER_WORLD])


func _setup_camera_occlusion_filters() -> void:
	if not _node_hooked and get_tree() != null:
		_node_hooked = true
		if not get_tree().node_added.is_connected(_on_tree_node_added):
			get_tree().node_added.connect(_on_tree_node_added)
	if layer != null and layer.get("world") != null:
		_pending_cam_roots.append(weakref(layer.world))


func _on_tree_node_added(node: Node) -> void:
	if not (node is StaticBody3D):
		return
	if layer == null or layer.world == null:
		return
	if not layer.world.is_ancestor_of(node):
		return
	_enqueue_cam_filter_body(node)


func _enqueue_cam_filter_body(node: Node) -> void:
	if not (node is StaticBody3D):
		return
	var sb := node as StaticBody3D
	if sb.has_meta("look_cam_filter_done"):
		return
	var id := sb.get_instance_id()
	if _queued_body_ids.has(id):
		return
	_queued_body_ids[id] = true
	_pending_cam_bodies.append(weakref(sb))


func _process_cam_filter_queue() -> void:
	if _pending_cam_bodies.is_empty() and _pending_cam_roots.is_empty():
		return
	var span := FrameBudget.begin_span()
	var deadline := span + mini(450, FrameBudget.remaining_usec(450, "look_enhance"))
	if deadline <= span + FrameBudget.MIN_STEP_USEC:
		FrameBudget.end_span(span, "look_enhance")
		return
	var steps := 0
	while not _pending_cam_roots.is_empty() and (steps == 0 or Time.get_ticks_usec() < deadline):
		steps += 1
		var rwr: WeakRef = _pending_cam_roots.pop_back()
		var cur: Node = rwr.get_ref() as Node if rwr != null else null
		if cur == null or not is_instance_valid(cur) or not cur.is_inside_tree():
			continue
		if cur is StaticBody3D:
			_enqueue_cam_filter_body(cur)
		for ch in cur.get_children():
			if ch is StaticBody3D:
				_enqueue_cam_filter_body(ch)
			elif ch is Node3D and ch.get_child_count() > 0:
				_pending_cam_roots.append(weakref(ch))
	while not _pending_cam_bodies.is_empty():
		if steps > 0 and Time.get_ticks_usec() >= deadline:
			break
		steps += 1
		var wr: WeakRef = _pending_cam_bodies.pop_back()
		var sb := wr.get_ref() as StaticBody3D if wr != null else null
		if sb == null or not is_instance_valid(sb) or not sb.is_inside_tree():
			continue
		_queued_body_ids.erase(sb.get_instance_id())
		sb.set_meta("look_cam_filter_done", true)
		if _is_camera_ignorable_prop(sb):
			sb.collision_layer = LAYER_CAMERA_IGNORE
			cam_filtered_count += 1
	FrameBudget.end_span(span, "look_enhance")


func _is_camera_ignorable_prop(sb: StaticBody3D) -> bool:
	if sb.collision_layer != LAYER_WORLD:
		return false
	if layer != null and layer.is_ancestor_of(sb):
		return false
	var low := String(sb.name).to_lower()
	var p := sb.get_parent()
	var plow := String(p.name).to_lower() if p != null else ""
	var combined := low + "|" + plow
	for keep_tok in ["terrain", "ground", "road", "bridge", "building", "house", "wall", "floor", "stair", "deck", "pier", "cliff", "rock", "island"]:
		if combined.contains(keep_tok):
			return false
	var matched := false
	for prop_tok in ["flower", "flora", "shrub", "bush", "grass", "fern", "reed", "herb", "plant", "hedge", "foliage", "blossom", "lantern", "lamp", "candle", "torch", "light_post", "sign", "bench", "pot", "planter"]:
		if combined.contains(prop_tok):
			matched = true
			break
	var small_box_prop := false
	var shape_cnt := 0
	for ch in sb.get_children():
		if ch is CollisionShape3D and (ch as CollisionShape3D).shape != null:
			shape_cnt += 1
			var sh: Shape3D = (ch as CollisionShape3D).shape
			if sh is ConcavePolygonShape3D:
				return false
			if sh is BoxShape3D:
				var bs := (sh as BoxShape3D).size
				if bs.x > 2.2 or bs.z > 2.2 or bs.y > 4.8:
					return false
				if shape_cnt == 1 and bs.x <= 0.65 and bs.z <= 0.65 and bs.y <= 3.0:
					small_box_prop = true
	return matched or (small_box_prop and shape_cnt == 1)

## 水面：保留原 shader 全部逻辑，只替换为补了法线/菲涅尔/镜面的增强版。
func _apply_water() -> void:
	var shader = load("res://shaders/coastal_water_enhanced.gdshader")
	if shader == null:
		print("LOOK_WATER shader missing")
		return
	var count := 0
	for nm in ["BackgroundOcean", "BayConnectedRivers", "CoastalWaterContinuity130"]:
		var n = layer.world.find_child(nm, true, false)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		var src := mi.get_active_material(0)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		if src is ShaderMaterial and (src as ShaderMaterial).shader != null:
			var sm := src as ShaderMaterial
			for u in sm.shader.get_shader_uniform_list():
				var key := str(u.name)
				var v = sm.get_shader_parameter(key)
				if v != null:
					mat.set_shader_parameter(key, v)
		mi.material_override = mat
		count += 1
		if _water_normal >= 0.0:
			mat.set_shader_parameter("wave_normal_strength", _water_normal)
		if _water_fresnel >= 0.0:
			mat.set_shader_parameter("fresnel_strength", _water_fresnel)
		if _water_sky >= 0.0:
			mat.set_shader_parameter("sky_reflection", _water_sky)
	print("LOOK_WATER applied=%d normal=%.3f fresnel=%.2f sky=%.2f" % [count, _water_normal, _water_fresnel, _water_sky])

func _apply_shadow() -> void:
	var sun = layer.main.get("sun")
	if sun is DirectionalLight3D:
		var s := sun as DirectionalLight3D
		s.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		s.directional_shadow_split_1 = 0.22
		s.directional_shadow_max_distance = SHADOW_DIST
		s.directional_shadow_fade_start = 0.80
		s.directional_shadow_blend_splits = false
		s.shadow_blur = 1.0
		print("LOOK_SUN shadow_mode=2splits shadow_dist=%.0f energy=%.2f" % [s.directional_shadow_max_distance, s.light_energy])

## P4：射线确认的远、近景地形，默认开启；--terrain=0 恢复原材质。
func _apply_terrain() -> void:
	if not _terrain_enabled:
		print("LOOK_TERRAIN disabled")
		return
	var appearance: Node = load("res://scripts/renewal/terrain_appearance.gd").new()
	appearance.name = "TerrainAppearance"
	add_child(appearance)
	appearance.setup(layer)

## 物理插值：尝试启用并复核。原版控制器会把 physics_interpolation_mode 锁回 OFF，
## 此处如实记录结果，不假装生效。
func _apply_interpolation() -> void:
	var p = layer.player
	if p is Node3D:
		_set_interp(p as Node3D, 0)
	_interp_check_at = Time.get_ticks_msec() + 2000

func _check_interp() -> void:
	var p = layer.player
	if p is Node3D:
		print("LOOK_INTERP requested=%d actual=%d (原版控制器可能锁定为 OFF)" % [
			Node3D.PHYSICS_INTERPOLATION_MODE_ON, int((p as Node3D).physics_interpolation_mode)])
	_interp_checked = true

func _process(_delta: float) -> void:
	if not _interp_checked and _interp_check_at > 0 and Time.get_ticks_msec() >= _interp_check_at:
		_check_interp()
	_process_cam_filter_queue()


func _physics_process(delta: float) -> void:
	_reinforce_tick += 1
	if _reinforce_tick >= 15:
		_reinforce_tick = 0
		_reinforce_player_state()
	if enabled and applied and is_instance_valid(layer.player):
		_update_canopy_camera(delta)


func _cache_canopy_spans() -> void:
	var bay: Dictionary = layer.world.get("spec").get("bay_layout", {})
	var forest: Dictionary = bay.get("island2", {})
	var sea_y := float(bay.get("sea_y", 0.0))
	for route in forest.get("canopy_routes", []):
		var points: Array = route.points
		for i in range(points.size() - 1):
			var a: Array = points[i]
			var b: Array = points[i + 1]
			_canopy_spans.append({
				"a": Vector2(a[0], a[2]), "b": Vector2(b[0], b[2]),
				"ay": float(a[1]) + sea_y, "by": float(b[1]) + sea_y,
				"half_width": float(route.width) * 0.5 + 0.55,
			})


func _on_canopy_walkway(pos: Vector3) -> bool:
	if pos.x < -73.0 or pos.x > -4.0 or pos.z < 458.0 or pos.z > 520.0:
		return false
	var at := Vector2(pos.x, pos.z)
	for span in _canopy_spans:
		var a: Vector2 = span.a
		var b: Vector2 = span.b
		var near := Geometry2D.get_closest_point_to_segment(at, a, b)
		if near.distance_squared_to(at) > float(span.half_width) * float(span.half_width):
			continue
		var fraction := near.distance_to(a) / maxf(0.01, a.distance_to(b))
		if absf(pos.y - lerpf(span.ay, span.by, fraction)) < 0.65:
			return true
	return false


func _update_canopy_camera(delta: float) -> void:
	var player := layer.player as CharacterBody3D
	var on_walkway := _on_canopy_walkway(player.global_position)
	if not on_walkway and _canopy_camera_blend == 0.0:
		return
	var pivot := player.get("pivot") as Node3D
	var arm := player.get("arm") as SpringArm3D
	var camera := player.get("camera") as Camera3D
	if pivot == null or arm == null or camera == null:
		return
	var weight := 1.0 if on_walkway else 0.0
	_canopy_camera_blend = move_toward(_canopy_camera_blend, weight, delta * 8.0)
	# Lift the orbit above the rail throughout upward camera tilts, while the
	# ordinary spring arm continues to keep its clearance from walls and roofs.
	var pitch := pivot.rotation.x
	var requested_range := arm.spring_length
	var lift := (0.48 + maxf(0.0, sin(pitch)) * requested_range) * _canopy_camera_blend
	pivot.position.y = _camera_pivot_y + lift
	var forward_range := maxf(1.0, arm.get_hit_length() - lift * sin(pitch))
	camera.rotation.x = -atan2(lift * cos(pitch), forward_range)


func _reinforce_player_state() -> void:
	if not enabled or layer == null:
		return
	var p = layer.player
	if p == null or not is_instance_valid(p):
		return
	if p is Node3D and (p as Node3D).physics_interpolation_mode != Node3D.PHYSICS_INTERPOLATION_MODE_ON:
		(p as Node3D).physics_interpolation_mode = Node3D.PHYSICS_INTERPOLATION_MODE_ON
	if p is CharacterBody3D and ((p as CharacterBody3D).collision_mask & LAYER_CAMERA_IGNORE) == 0:
		(p as CharacterBody3D).collision_mask |= LAYER_CAMERA_IGNORE
	if _cached_arm == null or not is_instance_valid(_cached_arm):
		_cached_arm = p.get("arm") as SpringArm3D
	if _cached_arm != null:
		if _cached_arm.physics_interpolation_mode != Node3D.PHYSICS_INTERPOLATION_MODE_ON:
			_cached_arm.physics_interpolation_mode = Node3D.PHYSICS_INTERPOLATION_MODE_ON
		if _cached_arm.collision_mask != LAYER_WORLD:
			_cached_arm.collision_mask = LAYER_WORLD
	if _cached_cam == null or not is_instance_valid(_cached_cam):
		_cached_cam = p.get("camera") as Node3D
	if _cached_cam != null and _cached_cam.physics_interpolation_mode != Node3D.PHYSICS_INTERPOLATION_MODE_ON:
		_cached_cam.physics_interpolation_mode = Node3D.PHYSICS_INTERPOLATION_MODE_ON
	if _cached_fig == null or not is_instance_valid(_cached_fig):
		_cached_fig = p.get("figure") as Node3D
	if _cached_fig != null and _cached_fig.physics_interpolation_mode != Node3D.PHYSICS_INTERPOLATION_MODE_ON:
		_cached_fig.physics_interpolation_mode = Node3D.PHYSICS_INTERPOLATION_MODE_ON

func _set_interp(n: Node3D, depth: int) -> void:
	n.physics_interpolation_mode = Node3D.PHYSICS_INTERPOLATION_MODE_ON
	if depth >= 4:
		return
	for c in n.get_children():
		if c is Node3D:
			_set_interp(c as Node3D, depth + 1)


func _is_free_roam_mouse_active() -> bool:
	if not enabled or layer == null:
		return false
	var main: Node = layer.get("main") as Node
	if main == null or not is_instance_valid(main) or not bool(main.get("active_game")):
		return false
	for ui_prop in ["menu", "modal"]:
		var ctrl: Variant = main.get(ui_prop)
		if ctrl is CanvasItem and (ctrl as CanvasItem).is_visible_in_tree():
			return false
	var p: Variant = layer.get("player")
	if not (p is CharacterBody3D):
		return false
	var pb := p as CharacterBody3D
	if not bool(pb.get("enabled")) or bool(pb.get("program_driven")) or bool(pb.get_meta("haien_ride_active", false)) or bool(pb.get_meta("haien_elevator_active", false)) or bool(pb.get_meta("river_cruise_active", false)) or bool(pb.get_meta("bazaar_modal_open", false)):
		return false
	var ov: Variant = layer.get("overhead")
	if is_instance_valid(ov) and bool(ov.get("enabled")):
		return false
	var rc: Variant = layer.get("river_cruise")
	if is_instance_valid(rc) and bool(rc.get("active")):
		return false
	var tp: Variant = layer.get("travel_play")
	if is_instance_valid(tp):
		if bool(tp.get("in_flight")) or (tp.has_method("native_transport_active") and bool(tp.call("native_transport_active"))):
			return false
	var hp: Variant = layer.get("haien_park")
	if is_instance_valid(hp) and hp.get("palace") != null:
		var pal: Variant = hp.get("palace")
		if pal.has_method("is_modal_open") and bool(pal.call("is_modal_open")):
			return false
	for pair in [["photo_camera", "is_viewfinder_active"], ["story_ui", "is_blocking_input"], ["world_map_ui", "is_open"], ["gameplay_guide_ui", "is_open"]]:
		var mod: Variant = layer.get(pair[0])
		if is_instance_valid(mod) and mod.has_method(pair[1]) and bool(mod.call(pair[1])):
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not _is_free_roam_mouse_active():
		_free_left_drag = false
		_free_right_drag = false
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_free_left_drag = mb.pressed
			if mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				if get_viewport() == null or get_viewport().gui_get_hovered_control() == null:
					var us: Variant = layer.get("ui_state") if layer != null else null
					if us != null and us.has_method("request_capture"):
						if bool(us.call("request_capture", "")):
							get_viewport().set_input_as_handled()
					else:
						Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
						get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_free_right_drag = mb.pressed
			if mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and (_free_left_drag or _free_right_drag):
			var mm := event as InputEventMouseMotion
			var p := layer.player as CharacterBody3D
			var sens_v: Variant = p.get("sensitivity")
			var sens := float(sens_v) if sens_v != null and float(sens_v) > 0.0001 else 0.003
			var inv_y := -1.0 if bool(p.get("invert_y")) else 1.0
			var yaw := wrapf(float(p.get("yaw")) - mm.relative.x * sens, -PI, PI)
			var pitch := clampf(float(p.get("pitch")) - mm.relative.y * sens * inv_y, -1.23, 1.15)
			p.set("yaw", yaw)
			p.set("pitch", pitch)
			var pivot := p.get("pivot") as Node3D
			if pivot != null:
				pivot.rotation = Vector3(pitch, yaw, 0.0)
			get_viewport().set_input_as_handled()
