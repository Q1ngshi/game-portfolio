版本: v3（Godot 工程地基 / sim 分层与断言）
作者: 寇豆码（主程序）｜日期: 2026-10-30
唯一数值出处: `docs/00-总纲-v4-convergence.md`（§2.1/§4.2/§5.1/§5.3）+ `docs/design-v2-tech-numbers.md` §五
状态: 已施工并通过全部验收（54 条断言全 PASS）

# 《星舵》程序规格 v3 — Godot 白模转正为正式工程地基

## 一、实现范围与依赖

### 1.1 本轮做了什么

| # | 交付 | 验收现状 |
|---|---|---|
| 1 | `git mv prototype-godot game`（保留全部历史），`project.godot` 更名 | 完成，`git log --follow` 可追 |
| 2 | 四层目录：`src/sim`（纯逻辑）/`src/view`（渲染）/`config`（参数表）/`tests`（断言） | 完成 |
| 3 | sim 层硬约束：只继承 `RefCounted`、无 Vector、自实现 RNG、纯函数 tick | 完成，且有**静态体检断言**守门 |
| 4 | sim 五模块：`SimClock` / `PlanetBody` / `Economy` / `CombatResolver` / `MatchSim`（组合根） | 完成 |
| 5 | view 层只搬运白模渲染代码、只读 sim | 完成，视觉零改动 |
| 6 | `config/params.gd` 一张 const 参数表，每项注释出处 § | 完成，153 行 |
| 7 | `tests/run_tests.gd` headless 断言运行器 | 完成，`PASS 54 / FAIL 0` |

### 1.2 未做（下一轮，本轮严格不碰）

科技树 · 遭遇三选项 · 3 个战斗手段（只保留现有 1 种投射）· 经营层相机切换 · 一切美术/音频/新视觉 · 存档（SaveStore 本节不涉及）

### 1.3 环境与依赖

- Godot `4.7.2-stable`（版本锁死，不跟随 minor，见总纲 §3.2）
- 纯 GDScript，零外部依赖、零插件、零资产导入
- 唯一运行时入口：`game/scenes/main.tscn`（SubViewport 320×180 + nearest）

### 1.4 分层铁律（本轮最重要的资产）

```
config/params.gd   ← 唯一数字出处（无字面量散落在业务代码）
      ↑
src/sim/*.gd       ← 权威状态：RefCounted、f64 标量、无 Node/无 Vector/无引擎 RNG
      ↑
src/view/*.gd      ← 只读 sim；把 sim 事件翻译成演出；对 HUD 暴露 cmd_*
      ↑
HUD (Control)      ← 只发指令，不读写 sim
```

三条判据（可 grep，已写进断言）：

1. `grep -E "Vector2\(|Vector3\(|randf\(|randi\(|Input\.|_input|get_node" game/src/sim/` → 空
2. `grep -E "extends (Node|Node3D|Control)" game/src/sim/` → 空（只 `extends RefCounted`）
3. `grep -E "sim\.(player|enemy)\.(pos_x|pos_y|vel_x|vel_y|int_val) *=" game/src/view/` → 空（view 不写状态）

---

## 二、系统实现方案

### 2.1 SimClock — 双时钟隔离

**职责**：一台实例管两条**互斥**时间线。GD 时钟（经营层，单位 GD）与战斗时钟（战斗层，单位秒）。同帧最多一条前进，永不并行（总纲 §4.3 / §5.1）。

**数据结构**

| 字段 | 含义 |
|---|---|
| `mode: int` | `Mode.GD` / `Mode.COMBAT` |
| `gd_time: float` | 已度过的游戏日 |
| `combat_time: float` | 已度过的战斗秒 |
| `gd_delta / combat_delta: float` | 本帧记账（上层直接读，不重算） |
| `speed_mult: int` | 1/2/4，**仅经营层** |
| `inv_mutex_ok / inv_monotonic_ok / inv_book_ok` | 每帧三不变式标志 |

**关键流程**

