extends Control
## ============================================================================
## HUD — 全分辨率叠加层（320×180 缓冲外的文字都在这里，保证可读）
## ----------------------------------------------------------------------------
## 分层纪律：HUD **只发指令**，不读写 sim 状态。
##   UI → game_root.cmd_* → sim.cmd_* → sim 状态
## v4.2 变更
##   · 双层「切层」按钮 → 双独立界面切换（战斗 ⇄ 经营，600ms 不可取消）
##   · 新增层指示器（4 段，恒在屏幕空间，不随拖球动）[art-spec §五]
##   · 新增顶部预警条 + 迎战/规避按钮（四层皆可见）[design-v4-layers §4.1]
##   · 10 个建造位（按层分组显示，位在背面/不在本层时按钮禁用并写原因）
## ============================================================================

const P = preload("res://config/params.gd")

@onready var sub: SubViewport = $"../SubViewport"
@onready var screen: TextureRect = $"../Screen"

var root_ref = null
## v276：星球五官（HUD 叠加层，跟着星球的屏幕坐标走）
const PlanetFace = preload("res://src/view/planet_face.gd")
var face = null
var tech_panel = null              # 科技树白模（v12，只在经营界面显示）
var starmap_panel = null           # 星图浮层（v49，M 开关）
var vs_label: Label
var vs_band: Panel
var vs_style: StyleBoxFlat
var vs_tween: Tween
var int_p: Label
var int_e: Label
var impact_label: Label
var status_label: Label

# ---- 经营面板 ----
var res_label: Label
var gd_label: Label
var layer_btn: Button
var slot_info_label: Label
var slot_btns: Array = []
var build_btns: Array = []
var build_kinds: Array = []
var upg_btn: Button
var resupply_btn: Button
var left_panel: Panel
var right_panel: Panel
var top_bar: Panel            # 战斗界面顶部状态条（裁决 C：只留这一条 + 底部技能条）
var bottom_bar: Panel
var combat_int_label: Label
var range_label: Label        # 顶栏「距 x.x」三态读数（每帧现算，不缓存）[v6 §1.4 需求 #11]
var skill_box: HBoxContainer  # 底栏按钮行（临时提示期间整体让位，之后原样恢复）
var combat_hint: Label        # 底栏临时提示（2s 后自动回到按钮行）
var combat_hint_t: float = 0.0
var skill_btns: Array = []    # 底部技能条的 5 个按钮（字号每帧按条高反算）
var skill_btn_texts: Array = []   # 各按钮的常态文案（结算态要临时换内容，之后要还原）
var sel_slot: int = 0
var layer_labels: Array = []

# ---- 预警条 ----
var warn_label: Label
var warn_panel: Panel
var engage_btn: Button
var avoid_btn: Button

# ---- 航行界面提示条（v5：这一屏只许有一条 4% 高的底栏，其它面板一律不显示）----
var hint_bar: Panel
var hint_label: Label

# ---- v8 时间线 + 播控条（航行/经营共用）----
var strip: Panel
var tl_track: Panel
var tl_fill: ColorRect
var tl_playhead: ColorRect
var tl_marks: Array = []          # [{node: ColorRect, index: int}]
var tl_scar_labels: Array = []    # 每格一个疤痕文案 Label（v13：未结算 = 空串）
var tl_readout: Label
var tl_next: Label
var spd_label: Label
var spd_down: Button
var spd_up: Button
var engage_early_btn: Button

# ---- 结算面板（v6）：200×108 缓冲 px @ (60,36)，8 行 [art-spec-v6 一.1 / 设计 §5.1] ----
var result_panel: Panel
var absorb_btn: Button = null
var engage_panel = null
var result_labels: Array = []
var result_row_h: float = 0.0

## 科技树白模：由 game_root 在切界面时开关（视图不自己判断当前界面）
func set_tech_visible(on: bool) -> void:
	if tech_panel == null:
		return
	tech_panel.visible = on
	if on:
		# 必须在**每次显示时**提到最前：HUD 自己的面板是在 _ready 后段才加的，
		# 一次性 move_to_front 会被它们压住（渲帧验证过）
		tech_panel.move_to_front()
		tech_panel.root_ref = root_ref
		tech_panel.refresh()
	# 整页时把底部时间条也收起：它是"航行 HUD"，不属于研究页（否则会被它压住/分散注意）
	if strip != null:
		strip.visible = not on

func _build_engage_panel_if_needed() -> void:
	if engage_panel == null:
		build_engage_panel()


## 星图页（v49 白模）：独立浮层，M 开关
func build_starmap_panel() -> void:
	if starmap_panel != null:
		return
	var SP = load("res://src/view/starmap_panel.gd")
	if SP == null:
		return
	starmap_panel = SP.new()
	starmap_panel.root_ref = root_ref
	var lay := CanvasLayer.new()
	lay.name = "StarmapLayer"
	lay.layer = 205
	add_child(lay)
	lay.add_child(starmap_panel)
	starmap_panel.visible = false


func set_starmap_visible(on: bool) -> void:
	if starmap_panel == null:
		build_starmap_panel()
	if starmap_panel == null:
		return
	starmap_panel.root_ref = root_ref
	starmap_panel.visible = on
	if on:
		starmap_panel.move_to_front()
		starmap_panel.refresh()


## 接敌预览页（v37）：独立浮层，game_root 开关
func build_engage_panel() -> void:
	var EP = load("res://src/view/engage_panel.gd")
	engage_panel = EP.new()
	engage_panel.root_ref = root_ref
	var lay := CanvasLayer.new()
	lay.name = "EngageLayer"
	lay.layer = 210
	add_child(lay)
	lay.add_child(engage_panel)
	engage_panel.visible = false


func _build_tech_panel() -> void:
	# v14：默认元素图；P.ELEMENT_TECH_MODE = "grid3x3" 时退回旧的 3×3（回退路径保留一版）
	var panel_path: String = "res://src/view/tech_panel.gd"
	if P.ELEMENT_TECH_MODE == "web20":
		panel_path = "res://src/view/tree_panel.gd"
	elif P.ELEMENT_TECH_MODE == "elements":
		panel_path = "res://src/view/element_panel.gd"
	var TP = load(panel_path)
	if TP == null:
		return
	tech_panel = TP.new()
	tech_panel.root_ref = root_ref
	tech_panel.visible = false
	# 单独一层：HUD 自己的面板/底部条可能在本页之后创建，放同一层会被压在下面
	var tech_layer := CanvasLayer.new()
	tech_layer.name = "TechLayer"
	tech_layer.layer = 200      # 必须高于 HUD 自己的 CanvasLayer，否则底部条会盖在本页上
	add_child(tech_layer)
	tech_layer.add_child(tech_panel)
	# 面板是在 _ready 开头建的（早于 HUD 自己的面板）⇒ 必须提到最前，否则被控制面板/层指示器压住
	tech_panel.move_to_front()

func _ready() -> void:
	_build_engage_panel_if_needed()
	_build_tech_panel()
	add_to_group("hud")
	screen.texture = sub.get_texture()
	_build_ui()
	await get_tree().process_frame
	root_ref = get_tree().get_first_node_in_group("game_root")
	if root_ref != null:
		root_ref.hud_ref = self
		root_ref.cmd_spin(24.0)
		select_default_slot()

## 默认选中当前层的第一个位（避免一进来就选中背面位）
func select_default_slot() -> void:
	for i in range(P.SLOT_COUNT):
		if int(P.SLOT_LAYER[i]) == 0:
			sel_slot = i
			return
	sel_slot = 0

func _build_ui() -> void:
	_build_top_warn()
	_build_left_panel()
	_build_right_panel()
	status_label = _label("双击星球深入 · 右键/ESC 上浮 · 左键拖球 · F 切界面 · Tab 物质/技术页")
	status_label.position = Vector2(16, 690)
	status_label.size = Vector2(900, 24)
	add_child(status_label)

	_build_combat_bars()
	_build_vs_band()
	_build_hint_bar()
	_build_galaxy_strip()
	_build_result_panel()
	_build_planet_face()
	_apply_hud_layout5(P.IFACE_GALAXY)   # 起手在航行界面：只留底部提示条

## 星球五官：单独一层，画在最上面（别被面板压住）
func _build_planet_face() -> void:
	face = PlanetFace.new()
	face.name = "PlanetFace"
	add_child(face)
	face.move_to_front()


## 结算面板：几何的唯一出处是 P.result_panel_rect()（缓冲 px），HUD 只按 hud_scale 放大。
## 色/边照 [art-spec-v6 一.4]：填充 #0E1420 alpha 恒 1.0，外面套 **1px** #2A3448 硬边，
## 缓冲内不用 HUD 那套 2px 描边 + 4px 圆角（180 行高上看不见倒角，只破坏硬边）。
func _build_result_panel() -> void:
	result_panel = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#" + P.HUD_PANEL_COLOR)
	sb.border_color = Color("#" + P.HUD_PANEL_BORDER)
	sb.set_border_width_all(P.RESULT_BORDER_PX)
	sb.set_corner_radius_all(0)
	result_panel.add_theme_stylebox_override("panel", sb)
	result_panel.clip_contents = true
	result_panel.gui_input.connect(_on_result_gui_input)
	add_child(result_panel)
	for i in range(P.RESULT_LINE_COUNT):
		var l := Label.new()
		l.text = ""
		l.clip_text = true
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result_panel.add_child(l)
		result_labels.append(l)
	# v35：结算面板上的「吸收物质」按钮（只有赢了、且还没吸过时才出现）
	absorb_btn = Button.new()
	absorb_btn.text = "吸收物质"
	absorb_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	absorb_btn.pressed.connect(func():
		if root_ref != null:
			root_ref.cmd_absorb()
	)
	absorb_btn.visible = false
	result_panel.add_child(absorb_btn)

	result_panel.visible = false

