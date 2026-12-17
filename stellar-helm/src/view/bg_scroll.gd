## 背景长卷（v236）：横向平移的背景，支持多张轮播 + 交叉淡化
##
## 设计取舍：
##   - 每条长卷是"原生像素密度"（1 像素 = 屏幕 1 像素），平移时不会糊
##   - 不循环：走到头就交叉淡化到下一张（像手卷换段）
##   - 常态（星空）与特殊场景用同一套逻辑，只是 id 不同
##
## 用法：
##   var bg := BgScroll.new()
##   add_child(bg)
##   bg.play_sequence(["calm_a", "sp_04", "calm_b", "sp_06"], 18.0)
class_name BgScroll
extends Control

const DIR: String = "res://assets/backgrounds/"
## 长卷表：id -> 文件名。常态两条，特殊六条
const SCROLLS: Dictionary = {
	"calm_a": "calm_a.png",
	"calm_b": "calm_b.png",
	"sp_02": "wide_02_APPROVED.png",
	"sp_03": "wide_03.png",
	"sp_05": "wide_05.png",
	"sp_06": "wide_06.png",
	"sp_07": "wide_07.png",
}

var sequence: Array = []
var step_seconds: float = 18.0
var index: int = 0
var elapsed: float = 0.0
var offset: float = 0.0
var speed: float = 14.0          # px/s，横移速度

var tex_cur: Texture2D = null
var tex_next: Texture2D = null
var fade: float = 0.0            # 0 = 当前，1 = 下一张
const FADE_SEC: float = 1.6

var _cache: Dictionary = {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


static func ids() -> Array:
	return SCROLLS.keys()


func load_tex(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var p: String = DIR + String(SCROLLS.get(id, ""))
	if not FileAccess.file_exists(p):
		_cache[id] = null
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(p)
	if bytes.is_empty():
		_cache[id] = null
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		_cache[id] = null
		return null
	var t: ImageTexture = ImageTexture.create_from_image(img)
	_cache[id] = t
	return t


func play_sequence(ids: Array, seconds_per_step: float = 18.0) -> void:
	sequence = ids.duplicate()
	step_seconds = maxf(1.0, seconds_per_step)
	index = 0
	elapsed = 0.0
	offset = 0.0
	fade = 0.0
	tex_next = null
	tex_cur = load_tex(String(sequence[0])) if sequence.size() > 0 else null
	queue_redraw()


func current_id() -> String:
	if sequence.is_empty():
		return ""
	return String(sequence[index % sequence.size()])


func advance() -> void:
	if sequence.is_empty():
		return
	var nxt: String = String(sequence[(index + 1) % sequence.size()])
	tex_next = load_tex(nxt)
	fade = 0.0


func tick(dt: float) -> void:
	if tex_cur == null:
		return
	offset += speed * dt
	elapsed += dt
	# 到达这一段的末尾 → 开始交叉淡化
	if elapsed >= step_seconds and tex_next == null:
		advance()
	if tex_next != null:
		fade = minf(1.0, fade + dt / FADE_SEC)
		if fade >= 1.0:
			index = (index + 1) % sequence.size()
			tex_cur = tex_next
			tex_next = null
			fade = 0.0
			elapsed = 0.0
			offset = 0.0
	queue_redraw()


## 一条长卷能滚多远（宽度 - 视窗宽）
func travel(tex: Texture2D) -> float:
	if tex == null:
		return 0.0
	return maxf(0.0, float(tex.get_width()) - size.x)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.04))
	if tex_cur != null:
		_draw_scroll(tex_cur, offset, 1.0)
	if tex_next != null and fade > 0.0:
		_draw_scroll(tex_next, 0.0, fade)


func _draw_scroll(tex: Texture2D, x: float, alpha: float) -> void:
	var tw: float = float(tex.get_width())
	var th: float = float(tex.get_height())
	var max_x: float = maxf(0.0, tw - size.x)
	var px: float = clampf(x, 0.0, max_x)
	# 纵向铺满（长卷高度可能略小于视窗）
	var src := Rect2(px, 0.0, minf(size.x, tw), minf(size.y, th))
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, Vector2(size.x, size.y)),
		src, Color(1, 1, 1, alpha))
