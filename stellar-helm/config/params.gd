extends RefCounted
## ============================================================================
## 星舵 STELLAR HELM — 唯一参数表 (config 层)
## ----------------------------------------------------------------------------
## 规则：本文件是**全部数值的物理出处**。src/sim / src/view 一律从 P.XXX 读取，
##       业务代码里不许出现魔法数字。
## 每项后的 [§] = 出处；本轮数值唯一出处 = docs/design-v4-mvs-tuning.md（下称「数值档」）
##   以及 docs/00-总纲-v4-convergence.md（下称「总纲」，含 §2.4 勘误）
## 本轮已清空全部 TODO 占位，逐项落真值。
## ============================================================================

# ============================ 战斗层空间 [总纲 §5.3] ============================
## 框尺寸重设（缺陷修复 v4.1：几何修复，不动平衡）——推导过程：
##   相机正交 size=4.8（KEEP_HEIGHT）⇒ 可见 8.5333 × 4.8000（16:9）
##   约束「框**外沿**占屏宽/高 ≤ 92%」⇒ 外高 ≤4.416、外宽 ≤7.8507
##   外沿 = 内壁 + 2×WALL_THICK(0.4) ⇒ 内高 ≤3.616、内宽 ≤7.0507
##   取整成正好 16:9：内壁 6.40 × 3.60 ⇒ WALL_HX=3.20 / WALL_HY=1.80
##   校验：外沿 7.20 × 4.40 ⇒ 占屏宽 84.4% / 高 91.7%（均 ≤92%）；球径 1.2 = 屏高 25%
const WALL_HX: float = 3.20           # 墙内壁半宽（内壁 6.40）[总纲 §5.3 口径 · 本轮按占屏反推]
const WALL_HY: float = 1.80           # 墙内壁半高（内壁 3.60）[总纲 §5.3 口径 · 本轮按占屏反推]
const WALL_THICK: float = 0.4          # 墙厚 [§5.3]
const WALL_Z: float = -1.1             # 墙后移量（永不遮挡球）[§5.3]
const BG_Z: float = -2.0                # 背景板深度（在墙更后）[白模]
const GAP_BALL: float = 0.12           # 球面与墙内壁间隙 [§5.3]
const R: float = 0.6                   # 球半径 [§5.3]
const CRUISE: float = 3.0               # 巡航速度 [§5.3]
const SPEED_FLOOR: float = 1.5          # 最低速度下限（白模实证）[白模]
const SLAM_SPEED: float = 32.0          # 狂顶爆发速度 [§5.3]
## 墙体受力门槛：**冲击量纲 ρv²**，不是速度。[总纲 §2.4 勘误]
## 45 = 6²×1.25 —— 默认密度下与白模（速度门槛 6.0）逐帧等价；ρ=0.60/v=32 → 614 也过线
const WALL_IMPACT_MIN: float = 45.0
const CAMERA_SIZE_COMBAT: float = 4.8   # 正交 size 战斗层 [§5.3]
const CAMERA_SIZE_MIN: float = 3.0      # 战斗界面滚轮下限（只此一处缩放，无分层逻辑）
const CAMERA_SIZE_MAX: float = 8.0      # 战斗界面滚轮上限 [白模]
## 内部分辨率倍数（v52）：1 = 320×180（默认，断言按这个口径）；
## 验证 2× 时用 --buffer=2（只改 SubViewport，不动断言的坐标口径）
const BUFFER_SCALE: int = 3
const BUFFER_W: int = 320 * BUFFER_SCALE   # SubViewport 缓冲宽 [§5.3]
const BUFFER_H: int = 180 * BUFFER_SCALE   # SubViewport 缓冲高 [§5.3]

# ==================== v4.2 两个独立界面 + 四层钻取 [总纲 §2.1 / §2.2] ====================
## 战斗界面与经营界面是**两个独立 Scene 实例**，同时挂树，按开关切 visible / 相机 current。
## 界面切换 600ms easeInOutCubic，期间 sim 暂停、输入锁定、不可取消 [总纲 §2.1 / §2.2.1]。
const INTERFACE_SWITCH_SEC: float = 0.600
## v294：切换时的横向推镜（视差）——让"轨道切入"真的有位移感，而不只是暗边扫过
##   单位是相机 view-space（h_offset）；0 = 关掉
const CAM_PUSH_AMP: float = 0.42
const LAYER_DRILL_SEC: float = 0.600     # 层钻取 600ms（同上曲线）[总纲 §2.2]
const MGMT_LAYER_COUNT: int = 4
const MGMT_LAYER_NAMES: Array = ["L0 圆轨道", "L1 近轨道", "L2 地表", "L3 地下"]

## 四层透视相机（经营界面**不再正交**）。「dist」= 相机到**本层主体**的距离：
##   L0 → 球心；L1 → 曲面顶点；L2 → 地表；L3 → 剖面。四层严格单调下潜（4.24>0.50>0.30>0.22）。
## pitch = 俯角（正 = 低头），fov = 垂直视角。逐项推导（HUD 美术给的画面占比是硬约束）：
##   L0 球占屏高 53.3%：α=asin(R/dist)=asin(0.6/4.24)=8.135°，tanα/tan(15°)=0.5336 ✓
##   L1 地平弧落在 y=128（=71.1% 行）：曲面 R=MGMT_SURF_R、机高 0.50 ⇒ 垂角
##      90−asin(20/20.5)=12.66°；要 21.1% 半高 ⇒ tan(12.66−p)=0.422×tan(22.5°) ⇒ p=2.74°
##   L2 地平线落在 y=108（=60.0% 行，即中心**下方** 10%）：平面的地平线恒在视平线（仰角 0），
##      要它落到中心下方就必须**抬头** 5.33°（pitch 为负 = 仰角）⇒ tan(5.33°)/tan(25°)=0.2 ✓
##      后果：地面只占底部 40%（=72 行），天空 60%（=108 行），与美术给的 108/72 硬切完全一致
##   L3 四带 21/61/109/153：剖面占 20–180 行（160/180=0.8889 屏高），
##      总高 = 2×0.22×tan(20°)×0.8889 = 0.1424，带边界取 25%/55%/82.5%
const MGMT_CAM: Array = [
	{"dist": 4.240, "fov": 30.0, "pitch": 0.00},
	{"dist": 0.500, "fov": 45.0, "pitch": 2.74},
	{"dist": 0.300, "fov": 50.0, "pitch": -5.33},
	{"dist": 0.220, "fov": 40.0, "pitch": 0.00},
]
const MGMT_SURF_RADIUS: float = 20.0     # L1 曲面半径（决定地平弧垂角，见上）
const MGMT_BAND_FRAC: Array = [0.25, 0.55, 0.825]   # L3 带边界（对 20–180 行的比例）
const MGMT_SCREEN_SAFE: float = 0.8889   # 剖面/主体占屏高比例（160/180）

## 手动拖球：左键拖拽 → 绕 Y 轴累计旋转，**零 GD、零冷却、无限次** [design-v4-layers §3.3]
const DRAG_SENS: float = 0.010           # 每像素多少弧度
const DRAG_PITCH_MAX: float = 0.30       # X 轴小幅允许（弧度）
## 建造位视觉尺寸（美术硬规则，缓冲 px）[art-spec-v4-mgmt-layers §二]
const SPT_MARKER_PX: int = 10            # 位标记 10×10（四层恒等）
const SPT_BUILDING_PX: int = 12          # 建筑 sprite 12×12
const SPT_HOTAREA_PX: int = 16           # 点击热区 16×16

# ======================= 三参数（战斗/经营的共用轴）[总纲 §2.3] =======================
const TILT_MIN: float = 0.0             # 轴倾角下限 [总纲 §2.3]
const TILT_MAX: float = 90.0            # 轴倾角上限 [总纲 §2.3]
const TILT_INIT: float = 23.5           # 初始倾角 [§2.3 / 数值档 §5.1 算例基准]
const SPIN_MIN_H: float = 4.0           # 自转周期下限 [总纲 §2.3]
const SPIN_MAX_H: float = 96.0          # 自转周期上限 [总纲 §2.3]
const SPIN_INIT_H: float = 24.0         # 初始自转 [总纲 §2.3 / 数值档 §3.2 基准 h=24]
const RHO_MIN: float = 0.60             # 密度下限 [总纲 §2.3]
const RHO_MAX: float = 2.40             # 密度上限 [总纲 §2.3]
const RHO_INIT: float = 1.00            # 初始密度（数值档 §2.1 明写「初值 1.00」）
const RHO_STEP: float = 0.01            # 密度步长 [数值档 §2.1]
const TILT_WEAK_BAND_MULT: float = 1.35 # 薄弱带命中伤害 ×1.35 [总纲 §2.3]
const SPIN_BASE_OMEGA: float = 0.7      # 自转视觉基速（白模 SPIN_BASE）[白模]

# ==================== 密度五轴（数值档 §2.1 六条公式，逐式落地）====================
## IMPACT = K_IMP × ρ × v² —— 冲击值（无量纲读数），用于狂顶自伤/敌伤 [数值档 §2.1]
const K_IMP: float = 0.0100
## KNOCKBACK_U = K_KB × v / ρ —— 被击退距离（世界单位）[数值档 §2.1]
const K_KB: float = 0.0450
## MINING_MULT = 0.85 + 0.15ρ —— 采掘倍率 [数值档 §2.1]
const MINING_A: float = 0.85
const MINING_B: float = 0.15
## BUILD_MULT = 0.75 + 0.25ρ —— 建造时间倍率（>1 = 更慢）[数值档 §2.1]
const BUILD_MULT_A: float = 0.75
const BUILD_MULT_B: float = 0.25
## INERTIA = 0.55 + 0.45ρ —— 惯性系数（启动/停止/自转调整共用）[数值档 §2.1]
const INERTIA_A: float = 0.55
const INERTIA_B: float = 0.45
## K_SLING = 0.80 + 0.20ρ —— 引力弹弓伤害系数 [数值档 §2.1]
const K_SLING_A: float = 0.80
const K_SLING_B: float = 0.20
## T_START_S = 0.60 × INERTIA（静止→CRUISE）[数值档 §2.1]
const T_START_K: float = 0.60
## T_STOP_S = 2.29 × INERTIA（SLAM 32→CRUISE 3）—— 取代白模 SPEED_DECAY=14 [数值档 §2.1]
const T_STOP_K: float = 2.29
## SPIN_RAMP_GD = 30.0 × INERTIA（拧自转滑块到位耗时）[数值档 §2.1]
const SPIN_RAMP_K: float = 30.0
## 弹力（白模「弹力」滑块 = 同轴反向表达，保留以复现白模手感）[白模 / 总纲 §2.3 注]
const RHO_BOUNCE_A: float = 1.20
const RHO_BOUNCE_B: float = 0.40
const RHO_BOUNCE_MIN: float = 0.30
const RHO_BOUNCE_MAX: float = 0.95

# ============================ 狂顶边界代价 [数值档 §5.1 / §5.5] ============================
const SLAM_SELF_INT_MULT: float = 0.30   # 自伤 = 0.30 × IMPACT [数值档 §2.1 / §5.1]
const SLAM_FOE_INT_MULT: float = 0.70    # 命中敌球 = 0.70 × IMPACT [数值档 §2.1 / §5.1]
const SLAM_HARDSTOP_SEC: float = 1.2     # 1.2s 硬直：禁一切下令与前摇 [数值档 §5.1 / §5.5]
const SLAM_CD_SEC: float = 4.0           # 4.0s 冷却 [数值档 §5.1]
const SLAM_EXTRA_IMPACT: float = 18.0    # IMPACT ≥18 额外自伤 [数值档 §5.1]
const SLAM_EXTRA_SELF_INT: float = 4.0   # 额外自伤 4 INT [数值档 §5.1]
const SLAM_FOE_RANGE: float = 1.2        # 敌球在路径 1.2 单位内则夹带命中 [数值档 §5.1]
const SLAM_JITTER: float = 0.05          # 狂顶方向抖动 [白模]

# ==================== v9 球对球碰撞伤害 [design-v9-collision §1] ====================
## 为什么加：v8 之前两颗球**可以互相穿过**（只结算墙体）。狂顶的「夹带」是下令瞬间按距离判定的
## 一次性数值，不是物理 —— 「撞上去」这件事本身没有任何后果。现在：重叠即分离 + 等质量一弹
## （带恢复系数），接近速度过门槛才掉血，且**双方都掉**（快的一方吃亏少）。
const COLLIDE_GAP: float = 0.02          # 允许的穿透余量（分离到 2R+0.02 为止）
## 碰撞份额（v35）：**主动撞人的一方吃亏少**——主动只吃 ACTIVE_TAKE，被动吃剩下的
const COLLIDE_ACTIVE_TAKE: float = 0.35
const COLLIDE_ACTIVE_EPS: float = 0.35

const COLLIDE_V_MIN: float = 6.0         # 接近速度门槛：巡航 3.0 相向 = 6.0，正好不掉血
## 构造对碰撞伤害的加成（v151）：岩石包水 = 撞锤
const COLLIDE_ROCK_GAIN: float = 1.20     # 岩石占比每 100% ⇒ 碰撞 ×2.2
const COLLIDE_VOLUME_GAIN: float = 0.60   # 体积每多 1.0 ⇒ ×1.6
const COLLIDE_K_DMG: float = 0.35        # 伤害 = (vn − 门槛) × K，单位 INT
const COLLIDE_FAST_SHARE: float = 0.35   # 主动撞上去的一方承担 35%，被撞的一方 65%
const COLLIDE_RESTITUTION: float = 0.60  # 法向恢复系数（0 = 粘住，1 = 完全弹开）
const COLLIDE_CD: float = 0.35           # 同一对球的最小伤害间隔（秒），防一次接触连扣
const COLLIDE_MAX_DMG: float = 22.0      # 单次碰撞总伤害上限（分成前）
## 量级自查（防止拍脑袋）：
##   巡航相向 3+3 = 6.0 ⇒ 0 伤害（不惩罚正常漂移）
##   狂顶冲撞 32 撞静止 ⇒ vn≈32 ⇒ 总伤 9.1 ⇒ 撞人方 −3.19 / 被撞方 −5.92
##   门槛之上每 +10 速度 ≈ +3.5 总伤

# ==================== v10 球本体成长（五档）[design-v10-body-growth §1] ====================
## 驱动源：L0「轨道环段」的**段数**（0..4，环段产出是线性的：等级 = 段数）。
## 半径：每段 +0.05 ⇒ 满环 0.60 → 0.80（+33%）。为什么封顶 0.80：
##   撞墙可行域 limit_y = WALL_HY − GAP_BALL − R，0.60 时 ±1.08、0.80 时 ±0.88；
##   再大就没地方躲，狂顶也会一撞到底 —— 0.80 是「大得明显但还打得动」的上限。
const BODY_STAGE_COUNT: int = 5
const BODY_R_BASE: float = 0.60          # 第 0 档（= 战斗 R）
const BODY_R_STEP: float = 0.05          # 每段环 +0.05 世界单位
const BODY_R_MAX: float = 0.80
## 航行界面的基准半径是 0.62（与战斗 0.60 的比例 1.0333）；两界面共用同一个档位系数
const GALAXY_R_PER_COMBAT_R: float = 0.62 / 0.60
## 质量 = (r / 基准)^3（按体积）。球越重，对撞时自己承担得越少、对面越多
const BODY_MASS_EXP: float = 3.0

static func body_stage_from_rings(segments: int) -> int:
	return clampi(segments, 0, BODY_STAGE_COUNT - 1)

static func body_radius(stage: int) -> float:
	var s: int = clampi(stage, 0, BODY_STAGE_COUNT - 1)
	return BODY_R_BASE + BODY_R_STEP * float(s)

static func body_mass(stage: int) -> float:
	return pow(body_radius(stage) / BODY_R_BASE, BODY_MASS_EXP)

## 档位 → 视图/物理规格（**唯一出处**：航行、战斗、断言都读它）
## 屏幕尺寸按缓冲 px 算好放这里，美术与断言不用自己再推一遍三角
static func body_spec(stage: int) -> Dictionary:
	var s: int = clampi(stage, 0, BODY_STAGE_COUNT - 1)
	var r: float = body_radius(s)
	var rg: float = r * GALAXY_R_PER_COMBAT_R
	# 战斗：正交 size = CAMERA_SIZE_COMBAT 覆盖 BUFFER_H 行
	var combat_px: float = 2.0 * r / CAMERA_SIZE_COMBAT * float(BUFFER_H)
	# 航行：透视，可见高 = 2·dist·tan(fov/2)
	var vis_h: float = 2.0 * GALAXY_CAM_DIST * tan(deg_to_rad(GALAXY_CAM_FOV * 0.5))
	var galaxy_px: float = 2.0 * rg / vis_h * float(BUFFER_H)
	return {
		"stage": s,
		"ring": s,
		"radius": r,
		"galaxy_radius": rg,
		"galaxy_scale": rg / 0.62,          # 相对「裸球」的视觉放大倍数（视图侧只乘这个）
		"mass": body_mass(s),
		"combat_px": combat_px,
		"galaxy_px": galaxy_px,
		"limit_y": WALL_HY - GAP_BALL - r,  # 撞墙活动余量（断言：必须 > 0）
		"limit_x": WALL_HX - GAP_BALL - r,
	}

