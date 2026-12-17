extends Node3D
## ============================================================================
## ArenaView — 战斗界面（独立 Scene 实例，与经营界面同时挂树）
## ----------------------------------------------------------------------------
## v4.2 变更（推翻 layer_switch 的"相机推拉"实现）
##   ✗ 摘掉**全部** camera.size 分层逻辑（原来 4.8 ⇄ 1.8 的"经营层"）
##   ✓ 只留战斗内滚轮缩放（CAMERA_SIZE_COMBAT ± 偏移，clamp 到 [MIN, MAX]）
##   ✓ 相机恒锁定框中心 + 抖动；恒正交
##   ✓ 不再创建 sim、不再管建造位（10 个位搬去经营界面）
## 只做三件事：① 搭场景（墙/背景/相机）② 把 sim 事件翻译成演出 ③ 接收 HUD 的 cmd_*
## 铁律：本文件**不写** sim 状态字段，只调 match 的 cmd_* 与只读 getter
## ============================================================================

const P = preload("res://config/params.gd")
const DamagePopupScript = preload("res://src/view/damage_popup.gd")

@onready var player : Node3D = $Player
@onready var enemy : Node3D = $Enemy
@onready var camera : Camera3D = $Camera3D

var sim = null                      # MatchSim（由 game_root 注入，两个界面共享）
var hud_ref = null
var audio_ref = null
var popup_layer: CanvasLayer = null
var hitstop_left: float = 0.0   # v209：剩余命中停顿时长   # v205：伤害飘字层（由 game_root 注入主视口层）
var shake_time := 0.0
var shake_amp := 0.0
var last_impact := 0.0
var wall_data := {}
var _projectiles: Array = []
var _zoom_delta: float = 0.0         # 滚轮缩放偏移（战斗界面唯一的缩放）
var _sim_errors: int = 0
var _last_style_idx: int = -1        # 上一次套用的敌星外观（battle_index）
var _last_player_color: Color = Color(0, 0, 0, 0)   # v272：我方球底色（跟随母星组成）
var last_encounter: String = ""

func _ready() -> void:
	add_to_group("world")
	add_to_group("arena_view")
	_build_arena()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = Vector3(0.0, 0.0, 12.0)
	camera.rotation = Vector3(0.0, 0.0, 0.0)
	camera.size = P.CAMERA_SIZE_COMBAT
	if popup_layer == null:
		popup_layer = CanvasLayer.new()
		popup_layer.layer = 20
		add_child(popup_layer)
	player.is_enemy = false
	enemy.is_enemy = true
	visible = false                  # 两个界面同时挂树，默认只显示经营界面

## 组合根注入同一台 sim（**不 new**，否则两个界面各看一份状态）
func bind_sim(p_sim) -> void:
	sim = p_sim
	if sim == null:
		return
	player.bind(sim.player)
	enemy.bind(sim.enemy)
	# v272：我方球的底色跟母星走（和航行界面 / 经营界面 L0 同一套材质与同一种颜色）
	if sim.has_method("planet_color"):
		player.set_base_color(sim.visual_planet_color())
		_last_player_color = sim.visual_planet_color()

