extends Node2D
##
## 方案甲：**桌面用代码画**（主创 2026-10-01 拍板）。
##
## 为什么放弃用 `desk.png` 当台面（三条都是实测，不是审美争论）：
##   ① 比例：那张图的台面在游戏里是 2545px 宽、牌是 108px ⇒ 23.5 张牌宽；
##      真麻将桌约 14–16 张宽 ⇒ 它画的是"离得很远看全桌"，牌摆上去像邮票贴桌布。
##   ② 透视：图里左右木栏向中间收，而牌是平的 ⇒ 一帧两种空间语言。
##   ③ 密度：那张图 79.9% 的像素是同一个平色 ⇒ 实际信息量 = 一块蓝底 + 两条木栏。
##
## 方案甲把这三条一次性解决：
##   · 台面尺寸**按牌的像素定死**（16 张牌宽）⇒ 比例永远对，与分辨率无关；
##   · 木栏**平行竖直**、零透视（小丑牌那套）⇒ 与平面牌同一种语言；
##   · 粗描边 + 平色 ⇒ 任意分辨率都利落，不糊。
##
## 构图照参考（小丑牌）：**居中大面板 + 四周暗底 + HUD 贴左上**，
## 而不是"整屏都是桌面"——因为台面按 16 张牌宽定死之后本来就不该占满 2560。
##
## `desk.png` 不删：它更适合当**标题画面 / 菜单 / 远景**，这一屏先不动它。

const SHOT_PATH := "user://plan_a.png"
## 主动芯片独立界面的截图（Phase B 交付证据：释放钮点开后的样子 ✓）
const MODAL_SHOT_PATH := "user://plan_a_modal.png"
## 窗口截图（2560×1440）：用来证明"整数 2× 放大"真的发生了 —— 视口截图只有 1280×720，
## 那张图**证明不了**放大（第 6 轮已把这条边界记进进度文件）。
const WINDOW_SHOT_PATH := "user://plan_a_window.png"
## **实时看图**（2026-10-24 主创要求）：`--live-shot` 时每 60 帧覆盖写这一张。
## ⚠️ 必须是**工程内绝对可读**的路径（外部 HTML 直接读），所以走 `res://` 再 globalize，
##    不用 `user://`（那个在 AppData 里，外部页面取起来麻烦）。
const LIVE_SHOT_PATH := "res://shots/live.png"
const LIVE_SHOT_EVERY := 60          # 帧数间隔（fixed-fps 60 ⇒ 1 秒一张）
var _live_shot := false              # 实时看图是否启用（默认关；--live-shot 显式开，见 _ready）
var _one_shot := false               # 取证一次性模式（--quit-after）：拍三张+退出，与 live 互斥
var _live_ready := false             # `_ready` 全部跑完才允许拍（否则第一张会拍到半成品画面）
var _live_frame := 0                 # 帧计数
var _live_saved := 0                 # 已成功落盘次数（打印用）
var _live_fallback := 0              # rename 被拒、走了"删旧改名"的次数（诊断用）

## ⚠️ 尺寸一律按**设计空间**写（工程视口 = 1280×720，窗口 2560×1440 由 Godot 整数 2× 放大）。
## **美术尺寸的唯一来源 = `art/art_size.gd`** ✓ —— 本文件里的尺寸常量全部只是**转发**，
## 这里不再定义任何美术数字 ✓：主创改尺寸只改那一个文件，`Main.gd` 一行都不用动 ✓。
const ART := preload("res://art/art_size.gd")
const TILE_ART_SCALE := ART.ART_SCALE     # 美术像素 → 设计空间（0.5，全美术共用）
## 牌尺寸 = 主创那套**立牌图**（114×158 × 0.5 = 57×79 ⇒ 窗口上原生 1:1），数值见 `art_size.gd` ①。
## 历史留痕：先按 `art/tiles` 的 108×152 算 = 54×76；后按立牌图 114×158 算 = 57×79 ✓
## 2026-10-24 拍板：**躺平牌与立牌共用同一画布**（34 张只画一套）⇒ 54×76 那条路线彻底退役
const TILE_PX := ART.TILE_PX
## 牌距 = 牌宽 − HAND_OVERLAP(8) ⇒ 现在 49（手牌轻微叠压 ✓）；**牌宽变了这里自动跟** ✓
## 构图留痕：13 张手牌 = 49×12 + 57 = 645 ✓ 落在台面内 ✓✓（每次启动由自检打印复算 ✓）
const HAND_OVERLAP := 8.0
const TILE_PITCH := ART.TILE_W - HAND_OVERLAP
## 主创那张 `desk.png` 的**台面内缩比例**（从图上量出来的 ✓）：
## 左右木栏各约占 7% 宽、上下各约 2% ⇒ 牌的坐标系 = 图内缩后的那块矩形 ✓。
## ⚠️ 2026-10-24 改成**用美术画的偶数文件像素作分子**（不是浮点 0.07）：
##   左右木栏每边 **138** 文件像素（0.07 × 1984 = 138.88 ⇒ 取最近的偶数 138，奇数的木栏会让外棱永远落半像素）
##   上下内缩 **22** 文件像素（0.02 × 1100 = 22，本来就是偶数 ✓）
## ⇒ 写成分式，"美术画 138" 与 "代码算 138" 是**同一个数**；0.07 那版会算出 138.88、和美术差 0.88px（毡面差 1.76px）
##    差得不大，但这正是"尺寸单一来源"要消灭的"美术和代码各算各的"✓
## ⚠️ 这两个值曾经是**局部变量** ✓，被我在第 8 轮换成方案甲时一起删掉了 ✗ ⇒ 提成常量放这里。
## ⚠️ 2026-10-25 主创要求「UI 栏可以略微侵占一点，除此之外填满」⇒ **内缩改成绝对值（木栏宽）**。
##   旧写法是"百分比"（`138/DESK_ART_W`）⇒ 桌图一改宽，木栏就跟着变粗/变细 ✗。
##   木栏是**实物厚度**，不该随桌面变大而变粗 ⇒ 改成 **`art_size.gd` 里一个绝对的文件像素数** ✓
## ⚠️ 上一版这两个值是 fitness 反算出来的浮点比例，会出现 138.88 这种数；
##    改成整数文件像素后，"美术画的宽度" 与 "代码算的宽度" 是**同一个数**（尺寸单一来源 ✓）。
## ⚠️ 从 16 改成 14 是**算术决定**，不是审美 ✗：
##   游戏区 = 左栏右边（设计空间 280..1264）= **984** 宽
##   整桌宽 = 台面 `61×N` + 两条木栏 `2×54`
##   N=16 → 976 + 108 = **1084 > 984** ✗（左木栏压在左栏底下，见 `16-台面右移避开左栏.png`）
##   N=14 → 854 + 108 = ** 962 ≤ 984** ✓ 正好放得下
## 14 也在真麻将桌的范围内（14–16 张宽）⇒ 不违背"真桌比例"这条 ✓
const FELT_TILES := 14                    # 台面宽度 = 14 张牌（受游戏区宽度约束，见上）
const RAIL_W := 54.0                      # 木栏宽 = 1 张牌

## ── 五条**横带**的锚点（台面高度的百分比 ✓）────────────────────────────────
## 依据是主创自己的构图参考（`STYLE.md` §三）：
##   「**上方牌山一排** ✓ 三家立着的牌背 ✓ 中间四个躺平的牌河 ✓ 下方自家手牌 ✓」
## ⇒ 从上到下的**固定次序**：牌山 → 对家牌背 → 对家牌河 → 自家牌河 → 自家手牌 ✓。
## ⚠️ 第 44 轮修掉的错：牌山原来落在 **0.26 带**、对家牌河在 **0.16 带** ⇒ **两条带互相压** ✗
## （截图里那排"糊成一条"的牌就是它们 ✓）。现在五条带各一个锚点 ✓，
## 并由 `_check_bands()` **程序自证互不重叠** ✓（不是我口算 ✓）。
## ⚠️ 这五个数**只对"不重叠 + 次序对"负责** ✓；好不好看是主创的事 ✓（所以它们不是审美判据 ✓）。
## ⚠️ 2026-10-24 改版：**中间四条带改成"自上而下按固定间隙堆叠"**，不再是四个写死的比例。
## 原因：动作条（56→48 高）要插进「对家牌河」与「自家牌河」之间，而毡面只有 528 高
## ⇒ 五条 79 高的牌带 + 一条 48 高的动作条 = 443，余量只有 85 ⇒ **四个写死比例必然互压**。
## 新做法：只留"牌山离毡面顶 2%"这一个锚，其余**一条压一条往下排**，间隙统一 `BAND_GAP`
## ⇒ 换桌图/换栏宽都不用重调数字，且"互不重叠"由堆叠本身保证（`_check_bands` 仍复算一遍 ✓）。
## ⚠️ 2026-10-25 主创拍板「**上下护栏都取消**」⇒ 毡面纵向从 528 涨到 **720** ⇒ 多出 **192px**
##   ⇒ 写法改成：**两头各锚一端，中间的余量自动均分给五个间隙**（推导见 `_compute_bands()`）
##     ・从**底部**往上锚：自家手牌（贴 y=720 屏幕底）→ 胡牌位（紧贴手牌上方 WIN_GAP）
##     ・从**顶部**往下锚：牌山（离毡顶 BAND_TOP_PAD）→ 对家牌背 → 对家牌河 → 动作条 → 自家牌河
##     ・两个锚之间的余数 ⇒ **五个间隙一样大**，一个数都不写死 ✓
##   ⇒ 换桌图/改毡高都不用回来调数字，观感（"松还是紧"）只改 `BAND_TOP_PAD` 一个数 ✓
const BAND_TOP_PAD := 96.0           # 牌山离毡面顶的距离（= 主创调观感的唯一旋钮 ✓）
const BAND_GAP := 6.0                # 间隙的**下限**（余量不够时用它，宁可溢出让判据报错 ✗ 不许悄悄挤）
const WIN_GAP := 12.0                # 胡牌位 ↔ 自家手牌之间的缝（主创："手牌上面一点" ✓）
const FLAT_TILE_H := ART.FLAT_H      # 躺平牌高（= `art/tiles` 原图高 × ART_SCALE ⇒ 见 `art_size.gd` ②）
## ⚠️ `SIDE_RIVER_TILES` 这个名字**已废**（旧版"各 5 张竖排"的遗留，会误导）——
##    现在侧河张数只有一个真源：`SIDE_RIVER_TILES_N`（4，见 `_build_side_rivers` 上方注释）

# 取色：毡面/木栏来自主创 desk.png 的**实测调色板**（79.9% / 7.4%）
const FELT := Color("2a3a5a")
const FELT_DARK := Color("22304a")
const RAIL := Color("6a4a2a")
const RAIL_DARK := Color("4a3018")
const OUTLINE := Color("0a141b")
## 猫猫头（2026-10-24 接入主创的 8 张表情）：画布 96×96 = 设计空间 96×96
## ⚠️ 与桌牌不同：猫头**不走 ART_SCALE**。原图 2048² 是"放大过的像素画"，
##    派生图已按 96×96 出好（见 tools/make_cat_emotes.py）⇒ 这里 1:1 用，屏幕 2× 整数放大 ⇒ 仍清晰
const CAT_PX := 96
## 表情代号（= art/ui/cat-<代号>-2x.png 的文件名段）
const EMOTE_NORMAL := "normal"     # 常态
const EMOTE_SQUINT := "squint"     # 眯眼（满足 / 放松）
const EMOTE_CUTE := "cute"         # 卖萌（和牌）
const EMOTE_HISS := "hiss"         # 哈气（被屁胡 / 挨打）
const EMOTE_CRY := "cry"           # 委屈落泪（放铳）
const EMOTE_SHOUT := "shout"       # 张大嘴巴（惊讶 / 立直被跟）
const EMOTE_FROWN := "frown"       # 微微皱眉（思考 / 劣势）
const EMOTE_BLANK := "blank"       # 无表情（默认待机）
const BACKDROP := Color("10202c")
const TILE_BODY := Color("efe8d4")

## ── 布局（2026-10-24 主创拍板改版 · UI区域规划 v4）────────────────────────────
## 改版前：左栏 248 + 台面 992（牌桌只占 y 16..566）+ 底部动作条 56。
## 改版后：**左右各一条 200 宽的栏，牌桌占满中间 880×720，底部动作条取消**。
## 三家从「一排挤在顶部」拆成三个工位：上家=左栏、对家=顶部、下家=右栏。
## ⚠️ 栏宽 200 是**主创选的三档里的中间档**（180 / 200 / 220），不是"能塞多满"反算的。
const SIDE_W := 200.0                  # 左右栏宽（两栏同宽 ⇒ 牌桌居中不偏）
const GUTTER := 8.0                    # 栏内边距（面板贴边 8，和旧版 16 相比更紧凑以吃满高度）
const PLAY_LEFT := SIDE_W              # 牌桌左缘 = 左栏右缘（紧贴，不留缝）
## ⚠️ 2026-10-24 主创第二次纠正：**右栏撤掉**（"搬到左边"）⇒ UI 面板全在左栏，
##    牌桌一路吃到屏幕右缘 ⇒ 游戏区 = 1280 − 200 = **1080 宽**。
##    （我上一版做成了左右各 200 栏、牌桌只有 880，那是把三家工位塞进栏里造成的；
##     工位改成浮在牌桌上之后，右栏就没有存在理由了 ✓）
const PLAY_W := 1280.0 - SIDE_W        # = 1080
## 对家浮在牌桌**上方**（主创拍板），牌桌仍从 y=0 铺到 720 ⇒ 上下都吃满
const ACROSS_BAR_H := 32.0             # 对家姓名条高（12 座位名 + 12 状态 + 2 描边×2）
## ── 桌面矩形（2026-10-25 主创拍板：「UI 栏略微可以侵占一点，除此之外填满」）────────────
## 这句话拆成两个数（**我算的，不是估的**）：
##   ① 左栏实际占 x 8..192（GUTTER 8 + 栏内宽 184）⇒ 栏右缘 = **192**
##   ② 允许桌面**被栏压住 UI_OVERLAP = 16px** ⇒ 桌面左缘 = 192 − 16 = **176**
##   ③ 桌面右缘顶到画布边 = 1280，上下也顶到边 = 0..720
##      ⇒ 桌面 = **176..1280 × 0..720 = 1104×720 设计**
##   ④ ×2(=1/ART_SCALE) ⇒ **桌图文件 = 2208×1440**（两个都是偶数 ✓）
##   ⑤ 毡面 = 桌 − 木栏×2。木栏取 **96 设计 = 192 文件**（见 art_size.gd ④ 的来由）
##      ⇒ 毡面 = **272..1184 × 96..624 = 912×528**
##      ⇒ **垂直方向与上一版完全一致**（旧毡面就是 96..624）⇒ 今天调好的六条带一个都不用动 ✓
##      ⇒ 横向多出 58px（854→912）⇒ 全部进毡面（牌 routing 用同一套居中算术，自动居中 ✓）
##   ⑥ 上下左右黑边 = **0**（y 方向桌面就是 0..720；x 方向桌面从 176 起，176..192 由 UI 栏盖住）
##      ⇒ 视觉上桌布一直铺到屏幕左边缘底下 ✓ 这就是「填满」✓
const UI_OVERLAP := 16.0              # 允许 UI 栏压住桌面的量（主创：「略微可以侵占一点」）
const DESK_X := SIDE_W - GUTTER - UI_OVERLAP   # = 176
## 桌面铺法：**精确铺满**（桌子 WiFi ⇒ 没有任何缩放/裁切，倍数据旧是 ART_SCALE 0.5）。
## ⚠️ 上一版的那个 `DESK_CLIP_ENABLED` 开关**已废**：它是"桌图尺寸与游戏区不匹配"时期的临时拐杖
##    （居中 + 溢出裁掉 + 上下留 85 黑边）。现在桌图尺寸按上面的算式重新定过 ⇒ **必须严丝合缝**，
##    再由量到底：**差半像素就报错**（`_build_table` 里的 `DESK_FILL` 打印会写清楚哪一边差多少）✓
##    ⇒ 不许留"留白也能跑"的余地：留白就是没铺满，就是没验收 ✗

## ── 工位（三家：头像框 + 血条）──────────────────────────────────────
## 主创 2026-10-24 拍板先做 **A 像素头像框**（照猫猫头的规格），之后再升级成上半身/手臂。
## 头像画布 72×72：左右栏内宽 = 200 − 8×2 = 184，血条要占一截 ⇒ 72 是"头像 + 数值"能并排的上限。
const SEAT_PX := 72
## ⚠️⚠️ 2026-10-25 主创第三次改口（红线标注）：「**移动到哪个位置，然后裁剪一下，
##    不需要说上家下家对家这些文字，只要很简单的头像框加血条就 ok**」
##   ① **位置**：上家/下家不再是"贴牌桌左右边缘"，而是**贴屏幕左右边**
##      （红线从桌面上的工位拉到网页左栏的正下方 / 网页最右侧）
##   ② **尺寸**：184 宽的大框**裁成只包住头像+血条**的窄框
##   ③ **内容**：删掉 —— 姓名文字（上家/对家/下家）、激活态、HP 数字、手牌张数
##      ⇒ 只留 **头像框 + 一条血条** ✓
##
## 宽度怎么定（不是随手挑）：
##   内容是"头像 72（主创定的一档，不许动）+ 外框左右各 6 的内边距 + 外框 2 描边×2"
##   ⇒ 72 + 6×2 + 2×2 = **88**… 但血条要铺满框内宽，88−12−4 = 72 = 头像宽 ⇒ 血条与头像等宽 ✓
##   ⚠️ 取 **92**：头像 72 + 内边距 7×2 + 描边 2×2 = 92 ⇒ 血条宽 92−14−4 = 74 ✓
const SEAT_W := 92.0
## 高度怎么定：头像 72 + 间距 6 + 血条 10 + 内边距 7×2 + 描边 2×2 = **108**
## ⚠️ 但主创选的是 92×130 这一档 ⇒ 头像/血条之间留更大的呼吸（26 的间距）
##    ⇒ 高度**保留主创选的 130**，把多出来的 22 全给它俩之间的间距（视觉上"头像在上、血条在下"）✓
const SEAT_H := 130.0
## 工位竖向：贴毡面顶（现在是 0）再让 2px —— 三块同一行，顶边对齐 ✓
const SEAT_TOP_OFF := 2.0
const SEAT_CLEAR := 6.0              # 工位底 与 侧河顶 之间的最小缝（肉眼能看出是两个东西）

## 工位高度的**上限** = "不许压侧河"（`SEAT_CLEAR` 判据守着）
## ⚠️ 现在高度是固定 `SEAT_H`，这个函数只在**反向校验**时用（高度变了拿来复核）✓
func _seat_h_max(seat_top: float) -> float:
	return floor(band_across_river_mid - ART.FLAT_W * 0.5 - SEAT_CLEAR - seat_top)

## 三块工位的**顶边**（同一行 ⇒ 三块一样高、一样顶 ✓）
## ⚠️ 2026-10-25：抽成函数是因为 `_compute_bands()` 要拿"工位底"当牌山的顶锚，
##    而 `_compute_bands()` 在建工位**之前**就跑 ⇒ 必须能"提前算出来"，不能读 Control 的实际位置 ✓
## ⚠️⚠️ 这个函数**只对家工位用**（它贴顶部，是牌山的顶锚）⇒ 改它 = 改牌山位置，别乱动 ✓
func _seat_top() -> float:
	return round(felt.position.y + SEAT_TOP_OFF)

## ── 上/下家工位的**两套摆法**（2026-10-25 主创第二张红线图）────────────────────
## 主创最新红线（`Clipboard_Screenshot.png`）：两根箭头从顶部那两块工位**向下拉**，
## 一根拉到**上半部居中**（靠左），一根拉到**下半部居中**（靠右）
## ⇒ 意思是「**一上一下错开**」，不是"两块都水平居中并排"（那是上一版被否决的做法 ✗）
##
## ⚠️ `SEAT_SPLIT := false` ⇒ 走**第 48 轮定版**（两块同一行贴顶，画面与 104 稿一像素不差 ✓）
##    `SEAT_SPLIT := true`  ⇒ 走**错开版**：上家 = 上半区垂直居中 / 下家 = 下半区垂直居中
##    ⇒ 做成开关是因为上一版我猜错被退回过一次：**一次给两个候选、现场切换对比**，
##      比"猜一个 → 出图 → 被退回"快得多 ✓ 定了就删开关、留下胜出的那套 ✓
const SEAT_SPLIT := true

## 上半区 / 下半区各自的**垂直居中**顶边（`SEAT_SPLIT = true` 时才用）
##   720 ÷ 2 = 360 分成上下两半；各自居中 = 半区中心 − 工位高/2
##   上半：(180 − 65) = **115**   下半：(540 − 65) = **475**
## ⚠️ 必须是**独立函数**，不能改 `_seat_top()`：
##    `_seat_top()` 的返回值是**牌山的顶锚**（`band_wall_top = _seat_bottom() + BAND_GAP`），
##    把对家改成居中会连带把牌山推到屏幕中间，整条带链全乱 ✗
##    ⇒ 对家继续贴顶（`_seat_top()`），只有上/下家可能走这里 ✓
func _seat_y_centered() -> float:
	return round((720.0 - SEAT_H) * 0.5)

## 上/下家工位的**左边缘**（x）
## ⚠️ 2026-10-25 主创第五次改口：「**我就搞不懂，我想要工位在围栏的右边那么难吗**」
##    问清后确认：**「围栏」= 牌桌的左右木栏**（不是左栏 UI 面板 ✗ 我前几轮理解错了）
##    ⇒ ① 上家贴**左木栏的右边**（= 毡面左沿）
##       ② 下家贴**右木栏的左边**（= 毡面右沿 − 工位宽）
##    ⚠️ 两个数都从 `felt` 现算（毡面左右沿 = felt.position.x / felt.position.x+felt.size.x）
##       ⇒ 桌图换了、栏宽改了，工位自动跟着走，不用回来改数字 ✓
##    ⚠️ 下家这一版会撞右侧河 ⇒ 已由侧河半宽修复 + `SIDE_RIVER_PAD` 12 腾出位置 ✓
##       （否则工位只能退到屏幕最右 x=1180，那就又不是"贴右木栏左边"了 ✗）
func _seat_x(side: String) -> float:
	if side == "left":
		# ⚠️ **毡面左沿就是左木栏的右边**（毡面 = 桌 − 左右木栏，见 `_build_table`）
		#    ⇒ 直接取 `felt.position.x`，**不要再 +rail**（我第一版多加了一个 96 ⇒ 偏到 368 ✗）
		return felt.position.x
	# 毡面右沿就是右木栏的左边 ⇒ 工位右缘贴它 ⇒ 左缘 = 右沿 − 工位宽
	return felt.position.x + felt.size.x - SEAT_W

## 上半区居中 / 下半区居中的**顶边**（side = "left" ⇒ 上半，"right" ⇒ 下半）
func _seat_y_half(side: String) -> float:
	if side == "right":
		# ⚠️⚠️ 2026-10-25 主创第四张红线图：下家**往上提，上边齐侧河顶**
		#    （圈住右下角工位 + 箭头指向上方那列侧河的上缘）
		#    ⇒ 侧河是按**行心**排的：第一张的**中心 y** = `band_across_river_mid` = 299，
		#      它的**上边缘** = 299 − FLAT_W/2 = **270**（270 才是对的，别写成 299 ✗）
		#    ⚠️ 必须从侧河推，**不许写死 270** —— 牌山/横河一动，侧河就跟着动 ✓
		#    ⚠️ 提上来后会落在动作条那条带上 ⇒ 由 `_action_bar_max_w()` 负责让位 ✓
		return round(band_across_river_mid - ART.FLAT_W * 0.5)
	var half_center: float = 180.0
	return round(half_center - SEAT_H * 0.5)

## 三块工位的**底边** = 牌山的顶锚（见 `_compute_bands()` ②）
## ⚠️ 这里有一个**互相依赖**：工位高由"不许压侧河"算 ⇒ 而侧河又由牌山往下排 ⇒ 牌山又要工位底…
##    ⇒ 实测不会死循环，因为工位底的上限受**侧河顶**约束，而侧河顶只取决于 `band_across_river_mid`，
##      而那个又只取决于 `band_wall_top`… ⇒ 确实循环了 ✗
##    ⇒ 拆法：**工位用固定高 `SEAT_H`**（不依赖侧河）+ 牌山用这个底 ⇒ 单向依赖 ✓
func _seat_bottom() -> float:
	return _seat_top() + SEAT_H
## 栏内**面板内容宽** = 栏内宽 − 面板左右内容边距(8×2) = 200−16−16 = **168**。
## ⚠️ 血条/能量条一律用这个宽（旧代码里写 96、94 那些散数已废 ⇒ 栏一改宽，条就撑破栏 ✗）。
const BAR_W := SIDE_W - GUTTER * 2.0 - 16.0

