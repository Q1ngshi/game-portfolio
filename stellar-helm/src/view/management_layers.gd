extends RefCounted
## ============================================================================
## ManagementLayers — 经营界面**四层相机状态机**（纯状态，不画任何东西）
## ----------------------------------------------------------------------------
## 职责
##   只管「我现在在第几层、正往哪层钻、钻到哪了」+「球被我转了多少」。
##   不持有 Node、不持有 Vector、不碰 sim 状态 → 能被 headless 断言直接驱动。
## 数据结构
##   layer(0..3) / transitioning / t / from_layer / to_layer / yaw / pitch / drag_count
## 关键流程
##   drill()  双击命中主体 → 下潜一层（600ms easeInOutCubic）；L3 是底，返回 false
##   surface() 右键/ESC → 上浮一层；L0 是顶，返回 false
##   tick(dt) 推进 600ms 过渡；过渡期 paused_sim() / input_locked() 恒真、**不可取消**
##   drag()   手动转球：零 GD、零冷却、无限次 [design-v4-layers §3.3]
## 对外接口
##   drill / surface / tick / drag / slot_visible / dist / fov / pitch
##   / paused_sim / input_locked / is_transitioning / progress / layer_name
## ============================================================================

const P = preload("res://config/params.gd")

const L0: int = 0
const L1: int = 1
const L2: int = 2
const L3: int = 3

var layer: int = L0
var from_layer: int = L0
var to_layer: int = L0
var transitioning: bool = false
var t: float = 0.0

var yaw: float = 0.0            # 拖球累计（弧度），绕 Y
var pitch_off: float = 0.0      # 小幅 X（命名避开与本类 pitch() 取值器冲突）
var drag_count: int = 0
var drill_count: int = 0
var surface_count: int = 0
var rejected: int = 0           # 边界处/过渡中被拒的次数（观测点）

func _init(start_layer: int = 0) -> void:
	var l: int = start_layer
	if l < 0:
		l = 0
	if l >= P.MGMT_LAYER_COUNT:
		l = P.MGMT_LAYER_COUNT - 1
	layer = l
	from_layer = l
	to_layer = l

# ---------------------------------------------------------------- 查询
func is_transitioning() -> bool:
	return transitioning

## 过渡期不接受输入 [总纲 §2.2]
func input_locked() -> bool:
	return transitioning

## 过渡期模拟暂停 [总纲 §2.2]
func paused_sim() -> bool:
	return transitioning

func is_bottom() -> bool:
	return layer == P.MGMT_LAYER_COUNT - 1

func is_top() -> bool:
	return layer == 0

func layer_name() -> String:
	if transitioning:
		return "钻取中…"
	return String(P.MGMT_LAYER_NAMES[layer])

## 第 i 层的相机距离（到本层主体的距离；四层严格单调下潜）
static func cam_dist(i: int) -> float:
	if i < 0 or i >= P.MGMT_LAYER_COUNT:
		return 0.0
	return float(P.MGMT_CAM[i]["dist"])

static func cam_fov(i: int) -> float:
	if i < 0 or i >= P.MGMT_LAYER_COUNT:
		return 0.0
	return float(P.MGMT_CAM[i]["fov"])

static func cam_pitch(i: int) -> float:
	if i < 0 or i >= P.MGMT_LAYER_COUNT:
		return 0.0
	return float(P.MGMT_CAM[i]["pitch"])

## 过渡插值：距离 / fov / 俯角 三者同曲线，避免"尺寸变了但角度没变"的错位
func _mix(a: float, b: float) -> float:
	if not transitioning:
		return b
	var k: float = t / P.LAYER_DRILL_SEC
	if k < 0.0:
		k = 0.0
	if k > 1.0:
		k = 1.0
	return a + (b - a) * _ease_in_out_cubic(k)

func dist() -> float:
	return _mix(cam_dist(from_layer), cam_dist(to_layer))

func fov() -> float:
	return _mix(cam_fov(from_layer), cam_fov(to_layer))

func pitch() -> float:
	return _mix(cam_pitch(from_layer), cam_pitch(to_layer))

func progress() -> float:
	if not transitioning:
		return 1.0
	var k: float = t / P.LAYER_DRILL_SEC
	if k < 0.0:
		k = 0.0
	if k > 1.0:
		k = 1.0
	return k

static func _ease_in_out_cubic(x: float) -> float:
	if x < 0.5:
		return 4.0 * x * x * x
	var f: float = -2.0 * x + 2.0
	return 1.0 - (f * f * f) / 2.0

# ---------------------------------------------------------------- 钻取
## 双击命中主体：下潜一层。过渡中或已到底 → 拒绝（不可取消）
func drill() -> bool:
	if transitioning:
		rejected += 1
		return false
	if layer >= P.MGMT_LAYER_COUNT - 1:
		rejected += 1
		return false
	from_layer = layer
	to_layer = layer + 1
	layer = to_layer
	transitioning = true
	t = 0.0
	drill_count += 1
	return true

