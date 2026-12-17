extends RefCounted
## ============================================================================
## PlanetBody — 权威模拟层的一颗球（纯逻辑，无 Node / 无 Vector2）
## ----------------------------------------------------------------------------
## 职责
##   持有三参数（倾角/自转/密度）、平面位置与速度（**f64 标量**，不用 Vector2）、
##   INT 完整度、球墙弹跳与冲击结算、squish/knock 的**数值**触发（动画在 view 层）。
## 数据结构
##   pos_x pos_y vel_x vel_y : float（f64，世界单位，z 恒 0）
##   tilt_deg spin_period_h rho : float（三参数）
##   int_val / hitstop_t / spin_phase : float
##   squish_seq/dir/strength、hit_seq/dir/amount : 演出信号的数量化（view 比 seq 播放）
## 关键流程
##   tick(dt) → [hitstop 冻结] → 积分 → 速度衰减回 CRUISE → 球墙反弹(产出 wall 事件)
## 对外接口
##   tick / slam / damage / trigger_squish / trigger_knock / hitstop
##   set_tilt / set_spin / set_rho / speed() / impulse() / take_wall_events()
## 确定性
##   全程 f64 标量四则运算 + sqrt，不碰引擎随机数，同输入必同输出 [§3.3]
## ============================================================================

const P = preload("res://config/params.gd")

var pid: int = 0
var display_name: String = "星舵"

# ---------------------------- 三参数（权威） ----------------------------
var tilt_deg: float = P.TILT_INIT
var spin_period_h: float = P.SPIN_INIT_H
var rho: float = P.RHO_INIT

# ---------------------------- 运动（f64 标量） ----------------------------
var pos_x: float = 0.0
var pos_y: float = 0.0
var vel_x: float = 0.0
var vel_y: float = 0.0
var radius: float = P.R
var collide_mult: float = 1.0   # v151：碰撞伤害倍率（构造/体积决定）

# 可行域半宽/半高：墙内壁 − 间隙 − 半径 → 球面永远距墙内壁 ≥ GAP_BALL
var limit_x: float = P.WALL_HX - P.GAP_BALL - P.R
var limit_y: float = P.WALL_HY - P.GAP_BALL - P.R

# ---------------------------- 状态量 ----------------------------
var int_val: float = P.INT_INIT
var defeated: bool = false
var hitstop_t: float = 0.0
var spin_phase: float = 0.0
## v4.2：经营界面手动拖球，自转相位不再自动推进（战斗界面仍开）
var auto_spin: bool = true

# 演出信号（只存数值；view 层按 seq 变化播放动画，视觉零改动）
var squish_seq: int = 0
var squish_dir_x: float = 0.0
var squish_dir_y: float = 0.0
var squish_strength: float = 1.0
var hit_seq: int = 0
var hit_dir_x: float = 0.0
var hit_dir_y: float = 0.0
var hit_amount: float = 0.0

# ---------------------------- 统计 ----------------------------
var wall_hits: int = 0
var last_impact_speed: float = 0.0
var last_impulse: float = 0.0
var damage_taken: float = 0.0
var _wall_events: Array = []

func _init(p_pid: int = 0) -> void:
	pid = p_pid

func setup(p_name: String, sx: float, sy: float, vx: float, vy: float) -> void:
	display_name = p_name
	pos_x = sx
	pos_y = sy
	vel_x = vx
	vel_y = vy

# ============================ 三参数 ============================
## 倾角 0–90° [§2.3]
func set_tilt(deg: float) -> void:
	tilt_deg = _clamp_f(deg, P.TILT_MIN, P.TILT_MAX)

## 自转 4–96h [§2.3]
func set_spin(hours: float) -> void:
	spin_period_h = _clamp_f(hours, P.SPIN_MIN_H, P.SPIN_MAX_H)

## 密度 0.60–2.40 [§2.3]（白模「弹力」= 同一根轴的反向表达，改名不改逻辑）
func set_rho(value: float) -> void:
	rho = _clamp_f(value, P.RHO_MIN, P.RHO_MAX)

## 弹力 = 1.20 − 0.40ρ，clamp 到白模 0.3–0.95。ρ=1.00 → 0.80 [白模 / 总纲 §2.3 注]
func bounce_factor() -> float:
	var b: float = P.RHO_BOUNCE_A - P.RHO_BOUNCE_B * rho
	return _clamp_f(b, P.RHO_BOUNCE_MIN, P.RHO_BOUNCE_MAX)

