extends RefCounted
## ============================================================================
## CombatResolver — 战斗层结算（当前只有 1 种攻击 + 狂顶边界）
## ----------------------------------------------------------------------------
## 职责
##   ① 投射物命中结算：飞行 → 命中 → 扣 INT 14 + 击退 + 挤压 + 定帧 [§5.2 W_SLING]
##   ② 狂顶边界结算：冲击 = ρ·v²，≥ 门槛则产出「墙体受力」事件（形变+闪光在 view）
##   ③ 战败判定：INT ≤ 0 → 判负，战后 INT 保底 15 [§5.1]
## 数据结构
##   projectiles : Array[{from, to, tx, ty, t, dur, dmg, owner}]
##   events      : Array[{type, ...}]（view 层消费后清空）
## 关键流程
##   tick(dt, bodies) → 推进投射物 → 到点结算 → 收集 wall 事件 → 产出统一事件流
## 对外接口
##   spawn_projectile / tick / settle_wall / apply_defeat_floor / drain_events
## ============================================================================

const P = preload("res://config/params.gd")

const MAX_PROJECTILES: int = 16         # 活跃投射物 ≤16 [§5.4]

var projectiles: Array = []
var events: Array = []
var wall_reacts: int = 0
var hits: int = 0
## v9 球对球碰撞：同一对球的伤害冷却（秒）。只压伤害，不影响分离与反弹
var collide_cd: float = 0.0
var collide_count: int = 0

# ---------------------------------------------------------------- 投射物
## 玩家引力弹弓（唯一走 PROJ_DAMAGE_BASE 的入口）：
##   单发 = 14 × k_sling(ρ) = 12.9–17.9 [数值档 §5.1]，命中吃薄弱带 ×1.35 [总纲 §2.3]
## power_mult（v14 火药桶）：弹弓伤害倍率，默认 1.0 ⇒ 不改变 v6 锁定的基准值
func spawn_projectile(from_body, to_body, owner_pid: int, power_mult: float = 1.0) -> bool:
	return _spawn(from_body, to_body, owner_pid,
		P.PROJ_DAMAGE_BASE * from_body.sling_mult() * maxf(0.0, power_mult), true)

## 敌方输出（E1 口径修正）：伤害由上层按 **ENCOUNTER_DPS × ENEMY_ATTACK_INTERVAL** 算好传进来。
##   ⚠️ 这里**不出现 PROJ_DAMAGE_BASE**，也不吃薄弱带 —— 敌 DPS 是已经对玩家校准过的总量，
##   再乘 1.35 会让 §七 全部承伤验算失效。 [v6 §1.2 E1 / §2.3]
func spawn_enemy_projectile(from_body, to_body, dmg: float) -> bool:
	return _spawn(from_body, to_body, 1, dmg, false)

## 通用入口：owner 决定飞行方向，dmg 由调用方按各自口径算好，weak 决定是否吃薄弱带
func _spawn(from_body, to_body, owner_pid: int, dmg: float, use_weak_band: bool) -> bool:
	if projectiles.size() >= MAX_PROJECTILES:
		return false
	if from_body == null or to_body == null:
		return false
	projectiles.append({
		"from_id": from_body.pid,
		"to_id": to_body.pid,
		"fx": from_body.pos_x,
		"fy": from_body.pos_y,
		"x": from_body.pos_x,
		"y": from_body.pos_y,
		"tx": to_body.pos_x,
		"ty": to_body.pos_y,
		"t": 0.0,
		"dur": P.PROJ_DURATION,
		"dmg": dmg,
		"weak": use_weak_band,
		"owner": owner_pid,
	})
	events.append({"type": "shot", "from": owner_pid,
		"x": from_body.pos_x, "y": from_body.pos_y,
		"tx": to_body.pos_x, "ty": to_body.pos_y})
	return true

