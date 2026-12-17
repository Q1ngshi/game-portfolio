## 背景演出导演（v212）：15 分钟一轮的星空 / 星云时间轴
##
## 结构（每轮 900 秒）：
##   1 星空 45s
##   2 A45 → B50 → C40      （A=从星空渗入，B=高潮，C=退回）
##   1 星空 45s
##   3 A45 → B50 → C40
##   … 5 个特殊场景依次，中间强制插 1
##
## 为什么 A 要 45 秒：短了像闪屏，长了像卡住。
## 为什么中间插 1：星空是"换气口"，五个特殊连播会腻。
##
## 这个脚本只管"数据与状态"（可断言）；画面由 bg_show.gd 照着它画。
class_name BgDirector
extends RefCounted

const STAR_SEC: float = 40.0      # 2 个 20s 循环
const A_SEC: float = 60.0         # 3 个循环
const B_SEC: float = 80.0         # 4 个循环
const C_SEC: float = 60.0         # 3 个循环
const SPECIAL_TOTAL: float = A_SEC + B_SEC + C_SEC      # 135
const CYCLE_PER_SPECIAL: float = STAR_SEC + SPECIAL_TOTAL  # 180
const ORDER: Array = [2, 3, 4, 5, 6]
const CYCLE: float = CYCLE_PER_SPECIAL * 5               # 900

var t: float = 0.0
var auto_loop: bool = true
var in_battle: bool = false       # 战斗中压强度：不放大高潮
var order: Array = ORDER.duplicate()

## 返回当前槽位：{kind:"star"/"special", id, phase:"star"/"A"/"B"/"C", local, alpha, speed}
func slot_at(tt: float) -> Dictionary:
	var x: float = fposmod(tt, CYCLE)
	var idx: int = int(x / CYCLE_PER_SPECIAL)
	var local: float = x - float(idx) * CYCLE_PER_SPECIAL
	var id: int = int(order[idx % order.size()])

	if local < STAR_SEC:
		return {"kind": "star", "id": 1, "phase": "star", "local": local,
			"alpha": 0.0, "speed": 1.0}

	var s: float = local - STAR_SEC
	if s < A_SEC:
		var k: float = s / A_SEC
		return {"kind": "special", "id": id, "phase": "A", "local": s,
			"alpha": _ease_in(k), "speed": lerpf(1.0, 2.0, k)}
	if s < A_SEC + B_SEC:
		var k2: float = (s - A_SEC) / B_SEC
		return {"kind": "special", "id": id, "phase": "B", "local": s - A_SEC,
			"alpha": 1.0, "speed": 3.0 + 0.35 * sin(k2 * TAU * 4.0)}
	var k3: float = (s - A_SEC - B_SEC) / C_SEC
	return {"kind": "special", "id": id, "phase": "C", "local": s - A_SEC - B_SEC,
		"alpha": 1.0 - _ease_in(k3), "speed": lerpf(2.0, 1.0, k3)}


func _ease_in(k: float) -> float:
	var c: float = clampf(k, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)          # smoothstep：两头慢，中间快


## 画面强度：战斗中把高潮压到 0.55，不让背景抢飘字/震屏的戏
func visual_alpha(tt: float) -> float:
	var s: Dictionary = slot_at(tt)
	var a: float = float(s["alpha"])
	if in_battle and String(s["phase"]) == "B":
		return a * 0.55
	return a


## 高潮底图的强度：B 段满、A 段后 30% 渐入、C 段前 30% 渐出
func climax_alpha(tt: float) -> float:
	var s2: Dictionary = slot_at(tt)
	var ph: String = String(s2["phase"])
	var local: float = float(s2["local"])
	if ph == "B":
		return 1.0 if auto_loop else 1.0
	if ph == "A":
		var tail: float = A_SEC * 0.30
		if local < A_SEC - tail:
			return 0.0
		return _ease_in((local - (A_SEC - tail)) / tail)
	if ph == "C":
		var head: float = C_SEC * 0.30
		if local > head:
			return 0.0
		return 1.0 - _ease_in(local / head)
	return 0.0


func speed(tt: float) -> float:
	return float(slot_at(tt)["speed"])


func special_id(tt: float) -> int:
	return int(slot_at(tt)["id"])


func phase(tt: float) -> String:
	return String(slot_at(tt)["phase"])


## 下一段变化的时间点（给 UI/日志用）
func next_boundary(tt: float) -> float:
	var x: float = fposmod(tt, CYCLE)
	var local: float = fmod(x, CYCLE_PER_SPECIAL)
	if local < STAR_SEC:
		return tt + (STAR_SEC - local)
	var s: float = local - STAR_SEC
	if s < A_SEC:
		return tt + (A_SEC - s)
	if s < A_SEC + B_SEC:
		return tt + (A_SEC + B_SEC - s)
	return tt + (SPECIAL_TOTAL - s)
