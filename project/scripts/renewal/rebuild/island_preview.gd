extends Node3D
## Current island incremental implementation; stage names are internal authoring milestones.
const SiteClear = preload("res://scripts/renewal/site_clear.gd")
var stage := "s1"
var layer: Node
var shore := PackedVector2Array()
var stats: Dictionary = {}
var celestial_realm: Node3D
var _coast_route_points := PackedVector3Array()
var _sea_bridge_points := PackedVector3Array()
var _stair_points := PackedVector3Array()
var _clean_cooldown: float = 0.0
const CENTER := Vector3(-770,0,300)
const STAIR_HALF_WIDTH := 4.0

func wp(width: float, depth: float, height: float) -> Vector3:
	return CENTER+Vector3(-depth,height,-width)

var _preview_stage: int = 0
var _asset_node: Node3D = null


func setup(owner_layer: Node) -> void:
	setup_stage(owner_layer, 0)
	setup_stage(owner_layer, 1)
	setup_stage(owner_layer, 2)


func setup_stage(owner_layer: Node, st_idx: int) -> void:
	layer = owner_layer
	if st_idx == 0 and _preview_stage < 1:
		_preview_stage = 1
		for i in range(96):
			var a: float = TAU*i/96.0
			var noise: float = 1.0+0.055*sin(a*5.0+0.7)+0.035*sin(a*9.0)
			shore.append(Vector2(cos(a)*205.0*noise,sin(a)*151.0*noise))
		_build_land()
		_build_route()
		_blockout()
	elif st_idx == 1 and _preview_stage < 2:
		if _preview_stage < 1:
			setup_stage(owner_layer, 0)
		_preview_stage = 2
		if stage == "s2":
			var asset: Node3D = null
			const BAKED_PALACE_SCN := "res://data/renewal/palace_traversal_s2.scn"
			if ResourceLoader.exists(BAKED_PALACE_SCN):
				var packed: PackedScene = null
				if ResourceLoader.load_threaded_get_status(BAKED_PALACE_SCN) == ResourceLoader.THREAD_LOAD_LOADED:
					packed = ResourceLoader.load_threaded_get(BAKED_PALACE_SCN) as PackedScene
				else:
					packed = ResourceLoader.load(BAKED_PALACE_SCN) as PackedScene
				if packed != null:
					asset = packed.instantiate() as Node3D
			if asset == null:
				var doc := GLTFDocument.new()
				var state := GLTFState.new()
				var error := doc.append_from_file("res://scripts/renewal/rebuild/assets/palace_traversal_20261107.glb",state)
				if error != OK:
					push_error("S2 asset cannot load: "+str(error))
					return
				asset = doc.generate_scene(state)
			_asset_node = asset
			asset.name="AuthoredGateSlice"
			add_child(asset)
			asset.position=CENTER
			asset.rotation.y=PI/2
			# Shadow/material checks are in the game renderer, no unshaded presentation pass.
			for mi in asset.find_children("*","MeshInstance3D",true,false):
				var mname := String(mi.name)
				if mname in ["S2_rock","S2_rock_light"]:
					var cliff:=ShaderMaterial.new()
					cliff.shader=load("res://scripts/renewal/rebuild/cliff_surface.gdshader")
					mi.material_override=cliff
				if "cascade" in mname:
					var cascade:=ShaderMaterial.new()
					cascade.shader=load("res://scripts/renewal/rebuild/cascade.gdshader")
					mi.material_override=cascade
				if "water" in mname:
					var water := ShaderMaterial.new()
					water.shader=load("res://scripts/renewal/rebuild/slice_water.gdshader")
					mi.material_override=water
				# Decision #2: 分级 visibility_range_end — 保持云岫仙山主体剪影 2000m 可见，高密细瓦/木构件/植被在 640m 外剔除
				var low := mname.to_lower()
				if mname in ["S2_tile_light", "S2_wood", "S2_tile", "S2_moss"] or low.contains("foliage") or low.contains("leaves") or low.contains("spruce") or low.contains("grass") or low.contains("bush") or low.contains("flower"):
					mi.visibility_range_end = 640.0
					mi.visibility_range_end_margin = 55.0
					if low.contains("leaves") or low.contains("moss") or low.contains("foliage") or low.contains("grass") or mname == "S2_tile_light":
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				else:
					mi.visibility_range_end = 2050.0
					mi.visibility_range_end_margin = 100.0
			_add_figure_details()
			_gate_collisions()
			_palace_collisions()
	elif st_idx == 2 and _preview_stage < 3:
		if _preview_stage < 2:
			setup_stage(owner_layer, 1)
		_preview_stage = 3
		if stage == "s2" and _asset_node != null:
			celestial_realm = load("res://scripts/renewal/rebuild/celestial_realm.gd").new()
			celestial_realm.name = "CelestialRealm"
			add_child(celestial_realm)
			celestial_realm.setup(self,layer,_asset_node)
			var structure: Node3D = load("res://scripts/renewal/rebuild/island_collisions.gd").new()
			structure.name = "IslandStructureCollision"
			add_child(structure)
			structure.setup(self,_asset_node,celestial_realm.court.get_node("CourtyardMasonry"))
			var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
			if disp != null and disp.has_method("apply_tiered_culling_to_subtree"):
				disp.call("apply_tiered_culling_to_subtree", self, 220.0, 480.0, 2000.0)
			_asset_node = null
		print("REBUILD_PREVIEW ",stage," ",JSON.stringify(stats))

