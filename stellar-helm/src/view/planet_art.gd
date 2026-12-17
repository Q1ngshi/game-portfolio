## 母星外观：V0 纯色 → V1 有纹理（v201）
##
## 规则（玩家可见的承诺）：
##   吸收 0 颗 → 纯色球 + 组成混色（V0，保持不变）
##   吸收 ≥1 颗 → 灰度细节贴图 × 组成混色（V1，开始"长出地形"）
##
## 为什么用灰度图：shader 里是 albedo = texture(albedo_tex, UV) * mixc，
## mixc 由 composition 实时混出来。灰度 × 任意组成 = 任意配色都不用重新出图，
## 所以 5 张 detail_<材质>.png 就能覆盖所有配比。

const DETAIL_DIR: String = "res://assets/planets/detail_%s.png"
const MATS: Array = ["rock", "water", "metal", "core", "ice"]

static var _cache: Dictionary = {}


## 组成里占比最大的材质（决定用哪张细节图）
static func dominant(comp: Dictionary) -> String:
	var best: String = "rock"
	var best_w: float = -1.0
	for k in comp.keys():
		var w: float = float(comp[k])
		if w > best_w and MATS.has(String(k)):
			best_w = w
			best = String(k)
	return best


## 是否已经该"长出地形"（吸收过至少 1 颗）
static func use_detail(absorbed: int) -> bool:
	return absorbed >= 1


## 细节图路径；不存在返回空串（调用方据此回退纯色）
static func detail_path(mat: String) -> String:
	var p: String = DETAIL_DIR % mat
	# 用 FileAccess 而不是 ResourceLoader：生成出来的 PNG 没有 .import，
	# 没进过编辑器导入流程时 ResourceLoader 会认为"不存在"。
	return p if FileAccess.file_exists(p) else ""


## 载入细节图（带缓存）。不存在返回 null。
static func load_detail(mat: String) -> ImageTexture:
	if _cache.has(mat):
		return _cache[mat]
	var p: String = detail_path(mat)
	if p == "":
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(p)
	if bytes.is_empty():
		return null
	var img: Image = Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return null
	if img.has_mipmaps():
		img.clear_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[mat] = tex
	return tex


static func clear_cache() -> void:
	_cache.clear()