## 推进投射物；bodies 为 [player, enemy]（按 pid 索引）
func tick(dt: float, bodies: Array) -> void:
	if dt <= 0.0 or not is_finite(dt):
		return
	if collide_cd > 0.0:
		collide_cd -= dt
		if collide_cd < 0.0:
			collide_cd = 0.0
	var alive: Array = []
	for i in range(projectiles.size()):
		var pr: Dictionary = projectiles[i]
		var t: float = float(pr["t"]) + dt
		var dur: float = float(pr["dur"])
		if dur <= 0.0:
			dur = 0.001
		var k: float = t / dur
		if k > 1.0:
			k = 1.0
		var fx: float = float(pr["fx"])
		var fy: float = float(pr["fy"])
		var tx: float = float(pr["tx"])
		var ty: float = float(pr["ty"])
		# 二次缓入（白模 TRANS_QUAD + EASE_IN）：k²
		var e: float = k * k
		pr["x"] = fx + (tx - fx) * e
		pr["y"] = fy + (ty - fy) * e
		pr["t"] = t
		if t >= dur:
			_resolve_hit(pr, bodies)
		else:
			alive.append(pr)
	projectiles = alive

func _resolve_hit(pr: Dictionary, bodies: Array) -> void:
	var target = _find_body(bodies, int(pr["to_id"]))
	var src = _find_body(bodies, int(pr["from_id"]))
	if target == null or src == null:
		return
	var dx: float = target.pos_x - src.pos_x
	var dy: float = target.pos_y - src.pos_y
	var dlen: float = sqrt(dx * dx + dy * dy)
	if dlen < 0.001:
		dx = 1.0
		dy = 0.0
		dlen = 1.0
	dx = dx / dlen
	dy = dy / dlen

	var dmg: float = float(pr["dmg"])
	if bool(pr.get("weak", false)):
		dmg = dmg * target.weak_band_mult(dx, dy)   # 薄弱带 ×1.35（只有玩家弹弓吃）[总纲 §2.3]
	# v280：我方打敌方吃"结构抗性"（此前一场遭遇 1~2 发就死，四场 6 秒打完）
	#   注意：这里是最底层伤害入口，planet_body.damage() 直接扣 INT；
	#   match_sim._enemy_take() 只服务撞击/轰炸，别改错地方（v280 第一版就改错了）。
	if int(pr["owner"]) == 0:
		dmg = dmg * P.ENEMY_DMG_TAKEN_MULT

	target.trigger_squish(dx, dy, 1.0)
	target.trigger_knock(dx, dy, P.PROJ_KNOCKBACK)   # 投射物击退演出量（白模值）
	target.damage(dmg)
	target.vel_x += dx * P.PROJ_VEL_PUSH
	target.vel_y += dy * P.PROJ_VEL_PUSH
	# 定帧：白模命中冻结双方 0.07s
	src.hitstop(P.HITSTOP_PROJ)
	target.hitstop(P.HITSTOP_PROJ)
	hits += 1
	events.append({
		"type": "hit", "target": target.pid, "dmg": dmg,
		"x": target.pos_x, "y": target.pos_y,
		"dir_x": dx, "dir_y": dy,
		"int_left": target.int_val,
	})

# ---------------------------------------------------------------- 狂顶边界
## 把一个 wall 事件结算成「墙体受力」：门槛量纲 ρv² ≥ 45 才算数 [总纲 §2.4]
func settle_wall(body, ev: Dictionary) -> Dictionary:
	var gate: float = float(ev["impulse"])
	var impact: float = float(ev["impact"])
	var react: bool = gate >= P.WALL_IMPACT_MIN
	var out: Dictionary = {
		"type": "wall", "actor": int(ev["actor"]), "side": String(ev["side"]),
		"speed": float(ev["speed"]), "impulse": gate, "impact": impact,
		"wall_react": react,
		"dir_x": float(ev["dir_x"]), "dir_y": float(ev["dir_y"]),
		"x": body.pos_x, "y": body.pos_y,
		"int_damage": 0.0,   # 撞墙本身不自伤；狂顶自伤在 cmd_slam 时按 IMPACT 结算 [数值档 §5.1]
	}
	if react:
		wall_reacts += 1
		body.trigger_squish(float(ev["dir_x"]), float(ev["dir_y"]),
			1.0 if impact < 18.0 else 1.6)
		# 击退演出量 = KNOCKBACK_U = K_KB×v/ρ [数值档 §2.1]
		body.trigger_knock(float(ev["dir_x"]), float(ev["dir_y"]),
			body.knockback_distance(float(ev["speed"])))
		body.hitstop(P.HITSTOP_WALL)
	events.append(out)
	return out

