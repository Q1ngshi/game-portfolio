extends Control
## 抽球对打（接入版）：左 = 像素抽球机，右 = 星航战斗场景
##
## 左：assets/art/gacha_machine.png（像素图，不加任何文字/提示）
## 右：SubViewport 里的 res://scenes/world.tscn（正交相机 / 背景板 / 四面墙 / 天体球）
## 结算：src/sim/ball_combat.gd（与星航 combat_resolver 同公式）
##
## 界面要求：只留机器与战场，没有任何标题 / 说明 / 提示文字。

const Logic = preload("res://src/sim/ball_logic.gd")
const Combat = preload("res://src/sim/ball_combat.gd")

const X_SCALE: float = 0.5
const RESULT_HOLD: float = 1.2

@onready var world: Node3D = $Right/Sub/World
@onready var player: Node3D = $Right/Sub/World/Player
@onready var enemy: Node3D = $Right/Sub/World/Enemy
@onready var machine: TextureRect = $Machine

var logic = null
var duel: Dictionary = {}
var p_ball: Dictionary = {}
var e_ball: Dictionary = {}
var t: float = 0.0
var dur: float = 1.0
var in_result: bool = false
var round_no: int = 0
var _freeze: float = 0.0
var _last_hit_t: float = -10.0


func _ready() -> void:
	logic = Logic.new(20261119)
	world.visible = true
	player.is_enemy = false
	enemy.is_enemy = true
	# 右侧视口是 680×720，把正交相机拉到能装下整个球场
	var cam: Camera3D = world.get_node_or_null("Camera3D")
	if cam != null:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 4.8
		cam.position = Vector3(0.0, 0.0, 12.0)
		cam.rotation = Vector3.ZERO
	# 把整个战场等比缩到右侧视口里（相机 size 仍由 arena_view 管，不去动它）
	world.scale = Vector3(0.85, 0.85, 0.85)
	next_round()


func next_round() -> void:
	round_no += 1
	in_result = false
	t = 0.0
	_freeze = 0.0
	_last_hit_t = -10.0
	var bodies: Array = Logic.BODIES
	var ia: int = randi() % bodies.size()
	var ib: int = (ia + 1 + randi() % (bodies.size() - 1)) % bodies.size()
	p_ball = _make_ball(ia)
	e_ball = _make_ball(ib)
	duel = Combat.new().simulate(p_ball, e_ball)
	var steps: Array = duel.get("steps", [])
	dur = clampf(float(steps.size()) / 30.0, 0.8, 4.0)
	_apply_look(player, p_ball, bodies[ia])
	_apply_look(enemy, e_ball, bodies[ib])


func _make_ball(idx: int) -> Dictionary:
	var atk: int = 2 + int(idx % 5) + (1 if int(idx) % 3 == 0 else 0)
	var size: float = 15.0 + float(int(idx) % 8)
	return {"body": idx, "size": size, "atk": atk, "kind": idx, "uid": 31 + idx * 7}


func _apply_look(node: Node3D, ball: Dictionary, body: Dictionary) -> void:
	if node.has_method("set_base_color"):
		node.set_base_color(Color(String(body["color"])))
	var s: float = 0.78 + (float(ball["size"]) - 15.0) * 0.035
	node.scale = Vector3(s, s, s)
	node.visible = true


func _process(delta: float) -> void:
	if duel.is_empty():
		return
	if _freeze > 0.0:
		_freeze = maxf(0.0, _freeze - delta)
		world.hitstop_left = _freeze
		if world.has_method("_sync_camera"):
			world._sync_camera(delta)
		return
	if in_result:
		t += delta
		if t >= RESULT_HOLD:
			next_round()
		return
	t += delta
	if world.has_method("_sync_camera"):
		world._sync_camera(delta)
	var steps: Array = duel.get("steps", [])
	var k: float = clampf(t / maxf(0.05, dur), 0.0, 1.0)
	var i: int = clampi(int(k * float(steps.size() - 1)), 0, steps.size() - 1)
	if not steps.is_empty():
		player.position = Vector3(float(steps[i][0]) * X_SCALE, 0.0, 0.0)
		enemy.position = Vector3(float(steps[i][1]) * X_SCALE, 0.0, 0.0)
	_play_events(k)
	if k >= 1.0:
		in_result = true
		t = 0.0


## 演出全部走 arena_view 的现成函数；界面不加任何文字
func _play_events(k: float) -> void:
	var elapsed: float = dur * k
	for ev in duel.get("events", []):
		var et: float = float(ev.get("t", 0.0))
		if et > elapsed or et <= elapsed - 0.12 or et <= _last_hit_t:
			continue
		_last_hit_t = et
		var kind: String = String(ev.get("type", ""))
		var pos := Vector3(float(ev.get("x", 0.0)) * X_SCALE, float(ev.get("y", 0.0)), 0.0)
		if kind == "collide":
			var dmg_a: float = float(ev.get("dmg_a", 0.0))
			var dmg_b: float = float(ev.get("dmg_b", 0.0))
			if dmg_a <= 0.0 and dmg_b <= 0.0:
				continue
			var vn: float = float(ev.get("vn", 0.0))
			world._shake(clampf(vn * 0.02, 0.25, 1.0), 0.26)
			world._burst(pos)
			world._spawn_damage(maxf(dmg_a, dmg_b), pos)
			world._sfx_tier("collide", maxf(dmg_a, dmg_b))
			_freeze = maxf(_freeze, 0.07)
			var dir: Vector3 = (enemy.position - player.position).normalized()
			player.squish(-dir, 1.4)
			enemy.squish(dir, 1.4)
			player.knockback(-dir, 0.18)
			enemy.knockback(dir, 0.18)
		elif kind == "wall":
			var impact: float = float(ev.get("impact", 0.0))
			var side: String = "left" if float(ev.get("x", 0.0)) < 0.0 else "right"
			world._shake(clampf(impact * 0.012, 0.2, 0.7), 0.24)
			world._burst(pos)
			world._sfx("wall")
			_freeze = maxf(_freeze, 0.08)
		elif kind == "proj":
			var dmg: float = float(ev.get("dmg", 0.0))
			world._spawn_damage(dmg, pos)
			world._burst(pos)
			world._sfx_tier("hit", dmg)
			_freeze = maxf(_freeze, 0.05)
