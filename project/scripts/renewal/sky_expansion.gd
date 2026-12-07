extends Node3D
const MeshLib=preload("res://scripts/renewal/mesh_lib.gd")
const SAVE="user://sky_journal.json"
const BRIDGE_SAVE="user://sky_star_bridges.json"
const SEA_TORII_POS:=Vector3(616.0,-2.4,-345.0)
const SEA_TORII_PIER_START:=Vector3(610.0,-0.35,-345.0)
const SEA_TORII_PIER_END:=Vector3(615.0,-1.8,-345.0)
const MOON_SOUTH_COURT:=Vector3(490.0,146.15,-603.0)
const STAR_DAIS_POS:=Vector3(456.0,154.0,-666.0)
const ISLANDS=[
	{"id":"flowers","name":"流霞花屿","p":Vector3(-670,90,70),"r":Vector2(35,27.5)},
	{"id":"spring","name":"听泉水屿","p":Vector3(-870,106,535),"r":Vector2(32.5,25)},
	{"id":"moon","name":"星河望月屿","p":Vector3(490,146,-620),"r":Vector2(37.5,30)}
]
var layer:Node
var islands:Array[Dictionary]=[]
var sites:Array[Dictionary]=[]
var recorded:Dictionary={}
var climb_stations:PackedVector3Array
var cloud_stations:PackedVector3Array
var glider:Node
var ferry:Node
var whale:Node
var sky_entries:Array[Dictionary]=[]
var star_bridges:Array[Dictionary]=[]
var map_landmarks:Array[Dictionary]=[]
var night_stones:Array[Dictionary]=[]
var _builder:RefCounted
var _mats:Dictionary={}
var _body:StaticBody3D
var _kit_meshes:Dictionary={}
var _extra_anchors:Array[Vector3]=[]
var garden_art:Dictionary={}
var _bridge_awakened:Dictionary={}
var _bridge_visuals:Array[Dictionary]=[]
var _night_stone_nodes:Array[Dictionary]=[]
var _night_stone_mat:ShaderMaterial
var _fireflies:MultiMeshInstance3D
var _firefly_mat:ShaderMaterial
var _torii_ring:MeshInstance3D
var _torii_disc:MeshInstance3D
var _portal_cooldown:float=0.0
var _night_factor:float=-1.0
var _atmo_override:float=-1.0
var _atmo_timer:float=0.0
var _audio_sfx:AudioStreamPlayer
var _snd_awaken:AudioStreamWAV

const SKY_ART_CACHE := "res://data/renewal/sky_island_art_v10.res"
const SKY_ART_VER := 1

var _meta_ready: bool = false
var _world_stage: int = 0
var _satellites_cache: Array = []

static func static_landing(xz: Vector2) -> Vector3:
	for row in ISLANDS:
		var p: Vector3 = row["p"] as Vector3
		var r: Vector2 = row["r"] as Vector2
		var d := xz - Vector2(p.x, p.z)
		if Vector2(d.x / r.x, d.y / r.y).length() < 1.0:
			return p + Vector3.UP * 0.12
	return Vector3.INF


func is_fully_ready() -> bool:
	return _world_stage >= 4


func setup_metadata_only(owner_layer: Node) -> void:
	if _meta_ready:
		return
	_meta_ready = true
	layer = owner_layer
	_load()
	islands.clear()
	sites.clear()
	_satellites_cache = [
		[Vector3(395,145,-665),Vector2(9,7)],[Vector3(435,149,-700),Vector2(10,8)],
		[Vector3(505,151,-705),Vector2(11,8)],[Vector3(580,148,-690),Vector2(9,7)],
		[Vector3(610,143,-620),Vector2(8,6)],[Vector3(585,150,-565),Vector2(10,7)],
		[Vector3(380,140,-550),Vector2(9,7)],[Vector3(395,142,-480),Vector2(8,6)],
		[Vector3(-605,79,125),Vector2(11,8)],[Vector3(-740,87,100),Vector2(10,7)],
		[Vector3(-800,96,485),Vector2(11,8)],[Vector3(-925,112,490),Vector2(10,7)]
	]
	for row in ISLANDS:
		islands.append(row.duplicate())
		for i in range(3):
			var angle:float=i*TAU/3.0+.4
			if row.id=="moon" and i==1:angle+=.32
			var point:Vector3=row.p+Vector3(cos(angle)*row.r.x*.52,0,sin(angle)*row.r.y*.52)
			var title:String=["花径听风","云亭望山","落霞留影"][i] if row.id=="flowers" else ["临泉听水","石桥观瀑","水庭留影"][i] if row.id=="spring" else ["月门远望","星盘留影","长廊听风"][i]
			sites.append({"id":str(row.id)+str(i),"title":title,"p":point})
	for i in range(_satellites_cache.size()):
		var srow:Dictionary={"id":"cloud_"+str(i),"name":"云礁","p":_satellites_cache[i][0],"r":_satellites_cache[i][1]}
		islands.append(srow)
	_register_map_metadata()


var _st_art: Node3D = null
var _st_sky_art_cached: bool = false
var _st_sky_art_key: String = ""
var _st_bake_art: bool = false


func setup_stage(owner_layer: Node, st_idx: int) -> void:
	setup_metadata_only(owner_layer)
	if st_idx == 0 and _world_stage < 1:
		_world_stage = 1
		_build_stage_islands_art()
	elif st_idx == 1 and _world_stage < 2:
		if _world_stage < 1:
			setup_stage(owner_layer, 0)
		_world_stage = 2
		_build_stage_routes_and_landscapes()
	elif st_idx == 2 and _world_stage < 3:
		if _world_stage < 2:
			setup_stage(owner_layer, 1)
		_world_stage = 3
		_build_sky_audio()
		_load_bridges()
		_mount_sky_transports()
	elif st_idx == 3 and _world_stage < 4:
		if _world_stage < 3:
			setup_stage(owner_layer, 2)
		_world_stage = 4
		_build_sea_torii_portal()
		_build_star_bridges()
		_build_night_synergy()
		_register_map_metadata()
		_apply_atmosphere_synergy(true)
		var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
		if disp != null and disp.has_method("apply_tiered_culling_to_subtree"):
			disp.call("apply_tiered_culling_to_subtree", self, 220.0, 520.0, 2100.0)
		print("SKY_EXPANSION major=3 satellites=12 journal_sites=",sites.size())
		print("SKY_ISLAND_NETWORK entries=%d bridges=%d night_stones=%d" % [sky_entries.size(), star_bridges.size(), night_stones.size()])


func setup(owner_layer:Node)->void:
	setup_stage(owner_layer, 0)
	setup_stage(owner_layer, 1)
	setup_stage(owner_layer, 2)
	setup_stage(owner_layer, 3)


func _build_stage_islands_art()->void:
	_builder=MeshLib.new()
	_body=StaticBody3D.new();_body.name="FloatingIslandSolids";add_child(_body)
	for pair in [["rock",Color("#626e6a")],["rock_light",Color("#89968b")],["grass",Color("#6f9472")],["sand",Color("#c7c4a6")],["wood",Color("#68564a")],["jade",Color("#497970")],["pink",Color("#d59fab")],["leaf",Color("#3f6e56")],["gold",Color("#d8c490")],["water",Color("#69b5af")]]:
		var mat:=StandardMaterial3D.new();mat.albedo_color=pair[1];mat.roughness=.82
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		_mats[pair[0]]=mat
	var spring_water:=ShaderMaterial.new();spring_water.shader=load("res://scripts/renewal/sky_spring_water.gdshader");_mats["water"]=spring_water
	_load_kit()
	var satellites:Array=_satellites_cache
	_st_sky_art_key = var_to_bytes([SKY_ART_VER, ISLANDS, satellites, layer.get("sky_island") != null and layer.sky_island.has_method("wp")]).hex_encode().sha256_text().substr(0, 24)
	_st_bake_art = OS.get_cmdline_user_args().has("--bake-spatial-art") or OS.get_cmdline_user_args().has("--rectify-bake")
	_st_art = Node3D.new(); _st_art.name = "SkyIslandArt"
	_st_sky_art_cached = false
	if not _st_bake_art:
		_st_sky_art_cached = preload("res://scripts/renewal/spatial_mesh.gd").try_install_packed_cache(_st_art, "IslandArt", SKY_ART_CACHE, _st_sky_art_key, _mats, null, 1850.0, true)
	_builder.dry_run = _st_sky_art_cached
	for row in ISLANDS:
		_island(row.p,row.r,row.id)
	for i in range(satellites.size()):
		var srow:Dictionary={"id":"cloud_"+str(i),"name":"云礁","p":satellites[i][0],"r":satellites[i][1]}
		_island(srow.p,srow.r,"cloud")


func _build_stage_routes_and_landscapes()->void:
	var satellites:Array=_satellites_cache
	_build_routes(satellites)
	if layer.get("sky_island")!=null and layer.sky_island.has_method("wp"):
		layer.surfaces.box("stone",layer.sky_island.wp(64,70,47.75),Vector3(12,.5,27.985),true)
		_route(PackedVector3Array([layer.sky_island.wp(64,64.6,48),layer.sky_island.wp(64,75.4,48)]),"东殿后庭","stone",27.985)
		_build_climb()
	for row in ISLANDS:_landscape(row)
	for site in sites:
		_box("gold",site.p+Vector3.UP*.55,Vector3(.28,1.1,.28))
		_label(site.p+Vector3.UP*1.8,site.title+"  [Y]",.009)
	layer.surfaces.open_areas=islands
	layer.surfaces.finalize()
	_add_rock_instances()
	add_child(_st_art)
	if not _st_sky_art_cached:
		var built_mesh: Mesh = _builder.build(_mats)
		var SpatialMesh = preload("res://scripts/renewal/spatial_mesh.gd")
		var pieces: Array = SpatialMesh.partition(built_mesh)
		if _st_bake_art:
			SpatialMesh.save_packed_cache(built_mesh, pieces, SKY_ART_CACHE, _st_sky_art_key)
		for i in range(pieces.size()):
			var m := pieces[i] as ArrayMesh
			var source_surfaces: PackedInt32Array = m.get_meta("source_surfaces_v3", PackedInt32Array())
			for surface in range(source_surfaces.size()):
				m.surface_set_material(surface, built_mesh.surface_get_material(source_surfaces[surface]))
			var node := MeshInstance3D.new(); node.name = "IslandArt" + str(i); node.mesh = m
			_st_art.add_child(node)
	_st_art = null
	_builder=null

