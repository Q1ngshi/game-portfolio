extends Node3D
## ============================================================================
## ManagementView — 经营界面根节点（独立 Scene 实例，与战斗界面同时挂树）
## ----------------------------------------------------------------------------
## 职责
##   ① 搭四层舞台（L0 圆轨道 / L1 近轨道 / L2 地表 / L3 地下），**全部纯色占位**
##   ② 一台**透视**相机，按 ManagementLayers 的四层参数逐级下潜
##   ③ 双击射线命中主体 → drill()；右键/ESC → surface()；左键拖拽 → 转球
##   ④ 建造位占位：位标记 10×10、建筑 12×12、热区 16×16（缓冲 px，随层反算世界尺寸）
## 铁律
##   本文件**不写 sim 权威状态**；只读 sim 的 economy / schedule / player，只调 cmd_*。
##   转球只改"演出相位"（Scene 节点旋转），不改 sim 的自转周期。
## 分层纪律：view 不持有 sim 的副本，sim 由 game_root 注入（两个界面共享同一实例）
## ============================================================================

const P = preload("res://config/params.gd")
const MgmtLayers = preload("res://src/view/management_layers.gd")
## v269：这两张是**烘好明暗的贴图**（tools/mgmt_textures.py 生成），
## 不走实时着色 —— 经营界面只有四层静态舞台，烘进去更快也更可控。
const PLANET_TEX_PATH := "res://assets/management/planet_l0.png"
const GROUND_TEX_PATH := "res://assets/management/ground_l1.png"
## v272：球外观唯一出处（和航行/战斗同一份 shader + 同一张云带贴图）
const PlanetLook = preload("res://src/view/planet_look.gd")
## v269：两层背景板换成贴图（L0 星空 / L1 天空渐变），否则就是一块死黑
const STARS_TEX_PATH := "res://assets/management/stars_l0.png"
const SKY_TEX_PATH := "res://assets/management/sky_l1.png"

var sim = null
var layers = null
var cam: Camera3D
var bg: MeshInstance3D
var stages: Array = []          # 四层舞台根节点
var slot_nodes: Array = []      # 10 个位标记（每个挂在自己的舞台里）
var slot_mats: Array = []
var slot_hot: Array = []        # 每个位的世界坐标（用于注释/调试，不做物理）
var spin_roots: Array = []      # 会被拖球旋转的节点（L1/L2 的位环；L0 外环固定不转）
var l0_plane: Node3D = null     # L0 固定外环平面（环段位挂这里，不随球转 ⇒ 3 段永不被球遮住）
var l0_planet: Node3D = null    # L0 星球本体（v271：它会自己转，和拖球无关）
var l0_mat: ShaderMaterial = null
var _last_home_tint: Color = Color(0, 0, 0, 0)
var _flat_applied: bool = false
var sel_slot: int = -1          # 当前选中的位（-1 = 未选）；点击位标记或用 1–0 键盘选中
var _stage_built: bool = false

# ---- 逐层舞台常量（占位几何；数值都从 P 派生，见每处注释） ----
## v271：L0 星球自转速度（弧度/秒）。0.10 ≈ 63 秒一圈 —— 看 10 秒就能看出云带在走，
## 又不至于转到眼晕。木星其实 10 小时一圈，这颗是按"看得舒服"定的，不是物理值。
## 拿不到 sim 时的兜底色（正常跑起来走 _home_tint()）
const L0_TINT: Color = Color(0.62, 0.52, 0.38)

const L0_SPIN_RPS: float = 0.10
## 初始相位：让大陆/风暴斑一开始就朝镜头，不要起手对着"空海面"
const L0_SPIN_PHASE: float = -0.85

