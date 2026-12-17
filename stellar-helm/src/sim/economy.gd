extends RefCounted
## ============================================================================
## Economy — 4 资源 + 8 建造位 + 施工队列（纯逻辑，无 Node）
## ----------------------------------------------------------------------------
## 职责
##   资源：金属 M / 能量 E(cap 300) / 人口 P / 同位素 I / 研究点 RP [数值档 §3.1]
##   建造位：8 个插槽，可挂 矿塔/电厂/护盾/轨道环段，L1+3 次升级 = L4 [数值档 §3.2]
##   施工：**一次只能施工一个位**，建造/升级都占用 GD（时间才是真瓶颈 [数值档 §3.3]）
##   硬约束：资源永不为负；E 永不超 cap 300
## 关键流程
##   queue_build / queue_upgrade → 先全量扣费（原子） → 进队列 → tick_gd 推进 → 完工生效
##   tick_gd → 施工推进 → 已建成位产出（受 ρ 的 MINING_MULT 与停产影响）→ 人口/RP 自然增长
## 对外接口
##   can_build / queue_build / can_upgrade / queue_upgrade / tick_gd / progress
##   build_cost / upgrade_cost / build_time / slot_output / shield_reduction / check_invariants
## 数值全部引自 docs/design-v4-mvs-tuning.md §3（下称「数值档」），零占位
## ============================================================================

const P = preload("res://config/params.gd")

# ---- 资源 ----
var metal: float = P.INIT_METAL
var energy: float = P.INIT_ENERGY
var pop: float = P.INIT_POP
var isotope: float = P.INIT_ISOTOPE
var rp: float = 0.0
## EP（领悟点，v256）：科技树长线货币，和 RP 分账（RP 打出来，EP 探出来）
var ep: float = 0.0
## 建造加速（v14 合金）：build_time/upgrade_time 除以它；sim 在领悟/开局时同步
var build_speed: float = 1.0
## v168：人口增长率倍率（没有人之前 = 0，有了人才开始涨）
var pop_growth_mult: float = 0.0
## 魔法点（v27）：只由魔法向建筑产出，用来点魔法侧的树格
var mp: float = 0.0
## SM（meta 货币）：**只记账不消费**。无产出口、无兑换率 —— 唯一来源是战斗战利品（SM = Tier）。
## 双碎结局故意不给 SM：它是唯一跨局货币，不能靠自杀换 [v6 §3.3 / §4.1 E5]
var sm: float = 0.0

# ---- 建造位：10 个 {layer, kind, level, hp, remaining_gd, total_gd, stopped_gd} ----
var slots: Array = []
# ---- 施工队列（同一时刻最多 1 个）----
var job: Dictionary = {}
var jobs_started: int = 0

var built_count: int = 0
var destroyed_count: int = 0
var total_mined_m: float = 0.0
var total_produced_e: float = 0.0

func _init() -> void:
	for i in range(P.SLOT_COUNT):
		slots.append({
			"layer": int(P.SLOT_LAYER[i]), "kind": P.B_NONE, "level": 0, "spec": 0, "hp": P.SLOT_HP_MAX,
			"remaining_gd": 0.0, "total_gd": 0.0, "stopped_gd": 0.0,
		})

## 本层允许建的类型（类型锁层）[design-v4-layers §1.2]
func layer_of(index: int) -> int:
	if index < 0 or index >= slots.size():
		return -1
	return int(slots[index]["layer"])

func layer_allows(index: int, kind: int) -> bool:
	var l: int = layer_of(index)
	if l < 0 or l >= P.LAYER_BUILDING.size():
		return false
	if l < 0 or l >= P.LAYER_BUILDINGS.size():
		return false
	return (P.LAYER_BUILDINGS[l] as Array).has(kind)

func slots_in_layer(l: int) -> int:
	var n: int = 0
	for i in range(slots.size()):
		if int(slots[i]["layer"]) == l:
			n += 1
	return n

# ============================ 资源出入（非负 + cap）============================
static func _floor0(v: float) -> float:
	if not is_finite(v):
		return 0.0
	if v < 0.0:
		return 0.0
	return v