static func static_wp(w: float, d: float, h: float) -> Vector3:
	return CENTER + Vector3(-d, h, -w)


static func static_contains_land(p: Vector3) -> bool:
	return p.x >= -940.0 and p.x <= -608.0 and p.z >= 152.0 and p.z <= 448.0


func contains_land(p: Vector3) -> bool:
	return Geometry2D.is_point_in_polygon(Vector2(300-p.z,-770-p.x),shore)

func _surface_height(x: float,d: float,r: float) -> float:
	if stage == "s2":
		return maxf(-2.4,(1.0-pow(r,3))*5.0+sin(x*.08)*cos(d*.06)*1.4)
	var main_peak: float=78.0*exp(-pow(x/72.0,2)-pow((d-82.0)/57.0,2))
	var west_peak: float=43.0*exp(-pow((x+78.0)/40.0,2)-pow((d-32.0)/58.0,2))
	var east_peak: float=55.0*exp(-pow((x-76.0)/45.0,2)-pow((d-53.0)/42.0,2))
	var height: float=maxf(main_peak,maxf(west_peak,east_peak))*(1-pow(r,8))
	height+=maxf(0,1-r)*3.0
	if absf(x)<40 and d>-124 and d<25:
		height=minf(height,maxf(1.0,route_height(d)-14.0))
	if absf(x)<35 and d>20 and d<76:height=minf(height,47.4)
	if absf(x)<25 and d>=76 and d<110:height=minf(height,63.4)
	return maxf(-2.4,height)

func route_height(d: float) -> float:
	if d< -123: return lerpf(2.44,4.0,clampf((d+218)/95.0,0,1))
	if d< -115: return 4
	if d< -85: return lerpf(4,18,(d+115)/30)
	if d< -81: return 18
	if d< -51: return lerpf(18,33,(d+81)/30)
	if d< -47: return 33
	if d< -15: return lerpf(33,48,(d+47)/32)
	return 48

func _mat(c: Color) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=.9
	return m

