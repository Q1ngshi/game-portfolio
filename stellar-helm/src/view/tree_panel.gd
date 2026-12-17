## 科技/魔法树页面（v32）：一条链 + 3 个岔口，**滚轮上下翻**。
## 只显示你选的那一条线：没选边时 2 个入口；选边后另一侧整条不显示 ⇒ 每行最多 2 张卡。
## 内容放不进一屏时用滚轮上下滚（也支持拖动空白处）。
extends Control

const P = preload("res://config/params.gd")
const TW = preload("res://src/sim/tree_web.gd")

const C_TECH := Color("#4aa8d8")
const C_MAGIC := Color("#b073d8")
const C_PICKED := Color("#3fb27f")
const C_LOCKED := Color("#2c313c")
const C_READY := Color("#e0a83c")
const C_MAGIC_READY := Color("#8a5fb8")
const C_TEXT := Color("#dfe6f0")
const C_DIM := Color("#8b93a3")
const C_LINE := Color("#4a5060")

const DESIGN := Vector2(1280.0, 720.0)
const VIEW_POS := Vector2(0.0, 96.0)
const VIEW_SIZE := Vector2(1280.0, 580.0)
const CARD := Vector2(252.0, 72.0)
const X_MID := 514.0
const X_LEFT := 340.0
const X_RIGHT := 688.0
const Y_TOP := 40.0
const Y_STEP := 92.0

var root_ref = null
var pending_id: String = ""

var _rp: Label = null
var _geo: Label = null
var _ending: Label = null
var _hint: Label = null
var _routes_label: Label = null
var _view: Control = null
var _content: Control = null
var _cards: Array = []
var _lines: Array = []
var _bias_buttons: Array = []
var _matter_rows: Array = []
var _matter_note: Label = null
var _mode: String = "matter"
var _mode_buttons: Array = []
var _tech_note: Label = null
var _dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO
var _drag_moved: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	size = DESIGN
	_build()
	refresh()


func _x_for(n: Dictionary) -> float:
	var layer: int = int(n["layer"])
	if layer == 1:
		return X_LEFT if String(n["side"]) == "tech" else X_RIGHT
	if layer == 4 or layer == 6:
		var sibs: Array = []
		for m in P.tree_layer_nodes(layer):
			if String(m["side"]) == String(n["side"]):
				sibs.append(m)
		for i in range(sibs.size()):
			if String(sibs[i]["id"]) == String(n["id"]):
				return X_LEFT if i == 0 else X_RIGHT
	return X_MID


func _content_height() -> float:
	return Y_TOP + 5.0 * Y_STEP + CARD.y + 20.0


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 1.0)
	dim.size = DESIGN
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var title := Label.new()
	title.text = ("科技 / 魔法树（预览）" if not _has_human() else "科技 / 魔法树") if _tech_mode() else "星球物质"
	title.position = Vector2(40.0, 12.0)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", C_TEXT)
	add_child(title)

	_rp = Label.new()
	_rp.position = Vector2(300.0, 16.0)
	_rp.add_theme_font_size_override("font_size", 16)
	_rp.add_theme_color_override("font_color", C_READY)
	add_child(_rp)

	_ending = Label.new()
	_ending.position = Vector2(620.0, 16.0)
	_ending.add_theme_font_size_override("font_size", 15)
	_ending.add_theme_color_override("font_color", C_TEXT)
	add_child(_ending)

	var close := Button.new()
	close.text = "×"
	close.position = Vector2(1200.0, 10.0)
	close.size = Vector2(30.0, 30.0)
	close.pressed.connect(func(): visible = false)
	add_child(close)

	_geo = Label.new()
	_geo.position = Vector2(40.0, 52.0)
	_geo.add_theme_font_size_override("font_size", 14)
	_geo.add_theme_color_override("font_color", C_DIM)
	add_child(_geo)

	var keys: Array = P.GEO_BIASES.keys()
	for i in range(keys.size()):
		var k: String = String(keys[i])
		var b := Button.new()
		b.text = String(P.GEO_BIASES[k]["name"])
		b.position = Vector2(470.0 + float(i) * 92.0, 46.0)
		b.size = Vector2(86.0, 26.0)
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(func(): _on_bias(k))
		add_child(b)
		_bias_buttons.append(b)

	var adv := Button.new()
	adv.text = "推进地质（能量 %d）" % int(P.GEO_STEP_ENERGY)
	adv.position = Vector2(760.0, 46.0)
	adv.size = Vector2(200.0, 26.0)
	adv.add_theme_font_size_override("font_size", 12)
	adv.pressed.connect(func(): _on_advance())
	add_child(adv)

	_routes_label = Label.new()
	_routes_label.position = Vector2(40.0, 74.0)
	_routes_label.add_theme_font_size_override("font_size", 13)
	_routes_label.add_theme_color_override("font_color", C_DIM)
	add_child(_routes_label)

	_hint = Label.new()
	_hint.position = Vector2(40.0, 690.0)
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", C_DIM)
	add_child(_hint)

	_view = Control.new()
	_view.position = VIEW_POS
	_view.size = VIEW_SIZE
	_view.clip_contents = true
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)

	_content = Control.new()
	_content.position = Vector2.ZERO
	_content.size = Vector2(DESIGN.x, _content_height())
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_content)

	_build_cards()
	_build_matter()
	_build_mode_tabs()


