extends RefCounted
## ============================================================================
## PlanetLook — 星球外观的**唯一出处**（v272）
## ----------------------------------------------------------------------------
## 背景：同一颗星在三个地方各画一套 ——
##   ① 经营界面 L0「自己转的球」   management_view
##   ② 航行界面「外面飞的球」       galaxy_view._build_planet
##   ③ 战斗界面「打架的球」         planet_view（$Player / $Enemy 的脚本）
## 于是出现了三种长相：一个木星贴图、一堆平涂贴图、一堆 cel 参数各调各的。
## 现在三处都从这里拿材质：**同一份 shader、同一张贴图、同一套强度**，
## 只允许两处不同：base_color（这颗星的本色）和 city_lights（只有航行界面开）。
##
## 不变量（断言在 tests/run_tests.gd 的 v272）：
##   · SHADER 只有一份 = shaders/planet_cel_lit.gdshader
##   · BANDS_TEX 只有一张 = assets/planets/bands_core.png
##   · EXTRAS 只有一套：detail / cap / cloud 强度全场景一致
## ============================================================================

const P = preload("res://config/params.gd")

const SHADER = preload("res://shaders/planet_cel_lit.gdshader")
const BANDS_TEX_PATH: String = "res://assets/planets/bands_core.png"

## 三个界面共用的表面强度。改这里 = 三个界面同时变（这就是"一致"的含义）。
const EXTRAS: Dictionary = {
	"detail_strength": 0.52,
	"detail_scale": 4.5,
	"cap_strength": 0.40,
	"cap_edge": 0.80,
	"cloud_strength": 0.24,
}

## 纯色模式（v275）：不吃云带贴图、关掉程序细节 —— 球就是一个纯色 + cel 明暗。
## 稿子见 docs/assets/mgmt/planet_flat_drafts.png；定了哪一版就把它设 true，
## 并按那一版微调下面的 EXTRAS / cel 参数。
static var FLAT_MODE: bool = true

static var _bands: Texture2D = null


## 共用云带贴图（灰度；shader 会乘上 base_color）
## 1×1 白贴图（纯色模式用：贴图不贡献结构，只剩 base_color）
static var _white: Texture2D = null

static func _white_tex() -> Texture2D:
	if _white != null:
		return _white
	var img := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	_white = ImageTexture.create_from_image(img)
	return _white


static func bands_texture() -> Texture2D:
	if _bands != null:
		return _bands
	var abs_path: String = ProjectSettings.globalize_path(BANDS_TEX_PATH)
	if not FileAccess.file_exists(abs_path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(abs_path)
	if bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return null
	_bands = ImageTexture.create_from_image(img)
	return _bands


## 造一颗星的材质。三个界面都走这里，不要各自 new ShaderMaterial。
static func make_material(hostile: bool, tint: Color, city_lights: bool = false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("base_color", tint)
	var tex: Texture2D = bands_texture()
	if tex != null:
		m.set_shader_parameter("albedo_tex", tex)
	# ⚠️ 顺序：apply_cel 会写 EXTRAS（detail/cloud/cap），
	#    所以纯色模式的"清零"必须放在**它之后**，否则会被覆盖回去（踩过一次）。
	apply_cel(m, hostile, Color(0, 0, 0, 0))
	if FLAT_MODE:
		m.set_shader_parameter("albedo_tex", _white_tex())
		m.set_shader_parameter("detail_strength", 0.0)
		m.set_shader_parameter("cloud_strength", 0.0)
		m.set_shader_parameter("cap_strength", 0.0)
	set_city_lights(m, city_lights)
	return m


## 灌 cel 参数（明暗分级 / 边缘光）。rim 传空则按阵营默认色。
static func apply_cel(m: ShaderMaterial, hostile: bool, rim: Color) -> void:
	if m == null:
		return
	var cp: Dictionary = P.cel_params(hostile, rim)
	for k in cp.keys():
		m.set_shader_parameter(String(k), cp[k])
	for k in EXTRAS.keys():
		m.set_shader_parameter(String(k), EXTRAS[k])


## 把"当前模式"（纯色 / 云带）灌进材质。幂等，视图里每帧调也不会打架。
## 注意：必须先 apply_cel（它会写 EXTRAS），再按模式覆盖 —— 顺序错了纯色会被盖回去。
static func apply_mode(m: ShaderMaterial) -> void:
	if m == null:
		return
	if FLAT_MODE:
		m.set_shader_parameter("albedo_tex", _white_tex())
		m.set_shader_parameter("detail_strength", 0.0)
		m.set_shader_parameter("cloud_strength", 0.0)
		m.set_shader_parameter("cap_strength", 0.0)
	else:
		var tex: Texture2D = bands_texture()
		if tex != null:
			m.set_shader_parameter("albedo_tex", tex)
		for k in EXTRAS.keys():
			m.set_shader_parameter(String(k), EXTRAS[k])


static func set_tint(m: ShaderMaterial, c: Color) -> void:
	if m != null:
		m.set_shader_parameter("base_color", c)


static func set_rim(m: ShaderMaterial, rim: Color) -> void:
	if m != null:
		m.set_shader_parameter("rim_color", Vector3(rim.r, rim.g, rim.b))


static func set_city_lights(m: ShaderMaterial, on: bool) -> void:
	if m != null:
		m.set_shader_parameter("city_lights", 1.0 if on else 0.0)
