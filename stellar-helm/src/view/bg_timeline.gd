## 背景时间轴（v241）：1-2-1-3-1-4-1-5-1-6 的"常态—特殊"交替序列
##
## 为什么单独成一个纯逻辑模块：
##   时间轴要能在 headless 里断言（时长、顺序、循环、按界面切换），
##   不该和 QuadMesh/shader 绑在一起。渲染层只负责"照单执行"。
##
## 编号含义（沿用用户最初的记法）：
##   1 = 常态星空（calm_a / calm_b 轮着用，避免重复）
##   2..6 = 五个特殊场景（sp_02 / sp_03 / sp_05 / sp_06 / sp_07）
##   注：sp_04 陨石带已按用户要求移除，所以特殊只有 5 个
class_name BgTimeline
extends RefCounted

const CALM_IDS: Array = ["calm_a", "calm_b"]
const SPECIAL_IDS: Array = ["sp_02", "sp_03", "sp_05", "sp_06", "sp_07"]

## 一"格"：1-2-1-3-1-4-1-5-1-6 共 10 段
const PATTERN: Array = [0, 1, 0, 2, 0, 3, 0, 4, 0, 5]

## v302：普通区与特殊区之间**插一张桥接长卷**（用户要的"自然过渡"就是这张图本身）
const BRIDGE_ID: String = "bridge"
const BRIDGE_SEC: float = 3.0

const CALM_SEC: float = 18.0
const SPECIAL_SEC: float = 42.0
const FADE_SEC: float = 1.6

## 一条时间轴：Array of { "id": String, "sec": float }
var entries: Array = []
var index: int = 0
var elapsed: float = 0.0


## 把 PATTERN 展开成实际的 id 序列（常态 id 交替）
static func build_full(pick: Array = PATTERN) -> Array:
	var out: Array = []
	var calm_i: int = 0
	var special_i: int = 0
	for slot in pick:
		var kind: int = int(slot)
		if kind == 0:
			out.append({"id": String(CALM_IDS[calm_i % CALM_IDS.size()]), "sec": CALM_SEC})
			calm_i += 1
		else:
			var sid: String = String(SPECIAL_IDS[(special_i) % SPECIAL_IDS.size()])
			special_i += 1
			out.append({"id": BRIDGE_ID, "sec": BRIDGE_SEC, "phase": "N"})
			out.append({"id": sid, "sec": SPECIAL_SEC})
	return out


## v244：20 分钟长秀（docs/bg-show-plan.md 的 v213 口径）
##   星空 40s → 每个特殊拆 A60 / B80 / C60 → 再星空 40s → ...
##   5 场 = 5 × (40 + 200) = 1200s
const SHOW_CALM_SEC: float = 40.0
const SHOW_A_SEC: float = 60.0
const SHOW_B_SEC: float = 80.0
const SHOW_C_SEC: float = 60.0


static func build_show() -> Array:
	var out: Array = []
	var calm_i: int = 0
	for k in range(SPECIAL_IDS.size()):
		out.append({"id": String(CALM_IDS[calm_i % CALM_IDS.size()]),
			"sec": SHOW_CALM_SEC, "phase": "N"})
		calm_i += 1
		var sid: String = String(SPECIAL_IDS[k])
		out.append({"id": BRIDGE_ID, "sec": BRIDGE_SEC, "phase": "N"})
		out.append({"id": sid, "sec": SHOW_A_SEC, "phase": "A"})
		out.append({"id": sid, "sec": SHOW_B_SEC, "phase": "B"})
		out.append({"id": sid, "sec": SHOW_C_SEC, "phase": "C"})
	return out


## 战斗：只要常态，节奏快一点（打斗时不该被大场景抢戏）
static func build_combat() -> Array:
	return [
		{"id": "calm_a", "sec": 24.0},
		{"id": "calm_b", "sec": 24.0},
	]


## 经营：常态 + 少量特殊（看板时间长，偶尔给一点远景变化）
static func build_manage() -> Array:
	return [
		{"id": "calm_b", "sec": 30.0},
		{"id": "sp_06", "sec": 26.0},
		{"id": "calm_a", "sec": 30.0},
		{"id": "sp_07", "sec": 26.0},
	]


## 按界面编号取时间轴（0 战斗 / 2 经营 / 4 航行）
static func for_iface(iface: int) -> Array:
	match iface:
		0:
			return build_combat()
		2:
			return build_manage()
		_:
			return build_show()


## 总时长（秒）——用来算"一轮秀多久"
static func total_seconds(list: Array) -> float:
	var s: float = 0.0
	for e in list:
		s += float(e.get("sec", 0.0))
	return s


func setup(list: Array, start_index: int = 0) -> void:
	entries = list.duplicate(true)
	index = clampi(start_index, 0, maxi(0, entries.size() - 1))
	elapsed = 0.0


func size() -> int:
	return entries.size()


func current_id() -> String:
	if entries.is_empty():
		return ""
	return String(entries[index % entries.size()]["id"])


func current_phase() -> String:
	if entries.is_empty():
		return "N"
	return String(entries[index % entries.size()].get("phase", "N"))


func current_sec() -> float:
	if entries.is_empty():
		return 0.0
	return float(entries[index % entries.size()]["sec"])


func next_id() -> String:
	if entries.is_empty():
		return ""
	return String(entries[(index + 1) % entries.size()]["id"])


## 推进时间；返回 true 表示"该换下一段了"（由渲染层去做淡化）
func tick(dt: float) -> bool:
	if entries.is_empty():
		return false
	elapsed += dt
	if elapsed >= current_sec():
		var overflow: float = elapsed - current_sec()
		index = (index + 1) % entries.size()
		elapsed = clampf(overflow, 0.0, 0.001)   # 不留大尾巴，避免连跳
		return true
	return false


## 本段已走的比例 0..1
func progress() -> float:
	var d: float = maxf(0.001, current_sec())
	return clampf(elapsed / d, 0.0, 1.0)