func _box(key:String,p:Vector3,size:Vector3)->void:
	_builder.begin(key);_builder.box(Transform3D(Basis.IDENTITY,p),size)
	if key in ["wood","gold","rock_light"]:
		var shape:=BoxShape3D.new();shape.size=size
		var cs:=CollisionShape3D.new();cs.shape=shape;_body.add_child(cs);cs.position=p

func _island(p:Vector3,r:Vector2,kind:String)->void:
	var top:=PackedVector3Array()
	var faces:=PackedVector3Array()
	for i in range(48):
		var angle:=TAU*i/48.0
		var wobble:=1.0+.035*sin(angle*5+.7)
		var edge:=p+Vector3(cos(angle)*r.x*wobble,0,sin(angle)*r.y*wobble)
		top.append(edge)
	var tip:=p+Vector3.DOWN*minf(33,r.x)
	for i in range(48):
		var a:=top[i];var b:=top[(i+1)%48]
		_builder.begin("sand" if kind in ["spring","moon"] else "grass")
		_builder.add_tri(p,a,b)
		_builder.begin("rock_light" if sin(i*.31)>.65 else "rock")
		var low_a:=p+(a-p)*.45+Vector3.DOWN*minf(24,r.x*.7)
		var low_b:=p+(b-p)*.45+Vector3.DOWN*minf(24,r.x*.7)
		_builder.add_quad(a,low_a,low_b,b)
		_builder.add_tri(low_a,tip,low_b)
		faces.append_array(PackedVector3Array([p,a,b,a,low_a,low_b,a,low_b,b,low_a,tip,low_b]))
	_add_terrain_collision(faces)

func _add_terrain_collision(faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision=true
	var cs:=CollisionShape3D.new();cs.shape=shape;_body.add_child(cs)

func _landscape(row:Dictionary)->void:
	var p:Vector3=row.p
	# Instanced crowns keep repeated vegetation out of the large static mesh.
	var crown:=SphereMesh.new();crown.radial_segments=8;crown.rings=4;crown.radius=1;crown.height=1.6
	var instances:=MultiMesh.new();instances.transform_format=MultiMesh.TRANSFORM_3D;instances.mesh=crown
	var crown_name:="BlossomCrown" if row.id=="flowers" else "PineCrown"
	if _kit_meshes.has(crown_name):instances.mesh=_kit_meshes[crown_name]
	var center:=p+Vector3(-14,0,-11)
	for offset in [Vector3(-14,0,-11),Vector3(14,0,-11),Vector3(-14,0,11),Vector3(14,0,11),Vector3(0,0,-18),Vector3(0,0,16)]:
		if layer.surfaces.sample(p+offset,4.5).is_empty():center=p+offset;break
	var feature:=Vector3.INF
	if row.id in ["spring","moon"]:feature=_garden_position(row,center,Vector2(6,8) if row.id=="spring" else Vector2(7.4,2.6))
	var positions:Array[Vector3]=[]
	var wanted:=16 if row.id=="flowers" else 5 if row.id=="moon" else 7
	for i in range(128):
		var angle:=i*2.39996;var radius:=.62+.18*sin(i*1.71)
		var point:=p+Vector3(cos(angle)*row.r.x*radius,0,sin(angle)*row.r.y*radius)
		if not layer.surfaces.sample(point,1.3).is_empty() or point.distance_to(center)<7 or (feature!=Vector3.INF and point.distance_to(feature)<10):continue
		positions.append(point)
		if positions.size()>=wanted:break
	instances.instance_count=positions.size()
	for i in range(positions.size()):
		var point:=positions[i]
		_box("wood",point+Vector3.UP*1.8,Vector3(.36,3.6,.36))
		instances.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3(2.4,2.0,2.4) if row.id=="flowers" else Vector3(1.5,1.4,1.5)),point+Vector3.UP*3.6))
	var crowns:=MultiMeshInstance3D.new();crowns.multimesh=instances;crowns.material_override=_mats["pink" if row.id=="flowers" else "leaf"]
	crowns.visibility_range_end=650;add_child(crowns)
	# A small open pavilion, never a solid building occupying the route.
	for x in [-2.5,2.5]:
		for z in [-2.5,2.5]:_box("wood",center+Vector3(x,2.1,z),Vector3(.25,4.2,.25))
	_builder.begin("jade");_builder.gable_roof(center+Vector3.UP*4.2,6.5,6.5,1.8)
	var roof_points:=PackedVector3Array()
	for x in [-3.85,3.85]:
		for z in [-3.85,3.85]:
			roof_points.append(center+Vector3(x,4.2,z));roof_points.append(center+Vector3(x,4.1,z))
		roof_points.append(center+Vector3(x,6.0,0))
	var roof_shape:=ConvexPolygonShape3D.new();roof_shape.points=roof_points
	var roof_cs:=CollisionShape3D.new();roof_cs.shape=roof_shape;_body.add_child(roof_cs)
	if row.id=="spring":
		_water_garden(row,feature)
	if row.id=="moon":
		# Place the decorative golden moon gate ring on open SE Moon Island plaza (502, 149, -602),
		# 6.36m clear of 云礁支径 (z=-620) and outside SkyIslandArt ground mesh classification.
		var rb:=MeshLib.new()
		rb.begin("gold");rb.ring(p+Vector3(12,3,18),Vector3.FORWARD,3,.16,48,6)
		for mx in [-2.85, 2.85]:
			var msh := CylinderShape3D.new(); msh.radius = 0.28; msh.height = 3.2
			var mcs := CollisionShape3D.new(); mcs.shape = msh; mcs.position = p + Vector3(12.0 + mx, 1.6, 18.0)
			_body.add_child(mcs)
		var ring_mi:=MeshInstance3D.new()
		ring_mi.name="MoonGateRing"
		ring_mi.mesh=rb.build({"gold":_mats["gold"]})
		ring_mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_mi.set_meta("_batch2_sky_done",true)
		ring_mi.set_meta("b3_mi_done",true)
		ring_mi.set_meta("b4_done",true)
		add_child(ring_mi)
		_builder.begin("gold");_builder.ring(p+Vector3(0,.025,4),Vector3.UP,3.2,.045,48,5)
		_moon_gallery(feature)
	if row.id=="flowers":_falling_petals(p)
	_label(p+Vector3.UP*7,str(row.name),.019)

func _garden_position(row:Dictionary,pavilion:Vector3,half_size:Vector2)->Vector3:
	var best:=Vector3.INF;var best_score:=INF
	for index in range(441):
		var candidate:Vector3=row.p+Vector3((index%21-10)*row.r.x*.07,0,(index/21-10)*row.r.y*.07)
		var score:=0.0
		for x in [-1.0,-.5,0.0,.5,1.0]:
			for z in [-1.0,-.5,0.0,.5,1.0]:
				var point:Vector3=candidate+Vector3(x*half_size.x,0,z*half_size.y)
				if Vector2((point.x-row.p.x)/row.r.x,(point.z-row.p.z)/row.r.y).length()>.95:score+=500
				if not layer.surfaces.sample(point,1.0).is_empty():score+=1
		if candidate.distance_to(pavilion)<14:score+=100
		for site in sites:
			if not str(site.id).begins_with(str(row.id)) and candidate.distance_to(site.p)<half_size.length()+2:score+=100
		if score<best_score:
			best=candidate
			best_score=score
			# Every penalty is nonnegative. The first clear footprint is optimal.
			if score==0.0:break
	if best_score>0:push_error("Sky garden has no clear footprint: "+str(row.id)+" score="+str(best_score))
	print("SKY_GARDEN_POSITION ",row.id," center=",best," score=",best_score)
	return best

func _solid_garden_box(p:Vector3,size:Vector3,basis:Basis=Basis.IDENTITY)->void:
	_builder.begin("rock_light");_builder.box(Transform3D(basis,p),size)
	var shape:=BoxShape3D.new();shape.size=size
	var cs:=CollisionShape3D.new();cs.shape=shape;cs.transform=Transform3D(basis,p);_body.add_child(cs)

