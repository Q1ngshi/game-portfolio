extends RefCounted
## ============================================================================
## EncounterSchedule — 遭遇排程 + 预警 + 迎战/规避 [design-v4-layers §4]
## ----------------------------------------------------------------------------
## 职责
##   ① 按 GD 12/22/34/46 依次触发 4 场遭遇；提前 3 GD 预警（四层皆可见）
##   ② 玩家在预警窗口内选「迎战」或「花资源规避」；到点未选 = 默认迎战（防挂机）
##   ③ 规避四道堵漏：失战利品 / 敌意 +15 / 残部并入下一场 INT ×1.25（可叠 1 次，封顶 1.5625）
##      / **不耗可施工 GD**（这是规避存在的唯一理由）
## 数据结构
##   fired_flags / warned_flags / avoided_flags / consecutive_avoids / pending_engage
## 关键流程
##   tick_gd(gd_now) → 跨阈值：先预警（trig-3），到点把 "awaiting" 置真并排队等玩家选
##                    → engage(i) / avoid(i, economy) 二者之一落地，才 advance
## 对外接口
##   tick_gd / pending_index / engage / avoid / avoid_cost / can_avoid / enemy_int
##   / build_gd_consumed / drain_events
## ============================================================================

const P = preload("res://config/params.gd")

var first_run: bool = false
var fired_flags: Array = []
var fled_flags: Array = []      # v141：跳过记录（打 / 跳 都要能回看）
var warned_flags: Array = []
var avoided_flags: Array = []
var fired_list: Array = []
var fired_index: Array = []
var events: Array = []

## 规避叠加：连续规避次数（封顶 P.AVOID_STACK_MAX），乘在**下一场**敌 INT 上
var consecutive_avoids: int = 0
var avoid_count: int = 0
var engaged_count: int = 0            # 只统计「迎战」的场次（决定吃掉多少可施工 GD）
var hostility: float = 0.0            # 全星系敌意累计
var rejected_avoids: int = 0          # 同一敌星二次规避被拒次数（测试观测点）
var carry_overs: int = 0              # LOSS / TIMEOUT 残部移交次数（v6）

## 待玩家抉择的场次（-1 = 无）；默认迎战：pending_t 耗尽即自动迎战
## v8：pending_t 的单位从「真实秒」改成「年」（战略时间），跟着时间倍率一起缩 —— 见 P.ENCOUNTER_DECIDE_YEARS
var pending_index: int = -1
var pending_t: float = 0.0

func _init(p_first_run: bool = false) -> void:
	first_run = p_first_run
	for i in range(P.ENCOUNTER_COUNT):
		fired_flags.append(false)
		fled_flags.append(false)
		warned_flags.append(false)
		avoided_flags.append(false)
	if first_run:
		events.append({"type": "relief", "rp": P.FIRST_RUN_RP,
			"relic": P.FIRST_RUN_RELIC_COUNT, "enc1_int": P.FIRST_RUN_ENC1_INT})

func count_fired() -> int:
	return fired_list.size()

## 施工时间被遭遇吃掉多少 GD（**只有迎战才算**，规避不吃 GD [§4.4 第 4 条]）
func build_gd_consumed() -> float:
	return float(engaged_count) * P.ENCOUNTER_GD_COST

## 规避叠乘子：1.25^min(连续规避次数, 2)
func avoid_mult() -> float:
	var n: int = consecutive_avoids
	if n > P.AVOID_STACK_MAX:
		n = P.AVOID_STACK_MAX
	return pow(P.AVOID_ENEMY_INT_MULT, float(n))

## 第 i 场的敌 INT（首局第 1 场走扶贫值；再乘规避叠乘子）[§4.2 / §4.4 第 3 条]
func enemy_int(i: int) -> float:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return 0.0
	var base: float = P.FIRST_RUN_ENC1_INT if (i == 0 and first_run) else float(P.ENCOUNTER_INT[i])
	return base * avoid_mult()

