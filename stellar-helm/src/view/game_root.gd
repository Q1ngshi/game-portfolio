extends Control
## ============================================================================
## GameRoot — 组合根（唯一持有 MatchSim 的地方）
## ----------------------------------------------------------------------------
## 职责
##   ① 建一台 MatchSim，注入**三个独立界面**（航行 / 战斗 / 经营），view 只读
##   ② 按 InterfaceSwitch 切 visible + camera.current（600ms，**中点换画面**、sim 暂停、不可取消）
##   ③ 只给「当前激活界面」喂 tick —— 三界面共享同一台 sim，绝不能各 tick 一次
##   ④ 鼠标输入路由：点球下潜 / 双击深入 / 右键上浮 / 左键拖球 / 滚轮缩放
## 界面拓扑（v5 枢纽式，不再是二选一的 toggle）
##            ┌──────────── 航行（GALAXY，默认）────────────┐
##            │  点球 → 坠入 → 经营 L0                        │
##            │  遭遇 → 右移+推轨 → 敌星进画 → 战斗            │
##            └───────────────────────────────────────────────┘
##   战斗 → 航行（Tab）；经营 L0 → 航行（右键/ESC 再上一层）；经营内部照旧四层钻取
## 铁律
##   **严禁 get_tree().change_scene_to_file()** —— 它会销毁节点树、丢 sim 状态。
##   三个界面是三个独立 Scene 实例，从开局就同时挂树，只切 visible/current。
## ============================================================================

const P = preload("res://config/params.gd")
const MatchSim = preload("res://src/sim/match_sim.gd")
const InterfaceSwitch = preload("res://src/view/interface_switch.gd")
const AudioDirector = preload("res://src/view/audio_director.gd")

@onready var sub: SubViewport = $SubViewport
@onready var gal = $SubViewport/GalaxyWorld
@onready var arena = $SubViewport/CombatWorld
@onready var mgmt = $SubViewport/MgmtWorld
@onready var cover: ColorRect = $Cover
@onready var hud = $Hud

var sim = null
var isw = null
var hud_ref = null
var audio = null                    # v11：音乐/音效唯一出口（缺素材 = 静音，不阻塞）
var _dragging: bool = false
var last_status: String = ""
var _probe: bool = false
var _near_enemy: int = -1
var _codex_open: bool = false
var _codex_shown: bool = false
var _event_test: int = 0
var _spec_test: bool = false
var _result_panel: bool = false
var _eta_test: bool = false
var _route_test: bool = false
var _scar_test: bool = false
var _skip_test: bool = false
var _auto_start: String = ""
var _gates_open: int = 0
var _absorb_test: int = -1
var _auto_fight: bool = false
var _auto_fight_t: float = 0.0
var _popup_test: bool = false
var _bg_show: bool = false
var _bg_t: float = 0.0
var _bg_layer: CanvasLayer = null
## v274：背景长卷**默认打开**。之前默认 false，只由 `--scroll` 打开 ——
## 结果玩家进游戏看到的还是旧的那张静态贴图（"进游戏之后还是一开始那个贴图背景"）。
## 现在默认走 BgTimeline；要排查/对比旧图用 `-- --no-scroll`。
var _scroll: bool = true
var _scroll_seq: String = ""   # 空 = 按界面走 BgTimeline 时间轴
var _scroll_step: float = 18.0
var _bg_scroll: Node = null
## v293：轨道切入用的覆盖材质（懒创建，shader 丢了会退回纯色）
var _cover_mat: ShaderMaterial = null
## v293 验收用：定时自动切界面，专门用来截"轨道切入"的过渡帧
var _switch_demo: bool = false
var _switch_demo_t: float = 0.0
var _switch_demo_n: int = 0
## v294：过渡推镜状态（只在切换期间非零，结束精确归零）
var _cam_push_cam: Camera3D = null
var _cam_push_base: Vector2 = Vector2.ZERO
var _cam_push_dir: float = 1.0
var _was_trans: bool = false
## v295：进度类即时反馈（吸收完成 / 施工完工）——此前只有球色和面板刷新，没有一句话
var _built_seen: Dictionary = {}     # 位索引 → 已报过
var _built_primed: bool = false
var _last_abs_seen: int = -1
## v296：同一条"点不了"原因只报一次
var _pick_fail_seen: Dictionary = {}
## v297：连败预警只在跨过阈值时报一次
var _defeat_warned: int = -1
## v298：只报一次"遭遇来袭"（同一个 battle_index 不重复）
var _enc_noticed: int = -1
## v299：层级推进（荒芜 → 行星工程 → 生命阶段 → 地表层）只报一次
var _last_layer: int = -1
var _bg_quad: Node3D = null
var _bg_iface: int = -1
var _show_state: Dictionary = {}   # v249：航行长秀的播放进度
var _bg_fast: float = 1.0   # 调试：时间轴整体加速（1=正常）
var _bg_probe: bool = false # 调试：`--bg-probe` 每秒打印当前背景 id（排查"背景没换"用）
var _bg_probe_n: int = 0
var _popup_done: bool = false
var _popup_layer: CanvasLayer = null
var _mars_test: bool = false
var _building: bool = false   # v152：造星页开着时冻结模拟
var ui_compact: bool = false      # v149：接敌面板"简洁/详细"（信息过载时自己关）

## v152：开局造星——预览与落地
## v153：母星只选一种物质——预览只看这一种
func preview_single(mat: String) -> Dictionary:
	if sim == null or mat == "":
		return {"collide_mult": 1.0, "throw_mult": 1.0, "defense_mult": 1.0}
	var backup_comp: Dictionary = sim.composition.duplicate(true)
	var backup_shell: String = sim.shell_mat
	var backup_mantle: String = sim.mantle_mat
	var backup_core: String = sim.core_mat
	sim.composition = {mat: 1.0}
	sim.shell_mat = mat
	sim.mantle_mat = ""
	sim.core_mat = ""
	sim.sync_collide_mult()
	var b: Dictionary = sim.structure_bonus()
	var pv: Dictionary = {
		"collide_mult": float(sim.player.collide_mult) if sim.player != null else 1.0,
		"throw_mult": 1.0 + float(b.get("throw_power", 0.0)),
		"defense_mult": 1.0 + float(b.get("defense", 0.0)),
	}
	sim.composition = backup_comp
	sim.shell_mat = backup_shell
	sim.mantle_mat = backup_mantle
	sim.core_mat = backup_core
	sim.sync_collide_mult()
	return pv


## v155：真正的开局是"一无所有"——没有金属/能量/人口，所以建不了东西。
##   （params 里的 INIT_* 留给测试当默认底，不改它，免得一堆既有断言要重写）
func _bare_start() -> void:
	if sim == null:
		return
	sim.economy.metal = 0.0
	sim.economy.energy = 20.0     # 只剩一点余热：够建电厂，不够谈说客（25）
	sim.economy.pop = 0.0


func start_run_single(mat: String) -> void:
	if sim == null:
		return
	_building = false
	sim.paused = false
	_bare_start()
	sim.composition = {mat: 1.0}
	sim.shell_mat = mat
	sim.mantle_mat = ""
	sim.core_mat = ""
	sim.volume = 1.0
	sim.sync_collide_mult()
	if hud != null and hud.has_method("push_event"):
		# v202：V1 之后母星不再是纯色（吸收 ≥1 颗会长出地形）
		var look: String = "纯色" if sim == null or int(sim.absorbed_count) < 1 else "已有地形"
		hud.push_event("母星：%s（%s）　吸到别的物质就能包多层" % [String(P.MAT_NAMES.get(mat, mat)), look])


func preview_structure(shares: Dictionary) -> Dictionary:
	if sim == null:
		return {"collide_mult": 1.0, "throw_mult": 1.0, "defense_mult": 1.0}
	var backup_comp: Dictionary = sim.composition.duplicate(true)
	var backup_shell: String = sim.shell_mat
	var backup_mantle: String = sim.mantle_mat
	var backup_core: String = sim.core_mat
	var layers: Array = []
	for k in shares.keys():
		if float(shares[k]) > 0.0:
			layers.append(String(k))
	layers.sort_custom(func(a, b): return float(shares[a]) > float(shares[b]))
	sim.composition = shares.duplicate(true)
	sim.set_shell(String(layers[0]) if layers.size() > 0 else "")
	sim.set_mantle(String(layers[1]) if layers.size() > 1 else "")
	sim.set_core(String(layers[2]) if layers.size() > 2 else "")
	sim.sync_collide_mult()
	var b: Dictionary = sim.structure_bonus()
	var pv: Dictionary = {
		"collide_mult": float(sim.player.collide_mult) if sim.player != null else 1.0,
		"throw_mult": 1.0 + float(b.get("throw_power", 0.0)),
		"defense_mult": 1.0 + float(b.get("defense", 0.0)),
	}
	# 还原用直接赋值：set_shell("") 会被"必须占 5%"规则拒绝，导致预览把外壳留在身上
	sim.composition = backup_comp
	sim.shell_mat = backup_shell
	sim.mantle_mat = backup_mantle
	sim.core_mat = backup_core
	sim.sync_collide_mult()
	return pv


func start_run_with(shares: Dictionary, layers: Array) -> void:
	if sim == null:
		return
	_building = false
	sim.paused = false
	_bare_start()
	sim.composition = shares.duplicate(true)
	sim.set_shell(String(layers[0]) if layers.size() > 0 else "")
	sim.set_mantle(String(layers[1]) if layers.size() > 1 else "")
	sim.set_core(String(layers[2]) if layers.size() > 2 else "")
	sim.volume = 1.0
	sim.sync_collide_mult()
	sim.set_time_scale(1.0)
	if hud != null and hud.has_method("push_event"):
		hud.push_event("起航：外壳 %s ｜ 中层 %s ｜ 内核 %s" % [
			String(P.MAT_NAMES.get(String(layers[0]), "无")) if layers.size() > 0 else "无",
			String(P.MAT_NAMES.get(String(layers[1]), "无")) if layers.size() > 1 else "无",
			String(P.MAT_NAMES.get(String(layers[2]), "无")) if layers.size() > 2 else "无"])


func toggle_compact() -> bool:
	ui_compact = not ui_compact
	return ui_compact

var _want_prediction: bool = false   # v146：关面板后推对比
var _probe_frames: int = 0
var _result_probe: bool = false
var _tree_pick_demo: String = ""
var _tree_open: bool = false
var _want_tree_open: bool = false
var _throw_from: Vector2 = Vector2.ZERO
var _engage_panel = null
var _want_engage_preview: bool = false
var _want_starmap_open: bool = false
var _starmap_pick_demo: String = ""
var _starmap_demo_done: bool = false
var _force_tech: bool = false
var _tree_demo_done: bool = false
var _elem_scroll: float = 0.0
var _elem_scrolled: bool = false
var _audio_probe: bool = false
var _audio_probe_frames: int = 0
## 关面板后要回银河：过场中途可能被拒，靠它每帧重试（唯一去向，不回经营）[v6 §6.1]
var _want_galaxy: bool = false

