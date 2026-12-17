extends Control
## 星球五官（v276）—— C 方案：一条发光横缝眼 + 数据条嘴。
##
## 为什么不是"画在球面贴图上"：
##   球每 63 秒转一圈（L0_SPIN_RPS），脸会转到背面消失，而且贴图会把像素拉糊。
##   所以脸做成 HUD 上的 2D 叠加层：位置跟星球的屏幕坐标走，像素永远清晰。
##
## v277 用户裁决：先用 **B 方案（圆眼 + 小嘴）**，C 方案（横缝眼）保留成可选
## （同文件 face_style 常量切换）。原来选 C 的理由只是我自己的口味，用户更想要 A/B。

## 为什么当初想用 C 方案（横缝眼）：
##   现在的 HUD 是军事化的（层指示器 / INT / 60 年倒计时）。圆眼小嘴会把画面变成
##   可爱向，横缝眼读作"传感器 / 驾驶员"，和硬科幻口径一致；而且它在暗底上不需要高光，
##   天然适合 cel 风格的硬边。
##
## 状态机（脸只在关键时刻出现，常驻会盖掉"我是颗天体"的设定）：
##   0 NONE    不画（常态）
##   1 CALM    常驻微光（玩家点开"表情"时才用）
##   2 HIT     挨打：眯一下（0.35 秒，最优先）
##   3 LOW     低血：半闭 + 转红（血 < 30%）
##   4 DYING   濒死：只剩断续的横线 + 抖动
##   5 DELIGHT 吞下/击杀：上扬弧（0.5 秒）

enum { NONE, CALM, HIT, LOW, DYING, DELIGHT }

## 0 = B 圆眼小嘴（默认）｜1 = C 横缝眼（保留）
var face_style: int = 0

const GLOW := Color(0.96, 0.92, 0.74)
const RED := Color(0.95, 0.34, 0.28)

var state: int = CALM
## 临时状态（HIT/DELIGHT）的剩余时长；到点回落到常驻状态
var _temp_left: float = 0.0
## 常驻状态（由血量等条件决定）
var base_state: int = CALM
var anchor: Vector2 = Vector2.ZERO
var radius: float = 0.0
var _t: float = 0.0
var _on: bool = true


func _init() -> void:
	# 放到 _init：断言里 new() 出来（不进场景树）也要是这个值
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


## 每帧由 game_root 喂：星球的屏幕坐标 + 半径
func place_at(pos: Vector2, r: float) -> void:
	anchor = pos
	radius = r
	queue_redraw()


## 常驻状态：血量比例决定。
## 2026-11-18 用户裁决：先让脸**看得见**（CALM 常驻），受伤/濒死再变形。
## 想退回"只在不健康时出现"，把下面 CALM 改成 NONE 即可。
func set_hp_ratio(hp: float) -> void:
	var want: int = CALM
	if hp <= 0.0:
		want = DYING
	elif hp < 0.30:
		want = LOW
	if want != base_state:
		base_state = want
		if _temp_left <= 0.0:
			state = base_state
		queue_redraw()


## 一次性表情：挨打 / 得意
func flash(s: int, dur: float = 0.35) -> void:
	if not _on:
		return
	state = s
	_temp_left = dur
	queue_redraw()


func tick(dt: float) -> void:
	_t += dt
	if _temp_left > 0.0:
		_temp_left = maxf(0.0, _temp_left - dt)
		if _temp_left <= 0.0:
			state = base_state
			queue_redraw()
	elif state != base_state:
		state = base_state
		queue_redraw()
	if state != NONE and state != CALM:
		queue_redraw()          # 动态表情要重画（抖动/闪）


func visible_state() -> int:
	return state


