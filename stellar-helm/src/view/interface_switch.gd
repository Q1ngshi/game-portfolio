extends RefCounted
## ============================================================================
## InterfaceSwitch — 三界面（航行 / 战斗 / 经营）的切换状态机（600ms easeInOutCubic）
## ----------------------------------------------------------------------------
## 职责
##   只管「我在哪个界面、过场走到哪了」。**不销毁任何节点**：三个界面是三个独立
##   Scene 实例，同时挂树，靠 visible / camera.current 开关 [总纲 §2.1]。
##   ⚠️ 严禁 get_tree().change_scene_to_file() —— 它会销毁节点树、丢 sim 状态。
## v5 变更（三界面 + 修正切换 pop）
##   ① 新增 GALAXY 终态与 TO_GALAXY 过渡态（航行界面 = 枢纽视图）
##   ② **画面在过场中点（全黑）才换**，不是等 600ms 走完再换 ——
##      改之前 cover_alpha 在 t=0.6 已回到 0，换画面那一刻遮罩是透明的 ⇒ 硬 pop。
##      现在 swap 落在 t=0.3（cover_alpha=1.0 全黑），视觉是「黑→换→黑退」。
##      为此拆成两个一次性信号：consume_swap()（换画面，中点）/ consume_landed()（过场结束）
##   ③ iface() = 当前**该显示**哪个界面（过渡中按中点自动取起点/终点），
##      game_root 的 _apply_interface 只认它，不再自己判 is_combat。
## 数据结构：state / from_state / t / swap_pending / landed / switch_count / rejected
## 对外接口
##   request / toggle / tick / blend / iface / target_of
##   / is_combat / is_manage / is_galaxy / paused_sim / input_locked / is_transitioning
##   / consume_swap / consume_landed
## ============================================================================

const P = preload("res://config/params.gd")

## 终态编号 = P.IFACE_*（0/2/4），过渡态占奇数位 —— 与 HUD 布局表共用一套编号
const COMBAT: int = 0
const MANAGE: int = 2
const GALAXY: int = 4
const TO_COMBAT: int = 1
const TO_MANAGE: int = 3
const TO_GALAXY: int = 5

var state: int = COMBAT
var from_state: int = COMBAT
var t: float = 0.0
var switch_count: int = 0
var rejected: int = 0
var landed: bool = false        # 过场**走完**（sim 恢复、输入解锁）
var swap_pending: bool = false  # 过**中点**（全黑时换画面，不弹 pop）
## 结算面板未关闭 ⇒ 一切界面请求被拒（唯一解冻方 = 关面板）[v6 §6.2 硬规则 1]
## 由 game_root 每帧从 sim.panel_open 同步过来（**单一真相在 sim，不在这里**）
var panel_locked: bool = false

## 兼容旧调用：new(true) = 起手战斗，new(false) = 起手经营。
## 第三界面用 new(false, true) = 起手航行（v5 正式开局就走这条）。
func _init(start_in_combat: bool = true, start_in_galaxy: bool = false) -> void:
	if start_in_galaxy:
		state = GALAXY
	elif start_in_combat:
		state = COMBAT
	else:
		state = MANAGE
	from_state = state

func is_transitioning() -> bool:
	return state == TO_COMBAT or state == TO_MANAGE or state == TO_GALAXY

## 过场期间不接受输入、取消 [总纲 §2.2]
func input_locked() -> bool:
	return is_transitioning()

## 过场期间模拟暂停 [总纲 §2.2]
func paused_sim() -> bool:
	return is_transitioning()

func is_combat() -> bool:
	return state == COMBAT

func is_manage() -> bool:
	return state == MANAGE

func is_galaxy() -> bool:
	return state == GALAXY

## 过渡态 → 目标终态
static func target_of(s: int) -> int:
	match s:
		TO_COMBAT: return COMBAT
		TO_MANAGE: return MANAGE
		TO_GALAXY: return GALAXY
	return s

## 当前**该显示**的界面：过渡中点之前显示起点，之后显示终点。
## （game_root 用它切 visible/current，HUD 用它选布局；两边不许各判一套）
func iface() -> int:
	if not is_transitioning():
		return state
	if t < P.INTERFACE_SWITCH_SEC * 0.5:
		return from_state
	return target_of(state)

## 过场进度 0..1（0 = 起点，1 = 终点）；game_root 拿它驱动黑场遮罩
func blend() -> float:
	if not is_transitioning():
		return 1.0
	var k: float = t / P.INTERFACE_SWITCH_SEC
	if k < 0.0:
		k = 0.0
	if k > 1.0:
		k = 1.0
	return k

## 遮罩不透明度：0 → 1 → 0 的「先黑后亮」，中点最黑（= 换画面那一刻）
func cover_alpha() -> float:
	if not is_transitioning():
		return 0.0
	var k: float = blend()
	if k < 0.5:
		return k * 2.0
	return (1.0 - k) * 2.0

func request(target: int) -> bool:
	if panel_locked:
		rejected += 1
		return false
	if is_transitioning():
		rejected += 1
		return false
	if target != COMBAT and target != MANAGE and target != GALAXY:
		rejected += 1
		return false
	if target == state:
		rejected += 1
		return false
	from_state = state
	match target:
		COMBAT: state = TO_COMBAT
		MANAGE: state = TO_MANAGE
		_: state = TO_GALAXY
	t = 0.0
	landed = false
	swap_pending = false
	switch_count += 1
	return true

## Tab 语义（v5）= 回上一层：战斗/经营 → 航行；航行 → 经营 L0。
## 经营内部的分层钻取不归这里管（那是 ManagementLayers 的事）。
func toggle() -> bool:
	if is_transitioning():
		rejected += 1
		return false
	match state:
		COMBAT: return request(GALAXY)
		GALAXY: return request(MANAGE)
		_: return request(GALAXY)

func tick(dt: float) -> void:
	landed = false
	swap_pending = false
	if dt <= 0.0 or not is_finite(dt):
		return
	if not is_transitioning():
		return
	var prev_t: float = t
	t += dt
	var half: float = P.INTERFACE_SWITCH_SEC * 0.5
	# 中点：画面在此刻换（遮罩刚好 alpha=1.0 全黑）
	if prev_t < half and t >= half:
		swap_pending = true
	if t >= P.INTERFACE_SWITCH_SEC:
		t = P.INTERFACE_SWITCH_SEC
		state = target_of(state)
		landed = true

func consume_swap() -> bool:
	var v: bool = swap_pending
	swap_pending = false
	return v

func consume_landed() -> bool:
	var v: bool = landed
	landed = false
	return v

static func _ease_in_out_cubic(x: float) -> float:
	if x < 0.5:
		return 4.0 * x * x * x
	var f: float = -2.0 * x + 2.0
	return 1.0 - (f * f * f) / 2.0

func snapshot() -> Dictionary:
	return {"state": state, "from": from_state, "t": t, "blend": blend(),
		"iface": iface(), "paused": paused_sim(), "locked": input_locked()}