const CRUST_H: float = 0.1422   # L3 剖面总高 = 2×0.22×tan20°×(160/180)，见 MGMT_CAM 注释
const L1_HEIGHT: float = 0.500  # L1 机高（= MGMT_CAM[1].dist：相机到曲面顶点的距离）
const L2_HEIGHT: float = 0.300  # L2 机高（= MGMT_CAM[2].dist）
const SKY_FAR: float = 60.0     # 远景板距离（任何 fov 下都铺满）
const SKY_FAR2: float = 4500.0  # L2 天空板距离（必须在地面远边之外，见 _build_l2）
const GROUND_DEPTH: float = 4200.0   # L2 地面纵深（远边逼近真地平线，见 _build_l2 注释）
## L1/L2 的位挂在「地平线前方」而不是相机脚下：相机近乎水平看出去时，
## 0.5/0.3 处的位落在视锥外（垂直半 fov 只有 22.5°/25°），必须放到 2.0 远处的地面/曲面上。
const MCAM_FAR: float = MgmtLayers.MCAM_FAR

func _ready() -> void:
	add_to_group("mgmt_view")
	layers = MgmtLayers.new(0)
	cam = Camera3D.new()
	cam.name = "MgmtCamera"
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.near = 0.01
	cam.far = 30000.0            # L2 地面铺到 4190 深 + 天空板在 4500（远平面必须够远）
	add_child(cam)
	_build_stages()
	_sync(0.0)

func bind_sim(p_sim) -> void:
	sim = p_sim

func bind_layers(p_layers) -> void:
	if p_layers != null:
		layers = p_layers

## 开发/验收用：瞬移到指定层（不起 600ms 过场），给渲帧脚本用
func set_layer_instant(i: int) -> void:
	layers = MgmtLayers.new(i)
	_sync(0.0)

# ============================ 搭舞台（纯色占位，BoxMesh 无朝向歧义）============================
func _box(parent: Node3D, size: Vector3, color: Color, pos: Vector3, name_hint: String = "") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if name_hint != "":
		m.name = name_hint
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m

## 远景板：每个舞台一张，尺寸按最远距离 + 最宽 fov 反算，保证任何层都不露清屏色
## 读生成出来的 PNG（没有 .import，ResourceLoader 会当作不存在）
func _load_png(res_path: String) -> Texture2D:
	var p: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(p):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(p)
	if bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return null
	return ImageTexture.create_from_image(img)


## v272：母星本色（和航行界面 galaxy_view 用同一个 getter，保证是同一颗星的颜色）
func _home_tint() -> Color:
	if sim != null and sim.has_method("planet_color"):
		return sim.visual_planet_color()
	return L0_TINT


func _build_backdrop(parent: Node3D, color: Color, tex_path: String = "", tiled: bool = false) -> void:
	var h: float = 2.0 * SKY_FAR * tan(deg_to_rad(35.0)) + 8.0
	var b: MeshInstance3D = _box(parent, Vector3(h * 2.0, h, 0.02), color, Vector3(0.0, 0.0, -SKY_FAR), "Backdrop")
	if tex_path == "":
		return
	var tex: Texture2D = _load_png(tex_path)
	if tex == null:
		return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 1.0, 1.0)
	m.albedo_texture = tex
	if tiled:
		# 星空要平铺：不铺就是几颗被拉成大团的方块（第一次渲染就是这样）
		m.texture_repeat = true
		m.uv1_scale = Vector3(6.0, 4.0, 1.0)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.texture_repeat = tiled
	b.material_override = m

func _build_stages() -> void:
	if _stage_built:
		return
	_stage_built = true
	for i in range(P.MGMT_LAYER_COUNT):
		var root := Node3D.new()
		root.name = "Stage%d" % i
		root.visible = (i == 0)
		add_child(root)
		stages.append(root)
		match i:
			0: _build_l0(root)
			1: _build_l1(root)
			2: _build_l2(root)
			3: _build_l3(root)
	_build_slot_markers()