static func _cf(d: Dictionary, key: String) -> float:
	if not d.has(key):
		return 0.0
	return float(d[key])

func add_metal(v: float) -> float:
	if v > 0.0 and is_finite(v):
		metal += v
	metal = _floor0(metal)
	return metal

## E 上限 = 300 + 50 × 已建成护盾数（护盾兼供 E_CAP）[design-v4-layers §2.6]
func energy_cap() -> float:
	return P.ENERGY_CAP + P.SHIELD_ENERGY_CAP_BONUS * float(built_count_kind(P.B_SHIELD))

func add_energy(v: float) -> float:
	if v > 0.0 and is_finite(v):
		energy += v
	var cap: float = energy_cap()
	if energy > cap:                # 溢出丢弃 [数值档 §3.1]
		energy = cap
	energy = _floor0(energy)
	return energy

func add_pop(v: float) -> float:
	if v > 0.0 and is_finite(v):
		pop += v
	pop = _floor0(pop)
	return pop

func add_isotope(v: float) -> float:
	if v > 0.0 and is_finite(v):
		isotope += v
	isotope = _floor0(isotope)
	return isotope

func add_rp(v: float) -> float:
	if v > 0.0 and is_finite(v):
		rp += v
	if rp < 0.0:
		rp = 0.0
	return rp

## SM 入账（战利品三通道之一，关面板那一帧才调）[v6 §4.1]
## EP 入账：只收正的有限值，封底 0（和 add_rp 的写法保持一致）
func add_ep(v: float) -> float:
	if v > 0.0 and is_finite(v):
		ep += v
	if ep < 0.0:
		ep = 0.0
	return ep


## 花 EP：不够就返回 false 且不动账（科技树买节点用）
func spend_ep(v: float) -> bool:
	if v < 0.0 or not is_finite(v):
		return false
	if ep + 1e-9 < v:
		return false
	ep -= v
	return true


func can_afford_ep(v: float) -> bool:
	return ep + 1e-9 >= v


func add_sm(v: float) -> float:
	if v > 0.0 and is_finite(v):
		sm += v
	if sm < 0.0:
		sm = 0.0
	return sm

func can_afford(cost: Dictionary) -> bool:
	if metal < _cf(cost, "m"):
		return false
	if energy < _cf(cost, "e"):
		return false
	if isotope < _cf(cost, "i"):
		return false
	if pop < _cf(cost, "p"):
		return false
	return true

## 全量扣费：付不起就一分不扣（保证资源不为负）
func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	metal = _floor0(metal - _cf(cost, "m"))
	energy = _floor0(energy - _cf(cost, "e"))
	isotope = _floor0(isotope - _cf(cost, "i"))
	pop = _floor0(pop - _cf(cost, "p"))
	return true

func missing_reason(cost: Dictionary) -> String:
	var dm: float = _cf(cost, "m") - metal
	var de: float = _cf(cost, "e") - energy
	var di: float = _cf(cost, "i") - isotope
	if dm > 0.0:
		return "金属不足（需 %d，现 %d）" % [int(_cf(cost, "m")), int(metal)]
	if de > 0.0:
		return "能量不足（需 %d，现 %d）" % [int(_cf(cost, "e")), int(energy)]
	if di > 0.0:
		return "同位素不足（需 %d，现 %d）" % [int(_cf(cost, "i")), int(isotope)]
	return ""

# ============================ 成本 / 时间 ============================
func kind_name(kind: int) -> String:
	if not P.BUILDINGS.has(kind):
		return "空"
	return String(P.BUILDINGS[kind]["name"])

func build_cost(kind: int) -> Dictionary:
	var c: Dictionary = {"m": 0.0, "e": 0.0, "i": 0.0, "p": 0.0}
	if not P.BUILDINGS.has(kind):
		return c
	var b: Dictionary = P.BUILDINGS[kind]
	c["m"] = _cf(b, "m")
	c["e"] = _cf(b, "e")
	c["i"] = _cf(b, "i")
	return c