# ==================== 双时钟 + 时间线（v8 时间基准重写）[design-v8-timeline §1] ====================
## v8 起玩家可见的时间单位是**星球年**：1 年 = 1 秒真实（1× 速度下）、1 GD ≡ 1 年。
## ⚠️ 推翻 v2 的 GD_SECONDS = 12（整局 720s 定长）。整局现在是 **60 年 = 60 秒 @1×**，
##    节奏交给玩家用 0.1×–100× 自己定（0.1× ⇒ 600s ≈ 旧值 12 分钟）。
##    代码里的 gd_* 是历史名，语义 = 年；界面文案一律写「年」。
const SECONDS_PER_YEAR: float = 1.0
const GD_SECONDS: float = SECONDS_PER_YEAR    # 兼容旧名：1 GD = 1 年
const TIME_SCALE_1X: float = 2.0         # 1× = 2 游戏小时/秒 [总纲 §4.3]（历史解说口径，不参与换算）
const RUN_GD_MVS: float = 60.0           # MVS 单局总时长 60 年 [数值档 §3.1]
const BUILD_GD_AVAIL: float = 56.0       # 可施工 56 年（4 场遭遇各占 1 年）[总纲 §2.4]
const ENCOUNTER_GD_COST: float = 1.0     # 每场遭遇占 1 年施工时间 [数值档 §3.1]
## 战斗时钟单场上限：**90 真实秒**，**不跟时间倍率**（倍率只管战略年）[v6 §3.2]
const COMBAT_MAX_SEC: float = 90.0
## 时间倍率（v8，取代 v4 的 SPEED_STEPS [1,2,4]）：只在战略层（航行/经营）生效
const TIME_SCALE_MIN: float = 0.1
const TIME_SCALE_MAX: float = 100.0
const TIME_SCALE_DEFAULT: float = 1.0
## 按钮/键盘的档位（对数感：低速密、高速疏）。0.1× 下一个时长 10 分钟，100× 下 0.6 秒。
const TIME_SCALE_PRESETS: Array = [0.1, 0.25, 0.5, 1.0, 2.0, 5.0, 10.0, 25.0, 50.0, 100.0]
## 倍率的界面文案（HUD 与断言共用；别在两侧各写一份格式）
static func scale_label(v: float) -> String:
	if absf(v - 1.0) < 1e-6:
		return "×1.0"
	if v >= 10.0:
		return "×%d" % int(round(v))
	return "×" + String.num(v, 2)

# ============================ 资源与经济 [数值档 §3.1] ============================
const INIT_METAL: float = 240.0          # 起始金属 [数值档 §3.1]
const INIT_ENERGY: float = 150.0         # 起始能量 [数值档 §3.1]
const INIT_ISOTOPE: float = 20.0         # 起始同位素 [数值档 §3.1]
const INIT_POP: float = 12.0             # 起始人口 [数值档 §3.1]
const ENERGY_CAP: float = 300.0          # E_CAP 能量硬上限 [数值档 §3.1]
const POP_BASE_GD: float = 0.08          # 人口/GD，无居住位 [数值档 §3.1]
const RP_PER_GD: float = 0.60            # 研究点/GD [数值档 §3.1]
## 建造位按层分配：**10 位**（L0 环段 3 / L1 护盾 2 / L2 电厂 2 / L3 矿塔 3）[design-v4-layers §1.2 唯一出处]
## ⚠️ v4.2 推翻 mvs-tuning §3.2 的「8 个通用位」：类型锁层后 L0 只有 3 位，
##    4 段环段必须靠「1 位升满」压缩进 L0（S/T/M 三路线见 §1.3）。
const SLOT_COUNT: int = 10
const SLOT_LAYER: Array = [0, 0, 0, 1, 1, 2, 2, 3, 3, 3]        # 位号 1–10 → 层
const SLOT_LEVEL_MAX: int = 4            # L1 + 3 次升级 = L4 [数值档 §3.2 各级产出 L1–L4]
const SLOT_HP_MAX: float = 100.0         # 建造位耐久（占位，用于地表轰炸毁位）[占位]
const TYPE_LIMIT: int = 4                # 同类上限 4 座 / 环段 4 段 [数值档 §3.2 上限列]
const RING_SEGMENTS_NEEDED: int = 4      # 全档需 4 段成局 [数值档 §3.2]
## 类型锁层：每层只能建一种 [design-v4-layers §1.2]
const LAYER_BUILDING: Array = [B_RING, B_SHIELD, B_POWER, B_MINE]
## v122：每层可以建哪些（第一项是"默认"，兼容旧逻辑）
const LAYER_BUILDINGS: Array = [
	[B_RING, B_BEACON],
	[B_SHIELD, B_OCCULT],
	[B_POWER, B_BEACON],
	[B_MINE, B_OCCULT],
]
## v291：L2/L3 原本各只有 1 种，玩家没有选择权。现在：
##   L2 地表 = 电厂（产能）或 信标（产能+TP/MP）
##   L3 地下 = 矿塔（产金属）或 秘仪台（产 MP/TP）
## 两者都复用**既有建筑与既有数值**，不新增平衡参数，随时可回退。
## 位在球面上的方位角（度）。可见性 = cos(方位 − 拖球角) > 0（背面不可下令）[§3.3]
##   L0 三位间隔 120°：**环段挂外环轨道，不受转球遮蔽，3 段全可见**（制作人裁决 2026-10-30）
##   L1 两位 ±35°、L2 两位 ±55°：都在正面半球，保证每层默认视角下 ≥2 个可点物件
##   L3 剖面不随球转，恒可见
const SLOT_AZ_DEG: Array = [0.0, 120.0, 240.0, -35.0, 35.0, -55.0, 55.0, 0.0, 120.0, 240.0]
## 该层的位是否受「转到背面不可见」约束：L0 = 外环轨道件，不遮蔽；L1/L2 球面件遮蔽；L3 剖面固定
const SLOT_OCCLUDED: Array = [false, false, false, true, true, true, true, false, false, false]
## 升级曲线（写死，不许改单点）[数值档 §3.2]
const UPGRADE_COST_MULT: float = 1.6     # 成本 ×1.6 复利（环段 ×1.25，见 BUILDINGS）
const UPGRADE_OUT_MULT: float = 1.40     # 产出 ×1.40 复利
const UPGRADE_TIME_MULT: float = 0.6     # 升级耗时 = 建造时间 ×0.6
## 自转越快建造越慢（MVS 取代应力代价）[数值档 §3.1]
const BUILD_TIME_SPIN_K: float = 0.05
const BUILD_TIME_SPIN_REF_H: float = 24.0

# 建造位类型码
const B_NONE: int = 0
const B_MINE: int = 1
const B_POWER: int = 2
const B_SHIELD: int = 3
const B_RING: int = 4
const B_BEACON: int = 5     # v122：信标（研究+魔力）
const B_OCCULT: int = 6     # v122：秘仪台（魔力）

## 建造位主表 [数值档 §3.2]（成本为 ρ=1.00 / h=24 基准值）
## out = L1 基础产出（m: 金属/GD / e: 能量/GD / shield: 减伤比例 / ring: 段数）
## cost_mult / out_mult = 该类型的升级曲线（环段成本 ×1.25、产出每级 +1 段）
const BUILDING_PRODUCE: Dictionary = {
	1: {"tp": 0.25},
	2: {"tp": 0.60},
	3: {"tp": 0.15, "mp": 0.25},
	4: {"tp": 0.20},
	5: {"tp": 0.35, "mp": 0.15},
	6: {"mp": 0.40},
}

const BUILDINGS: Dictionary = {
	1: {"name": "矿塔", "m": 70.0, "e": 15.0, "i": 0.0, "gd": 8.0,
		"out": 5.0, "res": "m", "cost_mult": 1.6, "out_mult": 1.40, "out_linear": false},
	2: {"name": "电厂", "m": 60.0, "e": 10.0, "i": 0.0, "gd": 7.0,
		"out": 6.0, "res": "e", "cost_mult": 1.6, "out_mult": 1.40, "out_linear": false},
	3: {"name": "护盾", "m": 80.0, "e": 25.0, "i": 0.0, "gd": 8.0,
		"out": 0.12, "res": "shield", "cost_mult": 1.6, "out_mult": 1.40, "out_linear": false},
	4: {"name": "轨道环段", "m": 80.0, "e": 30.0, "i": 0.0, "gd": 8.0,
		"out": 1.0, "res": "ring", "cost_mult": 1.25, "out_mult": 1.0, "out_linear": true},
	5: {"name": "信标", "m": 50.0, "e": 20.0, "i": 0.0, "gd": 6.0,
		"out": 3.0, "res": "tp", "cost_mult": 1.5, "out_mult": 1.35, "out_linear": false},
	6: {"name": "秘仪台", "m": 70.0, "e": 25.0, "i": 0.0, "gd": 7.0,
		"out": 4.0, "res": "mp", "cost_mult": 1.5, "out_mult": 1.35, "out_linear": false},
}
## 建筑专精（v79）：3 级后二选一，永久生效，不可改
##   每类两种专精，效果键沿用 bonus() 的速率键（1.0 = +100%）
## 相邻加成（v124）：同层相邻的建筑互相加成（布局本身是一个决策）
## 拆除（v126）：建错了能改，但有代价（能量 + 材料不退）
## 弹种（v128）：同一次弹弓，用不同物质打成不同效果
##   key / 名字 / 需要哪条物质路线 / 金属 / 能量 / 威力倍率
const ATTACK_MODES: Array = [
	{"key": "normal", "name": "普通弹", "need": "", "m": 10.0, "e": 15.0, "power": 1.0},
	{"key": "heavy", "name": "重弹", "need": "metal", "m": 22.0, "e": 25.0, "power": 1.6},
	{"key": "light", "name": "轻弹", "need": "ice", "m": 4.0, "e": 8.0, "power": 0.7},
]

## 被轰炸过的槽位（v136）：重建要在废墟上清一遍，多花金属
## 接敌面板信息预算（v148）：超了就要先决定砍哪一行
const ENGAGE_INFO_BUDGET: int = 18

const SCAR_REBUILD_METAL: float = 30.0

const DEMOLISH_ENERGY: float = 20.0

const LAYER_SPEC_MULT: float = 1.10   # 整层专精一致 ⇒ 该层产出再 +10%
const ADJACENCY_TWO: float = 1.15     # 两个相邻 → 各 +15%
const ADJACENCY_THREE: float = 1.25   # 同层三个都建 → 各 +25%

const SPEC_LEVEL: int = 3
const SPEC_EFFECTS: Dictionary = {
	1: {1: {"key": "metal_rate", "val": 0.20, "name": "深井（金属 +20%）"},
		2: {"key": "build_speed", "val": 0.15, "name": "预制件（建造 +15%）"}},
	2: {1: {"key": "energy_rate", "val": 0.20, "name": "超载（能量 +20%）"},
		2: {"key": "energy_cap", "val": 40.0, "name": "大电容（能量上限 +40）"}},
	3: {1: {"key": "defense", "val": 0.08, "name": "偏转（减伤 +8%）"},
		2: {"key": "energy_cap", "val": 60.0, "name": "储能壳（能量上限 +60）"}},
	4: {1: {"key": "throw_power", "val": 0.15, "name": "导轨（投掷 +15%）"},
		2: {"key": "weapon_dmg", "val": 0.12, "name": "配重（武器伤害 +12%）"}},
}

const SHIELD_CAP: float = 0.45           # 护盾减伤总上限（含 M6 的 −20%）[数值档 §3.2]
## 护盾兼供 E 上限：每座已建成护盾 E_CAP +50（300 → 400 双盾）[design-v4-layers §2.6]
## 理由：让 L1 同时是经济层，避免「有一层永远没人去」的设计失败点。
const SHIELD_ENERGY_CAP_BONUS: float = 50.0

# ============================ 遭遇表（写死，无随机）[数值档 §4.1] ============================
## 遭遇特性（v75）：四场敌星各有脾气，全部确定性，不看脸
##   armor: 受到伤害 ×(1-val)   regen: 每秒回 val 点 INT   tough: 开局 INT ×(1+val)
## 应对手段（v77）：每种特性都有**确定性**的破法，不是干瞪眼
const REGEN_BLOCK_SECONDS: float = 3.0   # 狂顶命中后，再生被打断 3 秒
const ENCOUNTER_TRAITS: Array = [
	{"key": "none", "name": "无特性", "val": 0.0},
	{"key": "armor", "name": "冰甲（受伤 −25%）", "val": 0.25},
	{"key": "regen", "name": "熔核再生（每秒 +0.35 INT）", "val": 0.35},
	{"key": "tough", "name": "蜂群增生（INT +25%）", "val": 0.25},
]
const ENCOUNTER_COUNT: int = 4
const ENCOUNTER_GD: Array = [12.0, 22.0, 34.0, 46.0]      # 触发 GD [数值档 §4.1]
const ENCOUNTER_INT: Array = [40.0, 55.0, 70.0, 85.0]     # 敌 INT [数值档 §4.1]

## v280: how long should one battle last?
##   measured (tools/combat_probe.gd): one sling shot = 12.9..17.9, x1.35 weak band ~ 23,
##   while enemy INT is only 40..85 -> dies in 1..2 shots; all four encounters were done in 6s.
##   This resistance cuts effective damage to 30%: 40/85 INT becomes ~6/18 shots
##   (~4..10s per fight at a 0.25s cadence). Tune THIS, not PROJ_DAMAGE_BASE.
const ENEMY_DMG_TAKEN_MULT: float = 0.55
const ENCOUNTER_DPS: Array = [0.40, 0.50, 0.60, 0.70]     # 敌 DPS [数值档 §4.1]
const ENCOUNTER_WARN_GD: float = 3.0                       # 预警提前 3 年 [总纲 §8 / 数值档 §4.1]
## 抉择窗（v8）：到点后给玩家 **3 年**（不是 12 真实秒）选迎战/规避，超时默认迎战。
## 理由：v8 的时间单位是年，窗口也必须按年走 —— 否则 100× 下世界能冲过 1200 年、窗口还没走完；
## 反过来 0.1× 时这 3 年 = 30 真实秒，正好把「来不及操作」变成「你把时间调慢」。
const ENCOUNTER_DECIDE_YEARS: float = 3.0
## 下一场对手的名字**不外露**（v12 需求）：时间线上只显示这个占位词，
## 真名只在 VS 定格那一刻由 vs_line() 揭晓。
const ENCOUNTER_HIDDEN_LABEL: String = "未知信号"
const ENCOUNTER_NAMES: Array = ["拾荒星", "冰壳守望者", "熔核掠夺者", "机械蜂巢"]
## 敌星 Tier（规避价目用）[design-v4-layers §4.3]
const ENCOUNTER_TIER: Array = [1, 2, 3, 4]

# ==================== 敌星四遭遇外观（v7 视觉识别）[art-spec-v7 §二] ====================
## 为什么单独立表：v6 之前四场遭遇共用同一套「暗岩 + 熔岩」外观 —— 遭遇表里明明已经有
## 四个名字（ENCOUNTER_NAMES），画面上却只有一颗星，打到第 4 场玩家仍认不出对手是谁。
## 本表是**唯一出处**：galaxy_view 按它建 4 套航行态敌星、arena_view 按它给战斗球上色、
## 断言按它验「两两可区分」（见 game/tests/run_tests.gd 的 _t_v7_*）。
## 键义：
##   deep/mid/hi/hi2/cap  五档配色，键名与 galaxy_view._planet_texture(cfg) 一一对应
##   seed/freq/band/thr_hi/thr_lo  噪声配方：thr_hi 越大亮斑（熔岩/冰原）占比越小
##   halo                 大气光晕色（航行态加色光环；战斗界面不用）
##   ring/shards/spikes/belt  剪影四件套，**同一场只有一个非零**（断言 §二.2 卡死）
##                        ring=碎片环 ｜ shards=悬浮冰晶数 ｜ spikes=熔核尖刺数 ｜ belt=反向蜂群立方数
## 色相预算：拾荒=沙褐（低饱和暖）、冰壳=冰青、熔核=熔岩橙红（极暗高饱和）、蜂巢=酸绿金属。
##   暖/冷拉不开时靠**饱和度与明度**再拉一档 —— 断言用 ΔE 距离卡阈值，不靠眼睛。
const ENCOUNTER_STYLE: Array = [
	{
		"seed": 4211, "freq": 1.15, "band": 0.0, "thr_hi": 0.220, "thr_lo": 0.045,
		"deep": Color(0.075, 0.065, 0.055),   # 拾荒星：锈铁壳
		"mid": Color(0.235, 0.180, 0.105),
		"hi": Color(0.545, 0.420, 0.215),
		"hi2": Color(0.815, 0.680, 0.400),    # 沙黄亮斑（废料堆 / 沙丘）
		"cap": Color(0.560, 0.500, 0.380),
		"halo": Color(0.900, 0.720, 0.380),
		"ring": 1, "shards": 0, "spikes": 0, "belt": 0,
	},
	{
		"seed": 5157, "freq": 0.88, "band": 4.0, "thr_hi": 0.245, "thr_lo": 0.030,
		"deep": Color(0.045, 0.075, 0.115),   # 冰壳守望者：冰洋底
		"mid": Color(0.115, 0.215, 0.305),
		"hi": Color(0.400, 0.640, 0.780),
		"hi2": Color(0.815, 0.930, 0.980),    # 冰盖亮部
		"cap": Color(0.900, 0.965, 1.000),
		"halo": Color(0.500, 0.820, 1.000),
		"ring": 0, "shards": 3, "spikes": 0, "belt": 0,
	},
	{
		"seed": 77713, "freq": 0.95, "band": 0.0, "thr_hi": 0.300, "thr_lo": 0.070,
		"deep": Color(0.150, 0.065, 0.062),   # 熔核掠夺者：沿用 v5 唯一一套调好的熔岩配色
		"mid": Color(0.260, 0.110, 0.095),
		"hi": Color(0.640, 0.190, 0.060),     # 熔岩
		"hi2": Color(0.960, 0.480, 0.130),    # 熔岩芯
		"cap": Color(0.400, 0.330, 0.300),    # 灰烬冠
		"halo": Color(1.000, 0.420, 0.220),
		"ring": 0, "shards": 0, "spikes": 5, "belt": 0,   # 熔核尖刺 + 更大的光晕
	},
	{
		"seed": 9042, "freq": 1.60, "band": 6.0, "thr_hi": 0.180, "thr_lo": 0.040,
		"deep": Color(0.055, 0.070, 0.050),   # 机械蜂巢：酸绿金属
		"mid": Color(0.130, 0.165, 0.115),
		"hi": Color(0.320, 0.430, 0.260),
		"hi2": Color(0.620, 0.820, 0.430),    # 舱窗光
		"cap": Color(0.470, 0.520, 0.460),
		"halo": Color(0.620, 0.950, 0.450),
		"ring": 0, "shards": 0, "spikes": 0, "belt": 12,
	},
]