```
tick(dt):
  dt 非法 → 直接返回（不污染时钟）
  mode==COMBAT → combat_time += dt              （gd_time 一动不动）
  mode==GD     → gd_time += dt/12*speed_mult    （combat_time 一动不动，1 GD=12s §4.3）
  → 重算三不变式 → check_invariants() 收集违规
```

**每帧三不变式**

| 编号 | 内容 | 违反含义 |
|---|---|---|
| INV-1 互斥 | 本帧最多一条时钟前进（`gd_delta==0 或 combat_delta==0`） | 双时钟并行 = 时间尺度错乱 |
| INV-2 单调 | 时间只增不减、有限、非负 | 时钟被回拨/出 NaN |
| INV-3 记账 | `累计时间 == 逐帧 delta 之和`（1e-9 相对容差） | 有人绕过 tick 直接改时间 |

**对外接口**：`tick(dt)` / `enter_combat()` / `exit_combat()` / `set_speed(m)->bool`（战斗中拒绝）/ `reset_combat_clock()` / `check_invariants()->Array` / `snapshot()`

### 2.2 PlanetBody — 一颗球

**职责**：持有三参数、f64 平面位置/速度、INT、球墙弹跳与冲击结算、squish/knock 的**数值**触发（动画在 view）。不碰 Node、不碰 Vector2（`Vector2` 分量是 f32，会毁掉确定性，见总纲 §3.3）。

**数据结构**

| 组 | 字段 |
|---|---|
| 三参数 | `tilt_deg`(0–90) / `spin_period_h`(4–96) / `rho`(0.60–2.40) |
| 运动 | `pos_x pos_y vel_x vel_y`（f64）· `radius` · `limit_x/limit_y = WALL_H − GAP_BALL − R` |
| 状态 | `int_val` · `defeated` · `hitstop_t` · `spin_phase` |
| 演出信号 | `squish_seq / squish_dir_x/y / squish_strength`、`hit_seq / hit_dir_x/y / hit_amount` |
| 统计 | `wall_hits` · `last_impact_speed` · `last_impulse` · `damage_taken` |

**关键流程** `tick(dt)`

1. `hitstop_t > 0` → 冻结（只递减计时，位置不动，白模命中定帧手感）
2. 积分 `pos += vel*dt`
3. 速度衰减：`sp > CRUISE` 时 `sp -= 14*dt`（下限 CRUISE=3）；`sp < 1.5` 时抬到 1.5（保球永远在动）
4. `_reflect()`：位置夹到 `±limit`，法向速度 ×弹力 反向，产出 wall 事件（含 `speed`、`impulse`、`react`）
5. `spin_phase += 0.7*(24/spin_h)*dt`（经营层建造位随之转动 §4.1）

**球墙间隙不变式**：`limit = 6.0 − 0.12 − 0.6 = 5.28` ⇒ 球面距墙内壁恒 ≥ 0.12，全貌永不裁切（白模视觉命门）。已在 6 轮狂顶 ×240 帧下断言通过。

**密度映射（全部占位，等设计定稿 —— 总纲 §2.3 P0 待办）**

| 公式 | 实现 | 状态 |
|---|---|---|
| 冲击 `impact = ρ·v²` | `impulse_of(v)` | **占位**，TODO(设计) |
| 击退 `∝ 1/ρ` | `knockback_scale()` | **占位**，TODO(设计) |
| 弹力 `b = 1.20 − 0.40·ρ`，clamp 0.30–0.95 | `bounce_factor()` | **占位**；ρ=1.25 → b=0.70，**精确复现白模手感** |
| 墙体受力门槛 | `WALL_IMPULSE_MIN = 6.0²×1.25 = 45` | 与白模速度门槛 6.0 在默认密度下等价，同时让高密度更早触发 |
| 薄弱带 `×1.35` | `weak_band_mult(dir)`：命中方向与倾角法线 `dot > 0.85` | 总纲 §2.3 数值，判据为简化实现 |
| 采掘 `× (0.60 + 0.40·ρ)` | `Economy.slot_output` | **占位**，TODO(设计) |

