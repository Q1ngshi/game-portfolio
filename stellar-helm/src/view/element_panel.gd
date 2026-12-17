## 元素图页面（v14）：整页 + 横向长卷 + 四态（已解锁/可见/半格/未到）
##
## 为什么重写而不是改 tech_panel：3×3 是"格子阵"，元素图是"一条长线 + 三支分家 + 合流"，
## 两者连布局模型都不同（列 = 线，行 = 线内顺序）。硬套会把 3×3 的假设写死进新界面。
##
## 交互（与 v12 一致，用户已熟）：
##   · 左键拖动空白 = 平移；滚轮 = 上下滚
##   · 点一次 = 选中（白）；再点同一个 = 确认领悟（扣 EP）；点空白 = 取消
##   · 右上角 × 关闭
extends Control

const P = preload("res://config/params.gd")
const ET = preload("res://src/sim/element_tree.gd")

const C_LEARNED := Color("#3fb27f")
const C_READY := Color("#e0a83c")
const C_HALF := Color("#8b93a3")
const C_FUTURE := Color("#5c6478")
const C_LOCKED := Color("#2c313c")
const C_TEXT := Color("#dfe6f0")
const C_DIM := Color("#8b93a3")
const C_LINE := Color("#4a5060")

const DESIGN := Vector2(1280.0, 720.0)
const VIEW_POS := Vector2(60.0, 76.0)
const VIEW_SIZE := Vector2(1160.0, 520.0)
const CARD := Vector2(250.0, 96.0)
const COL_STEP := 300.0
const ROW_STEP := 122.0
const ORIGIN := Vector2(70.0, 90.0)
const COLUMNS: Array = ["matter", "life", "tech", "magic", "fusion"]   # v20：五列，与 P.ELEMENT_LINES 一致

var root_ref = null
var pending_id: String = ""

var _view: Control = null
var _content: Control = null
var _rp_label: Label = null
var _hint: Label = null
var _cards: Array = []          # {id, box, name, cost, border(list), col, row}
var _lines: Array = []          # ColorRect 连线

var _drag := false
var _drag_moved := false
var _press := Vector2.ZERO
var _last := Vector2.ZERO

var content_size := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	size = DESIGN
	# 高度由**最长列**决定（v20：物质列 9 格，原来写死 3 行会裁掉一半）
	var max_rows: int = 1
	for line in COLUMNS:
		max_rows = maxi(max_rows, (P.ELEMENT_LINE_ORDER.get(String(line), []) as Array).size())
	content_size = Vector2(ORIGIN.x * 2.0 + COL_STEP * float(COLUMNS.size() - 1) + CARD.x,
		ORIGIN.y * 2.0 + ROW_STEP * float(max_rows - 1) + CARD.y)
	_build()
	refresh()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 1.0)
	dim.size = DESIGN
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var title := Label.new()
	title.text = "元素图 · ELEMENTS"
	title.position = Vector2(VIEW_POS.x, 38.0)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", C_TEXT)
	add_child(title)

	_rp_label = Label.new()
	_rp_label.position = Vector2(VIEW_POS.x + 330.0, 42.0)
	_rp_label.add_theme_font_size_override("font_size", 16)
	_rp_label.add_theme_color_override("font_color", C_READY)
	add_child(_rp_label)

	var close := Button.new()
	close.text = "×"
	close.position = Vector2(VIEW_POS.x + VIEW_SIZE.x - 36.0, 36.0)
	close.size = Vector2(32.0, 32.0)
	close.pressed.connect(func(): visible = false)
	add_child(close)

	_view = Control.new()
	_view.position = VIEW_POS
	_view.size = VIEW_SIZE
	_view.clip_contents = true
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)

	var frame := ColorRect.new()
	frame.color = Color(0.05, 0.06, 0.09, 1.0)
	frame.size = VIEW_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(frame)

	_content = Control.new()
	_content.size = content_size
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_content)

	_hint = Label.new()
	_hint.position = Vector2(VIEW_POS.x, VIEW_POS.y + VIEW_SIZE.y + 10.0)
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", C_DIM)
	add_child(_hint)

	# 列标题：让"这是哪条线"一眼可读（长卷没有列标题会迷路）
	for ci in range(COLUMNS.size()):
		var head := Label.new()
		head.text = _line_name(String(COLUMNS[ci]))
		head.position = Vector2(ORIGIN.x + float(ci) * COL_STEP, ORIGIN.y - 34.0)
		head.add_theme_font_size_override("font_size", 16)
		head.add_theme_color_override("font_color", C_DIM)
		_content.add_child(head)

	_build_tree()
	_content.position = Vector2(0.0, 0.0)
	_clamp()