## 升级成本 = 基础 × cost_mult^当前级 [数值档 §3.2]
## 矿塔：L1→L2 = 70×1.6 = 112；L2→L3 = 70×2.56 = 179；L3→L4 = 70×4.096 = 287
func upgrade_cost(index: int) -> Dictionary:
	var c: Dictionary = {"m": 0.0, "e": 0.0, "i": 0.0, "p": 0.0}
	if index < 0 or index >= slots.size():
		return c
	var s: Dictionary = slots[index]
	var kind: int = int(s["kind"])
	if kind == P.B_NONE:
		return c
	var b: Dictionary = P.BUILDINGS[kind]
	var lv: int = int(s["level"])
	var mult: float = pow(_cf(b, "cost_mult"), float(lv))
	c["m"] = _cf(b, "m") * mult
	c["e"] = _cf(b, "e") * mult
	c["i"] = _cf(b, "i") * mult
	return c

## 建造时间 = 基础 GD × BUILD_MULT(ρ) × BUILD_TIME_SPIN(h)
## ⚠️ **作用域收窄**：倍率只压 L2 电厂 / L3 矿塔（地壳内，受密度与自转影响）；
##    L0 环段 / L1 护盾是轨道预制件，固定 8 GD，不吃 ρ、不吃 SPIN [design-v4-layers §2.2]
func build_time(kind: int, rho: float, h: float) -> float:
	if not P.BUILDINGS.has(kind):
		return 0.0
	var base: float = _cf(P.BUILDINGS[kind], "gd")
	var t: float = base
	var in_crust: bool = (kind == P.B_MINE or kind == P.B_POWER)
	if in_crust:
		var bm: float = P.BUILD_MULT_A + P.BUILD_MULT_B * rho
		var hh: float = h
		if hh < 0.1:
			hh = 0.1
		var sm: float = 1.0 + P.BUILD_TIME_SPIN_K * (P.BUILD_TIME_SPIN_REF_H / hh - 1.0)
		t = base * bm * sm
	# 合金（build_speed）：整条建造线加速；下限 0.1 防除零
	return t / maxf(0.1, build_speed)

## 升级耗时 = 该类型建造时间 ×0.6 [数值档 §3.2]
func upgrade_time(kind: int, rho: float, h: float) -> float:
	return build_time(kind, rho, h) * P.UPGRADE_TIME_MULT

# ============================ 建造 / 升级（带队列）============================
func is_busy() -> bool:
	return not job.is_empty()

func job_progress() -> float:
	if job.is_empty():
		return 0.0
	var total: float = float(job["total"])
	if total <= 0.0:
		return 1.0
	var left: float = float(job["remaining"])
	return 1.0 - left / total

func job_name() -> String:
	if job.is_empty():
		return ""
	var idx: int = int(job["index"])
	if bool(job["upgrading"]):
		return "位%d 升级 %s" % [idx + 1, kind_name(int(job["kind"]))]
	return "位%d 建造 %s" % [idx + 1, kind_name(int(job["kind"]))]

## 能否在此位建该类型（给 UI 禁用 + 原因）
func can_build(index: int, kind: int) -> Dictionary:
	if index < 0 or index >= slots.size():
		return {"ok": false, "reason": "位号越界"}
	if not P.BUILDINGS.has(kind):
		return {"ok": false, "reason": "未知类型"}
	if is_busy():
		return {"ok": false, "reason": "施工队列忙（剩 %.1f GD）" % float(job["remaining"])}
	var s: Dictionary = slots[index]
	if int(s["kind"]) != P.B_NONE:
		return {"ok": false, "reason": "位%d 已占用" % (index + 1)}
	# 类型锁层：环段只能进 L0，护盾只能进 L1，电厂只能进 L2，矿塔只能进 L3 [§1.2]
	if not layer_allows(index, kind):
		return {"ok": false, "reason": "位%d 属 %s，只能建%s" % [index + 1,
			String(P.MGMT_LAYER_NAMES[int(s["layer"])]), kind_name(int(P.LAYER_BUILDING[int(s["layer"])]))]}
	var same: int = count_kind(kind)
	if same >= P.TYPE_LIMIT:
		return {"ok": false, "reason": "%s 已达上限 %d 座" % [kind_name(kind), P.TYPE_LIMIT]}
	var cost: Dictionary = build_cost(kind)
	if not can_afford(cost):
		return {"ok": false, "reason": missing_reason(cost)}
	return {"ok": true, "reason": ""}