## 结算面板落位：缓冲矩形 × hud_scale；8 行等分行高（4 的倍数内边距，不出半格）
func _layout_result_panel() -> void:
	var vp: Vector2 = get_viewport().size
	var s: float = P.hud_scale(vp.x)
	var br: Rect2 = P.result_panel_rect()
	result_panel.position = Vector2(br.position.x * s, br.position.y * s)
	result_panel.size = Vector2(br.size.x * s, br.size.y * s)
	var pad: float = P.RESULT_PANEL_PAD * s
	var row: float = (br.size.y - P.RESULT_PANEL_PAD * 2.0) / float(P.RESULT_LINE_COUNT)
	result_row_h = row * s
	var fs: int = int(max(9.0, result_row_h * 0.46))
	for i in range(result_labels.size()):
		var l: Label = result_labels[i]
		l.position = Vector2(pad, pad + row * s * float(i))
		l.size = Vector2(br.size.x * s - pad * 2.0, row * s)
		l.add_theme_font_size_override("font_size", fs if i > 0 else int(fs * 1.25))
		l.modulate = Color("#" + P.RESULT_TEXT_BRIGHT) if i == 0 else Color("#" + P.RESULT_TEXT_DIM)

## 点面板任意处 = 关面板（面板期唯一合法输入）
func _on_result_gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		if root_ref != null:
			root_ref.cmd_close_result()

## 航行界面提示条：与战斗底栏同一套锚点/高度（4% 屏高），因为它俩都坐在同一条底边上
func _build_hint_bar() -> void:
	hint_bar = _mk_panel(Rect2())
	hint_bar.clip_contents = true
	# 锚点先按「播控条之上那一条」占位；真实高度每帧在 _layout_galaxy_strip 里按 P 的
	# 同一个公式重算（矮屏时播控条会被 MIN_H 顶高，锚点必须跟着动才不叠）
	hint_bar.anchor_top = 1.0 - P.GALAXY_STRIP_FRAC - P.HUD_BAR_FRAC
	hint_bar.anchor_right = 1.0
	hint_bar.anchor_bottom = 1.0 - P.GALAXY_STRIP_FRAC
	hint_bar.offset_left = 0.0
	hint_bar.offset_top = 0.0
	hint_bar.offset_right = 0.0
	hint_bar.offset_bottom = 0.0
	hint_label = Label.new()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.anchor_right = 1.0
	hint_label.anchor_bottom = 1.0
	hint_label.offset_left = P.HUD_PANEL_MARGIN
	hint_label.offset_top = 0.0
	hint_label.offset_right = -P.HUD_PANEL_MARGIN
	hint_label.offset_bottom = 0.0
	hint_label.clip_text = true
	hint_bar.add_child(hint_label)

## v8 时间线 + 播控条：上排「第 N 年 / 共 60 年 ｜ 下一场 … ｜ ×1.0 −/+ ｜ 主动迎敌」，
## 下排一条通栏年轴（四个遭遇刻度 + 播放头）。**美术留给制作人**：这里只用 Panel/Label/Button
## 三件套、没有一行自绘，改样式不用碰逻辑；几何唯一出处是 P.galaxy_* ，HUD 只照着算。
func _build_galaxy_strip() -> void:
	strip = _mk_panel(Rect2())
	strip.name = "GalaxyStrip"
	strip.clip_contents = true
	# ---- 年轴（轨道 / 已过年份 / 刻度 / 播放头）----
	tl_track = Panel.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#" + P.HUD_PANEL_BORDER)
	tsb.set_border_width_all(0)
	tsb.set_corner_radius_all(0)
	tl_track.add_theme_stylebox_override("panel", tsb)
	tl_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(tl_track)
	tl_fill = ColorRect.new()
	tl_fill.color = _col(P.HUD_RANGE_OK, 0.55)     # 已过年份 = 我方青（同一份色相预算）
	tl_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(tl_fill)
	for i in range(P.ENCOUNTER_COUNT):
		var mk := ColorRect.new()
		mk.name = "Mark%d" % i
		mk.color = _col(P.timeline_mark_color("future"))
		mk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(mk)
		tl_marks.append({"node": mk, "index": i})
		# 疤痕文案（v13）：贴在刻度**右侧**、年轴那一行内。轴下方的留白只有 9px（720p），
		# 塞不下 13px 字；轴这一行除了 4 个窄刻度全是空的，是唯一一条横向空白带。
		var sl := Label.new()
		sl.name = "Scar%d" % i
		sl.text = ""
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sl.clip_text = true
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(sl)
		tl_scar_labels.append(sl)
	tl_playhead = ColorRect.new()
	tl_playhead.color = _col(P.RESULT_TEXT_BRIGHT)
	tl_playhead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(tl_playhead)
	# ---- 上排信息与控件 ----
	tl_readout = _strip_label(HORIZONTAL_ALIGNMENT_LEFT)
	tl_next = _strip_label(HORIZONTAL_ALIGNMENT_LEFT)
	spd_label = _strip_label(HORIZONTAL_ALIGNMENT_CENTER)
	spd_down = _strip_btn("−")
	spd_down.pressed.connect(func(): _on_speed_step(-1))
	spd_up = _strip_btn("+")
	spd_up.pressed.connect(func(): _on_speed_step(1))
	engage_early_btn = _strip_btn("主动迎敌")
	engage_early_btn.pressed.connect(_on_engage_early)

## 条内标签：单行、超长裁剪（这一条只有 8.5% 屏高，换行会顶穿）
func _strip_label(align: int) -> Label:
	var l := Label.new()
	l.text = ""
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(l)
	return l

