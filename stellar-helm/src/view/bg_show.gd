## 背景演出渲染（v212）：按 BgDirector 的时间轴画两层
##
## 两层：
##   星空层（永远在，慢速漂移）
##   星云层（按 alpha 淡入淡出，速度由时间轴给）
##
## 为什么用 draw_texture_rect(tile=true) 而不是 shader：
## 320×180 的像素背景只需要"平移"，tile 能让贴图无缝接上，
## shader 反而会引入采样模糊，破坏像素边缘。
class_name BgShow
extends Control

const Director = preload("res://src/view/bg_director.gd")
const STAR_TEX: String = "res://assets/backgrounds/star.png"
const SPEC_TEX: String = "res://assets/backgrounds/special_blue.png"
const CLIMAX_TEX: String = "res://assets/backgrounds/special_blue_climax.png"
## 五个特殊场景**暂用同一张蓝底图**（换色不是差异化，真正差异等场景设计再定）

var director = null
var star_tex: Texture2D = null
var spec_cache: Dictionary = {}
var cur_tex: Texture2D = null
var cur_alpha: float = 0.0
var climax_tex: Texture2D = null
var climax_alpha_now: float = 0.0
var cur_id: int = 1

var star_off: Vector2 = Vector2.ZERO
var spec_off: Vector2 = Vector2.ZERO
var t: float = 0.0


func _ready() -> void:
	director = Director.new()
	star_tex = _tex_star()
	climax_tex = _tex_png(CLIMAX_TEX)
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _tex_star() -> Texture2D:
	if not FileAccess.file_exists(STAR_TEX):
		return null
	var b: PackedByteArray = FileAccess.get_file_as_bytes(STAR_TEX)
	if b.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(b) != OK:
		return null
	return ImageTexture.create_from_image(img)


func _tex_png(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var bb: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bb.is_empty():
		return null
	var im := Image.new()
	if im.load_png_from_buffer(bb) != OK:
		return null
	return ImageTexture.create_from_image(im)


func _tex_special(id: int) -> Texture2D:
	if spec_cache.has(id):
		return spec_cache[id]
	var p: String = SPEC_TEX
	if not FileAccess.file_exists(p):
		spec_cache[id] = null
		return null
	var b: PackedByteArray = FileAccess.get_file_as_bytes(p)
	if b.is_empty():
		spec_cache[id] = null
		return null
	var img := Image.new()
	if img.load_png_from_buffer(b) != OK:
		spec_cache[id] = null
		return null
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	spec_cache[id] = tex
	return tex


func tick(dt: float) -> void:
	if director == null:
		return
	t += dt
	var s: Dictionary = director.slot_at(t)
	cur_id = int(s["id"])
	cur_alpha = director.visual_alpha(t)
	climax_alpha_now = director.climax_alpha(t)
	if cur_id != 1:
		cur_tex = _tex_special(cur_id)
	else:
		cur_tex = null
	var sp: float = director.speed(t)
	star_off.x = fmod(star_off.x + dt * 3.0, 480.0)
	star_off.y = fmod(star_off.y + dt * 1.2, 270.0)
	spec_off.x = fmod(spec_off.x + dt * 6.0 * sp, 480.0)
	spec_off.y = fmod(spec_off.y + dt * 2.0 * sp, 270.0)
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	# 底色：星空没加载时也不至于全黑
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.06))
	if star_tex != null:
		_tile(star_tex, -star_off, w, h, Color(1, 1, 1, 1))
	if cur_tex != null and cur_alpha > 0.01:
		_tile(cur_tex, -spec_off, w, h, Color(1, 1, 1, cur_alpha))
	if climax_tex != null and climax_alpha_now > 0.01:
		# 高潮图比屏幕大：取"居中"而不是左上角，太阳才在画面里
		var cw: float = float(climax_tex.get_width())
		var ch: float = float(climax_tex.get_height())
		var center := Vector2((cw - w) * 0.5, (ch - h) * 0.5)
		var drift := Vector2(-spec_off.x * 0.25, -spec_off.y * 0.25)
		_tile(climax_tex, -center + drift + Vector2(0.0, 6.0), w, h, Color(1, 1, 1, climax_alpha_now))


func _tile(tex: Texture2D, off: Vector2, w: float, h: float, tint: Color) -> void:
	var tw: float = float(tex.get_width())
	var th: float = float(tex.get_height())
	var r := Rect2(Vector2(off.x - tw, off.y - th), Vector2(w + tw * 2.0, h + th * 2.0))
	draw_texture_rect(tex, r, true, tint)
