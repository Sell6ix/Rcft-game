extends Node
## Турнир: несколько разных режимов подряд с общим счётом. Хост выбирает режимы и число матчей,
## после каждого матча участники получают очки по местам, между матчами — таблица и что дальше.
##
## Состав один на весь турнир: люди и боты до cfg.fill участников. Командные режимы всегда 2 на 2:
## если участников меньше четырёх, пустые места занимают боты-помощники, они очков не получают.
## Очки: 2 за каждого обойдённого соперника и 1 за каждого, с кем поделил место (напарник тоже
## «поделил»). Поэтому любой режим раздаёт одинаковую сумму, и командный матч не весит больше личного.
##
## «Рулетка» (roul) — тот же турнир, но режим каждого матча выпадает прямо перед ним: перерыв с таблицей
## сменяется состоянием "spin", где у всех крутится лента (roulette.gd). Режим выбирает хост, в plan он попадает
## в момент вращения. Матчей — сколько задано или без конца (count = 0).
##
## Всё состояние — один словарь pack(); хост рассылает его целиком, вернувшийся в матч получает его же.

const UiTheme := preload("res://scripts/ui_theme.gd")
const UiFit := preload("res://scripts/ui_fit.gd")
const ModeCardScript := preload("res://scripts/mode_card.gd")
const RouletteScript := preload("res://scripts/roulette.gd")

## Номера режимов в main.MENU_MODES. «Оборона» и «Поход» общие на всех, «Дуэль» вдвоём — то же, что «Раунды».
const FFA := 0
const ARENA := 1
const TEAMS := 4
const POLY := 5
const SIEGE := 6
const RACE := 7
const FOOTBALL := 8
const HILL := 9
const CANNON := 10
const TEAM_MODES := [TEAMS, SIEGE, FOOTBALL]
## режим -> пределы матча [короткий, обычный] в виде rules.forced_limits (time — минуты)
const LIMITS := {
	FFA: [{"wins": 3}, {"wins": 5}],
	ARENA: [{"time": 3}, {"time": 5}],
	TEAMS: [{"wins": 3}, {"wins": 5}],
	POLY: [{"time": 4}, {"time": 10}],
	SIEGE: [{"wins": 1}, {"wins": 3}],
	RACE: [{"wins": 2}, {"wins": 3}],
	FOOTBALL: [{"wins": 3}, {"wins": 5}],
	HILL: [{"wins": 2}, {"wins": 3}],
	CANNON: [{"wins": 1}, {"wins": 2}],
}
const COUNTS := [3, 5, 7, 10]
const ROUL_COUNTS := [0, 3, 5, 7, 10]   # 0 — без конца
const FILLS := [4, 3, 0]          # до скольких участников добирают боты; 0 — без ботов
const MIN_MODES := 2
const MIN_COUNT := 3              # с такого числа матчей турнир засчитывается в задания
const MAX_IDS := 4
const HELPER_ID := 10             # боты-помощники: BOT_ID + 10, + 11
const PAUSE := 20.0               # перерыв между матчами, с
const ROUL_PAUSE := 10.0          # в рулетке таблица короче: дальше ещё вращение
const INTRO := 10.0
const EXTRA := 3                  # сколько матчей добавляет «Ещё 3 матча»
const MAX_COLUMNS := 10

var game: Node
var on := false
var state := ""                   # "play" — идёт матч, "between" — перерыв, "spin" — крутится рулетка, "final" — итог
var roul := false                 # режимы выпадают рулеткой
var count := 0                    # сколько всего матчей; 0 — без конца
var modes: Array = []             # из каких режимов выбираем
var ids: Array = []               # участники, порядок не меняется
var names: Dictionary = {}
var plan: Array = []              # режимы всех матчей по порядку; в рулетке — только уже выпавшие
var tid := 0                      # метка турнира: в задания он идёт один раз, даже после «Ещё 3 матча»
var idx := 0                      # сколько матчей сыграно (= номер следующего в plan)
var hist: Array = []              # по матчу: {id: очки}
var points: Dictionary = {}
var firsts: Dictionary = {}       # сколько раз был первым: решает при равных очках
var short := true
var shuffled := true
var left := 0.0                   # до автоматического старта следующего матча, с
var paused := false
var debug_pause := 1.0            # перерыв в автотестах (--tour-pause=)
var debug_spin := 1.0             # вращение в автотестах (--tour-spin=)
var total := 0.0                  # сколько длится вся рулетка: прошло total - left
var squads: Array = []            # следующий командный матч: [[имена], [имена]]

var _panel: Control
var _title: Label
var _sub: Label
var _grid: GridContainer
var _next: Label
var _squads_lbl: Label
var _timer_lbl: Label
var _btns: Dictionary = {}
var _spin: Control                # экран рулетки и лента на нём
var _reel: Control
var _spin_row: Control
var _spin_timer: Label
var _setup: Control
var _setup_title: Label
var _setup_desc: Label
var _setup_go: Button
var _setup_favs: Button
var _setup_roul := false          # окно настройки открыто для рулетки
var _solo := true
var _cards: Dictionary = {}       # режим -> карточка в окне настройки
var _tiles: Dictionary = {}
var _note: Label


# ---------- Настройки (запоминаются в профиле) ----------

