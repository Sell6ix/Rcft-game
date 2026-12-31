extends Button
## Карточка режима в главном меню и в лобби (как карточки улучшений).

const CardButton := preload("res://scripts/card_button.gd")

var title := ""
var desc := ""
var icon_id := ""
var tint := Color.WHITE
var footer := ""
var k := 1.0
var _hover := false
var wide := Vector2.ZERO   # лежачая карточка такого размера: иконка слева, текст справа
var selected := false   # выбранный режим в лобби — золотая рамка
var _star: Button        # звёздочка «в любимые» на углу карточки
var _fav := false


func setup(p_title: String, p_desc: String, p_icon: String, p_tint: Color, p_footer: String, p_k: float = 1.0, p_wide: Vector2 = Vector2.ZERO) -> void:
	title = p_title
	desc = p_desc
	icon_id = p_icon
	tint = p_tint
	footer = p_footer
	k = p_k
	wide = p_wide
	custom_minimum_size = (wide if wide != Vector2.ZERO else Vector2(200, 290)) * k
	pivot_offset = custom_minimum_size / 2.0
	focus_mode = Control.FOCUS_NONE
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN  # ряд выше карточки: пустое место под ней не нажимается
	flat = true
	text = ""
	var empty := StyleBoxEmpty.new()
	for s in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(s, empty)
	mouse_entered.connect(func() -> void:
		_hover = true
		Sfx.play("ui_hover", null, -14.0)
		create_tween().tween_property(self, "scale", Vector2(1.06, 1.06), 0.08)
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hover = false
		create_tween().tween_property(self, "scale", Vector2.ONE, 0.08)
		queue_redraw())
	pressed.connect(func() -> void: Sfx.play("ui_click", null, -6.0))


## Звёздочка на правом верхнем углу; с геймпада — Y на карточке (метка pad_alt).
func add_star(cb: Callable) -> void:
	_star = Button.new()
	_star.focus_mode = Control.FOCUS_NONE
	_star.set_meta("pad_skip", true)
	for s in ["normal", "hover", "pressed", "disabled", "focus"]:
		_star.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	_star.size = Vector2(32, 32)
	_star.position = Vector2(custom_minimum_size.x - 25, -8)
	if preload("res://scripts/controls.gd").touch:   # под палец: область больше, рисунок тот же
		_star.size = Vector2(48, 48)
		_star.position -= Vector2(8, 8)
	_star.pressed.connect(func() -> void:
		Sfx.play("ui_click", null, -6.0)
		cb.call())
	_star.mouse_entered.connect(_star.queue_redraw)
	_star.mouse_exited.connect(_star.queue_redraw)
	_star.draw.connect(_draw_star)
	add_child(_star)
	set_meta("pad_alt", cb)
	set_fav(false)


func set_fav(on: bool) -> void:
	_fav = on
	if _star:
		_star.tooltip_text = "Убрать из любимых" if on else "В любимые"
		_star.queue_redraw()
	queue_redraw()


func _draw_star() -> void:
	var c := _star.size / 2.0
	var hot := _star.is_hovered()
	_star.draw_circle(c, 13.0, Color("1c1814"))
	var pts := PackedVector2Array()
	for i in 11:
		pts.append(c + Vector2.UP.rotated(i * PI / 5.0) * (9.5 if i % 2 == 0 else 4.3))
	if _fav:
		_star.draw_colored_polygon(pts.slice(0, 10), Color(1, 0.78, 0.25))
	_star.draw_polyline(pts, Color(1, 0.9, 0.5) if hot or _fav else Color(1, 1, 1, 0.55), 1.5, true)


## Лежачая карточка «Сочной»: скруглённая, со скосом снизу и бликом на цветном окне.
func _pop_plate(r: Rect2, head: float, full: bool, mod: Color) -> void:
	var rad := 3 if Art.style == "comic" else 12 if full else 9
	if selected:
		CardButton.outline(self, r.grow(4), Color("ffcf3d"), 5, rad + 4)
	elif _hover and not disabled:
		CardButton.outline(self, r.grow(4), Color("ffe68a"), 4, rad + 4)
	var one := [rad, rad, rad, rad]
	_plate(Rect2(r.position + (Vector2(2, 4) if Art.style != "comic" else Vector2(6, 7)), r.size), Color(Art.ink, 0.4 if Art.style != "comic" else 1.0), one)
	_plate(r, Color(Art.ink) * mod, one)
	var i := rad - 3
	_plate(r.grow(-3), (Color("e3c9a4") if Art.style != "comic" else Color.WHITE) * mod, [i, i, i, i])
	_plate(Rect2(3, 3, wide.x - 6.0, wide.y - 9.0), Color("fffaf0") * mod, [i, i, i, i])
	var win := Rect2(3, 3, head + 5.0, head + 1.0)
	var corners := [i, 0, 0, 0 if full else i]
	_plate(win, tint * mod, corners)
	_plate(Rect2(win.position, Vector2(win.size.x, win.size.y * 0.45)), Color(1, 1, 1, 0.2), [i, 0, 0, 0])
	if full:
		draw_rect(Rect2(3, head + 1.0, wide.x - 6.0, 4.0), tint.darkened(0.25) * mod)
	else:
		draw_rect(Rect2(head + 6.0, 3, 3, head + 2.0), tint.darkened(0.25) * mod)


