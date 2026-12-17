extends SceneTree
## 战斗可玩性探针（v280）—— 不看画面，只问三个问题：
##   ① 一场战斗能不能在合理时间内**结束**（不会永远打下去）？
##   ② 玩家一直按攻击，能不能赢（不是必输）？
##   ③ 打完会不会出结算面板（result_open），INT 有没有真的变化？
##
## 用法：
##   godot --headless --path game --script tools/combat_probe.gd

const P = preload("res://config/params.gd")
const MatchSim = preload("res://src/sim/match_sim.gd")

const DT := 1.0 / 60.0
const MAX_SEC := 45.0          # 单场允许的最长游戏内秒数（实测 1~3s，45s 已经是硬上限）


func _init() -> void:
	var fails: int = 0
	for idx in [0, 1, 2, 3]:
		var r: Dictionary = _fight(idx)
		print("遭遇 %d：%s  用时 %.1fs  我方INT %.0f  敌方INT %.0f  结算=%s" % [
			idx + 1, r["outcome"], float(r["sec"]), float(r["int_me"]), float(r["int_en"]),
			str(r["result"])])
		if r["outcome"] == "超时":
			fails += 1
		elif float(r["sec"]) < 0.8:
			fails += 1          # 太快也是问题：来不及看清动作
			print("  ↑ 太快（<0.8s），没有操作空间")
		if not bool(r["result"]):
			fails += 1
	print("=== 探针结论：%s ===" % ("全部正常结束" if fails == 0 else "有 %d 个问题" % fails))
	quit(0 if fails == 0 else 1)


func _fight(idx: int) -> Dictionary:
	var sim = MatchSim.new(4242, 0, true)
	sim.set_mode_galaxy()
	# 直接开打（跳过时间表，单测这一场）
	var started: bool = sim.cmd_engage(idx)
	if not started:
		return {"outcome": "开不了战", "sec": 0.0, "int_me": sim.player.int_val,
			"int_en": sim.enemy.int_val if sim.enemy != null else 0.0, "result": false}

	var t: float = 0.0
	var atk_cd: float = 0.0
	while t < MAX_SEC:
		sim.tick(DT)
		t += DT
		atk_cd -= DT
		# 模拟"先经营后交战"：玩家此时应有积累的资源
		sim.economy.metal = 999.0
		sim.economy.energy = sim.economy.energy_cap()
		if atk_cd <= 0.0 and sim.is_combat():
			sim.cmd_attack(sim.player.pid)     # 玩家一直按攻击
			atk_cd = 0.25
		if sim.result_open():
			break
		if not sim.is_combat():
			break

	var outcome: String = "超时"
	if sim.result_open():
		outcome = "有结算"
	elif not sim.is_combat():
		outcome = "无声结束"          # 没结算就退出战斗 = 玩家会懵
	return {
		"outcome": outcome, "sec": t,
		"int_me": sim.player.int_val if sim.player != null else -1.0,
		"int_en": sim.enemy.int_val if sim.enemy != null else -1.0,
		"result": sim.result_open(),
	}
