extends Node3D
## River surface, bed and terrain subtraction share one indexed channel model.
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")
const SiteClear = preload("res://scripts/renewal/site_clear.gd")
const SOFT_BUDGET_USEC := 900

var layer:Node
var channels:Array[Dictionary]=[]
var _buckets:Dictionary={}
var depth:=.726
var player_height:=1.65
var patched_meshes:=0
var patched_shapes:=0
var stream_terrain_cache_skips := 0
var _seen:Dictionary={}
var _queue:Array[WeakRef]=[]
var _boat_seen:Dictionary={}
var bed_faces:=PackedVector3Array()
var grid_samples:=0
const GRID:=.8
const BUCKET:=32.0
const BANK:=8.0
const CACHE="res://scripts/renewal/rebuild/assets/river_patches/"
const STREAM_TERRAIN_RESULTS := CACHE + "stream_terrain_unchanged_v11.json"

static func expanded_river_width(rid: String, orig_w: float) -> float:
	match rid:
		"navigation":
			return maxf(orig_w * 1.72, 15.0)
		"east":
			return maxf(orig_w * 1.45, 14.5)
		"garden_fall":
			return maxf(orig_w * 2.0, 10.5)
		"landscape150_cloud_stream":
			return maxf(orig_w * 2.0, 13.0)
		"landscape150_cherry_stream":
			return maxf(orig_w * 2.0, 14.5)
		"landscape150_azure_gorge":
			return maxf(orig_w * 1.25, 12.5)
	return maxf(orig_w * 1.4, 11.0)
var _baking:=false
var _stream_clip_signature := ""
var _stream_terrain_unchanged := {}
var _stream_sizes: Dictionary[String, int] = {}
var _stream_bake_errors := 0
var _height_cache:Dictionary={}
var envelopes_cleaned:=0
var nature:RefCounted
var _nature_pending:Dictionary={}
var _boat_scan_elapsed:=0.5
var _river_cells:Dictionary={}
var _bed_cells:Dictionary={}
var _bed_bits := PackedByteArray()
var _bed_min_x := 0
var _bed_min_z := 0
var _bed_w := 0
var _bed_h := 0
var _bed_support: Node3D = null
var _pending_bed_cols: Array = []
var _far_rivers_loaded := false
var _bed_mat_cached: ShaderMaterial = null
var _water_mat_cached: ShaderMaterial = null
var _bed_tile_count := 0
var _water_tile_count := 0
var _proc_usec_total:=0
var _proc_count:=0
var _trace_perf := false

func setup(owner_layer:Node)->void:
	layer=owner_layer
	_baking=OS.get_cmdline_user_args().has("--rectify-bake")
	_trace_perf = OS.get_cmdline_user_args().has("--trace-rivers")
	if _baking:DirAccess.make_dir_recursive_absolute(CACHE)
	for node in layer.player.find_children("*","CollisionShape3D",true,false):
		if node.shape is CapsuleShape3D:player_height=node.shape.height
	depth=maxf(2.65, player_height*1.60)
	var rivers:Array=layer.world.get("spec").bay_layout.get("rivers",[])
	for ri in range(rivers.size()):
		var river:Dictionary=rivers[ri]
		var rid := str(river.get("id", ""))
		var w_exp := expanded_river_width(rid, float(river.get("width", 6.0)))
		var points:Array=river.points
		for i in range(points.size()-1):
			var a:=Vector3(points[i][0],points[i][1],points[i][2]);var b:=Vector3(points[i+1][0],points[i+1][1],points[i+1][2])
			var half:float=w_exp*.5
			var dir:=Vector2(b.x-a.x,b.z-a.z).normalized()
			# The profile uses distance to a segment, hence rounded end caps.
			# Cut the same footprint, with a small conservative outer margin.
			var radius:float=(half+BANK)/cos(PI/24.0)+.025
			var polygon:=PackedVector2Array()
			for endpoint in [0,1]:
				var center:=Vector2(a.x,a.z) if endpoint==0 else Vector2(b.x,b.z)
				var angle:float=dir.angle()+(PI*.5 if endpoint==0 else -PI*.5)
				for j in range(13):polygon.append(center+Vector2.from_angle(angle+PI*float(j)/12.0)*radius)
			var rect:=Rect2(polygon[0],Vector2.ZERO)
			for p in polygon:rect=rect.expand(p)
			var seg_hd:float=maxf(.1,Vector2(b.x-a.x,b.z-a.z).length())
			var seg_steep:bool=absf(b.y-a.y)/seg_hd>.75
			var row:Dictionary={"a":a,"b":b,"half":half,"polygon":polygon,"rect":rect,"river":ri,"key":str(river.id)+"_"+str(ri),"steep":seg_steep}
			var index:=channels.size();channels.append(row)
			for x in range(floori(rect.position.x/BUCKET),ceili(rect.end.x/BUCKET)+1):
				for z in range(floori(rect.position.y/BUCKET),ceili(rect.end.y/BUCKET)+1):
					var key:=Vector2i(x,z)
					if not _buckets.has(key):_buckets[key]=[]
					_buckets[key].append(index)
			var padded:=rect.grow(4.0)
			for x in range(floori(padded.position.x/96),floori(padded.end.x/96)+1):
				for z in range(floori(padded.position.y/96),floori(padded.end.y/96)+1):
					_river_cells[Vector2i(x,z)]=true
	_load_stream_terrain_results()
	_grade_channels()
	_build_bed()
	_mask_ocean()
	nature=preload("res://scripts/renewal/river_nature.gd").new();nature.rivers=self
	var st:Node=layer.get("stream")
	var far_r:Node=st.get_node_or_null("DistantWorld") if st!=null else null
	var clean_far:bool=far_r!=null and bool(far_r.get_meta("precleaned_v25",false))
	if st!=null:
		for ch in st.get_children():
			var cnm:=String(ch.name)
			if cnm.begins_with("Cell_"):
				_queue_nature(ch)
				if not bool(ch.get_meta("precleaned_v25",false)):
					_scan_cell_for_consider(ch)
	if far_r!=null and not clean_far:
		for ck in _river_cells.keys():
			var fnode:Node=far_r.get_node_or_null("Far_%d_%d"%[ck.x,ck.y])
			if fnode!=null:
				_queue_nature(fnode)
				_scan_cell_for_consider(fnode)
	_install_boat_adapter()
	var aw:Node=st.get_node_or_null("AlwaysVisibleWaterAndRoads") if st!=null else null
	var old:Node3D=(aw.get_node_or_null("BayConnectedRivers") if aw!=null else layer.world.find_child("BayConnectedRivers",true,false)) as Node3D
	if old!=null:old.hide()
	var foam:Node3D=(aw.get_node_or_null("Landscape150RiverFoam") if aw!=null else layer.world.find_child("Landscape150RiverFoam",true,false)) as Node3D
	if foam!=null:foam.hide()
	var disp:Variant=layer.get("stream_dispatcher") if layer!=null else null
	if disp!=null and disp.has_method("register_handler"):
		disp.call("register_handler",1,"shallow_rivers",Callable(self,"_on_dispatch_cell"),Callable(),Rect2i(),true,false,false)
	else:
		get_tree().node_added.connect(_node_added)
	print("SHALLOW_RIVERS river_lines=",rivers.size()," segments=",channels.size()," max_depth=",depth," grid=",grid_samples)