func _build_mode_tabs() -> void:
	var specs: Array = [["matter", "物质"], ["tech", "技术 / 魔法"]]
	for i in range(specs.size()):
		var b := Button.new()
		b.text = String(specs[i][1])
		b.position = Vector2(980.0 + float(i) * 110.0, 46.0)
		b.size = Vector2(104.0, 26.0)
		b.add_theme_font_size_override("font_size", 12)
		var k: String = String(specs[i][0])
		b.pressed.connect(func(): _set_mode(k))
		add_child(b)
		_mode_buttons.append(b)
	_tech_note = Label.new()
	_tech_note.position = Vector2(60.0, 286.0)
	_tech_note.add_theme_font_size_override("font_size", 13)
	_tech_note.add_theme_color_override("font_color", C_DIM)
	add_child(_tech_note)


func _set_mode(k: String) -> void:
	_mode = k
	refresh()


## 有没有人类：没有人类之前技术/魔法不能点
func _has_human() -> bool:
	if root_ref != null and root_ref.has_method("has_human"):
		return bool(root_ref.has_human())
	return false


func _tech_mode() -> bool:
	return _mode == "tech"


func _build_matter() -> void:
	var title2 := Label.new()
	title2.text = "星球物质" if _layer() < 2 else "星球物质（还没有人类：技术 / 魔法尚未开启）"
	title2.position = Vector2(60.0, 286.0)
	title2.add_theme_font_size_override("font_size", 14)
	title2.add_theme_color_override("font_color", C_DIM)
	add_child(title2)

	# 六个物质台阶：横向排开，走到哪亮到哪
	for i in range(P.GEO_MAX_STEP):
		var x: float = 60.0 + float(i) * 190.0
		var box := ColorRect.new()
		box.position = Vector2(x, 140.0)
		box.size = Vector2(170.0, 96.0)
		box.color = C_LOCKED
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(box)
		var nm := Label.new()
		nm.position = Vector2(x + 10.0, 150.0)
		nm.size = Vector2(150.0, 26.0)
		nm.add_theme_font_size_override("font_size", 16)
		nm.add_theme_color_override("font_color", C_TEXT)
		add_child(nm)
		var st := Label.new()
		st.position = Vector2(x + 10.0, 180.0)
		st.size = Vector2(150.0, 44.0)
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st.add_theme_font_size_override("font_size", 11)
		st.add_theme_color_override("font_color", C_DIM)
		add_child(st)
		_matter_rows.append({"idx": i, "box": box, "name": nm, "state": st})

	_matter_note = Label.new()
	_matter_note.position = Vector2(60.0, 258.0)
	_matter_note.add_theme_font_size_override("font_size", 13)
	_matter_note.add_theme_color_override("font_color", C_DIM)
	add_child(_matter_note)


func _build_cards() -> void:
	for n in P.TREE_NODES:
		var id: String = String(n["id"])
		var layer: int = int(n["layer"])
		var side: String = String(n["side"])
		var x: float = _x_for(n)
		var y: float = Y_TOP + float(layer - 1) * Y_STEP

		var tag := Label.new()
		tag.text = "第 %d 层 ｜ %s" % [layer, ("科技" if side == "tech" else "魔法")]
		tag.position = Vector2(x, y - 18.0)
		tag.add_theme_font_size_override("font_size", 12)
		tag.add_theme_color_override("font_color", C_TECH if side == "tech" else C_MAGIC)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(tag)

		var box := ColorRect.new()
		box.position = Vector2(x, y)
		box.size = CARD
		box.color = C_LOCKED
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(box)

		var nm := Label.new()
		nm.text = String(n["name"])
		nm.position = Vector2(x + 10.0, y + 2.0)
		nm.size = Vector2(CARD.x - 20.0, 24.0)
		nm.add_theme_font_size_override("font_size", 16)
		nm.add_theme_color_override("font_color", C_TEXT)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(nm)

		var un := Label.new()
		un.text = String(n["unlock"])
		un.position = Vector2(x + 10.0, y + 26.0)
		un.size = Vector2(CARD.x - 20.0, 20.0)
		un.add_theme_font_size_override("font_size", 11)
		un.add_theme_color_override("font_color", C_DIM)
		un.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(un)

		var cost := Label.new()
		cost.position = Vector2(x + 10.0, y + 48.0)
		cost.size = Vector2(CARD.x - 20.0, 20.0)
		cost.add_theme_font_size_override("font_size", 12)
		cost.add_theme_color_override("font_color", C_TEXT)
		cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(cost)

		_cards.append({"id": id, "layer": layer, "side": side, "x": x, "y": y,
			"box": box, "name": nm, "unlock": un, "cost": cost, "tag": tag})


# ------------------------------------------------ 数据
func _picked() -> Array:
	if root_ref != null and root_ref.has_method("tree_picked"):
		return root_ref.tree_picked()
	return []


func _eco():
	if root_ref == null or not root_ref.has_method("economy"):
		return null
	return root_ref.economy()


func _tp() -> float:
	var e = _eco()
	return 0.0 if e == null else float(e.rp)


func _mp() -> float:
	var e = _eco()
	return 0.0 if e == null else float(e.mp)


func _energy() -> float:
	var e = _eco()
	return 0.0 if e == null else float(e.energy)


func _geo_state() -> Dictionary:
	if root_ref != null and root_ref.has_method("geo_state"):
		return root_ref.geo_state()
	return {"bias": "", "step": 0, "label": "", "max": 0}


# ------------------------------------------------ 滚动
func scroll_by(dy: float) -> void:
	if _content == null:
		return
	var lo: float = minf(0.0, VIEW_SIZE.y - _content_height())
	_content.position.y = clampf(_content.position.y + dy, lo, 0.0)