## ---------- 密度五轴（数值档 §2.1 六条公式，逐条对应）----------
## 惯性系数 INERTIA = 0.55 + 0.45ρ
func inertia() -> float:
	return P.INERTIA_A + P.INERTIA_B * rho

## 停止时间 T_STOP = 2.29 × INERTIA（SLAM 32 → CRUISE 3）[数值档 §2.1]
func stop_time_s() -> float:
	return P.T_STOP_K * inertia()

## 由 T_STOP 反解的衰减率/秒（取代白模 SPEED_DECAY=14）
func decay_rate() -> float:
	var t: float = stop_time_s()
	if t < 0.01:
		t = 0.01
	return (P.SLAM_SPEED - P.CRUISE) / t

## 启动时间 T_START = 0.60 × INERTIA（静止→CRUISE）[数值档 §2.1]
func start_time_s() -> float:
	return P.T_START_K * inertia()

## 自转滑块到位耗时 SPIN_RAMP = 30 × INERTIA（GD）[数值档 §2.1]
func spin_ramp_gd() -> float:
	return P.SPIN_RAMP_K * inertia()

## 冲击「门槛量纲」= ρ·v²：与 WALL_IMPACT_MIN(45) 同量纲 [总纲 §2.4]
func impulse_of(v: float) -> float:
	return rho * v * v

## 冲击「读数」IMPACT = K_IMP × ρ × v²（狂顶自伤/敌伤用它）[数值档 §2.1]
func impact_value(v: float) -> float:
	return P.K_IMP * rho * v * v

## 被击退距离 KNOCKBACK_U = K_KB × v / ρ（世界单位）[数值档 §2.1]
func knockback_distance(v: float) -> float:
	var r: float = rho
	if r < 0.01:
		r = 0.01
	return P.K_KB * v / r

## 采掘倍率 MINING_MULT = 0.85 + 0.15ρ [数值档 §2.1]
func mining_mult() -> float:
	return P.MINING_A + P.MINING_B * rho

## 建造时间倍率 BUILD_MULT = 0.75 + 0.25ρ（>1 = 更慢）[数值档 §2.1]
func build_mult() -> float:
	return P.BUILD_MULT_A + P.BUILD_MULT_B * rho

## 建造时间倍率 × 自转修正 BUILD_TIME_SPIN = 1 + 0.05×(24/h − 1) [数值档 §3.1]
func build_time_spin_mult() -> float:
	var h: float = spin_period_h
	if h < 0.1:
		h = 0.1
	return 1.0 + P.BUILD_TIME_SPIN_K * (P.BUILD_TIME_SPIN_REF_H / h - 1.0)

## 引力弹弓伤害系数 K_SLING = 0.80 + 0.20ρ [数值档 §2.1]
func sling_mult() -> float:
	return P.K_SLING_A + P.K_SLING_B * rho

## 自身被撞伤害倍率 HIT_TAKEN_M = 1/ρ [数值档 §2.1]
func hit_taken_mult() -> float:
	var r: float = rho
	if r < 0.01:
		r = 0.01
	return 1.0 / r

## 薄弱带法线与给定方向的点积（**全仓唯一算角度的地方**：weak_band_mult / weak_band_sin 都只调它）
## 法线 = (sin tilt, cos tilt)，tilt 为轴倾角 [§2.3]
func weak_band_dot(dir_x: float, dir_y: float) -> float:
	var rad: float = tilt_deg * PI / 180.0
	var nx: float = sin(rad)
	var ny: float = cos(rad)
	return _clamp_f(dir_x * nx + dir_y * ny, -1.0, 1.0)

## 薄弱带朝向与给定方向的夹角正弦 = √(1 − dot²)（0 = 正对薄弱带，1 = 完全侧对）
## 地表轰炸的伤害式 8×(1+0.4·sinθ) 只用这一个出口，不许在 sim/view 别处重算角度 [v6 §2.1]
func weak_band_sin(dir_x: float, dir_y: float) -> float:
	var dot: float = weak_band_dot(dir_x, dir_y)
	return sqrt(max(0.0, 1.0 - dot * dot))

