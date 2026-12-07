extends Control
## 全新自研「建筑室内楼层图」弹窗（镶嵌于《山海星图》内部，完全替代跳转老地图的 FloorPlan120）。
## 美学与交互：
##   - 沿用夜靛蓝 + 暖羊皮纸 + 鎏金 + 海沫薄荷手绘海图蓝图体系
##   - 左侧 FloorBlueprintCanvas：真实建筑占地尺寸比例、门洞方向、梯井与楼梯流线、功能区、设备家具坐标标注
##   - 右侧楼层切换（1F~7F）、该层主题与可玩设施说明、关联专属房间提示、以及一键「✦ 传送至此楼层」按钮

const COL_PARCHMENT := Color("#f6efe2")
const COL_PARCHMENT_BORDER := Color("#d7c5a5")
const COL_INDIGO := Color(0.088, 0.128, 0.204, 0.98)
const COL_INDIGO_CARD := Color(0.145, 0.198, 0.302, 0.96)
const COL_GOLD := Color("#e7c37c")
const COL_GOLD_DEEP := Color("#b58438")
const COL_MINT := Color("#7fd6c2")
const COL_INK := Color("#2c2520")
const COL_INK_MUTED := Color("#65574a")
const COL_CREAM := Color("#f6efe2")
const COL_MIST := Color("#bfd0e6")
const DEMOLISHED_BUILDING_IDS := [
	"H14", "BAKERY", "LISTENING_WEST", "LISTENING_EAST",
	"THEME_EVERYDAY", "CRAFT", "H13", "THEME_WAITING",
	"THEME_FROST", "THEME_BLOSSOM", "H10", "AZURE_VIEW",
	"CASTLE_PAPER", "CASTLE_CLOTH",
]

signal travel_floor_requested(target: Vector3, label: String)
signal closed()

var _atlas: RefCounted
var _blueprint: Dictionary = {}
var _active_floor_idx: int = 0

var _panel: PanelContainer
var _title_lbl: Label
var _sub_lbl: Label
var _canvas: BlueprintCanvas
var _floor_btns_box: HBoxContainer
var _floor_detail_box: VBoxContainer
var _travel_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func open_for_place(shared_atlas: RefCounted, place_id: String) -> void:
	if place_id.is_empty() or DEMOLISHED_BUILDING_IDS.has(place_id):
		return
	_atlas = shared_atlas
	if _atlas == null or not _atlas.has_method("get_building_blueprint"):
		return
	var bp: Variant = _atlas.call("get_building_blueprint", place_id)
	if not (bp is Dictionary) or (bp as Dictionary).is_empty():
		return
	_blueprint = bp as Dictionary
	_active_floor_idx = 0
	visible = true
	_refresh()


func close_modal() -> void:
	visible = false
	closed.emit()