func _build_arena() -> void:
	# 背景板：用 BoxMesh（厚度 0.05）而不是 PlaneMesh ——
	# PlaneMesh 默认法线 +Y（平躺），放 z=-2 不旋转就是朝上，相机从 +Z 看是一条零厚边的侧面 → 等于没画。
	# BoxMesh 是实体、有六个面，彻底没有朝向歧义（缺陷 B 的修法，理由写在这里）。
	var outer_w: float = P.WALL_HX * 2.0 + P.WALL_THICK * 2.0
	var outer_h: float = P.WALL_HY * 2.0 + P.WALL_THICK * 2.0
	var back := MeshInstance3D.new(); back.name = "Back"
	var bm := BoxMesh.new(); bm.size = Vector3(outer_w + 2.0, outer_h + 2.0, 0.05)
	back.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(0.05, 0.08, 0.16)
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	back.material_override = bmat
	back.position = Vector3(0.0, 0.0, P.BG_Z)
	add_child(back)

	_add_wall("top",    Vector3(0.0,  P.WALL_HY + P.WALL_THICK * 0.5, P.WALL_Z),
	                     Vector3(P.WALL_HX * 2.0 + P.WALL_THICK, P.WALL_THICK, P.WALL_THICK), Vector3(0, 1, 0))
	_add_wall("bottom", Vector3(0.0, -P.WALL_HY - P.WALL_THICK * 0.5, P.WALL_Z),
	                     Vector3(P.WALL_HX * 2.0 + P.WALL_THICK, P.WALL_THICK, P.WALL_THICK), Vector3(0, -1, 0))
	_add_wall("left",   Vector3(-P.WALL_HX - P.WALL_THICK * 0.5, 0.0, P.WALL_Z),
	                     Vector3(P.WALL_THICK, P.WALL_HY * 2.0 + P.WALL_THICK, P.WALL_THICK), Vector3(-1, 0, 0))
	_add_wall("right",  Vector3( P.WALL_HX + P.WALL_THICK * 0.5, 0.0, P.WALL_Z),
	                     Vector3(P.WALL_THICK, P.WALL_HY * 2.0 + P.WALL_THICK, P.WALL_THICK), Vector3(1, 0, 0))

func _add_wall(side: String, p: Vector3, s: Vector3, n: Vector3) -> void:
	var w := MeshInstance3D.new(); w.name = "Wall_" + side; w.mesh = BoxMesh.new(); w.mesh.size = s
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var base := Color(0.32, 0.40, 0.52)
	m.albedo_color = base
	w.material_override = m; w.position = p; add_child(w)
	wall_data[side] = {"node": w, "base_pos": p, "normal": n, "mat": m, "base_color": base}

# ============================ 主循环（只在本界面激活时被 game_root 调用）============================
## v285 windup FX state (declared here to keep it next to tick)
var _windup_phase: float = 0.0
var _windup_active: bool = false
func tick(delta: float) -> void:
	if sim == null:
		return
	sync_enemy_style()
	# v272：组成变了（吸了新物质）→ 我方球底色跟着变，三个界面始终一致
	if sim.has_method("planet_color") and player != null and player.has_method("set_base_color"):
		var pc: Color = sim.visual_planet_color()
		if pc != _last_player_color:
			_last_player_color = pc
			player.set_base_color(pc)
	# v209：命中停顿——重击瞬间冻住模拟时间，但镜头/演出照常走
	var sim_dt: float = delta
	if hitstop_left > 0.0:
		hitstop_left = maxf(0.0, hitstop_left - delta)
		sim_dt = 0.0
	sim.tick(sim_dt)
	_handle_events(sim.drain_events())
	if _sim_errors == 0:
		var bad: Array = sim.check_invariants()
		if bad.size() > 0:
			_sim_errors = bad.size()
			push_warning("sim 不变式告警：" + str(bad))
	_sync_camera(delta)
	_sync_windup_fx(delta)

## v285：敌方蓄力预告的画面表现（此前只有 HUD 文字，球体完全没反应）
##   蓄力期间：描边转橙红 + 呼吸式放大 6%；蓄满/打断 → 立刻恢复本场风格与原始大小。
func _sync_windup_fx(dt: float) -> void:
	_windup_phase += dt
	if enemy == null or sim == null or not sim.has_method("enemy_windup_ratio"):
		return
	var r: float = float(sim.enemy_windup_ratio())
	if r > 0.0:
		var k: float = 0.5 + 0.5 * sin(_windup_phase * 26.0)
		if enemy.has_method("set_palette"):
			enemy.set_palette(Color(1.0, 0.30 + 0.35 * k, 0.22))
		if enemy is Node3D:
			var base_s: Vector3 = (enemy as Node3D).scale
			enemy.scale = Vector3.ONE * (1.0 + 0.06 * r * k)
			if base_s == Vector3.ZERO:
				enemy.scale = Vector3.ONE
		_windup_active = true
	elif _windup_active:
		_windup_active = false
		if enemy is Node3D:
			(enemy as Node3D).scale = Vector3.ONE
		if enemy.has_method("set_palette"):
			enemy.set_palette(P.encounter_style(int(sim.battle_index)))


