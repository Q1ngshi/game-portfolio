extends RefCounted
class_name Damage
##
## `src/core/damage.ts` 的 GDScript 移植 —— **四乘区伤害管线**（主创钉死的唯一权威公式）。
##
##   最终伤害 = C' × M' × F × X        （设定 02 §1.1）
##     C' = 基础符数 + Σ加算符数
##     M' = 1 + Σ加算倍率
##     F  = 2^(番+2)  —— 番数独立乘区，**只按最高的那个役种**算
##     X  = Π(X倍率)  —— 连乘，只可能来自传说芯片与 X 型专精
##
## 结算顺序定死（02 §1.2）：① 牌型 → C 与最高番 N ② C' = C + Σ加符 ③ M' = 1 + Σ加倍率
## ④ F = 2^(N+2) ⑤ X = ΠX ⑥ 伤害 = C'×M'×F×X（**只在最后一步**四舍五入，.5 进位）
##
## ⚠️ 这一层算的是「**扣血的伤害**」，**不是**日麻的支付点数 —— 两个数字谁也不许拿另一个当输入 ✗。
## 本文件因此**不引用** `Payment` / `Punish`（那是查表用的另一条线 ✓）。
##
## ## 移植时的三个决定（都写清楚，免得以后被"优化"掉 ✗）
##   1. TS 用 BigInt 做精确乘除 ⇒ GDScript 也用 **BigInt 语义的自实现**（见 `_bigMul` / `_roundHalfUp`）：
##      GDScript 没有 BigInt ✗，但这里的数字有上界（符×倍率×2^15×倍率 ✓ 远小于 2⁶³ ✓），
##      所以用 int64 精确算、只在**没有除法**的前提下 ✓ —— 除法那一步单独实现成整数四舍五入 ✓。
##   2. 判定（judge）用 **`Callable`** 原样搬 ✓（`Array[Dictionary]` 里放 `judge` 键 ✓）。
##   3. `AdditiveSource` 恒为 ×1.0 —— 这条是**运行时锁**（铁律 2）✓：
##      哪怕有人往加算条目的覆盖值里硬塞 `xMpm`，这里也**不读它** ✓。

const MAX_SPEC_TRIGGERS_PER_HAND := 3
const MAX_CHIP_TRIGGERS_PER_HAND := 5

const ZERO_EFFECT := {"additive": true, "addFu": 0, "addMpm": 0}

## 叠加若干效果（专精三阶升级是**叠加**不是覆盖 ✓）
## 加算族恒无 X ✓；乘算族的 X 连乘后取整（与原实现 `Math.round(xMpm)` 一致 ✓）
static func sumEffects(effects: Array) -> Dictionary:
	var add_fu := 0
	var add_mpm := 0
	var x_mpm := 1000
	var has_x := false
	for effect in effects:
		add_fu += int(effect["addFu"])
		add_mpm += int(effect["addMpm"])
		if effect["additive"] == false:
			has_x = true
			# ⚠️ 原实现是 `(xMpm * effect.xMpm) / 1000` 用浮点再 round ✓ —— 这里保持同样的取整语义
			x_mpm = int(round(float(x_mpm) * float(int(effect["xMpm"])) / 1000.0))
	if not has_x:
		return {"additive": true, "addFu": add_fu, "addMpm": add_mpm}
	return {"additive": false, "addFu": add_fu, "addMpm": add_mpm, "xMpm": x_mpm}

## ④ 番数乘区取谁：**最高的那个役种**的番数（不是合计、也不是宝牌 ✓）
## 例：[[断幺九 1番, 门前清自摸和 1番]] 取 1（F=8），**不是** 2（F=16）✓
static func majorHanOf(yaku: Array) -> Dictionary:
	var han := 0
	var source := ""
	for hit in yaku:
		var h := int(hit.get("han", 0))
		if h > han:
			han = h
			source = str(hit.get("name", ""))
	return {"han": han, "source": source}

## 把一次触发记成记录（命中与被丢弃共用同一形状 ✓）
## ⚠️ **X 只认乘算族的条目**：以 `source.effect.additive` 为准 ✓ ——
## 加算型条目恒 ×1.0，硬塞 xMpm 也读不到（铁律 2 的运行时兜底 ✓）
static func recordOf(source: Dictionary, match: Dictionary) -> Dictionary:
	var effect: Dictionary = match.get("effect", source["effect"])
	var x_mpm := 1000
	if source["effect"]["additive"] == false:
		x_mpm = int(effect["xMpm"]) if effect.has("xMpm") else 1000
	return {
		"id": source["id"], "name": source["name"], "kind": source["kind"],
		"tierLabel": source.get("tierLabel", ""),
		"reason": str(match.get("text", "")),
		"addFu": int(effect["addFu"]), "addMpm": int(effect["addMpm"]), "xMpm": x_mpm,
	}

