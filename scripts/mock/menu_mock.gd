extends Control
## Макеты главного меню (только для показа вариантов): --menu-mock=1|2|3

var variant := 1
var t := 0.0
const ORANGE := Color("ff8a3d")
const MODES := [
	["Раунды", "каждый сам за себя,\nкарточки после раунда", "cls_sniper"],
	["Арена", "растите, собирайте\nвагоны и уровни", "cls_hive"],
	["Оборона", "вместе против волн\nи боссов", "barrier"],
	["Дуэль", "1 на 1 до 5 побед", "twin"],
	["2 на 2", "командные раунды", "armor"],
]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	match variant:
		1: _build_hq()
		2: _build_cards()
		3: _build_arcade()


func _process(d: float) -> void:
	t += d
	queue_redraw()


func _btn(text: String, size_px: Vector2, fs: int, bg: Color, fg: Color, border: Color, radius := 6) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size_px
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg.lightened(0.2))
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg.lightened(0.12) if st == "hover" else bg
		sb.border_color = border
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(radius)
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 4)
		b.add_theme_stylebox_override(st, sb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT if size_px.x > 300 else HORIZONTAL_ALIGNMENT_CENTER
	return b


func _label(text: String, fs: int, col: Color, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", outline)
	return l


# ---------- 1. «Штаб»: слева большие кнопки, справа ваш танк ----------
func _build_hq() -> void:
	var col := VBoxContainer.new()
	col.position = Vector2(70, 150)
	col.add_theme_constant_override("separation", 12)
	add_child(col)
	var items := [["▶  ИГРАТЬ С ДРУЗЬЯМИ (STEAM)", true], ["⌁  ИГРА ПО IP", false], ["⚔  ОДНОМУ С БОТАМИ", false],
		["⚙  ГАРАЖ", false], ["✎  РЕДАКТОР КАРТ", false], ["✕  ВЫХОД", false]]
	for it in items:
		var main: bool = it[1]
		col.add_child(_btn(it[0], Vector2(470, 64 if main else 52), 26 if main else 21,
			ORANGE if main else Color(0.12, 0.14, 0.12, 0.92), Color(0.1, 0.07, 0.03) if main else Color(0.92, 0.9, 0.82),
			ORANGE.darkened(0.4) if main else Color(0.45, 0.5, 0.38)))
	var nick := _label("ТАНКИСТ 940", 30, Color.WHITE, 6)
	nick.position = Vector2(820, 470)
	nick.size = Vector2(360, 40)
	nick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(nick)
	var lvl := _label("Уровень 3  ·  опыт 240 / 300", 18, Color(0.85, 0.9, 0.75), 4)
	lvl.position = Vector2(820, 510)
	lvl.size = Vector2(360, 30)
	lvl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(lvl)


# ---------- 2. «Карточки режимов» в стиле карточек улучшений ----------
func _build_cards() -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(120, 610)
	bar.add_theme_constant_override("separation", 14)
	add_child(bar)
	for it in [["Steam: лобби с друзьями", ORANGE], ["Игра по IP", Color(0.2, 0.24, 0.3)], ["Гараж", Color(0.2, 0.24, 0.3)], ["Редактор", Color(0.2, 0.24, 0.3)], ["Выход", Color(0.35, 0.14, 0.12)]]:
		var w := 320 if it[0].begins_with("Steam") else 180
		bar.add_child(_btn(it[0], Vector2(w, 56), 21, it[1], Color.WHITE, Color(1, 1, 1, 0.25), 10))


# ---------- 3. «Аркада»: живой бой на фоне, крупный логотип и список ----------
func _build_arcade() -> void:
	var col := VBoxContainer.new()
	col.position = Vector2(440, 300)
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	var items := ["ИГРАТЬ ПО STEAM", "ИГРА ПО IP", "С БОТАМИ", "ГАРАЖ", "РЕДАКТОР", "ВЫХОД"]
	for i in items.size():
		var sel := i == 0
		var b := _btn(("►  " if sel else "    ") + items[i], Vector2(400, 50), 28 if sel else 24,
			Color(1, 0.85, 0.2, 0.95) if sel else Color(0, 0, 0, 0.0), Color(0.1, 0.05, 0.1) if sel else Color.WHITE,
			Color(0, 0, 0, 0) if not sel else Color(0.5, 0.3, 0.0), 0)
		col.add_child(b)


func _tank(pos: Vector2, rot: float, tur: float, c: Color, k: float) -> void:
	if Art.enabled():
		Art.draw_part(self, "hull", pos, rot, k, c, 0.0, true)
		Art.draw_part(self, "turret", pos, tur, k, c, 0.0, true)


func _draw() -> void:
	var vs := size
	match variant:
		1:
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.06, 0.08, 0.05, 0.72))
			draw_rect(Rect2(0, 0, 640, vs.y), Color(0.04, 0.05, 0.03, 0.55))
			# логотип: трафаретные буквы с полосой
			var f := ThemeDB.fallback_font
			draw_string_outline(f, Vector2(70, 110), "RCFT", HORIZONTAL_ALIGNMENT_LEFT, -1, 96, 10, Color.BLACK)
			draw_string(f, Vector2(70, 110), "RCFT", HORIZONTAL_ALIGNMENT_LEFT, -1, 96, ORANGE)
			draw_string(f, Vector2(320, 104), "танки · рикошеты · карточки", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.85, 0.85, 0.75))
			for i in 12:
				draw_rect(Rect2(70 + i * 40, 128, 24, 8), ORANGE if i % 2 == 0 else Color(0.1, 0.1, 0.1))
			# подиум с танком
			var c := Vector2(1000, 330)
			draw_circle(c, 150, Color(0, 0, 0, 0.35))
			draw_arc(c, 150, 0, TAU, 64, ORANGE.darkened(0.2), 4.0)
			draw_arc(c, 170, t * 0.5, t * 0.5 + 2.0, 32, ORANGE, 3.0)
			draw_arc(c, 170, t * 0.5 + PI, t * 0.5 + PI + 2.0, 32, ORANGE, 3.0)
			_tank(c, -PI / 2 + sin(t * 0.7) * 0.3, -PI / 2 + sin(t * 1.1) * 0.6, ORANGE, 3.6)
		2:
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.05, 0.06, 0.1, 0.78))
			var f := ThemeDB.fallback_font
			draw_string_outline(f, Vector2(0, 92), "RCFT", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 80, 10, Color.BLACK)
			draw_string(f, Vector2(0, 92), "RCFT", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 80, Color.WHITE)
			draw_string(f, Vector2(0, 128), "выберите режим — играть одному с ботами или с друзьями в лобби", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 18, Color(1, 1, 1, 0.65))
			var frame := Art.tex("card_frame")
			var paint := Art.tex("card_frame", "paint")
			var cols := [Color("ff8a3d"), Color("a3ff6b"), Color("5ad1ff"), Color("ff6b6b"), Color("c9a0ff")]
			for i in MODES.size():
				var hover := i == 0
				var cw := 200.0
				var ch := 290.0
				var x := 90.0 + i * 225.0
				var y := 165.0 - (14.0 if hover else 0.0)
				var r := Rect2(x, y, cw, ch)
				if hover:
					draw_rect(r.grow(6), Color(1, 0.9, 0.4), false, 5.0)
				if frame:
					draw_texture_rect(frame, r, false)
				if paint:
					draw_texture_rect(paint, r, false, cols[i])
				var ic := Art.icon(MODES[i][2])
				if ic:
					draw_texture_rect(ic, Rect2(x + cw / 2 - 45, y + 20, 90, 90), false)
				draw_string(f, Vector2(x, y + 150), MODES[i][0], HORIZONTAL_ALIGNMENT_CENTER, cw, 24, Color(0.1, 0.09, 0.08))
				var lines: PackedStringArray = MODES[i][1].split("\n")
				for j in lines.size():
					draw_string(f, Vector2(x + 8, y + 190 + j * 22), lines[j], HORIZONTAL_ALIGNMENT_CENTER, cw - 16, 16, Color(0.2, 0.18, 0.16))
				draw_string(f, Vector2(x, y + 268), "с ботами", HORIZONTAL_ALIGNMENT_CENTER, cw, 14, Color(0.35, 0.3, 0.25))
			draw_string(f, Vector2(0, 590), "Танкист 940 · уровень 3", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 16, Color(1, 1, 1, 0.55))
		3:
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.0, 0.06, 0.45))
			# «бой» на фоне
			for i in 4:
				var a := t * 0.4 + i * TAU / 4
				var p := Vector2(640, 380) + Vector2(cos(a) * 430, sin(a * 1.3) * 230)
				_tank(p, a + PI / 2, a + PI + sin(t + i), [Color("ff8a3d"), Color("5ad1ff"), Color("a3ff6b"), Color("ff6bd5")][i], 1.4)
			var f := ThemeDB.fallback_font
			var bob := sin(t * 2.0) * 6.0
			for k in [[8, Color("ff2e88")], [4, Color("3de0ff")]]:
				draw_string(f, Vector2(k[0], 190 + bob + k[0]), "RCFT", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 150, k[1])
			draw_string(f, Vector2(0, 190 + bob), "RCFT", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 150, Color("fff4c2"))
			draw_string(f, Vector2(0, 250), "ТАНКОВЫЕ ДУЭЛИ С КАРТОЧКАМИ", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 22, Color(1, 0.85, 0.2))
			draw_string(f, Vector2(0, 700), "Танкист 940 · ур. 3        ↑↓ / мышь — выбор", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 15, Color(1, 1, 1, 0.5))