## 取某场遭遇的外观（越界钳到端点，绝不返回 null：视图层按它建节点，返回空会静默丢一颗星）
static func encounter_style(i: int) -> Dictionary:
	if ENCOUNTER_STYLE.is_empty():
		return {}
	return ENCOUNTER_STYLE[clampi(i, 0, ENCOUNTER_STYLE.size() - 1)]

## 外观 → _planet_texture(cfg) 的入参（键名对齐，视图层不再逐字段手抄一遍）
static func style_tex_cfg(i: int) -> Dictionary:
	var s: Dictionary = encounter_style(i)
	return {
		"seed": int(s["seed"]), "freq": float(s["freq"]), "band": float(s["band"]),
		"thr_hi": float(s["thr_hi"]), "thr_lo": float(s["thr_lo"]),
		"c_deep": s["deep"], "c_mid": s["mid"], "c_hi": s["hi"],
		"c_hi2": s["hi2"], "c_cap": s["cap"],
	}

## 剪影签名：(ring, shards, spikes, belt)。四场必须两两不同 —— 「换个颜色」不算识别，剪影才算
static func style_silhouette(i: int) -> Array:
	var s: Dictionary = encounter_style(i)
	return [int(s["ring"]), int(s["shards"]), int(s["spikes"]), int(s["belt"])]

# ==================== 预警 + 迎战 / 规避 [design-v4-layers §4] ====================
## 规避价目：M = ceil(1.5×敌INT/5)×5 ；E = 敌INT ；I = 5×(Tier−1)  [§4.3]
const AVOID_M_K: float = 1.5
const AVOID_M_STEP: float = 5.0
const AVOID_I_PER_TIER: float = 5.0
## 四道堵漏（不能无损，否则玩家一直规避）[§4.4]
const AVOID_HOSTILITY: float = 15.0       # 全星系敌意 +15
const AVOID_ENEMY_INT_MULT: float = 1.25   # 该敌星残部并入下一场 ⇒ 下一场敌 INT ×1.25
const AVOID_STACK_MAX: int = 2             # 可叠一次，封顶 1.25² = 1.5625
const AVOID_GD_COST: float = 0.0           # **不耗可施工 GD**（这是规避的真收益）[§4.4 第 4 条]

# ==================== 每层独占动作 [design-v4-layers §2.6 / §3.2] ====================
## L1 近轨道：补给装填 —— 每局 1 次，免费（0 GD / 0 资源），下一场战斗开局 E +60
## 理由：不上 L1 就少 60 E ≈ 4 发弹弓，这是 L1 不成为死层的硬性经济理由
const RESUPPLY_ENERGY: float = 60.0
const RESUPPLY_PER_RUN: int = 1
## L3 地下：深层钻探 —— 每位限 1 次，2 GD → M +40（一次性兑现的矿脉爆发，与 L2 的流量互补）
const DEEP_DRILL_METAL: float = 40.0
const DEEP_DRILL_PER_SLOT: int = 1

# ==================== HUD 安全区（缺陷修复 v4.3）====================
## 面板**不得侵入画面中央**：640×360 下 左面板右边界 ≤ 200px、右面板左边界 ≥ 440px
## ⇒ 归一化 0.3125 / 0.6875。下面这几个 static 是 HUD 与断言**共用的唯一出处**：
##   HUD 用它们摆面板，断言用它们算矩形 —— 两者不可能算出两个答案。
const HUD_SAFE_L: float = 0.3125           # 200 / 640
const HUD_SAFE_R: float = 0.6875           # 440 / 640
const HUD_PANEL_MARGIN: float = 8.0
const HUD_PANEL_MIN_W: float = 300.0       # 再窄也放不下「当前：L1 近轨道（Tab 切换）」
const HUD_PANEL_COLOR: String = "0E1420"   # 完全不透明，alpha = 1.0（不再被下层景色染色）
const HUD_PANEL_BORDER: String = "2A3448"

static func hud_panel_width(view_w: float) -> float:
	var w: float = view_w * HUD_SAFE_L - HUD_PANEL_MARGIN * 2.0
	if w < HUD_PANEL_MIN_W:
		w = HUD_PANEL_MIN_W
	return w

static func hud_left_panel_rect(view_w: float, y: float, h: float) -> Rect2:
	return Rect2(Vector2(HUD_PANEL_MARGIN, y), Vector2(hud_panel_width(view_w), h))

static func hud_right_panel_rect(view_w: float, y: float, h: float) -> Rect2:
	var w: float = hud_panel_width(view_w)
	return Rect2(Vector2(view_w * HUD_SAFE_R, y), Vector2(w, h))

## 中央「世界可见带」：左面板右边界 → 右面板左边界
static func hud_world_band(view_w: float) -> Rect2:
	var l: float = HUD_PANEL_MARGIN + hud_panel_width(view_w)
	var r: float = view_w * HUD_SAFE_R
	return Rect2(Vector2(l, 0.0), Vector2(r - l, 1.0))

## HUD 实际会渲染的最长几行（**「最长行」的唯一出处**：改文案必须同步这里）
const HUD_SAMPLE_LINES: Array = [
	"当前：L1 近轨道（Tab 切换）",
	"可施工剩 56.0 GD · 遭遇 0/4",
	"选中：位10 ｜ 位10(L3) 矿塔 L1",
	"补给装填（每局 1 次）· 已用尽",
]

## 文字宽度估算：CJK 按 1.0em、其余按 0.55em（Godot 默认字号 16）
## 面板内宽 ≥ 最长行估算宽 + 2×内边距 ⇒ 文字不会被屏幕右边缘裁掉。
## 用估算而不是 get_string_size，是因为断言跑在 headless、没有主题字体可量。
static func hud_text_px(s: String, font_px: float = 16.0) -> float:
	var w: float = 0.0
	for k in range(s.length()):
		var cp: int = s.unicode_at(k)
		if cp >= 0x2E80:
			w += font_px
		else:
			w += font_px * 0.55
	return w

static func hud_longest_line_px(font_px: float = 16.0) -> float:
	var m: float = 0.0
	for s in HUD_SAMPLE_LINES:
		var w: float = hud_text_px(String(s), font_px)
		if w > m:
			m = w
	return m

# ==================== 战斗界面 HUD 布局（裁决单 v4.4：选 C —— 战斗不显示左右面板）====================
## 硬需求「**边界要被看见**」⇒ 战斗框四条边都不许被 HUD 压。
## 框外沿 = (WALL_HX+WALL_THICK)×2 = 7.20 宽、(WALL_HY+WALL_THICK)×2 = 4.40 高；
## 相机正交 4.8 + 16:9 ⇒ 屏上占 84.375% × 91.667%，**上下各只剩 4.1667% 高**（720 下正好 30 px）
## ⇒ 两块条只能坐在那 30 px 里，"≤32px" 的由来。条高按**逻辑 px（180 口径）**取整数倍。
const HUD_BAR_FRAC: float = 0.04         # 条高 = 屏高 × 4%（战斗框上下留白是 4.1667% ⇒ 恒不相交）
const HUD_BAR_TOP_MAX: float = 32.0      # 制作人硬指标（实像素 @1280×720 ⇒ 28.8 ✓）
const HUD_BAR_BOT_MAX: float = 40.0      # 制作人硬指标（实像素 @1280×720 ⇒ 28.8 ✓）

## 1 逻辑 px = 多少实像素（1280 宽 ⇒ 4.0）
static func hud_scale(view_w: float) -> float:
	return view_w / float(BUFFER_W)

## 战斗框（含墙厚）在屏幕上的矩形 —— 这就是「世界区」
static func combat_frame_rect(view_w: float, view_h: float) -> Rect2:
	var vis_w: float = CAMERA_SIZE_COMBAT * 16.0 / 9.0
	var vis_h: float = CAMERA_SIZE_COMBAT
	var fw: float = (WALL_HX + WALL_THICK) * 2.0
	var fh: float = (WALL_HY + WALL_THICK) * 2.0
	var w: float = view_w * fw / vis_w
	var h: float = view_h * fh / vis_h
	return Rect2(Vector2((view_w - w) * 0.5, (view_h - h) * 0.5), Vector2(w, h))

## 顶/底两条：**按屏高比例**算（HUD 侧用锚点落地），换分辨率也不会钻到框里
static func hud_top_bar_rect(view_w: float, view_h: float) -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(view_w, view_h * HUD_BAR_FRAC))

static func hud_bottom_bar_rect(view_w: float, view_h: float) -> Rect2:
	var hh: float = view_h * HUD_BAR_FRAC
	return Rect2(Vector2(0.0, view_h - hh), Vector2(view_w, hh))

## 界面码与 InterfaceSwitch 的终态编号一致（0 战斗 / 2 经营 / 4 航行），避免两套编号互相翻译
const IFACE_COMBAT: int = 0
const IFACE_MANAGE: int = 2
const IFACE_GALAXY: int = 4

## **唯一布局出处**：HUD 按它摆、断言按它算（两边不可能算出两个答案）
##   战斗：只留上下两条，左右面板一律不显示（裁决 C）
##   经营：左右面板照常，两条不显示（四层已验收，不动）
##   ⚠️ v5：三界面化后**别再用 bool 入口**（galaxy 会被误判成 combat）——
##     新代码一律走 hud_layout5(iface)，下面这个 bool 版只为兼容旧断言而留。
static func hud_layout(in_combat: bool, view_w: float, view_h: float) -> Dictionary:
	return hud_layout5(IFACE_COMBAT if in_combat else IFACE_MANAGE, view_w, view_h)

## 航行态 HUD：**什么面板都不许有**，只在底部留一条 4% 高的提示线（与战斗条同高，视觉统一）
## 理由：这一屏的全部信息量就是「一颗在转的球 + 一条银河」，任何面板都会破坏它。
static func hud_layout5(iface: int, view_w: float, view_h: float) -> Dictionary:
	var in_combat: bool = iface == IFACE_COMBAT
	var in_galaxy: bool = iface == IFACE_GALAXY
	return {
		"left_visible": iface == IFACE_MANAGE,
		"right_visible": iface == IFACE_MANAGE,
		"top_visible": in_combat,
		"bottom_visible": in_combat,
		"hint_visible": in_galaxy,
		"strip_visible": iface == IFACE_GALAXY or iface == IFACE_MANAGE,
		"top_rect": hud_top_bar_rect(view_w, view_h),
		"bottom_rect": hud_bottom_bar_rect(view_w, view_h),
		"hint_rect": hud_hint_rect(view_w, view_h),
		"strip_rect": galaxy_strip_rect(view_w, view_h),
		"frame_rect": combat_frame_rect(view_w, view_h),
	}

# ==================== v8 时间线 + 播控条（航行/经营共用）[design-v8-timeline §2] ====================
## 为什么贴**底**：顶部留给预警条（遭遇前 3 年必须能立刻看到），底部原本只有一条 4% 提示线，
## 时间线是「进度条」语义，贴底更接近播放器/存档条的心理位置。
## 只在航行/经营出现；战斗界面是真实时间（无倍率、无排程），整条收掉。
const GALAXY_STRIP_FRAC: float = 0.085        # 条高 = 屏高 × 8.5%（720p → 61px）
const GALAXY_STRIP_MIN_H: float = 44.0        # 矮于这个值时按钮/字号塞不下
## 条内分区（占条宽比例）——**唯一出处**：HUD 摆、断言算
##   信息行：[0..1] 年读数 ｜ [2..3] 下一场读数 ｜ [4..5] 倍率控件 ｜ [6..7] 主动迎敌
##   年轴行：[GALAXY_TRACK_ZONES] 通栏（轴要够长才对得上 60 年）
const GALAXY_STRIP_ZONES: Array = [0.015, 0.150, 0.160, 0.600, 0.620, 0.790, 0.805, 0.985]
const GALAXY_TRACK_ZONES: Array = [0.015, 0.985]
## 疤痕文案宽度（占条宽）：刻度的最小间距是 12→22 年 ⇒ 10/60 = 16.7%，取 10% 留余量，
## 保证「胜 +2.5RP」这种最长串既不裁字、也不压到下一格（v13）
const TRACK_SCAR_LABEL_W: float = 0.10

static func galaxy_strip_rect(view_w: float, view_h: float) -> Rect2:
	var h: float = maxf(view_h * GALAXY_STRIP_FRAC, GALAXY_STRIP_MIN_H)
	return Rect2(Vector2(0.0, view_h - h), Vector2(view_w, h))

## 提示条（v5 那条 4% 线）原本坐在屏底；有了播控条后它上移一条 ⇒ 仍与播控条同宽同高
static func hud_hint_rect(view_w: float, view_h: float) -> Rect2:
	var hh: float = view_h * HUD_BAR_FRAC
	var sh: float = galaxy_strip_rect(view_w, view_h).size.y
	return Rect2(Vector2(0.0, view_h - sh - hh), Vector2(view_w, hh))

## 年 → 屏幕 x（年轴通栏区间内线性映射；span 用 RUN_GD_MVS，越界钳住）
static func galaxy_year_x(year: float, view_w: float) -> float:
	var x0: float = view_w * float(GALAXY_TRACK_ZONES[0])
	var x1: float = view_w * float(GALAXY_TRACK_ZONES[1])
	var t: float = clampf(year / maxf(RUN_GD_MVS, 1e-6), 0.0, 1.0)
	return x0 + (x1 - x0) * t

## 时间线刻度色：状态由 sim 给（done/next/pending/future），配色复用现有色相预算
##   已打 = 暗灰 ｜ 下一场 = 我方青 ｜ 抉择中 = 敌色洋红 ｜ 未到 = 边框灰
## 时间线疤痕（v12）：打过的遭遇按结果上色——「走过的路要留下痕迹」
static func battle_scar_state(result: int) -> String:
	if result == BATTLE_WIN:
		return "won"
	if result == BATTLE_LOSS:
		return "lost"
	if result == BATTLE_DRAW:
		return "draw"
	return "timeout"

## 疤痕文案（v13）：刻度旁只写**结果**，绝不写遭遇名——不剧透纪律：真名只在 VS 定格出现。
## 空串 = 这格还没打过（时间线上不留任何字，别让玩家以为打过）。
static func battle_scar_label(result: int) -> String:
	match result:
		BATTLE_WIN: return "胜"
		BATTLE_LOSS: return "负"
		BATTLE_DRAW: return "平"
		BATTLE_TIMEOUT: return "超时"
	return ""

## 疤痕完整文案「结果 + 战果」：RP ≤ 0 时只写结果（不要出现「+0.0RP」这种废话）。
## 格式的唯一出处，HUD 不自己拼字符串（否则以后改格式要改两处）。
static func battle_scar_text(result: int, rp: float) -> String:
	var s: String = battle_scar_label(result)
	if s == "":
		return ""
	if rp > 0.0:
		s += " +%.1fRP" % rp
	return s


static func timeline_mark_color(state: String) -> String:
	match state:
		"done": return RESULT_SLOT_DIM
		"next": return HUD_RANGE_OK
		"pending": return HUD_RANGE_SLAM
		"won": return HUD_RANGE_OK          # 疤痕：打赢（青绿）
		"lost": return HUD_RANGE_SLAM       # 疤痕：打输（敌色粉红，全项目统一的"敌"语义）
		"draw": return HUD_RANGE_NEAR       # 疤痕：平局（灰蓝，介于赢与输之间）
		"timeout": return RESULT_SLOT_DIM   # 疤痕：超时（灰）
	return HUD_PANEL_BORDER

