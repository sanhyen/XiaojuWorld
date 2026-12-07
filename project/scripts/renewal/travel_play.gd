extends Node3D
## Physical island links, assisted flight and optional building tour.

const MeshLib = preload("res://scripts/renewal/mesh_lib.gd")
const UiTheme = preload("res://scripts/renewal/ui_theme.gd")
const BRIDGE_WIDTH := 5.8
const TOUR_FILE := "user://building_vistas.json"
const VISTAS := [
	["H06","海风藤编与贝壳风铃馆",Vector2(190,248),Vector2(190,238),"找挂着紫色风铃的海边木架。"],
	["H05","航海罗盘与望远镜观海墅",Vector2(145,222),Vector2(145,212),"沿海岸往西找带望远镜的观海墅。"],
	["B13","山海游客中心",Vector2(57,105),Vector2(57,96),"去街区的山海游客中心，在入口前回望建筑。"]
]

var layer: Node
var player: CharacterBody3D
var links: Array[PackedVector3Array] = []
var stops: Array[Dictionary] = []
var tour_count := 0
var in_flight := false
var flight_from := Vector3.ZERO
var flight_to := Vector3.ZERO
var flight_label := ""
var flight_rise := 9.0
var flight_time := 0.0
var flight_duration := 6.0
var _local_motion := false
var _pending_physics_restore := false
var _old_snap := 0.6
var _old_constant_speed:=false
var _air_horizontal_scale:=1.0
var _jump_down := false
var _floor_coyote := 0.0
var _jump_buffer := 0.0
var _jumps_used := 0
var _hint_panel: PanelContainer
var _hint: Label
var _sea_bridge_links: Array[Dictionary] = []
var _builder: RefCounted
var _mats: Dictionary = {}
var _flight_blade: MeshInstance3D
var _stride := 0.0
var _flight_itinerary:=PackedVector3Array()
var _flight_curve:Curve3D
var _flight_distance:=0.0
var _last_flight_heading:=Vector3.FORWARD
var _native_transport:Node
var _terrace_from:=Vector3.ZERO
var _terrace_to:=Vector3.ZERO
var _terrace_outbound_curve:Curve3D
var _terrace_active_curve:Curve3D
var _sword_vfx_root:Node3D
var _sword_rings:Array[Dictionary]=[]
var _sword_trail:MeshInstance3D
var _water_aura:MeshInstance3D
var _steer_sway:=0.0
var _boost_left:=0.0
var _water_portal_flight:=false
var _portal_cancel_pos:=Vector3.ZERO
var _sfx_player:AudioStreamPlayer
var _snd_sword_go:AudioStreamWAV
var _snd_ring_boost:AudioStreamWAV
var _snd_water_jet:AudioStreamWAV

func setup(owner_layer: Node) -> void:
	layer = owner_layer
	player = layer.player
	process_physics_priority=-100
	for node in layer.main.find_children("*","Node",true,false):
		var script:Script=node.get_script()
		if script!=null and "creative_transport110" in script.resource_path:_native_transport=node;break
	var flight_input:=preload("res://scripts/renewal/flight_input.gd").new()
	flight_input.name="FlightInputOwner";flight_input.travel=self
	get_tree().root.call_deferred("add_child",flight_input)
	_builder = MeshLib.new()
	_mats = {
		"deck":_material(Color("#b6ae96")),
		"stone":_material(Color("#8b8f7e")),
		"wood":_material(Color("#625042")),
		"light":_material(Color("#7ed2ca"),true)
	}
	_sea_bridge_links.clear()
	_build_links()
	if layer != null and layer.world != null:
		layer.world.set_meta("sea_bridge_links", _sea_bridge_links)
	_build_stops()
	_load_tour()
	var mesh := MeshInstance3D.new()
	mesh.name = "TravelRoutes"
	mesh.mesh = _builder.build(_mats)
	add_child(mesh)
	_builder = null
	_build_sword_vfx()
	_build_travel_audio()
	var ui := CanvasLayer.new()
	ui.layer = 17
	add_child(ui)
	_hint_panel = PanelContainer.new()
	_hint_panel.name = "TravelHintPanel"
	_hint_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_panel.offset_left = -360.0
	_hint_panel.offset_right = 360.0
	_hint_panel.offset_top = -194.0
	_hint_panel.offset_bottom = -148.0
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_panel(_hint_panel, "hud_pill")
	ui.add_child(_hint_panel)
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", UiTheme.COL_CREAM)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.add_child(_hint)
	_hint_panel.hide()
	_flight_blade = MeshInstance3D.new()
	var blade := PrismMesh.new()
	blade.size = Vector3(.52,.18,2.75)
	_flight_blade.mesh = blade
	_flight_blade.material_override = _mats["light"]
	add_child(_flight_blade)
	_flight_blade.hide()

