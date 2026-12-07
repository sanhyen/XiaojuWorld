extends Node
## 统一 UI 光标与焦点状态管理器（按 Owner ID + 优先级维护栈式鼠标模式）。
## 解决多处脚本各自保存/覆写 Input.mouse_mode 导致的关窗丢光标、叠窗抢焦点问题，
## 同时完整保留原版按键、look_enhance 自由拖拽兜底与 world_map_ui 遥测口径。

const PRIO_RIDE := 40
const PRIO_OVERHEAD := 80
const PRIO_MODAL := 100
const PRIO_DIALOG := 110

var layer: Node
var _owners: Dictionary = {} # owner_id -> {"mode": Input.MouseMode, "priority": int, "seq": int, "blocking": bool}
var _seq := 0
var _base_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _has_base := false


func setup(p_layer: Node) -> void:
	layer = p_layer


func acquire_cursor(owner_id: String, mode: Input.MouseMode, priority: int = PRIO_MODAL, blocking: bool = true) -> void:
	if owner_id.is_empty():
		return
	if _owners.is_empty():
		_base_mouse_mode = Input.mouse_mode
		_has_base = true
	_seq += 1
	_owners[owner_id] = {
		"mode": mode,
		"priority": priority,
		"seq": _seq,
		"blocking": blocking,
	}
	_apply_effective_mode()


func release_cursor(owner_id: String) -> void:
	if not _owners.has(owner_id):
		return
	_owners.erase(owner_id)
	_apply_effective_mode()


func has_owner(owner_id: String) -> bool:
	return _owners.has(owner_id)


func ensure_owner_mode(owner_id: String) -> void:
	if not _owners.has(owner_id):
		return
	var top_id := get_top_owner_id()
	if top_id == owner_id:
		var rec: Dictionary = _owners[owner_id]
		var want: Input.MouseMode = rec["mode"] as Input.MouseMode
		if Input.mouse_mode != want:
			Input.mouse_mode = want
		if want == Input.MOUSE_MODE_VISIBLE:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func request_capture(owner_id: String = "") -> bool:
	if is_ui_blocking():
		return false
	if not owner_id.is_empty() and _owners.has(owner_id):
		var rec: Dictionary = _owners[owner_id]
		rec["mode"] = Input.MOUSE_MODE_CAPTURED
		_owners[owner_id] = rec
		_apply_effective_mode()
		return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not _owners.is_empty():
		var top_id := get_top_owner_id()
		if not top_id.is_empty() and (_owners[top_id]["mode"] as Input.MouseMode) == Input.MOUSE_MODE_VISIBLE:
			return false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return true


func is_ui_blocking() -> bool:
	for k in _owners.keys():
		var rec: Dictionary = _owners[k]
		if bool(rec.get("blocking", false)) and (rec["mode"] as Input.MouseMode) == Input.MOUSE_MODE_VISIBLE:
			return true
	if layer != null:
		var main_node: Node = layer.get("main") as Node
		if is_instance_valid(main_node):
			for prop in ["menu", "modal"]:
				var ctrl: Variant = main_node.get(prop)
				if ctrl is CanvasItem and (ctrl as CanvasItem).is_visible_in_tree():
					return true
		var pc: Variant = layer.get("photo_camera")
		if is_instance_valid(pc) and pc.has_method("is_viewfinder_active") and bool(pc.call("is_viewfinder_active")):
			return true
	return false


func get_top_owner_id() -> String:
	var best_id := ""
	var best_prio := -999999
	var best_seq := -1
	for k in _owners.keys():
		var rec: Dictionary = _owners[k]
		var p := int(rec.get("priority", 0))
		var s := int(rec.get("seq", 0))
		if p > best_prio or (p == best_prio and s > best_seq):
			best_prio = p
			best_seq = s
			best_id = str(k)
	return best_id


func get_state() -> Dictionary:
	return {
		"top_owner": get_top_owner_id(),
		"owners": _owners.keys(),
		"mouse_mode": Input.mouse_mode,
		"blocking": is_ui_blocking(),
	}


func _apply_effective_mode() -> void:
	if _owners.is_empty():
		if _has_base:
			Input.mouse_mode = _base_mouse_mode
			_has_base = false
		return
	var top_id := get_top_owner_id()
	if top_id.is_empty():
		return
	var want: Input.MouseMode = _owners[top_id]["mode"] as Input.MouseMode
	if Input.mouse_mode != want:
		Input.mouse_mode = want
	if want == Input.MOUSE_MODE_VISIBLE:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