func _build_land() -> void:
	const LANDFORM_CACHE := "res://data/renewal/island_landform_s2.res"
	var mesh: Mesh = null
	var ground_shape: ConcavePolygonShape3D = null
	if stage == "s2" and not OS.get_cmdline_user_args().has("--bake-spatial-art") and ResourceLoader.exists(LANDFORM_CACHE):
		var cres := ResourceLoader.load(LANDFORM_CACHE)
		if cres != null and cres.has_meta("landform_mesh") and cres.has_meta("landform_shape"):
			mesh = cres.get_meta("landform_mesh") as Mesh
			ground_shape = cres.get_meta("landform_shape") as ConcavePolygonShape3D
	if mesh == null or ground_shape == null:
		var verts:=PackedVector3Array()
		var colors:=PackedColorArray()
		var indices:=PackedInt32Array()
		var rings:=28
		for j in range(rings+1):
			var r: float = maxf(.001,float(j)/rings)
			for p in shore:
				var x: float=p.x*r
				var d: float=p.y*r
				var h: float = _surface_height(x,d,r)
				# Actual shoreline at sea level; outer cliff skirt below water.
				if j==rings: h=-2.4
				verts.append(wp(x,d,h))
				colors.append(Color(.20,.28,.14).lerp(Color(.36,.39,.25),clampf(h/90,0,1)))
		var center_index := verts.size()
		verts.append(wp(0.0, 0.0, _surface_height(0.0, 0.0, 0.0)))
		colors.append(colors[0])
		for i in range(shore.size()):
			indices.append_array(PackedInt32Array([i, (i + 1) % shore.size(), center_index]))
		for j in range(rings):
			for i in range(96):
				var a:=j*96+i
				var b:=j*96+(i+1)%96
				for tri in [[a,b,a+96],[b,b+96,a+96]]:
					indices.append_array(PackedInt32Array(tri))
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in indices:
			st.set_color(colors[k]);st.add_vertex(verts[k])
		st.generate_normals()
		mesh = st.commit()
		ground_shape = mesh.create_trimesh_shape()
		ground_shape.backface_collision = true
		if stage == "s2" and OS.get_cmdline_user_args().has("--bake-spatial-art"):
			var sres := Resource.new()
			sres.set_meta("landform_mesh", mesh)
			sres.set_meta("landform_shape", ground_shape)
			ResourceSaver.save(sres, LANDFORM_CACHE, ResourceSaver.FLAG_COMPRESS)
	var node:=MeshInstance3D.new()
	node.name="S1_FullIslandLandform"
	node.mesh=mesh
	var m:=_mat(Color.WHITE)
	m.vertex_color_use_as_albedo=true
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	node.material_override=m
	add_child(node)
	var ground := StaticBody3D.new()
	ground.name = "IslandLandformSupport"
	node.add_child(ground)
	ground_shape.backface_collision = true
	var ground_collider := CollisionShape3D.new()
	ground_collider.shape = ground_shape
	ground.add_child(ground_collider)
	var area:=0.0
	var min_x:=9999.0
	var max_x:=-9999.0
	for i in range(shore.size()):
		var a:=shore[i];var b:=shore[(i+1)%shore.size()]
		area+=a.cross(b)
		min_x=minf(min_x,-770-a.y);max_x=maxf(max_x,-770-a.y)
	stats={"stage":stage,"land_projection_m2":absf(area)*.5,"world_x_min":min_x,"world_x_max":max_x,"shore_vertices":shore.size(),"west_boundary_ok":min_x>=-960,"remaining_land_art":"S1 blockout, not final environment"}

func _box(label: String, center: Vector3,size: Vector3,color: Color,collision: bool=false) -> MeshInstance3D:
	var n:=MeshInstance3D.new();n.name=label
	var b:=BoxMesh.new();b.size=size;n.mesh=b;n.material_override=_mat(color)
	if label in ["PalaceFloor", "GateApron"]:
		n.set_meta("paving_collision", true)
	add_child(n);n.position=center
	if collision:
		var body := StaticBody3D.new()
		var shape_node := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		shape_node.shape = box_shape
		body.add_child(shape_node)
		n.add_child(body)
	return n

