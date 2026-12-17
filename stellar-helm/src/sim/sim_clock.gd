extends RefCounted
## ============================================================================
## SimClock — 双时钟隔离 [§4.3 / §5.1]
## ----------------------------------------------------------------------------
## 职责
##   一台时钟实例管理两条**互斥**的时间线：
##     · GD 时钟（经营层）：单位 = GD，1 GD = 12 秒真实 [§4.3]
##     · 战斗时钟（战斗层）：单位 = 秒，单场 ≤180s [tech §五]
##   同一帧最多有一条在前进，永不并行。模式切换时不清零对侧时间。
## 数据结构
##   mode / gd_time / gd_accum / combat_time / combat_accum / time_scale
##   + 每帧记账量 gd_delta / combat_delta（供上层读，不重复计算）
## 关键流程
##   tick(dt) → 依 mode 只推进一条 → 记账 → check_invariants()
## 对外接口
##   tick(dt) / enter_combat() / exit_combat() / set_time_scale(v) / is_combat()
##   gd_delta / combat_delta / check_invariants() -> Array[String]（空 = 通过）
## ============================================================================

const P = preload("res://config/params.gd")

enum Mode { GD = 0, COMBAT = 1 }

const EPS: float = 1e-9

var mode: int = Mode.COMBAT
var strict: bool = true          # 测试用 true；运行时视图层置 false（只记账不抛）

# ---- 两条时间线（对外只读语义）----
var gd_time: float = 0.0         # 已度过的游戏日
var combat_time: float = 0.0     # 已度过的战斗秒

# ---- 本帧记账 ----
var gd_delta: float = 0.0
var combat_delta: float = 0.0

# ---- 内部累计器（不变式 3 的对照物）----
var _gd_accum: float = 0.0
var _combat_accum: float = 0.0

# ---- 计数/诊断 ----
## 时间倍率（v8）：只在 GD（战略）层生效，战斗恒 1× —— 90s 的战斗不该被 100× 压成 0.9s
var time_scale: float = P.TIME_SCALE_DEFAULT
var frame_count: int = 0
var violations: Array = []       # 不变式历史（最多留 8 条，防内存膨胀）
var combat_entries: int = 0
var max_combat_sec: float = 0.0

# 每帧三不变式
var inv_mutex_ok: bool = true      # INV-1 本帧最多一条时钟前进
var inv_monotonic_ok: bool = true  # INV-2 时间只增不减、且有限
var inv_book_ok: bool = true       # INV-3 累计时间 == 逐帧 delta 之和

func _init(p_mode: int = Mode.COMBAT, p_strict: bool = true) -> void:
	mode = p_mode
	strict = p_strict

func is_combat() -> bool:
	return mode == Mode.COMBAT

# ---------------------------------------------------------------- 模式切换
func enter_combat() -> void:
	if mode == Mode.COMBAT:
		return
	mode = Mode.COMBAT
	combat_entries += 1
	gd_delta = 0.0                     # 切层当帧不推进任何一条（§2.2 切换期间模拟暂停）
	combat_delta = 0.0

func exit_combat() -> void:
	if mode == Mode.GD:
		return
	if combat_time > max_combat_sec:
		max_combat_sec = combat_time
	mode = Mode.GD
	gd_delta = 0.0
	combat_delta = 0.0

## 时间倍率只在战略层生效 [design-v8-timeline §1]；战斗中调用被拒绝（返回当前实际值）
## 入参非法（NaN/0/负数）一律钳到 TIME_SCALE_MIN：宁可慢，不可停/倒流
func set_time_scale(v: float) -> float:
	if not is_finite(v):
		return time_scale
	if mode == Mode.COMBAT:
		return time_scale
	time_scale = clampf(v, P.TIME_SCALE_MIN, P.TIME_SCALE_MAX)
	return time_scale

func reset_combat_clock() -> void:
	combat_time = 0.0
	_combat_accum = 0.0
	combat_delta = 0.0

# ---------------------------------------------------------------- 主循环
func tick(dt: float) -> void:
	frame_count += 1
	gd_delta = 0.0
	combat_delta = 0.0
	if dt <= 0.0 or not is_finite(dt):
		check_invariants()
		return

	var gd_prev: float = gd_time
	var combat_prev: float = combat_time

	if mode == Mode.COMBAT:
		combat_delta = dt
		combat_time += dt
		_combat_accum += dt
	else:
		# GD 时钟：真实秒 → 年。v8 起 1 年 = 1 秒（GD_SECONDS），再乘玩家选的时间倍率
		var adv: float = dt * (1.0 / P.GD_SECONDS) * time_scale
		gd_delta = adv
		gd_time += adv
		_gd_accum += adv

	# ---- 每帧三不变式 ----
	inv_mutex_ok = (gd_delta == 0.0) or (combat_delta == 0.0)
	inv_monotonic_ok = (
		is_finite(gd_time) and is_finite(combat_time)
		and gd_time >= gd_prev and combat_time >= combat_prev
		and gd_time >= 0.0 and combat_time >= 0.0
	)
	inv_book_ok = (
		abs(gd_time - _gd_accum) <= EPS * max(1.0, abs(gd_time))
		and abs(combat_time - _combat_accum) <= EPS * max(1.0, abs(combat_time))
	)
	check_invariants()

## 返回违规说明数组（空数组 = 三条不变式全过）。strict 模式下顺带记录历史。
func check_invariants() -> Array:
	var bad: Array = []
	if not inv_mutex_ok:
		bad.append("INV-1 双时钟并行：gd_delta=%f combat_delta=%f" % [gd_delta, combat_delta])
	if not inv_monotonic_ok:
		bad.append("INV-2 时钟倒退或非法：gd=%f combat=%f" % [gd_time, combat_time])
	if not inv_book_ok:
		bad.append("INV-3 时间记账不平：gd=%f/%f combat=%f/%f" % [gd_time, _gd_accum, combat_time, _combat_accum])
	if bad.size() > 0:
		for s in bad:
			if violations.size() < 8:
				violations.append({"frame": frame_count, "msg": s})
	return bad

func snapshot() -> Dictionary:
	return {
		"mode": mode, "gd_time": gd_time, "combat_time": combat_time,
		"time_scale": time_scale, "frame": frame_count,
	}
