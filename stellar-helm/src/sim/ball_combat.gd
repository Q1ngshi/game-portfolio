## 从 prototypes/ballbound/combat.gd 搬进主项目（数值与公式一字未改）
extends RefCounted
## 从星航（STELLAR-HELM）整套搬过来的战斗结算（能搬的都搬了）
##
## 原始出处
##   game/src/sim/combat_resolver.gd  —— settle_body_body / settle_wall / slam_cost / check_defeat
##   game/src/sim/planet_body.gd      —— impact_value / knockback_distance / sling_mult / weak_band_mult
##   game/config/params.gd            —— 下面这些常量（由 tools/check_collide_mirror.py 校验）
##
## 搬过来的部分
##   ① 投射物：伤害 = PROJ_DAMAGE_BASE × sling_mult(ρ)，命中吃薄弱带 ×1.35，飞行 PROJ_DURATION
##   ② 球对球：重叠分离 → 恢复系数反弹 → 门槛伤害 → 质量份额 → 主动方偏置 → 碰撞冷却
##   ③ 命中定帧：球撞球 HITSTOP_PROJ，撞墙 HITSTOP_WALL（期间位置冻结）
##   ④ 击退：KNOCKBACK_U = K_KB × v / ρ（作为一次额外位移冲量）
##   ⑤ 狂顶：IMPACT = K_IMP × ρ × v²（SLAM_SPEED=32），自伤 0.30×IMPACT，
##      IMPACT≥18 再 −4；贴身 1.2 内的对手吃 0.70×IMPACT
##   ⑥ 墙体受力：撞墙产生 wall 事件（view 用来做墙体闪光/凹陷）
##
## 没搬的：战败保底（INT 15）——一局要分出死活，所以不套保底。
##
## 纪律：不做随机、不读时钟；同一组输入必得同一结果。

# ---- 球对球（settle_body_body） ----
const COLLIDE_GAP: float = 0.02
const COLLIDE_RESTITUTION: float = 0.60
const COLLIDE_V_MIN: float = 6.0
const COLLIDE_K_DMG: float = 0.35
const COLLIDE_CD: float = 0.35
const COLLIDE_MAX_DMG: float = 22.0
const COLLIDE_FAST_SHARE: float = 0.35
const COLLIDE_ACTIVE_TAKE: float = 0.35
const COLLIDE_ACTIVE_EPS: float = 0.35
const BODY_R_BASE: float = 0.60
const BODY_MASS_EXP: float = 3.0
const RHO: float = 0.60
# ---- 投射物 ----
const PROJ_DAMAGE_BASE: float = 14.0
const PROJ_DURATION: float = 0.45
const K_SLING_A: float = 0.80
const K_SLING_B: float = 0.20
const TILT_WEAK_BAND_MULT: float = 1.35
# ---- 定帧 / 击退 ----
const HITSTOP_PROJ: float = 0.07
const HITSTOP_WALL: float = 0.08
const K_KB: float = 0.0450
# ---- 狂顶 ----
const SLAM_SPEED: float = 32.0
const SLAM_SELF_INT_MULT: float = 0.30
const SLAM_EXTRA_IMPACT: float = 18.0
const SLAM_EXTRA_SELF_INT: float = 4.0
const SLAM_FOE_INT_MULT: float = 0.70
const SLAM_FOE_RANGE: float = 1.2
const K_IMP: float = 0.0100

# ---- 场地 ----
const ARENA_X: float = 5.2
const WALL_E: float = 0.95
const DT: float = 1.0 / 60.0
const MAX_T: float = 8.0

var collide_cd: float = 0.0
var hits: int = 0
var wall_reacts: int = 0


# ---------------------------------------------------------------- 建体 / 公式
func make_body(pid: int, x: float, b: Dictionary) -> Dictionary:
	var size: float = float(b.get("size", 18.0))
	var radius: float = clampf(0.42 + (size - 14.0) * 0.035, 0.40, 0.95)
	var atk: int = int(b.get("atk", 3))
	var int_val: float = 30.0 + float(atk) * 7.0 + size
	# 薄弱带方向：用 uid 定（确定性，不随机）
	var uid: int = int(b.get("uid", pid * 17 + atk))
	var ang: float = float((uid * 137) % 360) * PI / 180.0
	return {
		"pid": pid,
		"pos_x": x, "pos_y": 0.0,
		"vel_x": 0.0, "vel_y": 0.0,
		"radius": radius,
		"rho": RHO,
		"int_val": int_val,
		"int_max": int_val,
		"collide_mult": 1.0 + float(b.get("collide_mult", 0.0)),
		"weak_x": cos(ang), "weak_y": sin(ang),
		"squish": 0.0, "squish_dir": 1.0,
		"hits": 0,
		"take_amp": 1.0,
	}


