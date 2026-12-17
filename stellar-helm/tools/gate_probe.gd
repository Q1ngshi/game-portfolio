extends SceneTree
## 生命之门探针（v276）—— 不玩游戏，只看"12 道门到底能不能一路推完"。
##
## 为什么需要它：
##   门是链式的（每道门有 deps / 地质柱 / 吞噬量 / 年份要求）。任何一环写成
##   "永远满足不了"，玩家就会卡在某一格，而普通单元测试只验单门、验不出来。
##   这里给足资源 + 每道门推 200 次，看它会不会停，并打印卡在哪一条判据上。
##
## 用法：
##   godot --headless --path game --script tools/gate_probe.gd

const P = preload("res://config/params.gd")
const MatchSim = preload("res://src/sim/match_sim.gd")


func _init() -> void:
	var sim = MatchSim.new(1234, 0, true)
	# 给到"无限资源"：只验门的判据，不验经济
	sim.clock.gd_time = 0.0
	print("=== 起步：%d 道门 ===" % P.GATES.size())

	var stuck_at: int = -1
	var blocked_reason: String = ""
	for step in range(4000):
		var gi: int = sim.gate_index
		if gi >= P.GATES.size():
			break
		# 每轮把资源灌满，避免"没钱"被误判成"门推不动"
		sim.economy.rp = 9999.0
		sim.economy.metal = 9999.0
		sim.economy.energy = sim.economy.energy_cap()
		sim.economy.pop = maxf(sim.economy.pop, 8.0)
		sim.geo_step = 99
		sim.geo_steps = {"rock": 99, "ocean": 99, "ice": 99, "gas": 99}
		sim.composition = {"rock": 400.0, "water": 400.0, "ice": 400.0, "core": 400.0, "metal": 400.0}
		# 有机分是"吃敌星"累加的（不是从 composition 推的），这里直接灌满
		sim.organic_score = 400.0
		sim.organic_volatile = 400.0
		sim.clock.gd_time += 60.0

		var req: Dictionary = sim.gate_requirement(gi)
		var r: Dictionary = sim.advance_gate()
		if not bool(r.get("ok", false)):
			stuck_at = gi
			blocked_reason = "%s ｜ %s ｜ met=%s detail=%s" % [
				String(P.GATES[gi]["name"]), String(r.get("reason", "")),
				str(req.get("met", "?")), String(req.get("detail", ""))]
			break
		print("  ✓ 第 %2d 道 %s" % [gi + 1, String(r.get("name", ""))])

	if stuck_at >= 0:
		print("=== 卡在第 %d 道：%s" % [stuck_at + 1, blocked_reason])
	else:
		print("=== 12 道门全部推完，has_human=%s life_step=%d ===" % [
			str(sim.has_human()), sim.life_step])
	print("gate_index=%d life_stage=%s pop=%.1f" % [
		sim.gate_index, sim.life_stage_name(), sim.economy.pop])
	quit(0 if stuck_at < 0 else 1)
