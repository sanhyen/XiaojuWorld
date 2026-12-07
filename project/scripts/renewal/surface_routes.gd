extends Node3D
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")
## Shared source of visible routes, solid support and traversal queries.
const MeshLib=preload("res://scripts/renewal/mesh_lib.gd")
const SiteClear=preload("res://scripts/renewal/site_clear.gd")
var layer:Node
var _clean_cooldown:float=0.25
var paths:Array[Dictionary]=[]
var repairs:Array[Dictionary]=[]
var _builder:RefCounted
var _body:Node3D
var _support_blocks:Dictionary={}
var _mesh:Node3D
var _mats:Dictionary={}
var open_areas:Array[Dictionary]=[]
var _junction_paths:Array=[]
var _building:=false
var _current_path:=-1
var _current_segment:=-1
var _junction_index:Dictionary={}
var _sample_index:Dictionary={}
var _defer_commit:=true
var _drawing_path:=false
var _extra_boxes:Array[Dictionary]=[]
var cloud_guards:Array[Dictionary]=[]

func setup(owner_layer:Node)->void:
	layer=owner_layer
	_builder=MeshLib.new()
	_body=Node3D.new();_body.name="RouteSupports";add_child(_body)
	for pair in [["cloud",Color("#cad8ce")],["wood",Color("#aa8862")],["edge",Color("#4f685f")],["stone",Color("#acaa96")],["light",Color("#9cddd0")]]:
		var mat:=StandardMaterial3D.new();mat.albedo_color=pair[1];mat.roughness=.86
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		if pair[0]=="light":mat.emission_enabled=true;mat.emission=pair[1];mat.emission_energy_multiplier=.28
		_mats[pair[0]]=mat
	var cloud:=ShaderMaterial.new();cloud.shader=load("res://scripts/renewal/cloud_path.gdshader");_mats["cloud"]=cloud
	for pair in [["jade",Color("#d9e5d5")],["gold",Color("#c7b780")]]:
		var mat:=StandardMaterial3D.new();mat.albedo_color=pair[1];mat.roughness=.64
		_mats[pair[0]]=mat
	var ward:=ShaderMaterial.new();ward.shader=load("res://scripts/renewal/cloud_guard.gdshader");_mats["ward"]=ward
	# Existing authored decks: continuous support instead of individual plank gaps.
	var bay:Dictionary=layer.world.get("spec").bay_layout
	# Legacy deck coordinates are relative to sea level, as in WorldLayout.vector().
	var sea_offset := Vector3.UP * float(bay.sea_y)
	for deck in bay.get("decks",[]):
		if deck is Array and deck.size()>=3:
			var a := _v(deck[0]) + sea_offset
			var b := _v(deck[1]) + sea_offset
			add_path(PackedVector3Array([a,b]),float(deck[2]),"legacy","原有栈道",false,false)
	for area in bay.get("deck_areas",[]):
		var x0:float=area[0];var z0:float=area[1];var x1:float=area[2];var z1:float=area[3];var y:float=float(area[4])+sea_offset.y
		if x1-x0<1.0 or z1-z0<1.0:continue
		if _in_bazaar_land(Vector3((x0+x1)*.5, y, (z0+z1)*.5)):continue
		_box_support(Vector3((x0+x1)*.5,y-.23,(z0+z1)*.5),Vector3(x1-x0,.46,z1-z0))
		paths.append({"points":PackedVector3Array([Vector3(x0,y,(z0+z1)*.5),Vector3(x1,y,(z0+z1)*.5)]),"width":z1-z0,"kind":"legacy","label":"原有露台"})
	commit()

func _in_bazaar_land(p:Vector3)->bool:
	return p.x>=-216.0 and p.x<=136.0 and p.z>=155.0 and p.z<=326.0

func _v(value:Variant)->Vector3:
	return value if value is Vector3 else Vector3(value[0],value[1],value[2])