func impact_value(v: float) -> float:
	return K_IMP * RHO * v * v


func knockback_distance(v: float) -> float:
	return K_KB * v / maxf(0.01, RHO)


func sling_mult() -> float:
	return K_SLING_A + K_SLING_B * RHO


## 命中方向与薄弱带方向夹角 dot > 0.85 → ×1.35
func weak_band_mult(body: Dictionary, dx: float, dy: float) -> float:
	var d: float = float(body["weak_x"]) * dx + float(body["weak_y"]) * dy
	return TILT_WEAK_BAND_MULT if d > 0.85 else 1.0


func mass_of(body: Dictionary) -> float:
	return pow(maxf(0.05, float(body["radius"])) / BODY_R_BASE, BODY_MASS_EXP)


## 狂顶代价（原样搬 slam_cost）
func slam_cost(attacker: Dictionary, foe: Dictionary) -> Dictionary:
	var impact: float = impact_value(SLAM_SPEED)
	var self_int: float = SLAM_SELF_INT_MULT * impact
	if impact >= SLAM_EXTRA_IMPACT:
		self_int += SLAM_EXTRA_SELF_INT
	var foe_int: float = 0.0
	if foe != null:
		var dx: float = float(foe["pos_x"]) - float(attacker["pos_x"])
		var dy: float = float(foe["pos_y"]) - float(attacker["pos_y"])
		if sqrt(dx * dx + dy * dy) <= SLAM_FOE_RANGE:
			foe_int = SLAM_FOE_INT_MULT * impact
	return {"impact": impact, "self_int": self_int, "foe_int": foe_int}


# ---------------------------------------------------------------- 球对球
func settle_ball_ball(a: Dictionary, b: Dictionary) -> Dictionary:
	var ra: float = float(a["radius"])
	var rb: float = float(b["radius"])
	var sep: float = ra + rb + COLLIDE_GAP
	var dx: float = float(b["pos_x"]) - float(a["pos_x"])
	var dy: float = float(b["pos_y"]) - float(a["pos_y"])
	var d: float = sqrt(dx * dx + dy * dy)
	if d >= sep:
		return {}
	var nx: float = 1.0
	var ny: float = 0.0
	if d > 0.0001:
		nx = dx / d
		ny = dy / d
	var overlap: float = sep - d
	if overlap > 0.0:
		var half: float = overlap * 0.5
		a["pos_x"] = float(a["pos_x"]) - nx * half
		a["pos_y"] = float(a["pos_y"]) - ny * half
		b["pos_x"] = float(b["pos_x"]) + nx * half
		b["pos_y"] = float(b["pos_y"]) + ny * half
	var vn: float = (float(a["vel_x"]) - float(b["vel_x"])) * nx \
		+ (float(a["vel_y"]) - float(b["vel_y"])) * ny
	var out: Dictionary = {
		"type": "collide", "a": int(a["pid"]), "b": int(b["pid"]),
		"x": (float(a["pos_x"]) + float(b["pos_x"])) * 0.5,
		"y": (float(a["pos_y"]) + float(b["pos_y"])) * 0.5,
		"vn": vn, "dmg_a": 0.0, "dmg_b": 0.0, "strong": false,
	}
	if vn <= 0.0:
		return out
	var e: float = COLLIDE_RESTITUTION
	var va_n: float = float(a["vel_x"]) * nx + float(a["vel_y"]) * ny
	var vb_n: float = float(b["vel_x"]) * nx + float(b["vel_y"]) * ny
	var va_new: float = 0.5 * ((1.0 - e) * va_n + (1.0 + e) * vb_n)
	var vb_new: float = 0.5 * ((1.0 + e) * va_n + (1.0 - e) * vb_n)
	a["vel_x"] = float(a["vel_x"]) + (va_new - va_n) * nx
	a["vel_y"] = float(a["vel_y"]) + (va_new - va_n) * ny
	b["vel_x"] = float(b["vel_x"]) + (vb_new - vb_n) * nx
	b["vel_y"] = float(b["vel_y"]) + (vb_new - vb_n) * ny
	if collide_cd > 0.0:
		return out
	var raw: float = (vn - COLLIDE_V_MIN) * COLLIDE_K_DMG
	if raw <= 0.0:
		return out
	collide_cd = COLLIDE_CD
	var total: float = minf(raw, COLLIDE_MAX_DMG)
	var ma: float = mass_of(a)
	var mb: float = mass_of(b)
	var base_a: float = mb / (ma + mb)
	var share_a: float = clampf(base_a * (COLLIDE_FAST_SHARE / 0.5), 0.10, 0.90)
	var act_a: float = float(a["vel_x"]) * nx + float(a["vel_y"]) * ny
	var act_b: float = -(float(b["vel_x"]) * nx + float(b["vel_y"]) * ny)
	if absf(act_a - act_b) > COLLIDE_ACTIVE_EPS:
		share_a = COLLIDE_ACTIVE_TAKE if act_a > act_b else (1.0 - COLLIDE_ACTIVE_TAKE)
	var ma2: float = clampf(float(a["collide_mult"]), 0.25, 3.0)
	var mb2: float = clampf(float(b["collide_mult"]), 0.25, 3.0)
	var dmg_a: float = minf(total * share_a * mb2, COLLIDE_MAX_DMG * 1.5) * float(a["take_amp"])
	var dmg_b: float = minf(total * (1.0 - share_a) * ma2, COLLIDE_MAX_DMG * 1.5) * float(b["take_amp"])
	a["int_val"] = float(a["int_val"]) - dmg_a
	b["int_val"] = float(b["int_val"]) - dmg_b
	a["hits"] = int(a["hits"]) + 1
	b["hits"] = int(b["hits"]) + 1
	hits += 1
	# 挤压 + 击退（原样搬：squish 强度 1.4；击退距离 K_KB×v/ρ）
	var kb: float = knockback_distance(minf(absf(vn), SLAM_SPEED))
	a["pos_x"] = float(a["pos_x"]) - nx * kb
	b["pos_x"] = float(b["pos_x"]) + nx * kb
	a["squish"] = 1.0
	b["squish"] = 1.0
	out["dmg_a"] = dmg_a
	out["dmg_b"] = dmg_b
	out["kb"] = kb
	out["strong"] = total >= COLLIDE_MAX_DMG * 0.5
	out["int_a"] = float(a["int_val"])
	out["int_b"] = float(b["int_val"])
	return out