func _water_garden(row:Dictionary,center:Vector3)->void:
	_solid_garden_box(center+Vector3.UP*.015,Vector3(10.8,.03,7.2))
	var flow_sign:=1.0 if center.x>=row.p.x else -1.0
	for x in [-5.4,5.4]:
		if x*flow_sign>0:
			for z in [-2.25,2.25]:_solid_garden_box(center+Vector3(x,.25,z),Vector3(.3,.5,2.7))
		else:_solid_garden_box(center+Vector3(x,.25,0),Vector3(.3,.5,7.5))
	for z in [-3.6,3.6]:_solid_garden_box(center+Vector3(0,.25,z),Vector3(10.8,.5,.3))
	_builder.begin("water")
	_builder.add_quad(center+Vector3(-5.25,.42,-3.45),center+Vector3(5.25,.42,-3.45),center+Vector3(5.25,.42,3.45),center+Vector3(-5.25,.42,3.45))
	for x in [-3.7,-1.4,1.9,3.5]:
		for z in [-2.1,2.0]:_box("rock",center+Vector3(x,.075,z),Vector3(.32,.09,.23))
	var bridge:=PackedVector3Array()
	for i in range(21):
		var t:=float(i)/20.0;bridge.append(center+Vector3(0,.035+sin(t*PI)*.90,lerpf(-7,7,t)))
	layer.surfaces.add_path(bridge,3.0,"stone","听泉石桥")
	var direction:=Vector3(flow_sign,0,0)
	var radius:float=float(row.r.x)*sqrt(maxf(0.0,1.0-pow((center.z-row.p.z)/float(row.r.y),2)))
	var edge:Vector3=Vector3(row.p.x+flow_sign*(radius+1.3),row.p.y,center.z)
	var from:Vector3=center+direction*5.25;var to:Vector3=edge
	var side:=direction.cross(Vector3.UP)
	var basis:=Basis.looking_at(-direction,Vector3.UP)
	_solid_garden_box((from+to)*.5+Vector3.UP*.015,Vector3(1.8,.03,from.distance_to(to)),basis)
	for sign_value in [-1,1]:_solid_garden_box((from+to)*.5+side*.9*sign_value+Vector3.UP*.25,Vector3(.16,.5,from.distance_to(to)),basis)
	_builder.begin("water")
	_builder.add_quad(from-side*.8+Vector3.UP*.42,from+side*.8+Vector3.UP*.42,to+side*.8+Vector3.UP*.42,to-side*.8+Vector3.UP*.42)
	_builder.add_quad(to-side*.8+Vector3.UP*.42,to+side*.8+Vector3.UP*.42,to+direction*.7+side*.65-Vector3.UP*4.2,to+direction*.7-side*.65-Vector3.UP*4.2)
	garden_art["spring"]={"center":center,"water_y":center.y+.42,"bed_y":center.y+.03,"fall_top":to+Vector3.UP*.42,"fall_bottom":to+direction*.7-Vector3.UP*4.2,"bridge":bridge}
	for site in sites:
		if site.id=="spring0":site.p=center+Vector3(-3.4,0,4.8)
		if site.id=="spring1":site.p=center+Vector3(1.8,0,-7)
		if site.id=="spring2":site.p=center+Vector3(4.8,0,4.8)

func _moon_gallery(center:Vector3)->void:
	_solid_garden_box(center-Vector3.UP*.065,Vector3(14.2,.16,4.2))
	for z in [-1.85,1.85]:
		for x in [-6,-2,2,6]:_box("wood",center+Vector3(x,1.9,z),Vector3(.22,3.8,.22))
	_builder.begin("jade");_builder.gable_roof(center+Vector3.UP*3.8,15.0,4.8,1.2)
	for z in [-2.15,2.15]:
		_builder.begin("gold");_builder.beam(center+Vector3(-7,3.75,z),center+Vector3(7,3.75,z),.07)
	var roof:=ConvexPolygonShape3D.new();var corners:=PackedVector3Array()
	for x in [-7.5,7.5]:
		for z in [-2.4,2.4]:corners.append(center+Vector3(x,3.8,z));corners.append(center+Vector3(x,3.7,z))
		corners.append(center+Vector3(x,5,0))
	roof.points=corners
	var cs:=CollisionShape3D.new();cs.shape=roof;_body.add_child(cs)
	garden_art["moon"]={"center":center,"length_m":14.2,"clear_width_m":3.48,"ceiling_m":3.7}
	layer.surfaces.add_path(PackedVector3Array([center+Vector3(-6.8,.015,0),center+Vector3(6.8,.015,0)]),3.3,"stone","望月观景长廊",false,false)
	for site in sites:
		if site.id=="moon2":site.p=center+Vector3(6.2,0,1.1)

func _falling_petals(center:Vector3)->void:
	var mesh:=SphereMesh.new();mesh.radius=.07;mesh.height=.025;mesh.radial_segments=6;mesh.rings=3
	var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.use_custom_data=true;batch.mesh=mesh;batch.instance_count=48
	for i in range(48):
		var angle:=i*2.39996;var radius:=9.0+float(i%9)*1.7
		batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(cos(angle)*radius,6,sin(angle)*radius*.75)))
		batch.set_instance_custom_data(i,Color(float(i)/48.0,float(i%7)/7.0,0,1))
	var material:=ShaderMaterial.new();material.shader=load("res://scripts/renewal/sky_petals.gdshader")
	var petals:=MultiMeshInstance3D.new();petals.name="FallingBlossomPetals";petals.position=center;petals.multimesh=batch;petals.material_override=material;petals.visibility_range_end=180;petals.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;petals.extra_cull_margin=7;add_child(petals)
	garden_art["flowers"]={"petals":48}

func _route(points:PackedVector3Array,label:String,kind:String="cloud",width:float=4.0)->void:
	if kind=="cloud":
		var joined:=PackedVector3Array([points[0]])
		for i in range(points.size()-1):
			var a:=_island_edge(points[i],points[i+1]);var b:=_island_edge(points[i+1],points[i])
			if i==0 and a==points[i]:a+=Vector3(points[i+1].x-a.x,0,points[i+1].z-a.z).normalized()*minf(6,a.distance_to(b)*.2)
			if i==points.size()-2 and b==points[i+1]:b+=Vector3(points[i].x-b.x,0,points[i].z-b.z).normalized()*minf(6,a.distance_to(b)*.2)
			if a.distance_to(joined[-1])>.05:joined.append(a)
			var flat:=Vector2(a.x-b.x,a.z-b.z).length();var required:=absf(a.y-b.y)/tan(deg_to_rad(12.0))
			if flat<required and flat>.1:
				var side:=Vector3(b.z-a.z,0,a.x-b.x).normalized()
				var forward:=Vector3(b.x-a.x,0,b.z-a.z).normalized()
				var offset:float=(required-flat)*.5+10.0
				var extension:=maxf(6,(16-flat)*.5)
				var left_a:=a+side*offset-forward*extension;var left_b:=b+side*offset+forward*extension
				var right_a:=a-side*offset-forward*extension;var right_b:=b-side*offset+forward*extension
				if _island_overlap(left_a)+_island_overlap(left_b)>_island_overlap(right_a)+_island_overlap(right_b):left_a=right_a;left_b=right_b
				var first_length:=Vector2(left_a.x-a.x,left_a.z-a.z).length()
				var top_length:=Vector2(left_b.x-left_a.x,left_b.z-left_a.z).length()
				var total_length:=first_length*2+top_length
				left_a.y=lerpf(a.y,b.y,first_length/total_length);left_b.y=lerpf(a.y,b.y,(first_length+top_length)/total_length)
				joined.append(left_a);joined.append(left_b)
			if b.distance_to(joined[-1])>.05:joined.append(b)
			if points[i+1].distance_to(joined[-1])>.05:joined.append(points[i+1])
		points=joined
	points=_flat_junctions(points)
	points=_smooth_path(points)
	for i in range(points.size()):
		for row in islands:
			var d:=Vector2((points[i].x-row.p.x)/(row.r.x+5),(points[i].z-row.p.z)/(row.r.y+5))
			if d.length()<1.04 and absf(points[i].y-row.p.y)<4:points[i].y=row.p.y
	# The level island apron must blend into the slope over real distance.
	# A two-pass upper envelope removes sudden height jumps introduced by snapping.
	var grade:=tan(deg_to_rad(12.0))
	for i in range(1,points.size()):
		var flat:=Vector2(points[i].x-points[i-1].x,points[i].z-points[i-1].z).length()
		points[i].y=maxf(points[i].y,points[i-1].y-flat*grade)
	for i in range(points.size()-2,-1,-1):
		var flat:=Vector2(points[i].x-points[i+1].x,points[i].z-points[i+1].z).length()
		points[i].y=maxf(points[i].y,points[i+1].y-flat*grade)
	layer.surfaces.add_path(points,width,kind,label)

func _smooth_path(points:PackedVector3Array)->PackedVector3Array:
	if points.size()<3:return points
	var out:=PackedVector3Array([points[0]])
	for i in range(1,points.size()-1):
		var incoming:=points[i]-points[i-1];var outgoing:=points[i+1]-points[i]
		var flat_in:=Vector3(incoming.x,0,incoming.z).normalized();var flat_out:=Vector3(outgoing.x,0,outgoing.z).normalized()
		var half_angle:=acos(clampf(flat_in.dot(flat_out),-1,1))*.5
		var needed:=4.0*sin(half_angle)/maxf(.04,pow(cos(half_angle),2))
		var trim:=minf(maxf(12,needed),minf(incoming.length(),outgoing.length())*.44)
		if trim<.2 or incoming.normalized().dot(outgoing.normalized())>.995:
			out.append(points[i]);continue
		var a:=points[i]-incoming.normalized()*trim;var b:=points[i]+outgoing.normalized()*trim
		out.append(a)
		var steps:=maxi(3,ceili(trim*1.5))
		var arc:=PackedVector3Array([a]);var distances:=PackedFloat32Array([0.0]);var total:=0.0
		for j in range(1,steps+1):
			var t:=float(j)/steps
			var q:=a*(1-t)*(1-t)+points[i]*2*t*(1-t)+b*t*t
			total+=Vector2(q.x-arc[-1].x,q.z-arc[-1].z).length();arc.append(q);distances.append(total)
		for j in range(1,arc.size()):
			var q:=arc[j];q.y=lerpf(a.y,b.y,distances[j]/maxf(.001,total));out.append(q)
	out.append(points[-1]);return out

func _flat_junctions(points:PackedVector3Array)->PackedVector3Array:
	var out:=PackedVector3Array([points[0]])
	var anchors:Array=[Vector3(-875,48,440),Vector3(-875,48,390),Vector3(-800,48,220),Vector3(-630,112,-200),Vector3(-490,138,-520),Vector3(-180,148,-635),Vector3(180,150,-650)]
	anchors.append_array(_extra_anchors)
	for i in range(1,points.size()-1):
		var is_anchor:=false
		for anchor in anchors:
			if points[i].distance_to(anchor)<.05:is_anchor=true;break
		if is_anchor:
			var incoming:=points[i]-points[i-1];var outgoing:=points[i+1]-points[i]
			var before:=points[i]-incoming.normalized()*minf(8,incoming.length()*.3);before.y=points[i].y
			var after:=points[i]+outgoing.normalized()*minf(8,outgoing.length()*.3);after.y=points[i].y
			out.append(before);out.append(points[i]);out.append(after)
		else:out.append(points[i])
	out.append(points[-1]);return out

