## 科技树（v12 白模）：**纯逻辑**，不碰 Node / 不碰 UI / 不碰文件。
##
## 为什么单独一个类：科技是"这一圈航行内的永久成长"，它必须能被断言直接测
## （点一次扣多少 RP、前置没点时能不能买、效果叠加对不对），
## 而不是只能靠点界面肉眼确认。UI 只是它的一个显示层。
##
## 数据全在 params.TECH_NODES（三支 × 三层，9 个节点），这里不写任何数值。
extends RefCounted

const P = preload("res://config/params.gd")

## 已解锁节点 id（顺序即解锁顺序，方便 UI 显示"最近点的"）
var unlocked: Array = []


func has(id: String) -> bool:
	return unlocked.has(id)


## 前置是否满足：同分支上一层已解锁（L1 无前置）
func prereq_ok(id: String) -> bool:
	var pre: String = P.tech_prereq(id)
	if pre == "":
		return true
	return has(pre)


## 能不能买：节点合法 + 没买过 + 前置满足 + RP 够
func can_buy(id: String, rp: float) -> bool:
	var n: Dictionary = P.tech_node(id)
	if n.is_empty():
		return false
	if has(id):
		return false
	if not prereq_ok(id):
		return false
	return rp + 1e-9 >= P.tech_cost(n)


## 买一个节点：成功返回 true，并**原地**扣掉 economy 的 RP（幂等：买过就返回 false）
func buy(id: String, economy) -> bool:
	if economy == null:
		return false
	if not can_buy(id, float(economy.rp)):
		return false
	var n: Dictionary = P.tech_node(id)
	economy.rp = float(economy.rp) - P.tech_cost(n)
	unlocked.append(id)
	return true


## 某个效果键的合计（同类多节点相加，例如两个 +15% = 0.30）
func sum(eff: String) -> float:
	var total: float = 0.0
	for id in unlocked:
		var n: Dictionary = P.tech_node(String(id))
		if n.is_empty():
			continue
		if String(n["eff"]) == eff:
			total += float(n["val"])
	return total


# ---------- 给 sim / view 用的语义化读数（别让调用方记住 eff 字符串）----------
func bombard_mult() -> float:
	return 1.0 + sum("bombard_mult")

func rp_mult() -> float:
	return 1.0 + sum("rp_mult")

func proj_bonus() -> int:
	return int(round(sum("proj_bonus")))

func int_bonus() -> float:
	return sum("int_bonus")

func armor() -> float:
	return clampf(sum("armor"), 0.0, 0.8)

func repair_start() -> float:
	return clampf(sum("repair_start"), 0.0, 0.6)

func energy_cap_bonus() -> float:
	return sum("energy_cap")

## v283：弹道加成倍率（1 + Σ）。原来只有 proj_bonus(): int，会把 0.15 这类小数抹掉。
func proj_bonus_mult() -> float:
	return 1.0 + sum("proj_bonus")


func energy_regen_mult() -> float:
	return 1.0 + sum("energy_regen")

func energy_start_bonus() -> float:
	return sum("energy_start")


## 存档/UI 用快照
func snapshot() -> Dictionary:
	return {
		"unlocked": unlocked.duplicate(),
		"count": unlocked.size(),
		"bombard_mult": bombard_mult(),
		"rp_mult": rp_mult(),
		"int_bonus": int_bonus(),
		"armor": armor(),
		"energy_cap_bonus": energy_cap_bonus(),
	}
