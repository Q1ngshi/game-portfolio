extends Node3D
## ============================================================================
## GalaxyView — 航行界面（v5 第三界面，界面枢纽）
## ----------------------------------------------------------------------------
## 这一屏只有一个信息：**我在转，我在往右走**。所以画面里只允许三样东西：
##   ① 银河（加色辉光带 + 三层视差星）
##   ② 一颗自转的星球（透视机位、轴倾 23.5°、有昼夜明暗）
##   ③ 「像导弹一样的空气流体」= 尾迹池：从球面沿轴正交圆喷出、被自转甩弯、向 −x 流走
## 两条出口（制作人 2026-10-30 描述的唯一流程）：
##   遭遇触发 → **画面向右 + 同期放大** → 敌星从右侧进画 → 定格对峙 → request(COMBAT)
##   点球     → **推轨坠入**（球面 148% 填满屏）→ request(MANAGE)——进去就是四层钻取
## 铁律
##   ① 本文件不持有 sim 副本；sim 由 game_root 注入，只读 + 只调 tick（航行态走 GD）
##   ② 自转是**视觉相位**（spin_phase），不回写 sim 的 spin_period；sim 是权威，view 是演出
##   ③ 演出期间**停 sim**（cinematic() 为真时 game_root / 本文件都不推进 sim）
##   ④ 球面材料走 shaders/planet_cel_lit.gdshader（v7：2–3 色带 cel 分级着色）。
##      它仍不写 ALBEDO、只出 EMISSION —— 本构建 reject `render_mode unshaded`（见踩坑档），
##      所以「光照」由着色器自己给，场景灯对球色零影响。星空/尾迹/光晕仍是 UNSHADED / ADD。
## ============================================================================

const PlanetArt = preload("res://src/view/planet_art.gd")
## v272：球外观唯一出处（和经营/战斗同一份 shader + 同一张云带贴图）
const PlanetLook = preload("res://src/view/planet_look.gd")
const P = preload("res://config/params.gd")
const CEL_SHADER = preload("res://shaders/planet_cel_lit.gdshader")
## v39：美术贴图（128×64 等距柱状）。缺失时**静默回落**程序噪声，不能白屏。
const ART_PLANETS := "res://assets/art/planets/"

func _art_tex(fname: String) -> Texture2D:
	var p: String = ART_PLANETS + fname
	if not ResourceLoader.exists(p):
		return null
	var t = load(p)
	return t as Texture2D

const SHOT_NONE: int = 0
const SHOT_ENGAGE: int = 1
const SHOT_DIVE: int = 2

var sim = null
var root_ref = null
var hud_ref = null
var audio_ref = null            # v11：音效出口（VS 定格那一下）

var cam: Camera3D
var light: DirectionalLight3D
var planet_pivot: Node3D
var planet_mat: ShaderMaterial = null
var _last_tint: Color = Color(-1, -1, -1)
var _last_absorbed: int = -1   # v201：吸收数变化时切母星贴图（0 纯色 / ≥1 细节图）
var planet_spin: Node3D
var enemy_root: Node3D              # 容器：位置由接敌演出驱动（四套外观都挂在它下面）
var enemy_variants: Array = []      # 每场一套 {node, spin, halo}，索引 = 遭遇号 [art-spec-v7 §二]
var enemy_variant: int = 0          # 当前显形的那套
var vs_played: bool = false         # VS 只播一次（C 段每帧都会走到判定，必须单次闸门）

var star_layers: Array = []        # 每层 {mm, node, z, speed, wpp, xs, ys}
var nebula_node: Node3D
var streaks: Array = []            # 池：{node, mat, age, life, vel, len, alive}

var spin_phase: float = 0.0
## v10 本体成长：航行态视觉半径 = 基准 0.62 × 档位系数（由 sim.body_spec() 给，view 不自己算档位）
var body_scale: float = 1.0
var cam_x: float = P.GALAXY_CAM_X
var cam_dist: float = P.GALAXY_CAM_DIST
var shot: int = SHOT_NONE
var shot_t: float = 0.0
var shot_fired: bool = false
var streak_t: float = 0.0
var _built: bool = false

# ============================ 构建 ============================
func _ready() -> void:
	add_to_group("galaxy_view")
	cam = Camera3D.new()
	cam.name = "GalaxyCamera"
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = P.GALAXY_CAM_FOV
	cam.near = 0.02
	cam.far = 400.0
	add_child(cam)
	_build_backdrop()
	_build_light()
	_build_planet()
	_build_enemy()
	_build_stars()
	_build_nebula()
	_build_streak_pool()
	visible = false                 # 三界面同时挂树，由 game_root 切 visible/current
	reset_cruise()

func bind_sim(p_sim) -> void:
	sim = p_sim

## 深空底：**必须有**。SubViewport 的默认清屏色是 Godot 的灰 #4C4C4C（不是黑），
## 战斗/经营界面各自有满屏背景板所以从没暴露，航行界面一空就整片发灰（第一版渲染就是这样）。
## 用 BoxMesh（不是 PlaneMesh，见踩坑档第 5 条），放在银河带之后（z 更负）、远平面之内。
func _build_backdrop() -> void:
	var back := MeshInstance3D.new()
	back.name = "DeepSpace"
	var bm := BoxMesh.new()
	bm.size = Vector3(150.0, 64.0, 0.1)
	back.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.020, 0.027, 0.055)        # #05070E
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	back.material_override = m
	back.position = Vector3(0.0, 0.0, -60.0)
	add_child(back)

func _build_light() -> void:
	light = DirectionalLight3D.new()
	light.name = "KeyLight"
	# 光从**左上侧**打来（用 look_at_from_position 定方向，别手算欧拉角）。
	# ⚠️ 光的 z 不能太靠前：v1 用 (−7, 5.2, 8) ≈ 正对相机 ⇒ 晨昏线压到剪影上，
	#    整个可见圆盘一起被照亮，球看着是**平贴的一张圆图**（看帧逮到）。z 压到 3.0 才有立体感。
	light.light_energy = 1.85
	light.shadow_enabled = false
	add_child(light)
	light.look_at_from_position(Vector3(-9.0, 5.5, 3.0), Vector3.ZERO, Vector3.UP)

