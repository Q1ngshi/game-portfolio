extends RefCounted
## ⚠️ GDScript 要跨脚本按名字用它，必须声明 `class_name`（我第一版漏了，
## 于是对照脚本报 `Identifier "Rng" not declared`，后面一串 "Cannot infer the type" 都是它的连锁反应）。
class_name Rng
##
## `src/core/rng.ts` 的 GDScript 移植 —— 全仓**唯一**的播种随机源（mulberry32）。
##
## ⚠️ 为什么这个函数值得单独一轮、单独一份对照：
## TS 那边的注释写着「实现逐字节冻结（别改！）」—— 同一个种子必须给出同一个序列，
## 改了它，所有历史种子的整副牌山、所有冻结夹具都会**静默换成另一局牌**（不报错）。
## 搬引擎时它是**第一个**该搬、也最容易被搬坏的模块：它是所有确定性的根。
##
## ## 移植时真正的坑：GDScript 没有 32 位整数乘法
##
## TS：`Math.imul(x, y)` = 两个 32 位数相乘后取**低 32 位**（有符号）。
## GDScript：`int` 是 **64 位有符号** ⇒ 直接 `x * y`（两个都 < 2³²）最大约 2⁶⁴ > 2⁶³ ⇒ **溢出**，
## 结果不是低 32 位。所以这里用**16 位拆分**算低 32 位：
##
##     a = a1·2¹⁶ + a0 ,  b = b1·2¹⁶ + b0
##     a·b ≡ a0·b0 + (a0·b1 + a1·b0)·2¹⁶   (mod 2³²)
##
## 每一项都 < 2³² ⇒ 永不溢出。
##
## 用法（和 TS 一样是"拿一个发生器、反复调用"）：
##     var rng := Rng.new(12345)
##     var v := rng.next()      # [0, 1)

## 32 位掩码：GDScript 的 int 是 64 位，所以每步运算后都要主动截回 32 位
const MASK32 := 0xFFFFFFFF

var _state: int = 0

func _init(seed: int = 0) -> void:
	_state = seed & MASK32

## 等价于 TS 的 `Math.imul(a, b) >>> 0`（低 32 位，无符号）
static func imul32(a: int, b: int) -> int:
	var a0: int = a & 0xFFFF
	var a1: int = (a >> 16) & 0xFFFF
	var b0: int = b & 0xFFFF
	var b1: int = (b >> 16) & 0xFFFF
	var lo: int = a0 * b0                      # < 2³²
	var mid: int = (a0 * b1 + a1 * b0) & 0xFFFF  # 只需要它的低 16 位（更高位超出 2³²）
	return (lo + (mid << 16)) & MASK32

## 取下一个 **精确的 32 位整数**（`[0, 2³²)` 里的那个分子）。
##
## ⚠️ 为什么必须有这个函数：**Godot 标准版的 `float` 是 32 位单精度**，而 TS 是 64 位 double
## ⇒ 拿浮点去比"逐字节相同"永远会有末位漂移（我第一版就是这么误判成 FAIL 的）。
## 而这个 RNG 的输出本质是 `u32 / 2³²` ⇒ **比 u32 才是真正的逐字节对照**。
func next_u32() -> int:
	_state = (_state + 0x6d2b79f5) & MASK32
	var t: int = _state
	t = imul32(t ^ (t >> 15), t | 1)
	t = t ^ ((t + imul32(t ^ (t >> 7), t | 61)) & MASK32)
	return (t ^ (t >> 14)) & MASK32

## 取下一个 [0, 1) 的数（等价于 TS 里那个闭包的一次调用）
func next() -> float:
	return float(next_u32()) / 4294967296.0

## 一次取 n 个（对照脚本用；生产代码里也应该尽量一次取一批，语义与逐个 next() 相同）
func take(n: int) -> Array[float]:
	var out: Array[float] = []
	for i in range(n):
		out.append(next())
	return out