# ==================== v5 银河航行界面（第三界面 · 枢纽视图）[总纲 §2.1 增补] ====================
## 航行态 = 界面枢纽：左下是「点球下潜经营」，车头方向是「遭遇接敌」。
## 它不是过场特效，而是一个**常驻**界面（与战斗/经营同时挂树，只切 visible/current）。
## 取景反推（唯一出处，改数必须重推这一串）：
##   相机透视 fov 40°、到星球中心距离 5.20 ⇒ 可见高 2×5.20×tan20° = 3.7853、宽 6.7294（16:9）
##   星球 R=0.62 ⇒ 直径 1.24 占屏高 32.76% = 180 口径下 **59.0 px**（720p 下 236 px，英雄机位）
##   球心落在 36.9% 屏宽（=118/320，给右侧留敌星入口）⇒ 相机 x = (0.5−0.369)×6.7294 = 0.8815 → 0.88
const GALAXY_CAM_DIST: float = 5.20      # 航行机位（到球心）
const GALAXY_CAM_FOV: float = 40.0       # 垂直 fov（透视，放大靠推轨不是改 fov）
const GALAXY_CAM_X: float = 0.88         # 球心偏左 ⇒ 相机右移 0.88 使它落在 36.9% 屏宽
const GALAXY_PLANET_R: float = 0.62      # 我方星球半径（航行态视觉，与战斗 R=0.6 无关）
const GALAXY_ENEMY_R: float = 0.72       # 敌星半径（比我们大一圈 = 压迫感）
const GALAXY_SCREEN_X: float = 0.369     # 球心屏宽占比（断言与取景共用）
## 接敌演出（遭遇触发 → 向右平移 + 推轨放大 → 敌星从右侧进画 → 切战斗）
## 分三段驱动，见 galaxy_view._tick_engage：
##   A 0→1.10s 平移 + 起幅推轨：cam.x 0.88→2.05（+1.17）、dist 5.20→3.90
##   B 1.10→1.90s 继续推轨 + 敌星进画：dist 3.90→3.20、敌星 x 6.80→3.30
##   C 1.90→2.40s 定格对峙（此段才允许 request(COMBAT)）
## 终点取景核验：dist 3.20 ⇒ 可见高 2.3294 / 半宽 2.0706；敌星心 3.10−2.05 = 视x +1.05
##   ⇒ 敌星跨 0.33..1.77，**整颗在画内且右侧留 15% 余量**（1.77 < 2.0706）；
##      初版取 3.30（右缘 1.97）离画边只剩 5%，大气光晕被硬切在屏外来（看帧逮到）
##   我方球视x −2.05 ⇒ 跨 −2.67..−1.43，左缘出画（保留右侧 31% 在画内）＝「把家甩在左边」的构图
const GALAXY_ENGAGE_SEC: float = 2.400
const GALAXY_ENGAGE_PAN_X: float = 2.050    # A 段终点相机 x
const GALAXY_ENGAGE_ZOOM_MID: float = 3.900 # A 段终点 dist
const GALAXY_ENGAGE_ZOOM_END: float = 3.200 # B 段终点 dist（合计 1.625× 放大）
const GALAXY_ENEMY_X0: float = 6.800        # 敌星进场起点（完全在画外）
const GALAXY_ENEMY_X1: float = 3.100        # 敌星定格位（右缘留 15% 余量，光晕不被屏外切断）
const GALAXY_HOLD_SEC: float = 0.500        # C 段定格（对峙，之后再切战斗）
## 下潜演出（点球 → 推轨坠入 → 切经营 L0）
## dist 5.20→1.15 ⇒ 可见高 0.8371，星球直径 1.24 = 148% 屏高 ⇒ 末帧整屏被球面填满
const GALAXY_DIVE_SEC: float = 1.100
const GALAXY_DIVE_DIST: float = 1.150
const GALAXY_DIVE_CAM_X: float = 0.000
## 星空：三层视差 + 银河带。漂移方向恒为 −x（星球向右行 ⇒ 背景左流），
## 速度就是「看得出在动」的唯一证据，故近层必须 ≥1.0 世界单位/秒（≈28 px/s @dist5.2）
const GALAXY_STAR_LAYERS: int = 3
const GALAXY_STAR_COUNT: int = 96            # 每层颗数（三层合计 288，MultiMesh 一批画完）
const GALAXY_STAR_Z: Array = [-3.0, -8.5, -17.0]
const GALAXY_STAR_SPEED: Array = [1.10, 0.50, 0.18]
const GALAXY_STAR_PX: Array = [2.0, 1.6, 1.2]   # 各层星点直径（缓冲 px）
const GALAXY_NEBULA_COUNT: int = 300            # 银河带辉光点（加色混合，一批画完）
const GALAXY_NEBULA_Z: float = -22.0
const GALAXY_NEBULA_PX: float = 9.0             # 单点直径（缓冲 px），靠叠加出云感
## 气流尾迹（「像导弹一样的空气流体」）—— 自转可见性的唯一证据：
##   发射点在球轴正交圆上按 θ 均布，**θ 随自转相位推进** ⇒ 尾迹排成螺旋；
##   离轨速度含切向分量 v_t = SPIN_FLING × ω × r ⇒ 轨迹自然侧弯 = 看得到在转
const GALAXY_STREAK_POOL: int = 26               # 尾迹池（同屏上限，不动态 new）
const GALAXY_STREAK_RATE: float = 9.5            # 每秒发射几条（再多就叠成一坨白的）
const GALAXY_STREAK_LIFE: float = 0.980          # 单条寿命（秒）⇒ 同屏 ≈ 9 条
const GALAXY_STREAK_LEN_MIN: float = 0.45        # 世界长度下限（≈21 px）
const GALAXY_STREAK_LEN_MAX: float = 1.05        # 上限（≈50 px，接近球径 ⇒ 导弹感；再长就成了拖把）
const GALAXY_STREAK_SPEED_MIN: float = 2.80
const GALAXY_STREAK_SPEED_MAX: float = 4.40
const GALAXY_SPIN_VIS: float = 0.55              # 航行态自转角速度（rad/s，≈11.4s/圈）
const GALAXY_SPIN_FLING: float = 1.20            # 切向抛离系数（0 = 直线尾迹，1.2 = 明显螺旋）
const GALAXY_STREAK_THICK: float = 0.026         # 尾迹半径（世界单位 ⇒ 直径 5 缓冲 px / 球径 59 的 1/12）
## 时钟/遭遇：航行态**走 GD**（时间在流逝，4 场遭遇照样到点），这是压力来源不是 bug。
## 但接敌演出期间必须停 sim（2.4s 里让敌 AI 白打两发说不过去）
const GALAXY_TICK_SIM: bool = true
## v8：视觉漂移跟倍率走的**显示上限**（100× 不许把星空拉成白糊，见 galaxy_view.tick）
const GALAXY_TIME_VIS_MAX: float = 8.0

# ==================== v7 cel 分级着色 + 接敌 VS [art-spec-v7 §三 / §四] ====================
## 唯一出处：galaxy_view / planet_view 都从这里取 uniform，断言也读它 —— 三边算不出三个答案。
## 数值来历（不是拍脑袋，改数必须重推这三行）：
##   band_lo 0.26 —— 阴影带要占可见圆盘约 30%：夜面面积就是「自转看得出」的唯一载体；
##   band_hi 0.62 —— 亮面带刻意留窄（≈18%）；像素画里亮面越大，球越像一张平贴的圆图；
##   增益 0.44/0.72/1.00 —— 暗面不许压到 0.44 以下：320×180 下暗面近黑 ⇒ 球直接少掉一半。
const CEL_BAND_LO: float = 0.26
const CEL_BAND_HI: float = 0.62
const CEL_GAIN_DARK: float = 0.44
const CEL_GAIN_MID: float = 0.72
const CEL_GAIN_LIT: float = 1.00
## 视空间光向 = v5 KeyLight 的方向（左上偏前）。见 planet_cel_lit.gdshader 顶部注释：
## 换成世界空间常量会让「明暗跟着球转」，看着像贴图在转而不是球在转。
const CEL_LIGHT_DIR: Vector3 = Vector3(-0.42, 0.55, 0.72)
const CEL_RIM_STRENGTH: float = 0.20
const CEL_RIM_POWER: float = 3.4
const CEL_RIM_OWN: Color = Color(0.42, 0.62, 0.95)       # 我方：大气青
const CEL_RIM_HOSTILE: Color = Color(0.95, 0.52, 0.34)   # 敌方：灼边暖

## 着色参数：视图层 set_shader_parameter 照它写、断言照它验。
## 颜色一律给 Vector3（vec3 uniform 收 Color 要靠隐式转换，别赌）。
## rim 传非透明色时覆盖默认边缘光色 —— 敌星用它配「自家光晕」而不是统一暖边。
static func cel_params(hostile: bool = false, rim: Color = Color(0, 0, 0, 0)) -> Dictionary:
	var rc: Color = rim if rim.a > 0.0 else (CEL_RIM_HOSTILE if hostile else CEL_RIM_OWN)
	return {
		"light_dir": CEL_LIGHT_DIR,
		"band_lo": CEL_BAND_LO, "band_hi": CEL_BAND_HI,
		"band_gain": Vector3(CEL_GAIN_DARK, CEL_GAIN_MID, CEL_GAIN_LIT),
		"rim_color": Vector3(rc.r, rc.g, rc.b),
		"rim_strength": CEL_RIM_STRENGTH, "rim_power": CEL_RIM_POWER,
	}

## 敌星边缘光 = 自家光晕色压暗一档。冰星配统一暖边会读成「两种光源打在同一颗星上」
## —— v7 首帧就踩到了（冰壳守望者镶一圈橙边），所以边缘光必须跟着配色走。
static func cel_rim_from(s: Dictionary) -> Color:
	if s.is_empty():
		return CEL_RIM_HOSTILE
	return (s["halo"] as Color).darkened(0.35)

static func cel_rim_for(i: int) -> Color:
	return cel_rim_from(encounter_style(i))

## 接敌 C 段定格播的 VS 文案：我方恒「星舵」，敌方名只从遭遇表取，视图层不自己拼字符串。
const VS_SELF_NAME: String = "星舵"
static func vs_line(i: int) -> String:
	if ENCOUNTER_NAMES.is_empty():
		return VS_SELF_NAME
	return VS_SELF_NAME + "  VS  " + String(ENCOUNTER_NAMES[clampi(i, 0, ENCOUNTER_NAMES.size() - 1)])

# ============================ 首局扶贫 [数值档 §4.2] ============================
const FIRST_RUN_RP: float = 20.0          # 首局白送 +20 RP [数值档 §4.2]
const FIRST_RUN_RELIC_COUNT: int = 1      # 首局白送 1 遗物 [数值档 §4.2]
const FIRST_RUN_ENC1_INT: float = 29.0    # 首局遭遇 1 的 INT 40→29（×0.70）[数值档 §4.2]

# ============================ 星球表面口径（v278）============================
## 用户设定（2026-11-18）：
##   颜色**不是**把吞下的东西线性混一混 —— 那样永远是一坨泥色。
##   真正决定外观的是**最外层**：你把水包在岩石壳里面，表面看就是
##   "被润湿的岩石"（灰、略暗、带一点湿冷），**不该冒出一块蓝**。
##   内层只提供质感：湿、霜、锈、透光。
##
## 内层材质对表面的调质：sat 饱和度倍率 / val 明度倍率 / cool 偏冷 / warm 偏暖
const SURFACE_INNER_MOD: Dictionary = {
	# 水在下面 ⇒ 湿：掉饱和、微提亮、偏冷一点点（湿石头是灰的，不是蓝的）
	"water": {"sat": 0.22, "val": 0.93, "cool": 0.12},
	# 冰在下面 ⇒ 结霜：更亮更冷
	"ice": {"sat": 0.50, "val": 1.10, "cool": 0.14},
	# 金属在下面 ⇒ 矿脉/锈：略提亮、掉一点饱和
	"metal": {"sat": 0.82, "val": 1.08, "cool": 0.02},
	# 核燃料在下面 ⇒ 余温从裂缝透上来：暖
	"core": {"sat": 1.06, "val": 1.06, "cool": -0.10},
	# 岩石在下面 ⇒ 悬浊/脏
	"rock": {"sat": 0.72, "val": 0.94, "cool": 0.04},
}
## 内层权重上限：完全被内层覆盖时最多吃多少调质（1.0 = 完全按内层走）
const SURFACE_INNER_STRENGTH: float = 1.0

# ============================ 星球底色调节（v277）============================
## 混色结果直接当 albedo 会偏脏（岩石棕 × 灰阶云带 = 泥色），这里统一抬饱和/明度。
## 1.0 = 不调。只影响观感，不影响任何判据。
const PLANET_SATURATE: float = 1.18
const PLANET_VALUE: float = 1.10

# ============================ INT 与战斗 [数值档 §5 / tech §五] ============================
const INT_MAX: float = 100.0             # 完整度上限
const INT_INIT: float = 100.0            # 初始完整度
const INT_FLOOR_ON_DEFEAT: float = 15.0  # 战败保底 15 [总纲 §5.1]
const INT_REPAIR_METAL_PER_POINT: float = 6.0   # 战后修补 6 M/点 [tech §五 / 数值档 §六开篇]
const ENEMY_INT_INIT: float = 100.0      # 白模敌球 INT（遭遇表接管前沿用）[白模]

## 狂顶之外唯一攻击：引力弹弓投射 [数值档 §5.1]
const PROJ_DAMAGE_BASE: float = 14.0     # 14 × k_sling(ρ) = 12.9–17.9 [数值档 §5.1]
const PROJ_DURATION: float = 0.45        # 投射物飞行时长 [白模]
const PROJ_KNOCKBACK: float = 0.45       # 命中击退位移（K_KB 换算在 sim 内）[白模]
const PROJ_VEL_PUSH: float = 0.8         # 命中后目标被推速度 [白模]
const HITSTOP_PROJ: float = 0.07         # 命中定帧 [白模]
const HITSTOP_WALL: float = 0.08         # 顶墙定帧 [白模]

# ============================ 三手段 [数值档 §5.1 / §5.2] ============================
const WINDUP_MIN: float = 1.5            # 前摇下限 [数值档 §5.2]
const WINDUP_MAX: float = 6.0            # 前摇上限 [数值档 §5.2]
const MEANS_SLING_WINDUP_K: float = 3.0  # 引力弹弓前摇 3×√(h/24)，clamp[1.5,6.0] [数值档 §5.1]
const MEANS_SLING_CD: float = 12.0       # 冷却 12s（S1 后 10s）[数值档 §5.1]
const MEANS_SLING_METAL: float = 10.0    # 消耗 M10 [数值档 §5.1]
const MEANS_SLING_ENERGY: float = 15.0   # 消耗 E15 [数值档 §5.1]
const MEANS_BOMBARD_WINDUP: float = 5.0  # 地表轰炸前摇 5s [数值档 §5.1]
const MEANS_BOMBARD_CD: float = 25.0     # 冷却 25s [数值档 §5.1]
const MEANS_BOMBARD_ENERGY: float = 45.0 # 消耗 E45 [数值档 §5.1]
const MEANS_BOMBARD_ISOTOPE: float = 5.0 # 消耗 I5 [数值档 §5.1]
const MEANS_BOMBARD_DAMAGE: float = 8.0  # 8×(1+0.4·sinθ) [数值档 §5.1]
const MEANS_BOMBARD_RANGE: float = 3.6   # 球心距 ≥3.6 单位（=WALL_HY）[数值档 §5.1/§5.3]；v6.1：校验点 = **起手瞬间**
const MEANS_BOMBARD_STOP_GD: float = 6.0 # 毁敌 1 位；自身 1 位停产 6 GD [数值档 §5.1]
const MEANS_REPAIR_WINDUP: float = 4.0   # 急救修补前摇 4s [数值档 §5.1]
const MEANS_REPAIR_CD: float = 20.0      # 冷却 20s [数值档 §5.1]
const MEANS_REPAIR_METAL: float = 40.0   # 消耗 M40 [数值档 §5.1]
const MEANS_REPAIR_ENERGY: float = 10.0  # 消耗 E10 [数值档 §5.1]
## 修补新增 I5：四道锁的第 1 道「资源池不相交」+ 第 4 道「机会成本显式化」
##   I5 是 4 个候选值里首次让「战斗内修补」贵过「战后修补」（75 EU vs 72 EU）的最小整数 [v6 §2.4]
const MEANS_REPAIR_ISOTOPE: float = 5.0  # [v6 §2.1 / §2.4]
const MEANS_REPAIR_HEAL: float = 12.0    # 自身 INT +12 [数值档 §5.1]
const MEANS_REPAIR_MAX_PER_BATTLE: int = 2  # 同场 ≤2 次 [数值档 §5.4]

# ==================== v6 战斗闭环（结算 / 敌方 DPS 口径 / 轰炸减益 / 战利品 / 面板）====================
## 敌方输出口径修正（E1）：**ENCOUNTER_DPS 是权威总量**（0.40–0.70 INT/s），2.6s 只是演出拍。
##   敌单发伤害 = ENCOUNTER_DPS[i] × ENEMY_ATTACK_INTERVAL = 1.04/1.30/1.56/1.82
##   ⚠️ PROJ_DAMAGE_BASE(14) 从此**不得出现在敌方伤害路径上**（它只属于玩家的引力弹弓）
const ENEMY_ATTACK_INTERVAL: float = 2.6      # 敌 AI 出手拍点（秒）[v6 §1.2 E1 / 白模 Timer]

## v282 enemy telegraph: the enemy winds up before ramming, so the player can read it
##   and interrupt it (any damage during the windup cancels the ram).
const ENEMY_WINDUP_SEC: float = 0.55
## 打断冷却：连续打断会让敌人变成木桩（一次都打不中玩家），所以打断后有 0.9s 免疫。
## 想让"打断"更强就调小，想让敌人更凶就调大。
const ENEMY_WINDUP_INTERRUPT_CD: float = 0.9
## 打断的效果不是"取消"，而是"削伤"（否则玩家一直点攻击，敌人永远打不出来）
const ENEMY_WINDUP_DAMP_MULT: float = 0.35
const ENEMY_DPS_JITTER_INTERVAL: float = 1.3  # 球体速度抖动拍点 [白模]
const ENEMY_DPS_JITTER_AMP: float = 0.6       # 抖动幅度 [白模]

## 战斗结局四态（§3.4）：**有序**判定 DRAW > LOSS > WIN > TIMEOUT
const BATTLE_NONE: int = 0        # 未结束
const BATTLE_WIN: int = 1         # 敌方碎
const BATTLE_LOSS: int = 2        # 我方碎
const BATTLE_DRAW: int = 3        # 同帧双碎（必须压最前，否则「同归于尽」变成随机结果）
const BATTLE_TIMEOUT: int = 4     # combat_time ≥ COMBAT_MAX_SEC 脱离

