extends Control
## Таблица матча: держать Tab (Y на геймпаде) — все игроки, счёт режима и карточки каждого.
## Игра не останавливается, мышь и кнопки таблица не перехватывает.
##
## На той же кнопке — выбор накопленных карточек («Арена», «Оборона»): короткое нажатие открывает его,
## удержание показывает таблицу. Когда выбирать нечего, таблица появляется сразу.
##
## Уничтожения, гибели и урон приходят от хоста (recap.rpc_live), остальное игра и так знает.

const UiTheme := preload("res://scripts/ui_theme.gd")
const HOLD := 0.2                 # дольше — это удержание, а не нажатие, с
const REFRESH := 0.2
const MARGIN := 20.0
const PAD := 18.0
const ROW := 30.0                 # строка без карточек или с одной строкой карточек
const HEAD := 24.0
const TEAM := 28.0
const GAP := 12.0                 # между колонками
const MUTED := Color(0.65, 0.7, 0.78)
const ACCENT := Color(1.0, 0.78, 0.3)
## Как показывать карточки: [сторона значка, писать ли название]. Берём первый вид, при котором всё влезает.
const CHIPS := [[22.0, true], [24.0, false], [18.0, false]]

var game: Node
var pinned := false               # отладка (--score-open): таблица открыта всегда
var _down := false
var _down_at := 0
var _acc := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


# ---------- Кнопка ----------

func allowed() -> bool:
	return not game.pause_open and not game.players.is_empty() and not game.phase in [game.Phase.MENU, game.Phase.WAITING] \
		and not game.recap_panel.visible and not game.tour.showing() and not (game.settings_panel != null and game.settings_panel.visible)


## Нажали кнопку таблицы. true — нажатие наше.
func press() -> bool:
	if not allowed():
		return false
	_down = true
	_down_at = Time.get_ticks_msec()
	if not _can_pick():
		_open()
	return true


## Есть ли что выбирать (или что закрыть) коротким нажатием.
func _can_pick() -> bool:
	return game.mode == "arena" and game.phase == game.Phase.FIGHT and not game.arena.my_offers.is_empty()


func _open() -> void:
	visible = true
	_acc = 0.0
	move_to_front()
	queue_redraw()


func _process(delta: float) -> void:
	if pinned:
		if allowed() and not visible:
			_open()
	elif _down:
		if not allowed():
			_down = false
		elif not Input.is_action_pressed("cards"):   # отпустили; фокус окна потерян — тоже сюда
			_down = false
			if not visible and _can_pick():
				game.arena_tab_open = not game.arena_tab_open
		elif not visible and Time.get_ticks_msec() - _down_at >= HOLD * 1000.0:
			_open()
	if visible and not (_down or pinned) or not allowed():
		visible = false
	if visible:
		_acc += delta / maxf(0.01, Engine.time_scale)
		if _acc >= REFRESH:
			_acc = 0.0
			queue_redraw()


# ---------- Данные ----------

func _sub() -> String:
	return str(game.arena.submode) if game.mode == "arena" else ""


## Танки сгруппированы по командам (иначе — общий список).
func grouped() -> bool:
	return game.two_teams() or game.football.on


## Колонки между именем и карточками: [ключ, заголовок, ширина].
func columns() -> Array:
	var out: Array = []
	var a: Node = game.arena
	match _sub():
		"":
			if game.race.on:
				out.append(["lap", "Круг", 60.0])
			elif game.football.on:
				out.append(["obj", "Голы", 60.0])
			if game.hill.on and not grouped():
				out.append(["hill", "Очки", 60.0])
			if not grouped():
				out.append(["wins", "Победы", 76.0])
		"ffa":
			if a.rounds_mode:
				out.append(["wins", "Победы", 76.0])
			if a.lives_per_round > 0:
				out.append(["lives", "Жизни", 64.0])
			out.append(["level", "Уровень", 80.0])
			out.append(["score", "Очки", 60.0])
		"poly":
			out.append(["level", "Уровень", 80.0])
			out.append(["score", "Опыт", 70.0])
		"trek": out.append(["parts", "Запчасти", 90.0])
		"siege":
			if not grouped():
				out.append(["wins", "Победы", 76.0])
			out.append(["obj", "Флаги", 66.0])
			out.append(["coins", "Монеты", 76.0])
	if not game.race.on:
		out.append_array([["kills", "Уничтожил", 96.0], ["deaths", "Погиб", 64.0], ["dmg", "Урон", 64.0]])
	if game.tour.on:
		out.append(["tour", "Рулетка" if game.tour.roul else "Турнир", 72.0])
	if Net.is_online():
		out.append(["ping", "Пинг", 58.0])
	return out