static func clean_cfg(raw: Variant, p_roul := false) -> Dictionary:
	var out := {"modes": LIMITS.keys(), "count": 0 if p_roul else 5, "short": true, "shuffle": true, "fill": 4}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	if typeof(raw.get("modes")) == TYPE_ARRAY:
		var m: Array = LIMITS.keys().filter(func(k): return raw["modes"].has(k))
		if m.size() >= MIN_MODES:
			out["modes"] = m
	if (ROUL_COUNTS if p_roul else COUNTS).has(raw.get("count")):
		out["count"] = raw["count"]
	if FILLS.has(raw.get("fill")):
		out["fill"] = raw["fill"]
	for k in ["short", "shuffle"]:
		if typeof(raw.get(k)) == TYPE_BOOL:
			out[k] = raw[k]
	return out


func cfg(p_roul := false) -> Dictionary:
	if p_roul:
		if Profile.roulette.is_empty():
			Profile.roulette = clean_cfg({}, true)
		return Profile.roulette
	if Profile.tour.is_empty():
		Profile.tour = clean_cfg({})
	return Profile.tour


## Отладка: --tour=8,9:3:4 — режимы, число матчей, участников; --roulette=… — то же для рулетки.
func debug_cfg(spec: String, p_roul := false) -> void:
	Profile.persist = false
	var p := spec.split(":")
	var c := cfg(p_roul)
	c["modes"] = Array(p[0].split(",")).map(func(x): return int(x))
	c["shuffle"] = false
	if p.size() > 1:
		c["count"] = int(p[1])
	if p.size() > 2:
		c["fill"] = int(p[2])


# ---------- Правила турнира (без сети и экрана) ----------

## Результаты матча {id: победы или очки} → очки турнира {id: n}.
static func award(res: Dictionary) -> Dictionary:
	var out := {}
	for a in res:
		var n := 0
		for b in res:
			if a != b:
				n += 2 if res[a] > res[b] else (1 if res[a] == res[b] else 0)
		out[a] = n
	return out


## Следующие n режимов: каждый выбранный выпадает по разу, прежде чем повториться, и не идёт два раза подряд.
static func more_plan(done: Array, modes: Array, n: int, shuffle: bool) -> Array:
	var out: Array = done.duplicate()
	var bag: Array = []
	while out.size() < done.size() + n:
		if not shuffle:
			out.append(modes[out.size() % modes.size()])
			continue
		if bag.is_empty():
			bag = modes.duplicate()
			bag.shuffle()
			if not out.is_empty() and bag[0] == out[-1]:
				bag.append(bag.pop_front())
		out.append(bag.pop_front())
	return out


## Что выпадет в рулетке: режим из тех, что были реже других, и не тот же, что только что.
static func roll(done: Array, from: Array) -> int:
	var fresh: Array = from.filter(func(m): return done.is_empty() or m != done[-1])
	if fresh.is_empty():
		fresh = from
	var least: int = fresh.map(func(m): return done.count(m)).min()
	return fresh.filter(func(m): return done.count(m) == least).pick_random()


## Составы k-го командного матча: [A, B, A, B]. Вчетвером и втроём пары каждый раз новые
## (втроём помощник достаётся всем по очереди), вдвоём — всегда друг против друга.
static func team_order(who: Array, k: int, helper: int) -> Array:
	var p: Array = who.duplicate()
	if p.size() == 2:
		return [p[0], p[1], helper, helper + 1]
	if p.size() == 3:
		p.append(helper)
	var mate: int = [3, 2, 1][k % 3]
	var rest: Array = [1, 2, 3].filter(func(i): return i != mate)
	return [p[0], p[rest[0]], p[mate], p[rest[1]]]


func order() -> Array:
	var out: Array = ids.duplicate()
	out.sort_custom(func(a, b): return rank_key(a) > rank_key(b) or (rank_key(a) == rank_key(b) and ids.find(a) < ids.find(b)))
	return out


func rank_key(id: int) -> int:
	return int(points.get(id, 0)) * 1000 + int(firsts.get(id, 0))


func winners() -> Array:
	var o := order()
	return o.filter(func(id): return rank_key(id) == rank_key(o[0]))


func finished() -> bool:
	return on and state == "final"


static func limit_text(mi: int, p_short: bool) -> String:
	var l: Dictionary = LIMITS[mi][0 if p_short else 1]
	if l.has("time"):
		return TranslationServer.translate("%d мин") % l["time"]
	if mi == FOOTBALL:
		return TranslationServer.translate("до %d голов") % l["wins"]
	if int(l["wins"]) == 1:
		return TranslationServer.translate("один раунд")
	return TranslationServer.translate("до %d побед") % l["wins"]


# ---------- Ход турнира (хост) ----------

func start_solo(p_roul := false) -> void:
	Net.leave()
	game.names = {1: game.my_name()}
	game.profiles = {1: Profile.public_info()}
	host_start([1], p_roul)