func warn_gd(i: int) -> float:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return 0.0
	return float(P.ENCOUNTER_GD[i]) - P.ENCOUNTER_WARN_GD

func tier_of(i: int) -> int:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return 0
	return int(P.ENCOUNTER_TIER[i])

# ---------------------------------------------------------------- 规避价目
## M = ceil(1.5×敌INT/5)×5 ；E = 敌INT ；I = 5×(Tier−1)  [§4.3 完整价目表]
func avoid_cost(i: int) -> Dictionary:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return {"m": 0.0, "e": 0.0, "i": 0.0}
	var it: float = enemy_int(i)
	var raw: float = P.AVOID_M_K * it / P.AVOID_M_STEP
	var buckets: float = ceil(raw)
	return {
		"m": buckets * P.AVOID_M_STEP,
		"e": it,
		"i": P.AVOID_I_PER_TIER * float(tier_of(i) - 1),
	}

## 同一敌星只能规避一次 [§4.4]
func can_avoid(i: int, economy) -> Dictionary:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return {"ok": false, "reason": "场次越界"}
	if bool(avoided_flags[i]):
		return {"ok": false, "reason": "该敌星已规避过（同一敌星只能规避一次）"}
	var c: Dictionary = avoid_cost(i)
	if economy != null and not economy.can_afford(c):
		return {"ok": false, "reason": economy.missing_reason(c)}
	if economy != null and economy.isotope < float(c["i"]):
		return {"ok": false, "reason": "同位素不足（需 %d，现 %d）" % [int(c["i"]), int(economy.isotope)]}
	return {"ok": true, "reason": ""}

# ---------------------------------------------------------------- 主推进
func tick_gd(gd_now: float) -> void:
	for i in range(P.ENCOUNTER_COUNT):
		var trig: float = float(P.ENCOUNTER_GD[i])
		# 预警（提前 3 GD）
		if not bool(warned_flags[i]) and gd_now >= trig - P.ENCOUNTER_WARN_GD and gd_now < trig:
			warned_flags[i] = true
			events.append({"type": "warn", "index": i, "at_gd": gd_now,
				"trigger_gd": trig, "int": enemy_int(i),
				"cost": avoid_cost(i),
				"name": String(P.ENCOUNTER_NAMES[i])})
		# 到点：若本场尚未结算，挂起等玩家选（默认迎战）
		if not bool(fired_flags[i]) and gd_now >= trig:
			if pending_index < 0:
				pending_index = i
				pending_t = P.ENCOUNTER_DECIDE_YEARS
			# 已挂起本场时**不重复**入队；若更晚的场次越过也不抢（一次只处理一场）

## 每帧推进「等玩家抉择」的倒计时（单位 = 年，调用方负责乘时间倍率）；超时 = 默认迎战
## 返回本帧应自动迎战的场次序号（-1 = 无需自动）
func tick_decide(dt: float) -> int:
	if pending_index < 0:
		return -1
	pending_t -= dt
	if pending_t > 0.0:
		return -1
	var i: int = pending_index
	engage(i, true)
	return i

## 迎战：清空挂起、重置规避叠乘（打赢了敌星就没了，残部不再滚雪球）
func engage(i: int, auto: bool = false) -> void:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return
	if bool(fired_flags[i]):
		return
	fired_flags[i] = true
	fired_list.append(float(P.ENCOUNTER_GD[i]))
	fired_index.append(i)
	engaged_count += 1                 # 迎战吃 1 GD 可施工时间 [§4.2]
	consecutive_avoids = 0
	if pending_index == i:
		pending_index = -1
		pending_t = 0.0
	events.append({"type": "encounter", "index": i, "at_gd": float(P.ENCOUNTER_GD[i]),
		"int": enemy_int(i), "dps": float(P.ENCOUNTER_DPS[i]),
		"name": String(P.ENCOUNTER_NAMES[i]), "auto": auto,
		"gd_cost": P.ENCOUNTER_GD_COST, "first_run_relief": (i == 0 and first_run)})