func _strip_btn(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	strip.add_child(b)
	return b

func _col(hex: String, a: float = 1.0) -> Color:
	var c: Color = Color("#" + hex)
	c.a = a
	return c

## 摆位：每帧算一次（窗口尺寸/矮屏 MIN_H 都可能变）。子节点坐标是**条内局部坐标**。
func _layout_galaxy_strip() -> void:
	if strip == null or root_ref == null:
		return
	var vp: Vector2 = get_viewport().size
	var r: Rect2 = P.galaxy_strip_rect(vp.x, vp.y)
	strip.position = r.position
	strip.size = r.size
	var w: float = r.size.x
	var h: float = r.size.y
	var z: Array = P.GALAXY_STRIP_ZONES
	var tz: Array = P.GALAXY_TRACK_ZONES
	# 提示条跟着播控条真实高度上移（MIN_H 顶高时也不会叠）
	var hh: float = h / maxf(vp.y, 1.0)
	hint_bar.anchor_top = 1.0 - hh - P.HUD_BAR_FRAC
	hint_bar.anchor_bottom = 1.0 - hh
	# 经营界面的状态行原来是绝对像素 690（贴底），现在要让到播控条之上
	if status_label != null and root_ref.is_manage_view():
		status_label.position.y = maxf(r.position.y - 34.0, 0.0)
	# 上排：占条高上部 52%
	var row_y: float = h * 0.02
	var row_h: float = h * 0.50
	var fs: int = int(max(9.0, h * 0.30))
	tl_readout.position = Vector2(w * float(z[0]), row_y)
	tl_readout.size = Vector2(w * (float(z[1]) - float(z[0])), row_h)
	tl_next.position = Vector2(w * float(z[2]), row_y)
	tl_next.size = Vector2(w * (float(z[3]) - float(z[2])), row_h)
	var spd_w: float = w * (float(z[5]) - float(z[4]))
	var btn_w: float = spd_w * 0.22
	var btn_h: float = row_h * 0.86
	spd_down.position = Vector2(w * float(z[4]), row_y + (row_h - btn_h) * 0.5)
	spd_down.size = Vector2(btn_w, btn_h)
	spd_label.position = Vector2(w * float(z[4]) + btn_w, row_y)
	spd_label.size = Vector2(spd_w - btn_w * 2.0, row_h)
	spd_up.position = Vector2(w * float(z[4]) + spd_w - btn_w, row_y + (row_h - btn_h) * 0.5)
	spd_up.size = Vector2(btn_w, btn_h)
	engage_early_btn.position = Vector2(w * float(z[6]), row_y + (row_h - btn_h) * 0.5)
	engage_early_btn.size = Vector2(w * (float(z[7]) - float(z[6])), btn_h)
	for l in [tl_readout, tl_next, spd_label]:
		(l as Label).add_theme_font_size_override("font_size", fs)
	for b in [spd_down, spd_up, engage_early_btn]:
		(b as Button).add_theme_font_size_override("font_size", fs)
	# 下排：通栏年轴（轨高 = 条高 18%，至少 5px）
	var track_h: float = maxf(h * 0.18, 5.0)
	var track_y: float = h * 0.66
	var tx0: float = w * float(tz[0])
	var tx1: float = w * float(tz[1])
	tl_track.position = Vector2(tx0, track_y)
	tl_track.size = Vector2(tx1 - tx0, track_h)
	tl_fill.position = Vector2(tx0, track_y)
	tl_fill.size = Vector2(0.0, track_h)
	# 播放头：竖条比轨道高 3 倍，**垂直居中**（只设 x 不设 y 会从条顶一路拖下来，看帧逮到）
	var ph_h: float = track_h * 3.0
	tl_playhead.size = Vector2(3.0, ph_h)
	tl_playhead.position.y = track_y + (track_h - ph_h) * 0.5
	var mark_w: float = 3.0
	var mark_h: float = track_h * 2.2
	for mk in tl_marks:
		var node: ColorRect = mk["node"]
		node.size = Vector2(mark_w, mark_h)
		node.position = Vector2(tx0, track_y + (track_h - mark_h) * 0.5)
	# 疤痕文案（v13）：x 每帧跟着刻度走（见 _update_galaxy_strip），这里只定 y / 宽 / 字号
	var scar_h: float = maxf(track_h * 1.6, 10.0)
	var scar_fs: int = int(max(9.0, track_h * 1.05))
	for sl in tl_scar_labels:
		var lbl: Label = sl
		lbl.position.y = track_y + (track_h - scar_h) * 0.5
		lbl.size = Vector2(w * P.TRACK_SCAR_LABEL_W, scar_h)
		lbl.add_theme_font_size_override("font_size", scar_fs)

## 更新条内容：只读 root_ref.timeline()，一个数都不自己算（年/状态/剩余全由 sim 给）
func _update_galaxy_strip() -> void:
	if strip == null or root_ref == null or not strip.visible:
		return
	var vp: Vector2 = get_viewport().size
	var tl: Dictionary = root_ref.timeline()
	var now: float = float(tl["now"])
	var span: float = maxf(float(tl["span"]), 1e-6)
	var tx0: float = vp.x * float(P.GALAXY_TRACK_ZONES[0]) - strip.position.x
	var now_x: float = P.galaxy_year_x(now, vp.x) - strip.position.x
	# 已过年份
	tl_fill.size = Vector2(maxf(now_x - tx0, 0.0), tl_fill.size.y)
	# 播放头（钳在轴内，别飘出条外）
	var ph_x: float = clampf(now_x, tx0, strip.size.x - 3.0)
	tl_playhead.position.x = ph_x - 1.5
	# 四个刻度：状态由 sim 给（done / next / pending / future）
	var marks: Array = tl["marks"]
	for i in range(tl_marks.size()):
		var mk: Dictionary = tl_marks[i]
		var st: Dictionary = {}
		for m in marks:
			if int(m["index"]) == int(mk["index"]):
				st = m
		if st.is_empty():
			continue
		var node: ColorRect = mk["node"]
		var mark_x: float = P.galaxy_year_x(float(st["year"]), vp.x) - strip.position.x
		node.position.x = mark_x - 1.5
		var color_state: String = String(st["state"])
		var scar: Label = tl_scar_labels[i]
		if bool(st.get("fired", false)):
			# 时间线疤痕（v12）：打过的那格按战绩上色，而不是一律灰
			var res: int = int(st.get("result", P.BATTLE_NONE))
			color_state = P.battle_scar_state(res)
			# v13 文案：结果 + 战果 RP（格式的唯一出处是 P.battle_scar_text）
			var got: float = float(st.get("rp", 0.0))
			scar.text = P.battle_scar_text(res, got)
			scar.add_theme_color_override("font_color",
				_col(P.timeline_mark_color(color_state)))
			scar.position.x = mark_x + 4.0
		else:
			scar.text = ""
		node.color = _col(P.timeline_mark_color(color_state))
		node.visible = float(st["year"]) <= span
		scar.visible = node.visible and scar.text != ""
	# 文案
	tl_readout.text = "第 %.1f / %d 年" % [now, int(span)]
	var nxt: int = int(tl["next_index"])
	if nxt >= 0:
		# ⚠️ 不剧透：这里**不能**用 P.ENCOUNTER_NAMES——那等于提前告诉玩家下一个是谁
		tl_next.text = "下一场：%s · 第 %d 年 · 还剩 %.1f 年" % [
			P.ENCOUNTER_HIDDEN_LABEL, int(tl["next_year"]), float(tl["remaining"])]
		if bool(tl["decide_open"]):
			tl_next.text += " ｜ 抉择窗 %.1f 年" % float(tl["decide_left"])
	else:
		tl_next.text = "四场遭遇已全部结算"
	spd_label.text = P.scale_label(float(tl["scale"]))
	spd_down.disabled = float(tl["scale"]) <= P.TIME_SCALE_MIN + 1e-6
	spd_up.disabled = float(tl["scale"]) >= P.TIME_SCALE_MAX - 1e-6
	var can: bool = root_ref.can_engage_early()
	engage_early_btn.disabled = not can
	if can:
		engage_early_btn.text = "主动迎敌"
	elif nxt < 0:
		engage_early_btn.text = "主动迎敌（已结束）"
	elif root_ref.timeline_combat():
		engage_early_btn.text = "主动迎敌（交战中）"
	else:
		engage_early_btn.text = "主动迎敌（不可用）"

## 倍率步进（键盘 −/=/＋ 与按钮同一入口）
func _on_speed_step(dir: int) -> void:
	if root_ref == null:
		return
	root_ref.cmd_time_scale_step(dir)
	_refresh()

## 主动迎敌：立刻开打下一场，跳过剩余等待
func _on_engage_early() -> void:
	if root_ref == null:
		return
	var r: Dictionary = root_ref.cmd_engage_early()
	if not bool(r["ok"]) and root_ref.is_manage_view():
		set_status("不能主动迎敌：" + String(r["reason"]))
	_refresh()

## 顶带 VS 字幕（v7）——屏幕空间，**三界面通用**。
## 为什么不再挂在 top_bar 里：top_bar 只在战斗界面可见，而接敌定格那一刻还在航行界面，
## 挂在里面等于永远不播（v6 的真实状态：hud.show_vs 全仓零调用点）。
## 底色按界面给：航行界面顶带没有别的条垫底，纯文字压在星空上读不出来 ⇒ 不透明板；
## 战斗界面本来就有一条同位置的顶栏，再盖一块不透明板会把 INT 读数一起吃掉 ⇒ 透明板。
func _build_vs_band() -> void:
	vs_band = Panel.new()
	vs_band.name = "VsBand"
	vs_band.anchor_right = 1.0
	vs_band.anchor_bottom = P.HUD_BAR_FRAC
	vs_band.offset_left = 0.0
	vs_band.offset_top = 0.0
	vs_band.offset_right = 0.0
	vs_band.offset_bottom = 0.0
	vs_band.clip_contents = true          # 缩放中的字样绝不越出条外
	vs_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs_style = _panel_style()
	vs_band.add_theme_stylebox_override("panel", vs_style)
	vs_band.visible = false
	add_child(vs_band)
	vs_label = Label.new()
	vs_label.text = ""
	vs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vs_label.anchor_right = 1.0
	vs_label.anchor_bottom = 1.0
	vs_label.offset_left = P.HUD_PANEL_MARGIN
	vs_label.offset_top = 0.0
	vs_label.offset_right = -P.HUD_PANEL_MARGIN
	vs_label.offset_bottom = 0.0
	vs_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs_label.scale = Vector2(0.1, 0.1)
	vs_label.modulate = Color(1, 1, 1, 0)
	vs_band.add_child(vs_label)

## 顶带底色：航行界面不透明（要有底才压得住星空），战斗界面透明（顶栏自己已经是板）
func _set_vs_backdrop(opaque: bool) -> void:
	if vs_style == null:
		return
	var c: Color = Color("#" + P.HUD_PANEL_COLOR)
	c.a = 1.0 if opaque else 0.0
	vs_style.bg_color = c

## 字样落位：航行界面占满整条（居中），战斗界面只占**右半条**。
## 为什么战斗要让位：顶栏左半是 `combat_int_label`（含「界面切换中…」这类长文案），
## 居中的 VS 会正压在它上面（v7 渲帧逮到：两串字叠成一团）。
## 左标签的右边界就是 0.5 ⇒ 右半条按构造不可能撞上，不用靠猜宽度。
func _layout_vs_label(center: bool) -> void:
	if vs_label == null:
		return
	vs_label.anchor_left = 0.0 if center else 0.5
	vs_label.anchor_right = 1.0
	vs_label.pivot_offset = vs_label.size * 0.5

## 播一次 VS：「星舵  VS  拾荒星」。文案由 P.vs_line() 给，HUD 只负责放。
func show_vs_text(t: String) -> void:
	if vs_label == null:
		return
	var in_galaxy: bool = root_ref == null or root_ref.iface_code() == P.IFACE_GALAXY
	vs_label.text = t
	vs_label.modulate = Color(1, 1, 1, 1)
	vs_label.scale = Vector2(0.1, 0.1)
	_layout_vs_label(in_galaxy)
	vs_band.visible = true
	_set_vs_backdrop(in_galaxy)
	if vs_tween != null and vs_tween.is_valid():
		vs_tween.kill()
	vs_tween = create_tween()
	var grow: PropertyTweener = vs_tween.tween_property(
		vs_label, "scale", Vector2(1.2, 1.2), 0.35)
	grow.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	vs_tween.tween_property(vs_label, "scale", Vector2(1.0, 1.0), 0.20)
	vs_tween.tween_property(vs_label, "modulate", Color(1, 1, 1, 0), 0.50).set_delay(0.80)
	vs_tween.tween_callback(_hide_vs_band)

## 兼容 v6 的两参数版（= show_vs_text(a + "  VS  " + b)）
func show_vs(a: String, b: String) -> void:
	show_vs_text(a + "  VS  " + b)

func hide_vs() -> void:
	if vs_tween != null and vs_tween.is_valid():
		vs_tween.kill()
	_hide_vs_band()

func _hide_vs_band() -> void:
	if vs_band != null:
		vs_band.visible = false
	if vs_label != null:
		vs_label.modulate = Color(1, 1, 1, 0)

## 战斗界面的两块条（裁决 C）：顶部状态条 + 底部技能条，**贴着屏幕上下边缘**，
## 只能坐在战斗框之外那 30 px 里，所以两端都是 7 逻辑 px 高（=28 实像素 @1280×720）
func _build_combat_bars() -> void:
	# ⚠️ 用**锚点**摆，不用绝对像素：窗口尺寸 / moviewriter 分辨率 / 拉伸模式怎么变都贴着边缘，
	#    高度恒为屏高 × HUD_BAR_FRAC（4% < 战斗框上下留白 4.1667% ⇒ 恒不相交）
	top_bar = _mk_panel(Rect2())
	top_bar.clip_contents = true          # 条内的东西（含进场 VS 字样缩放）绝不越界
	top_bar.anchor_right = 1.0
	top_bar.anchor_bottom = P.HUD_BAR_FRAC
	top_bar.offset_left = 0.0
	top_bar.offset_top = 0.0
	top_bar.offset_right = 0.0
	top_bar.offset_bottom = 0.0
	combat_int_label = _label("")
	combat_int_label.anchor_right = 0.5
	combat_int_label.anchor_bottom = 1.0
	combat_int_label.offset_left = P.HUD_PANEL_MARGIN
	combat_int_label.offset_top = 0.0
	combat_int_label.offset_right = -P.HUD_PANEL_MARGIN
	combat_int_label.offset_bottom = 0.0
	combat_int_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_bar.add_child(combat_int_label)
	# 进场「VS」字样：v7 起搬到**屏幕空间顶带**（_build_vs_band），不再挂在 top_bar 里。
	# 理由见 _build_vs_band 顶部注释：top_bar 只在战斗界面可见，接敌定格那一刻还在航行界面。

	# 球心距读数：**追加**在左标签之后（左标签内容一项不删），独立 Label 才能单独上色
	range_label = Label.new()
	range_label.text = ""
	range_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	range_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	range_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	range_label.anchor_top = 0.0
	range_label.anchor_bottom = 0.0     # 位置/尺寸每帧按「左标签实测宽度」给（不用锚点）
	range_label.offset_top = 0.0
	range_label.offset_bottom = 0.0
	range_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(range_label)

	bottom_bar = _mk_panel(Rect2())
	bottom_bar.clip_contents = true
	bottom_bar.anchor_top = 1.0 - P.HUD_BAR_FRAC
	bottom_bar.anchor_right = 1.0
	bottom_bar.anchor_bottom = 1.0
	bottom_bar.offset_left = 0.0
	bottom_bar.offset_top = 0.0
	bottom_bar.offset_right = 0.0
	bottom_bar.offset_bottom = 0.0
	var hb := HBoxContainer.new()
	hb.anchor_right = 1.0
	hb.anchor_bottom = 1.0
	hb.offset_left = P.HUD_PANEL_MARGIN
	hb.offset_top = 2.0
	hb.offset_right = -P.HUD_PANEL_MARGIN
	hb.offset_bottom = -2.0
	hb.add_theme_constant_override("separation", 8)
	bottom_bar.add_child(hb)
	skill_box = hb
	# 底栏临时提示：占满整条，只在有 hint 时显形（按钮行同时让位）
	combat_hint = Label.new()
	combat_hint.text = ""
	combat_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combat_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	combat_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	combat_hint.clip_text = true
	combat_hint.anchor_right = 1.0
	combat_hint.anchor_bottom = 1.0
	combat_hint.offset_left = P.HUD_PANEL_MARGIN
	combat_hint.offset_top = 0.0
	combat_hint.offset_right = -P.HUD_PANEL_MARGIN
	combat_hint.offset_bottom = 0.0
	combat_hint.visible = false
	bottom_bar.add_child(combat_hint)
	# 底栏只放 4 个**手段** + 切界面：条高 7.2 缓冲 px 放不下 12×12 图标 ⇒ 本轮纯文字标签，
	# 图标留给战场施放标记 [art-spec-v6 一条待裁决 / v6 §5.1]
	_mk_skill_btn(hb, "弹弓 (Space)", _on_attack)
	_mk_skill_btn(hb, "狂顶 (F)", _on_slam)
	_mk_skill_btn(hb, "轰炸 (K)", _on_bombard)
	_mk_skill_btn(hb, "修补 (L)", _on_repair)
	_mk_skill_btn(hb, "突进 (右键)", _on_toggle_interface)

## 技能条按钮：高度吃满条高，5 个均分；字号由 _apply_hud_layout 每帧按条高反算
func _mk_skill_btn(parent: HBoxContainer, t: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(110, 0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	parent.add_child(b)
	skill_btns.append(b)
	skill_btn_texts.append(t)

## 布局切换的唯一入口（HUD 与断言同用 P.hud_layout5）
## v5：从 bool 改界面码 —— 三界面化后 `not in_combat` 会把航行界面误判成经营界面，
##     整套左右面板会糊在银河上（这类"少一个分支"的 bug 只能靠编号制堵死）
func _apply_hud_layout5(iface: int) -> void:
	var vp: Vector2 = get_viewport().size
	var L: Dictionary = P.hud_layout5(iface, vp.x, vp.y)
	left_panel.visible = bool(L["left_visible"])
	right_panel.visible = bool(L["right_visible"])
	top_bar.visible = bool(L["top_visible"])
	bottom_bar.visible = bool(L["bottom_visible"])
	hint_bar.visible = bool(L["hint_visible"])
	# v8：时间线/播控条在航行与经营都在（调速是全局动作），战斗界面整条收掉
	if strip != null:
		strip.visible = bool(L["strip_visible"])
		if strip.visible:
			_layout_galaxy_strip()
	# 世界区零遮挡：战斗界面连底部提示行都收掉（提示都在技能条的按钮上）
	status_label.visible = (iface == P.IFACE_MANAGE)
	# 字号跟着条的**实际高度**走（1280 下 28.8 px → 字号 17；640 下 14.4 → 字号 9）
	var fs: int = int(max(9.0, top_bar.size.y * 0.60))
	combat_int_label.add_theme_font_size_override("font_size", fs)
	range_label.add_theme_font_size_override("font_size", fs)
	var bfs: int = int(max(9.0, bottom_bar.size.y * 0.55))
	combat_hint.add_theme_font_size_override("font_size", bfs)
	for b in skill_btns:
		(b as Button).add_theme_font_size_override("font_size", bfs)
	if hint_bar.visible:
		hint_label.add_theme_font_size_override("font_size",
			int(max(9.0, hint_bar.size.y * 0.55)))
	# VS 顶带：字号跟条高走，缩放支点必须在正中（否则字样从左边抽出来）
	if vs_label != null:
		vs_label.add_theme_font_size_override("font_size", fs)
		vs_label.pivot_offset = vs_label.size * 0.5
	# 界面切了 ⇒ 顶带底色与落位跟着换（接敌时在航行界面不透明+居中，切进战斗要
	# 变透明并让到右半条，不能吃 INT 读数、也不能跟左半状态文案叠字）
	if vs_band != null and vs_band.visible:
		_set_vs_backdrop(iface == P.IFACE_GALAXY)
		_layout_vs_label(iface == P.IFACE_GALAXY)

## 顶部预警条：遭遇前 3 GD 出现，**任意层都能看到**；迎战 / 规避二选一 [§4.1]
## 高度压在 y=4..46（缓冲 0–11 行）：不压 L0 球顶（缓冲 42 行起）、不压任何位标记（≥120 行）
func _build_top_warn() -> void:
	var vw: float = get_viewport().size.x
	var p := Panel.new()
	p.position = Vector2(vw * P.HUD_SAFE_L, 4.0)
	p.size = Vector2(vw * (P.HUD_SAFE_R - P.HUD_SAFE_L), 42.0)
	p.add_theme_stylebox_override("panel", _panel_style())
	add_child(p)
	warn_panel = p
	warn_label = _label("")
	warn_label.position = Vector2(p.position.x + P.HUD_PANEL_MARGIN, 8.0)
	warn_label.size = Vector2(p.size.x - P.HUD_PANEL_MARGIN * 2.0, 18.0)
	add_child(warn_label)
	engage_btn = Button.new()
	engage_btn.text = "迎战"
	engage_btn.position = Vector2(p.position.x + p.size.x * 0.5 - 86.0, 28.0)
	engage_btn.size = Vector2(80, 16)
	engage_btn.pressed.connect(_on_engage)
	add_child(engage_btn)
	avoid_btn = Button.new()
	avoid_btn.text = "规避"
	avoid_btn.position = Vector2(p.position.x + p.size.x * 0.5 + 6.0, 28.0)
	avoid_btn.size = Vector2(80, 16)
	avoid_btn.pressed.connect(_on_avoid)
	add_child(avoid_btn)
	p.visible = false
	warn_label.visible = false
	engage_btn.visible = false
	avoid_btn.visible = false

## 面板样式：**完全不透明**（alpha=1）+ 描边
## 缺陷 1 根因：默认 Panel 样式是半透明灰，叠在金色球面上被染成土黄；alpha 必须写死 1.0
func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#" + P.HUD_PANEL_COLOR)      # #0E1420，alpha = 1.0
	sb.border_color = Color("#" + P.HUD_PANEL_BORDER)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	return sb

## 摆一块面板：位置/尺寸**只从 P.hud_*_panel_rect 取**（HUD 与断言同一条公式）
func _mk_panel(r: Rect2) -> Panel:
	var p := Panel.new()
	p.position = r.position
	p.size = r.size
	p.add_theme_stylebox_override("panel", _panel_style())
	add_child(p)
	return p

## 面板内可用宽度（去掉左右内边距各 HUD_PANEL_MARGIN）
func _inner_w(r: Rect2) -> float:
	return r.size.x - P.HUD_PANEL_MARGIN * 2.0

func _build_left_panel() -> void:
	var vw: float = get_viewport().size.x
	var r: Rect2 = P.hud_left_panel_rect(vw, 58.0, 270.0)
	left_panel = _mk_panel(r)
	var vb := VBoxContainer.new()
	# ⚠️ VBox 必须**挂在面板里**：战斗界面靠 panel.visible=false 一次性藏掉整块（裁决 C）
	vb.position = Vector2(P.HUD_PANEL_MARGIN, P.HUD_PANEL_MARGIN)
	vb.size = Vector2(_inner_w(r), r.size.y - P.HUD_PANEL_MARGIN * 2.0)
	vb.add_theme_constant_override("separation", 6)
	left_panel.add_child(vb)
	vb.add_child(_label("星舵 · 控制面板"))
	var s1 := _slider("轴倾角°", 0, 90, 23.5)
	(s1["sl"] as HSlider).value_changed.connect(_on_tilt)
	vb.add_child(s1["hb"])
	var s2 := _slider("自转h", 4, 96, 24)
	(s2["sl"] as HSlider).value_changed.connect(_on_spin)
	vb.add_child(s2["hb"])
	var s3 := _slider("弹力", 0.4, 0.95, 0.6)
	(s3["sl"] as HSlider).step = 0.01
	(s3["sl"] as HSlider).value_changed.connect(_on_bounce)
	vb.add_child(s3["hb"])
	var hb := HBoxContainer.new()
	var b_atk := Button.new(); b_atk.text = "攻击 (Space)"
	b_atk.custom_minimum_size = Vector2(150, 26)
	b_atk.pressed.connect(_on_attack)
	var b_slam := Button.new(); b_slam.text = "狂顶 (F)"
	b_slam.custom_minimum_size = Vector2(150, 26)
	b_slam.pressed.connect(_on_slam)
	hb.add_child(b_atk); hb.add_child(b_slam)
	vb.add_child(hb)
	int_p = _label("我方 INT: 100")
	int_e = _label("敌方 INT: —")
	trait_label = _label("")
	trait_label.visible = false
	trait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	impact_label = _label("顶墙冲击: 0")
	vb.add_child(int_p); vb.add_child(int_e); vb.add_child(impact_label)

func _build_right_panel() -> void:
	var vw: float = get_viewport().size.x
	var r: Rect2 = P.hud_right_panel_rect(vw, 58.0, 640.0)
	right_panel = _mk_panel(r)
	var iw: float = _inner_w(r)
	var vb := VBoxContainer.new()
	vb.position = Vector2(P.HUD_PANEL_MARGIN, P.HUD_PANEL_MARGIN)
	vb.size = Vector2(iw, r.size.y - P.HUD_PANEL_MARGIN * 2.0)
	vb.add_theme_constant_override("separation", 6)
	right_panel.add_child(vb)

	# 层指示器（4 段，恒在屏幕空间 / 不随拖球动）[art-spec §五]
	vb.add_child(_label("层指示器（双击深入 / 右键上浮）"))
	for i in range(P.MGMT_LAYER_COUNT):
		var l := _label(String(P.MGMT_LAYER_NAMES[i]))
		layer_labels.append(l)
		vb.add_child(l)

	layer_btn = Button.new()
	layer_btn.text = "突进 (右键)"
	layer_btn.custom_minimum_size = Vector2(iw, 28)
	layer_btn.pressed.connect(_on_toggle_interface)
	vb.add_child(layer_btn)

	res_label = _label("M 0 / E 0 / P 0 / I 0 / RP 0")
	gd_label = _label("可施工剩 0.0 年 · 遭遇 0/4")
	vb.add_child(res_label)
	vb.add_child(gd_label)

	vb.add_child(_label("10 个建造位（按层锁类型）"))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	for i in range(P.SLOT_COUNT):
		var b := Button.new()
		b.text = "位%d" % (i + 1)                 # 只放短号，长描述进 slot_info_label（避免按钮内裁字）
		b.custom_minimum_size = Vector2(68, 26)
		b.pressed.connect(_on_slot.bind(i))
		grid.add_child(b)
		slot_btns.append(b)
	vb.add_child(grid)

	slot_info_label = _label("选中：位1")
	vb.add_child(slot_info_label)
	eta_label = _label("")
	eta_label.visible = false
	vb.add_child(eta_label)

	# v122：两列布局（每行两个），6 种建筑都能放得下
	var rows: Array = [
		[P.B_RING, P.B_SHIELD],
		[P.B_POWER, P.B_MINE],
		[P.B_BEACON, P.B_OCCULT],
	]
	for pair in rows:
		var hb := HBoxContainer.new()
		for kd in pair:
			_mk_build_btn(hb, int(kd))
		vb.add_child(hb)

	upg_btn = Button.new()
	upg_btn.text = "升级选中位 (U)"
	upg_btn.custom_minimum_size = Vector2(iw, 28)
	upg_btn.pressed.connect(_on_upgrade)
	vb.add_child(upg_btn)

	# 缺陷 4：L1 独占动作 —— 补给装填（每局 1 次，下场战斗开局 E +60），用完置灰
	resupply_btn = Button.new()
	resupply_btn.text = "补给装填"
	resupply_btn.custom_minimum_size = Vector2(iw, 28)
	resupply_btn.pressed.connect(_on_resupply)
	vb.add_child(resupply_btn)
	vb.add_child(_label("F 切界面 · Tab 物质页 · 1–0 或点标记选位 · U 升级\nL3 点矿塔位可深层钻探"))

func _mk_build_btn(parent: HBoxContainer, kind: int) -> void:
	var b := Button.new()
	b.text = str(P.BUILDINGS[kind]["name"])
	b.custom_minimum_size = Vector2(140, 26)
	b.pressed.connect(_on_build.bind(kind))
	parent.add_child(b)
	build_btns.append(b)
	build_kinds.append(kind)

## 所有 HUD 文字都开自动换行：宁可折行，也不许被面板右边缘裁掉（缺陷 1 ③）
func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _slider(t: String, mn: float, mx: float, val: float) -> Dictionary:
	var hb := HBoxContainer.new()
	var lab := Label.new(); lab.text = t; lab.custom_minimum_size = Vector2(64, 0)
	var sl := HSlider.new()
	sl.min_value = mn; sl.max_value = mx; sl.value = val
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(lab); hb.add_child(sl)
	return {"hb": hb, "sl": sl}

# ---------------- HUD 只发指令 ----------------
func _on_tilt(v): if root_ref: root_ref.cmd_tilt(v)
func _on_spin(v): if root_ref: root_ref.cmd_spin(v)
func _on_bounce(v): if root_ref: root_ref.cmd_bounce(v)
func _on_attack(): if root_ref: root_ref.cmd_attack()
func _on_slam(): if root_ref: root_ref.cmd_slam()
func _on_bombard(): if root_ref: root_ref.cmd_bombard()
func _on_repair(): if root_ref: root_ref.cmd_repair()

## 关结算面板（底栏第 1 格「继续」/ 点面板 / Enter 都走这一条）
func _on_close_result():
	if root_ref: root_ref.cmd_close_result()

func _on_toggle_interface():
	if root_ref and not root_ref.cmd_toggle_interface():
		set_status("界面切换中，不可取消")

func _on_engage():
	if root_ref:
		root_ref.cmd_engage()

func _on_avoid():
	if root_ref:
		root_ref.cmd_avoid()

func _on_slot(i: int):
	select_slot(i)

## 缺陷 5：点击位标记（鼠标）与键盘 1–0 都走这一个入口；位不在本层则提示不打转
func select_slot(i: int) -> void:
	if i < 0 or i >= P.SLOT_COUNT:
		return
	var cur: int = 0
	if root_ref != null and root_ref.mgmt != null:
		cur = root_ref.mgmt.layer_index()
	if int(P.SLOT_LAYER[i]) != cur:
		set_status("位%d 在 L%d，当前是 L%d（先钻/浮到那层）" % [i + 1, int(P.SLOT_LAYER[i]), cur])
		return
	sel_slot = i
	if root_ref != null and root_ref.mgmt != null:
		root_ref.mgmt.set_selected_slot(i)
	_refresh()

## 缺陷 4：L1 独占动作 —— 补给装填（每局 1 次，下场战斗开局 E +60）
func _on_resupply():
	if root_ref == null:
		return
	var r: Dictionary = root_ref.cmd_resupply()
	if bool(r["ok"]):
		set_status("补给已装填：下一场战斗开局 E +%d" % int(r["energy"]))
	else:
		set_status("不能装填：" + String(r["reason"]))
	_refresh()

func _on_build(kind: int):
	if root_ref == null:
		return
	var r: Dictionary = root_ref.cmd_build(sel_slot, kind)
	if not bool(r["ok"]):
		set_status("不能建造：" + String(r["reason"]))
	_refresh()

func _on_upgrade():
	if root_ref == null:
		return
	var r: Dictionary = root_ref.cmd_upgrade(sel_slot)
	if not bool(r["ok"]):
		set_status("不能升级：" + String(r["reason"]))
	_refresh()

func _unhandled_input(event):
	if root_ref == null:
		return
	if root_ref.is_transitioning():
		return
	# v154：开局选母星期间，键盘不接管（否则 Tab/空格会操作到下面的界面）
	if root_ref.has_method("is_building_start") and root_ref.is_building_start():
		return
	var iface: int = root_ref.iface_code()
	if event is InputEventKey and event.pressed:
		# 结算面板未关：只有「继续」一个键有效，其余一律吞掉（打完不许还能下令）[v6 §6.2]
		if root_ref.result_open():
			if event.keycode == KEY_ENTER or event.keycode == KEY_SPACE or event.keycode == KEY_ESCAPE:
				_on_close_result()
			return
		# v33 定稿：**Tab = 打开/关闭那个页面**（物质页 / 后期技术页），不切界面
		if event.keycode == KEY_TAB and root_ref.has_method("toggle_tree"):
			root_ref.toggle_tree()
			return
		# F = 切界面（原来 Tab 干的活，挪到 F；界面上按钮/提示同步改）
		if event.keycode == KEY_G and root_ref.has_method("cmd_call_aid"):
			var ar: Dictionary = root_ref.cmd_call_aid()
			if bool(ar.get("ok", false)):
				set_hint("友军火力：敌方 −%d 生命（盟约剩 %d）" % [int(ar.get("damage", 0)), int(ar.get("alliances", 0))])
			else:
				set_hint(String(ar.get("reason", "叫不来援军")))
			return
		if event.keycode == KEY_F:
			_on_toggle_interface()
			return
		# v49：M = 星图（独立浮层，不开界面、不抢别的键）
		# v100：B = 换内核（第三层）
		if event.keycode == KEY_B and root_ref.has_method("set_core"):
			var order2: Array = ["core", "rock", "water", "metal", "ice"]
			var st4: Dictionary = root_ref.structure_state()
			var at2: int = order2.find(String(st4.get("core", "")))
			var nxt2: String = String(order2[(at2 + 1) % order2.size()])
			if root_ref.set_core(nxt2):
				set_hint("内核 = %s" % String(P.MAT_NAMES.get(nxt2, nxt2)))
			else:
				set_hint("这个不能做内核（和外壳/中层相同，或占比不足 5%）")
			return
		# v99：N = 换中层（在外壳之外再套一层，循环物质）
		if event.keycode == KEY_N and root_ref.has_method("set_mantle"):
			var order: Array = ["water", "metal", "core", "ice", "rock"]
			var st3: Dictionary = root_ref.structure_state()
			var cur: String = String(st3.get("mantle", ""))
			var at: int = order.find(cur)
			var nxt: String = String(order[(at + 1) % order.size()])
			if root_ref.set_mantle(nxt):
				set_hint("中层 = %s" % String(P.MAT_NAMES.get(nxt, nxt)))
			else:
				set_hint("这个不能做中层（和外壳相同，或占比不足 5%）")
			return
		# v59：T = 说客（发意识波换盟约）
		# v74：P = 原始召唤（科技+魔法都走了一段，且有盟约）
		# v114：V = 吞噬重击（只有吞噬者能用，烧体积换伤害）
		if event.keycode == KEY_V and root_ref.has_method("cmd_devour_burst"):
			var vr: Dictionary = root_ref.cmd_devour_burst()
			if bool(vr.get("ok", false)):
				set_hint("吞噬重击：敌方 −%d（体积 %.2f）" % [int(vr.get("damage", 0)), float(vr.get("volume", 0.0))])
			else:
				set_hint(String(vr.get("reason", "用不出来")))
			return
		# v108：Y = 打开/关闭敌星图鉴
		if event.keycode == KEY_Y and root_ref.has_method("codex_lines"):
			_cycle_codex()
			return
		# v94：I = 接受联盟邀请；H = 雇一艘盟军舰队
		if event.keycode == KEY_I and root_ref.has_method("cmd_accept_invite"):
			var ir: Dictionary = root_ref.cmd_accept_invite()
			if bool(ir.get("ok", false)):
				set_hint("已入盟：可以雇盟军舰队（H）；此后吞噬任何星都算背叛")
			else:
				set_hint(String(ir.get("reason", "入不了盟")))
			return
		if event.keycode == KEY_H and root_ref.has_method("cmd_hire_fleet"):
			var hr: Dictionary = root_ref.cmd_hire_fleet()
			if bool(hr.get("ok", false)):
				set_hint("盟军舰队 +1（开战时削敌 15%）")
			else:
				set_hint(String(hr.get("reason", "雇不到")))
			return
		# v127：K = 所有能升的建筑各升一级
		if event.keycode == KEY_K and root_ref.has_method("cmd_upgrade_all"):
			var ur: Dictionary = root_ref.cmd_upgrade_all()
			if bool(ur.get("ok", false)):
				set_status("批量升级：%d 座" % int(ur.get("count", 0)))
			else:
				set_status("升不了：" + String(ur.get("reason", "")))
			_refresh()
			return
		# v149：L = 接敌面板 简洁/详细（信息多到自己关）
		if event.keycode == KEY_L and root_ref.has_method("toggle_compact"):
			var cp: bool = root_ref.toggle_compact()
			push_event("接敌面板：%s" % ("简洁（藏起弹种对比/后续敌星/跳过省）" if cp else "详细"))
			return
		# v128：C = 切换弹种（重弹/轻弹需要对应物质路线）
		if event.keycode == KEY_C and root_ref.has_method("cmd_cycle_attack_mode"):
			var cr: Dictionary = root_ref.cmd_cycle_attack_mode()
			if bool(cr.get("ok", false)):
				set_hint("弹种：%s（威力 ×%.1f）" % [String(cr.get("name", "")), float(cr.get("power", 1.0))])
			else:
				set_hint(String(cr.get("reason", "切不了")))
			return
		# v126：O = 拆掉选中槽位的建筑（建错了能改）
		if event.keycode == KEY_O and root_ref.has_method("cmd_demolish"):
			var dr: Dictionary = root_ref.cmd_demolish(sel_slot)
			if bool(dr.get("ok", false)):
				set_status("已拆除：%s（材料不退）" % String(dr.get("name", "建筑")))
			else:
				set_status("拆不了：" + String(dr.get("reason", "")))
			_refresh()
			return
		# v121：J = 在可专精的建筑之间切换；Z / X = 给选中的那个选方案
		if event.keycode == KEY_J and root_ref.has_method("spec_candidates"):
			_cycle_spec_slot()
			return
		# v80：Z / X = 给第一个 3 级建筑选专精（两种）
		if (event.keycode == KEY_Z or event.keycode == KEY_X) and root_ref.has_method("spec_candidates"):
			var spec_id: int = 1 if event.keycode == KEY_Z else 2
			var cands: Array = root_ref.spec_candidates()
			var sr: Dictionary = {"ok": false, "reason": "没有可专精的建筑"}
			if not cands.is_empty():
				var sel: int = clampi(_spec_sel, 0, cands.size() - 1)
				sr = root_ref.cmd_specialize_at(int(cands[sel]), spec_id)
				_spec_sel = 0
			if bool(sr.get("ok", false)):
				set_hint("专精生效：%s" % String(sr.get("name", "")))
			else:
				set_hint(String(sr.get("reason", "专精不了")))
			return
		if event.keycode == KEY_P and root_ref.has_method("cmd_primal_call"):
			var pr: Dictionary = root_ref.cmd_primal_call()
			if bool(pr.get("ok", false)):
				set_hint("原始召唤发动：全宇宙的意志汇入你的球（建造/能量 +25%）")
			else:
				set_hint(String(pr.get("reason", "还发动不了")))
			return
		if event.keycode == KEY_T and root_ref.has_method("cmd_talk"):
			var tr: Dictionary = root_ref.cmd_talk()
			if bool(tr.get("ok", false)):
				set_hint("意识波已发送：盟约 %d 份" % int(tr.get("alliances", 0)))
			else:
				set_hint(String(tr.get("reason", "谈不了")))
			return
		if event.keycode == KEY_M and root_ref.has_method("toggle_starmap"):
			root_ref.toggle_starmap()
			return
		# v8 时间控制：− / = 调速，E 主动迎敌。战斗界面是真实时间，这三个键一律不收
		if iface != P.IFACE_COMBAT:
			if event.keycode == KEY_MINUS or event.keycode == KEY_KP_SUBTRACT:
				_on_speed_step(-1)
				return
			if event.keycode == KEY_EQUAL or event.keycode == KEY_PLUS or event.keycode == KEY_KP_ADD:
				_on_speed_step(1)
				return
			if event.keycode == KEY_E:
				_on_engage_early()
				return
		# 战斗键只归战斗界面：航行态按 Space 会往 sim 里塞一发投射物（真的会打出去）
		# 键位：SPACE 弹弓 / F 狂顶 / K 轰炸 / L 修补（设计案的 J 作废，SPACE 已验收过）[v6 §5.1]
		if iface == P.IFACE_COMBAT:
			match event.keycode:
				KEY_SPACE: root_ref.cmd_throw_fallback()
				KEY_F: root_ref.cmd_slam()
				KEY_K: root_ref.cmd_bombard()
				KEY_L: root_ref.cmd_repair()
			return
		if iface == P.IFACE_GALAXY:
			# 航行态只有两个键有意义：Enter = 遭遇待抉择时迎战，ESC 不做事（已经在最外层）
			if event.keycode == KEY_ENTER:
				_on_engage()
			return
		# 以下只在经营界面
		match event.keycode:
			KEY_U: _on_upgrade()
			KEY_ESCAPE: root_ref.cmd_surface()
		if event.keycode >= KEY_0 and event.keycode <= KEY_9:
			var n: int = int(event.keycode) - int(KEY_1)
			if n < 0:
				n = 9           # 0 键 = 位10
			if n >= 0 and n < P.SLOT_COUNT:
				_on_slot(n)
	elif event is InputEventMouseButton and event.pressed and iface == P.IFACE_COMBAT:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			root_ref.zoom(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			root_ref.zoom(-1)

func set_impact(v: float):
	if impact_label: impact_label.text = "顶墙冲击: " + str(int(v))

func set_status(s: String):
	if status_label: status_label.text = s

## 底栏**临时**提示：占据按钮行 2s，然后自动恢复（不做永久覆盖）[v6 §1.4 需求 #11]
func set_hint(s: String) -> void:
	if combat_hint == null:
		return
	combat_hint.text = s
	combat_hint_t = P.HUD_HINT_SEC
	combat_hint.visible = true
	if skill_box != null:
		skill_box.visible = false

func _clear_hint() -> void:
	combat_hint_t = 0.0
	combat_hint.text = ""
	combat_hint.visible = false
	if skill_box != null:
		skill_box.visible = true

## 临时提示是否还在驻留（验收/断言用）
func hint_active() -> bool:
	return combat_hint_t > 0.0

func hint_text() -> String:
	return "" if combat_hint == null else combat_hint.text

## 顶栏「距 x.x」：**每帧从 sim 现算**（game_root.ball_distance），view 不缓存、不累计
##   三态色由 P.range_zone_color 给（唯一判据出处）；位置紧跟左标签的实测宽度，
##   所以左标签内容（INT/遭遇/界面名）一项不删、也不会被这条读数挤掉
func _update_range_readout(in_combat: bool) -> void:
	if range_label == null:
		return
	if not in_combat:
		range_label.text = ""
		return
	var d: float = root_ref.ball_distance()
	range_label.text = "｜   距 %.1f" % d
	range_label.add_theme_color_override("font_color", Color("#" + P.range_zone_color(d)))
	var fs: float = max(9.0, top_bar.size.y * 0.60)
	range_label.position = Vector2(
		P.HUD_PANEL_MARGIN + P.hud_text_px(combat_int_label.text, fs) + P.HUD_PANEL_MARGIN, 0.0)
	range_label.size = Vector2(P.hud_text_px(range_label.text, fs) + P.HUD_PANEL_MARGIN,
		top_bar.size.y)

## 底栏临时提示倒计时：到点自动恢复按钮行（**不做永久覆盖**）[v6 §1.4 需求 #11]
func _tick_hint(dt: float) -> void:
	if combat_hint_t <= 0.0:
		return
	combat_hint_t -= dt
	if combat_hint_t <= 0.0:
		_clear_hint()

func _process(delta):
	tick_events(delta)
	if root_ref == null:
		return
	# v123：常驻提示终于会自己消失（之前只设过期时间、从不递减）
	if _persist_t > 0.0:
		_persist_t = maxf(0.0, _persist_t - delta)
		if _persist_t <= 0.0:
			_persist_hint = ""
			if _banner != null:
				_banner.visible = false
	_refresh(delta)

## 刷新：资源 / 层指示器 / 10 位 / 建造按钮可用性（禁用时把原因写进状态行）
func _refresh(dt: float = 0.0) -> void:
	if root_ref == null:
		return
	var e = root_ref.economy()
	if e == null:
		return
	var in_combat: bool = root_ref.iface_code() == P.IFACE_COMBAT
	_apply_hud_layout5(root_ref.iface_code())   # 三界面各一套布局（唯一出处 P.hud_layout5）
	# v129：战斗时把当前弹种与成本写在状态条上
	var mode_txt: String = ""
	if root_ref.sim != null and root_ref.sim.is_combat():
		var md: Dictionary = P.ATTACK_MODES[int(root_ref.sim.attack_mode)]
		# v135：状态条空间有限 ⇒ 只留"弹种 + 敌星特性"（成本在接敌面板/提示条能看）
		mode_txt = " ｜ %s ｜ 敌：%s" % [String(md["name"]), root_ref.sim.enemy_trait_short()
			if root_ref.sim.has_method("enemy_trait_short") else "—"]
		if root_ref.sim.last_hit_t > 0.0:
			if root_ref.sim.last_collide_dmg > 0.05:
				mode_txt += " ｜ 撞 −%.1f" % root_ref.sim.last_collide_dmg
			else:
				mode_txt += " ｜ −%.0f" % root_ref.sim.last_hit_dmg
	combat_int_label.text = "我方 INT %d   ｜   敌方 INT %d   ｜   遭遇 %d/%d   ｜   %s%s" % [
		int(root_ref.player_int()), int(root_ref.enemy_int()),
		root_ref.encounter_count(), P.ENCOUNTER_COUNT, root_ref.layer_name(), mode_txt]
	_update_range_readout(in_combat)
	_update_galaxy_strip()
	_tick_hint(dt)
	var inc_txt: String = ""
	if root_ref.has_method("income_summary"):
		var isum: Dictionary = root_ref.income_summary()
		inc_txt = "\n+%.1f M  +%.1f E  +%.2f TP" % [float(isum["m"]), float(isum["e"]), float(isum["tp"])]
	res_label.text = "M %d  E %d/%d\nP %d  I %d  RP %d%s" % [
		int(e.metal), int(e.energy), int(e.energy_cap()), int(e.pop), int(e.isotope), int(e.rp), inc_txt]
	var rt: String = ""
	if root_ref.sim != null and root_ref.sim.has_method("route_summary"):
		rt = root_ref.sim.route_summary()
	if rt != "":
		rt = " ｜ " + rt
	gd_label.text = "可施工剩 %.1f 年 ｜ 遭遇 %d/%d%s" % [
		root_ref.build_gd_left(), root_ref.encounter_count(), P.ENCOUNTER_COUNT, rt]
	layer_btn.text = "当前：" + root_ref.layer_name() + "（Tab 切换）"

	var cur: int = 0
	if root_ref.is_manage_view() and root_ref.mgmt != null:
		cur = root_ref.mgmt.layer_index()
	for i in range(layer_labels.size()):
		layer_labels[i].text = ("→ " if i == cur else "   ") + String(P.MGMT_LAYER_NAMES[i])
		layer_labels[i].modulate = Color(1.0, 0.82, 0.40) if i == cur else Color(0.62, 0.66, 0.75)

	# 换层后选中位可能不在本层：自动改选本层第一个可见位（否则按钮全灰、玩家以为卡死）
	if int(P.SLOT_LAYER[sel_slot]) != cur:
		for i in range(P.SLOT_COUNT):
			if int(P.SLOT_LAYER[i]) == cur:
				sel_slot = i
				if root_ref.mgmt != null:
					root_ref.mgmt.set_selected_slot(i)
				break

	for i in range(slot_btns.size()):
		slot_btns[i].text = "位%d" % (i + 1)
		slot_btns[i].tooltip_text = root_ref.slot_brief(i)
		var own_kind: int = int(P.LAYER_BUILDING[int(P.SLOT_LAYER[i])])
		var can_b: bool = bool(root_ref.can_build(i, own_kind)["ok"])
		var can_u: bool = bool(root_ref.can_upgrade(i)["ok"])
		slot_btns[i].disabled = (not can_b) and (not can_u)
		slot_btns[i].modulate = Color(1, 1, 1, 1) if i == sel_slot else Color(0.72, 0.75, 0.82, 1)
	var layer_i: int = int(P.SLOT_LAYER[sel_slot])
	var names: Array = []
	for kd in P.LAYER_BUILDINGS[layer_i]:
		names.append(String(P.BUILDINGS[int(kd)]["name"]))
	var adj_txt: String = ""
	if root_ref.has_method("adjacency_state"):
		var ast: Dictionary = root_ref.adjacency_state(sel_slot)
		if float(ast.get("mult", 1.0)) > 1.0:
			adj_txt = " ｜ 相邻 +%d%%" % int((float(ast["mult"]) - 1.0) * 100.0)
		if float(ast.get("layer_mult", 1.0)) > 1.0:
			adj_txt += " ｜ 专业化层 +%d%%" % int((float(ast["layer_mult"]) - 1.0) * 100.0)
	if root_ref.has_method("build_eta") and eta_label != null:
		var eta: Dictionary = root_ref.build_eta(sel_slot, int(P.LAYER_BUILDINGS[layer_i][0]))
		if float(eta.get("secs", -1.0)) > 0.0:
			eta_label.text = "够建还需：M %.0f ｜ 约 %.0f 秒（按当前 %.1f/s）" % [
				float(eta["need_m"]), float(eta["secs"]), float(root_ref.income_summary()["m"])]
			eta_label.visible = true
		else:
			eta_label.visible = false
	slot_info_label.text = "选中：位%d ｜ %s ｜ 本层可建 %s%s" % [
		sel_slot + 1, root_ref.slot_brief(sel_slot), " / ".join(names), adj_txt]
	for k in range(build_btns.size()):
		var kind: int = int(build_kinds[k])
		var v: Dictionary = root_ref.can_build(sel_slot, kind)
		build_btns[k].disabled = not bool(v["ok"])
	var uv: Dictionary = root_ref.can_upgrade(sel_slot)
	upg_btn.disabled = not bool(uv["ok"])
	upg_btn.text = "升级选中位 (U)" if bool(uv["ok"]) else "升级：" + String(uv["reason"])
	# 补给装填：只在本层（L1）可见时可用；用完 / 已装填 → 置灰并写明真实原因
	var can_res: bool = root_ref.can_resupply()
	resupply_btn.disabled = not can_res
	if cur != 1:
		resupply_btn.text = "补给装填（需在 L1 近轨道）"
	elif root_ref.sim != null and bool(root_ref.sim.resupply_armed):
		resupply_btn.text = "补给已装填（下场开局 E+%d）" % int(P.RESUPPLY_ENERGY)
	elif not can_res:
		resupply_btn.text = "补给装填（本局已用尽）"
	else:
		resupply_btn.text = "补给装填（每局 %d 次，下场 E+%d）" % [
			P.RESUPPLY_PER_RUN, int(P.RESUPPLY_ENERGY)]
	int_p.text = "我方 INT: " + str(int(root_ref.player_int()))
	if trait_label != null and root_ref.sim != null:
		if root_ref.sim.is_combat():
			trait_label.text = root_ref.sim.enemy_trait_line()
			trait_label.visible = true
		else:
			trait_label.visible = false
	if root_ref.is_manage_view():
		int_e.text = "敌方 INT: —（经营界面）"
	else:
		int_e.text = "敌方 INT: " + str(int(root_ref.enemy_int()))

	# 预警条：航行/经营界面都出现（战斗中已迎战，挂起场次为 -1；且战斗世界区不许被压）
	var pi: int = root_ref.pending_encounter()
	var show: bool = pi >= 0 and not in_combat
	warn_panel.visible = show
	warn_label.visible = show
	engage_btn.visible = show
	avoid_btn.visible = show
	if show:
		warn_label.text = "⚠ 遭遇 %d/%d：%s  INT %d  ｜ 12s 内不选默认迎战" % [
			pi + 1, P.ENCOUNTER_COUNT, String(P.ENCOUNTER_NAMES[pi]),
			int(root_ref.sim.schedule.enemy_int(pi))]
		avoid_btn.text = "规避 " + root_ref.avoid_cost_text(pi)
	# 航行底栏：这一屏只讲两件事——「怎么下去」和「时间还在走」
	if hint_bar.visible:
		if root_ref.galaxy_cinematic() or (root_ref.sim != null and root_ref.sim.is_combat()):
			hint_label.text = "接敌中 · 画面右移放大 · 敌星现身即开战"
		else:
			var _extra: String = ("　｜　" + _persist_hint) if _persist_hint != "" else ""
			# v135：战斗中把敌星特性放在底部条（状态条右侧被距离读数占着）
			var bar_extra: String = _persist_hint
			if bar_extra == "" and root_ref.sim != null and root_ref.sim.is_combat() \
					and root_ref.sim.has_method("enemy_trait_short"):
				bar_extra = "敌：" + root_ref.sim.enemy_trait_short()
			hint_label.text = bar_text(root_ref.sim.clock.gd_time, int(P.RUN_GD_MVS),
				root_ref.encounter_count(), P.ENCOUNTER_COUNT, bar_extra)

	# ---- 结算面板（v6）：8 行全部来自 sim.result_lines()，HUD 一个数都不算 ----
	var show_result: bool = root_ref.result_open()
	result_panel.visible = show_result
	if show_result:
		_layout_result_panel()
		var lines: Array = root_ref.result_lines()
		for i in range(result_labels.size()):
			result_labels[i].text = String(lines[i]) if i < lines.size() else ""
		if absorb_btn != null:
			var ok_absorb: bool = root_ref.has_method("can_absorb") and root_ref.can_absorb()
			absorb_btn.visible = ok_absorb
			if ok_absorb:
				var br2: Rect2 = P.result_panel_rect()
				var pad2: float = P.RESULT_PANEL_PAD * P.hud_scale(get_viewport().size.x)
				var row2: float = result_row_h
				absorb_btn.position = Vector2(pad2, row2 * 6.0 + pad2)
				absorb_btn.size = Vector2(result_panel.size.x - pad2 * 2.0, row2 * 0.9)
				absorb_btn.add_theme_font_size_override("font_size", int(max(10.0, row2 * 0.4)))
	# 结算态只换底栏**内容**、不动几何：第 1 格「继续」是唯一亮态，其余 4 格空槽 [art-spec-v6 一.3]
	for k in range(skill_btns.size()):
		var b: Button = skill_btns[k]
		if show_result:
			b.text = "继续 (Enter)" if k == 0 else ""
			b.disabled = k != 0
			b.modulate = Color("#" + P.RESULT_TEXT_BRIGHT) if k == 0 else Color("#" + P.RESULT_SLOT_DIM)
		else:
			b.text = String(skill_btn_texts[k])
			b.disabled = false
			b.modulate = Color(1, 1, 1, 1)

## v108：敌星图鉴（Y 逐场翻，走提示条——和事件提示同一条通路，保证可见）
var _codex_i: int = 0
var _spec_sel: int = 0
var _persist_hint: String = ""
var _persist_t: float = 0.0
var _banner: Label = null
var eta_label: Label = null
var trait_label: Label = null

## v300：事件排队 —— 同一帧来两条（比如"过门"+"阶段推进"）时不能互相盖掉
const EVENT_SEC: float = 1.6
const EVENT_QUEUE_MAX: int = 4
var _event_q: Array = []
var _event_t: float = 0.0
var _event_cur: String = ""


## 排队入口：当前没有在显示的才立刻显示，否则进队列（最多 4 条，丢最旧）
func push_event(text: String) -> void:
	if text.strip_edges() == "":
		return
	if _event_cur == "":
		_show_event(text)
		return
	if _event_q.size() >= EVENT_QUEUE_MAX:
		_event_q.pop_front()
	_event_q.append(text)


## 只读访问（断言用）
func current_event() -> String:
	return _event_cur


func queued_events() -> int:
	return _event_q.size()


## 推进队列（_process 调用；断言也可直接调）
func tick_events(dt: float) -> void:
	if dt <= 0.0 or not is_finite(dt):
		return
	if _event_t > 0.0:
		_event_t = maxf(0.0, _event_t - dt)
	if _event_t > 0.0:
		return
	if _event_q.size() > 0:
		_show_event(String(_event_q.pop_front()))
	else:
		_event_cur = ""


## 真正显示一条（原 push_event 的实现）
func _show_event(text: String) -> void:
	_event_cur = text
	_event_t = EVENT_SEC
	# v123：超过 26 字就换多行 banner（底部条一行放不下）
	if text.length() > 26:
		if _banner == null:
			_banner = Label.new()
			_banner.position = Vector2(60.0, 566.0)
			_banner.size = Vector2(1160.0, 44.0)
			_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_banner.add_theme_font_size_override("font_size", 14)
			_banner.add_theme_color_override("font_color", Color(0.88, 0.9, 0.95))
			_banner.z_index = 62
			add_child(_banner)
		_banner.text = text
		_banner.visible = true
		_persist_hint = ""
	else:
		_persist_hint = text
		if _banner != null:
			_banner.visible = false
	_persist_t = 8.0


## v120：底部条排版——有长提示时自动让位（先砍键位列表，再缩短说明）
func bar_text(years: float, total: int, enc: int, enc_total: int, extra: String) -> String:
	var tail: String = "年 %.1f / %d ｜ 遭遇 %d / %d" % [years, total, enc, enc_total]
	if extra == "":
		return "点击星球下潜经营 ｜ 遭遇到点自动右移接敌 ｜ T 说客 ｜ G 援军 ｜ I 入盟 ｜ H 雇舰 ｜ N 中层 ｜ B 内核 ｜ J 专精 ｜ O 拆除 ｜ K 全升 ｜ C 弹种 ｜ " + tail
	if extra.length() <= 24:
		return "点击经营 ｜ 遭遇自动接敌 ｜ J 专精 ｜ O 拆除 ｜ K 全升 ｜ C 弹种 ｜ " + tail + "　｜　" + extra
	return tail + "　｜　" + extra


func _cycle_codex() -> void:
	var lines: Array = root_ref.codex_lines()
	if lines.is_empty():
		set_hint("图鉴为空")
		return
	var i: int = _codex_i % lines.size()
	_persist_hint = "【图鉴 %d/%d】%s" % [i + 1, lines.size(), String(lines[i])]
	_persist_t = 8.0
	_codex_i += 1

## v108：敌星图鉴（四场一览，Y 键开关）
var _codex: Label = null

func _toggle_codex() -> void:
	if _codex == null:
		_codex = Label.new()
		_codex.position = Vector2(60.0, 120.0)
		_codex.add_theme_font_size_override("font_size", 13)
		_codex.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		_codex.z_index = 60
		add_child(_codex)
	_codex.visible = not _codex.visible
	if not _codex.visible:
		return
	var lines: Array = root_ref.codex_lines()
	_codex.text = "敌星图鉴（Y 关闭）\n" + "\n".join(lines)

## v121：在可专精槽位之间循环，并把选项显示在常驻条上
func _cycle_spec_slot() -> void:
	var cands: Array = root_ref.spec_candidates()
	if cands.is_empty():
		push_event("没有可专精的建筑（要先升到 3 级）")
		return
	_spec_sel = (_spec_sel + 1) % cands.size()
	var idx: int = int(cands[_spec_sel])
	var opts: Array = root_ref.spec_options(idx)
	var label: String = root_ref.spec_slot_label(idx)
	var a: String = String(opts[0]) if opts.size() > 0 else "-"
	var b: String = String(opts[1]) if opts.size() > 1 else "-"
	push_event("专精 %d/%d：%s　Z→%s　X→%s" % [_spec_sel + 1, cands.size(), label, a, b])