func _box_support(p:Vector3,size:Vector3,frame:Basis=Basis.IDENTITY)->void:
	var cs:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size;cs.shape=shape
	_support_body(p).add_child(cs);cs.transform=Transform3D(frame,p)
	cs.set_meta("route",str(paths[_current_path].label) if _drawing_path and _current_path>=0 else "platform")
	cs.set_meta("segment",_current_segment)
	cs.set_meta("path_id",_current_path if _drawing_path else -1)

func _support_body(at:Vector3)->StaticBody3D:
	var key:=Vector2i(floori(at.x/72.0),floori(at.z/72.0))
	if not _support_blocks.has(key):
		var body:=StaticBody3D.new();body.name="Supports_%d_%d"%[key.x,key.y]
		_body.add_child(body);_support_blocks[key]=body
	return _support_blocks[key]

func box(key:String,p:Vector3,size:Vector3,solid:bool=false)->void:
	if not _drawing_path and not _building:_extra_boxes.append({"key":key,"p":p,"size":size,"solid":solid})
	if _defer_commit and not _building:return
	_builder.begin(key);_builder.box(Transform3D(Basis.IDENTITY,p),size)
	if solid:_box_support(p,size)

func beam(key:String,a:Vector3,b:Vector3,width:float)->void:
	_builder.begin(key);_builder.beam(a,b,width)

