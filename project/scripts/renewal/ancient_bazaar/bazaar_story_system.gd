extends RefCounted
## 沧溟古坊市 V8 · 数据驱动剧情与六艺名宿任务链系统（Tier 1 按需加载）
## 负责读取 res://data/renewal/bazaar_story_data.json，管理：
##   1. 6 位重点剧情 NPC + 3 位功能 NPC 的专属外观配置、古风对话 UI 主题、三时辰问候；
##   2. 《沧溟百工上元笺》六环跨楼层剧情链（市舶司 1F → 大食坊 1F → 云锦 2F → 流光 2F → 浮翠茶苑 2F → 月照戏苑 2F & 望潮 3F 鸣鼓）；
##   3. 头顶状态标记 (! / ? / ★)、右上角集市任务追踪文本、与 [J] 手札第 5 页签「5 · 沧溟坊市」数据快照。

const DATA_PATH := "res://data/renewal/bazaar_story_data.json"

var _loaded := false
var _raw: Dictionary = {}
var _npc_by_id: Dictionary = {}
var _steps: Array[Dictionary] = []
var _step_by_id: Dictionary = {}


func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(DATA_PATH):
		push_warning("BazaarStorySystem: missing %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (parsed is Dictionary):
		push_warning("BazaarStorySystem: invalid JSON in %s" % DATA_PATH)
		return
	_raw = parsed as Dictionary
	_npc_by_id.clear()
	for n_v in (_raw.get("npcs", []) as Array):
		if n_v is Dictionary:
			var nd := n_v as Dictionary
			_npc_by_id[str(nd.get("id", ""))] = nd
	_steps.clear()
	_step_by_id.clear()
	var qd: Dictionary = _raw.get("quest", {}) as Dictionary
	for s_v in (qd.get("steps", []) as Array):
		if s_v is Dictionary:
			var sd := s_v as Dictionary
			_steps.append(sd)
			_step_by_id[str(sd.get("id", ""))] = sd


func get_npc_defs() -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for n_v in (_raw.get("npcs", []) as Array):
		if n_v is Dictionary:
			out.append((n_v as Dictionary).duplicate(true))
	return out


func get_npc_def(nid: String) -> Dictionary:
	ensure_loaded()
	return (_npc_by_id.get(nid, {}) as Dictionary)


func get_steps() -> Array[Dictionary]:
	ensure_loaded()
	return _steps


func get_theme_payload(nid: String) -> Dictionary:
	ensure_loaded()
	var nd := get_npc_def(nid)
	var th: Dictionary = nd.get("theme", {}) as Dictionary
	if th.is_empty():
		return {
			"ui_style": "bazaar_scroll",
			"theme_bg": "#231a16",
			"theme_border": "#e0b458",
			"theme_name_color": "#f3cf78",
			"theme_title_color": "#dfc7a8",
			"theme_greet_color": "#f2ddb8",
			"theme_body_color": "#fbf3e4",
			"emblem_char": "坊",
			"emblem_sub": "沧溟坊",
			"emblem_bg": "#6a271f",
			"accent_color": "#e0b458",
		}
	return th.duplicate(true)


func get_generic_bazaar_theme(emblem_char: String, emblem_sub: String, accent_hex: String = "#e8b95c", bg_hex: String = "#241914", emb_bg: String = "#7a2c1f") -> Dictionary:
	return {
		"ui_style": "bazaar_scroll",
		"theme_bg": bg_hex,
		"theme_border": accent_hex,
		"theme_name_color": "#fae09c",
		"theme_title_color": "#e2ccb0",
		"theme_greet_color": "#f4e0be",
		"theme_body_color": "#fbf3e4",
		"emblem_char": emblem_char,
		"emblem_sub": emblem_sub,
		"emblem_bg": emb_bg,
		"accent_color": accent_hex,
	}


func get_time_greeting(nid: String, night_f: float) -> String:
	ensure_loaded()
	var nd := get_npc_def(nid)
	var gr: Dictionary = nd.get("greetings", {}) as Dictionary
	if night_f >= 0.55:
		return str(gr.get("night", gr.get("day", "")))
	if night_f >= 0.18:
		return str(gr.get("dusk", gr.get("day", "")))
	return str(gr.get("day", ""))


func get_time_tag(night_f: float) -> String:
	if night_f >= 0.55:
		return "元宵星夜"
	if night_f >= 0.18:
		return "暮色初灯"
	return "晴昼早市"


func ensure_state_fields(state: Dictionary) -> void:
	ensure_loaded()
	var done_raw: Array = state.get("story_steps_done", []) if state.get("story_steps_done") is Array else []
	var clean_done: Array = []
	for sv in done_raw:
		var s := str(sv)
		if _step_by_id.has(s) and s not in clean_done:
			clean_done.append(s)
	state["story_steps_done"] = clean_done

	var tok_raw: Array = state.get("story_tokens", []) if state.get("story_tokens") is Array else []
	var clean_tok: Array = []
	for tv in tok_raw:
		var ts := str(tv)
		if not ts.is_empty() and ts not in clean_tok:
			clean_tok.append(ts)
	state["story_tokens"] = clean_tok

	state["story_drum_rung"] = bool(state.get("story_drum_rung", false))
	var next_step := _compute_active_step_id(clean_done)
	state["story_active_step"] = next_step
	state["story_completed"] = next_step.is_empty() and not _steps.is_empty()


func _compute_active_step_id(done_steps: Array) -> String:
	for sd in _steps:
		var sid := str(sd.get("id", ""))
		if sid not in done_steps:
			return sid
	return ""


func get_active_step(state: Dictionary) -> Dictionary:
	ensure_state_fields(state)
	var sid := str(state.get("story_active_step", ""))
	if sid.is_empty():
		return {}
	return (_step_by_id.get(sid, {}) as Dictionary)


func get_npc_marker(nid: String, state: Dictionary) -> Dictionary:
	ensure_state_fields(state)
	var nd := get_npc_def(nid)
	var is_hero := bool(nd.get("hero", false))
	var active := get_active_step(state)
	if not active.is_empty() and str(active.get("npc_id", "")) == nid:
		var done_cnt := (state.get("story_steps_done", []) as Array).size()
		var sym := "!" if done_cnt == 0 else "?"
		var col := Color("#ffd95c") if done_cnt == 0 else Color("#7cf0c8")
		return {"text": sym, "color": col}
	# Completed step hero NPC gets a warm gold star
	var done_arr: Array = state.get("story_steps_done", [])
	for sd in _steps:
		if str(sd.get("npc_id", "")) == nid and str(sd.get("id", "")) in done_arr:
			return {"text": "★", "color": Color("#f5d478")}
	if is_hero:
		return {"text": "✦", "color": Color("#d8c8a2")}
	return {"text": "", "color": Color("#ffffff")}


func is_pos_in_bazaar(pos: Vector3) -> bool:
	return pos.x >= -305.0 and pos.x <= 145.0 and pos.z >= 148.0 and pos.z <= 575.0


func get_tracker_text(state: Dictionary, player_pos: Vector3) -> String:
	ensure_state_fields(state)
	if not is_pos_in_bazaar(player_pos):
		return ""
	var active := get_active_step(state)
	if not active.is_empty():
		return str(active.get("tracker", "《沧溟百工上元笺》"))
	if not bool(state.get("story_drum_rung", false)):
		return "沧溟上元笺已合璧 ★ · 登望潮酒楼 3F 敲响宋韵大更鼓"
	return "《沧溟百工上元笺》已圆满 ★ · 沧溟通宝 %d · 藏珍 %d/8" % [
		int(state.get("tongbao", 0)),
		(state.get("keepsakes", []) as Array).size(),
	]


func get_active_quest_step_for_npc(nid: String, state: Dictionary) -> Dictionary:
	var active := get_active_step(state)
	if active.is_empty():
		return {}
	if str(active.get("npc_id", "")) == nid:
		return active
	return {}


func advance_npc_step(nid: String, state: Dictionary) -> Dictionary:
	ensure_state_fields(state)
	var active := get_active_step(state)
	if active.is_empty() or str(active.get("npc_id", "")) != nid:
		return {"ok": false}
	var sid := str(active.get("id", ""))
	var done_arr: Array = state.get("story_steps_done", [])
	if sid not in done_arr:
		done_arr.append(sid)
		state["story_steps_done"] = done_arr
	var tok := str(active.get("token_name", ""))
	var tok_arr: Array = state.get("story_tokens", [])
	if not tok.is_empty() and tok not in tok_arr:
		tok_arr.append(tok)
		state["story_tokens"] = tok_arr
	var reward := int(active.get("reward_tongbao", 20))
	var next_id := _compute_active_step_id(done_arr)
	state["story_active_step"] = next_id
	state["story_completed"] = next_id.is_empty()
	var next_step: Dictionary = _step_by_id.get(next_id, {}) as Dictionary
	return {
		"ok": true,
		"step": active,
		"next_step": next_step,
		"reward_tongbao": reward,
		"token_name": tok,
		"all_six_done": state["story_completed"],
	}


func complete_drum_finale(state: Dictionary) -> Dictionary:
	ensure_state_fields(state)
	var first_time := not bool(state.get("story_drum_rung", false))
	state["story_drum_rung"] = true
	return {
		"first_time": first_time,
		"story_completed": bool(state.get("story_completed", false)),
		"reward_tongbao": 35 if first_time else 10,
	}


func get_journal_snapshot(state: Dictionary, npc_positions: Dictionary, drum_pos: Vector3) -> Dictionary:
	ensure_state_fields(state)
	var done_arr: Array = state.get("story_steps_done", [])
	var active_id := str(state.get("story_active_step", ""))
	var qd: Dictionary = _raw.get("quest", {}) as Dictionary

	var step_rows: Array[Dictionary] = []
	var active_title := "全部完成"
	for sd in _steps:
		var sid := str(sd.get("id", ""))
		var nid := str(sd.get("npc_id", ""))
		var is_done := sid in done_arr
		var is_act := (sid == active_id)
		if is_act:
			active_title = str(sd.get("title", ""))
		var gpos: Variant = npc_positions.get(nid, drum_pos)
		step_rows.append({
			"id": sid,
			"title": str(sd.get("title", "")),
			"npc_id": nid,
			"npc_name": str(sd.get("npc_name", "")),
			"location": str(sd.get("location", "")),
			"objective": str(sd.get("objective", "")),
			"done": is_done,
			"active": is_act,
			"guide_pos": gpos,
		})

	var heroes: Array[Dictionary] = []
	for nd_v in (_raw.get("npcs", []) as Array):
		if not (nd_v is Dictionary):
			continue
		var nd := nd_v as Dictionary
		if not bool(nd.get("hero", false)):
			continue
		var th: Dictionary = nd.get("theme", {}) as Dictionary
		heroes.append({
			"id": str(nd.get("id", "")),
			"name": str(nd.get("name", "")),
			"title": str(nd.get("title", "")),
			"location": str(nd.get("location", "")),
			"bio": str(nd.get("bio", "")),
			"emblem_char": str(th.get("emblem_char", "坊")),
			"accent": str(th.get("accent_color", "#e0b458")),
		})

	var jc_arr: Array = state.get("journal_checks", [])
	var j_items: Array[Dictionary] = []
	for jm_v in (_raw.get("journal_milestones", []) as Array):
		if jm_v is Dictionary:
			var jm := jm_v as Dictionary
			var jk := str(jm.get("key", ""))
			j_items.append({"key": jk, "label": str(jm.get("label", jk)), "done": jk in jc_arr})

	var ks_arr: Array = state.get("keepsakes", [])
	var ks_items: Array[Dictionary] = []
	for km_v in (_raw.get("keepsake_catalog", []) as Array):
		if km_v is Dictionary:
			var km := km_v as Dictionary
			var kid := str(km.get("id", ""))
			ks_items.append({"id": kid, "label": str(km.get("label", kid)), "done": kid in ks_arr})

	return {
		"quest_title": str(qd.get("title", "《沧溟百工上元笺》")),
		"story_done_count": done_arr.size(),
		"story_total": _steps.size(),
		"story_completed": bool(state.get("story_completed", false)),
		"story_drum_rung": bool(state.get("story_drum_rung", false)),
		"active_step_title": active_title,
		"story_steps": step_rows,
		"hero_npcs": heroes,
		"tongbao": int(state.get("tongbao", 0)),
		"prosperity_tier": int(state.get("prosperity_tier", 0)),
		"journal_count": jc_arr.size(),
		"journal_items": j_items,
		"keepsake_count": ks_arr.size(),
		"keepsake_items": ks_items,
	}
