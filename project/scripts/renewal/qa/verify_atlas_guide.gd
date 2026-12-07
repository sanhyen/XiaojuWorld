extends Node
## 全面验收：圆形星海罗盘小地图 + G 键玩法导览 + 新版 M 键山海星图（晴昼/星夜/路线/详情卡/搜索/传送）
## 用法：--renewal-probe=verify_atlas --offscreen

const SHOT_DIR := "D:/xiaojuWorld/renewal/evidence/shots/atlas_guide_20261124"

var layer: Node
var checks: Dictionary = {}
var _shot_dir := SHOT_DIR


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--atlas-shot-dir="):
			_shot_dir = arg.trim_prefix("--atlas-shot-dir=")
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	var main: Node = layer.main
	main.call("start_game", false)
	await get_tree().create_timer(2.2).timeout

	var atlas: RefCounted = layer.get("atlas_data")
	var wmap: CanvasLayer = layer.get("world_map_ui")
	var gguide: CanvasLayer = layer.get("gameplay_guide_ui")
	var cmm: CanvasLayer = layer.get("compass_minimap")

	checks["modules_ready"] = (atlas != null and wmap != null and gguide != null and cmm != null)
	if not bool(checks["modules_ready"]):
		_finish()
		return

	checks["basemap_day_loaded"] = (atlas.get("tex_day") is Texture2D)
	checks["basemap_night_loaded"] = (atlas.get("tex_night") is Texture2D)
	checks["places_count"] = (atlas.get("places") as Array).size()
	checks["places_rich"] = int(checks["places_count"]) >= 120

	# 1. 截屏：HUD + 圆形星海罗盘小地图 + 追踪条 [G]玩法
	await _wait_frames(8)
	var holder: Control = cmm.get("_holder") as Control
	checks["compass_visible_in_hud"] = (holder != null and holder.visible)
	await _snap("01_hud_compass_minimap.png")

	# 测试小地图旋转切换（N 钮）
	var rot_before := bool(cmm.get("_rotate_with_camera"))
	cmm.call("_toggle_rotate_mode")
	var rot_after := bool(cmm.get("_rotate_with_camera"))
	checks["compass_rotate_toggle"] = (rot_before != rot_after)
	cmm.call("_toggle_rotate_mode") # 恢复默认随视角旋转

	# 2. 按 G 键打开「世界玩法导览」
	await _press_key(KEY_G)
	await _wait_frames(8)
	checks["g_opens_guide"] = bool(gguide.call("is_open"))
	checks["compass_hides_on_guide"] = not (holder != null and holder.visible)
	await _snap("02_guide_tab0_quickstart.png")

	# 切换到 Tab 3（五路登空）并截屏
	await _press_key(KEY_4)
	await _wait_frames(6)
	checks["guide_tab_switch"] = int(gguide.get("_active_tab")) == 3
	await _snap("03_guide_tab3_skyways.png")

	# 测试从玩法导览「🗺 在地图查看」无缝切到新版 M 地图并高亮山海星轮
	gguide.call("_jump_to_map", "RENEWAL_WHEEL")
	await _wait_frames(12)
	checks["guide_jump_to_map"] = (not bool(gguide.call("is_open"))) and bool(wmap.call("is_open"))
	checks["map_focused_wheel"] = str(wmap.get("_selected_place_id")) == "RENEWAL_WHEEL"
	await _snap("04_map_focused_wheel_detail.png")

	# 3. 测试关闭后直接按 M 键全景开局（晴昼海图 + 主题漫游线）
	await _press_key(KEY_M)
	await _wait_frames(6)
	checks["m_closes_map"] = not bool(wmap.call("is_open"))
	await _press_key(KEY_M)
	await _wait_frames(10)
	checks["m_opens_new_map"] = bool(wmap.call("is_open"))
	var modal: Control = main.get("modal") as Control
	checks["stock_modal_bypassed"] = (modal == null or not modal.is_visible_in_tree())

	# 强制晴昼全景 + 开启「云岫仙山登顶」主题路线截屏
	atlas.get("prefs")["theme_mode"] = "day"
	wmap.call("_sync_theme_btn")
	wmap.set("night_mix", 0.0)
	wmap.call("_reset_panorama_view", true)
	wmap.call("_toggle_route", "route_fairy_ascent")
	wmap.call("_reset_panorama_view", true)
	await _wait_frames(10)
	await _snap("05_map_panorama_day_route.png")

	# 切换【星夜海图】+ 展开五路登空路线截屏
	atlas.get("prefs")["theme_mode"] = "night"
	wmap.call("_sync_theme_btn")
	wmap.set("night_mix", 1.0)
	wmap.call("_toggle_route", "route_sky_network")
	wmap.call("_reset_panorama_view", true)
	await _wait_frames(10)
	await _snap("06_map_panorama_night_sky.png")

	# 恢复自动昼夜模式并测试搜索 + 收藏 + 侧栏折叠
	atlas.get("prefs")["theme_mode"] = "auto"
	wmap.call("_sync_theme_btn")
	wmap.call("_on_search_changed", "栖霞")
	await _wait_frames(5)
	var search_hits: Array = atlas.call("find_places", "栖霞", "")
	checks["search_works"] = search_hits.size() >= 1
	wmap.call("_on_search_changed", "")

	var fav_now: bool = bool(atlas.call("toggle_favorite", "RENEWAL_FAIRY_PALACE"))
	checks["favorite_toggle_works"] = fav_now
	atlas.call("toggle_favorite", "RENEWAL_FAIRY_PALACE") # 还原不污染

	# 4. 测试通过新版地图安全传送到云岫仙山栖霞主殿
	var palace: Dictionary = (atlas.get("places_by_id") as Dictionary).get("RENEWAL_FAIRY_PALACE", {})
	checks["palace_place_exists"] = not palace.is_empty()
	if not palace.is_empty():
		wmap.call("_travel_to_place", palace)
		await get_tree().create_timer(3.2).timeout
		var ppos: Vector3 = (layer.player as Node3D).global_position
		checks["map_closed_after_travel"] = not bool(wmap.call("is_open"))
		checks["teleport_reached_fairy"] = (ppos.x < -760.0 and ppos.y > 40.0)
		checks["arrival_pos"] = str(ppos)

	_finish()


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await RenderingServer.frame_post_draw


func _snap(filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_shot_dir + "/" + filename)
	print("VERIFY_ATLAS shot=%s" % filename)


func _press_key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	get_viewport().push_input(ev, true)
	await get_tree().process_frame
	ev.pressed = false
	get_viewport().push_input(ev, true)
	await get_tree().process_frame


func _finish() -> void:
	var ok := true
	for k in checks.keys():
		var v: Variant = checks[k]
		if v is bool and not bool(v):
			ok = false
	checks["pass"] = ok
	var f := FileAccess.open(_shot_dir + "/verify_atlas_result.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(checks, "\t"))
		f.close()
	print("VERIFY_ATLAS_RESULT ", JSON.stringify(checks))
	get_tree().quit(0 if ok else 1)