func _material(c: Color, lit: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = .88
	if lit:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = .42
	return m

func _height(x: float, z: float) -> float:
	return float(layer.world.call("height_at",x,z))

func _build_links() -> void:
	if layer == null or not bool(layer.get("island_enabled")):
		return
	# The two west links depart separately and reach different sides of the forest island, routing cleanly around V7 SW Harbor Lagoon.
	_bridge(PackedVector3Array([
		Vector3(-686,4.1,394),Vector3(-510,5.1,414),
		Vector3(-306,5.5,462),Vector3(-263.5,6.2,502),Vector3(-240.5,6.2,502),Vector3(-114,5.4,496),
		Vector3(-99.5,maxf(2.22,_height(-99.5,465.8)+.10),465.8),
		Vector3(-92.0,maxf(2.22,_height(-92.0,468.6)+.10),468.6),
		Vector3(-83,maxf(1.88,_height(-83,472)+.18),472)
	]),"云岫北桥 · 星夜萤火森屿")
	_bridge(PackedVector3Array([
		Vector3(-707,4.1,459),Vector3(-518,5.3,511),
		Vector3(-290,5.3,566),Vector3(-104,3.8,560),Vector3(-82,_height(-82,517)+.18,517)
	]),"云岫南桥 · 星夜萤火森屿")
	_bridge(PackedVector3Array([
		Vector3(-38,_height(-38,509)+.05,509),
		Vector3(-27,_height(-27,511.6)+.06,511.6),
		Vector3(-13,3.1,515),
		Vector3(65,5.0,505),Vector3(111,9.8,486),Vector3(146,9.8,470),
		Vector3(190,1.8,457),Vector3(204,_height(204,449)+.18,449)
	]),"星潮连桥 · 星海珊瑚岛")

func _bridge(points: PackedVector3Array, label: String, piers: bool = true) -> void:
	links.append(points)
	var n: int = points.size()
	var is_closed: bool = n >= 3 and points[0].distance_to(points[n - 1]) < 0.5
	if piers and not is_closed:
		var link_pts: Array[Vector3] = []
		for vp in points:
			link_pts.append(vp)
		_sea_bridge_links.append({
			"id": "sea_bridge_%d" % _sea_bridge_links.size(),
			"label": label,
			"width": BRIDGE_WIDTH,
			"points": link_pts,
		})
	var faces := PackedVector3Array()
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	var hw: float = BRIDGE_WIDTH * 0.5
	for i in range(n):
		var side: Vector3
		if (i > 0 and i < n - 1) or is_closed:
			var prev_pt: Vector3 = points[n - 2] if (is_closed and (i == 0 or i == n - 1)) else points[i - 1]
			var next_pt: Vector3 = points[1] if (is_closed and (i == 0 or i == n - 1)) else points[i + 1]
			var d0: Vector3 = points[i] - prev_pt
			d0.y = 0.0
			var d1: Vector3 = next_pt - points[i]
			d1.y = 0.0
			d0 = d0.normalized() if d0.length_squared() > 1e-6 else Vector3.RIGHT
			d1 = d1.normalized() if d1.length_squared() > 1e-6 else d0
			var n0: Vector3 = d0.cross(Vector3.UP)
			var n1: Vector3 = d1.cross(Vector3.UP)
			var m: Vector3 = n0 + n1
			if m.length_squared() < 1e-6:
				m = n0
			else:
				m = m.normalized()
			var denom: float = maxf(0.45, m.dot(n0))
			var miter_scale: float = minf(1.85, 1.0 / denom)
			side = m * (hw * miter_scale)
		else:
			var d_end: Vector3 = (points[1] - points[0]) if i == 0 else (points[n - 1] - points[n - 2])
			d_end.y = 0.0
			d_end = d_end.normalized() if d_end.length_squared() > 1e-6 else Vector3.RIGHT
			side = d_end.cross(Vector3.UP) * hw
		left.append(points[i] + side)
		right.append(points[i] - side)
	for i in range(n - 1):
		var a := left[i]; var b := left[i+1]
		var c := right[i+1]; var d := right[i]
		_builder.begin("deck")
		_builder.add_quad(a,b,c,d)
		faces.append_array(PackedVector3Array([a,b,c,a,c,d]))
		var down := Vector3.DOWN*.38
		_builder.begin("stone")
		_builder.add_quad(a,a+down,b+down,b)
		_builder.add_quad(d,c,c+down,d+down)
		for line in [left,right]:
			var u: Vector3 = line[i]
			var v: Vector3 = line[i+1]
			for piece in _rail_pieces(u,v,label):_beam("wood",piece[0]+Vector3.UP*.90,piece[1]+Vector3.UP*.90,.16)
			var divisions := maxi(1,ceili(u.distance_to(v)/4.8))
			for j in range(divisions):
				var p := u.lerp(v,float(j)/float(divisions))
				if _is_rail_post_skipped(p,label):continue
				_box("wood",p+Vector3.UP*.48,Vector3(.19,.96,.19))
				if j%7 == 0:
					_box("light",p+Vector3.UP*1.02,Vector3(.23,.22,.23))
		var count := maxi(1,ceili(points[i].distance_to(points[i+1])/24.0))
		for j in range(1,count):
			var p := points[i].lerp(points[i+1],float(j)/float(count))
			var bottom := _height(p.x,p.z)-.3
			if piers and bottom < p.y-.9:
				_box("stone",Vector3(p.x,(p.y+bottom)*.5,p.z),Vector3(1.35,p.y-bottom,2.1))
	# Extend the first and last contact surface past the painted deck seam on open bridges only.
	if not is_closed:
		for i in [0,n-1]:
			var other := 1 if i==0 else n-2
			var extension := (points[i]-points[other]).normalized()*.65
			var a := left[i]
			var b := right[i]
			faces.append_array(PackedVector3Array([a,b,b+extension,a,b+extension,a+extension]))
			_builder.begin("deck")
			if i == 0:
				_builder.add_quad(a,b,b+extension,a+extension)
			else:
				_builder.add_quad(b,a,a+extension,b+extension)
	var body := StaticBody3D.new()
	body.name = "InterIslandBridge%d" % links.size()
	add_child(body)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	# Flush solid joint/corner plates prevent concave-edge ray rejections at bends and closed seams.
	for i in range(1,n-1):
		var d0: Vector3 = points[i] - points[i - 1]
		d0.y = 0.0
		var d1: Vector3 = points[i + 1] - points[i]
		d1.y = 0.0
		d0 = d0.normalized() if d0.length_squared() > 1e-6 else Vector3.RIGHT
		d1 = d1.normalized() if d1.length_squared() > 1e-6 else d0
		var joint := BoxShape3D.new()
		var align_dir: Vector3
		if d0.dot(d1) < 0.5:
			joint.size = Vector3(BRIDGE_WIDTH * 0.96, 0.20, BRIDGE_WIDTH * 0.96)
			align_dir = d0
		else:
			joint.size = Vector3(BRIDGE_WIDTH * 0.92, 0.20, 1.4)
			var avg_d: Vector3 = d0 + d1
			align_dir = avg_d.normalized() if avg_d.length_squared() > 1e-6 else d0
		var plate := CollisionShape3D.new()
		plate.shape = joint
		plate.transform = Transform3D(Basis.looking_at(-align_dir, Vector3.UP), points[i] + Vector3.DOWN * 0.102)
		body.add_child(plate)
	if is_closed:
		var ds: Vector3 = points[1] - points[0]
		ds.y = 0.0
		ds = ds.normalized() if ds.length_squared() > 1e-6 else Vector3.RIGHT
		var seam_joint := BoxShape3D.new()
		seam_joint.size = Vector3(BRIDGE_WIDTH * 0.96, 0.20, 1.4)
		var seam_plate := CollisionShape3D.new()
		seam_plate.shape = seam_joint
		seam_plate.transform = Transform3D(Basis.looking_at(-ds, Vector3.UP), points[0] + Vector3.DOWN * 0.102)
		body.add_child(seam_plate)
	# Guard the long sea spans with slim continuous collision rails.
	for line in [left,right]:
		for i in range(line.size()-1):
			var a: Vector3 = line[i]
			var b: Vector3 = line[i+1]
			for piece in _rail_pieces(a,b,label):
				var u:Vector3=piece[0];var v:Vector3=piece[1]
				var seg_len: float = u.distance_to(v)
				if seg_len < 0.08: continue
				var dir:=(v-u).normalized();var basis:=Basis.looking_at(-dir,Vector3.UP)
				var rail:=BoxShape3D.new();rail.size=Vector3(.18,1.14,seg_len+.04)
				var rc:=CollisionShape3D.new();rc.shape=rail
				rc.transform=Transform3D(basis,(u+v)*.5+Vector3.UP*.56);body.add_child(rc)
	_sign(points[0]+Vector3.UP*1.8,label,.015)
	_sign(points[-1]+Vector3.UP*1.8,"三岛步道 · "+label.get_slice(" · ",0),.015)

func _is_rail_post_skipped(p: Vector3, label: String) -> bool:
	if "环殿观景廊" in label:
		if p.x < 445.0 and p.z > -503.0 and p.z < -497.0:
			return true
		if p.z > -481.5 and p.x > 463.4 and p.x < 468.6:
			return true
	if "云岫北桥" in label and p.x > -101.0:
		return true
	if "云岫南桥" in label and p.x > -88.0:
		return true
	if "星潮连桥" in label and p.x < -21.5:
		return true
	return false

func _trim_rail_keep_x_le(a: Vector3, b: Vector3, x_cut: float) -> Array:
	if a.x <= x_cut and b.x <= x_cut:
		return [[a, b]]
	if a.x >= x_cut and b.x >= x_cut:
		return []
	var t: float = clampf((x_cut - a.x) / (b.x - a.x), 0.0, 1.0)
	var mid: Vector3 = a.lerp(b, t)
	if a.x < x_cut:
		return [[a, mid]] if a.distance_to(mid) > 0.15 else []
	return [[mid, b]] if mid.distance_to(b) > 0.15 else []

func _trim_rail_keep_x_ge(a: Vector3, b: Vector3, x_cut: float) -> Array:
	if a.x >= x_cut and b.x >= x_cut:
		return [[a, b]]
	if a.x <= x_cut and b.x <= x_cut:
		return []
	var t: float = clampf((x_cut - a.x) / (b.x - a.x), 0.0, 1.0)
	var mid: Vector3 = a.lerp(b, t)
	if a.x > x_cut:
		return [[a, mid]] if a.distance_to(mid) > 0.15 else []
	return [[mid, b]] if mid.distance_to(b) > 0.15 else []

func _trim_rail_cut_x_gap(a: Vector3, b: Vector3, x_lo: float, x_hi: float) -> Array:
	var xmin := minf(a.x, b.x)
	var xmax := maxf(a.x, b.x)
	if xmax <= x_lo or xmin >= x_hi or absf(b.x - a.x) < 0.01:
		return [[a, b]]
	var t0 := clampf((x_lo - a.x) / (b.x - a.x), 0.0, 1.0)
	var t1 := clampf((x_hi - a.x) / (b.x - a.x), 0.0, 1.0)
	var lo_t := minf(t0, t1)
	var hi_t := maxf(t0, t1)
	var out: Array = []
	if lo_t > 0.005:
		var p_end := a.lerp(b, lo_t)
		if a.distance_to(p_end) > 0.15:
			out.append([a, p_end])
	if hi_t < 0.995:
		var p_start := a.lerp(b, hi_t)
		if p_start.distance_to(b) > 0.15:
			out.append([p_start, b])
	return out

func _rail_pieces(a:Vector3,b:Vector3,label:String)->Array:
	if "云岫北桥" in label:
		return _trim_rail_keep_x_le(a, b, -101.0)
	if "云岫南桥" in label:
		return _trim_rail_keep_x_le(a, b, -88.0)
	if "星潮连桥" in label:
		return _trim_rail_keep_x_ge(a, b, -21.5)
	if "环殿观景廊" in label and a.x<445 and b.x<445 and minf(a.z,b.z)< -503 and maxf(a.z,b.z)> -497:
		var low:=a.lerp(b,(-503-a.z)/(b.z-a.z));var high:=a.lerp(b,(-497-a.z)/(b.z-a.z))
		return [[a,low],[high,b]] if a.z<b.z else [[a,high],[low,b]]
	if "环殿观景廊" in label and maxf(a.z,b.z)> -481.5 and minf(a.z,b.z)> -484.0:
		var x_min:=minf(a.x,b.x);var x_max:=maxf(a.x,b.x)
		if x_max>463.4 and x_min<468.6 and absf(b.x-a.x)>0.01:
			var t_lo:=clampf((463.4-a.x)/(b.x-a.x),0.0,1.0)
			var t_hi:=clampf((468.6-a.x)/(b.x-a.x),0.0,1.0)
			var t0:=minf(t_lo,t_hi);var t1:=maxf(t_lo,t_hi)
			var out:Array=[]
			if t0>0.005:out.append([a,a.lerp(b,t0)])
			if t1<0.995:out.append([a.lerp(b,t1),b])
			return out
	return [[a,b]]

func _box(key: String,p: Vector3,size: Vector3) -> void:
	_builder.begin(key)
	_builder.box(Transform3D(Basis.IDENTITY,p),size)

func _beam(key: String,a: Vector3,b: Vector3,width: float) -> void:
	_builder.begin(key)
	_builder.beam(a,b,width)

func _sign(p: Vector3, words: String, size: float) -> void:
	var sign := Label3D.new()
	sign.text = words
	sign.font_size = 56
	sign.pixel_size = minf(size,.0035)
	sign.visibility_range_begin=3.5
	sign.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign.outline_size = 10
	sign.modulate = Color("#fff1cf")
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.visibility_range_end = 85
	add_child(sign)
	sign.global_position = p

func _pad(name_text: String,p: Vector3,width: float = 4.5) -> void:
	_box("stone",p+Vector3.DOWN*.23,Vector3(width,.46,width))
	_builder.begin("light")
	for i in range(16):
		var a := TAU*i/16
		var b := TAU*(i+1)/16
		_builder.beam(p+Vector3(cos(a),.016,sin(a))*1.5,p+Vector3(cos(b),.016,sin(b))*1.5,.07)
	var body := StaticBody3D.new()
	body.name = name_text
	add_child(body)
	var shape := BoxShape3D.new()
	shape.size = Vector3(width,.46,width)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = p+Vector3.DOWN*.23
	body.add_child(cs)

func _build_stops() -> void:
	if layer != null and bool(layer.get("island_enabled")):
		var shore := Vector3(-446,2.22,300.0)
		var island := Vector3(-653,4.06,300.0)
		_link_stops(shore,island,"云岫接驳 · 海岸","云岫接驳 · 登岛",5.5,8.0)
	_build_sky_terrace()
	_sign(Vector3(288,_height(288,246)+1.6,246),"建筑寻景 · 按 Y 查看线索",.010)
	for vista in VISTAS:
		var xz: Vector2 = vista[2]
		_sign(Vector3(xz.x,_height(xz.x,xz.y)+1.6,xz.y),"建筑寻景 · "+str(vista[1]),.008)

func _build_sky_terrace() -> void:
	var ground := Vector3(438,_height(438,-435)+.18,-435)
	var terrace := Vector3(466,112.15,-483.5)
	_terrace_from = ground
	_terrace_to = terrace
	_terrace_outbound_curve = _build_terrace_curve(ground, terrace)
	_pad("SwordLaunch",ground,3.6)
	_pad("FloatingLanding",terrace,5.2)
	# Walk around the original main hall. The original roof and rock remain visible.
	var ring := PackedVector3Array([
		terrace,Vector3(446,112.15,-483.5),Vector3(446,112.15,-521.2),
		Vector3(486,112.15,-521.2),Vector3(486,112.15,-483.5),terrace
	])
	_bridge(ring,"浮空宫苑 · 环殿观景廊",false)
	_build_palace_return_bridge()
	_link_stops(ground,terrace,"浮空宫苑 · 御剑起飞","浮空宫苑 · 回望台",8.4,14.0)

func _build_palace_return_bridge() -> void:
	# Solid 4.6m-wide deck/stone connector bridge with side rails from FloatingLanding (466, 112.15, -483.5)
	# through the opened south rail of 环殿观景廊 directly to return_palace_south (466, 112.15, -476.0).
	var bridge_y := 112.15
	var vis_z0 := -480.65
	var vis_z1 := -476.25
	var vis_len := absf(vis_z1 - vis_z0)
	var vis_mid := Vector3(466.0, bridge_y, (vis_z0 + vis_z1) * 0.5)
	_box("deck", vis_mid + Vector3.DOWN * 0.04, Vector3(4.6, 0.06, vis_len))
	_box("stone", vis_mid + Vector3.DOWN * 0.23, Vector3(4.72, 0.34, vis_len))

	var body := StaticBody3D.new()
	body.name = "PalaceSouthReturnBridge"
	add_child(body)
	# Continuous flush floor collider spanning full (466, 112.15, -483.5) -> (466, 112.15, -476.0).
	var floor_sh := BoxShape3D.new()
	floor_sh.size = Vector3(4.6, 0.42, 7.8)
	var floor_cs := CollisionShape3D.new()
	floor_cs.shape = floor_sh
	floor_cs.position = Vector3(466.0, bridge_y - 0.21, -479.75)
	body.add_child(floor_cs)

	# Side rails & posts along the connector span (stopping cleanly at return_palace_south entry).
	var rail_z0 := -480.65
	var rail_z1 := -477.75
	var rail_len := absf(rail_z1 - rail_z0)
	var rail_mid_z := (rail_z0 + rail_z1) * 0.5
	for sx in [-2.24, 2.24]:
		var rx := 466.0 + float(sx)
		_beam("wood", Vector3(rx, bridge_y + 0.90, rail_z0), Vector3(rx, bridge_y + 0.90, rail_z1), 0.16)
		for pz in [rail_z0 + 0.12, rail_z1 - 0.12]:
			_box("wood", Vector3(rx, bridge_y + 0.48, pz), Vector3(0.19, 0.96, 0.19))
		_box("light", Vector3(rx, bridge_y + 1.02, rail_z1 - 0.12), Vector3(0.23, 0.22, 0.23))
		var rsh := BoxShape3D.new()
		rsh.size = Vector3(0.18, 1.14, rail_len + 0.08)
		var rcs := CollisionShape3D.new()
		rcs.shape = rsh
		rcs.position = Vector3(rx, bridge_y + 0.56, rail_mid_z)
		body.add_child(rcs)

func _build_terrace_curve(from_p: Vector3, to_p: Vector3) -> Curve3D:
	var ascending := from_p.y <= to_p.y
	var pts := PackedVector3Array([
		from_p + Vector3.UP * 0.14,
		from_p.lerp(to_p, 0.22) + Vector3.UP * (6.5 if ascending else 9.0),
		from_p.lerp(to_p, 0.50) + Vector3.UP * 13.5,
		from_p.lerp(to_p, 0.78) + Vector3.UP * (9.0 if ascending else 6.5),
		to_p + Vector3.UP * 0.14,
	])
	var c := Curve3D.new()
	c.bake_interval = 0.25
	_populate_smooth_curve(c, pts)
	return c

func _link_stops(a: Vector3,b: Vector3,a_name: String,b_name: String,seconds: float,rise: float) -> void:
	stops.append({"p":a,"to":b,"name":a_name,"dest":b_name,"time":seconds,"rise":rise})
	stops.append({"p":b,"to":a,"name":b_name,"dest":a_name,"time":seconds,"rise":rise})
	_sign(a+Vector3.UP*1.45,a_name+"  [Y]",.013)
	_sign(b+Vector3.UP*1.45,b_name+"  [Y]",.013)

func _near_stop() -> Dictionary:
	var nearest:Dictionary={};var distance:=3.65
	for stop in stops:
		var candidate:=player.global_position.distance_to(stop.p)
		if candidate<=distance:nearest=stop;distance=candidate
	return nearest

func _start_flight(stop: Dictionary) -> void:
	_leave_local_motion()
	flight_from = stop.p
	flight_to = stop.to
	flight_label = stop.dest
	flight_duration = stop.time
	flight_rise = stop.rise
	flight_time = 0.0
	_steer_sway = 0.0
	_boost_left = 0.0
	_water_portal_flight = false
	for r in _sword_rings:
		r.hit = false
	var itinerary:PackedVector3Array=stop.get("itinerary",PackedVector3Array())
	_flight_itinerary=itinerary.duplicate()
	_flight_distance=0.0
	_terrace_active_curve = _build_terrace_curve(flight_from, flight_to) if (_flight_itinerary.size() <= 1 and _is_terrace_flight()) else null
	var init_dir:=Vector3(flight_to.x-flight_from.x,0.0,flight_to.z-flight_from.z)
	_last_flight_heading=init_dir.normalized() if init_dir.length_squared()>.0001 else Vector3.FORWARD
	var init_yaw := atan2(-_last_flight_heading.x, -_last_flight_heading.z)
	in_flight = true
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player.set("yaw", init_yaw)
	var fig: Variant = player.get("figure")
	if fig is Node3D:
		(fig as Node3D).rotation = Vector3(0.0, init_yaw, 0.0)
	_reset_player_interpolation()
	var init_look := _last_flight_heading
	if _terrace_active_curve != null and _terrace_active_curve.get_baked_length() > 1.0:
		var t0 := _terrace_active_curve.sample_baked(1.0) - _terrace_active_curve.sample_baked(0.0)
		if t0.length_squared() > 0.0001 and absf(t0.normalized().dot(Vector3.UP)) < 0.94:
			init_look = t0.normalized()
	_flight_blade.global_position=player.global_position+Vector3.DOWN*.12
	_flight_blade.global_basis=Basis.looking_at(init_look,Vector3.UP)
	_flight_blade.show()
	if is_instance_valid(_sword_trail):
		_sword_trail.global_position=_flight_blade.global_position-init_look*1.9
		_sword_trail.global_basis=_flight_blade.global_basis
		_sword_trail.show()
	_play_travel_sfx("sword_go", -5.0)
	if _flight_itinerary.size()>1:_build_flight_curve()

func _filter_flight_waypoints(raw:PackedVector3Array)->PackedVector3Array:
	var start:=raw[0];var end:=raw[raw.size()-1]
	var kept:=PackedVector3Array([start])
	for i in range(1,raw.size()-1):
		var cand:=raw[i]
		var h_start:=Vector2(cand.x-start.x,cand.z-start.z).length()
		var h_end:=Vector2(cand.x-end.x,cand.z-end.z).length()
		var h_prev:=Vector2(cand.x-kept[kept.size()-1].x,cand.z-kept[kept.size()-1].z).length()
		if h_start>=20.0 and h_end>=20.0 and h_prev>=18.0:
			kept.append(cand)
	kept.append(end)
	return kept

func _build_flight_waypoints(kept:PackedVector3Array)->PackedVector3Array:
	var start:=kept[0];var end:=kept[kept.size()-1]
	if kept.size()==2:
		var horiz_dist:=Vector2(end.x-start.x,end.z-start.z).length()
		if horiz_dist<.05:
			return PackedVector3Array([start+Vector3.UP*.12,start.lerp(end,.5)+Vector3.UP*4.0,end+Vector3.UP*.12])
		var climb_dist:=minf(horiz_dist*.30,clampf(horiz_dist*.25,2.5,12.0))
		var t_climb:=climb_dist/horiz_dist
		var shoulder_rise:=clampf(horiz_dist*.14,2.6,7.5)
		var p_start:=start+Vector3.UP*.12
		var p_climb:=start.lerp(end,t_climb)+Vector3.UP*shoulder_rise
		var p_approach:=start.lerp(end,1.0-t_climb)+Vector3.UP*shoulder_rise
		var p_end:=end+Vector3.UP*.12
		if horiz_dist>28.0:
			var apex_h:=maxf(flight_rise,14.0)
			return PackedVector3Array([p_start,p_climb,start.lerp(end,.35)+Vector3.UP*apex_h,start.lerp(end,.65)+Vector3.UP*apex_h,p_approach,p_end])
		var mid_rise:=clampf(horiz_dist*.35,3.8,7.0)
		return PackedVector3Array([p_start,p_climb,start.lerp(end,.5)+Vector3.UP*mid_rise,p_approach,p_end])
	var cruise_lift:=maxf(28.0,flight_rise)
	var pts:=PackedVector3Array([start+Vector3.UP*.12])
	var first_mid:=kept[1]+Vector3.UP*cruise_lift
	var first_horiz:=Vector2(kept[1].x-start.x,kept[1].z-start.z).length()
	var climb_dist:=clampf(first_horiz*.25,2.5,12.0)
	var t0:=minf(.32,climb_dist/maxf(1.0,first_horiz))
	pts.append(Vector3(lerpf(start.x,first_mid.x,t0),maxf(start.y+4.5,lerpf(start.y,first_mid.y,t0*.85)),lerpf(start.z,first_mid.z,t0)))
	for k in range(1,kept.size()-1):
		pts.append(kept[k]+Vector3.UP*cruise_lift)
	var last_mid:=kept[kept.size()-2]+Vector3.UP*cruise_lift
	var last_horiz:=Vector2(end.x-kept[kept.size()-2].x,end.z-kept[kept.size()-2].z).length()
	var approach_dist:=clampf(last_horiz*.25,2.5,12.0)
	var t1:=minf(.32,approach_dist/maxf(1.0,last_horiz))
	pts.append(Vector3(lerpf(end.x,last_mid.x,t1),maxf(end.y+4.5,lerpf(end.y,last_mid.y,t1*.85)),lerpf(end.z,last_mid.z,t1)))
	pts.append(end+Vector3.UP*.12)
	return pts

func _populate_smooth_curve(curve:Curve3D,pts:PackedVector3Array)->void:
	curve.clear_points()
	for i in range(pts.size()):
		if i==0:
			curve.add_point(pts[0],Vector3.ZERO,(pts[1]-pts[0])*.25)
		elif i==pts.size()-1:
			curve.add_point(pts[i],(pts[i-1]-pts[i])*.25,Vector3.ZERO)
		else:
			var prev_seg:=pts[i]-pts[i-1]
			var next_seg:=pts[i+1]-pts[i]
			var chord:=pts[i+1]-pts[i-1]
			var dir:=(chord if chord.length_squared()>.0001 else next_seg).normalized()
			var h_len:=minf(prev_seg.length(),next_seg.length())*.24
			var in_vec:=-dir*minf(h_len,prev_seg.length()*.30)
			var out_vec:=dir*minf(h_len,next_seg.length()*.30)
			var min_in_y:=minf(pts[i-1].y,pts[i].y)-pts[i].y
			if in_vec.y<min_in_y:in_vec.y=min_in_y
			var min_out_y:=minf(pts[i].y,pts[i+1].y)-pts[i].y
			if out_vec.y<min_out_y:out_vec.y=min_out_y
			curve.add_point(pts[i],in_vec,out_vec)

func _build_flight_curve()->void:
	var kept:=_filter_flight_waypoints(_flight_itinerary)
	var pts:=_build_flight_waypoints(kept)
	_flight_curve=Curve3D.new();_flight_curve.bake_interval=.25
	for attempt in range(12):
		_populate_smooth_curve(_flight_curve,pts)
		var hits:=_blocked_curve_points(_flight_curve)
		if hits.is_empty():break
		if attempt==11:
			_end_flight(flight_from,true)
			layer.main.call("notify","御剑线路暂有遮挡，已返回出发台")
			return
		var lift_indices:Dictionary={}
		var max_idx:=pts.size()-2
		if max_idx>=1:
			for hit_p in hits:
				var best_idx:=1
				var best_d:=INF
				for k in range(1,max_idx+1):
					var d2:=Vector2(pts[k].x-hit_p.x,pts[k].z-hit_p.z).length()
					if d2<best_d:
						best_d=d2
						best_idx=k
				lift_indices[best_idx]=true
			for k in lift_indices.keys():
				pts[int(k)].y+=4.0
	_flight_distance=0.0

func _blocked_curve_points(curve:Curve3D)->PackedVector3Array:
	const PAD_MARGIN:=1.5
	var hits:=PackedVector3Array()
	var length:=curve.get_baked_length()
	if length<=PAD_MARGIN*2.0:return hits
	var shape:=CapsuleShape3D.new();shape.radius=.34;shape.height=1.65
	var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.exclude=[player.get_rid()]
	var space:=player.get_world_3d().direct_space_state
	var steps:=maxi(1,ceili(length/.25))
	for i in range(steps+1):
		var d:=length*float(i)/float(steps)
		if d<PAD_MARGIN or d>length-PAD_MARGIN:continue
		var p:=curve.sample_baked(d)
		query.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*.85)
		if not space.intersect_shape(query,1).is_empty():hits.append(p)
	return hits