func content_pos() -> Vector2:
	return Vector2.ZERO if _content == null else _content.position


# ------------------------------------------------ 交互
func _on_bias(key: String) -> void:
	if root_ref == null or not root_ref.has_method("choose_bias"):
		return
	if String(_geo_state()["bias"]) != "":
		_hint.text = "地形倾向已经定了（本局不可改）"
		return
	root_ref.choose_bias(key)
	refresh()


func _on_advance() -> void:
	if root_ref == null or not root_ref.has_method("advance_geology"):
		return
	var r: Dictionary = root_ref.advance_geology()
	_hint.text = ("推进到：%s" % String(r.get("name", ""))) if bool(r["ok"]) else String(r["reason"])
	refresh()


func request(id: String) -> bool:
	if not _has_human():
		pending_id = ""
		_hint.text = "把地质推起来" if _layer() < 2 else "还没有人类：技术 / 魔法尚未开启（先推进物质）"
		refresh()
		return false
	var chk: Dictionary = TW.can_pick(id, _picked(), _tp(), _mp())
	if not bool(chk["ok"]):
		pending_id = ""
		_hint.text = String(chk["reason"])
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
	if root_ref == null or not root_ref.has_method("pick_tree"):
		refresh()
		return false
	var r: Dictionary = root_ref.pick_tree(id)
	_hint.text = ("已选：%s" % String(P.tree_node(id)["name"])) if bool(r["ok"]) else String(r.get("reason", "失败"))
	refresh()
	return true


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		visible = false
		accept_event()
		return
	var vrect := Rect2(VIEW_POS, VIEW_SIZE)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			scroll_by(64.0)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			scroll_by(-64.0)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			# 点在按钮上就让按钮自己处理（否则 _input 里 accept_event 会把按钮吃掉）
			for b in _mode_buttons:
				if Rect2(b.position, b.size).has_point(mb.position):
					return
			for b in _bias_buttons:
				if Rect2(b.position, b.size).has_point(mb.position):
					return
			if mb.pressed:
				if vrect.has_point(mb.position):
					_dragging = true
					_drag_moved = false
					_drag_last = mb.position
			else:
				if _dragging and not _drag_moved and vrect.has_point(mb.position):
					var local: Vector2 = mb.position - VIEW_POS - _content.position
					_click_at(local)
				_dragging = false
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var d: Vector2 = mm.position - _drag_last
		if d.length() > 4.0:
			_drag_moved = true
		if _drag_moved:
			scroll_by(d.y)
		_drag_last = mm.position
		accept_event()


func _click_at(local: Vector2) -> void:
	for c in _cards:
		var box: ColorRect = c["box"]
		if not box.visible:
			continue
		if Rect2(box.position, box.size).has_point(local):
			var id: String = String(c["id"])
			if id == pending_id:
				confirm_pending()
			else:
				request(id)
			return
	pending_id = ""
	refresh()