func _island_edge(p:Vector3,towards:Vector3)->Vector3:
	var direction:=Vector3(towards.x-p.x,0,towards.z-p.z).normalized()
	for row in islands:
		if absf(p.y-row.p.y)>.15:continue
		var q:=Vector2((p.x-row.p.x)/row.r.x,(p.z-row.p.z)/row.r.y)
		if q.length()>1.04:continue
		var v:=Vector2(direction.x/row.r.x,direction.z/row.r.y)
		var a:=v.dot(v);var b:=2*q.dot(v);var c:=q.dot(q)-1
		if a<1e-8:continue
		var distance:=(-b+sqrt(maxf(0,b*b-4*a*c)))/(2*a)+8.0
		return p+direction*distance
	return p

func _island_overlap(p:Vector3)->int:
	var cost:=0
	if p.x< -955 or p.x>635 or p.z< -715 or p.z>715:cost+=100
	for row in islands:
		var q:=Vector2((p.x-row.p.x)/row.r.x,(p.z-row.p.z)/row.r.y)
		if q.length()<1.06 and p.y<row.p.y+2 and p.y>row.p.y-35:cost+=1
	return cost

func _build_routes(satellites:Array)->void:
	# Preserve island-to-island travel; rebuild both island ends as cliff routes.
	_route(PackedVector3Array([Vector3(-686,4.1,394),Vector3(-695,4.1,393),Vector3(-695,18,475),Vector3(-780,33,475),Vector3(-875,48,440),Vector3(-875,48,390),Vector3(-810,48,390),Vector3(-810,48,344)]),"南崖木栈道","wood",3.5)
	_route(PackedVector3Array([Vector3(-707,4.1,459),Vector3(-716,4.1,457),Vector3(-735,4.1,442),Vector3(-735,18,365),Vector3(-625,18,410),Vector3(-625,33,325),Vector3(-690,48,220),Vector3(-800,48,220),Vector3(-800,48,242)]),"北崖木栈道","wood",3.5)
	_route(PackedVector3Array([Vector3(-875,48,390),Vector3(-915,56,360),Vector3(-915,64,272),Vector3(-879,64,272)]),"殿后高廊","wood",3.5)
	_route(PackedVector3Array([Vector3(-800,48,220),Vector3(-845,56,180),Vector3(-900,64,235),Vector3(-879,64,272)]),"北崖登殿廊","wood",3.5)
	_route(PackedVector3Array([Vector3(-879,64,272),Vector3(-844,64,272),Vector3(-844,64,290),Vector3(-849,64,290)]),"殿后回廊","wood",3.5)
	# Keep the original forecourt-to-star-dais passage open through the new gallery.
	layer.surfaces.add_path(PackedVector3Array([Vector3(-849,64,300),Vector3(-849,64,284)]),3.5,"stone","观星阵原通道",false,false)
	_route(PackedVector3Array([Vector3(-800,48,220),Vector3(-760,67,200),Vector3(-670,90,70)]),"流霞云径")
	_route(PackedVector3Array([Vector3(-875,48,440),Vector3(-945,70,535),Vector3(-930,88,620),Vector3(-870,106,535)]),"听泉云径")
	_route(PackedVector3Array([Vector3(-670,90,70),Vector3(-630,112,-200),Vector3(-490,138,-520),Vector3(-180,148,-635),Vector3(180,150,-650),Vector3(490,146,-620)]),"北天云路")
	_route(PackedVector3Array([Vector3(490,146,-620),Vector3(380,146,-620),Vector3(350,135,-540),Vector3(360,124,-450),Vector3(420,112.15,-450),Vector3(420,112.15,-500),Vector3(446,112.15,-500)]),"宫苑接云廊")
	# Register invisible junction cross-segment for 环殿观景廊 so 宫苑接云廊 opens its end rail cleanly onto it.
	layer.surfaces.add_path(PackedVector3Array([Vector3(446,112.15,-506),Vector3(446,112.15,-494)]),5.8,"legacy","环殿观景廊接口",false,false)
	for i in range(satellites.size()):
		var p:Vector3=satellites[i][0]
		if i==6:p=Vector3(384,140,-549)
		var anchor:Vector3=Vector3(490,146,-620) if i<8 else Vector3(-670,90,70) if i<10 else Vector3(-870,106,535)
		_route(PackedVector3Array([anchor,p]),"云礁支径", "cloud",3.2)
	# Existing northeast islands: approach from their outside edges, not through halls.
	var existing:Array=[Vector3(402.5,138.05,-532),Vector3(409,125.6,-557),Vector3(433.9,114.05,-481),Vector3(491,114.05,-470),Vector3(521,130.05,-476),Vector3(537,131.6,-540),Vector3(545.7,106.05,-557),Vector3(561,130.05,-503),Vector3(569.5,103.6,-466)]
	for p in existing:
		layer.surfaces.box("cloud",p+Vector3.DOWN*.22,Vector3(4,.44,4),true)
		_extra_anchors.append(p)
	var old_tour:=PackedVector3Array([
		Vector3(490,146,-620),existing[0],existing[5],Vector3(548,131.6,-540),existing[7],existing[4],
		Vector3(400,125.6,-585),existing[1],existing[2],Vector3(433.9,114.05,-460),existing[3],
		Vector3(595,114.05,-450),Vector3(610,110,-535),existing[6],existing[8]
	])
	_route(old_tour,"旧岛巡云长廊","cloud",3.2)
	_station(existing[8],"旧岛巡云 · 返回望月屿")
	layer.travel_play.stops.append({"p":existing[8],"to":Vector3(490,146,-620),"name":"旧岛巡云","dest":"星河望月屿","time":22.0,"rise":45.0,"itinerary":PackedVector3Array([existing[8],Vector3(490,146,-620)])})
	# Fast scenic transit accompanies the fully walkable northern route.
	_station(Vector3(-670,90,70),"流霞花屿 · 御剑接驳")
	_station(Vector3(490,146,-620),"望月屿 · 御剑接驳")
	cloud_stations=PackedVector3Array([Vector3(-670,90,70),Vector3(-630,112,-200),Vector3(-490,138,-520),Vector3(-180,148,-635),Vector3(180,150,-650),Vector3(490,146,-620)])
	var reverse:=cloud_stations.duplicate();reverse.reverse()
	layer.travel_play.stops.append({"p":cloud_stations[0],"to":cloud_stations[-1],"name":"流霞花屿","dest":"星河望月屿","time":100.0,"rise":22.0,"itinerary":cloud_stations})
	layer.travel_play.stops.append({"p":cloud_stations[-1],"to":cloud_stations[0],"name":"望月屿","dest":"流霞花屿","time":100.0,"rise":22.0,"itinerary":reverse})
	for i in range(1,5):
		_station(cloud_stations[i],"北天云路 · 御剑接驳")
		var itinerary:=PackedVector3Array()
		for j in range(i,cloud_stations.size()):itinerary.append(cloud_stations[j])
		layer.travel_play.stops.append({"p":cloud_stations[i],"to":cloud_stations[-1],"name":"北天云路","dest":"星河望月屿","time":60.0,"rise":22.0,"itinerary":itinerary})

func _station(p:Vector3,title:String)->void:
	layer.surfaces.box("stone",p+Vector3.DOWN*.22,Vector3(3.8,.44,3.8),true)
	_label(p+Vector3.UP*1.8,title+"  [Y]",.011)

func _build_climb()->void:
	var island:Node=layer.sky_island
	# Register the existing axial bridge as a junction so the new side platform's
	# rail opens across it. Its visible bridge and stair mesh remain the original.
	layer.surfaces.add_path(PackedVector3Array([Vector3(-638,3.85,300),Vector3(-647,4,300),Vector3(-655,4,300)]),8.0,"legacy","仙岛原入口",false,false)
	climb_stations=PackedVector3Array([Vector3(-655,4,311),island.wp(0,-83,18),island.wp(0,-49,33),island.wp(-8,26,48),island.wp(-13,78,64),island.wp(0,80,64)])
	_route(PackedVector3Array([Vector3(-648,4,300),Vector3(-648,4,311),climb_stations[0]]),"入口御剑台","stone",3.8)
	for i in range(climb_stations.size()):
		var p:=climb_stations[i]
		_station(p,"御剑登殿" if i<5 else "御剑下山")
		var itinerary:=PackedVector3Array([p])
		if i<5:
			for j in range(i+1,climb_stations.size()):itinerary.append(climb_stations[j])
		else:
			for j in range(4,-1,-1):itinerary.append(climb_stations[j])
		layer.travel_play.stops.append({"p":p,"to":itinerary[-1],"name":"御剑登殿","dest":"栖霞殿" if i<5 else "仙岛入口","time":20.0,"rise":25.0,"itinerary":itinerary})

func _label(p:Vector3,words:String,size:float)->void:
	var label:=Label3D.new();label.text=words;label.font_size=56;label.pixel_size=minf(size,.0032);label.outline_size=8
	label.visibility_range_begin=3.5
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.visibility_range_end=110;add_child(label);label.global_position=p