## 狂顶代价结算（下令瞬间扣，不依赖是否命中墙体）[数值档 §5.1 / §5.5]
## 返回 {impact, self_int, foe_int}
func slam_cost(attacker, foe) -> Dictionary:
	var impact: float = attacker.impact_value(P.SLAM_SPEED)   # 0.01×ρ×32²
	var self_int: float = P.SLAM_SELF_INT_MULT * impact       # 0.30×IMPACT（1.84–7.37）
	if impact >= P.SLAM_EXTRA_IMPACT:                          # IMPACT≥18 额外 −4 INT
		self_int += P.SLAM_EXTRA_SELF_INT
	var foe_int: float = 0.0
	if foe != null:
		var dx: float = foe.pos_x - attacker.pos_x
		var dy: float = foe.pos_y - attacker.pos_y
		if sqrt(dx * dx + dy * dy) <= P.SLAM_FOE_RANGE:         # 路径 1.2 单位内夹带命中
			foe_int = P.SLAM_FOE_INT_MULT * impact
	return {"impact": impact, "self_int": self_int, "foe_int": foe_int}

## 把某颗球本帧产生的 wall 事件全部结算
func settle_body_walls(body) -> Array:
	var out: Array = []
	var raws: Array = body.take_wall_events()
	for i in range(raws.size()):
		var ev: Dictionary = raws[i]
		out.append(settle_wall(body, ev))
	return out

# ---------------------------------------------------------------- 球对球碰撞（v9）
## 两球重叠 → ①位置分离（等质量各退一半）②法向等质量一弹（恢复系数 e）
## ③接近速度 vn 超门槛才结算伤害，双方都掉：主动撞的一方 35%，被撞的 65%
## 返回 {} 表示本帧没接触；返回的字典同时被 append 进事件流（view 用它做震屏/爆点）
## 纪律：本函数**不做随机、不读时钟**，同一组输入必得同一结果（确定性断言盯着）
func settle_body_body(a, b) -> Dictionary:
	if a == null or b == null:
		return {}
	# v10：半径是每颗球自己的（我方会随环段长大），不再用常量 2R
	var ra: float = float(a.radius)
	var rb: float = float(b.radius)
	var sep: float = ra + rb + P.COLLIDE_GAP
	var dx: float = b.pos_x - a.pos_x
	var dy: float = b.pos_y - a.pos_y
	var d: float = sqrt(dx * dx + dy * dy)
	if d >= sep:
		return {}
	var nx: float = 1.0
	var ny: float = 0.0
	if d > 0.0001:
		nx = dx / d
		ny = dy / d
	# ① 分离：把重叠量各退一半（贴着也不许穿过去）
	var overlap: float = sep - d
	if overlap > 0.0:
		var half: float = overlap * 0.5
		a.pos_x -= nx * half
		a.pos_y -= ny * half
		b.pos_x += nx * half
		b.pos_y += ny * half
	# 法向接近速度：>0 表示 a 正在追着 b 撞（n 从 a 指向 b）
	var vn: float = (a.vel_x - b.vel_x) * nx + (a.vel_y - b.vel_y) * ny
	var out: Dictionary = {
		"type": "collide", "a": a.pid, "b": b.pid,
		"x": (a.pos_x + b.pos_x) * 0.5, "y": (a.pos_y + b.pos_y) * 0.5,
		"vn": vn, "dmg_a": 0.0, "dmg_b": 0.0, "strong": false,
	}
	if vn <= 0.0:
		return out            # 正在分开：只分离，不改速度、不掉血
	# ② 速度：等质量一维碰撞 va' = ½[(1−e)va + (1+e)vb]
	var e: float = P.COLLIDE_RESTITUTION
	var va_n: float = a.vel_x * nx + a.vel_y * ny
	var vb_n: float = b.vel_x * nx + b.vel_y * ny
	var va_new: float = 0.5 * ((1.0 - e) * va_n + (1.0 + e) * vb_n)
	var vb_new: float = 0.5 * ((1.0 + e) * va_n + (1.0 - e) * vb_n)
	a.vel_x += (va_new - va_n) * nx
	a.vel_y += (va_new - va_n) * ny
	b.vel_x += (vb_new - vb_n) * nx
	b.vel_y += (vb_new - vb_n) * ny
	# 冷却期内：已经弹开了，但这次接触不再扣血（同一次接触不许连扣）
	if collide_cd > 0.0:
		return out
	var raw: float = (vn - P.COLLIDE_V_MIN) * P.COLLIDE_K_DMG
	if raw <= 0.0:
		return out            # 门槛之下：只弹开，不惩罚正常漂移
	collide_cd = P.COLLIDE_CD
	var total: float = minf(raw, P.COLLIDE_MAX_DMG)
	# v10：份额按**质量**分（体积 ∝ r³），再乘「撞人方吃亏少」的方向偏置。
	# 等半径时 base = 0.5、bias = 0.7 ⇒ 0.35 —— 与 v9 的定值完全一致（老断言不受影响）。
	# 满级球（r=0.80，质量 2.37）撞裸球：0.297 × 0.7 = 20.8% vs 79.2%。
	var ma: float = pow(float(a.radius) / P.BODY_R_BASE, P.BODY_MASS_EXP)
	var mb: float = pow(float(b.radius) / P.BODY_R_BASE, P.BODY_MASS_EXP)
	var base_a: float = mb / (ma + mb)                       # 重的吃亏少
	var share_a: float = clampf(base_a * (P.COLLIDE_FAST_SHARE / 0.5), 0.10, 0.90)
	# v35：**主动方吃亏少**。分别算两边"朝对方撞"的速度分量，谁大谁是主动方。
	var act_a: float = a.vel_x * nx + a.vel_y * ny
	var act_b: float = -(b.vel_x * nx + b.vel_y * ny)
	if absf(act_a - act_b) > P.COLLIDE_ACTIVE_EPS:
		share_a = P.COLLIDE_ACTIVE_TAKE if act_a > act_b else (1.0 - P.COLLIDE_ACTIVE_TAKE)
	# v151：碰撞倍率——岩石多的球撞人更疼；同时自己也更容易被硬球撞伤
	var ma2: float = clampf(float(a.get("collide_mult")), 0.25, 3.0)
	var mb2: float = clampf(float(b.get("collide_mult")), 0.25, 3.0)
	var dmg_a: float = minf(total * share_a * mb2, P.COLLIDE_MAX_DMG * 1.5)
	var dmg_b: float = minf(total * (1.0 - share_a) * ma2, P.COLLIDE_MAX_DMG * 1.5)
	a.damage(dmg_a)
	b.damage(dmg_b)
	# 演出契约：两边都挤、都被推开、都定帧一小下（view 只看 seq 变化）
	a.trigger_squish(-nx, -ny, 1.4)
	b.trigger_squish(nx, ny, 1.4)
	var kb: float = a.knockback_distance(minf(absf(vn), P.SLAM_SPEED))
	a.trigger_knock(-nx, -ny, kb)
	b.trigger_knock(nx, ny, kb)
	a.hitstop(P.HITSTOP_PROJ)
	b.hitstop(P.HITSTOP_PROJ)
	collide_count += 1
	out["dmg_a"] = dmg_a
	out["dmg_b"] = dmg_b
	out["strong"] = total >= P.COLLIDE_MAX_DMG * 0.5
	out["int_a"] = a.int_val
	out["int_b"] = b.int_val
	events.append(out)
	return out

