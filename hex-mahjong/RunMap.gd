extends Node2D
## ══════════════════════════════════════════════════════════════════
## 杀戮尖塔式节点地图（Slay-the-Spire style run map）—— 2026-10-25
##
## ⚠️ 主创铁律：本图必须画在**羊皮纸上**（parchmentAncient，与 Map.tscn
##    同一张纸、同一构图），不是另起深色底。纸 1024×1024 居中于 1280×720
##    （x=128, y=−152，上下超出视口），节点图全部收在纸面内。
##
## 结构：6 横槽 × 15 层 + 顶部 Boss。起点在底，沿路径向上爬塔，
##       分叉汇合全由图数据决定；点可达节点 → 标记滑过去 → 上一层揭雾。
##   · 节点 = 深色徽章（fill + 中央纸色盘 + keey 图标）：
##       START=flag  COMBAT=纯圆点(无图标)  ELITE=banner  EVENT=runis
##       SHOP=house  REST=campfire  TREASURE=chest  BOSS=castleTall(放大)
##     图标垫纸色盘是因为素材是深色线条，直接放深色徽章上会看不见
##   · 连线三态：已走=深褐墨 / 可达=赭金脉动 / 未解锁=浅褐灰（雾中）
##   · 迷雾：未揭晓节点与连线 modulate 轻度压暗——杀戮尖塔本身全图可见，
##     这里只做"已走过/下一层"与"远处"的轻区分，不是遮住看不见
##   · 只走上层边，不走回头路（与杀戮尖塔一致）
##
## 图数据唯一真源 = 下面 GRAPH 常量（tools/build_runmap.py 生成，勿手改；
##   手改了 preview_runmap.png 就对不上 ⇒ 要改结构请改脚本重生成）。
##
## 像素安全：节点 = 16 边硬边形（禁抗锯齿）；图标走 ART_SCALE(0.5) 整数缩放
## 尺寸真源：art/art_size.gd ⑦（RUNMAP_*）
## ══════════════════════════════════════════════════════════════════

const NODE_R := ArtSize.RUNMAP_NODE_R
const SLOT_W := ArtSize.RUNMAP_SLOT_W
const FLOOR_H := ArtSize.RUNMAP_FLOOR_H
const ORIGIN := ArtSize.RUNMAP_ORIGIN
const FLOORS := 15

enum Type { START, COMBAT, ELITE, EVENT, SHOP, REST, TREASURE, BOSS }

## 类型 → 图标文件名（缺省 = 无图标，COMBAT 纯圆点）
const TYPE_ICON := {
	Type.START: "flag",
	Type.ELITE: "banner",
	Type.EVENT: "runis",
	Type.SHOP: "house",
	Type.REST: "campfire",
	Type.TREASURE: "chest",
	Type.BOSS: "castleTall",
}

## 类型徽章色（羊皮纸亮底 ⇒ 深饱和，与纸拉开）
const TYPE_TINT := {
	Type.START: Color("3f5d78"),
	Type.COMBAT: Color("7c8894"),
	Type.ELITE: Color("a23a2e"),
	Type.EVENT: Color("5f4f7d"),
	Type.SHOP: Color("3e6b42"),
	Type.REST: Color("b06f24"),
	Type.TREASURE: Color("9c7d1e"),
	Type.BOSS: Color("7c3f1d"),
}

const ELEMENTS_DIR := "res://art/map/elements/"

## 连线三态（core=亮芯，glow=同色柔光底）
const C_TRAVELED := Color("4a3a26")
const C_REACHABLE := Color("a67c1a")
const C_LOCKED := Color("9a8b6f")
const C_TRAVELED_GLOW := Color(0.29, 0.23, 0.15, 0.30)
const C_REACHABLE_GLOW := Color(0.65, 0.49, 0.10, 0.38)
const C_LOCKED_GLOW := Color(0.70, 0.63, 0.53, 0.55)
## 徽章中央纸盘色（图标是深色线条，垫纸色才可读）
const PAPER := Color("e8dcc0")
## 远处节点/连线轻度压暗（尖塔全图可见，这里只做轻区分，不是遮死的雾）
const FOG := Color(0.72, 0.66, 0.54)
## Boss 节点放大半径 / 图标放大倍数
const BOSS_R := NODE_R + 6.0
const BOSS_ICON_SCALE := 0.75
## 普通战斗节点更小更素（尖塔里普通房就是小圆点；特殊房才是大徽章）
const COMBAT_R := ArtSize.RUNMAP_COMBAT_R
## 图标统一缩放 = ART_SCALE（与麻将牌同一像素密度）
const ICON_SCALE := 0.5