## 敌球配色跟随本场遭遇：自动迎战与手动迎战两条路都只改 sim.battle_index，
## 所以「跟着 battle_index 变」是唯一不用再看事件也能对齐的做法 [art-spec-v7 §二]
func sync_enemy_style() -> void:
	if sim == null or enemy == null:
		return
	var i: int = int(sim.battle_index)
	if i == _last_style_idx:
		return
	_last_style_idx = i
	if enemy.has_method("set_palette"):
		enemy.set_palette(P.encounter_style(i))

## sim 事件 → 演出（本函数是「数据到画面」的唯一翻译层）
## 音效出口：缺素材时 play_sfx 返回 false，静默跳过（制作人还没交素材也能玩）
func _sfx(sfx_name: String) -> void:
	if audio_ref != null:
		audio_ref.play_sfx(sfx_name)


## v210：按伤害档位播（重击声音更低更响，尾巴自然更长）
func _sfx_tier(sfx_name: String, dmg: float) -> void:
	if audio_ref == null:
		return
	var tier: int = DamagePopupScript.tier_index(dmg)
	if audio_ref.has_method("play_sfx_tier"):
		audio_ref.play_sfx_tier(sfx_name, tier)
	else:
		audio_ref.play_sfx(sfx_name)

func _handle_events(evs: Array) -> void:
	for i in range(evs.size()):
		var ev: Dictionary = evs[i]
		var kind: String = String(ev["type"])
		if kind == "shot":
			_spawn_projectile(ev)
		elif kind == "hit":
			var hp := Vector3(float(ev["x"]), float(ev["y"]), 0.0)
			_shake(0.35, 0.18)
			_burst(hp)
			_sfx("hit")
		elif kind == "wall":
			if bool(ev["wall_react"]):
				_react_wall(String(ev["side"]), float(ev["speed"]))
				_shake(clamp(float(ev["speed"]) * 0.012, 0.2, 0.7), 0.24)
				_burst(Vector3(float(ev["x"]), float(ev["y"]), 0.0))
				last_impact = float(ev["speed"])
				_sfx("wall")
				if hud_ref != null and hud_ref.has_method("set_impact"):
					hud_ref.set_impact(last_impact)
		elif kind == "defeat":
			_sfx("defeat")
			if hud_ref != null and hud_ref.has_method("set_status"):
				hud_ref.set_status("INT 归零：本场结束（看结算面板）")
		elif kind == "bombard":
			# 前摇走完**必中**：起手被拒时压根不进前摇、不发事件，所以这里没有「落空」分支
			# （v6.1 起手瞬间校验后的死分支已删除）[v6 §1.4 需求 #11]
			_shake(0.9, 0.32)
			_burst(Vector3(float(ev["x"]), float(ev["y"]), 0.0))
			_sfx("bombard")
			if hud_ref != null and hud_ref.has_method("set_hint"):
				hud_ref.set_hint("轰炸命中：敌 DPS %.2f → %.2f" % [
					float(ev["dps_before"]), float(ev["dps_after"])])
		elif kind == "collide":
			# v9 球对球对撞：震屏 + 爆点；只有「重撞」才占底栏报数（轻碰不刷屏）
			var vn: float = float(ev["vn"])
			_shake(clampf(vn * 0.02, 0.25, 1.0), 0.26)
			_burst(Vector3(float(ev["x"]), float(ev["y"]), 0.0))
			last_impact = vn
			var pair_sfx: String = "collide"
			if sim != null and sim.has_method("collide_pair_name"):
				var ecomp: Dictionary = {}
				if sim.has_method("enemy_composition") and sim.battle_index >= 0:
					ecomp = sim.enemy_composition(sim.battle_index)
				pair_sfx = String(sim.collide_pair_name(ecomp))
			# v205：对"敌方"造成的伤害（先算出来，音效和飘字都要用）
			var d_enemy: float = 0.0
			if sim != null and sim.enemy != null:
				var epid: int = int(sim.enemy.pid)
				d_enemy = float(ev.get("dmg_b", 0.0)) if int(ev.get("a", -1)) == epid else float(ev.get("dmg_a", 0.0))
			_sfx_tier(pair_sfx, d_enemy)
			_spawn_damage(d_enemy, Vector3(float(ev["x"]), float(ev["y"]), 0.0))
			# v151：碰撞伤害常显（岩石包水撞上去要能看见数字）
			if hud_ref != null and hud_ref.has_method("set_hint") and float(ev["dmg_b"]) > 0.05:
				hud_ref.set_hint("撞 %d：敌方 −%.1f ｜ 我方 −%.1f" % [
					int(vn), float(ev["dmg_b"]), float(ev["dmg_a"])])
		elif kind == "encounter":
			var tag: String = "首局扶贫 " if bool(ev["first_run_relief"]) else ""
			last_encounter = tag + "遭遇 " + String(ev["name"]) + " INT " + str(int(float(ev["int"])))
			if hud_ref != null and hud_ref.has_method("set_status"):
				hud_ref.set_status(last_encounter + "（本场占 1 年）")
	_drain_projectile_nodes()

