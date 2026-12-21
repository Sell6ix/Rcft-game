extends RefCounted
## Общая тема интерфейса: кнопки, поля, слайдеры, панели, списки, подсказки.
## Кнопки с собственной раскраской (_style_bar, карточки) её переопределяют.

const BG := Color(0.07, 0.09, 0.13)
const BTN := Color(0.17, 0.2, 0.27)
const ACCENT := Color(1.0, 0.78, 0.3)
const TEXT := Color(0.93, 0.95, 0.98)
const MUTED := Color(0.65, 0.7, 0.78)


static func box(bg: Color, border := Color(1, 1, 1, 0.12), radius := 8, bw := 1, mx := 14.0, my := 7.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	sb.anti_aliasing = true
	return sb


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 17
	for cls in ["Button", "OptionButton", "MenuButton", "CheckButton", "CheckBox"]:
		t.set_stylebox("normal", cls, box(BTN))
		t.set_stylebox("hover", cls, box(BTN.lightened(0.12), Color(1, 1, 1, 0.35)))
		t.set_stylebox("pressed", cls, box(BTN.darkened(0.15), ACCENT * Color(1, 1, 1, 0.7)))
		t.set_stylebox("hover_pressed", cls, box(BTN.lightened(0.05), ACCENT))
		t.set_stylebox("disabled", cls, box(BTN.darkened(0.35), Color(1, 1, 1, 0.05)))
		var f := box(Color(0, 0, 0, 0), ACCENT, 8, 2)
		f.draw_center = false
		t.set_stylebox("focus", cls, f)
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, ACCENT)
		t.set_color("font_hover_pressed_color", cls, ACCENT)
		t.set_color("font_focus_color", cls, Color.WHITE)
		t.set_color("font_disabled_color", cls, Color(1, 1, 1, 0.35))
	# «чипы» с выбором (toggle): выбранный — с золотой рамкой
	t.set_stylebox("pressed", "Button", box(BTN.lightened(0.05), ACCENT, 8, 2))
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
	b.add_theme_stylebox_override("normal", box(BTN, Color(1, 1, 1, 0.12), 6, 1, 8, 4))
	b.add_theme_stylebox_override("hover", box(BTN.lightened(0.12), Color(1, 1, 1, 0.35), 6, 1, 8, 4))
	b.add_theme_stylebox_override("pressed", box(BTN.lightened(0.05), ACCENT, 6, 2, 8, 4))
	b.add_theme_stylebox_override("hover_pressed", box(BTN.lightened(0.1), ACCENT, 6, 2, 8, 4))