func add_path(points:PackedVector3Array,width:float,kind:String,label:String,visible:bool=true,rails:bool=true)->void:
	if kind=="legacy" and points.size()>=2 and _in_bazaar_land((points[0]+points[points.size()-1])*.5):
		return
	paths.append({"points":points,"width":width,"kind":kind,"label":label,"visible":visible,"rails":rails,"id":paths.size()})
	_sample_index.clear()
	# Rail openings depend on every route. Build geometry and collisions once
	# finalize() has indexed them, instead of discarding a provisional build.
	if _defer_commit and not _building:return
	_current_path=paths.size()-1
	_drawing_path=true
	var along_distance:=0.0
	var next_post:=[0.0,0.0]
	for i in range(points.size()-1):
		_current_segment=i
		var a:=points[i];var b:=points[i+1]
		var dir:=Vector3(b.x-a.x,0,b.z-a.z).normalized()
		if dir.length_squared()<.01:continue
		var side:=dir.cross(Vector3.UP)*width*.5
		var previous:=points[maxi(0,i-1)];var next:=points[mini(points.size()-1,i+2)]
		var tangent_a:=Vector3(b.x-previous.x,0,b.z-previous.z).normalized()
		var tangent_b:=Vector3(next.x-a.x,0,next.z-a.z).normalized()
		var side_a:=tangent_a.cross(Vector3.UP)*width*.5
		var side_b:=tangent_b.cross(Vector3.UP)*width*.5
		var top:=PackedVector3Array([a-side_a,a+side_a,b-side_b,b+side_b])
		# A narrow continuous spine closes numerical ray/contact seams on the
		# shared diagonal without changing the visible walking surface.
		var along:=(b-a).normalized()
		var across:=Vector3.UP.cross(along).normalized()
		_box_support((a+b)*.5+Vector3.DOWN*.10,Vector3(.40,.20,a.distance_to(b)+.02),Basis(across,along.cross(across),along))
		# A curved ramp's four top corners are not coplanar. Extrude the same two
		# triangles used by the renderer; one quad hull could choose another diagonal.
		for face in [PackedVector3Array([top[0],top[2],top[3]]),PackedVector3Array([top[0],top[3],top[1]])]:
			var hull:PackedVector3Array=face.duplicate()
			for v in face:hull.append(v+Vector3.DOWN*.42)
			var shape:=ConvexPolygonShape3D.new();shape.points=hull
			var cs:=CollisionShape3D.new();cs.shape=shape;_support_body((a+b)*.5).add_child(cs)
			cs.set_meta("route",label);cs.set_meta("segment",i);cs.set_meta("path_id",_current_path)
		if not visible:continue
		var key:="wood" if kind=="wood" else "cloud" if kind=="cloud" else "stone"
		_builder.begin(key)
		_builder.add_quad(a-side_a,b-side_b,b+side_b,a+side_a)
		for sign_value in [-1,1]:
			_builder.begin("edge")
			_builder.add_quad(a+side_a*sign_value,b+side_b*sign_value,b+side_b*sign_value+Vector3.DOWN*.42,a+side_a*sign_value+Vector3.DOWN*.42)
		if kind=="wood":
			var count:=maxi(1,ceili(a.distance_to(b)/.7))
			for j in range(count):
				var p:=a.lerp(b,float(j)/count)+Vector3.UP*.012
				beam("edge",p-side,p+side,.028)
			for j in range(1,maxi(1,ceili(a.distance_to(b)/10))):
				var p:=a.lerp(b,float(j)/maxi(2,ceili(a.distance_to(b)/10)))
				for sign_value in [-1,1]:
					beam("edge",p+side*sign_value,p+side*sign_value*.3+Vector3.DOWN*3.0,.22)
		if rails:
			for sign_value in [-1,1]:
				var ra:Vector3=a+side_a*sign_value+Vector3.UP*.52
				var rb:Vector3=b+side_b*sign_value+Vector3.UP*.52
				var rail_dir:Vector3=(rb-ra).normalized()
				var right:=Vector3.UP.cross(rail_dir).normalized()
				var steps:=maxi(1,ceili(ra.distance_to(rb)/.5))
				var start:=-1
				for k in range(steps+1):
					var blocked:=k==steps or _junction(ra.lerp(rb,(float(k)+.5)/steps))
					if not blocked and start<0:start=k
					if blocked and start>=0:
						var u:=ra.lerp(rb,float(start)/steps);var v:=ra.lerp(rb,float(k)/steps)
						if kind=="cloud":
							cloud_guards.append({"a":u,"b":v,"outside":(side_a+side_b).normalized()*sign_value,"label":label})
							_box_support((u+v)*.5+Vector3.UP*.15,Vector3(.16,1.34,u.distance_to(v)),Basis(right,rail_dir.cross(right),rail_dir))
							beam("jade",u+Vector3.UP*.74,v+Vector3.UP*.74,.11)
							beam("gold",u+Vector3.UP*.81,v+Vector3.UP*.81,.035)
							beam("jade",u-Vector3.UP*.37,v-Vector3.UP*.37,.12)
							_cloud_guard_face(u-Vector3.UP*.32,v-Vector3.UP*.32,along_distance+float(start)/steps*a.distance_to(b))
						else:
							_box_support((u+v)*.5,Vector3(.16,1.04,u.distance_to(v)),Basis(right,rail_dir.cross(right),rail_dir))
							beam("edge",u+Vector3.UP*.46,v+Vector3.UP*.46,.12)
						start=-1
				var side_index:=0 if sign_value==-1 else 1
				while next_post[side_index]<=along_distance+a.distance_to(b):
					var fraction:float=(next_post[side_index]-along_distance)/maxf(.001,a.distance_to(b))
					var p:Vector3=ra.lerp(rb,clampf(fraction,0,1))
					if not _junction(p):
						if kind=="cloud":
							box("jade",p+Vector3.UP*.10,Vector3(.18,1.24,.18))
							box("jade",p-Vector3.UP*.44,Vector3(.31,.16,.31))
							box("gold",p+Vector3.UP*.78,Vector3(.29,.08,.29))
							box("light",p+Vector3.UP*.88,Vector3(.19,.14,.19))
						else:
							box("edge",p,Vector3(.15,1.04,.15))
							if int(next_post[side_index]/4)%4==0:box("light",p+Vector3.UP*.56,Vector3(.23,.13,.23))
					next_post[side_index]+=4.0
		along_distance+=a.distance_to(b)
	for i in range(1,points.size()-1):
		var direction:=Vector3(points[i+1].x-points[i-1].x,0,points[i+1].z-points[i-1].z).normalized()
		if direction.length_squared()>.01:
			_box_support(points[i]+Vector3.DOWN*.09,Vector3(width,.2,.14),Basis.looking_at(-direction,Vector3.UP))
	_drawing_path=false;commit()