func curve_clear(curve:Curve3D)->bool:
	return _blocked_curve_points(curve).is_empty()

func _reset_player_interpolation()->void:
	if player is Node3D:
		(player as Node3D).reset_physics_interpolation()
	for c in player.get_children():
		if c is Node3D:
			(c as Node3D).reset_physics_interpolation()

func _end_flight(target: Vector3, cancelled: bool = false) -> void:
	var dest := _portal_cancel_pos if (cancelled and _water_portal_flight and _portal_cancel_pos != Vector3.ZERO) else target
	layer.teleport(dest+Vector3.UP*.11)
	_reset_player_interpolation()
	player.set_physics_process(true)
	player.call("reset_jump_state")
	in_flight = false
	_water_portal_flight = false
	_steer_sway = 0.0
	_boost_left = 0.0
	_flight_curve=null;_terrace_active_curve=null;_flight_itinerary=PackedVector3Array();_flight_distance=0.0;_jump_buffer=0;_jumps_used=0
	_jump_down=Input.is_key_pressed(KEY_SPACE)
	var fig: Variant = player.get("figure")
	if fig is Node3D:
		(fig as Node3D).rotation = Vector3(0.0, (fig as Node3D).rotation.y, 0.0)
	_flight_blade.hide()
	if is_instance_valid(_sword_trail):
		_sword_trail.hide()
	if is_instance_valid(_water_aura):
		_water_aura.hide()
	if layer.safety != null:
		layer.safety.safe_point = dest+Vector3.UP*.12
		layer.safety.has_safe = true
		if layer.safety.has_method("on_post_travel"):
			layer.safety.call("on_post_travel", dest+Vector3.UP*.11)
	layer.main.call("notify","已返回出发台" if cancelled else "已到达 · "+flight_label)