> 为什么门槛换成 45：总纲写「冲击 = ρv²，冲击 ≥6 触发」，而白模的 6.0 是**速度**门槛。直接把 6 套到 ρv² 上会让巡航速度（3²×1.25=11.25）也触发，墙会一直闪 —— 那是改视觉。取 `6²×ρ_ref` 后，默认密度下与白模逐帧等价，高密度更敏感，方向与设计一致。

**对外接口**：`setup(...)` / `tick(dt)` / `slam(dx,dy)` / `nearest_wall()` / `damage(v)` / `heal(v)` / `apply_defeat_floor()` / `set_tilt|set_spin|set_rho` / `speed()` / `take_wall_events()` / `is_sane()`

### 2.3 Economy — 4 资源 + 8 建造位

**职责**：资源账面与建造位状态机。两条硬约束写死在代码里：**资源永不为负**、**能量永不超 cap 300**。

**数据结构**：`metal / energy / pop / isotope: float`；`slots: Array[{kind, level, hp}]`（固定 8 个，`SLOT_COUNT=8`）；`built_count / destroyed_count / total_mined_m / total_produced_e`

**关键流程**

```
build(i, kind):  位空 && spend(cost) 成功 → kind/level=1/hp 满    （原子：付不起一分不扣）
upgrade(i):      level<3 && spend(cost×1.8^level) → level+1       （成本递增 §8 风险4）
destroy_slot(i): 地表轰炸毁 1 位 [§5.2]
tick_gd(dt, ρ):  逐位产出（矿塔→M / 电厂→E / 轨道环→I / 护盾无产出）→ 夹紧上限
```

**产出基线（占位）**：矿塔 `1.2 M/GD`（反推自 tech M1「采掘塔 +0.4/GD」为 +33% 级加成）、电厂 `2.0 E/GD`（systems 遗物「冷聚变：聚变塔 +2/GD」）、每级 `× (1+0.5·(lv−1))`。

**对外接口**：`tick_gd(dt, ρ)` / `build` / `upgrade` / `destroy_slot` / `destroy_lowest_slot` / `add_*` / `can_afford` / `spend` / `check_invariants()` / `snapshot()`

### 2.4 CombatResolver — 战斗结算

**职责**：① 投射物命中结算（当前唯一攻击手段）② 狂顶边界结算 ③ 战败判定。

| 环节 | 规则 | 出处 |
|---|---|---|
| 投射物飞行 | 0.45s，`k²` 缓入（与白模 tween `TRANS_QUAD/EASE_IN` 同曲线） | 白模 |
| 命中 | INT −14、击退 `0.45×1/ρ`、被推速度 +0.8、双方定帧 0.07s | §5.2 W_SLING / 白模 |
| 薄弱带 | 命中方向与倾角法线对齐时 ×1.35 | §2.3 |
| 狂顶边界 | `冲击 = ρv²`，≥45 → `wall_react=true`（墙体形变+受力闪光在 view） | §5.1 / §5.3 |
| 战败 | `INT ≤ 0` 判负；战后保底 15 | §5.1 |
| 活跃投射物上限 | 16 | §5.4 |

**对外接口**：`spawn_projectile(from,to,owner)` / `tick(dt, bodies)` / `settle_body_walls(body)` / `check_defeat(bodies)` / `apply_defeat_floor(bodies)` / `drain_events()`

**事件流**（sim → view 的唯一通道，`type` 四类）：`shot{x,y,tx,ty}` / `hit{target,dmg,x,y,dir_x,dir_y,int_left}` / `wall{actor,side,speed,impulse,wall_react,...}` / `defeat{loser}`

### 2.5 MatchSim — sim 组合根

**职责**：把上面四件组装成一台可 `tick` 的确定性机器，并吃掉敌方 AI 的拍点（白模的 Timer 值搬进 sim 才可复现）。

**关键流程**

