extends RefCounted
class_name Score
##
## `src/core/score.ts` 的 GDScript 移植 —— **分段搬**（文件 366 行，一轮搬不完 ⇒ 按段来 ✓）。
##
## 这一段：**面子符数 `setFu`**（`score.ts` 第 98-102 行 ✓）。
## 它依赖的 `isOrphan` 在第 3 轮已随 `Tiles.gd` 搬过来了 ✓ ⇒ 直接复用，不重写 ✓。
##
## 原文的语义（逐字对照）：
##     orphan = isOrphan(kind)                        # 幺九牌 = 老头牌 + 字牌
##     isKan  ? (closed ? (orphan ? 32 : 16) : (orphan ? 16 : 8))
##            : (closed ? (orphan ?  8 :  4) : (orphan ?  4 : 2))
## 即：明刻 2 / 暗刻 4（幺九翻倍）、明杠 8 / 暗杠 16（幺九翻倍）✓
##
## ⚠️ 这个模块**只放已搬过来的段**；下一段（进位规则 `roundUpFu` / `computeFu` /
## 点数 `basePoints` 与满贯线 ✓）到了再往这里加 ✓ —— 一次一段，每段都有对照 ✓。

## 一组面子的符数（`closed` = 暗刻/暗杠；`isKan` = 杠）
static func setFu(kind: int, closed: bool, isKan: bool) -> int:
	var orphan := Tiles.isOrphan(kind)
	if isKan:
		if closed:
			return 32 if orphan else 16
		return 16 if orphan else 8
	if closed:
		return 8 if orphan else 4
	return 4 if orphan else 2

# ── 第 2 段：进位规则与明细（原文 112-181 行）──────────────────────────────

## 四条特例的中文说明（原文 `FU_SPECIAL_LABEL` ✓，一字不改 ✓）
const FU_SPECIAL_LABEL := {
	"kokushi": "国士无双是役满，不看符（符数固定 0）",
	"chiitoitsu": "七对子固定 25 符（不参与进位，也不叠加自摸 / 门清 / 待ち 的符）",
	"kuipinfu": "食平和：副露只有底符 20 符，按规则抬到 30 符",
	"pinfu-tsumo": "平和自摸：不吃自摸的 2 符（固定 20 符）",
}

## 待ち的加符 label（两面 / 双碰不加符 ⇒ 不在表里 ✓）
const WAIT_FU_LABEL := {"kanchan": "嵌张待ち", "penchan": "边张待ち", "tanki": "单骑待ち"}

## **唯一一处**把「进位前合计」变成「进位后结论」的地方 ✓（原文的原话 ✓）
## 四个特例两两互斥：国士 0 ✓ / 七对子 25 ✓ / 食平和 30 ✓ / 其余（含平和自摸 ✓ 与无特例 ✓）按 10 进位 ✓
## ⚠️ 取整用**纯整数** `((raw + 9) / 10) * 10`（正数语义与原文 `Math.ceil(raw/10)*10` 等价 ✓ 且不碰浮点 ✓）
static func fuTotalOf(rawTotal: int, special: String) -> int:
	match special:
		"kokushi":
			return 0
		"chiitoitsu":
			return 25
		"kuipinfu":
			return 30
		_:
			return ((rawTotal + 9) / 10) * 10

## 明细合计（原文 `sumFu` ✓）
static func sumFu(items: Array) -> int:
	var total := 0
	for item in items:
		total += int(item["fu"])
	return total

## 明细 + 特例 → 完整结果（合计、进位差、特例说明都在这里补齐 ✓）
static func makeBreakdown(items: Array, special: String) -> Dictionary:
	var raw_total := sumFu(items)
	var total := fuTotalOf(raw_total, special)
	var spec: Variant = null
	if special != "":
		spec = {"id": special, "label": FU_SPECIAL_LABEL[special]}
	return {
		"items": items,
		"rawTotal": raw_total,
		"total": total,
		"rounded": raw_total != total,
		"roundingGain": total - raw_total,
		"special": spec,
	}

## 面子 label 的牌种档：中张 / 幺九 / 字牌（与 `setFu` 的幺九判据是同一把尺子 ✓）
static func fuTierName(kind: int) -> String:
	if Tiles.isHonor(kind):
		return "字牌"
	return "幺九" if Tiles.isTerminal(kind) else "中张"

## 一组刻子/杠的明细条目 ✓（label 格式与原文逐字一致：`${prefix}${档}${面子名} ${牌名}` ✓）
static func setFuItem(id: String, kind: int, closed: bool, isKan: bool, prefix: String = "") -> Dictionary:
	var set_name := ("暗杠" if closed else "明杠") if isKan else ("暗刻" if closed else "明刻")
	return {
		"id": id,
		"label": "%s%s%s %s" % [prefix, fuTierName(kind), set_name, Tiles.kindName(kind)],
		"fu": setFu(kind, closed, isKan),
	}

