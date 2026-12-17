extends RefCounted
class_name YakuEval
##
## `src/core/yaku.ts` 的 `evaluateShape`（原文 L144-219 ✓ 76 行）—— **对一种拆法判定役种** ✓。
##
## 「一种拆法」是关键词 ✓：日麻的一手牌可能有多种拆法（`111222333m` 既像三刻子又像三顺子 ✓），
## 引擎对**每一种**拆法各调一次这个函数 ✓，上层再挑分最高的 ✓（那是 `core/engine.ts` 的事 ✓）。
##
## 三条口径（原文写明 ✓，别自作主张改 ✗）：
##   1. **役满优先**：只要役满成立就**只返回役满** ✓（日麻规则：役满不与普通役叠加 ✓）
##      —— 所以下面那段 `if yakumanHits.size() > 0: return yakumanHits` 是**提前返回** ✓，不是漏了后面的役 ✗。
##   2. 返回的 `han` **不含宝牌** ✓（宝牌由 `Yaku.doraHan` 另外算 ✓）。
##   3. 双倍役满要看规则开关 ✓：国士十三面 / 四暗刻单骑 在 `config.doubleYakuman` 为真时才算 ×2 ✓。
##
## ⚠️ 本文件**只放这一件事** ✓（新开文件而不是塞进 `Yaku.gd`：万一写不完也不会弄坏已验过的模块 ✓）。
## 它依赖的九个函数**全部来自已搬并已对照通过的模块** ✓：
## `Yaku.isConcealed / allTilesCounts / meldSets / concealedTripletCount / isSuuankouTanki /
## isPinfu / duplicateRunPairs / yakuhaiHits / yaku` ✓ + `Tiles.isOrphan` ✓。

## `shape`：{shape:"standard"/"kokushi"/"chiitoitsu", sets:Array, winSet:int, pair:int, wait:String,
##           thirteenSided:bool}
## `ctx`：{handCounts:Array, melds:Array, isTsumo:bool, seatWind:int, roundWind:int,
##         config:{doubleYakuman:bool, kuitan:bool, …}}
static func evaluateShape(shape: Dictionary, ctx: Dictionary) -> Array:
	var melds: Array = ctx.get("melds", [])
	var menzen: bool = Yaku.isConcealed(melds)
	var all: Array = Yaku.allTilesCounts(ctx.get("handCounts", []), melds)
	var config: Dictionary = ctx.get("config", {})

	# ---- 国士无双（役满 ✓ 十三面在开关打开时双倍 ✓）----
	if str(shape.get("shape", "")) == "kokushi":
		var thirteen: bool = bool(shape.get("thirteenSided", false))
		var kokushi_mult: int = 2 if (thirteen and bool(config.get("doubleYakuman", false))) else 1
		return [Yaku.yaku("kokushi", "国士无双十三面" if thirteen else "国士无双", 13, kokushi_mult)]

	# ---- 七对子（必然门清 ⇒ 可叠门前清自摸和 ✓；也能叠断幺九 ✓）----
	if str(shape.get("shape", "")) == "chiitoitsu":
		var hits7: Array = [Yaku.yaku("chiitoitsu", "七对子", 2)]
		if bool(ctx.get("isTsumo", false)):
			hits7.append(Yaku.yaku("menzen-tsumo", "门前清自摸和", 1))
		var has_orphan7 := false
		for kind in range(all.size()):
			if int(all[kind]) > 0 and Tiles.isOrphan(kind):
				has_orphan7 = true
				break
		if not has_orphan7:
			hits7.append(Yaku.yaku("tanyao", "断幺九", 1))
		return hits7

	# ---- 标准型 ----
	var sets: Array = []
	for s in shape.get("sets", []):
		sets.append(s)
	for s in Yaku.meldSets(melds):
		sets.append(s)

	var any_orphan := false
	for kind in range(all.size()):
		if int(all[kind]) > 0 and Tiles.isOrphan(kind):
			any_orphan = true
			break

	var is_tsumo: bool = bool(ctx.get("isTsumo", false))
	var win_set: int = int(shape.get("winSet", -1))
	var concealed_triplets: int = Yaku.concealedTripletCount(shape, melds, is_tsumo)
	var all_triplets := true
	for s in sets:
		if s["type"] == "run":
			all_triplets = false
			break

	# 四暗刻：需要**自摸或单骑** ✓（荣和非单骑只算三暗刻 ✓）
	var yakuman_hits: Array = []
	if concealed_triplets == 4 and (is_tsumo or win_set == -1):
		var tanki: bool = Yaku.isSuuankouTanki(shape, melds, is_tsumo)
		var mult: int = 2 if (tanki and bool(config.get("doubleYakuman", false))) else 1
		yakuman_hits.append(Yaku.yaku("suuankou", "四暗刻单骑" if tanki else "四暗刻", 13, mult))
	if yakuman_hits.size() > 0:
		return yakuman_hits            # ⚠️ 役满优先：不与普通役叠加 ✓（这是规则，不是漏写 ✗）

	var hits: Array = []
	# 门前清自摸和
	if menzen and is_tsumo:
		hits.append(Yaku.yaku("menzen-tsumo", "门前清自摸和", 1))
	# 断幺九（副露时需要食断开关 ✓）
	if not any_orphan and (menzen or bool(config.get("kuitan", false))):
		hits.append(Yaku.yaku("tanyao", "断幺九", 1))
	# 平胡
	if menzen and Yaku.isPinfu(shape, ctx):
		hits.append(Yaku.yaku("pinfu", "平胡", 1))
	# 一杯口 / 二杯口（**门前限定** ✓；二杯口不与一杯口叠加 ✓）
	if menzen:
		var pairs: int = Yaku.duplicateRunPairs(shape)
		if pairs >= 2:
			hits.append(Yaku.yaku("ryanpeikou", "二杯口", 3))
		elif pairs == 1:
			hits.append(Yaku.yaku("iipeikou", "一杯口", 1))
	# 役牌（可能多条 ✓）
	for hit in Yaku.yakuhaiHits(sets, ctx):
		hits.append(hit)
	# 対々和
	if all_triplets:
		hits.append(Yaku.yaku("toitoi", "対々和", 2))
	# 三暗刻（四暗刻已在上面提前 return 掉了 ✓）
	if concealed_triplets == 3:
		hits.append(Yaku.yaku("sanankou", "三暗刻", 2))
	return hits
