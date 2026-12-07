extends Node3D
## 《海风星图 · 寻光之旅》核心剧情与驻地 NPC 管理器。
## - 构建 6 位驻地角色（含青岚东崖与望月屿双位星遥，精致方体比例 + 专属服饰/帽冠/手持道具）
## - 地面射线动态贴地（|npc_y - phys_y| <= 0.05m）、待机呼吸、近距面向玩家、头顶 !/?/★ 状态浮标
## - 管理 5 章主线、2-3 选温情对话分支、昼夜晴雨与交通/五路登空方式感知、8 处实拍机位与 5 条悠闲送件
## - 独立存档：user://save/renewal_v1/story_journal.json（不改动任何原版存档或字节码）

signal dialogue_requested(payload: Dictionary)
signal quest_state_changed()
signal toast_requested(text: String)
signal celebration_triggered()

const DATA_PATH := "res://data/renewal/npc_story_data.json"
const SAVE_DIR := "user://save/renewal_v1"
const SAVE_PATH := "user://save/renewal_v1/story_journal.json"
const INTERACT_RADIUS := 3.6
const FACE_PLAYER_RADIUS := 7.8
const ANIMATE_RADIUS := 56.0
const SNAP_CHECK_RADIUS := 125.0
const POLL_INTERVAL := 0.20
const TRANSPORT_MEMORY_SEC := 25.0

const WEATHER_LABELS: Dictionary = {
	"sunny": "晴日 · 微风",
	"sunset": "夕阳 · 晚霞",
	"night": "星夜 · 暖灯",
	"rain": "细雨 · 清岚"
}

const TRANSPORT_LABELS: Dictionary = {
	"walk": "步行漫游",
	"bike": "海风单车",
	"scooter": "海湾观光车",
	"boat": "海湾小船"
}

const SKY_ENTRY_LABELS: Dictionary = {
	"sky_ferry": "云崖缆车",
	"sky_glider": "北岭滑翔光柱",
	"sky_whale": "星海云鲸",
	"travel_play": "御剑飞行",
	"sky_expansion": "海镜水门"
}

var layer: Node = null
var player: CharacterBody3D = null

var _data: Dictionary = {}
var _npc_defs: Dictionary = {}          # npc_id -> Dictionary
var _chapter_defs: Array[Dictionary] = []
var _photo_defs: Array[Dictionary] = []
var _delivery_defs: Array[Dictionary] = []
var _prism_defs: Array[Dictionary] = []

var _npc_instances: Array[Dictionary] = []   # {id, variant, root, anim_root, marker_lbl, name_lbl, base_pos, base_yaw, snapped, phase}
var _prism_nodes: Dictionary = {}            # prism_id -> Node3D
var _beacon_root: Node3D = null
var _beacon_mmi: MultiMeshInstance3D = null
var _beacon_mm: MultiMesh = null
var _beacon_points: Array[Vector3] = []

var _dialogue_open: bool = false
var _active_npc_id: String = ""
var _active_node_id: String = ""

var _state: Dictionary = {}
var _poll_accum: float = 0.0
var _snap_accum: float = 0.0
var _anim_time: float = 0.0
var _wheel_was_riding: bool = false
var _wheel_ride_accum: float = 0.0
var _recent_transport: String = "walk"
var _recent_transport_timer: float = 0.0
var _pending_sky_entry: String = ""
var _debug_transport: String = ""
var _debug_sky_entry: String = ""
var _vehicle_root_cache: Node = null
var _vehicle_cache_checked: bool = false
var _mat_cache: Dictionary = {}
var _ready_done: bool = false
var _guidance_enabled: bool = true
var _tracked_quest_id: String = ""
var _chime_player: AudioStreamPlayer = null
var _chime_wav: AudioStreamWAV = null
var _hotkey_owner: Node = null


class GuidanceHotkeyOwner extends Node:
	var story: Node = null

	func _input(event: InputEvent) -> void:
		if story == null or not is_instance_valid(story):
			return
		if not (event is InputEventKey):
			return
		var ke: InputEventKey = event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		if ke.keycode == KEY_N or ke.physical_keycode == KEY_N:
			if story.has_method("handle_guidance_hotkey"):
				if bool(story.call("handle_guidance_hotkey")):
					get_viewport().set_input_as_handled()


func setup(owner_layer: Node) -> void:
	if _ready_done:
		return
	layer = owner_layer
	if layer != null:
		var p_v: Variant = layer.get("player")
		if p_v is CharacterBody3D:
			player = p_v as CharacterBody3D
	_load_data()
	_init_default_state()
	_load_journal()
	_build_npcs()
	_build_star_prisms()
	_build_delivery_beacons()
	_sync_external_progress(true)
	_refresh_npc_markers()
	_refresh_delivery_beacons()
	_sync_stardust_visual()
	_build_quest_chime()
	_mount_hotkey_owner()
	_ready_done = true
	print("NPC_STORY ready npcs=%d chapters=%d photos=%d deliveries=%d" % [
		_npc_instances.size(), _chapter_defs.size(), _photo_defs.size(), _delivery_defs.size()
	])


# ----------------------------------------------------------------
# Public API Contract (shared with @story-ui & @photo-camera)
# ----------------------------------------------------------------

func is_dialogue_open() -> bool:
	return _dialogue_open


func set_dialogue_open(v: bool) -> void:
	_dialogue_open = v
	if not v:
		_active_npc_id = ""
		_active_node_id = ""


func _mount_hotkey_owner() -> void:
	if _hotkey_owner != null and is_instance_valid(_hotkey_owner):
		return
	if get_tree() == null or get_tree().root == null:
		return
	var hk: GuidanceHotkeyOwner = GuidanceHotkeyOwner.new()
	hk.name = "GuidanceHotkeyOwner"
	hk.story = self
	_hotkey_owner = hk
	get_tree().root.call_deferred("add_child", hk)


func _exit_tree() -> void:
	if _hotkey_owner != null and is_instance_valid(_hotkey_owner):
		_hotkey_owner.queue_free()
		_hotkey_owner = null


func handle_guidance_hotkey() -> bool:
	if not _ready_done or player == null:
		return false
	if _is_guidance_hotkey_blocked():
		return false
	toggle_guidance()
	return true


func is_guidance_enabled() -> bool:
	return _guidance_enabled


func set_guidance_enabled(v: bool) -> void:
	_guidance_enabled = v
	_refresh_delivery_beacons()
	if layer != null:
		var rg: Variant = layer.get("road_guidance")
		if rg is Node and is_instance_valid(rg) and rg.has_method("set_guidance_visible"):
			rg.call("set_guidance_visible", _guidance_enabled)
	refresh_guidance()
	quest_state_changed.emit()
	toast_requested.emit("金色星光指引已开启（按 N 隐藏）" if _guidance_enabled else "金色星光指引已隐藏（按 N 恢复）")


func toggle_guidance() -> void:
	set_guidance_enabled(not _guidance_enabled)


func refresh_guidance() -> void:
	if layer != null:
		var rg: Variant = layer.get("road_guidance")
		if rg is Node and is_instance_valid(rg) and rg.has_method("refresh_route"):
			rg.call("refresh_route")


func accept_chapter(cid: String) -> bool:
	var chs: Dictionary = _state.get("chapters", {}) as Dictionary
	if not chs.has(cid):
		return false
	var c_dict: Dictionary = chs[cid] as Dictionary
	c_dict["accepted"] = true
	if cid == "prologue":
		_mark_step_done("prologue", "talk_linxi")
	elif cid == "ch1_wheel":
		_mark_step_done("ch1_wheel", "talk_azhe")
	elif cid == "ch2_islands":
		_mark_step_done("ch2_islands", "visit_suhe")
	elif cid == "ch3_fairy":
		_mark_step_done("ch3_fairy", "talk_qinglan")
		_sync_external_progress(true)
	elif cid == "ch4_finale":
		if player != null and player.global_position.y >= 85.0:
			_mark_step_done("ch4_finale", "ascend_sky")
			_mark_step_done("ch4_finale", "talk_xingyao_sky")
	_tracked_quest_id = cid
	_state["active_delivery_id"] = ""
	_play_chime()
	save_journal()
	_refresh_delivery_beacons()
	_refresh_npc_markers()
	refresh_guidance()
	quest_state_changed.emit()
	var cdef: Dictionary = _find_chapter_def(cid)
	var cname: String = str(cdef.get("title", cid))
	_show_dock_banner("✦ 已接取委托", cname)
	toast_requested.emit("已接取委托：《%s》" % cname)
	return true


func set_active_tracked_quest(quest_id: String) -> bool:
	if quest_id.is_empty():
		return false
	if not _find_delivery_def(quest_id).is_empty():
		return start_delivery(quest_id)
	var cdef: Dictionary = _find_chapter_def(quest_id)
	if cdef.is_empty():
		return false
	_tracked_quest_id = quest_id
	_state["active_delivery_id"] = ""
	_refresh_delivery_beacons()
	_refresh_npc_markers()
	refresh_guidance()
	quest_state_changed.emit()
	toast_requested.emit("已切换指引目标：%s" % str(cdef.get("title", quest_id)))
	return true


func get_active_guidance_state() -> Dictionary:
	var active_del: String = str(_state.get("active_delivery_id", ""))
	if not active_del.is_empty():
		var ddef: Dictionary = _find_delivery_def(active_del)
		if not ddef.is_empty():
			var to_id: String = str(ddef.get("to_npc", ""))
			var to_pos: Vector3 = get_npc_ground_pos(to_id)
			if to_pos == Vector3.ZERO:
				to_pos = Vector3(-416.0, 4.0, 266.0)
			return {
				"active": true,
				"enabled": _guidance_enabled,
				"quest_id": active_del,
				"kind": "delivery",
				"title": str(ddef.get("title", active_del)),
				"step_label": "送至：" + _npc_name(to_id),
				"waypoints": [{"pos": to_pos, "label": _npc_name(to_id), "kind": "target"}],
			}

	var cid: String = _resolve_tracked_chapter_id()
	if cid.is_empty():
		return {"active": false, "enabled": _guidance_enabled, "quest_id": "", "kind": "chapter", "title": "", "step_label": "", "waypoints": []}

	var cdef: Dictionary = _find_chapter_def(cid)
	var wps: Array[Dictionary] = _resolve_chapter_waypoints(cid)
	var step_lbl: String = str(cdef.get("title", cid))
	if not wps.is_empty():
		step_lbl = str(wps[wps.size() - 1].get("label", step_lbl))
	return {
		"active": not wps.is_empty(),
		"enabled": _guidance_enabled,
		"quest_id": cid,
		"kind": "chapter",
		"title": str(cdef.get("title", cid)),
		"step_label": step_lbl,
		"waypoints": wps,
	}


func _find_chapter_def(cid: String) -> Dictionary:
	for cd in _chapter_defs:
		if str(cd.get("id", "")) == cid:
			return cd
	return {}


func _resolve_tracked_chapter_id() -> String:
	if not _tracked_quest_id.is_empty() and not _find_chapter_def(_tracked_quest_id).is_empty():
		return _tracked_quest_id
	for cid in ["ch1_wheel", "ch2_islands", "ch3_fairy", "ch4_finale", "prologue"]:
		var chs: Dictionary = _state.get("chapters", {}) as Dictionary
		if chs.has(cid):
			var cd: Dictionary = chs[cid] as Dictionary
			if bool(cd.get("accepted", false)) and not bool(cd.get("completed", false)):
				return cid
	if not _is_chapter_done("prologue"):
		return "prologue"
	return "ch1_wheel" if not _is_chapter_done("ch1_wheel") else ""


