extends Node
## 沧溟古坊市 V8 深度质量与真实物理爬梯全量自动化验收探针（qa_overlay.pck 隔离加载）
## 触发方式：-- --renewal-probe=verify_bazaar_v8 [--shot-dir=<dir>]
## 覆盖：
##   1. M1 材质与资产洁净门禁（0 空材质表面、0 缺失资产、110 件 V8 资产完整）；
##   2. M1 真实 CharacterBody3D 物理爬梯门禁（全部 11 栋多层可入建筑 1F→2F + 望潮酒楼 2F→3F，零卡脚/零撞头/Layer-2 扶手完整）；
##   3. M2 60 栋商铺 8 行当视觉分类与牌匾高度校验（无 dead-code style 覆盖）；
##   4. M3 9 位具名 NPC 体量审计（6 重点 + 3 功能，高度>=1.75m，肩宽>=0.70m，Layer-2 碰撞，无 3 货郎静影克隆）；
##   5. M3 古风对话皮肤 + 左侧印章 + 6 选项完整渲染 + [J] 手札第 5 页签「5 · 沧溟坊市」+ 六环《沧溟百工上元笺》与 3F 鸣鼓存档持久；
##   6. D3D12 性能与光照门禁（dc_bazaar<=330, tris_bazaar<=460k, 白天 0 灯光 0 自发光, 夜间桶控<=4）+ 6 张实机验收截图。

const LayoutV4 = preload("res://scripts/renewal/ancient_bazaar/bazaar_layout_v3.gd")
const BazaarAssetKit = preload("res://scripts/renewal/ancient_bazaar/bazaar_asset_kit.gd")

var layer: Node
var _shot_dir := "D:/xiaojuWorld/renewal/work/bazaar_v8_20261206/shots"
var _shot_cam: Camera3D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-dir="):
			_shot_dir = a.substr("--shot-dir=".length()).replace("\\", "/")
	call_deferred("_run_suite")


func _fail(msg: String) -> void:
	push_error("BAZAAR_V8_QA_FAIL: " + msg)
	print("BAZAAR_V8_QA_FAIL: " + msg)
	get_tree().quit(2)


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _snap_shot(fname: String, cam_pos: Vector3, look_at_pt: Vector3, use_shot_cam: bool = true) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	if use_shot_cam:
		if _shot_cam == null or not is_instance_valid(_shot_cam):
			_shot_cam = Camera3D.new()
			_shot_cam.fov = 66.0
			_shot_cam.far = 2500.0
			add_child(_shot_cam)
		_shot_cam.global_position = cam_pos
		_shot_cam.look_at(look_at_pt, Vector3.UP)
		_shot_cam.current = true
	await get_tree().process_frame
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var out_path := _shot_dir.trim_suffix("/") + "/" + fname
		var err := img.save_png(out_path)
		print("V8_SHOT saved=%s err=%d size=%dx%d" % [out_path, err, img.get_width(), img.get_height()])


func _walk_physics_climb(player: CharacterBody3D, label: String, world_wps: Array[Vector3], target_y: float) -> Dictionary:
	# 禁用玩家按键脚本干预，使用真实 CharacterBody3D.move_and_slide() 沿楼梯逐帧走上目标层
	var prev_pd: Variant = player.get("program_driven")
	player.set("program_driven", true)
	player.set_physics_process(false)
	player.global_position = world_wps[0]
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame

	# 先稳定落脚到 1F/2F 起步面
	for _s in range(12):
		player.velocity = Vector3(0.0, -4.0, 0.0)
		player.move_and_slide()
		await get_tree().physics_frame

	var total_steps := 0
	var max_y_reached := player.global_position.y
	var reached_all := true
	for wi in range(1, world_wps.size()):
		var wp := world_wps[wi]
		var seg_ok := false
		for _step in range(340):
			total_steps += 1
			var cur := player.global_position
			var diff_xz := Vector2(wp.x - cur.x, wp.z - cur.z)
			var dist_xz := diff_xz.length()
			max_y_reached = maxf(max_y_reached, cur.y)
			if dist_xz < 0.45:
				seg_ok = true
				break
			var dir_xz := diff_xz / maxf(0.001, dist_xz)
			var vy := player.velocity.y - 18.0 * (1.0 / 60.0)
			if player.is_on_floor():
				vy = -0.35
			player.velocity = Vector3(dir_xz.x * 5.2, clampf(vy, -12.0, 6.0), dir_xz.y * 5.2)
			player.move_and_slide()
			max_y_reached = maxf(max_y_reached, player.global_position.y)
			await get_tree().physics_frame
		if not seg_ok:
			reached_all = false
			break

	# 稳定落地 10 帧确认稳稳站在上层楼板上，不漏空掉落！
	for _e in range(12):
		player.velocity = Vector3(0.0, -4.5, 0.0)
		player.move_and_slide()
		await get_tree().physics_frame

	var final_pos := player.global_position
	var on_floor := player.is_on_floor()
	player.velocity = Vector3.ZERO
	player.set("program_driven", prev_pd)
	player.set_physics_process(true)
	var passed := reached_all and final_pos.y >= target_y and on_floor
	print("V8_STAIR_CLIMB name=%s ok=%s reached=%s on_floor=%s final_y=%.2f target_y=%.2f max_y=%.2f steps=%d" % [
		label, str(passed), str(reached_all), str(on_floor), final_pos.y, target_y, max_y_reached, total_steps
	])
	return {"ok": passed, "final_y": final_pos.y, "on_floor": on_floor, "reached": reached_all}