func _make_box(bg: Color, border: Color, radius: int, pad_h: int, pad_v: int, bw: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = float(pad_h)
	s.content_margin_right = float(pad_h)
	s.content_margin_top = float(pad_v)
	s.content_margin_bottom = float(pad_v)
	return s


func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.color = Color(0.032, 0.052, 0.095, 0.78)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(1140.0, 740.0)
	_panel.add_theme_stylebox_override("panel", _make_box(COL_INDIGO, Color(0.906, 0.765, 0.486, 0.85), 18, 26, 22, 2))
	center.add_child(_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 14)
	_panel.add_child(root_vb)

	# 顶部栏
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	root_vb.add_child(head)

	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 2)
	tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tvb)

	_title_lbl = Label.new()
	_title_lbl.text = "⊞ 建筑室内楼层图"
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", COL_GOLD)
	tvb.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = "占地尺寸 · 门洞方向 · 室内陈设与功能分区"
	_sub_lbl.add_theme_font_size_override("font_size", 13)
	_sub_lbl.add_theme_color_override("font_color", COL_MIST)
	tvb.add_child(_sub_lbl)

	var back_btn := Button.new()
	back_btn.text = "✕ 返回山海星图 [Esc]"
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.add_theme_font_size_override("font_size", 14)
	back_btn.add_theme_color_override("font_color", COL_CREAM)
	back_btn.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.60), 10, 14, 8, 1))
	back_btn.add_theme_stylebox_override("hover", _make_box(Color(0.24, 0.31, 0.44, 0.96), COL_GOLD, 10, 14, 8, 1))
	back_btn.pressed.connect(close_modal)
	head.add_child(back_btn)

	# 楼层标签栏
	_floor_btns_box = HBoxContainer.new()
	_floor_btns_box.add_theme_constant_override("separation", 8)
	root_vb.add_child(_floor_btns_box)

	# 主体：左侧精绘蓝图 + 右侧羊皮纸导览卡片
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 18)
	root_vb.add_child(split)

	var canvas_frame := PanelContainer.new()
	canvas_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_frame.add_theme_stylebox_override("panel", _make_box(Color(0.062, 0.098, 0.165, 0.98), Color(0.906, 0.765, 0.486, 0.48), 14, 10, 10, 1))
	split.add_child(canvas_frame)

	_canvas = BlueprintCanvas.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_frame.add_child(_canvas)

	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(368.0, 0.0)
	side.add_theme_stylebox_override("panel", _make_box(COL_PARCHMENT, COL_GOLD_DEEP, 14, 18, 16, 1))
	split.add_child(side)

	var side_vb := VBoxContainer.new()
	side_vb.add_theme_constant_override("separation", 10)
	side.add_child(side_vb)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vb.add_child(scroll)

	_floor_detail_box = VBoxContainer.new()
	_floor_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_floor_detail_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_floor_detail_box)

	_travel_btn = Button.new()
	_travel_btn.text = "✦ 传送至此楼层入口"
	_travel_btn.focus_mode = Control.FOCUS_NONE
	_travel_btn.add_theme_font_size_override("font_size", 15)
	_travel_btn.add_theme_color_override("font_color", COL_CREAM)
	_travel_btn.add_theme_stylebox_override("normal", _make_box(Color("#23504a"), COL_GOLD, 10, 14, 10, 1))
	_travel_btn.add_theme_stylebox_override("hover", _make_box(Color("#2f6b63"), COL_CREAM, 10, 14, 10, 1))
	_travel_btn.pressed.connect(_on_travel_floor)
	side_vb.add_child(_travel_btn)