## 星球贴图：在**球面上采 3D 噪声**（用经纬度反算单位球坐标），所以接缝天然无缝。
## 直接采 2D 噪声会有 180° 经线接缝（v1 就是这个坑），必须 3D。
## ⚠️ **不要 generate_mipmaps + NEAREST_WITH_MIPMAPS**：球面 32 段之间的 UV 导数会跳变，
##    相邻分段被采到不同 mip ⇒ 球面上出现一圈圈**经向竖条纹**（敌星身上特别明显，看帧逮到）。
##    像素画本来就该硬采样：去掉 mipmap，用 TEXTURE_FILTER_NEAREST。
## cfg 键：seed / freq / band / thr_hi / thr_lo / c_deep / c_mid / c_hi / c_hi2 / c_cap
func _planet_texture(cfg: Dictionary) -> ImageTexture:
	var w: int = 128
	var h: int = 64
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = int(cfg["seed"])
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.55
	var freq: float = float(cfg["freq"])
	var band: float = float(cfg["band"])
	var thr_hi: float = float(cfg["thr_hi"])
	var thr_lo: float = float(cfg["thr_lo"])
	var c_deep: Color = cfg["c_deep"]
	var c_mid: Color = cfg["c_mid"]
	var c_hi: Color = cfg["c_hi"]
	var c_hi2: Color = cfg["c_hi2"]
	var c_cap: Color = cfg["c_cap"]
	for y in range(h):
		var v: float = (float(y) + 0.5) / float(h)
		var phi: float = (v - 0.5) * PI
		for x in range(w):
			var u: float = (float(x) + 0.5) / float(w)
			var lam: float = u * TAU
			var nx: float = cos(phi) * cos(lam)
			var ny: float = sin(phi)
			var nz: float = cos(phi) * sin(lam)
			var n: float = noise.get_noise_3d(nx * freq, ny * freq, nz * freq)
			var ice: float = 0.425 + 0.03 * n
			var col: Color
			if abs(v - 0.5) > ice:
				col = c_cap
			elif n > thr_hi:
				col = c_hi.lerp(c_hi2, clamp((n - thr_hi) / (1.0 - thr_hi), 0.0, 1.0))
			elif n > thr_lo:
				col = c_mid
			else:
				col = c_deep.lerp(c_mid, clamp(-n / 0.45, 0.0, 1.0))
			# 纬向微暗带：让自转时球面上有「流动」参照物（纯噪声转起来会看成一团静止的斑）
			# band=0 表示不画带（敌星噪点本身够碎了，再叠带看着像贴图错）
			if band > 0.0:
				var k: float = 1.0 - 0.07 * abs(sin(v * PI * band))
				col = Color(col.r * k, col.g * k, col.b * k, 1.0)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

func _mk_planet_visual(radius: float, tex: Texture2D, tint: Color, halo_rgb: Color,
		rim := Color(0, 0, 0, 0)) -> Dictionary:
	var pivot := Node3D.new()
	pivot.rotation = Vector3(0.0, 0.0, -deg_to_rad(P.TILT_INIT))   # 轴倾 23.5°：自转轴可见地歪
	add_child(pivot)
	var spin := Node3D.new()
	pivot.add_child(spin)
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	var mi := MeshInstance3D.new()
	mi.name = "Planet"
	mi.mesh = sm
	# v272：材质走 PlanetLook（贴图 = 共用云带；城市灯只有航行界面开）
	var m: ShaderMaterial = PlanetLook.make_material(false, tint, true)
	_apply_cel(m, false, rim)
	mi.material_override = m
	spin.add_child(mi)
	# 大气光环：程序生成的环形渐变贴图贴在正对相机的方片上（无 fresnel shader 的替代品）
	# ⚠️ 必须挂 pivot（只绕 Z 倾），**不能挂 spin** —— 挂 spin 的话方片绕 Y 转到侧视就整块消失
	var halo := _halo_quad(radius * 3.05, halo_rgb)
	pivot.add_child(halo)
	halo.position = Vector3(0.0, 0.0, -radius * 0.06)
	return {"pivot": pivot, "spin": spin, "mesh": mi, "halo": halo}

## 把 P.cel_params() 一次性灌进材质：色带阈值/增益/边缘光的唯一出处是 params，
## 这里一个数都不写（改了 params 不用回来找）。颜色给的是 Vector3，见 params 注释。
## rim 非透明时覆盖边缘光色：敌星各配各的边（冰星不能镶橙边，见 params.cel_rim_from）
## v272：转调 PlanetLook —— 三个界面的 cel 参数与表面强度只有一份
func _apply_cel(m: ShaderMaterial, hostile: bool, rim: Color = Color(0, 0, 0, 0)) -> void:
	PlanetLook.apply_cel(m, hostile, rim)

## 剪影件用的平涂材质：碎片环/冰晶/蜂群都是小体块，受光会读成噪声，一律 unshaded
func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