func _draw() -> void:
	if not _on or state == NONE or radius <= 1.0:
		return
	var c: Vector2 = anchor
	var r: float = radius
	var col: Color = GLOW
	match state:
		LOW, DYING:
			col = RED
	var alpha: float = 1.0
	var jitter: Vector2 = Vector2.ZERO
	if state == DYING:
		alpha = 0.55 + 0.35 * sin(_t * 14.0)
		jitter = Vector2(sin(_t * 31.0) * 2.0, cos(_t * 27.0) * 1.5)

	if face_style == 0:
		_draw_round_face(c, r, col, alpha, jitter)
		return
	# 眼睛：一条横缝，两端各带一个尖（读作"传感器"而不是"卡通眼"）
	var half_w: float = r * 0.40
	var thick: float = maxf(2.5, r * 0.036)
	var y: float = c.y - r * 0.20
	var lift: float = 0.0
	match state:
		HIT:
			thick *= 0.55                   # 眯
			half_w *= 0.92
		LOW:
			thick *= 0.70                   # 半闭
			lift = thick * 0.20
		DYING:
			thick *= 0.40
			lift = thick * 0.30
	var x0: Vector2 = Vector2(c.x - half_w + jitter.x, y + lift + jitter.y)
	var x1: Vector2 = Vector2(c.x + half_w + jitter.x, y + lift + jitter.y)
	var a: Color = Color(col.r, col.g, col.b, alpha * 0.92)
	if state == DYING:
		# 断续：三段短线，读作"快熄了"
		var seg: float = (x1.x - x0.x) / 5.0
		for k in range(3):
			var sx: float = x0.x + seg * (k * 2 + 0.2)
			draw_line(Vector2(sx, x0.y), Vector2(sx + seg * 0.7, x0.y), a, thick)
	else:
		draw_line(x0, x1, a, thick)
		# 两端尖角
		var tick: float = thick * 1.9
		draw_colored_polygon(PackedVector2Array([
			x0, x0 + Vector2(-tick, thick * 0.35), x0 + Vector2(0, thick * 1.1)]), a)
		draw_colored_polygon(PackedVector2Array([
			x1, x1 + Vector2(tick, thick * 0.35), x1 + Vector2(0, thick * 1.1)]), a)

	# 嘴：数据条（三条短横线）；得意时改成上扬弧
	var my: float = c.y + r * 0.26
	var mw: float = r * 0.070
	if state == DELIGHT:
		draw_arc(Vector2(c.x, my - r * 0.10), r * 0.30, deg_to_rad(20.0), deg_to_rad(160.0), 12,
			Color(col.r, col.g, col.b, alpha), maxf(3.0, r * 0.045))
	else:
		for k in range(3):
			var bxp: float = c.x - r * 0.11 + float(k) * r * 0.075 + jitter.x
			draw_rect(Rect2(bxp, my + jitter.y, mw, maxf(2.0, r * 0.022)),
				Color(col.r, col.g, col.b, alpha * 0.80))


## B 方案：两个圆眼（带高光点）+ 微笑弧。全部硬边实心，不用渐变。
func _draw_round_face(c: Vector2, r: float, col: Color, alpha: float, jitter: Vector2) -> void:
	var eye_dx: float = r * 0.30
	var eye_y: float = c.y - r * 0.16
	var eye_r: float = maxf(4.0, r * 0.105)
	var squint: float = 1.0
	if state == HIT:
		squint = 0.45
	elif state == LOW:
		squint = 0.65
	elif state == DYING:
		squint = 0.30
	for sx in [-1.0, 1.0]:
		var ec: Vector2 = Vector2(c.x + sx * eye_dx + jitter.x, eye_y + jitter.y)
		if state == DYING:
			# 濒死：眼睛变成两条短横线
			draw_line(Vector2(ec.x - eye_r, ec.y), Vector2(ec.x + eye_r, ec.y), col, maxf(2.0, r * 0.028))
			continue
		draw_circle(ec, eye_r, col)
		var ry: float = eye_r * squint
		if squint < 0.95:
			# 眯眼：用底色盖掉上下两半（硬边，不做透明度渐变）
			draw_rect(Rect2(ec.x - eye_r - 1.0, ec.y - eye_r - 1.0, eye_r * 2.0 + 2.0, eye_r - ry + 1.0),
				Color(0.09, 0.08, 0.07, 0.0))
		draw_circle(Vector2(ec.x - eye_r * 0.32, ec.y - eye_r * 0.34), maxf(1.5, eye_r * 0.30),
			Color(0.98, 0.97, 0.93, alpha))

	# 嘴
	var my: float = c.y + r * 0.20
	if state == DELIGHT:
		draw_arc(Vector2(c.x, my - r * 0.06), r * 0.20, deg_to_rad(15.0), deg_to_rad(165.0), 14,
			Color(col.r, col.g, col.b, alpha), maxf(2.5, r * 0.030))
	else:
		draw_arc(Vector2(c.x, my - r * 0.10), r * 0.20, deg_to_rad(30.0), deg_to_rad(150.0), 14,
			Color(col.r, col.g, col.b, alpha * 0.92), maxf(2.5, r * 0.030))


## 关掉（比如航行界面远处小球）：不画，也不吃 tick 的重画
func set_on(v: bool) -> void:
	_on = v
	if not v:
		state = NONE
	queue_redraw()