func _scan_cell_for_consider(root_n:Node)->void:
	var stack:Array[Node]=[root_n]
	while not stack.is_empty():
		var cur:Node=stack.pop_back()
		if cur is MeshInstance3D or cur is CollisionShape3D:
			_consider(cur)
		for ch in cur.get_children():
			stack.append(ch)

func ensure_boat_adapter()->void:
	var boat:Node=layer.player.get("boat_controller") if layer!=null and layer.player!=null else null
	if is_instance_valid(boat) and boat.get("renewal_river_owner") == null:
		_install_boat_adapter()

func _indices(p:Vector2)->Array:
	return _buckets.get(Vector2i(floori(p.x/BUCKET),floori(p.y/BUCKET)),[])

func _grade_channels()->void:
	var ws_path: String = CACHE + "water_samples_v11.res"
	if not _baking and ResourceLoader.exists(ws_path):
		var ws_res := ResourceLoader.load(ws_path)
		if ws_res != null and ws_res.has_meta("water_samples_v11"):
			var saved: Variant = ws_res.get_meta("water_samples_v11")
			if saved is Array and (saved as Array).size() == channels.size():
				for ci in range(channels.size()):
					channels[ci]["water_samples"] = (saved as Array)[ci]
				return
	for row in channels:
		var a:Vector3=row.a;var b:Vector3=row.b
		var dir:=Vector3(b.x-a.x,0,b.z-a.z).normalized();var side:=Vector3(dir.z,0,-dir.x)
		var count:=maxi(2,ceili(a.distance_to(b)/3.0));var heights:=PackedFloat32Array()
		for i in range(count+1):
			var p:=a.lerp(b,float(i)/count)
			var probe_off:float=float(row.half)+2.5
			var left:=p+side*probe_off;var right:=p-side*probe_off
			var bank_low:float=minf(_terrain_height(Vector2(left.x,left.z)),_terrain_height(Vector2(right.x,right.z)))
			heights.append(maxf(-2.4, clampf(bank_low + 0.04, p.y - 0.34, p.y + 0.14)))
		var smooth:=heights.duplicate()
		for i in range(heights.size()):
			var total:=0.0;var weight:=0.0
			for j in range(-2,3):
				var w:=3-absi(j);total+=heights[clampi(i+j,0,heights.size()-1)]*w;weight+=w
			smooth[i]=total/weight
		row["water_samples"]=smooth
	# Incident segments share one water level at their common authored endpoint.
	var junctions:Dictionary={}
	for row in channels:
		for endpoint in [0,1]:
			var p:Vector3=row.a if endpoint==0 else row.b
			var key:=Vector2(snappedf(p.x,.01),snappedf(p.z,.01))
			if not junctions.has(key):junctions[key]=[]
			junctions[key].append({"row":row,"index":0 if endpoint==0 else row.water_samples.size()-1})
	for entries in junctions.values():
		var total:=0.0
		for entry in entries:total+=entry.row.water_samples[entry.index]
		for entry in entries:
			var values:PackedFloat32Array=entry.row.water_samples
			values[entry.index]=total/entries.size();entry.row.water_samples=values
	var out_arr: Array = []
	for row in channels:
		out_arr.append(row["water_samples"])
	var save_res := Resource.new()
	save_res.set_meta("water_samples_v11", out_arr)
	ResourceSaver.save(save_res, ws_path, ResourceSaver.FLAG_COMPRESS)

func _terrain_height(at:Vector2)->float:
	var key:=Vector2(snappedf(at.x,.01),snappedf(at.y,.01))
	if not _height_cache.has(key):_height_cache[key]=float(layer.world.call("height_at",at.x,at.y))
	return _height_cache[key]

func _water(row:Dictionary,t:float)->float:
	var values:PackedFloat32Array=row.water_samples
	var sample:=clampf(t,0,1)*(values.size()-1);var index:=mini(floori(sample),values.size()-2)
	return lerpf(values[index],values[index+1],sample-index)

func _bank_water(row:Dictionary,t:float)->float:
	var w:float=_water(row,t)
	if not bool(row.get("steep",false)):
		return w
	var w0:float=_water(row,0.0)
	var w1:float=_water(row,1.0)
	var span:float=absf(w0-w1)
	var sgn:float=-1.0 if w1<w0 else 1.0
	var gentle:float=minf(1.8,span*.16)
	var upper_lip:float=w0+sgn*gentle
	var lower_lip:float=w1-sgn*gentle
	if t<=.42:
		return lerpf(w0,upper_lip,t/.42)
	if t>=.64:
		return lerpf(lower_lip,w1,(t-.64)/.36)
	return lerpf(upper_lip,lower_lip,smoothstep(.42,.64,t))

func profile(at:Vector2,bank:bool=true,terrain_height:bool=true)->Dictionary:
	var result:Dictionary={};var best:=INF
	var water_total:=0.0;var water_weight:=0.0
	var closest_edge:=INF;var deepest:=0.0
	var bank_samples:Array=[]
	for index in _indices(at):
		var row:Dictionary=channels[index]
		var a:Vector3=row.a;var b:Vector3=row.b
		var a2:=Vector2(a.x,a.z);var b2:=Vector2(b.x,b.z)
		var near:=Geometry2D.get_closest_point_to_segment(at,a2,b2)
		var distance:=at.distance_to(near)
		if distance>float(row.half)+(BANK if bank else 0):continue
		var t:=a2.distance_to(near)/maxf(.001,a2.distance_to(b2))
		var water:=_water(row,t)
		# Nearest normalized centre line defines confluences; stable index breaks ties.
		var score:=distance/float(row.half)
		var weight:=exp(-score*score*4.0)
		water_total+=water*weight;water_weight+=weight
		var u:=clampf(distance/float(row.half),0,1)
		var local_depth:=depth*(1.0-smoothstep(.32,.98,u))
		deepest=maxf(deepest,local_depth)
		var edge:float=distance-float(row.half)
		closest_edge=minf(closest_edge,edge)
		if bank and edge>0.0:
			bank_samples.append({"edge":edge,"score":score,"bw":_bank_water(row,t)})
		if score>=best:continue
		best=score
		var flow:Vector2=(b2-a2).normalized()
		if _water(row,minf(1,t+.01))>_water(row,maxf(0,t-.01))+.001:flow=-flow
		result={"water":water,"depth":local_depth,"distance":distance,"half":row.half,"river":row.river,"flow":flow}
	if not result.is_empty():
		var level:float=water_total/water_weight if water_weight>0 else float(result.water)
		result.water=level;result.depth=deepest;result.bank_distance=closest_edge
		result.bed=level-deepest
		if closest_edge>0:
			var b_total:=0.0;var b_weight:=0.0
			for bs in bank_samples:
				var be:float=float(bs["edge"])
				if be<=closest_edge+1.2:
					var bs_sc:float=float(bs["score"])
					var bw_w:float=exp(-bs_sc*bs_sc*8.0)
					b_total+=float(bs["bw"])*bw_w;b_weight+=bw_w
			var b_level:float=b_total/b_weight if b_weight>0.0 else level
			var target:float=_terrain_height(at) if terrain_height else b_level+.06
			if target>=b_level:
				var shelf:float=2.4
				var max_shelf_y:float=minf(target,b_level+shelf*.40)
				if closest_edge<=shelf:
					result.bed=lerpf(b_level,max_shelf_y,closest_edge/shelf)
				else:
					var u_up:float=clampf((closest_edge-shelf)/maxf(.1,BANK-shelf),0.0,1.0)
					result.bed=lerpf(max_shelf_y,target,smoothstep(0.0,1.0,u_up))
			else:
				var rim:float=2.6
				if closest_edge<=rim:
					result.bed=lerpf(b_level,b_level+.06,closest_edge/rim)
				else:
					var u_out:float=clampf((closest_edge-rim)/maxf(.1,BANK-rim),0.0,1.0)
					result.bed=lerpf(b_level+.06,target,smoothstep(0.0,1.0,u_out))
	return result

