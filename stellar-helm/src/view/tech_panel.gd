## 科技树页面（v12 白模 · 整页可滑动）
##
## 为什么是"页面 + 可拖内容"而不是一块小面板：
## 9 个节点将来会变成 20+，面板固定大小必然塞不下；先把它做成"地图"——
## 内容比视口大，按住拖动平移、滚轮上下滚，节点才敢放大到看得清。
##
## 交互：
##   · 左键**拖动空白** = 平移整棵树
##   · 滚轮 = 上下滚
##   · 左键**点节点** = 选中（变白）；**再点同一个** = 确认购买（扣 RP）；点空白 = 取消
##   · 右上角 × 关闭本页
extends Control

const P = preload("res://config/params.gd")

const C_UNLOCKED := Color("#3fb27f")
const C_BUYABLE := Color("#e0a83c")
const C_LOCKED := Color("#3a3f4b")
const C_TEXT := Color("#dfe6f0")
const C_TEXT_DIM := Color("#8b93a3")
const C_LINE := Color("#4a5060")
const C_WARN := Color("#e0555f")      # v13：RP 不够时的价格（红）
const TOAST_SEC := 2.6                # 「已解锁 XX」提示停留时长（秒）

const DESIGN := Vector2(1280.0, 720.0)
const VIEW_POS := Vector2(60.0, 76.0)
const VIEW_SIZE := Vector2(1160.0, 536.0)
const CONTENT_SIZE := Vector2(2260.0, 760.0)      # v261：5 支列（230+4×400+300+余量）
const CARD := Vector2(300.0, 132.0)
const COL_STEP := 400.0
## v261：分支数 - 1 的固定值（给布局断言用；加分支时要一起改）
const TECH_COLS_MAX_INDEX_FOR_TEST := 4
const ROW_STEP := 200.0
const TREE_ORIGIN := Vector2(230.0, 196.0)

var root_ref = null
var pending_id: String = ""       # 待确认节点（点一次选中，再点一次才买）

var _view: Control = null
var _content: Control = null
var _rp_label: Label = null
var _hint: Label = null
var _toast: Label = null          # v13：买完那一行「已解锁 XX」
var _toast_t: float = 0.0
var _cards: Array = []            # {id, box, name, desc, cost, tier, branch}

var _drag := false
var _drag_moved := false
var _press_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	size = DESIGN
	_build()
	refresh()


func _build() -> void:
	# ---- 整页遮罩：把经营界面压暗，明确"你现在在另一页" ----
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 1.0)   # 不透明：研究页是独立一页，不要背后的 HUD 透过来
	dim.size = DESIGN
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var title := Label.new()
	title.text = "科技树 · RESEARCH"
	title.position = Vector2(VIEW_POS.x, 38.0)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", C_TEXT)
	add_child(title)

	_rp_label = Label.new()
	_rp_label.position = Vector2(VIEW_POS.x + 300.0, 42.0)
	_rp_label.add_theme_font_size_override("font_size", 16)
	_rp_label.add_theme_color_override("font_color", C_BUYABLE)
	add_child(_rp_label)

	var close := Button.new()
	close.text = "×"
	close.position = Vector2(VIEW_POS.x + VIEW_SIZE.x - 36.0, 36.0)
	close.size = Vector2(32.0, 32.0)
	close.pressed.connect(func(): visible = false)
	add_child(close)

	# ---- 视口（裁剪）+ 内容（可拖）----
	_view = Control.new()
	_view.position = VIEW_POS
	_view.size = VIEW_SIZE
	_view.clip_contents = true
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE    # 输入统一走本页的 _input（拖动优先）
	add_child(_view)

	var frame := ColorRect.new()
	frame.color = Color(0.05, 0.06, 0.09, 1.0)
	frame.size = VIEW_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(frame)

	_content = Control.new()
	_content.size = CONTENT_SIZE
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_content)

	_hint = Label.new()
	_hint.position = Vector2(VIEW_POS.x, VIEW_POS.y + VIEW_SIZE.y + 10.0)
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", C_TEXT_DIM)
	add_child(_hint)

	# v13 买完提示：横在标题右边，不挡卡片、不压提示行
	_toast = Label.new()
	_toast.position = Vector2(VIEW_POS.x + 470.0, 42.0)
	_toast.add_theme_font_size_override("font_size", 16)
	_toast.add_theme_color_override("font_color", C_UNLOCKED)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	add_child(_toast)

	_build_tree()
	_content.position = Vector2(
		clampf((VIEW_SIZE.x - CONTENT_SIZE.x) * 0.5, VIEW_SIZE.x - CONTENT_SIZE.x, 0.0),
		clampf((VIEW_SIZE.y - CONTENT_SIZE.y) * 0.5, VIEW_SIZE.y - CONTENT_SIZE.y, 0.0))