func _build_route() -> void:
	var bridge_h:float=float(layer.world.call("height_at",-552.0,300.0))+.06
	var points:Array = [[-218,bridge_h],[-123,4],[-115,4],[-85,18],[-81,18],[-51,33],[-47,33],[-15,48],[48,48],[76,64],[100,64]]
	var route_faces := PackedVector3Array()
	_sea_bridge_points = PackedVector3Array()
	_stair_points = PackedVector3Array()
	for i in range(points.size()-1):
		var a:Vector3=wp(0,points[i][0],points[i][1])
		var b:Vector3=wp(0,points[i+1][0],points[i+1][1])
		var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var side:=Vector3(0,0,STAIR_HALF_WIDTH)
		for v in [a-side,b-side,a+side,a+side,b-side,b+side]:st.add_vertex(v)
		st.generate_normals()
		var n:=MeshInstance3D.new();n.name="WalkSurface_%d"%i;n.mesh=st.commit();add_child(n)
		n.material_override=_mat(Color(.66,.64,.57))
		# S2 authored steps cover this collision surface; keep exact incline.
		if stage=="s2" and i>0:n.visible=false
		if i==0:
			n.visible=false
			_sea_bridge_points = PackedVector3Array([a, b])
			_bridge_span(a,b,"SeaBridge",true)
		else:
			if _stair_points.is_empty():
				_stair_points.append(a)
			_stair_points.append(b)
			route_faces.append_array(PackedVector3Array([a-side,b-side,a+side,a+side,b-side,b+side]))
	var route := StaticBody3D.new()
	route.name = "ContinuousStairSupport"
	add_child(route)
	var support := ConcavePolygonShape3D.new()
	support.set_faces(route_faces)
	support.backface_collision = true
	var collider := CollisionShape3D.new()
	collider.shape = support
	route.add_child(collider)
	# Extend the shore approach to the visible coast path south of the wheel.
	# Sampling avoids burying the approach into the ridge at x=-530.
	var last:=Vector3(-445,float(layer.world.call("height_at",-445,300))+.08,300)
	_coast_route_points = PackedVector3Array([last])
	for x in range(-447,-553,-2):
		var ground:=float(layer.world.call("height_at",x,300))
		var design_y:float=lerpf(2.15,4.15,clampf(float(-x-445)/20.0,0,1))
		if x < -501:design_y=lerpf(4.15,bridge_h,clampf(float(-x-501)/51.0,0,1))
		var y:=maxf(ground+.06,design_y)
		var next:=Vector3(x,y,300)
		_bridge_span(last,next,"CoastApproach",false)
		_coast_route_points.append(next)
		last=next
	var join_end := Vector3(-552,bridge_h,300)
	_bridge_span(last,join_end,"CoastJoin",false)
	_coast_route_points.append(join_end)
	clean_coast_approach()
	var sign:=Label3D.new();sign.name="IslandBridgeSign"
	sign.text="云岫仙山  ←\n沿桥直行登山";sign.font_size=64;sign.pixel_size=.015
	sign.outline_size=8;sign.position=Vector3(-445,5.8,295)
	add_child(sign)
	# Open apron behind gate, walkable and matched to authored mesh top.
	_box("GateApron",wp(0,5,47.8),Vector3(31,.4,34),Color(.62,.61,.56),true).visible=stage=="s1"

func uses_stair_ramp(point: Vector3) -> bool:
	var width := CENTER.z - point.z
	var depth := CENTER.x - point.x
	# The covered opening connects the gate apron to the east courtyard.
	if width >= 11.0 and width <= 24.0 and depth >= 12.65 and depth <= 16.35 and absf(point.y - 48.0) <= 0.75:
		return true
	if absf(width) > STAIR_HALF_WIDTH + 0.15:
		return false
	for i in range(_stair_points.size() - 1):
		var start := _stair_points[i]
		var finish := _stair_points[i + 1]
		if finish.y <= start.y or point.x < finish.x - 0.75 or point.x > start.x + 0.75:
			continue
		var fraction := clampf(inverse_lerp(start.x, finish.x, point.x), 0.0, 1.0)
		return absf(point.y - lerpf(start.y, finish.y, fraction)) <= 0.85
	return false

