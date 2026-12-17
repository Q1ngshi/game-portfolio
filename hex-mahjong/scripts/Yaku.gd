extends RefCounted
class_name Yaku
##
## `src/core/yaku.ts` 的 GDScript 移植 —— **分段搬**（文件 236 行 ✓）。
##
## 这一段：**符与平和用到的那组纯判定**（原文 41-93 行 ✓）：
##   `isConcealed` / `allTilesCounts` / `meldSets` / `concealedTripletCount` /
##   `isSuuankouTanki` / **`isPinfu`** / `isYakuhaiPair`
##
## ⚠️ 为什么先搬这一段：`Score.fuBreakdown` 里 `isPinfu` 目前是**注入的 Callable**
## （第 17 轮为了不等 `yaku.ts` 而做的妥协 ✓）⇒ 这一段搬完，就能把它换成**真实现** ✓，
## 那处依赖注入就消掉了 ✓✓（下一轮做这件事 ✓）。
##
## 数据形状（GDScript 没有 TS 的 interface ⇒ 一律用 Dictionary ✓，与 `Score.gd` 一致 ✓）：
##   shape: {shape:"standard", sets:[{type:"run"/"pon"/"kan", start:kind}], winSet:int(-1=没有), pair:kind, wait:String}
##   ctx:   {melds:Array, isTsumo:bool, seatWind:int, roundWind:int}
##   meld:  {type:"run"/"pon"/"kan", start:kind, concealed:bool}
##
## ⚠️ `winSet` 的"没有"用 **-1** 表示（TS 是 `null` ✓）—— 合法的 winSet 是 0..3 ✓，
##   所以 -1 不会和真值撞车 ✓（这是第 18 轮那个"哨兵撞默认值"教训的正用法 ✓）。

## 门前清：没有任何副露 ✓
static func isConcealed(melds: Array) -> bool:
	return melds.is_empty()

## 手牌 + 副露的**完整计数**（断幺九 / 宝牌 / 混一色这类"看全部牌"的判定用它 ✓）
static func allTilesCounts(handCounts: Array, melds: Array) -> Array:
	var all := handCounts.duplicate()
	for meld in melds:
		var start: int = int(meld["start"])
		if meld["type"] == "run":
			all[start] += 1
			all[start + 1] += 1
			all[start + 2] += 1
		else:
			all[start] += 4 if meld["type"] == "kan" else 3
	return all

## 副露 → 面子形状（原文 `meldSets` ✓）
static func meldSets(melds: Array) -> Array:
	var out: Array = []
	for meld in melds:
		out.append({"type": meld["type"], "start": int(meld["start"])})
	return out

## 暗刻数：手牌里的刻子（**荣和补齐的那组算明刻** ✓）+ 暗杠 ✓
static func concealedTripletCount(shape: Dictionary, melds: Array, is_tsumo: bool) -> int:
	var count := 0
	var sets: Array = shape.get("sets", [])
	var win_set: int = shape.get("winSet", -1)
	for index in range(sets.size()):
		var set_data: Dictionary = sets[index]
		if set_data["type"] == "run":
			continue
		if win_set == index and not is_tsumo:
			continue                      # 荣和的那组不算暗刻 ✓
		count += 1
	for meld in melds:
		if meld["type"] != "run" and bool(meld.get("concealed", false)):
			count += 1
	return count

## 四暗刻单骑：4 组暗刻 + 和牌张正好是那一对将 ✓（`winSet == -1` ⇔ 原文 `winSet === null` ✓）
static func isSuuankouTanki(shape: Dictionary, melds: Array, is_tsumo: bool) -> bool:
	return concealedTripletCount(shape, melds, is_tsumo) == 4 and int(shape.get("winSet", -1)) == -1

## 平和条件：门前 + 全顺子 + 将非役牌 + **两面听** ✓（原文三行 ✓）
static func isPinfu(shape: Dictionary, ctx: Dictionary) -> bool:
	var sets: Array = shape.get("sets", [])
	for set_data in sets:
		if set_data["type"] != "run":
			return false
	if isYakuhaiPair(int(shape.get("pair", -1)), ctx):
		return false
	return str(shape.get("wait", "")) == "ryanmen"

## 役牌将：三元牌 **或** 自风 **或** 场风 ✓
static func isYakuhaiPair(kind: int, ctx: Dictionary) -> bool:
	return Tiles.isDragon(kind) or kind == int(ctx.get("seatWind", -1)) or kind == int(ctx.get("roundWind", -1))

# ── 第 2 段：一杯口/二杯口 + 役牌 + 役的构造（原文 102-133 行）──────────────

## 一杯口 / 二杯口：数「有几组完全相同的顺子**成对**」✓
##
## ⚠️ 原文特意点名的坑：**不能数"重复次数"** ✗ —— `123m×3 + 456m` 里 123 出现 3 次，
## 但只构成 **1 对**（多出来那张没有伴 ✓）⇒ 算一杯口；`123m×2 + 456m×2` 才是两对 ⇒ 二杯口 ✓。
## 所以是 **Σ floor(次数/2)** ✓，不是取最大重复次数 ✓。
static func duplicateRunPairs(shape: Dictionary) -> int:
	var counts := {}
	for set_data in shape.get("sets", []):
		if set_data["type"] != "run":
			continue
		var start: int = int(set_data["start"])
		counts[start] = int(counts.get(start, 0)) + 1
	var pairs := 0
	for n in counts.values():
		pairs += int(n) / 2          # 整数除法 = floor ✓（n 恒 ≥ 0 ✓）
	return pairs

