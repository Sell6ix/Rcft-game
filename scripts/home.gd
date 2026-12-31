extends Control
## Главный экран: танк игрока, выбранный режим и одна большая кнопка «В бой!». Режимы — на своей странице.
## Расклад и рисунок свои у каждого из трёх новых стилей; прежние стили берут расклад «Сочной» и свои цвета.
## Экран только рисует и сообщает сигналами, что нажали: открывает окна main.gd.

signal play
signal modes
signal tune          # настройки матча выбранного режима
signal friends
signal garage
signal shop
signal quests
signal settings
signal more

const UiTheme := preload("res://scripts/ui_theme.gd")
const Backdrop := preload("res://scripts/backdrop.gd")
const Tile := preload("res://scripts/garage_tile.gd")
const Look := preload("res://scripts/look.gd")
const Pal := preload("res://scripts/look_pal.gd")
const TokenTag := preload("res://scripts/token_tag.gd")
const RIM := Color("20203f")
const CREAM := Color("fff6e2")

var game: Node
var btns := {}           # имя -> кнопка
var _tank: Control
var _t := 0.0
var _busy := false


## Кнопка, которую рисует painter. Надпись остаётся в text: её читают геймпад, подсказки и проверки.
class Tap extends Button:
	var painter: Callable
	var hot := false

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		set_meta("phone_keep", true)
		for s in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			add_theme_color_override(c, Color.TRANSPARENT)
		clip_text = true
		mouse_entered.connect(_grow.bind(true))
		mouse_exited.connect(_grow.bind(false))
		pressed.connect(func() -> void: Sfx.play("ui_click", null, -6.0))

	func _grow(on: bool) -> void:
		hot = on
		if on:
			Sfx.play("ui_hover", null, -14.0)
		pivot_offset = size / 2.0
		create_tween().tween_property(self, "scale", Vector2.ONE * (1.03 if on else 1.0), 0.08)
		queue_redraw()

	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)


func setup(p_game: Node) -> void:
	game = p_game
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tank = Control.new()
	_tank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tank.draw.connect(_draw_tank)
	add_child(_tank)
	_tap("mode", "Режимы", modes, _paint_mode)
	_tap("play", "В бой!", play, _paint_play)
	btns["play"].set_meta("pad_first", true)
	_tap("prof", "Профиль", quests, _paint_prof)
	_tap("tasks", "Задания дня", quests, _paint_tasks)
	for b in [["tune", "Настроить матч", tune, "4a5068"], ["friends", "С друзьями", friends, "3aa0ff"], ["garage", "Гараж", garage, "ff8a3d"], ["shop", "Магазин", shop, "3fae5a"],
			["quests", "Задания", quests, "8d5cf0"], ["settings", "Настройки", settings, "4a5068"], ["more", "Ещё", more, "f06aa8"]]:
		var btn: Button = game._bar_button(b[1], 10, Color(b[3]), (b[2] as Signal).emit)
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2.ZERO
		btn.set_meta("phone_keep", true)
		btns[b[0]] = btn
		add_child(btn)
	resized.connect(_place)
	Art.style_changed.connect(_place)
	visibility_changed.connect(refresh)
	_place()


func _tap(id: String, title: String, sig: Signal, painter: Callable) -> void:
	var b := Tap.new()
	b.text = title
	b.painter = painter
	b.pressed.connect(sig.emit)
	btns[id] = b
	add_child(b)


func refresh() -> void:
	if not is_visible_in_tree():
		return
	game.progress.ensure_quests()
	queue_redraw()
	for b in btns.values():
		b.queue_redraw()


func _process(d: float) -> void:
	if is_visible_in_tree():
		_t += d
		_tank.queue_redraw()


# ---------- Расклад ----------

func _put(id: String, r: Rect2, rot := 0.0, fs := 21) -> void:
	var b: Button = btns[id]
	b.position = r.position
	b.size = r.size
	b.pivot_offset = r.size / 2.0
	b.rotation = rot
	b.add_theme_font_size_override("font_size", fs)


