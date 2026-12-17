## 接敌预览页（v37）：开打之前先看对手，再决定「交战 / 掠过」
##
## 数据全部来自 sim（HUD 只画）：
##   · 敌方属性：sim.enemy.int_val / sim.enemy_dps / sim.battle_index
##   · 岩石构成：sim.enemy_composition(i)（= P.ENCOUNTER_COMPOSITION + 星图方向偏向）
##   · 好战点数：sim.aggression（>= FLEE_AGGRO_BLOCK 时掠过会被拒）
extends Control

const P = preload("res://config/params.gd")

const C_BG := Color(0.02, 0.03, 0.05, 1.0)
const C_TEXT := Color("#dfe6f0")
const C_DIM := Color("#8b93a3")
const C_OK := Color("#3fb27f")
const C_WARN := Color("#e0a83c")
const C_BAD := Color("#e0555f")

const BAR_W := 460.0
const BAR_H := 22.0

var root_ref = null
var _bar: Array = []          # 构成条（每段一个 ColorRect）
var _labels: Array = []
var _violence_label: Label = null
var _alliance_label: Label = null
var _trait_label: Label = null
var _plan_label: Label = null
var _inc_label: Label = null
var _loot_label: Label = null
var _ammo_label: Label = null
var _flee_btn: Button = null
var _engage_btn: Button = null
var _hint: Label = null