func _refresh() -> void:
	if _blueprint.is_empty():
		return
	var bname := str(_blueprint.get("name", "建筑"))
	var zone_name := str(_blueprint.get("zone_name", "主岛"))
	var bsize: Vector2 = _blueprint.get("size", Vector2(16.0, 12.0)) as Vector2
	var floors: Array = _blueprint.get("floors", [])
	_title_lbl.text = "⊞ %s · 室内楼层结构图" % bname
	_sub_lbl.text = "所属片区：%s  ｜  建筑尺度：%.1fm × %.1fm  ｜  共 %d 层" % [zone_name, bsize.x, bsize.y, floors.size()]

	for c in _floor_btns_box.get_children():
		_floor_btns_box.remove_child(c)
		c.queue_free()
	for i in range(floors.size()):
		var fl: Dictionary = floors[i] as Dictionary
		var fb := Button.new()
		fb.text = "%s · %s (%.1fm)" % [str(fl.get("name", "%dF" % (i + 1))), str(fl.get("title", "主层")), float(fl.get("y", 0.0))]
		fb.focus_mode = Control.FOCUS_NONE
		fb.add_theme_font_size_override("font_size", 14)
		var idx := i
		if i == _active_floor_idx:
			fb.add_theme_color_override("font_color", COL_INK)
			fb.add_theme_stylebox_override("normal", _make_box(COL_GOLD, COL_CREAM, 9, 14, 7, 1))
			fb.add_theme_stylebox_override("hover", _make_box(Color("#f3d79d"), COL_CREAM, 9, 14, 7, 1))
		else:
			fb.add_theme_color_override("font_color", COL_CREAM)
			fb.add_theme_stylebox_override("normal", _make_box(COL_INDIGO_CARD, Color(0.906, 0.765, 0.486, 0.35), 9, 14, 7, 1))
			fb.add_theme_stylebox_override("hover", _make_box(Color(0.22, 0.29, 0.42, 0.96), COL_GOLD, 9, 14, 7, 1))
		fb.pressed.connect(func() -> void:
			_active_floor_idx = idx
			_refresh()
		)
		_floor_btns_box.add_child(fb)

	for c in _floor_detail_box.get_children():
		_floor_detail_box.remove_child(c)
		c.queue_free()
	if _active_floor_idx < floors.size():
		var cur: Dictionary = floors[_active_floor_idx] as Dictionary
		var ft := Label.new()
		ft.text = "%s — %s" % [str(cur.get("name", "1F")), str(cur.get("title", "室内空间"))]
		ft.add_theme_font_size_override("font_size", 18)
		ft.add_theme_color_override("font_color", COL_INK)
		_floor_detail_box.add_child(ft)

		var fsub := Label.new()
		fsub.text = "地面标高 %.2fm · %s" % [float(cur.get("y", 0.0)), str(cur.get("summary", ""))]
		fsub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fsub.add_theme_font_size_override("font_size", 13)
		fsub.add_theme_color_override("font_color", COL_INK_MUTED)
		_floor_detail_box.add_child(fsub)

		var rooms: Array = cur.get("rooms", [])
		if not rooms.is_empty():
			var rh := Label.new()
			rh.text = "✦ 空间功能分区与陈设"
			rh.add_theme_font_size_override("font_size", 14)
			rh.add_theme_color_override("font_color", Color("#7d5418"))
			_floor_detail_box.add_child(rh)
			for r in rooms:
				var rd := r as Dictionary
				var rcard := PanelContainer.new()
				rcard.add_theme_stylebox_override("panel", _make_box(Color("#efe5d3"), COL_PARCHMENT_BORDER, 9, 10, 7, 1))
				_floor_detail_box.add_child(rcard)
				var rvb := VBoxContainer.new()
				rvb.add_theme_constant_override("separation", 2)
				rcard.add_child(rvb)
				var rn := Label.new()
				rn.text = "▪ %s" % str(rd.get("name", "功能区"))
				rn.add_theme_font_size_override("font_size", 14)
				rn.add_theme_color_override("font_color", COL_INK)
				rvb.add_child(rn)
				var desc := str(rd.get("desc", ""))
				if not desc.is_empty():
					var rdl := Label.new()
					rdl.text = desc
					rdl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					rdl.add_theme_font_size_override("font_size", 12)
					rdl.add_theme_color_override("font_color", COL_INK_MUTED)
					rvb.add_child(rdl)

		var devices: Array = cur.get("devices", [])
		if not devices.is_empty():
			var dh := Label.new()
			dh.text = "◎ 室内设施与可交互点（%d）" % devices.size()
			dh.add_theme_font_size_override("font_size", 14)
			dh.add_theme_color_override("font_color", Color("#23544e"))
			_floor_detail_box.add_child(dh)
			for dv in devices:
				var dvd := dv as Dictionary
				var dl := Label.new()
				dl.text = "  • %s — %s" % [str(dvd.get("name", "")), str(dvd.get("hint", "靠近可互动/观景"))]
				dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				dl.add_theme_font_size_override("font_size", 12)
				dl.add_theme_color_override("font_color", COL_INK)
				_floor_detail_box.add_child(dl)

		var theme_room: Variant = _blueprint.get("theme_room", null)
		if theme_room is Dictionary and not (theme_room as Dictionary).is_empty():
			var tr := theme_room as Dictionary
			var tp := PanelContainer.new()
			tp.add_theme_stylebox_override("panel", _make_box(Color("#e8f0ec"), Color("#6d9e92"), 9, 10, 8, 1))
			_floor_detail_box.add_child(tp)
			var tl := Label.new()
			tl.text = "♫ 关联主题房间：%s（《%s》）" % [str(tr.get("name", "")), str(tr.get("work", ""))]
			tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tl.add_theme_font_size_override("font_size", 13)
			tl.add_theme_color_override("font_color", Color("#1e4e47"))
			tp.add_child(tl)

		_travel_btn.text = "✦ 安全传送至 %s · %s" % [bname, str(cur.get("name", "1F"))]

	_canvas.set_floor_data(_blueprint, _active_floor_idx)