## 环形光晕贴图：alpha 在 r=core 处最高，向内外各衰减 ⇒ 叠在球后面就是一圈大气辉光
## core 的换算（别拍脑袋写 0.74）：方片 size = 3.05R ⇒ 半宽 1.525R ⇒ 球剪影落在
##   r_norm = R/(1.525R) = 0.6557。取 0.68 ⇒ 光圈在 1.037R，刚好贴着大气层露在球外一圈。
##   v1 写的是 0.74 ⇒ 光圈跑到 1.13R（1.8 倍球半径），整颗球像被白甜甜圈框住（看帧逮到）。
func _halo_texture(rgb: Color, core: float, strength: float) -> ImageTexture:
	var s: int = 64
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var c: float = float(s) * 0.5
	for y in range(s):
		for x in range(s):
			var dx: float = (float(x) + 0.5 - c) / c
			var dy: float = (float(y) + 0.5 - c) / c
			var r: float = sqrt(dx * dx + dy * dy)
			var a: float = 0.0
			if r < 1.0:
				# 双高斯：inner 是大气层细环，outer 是外扩的散射
				var inner: float = exp(-pow((r - core) / 0.045, 2.0))
				var outer: float = exp(-pow((r - core) / 0.16, 2.0)) * 0.30
				a = (inner + outer) * (1.0 - r * r) * strength
			img.set_pixel(x, y, Color(rgb.r, rgb.g, rgb.b, clamp(a, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

func _halo_quad(size: float, rgb: Color) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.name = "Halo"
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _halo_texture(rgb, 0.68, 0.46)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	mi.material_override = m
	return mi

func _build_planet() -> void:
	var art_home: Texture2D = _art_tex("home.png")
	var tex := _planet_texture({
		"seed": 20261030, "freq": 1.30, "band": 3.0,
		"thr_hi": 0.150, "thr_lo": 0.045,
		"c_deep": Color(0.075, 0.170, 0.365),   # 深海
		"c_mid": Color(0.170, 0.395, 0.630),    # 浅海/海岸
		"c_hi": Color(0.200, 0.410, 0.300),     # 陆地基
		"c_hi2": Color(0.520, 0.640, 0.380),    # 陆地亮（草原/沙）
		"c_cap": Color(0.900, 0.940, 0.970),    # 极冠
	})
	# v49：母星是**纯色球**（按组成混色），不贴世界地图
	var tint: Color = Color(0.42, 0.35, 0.28)
	var rim: Color = Color(0.36, 0.62, 1.0)
	if sim != null and sim.has_method("planet_color"):
		tint = sim.planet_color()
	if sim != null and sim.has_method("core_color") and not sim.composition.is_empty():
		rim = sim.core_color()          # v58：外壳在外，内核色从边缘透出来
	# v201：V0 纯色 → V1 有纹理（吸收过至少 1 颗才换；0 颗时严格保持纯色）
	var home_tex: Texture2D = _solid_tex()
	if sim != null and PlanetArt.use_detail(int(sim.absorbed_count)):
		var dtex: ImageTexture = PlanetArt.load_detail(PlanetArt.dominant(sim.composition))
		if dtex != null:
			home_tex = dtex
	var v: Dictionary = _mk_planet_visual(P.GALAXY_PLANET_R, home_tex, tint, rim, rim)
	planet_pivot = v["pivot"]
	planet_spin = v["spin"]
	planet_mat = (v["mesh"] as MeshInstance3D).material_override as ShaderMaterial
	_last_tint = tint
	_last_absorbed = int(sim.absorbed_count) if sim != null else 0

## 敌星：**四场四套**（不是一场四色）—— 出场的必须是本场对手，不是「同一颗星换个色」
## [art-spec-v7 §二]。四套在 _ready 一次建好，接敌时只切 visibility：
## 演出中途 new MeshInstance 会掉帧、丢材质，还会让 2.4s 的三段镜头卡一下。
func _build_enemy() -> void:
	enemy_root = Node3D.new()
	enemy_root.name = "EnemyRoot"
	enemy_root.position = Vector3(P.GALAXY_ENEMY_X0, 0.0, 0.0)
	enemy_root.visible = false
	add_child(enemy_root)
	for i in range(P.ENCOUNTER_COUNT):
		enemy_variants.append(_mk_enemy_variant(i))
	_set_enemy_variant(0)

## 一套敌星：球（cel 材质，配色来自 P.ENCOUNTER_STYLE[i]）+ 大气光环 + 剪影件
func _mk_enemy_variant(i: int) -> Dictionary:
	var s: Dictionary = P.encounter_style(i)
	var node := Node3D.new()
	node.name = "Enemy%d" % i
	node.visible = false
	enemy_root.add_child(node)
	# 轴倾各不相同（−11° / −9° / −14° / −7°）：同屏两场也不至于像同一个模子
	var spin := Node3D.new()
	spin.rotation = Vector3(0.0, 0.0, deg_to_rad(-11.0 + 2.0 * float(i)))
	node.add_child(spin)
	var sm := SphereMesh.new()
	sm.radius = P.GALAXY_ENEMY_R
	sm.height = P.GALAXY_ENEMY_R * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = sm
	var m := ShaderMaterial.new()
	m.shader = CEL_SHADER
	# v55：优先用"材质贴图"（t1-t6 实拍可用），没有才回落到敌星贴图 / 程序噪声
	# v56：Kingdom 平涂——程序生成的三档硬边贴图（大特征能在 60px 读出来）
	var mkey: String = String(P.ENCOUNTER_MAT[i]) if i < P.ENCOUNTER_MAT.size() else "dust"
	m.set_shader_parameter("albedo_tex", _flat_planet_tex(mkey))
	m.set_shader_parameter("base_color", Color(1, 1, 1))   # 配色全在贴图里，不再叠 tint
	_apply_cel(m, false, P.cel_rim_for(i))   # v62 试验：敌星也用非敌对档（敌对档中心会出暗斑）
	mi.material_override = m
	spin.add_child(mi)
	# 光环：熔核那颗独大（3.20R），其余 3.05R —— 光晕尺寸本身就是识别信号
	var halo_scale: float = 3.20 if i == 2 else 3.05
	var halo := _halo_quad(P.GALAXY_ENEMY_R * halo_scale, s["halo"])
	spin.add_child(halo)
	halo.position = Vector3(0.0, 0.0, -P.GALAXY_ENEMY_R * 0.06)
	_add_silhouette(spin, node, s)
	return {"node": node, "spin": spin, "halo": halo}

## 剪影件（四选一，见 params §剪影件）：
##   spin  —— 跟着自转走的：碎片环、蜂群、尖刺（它们本来就在球面上/环绕球）
##   still —— **不跟着转的**：悬浮冰晶必须钉在球前方，否则自转把它转到球背后就整块消失
func _add_silhouette(spin: Node3D, still: Node3D, s: Dictionary) -> void:
	var r: float = P.GALAXY_ENEMY_R
	var ring_n: int = int(s["ring"])
	var shards: int = int(s["shards"])
	var spikes: int = int(s["spikes"])
	var belt: int = int(s["belt"])
	if ring_n > 0:
		# 碎片环：一圈**很薄**的近赤道环（0.08R 厚），只比球宽 44% ⇒ 读作「带环的星」。
		# 踩过的坑：第一版 inner/outer 1.46/1.60R 且绕 X 转 96°（= 环面几乎正对相机），
		# 渲出来是一只直径两倍于星的金色呼啦圈，把星整个框住、还压掉半边脸（看帧逮到）。
		var tm := TorusMesh.new()
		tm.inner_radius = r * 1.36
		tm.outer_radius = r * 1.44
		tm.rings = 48
		tm.ring_segments = 4
		var ring := MeshInstance3D.new()
		ring.name = "DebrisRing"
		ring.mesh = tm
		ring.material_override = _flat_mat((s["hi"] as Color).darkened(0.28))
		ring.rotation = Vector3(deg_to_rad(20.0), deg_to_rad(-12.0), deg_to_rad(-4.0))
		spin.add_child(ring)
	for k in range(shards):
		# 悬浮冰晶：三块细长晶撑在球外 1.28R，读作「冰壳 + 碎冰」
		# 尺寸踩过坑：首版 0.085R/0.26R 在 320×180 下只有 4 px，等于没长（看帧才发现）
		var sp := SphereMesh.new()
		sp.radius = r * 0.075
		sp.height = r * 0.240
		sp.radial_segments = 6
		sp.rings = 3
		var sh := MeshInstance3D.new()
		sh.name = "Shard%d" % k
		sh.mesh = sp
		sh.material_override = _flat_mat((s["hi2"] as Color).darkened(0.55))
		var a: float = TAU * float(k) / float(maxi(shards, 1)) + 0.40
		# 固定在球**前方**（z=+0.62R）：放到侧后方会被球本身遮掉 = 等于没长；
		# 横向 1.12R、纵向 ±0.55R ⇒ 三块冰晶落在球面左右上，剪影一眼看出是「碎冰壳」。
		sh.position = Vector3(cos(a) * r * 1.16, sin(a * 1.5) * r * 0.62, r * 0.86)
		sh.rotation = Vector3(deg_to_rad(28.0 * float(k)), 0.0, deg_to_rad(-22.0 + 18.0 * float(k)))
		still.add_child(sh)
	for k in range(spikes):
		# 熔核尖刺：半球上朝外插的锥体。剪影从「圆」变成「炸毛的圆」——
		# 这一场没有环/冰晶/蜂群，靠尖刺 + 最大光晕跟另外三场拉开（见 art-spec-v7 §二）
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = r * 0.095
		cm.height = r * 0.62
		cm.radial_segments = 6
		cm.rings = 1
		var spike := MeshInstance3D.new()
		spike.name = "Spike%d" % k
		spike.mesh = cm
		spike.material_override = _flat_mat((s["hi2"] as Color).lightened(0.10))
		var az: float = TAU * float(k) / float(spikes) + 0.35
		var el: float = deg_to_rad(24.0 + 18.0 * float(k % 3))
		var dir := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el)).normalized()
		# 锥体默认朝 +Y：用一组正交基把局部 Y 对到 dir（look_at 对 +Y 不适用）
		var side: Vector3 = dir.cross(Vector3.FORWARD)
		if side.length() < 0.01:
			side = dir.cross(Vector3.RIGHT)
		side = side.normalized()
		var fwd: Vector3 = side.cross(dir).normalized()
		# 基座落在球面外 1.02R ⇒ 尖端出到 1.33R（约 0.22 世界单位 ≈ 10 缓冲 px，看得见）
		spike.transform = Transform3D(Basis(side, dir, fwd), dir * r * 1.02)
		spin.add_child(spike)
	if belt > 0:
		var belt_node := Node3D.new()
		belt_node.name = "HiveBelt"
		spin.add_child(belt_node)
		for k in range(belt):
			var bx := BoxMesh.new()
			bx.size = Vector3.ONE * r * 0.090
			var cube := MeshInstance3D.new()
			cube.name = "Cube%d" % k
			cube.mesh = bx
			cube.material_override = _flat_mat((s["hi2"] as Color).lightened(0.06))
			var a2: float = TAU * float(k) / float(belt)
			# 1.30R + 起伏 0.16R：一圈贴着球的「机器带」，不是几块飘在画面上的绿方块
			cube.position = Vector3(cos(a2) * r * 1.30, sin(a2 * 3.0) * r * 0.16, sin(a2) * r * 1.30)
			cube.rotation = Vector3(0.0, a2, 0.0)
			belt_node.add_child(cube)

## 切到本场对手那套（只切可见性；索引越界钳到端点）
func _set_enemy_variant(i: int) -> void:
	if enemy_variants.is_empty():
		return
	var k: int = clampi(i, 0, enemy_variants.size() - 1)
	for j in range(enemy_variants.size()):
		var v: Dictionary = enemy_variants[j]
		(v["node"] as Node3D).visible = (j == k)
	enemy_variant = k

# ---------------------------- 星空 ----------------------------
## 每像素世界尺寸：wpp = 2·depth·tan(fov/2) / 缓冲高 —— 星点直径**恒等于 N 个缓冲像素**，
## 不随远近变大变小（像素画里星点必须是硬 1–2 px，不能是"远处的点"）
static func wpp_of(depth: float) -> float:
	return 2.0 * depth * tan(deg_to_rad(P.GALAXY_CAM_FOV * 0.5)) / float(P.BUFFER_H)

func _build_stars() -> void:
	for i in range(P.GALAXY_STAR_LAYERS):
		var z: float = float(P.GALAXY_STAR_Z[i])
		var depth: float = P.GALAXY_CAM_DIST - z
		var wpp: float = wpp_of(depth)
		var px: float = float(P.GALAXY_STAR_PX[i])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.instance_count = P.GALAXY_STAR_COUNT
		var q := QuadMesh.new()
		q.size = Vector2.ONE * px * wpp
		mm.mesh = q
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var node := MultiMeshInstance3D.new()
		node.name = "Stars%d" % i
		node.multimesh = mm
		node.material_override = mat        # ⚠️ 材质属于 node，不属于 MultiMesh（资源上没有这个属性）
		node.position = Vector3(0.0, 0.0, z)
		add_child(node)
		# 铺满 1.5 屏宽/高（相机只沿 x 平移，y 不动，所以 y 只需 1.2 屏）
		var half_h: float = depth * tan(deg_to_rad(P.GALAXY_CAM_FOV * 0.5))
		var half_w: float = half_h * 16.0 / 9.0
		var xs: Array = []
		var ys: Array = []
		var cols: Array = []
		for k in range(P.GALAXY_STAR_COUNT):
			xs.append(randf_range(-half_w * 1.5, half_w * 1.5))
			ys.append(randf_range(-half_h * 1.15, half_h * 1.15))
			# 亮度三分档 + 冷色偏移（像素星空靠"亮度档"出层次，不靠连续渐变）
			var r: float = randf()
			var c: Color
			if r > 0.90:
				c = Color(1.0, 0.96, 0.86, 1.0)
			elif r > 0.62:
				c = Color(0.80, 0.90, 1.0, 1.0)
			else:
				c = Color(0.48, 0.56, 0.74, 0.85)
			cols.append(c)
		star_layers.append({"mm": mm, "node": node, "z": z, "depth": depth, "wpp": wpp,
			"px": px, "speed": float(P.GALAXY_STAR_SPEED[i]),
			"xs": xs, "ys": ys, "cols": cols, "half_w": half_w, "half_h": half_h})
		_push_star_layer(star_layers[i])

func _push_star_layer(L: Dictionary) -> void:
	var mm: MultiMesh = L["mm"]
	var xs: Array = L["xs"]
	var ys: Array = L["ys"]
	var cols: Array = L["cols"]
	var node: MultiMeshInstance3D = L["node"]
	for k in range(xs.size()):
		var t := Transform3D(Basis.IDENTITY, Vector3(float(xs[k]) - node.position.x,
			float(ys[k]), 0.0))
		mm.set_instance_transform(k, t)
		mm.set_instance_color(k, cols[k])

## 星层漂移：整体 −x，出左边界就绕到右边界（**逐颗绕**，不是整层瞬移 ⇒ 不会跳）
func _tick_stars(dt: float) -> void:
	for i in range(star_layers.size()):
		var L: Dictionary = star_layers[i]
		var xs: Array = L["xs"]
		var ys: Array = L["ys"]
		var node: MultiMeshInstance3D = L["node"]
		var hw: float = L["half_w"]
		var hh: float = L["half_h"]
		var sp: float = L["speed"]
		var mm: MultiMesh = L["mm"]
		var d: float = sp * dt
		for k in range(xs.size()):
			var x: float = float(xs[k]) - d
			if x < -hw * 1.5:
				x += hw * 3.0
				ys[k] = randf_range(-hh * 1.15, hh * 1.15)   # 重掷 y：不然会看出同一条横带
			xs[k] = x
			var t := Transform3D(Basis.IDENTITY, Vector3(x - node.position.x, float(ys[k]), 0.0))
			mm.set_instance_transform(k, t)

# ---------------------------- 银河带 ----------------------------
## 「一片银河」：沿一条斜线撒 300 个加色辉光点，双尺度（细核 σ=1.4 / 宽晕 σ=4.5）。
## 不漂移 —— 银河在无穷远，跟相机同步平移（有视差反而不像银河像云）
func _build_nebula() -> void:
	nebula_node = Node3D.new()
	nebula_node.name = "Nebula"
	nebula_node.position = Vector3(0.0, 0.0, P.GALAXY_NEBULA_Z)
	add_child(nebula_node)
	var depth: float = P.GALAXY_CAM_DIST - P.GALAXY_NEBULA_Z
	var wpp: float = wpp_of(depth)
	var half_h: float = depth * tan(deg_to_rad(P.GALAXY_CAM_FOV * 0.5))
	var half_w: float = half_h * 16.0 / 9.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = P.GALAXY_NEBULA_COUNT
	var q := QuadMesh.new()
	q.size = Vector2.ONE * P.GALAXY_NEBULA_PX * wpp
	mm.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# 用程序生成的软圆点（硬方块叠不出云感）
	mat.albedo_texture = _dot_texture()
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	nebula_node.add_child(node)
	var slope: float = 0.34
	var base_y: float = -half_h * 0.22
	for k in range(P.GALAXY_NEBULA_COUNT):
		var x: float = randf_range(-half_w * 1.2, half_w * 1.2)
		var wide: bool = (k % 5) == 0
		var sigma: float = 4.6 if wide else 1.15
		var y: float = base_y + slope * x + _gauss() * sigma
		var tint: Color
		var r: float = randf()
		if wide:
			tint = Color(0.42, 0.30, 0.72, 0.075)          # 紫晕
		elif r > 0.72:
			tint = Color(0.56, 0.72, 1.0, 0.16)            # 蓝白核
		elif r > 0.36:
			tint = Color(0.36, 0.52, 0.92, 0.12)
		else:
			tint = Color(0.72, 0.42, 0.72, 0.10)           # 品红边
		mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, y, 0.0)))
		mm.set_instance_color(k, tint)