func _add_rock_instances()->void:
	for variant in range(3):
		if not _kit_meshes.has("SkyRock"+str(variant)):continue
		var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=_kit_meshes["SkyRock"+str(variant)];batch.instance_count=12
		var rock_faces := batch.mesh.get_faces()
		var collision_faces := PackedVector3Array()
		for i in range(12):
			var island:Dictionary=ISLANDS[i/4]
			var angle:float=(i%4)*TAU/4.0+variant*.45
			var at:Vector3=island.p+Vector3(cos(angle)*island.r.x*.94,-1.7,sin(angle)*island.r.y*.94)
			var transform := Transform3D(Basis(Vector3.UP,angle).scaled(Vector3(4,6,4)),at)
			batch.set_instance_transform(i,transform)
			collision_faces.append_array(transform * rock_faces)
		var node:=MultiMeshInstance3D.new();node.multimesh=batch;node.visibility_range_end=850;add_child(node)
		_add_terrain_collision(collision_faces)

func _load_kit()->void:
	const KIT_CACHE := "res://data/renewal/sky_rock_kit_v10.res"
	if ResourceLoader.exists(KIT_CACHE):
		var cres: Resource = null
		if ResourceLoader.load_threaded_get_status(KIT_CACHE) == ResourceLoader.THREAD_LOAD_LOADED:
			cres = ResourceLoader.load_threaded_get(KIT_CACHE)
		else:
			cres = ResourceLoader.load(KIT_CACHE)
		if cres != null and cres.has_meta("kit_meshes"):
			var km: Variant = cres.get_meta("kit_meshes")
			if km is Dictionary and not (km as Dictionary).is_empty():
				_kit_meshes = (km as Dictionary).duplicate()
				return
	var doc:=GLTFDocument.new();var state:=GLTFState.new()
	if doc.append_from_file("res://scripts/renewal/rebuild/assets/sky_rock_kit_20261107.glb",state)!=OK:return
	var root:Node3D=doc.generate_scene(state)
	for node in root.find_children("*","MeshInstance3D",true,false):_kit_meshes[str(node.name)]=node.mesh
	root.free()
	if not _kit_meshes.is_empty():
		var sres := Resource.new()
		sres.set_meta("kit_meshes", _kit_meshes)
		ResourceSaver.save(sres, KIT_CACHE, ResourceSaver.FLAG_COMPRESS)

func contains(p:Vector3,include_routes:bool=true)->bool:
	if include_routes and layer.surfaces.contains(p):return true
	for row in islands:
		var d:Vector3=p-row.p
		if Vector2(d.x/row.r.x,d.z/row.r.y).length()<1.08 and d.y> -12 and d.y<15:return true
	if include_routes and contains_extra(p):return true
	return false

func contains_extra(p:Vector3)->bool:
	if is_instance_valid(ferry) and ferry.has_method("in_dock_zone") and ferry.call("in_dock_zone",p):
		return true
	if is_instance_valid(glider) and glider.has_method("contains_platform") and bool(glider.call("contains_platform",p)):
		return true
	if is_instance_valid(whale) and whale.has_method("in_dock_zone") and bool(whale.call("in_dock_zone",p)):
		return true
	for row in _bridge_visuals:
		if not bool(row.awakened):continue
		var a:Vector3=row.from;var b:Vector3=row.to
		var span:=b-a;var horiz:=Vector2(span.x,span.z).length()
		if horiz<0.1:continue
		var t:=clampf(Vector2(p.x-a.x,p.z-a.z).dot(Vector2(span.x,span.z))/(horiz*horiz),0.0,1.0)
		var closest:=a.lerp(b,t)+Vector3.UP*(sin(t*PI)*float(row.arch))
		if Vector2(p.x-closest.x,p.z-closest.z).length()<2.6 and absf(p.y-closest.y)<3.0:
			return true
	if is_night_revealed():
		for st in _night_stone_nodes:
			if p.distance_to(st.p)<2.8:return true
	if p.distance_to(STAR_DAIS_POS)<5.2:return true
	return false

func landing(xz:Vector2)->Vector3:
	for row in islands:
		var d:=xz-Vector2(row.p.x,row.p.z)
		if Vector2(d.x/row.r.x,d.y/row.r.y).length()<1:return row.p+Vector3.UP*.12
	return Vector3.INF

func hint(p:Vector3)->String:
	if _near_sea_torii(p):
		return "Y / E  踏入海镜鸟居 · 水柱直上星河望月屿"
	for i in range(star_bridges.size()):
		var sb:Dictionary=star_bridges[i]
		if p.distance_to(sb.altar)<3.8:
			if has_awakened_bridge(i):
				return "星桥已凝实连通 · %s" % sb.title
			return "Y / E  敲响星磬 · 唤醒「%s」" % sb.title
	for row in sites:
		if p.distance_to(row.p)<2.6:return "Y  "+row.title+(" · 已收录" if recorded.has(row.id) else " · 收入天空游记")
	return ""

func interact(p:Vector3)->bool:
	if _near_sea_torii(p):
		_activate_sea_torii()
		return true
	for i in range(star_bridges.size()):
		if p.distance_to(star_bridges[i].altar)<3.8:
			if not has_awakened_bridge(i):
				awaken_bridge(i)
			else:
				layer.main.call("notify","「%s」星桥已稳固相连"%star_bridges[i].title)
			return true
	for row in sites:
		if p.distance_to(row.p)>=2.6:continue
		var next:=recorded.duplicate();next[row.id]=true
		var file:=FileAccess.open(SAVE+".tmp",FileAccess.WRITE)
		if file==null:return true
		file.store_string(JSON.stringify({"version":1,"recorded":next}));file.flush();var ok:=file.get_error()==OK;file.close()
		if ok and DirAccess.rename_absolute(SAVE+".tmp",SAVE)==OK:
			recorded=next;layer.main.call("notify","天空游记 %d/9 · %s"%[recorded.size(),row.title])
		else:layer.main.call("notify","游记暂未保存，请再试一次")
		return true
	return false

func get_map_markers()->Array[Dictionary]:
	return map_landmarks.duplicate(true)

func has_awakened_bridge(idx:int)->bool:
	if idx<0 or idx>=star_bridges.size():return false
	return bool(_bridge_awakened.get(star_bridges[idx].id,false))

func is_night_revealed()->bool:
	return _night_factor>=0.35

func set_atmosphere_override(factor:float=-1.0)->void:
	_atmo_override=factor
	_apply_atmosphere_synergy(true)

func _process(delta:float)->void:
	if _portal_cooldown>0.0:
		_portal_cooldown=maxf(0.0,_portal_cooldown-delta)
	if is_instance_valid(_torii_ring):
		_torii_ring.rotation.z+=delta*0.65
	if is_instance_valid(_torii_disc):
		_torii_disc.rotation.y+=delta*0.50
	if _portal_cooldown<=0.0 and layer!=null and layer.player!=null:
		if layer.get("travel_play")==null or not layer.travel_play.in_flight:
			var p:Vector3=layer.player.global_position
			if Vector2(p.x-SEA_TORII_POS.x,p.z-SEA_TORII_POS.z).length()<4.2 and absf(p.y-SEA_TORII_POS.y)<3.8:
				_activate_sea_torii()
	_atmo_timer+=delta
	if _atmo_timer>=0.25:
		_atmo_timer=0.0
		_apply_atmosphere_synergy(false)

func _mount_sky_transports()->void:
	var existing_glider:Variant=layer.get("sky_glider")
	if is_instance_valid(existing_glider):
		glider=existing_glider
	else:
		glider=(load("res://scripts/renewal/sky_glider.gd") as Script).new()
		glider.name="SkyGlider"
		add_child(glider)
		glider.setup(layer)
	var existing_ferry:Variant=layer.get("sky_ferry")
	if is_instance_valid(existing_ferry):
		ferry=existing_ferry
	else:
		ferry=(load("res://scripts/renewal/sky_ferry.gd") as Script).new()
		ferry.name="SkyFerry"
		add_child(ferry)
		ferry.setup(layer)
	var existing_whale:Variant=layer.get("sky_whale")
	if is_instance_valid(existing_whale):
		whale=existing_whale
	else:
		whale=(load("res://scripts/renewal/sky_whale.gd") as Script).new()
		whale.name="SkyWhale"
		add_child(whale)
		whale.setup(layer)

func _near_sea_torii(p:Vector3)->bool:
	return Vector2(p.x-SEA_TORII_POS.x,p.z-SEA_TORII_POS.z).length()<11.0 and absf(p.y-SEA_TORII_POS.y)<6.0

func _activate_sea_torii()->void:
	if layer==null or layer.player==null:return
	if layer.get("travel_play")!=null and layer.travel_play.in_flight:return
	_portal_cooldown=3.0
	var boat:Node=layer.player.get("boat_controller")
	if is_instance_valid(boat) and not str(boat.get("kind")).is_empty() and boat.has_method("leave_for_travel"):
		await boat.call("leave_for_travel")
	if layer.get("travel_play")!=null and layer.travel_play.has_method("start_water_portal_flight"):
		layer.travel_play.start_water_portal_flight(SEA_TORII_POS+Vector3.UP*0.4,MOON_SOUTH_COURT,"海镜水柱 · 直上望月屿")
	else:
		layer.teleport(MOON_SOUTH_COURT)
		layer.main.call("notify","海镜鸟居传送 · 已抵达星河望月屿")

