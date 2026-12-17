## 随机奖励（v12）：**纯函数 + 显式种子**，不用引擎 RNG。
##
## 为什么不用引擎自带的随机：sim 层有一条硬规矩——不依赖引擎随机源（否则同样的输入跑出不同结果，
## 断言没法测、回放没法复现）。这里用"遭遇号 → 哈希 → [0,1)"，天然可复现：
## 同一场永远同一个 roll，换一场就换一个数。
##
## 设计依据 docs/design-v12-loop.md §一：
##   · 基础奖励 100% 必给（保证下限，不会白打）
##   · 波动 ±20% 只影响多少、不影响有无
##   · 60% 概率战后给 3 选 1 的本局模块
##   · 15% 概率触发稀有事件（额外 RP ×2）
extends RefCounted

const P = preload("res://config/params.gd")


## 32 位整数哈希 → [0,1)。同一 (i, salt) 永远同一个值。
static func roll_for(i: int, salt: int = 0) -> float:
	var x: int = (i * 374761393 + salt * 668265263 + 1442695041) & 0x7fffffff
	x = (x ^ (x >> 13)) * 1274126177
	x = x & 0x7fffffff
	x = x ^ (x >> 16)
	return float(x & 0xffffff) / 16777216.0


## 基础奖励的波动：base × (1 ± LOOT_VARIANCE)，取整到 1
static func rp_variance(base: float, roll: float) -> float:
	if base <= 0.0:
		return base
	var v: float = P.LOOT_VARIANCE
	var factor: float = 1.0 + (roll * 2.0 - 1.0) * v
	return maxf(1.0, roundf(base * factor))


## 战后额外奖励：模块三选一 + 稀有事件（两者独立判定）
static func extras(roll_module: float, roll_rare: float) -> Dictionary:
	var module_offer: bool = roll_module < P.LOOT_MODULE_CHANCE
	var rare: bool = roll_rare < P.LOOT_RARE_CHANCE
	return {
		"module_offer": module_offer,
		"module_count": P.LOOT_MODULE_COUNT if module_offer else 0,
		"rare": rare,
		"rare_mult": P.LOOT_RARE_MULT if rare else 1.0,
	}


## 一场战斗的完整随机结果（给定遭遇号即可复现）
static func roll_battle(battle_index: int, base_rp: float) -> Dictionary:
	var rp_roll: float = roll_for(battle_index, 1)
	var mod_roll: float = roll_for(battle_index, 2)
	var rare_roll: float = roll_for(battle_index, 3)
	var ex: Dictionary = extras(mod_roll, rare_roll)
	var rp: float = rp_variance(base_rp, rp_roll)
	if bool(ex["rare"]):
		rp = roundf(rp * float(ex["rare_mult"]))
	return {
		"rp": rp,
		"rp_base": base_rp,
		"rp_roll": rp_roll,
		"module_offer": bool(ex["module_offer"]),
		"module_count": int(ex["module_count"]),
		"rare": bool(ex["rare"]),
	}