func _ready() -> void:
	add_to_group("game_root")
	# v275：纯色模式必须在**建材质之前**生效（材质在下面建视图时就生成了）
	for a in OS.get_cmdline_user_args():
		if String(a) == "--flat-planet":
			load("res://src/view/planet_look.gd").FLAT_MODE = true
			print("[PLANET] flat mode ON")
	sim = MatchSim.new(P.RNG_SEED_DEFAULT, 0, true)
	sim.autosave_cooldown = 0.0     # v267：开局就存一次   # v155：首局真正按 first_run 走（敌 29 + 白送 RP/遗物）
	# v278 调试：`-- --comp=rock:100,water:60 -- --shell=rock`
	#   只用于渲染"包水/包岩"对比图，正常游戏不传这两个参数。
	var dbg_comp: String = ""
	var dbg_shell: String = ""
	for a in OS.get_cmdline_user_args():
		var sa: String = String(a)
		if sa.begins_with("--comp="):
			dbg_comp = sa.substr(7)
		elif sa.begins_with("--shell="):
			dbg_shell = sa.substr(8)
	if dbg_comp != "":
		var comp: Dictionary = {}
		for pair in dbg_comp.split(",", false):
			var kv: PackedStringArray = pair.split(":", false)
			if kv.size() == 2:
				comp[String(kv[0])] = float(kv[1])
		sim.composition = comp
	if dbg_shell != "":
		sim.set_shell(dbg_shell)
	sim.set_mode_galaxy()                              # v5：开局在银河里航行
	isw = InterfaceSwitch.new(false, true)             # 起手在航行界面
	gal.bind_sim(sim)
	arena.bind_sim(sim)
	# v205：飘字层放在主视口（arena 在 SubViewport 里，层放里面会被裁）
	_popup_layer = CanvasLayer.new()
	_popup_layer.layer = 30
	add_child(_popup_layer)
	arena.popup_layer = _popup_layer
	mgmt.bind_sim(sim)
	gal.root_ref = self
	arena.hud_ref = hud
	hud_ref = hud
	if hud_ref != null:
		hud_ref.root_ref = self
	gal.hud_ref = hud_ref
	audio = AudioDirector.new()
	audio.name = "Audio"
	add_child(audio)
	arena.audio_ref = audio
	gal.audio_ref = audio
	_apply_interface()
	_apply_cover()
	# v52：缓冲尺寸由 P.BUFFER_W/H 决定（场景里那份只是默认值，这里覆盖）
	if sub != null:
		sub.size = Vector2i(P.BUFFER_W, P.BUFFER_H)
	# 开局按键提示：新机制（说客/援军）不写出来就没人会发现
	if hud != null and hud.has_method("set_hint"):
		hud.set_hint("T 说客（花能量换盟约）｜ G 友军火力（战斗中花盟约）｜ Space 投掷 ｜ F 切界面")
	if _near_enemy >= 0 and gal != null and gal.has_method("debug_show_enemy"):
		gal.debug_show_enemy(_near_enemy)
	set_process_unhandled_input(true)
	# 验收脚本用：`-- --layer=N` / `--combat` / `--galaxy` / `--engage` / `--dive`
	for a in OS.get_cmdline_user_args():
		var s: String = String(a)
		if s.begins_with("--layer="):
			# v5：`--layer=N` 必须**顺带切到经营界面**（原来只改层不改界面，
			#     三界面化后这个开关会静默失效：层设好了但屏幕上还是银河）
			mgmt.set_layer_instant(int(s.substr(8)))
			isw = InterfaceSwitch.new(false)
			_apply_interface()
		elif s == "--flat-planet":
			print("[PLANET] flat mode ON (late)")
		elif s == "--switch-demo":
			_switch_demo = true
		elif s == "--bg-probe":
			_bg_probe = true
		elif s == "--no-scroll":
			_scroll = false            # v274：排查用 —— 回到旧静态背景
		elif s == "--scroll":
			_scroll = true
		elif s.begins_with("--bg-fast="):
			_bg_fast = maxf(1.0, float(s.substr(10)))
		elif s.begins_with("--scroll-step="):
			_scroll_step = float(s.substr(14))
		elif s.begins_with("--scroll-seq="):
			_scroll_seq = s.substr(13)
		elif s == "--bg-show":
			_bg_show = true
		elif s.begins_with("--bg-t="):
			_bg_t = float(s.substr(7))
		elif s == "--popup-test":
			_popup_test = true
		elif s == "--auto-fight":
			_auto_fight = true
		elif s == "--combat":
			isw = InterfaceSwitch.new(true)
			_apply_interface()
		elif s == "--probe":
			# 取景**实测**：把球径/球心/点球判定从运行中的相机反算出来打到 stdout，
			# 断言只能证明公式自洽，这个才能证明"屏幕上真的是 59 px、真的点得中"
			_probe = true
		elif s == "--continue":
			# v268：`-- --continue` 才读档。默认新开局（没有"新游戏/继续"菜单前，
			# 自动读档会把玩家锁在旧档里，所以做成 opt-in）。
			if sim != null and sim.restore_from():
				print("[SAVE] restored elements=%d ep=%.0f rp=%.0f"
					% [sim.elements.size(), sim.economy.ep, sim.economy.rp])
			else:
				print("[SAVE] no save found, keeping new run")
		elif s == "--galaxy":
			isw = InterfaceSwitch.new(false, true)
			_apply_interface()
		elif s == "--engage":
			isw = InterfaceSwitch.new(false, true)
			_apply_interface()
			gal.begin_engage()
		elif s.begins_with("--enc="):
			# 验收用（v7）：把「本场对手」钉到第 N 场，好逐场截敌星的四套外观。
			# 跑法：<引擎> --path game --fixed-fps 30 --quit-after 90 --write-movie out.png --
			#       --galaxy --engage --enc=2   （N: 0..3 = 拾荒/冰壳/熔核/蜂巢）
			# 只改 battle_index（sim 的**对外只读字段**），不伪造胜负、不改数值表
			sim.battle_index = clampi(int(s.substr(6)), 0, P.ENCOUNTER_COUNT - 1)
		elif s == "--audio-probe":
			# 验收用（v11）：开一次，把「当前音乐键 / 总线 / 有没有加载到文件」打出来
			_audio_probe = true
		elif s.begins_with("--rings="):
			# 验收用（v10）：直接摆好 N 段已完工环段，逐档截「球有多大」。
			# 跑法：<引擎> --path game --fixed-fps 30 --quit-after 20 --write-movie x.png --
			#       --galaxy --rings=4   （N: 0..4，超过 4 段按满档）
			_grant_rings(int(s.substr(8)))
		elif s.begins_with("--speed="):
			# 验收用（v8）：直接设定时间倍率，便于截「倍率真的在跑」的帧。
			# 跑法：<引擎> --path game --fixed-fps 30 --quit-after 60 --write-movie x.png --
			#       --galaxy --speed=100
			sim.set_time_scale(float(s.substr(8)))
		elif s == "--dive":
			isw = InterfaceSwitch.new(false, true)
			_apply_interface()
			gal.begin_dive()
		elif s.begins_with("--warp-gd="):
			# 验收用：把 sim 快进到第 N 个游戏日，**走真实的遭遇排程**（不是伪造 is_combat）。
			# 遭遇 GD 12 触发 → 挂起 3 GD 未抉择 → 自动迎战 ⇒ warp 到 15 就能看到接敌演出自启
			_warp_gd(float(s.substr(10)))
		elif s == "--engage-preview":
			# 验收用（v37）：直接打开接敌预览页
			_want_engage_preview = true
		elif s == "--tree-tech":
			_force_tech = true
		elif s.begins_with("--event-test="):
			_event_test = int(s.substr(13))
		elif s == "--mars-test":
			_mars_test = true
		elif s.begins_with("--absorb="):
			_absorb_test = int(s.substr(9))
		elif s.begins_with("--gates-open="):
			_gates_open = int(s.substr(13))
		elif s.begins_with("--auto-start="):
			_auto_start = s.substr(13)
		elif s == "--compact":
			ui_compact = true
		elif s == "--skip-penalty":
			_skip_test = true
		elif s == "--scar-test":
			_scar_test = true
		elif s == "--route-test":
			_route_test = true
		elif s == "--eta-test":
			_eta_test = true
		elif s == "--result-panel":
			_result_panel = true
		elif s == "--spec-test":
			_spec_test = true
		elif s == "--event-test":
			_event_test = 1
		elif s == "--codex-open":
			_codex_open = true
		elif s.begins_with("--enemy-near="):
			# 调试：--enemy-near=N 把第 N 场敌星挪到母星旁边
			_near_enemy = clampi(int(s.substr(13)), 0, P.ENCOUNTER_COUNT - 1)
		elif s.begins_with("--buffer="):
			# 验收用（v52）：把内部渲染缓冲改成 N 倍（1=320×180，2=640×360），只看画面不跑断言
			var sc: int = clampi(int(s.substr(9)), 1, 3)
			if sub != null:
				sub.size = Vector2i(320 * sc, 180 * sc)
		elif s == "--tree-open":
			# 验收用（v32）：把独立的树浮层打开（默认是关的）
			_want_tree_open = true
		elif s == "--starmap-open":
			# 验收用（v49）：启动就把星图打开（截图用）
			_want_starmap_open = true
		elif s.begins_with("--starmap-pick="):
			# 验收用（v49）：先定好一个方向再截图，看"已定向"那一态
			_starmap_pick_demo = s.substr(15)
			_want_starmap_open = true
		elif s.begins_with("--tree-pick="):
			# 验收用（v31）：启动时预选一串树格，好截"选完之后的链"
			_tree_pick_demo = s.substr(12)
		elif s.begins_with("--elem-scroll="):
			# 验收用（v20）：把元素图往下滚 N 像素，好截到"同列父子"那段（合成燃料→炮膛）
			_elem_scroll = float(s.substr(14))
		elif s.begins_with("--scar="):
			# 验收用（v13）：伪造 N 场已结算战绩，把时间线疤痕的四种文案/配色一次画满。
			# 只往 schedule.fired_flags 与 encounter_log 里塞"已打完"的事实，不伪造数值表。
			# 跑法：<引擎> --path game --fixed-wait 30 --write-movie x.png -- --scar=4
			_seed_scars(clampi(int(s.substr(7)), 0, P.ENCOUNTER_COUNT))
		elif s == "--result":
			# 验收用（v6）：直接打一场并立刻结算，把 8 行结算面板摆出来
			#   跑法：<引擎> --path game -- --result   然后 SPACE/Enter/点面板 关它 → 应回银河
			isw = InterfaceSwitch.new(true)
			sim.cmd_engage(0)
			sim.enemy.damage(9999.0)
			sim.tick(0.02)
			_apply_interface()
			_result_probe = true

	# v152：进游戏第一件事是"造你自己的星球"（调试参数直接跳过）
	if _auto_start != "":
		start_run_single(_auto_start)
	if not _skip_builder() and _auto_start == "":
		var PB = load("res://src/view/planet_builder.gd")
		var pb = PB.new()
		pb.root_ref = self
		_building = true
		sim.paused = true            # 造星期间冻结模拟（time_scale 会被钳到 0.1，不能用它冻）
		var layer := CanvasLayer.new()
		layer.layer = 500     # 必须盖在 HUD（205/210 等）之上，否则按钮点不到
		add_child(layer)
		layer.add_child(pb)
