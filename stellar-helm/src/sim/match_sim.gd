extends RefCounted

## 科技树（v12 白模）：本航行内永久成长。纯逻辑在 tech_tree.gd，这里只持有与兑现
const TechTreeScript = preload("res://src/sim/tech_tree.gd")
const ElementTreeScript = preload("res://src/sim/element_tree.gd")
const TreeWebScript = preload("res://src/sim/tree_web.gd")
const LootScript = preload("res://src/sim/loot.gd")
const StarmapScript = preload("res://src/sim/starmap.gd")
const DiscoveryScript = preload("res://src/sim/discovery_log.gd")
const SaveStateScript = preload("res://src/sim/save_state.gd")
const SaveIOScript = preload("res://src/sim/save_io.gd")
var SaveState = SaveStateScript
var tech = TechTreeScript.new()
## 星图（v49 白模）：本局航向，选定后不可改；现在只记录，不改数值
var starmap = StarmapScript.new()
## 探索记录（v256）：首次抵达某个星区时给 EP，重复抵达不给
var discovery = DiscoveryScript.new()
## 元素图已解锁（v14）：开局 = 三个基础元素。grid3x3 模式下不被使用。
var elements: Array = ElementTreeScript.base_ids()
## 科技/魔法树（v27）：已选的格（一层一个）
var tree_picked: Array = []
## 地质工程（v26）：初始地形倾向 + 已推进格数
var geo_bias: String = ""
var geo_step: int = 0                                      # 两根柱的合计格数（生命链门槛用）
var geo_steps: Dictionary = {"rock": 0, "ocean": 0}      # v47：两根柱各自推进，**不互斥**


## 选一格科技/魔法树（v27）
func pick_tree(id: String) -> Dictionary:
	var r: Dictionary = TreeWebScript.pick(id, tree_picked, economy, routes_unlocked)
	return r


## 星图定向（v49 白模）：成功返回方向与区域名；本局只能定一次
## v256：如果是**首次抵达**这个区域，按 EP_PER_NEW_REGION 给领悟点（EP），
## 返回值里带 ep_gain 让 UI 能提示"新区域 +25 EP"；重复抵达 ep_gain = 0。
func pick_starmap(dir: String) -> Dictionary:
	var r: Dictionary = starmap.pick(dir)
	if not bool(r.get("ok", false)):
		return r
	var gain: float = 0.0
	if discovery.mark(dir) and P.EP_PER_NEW_REGION > 0.0:
		gain = P.EP_PER_NEW_REGION
		if economy != null:
			economy.add_ep(gain)
		else:
			gain = 0.0        # 没有 economy 就别报假数
	r["first_visit"] = gain > 0.0
	r["ep_gain"] = gain
	return r


## 选初始地形倾向（v26）：只能选一次，之后不可改
func choose_bias(key: String) -> bool:
	if geo_bias != "" or not P.GEO_BIASES.has(key):
		return false
	geo_bias = key
	# 初始组成：海洋 = 水，岩石 = 岩
	if key == "ocean":
		composition = {"water": 1.0}
		routes_unlocked = ["water"]
	else:
		composition = {"rock": 1.0}
		routes_unlocked = ["rock"]
	return true


## 推进地质（v26）：花能量，按倾向顺序推进一格物质
## 返回 {ok, reason, step, name}
func advance_geology(line: String = "") -> Dictionary:
	if geo_bias == "":
		return {"ok": false, "reason": "还没选初始地形倾向", "step": geo_step, "name": ""}
	var ln: String = line if line != "" else geo_bias
	if not P.GEO_LINES.has(ln):
		return {"ok": false, "reason": "没有这条柱", "step": geo_step, "name": ""}
	var at: int = int(geo_steps.get(ln, 0))
	if at >= P.GEO_MAX_STEP:
		return {"ok": false, "reason": "这根柱已经推满", "step": geo_step, "name": ""}
	if economy.energy + 1e-9 < P.GEO_STEP_ENERGY:
		return {"ok": false, "reason": "能量不够（要 %d）" % int(P.GEO_STEP_ENERGY),
			"step": geo_step, "name": ""}
	economy.energy -= P.GEO_STEP_ENERGY
	geo_steps[ln] = at + 1
	geo_step = int(geo_steps.get("rock", 0)) + int(geo_steps.get("ocean", 0))
	economy.rp += P.GEO_STEP_TP
	_maybe_unlock_routes()          # v86：和平路线检查（岩石够深 + 矿场够高级）
	return {"ok": true, "reason": "", "step": at + 1, "line": ln,
		"name": geo_step_name_for(ln, at)}


func geo_step_of(line: String) -> int:
	return int(geo_steps.get(line, 0))


func geo_step_name_for(line: String, i: int) -> String:
	if not P.GEO_LINES.has(line):
		return ""
	var steps: Array = P.GEO_LINES[line]["steps"]
	if i < 0 or i >= steps.size():
		return ""
	var nid: String = String(steps[i])
	if P.GEO_STEP_NAMES.has(nid):
		return String(P.GEO_STEP_NAMES[nid])
	var e: Dictionary = P.element_node(nid)
	return String(e.get("name", nid)) if not e.is_empty() else nid


func geology_label() -> String:
	if geo_bias == "":
		return "未选地形倾向"
	if geo_step <= 0:
		return "岩石 / 火 / 水"
	var order: Array = _geo_steps()
	var nid: String = String(order[geo_step - 1])
	return String(P.element_node(nid).get("name", nid))
var battle_extra: Dictionary = {}     # 随机奖励（v12）：模块三选一 / 稀有事件
## ============================================================================
## MatchSim — sim 层组合根（一台「棋局」：时钟 + 两球 + 结算 + 经济 + 遭遇排程）
## ----------------------------------------------------------------------------
## 职责
##   组装成一台可 tick 的确定性机器；view 只持有它、只读状态、只通过 cmd_* 下意图。
## 关键流程
##   tick(dt) → [结算面板未关 = 冻结，直接 return]
##     → 时钟推进
##     ├ 战斗模式: 球体运动 + 抖动 + 前摇 + 敌 AI + 投射物 + 墙体结算 + 结局判定
##     └ 经营模式: 球缓速漂移 + 施工/产出(GD 步) + 遭遇排程(GD)
## v4 口径（沿用）
##   狂顶代价：IMPACT=0.01ρv²，自伤 0.30×IMPACT、敌伤 0.70×IMPACT、1.2s 硬直、4s 冷却
##   遭遇排程：GD 12/22/34/46 恰 4 场，每场吃掉 1 GD 可施工时间
## v6 战斗闭环（本文件承载的 7 件事，出处 docs/design-v6-battle-loop.md）
##   ① 敌方 DPS 口径（E1）：单发 = enemy_dps × ENEMY_ATTACK_INTERVAL，**不经 PROJ_DAMAGE_BASE**
##   ② 90 秒超时（E2）：clock.combat_time ≥ COMBAT_MAX_SEC → TIMEOUT
##   ③ battle_result 四态状态机（DRAW > LOSS > WIN > TIMEOUT 有序），battle_over 降为派生量
##   ④ 地表轰炸：5s 前摇 → 完成瞬间校验球心距 ≥3.6 → 伤害 + 敌 DPS ×0.80（地板 ×0.50）+ 反噬停产
##   ⑤ 急救修补：4s 前摇 → INT +12，CD 20s，同场 ≤2 次（规则拒绝不计 blocked_orders）
##   ⑥ 战利品三通道：**关面板那一帧**才入账（不是面板出现时）
##   ⑦ 结算面板：sim 冻结 + 8 行数据由 result_lines() 统一出（view 只渲染，不算数）
## ============================================================================

const P = preload("res://config/params.gd")
const SimClock = preload("res://src/sim/sim_clock.gd")
const PlanetBody = preload("res://src/sim/planet_body.gd")
const CombatResolver = preload("res://src/sim/combat_resolver.gd")
const Economy = preload("res://src/sim/economy.gd")
const SimRng = preload("res://src/sim/sim_rng.gd")
const EncounterSchedule = preload("res://src/sim/encounter_schedule.gd")

# 经营层球的漂移比（缓速漂移，战斗速度的 30%）[总纲 §2.1 经营层语义]
const MANAGE_DRIFT_SCALE: float = 0.30

var clock
var player
var enemy
var resolver
var economy
var rng
var schedule

var enemy_atk_t: float = P.ENEMY_ATTACK_INTERVAL
## v282: telegraph ( >0 = winding up; any damage to the enemy interrupts it )
var enemy_windup: float = 0.0
var windups_started: int = 0
var windups_interrupted: int = 0
## 打断冷却（>0 时命中不打断蓄力，防止敌人被压成木桩）
var windup_immune_t: float = 0.0
## 蓄力被打断过 ⇒ 这一发冲撞伤害打折（不是完全取消）
var windup_dampened: bool = false
var ram_t: float = 0.0
var strike_cd_t: float = 0.0
var strike_t: float = 0.0
var strike_hit: bool = false
var strike_count: int = 0
var jitter_t: float = P.ENEMY_DPS_JITTER_INTERVAL
## 派生量：battle_over ⇔ battle_result != 0（保留给旧测试的入口，权威是 battle_result）
var battle_over: bool = false
var loser_pid: int = -1
var tick_count: int = 0

# ==================== v6 §3.4 新增 sim 字段 ====================
var battle_result: int = P.BATTLE_NONE      # 0 未结束 / 1 WIN / 2 LOSS / 3 DRAW / 4 TIMEOUT
var battle_loot: Dictionary = {"rp": 0.0, "m": 0.0, "sm": 0}   # 关面板瞬间才入账
var battle_spend: Dictionary = {
	"sling": 0, "bomb": 0, "repair": 0, "slam": 0,
	"m": 0.0, "e": 0.0, "i": 0.0,
}
## 本场敌 DPS：engage 时 = ENCOUNTER_DPS[i]；每发轰炸 ×0.80，地板 = 基准 ×0.50
var enemy_dps: float = P.ENCOUNTER_DPS[0]
var enemy_dps_base: float = P.ENCOUNTER_DPS[0]   # 地板基准（本场开局值，不随轰炸变）
var repair_used: int = 0                    # 本场修补次数，≤ MEANS_REPAIR_MAX_PER_BATTLE
var bomb_hits: int = 0                      # 本场轰炸命中次数（叠乘指数 n）
var battle_index: int = 0                   # 本场场次（战利品取 Tier 用）
## 遭遇战绩（v12 时间线疤痕）：每场结算追加一条 {index, result, rp}，供 HUD 显示"打过的留下痕迹"
var encounter_log: Array = []
var battle_enemy_int: float = P.ENEMY_INT_INIT  # 本场开局敌 INT（M 战利品按它算）
var combats_finished: int = 0

# ==================== 前摇 / 冷却（K 轰炸、L 修补）====================
var bomb_windup_t: float = 0.0
var bomb_cd_t: float = 0.0
var throw_cd_t: float = 0.0
var throw_count: int = 0
var flee_fail_count: int = 0
var aggression: float = 0.0
## 星球组成（v35）：{物质: 占比}，归一化到 1.0；体积累积吸收量
var composition: Dictionary = {}
var volume: float = 1.0
var routes_unlocked: Array = []
var absorbed_this_battle: bool = false
## v35：进战斗先停住，等玩家第一次投掷才开始（像开球）
var awaiting_first_throw: bool = false
var serve_wait: float = 0.0   # 由 game_root 在真正进战斗时置 true（测试默认不冻结）
var repair_windup_t: float = 0.0
var repair_cd_t: float = 0.0

# ==================== 结算面板状态 ====================
## panel_open = 面板未关闭 ⇒ sim 冻结（combat_time / gd_time 都不推进）+ 界面切换被拒 [v6 §6.2]
var panel_open: bool = false
var loot_claimed: bool = false   # 幂等：同一场的战利品只入账一次

# 狂顶代价计时 [数值档 §5.1]
var hardstop_t: float = 0.0      # 1.2s 硬直：禁一切下令
var slam_cd_t: float = 0.0       # 4.0s 冷却
var slam_count: int = 0
var slam_self_int_lost: float = 0.0
## 被硬直/冷却拒掉的指令数（测试用观测点）。
## ⚠️ **规则拒绝不计**：修补次数用完 / 资源不足 / 场次越界都不是「手滑」，不能混进来 [v6 §八 #5]
var blocked_orders: int = 0

var first_run: bool = false

# 每层独占动作 [design-v4-layers §2.6 / §3.2]
var resupply_used: int = 0          # L1 补给装填：每局 1 次
var resupply_armed: bool = false    # 已装填，下一场战斗开局兑现 E +60
var deep_drilled: Array = []        # L3 深层钻探：每位 1 次
var deep_drill_count: int = 0

func _init(p_seed: int = P.RNG_SEED_DEFAULT, p_mode: int = 0, p_first_run: bool = false) -> void:
	rng = SimRng.new(p_seed)
	clock = SimClock.new(p_mode, true)
	player = PlanetBody.new(0)
	enemy = PlanetBody.new(1)
	resolver = CombatResolver.new()
	economy = Economy.new()
	first_run = p_first_run
	schedule = EncounterSchedule.new(p_first_run)
	# 深层钻探计数表：每位 1 次，初值全 0（长度 = 位数，避免运行期扩容）
	for _k in range(P.SLOT_COUNT):
		deep_drilled.append(0)

	# 出生位随框尺寸重设（内壁 6.40×3.60 ⇒ 球心活动 ±2.48 × ±1.08）[缺陷修复 v4.1]
	player.setup("星舵", -1.50, -0.60, 2.2, 1.6)
	player.set_tilt(P.TILT_INIT)
	player.set_spin(P.SPIN_INIT_H)
	player.set_rho(P.RHO_INIT)
	player.int_val = P.INT_INIT

	enemy.setup("拾荒大师", 1.50, 0.60, -2.0, -1.4)
	enemy.set_tilt(15.0)
	enemy.set_spin(P.SPIN_INIT_H)
	enemy.set_rho(P.RHO_INIT)
	enemy.int_val = P.ENEMY_INT_INIT

	# 免费门（恒星点燃 / 吸积成球）开局直接算过了
	while gate_index < P.GATES.size() and String(P.GATES[gate_index]["kind"]) == "free":
		gate_years.append(0.0)
		gate_index += 1
	economy.ep = P.EP_START          # v257：元素图用 EP，开局给一笔
	economy.rp = P.TREE_START_TP      # v27：开局给一笔科技点，第一层能点
	economy.mp = P.TREE_START_MP      # v27：魔法点也先给一点，让两边都能试
	if p_first_run:
		economy.add_rp(P.FIRST_RUN_RP)     # 首局白送 +20 RP [数值档 §4.2]

	# 经营界面手动拖球：开局若在经营模式，自转相位一帧都不自动走
	if not clock.is_combat():
		player.auto_spin = false
		enemy.auto_spin = false

func bodies() -> Array:
	return [player, enemy]

func body_of(pid: int):
	if pid == 0:
		return player
	return enemy

# ============================ 模式 ============================
## 进战斗：自动自转关掉（战斗里球转不转与建造无关，白模也不转）——
## 但双方仍然要转（视觉），所以保留 auto_spin；经营界面由 view 手动拖球时置假。
func set_mode_combat() -> void:
	clock.enter_combat()
	player.auto_spin = true
	enemy.auto_spin = true

func set_mode_galaxy() -> void:
	clock.exit_combat()
	# 航行态球是**在转**的（这一屏的整个卖点），语义上必须 auto_spin=true；
	# 但视觉相位由 galaxy_view.spin_phase 驱动，这里不参与渲染
	player.auto_spin = true
	enemy.auto_spin = true

## 进经营：手动拖球 ⇒ 双方自转相位都不再自动推进 [总纲 §2.2]
func set_mode_manage() -> void:
	clock.exit_combat()
	player.auto_spin = false
	enemy.auto_spin = false

func is_combat() -> bool:
	return clock.is_combat()

# ============================ v8 时间线 / 倍率 / 主动迎敌 ============================
## 当前时间倍率（唯一存放在 clock，sim 只做转发 —— 两个副本一定会不同步）
func time_scale() -> float:
	return clock.time_scale

func set_time_scale(v: float) -> float:
	return clock.set_time_scale(v)

## 按档位表挪一格（dir = +1 快 / −1 慢）。不是简单 ±step：档位是对数的，等距步长在
## 0.1–100 区间里要么跨太远要么几乎不动。返回挪完的实际倍率。
func bump_time_scale(dir: int) -> float:
	var cur: float = time_scale()
	var presets: Array = P.TIME_SCALE_PRESETS
	var idx: int = 0
	for i in range(presets.size()):
		if float(presets[i]) <= cur + 1e-9:
			idx = i
	if dir > 0:
		idx = mini(idx + 1, presets.size() - 1)
	elif dir < 0:
		idx = maxi(idx - 1, 0)
	return set_time_scale(float(presets[idx]))

## 当前年是战略时钟的唯一读数（1 GD ≡ 1 年，见 P.SECONDS_PER_YEAR）
func year_now() -> float:
	return clock.gd_time

# ============================ v10 球本体成长 ============================
## 档位 = L0 环段数（0..4）；半径/质量/屏幕尺寸全部由 P.body_spec(stage) 给，
## sim 只负责「把半径同步给球体」，视图只负责「读同一份 spec 上色/换大小」。
func body_stage() -> int:
	return P.body_stage_from_rings(economy.ring_segments())

func body_spec() -> Dictionary:
	return P.body_spec(body_stage())

## 把档位同步到球体半径（可行域由 PlanetBody.set_radius 一并重算）
## 每帧调一次：环段被炸掉时球会立刻缩回去 —— 规格是推导出来的，不是存档里的标志位
func _sync_body_radius() -> void:
	player.set_radius(P.body_radius(body_stage()))

## 下一场「还没结算」的遭遇（-1 = 四场打完）
func next_encounter_index() -> int:
	for i in range(P.ENCOUNTER_COUNT):
		if not bool(schedule.fired_flags[i]):
			return i
	return -1

## 主动迎敌（v8）：立刻开打**下一场**，跳过剩余等待。不花任何资源，代价就是时间本身
## —— 你少了一截建造/生产，敌人还是同一档强度。这是「加速主义」的自然后果，不另加惩罚。
func cmd_engage_early() -> Dictionary:
	if result_open():
		return {"ok": false, "reason": "先关掉结算面板"}
	if is_combat():
		return {"ok": false, "reason": "已在战斗中"}
	var i: int = next_encounter_index()
	if i < 0:
		return {"ok": false, "reason": "四场遭遇已全部结算"}
	if not cmd_engage(i):
		return {"ok": false, "reason": "该场无法迎战"}
	return {"ok": true, "reason": "", "index": i, "name": String(P.ENCOUNTER_NAMES[i])}

## 时间线数据：HUD 只渲染，不自己算年/状态；断言直接比这张表
## 状态机：done（已结算）｜ pending（到点等抉择）｜ next（下一个待打）｜ future（还没到点）
func timeline_model() -> Dictionary:
	var marks: Array = []
	var next_i: int = -1
	for i in range(P.ENCOUNTER_COUNT):
		var fired: bool = bool(schedule.fired_flags[i])
		var state: String = "done" if fired else "future"
		if not fired and next_i < 0:
			next_i = i
			state = "pending" if schedule.pending_index == i else "next"
		var res: int = P.BATTLE_NONE
		var got_rp: float = 0.0
		for e in encounter_log:
			if int(e["index"]) == i:
				res = int(e["result"])
				got_rp = float(e["rp"])
		marks.append({
			"index": i, "year": float(P.ENCOUNTER_GD[i]),
			"name": String(P.ENCOUNTER_NAMES[i]), "state": state, "fired": fired,
			"result": res, "rp": got_rp,
		})
	var next_year: float = float(P.ENCOUNTER_GD[next_i]) if next_i >= 0 else -1.0
	return {
		"span": float(P.RUN_GD_MVS), "now": clock.gd_time,
		"marks": marks, "next_index": next_i, "next_year": next_year,
		"remaining": maxf(next_year - clock.gd_time, 0.0) if next_i >= 0 else 0.0,
		"count": schedule.count_fired(), "total": P.ENCOUNTER_COUNT,
		"scale": time_scale(), "decide_open": schedule.pending_index >= 0,
		"decide_left": maxf(schedule.pending_t, 0.0),
	}