## 受击墙体的凹陷幅度（view 层用，纯数值在这里算好）[白模 clamp(impact*0.02, 0.10, 0.5)]
func wall_indent(impulse: float) -> float:
	var v: float = impulse * 0.02
	if v < 0.10:
		return 0.10
	if v > 0.50:
		return 0.50
	return v

# ---------------------------------------------------------------- 胜负
## INT ≤ 0 → 判负。返回被打穿的球（无则 null）
func check_defeat(bodies: Array):
	for i in range(bodies.size()):
		var b = bodies[i]
		if b != null and b.int_val <= 0.0:
			events.append({"type": "defeat", "loser": b.pid, "x": b.pos_x, "y": b.pos_y})
			return b
	return null

## 战败保底：双方 INT 都不低于 15 [§5.1]
func apply_defeat_floor(bodies: Array) -> void:
	for i in range(bodies.size()):
		var b = bodies[i]
		if b != null:
			b.apply_defeat_floor()

# ---------------------------------------------------------------- 工具
func _find_body(bodies: Array, pid: int):
	for i in range(bodies.size()):
		var b = bodies[i]
		if b != null and b.pid == pid:
			return b
	return null

func drain_events() -> Array:
	var out: Array = events
	events = []
	return out

func pending_events() -> int:
	return events.size()
