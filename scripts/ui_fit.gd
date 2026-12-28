extends RefCounted
## Растягиваемый интерфейс. Экраны собраны в координатах 1280×720; эти функции
## переводят такие координаты в якоря, чтобы интерфейс подстраивался под 16:10,
## 21:9, 4:3 и под настройку «Размер интерфейса».

const BASE := Vector2(1280, 720)


## Надпись на кнопке с clip_text не режется, а уменьшается, пока не влезет. Вызывать из сигнала draw.
static func fit_font(b: Button, most := 17, least := 12) -> void:
	var room := b.size.x - b.get_theme_stylebox("normal").get_minimum_size().x
	var f := b.get_theme_font("font")
	var fs := most
	while fs > least and f.get_string_size(b.tr(b.text), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	if fs != b.get_theme_font_size("font_size"):
		b.add_theme_font_size_override.call_deferred("font_size", fs)


static func _is_free(c: Control) -> bool:
	return c.anchor_left == 0.0 and c.anchor_right == 0.0 and c.anchor_top == 0.0 and c.anchor_bottom == 0.0


## Элемент, собранный в координатах экрана 1280×720, «прилипает» к ближайшему краю
## или центру; широкие элементы растягиваются по ширине. Для HUD.
static func pin(c: Control, stretch_w := 1000.0, stretch_h := 9999.0) -> void:
	if not _is_free(c):
		return
	var r := Rect2(c.position, c.size)
	_axis(c, true, r.position.x, r.size.x, BASE.x, stretch_w)
	_axis(c, false, r.position.y, r.size.y, BASE.y, stretch_h)


static func _axis(c: Control, horiz: bool, p: float, s: float, total: float, stretch: float) -> void:
	var a0 := 0.0
	var a1 := 0.0
	var o0 := p
	var o1 := p + s
	if s >= stretch:
		a1 = 1.0
		o1 = p + s - total
	else:
		var cen := p + s * 0.5
		if cen > total * 2.0 / 3.0:
			a0 = 1.0
			a1 = 1.0
			o0 = p - total
			o1 = p + s - total
		elif cen > total / 3.0:
			a0 = 0.5
			a1 = 0.5
			o0 = p - total * 0.5
			o1 = p + s - total * 0.5
	if horiz:
		c.anchor_left = a0
		c.anchor_right = a1
		c.offset_left = o0
		c.offset_right = o1
		c.grow_horizontal = Control.GROW_DIRECTION_BOTH if a0 == 0.5 else (Control.GROW_DIRECTION_BEGIN if a0 == 1.0 else Control.GROW_DIRECTION_END)
	else:
		c.anchor_top = a0
		c.anchor_bottom = a1
		c.offset_top = o0
		c.offset_bottom = o1
		c.grow_vertical = Control.GROW_DIRECTION_BOTH if a0 == 0.5 else (Control.GROW_DIRECTION_BEGIN if a0 == 1.0 else Control.GROW_DIRECTION_END)


## HUD: все прямые дети раскладываются по краям экрана.
static func pin_children(parent: Control) -> void:
	for c in parent.get_children():
		if c is Control:
			pin(c)


## Полноэкранная панель меню: фон на весь экран, а содержимое (собранное в
## 1280×720) — в колонке 1280 по центру, по высоте на весь экран: верх прижат
## к верху, низ — к низу, середина — к центру; высокие списки тянутся.
static func frame(panel: Control, fixed := false) -> Control:
	if panel.size == BASE and _is_free(panel):
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := Control.new()
	col.name = "Frame"
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.anchor_left = 0.5
	col.anchor_right = 0.5
	col.offset_left = -BASE.x * 0.5
	col.offset_right = BASE.x * 0.5
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	if fixed:
		# окно целиком 1280×720 по центру (баг-репорт): внутри ничего не тянется
		col.anchor_top = 0.5
		col.anchor_bottom = 0.5
		col.offset_top = -BASE.y * 0.5
		col.offset_bottom = BASE.y * 0.5
	else:
		col.anchor_top = 0.0
		col.anchor_bottom = 1.0
	var kids: Array = []
	var at := 0   # колонку ставим сразу над фоном, но под всеми остальными детьми
	for c in panel.get_children():
		if not (c is Control) or not _is_free(c):
			continue
		var ctl: Control = c
		if ctl.position == Vector2.ZERO and ctl.size == BASE:
			ctl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # фон — на весь экран
			at = ctl.get_index() + 1
			continue
		kids.append(ctl)
	panel.add_child(col)
	panel.move_child(col, at)
	for c in kids:
		var ctl: Control = c
		var r := Rect2(ctl.position, ctl.size)
		panel.remove_child(ctl)
		col.add_child(ctl)
		ctl.position = r.position
		ctl.size = r.size
		if not fixed:
			_axis(ctl, false, r.position.y, r.size.y, BASE.y, 440.0)
	return col


## Окно фиксированного размера (диалог) — по центру экрана.
static func center(c: Control) -> void:
	var s := c.size
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 0.5
	c.anchor_bottom = 0.5
	c.offset_left = -s.x * 0.5
	c.offset_right = s.x * 0.5
	c.offset_top = -s.y * 0.5
	c.offset_bottom = s.y * 0.5
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