# ------------------------------------------------ 刷新
func refresh() -> void:
	var picked: Array = _picked()
	var tp: float = _tp()
	var mp: float = _mp()
	var locked: Array = TW.locked_ids(picked)
	if not _has_human():
		_mode = "matter"          # 没人之前只有物质演变
	var side: String = TW.chosen_side(picked)
	if _rp != null:
		_rp.text = "TP %d ｜ MP %d ｜ 能量 %d" % [int(tp), int(mp), int(_energy())]
	if _routes_label != null:
		var routes: Array = []
		if root_ref != null and root_ref.has_method("material_routes"):
			routes = root_ref.material_routes()
		var names2: Array = []
		for r in routes:
			names2.append(String(P.MAT_NAMES.get(String(r), String(r))))
		var empty_hint: String = "（无：先把地质推起来）"
		if root_ref != null and root_ref.sim != null and root_ref.sim.progress_layer() >= 2:
			empty_hint = "（无：先去吸收一颗星球）"
		_routes_label.text = "已解锁物质路线：" + ("、".join(names2) if names2.size() > 0 else empty_hint)
	if _ending != null:
		if _tech_mode():
			var e: Dictionary = TW.ending_of(picked)
			_ending.text = "结局：%s ｜ 已选 %d 格" % [String(e["name"]), int(e["count"])]
		else:
			var st0: Dictionary = _geo_state()
			_ending.text = "阶段：%s ｜ 地质 %d/%d" % [
		String(st0.get("stage_name", "Ⅰ 荒芜")), int(st0["step"]), P.GEO_MAX_STEP]
	if root_ref != null and root_ref.sim != null and root_ref.sim.has_method("last_gate_text"):
		var lg: String = root_ref.sim.last_gate_text()
		if lg != "":
			_ending.text += "　｜　" + lg
	if root_ref != null and root_ref.sim != null and root_ref.sim.has_method("clear_text") \
			and root_ref.sim.has_human():
		_ending.text += "　｜　" + root_ref.sim.clear_text()
	if root_ref != null and root_ref.sim != null and root_ref.sim.has_method("snowball_text"):
		var sb: String = root_ref.sim.snowball_text()
		if sb != "":
			_ending.text += "　｜　" + sb
			_ending.add_theme_color_override("font_color", Color(0.55, 0.78, 0.95))
	if root_ref != null and root_ref.has_method("is_doomed") and root_ref.is_doomed():
		_ending.text += "　✕ 本局已注定无生命：%s" % String(root_ref.doom_reason())
		_ending.add_theme_color_override("font_color", Color(0.86, 0.42, 0.38))
	var st: Dictionary = _geo_state()
	if _geo != null:
		_geo.text = "地质：%s %d/%d ｜ 当前：%s" % [
			("—" if String(st["bias"]) == "" else String(P.GEO_BIASES[String(st["bias"])]["name"])),
			int(st["step"]), int(st["max"]), String(st["label"])]
	for b in _bias_buttons:
		b.disabled = String(st["bias"]) != ""

	# 物质页
	for b in _mode_buttons:
		# 没有人类：技术/魔法页签整块不存在（人还没出现，哪来的石工水轮）
		if String(b.text) == "技术 / 魔法" and not _has_human():
			b.visible = false
		b.disabled = (String(b.text) == ("物质" if _tech_mode() else "技术 / 魔法"))
	if _tech_note != null:
		_tech_note.visible = _tech_mode()
		_tech_note.text = "" if _has_human() else "还没有人类：技术 / 魔法尚未开启（下面只是预览，点不动）"
	for row in _matter_rows:
		var b2: ColorRect = row["box"]
		b2.visible = not _tech_mode()
		(row["name"] as Label).visible = not _tech_mode()
		(row["state"] as Label).visible = not _tech_mode()
	if _matter_note != null:
		_matter_note.visible = not _tech_mode()
	if not _tech_mode():
		var order: Array = []
		if String(st["bias"]) != "":
			order = P.GEO_BIASES[String(st["bias"])]["order"]
		for row in _matter_rows:
			var i: int = int(row["idx"])
			var box2: ColorRect = row["box"]
			var nm2: Label = row["name"]
			var st2: Label = row["state"]
			if order.is_empty():
				nm2.text = "第 %d 格" % (i + 1)
				st2.text = "先选地形倾向"
				box2.color = C_LOCKED
				continue
			var nid: String = String(order[i])
			nm2.text = String(P.element_node(nid).get("name", nid))
			if i < int(st["step"]):
				box2.color = C_PICKED
				st2.text = "已出现"
				nm2.add_theme_color_override("font_color", Color(0.05, 0.12, 0.09))
			elif i == int(st["step"]):
				box2.color = C_READY
				st2.text = "推进可得"
				nm2.add_theme_color_override("font_color", Color(0.10, 0.08, 0.04))
			else:
				box2.color = C_LOCKED
				st2.text = "还没到"
		if _matter_note != null:
			_matter_note.text = "推进靠能量（%d/格）：砸地质就少打几发。三种地形倾向的顺序不同，第一格就不一样。" % int(P.GEO_STEP_ENERGY)

	for c in _cards:
		var id: String = String(c["id"])
		var cs: String = String(c["side"])
		var box: ColorRect = c["box"]
		var nm: Label = c["name"]
		var un: Label = c["unlock"]
		var cost: Label = c["cost"]
		var tag: Label = c["tag"]
		var n: Dictionary = P.tree_node(id)
		# 没选边：只显示两个入口（避免四条线并排 = 看起来像 4 选 1）
		# 选边之后：只显示你那一侧
		var show: bool = _tech_mode() and ((int(c["layer"]) == 1) if side == "" else (cs == side))
		box.visible = show
		nm.visible = show
		un.visible = show
		cost.visible = show
		tag.visible = show
		if not show:
			continue
		var is_picked: bool = picked.has(id)
		var chk: Dictionary = TW.can_pick(id, picked, tp, mp)
		var is_locked: bool = locked.has(id)
		if is_picked:
			box.color = C_PICKED
			cost.text = "已选"
			nm.add_theme_color_override("font_color", Color(0.05, 0.12, 0.09))
			un.add_theme_color_override("font_color", Color(0.10, 0.20, 0.15))
			cost.add_theme_color_override("font_color", Color(0.05, 0.12, 0.09))
		elif id == pending_id:
			box.color = Color("#ffffff")
			cost.text = "再点一次 · %d" % int(float(n["cost"]))
			nm.add_theme_color_override("font_color", Color(0.08, 0.08, 0.10))
			un.add_theme_color_override("font_color", Color(0.30, 0.30, 0.34))
			cost.add_theme_color_override("font_color", Color(0.10, 0.08, 0.04))
		elif bool(chk["ok"]):
			box.color = C_READY if cs == "tech" else C_MAGIC_READY
			cost.text = "%s %d" % [("TP" if cs == "tech" else "MP"), int(float(n["cost"]))]
			nm.add_theme_color_override("font_color", Color(0.10, 0.08, 0.04))
			un.add_theme_color_override("font_color", Color(0.22, 0.18, 0.10))
			cost.add_theme_color_override("font_color", Color(0.10, 0.08, 0.04))
		else:
			box.color = C_LOCKED
			var need_mat: String = String(n.get("req_mat", ""))
			var routes2: Array = []
			if root_ref != null and root_ref.has_method("material_routes"):
				routes2 = root_ref.material_routes()
			if need_mat != "" and routes2.size() > 0 and not routes2.has(need_mat):
				cost.text = "缺「%s」路线" % String(P.MAT_NAMES.get(need_mat, need_mat))
			else:
				cost.text = "本局锁死" if is_locked else "%s %d" % [("TP" if cs == "tech" else "MP"), int(float(n["cost"]))]
			nm.add_theme_color_override("font_color", Color(0.45, 0.47, 0.52) if is_locked else C_TEXT)
			un.add_theme_color_override("font_color", C_DIM)
			cost.add_theme_color_override("font_color", C_DIM if is_locked else Color("#e0555f"))

	for ln in _lines:
		ln.queue_free()
	_lines.clear()
	for layer in range(1, 6):
		var here: Array = TW.picked_in_layer(picked, layer)
		if here.is_empty():
			continue
		var cx: float = X_MID + CARD.x * 0.5
		for c in _cards:
			if String(c["id"]) == String(here[0]):
				cx = float(c["x"]) + CARD.x * 0.5
		var y0: float = Y_TOP + float(layer - 1) * Y_STEP + CARD.y
		var y1: float = Y_TOP + float(layer) * Y_STEP
		var seg := ColorRect.new()
		seg.position = Vector2(cx - 1.0, y0)
		seg.size = Vector2(2.0, maxf(y1 - y0, 2.0))
		seg.color = C_LINE
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(seg)
		_lines.append(seg)

