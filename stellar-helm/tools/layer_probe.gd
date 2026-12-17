extends SceneTree
## 经营 4 层审计（v281）—— 回答"每一层到底能不能做事情"：
##   ① 每层有几个建造位、允许哪几种建筑？
##   ② 这些建筑在**开局资源**下能不能真的排上队（不是写着好看）？
##   ③ 有没有哪一层是"空层"（能进但什么都干不了）？
##
## 用法：
##   godot --headless --path game --script tools/layer_probe.gd
##   退出码 0 = 四层都能干活；1 = 有死层/建不成

const P = preload("res://config/params.gd")
const MatchSim = preload("res://src/sim/match_sim.gd")
const Economy = preload("res://src/sim/economy.gd")

const RHO: float = 1.0
const SPIN_H: float = 24.0


func _init() -> void:
	var problems: int = 0
	var lay_names: Array = ["L0 圆轨道", "L1 近轨道", "L2 地表", "L3 地下"]
	for layer in range(lay_names.size()):
		var econ = Economy.new()
		var kinds: Array = P.LAYER_BUILDINGS[layer] if layer < P.LAYER_BUILDINGS.size() else []
		var slots: int = econ.slots_in_layer(layer)
		print("=== %s ｜ %d 个位 ｜ 允许 %d 种 ===" % [lay_names[layer], slots, kinds.size()])
		if slots == 0:
			print("  ✗ 没有位：进得去但没得点")
			problems += 1
			continue
		if kinds.is_empty():
			print("  ✗ 有位但没有可建类型 = 空层")
			problems += 1
			continue
		var ok_any: bool = false
		for k in kinds:
			var cost: Dictionary = econ.build_cost(k)
			var can: bool = econ.can_afford(cost)
			var t: float = econ.build_time(k, RHO, SPIN_H)
			var nm: String = str(P.BUILDINGS[k].get("name", str(k))) if P.BUILDINGS.has(k) else str(k)
			print("  %s %-8s M%.0f/E%.0f  %.1f 年 %s" % [
				"可建" if can else "先挖", nm, float(cost["m"]), float(cost["e"]), t,
				"" if can else "(开局买不起)"])
			if can:
				ok_any = true
		if not ok_any:
			print("  ✗ 该层所有建筑开局都买不起 —— 玩家会以为这层坏了")
			problems += 1

	# 全层：真的排一个队 + 推到完工，验证位会变成该建筑
	var sim = MatchSim.new(99, 0, true)
	var built_ok: int = 0
	for layer in range(lay_names.size()):
		var kinds2: Array = P.LAYER_BUILDINGS[layer] if layer < P.LAYER_BUILDINGS.size() else []
		for k in kinds2:
			for i in range(sim.economy.slots.size()):
				if int(sim.economy.slots[i]["layer"]) != layer:
					continue
				sim.economy.metal = 9999.0
				sim.economy.energy = sim.economy.energy_cap()
				var q: Dictionary = sim.economy.queue_build(i, k, RHO, SPIN_H)
				if not bool(q.get("ok", false)):
					break
				for step in range(4000):
					sim.economy.tick_gd(0.5, RHO, SPIN_H)
					if not sim.economy.is_busy():
						break
				if int(sim.economy.slots[i]["kind"]) == int(k):
					built_ok += 1
				else:
					print("  ✗ 层 %d 位 %d 建 %s 没完工" % [layer, i, str(k)])
					problems += 1
				break
	print("=== 四层实际能建成：%d 种 ｜ 问题：%d ===" % [built_ok, problems])
	quit(0 if problems == 0 else 1)