## 布局表 = 本场景唯一真源（build_runmap.py 生成，勿手改）
## [层] -> [节点...]；节点 = [槽位, 类型, 上层连接下标...]
## 类型编号: 0=START 1=COMBAT 2=ELITE 3=EVENT 4=SHOP 5=REST 6=TREASURE 7=BOSS
const GRAPH := [
	[[2, 0, [0, 1, 2]]],
	[[1, 1, [0, 1]], [2, 1, [1]], [3, 1, [2]]],
	[[0, 6, [0]], [1, 1, [0]], [4, 1, [1, 2]]],
	[[2, 1, [0, 1]], [3, 3, [1]], [4, 1, [2]]],
	[[0, 1, [0, 1]], [3, 4, [2]], [5, 1, [2]]],
	[[0, 4, [0]], [1, 1, [0, 1]], [4, 1, [2]]],
	[[1, 4, [0, 0]], [2, 5, [1]], [5, 1, [2]]],
	[[0, 2, [0]], [3, 1, [1, 1]], [4, 1, [2]]],
	[[2, 1, [0, 1, 2]], [3, 2, [2]], [4, 1, [3]]],
	[[0, 1, [0]], [1, 1, [0, 0]], [2, 4, [1]], [5, 1, [2]]],
	[[1, 1, [0, 1]], [3, 1, [2]], [5, 3, [3]]],
	[[0, 3, [0, 1]], [2, 1, [2]], [3, 1, [2]], [4, 1, [3]]],
	[[0, 1, [0]], [1, 1, [0, 0]], [2, 6, [1]], [4, 1, [1]]],
	[[1, 5, [0]], [3, 5, [0, 0]]],
	[[3, 7, []]],
]

# ---- 运行时状态 ----
var _pos: Array = []        # _pos[f][i] = Vector2 节点坐标
var _nodes: Array = []      # _nodes[f][i] = Node2D 容器（outline+fill+icon）
var _edges: Array = []      # {a: Vector2i, b: Vector2i, glow: Line2D, core: Line2D}
var _visited: Array = []    # _visited[f][i] = bool
var _reachable: Array = []  # Array[Vector2i] 当前可点击的节点
var _cur := Vector2i(0, 0)
var _marker: Sprite2D
var _ring: Polygon2D
var _hint: Label
var _t := 0.0
var _done := false

func _ready() -> void:
	_build_backdrop()
	_compute_positions()
	_build_edges()
	_build_nodes()
	_init_state()
	_spawn_marker()
	_refresh()
	var n_nodes := 0
	for row in _nodes:
		n_nodes += row.size()
	print("RunMap: %d 层 / %d 节点 / %d 边" % [FLOORS, n_nodes, _edges.size()])

func _build_backdrop() -> void:
	## 画框底色 = STYLE.md 描边色（纸外露这一圈，与 Map.tscn 一致）
	var bg := ColorRect.new()
	bg.color = Color("0a141b")
	bg.position = Vector2.ZERO
	bg.size = Vector2(1280.0, 720.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	## 羊皮纸 1024×1024 居中 ⇒ x=(1280−1024)/2=128，y=(720−1024)/2=−152
	## （上下超出视口，构图与 Map.tscn 完全相同）
	var parch := Sprite2D.new()
	parch.texture = load("res://art/map/bg/parchmentAncient.png")
	parch.centered = false
	parch.position = Vector2((1280.0 - 1024.0) * 0.5, (720.0 - 1024.0) * 0.5)
	add_child(parch)
	var hint := Label.new()
	hint.text = "点击金色节点，沿路径前进"
	hint.position = Vector2(0.0, 692.0)
	hint.size = Vector2(1280.0, 22.0)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color("4a3a26"))
	add_child(hint)
	_hint = hint

func _compute_positions() -> void:
	_pos = []
	for f in FLOORS:
		var row: Array = GRAPH[f]
		var prow := []
		for i in row.size():
			var slot: int = row[i][0]
			prow.append(Vector2(ORIGIN.x + slot * SLOT_W, ORIGIN.y - f * FLOOR_H))
		_pos.append(prow)

func _build_edges() -> void:
	for f in FLOORS - 1:
		var row: Array = GRAPH[f]
		for i in row.size():
			var ups: Array = row[i][2]
			for u in ups:
				var j: int = u
				var a: Vector2 = _pos[f][i]
				var b: Vector2 = _pos[f + 1][j]
				var glow := Line2D.new()
				glow.points = PackedVector2Array([a, b])
				glow.width = 5.0
				glow.default_color = C_LOCKED_GLOW
				add_child(glow)
				var core := Line2D.new()
				core.points = PackedVector2Array([a, b])
				core.width = 2.0
				core.default_color = C_LOCKED
				add_child(core)
				_edges.append({a = Vector2i(f, i), b = Vector2i(f + 1, j), glow = glow, core = core})