## 元素进化线（v42）：吸收到某种物质后，它那条线才出现在技术页
## 单独一个公开方法，由 game_root 在打开页面时调用（避免动 refresh 的大段逻辑）
var _mat_rows: Array = []
var _mat_head: Label = null

func render_mat_lines() -> void:
	if not _tech_mode() or not _has_human():
		return
	if _mat_head == null:
		_mat_head = Label.new()
		_mat_head.position = Vector2(60.0, 470.0)
		_mat_head.add_theme_font_size_override("font_size", 13)
		_mat_head.add_theme_color_override("font_color", C_DIM)
		add_child(_mat_head)
	var routes: Array = []
	if root_ref != null and root_ref.has_method("material_routes"):
		routes = root_ref.material_routes()
	var picked_mat: Array = []
	if root_ref != null and root_ref.has_method("mat_picked"):
		picked_mat = root_ref.mat_picked()
	var hidden_mats: Array = []
	var col: int = 0
	for mat in P.MAT_LINES.keys():
		var on: bool = routes.has(String(mat))
		if not on:
			hidden_mats.append(String(P.MAT_LINES[mat]["name"]))
			continue
		var nodes: Array = P.MAT_LINES[mat]["nodes"]
		for i in range(nodes.size()):
			var box: ColorRect = null
			if _mat_rows.size() > col * 3 + i:
				box = _mat_rows[col * 3 + i]["box"]
			if box == null:
				box = ColorRect.new()
				box.mouse_filter = Control.MOUSE_FILTER_IGNORE
				box.size = Vector2(96.0, 56.0)
				add_child(box)
				_mat_rows.append({"box": box, "label": null})
			var n: Dictionary = nodes[i]
			box.visible = true
			box.position = Vector2(60.0 + float(col) * 380.0 + float(i) * 104.0, 500.0)
			var done: bool = picked_mat.has(String(n["id"]))
			box.color = C_PICKED if done else C_LOCKED
		col += 1
	if _mat_head != null:
		_mat_head.text = "元素进化线：" + (
			"（全部已解锁）" if hidden_mats.is_empty()
			else "还没解锁 %s（吸收对应星球后出现）" % "、".join(hidden_mats))

## 生命链（v44）：物质页下方一排小格 + 一个「推进生命」按钮
var _life_rows: Array = []
var _cond_rows: Array = []   # v84：五条件逐行清单
var _life_head: Label = null
var _life_btn: Button = null

func render_life() -> void:
	if _tech_mode():
		if _life_head != null:
			_life_head.visible = false
		if _life_btn != null:
			_life_btn.visible = false
		for b in _life_rows:
			(b["box"] as ColorRect).visible = false
			(b["label"] as Label).visible = false
		return
	if _life_head == null:
		_life_head = Label.new()
		_life_head.position = Vector2(60.0, 330.0)
		_life_head.add_theme_font_size_override("font_size", 14)
		_life_head.add_theme_color_override("font_color", C_TEXT)
		add_child(_life_head)
		var x: float = 60.0
		for n in P.LIFE_STEPS:
			var box := ColorRect.new()
			box.position = Vector2(x, 360.0)
			box.size = Vector2(96.0, 46.0)
			box.color = C_LOCKED
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(box)
			var l := Label.new()
			l.text = String(n["name"])
			l.position = Vector2(x + 8.0, 370.0)
			l.add_theme_font_size_override("font_size", 13)
			l.add_theme_color_override("font_color", C_DIM)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(l)
			_life_rows.append({"box": box, "label": l})
			x += 108.0
		_life_btn = Button.new()
		_life_btn.position = Vector2(60.0, 420.0)
		_life_btn.size = Vector2(220.0, 34.0)
		_life_btn.pressed.connect(func():
			if root_ref != null:
				root_ref.advance_life()
			render_life()
		)
		add_child(_life_btn)
	var st: Dictionary = {}
	if root_ref != null and root_ref.has_method("life_state"):
		st = root_ref.life_state()
	var step: int = int(st.get("step", 0))
	for i in range(_life_rows.size()):
		var box2: ColorRect = _life_rows[i]["box"]
		var l2: Label = _life_rows[i]["label"]
		box2.visible = true
		l2.visible = true
		if i < step:
			box2.color = C_PICKED
			l2.add_theme_color_override("font_color", Color(0.05, 0.12, 0.09))
		elif i == step:
			box2.color = C_READY
			l2.add_theme_color_override("font_color", Color(0.10, 0.08, 0.04))
		else:
			box2.color = C_LOCKED
			l2.add_theme_color_override("font_color", C_DIM)
	if _life_head != null:
		_life_head.visible = true
		_life_head.text = "生命链：%s ｜ 地质 %d/%d" % [
			String(st.get("label", "无生命")), int(st.get("geo", 0)), int(st.get("need_geo", 2))]
	if _life_btn != null:
		_life_btn.visible = true
		if String(st.get("next", "")) == "":
			_life_btn.disabled = true
			_life_btn.text = "已经有人了（科技开启）"
		elif not bool(st.get("ready", true)):
			_life_btn.disabled = true
			var miss: Array = st.get("missing", [])
			_life_btn.text = "差 %d 条条件：%s" % [miss.size(), String(miss[0]) if miss.size() > 0 else ""]
		else:
			_life_btn.disabled = false
			_life_btn.text = "推进生命：%s（TP %d）" % [String(st.get("next", "")), int(float(st.get("cost", 0.0)))]
	_render_conditions(st)
	render_gates()
	# 旧的"生命链 2 格 + 推进按钮"已被 12 道门取代：保留代码但不再显示
	if _life_head != null:
		_life_head.visible = false
	if _life_btn != null:
		_life_btn.visible = false
	for b in _life_rows:
		(b["box"] as ColorRect).visible = false
		(b["label"] as Label).visible = false
	for r2 in _cond_rows:
		(r2["label"] as Label).visible = false