## 结算面板实测（--result）：面板真的可见了吗、占多少缓冲 px、8 行都出全了吗
func _emit_result_probe() -> void:
	var visible_ok: bool = false
	var rect_txt: String = "—"
	var lines: Array = result_lines()
	if hud_ref != null and hud_ref.result_panel != null:
		var pr: Panel = hud_ref.result_panel
		visible_ok = pr.visible
		var s: float = P.hud_scale(get_viewport().size.x)
		rect_txt = "%.1f×%.1f 缓冲 px @ (%.1f,%.1f)" % [
			pr.size.x / s, pr.size.y / s, pr.position.x / s, pr.position.y / s]
	print("RESULT open=%s panel_visible=%s size=%s lines=%d" % [
		str(sim.result_open()), str(visible_ok), rect_txt, lines.size()])
	for i in range(lines.size()):
		print("  row%d %s" % [i + 1, String(lines[i])])

## v241：按界面换背景时间轴（战斗/经营/航行各一套）
func _apply_bg_timeline(iface: int) -> void:
	var BT = load("res://src/view/bg_timeline.gd")
	_bg_iface = iface
	var entries: Array = BT.for_iface(iface)
	if _bg_fast > 1.0:
		for e in entries:
			e["sec"] = float(e["sec"]) / _bg_fast
	if _bg_quad != null:
		_bg_quad.play_timeline(entries)
		# 回到航行且序列一致 → 恢复上次进度
		if iface == P.IFACE_GALAXY and not _show_state.is_empty() and _bg_quad.has_method("restore"):
			_bg_quad.restore(_show_state)
			_show_state = {}

# ============================ 主循环 ============================
## v276：把星球的屏幕坐标喂给五官层（只在经营 L0 与战斗两处）
func _sync_face() -> void:
	if hud == null or hud.face == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var iface: int = iface_code()
	var show_face: bool = false
	var pos: Vector2 = vp * 0.5
	var rad: float = 0.0
	if iface == P.IFACE_MANAGE and mgmt != null and mgmt.layer_index() == 0:
		# L0：球恒在屏幕正中，占屏高 53.3%（MgmtLayers 的硬指标）
		show_face = true
		rad = vp.y * 0.533 * 0.5
	elif iface == P.IFACE_COMBAT and arena != null and arena.camera != null:
		# 战斗：正交相机，直接投影我方球心
		var pl = arena.player
		if pl != null:
			pos = arena.camera.unproject_position(pl.global_position)
			var sz: float = arena.camera.size
			if sz > 1.0:
				rad = P.R * vp.y / sz
			show_face = rad > 8.0
	hud.face.set_on(show_face)
	if show_face:
		hud.face.place_at(pos, rad)
		# "血"= INT（planet_body 没有 hp 字段，完整性就是 INT 值）
		var ratio: float = 1.0
		if sim != null and sim.player != null:
			var lo: float = maxf(1.0, float(P.INT_FLOOR_ON_DEFEAT))
			var hi: float = maxf(lo + 1.0, float(P.INT_INIT))
			ratio = clampf((float(sim.player.int_val) - lo) / (hi - lo), 0.0, 1.0)
		hud.face.set_hp_ratio(ratio)


func _process(dt: float) -> void:
	# v267：自动存档（节流在 sim 里，这里只管喂 dt）。
	# 不按 paused_sim 拦：快照是纯数据，暂停时取一份反而更安全（不会取到半帧状态）。
	if sim != null:
		sim.autosave_if_due(dt)
	_sync_face()
	if _switch_demo:
		_switch_demo_t += dt
		var plan: Array = [0.5, 1.6, 2.7, 3.8]
		if _switch_demo_n < plan.size() and _switch_demo_t >= float(plan[_switch_demo_n]):
			_switch_demo_n += 1
			var targets: Array = [InterfaceSwitch.MANAGE, InterfaceSwitch.GALAXY,
				InterfaceSwitch.COMBAT, InterfaceSwitch.GALAXY]
			isw.request(int(targets[_switch_demo_n - 1]))
	# v205 调试：撒四档伤害飘字（看颜色/字号档位）
	if _scroll and _bg_quad == null:
		# 3D 背景板：挂到星系相机上（CanvasLayer 会盖住 3D，必须走这条路）
		var cam = gal.cam if gal != null and "cam" in gal else null
		if cam != null:
			_bg_quad = load("res://src/view/bg_quad.gd").new()
			cam.add_child(_bg_quad)
			_bg_quad.fit(cam, P.BUFFER_W, P.BUFFER_H)
			if _scroll_seq.strip_edges() == "":
				_apply_bg_timeline(isw.iface() if isw != null else 4)
			else:
				var seq: Array = []
				for part in _scroll_seq.split(","):
					seq.append(String(part).strip_edges())
				_bg_quad.play_sequence(seq, _scroll_step)
	if _bg_probe and _bg_quad != null:
		_bg_probe_n += 1
		if _bg_probe_n % 12 == 0 and _bg_quad.has_method("current_id"):
			var snap: Dictionary = _bg_quad.snapshot() if _bg_quad.has_method("snapshot") else {}
			print("[BG] iface=%d id=%s phase=%s idx=%d elapsed=%.2f/%.2f fade=%s" % [
				_bg_iface, String(_bg_quad.current_id()),
				String(_bg_quad.current_phase_str()),
				int(snap.get("index", -1)), float(snap.get("elapsed", -1.0)),
				float(_bg_quad.cur_sec()), str(_bg_quad.is_fading())])
	if _scroll and _bg_quad != null:
		if _scroll_seq.strip_edges() == "" and isw != null and isw.iface() != _bg_iface:
			# 离开航行：把长秀进度存下来，回来接着放（不回到第一段）
			if _bg_iface == P.IFACE_GALAXY and _bg_quad.has_method("snapshot"):
				_show_state = _bg_quad.snapshot()
			_apply_bg_timeline(isw.iface())
		_bg_quad.tick(dt)
	if false and _scroll and _bg_scroll == null:
		# 长卷背景：挂进 SubViewport（3D 世界在子视口里画）
		_bg_layer = CanvasLayer.new()
		_bg_layer.layer = -50
		sub.add_child(_bg_layer)
		_bg_scroll = load("res://src/view/bg_scroll.gd").new()
		_bg_scroll.size = Vector2(P.BUFFER_W, P.BUFFER_H)
		_bg_layer.add_child(_bg_scroll)
		var seq: Array = []
		for part in _scroll_seq.split(","):
			seq.append(String(part).strip_edges())
		_bg_scroll.play_sequence(seq, 18.0)
	if _scroll and _bg_scroll != null and _bg_scroll.has_method("tick"):
		_bg_scroll.tick(dt)
	if _bg_show and _bg_layer == null:
		# 放进 SubViewport：3D 世界在子视口里画，放到主视口会被盖住
		_bg_layer = CanvasLayer.new()
		_bg_layer.layer = -50
		sub.add_child(_bg_layer)
		var bs = load("res://src/view/bg_show.gd").new()
		bs.set_anchors_preset(Control.PRESET_FULL_RECT)
		bs.offset_right = 320.0
		bs.offset_bottom = 180.0
		_bg_layer.add_child(bs)
		if _bg_t > 0.0 and bs.director != null:
			bs.t = _bg_t
	if _bg_show and _bg_layer != null:
		var bs2 = _bg_layer.get_child(0)
		if bs2 != null and bs2.has_method("tick"):
			bs2.tick(dt)
	if _popup_test and not _popup_done and arena != null and arena.has_method("debug_popups"):
		_popup_done = true
		arena.debug_popups()

	# v117：新手引导（每 1.5 秒检查一次，条件达成自动推进）
	_tutorial_t += dt
	if _tutorial_t >= 1.5:
		_tutorial_t = 0.0
		tutorial_tick()
		var tt: String = tutorial_text()
		if tt != "" and tt != _tutorial_shown and hud != null and hud.has_method("push_event"):
			hud.push_event("引导：" + tt)
			_tutorial_shown = tt
	# v108：--codex-open 调试（等 HUD 建完再开）
	if _skip_test and not _codex_shown and sim != null:
		sim.schedule.mark_fled(0, 0.0)
		sim.schedule.mark_fled(1, 0.0)
		sim.schedule.consecutive_avoids = 2
		_codex_shown = true
	if _scar_test and not _codex_shown and sim != null:
		sim.economy.metal = 500.0
		sim.economy.energy = 500.0
		sim.cmd_build(3, P.B_SHIELD)
		sim.economy.slots[3]["remaining_gd"] = 0.0
		sim.economy.slots[3]["level"] = 1
		sim.economy.destroy_slot(3)
		if hud != null:
			hud.sel_slot = 3
		_codex_shown = true
	if _mars_test and not _codex_shown and sim != null:
		for i in range(P.ENCOUNTER_COUNT):
			sim.schedule.fired_flags[i] = true      # 别让遭遇打断（否则跳进战斗）
		sim.set_mode_manage()
		sim.tick(P.GATE_MARS_DEADLINE + 1.0)
		if hud != null and hud.has_method("set_tech_visible"):
			hud.set_tech_visible(true)
		_codex_shown = true
	if _absorb_test >= 0 and sim != null and not _codex_shown:
		sim.absorbed_count = _absorb_test
		if _absorb_test >= 1:
			sim.composition = {"metal": 0.70, "rock": 0.18, "water": 0.06, "core": 0.03, "ice": 0.03}
		_codex_shown = true
	if _gates_open > 0 and not _codex_shown and sim != null:
		sim.economy.rp = 9999.0
		sim.geo_steps["rock"] = 5
		sim.geo_steps["ocean"] = int(P.OXYGEN_SAFE_OCEAN)
		sim.absorbed_count = 1
		sim.organic_score = 999.0
		sim.organic_volatile = 999.0
		for i in range(_gates_open):
			var gi: int = int(sim.current_gate())
			# 时间门看的是"上一道门到现在"：把上一道门的年份往前推，别改时钟
			while sim.gate_years.size() < gi:
				sim.gate_years.append(0.0)
			if gi > 0:
				sim.gate_years[gi - 1] = sim.clock.gd_time - 999.0
			sim.advance_gate()
		_codex_shown = true
	if _route_test and not _codex_shown and sim != null:
		sim.pick_starmap("east")
		_codex_shown = true
	if _eta_test and not _codex_shown and sim != null:
		sim.economy.metal = 0.0
		sim.economy.energy = 0.0
		for i in [8, 9]:
			sim.economy.slots[i]["kind"] = P.B_MINE
			sim.economy.slots[i]["level"] = 1
			sim.economy.slots[i]["remaining_gd"] = 0.0
		_codex_shown = true
	if _result_panel and not _codex_shown and sim != null:
		sim.cmd_engage(0)
		sim.set_mode_combat()
		sim.awaiting_first_throw = false
		sim.economy.metal = 999.0
		sim.economy.energy = 999.0
		sim.cmd_attack(0)
		for i in range(40):
			sim.tick(0.05)
		sim.battle_result = P.BATTLE_WIN
		sim.panel_open = true
		_codex_shown = true
	if _spec_test and not _codex_shown and sim != null and hud != null:
		sim.economy.slots[0]["kind"] = P.B_MINE
		sim.economy.slots[0]["level"] = P.SPEC_LEVEL
		sim.economy.slots[1]["kind"] = P.B_POWER
		sim.economy.slots[1]["level"] = P.SPEC_LEVEL
		hud._cycle_spec_slot()
		_codex_shown = true
	if _event_test > 0 and not _codex_shown and sim != null and hud != null and hud.has_method("push_event"):
		match _event_test:
			2:
				sim.alliances = P.TALK_MAX + P.TALK_MAX_CLEAN_BONUS
				sim.battles_fought = 0
				sim._fire_event("ally_invite")
			3:
				sim.violence = P.VIOLENCE_TALK_BLOCK + 1.0
				sim._fire_event("warn_violence")
			_:
				sim._fire_event("first_blood")
		for e in sim.take_events():
			hud.push_event(String(e.get("text", "")))
		_codex_shown = true
	if _codex_open and not _codex_shown and hud != null and hud.has_method("_cycle_codex"):
		hud._cycle_codex()
		_codex_shown = true
	# v93：确定性事件 → HUD 提示条（一次性）
	if sim != null and hud != null:
		for e in sim.take_events():
			if hud.has_method("push_event"):
				hud.push_event(String(e.get("text", "")))
			elif hud.has_method("set_hint"):
				hud.set_hint(String(e.get("text", "")))
		# v146：关过一次结算面板后，把"预估 vs 实际"推一条
		if _want_prediction and hud.has_method("push_event"):
			_want_prediction = false
			var pt: String = sim.prediction_text() if sim.has_method("prediction_text") else ""
			if pt != "":
				hud.push_event(pt)
			if sim.has_method("prediction_bias_text"):
				var bt: String = sim.prediction_bias_text()
				if bt != "":
					hud.push_event(bt)

	if sim == null:
		return
	# 结算面板期：一切界面请求被拒（唯一解冻方 = 关面板）[v6 §6.2 硬规则 1]
	isw.panel_locked = sim.result_open()
	isw.tick(dt)
	_apply_cam_push()
	_push_progress_events()
	# 画面在过场**中点**换（遮罩此刻 alpha=1.0 全黑，换界面不会 pop）
	var swap: bool = isw.consume_swap()
	var ld: bool = isw.consume_landed()
	if swap or ld:
		_apply_interface()
	_apply_cover()
	# v44：页面开着时刷新"元素线/生命链"这些附加区块（面板自己判断该不该画）
	if hud != null and hud.tech_panel != null:
		if hud.tech_panel.has_method("render_mat_lines"):
			hud.tech_panel.render_mat_lines()
		if hud.tech_panel.has_method("render_life"):
			hud.tech_panel.render_life()
		if hud.tech_panel.has_method("render_geo_column"):
			hud.tech_panel.render_geo_column()
		if hud.tech_panel.has_method("render_structure"):
			hud.tech_panel.render_structure()
	# v49：--starmap-open 时把星图浮层打开（截图验收用）
	#   要对着接敌预览截图时不开，否则两层叠在一起
	if _want_starmap_open and not _want_engage_preview and hud != null and not _starmap_open:
		toggle_starmap()
	if _starmap_pick_demo != "" and sim != null and not _starmap_demo_done:
		_starmap_demo_done = true
		sim.pick_starmap(_starmap_pick_demo)
		if hud != null and hud.starmap_panel != null:
			hud.starmap_panel.refresh()      # 预选之后必须重画，否则截图还是未定向态
	# v37：--engage-preview 时把接敌预览页打开并刷新
	if _want_engage_preview and hud != null and hud.engage_panel != null:
		if _engage_panel == null:
			_engage_panel = hud.engage_panel
			_engage_panel.root_ref = self
		if not _engage_panel.visible:
			_engage_panel.visible = true
		_engage_panel.refresh()
	# 关面板 → 一律回 GALAXY（过场中途被拒就下一帧再试，绝不落回经营）
	if _want_galaxy and not isw.is_galaxy() and not isw.is_transitioning():
		if isw.request(InterfaceSwitch.GALAXY):
			_want_galaxy = false
	elif _want_galaxy and isw.is_galaxy():
		_want_galaxy = false
	if _tree_pick_demo != "" and sim != null and not _tree_demo_done:
		_tree_demo_done = true
		sim.economy.rp = 999.0
		sim.economy.mp = 999.0
		for id in _tree_pick_demo.split(","):
			sim.pick_tree(String(id).strip_edges())
		# 预选之后要让面板重画（否则截图还是选边前的样子）
		if hud != null and hud.tech_panel != null:
			hud.tech_panel.refresh()
	if _elem_scroll != 0.0 and not _elem_scrolled and hud != null and hud.tech_panel != null:
		hud.tech_panel.scroll_by(-_elem_scroll)
		_elem_scrolled = true
	if _probe:
		_probe_frames += 1
		if _probe_frames == 30:
			_emit_probe()
	if _audio_probe:
		_audio_probe_frames += 1
		if _audio_probe_frames == 20:
			_emit_audio_probe()
	if _result_probe:
		_probe_frames += 1
		if _probe_frames == 20:
			_emit_result_probe()
	# 过场期间 sim 暂停（不接受指令、不可取消）[总纲 §2.2]
	if isw.paused_sim():
		return
	match isw.iface():
		InterfaceSwitch.GALAXY: gal.tick(dt)
		InterfaceSwitch.COMBAT: arena.tick(dt)
		_: mgmt.tick(dt)
	_maybe_open_engage_preview()
	_maybe_auto_combat()