```
tick(dt):
  clock.tick(dt)
  ├ 战斗模式: player.tick / enemy.tick / 抖动(1.3s, ±0.6) / 敌 AI 每 2.6s 发一发
  │           / resolver.tick / 双方墙体结算 / 战败判定+保底
  └ 经营模式: player.tick（缓速漂移+自转）/ economy.tick_gd(clock.gd_delta, ρ)
```

**对外接口**：`tick(dt)` / `cmd_attack(pid)` / `cmd_slam(pid)` / `set_mode_combat()` / `set_mode_galaxy()` / `drain_events()` / `check_invariants()` / `snapshot()`

> `cmd_*` 是 view / HUD 触碰 sim 的**唯一合法入口**：只表达意图，不直接写字段。

### 2.6 SimRng — 自实现 RNG

`SplitMix64`（种子扩散，常数以有符号十进制写入，避开 64 位字面量溢出坑）→ `xoshiro128**`（主流）。
`next_u32()` / `next_float()`（取高 24 位，跨平台逐位一致）/ `range_float` / `range_int` / `chance`。
`_lsr64` 显式模拟逻辑右移（GDScript 的 `>>` 是算术右移，负数会带符号位污染）。

---

## 三、工程组织

### 3.1 目录（两级）

```
game/
├── project.godot            # 名 = 星舵 STELLAR HELM；main_scene = scenes/main.tscn
├── config/
│   └── params.gd            # 唯一参数表（const + 字典镜像），每项标 §
├── src/
│   ├── sim/                 # 权威模拟层：RefCounted / f64 / 无 Node / 无 Vector
│   │   ├── sim_rng.gd
│   │   ├── sim_clock.gd
│   │   ├── planet_body.gd
│   │   ├── economy.gd
│   │   ├── combat_resolver.gd
│   │   └── match_sim.gd
│   └── view/                # 渲染层：只读 sim，只读→演出
│       ├── arena_view.gd    # 墙/背景/相机 + tick sim + 事件→演出 + cmd_*
│       ├── planet_view.gd   # 层级/材质/shader/squish/knock（白模原样）
│       └── hud.gd           # Control 面板，只发指令
├── scenes/                  # main.tscn（SubViewport 320×180 + nearest）/ world.tscn / planet.tscn
├── shaders/planet_cel.gdshader
└── tests/
    └── run_tests.gd         # headless 断言运行器
```

### 3.2 场景与代码的对应关系

| 场景 | 挂的脚本 | 说明 |
|---|---|---|
| `main.tscn`（Root Control） | `view/hud.gd` | 全分辨率 HUD 叠加 + `Screen` 上采样 SubViewport |
| `main.tscn/SubViewport/World` | `view/arena_view.gd` | 320×180 世界；**组合根在这里**：`MatchSim.new(seed, COMBAT)` |
| `world.tscn/Player|Enemy` | `view/planet_view.gd` | 球渲染；`bind(sim.player)` 后每帧只读同步 |

**层级一律在代码里建**（Godot 4.7 坑 #2：`.tscn` 里嵌套父节点用短名会整棵子树丢失 → `@onready` 全 null）。`.tscn` 只声明 `Player/Enemy/Camera3D` 这几个**直接子节点**。

### 3.3 已踩坑与对策（本轮新增认知）