func _resolve_chapter_waypoints(cid: String) -> Array[Dictionary]:
	var ppos: Vector3 = player.global_position if is_instance_valid(player) else Vector3(289.0, 3.7, 248.0)
	match cid:
		"prologue":
			if not _is_step_done("prologue", "talk_linxi"):
				var lp: Vector3 = get_npc_ground_pos("linxi")
				return [{"pos": lp if lp != Vector3.ZERO else Vector3(289.2, 3.7, 247.4), "label": "海风站站长 · 林汐", "kind": "target"}]
			var sp: Vector3 = get_npc_ground_pos("suhe")
			return [{"pos": sp if sp != Vector3.ZERO else Vector3(-72.0, 1.45, 479.5), "label": "萤火森屿 · 苏禾", "kind": "target"}]
		"ch1_wheel":
			if not _is_step_done("ch1_wheel", "talk_azhe"):
				return [{"pos": Vector3(-416.0, 4.0, 266.0), "label": "山海星轮 · 阿哲", "kind": "target"}]
			if not _is_step_done("ch1_wheel", "collect_prisms"):
				var col: Dictionary = _state.get("collected_prisms", {}) as Dictionary
				for pd in _prism_defs:
					var pid: String = str(pd.get("id", ""))
					if not bool(col.get(pid, false)):
						var pp: Vector3 = _arr_to_vec3(pd.get("pos", []) as Array)
						return [{"pos": pp, "label": str(pd.get("title", "星光棱镜")), "kind": "target"}]
			if not _is_step_done("ch1_wheel", "ride_wheel"):
				return [{"pos": Vector3(-420.0, 4.0, 270.0), "label": "山海星轮登车站", "kind": "target"}]
			if not _is_step_done("ch1_wheel", "photo_wheel"):
				return [{"pos": Vector3(-408.0, 4.0, 262.0), "label": "星轮实拍取景位", "kind": "target"}]
			return [{"pos": Vector3(-416.0, 4.0, 266.0), "label": "阿哲（交付印章）", "kind": "target"}]
		"ch2_islands":
			var suhe_pos: Vector3 = Vector3(-72.0, 1.45, 479.5)
			var haiyin: Dictionary = _npc_defs.get("haiyin", {})
			var haiyin_pos := _arr_to_vec3(haiyin.get("pos", [257.5, 0.98, 439.4]))
			if not _is_step_done("ch2_islands", "visit_suhe") or not _is_step_done("ch2_islands", "check_fireflies"):
				return [{"pos": suhe_pos, "label": "萤火森屿 · 苏禾", "kind": "target"}]
			if Vector2(ppos.x - haiyin_pos.x, ppos.z - haiyin_pos.z).length() < 16.0:
				return [{"pos": suhe_pos, "label": "萤火森屿 · 苏禾（跨星潮连桥）", "kind": "target"}]
			return [{"pos": haiyin_pos, "label": "珊瑚岛 · 海音", "kind": "target"}]
		"ch3_fairy":
			if not _is_step_done("ch3_fairy", "talk_qinglan"):
				return [{"pos": Vector3(-664.0, 4.10, 308.0), "label": "云岫仙山 · 青岚", "kind": "target"}]
			if not _is_step_done("ch3_fairy", "photo_fairy"):
				return [{"pos": Vector3(-686.0, 4.80, 344.0), "label": "花海仙泉实拍点", "kind": "target"}]
			if not _is_step_done("ch3_fairy", "celestial_stamps"):
				return [{"pos": Vector3(-740.0, 26.0, 285.0), "label": "云岫三印天梯", "kind": "target"}]
			return [{"pos": Vector3(-664.0, 4.10, 308.0), "label": "青岚（交付印章）", "kind": "target"}]
		"ch4_finale":
			var sky_target: Vector3 = Vector3(512.0, 146.15, -622.0)
			if ppos.y < 85.0:
				var best_pos: Vector3 = Vector3(260.0, 48.35, -304.62)
				var best_name: String = "云崖缆车登空口"
				if layer != null:
					var se_v: Variant = layer.get("sky_expansion")
					if se_v is Node and is_instance_valid(se_v):
						var entries_v: Variant = (se_v as Node).get("sky_entries")
						if entries_v is Array and not (entries_v as Array).is_empty():
							var best_d2: float = INF
							for e_raw in (entries_v as Array):
								if e_raw is Dictionary:
									var ed: Dictionary = e_raw as Dictionary
									var ep: Vector3 = ed.get("from", best_pos) as Vector3
									var d2: float = Vector2(ppos.x - ep.x, ppos.z - ep.z).length_squared()
									if d2 < best_d2:
										best_d2 = d2
										best_pos = ep
										best_name = str(ed.get("name", "登空入口"))
				return [
					{"pos": best_pos, "label": best_name + " · 登空入口", "kind": "sky_entry"},
					{"pos": sky_target, "label": "星河望月屿 · 星遥", "kind": "target"},
				]
			return [{"pos": sky_target, "label": "星河望月屿 · 星遥", "kind": "target"}]
	return []


func _build_quest_chime() -> void:
	_chime_player = AudioStreamPlayer.new()
	_chime_player.name = "QuestChimePlayer"
	add_child(_chime_player)


func _ensure_chime_wav() -> void:
	if _chime_wav != null:
		return
	var rate: int = 22050
	var dur: float = 0.48
	var count: int = int(dur * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.50]
	for i in range(count):
		var t: float = float(i) / float(rate)
		var env: float = sin(PI * minf(1.0, t / 0.02)) * exp(-t * 4.2)
		var sig: float = 0.0
		for k in range(notes.size()):
			var on_t: float = t - float(k) * 0.055
			if on_t >= 0.0:
				sig += sin(TAU * notes[k] * on_t) * exp(-on_t * 3.4) * 0.24
		pcm.encode_s16(i * 2, clampi(int(sig * env * 20000.0), -32767, 32767))
	_chime_wav = AudioStreamWAV.new()
	_chime_wav.mix_rate = rate
	_chime_wav.format = AudioStreamWAV.FORMAT_16_BITS
	_chime_wav.data = pcm


func _play_chime() -> void:
	_ensure_chime_wav()
	if is_instance_valid(_chime_player) and _chime_wav != null:
		_chime_player.stream = _chime_wav
		_chime_player.volume_db = -4.0
		_chime_player.play()


func _show_dock_banner(title_txt: String, sub_txt: String) -> void:
	if layer == null:
		return
	var hd: Variant = layer.get("hud_dock")
	if hd is Node and is_instance_valid(hd) and hd.has_method("show_discovery_banner"):
		hd.call("show_discovery_banner", title_txt, sub_txt)


func get_npc_nodes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for entry in _npc_instances:
		var root_v: Variant = entry.get("root", null)
		if root_v is Node3D and is_instance_valid(root_v):
			out.append(root_v as Node3D)
	return out


func get_npc_ground_pos(npc_id: String) -> Vector3:
	for entry in _npc_instances:
		if str(entry.get("variant", "")) == npc_id or str(entry.get("id", "")) == npc_id:
			var root_v: Variant = entry.get("root", null)
			if root_v is Node3D and is_instance_valid(root_v):
				return (root_v as Node3D).global_position
	return Vector3.ZERO


func set_debug_sky_entry(mode: String) -> void:
	_debug_sky_entry = mode
	if not mode.is_empty() and SKY_ENTRY_LABELS.has(mode):
		_record_sky_arrival_mode(mode)


func set_debug_transport(mode: String) -> void:
	_debug_transport = mode
	if not mode.is_empty() and TRANSPORT_LABELS.has(mode):
		_recent_transport = mode
		_recent_transport_timer = TRANSPORT_MEMORY_SEC


func get_tracker_text() -> String:
	var active_del: String = str(_state.get("active_delivery_id", ""))
	if not active_del.is_empty():
		var ddef: Dictionary = _find_delivery_def(active_del)
		if not ddef.is_empty():
			var to_id: String = str(ddef.get("to_npc", ""))
			var to_name: String = _npc_name(to_id)
			var mode_hint: String = str(ddef.get("suggested_mode", "自由漫游"))
			return "悠闲送件：%s → 交给%s（%s，无倒计时）" % [str(ddef.get("item_name", "明信片")), to_name, mode_hint]

	if bool(_state.get("finale_completed", false)):
		var pc: int = _count_captured_photos()
		var dc: int = _count_completed_deliveries()
		return "《海风星图》全章圆满 · 实拍相册 %d/%d · 回信 %d/%d（可重放庆典）" % [pc, _photo_defs.size(), dc, _delivery_defs.size()]

	if not _is_chapter_done("prologue"):
		if not _is_step_done("prologue", "talk_linxi"):
			return "序章 · 海风起航：在海风站南前庭与站长林汐对话（E / Y）"
		return "序章 · 海风起航：完成一单悠闲送件，把海风明信片交到伙伴手中"

	var stamps: int = _count_region_stamps()
	if stamps < 3:
		var remain: Array[String] = []
		if not _is_chapter_done("ch1_wheel"):
			remain.append("潮汐星轮")
		if not _is_chapter_done("ch2_islands"):
			remain.append("双岛萤海")
		if not _is_chapter_done("ch3_fairy"):
			remain.append("云岫问仙")
		return "区域星图 %d/3（自由顺序）：待访 %s" % [stamps, " / ".join(remain)]

	if not _is_step_done("ch4_finale", "ascend_sky"):
		return "终章 · 五路赴星河：任选缆车/滑翔/云鲸/御剑/水门登东北浮空群岛"
	if not _is_step_done("ch4_finale", "talk_xingyao_sky"):
		return "终章 · 五路赴星河：在星河望月屿中心广场与星遥汇合"
	return "终章 · 五路赴星河：在望月屿按 P 拍下星图合影，启幕流星烟花庆典"


func get_photo_spots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var saved_photos: Dictionary = _state.get("photos", {}) as Dictionary
	for raw in _photo_defs:
		var pid: String = str(raw.get("id", ""))
		var rec: Dictionary = saved_photos.get(pid, {}) as Dictionary if saved_photos.get(pid) is Dictionary else {}
		var ppath: String = str(rec.get("path", ""))
		var spot_arr: Array = raw.get("spot_pos", [0.0, 0.0, 0.0]) as Array
		var look_arr: Array = raw.get("look_target", [0.0, 0.0, 0.0]) as Array
		out.append({
			"id": pid,
			"title": str(raw.get("title", pid)),
			"chapter_id": str(raw.get("chapter_id", "hidden")),
			"is_main": bool(raw.get("is_main", false)),
			"spot_pos": _arr_to_vec3(spot_arr),
			"look_target": _arr_to_vec3(look_arr),
			"fov_deg": float(raw.get("fov_deg", 52.0)),
			"max_dist": float(raw.get("max_dist", 55.0)),
			"hint": str(raw.get("hint", "")),
			"album_caption": str(raw.get("album_caption", "")),
			"captured": not ppath.is_empty(),
			"photo_path": ppath,
			"captured_at": str(rec.get("captured_at", ""))
		})
	return out


func get_map_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var active_del: String = str(_state.get("active_delivery_id", ""))
	var active_del_target: String = ""
	if not active_del.is_empty():
		var ddef: Dictionary = _find_delivery_def(active_del)
		active_del_target = str(ddef.get("to_npc", ""))

	for entry in _npc_instances:
		var npc_id: String = str(entry.get("id", ""))
		var variant: String = str(entry.get("variant", npc_id))
		var root_v: Variant = entry.get("root", null)
		var pos: Vector3 = entry.get("base_pos", Vector3.ZERO) as Vector3
		if root_v is Node3D and is_instance_valid(root_v):
			pos = (root_v as Node3D).global_position
		var def: Dictionary = _npc_defs.get(npc_id, {}) as Dictionary
		var status_icon: String = _compute_npc_status_symbol(npc_id, variant)
		var is_del_target: bool = (npc_id == active_del_target) and (variant != "xingyao_sky" or active_del_target != "xingyao")
		var is_active: bool = is_del_target or status_icon == "!" or status_icon == "?"
		var col: Color = Color.from_string(str(def.get("accent_color", "#f2d68a")), Color(0.95, 0.84, 0.54))
		var lbl: String = str(def.get("name", npc_id))
		if variant == "xingyao_ground":
			lbl = "星遥(东崖)"
		elif variant == "xingyao_sky":
			lbl = "星遥(望月)"
		out.append({
			"id": "npc_" + variant,
			"kind": "delivery_target" if is_del_target else ("quest_target" if is_active else "npc"),
			"npc_id": npc_id,
			"variant": variant,
			"label": lbl,
			"pos": pos,
			"color": col,
			"status": "?" if is_del_target else status_icon,
			"is_active_quest": is_active
		})
	return out


func get_journal_snapshot() -> Dictionary:
	_sync_external_progress(false)
	var weather_key: String = _get_weather_key()
	var transport_key: String = _get_effective_transport_key()
	var sky_key: String = str(_state.get("last_sky_entry", ""))
	var chapters_out: Array[Dictionary] = []
	var ch_notes: Dictionary = _state.get("journal_notes", {}) as Dictionary
	var region_stamps: int = _count_region_stamps()

	for cdef in _chapter_defs:
		var cid: String = str(cdef.get("id", ""))
		var npc_id: String = str(cdef.get("npc_id", ""))
		var status_str: String = _get_chapter_status(cid)
		var steps_out: Array[Dictionary] = []
		var raw_steps: Array = cdef.get("steps", []) as Array
		for s_raw in raw_steps:
			if s_raw is Dictionary:
				var sd: Dictionary = s_raw as Dictionary
				var sid: String = str(sd.get("id", ""))
				var slabel: String = str(sd.get("label", sid))
				if cid == "ch1_wheel" and sid == "collect_prisms":
					var pcnt: int = _count_collected_prisms()
					slabel = "%s（%d/3）" % [slabel, pcnt]
				elif cid == "ch3_fairy" and sid == "celestial_stamps":
					var ccnt: int = _get_celestial_stamp_count()
					slabel = "%s（%d/3）" % [slabel, ccnt]
				steps_out.append({
					"id": sid,
					"label": slabel,
					"done": _is_step_done(cid, sid)
				})
		chapters_out.append({
			"id": cid,
			"title": str(cdef.get("title", cid)),
			"npc_id": npc_id,
			"npc_name": _npc_name(npc_id),
			"status": status_str,
			"stamp_earned": _is_chapter_done(cid),
			"summary": str(cdef.get("summary", "")),
			"journal_note": str(ch_notes.get(cid, "")),
			"steps": steps_out
		})

	var deliveries_out: Array[Dictionary] = []
	var del_state: Dictionary = _state.get("deliveries", {}) as Dictionary
	var active_del: String = str(_state.get("active_delivery_id", ""))
	for ddef in _delivery_defs:
		var did: String = str(ddef.get("id", ""))
		var rec: Dictionary = del_state.get(did, {}) as Dictionary if del_state.get(did) is Dictionary else {}
		var completed: bool = bool(rec.get("completed", false))
		var dstatus: String = "completed" if completed else ("active" if active_del == did else "available")
		var comp_t: String = str(rec.get("transport", ""))
		var from_id: String = str(ddef.get("from_npc", ""))
		var to_id: String = str(ddef.get("to_npc", ""))
		deliveries_out.append({
			"id": did,
			"title": str(ddef.get("title", did)),
			"from_npc": from_id,
			"from_name": _npc_name(from_id),
			"to_npc": to_id,
			"to_name": _npc_name(to_id),
			"suggested_mode": str(ddef.get("suggested_mode", "自由漫游")),
			"status": dstatus,
			"completed_transport": str(TRANSPORT_LABELS.get(comp_t, comp_t)),
			"postcard_title": str(ddef.get("postcard_title", "暖心回信")),
			"postcard_body": str(ddef.get("postcard_body", "")) if completed else "送达后即可拆阅来自伙伴的亲笔回信明信片。"
		})

	var photos_out: Array[Dictionary] = get_photo_spots()
	var card_raw: Dictionary = _data.get("commemorative_card", {}) as Dictionary
	var sigs_out: Array[Dictionary] = []
	var raw_sigs: Array = card_raw.get("signatures", []) as Array
	for sr in raw_sigs:
		if sr is Dictionary:
			var sd2: Dictionary = sr as Dictionary
			sigs_out.append({
				"npc_id": str(sd2.get("npc_id", "")),
				"name": str(sd2.get("name", "")),
				"title": str(sd2.get("title", "")),
				"message": str(sd2.get("message", ""))
			})

	var story_stamps: int = 0
	for cdef2 in _chapter_defs:
		if _is_chapter_done(str(cdef2.get("id", ""))):
			story_stamps += 1

	var finale_done: bool = bool(_state.get("finale_completed", false))
	return {
		"tracker_text": get_tracker_text(),
		"weather_key": weather_key,
		"weather_label": str(WEATHER_LABELS.get(weather_key, "晴日 · 微风")),
		"transport_key": transport_key,
		"transport_label": str(TRANSPORT_LABELS.get(transport_key, "步行漫游")),
		"sky_entry_key": sky_key,
		"sky_entry_label": str(SKY_ENTRY_LABELS.get(sky_key, "")),
		"chapters": chapters_out,
		"region_stamps_count": region_stamps,
		"region_stamps_total": 3,
		"finale_completed": finale_done,
		"photos": photos_out,
		"photos_count": _count_captured_photos(),
		"photos_total": _photo_defs.size(),
		"deliveries": deliveries_out,
		"active_delivery_id": active_del,
		"deliveries_completed": _count_completed_deliveries(),
		"deliveries_total": _delivery_defs.size(),
		"progress": {
			"celestial_stamps": _get_celestial_stamp_count(),
			"celestial_total": 3,
			"sky_journal_count": _get_sky_journal_count(),
			"sky_journal_total": 9,
			"building_vistas_count": _get_building_vistas_count(),
			"building_vistas_total": 3,
			"story_stamps_count": story_stamps,
			"story_stamps_total": _chapter_defs.size()
		},
		"stardust_unlocked": bool(_state.get("stardust_unlocked", false)),
		"stardust_enabled": bool(_state.get("stardust_enabled", false)),
		"celebration_unlocked": bool(_state.get("celebration_unlocked", false)),
		"commemorative_card": {
			"unlocked": finale_done,
			"title": str(card_raw.get("title", "《海风星图 · 寻光留念》六人联名纪念贺卡")),
			"subtitle": str(card_raw.get("subtitle", "")),
			"signatures": sigs_out
		}
	}