func host_start(humans: Array, p_roul := false) -> void:
	roul = p_roul
	var c := cfg(roul)
	ids = humans.slice(0, MAX_IDS)
	var target := maxi(2, int(c["fill"]))
	var n := 0
	while ids.size() < target:
		game.names[game.BOT_ID + n] = game.bot_name(n)
		ids.append(game.BOT_ID + n)
		n += 1
	for i in 2:
		game.names[game.BOT_ID + HELPER_ID + i] = tr("Помощник")
	on = true
	tid = randi_range(1, 0x7fffffff)
	idx = 0
	hist = []
	points = {}
	firsts = {}
	for id in ids:
		points[id] = 0
		firsts[id] = 0
	short = c["short"]
	shuffled = c["shuffle"]
	modes = c["modes"].duplicate()
	count = c["count"]
	if roul:
		plan = []
		_host_spin()
		return
	plan = more_plan([], modes, count, shuffled)
	_break(INTRO)


func _break(sec: float) -> void:
	state = "between"
	paused = false
	left = debug_pause if game.autotest else sec
	broadcast()


## Хост: выбрать режим следующего матча и показать всем, как он выпадает.
func _host_spin() -> void:
	plan = plan.slice(0, idx) + [roll(plan.slice(0, idx), modes)]
	state = "spin"
	paused = false
	total = debug_spin if game.autotest else RouletteScript.TOTAL
	left = total
	if game.autotest:
		print("[tour] рулетка %d: %s" % [idx + 1, game.MENU_MODES[plan[idx]][0]])
	broadcast()


## «матч 2 из 5», а в рулетке без конца — «матч 2».
func match_text(n: int) -> String:
	return tr("матч %d из %d") % [n, count] if count > 0 else tr("матч %d") % n


func title() -> String:
	return tr("Рулетка") if roul else tr("Турнир")


func _is_host() -> bool:
	return on and multiplayer.has_multiplayer_peer() and multiplayer.is_server()


func _process(delta: float) -> void:
	if not on or not state in ["between", "spin"] or paused:
		return
	left = maxf(0.0, left - delta)
	_refresh_timer()
	if state == "spin":
		_refresh_spin()
	if left <= 0.0 and _is_host():
		host_next()


func host_next() -> void:
	if not _is_host() or not state in ["between", "spin"]:
		return
	if roul and state == "between":
		_host_spin()
		return
	# кто вышел в перерыве — его танк ведёт бот, место в турнире остаётся за ним
	for id in ids:
		if id > 1 and not game.takeover.has(id) and not multiplayer.get_peers().has(id):
			game.rpc_player_left.rpc(id)
	state = "play"
	broadcast()
	_launch(plan[idx])


func _launch(mi: int) -> void:
	game.rules.forced_limits = LIMITS[mi][0 if short else 1]
	game.rules.locked = true
	if game.autotest:
		print("[tour] матч %d/%d: %s" % [idx + 1, count, game.MENU_MODES[mi][0]])
	var who: Array = _squad_ids() if TEAM_MODES.has(mi) else ids.duplicate()
	var arena: Node = game.arena
	if mi in [ARENA, POLY, SIEGE]:
		# в турнире свой формат; настройки лобби после старта возвращаем
		var was := [arena.rounds_mode, arena.poly_teams, arena.siege_solo]
		arena.rounds_mode = false
		arena.poly_teams = false
		arena.siege_solo = false
		arena.host_start(who, {ARENA: "ffa", POLY: "poly", SIEGE: "siege"}[mi], 0)
		arena.rounds_mode = was[0]
		arena.poly_teams = was[1]
		arena.siege_solo = was[2]
		return
	var t := {}
	for i in who.size():
		t[who[i]] = i % 2 if TEAM_MODES.has(mi) else i
	game._start_duel(who, t, mi == RACE, {FOOTBALL: "football", HILL: "hill", CANNON: "cannon_salvo" if game.cannon_salvo or who.size() > 2 else "cannon"}.get(mi, ""))


## Составы ближайшего командного матча.
func _squad_ids() -> Array:
	var k: int = plan.slice(0, idx).filter(func(m): return TEAM_MODES.has(m)).size()
	return team_order(ids, k, game.BOT_ID + HELPER_ID)


## У всех: матч закончился. Обычный экран конца матча не нужен — хост присылает таблицу.
func match_done() -> void:
	game.over_panel.visible = false
	if not _is_host() or state != "play":
		return
	var res := {}
	for id in ids:
		res[id] = _result(id)
	var gain := award(res)
	var best: int = gain.values().max()
	for id in ids:
		points[id] += gain[id]
		if gain[id] == best:
			firsts[id] += 1
	hist.append(gain)
	if game.autotest:
		print("[tour] результат %s → очки %s, всего %s" % [res, gain, points])
	idx += 1
	if count == 0 or idx < count:
		_break(ROUL_PAUSE if roul else PAUSE)
	else:
		_finish()


func _result(id: int) -> int:
	if game.mode == "duel":
		return int(game.wins.get(game.teams.get(id, -1), 0))
	if game.arena.submode == "siege":
		return int(game.arena.siege.team_wins[int(game.teams.get(id, 0))])
	return int(game.arena.score.get(id, 0))


func _finish() -> void:
	plan = plan.slice(0, idx)
	count = idx
	state = "final"
	broadcast()
	if game.autotest:
		print("[tour] ФИНАЛ %s, победили %s" % [points, winners()])
		game._autotest_end()


## Хост: закончить раньше. До первого матча — просто отмена.
func host_finish() -> void:
	if not _is_host() or not state in ["between", "spin"]:
		return
	if idx == 0:
		game.host_back_to_lobby()
	else:
		_finish()