func value(id: int, key: String) -> String:
	var a: Node = game.arena
	var team := int(game.teams.get(id, -1))
	match key:
		"kills": return str(int(game.recap.kills.get(id, 0)))
		"deaths": return str(int(game.recap.deaths.get(id, 0)))
		"dmg": return str(int(round(float(game.recap.dmg.get(id, 0.0)))))
		"obj": return str(int(game.recap.obj.get(id, 0)))
		"wins": return str(_wins(id))
		"hill": return str(game.hill.pts(team))
		"lap": return "%d/%d" % [mini(int(game.race.lap.get(id, 0)) + 1, game.race.laps), game.race.laps]
		"lives": return str(maxi(0, int(a.lives.get(id, 0))))
		"level": return str(int(a.level.get(id, 1)))
		"score": return str(int(a.score.get(id, 0)))
		"parts": return str(int(a.trek.parts.get(id, 0)))
		"coins": return str(int(a.siege.coins.get(id, 0)))
		"tour": return str(int(game.tour.points[id])) if game.tour.points.has(id) else "—"   # помощник без очков
		"ping":
			if game.ai_driven(id):
				return "—"
			return tr("хост") if id == 1 else str(int(float(Net.rtt.get(id, 0.0)) * 1000.0))
	return ""


func _wins(id: int) -> int:
	if _sub() == "siege":
		var t := int(game.teams.get(id, -1))
		return int(game.arena.siege.team_wins[t]) if t >= 0 and t < game.arena.siege.team_wins.size() else 0
	return game.recap._wins_of(id)


## Игроки и боты матча по местам (без построек, врагов волн и Стража).
func order() -> Array:
	var ids: Array = game.recap.ids.duplicate()
	if game.race.on:
		var st: Array = game.race.standing()
		return st + ids.filter(func(i): return not st.has(i))
	var key := func(id: int) -> float:
		var k := float(game.recap.kills.get(id, 0)) * 1e5 + float(game.recap.dmg.get(id, 0.0))
		match _sub():
			"ffa", "poly": return (_wins(id) if _sub() == "ffa" else 0) * 1e12 + float(game.arena.score.get(id, 0)) * 1e7 + k * 0.001
			"coop", "trek": return k
			"siege": return (0 if grouped() else _wins(id)) * 1e12 + float(game.recap.obj.get(id, 0)) * 1e9 + k
		var own := float(game.recap.obj.get(id, 0)) if grouped() else float(_wins(id)) * 1000.0
		if game.hill.on and not grouped():
			own += float(game.hill.pts(int(game.teams.get(id, -1))))
		return own * 1e9 + k
	var val := {}
	for id in ids:
		val[id] = key.call(id)
	ids.sort_custom(func(x, y): return val[x] > val[y] if val[x] != val[y] else int(x) > int(y))
	return ids


## [команда, игроки]; без команд — одна группа -1.
func groups() -> Array:
	var ids := order()
	if not grouped():
		return [[-1, ids]]
	var tids: Array = []
	for id in ids:
		var t := int(game.teams.get(id, -1))
		if not tids.has(t):
			tids.append(t)
	tids.sort()
	return tids.map(func(t): return [t, ids.filter(func(i): return int(game.teams.get(i, -1)) == t)])


## Название команды и её счёт.
func team_text(t: int) -> String:
	var n: String = tr("Оранжевые") if t == 0 else tr("Синие")
	if t == int(game.teams.get(multiplayer.get_unique_id(), -1)):
		n += " · " + tr("ваша команда")
	match _sub():
		"poly": return tr("%s — опыт: %d") % [n, game.arena.poly.team_totals()[t]]
		"siege": return tr("%s — побед: %d") % [n, game.arena.siege.team_wins[t]]
	if game.football.on:
		return tr("%s — голов: %d") % [n, int(game.wins.get(t, 0))]
	if game.hill.on:
		return tr("%s — побед: %d, очков: %d") % [n, int(game.wins.get(t, 0)), game.hill.pts(t)]
	return tr("%s — побед: %d") % [n, int(game.wins.get(t, 0))]


## Правый верхний угол: до чего играем.
func goal_text() -> String:
	var g := _goal()
	if not game.tour.on:
		return g
	return game.tour.title() + ": " + game.tour.match_text(game.tour.idx + 1) + (" · " + g if g != "" else "")


func _goal() -> String:
	var a: Node = game.arena
	match _sub():
		"":
			if game.football.on:
				return tr("до %d голов") % game.wins_to_win() if game.wins_to_win() > 0 else tr("без конца")
			return tr("Раунд %d") % game.round_num + _wins_goal(game.wins_to_win())
		"coop":
			var waves: int = game.rules.lim("waves", 0)
			return tr("Волна %d") % maxi(1, a.wave) + (tr(" из %d") % waves if waves > 0 else "")
		"trek": return tr("Акт %d") % a.trek.act + (tr(" из %d") % a.trek.acts if a.trek.acts > 0 else "")
		"siege": return tr("Раунд %d") % a.siege.round_no + _wins_goal(a.siege.wins_needed())
		"ffa":
			if a.rounds_mode:
				var n: int = game.rules.lim("wins", 0)
				return tr("Раунд %d") % a.round_no + (_wins_goal(n) if n > 0 else "")
	return tr("без конца") if a.endless else ""