func open_npc_dialogue(npc_id: String) -> Dictionary:
	_sync_external_progress(false)
	var clean_id: String = npc_id
	var variant: String = npc_id
	if npc_id == "xingyao_ground" or npc_id == "xingyao_sky":
		clean_id = "xingyao"
	elif npc_id == "xingyao":
		variant = _resolve_xingyao_variant()

	if not _npc_defs.has(clean_id):
		return {"ok": false, "closed": true, "npc_id": clean_id, "text": ""}

	var def: Dictionary = _npc_defs[clean_id] as Dictionary
	var weather_key: String = _get_weather_key()
	var weather_tag: String = str(WEATHER_LABELS.get(weather_key, "晴日 · 微风"))
	var transport_key: String = _get_effective_transport_key()
	var transport_tag: String = str(TRANSPORT_LABELS.get(transport_key, "步行漫游"))
	var w_greetings: Dictionary = def.get("weather_greetings", {}) as Dictionary
	var greeting: String = str(w_greetings.get(weather_key, ""))

	# Check if this NPC is the recipient of an active relaxed delivery!
	var active_del: String = str(_state.get("active_delivery_id", ""))
	if not active_del.is_empty():
		var ddef: Dictionary = _find_delivery_def(active_del)
		if not ddef.is_empty() and str(ddef.get("to_npc", "")) == clean_id:
			var t_replies: Dictionary = def.get("transport_replies", {}) as Dictionary
			var t_reply: String = str(t_replies.get(transport_key, ""))
			var body_del: String = "%s\n\n%s\n\n你把「%s」稳稳送到我手里啦！真好——我写了一张回信明信片，收进你的手札吧。" % [
				greeting, t_reply, str(ddef.get("item_name", "明信片"))
			]
			var node_id_del: String = "delivery_complete:" + active_del
			var payload_del: Dictionary = {
				"ok": true,
				"closed": false,
				"npc_id": variant,
				"npc_name": str(def.get("name", clean_id)),
				"npc_title": str(def.get("title", "")),
				"node_id": node_id_del,
				"weather_tag": weather_tag,
				"transport_tag": transport_tag,
				"greeting": greeting,
				"text": body_del,
				"choices": [
					{"index": 0, "label": "一路风景正好，把这份回信收进手札！", "hint": "收下暖心回信"},
					{"index": 1, "label": "下次顺路再来给你带新消息！", "hint": "收下暖心回信"}
				],
				"accent_color": str(def.get("accent_color", "#4f8ea8")),
				"quest_update": ""
			}
			_dialogue_open = true
			_active_npc_id = variant
			_active_node_id = node_id_del
			dialogue_requested.emit(payload_del)
			return payload_del

	# Determine dialogue group & node based on current quest progress
	var group_key: String = clean_id
	if clean_id == "xingyao":
		group_key = variant
	var node_id: String = _resolve_dialogue_node(clean_id, variant)
	var all_dialogues: Dictionary = _data.get("dialogues", {}) as Dictionary
	var npc_dialogues: Dictionary = all_dialogues.get(group_key, {}) as Dictionary
	var node_def: Dictionary = npc_dialogues.get(node_id, {}) as Dictionary
	if node_def.is_empty():
		return {"ok": false, "closed": true, "npc_id": variant, "text": ""}

	# For Xingyao on Moon Island, prepend 5-mode sky entry recognition!
	var prefix_lines: Array[String] = []
	if not greeting.is_empty():
		prefix_lines.append(greeting)
	if variant == "xingyao_sky":
		var sky_mode: String = _ensure_sky_entry_recorded()
		if not sky_mode.is_empty():
			var sky_replies: Dictionary = def.get("sky_entry_replies", {}) as Dictionary
			var sky_line: String = str(sky_replies.get(sky_mode, ""))
			if not sky_line.is_empty():
				prefix_lines.append(sky_line)
			transport_tag = "登空方式 · " + str(SKY_ENTRY_LABELS.get(sky_mode, sky_mode))
		if _count_region_stamps() >= 3:
			_mark_step_done("ch4_finale", "talk_xingyao_sky")

	var raw_body: String = str(node_def.get("text", ""))
	var full_body: String = ("\n\n".join(prefix_lines) + "\n\n" + raw_body) if not prefix_lines.is_empty() else raw_body

	var choices_out: Array[Dictionary] = []
	var raw_choices: Array = node_def.get("choices", []) as Array
	for i in range(raw_choices.size()):
		if raw_choices[i] is Dictionary:
			var ch: Dictionary = raw_choices[i] as Dictionary
			choices_out.append({
				"index": i,
				"label": str(ch.get("label", "继续")),
				"hint": str(ch.get("hint", ""))
			})

	var commission: Dictionary = {}
	if clean_id == "azhe" and node_id == "intro":
		var c1: Dictionary = _find_chapter_def("ch1_wheel")
		if not _is_chapter_accepted("ch1_wheel"):
			commission = {"chapter_id": "ch1_wheel", "title": str(c1.get("title", "潮汐星轮章")), "summary": str(c1.get("summary", ""))}
	elif clean_id == "suhe" and node_id == "intro":
		var c2: Dictionary = _find_chapter_def("ch2_islands")
		if not _is_chapter_accepted("ch2_islands"):
			commission = {"chapter_id": "ch2_islands", "title": str(c2.get("title", "双岛萤海章")), "summary": str(c2.get("summary", ""))}
	elif clean_id == "qinglan" and node_id == "intro":
		var c3: Dictionary = _find_chapter_def("ch3_fairy")
		if not _is_chapter_accepted("ch3_fairy"):
			commission = {"chapter_id": "ch3_fairy", "title": str(c3.get("title", "云岫问仙章")), "summary": str(c3.get("summary", ""))}
	elif variant == "xingyao_sky" and node_id == "finale_ready":
		var c4: Dictionary = _find_chapter_def("ch4_finale")
		if not _is_chapter_accepted("ch4_finale"):
			commission = {"chapter_id": "ch4_finale", "title": str(c4.get("title", "终章 · 五路赴星河")), "summary": str(c4.get("summary", ""))}

	var payload: Dictionary = {
		"ok": true,
		"closed": false,
		"npc_id": variant,
		"npc_name": str(def.get("name", clean_id)),
		"npc_title": str(def.get("title", "")),
		"node_id": node_id,
		"weather_tag": weather_tag,
		"transport_tag": transport_tag,
		"greeting": greeting,
		"text": full_body,
		"choices": choices_out,
		"commission": commission,
		"accent_color": str(def.get("accent_color", "#4f8ea8")),
		"quest_update": ""
	}
	_dialogue_open = true
	_active_npc_id = variant
	_active_node_id = node_id
	dialogue_requested.emit(payload)
	return payload


func choose_dialogue_option(npc_id: String, node_id: String, option_idx: int) -> Dictionary:
	var clean_id: String = "xingyao" if (npc_id == "xingyao_ground" or npc_id == "xingyao_sky") else npc_id
	var variant: String = npc_id
	if not _npc_defs.has(clean_id):
		_dialogue_open = false
		return {"ok": false, "closed": true, "npc_id": variant, "text": "", "choices": []}
	var def: Dictionary = _npc_defs[clean_id] as Dictionary
	var weather_tag: String = str(WEATHER_LABELS.get(_get_weather_key(), "晴日 · 微风"))
	var transport_key: String = _get_effective_transport_key()
	var transport_tag: String = str(TRANSPORT_LABELS.get(transport_key, "步行漫游"))

	# Special closing step after reading reply
	if node_id == "__reply_done__":
		set_dialogue_open(false)
		return {
			"ok": true,
			"closed": true,
			"npc_id": variant,
			"npc_name": str(def.get("name", clean_id)),
			"npc_title": str(def.get("title", "")),
			"node_id": "__closed__",
			"weather_tag": weather_tag,
			"transport_tag": transport_tag,
			"greeting": "",
			"text": "",
			"choices": [],
			"accent_color": str(def.get("accent_color", "#4f8ea8")),
			"quest_update": ""
		}

	# Special delivery handover completion
	if node_id.begins_with("delivery_complete:"):
		var del_id: String = node_id.substr("delivery_complete:".length())
		var quest_note: String = _complete_delivery(del_id, transport_key)
		var ddef: Dictionary = _find_delivery_def(del_id)
		var postcard_text: String = str(ddef.get("postcard_body", "回信已收进你的《海风星图手札》。"))
		var reply_payload: Dictionary = {
			"ok": true,
			"closed": false,
			"npc_id": variant,
			"npc_name": str(def.get("name", clean_id)),
			"npc_title": str(def.get("title", "")),
			"node_id": "__reply_done__",
			"weather_tag": weather_tag,
			"transport_tag": transport_tag,
			"greeting": "",
			"text": "【已收录暖心回信 · %s】\n\n%s" % [str(ddef.get("postcard_title", "回信")), postcard_text],
			"choices": [{"index": 0, "label": "合上信笺（继续漫游）", "hint": "结束对话"}],
			"accent_color": str(def.get("accent_color", "#4f8ea8")),
			"quest_update": quest_note
		}
		_active_node_id = "__reply_done__"
		return reply_payload

	var group_key: String = variant if clean_id == "xingyao" else clean_id
	var all_dialogues: Dictionary = _data.get("dialogues", {}) as Dictionary
	var npc_dialogues: Dictionary = all_dialogues.get(group_key, {}) as Dictionary
	var node_def: Dictionary = npc_dialogues.get(node_id, {}) as Dictionary
	var raw_choices: Array = node_def.get("choices", []) as Array
	if option_idx < 0 or option_idx >= raw_choices.size() or not (raw_choices[option_idx] is Dictionary):
		set_dialogue_open(false)
		return {"ok": false, "closed": true, "npc_id": variant, "text": "", "choices": []}

	var choice: Dictionary = raw_choices[option_idx] as Dictionary
	var reply_text: String = str(choice.get("reply", ""))
	var journal_note: String = str(choice.get("journal_note", ""))
	var action: String = str(choice.get("action", "close"))
	var quest_update: String = _execute_dialogue_action(clean_id, action, journal_note)

	if reply_text.is_empty():
		set_dialogue_open(false)
		return {
			"ok": true,
			"closed": true,
			"npc_id": variant,
			"npc_name": str(def.get("name", clean_id)),
			"npc_title": str(def.get("title", "")),
			"node_id": "__closed__",
			"weather_tag": weather_tag,
			"transport_tag": transport_tag,
			"greeting": "",
			"text": "",
			"choices": [],
			"accent_color": str(def.get("accent_color", "#4f8ea8")),
			"quest_update": quest_update
		}

	_active_node_id = "__reply_done__"
	return {
		"ok": true,
		"closed": false,
		"npc_id": variant,
		"npc_name": str(def.get("name", clean_id)),
		"npc_title": str(def.get("title", "")),
		"node_id": "__reply_done__",
		"weather_tag": weather_tag,
		"transport_tag": transport_tag,
		"greeting": "",
		"text": reply_text,
		"choices": [{"index": 0, "label": "好的，记在心里啦", "hint": "结束对话"}],
		"accent_color": str(def.get("accent_color", "#4f8ea8")),
		"quest_update": quest_update
	}