func contains(p:Vector3)->bool:
	var gx := floori(p.x/GRID)
	var gz := floori(p.z/GRID)
	if _bed_w > 0:
		var lx := gx - _bed_min_x
		var lz := gz - _bed_min_z
		if lx < 0 or lz < 0 or lx >= _bed_w or lz >= _bed_h:
			return false
		var bidx := lz * _bed_w + lx
		if (_bed_bits[bidx >> 3] & (1 << (bidx & 7))) == 0:
			return false
	elif not _bed_cells.has(Vector2i(gx, gz)):
		return false
	var row:=profile(Vector2(p.x,p.z))
	if not row.is_empty():return p.y<maxf(float(row.water)+4,float(row.bed)+3) and p.y>float(row.bed)-3
	# The visible replacement includes a terrain overlap collar outside the
	# analytic channel. Keep its walking/jump owner until that collar ends.
	var ground:=_terrain_height(Vector2(p.x,p.z))
	return p.y> -3.7 and p.y>ground-1 and p.y<ground+3

func river_shore(p:CharacterBody3D)->Vector3:
	# The original shore search uses the old deep-channel terrain. Query the
	# replacement bank, with actual capsule clearance, before native docking.
	var origin:=p.global_position
	var space:=p.get_world_3d().direct_space_state
	for radius in range(3,25):
		for direction in range(16):
			var angle:=TAU*float(direction)/16.0
			var at:=Vector2(origin.x,origin.z)+Vector2(cos(angle),sin(angle))*radius
			var bank:=profile(at)
			if bank.is_empty() or float(bank.bank_distance)<.5:continue
			var expected:float=bank.bed
			if expected<float(bank.water)+.03:continue
			var q:=PhysicsRayQueryParameters3D.create(Vector3(at.x,expected+.5,at.y),Vector3(at.x,expected-.3,at.y),1,[p.get_rid()])
			var hit:=space.intersect_ray(q)
			if hit.is_empty() or hit.normal.y<.7:continue
			var landing:Vector3=hit.position
			if layer.safety._valid_safe(landing):return landing+Vector3.UP*.06
	return Vector3.INF

func _load_fast(path: String) -> Resource:
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		var r := ResourceLoader.load_threaded_get(path)
		if r != null:
			return r
	return ResourceLoader.load(path)

func _install_packed_tiles(pack_path: String, prefix: String, override_mat: Material, vis_range: float, start_idx: int = 0) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	var pack := _load_fast(pack_path)
	if pack == null or not pack.has_meta("chunks_v11"):
		return nodes
	var meshes_v: Variant = pack.get_meta("chunks_v11")
	if not (meshes_v is Array):
		return nodes
	var meshes := meshes_v as Array
	for i in range(meshes.size()):
		var m := meshes[i] as Mesh
		if m == null:
			continue
		var node := MeshInstance3D.new()
		node.name = prefix + str(start_idx + i)
		node.mesh = m
		node.material_override = override_mat
		if vis_range > 0.0:
			node.visibility_range_end = vis_range
			node.visibility_range_end_margin = minf(60.0, vis_range * 0.08)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		nodes.append(node)
	return nodes

func _build_bed()->void:
	var meta_path := CACHE + "bed_cells_meta_v11.res"
	var has_split := ResourceLoader.exists(CACHE + "bed_chunks_near_v11.res") and ResourceLoader.exists(CACHE + "water_chunks_near_v11.res")
	var has_chunks := has_split or (ResourceLoader.exists(CACHE + "bed_chunks_pack_v11.res") and ResourceLoader.exists(CACHE + "water_chunks_pack_v11.res")) or (FileAccess.file_exists(CACHE + "bed_chunks_union_v11.json") and FileAccess.file_exists(CACHE + "water_chunks_v11.json"))
	if not _baking and ResourceLoader.exists(meta_path) and has_chunks:
		var mres := _load_fast(meta_path)
		if mres != null and mres.has_meta("bed_bits_v11"):
			grid_samples = int(mres.get_meta("grid_samples", 0))
			_bed_bits = mres.get_meta("bed_bits_v11")
			_bed_min_x = int(mres.get_meta("bed_min_x", 0))
			_bed_min_z = int(mres.get_meta("bed_min_z", 0))
			_bed_w = int(mres.get_meta("bed_w", 0))
			_bed_h = int(mres.get_meta("bed_h", 0))
			_install_bed(null, null)
			return
		if mres != null and mres.has_meta("bed_cells_v11"):
			grid_samples = int(mres.get_meta("grid_samples", 0))
			var pre_cells: PackedInt32Array = mres.get_meta("bed_cells_v11")
			var pci := 0
			while pci + 1 < pre_cells.size():
				_bed_cells[Vector2i(pre_cells[pci], pre_cells[pci + 1])] = true
				pci += 2
			_install_bed(null, null)
			return
	if not _baking and ResourceLoader.exists(CACHE+"bed_v11.res") and ResourceLoader.exists(CACHE+"water_v11.res"):
		var cached:Mesh=load(CACHE+"bed_v11.res")
		grid_samples=cached.get_meta("grid_samples",0)
		_install_bed(cached,load(CACHE+"water_v11.res"))
		return
	var cells:Dictionary={}
	for row in channels:
		var rect:Rect2=row.rect
		for x in range(floori(rect.position.x/GRID)-1,ceili(rect.end.x/GRID)+1):
			for z in range(floori(rect.position.y/GRID)-1,ceili(rect.end.y/GRID)+1):
				var at:=Vector2((x+.5)*GRID,(z+.5)*GRID)
				if not profile(at,true,false).is_empty():cells[Vector2i(x,z)]=true
	# Overlap the cut terrain by two grid cells. A centre-only raster leaves
	# triangular cracks where the cut boundary crosses the outermost cells.
	var boundary:Array=[]
	for cell in cells:
		for off in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			if not cells.has(cell+off):boundary.append(cell);break
	for cell in boundary:
		for x in range(-2,3):
			for z in range(-2,3):cells[cell+Vector2i(x,z)]=true
	var bed:=SurfaceTool.new();bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water:=SurfaceTool.new();water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertex_cache:Dictionary={}
	for cell in cells:
		var points:Array[Vector3]=[];var data:Array[Dictionary]=[]
		for off in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
			var at:=Vector2((cell.x+off.x)*GRID,(cell.y+off.y)*GRID)
			var grid_key:=Vector2i(cell.x+int(off.x),cell.y+int(off.y))
			if not vertex_cache.has(grid_key):vertex_cache[grid_key]=profile(at)
			var row:Dictionary=vertex_cache[grid_key]
			if row.is_empty():
				row={"bed":float(layer.world.call("height_at",at.x,at.y))-.018,"water":0.0,"depth":-1.0,"flow":Vector2.RIGHT,"distance":1000.0,"half":1.0}
			points.append(Vector3(at.x,float(row.bed)-.018,at.y));data.append(row)
		for index in [0,2,1,0,3,2]:
			var p:=points[index]
			bed.set_uv(Vector2(p.x,p.z));bed.set_color(Color(.66,.63,.49));bed.add_vertex(p);bed_faces.append(p)
		var center:=profile(Vector2((cell.x+.5)*GRID,(cell.y+.5)*GRID),false)
		if center.is_empty():continue
		for index in [0,2,1,0,3,2]:
			var p:=points[index];var row:Dictionary=data[index]
			p.y=float(center.water) if row.depth<0 else float(row.water)
			water.set_uv(Vector2(p.x,p.z));water.set_uv2(row.flow)
			water.set_color(Color(clampf(float(row.depth)/depth,0,1),float(row.river) if row.has("river") else 0,0,clampf(float(row.depth)/.13,0,1)))
			water.add_vertex(p)
	grid_samples=cells.size()
	bed.generate_normals();bed.index();water.generate_normals();water.index()
	var bed_mesh:=bed.commit();var water_mesh:=water.commit()
	bed_mesh.set_meta("grid_samples",grid_samples)
	if _baking:
		ResourceSaver.save(bed_mesh,CACHE+"bed_v11.res");ResourceSaver.save(water_mesh,CACHE+"water_v11.res")
	_install_bed(bed_mesh,water_mesh)