func _build_tree() -> void:
	for ci in range(P.TECH_BRANCHES.size()):
		var branch: String = String(P.TECH_BRANCHES[ci])
		var col_x: float = TREE_ORIGIN.x + float(ci) * COL_STEP

		var head := Label.new()
		head.text = String(P.TECH_BRANCH_NAMES.get(branch, "?"))
		head.position = Vector2(col_x, TREE_ORIGIN.y - 52.0)
		head.add_theme_font_size_override("font_size", 20)
		head.add_theme_color_override("font_color", C_TEXT)
		_content.add_child(head)

		for tier in range(3, 0, -1):      # L3 在上、L1 在下
			var id: String = ""
			for n in P.TECH_NODES:
				if String(n["branch"]) == branch and int(n["tier"]) == tier:
					id = String(n["id"])
			if id == "":
				continue
			var card_y: float = TREE_ORIGIN.y + float(3 - tier) * ROW_STEP
			# 连线（本层底部 → 下一层顶部）
			if tier < 3:
				var ln := ColorRect.new()
				ln.color = C_LINE
				ln.position = Vector2(col_x + CARD.x * 0.5 - 1.5, card_y + CARD.y)
				ln.size = Vector2(3.0, ROW_STEP - CARD.y)
				ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_content.add_child(ln)

			var box := ColorRect.new()
			box.position = Vector2(col_x, card_y)
			box.size = CARD
			box.color = C_LOCKED
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(box)

			var nm := Label.new()
			nm.position = box.position + Vector2(14.0, 8.0)
			nm.size = Vector2(CARD.x - 28.0, 30.0)
			nm.add_theme_font_size_override("font_size", 18)
			nm.add_theme_color_override("font_color", C_TEXT)
			nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(nm)

			var ds := Label.new()
			ds.position = box.position + Vector2(14.0, 42.0)
			ds.size = Vector2(CARD.x - 28.0, 46.0)
			ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ds.add_theme_font_size_override("font_size", 14)
			ds.add_theme_color_override("font_color", C_TEXT_DIM)
			ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(ds)

			var cost := Label.new()
			cost.position = box.position + Vector2(14.0, CARD.y - 32.0)
			cost.size = Vector2(CARD.x - 28.0, 26.0)
			cost.add_theme_font_size_override("font_size", 16)
			cost.add_theme_color_override("font_color", C_TEXT)
			cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(cost)

			_cards.append({"id": id, "box": box, "name": nm, "desc": ds, "cost": cost,
				"tier": tier, "branch": branch})


## v13「已解锁 XX」提示：只活 TOAST_SEC 秒，自己消失（不打断操作）
func _process(delta: float) -> void:
	if _toast_t <= 0.0:
		return
	_toast_t -= delta
	if _toast_t <= 0.0:
		_toast_t = 0.0
		if _toast != null:
			_toast.visible = false


func show_toast(t: String) -> void:
	if _toast == null:
		return
	_toast.text = t
	_toast.visible = true
	_toast_t = TOAST_SEC


func toast_text() -> String:
	return "" if _toast == null or not _toast.visible else String(_toast.text)


## 测试/调试用：某张卡现在显示的文案与颜色
func card_state(id: String) -> Dictionary:
	for c in _cards:
		if String(c["id"]) == id:
			var cl: Label = c["cost"]
			return {"name": String((c["name"] as Label).text),
				"cost": String(cl.text), "color": cl.get_theme_color("font_color"),
				"box": (c["box"] as ColorRect).color}
	return {}


func hint_text() -> String:
	return "" if _hint == null else String(_hint.text)


## 滚动/平移（抽成方法：既是输入处理，也能被断言直接验证夹取边界）
func scroll_by(dy: float) -> void:
	if _content == null:
		return
	_content.position.y += dy
	_clamp_content()


func pan_by(delta: Vector2) -> void:
	if _content == null:
		return
	_content.position += delta
	_clamp_content()


## 测试/调试用：内容左上角在视口内的偏移，以及视口尺寸
func content_pos() -> Vector2:
	return Vector2.ZERO if _content == null else _content.position


func view_size() -> Vector2:
	return VIEW_SIZE


func content_size() -> Vector2:
	return CONTENT_SIZE


func _clamp_content() -> void:
	if _content == null or _view == null:
		return
	var min_x: float = minf(0.0, VIEW_SIZE.x - CONTENT_SIZE.x)
	var min_y: float = minf(0.0, VIEW_SIZE.y - CONTENT_SIZE.y)
	_content.position.x = clampf(_content.position.x, min_x, 0.0)
	_content.position.y = clampf(_content.position.y, min_y, 0.0)
	_update_hint()


## v13 滚动提示：内容比视口高，玩家不知道下面还有东西 ⇒ 提示行自己报方向
func _update_hint() -> void:
	if _hint == null or _content == null:
		return
	var base: String = "拖动空白平移 · 滚轮上下滚 · 点节点选中，再点一次确认"
	if pending_id != "":
		var n: Dictionary = P.tech_node(pending_id)
		base = "再点一次确认：%s · %d RP（点空白取消）" % [
			P.tech_name(pending_id), int(P.tech_cost(n))]
	var min_y: float = minf(0.0, VIEW_SIZE.y - CONTENT_SIZE.y)
	var extra: Array = []
	if _content.position.y < -0.5:
		extra.append("↑ 上方还有")
	if _content.position.y > min_y + 0.5:
		extra.append("↓ 下方还有（L1 那一排在底下）")
	if not extra.is_empty():
		var tail: String = ""
		for e in extra:
			tail += ("" if tail == "" else " ") + String(e)
		base += " ｜ " + tail
	_hint.text = base