func _bridge_span(a:Vector3,b:Vector3,label:String,piers:bool) -> void:
	var dir:Vector3=(b-a).normalized()
	var right:=Vector3.UP.cross(dir).normalized()
	var up:=dir.cross(right).normalized()
	var frame:=Basis(right,up,dir)
	var deck:=_box(label+"Deck",(a+b)*.5-up*.25,Vector3(8,.5,a.distance_to(b)+.04),Color(.59,.57,.50),false)
	deck.basis=frame
	var body:=StaticBody3D.new();deck.add_child(body)
	var cs:=CollisionShape3D.new();var shape:=BoxShape3D.new()
	shape.size=Vector3(8,.5,a.distance_to(b)+.04);cs.shape=shape;body.add_child(cs)
	for side in [-1,1]:
		var rail:=_box(label+"Rail",(a+b)*.5+right*side*3.85+up*.85,Vector3(.18,.24,a.distance_to(b)+.04),Color(.43,.42,.36),true)
		rail.basis=frame
		var count:=maxi(1,ceili(a.distance_to(b)/4))
		for i in range(count):
			var p:Vector3=a.lerp(b,float(i)/count)+right*side*3.85
			_box(label+"Post",p+Vector3(0,.55,0),Vector3(.26,1.1,.26),Color(.55,.53,.46))
	if piers:
		for i in range(1,8):
			var p:=a.lerp(b,float(i)/8)
			var bottom:=float(layer.world.call("height_at",p.x,p.z))-1.0
			_box("SeaBridgePier",Vector3(p.x,(p.y+bottom)*.5,p.z),Vector3(1.6,p.y-bottom,5.5),Color(.43,.45,.41))

func on_connection(p:Vector3) -> bool:
	return p.x < -443 and p.x > -650 and absf(p.z-300)<4.4 and p.y > 1.0

func _blockout() -> void:
	if stage == "s2":
		return
	# Remaining buildings explicitly grey. Main axis remains unobstructed.
	_box("S1_MainPlatform",wp(0,92,61),Vector3(38,6,48),Color(.52,.54,.5),true)
	_box("S1_MainHallMass",wp(0,94,73),Vector3(22,18,37),Color(.59,.60,.56))
	for x in [-60,60]:
		_box("S1_CourtFoundation",wp(x,38,38),Vector3(32,20,28),Color(.48,.5,.46))
		_box("S1_CourtMass",wp(x,38,54),Vector3(26,12,18),Color(.52,.55,.52))
	if stage=="s1":
		for x in [-7,-2.5,2.5,7]:_box("S1_GateColumn",wp(x,0,51),Vector3(.5,6,.5),Color(.4,.42,.39))
		_box("S1_GateRoofMass",wp(0,0,55),Vector3(10,1.3,19),Color(.37,.4,.38))

func _add_figure_details() -> void:
	var fig: Node3D = layer.player.get("figure")
	if fig==null:return
	var parts:Array=[]
	for c in fig.get_children():
		if c is MeshInstance3D:parts.append(c)
	if parts.size()<12:return
	# Retain native meshes, original colours and native joint/animation ownership.
	for pair in [[0,Vector3(0,.19,-.146),Vector3(.12,.16,.016),Color(.92,.88,.81)], [0,Vector3(0,-.22,-.147),Vector3(.56,.045,.018),Color(.52,.43,.57)], [0,Vector3(0,.05,-.15),Vector3(.018,.18,.02),Color(.67,.57,.67)], [2,Vector3(-.13,-.07,-.252),Vector3(.12,.15,.06),Color(.286,.274,.259)], [2,Vector3(.15,-.045,-.252),Vector3(.09,.10,.06),Color(.286,.274,.259)], [11,Vector3(0,0,.105),Vector3(.3,.045,.022),Color(.69,.65,.5)]]:
		var mi:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=pair[2];mi.mesh=box
		mi.material_override=_mat(pair[3]);parts[pair[0]].add_child(mi);mi.position=pair[1]
	stats["figure_style"]="native_box_meshes_original_palette_plus_clothing_details"

func _gate_collisions() -> void:
	for d in [-3.0,3.0]:
		for x in [-7.0,-2.5,2.5,7.0]:
			var n:=_box("GateColumnProxy",wp(x,d,51),Vector3(.5,6,.5),Color.WHITE,true)
			n.visible=false