## 触发记录的乘区贡献（**被丢弃的触发一律不参与** ✓）
## X 从 ×1.0 起，每条乘算触发除一次 1000 ⇒ 循环结束时它就是 `X × 1000` ✓
static func contributionOf(records: Array) -> Dictionary:
	var add_fu := 0
	var add_mpm := 0
	var x_mpm := 1000
	for record in records:
		add_fu += int(record["addFu"])
		add_mpm += int(record["addMpm"])
		x_mpm = int(round(float(x_mpm) * float(int(record["xMpm"])) / 1000.0))
	return {"addFu": add_fu, "addMpm": add_mpm, "xMpm": x_mpm}

## 四舍五入（.5 进位）的**整数**除法 ⇔ `(2·num + den) / (2·den)` 向下取整 ✓
## 这就是原实现 `roundHalfUp(num: bigint, den: bigint)` 的等价物（分母恒正 ✓）
static func roundHalfUp(num: int, den: int) -> int:
	return (2 * num + den) / (2 * den)

## 一次和牌的伤害结算（六步严格按定死的顺序 ✓）
## `ctx`：fu:int、yaku:Array（每项 {han, name} ✓，其余字段判定自己用 ✓）
## `sources`：Array[Dictionary]，每项 {id, name, kind:"spec"/"chip", tierLabel, effect, judge:Callable}
## `options`：suppressedBy:Array、maxSpecTriggers:int、maxChipTriggers:int
static func resolveDamage(ctx: Dictionary, sources: Array, options: Dictionary = {}) -> Dictionary:
	var suppressed_by: Array = options.get("suppressedBy", [])
	var max_spec: int = options.get("maxSpecTriggers", MAX_SPEC_TRIGGERS_PER_HAND)
	var max_chip: int = options.get("maxChipTriggers", MAX_CHIP_TRIGGERS_PER_HAND)

	# ① 基础符数 C 与最高番数 N
	var base_fu: int = ctx.get("fu", 0)
	var major := majorHanOf(ctx.get("yaku", []))

	# 触发判定：按 sources 顺序问「这一手你成立吗」；同一条目只算一次；
	# 专精与芯片**各自**一个池子；池满记 over-cap（铁律 1，必须可观察 ✓）；被压制记 suppressed（铁律 3 ✓）
	var triggered: Array = []
	var dropped: Array = []
	var seen := {}
	var spec_count := 0
	var chip_count := 0
	for source in sources:
		var id: String = source["id"]
		if seen.has(id):
			continue
		var judge: Callable = source["judge"]
		var match = judge.call(ctx)
		if match == null:
			continue
		seen[id] = true
		var record := recordOf(source, match)
		if suppressed_by.size() > 0:
			var d1 := record.duplicate()
			d1["dropReason"] = "suppressed"
			dropped.append(d1)
			continue
		if source["kind"] == "spec" and spec_count >= max_spec:
			var d2 := record.duplicate()
			d2["dropReason"] = "over-cap"
			dropped.append(d2)
			continue
		if source["kind"] == "chip" and chip_count >= max_chip:
			var d3 := record.duplicate()
			d3["dropReason"] = "over-cap"
			dropped.append(d3)
			continue
		if source["kind"] == "spec":
			spec_count += 1
		else:
			chip_count += 1
		triggered.append(record)

	# ② C' = C + Σ加符 ／ ③ M' = 1 + Σ加倍率 ／ ⑤ X = ΠX
	var contrib := contributionOf(triggered)
	var fu_factor: int = base_fu + int(contrib["addFu"])
	var mult_mpm: int = 1000 + int(contrib["addMpm"])
	var x_mpm: int = int(contrib["xMpm"])

	# ④ F = 2^(N+2)
	var han_factor: int = int(pow(2, int(major["han"]) + 2))

	# ⑥ 伤害 = C' × M' × F × X —— 全程整数、只在最后一步取整 ✓
	# 分母是常量 1000²（M' 与 X 都是千分比整数，各要除一次 1000 ✓）
	var num: int = fu_factor * mult_mpm * han_factor * x_mpm
	var den: int = 1000 * 1000
	var rounded := roundHalfUp(num, den)

	return {
		"baseFu": base_fu, "addedFu": contrib["addFu"], "fuFactor": fu_factor,
		"addedMpm": contrib["addMpm"], "multMpm": mult_mpm, "multFactor": float(mult_mpm) / 1000.0,
		"han": major["han"], "hanSource": major["source"], "hanFactor": han_factor,
		"xMpm": x_mpm, "xFactor": float(x_mpm) / 1000.0,
		"exact": float(num) / float(den),
		"rational": {"num": str(num), "den": str(den)},
		"damage": rounded,
		"triggered": triggered, "dropped": dropped,
		"triggeredCount": triggered.size(), "specTriggered": spec_count, "chipTriggered": chip_count,
		"suppressedBy": suppressed_by,
	}

## 战报/沙盘的一行摘要（给人看，不参与计算 ✓）
static func describeDamage(result: Dictionary) -> String:
	var major: String = "无役" if result["hanSource"] == "" else str(result["hanSource"])
	return "C'=%d（%d+%d符） × M'=%.3f × F=2^(%d+2)=%d（%s） × X=%.3f = %d" % [
		result["fuFactor"], result["baseFu"], result["addedFu"],
		float(result["multMpm"]) / 1000.0,
		result["han"], result["hanFactor"], major,
		float(result["xMpm"]) / 1000.0, result["damage"],
	]