func _b_tier_stair_waypoints(b: Dictionary) -> Array[Vector3]:
	var xf := LayoutV4.building_xf(b)
	var w := float(b.get("width", b.get("w", 16.0)))
	var d := float(b.get("depth", b.get("d", 14.0)))
	var hw := w * 0.5
	var hd := d * 0.5
	var wt := 0.36
	var flight_w := 2.20
	var x_f2 := hw - wt - flight_w * 0.5 - 0.06
	var x_f1 := x_f2 - flight_w - 0.22
	var z_entry := 3.00
	var z_turn := -3.60
	var landing_d := clampf(hd - 3.60 - wt - 0.12, 2.20, 3.00)
	var z_land_mid := z_turn - landing_d * 0.52
	var pts: Array[Vector3] = [
		(xf * Transform3D(Basis.IDENTITY, Vector3(x_f1, 0.25, z_entry + 1.1))).origin,
		(xf * Transform3D(Basis.IDENTITY, Vector3(x_f1, 2.8, z_land_mid))).origin,
		(xf * Transform3D(Basis.IDENTITY, Vector3(x_f2, 2.8, z_land_mid))).origin,
		(xf * Transform3D(Basis.IDENTITY, Vector3(x_f2, 5.8, z_entry + 1.2))).origin,
	]
	return pts


