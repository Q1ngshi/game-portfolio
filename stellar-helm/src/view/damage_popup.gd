## 伤害飘字（v207）：像素字体 + 伤害档位决定「字号 / 震动 / 停留」
##
## 档位约定（伤害越高，三重反馈一起加强）：
##   档 0（<12） : 白色、字最小、震动最轻、几乎不停留
##   档 1（<26） : 黄
##   档 2（<48） : 橙
##   档 3（≥48） : 红、字最大、震动最强、明显停顿（打重了要"顿"一下）
##
## 像素风：4×6 字模整数倍放大 + 2px 描边 + 硬投影 + 右下倒角，位置取整防糊。
class_name DamagePopup
extends Control

const GLYPHS: Dictionary = {
	"0": ["0110", "1001", "1001", "1001", "1001", "0110"],
	"1": ["0010", "0110", "0010", "0010", "0010", "0111"],
	"2": ["0110", "1001", "0001", "0010", "0100", "1111"],
	"3": ["1110", "0001", "0110", "0001", "0001", "1110"],
	"4": ["0010", "0110", "1010", "1111", "0010", "0010"],
	"5": ["1111", "1000", "1110", "0001", "0001", "1110"],
	"6": ["0110", "1000", "1110", "1001", "1001", "0110"],
	"7": ["1111", "0001", "0010", "0100", "0100", "0100"],
	"8": ["0110", "1001", "0110", "1001", "1001", "0110"],
	"9": ["0110", "1001", "1001", "0111", "0001", "0110"],
	"-": ["0000", "0000", "1111", "0000", "0000", "0000"],
}

const GLYPH_W: int = 4
const GLYPH_H: int = 6

# 四档参数：字号 / 停留 / 震动幅度 / 震动时长
## v245：分辨率换成 960×540 后，飘字必须跟着放大，否则只有 320 时代的 1/3 大小
const P = preload("res://config/params.gd")
const UI_SCALE: int = P.BUFFER_SCALE
const BASE_SCALES: Array = [6, 7, 8, 10]
const SCALES: Array = [6 * UI_SCALE, 7 * UI_SCALE, 8 * UI_SCALE, 10 * UI_SCALE]
const HOLDS: Array = [0.04, 0.08, 0.13, 0.20]
const SHAKE_AMP: Array = [0.25, 0.45, 0.70, 1.00]
const SHAKE_TIME: Array = [0.12, 0.16, 0.20, 0.26]
## 命中停顿（hit-stop）：重击瞬间把模拟时间冻住，制造"顿感"
const HITSTOP: Array = [0.0, 0.035, 0.06, 0.09]

var value: String = ""
var color: Color = Color(1, 1, 1)
var px: int = 6
var bold: int = 1
var outline: Color = Color(0.05, 0.05, 0.08, 1.0)
var outline_px: int = 2
var shadow: Color = Color(0.0, 0.0, 0.0, 0.55)
var shadow_off: Vector2 = Vector2(4.0, 4.0)
var shade: Color = Color(0.0, 0.0, 0.0, 0.22)

var hold: float = 0.08               # 停留（不动、不淡）
var pop_time: float = 0.10            # 弹出时长（0.55 → 1.12 → 1.0 的过冲）
var pop_from: float = 0.55            # 弹出起始缩放
var pop_over: float = 1.12            # 过冲峰值
var fade_shrink: float = 0.45         # 淡出时缩到原来的 (1 - fade_shrink)
var life: float = 0.0
var life_max: float = 0.86           # 停留之后的上浮+淡出时长
var rise: float = 64.0               # 上飘距离（像素）
var _base_pos: Vector2 = Vector2.ZERO


static func tier_index(dmg: float) -> int:
	if dmg < 12.0:
		return 0
	if dmg < 26.0:
		return 1
	if dmg < 48.0:
		return 2
	return 3


static func tier_color(dmg: float) -> Color:
	match tier_index(dmg):
		0:
			return Color(1.0, 1.0, 1.0)
		1:
			return Color(1.0, 0.88, 0.35)
		2:
			return Color(1.0, 0.55, 0.20)
		_:
			return Color(1.0, 0.28, 0.24)


