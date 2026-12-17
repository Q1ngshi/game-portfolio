extends RefCounted
class_name Tiles
##
## `src/core/tiles.ts` 的 GDScript 移植（牌模型：34 牌种 / 136 张牌 / 编码与解析）。
##
## 逐条对照原文，**语义不许改**：
##   牌种 (kind) 0..33：0-8 万、9-17 筒、18-26 索、27-33 字（东南西北白发中）
##   具体牌 (Tile) = kind * 4 + copy，0..135
##   5m/5p/5s（kind 4/13/22）的 **copy 0 是赤宝牌** ⇒ 这三张的 copy 分配顺序是 [1,2,3,0]
##
## ⚠️ 移植时与 TS 的**唯一**差别要写明：
##   TS 用 `throw` 表达非法输入（越界牌种、扣成负数、解析非法字符）。
##   GDScript 没有可捕获的异常体系 ⇒ 这里用 `assert` + `push_error` 表达"不该发生"，
##   行为上等价于"参数非法就是编程错误"，但**不保证**能被 catch（对照脚本里因此不测错误路径）。

const NUM_KINDS := 34
const TILES_PER_KIND := 4

const SUIT_M := 0
const SUIT_P := 9
const SUIT_S := 18
const SUIT_Z := 27

const EAST := 27
const SOUTH := 28
const WEST := 29
const NORTH := 30
const HAKU := 31
const HATSU := 32
const CHUN := 33

const RED_FIVE_KINDS: Array[int] = [4, 13, 22]
const HONOR_NAMES: Array[String] = ["东", "南", "西", "北", "白", "发", "中"]
const SUIT_LETTERS: Array[String] = ["m", "p", "s"]

# ── 基本换算（与 TS 逐行对应）──────────────────────────────────────────────

static func kindOf(tile: int) -> int:
	return tile >> 2

static func copyOf(tile: int) -> int:
	return tile & 3

static func makeTile(kind: int, copy: int = 0) -> int:
	return kind * 4 + copy

static func isRedFive(tile: int) -> bool:
	return copyOf(tile) == 0 and RED_FIVE_KINDS.has(kindOf(tile))

static func suitOf(kind: int) -> int:
	if kind < SUIT_P:
		return 0
	if kind < SUIT_S:
		return 1
	if kind < SUIT_Z:
		return 2
	return 3

static func isHonor(kind: int) -> bool:
	return kind >= SUIT_Z

static func isWind(kind: int) -> bool:
	return kind >= EAST and kind <= NORTH

static func isDragon(kind: int) -> bool:
	return kind >= HAKU and kind <= CHUN

static func rankOf(kind: int) -> int:
	if suitOf(kind) == 3:
		return 0
	return (kind % 9) + 1

static func isTerminal(kind: int) -> bool:
	if suitOf(kind) == 3:
		return false
	var rank := rankOf(kind)
	return rank == 1 or rank == 9

static func isOrphan(kind: int) -> bool:
	return isHonor(kind) or isTerminal(kind)

static func isSimple(kind: int) -> bool:
	return not isOrphan(kind)

## 人类可读：'5m' / '1p' / '9s' / '中'（越界牌种在 TS 里抛错，这里报错并返回空串）
static func kindName(kind: int) -> String:
	if kind < 0 or kind >= NUM_KINDS:
		push_error("kindName: %d 不是合法牌种（应为 0..33）" % kind)
		return ""
	if suitOf(kind) == 3:
		return HONOR_NAMES[kind - SUIT_Z]
	return "%d%s" % [rankOf(kind), SUIT_LETTERS[suitOf(kind)]]

# ── 计数数组（长度 34）────────────────────────────────────────────────────

static func countsOf(tiles: Array[int]) -> Array[int]:
	var counts: Array[int] = []
	counts.resize(NUM_KINDS)
	counts.fill(0)
	for tile in tiles:
		counts[kindOf(tile)] += 1
	return counts

static func tilesOfCounts(counts: Array[int]) -> Array[int]:
	var tiles: Array[int] = []
	for kind in range(NUM_KINDS):
		for i in range(counts[kind]):
			tiles.append(makeTile(kind, i))
	return tiles

static func countTotal(counts: Array[int]) -> int:
	var total := 0
	for kind in range(NUM_KINDS):
		total += counts[kind]
	return total

static func isEmptyCounts(counts: Array[int]) -> bool:
	return countTotal(counts) == 0

static func addCounts(a: Array[int], b: Array[int]) -> Array[int]:
	var out := a.duplicate()
	for kind in range(NUM_KINDS):
		out[kind] += b[kind]
	return out