## « · до 5 побед»; 0 — предела нет.
func _wins_goal(n: int) -> String:
	return tr(" · до %d побед") % n if n > 0 else " · " + tr("без конца")


## Карточки игрока без повторов: [[id, сколько], …].
func cards_of(id: int) -> Array:
	var src: Array = game.arena.poly.classes.get(id, []) if _sub() == "poly" else game.cards_taken.get(id, [])
	var n := {}
	for c in src:
		n[str(c)] = int(n.get(str(c), 0)) + 1
	return n.keys().map(func(c): return [c, n[c]])


# ---------- Рисование ----------

func _font() -> Font:
	return get_theme_default_font()


## Высота строки текста, прижатой к середине отрезка [y, y + h].
func _base(y: float, h: float, fs: int) -> float:
	return y + (h + _font().get_ascent(fs) - _font().get_descent(fs)) * 0.5


func _text(p: Vector2, s: String, fs: int, col: Color, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(_font(), p, s, al, w, fs, col)


func _width(s: String, fs: int) -> float:
	return _font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Имя, обрезанное с многоточием под ширину.
func _clip(s: String, w: float, fs: int) -> String:
	if _width(s, fs) <= w:
		return s
	while s.length() > 1 and _width(s + "…", fs) > w:
		s = s.left(-1)
	return s.strip_edges() + "…"


func _chip_text(c: Array, named: bool) -> String:
	var mult := "×%d" % c[1] if c[1] > 1 else ""
	return (tr(str(Cards.get_card(c[0]).get("name", c[0]))) + (" " + mult if mult != "" else "")) if named else mult


## Раскладка карточек по строкам: [[карточка, x, строка], …], число строк и ширина.
func _flow(cards: Array, w: float, chip: Array) -> Array:
	var x := 0.0
	var line := 0
	var wide := 0.0
	var out: Array = []
	for c in cards:
		var s := _chip_text(c, chip[1])
		var cw: float = chip[0] + (4.0 + _width(s, 13) if s != "" else 0.0)
		if x > 0.0 and x + cw > w:
			x = 0.0
			line += 1
		out.append([c, x, line])
		wide = maxf(wide, x + cw)
		x += cw + (12.0 if chip[1] else 6.0)
	return [out, line + 1, wide]


func _row_h(cards: Array, w: float, chip: Array) -> float:
	return maxf(ROW, _flow(cards, w, chip)[1] * (chip[0] + 3.0) + 7.0)


func _draw() -> void:
	var gs := groups()
	var cols := columns()
	var w := minf(1240.0, size.x - MARGIN * 2.0)
	var name_w := 190.0
	var cards_x := PAD + 34.0 + name_w + GAP
	for c in cols:
		cards_x += float(c[2]) + GAP
	var cards_w := w - cards_x - PAD
	# подбираем вид карточек, чтобы таблица поместилась по высоте
	var avail := size.y - MARGIN * 2.0
	var chip: Array = CHIPS[0]
	var h := 0.0
	for v in CHIPS:
		chip = v
		h = PAD + 34.0 + HEAD + PAD
		for g in gs:
			if g[0] >= 0:
				h += TEAM
			for id in g[1]:
				h += _row_h(cards_of(id), cards_w, chip)
		if _foot() != "":
			h += 26.0
		if h <= avail:
			break
	# мало карточек — таблица уже и меньше закрывает поле
	var used := 0.0
	for g in gs:
		for id in g[1]:
			used = maxf(used, _flow(cards_of(id), cards_w, chip)[2])
	w = maxf(cards_x + maxf(used, 120.0) + PAD + 8.0, minf(w, 760.0)) if used < cards_w - 8.0 else w
	var at := Vector2((size.x - w) * 0.5, maxf(MARGIN, (size.y - h) * 0.5)).round()
	var sb := UiTheme.box(Color(0.05, 0.065, 0.095, 0.94), Color(1, 1, 1, 0.16), 14, 1)
	draw_style_box(sb, Rect2(at, Vector2(w, minf(h, avail))))
	var y := at.y + PAD
	_text(Vector2(at.x + PAD, _base(y, 28, 22)), tr(game.recap._mode_name()), 22, Color.WHITE)
	_text(Vector2(at.x + PAD, _base(y, 28, 16)), goal_text(), 16, MUTED, w - PAD * 2.0, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 34.0
	# заголовки
	var x := at.x + PAD + 34.0
	_text(Vector2(x, _base(y, HEAD, 13)), tr("Игрок"), 13, MUTED)
	x += name_w + GAP
	for c in cols:
		_text(Vector2(x, _base(y, HEAD, 13)), tr(c[1]), 13, MUTED, c[2], HORIZONTAL_ALIGNMENT_RIGHT)
		x += float(c[2]) + GAP
	_text(Vector2(at.x + cards_x + 8.0, _base(y, HEAD, 13)), tr("Классы") if _sub() == "poly" else tr("Карточки"), 13, MUTED)
	y += HEAD
	var me := multiplayer.get_unique_id()
	for g in gs:
		if g[0] >= 0:
			var tc: Color = game.team_color(g[1][0]) if not g[1].is_empty() else Color.WHITE
			draw_rect(Rect2(at.x + 1, y, w - 2, TEAM), Color(tc, 0.16))
			_text(Vector2(at.x + PAD, _base(y, TEAM, 16)), team_text(g[0]), 16, tc)
			y += TEAM
		var place := 0
		for id in g[1]:
			place += 1
			var cards := cards_of(id)
			var rh := _row_h(cards, cards_w, chip)
			if y + rh > at.y + avail:
				return   # столько не бывает, но за край не рисуем
			_draw_row(id, place, Rect2(at.x, y, w, rh), cols, name_w, cards_x, cards_w, cards, chip, id == me)
			y += rh
	if _foot() != "":
		_text(Vector2(at.x + PAD, _base(y + 8.0, 22, 14)), _foot(), 14, ACCENT)


## Если карточки ждут выбора — напоминаем, что та же кнопка их открывает.
func _foot() -> String:
	return game.ControlsScript.kt("Карточек ждёт выбора: %d — нажмите Tab коротко") % game.arena.my_offers.size() if _can_pick() else ""


func _draw_row(id: int, place: int, r: Rect2, cols: Array, name_w: float, cards_x: float, cards_w: float, cards: Array, chip: Array, mine: bool) -> void:
	if mine:
		draw_rect(Rect2(r.position + Vector2(1, 0), r.size - Vector2(2, 0)), Color(ACCENT, 0.13))
	draw_line(r.position + Vector2(PAD, 0), r.position + Vector2(r.size.x - PAD, 0), Color(1, 1, 1, 0.07))
	var t: Node2D = game.tanks.get(id)
	var dead: bool = t == null or t.dead
	var k := 0.5 if dead else 1.0          # уничтоженные — приглушённо
	var txt := Color(ACCENT if mine else Color.WHITE, k)
	var x := r.position.x + PAD
	var y := r.position.y
	_text(Vector2(x, _base(y, ROW, 14)), str(place), 14, MUTED, 14.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var c := Vector2(x + 25.0, y + ROW * 0.5)
	var col: Color = game.team_color(id)
	if dead:
		for s in [Vector2(5, 5), Vector2(5, -5)]:
			draw_line(c - s, c + s, Color(col, 0.8), 2.0, true)
	else:
		draw_circle(c, 6.0, col)
	x += 34.0
	var nm := str(game.names.get(id, tr("Бот") if game.is_bot(id) else tr("Игрок")))
	_text(Vector2(x, _base(y, ROW, 17)), _clip(nm, name_w, 17), 17, txt)
	x += name_w + GAP
	for cl in cols:
		var vc := txt
		if cl[0] == "ping" and not game.ai_driven(id) and id != 1:
			vc = game.diag._bad(float(Net.rtt.get(id, 0.0)) * 1000.0, 120, 200)
		_text(Vector2(x, _base(y, ROW, 16)), value(id, cl[0]), 16, vc, cl[2], HORIZONTAL_ALIGNMENT_RIGHT)
		x += float(cl[2]) + GAP
	x = r.position.x + cards_x + 8.0
	if cards.is_empty():
		_text(Vector2(x, _base(y, ROW, 14)), "—", 14, MUTED)
		return
	var side: float = chip[0]
	for e in _flow(cards, cards_w, chip)[0]:
		var card: Dictionary = Cards.get_card(e[0][0])
		var cc: Color = card.get("color", Color.WHITE)
		var box := Rect2(x + e[1], y + 4.0 + e[2] * (side + 3.0), side, side)
		var ic: Texture2D = Art.icon(e[0][0]) if Art.enabled() else null
		if ic:
			draw_texture_rect(ic, box, false, cc)
		else:
			draw_rect(box.grow(-3), cc)
		_text(Vector2(box.end.x + 4.0, _base(box.position.y, side, 13)), _chip_text(e[0], chip[1]), 13, cc if chip[1] else Color.WHITE)