## 地表轰炸的敌 DPS 削减：叠乘 ×0.80，地板 ×0.50（= 基准 DPS 的一半）[v6 §2.3]
##   0.80 出处：v2 战斗「人口 −18%，火力 ∝ 人口」→ 每发 ×0.82，取整 ×0.80
##   地板理由：不能让 4 发轰炸把敌星打成木头；0.80³ = 0.512，第 4 发才触地板
const BOMBARD_DPS_MULT: float = 0.80     # [v6 §2.3]
const BOMBARD_DPS_FLOOR: float = 0.50    # [v6 §2.3]
## 伤害式 8×(1 + 0.4·sinθ)：θ = 目标薄弱带朝向与**轨道来袭方向 (0,−1)** 的夹角 [v6 §2.1]
const BOMBARD_APEX_MULT: float = 0.40    # [v6 §2.1]
const BOMBARD_ORBIT_DIR_X: float = 0.0   # 来袭方向（恒从上往下砸）[v6 §2.1]
const BOMBARD_ORBIT_DIR_Y: float = -1.0  # [v6 §2.1]

## 战利品三通道（RP / M / SM）[v6 §4.1]
##   RP = 3 × Tier ｜ M = ceil(敌INT / PROJ_DAMAGE_BASE) × MEANS_SLING_METAL × SALVAGE_RATIO ｜ SM = Tier
##   ⚠️ 推翻分层档 §4.4 的 6×Tier / 40×Tier（前者破总纲 §6.1 #4，后者是 v2 唯一没被压缩的收益）
const LOOT_RP_PER_TIER: float = 3.0      # [v6 §4.1]
const LOOT_SM_PER_TIER: float = 1.0      # [v6 §4.1]（取消 v2 的「上限 3」）
const SALVAGE_RATIO: float = 0.50        # 半价回收：「打出去一半，捡回一半，净亏一半」[v6 §4.1]
const DRAW_LOOT_RATIO: float = 0.50      # 双碎半额（RP/M 各 ceil 一半，SM 恒 0）[v6 §4.4]
const LOSS_METAL_SKIP: float = 0.25      # 战败被掠 25% 现有金属（v2 的 40% 在 60GD 局里等于破产）[v6 §3.3]
## ⚠️ 战败**不扣 GD**：v2 的 GD −10 与冻结口径 BUILD_GD_AVAIL = 56 直接冲突 [v6 §3.3]
const LOSS_GD_PENALTY: float = 0.0       # [v6 §3.3]

## 结算面板几何：[art-spec-v6-battle-result 一.1] 200×108 缓冲 px，居中落 (60,36)
##   战斗框内区（缓冲）= x 25–295 / y 7.5–172.5 ⇒ 面板四边净空 35/35/28.5/28.5（都 ≥28）
const RESULT_PANEL_W: float = 200.0      # [art-spec-v6 一.1]
const RESULT_PANEL_H: float = 108.0      # [art-spec-v6 一.1]
const RESULT_PANEL_X: float = 60.0       # [art-spec-v6 一.1]
const RESULT_PANEL_Y: float = 36.0       # [art-spec-v6 一.1]
const RESULT_LINE_COUNT: int = 8         # 八行，行序照 [v6 §5.1]
const RESULT_LINE_H: float = 6.0         # 设计口径行高 6 缓冲 px [v6 §5.2 尺寸预算]
const RESULT_PANEL_PAD: float = 4.0      # 面板内边距（缓冲 px，取 4 的倍数避免半格）[art-spec-v6 附表A]
## 面板配色只做明度差，不占用色相（色相预算全给「归属」）[art-spec-v6 一.4 / 一.5 / §10]
const RESULT_BORDER_PX: int = 1          # 缓冲内 1px 硬边：不用 HUD 的 2px 描边 + 4px 圆角
const RESULT_TEXT_BRIGHT: String = "E6ECF7"   # 最亮档：抬头 / 胜 / 唯一亮态
const RESULT_TEXT_DIM: String = "8C97AC"      # 降两档：正文 / 禁用但仍可辨
const RESULT_SLOT_DIM: String = "4A5468"      # 结算态底栏空槽（**不画斜杠**：斜杠语义归手段禁用）

# ==================== 战斗顶栏「球心距」读数（P0 / 需求 #11）[v6 §1.4 制作人裁决] ====================
## 为什么必须有：轰炸窗口（球心距 ≥3.6）在真实运动下只有约 25% 的时间开着（实测 p75 = 3.62、
## 中位数 2.41）。看不见这个数，玩家只会体验到「我按了 K 它说不行，不知道为什么」。
## 三态用**色相 + 明度双写**：可起手 = 我方青（「青 = 我在动」的同一份色相预算），
## 夹带域 = 敌色洋红（与青色相差 ~175°，永不误读），其余 = 暗灰（不再吸引注意）。
const HUD_RANGE_OK: String = "6BDBFF"         # 距 ≥ MEANS_BOMBARD_RANGE：可起手（我方青）[art-spec-v6 一.9]
const HUD_RANGE_NEAR: String = "8C97AC"       # 距 < 3.6：不可起手（暗灰，仍可辨 6.1:1）[art-spec-v6 §10]
const HUD_RANGE_SLAM: String = "FF5C8A"       # 距 ≤ SLAM_FOE_RANGE：现在狂顶能夹带（敌色）[art-spec-v6 一.9]
const HUD_RANGE_ZONE_SLAM: int = 0            # 三态码（互不相同，断言按它判）
const HUD_RANGE_ZONE_NEAR: int = 1
const HUD_RANGE_ZONE_OK: int = 2
## 底栏临时提示驻留时长（2s 后自动回到底栏原内容，不做永久覆盖）[v6 §1.4 需求 #11]
const HUD_HINT_SEC: float = 2.0

## 球心距 → 三态码。**唯一判据出处**：HUD 用它上色、断言用它判态，两边不可能算出两个答案
##   顺序硬要求：先判 ≤SLAM_FOE_RANGE（夹带域）—— 它同时也是 <3.6，否则被「不可起手」吞掉
static func range_zone(d: float) -> int:
	if d <= SLAM_FOE_RANGE:
		return HUD_RANGE_ZONE_SLAM
	if d < MEANS_BOMBARD_RANGE:
		return HUD_RANGE_ZONE_NEAR
	return HUD_RANGE_ZONE_OK

static func range_zone_color(d: float) -> String:
	match range_zone(d):
		HUD_RANGE_ZONE_SLAM: return HUD_RANGE_SLAM
		HUD_RANGE_ZONE_NEAR: return HUD_RANGE_NEAR
	return HUD_RANGE_OK


## 结算面板矩形（缓冲 px）——HUD 摆它、断言算它，两边不可能算出两个答案
static func result_panel_rect() -> Rect2:	return Rect2(Vector2(RESULT_PANEL_X, RESULT_PANEL_Y), Vector2(RESULT_PANEL_W, RESULT_PANEL_H))

## 战斗结局 → 文案（面板第 1 行；view 不自己拼枚举）
static func battle_result_name(r: int) -> String:
	match r:
		BATTLE_WIN: return "击碎"
		BATTLE_LOSS: return "失守"
		BATTLE_DRAW: return "同归于尽"
		BATTLE_TIMEOUT: return "脱离"
	return "—"


# ============================ MP 公式 [数值档 §6.1] ============================
const MP_INT: float = 0.30
const MP_COMBAT_NODE: float = 6.0
const MP_CROSS_NODE: float = 10.0
const MP_E_RATE: float = 0.10
const MP_POP: float = 0.05
const MP_BASE: float = 20.0

# ==================== v11 音频（音乐 / 音效）[audio-spec-v11] ====================
## 设计口径：**缺文件就是静音，不是哑掉整个游戏**。音频素材由制作人产，代码先铺管道：
##   music/<key>.ogg  → 三个界面各一首循环（galaxy / combat / manage）
##   sfx/<name>.ogg   → 战斗事件音（hit / wall / collide / bombard / defeat）
## 放 game/assets/audio/ 下（res://assets/audio），文件名与下面的表一一对应。
const AUDIO_BUS_MASTER: String = "Master"
const AUDIO_BUS_MUSIC: String = "Music"
const AUDIO_BUS_SFX: String = "SFX"
const AUDIO_MUSIC_DB: float = -6.0        # 音乐比总音量低一档（垫底，不抢战斗音效）
const AUDIO_SFX_DB: float = -2.0          # 音效略高，命中要有"到手"的感觉
const AUDIO_FADE_SEC: float = 1.2         # 换曲交叉淡入淡出时长
const AUDIO_SFX_VOICES: int = 6           # 音效并发声部（池化，不动态 new）
const AUDIO_MUSIC_DIR: String = "res://assets/audio/music"
const AUDIO_SFX_DIR: String = "res://assets/audio/sfx"
## 界面 → 音乐键（战斗/经营/航行各一首；结算沿用战斗那首，不单独做）
const AUDIO_MUSIC_KEYS: Dictionary = {
	"galaxy": "galaxy", "combat": "combat", "manage": "manage",
}
## 事件 → 音效名（arena_view 直接按事件类型取；这里列全，缺一项断言会红）
const AUDIO_SFX_NAMES: Array = ["hit", "wall", "collide", "bombard", "defeat", "engage"]

static func audio_music_key(iface: int) -> String:
	if iface == IFACE_COMBAT:
		return "combat"
	if iface == IFACE_MANAGE:
		return "manage"
	return "galaxy"

static func audio_music_path(key: String) -> String:
	if not AUDIO_MUSIC_KEYS.has(key):
		return ""
	return AUDIO_MUSIC_DIR + "/" + key + ".ogg"

static func audio_sfx_path(sfx_name: String) -> String:
	if not AUDIO_SFX_NAMES.has(sfx_name):
		return ""
	return AUDIO_SFX_DIR + "/" + sfx_name + ".ogg"

# ============================ RNG [总纲 §3.3] ============================
const RNG_SEED_DEFAULT: int = 20261030
const RNG_SPLITMIX_GOLDEN: int = -7046029254386353131  # 0x9E3779B97F4A7C15 有符号表示

# ============================================================================
# 字典镜像：给工具 / HUD / 测试做反射读取，值全部指向同一批常量（无重复数字）
# ============================================================================
const COMBAT: Dictionary = {
	"WALL_HX": WALL_HX, "WALL_HY": WALL_HY, "R": R, "GAP_BALL": GAP_BALL,
	"CRUISE": CRUISE, "SLAM_SPEED": SLAM_SPEED, "WALL_IMPACT_MIN": WALL_IMPACT_MIN,
	"K_IMP": K_IMP, "K_KB": K_KB,
	"CAMERA_SIZE_COMBAT": CAMERA_SIZE_COMBAT,
	"INTERFACE_SWITCH_SEC": INTERFACE_SWITCH_SEC, "LAYER_DRILL_SEC": LAYER_DRILL_SEC,
	"INT_MAX": INT_MAX, "INT_INIT": INT_INIT, "INT_FLOOR_ON_DEFEAT": INT_FLOOR_ON_DEFEAT,
	"SLOT_COUNT": SLOT_COUNT, "SLOT_LEVEL_MAX": SLOT_LEVEL_MAX,
}

const PLANET: Dictionary = {
	"TILT_MIN": TILT_MIN, "TILT_MAX": TILT_MAX, "SPIN_MIN_H": SPIN_MIN_H,
	"SPIN_MAX_H": SPIN_MAX_H, "RHO_MIN": RHO_MIN, "RHO_MAX": RHO_MAX, "RHO_INIT": RHO_INIT,
}

const CLOCK: Dictionary = {
	"GD_SECONDS": GD_SECONDS, "RUN_GD_MVS": RUN_GD_MVS, "BUILD_GD_AVAIL": BUILD_GD_AVAIL,
	"COMBAT_MAX_SEC": COMBAT_MAX_SEC,
}

const ECONOMY: Dictionary = {
	"ENERGY_CAP": ENERGY_CAP, "INIT_METAL": INIT_METAL, "INIT_ENERGY": INIT_ENERGY,
	"INIT_POP": INIT_POP, "INIT_ISOTOPE": INIT_ISOTOPE, "POP_BASE_GD": POP_BASE_GD,
	"SLOT_COUNT": SLOT_COUNT, "SLOT_LEVEL_MAX": SLOT_LEVEL_MAX, "TYPE_LIMIT": TYPE_LIMIT,
	"UPGRADE_COST_MULT": UPGRADE_COST_MULT, "UPGRADE_OUT_MULT": UPGRADE_OUT_MULT,
}

const ENCOUNTERS: Dictionary = {
	"COUNT": ENCOUNTER_COUNT, "GD": ENCOUNTER_GD, "INT": ENCOUNTER_INT,
	"DPS": ENCOUNTER_DPS, "WARN_GD": ENCOUNTER_WARN_GD, "GD_COST": ENCOUNTER_GD_COST,
}

const MP_WEIGHTS: Dictionary = {
	"int": MP_INT, "combat": MP_COMBAT_NODE, "cross": MP_CROSS_NODE,
	"e_rate": MP_E_RATE, "pop": MP_POP, "base": MP_BASE,
}



# ---------------------------------------------------------------- 科技/魔法树（v31：16 格）
## 形状（用户定稿）：**一条链，只有 3 个岔口**
##   第 1 层：选边（科技/魔法，2 选 1）→ 另一侧整条线本局锁死
##   第 2、3 层：**线性升级**（没有选择，就这么升）
##   第 4 层：**岔口**（2 选 1，方向不同）
##   第 5 层：线性升级
##   第 6 层：**结局岔口**（2 选 1）
## 一局 6 格，其中只有 3 次需要"选"。
const TREE_START_TP: float = 15.0
const TREE_START_MP: float = 15.0

const TREE_NODES: Array = [
	# ---- 第 1 层：选边 ----
	{"id": "craft", "layer": 1, "side": "tech", "name": "器械", "cost": 12.0, "unlock": "工坊（TP↑）｜地形：熔岩", "req_mat": "rock", "eff": "tp_rate", "val": 0.10},
	{"id": "rune",  "layer": 1, "side": "magic","name": "符文", "cost": 12.0, "unlock": "祭坛（MP↑）｜地形：以太结晶", "req_mat": "core", "eff": "mp_rate", "val": 0.10},
	# ---- 第 2 层：线性升级 ----
	{"id": "burn",     "layer": 2, "side": "tech", "name": "燃烧", "cost": 20.0, "unlock": "熔炉（TP↑↑）｜武器：火药桶", "req_mat": "rock", "eff": "bombard", "val": 0.15},
	{"id": "ethereal", "layer": 2, "side": "magic","name": "以太", "cost": 20.0, "unlock": "以太井（MP↑↑）｜人口健康↓", "req_mat": "core", "eff": "mp_rate", "val": 0.20},
	# ---- 第 3 层：线性升级 ----
	{"id": "machine", "layer": 3, "side": "tech", "name": "机械", "cost": 30.0, "unlock": "自动工坊（建造速度↑）", "req_mat": "metal", "eff": "build_speed", "val": 0.15},
	{"id": "circle",  "layer": 3, "side": "magic","name": "法阵", "cost": 30.0, "unlock": "法阵（相邻地形效果 +50%）", "req_mat": "core", "eff": "mp_rate", "val": 0.15},
	# ---- 第 4 层：岔口（每侧 2 选 1）----
	{"id": "barrel", "layer": 4, "side": "tech", "name": "炮膛", "cost": 45.0, "unlock": "重型炮膛（轰炸）｜弹药库", "req_mat": "metal", "eff": "bombard", "val": 0.20},
	{"id": "orbit",  "layer": 4, "side": "tech", "name": "航天", "cost": 45.0, "unlock": "轨道平台（远程打击）", "req_mat": "metal", "eff": "weapon_dmg", "val": 0.15},
	{"id": "curse",  "layer": 4, "side": "magic","name": "咒印", "cost": 45.0, "unlock": "咒印（敌 debuff：减速/削弱）", "req_mat": "core", "eff": "weapon_dmg", "val": 0.10},
	{"id": "law",    "layer": 4, "side": "magic","name": "律令", "cost": 45.0, "unlock": "星律（全场增益：自转/重力）", "req_mat": "core", "eff": "defense", "val": 0.10},
	# ---- 第 5 层：线性升级（两条岔口汇回来）----
	{"id": "industry","layer": 5, "side": "tech", "name": "工业体系", "cost": 60.0, "unlock": "全产能↑（建造/产出）", "req_mat": "metal", "eff": "build_speed", "val": 0.20},
	{"id": "chant",   "layer": 5, "side": "magic","name": "咏唱", "cost": 60.0, "unlock": "全场增益（战斗持续强化）", "req_mat": "core", "eff": "energy_cap", "val": 15.0},
	# ---- 第 6 层：结局岔口 ----
	{"id": "starship",  "layer": 6, "side": "tech", "name": "星舰引擎", "cost": 80.0, "unlock": "结局：出走", "req_mat": "metal", "eff": "weapon_dmg", "val": 0.20},
	{"id": "terraform", "layer": 6, "side": "tech", "name": "星球改造机", "cost": 80.0, "unlock": "结局：机械飞升", "req_mat": "metal", "eff": "build_speed", "val": 0.20},
	{"id": "planet_law","layer": 6, "side": "magic","name": "星之律令", "cost": 80.0, "unlock": "结局：共生", "req_mat": "core", "eff": "mp_rate", "val": 0.25},
	{"id": "burn_end",  "layer": 6, "side": "magic","name": "火之尽头", "cost": 80.0, "unlock": "结局：燃尽", "req_mat": "core", "eff": "bombard", "val": 0.25},
]