func _place() -> void:
	var w := size.x
	var h := size.y
	if w < 100.0:
		return
	var nav := ["garage", "shop", "quests", "settings", "more"]
	match Art.style:
		"comic":
			nav.insert(3, "friends")
			var bw := (w - 48.0 - 5 * 12.0) / 6.0
			for i in 6:
				_put(nav[i], Rect2(24 + i * (bw + 12), h - 82, bw, 66))
			var x := _comic_x()
			_put("mode", Rect2(x - 30, 20, w - x + 10, (h - 122) * 0.4))
			_put("play", Rect2(x - 84, 20 + (h - 122) * 0.58, w - x + 64, (h - 122) * 0.42))
			_put("tune", Rect2(x - 26, 30 + (h - 122) * 0.4, w - x + 4, (h - 122) * 0.18 - 14))
			_put("prof", Rect2(40, h - 192, 316, 74))
			_put("tasks", Rect2(40, 126, 316, 204))
			_tank.position = Vector2(maxf((x - 60) * 0.58, 366.0 + (x - 420.0) * 0.5), (h - 100) * 0.52)
		"table":
			nav.insert(3, "friends")
			var bw := minf(196.0, (w - 60.0 - 5 * 12.0) / 6.0)
			for i in 6:
				_put(nav[i], Rect2((w - 6 * bw - 60) / 2.0 + i * (bw + 12), h - 78, bw, 62))
			_put("prof", Rect2(32, 24, 356, 92), -0.025)
			_put("mode", Rect2(100, 140, 216, 304), -0.05)
			_put("tune", Rect2(94, h - 256, 250, 54), 0.02)
			_put("tasks", Rect2(w - 402, 118, 362, 206), 0.025)
			_put("play", Rect2(w - 410, h - 336, 372, 186))
			_tank.position = Vector2(w * 0.5, (h - 90) * 0.5)
		_:
			var bw := 170.0
			for i in 5:
				_put(nav[i], Rect2((w - 5 * bw - 48) / 2.0 + i * (bw + 12), h - 84, bw, 64))
			_put("prof", Rect2(28, 22, 326, 84))
			_put("tasks", Rect2(28, 122, 326, 220))
			_put("friends", Rect2(28, 354, 326, 76), 0.0, 23)
			_put("mode", Rect2(w - 354, 232, 326, 150))
			_put("tune", Rect2(w - 354, 396, 326, 54))
			_put("play", Rect2(w - 354, 466, 326, 132))
			_tank.position = Vector2(w * 0.5, (h - 80) * 0.5)
	refresh()


func _comic_x() -> float:
	return size.x * 0.665


## Где посередине экрана место под «Вернуться в матч» и сообщения.
func note_y() -> float:
	return size.y - 150.0


# ---------- Рисунок ----------

func _str(ci: CanvasItem, p: Vector2, s: String, fs: int, c: Color, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT, out := 0, f: Font = null) -> void:
	if f == null:
		f = ThemeDB.fallback_font
	while w > 0.0 and fs > 11 and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
		fs -= 1
	if out > 0:
		ci.draw_string_outline(f, p, s, al, w, fs, out, Art.ink if Art.pop else Color.BLACK)
	ci.draw_string(f, p, s, al, w, fs, c)


func _flat(ci: CanvasItem, r: Rect2, bg: Color, rad := 18, border := RIM, bw := 4, sh := 7) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(rad)
	if sh > 0:
		sb.shadow_color = Color(Art.ink if Art.pop else Color.BLACK, 0.3)
		sb.shadow_size = 2
		sb.shadow_offset = Vector2(0, sh)
	ci.draw_style_box(sb, r)


func _light() -> bool:
	return Art.style == "pop"


func _poly(ci: CanvasItem, pts: PackedVector2Array, fill: Color) -> void:
	ci.draw_colored_polygon(pts, fill)