## v84：五条件逐行清单（✓/✗ + 当前数值）
func _render_conditions(st: Dictionary) -> void:
	var conds: Array = st.get("conditions", [])
	if conds.is_empty():
		for r in _cond_rows:
			(r["label"] as Label).visible = false
		return
	while _cond_rows.size() < conds.size():
		var l := Label.new()
		l.position = Vector2(60.0, 464.0 + float(_cond_rows.size()) * 20.0)
		l.add_theme_font_size_override("font_size", 12)
		add_child(l)
		_cond_rows.append({"label": l})
	for i in range(_cond_rows.size()):
		var lb: Label = _cond_rows[i]["label"]
		if i >= conds.size():
			lb.visible = false
			continue
		var c: Dictionary = conds[i]
		lb.visible = true
		var mark: String = "✓" if bool(c["met"]) else "✗"
		lb.text = "%s %s · %s" % [mark, String(c["name"]), String(c["detail"])]
		lb.add_theme_color_override("font_color", C_TEXT if bool(c["met"]) else C_DIM)

## 物质之柱（v46）：竖排。左边岩石之柱、右边海洋之柱；
## 选中的那条亮起来，另一条变暗（表示走的是另一条路）
var _geo_cols: Array = []
# 每格一个透明点击区（只有"下一格"显示）
var _geo_head: Label = null

func render_geo_column() -> void:
	if _tech_mode():
		return
	if _geo_head == null:
		_geo_head = Label.new()
		_geo_head.position = Vector2(700.0, 292.0)
		_geo_head.add_theme_font_size_override("font_size", 14)
		_geo_head.add_theme_color_override("font_color", C_TEXT)
		add_child(_geo_head)
		for bi in range(2):
			var key: String = "rock" if bi == 0 else "ocean"
			var x: float = 700.0 + float(bi) * 280.0
			var head := Label.new()
			var pay: String = String(P.GEO_LINES[key]["payoff"])
			if root_ref != null and root_ref.sim != null and root_ref.sim.progress_layer() < 2:
				pay = String(P.GEO_LINES[key].get("payoff_early", pay))
			head.text = String(P.GEO_LINES[key]["name"]) + " ｜ " + pay
			head.position = Vector2(x, 318.0)
			head.add_theme_font_size_override("font_size", 12)
			head.add_theme_color_override("font_color", C_DIM)
			add_child(head)
			var btn := Button.new()
			btn.text = "推进（能量 %d）" % int(P.GEO_STEP_ENERGY)
			btn.position = Vector2(x, 336.0)
			btn.size = Vector2(180.0, 26.0)
			btn.add_theme_font_size_override("font_size", 12)
			var kk: String = key
			btn.pressed.connect(func():
				if root_ref != null and root_ref.has_method("advance_geo_line"):
					root_ref.advance_geo_line(kk)
			)
			add_child(btn)
			var col: Array = []
			for i in range(6):
				var box := ColorRect.new()
				box.position = Vector2(x, 368.0 + float(i) * 56.0)
				box.size = Vector2(180.0, 48.0)
				box.color = C_LOCKED
				box.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(box)
				var l := Label.new()
				l.position = Vector2(x + 10.0, 380.0 + float(i) * 56.0)
				l.add_theme_font_size_override("font_size", 13)
				l.add_theme_color_override("font_color", C_DIM)
				l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(l)
				col.append({"box": box, "label": l})
			_geo_cols.append({"key": key, "head": head, "rows": col, "btn": btn})
	for r in _matter_rows:
		(r["box"] as ColorRect).visible = false
		(r["name"] as Label).visible = false
		(r["state"] as Label).visible = false
	var st: Dictionary = {}
	if root_ref != null and root_ref.has_method("geo_state"):
		st = root_ref.geo_state()
	var steps_map: Dictionary = st.get("steps", {})
	for c in _geo_cols:
		var key2: String = String(c["key"])
		var step: int = int(steps_map.get(key2, 0))
		var steps: Array = P.GEO_LINES[key2]["steps"]
		(c["head"] as Label).modulate = Color(1, 1, 1, 1)
		# v199：分层揭示——前面几格先看得见，后面的先打问号
		var reveal: int = clampi(2 + _layer(), 2, 6)
		for i in range(6):
			var box2: ColorRect = c["rows"][i]["box"]
			var l2: Label = c["rows"][i]["label"]
			var nid2: String = String(steps[i])
			if i >= reveal:
				l2.text = "？？？"
				continue
			if P.GEO_STEP_NAMES.has(nid2):
				l2.text = String(P.GEO_STEP_NAMES[nid2])
			else:
				var e2: Dictionary = P.element_node(nid2)
				l2.text = String(e2.get("name", nid2)) if not e2.is_empty() else nid2
			var hit: Button = c["rows"][i].get("hit", null)
			if hit == null:
				hit = Button.new()
				hit.position = box2.position
				hit.size = box2.size
				hit.flat = true
				hit.text = ""
				var kk2: String = key2
				hit.pressed.connect(func():
					if root_ref != null and root_ref.has_method("advance_geo_line"):
						root_ref.advance_geo_line(kk2)
				)
				add_child(hit)
				c["rows"][i]["hit"] = hit
			hit.visible = (i == step)
			if i < step:
				box2.color = C_PICKED
				l2.add_theme_color_override("font_color", Color(0.05, 0.12, 0.09))
			elif i == step:
				box2.color = C_READY
				l2.add_theme_color_override("font_color", Color(0.10, 0.08, 0.04))
			else:
				box2.color = C_LOCKED
				l2.add_theme_color_override("font_color", C_DIM)
	if _geo_head != null:
		_geo_head.text = "两根柱各自推进，互不影响"