## 物质路线（v41）：吸收到新物质才解锁对应树格
## 元素进化线（v42）：**吸收到某种物质，才出现它那条线**
##   每条线 3 格，顺序递进；只有该物质在 routes_unlocked 里时才显示/可点。
## 生命链（v44）：物质演变之后唯一的推进线；走到「人」才有科技
## 12 道因果门（v157）：从地球史逆向推出来（docs/tech-tree-earth-reverse.md）
##   kind: "free" 开局即有 ｜ "rock" 岩石柱 ｜ "ocean" 海洋柱 ｜ "absorb" 吸收过星 ｜ "life" 生命推进 ｜ "time" 时间
## 失败分支（v160）：地球史里真实发生过的"死法"
const GATE_MARS_DEADLINE: float = 20.0   # 20 年还没形成磁场 ⇒ 大气被剥离（火星）
## 第二条水路（v170）：冰壳下的地下海——不是只有"表面海洋"一条路
const ICE_ROUTE_SHARE: float = 0.30      # 冰占母星 ≥30%
const ICE_ROUTE_ROCK: int = 4            # 且岩石柱 ≥4（有足够地热）

## 雪球地球（v187）：只挖海不推岩石 ⇒ 冰反照率升高，海被冻掉一层（可恢复）
const SNOWBALL_DEADLINE: float = 25.0
const SNOWBALL_OCEAN_MIN: int = 2

const OXYGEN_SAFE_OCEAN: int = 3         # 光合过门时海洋柱低于这个数 ⇒ 氧灾

## 有机分子（门 7，v162）：不同物质贡献不同的 CHNOPS 分
## 光合速度（v163）：海洋越深，氧化越快（基准 3 格 ×1.0，每多一格 +35%）
const OXYGEN_OCEAN_SPEED: float = 0.35
const OXYGEN_BASE_OCEAN: int = 3

const ORGANIC_NEED: float = 20.0
const ORGANIC_WEIGHTS: Dictionary = {
	"water": 35.0,    # 氢氧，最划算
	"ice": 25.0,      # 氢氧氮
	"core": 20.0,     # 碳氮
	"rock": 10.0,     # 磷硫
	"metal": 8.0,     # 铁硫辅因子
}

## 内容分层（v199）：一开始只给一条线，别把生命条件/星盟/谈判一次倒出来
## 一局结构（v200）：无时长上限，结束靠事件
const DEFEAT_LIMIT: int = 2          # 第 2 次战败 ⇒ 本局结束（死亡）
const SIGNAL_WINDOW: float = 30.0    # 四维之门窗口期（年）
const CLEAR_BUILT: int = 2           # 通关资格：建筑数
const CLEAR_LAYERS: int = 2          # 通关资格：建筑跨层数
const CLEAR_POP: float = 4.0         # 通关资格：人口

const LAYER_NAMES: Array = ["Ⅰ 荒芜", "Ⅱ 行星", "Ⅲ 生命", "Ⅳ 星际", "Ⅴ 文明"]
## 每层最多展开到第 N 道门
const LAYER_GATE_CAP: Array = [3, 6, 12, 12, 12]

const GATES: Array = [
	{"id": "star", "moment": "一束光照了进来。", "deps": [], "name": "恒星点燃", "kind": "free", "need": 0,
		"why": "光照是唯一的能量来源",
		"lever": "开局固定", "branch": "无"},
	{"id": "accrete", "moment": "尘埃抱成一团，开始自己压自己。", "deps": [], "name": "吸积成球", "kind": "free", "need": 0,
		"why": "有质量才谈得上分异",
		"lever": "选母星（岩石/水）", "branch": "无"},
	{"id": "dynamo", "moment": "铁沉下去，磁极立起来——风再也吹不走你的空气。", "deps": [], "name": "核幔分异 → 磁场", "kind": "rock", "need": 2,
		"why": "没有磁场，大气会被恒星风剥离（火星就是死在这）",
		"lever": "推岩石柱", "branch": "火星：20 年没过 ⇒ 大气剥离"},
	{"id": "ocean", "moment": "第一滴雨落地。四十亿年后，这里会有人游泳。", "deps": [], "name": "液态水", "kind": "ocean_or_ice", "need": 2,
		"why": "水是溶剂，也是温室的一部分",
		"lever": "推海洋柱，或冰下海（冰≥30% + 岩石柱≥4）", "branch": "无（只卡进度）"},
	{"id": "tectonic", "moment": "地壳开始移动，碳被拖回深处，气温稳住了。", "deps": ["ocean"], "name": "壳幔活动 / 碳循环", "kind": "carbon", "need": 3, "need2": 1,
		"why": "碳酸盐-硅酸盐循环要水和岩石一起参与，才把碳埋回去、气温不失控",
		"lever": "推岩石柱 3 + 海洋柱 1（水必须已经存在）", "branch": "无（只卡进度）"},
	{"id": "air", "moment": "有了气压，昼夜不再差一百度。", "deps": ["dynamo", "ocean"], "name": "原始大气", "kind": "rock_ocean", "need": 4, "need2": 2,
		"why": "火山排气 + 水汽 ⇒ 有大气压，温差才收得住",
		"lever": "岩石柱 4 + 海洋柱 2（前几道门的结果）", "branch": "火星：磁场缺失 ⇒ 永久锁死"},
	{"id": "organic", "moment": "碳、氢、氧、氮、磷、硫，凑齐了。", "deps": [], "name": "有机分子", "kind": "organic", "need": 20,
		"why": "CHNOPS 不会凭空出现，要从别的星身上拿",
		"lever": "吞噬敌星（水 35 / 冰 25 / 核 20 / 岩 10 / 金 8）", "branch": "无（吞得少就慢）"},
	{"id": "cell", "moment": "一层膜把反应关了起来——它开始复制自己。", "deps": [], "name": "细胞", "kind": "life", "need": 8, "organic_min": 30,
		"why": "膜把反应关起来，才谈得上遗传",
		"lever": "花科技点推进", "branch": "无"},
	{"id": "oxygen", "moment": "氧气第一次漫过大气。对厌氧的旧生命，这是毒。", "deps": ["cell"], "name": "光合 → 氧气", "kind": "time", "need": 10, "scales_ocean": true,
		"why": "大氧化事件：氧气是被生命自己造出来的",
		"lever": "等年份 + 挖深海洋（每多一格 +35% 速度）",
		"branch": "氧灾：海洋 < 3 过门 ⇒ 真核永久锁死"},
	{"id": "eukaryote", "moment": "一个细胞吞了另一个，没有消化掉，而是合作了。", "deps": ["oxygen"], "name": "真核 / 多细胞", "kind": "time", "need": 8, "organic_min": 45, "organic_min_volatile": 10,
		"why": "有氧呼吸效率高一个数量级（需要上一步的氧）",
		"lever": "等年份", "branch": "无"},
	{"id": "animal", "moment": "有东西第一次用神经感知方向，爬上了岸。", "deps": ["oxygen", "tectonic"], "name": "复杂动物", "kind": "land_oxygen", "need": 5, "need2": 4,
		"why": "陆地要够大、氧要够多，动物才爬得上去",
		"lever": "推岩石柱 5 + 光合后 4 年", "branch": "无（缺哪条写哪条）"},
	{"id": "human", "moment": "他们抬头看两颗太阳，第一次给它起了名字。", "deps": ["animal"], "name": "人", "kind": "life", "need": 16, "since_gate": 10, "since_years": 3,
		"why": "终点：会造工具、会说话",
		"lever": "花科技点推进", "branch": "无"},
]

const LIFE_STEPS: Array = [
	{"id": "life", "name": "生命", "cost": 8.0},
	{"id": "human", "moment": "他们抬头看两颗太阳，第一次给它起了名字。", "deps": ["animal"], "name": "人", "cost": 16.0},
]
## 阶段（v156）：1 = 无生命（开局）｜2 = 一些生命｜3 = 人
const LIFE_STAGE_NAMES: Array = ["无生命", "生命", "人"]
## 生命条件（v82）：五条硬条件，缺一条就推不动生命
## 和平解锁（v86）：不打架也能拿到金属线——岩石柱够深 + 矿场够高级
const PEACE_METAL_ROCK_STEP: int = 4
const PEACE_METAL_MINE_LEVEL: int = 2

## v193：以下 LIFE_* 常量属于已退役的"三条件"模型，仅保留给旧测试引用，
## 运行时代码（sim / view）已不再读取。新增判据请写进 GATES。
const LIFE_LAND_ROCK_STEP: int = 2
const LIFE_AIR_ROCK_STEP: int = 2
const LIFE_AIR_OCEAN_STEP: int = 2
const LIFE_WATER_OCEAN_STEP: int = 2
const LIFE_PHOSPHORUS_ROCK_STEP: int = 3
const LIFE_METAL_ROCK_STEP: int = 4
const LIFE_STABLE_YEARS: float = 8.0
const LIFE_STABLE_MAX_VIOLENCE: float = 3.0

const LIFE_NEED_GEO: int = 2
const GEO_STEP_TP: float = 6.0      # 每推一格地质给多少科技点（物质演变养生命链）      # 物质至少推进 2 格（有水/玄武岩）才开始有生命

const MAT_LINES: Dictionary = {
	"rock": {"name": "岩石", "nodes": [
		{"id": "mat_rock_1", "name": "石工", "cost": 8.0, "unlock": "建造速度 ↑", "eff": "build_speed", "val": 0.10},
		{"id": "mat_rock_2", "name": "石墙", "cost": 14.0, "unlock": "防御 ↑", "eff": "defense", "val": 0.08},
		{"id": "mat_rock_3", "name": "石械", "cost": 22.0, "unlock": "投掷力度 ↑", "eff": "throw_power", "val": 0.12},
		{"id": "mat_rock_4", "name": "星核锻造", "cost": 34.0, "unlock": "武器伤害 ↑", "eff": "weapon_dmg", "val": 0.1},
	]},
	"water": {"name": "水", "nodes": [
		{"id": "mat_water_1", "name": "水轮", "cost": 8.0, "unlock": "能量产出 ↑", "eff": "energy_rate", "val": 0.15},
		{"id": "mat_water_2", "name": "水渠", "cost": 14.0, "unlock": "粮食 ↑", "eff": "food_yield", "val": 0.15},
		{"id": "mat_water_3", "name": "水力机", "cost": 22.0, "unlock": "建造速度 ↑", "eff": "build_speed", "val": 0.10},
		{"id": "mat_water_4", "name": "潮汐电站", "cost": 34.0, "unlock": "能量产出 ↑", "eff": "energy_rate", "val": 0.18},
	]},
	"metal": {"name": "金属", "nodes": [
		{"id": "mat_metal_1", "name": "冶炼", "cost": 8.0, "unlock": "金属产出 ↑", "eff": "metal_rate", "val": 0.20},
		{"id": "mat_metal_2", "name": "合金", "cost": 14.0, "unlock": "防御 ↑", "eff": "defense", "val": 0.10},
		{"id": "mat_metal_3", "name": "铸械", "cost": 22.0, "unlock": "武器伤害 ↑", "eff": "weapon_dmg", "val": 0.15},
		{"id": "mat_metal_4", "name": "合金骨架", "cost": 34.0, "unlock": "防御 ↑", "eff": "defense", "val": 0.1},
	]},
	"core": {"name": "核燃料", "nodes": [
		{"id": "mat_core_1", "name": "提纯", "cost": 8.0, "unlock": "能量上限 ↑", "eff": "energy_cap", "val": 20.0},
		{"id": "mat_core_2", "name": "热机", "cost": 14.0, "unlock": "科技点 ↑", "eff": "tp_rate", "val": 0.20},
		{"id": "mat_core_3", "name": "熔炉", "cost": 22.0, "unlock": "轰炸伤害 ↑", "eff": "bombard", "val": 0.20},
		{"id": "mat_core_4", "name": "聚变芯", "cost": 34.0, "unlock": "能量上限 ↑", "eff": "energy_cap", "val": 80},
	]},
	"ice": {"name": "冰", "nodes": [
		{"id": "mat_ice_1", "name": "冰窖", "cost": 8.0, "unlock": "粮食保存 ↑", "eff": "food_yield", "val": 0.10},
		{"id": "mat_ice_2", "name": "冷媒", "cost": 14.0, "unlock": "冷却效率 ↑", "eff": "cooling", "val": 0.20},
		{"id": "mat_ice_3", "name": "冷冻机", "cost": 22.0, "unlock": "人口健康 ↑", "eff": "health", "val": 0.15},
		{"id": "mat_ice_4", "name": "低温超导", "cost": 34.0, "unlock": "冷却 ↑", "eff": "cooling", "val": 0.2},
	]},
}

## 星球纯色（v49）：母星不贴世界地图，**按组成混色**——全是岩石就是岩石色，全是水就是全蓝
## 星球构造（v51）：同样的比例，**摆法不同 → 效果不同**
##   shell = 外壳（最外层），core = 内核；share 由 composition 决定
## 中层（v99）：外壳之下还能再套一层，各给一种不同加成
## 内核（v100）：第三层，给的是"长线"加成（研究/上限/冷却）
const CORE_EFFECTS: Dictionary = {
	"rock": {"key": "tp_rate", "val": 0.06},
	"water": {"key": "mp_rate", "val": 0.06},
	"metal": {"key": "defense", "val": 0.03},
	"core": {"key": "energy_cap", "val": 50.0},
	"ice": {"key": "cooling", "val": 0.08},
}
## 结构加成上限（审计用）：三层叠起来也不能无限强
## 构造的重量代价（v104）：每多一层，球更重 ⇒ 投掷与转向更吃力
const STRUCT_MASS_PER_LAYER: float = 0.05
const STRUCT_MAX_DEFENSE: float = 0.25

## 撞击特效（v101）：外壳材质决定"第一下撞上去发生什么"，一场一次
## 中层受击特效（v102）：被撞的时候发生什么（一场一次）
## 内核背水一战（v103）：玩家 INT 低于 30% 时触发一次
const CORE_LAST_STAND_RATIO: float = 0.30
const CORE_LAST_STAND_BLAST: float = 12.0    # 核：自爆
const CORE_LAST_STAND_HEAL: float = 0.15     # 水：回复 15% INT
const CORE_LAST_STAND_PUSH: float = 3.5      # 岩石：推开敌人
const CORE_LAST_STAND_STUN: float = 2.5      # 冰：敌不能冲锋

const MANTLE_GUARD_ICE_CUT: float = 0.20     # 冰：这次碰撞伤害 −20%
const MANTLE_GUARD_METAL_REFLECT: float = 2.0 # 金属：反弹 2 点
const MANTLE_GUARD_CORE_REFLECT: float = 3.0  # 核：反弹 3 点
const MANTLE_GUARD_ROCK_CUT: float = 2.0      # 岩石：这次少受 2 点
const MANTLE_GUARD_WATER_PUSH: float = 2.5    # 水：把敌弹开

const SHELL_IMPACT_ROCK_EXTRA: float = 3.0    # 岩石：震波额外伤害
const SHELL_IMPACT_CORE_EXTRA: float = 2.0    # 核：灼烧额外伤害
const SHELL_IMPACT_ICE_STUN: float = 2.0      # 冰：敌 2 秒不能冲锋
const SHELL_IMPACT_WATER_PUSH: float = 3.0    # 水：把敌弹开

const MANTLE_EFFECTS: Dictionary = {
	"rock": {"key": "build_speed", "val": 0.06},
	"water": {"key": "energy_rate", "val": 0.08},
	"metal": {"key": "defense", "val": 0.05},
	"core": {"key": "weapon_dmg", "val": 0.08},
	"ice": {"key": "cooling", "val": 0.10},
}

const STRUCT_SHELL_ROCK_COLLIDE: float = 0.60   # 岩石外壳：碰撞伤害 +60%（按岩石占比加权）
const STRUCT_SHELL_WATER_THROW: float = 0.20    # 水外壳：投掷更滑（力度 +20%）
const STRUCT_SHELL_METAL_ARMOR: float = 0.25    # 金属外壳：防御 +25%
const STRUCT_MIN_SHARE: float = 0.05            # 低于 5% 不能单独成层

## 四场遭遇用哪张材质（t1-t6 出的图）：拾荒→沙尘 / 冰壳→冰 / 熔核→熔岩 / 蜂巢→金属
const ENCOUNTER_MAT: Array = ["dust", "ice", "lava", "metal"]

## Kingdom 平涂（v56）：三档硬边 + 一个大剪影特征，全部程序生成
##   base = 中间调，dark = 暗部，light = 亮部/特征色；feature = 大特征类型
const FLAT_PALETTES: Dictionary = {
	"lava": {"base": Color("#4a3a32"), "dark": Color("#1d1416"), "light": Color("#f07a26"), "feature": "rift"},
	"ice": {"base": Color("#9fd9ec"), "dark": Color("#1c4a68"), "light": Color("#f2fbff"), "feature": "cracks"},
	"water": {"base": Color("#256b78"), "dark": Color("#0f3a45"), "light": Color("#8fe0d4"), "feature": "continents"},
	"metal": {"base": Color("#55616d"), "dark": Color("#242c36"), "light": Color("#b3c3cf"), "feature": "grid"},
	"dust": {"base": Color("#96744b"), "dark": Color("#4f3826"), "light": Color("#e6c79a"), "feature": "dunes"},
	"algae": {"base": Color("#2f5a2a"), "dark": Color("#16301a"), "light": Color("#8fc25a"), "feature": "blobs"},
}
const FLAT_TEX_W: int = 256
const FLAT_TEX_H: int = 128

