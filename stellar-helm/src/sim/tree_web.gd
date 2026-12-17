## 科技/魔法树（v29）：选择 + 升级链。纯逻辑，不碰 UI。
##
## 形状：
##   L1 选边（科技/魔法，2 选 1）→ 另一侧整条线本局锁死
##   L2、L3 升级（线性，每侧 1 格）
##   L4 分叉（每侧 2 选 1）
##   L5 升级（汇合回一条线）
##   L6 结局（每侧 2 选 1）
## 一局 6 次选择。
extends RefCounted

const P = preload("res://config/params.gd")


static func node(id: String) -> Dictionary:
	return P.tree_node(id)


static func layer_of(id: String) -> int:
	var n: Dictionary = node(id)
	return 0 if n.is_empty() else int(n["layer"])


static func side_of(id: String) -> String:
	var n: Dictionary = node(id)
	return "" if n.is_empty() else String(n["side"])


static func picked_in_layer(picked: Array, layer: int) -> Array:
	var out: Array = []
	for id in picked:
		if layer_of(String(id)) == layer:
			out.append(String(id))
	return out


## 已经选定的"边"（没选返回空串）
static func chosen_side(picked: Array) -> String:
	if picked.is_empty():
		return ""
	return side_of(String(picked[0]))


## 某一层、某一侧有几个选项（1 = 升级，2 = 分叉）
static func options_at(layer: int, side: String) -> int:
	var c: int = 0
	for n in P.TREE_NODES:
		if int(n["layer"]) == layer and String(n["side"]) == side:
			c += 1
	return c


## 能不能选：返回 {ok, reason}
static func can_pick(id: String, picked: Array, tp: float, mp: float, routes: Array = []) -> Dictionary:
	var n: Dictionary = node(id)
	if n.is_empty():
		return {"ok": false, "reason": "未知节点"}
	if picked.has(id):
		return {"ok": false, "reason": "已经选过了"}
	var layer: int = int(n["layer"])
	var side: String = String(n["side"])

	# ① 第 1 层：选边，选完另一侧锁死
	if layer == 1:
		if picked.size() > 0:
			return {"ok": false, "reason": "第 1 层已经选过边了（本局不可改）"}
	else:
		var mine: String = chosen_side(picked)
		if mine == "":
			return {"ok": false, "reason": "先在第 1 层选边"}
		if side != mine:
			return {"ok": false, "reason": "你走的是%s线，%s线已锁死" % [
				("科技" if mine == "tech" else "魔法"), ("科技" if side == "tech" else "魔法")]}
		# ② 层门：已选格数 ≥ layer - 1
		if picked.size() < layer - 1:
			return {"ok": false, "reason": "第 %d 层还没开（要先选 %d 格）" % [layer, layer - 1]}
		# ③ 同侧上一层必须已选
		var prev_ok: bool = false
		for pid in picked:
			if layer_of(String(pid)) == layer - 1 and side_of(String(pid)) == side:
				prev_ok = true
		if not prev_ok:
			return {"ok": false, "reason": "要先点第 %d 层" % (layer - 1)}

	# ④ 同层互斥（同一侧有 2 个选项时，选了一个另一个锁死）
	var here: Array = picked_in_layer(picked, layer)
	if here.size() > 0:
		var other_name: String = String(node(String(here[0]))["name"])
		return {"ok": false, "reason": "第 %d 层已选「%s」，另一个本局锁死" % [layer, other_name]}

	# ④b 物质路线（v41）：吸收到对应物质才解锁
	var need_mat: String = String(n.get("req_mat", ""))
	if need_mat != "" and routes.size() > 0 and not routes.has(need_mat):
		return {"ok": false, "reason": "缺少「%s」物质路线：去吸收一颗%s星" % [
			String(P.MAT_NAMES.get(need_mat, need_mat)), String(P.MAT_NAMES.get(need_mat, need_mat))]}

	# ⑤ 货币
	var cost: float = float(n["cost"])
	if side == "tech" and tp + 1e-9 < cost:
		return {"ok": false, "reason": "科技点不够（要 %d，有 %d）" % [int(cost), int(tp)]}
	if side == "magic" and mp + 1e-9 < cost:
		return {"ok": false, "reason": "魔法点不够（要 %d，有 %d）" % [int(cost), int(mp)]}
	return {"ok": true, "reason": ""}


## 选一格：成功扣对应点数
static func pick(id: String, picked: Array, economy, routes: Array = []) -> Dictionary:
	if economy == null:
		return {"ok": false, "reason": "没有经济对象"}
	var n: Dictionary = node(id)
	if n.is_empty():
		return {"ok": false, "reason": "未知节点"}
	var chk: Dictionary = can_pick(id, picked, float(economy.rp), float(economy.mp), routes)
	if not bool(chk["ok"]):
		return chk
	var cost: float = float(n["cost"])
	if String(n["side"]) == "tech":
		economy.rp = float(economy.rp) - cost
	else:
		economy.mp = float(economy.mp) - cost
	picked.append(id)
	return {"ok": true, "spent": cost}


## 结局：看第 6 层选的是谁
static func ending_of(picked: Array) -> Dictionary:
	var ends: Array = picked_in_layer(picked, 6)
	if ends.is_empty():
		var side: String = chosen_side(picked)
		var who: String = "未选边" if side == "" else ("科技" if side == "tech" else "魔法")
		return {"key": "unfinished", "name": P.TREE_ENDING_UNFINISHED,
			"side": side, "count": picked.size(), "who": who}
	var id: String = String(ends[0])
	return {"key": id, "name": String(node(id)["name"]),
		"side": side_of(id), "count": picked.size(),
		"who": ("科技" if side_of(id) == "tech" else "魔法")}


## 被锁死的格子：另一侧全部 + 同层另一个
static func locked_ids(picked: Array) -> Array:
	var out: Array = []
	var mine: String = chosen_side(picked)
	for n in P.TREE_NODES:
		var lid: String = String(n["id"])
		if picked.has(lid):
			continue
		if mine != "" and String(n["side"]) != mine:
			out.append(lid)                                   # 另一侧整条线
			continue
		if mine != "" and int(n["layer"]) == 1:
			out.append(lid)                                   # 第 1 层的另一个
			continue
		if int(n["layer"]) > 1:
			var here: Array = picked_in_layer(picked, int(n["layer"]))
			if here.size() > 0 and not here.has(lid):
				out.append(lid)                               # 同层分叉的另一个
	return out