func _rim(ci: CanvasItem, pts: PackedVector2Array, w := 7.0) -> void:
	var line := pts.duplicate()
	line.append(pts[0])
	line.append(pts[1])
	ci.draw_polyline(line, Art.ink, w, true)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	match Art.style:
		"comic": _draw_comic(r)
		"table": _draw_table(r)
		"pop": _draw_pop(r)
		_: _draw_old(r)
	# название и версия
	var ver: String = "Rcft " + Profile.version_text()
	if Art.style == "comic":
		_str(self, Vector2(40, 100), "RCFT", 74, Color.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, 26, Art.title_font)
		_str(self, Vector2(_comic_x() - 330, 46), ver, 14, Color("5a4310"), 270, HORIZONTAL_ALIGNMENT_RIGHT)
	elif Art.style == "table":
		_str(self, Vector2(size.x * 0.5 - 150, 36), "RCFT", 30, Color("f3e2b8"), 300, HORIZONTAL_ALIGNMENT_CENTER)
		_str(self, Vector2(size.x - 290, 40), ver, 14, Color(1, 0.95, 0.85, 0.75), 250, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_str(self, Vector2(size.x * 0.5 - 200, 58), "RCFT", 50, Color.WHITE, 400, HORIZONTAL_ALIGNMENT_CENTER, 16)
		_str(self, Vector2(size.x - 354, 104), ver, 14, Color(1, 1, 1, 0.9), 326, HORIZONTAL_ALIGNMENT_RIGHT, 5)
	# жетоны
	var n := str(Profile.tokens)
	if Art.style == "comic":
		var at := Vector2(_comic_x() - 306, size.y - 168)
		_poly(self, _skew(Rect2(at + Vector2(6, 7), Vector2(176, 52))), Art.ink)
		_poly(self, _skew(Rect2(at, Vector2(176, 52))), Color("ffd400"))
		_rim(self, _skew(Rect2(at, Vector2(176, 52))), 5.0)
		TokenTag.draw_token(self, at + Vector2(36, 26), 17.0)
		_str(self, at + Vector2(62, 36), n, 27, Art.ink, 100)
	elif Art.style == "table":
		for p in [Vector2(-330, 78), Vector2(-306, 92), Vector2(-338, 104)]:
			draw_circle(Vector2(size.x, 0) + p + Vector2(3, 5), 20.0, Color(Art.ink, 0.4))
			TokenTag.draw_token(self, Vector2(size.x, 0) + p, 21.0)
		_str(self, Vector2(size.x - 274, 100), n, 34, Color("fff4dc"), 230, HORIZONTAL_ALIGNMENT_LEFT, 8)
	else:
		_flat(self, Rect2(size.x - 210, 24, 182, 54), Color(RIM, 0.85) if _light() else Color(0.05, 0.06, 0.09, 0.85), 14, Color(1, 1, 1, 0.15), 2, 0)
		TokenTag.draw_token(self, Vector2(size.x - 180, 51), 17.0)
		_str(self, Vector2(size.x - 154, 60), n, 25, Color.WHITE, 112)


func _skew(r: Rect2, d := 12.0) -> PackedVector2Array:
	return PackedVector2Array([r.position + Vector2(d, 0), Vector2(r.end.x + d, r.position.y), r.end - Vector2(d, 0) + Vector2(d, 0), Vector2(r.position.x, r.end.y)])


func _draw_pop(r: Rect2) -> void:
	draw_rect(r, Color("7cc653"))
	var rg := RandomNumberGenerator.new()
	rg.seed = 5
	for i in 16:
		var c := Vector2(rg.randf(), rg.randf()) * r.size
		draw_circle(c, rg.randf_range(60, 150), Color("8bd05f") if i % 2 else Color("72bd4d"))
	for x in 26:
		for side in 2:
			var p := Vector2(x * r.size.x / 25.0 + rg.randf_range(-16, 16), (-6.0 if side == 0 else r.size.y + 4.0) + rg.randf_range(-16, 16))
			Art.draw_part(self, "env_tree1b" if rg.randi() % 3 == 0 else "env_tree1", p, rg.randf_range(-0.5, 0.5), rg.randf_range(1.2, 1.7))
	for i in 9:
		Art.draw_part(self, "env_flower" if i % 3 == 0 else "env_grass", Vector2(rg.randf_range(380, r.size.x - 380), rg.randf_range(90, r.size.y - 120)), 0.0, 1.3, Color.WHITE, 0.0, false)
	var c0 := _tank.position
	draw_circle(c0 + Vector2(14, 20), 232.0, Color("1d2a4a", 0.28))
	draw_circle(c0, 232.0, RIM)
	draw_circle(c0, 227.0, Color("c9b295"))
	draw_circle(c0 - Vector2(0, 5), 224.0, Color("f2d7ae"))
	for i in 14:
		draw_arc(c0 - Vector2(0, 3), 186.0, TAU * i / 14.0, TAU * i / 14.0 + 0.3, 12, Color("ff7a2f", 0.85), 10.0, true)
	draw_circle(c0 - Vector2(0, 3), 154.0, Color("e6c08f"))
	Art.draw_fit(self, "crate_wood", c0 + Vector2(-216, 176), 0.25, 42)
	Art.draw_fit(self, "crate_wood", c0 + Vector2(-172, 206), -0.2, 42)
	Art.draw_fit(self, "barrel", c0 + Vector2(214, 166), 0.0, 34)


func _draw_table(r: Rect2) -> void:
	Art._tile(self, "floor_desk", r)
	Art.draw_light(self, r.size * Vector2(0.45, 0.35), r.size.y * 1.1, Color(1.0, 0.9, 0.66, 0.22))
	var c := _tank.position
	var m := Rect2(c - Vector2(246, 246), Vector2(492, 492))
	_flat(self, m.grow(2), Color("2d6b54"), 28, Color("245645"), 2, 10)
	Art.draw_floor(self, m.grow(-8))
	var e := m.grow(-14)
	for q in [[e.position, Vector2(e.end.x, e.position.y)], [Vector2(e.position.x, e.end.y), e.end], [e.position, Vector2(e.position.x, e.end.y)], [Vector2(e.end.x, e.position.y), e.end]]:
		draw_dashed_line(q[0], q[1], Color("f3e2b8"), 3.0, 12.0)
	draw_arc(c, 176.0, 0, TAU, 64, Color("f3e2b8", 0.6), 3.0, true)
	for i in 40:
		draw_arc(c, 194.0, TAU * i / 40.0, TAU * i / 40.0 + 0.05, 4, Color("f3e2b8", 0.7), 2.5, true)
	var ki := 0
	for p in [Vector2(-200, 196), Vector2(-146, 202)]:
		ki += 1
		var t := Art.tex("wall_blockv%d" % ki)
		draw_rect(Rect2(c + p - Vector2(20, 18), Vector2(50, 50)), Color(Art.ink, 0.4))
		if t:
			draw_texture_rect(t, Rect2(c + p - Vector2(26, 26), Vector2(52, 52)), false)
	Art.draw_fit(self, "crate_wood", c + Vector2(204, 200), 0.3, 44)
	Art.draw_fit(self, "barrel", c + Vector2(206, -206), 0.0, 38)
	Art.draw_part(self, "env_tree1", c + Vector2(-292, 214), 0.0, 1.4)
	Art.draw_part(self, "env_tree1b", c + Vector2(286, -176), 0.0, 1.2)
	# две карты под выбранной: видно, что режимов целая колода
	var b: Button = btns["mode"]
	for q in [[-0.24, Vector2(-34, 24), Color("d8432f")], [-0.14, Vector2(-14, 8), Color("3f7d9c")]]:
		draw_set_transform(b.position + b.size / 2.0 + q[1], q[0])
		_card(self, Rect2(-b.size / 2.0, b.size), q[2])
	draw_set_transform(Vector2.ZERO)


func _card(ci: CanvasItem, r: Rect2, c: Color) -> void:
	_flat(ci, r, Color("fffaf0"), 14, Color("c9b58f"), 1, 6)
	_flat(ci, r.grow(-9), Color("fffaf0"), 8, c, 3, 0)


func _draw_comic(r: Rect2) -> void:
	draw_rect(r, Color.WHITE)
	var x := _comic_x()
	var b := r.size.y - 102.0
	var main := PackedVector2Array([Vector2(20, 20), Vector2(x - 42, 20), Vector2(x - 110, b), Vector2(20, b)])
	_poly(self, main, Color("ffd400"))
	var c := _tank.position
	for i in 22:
		var a := TAU * i / 22.0
		var far := r.size.length()
		for p in Geometry2D.intersect_polygons(PackedVector2Array([c, c + Vector2.from_angle(a) * far, c + Vector2.from_angle(a + PI / 22.0) * far]), main):
			_poly(self, p, Color("ffb300"))
	var y := b * 0.62
	var row := 0
	while y < b - 6.0:
		var dx := 26.0 + (8.0 if row % 2 else 0.0)
		while dx < x - 58.0 - (y - 20.0) / (b - 20.0) * 68.0:
			Art.draw_dot(self, Vector2(dx, y), 0.8 + 3.6 * (y - b * 0.62) / (b * 0.38), Color(0, 0, 0, 0.2))
			dx += 16.0
		y += 8.0
		row += 1
	# вспышка за танком; за край кадра не вылезает
	var star := PackedVector2Array()
	for i in 32:
		var k: float = (330.0 if i % 2 == 0 else 218.0) * [1.0, 0.92, 1.06, 0.97, 1.03][i % 5]
		star.append(c + Vector2.from_angle(TAU * i / 32.0) * Vector2(k, k * 0.82))
	for p in Geometry2D.intersect_polygons(star, main):
		_poly(self, p, Color.WHITE)
		_rim(self, p, 6.0)
	_rim(self, main, 8.0)


func _draw_old(r: Rect2) -> void:
	if Art.enabled():
		Art.draw_floor(self, r)
		draw_rect(r, Color(0.03, 0.04, 0.08, 0.55))
	var c0 := _tank.position
	draw_circle(c0, 226.0, Color(0, 0, 0, 0.35))
	draw_arc(c0, 226.0, 0, TAU, 72, Color(UiTheme.ACCENT, 0.7), 4.0, true)
	Art.draw_light(self, c0, 240.0, Color(1, 1, 1, 0.14))


func _draw_tank() -> void:
	var k := 4.7 if Art.style != "table" else 4.4
	var rot := -PI / 2.0 if Art.style != "comic" else -0.5
	var tur := rot + sin(_t * 0.7) * 0.45 + 0.35
	if Profile.fx_low:
		tur = rot + 0.4 + sin(_t * 0.5) * 0.25
	# танк крупный: тень и кольцо боевого размера закрыли бы полэкрана
	var was := Art.shade_at
	Look.ring = false
	Art.shade_at = was * (0.45 if Art.style == "comic" else 0.7)
	Pal.draw_pal(_tank, Vector2(168, 128), -PI / 2, 2.6, Color(Profile.color), Profile.cos, _t, 0.0)
	Tile.draw_look(_tank, Vector2.ZERO, k, rot, tur, Color(Profile.color), Profile.skin, Profile.cos)
	Art.shade_at = was
	Look.ring = true


# ---------- Кнопки-картинки ----------

func _mode() -> Array:
	return game.MENU_MODES[game.home_mode()]


func _paint_mode(b: Button) -> void:
	var m := _mode()
	var r := Rect2(Vector2.ZERO, b.size)
	var ic: Texture2D = Art.icon(m[2])
	var desc: PackedStringArray = tr(m[1]).split("\n")
	match Art.style:
		"comic":
			var pts := PackedVector2Array([Vector2(24, 0), Vector2(r.end.x, 0), r.end, Vector2(-4, r.end.y)])
			_poly(b, pts, Color("1fa2ff") if not b.hot else Color("55b9ff"))
			var y := r.size.y * 0.45
			var row := 0
			while y < r.size.y - 6.0:
				var dx := 12.0 + (8.0 if row % 2 else 0.0)
				while dx < r.size.x - 6.0:
					Art.draw_dot(b, Vector2(dx, y), 0.6 + 3.0 * (y / r.size.y - 0.45) * 1.8, Color(0, 0, 0, 0.16))
					dx += 16.0
				y += 8.0
				row += 1
			_rim(b, pts, 8.0)
			var isz := minf(150.0, r.size.y * 0.62)
			if ic:
				b.draw_texture_rect(ic, Rect2(r.size.x - isz - 18, 14, isz, isz), false)
			_str(b, Vector2(34, 58), tr(m[0]), 38, Color.WHITE, r.size.x - isz - 66, HORIZONTAL_ALIGNMENT_LEFT, 14, Art.title_font)
			for i in desc.size():
				_str(b, Vector2(34, 92 + i * 24), desc[i], 18, Color.WHITE, r.size.x - isz - 66, HORIZONTAL_ALIGNMENT_LEFT, 7)
			var tag := Rect2(24, r.size.y - 58, r.size.x - 48, 42)
			b.draw_rect(tag, Color.WHITE)
			b.draw_rect(tag, Art.ink, false, 4.0)
			_str(b, tag.position + Vector2(0, 29), tr("Выбрать режим"), 20, Art.ink, tag.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		"table":
			var c := Color(m[3]).lerp(Color("5a3a20"), 0.35)
			_card(b, r, c)
			var win := Rect2(12, 12, r.size.x - 24, 142)
			b.draw_rect(win, Color(m[3]).lerp(Color("8a6a48"), 0.3))
			b.draw_rect(win.grow(-7), Color("fff4dc", 0.6), false, 2.0)
			if ic:
				b.draw_texture_rect(ic, Rect2(win.get_center() - Vector2(58, 58), Vector2(116, 116)), false)
			_str(b, Vector2(16, 188), tr(m[0]), 29, c.darkened(0.25), r.size.x - 32, HORIZONTAL_ALIGNMENT_CENTER)
			for i in desc.size():
				_str(b, Vector2(18, 212 + i * 19), desc[i], 15, Color("3a241a"), r.size.x - 36, HORIZONTAL_ALIGNMENT_CENTER)
			_str(b, Vector2(18, r.size.y - 18), tr("Выбрать режим"), 17, Color("b3301f"), r.size.x - 36, HORIZONTAL_ALIGNMENT_CENTER)
		_:
			var fg := RIM if _light() else Color.WHITE
			_flat(b, r, CREAM if _light() else Color(0.07, 0.09, 0.13, 0.92), 18, (Color("ff9a2f") if b.hot else RIM) if _light() else Color(1, 1, 1, 0.5 if b.hot else 0.2), 4 if _light() else 2)
			_flat(b, Rect2(14, 14, 96, 96), Color(m[3]), 14, RIM, 3, 0)
			if ic:
				b.draw_texture_rect(ic, Rect2(20, 20, 84, 84), false)
			_str(b, Vector2(124, 42), tr(m[0]), 27, fg, 190)
			for i in desc.size():
				_str(b, Vector2(124, 66 + i * 20), desc[i], 15, Color(fg, 0.85), 192)
			_str(b, Vector2(14, 137), tr("Выбрать режим"), 18, Color("0f6bb0") if _light() else UiTheme.ACCENT, 298, HORIZONTAL_ALIGNMENT_CENTER)


func _paint_play(b: Button) -> void:
	var r := Rect2(Vector2.ZERO, b.size)
	var down := b.button_pressed or b.get_draw_mode() == BaseButton.DRAW_PRESSED
	match Art.style:
		"comic":
			var pts := PackedVector2Array([Vector2(26, 0), Vector2(r.end.x, 0), r.end, Vector2(-4, r.end.y)])
			_poly(b, pts, Color("ff3b30"))
			var c := r.get_center()
			for i in 20:
				var a := TAU * i / 20.0
				for p in Geometry2D.intersect_polygons(PackedVector2Array([c, c + Vector2.from_angle(a) * 700, c + Vector2.from_angle(a + PI / 20.0) * 700]), pts):
					_poly(b, p, Color("ff6a4a") if not b.hot else Color("ff8a5a"))
			_rim(b, pts, 8.0)
			b.draw_set_transform(c, -0.05, Vector2.ONE * (0.95 if down else 1.0))
			_str(b, Vector2(-c.x + 24, 32), tr("В бой!").to_upper(), 92, Color.WHITE, r.size.x - 48, HORIZONTAL_ALIGNMENT_CENTER, 30, Art.title_font)
			b.draw_set_transform(Vector2.ZERO)
		"table":
			var i := r.grow(-14)
			var rad := int(i.size.y / 2.0)
			_flat(b, r.grow(-4), Color("efcf9f"), rad + 10, Color("a06f45"), 3, 12)
			_flat(b, i, Color("7d150c"), rad, Color("7d150c"), 0, 0)
			var top := Rect2(i.position + Vector2(0, 8 if down else 0), i.size - Vector2(0, 12))
			_flat(b, top, Color("e23a26") if not b.hot else Color("f04c36"), rad - 6, Color("ff8d75"), 0, 0)
			_flat(b, Rect2(top.position + Vector2(rad * 0.7, 9), Vector2(top.size.x - rad * 1.4, 12)), Color(1, 1, 1, 0.28), 6, Color.WHITE, 0, 0)
			_str(b, Vector2(top.position.x + 20, top.get_center().y + 24), tr("В бой!"), 66, Color("fff6e4"), top.size.x - 40, HORIZONTAL_ALIGNMENT_CENTER, 10)
		_:
			var col := Color("ffb01f") if _light() else Color("3fae5a")
			if b.hot:
				col = col.lightened(0.15)
			_flat(b, r, RIM, 30, RIM, 0, 9)
			_flat(b, r.grow(-4), col.darkened(0.25), 26, RIM, 0, 0)
			_flat(b, r.grow(-4).grow_individual(0, 0, 0, -11 if not down else -2), col, 26, RIM, 0, 0)
			_flat(b, Rect2(26, 10, r.size.x - 52, 6), Color(1, 1, 1, 0.45), 3, RIM, 0, 0)
			_str(b, Vector2(16, r.size.y / 2.0 + 17), tr("В бой!"), 56, Color.WHITE, r.size.x - 32, HORIZONTAL_ALIGNMENT_CENTER, 14)


func _paint_prof(b: Button) -> void:
	var r := Rect2(Vector2.ZERO, b.size)
	var into := float(Profile.xp % Profile.XP_PER_LEVEL) / Profile.XP_PER_LEVEL
	var lvl := tr("Уровень %d") % Profile.level()
	match Art.style:
		"comic":
			_poly(b, _skew(Rect2(Vector2(7, 8), r.size - Vector2(12, 0))), Art.ink)
			_poly(b, _skew(Rect2(Vector2.ZERO, r.size - Vector2(12, 0))), Color.WHITE if not b.hot else Color("fff3a8"))
			_rim(b, _skew(Rect2(Vector2.ZERO, r.size - Vector2(12, 0))), 5.0)
			_str(b, Vector2(26, 32), Profile.nickname, 24, Art.ink, r.size.x - 60)
			_str(b, Vector2(22, 57), lvl, 17, Art.ink, 120)
			b.draw_rect(Rect2(142, 44, 140, 14), Color("d8d2ea"))
			b.draw_rect(Rect2(142, 44, 140 * into, 14), Color("39c46a"))
			b.draw_rect(Rect2(142, 44, 140, 14), Art.ink, false, 3.0)
		"table":
			_flat(b, r, Color("f7ecd2") if not b.hot else Color("fffaf0"), 2, Color("d8c79f"), 1, 5)
			_str(b, Vector2(22, 40), Profile.nickname, 29, Color("3a1d0e"), r.size.x - 44)
			_str(b, Vector2(22, 70), tr("%s, до следующего %d очков") % [lvl, Profile.XP_PER_LEVEL - Profile.xp % Profile.XP_PER_LEVEL], 17, Color("5a3a20"), r.size.x - 44)
		_:
			var fg := RIM if _light() else Color.WHITE
			_flat(b, r, CREAM if _light() else Color(0.07, 0.09, 0.13, 0.92), 18, RIM if _light() else Color(1, 1, 1, 0.2), 4 if _light() else 2)
			_flat(b, Rect2(12, 12, 60, 60), Color("8d5cf0"), 14, RIM, 3, 0)
			_str(b, Vector2(12, 53), str(Profile.level()), 29, Color.WHITE, 60, HORIZONTAL_ALIGNMENT_CENTER, 7)
			_str(b, Vector2(88, 37), Profile.nickname, 23, fg, r.size.x - 104)
			_flat(b, Rect2(88, 50, r.size.x - 108, 16), Color(fg, 0.18), 8, RIM, 0, 0)
			if into > 0.03:
				_flat(b, Rect2(88, 50, (r.size.x - 108) * into, 16), Color("4fbf5c"), 8, RIM, 0, 0)


func _paint_tasks(b: Button) -> void:
	var r := Rect2(Vector2.ZERO, b.size)
	var fg := Color.WHITE
	var fill := Color("ffb01f")
	match Art.style:
		"comic":
			b.draw_rect(Rect2(Vector2(7, 8), r.size), Art.ink)
			b.draw_rect(r, Color.WHITE if not b.hot else Color("fff3a8"))
			b.draw_rect(r, Art.ink, false, 5.0)
			fg = Art.ink
			fill = Color("ff3b30")
		"table":
			_flat(b, r, Color("f7ecd2") if not b.hot else Color("fffaf0"), 2, Color("d8c79f"), 1, 5)
			fg = Color("3a1d0e")
			fill = Color("c9402e")
		_:
			_flat(b, r, CREAM if _light() else Color(0.07, 0.09, 0.13, 0.92), 18, RIM if _light() else Color(1, 1, 1, 0.2), 4 if _light() else 2)
			fg = RIM if _light() else Color.WHITE
	_str(b, Vector2(18, 32), tr("Задания дня"), 21, fg, r.size.x - 36)
	var step := (r.size.y - 46.0) / 3.0
	for i in mini(3, Profile.quests.size()):
		var q: Dictionary = Profile.quests[i]
		var d: Array = game.progress._quest_def(q["id"])
		if d.is_empty():
			continue
		var y := 46.0 + i * step
		var done: bool = q["done"]
		var count := tr("готово") if done else "%d/%d" % [int(q["progress"]), int(d[3])]
		var f := ThemeDB.fallback_font
		var s: String = game.progress.quest_text(q)
		var wide := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x > r.size.x - 36   # длинное — в две строки помельче
		b.draw_multiline_string(f, Vector2(18, y + (12 if wide else 18)), s, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 34, 13 if wide else 15, 2, Color(fg, 0.65 if done else 1.0))
		var bar := Rect2(18, y + step - 21, r.size.x - 104, 9)
		b.draw_rect(bar, Color(fg, 0.18))
		b.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(float(q["progress"]) / float(d[3]), 0.0, 1.0), bar.size.y)), Color("39a85a") if done else fill)
		_str(b, Vector2(r.size.x - 80, y + step - 11), count, 14, fg, 64, HORIZONTAL_ALIGNMENT_RIGHT)