## L0 圆轨道：整球居中（占屏高 53.3%）+ 半径 0.82 的外环 + 3 个环段位
## ⚠️ 外环必须**绕 X 轴倾斜 40°**：
##   ① Torus 默认躺在 XZ 平面，从 +Z 正对着看就是一条零宽的线（与「背景板平躺」同一个坑）
##   ② 环段位要露在球剪影外、又要落在 HUD 中央安全带内 —— 两个条件把半径/倾角夹死了，
##      推导见 MgmtLayers.L0_ORBIT_R 注释
func _build_l0(root: Node3D) -> void:
	_build_backdrop(root, Color(0.031, 0.043, 0.078), STARS_TEX_PATH, true)   # 星点（平铺）
	var sm := SphereMesh.new()
	sm.radius = P.R
	sm.height = P.R * 2.0
	var ball := MeshInstance3D.new(); ball.name = "Planet"; ball.mesh = sm
	# v269：纯色球 → 着色星球（复用星图的 planet_cel_lit：明暗带、云带、极冠）
	# v272：和航行/战斗同一份材质；底色 = 母星本色（三个界面看的是同一颗星）
	l0_mat = PlanetLook.make_material(false, _home_tint(), false)
	_last_home_tint = _home_tint()
	ball.material_override = l0_mat
	ball.rotation.y = L0_SPIN_PHASE
	root.add_child(ball)
	l0_planet = ball

	# 大气光晕：略大一点、背面剔除、加色 —— 只在球边缘露一圈
	var halo := MeshInstance3D.new(); halo.name = "Halo"
	var hm := SphereMesh.new()
	hm.radius = P.R * 1.035
	hm.height = P.R * 2.07
	halo.mesh = hm
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hmat.albedo_color = Color(0.30, 0.46, 0.85, 0.16)
	hmat.cull_mode = BaseMaterial3D.CULL_FRONT          # 只画背面 ⇒ 球前后各一圈薄边
	halo.material_override = hmat
	root.add_child(halo)
	var ring_root := Node3D.new()
	ring_root.name = "OrbitPlane"
	ring_root.rotation = Vector3(deg_to_rad(MgmtLayers.ORBIT_TILT_DEG), 0.0, 0.0)
	root.add_child(ring_root)
	l0_plane = ring_root
	var ring := MeshInstance3D.new(); ring.name = "OrbitRing"
	var tm := TorusMesh.new()
	# v271：环从"两道实心细环"改成**一条很淡的带**（木星环那样，几乎只是一根线）
	tm.inner_radius = MgmtLayers.L0_ORBIT_R - 0.004
	tm.outer_radius = MgmtLayers.L0_ORBIT_R + 0.004
	ring.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.72, 0.66, 0.58, 0.42)     # 暖灰、半透 —— 一条，不是两道
	ring.material_override = rmat
	ring_root.add_child(ring)
	var spin := Node3D.new(); spin.name = "Spin0"; ring_root.add_child(spin)
	spin_roots.append(spin)

## L1 近轨道：R=20 的曲面（顶在 y=0）+ 护盾半球罩 + 2 个护盾位
func _build_l1(root: Node3D) -> void:
	_build_backdrop(root, Color(0.031, 0.043, 0.078), SKY_TEX_PATH)     # 上深蓝下暖雾
	var dome := SphereMesh.new()
	dome.radius = P.MGMT_SURF_RADIUS
	dome.height = P.MGMT_SURF_RADIUS * 2.0
	var d := MeshInstance3D.new(); d.name = "SurfaceDome"; d.mesh = dome
	# v269：纯色球顶 → 近暗远亮的地表贴图（近处暗、地平线暖）
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(1.0, 1.0, 1.0)
	var gtex: Texture2D = _load_png(GROUND_TEX_PATH)
	if gtex != null:
		dm.albedo_texture = gtex
	else:
		dm.albedo_color = Color(1.0, 0.82, 0.40)
	d.material_override = dm
	d.position = Vector3(0.0, -P.MGMT_SURF_RADIUS, 0.0)          # 顶点落在 y=0
	root.add_child(d)
	# 护盾罩：美术给的是半径 72 缓冲px 的半球。占位用**压扁的球**（半球感）+ 半透色
	# 不能用一个 0.3 的方盒 —— 相机在 y=0.5 俯视时方盒会糊成一块错位矩形（第一版渲染就是这样）
	var dome2 := SphereMesh.new()
	dome2.radius = 0.34
	dome2.height = 0.24
	var sh := MeshInstance3D.new(); sh.name = "ShieldDome"; sh.mesh = dome2
	var shmat := StandardMaterial3D.new()
	shmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shmat.albedo_color = Color(0.71, 0.55, 1.0)
	shmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shmat.albedo_color.a = 0.35
	sh.material_override = shmat
	sh.position = Vector3(0.0, 0.02, -1.2)
	root.add_child(sh)
	# v269：罩体换加色混，并在它脚下加一圈"能量底座"、顶上一点高光
	shmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shmat.albedo_color = Color(0.66, 0.50, 1.0, 0.28)
	var base := MeshInstance3D.new(); base.name = "ShieldBase"
	var bt := TorusMesh.new()
	bt.inner_radius = 0.300
	bt.outer_radius = 0.318
	base.mesh = bt
	var bmat2 := StandardMaterial3D.new()
	bmat2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat2.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat2.albedo_color = Color(0.66, 0.58, 0.95, 0.26)
	base.material_override = bmat2
	base.position = Vector3(0.0, 0.0, -1.2)
	root.add_child(base)
	# （v269 实验：原本这里放了个"顶端高光"小球，贴在相机前面渲染成一个白团，删掉）
	var spin := Node3D.new(); spin.name = "Spin1"; root.add_child(spin)
	spin_roots.append(spin)

