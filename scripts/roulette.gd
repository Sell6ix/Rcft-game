extends Control
## Рулетка режимов: лента карточек проезжает мимо указателя и останавливается на том режиме, который
## уже выбрал хост. Здесь только показ: результат, время и кнопки — в tournament.gd.
## Лента строится из зерна, поэтому у всех на экране едут одни и те же карточки.

const UiTheme := preload("res://scripts/ui_theme.gd")
const ModeCardScript := preload("res://scripts/mode_card.gd")
const C := preload("res://scripts/controls.gd")

const SPIN := 4.6                # лента едет, с
const SETTLE := 0.35             # доезжает до середины карточки, с
const SHOW := 7.0                # выпавший режим и как в него играть, с
const TOTAL := SPIN + SETTLE + SHOW
const CARD := Vector2(200, 290)
const STEP := 224.0              # расстояние между карточками
const FIRST := 4                 # с какой карточки начинаем…
const STOP := 34                 # …и на какой останавливаемся
const EASE := 3.2
const TICK_GAP := 0.055          # чаще щелчки сливаются
const REEL_H := 350.0
const GOLD := Color(1, 0.78, 0.25)

## Как играть, одной строкой. Ключ — номер режима в main.MENU_MODES.
const HOW := {
	0: "Останьтесь последним — раунд ваш. Остальные возьмут по карточке.",
	1: "Собирайте энергию, растите и уничтожайте врагов. Победит тот, у кого больше очков.",
	4: "Двое на двое: уничтожьте обоих соперников. Напарника ранить нельзя.",
	5: "Стреляйте по фигурам за опыт и прокачивайте танк. Победит тот, у кого больше опыта.",
	6: "Постройте базу, украдите чужой флаг и довезите его до своей.",
	7: "Проезжайте чекпоинты по порядку и применяйте предметы из капсул. Стрельбы нет.",
	8: "Толкайте мяч корпусом и выстрелами в чужие ворота.",
	9: "Стойте в круге в центре карты. Очки идут, пока вы там один.",
	10: "Тяните мышью от танка: направление и сила. Помните про ветер.",
}

var game: Node
var key: Array = []              # какая рулетка показана: [метка турнира, номер матча]
var elapsed := 0.0
var _cards: Array = []
var _off := 0.0                  # на сколько лента промахнулась мимо середины, прежде чем доехать
var _last := -1
var _tick_at := -1.0
var _landed := false
var _head: Label
var _score: Label
var _reel: Control
var _strip: Control
var _front: Control              # указатель и конфетти поверх карточек
var _name: Label
var _how: Label
var _info: Label
var _bits: Array = []            # конфетти: [место, скорость, цвет, поворот]


func setup(p_game: Node) -> void:
	game = p_game
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head = _line(34, 40)
	_score = _line(17, 90)
	_score.modulate = Color(1, 1, 1, 0.7)
	_reel = Control.new()
	_reel.clip_contents = true
	_reel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_reel.offset_top = 122
	_reel.offset_bottom = 122 + REEL_H
	add_child(_reel)
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reel.add_child(_strip)
	_front = Control.new()
	_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.draw.connect(_draw_front)
	add_child(_front)
	_name = _line(36, 484)
	_name.add_theme_color_override("font_color", UiTheme.ACCENT)
	_how = _line(21, 534)
	_info = _line(17, 568)
	_info.modulate = Color(1, 1, 1, 0.75)


func _line(fs: int, y: float) -> Label:
	var l: Label = game._make_label(fs)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	l.offset_left = 20
	l.offset_right = -20
	l.offset_top = y
	add_child(l)
	return l