# ============================ 主 tick ============================
var paused: bool = false   # v152：造星页/开场选择期间冻结模拟

func tick(dt: float) -> void:
	if paused:
		return
	if awaiting_first_throw and is_combat() and not battle_over and dt > 0.0:
		serve_wait += dt
		if serve_wait < P.SERVE_TIMEOUT:
			return
		awaiting_first_throw = false                      # 开球前一切静止（敌我不动、不结算）
	if dt > 0.0 and is_finite(dt):
		violence = maxf(0.0, violence - P.VIOLENCE_DECAY_PER_SEC * dt)   # v64：时间会冲淡恶名
		economy.pop_growth_mult = 1.0 if has_human() else 0.0
		# v200：三勾齐 ⇒ 四维信号出现；窗口耗尽 ⇒ 本局结束
		if signal_years < 0.0 and clear_ready():
			signal_years = float(clock.gd_time)
		if signal_years >= 0.0 and not run_over and signal_left() <= 0.0:
			end_run("四维之门关闭：没在窗口期内进去")
		_check_branches()
		if last_hit_t > 0.0:
			last_hit_t = maxf(0.0, last_hit_t - dt)
		if regen_block_t > 0.0:
			regen_block_t = maxf(0.0, regen_block_t - dt)
		_check_events()
		if is_combat() and not battle_over:
			_core_last_stand()
		if is_combat() and not battle_over and enemy != null:
			var tr2: Dictionary = trait_of(battle_index)
			if String(tr2["key"]) == "regen" and enemy.int_val > 0.0 and regen_block_t <= 0.0:
				enemy.int_val = minf(enemy.int_val + float(tr2["val"]) * dt,
					float(P.ENEMY_INT_INIT) * 2.0)
	if dt <= 0.0 or not is_finite(dt):
		return
	# 结算面板未关闭 ⇒ sim 整体冻结：combat_time / gd_time 都不推进 [v6 §6.2 硬规则 1]
	if panel_open:
		return
	tick_count += 1
	clock.tick(dt)
	_sync_body_radius()          # v10：环段数 → 球半径（每帧推，被炸掉会立刻缩回）

	if hardstop_t > 0.0:
		hardstop_t -= dt
		if hardstop_t < 0.0:
			hardstop_t = 0.0
	if slam_cd_t > 0.0:
		slam_cd_t -= dt
		if slam_cd_t < 0.0:
			slam_cd_t = 0.0

	# v40：所有"冷却/窗口"计时器都必须在 tick 里递减（之前投掷冷却漏了，导致只扔得了一发）
	if throw_cd_t > 0.0:
		throw_cd_t = maxf(0.0, throw_cd_t - dt)
	if strike_cd_t > 0.0:
		strike_cd_t = maxf(0.0, strike_cd_t - dt)
	if ram_t > 0.0:
		ram_t = maxf(0.0, ram_t - dt)
	if strike_t > 0.0:
		_strike_tick(dt)

	# v45：建筑每秒产出点数 + 经营性加成同步
	var inc: Dictionary = building_income()
	economy.rp += float(inc["tp"]) * dt
	economy.mp += float(inc["mp"]) * dt
	economy.build_speed = 1.0 + float(bonus().get("build_speed", 0.0))

	if clock.is_combat():
		_tick_combat(dt)
	else:
		_tick_manage(dt)

## 战斗层：球体运动 + 前摇 + 敌 AI + 投射物 + 墙体受力结算 + 结局判定 [总纲 §2.1]
func _tick_combat(dt: float) -> void:
	if battle_result != P.BATTLE_NONE:
		return
	player.tick(dt)
	enemy.tick(dt)
	_jitter_tick(dt)
	_tick_means(dt)
	_enemy_ai_tick(dt)
	sync_collide_mult()
	resolver.tick(dt, bodies())
	# v130：只读"新事件"（不消费事件流，视图仍可 drain）
	#   ⚠️ 不能每帧重扫整个 events：视图没 drain 时旧命中会被反复读到，
	#   计时器永远被重置（第一版就是这么错的）
	if resolver.events.size() < _hit_ev_seen:
		_hit_ev_seen = 0        # 事件被 drain 掉了，重新计数
	while _hit_ev_seen < resolver.events.size():
		var ev: Dictionary = resolver.events[_hit_ev_seen]
		_hit_ev_seen += 1
		if String(ev.get("type", "")) == "collide" and int(ev.get("a", -1)) == 0:
			last_collide_dmg = float(ev.get("dmg_b", 0.0))
			last_hit_t = 1.2
		if String(ev.get("type", "")) == "hit":
			var dmgv: float = float(ev.get("dmg", 0.0))
			last_hit_dmg = dmgv
			last_hit_t = 1.2
			if int(ev.get("target", -1)) == 1:
				battle_hits_enemy += 1
				battle_dmg_enemy += dmgv
				interrupt_enemy_windup()      # v282：打中敌方就打断它的蓄力
			elif int(ev.get("target", -1)) == 0:
				battle_hits_taken += 1
				battle_dmg_taken += dmgv
	resolver.settle_body_walls(player)
	resolver.settle_body_walls(enemy)
	resolver.settle_body_body(player, enemy)      # v9：两球接触 → 分离 + 反弹 + 双向伤害
	_evaluate_battle()

## 经营界面：施工与产出走 GD 时钟，球缓速漂移；遭遇排程按 GD 触发 [总纲 §2.1]
## ⚠️ v4.2：运营期**不再自动自转**（改为玩家手动拖球），球只保留缓速漂移。
func _tick_manage(dt: float) -> void:
	var sdt: float = dt * time_scale()      # 战略时间：玩家倍率乘进来的那一份
	player.tick(sdt * MANAGE_DRIFT_SCALE)
	var gd_step: float = clock.gd_delta
	if gd_step > 0.0:
		economy.add_energy(P.STELLAR_ENERGY_PER_YEAR * gd_step)   # v156：恒星供能（前期唯一能量来源）
		# v283b: RP 树里的能量再生（power2 潮汐发电等）
		#   注意：这两个键属于 tech_tree，不是材料线的 bonus()。
		var regen_m: float = tech.energy_regen_mult() - 1.0
		if regen_m > 0.0:
			economy.add_energy(P.STELLAR_ENERGY_PER_YEAR * regen_m * gd_step)
		economy.tick_gd(gd_step, player.rho, player.spin_period_h)
		economy.pop_growth_mult = 1.0 if has_human() else 0.0
	# v200：三勾齐 ⇒ 四维信号出现；窗口耗尽 ⇒ 本局结束
	if signal_years < 0.0 and clear_ready():
		signal_years = float(clock.gd_time)
	if signal_years >= 0.0 and not run_over and signal_left() <= 0.0:
		end_run("四维之门关闭：没在窗口期内进去")
	# v284：MVS 单局 60 年到期必须收束（此前 60 年只是个数字，玩家可以无限玩下去）
	if not run_over and clock != null and clock.gd_time >= P.RUN_GD_MVS:
		end_run("六十年期满：母星带着它吞下的一切，滑出这颗恒星的引力井")
	_check_branches()      # 年份走过了才可能触发"火星/氧灾"
	# v127：施工空出来就继续下一座批量升级
	if economy.job.is_empty() and _upgrade_queue.size() > 0:
		var nxt: int = int(_upgrade_queue.pop_front())
		economy.queue_upgrade(nxt, player.rho, player.spin_period_h)
	schedule.tick_gd(clock.gd_time)
	# 到点未抉择 → 默认迎战（防挂机）[design-v4-layers §4.1]
	# ⚠️ 叠乘子必须在 tick_decide **之前**读：它内部会 engage 并把 consecutive_avoids 归零，
	#    否则「战败残部 ×1.25 / 规避 ×1.25」在自动迎战这条路上会静默失效
	# 新的待决遭遇 ⇒ 重置"掠过已试"（每场只判定一次）
	if schedule.pending_index != _flee_pending_seen:
		_flee_pending_seen = schedule.pending_index
		flee_attempted = false
	var carry_mult: float = schedule.avoid_mult()
	var auto_i: int = schedule.tick_decide(sdt)
	if auto_i >= 0:
		var base_int: float = P.FIRST_RUN_ENC1_INT if (auto_i == 0 and first_run) else float(P.ENCOUNTER_INT[auto_i])
		_begin_battle(auto_i, base_int * carry_mult)
		_consume_resupply()      # 自动迎战也走同一个兑现点
		set_mode_combat()

func _jitter_tick(dt: float) -> void:
	jitter_t -= dt
	if jitter_t > 0.0:
		return
	jitter_t += P.ENEMY_DPS_JITTER_INTERVAL
	player.vel_x += rng.range_float(-P.ENEMY_DPS_JITTER_AMP, P.ENEMY_DPS_JITTER_AMP)
	enemy.vel_x += rng.range_float(-P.ENEMY_DPS_JITTER_AMP, P.ENEMY_DPS_JITTER_AMP)

func _enemy_ai_tick(dt: float) -> void:
	if battle_over:
		return
	windup_immune_t = maxf(0.0, windup_immune_t - dt)
	# v282 预告：蓄力 0.55s 后冲撞。蓄力**含在**攻击间隔里（不是额外加时间），
	# 否则敌人 DPS 会被预告吃掉，60 秒承伤预算全部落空（v282 第一版就是这样，被预算断言抓到）。
	if enemy_windup > 0.0:
		enemy_windup = maxf(0.0, enemy_windup - dt)
		if enemy_windup <= 0.0:
			var mult: float = P.ENEMY_WINDUP_DAMP_MULT if windup_dampened else 1.0
			windup_dampened = false
			_enemy_fire(mult)
			enemy_atk_t = P.ENEMY_ATTACK_INTERVAL
		return
	enemy_atk_t = maxf(0.0, enemy_atk_t - dt)
	if enemy_atk_t > P.ENEMY_WINDUP_SEC:
		return
	enemy_windup = P.ENEMY_WINDUP_SEC
	windup_dampened = false
	windups_started += 1
	events_pending.append({"id": "windup_%d" % windups_started,
		"text": "敌方正在蓄力——打它一下可以削弱冲撞", "rp": 0.0})


## 蓄力进度 0..1（给视图：光环闪烁/描边）
func enemy_windup_ratio() -> float:
	if enemy_windup <= 0.0:
		return 0.0
	return clampf(1.0 - enemy_windup / maxf(0.01, P.ENEMY_WINDUP_SEC), 0.0, 1.0)


## 打断蓄力（任何对敌伤害都会走这里）
func interrupt_enemy_windup() -> bool:
	if enemy_windup <= 0.0:
		return false
	if windup_immune_t > 0.0:
		return false                 # 冷却中：这一下不削伤（防止敌人被压成木桩）
	windup_dampened = true           # v282：打断 = 削伤 35%，不是取消
	windups_interrupted += 1
	windup_immune_t = P.ENEMY_WINDUP_INTERRUPT_CD
	events_pending.append({"id": "windup_broken_%d" % windups_interrupted,
		"text": "蓄力被打断：这一发冲撞只剩 %d%% 伤害" % int(round(P.ENEMY_WINDUP_DAMP_MULT * 100.0)),
		"rp": 0.0})
	return true

## 敌方输出（E1 口径修正）：
##   单发伤害 = enemy_dps × ENEMY_ATTACK_INTERVAL = 1.04 / 1.30 / 1.56 / 1.82
##   ⚠️ **不走 PROJ_DAMAGE_BASE(14)** —— 那条路是玩家的引力弹弓，专属 14×k_sling
## 冲撞（v39）：不再生成投射物 —— 给敌方一个朝玩家的冲量，并在同一拍结算"贴身伤害"。
##   ⚠️ 当前 GRAZE=1.0 ⇒ 每次冲撞都按命中算（数值口径不变，便于验证"零弹幕"）；
##   下一轮做"擦过/躲开减伤"时把 GRAZE 调到 0.5 并重算 60 秒承伤。
func _enemy_fire(dmg_mult: float = 1.0) -> void:
	if enemy == null or player == null:
		return
	var dx: float = player.pos_x - enemy.pos_x
	var dy: float = player.pos_y - enemy.pos_y
	var d: float = sqrt(dx * dx + dy * dy)
	if d > 1e-4:
		enemy.vel_x += dx / d * P.ENEMY_RAM_SPEED
		enemy.vel_y += dy / d * P.ENEMY_RAM_SPEED
	ram_t = P.ENEMY_RAM_WINDOW
	var dmg: float = enemy_dps * P.ENEMY_ATTACK_INTERVAL \
		* (1.0 - float(effects()["armor"])) * (1.0 - float(bonus().get("defense", 0.0))) * P.ENEMY_RAM_GRAZE * dmg_mult
	dmg = _mantle_guard(dmg)
	player.damage(dmg)

# ============================ 胜负（§3.4 四态，有序）============================
## 判定优先级：DRAW(同帧双碎) > LOSS(我方) > WIN(敌方) > TIMEOUT(90s)
##   DRAW 必须压最前，否则「同归于尽」会变成「谁先被 tick 到谁先死」的随机结果 [v6 §3.1]
func _evaluate_battle() -> void:
	if battle_result != P.BATTLE_NONE:
		return
	var p_down: bool = player.int_val <= 0.0
	var e_down: bool = enemy.int_val <= 0.0
	var r: int = P.BATTLE_NONE
	if p_down and e_down:
		r = P.BATTLE_DRAW
	elif p_down:
		r = P.BATTLE_LOSS
	elif e_down:
		r = P.BATTLE_WIN
	elif clock.combat_time >= P.COMBAT_MAX_SEC:
		r = P.BATTLE_TIMEOUT
	if r == P.BATTLE_NONE:
		return
	finish_battle(r)

## 结算一场（唯一出口）：结局 → INT 处理 → 战利品**只算不入账** → 残部/掠金 → 面板出现
func finish_battle(r: int) -> void:
	if battle_result != P.BATTLE_NONE:
		return
	battle_result = r
	battle_over = true
	combats_finished += 1
	loser_pid = -1
	if r == P.BATTLE_WIN:
		loser_pid = enemy.pid
	elif r == P.BATTLE_LOSS or r == P.BATTLE_DRAW:
		loser_pid = player.pid

	# ---- INT 处理 [v6 §3.3] ----
	if r == P.BATTLE_LOSS:
		player.apply_defeat_floor()
		defeats += 1
		if defeats >= P.DEFEAT_LIMIT:
			end_run("被击毁：连续 %d 次战败" % defeats)                  # 我方保底 15，敌方保留当前值
	elif r == P.BATTLE_DRAW:
		player.apply_defeat_floor()                  # 双方均取保底 15
		enemy.apply_defeat_floor()
	# WIN：我方保留战后值；TIMEOUT：双方保留当前值（不回满、不保底）

	# ---- 战利品（此刻只是算出来给面板看，**入账在关面板那一帧**）[v6 §6.2 硬规则 2] ----
	battle_loot = compute_loot(r)
	encounter_log.append({
		"index": battle_index, "result": r,
		"rp": float(battle_loot.get("rp", 0.0)),
	})
	# 随机奖励（v12）：开关关着就完全走旧路径，一行数值都不动
	battle_extra = {}
	if P.LOOT_RANDOM_ENABLED and float(battle_loot["rp"]) > 0.0:
		var rolled: Dictionary = LootScript.roll_battle(battle_index, float(battle_loot["rp"]))
		battle_loot["rp"] = float(rolled["rp"])
		battle_extra = rolled

	# ---- LOSS 掠金 25%（**不扣 GD**，v2 的 GD −10 与 56 可施工口径冲突）[v6 §3.3] ----
	if r == P.BATTLE_LOSS:
		var keep: float = 1.0 - P.LOSS_METAL_SKIP
		economy.metal = max(0.0, economy.metal * keep)

	# ---- LOSS / TIMEOUT：残部并入下一场 ×1.25（复用规避的同一套常量）[v6 §3.3] ----
	if r == P.BATTLE_LOSS or r == P.BATTLE_TIMEOUT:
		schedule.carry_over_enemy()

	if r == P.BATTLE_LOSS or r == P.BATTLE_DRAW:
		resolver.events.append({"type": "defeat", "loser": player.pid,
			"x": player.pos_x, "y": player.pos_y})
	resolver.events.append({"type": "battle_end", "result": r})

	# 面板出现 = sim 冻结起点
	panel_open = true

## 当前生效的科技效果（v14）：元素图为主；grid3x3 模式退回旧的 3×3 科技树。
## 战斗/经营代码**只读这一个入口**，不直接摸 tech / element 两套实现。
func effects() -> Dictionary:
	if P.ELEMENT_TECH_MODE == "elements":
		return ElementTreeScript.effects(elements)
	# v258：web20 模式下元素图是玩家真正在点的那张，效果应当并进来。
	# 但合并会改变战斗标定，所以先用开关挡住（ELEMENT_EFFECTS_IN_SIM）。
	var out: Dictionary = _effects_from_tech()
	if not P.ELEMENT_EFFECTS_IN_SIM:
		return out
	var el: Dictionary = ElementTreeScript.effects(elements)
	for k in el.keys():
		if not out.has(k):
			out[k] = el[k]
			continue
		var a: float = float(out[k])
		var b: float = float(el[k])
		match String(k):
			"armor":
				out[k] = clampf(a + b, 0.0, 0.6)
			"repair_start":
				out[k] = clampf(a + b, 0.0, 0.5)
			"bombard_cd", "sling_windup":
				out[k] = clampf(a + b, 0.4, 1.0)
			"int_bonus", "energy_cap", "energy_start":
				out[k] = a + b
			_:
				# 倍率类：两边都是 (1 + Σval)，直接相加会多出一个 1（曾把轰炸从 ×1.21 变成 ×2.21）
				out[k] = a + b - 1.0
	return out


## RP 树（tech_tree）那一半的效果（原来 effects() 的内联体，抽出来给上面合并用）
func _effects_from_tech() -> Dictionary:
	return {
		"bombard_mult": tech.bombard_mult(), "rp_mult": tech.rp_mult(),
		"sling_power": 1.0, "build_speed": 1.0, "bombard_cd": 1.0, "sling_windup": 1.0,
		"int_bonus": tech.int_bonus(), "energy_cap": tech.energy_cap_bonus(),
		"energy_start": tech.energy_start_bonus(),
		"armor": tech.armor(), "repair_start": tech.repair_start(),
	}

## v295：施工完工的一句话（纯函数，便于断言；视图只负责 push）
func build_done_text(i: int) -> String:
	if i < 0 or i >= economy.slots.size():
		return ""
	var sl: Dictionary = economy.slots[i]
	var kind: int = int(sl["kind"])
	if kind == P.B_NONE:
		return ""
	var lv: int = int(sl["level"])
	var nm: String = String(P.BUILDINGS[kind]["name"])
	var res: String = String(P.BUILDINGS[kind]["res"])
	var out: float = economy.slot_output(kind, lv, player.rho)
	var unit: String = "能量" if res == "e" else ("金属" if res == "m" else "力场")
	return "完工：%s Lv%d（%s 每年 +%.1f）" % [nm, lv, unit, out]


## v295：吸收完成的一句话
func absorb_done_text() -> String:
	return "吸收完成：已吞下 %d 颗，母星颜色与地形随组成更新（Tab 看物质页）" % int(absorbed_count)


## v303：科技面板首屏减负 —— 不叫"因果之门"，也不把 12 步全摊开
func gate_head_text() -> String:
	return "星球改造：%s ｜ ✓ 已过 ｜ ▶ 现在能过 ｜ · 还没到" % layer_name()


## 只展开"已过 + 下一步 + 再下一步"，其余折叠成一句；最多 6 行
func gate_window_lines(max_show: int = 5) -> Array:
	var out: Array = []
	var total: int = P.GATES.size()
	var first: int = maxi(0, int(gate_index) - 3)          # 已过的只回看 3 步
	var last: int = mini(total, int(gate_index) + 2)      # 往后只看 2 步
	var lines: Array = gate_lines()
	for i in range(first, last):
		out.append(String(lines[i]))
	if last < total:
		out.append("…还有 %d 步没展开（先把第 %d 步过掉）" % [total - last, int(gate_index) + 1])
	if out.size() > max_show:
		out = out.slice(out.size() - max_show, out.size())
	return out