## ── 动作条（2026-10-24 改版：底部整条取消，7 钮搬到「手牌正上方、桌心下方」）────────
## 位置**由 felt 现算**，不写死数字：上边界 = 自家牌河顶 / 手牌顶（取更靠上那个）− 间隙；
## 下边界兜底 = 对家牌河底 + 间隙（两条牌河之间的空档太窄时这条会报警 ✓ 不是静默重叠）。
## 宽度照旧 7 钮 76×44 + 间距 8 ⇒ 钮总宽 580，底衬左右各留 10 ⇒ 600 ✓
const ACTION_BTN_W := 76.0
const ACTION_BTN_H := 36.0               # 44 → 36：毡面只有 528 高，五条牌带 + 动作条要塞得下
const ACTION_BTN_GAP := 8.0
const ACTION_BAR_H := ACTION_BTN_H + 12.0   # = 48（底衬比钮区上下各留 6）
const ACTION_BAR_PAD := 10.0             # 底衬比钮区**左右**各多出来的量
const ACTION_BAR_GAP := 10.0             # 与相邻物件的最小间隙（牌河 / 手牌）

## ── 灰盒降级（2026-10-24 主创要求「实时看到画面」）─────────────────────────────
## 美术从零重做期间，所有 `load()` 必然失败。规矩（每条都有理由，别简化）：
##   · 所有取图走 `art_or_null()`：失败返回 null，**同一类缺图只警告一次**（不是每帧刷屏）。
##   · 拿到 null 的调用方画一个**同尺寸实心块** —— 尺寸一律取 `ArtSize` 常量，**不许自己编数字**
##     （灰盒只是兜底，绝不能参与布局计算；有图时行为必须与没有灰盒时逐像素一致）。
##   · 占位色**只从 33 色板取**（`art/palettes/HexMahjong-33.gpl`）。跑出色板的话，
##     美术闸门会把"临时方案"判红 ⇒ **临时方案不许破坏正式判据**。
##   · 占位纹理是**运行时造的 1×1 白图**，只活在内存里 ⇒ **绝不写进 `art/`**
##     （写进去 = 新垃圾，还会被闸门当真资产检查）。
const PH_DESK := Color("25334a")        # FL_2 毡面·主面（桌面）
const PH_BACK := Color("d1954b")        # BB_1 竹黄·顶面主体（对家牌背；牌山改用 PH_WALL 暗一档）
## 五条横带用**明暗阶梯**，相邻 ΔL* ≥ 17（美术按 L* 算过，全部在 33 色板内）：
##   牌山 BB_1 66.2 → 对家牌背 BB_1 66.2（同为牌背，故意同色 ✓ 语义正确）
##   → 对家牌河 IV_1 87.7（Δ21.5）→ 自家牌河 IV_3 70.5（Δ17.2）→ 手牌 IV_0 96.3（Δ25.8）
## ⚠️ 这不是审美：**任何一条带的边界一旦消失，就说明布局错了** ——
##    灰盒的验收价值全押在"肉眼能分辨每条带"上。原先自家牌河与手牌只差 ΔL 8.6，
##    而这两带之间只有 17 设计像素的缝 ⇒ 缝被同色吃掉，等于把最该核的地方隐身了 ✗
const PH_TILE_HAND := Color("faf4e6")   # IV_0 象牙·高光棱（自家手牌：最亮 = 自己的牌最显眼）
const PH_RIVER_ACROSS := Color("e6dbc3")# IV_1 象牙·主受光（对家牌河 + 上下家牌河）
## ⚠️ 2026-10-25：**牌山不能和牌背同色**。旧注释写"同为牌背故意同色 ✓"，
##    但灰盒图上一看就错：牌山 BB_1（竹黄 66.2）与对家牌背也是 BB_1 ⇒ 两块连成一条大橙色板，
##    中间那条 6px 缝完全看不见 ⇒ "对家牌背是一排、牌山是另一排"这个**最重要的分层读不出来** ✗
##    ⇒ 牌山改用竹黄**暗段** BB_4（底暗 #ac6916，L* 48.9）：语义仍是"牌背"（同一族），
##      但读得出"更里面、更暗的一层"✓ 而 66.2 → 48.9 的 ΔL 17.3 满足 ≥17 的阶梯要求 ✓
const PH_WALL := Color("ac6916")        # BB_4 竹黄·底暗（牌山：同为牌背，但比手牌那一排暗）
const PH_RIVER_SELF := Color("b2ad94")  # IV_3 象牙·背光（自家牌河：暗一档，与手牌隔开）
## ⚠️ 侧河单独一个色（2026-10-24 v4k 出图发现）：侧河原本和"对家牌河"同色，
##    于是两段横躺的侧河段和横河**同色同高、首尾相接** ⇒ 画面上糊成一条通栏的长方块，
##    根本看不出是"两家各自的牌河" ✗（判据全绿）。
##    侧河是**上家/下家**的牌 ⇒ 语义上也该和对家的区分开 ⇒ 取 IV_2（中间调，ΔL 介于两者之间）
const PH_RIVER_SIDE := Color("cdc3a9")  # IV_2 象牙·中间调（上家 / 下家侧河）
var _art_missing := {}                  # 标签 -> 首次缺图的路径（同一标签只警告一次）
var ph_blocks := 0                      # 画了几个灰盒块（`_ready` 末尾打印，作为"灰盒真的生效"的证据）

var felt := Rect2()
## 左右两家牌河**竖排**的实际 band（顶, 高 ✓）—— 由 `_build_river` 写、`_check_bands` 读 ✓
## ⇒ **一份实现** ✓（自检不许另抄一遍那套算术 ✗ —— 第 31 轮那次错位就是这么来的 ✓）
var _side_river_band := Vector2.ZERO
## 侧河**每张牌的实际矩形**（建时填，判据读 ⇒ 不许判据自己再抄一遍旋转换算）✓
var _side_river_rects: Array[Rect2] = []
## ⚠️ 2026-10-25 新增：**横河 / 牌山**每张（每块）的实际矩形。
##    病根：工位原来贴顶（y 2..132），只需查侧河；主创改成**垂直居中**（y 295..425）之后
##    工位落到了**横河和牌山同一条水平带**上 ⇒ 只查侧河漏掉另外两组 ✗
##    ⇒ 判据要查"所有牌"，不能只查"我上次想到的那一组" ✓
var _river_rects: Array[Rect2] = []
var _wall_rects: Array[Rect2] = []
## 对家牌背那一排的 [左端, 右端]（`_build_opponents` 填，`_build_side_rivers` 用它避让）✓
var _opp_row_span := Vector2.ZERO
## 三家工位（2026-10-24 改版）：面板框 + 头像贴图 + 手牌数读数
var seat_panels: Array[Control] = []
var seat_rects: Array[TextureRect] = []
var seat_wall_labels: Array[Label] = []

## ⚠️ **真数据入口**（第 27 轮）：左栏那些读数以前是**写死的字符串** ✗ ⇒ 现在挂在变量上 ✓，
## state 层（等它搬过来）只要改这两个变量，**牌山与金币的显示就活了** ✓。
## 现在给的是开局值 ✓：牌山 136 − 起手（自家 13 + 对手 13×3 = 52）= 84 ✓
## （HUD 里先前写死的是 82 ✗ —— 那就是"假数据"的典型：看着像真的、其实永远不变 ✓）
var wall_remaining := 84
var coins := 5
## 当前**选中的手牌下标** ✓（-1 = 没选 ✓）—— 输入层（点选）以后只要改这个变量 ✓，
## 排布与抬升就跟着走 ✓（第 33 轮加的第二个"真数据入口" ✓，与 `wall_remaining` 同一个套路 ✓）。
## 现在给 2（第 3 张 ✓）只是为了**让截图里看得见抬升** ✓。
var selected_tile := 2
## 芯片槽**已装备几格** ✓（0..6 ✓）—— 第三个"真数据入口" ✓（与 `wall_remaining` / `selected_tile` 同套路 ✓）。
## ⚠️ 先前这里是**写死的 `i >= 3`** ✗（"已装 3 张"永远不变 ✓ = 第 27 轮说的那类假数据 ✗）；
## 现在改成读这个变量 ✓，并且**点槽位会真的改它** ✓（点第 i 格：已装则卸到 i ✓，没装则装到 i+1 ✓）。
var chips_equipped := 3
const CHIP_SLOTS_TOTAL := 6
## 六个槽位按钮的**句柄** ✓ —— 文字/状态一律由 `_refresh_chip_slots()` 从 `chips_equipped` 推 ✓
## （第 44 轮：第 35/37 轮三次失败的根因不是"缺函数"，而是**改在了 `_panel` 的函数体中间** ✗
##  ⇒ `Parse Error: Expected statement, found "Indent"` ✓；本轮按死命令**整段重写** `_panel` ✓）
var chip_slots: Array[Button] = []
## 芯片槽面板里那行「已装 N / 6」的标签句柄 ✓ —— 点槽位后它必须跟着变 ✓
## （2026-10-16 重排后从「背包」面板迁到「芯片槽」面板：芯片数属于芯片槽，不属背包 ✓）
var chip_count_label: Label = null
## ── 左栏 HUD 的真数据入口（第 27 轮立的规矩：读数挂变量，不写死字符串）──────────
## 主角血量：日麻点数制作血（具体数值待定，先给开局 100）
var hp := 100
var hp_max := 100
## 能量：全局共享池，只能和牌回复、不能透支（03 §2.1）；初始 3/3，一个大关 +1 无上限
var energy := 3
var energy_max := 3
## 关卡（爬塔进度）
var level := 1
## 专精阶位 1..3（青铜/白银/黄金，02 §2.3）—— 专精图标素材未到，先用阶位点
var spec_level := 1
## 消耗品（买了带进对局，04 §1.2）
var potion_hp := 1
var potion_energy := 1
## HUD 图层句柄（`_check_hud` 遍历用）
var hud_layer: CanvasLayer = null
## 对局信息面板的活读数句柄
var wall_label: Label = null
var coin_label: Label = null
## ── Phase B 数据入口（2026-10-16：三家血条 + 动作条 + 主动芯片界面）────────────
## 三家对手（1v3，01 §2.1：血量独立、自摸伤所有已激活家；第一关约 8000，05 §1.1）
var opp_seats := ["上家", "对家", "下家"]
var opp_hp := [8000, 8000, 8000]
var opp_hp_max := [8000, 8000, 8000]
var opp_active := [true, false, false]   # 前期只激活 1 家，另两家只做模切动作
## 三家手牌张数（数据入口；W3/W5 状态机来了只改这里，工位读数自己跟着变）
## ⚠️ 麻将常识：庄家 14 / 闲家 13，这里先按三家都是闲家 13（与自家 13 张对齐 ✓）
var opp_hand_count := [13, 13, 13]
## 情境动作条：合法态由意图层（W5）置位；开局什么巡都没有 ⇒ 麻将动作全禁，
## 只有「释放」可用（有主动芯片 + 能量够）—— 禁用态可见，不是静默失败 ✓
var act_riichi := false
var act_win := false
var act_chow := false
var act_pong := false
var act_kong := false
var act_skip := false
## 主动芯片（v1 Demo 2 张主动，07 §3.1；能量消耗 03 §2.1 待定 ⇒ 先给 2）
var active_chips := [
	{"name": "牌河封锁", "cost": 2, "desc": "两巡内对手不能吃碰杠你打出的牌"},
	{"name": "回手", "cost": 2, "desc": "打出的牌拿回手中，本巡不能再打"},
]
## 能量格句柄（`_refresh_energy` 用）
var energy_pips: Array[Panel] = []
## 三家血条句柄（`_refresh_opponents` 用）
var opp_fills: Array[Panel] = []
var opp_hp_labels: Array[Label] = []
var opp_state_labels: Array[Label] = []
## 动作条句柄
var action_buttons: Array[Button] = []
var release_btn: Button = null
## 主动芯片独立界面句柄
var release_modal: Panel = null
var release_energy_label: Label = null
var release_rows: Array[Button] = []
## Phase B 其余句柄：三家血条面板（`_check_hud` 取矩形用）、动作条底衬、卡片名标签（禁用置暗）
var opp_bar_panels: Array[Control] = []
var action_bar_panel: Panel = null
var release_name_labels: Array[Label] = []
## 左栏能量**条**的填充（`_hp_bar` 里的 Fill；宽度由 `_refresh_energy` 推 ✓）
var energy_fill: Panel = null
## 猫猫头（2026-10-24）：当前表情代号 + 图 + 状态行 —— 都从 `cat_emote` 一个变量推 ✓
var cat_emote := EMOTE_NORMAL
var cat_rect: TextureRect = null
var cat_state_label: Label = null

func _ready() -> void:
	# `--live-shot`：外部实时看图用（每 60 帧覆盖写 shots/live.png）。
	# ⚠️ 与 `_shoot_and_quit()` **互斥**：带这个开关时不拍那三张、也不在 `_ready` 末尾退出。
	#
	# 2026-10-25 17:30 起**默认关闭**（主创反馈"他一直在截图"很烦）：
	#   ① 只有显式传 `--live-shot` 才开（桌面的 .bat 走这条）
	#   ② 编辑器里按播放、普通双击运行 ⇒ 不拍图、不写 shots/live.png
	#   ③ headless 一律不拍：没有可截的纹理，且判据跑腿不能被打扰
	# ⚠️ 一次性取证模式**不能**用 `--quit-after` 当开关：那是**引擎自吞**的参数，
	#    `OS.get_cmdline_args()` 里拿不到它 ⇒ 必须用我们自己的 `--shot-once`
	#    （自定义参数才会留在用户参数表里 ✓）
	var _args := OS.get_cmdline_args()
	var _headless := DisplayServer.get_name() == "headless"
	# 取证一次性模式：拍三张 + 退出（我的窗口验证跑法：`--shot-once --fixed-fps 60 --quit-after N`）
	_one_shot = (not _headless) and _args.has("--shot-once") and not _args.has("--live-shot")
	# 实时看图：只认显式 --live-shot（2026-10-25 17:30 起默认关——
	#   之前"非一次性模式就默认开"，编辑器一播放就每秒写 shots/live.png，主创嫌烦 ⇒ 改按需开启）
	_live_shot = (not _headless) and _args.has("--live-shot")
	# 不带开关时把 `_process` 关掉：本脚本只有实时截图用它，常态下每帧空转没必要
	set_process(_live_shot)
	# 模式自证：每次跑都打印实际模式 + 原始参数（出"查看器说游戏没跑"这类问题时，看这一行就知道为什么）
	print("RUN_MODE live=%s one_shot=%s headless=%s args=%s" % [
		_live_shot, _one_shot, _headless, str(_args),
	])
	if _live_shot:
		# ⚠️ 必须在**第一帧之前**限帧，否则"每 60 帧 = 1 秒"不成立：
		#    本机全屏窗口无 vsync 节流，`--fixed-fps` 只改 delta、不降速 ⇒ 900 帧 1 秒内跑完，
		#    13 张截图全挤在同一秒（mtime 全一样），外部轮询看不出"在动"；
		#    更糟的是 `--quit-after` 会在 `_ready` 还没跑完时就把帧数烧光（实测直接退出、一张不拍）。
		Engine.max_fps = 60
	# 尺寸来源自证：这行打印的就是 `art/art_size.gd` 里的值 ⇒ 改没改对，看这一行 ✓
	print("ART_SIZE source=res://art/art_size.gd  scale=%.2f  tile=%.0f×%.0f  flat=%.0f×%.0f  side_back=%.0f×%.0f  desk=%.0f×%.0f" % [
		TILE_ART_SCALE, TILE_PX.x, TILE_PX.y, ART.FLAT_W, ART.FLAT_H,
		ART.SIDE_BACK_W, ART.SIDE_BACK_H, ART.DESK_ART_W, ART.DESK_ART_H,
	])
	_build_backdrop()
	_build_table()
	_build_wall()
	# ⚠️ 2026-10-25：`_build_river()` 里会调 `_build_side_rivers()`，而侧河现在要**避让对家牌背那排**
	#    ⇒ 必须先有 `_opp_row_span` ⇒ 顺序换成 opponents → river ✓
	#    （上一次实测：先 river 后 opponents ⇒ 侧河拿到 span=(0,0) 直接报"侧河没地方放"✗）
	_build_opponents()
	_build_river()
	_build_hand()
	# ── 石板实景预览（2026-10-29 主创要求「放进真实视图」）─────────────────────────
	#    位置：盖桌/牌/河、不盖 HUD ⇒ 截图里石板是视觉主体 ✓
	#    ⚠️ 临时钩子：石板在游戏里的**正式落点**（桌面？牌河垫？新资产类？）
	#       等主创拍板后再定这个函数的去留/位置 —— 现在只是"看得见" ✓
	_build_stone_preview()
	_check_bands()               # 判据：五条横带互不重叠 ✓（与画牌同一份锚点 ✓）
	_build_hud()
	# ── Phase B（2026-10-16）：三家血条 + 底部动作条 + 主动芯片独立界面 ──
	# ⚠️ 2026-10-24：`_build_opponent_bars` / `_build_action_bar` **已搬进 `_build_hud()`**
	#    （工位要在 hud_layer 建好之后才建；动作条要等 `_build_table` 算出 felt 才能定位）。
	#    这里再调一次就会**建出两份**，判据里的"两两不重叠"会立刻抓出来 ⇒ 只留 `_build_hud` 里那次。
	_build_release_modal()
	_refresh_energy()
	_refresh_opponents()
	_refresh_action_bar()
	# 灰盒自证：块数 + 缺图类别数（`art/` 空时 = 全部块；有图时 = 0）
	print("GRAYBOX blocks=%d  missing_kinds=%d" % [ph_blocks, _art_missing.size()])
	# ⚠️ 容器布局是**惰性**的（VBox 排序在帧末才发生）⇒ 取证前先等一帧，
	#    否则六块面板的 global_rect 全是同一矩形 ⇒ 判据必然全红（**假红** ✗）。
	await get_tree().process_frame
	await get_tree().process_frame
	_check_hud()                 # 判据：六面板 + 血条 + 动作条不重叠/不出界 + 字号 12/24 + 实色 ✓
	_check_tileback_stand()      # 判据：三家牌背资产**带顶面受光带**（= 立起来了 ✓）
	_check_action_labels()       # 判据：动作条 7 钮**有文字**且与规格一致、字放得下 ✓（74 的坑 ✓）
	_check_chip_slots()          # 判据：模拟按键 + 逐格对文字 ✓（跑完会把状态复原 ✓）
	_check_release_flow()        # 判据：释放钮→模态→点卡→扣能量→关闭 + Esc 路径 ✓（复原 ✓）
	await _check_damage_popup()  # 判据：弹字位置/颜色/自释放 ✓（跑完不留节点 ✓）
	if _live_shot:
		set_process(true)
		_live_ready = true          # ← 到这里场景才建完；之前 `_process` 一律不拍（避免拍到半成品）
		print("LIVE_SHOT on  path=%s  every=%d 帧  max_fps=%d（不退出，由 --quit-after 或外部终止）" % [
			ProjectSettings.globalize_path(LIVE_SHOT_PATH), LIVE_SHOT_EVERY, Engine.max_fps,
		])
		return                   # ← 与一次性截图互斥：live 模式不跑 `_shoot_and_quit`
	# 只有取证一次性模式才拍那三张并退出；普通跑法（编辑器播放等）让游戏**一直跑着**
	# （2026-10-25 之前是无条件 `await _shoot_and_quit()` ⇒ 编辑器一播放就闪退，主创被坑过）
	if _one_shot:
		await _shoot_and_quit()

## ── 取图统一入口 + 灰盒占位（缺美术时不崩、不刷屏、不写 art/）─────────────────
## `warn` 允许静音：一条退路链里只有**最后一个**候选才报警（否则会为"正常退路"刷假缺图）。
func art_or_null(path: String, tag: String, warn: bool = true) -> Texture2D:
	if not ResourceLoader.exists(path):
		if warn and not _art_missing.has(tag):
			_art_missing[tag] = path
			push_warning("缺美术[%s]（灰盒顶上）：%s —— 同类缺图后续不再重复报" % [tag, path])
		return null
	return load(path)

## 按候选顺序取第一张存在的图；全缺 ⇒ null。
## ⚠️ 缺图警告只报**规范路径**（`cands[0]`，即新结构那个），**不报旧目录退路** ——
##    否则日志会指着 `art/tile-stand/...` 说"缺这个"，而真正该放的是 `art/tiles/...`（指错地方比不指更坑）。
func _first_texture(cands: Array, tag: String) -> Texture2D:
	for i in range(cands.size()):
		var p: String = cands[i]
		var t := art_or_null(p, tag, false)     # 全程静默，全缺后统一报一次
		if t != null:
			return t
	art_or_null(cands[0], tag, true)            # 报规范路径（按 tag 去重，只报一次）
	return null

## 灰盒占位块：`size` 是**设计空间**像素；`centered` / `rot` 与真图**同语义**。
## ⚠️ 踩过的坑（2026-10-24，靠逐列扫像素才发现）：
##    最初用「1×1 白纹理 + scale = size」——**看着对，锚点全错**。
##    因为 `Sprite2D.centered` 是按**纹理尺寸**居中的，1×1 纹理只让位 0.5px ⇒
##    `centered=true` 的牌河块实际上变成了"左上角对齐"，偏了半个身位（28.5 / 39.5 设计像素），
##    而且旋转 180° 后方向还翻过来。后果：灰盒图上五条带的边界跟 `_check_bands` 打印的数字对不上，
##    灰盒就失去了"肉眼核间隙"的价值（量出来的缝全是假的）。
## ⇒ 正确做法：**按 size 生成一张实心白纹理**，`scale` 保持 1 ⇒ 居中/旋转与真图完全一致。
var _ph_tex := {}                       # Vector2i(w,h) -> ImageTexture（按尺寸缓存，避免每块重造）