func _build_sea_torii_portal()->void:
	var root:=Node3D.new();root.name="SeaToriiPortal";add_child(root)
	var sb:=StaticBody3D.new();sb.name="SeaToriiSolids";root.add_child(sb)
	var b:=MeshLib.new()
	var m_vermilion:=_mk_std(Color("#9f3c32"),0.62)
	var m_jade:=_mk_std(Color("#397a72"),0.58)
	var m_wood:=_mk_std(Color("#6b5241"),0.82)
	var m_gold:=_mk_glow(Color("#f4dc91"),Color("#dbb550"),0.65)

	# Shore tidal access timber pier starting cleanly outside East Cape cliff face (610.0, -0.35, -345) out to sea mirror (615.0, -1.8, -345).
	var p_a:=SEA_TORII_PIER_START
	var p_b:=SEA_TORII_PIER_END
	var pier_mid:=(p_a+p_b)*0.5
	var pier_dir:=(p_b-p_a)
	var pier_len:=pier_dir.length()+2.4
	var pier_yaw:=atan2(pier_dir.x,pier_dir.z)
	var pier_pitch:=-asin(clampf(pier_dir.y/maxf(0.1,pier_dir.length()),-0.5,0.5))
	var pier_basis:=Basis(Vector3.UP,pier_yaw)*Basis(Vector3.RIGHT,pier_pitch)
	b.begin("wood")
	b.box(Transform3D(pier_basis,pier_mid+Vector3.DOWN*0.18),Vector3(3.8,0.36,pier_len))
	var pier_cs:=CollisionShape3D.new();var pier_sh:=BoxShape3D.new();pier_sh.size=Vector3(3.8,0.36,pier_len)
	pier_cs.shape=pier_sh;pier_cs.transform=Transform3D(pier_basis,pier_mid+Vector3.DOWN*0.18);sb.add_child(pier_cs)
	for px in [p_a.x+1.0,(p_a.x+p_b.x)*0.5,p_b.x]:
		for sz in [-1.62,1.62]:
			b.box(Transform3D(Basis.IDENTITY,Vector3(px,-4.2,SEA_TORII_POS.z+sz)),Vector3(0.28,5.8,0.28))

	# Marine Torii Gate rising out of sea water at SEA_TORII_POS (facing East-West or North-South toward Moon).
	var arch_dir:=Vector3(MOON_SOUTH_COURT.x-SEA_TORII_POS.x,0.0,MOON_SOUTH_COURT.z-SEA_TORII_POS.z).normalized()
	var arch_basis:=Basis.looking_at(arch_dir,Vector3.UP)
	var right_dir:=arch_basis.x
	for sx in [-3.4,3.4]:
		var col_p:Vector3=SEA_TORII_POS+right_dir*float(sx)
		b.begin("vermilion")
		b.cylinder(col_p+Vector3.DOWN*5.0,col_p+Vector3.UP*8.4,0.42,14)
		b.begin("jade")
		b.cylinder(col_p+Vector3.DOWN*5.0,col_p+Vector3.UP*1.2,0.58,14)
		var col_cs := CollisionShape3D.new()
		var col_sh := CylinderShape3D.new()
		col_sh.radius = 0.58
		col_sh.height = 13.4
		col_cs.shape = col_sh
		col_cs.position = col_p + Vector3.UP * 1.7
		sb.add_child(col_cs)
	b.begin("vermilion")
	b.box(Transform3D(arch_basis,SEA_TORII_POS+Vector3.UP*8.5),Vector3(10.6,0.68,0.92))
	b.box(Transform3D(arch_basis,SEA_TORII_POS+Vector3.UP*6.6),Vector3(8.6,0.42,0.55))
	b.begin("gold")
	b.box(Transform3D(arch_basis,SEA_TORII_POS+Vector3.UP*7.55),Vector3(1.15,1.4,0.62))

	var arch_mi:=MeshInstance3D.new()
	arch_mi.mesh=b.build({"vermilion":m_vermilion,"jade":m_jade,"wood":m_wood,"gold":m_gold})
	arch_mi.set_meta("_batch2_sky_done",true)
	root.add_child(arch_mi)

	# Spinning water-mirror vortex ring + shimmering portal disc at water level.
	var tor:=TorusMesh.new();tor.inner_radius=2.65;tor.outer_radius=2.95;tor.rings=36;tor.ring_segments=8
	var ring_mat:=_mk_glow(Color("#7af7eb"),Color("#3ad9cc"),1.55)
	_torii_ring=MeshInstance3D.new();_torii_ring.mesh=tor;_torii_ring.material_override=ring_mat
	_torii_ring.position=SEA_TORII_POS+Vector3.UP*3.2;_torii_ring.basis=arch_basis
	_torii_ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_torii_ring.set_meta("_batch2_sky_done",true);root.add_child(_torii_ring)

	var disc_sh:=Shader.new()
	disc_sh.code="""
shader_type spatial;
render_mode cull_disabled, blend_mix, unshaded;
void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d) * 2.0;
	float ripple = sin(r * 22.0 - TIME * 4.2 + atan(d.y, d.x) * 3.0) * 0.5 + 0.5;
	ALBEDO = mix(vec3(0.20, 0.72, 0.78), vec3(0.65, 0.96, 0.94), ripple);
	ALPHA = smoothstep(1.0, 0.65, r) * (0.45 + 0.35 * ripple);
}
"""
	var disc_mat:=ShaderMaterial.new();disc_mat.shader=disc_sh
	var disc_mesh:=CylinderMesh.new();disc_mesh.top_radius=3.1;disc_mesh.bottom_radius=3.1;disc_mesh.height=0.06
	_torii_disc=MeshInstance3D.new();_torii_disc.mesh=disc_mesh;_torii_disc.material_override=disc_mat
	_torii_disc.position=SEA_TORII_POS+Vector3.UP*0.10;_torii_disc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_torii_disc.set_meta("_batch2_sky_done",true);root.add_child(_torii_disc)
	_label(SEA_TORII_POS+Vector3.UP*5.4,"海镜鸟居 · 水柱直上望月屿  [步入 / Y / E]",.011)

	# Arrival mirror circle flush on moon south court (490, 146.15, -603).
	var mb:=MeshLib.new()
	mb.begin("jade");mb.ring(MOON_SOUTH_COURT+Vector3.DOWN*0.10,Vector3.UP,2.8,0.14,32,5)
	mb.begin("gold");mb.ring(MOON_SOUTH_COURT+Vector3.DOWN*0.08,Vector3.UP,2.2,0.06,32,5)
	var arr_mi:=MeshInstance3D.new();arr_mi.mesh=mb.build({"jade":m_jade,"gold":m_gold})
	arr_mi.set_meta("_batch2_sky_done",true);root.add_child(arr_mi)
	_label(MOON_SOUTH_COURT+Vector3.UP*2.2,"望月南庭 · 海镜落点",.009)

func _build_star_bridges()->void:
	star_bridges=[
		{"id":"bridge_west_ring","title":"玉衡西环星桥","from":Vector3(380.0,140.0,-550.0),"to":Vector3(395.0,145.0,-665.0),"altar":Vector3(384.0,140.0,-556.0),"arch":3.8},
		{"id":"bridge_north_ring","title":"天枢北溟星桥","from":Vector3(435.0,149.0,-700.0),"to":Vector3(505.0,151.0,-705.0),"altar":Vector3(440.0,149.0,-695.0),"arch":3.0},
		{"id":"bridge_east_ring","title":"瑶光东环星桥","from":Vector3(610.0,143.0,-620.0),"to":Vector3(585.0,150.0,-565.0),"altar":Vector3(605.0,143.0,-616.0),"arch":2.8}
	]
	var dorm_sh:=Shader.new()
	dorm_sh.code="""
shader_type spatial;
render_mode cull_disabled, blend_mix, unshaded;
void fragment() {
	float shimmer = 0.5 + 0.5 * sin(UV.x * 16.0 + TIME * 2.2);
	ALBEDO = mix(vec3(0.28, 0.76, 0.78), vec3(0.75, 0.95, 0.92), shimmer);
	ALPHA = 0.24 + 0.10 * shimmer;
}
"""
	var dorm_mat:=ShaderMaterial.new();dorm_mat.shader=dorm_sh
	var solid_jade:=_mk_glow(Color("#79b8aa"),Color("#2d756b"),0.38)
	var solid_gold:=_mk_glow(Color("#f2db94"),Color("#d4b158"),0.75)
	var altar_stone:=_mk_std(Color("#8c9990"),0.78)
	var altar_gem_on:=_mk_glow(Color("#8cf7ec"),Color("#3ce6d4"),1.5)
	var altar_gem_off:=_mk_glow(Color("#f7df94"),Color("#d9aa42"),1.3)

	var parent:=Node3D.new();parent.name="StarlightBridges";add_child(parent)

	for i in range(star_bridges.size()):
		var sb:Dictionary=star_bridges[i]
		var a:Vector3=sb.from;var b:Vector3=sb.to;var arch:float=sb.arch
		var awakened:=bool(_bridge_awakened.get(sb.id,false))
		var b_root:=Node3D.new();b_root.name="StarBridge_"+str(i);parent.add_child(b_root)
		var col_body:=StaticBody3D.new();col_body.name="ColBody";b_root.add_child(col_body)
		var shapes:Array[CollisionShape3D]=[]

		var segs:=18
		var dorm_lib:=MeshLib.new();var solid_lib:=MeshLib.new()
		for s in range(segs):
			var t0:=float(s)/float(segs);var t1:=float(s+1)/float(segs)
			var p0:=a.lerp(b,t0)+Vector3.UP*(sin(t0*PI)*arch)
			var p1:=a.lerp(b,t1)+Vector3.UP*(sin(t1*PI)*arch)
			var mid:=(p0+p1)*0.5;var diff:=p1-p0;var seg_len:=diff.length()+0.12
			var flat_l:=maxf(0.01,Vector2(diff.x,diff.z).length())
			var yaw:=atan2(-diff.x,-diff.z);var pitch:=atan2(diff.y,flat_l)
			var basis:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
			dorm_lib.begin("dorm")
			dorm_lib.box(Transform3D(basis,mid+Vector3.DOWN*0.14),Vector3(3.1,0.22,seg_len))
			solid_lib.begin("jade")
			solid_lib.box(Transform3D(basis,mid+Vector3.DOWN*0.16),Vector3(3.4,0.32,seg_len))
			solid_lib.begin("gold")
			for rx in [-1.62,1.62]:
				solid_lib.box(Transform3D(basis,mid+basis.x*rx+Vector3.UP*0.10),Vector3(0.10,0.20,seg_len))
			var cs:=CollisionShape3D.new();var sh:=BoxShape3D.new();sh.size=Vector3(3.4,0.36,seg_len)
			cs.shape=sh;cs.transform=Transform3D(basis,mid+Vector3.DOWN*0.16);cs.disabled=not awakened
			col_body.add_child(cs);shapes.append(cs)

		var dorm_mi:=MeshInstance3D.new();dorm_mi.mesh=dorm_lib.build({"dorm":dorm_mat})
		dorm_mi.visible=not awakened;dorm_mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dorm_mi.set_meta("_batch2_sky_done",true);b_root.add_child(dorm_mi)

		var solid_mi:=MeshInstance3D.new();solid_mi.mesh=solid_lib.build({"jade":solid_jade,"gold":solid_gold})
		solid_mi.visible=awakened;solid_mi.set_meta("_batch2_sky_done",true);b_root.add_child(solid_mi)

		# Star-Chime Altar at bridgehead.
		var ab:=MeshLib.new();var ap:Vector3=sb.altar
		ab.begin("stone");ab.box(Transform3D(Basis.IDENTITY,ap+Vector3.UP*0.55),Vector3(1.1,1.1,1.1))
		var altar_cs:=CollisionShape3D.new();var altar_sh:=BoxShape3D.new();altar_sh.size=Vector3(1.1,1.1,1.1)
		altar_cs.shape=altar_sh;altar_cs.position=ap+Vector3.UP*0.55;_body.add_child(altar_cs)
		var altar_mi:=MeshInstance3D.new();altar_mi.mesh=ab.build({"stone":altar_stone})
		altar_mi.set_meta("_batch2_sky_done",true);b_root.add_child(altar_mi)

		var gem_m:=SphereMesh.new()
		gem_m.radius=0.35;gem_m.height=0.72;gem_m.radial_segments=4;gem_m.rings=2
		var gem:=MeshInstance3D.new();gem.mesh=gem_m;gem.position=ap+Vector3.UP*1.55
		gem.material_override=altar_gem_on if awakened else altar_gem_off
		gem.set_meta("_batch2_sky_done",true);b_root.add_child(gem)

		var lbl:=Label3D.new();lbl.text=sb.title+(" · 已唤醒" if awakened else " · 星磬  [Y / E]")
		lbl.font_size=50;lbl.pixel_size=0.0028;lbl.outline_size=8;lbl.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		lbl.visibility_range_begin=2.0;lbl.visibility_range_end=85.0
		lbl.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b_root.add_child(lbl);lbl.global_position=ap+Vector3.UP*2.45

		_bridge_visuals.append({
			"id":sb.id,"title":sb.title,"from":a,"to":b,"arch":arch,"altar":ap,
			"awakened":awakened,"dormant_mi":dorm_mi,"solid_mi":solid_mi,
			"shapes":shapes,"gem":gem,"gem_on":altar_gem_on,"label":lbl,"root":b_root
		})