func _palace_collisions() -> void:
	# Width/depth are swapped by wp; hidden proxies match authored paving surfaces.
	# The axial stair support reaches full height at depth 76. Start the
	# terrace's centre proxy on its flat section so its front lip cannot block it.
	for p in [[0,36,48,42,32],[0,94,64,51,27],[-44,35,48,48,46],[47,32,48,42,40],[-46,66,48,30,21],[61,17,48,23,20],[64,54,48,26,20],[35,80,48,12,9]]:
		# Paving tiles are snapped outward to a 2 m grid in the authored model.
		var lo_x:float=floor((p[0]-p[3]*.5)/2.0)*2.0+.0075
		var hi_x:float=ceil((p[0]+p[3]*.5)/2.0)*2.0-.0075
		var lo_d:float=floor((p[1]-p[4]*.5)/2.0)*2.0+.0075
		var hi_d:float=ceil((p[1]+p[4]*.5)/2.0)*2.0-.0075
		_box("PalaceFloor",wp((lo_x+hi_x)*.5,(lo_d+hi_d)*.5,p[2]-.25),Vector3(hi_d-lo_d,.5,hi_x-lo_x),Color.WHITE,true).hide()
	for p in [[0,79,64,51.985,6],[-15,75,64,21.985,1.985],[15,75,64,21.985,1.985],[34,57,48.68,3,31]]:
		_box("PalaceFloor",wp(p[0],p[1],p[2]-.25),Vector3(p[4],.5,p[3]),Color.WHITE,true).hide()
	for h in [[0,94,64,46,22],[-46,66,48,25,16],[61,17,48,18,15],[64,54,48,21,15]]:
		var x:float=h[0];var d:float=h[1];var z:float=h[2];var w:float=h[3];var depth:float=h[4]
		_box("HallRear",wp(x,d+depth/2,z+3.1),Vector3(.55,6.2,w),Color.WHITE,true).hide()
		for side in [-1,1]:
			_box("HallSide",wp(x+side*w/2,d,z+3.1),Vector3(depth,6.2,.52),Color.WHITE,true).hide()
			_box("HallFront",wp(x+side*(w/4+1.5),d-depth/2,z+2.9),Vector3(.52,5.8,w/2-3),Color.WHITE,true).hide()
	stats["composition"]="main hall, left practice court, right water garden, side halls, cliff shoulders and cloud sea"

func _process(delta: float) -> void:
	_clean_cooldown -= delta
	if _clean_cooldown <= 0.0:
		_clean_cooldown = 0.75
		clean_coast_approach()

## 返回云岫仙山 CoastApproach / SeaBridge / 登山梯通道段，供全局清障与门禁复用。
func get_corridor_segments() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _coast_route_points.size() >= 2:
		out.append({
			"points": _coast_route_points,
			"width": 8.0,
			"kind": "coast_approach",
			"label": "CloudCoastApproach",
			"elevated": true,
		})
	if _sea_bridge_points.size() >= 2:
		out.append({
			"points": _sea_bridge_points,
			"width": 8.0,
			"kind": "bridge",
			"label": "CloudSeaBridge",
			"elevated": true,
		})
	if _stair_points.size() >= 2:
		out.append({
			"points": _stair_points,
			"width": 8.0,
			"kind": "bridge",
			"label": "CloudStairRoute",
			"elevated": true,
		})
	return out

func _sample_approach_y(x: float) -> float:
	if _coast_route_points.size() >= 2:
		for i in range(_coast_route_points.size() - 1):
			var a: Vector3 = _coast_route_points[i]
			var b: Vector3 = _coast_route_points[i + 1]
			var lo: float = minf(a.x, b.x) - 0.1
			var hi: float = maxf(a.x, b.x) + 0.1
			if x >= lo and x <= hi:
				var span: float = b.x - a.x
				var t: float = clampf((x - a.x) / span, 0.0, 1.0) if absf(span) > 0.001 else 0.0
				return lerpf(a.y, b.y, t)
	if layer != null and layer.world != null:
		return maxf(float(layer.world.call("height_at", x, 300.0)) + 0.06, 2.15)
	return 2.15