## Хост, после финала: ещё несколько матчей с тем же счётом. Рулетка без конца так и остаётся без конца.
func host_more() -> void:
	if not _is_host() or state != "final":
		return
	count = 0 if roul and cfg(true)["count"] == 0 else count + EXTRA
	if not roul:
		plan = more_plan(plan, modes, EXTRA, shuffled)
	state = "between"
	host_next()


## Хост, после финала: новый турнир тем же составом.
func host_again() -> void:
	if not _is_host() or state != "final":
		return
	host_start(ids.filter(func(id): return id == 1 or (id > 0 and multiplayer.get_peers().has(id))), roul)


func _toggle_pause() -> void:
	paused = not paused
	broadcast()


func stop() -> void:
	if not on:
		return
	on = false
	state = ""
	game.rules.forced_limits = {}
	game.rules.locked = false
	hide_panel()


# ---------- Рассылка ----------

func pack() -> Dictionary:
	var nm := {}
	for id in ids:
		nm[id] = str(game.names.get(id, "?"))
	var sq: Array = []
	if state in ["between", "spin"] and idx < plan.size() and TEAM_MODES.has(plan[idx]):
		var w := _squad_ids()
		sq = [[w[0], w[2]], [w[1], w[3]]].map(func(t): return t.map(func(id): return "" if not ids.has(id) else nm[id]))
	return {"tid": tid, "state": state, "ids": ids, "names": nm, "plan": plan, "idx": idx, "hist": hist, "points": points, "firsts": firsts,
		"short": short, "roul": roul, "count": count, "modes": modes, "total": total, "left": left, "paused": paused, "squads": sq}


func broadcast() -> void:
	if _is_host():
		rpc_state.rpc(pack())


@rpc("authority", "call_local", "reliable")
func rpc_state(d: Dictionary) -> void:
	var was := state
	on = true
	for k in d:
		set(k, d[k])
	if game.autotest and not multiplayer.is_server():
		print("[tour] у игрока %d: %s, матч %d, режимы %s, осталось %.1f, очки %s" % [multiplayer.get_unique_id(), state, idx, plan, left, points])
	if state == "play":
		hide_panel()
		return
	if game.phase in [game.Phase.MENU, game.Phase.WAITING]:
		# заставка перед первым матчем: новых игроков уже не принимаем
		game.phase = game.Phase.MATCH_OVER
		game.menu_panel.visible = false
		game.lobby_panel.visible = false
	if state == "spin":
		_show_spin()
		return
	_spin.visible = false
	_refresh()
	if not _panel.visible or was != state:
		_panel.visible = true
		_panel.move_to_front()
	if state == "final":
		_count_final()     # у хоста state сменился ещё до рассылки, поэтому без проверки was: повтор отсеет tid
	if state == "final" and was != "final":
		game.rejoin.forget()
		Sfx.play("victory" if winners().has(multiplayer.get_unique_id()) else "defeat")


## Задания и достижения. Турнир, который оборвали раньше MIN_COUNT матчей, не в счёт.
func _count_final() -> void:
	var me := multiplayer.get_unique_id()
	if idx < MIN_COUNT or not ids.has(me) or int(Profile.stats.get("tour_id", 0)) == tid:
		return
	Profile.stats["tour_id"] = tid
	if winners().has(me):
		game.progress.event("tour_win")
		if int(firsts.get(me, 0)) == idx:
			game.progress.event("tour_clean")
	game.progress.event("tour")
	if game.autotest:
		print("[tour] в задания: сыграно %d, выиграно %d" % [int(Profile.stats.get("tour", 0)), int(Profile.stats.get("tour_win", 0))])


# ---------- Экран между матчами ----------

func build_ui() -> void:
	_build_setup()
	_build_spin()
	_panel = game._overlay(0.9)
	_panel.visible = false
	var box: VBoxContainer = game._card_box(_panel, 12, 860)
	_title = game._make_label(34)
	box.add_child(_title)
	_sub = game._make_label(16)
	_sub.modulate = Color(1, 1, 1, 0.65)
	box.add_child(_sub)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	box.add_child(_grid)
	_next = UiTheme.section("", 24)
	_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_next)
	_squads_lbl = game._make_label(18)
	box.add_child(_squads_lbl)
	_timer_lbl = game._make_label(17)
	_timer_lbl.modulate = Color(1, 1, 1, 0.75)
	box.add_child(_timer_lbl)
	var green := Color("3fae5a")
	var grey := Color(0.2, 0.24, 0.3)
	var row1 := _row(box)
	_btn(row1, "next", "Начать сейчас", 240, green, host_next).set_meta("pad_first", true)
	_btn(row1, "pause", "", 220, grey, _toggle_pause)
	_btn(row1, "more", "Ещё 3 матча", 220, green, host_more).set_meta("pad_first", true)
	_btn(row1, "again", "Новый турнир", 220, Color(0.2, 0.36, 0.5), host_again)
	_btn(row1, "lobby", "В лобби", 180, grey, func() -> void: game.host_back_to_lobby())
	var row2 := _row(box)
	_btn(row2, "recap", "Итоги матча", 200, grey, func() -> void: game.show_recap())
	_btn(row2, "finish", "", 240, grey, host_finish)
	_btn(row2, "menu", "Выйти в меню", 200, Color(0.38, 0.14, 0.12), func() -> void: game._back_to_menu(""))