func queue_build(index: int, kind: int, rho: float, h: float) -> Dictionary:
	var v: Dictionary = can_build(index, kind)
	if not bool(v["ok"]):
		return v
	var cost: Dictionary = build_cost(kind)
	# v136：废墟上重建要先清理，多花金属
	if bool(slots[index].get("scar", false)):
		cost["m"] = float(cost["m"]) + P.SCAR_REBUILD_METAL
	if not can_afford(cost):
		return {"ok": false, "reason": "清理废墟要额外 %d 金属（共 %d）" % [
			int(P.SCAR_REBUILD_METAL), int(cost["m"])]}
	spend(cost)
	var t: float = build_time(kind, rho, h)
	var s: Dictionary = slots[index]
	s["kind"] = kind
	s["level"] = 0                     # 施工中：level 0，完工置 1
	s["total_gd"] = t
	s["remaining_gd"] = t
	s["hp"] = P.SLOT_HP_MAX
	s["scar"] = false          # 清理完就没了
	slots[index] = s
	job = {"index": index, "kind": kind, "upgrading": false, "from_level": 0,
		"remaining": t, "total": t}
	jobs_started += 1
	return {"ok": true, "reason": ""}

func can_upgrade(index: int) -> Dictionary:
	if index < 0 or index >= slots.size():
		return {"ok": false, "reason": "位号越界"}
	if is_busy():
		return {"ok": false, "reason": "施工队列忙（剩 %.1f GD）" % float(job["remaining"])}
	var s: Dictionary = slots[index]
	var kind: int = int(s["kind"])
	if kind == P.B_NONE:
		return {"ok": false, "reason": "位%d 是空的" % (index + 1)}
	if float(s["remaining_gd"]) > 0.0:
		return {"ok": false, "reason": "位%d 仍在施工" % (index + 1)}
	var lv: int = int(s["level"])
	if lv >= P.SLOT_LEVEL_MAX:
		return {"ok": false, "reason": "已满级 L%d" % P.SLOT_LEVEL_MAX}
	var cost: Dictionary = upgrade_cost(index)
	if not can_afford(cost):
		return {"ok": false, "reason": missing_reason(cost)}
	return {"ok": true, "reason": ""}

func queue_upgrade(index: int, rho: float, h: float) -> Dictionary:
	var v: Dictionary = can_upgrade(index)
	if not bool(v["ok"]):
		return v
	var s: Dictionary = slots[index]
	var kind: int = int(s["kind"])
	var lv: int = int(s["level"])
	spend(upgrade_cost(index))
	var t: float = upgrade_time(kind, rho, h)
	s["total_gd"] = t
	s["remaining_gd"] = t
	slots[index] = s
	job = {"index": index, "kind": kind, "upgrading": true, "from_level": lv,
		"remaining": t, "total": t}
	jobs_started += 1
	return {"ok": true, "reason": ""}

## 地表轰炸：毁 1 个已建位 [数值档 §5.1]
func destroy_slot(index: int) -> bool:
	if index < 0 or index >= slots.size():
		return false
	var s: Dictionary = slots[index]
	if int(s["kind"]) == P.B_NONE:
		return false
	s["kind"] = P.B_NONE
	s["level"] = 0
	s["remaining_gd"] = 0.0
	s["total_gd"] = 0.0
	s["stopped_gd"] = 0.0
	s["hp"] = P.SLOT_HP_MAX
	s["scar"] = true          # v136：留下废墟痕迹
	slots[index] = s
	built_count -= 1
	destroyed_count += 1
	if energy > energy_cap():          # 护盾被毁 ⇒ E_CAP 回落，溢出截断
		energy = energy_cap()
	if not job.is_empty() and int(job["index"]) == index:
		job = {}
	return true

func destroy_lowest_slot() -> int:
	for i in range(slots.size()):
		if int(slots[i]["kind"]) != P.B_NONE:
			destroy_slot(i)
			return i
	return -1