func _cloud_guard_face(a:Vector3,b:Vector3,along:float)->void:
	if _builder.dry_run:return
	_builder.begin("ward")
	var st:SurfaceTool=_builder._st()
	var points:PackedVector3Array=PackedVector3Array([a,b,b+Vector3.UP*1.05,a+Vector3.UP*1.05])
	var coords:PackedVector2Array=PackedVector2Array([Vector2(along,0),Vector2(along+a.distance_to(b),0),Vector2(along+a.distance_to(b),1),Vector2(along,1)])
	var normal:Vector3=(b-a).cross(Vector3.UP).normalized()
	for index in [0,2,1,0,3,2]:
		st.set_normal(normal);st.set_uv(coords[index]);st.add_vertex(points[index])

const ROUTE_ART_CACHE := "res://data/renewal/route_art_cache_v11.res"
const ROUTE_ART_VER := 1

var _active_art_key := ""

func _compute_pre_mesh_key() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([ROUTE_ART_VER, _junction_paths, _extra_boxes, open_areas]))
	return digest.finish().hex_encode().substr(0, 24)

func commit()->void:
	if _building or _defer_commit:return
	if _builder.dry_run:return
	if _builder.groups.is_empty():return
	if _mesh==null:
		_mesh=Node3D.new();_mesh.name="ConnectedRouteArt";add_child(_mesh)
	var mesh:Mesh=_builder.build(_mats)
	for child in _mesh.get_children():_mesh.remove_child(child);child.queue_free()
	var SpatialMesh = preload("res://scripts/renewal/spatial_mesh.gd")
	var pieces: Array = SpatialMesh.partition(mesh)
	if not _active_art_key.is_empty() and (OS.get_cmdline_user_args().has("--bake-spatial-art") or OS.get_cmdline_user_args().has("--rectify-bake")):
		SpatialMesh.save_packed_cache(mesh, pieces, ROUTE_ART_CACHE, _active_art_key)
	for i in range(pieces.size()):
		var m := pieces[i] as ArrayMesh
		var source_surfaces: PackedInt32Array = m.get_meta("source_surfaces_v3", PackedInt32Array())
		for surface in range(source_surfaces.size()):
			m.surface_set_material(surface, mesh.surface_get_material(source_surfaces[surface]))
		var node := MeshInstance3D.new(); node.name = "RouteArt" + str(i); node.mesh = m
		_mesh.add_child(node)

func _junction(p:Vector3)->bool:
	for area in open_areas:
		var d:Vector3=p-area.p
		if absf(d.y-.52)<.4 and Vector2(d.x/area.r.x,d.z/area.r.y).length()<.97:return true
	for row in _junction_index.get(Vector2i(floori(p.x/32),floori(p.z/32)),[]):
		# Adjacent segments of this same curve are one continuous road, not
		# junction mouths. Opening their rails left gaps along curved spans.
		if row.path==_current_path:continue
		var a:=Vector2(row.a.x,row.a.z);var b:=Vector2(row.b.x,row.b.z)
		var near:=Geometry2D.get_closest_point_to_segment(Vector2(p.x,p.z),a,b)
		if near.distance_to(Vector2(p.x,p.z))>float(row.width)*.5+.28:continue
		var t:=a.distance_to(near)/maxf(.001,a.distance_to(b))
		if absf(p.y-.52-lerpf(row.a.y,row.b.y,t))<.45:return true
	return false

func finalize()->void:
	_junction_paths=paths.duplicate(true)
	_junction_index=_make_index(_junction_paths)
	var old_body:=_body;remove_child(old_body);old_body.queue_free()
	_support_blocks.clear()
	cloud_guards.clear()
	_body=Node3D.new();_body.name="RouteSupports";add_child(_body)
	_builder=MeshLib.new();paths.clear();_building=true
	_active_art_key = _compute_pre_mesh_key()
	var bake_art := OS.get_cmdline_user_args().has("--bake-spatial-art") or OS.get_cmdline_user_args().has("--rectify-bake")
	var art_cached := false
	if not bake_art:
		if _mesh == null:
			_mesh = Node3D.new(); _mesh.name = "ConnectedRouteArt"; add_child(_mesh)
		for child in _mesh.get_children(): _mesh.remove_child(child); child.queue_free()
		art_cached = preload("res://scripts/renewal/spatial_mesh.gd").try_install_packed_cache(_mesh, "RouteArt", ROUTE_ART_CACHE, _active_art_key, _mats, null, 920.0, true)
	_builder.dry_run = art_cached
	for row in _junction_paths:add_path(row.points,row.width,row.kind,row.label,row.get("visible",false),row.get("rails",false))
	for row in _extra_boxes:box(row.key,row.p,row.size,row.solid)
	_building=false;_defer_commit=false
	if not art_cached:
		commit()
	_sample_index=_make_index(paths)
	_cloud_edges()
	clean_forest_island()