func _row(parent: Control) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 12)
	parent.add_child(r)
	return r


func _btn(row: Control, key: String, text: String, w: int, col: Color, cb: Callable) -> Button:
	var b: Button = game._bar_button(text, w, col, cb)
	b.custom_minimum_size.y = 46
	b.add_theme_font_size_override("font_size", 18)
	row.add_child(b)
	_btns[key] = b
	return b


## Открыта ли таблица турнира (таблица матча на Tab её не закрывает).
func showing() -> bool:
	return _panel != null and (_panel.visible or _spin.visible)


func hide_panel() -> void:
	if _panel != null:
		_panel.visible = false
		_spin.visible = false


# ---------- Экран рулетки ----------

func _build_spin() -> void:
	_spin = game._overlay(0.95)
	_spin.visible = false
	var mid := Control.new()   # на высоком экране всё остаётся посередине
	mid.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	mid.offset_top = -360
	mid.offset_bottom = 360
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spin.add_child(mid)
	_reel = RouletteScript.new()
	mid.add_child(_reel)
	_reel.setup(game)
	_spin_row = _row(mid)
	_spin_row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_spin_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_spin_row.offset_top = 604
	var grey := Color(0.2, 0.24, 0.3)
	_btn(_spin_row, "spin_next", "Играть", 220, Color("3fae5a"), host_next).set_meta("pad_first", true)
	_btn(_spin_row, "spin_pause", "", 220, grey, _toggle_pause)
	_btn(_spin_row, "spin_menu", "Выйти в меню", 200, Color(0.38, 0.14, 0.12), func() -> void: game._back_to_menu(""))
	_spin_timer = game._make_label(16)
	_spin_timer.modulate = Color(1, 1, 1, 0.65)
	_spin_timer.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_spin_timer.offset_top = 660
	mid.add_child(_spin_timer)


func _show_spin() -> void:
	_panel.visible = false
	game.recap_panel.visible = false
	var key := [tid, idx]
	if _reel.key != key or not _spin.visible:
		var score := ""
		if idx > 0:
			score = " · ".join(order().map(func(id): return "%s %d" % [names[id], points[id]]))
		_spin.visible = true
		_spin.move_to_front()
		_reel.start(key, modes, plan[idx], title() + ": " + match_text(idx + 1), score,
			" · ".join([limit_text(plan[idx], short)] + ([_squads_text()] if not squads.is_empty() else [])))
	_btns["spin_pause"].text = "Пустить отсчёт" if paused else "Подождать"
	_refresh_timer()
	_refresh_spin()


## Кнопки появляются, когда лента встала: до этого решать нечего.
func _refresh_spin() -> void:
	if not _spin.visible:
		return
	_reel.set_time(total - left)
	var ready: bool = _reel.landed()
	_btns["spin_next"].visible = ready and _is_host()
	_btns["spin_pause"].visible = ready and _is_host()
	_btns["spin_menu"].visible = ready
	_spin_timer.visible = ready


func _squads_text() -> String:
	return tr("%s  против  %s") % squads.map(func(t): return tr(" и ").join(t.map(func(n): return tr("бот-помощник") if n == "" else n)))


func _refresh() -> void:
	var host := _is_host()
	var final := state == "final"
	var me := multiplayer.get_unique_id()
	if final:
		var w := winners()
		if w.size() == 1:
			if roul:
				_title.text = tr("Вы победили!") if w[0] == me else tr("Победитель: %s") % names[w[0]]
			else:
				_title.text = tr("Вы победили в турнире!") if w[0] == me else tr("Победитель турнира: %s") % names[w[0]]
		else:
			_title.text = tr("Победу делят: %s") % ", ".join(w.map(func(id): return names[id]))
		_sub.text = tr("Сыграно матчей: %d. При равных очках выше тот, кто чаще был первым.") % idx
	elif idx == 0:
		_title.text = "Турнир начинается"
		_sub.text = _points_text(ids.size())
	else:
		_title.text = title() + ": " + (tr("сыграно %d из %d") % [idx, count] if count > 0 else tr("сыграно матчей: %d") % idx)
		_sub.text = game.last_xp
	_fill_table(final)
	_next.visible = not final
	_squads_lbl.visible = not final and not squads.is_empty()
	_timer_lbl.visible = not final
	if not final and roul:
		_next.text = "Следующий режим выберет рулетка"
	elif not final:
		var mi: int = plan[idx]
		_next.text = tr("Матч %d: %s, %s") % [idx + 1, tr(game.MENU_MODES[mi][0]), limit_text(mi, short)]
		if not squads.is_empty():
			_squads_lbl.text = _squads_text()
	_btns["next"].visible = host and not final
	_btns["next"].text = "Крутить рулетку" if roul else "Начать сейчас"
	_btns["pause"].visible = host and not final
	_btns["pause"].text = "Пустить отсчёт" if paused else "Подождать"
	_btns["finish"].visible = host and not final
	_btns["finish"].text = "Отменить турнир" if idx == 0 else ("Закончить игру" if roul else "Закончить турнир")
	_btns["more"].visible = host and final
	_btns["more"].text = "Крутить дальше" if roul and cfg(true)["count"] == 0 else "Ещё 3 матча"
	_btns["again"].text = "Начать заново" if roul else "Новый турнир"
	_btns["again"].visible = host and final
	_btns["lobby"].visible = game.is_net_host() and final
	_btns["recap"].visible = idx > 0 and not game.recap.data.is_empty()
	_refresh_timer()


