## 元素图（v14）：纯逻辑，不碰 UI / 不碰 Node。
##
## 规则只有三条（docs/design-v13-tech-tree.md §一）：
##   1) 直通：前置解锁了，下一格就能领悟
##   2) 合流：要**两样**都在手（跨线也算）—— 石头＋火＝燧石
##   3) 前瞻三格：任何已解锁元素，往前最近 3 格露名字；第 4 格起空白
## 另有「半格」：合流格只满足一半条件时，返回"还缺的那一半所在的线"，**不给名字**。
##
## 价格与线序都从 params 读，这里不写任何数值（唯一出处原则）。
extends RefCounted

const P = preload("res://config/params.gd")


## 演变阶段（v16/v20）：纯派生 —— 已解锁集合里出现的最高档生命节点
##   1 荒芜（无生命节点）/ 2 有机 / 3 生命 / 4 智慧 / 5 文明
static func stage_of(unlocked: Array) -> int:
	var stage: int = 1
	for k in P.STAGE_NODES.keys():
		var tier: int = int(k)
		for id in P.STAGE_NODES[k]:
			if unlocked.has(String(id)):
				stage = maxi(stage, tier)
	return stage


static func stage_name(stage: int) -> String:
	var i: int = clampi(stage, 0, P.STAGE_NAMES.size() - 1)
	return String(P.STAGE_NAMES[i])


## 开局白送的基础元素（不花点数）
static func base_ids() -> Array:
	return P.ELEMENT_BASE.duplicate()


static func parents_of(id: String) -> Array:
	var n: Dictionary = P.element_node(id)
	if n.is_empty():
		return []
	return (n["parents"] as Array).duplicate()


## 有没有下游（主干上的燧石/火药没有数值效果，但它们是门）
static func has_children(id: String) -> bool:
	for n in P.ELEMENT_NODES:
		for p in (n["parents"] as Array):
			if String(p) == id:
				return true
	return false


## 实际要花多少点：硝石在手时，火药打 powder_discount 折（取整到 0.5）
static func cost_of(id: String, unlocked: Array) -> float:
	var n: Dictionary = P.element_node(id)
	if n.is_empty():
		return 0.0
	var base: float = P.element_cost(id)      # v257：价格由 params 的公式给（开关关时恒 0）
	if base <= 0.0:
		return 0.0
	var disc: float = 0.0
	for u in unlocked:
		var un: Dictionary = P.element_node(String(u))
		if un.is_empty():
			continue
		if String(un["eff"]) == "powder_discount":
			disc = maxf(disc, float(un["val"]))
	if disc <= 0.0:
		return base
	# 只有"火药"这一格吃折扣（硝石的作用写死在设计稿里，不做万能折扣）
	if id != "powder":
		return base
	return roundf(base * (1.0 - disc) * 2.0) * 0.5


## 前置是否满足（**与点数无关**）：界面用它判断"可见"，can_learn 用它判断"可买"
static func requirements_met(id: String, unlocked: Array) -> bool:
	var n: Dictionary = P.element_node(id)
	if n.is_empty() or unlocked.has(id):
		return false
	for p in parents_of(id):
		if not unlocked.has(String(p)):
			return false
	return true


## 能不能领悟：节点存在 / 没学过 / 前置都解锁 / 点数够（用折后价）
static func can_learn(id: String, unlocked: Array, rp: float) -> bool:
	var n: Dictionary = P.element_node(id)
	if n.is_empty():
		return false
	if unlocked.has(id):
		return false
	for p in parents_of(id):
		if not unlocked.has(String(p)):
			return false
	return rp + 1e-9 >= cost_of(id, unlocked)