func _physics_process(delta: float) -> void:
	if in_flight:
		var g:Node = _glider()
		if g != null and bool(g.call("is_active")):
			g.call("step_flight", delta)
			return
		var f:Node = _ferry()
		if f != null and bool(f.call("is_riding")):
			f.call("step_ride", delta)
			return
		var w:Node = _whale()
		if w != null and bool(w.call("is_riding")):
			w.call("step_ride", delta)
			return
		if _flight_curve!=null:
			var length:=_flight_curve.get_baked_length()
			var cruise_speed:=clampf(14.0+length*.018,18.0,42.0)
			var accel_dist:=clampf(length*.14,3.5,18.0)
			var decel_dist:=clampf(length*.16,4.0,22.0)
			var ramp_in:=lerpf(3.5,cruise_speed,smoothstep(0.0,accel_dist,_flight_distance))
			var ramp_out:=lerpf(3.2,cruise_speed,smoothstep(0.0,decel_dist,length-_flight_distance))
			var speed:=minf(cruise_speed,minf(ramp_in,ramp_out))
			_flight_distance=minf(length,_flight_distance+speed*delta)
			var at:=_flight_curve.sample_baked(_flight_distance)
			var back:=_flight_curve.sample_baked(maxf(0.0,_flight_distance-.8))
			var ahead:=_flight_curve.sample_baked(minf(length,_flight_distance+.8))
			var tangent:=ahead-back
			var flat:=Vector3(tangent.x,0.0,tangent.z)
			if flat.length_squared()>.0001:_last_flight_heading=flat.normalized()
			var dir3d:=tangent.normalized() if tangent.length_squared()>.0001 else _last_flight_heading
			var look_dir:=_last_flight_heading if absf(dir3d.dot(Vector3.UP))>.94 else dir3d
			player.global_position=at
			_flight_blade.global_position=at+Vector3.DOWN*.12
			_flight_blade.global_basis=Basis.looking_at(look_dir,Vector3.UP)
			if is_instance_valid(_sword_trail):
				_sword_trail.global_position=_flight_blade.global_position-look_dir*1.9
				_sword_trail.global_basis=_flight_blade.global_basis
			var figure:Variant=player.get("figure")
			if figure is Node3D:
				(figure as Node3D).rotation.y=atan2(-_last_flight_heading.x,-_last_flight_heading.z)
			if _flight_distance>=length:
				var final_target:Vector3=_flight_itinerary[_flight_itinerary.size()-1] if not _flight_itinerary.is_empty() else flight_to
				_end_flight(final_target)
			return
		var step_dt := delta
		if _boost_left > 0.0:
			_boost_left = maxf(0.0, _boost_left - delta)
			step_dt *= 1.38
		flight_time += step_dt
		var t := clampf(flight_time/flight_duration,0,1)
		var eased := smoothstep(0,1,t)
		if _water_portal_flight:
			var arc_y := sin(t * PI) * flight_rise
			var swirl_r := (1.0 - t) * sin(t * PI) * 5.2
			var swirl_ang := t * TAU * 1.5
			var wp := flight_from.lerp(flight_to, eased) + Vector3(cos(swirl_ang) * swirl_r, arc_y, sin(swirl_ang) * swirl_r)
			player.global_position = wp
			if is_instance_valid(_water_aura):
				_water_aura.global_position = wp + Vector3.UP * 0.4
				_water_aura.rotation.y += delta * 4.5
		else:
			if _is_terrace_flight() and _terrace_active_curve != null:
				var baked := _terrace_active_curve.get_baked_length()
				var curve_t := lerpf(t, eased, 0.72)
				var dist := curve_t * baked
				var base_pos := _terrace_active_curve.sample_baked(dist)
				var tan3 := _terrace_active_curve.sample_baked(minf(baked, dist + 0.85)) - _terrace_active_curve.sample_baked(maxf(0.0, dist - 0.85))
				var flat_tan := Vector3(tan3.x, 0.0, tan3.z)
				var fwd := flat_tan.normalized() if flat_tan.length_squared() > 0.0001 else _last_flight_heading
				_last_flight_heading = fwd
				# Right-hand lateral vector: D moves right (+side), A moves left (-side)!
				var side := fwd.cross(Vector3.UP).normalized()
				var steer := float(_key(KEY_D, KEY_RIGHT)) - float(_key(KEY_A, KEY_LEFT))
				_steer_sway = clampf(_steer_sway + steer * delta * 8.5, -5.8, 5.8)
				if absf(steer) < 0.01:
					_steer_sway = move_toward(_steer_sway, 0.0, delta * 3.2)
				var sway_env := sin(t * PI)
				var world_pos := base_pos + side * (_steer_sway * sway_env)
				_check_wind_rings(world_pos)
				var dir3d := (tan3.normalized() + side * (steer * 0.22 * sway_env)).normalized()
				var look_dir := fwd if absf(dir3d.dot(Vector3.UP)) > 0.94 else dir3d
				var roll_bank := clampf(_steer_sway * 0.055 + steer * 0.14, -0.34, 0.34)
				var blade_basis := Basis.looking_at(look_dir, Vector3.UP) * Basis(Vector3.FORWARD, roll_bank)
				player.global_position = world_pos
				_flight_blade.global_position = world_pos + Vector3.DOWN * 0.12
				_flight_blade.global_basis = blade_basis
				if is_instance_valid(_sword_trail):
					_sword_trail.global_position = _flight_blade.global_position - look_dir * 1.9
					_sword_trail.global_basis = blade_basis
				var fig_t: Variant = player.get("figure")
				if fig_t is Node3D:
					(fig_t as Node3D).rotation = Vector3(0.0, atan2(-fwd.x, -fwd.z), 0.0)
			else:
				var base_pos := flight_from.lerp(flight_to,eased)+Vector3.UP*(sin(t*PI)*flight_rise+.1)
				var t_next := minf(1.0, t + 0.02)
				var e_next := smoothstep(0.0, 1.0, t_next)
				var next_pos := flight_from.lerp(flight_to, e_next) + Vector3.UP * (sin(t_next * PI) * flight_rise + 0.1)
				var tan3 := next_pos - base_pos
				var dir := flight_to-flight_from
				dir.y = 0.0
				var fwd := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
				_last_flight_heading = fwd
				var dir3d := tan3.normalized() if tan3.length_squared() > 0.0001 else fwd
				var look_dir := fwd if absf(dir3d.dot(Vector3.UP)) > 0.94 else dir3d
				player.global_position = base_pos
				_flight_blade.global_position = player.global_position+Vector3.DOWN*.12
				_flight_blade.global_basis = Basis.looking_at(look_dir,Vector3.UP)
				if is_instance_valid(_sword_trail):
					_sword_trail.global_position = _flight_blade.global_position - look_dir * 1.9
					_sword_trail.global_basis = _flight_blade.global_basis
				var fig_s: Variant = player.get("figure")
				if fig_s is Node3D:
					(fig_s as Node3D).rotation = Vector3(0.0, atan2(-fwd.x, -fwd.z), 0.0)
		if t >= 1.0:
			_end_flight(flight_to)
		return
	_update_island_motion(delta)

