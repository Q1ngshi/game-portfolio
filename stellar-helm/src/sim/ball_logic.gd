## 从 prototypes/ballbound/logic.gd 搬进主项目（BODIES / 抽球 / resolve）
extends RefCounted
## 抽球对打 v0.2：把《Slotbound》里适合我们的机制扒过来（见 STEAL.md）
##   3 格抽取 + 三连（棱彩球）｜印记继承/升级｜核心三选一｜金币/微调/重抽
## 纯逻辑，不画东西、不碰节点。

## 球 = 真实天体（名字 + 颜色尽量按观测/公开色值复刻）
## 颜色来源：行星真实反照率色值（astronomy.stackexchange / 行星色板）与恒星光谱色
##   Betelgeuse 偏橙不是纯红（ATNF：色指数 +1.85，实际更橙）
const BODIES: Array = [
	# 恒星
	{"id": "sun", "name": "太阳", "type": "star", "feature": "sun", "color": "#f2b134", "color2": "#fff3c4"},
	{"id": "sirius", "name": "天狼星", "type": "star", "feature": "blue_star", "color": "#dce8ff", "color2": "#ffffff"},
	{"id": "betelgeuse", "name": "参宿四", "type": "star", "feature": "orange_star", "color": "#ff9a5a", "color2": "#ffd9b0"},
	{"id": "rigel", "name": "参宿七", "type": "star", "feature": "blue_star", "color": "#c6d8ff", "color2": "#f0f6ff"},
	{"id": "antares", "name": "心宿二", "type": "star", "feature": "orange_star", "color": "#ff7a4d", "color2": "#ffd0b0"},
	{"id": "proxima", "name": "比邻星", "type": "star", "feature": "orange_star", "color": "#ffb98a", "color2": "#ffe4cc"},
	# 行星
	{"id": "mercury", "name": "水星", "type": "planet", "feature": "rock", "color": "#9e9e9e", "color2": "#c9c9c9"},
	{"id": "venus", "name": "金星", "type": "planet", "feature": "veil", "color": "#eed8ae", "color2": "#fff6d8"},
	{"id": "earth", "name": "地球", "type": "planet", "feature": "terra", "color": "#4a90d9", "color2": "#5fa860"},
	{"id": "mars", "name": "火星", "type": "planet", "feature": "rock", "color": "#c1440e", "color2": "#985e3c"},
	{"id": "jupiter", "name": "木星", "type": "planet", "feature": "banded", "color": "#d4a574", "color2": "#b07f35"},
	{"id": "saturn", "name": "土星", "type": "planet", "feature": "ringed", "color": "#e8d5a3", "color2": "#d9c37a"},
	{"id": "uranus", "name": "天王星", "type": "planet", "feature": "ice", "color": "#72cdd5", "color2": "#b2e6ea"},
	{"id": "neptune", "name": "海王星", "type": "planet", "feature": "ice", "color": "#3d5a99", "color2": "#8eb4d2"},
]
const POOL_SIZE: int = 15
const MAX_SIZE: float = 40.0
const MAX_MARKS: int = 2
const SPIN_COUNT: int = 3
const WIN_GOLD: int = 3
const LOSE_GOLD: int = 1
const NUDGE_COST: int = 1
const REROLL_COST: int = 3

const MARK_NAMES: Dictionary = {
	"pierce": "穿刺", "guard": "格挡", "leech": "吸血", "greed": "贪婪",
}
const MARK_IDS: Array = ["pierce", "guard", "leech", "greed"]

const SimRng = preload("res://src/sim/sim_rng.gd")

const CORES: Array = [
	{"id": "lucky", "name": "幸运核心", "desc": "两颗同色也算三连（棱彩更容易出）"},
	{"id": "greed", "name": "贪婪核心", "desc": "每赢一轮额外 +2 金币"},
	{"id": "iron", "name": "铁壁核心", "desc": "每局第一次掉血免疫"},
	{"id": "reroll", "name": "重抽核心", "desc": "每轮免费重抽 +1 次"},
]

var rng = SimRng.new(0)
var player_pool: Array = []
var enemy_pool: Array = []


func _init(seed_val: int = 20261119) -> void:
	rng.reset(seed_val)
	player_pool = _make_pool(1)
	enemy_pool = _make_pool(2)


func _make_pool(side: int) -> Array:
	var out: Array = []
	for i in range(POOL_SIZE):
		var body: int = rng.range_int(0, BODIES.size() - 1)
		var b: Dictionary = {
			"uid": side * 1000 + i,
			"size": 14.0 + float(rng.range_int(0, 10)),
			"atk": rng.range_int(1, 9),
			"kind": body,                      # kind 现在就是天体下标
			"body": body,
			"marks": [],
			"side": side,
		}
		# 池子里约 45% 的球自带一个印记（对应 Slotbound 的随机词条）
		if rng.next_float() < 0.45:
			b["marks"].append({"id": String(MARK_IDS[rng.range_int(0, MARK_IDS.size() - 1)]), "lvl": 1})
		out.append(b)
	return out


## 抽 3 颗（不放回）
func spin() -> Array:
	if player_pool.size() < SPIN_COUNT:
		return []
	var out: Array = []
	for i in range(SPIN_COUNT):
		out.append(player_pool.pop_back())
	return out


## 微调：换掉第 i 颗
func nudge(slots: Array, i: int) -> bool:
	if i < 0 or i >= slots.size() or player_pool.is_empty():
		return false
	slots[i] = player_pool.pop_back()
	return true