func _plate(r: Rect2, col: Color, radii: Array) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.corner_radius_top_left = radii[0]
	sb.corner_radius_top_right = radii[1]
	sb.corner_radius_bottom_right = radii[2]
	sb.corner_radius_bottom_left = radii[3]
	draw_style_box(sb, r)


## Карточка на странице режимов: сверху картинка во всю ширину, под ней название и описание.
func _draw_tall() -> void:
	var mod := Color(0.55, 0.55, 0.55) if disabled else Color.WHITE
	var flat_look := Art.style == "comic" or not Art.pop
	var rad := 3 if flat_look else 12
	var one := [rad, rad, rad, rad]
	var r := Rect2(Vector2.ZERO, wide)
	if selected:
		CardButton.outline(self, r.grow(4), Color("ffcf3d"), 5, rad + 4)
	elif _hover and not disabled:
		CardButton.outline(self, r.grow(4), Color("ffe68a"), 4, rad + 4)
	var ink: Color = Art.ink if Art.pop else Color("1c1814")
	_plate(Rect2(r.position + (Vector2(5, 6) if flat_look else Vector2(2, 5)), r.size), Color(ink, 1.0 if Art.style == "comic" else 0.4), one)
	_plate(r, ink * mod, one)
	var i := maxi(rad - 3, 0)
	_plate(r.grow(-3), Color("fffaf0") * mod, [i, i, i, i])
	var win := Rect2(3, 3, wide.x - 6.0, 96)
	_plate(win, tint * mod, [i, i, 0, 0])
	var c := win.get_center()
	for n in 10:   # лучи от середины к краям картинки
		var a := TAU * n / 10.0 + 0.2
		var pts := PackedVector2Array([c])
		for d in [a, a + TAU / 20.0]:
			var v := Vector2.from_angle(d)
			pts.append(c + v * minf(win.size.x / 2.0 / maxf(absf(v.x), 0.001), win.size.y / 2.0 / maxf(absf(v.y), 0.001)))
		draw_colored_polygon(pts, Color(1, 1, 1, 0.16) * mod)
	draw_rect(Rect2(3, win.end.y, win.size.x, 4), ink * mod)
	var ic := Art.icon(icon_id)
	if ic:
		var at := Rect2(c - Vector2(43, 43), Vector2(86, 86))
		draw_texture_rect(ic, Rect2(at.position + Vector2(3, 5), at.size), false, Color(ink, 0.35))
		draw_texture_rect(ic, at, false, mod)
	var f := ThemeDB.fallback_font
	var fs := CardButton.fit_size([tr(title)], wide.x - 20.0, 23)
	draw_string(f, Vector2(4, 128), tr(title), HORIZONTAL_ALIGNMENT_CENTER, wide.x - 8.0, fs, Color(0.1, 0.09, 0.08) * mod)
	var lines := tr(desc).split("\n")
	var ds := CardButton.fit_size(lines, wide.x - 18.0, 15)
	for j in lines.size():
		draw_string(f, Vector2(6, 149.0 + j * 18.0), lines[j], HORIZONTAL_ALIGNMENT_CENTER, wide.x - 12.0, ds, Color(0.22, 0.2, 0.18) * mod)