func on_link(p: Vector3) -> bool:
	for line in links:
		for i in range(line.size()-1):
			var a: Vector3 = line[i]
			var b: Vector3 = line[i+1]
			var a2 := Vector2(a.x,a.z)
			var b2 := Vector2(b.x,b.z)
			var at := Vector2(p.x,p.z)
			var near := Geometry2D.get_closest_point_to_segment(at,a2,b2)
			var t := a2.distance_to(near)/maxf(.01,a2.distance_to(b2))
			var deck_y := lerpf(a.y,b.y,t)
			if near.distance_to(at) <= BRIDGE_WIDTH*.5+.45 and p.y > deck_y-.65 and p.y < deck_y+5.0:
				return true
	return false

func _is_ui_overlay_blocking() -> bool:
	if layer == null:
		return false
	var main_node: Node = layer.get("main") as Node
	if is_instance_valid(main_node):
		for ui_prop in ["menu", "modal"]:
			var ctrl: Variant = main_node.get(ui_prop)
			if ctrl is CanvasItem and (ctrl as CanvasItem).is_visible_in_tree():
				return true
	var hp: Variant = layer.get("haien_park")
	if is_instance_valid(hp) and hp.get("palace") != null:
		var pal: Variant = hp.get("palace")
		if pal.has_method("is_modal_open") and bool(pal.call("is_modal_open")):
			return true
	for pair in [["story_ui", "is_blocking_input"], ["world_map_ui", "is_open"], ["gameplay_guide_ui", "is_open"]]:
		var mod: Variant = layer.get(pair[0])
		if is_instance_valid(mod) and mod.has_method(pair[1]) and bool(mod.call(pair[1])):
			return true
	return false

func _has_external_physics_lock(ignore_map_travel: bool = false) -> bool:
	if player == null or layer == null:
		return true
	if native_transport_active():
		return true
	if is_instance_valid(layer.wheel) and bool(layer.wheel.get("riding")):
		return true
	if bool(player.get("program_driven")) and not bool(player.get("automated_motion")):
		return true
	for mk in ["sky_lift_attached", "haien_ride_active", "haien_elevator_active", "river_cruise_active", "tower_elevator_active", "castle_elevator_active", "sky_transport_active"]:
		if bool(player.get_meta(mk, false)):
			return true
	if layer.world_map_ui != null and layer.world_map_ui.has_method("is_open") and bool(layer.world_map_ui.call("is_open")):
		return true
	if layer.gameplay_guide_ui != null and layer.gameplay_guide_ui.has_method("is_open") and bool(layer.gameplay_guide_ui.call("is_open")):
		return true
	if layer.overhead != null and bool(layer.overhead.get("enabled")):
		return true
	if not ignore_map_travel and layer.map_marker != null and bool(layer.map_marker.get("travelling")):
		return true
	return false

