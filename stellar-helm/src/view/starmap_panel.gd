## 星图页（v49 白模）：航行往哪边，先看那边有什么。
##
## 白模只做三件事：
##   1) 四个方向各一张卡，卡上写「有什么 / 危险 / 资源」
##   2) 点一次 = 选中，再点同一个 = 定向（**沿用全项目的二次确认纪律**）
##   3) 定完就锁：本局不可改，文字改成「已定向」
## 数值一个都不改；方向将来怎么影响遭遇，等这一版看过手感再说。
extends Control

const P = preload("res://config/params.gd")

const C_BG := Color(0.02, 0.03, 0.05, 1.0)
const C_CARD := Color("#0e1420")
const C_BORDER := Color("#2a3448")
const C_PICK_BORDER := Color("#e0a83c")
const C_TEXT := Color("#dfe6f0")
const C_DIM := Color("#8b93a3")
const C_OK := Color("#3fb27f")

const CARD := Vector2(560.0, 186.0)
const CARD_POS: Array = [Vector2(60.0, 128.0), Vector2(660.0, 128.0),
	Vector2(60.0, 340.0), Vector2(660.0, 340.0)]

## v81 底部航线示意：4 站 = 4 场遭遇，已结算的站按胜负上色，刻度线 = 当前走到哪
const ROUTE_POS := Vector2(60.0, 590.0)
const ROUTE_SIZE := Vector2(1160.0, 104.0)
const ROUTE_X0 := 90.0
const ROUTE_X1 := 1110.0
const ROUTE_Y := 62.0

var root_ref = null
var pending_dir: String = ""      # 点一次选中、再点一次才定向
var _cards: Array = []            # {dir, panel, style, title, there, risk, gain, status}
var _hint: Label = null
var _route_title: Label = null
var _route_sub: Label = null
var _route_done: ColorRect = null
var _route_head: ColorRect = null
var _route_stops: Array = []      # {panel, style, label}