## Лежачая карточка: когда режимов много, они встают в два ряда. В низкой (лобби) — без описания.
func _draw_wide() -> void:
	var r := Rect2(Vector2.ZERO, wide)
	var mod := Color(0.55, 0.55, 0.55) if disabled else Color.WHITE
	var full := wide.y > 110.0
	var head := 60.0 if full else wide.y - 8.0
	if Art.pop:
		_pop_plate(r, head, full, mod)
	else:
		if selected:
			var slim := wide.y < 50.0
			draw_rect(r.grow(2 if slim else 5), Color(1, 0.78, 0.25), false, 4.0 if slim else 6.0)
		elif _hover and not disabled:
			draw_rect(r.grow(4), Color(1, 0.9, 0.4, 0.8), false, 4.0)
		draw_rect(Rect2(r.position + Vector2(3, 5), r.size), Color(0, 0, 0, 0.35))
		draw_rect(r, Color("1c1814") * mod)
		draw_rect(r.grow(-4), Color("efe6d2") * mod)
		draw_rect(Rect2(4, 4, head + 4.0, head), tint * mod)
		draw_rect(Rect2(4, head, wide.x - 8.0, 4.0) if full else Rect2(head + 6.0, 4, 3, head), tint.darkened(0.25) * mod)
	var ic := Art.icon(icon_id)
	if ic:
		draw_texture_rect(ic, Rect2(10, 6, head - 6.0, head - 6.0) if full else Rect2(9, 7, head - 6.0, head - 6.0), false, mod)
	var f := ThemeDB.fallback_font
	var tw := wide.x - head - 22.0
	if tw < 40.0:
		return   # от карточки осталась одна иконка (много любимых)
	var fs := 23
	while fs > 13 and f.get_string_size(tr(title), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > tw:
		fs -= 1
	draw_string(f, Vector2(head + 15.0, (head + 4.0) / 2.0 + 10.0), tr(title), HORIZONTAL_ALIGNMENT_LEFT, tw + 4.0, fs, Color(0.1, 0.09, 0.08) * mod)
	if not full:
		if footer != "":
			draw_string(f, Vector2(head + 15.0, wide.y - 11.0), tr(footer), HORIZONTAL_ALIGNMENT_LEFT, tw, 13, Color(0.4, 0.34, 0.28) * mod)
		return
	var lines := tr(desc).split("\n")
	var ds := CardButton.fit_size(lines, wide.x - 22.0, 15)
	for j in lines.size():
		draw_string(f, Vector2(12, head + 23.0 + j * 18.0), lines[j], HORIZONTAL_ALIGNMENT_LEFT, wide.x - 20.0, ds, Color(0.22, 0.2, 0.18) * mod)
	if footer != "":
		draw_string(f, Vector2(0, wide.y - 10.0), tr(footer), HORIZONTAL_ALIGNMENT_CENTER, wide.x, 12, Color(0.4, 0.34, 0.28) * mod)


func _draw() -> void:
	if wide.y > 180.0:
		_draw_tall()
		return
	if wide != Vector2.ZERO:
		_draw_wide()
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var r := Rect2(Vector2.ZERO, Vector2(200, 290))
	var mod := Color(0.55, 0.55, 0.55) if disabled else Color.WHITE
	if Art.pop:
		var edge := Rect2(3.6, 3.9, 187.4, 276.5)   # карточка на картинке, без тени
		if selected:
			CardButton.outline(self, edge.grow(9), Color("ffcf3d"), 9, 27)
		elif _hover and not disabled:
			CardButton.outline(self, edge.grow(6), Color("ffe68a"), 6, 24)
	elif selected:
		draw_rect(r.grow(8), Color(1, 0.78, 0.25), false, 8.0)
	elif _hover and not disabled:
		draw_rect(r.grow(6), Color(1, 0.9, 0.4, 0.8), false, 5.0)
	var frame := Art.tex("card_frame") if Art.enabled() else null
	var paint := Art.tex("card_frame", "paint") if Art.enabled() else null
	if frame:
		draw_texture_rect(frame, r, false, mod)
		if paint:
			draw_texture_rect(paint, r, false, tint * mod)
	else:
		# «классика»: простая карточка
		draw_rect(r, Color(0.95, 0.93, 0.88) * mod)
		draw_rect(Rect2(10, 10, 180, 110), tint * mod)
		draw_rect(r, Color(0.1, 0.1, 0.1), false, 4.0)
	var ic := Art.icon(icon_id)
	if ic:
		draw_texture_rect(ic, Rect2(55, 22, 90, 90), false, mod)
	var f := ThemeDB.fallback_font
	draw_string(f, Vector2(0, 160), tr(title), HORIZONTAL_ALIGNMENT_CENTER, 200, 24, Color(0.1, 0.09, 0.08) * mod)
	var lines := tr(desc).split("\n")
	var ds := CardButton.fit_size(lines, 178.0, 17)
	for j in lines.size():
		draw_string(f, Vector2(5, 198 + j * 21), lines[j], HORIZONTAL_ALIGNMENT_CENTER, 190, ds, Color(0.22, 0.2, 0.18) * mod)
	if footer != "":
		draw_string(f, Vector2(0, 272), tr(footer), HORIZONTAL_ALIGNMENT_CENTER, 200, 17, Color(0.4, 0.34, 0.28) * mod)