## 遭遇到点未抉择 → sim 已默认迎战，界面跟着过去。
## 航行界面走**接敌演出**（右移+推轨+敌星进画），经营界面直接切（那一层没有镜头语言可讲）。
## 遭遇到点 → 抉择窗口内**自动弹出接敌页**（v38）；超时仍由 sim 自动迎战，面板会自动关
func _maybe_open_engage_preview() -> void:
	if sim == null or sim.is_combat() or isw.is_transitioning():
		return
	if _engage_panel != null and _engage_panel.visible:
		return
	if sim.schedule.pending_index < 0:
		return
	open_engage()


func _maybe_auto_combat() -> void:
	if not sim.is_combat():
		return
	if isw.is_transitioning() or isw.is_combat():
		if _engage_panel != null:
			_engage_panel.visible = false
		return
	if isw.is_galaxy():
		gal.begin_engage()          # 已在演出中就返回 false，重复调用无害
		return
	isw.request(InterfaceSwitch.COMBAT)

func _apply_interface() -> void:
	var f: int = isw.iface()
	gal.visible = (f == InterfaceSwitch.GALAXY)
	arena.visible = (f == InterfaceSwitch.COMBAT)
	mgmt.visible = (f == InterfaceSwitch.MANAGE)
	# 科技树白模：只在经营界面显示（灰盒，先验交互）
	if hud != null and hud.has_method("set_tech_visible"):
		# v32：树是独立浮层，切界面一律关掉（原来"经营界面=树打开"会挡住下拉进星球）
		_tree_open = false
		hud.set_tech_visible(false)
		if _want_tree_open and f == InterfaceSwitch.MANAGE:
			hud.set_tech_visible(true)
			_tree_open = true
	if f == InterfaceSwitch.COMBAT:
		arena.camera.current = true
		if sim != null:
			sim.awaiting_first_throw = true      # v35：进战斗先停，等玩家开球
		# 进战斗前先把本场敌星外观套上：arena.tick 要等过场**走完**才跑，
		# 而遮罩在 300ms 就露画面了 ⇒ 晚套会在玩家眼前pops 一下颜色（v7 渲帧逮到）
		arena.sync_enemy_style()
		sim.set_mode_combat()
	elif f == InterfaceSwitch.GALAXY:
		gal.cam.current = true
		sim.set_mode_galaxy()
		gal.reset_cruise()          # 每次回港都复位到巡航机位（否则会留在上一场终帧）
	else:
		mgmt.cam.current = true
		sim.set_mode_manage()
	# v11：音乐跟着界面走（galaxy / combat / manage 各一首；缺素材就静音）
	if audio != null:
		audio.play_music(P.audio_music_key(f))

## 验收用（v13）：造出 N 场已结算战绩，让时间线疤痕的四种文案/颜色同时出现在一帧里
func _seed_scars(n: int) -> void:
	if sim == null:
		return
	var rs: Array = [P.BATTLE_WIN, P.BATTLE_LOSS, P.BATTLE_DRAW, P.BATTLE_TIMEOUT]
	var rp: Array = [2.5, 0.0, 1.5, 0.0]
	for i in range(min(n, rs.size())):
		sim.schedule.fired_flags[i] = true
		sim.encounter_log.append({"index": i, "result": rs[i], "rp": rp[i]})
	isw = InterfaceSwitch.new(false, true)      # 切银河，好看到底部时间条
	_apply_interface()

## 音频实测（--audio-probe）：只打一次，省得刷屏
func _emit_audio_probe() -> void:
	if audio == null:
		print("AUDIO no director")
		return
	var s: Dictionary = audio.snapshot()
	# headless 下 AudioServer 是 dummy，`playing` 不可信 ⇒ 打「载入了多长的曲子」
	print("AUDIO key=%s music_bus=%d sfx_bus=%d voices=%d len=%.1fs has_galaxy=%s has_hit=%s" % [
		String(s["music_key"]), int(s["music_bus"]), int(s["sfx_bus"]),
		int(s["sfx_voices"]), float(s["len"]), str(bool(s["has_galaxy"])),
		str(audio.has_sfx("hit"))])