## 三连判定：三颗同色；带幸运核心时两颗同色也算
func is_jackpot(slots: Array, lucky: bool = false) -> bool:
	if slots.size() < 2:
		return false
	var counts: Dictionary = {}
	for b in slots:
		var k: int = int(b["kind"])
		counts[k] = int(counts.get(k, 0)) + 1
	var best: int = 0
	for k in counts.keys():
		best = maxi(best, int(counts[k]))
	if best >= 3:
		return true
	return lucky and best >= 2


func power(b: Dictionary) -> float:
	var base: float = float(b.get("size", 0.0)) * float(b.get("atk", 1)) / 20.0
	var mult: float = 1.0 + 0.15 * float(mark_lvl(b, "pierce"))
	if bool(b.get("prism", false)):
		mult *= 1.6                      # 三连出的棱彩球
	return base * mult


func mark_lvl(b: Dictionary, id: String) -> int:
	for m in b.get("marks", []):
		if String(m["id"]) == id:
			return int(m["lvl"])
	return 0


## 加印记：同 id 升级（上限 II），否则占用一个槽（上限 2）
func add_mark(b: Dictionary, id: String) -> bool:
	var arr: Array = b.get("marks", [])
	for m in arr:
		if String(m["id"]) == id:
			if int(m["lvl"]) >= 2:
				return false
			m["lvl"] = int(m["lvl"]) + 1
			return true
	if arr.size() >= MAX_MARKS:
		return false
	arr.append({"id": id, "lvl": 1})
	b["marks"] = arr
	return true


func mark_text(b: Dictionary) -> String:
	var parts: Array = []
	for m in b.get("marks", []):
		var id: String = String(m["id"])
		var lv: int = int(m["lvl"])
		parts.append(String(MARK_NAMES.get(id, id)) + ("I" if lv <= 1 else "II"))
	return "/".join(PackedStringArray(parts))


## 对撞结算：不再比纸面强度，直接跑星航那套球对球碰撞（combat.gd）
## core_greed = 是否带贪婪核心（每赢 +2 金）
func resolve(p: Dictionary, e: Dictionary, core_greed: bool = false, slam_p: bool = false) -> Dictionary:
	var Combat = load("res://src/sim/ball_combat.gd")
	var sim = Combat.new()
	var opts: Dictionary = {
		"mult_a": (1.6 if bool(p.get("prism", false)) else 1.0) * (1.0 + 0.15 * float(mark_lvl(p, "pierce"))),
		"mult_b": (1.6 if bool(e.get("prism", false)) else 1.0) * (1.0 + 0.15 * float(mark_lvl(e, "pierce"))),
		"take_a": 1.0 - 0.15 * float(mark_lvl(p, "guard")),
		"take_b": 1.0 - 0.15 * float(mark_lvl(e, "guard")),
	}
	opts["slam_p"] = slam_p
	var duel: Dictionary = sim.simulate(p, e, opts)
	var winner: int = int(duel["winner"])
	var res: Dictionary = {
		"winner": winner,
		"p_power": float(duel["int_max_a"]), "e_power": float(duel["int_max_b"]),
		"int_p": float(duel["int_a"]), "int_e": float(duel["int_b"]),
		"int_max_p": float(duel["int_max_a"]), "int_max_e": float(duel["int_max_b"]),
		"steps": duel["steps"], "events": duel["events"], "projs": duel["projs"],
		"wall_reacts": int(duel["wall_reacts"]), "hits": int(duel["hits"]),
		"t": float(duel["t"]), "gold": 0, "heal": 0, "slam": slam_p,
	}
	if winner == 1:
		_absorb(p, e)
		var g: int = WIN_GOLD + (2 if core_greed else 0) + 3 * mark_lvl(p, "greed")
		res["gold"] = g
		res["heal"] = mark_lvl(p, "leech")
		res["text"] = "你的球赢了：把对面撞碎并吃掉（+1 攻 +2 体型）"
	elif winner == 2:
		_absorb(e, p)
		res["gold"] = LOSE_GOLD
		res["text"] = "对面的球赢了：它把你的球撞碎吃掉了"
	else:
		res["gold"] = 0
		res["text"] = "同归于尽：两颗一起碎"
	return res


func _absorb(winner: Dictionary, loser: Dictionary) -> void:
	winner["atk"] = int(winner["atk"]) + 1
	winner["size"] = minf(MAX_SIZE, float(winner["size"]) + 2.0)
	for m in loser.get("marks", []):
		add_mark(winner, String(m["id"]))


## 每 3 轮的三选一（不重复）
func roll_cores(n: int = 3) -> Array:
	var pool: Array = CORES.duplicate(true)
	var out: Array = []
	for i in range(mini(n, pool.size())):
		var idx: int = rng.range_int(0, pool.size() - 1)
		out.append(pool.pop_at(idx))
	return out


## 卡片预览：跟碰撞一致的口径（INT / 速度），不再用旧"强度"公式
func preview(b: Dictionary) -> Dictionary:
	var Combat = load("res://src/sim/ball_combat.gd")
	var c = Combat.new()
	var body: Dictionary = c.make_body(1, 0.0, b)
	var mult: float = 1.6 if bool(b.get("prism", false)) else 1.0
	mult *= 1.0 + 0.15 * float(mark_lvl(b, "pierce"))
	return {"int": float(body["int_val"]), "speed": c.speed_of(b), "mult": mult}


func body_of(b: Dictionary) -> Dictionary:
	var i: int = clampi(int(b.get("body", b.get("kind", 0))), 0, BODIES.size() - 1)
	return BODIES[i]


func body_name(b: Dictionary) -> String:
	return String(body_of(b)["name"])


func color_of(b: Dictionary) -> Color:
	if bool(b.get("prism", false)):
		return Color("#fff1b8")
	return Color(String(body_of(b)["color"]))


func color2_of(b: Dictionary) -> Color:
	return Color(String(body_of(b)["color2"]))