func _needs_local_motion() -> bool:
	if native_transport_active():return false
	if player.has_meta("sky_lift_attached"):return false
	if bool(player.get_meta("haien_ride_active", false)) or bool(player.get_meta("haien_elevator_active", false)):return false
	if bool(player.get_meta("river_cruise_active", false)) or bool(player.get_meta("tower_elevator_active", false)) or bool(player.get_meta("castle_elevator_active", false)):return false
	if layer.world_map_ui != null and layer.world_map_ui.has_method("is_open") and bool(layer.world_map_ui.call("is_open")):return false
	if layer.safety != null and bool(layer.safety.get("submerged")):return false
	if layer.overhead!=null and layer.overhead.enabled:return false
	if layer.map_marker != null and layer.map_marker.travelling:
		return false
	var p := player.global_position
	var boat:Node=player.get("boat_controller")
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty():return false
	if _local_motion and not player.is_on_floor():return true
	if layer.get("surfaces")!=null and layer.surfaces.contains(p):return true
	if layer.passability!=null and layer.passability.contains(p):return true
	if layer.get("sky_expansion")!=null and (layer.sky_expansion.contains(p,false) or (layer.sky_expansion.has_method("contains_extra") and layer.sky_expansion.contains_extra(p))):return true
	var f_chk:Node = _ferry()
	if f_chk != null and f_chk.has_method("in_dock_zone") and bool(f_chk.call("in_dock_zone", p)):return true
	var g_chk:Node = _glider()
	if g_chk != null and g_chk.has_method("contains_platform") and bool(g_chk.call("contains_platform", p)):return true
	var w_chk:Node = _whale()
	if w_chk != null and w_chk.has_method("in_dock_zone") and bool(w_chk.call("in_dock_zone", p)):return true
	# Sea Torii timber pier & mirror approach corridor (avoids legacy deep-water wade lock).
	if p.x >= 600.0 and p.x <= 622.0 and p.z >= -350.0 and p.z <= -340.0 and p.y >= -3.5 and p.y <= 4.0:return true
	if layer.get("rivers")!=null and layer.rivers.contains(p):return true
	if layer.coral_landscape != null and layer.coral_landscape.contains_land(p):return true
	# Existing elevated decks are also owned while stepping off their visible edge.
	if p.y>75 and p.x>390 and p.x<590 and p.z< -445 and p.z> -600:return true
	if layer.sky_island != null and layer.sky_island.has_method("contains_land"):
		if p.y > -.6 and layer.sky_island.contains_land(p):
			return true
	if layer.roads != null and layer.roads.on_repaired_road(p):
		return true
	return on_link(p)

func _leave_local_motion() -> void:
	if not _local_motion:
		return
	_local_motion = false
	player.floor_snap_length = _old_snap
	player.floor_constant_speed=_old_constant_speed
	_air_horizontal_scale=1.0
	if player.is_on_floor():player.call("reset_jump_state")
	var ext_lock := _has_external_physics_lock()
	_pending_physics_restore = ext_lock
	player.set_physics_process(not ext_lock)
	_floor_coyote = 0.0
	_jump_buffer = 0.0
	_jumps_used = 0

func native_transport_active()->bool:
	return is_instance_valid(_native_transport) and (bool(_native_transport.call("is_riding")) or bool(_native_transport.get("restoring")) or bool(_native_transport.get("preparing_board")))

func native_transport_controller()->Node:
	return _native_transport

func release_native_transport_for_travel()->bool:
	if not is_instance_valid(_native_transport):return true
	_native_transport.call("release_for_travel")
	return not native_transport_active()

func release_motion_for_travel() -> void:
	_leave_local_motion()

func _update_island_motion(delta: float) -> void:
	var jump := Input.is_physical_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SPACE)
	var pressed := jump and not _jump_down
	_jump_down = jump
	if not _needs_local_motion():
		_leave_local_motion()
		if _pending_physics_restore and not _has_external_physics_lock():
			_pending_physics_restore = false
			player.set_physics_process(true)
		return
	if bool(player.get("seated")):
		_leave_local_motion()
		return
	if not bool(player.get("enabled")):
		return
	if bool(player.get("program_driven")) or bool(player.get("automated_motion")):
		return
	_pending_physics_restore = false
	if not _local_motion:
		if not player.is_physics_processing() and (bool(player.get("automated_motion")) or bool(player.get("program_driven"))):
			return
		_local_motion = true
		_old_snap = player.floor_snap_length
		_old_constant_speed=player.floor_constant_speed
		player.floor_snap_length = .32
		player.floor_constant_speed=true
	# Native menu/scene callbacks may re-enable the character after acquisition.
	# Claim motion before its physics callback on every frame that we own it.
	player.set_physics_process(false)
	var move := Vector2(
		float(_key(KEY_D,KEY_RIGHT))-float(_key(KEY_A,KEY_LEFT)),
		float(_key(KEY_W,KEY_UP))-float(_key(KEY_S,KEY_DOWN))
	).limit_length()
	var yaw: float = player.get("yaw")
	var fwd := Vector3(-sin(yaw),0,-cos(yaw))
	var side := Vector3(cos(yaw),0,-sin(yaw))
	var speed: float = float(player.get("walk_speed"))
	var shift_held := Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SHIFT)
	if shift_held:
		speed *= float(player.get("run_multiplier"))
	var target_horiz := (fwd*move.y+side*move.x)*speed
	var velocity := Vector3(
		move_toward(player.velocity.x, target_horiz.x, delta * 48.0),
		0.0,
		move_toward(player.velocity.z, target_horiz.z, delta * 48.0)
	)
	var grounded:=player.is_on_floor()
	var ground_rise:=0.0
	if grounded:
		var normal:=player.get_floor_normal()
		if normal.y>.65 and velocity.length_squared()>.001:
			var cur_horiz_len := Vector2(velocity.x, velocity.z).length()
			var tangent:=velocity.slide(normal).normalized()*cur_horiz_len
			velocity.x=tangent.x;velocity.z=tangent.z;ground_rise=tangent.y
			_air_horizontal_scale=Vector2(tangent.x,tangent.z).length()/maxf(.001,cur_horiz_len)
		elif move.length_squared()<.001:_air_horizontal_scale=1.0
	else:
		velocity.x*=_air_horizontal_scale;velocity.z*=_air_horizontal_scale
	velocity.y = player.velocity.y
	_floor_coyote = .095 if player.is_on_floor() else maxf(0,_floor_coyote-delta)
	_jump_buffer = .12 if pressed else maxf(0,_jump_buffer-delta)
	if grounded:
		_jumps_used = 0
	elif _floor_coyote <= 0:
		_jumps_used = maxi(1,_jumps_used)
	var takeoff:=false
	if _jump_buffer > 0 and _jumps_used < 2:
		var slope_rise:=0.0
		if player.is_on_floor() or _floor_coyote>0:
			var normal:=player.get_floor_normal()
			if normal.y>.65:slope_rise=maxf(0.0,-(normal.x*velocity.x+normal.z*velocity.z)/normal.y)
		velocity.y = 6.7+slope_rise
		takeoff=true
		_jumps_used += 1
		_jump_buffer = 0.0
		_floor_coyote = 0.0
	elif player.is_on_floor():
		velocity.y = ground_rise-.75
		if move.length_squared() > 0.01 and Vector2(velocity.x, velocity.z).length() > 0.15:
			_apply_micro_step_assist(delta, Vector3(velocity.x, 0.0, velocity.z).normalized())
	else:
		velocity.y -= 17.2*delta
	player.velocity = velocity
	player.move_and_slide()
	if grounded and not takeoff and _jumps_used==0:player.apply_floor_snap()
	_update_figure(move,delta)


func _apply_micro_step_assist(_delta: float, move_dir: Vector3) -> void:
	if player == null or player.get_world_3d() == null:
		return
	var space := player.get_world_3d().direct_space_state
	var p := player.global_position
	var low_q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 0.07, 0.0), p + Vector3(0.0, 0.07, 0.0) + move_dir * 0.52, 3, [player.get_rid()])
	if space.intersect_ray(low_q).is_empty():
		return
	var high_q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 0.28, 0.0), p + Vector3(0.0, 0.28, 0.0) + move_dir * 0.56, 3, [player.get_rid()])
	if not space.intersect_ray(high_q).is_empty():
		return
	var down_start := p + move_dir * 0.46 + Vector3(0.0, 0.30, 0.0)
	var down_q := PhysicsRayQueryParameters3D.create(down_start, down_start - Vector3(0.0, 0.32, 0.0), 3, [player.get_rid()])
	var dhit := space.intersect_ray(down_q)
	if not dhit.is_empty():
		var hit_y := (dhit["position"] as Vector3).y
		var normal := dhit["normal"] as Vector3
		var rise := hit_y - p.y
		if normal.y > 0.72 and rise > 0.015 and rise <= 0.24:
			player.global_position.y += rise + 0.015