func _install_bed(bed_mesh:Mesh,water_mesh:Mesh)->void:
	if bed_mesh != null:
		if not _baking and ResourceLoader.exists(CACHE+"bed_tinted_union_v11.res"):
			bed_mesh=load(CACHE+"bed_tinted_union_v11.res")
		else:
			var tinted:=ArrayMesh.new()
			for surface in range(bed_mesh.get_surface_count()):
				var arrays:=bed_mesh.surface_get_arrays(surface)
				var colors:=PackedColorArray()
				for vertex in arrays[Mesh.ARRAY_VERTEX]:
					var row:=profile(Vector2(vertex.x,vertex.z),true,false)
					colors.append(Color(clampf(float(row.depth)/depth,0,1),clampf(float(row.bank_distance)/BANK,0,1),0,1) if not row.is_empty() else Color(0,1,0,1))
				arrays[Mesh.ARRAY_COLOR]=colors;tinted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			var faces_bake := tinted.get_faces()
			var cell_arr := PackedInt32Array()
			var cell_seen := {}
			for i in range(0, faces_bake.size(), 3):
				var center: Vector3 = (faces_bake[i] + faces_bake[i + 1] + faces_bake[i + 2]) / 3.0
				var ck := Vector2i(floori(center.x / GRID), floori(center.z / GRID))
				if not cell_seen.has(ck):
					cell_seen[ck] = true
					cell_arr.append(ck.x)
					cell_arr.append(ck.y)
			tinted.set_meta("grid_samples",grid_samples)
			tinted.set_meta("bed_cells_v11", cell_arr)
			bed_mesh=tinted
			if _baking:ResourceSaver.save(bed_mesh,CACHE+"bed_tinted_union_v11.res")

		if not _baking and bed_mesh.has_meta("bed_cells_v11"):
			var pre_cells: PackedInt32Array = bed_mesh.get_meta("bed_cells_v11")
			var pci := 0
			while pci + 1 < pre_cells.size():
				_bed_cells[Vector2i(pre_cells[pci], pre_cells[pci + 1])] = true
				pci += 2
		else:
			bed_faces=bed_mesh.get_faces()
			for i in range(0,bed_faces.size(),3):
				var center:Vector3=(bed_faces[i]+bed_faces[i+1]+bed_faces[i+2])/3.0
				_bed_cells[Vector2i(floori(center.x/GRID),floori(center.z/GRID))]=true

	var bed_mat:=ShaderMaterial.new();bed_mat.shader=load("res://scripts/renewal/river_bed.gdshader")
	_bed_mat_cached = bed_mat
	var water_mat:=ShaderMaterial.new();water_mat.shader=load("res://scripts/renewal/river_water.gdshader")
	_water_mat_cached = water_mat
	var use_split := not _baking and ResourceLoader.exists(CACHE + "bed_chunks_near_v11.res") and ResourceLoader.exists(CACHE + "water_chunks_near_v11.res") and ResourceLoader.exists(CACHE + "bed_colliders_near_v11.res")
	_far_rivers_loaded = not use_split
	var bed_tiles: Array[MeshInstance3D] = []
	if use_split:
		bed_tiles = _install_packed_tiles(CACHE + "bed_chunks_near_v11.res", "ShallowRiverBed", bed_mat, 760.0, 0)
		_bed_tile_count = bed_tiles.size()
		var wt := _install_packed_tiles(CACHE + "water_chunks_near_v11.res", "ShallowRiverWater", water_mat, 820.0, 0)
		_water_tile_count = wt.size()
	else:
		if not _baking and ResourceLoader.exists(CACHE + "bed_chunks_pack_v11.res"):
			bed_tiles = _install_packed_tiles(CACHE + "bed_chunks_pack_v11.res", "ShallowRiverBed", bed_mat, 760.0, 0)
		else:
			bed_tiles = preload("res://scripts/renewal/spatial_mesh.gd").install(self,bed_mesh,"ShallowRiverBed",bed_mat,CACHE+"bed_chunks_union_v11",760.0,false)
		_bed_tile_count = bed_tiles.size()
		if not _baking and ResourceLoader.exists(CACHE + "water_chunks_pack_v11.res"):
			var wt := _install_packed_tiles(CACHE + "water_chunks_pack_v11.res", "ShallowRiverWater", water_mat, 820.0, 0)
			_water_tile_count = wt.size()
		else:
			var wt2 := preload("res://scripts/renewal/spatial_mesh.gd").install(self,water_mesh,"ShallowRiverWater",water_mat,CACHE+"water_chunks_v11",820.0,false)
			for node in wt2:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_water_tile_count = wt2.size()
	var support:=Node3D.new();support.name="ShallowRiverBedSupport";add_child(support)
	_bed_support = support
	var col_path := CACHE + ("bed_colliders_near_v11.res" if use_split else "bed_colliders_v11.res")
	var cached_cols: Array = []
	if not _baking and ResourceLoader.exists(col_path):
		var col_res := _load_fast(col_path)
		if col_res != null and col_res.has_meta("shapes"):
			var sh_v: Variant = col_res.get_meta("shapes")
			if sh_v is Array and (sh_v as Array).size() == bed_tiles.size():
				cached_cols = sh_v as Array
	if not cached_cols.is_empty():
		var focus_xz := Vector2(289.0, 248.0)
		if layer != null and layer.player != null:
			var pp: Vector3 = layer.player.global_position
			focus_xz = Vector2(pp.x, pp.z)
		for ti in range(bed_tiles.size()):
			var sh := cached_cols[ti] as ConcavePolygonShape3D
			if use_split:
				var body:=StaticBody3D.new();support.add_child(body)
				var cs:=CollisionShape3D.new();cs.shape=sh;body.add_child(cs)
			else:
				var aabb := bed_tiles[ti].mesh.get_aabb() if bed_tiles[ti].mesh != null else AABB()
				var ctr := aabb.get_center()
				if Vector2(ctr.x - focus_xz.x, ctr.z - focus_xz.y).length() <= 320.0:
					var body:=StaticBody3D.new();support.add_child(body)
					var cs:=CollisionShape3D.new();cs.shape=sh;body.add_child(cs)
				else:
					_pending_bed_cols.append(sh)
	else:
		var built_shapes: Array = []
		for tile in bed_tiles:
			var body:=StaticBody3D.new();support.add_child(body)
			var shape:=ConcavePolygonShape3D.new()
			shape.set_faces(tile.mesh.get_faces())
			shape.backface_collision=true
			var cs:=CollisionShape3D.new();cs.shape=shape;body.add_child(cs)
			built_shapes.append(shape)
		if _baking:
			var col_res := Resource.new()
			col_res.set_meta("shapes", built_shapes)
			ResourceSaver.save(col_res, col_path)