## 说客（v59）：花能量发意识波，换"盟约"；每份盟约让后续敌星好战 -1（最低 0）
## 暴力指数（v64）：打得多就涨，谈得成就降；太高就没人愿意听你说
const VIOLENCE_PER_BATTLE: float = 2.0
const VIOLENCE_PER_ABSORB: float = 3.0
const VIOLENCE_DECAY_PER_SEC: float = 0.05
const VIOLENCE_TALK_BLOCK: float = 6.0
const VIOLENCE_TALK_RELIEF: float = 1.5

const TALK_COST: float = 25.0
const TALK_AGGRO_REDUCE: float = 1.0
## v69：每份盟约的实体回报（不然"只谈不打"在经济上永远亏）
## v71：盟约可以"花"——战斗中呼叫友军火力，消耗 1 份盟约
const AID_DAMAGE: float = 8.0
const ALLIANCE_BUILD_SPEED: float = 0.05
const ALLIANCE_ENERGY_RATE: float = 0.03
const TALK_MAX: int = 3
## v67：名声清白（暴力 ≤ 2）时，盟约上限 +2 —— 让"只谈不打"真的能活
const VIOLENCE_CLEAN: float = 2.0
const TALK_MAX_CLEAN_BONUS: int = 2

## 四维遗言（v73）：体积第一次跨过这个值时触发一次，得到"四维视角"
const FOUR_D_AT_VOLUME: float = 1.60
const FOUR_D_ENERGY_RATE: float = 0.10
const FOUR_D_AT_LIFE_STEP: int = 2   # v156：生命走完（人出现）就算撞见四维   # 走生命路线也能撞见（推到第 4 格）

## 原始召唤（v73）：科技与魔法各至少 2 格 + 3 份盟约 ⇒ 可以发动一次
const PRIMAL_PATH_PICKS: int = 4   # v89: 走通一条线（本侧 >=4 格）
const PRIMAL_SIDE_PICKS: int = 2   # 旧值，仅兼容
const PRIMAL_MIN_ALLIANCES: int = 3
const PRIMAL_BONUS: float = 0.25

## 确定性事件（v92）：由玩家状态触发，不看随机数，一次性
##   id / 触发说明 / 文案 / 一次性奖励（rp）
## 盟军舰队（v94）：接受联盟邀请后才能雇；开战时自动削敌
## 背叛（v95）：入盟之后再吞噬 = 撕毁盟约
## 吞噬者路线（v96）：背叛之后走的那条路——永久外交封锁，换更强的吞噬
## 路线专属手段（v114）
## 路线专属遭遇（v115）：同一场仗，不同路线遇到的是不同的东西
const ROUTE_ESCORT_ENERGY: float = 10.0     # 外交：护送商队，开战给补给
const ROUTE_REVENGE_METAL: float = 15.0     # 暴力：复仇舰队，开战抢到金属
const ROUTE_DEVOUR_ENERGY: float = 5.0      # 吞噬者：残骸里捞点能量

const DEVOUR_BURST_DAMAGE: float = 15.0    # 吞噬者：烧体积换一次重击
const DEVOUR_BURST_VOLUME: float = 0.10    # 每次消耗 0.1 体积
const WAR_SCAR_DAMAGE: float = 0.05        # 暴力路线：每场打过的仗 +5% 武器（上限 4 场）
const DEVOURER_AWAKE_ABSORBS: int = 4   # 吞满 4 颗 ⇒ 吞噬者觉醒（结局分支）
const DEVOURER_GROWTH: float = 0.50     # 吸收成长 +50%
const DEVOURER_DAMAGE: float = 0.10    # 武器伤害 +10%

const BETRAYAL_VIOLENCE: float = 4.0
const BETRAYAL_RP_LOSS: float = 20.0

const FLEET_COST_METAL: float = 60.0
const FLEET_COST_ENERGY: float = 40.0
const FLEET_MAX: int = 2
const FLEET_ENEMY_CUT: float = 0.15   # 每艘舰削敌 INT 15%（开战一次性）

const EVENTS: Array = [
	{"id": "first_blood", "text": "星盟广播：你动手了。此后每一次碰撞都会被记录。", "rp": 10.0},
	{"id": "warn_violence", "text": "联盟警告：暴力指数超过 6，说客已无人愿听。", "rp": 0.0},
	{"id": "snowball", "text": "海洋冻上了。冰把阳光反射回太空，这颗星正在变白。", "rp": 0.0},
	{"id": "humanity", "text": "有人了。第一批人站在海岸上，抬头看两颗太阳。", "rp": 0.0},
	{"id": "mars", "text": "大气被剥离了。没有磁场，风把一切都吹走了。", "rp": 0.0},
	{"id": "oxygen_crisis", "text": "氧气成了毒。第一批生命大面积死亡，生态停住了。", "rp": 0.0},
	{"id": "four_d", "text": "黑匣子彻底三维化。祂只留下一句：水干了，鱼死了。", "rp": 0.0},
	{"id": "devourer_awake", "text": "吞噬者觉醒：四颗星在你体内，剩下的宇宙听见了你的名字。", "rp": 0.0},
	{"id": "devourer", "text": "吞噬者：盟约烧尽之后，你的球开始以别人的物质为食。", "rp": 0.0},
	{"id": "betrayal", "text": "联盟通告：你吞下了一颗盟友的星。盟约作废，舰队召回。", "rp": 0.0},
	{"id": "ally_invite", "text": "联盟邀请：你一次都没开战，却被 5 颗星接纳。要不要来坐坐？", "rp": 30.0},
]

const MAT_COLORS: Dictionary = {
	"rock": Color("#6b5a48"),
	"water": Color("#2f6fb0"),
	"metal": Color("#8b8f96"),
	"core": Color("#b4552f"),
	"ice": Color("#a8d8e8"),
}

const MAT_NAMES: Dictionary = {
	"rock": "岩石", "water": "水", "metal": "金属", "core": "核燃料", "ice": "冰",
}
const TREE_ENDING_UNFINISHED: String = "尚未定型"

static func tree_node(id: String) -> Dictionary:
	for n in TREE_NODES:
		if String(n["id"]) == id:
			return n
	return {}

static func tree_layer_nodes(layer: int) -> Array:
	var out: Array = []
	for n in TREE_NODES:
		if int(n["layer"]) == layer:
			out.append(n)
	return out

# ---------------------------------------------------------------- 地质工程（v26：物质层交给玩家）
# ---------------------------------------------------------------- 投掷 / 掠过（v35）
## 只有碰撞：左键朝方向扔球。力度是速度增量，冷却保证不能连点刷。
const THROW_SPEED: float = 9.0     # 必须明显高于 COLLIDE_V_MIN(6.0)，否则扔出去也不掉血（v35 实测 bug）
## 开局双方都**没有远程**：只有碰撞。以后靠"火药"解锁玩家远程
## 冲撞（v39）：敌方不再发弹幕，改成周期性朝玩家猛冲；贴身那一下结算伤害
const ENEMY_RAM_SPEED: float = 7.5
const ENEMY_RAM_WINDOW: float = 0.55
const ENEMY_RAM_GRAZE: float = 1.0     # 1.0 = 假定贴身。擦过/躲避收益留到下轮（会改数值口径）
const ENEMY_RANGED_ENABLED: bool = false    # ⚠️ 暂为 true：4 场承伤断言都按"敌方开火"校准，改 false 要重算全部数值
## 拖拽投掷：按住左键拖出去，拖得越远越用力
const THROW_DRAG_FULL_PX: float = 160.0
const THROW_POWER_MIN: float = 0.45
const THROW_POWER_MAX: float = 1.8
const THROW_CD: float = 0.95    # v40：略微降一点（原 1.2）
## 主动攻击（v40）：朝对手突进，撞上就额外打一下
const STRIKE_CD: float = 0.9
const STRIKE_SPEED: float = 11.0
const STRIKE_WINDOW: float = 0.6
const STRIKE_DAMAGE: float = 4.0
const SERVE_TIMEOUT: float = 4.0   # 开球最多等 4 秒，超时自动开打（防卡死）
## 掠过：好战 >= 这个值就逃不掉；逃不掉按比例扣（都有封顶，度可控）
## 每场的好战点数（0–10）：>= FLEE_AGGRO_BLOCK 就逃不掉
const ENCOUNTER_AGGRO: Array = [3.0, 5.0, 7.0, 9.0]

## 敌星的岩石构成（v35）：赢下来可以吸收
## 遭遇变体（v106）：同一颗敌星在不同局里有不同构成（由局号确定性决定，不随机）
##   variants[i] 里放该场的基础表之外的备选构成；选哪一套 = (seed + i) % (1 + variants[i].size())
const ENCOUNTER_VARIANTS: Array = [
	[{"rock": 0.70, "core": 0.30}, {"rock": 0.95, "ice": 0.05}],
	[{"rock": 0.35, "ice": 0.65}, {"rock": 0.60, "water": 0.40}],
	[{"rock": 0.55, "metal": 0.45}, {"rock": 0.25, "metal": 0.30, "core": 0.45}],
	[{"metal": 0.75, "ice": 0.25}, {"rock": 0.20, "metal": 0.40, "core": 0.40}],
]

const ENCOUNTER_COMPOSITION: Array = [
	{"rock": 0.85, "ice": 0.15},
	{"rock": 0.55, "ice": 0.45},
	{"rock": 0.40, "metal": 0.60},
	{"rock": 0.30, "metal": 0.50, "core": 0.20},
]
## 吸收：只吸自己没有的种类；体积按成长量涨；同时给一点资源
const ABSORB_GROWTH: float = 0.18          # 每次吸收星球体积增加
const ABSORB_METAL: float = 25.0
const ABSORB_RP: float = 5.0
const FLEE_HOSTILITY: float = 2.0      # 掠过一次，全星系敌意上涨
const FLEE_AGGRO_BLOCK: float = 6.0
const FLEE_FAIL_METAL: float = 0.10
const FLEE_FAIL_METAL_CAP: float = 15.0
const FLEE_FAIL_ENERGY: float = 0.10
const FLEE_FAIL_ENERGY_CAP: float = 20.0
const FLEE_FAIL_HP: float = 0.06

const STELLAR_ENERGY_PER_YEAR: float = 6.0   # v156：前期唯一的能量来源（恒星），够推地质，不够挥霍
const GEO_STEP_ENERGY: float = 20.0
const GEO_MAX_STEP: int = 6
## 两条独立的物质演进线（v46）：**海洋与岩石是两条不同的柱，不是同一串换个顺序**
const GEO_LINES: Dictionary = {
	"rock": {
		"name": "岩石之柱", "color": "e0a83c",
		"steps": ["rock", "basalt", "ore", "metal", "alloy", "core"],
		"payoff": "中期资源 + 陆地（陆生动物需要它）", "payoff_early": "地壳与地热",
	},
	"ocean": {
		"name": "海洋之柱", "color": "4aa8d8",
		"steps": ["water", "seawater", "paramecium", "algae_bloom", "fish", "amphibian"],
		"payoff": "孕育生命（海洋是生命的摇篮）", "payoff_early": "水与挥发物",
	},
}
## 新物质的显示名（老物质复用 ELEMENT_NODES 里的名字）
const GEO_STEP_NAMES: Dictionary = {
	"seawater": "海水", "paramecium": "草履虫", "algae_bloom": "藻华",
	"fish": "鱼", "amphibian": "两栖",
}

const GEO_BIASES: Dictionary = {
	"ocean": {"name": "海洋", "desc": "水多、温和 ⇒ 更容易孕育生命",
		"order": ["basalt", "ore", "alloy", "metal", "core", "lava"], "favors": "life"},
	"rock":  {"name": "岩石", "desc": "干、硬 ⇒ 后期物资更多",
		"order": ["lava", "basalt", "ore", "metal", "alloy", "core"], "favors": "material"},
}

# ---------------------------------------------------------------- 星图（v49 白模）
## 为什么先做白模：星图的价值在「看一眼就知道那边有什么」，不在格子多。
## 本版只做四向 + 三条信息（有什么 / 危险 / 资源），**不改任何数值**：选向只记录，
## 等文案与手感定下来，再让方向去改变遭遇（那是下一版的事）。
const STAR_DIRECTIONS: Array = ["north", "east", "south", "west"]
const STAR_DIR_NAMES: Dictionary = {
	"north": "北上", "east": "东行", "south": "南下", "west": "西行",
}
const STAR_REGIONS: Dictionary = {
	"north": {
		"name": "碎冰带",
		"there": "成片的浮冰和冻裂的壳，航道窄",
		"risk": "低温：敌星外壳硬，硬碰吃亏",
		"gain": "冰多（通往冷冻机那条物质线）",
		"mods": {"enemy_int": 1.12, "enemy_dps": 1.00, "loot_rp": 1.05, "loot_m": 1.00},
	},
	"east": {
		"name": "熔核通道",
		"there": "一条被熔岩顶开的航道，亮得刺眼",
		"risk": "敌星爆发强，开战前 30 秒最凶",
		"gain": "核燃料多（通往熔炉那条线）",
		"mods": {"enemy_int": 1.05, "enemy_dps": 1.15, "loot_rp": 1.15, "loot_m": 1.00},
	},
	"south": {
		"name": "旧战场",
		"there": "打烂的船壳堆成山，没人收尸",
		"risk": "敌星多但散，好战点数低（容易掠过）",
		"gain": "金属多（通往铸械那条线）",
		"mods": {"enemy_int": 0.95, "enemy_dps": 0.95, "loot_rp": 1.00, "loot_m": 1.30},
	},
	"west": {
		"name": "荒芜带",
		"there": "几乎没有任何信号的空白区",
		"risk": "很安静，但也没有战利品",
		"gain": "少：安全，适合攒经济",
		"mods": {"enemy_int": 0.88, "enemy_dps": 0.90, "loot_rp": 0.70, "loot_m": 0.70},
	},
}

## 方向对应的"敌方主物质"（v51）：北=冰、东=核燃料、南=金属、西=无（荒芜带不偏）
##   偏向强度：把基础构成先乘 (1 − bias)、再给这种物质加上 bias，最后归一化。
##   bias = 0.35 ⇒ 原本没有它的敌星，也会带上三成多，赢了就能吸收到这条线。
const STAR_MAT_BIAS: float = 0.35
const STAR_REGION_MAT: Dictionary = {
	"north": "ice", "east": "core", "south": "metal", "west": "",
}

static func star_mat(dir: String) -> String:
	return String(STAR_REGION_MAT.get(dir, ""))

## 方向对数值的影响（v50）：只读这张表，别在 sim 里写死
##   enemy_int / enemy_dps：乘在敌星身上；loot_rp / loot_m：乘在战利品上
##   没选向时一律 1.0（等于没这回事）
static func star_mod(dir: String, key: String) -> float:
	var r: Dictionary = STAR_REGIONS.get(dir, {})
	var mods: Dictionary = r.get("mods", {})
	return float(mods.get(key, 1.0))

static func star_region(dir: String) -> Dictionary:
	return STAR_REGIONS.get(dir, {})

static func star_dir_name(dir: String) -> String:
	return String(STAR_DIR_NAMES.get(dir, "未定向"))

# ---------------------------------------------------------------- 元素图（v20：28 格 · 纯结构）
## 结构定稿见 docs/design-v19-tree-definitive.md：
##   物质 9 → 生命链 7 → 科技 6 / 魔法 5 → 合流 1
## 契约（v16）：
##   1) 两枝的入口都必须是「人」（tools / ethereal 的 parents 含 human）
##   2) 材料仍然回头吃物质线（超导体要合金、以太要星核、炮膛要合成燃料）
## 本轮**不含经济**：所有 cost = 0、所有 eff 为空。价格与效果等后面几版再接。
const ELEMENT_BASE: Array = ["rock", "fire", "water"]
const ELEMENT_FORESIGHT: int = 3

## 迁移开关：elements = 元素图；grid3x3 = 旧的 3×3（保留一版用于回退）
const ELEMENT_TECH_MODE: String = "web20"   # v27：默认走 20 格互斥树；"elements" 保留旧元素图

## 列顺序（面板按它摆列；前瞻三格按各线自己的顺序往后看）
const ELEMENT_LINES: Array = ["matter", "life", "tech", "magic", "fusion"]
const ELEMENT_LINE_NAMES: Dictionary = {
	"matter": "物质", "life": "生命", "tech": "科技", "magic": "魔法", "fusion": "合流",
}
const ELEMENT_LINE_ORDER: Dictionary = {
	"matter": ["rock", "fire", "water", "lava", "basalt", "ore", "metal", "alloy", "core"],
	"life": ["organic", "cell", "algae", "plant", "animal", "human", "civ"],
	"tech": ["tools", "superconductor", "fuel", "machine", "barrel", "starship"],
	"magic": ["ethereal", "dust", "rune", "ritual", "chant"],
	"fusion": ["plate", "spiritplant", "phasecannon", "engine"],
}

## ---------------------------------------------------------------- 科技经济（v254 惰性数据）
## 见 docs/tech-tree-plan.md §三。**默认关闭**：现在只把曲线写好、可断言，
## 等 EP 来源定了再打开（打开前 element_cost() 恒返 0，游戏行为不变）。
const ELEMENT_ECON_ENABLED: bool = true   # v257：元素图开始花 EP（价格按 §三 公式）
const ELEMENT_COST_BASE: Dictionary = {
	"matter": 10.0, "life": 14.0, "tech": 16.0, "magic": 18.0, "fusion": 60.0,
}
## tier 1..9 的倍率（线上第几个节点）
const ELEMENT_COST_MULT: Array = [1.0, 1.6, 2.4, 3.4, 4.6, 6.0, 7.6, 9.4, 11.4]