| # | 坑 | 现象 | 对策（已落地） |
|---|---|---|---|
| 1 | `.gitignore` 写 `tests/` 未锚定 | 根级规则把 `game/tests/` 一起忽略，断言文件进不了库 | 改为 `/tests/` `/tools/`，并用 `git check-ignore -v` 复核 |
| 2 | 测试里比较 RNG 时多抽一次 | `r1` 多做一次 `next_float()` 导致后续逐位比对全错，看着像 RNG 坏了 | 逐位比对与分布抽样**分两个循环**，各自独立推进 |
| 3 | 自实现结构体字段名易混 | 测试里写 `b.R`（`R` 在 params 不在 body）→ 运行期 `SCRIPT ERROR` 但**不中断整个套件**，只是该函数后续断言被跳过 | 断言里一律用 `b.radius`；并把「PASS 行数是否齐全」纳入验收（本轮 54 条全出） |
| 4 | 64 位字面量 | `0x9E3779B97F4A7C15` 超 `int` 正区间 | 写成有符号十进制 `-7046029254386353131` |
| 5 | `len` 是全局函数名 | 局部变量 `len` 会遮蔽全局 → 警告（本项目警告当 error） | 改名 `dlen` |
| 6 | clamp/max/min 返回 Variant | `var x := clamp(...)` 直接报错 | 一律显式 `: float`；结构体自带 `_clamp_f()`，不依赖引擎 clamp |

---

## 四、资产接入清单

| 资产类型 | 来源角色 | 接入方式 | 验证点 |
|---|---|---|---|
| 星球 cel-shading 着色器 | 甄塑之（美术） | `view/planet_view.gd` `preload("res://shaders/planet_cel.gdshader")`，参数 `base_color` / `bands=3.0` | 启动后球面有 3 段色带；`render_mode unlit` 坑用 EMISSION 规避（坑#3） |
| 墙面/背景/投射物/爆点材质 | 程序自建（白模） | view 层代码生成 `StandardMaterial3D`，`SHADING_MODE_UNSHADED` | 无光照依赖，改渲染器不变色 |
| 像素化后处理 | 程序自建（白模） | `main.tscn` SubViewport 320×180 + `TextureRect.texture_filter=1`(nearest) | HUD 按钮「像素化: 开/关」可切；文字仍清晰（HUD 全分辨率） |
| 后续：建造位方块/环 | 甄塑之 | **本轮不接**。下一轮：view 读 `economy.slots` 在球面 8 点生成 | 建满 8 位视觉不重叠、随自转同步 |
| 后续：8 节点科技树 UI | 甄塑之 + 寇豆码 | 本轮不接。数据侧预留 `economy` 与 RP 换算位 | 点满 8 节点 ≥2/3 局时长 |
| 后续：6 个占位 SFX | 音频 | 本轮不接。事件流已带 `type`（shot/hit/wall/defeat），可直接挂音 | 事件数与音效数一一对应 |

---

## 五、构建步骤（从空目录到可验证）

前置：Godot 4.7.2-stable 可执行文件（版本锁死）。

```bash
cd <workspace>
GODOT=".../Godot_v4.7.2-stable_win64.exe"

# 1. 生成导入缓存（必须第一步，否则 class/uid 缓存缺失）
"$GODOT" --headless --editor --quit --path game
#   验证点：输出无 SCRIPT ERROR / Parse Error，退出码 0

# 2. 跑 sim 断言
"$GODOT" --headless --path game --script tests/run_tests.gd
#   验证点：末行 "PASS 54 / FAIL 0"，退出码 0；若 FAIL>0 则退出码 1

# 3. 主场景真跑 7 秒（fixed-fps 让帧步长确定，避免 headless 空转）
"$GODOT" --headless --fixed-fps 60 --quit-after 420 --path game
#   验证点：无运行时错误，退出码 0

# 4. 带真实渲染器起一次（确认 SubViewport / shader / HUD 链路）
"$GODOT" --fixed-fps 60 --quit-after 240 --path game
#   验证点：Vulkan/Forward+ 初始化成功，无 shader 编译错误
```

### 5.1 本轮实测结果（原文）