func awaken_bridge(idx:int)->bool:
	if idx<0 or idx>=_bridge_visuals.size():return false
	var row:Dictionary=_bridge_visuals[idx]
	row.awakened=true
	_bridge_awakened[row.id]=true
	row.dormant_mi.visible=false
	row.solid_mi.visible=true
	for cs in row.shapes:
		cs.disabled=false
	row.gem.material_override=row.gem_on
	row.label.text=str(row.title)+" · 已唤醒"
	_save_bridges()
	_play_awaken_chime()
	_spawn_pulse_ring(row.altar+Vector3.UP*0.8,row.root)
	var count:=0
	for r in _bridge_visuals:
		if bool(r.awakened):count+=1
	if layer!=null and layer.main!=null:
		layer.main.call("notify","星桥觉醒 · 「%s」已凝实连通 (%d/3)" % [row.title,count])
	return true

func _spawn_pulse_ring(at:Vector3,parent:Node3D)->void:
	var tor:=TorusMesh.new();tor.inner_radius=0.8;tor.outer_radius=1.0;tor.rings=24;tor.ring_segments=6
	var mat:=_mk_glow(Color("#8efaf0"),Color("#49ebd9"),1.8)
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;mat.albedo_color.a=0.85
	var mi:=MeshInstance3D.new();mi.mesh=tor;mi.material_override=mat;mi.position=at
	mi.set_meta("_batch2_sky_done",true);parent.add_child(mi)
	var tw:=create_tween();tw.set_parallel(true)
	tw.tween_property(mi,"scale",Vector3(9.0,9.0,9.0),1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat,"albedo_color:a",0.0,1.15)
	tw.chain().tween_callback(mi.queue_free)

func _build_night_synergy()->void:
	var root:=Node3D.new();root.name="NightSkySynergy";add_child(root)
	var stone_sh:=Shader.new()
	stone_sh.code="""
shader_type spatial;
render_mode cull_disabled, blend_mix, unshaded;
uniform float night_glow = 0.0;
void fragment() {
	float pulse = 0.5 + 0.5 * sin(TIME * 2.5 + UV.x * 6.283);
	vec3 col = mix(vec3(0.32, 0.72, 0.76), vec3(0.82, 0.96, 0.78), pulse * 0.45);
	ALBEDO = col * (0.4 + 0.95 * night_glow);
	ALPHA = mix(0.10, 0.92, clamp(night_glow, 0.0, 1.0));
}
"""
	_night_stone_mat=ShaderMaterial.new();_night_stone_mat.shader=stone_sh

	# Start on open NW Moon Island surface clear laterally of 云礁支径 (hw=1.6) and arc west up to STAR_DAIS_POS.
	var start:=Vector3(465.0,146.2,-640.0)
	var stone_body:=StaticBody3D.new();stone_body.name="StarStoneSolids";root.add_child(stone_body)
	for i in range(8):
		var t:=float(i+1)/8.0
		var p:=start.lerp(STAR_DAIS_POS,t)+Vector3(-sin(t*PI)*2.5,0.0,0.0)
		var mesh:=CylinderMesh.new();mesh.top_radius=1.45;mesh.bottom_radius=1.30;mesh.height=0.28;mesh.radial_segments=6
		var mi:=MeshInstance3D.new();mi.mesh=mesh;mi.material_override=_night_stone_mat
		mi.position=p+Vector3.DOWN*0.14;mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("_batch2_sky_done",true);root.add_child(mi)
		var cs:=CollisionShape3D.new();var sh:=CylinderShape3D.new();sh.radius=1.45;sh.height=0.30
		cs.shape=sh;cs.position=p+Vector3.DOWN*0.14;cs.disabled=true
		stone_body.add_child(cs)
		_night_stone_nodes.append({"p":p,"mi":mi,"cs":cs})
		night_stones.append({"p":p,"radius":1.45})

	# Always-solid Stargazing Dais landing rock at STAR_DAIS_POS (456, 154, -666).
	var db:=MeshLib.new()
	var m_dais:=_mk_std(Color("#8c9992"),0.78)
	var m_gold:=_mk_glow(Color("#fae49c"),Color("#d9b452"),1.1)
	db.begin("stone");db.cylinder(STAR_DAIS_POS+Vector3.DOWN*0.8,STAR_DAIS_POS,4.2,12)
	db.begin("gold");db.ring(STAR_DAIS_POS+Vector3.UP*0.05,Vector3.UP,3.4,0.09,28,5)
	var dais_mi:=MeshInstance3D.new();dais_mi.mesh=db.build({"stone":m_dais,"gold":m_gold})
	dais_mi.set_meta("_batch2_sky_done",true);root.add_child(dais_mi)
	var dais_cs:=CollisionShape3D.new();var dais_sh:=CylinderShape3D.new();dais_sh.radius=4.2;dais_sh.height=0.8
	dais_cs.shape=dais_sh;dais_cs.position=STAR_DAIS_POS+Vector3.DOWN*0.4;_body.add_child(dais_cs)
	_label(STAR_DAIS_POS+Vector3.UP*2.4,"暮夜观星高台 · 星辉浮步终点",.009)

	# 64 GPU-animated fireflies around Moon & cloud satellites.
	var f_mesh:=SphereMesh.new();f_mesh.radius=0.11;f_mesh.height=0.22;f_mesh.radial_segments=5;f_mesh.rings=3
	var f_mm:=MultiMesh.new();f_mm.transform_format=MultiMesh.TRANSFORM_3D;f_mm.use_custom_data=true
	f_mm.mesh=f_mesh;f_mm.instance_count=64
	var rng:=RandomNumberGenerator.new();rng.seed=20261114
	for i in range(64):
		var ang:=rng.randf_range(0.0,TAU);var rad:=rng.randf_range(10.0,115.0)
		var pos:=Vector3(490.0+cos(ang)*rad,146.0+rng.randf_range(1.2,13.0),-620.0+sin(ang)*rad*0.85)
		f_mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,pos))
		f_mm.set_instance_custom_data(i,Color(rng.randf(),rng.randf_range(0.7,1.4),0.0,1.0))
	var f_sh:=Shader.new()
	f_sh.code="""
shader_type spatial;
render_mode cull_disabled, blend_mix, unshaded;
uniform float glow_strength = 0.0;
varying float blink;
void vertex() {
	float seed = INSTANCE_CUSTOM.r * 6.283;
	float spd = INSTANCE_CUSTOM.g;
	VERTEX += vec3(sin(TIME * spd + seed) * 0.65, sin(TIME * spd * 1.4 + seed * 2.0) * 0.45, cos(TIME * spd * 0.8 + seed) * 0.65);
	blink = 0.35 + 0.65 * (0.5 + 0.5 * sin(TIME * (2.6 * spd) + seed * 5.0));
}
void fragment() {
	ALBEDO = mix(vec3(0.65, 0.96, 0.70), vec3(1.0, 0.90, 0.48), blink);
	ALPHA = clamp(glow_strength * blink, 0.0, 0.95);
}
"""
	_firefly_mat=ShaderMaterial.new();_firefly_mat.shader=f_sh
	_fireflies=MultiMeshInstance3D.new();_fireflies.name="SkyNightFireflies";_fireflies.multimesh=f_mm
	_fireflies.material_override=_firefly_mat;_fireflies.visibility_range_end=360.0
	_fireflies.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fireflies.extra_cull_margin=4.0;_fireflies.visible=false
	_fireflies.set_meta("_batch2_sky_done",true);root.add_child(_fireflies)

