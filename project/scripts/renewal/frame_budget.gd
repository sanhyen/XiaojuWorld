extends Node
## Shared per-frame time budget coordinator (Issue 3).
## Background work requests up to 1.8 ms per frame, or 5.5 ms under the
## loading curtain. Individual engine operations can exceed that budget.

const DEFAULT_BUDGET_USEC := 1800
const CURTAIN_BUDGET_USEC := 5500
const MIN_STEP_USEC := 250

static var _cur_frame: int = -1
static var _spent_usec: int = 0
static var _frame_limit_usec: int = DEFAULT_BUDGET_USEC
static var _by_tag: Dictionary = {}
static var _details: Dictionary = {}
static var _detail_max_usec: Dictionary = {}
static var _frame_history_max_usec: int = 0
static var _overrun_count: int = 0
static var _tag_max_usec: Dictionary = {}
static var _tag_total_usec: Dictionary = {}
static var _last_frame: Dictionary = {}
static var _trace_frames := false
static var _burst_budget_usec: int = 0
static var _burst_until_usec: int = 0

var layer: Node


func setup(p_layer: Node) -> void:
	layer = p_layer
	_trace_frames = "--render-diagnostics" in OS.get_cmdline_user_args()


static func _sync_frame() -> void:
	var f: int = Engine.get_process_frames()
	if f != _cur_frame:
		if _trace_frames:
			_last_frame = {
				"frame": _cur_frame, "spent_usec": _spent_usec,
				"by_tag": _by_tag.duplicate(), "details": _details.duplicate(),
			}
			_details.clear()
		if _spent_usec > _frame_history_max_usec:
			_frame_history_max_usec = _spent_usec
		if _spent_usec > _frame_limit_usec:
			_overrun_count += 1
		_cur_frame = f
		_spent_usec = 0
		_frame_limit_usec = get_active_budget_usec()
		_by_tag.clear()


static func set_curtain_burst(active: bool, budget_usec: int = CURTAIN_BUDGET_USEC, max_duration_msec: int = 4000) -> void:
	if active:
		_burst_budget_usec = clampi(budget_usec, DEFAULT_BUDGET_USEC, 8000)
		_burst_until_usec = Time.get_ticks_usec() + maxi(100, max_duration_msec) * 1000
	else:
		_burst_budget_usec = 0
		_burst_until_usec = 0


static func is_burst_active() -> bool:
	return _burst_budget_usec > 0 and Time.get_ticks_usec() <= _burst_until_usec


static func get_active_budget_usec() -> int:
	if is_burst_active():
		return _burst_budget_usec
	return DEFAULT_BUDGET_USEC


static func remaining_usec(soft_tag_cap_usec: int = 0, tag: String = "") -> int:
	_sync_frame()
	var budget := get_active_budget_usec()
	_frame_limit_usec = maxi(_frame_limit_usec, budget)
	var total_rem: int = budget - _spent_usec
	if total_rem <= 0:
		return 0
	if soft_tag_cap_usec > 0 and not tag.is_empty():
		var tag_spent: int = int(_by_tag.get(tag, 0))
		var tag_rem: int = soft_tag_cap_usec - tag_spent
		return mini(total_rem, maxi(0, tag_rem))
	return total_rem


static func has_budget(min_usec: int = MIN_STEP_USEC, soft_tag_cap_usec: int = 0, tag: String = "") -> bool:
	return remaining_usec(soft_tag_cap_usec, tag) >= min_usec


static func begin_span() -> int:
	_sync_frame()
	return Time.get_ticks_usec()


static func end_span(start_usec: int, tag: String = "") -> int:
	_sync_frame()
	var dt: int = maxi(0, Time.get_ticks_usec() - start_usec)
	_spent_usec += dt
	if not tag.is_empty():
		var tag_sum: int = int(_by_tag.get(tag, 0)) + dt
		_by_tag[tag] = tag_sum
		_tag_total_usec[tag] = int(_tag_total_usec.get(tag, 0)) + dt
		if tag_sum > int(_tag_max_usec.get(tag, 0)):
			_tag_max_usec[tag] = tag_sum
	return dt


static func get_spent_usec(tag: String = "") -> int:
	_sync_frame()
	if tag.is_empty():
		return _spent_usec
	return int(_by_tag.get(tag, 0))

static func set_trace_frames(enabled: bool) -> void:
	_trace_frames = enabled


## Nested measurements for diagnostic runs. Budget accounting stays with end_span().
static func begin_detail() -> int:
	return Time.get_ticks_usec() if _trace_frames else 0


static func end_detail(start_usec: int, tag: String) -> void:
	if start_usec == 0:
		return
	var elapsed := Time.get_ticks_usec() - start_usec
	if elapsed >= 250:
		var dsum: int = int(_details.get(tag, 0)) + elapsed
		_details[tag] = dsum
		if dsum > int(_detail_max_usec.get(tag, 0)):
			_detail_max_usec[tag] = dsum


static func get_previous_frame() -> Dictionary:
	_sync_frame()
	return _last_frame


static func reset_stats() -> void:
	_frame_history_max_usec = 0
	_overrun_count = 0
	_tag_max_usec.clear()
	_tag_total_usec.clear()
	_detail_max_usec.clear()


static func get_stats() -> Dictionary:
	_sync_frame()
	return {
		"frame": _cur_frame,
		"spent_usec": _spent_usec,
		"budget_usec": get_active_budget_usec(),
		"max_recorded_usec": _frame_history_max_usec,
		"overrun_frames": _overrun_count,
		"burst_active": is_burst_active(),
		"tag_max_usec": _tag_max_usec.duplicate(),
		"tag_total_usec": _tag_total_usec.duplicate(),
		"detail_max_usec": _detail_max_usec.duplicate(),
	}