func _cloud_edges()->void:
	var blocks:Dictionary={}
	for row in paths:
		if row.kind!="cloud":continue
		var line:PackedVector3Array=row.points
		var distance:=0.0;var next_puff:=0.0
		for i in range(line.size()-1):
			var dir:=(line[i+1]-line[i]).normalized();var side:=dir.cross(Vector3.UP).normalized()
			var length:=line[i].distance_to(line[i+1])
			while next_puff<distance+length:
				var p:=line[i].lerp(line[i+1],(next_puff-distance)/maxf(.001,length))
				var on_island:=false
				for area in open_areas:
					var d:Vector3=p-area.p
					if absf(d.y)<.5 and Vector2(d.x/area.r.x,d.z/area.r.y).length()<.94:on_island=true;break
				if not on_island:
					var block:=Vector2i(floori(p.x/72),floori(p.z/72))
					if not blocks.has(block):blocks[block]=[]
					blocks[block].append(p+side*(1.7+sin(next_puff)*.3)+Vector3.DOWN*.8)
					blocks[block].append(p-side*(1.7+cos(next_puff)*.3)+Vector3.DOWN*.8)
				next_puff+=4.0
			distance+=length
	var puff:=SphereMesh.new();puff.radial_segments=8;puff.rings=4;puff.radius=1;puff.height=1.2
	var material:=StandardMaterial3D.new();material.albedo_color=Color("#becfc5");material.roughness=1
	for block in blocks:
		var positions:Array=blocks[block]
		var origin:=Vector3((block.x+.5)*72,0,(block.y+.5)*72)
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=puff
		batch.instance_count=positions.size()
		for i in range(positions.size()):
			batch.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3(2.5,1,2.0)),positions[i]-origin))
		var node:=MultiMeshInstance3D.new()
		node.name="CloudEdge_%d_%d"%[block.x,block.y]
		node.position=origin
		node.multimesh=batch
		node.material_override=material
		node.visibility_range_end=620
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

func sample(p:Vector3,padding:float=.4)->Dictionary:
	if _sample_index.is_empty():_sample_index=_make_index(paths)
	var at:=Vector2(p.x,p.z)
	for row in _sample_index.get(Vector2i(floori(p.x/32),floori(p.z/32)),[]):
		var a:Vector3=row.a;var b:Vector3=row.b
		var a2:=Vector2(a.x,a.z);var b2:=Vector2(b.x,b.z)
		var near:=Geometry2D.get_closest_point_to_segment(at,a2,b2)
		if near.distance_to(at)>float(row.width)*.5+padding:continue
		var t:=a2.distance_to(near)/maxf(.001,a2.distance_to(b2))
		var height:=lerpf(a.y,b.y,t)
		if absf(p.y-height)<12.0:return {"height":height,"kind":row.kind,"label":row.label}
	return {}

func _make_index(rows:Array)->Dictionary:
	var index:Dictionary={}
	for ri in range(rows.size()):
		var row:Dictionary=rows[ri];var line:PackedVector3Array=row.points
		for i in range(line.size()-1):
			var rect:=Rect2(Vector2(line[i].x,line[i].z),Vector2.ZERO).expand(Vector2(line[i+1].x,line[i+1].z)).grow(float(row.width)*.5+5)
			var part:Dictionary={"path":ri,"segment":i,"a":line[i],"b":line[i+1],"width":row.width,"kind":row.kind,"label":row.label}
			for x in range(floori(rect.position.x/32),floori(rect.end.x/32)+1):
				for z in range(floori(rect.position.y/32),floori(rect.end.y/32)+1):
					var key:=Vector2i(x,z)
					if not index.has(key):index[key]=[]
					index[key].append(part)
	return index