# ============================ 相机：只留战斗内滚轮缩放 ============================
func _sync_camera(delta: float) -> void:
	# ⚠️ v4.2：这里**没有**分层逻辑。战斗相机恒正交、恒锁定框中心。
	camera.size = clamp(P.CAMERA_SIZE_COMBAT + _zoom_delta, P.CAMERA_SIZE_MIN, P.CAMERA_SIZE_MAX)
	if shake_time > 0.0:
		shake_time -= delta
		var k: float = shake_amp * max(shake_time / 0.22, 0.0)
		camera.position = Vector3(randf_range(-k, k), randf_range(-k, k), 12.0)
	else:
		camera.position = Vector3(0.0, 0.0, 12.0)

## 滚轮缩放（HUD 转发）：战斗界面唯一缩放手段
func zoom(dir: int) -> void:
	_zoom_delta = clamp(_zoom_delta - float(dir) * 0.3, -1.8, 3.2)

# ============================ 指令口（HUD 唯一入口） ============================
func cmd_tilt(v: float) -> void:
	if sim != null:
		sim.player.set_tilt(v)

func cmd_spin(v: float) -> void:
	if sim != null:
		sim.player.set_spin(v)

## 「弹力」滑块 → 密度 ρ 的反向映射（同一根轴，不改视觉）[§2.3 注]
func cmd_bounce(b: float) -> void:
	if sim != null:
		sim.player.set_rho((P.RHO_BOUNCE_A - b) / P.RHO_BOUNCE_B)

func cmd_attack() -> void:
	if sim != null:
		sim.cmd_attack(0)

func cmd_slam() -> void:
	if sim == null:
		return
	if not sim.cmd_slam(0):
		if hud_ref != null and hud_ref.has_method("set_status"):
			if not sim.can_order():
				hud_ref.set_status("硬直中（1.2s 内不能下令）")
			else:
				hud_ref.set_status("狂顶冷却中（4.0s）")
		return
	var near: Array = sim.player.nearest_wall()
	if hud_ref != null and hud_ref.has_method("set_status"):
		hud_ref.set_status("狂顶 " + String(near[0]) + " 墙！自伤 INT −%.1f" % sim.slam_self_int_lost)

func player_int() -> float:
	return sim.player.int_val if sim != null else 0.0

func enemy_int() -> float:
	return sim.enemy.int_val if sim != null else 0.0