## 薄弱带命中伤害倍率 [§2.3]：简化判据 = 命中方向与倾角法线的夹角
func weak_band_mult(hit_dir_x: float, hit_dir_y: float) -> float:
	if weak_band_dot(hit_dir_x, hit_dir_y) > 0.85:
		return P.TILT_WEAK_BAND_MULT
	return 1.0

# ============================ 运动 ============================
func speed() -> float:
	return sqrt(vel_x * vel_x + vel_y * vel_y)

func set_velocity_magnitude(dir_x: float, dir_y: float, mag: float) -> void:
	var dlen: float = sqrt(dir_x * dir_x + dir_y * dir_y)
	if dlen < 1e-9:
		dir_x = 1.0
		dir_y = 0.0
		dlen = 1.0
	vel_x = dir_x / dlen * mag
	vel_y = dir_y / dlen * mag

## 狂顶边界：把球以 SLAM_SPEED 砸向指定方向 [§5.1]
func slam(dir_x: float, dir_y: float) -> void:
	set_velocity_magnitude(dir_x, dir_y, P.SLAM_SPEED)
	hitstop_t = 0.0

## 离哪面墙最近：返回 [side_name, dir_x, dir_y, distance]
func nearest_wall() -> Array:
	var dr: float = limit_x - pos_x
	var dl: float = pos_x + limit_x
	var dt: float = limit_y - pos_y
	var db: float = pos_y + limit_y
	var best: String = "right"
	var bd: float = dr
	var bx: float = 1.0
	var by: float = 0.0
	if dl < bd:
		bd = dl; best = "left"; bx = -1.0; by = 0.0
	if dt < bd:
		bd = dt; best = "top"; bx = 0.0; by = 1.0
	if db < bd:
		bd = db; best = "bottom"; bx = 0.0; by = -1.0
	return [best, bx, by, bd]

func tick(dt: float) -> void:
	if dt <= 0.0 or not is_finite(dt):
		return
	# 定帧（hitstop）：冻结期间不推进位置，白模手感保留
	if hitstop_t > 0.0:
		hitstop_t -= dt
		if hitstop_t < 0.0:
			hitstop_t = 0.0
		return

	# 1) 积分
	pos_x += vel_x * dt
	pos_y += vel_y * dt

	# 2) 衰减回巡航：T_STOP = 2.29×INERTIA（ρ 越大停得越慢）[数值档 §2.1]
	var sp: float = speed()
	if sp > P.CRUISE:
		var ns: float = sp - decay_rate() * dt
		if ns < P.CRUISE:
			ns = P.CRUISE
		set_velocity_magnitude(vel_x, vel_y, ns)
	elif sp < P.SPEED_FLOOR:
		if sp > 0.001:
			set_velocity_magnitude(vel_x, vel_y, P.SPEED_FLOOR)
		else:
			vel_x = P.SPEED_FLOOR
			vel_y = 0.0

	# 3) 球墙反弹（把事件留给上层结算）
	_reflect()

	# 4) 自转相位 [§4.1]
	# ⚠️ v4.2：经营界面改为**手动拖拽转球**（不自动自转），所以这里只在 auto_spin 为真时推进；
	#    手动拖拽的角度由 view 层累加后写入 spin_phase（view 只写"演出相位"，不写权威经济状态）。
	if auto_spin:
		var period: float = spin_period_h
		if period < 0.1:
			period = 0.1
		var omega: float = P.SPIN_BASE_OMEGA * (24.0 / period)
		spin_phase += omega * dt

## v10 本体成长：半径由 sim 按「环段数」推出来。改半径必须同步重算可行域，
## 并把当前位置夹回去 —— 否则变大那一刻球会嵌在墙里，下一帧被弹出来，看着像穿模。
func set_radius(r: float) -> void:
	radius = clampf(r, P.BODY_R_BASE, P.BODY_R_MAX)
	limit_x = P.WALL_HX - P.GAP_BALL - radius
	limit_y = P.WALL_HY - P.GAP_BALL - radius
	pos_x = clampf(pos_x, -limit_x, limit_x)
	pos_y = clampf(pos_y, -limit_y, limit_y)