func _update_figure(move: Vector2,delta: float) -> void:
	var figure: Node3D = player.get("figure")
	if figure == null:
		return
	var travel := player.get_position_delta()
	if move.length_squared()>.01 and Vector2(travel.x,travel.z).length_squared()>.0001:
		figure.rotation.y = lerp_angle(figure.rotation.y, atan2(-travel.x,-travel.z), minf(1.0, delta * 14.0))
		_stride += Vector2(travel.x,travel.z).length()*.91
	var angle := sin(_stride)*.43 if move.length_squared()>.01 and player.is_on_floor() else 0.0
	var legs: Array = player.get("legs")
	var arms: Array = player.get("arms")
	for i in range(legs.size()):
		if legs[i] is Node3D:
			legs[i].rotation.x = lerpf(legs[i].rotation.x,angle*(1 if i%2==0 else -1),minf(1,delta*16))
	for i in range(arms.size()):
		if arms[i] is Node3D:
			arms[i].rotation.x = lerpf(arms[i].rotation.x,-angle*.72*(1 if i%2==0 else -1),minf(1,delta*16))

func _key(code: Key, arrow: Key) -> bool:
	return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code) or Input.is_physical_key_pressed(arrow) or Input.is_key_pressed(arrow)

func _process(delta: float) -> void:
	for r in _sword_rings:
		if is_instance_valid(r.mi):
			r.mi.rotate_object_local(Vector3.UP, delta * 0.85)
	if not is_instance_valid(_hint) or not is_instance_valid(_hint_panel):
		return
	var show_hint := false
	if in_flight:
		var g:Node = _glider()
		var f:Node = _ferry()
		var w:Node = _whale()
		if g != null and bool(g.call("is_active")):
			_hint.text = str(g.call("flight_status_text"))
		elif f != null and bool(f.call("is_riding")):
			_hint.text = str(f.call("ride_status_text"))
		elif w != null and bool(w.call("is_riding")):
			_hint.text = str(w.call("ride_status_text"))
		elif _water_portal_flight:
			_hint.text = flight_label + "  ·  Esc 返回海镜岸边"
		elif _is_terrace_flight():
			_hint.text = flight_label + (" · 风环加速中!" if _boost_left > 0.0 else " · A/D 轻微侧控") + "  ·  Esc 返回出发台"
		else:
			_hint.text = flight_label + "  ·  Esc 返回出发台"
		show_hint = true
	elif player.has_meta("sky_lift_attached"):
		var f_lift:Node = _ferry()
		if f_lift != null and f_lift.has_method("lift_status_text"):
			var st := str(f_lift.call("lift_status_text"))
			if not st.is_empty():
				_hint.text = st
				show_hint = true
	elif native_transport_active() and bool(player.get("enabled")):
		if bool(_native_transport.get("restoring")) or bool(_native_transport.get("preparing_board")):
			_hint.text="缆车正在准备 · 请稍候"
		elif bool(_native_transport.get("traveling")):
			_hint.text="缆车行进中 · 到站后按 F 下车"
		else:_hint.text="缆车已停靠 · 按 F 下车后可步行与跳跃"
		show_hint = true
	elif bool(player.get("enabled")) and not bool(player.get("seated")):
		var stop := _near_stop()
		if not stop.is_empty():
			var extra := "（支持风环加速与 A/D 侧控）" if _is_terrace_stop(stop) else ""
			_hint.text = "Y  前往 " + stop.dest + extra
			show_hint = true
		elif not _glider_hint().is_empty():
			_hint.text = _glider_hint()
			show_hint = true
		elif not _ferry_hint().is_empty():
			_hint.text = _ferry_hint()
			show_hint = true
		elif not _whale_hint().is_empty():
			_hint.text = _whale_hint()
			show_hint = true
		elif not _realm_hint().is_empty():
			_hint.text = _realm_hint()
			show_hint = true
		elif layer.get("sky_expansion")!=null and not layer.sky_expansion.hint(player.global_position).is_empty():
			_hint.text=layer.sky_expansion.hint(player.global_position); show_hint = true
		elif tour_count < VISTAS.size() and _near_vista(VISTAS[tour_count]):
			_hint.text = "Y  在入口前寻找取景角度"
			show_hint = true
	_hint_panel.visible = show_hint
	if show_hint:
		var vp := get_viewport().get_visible_rect().size
		_hint_panel.reset_size()
		_hint_panel.position = Vector2(vp.x * 0.5 - _hint_panel.size.x * 0.5, vp.y - _hint_panel.size.y - 148.0)

func _input(event: InputEvent) -> void:
	if _is_ui_overlay_blocking():
		return
	if event is InputEventMouseMotion and (_local_motion or in_flight or player.has_meta("sky_lift_attached")) and bool(player.get("enabled")):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var sensitivity: float = player.get("sensitivity")
			var yaw: float = player.get("yaw")
			var pitch: float = player.get("pitch")
			player.set("yaw",yaw-event.relative.x*sensitivity)
			player.set("pitch",clampf(pitch-event.relative.y*sensitivity*(-1.0 if bool(player.get("invert_y")) else 1.0),-1.23,1.15))
			var pivot: Node3D = player.get("pivot")
			if pivot != null:
				pivot.rotation = Vector3(float(player.get("pitch")),float(player.get("yaw")),0)
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if player.has_meta("sky_lift_attached"):
		return
	if in_flight:
		var g:Node = _glider()
		if g != null and bool(g.call("is_active")) and bool(g.call("handle_flight_key", event.keycode)):
			get_viewport().set_input_as_handled()
			return
		var f:Node = _ferry()
		if f != null and bool(f.call("is_riding")) and bool(f.call("handle_ride_key", event.keycode)):
			get_viewport().set_input_as_handled()
			return
		var w:Node = _whale()
		if w != null and bool(w.call("is_riding")) and bool(w.call("handle_ride_key", event.keycode)):
			get_viewport().set_input_as_handled()
			return
	if in_flight and event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		return
	if in_flight and event.keycode == KEY_ESCAPE:
		_end_flight(flight_from,true)
		get_viewport().set_input_as_handled()
		return
	if native_transport_active() or in_flight or not bool(player.get("enabled")) or bool(player.get("seated")) or bool(player.get_meta("river_cruise_active", false)) or Time.get_ticks_msec() < int(player.get_meta("river_cruise_disembark_until_ms", 0)):
		return
	if layer.map_marker != null and layer.map_marker.travelling:
		return
	if event.keycode == KEY_E:
		if not _glider_hint().is_empty() and _glider().call("interact", player.global_position):
			get_viewport().set_input_as_handled()
			return
		if not _ferry_hint().is_empty() and _ferry().call("interact", player.global_position):
			get_viewport().set_input_as_handled()
			return
		if not _whale_hint().is_empty() and _whale().call("interact", player.global_position):
			get_viewport().set_input_as_handled()
			return
		if layer.get("sky_expansion") != null and not layer.sky_expansion.hint(player.global_position).is_empty():
			# Allow E on Sea Torii & Star-Chime Altars without stealing unrelated prompts.
			if layer.sky_expansion.has_method("_near_sea_torii") and (bool(layer.sky_expansion.call("_near_sea_torii", player.global_position)) or "星磬" in layer.sky_expansion.hint(player.global_position)):
				if layer.sky_expansion.interact(player.global_position):
					get_viewport().set_input_as_handled()
		return
	if event.keycode != KEY_Y:
		return
	var stop := _near_stop()
	if not stop.is_empty():
		_start_flight(stop)
	elif not _glider_hint().is_empty() and _glider().call("interact", player.global_position):
		pass
	elif not _ferry_hint().is_empty() and _ferry().call("interact", player.global_position):
		pass
	elif not _whale_hint().is_empty() and _whale().call("interact", player.global_position):
		pass
	elif not _realm_hint().is_empty():
		layer.sky_island.celestial_realm.interact(player.global_position)
	elif layer.get("sky_expansion")!=null and layer.sky_expansion.interact(player.global_position):
		pass
	else:
		_visit_vista()
	get_viewport().set_input_as_handled()

func _realm_hint() -> String:
	if layer.sky_island == null or not layer.sky_island.has_method("wp"):
		return ""
	var realm: Node = layer.sky_island.celestial_realm
	return "" if realm == null else realm.hint(player.global_position)

func _near_vista(vista: Array) -> bool:
	var p := player.global_position
	return Vector2(p.x,p.z).distance_to(vista[2]) < 9.0 and absf(p.y-_height(p.x,p.z)) < 7.0

func _visit_vista() -> void:
	if tour_count >= VISTAS.size():
		layer.main.call("notify","建筑寻景已完成 · 三处建筑已收入游记")
		return
	var vista: Array = VISTAS[tour_count]
	if not _near_vista(vista):
		layer.main.call("notify","寻景 %d/3 · %s" % [tour_count,vista[4]])
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var target: Vector2 = vista[3]
	var forward := -cam.global_basis.z
	var facing := Vector2(forward.x,forward.z).normalized()
	var wanted := (target-Vector2(cam.global_position.x,cam.global_position.z)).normalized()
	if facing.dot(wanted) < .70:
		layer.main.call("notify","把镜头转向入口，再按 Y 收录")
		return
	tour_count += 1
	var file := FileAccess.open(TOUR_FILE,FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"version":1,"count":tour_count}))
	var next := "三处建筑均已收入游记" if tour_count == VISTAS.size() else str(VISTAS[tour_count][4])
	layer.main.call("notify","已收录 %s · %d/3 · %s" % [vista[1],tour_count,next])

