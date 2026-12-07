extends RefCounted
## Re-anchor natural riverbank props as complete trees; retain built structures.
const SiteClear = preload("res://scripts/renewal/site_clear.gd")
var rivers:Node
var adjusted_instances:=0
var adjusted_colliders:=0
const CACHE="res://scripts/renewal/rebuild/assets/river_patches/nature_"

func relevant(cell:Node3D)->bool:
	var parts:=str(cell.name).split("_")
	if parts.size()!=3:return false
	var box:=AABB(Vector3(float(parts[1])*96,-100,float(parts[2])*96),Vector3(96,300,96))
	return rivers._overlaps(box)

func adapt(cell:Node3D)->void:
	if cell == null or not cell.is_inside_tree():return
	if not relevant(cell) or cell.has_meta("river_nature_adapted"):return
	cell.set_meta("river_nature_adapted",true)
	var cache:=CACHE+str(cell.name)+"_v5.json"
	var data:Dictionary={}
	if FileAccess.file_exists(cache):data=JSON.parse_string(FileAccess.get_file_as_string(cache))
	elif DisplayServer.get_name()=="headless":return
	else:
		data=_measure(cell)
		if OS.get_cmdline_user_args().has("--rectify-bake"):FileAccess.open(cache,FileAccess.WRITE).store_string(JSON.stringify(data))
	var baking:=OS.get_cmdline_user_args().has("--rectify-bake")
	for key in data.meshes:
		var node:=cell.get_node_or_null(NodePath(key)) as MultiMeshInstance3D
		if node==null or node.multimesh==null or node.multimesh.instance_count==0:continue
		var batch_path:=cache.trim_suffix(".json")+"_"+str(key).sha256_text().substr(0,16)+".bin"
		var original:=node.multimesh
		var stride:=SiteClear.instance_stride(original)
		var baked:=FileAccess.get_file_as_bytes(batch_path).to_float32_array() if FileAccess.file_exists(batch_path) else PackedFloat32Array()
		if baked.size()==original.instance_count*stride and not original.has_meta("site_clear_edited"):
			var mm:=MultiMesh.new()
			mm.transform_format=original.transform_format
			mm.use_colors=original.use_colors
			mm.use_custom_data=original.use_custom_data
			mm.mesh=original.mesh
			mm.instance_count=original.instance_count
			SiteClear.set_instance_buffer(mm,baked)
			mm.visible_instance_count=original.visible_instance_count
			node.multimesh=mm
			adjusted_instances+=data.meshes[key].size()
		else:
			adjusted_instances+=_adapt_current_mesh(node,data.meshes[key],baked,stride)
			if baking and not original.has_meta("site_clear_edited") and baked.is_empty():
				var file:=FileAccess.open(batch_path,FileAccess.WRITE)
				if file!=null:file.store_buffer(node.multimesh.buffer.to_byte_array())
		if node.multimesh != null and node.multimesh.mesh is SphereMesh:
			var r_body := cell.get_node_or_null("RiverMovedRockCols") as StaticBody3D
			if r_body == null:
				r_body = StaticBody3D.new()
				r_body.name = "RiverMovedRockCols"
				r_body.collision_layer = 2
				r_body.collision_mask = 0
				cell.add_child(r_body)
			var lbox := node.multimesh.mesh.get_aabb()
			var src_ids: PackedInt32Array = node.multimesh.get_meta("site_clear_source_indices", PackedInt32Array())
			var slot_map: Dictionary = {}
			for si in range(src_ids.size()):
				slot_map[src_ids[si]] = si
			for ed in (data.meshes[key] as Array):
				var s_idx := int(ed[0])
				var r_idx: int = s_idx if src_ids.is_empty() else slot_map.get(s_idx, -1)
				if r_idx < 0 or r_idx >= node.multimesh.instance_count:
					continue
				var rxf := node.global_transform * node.multimesh.get_instance_transform(r_idx)
				var wbox := rxf * lbox
				if wbox.size.y >= 0.42:
					var rsh := BoxShape3D.new()
					rsh.size = Vector3(maxf(0.45, wbox.size.x * 0.85), maxf(0.45, wbox.size.y), maxf(0.45, wbox.size.z * 0.85))
					var rcs := CollisionShape3D.new()
					rcs.shape = rsh
					r_body.add_child(rcs)
					rcs.global_position = wbox.get_center()
	for key in data.colliders:
		var shape:=cell.get_node_or_null(NodePath(key)) as CollisionShape3D
		if shape==null or not shape.is_inside_tree():continue
		shape.global_position.y+=float(data.colliders[key])
		adjusted_colliders+=1

func _adapt_current_mesh(node:MultiMeshInstance3D,edits:Array,baked:PackedFloat32Array,stride:int)->int:
	var mm:=node.multimesh
	var source_indices:PackedInt32Array=mm.get_meta("site_clear_source_indices",PackedInt32Array())
	# An unknown instance layout cannot safely use edits addressed to baked indices.
	if source_indices.is_empty() and not baked.is_empty() and baked.size()!=mm.instance_count*stride:
		return 0
	var slots:Dictionary={}
	for i in range(source_indices.size()):
		slots[source_indices[i]]=i
	var buf:=SiteClear.get_valid_buffer(mm)
	var overrides:Dictionary={}
	for edit in edits:
		var source:=int(edit[0])
		var index:int=source if source_indices.is_empty() else slots.get(source,-1)
		if index<0 or index>=mm.instance_count:continue
		var xf:=SiteClear.get_instance_xf(mm,buf,index)
		var offset:=source*stride
		if offset+11<baked.size():
			var measured:=SiteClear.read_buffer_transform(baked,offset)
			measured.origin.y-=float(edit[1])
			# A relocated plant already has support at its new position.
			if not xf.origin.is_equal_approx(measured.origin):continue
		xf.origin.y+=float(edit[1])
		overrides[index]=xf
	if overrides.is_empty():return 0
	var keep:=PackedInt32Array()
	keep.resize(mm.instance_count)
	for i in range(mm.instance_count):keep[i]=i
	SiteClear.apply_mmi_edits(node,keep,overrides)
	return overrides.size()