func record_photo_taken(photo_id: String, file_path: String) -> Dictionary:
	var spot_def: Dictionary = _find_photo_def(photo_id)
	var is_freestyle: bool = spot_def.is_empty()
	var photos_dict: Dictionary = _state.get("photos", {}) as Dictionary
	var is_new: bool = not photos_dict.has(photo_id)
	var title: String = str(spot_def.get("title", "自由风景抓拍")) if not is_freestyle else "自由风景抓拍"

	if not is_freestyle:
		photos_dict[photo_id] = {
			"path": file_path,
			"captured_at": Time.get_datetime_string_from_system()
		}
		_state["photos"] = photos_dict

	var quest_advanced: bool = false
	if photo_id == "photo_star_wheel":
		if _mark_step_done("ch1_wheel", "photo_wheel"):
			quest_advanced = true
	elif photo_id == "photo_coral_villa":
		if _mark_step_done("ch2_islands", "photo_coral"):
			quest_advanced = true
	elif photo_id == "photo_fairy_spring":
		if _mark_step_done("ch3_fairy", "photo_fairy"):
			quest_advanced = true
	elif photo_id == "photo_moon_island":
		if _count_region_stamps() >= 3:
			_mark_step_done("ch4_finale", "ascend_sky")
			_mark_step_done("ch4_finale", "talk_xingyao_sky")
			_mark_step_done("ch4_finale", "photo_moon")
			_complete_finale()
			quest_advanced = true

	save_journal()
	_refresh_npc_markers()
	refresh_guidance()
	quest_state_changed.emit()
	if quest_advanced:
		_play_chime()
		_show_dock_banner("✦ 阶段进展", "实拍入册：" + title)

	var msg: String = "已收录实拍《%s》！" % title if not is_freestyle else "已保存自由抓拍照片！"
	if not is_new and not is_freestyle:
		msg = "已更新相册照片《%s》！" % title
	toast_requested.emit(msg)
	return {
		"ok": true,
		"photo_id": photo_id,
		"title": title,
		"is_new": is_new,
		"is_freestyle": is_freestyle,
		"quest_advanced": quest_advanced,
		"message": msg
	}


func start_delivery(route_id: String) -> bool:
	var ddef: Dictionary = _find_delivery_def(route_id)
	if ddef.is_empty():
		return false
	_state["active_delivery_id"] = route_id
	_tracked_quest_id = route_id
	_play_chime()
	save_journal()
	_refresh_delivery_beacons()
	_refresh_npc_markers()
	refresh_guidance()
	quest_state_changed.emit()
	_show_dock_banner("✦ 已接取送件", str(ddef.get("title", route_id)))
	toast_requested.emit("已接取悠闲送件：%s（无倒计时，沿金色箭头自由前往）" % str(ddef.get("title", route_id)))
	return true


func toggle_stardust(enabled: bool) -> void:
	_state["stardust_enabled"] = enabled
	if enabled:
		_state["stardust_unlocked"] = true
	save_journal()
	_sync_stardust_visual()
	quest_state_changed.emit()
	toast_requested.emit("金色星尘尾迹已开启" if enabled else "金色星尘尾迹已关闭")


func trigger_celebration() -> void:
	_state["celebration_unlocked"] = true
	save_journal()
	var cel: Node = _get_celebration_node()
	if cel != null and cel.has_method("play_celebration"):
		cel.call("play_celebration")
	celebration_triggered.emit()
	toast_requested.emit("星夜极光 · 望月屿流星雨与礼花烟火庆典启幕！")


func save_journal() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	_state["version"] = 1
	_state["saved_at"] = Time.get_datetime_string_from_system()
	var tmp_path: String = SAVE_PATH + ".tmp"
	var f: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		f = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f == null:
			return
		f.store_string(JSON.stringify(_state, "\t"))
		f.close()
		return
	f.store_string(JSON.stringify(_state, "\t"))
	f.flush()
	var ok: bool = f.get_error() == OK
	f.close()
	if ok:
		if FileAccess.file_exists(SAVE_PATH):
			DirAccess.remove_absolute(SAVE_PATH)
		DirAccess.rename_absolute(tmp_path, SAVE_PATH)


func reload_journal() -> void:
	_init_default_state()
	_load_journal()
	_sync_external_progress(false)
	_refresh_npc_markers()
	_refresh_delivery_beacons()
	_sync_stardust_visual()
	quest_state_changed.emit()


# ----------------------------------------------------------------
# Lifecycle & Throttled Process (zero find_children per frame)
# ----------------------------------------------------------------

func _process(delta: float) -> void:
	if not _ready_done:
		return
	if player == null and layer != null:
		var p_v: Variant = layer.get("player")
		if p_v is CharacterBody3D:
			player = p_v as CharacterBody3D
	if player == null:
		return

	_anim_time += delta
	var ppos: Vector3 = player.global_position

	# 1. Lightweight animation & smooth facing only for nearby NPCs
	for entry in _npc_instances:
		var root_v: Variant = entry.get("root", null)
		if not (root_v is Node3D) or not is_instance_valid(root_v):
			continue
		var root: Node3D = root_v as Node3D
		var dist_sq: float = root.global_position.distance_squared_to(ppos)
		if dist_sq > ANIMATE_RADIUS * ANIMATE_RADIUS:
			continue
		var anim_root: Node3D = entry.get("anim_root") as Node3D
		var phase: float = float(entry.get("phase", 0.0))
		if is_instance_valid(anim_root):
			anim_root.position.y = sin(_anim_time * 2.1 + phase) * 0.018
		var marker_lbl: Label3D = entry.get("marker_lbl") as Label3D
		if is_instance_valid(marker_lbl):
			marker_lbl.position.y = 2.26 + sin(_anim_time * 2.8 + phase) * 0.055
		var target_yaw: float = float(entry.get("base_yaw", 0.0))
		if dist_sq < FACE_PLAYER_RADIUS * FACE_PLAYER_RADIUS:
			var dx: float = ppos.x - root.global_position.x
			var dz: float = ppos.z - root.global_position.z
			if dx * dx + dz * dz > 0.04:
				target_yaw = atan2(dx, dz)
		root.rotation.y = lerp_angle(root.rotation.y, target_yaw, minf(1.0, delta * 5.0))
		var name_lbl: Label3D = entry.get("name_lbl") as Label3D
		if is_instance_valid(name_lbl):
			var base_tag: String = str(entry.get("base_tag", ""))
			var near_tag: String = str(entry.get("near_tag", base_tag))
			var want_text: String = near_tag if dist_sq <= INTERACT_RADIUS * INTERACT_RADIUS else base_tag
			if name_lbl.text != want_text:
				name_lbl.text = want_text

	# 2. Gentle spin on remaining star prisms near player
	for pid_v in _prism_nodes.keys():
		var pid: String = str(pid_v)
		var pnode: Node3D = _prism_nodes[pid] as Node3D
		if is_instance_valid(pnode) and pnode.visible:
			if pnode.global_position.distance_squared_to(ppos) < 3600.0:
				pnode.rotation.y += delta * 1.4
				pnode.position.y = float(pnode.get_meta("base_y", pnode.position.y)) + sin(_anim_time * 2.4) * 0.12

	# 3. Throttled ground snapping when streamed terrain/deck becomes ready
	_snap_accum += delta
	if _snap_accum >= 0.12:
		_snap_accum = 0.0
		_snap_nearby_npcs(ppos)

	# 4. Throttled read-only integration & prism/firefly checks
	_poll_accum += delta
	if _poll_accum >= POLL_INTERVAL:
		var dt_poll: float = _poll_accum
		_poll_accum = 0.0
		_poll_transport_and_sky(dt_poll, ppos)
		_poll_prisms_and_clues(ppos)
		_sync_external_progress(false)


func _input(event: InputEvent) -> void:
	if not _ready_done or player == null:
		return
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode == KEY_N or ke.physical_keycode == KEY_N:
		if _hotkey_owner == null or not is_instance_valid(_hotkey_owner) or not _hotkey_owner.is_inside_tree():
			if handle_guidance_hotkey():
				get_viewport().set_input_as_handled()
		return
	if ke.keycode != KEY_E and ke.keycode != KEY_Y:
		return
	if _dialogue_open or _is_interaction_blocked():
		return
	var nearest_variant: String = _find_nearest_npc_variant(INTERACT_RADIUS)
	if nearest_variant.is_empty():
		return
	var payload: Dictionary = open_npc_dialogue(nearest_variant)
	if bool(payload.get("ok", false)):
		get_viewport().set_input_as_handled()


# ----------------------------------------------------------------
# Data Loading & State Persistence
# ----------------------------------------------------------------

