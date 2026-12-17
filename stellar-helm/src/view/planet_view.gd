extends Node3D
## ============================================================================
## PlanetView — 球的**渲染**（只读 sim，绝不写 sim）
## ----------------------------------------------------------------------------
## 数据来源：绑定的 PlanetBody（幂等只读）
##   pos_x/pos_y → 节点位置；spin_phase → 自转；tilt_deg → 倾角节点
##   int_val → 材质色；squish_seq/hit_seq → 播放一次挤压/击退 tween
## 视觉零改动：层级、材质、shader、squish/knock 曲线与白模完全一致 [约束#2]
## ============================================================================

const P = preload("res://config/params.gd")
## v272：材质统一从 PlanetLook 拿（和航行/经营三个界面同一份 shader + 同一张云带贴图）
const PlanetLook = preload("res://src/view/planet_look.gd")
const R: float = P.R

var is_enemy := false
var body = null                      # PlanetBody（只读）

var tilt_pivot: Node3D
var squish_node: Node3D
var spin_node: Node3D
var body_mesh: MeshInstance3D
var mat: ShaderMaterial
var landmark_mat: StandardMaterial3D
var _base_color: Color
var hit_offset: Vector3 = Vector3.ZERO

var _last_tilt: float = -999.0
var _last_int: float = -999.0
var _last_radius: float = -999.0
var _last_squish_seq: int = 0
var _last_hit_seq: int = 0
var _last_phase: float = 0.0
var _flat_applied: bool = false

func _ready() -> void:
	_build_hierarchy()
	_build_meshes()
	apply_tilt(P.TILT_INIT)
	apply_int()

func bind(p_body) -> void:
	body = p_body
	if body == null:
		return
	position = Vector3(body.pos_x, body.pos_y, 0.0)
	_last_tilt = -999.0
	_last_int = -999.0
	_last_squish_seq = body.squish_seq
	_last_hit_seq = body.hit_seq
	apply_tilt(body.tilt_deg)
	apply_int()

func _build_hierarchy() -> void:
	tilt_pivot = Node3D.new(); tilt_pivot.name = "TiltPivot"; add_child(tilt_pivot)
	squish_node = Node3D.new(); squish_node.name = "SquishNode"; tilt_pivot.add_child(squish_node)
	spin_node = Node3D.new(); spin_node.name = "SpinNode"; squish_node.add_child(spin_node)
	body_mesh = MeshInstance3D.new(); body_mesh.name = "Body"; spin_node.add_child(body_mesh)

func _build_meshes() -> void:
	var sm := SphereMesh.new(); sm.radius = R; sm.height = R * 2.0
	body_mesh.mesh = sm
	# v7：战斗球也走 cel 分级着色；v272 起材质由 PlanetLook 统一造
	_base_color = Color(0.95, 0.82, 0.35) if not is_enemy else _style_base()
	mat = PlanetLook.make_material(is_enemy, _base_color, false)
	body_mesh.material_override = mat

	var lm := MeshInstance3D.new(); lm.name = "Landmark"
	var lsm := SphereMesh.new(); lsm.radius = R * 0.34; lsm.height = R * 0.68
	lm.mesh = lsm
	landmark_mat = StandardMaterial3D.new()
	landmark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	landmark_mat.albedo_color = _base_color.darkened(0.42) if not is_enemy else _style_base().darkened(0.42)
	lm.material_override = landmark_mat
	# v63：原先贴在这里的"地标"是颗正对相机的深色小球 ⇒ 战斗预览里两个球都像肚脐眼。
	# 改成**压扁的大陆贴片**、挪到球面偏上偏左，读作一块陆地（平涂风要的是色块，不是球）
	lm.position = Vector3(R * 0.42, R * 0.34, R * 0.80)
	lm.scale = Vector3(1.05, 0.72, 0.30)
	lm.rotation = Vector3(0.0, 0.0, deg_to_rad(-18.0))
	spin_node.add_child(lm)

## v272：让这颗球跟"同一个人"的本色一致 —— 战斗里的我方球 = 航行界面的母星 = 经营界面 L0
func set_base_color(c: Color) -> void:
	_base_color = c
	if mat != null:
		PlanetLook.set_tint(mat, c)

## 敌球开局色：取第一场遭遇的 hi 档（arena_view 会在 battle_index 变化时换成对应那场）
func _style_base() -> Color:
	var s: Dictionary = P.encounter_style(0)
	return s["hi"] if not s.is_empty() else Color(0.80, 0.45, 0.28)

