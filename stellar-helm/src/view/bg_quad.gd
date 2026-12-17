## 背景长卷（3D 版，v237）：贴在相机前的 QuadMesh，不写深度
##
## 为什么必须用 3D：
##   在 SubViewport 里 CanvasLayer **永远画在 3D 之上**，
##   背景会把星球整个盖住（v236 的坑）。只有放进 3D 世界、且不写深度，
##   才会被星球正确遮挡。
##
## 用法：
##   var bg := BgQuad.new()
##   camera.add_child(bg)          # 挂在相机上，永远铺满视野
##   bg.fit(camera)                # 按 FOV/距离算出尺寸
##   bg.play_sequence(["calm_a", "sp_04"], 18.0)
class_name BgQuad
extends MeshInstance3D

const DIR: String = "res://assets/backgrounds/"
const SCROLLS: Dictionary = {
	"calm_a": "calm_a.png",
	"calm_b": "calm_b.png",
	"sp_02": "wide_02_APPROVED.png",
	"sp_03": "wide_03.png",
	"sp_05": "wide_05.png",
	"sp_06": "wide_06.png",
	"sp_07": "wide_07.png",
	"bridge": "bridge_calm_special.png",   # v302：普通区 → 特殊区的桥接长卷
}
const DIST: float = 6.0          # 离相机多远（保证在近裁面外，又在星球后面）

var sequence: Array = []
var durations: Array = []
var _phases: Array = []   # 与 sequence 对齐的每段秒数（v241 时间轴用）
var step_seconds: float = 18.0
var index: int = 0
var elapsed: float = 0.0
var speed: float = 14.0          # 像素/秒（按纹理像素算）
var offset: float = 0.0

var mat: ShaderMaterial
var _cache: Dictionary = {}
var _fade: float = 0.0
## v246：不对称淡化——进特殊慢慢浮出，回常态干脆一点
var fade_in_sec: float = 2.4
var fade_out_sec: float = 1.2
var _fade_sec: float = 1.6
var _next_tex: Texture2D = null


static func ids() -> Array:
	return SCROLLS.keys()


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 1.0)          # 之后由 fit() 覆盖
	mesh = quad
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/bg_scroll.gdshader")
	material_override = mat
	# 不写深度、不投影阴影
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.set_shader_parameter("tex_a", load_tex("calm_a"))
	mat.set_shader_parameter("tex_b", load_tex("calm_a"))
	mat.set_shader_parameter("mixv", 0.0)
	mat.set_shader_parameter("wipe", 0.0)
	mat.set_shader_parameter("off_a", 0.0)
	mat.set_shader_parameter("off_b", 0.0)
	mat.set_shader_parameter("win_w", 320.0)


## 按相机 FOV 算尺寸，铺满视野
func fit(cam: Camera3D, buffer_w: int = 320, buffer_h: int = 180) -> void:
	position = Vector3(0.0, 0.0, -DIST)
	var half_h: float = DIST * tan(deg_to_rad(cam.fov * 0.5))
	var half_w: float = half_h * float(buffer_w) / float(buffer_h)
	var q := mesh as QuadMesh
	if q != null:
		q.size = Vector2(half_w * 2.0, half_h * 2.0)
	mat.set_shader_parameter("win_w", float(buffer_w))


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
	durations = []
	_phases = []
	step_seconds = maxf(1.0, seconds_per_step)
	index = 0
	elapsed = 0.0
	offset = 0.0
	_fade = 0.0
	_next_tex = null
	mat.set_shader_parameter("tex_a", load_tex(current_id()))
	mat.set_shader_parameter("tex_b", load_tex(current_id()))
	mat.set_shader_parameter("mixv", 0.0)
	mat.set_shader_parameter("off_a", 0.0)
	mat.set_shader_parameter("off_b", 0.0)


## v241：按时间轴条目播放（每段自己的时长）
func play_timeline(entries: Array) -> void:
	var ids: Array = []
	var secs: Array = []
	for e in entries:
		ids.append(String(e.get("id", "")))
		secs.append(float(e.get("sec", 18.0)))
	# 注意顺序：play_sequence 会把 durations/_phases 清空，所以必须**在它之后**写
	play_sequence(ids, 18.0)
	durations = secs
	_phases = []
	for e in entries:
		_phases.append(String(e.get("phase", "N")))
	_update_phase_fx()


## 保存/恢复播放进度（切界面用同一个 show 时能接着放，不重头）
func snapshot() -> Dictionary:
	return {"index": index, "elapsed": elapsed, "id": current_id()}