```
======== 星舵 STELLAR HELM · sim 断言 ========
  PASS sim 目录可读
  PASS sim 层无 Vector2/Vector3 存储状态
  PASS sim 层无引擎随机数
  PASS sim 层全部只继承 RefCounted
  PASS 战斗中 GD 时钟零前进
  PASS 战斗中战斗时钟正常前进 5s
  PASS 经营中战斗时钟零前进
  PASS 经营中 GD 时钟正常前进
  PASS 倍速只在经营层生效
  PASS 战斗中拒绝改倍速
  PASS 双时钟三不变式全程零违规
  PASS 三不变式标志位均为真
  PASS 同 seed 同序列 → 快照完全相同
  PASS 异 seed → 快照不同（随机真的在起作用）
  PASS 关键量逐位一致（pos_x / 敌 INT）
  PASS 同 seed 的 RNG 序列逐位一致
  PASS [0,1) 均值合理
  PASS SplitMix64 对不同种子分池
  ...
---------------------------------------------
PASS 54 / FAIL 0
```

### 5.2 断言覆盖对照（需求 → 断言）

| 需求 | 断言 |
|---|---|
| 战斗时 GD 不前进 | `战斗中 GD 时钟零前进` |
| 经营时战斗时钟不前进 | `经营中战斗时钟零前进` + 整机级 `经营 tick 期间战斗时钟零前进` |
| 同 seed 同序列逐位一致 | `同 seed 同序列 → 快照完全相同` / `关键量逐位一致` |
| 资源不为负 / E 不超 300 | `连续超额扣费后资源仍非负` / `能量夹紧到 cap 300` / `产出后能量仍不越 cap` |
| 狂顶 32→14/s→3，不越界，间隙 ≥0.12 | `0.5s 后按 14/s 衰减到 25` / `最终回落到巡航 3.0` / `球从不越出可行域` / `球面与墙内壁间隙恒 ≥ GAP_BALL` |
| 三参数边界不崩 | `三参数 8 组合边界全部不崩/不 NaN` / `越界参数夹紧到区间内` |
| INT ≥0、保底 15 | `INT 触底为 0（不为负）` / `战败保底 15` / `整场战斗中 INT 始终 ≥ 0` |
| 墙体受力门槛 冲击≥6 | `冲击 = ρ·v²` / `狂顶冲击触发墙体受力` / `巡航速度撞墙不触发受力` |
| 分层铁律 | `sim 层无 Vector2/Vector3` / `无引擎随机数` / `只继承 RefCounted` |

---

## 六、技术债与风险

### 6.1 技术债（按清理优先级）

| # | 债 | 位置 | 后果 | 处置 |
|---|---|---|---|---|
| 1 | **密度映射四个公式全是占位** | `params.gd` `RHO_BOUNCE_*` / `RHO_MINE_*`；`planet_body.impulse_of/knockback_scale` | 若设计改动，战斗手感与产出全部要重标 | 等游有方 P0 定稿（总纲 §9），届时只改 `params.gd` + 两个函数 |
| 2 | 建造/升级成本与产出基线为占位 | `params.gd` `COST_*` / `MINE_M_PER_GD` / `LEVEL_OUTPUT_STEP` / `UPGRADE_COST_MULT=1.8` | 8 位 × 3 级的决策深度是否足够未验证（总纲 §8 风险4） | 下一轮经营层可交互后做一次「24 决策点 12 分钟」体感测试 |
| 3 | 薄弱带判据是简化版（方向对齐 `dot>0.85`） | `planet_body.weak_band_mult` | 与设计「薄弱带朝向」可能不一致 | 等设计给薄弱带几何定义 |
| 4 | 经营层球只有玩家在漂移，敌球静止 | `match_sim._tick_manage` | 下一轮同屏双球经营时会露 | 切相机时一并处理 |
| 5 | `hitstop` 在 sim 内冻结位置，但 view 的 tween 仍在跑 | `planet_body.tick` vs `planet_view` | 极端情况演出与位置错 0.07s | 可接受（白模同比），若观感有问题再加 view 侧暂停 |
| 6 | 事件数组每帧新建 | `combat_resolver.events` | 60fps 下 GC 压力小（每帧 ≤4 条），但战斗规模放大后要池化 | 预算内：CPU 主线程 ≤6ms（总纲 §5.4），实测远低 |
| 7 | 无存档 | — | MVS 不做（总纲 §6.2） | 上存档时按 SaveStore 规范（`read/write/list/migrate`，唯一实现文件 + 组合根注入），本轮不预埋 |
| 8 | `view` 的相机抖动仍用 `randf_range` | `arena_view._process` | 抖动用引擎随机 → 不影响权威模拟，但录像不可复现 | 若做回放，抖动用 `SimRng` 的独立流 |