func _on_travel_floor() -> void:
	var floors: Array = _blueprint.get("floors", [])
	if _active_floor_idx >= floors.size():
		return
	var cur: Dictionary = floors[_active_floor_idx] as Dictionary
	var pt: Vector3 = cur.get("entry_point", _blueprint.get("safe", Vector3.ZERO)) as Vector3
	var lbl := "%s (%s)" % [str(_blueprint.get("name", "建筑")), str(cur.get("name", "1F"))]
	close_modal()
	travel_floor_requested.emit(pt, lbl)


class BlueprintCanvas extends Control:
	var _bp: Dictionary = {}
	var _floor_idx: int = 0

	func set_floor_data(bp: Dictionary, fidx: int) -> void:
		_bp = bp
		_floor_idx = fidx
		queue_redraw()

	func _draw() -> void:
		if _bp.is_empty() or size.x < 40.0 or size.y < 40.0:
			return
		var font := ThemeDB.fallback_font
		var floors: Array = _bp.get("floors", [])
		if _floor_idx >= floors.size():
			return
		var cur: Dictionary = floors[_floor_idx] as Dictionary
		var bsize: Vector2 = _bp.get("size", Vector2(16.0, 12.0)) as Vector2
		var bw := maxf(4.0, bsize.x)
		var bd := maxf(4.0, bsize.y)

		# 1. 工程蓝图方格网底纹
		var grid_col := Color(0.45, 0.65, 0.85, 0.12)
		var gx := 24.0
		while gx < size.x:
			draw_line(Vector2(gx, 0.0), Vector2(gx, size.y), grid_col, 1.0)
			gx += 28.0
		var gy := 24.0
		while gy < size.y:
			draw_line(Vector2(0.0, gy), Vector2(size.x, gy), grid_col, 1.0)
			gy += 28.0

		# 2. 按真实长宽比计算缩放并居中绘制建筑外轮廓
		var pad := 74.0
		var sc := minf((size.x - pad * 2.0) / bw, (size.y - pad * 2.0) / bd)
		var rect_w := bw * sc
		var rect_h := bd * sc
		var origin := (size - Vector2(rect_w, rect_h)) * 0.5
		var b_rect := Rect2(origin, Vector2(rect_w, rect_h))

		# 外围院落阴影 & 建筑地板底色
		draw_rect(b_rect.grow(8.0), Color(0.03, 0.05, 0.10, 0.55), true)
		draw_rect(b_rect, Color(0.118, 0.175, 0.275, 0.96), true)

		# 3. 绘制功能分区块（uv rect: [x0, y0, x1, y1] in 0..1）
		var rooms: Array = cur.get("rooms", [])
		for r in rooms:
			var rd := r as Dictionary
			var uv: Array = rd.get("uv", [0.05, 0.05, 0.95, 0.95])
			var rr := Rect2(
				origin.x + float(uv[0]) * rect_w,
				origin.y + float(uv[1]) * rect_h,
				maxf(12.0, (float(uv[2]) - float(uv[0])) * rect_w),
				maxf(12.0, (float(uv[3]) - float(uv[1])) * rect_h)
			)
			var rcol: Color = rd.get("color", Color(0.24, 0.36, 0.48, 0.45)) as Color
			draw_rect(rr, Color(rcol.r, rcol.g, rcol.b, 0.36), true)
			draw_rect(rr, Color(rcol.r, rcol.g, rcol.b, 0.78), false, 1.4)
			var rname := str(rd.get("name", ""))
			var rsz := font.get_string_size(rname, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
			var label_y := rr.position.y + 18.0 if rr.size.y >= 46.0 else rr.get_center().y + 4.0
			draw_string(font, Vector2(rr.get_center().x - rsz.x * 0.5, label_y), rname, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#f6efe2"))

		# 4. 承重外墙与开窗标记
		draw_rect(b_rect, Color("#e7c37c"), false, 3.2)
		if bool(cur.get("show_door", true)):
			_draw_entrance(font, b_rect, sc)

		# 5. 楼梯/梯井（如有上层或自身有多层）
		if floors.size() > 1:
			var stair_uv: Array = cur.get("stair_uv", [0.80, 0.14, 0.94, 0.42])
			var sr := Rect2(
				origin.x + float(stair_uv[0]) * rect_w,
				origin.y + float(stair_uv[1]) * rect_h,
				maxf(18.0, (float(stair_uv[2]) - float(stair_uv[0])) * rect_w),
				maxf(24.0, (float(stair_uv[3]) - float(stair_uv[1])) * rect_h)
			)
			draw_rect(sr, Color(0.90, 0.76, 0.48, 0.25), true)
			draw_rect(sr, Color("#e7c37c"), false, 1.5)
			var steps := 6
			for si in range(1, steps):
				var sy := sr.position.y + sr.size.y * float(si) / float(steps)
				draw_line(Vector2(sr.position.x, sy), Vector2(sr.end.x, sy), Color("#e7c37c"), 1.0)
			draw_string(font, sr.position + Vector2(3.0, -5.0), "梯井", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#f2d68a"))

		# 6. 室内互动设施点位标记
		var devices: Array = cur.get("devices", [])
		for dv in devices:
			var dvd := dv as Dictionary
			var puv: Vector2 = dvd.get("uv", Vector2(0.5, 0.5)) as Vector2
			var dp := Vector2(origin.x + puv.x * rect_w, origin.y + puv.y * rect_h)
			var dcol: Color = dvd.get("color", Color("#7fd6c2")) as Color
			draw_circle(dp, 6.5, Color(0.08, 0.12, 0.20, 0.95))
			draw_circle(dp, 4.5, dcol)
			draw_arc(dp, 7.2, 0.0, TAU, 16, Color("#fff5d8"), 1.2, true)
			var dname := str(dvd.get("name", ""))
			draw_string(font, dp + Vector2(10.0, 4.0), dname, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#fff5d8"))

		# 7. 外围尺寸标注线与指北角标
		draw_string(font, Vector2(origin.x + rect_w * 0.5 - 24.0, origin.y - 12.0), "宽 %.1f m" % bw, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#bfd0e6"))
		draw_string(font, Vector2(origin.x - 54.0, origin.y + rect_h * 0.5), "%.1f m" % bd, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#bfd0e6"))
		draw_string(font, Vector2(16.0, 26.0), "N ↑  北向 · %s 平面蓝图" % str(cur.get("name", "1F")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#e7c37c"))

	func _draw_entrance(font: Font, footprint: Rect2, scale_factor: float) -> void:
		var side := str(_bp.get("door_side", "south"))
		var fraction := float(_bp.get("door_u", 0.5))
		var span := float(_bp.get("door_width", 2.6)) * scale_factor
		var center: Vector2
		var tangent: Vector2
		var label_offset: Vector2
		var entry_label := "▲ 入口" if _floor_idx == 0 else "▲ 平台入口"
		if side == "east" or side == "west":
			var east := side == "east"
			center = Vector2(footprint.end.x if east else footprint.position.x,
				footprint.position.y + footprint.size.y * fraction)
			tangent = Vector2.DOWN * clampf(span, 28.0, footprint.size.y * 0.38) * 0.5
			label_offset = Vector2(8.0 if east else -53.0, -20.0)
			entry_label = "入口"
		else:
			center = Vector2(footprint.position.x + footprint.size.x * fraction, footprint.end.y)
			tangent = Vector2.RIGHT * clampf(span, 28.0, footprint.size.x * 0.38) * 0.5
			label_offset = Vector2(-24.0, 22.0)
		var mint := Color("#7fd6c2")
		draw_line(center - tangent, center + tangent, mint, 5.5, true)
		draw_string(font, center + label_offset, entry_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, mint)