## 球墙反弹：位置夹紧到 limit，法向速度 ×弹力 反向，产出 wall 事件
func _reflect() -> void:
	if pos_x > limit_x:
		_wall_hit("right", pos_x - limit_x, -1.0, 0.0)
		pos_x = limit_x
		vel_x = -abs(vel_x) * bounce_factor()
	elif pos_x < -limit_x:
		_wall_hit("left", -limit_x - pos_x, 1.0, 0.0)
		pos_x = -limit_x
		vel_x = abs(vel_x) * bounce_factor()

	if pos_y > limit_y:
		_wall_hit("top", pos_y - limit_y, 0.0, -1.0)
		pos_y = limit_y
		vel_y = -abs(vel_y) * bounce_factor()
	elif pos_y < -limit_y:
		_wall_hit("bottom", -limit_y - pos_y, 0.0, 1.0)
		pos_y = -limit_y
		vel_y = abs(vel_y) * bounce_factor()

func _wall_hit(side: String, depth: float, dir_x: float, dir_y: float) -> void:
	# 法向速度：撞哪面墙取哪个分量（白模口径，保视觉不变）
	var spd: float = 0.0
	if side == "right" or side == "left":
		spd = abs(vel_x)
	else:
		spd = abs(vel_y)
	var gate: float = impulse_of(spd)          # 门槛量纲 ρv²
	var impact: float = impact_value(spd)      # 读数 K_IMP×ρv² [数值档 §2.1]
	wall_hits += 1
	last_impact_speed = spd
	last_impulse = gate
	_wall_events.append({
		"side": side, "speed": spd, "impulse": gate, "impact": impact,
		"dir_x": dir_x, "dir_y": dir_y, "depth": depth,
		"react": gate >= P.WALL_IMPACT_MIN,      # 门槛 45 [总纲 §2.4]
		"actor": pid,
	})

## 取走并清空本帧 wall 事件（view / 结算层消费）
func take_wall_events() -> Array:
	var out: Array = _wall_events
	_wall_events = []
	return out

func pending_wall_count() -> int:
	return _wall_events.size()

# ============================ INT ============================
func damage(amount: float) -> float:
	if amount <= 0.0 or not is_finite(amount):
		return int_val
	damage_taken += amount
	int_val -= amount
	if int_val <= 0.0:
		int_val = 0.0
		defeated = true
	return int_val

func heal(amount: float) -> float:
	if amount <= 0.0:
		return int_val
	int_val += amount
	if int_val > P.INT_MAX:
		int_val = P.INT_MAX
	return int_val

## 战败保底：INT 落到 15，不归零 [§5.1 / tech §五 INT_FLOOR_ON_DEFEAT]
func apply_defeat_floor() -> void:
	if defeated and int_val < P.INT_FLOOR_ON_DEFEAT:
		int_val = P.INT_FLOOR_ON_DEFEAT

func int_ratio() -> float:
	var r: float = int_val / P.INT_MAX
	return _clamp_f(r, 0.0, 1.0)

# ============================ 演出信号 ============================
## 挤压：view 层据此播 squish 动画（含方向 → 主轴判定）
func trigger_squish(dir_x: float, dir_y: float, strength: float) -> void:
	squish_seq += 1
	squish_dir_x = dir_x
	squish_dir_y = dir_y
	squish_strength = strength

## 击退：view 层据此播位移 tween
func trigger_knock(dir_x: float, dir_y: float, amount: float) -> void:
	hit_seq += 1
	hit_dir_x = dir_x
	hit_dir_y = dir_y
	hit_amount = amount

func hitstop(sec: float) -> void:
	if sec > hitstop_t:
		hitstop_t = sec

# ============================ 快照 ============================
func snapshot() -> Dictionary:
	return {
		"pid": pid, "pos_x": pos_x, "pos_y": pos_y, "vel_x": vel_x, "vel_y": vel_y,
		"tilt": tilt_deg, "spin_h": spin_period_h, "rho": rho,
		"int": int_val, "defeated": defeated, "phase": spin_phase,
	}

func is_sane() -> bool:
	return (
		is_finite(pos_x) and is_finite(pos_y)
		and is_finite(vel_x) and is_finite(vel_y)
		and is_finite(int_val) and is_finite(spin_phase)
		and abs(pos_x) <= limit_x + 1e-6 and abs(pos_y) <= limit_y + 1e-6
	)

# ---- 小工具：clamp 返回 Variant，必须显式接 float（Godot 4.7 坑 #1）----
static func _clamp_f(v: float, lo: float, hi: float) -> float:
	if hi < lo:
		var t: float = lo
		lo = hi
		hi = t
	if v < lo:
		return lo
	if v > hi:
		return hi
	return v