## v259：元素图的效果并进 sim 的 effects()（战斗/收益都读它）。**已打开**。
## 过程记录：一开始打开时 8 条战斗/战利品标定断言全红，我以为是"平衡被改了"，
## 实际是合并代码把倍率类写成 `a + b`（两边都是 1+Σval）⇒ 1.21 变 2.21，伤害翻倍。
## 改成 `a + b - 1.0` 后，那 8 条一条没改就全绿 —— 说明元素效果本来就在设计容差内。
## 如果以后再有人想关掉这个开关：先跑一遍断言，确认是不是又犯了同样的错。
const ELEMENT_EFFECTS_IN_SIM: bool = true

## EP 来源（v256）：首次抵达一个星区给多少。置 0 = 关掉这个来源。
## 标定依据（实测）：`starmap.can_pick()` 规定"本局只能定向一次"，
## 所以一局最多拿 1 次 EP。**全树 1889 EP**（v265 加 3 个合流后从 1445 涨上来）：
##   150 → 约 12.6 局点满，单局能点 4-6 个浅层节点
##   120 → 约 15.7 局（v265 之前的值，加完合流就偏慢了）
##   25  → 要 75 局，等于没有（第一版就是这个数）
const EP_PER_NEW_REGION: float = 150.0
## 自动存档间隔（秒）。太短会频繁写盘，太长掉线丢进度。
const AUTOSAVE_SEC: float = 60.0
## 开局白送的 EP（对齐 TREE_START_TP 的做法：不让人开局一步都点不动）
const EP_START: float = 120.0


## 该节点在它自己线上的序号（1 起）；找不到返回 0
static func element_tier(id: String) -> int:
	for line in ELEMENT_LINE_ORDER.keys():
		var arr: Array = ELEMENT_LINE_ORDER[line]
		for i in range(arr.size()):
			if String(arr[i]) == id:
				return i + 1
	return 0


## 按规划公式算出的"建议价"（不受开关影响，纯参考/断言用）
static func element_cost_proposed(id: String) -> float:
	var n: Dictionary = element_node(id)
	if n.is_empty():
		return 0.0
	var line: String = String(n["line"])
	var tier: int = element_tier(id)
	if tier <= 0:
		return 0.0
	var base: float = float(ELEMENT_COST_BASE.get(line, 10.0))
	var mi: int = clampi(tier - 1, 0, ELEMENT_COST_MULT.size() - 1)
	return round(base * float(ELEMENT_COST_MULT[mi]) * 2.0) / 2.0   # 取整到 0.5


## 实际生效价：开关关着就恒 0（保证不偷偷改玩法）
static func element_cost(id: String) -> float:
	if not ELEMENT_ECON_ENABLED:
		return 0.0
	return element_cost_proposed(id)


## 阶段（v16）：纯派生 —— 已解锁集合里出现的最高档生命节点
const STAGE_NODES: Dictionary = {
	"2": ["organic"],
	"3": ["cell", "algae", "plant", "animal"],
	"4": ["human"],
	"5": ["civ"],
}
const STAGE_NAMES: Array = ["", "荒芜", "有机", "生命", "智慧", "文明"]

## 允许"没有效果、也没有下游"的末端（本轮还没接玩法效果，先显式登记）
const ELEMENT_KEY_ONLY: Array = ["starship", "chant", "engine"]

## v258：允许“没有数值效果”的节点白名单。审计断言要求：
## 每个节点要么有 eff，要么在这张表里（末端/纯门），否则报错 —— 防止以后再出现“点了没用”。
const ELEMENT_NO_EFFECT_OK: Array = [
	"rock", "fire", "water",     # v262：只剩开局白送的三个基础元素
]
## 其余 25 格都必须有 eff（审计断言会查）—— "每点一格都要有变化" 是一条硬规则

## 挂在科技/魔法线上、但**不需要人**的"材料侧"节点（燃料是材料，从矿里榨，不依赖文明）
const ELEMENT_MATERIAL_SIDE: Array = ["fuel"]

const ELEMENT_NODES: Array = [
	# ---- 物质（干）：岩石/火/水 → 熔岩 → 玄武岩 → 矿脉 → 粗金属 → 合金 → 星核 ----
	{"id": "rock",  "name": "岩石",   "line": "matter", "parents": [],                 "cost": 0.0, "eff": "", "val": 0.0, "desc": "冷、硬、什么都不长。但能扔。"},
	{"id": "fire",  "name": "火",     "line": "matter", "parents": [],                 "cost": 0.0, "eff": "", "val": 0.0, "desc": "第一缕。烧得慌，也照得亮。"},
	{"id": "water", "name": "水",     "line": "matter", "parents": [],                 "cost": 0.0, "eff": "", "val": 0.0, "desc": "会流动的石头。"},
	{"id": "lava",  "name": "熔岩",   "line": "matter", "parents": ["rock", "fire"],   "cost": 0.0, "eff": "bombard_mult", "val": 0.06, "desc": "石头被烧软了，会走。"},
	{"id": "basalt","name": "玄武岩", "line": "matter", "parents": ["lava", "water"],  "cost": 0.0, "eff": "armor", "val": 0.05, "desc": "淬过的石头，敲不碎。"},
	{"id": "ore",   "name": "矿脉",   "line": "matter", "parents": ["basalt", "fire"], "cost": 0.0, "eff": "rp_mult", "val": 0.10, "desc": "裂缝里有会发亮的东西。"},
	{"id": "metal", "name": "粗金属", "line": "matter", "parents": ["ore", "lava"],    "cost": 0.0, "eff": "armor", "val": 0.04, "desc": "第一次把石头里的东西逼出来。"},
	{"id": "alloy", "name": "合金",   "line": "matter", "parents": ["metal", "water"], "cost": 0.0, "eff": "armor", "val": 0.08, "desc": "两样都不纯，合起来比纯的硬。"},
	{"id": "core",  "name": "星核",   "line": "matter", "parents": ["alloy", "fire"],  "cost": 0.0, "eff": "energy_cap", "val": 30.00, "desc": "密度到极限，开始自己发热。"},
	# ---- 生命链：星核 → 有机质 → 细胞 → 藻毯 → 植物 → 动物 → 人 → 文明 ----
	{"id": "organic", "moment": "碳、氢、氧、氮、磷、硫，凑齐了。", "deps": [],"name": "有机质","line": "life",   "parents": ["core", "water"],  "cost": 0.0, "eff": "int_bonus", "val": 3.00, "desc": "死的东西开始变黏。"},
	{"id": "cell", "name": "细胞",  "line": "life",   "parents": ["organic", "fire"],"cost": 0.0, "eff": "int_bonus", "val": 6.00, "desc": "第一个会维持自己的东西。"},
	{"id": "algae",  "name": "藻毯",  "line": "life",   "parents": ["cell", "water"],  "cost": 0.0, "eff": "energy_start", "val": 8.00, "desc": "铺开，吐氧，改掉这颗星的气。"},
	{"id": "plant",  "name": "植物",  "line": "life",   "parents": ["algae", "fire"],  "cost": 0.0, "eff": "energy_start", "val": 12.00, "desc": "上岸了。"},
	{"id": "animal", "moment": "有东西第一次用神经感知方向，爬上了岸。", "deps": ["oxygen", "tectonic"], "name": "动物",  "line": "life",   "parents": ["plant", "fire"],  "cost": 0.0, "eff": "sling_power", "val": 0.08, "desc": "会跑的东西，第一次有「想吃」。"},
	{"id": "human", "moment": "他们抬头看两颗太阳，第一次给它起了名字。", "deps": ["animal"],  "name": "人",    "line": "life",   "parents": ["animal", "water"],"cost": 0.0, "eff": "rp_mult", "val": 0.10, "desc": "会问「为什么」的那一只。"},
	{"id": "civ",    "name": "文明",  "line": "life",   "parents": ["human", "fire"],  "cost": 0.0, "eff": "build_speed", "val": 0.20, "desc": "工具、规矩，和想把星点亮的冲动。"},
	# ---- 科技枝（入口 = 人＋粗金属）----
	{"id": "tools",     "name": "工具",     "line": "tech", "parents": ["human", "metal"],       "cost": 0.0, "eff": "build_speed", "val": 0.10, "desc": "让石头替手干活。"},
	{"id": "superconductor","name": "超导体","line": "tech", "parents": ["tools", "alloy"],      "cost": 0.0, "eff": "energy_cap", "val": 20.00, "desc": "冷到极处，它反而不挡路。"},
	{"id": "fuel",      "name": "合成燃料", "line": "tech", "parents": ["ore", "fire"],         "cost": 0.0, "eff": "sling_power", "val": 0.10, "desc": "从石头缝里榨出来的那口气。"},
	{"id": "machine",   "name": "机械",     "line": "tech", "parents": ["superconductor"],      "cost": 0.0, "eff": "build_speed", "val": 0.15, "desc": "让石头自己动起来。"},
	{"id": "barrel",    "name": "炮膛",     "line": "tech", "parents": ["machine", "fuel"],     "cost": 0.0, "eff": "bombard_mult", "val": 0.15, "desc": "炸得整齐，才炸得远。"},
	{"id": "starship",  "name": "星舰引擎", "line": "tech", "parents": ["barrel"],              "cost": 0.0, "eff": "sling_power", "val": 0.20, "desc": "把这颗星的力气收进一个喷口。"},
	# ---- 魔法枝（入口 = 人＋星核）----
	{"id": "ethereal",  "name": "以太结晶", "line": "magic","parents": ["human", "core"],       "cost": 0.0, "eff": "energy_start", "val": 10.00, "desc": "把热关进石头，它就不肯散。"},
	{"id": "dust",      "name": "星尘",     "line": "magic","parents": ["ethereal", "water"],   "cost": 0.0, "eff": "energy_cap", "val": 15.00, "desc": "结晶碎了才是灰。"},
	{"id": "rune",      "name": "符文",     "line": "magic","parents": ["ethereal"],            "cost": 0.0, "eff": "int_bonus", "val": 4.00, "desc": "把意思刻进石头，它就记住了。"},
	{"id": "ritual",    "name": "仪式",     "line": "magic","parents": ["rune"],                "cost": 0.0, "eff": "repair_start", "val": 0.08, "desc": "一个人做不成，要按顺序来。"},
	{"id": "chant",     "name": "咏唱",     "line": "magic","parents": ["ritual", "dust"],      "cost": 0.0, "eff": "rp_mult", "val": 0.15, "desc": "用自转的节拍念，石头就跟着摇。"},
	# ---- 合流彩蛋 ----
	{"id": "plate",      "name": "装甲板",   "line": "fusion","parents": ["alloy", "fuel"],       "cost": 0.0, "eff": "armor",        "val": 0.06, "desc": "金属和燃料压成的一层壳。"},
	{"id": "spiritplant","name": "灵植",     "line": "fusion","parents": ["plant", "rune"],       "cost": 0.0, "eff": "energy_start", "val": 12.0, "desc": "会按节拍长的东西。"},
	{"id": "phasecannon", "name": "相位炮",  "line": "fusion","parents": ["barrel", "ethereal"],  "cost": 0.0, "eff": "bombard_mult", "val": 0.15, "desc": "把弹道折进以太里。"},
	{"id": "engine",    "name": "恒星引擎", "line": "fusion","parents": ["starship", "chant"],   "cost": 0.0, "eff": "bombard_mult", "val": 0.30, "desc": "把这颗恒星装进一颗心脏。"},
]

static func element_node(id: String) -> Dictionary:
	for n in ELEMENT_NODES:
		if String(n["id"]) == id:
			return n
	return {}

## 同一条线上的节点（按 ELEMENT_LINE_ORDER 的顺序）
static func element_line(line: String) -> Array:
	var out: Array = []
	for id in ELEMENT_LINE_ORDER.get(line, []):
		var n := element_node(String(id))
		if not n.is_empty():
			out.append(n)
	return out


# ---------------------------------------------------------------- 随机奖励（v12）
## 设计见 docs/design-v12-loop.md §一：基础奖励必给、波动只影响多少、
## 模块三选一与稀有事件是"额外的"而不是"扣掉的"。
## ⚠️ LOOT_RANDOM_ENABLED 默认 **false**：v6 已经锁死了战利品数值并有一批断言盯着，
## 开随机必须在同一版里改那些断言（留给下一步，不偷偷改平衡）。
const LOOT_RANDOM_ENABLED: bool = false
const LOOT_VARIANCE: float = 0.20        # 基础 RP 波动 ±20%
const LOOT_MODULE_CHANCE: float = 0.60   # 60% 战后给 3 选 1
const LOOT_MODULE_COUNT: int = 3
const LOOT_RARE_CHANCE: float = 0.15     # 15% 稀有事件
const LOOT_RARE_MULT: float = 2.0        # 稀有事件额外 RP 倍率

# ---------------------------------------------------------------- 科技树（v12 白模）
## 三条分支 × 三层，RP 只能从战斗收益来。白模阶段只验「点得动 / 算得对 / 生效了」，
## 数值全在这里，后续调参不改代码。设计依据见 docs/design-v12-loop.md
const TECH_BRANCHES: Array = ["fire", "hull", "power", "mobi", "cmd"]
const TECH_BRANCH_NAMES: Dictionary = {"fire": "火力", "hull": "结构", "power": "能源",
	"mobi": "机动", "cmd": "指挥"}
const TECH_TIER_COST: Array = [30.0, 70.0, 150.0]      # L1 / L2 / L3
const TECH_NODES: Array = [
	{"id": "fire1",  "branch": "fire",  "tier": 1, "name": "磁轨加速", "eff": "bombard_mult",  "val": 0.15, "desc": "轰炸伤害 +15%"},
	{"id": "fire2",  "branch": "fire",  "tier": 2, "name": "战利品回收", "eff": "rp_mult",       "val": 0.25, "desc": "击毁 RP +25%"},
	{"id": "fire3",  "branch": "fire",  "tier": 3, "name": "双联弹道", "eff": "proj_bonus",    "val": 1.0,  "desc": "弹道数量 +1"},
	{"id": "hull1",  "branch": "hull",  "tier": 1, "name": "加厚地壳", "eff": "int_bonus",     "val": 10.0, "desc": "最大 INT +10"},
	{"id": "hull2",  "branch": "hull",  "tier": 2, "name": "地壳锚固", "eff": "armor",         "val": 0.10, "desc": "装甲减伤 +10%"},
	{"id": "hull3",  "branch": "hull",  "tier": 3, "name": "自愈星核", "eff": "repair_start",  "val": 0.15, "desc": "战斗开局修复 15%"},
	{"id": "power1", "branch": "power", "tier": 1, "name": "备用电容", "eff": "energy_cap",    "val": 20.0, "desc": "能量上限 +20"},
	{"id": "power2", "branch": "power", "tier": 2, "name": "潮汐发电", "eff": "energy_regen",  "val": 0.25, "desc": "能量回复 +25%"},
	{"id": "power3", "branch": "power", "tier": 3, "name": "预热核心", "eff": "energy_start",  "val": 40.0, "desc": "开局能量 +40"},
	# v261：补两支，扩到 5 支 × 3 层 = 15 格（用的是 effects() 已有的键，不动公式）
	{"id": "mobi1",  "branch": "mobi",  "tier": 1, "name": "推进器",   "eff": "sling_power",  "val": 0.12, "desc": "投掷力度 +12%"},
	{"id": "mobi2",  "branch": "mobi",  "tier": 2, "name": "闪避姿态", "eff": "sling_windup", "val": -0.10, "desc": "蓄力前摇 -10%"},
	{"id": "mobi3",  "branch": "mobi",  "tier": 3, "name": "相位滑行", "eff": "sling_power",  "val": 0.18, "desc": "投掷力度 +18%"},
	{"id": "cmd1",   "branch": "cmd",   "tier": 1, "name": "战前侦察", "eff": "int_bonus",    "val": 8.0,  "desc": "最大 INT +8"},
	{"id": "cmd2",   "branch": "cmd",   "tier": 2, "name": "集火标记", "eff": "rp_mult",      "val": 0.20, "desc": "击毁 RP +20%"},
	{"id": "cmd3",   "branch": "cmd",   "tier": 3, "name": "撤退预案", "eff": "repair_start", "val": 0.10, "desc": "战斗开局修复 10%"},
]

## 节点短名（v13 界面用）：没有名字时界面只能写「火力 L1」，玩家记不住自己点了什么
static func tech_name(id: String) -> String:
	var n := tech_node(id)
	return String(n.get("name", id)) if not n.is_empty() else id

## 按 id 取节点（找不到返回空字典，调用方据此判非法）
static func tech_node(id: String) -> Dictionary:
	for n in TECH_NODES:
		if String(n["id"]) == id:
			return n
	return {}

## 节点价格：按层取（L1 30 / L2 70 / L3 150）
static func tech_cost(n: Dictionary) -> float:
	if n.is_empty():
		return 0.0
	var t: int = clampi(int(n["tier"]) - 1, 0, TECH_TIER_COST.size() - 1)
	return float(TECH_TIER_COST[t])

## 前置节点 id：同分支上一层（L1 返回空串 = 无前置）
static func tech_prereq(id: String) -> String:
	var n := tech_node(id)
	if n.is_empty():
		return ""
	var tier: int = int(n["tier"])
	if tier <= 1:
		return ""
	for m in TECH_NODES:
		if String(m["branch"]) == String(n["branch"]) and int(m["tier"]) == tier - 1:
			return String(m["id"])
	return ""

