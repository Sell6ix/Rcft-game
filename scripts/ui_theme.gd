extends RefCounted
## Общая тема интерфейса: кнопки, поля, слайдеры, панели, списки, подсказки.
## Кнопки с собственной раскраской (_style_bar, карточки) её переопределяют.

const SkinBox := preload("res://scripts/skin_box.gd")

const BG := Color(0.07, 0.09, 0.13)
const BTN := Color(0.17, 0.2, 0.27)
const ACCENT := Color(1.0, 0.78, 0.3)
const TEXT := Color(0.93, 0.95, 0.98)
const MUTED := Color(0.65, 0.7, 0.78)


## Панель или рамка. Тёмные панели в новых стилях перекрашиваются сами, в том числе когда стиль сменили на ходу.
static func box(bg: Color, border := Color(1, 1, 1, 0.12), radius := 8, bw := 1, mx := 14.0, my := 7.0) -> StyleBoxFlat:
	var sb := box_once(bg, border, radius, bw, mx, my)
	sb.set_meta("made", [bg, border, radius, bw])
	_boxes.append(weakref(sb))
	return sb


static var _boxes: Array = []   # слабые ссылки на панели и кнопки: перекрасить при смене стиля
static var _bars: Array = []


## То же для рисования на лету: за сменой стиля не следит.
static func box_once(bg: Color, border := Color(1, 1, 1, 0.12), radius := 8, bw := 1, mx := 14.0, my := 7.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	sb.anti_aliasing = true
	_paint(sb, bg, border, radius, bw)
	return sb


static func panel_color() -> Color:
	return {"pop": Color("3a3f86"), "comic": Color("1d2170"), "table": Color("4a2a17")}.get(Art.style, BG)


static func _paint(sb: StyleBoxFlat, bg: Color, border: Color, radius: int, bw: int) -> void:
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.shadow_size = 0
	if not Art.pop or bg.v > 0.24 or bg.a < 0.5:
		if Art.style == "comic":
			sb.set_corner_radius_all(0)
		return
	var big := radius >= 10
	var gold := border.s > 0.4   # жёлтая рамка что-то значит: «ваш ход», подсказка
	sb.bg_color = Color(panel_color().darkened(0.0 if big else 0.3), maxf(bg.a, 0.94))
	match Art.style:
		"pop":
			sb.border_color = border if gold else Color("20203f")
			sb.set_border_width_all(4 if big else 2)
			sb.set_corner_radius_all(radius + (6 if big else 2))
		"comic":
			sb.border_color = border if gold else Color("17120f")
			sb.set_border_width_all(5 if big else 3)
			sb.set_corner_radius_all(0)
		"table":
			sb.border_color = border if gold else Color("c79a63")
			sb.set_border_width_all(3 if big else 1)
			sb.set_corner_radius_all(radius)
	if big:
		sb.shadow_color = Color(Art.ink, 0.9 if Art.style == "comic" else 0.35)
		sb.shadow_size = 1 if Art.style == "comic" else 4
		sb.shadow_offset = Vector2(8, 9) if Art.style == "comic" else Vector2(3, 6)


## Лица кнопки по состояниям.
static func face(state: String, bg: Color, bar := false, border := Color(1, 1, 1, 0.12), radius := 8, bw := 1, mx := 14.0, my := 7.0) -> StyleBox:
	var sb: StyleBox = SkinBox.new()
	sb.bg = bg
	sb.state = state
	sb.bar = bar
	sb.slant = bar
	sb.border = border
	sb.radius = radius
	sb.width = bw
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	return sb


## Цветная кнопка меню.
static func bar(b: Button, bg: Color) -> void:
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, face(st, bg, true, Color.WHITE, 10, 2, 14.0, 0.0))
	b.set_meta("bar_bg", bg)
	_bar_ink(b)
	_bars.append(weakref(b))


static func _bar_ink(b: Button) -> void:
	var c: Color = SkinBox.ink_on(b.get_meta("bar_bg"))
	b.begin_bulk_theme_override()
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, c)
	b.add_theme_color_override("font_disabled_color", Color(c, 0.55))
	b.end_bulk_theme_override()