## L2 地表：地面（顶面 y=0，**一直铺到远平面**）+ 两条天空色带（硬切，禁渐变）+ 2 个电厂位
## ⚠️ 缺陷 2 的根因：地面板只有 160 深时，画面里看到的是**板的远边**（150 处）而不是真地平线，
##    实测 60.69% 而断言算的是 60.0%。改成把地面铺到 4200 深，远边角差降到 0.004°，实测才收敛。
func _build_l2(root: Node3D) -> void:
	var l2d: float = MgmtLayers.cam_dist(2)
	var pf: float = MgmtLayers.cam_pitch(2)               # −5.33°（抬头）
	var hf: float = deg_to_rad(MgmtLayers.cam_fov(2) * 0.5)
	var D: float = SKY_FAR2
	var aim_y: float = l2d + D * tan(deg_to_rad(-pf))     # 视线在 D 处的世界 y
	# 天空在 30% 行（y=54/180）处硬切：目标行 → ndc_y = 2×(0.5−row)，再换算成 D 处的世界 y
	# ⚠️ 用 0.5−row 会得到 40% 行（像素实测 288/720），必须乘 2 才是真 ndc
	var ndc_split: float = 2.0 * (0.5 - 0.30)
	var split_y: float = aim_y + D * tan(atan(ndc_split * tan(hf)))
	var lo_bot: float = aim_y - 3000.0
	_box(root, Vector3(20000.0, split_y - lo_bot, 0.02), Color(0.106, 0.133, 0.200),
		Vector3(0.0, (split_y + lo_bot) * 0.5, -D), "SkyLower")       # #1B2233
	_box(root, Vector3(20000.0, 3000.0, 0.04), Color(0.055, 0.078, 0.125),
		Vector3(0.0, split_y + 1500.0, -D), "SkyUpper")               # #0E1420
	# 地面：顶面在 y=0，纵深 4200（近边 +10、远边 −4190），远边逼近真地平线
	_box(root, Vector3(800.0, 0.02, GROUND_DEPTH), Color(0.235, 0.267, 0.322),
		Vector3(0.0, -0.01, 10.0 - GROUND_DEPTH * 0.5), "Ground")     # #3C4452
	var spin := Node3D.new(); spin.name = "Spin2"; root.add_child(spin)
	spin_roots.append(spin)

## L3 地下：剖面 4 带（21–60 / 61–108 / 109–152 / 153–180 行）+ 3 个矿塔位
func _build_l3(root: Node3D) -> void:
	_build_backdrop(root, Color(0.106, 0.133, 0.200))
	# 带色（美术给的 4 带主色）
	var cols: Array = [Color(0.369, 0.408, 0.471),   # 带1 表土 #5E6878
		Color(0.235, 0.267, 0.322),                   # 带2 岩层 #3C4452
		Color(0.165, 0.204, 0.282),                   # 带3 矿脉带 #2A3448
		Color(0.494, 0.161, 0.063)]                   # 带4 地热 #7E2910
	# 带边界取 CRUST_H 的 25% / 55% / 82.5%（对 20–180 行）
	var fracs: Array = [0.0]
	fracs.append_array(P.MGMT_BAND_FRAC)
	fracs.append(1.0)
	for b in range(4):
		var top: float = CRUST_H * 0.5 - CRUST_H * float(fracs[b])
		var bot: float = CRUST_H * 0.5 - CRUST_H * float(fracs[b + 1])
		var h: float = top - bot
		var cy: float = (top + bot) * 0.5
		_box(root, Vector3(0.40, h, 0.02), cols[b], Vector3(0.0, cy, 0.0), "Band%d" % (b + 1))
	# 地平缝（剖面顶的细亮线）
	_box(root, Vector3(0.40, 0.002, 0.03), Color(0.90, 0.93, 0.97),
		Vector3(0.0, CRUST_H * 0.5 + 0.002, 0.0), "HorizonSeam")
	var spin := Node3D.new(); spin.name = "Spin3"; root.add_child(spin)
	spin_roots.append(spin)