func _geo_name(nid: String) -> String:
	if P.GEO_STEP_NAMES.has(nid):
		return String(P.GEO_STEP_NAMES[nid])
	var e: Dictionary = P.element_node(nid)
	return String(e.get("name", nid)) if not e.is_empty() else nid

## 星球构造（v51）：外壳是谁、占比多少、给了什么加成；两个按钮换壳
var _struct_head: Label = null
var _struct_btns: Array = []

func render_structure() -> void:
	if _tech_mode():
		if _struct_head != null:
			_struct_head.visible = false
		for b in _struct_btns:
			(b as Button).visible = false
		return
	if _struct_head == null:
		_struct_head = Label.new()
		_struct_head.position = Vector2(60.0, 566.0)
		_struct_head.add_theme_font_size_override("font_size", 13)
		_struct_head.add_theme_color_override("font_color", C_TEXT)
		add_child(_struct_head)
		var x: float = 60.0
		for i in range(5):
			var b := Button.new()
			b.position = Vector2(x, 590.0)
			b.size = Vector2(104.0, 26.0)
			b.add_theme_font_size_override("font_size", 11)
			var idx: int = i
			b.pressed.connect(func():
				if root_ref != null and root_ref.has_method("set_shell"):
					root_ref.set_shell(String(["rock", "water", "metal", "core", "ice"][idx]))
				render_structure()
			)
			add_child(b)
			_struct_btns.append(b)
			x += 112.0
	var st: Dictionary = {}
	if root_ref != null and root_ref.has_method("structure_state"):
		st = root_ref.structure_state()
	var shell: String = String(st.get("shell", ""))
	var share: float = float(st.get("share", 0.0))
	var bonus: Dictionary = st.get("bonus", {})
	if _struct_head != null:
		_struct_head.visible = true
		if shell == "":
			_struct_head.text = "构造：外壳未定（选一种物质包在外面）"
		else:
			var nm: String = String(P.MAT_NAMES.get(shell, shell))
			var parts: Array = []
			if float(bonus.get("collide", 0.0)) > 0.0:
				parts.append("碰撞 +%d%%" % int(float(bonus["collide"]) * 100.0))
			if float(bonus.get("throw_power", 0.0)) > 0.0:
				parts.append("投掷 +%d%%" % int(float(bonus["throw_power"]) * 100.0))
			if float(bonus.get("defense", 0.0)) > 0.0:
				parts.append("防御 +%d%%" % int(float(bonus["defense"]) * 100.0))
			_struct_head.text = "构造：外壳 = %s（占 %d%%）%s" % [nm, int(share * 100.0),
				(" ｜ " + "、".join(parts)) if parts.size() > 0 else ""]
	if root_ref != null and root_ref.has_method("structure_state"):
		var st2: Dictionary = root_ref.structure_state()
		var mm: String = String(st2.get("mantle", ""))
		if _struct_head != null and mm != "":
			_struct_head.text += "　中层 = %s" % String(P.MAT_NAMES.get(mm, mm))
		var cc: String = String(st2.get("core", ""))
		if _struct_head != null and cc != "":
			_struct_head.text += "　内核 = %s" % String(P.MAT_NAMES.get(cc, cc))
	if root_ref != null and root_ref.has_method("content_state"):
		var cs: Dictionary = root_ref.content_state()
		var extra: String = ""
		if root_ref != null and root_ref.has_method("fleet_state"):
			var fs2: Dictionary = root_ref.fleet_state()
			if root_ref != null and root_ref.sim != null and not bool(fs2.get("joined", false)) \
					and not bool(fs2.get("betrayed", false)) and root_ref.sim.battles_fought > 0:
				extra += "　战疤 %d 场（武器 +%d%%）" % [
					root_ref.sim.battles_fought, int(minf(float(root_ref.sim.battles_fought), 4.0) * P.WAR_SCAR_DAMAGE * 100.0)]
			if root_ref != null and root_ref.sim != null:
				extra += "　本局遭遇：%s" % String(root_ref.sim.route_label())
			if bool(fs2.get("betrayed", false)):
				extra += "　吞噬者（说客永久失效）"
			elif bool(fs2.get("joined", false)):
				extra += "　已入盟（吞噬=背叛）· 舰队 %d/%d" % [int(fs2.get("fleet", 0)), int(fs2.get("max", 2))]
		if bool(cs.get("four_d", false)):
			extra += "　四维视角"
		if bool(cs.get("primal", false)):
			extra += "　原始召唤（已发动）"
		elif bool(cs.get("primal_ok", false)):
			extra += "　原始召唤（按 P 可发动）"
		var etext: String = String(cs.get("ending_text", ""))
		if etext != "":
			extra += "　结局：%s" % etext
		if extra != "" and _struct_head != null:
			_struct_head.text += extra
	if root_ref != null and root_ref.has_method("alliance_state"):
		var al: Dictionary = root_ref.alliance_state()
		var na: int = int(al.get("alliances", 0))
		if na > 0 and _struct_head != null:
			_struct_head.text += "　盟约 %d（建造 +%d%%，能量 +%d%%）" % [
				na, int(float(na) * P.ALLIANCE_BUILD_SPEED * 100.0),
				int(float(na) * P.ALLIANCE_ENERGY_RATE * 100.0)]
	if root_ref != null and root_ref.has_method("violence_state"):
		var vs: Dictionary = root_ref.violence_state()
		var vtxt: String = "　暴力 %.1f" % float(vs.get("violence", 0.0))
		if bool(vs.get("blocked", false)):
			var eta: float = float(vs.get("eta_years", -1.0))
			if eta > 0.0:
				vtxt += "（太高，说客失效；约 %.1f 年后可再谈）" % eta
			else:
				vtxt += "（太高，说客已失效）"
		if _struct_head != null:
			_struct_head.text += vtxt
	var mats: Array = ["rock", "water", "metal", "core", "ice"]
	for i in range(_struct_btns.size()):
		var b2: Button = _struct_btns[i]
		b2.visible = true
		b2.text = "外壳：" + String(P.MAT_NAMES.get(String(mats[i]), String(mats[i])))
		b2.disabled = (String(mats[i]) == shell)

