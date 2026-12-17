extends RefCounted
class_name Punish
##
## `src/core/punish.ts` 的 GDScript 移植 —— 胡牌惩罚：**把点数变成"洗几张 / 拆几副"的计划**。
##
## 这一层**不动任何状态**（不碰牌山、不碰手牌 ✓）⇒ 可以逐条对着设定表做精确对照 ✓。
## 两条设定原则决定了它的形状（原文照抄）：
##   ① 伤害只负责扣血（§3.1）—— 惩罚与伤害是两条独立的线 ✓
##   ② 听牌/立直只决定**优先洗谁**与**上限**，不主动放大惩罚（§3.1）✓
##
## ⚠️ 与 TS 的唯一实现差异：`Number.POSITIVE_INFINITY` → GDScript 的 `INF`（float 常量 ✓）。
## 其余（表的每一行、截断顺序、浪费量的算法）逐行对应 ✓。

const HAND_SIZE_MAX := 13

## 设定 §3.2 的洗牌数量表，**逐行照抄**（顺序即区间；最后一行是 36000 以上/役满）。
## ⚠️ 表里没写"1000 以下"这一档，但内核给得出来（1 番 30 符 = 960，且 score.ts 不做雀魂的 100 取整）
## ⇒ 这里显式把"1000 以下"按第一档处理：小胡也洗 1 张，而不是 0 张（0 张 = 小胡完全没惩罚，与 §3.1 相悖 ✓）。
## 这一条是**实现补的**，不是设定原文 —— 改数值时记得回看这句 ✓。
const SHUFFLE_TABLE: Array[Dictionary] = [
	{"min": 0, "base": 1, "tenpaiCap": 2},
	{"min": 1000, "base": 1, "tenpaiCap": 2},
	{"min": 2000, "base": 1, "tenpaiCap": 2},
	{"min": 4000, "base": 2, "tenpaiCap": 4},
	{"min": 8000, "base": 3, "tenpaiCap": 5},
	{"min": 12000, "base": 4, "tenpaiCap": 6},
	{"min": 18000, "base": 5, "tenpaiCap": 7},
	{"min": 24000, "base": 6, "tenpaiCap": 8},
	{"min": 36000, "base": 8, "tenpaiCap": 10},
]

## 查表：某个支付点数落在哪一行（取"最后一个 min <= payment"的行 ✓）
static func shuffleRowFor(payment: int) -> Dictionary:
	var found: Dictionary = SHUFFLE_TABLE[0]
	for row in SHUFFLE_TABLE:
		if payment >= int(row["min"]):
			found = row
	return found

## 这一手对这个对手洗几张（含听牌上限截断）
## `input`：payment:int、tenpai:bool、extra:int?、roundUpTo100:bool?
static func shuffleCountFor(input: Dictionary) -> Dictionary:
	var payment: int = input.get("payment", 0)
	# ⚠️ 与 payment.ts 同一个理由：走**纯整数**取整（正数语义与 TS 的 ceil 等价 ✓）
	if input.get("roundUpTo100", false) == true:
		payment = ((payment + 99) / 100) * 100
	var row := shuffleRowFor(payment)
	var extra: int = max(0, input.get("extra", 0))
	var wanted: int = int(row["base"]) + extra
	var tenpai: bool = input.get("tenpai", false)
	# 听牌只给**上限**，不主动放大（§3.1）✓；不听牌 ⇒ 上限无穷 ✓
	var cap: float = float(row["tenpaiCap"]) if tenpai else INF
	var count: int = wanted if not tenpai else min(wanted, int(row["tenpaiCap"]))
	return {"count": count, "cap": cap, "base": int(row["base"])}

## §3.3 的结算顺序，逐条照做（原文的 1/2/3 步 ✓）：
##   1. 先洗手牌：x ≤ n ⇒ 弃 x 补 x、结束不暴击；x > n ⇒ 整手洗回重摸 n 张、r = x − n
##   2. 再拆副露：暴击次数 = floor(r / 3)，每次拆 1 副；r mod 3 浪费
##   3. n 一次性算完（拆副露让手牌变多，**不重新计算**暴击次数）
## 设定没写、但显然为真的两条也显式处理 ✓：
##   · 副露不够时截断 ⇒ `crits` 截到可拆数 `(13-n)/3`，超出记进 `critsWasted`
##   · n = 0（4 副副露）⇒ 手牌没什么可洗，r = x
static func planShuffle(handSize: int, x: int) -> Dictionary:
	assert(handSize >= 0 and handSize <= HAND_SIZE_MAX,
		"planShuffle: 手牌张数必须是 0..%d 的整数，收到 %d" % [HAND_SIZE_MAX, handSize])
	assert(x >= 0, "planShuffle: 洗牌张数必须是非负整数，收到 %d" % x)
	if handSize < 0 or handSize > HAND_SIZE_MAX or x < 0:
		return {"shuffleFromHand": 0, "refill": 0, "handWiped": false, "crits": 0, "critsWasted": 0, "wasted": 0}

	var melds: int = (HAND_SIZE_MAX - handSize) / 3       # 整数除法（n 只能是 1/4/7/10/13 ⇒ 正好整除 ✓）
	var wipe: bool = x > handSize
	var from_hand: int = handSize if wipe else x
	var wanted_crits: int = ((x - handSize) / 3) if wipe else 0
	var crits: int = min(wanted_crits, melds)
	return {
		"shuffleFromHand": from_hand,
		"refill": from_hand,
		"handWiped": wipe,
		"crits": crits,
		"critsWasted": wanted_crits - crits,
		"wasted": ((x - handSize) % 3) if wipe else 0,
	}
