extends SceneTree
## 一次性探针：模拟点按播控条两个按钮，验证 HUD → game_root → sim 的接线
var _phase: int = 0
var _inst = null

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	_inst = scene.instantiate()
	root.add_child(_inst)

func _process(_d: float) -> bool:
	_phase += 1
	if _phase < 3:
		return false
	var hud = _inst.get_node("Hud")
	var sim = _inst.sim
	print("--- 初始 ---")
	print("scale=", sim.time_scale(), " is_combat=", sim.is_combat(),
		" next=", sim.next_encounter_index(), " year=", sim.year_now())
	# 1) 倍率 + ×3（1.0 → 2.0 → 5.0 → 10.0）
	hud._on_speed_step(1)
	hud._on_speed_step(1)
	hud._on_speed_step(1)
	print("--- 连按 + 三次 ---")
	print("scale=", sim.time_scale(), " label=", hud.spd_label.text)
	# 2) 主动迎敌
	hud._on_engage_early()
	print("--- 点主动迎敌 ---")
	print("is_combat=", sim.is_combat(), " battle_index=", sim.battle_index,
		" galaxy_cinematic=", _inst.galaxy_cinematic())
	print("btn_text=", hud.engage_early_btn.text, " disabled=", hud.engage_early_btn.disabled)
	# 3) 战斗中再改倍率 → 应被拒
	var before: float = sim.time_scale()
	hud._on_speed_step(-1)
	print("--- 战斗中按 − ---")
	print("before=", before, " after=", sim.time_scale(), " (期望不变)")
	quit(0)
	return true