## v295：把"做完了"变成一句话。只报**新增**的完工/吸收，不重复刷屏。
func _push_progress_events() -> void:
	if sim == null or hud == null or not hud.has_method("push_event"):
		return
	if sim.economy == null:
		return
	# —— 施工完工：只看 remaining 归零且之前没报过的位 ——
	var newly: Array = []
	for i in range(sim.economy.slots.size()):
		var sl: Dictionary = sim.economy.slots[i]
		var k: int = int(sl["kind"])
		var done: bool = k != P.B_NONE and float(sl["remaining_gd"]) <= 0.0 \
			and float(sl["total_gd"]) > 0.0 and float(sl["stopped_gd"]) <= 0.0
		if done and not _built_seen.has(i):
			newly.append(i)
	if not _built_primed:
		# 第一帧只做基线，避免开局把已有建筑全报一遍
		for i in newly:
			_built_seen[i] = true
		_built_primed = true
		newly = []
	for i in newly:
		_built_seen[i] = true
		var txt: String = sim.build_done_text(i) if sim.has_method("build_done_text") else ""
		if txt != "":
			hud.push_event(txt)

	# —— 层级推进：progress_layer 变了就说一句（门链展开数量会跟着变）——
	var lay: int = int(sim.progress_layer()) if sim.has_method("progress_layer") else 0
	if _last_layer < 0:
		_last_layer = lay
	elif lay > _last_layer:
		var t2: String = sim.layer_advance_text(_last_layer, lay) if sim.has_method("layer_advance_text") else ""
		if t2 != "":
			hud.push_event(t2)
		_last_layer = lay

	# —— 遭遇来袭：每场开打报一次（手动迎战与自动接敌都算）——
	if sim.is_combat() and int(sim.battle_index) >= 0 and int(sim.battle_index) != _enc_noticed:
		_enc_noticed = int(sim.battle_index)
		if sim.has_method("encounter_text"):
			hud.push_event(sim.encounter_text(_enc_noticed))

	# —— 连败预警：跨过"再输就击毁"那条线时报一次 ——
	var dwarn: String = sim.defeat_warning_text() if sim.has_method("defeat_warning_text") else ""
	if dwarn != "" and int(sim.defeats) != _defeat_warned:
		_defeat_warned = int(sim.defeats)
		hud.push_event(dwarn)

	# —— 吸收完成：吸收数上升就报一句（球色/地形已经在变，这里补一句"发生了什么"）——
	var ab: int = int(sim.absorbed_count)
	if _last_abs_seen < 0:
		_last_abs_seen = ab
	elif ab > _last_abs_seen:
		hud.push_event(sim.absorb_done_text() if sim.has_method("absorb_done_text")
			else "吸收完成：已吞下 %d 颗" % ab)
		_last_abs_seen = ab


## v294：当前该被推镜的相机（跟着 isw.iface() 走）
func _view_camera() -> Camera3D:
	match isw.iface():
		P.IFACE_COMBAT:
			return arena.camera if arena != null and is_instance_valid(arena) else null
		P.IFACE_MANAGE:
			return mgmt.cam if mgmt != null and "cam" in mgmt else null
		_:
			return gal.cam if gal != null and "cam" in gal else null


## v294：切换期间给相机一个 sin 包络的横向偏移 —— 世界被"甩"向一侧再回来。
##   只在过渡中非零；过渡结束写回 base（保证精确归零，不留后遗症）。
func _apply_cam_push() -> void:
	var cam: Camera3D = _view_camera()
	var trans: bool = isw.is_transitioning()
	if trans and not _was_trans:
		# 起步方向：往银河（4）为正、往战斗（0）为负 —— 和暗边的扫向一致
		_cam_push_dir = signf(float(isw.target_of(isw.state)) - float(isw.from_state))
		if _cam_push_dir == 0.0:
			_cam_push_dir = 1.0
	_was_trans = trans
	if cam != null and cam != _cam_push_cam:
		if _cam_push_cam != null and is_instance_valid(_cam_push_cam):
			_cam_push_cam.h_offset = _cam_push_base.x
			_cam_push_cam.v_offset = _cam_push_base.y
		_cam_push_cam = cam
		_cam_push_base = Vector2(cam.h_offset, cam.v_offset)
	if cam == null:
		return
	var push: float = 0.0
	if trans:
		push = P.CAM_PUSH_AMP * sin(PI * clampf(isw.blend(), 0.0, 1.0)) * _cam_push_dir
	cam.h_offset = _cam_push_base.x + push
	if _switch_demo:
		print("[PUSH] blend=%.2f dir=%+.0f h=%+.3f trans=%s" % [
			isw.blend(), _cam_push_dir, cam.h_offset, str(trans)])


## v293：三界面切换不再"黑场闪一下"，改成轨道切入（暗边带肢体亮边从右扫过）
func _apply_cover() -> void:
	if cover == null:
		return
	if not isw.is_transitioning():
		cover.visible = false
		return
	cover.visible = true
	if _cover_mat == null:
		var sh: Shader = load("res://shaders/orbit_cover.gdshader")
		if sh == null:
			# 兜底：shader 丢了就退回原来的纯黑淡入淡出，绝不黑屏卡死
			cover.material = null
			cover.color = Color(0.02, 0.03, 0.06, isw.cover_alpha())
			return
		_cover_mat = ShaderMaterial.new()
		_cover_mat.shader = sh
		cover.material = _cover_mat
	cover.color = Color(1, 1, 1, 1)
	_cover_mat.set_shader_parameter("prog", clampf(isw.blend(), 0.0, 1.0))
	_cover_mat.set_shader_parameter("strength", 1.0)

## 取景实测（--probe）：球径、球心、点球命中的三个判据
func _emit_probe() -> void:
	if isw.iface() != InterfaceSwitch.GALAXY:
		print("PROBE skip (iface=%d)" % isw.iface())
		return
	var pos: Vector2 = gal.planet_screen_pos()
	var px: float = gal.planet_screen_px()
	var hit_c: bool = gal.hit_planet(pos)
	var hit_l: bool = gal.hit_planet(pos + Vector2(-40.0, 0.0))
	print("PROBE planet_px=%.2f planet_pos=(%.2f,%.2f) frac=(%.3f,%.3f) hit_center=%s hit_off40=%s"
		% [px, pos.x, pos.y, pos.x / float(P.BUFFER_W), pos.y / float(P.BUFFER_H),
			str(hit_c), str(hit_l)])

## 验收用快进：把 sim 推进到第 p_gd 个游戏日（**走真实排程**，不伪造 is_combat）
## 只在 --warp-gd=N 时调用；每步 0.25s 是为了让 GD 记账与排程判定落在同一步内
## ⚠️ 必须在 `sim.is_combat()` 一出现就 break：进入战斗后 gd_time **冻结**，
##    否则 while 条件永远成立 ⇒ 空转 1500 秒战斗，敌 AI 把人打到保底 15（第一版就是这么翻车的）
## 验收用（--rings=N）：把 N 段环段直接摆成「已完工」状态。
## 只改 economy.slots 的等级与完工位（等同施工走完），**不伪造半径** —— 半径由 sim 自己推。
func _grant_rings(n: int) -> void:
	var need: int = clampi(n, 0, P.BODY_STAGE_COUNT - 1)
	var left: int = need
	for i in range(P.SLOT_COUNT):
		if left <= 0:
			break
		if int(P.SLOT_LAYER[i]) != 0:      # 环段只能进 L0
			continue
		var s: Dictionary = sim.economy.slots[i]
		var lv: int = mini(left, P.SLOT_LEVEL_MAX)
		s["kind"] = P.B_RING
		s["level"] = lv
		s["remaining_gd"] = 0.0
		s["total_gd"] = 0.0
		left -= lv
	sim._sync_body_radius()

func _warp_gd(p_gd: float) -> void:
	if sim == null:
		return
	var guard: int = 0
	while sim.clock.gd_time < p_gd and not sim.is_combat() and guard < 6000:
		sim.tick(0.25)
		guard += 1

# ============================ 航行界面的两个出口（由 galaxy_view 回调）============================
## 接敌演出走完 → 切战斗
func galaxy_engage_ready() -> void:
	if not isw.request(InterfaceSwitch.COMBAT):
		hud_set("接敌：界面正忙")

## 下潜演出走完 → 落到经营 L0（= 四层的入口）
func galaxy_dive_ready() -> void:
	mgmt.set_layer_instant(0)
	if not isw.request(InterfaceSwitch.MANAGE):
		hud_set("下潜：界面正忙")

# ============================ 输入路由 ============================
## 屏幕坐标 → 320×180 缓冲坐标（所有层的画面都渲在缓冲里，读像素尺寸才有意义）
func to_buffer(pos: Vector2) -> Vector2:
	var vp: Vector2 = get_viewport().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return Vector2.ZERO
	return Vector2(pos.x * float(P.BUFFER_W) / vp.x, pos.y * float(P.BUFFER_H) / vp.y)

func _unhandled_input(event: InputEvent) -> void:
	# v154：开局选母星期间不接管任何输入
	if _building:
		return
	# v40：战斗里**右键 = 主动攻击**（朝对手突进）；左键仍是朝方向投掷
	if sim != null and isw.iface() == InterfaceSwitch.COMBAT and event is InputEventMouseButton:
		var mb_r := event as InputEventMouseButton
		if mb_r.button_index == MOUSE_BUTTON_RIGHT and mb_r.pressed:
			sim.cmd_strike()
			return
	# v35：战斗里**左键朝方向投掷**（只有碰撞，不生成投射物）
	if sim != null and isw.iface() == InterfaceSwitch.COMBAT and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_throw_from = mb.position
				return
			if _throw_from != Vector2.ZERO:
				var drag: Vector2 = mb.position - _throw_from
				_throw_from = Vector2.ZERO
				if drag.length() > 8.0 and sim.battle_index == 0:
					# 只有第 1 场能像弹弓一样拖拽（之后只能向前发射）
					var pw: float = drag.length() / P.THROW_DRAG_FULL_PX + P.THROW_POWER_MIN
					sim.cmd_throw(drag.x, drag.y, pw)
				elif drag.length() > 8.0:
					# 之后：只能朝"当前朝向前方"发射
					var fx: float = sim.player.vel_x
					var fy: float = sim.player.vel_y
					if absf(fx) < 1e-4 and absf(fy) < 1e-4:
						fx = 1.0
					var pw2: float = drag.length() / P.THROW_DRAG_FULL_PX + P.THROW_POWER_MIN
					sim.cmd_throw(fx, fy, pw2)
				else:
					var c: Vector2 = get_viewport().get_visible_rect().size * 0.5
					var d: Vector2 = mb.position - c
					if d.length() > 8.0:
						sim.cmd_throw(d.x, d.y)           # 单击 = 朝那个方向的普通力度
				return
	if sim == null or isw.input_locked():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# ---- 航行界面：点球 = 坠入经营 ----
		if isw.is_galaxy():
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not mb.double_click:
				if gal.cinematic():
					return
				if gal.hit_planet(to_buffer(mb.position)):
					hud_set("下潜：坠入星球")
					gal.begin_dive()
				else:
					hud_set("要点星球本体才能下去")
			return
		# 双击：射线命中主体 → 下潜一层（经营界面）
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and mb.double_click:
			if isw.is_manage():
				if mgmt.drill_at(to_buffer(mb.position)):
					hud_set("钻取：" + mgmt.layer_label())
				else:
					hud_set("双击要落在星球本体上")
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			# 缺陷 5：左键点中位标记（热区 16×16 缓冲 px）→ 选中并高亮
			if mb.pressed and isw.is_manage():
				var idx: int = mgmt.pick_slot(to_buffer(mb.position))
				if idx >= 0:
					_select_slot(idx)
		# 右键：上浮一层；已在 L0 就回航行界面
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and isw.is_manage():
			if not mgmt.surface():
				if mgmt.layers.is_transitioning():
					hud_set("钻取中，不可取消")
				else:
					hud_set("回航行界面")
					isw.request(InterfaceSwitch.GALAXY)
			else:
				hud_set("上浮：" + mgmt.layer_label())
	elif event is InputEventMouseMotion and _dragging and isw.is_manage():
		var mm := event as InputEventMouseMotion
		mgmt.drag(mm.relative.x, mm.relative.y)
	elif event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		if _starmap_open:
			_starmap_open = false
			if hud != null:
				hud.set_starmap_visible(false)
			return
		if isw.is_manage():
			cmd_surface()