func _mask_ocean()->void:
	var texture:Texture2D
	if not _baking and ResourceLoader.exists(CACHE+"sea_mask_v11.res"):
		texture=load(CACHE+"sea_mask_v11.res")
	else:
		var img:=Image.create(2048,2048,false,Image.FORMAT_L8);img.fill(Color.BLACK)
		for row in channels:
			var rect:Rect2=row.rect
			var lo:Vector2=(rect.position-Vector2(-640,-720))/Vector2(1280,1440)*2048
			var hi:Vector2=(rect.end-Vector2(-640,-720))/Vector2(1280,1440)*2048
			for x in range(maxi(0,floori(lo.x)),mini(2048,ceili(hi.x)+1)):
				for z in range(maxi(0,floori(lo.y)),mini(2048,ceili(hi.y)+1)):
					var p:=Vector2(-640+(x+.5)/2048.0*1280,-720+(z+.5)/2048.0*1440)
					var a:Vector3=row.a;var b:Vector3=row.b
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p,Vector2(a.x,a.z),Vector2(b.x,b.z)))<float(row.half)+.45:img.set_pixel(x,z,Color.WHITE)
		texture=ImageTexture.create_from_image(img)
		if _baking:ResourceSaver.save(texture,CACHE+"sea_mask_v11.res")
	var code:="uniform sampler2D renewal_river_mask : filter_linear, repeat_disable;\n"
	for name_text in ["BackgroundOcean","CoastalWaterContinuity130"]:
		var node:MeshInstance3D=layer.world.find_child(name_text,true,false)
		if node==null:continue
		if preload("res://scripts/renewal/river_ocean.gd").apply(self,node,_baking):continue
		var original:ShaderMaterial=node.get_active_material(0)
		if original==null:continue
		var material:ShaderMaterial=original.duplicate(true)
		var shader:=Shader.new()
		shader.code=original.shader.code.replace("void fragment()",code+"\nvoid fragment()")
		shader.code=shader.code.replace("void fragment() {","void fragment() {\n vec2 renewal_uv=(world_position.xz-vec2(-640.0,-720.0))/vec2(1280.0,1440.0);\n if(all(greaterThanEqual(renewal_uv,vec2(0.0))) && all(lessThanEqual(renewal_uv,vec2(1.0))) && texture(renewal_river_mask,renewal_uv).r>0.5){discard;}\n")
		material.shader=shader;material.set_shader_parameter("renewal_river_mask",texture);node.material_override=material

func _on_dispatch_cell(cell:Node,info:Dictionary)->void:
	if not is_instance_valid(cell) or not cell.is_inside_tree():return
	if bool(cell.get_meta("river_cut_baked_v25", false)):return
	var par := cell.get_parent()
	if par != null and bool(par.get_meta("river_cut_baked_v25", false)):return
	for node in cell.find_children("*","MeshInstance3D",true,false):
		if _terrain(node):_queue.append(weakref(node))
	for node in cell.find_children("*","CollisionShape3D",true,false):
		if _terrain(node):_queue.append(weakref(node))
	if not bool(info.get("is_roofs",false)):
		_queue_nature(cell)

func _node_added(node:Node)->void:
	if not (node is Node3D):return
	if node is MeshInstance3D or node is CollisionShape3D:
		if node.is_inside_tree() and _terrain(node):
			_queue.append(weakref(node))
		return
	if node.get_class()=="Node3D":
		var nm:=str(node.name)
		if nm.begins_with("Cell_") or nm.begins_with("Far_"):_queue_nature(node)

func _queue_nature(node:Node)->void:
	if nature==null:return
	if nature.relevant(node):_nature_pending[node.get_instance_id()]={"ref":weakref(node),"frame":Engine.get_process_frames()+3}

func load_far_packs() -> bool:
	if _far_rivers_loaded:
		return false
	_far_rivers_loaded = true
	if ResourceLoader.exists(CACHE + "bed_chunks_far_v11.res"):
		var fb := _install_packed_tiles(CACHE + "bed_chunks_far_v11.res", "ShallowRiverBed", _bed_mat_cached, 760.0, _bed_tile_count)
		_bed_tile_count += fb.size()
	if ResourceLoader.exists(CACHE + "water_chunks_far_v11.res"):
		var fw := _install_packed_tiles(CACHE + "water_chunks_far_v11.res", "ShallowRiverWater", _water_mat_cached, 820.0, _water_tile_count)
		_water_tile_count += fw.size()
	if _bed_support != null and ResourceLoader.exists(CACHE + "bed_colliders_far_v11.res"):
		var fc_res := ResourceLoader.load(CACHE + "bed_colliders_far_v11.res")
		if fc_res != null and fc_res.has_meta("shapes"):
			var shs: Variant = fc_res.get_meta("shapes")
			if shs is Array:
				for sh in (shs as Array):
					var body := StaticBody3D.new()
					_bed_support.add_child(body)
					var cs := CollisionShape3D.new()
					cs.shape = sh as ConcavePolygonShape3D
					body.add_child(cs)
	var b2: Variant = layer.get("batch2_restyle") if layer != null else null
	if b2 is Node and is_instance_valid(b2) and b2.has_method("restyle_water_late"):
		b2.call("restyle_water_late")
	return true