func _color(node:MultiMeshInstance3D,index:int)->Color:
	if node.multimesh.use_colors:return node.multimesh.get_instance_color(index)
	var material:Material=node.material_override if node.material_override!=null else node.multimesh.mesh.surface_get_material(0)
	return material.albedo_color if material is StandardMaterial3D else Color.WHITE

func _bark(color:Color)->bool:
	return color.r<.75 and color.r>color.g*1.18 and color.r<color.g*1.75 and color.g>color.b*1.15

func _leaf(color:Color)->bool:
	return color.g>color.r*1.07 and color.g>color.b*1.08

func _measure(cell:Node3D)->Dictionary:
	var rows:Array=[];var anchors:Array=[]
	for node in cell.find_children("*","MultiMeshInstance3D",true,false):
		if node.multimesh==null or node.multimesh.mesh==null:continue
		var mm:MultiMesh=node.multimesh
		for i in range(mm.instance_count):
			var transform:Transform3D=node.global_transform*mm.get_instance_transform(i)
			var box:AABB=transform*mm.mesh.get_aabb();var center:=box.get_center()
			var river:Dictionary=rivers.profile(Vector2(center.x,center.z))
			if river.is_empty():continue
			var color:=_color(node,i)
			var row:Dictionary={"key":str(cell.get_path_to(node)),"index":i,"box":box,"color":color,"mesh":mm.mesh,"delta":0.0}
			rows.append(row)
			# Forest trunks have this brown palette. Red architectural columns,
			# wide roof members, railings and branches do not qualify as anchors.
			if _bark(color) and box.size.y>.9 and box.size.y<8 and maxf(box.size.x,box.size.z)<.85 and transform.basis.y.normalized().dot(Vector3.UP)>.94:
				var delta:float=float(river.bed)-box.position.y-.025
				if delta<-.18:
					var candidate:=Vector3(center.x,box.position.y,center.z);var merged:=false
					for anchor in anchors:
						if Vector2(candidate.x-anchor.p.x,candidate.z-anchor.p.z).length()<.9 and absf(candidate.y-anchor.p.y)<10:
							if candidate.y<anchor.p.y:anchor.p=candidate;anchor.delta=delta
							merged=true;break
					if not merged:anchors.append({"p":candidate,"delta":delta,"leaves":0})
	for row in rows:
		var color:Color=row.color;var box:AABB=row.box;var center:=box.get_center()
		if not _leaf(color) or maxf(box.size.x,box.size.z)>8:continue
		for anchor in anchors:
			if Vector2(center.x-anchor.p.x,center.z-anchor.p.z).length()<3.5 and box.position.y>anchor.p.y+.7 and box.end.y<anchor.p.y+18:anchor.leaves+=1
	var data:Dictionary={"meshes":{},"colliders":{},"trees":0,"rocks":0}
	for row in rows:
		var box:AABB=row.box;var center:=box.get_center();var color:Color=row.color
		var nearest:=INF
		for anchor in anchors:
			if anchor.leaves<2:continue
			var distance:=Vector2(center.x-anchor.p.x,center.z-anchor.p.z).length()
			var leaf:bool=_leaf(color) and maxf(box.size.x,box.size.z)<8
			var stem:bool=_bark(color) and maxf(box.size.x,box.size.z)<4
			if (leaf or stem) and distance<3.5 and distance<nearest and box.position.y>anchor.p.y-.2 and box.end.y<anchor.p.y+18:
				nearest=distance;row.delta=anchor.delta
		if row.delta==0 and row.mesh is SphereMesh and box.size.y<1.5 and maxf(box.size.x,box.size.z)<5 and color.g>color.b*1.08:
			var river:Dictionary=rivers.profile(Vector2(center.x,center.z))
			row.delta=minf(0,float(river.bed)-box.position.y-.04)
			if row.delta<-.18:data.rocks+=1
		if row.delta>=-.18:continue
		if not data.meshes.has(row.key):data.meshes[row.key]=[]
		data.meshes[row.key].append([row.index,row.delta])
	for anchor in anchors:
		if anchor.leaves<2:continue
		data.trees+=1
		for shape in cell.find_children("*","CollisionShape3D",true,false):
			var p:Vector3=shape.global_position
			if Vector2(p.x-anchor.p.x,p.z-anchor.p.z).length()>.45 or p.y<anchor.p.y or p.y>anchor.p.y+7:continue
			if shape.shape is CylinderShape3D or shape.shape is CapsuleShape3D or (shape.shape is BoxShape3D and maxf(shape.shape.size.x,shape.shape.size.z)<1.2):data.colliders[str(cell.get_path_to(shape))]=anchor.delta
	return data