func _apply_atmosphere_synergy(force:bool)->void:
	var target:=0.0
	if _atmo_override>=0.0:
		target=clampf(_atmo_override,0.0,1.0)
	else:
		var atmo:Variant=layer.get("restyle_atmosphere") if layer!=null else null
		if atmo!=null:
			var preset:=int(atmo.get("active_preset"))
			target=1.0 if preset==2 else 0.78 if preset==1 else 0.0
		elif layer!=null and layer.get("main")!=null:
			var sun:Variant=layer.main.get("sun")
			if sun is DirectionalLight3D and (sun as DirectionalLight3D).light_energy<0.65:
				target=0.90
	if not force and absf(target-_night_factor)<0.02:
		return
	_night_factor=target
	if _night_stone_mat!=null:
		_night_stone_mat.set_shader_parameter("night_glow",target)
	var revealed:=target>=0.35
	for row in _night_stone_nodes:
		row.cs.disabled=not revealed
	if is_instance_valid(_fireflies) and _firefly_mat!=null:
		_firefly_mat.set_shader_parameter("glow_strength",target)
		_fireflies.visible=target>0.03
	if is_instance_valid(whale) and whale.has_method("set_night_factor"):
		whale.call("set_night_factor",target)

func _register_map_metadata()->void:
	var ec_h:=float(layer.world.call("height_at",438.0,-435.0)) if layer.get("world")!=null else 66.2
	var nm_h:=float(layer.world.call("height_at",56.0,-373.0)) if layer.get("world")!=null else 66.4
	var gl_h:=float(layer.world.call("height_at",260.0,-310.0)) if layer.get("world")!=null else 42.4
	var glider_from:=Vector3(56.0,nm_h+0.20,-373.0)
	if is_instance_valid(glider):
		var lpads:Variant=glider.get("launch_pads")
		if lpads is Array and not (lpads as Array).is_empty():
			var pad0:Dictionary=(lpads as Array)[0] as Dictionary
			if pad0.get("p") is Vector3:
				glider_from=pad0.get("p") as Vector3
	var lift_from:Vector3=ferry.lift_bottom_dock if (is_instance_valid(ferry) and ferry.get("lift_bottom_dock") is Vector3) else Vector3(260.0,gl_h+1.35,-304.62)
	var torii_from:=Vector3(610.2,-0.20,-345.0)
	var whale_from:Vector3=whale.dock_bottom if is_instance_valid(whale) else Vector3(539.5,34.0,-270.0)
	var whale_to:Vector3=whale.dock_top if is_instance_valid(whale) else Vector3(528.0,146.15,-618.0)
	sky_entries=[
		{"id":"conn1_sword","name":"东岬御剑台","mode":"sword","from":Vector3(438.0,ec_h+0.18,-435.0),"to":Vector3(466.0,112.15,-483.5),"key":"Y","prompt":"Y  前往 浮空宫苑（仰角御剑 · 风环加速 · A/D 侧控）","color":Color("#f0d77d")},
		{"id":"conn2_glider","name":"北岭光柱滑翔台","mode":"glider","from":glider_from,"to":Vector3(402.5,138.05,-532.0),"key":"步入 / Y / E","prompt":"步入三段光柱弹跃 / Y / E  展翼滑翔双模登西北云台","color":Color("#52efe2")},
		{"id":"conn3_lift","name":"画廊北崖云缆","mode":"lift","from":lift_from,"to":Vector3(380.0,140.0,-520.0),"key":"Y / E","prompt":"步入轿厢 / Y / E  乘平稳护栏云缆登西云礁","color":Color("#6ce0a8")},
		{"id":"conn4_torii","name":"海镜鸟居水柱","mode":"water_portal","from":torii_from,"portal_pos":SEA_TORII_POS,"to":MOON_SOUTH_COURT,"key":"步入 / Y / E","prompt":"沿栈桥步入海镜 / Y / E  水柱直上星河望月屿","color":Color("#66c7ff")},
		{"id":"conn5_whale","name":"青岚唤鲸古钟","mode":"whale","from":whale_from,"to":whale_to,"key":"Y / E","prompt":"Y / E  敲响唤鲸古钟 · 乘星海云鲸登星河望月屿","color":Color("#88b8ff")}
	]
	map_landmarks.clear()
	for e in sky_entries:
		map_landmarks.append({"id":e.id,"name":e.name,"kind":"sky_entry","category":"connection","p":e.from,"to":e.to,"icon_hint":e.mode,"color":e.color,"hint":e.prompt})
	map_landmarks.append({"id":"sky_west_landing","name":"西北云台降落点","kind":"sky_dock","category":"island","p":Vector3(402.5,138.05,-532.0),"icon_hint":"glider_land","color":Color("#52efe2")})
	map_landmarks.append({"id":"sky_cloud6_dock","name":"西云礁云缆上站","kind":"sky_dock","category":"lift","p":Vector3(380.0,140.0,-520.0),"icon_hint":"lift_top","color":Color("#6ce0a8")})
	map_landmarks.append({"id":"sky_moon_south","name":"望月南庭落点","kind":"sky_dock","category":"portal","p":MOON_SOUTH_COURT,"icon_hint":"portal_exit","color":Color("#66c7ff")})
	map_landmarks.append({"id":"sky_whale_dock","name":"望月东观鲸高台","kind":"sky_dock","category":"whale","p":whale_to,"icon_hint":"whale_top","color":Color("#88b8ff")})
	map_landmarks.append({"id":"sky_ferry_pier","name":"巡云木舟渡口","kind":"sky_ferry","category":"loop","p":Vector3(490.0,146.0,-577.0),"icon_hint":"ferry","color":Color("#ffd97d")})
	map_landmarks.append({"id":"sky_star_dais","name":"暮夜观星高台","kind":"sky_night","category":"synergy","p":STAR_DAIS_POS,"icon_hint":"star_dais","color":Color("#b8d9ff")})
	if is_instance_valid(glider):
		for rp in glider.return_pads:
			map_landmarks.append({"id":rp.id,"name":rp.name,"kind":"sky_return","category":"glider","p":rp.p,"to":rp.aim,"icon_hint":"return_glide","color":Color("#f5c26b")})
	for sb in star_bridges:
		map_landmarks.append({"id":sb.id+"_altar","name":sb.title+"星磬","kind":"sky_altar","category":"bridge","p":sb.altar,"icon_hint":"star_chime","color":Color("#8cf7ec")})

func _mk_std(col:Color,rough:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.albedo_color=col;m.roughness=rough;m.cull_mode=BaseMaterial3D.CULL_DISABLED;return m

func _mk_glow(col:Color,emit:Color,energy:float)->StandardMaterial3D:
	var m:=_mk_std(col,0.35);m.emission_enabled=true;m.emission=emit;m.emission_energy_multiplier=energy;return m

func _build_sky_audio()->void:
	_audio_sfx=AudioStreamPlayer.new();_audio_sfx.name="SkyExpansionSFX";add_child(_audio_sfx)

func _ensure_awaken_wav()->void:
	if _snd_awaken!=null:return
	var rate:=22050;var dur:=0.72;var count:=int(dur*float(rate))
	var pcm:=PackedByteArray();pcm.resize(count*2)
	var freqs:=[523.25,659.25,783.99,987.77,1174.66]
	for i in range(count):
		var t:=float(i)/float(rate);var env:=sin(PI*minf(1.0,t/0.03))*exp(-t*3.1)
		var sig:=0.0
		for k in range(freqs.size()):
			var on:=t-float(k)*0.05
			if on>=0.0:sig+=sin(TAU*float(freqs[k])*on)*exp(-on*2.6)*0.22
		pcm.encode_s16(i*2,clampi(int(sig*env*22000.0),-32767,32767))
	_snd_awaken=AudioStreamWAV.new();_snd_awaken.mix_rate=rate;_snd_awaken.format=AudioStreamWAV.FORMAT_16_BITS;_snd_awaken.data=pcm

func _play_awaken_chime()->void:
	_ensure_awaken_wav()
	if is_instance_valid(_audio_sfx) and _snd_awaken!=null:
		_audio_sfx.stream=_snd_awaken;_audio_sfx.volume_db=-3.0;_audio_sfx.play()

func _load()->void:
	var file:=FileAccess.open(SAVE,FileAccess.READ)
	if file==null:return
	var data:Variant=JSON.parse_string(file.get_as_text())
	if data is Dictionary and data.get("recorded") is Dictionary:
		for row in ISLANDS:
			for i in range(3):
				var id:=str(row.id)+str(i)
				if data.recorded.get(id,false)==true:recorded[id]=true

func _load_bridges()->void:
	var file:=FileAccess.open(BRIDGE_SAVE,FileAccess.READ)
	if file==null:return
	var data:Variant=JSON.parse_string(file.get_as_text())
	if data is Dictionary and data.get("awakened") is Dictionary:
		for k in data.awakened.keys():
			if data.awakened[k]==true:_bridge_awakened[str(k)]=true

func _save_bridges()->void:
	var file:=FileAccess.open(BRIDGE_SAVE+".tmp",FileAccess.WRITE)
	if file==null:return
	file.store_string(JSON.stringify({"version":1,"awakened":_bridge_awakened}));file.flush()
	var ok:=file.get_error()==OK;file.close()
	if ok:DirAccess.rename_absolute(BRIDGE_SAVE+".tmp",BRIDGE_SAVE)