func flush_all_colliders() -> void:
	if not _far_rivers_loaded:
		load_far_packs()
	if _bed_support == null or _pending_bed_cols.is_empty():
		return
	for sh in _pending_bed_cols:
		var body := StaticBody3D.new()
		_bed_support.add_child(body)
		var cs := CollisionShape3D.new()
		cs.shape = sh as ConcavePolygonShape3D
		body.add_child(cs)
	_pending_bed_cols.clear()

func _process(delta:float)->void:
	if not _pending_bed_cols.is_empty() and _bed_support != null:
		var moving := false
		if layer != null and layer.player != null:
			var pv: Vector3 = (layer.player as CharacterBody3D).velocity
			moving = (pv.x * pv.x + pv.z * pv.z) > 0.25
		if not moving:
			var n_attach := mini(4, _pending_bed_cols.size())
			for _i in range(n_attach):
				var sh := _pending_bed_cols.pop_back() as ConcavePolygonShape3D
				var body := StaticBody3D.new()
				_bed_support.add_child(body)
				var cs := CollisionShape3D.new()
				cs.shape = sh
				body.add_child(cs)
	var t0:=FrameBudget.begin_span()
	var budget:=FrameBudget.remaining_usec(SOFT_BUDGET_USEC,"rivers")
	var deadline:=t0+budget
	var count:=0
	while not _queue.is_empty() and budget>=FrameBudget.MIN_STEP_USEC:
		if count>0 and Time.get_ticks_usec()>=deadline:break
		var ref:WeakRef=_queue.pop_front()
		var node:Node=ref.get_ref()
		if is_instance_valid(node):_consider(node)
		count+=1
	_boat_scan_elapsed+=delta
	if _boat_scan_elapsed>=.5 and budget>=FrameBudget.MIN_STEP_USEC and Time.get_ticks_usec()<deadline:
		_boat_scan_elapsed=0.0
		_adapt_boats(true)
	if not _nature_pending.is_empty() and budget>=FrameBudget.MIN_STEP_USEC and Time.get_ticks_usec()+250<deadline:
		for key in _nature_pending.keys():
			var row:Dictionary=_nature_pending[key]
			if Engine.get_process_frames()<int(row.frame):continue
			_nature_pending.erase(key)
			var cell:Node3D=row.ref.get_ref()
			if is_instance_valid(cell):nature.adapt(cell)
			break
	var elapsed:=FrameBudget.end_span(t0,"rivers")
	if _trace_perf:
		_proc_usec_total+=elapsed
		_proc_count+=1
		if _proc_count%600==0:
			print("RIVER_PERF avg_usec=%d total_msec=%d queue=%d nature=%d"%[_proc_usec_total/_proc_count,_proc_usec_total/1000,_queue.size(),_nature_pending.size()])

func flush_pending()->void:
	while not _queue.is_empty():
		var ref:WeakRef=_queue.pop_front()
		var node:Node=ref.get_ref()
		if is_instance_valid(node):_consider(node)

func flush_near_budgeted(center:Vector3,radius:float,max_usec:int=2000)->bool:
	var t0:=FrameBudget.begin_span()
	var budget:=mini(max_usec,FrameBudget.remaining_usec(max_usec,"rivers"))
	if budget<FrameBudget.MIN_STEP_USEC:
		FrameBudget.end_span(t0,"rivers")
		return not _queue.is_empty()
	var deadline:=t0+budget
	var r2:=(radius+140.0)*(radius+140.0)
	var deferred:Array[WeakRef]=[]
	var count:=0
	while not _queue.is_empty():
		if count>0 and Time.get_ticks_usec()>=deadline:break
		var ref:WeakRef=_queue.pop_front()
		var node:Node=ref.get_ref()
		if not is_instance_valid(node):continue
		if node is Node3D:
			var gp:=(node as Node3D).global_position
			var dx:=gp.x-center.x;var dz:=gp.z-center.z
			if dx*dx+dz*dz>r2:
				deferred.append(ref)
				continue
		_consider(node)
		count+=1
	for d in deferred:_queue.push_back(d)
	if not _nature_pending.is_empty() and Time.get_ticks_usec()<deadline:
		for key in _nature_pending.keys():
			var row:Dictionary=_nature_pending[key]
			var cell:Node3D=row.ref.get_ref()
			if cell==null or not is_instance_valid(cell):
				_nature_pending.erase(key);continue
			var dx:=cell.global_position.x-center.x;var dz:=cell.global_position.z-center.z
			if dx*dx+dz*dz<=r2:
				_nature_pending.erase(key)
				if nature!=null:nature.adapt(cell)
				if Time.get_ticks_usec()>=deadline:break
	FrameBudget.end_span(t0,"rivers")
	return not _queue.is_empty()

func _terrain(node:Node)->bool:
	var nm:=str(node.name)
	var p:=node.get_parent()
	var pn:=str(p.name) if p!=null else ""
	var gp:=p.get_parent() if p!=null else null
	var gpn:=str(gp.name) if gp!=null else ""
	if not (nm.begins_with("TerrainPartition110_") or nm.begins_with("TerrainStrata_") or nm.begins_with("FarStrata_") \
			or pn.begins_with("TerrainStrata_") or pn.begins_with("FarStrata_") or pn=="Terrain" or gpn=="Terrain"):
		return false
	var name_text:=str(node.get_path())
	if not ("TerrainPartition110_" in name_text or "TerrainStrata_" in name_text or "FarStrata_" in name_text or "/Terrain/" in name_text):return false
	for prefix in ["/Cell_","/Far_"]:
		var cell_start:=name_text.find(prefix)
		if cell_start>=0:
			var cell_end:=name_text.find("/",cell_start+1)
			if cell_end>=0:
				var coordinates:=name_text.substr(cell_start+prefix.length(),cell_end-cell_start-prefix.length()).split("_")
				if coordinates.size()==2 and coordinates[0].is_valid_int() and coordinates[1].is_valid_int():
					return _river_cells.has(Vector2i(int(coordinates[0]),int(coordinates[1])))
	return true

func _node_cache_scope(node:Node)->String:
	var parts:Array[String]=[]
	var cur:Node=node
	var depth_count:=0
	while cur!=null and depth_count<5:
		var nm:=str(cur.name)
		parts.append(nm)
		if nm.begins_with("Cell_") or nm.begins_with("Far_"):
			break
		cur=cur.get_parent()
		depth_count+=1
	parts.reverse()
	return "/".join(parts)