func _load_data() -> void:
	var f: FileAccess = FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_error("NPC_STORY missing data file: " + DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		push_error("NPC_STORY invalid JSON in: " + DATA_PATH)
		return
	_data = parsed as Dictionary

	_npc_defs.clear()
	var raw_npcs: Array = _data.get("npcs", []) as Array
	for item in raw_npcs:
		if item is Dictionary:
			var nd: Dictionary = item as Dictionary
			var nid: String = str(nd.get("id", ""))
			if not nid.is_empty():
				_npc_defs[nid] = nd

	_chapter_defs.clear()
	var raw_ch: Array = _data.get("chapters", []) as Array
	for item in raw_ch:
		if item is Dictionary:
			_chapter_defs.append(item as Dictionary)

	_photo_defs.clear()
	var raw_ph: Array = _data.get("photo_spots", []) as Array
	for item in raw_ph:
		if item is Dictionary:
			_photo_defs.append(item as Dictionary)

	_delivery_defs.clear()
	var raw_del: Array = _data.get("deliveries", []) as Array
	for item in raw_del:
		if item is Dictionary:
			_delivery_defs.append(item as Dictionary)

	_prism_defs.clear()
	var raw_pr: Array = _data.get("star_prisms", []) as Array
	for item in raw_pr:
		if item is Dictionary:
			_prism_defs.append(item as Dictionary)


func _init_default_state() -> void:
	var ch_state: Dictionary = {}
	for cdef in _chapter_defs:
		var cid: String = str(cdef.get("id", ""))
		var step_map: Dictionary = {}
		var raw_steps: Array = cdef.get("steps", []) as Array
		for sr in raw_steps:
			if sr is Dictionary:
				step_map[str((sr as Dictionary).get("id", ""))] = false
		ch_state[cid] = {
			"accepted": cid == "prologue",
			"completed": false,
			"steps": step_map
		}
	_state = {
		"version": 1,
		"chapters": ch_state,
		"journal_notes": {},
		"photos": {},
		"deliveries": {},
		"active_delivery_id": "",
		"collected_prisms": {},
		"last_sky_entry": "",
		"visited_sky_entries": {},
		"stardust_unlocked": false,
		"stardust_enabled": false,
		"celebration_unlocked": false,
		"finale_completed": false
	}


func _load_journal() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var saved: Dictionary = parsed as Dictionary

	var saved_ch: Variant = saved.get("chapters", null)
	if saved_ch is Dictionary:
		var cur_ch: Dictionary = _state["chapters"] as Dictionary
		for cid_v in (saved_ch as Dictionary).keys():
			var cid: String = str(cid_v)
			if cur_ch.has(cid) and (saved_ch as Dictionary)[cid_v] is Dictionary:
				var sc: Dictionary = (saved_ch as Dictionary)[cid_v] as Dictionary
				var tc: Dictionary = cur_ch[cid] as Dictionary
				tc["accepted"] = bool(sc.get("accepted", tc.get("accepted", false)))
				tc["completed"] = bool(sc.get("completed", false))
				var s_steps: Variant = sc.get("steps", null)
				if s_steps is Dictionary:
					var t_steps: Dictionary = tc["steps"] as Dictionary
					for sk_v in (s_steps as Dictionary).keys():
						var sk: String = str(sk_v)
						if t_steps.has(sk):
							t_steps[sk] = bool((s_steps as Dictionary)[sk_v])

	if saved.get("journal_notes") is Dictionary:
		_state["journal_notes"] = (saved.get("journal_notes") as Dictionary).duplicate(true)
	if saved.get("photos") is Dictionary:
		_state["photos"] = (saved.get("photos") as Dictionary).duplicate(true)
	if saved.get("deliveries") is Dictionary:
		_state["deliveries"] = (saved.get("deliveries") as Dictionary).duplicate(true)
	_state["active_delivery_id"] = str(saved.get("active_delivery_id", ""))
	if saved.get("collected_prisms") is Dictionary:
		_state["collected_prisms"] = (saved.get("collected_prisms") as Dictionary).duplicate(true)
	_state["last_sky_entry"] = str(saved.get("last_sky_entry", ""))
	if saved.get("visited_sky_entries") is Dictionary:
		_state["visited_sky_entries"] = (saved.get("visited_sky_entries") as Dictionary).duplicate(true)
	_state["stardust_unlocked"] = bool(saved.get("stardust_unlocked", false))
	_state["stardust_enabled"] = bool(saved.get("stardust_enabled", false))
	_state["celebration_unlocked"] = bool(saved.get("celebration_unlocked", false))
	_state["finale_completed"] = bool(saved.get("finale_completed", false))


# ----------------------------------------------------------------
# NPC Visual Builder (voxel-proportion humanoid + outfits/props)
# ----------------------------------------------------------------

func _build_npcs() -> void:
	var holder: Node3D = Node3D.new()
	holder.name = "StoryNPCs"
	add_child(holder)

	var phase_idx: int = 0
	for npc_id_v in _npc_defs.keys():
		var npc_id: String = str(npc_id_v)
		var def: Dictionary = _npc_defs[npc_id] as Dictionary
		if npc_id == "xingyao":
			var g_pos: Vector3 = _arr_to_vec3(def.get("alt_ground_pos", [535.5, 34.0, -267.5]) as Array)
			var g_yaw: float = deg_to_rad(float(def.get("ground_facing_yaw_deg", 155.0)))
			_spawn_single_npc(holder, npc_id, "xingyao_ground", def, g_pos, g_yaw, float(phase_idx) * 1.1)
			phase_idx += 1
			var s_pos: Vector3 = _arr_to_vec3(def.get("pos", [512.0, 146.15, -622.0]) as Array)
			var s_yaw: float = deg_to_rad(float(def.get("facing_yaw_deg", -75.0)))
			_spawn_single_npc(holder, npc_id, "xingyao_sky", def, s_pos, s_yaw, float(phase_idx) * 1.1)
			phase_idx += 1
		else:
			var b_pos: Vector3 = _arr_to_vec3(def.get("pos", [0.0, 0.0, 0.0]) as Array)
			var b_yaw: float = deg_to_rad(float(def.get("facing_yaw_deg", 0.0)))
			_spawn_single_npc(holder, npc_id, npc_id, def, b_pos, b_yaw, float(phase_idx) * 1.1)
			phase_idx += 1


func _spawn_single_npc(parent: Node3D, npc_id: String, variant: String, def: Dictionary, base_pos: Vector3, base_yaw: float, phase: float) -> void:
	var root: Node3D = Node3D.new()
	root.name = "NPC_" + variant
	root.position = base_pos
	root.rotation.y = base_yaw
	root.set_meta("npc_id", npc_id)
	root.set_meta("npc_variant", variant)
	parent.add_child(root)

	var anim_root: Node3D = Node3D.new()
	anim_root.name = "BodyRoot"
	root.add_child(anim_root)

	var app: Dictionary = def.get("appearance", {}) as Dictionary
	var m_skin: StandardMaterial3D = _get_mat("skin_" + npc_id, Color.from_string(str(app.get("skin", "#f4cfb4")), Color(0.96, 0.81, 0.70)), 0.84)
	var m_hair: StandardMaterial3D = _get_mat("hair_" + npc_id, Color.from_string(str(app.get("hair", "#2b2220")), Color(0.18, 0.14, 0.12)), 0.88)
	var m_coat: StandardMaterial3D = _get_mat("coat_" + npc_id, Color.from_string(str(app.get("coat", "#3a5c7a")), Color(0.25, 0.40, 0.55)), 0.82)
	var m_pants: StandardMaterial3D = _get_mat("pants_" + npc_id, Color.from_string(str(app.get("pants", "#2e3946")), Color(0.20, 0.25, 0.32)), 0.88)
	var m_shoe: StandardMaterial3D = _get_mat("shoe_" + npc_id, Color.from_string(str(app.get("shoe", "#26201d")), Color(0.16, 0.14, 0.12)), 0.90)
	var m_accent: StandardMaterial3D = _get_mat("acc_" + npc_id, Color.from_string(str(app.get("accent", "#e8c878")), Color(0.92, 0.80, 0.48)), 0.65)
	var m_eye: StandardMaterial3D = _get_mat("eye_dark", Color(0.10, 0.10, 0.12), 0.35)

	# Feet & Legs (local y = 0.0 at bottom of shoes -> flush with ground!)
	for side_i in [-1, 1]:
		var sx: float = float(side_i) * 0.115
		_add_box(anim_root, Vector3(0.16, 0.12, 0.22), Vector3(sx, 0.06, 0.02), m_shoe, false)
		_add_box(anim_root, Vector3(0.15, 0.68, 0.16), Vector3(sx, 0.46, 0.0), m_pants, false)

	# Torso & Coat (matches figure_look proportion ~0.62m height, cast shadow enabled only on main torso)
	_add_box(anim_root, Vector3(0.44, 0.60, 0.25), Vector3(0.0, 1.08, 0.0), m_coat, true)
	# Subtle front trim / lapel accent
	_add_box(anim_root, Vector3(0.10, 0.50, 0.265), Vector3(0.0, 1.08, 0.005), m_accent, false)

	# Arms (left relaxed, right slightly forward to hold prop)
	_add_box(anim_root, Vector3(0.14, 0.56, 0.15), Vector3(0.295, 1.07, 0.0), m_coat, false)
	_add_box(anim_root, Vector3(0.12, 0.11, 0.12), Vector3(0.295, 0.76, 0.0), m_skin, false)
	var right_arm: Node3D = Node3D.new()
	right_arm.position = Vector3(-0.295, 1.30, 0.0)
	right_arm.rotation.x = -0.35
	anim_root.add_child(right_arm)
	_add_box(right_arm, Vector3(0.14, 0.54, 0.15), Vector3(0.0, -0.23, 0.0), m_coat, false)
	_add_box(right_arm, Vector3(0.12, 0.11, 0.12), Vector3(0.0, -0.52, 0.02), m_skin, false)

	# Head, Hair & Eyes (front faces +Z)
	_add_box(anim_root, Vector3(0.38, 0.38, 0.38), Vector3(0.0, 1.57, 0.0), m_skin, true)
	_add_box(anim_root, Vector3(0.405, 0.15, 0.405), Vector3(0.0, 1.71, -0.005), m_hair, false)
	_add_box(anim_root, Vector3(0.40, 0.24, 0.12), Vector3(0.0, 1.59, -0.15), m_hair, false)
	_add_box(anim_root, Vector3(0.05, 0.055, 0.025), Vector3(-0.085, 1.57, 0.192), m_eye, false)
	_add_box(anim_root, Vector3(0.05, 0.055, 0.025), Vector3(0.085, 1.57, 0.192), m_eye, false)

	# Custom Hat / Outfit / Held Prop (all cast_shadow = OFF for mobile perf!)
	_decorate_npc_hat(anim_root, str(app.get("hat_style", "")), m_coat, m_hair, m_accent)
	_decorate_npc_prop(right_arm, anim_root, str(app.get("prop_style", "")), m_coat, m_accent)

	# Overhead status marker (! / ? / ★) & Name label
	var marker_lbl: Label3D = Label3D.new()
	marker_lbl.name = "StatusMarker"
	marker_lbl.text = "!"
	marker_lbl.font_size = 72
	marker_lbl.pixel_size = 0.0046
	marker_lbl.outline_size = 12
	marker_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker_lbl.visibility_range_end = 48.0
	marker_lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker_lbl.position = Vector3(0.0, 2.26, 0.0)
	root.add_child(marker_lbl)

	var base_tag: String = "%s · %s" % [str(def.get("name", npc_id)), str(def.get("title", ""))]
	var near_tag: String = "%s  [E / Y 对话]" % str(def.get("name", npc_id))
	var name_lbl: Label3D = Label3D.new()
	name_lbl.name = "NameLabel"
	name_lbl.text = base_tag
	name_lbl.font_size = 44
	name_lbl.pixel_size = 0.0028
	name_lbl.outline_size = 8
	name_lbl.modulate = Color("#fff6e0")
	name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_lbl.visibility_range_end = 28.0
	name_lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	name_lbl.position = Vector3(0.0, 2.02, 0.0)
	root.add_child(name_lbl)

	_npc_instances.append({
		"id": npc_id,
		"variant": variant,
		"root": root,
		"anim_root": anim_root,
		"marker_lbl": marker_lbl,
		"name_lbl": name_lbl,
		"base_tag": base_tag,
		"near_tag": near_tag,
		"base_pos": base_pos,
		"base_yaw": base_yaw,
		"snapped": false,
		"is_sky": variant == "xingyao_sky",
		"phase": phase
	})


func _decorate_npc_hat(anim_root: Node3D, style: String, m_coat: StandardMaterial3D, m_hair: StandardMaterial3D, m_accent: StandardMaterial3D) -> void:
	match style:
		"station_cap":
			_add_box(anim_root, Vector3(0.42, 0.12, 0.42), Vector3(0.0, 1.82, 0.01), m_coat, false)
			_add_box(anim_root, Vector3(0.42, 0.03, 0.16), Vector3(0.0, 1.77, 0.24), m_hair, false)
			_add_box(anim_root, Vector3(0.09, 0.055, 0.03), Vector3(0.0, 1.83, 0.225), m_accent, false)
		"cap_visor":
			_add_box(anim_root, Vector3(0.41, 0.10, 0.41), Vector3(0.0, 1.80, 0.0), m_coat, false)
			_add_box(anim_root, Vector3(0.36, 0.03, 0.15), Vector3(0.0, 1.76, 0.23), m_coat, false)
			# Cross-body satchel
			_add_box(anim_root, Vector3(0.14, 0.24, 0.22), Vector3(0.26, 0.92, -0.06), m_accent, false)
		"forest_hood":
			_add_box(anim_root, Vector3(0.46, 0.16, 0.45), Vector3(0.0, 1.77, -0.03), m_coat, false)
			# Cloak back drape
			_add_box(anim_root, Vector3(0.48, 0.66, 0.10), Vector3(0.0, 1.04, -0.17), m_coat, false)
		"beret_scarf":
			_add_box(anim_root, Vector3(0.44, 0.09, 0.44), Vector3(0.04, 1.81, -0.01), m_accent, false)
			# Sea-blue scarf wrap around neck
			_add_box(anim_root, Vector3(0.42, 0.10, 0.32), Vector3(0.0, 1.38, 0.02), m_accent, false)
			_add_box(anim_root, Vector3(0.11, 0.26, 0.06), Vector3(0.10, 1.24, 0.16), m_accent, false)
		"dao_topknot":
			_add_box(anim_root, Vector3(0.14, 0.13, 0.14), Vector3(0.0, 1.84, -0.02), m_hair, false)
			_add_box(anim_root, Vector3(0.30, 0.03, 0.03), Vector3(0.0, 1.85, -0.02), m_accent, false)
			# Flowing Daoist lower robe skirt
			_add_box(anim_root, Vector3(0.46, 0.36, 0.27), Vector3(0.0, 0.66, 0.0), m_coat, false)
		"star_hat":
			_add_box(anim_root, Vector3(0.62, 0.04, 0.62), Vector3(0.0, 1.78, 0.0), m_coat, false)
			_add_box(anim_root, Vector3(0.34, 0.18, 0.34), Vector3(0.0, 1.89, 0.0), m_coat, false)
			_add_box(anim_root, Vector3(0.20, 0.16, 0.20), Vector3(0.0, 2.04, 0.0), m_coat, false)
			_add_box(anim_root, Vector3(0.36, 0.045, 0.36), Vector3(0.0, 1.82, 0.0), m_accent, false)
			# Long starry robe lower skirt
			_add_box(anim_root, Vector3(0.48, 0.42, 0.28), Vector3(0.0, 0.62, 0.0), m_coat, false)


func _decorate_npc_prop(right_arm: Node3D, anim_root: Node3D, style: String, m_coat: StandardMaterial3D, m_accent: StandardMaterial3D) -> void:
	var m_wood: StandardMaterial3D = _get_mat("prop_wood", Color("#6a4e37"), 0.85)
	var m_paper: StandardMaterial3D = _get_mat("prop_paper", Color("#f6efe0"), 0.88)
	var m_dark: StandardMaterial3D = _get_mat("prop_dark", Color("#25282e"), 0.45)
	var m_glow_warm: StandardMaterial3D = _get_glow_mat("prop_glow_warm", Color("#ffe396"), Color("#ffbe4f"), 1.8)
	var m_glow_star: StandardMaterial3D = _get_glow_mat("prop_glow_star", Color("#fff2b8"), Color("#e8c860"), 2.0)
	match style:
		"star_atlas":
			_add_box(right_arm, Vector3(0.22, 0.05, 0.28), Vector3(0.02, -0.52, 0.12), m_coat, false)
			_add_box(right_arm, Vector3(0.19, 0.03, 0.24), Vector3(0.02, -0.49, 0.12), m_paper, false)
		"camera_scope":
			_add_box(right_arm, Vector3(0.20, 0.14, 0.13), Vector3(0.02, -0.50, 0.10), m_dark, false)
			_add_box(right_arm, Vector3(0.08, 0.08, 0.08), Vector3(0.02, -0.50, 0.19), m_accent, false)
			# Small telescope at waist
			_add_box(anim_root, Vector3(0.07, 0.07, 0.26), Vector3(-0.25, 0.84, 0.06), m_accent, false)
		"firefly_lantern":
			_add_box(right_arm, Vector3(0.04, 0.14, 0.04), Vector3(0.0, -0.56, 0.12), m_wood, false)
			_add_box(right_arm, Vector3(0.16, 0.20, 0.16), Vector3(0.0, -0.71, 0.12), m_glow_warm, false)
			_add_box(right_arm, Vector3(0.19, 0.04, 0.19), Vector3(0.0, -0.60, 0.12), m_wood, false)
			_add_box(right_arm, Vector3(0.19, 0.04, 0.19), Vector3(0.0, -0.82, 0.12), m_wood, false)
		"sketch_blueprint":
			_add_box(right_arm, Vector3(0.26, 0.03, 0.32), Vector3(0.04, -0.50, 0.14), m_wood, false)
			_add_box(right_arm, Vector3(0.22, 0.015, 0.27), Vector3(0.04, -0.48, 0.14), m_accent, false)
			# Rolled scroll on back
			_add_box(anim_root, Vector3(0.08, 0.36, 0.08), Vector3(0.14, 1.06, -0.17), m_paper, false)
		"jade_branch":
			_add_box(right_arm, Vector3(0.04, 0.62, 0.04), Vector3(0.0, -0.48, 0.16), m_accent, false)
			_add_box(right_arm, Vector3(0.14, 0.14, 0.14), Vector3(0.0, -0.16, 0.18), m_paper, false)
		"star_staff":
			_add_box(right_arm, Vector3(0.05, 1.48, 0.05), Vector3(0.0, -0.26, 0.16), m_wood, false)
			_add_box(right_arm, Vector3(0.16, 0.16, 0.16), Vector3(0.0, 0.52, 0.16), m_glow_star, false)


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, cast_sh: bool) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("_batch2_sky_done", true)
	mi.set_meta("b3_mi_done", true)
	mi.set_meta("b4_done", true)
	parent.add_child(mi)
	return mi