## Лента из n режимов, на месте stop — win. Одинаковые не стоят рядом (а если режимов хватает, то и через один).
static func strip(modes: Array, win: int, n: int, stop: int, p_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	var out: Array = []
	out.resize(n)
	out[stop] = win
	for dir in [-1, 1]:
		var i: int = stop + dir
		while i >= 0 and i < n:
			var near: Array = [out[i - dir]]
			if modes.size() > 3 and absi(i - stop) > 1:
				near.append(out[i - 2 * dir])
			var pool: Array = modes.filter(func(m): return not near.has(m))
			out[i] = pool[rng.randi_range(0, pool.size() - 1)] if not pool.is_empty() else win
			i += dir
	return out


## Новая лента. info — строка под подсказкой (длина матча, составы), score — очки перед матчем.
func start(p_key: Array, modes: Array, win: int, head: String, score: String, info: String) -> void:
	key = p_key
	elapsed = 0.0
	_last = -1
	_tick_at = -1.0
	_landed = false
	_bits.clear()
	_head.text = head
	_score.text = score
	for c in _cards:
		c.queue_free()
	_cards.clear()
	var sd := hash(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	_off = rng.randf_range(0.22, 0.42) * (1.0 if rng.randf() < 0.5 else -1.0)
	var list := strip(modes, win, STOP + 5, STOP, sd)
	for i in list.size():
		var m: Array = game.MENU_MODES[list[i]]
		var c: Button = ModeCardScript.new()
		c.setup(m[0], m[1], m[2], m[3], "", 1.0)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.set_meta("pad_skip", true)
		c.position = Vector2(i * STEP - CARD.x / 2.0, (REEL_H - CARD.y) / 2.0)
		_strip.add_child(c)
		_cards.append(c)
	_name.text = tr(game.MENU_MODES[win][0])
	_how.text = C.kt(HOW[win])
	_info.text = info
	set_time(0.0)


## Какая карточка (дробное число) под указателем в момент t.
func _at(t: float) -> float:
	if t >= SPIN:
		var s := clampf((t - SPIN) / SETTLE, 0.0, 1.0)
		return STOP + _off * (1.0 - s) * (1.0 - s)
	return lerpf(FIRST, STOP + _off, 1.0 - pow(1.0 - t / SPIN, EASE))


func landed() -> bool:
	return elapsed >= SPIN + SETTLE


func set_time(t: float) -> void:
	var dt := maxf(0.0, t - elapsed)
	elapsed = t
	var p := _at(t)
	_strip.position.x = _reel.size.x / 2.0 - p * STEP
	var now := roundi(p)
	if now != _last:
		if _last != -1 and t - _tick_at >= TICK_GAP and t < SPIN:
			_tick_at = t
			Sfx.play("reel_tick", null, -4.0)
		_last = now
	var done := landed()
	var show_t := clampf((t - SPIN - SETTLE) / 0.25, 0.0, 1.0)
	for i in _cards.size():
		var c: Button = _cards[i]
		c.visible = absf(i - p) * STEP < _reel.size.x / 2.0 + CARD.x
		if not c.visible:
			continue
		if i == STOP and done:
			c.scale = Vector2.ONE * (1.0 + 0.1 * show_t)
			c.modulate = Color.WHITE
		else:
			var near := clampf(1.0 - absf(i - p), 0.0, 1.0)
			c.scale = Vector2.ONE * (0.92 + 0.08 * near)
			c.modulate = Color(1, 1, 1, lerpf(lerpf(0.55, 1.0, near), 0.22, show_t))
	for l in [_name, _how, _info]:
		l.visible = done
		l.self_modulate.a = show_t
	if done and not _landed:
		_landed = true
		_cards[STOP].selected = true
		_cards[STOP].z_index = 1
		_cards[STOP].queue_redraw()
		if t < SPIN + SETTLE + 1.0:   # вернувшийся в матч попадает сразу на готовое
			Sfx.play("reel_win", null, 2.0)
			_burst()
	_move_bits(dt)
	_front.queue_redraw()


func _burst() -> void:
	if Profile.fx_low:
		return
	var from := Vector2(size.x / 2.0, _reel.position.y + REEL_H / 2.0)
	for i in 70:
		var a := randf_range(-PI, 0.0)
		_bits.append([from + Vector2(randf_range(-90, 90), randf_range(-120, 60)), Vector2.from_angle(a) * randf_range(180, 620),
			[GOLD, Color("5ad1ff"), Color("ff6b6b"), Color("7ee081"), Color("c9a0ff")][i % 5], randf() * TAU])


func _move_bits(dt: float) -> void:
	for b in _bits:
		b[1].y += 900.0 * dt
		b[1].x *= 1.0 - minf(1.0, 0.9 * dt)
		b[0] += b[1] * dt
		b[3] += dt * 7.0
	_bits = _bits.filter(func(b): return b[0].y < size.y + 20.0)


func _draw_front() -> void:
	var x := size.x / 2.0
	var top := _reel.position.y
	var bottom := top + REEL_H
	_front.draw_line(Vector2(0, top), Vector2(size.x, top), Color(1, 1, 1, 0.14), 2.0)
	_front.draw_line(Vector2(0, bottom), Vector2(size.x, bottom), Color(1, 1, 1, 0.14), 2.0)
	# указатель чуть вздрагивает, когда мимо проходит край карточки
	var p := _at(elapsed)
	var kick := 0.0 if elapsed >= SPIN else clampf(1.0 - absf(absf(p - roundf(p)) - 0.5) * 6.0, 0.0, 1.0) * 7.0
	for s in [[top - 6.0, 1.0], [bottom + 6.0, -1.0]]:
		var tip := Vector2(x - kick, s[0] + 26.0 * s[1])
		_front.draw_colored_polygon(PackedVector2Array([Vector2(x - 19, s[0]), Vector2(x + 19, s[0]), tip]), GOLD)
		_front.draw_polyline(PackedVector2Array([Vector2(x - 19, s[0]), Vector2(x + 19, s[0]), tip, Vector2(x - 19, s[0])]), Color("1c1814"), 3.0, true)
	for b in _bits:
		_front.draw_set_transform(b[0], b[3], Vector2(1.0, absf(cos(b[3] * 1.7)) * 0.8 + 0.2))
		_front.draw_rect(Rect2(-6, -4, 12, 8), b[2])
	_front.draw_set_transform(Vector2.ZERO)