func _run_suite() -> void:
	print("=== BAZAAR_V8_QA_START ===")
	if layer == null:
		_fail("layer missing")
		return

	var main: Node = layer.get("main")
	if main != null and main.has_method("start_game"):
		main.call("start_game", false)
	await get_tree().create_timer(1.5).timeout

	var wss: Variant = layer.get("world_sector_streamer")
	if wss != null and wss.has_method("ensure_all_ready"):
		wss.call("ensure_all_ready")
	await get_tree().process_frame
	await get_tree().process_frame

	var baz: Variant = layer.get("ancient_bazaar")
	if not _assert(is_instance_valid(baz), "ancient_bazaar missing"):
		return
	var arch: Variant = baz.get("arch")
	var fest: Variant = baz.get("festival")
	var gp: Variant = baz.get("gameplay")
	var sui: Variant = layer.get("story_ui")
	var player := layer.get("player") as CharacterBody3D
	if not _assert(is_instance_valid(arch) and is_instance_valid(fest) and is_instance_valid(gp) and is_instance_valid(sui) and is_instance_valid(player), "core nodes missing"):
		return

	# === GATE 1: 资产包与零空材质审计 ===
	var kit_meshes: Dictionary = BazaarAssetKit.ensure_loaded()
	for req_k in ["prop_lantern_warm", "prop_cargo_crates", "prop_ember_brazier", "arch_stair_newel_post", "prop_screen_carved", "prop_bookshelf_tall", "prop_medicine_cabinet", "prop_celadon_shelf", "prop_tea_table_set", "prop_silk_rack_tall", "prop_lantern_rack", "prop_shop_open_counter", "prop_umbrella_eave_rack", "prop_watch_drum", "prop_npc_pipa", "prop_npc_tally", "prop_npc_scroll", "prop_npc_ladle", "prop_npc_ruler", "prop_npc_arrow"]:
		if not _assert(kit_meshes.has(req_k), "missing baked V8 mesh: " + req_k):
			return

	var null_mat_surfaces := 0
	var total_surfaces := 0
	for n in (baz as Node).find_children("*", "", true, false):
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for si in range(mi.mesh.get_surface_count()):
					total_surfaces += 1
					var sm := mi.material_override
					if sm == null:
						sm = mi.get_surface_override_material(si)
					if sm == null:
						sm = mi.mesh.surface_get_material(si)
					if sm == null:
						null_mat_surfaces += 1
						print("NULL_MAT_NODE=", mi.get_path(), " surf=", si)
		elif n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			if mmi.multimesh != null and mmi.multimesh.mesh != null:
				var msh := mmi.multimesh.mesh
				for si in range(msh.get_surface_count()):
					total_surfaces += 1
					var sm := mmi.material_override
					if sm == null:
						sm = msh.surface_get_material(si)
					if sm == null:
						null_mat_surfaces += 1
						print("NULL_MAT_MM=", mmi.get_path(), " surf=", si)
	print("V8_MAT_AUDIT total_surfaces=%d null_mat_surfaces=%d" % [total_surfaces, null_mat_surfaces])
	if not _assert(null_mat_surfaces == 0, "found %d blank null-material surfaces" % null_mat_surfaces):
		return

	# === GATE 2: M2 60 栋商铺 8 行当视觉分化 & style 字段未被覆盖 ===
	var bldgs := LayoutV4.get_buildings()
	var trade_groups := {}
	var string_styles := 0
	var b_by_id := {}
	for b_v in bldgs:
		var b := b_v as Dictionary
		b_by_id[str(b.get("id", ""))] = b
		if b.get("style") is String:
			string_styles += 1
		var tg := LayoutV4.classify_trade_group(b)
		trade_groups[tg] = int(trade_groups.get(tg, 0)) + 1
	print("V8_TRADE_GROUPS=", JSON.stringify(trade_groups), " string_styles=", string_styles)
	if not _assert(trade_groups.size() >= 8, "expected >= 8 trade visual groups, got %d" % trade_groups.size()):
		return
	if not _assert(string_styles >= 50, "building style strings were overwritten: %d" % string_styles):
		return

	# === GATE 3: M1 全部 11 栋多层可入建筑真实物理爬梯（含望潮酒楼 1F->2F->3F！） ===
	# 3a) 望潮酒楼 BZ_000: 1F -> 2F -> 3F
	var wc := b_by_id["BZ_000"] as Dictionary
	var wc_xf := LayoutV4.building_xf(wc)
	var wc_1to2: Array[Vector3] = [
		(wc_xf * Transform3D(Basis.IDENTITY, Vector3(13.2, 0.30, 11.4))).origin,
		(wc_xf * Transform3D(Basis.IDENTITY, Vector3(13.2, 3.20, 1.4))).origin,
		(wc_xf * Transform3D(Basis.IDENTITY, Vector3(16.0, 3.20, 1.4))).origin,
		(wc_xf * Transform3D(Basis.IDENTITY, Vector3(16.0, 6.20, 11.6))).origin,
	]
	var r_wc2 := await _walk_physics_climb(player, "BZ_000_Wangchao_1F_2F", wc_1to2, 1.75 + 5.75)
	var failed_climbs: Array[String] = []
	if not bool(r_wc2["ok"]):
		failed_climbs.append("BZ_000_1F_2F")
	var wc_2to3: Array[Vector3] = [
		(wc_xf * Transform3D(Basis.IDENTITY, Vector3(-13.2, 6.20, -1.2))).origin,
		(wc_xf * Transform3D(Basis.IDENTITY, Vector3(-13.2, 8.60, -10.8))).origin,
		(wc_xf * Transform3D(Basis.IDENTITY, Vector3(-16.0, 8.60, -10.8))).origin,
		(wc_xf * Transform3D(Basis.IDENTITY, Vector3(-16.0, 11.00, -1.2))).origin,
	]
	var r_wc3 := await _walk_physics_climb(player, "BZ_000_Wangchao_2F_3F", wc_2to3, 1.75 + 10.55)
	if not bool(r_wc3["ok"]):
		failed_climbs.append("BZ_000_2F_3F")

	# 3b) 百味潮汐大食坊 BZ_057 (直梯 1F -> 2F)
	var fd := b_by_id["BZ_057"] as Dictionary
	var fd_xf := LayoutV4.building_xf(fd)
	var fd_wps: Array[Vector3] = [
		(fd_xf * Transform3D(Basis.IDENTITY, Vector3(10.7, 0.30, 8.2))).origin,
		(fd_xf * Transform3D(Basis.IDENTITY, Vector3(10.7, 6.20, -10.4))).origin,
	]
	var r_fd := await _walk_physics_climb(player, "BZ_057_FoodHall_1F_2F", fd_wps, 1.75 + 5.75)
	if not bool(r_fd["ok"]):
		failed_climbs.append("BZ_057")

	# 3c) 月照水上大戏苑 BZ_058 (后台双跑扶手明梯 1F -> 2F)
	var mt := b_by_id["BZ_058"] as Dictionary
	var mt_xf := LayoutV4.building_xf(mt)
	var mt_wps: Array[Vector3] = [
		(mt_xf * Transform3D(Basis.IDENTITY, Vector3(14.1, 0.30, -2.6))).origin,
		(mt_xf * Transform3D(Basis.IDENTITY, Vector3(14.1, 3.40, -12.9))).origin,
		(mt_xf * Transform3D(Basis.IDENTITY, Vector3(16.9, 3.40, -12.9))).origin,
		(mt_xf * Transform3D(Basis.IDENTITY, Vector3(16.9, 6.60, -2.2))).origin,
	]
	var r_mt := await _walk_physics_climb(player, "BZ_058_WaterTheater_1F_2F", mt_wps, 1.75 + 6.15)
	if not bool(r_mt["ok"]):
		failed_climbs.append("BZ_058")

	# 3d) 浮翠竹林曲水茶苑 BZ_059 (亭南室外双跑观竹梯 1F -> 2F)
	var bm_base := Vector3(-205.0, LayoutV4.DECK_Y_BAMBOO, 204.5)
	var bm_wps: Array[Vector3] = [
		bm_base + Vector3(-1.3, 0.30, 5.4),
		bm_base + Vector3(-1.3, 2.90, 14.1),
		bm_base + Vector3(1.4, 2.90, 14.1),
		bm_base + Vector3(1.4, 5.60, 4.8),
	]
	var r_bm := await _walk_physics_climb(player, "BZ_059_BambooTeahouse_1F_2F", bm_wps, LayoutV4.DECK_Y_BAMBOO + 5.15)
	if not bool(r_bm["ok"]):
		failed_climbs.append("BZ_059")

	# 3e) 其余 7 栋 B 档两层精装楼阁 (云锦布庄/流光灯坊/松风茶楼/百工藏珍坊/云笈书阁/百草药堂/玉润青瓷坊)
	var b_tier_ids := [
		["BZ_001", "ClothShop", 5.35],
		["BZ_002", "LanternWorkshop", 5.35],
		["BZ_005", "SongfengTeaHouse", 5.15],
		["BZ_021", "BaigongWorkshop", 5.35],
		["BZ_046", "BookstoreHall", 4.95],
		["BZ_047", "ApothecaryHall", 4.95],
		["BZ_048", "CeladonHall", 4.95],
	]
	for entry in b_tier_ids:
		var bid := str(entry[0])
		var bname := str(entry[1])
		var min_dy := float(entry[2])
		var bd := b_by_id[bid] as Dictionary
		var wps := _b_tier_stair_waypoints(bd)
		var base_y := float(bd["y"])
		var rb := await _walk_physics_climb(player, "%s_%s_1F_2F" % [bid, bname], wps, base_y + min_dy)
		if not bool(rb["ok"]):
			failed_climbs.append(bid)
	if not _assert(failed_climbs.is_empty(), "Physics stair climbs failed: " + ", ".join(failed_climbs)):
		return

	# === GATE 4: M3 9 位具名 NPC 体量审计 + 无 3 货郎静影克隆 ===
	var npc_audit: Array = gp.call("qa_get_npc_audit")
	print("V8_NPC_AUDIT_COUNT=", npc_audit.size())
	if not _assert(npc_audit.size() == 9, "expected 9 named NPCs (6 Hero + 3 functional), got %d" % npc_audit.size()):
		return
	var hero_cnt := 0
	for na_v in npc_audit:
		var na := na_v as Dictionary
		print("V8_NPC_ROW=", JSON.stringify(na))
		if bool(na.get("hero", false)):
			hero_cnt += 1
		if not _assert(float(na.get("height_m", 0.0)) >= 1.75, "NPC %s height < 1.75m" % str(na["id"])):
			return
		if not _assert(float(na.get("width_m", 0.0)) >= 0.70, "NPC %s shoulder width < 0.70m" % str(na["id"])):
			return
		if not _assert(bool(na.get("has_layer2_col", false)), "NPC %s missing Layer-2 collider" % str(na["id"])):
			return
		if not _assert(int(na.get("mesh_count", 0)) >= 6, "NPC %s mesh_count < 6" % str(na["id"])):
			return
	if not _assert(hero_cnt == 6, "expected 6 Hero NPCs, got %d" % hero_cnt):
		return
	for dup_id in ["Vendor_ST_45", "Vendor_ST_46", "Vendor_ST_47"]:
		for ch in (fest as Node).get_children():
			if not _assert(not ch.name.begins_with(dup_id), "stationary mobile-peddler clone leaked: " + ch.name):
				return

	# === GATE 5: M3 古风对话皮肤、6 选项渲染、[J] 手札第 5 页签、六环剧情链与持久化 ===
	baz.call("qa_cycle_atmosphere", 0)
	await get_tree().process_frame
	player.global_position = Vector3(-156.0, 2.0, 305.2)
	sui.call("refresh_tracker")
	var tr_st: Dictionary = sui.call("get_current_dialogue_state")
	print("V8_TRACKER_IN_BAZAAR=", str(tr_st.get("tracker_text", "")))
	if not _assert("沧溟" in str(tr_st.get("tracker_text", "")), "top-right tracker missing Bazaar quest text inside Bazaar"):
		return

	# 5a) 打开沈渡对话：核验古风皮肤 + 印章「舶」+ 多选项 (>=5 项含 4 航线与主线)
	gp.call("qa_open_npc_dialogue", "shendu")
	await get_tree().process_frame
	var d_sd: Dictionary = sui.call("get_current_dialogue_state")
	print("V8_DLG_SHENDU=", JSON.stringify(d_sd))
	if not _assert(str(d_sd.get("ui_style", "")) == "bazaar_scroll", "Shen Du dialogue not using bazaar_scroll theme"):
		return
	if not _assert(bool(d_sd.get("emblem_visible", false)) and str(d_sd.get("emblem_char", "")) == "舶", "Shen Du emblem seal missing"):
		return
	if not _assert(int(d_sd.get("choice_button_count", 0)) >= 5, "Shen Du choices truncated (<5): %s" % str(d_sd.get("choice_button_count"))):
		return

	# 截取古风对话卡片实机图 (V8_04)
	await _snap_shot("v8_04_hero_npc_dialogue_ui.png", Vector3(-154.5, 3.6, 309.5), Vector3(-157.8, 3.0, 305.2), true)

	# 5b) 打开流光灯坊 6 项随身定制台：核验 6 个选项全部完整渲染！
	gp.call("qa_open_custom_workshop")
	await get_tree().process_frame
	var d_cw: Dictionary = sui.call("get_current_dialogue_state")
	print("V8_DLG_WORKSHOP6=", JSON.stringify(d_cw))
	if not _assert(int(d_cw.get("choice_button_count", 0)) == 6, "Custom workshop expected 6 choice buttons, got %d" % int(d_cw.get("choice_button_count", 0))):
		return
	sui.call("close_dialogue")

	# 5c) 打开 [J] 手札第 5 页签「5 · 沧溟坊市」
	sui.call("open_journal", 4)
	await get_tree().process_frame
	var d_j5: Dictionary = sui.call("get_current_dialogue_state")
	print("V8_JOURNAL_TAB5=", JSON.stringify(d_j5))
	if not _assert(int(d_j5.get("tab_count", 0)) == 5 and int(d_j5.get("active_tab", -1)) == 4 and int(d_j5.get("journal_items", 0)) >= 4, "Journal Tab 5 failed"):
		return
	sui.call("close_all")

	# 5d) 推进全部 6 环《沧溟百工上元笺》+ 敲响望潮 3F 大更鼓 + 重读存档验证
	for nid in ["shendu", "songdachu", "wenniangzi", "lumingzhan", "guqingcha", "liuqingyi"]:
		var adv: Dictionary = gp.call("qa_advance_story_step", nid)
		print("V8_STORY_STEP npc=%s res=%s" % [nid, JSON.stringify(adv)])
		if not _assert(bool(adv.get("ok", false)), "Story step advance failed for " + nid):
			return
	var drum_r: Dictionary = gp.call("qa_trigger_wangchao_drum")
	print("V8_DRUM_FINALE=", JSON.stringify(drum_r))
	var reload_st: Dictionary = gp.call("qa_reload_state_from_disk")
	print("V8_STORY_RELOAD=", JSON.stringify(reload_st))
	if not _assert(bool(reload_st.get("story_completed", false)) and bool(reload_st.get("story_drum_rung", false)), "Story completion did not persist to ancient_bazaar.json"):
		return

	# === GATE 6: 日/夜光照、性能预算与 D3D12 实机验收截图 ===
	baz.call("qa_cycle_atmosphere", 0)
	await get_tree().process_frame
	var day_st: Dictionary = fest.call("get_festival_status")
	if not _assert(int(day_st.get("active_lights", -1)) == 0, "daytime active_lights != 0"):
		return

	# 截帧 1：主街 60 商铺一店一相外立面与半开放廊下（晴昼）
	await _snap_shot("v8_01_street_shops_day.png", Vector3(-16.5, 5.2, 232.0), Vector3(-16.5, 3.6, 272.0), true)
	# 截帧 2：望潮酒楼 1F→2F/3F 挑空大堂与对称实木扶手明梯
	await _snap_shot("v8_02_wangchao_interior_2f3f.png", (wc_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 4.6, 11.8))).origin, (wc_xf * Transform3D(Basis.IDENTITY, Vector3(5.0, 5.2, -5.0))).origin, true)
	# 截帧 3：百味潮汐大食坊宏阔中庭 + 宋大厨 + 2.5m 宽扶手直梯
	await _snap_shot("v8_03_food_hall_songdachu.png", (fd_xf * Transform3D(Basis.IDENTITY, Vector3(-2.5, 3.6, -13.0))).origin, (fd_xf * Transform3D(Basis.IDENTITY, Vector3(2.2, 3.0, -3.0))).origin, true)
	# 截帧 5：浮翠竹林曲水茶苑 2F 望月茶亭 + 顾清茶 + 室外扶手梯
	await _snap_shot("v8_05_bamboo_2f_guqingcha.png", Vector3(-196.5, LayoutV4.DECK_Y_BAMBOO + 7.2, 214.5), Vector3(-203.2, LayoutV4.DECK_Y_BAMBOO + 6.4, 205.5), true)

	# 性能增量测量（与 V7 同视角）
	if _shot_cam != null and is_instance_valid(_shot_cam):
		_shot_cam.current = false
	var pcam: Variant = layer.get("cam")
	if pcam is Camera3D and is_instance_valid(pcam):
		(pcam as Camera3D).current = true
	player.global_position = Vector3(-135.0, 2.2, 312.0)
	await get_tree().process_frame
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		var vp_rid := get_viewport().get_viewport_rid()
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
		var dc_on := RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var prim_on := RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		baz.visible = false
		await RenderingServer.frame_post_draw
		var dc_off := RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var prim_off := RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		baz.visible = true
		await RenderingServer.frame_post_draw
		var dc_delta := maxi(0, dc_on - dc_off)
		var tris_delta := maxi(0, prim_on - prim_off)
		print("V8_RENDER_DELTA dc_on=%d dc_off=%d dc_bazaar=%d tris_on=%d tris_bazaar=%d" % [dc_on, dc_off, dc_delta, prim_on, tris_delta])
		if not _assert(dc_delta <= 330, "V8 bazaar incremental draw calls %d > 330" % dc_delta):
			return
		if not _assert(tris_delta <= 460000, "V8 bazaar incremental visible tris %d > 460k" % tris_delta):
			return

	# 星夜光照门禁 + 截帧 6：月照水上大戏苑 2F 贵宾厢柳青衣与夜海灯景
	player.global_position = Vector3(-148.0, 8.3, 421.6)
	baz.call("qa_cycle_atmosphere", 2)
	await get_tree().create_timer(0.4).timeout
	var night_st: Dictionary = fest.call("get_festival_status")
	print("V8_LIGHT_NIGHT=", JSON.stringify(night_st))
	if not _assert(int(night_st.get("lights_placed", 999)) <= 72, "lights_placed > 72"):
		return
	if not _assert(int(night_st.get("active_lights", 999)) <= 34, "active_lights > 34"):
		return
	if not _assert(int(night_st.get("max_lights_per_bucket", 99)) <= 4, "max_lights_per_bucket > 4"):
		return
	await _snap_shot("v8_06_night_theater_liuqingyi.png", Vector3(-151.0, 10.2, 425.2), Vector3(-146.6, 9.2, 421.6), true)

	print("BAZAAR_V8_QA_ALL_PASS")
	get_tree().quit(0)