func _consider(node:Node)->void:
	if not node.is_inside_tree() or _seen.has(node.get_instance_id()) or not _terrain(node):return
	_seen[node.get_instance_id()]=true
	var resource:Resource=node.mesh if node is MeshInstance3D else node.shape
	if resource==null:
		_seen.erase(node.get_instance_id())
		return
	var orig_rp:=str(resource.resource_path)
	if orig_rp.is_empty():
		orig_rp=str(resource.get_meta("_orig_resource_path",node.get_meta("_orig_resource_path","")))
	var is_plaza_patched:bool=bool(node.get_meta("_plaza_patched",false))
	var scope:=_node_cache_scope(node)
	var identity:String=("river_mesh_v11|" if node is MeshInstance3D else "river_v11|")+orig_rp+"|"+scope+"|"+str(node.global_transform)
	var signature := identity.sha256_text()
	var source_size := _stream_resource_size(orig_rp) if (not is_plaza_patched and (_baking or _stream_terrain_unchanged.has(signature))) else -1
	if not _baking and not is_plaza_patched and source_size > 0 and int(_stream_terrain_unchanged.get(signature, -1)) == source_size:
		stream_terrain_cache_skips += 1
		return
	var cache_path := CACHE + signature + ".res"
	if not _baking and not is_plaza_patched and ResourceLoader.exists(cache_path):
		if node is MeshInstance3D:
			var replacement:Mesh=load(cache_path)
			if replacement!=null and (bool(replacement.get_meta("river_fully_clipped",false)) or replacement.get_surface_count()==0):
				node.mesh=replacement
				node.material_override=null
				node.visible=false
				patched_meshes+=1
				return
			var materials:Array[Material]=[]
			if replacement.get_surface_count()==node.mesh.get_surface_count():
				for i in range(node.mesh.get_surface_count()):materials.append(node.get_active_material(i))
			node.mesh=replacement
			node.material_override=null
			for i in range(node.mesh.get_surface_count()):
				var material:Material=materials[i] if i<materials.size() else node.mesh.surface_get_material(i)
				node.set_surface_override_material(i,material)
			patched_meshes+=1
		else:
			var loaded_shape:Shape3D=load(cache_path)
			if loaded_shape is ConcavePolygonShape3D:
				(loaded_shape as ConcavePolygonShape3D).backface_collision=true
			node.shape=loaded_shape;patched_shapes+=1
		return
	if node is MeshInstance3D and _overlaps(node.global_transform * node.get_aabb()):
		var before := patched_meshes
		var detail := FrameBudget.begin_detail()
		_patch_mesh(node)
		FrameBudget.end_detail(detail, "rivers/rebuild_mesh")
		if patched_meshes > before:
			if _baking and not is_plaza_patched:
				_save_stream_patch(node.mesh, cache_path)
			return
	elif node is CollisionShape3D and node.shape is ConcavePolygonShape3D:
		var detail := FrameBudget.begin_detail()
		var faces:PackedVector3Array=node.shape.get_faces()
		var out:=PackedVector3Array()
		for i in range(0,faces.size(),3):
			var tri:PackedVector3Array=PackedVector3Array([node.global_transform*faces[i],node.global_transform*faces[i+1],node.global_transform*faces[i+2]])
			for poly in _subtract(tri):
				for j in range(1,poly.size()-1):
					for p in [poly[0],poly[j],poly[j+1]]:out.append(node.global_transform.affine_inverse()*p)
		FrameBudget.end_detail(detail, "rivers/rebuild_collider")
		if out!=faces:
			var shape:=ConcavePolygonShape3D.new();shape.set_faces(out);shape.backface_collision=true
			if not orig_rp.is_empty():shape.set_meta("_orig_resource_path",orig_rp)
			node.shape=shape;patched_shapes+=1
			if _baking and not is_plaza_patched:
				_save_stream_patch(shape, cache_path)
			return
	if _baking and not is_plaza_patched and source_size > 0:
		_stream_terrain_unchanged[signature] = source_size


func _load_stream_terrain_results() -> void:
	var polygons: Array = []
	for row in channels:
		polygons.append(row.polygon)
	_stream_clip_signature = var_to_bytes(polygons).hex_encode().sha256_text()
	if not FileAccess.file_exists(STREAM_TERRAIN_RESULTS):
		return
	var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(STREAM_TERRAIN_RESULTS))
	if catalog is Dictionary and catalog.get("clip_signature") == _stream_clip_signature and catalog.get("unchanged") is Dictionary:
		_stream_terrain_unchanged = catalog.unchanged


func _stream_resource_size(path: String) -> int:
	if not path.begins_with(SiteClear.STREAM_SCENES) or "::" not in path:
		return -1
	var scene := path.get_slice("::", 0)
	if not _stream_sizes.has(scene):
		var file := FileAccess.open(scene, FileAccess.READ)
		_stream_sizes[scene] = file.get_length() if file != null else -1
	return _stream_sizes[scene]


func _save_stream_patch(resource: Resource, path: String) -> void:
	var result := ResourceSaver.save(resource, path)
	if result != OK:
		_stream_bake_errors += 1
		push_error("Cannot bake river terrain patch %s (%d)" % [path, result])


func bake_stream_terrain(scene: Node) -> void:
	var previous := _baking
	_baking = true
	for type in ["MeshInstance3D", "CollisionShape3D"]:
		for node in scene.find_children("*", type, true, false):
			_consider(node)
	_baking = previous


func save_stream_terrain_results() -> Error:
	if _stream_bake_errors > 0:
		return ERR_CANT_CREATE
	var file := FileAccess.open(STREAM_TERRAIN_RESULTS, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({
		"clip_signature": _stream_clip_signature, "unchanged": _stream_terrain_unchanged,
	}))
	file.flush()
	return file.get_error()


func _overlaps(box:AABB)->bool:
	var rect:=Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z))
	for row in channels:
		if rect.intersects(row.rect,true):return true
	return false

func _subtract(tri:PackedVector3Array)->Array:
	var rect:=Rect2(Vector2(tri[0].x,tri[0].z),Vector2.ZERO)
	for p in tri:rect=rect.expand(Vector2(p.x,p.z))
	var candidates:Dictionary={}
	for x in range(floori(rect.position.x/BUCKET),floori(rect.end.x/BUCKET)+1):
		for z in range(floori(rect.position.y/BUCKET),floori(rect.end.y/BUCKET)+1):
			for index in _buckets.get(Vector2i(x,z),[]):
				if rect.intersects(channels[index].rect,true):candidates[index]=true
	var polygons:Array=[tri]
	for index in candidates:
		var remaining:Array=[]
		for polygon in polygons:remaining.append_array(_difference(polygon,channels[index].polygon))
		polygons=remaining
		if polygons.is_empty():break
	return polygons

func _difference(poly:PackedVector3Array,clip:PackedVector2Array)->Array:
	var inside:=poly;var out:Array=[]
	# Clip polygons are counterclockwise in XZ.
	for edge in range(clip.size()):
		if inside.size()<3:break
		var a:=clip[edge];var b:=clip[(edge+1)%clip.size()]
		var keep:=PackedVector3Array();var discard:=PackedVector3Array()
		for i in range(inside.size()):
			var p:=inside[i];var q:=inside[(i+1)%inside.size()]
			var dp:float=(b-a).cross(Vector2(p.x,p.z)-a);var dq:float=(b-a).cross(Vector2(q.x,q.z)-a)
			if dp>=0:keep.append(p)
			else:discard.append(p)
			if (dp>=0)!=(dq>=0):
				var hit:=p.lerp(q,dp/(dp-dq));keep.append(hit);discard.append(hit)
		if discard.size()>=3:out.append(discard)
		inside=keep
	return out