## cel 参数唯一出处是 P.cel_params()；这里只负责灌，不写数值
## v272：cel 参数与表面强度都来自 PlanetLook（三个界面共用一套，不再各调各的）
func _apply_cel() -> void:
	PlanetLook.apply_cel(mat, is_enemy, Color(0, 0, 0, 0))
	PlanetLook.set_city_lights(mat, false)

## 敌球跟随本场遭遇配色（arena_view 在 battle_index 变化时调用）[art-spec-v7 §二]
## 只换色，不改倾角/挤压/击退曲线 —— 演出契约一动，v4 的视觉基线就守不住了。
func set_palette(style: Dictionary) -> void:
	if style.is_empty() or mat == null:
		return
	_base_color = style["hi"]
	if landmark_mat != null:
		landmark_mat.albedo_color = (style["deep"] as Color).lerp(style["hi"], 0.25)
	# 边缘光也跟自家光晕走（否则冰星在战斗里会被统一暖边镶一圈橙）
	PlanetLook.set_rim(mat, P.cel_rim_from(style))
	apply_int()

## 倾角：只在 sim 值变化时写节点
func apply_tilt(d: float) -> void:
	_last_tilt = d
	tilt_pivot.rotation.x = deg_to_rad(d)

## INT → 材质偏红（白模 apply_int 的同一 lerp）
func apply_int() -> void:
	if body == null or mat == null:
		return
	var t: float = body.int_ratio()
	PlanetLook.set_tint(mat, _base_color.lerp(Color(0.82, 0.22, 0.16), 1.0 - t))
	_last_int = body.int_val

func _process(_delta: float) -> void:
	if body == null:
		return
	if mat != null and _flat_applied != PlanetLook.FLAT_MODE:
		_flat_applied = PlanetLook.FLAT_MODE
		PlanetLook.apply_mode(mat)
	# 1) 位置 = sim 位置 + 演出偏移
	position = Vector3(body.pos_x + hit_offset.x, body.pos_y + hit_offset.y, 0.0)
	# 2) 倾角
	if body.tilt_deg != _last_tilt:
		apply_tilt(body.tilt_deg)
	# 3) 自转相位由 sim 推进
	spin_node.rotation.y = body.spin_phase
	_last_phase = body.spin_phase
	# 3.5) v10 本体成长：半径由 sim 给（环段数推出来），这里只缩节点。
	# 缩 spin_node 而不是 body_mesh：地标（landmark）也挂在这层，会跟着一起长。
	if absf(body.radius - _last_radius) > 1e-6:
		_last_radius = body.radius
		var k: float = body.radius / P.R
		spin_node.scale = Vector3.ONE * k
	# 4) INT 变色
	if body.int_val != _last_int:
		apply_int()
	# 5) 演出信号：seq 变化 → 播一次（视觉与白模一致）
	if body.squish_seq != _last_squish_seq:
		_last_squish_seq = body.squish_seq
		squish(Vector3(body.squish_dir_x, body.squish_dir_y, 0.0), body.squish_strength)
	if body.hit_seq != _last_hit_seq:
		_last_hit_seq = body.hit_seq
		knockback(Vector3(body.hit_dir_x, body.hit_dir_y, 0.0), body.hit_amount)

# --- 球球式弹跳演出（仅演出层，原样搬运）[约束: 不许改视觉] ---
func squish(world_dir: Vector3, strength := 1.0) -> void:
	var local: Vector3 = (squish_node.global_transform.basis.inverse() * world_dir).normalized()
	var ax := Vector3(abs(local.x), abs(local.y), abs(local.z))
	var main_axis: Vector3
	if ax.x >= ax.y and ax.x >= ax.z:
		main_axis = Vector3.RIGHT
	elif ax.y >= ax.z:
		main_axis = Vector3.UP
	else:
		main_axis = Vector3.BACK
	var squash: float = 1.0 - 0.20 * strength
	var stretch: float = 1.0 + 0.12 * strength
	var target := Vector3(1, 1, 1)
	if main_axis == Vector3.RIGHT:
		target = Vector3(squash, stretch, stretch)
	elif main_axis == Vector3.UP:
		target = Vector3(stretch, squash, stretch)
	else:
		target = Vector3(stretch, stretch, squash)
	var t := create_tween()
	t.tween_property(squish_node, "scale", target, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(squish_node, "scale", Vector3(1, 1, 1), 0.30).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func knockback(world_dir: Vector3, amount := 0.5) -> void:
	var t := create_tween()
	t.tween_property(self, "hit_offset", world_dir * amount, 0.06).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "hit_offset", Vector3.ZERO, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