## 标准正态（Box–Muller 的极性法，拒绝重抽的那种）
func _gauss() -> float:
	var u: float = 0.0
	var v: float = 0.0
	var s: float = 0.0
	while true:
		u = randf() * 2.0 - 1.0
		v = randf() * 2.0 - 1.0
		s = u * u + v * v
		if s > 0.0 and s < 1.0:
			break
	return u * sqrt(-2.0 * log(s) / s)

func _dot_texture() -> ImageTexture:
	var s: int = 32
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var c: float = float(s) * 0.5
	for y in range(s):
		for x in range(s):
			var dx: float = (float(x) + 0.5 - c) / c
			var dy: float = (float(y) + 0.5 - c) / c
			var r2: float = dx * dx + dy * dy
			var a: float = 0.0
			if r2 < 1.0:
				a = pow(1.0 - r2, 2.2)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)

# ============================ 气流尾迹（「导弹」）============================
## 单位几何：机头朝 **−Z**（这样 look_at 直接指速度方向，不用手搓基向量），两段**纺锤**：
##   Nose = 圆台(0→1, h=0.42) z∈[−0.50,−0.08] ｜ Tail = 圆台(1→0.18, h=0.58) z∈[−0.08,+0.50]
##   最粗处偏前 8%（不是正中）⇒ 有"箭头"感，而不是一根两头对称的雪茄
##   ⇒ 整条长 1.0、半径 1.0，靠 node.scale = (thick, thick, len) 定形
## ⚠️ 演进记（两版都看帧否掉了，别再走回头路）：
##   v1 方盒 → 渲出来是**三块白板**：截面太肥（8 缓冲px / 球径 59 ≈ 14%）+ 没锥头 + 纯白过曝
##   v2 柱身+锥头 → 仍然读成"带斜头的白条"：6px 粗的柱子上一个 9px 的锥，在像素尺度根本看不见
##   v3 纺锤（当前）→ 全长连续收细，任何长度下都读得出"箭"，这才是"像导弹的空气流体"
func _build_streak_pool() -> void:
	for i in range(P.GALAXY_STREAK_POOL):
		var n := Node3D.new()
		n.name = "Streak%d" % i
		n.visible = false
		add_child(n)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(0.62, 0.92, 1.0, 0.0)
		n.add_child(_streak_part(m, 0.0, 1.0, 0.42, -0.29))    # 锥头（占前 42%）
		n.add_child(_streak_part(m, 1.0, 0.18, 0.58, 0.21))    # 收细的长尾
		streaks.append({"node": n, "mat": m, "age": 0.0, "life": 0.0,
			"vel": Vector3.ZERO, "len": 1.0, "alive": false, "hot": false})