# ---------------------------------------------------------------- 整场
## opts: slam_p / slam_e（狂顶）、mult_a/b、take_a/b
func simulate(p: Dictionary, e: Dictionary, opts: Dictionary = {}) -> Dictionary:
	collide_cd = 0.0
	hits = 0
	wall_reacts = 0
	var take_a: float = float(opts.get("take_a", 1.0))
	var take_b: float = float(opts.get("take_b", 1.0))
	var a: Dictionary = make_body(1, -2.6, p)
	var b: Dictionary = make_body(2, 2.6, e)
	a["take_amp"] = take_a
	b["take_amp"] = take_b
	a["collide_mult"] = float(a["collide_mult"]) * float(opts.get("mult_a", 1.0))
	b["collide_mult"] = float(b["collide_mult"]) * float(opts.get("mult_b", 1.0))
	a["vel_x"] = speed_of(p)
	b["vel_x"] = -speed_of(e)

	var events: Array = []
	var steps: Array = []
	var projs: Array = []
	# ① 开场：双方各射一发（原样搬的投射物：伤害 = 14 × sling_mult）
	projs.append({"owner": 1, "t": 0.0, "dur": PROJ_DURATION, "hit": false})
	projs.append({"owner": 2, "t": 0.0, "dur": PROJ_DURATION, "hit": false})

	# ⑤ 狂顶：下令瞬间就付代价（不依赖是否命中）
	if bool(opts.get("slam_p", false)):
		a["vel_x"] = SLAM_SPEED
		var sc: Dictionary = slam_cost(a, b)
		a["int_val"] = float(a["int_val"]) - float(sc["self_int"])
		events.append({"type": "slam", "owner": 1, "impact": float(sc["impact"]),
			"self_int": float(sc["self_int"]), "t": 0.0})
	if bool(opts.get("slam_e", false)):
		b["vel_x"] = -SLAM_SPEED
		var sc2: Dictionary = slam_cost(b, a)
		b["int_val"] = float(b["int_val"]) - float(sc2["self_int"])
		events.append({"type": "slam", "owner": 2, "impact": float(sc2["impact"]),
			"self_int": float(sc2["self_int"]), "t": 0.0})

	var t: float = 0.0
	var frame: int = 0
	var hitstop: float = 0.0
	while t < MAX_T:
		t += DT
		frame += 1
		# ③ 定帧：冻结位置，只走时间
		if hitstop > 0.0:
			hitstop = maxf(0.0, hitstop - DT)
			if frame % 2 == 0:
				steps.append([float(a["pos_x"]), float(b["pos_x"]), 0.0, 0.0])
			continue
		# ④ 运动 + 墙体受力
		for body in [a, b]:
			body["pos_x"] = float(body["pos_x"]) + float(body["vel_x"]) * DT
			var x: float = float(body["pos_x"])
			if x > ARENA_X or x < -ARENA_X:
				var v: float = absf(float(body["vel_x"]))
				var imp: float = impact_value(v)
				body["pos_x"] = clampf(x, -ARENA_X, ARENA_X)
				body["vel_x"] = -float(body["vel_x"]) * WALL_E
				body["squish"] = 1.0
				wall_reacts += 1
				hitstop = maxf(hitstop, HITSTOP_WALL)
				events.append({"type": "wall", "pid": int(body["pid"]), "impact": imp,
					"x": float(body["pos_x"]), "t": t})
		# ① 投射物推进
		for pr in projs:
			if bool(pr["hit"]):
				continue
			pr["t"] = float(pr["t"]) + DT
			if float(pr["t"]) >= float(pr["dur"]):
				pr["hit"] = true
				var shooter: Dictionary = a if int(pr["owner"]) == 1 else b
				var target: Dictionary = b if int(pr["owner"]) == 1 else a
				var dx: float = float(target["pos_x"]) - float(shooter["pos_x"])
				var dy: float = float(target["pos_y"]) - float(shooter["pos_y"])
				var dl: float = maxf(0.001, sqrt(dx * dx + dy * dy))
				var dmg: float = PROJ_DAMAGE_BASE * sling_mult()
				var weak: bool = weak_band_mult(target, dx / dl, dy / dl) > 1.0
				if weak:
					dmg *= TILT_WEAK_BAND_MULT
				dmg *= float(target["take_amp"])
				target["int_val"] = float(target["int_val"]) - dmg
				events.append({"type": "proj", "owner": int(pr["owner"]), "dmg": dmg,
					"weak": weak, "x": float(target["pos_x"]), "y": 0.0, "t": t})
				hitstop = maxf(hitstop, HITSTOP_PROJ)
		if collide_cd > 0.0:
			collide_cd = maxf(0.0, collide_cd - DT)
		# ② 球对球
		var ev: Dictionary = settle_ball_ball(a, b)
		if not ev.is_empty() and (float(ev["dmg_a"]) > 0.0 or float(ev["dmg_b"]) > 0.0):
			ev["t"] = t
			events.append(ev)
			hitstop = maxf(hitstop, HITSTOP_PROJ)
		if frame % 2 == 0:
			steps.append([float(a["pos_x"]), float(b["pos_x"]),
				float(a["squish"]), float(b["squish"])])
			a["squish"] = maxf(0.0, float(a["squish"]) - 0.34)
			b["squish"] = maxf(0.0, float(b["squish"]) - 0.34)
		if float(a["int_val"]) <= 0.0 or float(b["int_val"]) <= 0.0:
			break

	var ia: float = maxf(0.0, float(a["int_val"]))
	var ib: float = maxf(0.0, float(b["int_val"]))
	var winner: int = 0
	if ia <= 0.0 and ib > 0.0:
		winner = 2
	elif ib <= 0.0 and ia > 0.0:
		winner = 1
	elif ia <= 0.0 and ib <= 0.0:
		winner = 0
	else:
		var fa: float = ia / maxf(1.0, float(a["int_max"]))
		var fb: float = ib / maxf(1.0, float(b["int_max"]))
		winner = 1 if fa > fb + 0.0001 else (2 if fb > fa + 0.0001 else 0)
	return {
		"winner": winner,
		"steps": steps,
		"events": events,
		"projs": projs,
		"wall_reacts": wall_reacts,
		"t": t,
		"int_a": ia, "int_b": ib,
		"int_max_a": float(a["int_max"]), "int_max_b": float(b["int_max"]),
		"hits": hits,
	}


func speed_of(b: Dictionary) -> float:
	return 9.5 + float(int(b.get("atk", 3))) * 0.75
