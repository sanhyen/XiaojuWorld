extends Node
var layer: Node
var inspect_only := true
var report := {}

func _ready() -> void:
	if not get_meta("qa_suite_active",false):layer.main.call("start_game",false)
	await get_tree().create_timer(3).timeout
	if not inspect_only:
		await _test()
		return
	var extremes: Array = []
	var roads: Array = layer.world.get("spec").bay_layout.roads
	for road in roads:
		for point in road.get("points",[]):
			var h := float(layer.world.call("height_at",point[0],point[2]))
			if float(point[1])-h > .3:
				extremes.append({"id":road.id,"point":point,"height_at":h,"gap":float(point[1])-h})
	extremes.sort_custom(func(a,b):return a.gap>b.gap)
	report["road_extremes"] = extremes.slice(0,30)
	var mesh_samples := []
	layer.teleport(Vector3(-307.5,80,-522.5))
	await get_tree().create_timer(3).timeout
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-307.5,76,-522.5),Vector3(-307.5,20,-522.5))
	ray.exclude=[layer.player.get_rid()]
	var hit: Dictionary=layer.player.get_world_3d().direct_space_state.intersect_ray(ray)
	report["road_ground_ray"] = str(hit)
	var stacked := []
	for y in [85.0,78.0,70.0]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(-307.5,y,-522.5),Vector3(-307.5,20,-522.5))
		q.exclude=[layer.player.get_rid()]
		var h: Dictionary=layer.player.get_world_3d().direct_space_state.intersect_ray(q)
		if not h.is_empty():
			stacked.append({"from":y,"position":str(h.position),"path":str(h.collider.get_path()),"parent":str(h.collider.get_parent().get_path())})
	report["stacked"]=stacked
	for mi in layer.world.find_children("*","MeshInstance3D",true,false):
		if "road" in str(mi.name).to_lower() or "path" in str(mi.name).to_lower():
			mesh_samples.append({"path":str(mi.get_path()),"visible":mi.is_visible_in_tree(),"aabb":str(mi.get_aabb())})
	report["road_meshes"]=mesh_samples
	var coast := []
	for x in range(-660,-419,10):
		coast.append([x,layer.world.call("height_at",x,300)])
	report["coast"] = coast
	var atlas_map: CanvasLayer = layer.world_map_ui
	atlas_map.call("open_map")
	await get_tree().create_timer(1).timeout
	var view := atlas_map.get("_canvas") as Control
	report["map_signals"] = view.get_signal_list()
	report["hits"] = view.get("_visible_hits")
	report["map_rect"] = str(view.get_global_rect())
	report["world_point_sample"] = str(view.call("screen_to_world", view.call("world_to_screen", Vector2(100.0, 200.0))))
	var f := FileAccess.open("user://travel_audit.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"\t")); f.close()
	print("TRAVEL_AUDIT_DONE")
	load("res://scripts/renewal/qa/completion.gd").finish(self)

func _await_marker_idle(marker: Node, timeout_ms: int = 10000) -> void:
	await get_tree().create_timer(0.25).timeout
	var deadline := Time.get_ticks_msec() + timeout_ms
	while marker.travelling and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout

func _test() -> void:
	var checks:Dictionary={}
	var marker:Node=layer.map_marker
	var destinations:Array=[]
	for site in [Vector3(-307.5,79,-522.5),Vector3(-420,74,-481),Vector3(292,6,252)]:
		layer.teleport(site)
		await get_tree().create_timer(3).timeout
		layer.roads.snap_nearby()
		# Shape replacements become visible to physics queries on the next tick.
		await get_tree().physics_frame
		await get_tree().physics_frame
		for tick in range(12):await get_tree().physics_frame
		var count:=0;var floating:=0;var max_gap:=0.0;var failures:=[]
		var space:PhysicsDirectSpaceState3D=layer.player.get_world_3d().direct_space_state
		for group in layer.roads.groups:
			var verts:PackedVector3Array=group.v
			for i in range(0,verts.size(),7):
				var p:Vector3=verts[i]
				if Vector2(p.x-site.x,p.z-site.z).length()>24:continue
				var q:=PhysicsRayQueryParameters3D.create(p+Vector3(0,.1,0),p-Vector3(0,2,0))
				q.exclude=[layer.player.get_rid()]
				var hit:Dictionary=space.intersect_ray(q)
				if hit.is_empty():
					floating+=1;failures.append(str(p));continue
				count+=1
				max_gap=maxf(max_gap,p.y-hit.position.y)
				if p.y-hit.position.y>.08:failures.append(str(p)+" hit="+str(hit))
		checks["road_"+str(site)]={"samples":count,"failures":failures,"no_support":floating,"max_gap":max_gap,"pass":count>0 and floating==0 and max_gap<.08}
	var atlas_map: CanvasLayer = layer.world_map_ui
	var view := atlas_map.get("_canvas") as Control
	var detail := atlas_map.get("_detail_panel") as Control
	var places: Dictionary = layer.atlas_data.get("places_by_id")
	for place_id: String in ["B01", "RENEWAL_WHEEL", "RENEWAL_FAIRY_PARK", "SKY_ISLAND_FLOWERS"]:
		var place: Dictionary = places.get(place_id, {})
		if place.is_empty():
			continue
		atlas_map.call("open_map", place_id)
		await get_tree().create_timer(0.5).timeout
		var pos: Vector3 = place["pos"]
		var point: Vector2 = view.call("world_to_screen", Vector2(pos.x, pos.z))
		var hit: Dictionary = view.call("_hit_test", point)
		var marker_visible := str(hit.get("id", "")) == place_id
		if marker_visible:
			await _click(view.get_global_transform_with_canvas() * point)
		var clicked := await _click_atlas_travel(detail)
		await _await_marker_idle(marker)
		destinations.append({"name": place["name"], "success": marker_visible and clicked and marker.last_success,
			"closed": not bool(atlas_map.call("is_open")), "arrival": str(layer.player.global_position)})
		atlas_map.call("close_map")
	checks["map_destinations"]=destinations
	checks["atlas_markers_and_details"] = destinations.size() == 4
	for destination in destinations:
		checks["atlas_markers_and_details"] = checks["atlas_markers_and_details"] and destination.success and destination.closed
	atlas_map.call("open_map")
	await get_tree().create_timer(.5).timeout
	var before := float(atlas_map.get("target_zoom"))
	var start := view.get_global_rect().get_center()
	await _mouse(start,MOUSE_BUTTON_WHEEL_UP,true)
	await _mouse(start,MOUSE_BUTTON_WHEEL_UP,false)
	await get_tree().create_timer(.2).timeout
	checks["zoom_preserved"] = float(atlas_map.get("target_zoom")) > before
	var pan_before: Vector2 = atlas_map.get("target_center")
	await _mouse(start,MOUSE_BUTTON_RIGHT,true)
	var motion:=InputEventMouseMotion.new();motion.position=start+Vector2(40,20);motion.global_position=motion.position
	motion.relative=Vector2(40,20);motion.button_mask=MOUSE_BUTTON_MASK_RIGHT
	get_viewport().push_input(motion,true);await get_tree().process_frame
	await _mouse(motion.position,MOUSE_BUTTON_RIGHT,false)
	checks["pan_preserved"] = atlas_map.get("target_center") != pan_before
	atlas_map.call("open_map", "RENEWAL_FAIRY_BRIDGE")
	await get_tree().create_timer(.4).timeout
	var island_clicked := await _click_atlas_travel(detail)
	await _await_marker_idle(marker)
	checks["island_arrival"] = island_clicked and marker.last_success and absf(layer.player.global_position.z-300)<1 and layer.player.global_position.y>3
	checks["island_arrival_position"]=str(layer.player.global_position)
	atlas_map.call("close_map")
	atlas_map.call("open_map")
	atlas_map.call("focus_world_point", Vector2(255.0, 210.0), 4.5)
	await get_tree().create_timer(0.7).timeout
	var ground := Vector2.INF
	for candidate: Vector2 in [Vector2(255.0, 210.0), Vector2(250.0, 202.0), Vector2(264.0, 216.0), Vector2(248.0, 225.0)]:
		var point: Vector2 = view.call("world_to_screen", candidate)
		var hit: Dictionary = view.call("_hit_test", point)
		if hit.is_empty() and float(layer.world.call("height_at", candidate.x, candidate.y)) > 0.0:
			ground = candidate
			await _click(view.get_global_transform_with_canvas() * point)
			break
	var pin_was_active := bool(atlas_map.get("pin_active"))
	var pin_clicked := await _click_atlas_travel(atlas_map.get("_pin_popup") as Control)
	await _await_marker_idle(marker)
	var end: Vector3 = layer.player.global_position
	checks["free_ground_click"] = ground != Vector2.INF and pin_was_active and pin_clicked and marker.last_success \
		and Vector2(end.x, end.z).distance_to(ground) < 15.0 and not bool(atlas_map.call("is_open"))
	atlas_map.call("close_map")
	var before_reject:Vector3=layer.player.global_position
	await marker.travel_to(Vector3(-1100,10,0),"outside")
	checks["bounds_rejected"]=not marker.last_success and layer.player.global_position.distance_to(before_reject)<.1
	if DisplayServer.get_name()!="headless":
		await _shot("bridge",Vector3(-502,28,355),Vector3(-580,3,300))
		await _shot("road",Vector3(-307,108,-505),Vector3(-307,76,-522))
	var passed:=true
	for key in checks:
		if checks[key] is bool and not checks[key]:passed=false
		if checks[key] is Dictionary and checks[key].has("pass") and not checks[key].pass:passed=false
	checks["pass"]=passed
	var f:=FileAccess.open("user://travel_test.json",FileAccess.WRITE);f.store_string(JSON.stringify(checks,"\t"));f.close()
	print("TRAVEL_TEST ",checks)
	load("res://scripts/renewal/qa/completion.gd").finish(self,0 if passed else 1)

func _click_atlas_travel(panel: Control) -> bool:
	if panel == null or not panel.is_visible_in_tree():
		return false
	for child in panel.find_children("*", "Button", true, false):
		var button := child as Button
		if button.is_visible_in_tree() and button.text.contains("安全传送"):
			await _click(button.get_global_rect().get_center())
			return true
	return false

func _mouse(point:Vector2,index:MouseButton,pressed:bool) -> void:
	var event:=InputEventMouseButton.new();event.position=point;event.global_position=point;event.button_index=index;event.pressed=pressed
	get_viewport().push_input(event,true)
	await get_tree().process_frame

func _click(point:Vector2) -> void:
	await _mouse(point,MOUSE_BUTTON_LEFT,true)
	await _mouse(point,MOUSE_BUTTON_LEFT,false)

func _shot(label:String,pos:Vector3,target:Vector3) -> void:
	layer.teleport(target+Vector3(0,2,0))
	await get_tree().create_timer(2).timeout
	for key in ["menu","hud","ui"]:
		var n:Variant=layer.main.get(key)
		if n is CanvasItem:n.hide()
	var camera:=Camera3D.new();layer.main.add_child(camera);camera.global_position=pos;camera.look_at(target);camera.current=true
	await get_tree().create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://travel_"+label+".png")
	camera.queue_free()
