extends Control
## Жетон и число рядом: цена на плитке, баланс в магазине и гараже.

var amount := 0
var fs := 16
var text := ""            # вместо числа; жетон тогда не рисуется
var color := Color(1.0, 0.86, 0.45)
var plate := false        # тёмная подложка, чтобы читалось поверх танка


func setup(n: int, font_size := 16, with_plate := false) -> void:
	amount = n
	fs = font_size
	plate = with_plate
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	refresh()


func refresh() -> void:
	custom_minimum_size = Vector2(_text_x() + _width() + (6.0 if plate else 0.0), fs * 1.45)
	size = custom_minimum_size
	queue_redraw()


func _label() -> String:
	return text if text != "" else str(amount)


func _width() -> float:
	return get_theme_default_font().get_string_size(_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _text_x() -> float:
	return (6.0 if plate else 0.0) + (fs * 1.3 if text == "" else 0.0)


func _draw() -> void:
	if plate:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.04, 0.05, 0.08, 0.85)
		sb.set_corner_radius_all(6)
		draw_style_box(sb, Rect2(Vector2.ZERO, custom_minimum_size))
	if text == "":
		draw_token(self, Vector2((6.0 if plate else 0.0) + fs * 0.55, custom_minimum_size.y / 2), fs * 0.52)
	draw_string(get_theme_default_font(), Vector2(_text_x(), custom_minimum_size.y / 2 + fs * 0.36), _label(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


## Шестигранный жетон с танковой гусеницей-шевроном: не спутать с круглыми монетами «Штурма».
static func draw_token(ci: CanvasItem, c: Vector2, r: float) -> void:
	for ring in [[1.0, Color("7a4a12")], [0.86, Color("ffc83d")], [0.62, Color("e09a24")]]:
		var pts := PackedVector2Array()
		for i in 6:
			pts.append(c + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * r * float(ring[0]))
		ci.draw_colored_polygon(pts, ring[1])
	ci.draw_polyline(PackedVector2Array([c + Vector2(-0.32, 0.2) * r, c + Vector2(0, -0.24) * r, c + Vector2(0.32, 0.2) * r]), Color("fff3c4"), maxf(1.5, r * 0.2))
