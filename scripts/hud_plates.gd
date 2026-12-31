extends Control
## Плашки под боевыми надписями в стиле «Сочная»: счёт дуэли двумя цветными половинами, остальное — тёмные таблички.
## Лежит в HUD самым нижним слоем и только рисует; текст остаётся в обычных надписях.

const EVERY := 0.1

var game: Node
var _wait := 0.0
var _drawn := []        # что нарисовано сейчас: без перемен не перерисовываем
var _box := StyleBoxFlat.new()
var _half := StyleBoxFlat.new()
var _wood: StyleBox = preload("res://scripts/skin_box.gd").new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Art.style_changed.connect(_restyle)
	_restyle()


func _restyle() -> void:
	var comic := Art.style == "comic"
	_box.bg_color = Color(Art.ink, 0.66)
	_box.set_corner_radius_all(0 if comic else 8 if Art.style == "table" else 12)
	_half.border_color = Art.ink
	_half.set_border_width_all(4 if comic else 3)
	_drawn = []


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		var duel := duel_score()
		game.score_label.self_modulate.a = 0.0 if duel else 1.0
		var now := [Art.style, duel, size]
		if duel:
			now += [game.wins.duplicate(), game.wins_to_win(), game.fights.duplicate(), game.fights_to_win()]
			for t in 2:
				var ids: Array = game.team_members(t)
				now += [game._team_name(t), game.tanks[ids[0]].color if not ids.is_empty() and game.tanks.has(ids[0]) else null]
		for l in [game.score_label, game.board_label, game.level_label, game.cards_left, game.cards_right]:
			now += [l.is_visible_in_tree(), l.text, l.position, l.size, l.get_line_count()]
		if now != _drawn:
			_drawn = now
			queue_redraw()


## Обычный бой двух сторон: там вместо строки рисуем табло.
func duel_score() -> bool:
	return Art.pop and game.mode == "duel" and game.players.size() >= 2 and not game.is_ffa() \
		and not game.race.on and not game.cannon.on and not game.hill.on and not game.football.on and game.score_label.text != ""


func _draw() -> void:
	if not Art.pop:
		return
	if duel_score():
		_draw_score()
	for l in [game.score_label, game.board_label, game.level_label, game.cards_left, game.cards_right]:
		if l.is_visible_in_tree() and l.text.strip_edges() != "" and l.self_modulate.a > 0.0:
			_plate(l)


func _plate(l: Label) -> void:
	var f := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	var s := f.get_multiline_string_size(l.text.strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	s.y = float(l.get_line_count() * l.get_line_height() + (l.get_line_count() - 1) * l.get_theme_constant("line_spacing"))
	var x := l.position.x
	match l.horizontal_alignment:
		HORIZONTAL_ALIGNMENT_CENTER: x += (l.size.x - s.x) / 2.0
		HORIZONTAL_ALIGNMENT_RIGHT: x += l.size.x - s.x
	var y := l.position.y
	if l.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		y += l.size.y - s.y
	draw_style_box(_box, Rect2(x, y, s.x, s.y).grow_individual(14, 4, 14, 5))


func _draw_score() -> void:
	var f := ThemeDB.fallback_font
	var c := Vector2(size.x / 2.0, 0.0)
	for t in 2:
		var side := -1.0 if t == 0 else 1.0
		var ids: Array = game.team_members(t)
		var col: Color = game.tanks[ids[0]].color if not ids.is_empty() and game.tanks.has(ids[0]) else game.PLAYER_COLORS[t]
		var title: String = game._team_name(t)
		var name_w := clampf(f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x, 60.0, 190.0)
		var w := name_w + 74.0
		var r := Rect2(c.x if t == 1 else c.x - w, -8.0, w, 46.0)
		if Art.style == "comic":   # косые плашки с тенью тушью
			var lean := Vector2(12, 0)
			var pts := PackedVector2Array([r.position + lean * float(1 - t), Vector2(r.end.x, r.position.y) + lean * float(t), r.end, Vector2(r.position.x, r.end.y)])
			if t == 0:
				pts = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x + 12, r.end.y)])
			else:
				pts = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x - 12, r.end.y), Vector2(r.position.x, r.end.y)])
			draw_colored_polygon(Transform2D(0.0, Vector2(5, 6)) * pts, Art.ink)
			draw_colored_polygon(pts, col)
			pts.append(pts[0])
			draw_polyline(pts, Art.ink, 4.0, true)
		elif Art.style == "table":
			_wood.bg = col
			draw_style_box(_wood, r)
		else:
			_half.bg_color = col.lerp(Color("3a2a5c"), 0.1)
			_half.corner_radius_bottom_left = 14 if t == 0 else 0
			_half.corner_radius_bottom_right = 14 if t == 1 else 0
			draw_style_box(_half, r)
			draw_rect(Rect2(r.position.x + 4, 0, r.size.x - 8, 12), Color(1, 1, 1, 0.16))
		var nx := c.x + side * 27.0
		_text(f, Vector2(nx - 25, 28), str(int(game.wins[t])), 50, 29, HORIZONTAL_ALIGNMENT_CENTER)
		var need: int = game.fights_to_win()
		if need > 1:   # бои, выигранные в этом раунде: полный ряд — раунд взят
			for i in need:
				var p := Vector2(nx + (i - (need - 1) / 2.0) * 15.0, 44.0)
				draw_circle(p, 7.0, Art.ink)
				draw_circle(p, 5.0, Color("ffd84a") if i < int(game.fights.get(t, 0)) else Color(1, 1, 1, 0.25))
		_text(f, Vector2(c.x + 56.0, 24) if t == 1 else Vector2(c.x - 56.0 - name_w, 24), title, name_w, 17, HORIZONTAL_ALIGNMENT_LEFT if t == 1 else HORIZONTAL_ALIGNMENT_RIGHT)
	var goal: int = game.wins_to_win()
	if goal > 0:
		_text(f, Vector2(c.x - 100, 68 if game.fights_to_win() > 1 else 55), tr("до %d побед") % goal, 200, 13, HORIZONTAL_ALIGNMENT_CENTER)


func _text(f: Font, p: Vector2, s: String, w: float, fs: int, al: HorizontalAlignment) -> void:
	draw_string_outline(f, p, s, al, w, fs, 7, Art.ink)
	draw_string(f, p, s, al, w, fs, Color.WHITE)