func contains(p:Vector3)->bool:
	return not sample(p).is_empty()

func _process(delta:float)->void:
	_clean_cooldown-=delta
	if _clean_cooldown<=0.0:
		_clean_cooldown=0.08
		var span := FrameBudget.begin_span()
		clean_forest_island(null, span + FrameBudget.remaining_usec(650, "forest_clear"))
		FrameBudget.end_span(span, "forest_clear")

## 返回所有已构建表面/林冠/云径路线，供 RealityCleaner 与门禁复用。
func get_corridor_segments()->Array[Dictionary]:
	var out:Array[Dictionary]=[]
	for row in paths:
		var k:String=str(row.get("kind",""))
		var lbl:String=str(row.get("label",""))
		out.append({
			"points":row.get("points",PackedVector3Array()),
			"width":float(row.get("width",2.4)),
			"kind":k,
			"label":lbl,
			"elevated":(k in ["cloud","wood"]) or lbl.contains("林冠") or lbl.contains("栈道"),
		})
	return out

func _to_v3(v:Variant)->Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size()>=3:
		var a:Array=v
		return Vector3(float(a[0]),float(a[1]),float(a[2]))
	return Vector3.ZERO

func _collect_forest_corridors()->Array[Dictionary]:
	var segs:Array[Dictionary]=[]
	for row in paths:
		var pts:PackedVector3Array=row.get("points",PackedVector3Array())
		if pts.size()<2:
			continue
		var hw:float=maxf(1.1,float(row.get("width",2.4))*0.5)
		for i in range(pts.size()-1):
			var a:Vector3=pts[i]
			var b:Vector3=pts[i+1]
			if maxf(a.x,b.x)<-130.0 or minf(a.x,b.x)>18.0 or maxf(a.z,b.z)<425.0 or minf(a.z,b.z)>565.0:
				continue
			segs.append({"a2":Vector2(a.x,a.z),"b2":Vector2(b.x,b.z),"ay":a.y,"by":b.y,"hw":hw,"authored_y":true})
	if layer!=null and layer.get("world")!=null:
		var world_node:Node=layer.get("world")
		var spec:Variant=world_node.get("spec")
		var bay:Variant=spec.get("bay_layout") if spec!=null else null
		if bay is Dictionary:
			for r in (bay as Dictionary).get("roads",[]):
				if not (r is Dictionary):
					continue
				var rd:Dictionary=r
				var rpts:Array=rd.get("points",rd.get("pts",[]))
				if rpts.size()<2:
					continue
				var hw:float=maxf(1.0,float(rd.get("width",2.6))*0.5)
				var is_bridge:bool=bool(rd.get("bridge",false))
				for i in range(rpts.size()-1):
					var a:Vector3=_to_v3(rpts[i])
					var b:Vector3=_to_v3(rpts[i+1])
					if maxf(a.x,b.x)<-130.0 or minf(a.x,b.x)>18.0 or maxf(a.z,b.z)<425.0 or minf(a.z,b.z)>565.0:
						continue
					segs.append({"a2":Vector2(a.x,a.z),"b2":Vector2(b.x,b.z),"ay":a.y,"by":b.y,"hw":hw,"authored_y":is_bridge})
	return segs

func _is_forest_rock(col:Color,sz:Vector3)->bool:
	if SiteClear.is_balustrade_or_sign_piece(col,sz) or SiteClear.is_lantern_glow_color(col):
		return false
	# 森林岛浮岩/池畔岩石（包括 4e5a4e 苔岩、b9ad86/9b8155 浮水桩块及中性灰岩）
	if maxf(sz.x,sz.z)<0.22 or maxf(sz.x,sz.z)>3.2 or sz.y>2.4 or sz.y<0.12:
		return false
	var hex_match:bool=(absf(col.r-0.306)<0.08 and absf(col.g-0.353)<0.08 and absf(col.b-0.306)<0.08)
	var stone_gray:bool=(absf(col.r-col.g)<0.09 and absf(col.g-col.b)<0.12 and col.r>=0.28 and col.r<=0.78)
	var pond_prop:bool=(absf(col.r-0.725)<0.09 and absf(col.g-0.678)<0.09 and absf(col.b-0.525)<0.09)
	return hex_match or stone_gray or pond_prop