func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(1280.0, 720.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	refresh()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = C_BG
	dim.size = size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_add_label("星图 · STAR CHART", Vector2(60.0, 34.0), 26, C_TEXT)
	_add_label("往哪边开，那边就是什么样。定下来之后本局不改。",
		Vector2(60.0, 76.0), 14, C_DIM)

	for i in range(P.STAR_DIRECTIONS.size()):
		var dir: String = String(P.STAR_DIRECTIONS[i])
		_cards.append(_build_card(dir, CARD_POS[i]))

	_hint = _add_label("", Vector2(60.0, 560.0), 15, C_DIM)
	_build_route()


## v81：底部航线。只画「走过哪、现在朝哪」，不出现下一场敌星名（不剧透）。
func _build_route() -> void:
	var box := Panel.new()
	box.position = ROUTE_POS
	box.size = ROUTE_SIZE
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0a1018")
	sb.border_color = C_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	box.add_theme_stylebox_override("panel", sb)
	add_child(box)

	_route_title = _route_label(box, Vector2(14.0, 8.0), 15, C_TEXT)
	_route_sub = _route_label(box, Vector2(14.0, 30.0), 12, C_DIM)

	var base := ColorRect.new()
	base.color = C_BORDER
	base.position = Vector2(ROUTE_X0, ROUTE_Y)
	base.size = Vector2(ROUTE_X1 - ROUTE_X0, 2.0)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(base)

	# 已走过的一段（从起点到当前刻度），颜色跟「本局航向」一致
	_route_done = ColorRect.new()
	_route_done.color = C_OK
	_route_done.position = Vector2(ROUTE_X0, ROUTE_Y)
	_route_done.size = Vector2(0.0, 2.0)
	_route_done.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_route_done)

	# 当前航向刻度线（竖线压在航线上，走过多少就移到哪）
	_route_head = ColorRect.new()
	_route_head.color = C_OK
	_route_head.position = Vector2(ROUTE_X0 - 1.5, ROUTE_Y - 16.0)
	_route_head.size = Vector2(3.0, 34.0)
	_route_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_route_head)

	var n: int = P.ENCOUNTER_COUNT
	for i in range(n):
		var x: float = _route_x(i)
		var stop := Panel.new()
		stop.position = Vector2(x - 9.0, ROUTE_Y - 9.0)
		stop.size = Vector2(18.0, 18.0)
		stop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := StyleBoxFlat.new()
		st.bg_color = C_CARD
		st.border_color = C_BORDER
		st.set_border_width_all(2)
		st.set_corner_radius_all(9)
		stop.add_theme_stylebox_override("panel", st)
		box.add_child(stop)
		var lbl := _route_label(box, Vector2(x - 85.0, ROUTE_Y + 16.0), 11, C_DIM)
		lbl.size = Vector2(170.0, 20.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_route_stops.append({"panel": stop, "style": st, "label": lbl})


func _route_label(parent: Control, pos: Vector2, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = ""
	l.position = pos
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 第 i 站在航线上的 x（四站等距；这里画的是「第几段路」，不是年份刻度）
func _route_x(i: int) -> float:
	var n: int = maxi(P.ENCOUNTER_COUNT, 1)
	if n <= 1:
		return ROUTE_X0
	return ROUTE_X0 + (ROUTE_X1 - ROUTE_X0) * (float(i) / float(n - 1))


## 航迹数据：只从 sim 的时间线读（fired/result/rp），面板不自己算战绩。
## 测试里的假 root 没有 sim 时退化成「四站全未到」，不报错。
func route_model() -> Dictionary:
	var total: int = P.ENCOUNTER_COUNT
	var tl: Dictionary = _timeline_model()
	var marks: Array = tl.get("marks", [])
	var next_i: int = int(tl.get("next_index", -1))
	var fired: int = 0
	var stops: Array = []
	for i in range(total):
		var mk: Dictionary = {}
		for m in marks:
			if int(m.get("index", -1)) == i:
				mk = m
				break
		var done: bool = bool(mk.get("fired", false))
		var res: int = int(mk.get("result", P.BATTLE_NONE))
		var rp: float = float(mk.get("rp", 0.0))
		var state: String = "future"
		if done:
			state = "done"
			fired += 1
		elif i == next_i:
			state = "next"
		var label: String = "第%d站" % (i + 1)
		var col: String = ""
		if done:
			col = P.timeline_mark_color(P.battle_scar_state(res))
			var txt: String = P.battle_scar_text(res, rp)
			label += " · " + (txt if txt != "" else "已过")
		elif state == "next":
			col = P.timeline_mark_color("next")
			label += " · 下一站"
		else:
			col = P.timeline_mark_color("future")
			label += " · 未到"
		stops.append({"index": i, "done": done, "state": state,
			"result": res, "label": label, "color": col})
	return {"total": total, "fired": fired, "dir": _chosen(),
		"pending": pending_dir, "stops": stops}


func _timeline_model() -> Dictionary:
	if root_ref == null:
		return {}
	var sim = root_ref.get("sim")
	if sim == null or not sim.has_method("timeline_model"):
		return {}
	return sim.timeline_model()


func _update_route(rm: Dictionary) -> void:
	if _route_title == null:
		return
	var total: int = int(rm.get("total", P.ENCOUNTER_COUNT))
	var fired: int = int(rm.get("fired", 0))
	var dir: String = String(rm.get("dir", ""))
	var pend: String = String(rm.get("pending", ""))
	_route_title.text = "航线 · 已走 %d / %d 站" % [fired, total]
	if dir != "":
		var sm = _starmap()
		var cur: Dictionary = {} if sm == null else sm.current()
		_route_sub.text = "当前航向：%s · %s" % [
			String(cur.get("label", P.star_dir_name(dir))),
			String(cur.get("name", ""))]
	elif pend != "":
		_route_sub.text = "预备航向：%s（还没确认）" % P.star_dir_name(pend)
	else:
		_route_sub.text = "当前航向：未定向"
	_route_sub.add_theme_color_override("font_color",
		C_OK if dir != "" else (C_PICK_BORDER if pend != "" else C_DIM))
	var t: float = float(fired) / float(maxi(total, 1))
	var head_x: float = ROUTE_X0 + (ROUTE_X1 - ROUTE_X0) * t
	_route_done.size.x = maxf(head_x - ROUTE_X0, 0.0)
	_route_head.position.x = clampf(head_x - 1.5, ROUTE_X0, ROUTE_X1 - 3.0)
	_route_head.color = C_OK if dir != "" else C_DIM
	var stops: Array = rm.get("stops", [])
	for i in range(_route_stops.size()):
		var s: Dictionary = _route_stops[i]
		if i >= stops.size():
			(s["panel"] as Panel).visible = false
			continue
		var info: Dictionary = stops[i]
		var st: StyleBoxFlat = s["style"]
		var c: Color = Color("#" + String(info["color"]))
		var done: bool = bool(info["done"])
		if done:
			st.bg_color = c
			st.border_color = c
		else:
			st.bg_color = C_CARD
			st.border_color = c if String(info["state"]) == "next" else C_BORDER
		var lbl: Label = s["label"]
		lbl.text = String(info["label"])
		lbl.add_theme_color_override("font_color", c if (done or String(info["state"]) == "next") else C_DIM)


func _build_card(dir: String, pos: Vector2) -> Dictionary:
	var panel := Panel.new()
	panel.position = pos
	panel.size = CARD
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_CARD
	sb.border_color = C_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", sb)
	panel.gui_input.connect(func(ev: InputEvent): _on_card_input(dir, ev))
	add_child(panel)

	var title := _card_label(panel, Vector2(18.0, 12.0), 20, C_TEXT)
	var there := _card_label(panel, Vector2(18.0, 46.0), 13, C_TEXT)
	var risk := _card_label(panel, Vector2(18.0, 74.0), 13, C_DIM)
	var gain := _card_label(panel, Vector2(18.0, 102.0), 13, C_DIM)
	var mods := _card_label(panel, Vector2(18.0, 128.0), 12, C_OK)
	var status := _card_label(panel, Vector2(18.0, 156.0), 13, C_DIM)
	return {"dir": dir, "panel": panel, "style": sb, "title": title,
		"there": there, "risk": risk, "gain": gain, "mods": mods, "status": status}


func _card_label(parent: Control, pos: Vector2, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = ""
	l.position = pos
	l.size = Vector2(CARD.x - 36.0, 26.0)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _add_label(text: String, pos: Vector2, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


## 点一张卡：第一次 = 选中；同一个再点 = 定向（第二次确认）
func _on_card_input(dir: String, ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton):
		return
	var mb := ev as InputEventMouseButton
	if not (mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT):
		return
	choose(dir)
	accept_event()


## 抽成方法：鼠标点它，断言也能直接调
func choose(dir: String) -> Dictionary:
	if _starmap() == null:
		return {"ok": false, "reason": "没有星图"}
	if _chosen() != "":
		refresh()
		return {"ok": false, "reason": "本局航向已定"}
	if pending_dir == dir:
		var r: Dictionary = root_ref.pick_starmap(dir)
		pending_dir = ""
		refresh()
		return r
	pending_dir = dir
	refresh()
	return {"ok": false, "reason": "再点一次确认"}


func _starmap():
	if root_ref == null and get_parent() != null:
		root_ref = get_parent().get("root_ref")
	if root_ref == null or not root_ref.has_method("starmap"):
		return null
	return root_ref.starmap()


func _chosen() -> String:
	var sm = _starmap()
	return "" if sm == null else String(sm.chosen)


func refresh() -> void:
	var sm = _starmap()
	if sm == null:
		return
	var rm: Dictionary = route_model()
	var opts: Array = sm.options()
	for i in range(_cards.size()):
		var c: Dictionary = _cards[i]
		if i >= opts.size():
			(c["panel"] as Panel).visible = false
			continue
		var o: Dictionary = opts[i]
		var dir: String = String(o["dir"])
		(c["panel"] as Panel).visible = true
		(c["title"] as Label).text = "%s · %s" % [String(o["label"]), String(o["name"])]
		(c["there"] as Label).text = "有什么：" + String(o["there"])
		(c["risk"] as Label).text = "危险：" + String(o["risk"])
		(c["gain"] as Label).text = "资源：" + String(o["gain"])
		# 数值（v50）：把代价与收益写明，别只写散文
		var parts: Array = []
		var nm_int: float = P.star_mod(dir, "enemy_int")
		var nm_dps: float = P.star_mod(dir, "enemy_dps")
		var nm_rp: float = P.star_mod(dir, "loot_rp")
		var nm_m: float = P.star_mod(dir, "loot_m")
		if abs(nm_int - 1.0) > 1e-9:
			parts.append("敌 INT ×%.2f" % nm_int)
		if abs(nm_dps - 1.0) > 1e-9:
			parts.append("敌火力 ×%.2f" % nm_dps)
		if abs(nm_rp - 1.0) > 1e-9:
			parts.append("RP ×%.2f" % nm_rp)
		if abs(nm_m - 1.0) > 1e-9:
			parts.append("金属 ×%.2f" % nm_m)
		var joined: String = ""
		for t in parts:
			joined += ("" if joined == "" else " ｜ ") + String(t)
		(c["mods"] as Label).text = ("数值：" + joined) if joined != "" else "数值：没有加减"
		var st: Label = c["status"]
		var sb: StyleBoxFlat = c["style"]
		sb.border_color = C_BORDER
		if bool(o["picked"]):
			sb.border_color = C_OK
			st.text = "✓ 本局航向 · 已走 %d 站" % int(rm.get("fired", 0))
			st.add_theme_color_override("font_color", C_OK)
		elif _chosen() != "":
			st.text = "本局已定别的方向"
			st.add_theme_color_override("font_color", C_DIM)
		elif pending_dir == dir:
			sb.border_color = C_PICK_BORDER
			st.text = "再点一次定向"
			st.add_theme_color_override("font_color", C_PICK_BORDER)
		else:
			st.text = "点一下看这格"
			st.add_theme_color_override("font_color", C_DIM)
	if _hint != null:
		var cur: Dictionary = sm.current()
		if cur.is_empty():
			_hint.text = "四个方向只能定一个 · 点一次选中，再点一次确认 · M 关闭"
		else:
			_hint.text = "已定向：%s · %s（本局不可改） · M 关闭" % [
				String(cur["label"]), String(cur["name"])]
	_update_route(rm)