## v299：层级推进的一句话（门链可见数量跟着变，值得说一声）
func layer_advance_text(from_layer: int, to_layer: int) -> String:
	if to_layer <= from_layer:
		return ""
	var lo: String = String(P.LAYER_NAMES[clampi(from_layer, 0, P.LAYER_NAMES.size() - 1)])
	var hi: String = String(P.LAYER_NAMES[clampi(to_layer, 0, P.LAYER_NAMES.size() - 1)])
	var gates: int = int(P.LAYER_GATE_CAP[clampi(to_layer, 0, P.LAYER_GATE_CAP.size() - 1)])
	return "阶段推进：%s → %s（门链展开到 %d 道）" % [lo, hi, gates]


## v298：遭遇来袭的一句话（此前只有界面切换 + HUD 一行，没有任何"开打了"的提示）
func encounter_text(i: int, int_val: float = -1.0) -> String:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return ""
	var v: float = int_val
	if v < 0.0:
		v = enemy.int_val if enemy != null else 0.0
	return "遭遇 %d 来袭：%s（INT %.0f）" % [i + 1, String(P.ENCOUNTER_NAMES[i]), v]


## v297：连败预警 —— 让玩家知道"再输一场就结束"，而不是突然被击毁
func defeat_warning_text() -> String:
	var limit: int = int(P.DEFEAT_LIMIT)
	if limit <= 0:
		return ""
	if defeats >= limit - 1 and defeats < limit:
		return "警告：再战败一场就会被击毁（%d/%d）" % [defeats, limit]
	return ""


## v296：元素格点亮后的"立刻可感知"文案（效果增量，纯函数）
func element_learn_text(id: String, before: Dictionary, cost: float) -> String:
	var ET = load("res://src/sim/element_tree.gd")
	var after: Dictionary = ET.effects(elements)
	var parts: Array = []
	for k in after.keys():
		var a0: float = float(before.get(k, 0.0))
		var a1: float = float(after[k])
		if absf(a1 - a0) > 0.0001:
			parts.append("%s %+.2f" % [String(k), a1 - a0])
	var extra: String = " / ".join(PackedStringArray(parts)) if parts.size() > 0 else "无变化"
	return "点亮「%s」花费 %.0f EP ｜ 效果 %s" % [id, cost, extra]


## v296：材料格的解锁文案
func mat_pick_text(id: String) -> String:
	var nm: String = id
	for mat in P.MAT_LINES.keys():
		for nn in P.MAT_LINES[mat]["nodes"]:
			if String(nn["id"]) == id:
				nm = String(nn["name"])
	return "解锁材料格：%s（外壳 / 中层 / 内核都可按它改造）" % nm


## 存档快照（v264）：把"要带下去的那几样"抽成纯数据。
## **不碰文件** —— 落盘交给 save_io，这样两边各自可测。
func save_snapshot(p_year: int = 0) -> Dictionary:
	var tech_ids: Array = []
	if tech != null:
		tech_ids = (tech.unlocked as Array).duplicate()
	return SaveState.capture(elements, tech_ids, float(economy.rp), float(economy.ep),
		p_year, int(P.RNG_SEED_DEFAULT))


## 存档路径（v267）：一个固定档位。以后要分槽再加下标。
const SAVE_PATH: String = "user://stellar_save.json"


## 存档（v267）：抽快照 → 原子写。返回 OK 才算存上。
## path 可传别的路径（测试用），默认就是 SAVE_PATH。
func save_now(p_year: int = 0, path: String = "") -> int:
	var p: String = SAVE_PATH if path == "" else path
	return SaveIOScript.save_atomic(p, save_snapshot(p_year))


## 读档（v267）：没有存档或读不出来返回 false（调用方当"新开局"处理）
func restore_from(path: String = "") -> bool:
	var p: String = SAVE_PATH if path == "" else path
	var d: Dictionary = SaveIOScript.load_save(p)
	if d.is_empty():
		return false
	return apply_snapshot(d)


## 节流自动存档（v267）：每隔 AUTOSAVE_SEC 秒一次，别每帧写盘。
## 返回 true 表示这一帧真的写了。
var autosave_cooldown: float = 0.0

func autosave_if_due(dt: float, p_year: int = 0, path: String = "") -> bool:
	autosave_cooldown -= dt
	if autosave_cooldown > 0.0:
		return false
	autosave_cooldown = float(P.AUTOSAVE_SEC)
	return save_now(p_year, path) == OK