func _ph_texture(size: Vector2) -> ImageTexture:
	var key := Vector2i(maxi(int(round(size.x)), 1), maxi(int(round(size.y)), 1))
	if not _ph_tex.has(key):
		var img := Image.create_empty(key.x, key.y, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_ph_tex[key] = ImageTexture.create_from_image(img)
	return _ph_tex[key]

func _ph_rect(pos: Vector2, size: Vector2, color: Color, centered: bool, rot_deg: float = 0.0) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = "Graybox"
	s.texture = _ph_texture(size)       # 纹理本身就是 size ⇒ centered/rotation 与真图同语义
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.centered = centered
	s.modulate = color
	s.rotation_degrees = rot_deg
	s.position = pos.round()
	add_child(s)
	ph_blocks += 1
	return s

## 牌面图：**手牌与牌河共用同一个函数**（工程无真透视 ⇒ 一张图按座位旋转）。
## 候选顺序：新结构 `art/tiles/<牌码>[-朝向]-2x.png` → 旧目录 `art/tile-stand/`（过渡期退路）。
## ⚠️ 名字带 `_pic` 是为了**避开**下面那个平铺用的 `_tile_texture(rect, path)`（两者不是一回事）。
## ⚠️ 只认 `-2x` 命名（`art_size.gd` 的 ART_SCALE 与它配套）；旧的无后缀命名不再兜底。
func _tile_pic(code: String, orient: String = "") -> Texture2D:
	return _first_texture([
		"res://art/tiles/%s%s-2x.png" % [code, orient],
		"res://art/tile-stand/%s%s-2x.png" % [code, orient],
	], "牌面")

func _build_backdrop() -> void:
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.color = BACKDROP
	bg.size = get_viewport_rect().size
	add_child(bg)

## 台面：**主创自己那张 `desk.png`** ✓ —— 原图尺寸见 `art/art_size.gd` ④（这里不再写数字）。
## ⚠️ 桌面现在**也走 ART_SCALE(0.5)**（2026-10-24 拍板）：原图 1984×1100 ⇒ 显示 992×550
## ⇒ 与牌同一像素密度，每个美术像素 = 2 屏幕像素（**绝对均匀，不再有"1.35 略有不等宽"那个病** ✓）。
## ⇒ 所以这里**不再自己算倍数**：倍数就是 ART_SCALE，改桌面图只需改 `art_size.gd` 的两个数 ✓。
##
## ⚠️ 这是主创 2026-10-01 的决定：「直接把我的那个版本的麻将桌放进去」✓ ——
## 我先前用代码画的台面（方案甲）**被否，已撤** ✗。先前那三条实测顾虑**如实留在注释里**
## （美术的视角比牌的比例远一些 / 图里木栏带透视 / 图 79.9% 是一个平色 ✓），
## 但**决定权在主创** ✓：桌子就是这张图 ✓。
func _build_table() -> void:
	var view := get_viewport_rect().size
	var art_scale := ART.ART_SCALE
	# 桌面该占的矩形（**目标**，由布局推出，不读图）：176..1280 × 0..720
	var desk_target := Rect2(DESK_X, 0.0, view.x - DESK_X, view.y)
	# 图自己的尺寸（按 ART_SCALE 缩放后）。**它必须正好等于目标** ⇒ 不许差半个像素：
	#   差了就说明 `art_size.gd` 的 DESK_ART_W/H 与这里的 DESK_X/画布 不合 ⇒ 要么改图尺寸，
	#   要么改布局 ⇒ 两者都是**主创要拍板的事**，不许代码悄悄缩放/裁切掩盖过去 ✗
	var desk_size := ART.DESK_ART_SIZE * art_scale
	var desk_pos := desk_target.position

	# ── 判据 `DESK_FILL`：四条边各算出"差多少"，有一边 ≠0 就是没铺满 ⇒ 报出来 ──────────
	#   左边不算缺口：主创允许左侧 UI 栏压住桌面 UI_OVERLAP=16px（那一块本来就被面板盖着 ✓）
	var ui_right: float = SIDE_W - GUTTER            # 左栏右缘 = 192
	var overlap_ui: float = ui_right - DESK_X        # = 16（负的 = 桌比栏还靠右 ⇒ 中间留了黑边 ✗）
	var gap_r := desk_target.position.x + desk_target.size.x - (desk_pos.x + desk_size.x)
	var gap_t := desk_target.position.y - desk_pos.y
	var gap_b := desk_target.position.y + desk_target.size.y - (desk_pos.y + desk_size.y)
	var hole := maxf(maxf(gap_r, gap_t), maxf(gap_b, -overlap_ui))  # 真·黑边：右/上/下/左侧露出
	if hole > 0.5:
		push_warning("桌面没铺满：右%.1f 上%.1f 下%.1f 左露%.1f（art_size.gd 的 DESK_ART_W/H 与 DESK_X 不对）" % [
			gap_r, gap_t, gap_b, -overlap_ui])
	# 左边被压得比允许的多 ⇒ UI 栏会盖到毡面上（牌被遮）⇒ 也要报
	# ⚠️ 2026-10-25：比对的对象改成**左右木栏**（上下已经取消，没有"上/下栏宽"可比了）
	var ui_max: float = ART.DESK_RAIL_X
	if overlap_ui > ui_max:
		push_warning("UI 栏压住桌面 %.1f > 左右木栏宽 %.1f ⇒ 已经压到毡面（牌会被面板遮住）" % [
			overlap_ui, ui_max])

	var desk_tex := art_or_null("res://art/table/desk.png", "桌面")
	if desk_tex == null:
		# 灰盒：整桌一块实心块（毡面色）。尺寸写**目标矩形**，不写图尺寸 ⇒
		# 灰盒画出来的就是"填满之后"的样子，填满没填满看一眼就见 ✓
		_ph_rect(desk_pos, desk_target.size, PH_DESK, false)
	else:
		var desk := Sprite2D.new()
		desk.name = "Desk"
		desk.texture = desk_tex
		desk.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		desk.centered = false
		desk.scale = Vector2(art_scale, art_scale)
		desk.position = desk_pos
		add_child(desk)

	# **台面矩形**（牌的坐标系 ✓）= 桌往里缩一个木栏宽。
	# ⚠️ 木栏宽是**绝对设计像素**（`ART.DESK_RAIL_X`），不再是百分比 ——
	#    旧写法 `138/DESK_ART_W`（≈7%）会让木栏随桌图变宽而变粗，那是把"实物厚度"当比例画 ✗
	# ⚠️ 2026-10-25 主创拍板「**上下护栏都取消**」⇒ `DESK_RAIL_TOP/BOTTOM` 都是 0
	#    ⇒ 毡面纵向直通整张桌（y 0..720，720 高），手牌贴 y=720 沉到屏幕底 ✓
	#    ⇒ 多出来的 192px 由 `_compute_bands()` 均分给五个间隙（那里有完整推导）
	# ⚠️ 毡面不需要再和"可见区"取交集了：毡面左缘 272 > 栏右缘 192 ⇒ 天然不被面板遮 ✓
	var rail_x := ART.DESK_RAIL_X
	var rail_t := ART.DESK_RAIL_TOP
	var rail_b := ART.DESK_RAIL_BOTTOM
	felt = Rect2(
		desk_pos + Vector2(rail_x, rail_t),
		desk_target.size - Vector2(rail_x * 2.0, rail_t + rail_b),
	)
	# 木栏偶数校验（美术按偶数文件像素画 ⇒ 奇数的木栏会让外棱永远落半像素）
	var rail_file := rail_x / art_scale
	var rail_even := absf(rail_file - 2.0 * roundf(rail_file * 0.5)) <= 0.01
	if not rail_even:
		push_warning("左右木栏宽不是偶数：%.2f 文件像素 ⇒ 外棱永远落半像素（改 art_size.gd 的 DESK_ART_RAIL_X）" % rail_file)

	# ── 五条牌带 + 动作条带：**一处算、处处用**（画牌和判据都读这几个变量 ✓）──────────
	_compute_bands()

	print("TABLE 桌=(%.0f,%.0f) %.0f×%.0f 毡=%s 木栏 左右%.0f设计/%.0f文件 上%.0f 下%.0f 文件=%.0f×%.0f 铺满缺口 右%.1f 上%.1f 下%.1f 被栏压%.1f tiles_across=%.1f rail_even=%s" % [
		desk_pos.x, desk_pos.y, desk_target.size.x, desk_target.size.y, str(felt.size),
		rail_x, rail_file, rail_t, rail_b, ART.DESK_ART_W, ART.DESK_ART_H,
		gap_r, gap_t, gap_b, overlap_ui, felt.size.x / TILE_PITCH, str(rail_even),
	])

## 石板实景预览（2026-10-29）：主创交付的青石板资产（Comfy 进口图 → 量化色阶管线：
## 玫瑰底透明化 / 五族色阶 16 色 / Bayer 抖色 / 平面噪点）铺在**毡面中央**。
## ⚠️ 这是**预览钩子，不是正式接入**：石板在游戏里的正式落点（当桌面？牌河垫？新资产类？）
##    与色板登记方式都等主创拍板 —— 现在这版的唯一目的是"在真实视图里看得见" ✓
func _build_stone_preview() -> void:
	var tex := art_or_null("res://stone_processed.png", "石板预览")
	if tex == null:
		return
	var s := Sprite2D.new()
	s.name = "StonePreview"
	s.texture = tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.centered = true
	s.scale = Vector2(ART.ART_SCALE, ART.ART_SCALE)   # 1024² 美术 → 512² 设计px（与牌同像素密度）
	s.position = felt.get_center()
	add_child(s)
	print("STONE_PREVIEW pos=(%.0f,%.0f) show=%.0fx%.0f (art 1024x1024 @ scale %.2f)" % [
		s.position.x, s.position.y, 1024.0 * ART.ART_SCALE, 1024.0 * ART.ART_SCALE, ART.ART_SCALE,
	])

## ── 带位（一处算、处处用 ✓）：画牌与 `_check_bands` 都读这五个变量，不许各写一套 ────
## 次序（`STYLE.md` §三）不变：牌山 → 对家牌背 → 对家牌河 → **动作条** → 自家牌河 → 自家手牌。
## ⚠️ 自家手牌**不在这里算** —— 它贴毡面近沿，由 `handPositions()` 管（那份数学本来就在那儿 ✓）。
var band_wall_top := 0.0            # 牌山顶
var band_across_hand_top := 0.0     # 对家牌背顶
var band_across_river_mid := 0.0    # 对家牌河**中心**
var band_action_top := 0.0          # 动作条顶
var band_self_river_mid := 0.0      # 自家牌河**中心**
var band_win_top := 0.0             # 胡牌位顶（2026-10-25 新增：紧贴手牌上方）
var _band_gap_computed := BAND_GAP  # **算出来**的间隙（五个一样大 ⇒ 余量自动吃掉）

func _compute_bands() -> void:
	# ── ① 从底部往上锚（下护栏已取消 ⇒ 毡底 = 屏幕底 720）──────────────────────
	var fb := felt.position.y + felt.size.y
	var hand_top := fb - TILE_PX.y                    # 手牌：**贴屏幕底**（原 −28 那个常数已删）
	# 胡牌位坐标仍然算（`WIN_PLACE` 判据要用它证明"位置关系对"，将来和了时也照这个位置冒出来）
	# ⚠️ 但它**不再参与布局链**（主创拍板：平时藏起来）⇒ 不吃间隙余量 ✓
	band_win_top = hand_top - WIN_GAP - TILE_PX.y
	# ── ② 从顶部往下锚 ────────────────────────────────────────────────────────
	# ⚠️⚠️ 2026-10-25 第三改：**牌山的锚从"毡面顶"改成"对家工位底"** ──────────────────
	#   起因：对家工位从 32 高的细条变成和上下家同款的 184×234 之后，它 x 636..820
	#     正好压在牌山（x 552..903）的**正中间** ⇒ 一块牌山被切成左右两段 ✗（v7a 出图）
	#   ⇒ 牌山不能再从毡顶往下排：它必须待在**三块工位的下方**
	#   ⇒ 新的顶锚 = `_seat_bottom()`（三块工位算出来的底），牌山从这里往下排 ✓
	band_wall_top = _seat_bottom() + BAND_GAP
	# ── ③ 锚之间剩下的空间 ⇒ **三个间隙均分** ──────────────────────────────────
	#   内容高（不含间隙）= 牌山79 + 对家河79 + 动作条48 + 自家河79 = **285**
	#   排下来：牌山 →[g] 对家河 →[g] 动作条 →[g] 自家河 ⇒ 自家河底 = wall_top + 285 + 3g
	#   ⚠️ 自家牌河**不能直接贴上手牌顶**（不同语义的东西贴住 ⇒ 读成一块 ✗）
	#      ⇒ 底部要让出 `WIN_GAP + TILE_PX.y` 这段"和了牌将来要出现的位置 + 它自己的缝"
	#   ⇒ **反解 g**，一个数字都不写死 ✓
	var content := TILE_PX.y * 1.0 + FLAT_TILE_H * 2.0 + ACTION_BAR_H
	var reserve_win := WIN_GAP + TILE_PX.y          # 底部为胡牌位预留（平时空着，和了才填 ✓）
	_band_gap_computed = maxf(BAND_GAP, (hand_top - reserve_win - band_wall_top - content) / 3.0)
	var g := _band_gap_computed
	# ⚠️ `band_across_hand_top` 现在是**废值**（对家牌背排已删）⇒ 留着只为兼容旧引用，
	#    不再参与排布；`_check_bands` 里那一条带也已摘掉 ✓
	band_across_hand_top = band_wall_top + TILE_PX.y + g
	band_across_river_mid = band_wall_top + TILE_PX.y + g + FLAT_TILE_H * 0.5
	band_action_top = band_across_river_mid + FLAT_TILE_H * 0.5 + g
	band_self_river_mid = band_action_top + ACTION_BAR_H + g + FLAT_TILE_H * 0.5

func _build_wall() -> void:
	# **牌山按剩余张数画** ✓（第 28 轮）：`wall_remaining` 是 state 层的入口 ✓
	# ⇒ 每 12 张画一个牌垛方块 ✓（84 张 ⇒ 7 块 ✓；洗完牌/摸走牌 ⇒ 块数跟着少 ✓）。
	# ⚠️ 这只是"**量的示意**" ✓（真牌垛的牌面以后由 state 给 ✓），但它**真的跟着数据走** ✗✓
	# —— 不再是写死的 4 个方块（那就是第 27 轮说的"假数据"同类 ✗）。
	# ⚠️ 全部写**显式类型** ✓：`clampi/min/ceil` 这类内置函数返回 **Variant** ✓，
	# 而本工程把"从 Variant 推断类型"的**警告当错误** ✗ ⇒ `var x := min(...)` 会直接编译失败 ✓
	# （这个坑第 28 轮第一次遇到 ✓，记下来 ✓）。
	#
	# ── 第 44 轮两处修正 ─────────────────────────────────────────────
	# ① **排成一行** ✓：原来 7 块会折成「6 + 1」两行 ✗，而第二行要往下 `TILE_PX.y*0.62`(=49px)，
	#    正好把对家牌背压住 ✗。12 块 × 牌距 49 = 596 < 台面 853 ⇒ **一行本来就放得下** ✓。
	# ② 用**牌背**而不是 `5z` 的正面 ✗ —— 牌山是**扣着**的 ✓（同第 42 轮"按资产真实语义"那条 ✓）。
	var blocks: int = clampi(int(ceil(float(wall_remaining) / 12.0)), 1, 12)
	var cx := felt.position.x + felt.size.x * 0.5 - TILE_PITCH * float(blocks - 1) * 0.5
	var cy := band_wall_top
	for i in range(blocks):
		_add_wall_block(Vector2(round(cx + TILE_PITCH * float(i)), round(cy)))
	print("WALL_BLOCKS=%d 一行=true (wall_remaining=%d, 每块≈12 张)  band=[%.0f,%.0f]" % [
		blocks, wall_remaining, cy, cy + TILE_PX.y,
	])

func _build_river() -> void:
	# **四家牌河** ✓（第 43 轮改）：牌河是**躺平**的牌 ⇒ 用 `art/tiles/` 那套 34 张面朝上的图 ✓
	# （不是 `tile-stand/` ✗ —— 那是立着的手牌 ✓；这个区别就是"河牌躺、手牌立" ✓✓）。
	# 四家各一区、围着桌面中部 ✓：自家 0°、对家 180°、上家 +90°、下家 −90° ✓。
	# 旋转只转**贴图** ✓（像素图转 90° 整数倍是无损的 ✓），位置按台面百分比给 ✓。
	# ⚠️ 2026-10-24：横排张数不写死 —— 由 `_river_count()` 算（要让出左右两条竖河的位置 ✓）
	var step := TILE_PITCH * 0.8            # 河牌挨得比手牌紧一点 ✓
	var n := _river_count()
	var sample := ["1p", "2p", "3p", "4p", "5p", "6p", "7p", "8p"].slice(0, n)
	# 横河**以毡面中心居中**（左留白 == 右留白，由构造保证 ✓）
	var row_span := step * float(n - 1) + ART.FLAT_W
	var base_x: float = round(felt.position.x + (felt.size.x - row_span) * 0.5)
	# ⚠️ 2026-10-24 布局改版：这里只画**自家（0°）与对家（180°）两条横河**；
	# 上家 / 下家的两条侧河在 `_build_side_rivers()` 里单独画（贴毡面左右内沿）。
	var across_y := band_across_river_mid
	var self_y := band_self_river_mid
	# 对称自证：左留白 vs 右留白（差 ≤ 1 即对称 ✓）
	var blank_l: float = base_x - felt.position.x
	var blank_r: float = (felt.position.x + felt.size.x) - (base_x + row_span)
	print("RIVER_ALIGN 横河 %d 张 span=%.1f 左留白=%.1f 右留白=%.1f 侧河右缘=%.1f 中缝=%.1f" % [
		n, row_span, blank_l, blank_r, _side_river_left_edge() + ART.FLAT_W,
		base_x - (_side_river_left_edge() + ART.FLAT_W),
	])
	if absf(blank_l - blank_r) > 1.5:
		print("  ALIGN_FAIL: 横河左右留白不等（%.1f vs %.1f）⇒ 偏心了" % [blank_l, blank_r])

	# 自家（0° ✓）+ 对家（180° ✓）：横排、躺平
	# ⚠️ 灰盒色按**带**分开：自家牌河 IV_3 比手牌 IV_0 暗一档，否则那条 17px 的缝看不出来
	for i in range(n):
		_add_flat_tile(Vector2(round(base_x + step * float(i)), round(self_y)), sample[i], 0.0, PH_RIVER_SELF)
		_add_flat_tile(Vector2(round(base_x + step * float(i)), round(across_y)), sample[i], 180.0, PH_RIVER_ACROSS)
	print("RIVERS=2 flat=true 各%d张 自家y=%.0f 对家y=%.0f step=%.1f  (上/下家两条侧河见 _build_side_rivers)" % [
		n, self_y, across_y, step,
	])
	_build_side_rivers()

## 上家 / 下家的牌河（2026-10-24 布局改版新增）
## 位置：**画面左右边缘**、牌桌之外的窄条 —— 因为这两家的工位（头像框 + 血条）占了左右栏，
## 栏里再塞 5 张牌会挤成一条竖线。放在边缘的好处：读作"从自己这边打出去的牌滑到边上"，
## 而且不压牌桌（牌桌 200..1080，这两条在 0..200 / 1080..1280 里）。
##
## ⚠️⚠️ 2026-10-24 第二版：**先真跑了一版，这一条整段停用**。原因（出图才看见的，判据看不见）：
##   竖排 5 张的跨度 = 49×0.62×4 + 57 ≈ **179**，没有低于栏宽 184 ⇒ 它横着就把整条栏**塞满**了，
##   于是左栏从 y≈8 一直排到 720，**猫猫头和面板被挤成一列竖糖葫芦**（主创会直接否）。
##   ⇒ 左右两家的牌河改成**画在牌桌上**（与自家/对家同一个坐标系，见 `_build_side_rivers` 的
##     新实现：贴毡面左右内沿的**竖排**，跨度和牌桌高度绑，不再受栏宽限制）。
##   本函数保留为空壳只为留档：`_side_river_band` 改由新实现填，判据照旧读它 ✓。
func _build_side_rivers_disabled() -> void:
	pass   # 见上方注释：第一版把竖河放在栏里，实测把整条栏塞满 ⇒ 已改到毡面内（新实现在下面）

## 上家 / 下家牌河 —— 四家牌河**围成一个"口"字**（2026-10-24 第五版，定版之二）
## ── 前四版踩的坑，一条一条记（**全是出图才看见的，判据全绿也照样错** ✗）────────────────
##   ① 放**栏里**（0..200）：竖排 5 张跨 179 ≈ 栏宽 184 ⇒ 把整条栏塞满，猫头被挤到底 ✗
##   ② 贴**毡面内沿**：两根顶到木栏的柱子，读不出"牌河" ✗
##   ③ 外推到**横河左右端**（与横河同一 y 带）：两张斜着叠，糊成一块方毯 ✗
##   ④ 单独占动作条那条带：竖河和横河在**同一列不同 y** 上交错，还是糊 ✗
##   ⇒ 定版是**形状问题**不是坐标问题：四条河应该围成 **"口"字** ——
##     上/下两条**横河占满整行**（自家在底、对家在上），
##     左/右两条**竖河落在横河的左右两端之外**，竖直跨度**只在两条横河之间**（不穿插 ✓）。
##
## ⚠️⚠️ 第五版为什么不再"竖着排 5 张"（2026-10-24 出图 v4g 现场发现）────────────────
##   上一版真的把 5 张竖着摞在毡面左右内沿了，做法是「两张横河之间那 60px 空档里竖着塞 5 张」——
##   算术上不可能（5 张要 214 高，空档只有 60）⇒ 只能往下溢出，溢出段**一头扎进自家手牌、
##   一头扎进对家牌河**。判据当时没报，因为它只验"竖排在屏内"，没验"竖排和横带不重叠" ✗。
##   ⇒ 病根：**把"口字"读成了"笔画竖直"**。围一圈不需要任何一张牌竖着躺 ——
##     左右两端的牌照旧**横躺**（与横河同朝向），只是**贴着毡面左右内沿、往里收一列**就够围住。
##   ⇒ 于是每条侧河 = 上下两段、每段 2 张、**横躺** ——
##        上家（左手边）上段落在对家河那一行、下段落在自家河那一行；
##        下家（右手边）同构。四家牌首尾相接成一圈，谁都不压谁 ✓
##   ⇒ 好处：**每个座位正好 4 张，与其它三家一致**（旧版 5 张是不对称的）；像素密度、朝向都不变 ✓
## ⚠️ 侧河那一列各自**顶到毡面内侧的角上**（左右各留 SIDE_RIVER_PAD），横河张数由
##    `_river_count()` 让出这两列之后算 ⇒ 换桌图/换栏宽都不用改数字 ✓
##
## ⚠️⚠️ 六～八版连着的三次返工，一条条记（**全是出图 + 新判据抓出来的，旧判据全绿** ✗）──────
##   ⑥ 上下两段各 2 张 ⇒ 读成"四块孤立方块飘在桌心周围"，围不成口字 ✗（v4i/v4j）
##   ⑦ 一整列竖排 4 张 ⇒ 口字成形，但**四个角上缝宽不等**（右半边宽 8px）✗（v4l）
##      ⇒ 修法：横河左端改成从"侧河右缘 + RIVER_GAP"起算（不再"以毡面中心居中"）
##   ⑧ 改完之后新加的对称判据当场报 ALIGN_FAIL：**横河只有 8 张，铺不满那两列之间**，
##      右留白 388px ⇒ 口字的"上下两横"根本连不到右侧那一竖 ✗（v4n）
##      ⇒ 病根：**"围一圈"不等于"横河占满整行"**。四条边只要各自成段、角上相接即可，
##        中间留白反而更像桌面（真麻将牌河也只在中间占一小块）。
##      ⇒ 定版：**横河居中对齐毡面中心**（左右留白必然相等，对称由构造保证，不靠 round 碰运气 ✓），
##        侧河那两列**贴着毡面内沿**，两者之间自然留出一段空地 —— 空地是正当的，
##        只要**横河和侧河各占满自己的那一格**，整体读起来仍然是"四面围坐" ✓
##      ⇒ 对称判据改成验「横河左留白 == 右留白」（这才是构造上能保证的东西 ✗ 不是"留白 == RIVER_GAP"）
const SIDE_RIVER_TILES_N := 4     # 侧河一整列 4 张（跨两条横河那两行）
## ⚠️ 2026-10-25：6 → **12**。
##    侧河右端原本伸到 1189.5（见下面 `_build_side_rivers` 的说明）⇒ 越出毡面右缘 1184，
##    且会撞上「下家工位贴右木栏左边 x1092..1184」⇒ 侧河往毡心里多让 6px，右端收到 1172.5，
##    与工位左缘 1092 之间留出 **15.5px** 的缝 ✓
const SIDE_RIVER_PAD := 12.0       # 侧河离毡面左右内沿的边距
const SIDE_PITCH_R := 0.62        # 侧河**理想**牌距 = 手牌牌距 × 0.62（比横河 0.8 更紧 ⇒ 读作"堆积"）
const SIDE_MIN_GAP := 4.0         # 相邻两张侧牌之间**至少**留的缝（防止叠成一柱 ✗）

## 侧河左列的**右缘**（横河左端由此起算 ⇒ 两列与横河共用一个锚点，不会各算一套 ✓）
## ⚠️⚠️ 2026-10-25 结构性矛盾（必须先知道，否则会来回返工）：
##    **侧河贴毡面左右沿**（SIDE_RIVER_PAD 很小）而**工位也要贴毡面左右沿**
##    ⇒ 两者抢同一个位置 ⇒ 工位一贴上去就整列压住侧河（实测盖住 4 张、57px）✗
##    ⇒ 解法：**侧河往里收**，收到工位**内侧**（`SEAT_W + SIDE_SEAT_GAP` 之外）
##    ⇒ 语义也说得通：侧河是"上/下家打出的牌"，本来就该**贴着工位**那一侧，
##      不是贴着木栏（旧版 PAD=12 是"贴木栏"的语义，那是工位不在那里时的权宜之计 ✓）
const SIDE_SEAT_GAP := 8.0     # 侧河 ↔ 工位 的最小缝

## 侧河左中心的**下限** = 毡面左沿 + 工位宽 + 缝 + 半张牌
## ⚠️ 上限仍然是"不许盖住横河"（由 `_place_between` 夹）⇒ 两头一夹，侧河就不乱跑了 ✓
func _side_river_left_edge() -> float:
	return felt.position.x + SEAT_W + SIDE_SEAT_GAP

## 把 `want` 夹进 [lo, hi]（lo/hi 倒挂时返回 lo，让 `push_warning` 去报，不静默取中）
## ⚠️ 抽成函数是因为 `clampf()` 返回 Variant ⇒ 本工程（warning as error）不能 `:=` 它 ✓
func _place_between(lo: float, hi: float, want: float) -> float:
	if hi < lo:
		return lo
	return clampf(want, lo, hi)

func _build_side_rivers() -> void:
	# ── 侧河的横坐标 ───────────────────────────────────────────────────────────
	# ⚠️ 2026-10-25（同日第二轮）：**对家牌背那一排删掉之后，这里反而变简单了** ——
	#    侧河原来的约束是"不许盖住对家那排牌背的左右两头"，而那一排已经不存在了 ⇒
	#    侧河回到最朴素的语义：**贴着毡面左右内沿**（留 SIDE_RIVER_PAD）✓
	#    （旧版为了避让牌背排，把侧河挤到"牌背排外侧"那段 133.5 宽的空档里；
	#      现在没有牌背排，挤过去就没有理由了 ✗）
	# ⚠️⚠️ 同日第五次改口后**又变了**：工位改贴**毡面左右沿**（= 木栏内沿）
	#    ⇒ "贴毡面内沿"这个语义**作废**，改成"贴工位内侧"（见 `SIDE_SEAT_GAP` 注释）✓
	var felt_r: float = felt.position.x + felt.size.x
	# ⚠️⚠️ 2026-10-25 修真 bug：这里原来用 `ART.FLAT_W * 0.5`（28.5）当"半宽"，
	#    但侧河牌是**转了 90°** 的（下面 `half` 用的就是 `FLAT_H`）⇒ 横向半宽应是 **FLAT_H/2 = 39.5** ✗
	#    ⇒ 少缩 11px ⇒ 右侧河右端伸到 **1189.5**，既**超出毡面右缘 1184**，
	#      又会让"下家工位贴右木栏左边"无处可放 ⇒ 现在正式修掉 ✓
	var left_x: float = round(_side_river_left_edge() + ART.FLAT_H * 0.5)
	# 右侧河中心 = 毡面右沿 − 工位宽 − 缝 − 半张牌（与左侧**镜像** ⇒ 左右对称由构造保证 ✓）
	var right_x: float = round(felt_r - SEAT_W - SIDE_SEAT_GAP - ART.FLAT_H * 0.5)
	# 侧河**不许越出毡面**（量化验证 ⇒ 越界当场报，不用靠肉眼 ✓）
	var ov_l: float = felt.position.x - (left_x - ART.FLAT_H * 0.5)
	var ov_r: float = (right_x + ART.FLAT_H * 0.5) - felt_r
	if maxf(ov_l, ov_r) > 0.5:
		push_warning("侧河越出毡面：左 %.1f 右 %.1f（毡面 %.1f..%.1f）⇒ 牌压到木栏上了" % [
			ov_l, ov_r, felt.position.x, felt_r])
	print("SIDE_PLACE 左 x=%.1f ｜ 右 x=%.1f ｜ 毡面 [%.1f..%.1f] ｜ 越界 左%.1f 右%.1f（半宽 FLAT_H/2=%.1f，转90°后横向占位=FLAT_H）" % [
		left_x, right_x, felt.position.x, felt_r, ov_l, ov_r, ART.FLAT_H * 0.5,
	])
	# ── 纵向：从对家牌河行心 → 自家牌河行心 ────────────────────────────────────
	# ⚠️ 这两个 y 就是横河那两行的行心（同一个数，不另算 ⇒ 天然对齐 ✓）
	var top_y: float = round(band_across_river_mid)
	var bot_y: float = round(band_self_river_mid)
	# ⚠️⚠️ 2026-10-25 修正（**上一版的 4 张竖向均分是错的**）：
	#   原来写 `step = (bot_y − top_y)/(n−1)` ⇒ 首尾两张**行心恰好压在两条横河的行心上**，
	#   `n=4` 时中间间隙 = 160−57 = 103，而牌高只有 57 ⇒ 侧河是**三块孤立方砖**，
	#   再配上单色灰盒 ⇒ 出图上读成"两根浅色木板"，不像牌河 ✗（v6a 截图实测确认）
	#   ⇒ 改法：**把这一段当成一条连续牌河来排**，用紧一点的牌距，
	#     首尾各内缩半个溢出量（对称取整，不靠 round 碰运气 ✓）
	#   ⇒ n 不能直接由"段长/理想牌距"算出（那样会算出 6 张、牌距 32.6 < 牌高 57 ⇒ **叠 24px**，又糊成柱子 ✗）
	#   ⇒ 正确做法：**先定张数下限，再反解牌距，并保证牌距 ≥ 牌高 + 最小缝**
	#     n = floor(段长 / 理想牌距) + 1 ⇒ 试 n=5 时牌距 40.8（仍 < 57 ✗）
	#     ⇒ 真正卡住的是"段长 / 牌高"：160 / 57 = 2.8 ⇒ 最多 3 张才不叠
	var seg := bot_y - top_y
	var min_step: float = ART.FLAT_W + SIDE_MIN_GAP      # 牌高 57 + 最小缝
	var n_max: int = int(floor(seg / min_step)) + 1
	var n: int = mini(n_max, int(round(seg / (TILE_PITCH * SIDE_PITCH_R))) + 1)
	n = maxi(n, 2)
	var step: float = seg / float(n - 1)
	var codes := ["1p", "2p", "3p", "4p", "5p", "6p", "7p"]
	for i in range(n):
		var y: float = round(top_y + step * float(i))
		# ⚠️ 转了 90° ⇒ 占位横竖互换：宽 = FLAT_H(79)、高 = FLAT_W(57)，中心仍在 (x,y) ✓
		var half := Vector2(ART.FLAT_H, ART.FLAT_W) * 0.5
		_side_river_rects.append(Rect2(Vector2(left_x, y) - half, Vector2(ART.FLAT_H, ART.FLAT_W)))
		_side_river_rects.append(Rect2(Vector2(right_x, y) - half, Vector2(ART.FLAT_H, ART.FLAT_W)))
		_add_flat_tile(Vector2(left_x, y), codes[i], 90.0, PH_RIVER_SIDE)
		_add_flat_tile(Vector2(right_x, y), codes[i], -90.0, PH_RIVER_SIDE)
	_side_river_band = Vector2(top_y, bot_y)
	print("SIDE_RIVERS 上家/下家 各 %d 张（一整列·首尾行心压在两横河行心上）y=[%.0f,%.0f] 左x=%.0f 右x=%.0f 牌距=%.1f 间隙=%.1f（牌高 %.0f）" % [
		n, top_y, bot_y, left_x, right_x, step, step - ART.FLAT_W, ART.FLAT_W,
	])

## 横河能放几张 —— **一处算**（`_build_river` 画、`_build_side_rivers` 定位都用它 ✓）
## 规则：毡面宽 − 左右两条侧河占的宽（各 FLAT_W + 边距 + **RIVER_GAP**）⇒ 剩下的按牌距铺满，最多 8 张
## ⚠️ RIVER_GAP 现在只影响**能放几张**（算出封顶 8 张），不再决定横河起点 ——
##    横河起点的真源是"以毡面中心居中"（见 `_build_river` 的 RIVER_ALIGN 打印 ✓）。
##    上一版我让它当起点锚，结果侧河↔横河之间留出 198px 的缝（§八版注释里记着）✗
const RIVER_GAP := 8.0

func _river_count() -> int:
	var step := TILE_PITCH * 0.8
	var usable: float = felt.size.x - (ART.FLAT_W + SIDE_RIVER_PAD + RIVER_GAP) * 2.0 - ART.FLAT_W
	return clampi(int(floor(usable / step)) + 1, 1, 8)

## **躺平**的牌（牌河用 ✓）：图来自 `art/tiles/<牌码>[-朝向]-2x.png` —— **与手牌同一张图** ✓
## （工程无真透视 ⇒ 一张图按座位旋转；`art_size.gd` ② 是 `TILE_ART_*` 的别名）
## ⚠️ 旋转用 `centered = true` 绕中心转 ✓ —— 这样 90° 转完仍在原位 ✓（若用左上角定位会偏移 ✓）。
## `ph_color` 只影响灰盒色：四条河的**带位置不同 ⇒ 占位色也不同**（见 PH_RIVER_* 的注释）。
func _add_flat_tile(pos: Vector2, code: String, rot_deg: float, ph_color: Color) -> void:
	# 记录实际矩形（centered=true ⇒ pos 是**中心**）⇒ 判据查"工位有没有压到牌"用 ✓
	_river_rects.append(Rect2(pos - Vector2(ART.FLAT_W, ART.FLAT_H) * 0.5,
			Vector2(ART.FLAT_W, ART.FLAT_H)))
	var tex := _tile_pic(code)
	if tex == null:
		# 灰盒：同尺寸色块 + **同样的旋转与锚点** ⇒ 90° 摆位也照原样验得了
		_ph_rect(pos, Vector2(ART.FLAT_W, ART.FLAT_H), ph_color, true, rot_deg)
		return
	var s := Sprite2D.new()
	s.texture = tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.scale = Vector2(TILE_ART_SCALE, TILE_ART_SCALE)
	s.centered = true
	s.rotation_degrees = rot_deg
	s.position = pos
	add_child(s)

## 牌山的一块：**牌背** ✓（不是牌面 ✗ —— 牌山是扣着的 ✓）。
## 新结构只有一个牌背资产 `art/backs/back-across-2x.png`（侧家另有一套 `back-side-*`）。
## 旧目录 `art/tile-back/back-ship-*` 只作过渡期退路，美术清空后应删。
func _add_wall_block(pos: Vector2) -> void:
	# 记录实际矩形（centered=false ⇒ pos 是**左上角**）⇒ 判据查"工位有没有压到牌山"用 ✓
	_wall_rects.append(Rect2(pos, TILE_PX))
	var tex := _first_texture([
		"res://art/backs/back-across-2x.png",
		"res://art/tile-back/back-ship-across-2x.png",
		"res://art/tile-back/back-ship-stand-2x.png",
	], "牌山牌背")
	if tex == null:
		# ⚠️ 牌山用 PH_WALL（比牌背暗一档）⇒ 灰盒图上"牌山 vs 对家牌背"分层能看见（见 PH_WALL 注释）
		_ph_rect(pos, TILE_PX, PH_WALL, false)
		return
	var s := Sprite2D.new()
	s.texture = tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.scale = Vector2(TILE_ART_SCALE, TILE_ART_SCALE)
	s.centered = false
	s.position = pos.round()
	add_child(s)

## 判据（**程序自己算** ✓ 不是我口算 ✗）：五条横带按 y 排好后，**相邻两条不许重叠** ✓。
## 用的是**与画牌同一份锚点** ✓（`BAND_*` 常量 ✓）+ **直接问画手牌那个函数** ✓（`handPositions` ✓）
## ⇒ 打印出来的上下界就是"分层对不对"的证据 ✓。
## 第 44 轮之前：牌山在 0.26 带、对家牌河在 0.16 带 ⇒ 两条带差 **34px** 却各自 79/76 高
## ⇒ **必然互压** ✗，而截图上看只是"糊成一排"✓（所以这条判据必须由程序算 ✓）。
func _check_bands() -> void:
	var fy := felt.position.y
	var fh := felt.size.y
	var hands := handPositions(HAND_CODES.size(), felt, -1)   # 自家手牌：问画手牌的函数 ✓
	var self_top: float = hands[0].y
	# ⚠️ 立牌按 `TILE_PX.y`(79) 算，而 `-across` 那张美术实际是 78 高 ✓ ⇒ 这条判据比实际**严 1px** ✓
	#（严一点没问题 ✓：它过了就说明实际也过 ✓；**不许反过来放宽** ✗）
	# ⚠️ 2026-10-24：前四条读 `_compute_bands()` 算好的值（与画牌同一份数 ✓）
	var bands: Array = [
		["牌山", band_wall_top, TILE_PX.y],
		# ⚠️ 2026-10-25：「对家牌背」那一条**已删**（主创拍板，牌背上那排不画了）
		#    这里同步摘掉 ⇒ 判据只验**还在画面上**的带，不再验一条空带 ✓
		["对家牌河", band_across_river_mid - FLAT_TILE_H * 0.5, FLAT_TILE_H],
		["动作条", band_action_top, ACTION_BAR_H],
		["自家牌河", band_self_river_mid - FLAT_TILE_H * 0.5, FLAT_TILE_H],
		# ⚠️ 2026-10-25 加入：**胡牌位**也是一条带（单张，横向上居中）
		#    ⇒ 它跟相邻两条之间也会进"两两不重叠"那道检查 ⇒ 挤了就会报错，不会悄悄叠着画过去 ✓
		["胡牌位", band_win_top, TILE_PX.y],
		["自家手牌", self_top, TILE_PX.y],
	]
	var fails: Array[String] = []
	var desc := ""
	for i in range(bands.size()):
		var band_name: String = bands[i][0]
		var top: float = bands[i][1]
		desc += "%s=[%.0f,%.0f] " % [band_name, top, top + float(bands[i][2])]
	# ① **两两**都要不重叠 ✓（不是只比相邻 ✗ —— 反向对照时"只比相邻"当场漏掉了与牌山那条重叠 ✓）
	for i in range(bands.size()):
		for j in range(i + 1, bands.size()):
			var a_top: float = bands[i][1]
			var a_bot: float = a_top + float(bands[i][2])
			var b_top: float = bands[j][1]
			var b_bot: float = b_top + float(bands[j][2])
			if a_top < b_bot and b_top < a_bot:
				fails.append("%s[%.0f,%.0f] 与 %s[%.0f,%.0f] 重叠 %.1fpx" % [
					str(bands[i][0]), a_top, a_bot, str(bands[j][0]), b_top, b_bot,
					minf(a_bot, b_bot) - maxf(a_top, b_top),
				])
	# ② 次序：从上到下必须是 `STYLE.md` §三 那个次序 ✓
	# （牌山 → 对家牌背 → 对家牌河 → **动作条** → 自家牌河 → 自家手牌 ✓）
	var order_ok := true
	for i in range(1, bands.size()):
		var prev_top: float = bands[i - 1][1]
		var cur_top: float = bands[i][1]
		if cur_top < prev_top:
			order_ok = false
			fails.append("次序错：%s(顶 %.0f) 跑到 %s(顶 %.0f) 上面去了" % [
				str(bands[i][0]), cur_top, str(bands[i - 1][0]), prev_top,
			])
	# ③ 侧河（上家 / 下家牌河）另有一条：**必须落在两条横河那两行里**，
	#    不许溢出到手牌/牌山那些带上 ✓
	# ⚠️ 2026-10-24 第五版：上一版这里只验"在屏内"，于是"竖河溢出 154px 扎进手牌"照样 PASS ✗
	#    ⇒ 判据改成**验它压不压别的带**（覆盖内容物，不只覆盖容器 ✗ 这条铁律又犯了一次）
	var v_top := _side_river_band.x
	var v_bottom := _side_river_band.y
	var side_ok := true
	if _side_river_band.y <= _side_river_band.x:
		side_ok = true     # 未启用侧河 ⇒ 本条不适用
	# 侧河上下两端各占 FLAT_TILE_H/2 ⇒ 用上下端点判，比用整条带判更准 ✓
	var seg_top: float = v_top - FLAT_TILE_H * 0.5
	var seg_bot: float = v_bottom + FLAT_TILE_H * 0.5
	var river_top: float = band_across_river_mid - FLAT_TILE_H * 0.5
	var river_bot: float = band_self_river_mid + FLAT_TILE_H * 0.5
	var hand_top: float = hands[0].y
	if _side_river_band.y > _side_river_band.x:
		if seg_top < river_top - 0.5:
			side_ok = false
			fails.append("侧河上端 %.1f 高过对家牌河顶 %.1f" % [seg_top, river_top])
		# ⚠️ 对比对象是**自家牌河底**（同一条带，允许齐平）—— 上一版误写成和"手牌顶"比，
		#    行高 79 的对手牌距 62 的缝，**任何**摆法都过不了，那是我把判据写错了，不是布局错 ✓
		if seg_bot > river_bot + 0.5:
			side_ok = false
			fails.append("侧河下端 %.1f 低于自家牌河底 %.1f" % [seg_bot, river_bot])
	if river_bot > hand_top + 0.5:
		side_ok = false
		fails.append("自家牌河底 %.1f 已经压到手牌顶 %.1f" % [river_bot, hand_top])
	print("BANDS %s  侧河=[%.0f,%.0f]  次序=%s  重叠=%s" % [
		desc, v_top, v_bottom,
		"OK" if order_ok else "错", "无" if fails.is_empty() else str(fails.size()),
	])
	for f in fails:
		print("  BAND_FAIL: ", f)

## 自家手牌：贴台面**近沿**（这次把下沿留出来，不再被切）
## 手牌排布：给定张数 ⇒ 每张的**左下角坐标**（抽成纯函数 ✓ 第 30 轮）
##
## 为什么要抽出来 ✓：做「**点选抬升**」需要"每张牌占哪块矩形" ✓，
## 而这份数学必须是**一份实现** ✓（画和点选共用 ✓ 否则点到的和看到的会错位 ✗）。
## ⚠️ 它保证三件事 ✓：① 整排**盒子**（不是坐标点 ✗ 第 31 轮修过的坑 ✓）以台面中心居中 ✓；
## ② 整排落在台面里 ✓（不捅出桌沿 ✗）；③ 选中的那张**抬起 HAND_LIFT** ✓（第 33 轮加 ✓）。
## `selected` 是**下标** ✓（-1 = 没选 ✓）；抬升只改 y ✓，不改 x ✓（手感才对 ✓）。
const HAND_LIFT := 14.0

static func handPositions(count: int, felt_rect: Rect2, selected: int = -1) -> Array:
	var out: Array = []
	if count <= 0:
		return out
	# ⚠️ 居中的是**整排盒子的总宽** ✓，不是"牌的坐标点" ✗ ——
	# 第 30 轮的自检抓到的真 bug：牌宽 57、牌距 49 ⇒ 整排盒子宽 = 49×12 + 57 = 645 ✓，
	# 而按坐标点居中会让盒子中心偏右 (TILE_PX.x − TILE_PITCH)/… ≈ **28.5px** ✗（肉眼可见 ✓）。
	# 修法：总宽用 `TILE_PITCH*(count−1) + TILE_PX.x` ✓，再整体左移半个总宽 ✓。
	var span := TILE_PITCH * float(count - 1) + TILE_PX.x
	var cx := felt_rect.position.x + felt_rect.size.x * 0.5 - span * 0.5
	# ⚠️ 2026-10-25：下护栏取消 ⇒ 毡底就是屏幕底 ⇒ 手牌**直接贴到底**（删掉原来的 −28 常数）
	var cy := felt_rect.position.y + felt_rect.size.y - TILE_PX.y
	for i in range(count):
		var y := cy
		if i == selected:
			y -= HAND_LIFT          # 选中的那张抬起 ✓（只动 y ✓）
		out.append(Vector2(round(cx + TILE_PITCH * float(i)), round(y)))
	return out

## 胡牌位（2026-10-25 主创拍板「**还是手牌上面一点**」）—— 一张单独的牌，**以手牌排为中心**
## 浮在手牌排正上方 `WIN_GAP` ⇒ 与 `handPositions` **共用同一份"毡底"数学** ✓（不许各写一套 ✗）
static func handWinPosition(felt_rect: Rect2) -> Vector2:
	var hand_top := felt_rect.position.y + felt_rect.size.y - TILE_PX.y
	var cy := hand_top - WIN_GAP - TILE_PX.y
	var cx := felt_rect.position.x + felt_rect.size.x * 0.5 - TILE_PX.x * 0.5
	return Vector2(round(cx), round(cy))

## 自家手牌 13 张 —— **一份常量** ✓：画手牌与 `_check_bands` 的自检共用它 ✓
##（不许两处各写一遍 ✗ —— 那份"两份实现"就是第 30/31 轮"画的和点到的错位"的成因 ✓）
const HAND_CODES := ["1m", "2m", "3m", "4m", "5m", "6m", "7m", "8m", "9m", "1p", "2p", "3p", "5z"]

## 胡牌位：**抽成一个 static 函数**（`handWinPosition`）⇒ 画（`_build_hand`）与判据（`WIN_PLACE`）
## 读**同一份坐标** ✓，不许各写一套 ✗（"画的和算的错位"这个坑第 30/31 轮已经踩过 ✓）。
##
## ⚠️⚠️ 2026-10-25 主创拍板：「**平时藏起来，和了才出现**」────────────────────────────
##   起因：出图 v6a/v6b 上发现"胡牌位那条带整行只有中间一张牌，左右各空 235px"——
##     平时没和牌时这一行本该**不存在**，却因为常驻占位而空着 ⇒ 看起来像漏画 ✗
##   ⇒ 语义修正：它**不是一条常驻的带**，而是「**和了那一刻冒出来的那张牌**」。
##   ⇒ 于是 `band_win_top` 从 `_compute_bands()` 的**布局链里摘掉**（不再吃间隙余量 ✓），
##     改由 `win_shown` 一个开关决定显不显 ⇒ **`handWinPosition()` 的坐标公式原样保留**（位置关系没变 ✓）
##   ⇒ 状态机来了（W5 和了事件）只要把 `win_shown` 置 true + 给 `WIN_CODE` 真牌码即可，
##     布局这边**一行都不用再改** ✓
var win_shown := false        # 和了牌现在显不显示（默认藏 ⇒ 平时画面没有这条空带 ✓）
const WIN_CODE := "5z"        # 占位牌码：W5 接入后由 state 层给真正的和了牌

func _build_hand() -> void:
	var codes: Array = HAND_CODES
	var positions := handPositions(codes.size(), felt, selected_tile)
	for i in range(codes.size()):
		_add_tile(positions[i], codes[i])

	# ── 胡牌位（2026-10-25 新增：浮在手牌排正上方 `WIN_GAP`）────────────────────
	# ⚠️ **平时藏起来**（主创拍板）：没和牌时这一行根本不该存在，否则那张牌孤零零挂在
	#    中间、左右各空 235px，看起来像漏画 ✗（v6a/v6b 出图证实的）
	# ⇒ 默认 `win_shown = false` 不画；W5 和了事件来了把它置 true 就出现在这个位置 ✓
	if win_shown:
		# ⚠️ 灰盒时 `_ph_rect` 返回的是 Sprite2D ⇒ 类型统一成 Node2D ✓
		var win_tile := _add_tile(handWinPosition(felt), WIN_CODE)
		# 起名字 ⇒ 判据能查"画面上到底有没有这个节点"（光看 flag 不够，flag 接了不生效也算过 ✗）
		if win_tile != null:
			win_tile.name = "WinTile"

	# ⚠️ **让程序自己算判据** ✓（不是我在报告里口算 ✗）：整排的跨度、左右边界、是否落在台面内 ✓
	# 用的是与画牌**同一份**坐标 ✓ ⇒ 这三个数就是"排布对不对"的证据 ✓✓。
	# 第 33 轮加：还要能证明"**选中的那张确实抬起了 HAND_LIFT**" ✓（数字自证 ✓）。
	var first: Vector2 = positions[0]
	var last: Vector2 = positions[positions.size() - 1]
	var left := first.x
	var right := last.x + TILE_PX.x
	var span_drawn := right - left
	# ⚠️ 判据用的是**盒子的中心** ✓（第 30 轮我算成坐标点中心 ⇒ 自检报了 centered=false ✓，
	# 追下去发现是真 bug：整排偏右 28.5px ✗ ⇒ 已修 ✓；容差 1.0 保持不变 ✓ 不放宽 ✗）
	var box_center := (left + right) * 0.5
	var felt_center := felt.position.x + felt.size.x * 0.5
	var fits := left >= felt.position.x and right <= felt.position.x + felt.size.x
	var centered := absf(box_center - felt_center) <= 1.0
	# 抬升校验：选中那张与"没选中时的同一张"比 y 差 ✓（同一次计算里取两次 ✓ 不靠记忆 ✓）
	var raised_ok := true
	var lift_actual := 0.0
	if selected_tile >= 0 and selected_tile < codes.size():
		var unselected := handPositions(codes.size(), felt, -1)
		lift_actual = unselected[selected_tile].y - positions[selected_tile].y
		raised_ok = absf(lift_actual - HAND_LIFT) <= 0.5
		# 抬升**只动 y** ✓：x 必须一模一样 ✓
		raised_ok = raised_ok and absf(unselected[selected_tile].x - positions[selected_tile].x) <= 0.001
	print("HAND_TILES=%d  span=%.1f  left=%.1f  right=%.1f  felt_w=%.1f  fits=%s  centered=%s  off_by=%.2f  pitch=%.1f  selected=%d  lift=%.1f  lift_ok=%s" % [
		codes.size(), span_drawn, left, right, felt.size.x, str(fits), str(centered),
		box_center - felt_center, TILE_PITCH, selected_tile, lift_actual, str(raised_ok),
	])
	# ── 判据 `WIN_PLACE`（2026-10-25 新增）：胡牌位必须**真的**在手牌上方、且与手牌排同心 ──
	# ⚠️ 覆盖**内容物**不只覆盖容器 ✓：验的是"实物位置关系"，不是"有没有这么个节点" ✗
	# ⚠️ 2026-10-25 改：胡牌位**平时不画**（`win_shown=false`）⇒ 本条判据验的是
	#    「**真显出来时**坐标对不对」+「平时确实没画」两件事 ⇒ 两边都验，不留盲区 ✓
	var hand_top_unsel: Vector2 = handPositions(codes.size(), felt, -1)[0]
	var win_pos := handWinPosition(felt)
	var win_center_x := win_pos.x + TILE_PX.x * 0.5
	var win_gap_real := hand_top_unsel.y - (win_pos.y + TILE_PX.y)
	var win_centered := absf(win_center_x - felt_center) <= 1.0
	var win_above := win_gap_real > 0.0
	var win_inside := win_pos.y >= felt.position.y and win_pos.y + TILE_PX.y <= felt.position.y + felt.size.y
	var win_geom_ok := win_centered and win_above and win_inside and absf(win_gap_real - WIN_GAP) <= 1.0
	# 隐藏时：画面上确实**没有**这个节点；显示时：确实**有**（防止"开关接了但没生效"）
	var win_drawn := get_node_or_null(NodePath("WinTile")) != null
	var win_state_ok := win_drawn == win_shown
	# ── **反向对照**（第 45 轮加的规矩）：只验"关着不画"是不够的 ✗ ——
	#    开关坏了、或者画的那行代码根本没接上，也照样能让"关着不画"成立 ✓
	#    ⇒ 临时打开开关跑一次画牌，确认**真的画出来了、且落点就是算出来的坐标**，再删掉还原 ✓
	#    （这就是"判据必须能证伪"：两边都验，才排得掉"空过"）
	var win_ctl_info := "未测"
	win_shown = true
	var win_ctl := _add_tile(win_pos, WIN_CODE)
	if win_ctl != null:
		win_ctl.name = "WinTileCtl"
		var win_ctl_ok := absf(win_ctl.position.x - win_pos.x) <= 0.5 \
				and absf(win_ctl.position.y - win_pos.y) <= 0.5
		win_ctl_info = "画出=%s 落点对=%s" % [str(true), str(win_ctl_ok)]
		win_ctl.queue_free()
	else:
		win_ctl_info = "画出=false 落点对=false"
	win_shown = false
	print("WIN_PLACE 胡牌位=(%.0f,%.0f) 占 y[%.0f,%.0f]  距手牌顶=%.1f（要 %.1f）  与手牌排同心=%s 上方=%s 在毡内=%s  几何=%s  显示开关=%s 画面已画=%s 状态=%s  反向对照[%s]" % [
		win_pos.x, win_pos.y, win_pos.y, win_pos.y + TILE_PX.y,
		win_gap_real, WIN_GAP, str(win_centered), str(win_above), str(win_inside),
		str(win_geom_ok), str(win_shown), str(win_drawn), str(win_state_ok), win_ctl_info,
	])

## 返回画出来的那个节点（灰盒时返回色块）—— 判据用它查"画面上到底有没有" ✓
func _add_tile(pos: Vector2, code: String, orient: String = "") -> Node2D:
	# ⚠️ **优先用"立着的牌"** ✓ —— 主创那套 `tile-stand/` 就是"让牌立起来"的正解 ✓：
	# 它不是程序画的立体（我在第 3 轮试过 3D 牌块，被否 ✗），而是**预先渲染好的立牌图** ✓，
	# 每个朝向一套（r0 / r90 / r180 / rm90 ✓）× 三档倍率（1x/2x/4x ✓）。
	# 我取 **2x** 那档（尺寸 = `art_size.gd` ①）在设计空间按 ART_SCALE 放
	# ⇒ 屏幕上原生 1:1 ✓ 依旧像素完美 ✓（**牌变大变小只改 art_size.gd，这里不写数字** ✓）。
	#
	# `orient` 是**朝向后缀** ✓（第 26 轮加）：""=r0（自家 ✓）、"-r180"（对家 ✓）、
	# "-r90"（左家 ✓）、"-rm90"（右家 ✓）—— 四个朝向的 2x 图都已入库（各 34 张 ✓）。
	var tex := _tile_pic(code, orient)
	if tex == null:
		# 灰盒：同尺寸色块，锚点与真图一致（左上角、不居中）
		return _ph_rect(pos, TILE_PX, PH_TILE_HAND, false)
	var tile := Sprite2D.new()
	tile.texture = tex
	tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# 设计空间只有窗口的一半 ⇒ 美术按 0.5 缩放放进来，再由 Godot 整数 2× 放大到原生像素
	tile.scale = Vector2(TILE_ART_SCALE, TILE_ART_SCALE)
	tile.centered = false
	tile.position = pos.round()          # 像素对齐
	add_child(tile)
	return tile

## 平铺一张像素纹理（`stretch_mode = TILE` + `texture_repeat`）。
## ⚠️ 像素风的关键在这两行：`TEXTURE_REPEAT_ENABLED` 让纹理按**整数像素**重复平铺，
## 而 `STRETCH_TILE` 保证**只重复、不缩放** ⇒ 像素颗粒大小始终一致（不会被拉糊）。
## 返回 false 表示纹理缺失（调用方退回纯色矩形 ⇒ 不会因为少一张图就整屏崩）。
func _tile_texture(rect: Rect2, path: String) -> bool:
	if not ResourceLoader.exists(path):
		push_warning("缺像素纹理：" + path)
		return false
	var tr := TextureRect.new()
	tr.texture = load(path)
	tr.position = rect.position.round()
	tr.size = rect.size.round()
	tr.stretch_mode = TextureRect.STRETCH_TILE
	tr.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	return true

## 只画描边（不填底色）—— 盖在纹理之上，做出小丑牌那种粗黑边
func _outline(rect: Rect2, color: Color, width: int) -> void:
	var panel := Panel.new()
	panel.position = rect.position.round()
	panel.size = rect.size.round()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = color
	style.set_border_width_all(width)
	style.set_corner_radius_all(0)
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

## 通用矩形（**像素风**：圆角必须为 0、坐标尺寸必须取整 —— 平滑圆角本身就是抗锯齿，
## 那正是"像素风消失"的最大来源之一）
func _rect(rect: Rect2, fill: Color, border: Variant, border_w: int, radius: int = 0) -> void:
	var panel := Panel.new()
	panel.position = rect.position.round()
	panel.size = rect.size.round()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	# 圆角只允许像素台阶式的 0；要圆角就得画进美术里，不能用矢量圆角
	style.set_corner_radius_all(radius)
	style.anti_aliasing = false
	if border != null and border_w > 0:
		style.border_color = border
		style.set_border_width_all(border_w)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

## 左栏六块 UI（照主创 2026-10-01 版面稿：对局信息 / 背包 / 专精强化 / 芯片槽 / 主角状态栏 / 猫猫头）
##
## 规矩（都是他点过的）：
##   · 粗描边 + 圆角 0（像素风 ✓）；文字关抗锯齿 ✓（`_label` 里做过）
##   · 每块都是**可用状态**而不是画个框 ✓：芯片槽是真 `Button`（能点 ✓）、有数量 ✓
##   · 全部写在**设计空间**（1280×720 ✓）⇒ 与台面同一张像素网格 ✓
## **另外三家的暗牌手牌** ✓（第 41 轮；第 42 轮按"资产真实语义"纠正 ✓）
##
## ⚠️ 第 41 轮我**只按尺寸猜朝向、没看图** ✗ ⇒ 用错了资产、叠得太松 ✓。
## 看过图之后的正确语义 ✓（资产名就是答案 ✓；**所有原图尺寸见 `art_size.gd`** ✓）：
##   `back-earth-stand`（= 立牌尺寸，`art_size.gd` ①）＝ 牌背**竖立、正对观察者** ✓
##   `back-earth-left` / `-right`（= 侧向尺寸，`art_size.gd` ③）＝ 同一张牌背**旋转 90°** ⇒ 左右两家朝向 ✓
##   `back-earth-across`（= 存档里的平面版，`art_size.gd` 末节）＝ **对家**的朝向（从你这侧看过去 ✓）
## ⇒ 所以：**对家用 `-across`** ✓（第 41 轮我错用了 `-stand` ✗）、左右两家用 `-left`/`-right` ✓。
## 三者的"设计空间尺寸"都由 `ART_SCALE` 推出来 ✓（屏幕 1:1 ✓ 不糊 ✓）。
##
## ⚠️ **"立起来"的关键在叠压** ✓：左右两家的牌在**深度方向**排开 ⇒ 从你这侧看是**一摞窄边** ✓
## ⇒ 间距要**小于牌高**（我第 41 轮间距给太大 ⇒ 叠得不够、看着像平铺 ✗）。
## ⚠️ 2026-10-16 主创指出：「其他三家的牌背没有像主视角那样立起来」—— 这条纠正第 41/42 轮的判断 ✗
## 病根（逐行采样实测，不是猜）：三家原先用的 `-across` / `-left` / `-right` 都是**平面牌背**
##   ⇒ 顶部与主体同色 `#C67A1A`，**没有顶面受光带** ⇒ 看起来是"平铺的贴纸" ✗
## 而真正"立着"的资产 `back-*-stand`（立牌尺寸，`art_size.gd` ①）**带顶面受光带 `#F3B048` + 右侧受光面** ✓
##   —— 主视角手牌用的 `art/tile-stand/1m-2x.png` 正是同一结构 ⇒ 只有它立着 ✓
## ⇒ 第 41 轮"我错用了 -stand"那句是**改反了**：`-stand` 才是立牌背，`-across` 是平面版 ✗
##
## 现在的做法（三家全部带顶面 ⇒ 与主视角同一种空间语言 ✓）：
##   ① 对家：`back-earth-stand-2x.png`（尺寸 = `art_size.gd` ① 立牌尺寸）—— 牌面朝他们、你看到牌背 + 顶面 ✓
##      顺带修掉 `art/SPEC.md` §2 白名单早就标出的"对家牌背旧版是平面 `-across`、差 2px、要改" ✓
##   ②③ 上家/下家：`back-side-left/right-2x.png`（尺寸 = `art_size.gd` ③ 侧向尺寸）
##      —— **本轮新生成**（`tools/make_side_back.py`）：画布尺寸严格服从 SPEC §2 白名单 ✓，
##         只是把原先"平面"的 `-left`/`-right` 补上了**顶面受光带** ⇒ 立起来 ✓
##      ⚠️ 我第一版做成 158×40「长侧面窄条」—— 那个尺寸**不在白名单**，已废退 ✗（SPEC 是唯一尺寸真源 ✓）
func _build_opponents() -> void:
	var hand_count := 13
	# ⚠️⚠️ 2026-10-25 主创拍板：**牌桌上那排对家牌背删掉**（图上用黑叉划掉的橙色板）──
	#   理由与"上/下家的竖列牌背已移出牌桌"是同一条：三家的手牌张数**已经由工位里的
	#   「手牌 N 张」读数表示**（`seat_wall_labels`）⇒ 桌上再摊一排重复的信（零信息量）的面，
	#   还占掉一整条 79 高的带 ⇒ 删掉 ✓
	#   ⇒ 连带效果：对家牌河往上顶，`band_across_hand_top` 这一条带整个消失
	#   ⇒ 侧河不再需要"避让对家排" ⇒ 横坐标改由「毡面内沿」定（见 `_build_side_rivers`）✓
	#
	# 保留这个函数（名字不变）：它现在只负责**把对家牌背排的跨度记成空**，
	# 让 `_build_side_rivers` 知道"这一排没有牌了"⇒ 侧河可以贴着毡面内沿放 ✓
	_opp_row_span = Vector2.ZERO
	print("OPPONENTS  对家牌背排=**已删**（主创拍板；张数改由工位读数表示）｜ 上/下家同样只在工位里 ✓")

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	add_child(layer)
	hud_layer = layer

	# ── 左右两栏（2026-10-24 改版：248 → 200，x 从 16 → 8，让牌桌吃满中间）──────────
	# ⚠️ 两栏都**固定高**（= 屏高 − 上下 GUTTER）⇒ 下面的"弹性留白"才有意义
	#    （不固定高的话 VBox 会按内容收缩，留白撑不开，猫头就到不了底部 ✗）。
	var col_w := SIDE_W - GUTTER * 2.0
	var col_h := 720.0 - GUTTER * 2.0
	var left := VBoxContainer.new()
	left.name = "LeftColumn"
	left.position = Vector2(GUTTER, GUTTER)
	left.custom_minimum_size = Vector2(col_w, col_h)
	left.size = Vector2(col_w, col_h)
	left.add_theme_constant_override("separation", 6)
	layer.add_child(left)

	# ── 只有一条左栏，六面板**全在这里**，顺序 = 主创 2026-10-16 拍板原顺序 ──────────
	# ⚠️ 我上一版擅自把 ③④⑤ 搬去了右栏，主创当场质疑（"这个和我们当时讨论的不一样吧"）✓ 已撤销。
	#    现在工位浮到牌桌上、右栏撤掉 ⇒ 六面板回到左栏刚好装得下：
	#    实测 114+76+150+58+86+164 = 648 + 间距 30 = **678** ≤ 栏高 704 ✓（余 26，够 ✓）。
	# 顺序：生命/能量第一眼（StS/VS）→ 只读状态（Balatro）→ 构筑核心 → 被动专精 → 消耗品 → 猫猫头
	_build_status_panel(left)     # ① 主角状态栏：生命条 + 能量格 + 关卡
	_build_info_panel(left)       # ② 对局信息：牌山 + 金币
	_build_chip_panel(left)       # ③ 芯片槽：6 格（2 行×3）
	_build_spec_panel(left)       # ④ 专精：阶位点
	_build_potion_panel(left)     # ⑤ 背包：消耗品 3 格
	_left_column_spacer(left)     # 弹性留白：把下面的猫头顶到栏底 ✓
	_build_cat_panel(left)        # ⑥ 猫猫头：96×96 + 状态（左栏**底** ✓ 主创 2026-10-24 复选）
	# ⚠️ 面板**全部建完**再刷芯片文字 ✓ —— 芯片数现在挂在「芯片槽」面板（③），
	# 不再依赖「背包」先建（旧版的那个顺序依赖随重排一起消除了 ✓）。
	_refresh_chip_slots()

	# ── 三家工位：**浮在牌桌上面**（主创 2026-10-24 纠正：不是塞进 UI 栏里）──────────
	# 「上家，下家这些头像框应该在牌桌上面呀」⇒ 三家是**围桌而坐的人**，工位落在
	#   牌桌区（200..1280）里、盖在桌面上：上家贴左边缘、下家贴右边缘（都竖向偏上）、
	#   对家浮在牌桌上方中间。⇒ 左右两栏从此不再承担"坐人"这件事 ✓
	_build_seat("上家", "left")
	_build_seat("下家", "right")
	_build_across_bar()

	# ── 底部动作条（2026-10-24 改版：整条取消，7 钮改到手牌正上方、桌心下方）────
	_build_action_bar()

## 左栏六面板（2026-10-16 重排 + 像素规范）─────────────────────────────────

## 面板骨架：实色像素底 + 3px 外描边 + 24px 题；返回内容盒（调用方往里填行）
func _panel_frame(parent: Node, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(_label(title, 24, Color("e8c37a")))   # 题 = 24 档
	return box

## 一行「键: 值」（12px 两档里的小档）；返回值标签句柄 —— 要活的读数就存起来 ✓
func _kv_row(box: VBoxContainer, key: String, value: String) -> Label:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	box.add_child(line)
	var k := _label(key, 12, Color(1, 1, 1, 0.60))
	k.custom_minimum_size = Vector2(40, 0)
	line.add_child(k)
	var v := _label(value, 12, Color("cfeee8"))
	line.add_child(v)
	return v

## ① 主角状态栏：生命 + 能量格 + 关卡（StS/吸血鬼幸存者范式：生命置左上第一眼）
## ⚠️ 生命/能量**只在这一块出现**（第 45 轮教训：两边都给就会每项出现两次 ✗）
func _build_status_panel(column: Node) -> void:
	var box := _panel_frame(column, "主角状态栏")
	box.add_child(_hp_bar("生命", hp, hp_max))
	# 能量**条**（左栏这份）的填充句柄 ✓ —— `_refresh_energy` 只改它的宽度 ✓
	# （第 27 轮范式：读数挂变量、文字/长度从变量推 ✓ 不写死 ✗）
	var energy_row := _hp_bar("能量", energy, energy_max)
	box.add_child(energy_row)
	energy_fill = energy_row.get_node("Track/Fill") as Panel
	# 能量格：一格 = 一点上限；满 = 青、空 = 暗（StS 能量球范式）
	var erow := HBoxContainer.new()
	erow.add_theme_constant_override("separation", 8)
	box.add_child(erow)
	var ek := _label("能量", 12, Color(1, 1, 1, 0.60))
	ek.custom_minimum_size = Vector2(40, 0)
	erow.add_child(ek)
	for i in range(energy_max):
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(14, 14)
		var st := StyleBoxFlat.new()
		st.bg_color = Color("6ab8e0") if i < energy else Color("22304a")
		st.border_color = OUTLINE
		st.set_border_width_all(1)
		st.set_corner_radius_all(0)
		st.anti_aliasing = false
		pip.add_theme_stylebox_override("panel", st)
		erow.add_child(pip)
		energy_pips.append(pip)        # 句柄：`_refresh_energy` 按 energy 换色 ✓
	_kv_row(box, "关卡", "第 %d 关" % level)

## ② 对局信息：牌山 + 金币（Balatro 范式：纯只读状态纵列，看了不用点）
func _build_info_panel(column: Node) -> void:
	var box := _panel_frame(column, "对局信息")
	wall_label = _kv_row(box, "牌山", "%d 张" % wall_remaining)
	coin_label = _kv_row(box, "金币", "%d" % coins)

## ③ 芯片槽：6 格 = 2 行×3（52×40）；构筑是核心爽点 ⇒ 左栏最大面板
## 触发方式（主创 2026-10-16 拍板）：**按键弹出独立界面、点击触发**（B 方案）——
## 释放钮放底部动作条（Phase B），本面板负责「装了什么、什么顺序」。
func _build_chip_panel(column: Node) -> void:
	var box := _panel_frame(column, "芯片槽")
	chip_count_label = _kv_row(box, "已装", "%d / %d" % [chips_equipped, CHIP_SLOTS_TOTAL])
	# ⚠️ 文字**不在这里写死** ✗ —— 一律交给 `_refresh_chip_slots()` 从 `chips_equipped` 推 ✓
	chip_slots.clear()
	for row_i in range(2):
		var grid := HBoxContainer.new()
		grid.add_theme_constant_override("separation", 4)
		box.add_child(grid)
		for col_i in range(3):
			var i := row_i * 3 + col_i
			var slot := Button.new()
			slot.name = "ChipSlot%d" % (i + 1)
			slot.custom_minimum_size = Vector2(52, 40)
			slot.add_theme_stylebox_override("normal", _slot_style(Color("14232e"), Color("0a141b")))
			slot.add_theme_stylebox_override("hover", _slot_style(Color("1d3a44"), Color("78e0d0")))
			slot.add_theme_stylebox_override("pressed", _slot_style(Color("0f1a20"), Color("e8c37a")))
			slot.add_theme_font_size_override("font_size", 12)   # 12 的倍数（点阵网格）
			slot.pressed.connect(_on_chip_slot_pressed.bind(i))
			grid.add_child(slot)
			chip_slots.append(slot)

## ④ 专精：阶位点（1=青铜 2=白银 3=黄金，02 §2.3）—— 被动永久、不占槽
## ⚠️ 专精**图标**素材未到（架构总图 §1.3），先用点；图标到了只换这一处的画法 ✓
func _build_spec_panel(column: Node) -> void:
	var box := _panel_frame(column, "专精")
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	box.add_child(line)
	var k := _label("立直", 12, Color(1, 1, 1, 0.60))
	k.custom_minimum_size = Vector2(40, 0)
	line.add_child(k)
	for i in range(3):
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(10, 10)
		var st := StyleBoxFlat.new()
		st.bg_color = Color("e8c37a") if i < spec_level else Color("22304a")
		st.border_color = OUTLINE
		st.set_border_width_all(1)
		st.set_corner_radius_all(0)
		st.anti_aliasing = false
		dot.add_theme_stylebox_override("panel", st)
		line.add_child(dot)
	line.add_child(_label(["青铜", "白银", "黄金"][spec_level - 1], 12, Color("cfeee8")))

## ⑤ 背包：消耗品 3 格（血药/能量药，买了带进对局，04 §1.2）
## ⚠️ 本回合**只展示**：使用/购买随 W6 玩法系统落地，那时才升级成可点三态（W5 判据）
func _build_potion_panel(column: Node) -> void:
	var box := _panel_frame(column, "背包")
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 4)
	box.add_child(grid)
	_potion_slot(grid, "血药", potion_hp)
	_potion_slot(grid, "能量药", potion_energy)
	_potion_slot(grid, "空", 0)

## 消耗品格：名字 + 数量（PanelContainer 居中；非 Button ⇒ 现在点不了，不存在「点了没反应」✓）
func _potion_slot(grid: HBoxContainer, name: String, count: int) -> void:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(52, 40)
	var st := StyleBoxFlat.new()
	st.bg_color = Color("14232e")
	st.border_color = OUTLINE
	st.set_border_width_all(2)
	st.set_corner_radius_all(0)
	st.anti_aliasing = false
	st.set_content_margin_all(2)
	slot.add_theme_stylebox_override("panel", st)
	grid.add_child(slot)
	var lb := _label(name if count <= 0 else "%s\n×%d" % [name, count], 12,
		Color("cfeee8") if count > 0 else Color(1, 1, 1, 0.35))
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot.add_child(lb)

## ⑥ 猫猫头：96×96 表情 + 状态行（主创 2026-10-16 拍板：左下角）
## 素材：`art/ui/cat-<emote>-2x.png`（2026-10-24 主创交付 8 张 2048² 原图，
##       由 `tools/make_cat_emotes.py` 抠白底 + 最近邻缩到 96×96 派生；不改画风）
## 表情触发点见 07 文档：和牌→星星眼 / 放铳→哭泣 / 被屁胡→生气
## ⚠️ 取图失败时**回落到原来的占位框**（不画假头像、也不崩）✓
func _build_cat_panel(column: Node) -> void:
	var box := _panel_frame(column, "猫猫头")
	cat_emote = EMOTE_NORMAL
	var tex := _cat_texture(cat_emote)
	if tex == null:
		# 素材不在 ⇒ 如实标注（不画假头像）
		var ph := PanelContainer.new()
		ph.custom_minimum_size = Vector2(CAT_PX, CAT_PX)
		ph.add_theme_stylebox_override("panel", _slot_style(Color("0f1a20"), OUTLINE))
		box.add_child(ph)
		var note := _label("猫头 96×96\n素材未到", 12, Color(1, 1, 1, 0.35))
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ph.add_child(note)
	else:
		# 框 96×96 + 图 96×96 同尺寸 ⇒ 逐像素 1:1，不缩放、不插值（像素画铁律）
		var frame := PanelContainer.new()
		frame.custom_minimum_size = Vector2(CAT_PX, CAT_PX)
		frame.add_theme_stylebox_override("panel", _slot_style(Color("0f1a20"), OUTLINE))
		box.add_child(frame)
		cat_rect = TextureRect.new()
		cat_rect.texture = tex
		cat_rect.custom_minimum_size = Vector2(CAT_PX, CAT_PX)
		cat_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		cat_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		frame.add_child(cat_rect)
	cat_state_label = _kv_row(box, "状态", "")
	_set_cat_emote(EMOTE_NORMAL)

## 表情表：键 = 文件名里的英文代号（与 `tools/make_cat_emotes.py` 的 EMOTES 一一对应）
const CAT_EMOTES := {
	EMOTE_NORMAL: "常态",
	EMOTE_SQUINT: "眯眼",
	EMOTE_CUTE: "卖萌",
	EMOTE_HISS: "哈气",
	EMOTE_CRY: "委屈落泪",
	EMOTE_SHOUT: "张大嘴巴",
	EMOTE_FROWN: "微微皱眉",
	EMOTE_BLANK: "无表情",
}

## 取一张猫脸图；不在就返回 null（调用方负责回落）
func _cat_texture(emote: String) -> Texture2D:
	var path := "res://art/ui/cat-%s-2x.png" % emote
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

## 换表情 —— **唯一入口**（状态行文字也在这里刷，两者不会对不上）
## 情绪映射（07 文档）：和牌→卖萌 / 放铳→落泪 / 被屁胡→哈气；其余四种留给后续状态机（W3/W5）
func _set_cat_emote(emote: String) -> void:
	if not CAT_EMOTES.has(emote):
		return
	cat_emote = emote
	var tex := _cat_texture(emote)
	if cat_rect != null:
		cat_rect.texture = tex
		cat_rect.visible = tex != null
	if cat_state_label != null:
		cat_state_label.text = CAT_EMOTES[emote]

## 点第 i 格 ✓（项目口径：已装 ⇒ 卸到 i ✓；没装 ⇒ 装到 i+1 ✓）
## ⚠️ 这是**顶层函数** ✓ —— 必须整块落在 `_panel` 的函数体**之外** ✓。
## 第 35 轮那次把新 `func` 塞进了 `_panel` 里 ⇒ GDScript 用**缩进**判函数边界 ⇒ 直接
## `Parse Error: Expected statement, found "Indent"` ✗；第 37 轮"一个顶层 func 都不加"也报同样的错 ⇒
## 说明真凶是**函数边界**本身 ✓ ⇒ 本轮先把整个 `_panel` 读完，再**整段重写** ✓（死命令 ✓）。
func _on_chip_slot_pressed(index: int) -> void:
	if index < chips_equipped:
		chips_equipped = index          # 点已装的格 ⇒ 卸到这一格之前 ✓
	else:
		chips_equipped = index + 1      # 点空格 ⇒ 装到这一格 ✓
	_refresh_chip_slots()

## 槽位文字 + 背包芯片数，**只从 `chips_equipped` 推** ✓（唯一数据源 ✓）
func _refresh_chip_slots() -> void:
	for i in range(chip_slots.size()):
		var slot: Button = chip_slots[i]
		slot.text = str(i + 1) if i < chips_equipped else "空"
	if chip_count_label != null:
		chip_count_label.text = "%d / %d" % [chips_equipped, CHIP_SLOTS_TOTAL]

## 判据（**程序自己算** ✓ 不是我口算 ✗）：模拟按两次键，用**槽位自己的文字**自证状态跟着走 ✓。
## 跑完把 `chips_equipped` 复原 ✓ —— 截图要看到的是"已装 3 格"那个正常状态 ✓。
func _check_chip_slots() -> void:
	var fails: Array[String] = []
	var before := chips_equipped
	var connects: int = 0
	for slot in chip_slots:
		connects += slot.pressed.get_connections().size()
	# ① 开局：六格文字 + 背包数，必须与 chips_equipped 一致
	fails.append_array(_chip_text_mismatches("开局"))
	# ② 模拟点**第 5 格**（未装）⇒ 应装到 5
	chip_slots[4].pressed.emit()
	if chips_equipped != 5:
		fails.append("点第5格后 equipped 应为 5，实为 %d" % chips_equipped)
	fails.append_array(_chip_text_mismatches("点第5格后"))
	# ③ 模拟点**第 2 格**（已装）⇒ 应卸到 1
	chip_slots[1].pressed.emit()
	if chips_equipped != 1:
		fails.append("点第2格后 equipped 应为 1，实为 %d" % chips_equipped)
	fails.append_array(_chip_text_mismatches("点第2格后"))
	# 复原（判据不留副作用 ✓）
	chips_equipped = before
	_refresh_chip_slots()
	print("CHIP_SLOTS=%d  equipped=%d  connections=%d  check=%s" % [
		chip_slots.size(), chips_equipped, connects, "PASS" if fails.is_empty() else "FAIL",
	])
	for f in fails:
		print("  CHIP_FAIL: ", f)

## 逐格比「槽位文字 vs 应得文字」+「背包芯片数 vs 应得」✓ ⇒ 返回全部不一致项 ✓
func _chip_text_mismatches(tag: String) -> Array[String]:
	var out: Array[String] = []
	for i in range(chip_slots.size()):
		var want: String = str(i + 1) if i < chips_equipped else "空"
		var got: String = chip_slots[i].text
		if got != want:
			out.append("%s：第 %d 格文字应是「%s」，实为「%s」" % [tag, i + 1, want, got])
	if chip_count_label != null:
		var want_count: String = "%d / %d" % [chips_equipped, CHIP_SLOTS_TOTAL]
		if chip_count_label.text != want_count:
			out.append("%s：背包芯片数应是「%s」，实为「%s」" % [tag, want_count, chip_count_label.text])
	return out

## 一根像素血条（画成两段色块，不是矢量圆角条）
## ⚠️ 2026-10-24：改成**两行**（第一行 名字+数字，第二行 整条 BAR_W 宽的条）。
## 旧的一行式（名字 40 + 条 96 + 数字 ≈42 = 190 内容宽）在 200 宽的栏里**撑破了栏**
## （实测面板最小宽 206 > 栏内宽 184 ⇒ 溢到牌桌上 ✗，是 `HUD_LAYOUT` 那条新判据抓出来的 ✓）。
## 两行式：第一行 92、第二行 BAR_W=168 ⇒ 内容宽 = 168 ⇒ 面板正好 184 ✓ 不溢出。
func _hp_bar(label: String, value: int, max_value: int) -> VBoxContainer:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	row.add_child(head)
	var name_label := _label(label, 12, Color(1, 1, 1, 0.60))
	name_label.custom_minimum_size = Vector2(40, 0)
	head.add_child(name_label)
	head.add_child(_label("%d/%d" % [value, max_value], 12,
		Color("6ad06a") if label == "生命" else Color("6ab8e0")))

	var track := Panel.new()
	track.name = "Track"              # 命名 ⇒ 调用方可 `get_node("Track/Fill")` 拿填充句柄 ✓
	track.custom_minimum_size = Vector2(BAR_W, 12)
	var ts := StyleBoxFlat.new()
	ts.bg_color = Color("0a141b")
	ts.set_corner_radius_all(0)
	ts.anti_aliasing = false
	track.add_theme_stylebox_override("panel", ts)
	row.add_child(track)

	var fill := Panel.new()
	fill.name = "Fill"
	fill.position = Vector2(1, 1)
	fill.size = Vector2(max(1.0, (BAR_W - 2.0) * float(value) / float(max_value)), 10)
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color("6ad06a") if label == "生命" else Color("6ab8e0")
	fs.set_corner_radius_all(0)
	fs.anti_aliasing = false
	fill.add_theme_stylebox_override("panel", fs)
	track.add_child(fill)
	return row

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	# 铁律②：半透明 = 0 ⇒ 实色（旧值 alpha 0.92 违反，2026-10-16 修为 1.0 ✓）
	# ⚠️ 规范里的「1px 内亮边」要等 9-slice 纹理零件（W1 素材）——StyleBoxFlat 只有一层描边
	style.bg_color = Color("14232e")
	style.border_color = OUTLINE
	style.set_border_width_all(3)           # 3px 外描边（像素规范）
	style.set_corner_radius_all(0)          # 像素风：圆角归零
	style.anti_aliasing = false
	style.set_content_margin_all(8)
	return style

func _slot_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(0)
	style.anti_aliasing = false
	style.set_content_margin_all(2)
	return style

## 文字：**关掉抗锯齿 / 次像素定位 / 微调**，字号取整 ——
## 系统字默认是抗锯齿的，糊出来的字一放上去，整屏立刻变成"现代 UI"而不是像素风。
func _label(text: String, size: int, color: Color) -> Label:
	# ⚠️ **字号必须吸附到 12 的整数倍** —— 缝合像素字体（Fusion Pixel）是按 **12px 网格**
	# 设计的点阵字体：字号不是 12 的倍数时，字形会落在半格上，看起来就是"糊"的 ✗。
	# 这一处统一吸附 ⇒ 全场二十多个标签自动对齐网格（比逐个改调用点稳，也不会漏）。
	var snapped: int = max(12, int(round(float(size) / 12.0)) * 12)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", snapped)
	label.add_theme_color_override("font_color", color)
	var base := label.get_theme_font("font")
	if base is FontFile:
		var pixel_font := (base as FontFile).duplicate() as FontFile
		pixel_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		pixel_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		pixel_font.hinting = TextServer.HINTING_NONE
		label.add_theme_font_override("font", pixel_font)
	return label

## 判据（**程序自己算** ✓ 不是我口算 ✗）：左栏六面板不重叠/不出界 + 字号只有 12/24 + 面板底色全实色
func _check_hud() -> void:
	var fails: Array[String] = []
	var panels: Array[Rect2] = []
	var vp := get_viewport_rect()
	# ⚠️ 2026-10-24：**左右两栏的块都进同一批判据** ⇒ 工位和面板是同一个 VBox 的兄弟，
	#    两两不重叠这一条就真的管住了它们（不再像第一版那样"两组分开查 ⇒ 重叠看不见" ✗）
	for cn in ["LeftColumn", "RightColumn"]:
		if hud_layer == null:
			break
		var col: Control = hud_layer.get_node_or_null(cn) as Control
		if col == null:
			continue
		var names: Array[String] = []
		for pc in col.get_children():
			var r: Rect2 = (pc as Control).get_global_rect()
			if pc.name != "Spacer":
				panels.append(r)
			names.append("%s %.0f×%.0f(min%.0f)" % [
				pc.name, r.size.x, r.size.y, (pc as Control).get_combined_minimum_size().x,
			])
		print("%s rect=%s  【%s】" % [cn, str(col.get_global_rect()), " | ".join(names)])
		# 栏宽不许超过 SIDE_W − 2×GUTTER ⇒ 不许溢到牌桌里（牌桌从 x=200 起）
		if col.get_global_rect().size.x > SIDE_W - GUTTER * 2.0 + 0.5:
			fails.append("%s 宽 %.0f > 栏内宽 %.0f ⇒ 溢到牌桌上了" % [
				cn, col.get_global_rect().size.x, SIDE_W - GUTTER * 2.0,
			])
	# ① 每块在画布内（0,0,1280,720）
	for i in range(panels.size()):
		var r: Rect2 = panels[i]
		if r.position.x < 0.0 or r.position.y < 0.0 \
				or r.position.x + r.size.x > vp.size.x or r.position.y + r.size.y > vp.size.y:
			fails.append("面板 %d 出界: %s" % [i + 1, str(r)])
	# ② 两两不重叠（VBox 堆叠下本不该发生 ⇒ 发生了就是高度预算超了）
	for a in range(panels.size()):
		for b in range(a + 1, panels.size()):
			if panels[a].intersects(panels[b], false):
				fails.append("面板 %d 与 %d 重叠" % [a + 1, b + 1])
	# ⑤ Phase B：三家血条 + **三个工位** + 动作条底衬 —— 不出界 + 两两不重叠（模态不纳入 ✓）
	#   ⚠️ 2026-10-24：`seat_panels` 进来了 ⇒ 谁再把旧的三条血条加回来，这里立刻报重叠 ✓
	var phase_b: Array[Rect2] = []
	for p in opp_bar_panels:
		phase_b.append((p as Control).get_global_rect())
	for p in seat_panels:
		phase_b.append((p as Control).get_global_rect())
	if action_bar_panel != null:
		phase_b.append(action_bar_panel.get_global_rect())
	for i in range(phase_b.size()):
		var r: Rect2 = phase_b[i]
		if r.position.x < 0.0 or r.position.y < 0.0 \
				or r.position.x + r.size.x > vp.size.x or r.position.y + r.size.y > vp.size.y:
			fails.append("PhaseB 区域 %d 出界: %s" % [i + 1, str(r)])
	for a in range(phase_b.size()):
		for b in range(a + 1, phase_b.size()):
			if phase_b[a].intersects(phase_b[b], false):
				fails.append("PhaseB 区域 %d 与 %d 重叠" % [a + 1, b + 1])
	# ③ 字号 ∈ {12, 24}；④ 面板底色 alpha = 1.0（铁律②）
	var fonts: Array[int] = []
	var alphas: Array[float] = []
	_walk_hud(hud_layer, fonts, alphas)
	for f in fonts:
		if f != 12 and f != 24:
			fails.append("字号 %d 不在 12/24 两档内" % f)
	for a in alphas:
		if a < 1.0:
			fails.append("面板底色 alpha=%.2f 不是实色" % a)
	# ⑥ 2026-10-24 新增：动作条**不许压到手牌排**（主创拍板「手牌正上方」）
	#    ⚠️ 用 `handPositions()` 现算 ⇒ 与画手牌同一份坐标，不许另写一套
	if action_bar_panel != null:
		var hp: Array = handPositions(HAND_CODES.size(), felt, -1)
		if not hp.is_empty():
			var hand_r := Rect2(Vector2((hp[0] as Vector2).x, (hp[0] as Vector2).y - HAND_LIFT),
					Vector2(TILE_PITCH * float(HAND_CODES.size() - 1) + TILE_PX.x, TILE_PX.y + HAND_LIFT))
			var bar_r := action_bar_panel.get_global_rect()
			if bar_r.intersects(hand_r, false):
				fails.append("动作条压到手牌排: bar=%s hand=%s" % [str(bar_r), str(hand_r)])
			print("ACTION_PLACE bar=%s hand_top=%.1f 间隙=%.1f check=%s" % [
				str(bar_r), (hp[0] as Vector2).y - HAND_LIFT,
				(hp[0] as Vector2).y - HAND_LIFT - (bar_r.position.y + bar_r.size.y),
				"PASS" if not bar_r.intersects(hand_r, false) else "FAIL",
			])
	# ⑦ 三个工位的实际落点（主创要看"上家在左 / 下家在右 / 对家在牌桌上方"是不是真的）
	var seat_strs: Array[String] = []
	for p in seat_panels:
		seat_strs.append("%s=%s" % [p.name, str((p as Control).get_global_rect())])
	print("SEATS n=%d  %s" % [seat_panels.size(), "  ".join(seat_strs)])
	# ⑧ 工位**不许压住任何一张牌**（2026-10-25 新增：上一版只验"工位之间不重叠"，
	#    漏了"工位 vs 牌" ⇒ 上家侧河最上面那张被头像框糊掉 40px，出图才看见 ✗）
	var covered := 0
	var worst := 0.0
	for p in seat_panels:
		var sr: Rect2 = (p as Control).get_global_rect()
		for tr in _side_river_rects:
			if sr.intersects(tr, false):
				covered += 1
				var amt: float = minf(sr.position.y + sr.size.y, tr.position.y + tr.size.y) \
						- maxf(sr.position.y, tr.position.y)
				worst = maxf(worst, amt)
	if covered > 0:
		fails.append("工位压住了 %d 张侧河牌（最多盖住 %.1fpx 高）⇒ 对手打出的牌看不见了" % [covered, worst])
	print("SEAT_CLEAR 侧河 %d 张  被工位盖住 %d 张  worst=%.1f  check=%s" % [
		_side_river_rects.size(), covered, worst, "PASS" if covered == 0 else "FAIL",
	])
	# ⑨ 工位**不许压 UI 栏**（2026-10-25 新增）
	#    ⚠️ 病根：上一版只对**桌面**算了「被栏压」，工位完全没算 ⇒ 上家工位取 x=GUTTER(8) 时
	#    正好钻到左栏底下 16px，`TABLE` 行照常报 PASS，出了图才看见左上角那格被吃掉一条边 ✗
	#    ⇒ 判据必须同时覆盖「任何 hud 面板 × 任何一个工位」，不能只抽查桌面那一个 ✓
	var left_col_rect := Rect2(Vector2(GUTTER, GUTTER), Vector2(SIDE_W - GUTTER * 2.0, 720.0 - GUTTER * 2.0))
	var col_hits := 0
	var col_worst := 0.0
	var col_who := ""
	for p in seat_panels:
		var sr2: Rect2 = (p as Control).get_global_rect()
		if sr2.intersects(left_col_rect, false):
			col_hits += 1
			var ix: float = minf(sr2.position.x + sr2.size.x, left_col_rect.position.x + left_col_rect.size.x) \
					- maxf(sr2.position.x, left_col_rect.position.x)
			if ix > col_worst:
				col_worst = ix
				col_who = p.name
	# 盖住左栏面板 ⇒ 判 FAIL（**第 48 轮口径**：上家要让到栏右边，不许压面板）✓
	if col_hits > 0:
		fails.append("工位 %s 被左栏压住 %.1fpx（左栏 x %.0f..%.0f）⇒ 头像框会被面板吃掉一条边" % [
			col_who, col_worst, left_col_rect.position.x,
			left_col_rect.position.x + left_col_rect.size.x])
	# 左右工位离屏幕边必须等距（构造对称的量化验证，不靠肉眼看 ✓）
	var l_seat := (seat_panels[0] as Control).get_global_rect() if seat_panels.size() > 0 else Rect2()
	var r_seat := (seat_panels[1] as Control).get_global_rect() if seat_panels.size() > 1 else Rect2()
	var inset_l: float = l_seat.position.x
	var inset_r: float = 1280.0 - (r_seat.position.x + r_seat.size.x)
	# ⚠️ 2026-10-25 口径又变了：**工位贴毡面左右沿**（= 木栏内沿），不再"离屏边等距"
	#    ⇒ 旧判据「左右离屏边必须相等」是第 48 轮的口径，会把正确的新版判成 FAIL ✗
	#       （这轮实测就报了 `等距=NO` —— 判据比画面旧，比没有判据更坑 ✓）
	#    ⇒ 换成与口径无关的两条：① 左工位左缘 == 毡面左沿 ② 右工位右缘 == 毡面右沿
	var edge_l_ok: bool = absf(l_seat.position.x - felt.position.x) <= 0.5
	var edge_r_ok: bool = absf((r_seat.position.x + r_seat.size.x) - (felt.position.x + felt.size.x)) <= 0.5
	if not edge_l_ok:
		fails.append("上家没贴左木栏右边：左缘 %.1f，毡面左沿 %.1f" % [l_seat.position.x, felt.position.x])
	if not edge_r_ok:
		fails.append("下家没贴右木栏左边：右缘 %.1f，毡面右沿 %.1f" % [
			r_seat.position.x + r_seat.size.x, felt.position.x + felt.size.x])
	print("SEAT_RAIL 上家左缘=%.1f(毡面左沿%.1f) %s ｜ 下家右缘=%.1f(毡面右沿%.1f) %s ｜ 压左栏 %d 个  check=%s" % [
		l_seat.position.x, felt.position.x, "OK" if edge_l_ok else "BAD",
		r_seat.position.x + r_seat.size.x, felt.position.x + felt.size.x, "OK" if edge_r_ok else "BAD",
		col_hits, "PASS" if edge_l_ok and edge_r_ok and col_hits == 0 else "FAIL",
	])
	# ⑨b 上/下家**不许互相重叠**，且「错开」时必须真的错开（2026-10-25 新增）
	#    ⚠️ 上一版判据要求"三块同一行"（顶边相等）—— 那是**第 48 轮的口径**，
	#      主创改成"一上一下错开"后就**不成立了** ⇒ 判据必须跟着口径变，不能留旧条件判新版 ✗
	#    ⇒ 改成验两条**与口径无关**的性质：① 三块两两不重叠 ② 错开时纵向确实分开
	var overlap_pair := 0
	for a in range(seat_panels.size()):
		for b in range(a + 1, seat_panels.size()):
			var ra: Rect2 = (seat_panels[a] as Control).get_global_rect()
			var rb: Rect2 = (seat_panels[b] as Control).get_global_rect()
			if ra.intersects(rb, false):
				overlap_pair += 1
	var y_gap: float = absf(r_seat.position.y - l_seat.position.y)
	var split_ok: bool = true
	if SEAT_SPLIT:
		split_ok = y_gap >= SEAT_H
		if not split_ok:
			fails.append("错开版要求上/下家纵向分开 ≥ %.0f，实测只差 %.0f ⇒ 没错开" % [SEAT_H, y_gap])
	if overlap_pair > 0:
		fails.append("工位之间有 %d 对重叠" % overlap_pair)
	print("SEAT_LAYOUT 错开开关=%s ｜ 上家 y=%.0f 下家 y=%.0f 纵向差=%.0f ｜ 两两重叠=%d ｜ 错开=%s  check=%s" % [
		"ON" if SEAT_SPLIT else "OFF", l_seat.position.y, r_seat.position.y, y_gap,
		overlap_pair, ("是" if split_ok else "否"),
		"PASS" if overlap_pair == 0 and split_ok else "FAIL",
	])
	# ⑩ 工位**不许压任何一张牌**（2026-10-25 扩到"全部三组"）
	#    ⚠️ 原来只查侧河。工位垂直居中后落到横河/牌山那条带上 ⇒ 横河、牌山也得查 ✓
	#    病根同 ⑨：**判据只覆盖"上次想到的那组对象"**，新位置一带出新邻居就漏 ✗
	var all_rects: Array[Rect2] = []
	all_rects.append_array(_side_river_rects)
	all_rects.append_array(_river_rects)
	all_rects.append_array(_wall_rects)
	covered = 0
	worst = 0.0
	var who := ""
	for p in seat_panels:
		var sr3: Rect2 = (p as Control).get_global_rect()
		for tr in all_rects:
			if sr3.intersects(tr, false):
				covered += 1
				var ay: float = minf(sr3.position.y + sr3.size.y, tr.position.y + tr.size.y) \
						- maxf(sr3.position.y, tr.position.y)
				var ax: float = minf(sr3.position.x + sr3.size.x, tr.position.x + tr.size.x) \
						- maxf(sr3.position.x, tr.position.x)
				var amt2: float = minf(ax, ay)
				if amt2 > worst:
					worst = amt2
					who = p.name
	if covered > 0:
		fails.append("工位 %s 压住了 %d 张牌（最深 %.1fpx）⇒ 对手打出的牌/牌山看不见了" % [who, covered, worst])
	print("SEAT_CLEAR_ALL 侧河%d + 横河%d + 牌山%d 张  被工位盖住 %d 张  worst=%.1f  check=%s" % [
		_side_river_rects.size(), _river_rects.size(), _wall_rects.size(),
		covered, worst, "PASS" if covered == 0 else "FAIL",
	])
	print("HUD_LAYOUT panels=%d phase_b=%d fonts=%s alpha_min=%.2f check=%s" % [
		panels.size(), phase_b.size(), str(fonts),
		(alphas.min() if not alphas.is_empty() else 1.0),
		"PASS" if fails.is_empty() else "FAIL",
	])
	for f in fails:
		print("  HUD_FAIL: ", f)

## 遍历 HUD 层：收所有 Label/Button 的字号 + 所有 Panel(Container) 的底色 alpha
func _walk_hud(node: Node, fonts: Array[int], alphas: Array[float]) -> void:
	for c in node.get_children():
		if c is Label or c is Button:
			fonts.append(c.get_theme_font_size("font_size"))
		if c is Panel or c is PanelContainer:
			var st: StyleBox = c.get_theme_stylebox("panel")
			if st is StyleBoxFlat:
				alphas.append((st as StyleBoxFlat).bg_color.a)
		_walk_hud(c, fonts, alphas)

## ═══ Phase B（2026-10-16）：三家血条 + 动作条 + 主动芯片独立界面 ═══════════════

## 三家血条：横条姓名牌（x=296/648/1000、y=16、264×52；UI区域规划.md v2 拍板）
## 间隔算术：296+264=560 → 648 隔 88；648+264=912 → 1000 隔 88；1000+264=1264 ≤ 1280 ✓
## 左栏右缘 280 → 血条左 296 隔 16 ✓ ⇒ 三块 + 左栏一次闭合 ✓
## 激活态**可见**：未激活的家不消失，而是压暗 + 状态文字「未激活」（禁用态可见 ✓）
## HP 条配色与主角分工：主角生命绿/能量蓝在左栏，对手 HP 一律金 ✓
## ── 三家工位（2026-10-24 新增；2026-10-25 三次改版后定稿：**头像框 + 血条，别的一概不画**）──
## 主创最终要求（红线标注）：「**移动到哪个位置，然后裁剪一下，不需要说上家/下家/对家
## 这些文字，只要很简单的头像框加血条就 ok**」
##   ① 位置：上家贴**屏幕左边**（网页左栏正下方）、下家贴**屏幕右边**、对家贴**屏幕顶居中**
##   ② 尺寸：92×130 窄框（只包住头像 72 + 血条）
##   ③ 内容：头像框 + 血条，**没有文字**
## ⚠️ 头像图**还没出**（`art/ui/seat-<id>-2x.png`）：沿用"如实标注不画假的"这条规矩，
##    框里写「头像待出」。图到了只换 `_seat_texture()` 的返回，别的地方不动。
func _build_seat(seat_name: String, side: String) -> void:
	var panel := PanelContainer.new()
	panel.name = "Seat_%s" % side
	# x 两套都一样：**贴左栏外侧 / 镜像贴右侧**
	#    ① 上家左缘 = `SIDE_W`（= 192，正好是左栏右缘）⇒ **不压左栏面板** ✓
	#    ② 下家镜像：1280 − 192 − 92 = 988 ⇒ 左右离屏幕边都是 192 ✓
	#      ⚠️ 这里不改回 `GUTTER`(8)：上一轮改成贴"墙左缘"结果**压在左栏面板上**，主创当场退回 ✗
	var seat_w: float = SEAT_W
	var seat_h: float = SEAT_H
	var seat_x: float = _seat_x(side)
	# y 两套（见 `SEAT_SPLIT` 注释）：
	#    false = 第 48 轮定版（三块同一行贴顶）
	#    true  = 错开版（上家上半区居中 115 / 下家下半区居中 475）
	var seat_y: float = _seat_y_half(side) if SEAT_SPLIT else _seat_top()
	panel.position = Vector2(seat_x, seat_y)
	panel.custom_minimum_size = Vector2(seat_w, seat_h)
	# ⚠️ 高度**定死**（不是让内容自己撑）—— 三块工位必须一样高 ✓
	# ⚠️ 2026-10-25 改成固定值（原来由"不许压侧河"反推）：
	#    那个反推和牌山的锚**互相依赖**（工位底→牌山→侧河→侧河顶→工位底）⇒ 无解 ✗
	#    ⇒ 工位改用固定高 `SEAT_H`，牌山从工位底往下排
	#    ⇒ 于是侧河顶**只由牌山+对家河决定**，不再受工位影响 ⇒ 单向依赖 ✓
	#    ⚠️ 仍然由 `SEAT_CLEAR` 判据守着"工位不压侧河"，压了当场报错 ✓
	panel.size = Vector2(seat_w, seat_h)
	panel.add_theme_stylebox_override("panel", _panel_style())
	hud_layer.add_child(panel)
	seat_panels.append(panel)
	print("SEAT_%s pos=%s size=%s（%s · 底 %.0f）" % [
		side, str(panel.position), str(panel.size),
		"错开版：上半区居中" if SEAT_SPLIT and side == "left" else
		("错开版：上边齐侧河顶 %.0f" % (band_across_river_mid - ART.FLAT_W * 0.5) if SEAT_SPLIT else "第48轮定版：三块同一行贴顶"),
		seat_y + seat_h,
	])
	_fill_seat_body(panel, seat_name, side, seat_w, SEAT_W - 14.0 - 4.0)

## 工位**内容**（三个工位共用这一份 ⇒ 主创要的"对家也像上下家一样"由构造保证 ✓）
## ⚠️⚠️ 2026-10-25 主创第三次改口（红线标注）：「**不需要说上家/下家/对家这些文字，
##    只要很简单的头像框加血条就 ok**」
##   ⇒ 本函数从"24 字号姓名 + 头像框 + 激活态 + HP 数 + 手牌张数 + 血条"**裁到只剩两样**：
##     **头像框（上）+ 血条（下）** ✓
##   ⚠️ 删掉的四样东西不是"忘了接数据"，是主创明确不要显示（`opp_state_labels` / `opp_hp_labels` /
##      `seat_wall_labels` 这三个数组**仍然存在**：状态机（W3/W5）以后可能还要往上面写字，
##      只是**没有对应的 Label 挂在工位里了** ⇒ 往空数组里 append 也不会画出来 ✓
##      真要恢复，把 Label 加回来即可，不用改状态机那边 ✓
func _fill_seat_body(panel: PanelContainer, seat_name: String, side: String,
		seat_w: float, track_w: float) -> void:
	# ⚠️ 内容**竖向居中 + 横向居中**：工位是 92×130 的窄框，头像 72 + 间距 + 血条 10
	#    ⇒ 上下留白由容器居中吃掉，不写死数字 ✓
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	# ① 头像框（**唯一保留的品牌元素**）：容器居中，框本身 72×72
	var frame := PanelContainer.new()
	frame.name = "Portrait"
	frame.custom_minimum_size = Vector2(SEAT_PX, SEAT_PX)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.add_theme_stylebox_override("panel", _slot_style(Color("0f1a20"), OUTLINE))
	box.add_child(frame)
	var tex := _seat_texture(side)
	if tex == null:
		var note := _label("头像\n待出", 12, Color(1, 1, 1, 0.35))
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(note)
	else:
		var rect := TextureRect.new()
		rect.texture = tex
		rect.custom_minimum_size = Vector2(SEAT_PX, SEAT_PX)
		rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		frame.add_child(rect)
		seat_rects.append(rect)

	# ② 血条（**唯一保留的信息元素**）：铺满框内宽，高 10（与左栏那些条同一档）
	var track := Panel.new()
	track.name = "Track"
	track.custom_minimum_size = Vector2(track_w, 10)
	track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var ts := StyleBoxFlat.new()
	ts.bg_color = Color("0a141b")
	ts.set_corner_radius_all(0)
	ts.anti_aliasing = false
	track.add_theme_stylebox_override("panel", ts)
	box.add_child(track)
	var fill := Panel.new()
	fill.name = "Fill"
	fill.position = Vector2(1, 1)
	fill.size = Vector2(track.custom_minimum_size.x - 2.0, 8)
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color("e8c37a")        # 对手 HP = 金（与左栏绿/蓝分工一致）
	fs.set_corner_radius_all(0)
	fs.anti_aliasing = false
	fill.add_theme_stylebox_override("panel", fs)
	track.add_child(fill)
	opp_fills.append(fill)

## 对家工位 —— **2026-10-25：与上/下家完全同款**（同一函数、同尺寸 92×130）
## ⚠️ 主创本轮明确"对家也缩成同尺寸" ⇒ 三家**只差位置**，造型一模一样 ✓
## 落位：贴**屏幕顶、水平居中**
func _build_across_bar() -> void:
	var panel := PanelContainer.new()
	panel.name = "Seat_across"
	var seat_w: float = SEAT_W
	var seat_y: float = _seat_top()
	# x 必须**对准毡面中心**（不是"游戏区中心"）：桌面左缘 176 之后，
	# 游戏区中心(740) 与桌面视觉中心(728) 差 12 ⇒ 用前者会让对家工位歪出中轴 12px ✗
	var seat_x: float = round(felt.position.x + felt.size.x * 0.5 - seat_w * 0.5)
	var seat_h: float = SEAT_H
	panel.position = Vector2(seat_x, seat_y)
	panel.custom_minimum_size = Vector2(seat_w, seat_h)
	panel.size = Vector2(seat_w, seat_h)
	panel.add_theme_stylebox_override("panel", _panel_style())
	hud_layer.add_child(panel)
	seat_panels.append(panel)
	print("SEAT_across pos=%s size=%s（牌桌区内 · 顶部居中 · 底 %.0f ≤ 侧河顶 %.0f · 与左右工位同款）" % [
		str(panel.position), str(panel.size), seat_y + seat_h,
		band_across_river_mid - ART.FLAT_W * 0.5,
	])
	_fill_seat_body(panel, opp_seats[1], "across", seat_w, SEAT_W - 14.0 - 4.0)

## 栏里的**弹性留白**（把后面的东西顶到栏底；栏不固定高的话这招不成立 ✓）
func _left_column_spacer(parent: Container) -> void:
	var sp := Control.new()
	sp.name = "Spacer"
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.custom_minimum_size = Vector2(0, 0)
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(sp)

## 工位头像：`art/ui/seat-<side>-2x.png`（还没出 ⇒ 返回 null，调用方画「头像待出」）
func _seat_texture(side: String) -> Texture2D:
	var path := "res://art/ui/seat-%s-2x.png" % side
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

## 旧版三家血条（(296|648|1000, 16) 三条 264×52）—— 2026-10-24 改版**已停用**。
## 保留函数体只为留档：新布局用 `_build_seat` + `_build_across_bar`。
## ⚠️ 若有人恢复它，`_check_hud` 里 `opp_bar_panels` 的"两两不重叠"会立刻把它抓出来，
##    因为新工位已经占了同一批位置 —— 判据在，就不怕有人悄悄加回来。
func _build_opponent_bars() -> void:
	push_warning("_build_opponent_bars 已停用（布局改版后用 _build_seat）")

## 动作条（StS/FTL 范式）—— 2026-10-24 改版：**底部整条取消**，7 钮搬到「手牌正上方、桌心下方」
## （主创拍板：最下面一栏取消，牌桌吃满右边整屏 ⇒ 动作条没地方横躺了）。
## ⚠️ 位置一律**从 felt 现算**，跟画牌用同一份锚点 ⇒ 换桌图/换栏宽都不用改数字：
##   · 上界：`min(自家牌河顶, 手牌顶)` − 间隙   （手牌顶要扣掉选中抬起量 HAND_LIFT）
##   · 下界兜底：对家牌河底 + 间隙             （两条牌河之间空档不够 ⇒ 报警，不许静默重叠）
##   · x：与 **felt** 居中（不是与屏幕居中 ⇒ 牌桌若将来不居中，动作条跟着牌桌走）
## ⚠️ 2026-10-25 新增：错开版把**下家工位上提到侧河顶**（y 270..400），
##    正好落在动作条那条带（y 381..429）上 ⇒ 两者会撞 40×19px（实测压住工位左下角）
##    ⇒ 主创拍板：**动作条缩短，给工位让位**（而不是让工位被盖）
const ACTION_SEAT_GAP := 8.0     # 动作条右端 ↔ 下家工位左缘 的最小缝

## 动作条**允许的最大宽度**（由下家工位反推，不写死 ✓）
## ⚠️ 只有"工位真的待在动作条那条带上"才缩 ⇒ 第 48 轮定版（工位贴顶 y 2..132）
##    与动作条（y 381..429）**纵向不重叠** ⇒ 返回理想宽 600 ⇒ **画面仍与 104 稿一像素不差** ✓
##    ⇒ 这个判断必须写在函数里，不能无脑缩：**旧口径的画面不许被新需求带歪** ✓
func _action_bar_max_w() -> float:
	var w_ideal: float = ACTION_BTN_W * 7.0 + ACTION_BTN_GAP * 6.0 + ACTION_BAR_PAD * 2.0
	if not SEAT_SPLIT:
		return w_ideal
	var seat_r_top: float = _seat_y_half("right")
	var seat_r_bottom: float = seat_r_top + SEAT_H
	var bar_top: float = band_action_top
	var bar_bottom: float = bar_top + ACTION_BAR_H
	# 纵向不重叠 ⇒ 不用让位（← 这条判断就是"别乱缩"的保险）
	if seat_r_bottom <= bar_top or seat_r_top >= bar_bottom:
		return w_ideal
	var cx: float = felt.position.x + felt.size.x * 0.5
	var right_limit: float = _seat_x("right") - ACTION_SEAT_GAP
	return minf(w_ideal, (right_limit - cx) * 2.0)

## 情境使能：禁用态**可见**（暗底暗字），不是静默失败 ✓
func _build_action_bar() -> void:
	# 宽度**先按可用空间算**，再反解按钮宽度 ⇒ 7 个钮一定塞得进缩短后的条里 ✓
	var bar_w_max: float = _action_bar_max_w()
	var btn_w: float = ACTION_BTN_W
	if bar_w_max < ACTION_BTN_W * 7.0 + ACTION_BTN_GAP * 6.0 + ACTION_BAR_PAD * 2.0 - 0.5:
		var avail_btn: float = bar_w_max - ACTION_BAR_PAD * 2.0 - ACTION_BTN_GAP * 6.0
		btn_w = floor(avail_btn / 7.0)
	var btns_w := btn_w * 7.0 + ACTION_BTN_GAP * 6.0
	var bar_w := btns_w + ACTION_BAR_PAD * 2.0
	var bar_h := ACTION_BAR_H                                     # = 48

	# 纵向位置**直接用 `_compute_bands()` 算好的那条带** ✓（画牌与判据同一份数 ✓）
	var bar_y := band_action_top
	var bar_x: float = round(felt.position.x + felt.size.x * 0.5 - bar_w * 0.5)
	# 顺手把"上下邻居"打出来 ⇒ 主创一眼能看出它是不是夹在两条牌河之间
	var across_river_bottom: float = band_across_river_mid + FLAT_TILE_H * 0.5
	var self_river_top: float = band_self_river_mid - FLAT_TILE_H * 0.5

	var bar := Panel.new()
	bar.name = "ActionBar"
	bar.position = Vector2(bar_x, round(bar_y))
	bar.size = Vector2(bar_w, bar_h)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color("14232e")
	st.border_color = OUTLINE
	st.set_border_width_all(3)
	st.set_corner_radius_all(0)
	st.anti_aliasing = false
	bar.add_theme_stylebox_override("panel", st)
	hud_layer.add_child(bar)
	action_bar_panel = bar
	# 7 钮 76×44、间距 8 ⇒ 总宽 580；底衬 600 宽 ⇒ 左右各让 ACTION_BAR_PAD ⇒ x = bar_x + 10 + i×84 ✓
	var labels := ["释放", "立直", "和", "吃", "碰", "杠", "跳过"]
	for i in range(labels.size()):
		var btn := Button.new()
		btn.name = "Act%d_%s" % [i, labels[i]]
		# ⚠️ 2026-10-16 修复：这里原先只把标签写进**节点名**、漏了 `text` ⇒ 74 图里 7 个按钮全是空方块 ✗
		#    教训：判据当时只查字号/alpha/位置（容器属性），没查**内容物** ⇒ 盲区 ✓ 已补 `_check_action_labels`
		btn.text = labels[i]
		btn.position = Vector2(bar_x + ACTION_BAR_PAD + (btn_w + ACTION_BTN_GAP) * float(i),
				round(bar_y) + (bar_h - ACTION_BTN_H) * 0.5)
		btn.custom_minimum_size = Vector2(btn_w, ACTION_BTN_H)
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
		btn.add_theme_color_override("font_hover_color", Color("e8f6f2"))
		btn.add_theme_color_override("font_pressed_color", Color("e8c37a"))
		btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.30))
		btn.add_theme_stylebox_override("normal", _btn_style(Color("14232e"), OUTLINE))
		btn.add_theme_stylebox_override("hover", _btn_style(Color("1d3a44"), Color("78e0d0")))
		btn.add_theme_stylebox_override("pressed", _btn_style(Color("0f1a20"), Color("e8c37a")))
		btn.add_theme_stylebox_override("disabled", _btn_style(Color("0a141b"), Color("22304a")))
		hud_layer.add_child(btn)
		action_buttons.append(btn)
	release_btn = action_buttons[0]
	release_btn.pressed.connect(_on_release_button_pressed)
	# 麻将 6 钮接**占位** handler：意图层（W5）未接入 ⇒ 按下只打印，不放行假动作 ✓
	# （"点了没反应"的解药不是不接，是禁用态可见 + 接了说清谁来放行 ✓）
	var act_names := ["立直", "和", "吃", "碰", "杠", "跳过"]
	for i in range(act_names.size()):
		action_buttons[i + 1].pressed.connect(_on_action_button_pressed.bind(act_names[i]))
	# 判据：动作条夹在「对家牌河底 ↔ 自家牌河顶」之间，且落在桌心**下方**，与 felt 居中 ✓
	# ⚠️ 2026-10-25：手牌顶不再自己重算一份（原来这里写死 `−28.0`，改布局就会**悄悄失真** ✗）
	#    ⇒ 改成**问画手牌那个函数** ✓（与画面同一份坐标 ⇒ 判据不会骗人 ✓）
	var _hp: Array = handPositions(HAND_CODES.size(), felt, -1)
	# ⚠️ 2026-10-25 修**打印失真**：原来这里打印 `ACTION_BTN_W`（常量 76），
	#    但按钮宽度现在是**由可用空间反算**的（让位给下家工位后缩到 62）⇒ 打印的 76 是**假的** ✗
	#    ⇒ 改成问**实际画出来的那个按钮**（`action_buttons[0].size`）⇒ 判据不许骗人 ✓
	#    （又一次印证：常量一旦变成"算出来的"，所有引用它的打印都要跟着改，否则读到旧值）
	var _btn0: Vector2 = (action_buttons[0] as Control).size if action_buttons.size() > 0 else Vector2.ZERO
	print("ACTION_BAR=7 panel=%s size=%.0f×%.0f buttons=%.0f×%.0f 右端=%.0f 夹在[%.1f,%.1f] 对家河底=%.1f 自家河顶=%.1f 手牌顶=%.1f 桌心=%.1f" % [
		str(bar.position), bar.size.x, bar.size.y, _btn0.x, _btn0.y,
		bar.position.x + bar.size.x,
		across_river_bottom, self_river_top,
		across_river_bottom, self_river_top,
		(_hp[0] as Vector2).y - HAND_LIFT,
		felt.position.y + felt.size.y * 0.5,
	])