# ── 第 3 段：点数与满贯线（原文 288-366 行）──────────────────────────────

const YAKUMAN_BASE := 8000

## 满贯线以下各档的基本点（原文 `LIMIT_BASE` ✓）
const LIMIT_BASE := {
	"mangan": 2000, "haneman": 3000, "baiman": 4000,
	"sanbaiman": 6000, "kazoe-yakuman": 8000,
}

## 番数 → 档位（原文的级联顺序**逐条照抄** ✓ —— 顺序就是规则，别重排 ✗）
static func limitFor(totalHan: int, fu: int, kazoeYakuman: bool) -> String:
	if totalHan >= 13 and kazoeYakuman:
		return "kazoe-yakuman"
	if totalHan >= 11:
		return "sanbaiman"
	if totalHan >= 8:
		return "baiman"
	if totalHan >= 6:
		return "haneman"
	if totalHan >= 5:
		return "mangan"
	if totalHan == 4 and fu >= 40:
		return "mangan"
	if totalHan == 3 and fu >= 70:
		return "mangan"
	return "none"

## 基本点。`yakumanMultiplier > 0` 时按役满算（1=役满 / 2=双倍役满 ✓），此时**忽略番符上限表** ✓
static func basePoints(totalHan: int, fu: int, kazoeYakuman: bool, yakumanMultiplier: int = 0) -> Dictionary:
	if yakumanMultiplier > 0:
		return {"base": YAKUMAN_BASE * yakumanMultiplier, "limit": "yakuman"}
	var limit := limitFor(totalHan, fu, kazoeYakuman)
	if limit != "none":
		return {"base": LIMIT_BASE[limit], "limit": limit}
	var raw: int = fu * int(pow(2, 2 + totalHan))
	return {"base": min(raw, 2000), "limit": "none"}

## 结算：番 + 符 → 伤害（`damage = base × 4 × 倍率` ✓）
##
## ⚠️ 与 TS 的一处**有意差异**：原文的 `damageMultiplier` 是浮点（`Math.round(base*4*m)` ✓），
## 这里改成**千分比整数** `damageMpm`（1000 = ×1.0 ✓）⇒ 结果用整数四舍五入算 ✓
## —— 理由与 `payment` 那处一致：能整数就别碰浮点 ✓（`damageMpm=1500` ⇒ ×1.5 ✓ 对照里验了 ✓）。
static func scoreWin(han: int, doraHan: int, fu: int, yakumanMultiplier: int, kazoeYakuman: bool, damageMpm: int = 1000) -> Dictionary:
	var total_han := han + doraHan
	var bp := basePoints(total_han, fu, kazoeYakuman, yakumanMultiplier)
	var base: int = bp["base"]
	var damage := roundHalfUp(base * 4 * damageMpm, 1000)
	return {
		"han": han, "doraHan": doraHan, "totalHan": total_han, "fu": fu,
		"base": base, "damage": damage, "limit": bp["limit"],
		"yakumanMultiplier": yakumanMultiplier,
	}

## 四舍五入（.5 进位）的整数除法（与 `Damage.roundHalfUp` 同一条规则 ✓）
static func roundHalfUp(num: int, den: int) -> int:
	return (2 * num + den) / (2 * den)

## 给 UI 用的档位名（原文 `limitLabel` ✓ 逐字一致 ✓）
static func limitLabel(limit: String) -> String:
	match limit:
		"mangan": return "满贯"
		"haneman": return "跳满"
		"baiman": return "倍满"
		"sanbaiman": return "三倍满"
		"kazoe-yakuman": return "累计役满"
		"yakuman": return "役满"
		_: return ""

# ── 第 4 段：`fuBreakdown` 主体（原文 194-270 行）────────────────────────
#
# ⚠️ **依赖注入**：原文的两个依赖 `Shape`（`core/agari.ts`）与 `isPinfu`（`core/yaku.ts`）
# 还没搬过来 ✓ ⇒ 这里把 `shape` / `ctx` 当**纯数据**收（Dictionary ✓），
# 把 `isPinfu` 当 **Callable** 注入 ✓ —— 逻辑本身逐行照抄 ✓，一处不改 ✓。
# 等 `agari` / `yaku` 搬完，只需把注入的 Callable 换成真实现 ✓，这个函数一个字都不用动 ✓。