func cmd_surface() -> bool:
	if isw.is_galaxy() or isw.is_combat():
		return false
	if mgmt.surface():
		return true
	# 已在 L0（顶）⇒ 上一级就是航行界面
	if mgmt.layers != null and mgmt.layers.is_transitioning():
		hud_set("钻取中，不可取消")
		return false
	return isw.request(InterfaceSwitch.GALAXY)

## 缺陷 5：位拾取落地——HUD 负责选中态与按钮，L3 顺手触发深层钻探（每位 1 次，重复点会被拒）
func _select_slot(idx: int) -> void:
	if hud_ref != null and hud_ref.has_method("select_slot"):
		hud_ref.select_slot(idx)
	if mgmt.layer_index() == 3 and mgmt.can_order_slot(idx):
		cmd_deep_drill(idx)

# ---- 缺陷 4：每层独占动作（L1 补给装填 / L3 深层钻探）----
## L1 补给装填：每局 1 次，下场战斗开局 E +60（数值全从 P.RESUPPLY_* 来）
func can_resupply() -> bool:
	if not isw.is_manage():
		return false
	if mgmt.layer_index() != 1:
		return false
	return sim.resupply_available()

func cmd_resupply() -> Dictionary:
	if not isw.is_manage():
		return {"ok": false, "reason": "不在经营界面"}
	if mgmt.layer_index() != 1:
		return {"ok": false, "reason": "补给装填只在 L1 近轨道可用"}
	var r: Dictionary = sim.cmd_resupply()
	if bool(r["ok"]):
		hud_set("补给已装填：下一场战斗开局 E +%d" % int(r["energy"]))
	return r

## L3 深层钻探：一次性 M +40，每位 1 次（点矿塔位触发）
func cmd_deep_drill(index: int) -> Dictionary:
	if not isw.is_manage():
		return {"ok": false, "reason": "不在经营界面"}
	if mgmt.layer_index() != 3:
		return {"ok": false, "reason": "深层钻探只在 L3 地下可用"}
	var r: Dictionary = sim.cmd_deep_drill(index)
	if bool(r["ok"]):
		hud_set("深层钻探：位%d M +%d" % [index + 1, int(r["metal"])])
	else:
		hud_set("不能钻探：" + String(r["reason"]))
	return r

func hud_set(s: String) -> void:
	last_status = s
	if hud_ref != null and hud_ref.has_method("set_status"):
		hud_ref.set_status(s)

## 底栏**临时**提示（2s 后自动回到底栏原内容；不覆盖永久状态行）[v6 §1.4 需求 #11]
## 轰炸被拒这类「一次性反馈」走这里，不走 set_status —— 否则打完那一刻的状态被永久盖住
func hud_hint(s: String) -> void:
	last_status = s
	if hud_ref != null and hud_ref.has_method("set_hint"):
		hud_ref.set_hint(s)

## 两球球心距（顶栏「距 x.x」读数用）。**每帧现算，view 一律不缓存、不累计** [需求 #11]
func ball_distance() -> float:
	if sim == null or sim.player == null or sim.enemy == null:
		return 0.0
	var dx: float = sim.enemy.pos_x - sim.player.pos_x
	var dy: float = sim.enemy.pos_y - sim.player.pos_y
	return sqrt(dx * dx + dy * dy)

# ============================ 对 HUD 的门面（HUD 只发指令，不碰 sim）============================
func is_manage_view() -> bool:
	return isw.is_manage()

func is_galaxy_view() -> bool:
	return isw.is_galaxy()

## HUD 选布局用：0 战斗 / 2 经营 / 4 航行（= InterfaceSwitch 终态编号 = P.IFACE_*）
func iface_code() -> int:
	return isw.iface()

## 航行界面是否正处于演出中（接敌/下潜）—— HUD 用它改底栏文案
func galaxy_cinematic() -> bool:
	return gal.cinematic()

func is_transitioning() -> bool:
	return isw.is_transitioning()

func layer_name() -> String:
	if isw.is_transitioning():
		return "界面切换中…"
	match isw.iface():
		InterfaceSwitch.GALAXY: return "航行 · 银河"
		InterfaceSwitch.COMBAT: return "战斗界面"
		_: return mgmt.layer_label()

## 科技/魔法树（v27）：视图只调这些，数值全在 sim
## 树是**独立浮层**（v32）：不跟着界面自动开，只能由 Tab（非战斗）或 --tree-open 打开
func toggle_tree() -> bool:
	if sim == null:
		return false
	if sim.is_combat():
		return false                      # 战斗中不给开（时间是真的，不看论文）
	_tree_open = not _tree_open
	if _tree_open and _starmap_open:
		_starmap_open = false              # 两个浮层不同时开
		if hud != null:
			hud.set_starmap_visible(false)
	if hud != null:
		hud.set_tech_visible(_tree_open)
	return _tree_open


func has_human() -> bool:
	# v44：人真的出现了才算（生命链走到最后一格）；--tree-tech 仍可预览技术页
	if _force_tech:
		return true
	return sim != null and sim.has_human()


## 说客（v59）：发一次意识波
## v80：给第一个够条件的槽位选专精（Z = 方案一，X = 方案二）
## v121：给指定槽位选专精（界面选择用）
func cmd_specialize_at(index: int, spec: int) -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "无 sim"}
	return sim.cmd_specialize(index, spec)


func spec_candidates() -> Array:
	return [] if sim == null else sim.spec_candidates()


func spec_slot_label(index: int) -> String:
	return "" if sim == null else sim.spec_slot_label(index)


func spec_options(index: int) -> Array:
	return [] if sim == null else sim.spec_options(index)


func cmd_specialize_auto(spec: int) -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "无 sim"}
	var idx: int = sim.first_spec_candidate()
	if idx < 0:
		return {"ok": false, "reason": "没有 3 级以上的建筑可专精"}
	return sim.cmd_specialize(idx, spec)


## v94：盟军舰队
func cmd_accept_invite() -> Dictionary:
	return {"ok": false, "reason": "无 sim"} if sim == null else sim.cmd_accept_invite()


func cmd_hire_fleet() -> Dictionary:
	return {"ok": false, "reason": "无 sim"} if sim == null else sim.cmd_hire_fleet()


func fleet_state() -> Dictionary:
	if sim == null:
		return {"joined": false, "fleet": 0, "max": P.FLEET_MAX}
	return {"joined": sim.joined_alliance, "betrayed": sim.betrayed,
		"fleet": sim.fleet, "max": P.FLEET_MAX,
		"can_hire": bool(sim.can_hire_fleet()["ok"])}


## v117：新手引导——按顺序只推一条，条件达成后自动进下一条
var tutorial_done: Array = []
var _tutorial_t: float = 0.0
var _tutorial_shown: String = ""

func tutorial_text() -> String:
	if sim == null:
		return ""
	# ① 第一场：没有资源，只能用身体撞
	if not tutorial_done.has("hit") and sim.battles_fought == 0:
		if sim.is_combat():
			return "右键「突进」撞上去——现在没有金属，弹弓打不出来"
		return "第 12 年会有第一场遭遇：右键突进，撞死它"
	# ② 赢了要吸收，那是唯一的材料来源
	if not tutorial_done.has("absorb") and int(sim.absorbed_count) == 0 and sim.battles_fought > 0:
		return "按 Tab 打开物质页 → 吸收它（这是你唯一的材料）"
	# ③ 改造母星：**先教"推第一格"，再教"推够四格"**
	#    v288：原顺序把 geo（要求 geo_step==0）放在 geo2（要求 geo_step>=4）之后，
	#    导致 geo 这条提示**永远不可能显示**（死文案）。现在反过来。
	if not tutorial_done.has("geo") and int(sim.geo_step) == 0:
		return "按 Tab 打开物质页 → 选一个地形倾向，推进地质（每格 20 能量）"
	if not tutorial_done.has("geo2") and int(sim.geo_step) < int(P.LIFE_AIR_ROCK_STEP) + int(P.LIFE_AIR_OCEAN_STEP):
		return "继续推地质：水 + 陆地 + 大气都要够（岩石 4 / 海洋 2）"
	# ④ 生态齐了就把生命推到人
	if not tutorial_done.has("human") and not sim.has_human():
		return "生态稳定了：在物质页把生命推到「人」（要科技点）"
	# ⑤ 有人之后才谈建造
	if not tutorial_done.has("build") and int(sim.economy.built_count) == 0 and sim.has_human():
		return "现在能建了：物质页里建一座电厂（60 金属 / 10 能量）"
	# ④ 之后才是看页/推地质/生命
	if not tutorial_done.has("open_page") and not _tree_open:
		return "按 Tab 打开「星球物质」页"
	if not tutorial_done.has("life") and int(sim.life_step) == 0 and not sim.life_ready():
		return "生命缺条件：面板上五条清单逐条补"
	# v199：分层揭示——第 1、2 层先不提盟约/谈判
	if not tutorial_done.has("talk") and int(sim.alliances) == 0 and sim.battles_fought == 0 \
			and sim.progress_layer() >= 3:
		return "按 T 发意识波换盟约（花 25 能量）"
	return ""


func tutorial_tick() -> void:
	if sim == null:
		return
	if sim.battles_fought > 0 and not tutorial_done.has("hit"):
		tutorial_done.append("hit")
	if int(sim.absorbed_count) > 0 and not tutorial_done.has("absorb"):
		tutorial_done.append("absorb")
	if int(sim.economy.built_count) > 0 and not tutorial_done.has("build"):
		tutorial_done.append("build")
	if int(sim.geo_step) >= int(P.LIFE_AIR_ROCK_STEP) + int(P.LIFE_AIR_OCEAN_STEP) \
			and not tutorial_done.has("geo2"):
		tutorial_done.append("geo2")
	if sim.has_human() and not tutorial_done.has("human"):
		tutorial_done.append("human")
	if _tree_open and not tutorial_done.has("open_page"):
		tutorial_done.append("open_page")
	if int(sim.geo_step) > 0 and not tutorial_done.has("geo"):
		tutorial_done.append("geo")
	if sim.has_human() and not tutorial_done.has("life"):
		tutorial_done.append("life")
	if (int(sim.alliances) > 0 or sim.battles_fought > 0) and not tutorial_done.has("talk"):
		tutorial_done.append("talk")