## 一段（圆台）：top_radius 在 −Z 端、bottom_radius 在 +Z 端（绕 X 转 −90° 后 +Y→−Z）
func _streak_part(mat: StandardMaterial3D, r_top: float, r_bot: float,
		h: float, z: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	mi.position = Vector3(0.0, 0.0, z)
	return mi

## 返回池里一条空闲尾迹（Dictionary 是引用类型 ⇒ 改它就是改池里那条）；
## 池满返回空字典（**不能返回 null**：GDScript 会把 `var s = f()` 静态推成 null 类型，
## 后续 s["node"] 直接 Parse Error —— 这是踩过的坑，返回值类型必须显式写 Dictionary）
func _free_streak() -> Dictionary:
	for i in range(streaks.size()):
		var s: Dictionary = streaks[i]
		if not bool(s["alive"]):
			return s
	return {}

## 发射：θ = 自转相位 + 均布偏置 ⇒ 相邻尾迹在球面绕轴错开，整串读起来就是**螺旋**；
## 切向速度 = SPIN_FLING·ω·r ⇒ 尾迹被"甩"出侧弯，这是"一边自转一边前进"的唯一证据
func _spawn_streak() -> void:
	var s: Dictionary = _free_streak()
	if s.is_empty():
		return
	var th: float = spin_phase * 1.0 + float(randi() % 628) * 0.01
	# 发射半径带随机（1.02–1.24 R）：所有尾迹都从**同一个圆环**上冒出来时，
	# 整串会排成一条"台阶"（看帧逮到）；但散太开（1.55R）又会和球脱开、读不出"从球面吹出来"
	var r: float = planet_radius() * (1.02 + randf() * 0.22)
	var node: Node3D = s["node"]
	node.position = Vector3(0.0, cos(th) * r, sin(th) * r)
	var vt: float = P.GALAXY_SPIN_FLING * P.GALAXY_SPIN_VIS * r
	var spd: float = randf_range(P.GALAXY_STREAK_SPEED_MIN, P.GALAXY_STREAK_SPEED_MAX)
	var vel := Vector3(
		-spd,
		-sin(th) * vt + randf_range(-0.22, 0.22),   # 加一点竖向抖动，别让整组像刚体平移
		cos(th) * vt)
	s["vel"] = vel
	s["age"] = 0.0
	s["life"] = P.GALAXY_STREAK_LIFE * randf_range(0.82, 1.18)
	s["len"] = randf_range(P.GALAXY_STREAK_LEN_MIN, P.GALAXY_STREAK_LEN_MAX)
	s["alive"] = true
	# 三成"白热"、七成"青"——同一池里两档色温才有层次（全同色叠起来就是一坨白）
	s["hot"] = randf() < 0.20
	node.visible = true
	# ⚠️ 顺序：先 look_at 再写 scale。look_at 会重建 basis（非等比 scale 会被冲掉），
	#    反过来写就等于没写 —— 尾迹会全是等大的方块，"导弹"感全无
	node.scale = Vector3.ONE
	node.rotation = Vector3.ZERO
	node.look_at(node.global_position + vel, Vector3.UP)
	node.scale = Vector3(P.GALAXY_STREAK_THICK, P.GALAXY_STREAK_THICK, 0.10)
	var m: StandardMaterial3D = s["mat"]
	m.albedo_color = Color(0.62, 0.92, 1.0, 0.0)   # 出场 alpha=0，由 _tick_streaks 淡入

func _tick_streaks(dt: float) -> void:
	# 发射节奏：航行态恒定；接敌演出期间加密度（被打扰的气流）
	var rate: float = P.GALAXY_STREAK_RATE
	if shot == SHOT_ENGAGE:
		rate *= 1.9
	streak_t += dt
	var step: float = 1.0 / rate
	while streak_t >= step:
		streak_t -= step
		_spawn_streak()
	for i in range(streaks.size()):
		var s: Dictionary = streaks[i]
		if not bool(s["alive"]):
			continue
		var age: float = float(s["age"]) + dt
		var life: float = float(s["life"])
		if age >= life:
			s["alive"] = false
			(s["node"] as Node3D).visible = false
			continue
		s["age"] = age
		var node: Node3D = s["node"]
		var vel: Vector3 = s["vel"]
		node.position += vel * dt
		var k: float = age / life
		# 形状：出生 0.12s 内从短拉伸开（导弹出膛），之后匀速；半径随寿命收细
		var grow: float = clamp(age / 0.12, 0.0, 1.0)
		var thin: float = P.GALAXY_STREAK_THICK * (1.0 - 0.55 * k)
		node.scale = Vector3(thin, thin, float(s["len"]) * (0.28 + 0.72 * grow))
		# 亮度：进场 0.10s 淡入，后 45% 淡出（加色混合下 alpha 掉就是余烬熄灭）
		var a: float = 1.0
		if age < 0.10:
			a = age / 0.10
		elif k > 0.55:
			a = 1.0 - (k - 0.55) / 0.45
		var m: StandardMaterial3D = s["mat"]
		var base: Color = Color(0.88, 0.97, 1.0) if bool(s["hot"]) else Color(0.42, 0.86, 1.0)
		m.albedo_color = Color(base.r, base.g, base.b, clamp(a, 0.0, 1.0) * 0.62)

# ============================ 每帧 ============================
func tick(dt: float) -> void:
	if dt <= 0.0 or not is_finite(dt):
		return
	_advance_shot(dt)
	# 演出期间停 sim：2.4s 的接敌镜头里让敌 AI 白打两发说不过去
	if shot == SHOT_NONE:
		if P.GALAXY_TICK_SIM and sim != null:
			sim.tick(dt)
			_drain_events()
	# v8：视觉漂移跟着时间倍率走（"看得到时间在快进"是播控的一部分）。
	# 上限 8×：100× 也把星空拉成白糊就只剩噪声了；下限 0.25×：0.1× 时几乎静帧也不像卡死。
	var vs: float = 1.0 if sim == null else clampf(sim.time_scale(), 0.25, P.GALAXY_TIME_VIS_MAX)
	# v10：环段数 → 球变大（整颗 pivot 缩放，光晕/贴图一起长，相机不动）
	if sim != null:
		var spec: Dictionary = sim.body_spec()
		body_scale = float(spec["galaxy_scale"])
		planet_pivot.scale = Vector3.ONE * body_scale
	# v154：母星颜色跟着组成走（开局选物质 / 后面吸收都会变色）
	if planet_mat != null and sim != null and sim.has_method("planet_color"):
		var want: Color = sim.planet_color()
		if not want.is_equal_approx(_last_tint):
			planet_mat.set_shader_parameter("base_color", want)
			_last_tint = want
		# v201：吸收第 1 颗起，母星长出地形（0 颗时严格纯色）
		var ab: int = int(sim.absorbed_count)
		if ab != _last_absorbed:
			_last_absorbed = ab
			var nt: Texture2D = _solid_tex()
			if PlanetArt.use_detail(ab):
				var dtex: ImageTexture = PlanetArt.load_detail(PlanetArt.dominant(sim.composition))
				if dtex != null:
					nt = dtex
			planet_mat.set_shader_parameter("albedo_tex", nt)
	spin_phase += P.GALAXY_SPIN_VIS * dt * vs
	planet_spin.rotation = Vector3(0.0, spin_phase, 0.0)
	# 敌星：自转比我们慢一档，四套相位/轴倾各错开一档（连看两场也不像同一颗星在转）
	for j in range(enemy_variants.size()):
		var v: Dictionary = enemy_variants[j]
		var sp: Node3D = v["spin"]
		sp.rotation = Vector3(0.0,
			spin_phase * (0.62 + 0.05 * float(j)) + 1.1 + 0.70 * float(j),
			deg_to_rad(-11.0 + 2.0 * float(j)))
		var belt_node: Node = sp.get_node_or_null("HiveBelt")
		if belt_node != null:
			(belt_node as Node3D).rotation = Vector3(0.0, -spin_phase * 0.90, 0.0)   # 蜂群反向绕行
	_tick_stars(dt * vs)
	_tick_streaks(dt * vs)
	_update_camera()
	# 本场对手变了（自动迎战 / 手动迎战都会改 sim.battle_index）→ 敌星外观跟上
	var want: int = 0 if sim == null else int(sim.battle_index)
	if want != enemy_variant:
		_set_enemy_variant(want)
	# 到点自动迎战（sim 在 _tick_manage 里自己切了战斗模式）→ 起接敌演出
	if shot == SHOT_NONE and sim != null and sim.is_combat():
		begin_engage()

func _drain_events() -> void:
	var evs: Array = sim.drain_events()
	for i in range(evs.size()):
		var ev: Dictionary = evs[i]
		if String(ev["type"]) == "encounter":
			if hud_ref != null and hud_ref.has_method("set_status"):
				hud_ref.set_status("遭遇：%s ｜ 画面右移接敌" % String(ev["name"]))

func _update_camera() -> void:
	cam.position = Vector3(cam_x, 0.0, cam_dist)
	cam.look_at(Vector3(cam_x, 0.0, 0.0), Vector3.UP)

# ============================ 演出：接敌 / 下潜 ============================
func cinematic() -> bool:
	return shot != SHOT_NONE

func engage_running() -> bool:
	return shot == SHOT_ENGAGE

## 回港：从战斗/经营回来时复位到巡航机位（否则会留在上一场的终帧）
func reset_cruise() -> void:
	shot = SHOT_NONE
	shot_t = 0.0
	shot_fired = false
	vs_played = false
	cam_x = P.GALAXY_CAM_X
	cam_dist = P.GALAXY_CAM_DIST
	enemy_root.visible = false
	enemy_root.position = Vector3(P.GALAXY_ENEMY_X0, 0.0, 0.0)
	_update_camera()

## 接敌演出（2.4s 三段）：
##   A 0→1.10s   cam.x 0.88→2.05 且 dist 5.20→3.90  ← 「画面向右 + 同时放大」
##   B 1.10→1.90s dist 3.90→3.20 且 敌星 6.80→3.30 ← 「引出敌人」
##   C 1.90→2.40s 定格对峙                          ← 「然后开始战斗」
func begin_engage() -> bool:
	if shot != SHOT_NONE:
		return false
	shot = SHOT_ENGAGE
	shot_t = 0.0
	shot_fired = false
	vs_played = false
	_set_enemy_variant(0 if sim == null else int(sim.battle_index))
	enemy_root.visible = true
	enemy_root.position = Vector3(P.GALAXY_ENEMY_X0, 0.0, 0.0)
	return true

## 接敌定格那一刻播「星舵 VS 本场对手」。文案只从 P.vs_line() 取 —— view 不拼字符串。
## （v6 之前 hud.show_vs 一个调用点都没有：字样做出来了，但没有任何演出放它出来。）
func _play_vs() -> void:
	if audio_ref != null:
		audio_ref.play_sfx("engage")
	if hud_ref == null or not hud_ref.has_method("show_vs_text"):
		return
	hud_ref.show_vs_text(P.vs_line(0 if sim == null else int(sim.battle_index)))

## 下潜演出（1.1s 加速坠入）
func begin_dive() -> bool:
	if shot != SHOT_NONE:
		return false
	shot = SHOT_DIVE
	shot_t = 0.0
	shot_fired = false
	return true

func _advance_shot(dt: float) -> void:
	if shot == SHOT_NONE:
		return
	shot_t += dt
	if shot == SHOT_ENGAGE:
		var a_end: float = 1.10
		var b_end: float = P.GALAXY_ENGAGE_SEC - P.GALAXY_HOLD_SEC
		if shot_t <= a_end:
			var k: float = _ease_io(shot_t / a_end)
			cam_x = lerpf(P.GALAXY_CAM_X, P.GALAXY_ENGAGE_PAN_X, k)
			cam_dist = lerpf(P.GALAXY_CAM_DIST, P.GALAXY_ENGAGE_ZOOM_MID, k)
		elif shot_t <= b_end:
			var k2: float = _ease_out((shot_t - a_end) / (b_end - a_end))
			cam_dist = lerpf(P.GALAXY_ENGAGE_ZOOM_MID, P.GALAXY_ENGAGE_ZOOM_END, k2)
			enemy_root.position = Vector3(lerpf(P.GALAXY_ENEMY_X0, P.GALAXY_ENEMY_X1, k2), 0.0, 0.0)
		else:
			cam_dist = P.GALAXY_ENGAGE_ZOOM_END
			enemy_root.position = Vector3(P.GALAXY_ENEMY_X1, 0.0, 0.0)
			# C 段定格第一帧：播 VS。必须有单次闸门 —— 这一段每帧都会走进来
			if not vs_played:
				vs_played = true
				_play_vs()
		if shot_t >= P.GALAXY_ENGAGE_SEC and not shot_fired:
			shot_fired = true
			if root_ref != null and root_ref.has_method("galaxy_engage_ready"):
				root_ref.galaxy_engage_ready()
	else:
		var d: float = P.GALAXY_DIVE_SEC
		var e: float = _ease_in(clamp(shot_t / d, 0.0, 1.0))
		cam_dist = lerpf(P.GALAXY_CAM_DIST, P.GALAXY_DIVE_DIST, e)
		cam_x = lerpf(P.GALAXY_CAM_X, P.GALAXY_DIVE_CAM_X, e)
		if shot_t >= d and not shot_fired:
			shot_fired = true
			if root_ref != null and root_ref.has_method("galaxy_dive_ready"):
				root_ref.galaxy_dive_ready()

static func _ease_io(x: float) -> float:
	var t: float = clamp(x, 0.0, 1.0)
	if t < 0.5:
		return 4.0 * t * t * t
	var f: float = -2.0 * t + 2.0
	return 1.0 - (f * f * f) / 2.0

static func _ease_in(x: float) -> float:
	var t: float = clamp(x, 0.0, 1.0)
	return t * t * t

static func _ease_out(x: float) -> float:
	var t: float = clamp(x, 0.0, 1.0)
	var f: float = 1.0 - t
	return 1.0 - f * f * f

# ============================ 输入（坐标已由 game_root 转成缓冲 px）============================
## 点球判定：解析射线 vs 球（不用物理引擎）。半径 ×1.15 略放宽 —— 玩家点的是"那颗球"，
## 不是它精确的剪影（像素缩放下差 2–3 px 很正常，卡死判定会让 40% 的点击白按）
func hit_planet(buf_pos: Vector2) -> bool:
	if cam == null:
		return false
	var vp: Vector2 = get_viewport().size
	var sp := Vector2(buf_pos.x * vp.x / float(P.BUFFER_W), buf_pos.y * vp.y / float(P.BUFFER_H))
	var o: Vector3 = cam.project_ray_origin(sp)
	var d: Vector3 = cam.project_ray_normal(sp)
	var c := Vector3(0.0, 0.0, 0.0)
	var rad: float = planet_radius() * 1.15
	var oc: Vector3 = o - c
	var b: float = oc.dot(d)
	var cc: float = oc.dot(oc) - rad * rad
	var disc: float = b * b - cc
	if disc < 0.0:
		return false
	return (-b - sqrt(disc)) > 0.0 or (-b + sqrt(disc)) > 0.0

## 球心在缓冲 px 的投影位置（HUD 画"点击提示"用，也便于断言取景）
func planet_screen_pos() -> Vector2:
	if cam == null:
		return Vector2.ZERO
	var vp: Vector2 = get_viewport().size
	var p: Vector2 = cam.unproject_position(Vector3.ZERO)
	return Vector2(p.x * float(P.BUFFER_W) / vp.x, p.y * float(P.BUFFER_H) / vp.y)

## 当前航行态球半径（世界单位）。点球判定、取景断言、尾迹发射半径都用它，
## 绝不能再用常量 GALAXY_PLANET_R —— 球会长大，写死就会出现"点不中"和"尾迹从球心里冒出来"
func planet_radius() -> float:
	return P.GALAXY_PLANET_R * body_scale

## 星球在屏上的直径（缓冲 px）—— 取景的唯一数值证据，断言直接比它
func planet_screen_px() -> float:
	if cam == null:
		return 0.0
	var vp: Vector2 = get_viewport().size
	var rr: float = planet_radius()
	var a: Vector2 = cam.unproject_position(Vector3(0.0, rr, 0.0))
	var b: Vector2 = cam.unproject_position(Vector3(0.0, -rr, 0.0))
	return abs(a.y - b.y) * float(P.BUFFER_H) / vp.y

func snapshot() -> Dictionary:
	return {"shot": shot, "t": shot_t, "cam_x": cam_x, "cam_dist": cam_dist,
		"spin": spin_phase, "enemy_visible": enemy_root.visible,
		"enemy_variant": enemy_variant, "vs_played": vs_played, "engaged": shot_fired}


## 纯白 1×1 贴图：乘上 base_color 就是一颗纯色球（母星用）
func _solid_tex() -> ImageTexture:
	var img := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	return ImageTexture.create_from_image(img)

## Kingdom 平涂（v56）：128×64 程序贴图。三档硬边 + 一个大特征。
## 为什么不用 AI 材质：60px 的球上材质会变噪点，大色块反而读得清。
func _flat_planet_tex(key: String) -> ImageTexture:
	var pal: Dictionary = P.FLAT_PALETTES.get(key, P.FLAT_PALETTES["dust"])
	var base: Color = pal["base"]
	var dark: Color = pal["dark"]
	var light: Color = pal["light"]
	var feat: String = String(pal["feature"])
	var w: int = P.FLAT_TEX_W
	var h: int = P.FLAT_TEX_H
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			img.set_pixel(x, y, base)
	var cx: int = int(w / 2)
	match feat:
		"rift":
			# 厚裂谷：暗带 26px + 橙色熔岩芯 9px，两次大弯（不是细锯齿）
			_band(img, int(h * 0.58), 26, dark, 0.035, 10.0)
			_band(img, int(h * 0.58), 9, light, 0.035, 10.0)
			_band(img, int(h * 0.24), 10, dark, 0.022, 7.0)
		"cracks":
			# 冰板：三大块暗面 + 亮边（块状，不是线）
			for k in range(3):
				var px: int = cx + int(w * (-0.30 + 0.28 * float(k)))
				var py: int = int(h * (0.34 + 0.20 * float(k % 2)))
				_ellipse(img, px, py, int(w * 0.12), int(h * 0.20), dark)
				_ellipse(img, px, py - int(h * 0.04), int(w * 0.10), int(h * 0.14), base)
			_band(img, int(h * 0.86), 6, light, 0.02, 6.0)
		"continents":
			# 两块大陆：暗海岸线 + 亮陆地
			_ellipse(img, cx - int(w * 0.22), int(h * 0.52), int(w * 0.14), int(h * 0.26), dark)
			_ellipse(img, cx - int(w * 0.22), int(h * 0.52), int(w * 0.12), int(h * 0.22), light)
			_ellipse(img, cx + int(w * 0.28), int(h * 0.40), int(w * 0.07), int(h * 0.13), dark)
			_ellipse(img, cx + int(w * 0.28), int(h * 0.40), int(w * 0.055), int(h * 0.10), light)
		"dunes":
			_band(img, int(h * 0.40), 22, light, 0.02, 12.0)
			_band(img, int(h * 0.68), 18, dark, 0.016, 9.0)
		"blobs":
			for k in range(4):
				var bx: int = cx + int(w * (-0.32 + 0.20 * float(k)))
				var by: int = int(h * (0.35 + 0.12 * float(k % 3)))
				_ellipse(img, bx, by, int(w * 0.08), int(h * 0.16), light if k % 2 == 0 else dark)
		_:
			for x in range(0, w, 16):
				for y in range(h):
					_put(img, x, y, dark)
			for y in range(0, h, 16):
				for x in range(w):
					_put(img, x, y, dark)
			_ellipse(img, cx, int(h * 0.5), int(w * 0.08), int(h * 0.16), light)
	# 两极：顶部亮带（球上读作极冠）
	for y in range(0, 5):
		for x in range(w):
			_put(img, x, y, light)
	return ImageTexture.create_from_image(img)


## 厚横带：带正弦起伏，用于裂谷/沙丘（比 1px 折线读得清得多）
func _band(img: Image, y0: int, thick: int, c: Color, freq: float, amp: float) -> void:
	var w: int = img.get_width()
	for x in range(w):
		var off: int = int(round(amp * sin(float(x) * freq)))
		for d in range(thick):
			_put(img, x, y0 + off + d, c)

func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	img.set_pixel(x, y, c)


func _put_ring(img: Image, cx: int, cy: int, r: int, c: Color) -> void:
	for k in range(64):
		var a: float = TAU * float(k) / 64.0
		_put(img, int(round(float(cx) + cos(a) * float(r))),
			int(round(float(cy) + sin(a) * float(r))), c)


func _draw_blobs(img: Image, c: Color, count: int, scale: float) -> void:
	for i in range(count):
		var cx: float = float((i * 37 + 11) % img.get_width())
		var cy: float = float(((i * 23 + 7) % img.get_height()))
		var r: float = (4.0 + float((i * 13) % 7)) * scale
		var yy: int = int(cy - r)
		while float(yy) <= cy + r:
			var half: float = sqrt(maxf(0.0, r * r - (float(yy) - cy) * (float(yy) - cy)))
			var xx: int = int(cx - half)
			while float(xx) <= cx + half:
				_put(img, xx, yy, c)
				xx += 1
			yy += 1

## 主特征：固定在 u≈0.5，保证转过来就是它
func _draw_main_feature(img: Image, feat: String, base: Color, dark: Color, light: Color) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: int = int(w / 2)
	match feat:
		"continents", "blobs":
			_ellipse(img, cx, int(h * 0.5), int(w * 0.13), int(h * 0.26), light)
			_ellipse(img, cx + int(w * 0.16), int(h * 0.42), int(w * 0.07), int(h * 0.14), light)
		"cracks":
			for k in range(3):
				var yy: int = int(h * 0.5) + k * 9 - 9
				for x in range(cx - int(w * 0.16), cx + int(w * 0.16)):
					var wy: int = yy + int(round(4.0 * sin(float(x) * 0.35)))
					_put(img, x, wy, dark)
					_put(img, x, wy + 1, dark)
		"grid":
			for x in range(cx - 20, cx + 21, 10):
				for y in range(h):
					_put(img, x, y, dark)
			_ellipse(img, cx, int(h * 0.5), 14, 10, light)
		_:
			_ellipse(img, cx, int(h * 0.5), int(w * 0.14), int(h * 0.06), light)
			for x in range(cx - int(w * 0.14), cx + int(w * 0.14)):
				var wy2: int = int(h * 0.72) + int(round(3.0 * sin(float(x) * 0.3)))
				_put(img, x, wy2, base)


func _ellipse(img: Image, cx: int, cy: int, rx: int, ry: int, c: Color) -> void:
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var dx: float = float(x - cx) / maxf(1.0, float(rx))
			var dy: float = float(y - cy) / maxf(1.0, float(ry))
			if dx * dx + dy * dy <= 1.0:
				_put(img, x, y, c)

## 调试：把某场敌星挪到母星旁边并显形（用来单独看敌星外观）
func debug_show_enemy(i: int) -> void:
	if enemy_root == null or enemy_variants.is_empty():
		return
	_set_enemy_variant(clampi(i, 0, enemy_variants.size() - 1))
	enemy_root.visible = true
	enemy_root.position = Vector3(P.GALAXY_PLANET_R * 3.2, 0.0, 0.0)