func _get_mat(key: String, col: Color, rough: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = 0.05
	_mat_cache[key] = m
	return m


func _get_glow_mat(key: String, col: Color, emit: Color, energy: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.35
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = energy
	_mat_cache[key] = m
	return m


# ----------------------------------------------------------------
# Ground Physics Snapping (|npc_y - phys_y| <= 0.05m)
# ----------------------------------------------------------------

func snap_all_npcs_now() -> void:
	if player != null:
		_snap_nearby_npcs(player.global_position, true)


func _snap_nearby_npcs(ppos: Vector3, force_all: bool = false) -> void:
	var w3d: World3D = get_world_3d()
	if w3d == null:
		return
	var space: PhysicsDirectSpaceState3D = w3d.direct_space_state
	if space == null:
		return
	var exclude: Array[RID] = []
	if player != null and is_instance_valid(player):
		exclude.append(player.get_rid())

	for entry in _npc_instances:
		var root: Node3D = entry.get("root") as Node3D
		if not is_instance_valid(root):
			continue
		var base_pos: Vector3 = entry.get("base_pos") as Vector3
		var is_sky: bool = bool(entry.get("is_sky", false))
		var already_snapped: bool = bool(entry.get("snapped", false))
		var dist_sq: float = Vector2(base_pos.x - ppos.x, base_pos.z - ppos.z).length_squared()
		if not force_all:
			if already_snapped and dist_sq > 1600.0:
				continue
			if not already_snapped and not is_sky and dist_sq > SNAP_CHECK_RADIUS * SNAP_CHECK_RADIUS:
				continue
			if already_snapped and dist_sq <= 1600.0 and int(entry.get("near_stable_hits", 0)) >= 2:
				continue

		var hit_y: float = _probe_npc_ground_y(space, exclude, base_pos, is_sky)
		if is_finite(hit_y):
			var prev_y: float = root.global_position.y
			root.global_position = Vector3(base_pos.x, hit_y, base_pos.z)
			entry["snapped"] = true
			if dist_sq <= 1600.0:
				if already_snapped and absf(hit_y - prev_y) <= 0.015:
					entry["near_stable_hits"] = int(entry.get("near_stable_hits", 0)) + 1
				else:
					entry["near_stable_hits"] = 0


func _probe_npc_ground_y(space: PhysicsDirectSpaceState3D, exclude: Array[RID], base_pos: Vector3, is_sky: bool) -> float:
	var top_y: float = base_pos.y + (4.0 if is_sky else 8.0)
	var bottom_y: float = base_pos.y - (8.0 if is_sky else 14.0)
	if not is_sky and layer != null and layer.get("world") != null and layer.world.has_method("height_at"):
		var th: float = float(layer.world.call("height_at", base_pos.x, base_pos.z))
		top_y = maxf(top_y, th + 5.0)
		bottom_y = minf(bottom_y, th - 6.0)

	var cur_top: float = top_y
	for _pierce in range(4):
		if cur_top <= bottom_y + 0.2:
			break
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(base_pos.x, cur_top, base_pos.z),
			Vector3(base_pos.x, bottom_y, base_pos.z),
			1,
			exclude
		)
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			return NAN
		var hp: Vector3 = hit.get("position", Vector3.ZERO) as Vector3
		var hn: Vector3 = hit.get("normal", Vector3.UP) as Vector3
		var col_v: Variant = hit.get("collider", null)
		var skip: bool = false
		if col_v is Node:
			var low: String = str((col_v as Node).name).to_lower()
			if low.contains("tree") or low.contains("leaf") or low.contains("foliage") or low.contains("canopy") or low.contains("lamp") or low.contains("lantern"):
				skip = true
		if hn.y >= 0.65 and not skip:
			if not is_sky and hp.y > base_pos.y + 3.2:
				cur_top = hp.y - 0.35
				continue
			return hp.y
		cur_top = hp.y - 0.35
	return NAN


# ----------------------------------------------------------------
# Star Prisms & Delivery Beacons (zero collision, cast_shadow OFF)
# ----------------------------------------------------------------

func _build_star_prisms() -> void:
	var holder: Node3D = Node3D.new()
	holder.name = "StarPrisms"
	add_child(holder)

	var prism_mesh: SphereMesh = SphereMesh.new()
	prism_mesh.radius = 0.30
	prism_mesh.height = 0.68
	prism_mesh.radial_segments = 4
	prism_mesh.rings = 2
	var prism_mat: StandardMaterial3D = _get_glow_mat("star_prism_mat", Color("#ffe9a6"), Color("#ffc857"), 2.0)

	var collected: Dictionary = _state.get("collected_prisms", {}) as Dictionary
	for pdef in _prism_defs:
		var pid: String = str(pdef.get("id", ""))
		if pid.is_empty():
			continue
		var pos: Vector3 = _arr_to_vec3(pdef.get("pos", [0.0, 0.0, 0.0]) as Array)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "StarPrism_" + pid
		mi.mesh = prism_mesh
		mi.material_override = prism_mat
		mi.position = pos + Vector3(0.0, 0.85, 0.0)
		mi.set_meta("base_y", mi.position.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("_batch2_sky_done", true)
		mi.set_meta("b3_mi_done", true)
		mi.set_meta("b4_done", true)
		mi.visible = not bool(collected.get(pid, false))
		holder.add_child(mi)
		_prism_nodes[pid] = mi


func _build_delivery_beacons() -> void:
	_beacon_root = Node3D.new()
	_beacon_root.name = "DeliveryBeacons"
	add_child(_beacon_root)

	var bmesh: CylinderMesh = CylinderMesh.new()
	bmesh.top_radius = 0.16
	bmesh.bottom_radius = 0.34
	bmesh.height = 3.2
	bmesh.radial_segments = 8
	bmesh.rings = 1

	var bmat: StandardMaterial3D = StandardMaterial3D.new()
	bmat.albedo_color = Color(1.0, 0.90, 0.56, 0.42)
	bmat.emission_enabled = true
	bmat.emission = Color(1.0, 0.84, 0.42)
	bmat.emission_energy_multiplier = 1.6
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_beacon_mm = MultiMesh.new()
	_beacon_mm.transform_format = MultiMesh.TRANSFORM_3D
	_beacon_mm.mesh = bmesh
	_beacon_mm.instance_count = 0

	_beacon_mmi = MultiMeshInstance3D.new()
	_beacon_mmi.name = "DeliveryBeaconMultiMesh"
	_beacon_mmi.multimesh = _beacon_mm
	_beacon_mmi.material_override = bmat
	_beacon_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon_mmi.visibility_range_end = 420.0
	_beacon_mmi.set_meta("_batch2_sky_done", true)
	_beacon_mmi.set_meta("b3_mi_done", true)
	_beacon_mmi.set_meta("b4_done", true)
	_beacon_mmi.visible = false
	_beacon_root.add_child(_beacon_mmi)


func _refresh_delivery_beacons() -> void:
	if not is_instance_valid(_beacon_mmi) or _beacon_mm == null:
		return
	var active_del: String = str(_state.get("active_delivery_id", ""))
	if active_del.is_empty() or not _guidance_enabled or (layer != null and layer.get("road_guidance") != null):
		_beacon_points.clear()
		_beacon_mm.instance_count = 0
		_beacon_mmi.visible = false
		return
	var ddef: Dictionary = _find_delivery_def(active_del)
	var raw_wps: Array = ddef.get("waypoints", []) as Array
	_beacon_points.clear()
	for wp_v in raw_wps:
		if wp_v is Array:
			var pt: Vector3 = _arr_to_vec3(wp_v as Array)
			if layer != null and layer.get("world") != null and layer.world.has_method("height_at"):
				var h: float = float(layer.world.call("height_at", pt.x, pt.z))
				pt.y = maxf(pt.y, h + 0.3)
			_beacon_points.append(pt)
	_beacon_mm.instance_count = _beacon_points.size()
	for i in range(_beacon_points.size()):
		var p: Vector3 = _beacon_points[i]
		_beacon_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + Vector3(0.0, 1.8, 0.0)))
	_beacon_mmi.visible = _beacon_points.size() > 0


# ----------------------------------------------------------------
# Read-only World / Transport / Sky / Weather Integrations
# ----------------------------------------------------------------

func _get_weather_key() -> String:
	if layer != null:
		var atmo_v: Variant = layer.get("restyle_atmosphere")
		if atmo_v is Node and is_instance_valid(atmo_v):
			var atmo: Node = atmo_v as Node
			if bool(atmo.get("_applied_rain")) or int(atmo.get("rain_override")) == 1:
				return "rain"
			var preset: int = int(atmo.get("active_preset"))
			if preset == 3:
				return "rain"
			if preset == 2:
				return "night"
			if preset == 1:
				return "sunset"
			return "sunny"
		var world_v: Variant = layer.get("world")
		if world_v is Node and is_instance_valid(world_v):
			var ti: int = int((world_v as Node).get("time_index"))
			if ti == 2:
				return "night"
			if ti == 1:
				return "sunset"
	return "sunny"


func _detect_live_transport_key() -> String:
	if not _debug_transport.is_empty():
		return _debug_transport
	if player == null:
		return "walk"
	var boat_v: Variant = player.get("boat_controller")
	if boat_v is Node and is_instance_valid(boat_v):
		if not str((boat_v as Node).get("kind")).is_empty():
			return "boat"
	for prop in ["vehicle_kind", "riding_kind", "mount_kind"]:
		var kv: Variant = player.get(prop)
		if kv is String and not (kv as String).is_empty():
			var low: String = (kv as String).to_lower()
			if low.contains("bike") or low.contains("cycle"):
				return "bike"
			if low.contains("scooter") or low.contains("cart") or low.contains("car") or low.contains("buggy") or low.contains("shuttle"):
				return "scooter"
			if low.contains("boat") or low.contains("kayak"):
				return "boat"
	if player.has_meta("active_transport_override"):
		var ov: String = str(player.get_meta("active_transport_override"))
		if TRANSPORT_LABELS.has(ov):
			return ov
	# Check cached BayVehicles node without per-frame find_children
	if not _vehicle_cache_checked and layer != null and layer.get("world") != null:
		_vehicle_cache_checked = true
		_vehicle_root_cache = (layer.world as Node).get_node_or_null("BayVehicles")
	if _vehicle_root_cache != null and is_instance_valid(_vehicle_root_cache):
		var active_k: Variant = _vehicle_root_cache.get("active_kind")
		if active_k is String and not (active_k as String).is_empty():
			var low2: String = (active_k as String).to_lower()
			if low2.contains("bike") or low2.contains("cycle"):
				return "bike"
			return "scooter"
	if bool(player.get("seated")):
		var spd: float = Vector2(player.velocity.x, player.velocity.z).length()
		if spd > 1.5 and not _is_on_ferris_wheel() and not _is_sky_transport_active():
			return "scooter" if spd > 9.0 else "bike"
	return "walk"


func _get_effective_transport_key() -> String:
	var live: String = _detect_live_transport_key()
	if live != "walk":
		return live
	if _recent_transport_timer > 0.0 and _recent_transport != "walk":
		return _recent_transport
	return "walk"


func _poll_transport_and_sky(dt: float, ppos: Vector3) -> void:
	var live_t: String = _detect_live_transport_key()
	if live_t != "walk":
		_recent_transport = live_t
		_recent_transport_timer = TRANSPORT_MEMORY_SEC
	elif _recent_transport_timer > 0.0:
		_recent_transport_timer = maxf(0.0, _recent_transport_timer - dt)
		if _recent_transport_timer <= 0.0:
			_recent_transport = "walk"

	# Detect 5 NE sky entry modes live
	var live_sky: String = _detect_live_sky_entry()
	if not live_sky.is_empty():
		_pending_sky_entry = live_sky

	# Check if player reached NE Floating Islands (y > 100m, x > 300m, z < -400m)
	if ppos.y > 100.0 and ppos.x > 300.0 and ppos.z < -400.0:
		var chosen_mode: String = _pending_sky_entry
		if chosen_mode.is_empty():
			chosen_mode = _debug_sky_entry
		if chosen_mode.is_empty() and str(_state.get("last_sky_entry", "")).is_empty():
			chosen_mode = _infer_sky_entry_from_dock(ppos)
		if not chosen_mode.is_empty():
			_record_sky_arrival_mode(chosen_mode)
			_pending_sky_entry = ""
		if _count_region_stamps() >= 3:
			if _mark_step_done("ch4_finale", "ascend_sky"):
				save_journal()
				_refresh_npc_markers()
				quest_state_changed.emit()


func _detect_live_sky_entry() -> String:
	if not _debug_sky_entry.is_empty():
		return _debug_sky_entry
	if layer == null or player == null:
		return ""
	var sky_exp: Node = layer.get("sky_expansion") as Node
	if is_instance_valid(sky_exp):
		var ferry_v: Variant = sky_exp.get("ferry")
		if ferry_v is Node and is_instance_valid(ferry_v):
			var ferry: Node = ferry_v as Node
			if (ferry.has_method("is_on_lift") and bool(ferry.call("is_on_lift"))) or (ferry.has_method("is_riding") and bool(ferry.call("is_riding"))):
				return "sky_ferry"
		if player.has_meta("sky_lift_attached"):
			return "sky_ferry"
		var glider_v: Variant = sky_exp.get("glider")
		if glider_v is Node and is_instance_valid(glider_v):
			var glider: Node = glider_v as Node
			if glider.has_method("is_active") and bool(glider.call("is_active")):
				return "sky_glider"
		var whale_v: Variant = sky_exp.get("whale")
		if whale_v is Node and is_instance_valid(whale_v):
			var whale: Node = whale_v as Node
			if whale.has_method("is_riding") and bool(whale.call("is_riding")):
				return "sky_whale"
	var tp: Node = layer.get("travel_play") as Node
	if is_instance_valid(tp) and bool(tp.get("in_flight")):
		if bool(tp.get("_water_portal_flight")):
			return "sky_expansion"
		var f_to_v: Variant = tp.get("flight_to")
		if f_to_v is Vector3 and (f_to_v as Vector3).y > 85.0:
			return "travel_play"
	return ""


