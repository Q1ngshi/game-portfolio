extends RefCounted
## ============================================================================
## SimRng — 自实现确定性随机数 [§3.3]
## SplitMix64（种子扩散）→ xoshiro128**（主流）
## 铁律：sim 层禁用引擎随机数（randf/randi/rng），全部走这里，保证同种子逐位一致
## ============================================================================

const P = preload("res://config/params.gd")

var _s0: int = 0
var _s1: int = 0
var _s2: int = 0
var _s3: int = 0
var seed_value: int = 0
var draw_count: int = 0

func _init(p_seed: int = 0) -> void:
	reset(p_seed)

# ---- 逻辑右移（GDScript 的 >> 是算术右移，这里显式抹掉符号位）----
static func _lsr64(x: int, n: int) -> int:
	if n <= 0:
		return x
	if n >= 64:
		return 0
	var mask: int = (1 << (64 - n)) - 1
	return (x >> n) & mask

# ---- SplitMix64：64 位扩散函数，用于把种子铺成 4 个 32 位状态 ----
# 常数 0x9E3779B97F4A7C15 / 0xBF58476D1CE4E5B9 / 0x94D049BB133111EB 以有符号十进制写入
const _SM_GOLD: int = -7046029254386353131   # 0x9E3779B97F4A7C15
const _SM_M1: int = -4658895280553007687     # 0xBF58476D1CE4E5B9
const _SM_M2: int = -7723592293110705685     # 0x94D049BB133111EB

static func _splitmix64_next(state: int) -> int:
	state = state + _SM_GOLD
	var z: int = state
	z = (z ^ _lsr64(z, 30)) * _SM_M1
	z = (z ^ _lsr64(z, 27)) * _SM_M2
	return z ^ _lsr64(z, 31)

func reset(p_seed: int) -> void:
	seed_value = p_seed
	draw_count = 0
	var x: int = _splitmix64_next(p_seed)
	_s0 = x & 0xFFFFFFFF
	x = _splitmix64_next(x)
	_s1 = x & 0xFFFFFFFF
	x = _splitmix64_next(x)
	_s2 = x & 0xFFFFFFFF
	x = _splitmix64_next(x)
	_s3 = x & 0xFFFFFFFF
	# 全零状态是 xoshiro 的退化点，强行避开
	if _s0 == 0 and _s1 == 0 and _s2 == 0 and _s3 == 0:
		_s0 = 1

static func _rotl32(x: int, k: int) -> int:
	return ((x << k) | _lsr32(x, 32 - k)) & 0xFFFFFFFF

static func _lsr32(x: int, n: int) -> int:
	if n <= 0:
		return x & 0xFFFFFFFF
	if n >= 32:
		return 0
	return (x & 0xFFFFFFFF) >> n

func next_u32() -> int:
	draw_count += 1
	var result: int = (_rotl32((_s1 * 5) & 0xFFFFFFFF, 7) * 9) & 0xFFFFFFFF
	var t: int = (_s1 << 9) & 0xFFFFFFFF
	_s2 = _s2 ^ _s0
	_s3 = _s3 ^ _s1
	_s1 = _s1 ^ _s2
	_s0 = _s0 ^ _s3
	_s2 = _s2 ^ t
	_s3 = _rotl32(_s3, 11)
	return result

## [0,1) 双精度浮点：取高 24 位，保证跨平台逐位一致
func next_float() -> float:
	var v: int = next_u32() >> 8
	return float(v) * (1.0 / 16777216.0)

## [lo,hi) 浮点
func range_float(lo: float, hi: float) -> float:
	return lo + (hi - lo) * next_float()

## [lo,hi] 整数（闭区间）
func range_int(lo: int, hi: int) -> int:
	if hi <= lo:
		return lo
	var span: int = hi - lo + 1
	return lo + (next_u32() % span)

## 概率判定：p ∈ [0,1]
func chance(p: float) -> bool:
	return next_float() < p

func snapshot() -> Dictionary:
	return {
		"seed": seed_value, "s0": _s0, "s1": _s1, "s2": _s2, "s3": _s3,
		"draws": draw_count,
	}