## 掠过（v38）：不打也不付钱，直接跳过本场。
##   与 engage 的区别：**不进战斗**、不算 engaged_count（不吃可施工时间）；
##   与 avoid 的区别：**不扣资源**、不叠规避乘子。敌意小幅上涨。
func mark_fled(i: int, aggression: float) -> bool:
	if i < 0 or i >= P.ENCOUNTER_COUNT:
		return false
	if bool(fired_flags[i]):
		return false
	fired_flags[i] = true
	fired_list.append(float(P.ENCOUNTER_GD[i]))
	fired_index.append(i)
	hostility += P.FLEE_HOSTILITY
	if pending_index == i:
		pending_index = -1
		pending_t = 0.0
	if i < fled_flags.size():
		fled_flags[i] = true
	events.append({"type": "fled", "index": i, "at_gd": float(P.ENCOUNTER_GD[i]),
		"aggression": aggression, "int": enemy_int(i),
		"name": String(P.ENCOUNTER_NAMES[i])})
	return true


## 规避：扣 M/E/I → 标记已规避 → 叠乘子（下一场 ×1.25，可叠 1 次，封顶 1.5625）
## **不扣可施工 GD**（AVOID_GD_COST = 0）
func avoid(i: int, economy) -> Dictionary:
	var v: Dictionary = can_avoid(i, economy)
	if not bool(v["ok"]):
		rejected_avoids += 1
		return v
	var c: Dictionary = avoid_cost(i)
	if economy != null:
		economy.spend(c)
	avoided_flags[i] = true
	avoid_count += 1
	# 该敌星不消失：残部并入下一场
	if consecutive_avoids < P.AVOID_STACK_MAX:
		consecutive_avoids += 1
	hostility += P.AVOID_HOSTILITY
	# 规避也算「这场结了」，但**不记 engaged_count** ⇒ 不吃 1 GD 可施工时间（这是规避的真收益）
	fired_flags[i] = true
	fired_list.append(float(P.ENCOUNTER_GD[i]))
	fired_index.append(i)
	if pending_index == i:
		pending_index = -1
		pending_t = 0.0
	events.append({"type": "avoid", "index": i, "cost": c,
		"next_mult": avoid_mult(), "hostility": hostility,
		"name": String(P.ENCOUNTER_NAMES[i])})
	return {"ok": true, "reason": "", "cost": c}

## 战败 / 超时的「残部并入下一场」：**复用规避的同一套常量，不新增常量** [v6 §3.3]
##   效果 = 下一场敌 INT ×AVOID_ENEMY_INT_MULT（可叠 AVOID_STACK_MAX 次，封顶 1.5625）
##   ⚠️ 不产生敌意（你确实打了；TIMEOUT 敌意恒 0）
##   调用时机必须在 schedule.engage(i+1) 之前 —— engage 会把 consecutive_avoids 归零
func carry_over_enemy() -> float:
	if consecutive_avoids < P.AVOID_STACK_MAX:
		consecutive_avoids += 1
	carry_overs += 1
	events.append({"type": "carry_over", "next_mult": avoid_mult(),
		"stacks": consecutive_avoids})
	return avoid_mult()

func drain_events() -> Array:
	var out: Array = events
	events = []
	return out

func snapshot() -> Dictionary:
	return {
		"fired": fired_list.duplicate(), "count": count_fired(),
		"first_run": first_run, "build_gd_consumed": build_gd_consumed(),
		"avoided": avoided_flags.duplicate(), "avoid_count": avoid_count,
		"engaged_count": engaged_count,
		"consecutive_avoids": consecutive_avoids, "avoid_mult": avoid_mult(),
		"hostility": hostility, "pending": pending_index,
		"carry_overs": carry_overs,
	}