func adjacency_state(index: int) -> Dictionary:
	if sim == null:
		return {"mult": 1.0, "built": 0}
	var layer: int = int(P.SLOT_LAYER[index])
	var built: int = 0
	for j in range(sim.economy.slots.size()):
		if int(P.SLOT_LAYER[j]) != layer or j == index:
			continue
		var sl: Dictionary = sim.economy.slots[j]
		if int(sl["kind"]) != P.B_NONE and int(sl["level"]) > 0:
			built += 1
	return {"mult": sim.adjacency_mult(index), "built": built,
		"layer_mult": sim.layer_spec_mult(layer)}


func skip_penalty_text() -> String:
	return "" if sim == null else sim.skip_penalty_text()


func decision_history() -> String:
	return "" if sim == null else sim.decision_history()


func codex_lines() -> Array:
	return [] if sim == null else sim.codex_lines()


func cmd_devour_burst() -> Dictionary:
	return {"ok": false, "reason": "无 sim"} if sim == null else sim.cmd_devour_burst()


func cmd_primal_call() -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "无 sim"}
	return sim.cmd_primal_call()


func content_state() -> Dictionary:
	if sim == null:
		return {"four_d": false, "primal": false, "primal_ok": false, "reason": ""}
	var chk: Dictionary = sim.can_primal_call()
	return {"four_d": sim.four_d_seen, "primal": sim.primal_called,
		"primal_ok": bool(chk.get("ok", false)), "reason": String(chk.get("reason", "")),
		"ending": sim.ending_id(), "ending_text": sim.ending_text()}


func cmd_call_aid() -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "无 sim"}
	return sim.cmd_call_aid()


func cmd_talk() -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "无 sim"}
	return sim.cmd_talk()


func violence_state() -> Dictionary:
	if sim == null:
		return {"violence": 0.0, "blocked": false}
	return {"violence": sim.violence,
		"blocked": sim.violence >= P.VIOLENCE_TALK_BLOCK,
		"eta_years": sim.violence_eta_years()}


func alliance_state() -> Dictionary:
	if sim == null:
		return {"alliances": 0, "next_aggro": 0.0}
	return {"alliances": sim.alliances, "next_aggro": sim.encounter_aggro(0)}


func set_core(mat: String) -> bool:
	return false if sim == null else sim.set_core(mat)


func set_mantle(mat: String) -> bool:
	return false if sim == null else sim.set_mantle(mat)


func set_shell(mat: String) -> bool:
	return false if sim == null else sim.set_shell(mat)


func structure_state() -> Dictionary:
	if sim == null:
		return {"shell": "", "share": 0.0, "bonus": {}}
	return {"shell": sim.shell_mat, "mantle": sim.mantle_mat, "core": sim.core_mat,
		"mass_penalty": sim.structure_mass_penalty(),
		"share": sim.shell_share(),
		"bonus": sim.structure_bonus()}


func advance_geo_line(line: String) -> Dictionary:
	return {"ok": false, "reason": "未就绪"} if sim == null else sim.advance_geology(line)


func advance_gate() -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "无 sim"}
	var r: Dictionary = sim.advance_gate()
	# v299：过门提示由 sim 的 gate 事件统一发（这里再 push 会变成两条横幅）
	return r


func is_doomed() -> bool:
	return false if sim == null else sim.is_doomed()


func doom_reason() -> String:
	return "" if sim == null else sim.doom_reason()


func gate_state(i: int) -> Dictionary:
	return {} if sim == null else sim.gate_state(i)


func gate_lines_visible() -> Array:
	return [] if sim == null else sim.gate_lines_visible()


func progress_layer() -> int:
	return 0 if sim == null else sim.progress_layer()


func gate_lines() -> Array:
	return [] if sim == null else sim.gate_lines()


func current_gate() -> int:
	return 0 if sim == null else int(sim.current_gate())


func advance_life() -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "未就绪"}
	return sim.advance_life()


func life_state() -> Dictionary:
	# v192：只暴露"门/阶段"信息；旧的三条件（conditions）已退役，UI 不再读
	if sim == null:
		return {"step": 0, "stage_name": "Ⅰ 荒芜", "label": ""}
	return {"step": sim.geo_step, "stage_name": sim.life_stage_name(),
		"label": sim.geology_label(), "stage": sim.life_stage(),
		"gate": sim.current_gate()}


func tree_open() -> bool:
	return _tree_open


# ---------------------------------------------------------------- 星图（v49 白模）
## 和树一样是**独立浮层**：M 开关，不切界面、不抢 Tab/F。
var _starmap_open: bool = false

func toggle_starmap() -> bool:
	if sim == null:
		return false
	if sim.is_combat():
		return false                       # 战斗中不给看地图（时间是真的）
	_starmap_open = not _starmap_open
	if _starmap_open and _tree_open:
		_tree_open = false                 # 两个浮层不同时开，避免压在一起
		if hud != null:
			hud.set_tech_visible(false)
	if hud != null:
		hud.set_starmap_visible(_starmap_open)
	return _starmap_open


func starmap_open() -> bool:
	return _starmap_open


func starmap():
	return null if sim == null else sim.starmap


func pick_starmap(dir: String) -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "未就绪"}
	return sim.pick_starmap(dir)


func pick_mat(id: String) -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "未就绪"}
	var r: Dictionary = sim.pick_mat(id)
	if hud != null and hud.has_method("push_event"):
		if bool(r.get("ok", false)):
			hud.push_event(sim.mat_pick_text(id))
		else:
			var why: String = String(r.get("reason", ""))
			# 同一条失败原因只报一次，避免连点刷屏
			if why != "" and not _pick_fail_seen.has(why):
				_pick_fail_seen[why] = true
				hud.push_event("点不了：" + why)
	return r


func mat_picked() -> Array:
	return [] if sim == null else sim.mat_picked


func material_routes() -> Array:
	return [] if sim == null else sim.routes_unlocked


func tree_picked() -> Array:
	return [] if sim == null else sim.tree_picked

func pick_tree(id: String) -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "开局未就绪"}
	return sim.pick_tree(id)

func geo_state() -> Dictionary:
	if sim == null:
		return {"bias": "", "step": 0, "label": "", "max": 0}
	return {"bias": sim.geo_bias, "step": sim.geo_step,
		"steps": sim.geo_steps.duplicate(),
		"label": sim.geology_label(), "max": P.GEO_MAX_STEP,
		"stage_name": "Ⅰ 荒芜" if sim.life_stage() == 1 else (
			"Ⅱ 生命" if sim.life_stage() == 2 else "Ⅲ 人")}

func choose_bias(key: String) -> bool:
	return false if sim == null else sim.choose_bias(key)

func advance_geology() -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "开局未就绪"}
	return sim.advance_geology()

## 元素图（v14）：视图只调这两个，数值全在 sim
func elements_unlocked() -> Array:
	return [] if sim == null else sim.elements

func learn_element(id: String) -> Dictionary:
	if sim == null:
		return {"ok": false, "cost": 0.0}
	var ET = load("res://src/sim/element_tree.gd")
	var before: Dictionary = ET.effects(sim.elements)
	var r: Dictionary = sim.learn_element(id)
	if bool(r.get("ok", false)) and hud != null and hud.has_method("push_event"):
		hud.push_event(sim.element_learn_text(id, before, float(r.get("cost", 0.0))))
	return r

## 科技树（v12 白模，grid3x3 回退路径）：视图只调这两个，数值全在 sim
func tech():
	return null if sim == null else sim.tech

func buy_tech(id: String) -> bool:
	if sim == null:
		return false
	return sim.tech.buy(id, sim.economy)

func economy():
	return sim.economy

func player_int() -> float:
	return sim.player.int_val

func enemy_int() -> float:
	return sim.enemy.int_val if isw.is_combat() else 0.0

func build_gd_left() -> float:
	return mgmt.build_gd_left()

func encounter_count() -> int:
	return sim.schedule.count_fired()

func cmd_tilt(v: float) -> void: sim.player.set_tilt(v)
func cmd_spin(v: float) -> void: sim.player.set_spin(v)
func cmd_bounce(b: float) -> void: sim.player.set_rho((P.RHO_BOUNCE_A - b) / P.RHO_BOUNCE_B)
## v35：Space 不再发弹弓（投射物退役），改成"朝当前朝向扔球"
func cmd_throw_fallback() -> void:
	if sim == null:
		return
	var dx: float = 1.0
	var dy: float = 0.0
	if sim.player != null:
		dx = sim.player.vel_x
		dy = sim.player.vel_y
		if absf(dx) < 1e-3 and absf(dy) < 1e-3:
			dx = 1.0
	sim.cmd_throw(dx, dy)


func cmd_attack() -> void: arena.cmd_attack()
func cmd_slam() -> void: arena.cmd_slam()

## 地表轰炸（K）——三道闸（前摇/距离/CD/资源）全在 sim，view 只转发并回写提示
func cmd_bombard() -> Dictionary:
	var r: Dictionary = sim.cmd_bombard()
	if bool(r["ok"]):
		hud_set("地表轰炸：前摇 %.1fs（期间禁狂顶、不可取消）" % float(r["windup"]))
		return r
	# 被拒：优先用 sim 给的一行话（数字来自 sim 的同一次计算），没有就退回通用文案
	var hint: String = String(r.get("hint", "轰炸：" + String(r.get("reason", "不能用"))))
	hud_hint(hint)
	return r

## 急救修补（L）——+12 INT，同场 ≤2 次
func cmd_repair() -> Dictionary:
	var r: Dictionary = sim.cmd_repair()
	if bool(r["ok"]):
		hud_set("急救修补：前摇 %.1fs" % float(r["windup"]))
	else:
		hud_set("不能修补：" + String(r["reason"]))
	return r

## 关结算面板：**入账那一帧** → 一律回银河（不回经营）[v6 §6.1 / §6.2]
## 接敌预览页（v37）：开打之前先看构成与好战，再选交战/掠过
func open_engage() -> bool:
	if sim == null or spin_locked():
		return false
	if _engage_panel == null and hud != null:
		_engage_panel = hud.engage_panel
	if _engage_panel == null:
		return false
	_engage_panel.root_ref = self
	_engage_panel.visible = true
	_engage_panel.move_to_front()
	_engage_panel.refresh()
	return true


func close_engage() -> void:
	if _engage_panel != null:
		_engage_panel.visible = false


func engage_now() -> void:
	close_engage()
	# 复用现有迎战入口（走真实排程，不伪造战斗状态）
	if sim != null:
		sim.cmd_engage(0)
	gal.begin_engage()


## 接敌页上的「掠过」（v38）：不打也不付钱；好战高则被拒、扣三样并强制开打
func cmd_flee() -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "未就绪"}
	var i: int = sim.schedule.pending_index
	var r: Dictionary = sim.flee_encounter(i)
	if bool(r.get("ok", false)):
		close_engage()
		hud_set("掠过：本场无战利品")
		_want_galaxy = true
		if not isw.is_transitioning() and isw.request(InterfaceSwitch.GALAXY):
			_want_galaxy = false
	else:
		var c: Dictionary = r.get("cost", {})
		if bool(r.get("forced", false)):
			hud_set("没逃掉：M-%.0f E-%.0f INT-%.1f，被迫接战" % [
				float(c.get("m", 0.0)), float(c.get("e", 0.0)), float(c.get("hp", 0.0))])
			cmd_engage()
		else:
			hud_set("不能掠过：" + String(r.get("reason", "")))
	return r