## 役牌的刻子（白/发/中/场风/自风 ✓）
##
## ⚠️ 一组刻子可能产出**多条**役 ✓：东风刻子当场风**又**当自风时 ⇒ `场风 东` + `自风 东` **两条** ✓
## （日麻里这是"连风牌"算两番的规则来源 ✓）。
static func yakuhaiHits(sets: Array, ctx: Dictionary) -> Array:
	var hits: Array = []
	for set_data in sets:
		if set_data["type"] == "run":
			continue
		var kind: int = int(set_data["start"])
		if kind == Tiles.HAKU:
			hits.append(yaku("yakuhai-haku", "役牌 白", 1))
		if kind == Tiles.HATSU:
			hits.append(yaku("yakuhai-hatsu", "役牌 发", 1))
		if kind == Tiles.CHUN:
			hits.append(yaku("yakuhai-chun", "役牌 中", 1))
		if kind == int(ctx.get("roundWind", -1)):
			hits.append(yaku("yakuhai-round", "场风 %s" % Tiles.kindName(kind), 1))
		if kind == int(ctx.get("seatWind", -1)):
			hits.append(yaku("yakuhai-seat", "自风 %s" % Tiles.kindName(kind), 1))
	return hits

## 造一条役 ✓（役满 ⇒ `han = 13 × 倍率` ✓ 且 `yakuman = true` ✓）
static func yaku(id: String, name: String, han: int, yakumanMultiplier: int = 0) -> Dictionary:
	if yakumanMultiplier > 0:
		return {"id": id, "name": name, "han": 13 * yakumanMultiplier, "yakuman": true,
			"yakumanMultiplier": yakumanMultiplier}
	return {"id": id, "name": name, "han": han, "yakuman": false}

# ── 第 3 段：番数合计（原文 221-228 行）──────────────────────────────────
#
# ⚠️ 本段只搬这两个**零依赖**的纯函数 ✓。原文的第三个 `doraHan`(L231 ✓) **不搬** ✗ ——
# 它依赖 `countDora`（**不在 `yaku.ts` 里** ✗，来自别的模块 ✓，我还没搬 ✓）
# ⇒ 按"不半搬"的规矩留到 `countDora` 到位后再做 ✓（已记进进度文件 ✓）。

## 役种番数合计（**不含宝牌** ✓）
## ⚠️ 注意它和 `Damage.majorHanOf` 是**两件事** ✓：
##   这里是**求和**（`断幺九1 + 平和1 = 2` ✓）✓；`majorHanOf` 取的是**最高的那个役**（= 1 ✓）
##   —— 后者用于 `F = 2^(番+2)` 那个乘区 ✓（主创定的口径 ✓），别混 ✗。
static func sumHan(hits: Array) -> int:
	var total := 0
	for hit in hits:
		total += int(hit["han"])
	return total

## 役满倍数合计 ✓ —— ⚠️ **普通役贡献 0** ✓（原文 `hit.yakumanMultiplier ?? 0` ✓）
static func sumYakumanMultiplier(hits: Array) -> int:
	var total := 0
	for hit in hits:
		total += int(hit.get("yakumanMultiplier", 0))
	return total

# ── 第 4 段：宝牌（原文 `agari.ts` 的 `countDora` L286 + 本文件的 `doraHan` L231）──
#
# ⚠️ 第 24 轮我**主动跳过**了 `doraHan`（它依赖的 `countDora` 不在 `yaku.ts` 里 ✓）
# ⇒ 这一轮把 `countDora` 搬过来、把这个洞补上 ✓✓（依赖的 `doraKindFromIndicator` 第 3 轮就在 ✓）。

## 宝牌计数：指示牌 → 实际宝牌，手里有几张算几番 ✓
## ⚠️ 语义是**对每张指示牌各数一次** ✓（两张相同的指示牌 ⇒ 同一种宝牌数两遍 ✓，见对照 ✓）
static func countDora(handCounts: Array, indicators: Array) -> int:
	var dora := 0
	for indicator in indicators:
		dora += int(handCounts[Tiles.doraKindFromIndicator(int(indicator))])
	return dora

## 宝牌番数：**表宝牌 + 赤宝牌** ✓（宝牌不算役，只是加番 ✓）
## `ctx`：{handCounts:Array, melds:Array, doraIndicators:Array, redFives:int, config:{akadora:bool}}
## ⚠️ 赤宝牌只在 `config.akadora` 为真时计入 ✓（规则开关 ✓，不是"有赤就算"✗）
static func doraHan(ctx: Dictionary) -> int:
	var all := allTilesCounts(ctx.get("handCounts", []), ctx.get("melds", []))
	var han := countDora(all, ctx.get("doraIndicators", []))
	var config: Dictionary = ctx.get("config", {})
	if bool(config.get("akadora", false)):
		han += int(ctx.get("redFives", 0))
	return han