func _build_tree() -> void:
	for ci in range(COLUMNS.size()):
		var line: String = String(COLUMNS[ci])
		var seq: Array = P.ELEMENT_LINE_ORDER.get(line, [])
		var x: float = ORIGIN.x + float(ci) * COL_STEP
		for ri in range(seq.size()):
			var id: String = String(seq[ri])
			var n: Dictionary = P.element_node(id)
			if n.is_empty():
				continue
			var y: float = ORIGIN.y + float(ri) * ROW_STEP
			var box := ColorRect.new()
			box.position = Vector2(x, y)
			box.size = CARD
			box.color = C_LOCKED
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(box)

			var nm := Label.new()
			nm.position = Vector2(x + 12.0, y + 8.0)
			nm.size = Vector2(CARD.x - 24.0, 28.0)
			nm.add_theme_font_size_override("font_size", 18)
			nm.add_theme_color_override("font_color", C_TEXT)
			nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(nm)

			var ds := Label.new()
			ds.position = Vector2(x + 12.0, y + 38.0)
			ds.size = Vector2(CARD.x - 24.0, 40.0)
			ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ds.add_theme_font_size_override("font_size", 12)
			ds.add_theme_color_override("font_color", C_DIM)
			ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(ds)

			var cost := Label.new()
			cost.position = Vector2(x + 12.0, y + CARD.y - 28.0)
			cost.size = Vector2(CARD.x - 24.0, 24.0)
			cost.add_theme_font_size_override("font_size", 14)
			cost.add_theme_color_override("font_color", C_TEXT)
			cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(cost)

			_cards.append({"id": id, "box": box, "name": nm, "desc": ds, "cost": cost,
				"col": ci, "row": ri})

	# 连线：父 → 子
	#   · 跨列（父在左）：肘形 横 → 竖 → 横
	#   · 同列（合成燃料→炮膛、星尘→咏唱）：竖向一条，否则会画出一条 2px 假线
	for c in _cards:
		var cid: String = String(c["id"])
		var cbox: ColorRect = c["box"]
		for par in P.element_node(cid)["parents"]:
			for pc in _cards:
				if String(pc["id"]) != String(par):
					continue
				var pbox: ColorRect = pc["box"]
				var py: float = pbox.position.y + CARD.y * 0.5
				var cy: float = cbox.position.y + CARD.y * 0.5
				if int(pc["col"]) == int(c["col"]):
					# 同列：从父卡底边中点竖直连到子卡顶边中点
					var same_x: float = cbox.position.x + CARD.x * 0.5
					var top_y: float = minf(pbox.position.y + CARD.y, cbox.position.y)
					var bot_y: float = maxf(pbox.position.y, cbox.position.y + CARD.y)
					var vseg := ColorRect.new()
					vseg.position = Vector2(same_x - 1.0, top_y)
					vseg.size = Vector2(2.0, maxf(bot_y - top_y, 2.0))
					vseg.color = C_LINE
					vseg.mouse_filter = Control.MOUSE_FILTER_IGNORE
					_content.add_child(vseg)
					_lines.append({"rect": vseg, "child": cid})
					continue
				var midx: float = cbox.position.x - 26.0
				# 横向：父卡片右缘 → 拐点
				var seg1 := ColorRect.new()
				seg1.position = Vector2(pbox.position.x + CARD.x, py - 1.0)
				seg1.size = Vector2(maxf(midx - (pbox.position.x + CARD.x), 2.0), 2.0)
				seg1.color = C_LINE
				seg1.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_content.add_child(seg1)
				# 纵向：拐点上从父 y 到子 y
				var seg2 := ColorRect.new()
				seg2.position = Vector2(midx - 1.0, minf(py, cy))
				seg2.size = Vector2(2.0, maxf(absf(cy - py), 2.0))
				seg2.color = C_LINE
				seg2.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_content.add_child(seg2)
				# 横向：拐点 → 子卡片左缘
				var seg3 := ColorRect.new()
				seg3.position = Vector2(midx, cy - 1.0)
				seg3.size = Vector2(maxf(cbox.position.x - midx, 2.0), 2.0)
				seg3.color = C_LINE
				seg3.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_content.add_child(seg3)
				for sg in [seg1, seg2, seg3]:
					_lines.append({"rect": sg, "child": cid})