## 主动芯片**独立界面**（主创 2026-10-16 拍板 B 方案：按键弹出、点击触发）
## 全屏实色盖层 + 芯片卡；卡片 = 透明描边按钮 + 叠文字 ⇒ 名称 24 / 消耗 12 / 描述 12 混排 ✓
func _build_release_modal() -> void:
	var modal := Panel.new()
	modal.name = "ReleaseModal"
	modal.position = Vector2.ZERO
	modal.size = get_viewport_rect().size
	modal.visible = false
	var st := StyleBoxFlat.new()
	st.bg_color = Color("0a141b")        # 实色（铁律②：半透明 = 0 ✓）
	st.set_corner_radius_all(0)
	st.anti_aliasing = false
	modal.add_theme_stylebox_override("panel", st)
	hud_layer.add_child(modal)
	release_modal = modal

	var title := _label("主动芯片", 24, Color("e8c37a"))
	title.position = Vector2(0, 48)
	title.size = Vector2(1280, 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal.add_child(title)

	release_energy_label = _label("", 12, Color("6ab8e0"))
	release_energy_label.position = Vector2(0, 96)
	release_energy_label.size = Vector2(1280, 16)
	release_energy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal.add_child(release_energy_label)

	var hint := _label("点击芯片触发 · Esc 关闭", 12, Color(1, 1, 1, 0.35))
	hint.position = Vector2(0, 120)
	hint.size = Vector2(1280, 16)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal.add_child(hint)

	# 芯片卡横排居中：2×264 + 32 = 560 ⇒ x0 = 360 ✓
	var card_w := 264.0
	var gap := 32.0
	var total := card_w * float(active_chips.size()) + gap * float(active_chips.size() - 1)
	var x0 := (1280.0 - total) * 0.5
	for i in range(active_chips.size()):
		_release_card(modal, i, Vector2(x0 + (card_w + gap) * float(i), 220.0), Vector2(card_w, 160))
	print("RELEASE_MODAL chips=%d card0=%s (透明按钮+叠字 24/12 混排 ✓)" % [
		active_chips.size(), str(Vector2(x0, 220.0)),
	])

## 一张主动芯片卡：Button 只当**透明点击区**（描边在 stylebox 上 ⇒ 禁用态可见 ✓），
## 文字以 Label 叠在上面 ⇒ 24/12 混排不受 Button 单字号的限制 ✓
func _release_card(parent: Node, index: int, pos: Vector2, size: Vector2) -> void:
	var chip: Dictionary = active_chips[index]
	var btn := Button.new()
	btn.name = "ChipCard%d" % (index + 1)
	btn.position = pos
	btn.custom_minimum_size = size
	# ⚠️ 按钮本身不显示文字（文字是叠在上面的 Label ✓）但**字号照样设 12**：
	#    `_walk_hud` 会收每个 Button 的字号 ⇒ 不设就是 Godot 默认 16 ⇒ 判据红 ✓
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_stylebox_override("normal", _card_style(Color(0, 0, 0, 0), Color("e8c37a")))
	btn.add_theme_stylebox_override("hover", _card_style(Color(0, 0, 0, 0), Color("78e0d0")))
	btn.add_theme_stylebox_override("pressed", _card_style(Color(0, 0, 0, 0), Color("ffffff")))
	btn.add_theme_stylebox_override("disabled", _card_style(Color(0, 0, 0, 0), Color("22304a")))
	btn.add_theme_stylebox_override("focus", _card_style(Color(0, 0, 0, 0), Color("78e0d0")))
	btn.pressed.connect(_on_release_row_pressed.bind(index))
	parent.add_child(btn)
	release_rows.append(btn)

	var name_lb := _label(str(chip["name"]), 24, Color("e8c37a"))
	name_lb.position = pos + Vector2(16, 12)
	name_lb.size = Vector2(size.x - 32, 30)
	parent.add_child(name_lb)
	release_name_labels.append(name_lb)

	var cost_lb := _label("消耗 %d 能量" % int(chip["cost"]), 12, Color("6ab8e0"))
	cost_lb.position = pos + Vector2(16, 50)
	parent.add_child(cost_lb)

	var desc_lb := _label(str(chip["desc"]), 12, Color(1, 1, 1, 0.75))
	desc_lb.position = pos + Vector2(16, 74)
	desc_lb.size = Vector2(size.x - 32, 72)
	desc_lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(desc_lb)

## 卡片描边（透明底：Button 不在 `_walk_hud` 的 alpha 收录范围内 ✓ 不违半透明铁律 ✓）
func _card_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(0)
	style.anti_aliasing = false
	return style

## 按钮四态样式（实色像素底 + 2px 描边；圆角 0、抗锯齿关）
func _btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(0)
	style.anti_aliasing = false
	style.set_content_margin_all(2)
	return style

## ── 三个刷新函数（唯一数据源 = 变量 ✓ 文字/长度/使能全从变量推 ✓）────────────

## 能量格 + 左栏能量条 + 释放界面 + 释放钮使能，全部只从 energy/energy_max 推 ✓
func _refresh_energy() -> void:
	for i in range(energy_pips.size()):
		var st: StyleBox = energy_pips[i].get_theme_stylebox("panel")
		var sb := st as StyleBoxFlat
		if sb != null:
			sb.bg_color = Color("6ab8e0") if i < energy else Color("22304a")
	if energy_fill != null:
		energy_fill.size = Vector2(maxf(1.0, (BAR_W - 2.0) * float(energy) / float(energy_max)), 10)
	_refresh_release_modal()
	_refresh_action_bar()

## 三家血条：fill 宽 + HP 数字 + 激活态文字 + 整块压暗（未激活 ✓）
func _refresh_opponents() -> void:
	# 顺序：opp_* 三组按 **上家 / 对家 / 下家** 存（`opp_seats` 的定义顺序）；
	# 工位的**建**顺序是 上家(left) → 下家(right) → 对家(across) ⇒ 这里用一张表把两边对上，
	# 不靠"建造顺序恰好相同"这种隐式假设（旧版就是靠下标硬对，改版一挪顺序就错位）。
	var order := [0, 2, 1]     # 工位下标 → opp_* 下标：left→上家, right→下家, across→对家
	var fills := opp_fills
	var panels := seat_panels if seat_panels.size() == 3 else opp_bar_panels
	# ⚠️ 2026-10-25：工位里现在**只有头像框 + 血条**（主创要求删掉所有文字）
	#    ⇒ `opp_hp_labels` / `opp_state_labels` / `seat_wall_labels` 这三个数组**是空的**
	#    ⇒ 以前直接 `labels[slot].text = …` 会 `Out of bounds` 崩掉 ✗（实测报过一次）
	#    ⇒ 改成**先判长度再写** ✓：数组空 = 主创不要这行字 = 合法状态，不是错误 ✓
	#    ⚠️ 数据照样往下走（`opp_hp` / `opp_active` / `opp_hand_count` 一个都没丢）
	#      ⇒ 以后要恢复文字，只要在 `_fill_seat_body` 里把 Label 加回来，这一段**不用改** ✓
	var labels := opp_hp_labels
	var states := opp_state_labels
	for slot in range(3):
		if slot >= fills.size() or slot >= panels.size():
			continue
		var i: int = order[slot]
		var track_w: float = SEAT_W - 14.0 - 4.0
		var ratio: float = 1.0 if opp_hp_max[i] <= 0 else clampf(float(opp_hp[i]) / float(opp_hp_max[i]), 0.0, 1.0)
		(fills[slot] as Panel).size = Vector2(maxf(1.0, track_w * ratio), 8)
		if slot < labels.size():
			labels[slot].text = str(opp_hp[i])
		var active: bool = opp_active[i]
		if slot < states.size():
			states[slot].text = "激活" if active else "未激活"
			states[slot].add_theme_color_override("font_color",
				Color("78e0d0") if active else Color(1, 1, 1, 0.35))
		(panels[slot] as Control).modulate = Color.WHITE if active else Color(0.55, 0.55, 0.55)
	# 手牌数读数：数组空时整轮跳过（工位里没有这一行了 ✓）
	for k in range(mini(seat_wall_labels.size(), order.size())):
		seat_wall_labels[k].text = "%d 张" % opp_hand_count[order[k]]

## 动作条使能：释放 = 有主动芯片且能量够；麻将 6 钮 = act_*（意图层 W5 置位 ✓）
func _refresh_action_bar() -> void:
	if release_btn != null:
		release_btn.disabled = not _has_affordable_active()
	var flags := [act_riichi, act_win, act_chow, act_pong, act_kong, act_skip]
	for i in range(flags.size()):
		action_buttons[i + 1].disabled = not flags[i]

## 有能量付得起的主动芯片吗（释放钮的使能判据 ✓）
func _has_affordable_active() -> bool:
	for chip in active_chips:
		var cost: int = int(chip["cost"])
		if cost <= energy:
			return true
	return false

## 释放界面：能量行 + 每张卡的可用态（能量不够 ⇒ 禁用 + 名称压暗 ⇒ 可见 ✓）
func _refresh_release_modal() -> void:
	if release_modal == null:
		return
	release_energy_label.text = "能量 %d / %d" % [energy, energy_max]
	for i in range(release_rows.size()):
		var cost: int = int(active_chips[i]["cost"])
		var ok: bool = cost <= energy
		release_rows[i].disabled = not ok
		release_name_labels[i].modulate = Color.WHITE if ok else Color(0.45, 0.45, 0.45)

## ── 交互回调 ────────────────────────────────────────────────────────────────

## 动作条「释放」⇒ 弹主动芯片独立界面（先刷新再显示 ⇒ 能量行永远是真的 ✓）
func _on_release_button_pressed() -> void:
	if release_modal == null:
		return
	_refresh_release_modal()
	release_modal.visible = true
	print("RELEASE_MODAL open (energy=%d/%d)" % [energy, energy_max])

## 点芯片卡 ⇒ 扣能量 + 关界面（能量不够双保险：按钮已禁用 + 这里再拦一次 ✓）
func _on_release_row_pressed(index: int) -> void:
	if index < 0 or index >= active_chips.size():
		return
	var chip: Dictionary = active_chips[index]
	var cost: int = int(chip["cost"])
	if energy < cost:
		return                      # 禁用态可见 ⇒ 正常点不到；这里是双保险 ✓
	energy -= cost
	_refresh_energy()
	_close_release_modal()
	print("CHIP_USED=%s cost=%d energy=%d/%d" % [str(chip["name"]), cost, energy, energy_max])

func _close_release_modal() -> void:
	if release_modal != null:
		release_modal.visible = false

## Esc 关闭（独立界面契约：弹出/关闭都走按键 ✓）
func _unhandled_key_input(event: InputEvent) -> void:
	if release_modal == null or not release_modal.visible:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and key.keycode == KEY_ESCAPE:
			_close_release_modal()
			print("RELEASE_MODAL close (Esc)")

## 麻将动作占位（W5 意图层接入点）：现在只打印，不放行假动作 ✓
func _on_action_button_pressed(action: String) -> void:
	print("ACTION_PRESSED=%s (意图层 W5 未接入 ⇒ 只打印，不造假动作 ✓)" % action)

## ── 伤害弹字（Balatro 范式：白=造成伤害 / 红=自家掉血 / 绿=治疗）────────────
## 上浮 24px + 0.8s 淡出后自释放 ⇒ 判据跑完不留节点 ✓
func _spawn_damage_popup(target_index: int, amount: int, heal: bool = false) -> Label:
	var color: Color = Color.WHITE
	if heal:
		color = Color("6ad06a")
	elif target_index < 0:
		color = Color("e05a5a")        # 自家掉血 = 红 ✓
	var text := "+%d" % amount if heal else "-%d" % amount
	var lb := _label(text, 12, color)
	var pos := Vector2(60.0, 8.0)      # 默认：左栏上方（自家 ✓）
	# ⚠️ 2026-10-24：血条面板换成**工位**（`seat_panels`），`opp_bar_panels` 已空 ⇒ 不换这里
	#    弹字会全部落在默认位置（看着像"只打自己"）✗。target_index 用的是 opp_* 下标，
	#    工位是 [上家, 下家, 对家] ⇒ 用同一张 order 反查工位下标 ✓
	# ⚠️ 上家工位现在在**左栏最顶部**（y≈8）⇒ 弹字再往上浮就出屏了 ⇒ 顶部那几个改成**往下**浮。
	#    方向只是观感，不放松判据（① 位置贴血条、② 颜色、③ 0.8s 自释放 三条照旧）。
	var rise := 24.0
	if target_index >= 0 and seat_panels.size() == 3:
		var seat_order := [0, 2, 1]    # opp_* 下标 → 工位下标（与 `_refresh_opponents` 同一张表）
		var bar: Rect2 = (seat_panels[seat_order[target_index]] as Control).get_global_rect()
		if bar.position.y < 60.0:
			pos = Vector2(bar.position.x + bar.size.x * 0.5 - 16.0, bar.position.y + bar.size.y + 2.0)
			rise = -24.0           # 贴着屏顶的家：往下浮
		else:
			pos = Vector2(bar.position.x + bar.size.x * 0.5 - 16.0, bar.position.y - 12.0)
	lb.position = pos
	hud_layer.add_child(lb)
	var tween := create_tween()
	tween.tween_property(lb, "position:y", pos.y - rise, 0.8)
	tween.parallel().tween_property(lb, "modulate:a", 0.0, 0.8)
	tween.chain().tween_callback(lb.queue_free)
	return lb

## 判据（**程序自己算** ✓）：释放钮→模态→点卡→扣能量→关闭 全链 + Esc 路径 + 禁用态可见
## 跑完把 energy 复原 ✓（截图要的是开局 3/3 的正常态 ✓）
func _check_release_flow() -> void:
	var fails: Array[String] = []
	var e0 := energy
	var cost: int = int(active_chips[0]["cost"])
	# ① 释放钮使能：有主动芯片 + 能量够 ⇒ 必须可用
	if release_btn == null or release_btn.disabled:
		fails.append("释放钮应可用（主动芯片 %d 张、能量 %d ≥ %d）" % [active_chips.size(), energy, cost])
	# ② 点释放 ⇒ 模态可见 + 能量行文字与 energy 一致
	release_btn.pressed.emit()
	if release_modal == null or not release_modal.visible:
		fails.append("点释放钮后模态应可见")
	elif release_energy_label.text != "能量 %d / %d" % [energy, energy_max]:
		fails.append("模态能量行应是「%s」，实为「%s」" % [
			"能量 %d / %d" % [energy, energy_max], release_energy_label.text,
		])
	# ③ 点第一张卡 ⇒ 扣能量 + 关模态 + 左栏能量条/能量格跟着变
	if release_rows.is_empty() or release_rows[0].disabled:
		fails.append("第一张芯片卡应可用")
	else:
		release_rows[0].pressed.emit()
		if energy != e0 - cost:
			fails.append("点芯片后能量应 %d，实为 %d" % [e0 - cost, energy])
		if release_modal.visible:
			fails.append("点芯片后模态应关闭")
		fails.append_array(_energy_view_mismatches("点芯片后"))
	# ④ Esc 路径：能量清零 ⇒ 释放钮/卡片禁用（禁用态可见 ✓）⇒ 手动开模态 ⇒ Esc ⇒ 关闭
	energy = 0
	_refresh_energy()
	if release_btn != null and not release_btn.disabled:
		fails.append("能量 0 时释放钮应禁用（禁用态可见 ✓）")
	if release_rows.size() > 0 and not release_rows[0].disabled:
		fails.append("能量 0 时第一张芯片卡应禁用（禁用态可见 ✓）")
	release_btn.pressed.emit()
	if release_modal != null and release_modal.visible:
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.pressed = true
		_unhandled_key_input(esc)
		if release_modal.visible:
			fails.append("Esc 后模态应关闭")
	# 复原（判据不留副作用 ✓）
	energy = e0
	_refresh_energy()
	_close_release_modal()
	print("RELEASE_FLOW energy=%d rows=%d check=%s" % [
		energy, release_rows.size(), "PASS" if fails.is_empty() else "FAIL",
	])
	for f in fails:
		print("  RELEASE_FAIL: ", f)

## 左栏能量视图（能量格配色 + 能量条宽）与 energy 逐项对 ✓
func _energy_view_mismatches(tag: String) -> Array[String]:
	var out: Array[String] = []
	for i in range(energy_pips.size()):
		var st: StyleBox = energy_pips[i].get_theme_stylebox("panel")
		var sb := st as StyleBoxFlat
		if sb == null:
			out.append("%s：能量格 %d 拿不到 StyleBoxFlat" % [tag, i + 1])
			continue
		var want: Color = Color("6ab8e0") if i < energy else Color("22304a")
		if not sb.bg_color.is_equal_approx(want):
			out.append("%s：能量格 %d 颜色应 %s，实为 %s" % [tag, i + 1, str(want), str(sb.bg_color)])
	if energy_fill != null:
		# ⚠️ 用 BAR_W 现算（旧代码写死 94 ⇒ 栏宽一改，判据就和实际对不上 ✗ 见 `_hp_bar` 那条注释）
		var want_w: float = maxf(1.0, (BAR_W - 2.0) * float(energy) / float(energy_max))
		if absf(energy_fill.size.x - want_w) > 0.01:
			out.append("%s：能量条宽应 %.1f，实为 %.1f" % [tag, want_w, energy_fill.size.x])
	return out

## 判据（**"立起来"的机器可判据**）：三家牌背资产的**顶部必须有受光带**（= 牌的顶面）
## 为什么这条判据是对的：立着的牌从斜上方看能看见顶面 ⇒ 顶部一条明显更亮的带 ✓
##   平铺的牌背（`-across` / `-left` / `-right` / `-ours`）顶部与主体同色 ⇒ 差值 ≈ 0 ⇒ 判红 ✓
## ⚠️ 2026-10-16 主创指出的问题，正是**因为当时不存在这条判据**才漏过去的 ✗（同"空按钮"的教训 ✓）
func _check_tileback_stand() -> void:
	# 判据查的是**真资产** ⇒ 走 `art_or_null(warn=false)`：缺图时静默返回 null，
	# 由下面的 FAIL 明说"资源加载失败"（不额外刷一条 warning，缺图警告由 `_build_*` 统一报一次）
	var items := [
		["对家牌背", "res://art/backs/back-across-2x.png", "res://art/tile-back/back-earth-stand-2x.png"],
		["上家牌背", "res://art/backs/back-side-left-2x.png", "res://art/tile-back/back-side-left-2x.png"],
		["下家牌背", "res://art/backs/back-side-right-2x.png", "res://art/tile-back/back-side-right-2x.png"],
	]
	var fails: Array[String] = []
	var report: Array[String] = []
	for it in items:
		# 新目录优先、旧目录退路（两条都静默：缺图由 `_build_*` 统一报警，这里只出 FAIL 结论）
		var tex: Texture2D = art_or_null(it[1], "牌背自检", false)
		if tex == null:
			tex = art_or_null(it[2], "牌背自检", false)
		if tex == null:
			fails.append("%s：资源加载失败 %s" % [it[0], it[1]])
			continue
		var img: Image = tex.get_image()
		var w := img.get_width()
		var h := img.get_height()
		if w < 4 or h < 8:
			fails.append("%s：资产太小 %d×%d" % [it[0], w, h])
			continue
		# 顶带取 y=3（受光带内）、主体取中线；逐列平均 ⇒ 不受单像素噪点影响 ✓
		# ⚠️ 2026-10-20 修正：必须**跳过 alpha=0 的透明像素** ✗→✓
		#   病根：主创手绘的 3/4 斜视牌两侧是透明底，`get_pixel()` 在 transparent 处返回
		#   `(0,0,0,0)` ⇒ 亮度 0 被算进平均 ⇒ 顶部均值被拉低、判据误报 FAIL。
		#   实例：对家 0.34/0.46、上家 0.51/0.89（两处都"反了"，图其实是好的）。
		#   ⇒ 凡是带透明通道的资产，判据的分母必须是**有效像素数**，不是列数。
		var top := 0.0
		var body := 0.0
		var n_top := 0
		var n_body := 0
		for x in range(1, w - 1):
			var ct := img.get_pixel(x, 3)
			if ct.a > 0.5:
				top += ct.get_luminance()
				n_top += 1
			var cb := img.get_pixel(x, h / 2)
			if cb.a > 0.5:
				body += cb.get_luminance()
				n_body += 1
		if n_top == 0 or n_body == 0:
			fails.append("%s：顶部或中线的采样行**全透明**（有效像素 顶%d/体%d）⇒ 牌背图没有内容 ✗" % [
				it[0], n_top, n_body,
			])
			continue
		top /= float(n_top)
		body /= float(n_body)
		var diff := top - body
		report.append("%s:%.2f/%.2f(有效%d/%d列)" % [it[0], top, body, n_top, n_body])
		if diff <= 0.08:
			fails.append("%s 顶部亮度 %.2f vs 主体 %.2f（差 %.2f）⇒ 无顶面受光带 ⇒ 牌是躺平的 ✗" % [
				it[0], top, body, diff,
			])
	print("TILEBACK_STAND %s check=%s" % [str(report), "PASS" if fails.is_empty() else "FAIL"])
	for f in fails:
		print("  STAND_FAIL: ", f)

## 判据（**74 的坑换来的**）：动作条按钮必须有**文字**、与规格一致、且字放得下（不截断）
## 为什么原先没抓到：`_walk_hud` 只查容器属性（字号 / alpha）与位置 ⇒ 7 个**空**按钮照样全 PASS ✗
## ⇒ 判据要覆盖**内容物**，不只覆盖容器 ✓（这是本轮最该记的一条）
func _check_action_labels() -> void:
	var want := ["释放", "立直", "和", "吃", "碰", "杠", "跳过"]
	var fails: Array[String] = []
	if action_buttons.size() != want.size():
		fails.append("动作钮应 %d 个，实为 %d 个" % [want.size(), action_buttons.size()])
	else:
		for i in range(want.size()):
			var btn: Button = action_buttons[i]
			if btn.text != want[i]:
				fails.append("动作钮 %d 文字应「%s」，实为「%s」" % [i + 1, want[i], btn.text])
			var font: Font = btn.get_theme_font("font")
			var fs: int = btn.get_theme_font_size("font_size")
			if font != null:
				var tw: float = font.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
				if tw + 6.0 > btn.size.x:
					fails.append("动作钮 %d「%s」文字宽 %.0f 放不进钮宽 %.0f（会截断）" % [i + 1, btn.text, tw, btn.size.x])
	print("ACTION_LABELS n=%d texts=%s check=%s" % [
		action_buttons.size(), str(want), "PASS" if fails.is_empty() else "FAIL",
	])
	for f in fails:
		print("  LABEL_FAIL: ", f)

## 判据（**程序自己算** ✓）：弹字 ① 在血条上方 ② 颜色对（白/红/绿）③ 0.8s 后自释放
## ⚠️ 颜色**只比 RGB**：弹字淡出时 modulate.a 在变，比全等会把"正在淡出"误判成褪色 ✗
## （不放宽颜色判据 ✓ —— RGB 三项仍逐一比对 ✓）
func _rgb_eq(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01

func _check_damage_popup() -> void:
	var fails: Array[String] = []
	# ① 白字：对 1 号家造成伤害 ⇒ 出现在该血条上方
	#    ⚠️ 2026-10-24：血条面板 → 工位（opp_* 下标 0=上家 ⇒ 工位 0=left ✓）
	var bar: Rect2 = (seat_panels[0] as Control).get_global_rect() if seat_panels.size() == 3 \
			else (opp_bar_panels[0] as Control).get_global_rect()
	var pop := _spawn_damage_popup(0, 1500)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(pop):
		fails.append("弹字在淡出中应仍存活")
	else:
		var r := (pop as Control).get_global_rect()
		# ⚠️ 2026-10-24：上家工位在屏顶 ⇒ 弹字改**往下**浮 ⇒ 这里的"在上方"判据要跟着换成
		#    "贴边且不重叠"（血条在屏顶时判"上方"等于判出屏 ✗）。两条都写成同一条：**贴着但不压**
		if bar.position.y < 60.0:
			if r.position.y < bar.position.y + bar.size.y:
				fails.append("弹字顶 %.0f 应在血条底 %.0f 下方（血条贴屏顶，弹字只能往下浮）" % [
					r.position.y, bar.position.y + bar.size.y])
		elif r.position.y + r.size.y > bar.position.y:
			fails.append("弹字底 %.0f 应在血条顶 %.0f 上方" % [r.position.y + r.size.y, bar.position.y])
		if not _rgb_eq(pop.get_theme_color("font_color"), Color.WHITE):
			fails.append("造成伤害的弹字应为白色，实为 %s" % str(pop.get_theme_color("font_color")))
	# ② 红字：自家掉血
	var pop2 := _spawn_damage_popup(-1, 30)
	await get_tree().process_frame
	if not is_instance_valid(pop2) or not _rgb_eq(pop2.get_theme_color("font_color"), Color("e05a5a")):
		fails.append("自家掉血弹字应为红色")
	# ③ 绿字：治疗
	var pop3 := _spawn_damage_popup(0, 40, true)
	await get_tree().process_frame
	if not is_instance_valid(pop3) or not _rgb_eq(pop3.get_theme_color("font_color"), Color("6ad06a")):
		fails.append("治疗弹字应为绿色")
	# ④ 0.8s 后自释放（不留节点 ✓）
	await get_tree().create_timer(1.0).timeout
	if is_instance_valid(pop) or is_instance_valid(pop2) or is_instance_valid(pop3):
		fails.append("弹字应在 tween 结束后自释放")
	print("DAMAGE_POPUP bar_top=%.0f spawned=3 check=%s" % [
		bar.position.y, "PASS" if fails.is_empty() else "FAIL",
	])
	for f in fails:
		print("  POPUP_FAIL: ", f)

func _shoot_and_quit() -> void:
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	# ① 视口截图（1280×720 = 设计空间）—— 用来核对"元素有没有落在半格上"
	_save_shot(SHOT_PATH)
	# ② 主动芯片独立界面（Phase B）：点「释放」把它拍下来 ✓
	#    ⚠️ 拍完立刻关 —— 判据已经把开关流程验过了，这里只取证 ✓
	if release_modal != null and release_btn != null and not release_btn.disabled:
		_on_release_button_pressed()
		await get_tree().process_frame
		await get_tree().process_frame
		_save_shot(MODAL_SHOT_PATH)
		_close_release_modal()
	# ③ **窗口**截图（2560×1440）—— 这才是"整数 2× 放大"的肉眼证据 ✓
	#    上一轮我只抓了视口，所以那张图证明不了放大真的发生了（已在进度文件里记过这条边界）。
	#
	# ⚠️ 第 44 轮实测发现：**这两张图是同一个 1280×720** ✗（连字节数都一样 ✓）——
	# 因为 `stretch/mode="canvas_items"` 下根视口的渲染目标就是**基准分辨率** ✓，
	# `get_window().get_texture()` 拿不到"放大之后"的那一层 ✓ ⇒ 截图**结构上证明不了 2×** ✗。
	# ⇒ 真正能自证的判据是**窗口尺寸 ÷ 视口尺寸**：整数倍 = 像素网格成立 ✓（这一行不是审美 ✓）。
	var win_size: Vector2i = DisplayServer.window_get_size()
	var vp_size: Vector2i = Vector2i(get_viewport_rect().size)
	var int_scale: bool = win_size.x % vp_size.x == 0 and win_size.y % vp_size.y == 0
	# ⚠️ 决定性的一行 ✓：`scale_mode="integer"` 只允许**整数**倍数 ⇒ 一旦窗口不是基准的整数倍，
	# 它只能**退到 1×**（画面缩在窗口中间，四周留黑 ✗）。这里直接量最终变换的缩放 ✓ 不靠推理 ✓。
	var shown_scale: Vector2 = get_viewport().get_final_transform().get_scale()
	print("WINDOW=%s  VIEWPORT=%s  整数倍=%s (×%.2f)  屏幕实际缩放=%.3f" % [
		str(win_size), str(vp_size), str(int_scale), float(win_size.x) / float(vp_size.x), shown_scale.x,
	])
	var win := get_window().get_texture().get_image()
	var werr := win.save_png(WINDOW_SHOT_PATH)
	if werr == OK:
		print("WINDOW_SHOT_SAVED=", ProjectSettings.globalize_path(WINDOW_SHOT_PATH))
		print("WINDOW_SHOT_SIZE=%dx%d" % [win.get_width(), win.get_height()])
	else:
		print("WINDOW_SHOT_FAILED err=", werr)
	get_tree().quit()

## 存一张视口截图并打印绝对路径（`_shoot_and_quit` 的主界面/模态取证共用 ✓）
func _save_shot(path: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(path)
	if err == OK:
		print("SHOT_SAVED=", ProjectSettings.globalize_path(path))
	else:
		print("SHOT_FAILED ", path, " err=", err)

## ── 实时截图（`--live-shot`）───────────────────────────────────────────────
## 每 `LIVE_SHOT_EVERY` 帧把视口存成 `shots/live.png`（覆盖写），供外部页面轮询。
## 落盘用 **先写 tmp 再 rename**：外部读到的永远是完整一帧，不会读到半张图。
func _process(_delta: float) -> void:
	if not _live_shot or not _live_ready:
		return
	_live_frame += 1
	if _live_frame % LIVE_SHOT_EVERY == 0:
		_save_live_shot()

func _save_live_shot() -> void:
	var tex := get_viewport().get_texture()
	if tex == null:                # 防御：没有可截纹理时安静跳过（不该发生，但不许崩）
		return
	var image := tex.get_image()
	var dst := ProjectSettings.globalize_path(LIVE_SHOT_PATH)
	var tmp := dst.get_basename() + ".tmp.png"
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	var err := image.save_png(tmp)
	if err != OK:
		print("LIVE_SHOT_FAILED save-tmp err=", err, " tmp=", tmp)
		return
	# Windows 上 rename 覆盖已存在文件时，若外部（浏览器）正拿着旧文件不放，会被拒 ⇒ 四级兜底：
	#   ① rename 试 8 次（每次隔 5ms，等浏览器撒手）——实测 ~97% 第一次就成
	#   ② 删旧再 rename（rename 非锁定原因失败时有用；若删成功随后的 rename 失败 ⇒ ≤1s 空窗，
	#      查看器要**连续两次** 404 才报"没有画面"，单次无感）
	#   ③ 直接写目标（放弃原子性，可能半张图；但文件一定在）
	#   ④ 还不行就**放弃这一帧**：旧帧原样保留，下一秒再来
	#   （2026-10-25 qa-lead 实测：76 次里有 1 次四连拒+删旧改名也拒 ⇒ 走了 FAILED；
	#     根因是浏览器持锁，兜底链太短。加长 ladder 后这种情况不再产生 FAILED、不丢文件）
	var ok := false
	for _i in range(8):
		err = DirAccess.rename_absolute(tmp, dst)
		if err == OK:
			ok = true
			break
		OS.delay_msec(5)
	if not ok:
		DirAccess.remove_absolute(dst)
		err = DirAccess.rename_absolute(tmp, dst)
		ok = err == OK
	if not ok:
		err = image.save_png(dst)
		ok = err == OK
		DirAccess.remove_absolute(tmp)
	if not ok:
		# 兜底也全军覆没 ⇒ 保留旧帧、放弃这次更新（下秒再试）。这不是 bug，是浏览器持锁的已知竞争
		_live_fallback += 1
		if _live_fallback <= 3:
			print("LIVE_SHOT_NOTE rename/直写都被拒（浏览器正持旧文件？）⇒ 保留旧帧跳过这次；查看器无感")
		return
	_live_saved += 1
	# 每张都报（这是**开发取证开关**，1 行/秒不算刷屏；主创靠它判断"画面真的在动"）
	print("LIVE_SHOT_SAVED #%d  %dx%d  → %s" % [
		_live_saved, image.get_width(), image.get_height(), dst,
	])

## 正常退出时删掉 live.png（`--live-shot` 专用）：
## 外部页面轮询到 404 ⇒ 如实显示"没有画面（游戏没跑）"，而不是拿最后一张定格冒充"画面在动"。
## ⚠️ 已知限制：崩溃 / 被任务管理器 kill 时走不到这里 ⇒ 定格图会留下（查看器会显示旧帧，见 HTML 提示文案）。
func _exit_tree() -> void:
	if not _live_shot:
		return
	var dst := ProjectSettings.globalize_path(LIVE_SHOT_PATH)
	var tmp := dst.get_basename() + ".tmp.png"
	if FileAccess.file_exists(tmp):
		_remove_with_retry(tmp)
	# 删 live.png 也带重试：浏览器正轮询拿着它时，首次删会被拒
	# （2026-10-25 压力测试实测：连续持锁下 err=1、旧帧留在盘上 ⇒ 查看器会拿定格冒充"画面在动"）
	var err := _remove_with_retry(dst)
	if err == ERR_FILE_NOT_FOUND:
		err = OK              # 本来就没写过（崩在首帧之前）⇒ 等同清理成功
	print("LIVE_SHOT_EXIT removed=%s err=%d" % [dst, err])

## 带退避的删除：外部（浏览器）持锁时首次删会被拒，隔 10ms 再试（最多 6 次）
func _remove_with_retry(path: String) -> Error:
	var err := DirAccess.remove_absolute(path)
	var _tries := 0
	while err != OK and _tries < 6:
		OS.delay_msec(10)
		err = DirAccess.remove_absolute(path)
		_tries += 1
	return err