# ============================ 演出（原样搬运） ============================
func _react_wall(side: String, impact: float) -> void:
	var w = wall_data[side]
	var indent: float = clamp(impact * 0.02, 0.10, 0.5)
	var inward: Vector3 = -w.normal
	var t := create_tween()
	t.tween_property(w.node, "position", w.base_pos + inward * indent, 0.05).set_ease(Tween.EASE_OUT)
	t.tween_property(w.node, "position", w.base_pos, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var hot := Color(1.0, 0.45, 0.15)
	var t2 := create_tween()
	t2.tween_property(w.mat, "albedo_color", hot, 0.05)
	t2.tween_property(w.mat, "albedo_color", w.base_color, 0.6)

func _spawn_projectile(ev: Dictionary) -> void:
	var proj := MeshInstance3D.new()
	var pm := SphereMesh.new(); pm.radius = 0.12; pm.height = 0.24
	proj.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.8, 0.2)
	proj.material_override = m
	add_child(proj)
	proj.position = Vector3(float(ev["x"]), float(ev["y"]), 0.0)
	var to := Vector3(float(ev["tx"]), float(ev["ty"]), 0.0)
	_projectiles.append(proj)
	var t := create_tween()
	t.tween_property(proj, "position", to, P.PROJ_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(proj.queue_free)

func _drain_projectile_nodes() -> void:
	var keep: Array = []
	for i in range(_projectiles.size()):
		var n = _projectiles[i]
		if n == null or not is_instance_valid(n):
			continue
		keep.append(n)
	_projectiles = keep

func _shake(amp: float, dur: float) -> void:
	shake_amp = amp
	shake_time = dur

## 子视口坐标 → 主视口坐标（飘字层挂在主视口，尺寸差 4 倍）
func _to_screen(v: Vector2) -> Vector2:
	var sub: Vector2 = get_viewport().get_visible_rect().size
	var main: Vector2 = get_tree().root.get_visible_rect().size
	if sub.x <= 0.0 or sub.y <= 0.0:
		return v
	return v * (main / sub)


## 调试：在画面中央撒四档伤害，用来看颜色/字号档位（不进战斗也能看）
func debug_popups() -> void:
	var vals: Array = [5.0, 20.0, 40.0, 80.0]
	var vp: Vector2 = get_tree().root.get_visible_rect().size
	for i in range(vals.size()):
		var p = DamagePopupScript.new()
		popup_layer.add_child(p)
		p.setup(float(vals[i]), Vector2(vp.x * (0.3 + 0.13 * i), vp.y * 0.42))

## v205：伤害飘字（像素字，按伤害决定颜色/字号）
func _spawn_damage(dmg: float, world_pos: Vector3) -> void:
	if dmg < 1.0 or popup_layer == null:
		return
	var screen: Vector2 = _to_screen(camera.unproject_position(world_pos))
	var popup = DamagePopupScript.new()
	popup_layer.add_child(popup)
	popup.setup(dmg, screen)   # v208：生成点 = 碰撞点（上飘由飘字自己做）
	# v207：伤害档位同时决定震动幅度/时长（打重了要"顿"一下）
	var sh: Vector2 = DamagePopupScript.tier_shake(dmg)
	if sh.x > 0.0:
		_shake(sh.x, sh.y)
	# v209：重击顿一下（取更长的那个，不叠加）
	var hs: float = DamagePopupScript.tier_hitstop(dmg)
	if hs > hitstop_left:
		hitstop_left = hs


func _burst(pos: Vector3) -> void:
	for i in range(8):
		var f := MeshInstance3D.new()
		var fm := SphereMesh.new(); fm.radius = 0.05; fm.height = 0.10
		f.mesh = fm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.7, 0.3)
		f.material_override = m
		add_child(f); f.global_position = pos
		var d := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0).normalized()
		var t := create_tween()
		t.tween_property(f, "global_position", pos + d * randf_range(0.6, 1.4), 0.35).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(f, "scale", Vector3(0.01, 0.01, 0.01), 0.35)
		t.tween_callback(f.queue_free)