## 读档（v264）：先过 save_state 的校验，成功才动状态；失败一分不改。
func apply_snapshot(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	var ss = SaveState.new()
	if not ss.from_dict(d):
		return false
	elements = (ss.element_unlocked as Array).duplicate()
	if tech != null:
		tech.unlocked = (ss.tech_unlocked as Array).duplicate()
	economy.rp = float(ss.rp)
	economy.ep = float(ss.ep)
	return true


## 领悟一个元素（v14）：扣 EP、写进 elements、并把经营性效果同步给 economy
## v260：**去掉了 `ELEMENT_TECH_MODE == "elements"` 这道门**。
## 那道门是 v14 的老逻辑（"web20 走互斥树，不走元素图"），但现在的默认界面
## 显示的就是元素图（element_panel），玩家点它调的就是这里 ——
## 门留在那儿 = 点了一律返回 ok:false = 界面上"点了没反应"。
func learn_element(id: String) -> Dictionary:
	var r: Dictionary = ElementTreeScript.learn(id, elements, economy)
	if bool(r["ok"]):
		_sync_effects()
	return r

## 把"经营性"效果推给 economy（build_speed 这类 economy 自己要读的数）
func _sync_effects() -> void:
	economy.build_speed = float(effects()["build_speed"])

## 战利品三通道 [v6 §4.1 / §4.4]
##   WIN   全额：RP 3·T ／ M ceil(敌INT/14)·10·0.5 ／ SM T
##   DRAW  半额：RP ceil(3T/2)、M ceil(M/2)，**SM 恒 0**（meta 货币不能靠自杀换）
##   LOSS  0 / 0 / 0
##   TIMEOUT 0 / 0 / 0
## v138：开打之前先算"这一仗值不值"（掉落 ↔ 弹药消耗）
## v139：根据预览给出"打不打"的建议（确定性规则，不是随机台词）
## v140：跳过这一场"省下什么 / 失去什么"（让"不打"也有数字）
## v143：挨打之后要花多少钱修回来（和结算面板同一口径）
## v144：挨几拍就把这一场的收益吃光（盈亏平衡点，不含假设的时长）
## v145：弹种对比（同样的敌人，不同弹药要几发、净多少）
func ammo_compare(i: int) -> Array:
	var out: Array = []
	var keep: int = attack_mode
	for mi in range(P.ATTACK_MODES.size()):
		if not attack_mode_available(mi):
			continue
		attack_mode = mi
		var lp: Dictionary = loot_preview(i)
		out.append({"key": String(P.ATTACK_MODES[mi]["key"]), "name": String(P.ATTACK_MODES[mi]["name"]),
			"shots": int(lp["shots"]), "ammo_m": int(lp["ammo_m"]), "net_m": int(lp["net_m"])})
	attack_mode = keep
	return out


func breakeven_hits(i: int) -> int:
	var rp: Dictionary = repair_preview()
	var per_hit: float = float(rp["per_hit_m"])
	if per_hit <= 1e-9:
		return 99
	var lp: Dictionary = loot_preview(i)
	if lp.is_empty():
		return 0
	var gain: float = float(lp["m"])
	if gain <= 0.0:
		return 0
	return int(floor(gain / per_hit))


func repair_preview() -> Dictionary:
	var ip: Dictionary = incoming_preview()
	var gap: float = maxf(0.0, float(P.INT_MAX) - player.int_val)
	return {
		"per_hit_m": float(ip["actual"]) * P.INT_REPAIR_METAL_PER_POINT,
		"gap_m": gap * P.INT_REPAIR_METAL_PER_POINT,
		"full_m": float(P.INT_MAX) * P.INT_REPAIR_METAL_PER_POINT,
		"gap": gap,
	}


func skip_preview(i: int) -> Dictionary:
	var lp: Dictionary = loot_preview(i)
	if lp.is_empty():
		return {}
	return {
		"save_m": float(lp["ammo_m"]),
		"save_e": float(lp["ammo_e"]),
		"lose_rp": float(lp["rp"]),
		"lose_sm": int(lp["sm"]),
	}


func engage_advice(i: int) -> String:
	var lp: Dictionary = loot_preview(i)
	if lp.is_empty():
		return ""
	var idx: int = i if i >= 0 else maxi(0, battle_index)
	var enemy_int: float = float(lp.get("shots", 0.0)) * P.PROJ_DAMAGE_BASE
	# ① 打不过：敌方 INT 明显高于自己
	if enemy_int > player.int_val * 1.25:
		return "建议：跳过（敌 INT 远高于你）"
	# ② 金属撑不住第二场
	if float(lp["net_m"]) < 0.0 and economy.metal < float(lp["ammo_m"]) * 2.0:
		return "建议：先攒金属再打"
	# ③ 这一场能补你不缺的东西
	if int(lp["sm"]) > 0 and not routes_unlocked.has("metal"):
		return "建议：打（能给特种金属，解锁金属线）"
	# ④ 净亏金属但换 RP
	if float(lp["net_m"]) < 0.0:
		return "建议：可打（亏金属换 RP）"
	return "建议：打（净收益为正）"


func loot_preview(i: int) -> Dictionary:
	var idx: int = i if i >= 0 else (battle_index if battle_index >= 0 else 0)
	if idx < 0 or idx >= P.ENCOUNTER_COUNT:
		return {}
	var tier: int = schedule.tier_of(idx)
	var rp: float = P.LOOT_RP_PER_TIER * float(tier) \
		* float(effects()["rp_mult"]) * starmap.mod("loot_rp")
	var enemy_int: float = float(P.ENCOUNTER_INT[idx]) * starmap.mod("enemy_int")
	if idx == 0 and first_run:
		enemy_int = P.FIRST_RUN_ENC1_INT * starmap.mod("enemy_int")
	# 掉落口径固定按"14 点/发"折算（见 compute_loot），弹药消耗按当前弹种算
	var shots_loot: float = ceil(enemy_int / P.PROJ_DAMAGE_BASE)
	var loot_m: float = shots_loot * P.MEANS_SLING_METAL * P.SALVAGE_RATIO * starmap.mod("loot_m")
	var mode: Dictionary = P.ATTACK_MODES[attack_mode]
	var shots_need: float = ceil(enemy_int / (P.PROJ_DAMAGE_BASE * attack_power_mult()))
	var ammo_m: float = shots_need * float(mode["m"])
	var ammo_e: float = shots_need * float(mode["e"])
	return {
		"rp": rp, "m": loot_m, "sm": int(P.LOOT_SM_PER_TIER * float(tier)),
		"shots": shots_need, "ammo_m": ammo_m, "ammo_e": ammo_e,
		"net_m": loot_m - ammo_m, "tier": tier,
	}


func compute_loot(r: int) -> Dictionary:
	var zero: Dictionary = {"rp": 0.0, "m": 0.0, "sm": 0}
	if r != P.BATTLE_WIN and r != P.BATTLE_DRAW:
		return zero
	var tier: int = schedule.tier_of(battle_index)
	var rp_mult: float = float(effects()["rp_mult"]) * starmap.mod("loot_rp")
	var rp_full: float = P.LOOT_RP_PER_TIER * float(tier) * rp_mult
	# 「打出去多少发，就按多少发的金属半价回收」：发数 = ceil(敌INT / 单发基准)
	var shots: float = ceil(battle_enemy_int / P.PROJ_DAMAGE_BASE)
	var m_full: float = shots * P.MEANS_SLING_METAL * P.SALVAGE_RATIO * starmap.mod("loot_m")
	if r == P.BATTLE_DRAW:
		return {
			"rp": ceil(rp_full * P.DRAW_LOOT_RATIO),
			"m": ceil(m_full * P.DRAW_LOOT_RATIO),
			"sm": 0,
		}
	return {"rp": rp_full, "m": m_full, "sm": int(P.LOOT_SM_PER_TIER * float(tier))}

## 关面板那一帧：战利品入账（幂等）+ 解冻 [v6 §6.2 硬规则 2]
func close_result_panel() -> Dictionary:
	if not panel_open:
		return {"ok": false, "reason": "结算面板未打开"}
	panel_open = false
	if not battle_preview.is_empty():
		prediction_log.append({
			"est": int(battle_preview.get("shots", 0)),
			"act": int(battle_spend["sling"]),
			"index": battle_index,
		})
	if not loot_claimed:
		economy.add_rp(float(battle_loot["rp"]))
		economy.add_metal(float(battle_loot["m"]))
		economy.add_sm(float(battle_loot["sm"]))
		loot_claimed = true
	return {"ok": true, "loot": battle_loot.duplicate(), "result": battle_result}

## 面板是否要显示（HUD 只读这一个）
func result_open() -> bool:
	return panel_open

## 面板 8 行文案（行序照 [v6 §5.1]）——**数值全在这里算完，view 只画**
##   第 7 行是派生行（loot.m − spend.m），不新增字段：它是 SALVAGE_RATIO 的自检器
## v146：打完回头对一对——预估准不准
## v147：预估偏差统计（打偏/浪费了几发，几场看得出来）
func prediction_bias_text() -> String:
	if prediction_log.size() < 2:
		return ""
	var diff_sum: int = 0
	for e in prediction_log:
		diff_sum += int(e["act"]) - int(e["est"])
	var n: int = prediction_log.size()
	if diff_sum == 0:
		return "近 %d 场：预估基本准（发数零偏差）" % n
	var avg: float = float(diff_sum) / float(n)
	if diff_sum > 0:
		return "近 %d 场：实际平均多打 %.1f 发（预估偏乐观）" % [n, avg]
	return "近 %d 场：实际平均少打 %.1f 发（预估偏保守）" % [n, -avg]


func prediction_text() -> String:
	if battle_preview.is_empty():
		return ""
	var est_shots: int = int(battle_preview.get("shots", 0))
	var est_m: float = float(battle_preview.get("m", 0.0))
	var est_ammo: float = float(battle_preview.get("ammo_m", 0.0))
	var act_shots: int = int(battle_spend["sling"])
	var act_ammo: float = float(battle_spend["m"])
	var act_loot: float = float(battle_loot["m"])
	return "预估：%d 发 / 弹药 M%d / 掉落 M%d　实际：%d 发 / 弹药 M%d / 掉落 M%d" % [
		est_shots, int(est_ammo), int(est_m), act_shots, int(act_ammo), int(act_loot)]


func result_lines() -> Array:
	var e = economy
	var name_e: String = String(P.ENCOUNTER_NAMES[battle_index])
	var head: String = P.battle_result_name(battle_result) + " · " + name_e
	var rp_v: float = float(battle_loot["rp"])
	var m_v: float = float(battle_loot["m"])
	var sm_v: int = int(battle_loot["sm"])
	var int_p: float = player.int_val
	var gap: float = max(0.0, P.INT_MAX - int_p)
	var repair_m: float = gap * P.INT_REPAIR_METAL_PER_POINT
	var net: float = m_v - float(battle_spend["m"])
	# 第 8 行：只用 economy 现有字段（destroyed_count + slots[i].stopped_gd），拿不到就 "—"
	var stopped_n: int = 0
	var stopped_gd: float = 0.0
	if e != null:
		for i in range(e.slots.size()):
			var s: Dictionary = e.slots[i]
			var g: float = float(s["stopped_gd"])
			if g > 0.0:
				stopped_n += 1
				if g > stopped_gd:
					stopped_gd = g
	var row8: String = "—"
	if e != null:
		row8 = "毁 %d · 停产 %d 位（剩 %d GD）" % [e.destroyed_count, stopped_n, int(ceil(stopped_gd))]
	var bad: String = "（保底 15）" if battle_result == P.BATTLE_LOSS else ""
	return [
		head,
		"RP +%d · M +%d · SM +%d" % [int(rp_v), int(m_v), sm_v],
		"INT %.1f / %d%s" % [int_p, int(P.INT_MAX), bad],
		"用时 %.1f s / %d s" % [clock.combat_time, int(P.COMBAT_MAX_SEC)],
		"缺口 %.1f 点 → 修满需 %d M" % [gap, int(ceil(repair_m))],
		"弹弓 %d · 轰炸 %d · 修补 %d · 狂顶 %d ｜ 命中 %d 次 %d 伤" % [
			int(battle_spend["sling"]), int(battle_spend["bomb"]),
			int(battle_spend["repair"]), int(battle_spend["slam"]),
			battle_hits_enemy, int(battle_dmg_enemy)],
		"M %d − %d = %d" % [int(m_v), int(battle_spend["m"]), int(net)],
		row8,
	]

# ============================ 指令（view/输入层唯一入口）============================
func can_order() -> bool:
	return hardstop_t <= 0.0

## 手段前摇中（禁狂顶、禁重复起手、不可取消）[v6 §2.1]
func windup_active() -> bool:
	return bomb_windup_t > 0.0 or repair_windup_t > 0.0

## 投射攻击
##   pid 0 = 玩家引力弹弓：单发 14 × k_sling(ρ)，消耗 M10 · E15 [数值档 §5.1]
##   pid 1 = 敌方：单发 = enemy_dps × 拍点（**绝不经过 PROJ_DAMAGE_BASE**）[v6 §1.2 E1]
## v128：弹种（重弹/轻弹需要对应物质路线）
var attack_mode: int = 0

func attack_mode_key() -> String:
	return String(P.ATTACK_MODES[attack_mode]["key"])


func attack_mode_name() -> String:
	return String(P.ATTACK_MODES[attack_mode]["name"])


func attack_mode_available(idx: int) -> bool:
	if idx < 0 or idx >= P.ATTACK_MODES.size():
		return false
	var need: String = String(P.ATTACK_MODES[idx]["need"])
	if need == "":
		return true
	return routes_unlocked.has(need)


## 循环切换（跳过硬性不可用的）
func cmd_cycle_attack_mode() -> Dictionary:
	for step in range(1, P.ATTACK_MODES.size() + 1):
		var idx: int = (attack_mode + step) % P.ATTACK_MODES.size()
		if attack_mode_available(idx):
			attack_mode = idx
			return {"ok": true, "name": attack_mode_name(), "power": float(P.ATTACK_MODES[idx]["power"])}
	return {"ok": false, "reason": "没有别的弹种可用（要吸收金属/冰星解锁）"}


func attack_power_mult() -> float:
	return float(P.ATTACK_MODES[attack_mode]["power"])


func cmd_attack(pid: int) -> bool:
	if battle_over:
		return false
	if pid == 0 and not can_order():
		blocked_orders += 1
		return false
	var src = body_of(pid)
	var dst = body_of(1 - pid)
	if src == null or dst == null:
		return false
	if pid != 0:
		_enemy_fire()
		return true
	var mode: Dictionary = P.ATTACK_MODES[attack_mode]
	var cost: Dictionary = {"m": float(mode["m"]), "e": float(mode["e"]), "i": 0.0, "p": 0.0}
	if not economy.can_afford(cost):
		return false                         # 资源不足 = 规则拒绝，不计 blocked_orders
	# v283：`proj_bonus`（材料线的"弹道加成"）以前没人消费 = 点了没反馈
	var proj_m: float = tech.proj_bonus_mult()
	if not resolver.spawn_projectile(src, dst, 0,
			float(effects()["sling_power"]) * attack_power_mult() * proj_m):
		return false
	economy.spend(cost)
	battle_spend["sling"] = int(battle_spend["sling"]) + 1
	battle_spend["m"] = float(battle_spend["m"]) + float(mode["m"])
	battle_spend["e"] = float(battle_spend["e"]) + float(mode["e"])
	return true

## 母星颜色（v49）：按组成加权混色。没有组成时给岩石色。
## 星球构造（v51）：把"占比"变成"摆法"
##   layers = [{mat, share}, ...]，从外到内；默认按 composition 里最大的一项当外壳
var shell_mat: String = ""
var mantle_mat: String = ""   # v99：中层（外壳之下）
var core_mat: String = ""     # v100：内核（最里面）
var shell_impact_used: bool = false   # v101：本场外壳撞击特效已用
var mantle_guard_used: bool = false   # v102：本场中层受击特效已用
var core_last_stand_used: bool = false   # v103：本场内核心背水一战已用
var alliances: int = 0   # 说客谈下来的盟约数
var violence: float = 0.0   # 暴力指数（v64）
var battles_fought: int = 0   # v85：主动开打的次数
var aid_used_this_battle: bool = false
var last_hit_dmg: float = 0.0     # v130：最近一次命中的伤害（给 HUD 显示）
var battle_preview: Dictionary = {}   # v146：开战那一刻的预估快照
var prediction_log: Array = []        # v147：每场的预估/实际发数，用于偏差统计
var battle_hits_enemy: int = 0    # v131：这一场打中敌人的次数
var battle_dmg_enemy: float = 0.0 # 这一场对敌总伤害
var battle_hits_taken: int = 0    # 自己被命中的次数
var battle_dmg_taken: float = 0.0
var last_hit_t: float = 0.0       # 显示倒计时
var last_collide_dmg: float = 0.0  # v151：最近一次对撞打掉敌人多少
var _hit_ev_seen: int = 0         # 已读事件下标（防止重复读旧命中）
var _upgrade_queue: Array = []   # v127：批量升级的排队（一次只能施工一座）   # v71：本场是否已叫过援军
var regen_block_t: float = 0.0   # v77：再生被打断的剩余秒数

func default_shell() -> String:
	var best: String = ""
	var bw: float = -1.0
	for k in composition.keys():
		var w: float = float(composition[k])
		if w > bw:
			bw = w
			best = String(k)
	return best if best != "" else "rock"


## 换外壳：**比例不变，只换谁在外面**
func set_shell(mat: String) -> bool:
	if not composition.has(mat):
		return false
	if float(composition[mat]) < P.STRUCT_MIN_SHARE:
		return false                   # 太少，成不了壳
	shell_mat = mat
	return true


## 设置中层：不能和外壳相同，占比也要够
func set_mantle(mat: String) -> bool:
	if not composition.has(mat):
		return false
	if mat == shell_mat:
		return false
	if float(composition[mat]) < P.STRUCT_MIN_SHARE:
		return false
	mantle_mat = mat
	return true


func mantle_effect() -> Dictionary:
	if mantle_mat == "":
		return {}
	return P.MANTLE_EFFECTS.get(mantle_mat, {})


## 设置内核：三层各不相同，占比也要够
func set_core(mat: String) -> bool:
	if not composition.has(mat):
		return false
	if mat == shell_mat or mat == mantle_mat:
		return false
	if float(composition[mat]) < P.STRUCT_MIN_SHARE:
		return false
	core_mat = mat
	return true


func core_effect() -> Dictionary:
	if core_mat == "":
		return {}
	return P.CORE_EFFECTS.get(core_mat, {})


func shell_share() -> float:
	if shell_mat == "" or not composition.has(shell_mat):
		return 0.0
	return float(composition[shell_mat])


## 外壳带来的战斗加成（按外壳物质的占比加权）
## v104：构造层数与重量代价
func structure_layers() -> int:
	var n: int = 0
	if shell_mat != "": n += 1
	if mantle_mat != "": n += 1
	if core_mat != "": n += 1
	return n


func structure_mass_penalty() -> float:
	# v155：纯色单层没有代价，"每多一层"从第二层才开始算
	var extra: int = maxi(0, structure_layers() - 1)
	return float(extra) * P.STRUCT_MASS_PER_LAYER


func structure_bonus() -> Dictionary:
	var out: Dictionary = {"collide": 0.0, "throw_power": 0.0, "defense": 0.0}
	if shell_mat != "":
		var w: float = shell_share()
		match shell_mat:
			"rock":
				out["collide"] = P.STRUCT_SHELL_ROCK_COLLIDE * w
			"water":
				out["throw_power"] = P.STRUCT_SHELL_WATER_THROW * w
			"metal":
				out["defense"] = P.STRUCT_SHELL_METAL_ARMOR * w
			"ice":
				out["defense"] = P.STRUCT_SHELL_METAL_ARMOR * 0.6 * w
			"core":
				out["collide"] = P.STRUCT_SHELL_ROCK_COLLIDE * 0.5 * w
	# v99：中层加成（和外壳叠加）
	var me: Dictionary = mantle_effect()
	if not me.is_empty():
		var k2: String = String(me["key"])
		out[k2] = float(out.get(k2, 0.0)) + float(me["val"])
	# v104：层数越多越重（投掷变弱）
	out["throw_power"] = float(out.get("throw_power", 0.0)) - structure_mass_penalty()
	# v100：内核加成
	var ce: Dictionary = core_effect()
	if not ce.is_empty():
		var k3: String = String(ce["key"])
		out[k3] = float(out.get(k3, 0.0)) + float(ce["val"])
	return out


## 物质权重（v50）：把 composition 变成 0..1 的权重表，交给 shader 自己混
func mat_weights() -> Dictionary:
	var out: Dictionary = {}
	for k in ["rock", "water", "metal", "core", "ice"]:
		out[k] = 0.0
	for k in composition.keys():
		var key: String = String(k)
		if out.has(key):
			out[key] = float(composition[k])
	return out


## 内核色（v58）：外壳之外占比最大的那种物质的颜色——从球的边缘透出来
func core_color() -> Color:
	var skip: String = shell_mat
	if skip == "":
		skip = default_shell()             # 没外壳时，内核 = 次多的那种
	var best: String = ""
	var bw: float = -1.0
	for k in composition.keys():
		var key: String = String(k)
		if key == skip:
			continue
		var w: float = float(composition[key])
		if w > bw:
			bw = w
			best = key
	if best == "":
		return planet_color()
	return P.MAT_COLORS.get(best, P.MAT_COLORS["rock"])


## 主导材质（用于音效/贴图选择）：composition 里占比最大的那种
func dominant_mat(comp: Dictionary = {}) -> String:
	var c: Dictionary = comp if not comp.is_empty() else composition
	var best: String = "rock"
	var best_w: float = -1.0
	for k in c.keys():
		var w: float = float(c[k])
		var key: String = String(k)
		if P.MAT_NAMES.has(key) and w > best_w:
			best_w = w
			best = key
	return best


## 碰撞音名：hit_<a>_<b>（字典序，5 材质共 15 种组合）
func collide_pair_name(enemy_comp: Dictionary = {}) -> String:
	var a: String = dominant_mat()
	var b: String = dominant_mat(enemy_comp) if not enemy_comp.is_empty() else a
	if a > b:
		var t: String = a
		a = b
		b = t
	return "hit_%s_%s" % [a, b]


## 母星外观色（v273 改）
## 旧做法（v58）：外壳色，没有外壳就取占比最大的那种 —— 一颗球只读一个颜色。
## 新做法：**吞了什么就混成什么**（用户裁决：颜色应该取决于吞了什么行星）。
##   · 全是岩石 ⇒ 就是岩石色（只有一种时混色=本色）
##   · 吃了 30% 水 ⇒ 明显往蓝偏，不再"看着像岩石"
##   · 外壳（set_shell）只管**结构加成**，不再决定外色
## 混色在**线性空间**做再开方回来，和 planet_cel_lit.gdshader 里的 mixc 同一口径
## （直接在 sRGB 里加权会把棕+蓝搅成灰泥）。
func planet_color() -> Color:
	if composition.is_empty():
		return P.MAT_COLORS["rock"]
	var lr: float = 0.0
	var lg: float = 0.0
	var lb: float = 0.0
	var total: float = 0.0
	for k in composition.keys():
		var key: String = String(k)
		var w: float = float(composition[k])
		if w <= 0.0 or not P.MAT_COLORS.has(key):
			continue
		var c: Color = P.MAT_COLORS[key]
		lr += pow(c.r, 2.2) * w
		lg += pow(c.g, 2.2) * w
		lb += pow(c.b, 2.2) * w
		total += w
	if total <= 0.0:
		return P.MAT_COLORS["rock"]
	return Color(pow(lr / total, 1.0 / 2.2), pow(lg / total, 1.0 / 2.2),
		pow(lb / total, 1.0 / 2.2), 1.0)


## v278：表面是什么材质？
##   外壳（set_shell）在 = 它就是包在外面的那层；
##   否则取质量最大的那种（这是"自然形成的壳"）。
func surface_kind() -> String:
	if shell_mat != "" and composition.has(shell_mat) and float(composition[shell_mat]) > 0.0:
		return shell_mat
	var best: String = ""
	var best_w: float = -1.0
	for k in composition.keys():
		var w: float = float(composition[k])
		if w > best_w and P.MAT_COLORS.has(String(k)):
			best = String(k)
			best_w = w
	if best == "":
		return "rock"
	return best


## 内层占比（去掉表面那层后的归一化权重）
func inner_shares() -> Dictionary:
	var surf: String = surface_kind()
	var total: float = 0.0
	for k in composition.keys():
		if String(k) == surf:
			continue
		total += maxf(0.0, float(composition[k]))
	var out: Dictionary = {}
	if total <= 0.0:
		return out
	for k in composition.keys():
		if String(k) == surf:
			continue
		var w: float = maxf(0.0, float(composition[k])) / total
		if w > 0.0:
			out[String(k)] = w
	return out


## 内层占整球的比例（0..1）。份额只能说明"内层里谁多"，不能说明"内层有多少"，
## 所以调质强度要乘这个，不然一滴水和一整个海洋看起来一样（v278 断言抓到过）。
func inner_fill() -> float:
	var surf: String = surface_kind()
	var inner: float = 0.0
	var total: float = 0.0
	for k in composition.keys():
		var w: float = maxf(0.0, float(composition[k]))
		total += w
		if String(k) != surf:
			inner += w
	if total <= 0.0:
		return 0.0
	return clampf(inner / total, 0.0, 1.0)


## v278：外观色 = 表面材质 + 内层调质（湿/霜/锈/余温）。
##   这是"包在里面的东西不直接显示颜色"的落点：
##   岩石 + 包水 ⇒ 湿灰岩石，而不是岩石棕和水蓝的中和色。
func surface_color() -> Color:
	var surf: String = surface_kind()
	var base: Color = P.MAT_COLORS.get(surf, P.MAT_COLORS["rock"])
	var shares: Dictionary = inner_shares()
	if shares.is_empty():
		return tune_planet_color(base)
	var sat: float = 1.0
	var val: float = 1.0
	var cool: float = 0.0
	var fill: float = sqrt(inner_fill())
	for k in shares.keys():
		var mod: Dictionary = P.SURFACE_INNER_MOD.get(String(k), {})
		if mod.is_empty():
			continue
		var w: float = float(shares[k]) * fill * P.SURFACE_INNER_STRENGTH
		sat += (float(mod.get("sat", 1.0)) - 1.0) * w
		val += (float(mod.get("val", 1.0)) - 1.0) * w
		cool += float(mod.get("cool", 0.0)) * w
	var out: Color = _sat_val(base, sat, val)
	# 冷/暖：往蓝或橙方向挪一点点，只动一点点色相，不改亮度主体
	out = Color(
		clampf(out.r * (1.0 - cool * 0.35) + cool * 0.02, 0.0, 1.0),
		clampf(out.g * (1.0 - cool * 0.10), 0.0, 1.0),
		clampf(out.b * (1.0 + cool * 0.45), 0.0, 1.0), 1.0)
	return tune_planet_color(out)


## 饱和度/明度调节（白点 = 灰色中点，不用 HSL 库）
static func _sat_val(c: Color, sat: float, val: float) -> Color:
	var mid: float = (maxf(c.r, maxf(c.g, c.b)) + minf(c.r, minf(c.g, c.b))) * 0.5
	return Color(
		clampf(mid + (c.r - mid) * sat, 0.0, 1.0) * val,
		clampf(mid + (c.g - mid) * sat, 0.0, 1.0) * val,
		clampf(mid + (c.b - mid) * sat, 0.0, 1.0) * val, 1.0)


## 给视图用的版本：混色后再过观感调节（sat/value）。规则判定一律用 planet_color()，
## 这样"颜色=吞了什么"的数值口径不被美术旋钮污染。
func visual_planet_color() -> Color:
	return surface_color()


## v277：底色观感调节（饱和度 + 明度）。**所有** planet_color 出口都必须过这里，
## 否则"空组成=纯岩石"这条早退路径会绕过调节（第一版就踩了：改了参数但画面没变）。
static func tune_planet_color(c: Color) -> Color:
	var mx: float = maxf(c.r, maxf(c.g, c.b))
	var mn: float = minf(c.r, minf(c.g, c.b))
	var mid: float = (mx + mn) * 0.5
	return Color(
		clampf(mid + (c.r - mid) * P.PLANET_SATURATE, 0.0, 1.0) * P.PLANET_VALUE,
		clampf(mid + (c.g - mid) * P.PLANET_SATURATE, 0.0, 1.0) * P.PLANET_VALUE,
		clampf(mid + (c.b - mid) * P.PLANET_SATURATE, 0.0, 1.0) * P.PLANET_VALUE, 1.0)


## 加成汇总（v45）：元素线 + 科技格 + 元素图的效果都并到一张表
##   倍率键默认 1.0（1+x 累加），加值键默认 0.0
const BONUS_RATE_KEYS: Array = ["build_speed", "throw_power", "energy_rate", "metal_rate",
	"tp_rate", "mp_rate", "weapon_dmg", "bombard", "defense", "food_yield", "cooling", "health"]

## 说客（v59）：能不能谈
## 盟约上限：暴力 ≤ CLEAN 时 +2（清白之名）
func talk_cap() -> int:
	return P.TALK_MAX + (P.TALK_MAX_CLEAN_BONUS if violence <= P.VIOLENCE_CLEAN else 0)


func can_talk() -> Dictionary:
	if betrayed:
		return {"ok": false, "reason": "背叛过盟约的人，没有人会再听"}
	if is_combat():
		return {"ok": false, "reason": "打起来了，谈不了"}
	if violence >= P.VIOLENCE_TALK_BLOCK:
		return {"ok": false, "reason": "名声太差（暴力 %.1f），没人愿意听" % violence}
	if alliances >= talk_cap():
		return {"ok": false, "reason": "盟约已满（%d）" % talk_cap()}
	if economy.energy + 1e-9 < P.TALK_COST:
		return {"ok": false, "reason": "能量不够（要 %d）" % int(P.TALK_COST)}
	return {"ok": true, "reason": ""}


## 发一次意识波：扣能量、盟约 +1
func cmd_talk() -> Dictionary:
	var chk: Dictionary = can_talk()
	if not bool(chk["ok"]):
		return chk
	economy.energy -= P.TALK_COST
	alliances += 1
	violence = maxf(0.0, violence - P.VIOLENCE_TALK_RELIEF)
	_check_events()
	return {"ok": true, "alliances": alliances, "energy": economy.energy}


## 第 i 场遭遇的实际好战度（盟约会压下去）
func encounter_aggro(i: int) -> float:
	var base: float = float(P.ENCOUNTER_AGGRO[i]) if i < P.ENCOUNTER_AGGRO.size() else 0.0
	return maxf(0.0, base - float(alliances) * P.TALK_AGGRO_REDUCE)


## v65：开打之前就能算出来的代价
func violence_preview() -> Dictionary:
	var after: float = violence + P.VIOLENCE_PER_BATTLE
	return {"now": violence, "after": after,
		"blocks_talk": after >= P.VIOLENCE_TALK_BLOCK,
		"already_blocked": violence >= P.VIOLENCE_TALK_BLOCK}


## v68：还要等多久才能重新谈（秒；0 = 现在就能谈）
func violence_eta_seconds() -> float:
	if violence < P.VIOLENCE_TALK_BLOCK:
		return 0.0
	if P.VIOLENCE_DECAY_PER_SEC <= 0.0:
		return -1.0
	return (violence - P.VIOLENCE_TALK_BLOCK) / P.VIOLENCE_DECAY_PER_SEC


## 同上，换成年（面板显示用）
func violence_eta_years() -> float:
	var sec: float = violence_eta_seconds()
	if sec < 0.0:
		return -1.0
	return sec / maxf(P.SECONDS_PER_YEAR, 1e-6)


## v71：呼叫友军火力（一场一次，消耗 1 份盟约）
func cmd_call_aid() -> Dictionary:
	if not is_combat() or battle_over:
		return {"ok": false, "reason": "不在战斗中"}
	if enemy == null:
		return {"ok": false, "reason": "没有敌方目标"}
	if aid_used_this_battle:
		return {"ok": false, "reason": "这一场已经叫过援军"}
	if alliances <= 0:
		return {"ok": false, "reason": "没有盟约可花"}
	alliances -= 1
	aid_used_this_battle = true
	_enemy_take(P.AID_DAMAGE, true)   # v77：友军火力无视冰甲
	return {"ok": true, "damage": P.AID_DAMAGE, "alliances": alliances,
		"enemy_hp": enemy.int_val}


## 四维遗言（v73）：体积跨过阈值时触发一次，永久 +能量
var four_d_seen: bool = false
var primal_called: bool = false

func _check_four_d() -> void:
	if four_d_seen:
		return
	if volume >= P.FOUR_D_AT_VOLUME or life_step >= P.FOUR_D_AT_LIFE_STEP:
		four_d_seen = true
		_fire_event("four_d")   # v118：剧情节点要有一句自己的台词


## 科技与魔法各有几格
func side_picks(side: String) -> int:
	var n: int = 0
	for id in tree_picked:
		if TreeWebScript.side_of(String(id)) == side:
			n += 1
	return n


## 原始召唤（v73）：两条线都走了一段 + 有盟约 ⇒ 可发动
func can_primal_call() -> Dictionary:
	if primal_called:
		return {"ok": false, "reason": "已经发动过原始召唤"}
	# v89: 选边后另一侧永久锁死，所以只能要求"把选的那条线点满"
	var mine: String = "tech"
	if tree_picked.size() > 0:
		mine = TreeWebScript.side_of(String(tree_picked[0]))
	var mine_n: int = side_picks(mine)
	if mine_n < P.PRIMAL_PATH_PICKS:
		return {"ok": false,
			"reason": "要把选的那条线点满 %d 格（现在 %d 格）" % [P.PRIMAL_PATH_PICKS, mine_n]}
	if alliances < P.PRIMAL_MIN_ALLIANCES:
		return {"ok": false,
			"reason": "盟约不够（要 %d，现在 %d）" % [P.PRIMAL_MIN_ALLIANCES, alliances]}
	return {"ok": true, "reason": ""}


func cmd_primal_call() -> Dictionary:
	var chk: Dictionary = can_primal_call()
	if not bool(chk["ok"]):
		return chk
	primal_called = true
	return {"ok": true, "bonus": P.PRIMAL_BONUS}


## v75：这一场的敌星特性
## v135：战斗中的敌星特性与破法（开打后接敌面板关了，这里要能继续看）
## 短版本（塞进战斗状态条）
## v137：这一场"我实际挨多少"——和 _enemy_fire 用同一套公式，不会对不上
func incoming_preview() -> Dictionary:
	var raw: float = enemy_dps * P.ENEMY_ATTACK_INTERVAL
	var after_armor: float = raw * (1.0 - float(effects()["armor"]))
	var after_def: float = after_armor * (1.0 - float(bonus().get("defense", 0.0)))
	var actual: float = after_def * P.ENEMY_RAM_GRAZE
	var cut: float = 0.0
	if raw > 1e-9:
		cut = 1.0 - actual / raw
	return {"raw": raw, "actual": actual, "cut": cut,
		"per_sec": actual / maxf(1e-6, P.ENEMY_ATTACK_INTERVAL)}


func enemy_trait_short() -> String:
	var i: int = battle_index if battle_index >= 0 else 0
	var tr: Dictionary = trait_of(i)
	match String(tr["key"]):
		"armor":
			return "冰甲 · G 破"
		"regen":
			return "再生 · 突进破"
		"tough":
			return "增生 · 硬打"
		_:
			return "无特性"


func enemy_trait_line() -> String:
	var i: int = battle_index if battle_index >= 0 else 0
	var tr: Dictionary = trait_of(i)
	var nm: String = String(tr["name"])
	var brk: String = ""
	match String(tr["key"]):
		"armor":
			brk = "破法：友军火力（G）无视减伤"
		"regen":
			brk = "破法：突进（Space 顶墙）打断再生 3 秒"
		"tough":
			brk = "破法：没有捷径，只能多打几发"
		_:
			brk = "没有特性，正面打就行"
	return "敌星特性：%s ｜ %s" % [nm, brk]


func trait_of(i: int) -> Dictionary:
	if i < 0 or i >= P.ENCOUNTER_TRAITS.size():
		return {"key": "none", "name": "无特性", "val": 0.0}
	return P.ENCOUNTER_TRAITS[i]


## 敌方实际受到的伤害（冰甲会削）
func _enemy_take(dmg: float, ignore_armor: bool = false) -> float:
	interrupt_enemy_windup()
	if enemy == null:
		return 0.0
	var tr: Dictionary = trait_of(battle_index)
	var real: float = dmg
	if String(tr["key"]) == "armor" and not ignore_armor:
		real = dmg * (1.0 - float(tr["val"]))
	enemy.int_val = maxf(0.0, enemy.int_val - real)
	return real


## v78：结局判定（确定性，只看你做过什么）
##   primal   —— 发动过原始召唤（真结局线）
##   witness  —— 见过四维遗言但没召唤（见证者）
##   silence  —— 什么也没发生（沉默收官）
## v161：这一局还能不能长出人？（任何一道门断在后面 ⇒ 注定无生命）
## v188：雪球的"债"还在不在（海冻掉后没补回来 ⇒ 面板要一直提醒）
func snowball_debt() -> bool:
	return branch_done.has("snowball") \
		and int(geo_steps.get("ocean", 0)) < P.SNOWBALL_OCEAN_MIN


func snowball_text() -> String:
	if not snowball_debt():
		return ""
	return "⚠ 雪球：海洋 %d / %d（补回来才解冻）" % [
		int(geo_steps.get("ocean", 0)), int(P.SNOWBALL_OCEAN_MIN)]


func is_doomed() -> bool:
	for k in broken_gates.keys():
		if int(k) >= gate_index:
			return true
	return false


func doom_reason() -> String:
	if not is_doomed():
		return ""
	var best: int = 99
	for k in broken_gates.keys():
		best = mini(best, int(k))
	return String(broken_gates.get(best, ""))


## v169：结局要回答"我卡在哪"
## v172b：这道门依赖哪些门（按 id 解析成下标）
func gate_dep_indexes(i: int) -> Array:
	if i < 0 or i >= P.GATES.size():
		return []
	var out: Array = []
	for d in (P.GATES[i].get("deps", []) as Array):
		for j in range(P.GATES.size()):
			if String(P.GATES[j]["id"]) == String(d):
				out.append(j)
				break
	return out


## v171：这道门有几条"可行路径"（用来审计它是不是伪科技树）
func gate_routes(i: int) -> Array:
	if i < 0 or i >= P.GATES.size():
		return []
	var g: Dictionary = P.GATES[i]
	match String(g["kind"]):
		"free":
			return ["开局即有"]
		"rock":
			return ["推岩石柱"]
		"ocean":
			return ["推海洋柱"]
		"ocean_or_ice":
			return ["表面海（海洋柱）", "冰下海（冰≥30% + 岩石柱≥4）"]
		"carbon":
			return ["岩石柱 3 + 海洋柱 1"]
		"rock_ocean":
			return ["岩石柱 + 海洋柱"]
		"organic":
			var out: Array = []
			for k in P.ORGANIC_WEIGHTS.keys():
				if float(P.ORGANIC_WEIGHTS[String(k)]) > 0.0:
					out.append("吞%s星" % String(P.MAT_NAMES.get(String(k), String(k))))
			return out
		"life":
			return ["花科技点推进"]
		"time":
			var t_out: Array = ["等年份"]
			if bool(g.get("scales_ocean", false)):
				t_out.append("挖深海洋加速")
			return t_out
		"land_oxygen":
			return ["推岩石柱 + 富氧年份"]
	return ["未知"]


## v175：过门那一刻说一句话（12 道门是 12 个时刻，不是 12 个进度条刻度）
func gate_moment_text(i: int) -> String:
	if i < 0 or i >= P.GATES.size():
		return ""
	return String(P.GATES[i].get("moment", ""))


## v176：最近越过的那道门（给面板一句话回顾）
func last_gate_text() -> String:
	if gate_index <= 2:
		return ""                       # 只有免费门，还没真正开始
	var i: int = mini(gate_index - 1, P.GATES.size() - 1)
	return "最近：第 %d 道门 %s" % [i + 1, String(P.GATES[i]["name"])]


## v199：内容分层——按门进度决定"现在允许玩家知道多少"
func progress_layer() -> int:
	if has_human():
		return 4 if economy.built_count > 0 else 3
	if gate_index >= 6:
		return 2          # 生命阶段（门 7 起）
	if gate_index >= 3:
		return 1          # 行星工程（门 4-6）
	return 0              # 荒芜：只有地质一条线


func layer_name() -> String:
	return String(P.LAYER_NAMES[clampi(progress_layer(), 0, P.LAYER_NAMES.size() - 1)])


func visible_gate_count() -> int:
	return int(P.LAYER_GATE_CAP[clampi(progress_layer(), 0, P.LAYER_GATE_CAP.size() - 1)])


func gate_lines_visible() -> Array:
	var all: Array = gate_lines()
	var n: int = mini(visible_gate_count(), all.size())
	var out: Array = all.slice(0, n)
	var hidden: int = all.size() - n
	if hidden > 0:
		out.append("… 还有 %d 道门没展开（先过第 %d 道）" % [hidden, n + 1])
	return out


## v200：通关资格（三个勾）
func built_layers() -> Array:
	# P.LAYER_BUILDING[i] = 第 i 层允许的建筑 id（扁平数组，不是数组的数组）
	var out: Array = []
	for slot in economy.slots:
		if int(slot.get("level", 0)) <= 0:
			continue
		var k: int = int(slot.get("kind", 0))
		for li in range(P.LAYER_BUILDING.size()):
			if int(P.LAYER_BUILDING[li]) == k and not out.has(li):
				out.append(li)
	return out


func built_count_now() -> int:
	var n: int = 0
	for slot in economy.slots:
		if int(slot.get("level", 0)) > 0:
			n += 1
	return n


func clear_checks() -> Dictionary:
	var b: int = built_count_now()
	var l: int = built_layers().size()
	return {
		"human": has_human(),
		"built": b >= P.CLEAR_BUILT and l >= P.CLEAR_LAYERS,
		"pop": economy.pop + 1e-9 >= P.CLEAR_POP,
		"built_n": b, "built_layers": l, "pop_n": economy.pop,
	}


func clear_ready() -> bool:
	var c: Dictionary = clear_checks()
	return bool(c["human"]) and bool(c["built"]) and bool(c["pop"])


func clear_text() -> String:
	var c: Dictionary = clear_checks()
	return "通关：人 %s ｜ 城 %d/%d（跨 %d 层）｜ 口 %d/%d" % [
		"✓" if bool(c["human"]) else "✗",
		int(c["built_n"]), int(P.CLEAR_BUILT), int(c["built_layers"]),
		int(c["pop_n"]), int(P.CLEAR_POP)]


## 四维之门：三个勾齐 → 信号出现，窗口期内可进乱斗
func signal_open() -> bool:
	return signal_years >= 0.0 and not run_over


func signal_left() -> float:
	if signal_years < 0.0:
		return 0.0
	return maxf(0.0, float(P.SIGNAL_WINDOW) - (float(clock.gd_time) - signal_years))


func gate_progress_text() -> String:
	if gate_index >= P.GATES.size():
		return "12 道门全部走完"
	var i: int = clampi(gate_index, 0, P.GATES.size() - 1)
	return "第 %d 道门「%s」" % [i + 1, String(P.GATES[i]["name"])]


func _first_broken() -> int:
	var best: int = -1
	for k in broken_gates.keys():
		if best < 0 or int(k) < best:
			best = int(k)
	return best


func ending_id() -> String:
	if betrayed and absorbed_count >= P.DEVOURER_AWAKE_ABSORBS:
		return "devourer"
	if primal_called:
		return "primal"
	if four_d_seen:
		return "witness"
	return "silence"


## 给断言用：只读的"基础结局文案"（不暴露内部变量）
func ending_base_for_test() -> String:
	return _ending_base()


func ending_text() -> String:
	var base: String = _ending_base()
	return "%s　（%s）" % [base, gate_progress_text()]


func _ending_base() -> String:
	# v200：本局已结束的三种原因优先于"沉默"
	if run_over:
		if run_over_reason.contains("四维之门"):
			return "文明站住，但门关上了：%s" % run_over_reason
		if run_over_reason.contains("注定无生命"):
			return "注定无生命：%s" % String(broken_gates.get(_first_broken(), ""))
		if run_over_reason.contains("击毁"):
			return "母星%s" % run_over_reason
		if run_over_reason.contains("六十年期满"):
			return run_over_reason
	match ending_id():
		"primal":
			return "原始召唤：全宇宙的意志汇入你的球，维度重新展开"
		"devourer":
			return "吞噬者：你吞下了四颗星，宇宙只剩你的沉默"
		"witness":
			return "见证者：你见过四维的遗言，但没有把宇宙叫醒"
		_:
			if is_doomed():
				return "沉默（无生命）：%s" % doom_reason()
			return "沉默：宇宙没有记住你"


## 建筑专精（v79）：3 级后二选一
func cmd_specialize(index: int, spec: int) -> Dictionary:
	if index < 0 or index >= economy.slots.size():
		return {"ok": false, "reason": "没有这个建造位"}
	var sl: Dictionary = economy.slots[index]
	var kind: int = int(sl["kind"])
	if kind == P.B_NONE:
		return {"ok": false, "reason": "空位不能专精"}
	if int(sl["level"]) < P.SPEC_LEVEL:
		return {"ok": false, "reason": "要先升到 %d 级" % P.SPEC_LEVEL}
	if int(sl.get("spec", 0)) != 0:
		return {"ok": false, "reason": "已经专精过了"}
	if spec != 1 and spec != 2:
		return {"ok": false, "reason": "只能选 1 或 2"}
	sl["spec"] = spec
	return {"ok": true, "name": String(P.SPEC_EFFECTS[kind][spec]["name"])}


## 某个专精给的总加成（面板/测试都用它）
func spec_bonus_total() -> Dictionary:
	var out: Dictionary = {}
	for i in range(economy.slots.size()):
		var sl: Dictionary = economy.slots[i]
		var spec: int = int(sl.get("spec", 0))
		if spec == 0:
			continue
		var kind: int = int(sl["kind"])
		var eff: Dictionary = P.SPEC_EFFECTS.get(kind, {}).get(spec, {})
		if eff.is_empty():
			continue
		var key: String = String(eff["key"])
		out[key] = float(out.get(key, 0.0)) + float(eff["val"])
	return out


## 第一个够条件专精的槽位（-1 = 没有）
## v121：所有可专精的槽位（供界面选择，而不是只有一个"第一个"）
func spec_candidates() -> Array:
	var out: Array = []
	for i in range(economy.slots.size()):
		var sl: Dictionary = economy.slots[i]
		if int(sl["kind"]) == P.B_NONE:
			continue
		if int(sl["level"]) < P.SPEC_LEVEL:
			continue
		if int(sl.get("spec", 0)) != 0:
			continue
		out.append(i)
	return out


## 槽位的可读名（"3 号位 矿场 2 级"）
func spec_slot_label(index: int) -> String:
	if index < 0 or index >= economy.slots.size():
		return ""
	var sl: Dictionary = economy.slots[index]
	var nm: String = economy.kind_name(int(sl["kind"])) if economy.has_method("kind_name") else "建筑"
	return "%d 号位 %s（%d 级）" % [index + 1, nm, int(sl["level"])]


## 某个槽位两种专精的可读名（面板/提示用）
func spec_options(index: int) -> Array:
	if index < 0 or index >= economy.slots.size():
		return []
	var kind: int = int(economy.slots[index]["kind"])
	var out: Array = []
	for k in [1, 2]:
		var eff: Dictionary = P.SPEC_EFFECTS.get(kind, {}).get(k, {})
		if not eff.is_empty():
			out.append(String(eff["name"]))
	return out


func first_spec_candidate() -> int:
	for i in range(economy.slots.size()):
		var sl: Dictionary = economy.slots[i]
		if int(sl["kind"]) == P.B_NONE:
			continue
		if int(sl["level"]) < P.SPEC_LEVEL:
			continue
		if int(sl.get("spec", 0)) != 0:
			continue
		return i
	return -1


## v92：确定性事件（一次性，状态触发）
var events_seen: Array = []
var events_pending: Array = []

func _fire_event(id: String) -> void:
	if events_seen.has(id):
		return
	for e in P.EVENTS:
		if String(e["id"]) == id:
			events_seen.append(id)
			events_pending.append({"id": id, "text": String(e["text"]),
				"rp": float(e["rp"])})
			return


## 每帧检查（只做常量比较，不遍历大对象）
func _check_events() -> void:
	if battles_fought >= 1:
		_fire_event("first_blood")
	if violence >= P.VIOLENCE_TALK_BLOCK:
		_fire_event("warn_violence")
	if alliances >= talk_cap() and battles_fought == 0:
		_fire_event("ally_invite")


## 取走待看事件（HUD 用）
func take_events() -> Array:
	var out: Array = events_pending.duplicate()
	for e in out:
		var rp: float = float(e.get("rp", 0.0))
		if rp > 0.0:
			economy.rp += rp      # v92：奖励在"取走事件"时才入账，避免污染战斗结算
	events_pending.clear()
	return out


## 盟军舰队（v94）
var joined_alliance: bool = false
var betrayed: bool = false   # v96：撕毁过盟约 ⇒ 永久外交封锁
var absorbed_count: int = 0   # v97：累计吸收次数
var fleet: int = 0

func can_accept_invite() -> Dictionary:
	if joined_alliance:
		return {"ok": false, "reason": "已经入盟"}
	if not events_seen.has("ally_invite"):
		return {"ok": false, "reason": "还没收到邀请（盟约满 5 且一场没打）"}
	return {"ok": true, "reason": ""}


func cmd_accept_invite() -> Dictionary:
	var chk: Dictionary = can_accept_invite()
	if not bool(chk["ok"]):
		return chk
	joined_alliance = true
	return {"ok": true}


func can_hire_fleet() -> Dictionary:
	if not joined_alliance:
		return {"ok": false, "reason": "没入盟，雇不到舰队"}
	if fleet >= P.FLEET_MAX:
		return {"ok": false, "reason": "舰队已满（%d）" % P.FLEET_MAX}
	if economy.metal + 1e-9 < P.FLEET_COST_METAL:
		return {"ok": false, "reason": "金属不够（要 %d）" % int(P.FLEET_COST_METAL)}
	if economy.energy + 1e-9 < P.FLEET_COST_ENERGY:
		return {"ok": false, "reason": "能量不够（要 %d）" % int(P.FLEET_COST_ENERGY)}
	return {"ok": true, "reason": ""}


func cmd_hire_fleet() -> Dictionary:
	var chk: Dictionary = can_hire_fleet()
	if not bool(chk["ok"]):
		return chk
	economy.metal -= P.FLEET_COST_METAL
	economy.energy -= P.FLEET_COST_ENERGY
	fleet += 1
	return {"ok": true, "fleet": fleet}


## v107：后续敌星一览（玩家能提前规划，不是临场才知道）
func upcoming_summary(from_i: int = 0) -> String:
	var parts: Array = []
	for i in range(maxi(0, from_i), P.ENCOUNTER_COUNT):
		var c: Dictionary = enemy_composition(i)
		var names: Array = []
		for k in c.keys():
			names.append("%s%d%%" % [String(P.MAT_NAMES.get(String(k), String(k))), int(float(c[k]) * 100.0)])
		parts.append("%d场 %s" % [i + 1, "/".join(names)])
	return "　".join(parts)


## v108：敌星图鉴——四场的构成 / 特性 / 好战，开局就确定
## v141：这一局的决策轨迹（打了 / 跳了 / 还没到）
## v142：跳过会滚雪球——把下一场的实际倍率写出来
func skip_penalty_text() -> String:
	var n: int = int(schedule.consecutive_avoids)
	if n <= 0:
		return ""
	var mult: float = schedule.avoid_mult()
	var capped: int = mini(n, P.AVOID_STACK_MAX)
	return "已跳 %d 场 → 下一场敌 INT ×%.2f（最多叠 %d 层）" % [n, mult, P.AVOID_STACK_MAX]


func decision_history() -> String:
	var parts: Array = []
	for i in range(P.ENCOUNTER_COUNT):
		var tag: String = "未到"
		if i < schedule.fled_flags.size() and bool(schedule.fled_flags[i]):
			tag = "跳"
		elif i < schedule.fired_flags.size() and bool(schedule.fired_flags[i]):
			var res: int = P.BATTLE_NONE
			for e in encounter_log:
				if int(e["index"]) == i:
					res = int(e["result"])
			match res:
				P.BATTLE_WIN:
					tag = "胜"
				P.BATTLE_LOSS:
					tag = "败"
				P.BATTLE_DRAW:
					tag = "平"
				_:
					tag = "打"
		parts.append("%d%s" % [i + 1, tag])
	return " ".join(PackedStringArray(parts))


func codex_lines() -> Array:
	var out: Array = []
	for i in range(P.ENCOUNTER_COUNT):
		var c: Dictionary = enemy_composition(i)
		var names: Array = []
		for k in c.keys():
			names.append("%s%d%%" % [String(P.MAT_NAMES.get(String(k), String(k))), int(float(c[k]) * 100.0)])
		var tr: Dictionary = trait_of(i)
		var done: String = "已结算" if (schedule != null and bool(schedule.fired_flags[i])) else ""
		out.append("%d场　%s　· %s　· 好战 %.1f %s" % [
			i + 1, " / ".join(names), String(tr["name"]),
			float(P.ENCOUNTER_AGGRO[i]) if i < P.ENCOUNTER_AGGRO.size() else 0.0, done])
	return out


## v114：吞噬者专属——烧体积换重击（一场一次）
var devour_burst_used: bool = false

func cmd_devour_burst() -> Dictionary:
	if not betrayed:
		return {"ok": false, "reason": "只有吞噬者能这么做"}
	if not is_combat() or battle_over:
		return {"ok": false, "reason": "不在战斗中"}
	if devour_burst_used:
		return {"ok": false, "reason": "这一场已经用过了"}
	if volume <= 1.0 + P.DEVOUR_BURST_VOLUME:
		return {"ok": false, "reason": "体积不够烧（会把自己烧没）"}
	devour_burst_used = true
	volume -= P.DEVOUR_BURST_VOLUME
	_enemy_take(P.DEVOUR_BURST_DAMAGE, true)
	return {"ok": true, "damage": P.DEVOUR_BURST_DAMAGE, "volume": volume}


## v115：这一局你走的是哪条路，以及这一场"遇上的东西"叫什么
##   ⚠️ 只改称呼，不改数值：开战/结算的账面口径被大量断言锁死，
##   在这里塞资源会直接破坏「四场战利品合计」这类既有保证。
func route_key() -> String:
	if betrayed:
		return "devourer"
	if joined_alliance:
		return "diplomacy"
	if battles_fought > 0:
		return "war"
	return "none"


func route_label() -> String:
	match route_key():
		"diplomacy":
			return "护送商队（外交）"
		"war":
			return "复仇舰队（暴力）"
		"devourer":
			return "溃散残骸（吞噬者）"
		_:
			return "未知信号"


## v132：当前收支（每秒），供经营界面显示"在涨还是在吃老本"
## v134：本局航向摘要（选过才显示，写清影响，不用回星图翻）
func route_summary() -> String:
	if starmap == null or starmap.chosen == "":
		return ""
	var cur: Dictionary = starmap.current()
	if cur.is_empty():
		return ""
	var effs: Array = starmap.option_effects(starmap.chosen)
	var tail: String = ""
	if effs.size() > 0:
		tail = "（" + " / ".join(PackedStringArray(effs)) + "）"
	return "航向：%s %s%s" % [String(cur.get("label", "")), String(cur.get("name", "")), tail]


func income_summary() -> Dictionary:
	var m: float = 0.0
	var e: float = 0.0
	for i in range(economy.slots.size()):
		var sl: Dictionary = economy.slots[i]
		var kind: int = int(sl["kind"])
		var lv: int = int(sl["level"])
		if kind == P.B_NONE or lv <= 0 or float(sl["remaining_gd"]) > 0.0:
			continue
		var adj: float = adjacency_mult(i) * layer_spec_mult(int(P.SLOT_LAYER[i]))
		if kind == P.B_MINE:
			m += economy.slot_output(kind, lv, player.rho) * adj
		elif kind == P.B_POWER:
			e += economy.slot_output(kind, lv, 1.0) * adj
	m *= mat_rate("metal_rate")
	e *= mat_rate("energy_rate")
	var inc: Dictionary = building_income()
	return {"m": m, "e": e, "tp": float(inc["tp"]), "mp": float(inc["mp"])}


## v151：碰撞伤害倍率 = 岩石占比 + 体积（岩石包水 = 更重的撞锤）
func collide_mult_for(rock_share: float, vol: float) -> float:
	var m: float = 1.0 + maxf(0.0, rock_share) * P.COLLIDE_ROCK_GAIN
	m *= 1.0 + maxf(0.0, vol - 1.0) * P.COLLIDE_VOLUME_GAIN
	return m


func sync_collide_mult() -> void:
	if player != null:
		player.collide_mult = collide_mult_for(float(composition.get("rock", 0.0)), volume)
	# 敌方碰撞倍率保持 1.0：敌星 DPS 已按承伤预算标定过，
	# 这里再乘一次会直接顶穿 60 秒承伤带（v93 的预算断言当场就红）
	if enemy != null:
		enemy.collide_mult = 1.0


func bonus() -> Dictionary:
	var out: Dictionary = {}
	for k in BONUS_RATE_KEYS:
		out[k] = 0.0
	out["energy_cap"] = 0.0
	for id in mat_picked:
		var n: Dictionary = {}
		for mat in P.MAT_LINES.keys():
			for nn in P.MAT_LINES[mat]["nodes"]:
				if String(nn["id"]) == String(id):
					n = nn
		if n.has("eff"):
			out[String(n["eff"])] = float(out.get(String(n["eff"]), 0.0)) + float(n["val"])
	# v73：四维视角 + 原始召唤
	if four_d_seen:
		out["energy_rate"] = float(out["energy_rate"]) + P.FOUR_D_ENERGY_RATE
	if primal_called:
		out["energy_rate"] = float(out["energy_rate"]) + P.PRIMAL_BONUS
		out["build_speed"] = float(out["build_speed"]) + P.PRIMAL_BONUS
	# v69：盟约的实体回报（建造更快、能量更足）
	out["build_speed"] = float(out["build_speed"]) + float(alliances) * P.ALLIANCE_BUILD_SPEED
	out["energy_rate"] = float(out["energy_rate"]) + float(alliances) * P.ALLIANCE_ENERGY_RATE
	if betrayed:
		out["weapon_dmg"] = float(out["weapon_dmg"]) + P.DEVOURER_DAMAGE
	elif not joined_alliance and battles_fought > 0:
		# v114：战疤——打过的仗越多，武器越狠（最多算 4 场）
		out["weapon_dmg"] = float(out["weapon_dmg"]) + P.WAR_SCAR_DAMAGE * float(mini(battles_fought, 4))
	var sb: Dictionary = spec_bonus_total()
	for k in sb.keys():
		out[String(k)] = float(out.get(String(k), 0.0)) + float(sb[k])
	var st: Dictionary = structure_bonus()
	for k in st.keys():
		out[String(k)] = float(out.get(String(k), 0.0)) + float(st[k])
	for id in tree_picked:
		var t2: Dictionary = P.tree_node(String(id))
		if t2.has("eff"):
			out[String(t2["eff"])] = float(out.get(String(t2["eff"]), 0.0)) + float(t2["val"])
	return out


func mat_rate(key: String) -> float:
	return 1.0 + float(bonus().get(key, 0.0))


## 建筑给的点数（每秒；按真实秒，不按年）
## v124：同层相邻加成（只看同层已建成的邻居）
func adjacency_mult(index: int) -> float:
	if index < 0 or index >= economy.slots.size():
		return 1.0
	var layer: int = int(P.SLOT_LAYER[index])
	var built: int = 0
	for j in range(economy.slots.size()):
		if j == index:
			continue
		if int(P.SLOT_LAYER[j]) != layer:
			continue
		var sl: Dictionary = economy.slots[j]
		if int(sl["kind"]) != P.B_NONE and int(sl["level"]) > 0:
			built += 1
	if built >= 2:
		return P.ADJACENCY_THREE
	if built == 1:
		return P.ADJACENCY_TWO
	return 1.0


## v125：整层专精一致（同层已建成的建筑，专精方案全部相同）⇒ 额外加成
func layer_spec_mult(layer: int) -> float:
	var spec_seen: int = -1
	var built: int = 0
	for j in range(economy.slots.size()):
		if int(P.SLOT_LAYER[j]) != layer:
			continue
		var sl: Dictionary = economy.slots[j]
		if int(sl["kind"]) == P.B_NONE or int(sl["level"]) <= 0:
			continue
		var sp: int = int(sl.get("spec", 0))
		if sp == 0:
			return 1.0
		if spec_seen == -1:
			spec_seen = sp
		elif spec_seen != sp:
			return 1.0
		built += 1
	if built >= 2 and spec_seen != -1:
		return P.LAYER_SPEC_MULT
	return 1.0


func building_income() -> Dictionary:
	var tp: float = 0.0
	var mp: float = 0.0
	for i in range(economy.slots.size()):
		var sl: Dictionary = economy.slots[i]
		if int(sl["kind"]) == P.B_NONE or int(sl["level"]) <= 0:
			continue
		var prod: Dictionary = P.BUILDING_PRODUCE.get(int(sl["kind"]), {})
		var adj: float = adjacency_mult(i) * layer_spec_mult(int(P.SLOT_LAYER[i]))
		tp += float(prod.get("tp", 0.0)) * float(int(sl["level"])) * adj
		mp += float(prod.get("mp", 0.0)) * float(int(sl["level"])) * adj
	return {"tp": tp * mat_rate("tp_rate"), "mp": mp * mat_rate("mp_rate")}


## 当前 bias 的演进步骤（v46：两条柱各自一串）
func _geo_steps() -> Array:
	if P.GEO_LINES.has(geo_bias):
		return P.GEO_LINES[geo_bias]["steps"]
	return []


func geo_step_name(i: int) -> String:
	if i < 0 or i >= _geo_steps().size():
		return ""
	var nid: String = String(_geo_steps()[i])
	if P.GEO_STEP_NAMES.has(nid):
		return String(P.GEO_STEP_NAMES[nid])
	return String(P.element_node(nid).get("name", nid))


## 生命链（v44）：物质演变 → 生命 → 人。走到「人」才有科技页
var life_step: int = 0
var gate_index: int = 0          # v157：已通过的因果门数量
var gate_years: Array = []      # 每道门通过时的年
var organic_score: float = 0.0
var organic_volatile: float = 0.0   # v183：其中来自水/冰的"挥发性"部分（真核膜要用）    # v162：吸收来的 CHNOPS 分
var broken_gates: Dictionary = {}   # v160：永久走不通的门 → 原因
var branch_done: Dictionary = {}
## v200：一局结构
var defeats: int = 0                  # 战败次数
var run_over: bool = false            # 本局已结束
var run_over_reason: String = ""      # 结束原因
var signal_years: float = -1.0        # 四维信号出现的年份（-1 = 未出现）
## 元素进化线（v42）：吸收到某种物质后，它那条线才出现并可点（链式，必须按顺序）
var mat_picked: Array = []

func life_label() -> String:
	if life_step <= 0:
		return "无生命"
	return String(P.LIFE_STEPS[life_step - 1]["name"])


func has_human() -> bool:
	# v159：人 = 第 12 道门过了
	return life_step >= P.LIFE_STEPS.size()


func life_stage() -> int:
	# 1 无生命 ｜ 2 一些生命 ｜ 3 人
	return clampi(1 + life_step, 1, 3)


func life_stage_name() -> String:
	var i: int = clampi(life_stage() - 1, 0, P.LIFE_STAGE_NAMES.size() - 1)
	return String(P.LIFE_STAGE_NAMES[i])


func next_life_cost() -> float:
	if has_human():
		return 0.0
	return float(P.LIFE_STEPS[life_step]["cost"])


## 推进一格生命：走当前那道门（生命门花科技点；非生命门会被拒绝并说明原因）
## v82：生命五条件（确定性，每条都能在面板上看到）
## v86：和平路线也能解锁金属线（推岩石柱 + 升矿场），不必靠吞星
func _maybe_unlock_routes() -> void:
	if routes_unlocked.has("metal"):
		return
	var rock_n: int = int(geo_steps.get("rock", 0))
	if rock_n < P.PEACE_METAL_ROCK_STEP:
		return
	var mine_n: int = economy.built_count_kind(P.B_MINE) if economy.has_method("built_count_kind") else 0
	if mine_n < 1:
		return
	var best: int = 0
	for i in range(economy.slots.size()):
		var sl: Dictionary = economy.slots[i]
		if int(sl["kind"]) == P.B_MINE:
			best = maxi(best, int(sl["level"]))
	if best < P.PEACE_METAL_MINE_LEVEL:
		return
	routes_unlocked.append("metal")


## v157：12 道因果门（docs/tech-tree-earth-reverse.md）
## v160：某条路断了（火星大气剥离 / 氧灾）⇒ 某道门永久 broken
## v200：结束本局（死亡 / 锁死 / 窗口关闭）
func end_run(reason: String) -> void:
	if run_over:
		return
	run_over = true
	run_over_reason = reason


func _fail_branch(id: String, gate: int, reason: String) -> void:
	if broken_gates.has(gate):
		return
	broken_gates[gate] = reason
	branch_done[id] = true
	_fire_event(id)
	end_run("注定无生命：%s" % reason)


func _check_branches() -> void:
	# 雪球地球：只挖海、不推岩石（碳循环没成）⇒ 25 年时海被冻掉一层
	if not branch_done.has("snowball") and clock != null \
			and float(clock.gd_time) >= P.SNOWBALL_DEADLINE \
			and gate_index <= 4 and int(geo_steps.get("ocean", 0)) >= P.SNOWBALL_OCEAN_MIN:
		geo_steps["ocean"] = int(geo_steps["ocean"]) - 1
		branch_done["snowball"] = true
		_fire_event("snowball")
	# 火星路线：到年份还没磁场 ⇒ 大气被剥离，原始大气那道门永久锁死
	if not branch_done.has("mars") and clock != null \
			and float(clock.gd_time) >= P.GATE_MARS_DEADLINE and gate_index < 3:
		_fail_branch("mars", 5, "没有磁场，大气被剥离")


func gate_data(i: int) -> Dictionary:
	if i < 0 or i >= P.GATES.size():
		return {}
	return P.GATES[i]


func gate_requirement(i: int) -> Dictionary:
	if i < 0 or i >= P.GATES.size():
		return {"met": false, "detail": "没有这道门"}
	var g: Dictionary = P.GATES[i]
	var kind: String = String(g["kind"])
	var need: float = float(g["need"])
	match kind:
		"free":
			return {"met": true, "detail": "开局即有"}
		"rock":
			return {"met": int(geo_steps.get("rock", 0)) >= int(need),
				"detail": "岩石柱 %d / %d" % [int(geo_steps.get("rock", 0)), int(need)]}
		"ocean":
			return {"met": int(geo_steps.get("ocean", 0)) >= int(need),
				"detail": "海洋柱 %d / %d" % [int(geo_steps.get("ocean", 0)), int(need)]}
		"ocean_or_ice":
			# v170：表面海洋 或 冰壳下的地下海（冰 ≥30% 且 岩石柱 ≥4）
			var sea_ok: bool = int(geo_steps.get("ocean", 0)) >= int(need)
			var ice_share: float = float(composition.get("ice", 0.0))
			var ice_ok: bool = ice_share >= P.ICE_ROUTE_SHARE \
				and int(geo_steps.get("rock", 0)) >= P.ICE_ROUTE_ROCK
			var det: String = "海洋 %d / %d" % [int(geo_steps.get("ocean", 0)), int(need)]
			if not sea_ok:
				det += "；冰下海需 冰 %d%%/岩石 %d（现 冰 %d%%/岩 %d）" % [
					int(P.ICE_ROUTE_SHARE * 100.0), P.ICE_ROUTE_ROCK,
					int(ice_share * 100.0), int(geo_steps.get("rock", 0))]
			return {"met": sea_ok or ice_ok, "detail": det}
		"carbon":
			var need2c: int = int(g.get("need2", 1))
			var rock_c: bool = int(geo_steps.get("rock", 0)) >= int(need)
			var sea_c: bool = int(geo_steps.get("ocean", 0)) >= need2c
			return {"met": rock_c and sea_c,
				"detail": "岩石 %d / %d ｜ 海洋 %d / %d" % [
					int(geo_steps.get("rock", 0)), int(need),
					int(geo_steps.get("ocean", 0)), need2c]}
		"rock_ocean":
			var need2: int = int(g.get("need2", need))
			var okr: bool = int(geo_steps.get("rock", 0)) >= int(need)
			var oko: bool = int(geo_steps.get("ocean", 0)) >= need2
			return {"met": okr and oko,
				"detail": "岩石 %d / %d ｜ 海洋 %d / %d" % [
					int(geo_steps.get("rock", 0)), int(need), int(geo_steps.get("ocean", 0)), need2]}
		"absorb":
			return {"met": absorbed_count >= int(need),
				"detail": "吸收过 %d / %d 颗" % [absorbed_count, int(need)]}
		"land_oxygen":
			var need2b: float = float(g.get("need2", 4.0))
			var rock_ok2: bool = int(geo_steps.get("rock", 0)) >= int(need)
			var o2_base: float = float(gate_years[8]) if gate_years.size() > 8 else 0.0
			var o2_years: float = (float(clock.gd_time) - o2_base) if clock != null else 0.0
			return {"met": rock_ok2 and o2_years + 1e-9 >= need2b,
				"detail": "陆地 %d / %d ｜ 富氧 %.1f / %d 年" % [
					int(geo_steps.get("rock", 0)), int(need), o2_years, int(need2b)]}
		"organic":
			return {"met": organic_score + 1e-9 >= float(need),
				"detail": "有机分 %d / %d（挥发 %d）" % [
					int(organic_score), int(need), int(organic_volatile)]}
		"life":
			# v159：生命的门由玩家"花科技点推进"（地球上的门不会自己开）
			# v180：有些生命门还要求"有机分子存量"（细胞不是凭空组的）
			# v185：人不是动物一出现就有的——要再过几年（智慧需要时间）
			var sg: int = int(g.get("since_gate", -1))
			if sg >= 0 and sg < gate_years.size():
				var need_y: float = float(g.get("since_years", 3.0))
				var passed_y: float = float(clock.gd_time) - float(gate_years[sg]) if clock != null else 0.0
				if passed_y + 1e-9 < need_y:
					return {"met": false, "detail": "动物之后 %.1f / %d 年" % [passed_y, int(need_y)]}
			var om: float = float(g.get("organic_min", 0.0))
			var rp_ok: bool = economy.rp + 1e-9 >= need
			var og_ok: bool = organic_score + 1e-9 >= om
			if om > 0.0 and not og_ok:
				return {"met": false, "detail": "有机分 %d / %d（挥发 %d，科技点 %d / %d）" % [
					int(organic_score), int(om), int(organic_volatile), int(economy.rp), int(need)]}
			return {"met": rp_ok,
				"detail": "科技点 %d / %d" % [int(economy.rp), int(need)]}
		"time":
			var base: float = float(gate_years[i - 1]) if i > 0 and gate_years.size() >= i else 0.0
			var waited: float = float(clock.gd_time) - base if clock != null else 0.0
			var om2: float = float(g.get("organic_min", 0.0))
			if om2 > 0.0 and organic_score + 1e-9 < om2:
				return {"met": false, "detail": "有机分 %d / %d（等待 %.1f / %d 年）" % [
					int(organic_score), int(om2), waited, int(need)]}
			var ov2: float = float(g.get("organic_min_volatile", 0.0))
			if ov2 > 0.0 and organic_volatile + 1e-9 < ov2:
				return {"met": false, "detail": "挥发性有机 %d / %d（要水/冰来源）" % [
					int(organic_volatile), int(ov2)]}
			if bool(g.get("scales_ocean", false)):
				# v163：海洋越深氧化越快
				var extra: int = maxi(0, int(geo_steps.get("ocean", 0)) - P.OXYGEN_BASE_OCEAN)
				var speed: float = 1.0 + float(extra) * P.OXYGEN_OCEAN_SPEED
				var eff: float = waited * speed
				return {"met": eff + 1e-9 >= need,
					"detail": "氧化 %.1f / %d（海 %d 格 ×%.2f）" % [
						eff, int(need), int(geo_steps.get("ocean", 0)), speed]}
			return {"met": waited >= need, "detail": "等待 %.1f / %d 年" % [waited, int(need)]}
	return {"met": false, "detail": "未知类型"}


## 状态：passed / ready（可过）/ locked（前置没做完）/ unmet（前置到了但条件不够）
func gate_state(i: int) -> Dictionary:
	if i < 0 or i >= P.GATES.size():
		return {"state": "invalid", "name": "", "why": "", "detail": ""}
	var g: Dictionary = P.GATES[i]
	if broken_gates.has(i):
		return {"state": "broken", "name": String(g["name"]), "why": String(g["why"]),
			"detail": String(broken_gates[i])}
	var req: Dictionary = gate_requirement(i)
	var st: String = "unmet"
	if i < gate_index:
		st = "passed"
	elif i > gate_index:
		st = "locked"
	elif bool(req["met"]):
		st = "ready"
	return {"state": st, "name": String(g["name"]), "why": String(g["why"]),
		"detail": String(req["detail"])}


func current_gate() -> int:
	return gate_index


func advance_gate() -> Dictionary:
	if gate_index >= P.GATES.size():
		return {"ok": false, "reason": "12 道门已经全部走完"}
	var i: int = gate_index
	if broken_gates.has(i):
		return {"ok": false, "reason": "这条路走不通了：%s" % String(broken_gates[i])}
	var req: Dictionary = gate_requirement(i)
	if not bool(req["met"]):
		return {"ok": false, "reason": "%s 还差：%s" % [String(P.GATES[i]["name"]), String(req["detail"])]}
	# 氧灾：光合过门时海洋太浅 ⇒ 氧气成了毒，真核那道门永久断掉
	if String(P.GATES[i]["id"]) == "oxygen" and int(geo_steps.get("ocean", 0)) < P.OXYGEN_SAFE_OCEAN:
		_fail_branch("oxygen_crisis", 9, "氧灾：氧气对早期生命是毒，生态崩了再没恢复")
	if String(P.GATES[i]["kind"]) == "life":
		var cost: float = float(P.GATES[i]["need"])
		economy.rp = maxf(0.0, economy.rp - cost)
		life_step += 1
		if String(P.GATES[i]["id"]) == "human":
			economy.pop = maxf(economy.pop, 1.0)   # 第一批人
			_fire_event("humanity")
	gate_years.append(float(clock.gd_time) if clock != null else 0.0)
	gate_index += 1
	# 免费门（恒星/吸积）跟着上一道一起过
	while gate_index < P.GATES.size() and String(P.GATES[gate_index]["kind"]) == "free":
		gate_years.append(float(clock.gd_time) if clock != null else 0.0)
		gate_index += 1
	_check_four_d()
	var passed: int = mini(gate_index - 1, P.GATES.size() - 1)
	var mtxt: String = gate_moment_text(passed)
	if mtxt != "":
		events_pending.append({"id": "gate_%d" % passed,
			"text": "越过第 %d 道门：%s" % [passed + 1, mtxt], "rp": 0.0})
	return {"ok": true, "index": gate_index, "name": String(P.GATES[i]["name"]),
		"step": String(P.GATES[mini(gate_index, P.GATES.size() - 1)]["name"])}


func gate_lines() -> Array:
	var out: Array = []
	for i in range(P.GATES.size()):
		var st: Dictionary = gate_state(i)
		var stt: String = String(st["state"])
		var mark: String = "✓" if stt == "passed" else ("▶" if stt == "ready" else ("✕" if stt == "broken" else "·"))
		var det: String = String(st["detail"])
		if det.length() > 14:            # 两列排版：明细太长会压到右列
			det = det.substr(0, 13) + "…"
		out.append("%s %d. %s（%s）" % [mark, i + 1, String(st["name"]), det])
	return out




func advance_life() -> Dictionary:
	# v159：生命的门也是"过门"——只是这道门要花科技点
	if gate_index >= P.GATES.size():
		return {"ok": false, "reason": "已经有人了"}
	var g: Dictionary = P.GATES[gate_index]
	if String(g["kind"]) != "life":
		var req: Dictionary = gate_requirement(gate_index)
		return {"ok": false, "reason": "下一道门是【%s】：%s（%s）" % [
			String(g["name"]), String(g["why"]), String(req["detail"])]}
	var r: Dictionary = advance_gate()
	if bool(r.get("ok", false)):
		r["human"] = has_human()
		r["name"] = String(P.LIFE_STEPS[mini(life_step, P.LIFE_STEPS.size() - 1)]["name"])
	return r

func mat_line_of(id: String) -> String:
	for m in P.MAT_LINES.keys():
		for n in P.MAT_LINES[m]["nodes"]:
			if String(n["id"]) == id:
				return String(m)
	return ""


func pick_mat(id: String) -> Dictionary:
	var mat: String = mat_line_of(id)
	if mat == "":
		return {"ok": false, "reason": "未知元素格"}
	if not routes_unlocked.has(mat):
		return {"ok": false, "reason": "缺少「%s」路线：吸收一颗%s星才会出现" % [
			String(P.MAT_LINES[mat]["name"]), String(P.MAT_LINES[mat]["name"])]}
	if mat_picked.has(id):
		return {"ok": false, "reason": "已经点过了"}
	var nodes: Array = P.MAT_LINES[mat]["nodes"]
	var at: int = -1
	for i in range(nodes.size()):
		if String(nodes[i]["id"]) == id:
			at = i
	if at > 0:
		var prev: String = String(nodes[at - 1]["id"])
		if not mat_picked.has(prev):
			return {"ok": false, "reason": "要先点「%s」" % String(nodes[at - 1]["name"])}
	var cost: float = float(nodes[at]["cost"])
	if economy.rp + 1e-9 < cost:
		return {"ok": false, "reason": "科技点不够（要 %d）" % int(cost)}
	economy.rp -= cost
	mat_picked.append(id)
	return {"ok": true, "reason": ""}


## 主动攻击（v40）：朝对手突进，窗口内撞上就额外打一下（不生成投射物）
##   返回 true = 起手成功；冷却中/非战斗/无对手 → false
func cmd_strike() -> bool:
	if not is_combat() or battle_over or enemy == null or player == null:
		return false
	if strike_cd_t > 0.0:
		return false
	var dx: float = enemy.pos_x - player.pos_x
	var dy: float = enemy.pos_y - player.pos_y
	var d: float = sqrt(dx * dx + dy * dy)
	if d < 1e-4:
		return false
	player.vel_x += dx / d * P.STRIKE_SPEED
	player.vel_y += dy / d * P.STRIKE_SPEED
	strike_t = P.STRIKE_WINDOW
	strike_hit = false
	strike_cd_t = P.STRIKE_CD
	strike_count += 1
	_strike_tick(0.0)      # 起手瞬间若已经贴着，直接结算
	return true


## 突进命中结算：窗口内贴到对手身上 ⇒ 额外伤害（每个窗口只打一次）
## v103：内核背水一战（INT 低于 30% 时触发一次）
func _core_last_stand() -> void:
	if core_last_stand_used or core_mat == "" or player == null or enemy == null:
		return
	if player.int_val > float(P.INT_INIT) * P.CORE_LAST_STAND_RATIO:
		return
	if player.int_val <= 0.0:
		return
	core_last_stand_used = true
	match core_mat:
		"core":
			_enemy_take(P.CORE_LAST_STAND_BLAST, true)
		"water":
			player.int_val = minf(float(P.INT_INIT), player.int_val + float(P.INT_INIT) * P.CORE_LAST_STAND_HEAL)
		"ice":
			ram_t = maxf(ram_t, P.CORE_LAST_STAND_STUN)
		"rock":
			var dx4: float = enemy.pos_x - player.pos_x
			var dy4: float = enemy.pos_y - player.pos_y
			var d4: float = maxf(0.001, sqrt(dx4 * dx4 + dy4 * dy4))
			enemy.vel_x += dx4 / d4 * P.CORE_LAST_STAND_PUSH
			enemy.vel_y += dy4 / d4 * P.CORE_LAST_STAND_PUSH
		"metal":
			player.int_val = minf(float(P.INT_INIT), player.int_val + float(P.INT_INIT) * 0.08)


## v102：中层受击特效（一场一次，返回修正后的伤害）
func _mantle_guard(dmg: float) -> float:
	if mantle_guard_used or mantle_mat == "" or enemy == null:
		return dmg
	mantle_guard_used = true
	match mantle_mat:
		"ice":
			return dmg * (1.0 - P.MANTLE_GUARD_ICE_CUT)
		"rock":
			return maxf(0.0, dmg - P.MANTLE_GUARD_ROCK_CUT)
		"metal":
			_enemy_take(P.MANTLE_GUARD_METAL_REFLECT, true)
		"core":
			_enemy_take(P.MANTLE_GUARD_CORE_REFLECT, true)
		"water":
			var dx3: float = enemy.pos_x - player.pos_x
			var dy3: float = enemy.pos_y - player.pos_y
			var dd: float = maxf(0.001, sqrt(dx3 * dx3 + dy3 * dy3))
			enemy.vel_x += dx3 / dd * P.MANTLE_GUARD_WATER_PUSH
			enemy.vel_y += dy3 / dd * P.MANTLE_GUARD_WATER_PUSH
	return dmg


## v101：外壳撞击特效（一场一次）
func _apply_shell_impact() -> void:
	if shell_impact_used or shell_mat == "" or enemy == null:
		return
	shell_impact_used = true
	match shell_mat:
		"rock":
			_enemy_take(P.SHELL_IMPACT_ROCK_EXTRA, true)
		"core":
			_enemy_take(P.SHELL_IMPACT_CORE_EXTRA, true)
		"ice":
			ram_t = maxf(ram_t, P.SHELL_IMPACT_ICE_STUN)      # 敌 2 秒不能冲锋
		"water":
			var dx2: float = enemy.pos_x - player.pos_x
			var dy2: float = enemy.pos_y - player.pos_y
			var d: float = maxf(0.001, sqrt(dx2 * dx2 + dy2 * dy2))
			enemy.vel_x += dx2 / d * P.SHELL_IMPACT_WATER_PUSH
			enemy.vel_y += dy2 / d * P.SHELL_IMPACT_WATER_PUSH


func _strike_tick(dt: float) -> void:
	if strike_t <= 0.0:
		return
	strike_t = maxf(0.0, strike_t - dt)
	if strike_hit or enemy == null or player == null:
		return
	var dx: float = enemy.pos_x - player.pos_x
	var dy: float = enemy.pos_y - player.pos_y
	var reach: float = float(player.radius) + float(enemy.radius) + P.COLLIDE_GAP
	if sqrt(dx * dx + dy * dy) <= reach:
		_enemy_take(P.STRIKE_DAMAGE * (1.0 + float(bonus().get("collide", 0.0)))
			* float(player.collide_mult))
		regen_block_t = maxf(regen_block_t, P.REGEN_BLOCK_SECONDS)   # v77：狂顶打断再生
		strike_hit = true
		_apply_shell_impact()


## 掠过（v38）：在**接敌之前**跳过本场。
##   好战 < FLEE_AGGRO_BLOCK ⇒ 无事发生，只是没有战利品（schedule.mark_fled）
##   好战 >= 门槛 ⇒ 逃不掉：按比例扣金属/能量/血量（都有封顶），并**强制开打**
##   flee_attempted 保证同一场只判定一次，连点不会重复扣费。
var flee_attempted: bool = false
var _flee_pending_seen: int = -1

func can_flee_encounter(i: int) -> bool:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return false
	return encounter_aggro(i) < P.FLEE_AGGRO_BLOCK


func flee_encounter(i: int) -> Dictionary:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return {"ok": false, "reason": "没有待处理的遭遇"}
	if flee_attempted:
		return {"ok": false, "reason": "这一场已经试过跑了"}
	flee_attempted = true
	var aggro: float = encounter_aggro(i)
	if can_flee_encounter(i):
		if not schedule.mark_fled(i, aggro):
			return {"ok": false, "reason": "这一场已经结算过"}
		return {"ok": true, "reason": "", "cost": {}}
	# 逃不掉：扣三样（比例+封顶，沿用 v35 的常数），然后强制开打
	var m: float = minf(economy.metal * P.FLEE_FAIL_METAL, P.FLEE_FAIL_METAL_CAP)
	economy.metal -= m
	var e: float = minf(economy.energy * P.FLEE_FAIL_ENERGY, P.FLEE_FAIL_ENERGY_CAP)
	economy.energy -= e
	var hp: float = player.int_val * P.FLEE_FAIL_HP
	player.damage(hp)
	flee_fail_count += 1
	return {"ok": false, "reason": "对方咬得太紧（好战 %.1f）" % aggro,
		"cost": {"m": m, "e": e, "hp": hp}, "forced": true}


## 敌星构成（v51）：基础表 + 星图方向的物质偏向 = 这一场实际能吸到的东西。
## ⚠️ 接敌预览、吸收入账、球面着色三处必须调这同一个函数，否则"看到的"和"吸到的"会打架。
## v106：这一局第 i 场用哪套构成（0 = 基础表，1.. = 变体）
func variant_pick(i: int) -> int:
	var var_list: Array = P.ENCOUNTER_VARIANTS[i] if i >= 0 and i < P.ENCOUNTER_VARIANTS.size() else []
	var total: int = 1 + var_list.size()
	return (int(rng.seed_value) + i) % total if rng != null and "seed_value" in rng else i % total


func enemy_composition(i: int = -1) -> Dictionary:
	var idx: int = int(battle_index) if i < 0 else i
	if idx < 0 or idx >= P.ENCOUNTER_COMPOSITION.size():
		return {}
	var vpick: int = variant_pick(idx)
	var src: Dictionary = P.ENCOUNTER_COMPOSITION[idx] as Dictionary
	if vpick > 0:
		var var_list2: Array = P.ENCOUNTER_VARIANTS[idx] if idx < P.ENCOUNTER_VARIANTS.size() else []
		if vpick - 1 < var_list2.size():
			src = var_list2[vpick - 1] as Dictionary
	var base: Dictionary = src.duplicate(true)
	var m: String = starmap.mat()
	if m == "" or not P.MAT_NAMES.has(m):
		return base
	var bias: float = P.STAR_MAT_BIAS
	var out: Dictionary = {}
	var sum: float = 0.0
	for k in base.keys():
		out[String(k)] = float(base[k]) * (1.0 - bias)
		sum += float(out[String(k)])
	out[m] = float(out.get(m, 0.0)) + bias
	sum += bias
	if sum > 0.0:
		for k in out.keys():
			out[k] = float(out[k]) / sum
	return out


## 吸收（v35）：打赢后把敌星的物质并进来
##   · 只把"自己还没有"的种类记为**新路线**（routes_unlocked）
##   · 组成按体积加权后归一化：例 70% 水 + 30% 岩
##   · 体积增加 ABSORB_GROWTH；同时给金属与科技点
## v167：开打前就能看出"这颗星吞下去值多少有机分"
func absorb_preview(i: int = -1) -> Dictionary:
	var idx: int = i if i >= 0 else (battle_index if battle_index >= 0 else 0)
	if idx < 0 or idx >= P.ENCOUNTER_COUNT:
		return {}
	var comp: Dictionary = enemy_composition(idx)
	if comp.is_empty():
		return {}
	var organic: float = 0.0
	var volatile: float = 0.0
	var best: String = ""
	var best_w: float = -1.0
	for k in comp.keys():
		var w: float = float(P.ORGANIC_WEIGHTS.get(String(k), 0.0))
		organic += float(comp[k]) * w
		if String(k) == "water" or String(k) == "ice":
			volatile += float(comp[k]) * w
		var contrib: float = float(comp[k]) * w
		if contrib > best_w:
			best_w = contrib
			best = String(k)
	return {"organic": organic, "volatile": volatile, "best": best,
		"metal": P.ABSORB_METAL, "rp": P.ABSORB_RP}


## v179：这颗星能带来多少有机分（吸收与预览共用同一算法）
func enemy_organic_gain(comp: Dictionary) -> float:
	var g: float = 0.0
	for k in comp.keys():
		g += float(comp[k]) * float(P.ORGANIC_WEIGHTS.get(String(k), 0.0))
	return g


var absorb_last: String = ""


## 这颗星能带来多少"挥发性"有机分（只算水/冰）
func enemy_volatile_gain(comp: Dictionary) -> float:
	var g: float = 0.0
	for k in comp.keys():
		if String(k) == "water" or String(k) == "ice":
			g += float(comp[k]) * float(P.ORGANIC_WEIGHTS.get(String(k), 0.0))
	return g


func absorb() -> Dictionary:
	if battle_result != P.BATTLE_WIN:
		return {"ok": false, "reason": "没赢不能吸收"}
	if absorbed_this_battle:
		return {"ok": false, "reason": "这一场已经吸收过了"}
	var enemy: Dictionary = {}
	if battle_index >= 0:
		enemy = enemy_composition(battle_index)   # v51：算上星图方向，吸到的是"那边的东西"
	if enemy.is_empty():
		return {"ok": false, "reason": "对方没有可吸收的物质"}
	if joined_alliance:
		# v95：入盟后吞噬 = 背叛
		joined_alliance = false
		betrayed = true
		_fire_event("devourer")
		fleet = 0
		violence += P.BETRAYAL_VIOLENCE
		economy.rp = maxf(0.0, economy.rp - P.BETRAYAL_RP_LOSS)
		_fire_event("betrayal")
	violence += P.VIOLENCE_PER_ABSORB   # v64：吞人家也涨
	var grow: float = P.ABSORB_GROWTH * (1.0 + (P.DEVOURER_GROWTH if betrayed else 0.0))
	var new_vol: float = volume + grow
	var merged: Dictionary = {}
	for k in composition.keys():
		merged[String(k)] = float(composition[k]) * volume
	var new_types: Array = []
	for k in enemy.keys():
		var key: String = String(k)
		if not composition.has(key):
			new_types.append(key)
		merged[key] = float(merged.get(key, 0.0)) + float(enemy[k]) * grow
	for k in merged.keys():
		merged[k] = float(merged[k]) / new_vol
	composition = merged
	volume = new_vol
	_check_four_d()
	for k in new_types:
		if not routes_unlocked.has(k):
			routes_unlocked.append(k)
	var got: Array = []
	for k in enemy.keys():
		if float(enemy[k]) >= 0.05:
			got.append("%s%d%%" % [String(P.MAT_NAMES.get(String(k), String(k))),
				int(float(enemy[k]) * 100.0)])
	var gain_now: float = enemy_organic_gain(enemy)
	var vol_now: float = organic_volatile + enemy_volatile_gain(enemy)
	absorb_last = "吞下 %s：体积 %.2f → %.2f ｜ 有机分 +%.1f（共 %d，其中挥发 %d）" % [
		" / ".join(PackedStringArray(got)), volume - grow, volume,
		gain_now, int(organic_score + gain_now), int(vol_now)]
	economy.metal += P.ABSORB_METAL
	economy.rp += P.ABSORB_RP
	# v162：这次吸收带来的 CHNOPS 分（按对方组成加权）
	for k in enemy.keys():
		var w: float = float(P.ORGANIC_WEIGHTS.get(String(k), 0.0))
		organic_score += float(enemy[k]) * w
		if String(k) == "water" or String(k) == "ice":
			organic_volatile += float(enemy[k]) * w
	absorbed_this_battle = true
	absorbed_count += 1
	if absorbed_count >= P.DEVOURER_AWAKE_ABSORBS and not betrayed:
		# v97：吞满 4 颗，宇宙不再把你当"可以谈的人"
		betrayed = true
		joined_alliance = false
		fleet = 0
		_fire_event("devourer_awake")
	return {"ok": true, "reason": "", "new_types": new_types,
		"composition": composition.duplicate(), "volume": volume}


## 投掷（v35）：左键朝方向把自己的球扔出去。**只有碰撞伤害**，不生成投射物。
##   dir 单位向量（不归一也行）；力度 = THROW_BASE + 距离系数，夹在 [min, max]；有冷却。
func cmd_throw(dir_x: float, dir_y: float, power: float = 1.0) -> bool:
	if not is_combat() or battle_over:
		return false
	if throw_cd_t > 0.0:
		return false
	var d: float = sqrt(dir_x * dir_x + dir_y * dir_y)
	if d < 1e-4:
		return false
	var nx: float = dir_x / d
	var ny: float = dir_y / d
	var pw: float = clampf(power, P.THROW_POWER_MIN, P.THROW_POWER_MAX)
	player.vel_x += nx * P.THROW_SPEED * pw * mat_rate("throw_power")
	player.vel_y += ny * P.THROW_SPEED * pw * mat_rate("throw_power")
	throw_cd_t = P.THROW_CD
	throw_count += 1
	awaiting_first_throw = false
	serve_wait = 0.0
	return true


## 掠过/逃亡（v35）：没有战利品、没有代价；但**好战高时逃不掉**，逃不掉要付三样：
##   资源（金属）、血量、能量 —— 都是按比例扣，量小且封顶（用户要求"度要可控"）。
func can_flee() -> bool:
	return is_combat() and not battle_over and aggression < P.FLEE_AGGRO_BLOCK


func attempt_flee() -> Dictionary:
	if not is_combat() or battle_over:
		return {"ok": false, "reason": "不在战斗"}
	if can_flee():
		battle_over = true
		battle_result = P.BATTLE_TIMEOUT      # 复用"超时"结算位：无战利品
		return {"ok": true, "reason": ""}
	# 逃不掉：扣资源/血量/能量（有上限，不会直接死）
	var m: float = minf(economy.metal * P.FLEE_FAIL_METAL, P.FLEE_FAIL_METAL_CAP)
	economy.metal -= m
	var e: float = minf(economy.energy * P.FLEE_FAIL_ENERGY, P.FLEE_FAIL_ENERGY_CAP)
	economy.energy -= e
	var hp: float = player.int_val * P.FLEE_FAIL_HP
	player.damage(hp)
	flee_fail_count += 1
	return {"ok": false, "reason": "对方咬得太紧", "metal": m, "energy": e, "hp": hp}


## 狂顶边界：SLAM_SPEED 砸最近墙；自带 3 条代价 [数值档 §5.5]
##  ① 自伤 0.30×IMPACT（IMPACT≥18 再 −4）② 1.2s 硬直 ③ 4.0s 冷却
func cmd_slam(pid: int) -> bool:
	if battle_over:
		return false
	if pid == 0:
		if windup_active():
			return false                     # 前摇期间禁狂顶（不可取消）；不计 blocked
		if hardstop_t > 0.0:
			blocked_orders += 1
			return false
		if slam_cd_t > 0.0:
			blocked_orders += 1
			return false
	var b = body_of(pid)
	if b == null:
		return false
	var near: Array = b.nearest_wall()
	var dx: float = float(near[1])
	var dy: float = float(near[2])
	dx += rng.range_float(-P.SLAM_JITTER, P.SLAM_JITTER)
	dy += rng.range_float(-P.SLAM_JITTER, P.SLAM_JITTER)
	b.slam(dx, dy)

	var cost: Dictionary = resolver.slam_cost(b, body_of(1 - pid))
	var self_int: float = float(cost["self_int"])
	var foe_int: float = float(cost["foe_int"])
	b.damage(self_int)
	slam_self_int_lost += self_int
	if foe_int > 0.0:
		body_of(1 - pid).damage(foe_int)

	if pid == 0:
		slam_count += 1
		battle_spend["slam"] = int(battle_spend["slam"]) + 1
		hardstop_t = P.SLAM_HARDSTOP_SEC
		slam_cd_t = P.SLAM_CD_SEC
	return true

## 地表轰炸（K）：E45 · I5 → 前摇 5s（**完成瞬间**才校验球心距 ≥3.6）
##   命中：INT 8×(1+0.4·sinθ) + 敌 DPS ×0.80（叠乘，地板 ×0.50）+ 自身反噬「随机 1 个已建位停产 6 GD」
##   落空：E45/I5 **不退**（这是它唯一的真反制）[v6 §2.1 / §2.3 / §2.4]
func cmd_bombard() -> Dictionary:
	if not is_combat():
		return {"ok": false, "reason": "不在战斗"}
	if battle_over:
		return {"ok": false, "reason": "本场已结束"}
	if bomb_windup_t > 0.0:
		return {"ok": false, "reason": "轰炸前摇中（不可取消）"}
	# ⚠️ 距离校验在**起手瞬间**，不在前摇完成时（v6.1 返工，实测依据见下）：
	#   球速恒 ≥ CRUISE ⇒ 5s 内双方各走 15 单位，而球心活动域直径只有 5.41
	#   ⇒ 5s 后的位置与按下时毫无相关性，「完成瞬间校验」的命中率实测 2/12 = 17%，等于掷骰子。
	#   这是**规则拒绝**：不扣 E/I、不计 blocked_orders、不进入前摇。
	var sdx: float = enemy.pos_x - player.pos_x
	var sdy: float = enemy.pos_y - player.pos_y
	var sdist: float = sqrt(sdx * sdx + sdy * sdy)
	if sdist < P.MEANS_BOMBARD_RANGE:
		# hint 是给底栏的一行话（view 只负责显示，不拼数字）：数字必须来自**同一次计算**
		return {"ok": false,
			"reason": "敌星太近（%.1f < %.1f），砸不到" % [sdist, P.MEANS_BOMBARD_RANGE],
			"hint": "轰炸：敌星太近 %.1f < %.1f，砸不到" % [sdist, P.MEANS_BOMBARD_RANGE],
			"dist": sdist}
	if hardstop_t > 0.0:
		blocked_orders += 1
		return {"ok": false, "reason": "硬直中"}
	if bomb_cd_t > 0.0:
		blocked_orders += 1
		return {"ok": false, "reason": "轰炸冷却 %.1fs" % bomb_cd_t}
	var cost: Dictionary = {"m": 0.0, "e": P.MEANS_BOMBARD_ENERGY, "i": P.MEANS_BOMBARD_ISOTOPE, "p": 0.0}
	if not economy.can_afford(cost):
		return {"ok": false, "reason": economy.missing_reason(cost)}   # 规则拒绝，不计 blocked
	economy.spend(cost)
	battle_spend["bomb"] = int(battle_spend["bomb"]) + 1
	battle_spend["e"] = float(battle_spend["e"]) + P.MEANS_BOMBARD_ENERGY
	battle_spend["i"] = float(battle_spend["i"]) + P.MEANS_BOMBARD_ISOTOPE
	bomb_windup_t = P.MEANS_BOMBARD_WINDUP
	return {"ok": true, "windup": P.MEANS_BOMBARD_WINDUP}

## 急救修补（L）：M40 · E10 · I5 → 前摇 4s → 自身 INT +12（上限 100），CD 20s，同场 ≤2 次
##   ⚠️ 次数用完 / 资源不足是**规则拒绝**，不计 blocked_orders [v6 §八 #5]
func cmd_repair() -> Dictionary:
	if not is_combat():
		return {"ok": false, "reason": "不在战斗"}
	if battle_over:
		return {"ok": false, "reason": "本场已结束"}
	if repair_used >= P.MEANS_REPAIR_MAX_PER_BATTLE:
		return {"ok": false, "reason": "本场修补已用完（≤%d 次）" % P.MEANS_REPAIR_MAX_PER_BATTLE}
	if repair_windup_t > 0.0:
		return {"ok": false, "reason": "修补前摇中（不可取消）"}
	if hardstop_t > 0.0:
		blocked_orders += 1
		return {"ok": false, "reason": "硬直中"}
	if repair_cd_t > 0.0:
		blocked_orders += 1
		return {"ok": false, "reason": "修补冷却 %.1fs" % repair_cd_t}
	var cost: Dictionary = {"m": P.MEANS_REPAIR_METAL, "e": P.MEANS_REPAIR_ENERGY,
		"i": P.MEANS_REPAIR_ISOTOPE, "p": 0.0}
	if not economy.can_afford(cost):
		return {"ok": false, "reason": economy.missing_reason(cost)}   # 规则拒绝，不计 blocked
	economy.spend(cost)
	repair_used += 1
	battle_spend["repair"] = int(battle_spend["repair"]) + 1
	battle_spend["m"] = float(battle_spend["m"]) + P.MEANS_REPAIR_METAL
	battle_spend["e"] = float(battle_spend["e"]) + P.MEANS_REPAIR_ENERGY
	battle_spend["i"] = float(battle_spend["i"]) + P.MEANS_REPAIR_ISOTOPE
	repair_windup_t = P.MEANS_REPAIR_WINDUP
	return {"ok": true, "windup": P.MEANS_REPAIR_WINDUP}

## 前摇推进 + 冷却倒计时（只在战斗层走）
func _tick_means(dt: float) -> void:
	if bomb_cd_t > 0.0:
		bomb_cd_t -= dt
		if bomb_cd_t < 0.0:
			bomb_cd_t = 0.0
	if repair_cd_t > 0.0:
		repair_cd_t -= dt
		if repair_cd_t < 0.0:
			repair_cd_t = 0.0
	if bomb_windup_t > 0.0:
		bomb_windup_t -= dt
		if bomb_windup_t <= 0.0:
			bomb_windup_t = 0.0
			_resolve_bombard()
	if repair_windup_t > 0.0:
		repair_windup_t -= dt
		if repair_windup_t <= 0.0:
			repair_windup_t = 0.0
			player.heal(P.MEANS_REPAIR_HEAL)
			repair_cd_t = P.MEANS_REPAIR_CD
			resolver.events.append({"type": "repair", "heal": P.MEANS_REPAIR_HEAL,
				"int_left": player.int_val})

## 前摇走完即命中（**这里不再校验距离**）：判定已在 cmd_bombard() 起手瞬间锁定 [v6.1 返工]
##   5s 内球怎么漂都不影响结果 —— 否则玩家赌的是整局 1/4 的同位素预算
func _resolve_bombard() -> void:
	bomb_cd_t = P.MEANS_BOMBARD_CD * float(effects()["bombard_cd"])
	var dx: float = enemy.pos_x - player.pos_x
	var dy: float = enemy.pos_y - player.pos_y
	var dist: float = sqrt(dx * dx + dy * dy)   # 只作为事件读数给演出，不参与判定
	bomb_hits += 1
	# 伤害 8×(1+0.4·sinθ)：θ = 目标薄弱带朝向与轨道来袭方向 (0,−1) 的夹角
	var s: float = enemy.weak_band_sin(P.BOMBARD_ORBIT_DIR_X, P.BOMBARD_ORBIT_DIR_Y)
	var dmg: float = P.MEANS_BOMBARD_DAMAGE * (1.0 + P.BOMBARD_APEX_MULT * s) * float(effects()["bombard_mult"]) * mat_rate("bombard")
	enemy.damage(dmg)
	# 敌 DPS 削减：叠乘 ×0.80，地板 = 本场基准 ×0.50（4 发也打不成木头）
	var before: float = enemy_dps
	enemy_dps = max(enemy_dps * P.BOMBARD_DPS_MULT, enemy_dps_base * P.BOMBARD_DPS_FLOOR)
	# 自身反噬：随机 1 个已建成位停产 6 GD（没有已建成位时静默不生效）
	#   pick 取 rng 的低位并保证非负（避免负索引绕到数组末尾，那不是"随机"）
	var pick: int = rng.next_u32() & 0x7FFFFFFF
	var stopped: int = economy.stop_random_slot(P.MEANS_BOMBARD_STOP_GD, pick)
	resolver.events.append({"type": "bombard", "hit": true, "dmg": dmg, "sin": s,
		"dist": dist, "dps_before": before, "dps_after": enemy_dps,
		"stopped_slot": stopped, "x": enemy.pos_x, "y": enemy.pos_y})

## 面板期的唯一合法输入：关面板（入账 + 回银河由 game_root 编排）
func close_panel() -> Dictionary:
	return close_result_panel()

## 下单建造 / 升级（经营层）
func cmd_build(index: int, kind: int) -> Dictionary:
	# v156：有人才有工业——没人的时候连第一座电厂都建不了
	if not has_human():
		return {"ok": false, "reason": "还没有人：先让母星长出生命，才谈得上建造"}
	return economy.queue_build(index, kind, player.rho, player.spin_period_h)

## v126：拆掉一座建筑，空出槽位（材料不退，付能量）
func cmd_demolish(index: int) -> Dictionary:
	if index < 0 or index >= economy.slots.size():
		return {"ok": false, "reason": "没有这个建造位"}
	var sl: Dictionary = economy.slots[index]
	if int(sl["kind"]) == P.B_NONE and int(sl["level"]) <= 0:
		return {"ok": false, "reason": "这一位是空的"}
	if float(sl.get("remaining_gd", 0.0)) > 0.0:
		return {"ok": false, "reason": "正在施工，等建完再拆"}
	if economy.energy + 1e-9 < P.DEMOLISH_ENERGY:
		return {"ok": false, "reason": "能量不够（要 %d）" % int(P.DEMOLISH_ENERGY)}
	economy.energy -= P.DEMOLISH_ENERGY
	var old_name: String = economy.kind_name(int(sl["kind"])) if economy.has_method("kind_name") else "建筑"
	sl["kind"] = P.B_NONE
	sl["level"] = 0
	sl["spec"] = 0
	sl["remaining_gd"] = 0.0
	sl["total_gd"] = 0.0
	return {"ok": true, "name": old_name}


## v127：所有能升的建筑各升一级（一次点击，逐座结算成本）
func cmd_upgrade_all() -> Dictionary:
	var count: int = 0
	var failures: Array = []
	for i in range(economy.slots.size()):
		var sl: Dictionary = economy.slots[i]
		if int(sl["kind"]) == P.B_NONE or int(sl["level"]) <= 0:
			continue
		var r: Dictionary = economy.queue_upgrade(i, player.rho, player.spin_period_h)
		if bool(r.get("ok", false)):
			count += 1
		elif String(r.get("reason", "")).contains("施工") or String(r.get("reason", "")).contains("正在"):
			_upgrade_queue.append(i)     # 排队，等当前施工完
		else:
			failures.append("%d 号位：%s" % [i + 1, String(r.get("reason", ""))])
	if count == 0:
		var why: String = "没有可升级的建筑"
		if failures.size() > 0:
			why = String(failures[0])
		return {"ok": false, "reason": why, "count": 0}
	return {"ok": true, "count": count, "failures": failures}


func cmd_upgrade(index: int) -> Dictionary:
	return economy.queue_upgrade(index, player.rho, player.spin_period_h)

## 战前抉择：迎战（切战斗时钟，敌球 INT 取本场值）[design-v4-layers §4.2]
func cmd_engage(i: int) -> bool:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return false
	if bool(schedule.fired_flags[i]):
		return false
	# ⚠️ 顺序：先读 enemy_int(i)（含规避/残部叠乘），再 engage（它会把 consecutive_avoids 归零）
	violence += P.VIOLENCE_PER_BATTLE   # v64：开打就涨
	battles_fought += 1
	_check_events()
	_begin_battle(i, schedule.enemy_int(i))
	# 盟军舰队：开战削敌（每艘 15%，消耗一艘）
	if fleet > 0:
		fleet -= 1
		enemy.int_val *= (1.0 - P.FLEET_ENEMY_CUT)
	# 特性：增生（加血，不动 DPS —— 承伤预算是设计承诺，不能随手改）
	var tr0: Dictionary = trait_of(i)
	if String(tr0["key"]) == "tough":
		enemy.int_val *= (1.0 + float(tr0["val"]))
	schedule.engage(i, false)
	_consume_resupply()          # 战斗**开局**兑现补给（见 cmd_resupply）
	set_mode_combat()
	return true

## 一场战斗的「开机自检」：所有本场状态在这里归零，绝不散落在 cmd_* 里
func _begin_battle(i: int, p_enemy_int: float) -> void:
	battle_index = i
	battle_preview = loot_preview(i)      # v146：开战那一刻的预估快照
	battle_result = P.BATTLE_NONE
	battle_over = false
	loser_pid = -1
	battle_loot = {"rp": 0.0, "m": 0.0, "sm": 0}
	battle_spend = {"sling": 0, "bomb": 0, "repair": 0, "slam": 0, "m": 0.0, "e": 0.0, "i": 0.0}
	aid_used_this_battle = false
	battle_hits_enemy = 0
	battle_dmg_enemy = 0.0
	battle_hits_taken = 0
	battle_dmg_taken = 0.0
	shell_impact_used = false
	mantle_guard_used = false
	core_last_stand_used = false
	devour_burst_used = false
	regen_block_t = 0.0
	panel_open = false
	loot_claimed = false
	repair_used = 0
	bomb_hits = 0
	bomb_windup_t = 0.0
	bomb_cd_t = 0.0
	repair_windup_t = 0.0
	repair_cd_t = 0.0
	hardstop_t = 0.0
	slam_cd_t = 0.0
	slam_self_int_lost = 0.0
	clock.reset_combat_clock()      # 单场 90s 上限是**本场**的 90s，不是累计
	# 星图方向（v50）：敌星更硬 / 更凶，或更软——乘子只从 params 取
	p_enemy_int *= starmap.mod("enemy_int")
	enemy.int_val = p_enemy_int
	battle_enemy_int = p_enemy_int
	enemy_dps_base = float(P.ENCOUNTER_DPS[i]) * starmap.mod("enemy_dps")
	enemy_dps = enemy_dps_base
	enemy_atk_t = 0.0               # 开局即开火：拍点相位对齐，60s 内恰落 23 发（E1 实测口径）
	# ---- 科技兑现（v14 元素图 / grid3x3 回退）：只在本场开局给一次 ----
	_sync_effects()
	var fx: Dictionary = effects()
	var int_bonus: float = float(fx["int_bonus"])
	var int_cap: float = P.INT_MAX + int_bonus
	player.int_val = minf(player.int_val + int_bonus, int_cap)
	# 星核（repair_start）：按 INT 上限比例补，封顶
	var rep: float = float(fx["repair_start"]) * int_cap
	if rep > 0.0:
		player.int_val = minf(player.int_val + rep, int_cap)
	economy.energy = minf(economy.energy + float(fx["energy_start"]),
		P.ENERGY_CAP + float(fx["energy_cap"]))

# ==================== 每层独占动作 [design-v4-layers §2.6 / §3.2] ====================
## L1 近轨道 · 补给装填：每局 1 次，装填后**下一场战斗开局**兑现 E +60
##   数值只从 P.RESUPPLY_* 取，不在这里自创倍率
func cmd_resupply() -> Dictionary:
	if resupply_armed:
		return {"ok": false, "reason": "已装填，等下一场战斗开局兑现"}
	if resupply_used >= P.RESUPPLY_PER_RUN:
		return {"ok": false, "reason": "本局补给已用过（每局 %d 次）" % P.RESUPPLY_PER_RUN}
	resupply_used += 1
	resupply_armed = true
	return {"ok": true, "energy": P.RESUPPLY_ENERGY}

## 按钮可用性（HUD 置灰用；不含"已装填"以外的花活）
func resupply_available() -> bool:
	return resupply_used < P.RESUPPLY_PER_RUN and not resupply_armed

## 战斗开局统一兑现点：cmd_engage / 超时自动迎战 / --combat 都从这里过一手
func _consume_resupply() -> void:
	if not resupply_armed:
		return
	resupply_armed = false
	economy.add_energy(P.RESUPPLY_ENERGY)   # 超上限部分丢弃，不破 energy ≤ cap 不变式

## L3 地下 · 深层钻探：一次性 M +40，**每位限 1 次**
##   L3 的类型锁保证该层位只会是矿塔 ⇒「矿塔位」与「L3 位」等价，不需要先建成
func cmd_deep_drill(index: int) -> Dictionary:
	if index < 0 or index >= P.SLOT_COUNT:
		return {"ok": false, "reason": "位号越界"}
	if int(P.SLOT_LAYER[index]) != 3:
		return {"ok": false, "reason": "位%d 不在 L3 地下，无法钻探" % (index + 1)}
	var used: int = int(deep_drilled[index])
	if used >= P.DEEP_DRILL_PER_SLOT:
		return {"ok": false, "reason": "位%d 已钻探过（每位限 %d 次）" % [index + 1, P.DEEP_DRILL_PER_SLOT]}
	deep_drilled[index] = used + 1
	deep_drill_count += 1
	economy.metal += P.DEEP_DRILL_METAL
	return {"ok": true, "metal": P.DEEP_DRILL_METAL, "left": P.DEEP_DRILL_PER_SLOT - 1}

func deep_drill_available(index: int) -> bool:
	if index < 0 or index >= P.SLOT_COUNT:
		return false
	if int(P.SLOT_LAYER[index]) != 3:
		return false
	return int(deep_drilled[index]) < P.DEEP_DRILL_PER_SLOT

## 战前抉择：规避（花 M/E/I，失战利品，敌意 +15，残部并入下一场 ×1.25；**不耗可施工 GD**）
func cmd_avoid(i: int) -> Dictionary:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return {"ok": false, "reason": "场次越界"}
	var r: Dictionary = schedule.avoid(i, economy)
	if bool(r["ok"]):
		# v5：规避**不改变所处界面**（在哪看着就在哪看着）。旧版一律 set_mode_manage()
		# 会把「航行态规避」错误地拽进经营界面，而且会顺手关掉自转。
		if clock.is_combat():
			set_mode_galaxy()
	return r

## 当前挂起待抉择的场次（-1 = 无）
func pending_encounter() -> int:
	return schedule.pending_index

## 战后修补 INT：金属 6/点 [tech §五]
func cmd_repair_int(points: float) -> bool:
	if points <= 0.0:
		return false
	var cost: float = points * P.INT_REPAIR_METAL_PER_POINT
	if economy.metal < cost:
		return false
	economy.metal -= cost
	player.heal(points)
	return true

# ============================ 事件 ============================
func drain_events() -> Array:
	var out: Array = resolver.drain_events()
	out.append_array(schedule.drain_events())
	return out

# ============================ 自检 ============================
func check_invariants() -> Array:
	var bad: Array = []
	bad.append_array(clock.check_invariants())
	bad.append_array(economy.check_invariants())
	if not player.is_sane():
		bad.append("玩家球状态非法 %s" % str(player.snapshot()))
	if not enemy.is_sane():
		bad.append("敌球状态非法 %s" % str(enemy.snapshot()))
	# 派生量不变式：battle_over ⇔ battle_result != 0 [v6 §3.4]
	if battle_over != (battle_result != P.BATTLE_NONE):
		bad.append("battle_over 与 battle_result 不同步（%s vs %d）" % [str(battle_over), battle_result])
	if enemy_dps < 0.0 or not is_finite(enemy_dps):
		bad.append("敌 DPS 非法 %f" % enemy_dps)
	return bad

func snapshot() -> Dictionary:
	return {
		"tick": tick_count,
		"clock": clock.snapshot(),
		"player": player.snapshot(),
		"enemy": enemy.snapshot(),
		"economy": economy.snapshot(),
		"schedule": schedule.snapshot(),
		"battle_over": battle_over,
		"battle": {
			"result": battle_result, "loot": battle_loot.duplicate(),
			"spend": battle_spend.duplicate(), "enemy_dps": enemy_dps,
			"dps_base": enemy_dps_base, "bomb_hits": bomb_hits,
			"repair_used": repair_used, "panel_open": panel_open,
			"loot_claimed": loot_claimed, "index": battle_index,
			"enemy_int0": battle_enemy_int,
		},
		"rng_draws": rng.draw_count,
		"slam": {"count": slam_count, "cd": slam_cd_t, "hardstop": hardstop_t},
		"resupply": {"used": resupply_used, "armed": resupply_armed},
		"deep_drill": {"count": deep_drill_count, "per_slot": deep_drilled},
	}
