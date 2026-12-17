## 星图（v49 白模）：一局选一次航向，只记录 + 给文案，**不动任何数值**。
##
## 为什么单独一个类：星图将来要影响"下一场遭遇是谁、掉什么"，
## 那属于 sim 层；界面只是它的显示层。现在先把「选向 / 锁定 / 查询」做成可断言的三件事。
extends RefCounted

const P = preload("res://config/params.gd")

## 已定向（空串 = 还没选）
var chosen: String = ""


## 能不能选：方向合法 + 本局还没定向
func can_pick(dir: String) -> Dictionary:
	if not P.STAR_DIRECTIONS.has(dir):
		return {"ok": false, "reason": "没有这个方向"}
	if chosen != "":
		return {"ok": false, "reason": "本局航向已定：%s" % P.star_dir_name(chosen)}
	if P.star_region(dir).is_empty():
		return {"ok": false, "reason": "这个方向没有星图数据"}
	return {"ok": true, "reason": ""}


## 定向：成功返回方向与区域名（幂等：定过就拒绝）
func pick(dir: String) -> Dictionary:
	var chk: Dictionary = can_pick(dir)
	if not bool(chk["ok"]):
		return chk
	chosen = dir
	return {
		"ok": true, "reason": "", "dir": dir,
		"name": String(P.star_region(dir).get("name", "")),
	}


## 当前航向（没定返回空字典，视图据此显示"未定向"）
func current() -> Dictionary:
	if chosen == "":
		return {}
	var r: Dictionary = P.star_region(chosen)
	return {"dir": chosen, "label": P.star_dir_name(chosen),
		"name": String(r.get("name", "")), "info": r}


## 方向对某个数值的倍率（v50）：没定向 / 没这项 ⇒ 1.0（等于没这回事）
func mod(key: String) -> float:
	if chosen == "":
		return 1.0
	return P.star_mod(chosen, key)


## 方向偏好的敌方物质（v51）：没定向 / 西行 ⇒ 空串（不偏）
func mat() -> String:
	if chosen == "":
		return ""
	return P.star_mat(chosen)


## v134：把方向影响翻译成"看得懂的数值"（面板直接显示，不用玩家猜文案）
func option_effects(dir: String) -> Array:
	var names: Dictionary = {
		"enemy_int": "敌 INT",
		"enemy_dps": "敌火力",
		"loot_rp": "RP",
		"loot_m": "金属",
	}
	var out: Array = []
	for k in ["enemy_int", "enemy_dps", "loot_rp", "loot_m"]:
		var v: float = P.star_mod(dir, String(k))
		if abs(v - 1.0) < 1e-6:
			continue
		out.append("%s %+d%%" % [String(names.get(String(k), String(k))), int(round((v - 1.0) * 100.0))])
	return out


## 四个方向的可显示数据（顺序固定 = P.STAR_DIRECTIONS，面板按这个摆）
func options() -> Array:
	var out: Array = []
	for d in P.STAR_DIRECTIONS:
		var dir: String = String(d)
		var r: Dictionary = P.star_region(dir)
		out.append({
			"dir": dir,
			"label": P.star_dir_name(dir),
			"name": String(r.get("name", "")),
			"there": String(r.get("there", "")),
			"risk": String(r.get("risk", "")),
			"gain": String(r.get("gain", "")),
			"picked": dir == chosen,
			"effects": option_effects(dir),
		})
	return out