func _clamp() -> void:
	if _content == null:
		return
	var mx: float = minf(0.0, VIEW_SIZE.x - content_size.x)
	var my: float = minf(0.0, VIEW_SIZE.y - content_size.y)
	_content.position.x = clampf(_content.position.x, mx, 0.0)
	_content.position.y = clampf(_content.position.y, my, 0.0)


# ------------------------------------------------ 输入（拖动优先，点击靠命中测试）
func _input(event: InputEvent) -> void:
	if not visible:
		return
	var vrect := Rect2(VIEW_POS, VIEW_SIZE)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not vrect.has_point(mb.position):
					return
				_drag = true
				_drag_moved = false
				_press = mb.position
				_last = mb.position
				accept_event()
			else:
				if _drag and not _drag_moved and vrect.has_point(mb.position):
					_click_at(mb.position)
				_drag = false
				accept_event()
		elif mb.pressed and vrect.has_point(mb.position):
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				scroll_by(70.0)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				scroll_by(-70.0)
				accept_event()
	elif event is InputEventMouseMotion and _drag:
		var mm := event as InputEventMouseMotion
		if not _drag_moved and mm.position.distance_to(_press) > 6.0:
			_drag_moved = true
		if _drag_moved:
			pan_by(mm.position - _last)
		_last = mm.position
		accept_event()


func _click_at(pos: Vector2) -> void:
	var local: Vector2 = pos - VIEW_POS
	for c in _cards:
		var box: ColorRect = c["box"]
		if not box.visible:
			continue
		var r := Rect2(box.position + _content.position, box.size)
		if not r.has_point(local):
			continue
		var id: String = String(c["id"])
		if ET.state_of(id, _unlocked(), _rp()) == "locked":
			return                       # 未到的格子点了没反应（不剧透）
		if pending_id == id:
			confirm_pending()
		else:
			request(id)
		return
	pending_id = ""
	refresh()


# ------------------------------------------------ 数据
func _unlocked() -> Array:
	if root_ref != null and root_ref.has_method("elements_unlocked"):
		return root_ref.elements_unlocked()
	return ET.base_ids()


func _rp() -> float:
	if root_ref == null or not root_ref.has_method("economy"):
		return 0.0
	var eco = root_ref.economy()
	return 0.0 if eco == null else float(eco.ep)   # v257：元素图花 EP


# ------------------------------------------------ 选中 / 确认（断言可直接调）
func request(id: String) -> bool:
	if not ET.can_learn(id, _unlocked(), _rp()):
		pending_id = ""
		refresh()
		return false
	pending_id = id
	refresh()
	return true


func confirm_pending() -> bool:
	if pending_id == "":
		return false
	var id: String = pending_id
	pending_id = ""
	if root_ref == null or not root_ref.has_method("learn_element"):
		refresh()
		return false
	var okd: bool = bool(root_ref.learn_element(id)["ok"])
	refresh()
	return okd