func _weights(p:Vector3,a:Vector3,b:Vector3,c:Vector3)->Vector3:
	var v0:=b-a;var v1:=c-a;var v2:=p-a
	var d00:=v0.dot(v0);var d01:=v0.dot(v1);var d11:=v1.dot(v1);var d20:=v2.dot(v0);var d21:=v2.dot(v1)
	var denom:=d00*d11-d01*d01
	if absf(denom)<1e-12:return Vector3(1,0,0)
	var v:=(d11*d20-d01*d21)/denom;var w:=(d00*d21-d01*d20)/denom
	return Vector3(1-v-w,v,w)

func _patch_mesh(node:MeshInstance3D)->void:
	var mesh:=ArrayMesh.new();var changed:=false;var mats:Array=[]
	for surface in range(node.mesh.get_surface_count()):
		var arrays:=node.mesh.surface_get_arrays(surface)
		if arrays.is_empty():return
		var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if indices.is_empty():
			for i in range(verts.size()):indices.append(i)
		var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count:=0
		for i in range(0,indices.size(),3):
			var ids:=[indices[i],indices[i+1],indices[i+2]]
			var source:=PackedVector3Array([verts[ids[0]],verts[ids[1]],verts[ids[2]]])
			var tri:=PackedVector3Array([node.global_transform*source[0],node.global_transform*source[1],node.global_transform*source[2]])
			var pieces:=_subtract(tri)
			if pieces.size()!=1 or pieces[0]!=tri:changed=true
			for poly in pieces:
				for j in range(1,poly.size()-1):
					for point in [poly[0],poly[j],poly[j+1]]:
						var p:Vector3=node.global_transform.affine_inverse()*point
						var weights:=_weights(p,source[0],source[1],source[2])
						if arrays[Mesh.ARRAY_COLOR]!=null and not arrays[Mesh.ARRAY_COLOR].is_empty():
							st.set_color(arrays[Mesh.ARRAY_COLOR][ids[0]]*weights.x+arrays[Mesh.ARRAY_COLOR][ids[1]]*weights.y+arrays[Mesh.ARRAY_COLOR][ids[2]]*weights.z)
						if arrays[Mesh.ARRAY_TEX_UV]!=null and not arrays[Mesh.ARRAY_TEX_UV].is_empty():
							st.set_uv(arrays[Mesh.ARRAY_TEX_UV][ids[0]]*weights.x+arrays[Mesh.ARRAY_TEX_UV][ids[1]]*weights.y+arrays[Mesh.ARRAY_TEX_UV][ids[2]]*weights.z)
						if arrays[Mesh.ARRAY_NORMAL]!=null and not arrays[Mesh.ARRAY_NORMAL].is_empty():
							st.set_normal((arrays[Mesh.ARRAY_NORMAL][ids[0]]*weights.x+arrays[Mesh.ARRAY_NORMAL][ids[1]]*weights.y+arrays[Mesh.ARRAY_NORMAL][ids[2]]*weights.z).normalized())
						else:st.set_normal(Vector3.UP)
						st.add_vertex(p);count+=1
		if count==0:continue
		st.index();st.commit(mesh);mats.append(node.get_active_material(surface))
	if changed and mesh.get_surface_count()>0:
		for i in range(mats.size()):mesh.surface_set_material(i,mats[i])
		node.mesh=mesh;node.material_override=null
		for i in range(mats.size()):node.set_surface_override_material(i,mats[i])
		patched_meshes+=1
	elif changed and mesh.get_surface_count()==0:
		mesh.set_meta("river_fully_clipped",true)
		node.mesh=mesh;node.material_override=null
		node.visible=false
		patched_meshes+=1

func _adapt_boats(scan_parked:bool)->void:
	var boat:Node=layer.player.get("boat_controller")
	if not is_instance_valid(boat):return
	# Repeated board/leave sequences can leave an older vessel box attached to
	# the character after the controller has released its latest envelope.
	var active_kind:=not str(boat.get("kind")).is_empty()
	for child in layer.player.get_children():
		if not child is CollisionShape3D or not child.shape is BoxShape3D:continue
		var size:Vector3=child.shape.size
		var vessel_box:bool=child.get_meta("renewal_vessel_envelope",false) or (size.x>=1.0 and size.y<=1.8 and size.z>=3.0)
		if not vessel_box:continue
		if active_kind:child.set_meta("renewal_vessel_envelope",true)
		elif not bool(layer.player.get("seated")):
			if boat.get("envelope")==child:boat.set("envelope",null)
			child.disabled=true;layer.player.remove_child(child);child.queue_free();envelopes_cleaned+=1
	var roots:Array=[]
	var active:Node3D=boat.get("model")
	if is_instance_valid(active):roots.append(active)
	if scan_parked:
		for value in boat.get("moored"):
			if is_instance_valid(value):roots.append(value)
		for value in boat.get("free_models"):
			if is_instance_valid(value):roots.append(value)
		for value in boat.get("public_models").values():
			if is_instance_valid(value):roots.append(value)
	for root in roots:
		var id:int=root.get_instance_id()
		var water:=profile(Vector2(root.global_position.x,root.global_position.z),false)
		if water.is_empty():
			if _boat_seen.has(id):
				for row in _boat_seen[id]:
					var node:MeshInstance3D=row.ref.get_ref()
					if is_instance_valid(node):node.mesh=row.mesh
				_boat_seen.erase(id)
			continue
		if _boat_seen.has(id):continue
		var saved:Array=[]
		var floor_y:float=float(water.water)-root.global_position.y-depth+.15
		for node in root.find_children("*","MeshInstance3D",true,false):
			if node.mesh==null:continue
			var at:Transform3D=root.global_transform.affine_inverse()*node.global_transform
			var mesh:=ArrayMesh.new();var changed:=false
			for surface in range(node.mesh.get_surface_count()):
				var arrays:Array=node.mesh.surface_get_arrays(surface)
				var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX].duplicate()
				for i in range(points.size()):
					var p:Vector3=at*points[i]
					if p.y<floor_y:p.y=floor_y;points[i]=at.affine_inverse()*p;changed=true
				arrays[Mesh.ARRAY_VERTEX]=points
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
				mesh.surface_set_material(surface,node.mesh.surface_get_material(surface))
			if changed:saved.append({"ref":weakref(node),"mesh":node.mesh});node.mesh=mesh
		_boat_seen[id]=saved
		root.set_meta("river_draft_m",depth-.15)

func _install_boat_adapter()->void:
	var boat:Node=layer.player.get("boat_controller")
	if not is_instance_valid(boat):return
	var saved:Dictionary={}
	for prop in boat.get_property_list():
		if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:saved[prop.name]=boat.get(prop.name)
	var was_physics:=boat.is_physics_processing();var was_process:=boat.is_processing()
	boat.set_script(load("res://scripts/renewal/shallow_boat_adapter.gd"))
	for key in saved:boat.set(key,saved[key])
	boat.set("renewal_river_owner",self)
	boat.set_physics_process(was_physics);boat.set_process(was_process)