func restore(s: Dictionary) -> void:
	if s.is_empty() or sequence.is_empty():
		return
	var idx: int = clampi(int(s.get("index", 0)), 0, sequence.size() - 1)
	if String(sequence[idx]) != String(s.get("id", "")):
		return            # 序列不同（比如换了界面时间轴），不硬套
	index = idx
	elapsed = float(s.get("elapsed", 0.0))
	_next_tex = null
	_fade = 0.0
	_fade_sec = fade_in_sec
	if mat != null:
		mat.set_shader_parameter("tex_a", load_tex(current_id()))
		mat.set_shader_parameter("tex_b", load_tex(current_id()))
		mat.set_shader_parameter("mixv", 0.0)
	_update_phase_fx()


## 本次淡化用的时长（供断言）
func next_fade_sec() -> float:
	return _fade_sec


## 是否正在交叉淡化（供断言/调试用，别直接摸私有变量）
## 当前段的 phase（"N"/"A"/"B"/"C"），供断言/调试
func current_phase_str() -> String:
	if _phases.is_empty() or index >= _phases.size():
		return "N"
	return String(_phases[index])


## 当前段的 phase 进度 → zoom / lift
func _update_phase_fx() -> void:
	var ph: String = "N"
	if durations.size() == sequence.size():
		ph = String(_phases[min(index, _phases.size() - 1)]) if not _phases.is_empty() else "N"
	var k: float = clampf(elapsed / maxf(0.001, cur_sec()), 0.0, 1.0)
	var zoom: float = 1.0
	var lift: float = 0.0
	match ph:
		"A":
			zoom = 1.0 + 0.045 * k
			lift = k
		"B":
			zoom = 1.045
			lift = 1.0
		"C":
			zoom = 1.045 - 0.045 * k
			lift = 1.0 - k
		_:
			zoom = 1.0
			lift = 0.0
	if mat != null:
		mat.set_shader_parameter("zoom", zoom)
		mat.set_shader_parameter("lift", lift)
		# 只有常态（N）才让星点微闪
		mat.set_shader_parameter("twinkle", 1.0 if ph == "N" else 0.0)


func is_fading() -> bool:
	return _next_tex != null


## 当前段的时长（没有 durations 时退回 step_seconds）
func cur_sec() -> float:
	if durations.size() == sequence.size() and index < durations.size():
		return maxf(1.0, float(durations[index]))
	return step_seconds


func current_id() -> String:
	if sequence.is_empty():
		return ""
	return String(sequence[index % sequence.size()])


func tick(dt: float) -> void:
	if sequence.is_empty():
		return
	offset += speed * dt
	elapsed += dt
	var tw: float = 655.0
	var tex := mat.get_shader_parameter("tex_a") as Texture2D
	if tex != null:
		tw = float(tex.get_width())
	# 到点 → 开始淡入下一张
	if elapsed >= cur_sec() and _next_tex == null:
		var ni: int = (index + 1) % sequence.size()
		var nxt: String = String(sequence[ni])
		# 下一段是常态(N) → 用短的回落时长；下一段是特殊 → 用长的浮出时长
		var nph: String = "N"
		if not _phases.is_empty() and ni < _phases.size():
			nph = String(_phases[ni])
		_fade_sec = fade_out_sec if nph == "N" else fade_in_sec
		_next_tex = load_tex(nxt)
		mat.set_shader_parameter("tex_b", _next_tex)
		mat.set_shader_parameter("off_b", 0.0)
		mat.set_shader_parameter("wipe", 0.0)   # v292：轨道切入起点
		_fade = 0.0
		return
	if _next_tex != null:
		_fade = minf(1.0, _fade + dt / maxf(0.1, _fade_sec))
		# v292：不再用交叉淡化，改成"轨道切入"——新长卷从右侧掠入、缝向左扫过
		mat.set_shader_parameter("mixv", 0.0)
		mat.set_shader_parameter("wipe", _fade)
		if _fade >= 1.0:
			index = (index + 1) % sequence.size()
			mat.set_shader_parameter("tex_a", _next_tex)
			mat.set_shader_parameter("tex_b", _next_tex)
			mat.set_shader_parameter("mixv", 0.0)
			mat.set_shader_parameter("wipe", 0.0)
			_next_tex = null
			_fade = 0.0
			elapsed = 0.0
			offset = 0.0
	# v244：长秀的推近与曝光（A 推近、B 保持、C 退回）
	_update_phase_fx()
	# 平移归一化（0..1），由 shader 采样
	var denom: float = maxf(1.0, tw - 320.0)
	mat.set_shader_parameter("off_a", clampf(offset / denom, 0.0, 1.0))
	var ntex := mat.get_shader_parameter("tex_b") as Texture2D
	var nb: float = 655.0
	if ntex != null:
		nb = float(ntex.get_width())
	mat.set_shader_parameter("off_b", clampf(offset / maxf(1.0, nb - 320.0), 0.0, 1.0))