# ============================ 建造位占位（10 个）============================
## 世界尺寸 = 缓冲px × 每像素世界单位；每像素 = 2·depth·tan(fov/2)/180 [art-spec §二]
## ⚠️ 这里的 depth 是**相机到该位的真实深度**，不是层的 cam_dist：
##    L1/L2 的位挂在远处地平线附近（0.5/0.3 处会落到视锥外，第一版渲染就是这么丢的）。
func wpp_at(depth: float, layer_i: int) -> float:
	var f: float = deg_to_rad(MgmtLayers.cam_fov(layer_i) * 0.5)
	return 2.0 * depth * tan(f) / float(P.BUFFER_H)

func _marker_depth(l: int) -> float:
	if l == 0:
		return MgmtLayers.cam_dist(0)
	if l == 1 or l == 2:
		return MCAM_FAR          # 地平线附近的位（见 MCAM_FAR 注释）
	return MgmtLayers.cam_dist(3)

func _build_slot_markers() -> void:
	for i in range(P.SLOT_COUNT):
		var l: int = int(P.SLOT_LAYER[i])
		var wpp: float = wpp_at(_marker_depth(l), l)
		var root: Node3D = stages[l]
		var spin: Node3D = spin_roots[l]
		if l == 0:
			# 缺陷 3：环段位挂**固定外环平面**——拖球只转球、不转环 ⇒ 3 段全可见（制作人裁决）
			spin = l0_plane
		var holder := Node3D.new()
		holder.name = "Slot%d" % (i + 1)
		spin.add_child(holder)
		holder.position = _slot_local_pos(l, i)
		# 位标记 10×10（四层恒等，不缩不压扁 [art-spec §二 结论 3]）
		var mk := _box(holder, Vector3(10.0 * wpp, 10.0 * wpp, 10.0 * wpp),
			Color(0.29, 0.33, 0.41), Vector3.ZERO, "Marker")
		slot_nodes.append(mk)
		slot_mats.append(mk.material_override)
		# 点击热区 16×16（视觉外扩 2px；占位期不画，只记尺寸）
		slot_hot.append(16.0 * wpp)
		holder.visible = false

## 位在本层舞台内的局部坐标
## ⚠️ 真正的几何在 **MgmtLayers.slot_local_pos**（渲染 / 拾取 / 断言三方共用一份），
##    这里只做转调，不要再抄一遍数字
func _slot_local_pos(l: int, i: int) -> Vector3:
	return MgmtLayers.slot_local_pos(l, i)

# ============================ 每帧 ============================
## 只推进层状态机与相机；sim 的 tick 由 game_root 决定（共享实例，别重复 tick）
func tick(dt: float) -> void:
	if layers == null:
		return
	layers.tick(dt)
	_sync(dt)