## 轰炸反噬：自身 1 个随机位停产 6 GD [数值档 §5.1]
func stop_random_slot(gd: float, pick: int = 0) -> int:
	var built: Array = []
	for i in range(slots.size()):
		var s: Dictionary = slots[i]
		if int(s["kind"]) != P.B_NONE and float(s["remaining_gd"]) <= 0.0:
			built.append(i)
	if built.is_empty():
		return -1
	var at: int = pick % built.size()
	var idx: int = int(built[at])
	var s: Dictionary = slots[idx]
	s["stopped_gd"] = float(s["stopped_gd"]) + gd
	slots[idx] = s
	return idx

# ============================ 产出 ============================
func count_kind(kind: int) -> int:
	var n: int = 0
	for i in range(slots.size()):
		if int(slots[i]["kind"]) == kind:
			n += 1
	return n

func built_count_kind(kind: int) -> int:
	var n: int = 0
	for i in range(slots.size()):
		var s: Dictionary = slots[i]
		if int(s["kind"]) == kind and float(s["remaining_gd"]) <= 0.0:
			n += 1
	return n

## 已建成的**环段总数**：由下方的 `ring_segments()` 统一提供（v10 球本体成长读它）
func empty_slot_count() -> int:
	var n: int = 0
	for i in range(slots.size()):
		if int(slots[i]["kind"]) == P.B_NONE:
			n += 1
	return n

## 单座产出（L1 基准推进到指定级）[数值档 §3.2]
## 矿塔 5.0 → ×1.40 复利并乘 MINING_MULT(ρ)；电厂 6.0 → ×1.40；护盾 12% → ×1.40；环段每级 +1 段
func slot_output(kind: int, level: int, rho: float) -> float:
	if level <= 0 or not P.BUILDINGS.has(kind):
		return 0.0
	var b: Dictionary = P.BUILDINGS[kind]
	var base: float = _cf(b, "out")
	var om: float = _cf(b, "out_mult")
	var cur: float = base
	var k: int = 1
	while k < level:
		if bool(b["out_linear"]):
			cur += base
		else:
			cur = cur * om
		k += 1
	if String(b["res"]) == "m":
		cur = cur * (P.MINING_A + P.MINING_B * rho)   # MINING_MULT [数值档 §2.1]
	return cur

## 全档护盾减伤（可加性叠加，含 M6 总上限 45%）[数值档 §3.2]
func shield_reduction() -> float:
	var total: float = 0.0
	for i in range(slots.size()):
		var s: Dictionary = slots[i]
		if int(s["kind"]) == P.B_SHIELD and float(s["remaining_gd"]) <= 0.0:
			total += slot_output(P.B_SHIELD, int(s["level"]), 1.0)
	if total > P.SHIELD_CAP:
		total = P.SHIELD_CAP
	return total

func ring_segments() -> int:
	var n: int = 0
	for i in range(slots.size()):
		var s: Dictionary = slots[i]
		if int(s["kind"]) == P.B_RING and float(s["remaining_gd"]) <= 0.0:
			n += int(slot_output(P.B_RING, int(s["level"]), 1.0))
	return n

func metal_rate(rho: float) -> float:
	var r: float = 0.0
	for i in range(slots.size()):
		var s: Dictionary = slots[i]
		if int(s["kind"]) == P.B_MINE and float(s["remaining_gd"]) <= 0.0 and float(s["stopped_gd"]) <= 0.0:
			r += slot_output(P.B_MINE, int(s["level"]), rho)
	return r

func energy_rate() -> float:
	var r: float = 0.0
	for i in range(slots.size()):
		var s: Dictionary = slots[i]
		if int(s["kind"]) == P.B_POWER and float(s["remaining_gd"]) <= 0.0 and float(s["stopped_gd"]) <= 0.0:
			r += slot_output(P.B_POWER, int(s["level"]), 1.0)
	return r

