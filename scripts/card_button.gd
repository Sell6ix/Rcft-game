extends Button
## Большая карточка выбора (дуэль/раунды): рамка + окно с иконкой + название + описание.
## В стиле «classic» — обычная кнопка с текстом.

const ControlsScript := preload("res://scripts/controls.gd")

var card_id := ""
var _hover := false
var selected := false


const K_DEFAULT := 1.3   # масштаб карточки на экране выбора
var K := K_DEFAULT       # меньше, когда вариантов много (выбор класса)
var key_hint := ""
const RARE_COL := Color("9a4dff")
var ribbon := ""         # ленточка над карточкой: шаг к синергии, замена способности
var ribbon_col := Color("ffd84a")
var view_only := false   # чужой выбор: карточку показываем, но нажать нельзя


func setup(id: String, hint: String = "", k: float = K_DEFAULT) -> void:
	K = k
	card_id = id
	key_hint = hint
	var card: Dictionary = Cards.get_card(id)
	custom_minimum_size = Vector2(220, 300) * K
	pivot_offset = custom_minimum_size / 2.0
	focus_mode = Control.FOCUS_NONE
	if not Art.enabled():
		text = "%s%s%s\n\n%s" % [("[%s] " % hint) if hint != "" else "", tr(card["name"]), tr("\nредкая синергия") if id.begins_with("syn_") else ("\n" + tr("★ РЕДКАЯ ★") if Cards.is_rare(id) else ""), ControlsScript.kt(Cards.desc(id))]
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_theme_font_size_override("font_size", int(22.0 * K / K_DEFAULT))
		add_theme_color_override("font_color", card["color"])
		add_theme_color_override("font_hover_color", Color.WHITE)
		if ribbon != "":
			text = ribbon + "\n\n" + text
		if view_only:
			add_theme_color_override("font_disabled_color", card["color"])
		return
	text = ""
	flat = true
	var empty := StyleBoxEmpty.new()
	for s in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(s, empty)
	mouse_entered.connect(func() -> void:
		_hover = true
		Sfx.play("ui_hover", null, -14.0)
		create_tween().tween_property(self, "scale", Vector2(1.07, 1.07), 0.08)
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hover = false
		create_tween().tween_property(self, "scale", Vector2.ONE, 0.08)
		queue_redraw())


## Цвет строки описания: «+» — плюс (зелёный), «−» — минус (красный).
static func line_color(line: String) -> Color:
	var l := line.strip_edges()
	if l.begins_with("+"):
		return Color(0.08, 0.45, 0.12)
	if l.begins_with("−") or l.begins_with("-"):
		return Color(0.7, 0.12, 0.1)
	return Color(0.15, 0.13, 0.12)


## Размер шрифта, при котором самая длинная строка помещается в ширину карточки (раньше длинные обрезались).
static func fit_size(lines: PackedStringArray, width: float, size: int) -> int:
	while size > 9 and Array(lines).any(func(l): return ThemeDB.fallback_font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width):
		size -= 1
	return size


static func outline(ci: CanvasItem, r: Rect2, col: Color, width: int, radius: int) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = col
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	ci.draw_style_box(sb, r)


func _draw() -> void:
	if not Art.enabled() or card_id == "":
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(K, K))
	var card: Dictionary = Cards.get_card(card_id)
	var frame := Art.tex("card_frame")
	var paint := Art.tex("card_frame", "paint")
	var rect := Rect2(Vector2.ZERO, Vector2(220, 300))
	var mod := Color(0.55, 0.55, 0.55) if disabled and not view_only else Color.WHITE
	var edge := rect
	if Art.pop:
		edge = Rect2(4, 4, 206, 286)   # сама карточка на картинке, без тени: обводка идёт по её скруглению
		if selected:
			outline(self, edge.grow(9), Color("5fe06a"), 9, 29 if Art.style != "comic" else 0)
		elif _hover and not disabled:
			outline(self, edge.grow(6), Color("ffd84a"), 6, 26 if Art.style != "comic" else 0)
	elif selected:
		draw_rect(rect.grow(7), Color(0.35, 1.0, 0.4), false, 7.0)
	elif _hover and not disabled:
		draw_rect(rect.grow(4), Color(1, 0.9, 0.4, 0.9), false, 4.0)
	if frame:
		draw_texture_rect(frame, rect, false, mod)
	if paint:
		draw_texture_rect(paint, rect, false, Color(card["color"]) * mod)
	if Cards.is_rare(card_id):
		# редкая: рамка и подпись — узнаётся не только по цвету
		if Art.pop:
			outline(self, edge.grow(-4), RARE_COL * mod, 5, 17 if Art.style == "pop" else 0 if Art.style == "comic" else 9)
		else:
			draw_rect(rect.grow(-3), RARE_COL * mod, false, 5.0)
		draw_string(ThemeDB.fallback_font, Vector2(10, 262), tr("★ РЕДКАЯ ★"), HORIZONTAL_ALIGNMENT_CENTER, 200, 14, RARE_COL.darkened(0.25) * mod)
	var ic := Art.icon(card_id)
	if ic:
		var isz := Vector2(96, 96)
		draw_texture_rect(ic, Rect2(Vector2(107, 70) - isz / 2, isz), false, mod)
	else:
		var cc := Vector2(110, 70)
		draw_circle(cc, 38.0, Color(card["color"]).darkened(0.35) * mod)
		draw_circle(cc, 38.0, Color(0.1, 0.09, 0.08) * mod, false, 3.0)
		draw_string(ThemeDB.fallback_font, cc + Vector2(-38, 15), tr(str(card["name"])).trim_prefix("★ ").substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, 76, 44, Color.WHITE * mod)
	var font := ThemeDB.fallback_font
	var title: String = tr(str(card["name"]))
	# поля текста: у «Сочной» рамка толще
	var tx := 15.0 if Art.pop else 10.0
	var tw := 184.0 if Art.pop else 200.0
	var tsize := fit_size([title], tw, 19 if title.length() <= 18 else 16)
	draw_string(font, Vector2(tx, 157), title, HORIZONTAL_ALIGNMENT_CENTER, tw, tsize, (Color("a8740a") if card_id.begins_with("syn_") else Color(0.1, 0.09, 0.08)) * mod)
	var lines: PackedStringArray = ControlsScript.kt(Cards.desc(card_id)).split("\n")
	var y := 192.0
	var dsize := fit_size(lines, tw - 4.0, 14)
	var step := 19.0 if lines.size() <= 4 else 16.0
	for line in lines:
		draw_string(font, Vector2(tx + 2.0, y), line, HORIZONTAL_ALIGNMENT_CENTER, tw - 4.0, dsize, line_color(line) * mod)
		y += step
	if ribbon != "":
		var rr := Rect2(4, -15, 212, 26)
		draw_rect(rr, Color("1b1f27"))
		draw_rect(rr, ribbon_col, false, 2.0)
		draw_string(font, Vector2(8, 3), ribbon, HORIZONTAL_ALIGNMENT_CENTER, 204, fit_size([ribbon], 200.0, 14), ribbon_col)
	if key_hint != "" and not ControlsScript.pad and not ControlsScript.touch:
		draw_string(font, Vector2(10, 274 if Art.pop else 280), tr("клавиша %s") % key_hint, HORIZONTAL_ALIGNMENT_CENTER, 200, 13, Color(0.4, 0.37, 0.33) * mod)