# ------------------------------------------------ 拖动 / 滚轮 / 点击
func _input(event: InputEvent) -> void:
	if not visible:
		return
	var vrect: Rect2 = Rect2(VIEW_POS, VIEW_SIZE)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not vrect.has_point(mb.position):
					return
				_drag = true
				_drag_moved = false
				_press_pos = mb.position
				_last_pos = mb.position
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
		if not _drag_moved and mm.position.distance_to(_press_pos) > 6.0:
			_drag_moved = true
		if _drag_moved:
			pan_by(mm.position - _last_pos)
		_last_pos = mm.position
		accept_event()


## 命中测试（拖动时不会触发：_drag_moved 已置位）
func _click_at(pos: Vector2) -> void:
	var local: Vector2 = pos - VIEW_POS
	for c in _cards:
		var box: ColorRect = c["box"]
		var r := Rect2(box.position + _content.position, box.size)
		if r.has_point(local):
			var id: String = String(c["id"])
			if pending_id == id:
				confirm_pending()
			else:
				request(id)
			return
	pending_id = ""      # 点空白 = 取消选中
	refresh()


# ------------------------------------------------ 选中 / 确认（可被断言直接调用）
func request(id: String) -> bool:
	var tech = _tech()
	if tech == null or not tech.can_buy(id, _rp()):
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
	if root_ref == null or not root_ref.has_method("buy_tech"):
		refresh()
		return false
	var okd: bool = bool(root_ref.buy_tech(id))
	if okd:
		show_toast("已解锁 · " + P.tech_name(id))
	refresh()
	return okd


func _tech():
	if root_ref == null and get_parent() != null:
		root_ref = get_parent().get("root_ref")
	if root_ref == null or not root_ref.has_method("tech"):
		return null
	return root_ref.tech()


func _rp() -> float:
	if root_ref == null and get_parent() != null:
		root_ref = get_parent().get("root_ref")
	if root_ref == null or not root_ref.has_method("economy"):
		return 0.0
	var eco = root_ref.economy()
	return 0.0 if eco == null else float(eco.rp)


func refresh() -> void:
	var rp: float = _rp()
	var tech = _tech()
	if _rp_label != null:
		_rp_label.text = "RP %d" % int(round(rp))
	_update_hint()
	if tech == null:
		return
	for c in _cards:
		var id: String = String(c["id"])
		var n: Dictionary = P.tech_node(id)
		var cost: float = P.tech_cost(n)
		var box: ColorRect = c["box"]
		var nm: Label = c["name"]
		var ds: Label = c["desc"]
		var cl: Label = c["cost"]
		nm.text = P.tech_name(id)
		ds.text = String(n["desc"])
		if tech.has(id):
			box.color = C_UNLOCKED
			cl.text = "已解锁 ✓"
			nm.add_theme_color_override("font_color", Color(0.05, 0.12, 0.09))
			ds.add_theme_color_override("font_color", Color(0.09, 0.20, 0.14))
			cl.add_theme_color_override("font_color", Color(0.05, 0.12, 0.09))
		elif id == pending_id:
			box.color = Color("#ffffff")
			cl.text = "再点一次确认 · %d RP" % int(cost)
			nm.add_theme_color_override("font_color", Color(0.08, 0.08, 0.10))
			ds.add_theme_color_override("font_color", Color(0.25, 0.25, 0.28))
			cl.add_theme_color_override("font_color", Color(0.12, 0.10, 0.06))
		elif tech.can_buy(id, rp):
			box.color = C_BUYABLE
			cl.text = "%d RP" % int(cost)
			nm.add_theme_color_override("font_color", Color(0.12, 0.09, 0.02))
			ds.add_theme_color_override("font_color", Color(0.30, 0.22, 0.05))
			cl.add_theme_color_override("font_color", Color(0.12, 0.09, 0.02))
		elif tech.prereq_ok(id):
			# v13：前置有了、纯粹差钱 ⇒ 价格标红并写出还差多少（以前只会灰着，玩家不知道差在哪）
			box.color = C_LOCKED
			var missing: int = int(ceil(cost - rp))
			cl.text = "缺 %d RP（需 %d）" % [maxi(missing, 1), int(cost)]
			nm.add_theme_color_override("font_color", Color("#a8b1c2"))
			ds.add_theme_color_override("font_color", Color("#7d8698"))
			cl.add_theme_color_override("font_color", C_WARN)
		else:
			box.color = C_LOCKED
			cl.text = "前置未解锁"
			nm.add_theme_color_override("font_color", Color("#a8b1c2"))
			ds.add_theme_color_override("font_color", Color("#7d8698"))
			cl.add_theme_color_override("font_color", Color("#c8d0de"))