### 6.2 风险

| 风险 | 触发条件 | 对策 |
|---|---|---|
| sim 层被"顺手"污染（有人在 sim 里 `import` 场景/输入） | 赶工 | 静态体检断言已守门，坏一层就红一条，`--headless` 秒级反馈 |
| f64 与 f32 混用（把 Vector2 塞回 sim） | 有人图省事 | 同上；`is_sane()` 二次兜底 |
| 双时钟被绕过（直接改 `gd_time`） | 加功能图快 | INV-3 记账不变式会立刻抓到 |
| 经营层 8 个决策点太少 | 一局 12 分钟 | 已按 §8 风险4 预留 3 级升级（24 决策点） |
| Godot 4.x minor 破坏性变更 | 手滑升级 | 版本锁 4.7.2，不跟随 minor |

---

## 七、下一轮建议接口签名（伪代码）

```gdscript
# ---- 科技树（8 节点，含 1 条跨分支）[总纲 §6.1 #4] ----
class TechTree: RefCounted
    var rp: float                     # 研究点，RP_PER_GD=0.18
    var unlocked: Array[int]          # 节点码
    func can_unlock(code: int) -> bool          # 前置 + TIER_GATE + 跨分支门槛
    func unlock(code: int) -> bool              # 扣 RP，原子
    func tick_gd(dt_gd: float) -> void          # RP 自然产出
    func effect_mult(key: String) -> float      # 查询加成（战斗/经营共用）

# ---- 遭遇三选项 [总纲 §6.1 #5] ----
class Encounter: RefCounted
    var tier: int
    var p_extort: float               # clamp(0.35+0.25*MP比-0.10*次数+0.02*A, .05,.90)
    var p_parley: float
    func choose(option: int, rng: SimRng) -> Dictionary  # {ok, gains, losses, next_state}
    # 三选项 = 开战 / 对话 / 勒索；结果只走经济与 INT，不碰渲染

# ---- 三个战斗手段（前摇→结算，可暂停下令）[总纲 §5.2] ----
class MeansSystem: RefCounted
    var cd: Dictionary                # {"sling":12.0,"bombard":25.0,"repair":20.0}
    var windup: Dictionary            # sling=3*sqrt(spin_h/24), bombard=5.0, repair=4.0
    func order(pid: int, means: String) -> bool     # 下令（进前摇）
    func tick(dt: float, economy, foe) -> void      # 前摇到点才结算
    func can_use(pid: int, means: String) -> bool   # 冷却 + 资源（M40E30 / E80I5 / M60）

# ---- 双层相机状态机（同一 Scene、同一颗球，只切 camera.size）[总纲 §2.2] ----
class LayerSwitch: RefCounted       # 620ms easeInOutCubic；切换期间 sim 暂停、不吃输入
    var state: int                  # MANAGE / TO_COMBAT / COMBAT / TO_MANAGE
    var t: float
    func request(target: int) -> bool
    func tick(dt: float) -> Dictionary   # {size, paused, done}

# ---- 经营层建造位交互（8 位 × 3 级）[总纲 §4.1 / §8 风险4] ----
# view 侧：读 economy.slots，在球面 8 点生成方块/环，随 spin_phase 转动
func build_slot_view(slot_index: int, kind: int, level: int) -> Node3D
func on_slot_clicked(slot_index: int) -> void      # → economy.build/upgrade

# ---- 存档（本轮不预埋，上之前先落 SaveStore 契约）----
# interface SaveStore: read<T>(k)->T|null / write<T>(k,v) / list()->String[] / migrate(from,to)
# 唯一实现 LocalStorageSaveStore 放 platform 层，core/view 只依赖类型
```