func _infer_sky_entry_from_dock(ppos: Vector3) -> String:
	var docks: Array[Dictionary] = [
		{"mode": "sky_whale", "pos": Vector3(528.0, 146.15, -618.0)},
		{"mode": "sky_expansion", "pos": Vector3(490.0, 146.15, -603.0)},
		{"mode": "sky_ferry", "pos": Vector3(380.0, 140.0, -520.0)},
		{"mode": "sky_glider", "pos": Vector3(402.5, 138.05, -532.0)},
		{"mode": "travel_play", "pos": Vector3(466.0, 112.15, -483.5)}
	]
	var best_mode: String = "sky_whale"
	var best_d: float = 1e9
	for d in docks:
		var dp: Vector3 = d["pos"] as Vector3
		var dist: float = ppos.distance_to(dp)
		if dist < best_d:
			best_d = dist
			best_mode = str(d["mode"])
	return best_mode


func _ensure_sky_entry_recorded() -> String:
	var mode: String = str(_state.get("last_sky_entry", ""))
	if not _debug_sky_entry.is_empty():
		mode = _debug_sky_entry
		_record_sky_arrival_mode(mode)
	elif mode.is_empty() and player != null:
		mode = _infer_sky_entry_from_dock(player.global_position)
		_record_sky_arrival_mode(mode)
	return mode


func _record_sky_arrival_mode(mode: String) -> void:
	if not SKY_ENTRY_LABELS.has(mode):
		return
	var prev: String = str(_state.get("last_sky_entry", ""))
	_state["last_sky_entry"] = mode
	var visited: Dictionary = _state.get("visited_sky_entries", {}) as Dictionary
	visited[mode] = true
	_state["visited_sky_entries"] = visited
	if prev != mode:
		save_journal()
		quest_state_changed.emit()


func _poll_prisms_and_clues(ppos: Vector3) -> void:
	var changed: bool = false
	# 1. Collect nearby starlight prisms
	var collected: Dictionary = _state.get("collected_prisms", {}) as Dictionary
	for pdef in _prism_defs:
		var pid: String = str(pdef.get("id", ""))
		if pid.is_empty() or bool(collected.get(pid, false)):
			continue
		var pos: Vector3 = _arr_to_vec3(pdef.get("pos", [0.0, 0.0, 0.0]) as Array)
		if Vector2(ppos.x - pos.x, ppos.z - pos.z).length() <= 3.6 and absf(ppos.y - pos.y) <= 4.0:
			collected[pid] = true
			_state["collected_prisms"] = collected
			if _prism_nodes.has(pid):
				var pn: Node3D = _prism_nodes[pid] as Node3D
				if is_instance_valid(pn):
					pn.visible = false
			var cnt: int = _count_collected_prisms()
			toast_requested.emit("拾回星光棱镜「%s」（%d/3）" % [str(pdef.get("title", pid)), cnt])
			if cnt >= 3:
				_mark_step_done("ch1_wheel", "collect_prisms")
			changed = true

	# 2. Firefly Forest Island clue check (near Nordic lodge or glass observatory)
	if not _is_step_done("ch2_islands", "check_fireflies") and _is_step_done("ch2_islands", "visit_suhe"):
		var near_lodge: bool = ppos.distance_to(Vector3(-75.0, 3.8, 470.0)) <= 12.0
		var near_obs: bool = ppos.distance_to(Vector3(-59.0, 6.2, 514.0)) <= 14.0
		if near_lodge or near_obs:
			_mark_step_done("ch2_islands", "check_fireflies")
			toast_requested.emit("已记录萤火森屿夜萤聚集线索！可跨连桥前往珊瑚岛找海音。")
			changed = true

	if changed:
		save_journal()
		_refresh_npc_markers()
		refresh_guidance()
		quest_state_changed.emit()


func _sync_external_progress(silent: bool) -> void:
	var changed: bool = false

	# 1. Ferris Wheel ride integration
	var wheel: Node = layer.get("wheel") as Node if layer != null else null
	if is_instance_valid(wheel):
		var riding: bool = bool(wheel.get("riding"))
		var wstate: String = str(wheel.get("state"))
		var relapsed: float = float(wheel.get("ride_elapsed"))
		if riding:
			_wheel_was_riding = true
			_wheel_ride_accum = maxf(_wheel_ride_accum, relapsed)
			if relapsed >= 10.0 or wstate == "returning":
				if _mark_step_done("ch1_wheel", "ride_wheel"):
					changed = true
					if not silent:
						toast_requested.emit("已完成山海星轮高空观湾体验！")
		elif _wheel_was_riding:
			_wheel_was_riding = false
			if _wheel_ride_accum >= 2.0:
				if _mark_step_done("ch1_wheel", "ride_wheel"):
					changed = true
					if not silent:
						toast_requested.emit("已完成山海星轮高空观湾体验！")
			_wheel_ride_accum = 0.0

	# 2. Celestial Realm 3-stamp auto-inheritance!
	if not _is_step_done("ch3_fairy", "celestial_stamps"):
		if _get_celestial_stamp_count() >= 3:
			if _mark_step_done("ch3_fairy", "celestial_stamps"):
				changed = true
				if not silent:
					toast_requested.emit("手札已自动感应并收录「云岫三印」全部印记！")

	# 3. Sync prisms step if 3 collected
	if not _is_step_done("ch1_wheel", "collect_prisms") and _count_collected_prisms() >= 3:
		if _mark_step_done("ch1_wheel", "collect_prisms"):
			changed = true

	# 4. Sync photo steps if photos already in journal
	var photos: Dictionary = _state.get("photos", {}) as Dictionary
	if photos.has("photo_star_wheel") and _mark_step_done("ch1_wheel", "photo_wheel"):
		changed = true
	if photos.has("photo_coral_villa") and _mark_step_done("ch2_islands", "photo_coral"):
		changed = true
	if photos.has("photo_fairy_spring") and _mark_step_done("ch3_fairy", "photo_fairy"):
		changed = true

	if changed:
		save_journal()
		_refresh_npc_markers()
		refresh_guidance()
		quest_state_changed.emit()