func flee_now() -> Dictionary:
	var r: Dictionary = {"ok": false, "reason": "未就绪"}
	if sim == null:
		return r
	r = sim.attempt_flee()
	if bool(r.get("ok", false)):
		_want_galaxy = true
		if not isw.is_transitioning() and isw.request(InterfaceSwitch.GALAXY):
			_want_galaxy = false
	elif sim.battle_result == P.BATTLE_TIMEOUT:
		_want_galaxy = true
	return r


func spin_locked() -> bool:
	return isw.is_transitioning()


## 能不能吸收（结算面板按钮的可用性；HUD 只读这一个）
func can_absorb() -> bool:
	return sim != null and sim.battle_result == P.BATTLE_WIN and not sim.absorbed_this_battle


## 结算面板点「吸收物质」（v35）
func cmd_absorb() -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "未就绪"}
	var r: Dictionary = sim.absorb()
	if bool(r["ok"]):
		var txt: String = sim.absorb_last
		if txt != "" and hud != null and hud.has_method("push_event"):
			hud.push_event(txt)
		hud_set(txt if txt != "" else "吸收完成")
	else:
		hud_set("不能吸收：" + String(r.get("reason", "")))
	return r


func cmd_close_result() -> void:
	if sim == null or not sim.result_open():
		return
	var r: Dictionary = sim.close_result_panel()
	if bool(r.get("ok", false)):
		_want_prediction = true
	if not bool(r["ok"]):
		return
	var l: Dictionary = r["loot"]
	hud_set("战利品入账：RP +%d · M +%d · SM +%d ｜ 回银河" % [
		int(float(l["rp"])), int(float(l["m"])), int(l["sm"])])
	isw.panel_locked = false
	_want_galaxy = true
	if not isw.is_transitioning():
		if isw.request(InterfaceSwitch.GALAXY):
			_want_galaxy = false
		else:
			# 已在银河：直接落定（此时 sim 由 _apply_interface 切回航行态）
			_apply_interface()

## 结算面板是否要显示（HUD 只读这一个）
func result_open() -> bool:
	return sim != null and sim.result_open()

## 结算面板 8 行文案（数值在 sim 算完，HUD 只画）
func result_lines() -> Array:
	if sim == null:
		return []
	return sim.result_lines()

## 建造：两道闸 —— 界面要对（经营）+ 位要在可见半球（不可隔球建造）+ 类型锁层
func cmd_build(index: int, kind: int) -> Dictionary:
	if not isw.is_manage():
		return {"ok": false, "reason": "不在经营界面"}
	if not mgmt.can_order_slot(index):
		return {"ok": false, "reason": "位%d 在背面/不在本层（转球或换层）" % (index + 1)}
	var r: Dictionary = sim.cmd_build(index, kind)
	if bool(r["ok"]):
		hud_set("开工：位%d %s（%.1f 年）" % [index + 1, sim.economy.kind_name(kind),
			float(sim.economy.slots[index]["total_gd"])])
	return r

## v133：按当前收支估算"还要多久才够建"
func build_eta(index: int, kind: int) -> Dictionary:
	if sim == null:
		return {"ok": false, "need_m": 0.0, "need_e": 0.0, "secs": -1.0}
	var c: Dictionary = sim.economy.build_cost(kind)
	var need_m: float = maxf(0.0, float(c["m"]) - sim.economy.metal)
	var need_e: float = maxf(0.0, float(c["e"]) - sim.economy.energy)
	var inc: Dictionary = sim.income_summary()
	var secs: float = -1.0
	if need_m <= 0.0 and need_e <= 0.0:
		secs = 0.0
	elif need_m > 0.0 and float(inc["m"]) > 1e-6:
		secs = need_m / float(inc["m"])
	elif need_e > 0.0 and float(inc["e"]) > 1e-6:
		secs = need_e / float(inc["e"])
	return {"ok": true, "need_m": need_m, "need_e": need_e, "secs": secs}


func ammo_compare(i: int = -1) -> Array:
	return [] if sim == null else sim.ammo_compare(i)


func breakeven_hits(i: int = -1) -> int:
	return 0 if sim == null else sim.breakeven_hits(i)


func repair_preview() -> Dictionary:
	return {} if sim == null else sim.repair_preview()


func skip_preview(i: int = -1) -> Dictionary:
	return {} if sim == null else sim.skip_preview(i)


func absorb_preview(i: int = -1) -> Dictionary:
	return {} if sim == null else sim.absorb_preview(i)


func engage_advice(i: int = -1) -> String:
	return "" if sim == null else sim.engage_advice(i)


func loot_preview(i: int = -1) -> Dictionary:
	return {} if sim == null else sim.loot_preview(i)


func incoming_preview() -> Dictionary:
	return {"raw": 0.0, "actual": 0.0, "cut": 0.0, "per_sec": 0.0} if sim == null else sim.incoming_preview()


func income_summary() -> Dictionary:
	return {"m": 0.0, "e": 0.0, "tp": 0.0, "mp": 0.0} if sim == null else sim.income_summary()


func cmd_cycle_attack_mode() -> Dictionary:
	return {"ok": false, "reason": "无 sim"} if sim == null else sim.cmd_cycle_attack_mode()


func cmd_upgrade_all() -> Dictionary:
	return {"ok": false, "reason": "无 sim"} if sim == null else sim.cmd_upgrade_all()


func cmd_demolish(index: int) -> Dictionary:
	return {"ok": false, "reason": "无 sim"} if sim == null else sim.cmd_demolish(index)


func cmd_upgrade(index: int) -> Dictionary:
	if not isw.is_manage():
		return {"ok": false, "reason": "不在经营界面"}
	if not mgmt.can_order_slot(index):
		return {"ok": false, "reason": "位%d 在背面/不在本层（转球或换层）" % (index + 1)}
	return sim.cmd_upgrade(index)

func can_build(index: int, kind: int) -> Dictionary:
	if not mgmt.can_order_slot(index):
		return {"ok": false, "reason": "背面或不在本层"}
	return sim.economy.can_build(index, kind)

func can_upgrade(index: int) -> Dictionary:
	if not mgmt.can_order_slot(index):
		return {"ok": false, "reason": "背面或不在本层"}
	return sim.economy.can_upgrade(index)

func slot_brief(index: int) -> String:
	var e = sim.economy
	var s: Dictionary = e.slots[index]
	var kind: int = int(s["kind"])
	var lay: int = int(s["layer"])
	if kind == P.B_NONE:
		if bool(s.get("scar", false)):
			return "位%d(L%d) 废墟（重建多 %d 金属）" % [index + 1, lay, int(P.SCAR_REBUILD_METAL)]
		return "位%d(L%d) 空" % [index + 1, lay]
	if float(s["remaining_gd"]) > 0.0:
		return "位%d(L%d) %s 施工%.1f" % [index + 1, lay, e.kind_name(kind), float(s["remaining_gd"])]
	return "位%d(L%d) %s L%d" % [index + 1, lay, e.kind_name(kind), int(s["level"])]

func zoom(dir: int) -> void:
	arena.zoom(dir)

# ---- 预警 / 迎战 / 规避 ----
func pending_encounter() -> int:
	return sim.schedule.pending_index

## v8 时间线：HUD 只读这张表渲染（不自己算年、不自己判状态）
func timeline() -> Dictionary:
	return sim.timeline_model()

func time_scale() -> float:
	return sim.time_scale()

func is_building_start() -> bool:
	return _building


func _skip_builder() -> bool:
	for a in OS.get_cmdline_user_args():
		var s2: String = String(a)
		if s2 == "--combat" or s2 == "--galaxy" or s2 == "--engage" or s2 == "--layer=1" \
				or s2.begins_with("--layer=") or s2.begins_with("--event-test") \
				or s2 == "--codex-open" or s2 == "--result-panel" or s2.begins_with("--starmap") \
				or s2 == "--spec-test" or s2 == "--eta-test" or s2 == "--route-test" \
				or s2 == "--scar-test" or s2 == "--skip-penalty" or s2 == "--compact" \
				or s2 == "--engage-preview" or s2.begins_with("--enemy-near") \
				or s2.begins_with("--buffer=") or s2.begins_with("--rings=") or s2 == "--tree-open":
			return true
	return false


func cmd_time_scale(v: float) -> float:
	return sim.set_time_scale(v)

func cmd_time_scale_step(dir: int) -> float:
	return sim.bump_time_scale(dir)

func can_engage_early() -> bool:
	return not sim.is_combat() and not sim.result_open() and sim.next_encounter_index() >= 0

## HUD 只读它来决定按钮文案（「交战中」≠「没得打」，两个提示别混）
func timeline_combat() -> bool:
	return sim.is_combat()

## 主动迎敌（v8）：打下一场，不等排程。与 cmd_engage 走同一条 sim 指令，区别只是**不用等**
func cmd_engage_early() -> Dictionary:
	var r: Dictionary = sim.cmd_engage_early()
	if not bool(r["ok"]):
		if is_manage_view():
			hud_set("不能主动迎敌：" + String(r["reason"]))
		return r
	if isw.is_galaxy():
		gal.begin_engage()
		return r
	isw.request(InterfaceSwitch.COMBAT)
	return r

func warn_text() -> String:
	return mgmt.warn_text()

func avoid_cost_text(i: int) -> String:
	var c: Dictionary = sim.schedule.avoid_cost(i)
	return "M%d E%d I%d" % [int(c["m"]), int(c["e"]), int(c["i"])]

## 迎战：航行界面走接敌演出（2.4s 右移推轨），其余界面直接切
func cmd_engage() -> void:
	var i: int = sim.schedule.pending_index
	if i < 0:
		i = sim.schedule.count_fired()
	if not sim.cmd_engage(i):
		hud_set("无可迎战的遭遇")
		return
	if isw.is_galaxy():
		gal.begin_engage()
		return
	isw.request(InterfaceSwitch.COMBAT)

func cmd_avoid() -> Dictionary:
	var i: int = sim.schedule.pending_index
	if i < 0:
		return {"ok": false, "reason": "当前无待抉择遭遇"}
	var r: Dictionary = sim.cmd_avoid(i)
	if bool(r["ok"]):
		var c: Dictionary = r["cost"]
		hud_set("已规避：M%d E%d I%d ｜ 敌意 %.0f ｜ 下一场敌 INT ×%.2f" % [
			int(c["m"]), int(c["e"]), int(c["i"]), sim.schedule.hostility, sim.schedule.avoid_mult()])
	else:
		hud_set("不能规避：" + String(r["reason"]))
	return r

## Tab = 回上一层（战斗/经营 → 航行；航行 → 经营 L0）；经营内部的层级钻取不归它管
func cmd_toggle_interface() -> bool:
	if isw.is_transitioning():
		return false
	if isw.is_manage() and mgmt.layer_index() != 0:
		return mgmt.surface()
	return isw.toggle()