func _build_nodes() -> void:
	_nodes = []
	for f in FLOORS:
		var row: Array = GRAPH[f]
		var nrow := []
		for i in row.size():
			var t: int = row[i][1]
			var tint: Color = TYPE_TINT[t]
			var r := BOSS_R if t == Type.BOSS else (COMBAT_R if t == Type.COMBAT else NODE_R)
			var c := Node2D.new()
			c.position = _pos[f][i]
			var outline := Polygon2D.new()
			outline.polygon = _circle(r + 2.5, 16)
			outline.color = tint.darkened(0.55)
			c.add_child(outline)
			var fill := Polygon2D.new()
			fill.polygon = _circle(r, 16)
			fill.color = tint
			c.add_child(fill)
			var icon_name: String = TYPE_ICON.get(t, "")
			if icon_name != "":
				## 中央纸色盘：keey 图标是深色线条，垫纸色才可读（徽章感）
				var paper := Polygon2D.new()
				paper.polygon = _circle(r - 3.0, 16)
				paper.color = PAPER
				c.add_child(paper)
				var tex: Texture2D = load(ELEMENTS_DIR + icon_name + ".png")
				if tex != null:
					var sp := Sprite2D.new()
					sp.texture = tex
					sp.centered = true
					sp.scale = Vector2(BOSS_ICON_SCALE, BOSS_ICON_SCALE) if t == Type.BOSS else Vector2(ICON_SCALE, ICON_SCALE)
					c.add_child(sp)
				else:
					push_warning("RunMap 图标缺失: %s" % icon_name)
			add_child(c)
			nrow.append(c)
		_nodes.append(nrow)

func _circle(r: float, n := 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n:
		var a := TAU * float(k) / float(n)
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts

func _init_state() -> void:
	_visited = []
	for f in FLOORS:
		var row: Array = GRAPH[f]
		var vrow := []
		for i in row.size():
			vrow.append(false)
		_visited.append(vrow)
	_visited[0][0] = true
	_cur = Vector2i(0, 0)

func _spawn_marker() -> void:
	_marker = Sprite2D.new()
	_marker.texture = load(ELEMENTS_DIR + "compass.png")
	_marker.centered = true
	_marker.scale = Vector2(ICON_SCALE, ICON_SCALE)
	_marker.position = _pos[0][0]
	add_child(_marker)
	_ring = Polygon2D.new()
	_ring.polygon = _circle(11.0, 16)
	_ring.color = C_REACHABLE
	_ring.position = _pos[0][0]
	add_child(_ring)

func _refresh() -> void:
	# 可达 = 当前节点的上层邻居（未访问）
	_reachable = []
	var cur_row: Array = GRAPH[_cur.x]
	var cur_node: Array = cur_row[_cur.y]
	for u in cur_node[2]:
		var j: int = u
		if not _visited[_cur.x + 1][j]:
			_reachable.append(Vector2i(_cur.x + 1, j))
	# 节点明暗
	for f in FLOORS:
		var nrow: Array = _nodes[f]
		var vrow: Array = _visited[f]
		for i in nrow.size():
			var v: Node2D = nrow[i]
			if vrow[i] or _reachable.has(Vector2i(f, i)):
				v.modulate = Color.WHITE
			else:
				v.modulate = FOG
	# 连线三态
	for e in _edges:
		var a: Vector2i = e.a
		var b: Vector2i = e.b
		var glow: Line2D = e.glow
		var core: Line2D = e.core
		var vrow_a: Array = _visited[a.x]
		var vrow_b: Array = _visited[b.x]
		if vrow_a[a.y] and vrow_b[b.y]:
			glow.default_color = C_TRAVELED_GLOW
			core.default_color = C_TRAVELED
			core.modulate.a = 1.0
		elif a == _cur and not vrow_b[b.y]:
			glow.default_color = C_REACHABLE_GLOW
			core.default_color = C_REACHABLE
		else:
			glow.default_color = C_LOCKED_GLOW
			core.default_color = C_LOCKED
			core.modulate.a = 1.0

func _process(delta: float) -> void:
	_t += delta
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	_ring.modulate.a = 0.35 + 0.35 * pulse
	_ring.scale = Vector2.ONE * (1.0 + 0.10 * pulse)
	if not _done:
		for e in _edges:
			var a: Vector2i = e.a
			if a == _cur:
				var core: Line2D = e.core
				core.modulate.a = 0.65 + 0.35 * pulse

func _unhandled_input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var p := to_local(get_global_mouse_position())
			for cell in _reachable:
				var np: Vector2 = _pos[cell.x][cell.y]
				if p.distance_to(np) <= NODE_R + 8.0:
					_move_to(cell)
					break

func _move_to(cell: Vector2i) -> void:
	_cur = cell
	var vrow: Array = _visited[cell.x]
	vrow[cell.y] = true
	var target: Vector2 = _pos[cell.x][cell.y]
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_marker, "position", target, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_ring, "position", target, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_refresh()
	print("RunMap: 移动到 (%d, %d)，可达 %d 个" % [cell.x, cell.y, _reachable.size()])
	if _cur.x == FLOORS - 1:
		_done = true
		_hint.text = "已抵达 Boss —— 本局 run 到达终点"