func _get_celestial_stamp_count() -> int:
	if layer != null:
		var isl_v: Variant = layer.get("sky_island")
		if isl_v is Node and is_instance_valid(isl_v):
			var realm_v: Variant = (isl_v as Node).get("celestial_realm")
			if realm_v is Node and is_instance_valid(realm_v):
				var st_v: Variant = (realm_v as Node).get("stamps")
				if st_v is Dictionary:
					return (st_v as Dictionary).size()
	if FileAccess.file_exists("user://celestial_realm.json"):
		var f: FileAccess = FileAccess.open("user://celestial_realm.json", FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and (parsed as Dictionary).get("stamps") is Dictionary:
				return ((parsed as Dictionary).get("stamps") as Dictionary).size()
	return 0


func _get_sky_journal_count() -> int:
	if layer != null:
		var se_v: Variant = layer.get("sky_expansion")
		if se_v is Node and is_instance_valid(se_v):
			var rec_v: Variant = (se_v as Node).get("recorded")
			if rec_v is Dictionary:
				var c: int = 0
				for v in (rec_v as Dictionary).values():
					if bool(v):
						c += 1
				return c
	if FileAccess.file_exists("user://sky_journal.json"):
		var f: FileAccess = FileAccess.open("user://sky_journal.json", FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and (parsed as Dictionary).get("recorded") is Dictionary:
				var c2: int = 0
				for v2 in ((parsed as Dictionary).get("recorded") as Dictionary).values():
					if bool(v2):
						c2 += 1
				return c2
	return 0


func _get_building_vistas_count() -> int:
	if layer != null:
		var tp_v: Variant = layer.get("travel_play")
		if tp_v is Node and is_instance_valid(tp_v):
			return int((tp_v as Node).get("tour_count"))
	if FileAccess.file_exists("user://building_vistas.json"):
		var f: FileAccess = FileAccess.open("user://building_vistas.json", FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				return int((parsed as Dictionary).get("count", 0))
	return 0


# ----------------------------------------------------------------
# Quest State Machine & Dialogue Actions
# ----------------------------------------------------------------

func _resolve_dialogue_node(clean_id: String, variant: String) -> String:
	match clean_id:
		"linxi":
			if bool(_state.get("finale_completed", false)):
				return "finale_done"
			if not _is_step_done("prologue", "talk_linxi"):
				return "prologue_intro"
			return "hub"
		"azhe":
			if _is_chapter_done("ch1_wheel"):
				return "done"
			if _is_step_done("ch1_wheel", "ride_wheel") and _is_step_done("ch1_wheel", "photo_wheel") and _is_step_done("ch1_wheel", "collect_prisms"):
				return "complete"
			if _is_step_done("ch1_wheel", "talk_azhe"):
				return "in_progress"
			return "intro"
		"suhe":
			if _is_chapter_done("ch2_islands"):
				return "done"
			if _is_step_done("ch2_islands", "visit_suhe"):
				return "in_progress"
			return "intro"
		"haiyin":
			if _is_chapter_done("ch2_islands"):
				return "done"
			if _is_step_done("ch2_islands", "visit_suhe") and _is_step_done("ch2_islands", "check_fireflies") and _is_step_done("ch2_islands", "photo_coral"):
				return "complete"
			return "intro"
		"qinglan":
			if _is_chapter_done("ch3_fairy"):
				return "done"
			if _is_step_done("ch3_fairy", "photo_fairy") and _is_step_done("ch3_fairy", "celestial_stamps"):
				return "complete"
			if _is_step_done("ch3_fairy", "talk_qinglan"):
				return "in_progress"
			return "intro"
		"xingyao":
			if variant == "xingyao_ground":
				return "guide"
			if bool(_state.get("finale_completed", false)):
				return "finale_complete"
			if _count_region_stamps() >= 3:
				return "finale_ready"
			return "early"
	return "hub"


func _execute_dialogue_action(clean_id: String, action: String, journal_note: String) -> String:
	var update_msg: String = ""
	var notes: Dictionary = _state.get("journal_notes", {}) as Dictionary

	if action == "start_prologue_forest":
		_mark_step_done("prologue", "talk_linxi")
		if not journal_note.is_empty():
			notes["prologue"] = journal_note
		_state["active_delivery_id"] = "del_station_forest"
		update_msg = "获得《海风星图手札》（按 J 打开），并接取首单悠闲送件！"
	elif action == "start_prologue_wheel":
		_mark_step_done("prologue", "talk_linxi")
		if not journal_note.is_empty():
			notes["prologue"] = journal_note
		_state["active_delivery_id"] = "del_station_wheel"
		update_msg = "获得《海风星图手札》（按 J 打开），并接取星轮校准簿送件！"
	elif action == "accept_ch1":
		_set_chapter_accepted("ch1_wheel")
		_mark_step_done("ch1_wheel", "talk_azhe")
		if not journal_note.is_empty():
			notes["ch1_wheel"] = journal_note
		update_msg = "已开启「潮汐星轮章」"
	elif action == "complete_ch1" or action == "complete_ch1_and_deliver":
		_set_chapter_accepted("ch1_wheel")
		_mark_step_done("ch1_wheel", "talk_azhe")
		_set_chapter_completed("ch1_wheel")
		if not journal_note.is_empty():
			notes["ch1_wheel"] = journal_note
		if action == "complete_ch1_and_deliver":
			_state["active_delivery_id"] = "del_wheel_fairy"
		update_msg = "获得区域星图印章「潮汐星轮」（%d/3）！" % _count_region_stamps()
	elif action == "accept_ch2":
		_set_chapter_accepted("ch2_islands")
		_mark_step_done("ch2_islands", "visit_suhe")
		if not journal_note.is_empty():
			notes["ch2_islands"] = journal_note
		update_msg = "已开启「双岛萤海章」"
	elif action == "record_fireflies":
		_set_chapter_accepted("ch2_islands")
		_mark_step_done("ch2_islands", "visit_suhe")
		_mark_step_done("ch2_islands", "check_fireflies")
		if not journal_note.is_empty():
			notes["ch2_islands"] = journal_note
		update_msg = "已记录森屿夜萤线索，请跨星潮连桥前往珊瑚岛找海音"
	elif action == "visit_haiyin":
		_set_chapter_accepted("ch2_islands")
		_mark_step_done("ch2_islands", "visit_haiyin")
		if not journal_note.is_empty():
			notes["ch2_islands"] = journal_note
		update_msg = "已记录拜访海音，请在栈台用 P 键实拍珊瑚玻璃墅"
	elif action == "complete_ch2" or action == "complete_ch2_and_deliver":
		_set_chapter_accepted("ch2_islands")
		_mark_step_done("ch2_islands", "visit_suhe")
		_mark_step_done("ch2_islands", "check_fireflies")
		_mark_step_done("ch2_islands", "visit_haiyin")
		_set_chapter_completed("ch2_islands")
		if not journal_note.is_empty():
			notes["ch2_islands"] = journal_note
		if action == "complete_ch2_and_deliver":
			_state["active_delivery_id"] = "del_coral_cliff"
		update_msg = "获得区域星图印章「双岛萤海」（%d/3）！" % _count_region_stamps()
	elif action == "accept_ch3":
		_set_chapter_accepted("ch3_fairy")
		_mark_step_done("ch3_fairy", "talk_qinglan")
		if not journal_note.is_empty():
			notes["ch3_fairy"] = journal_note
		_sync_external_progress(true)
		update_msg = "已开启「云岫问仙章」"
	elif action == "complete_ch3":
		_set_chapter_accepted("ch3_fairy")
		_mark_step_done("ch3_fairy", "talk_qinglan")
		_set_chapter_completed("ch3_fairy")
		if not journal_note.is_empty():
			notes["ch3_fairy"] = journal_note
		update_msg = "获得区域星图印章「云岫问仙」（%d/3）！" % _count_region_stamps()
	elif action == "accept_finale":
		_set_chapter_accepted("ch4_finale")
		_mark_step_done("ch4_finale", "ascend_sky")
		_mark_step_done("ch4_finale", "talk_xingyao_sky")
		if not journal_note.is_empty():
			notes["ch4_finale"] = journal_note
		if (_state.get("photos", {}) as Dictionary).has("photo_moon_island"):
			_mark_step_done("ch4_finale", "photo_moon")
			_complete_finale()
			update_msg = "《海风星图》终章圆满！星夜庆典启幕！"
		else:
			update_msg = "请按 P 键拍下《星河望月屿 · 终章星图合影》启幕庆典！"
	elif action == "replay_celebration":
		trigger_celebration()
		update_msg = "望月屿流星雨与礼花庆典再次启幕！"
	elif action == "toggle_stardust":
		toggle_stardust(not bool(_state.get("stardust_enabled", false)))
		update_msg = "已切换金色星尘尾迹状态"
	elif action.begins_with("delivery:"):
		var did: String = action.substr("delivery:".length())
		if start_delivery(did):
			update_msg = "已接取新送件路线"
	elif not journal_note.is_empty():
		var cid_note: String = "prologue" if clean_id == "linxi" else "ch4_finale"
		notes[cid_note] = journal_note

	_state["journal_notes"] = notes
	save_journal()
	_refresh_delivery_beacons()
	_refresh_npc_markers()
	refresh_guidance()
	quest_state_changed.emit()
	if not update_msg.is_empty():
		toast_requested.emit(update_msg)
	return update_msg


func _complete_delivery(route_id: String, transport_key: String) -> String:
	var del_state: Dictionary = _state.get("deliveries", {}) as Dictionary
	del_state[route_id] = {
		"completed": true,
		"transport": transport_key,
		"completed_at": Time.get_datetime_string_from_system()
	}
	_state["deliveries"] = del_state
	if str(_state.get("active_delivery_id", "")) == route_id:
		_state["active_delivery_id"] = ""

	var msg: String = "悠闲送件完成（方式：%s）· 已收录暖心回信！" % str(TRANSPORT_LABELS.get(transport_key, transport_key))
	if not _is_step_done("prologue", "first_delivery"):
		_mark_step_done("prologue", "talk_linxi")
		_mark_step_done("prologue", "first_delivery")
		_set_chapter_completed("prologue")
		msg = "序章完成！获得「海风起航」邮戳，三区星图探索现已自由开放！"

	save_journal()
	_refresh_delivery_beacons()
	_refresh_npc_markers()
	refresh_guidance()
	quest_state_changed.emit()
	toast_requested.emit(msg)
	return msg


func _complete_finale() -> void:
	_set_chapter_accepted("ch4_finale")
	_set_chapter_completed("ch4_finale")
	_state["finale_completed"] = true
	_state["celebration_unlocked"] = true
	_state["stardust_unlocked"] = true
	_state["stardust_enabled"] = true
	_sync_stardust_visual()
	trigger_celebration()


# ----------------------------------------------------------------
# Helper Utilities
# ----------------------------------------------------------------

func _is_chapter_done(cid: String) -> bool:
	var chs: Dictionary = _state.get("chapters", {}) as Dictionary
	if not chs.has(cid):
		return false
	return bool((chs[cid] as Dictionary).get("completed", false))


func _set_chapter_accepted(cid: String) -> void:
	var chs: Dictionary = _state.get("chapters", {}) as Dictionary
	if chs.has(cid):
		(chs[cid] as Dictionary)["accepted"] = true


func _set_chapter_completed(cid: String) -> void:
	var chs: Dictionary = _state.get("chapters", {}) as Dictionary
	if chs.has(cid):
		(chs[cid] as Dictionary)["accepted"] = true
		(chs[cid] as Dictionary)["completed"] = true


func _is_step_done(cid: String, sid: String) -> bool:
	var chs: Dictionary = _state.get("chapters", {}) as Dictionary
	if not chs.has(cid):
		return false
	var steps: Dictionary = (chs[cid] as Dictionary).get("steps", {}) as Dictionary
	return bool(steps.get(sid, false))


func _is_chapter_accepted(cid: String) -> bool:
	var chs: Dictionary = _state.get("chapters", {}) as Dictionary
	if not chs.has(cid):
		return false
	return bool((chs[cid] as Dictionary).get("accepted", false))


func _guidance_block_reason() -> String:
	var focus_ctrl: Control = get_viewport().gui_get_focus_owner()
	if focus_ctrl is LineEdit or focus_ctrl is TextEdit:
		return "line_edit_focus"
	if _dialogue_open:
		return "dialogue_open"
	if layer != null:
		var main_v: Variant = layer.get("main")
		if main_v is Node and is_instance_valid(main_v):
			var menu_v: Variant = (main_v as Node).get("menu")
			if menu_v is Control and (menu_v as Control).is_visible_in_tree():
				return "main_menu"
			var modal_v: Variant = (main_v as Node).get("modal")
			if modal_v is Control and (modal_v as Control).is_visible_in_tree():
				return "main_modal"
		var wmap_v: Variant = layer.get("world_map_ui")
		if wmap_v is Node and is_instance_valid(wmap_v):
			if wmap_v.has_method("is_search_focused") and bool(wmap_v.call("is_search_focused")):
				return "wmap_search"
			if wmap_v.has_method("is_open") and bool(wmap_v.call("is_open")):
				return "wmap_open"
		var gg_v: Variant = layer.get("gameplay_guide_ui")
		if gg_v is Node and is_instance_valid(gg_v) and gg_v.has_method("is_open") and bool(gg_v.call("is_open")):
			return "guide_open"
		var ui_v: Variant = layer.get("story_ui")
		if ui_v is Node and is_instance_valid(ui_v) and ui_v.has_method("is_blocking_input") and bool(ui_v.call("is_blocking_input")):
			return "story_ui_blocking"
		var pc_v: Variant = layer.get("photo_camera")
		if pc_v is Node and is_instance_valid(pc_v) and pc_v.has_method("is_viewfinder_active") and bool(pc_v.call("is_viewfinder_active")):
			return "photo_viewfinder"
	return ""


func _is_guidance_hotkey_blocked() -> bool:
	return not _guidance_block_reason().is_empty()


func _mark_step_done(cid: String, sid: String) -> bool:
	var chs: Dictionary = _state.get("chapters", {}) as Dictionary
	if not chs.has(cid):
		return false
	var steps: Dictionary = (chs[cid] as Dictionary).get("steps", {}) as Dictionary
	if bool(steps.get(sid, false)):
		return false
	steps[sid] = true
	return true


func _get_chapter_status(cid: String) -> String:
	if _is_chapter_done(cid):
		return "completed"
	if cid == "ch4_finale" and _count_region_stamps() < 3:
		return "locked"
	var chs: Dictionary = _state.get("chapters", {}) as Dictionary
	if chs.has(cid) and bool((chs[cid] as Dictionary).get("accepted", false)):
		return "active"
	return "available"


func _count_region_stamps() -> int:
	var c: int = 0
	for cid in ["ch1_wheel", "ch2_islands", "ch3_fairy"]:
		if _is_chapter_done(cid):
			c += 1
	return c


func _count_collected_prisms() -> int:
	var col: Dictionary = _state.get("collected_prisms", {}) as Dictionary
	var c: int = 0
	for v in col.values():
		if bool(v):
			c += 1
	return c


func _count_captured_photos() -> int:
	var ph: Dictionary = _state.get("photos", {}) as Dictionary
	var c: int = 0
	for pdef in _photo_defs:
		var pid: String = str(pdef.get("id", ""))
		if ph.has(pid) and ph[pid] is Dictionary and not str((ph[pid] as Dictionary).get("path", "")).is_empty():
			c += 1
	return c


func _count_completed_deliveries() -> int:
	var del_s: Dictionary = _state.get("deliveries", {}) as Dictionary
	var c: int = 0
	for ddef in _delivery_defs:
		var did: String = str(ddef.get("id", ""))
		if del_s.has(did) and del_s[did] is Dictionary and bool((del_s[did] as Dictionary).get("completed", false)):
			c += 1
	return c


func _find_photo_def(pid: String) -> Dictionary:
	for pdef in _photo_defs:
		if str(pdef.get("id", "")) == pid:
			return pdef
	return {}


func _find_delivery_def(did: String) -> Dictionary:
	for ddef in _delivery_defs:
		if str(ddef.get("id", "")) == did:
			return ddef
	return {}


func _npc_name(npc_id: String) -> String:
	if _npc_defs.has(npc_id):
		return str((_npc_defs[npc_id] as Dictionary).get("name", npc_id))
	return npc_id


func _resolve_xingyao_variant() -> String:
	if player != null and player.global_position.y > 95.0:
		return "xingyao_sky"
	return "xingyao_ground"


func _compute_npc_status_symbol(npc_id: String, variant: String) -> String:
	var active_del: String = str(_state.get("active_delivery_id", ""))
	if not active_del.is_empty():
		var ddef: Dictionary = _find_delivery_def(active_del)
		if str(ddef.get("to_npc", "")) == npc_id and variant != "xingyao_sky":
			return "?"
	var node_id: String = _resolve_dialogue_node(npc_id, variant)
	if node_id in ["prologue_intro", "intro", "finale_ready"]:
		return "!"
	if node_id in ["complete"]:
		return "?"
	if node_id in ["done", "finale_done", "finale_complete"]:
		return "★"
	return "★"


func _refresh_npc_markers() -> void:
	for entry in _npc_instances:
		var marker_lbl: Label3D = entry.get("marker_lbl") as Label3D
		if not is_instance_valid(marker_lbl):
			continue
		var sym: String = _compute_npc_status_symbol(str(entry.get("id", "")), str(entry.get("variant", "")))
		marker_lbl.text = sym
		if sym == "!":
			marker_lbl.modulate = Color("#ffd86b")
		elif sym == "?":
			marker_lbl.modulate = Color("#7af2e0")
		else:
			marker_lbl.modulate = Color("#e9dcff")


func _find_nearest_npc_variant(radius: float) -> String:
	if player == null:
		return ""
	var ppos: Vector3 = player.global_position
	var best_d2: float = radius * radius
	var best_variant: String = ""
	for entry in _npc_instances:
		var root: Node3D = entry.get("root") as Node3D
		if not is_instance_valid(root):
			continue
		var d2: float = root.global_position.distance_squared_to(ppos)
		if d2 <= best_d2:
			best_d2 = d2
			best_variant = str(entry.get("variant", entry.get("id", "")))
	return best_variant


func _is_interaction_blocked() -> bool:
	if layer == null or player == null:
		return true
	if not bool(player.get("enabled")):
		return true
	if _is_on_ferris_wheel() or _is_sky_transport_active():
		return true
	var main_v: Variant = layer.get("main")
	if main_v is Node and is_instance_valid(main_v):
		var modal_v: Variant = (main_v as Node).get("modal")
		if modal_v is Control and (modal_v as Control).is_visible_in_tree():
			return true
	var mm_v: Variant = layer.get("map_marker")
	if mm_v is Node and is_instance_valid(mm_v) and bool((mm_v as Node).get("travelling")):
		return true
	var ui_v: Variant = layer.get("story_ui")
	if ui_v is Node and is_instance_valid(ui_v) and ui_v.has_method("is_blocking_input") and bool(ui_v.call("is_blocking_input")):
		return true
	var photo_v: Variant = layer.get("photo_camera")
	if photo_v is Node and is_instance_valid(photo_v) and photo_v.has_method("is_viewfinder_active") and bool(photo_v.call("is_viewfinder_active")):
		return true
	return false


func _is_on_ferris_wheel() -> bool:
	if layer == null:
		return false
	var w_v: Variant = layer.get("wheel")
	return w_v is Node and is_instance_valid(w_v) and bool((w_v as Node).get("riding"))


func _is_sky_transport_active() -> bool:
	if player != null and (bool(player.get_meta("sky_transport_active", false)) or bool(player.get_meta("sky_lift_attached", false))):
		return true
	if layer != null:
		var tp_v: Variant = layer.get("travel_play")
		if tp_v is Node and is_instance_valid(tp_v):
			if bool((tp_v as Node).get("in_flight")):
				return true
			if tp_v.has_method("native_transport_active") and bool(tp_v.call("native_transport_active")):
				return true
	return false


func _get_celebration_node() -> Node:
	if layer == null:
		return null
	var cel_v: Variant = layer.get("star_celebration")
	if cel_v is Node and is_instance_valid(cel_v):
		return cel_v as Node
	return null


func _sync_stardust_visual() -> void:
	var cel: Node = _get_celebration_node()
	if cel != null and cel.has_method("set_stardust_enabled"):
		cel.call("set_stardust_enabled", bool(_state.get("stardust_enabled", false)))


func _arr_to_vec3(arr: Array) -> Vector3:
	if arr.size() < 3:
		return Vector3.ZERO
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