## 符的明细分解 —— 和牌结算里「为什么是 40 符」的答案 ✓
## `shape`：{shape:"standard"/"kokushi"/"chiitoitsu", sets:[{type,start,...}], winSet:int, pair:kind, wait:String}
## `ctx`：{melds:Array, isTsumo:bool, seatWind:int, roundWind:int}
## `isPinfuFn` 现在**可选**了 ✓（第 21 轮 `Yaku.isPinfu` 搬完 ⇒ 依赖注入可以消掉 ✓）：
## 不传 ⇒ 用真实现 `Yaku.isPinfu` ✓；传了 ⇒ 用注入的（对照脚本里那几个假实现继续有效 ✓）。
static func fuBreakdown(shape: Dictionary, ctx: Dictionary, isPinfuFn: Variant = null) -> Dictionary:
	var shape_kind: String = str(shape.get("shape", "standard"))
	if shape_kind == "kokushi":
		return makeBreakdown([{"id": "kokushi", "label": "国士无双（役满）不看符", "fu": 0}], "kokushi")
	if shape_kind == "chiitoitsu":
		return makeBreakdown([{"id": "chiitoitsu", "label": "七对子固定 25 符", "fu": 25}], "chiitoitsu")

	var melds: Array = ctx.get("melds", [])
	var is_tsumo: bool = ctx.get("isTsumo", false)
	var menzen := melds.is_empty()
	# 平和判定：优先用注入的实现（对照用 ✓），否则用**真实现** `Yaku.isPinfu` ✓
	var pinfu: bool = false
	if menzen:
		if isPinfuFn != null and isPinfuFn is Callable:
			pinfu = bool(isPinfuFn.call(shape, ctx))
		else:
			pinfu = Yaku.isPinfu(shape, ctx)

	var items: Array = [{"id": "base", "label": "底符", "fu": 20}]
	if menzen and is_tsumo and not pinfu:
		items.append({"id": "menzen-tsumo", "label": "门清自摸", "fu": 2})
	if menzen and not is_tsumo:
		items.append({"id": "menzen-ron", "label": "门清荣和", "fu": 10})

	# 手牌里的面子（⚠️ 荣和补齐的那一组刻子算**明刻** ✓）
	var sets: Array = shape.get("sets", [])
	var win_set: int = shape.get("winSet", -1)
	for index in range(sets.size()):
		var set_data: Dictionary = sets[index]
		if set_data["type"] == "run":
			continue
		var closed: bool = not (win_set == index and not is_tsumo)
		items.append(setFuItem("set-%d" % index, int(set_data["start"]), closed, false))

	# 副露的面子
	for index in range(melds.size()):
		var meld: Dictionary = melds[index]
		if meld["type"] == "run":
			continue
		items.append(setFuItem("meld-%d" % index, int(meld["start"]),
			bool(meld["concealed"]), meld["type"] == "kan", "副露 "))

	# 将的符：役牌 +2；连风（场风 = 自风）各 +2 ⇒ 共 4；三元牌取 max(,2) ✓
	var pair: int = shape.get("pair", -1)
	var pair_fu := 0
	var pair_reasons: Array = []
	if pair == int(ctx.get("roundWind", -1)):
		pair_fu += 2
		pair_reasons.append("场风%s" % Tiles.kindName(pair))
	if pair == int(ctx.get("seatWind", -1)):
		pair_fu += 2
		pair_reasons.append("自风%s" % Tiles.kindName(pair))
	if Tiles.isDragon(pair):
		pair_fu = max(pair_fu, 2)      # ⚠️ 是 max 不是累加 ✓（三元牌恒 2 ✓）
		pair_reasons.append("三元牌")
	if pair_fu > 0:
		items.append({"id": "pair", "label": "雀头（%s）" % "·".join(pair_reasons), "fu": pair_fu})

	# 等待形（两面 / 双碰不在表里 ⇒ 不加符 ✓）
	var wait: String = str(shape.get("wait", ""))
	if WAIT_FU_LABEL.has(wait):
		items.append({"id": "wait-%s" % wait, "label": WAIT_FU_LABEL[wait], "fu": 2})

	# 特例判据放在**明细算完之后** ✓：食平和看的就是「合计是不是只有底符 20」✓
	# 两个特例互斥（!menzen 与 menzen ✓），所以顺序无关紧要 ✓
	var special := ""
	if not menzen and sumFu(items) == 20:
		special = "kuipinfu"
	elif menzen and is_tsumo and pinfu:
		special = "pinfu-tsumo"

	return makeBreakdown(items, special)

## 符计算（对外只给一个数 ✓）—— 它就是明细的 `total`，**不另算一遍** ✓
static func computeFu(shape: Dictionary, ctx: Dictionary, isPinfuFn: Variant = null) -> int:
	return int(fuBreakdown(shape, ctx, isPinfuFn)["total"])