## 右键 / ESC：上浮一层。过渡中或已在顶 → 拒绝
func surface() -> bool:
	if transitioning:
		rejected += 1
		return false
	if layer <= 0:
		rejected += 1
		return false
	from_layer = layer
	to_layer = layer - 1
	layer = to_layer
	transitioning = true
	t = 0.0
	surface_count += 1
	return true

func tick(dt: float) -> void:
	if dt <= 0.0 or not is_finite(dt):
		return
	if not transitioning:
		return
	t += dt
	if t >= P.LAYER_DRILL_SEC:
		t = P.LAYER_DRILL_SEC
		transitioning = false
		from_layer = to_layer

# ---------------------------------------------------------------- 手动转球
## 左键拖拽：零 GD、零冷却、无限次；转到背面则背面位不可下令 [§3.3]
func drag(dx: float, dy: float) -> void:
	if not is_finite(dx) or not is_finite(dy):
		return
	yaw += dx * P.DRAG_SENS
	pitch_off += dy * P.DRAG_SENS
	if pitch_off > P.DRAG_PITCH_MAX:
		pitch_off = P.DRAG_PITCH_MAX
	if pitch_off < -P.DRAG_PITCH_MAX:
		pitch_off = -P.DRAG_PITCH_MAX
	# 角度归一化到 [-PI, PI]，避免长时间拖拽后浮点变大
	while yaw > PI:
		yaw -= TAU
	while yaw < -PI:
		yaw += TAU
	drag_count += 1

## 第 i 个建造位当前是否在可见半球（cos(方位 − 拖球角) > 0）
func slot_visible(i: int) -> bool:
	if i < 0 or i >= P.SLOT_AZ_DEG.size():
		return false
	# L0 环段挂**外环轨道**，不受球体遮挡 ⇒ 任意旋转角下都可见（制作人裁决）
	if not bool(P.SLOT_OCCLUDED[i]):
		return true
	var az: float = deg_to_rad(float(P.SLOT_AZ_DEG[i]))
	return cos(az - yaw) > 0.0

## 该位能否下令：层要对、位要在可见半球（L3 剖面固定不随球转，永远可见）
func slot_orderable(i: int) -> bool:
	if i < 0 or i >= P.SLOT_LAYER.size():
		return false
	if int(P.SLOT_LAYER[i]) != layer:
		return false
	if layer == L3:
		return true
	return slot_visible(i)

# ---------------------------------------------------------------- 相机几何（唯一出处）
## 相机朝向：俯角 p（正 = 低头），朝 -Z。**与 management_view._place_camera 完全相同**
static func cam_forward(i: int) -> Vector3:
	var p: float = deg_to_rad(cam_pitch(i))
	return Vector3(0.0, -sin(p), -cos(p))

## 从**相机实际朝向矩阵**反算「无限远地平线」落在屏幕第几行（0 = 顶、1 = 底）
## 走的是 Basis.looking_at，和渲染时 look_at 出来的基完全同一条路径 —— 断言与画面不会各算一套
static func horizon_row(i: int) -> float:
	if i < 0 or i >= P.MGMT_LAYER_COUNT:
		return 0.5
	var fwd: Vector3 = cam_forward(i)
	var bas: Basis = Basis.looking_at(fwd, Vector3.UP)
	var d: Vector3 = bas.inverse() * Vector3(0.0, 0.0, -1.0)   # 世界的水平前方向 → 相机局部
	if abs(d.z) < 1e-9:
		return 0.5
	var ndc_y: float = (d.y / -d.z) / tan(deg_to_rad(cam_fov(i) * 0.5))
	return 0.5 - 0.5 * ndc_y

## L3 剖面总高 = 2·d·tan(fov/2)·(160/180)（与 MGMT_CAM 注释里的推导同一式）
static func crust_height(i: int) -> float:
	if i != L3:
		return 0.0
	return 2.0 * cam_dist(L3) * tan(deg_to_rad(cam_fov(L3) * 0.5)) * P.MGMT_SCREEN_SAFE

## 相机位置（给定该层的距离 d；过渡期传插值后的 d）。**view 与断言共用**
static func cam_pos_of(i: int, d: float) -> Vector3:
	if i == L3:
		# 剖面中心在 y=0，要让剖面占 20–180 行 ⇒ 相机抬到 (1−0.8889)/2 剖面高
		var ty: float = crust_height(L3) * (1.0 - P.MGMT_SCREEN_SAFE) * 0.5
		return Vector3(0.0, ty, d)
	if i == 0:
		return Vector3(0.0, 0.0, d)      # L0 正对球心
	return Vector3(0.0, d, 0.0)          # L1/L2 机高 = d