## 清理云岫仙山海岸引桥 CoastApproach / CoastJoin 通道内及上方悬垂的植被、树干与杂岩。
func clean_coast_approach() -> int:
	if layer == null or layer.stream == null:
		return 0
	var stream: Node = layer.stream
	var cell_paths: Array[String] = [
		"Cell_-4_2", "Cell_-5_2", "Cell_-4_3", "Cell_-5_3", "Cell_-4_1", "Cell_-5_1",
		"DistantWorld/Far_-4_2", "DistantWorld/Far_-5_2", "DistantWorld/Far_-4_3", "DistantWorld/Far_-5_3",
	]
	var removed: int = 0
	for cpath in cell_paths:
		var cell: Node = stream.get_node_or_null(cpath)
		if cell == null:
			continue
		var pass_tag: String = "b4" if cell.has_meta("b4_cell_done") else ("b3" if cell.has_meta("b3_cell_done") else "raw")
		if str(cell.get_meta("island_preview_clean_tag", "")) == pass_tag:
			continue
		cell.set_meta("island_preview_clean_tag", pass_tag)
		var stripped_crowns: Array[Vector2] = []
		var mmis: Array = cell.find_children("*", "MultiMeshInstance3D", true, false)
		for n in mmis:
			var mmi: MultiMeshInstance3D = n as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null or mmi.multimesh.instance_count == 0:
				continue
			var node_name: String = str(mmi.name)
			if SiteClear.is_b3_non_foliage_name(node_name):
				continue
			var mm: MultiMesh = mmi.multimesh
			var buf: PackedFloat32Array = SiteClear.get_valid_buffer(mm)
			var gxf: Transform3D = mmi.global_transform
			var msz: Vector3 = mm.mesh.get_aabb().size
			var keep := PackedInt32Array()
			var changed: bool = false
			for i in range(mm.instance_count):
				var lxf: Transform3D = SiteClear.get_instance_xf(mm, buf, i)
				var wxf: Transform3D = gxf * lxf
				var wp: Vector3 = wxf.origin
				var in_zone: bool = wp.x >= -560.0 and wp.x <= -441.0 and absf(wp.z - 300.0) <= 5.2
				if not in_zone:
					keep.append(i)
					continue
				var sc := Vector3(wxf.basis.x.length(), wxf.basis.y.length(), wxf.basis.z.length())
				var sz := Vector3(msz.x * sc.x, msz.y * sc.y, msz.z * sc.z)
				var col: Color = SiteClear.get_instance_col(mm, buf, i)
				var is_veg: bool = SiteClear.is_vegetation_instance(node_name, col, sz)
				var near_approach: bool = wp.x >= -554.0 and wp.x <= -443.0 and absf(wp.z - 300.0) <= 4.65
				if not near_approach or (not is_veg and not SiteClear.is_bark_color(col)):
					keep.append(i)
					continue
				var ry: float = _sample_approach_y(clampf(wp.x, -552.0, -445.0))
				var bot: float = wp.y - sz.y * 0.5
				var top: float = wp.y + sz.y * 0.5
				if top >= ry - 0.15 and bot <= ry + 3.2:
					if is_veg:
						stripped_crowns.append(Vector2(wp.x, wp.z))
						changed = true
						continue
					# 仅清明确坐在地面植被树冠位置或直接卡上桥面的树干，不误伤远处/建筑结构
					if SiteClear.is_bark_color(col) and not SiteClear.is_balustrade_or_sign_piece(col, sz):
						changed = true
						continue
				keep.append(i)
			if changed:
				removed += SiteClear.rebuild_multimesh_filtered(mmi, keep)
		# 二遍清除已删除树冠下方遗留树干（如树冠在 road_y + 2.8m 而树干高度超出或偏边）
		removed += SiteClear.strip_trunks_near_points(cell, stripped_crowns, 1.25)
	return removed