func _sync(dt: float) -> void:
	if layers == null or cam == null:
		return
	var l: int = layers.to_layer if layers.is_transitioning() else layers.layer
	var prev_l: int = layers.from_layer if layers.is_transitioning() else layers.layer
	# 过渡中两层同时可见（交叉淡化的最简写法：都显示，靠相机运动读"钻下去"）
	for i in range(stages.size()):
		var vis: bool = (i == l) or (layers.is_transitioning() and i == prev_l)
		stages[i].visible = vis
	# 拖球：L1/L2 的位环随 yaw 转；**L0 外环固定**（环段位不随球转 ⇒ 3 段全可见）；L3 剖面固定
	for k in range(spin_roots.size()):
		if k == 0 or k == 3:
			spin_roots[k].rotation = Vector3.ZERO
		else:
			spin_roots[k].rotation = Vector3(layers.pitch_off, layers.yaw, 0.0)
	# v271：L0 星球自己转（和拖球无关；拖球转的是外层 spin_roots）
	if l0_planet != null:
		l0_planet.rotation.y += L0_SPIN_RPS * dt
	# v275：纯色模式开关可能在视图建好之后才被 CLI 打开 → 这里保证生效
	if l0_mat != null and _flat_applied != PlanetLook.FLAT_MODE:
		_flat_applied = PlanetLook.FLAT_MODE
		PlanetLook.apply_mode(l0_mat)
	# v272：母星组成变了 → 底色跟着变（和航行/战斗同步）
	if l0_mat != null:
		var ht: Color = _home_tint()
		if ht != _last_home_tint:
			_last_home_tint = ht
			PlanetLook.set_tint(l0_mat, ht)
	_place_camera()
	_sync_slots()

func _place_camera() -> void:
	var l: int = layers.to_layer if layers.is_transitioning() else layers.layer
	var d: float = layers.dist()
	var pit: float = deg_to_rad(layers.pitch())
	cam.fov = layers.fov()
	# 位置与朝向都走 MgmtLayers 的同一套函数（断言/拾取/渲染三方不会各算一套）
	cam.position = MgmtLayers.cam_pos_of(l, d)
	cam.look_at(cam.position + Vector3(0.0, -10.0 * sin(pit), -10.0 * cos(pit)), Vector3.UP)

## 位标记可见性 = 本层 + （L3 恒可见；其余看可见半球）
func _sync_slots() -> void:
	if sim == null:
		return
	var e = sim.economy
	var l: int = layers.layer
	for i in range(slot_nodes.size()):
		var holder: Node3D = slot_nodes[i].get_parent()
		if int(P.SLOT_LAYER[i]) != l:
			holder.visible = false
			continue
		var front: bool = (l == 3) or layers.slot_visible(i)
		holder.visible = front
		if not front:
			continue
		var s: Dictionary = e.slots[i]
		var col: Color = Color(0.29, 0.33, 0.41)                  # 空位 #4A5468
		var kind: int = int(s["kind"])
		if kind == P.B_RING:
			col = Color(0.55, 0.59, 0.67)                        # #8C97AC
		elif kind == P.B_SHIELD:
			col = Color(0.71, 0.55, 1.0)                         # #B58CFF
		elif kind == P.B_POWER:
			col = Color(0.35, 0.78, 1.0)                         # #58C7FF
		elif kind == P.B_MINE:
			col = Color(0.91, 0.64, 0.24)                        # #E8A33D
		if float(s["remaining_gd"]) > 0.0:
			col = col * 0.45                                     # 施工中压暗一档
		if i == sel_slot:
			col = col.lerp(Color(1.0, 0.95, 0.70), 0.55)         # 选中：提亮（缺陷 5 的点击反馈）
		slot_mats[i].albedo_color = col
		var lv: int = int(s["level"])
		var sc: float = 1.0 + 0.15 * float(lv - 1 if lv > 1 else 0)
		slot_nodes[i].scale = Vector3(sc, sc, sc)

# ============================ 输入（由 game_root 转发，坐标已转成缓冲 px）============================
## 双击：射线命中主体才算深入（球体 / 地面 / 剖面），点在空白处不下潜
func drill_at(buf_pos: Vector2) -> bool:
	if layers == null or layers.input_locked():
		return false
	if layers.is_bottom():
		return false
	if not _hit_subject(buf_pos):
		return false
	return layers.drill()

func surface() -> bool:
	if layers == null:
		return false
	return layers.surface()

## 拖球：零 GD、零冷却、无限次 [design-v4-layers §3.3]
func drag(dx: float, dy: float) -> void:
	if layers == null or layers.input_locked():
		return
	layers.drag(dx, dy)