static func tier_scale(dmg: float) -> int:
	return int(SCALES[tier_index(dmg)])


static func tier_hold(dmg: float) -> float:
	return float(HOLDS[tier_index(dmg)])


## 返回 (幅度, 时长)：给 arena_view 的 _shake 用
static func tier_shake(dmg: float) -> Vector2:
	var i: int = tier_index(dmg)
	return Vector2(float(SHAKE_AMP[i]), float(SHAKE_TIME[i]))


## 命中停顿秒数（0 = 不停）
static func tier_hitstop(dmg: float) -> float:
	return float(HITSTOP[tier_index(dmg)])


static func format_value(dmg: float) -> String:
	return str(maxi(1, int(round(dmg))))


func setup(dmg: float, at: Vector2) -> void:
	value = format_value(dmg)
	color = tier_color(dmg)
	px = tier_scale(dmg)
	hold = tier_hold(dmg)
	_base_pos = at.round()          # 取整：像素风不能被小数坐标糊掉
	position = _base_pos             # 生成点 = 碰撞点（不再向上偏）
	scale = Vector2(pop_from, pop_from)
	life = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	life += delta
	var t_pop: float = pop_time
	var t_plateau_end: float = t_pop + hold
	# ① 弹出：0.55 → 1.12（快速放大，带过冲）
	if life < t_pop:
		var k: float = life / t_pop
		var e: float = 1.0 - pow(1.0 - k, 3.0)           # ease-out cubic
		var sc: float = lerpf(pop_from, pop_over, e)
		scale = Vector2(sc, sc)
		modulate.a = 1.0
		return
	# ② 回弹到 1.0（过冲收回来，像"弹出来的"）
	if life < t_pop + 0.06:
		var k2: float = (life - t_pop) / 0.06
		var sc2: float = lerpf(pop_over, 1.0, k2)
		scale = Vector2(sc2, sc2)
		modulate.a = 1.0
		return
	# ③ 停留（档位决定多久）——不动
	if life < t_plateau_end:
		scale = Vector2.ONE
		modulate.a = 1.0
		return
	# ④ 上飘 + 缩小淡出
	var p: float = clampf((life - t_plateau_end) / life_max, 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - p, 2.0)
	position = _base_pos + Vector2(0.0, -rise * eased).round()
	var shrink: float = lerpf(1.0, 1.0 - fade_shrink, eased)
	scale = Vector2(shrink, shrink)
	modulate.a = 1.0 - pow(p, 1.7)
	if p >= 1.0:
		queue_free()


func _draw() -> void:
	var glyph_px: float = float(px)
	var cell: float = GLYPH_W * glyph_px + glyph_px + 3.0
	var w: int = int(cell * value.length())
	var x0: float = roundf(-float(w) * 0.5)
	# 三遍：① 硬投影 ② 描边 ③ 填充 + 右下倒角
	for pass_i in range(3):
		for i in range(value.length()):
			var ch: String = value[i]
			if not GLYPHS.has(ch):
				continue
			var rows: Array = GLYPHS[ch]
			for ry in range(GLYPH_H):
				var row: String = rows[ry]
				for rx in range(GLYPH_W):
					if row[rx] != "1":
						continue
					var base := Vector2(
						x0 + float(i) * cell + float(rx) * glyph_px,
						float(ry) * glyph_px)
					if pass_i == 0:
						draw_rect(Rect2(base + shadow_off,
							Vector2(glyph_px + bold, glyph_px + bold)), shadow, true)
					elif pass_i == 1:
						var e: float = float(outline_px)
						draw_rect(Rect2(base - Vector2(e, e),
							Vector2(glyph_px + bold + e * 2.0, glyph_px + bold + e * 2.0)), outline, true)
					else:
						draw_rect(Rect2(base, Vector2(glyph_px + bold, glyph_px + bold)), color, true)
						draw_rect(Rect2(base + Vector2(0.0, glyph_px + bold - 1.0),
							Vector2(glyph_px + bold, 1.0)), shade, true)
						draw_rect(Rect2(base + Vector2(glyph_px + bold - 1.0, 0.0),
							Vector2(1.0, glyph_px + bold)), shade, true)