# ============================ 主 tick（GD 步）============================
func tick_gd(dt_gd: float, rho: float, h: float) -> void:
	if dt_gd <= 0.0 or not is_finite(dt_gd):
		return
	# 0) 本步**开始时**已建成且未停产的位（本步内完工的位不产出，避免多算一步）
	var pre_built: Array = []
	for i in range(slots.size()):
		var s0: Dictionary = slots[i]
		if int(s0["kind"]) != P.B_NONE and float(s0["remaining_gd"]) <= 0.0 and float(s0["stopped_gd"]) <= 0.0:
			pre_built.append(i)

	# 1) 施工推进
	if not job.is_empty():
		var left: float = float(job["remaining"]) - dt_gd
		job["remaining"] = left
		var idx: int = int(job["index"])
		var s: Dictionary = slots[idx]
		s["remaining_gd"] = left
		if left < 0.0:
			s["remaining_gd"] = 0.0
		slots[idx] = s
		if left <= 0.0:
			_finish_job()

	# 2) 已建成位产出（矿塔受 ρ 的采掘倍率影响）
	var dm: float = 0.0
	var de: float = 0.0
	for k in range(pre_built.size()):
		var i: int = int(pre_built[k])
		var s2: Dictionary = slots[i]
		var kind: int = int(s2["kind"])
		var lv: int = int(s2["level"])
		if kind == P.B_MINE:
			dm += slot_output(P.B_MINE, lv, rho)
		elif kind == P.B_POWER:
			de += slot_output(P.B_POWER, lv, 1.0)
	if dm > 0.0:
		var m_add: float = dm * dt_gd
		add_metal(m_add)
		total_mined_m += m_add
	if de > 0.0:
		var before: float = energy
		add_energy(de * dt_gd)
		total_produced_e += energy - before

	# 3) 自然增长：人口与 RP [数值档 §3.1]
	add_pop(P.POP_BASE_GD * dt_gd * pop_growth_mult)
	add_rp(P.RP_PER_GD * dt_gd)

	# 4) 停产倒计时
	for j in range(slots.size()):
		var s3: Dictionary = slots[j]
		if float(s3["stopped_gd"]) > 0.0:
			s3["stopped_gd"] = _floor0(float(s3["stopped_gd"]) - dt_gd)
			slots[j] = s3

func _finish_job() -> void:
	if job.is_empty():
		return
	var idx: int = int(job["index"])
	var s: Dictionary = slots[idx]
	if bool(job["upgrading"]):
		s["level"] = int(job["from_level"]) + 1
	else:
		s["level"] = 1
		built_count += 1
	s["remaining_gd"] = 0.0
	s["total_gd"] = 0.0
	slots[idx] = s
	job = {}

# ============================ 自检 ============================
func check_invariants() -> Array:
	var bad: Array = []
	if metal < 0.0:
		bad.append("金属为负 %f" % metal)
	if energy < 0.0:
		bad.append("能量为负 %f" % energy)
	if pop < 0.0:
		bad.append("人口为负 %f" % pop)
	if isotope < 0.0:
		bad.append("同位素为负 %f" % isotope)
	if rp < 0.0:
		bad.append("RP 为负 %f" % rp)
	if sm < 0.0:
		bad.append("SM 为负 %f" % sm)
	if energy > energy_cap() + 1e-9:
		bad.append("能量超上限 %f（cap %f）" % [energy, energy_cap()])
	if not (is_finite(metal) and is_finite(energy) and is_finite(pop) and is_finite(isotope)):
		bad.append("资源出现 NaN/INF")
	if slots.size() != P.SLOT_COUNT:
		bad.append("建造位数量错误 %d" % slots.size())
	for i in range(slots.size()):
		var s: Dictionary = slots[i]
		var lv: int = int(s["level"])
		if lv < 0 or lv > P.SLOT_LEVEL_MAX:
			bad.append("位 %d 等级越界 %d" % [i, lv])
		if int(s["kind"]) == P.B_NONE and lv != 0:
			bad.append("空位 %d 却有等级 %d" % [i, lv])
	return bad

func snapshot() -> Dictionary:
	return {
		"m": metal, "e": energy, "e_cap": energy_cap(), "p": pop, "i": isotope, "rp": rp,
		"sm": sm,
		"built": built_count, "ring": ring_segments(), "shield": shield_reduction(),
		"busy": is_busy(), "job": job_name(), "slots": slots.duplicate(true),
	}