# ------------------------------------------------ 刷新
func refresh() -> void:
	var u: Array = _unlocked()
	var rp: float = _rp()
	if _rp_label != null:
		# 本轮不含经济：顶部优先显示**演变阶段**（纯派生），RP>0 时才附带显示
		var stage_txt: String = "阶段：" + ET.stage_name(ET.stage_of(u))
		_rp_label.text = stage_txt if rp <= 0.0 else "%s · RP %d" % [stage_txt, int(round(rp))]
	if _hint != null:
		_hint.text = "拖动空白平移 · 滚轮上下滚 · 点一次选中，再点一次领悟"
	for ln in _lines:
		var cid: String = String(ln["child"])
		var known_l: bool = u.has(cid) or ET.requirements_met(cid, u) or ET.half_of(cid, u) != "" or ET.foresight(u).has(cid)
		var rect: ColorRect = ln["rect"]
		rect.visible = known_l
		rect.color = C_LINE if u.has(cid) else C_FUTURE

	# 前瞻三格：这些格子的名字可见（还没解锁但能看见往哪走）
	var see: Array = ET.foresight(u)
	for c in _cards:
		var id: String = String(c["id"])
		var n: Dictionary = P.element_node(id)
		var st: String = ET.state_of(id, u, rp)
		var known: bool = u.has(id) or ET.requirements_met(id, u) or st == "half" or see.has(id)
		var box: ColorRect = c["box"]
		var nm: Label = c["name"]
		var ds: Label = c["desc"]
		var cost: Label = c["cost"]

		if not known:
			# 未到：空位，整格藏起来（设计稿 §五「什么都不画」）
			box.visible = false
			nm.visible = false
			ds.visible = false
			cost.visible = false
			continue
		box.visible = true
		nm.visible = true
		ds.visible = true
		cost.visible = true

		nm.text = String(n["name"])
		ds.text = String(n["desc"]) if u.has(id) else ""
		var have_half: bool = (st == "half")
		if u.has(id):
			box.color = C_LEARNED
			cost.text = "已领悟"
			nm.add_theme_color_override("font_color", Color(0.05, 0.12, 0.09))
			ds.add_theme_color_override("font_color", Color(0.10, 0.20, 0.15))
			cost.add_theme_color_override("font_color", Color(0.05, 0.12, 0.09))
		elif id == pending_id:
			box.color = Color("#ffffff")
			cost.text = "再点一次 · %d EP" % int(ET.cost_of(id, u))
			nm.add_theme_color_override("font_color", Color(0.08, 0.08, 0.10))
			ds.add_theme_color_override("font_color", Color(0.25, 0.25, 0.28))
			cost.add_theme_color_override("font_color", Color(0.12, 0.10, 0.06))
		elif st == "ready":
			box.color = C_READY
			cost.text = _cost_text(id, u)
			nm.add_theme_color_override("font_color", Color(0.12, 0.09, 0.02))
			ds.add_theme_color_override("font_color", Color(0.30, 0.22, 0.05))
			cost.add_theme_color_override("font_color", Color(0.12, 0.09, 0.02))
		elif have_half:
			# 半格：空心（暗底浅边）+ 只写"缺的那条线"，不写名字（不剧透）
			box.color = Color(0.10, 0.12, 0.16)
			var miss: String = ET.half_of(id, u)
			cost.text = "缺：%s线" % _line_name(miss)
			nm.add_theme_color_override("font_color", C_HALF)
			cost.add_theme_color_override("font_color", C_HALF)
		elif ET.requirements_met(id, u):
			# 前置满足、点数不够：可见（亮字 + 红价），不能点成"确认"
			box.color = Color(0.16, 0.17, 0.21)
			var need: float = ET.cost_of(id, u) - rp
			cost.text = "%s（差 %d）" % [_cost_text(id, u), int(ceil(need))]
			nm.add_theme_color_override("font_color", C_TEXT)
			cost.add_theme_color_override("font_color", Color("#e0555f"))
		else:
			box.color = C_FUTURE
			cost.text = "往前 %d 格" % P.ELEMENT_FORESIGHT
			nm.add_theme_color_override("font_color", C_TEXT)
			cost.add_theme_color_override("font_color", C_DIM)


## 价格文案：本轮所有 cost = 0（不含经济）⇒ 显示"可领悟"而不是"0 RP"
func _cost_text(id: String, u: Array) -> String:
	var c: float = ET.cost_of(id, u)
	if c <= 0.0:
		return "可领悟"
	return "%d RP" % int(c)


func _line_name(line: String) -> String:
	return String(P.ELEMENT_LINE_NAMES.get(line, "?"))


# ------------------------------------------------ 测试/调试入口（与 tech_panel 同名同义）
func scroll_by(dy: float) -> void:
	if _content == null:
		return
	_content.position.y += dy
	_clamp()


func pan_by(delta: Vector2) -> void:
	if _content == null:
		return
	_content.position += delta
	_clamp()


func content_pos() -> Vector2:
	return Vector2.ZERO if _content == null else _content.position


func view_size() -> Vector2:
	return VIEW_SIZE


func content_dim() -> Vector2:
	return content_size