func _load_tour() -> void:
	var file := FileAccess.open(TOUR_FILE,FileAccess.READ)
	if file == null:
		return
	var record = JSON.parse_string(file.get_as_text())
	if record is Dictionary:
		tour_count = clampi(int(record.get("count",0)),0,VISTAS.size())

func start_water_portal_flight(from_pos: Vector3, to_pos: Vector3, label: String = "海镜水柱 · 直上望月屿") -> void:
	_leave_local_motion()
	flight_from = from_pos
	flight_to = to_pos
	flight_label = label
	flight_duration = 5.6
	flight_rise = 28.0
	flight_time = 0.0
	_steer_sway = 0.0
	_boost_left = 0.0
	_flight_itinerary = PackedVector3Array()
	_flight_curve = null
	_terrace_active_curve = null
	_flight_distance = 0.0
	_water_portal_flight = true
	_portal_cancel_pos = Vector3(610.2, -0.20, -345.0)
	in_flight = true
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	_flight_blade.hide()
	if is_instance_valid(_sword_trail):
		_sword_trail.hide()
	if is_instance_valid(_water_aura):
		_water_aura.show()
	_play_travel_sfx("water_jet", -4.0)
	if layer.main != null:
		layer.main.call("notify", "海镜水柱腾空而起 · 直抵星河望月屿")

func _glider() -> Node:
	if layer == null:
		return null
	var g:Variant = layer.get("sky_glider")
	if is_instance_valid(g):
		return g
	if layer.get("sky_expansion") != null:
		var eg:Variant = layer.sky_expansion.get("glider")
		if is_instance_valid(eg):
			return eg
	return null

func _ferry() -> Node:
	if layer == null:
		return null
	var f:Variant = layer.get("sky_ferry")
	if is_instance_valid(f):
		return f
	if layer.get("sky_expansion") != null:
		var ef:Variant = layer.sky_expansion.get("ferry")
		if is_instance_valid(ef):
			return ef
	return null

func _whale() -> Node:
	if layer == null:
		return null
	var w:Variant = layer.get("sky_whale")
	if is_instance_valid(w):
		return w
	if layer.get("sky_expansion") != null:
		var ew:Variant = layer.sky_expansion.get("whale")
		if is_instance_valid(ew):
			return ew
	return null

func _glider_hint() -> String:
	var g := _glider()
	return str(g.call("hint", player.global_position)) if g != null and g.has_method("hint") else ""

func _ferry_hint() -> String:
	var f := _ferry()
	return str(f.call("hint", player.global_position)) if f != null and f.has_method("hint") else ""

func _whale_hint() -> String:
	var w := _whale()
	return str(w.call("hint", player.global_position)) if w != null and w.has_method("hint") else ""

func _is_terrace_stop(stop: Dictionary) -> bool:
	if _terrace_from == Vector3.ZERO or _terrace_to == Vector3.ZERO:
		return false
	var p:Vector3 = stop.get("p", Vector3.ZERO)
	var to:Vector3 = stop.get("to", Vector3.ZERO)
	return (p.distance_to(_terrace_from) < 1.5 and to.distance_to(_terrace_to) < 1.5) or (p.distance_to(_terrace_to) < 1.5 and to.distance_to(_terrace_from) < 1.5)

func _is_terrace_flight() -> bool:
	if _terrace_from == Vector3.ZERO or _terrace_to == Vector3.ZERO:
		return false
	return (flight_from.distance_to(_terrace_from) < 1.5 and flight_to.distance_to(_terrace_to) < 1.5) or (flight_from.distance_to(_terrace_to) < 1.5 and flight_to.distance_to(_terrace_from) < 1.5)

func _build_sword_vfx() -> void:
	_sword_vfx_root = Node3D.new()
	_sword_vfx_root.name = "SwordVFX"
	add_child(_sword_vfx_root)

	if _terrace_from != Vector3.ZERO and _terrace_to != Vector3.ZERO:
		if _terrace_outbound_curve == null:
			_terrace_outbound_curve = _build_terrace_curve(_terrace_from, _terrace_to)
		var baked := _terrace_outbound_curve.get_baked_length()
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 2.45
		ring_mesh.outer_radius = 2.75
		ring_mesh.rings = 28
		ring_mesh.ring_segments = 8
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color("#8af7ea")
		ring_mat.emission_enabled = true
		ring_mat.emission = Color("#45e6d3")
		ring_mat.emission_energy_multiplier = 1.45
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.albedo_color.a = 0.72
		ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		for frac in [0.25, 0.50, 0.75]:
			var d := baked * float(frac)
			var rp := _terrace_outbound_curve.sample_baked(d)
			var tan3 := _terrace_outbound_curve.sample_baked(minf(baked, d + 0.85)) - _terrace_outbound_curve.sample_baked(maxf(0.0, d - 0.85))
			var ring_dir := tan3.normalized() if tan3.length_squared() > 0.0001 else (_terrace_to - _terrace_from).normalized()
			var ring_basis := Basis.looking_at(ring_dir, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
			var r_mi := MeshInstance3D.new()
			r_mi.mesh = ring_mesh
			r_mi.material_override = ring_mat.duplicate()
			r_mi.position = rp
			r_mi.basis = ring_basis
			r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			r_mi.set_meta("_batch2_sky_done", true)
			r_mi.set_meta("b3_mi_done", true)
			r_mi.set_meta("b4_done", true)
			_sword_vfx_root.add_child(r_mi)
			_sword_rings.append({"p": rp, "mi": r_mi, "hit": false})

	var trail_mesh := BoxMesh.new()
	trail_mesh.size = Vector3(0.42, 0.06, 3.4)
	var trail_mat := StandardMaterial3D.new()
	trail_mat.albedo_color = Color("#aefaf2")
	trail_mat.emission_enabled = true
	trail_mat.emission = Color("#57efe0")
	trail_mat.emission_energy_multiplier = 1.6
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.albedo_color.a = 0.68
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sword_trail = MeshInstance3D.new()
	_sword_trail.mesh = trail_mesh
	_sword_trail.material_override = trail_mat
	_sword_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sword_trail.visible = false
	_sword_trail.set_meta("_batch2_sky_done", true)
	_sword_vfx_root.add_child(_sword_trail)

	var wmesh := CylinderMesh.new()
	wmesh.top_radius = 1.15
	wmesh.bottom_radius = 0.65
	wmesh.height = 3.2
	wmesh.cap_top = false
	wmesh.cap_bottom = false
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color("#74eef2")
	wmat.emission_enabled = true
	wmat.emission = Color("#3dd6ec")
	wmat.emission_energy_multiplier = 1.5
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.albedo_color.a = 0.56
	wmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_water_aura = MeshInstance3D.new()
	_water_aura.mesh = wmesh
	_water_aura.material_override = wmat
	_water_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water_aura.visible = false
	_water_aura.set_meta("_batch2_sky_done", true)
	_sword_vfx_root.add_child(_water_aura)

func _check_wind_rings(pos: Vector3) -> void:
	for row in _sword_rings:
		if bool(row.hit):
			continue
		if pos.distance_to(row.p) < 6.4:
			row.hit = true
			_boost_left = 1.25
			_play_travel_sfx("ring_boost", -5.0)
			var mi:MeshInstance3D = row.mi
			if is_instance_valid(mi):
				var tw := create_tween()
				tw.tween_property(mi, "scale", Vector3(1.55, 1.55, 1.55), 0.18).set_trans(Tween.TRANS_BACK)
				tw.tween_property(mi, "scale", Vector3.ONE, 0.35)
			if layer.main != null:
				layer.main.call("notify", "穿过御剑风环 · 御风加速!")

func _build_travel_audio() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "TravelPlaySFX"
	add_child(_sfx_player)

func _ensure_travel_wavs() -> void:
	if _snd_sword_go != null:
		return
	_snd_sword_go = _synth_wav([440.0, 659.25], 0.32, 0.12)
	_snd_ring_boost = _synth_wav([659.25, 880.0, 1174.66], 0.34, 0.05)
	_snd_water_jet = _synth_wav([329.63, 493.88, 783.99], 0.58, 0.18)

func _play_travel_sfx(which: Variant, db: float) -> void:
	_ensure_travel_wavs()
	var stream: AudioStreamWAV = which as AudioStreamWAV
	if which is String:
		match which:
			"sword_go": stream = _snd_sword_go
			"ring_boost": stream = _snd_ring_boost
			"water_jet": stream = _snd_water_jet
	if is_instance_valid(_sfx_player) and stream != null:
		_sfx_player.stream = stream
		_sfx_player.volume_db = db
		_sfx_player.play()

func _synth_wav(freqs: Array, dur: float, noise_mix: float) -> AudioStreamWAV:
	var rate := 22050
	var count := maxi(1, int(dur * float(rate)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freqs[0] * 31.0)
	for i in range(count):
		var t := float(i) / float(rate)
		var env := sin(PI * minf(1.0, t / 0.035)) * exp(-t * 3.5)
		var sig := 0.0
		for f in freqs:
			sig += sin(TAU * float(f) * t) / float(freqs.size())
		sig = sig * (1.0 - noise_mix) + rng.randf_range(-1.0, 1.0) * noise_mix
		pcm.encode_s16(i * 2, clampi(int(sig * env * 18000.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = rate
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = pcm
	return wav