func _forest_ground_y(space_state:PhysicsDirectSpaceState3D,wp:Vector3)->float:
	var gh:float=float(layer.world.call("height_at",wp.x,wp.z)) if (layer!=null and layer.get("world")!=null) else 0.0
	if space_state!=null:
		var q:=PhysicsRayQueryParameters3D.create(Vector3(wp.x,wp.y+0.15,wp.z),Vector3(wp.x,wp.y-6.0,wp.z))
		q.collide_with_areas=false
		q.collide_with_bodies=true
		var hit:Dictionary=space_state.intersect_ray(q)
		if not hit.is_empty():
			var hp:Vector3=hit["position"]
			if hp.y<=wp.y+0.20:
				return hp.y
	return gh

## 清理第二岛（森林岛）林冠栈道与地面环路穿模树冠/树干，并清除或落地池塘/海湾悬空岩石。
func clean_forest_island(target_cell: Node = null, deadline: int = 0) -> int:
	if layer==null or layer.get("stream")==null:
		return 0
	var stream:Node=layer.get("stream")
	var cells:Array[Node]=[]
	if target_cell!=null:
		cells.append(target_cell)
	else:
		for cpath in ["Cell_-1_4","Cell_-1_5","Cell_0_4","Cell_0_5","DistantWorld/Far_-1_4","DistantWorld/Far_-1_5"]:
			var c:Node=stream.get_node_or_null(cpath)
			if c!=null:
				cells.append(c)
	if cells.is_empty():
		return 0
	var changed_count := 0
	for cell in cells:
		if deadline > 0 and Time.get_ticks_usec() >= deadline:
			break
		var phase := "b4" if cell.has_meta("b4_cell_done") else ("b3" if cell.has_meta("b3_cell_done") else "raw")
		if str(cell.get_meta("surface_forest_clean_tag", "")) == phase:
			continue
		var state: Dictionary = cell.get_meta("surface_forest_clean_work", {})
		if state.get("phase", "") != phase:
			var previous_crowns: Array[Vector2] = state.get("stripped", [] as Array[Vector2])
			state = {"phase": phase, "next": 0, "stripped": previous_crowns,
				"meshes": cell.find_children("*", "MultiMeshInstance3D", true, false)}
			cell.set_meta("surface_forest_clean_work", state)
		var meshes: Array = state.meshes
		var stripped_crowns: Array[Vector2] = state.stripped
		var segs := _collect_forest_corridors()
		var space_state := get_world_3d().direct_space_state if is_inside_tree() else null
		var cursor: int = state.next
		while cursor < meshes.size():
			if deadline > 0 and Time.get_ticks_usec() >= deadline:
				state.next = cursor
				return changed_count
			var mesh: Variant = meshes[cursor]
			cursor += 1
			if is_instance_valid(mesh):
				changed_count += _clean_forest_batch(mesh, segs, space_state, stripped_crowns)
		if not stripped_crowns.is_empty():
			changed_count += SiteClear.strip_trunks_near_points(cell, stripped_crowns, 1.30)
		cell.set_meta("surface_forest_clean_tag", phase)
		cell.remove_meta("surface_forest_clean_work")
	return changed_count