func _refresh_timer() -> void:
	if _timer_lbl == null:
		return
	_timer_lbl.text = tr("Хост ждёт, отсчёт остановлен") if paused else tr("Начнётся сам через %d с") % ceili(left)
	_spin_timer.text = _timer_lbl.text
	if roul and state == "between" and not paused:
		_timer_lbl.text = tr("Рулетка закрутится через %d с") % ceili(left)


static func _points_text(n: int) -> String:
	var solo: Array = range(n).map(func(i): return str(2 * (n - 1 - i)))
	var out: String = TranslationServer.translate("Очки по местам: %s. Поделили место — поделили и очки.") % " / ".join(solo)
	if n == 4:
		out += "\n" + TranslationServer.translate("В командных режимах: 5 каждому победителю, 1 каждому проигравшему.")
	elif n == 3:
		out += "\n" + TranslationServer.translate("В командных режимах: пара победила — по 3, победил игрок с ботом — ему 4, а паре по 1.")
	return out


func _cell(text: String, w: float, size := 20, col := UiTheme.TEXT, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.custom_minimum_size = Vector2(w, 0)
	l.horizontal_alignment = align
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	_grid.add_child(l)
	return l


## Строки — участники, столбцы — матчи: сыгранные с очками, следующий выделен, остальные бледные.
func _fill_table(final: bool) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var all: Array = plan.duplicate()
	while not final and roul and all.size() < maxi(count, idx + 1):
		all.append(-1)   # ещё не выпал
	var from := clampi(idx - MAX_COLUMNS + 3, 0, maxi(0, all.size() - MAX_COLUMNS))
	var to := mini(all.size(), from + MAX_COLUMNS)
	_grid.columns = 3 + to - from
	_cell("", 36)
	_cell("", 230)
	for i in range(from, to):
		var m: Array = game.MENU_MODES[all[i]] if all[i] >= 0 else ["Рулетка", "", "mode_random"]
		var ic: Texture2D = Art.icon(m[2])
		var hold := CenterContainer.new()
		hold.custom_minimum_size = Vector2(54, 44)
		hold.tooltip_text = m[0]
		if ic != null:
			var t := TextureRect.new()
			t.texture = ic
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t.custom_minimum_size = Vector2(40, 40)
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hold.add_child(t)
		else:
			var l := Label.new()
			l.text = tr(m[0]).left(4)
			hold.add_child(l)
		hold.modulate = Color(1, 1, 1, 1.0 if i <= idx or final else 0.35)
		_grid.add_child(hold)
	_cell(tr("Всего"), 80, 16, UiTheme.MUTED)
	var o := order()
	var me := multiplayer.get_unique_id()
	for id in o:
		var place: int = 1 + o.filter(func(x): return rank_key(x) > rank_key(id)).size()
		_cell(str(place) if idx > 0 else "•", 36, 20, UiTheme.ACCENT if place == 1 and idx > 0 else UiTheme.MUTED)
		_cell(str(names[id]), 230, 20, Color(0.6, 1.0, 0.8) if id == me else UiTheme.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		for i in range(from, to):
			if i < hist.size():
				_cell(("+%d" if hist[i][id] > 0 else "%d") % hist[i][id], 54, 20, UiTheme.ACCENT if i == idx - 1 else UiTheme.TEXT)
			else:
				_cell("·", 54, 20, UiTheme.MUTED)
		_cell(str(points[id]), 80, 26, UiTheme.ACCENT if place == 1 and idx > 0 else UiTheme.TEXT)


# ---------- Окно настройки ----------

func _build_setup() -> void:
	_setup = game._overlay(0.86)
	_setup.visible = false
	var box: VBoxContainer = game._card_box(_setup, 12, 1040)
	_setup_title = game._make_label(34)
	box.add_child(_setup_title)
	_setup_desc = game._make_label(17)
	_setup_desc.modulate = Color(1, 1, 1, 0.7)
	box.add_child(_setup_desc)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	var pad := MarginContainer.new()   # золотой рамке выбранных карточек нужно место
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	pad.add_child(grid)
	box.add_child(pad)
	for mi in LIMITS:
		var m: Array = game.MENU_MODES[mi]
		var c: Button = ModeCardScript.new()
		c.setup(m[0], m[1], m[2], m[3], "", 1.0, Vector2(226, 74))
		c.pressed.connect(_toggle_mode.bind(mi))
		grid.add_child(c)
		_cards[mi] = c
	var row := _row(box)
	for spec in [["count", "Матчей"], ["short", "Длина матчей"], ["shuffle", "Порядок"], ["fill", "Участники"], ["skill", "Сложность ботов"]]:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		var cap: Label = game._make_label(14)
		cap.text = spec[1]
		cap.modulate = Color(1, 1, 1, 0.6)
		v.add_child(cap)
		var b := Button.new()
		b.custom_minimum_size = Vector2(184, 42)
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_cycle.bind(spec[0]))
		v.add_child(b)
		row.add_child(v)
		_tiles[spec[0]] = b
	_note = game._make_label(15)
	_note.modulate = Color(1, 1, 1, 0.7)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(980, 0)
	box.add_child(_note)
	var row2 := _row(box)
	_setup_go = game._bar_button("", 300, Color("3fae5a"), _start_pressed)
	_setup_go.set_meta("pad_first", true)
	row2.add_child(_setup_go)
	_setup_favs = game._bar_button("", 220, Color(0.36, 0.28, 0.12), _pick_favs)
	row2.add_child(_setup_favs)
	row2.add_child(game._bar_button("Назад", 160, Color(0.2, 0.24, 0.3), func() -> void: _setup.visible = false))


func open_setup(solo: bool, p_roul := false) -> void:
	_solo = solo
	_setup_roul = p_roul
	_refresh_setup()
	_setup.visible = true
	_setup.move_to_front()


func _start_pressed() -> void:
	_setup.visible = false
	if _solo:
		start_solo(_setup_roul)
	elif game.phase == game.Phase.WAITING:
		host_start(game._lobby_humans(), _setup_roul)


## Любимые режимы, которые годятся для турнира.
func _favs() -> Array:
	return LIMITS.keys().filter(func(k): return Profile.fav_modes.has(k))


func _pick_favs() -> void:
	var c := cfg(_setup_roul)
	c["modes"] = LIMITS.keys() if c["modes"] == _favs() else _favs()
	_changed()


func _toggle_mode(mi: int) -> void:
	var c := cfg(_setup_roul)
	var m: Array = c["modes"]
	if m.has(mi):
		if m.size() <= MIN_MODES:
			_note.text = "Нужно хотя бы два режима."
			return
		m.erase(mi)
	else:
		m.append(mi)
	c["modes"] = LIMITS.keys().filter(func(k): return m.has(k))
	_changed()


func _cycle(key: String) -> void:
	var c := cfg(_setup_roul)
	match key:
		"count":
			var list: Array = ROUL_COUNTS if _setup_roul else COUNTS
			c["count"] = list[(list.find(c["count"]) + 1) % list.size()]
		"fill":
			c["fill"] = FILLS[(FILLS.find(c["fill"]) + 1) % FILLS.size()]
		"skill":
			game._cycle_opt("skill", _solo)
		_:
			c[key] = not c[key]
	_changed()


func _changed() -> void:
	Profile.save()
	_refresh_setup()


func _refresh_setup() -> void:
	var c := cfg(_setup_roul)
	_setup_title.text = "Рулетка режимов" if _setup_roul else "Турнир"
	_setup_desc.text = "Перед каждым матчем рулетка выбирает режим. Счёт общий, карточки действуют один матч." if _setup_roul \
		else "Разные режимы подряд с общим счётом. Очки — за место в каждом матче, карточки действуют один матч."
	_setup_go.text = "Крутить рулетку" if _setup_roul else "Начать турнир"
	_setup_favs.visible = _favs().size() >= MIN_MODES
	_setup_favs.text = "Все режимы" if c["modes"] == _favs() else "Только любимые"
	_tiles["shuffle"].get_parent().visible = not _setup_roul
	for mi in _cards:
		_cards[mi].selected = c["modes"].has(mi)
		_cards[mi].modulate = Color.WHITE if _cards[mi].selected else Color(1, 1, 1, 0.45)
		_cards[mi].footer = limit_text(mi, c["short"]) if _cards[mi].selected else tr("не играем")
		_cards[mi].queue_redraw()
	_tiles["count"].text = str(c["count"]) if c["count"] > 0 else "без конца"
	_tiles["short"].text = "короткие" if c["short"] else "обычные"
	_tiles["shuffle"].text = "случайный" if c["shuffle"] else "по списку"
	_tiles["fill"].text = tr("без ботов") if c["fill"] == 0 else tr("до %d, с ботами") % c["fill"]
	_tiles["skill"].text = game.SKILL_NAMES[game.bot_skill]
	if _setup_roul:
		_note.text = "Нажмите на карточку, чтобы убрать режим из рулетки. Пока не выпали все, ни один не повторится. Закончить можно после любого матча. В командных режимах пустые места занимают боты-помощники."
	else:
		_note.text = "В командных режимах всегда 2 на 2: пустые места занимают боты-помощники, пары меняются. «Обороны» здесь нет: в ней все заодно. Между матчами турнир можно закончить раньше, а после финала — добавить ещё матчи."


# ---------- Отладка ----------

func demo(final: bool) -> void:
	game.names = {1: "Ivan", -1000: "Сокол", -999: "Mira_7", -998: "Batman_from_Haifa_2001"}
	ids = [1, -1000, -999, -998]
	plan = [FFA, FOOTBALL, RACE, ARENA, SIEGE]
	on = true
	short = true
	count = plan.size()
	tid = 1
	hist = [{1: 6, -1000: 2, -999: 2, -998: 2}, {1: 5, -1000: 1, -999: 1, -998: 5}, {1: 3, -1000: 6, -999: 0, -998: 3}]
	if final:
		hist.append_array([{1: 4, -1000: 6, -999: 2, -998: 0}, {1: 1, -1000: 5, -999: 5, -998: 1}])
	idx = hist.size()
	for id in ids:
		points[id] = 0
		firsts[id] = 0
		for h in hist:
			points[id] += h[id]
			firsts[id] += 1 if h[id] == h.values().max() else 0
	if final:
		_finish()
	else:
		plan[3] = FOOTBALL
		_break(PAUSE)


## Отладка: рулетка с придуманным счётом останавливается на режиме mi (--roulette-demo=8).
func demo_spin(mi: int) -> void:
	roul = true
	demo(false)
	modes = LIMITS.keys()
	count = 0
	plan = plan.slice(0, idx) + [mi]
	state = "spin"
	total = RouletteScript.TOTAL
	left = total
	broadcast()


func self_test() -> void:
	var fails := [0]
	var ok := func(what: String, good: bool) -> void:
		fails[0] += 0 if good else 1
		print("[tour-test] %s %s" % ["OK  " if good else "FAIL", what])
	ok.call("места 1-4", award({1: 9, 2: 5, 3: 3, 4: 0}) == {1: 6, 2: 4, 3: 2, 4: 0})
	ok.call("пары", award({1: 3, 2: 3, 3: 1, 4: 1}) == {1: 5, 2: 5, 3: 1, 4: 1})
	ok.call("вдвоём", award({1: 0, 2: 3}) == {1: 0, 2: 2} and award({1: 1, 2: 1}) == {1: 1, 2: 1})
	ok.call("втроём с помощником", award({1: 3, 2: 3, 3: 1}) == {1: 3, 2: 3, 3: 0} and award({1: 1, 2: 1, 3: 3}) == {1: 1, 2: 1, 3: 4})
	var same := true
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 500:
		var n := rng.randi_range(2, 4)
		var r := {}
		for j in n:
			r[j] = rng.randi_range(0, 3)
		same = same and award(r).values().reduce(func(a, b): return a + b) == n * (n - 1)
	ok.call("любой матч раздаёт одинаковую сумму", same)
	var no_repeat := true
	var fair := true
	for i in 300:
		var modes: Array = LIMITS.keys().slice(0, rng.randi_range(2, 8))
		var p := more_plan([], modes, 10, true)
		p = more_plan(p, modes, EXTRA, true)
		no_repeat = no_repeat and p.size() == 13 and range(1, 13).all(func(k): return p[k] != p[k - 1])
		var cnt: Array = modes.map(func(m): return p.slice(0, 10).count(m))
		fair = fair and cnt.max() - cnt.min() <= 1
	ok.call("режимы не повторяются подряд", no_repeat)
	ok.call("режимы выпадают поровну", fair)
	var spread := true
	var again := false
	var strips := true
	for i in 300:
		var from: Array = LIMITS.keys().slice(0, rng.randi_range(2, 9))
		var got: Array = []
		for k in 20:
			got.append(roll(got, from))
			again = again or (k > 0 and got[k] == got[k - 1])
			var cnt: Array = from.map(func(m): return got.count(m))
			spread = spread and cnt.max() - cnt.min() <= 1
		var st: Array = RouletteScript.strip(from, got[-1], 39, 34, i)
		strips = strips and st[34] == got[-1] and range(1, 39).all(func(k): return st[k] != st[k - 1]) and st.all(func(m): return from.has(m))
	ok.call("рулетка: пока не выпали все, повторов нет", spread and not again)
	ok.call("рулетка: лента встаёт на выбранном", strips and RouletteScript.strip([0, 8], 8, 39, 34, 5) == RouletteScript.strip([0, 8], 8, 39, 34, 5))
	ok.call("рулетка: у каждого режима есть подсказка", LIMITS.keys().all(func(m): return RouletteScript.HOW.has(m)))
	ok.call("рулетка: настройки", clean_cfg({}, true)["count"] == 0 and clean_cfg({"count": 0})["count"] == 5 and clean_cfg({"count": 7}, true)["count"] == 7)
	ok.call("по списку", more_plan([], [0, 8, 9], 5, false) == [0, 8, 9, 0, 8])
	var mates := {}
	for k in 3:
		var t := team_order([1, 2, 3, 4], k, -990)
		mates[t[0] if t[2] == 1 else (t[2] if t[0] == 1 else 0)] = true
	ok.call("вчетвером: напарник каждый раз новый", mates.size() == 3 and not mates.has(0))
	var helped := {}
	for k in 3:
		var t := team_order([1, 2, 3], k, -990)
		helped[t[(t.find(-990) + 2) % 4]] = true
	ok.call("втроём: помощник у всех по очереди", helped.size() == 3)
	var two := team_order([1, 2], 0, -990)
	ok.call("вдвоём: друг против друга", two.find(1) % 2 != two.find(2) % 2 and two.size() == 4)
	ok.call("мусор в настройках", clean_cfg({"modes": [2, 3, 77], "count": 99, "fill": "x"}) == clean_cfg({}))
	ok.call("настройки читаются", clean_cfg({"modes": [8, 0], "count": 7, "short": false})["modes"] == [0, 8])
	print("[tour-test] ошибок: %d" % fails[0])
	get_tree().quit(1 if fails[0] > 0 else 0)