## 领悟：成功时**自己扣钱**（与 tech_tree.buy 对齐），返回 {ok, cost}
static func learn(id: String, unlocked: Array, economy) -> Dictionary:
	if economy == null:
		return {"ok": false, "cost": 0.0}
	var cost: float = cost_of(id, unlocked)
	# v257：元素图花 **EP**（领悟点），不再吃 RP；不够就一分不扣
	if not can_learn(id, unlocked, float(economy.ep)):
		return {"ok": false, "cost": 0.0}
	if not economy.spend_ep(cost):
		return {"ok": false, "cost": 0.0}
	unlocked.append(id)
	return {"ok": true, "cost": cost}


## 已解锁元素往前看 foresight 格，暴露的名字（去重，按线序）
## 线序唯一出处 = P.ELEMENT_LINE_ORDER
static func foresight(unlocked: Array, seq_override: Dictionary = {}) -> Array:
	var out: Array = []
	for id in unlocked:
		var n: Dictionary = P.element_node(String(id))
		if n.is_empty():
			continue
		var order: Dictionary = seq_override if not seq_override.is_empty() else P.ELEMENT_LINE_ORDER
		var seq: Array = order.get(String(n["line"]), [])
		var at: int = seq.find(String(id))
		if at < 0:
			continue
		var step: int = 0
		for k in range(at + 1, seq.size()):
			if step >= P.ELEMENT_FORESIGHT:
				break
			var nid: String = String(seq[k])
			if not out.has(nid):
				out.append(nid)
			step += 1
	return out


## 半格：合流格只满足一半 → 返回缺失那半所在的线（不返回名字）；否则空串
static func half_of(id: String, unlocked: Array) -> String:
	var ps: Array = parents_of(id)
	if ps.size() < 2:
		return ""
	var have: int = 0
	var missing: Array = []
	for p in ps:
		if unlocked.has(String(p)):
			have += 1
		else:
			missing.append(String(p))
	if have != ps.size() - 1:
		return ""
	var mn: Dictionary = P.element_node(String(missing[0]))
	return "" if mn.is_empty() else String(mn["line"])


## 四态：learned / half / ready / locked
static func state_of(id: String, unlocked: Array, rp: float) -> String:
	if unlocked.has(id):
		return "learned"
	if half_of(id, unlocked) != "":
		return "half"
	if can_learn(id, unlocked, rp):
		return "ready"
	return "locked"


## 效果汇总：同类相加。返回的键与 match_sim 的接线点一一对应。
## 语义约定：
##   · 倍率类（bombard_mult / rp_mult / sling_power / build_speed）= 1 + Σval
##   · 缩减类（bombard_cd / sling_windup）= 1 + Σval，且 clamp 到 [0.4, 1.0]
##   · 加值类（int_bonus / energy_cap / energy_start）= Σval
##   · 比例类（armor / repair_start）= clamp(Σval, 0, 上限)
static func effects(unlocked: Array) -> Dictionary:
	var e: Dictionary = {
		"bombard_mult": 1.0, "rp_mult": 1.0, "sling_power": 1.0, "build_speed": 1.0,
		"bombard_cd": 1.0, "sling_windup": 1.0,
		"int_bonus": 0.0, "energy_cap": 0.0, "energy_start": 0.0,
		"armor": 0.0, "repair_start": 0.0,
	}
	for id in unlocked:
		var n: Dictionary = P.element_node(String(id))
		if n.is_empty():
			continue
		var eff: String = String(n["eff"])
		var v: float = float(n["val"])
		match eff:
			"bombard_mult", "rp_mult", "sling_power", "build_speed":
				e[eff] = float(e[eff]) + v
			"bombard_cd", "sling_windup":
				e[eff] = clampf(float(e[eff]) + v, 0.4, 1.0)
			"int_bonus", "energy_cap", "energy_start":
				e[eff] = float(e[eff]) + v
			"armor":
				e["armor"] = clampf(float(e["armor"]) + v, 0.0, 0.6)
			"repair_start":
				e["repair_start"] = clampf(float(e["repair_start"]) + v, 0.0, 0.5)
			_:
				pass          # powder_discount / 空效果 不进这里
	return e