# ============================================================================
# v158：12 道因果门面板（两列六行；锁死/可过/已过一眼分清）
# ============================================================================
var _gate_rows: Array = []
var _gate_head: Label = null
var _gate_btn: Button = null

func _layer() -> int:
	if root_ref != null and root_ref.sim != null and root_ref.sim.has_method("progress_layer"):
		return int(root_ref.sim.progress_layer())
	return 0


func render_gates() -> void:
	if _tech_mode():
		return
	# v303：只展开一小段（已过回看 3 步、未来看 2 步），不要一上来摊 12 行
	var gs: Array = []
	if root_ref != null and root_ref.sim != null and root_ref.sim.has_method("gate_window_lines"):
		gs = root_ref.sim.gate_window_lines()
	elif root_ref != null and root_ref.has_method("gate_lines_visible"):
		gs = root_ref.gate_lines_visible()
	elif root_ref != null and root_ref.has_method("gate_lines"):
		gs = root_ref.gate_lines()
	if gs.is_empty():
		return
	if _gate_head == null:
		_gate_head = Label.new()
		_gate_head.position = Vector2(60.0, 330.0)
		_gate_head.add_theme_font_size_override("font_size", 14)
		_gate_head.add_theme_color_override("font_color", C_TEXT)
		add_child(_gate_head)
		if root_ref != null and root_ref.sim != null and root_ref.sim.has_method("gate_head_text"):
			_gate_head.text = root_ref.sim.gate_head_text()
		else:
			_gate_head.text = "星球改造 ｜ ✓ 已过 ｜ ▶ 现在能过 ｜ · 还没到"
	_gate_head.visible = true
	while _gate_rows.size() < gs.size():
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 12)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		_gate_rows.append(l)
	for i in range(_gate_rows.size()):
		var l2: Label = _gate_rows[i]
		if i >= gs.size():
			l2.visible = false
			continue
		l2.visible = true
		var col: int = 0 if i < 6 else 1
		var row: int = i % 6
		l2.position = Vector2(60.0 + float(col) * 340.0, 356.0 + float(row) * 22.0)
		l2.text = String(gs[i])
		var st: Dictionary = root_ref.gate_state(i) if root_ref.has_method("gate_state") else {}
		match String(st.get("state", "")):
			"passed":
				l2.add_theme_color_override("font_color", C_PICKED)
			"ready":
				l2.add_theme_color_override("font_color", C_READY)
			"unmet":
				l2.add_theme_color_override("font_color", C_TEXT)
			_:
				l2.add_theme_color_override("font_color", C_DIM)
	if _gate_btn == null:
		_gate_btn = Button.new()
		_gate_btn.position = Vector2(60.0, 196.0)
		_gate_btn.size = Vector2(240.0, 32.0)
		_gate_btn.pressed.connect(func():
			if root_ref != null:
				root_ref.advance_gate()
			render_gates()
		)
		add_child(_gate_btn)
	var st2: Dictionary = root_ref.gate_state(root_ref.current_gate()) if root_ref.has_method("gate_state") else {}
	_gate_btn.visible = true
	var stt: String = String(st2.get("state", ""))
	_gate_btn.disabled = stt != "ready"
	if stt == "broken":
		_gate_btn.text = "✕ 此路不通：%s" % String(st2.get("detail", ""))
	elif stt == "ready":
		_gate_btn.text = "过门：%s" % String(st2.get("name", ""))
	else:
		_gate_btn.text = "未达：%s" % String(st2.get("detail", ""))