## Стиль графики сменился: перекрасить всё, что уже собрано.
static func restyle() -> void:
	_boxes = _boxes.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
	_bars = _bars.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
	for w in _boxes:
		var sb: StyleBoxFlat = w.get_ref()
		var m: Array = sb.get_meta("made")
		# молча: каждый сигнал «changed» заново раскладывает владельца рамки, на всё меню уходило две секунды.
		# Перерисует экраны новая тема, которую ставят сразу после
		sb.set_block_signals(true)
		_paint(sb, m[0], m[1], m[2], m[3])
		sb.set_block_signals(false)
	for w in _bars:
		_bar_ink(w.get_ref())


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 17
	for cls in ["Button", "OptionButton", "MenuButton", "CheckButton", "CheckBox"]:
		t.set_stylebox("normal", cls, face("normal", BTN))
		t.set_stylebox("hover", cls, face("hover", BTN.lightened(0.12), false, Color(1, 1, 1, 0.35)))
		t.set_stylebox("pressed", cls, face("on", BTN.darkened(0.15), false, ACCENT * Color(1, 1, 1, 0.7)))
		t.set_stylebox("hover_pressed", cls, face("on", BTN.lightened(0.05), false, ACCENT))
		t.set_stylebox("disabled", cls, face("disabled", BTN.darkened(0.35), false, Color(1, 1, 1, 0.05)))
		var f := box(Color(0, 0, 0, 0), ACCENT, 8, 2)
		f.draw_center = false
		t.set_stylebox("focus", cls, f)
		var on_face: Color = SkinBox.ink_on(BTN)
		var dark := on_face != Color.WHITE
		t.set_color("font_color", cls, on_face if dark else TEXT)
		t.set_color("font_hover_color", cls, on_face)
		t.set_color("font_pressed_color", cls, on_face if Art.pop else ACCENT)
		t.set_color("font_hover_pressed_color", cls, on_face if Art.pop else ACCENT)
		t.set_color("font_focus_color", cls, on_face)
		t.set_color("font_disabled_color", cls, Color(on_face, 0.45 if dark else 0.35))
	# «чипы» с выбором (toggle): выбранный — с золотой рамкой
	t.set_stylebox("pressed", "Button", face("on", BTN.lightened(0.05), false, ACCENT, 8, 2))
	t.set_stylebox("normal", "LineEdit", box(Color(0.05, 0.06, 0.09), Color(1, 1, 1, 0.18), 8, 1, 12, 8))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), ACCENT, 8, 2))
	t.set_stylebox("read_only", "LineEdit", box(Color(0.05, 0.06, 0.09, 0.6), Color(1, 1, 1, 0.08), 8, 1, 12, 8))
	t.set_color("font_placeholder_color", "LineEdit", Color(1, 1, 1, 0.35))
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_stylebox("normal", "TextEdit", box(Color(0.05, 0.06, 0.09), Color(1, 1, 1, 0.18), 8, 1, 10, 8))
	t.set_stylebox("focus", "TextEdit", box(Color(0, 0, 0, 0), ACCENT, 8, 2))
	t.set_stylebox("panel", "PanelContainer", box(Color(BG, 0.92), Color(1, 1, 1, 0.12), 12, 1, 16, 14))
	t.set_stylebox("panel", "Panel", box(Color(BG, 0.92), Color(1, 1, 1, 0.12), 12, 1))
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.05, 0.06, 0.09, 0.97), ACCENT * Color(1, 1, 1, 0.6), 6, 1, 10, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 15)
	t.set_stylebox("panel", "PopupMenu", box(Color(0.06, 0.07, 0.1), Color(1, 1, 1, 0.15), 6, 1, 6, 6))
	t.set_stylebox("hover", "PopupMenu", box(BTN.lightened(0.1), Color(0, 0, 0, 0), 4, 0))
	# слайдеры
	var track := box(Color(0.03, 0.04, 0.06), Color(1, 1, 1, 0.12), 4, 1, 0, 3)
	var fill := box(ACCENT.darkened(0.15), Color(0, 0, 0, 0), 4, 0, 0, 3)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, Color(0, 0, 0, 0), 4, 0, 0, 3))
	# полосы прокрутки потоньше
	for sc in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sc, box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 4, 0, 4, 4))
		t.set_stylebox("grabber", sc, box(Color(1, 1, 1, 0.22), Color(0, 0, 0, 0), 4, 0, 4, 4))
		t.set_stylebox("grabber_highlight", sc, box(Color(1, 1, 1, 0.35), Color(0, 0, 0, 0), 4, 0, 4, 4))
		t.set_stylebox("grabber_pressed", sc, box(ACCENT * Color(1, 1, 1, 0.7), Color(0, 0, 0, 0), 4, 0, 4, 4))
	t.set_color("font_color", "Label", TEXT)
	t.set_constant("separation", "HBoxContainer", 10)
	t.set_constant("separation", "VBoxContainer", 8)
	return t


## Заголовок раздела (жёлтый, как в настройках).
static func section(text: String, size := 20) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", ACCENT)
	return l


## Компактная кнопка (панели инструментов): меньше шрифт и поля.
static func compact(b: Control, fs := 15) -> void:
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_stylebox_override("normal", face("normal", BTN, false, Color(1, 1, 1, 0.12), 6, 1, 8, 4))
	b.add_theme_stylebox_override("hover", face("hover", BTN.lightened(0.12), false, Color(1, 1, 1, 0.35), 6, 1, 8, 4))
	b.add_theme_stylebox_override("pressed", face("on", BTN.lightened(0.05), false, ACCENT, 6, 2, 8, 4))
	b.add_theme_stylebox_override("hover_pressed", face("on", BTN.lightened(0.1), false, ACCENT, 6, 2, 8, 4))