static func removeTiles(counts: Array[int], remove: Array[int]) -> Array[int]:
	var out := counts.duplicate()
	for kind in range(NUM_KINDS):
		out[kind] -= remove[kind]
		if out[kind] < 0:
			push_error("removeTiles: %s 扣成负数" % kindName(kind))
	return out

# ── 牌山 / 宝牌 / 赤宝牌 ──────────────────────────────────────────────────

## 一副 136 张**未洗牌**的牌山（顺序固定；洗牌由 state 层用种子随机做）
static func createWall() -> Array[int]:
	var wall: Array[int] = []
	for kind in range(NUM_KINDS):
		for copy in range(TILES_PER_KIND):
			wall.append(makeTile(kind, copy))
	return wall

## 宝牌指示牌 → 实际宝牌（9→1 回卷；北→东、中→白）
static func doraKindFromIndicator(indicator: int) -> int:
	var suit := suitOf(indicator)
	if suit == 3:
		if isWind(indicator):
			return EAST if indicator == NORTH else indicator + 1
		return HAKU if indicator == CHUN else indicator + 1
	var rank := rankOf(indicator)
	return indicator + (-8 if rank == 9 else 1)

static func countRedFives(tiles: Array[int]) -> int:
	var n := 0
	for tile in tiles:
		if isRedFive(tile):
			n += 1
	return n

# ── 解析（天凤记法）──────────────────────────────────────────────────────

## 某个牌种的 copy 分配顺序：赤 5 的 copy 0 是赤宝牌，所以普通牌从 1 开始 ——
## 一副里这三张只有 3 张普通牌 + 1 张赤，第 4 张摸到的必然是那张赤。
static func copiesFor(kind: int) -> Array[int]:
	return [1, 2, 3, 0] if RED_FIVE_KINDS.has(kind) else [0, 1, 2, 3]

static func _nextTile(kind: int, used: Dictionary) -> int:
	for copy in copiesFor(kind):
		var tile := makeTile(kind, copy)
		if not used.has(tile):
			used[tile] = true
			return tile
	push_error("parseHand: %s 超过 4 张" % kindName(kind))
	return -1

## '123m456p789s11z' → 万123 筒456 索789 字东东；'0m'/'0p'/'0s' → 赤宝牌 5
static func parseHand(text: String) -> Array[int]:
	var tiles: Array[int] = []
	var used := {}
	var digits := ""

	for ch in text:
		if ch == "m" or ch == "p" or ch == "s" or ch == "z":
			if digits.is_empty():
				push_error("parseHand: '%s' 之前没有数字" % ch)
				continue
			# ⚠️ 从字典取值推不出类型（GDScript 报 Cannot infer the type）⇒ 显式标注
			var base: int = {"m": SUIT_M, "p": SUIT_P, "s": SUIT_S, "z": SUIT_Z}[ch]
			for d in digits:
				# '0' 是赤宝牌记法 = 该花色的 5
				var rank := 5 if d == "0" else int(d)
				var kind: int = base + rank - 1
				if d == "0":
					if not RED_FIVE_KINDS.has(kind):
						push_error("parseHand: '0%s' 不是赤宝牌位置" % ch)
						continue
					var red := makeTile(kind, 0)
					used[red] = true
					tiles.append(red)
				else:
					tiles.append(_nextTile(kind, used))
			digits = ""
			continue
		if ch >= "0" and ch <= "9":
			digits += ch
			continue
		# 字牌别名（东/東/南/西/北/白/发/發/中 + E/S/W/N）
		var honor := _honorAlias(ch)
		if honor >= 0:
			tiles.append(_nextTile(honor, used))
			continue
		if ch == " " or ch == "," or ch == "\n" or ch == "\t":
			continue
		push_error("parseHand: 无法识别的字符 '%s'" % ch)

	if not digits.is_empty():
		push_error("parseHand: 结尾数字 '%s' 缺少花色字母" % digits)
	return tiles

static func _honorAlias(ch: String) -> int:
	match ch:
		"东", "東", "E": return EAST
		"南", "S": return SOUTH
		"西", "W": return WEST
		"北", "N": return NORTH
		"白": return HAKU
		"发", "發": return HATSU
		"中": return CHUN
	return -1

## 手牌字符串 → 计数数组
static func countsFromHand(text: String) -> Array[int]:
	return countsOf(parseHand(text))

## 单个牌种的记法 → kind（'5z' → 白）
static func kindFromNotation(text: String) -> int:
	var tiles := parseHand(text)
	if tiles.size() != 1:
		push_error("kindFromNotation: '%s' 应正好一张，实际 %d 张" % [text, tiles.size()])
		return -1
	return kindOf(tiles[0])