static func cam_position(i: int) -> Vector3:
	return cam_pos_of(i, cam_dist(i))

## 世界坐标 → 缓冲像素（320×180）。用于位拾取与「热区不重叠」断言，与渲染同一套基
static func project_to_buffer(i: int, world: Vector3, buf_w: float, buf_h: float) -> Vector2:
	var bas: Basis = Basis.looking_at(cam_forward(i), Vector3.UP)
	var rel: Vector3 = bas.inverse() * (world - cam_position(i))
	if rel.z > -1e-6:
		return Vector2(-9999.0, -9999.0)     # 在相机背后
	var hf: float = tan(deg_to_rad(cam_fov(i) * 0.5))
	var ndc_x: float = (rel.x / -rel.z) / (hf * (buf_w / buf_h))
	var ndc_y: float = (rel.y / -rel.z) / hf
	return Vector2((ndc_x * 0.5 + 0.5) * buf_w, (0.5 - ndc_y * 0.5) * buf_h)

# ---------------------------------------------------------------- 位几何（唯一出处）
## 缺陷 3 的修法：L0 三个环段位挂**固定外环平面**（不随球转），且环半径要满足两个硬条件
##   ① 3 个位在屏幕上都**露在球体剪影之外**（否则看着像被球挡住）
##   ② 3 个位都落在 HUD 中央安全带内（否则又被面板压住）
## 半径 0.75 时左右两个位的径向只有 51px、球剪影 48px ⇒ 标记贴着球边；
## 半径 0.82 + 倾角 40° 后径向 56px、x 偏移 52px（安全带边 60px），两条同时满足。
const L0_ORBIT_R: float = 0.82
const ORBIT_TILT_DEG: float = 40.0
## L1/L2 的位不是挂在相机脚下（0.5/0.3 处会落到视锥外），而是挂到地平线前方 2.0 处
const MCAM_FAR: float = 2.0

## 位在**舞台局部**的坐标（L0 已含外环倾斜；渲染 / 拾取 / 断言共用这一份）
static func slot_local_pos(l: int, i: int) -> Vector3:
	var az: float = deg_to_rad(float(P.SLOT_AZ_DEG[i]))
	match l:
		0:
			var zc: float = cos(az) * L0_ORBIT_R
			var t: float = deg_to_rad(ORBIT_TILT_DEG)
			# 外环绕 X 倾斜（平躺的环从正前方看是零宽的一条线）
			return Vector3(sin(az) * L0_ORBIT_R, -zc * sin(t), zc * cos(t))
		1:
			var x1: float = sin(az) * 0.70
			var z1: float = -MCAM_FAR
			var rr: float = P.MGMT_SURF_RADIUS
			var y1: float = sqrt(max(rr * rr - x1 * x1 - z1 * z1, 0.0)) - rr
			return Vector3(x1, y1, z1)
		2:
			return Vector3(sin(az) * 0.50, 0.008, -MCAM_FAR)
		_:
			# L3 剖面很薄：手填 0.06 会跑到面板底下（实测 x=88.7/231.3，被左右面板压住），
			# 所以按**目标缓冲 px**（112 / 160 / 208）反算世界 x
			var dz: float = cam_dist(L3) - 0.012
			var hf3: float = tan(deg_to_rad(cam_fov(L3) * 0.5))
			# v242：target_px 是按**设计空间 320 宽**写的，不能跟 P.BUFFER_W（现 960）混用——
			# 混用会让三个位偏到左侧面板底下（实测 x=37/53/69，安全带 98..220）
			const DESIGN_W: float = 320.0
			const DESIGN_H: float = 180.0
			var target_px: float = 160.0 + 48.0 * float(i - 8)
			var ndc: float = (target_px / DESIGN_W - 0.5) * 2.0
			var x3: float = ndc * hf3 * (DESIGN_W / DESIGN_H) * dz
			var c: float = crust_height(L3)
			var top: float = c * 0.5 - c * float(P.MGMT_BAND_FRAC[1])
			var bot: float = c * 0.5 - c * float(P.MGMT_BAND_FRAC[2])
			return Vector3(x3, (top + bot) * 0.5, 0.012)

## 位在**世界**的坐标（把 L1/L2 的 yaw 转进去；L0 的环固定、L3 的剖面固定，都不转）
static func slot_world_pos(yaw_v: float, l: int, i: int) -> Vector3:
	var p: Vector3 = slot_local_pos(l, i)
	if l == 1 or l == 2:
		var c: float = cos(yaw_v)
		var s: float = sin(yaw_v)
		return Vector3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c)
	return p


func snapshot() -> Dictionary:
	return {"layer": layer, "transitioning": transitioning, "t": t,
		"dist": dist(), "fov": fov(), "pitch": pitch(),
		"yaw": yaw, "pitch_off": pitch_off, "drag_count": drag_count}
