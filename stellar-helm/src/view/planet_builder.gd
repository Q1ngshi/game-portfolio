extends Control
## 开局选母星（v153）：**只选一种物质**——岩石，或者水。
## 不做 DIY：母星是纯色的（岩石就是岩石色，水就是全蓝色）。
## 自由构造（30 岩石 + 70 水、三层包壳）留到后面吸到新物质、造新球时再用。

const P = preload("res://config/params.gd")

var root_ref = null

const CHOICES: Array = ["rock", "water"]

var _picked: String = "rock"
var _cards: Dictionary = {}     # mat -> {panel, name, desc, stats}
var _confirm: Button = null


func _ready() -> void:
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_refresh()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(0.03, 0.04, 0.06, 0.99), true)


func _build() -> void:
	var title := Label.new()
	title.text = "你的母星是什么做的"
	title.position = Vector2(120.0, 110.0)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	add_child(title)
	var sub := Label.new()
	sub.text = "选一个。它决定你这一局怎么打——不能反悔。"
	sub.position = Vector2(120.0, 168.0)
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(0.62, 0.68, 0.76))
	add_child(sub)

	var x: float = 120.0
	for mat in CHOICES:
		var card := Button.new()
		card.text = ""
		card.position = Vector2(x, 220.0)
		card.custom_minimum_size = Vector2(320.0, 220.0)
		card.size = Vector2(320.0, 220.0)
		card.pressed.connect(_pick.bind(String(mat)))
		add_child(card)
		var name_l := _label(card, String(P.MAT_NAMES.get(String(mat), String(mat))),
			Vector2(22.0, 18.0), 26, Color(0.95, 0.96, 0.99))
		var desc_l := _label(card, "", Vector2(22.0, 60.0), 14, Color(0.7, 0.75, 0.82))
		desc_l.size = Vector2(276.0, 60.0)
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var swatch := ColorRect.new()
		swatch.position = Vector2(22.0, 168.0)
		swatch.size = Vector2(44.0, 28.0)
		card.add_child(swatch)
		var stats_l := _label(card, "", Vector2(80.0, 170.0), 15, Color(0.6, 0.88, 0.72))
		swatch.color = P.MAT_COLORS.get(String(mat), Color(0.5, 0.5, 0.5))
		_cards[String(mat)] = {"panel": card, "name": name_l, "desc": desc_l, "stats": stats_l, "swatch": swatch}
		x += 360.0

	_confirm = Button.new()
	_confirm.text = "起航"
	_confirm.position = Vector2(120.0, 480.0)
	_confirm.custom_minimum_size = Vector2(220.0, 48.0)
	_confirm.size = Vector2(220.0, 48.0)
	_confirm.pressed.connect(_on_start)
	add_child(_confirm)

	var foot := Label.new()
	foot.text = "母星是纯色的。等你吸到别的物质，可以在物质页把它包成多层——那时才有自由构造。"
	foot.position = Vector2(120.0, 556.0)
	foot.add_theme_font_size_override("font_size", 13)
	foot.add_theme_color_override("font_color", Color(0.5, 0.55, 0.62))
	add_child(foot)


func _label(parent: Control, text: String, pos: Vector2, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _pick(mat: String) -> void:
	_picked = mat
	_refresh()


func _refresh() -> void:
	var descs: Dictionary = {
		"rock": "外硬内沉。撞上去更疼、更扛揍；投不远。",
		"water": "外滑内流。投得远、出手快；撞人很轻。",
	}
	for mat in CHOICES:
		var c: Dictionary = _cards[String(mat)]
		(c["desc"] as Label).text = String(descs.get(String(mat), ""))
		var pv: Dictionary = {}
		if root_ref != null and root_ref.has_method("preview_single"):
			pv = root_ref.preview_single(String(mat))
		(c["stats"] as Label).text = "碰撞 ×%.2f　投掷 ×%.2f" % [
			float(pv.get("collide_mult", 1.0)), float(pv.get("throw_mult", 1.0))]
		var picked: bool = String(mat) == _picked
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.13, 0.18, 0.22) if picked else Color(0.10, 0.13, 0.17)
		sb.border_color = Color(0.35, 0.55, 0.65) if picked else Color(0.18, 0.22, 0.28)
		sb.set_border_width_all(3 if picked else 1)
		sb.set_corner_radius_all(6)
		(c["panel"] as Button).add_theme_stylebox_override("normal", sb)
		(c["panel"] as Button).add_theme_stylebox_override("hover", sb)
		(c["panel"] as Button).add_theme_stylebox_override("pressed", sb)
	_confirm.text = "起航（%s）" % String(P.MAT_NAMES.get(_picked, _picked))


func _on_start() -> void:
	if root_ref != null and root_ref.has_method("start_run_single"):
		root_ref.start_run_single(_picked)
	queue_free()