# ---- 射线检测（不依赖物理引擎：解析求交，够用且零节点开销）----
func _ray(buf_pos: Vector2) -> Dictionary:
	var vp: Vector2 = get_viewport().size
	var sp := Vector2(buf_pos.x * vp.x / float(P.BUFFER_W), buf_pos.y * vp.y / float(P.BUFFER_H))
	var o: Vector3 = cam.project_ray_origin(sp)
	var d: Vector3 = cam.project_ray_normal(sp)
	return {"o": o, "d": d}

func _hit_subject(buf_pos: Vector2) -> bool:
	var r: Dictionary = _ray(buf_pos)
	var o: Vector3 = r["o"]
	var d: Vector3 = r["d"]
	var l: int = layers.layer
	if l == 0 or l == 1:
		# 射线 vs 球（L1 的曲面半径 20，等价于"命中地面"）
		var rad: float = P.R if l == 0 else P.MGMT_SURF_RADIUS
		var c := Vector3(0.0, 0.0, 0.0) if l == 0 else Vector3(0.0, -P.MGMT_SURF_RADIUS, 0.0)
		var oc: Vector3 = o - c
		var b: float = oc.dot(d)
		var cc: float = oc.dot(oc) - rad * rad
		var disc: float = b * b - cc
		return disc >= 0.0 and (-b + sqrt(disc)) > 0.0
	# L2：射线 vs 地面 y=0
	if abs(d.y) < 1e-6:
		return false
	var t: float = -o.y / d.y
	return t > 0.0

# ---- 位拾取（缺陷 5）：热区 16×16 缓冲 px [art-spec §二 结论 3] ----
## 位的屏幕坐标（缓冲像素）；返回 (-9999,-9999) 表示本层不可见/不在屏幕内
func slot_screen_pos(i: int) -> Vector2:
	if layers == null or i < 0 or i >= slot_nodes.size():
		return Vector2(-9999.0, -9999.0)
	if int(P.SLOT_LAYER[i]) != layers.layer:
		return Vector2(-9999.0, -9999.0)
	var holder: Node3D = slot_nodes[i].get_parent()
	if holder == null or not holder.is_visible_in_tree():
		return Vector2(-9999.0, -9999.0)
	return MgmtLayers.project_to_buffer(layers.layer, holder.global_position,
		float(P.BUFFER_W), float(P.BUFFER_H))

## 返回点击命中的位号（-1 = 没点中）。热区 16×16 ⇒ 半径 8 缓冲 px
func pick_slot(buf_pos: Vector2) -> int:
	if layers == null:
		return -1
	var best: int = -1
	var best_d: float = P.SPT_HOTAREA_PX * 0.5
	for i in range(slot_nodes.size()):
		var sp: Vector2 = slot_screen_pos(i)
		if sp.x < -9000.0:
			continue
		var dd: float = sp.distance_to(buf_pos)
		if dd <= best_d:
			best_d = dd
			best = i
	return best

## 缺陷 5：选中高亮（键盘 1–0 与鼠标点击共用；换层后由 HUD 自动改选本层第一个位）
func set_selected_slot(i: int) -> void:
	sel_slot = i
	_sync_slots()

# ============================ 对 HUD 的只读门面 ============================
func layer_index() -> int:
	return layers.layer if layers != null else 0

func layer_label() -> String:
	return layers.layer_name() if layers != null else ""

func is_manage() -> bool:
	return true

func can_order_slot(i: int) -> bool:
	return layers != null and layers.slot_orderable(i)

func build_gd_left() -> float:
	if sim == null:
		return 0.0
	var used: float = sim.clock.gd_time - sim.schedule.build_gd_consumed()
	var left: float = P.BUILD_GD_AVAIL - used
	return left if left > 0.0 else 0.0

## 预警条内容（任意层都能看到）[design-v4-layers §4.1]
func warn_text() -> String:
	if sim == null:
		return ""
	var pi: int = sim.schedule.pending_index
	if pi >= 0:
		var c: Dictionary = sim.schedule.avoid_cost(pi)
		return "⚠ 遭遇 %d/%d：%s INT %d ｜ M%d E%d I%d ｜ 双击球体无效，请选迎战或规避" % [
			pi + 1, P.ENCOUNTER_COUNT, String(P.ENCOUNTER_NAMES[pi]),
			int(sim.schedule.enemy_int(pi)), int(c["m"]), int(c["e"]), int(c["i"])]
	return ""