func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(1280.0, 720.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = C_BG
	dim.size = size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_add_label("接敌", Vector2(60.0, 40.0), 26, C_TEXT)
	_add_label("对方的构成与脾气都在这里：打，还是绕过去。", Vector2(60.0, 76.0), 14, C_DIM)

	# 构成条：左侧标签 + 400px 堆叠条
	_add_label("岩石构成", Vector2(60.0, 130.0), 16, C_TEXT)
	for i in range(6):
		var seg := ColorRect.new()
		seg.position = Vector2(60.0 + 120.0, 130.0)
		seg.size = Vector2(0.0, BAR_H)
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(seg)
		_bar.append(seg)

	# 属性
	_add_label("敌方属性", Vector2(60.0, 200.0), 16, C_TEXT)
	_add_label("", Vector2(60.0, 232.0), 14, C_TEXT)
	_add_label("", Vector2(60.0, 258.0), 14, C_TEXT)
	_add_label("", Vector2(60.0, 284.0), 14, C_TEXT)

	_engage_btn = Button.new()
	_engage_btn.text = "交战"
	_engage_btn.position = Vector2(60.0, 360.0)
	_engage_btn.size = Vector2(200.0, 48.0)
	_engage_btn.pressed.connect(func(): _on_engage())
	add_child(_engage_btn)

	_flee_btn = Button.new()
	_flee_btn.text = "掠过（无战利品）"
	_flee_btn.position = Vector2(280.0, 360.0)
	_flee_btn.size = Vector2(260.0, 48.0)
	_flee_btn.pressed.connect(func(): _on_flee())
	add_child(_flee_btn)

	_hint = _add_label("", Vector2(60.0, 474.0), 13, C_DIM)


func _add_label(text: String, pos: Vector2, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	_labels.append(l)
	return l


func _pending_index() -> int:
	if root_ref == null or root_ref.sim == null:
		return -1
	return int(root_ref.sim.schedule.pending_index)


func _composition() -> Dictionary:
	if root_ref == null or root_ref.sim == null:
		return {}
	var i: int = _pending_index()
	if i < 0:
		i = int(root_ref.sim.battle_index)
	if i < 0:
		return {}
	# v51：预览必须走 sim 的同一个函数（要算上星图方向的物质偏向）
	return root_ref.sim.enemy_composition(i)


func refresh() -> void:
	var compact: bool = bool(root_ref.get("ui_compact")) if root_ref != null else false
	if root_ref == null or root_ref.sim == null:
		return
	var sim = root_ref.sim
	# 构成条
	var comp: Dictionary = _composition()
	var x: float = 180.0
	var palette: int = 0
	for k in comp.keys():
		var seg: ColorRect = _bar[palette]
		seg.visible = true
		seg.position = Vector2(x, 130.0)
		seg.size = Vector2(BAR_W * float(comp[k]), BAR_H)
		seg.color = Color("#" + ["4aa8d8", "b073d8", "e0a83c", "3fb27f", "8b93a3", "e0555f"][palette % 6])
		x += seg.size.x
		palette += 1
	for i in range(palette, _bar.size()):
		(_bar[i] as ColorRect).visible = false
	# 好战点数（掠过可用性也用它）
	var pi: int = _pending_index()
	var aggro: float = float(sim.aggression)
	if pi >= 0 and pi < P.ENCOUNTER_AGGRO.size():
		# v59：盟约会压低有效好战
		aggro = sim.encounter_aggro(pi) if sim.has_method("encounter_aggro") else float(P.ENCOUNTER_AGGRO[pi])
	var can: bool = pi >= 0 and aggro < P.FLEE_AGGRO_BLOCK
	# 文字
	var names: Array = []
	for k in comp.keys():
		names.append("%s %d%%" % [String(k), int(float(comp[k]) * 100.0)])
	var pi2: int = _pending_index()
	_labels[3].text = "敌方 INT：%d" % (int(round(sim.schedule.enemy_int(pi2))) if pi2 >= 0 else int(round(sim.enemy.int_val)))
	_labels[4].text = "敌方火力（DPS）：%.2f" % float(sim.enemy_dps)
	_labels[5].text = "好战点数：%.1f ｜ 构成：%s" % [aggro, " / ".join(names)]
	_flee_btn.disabled = not can
	_flee_btn.modulate = C_TEXT if can else C_DIM
	# v107：后续敌星一览（提前规划该不该打）
	if sim.has_method("upcoming_summary"):
		if _plan_label == null:
			_plan_label = _add_label("", Vector2(60.0, 432.0), 13, C_DIM)
	if sim.has_method("incoming_preview"):
		if _inc_label == null:
			_inc_label = _add_label("", Vector2(60.0, 452.0), 13, C_OK)
		if _loot_label == null:
			_loot_label = _add_label("", Vector2(60.0, 412.0), 13, C_OK)
		var lp: Dictionary = {}
		if sim.has_method("loot_preview"):
			lp = sim.loot_preview(sim.battle_index if sim.battle_index >= 0 else 0)
		if not lp.is_empty():
			var adv: String = ""
			if sim.has_method("engage_advice"):
				adv = sim.engage_advice(sim.battle_index if sim.battle_index >= 0 else 0)
			var skip_txt: String = ""
			if sim.has_method("skip_preview"):
				var sp2: Dictionary = sim.skip_preview(sim.battle_index if sim.battle_index >= 0 else 0)
				if not sp2.is_empty():
					skip_txt = "　跳过省 M%d/E%d" % [int(sp2["save_m"]), int(sp2["save_e"])]
			if sim.has_method("absorb_preview"):
				var ap: Dictionary = sim.absorb_preview(sim.battle_index if sim.battle_index >= 0 else 0)
				if not ap.is_empty():
					skip_txt += "　吞它 +%d 有机分（挥发 +%d）" % [
						int(ap["organic"]), int(ap.get("volatile", 0.0))]
			if compact:
				skip_txt = ""
			_loot_label.text = "预计：RP +%d ｜ M +%d − 弹药 %d = 净 %+d（%d 发）%s%s" % [
				int(lp["rp"]), int(lp["m"]), int(lp["ammo_m"]), int(lp["net_m"]), int(lp["shots"]),
				("" if adv == "" else "　" + adv), skip_txt]
		var ip: Dictionary = sim.incoming_preview()
		if _ammo_label == null:
			_ammo_label = _add_label("", Vector2(60.0, 496.0), 13, C_OK)
		if sim.has_method("ammo_compare"):
			var parts: Array = []
			for a in sim.ammo_compare(sim.battle_index if sim.battle_index >= 0 else 0):
				parts.append("%s %d发/净%+d" % [String(a["name"]), int(a["shots"]), int(a["net_m"])])
			_ammo_label.text = "弹种对比：" + "　".join(PackedStringArray(parts)) if parts.size() > 0 else ""
			_ammo_label.visible = not compact
		var rp2: Dictionary = {}
		if sim.has_method("repair_preview"):
			rp2 = sim.repair_preview()
		var repair_txt: String = ""
		if not rp2.is_empty():
			var be: int = 0
			if sim.has_method("breakeven_hits"):
				be = sim.breakeven_hits(sim.battle_index if sim.battle_index >= 0 else 0)
			repair_txt = "　每拍修回 M%.1f（挨 %d 拍吃光收益）" % [float(rp2["per_hit_m"]), be]
		_inc_label.text = "本场承伤：每拍 %.2f → 实际 %.2f（减伤 %d%%）%s" % [
			float(ip["raw"]), float(ip["actual"]), int(round(float(ip["cut"]) * 100.0)), repair_txt]
		var hist: String = ""
		if sim.has_method("decision_history"):
			hist = sim.decision_history()
		var pen: String = ""
		if sim.has_method("skip_penalty_text"):
			pen = sim.skip_penalty_text()
		if compact:
			_plan_label.text = ("已决：" + hist + "　" if hist != "" else "") \
				+ ("⚠ " + pen if pen != "" else "")
			_plan_label.visible = _plan_label.text != ""
		else:
			_plan_label.visible = true
			_plan_label.text = ("已决：" + hist + "　" if hist != "" else "") \
				+ ("⚠ " + pen + "　" if pen != "" else "") \
				+ "后续敌星：" + sim.upcoming_summary(pi2 + 1 if pi2 >= 0 else 0)
	# v65：把"开打要付的代价"提前写出来（玩家能算清，不是赌）
	if sim.has_method("violence_preview"):
		var vp: Dictionary = sim.violence_preview()
		var vtxt: String = "暴力：%.1f → %.1f" % [float(vp["now"]), float(vp["after"])]
		if bool(vp["blocks_talk"]):
			vtxt += "（打完说客失效）"
		if _violence_label == null:
			_violence_label = _add_label("", Vector2(60.0, 286.0), 14, C_DIM)
		_violence_label.text = vtxt
	# v66：把"谈"这条线的账也摆在同一个面板上
	# v76：敌星特性（这一场有什么脾气）
	if sim.has_method("trait_of"):
		var tr: Dictionary = sim.trait_of(pi2 if pi2 >= 0 else 0)
		if _trait_label == null:
			_trait_label = _add_label("", Vector2(60.0, 338.0), 14, C_DIM)
		var howto: String = ""
		match String(tr["key"]):
			"armor":
				howto = "（破法：友军火力无视冰甲）"
			"regen":
				howto = "（破法：狂顶打断再生 %.0f 秒）" % P.REGEN_BLOCK_SECONDS
			"tough":
				howto = "（只能硬打：多备能量）"
		_trait_label.text = "敌星特性：%s%s" % [String(tr["name"]), howto]
	if _alliance_label == null:
		_alliance_label = _add_label("", Vector2(60.0, 312.0), 14, C_DIM)
	if sim.has_method("encounter_aggro"):
		var raw_aggro: float = float(P.ENCOUNTER_AGGRO[pi2]) if pi2 >= 0 and pi2 < P.ENCOUNTER_AGGRO.size() else 0.0
		var cut: float = raw_aggro - aggro
		var cap: int = sim.talk_cap() if sim.has_method("talk_cap") else P.TALK_MAX
		var atxt: String = "盟约 %d / %d 份 ｜ 好战 %.1f → %.1f" % [sim.alliances, cap, raw_aggro, aggro]
		if cut > 0.001:
			atxt += "（谈下来的）"
		if sim.violence >= P.VIOLENCE_TALK_BLOCK:
			atxt += " ｜ 暴力过高，说客失效"
		_alliance_label.text = atxt
	# v77：三态提示——没抉择 / 能掠过 / 咬太紧。
	# 以前 pi<0（已开战）时会打印「好战 0.0 ≥ 6.0」这种自相矛盾的话，是显示 bug。
	if pi < 0:
		_hint.text = "已经开战：这一场没有「掠过」了。"
	elif can:
		_hint.text = "掠过：无战利品、不付代价，年份照走。"
	else:
		_hint.text = "对方咬得太紧：掠过会被拒，然后被迫接战（好战 %.1f ≥ %.1f）" % [
			aggro, P.FLEE_AGGRO_BLOCK]


func _on_engage() -> void:
	visible = false
	if root_ref != null and root_ref.has_method("engage_now"):
		root_ref.engage_now()


func _on_flee() -> void:
	if root_ref == null:
		return
	var r: Dictionary = root_ref.cmd_flee()
	if bool(r.get("ok", false)):
		visible = false
	_hint.text = String(r.get("reason", ""))
	refresh()