func _clean_forest_batch(mmi: MultiMeshInstance3D, segs: Array[Dictionary], space_state: PhysicsDirectSpaceState3D, stripped_crowns: Array[Vector2]) -> int:
	var world_node: Node = layer.get("world")
	if mmi==null or mmi.multimesh==null or mmi.multimesh.mesh==null or mmi.multimesh.instance_count==0:
		return 0
	var node_name:String=str(mmi.name)
	if SiteClear.is_b3_non_foliage_name(node_name):
		return 0
	var mm:MultiMesh=mmi.multimesh
	var buf:PackedFloat32Array=SiteClear.get_valid_buffer(mm)
	var gxf:Transform3D=mmi.global_transform
	var gxf_inv:Transform3D=gxf.affine_inverse()
	var msz:Vector3=mm.mesh.get_aabb().size
	var keep:=PackedInt32Array()
	var xf_overrides:Dictionary={}
	var changed_count := 0
	for i in range(mm.instance_count):
		var lxf:Transform3D=SiteClear.get_instance_xf(mm,buf,i)
		var wxf:Transform3D=gxf*lxf
		var wp:Vector3=wxf.origin
		if wp.x<-124.0 or wp.x>12.0 or wp.z<428.0 or wp.z>560.0:
			keep.append(i)
			continue
		var sc:=Vector3(wxf.basis.x.length(),wxf.basis.y.length(),wxf.basis.z.length())
		var sz:=Vector3(msz.x*sc.x,msz.y*sc.y,msz.z*sc.z)
		var col:Color=SiteClear.get_instance_col(mm,buf,i)
		if SiteClear.is_lantern_glow_color(col) or SiteClear.is_balustrade_or_sign_piece(col,sz):
			keep.append(i)
			continue
		# 保护道路/桥面自身横向铺板或护栏墙段
		if sz.y<=0.15 and maxf(sz.x,sz.z)>=1.3:
			keep.append(i)
			continue
		var bot:float=wp.y-sz.y*0.5
		var top:float=wp.y+sz.y*0.5
		var is_veg:bool=SiteClear.is_vegetation_instance(node_name,col,sz)
		var is_trunk:bool=SiteClear.is_bark_color(col) and sz.y>=0.35 and maxf(sz.x,sz.z)<=1.35
		var is_rock:bool=_is_forest_rock(col,sz)
		var gh:float=float(world_node.call("height_at",wp.x,wp.z)) if world_node!=null else 0.0
		# 1. 海湾/池塘悬空石块与无基座水中木桩帽
		if gh<-2.15 and bot-gh>0.25 and wp.y<-0.45 and maxf(sz.x,sz.z)<=1.2 and (is_rock or SiteClear.is_bark_color(col)):
			if sample(wp,1.2).is_empty():
				changed_count+=1
				continue
		if is_rock and not is_trunk:
			var gy:float=_forest_ground_y(space_state,wp)
			var gap:float=bot-gy
			if gap>0.14:
				if gy<=-2.55 or gap>1.6:
					changed_count+=1
					continue
				var seated_wp:=Vector3(wp.x,gy+sz.y*0.42,wp.z)
				xf_overrides[i]=gxf_inv*Transform3D(wxf.basis,seated_wp)
				changed_count+=1
				keep.append(i)
				continue
		# 2. 森林岛道路与林冠栈道走廊植被/树干/碎石清障
		if (is_veg or is_trunk or is_rock) and not segs.is_empty():
			var p2:=Vector2(wp.x,wp.z)
			var hit_road:bool=false
			for seg in segs:
				var a2:Vector2=seg["a2"]
				var b2:Vector2=seg["b2"]
				var near:Vector2=Geometry2D.get_closest_point_to_segment(p2,a2,b2)
				var hw:float=float(seg["hw"])
				if p2.distance_to(near)<=hw+0.65:
					var ry:float=0.0
					if bool(seg["authored_y"]):
						var t:float=clampf(a2.distance_to(near)/maxf(0.001,a2.distance_to(b2)),0.0,1.0)
						ry=lerpf(float(seg["ay"]),float(seg["by"]),t)
					elif world_node!=null:
						ry=float(world_node.call("height_at",near.x,near.y))
					if top>=ry-0.15 and bot<=ry+3.2:
						hit_road=true
						break
			if hit_road:
				if is_veg and sz.y>=0.35:
					stripped_crowns.append(p2)
				changed_count+=1
				continue
		keep.append(i)
	if changed_count > 0:
		SiteClear.apply_mmi_edits(mmi,keep,xf_overrides)
	return changed_count
