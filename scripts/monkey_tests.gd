extends Node
## «Обезьянка» (--monkey=ЗЕРНО[:СЕКУНДЫ[:режим,режим]]): играет как очень нетерпеливый человек — жмёт случайные
## кнопки и клавиши, берёт карточки горстями, бросает матчи, заканчивает и продолжает их, — и каждый кадр
## проверяет, что игра жива. Ошибки скриптов видны в журнале, нарушения — строкой «[monkey] FAIL».
## --monkey-net: внутри сетевого матча — только игровые действия, без меню и без выхода.

const SKIP := ["Выйти из игры", "Выход", "Папка с логами сети", "Скопировать", "Отправить", "Открыть", "GitHub", "Пригласить", "Быстрая игра",
	"Обновить", "Скачать", "Steam", "На весь экран", "Создать игру", "Подключиться", "Рынок", "Создать лобби"]
const PHASES := ["MENU", "WAITING", "COUNTDOWN", "FIGHT", "ROUND_END", "PICK", "MATCH_OVER"]
const LONGEST := {0: 40.0, 1: 40.0, 2: 90.0, 4: 30.0, 5: 60.0}   # дольше этого фаза длиться не должна

var game: Node
var net := false
var rnd := RandomNumberGenerator.new()
var left := 240.0
var modes: Array = []
var fails := 0
var steps := 0
var matches := {}
var _phase_t := 0.0
var _phase := -1
var _round := -1
var _nap := 0.0
var _said := {}
var _worst := 0.0
var _top_nodes := 0
var _last: Array = []
var _busy := false


func run(spec: String) -> void:
	var p := spec.split(":")
	rnd.seed = int(p[0])
	seed(int(p[0]))
	if p.size() > 1:
		left = float(p[1])
	for i in game.MENU_MODES.size():
		modes.append(i)
	if p.size() > 2 and p[2] != "":
		modes = Array(p[2].split(",")).map(func(x): return int(x))
	net = OS.get_cmdline_user_args().has("--monkey-net")
	_busy = true


func note(what: String) -> void:
	steps += 1
	_last.append(what)
	if _last.size() > 12:
		_last.pop_front()


func bad(key: String, text: String) -> void:
	if _said.has(key):
		return
	_said[key] = true
	fails += 1
	print("[monkey] FAIL %s: %s | режим %s, фаза %s, раунд %d | до этого: %s" % [key, text, where(), PHASES[game.phase], game.round_num, " → ".join(_last)])


func where() -> String:
	if game.phase == game.Phase.MENU:
		return "меню"
	var s: String = game.arena.submode if game.mode == "arena" else game.sub_mode()
	return "%s/%s%s" % [game.mode, s, "/турнир" if game.tour.on else ""]


func _process(delta: float) -> void:
	if not _busy:
		return
	left -= delta
	check(delta)
	if left <= 0.0:
		_busy = false
		print("[monkey] матчи: ", matches)
		print("[monkey] действий %d, ошибок %d, узлов до %d" % [steps, fails, _top_nodes])
		if not net:
			get_tree().quit(1 if fails else 0)
		return
	_nap -= delta
	if _nap > 0.0:
		return
	_nap = rnd.randf_range(0.05, 0.6) if rnd.randf() < 0.3 else rnd.randf_range(0.5, 4.0)
	act()


# ---------- Проверки ----------

func check(delta: float) -> void:
	var ph: int = game.phase
	if ph != _phase or game.round_num != _round or (game.mode == "arena" and ph == game.Phase.COUNTDOWN):
		if ph != _phase:
			_phase_t = 0.0
		_phase = ph
		_round = game.round_num
	_phase_t += delta
	if LONGEST.has(ph) and _phase_t > LONGEST[ph] and not game.pause_open and not net:
		bad("застряли-%s-%s" % [PHASES[ph], where()], "%.0f с, ждём %s, люди %s, повтор %s" % [_phase_t, game.pending_picks, game.players, game.killcam.active])
		game._back_to_menu("")
		return
	if ph == game.Phase.PICK and _phase_t > 25.0 and game.pending_picks.has(game.multiplayer.get_unique_id()):
		game.rpc_request_pick.rpc_id(1, 0)   # человек задумался: выбираем за него, чтобы ждать было некого
	var n := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_top_nodes = maxi(_top_nodes, n)
	if n > 6000:
		bad("узлы-" + where(), str(n))
	if not game.camera.position.is_finite() or not game.camera.zoom.is_finite() or game.camera.zoom.x <= 0.0:
		bad("камера-" + where(), str(game.camera.position))
	if game.cannon.on or ph == game.Phase.MENU:
		return
	for id in game.tanks:
		var t = game.tanks[id]
		if not is_instance_valid(t):
			bad("танк-удалён-" + where(), str(id))
			continue
		if not t.position.is_finite() or is_nan(t.hp) or is_inf(t.hp):
			bad("танк-числа-" + where(), "%s hp %s" % [t.position, t.hp])
		elif not t.dead and not Rect2(Vector2.ZERO, game.world_rect.size).grow(120.0).has_point(t.position - game.world_rect.position):
			bad("танк-за-картой-" + where(), "%s из %s, карточки %s" % [t.position, game.world_rect, game.cards_taken.get(id, [])])
		if not t.dead and t.hp <= 0.0:
			bad("живой-без-здоровья-" + where(), str(id))
		if not game.stats.has(id):
			bad("нет-характеристик-" + where(), str(id))


# ---------- Действия ----------

func act() -> void:
	var r := rnd.randf()
	if net:
		if r < 0.35:
			tap_key()
		elif r < 0.7 and game.phase == game.Phase.FIGHT and game.multiplayer.is_server():
			cards()
		elif game.multiplayer.is_server():
			host_act()
		return
	if game.phase == game.Phase.MENU:
		if r < 0.5:
			start_match()
		else:
			click()
	elif r < 0.02 and not game.tutorial.on:
		note("приглашение посреди игры")
		Net.leave()
		Net.invited.emit()
		if game.phase != game.Phase.MENU or not game.menu_panel.visible or game.tour.on or game.tutorial.on:
			bad("приглашение", "не вернулись в меню")
	elif r < 0.30:
		click()
	elif r < 0.50:
		tap_key()
	elif r < 0.72:
		cards()
	elif r < 0.97:
		host_act()
	else:
		note("в меню")
		game._back_to_menu("")


func start_match() -> void:
	var gr: Dictionary = Profile.rules
	for g in ["wins", "time", "waves", "laps", "pts"]:
		if gr.has(g) and gr[g] is Dictionary:
			for k in gr[g]:
				if rnd.randf() < 0.3:
					gr[g][k] = [0, 1, 2, 3][rnd.randi() % 4]
	Profile.mutator_on = rnd.randf() < 0.5
	game.bot_setting = rnd.randi_range(-1, 5)
	game.bot_skill = rnd.randi_range(0, 2)
	game.arena_format = rnd.randi_range(0, 4)
	game.cannon_salvo = rnd.randf() < 0.5
	game.autopilot = rnd.randf() < 0.7
	Profile.colorblind = rnd.randf() < 0.3
	if rnd.randf() < 0.12:
		note("турнир")
		matches["tour"] = int(matches.get("tour", 0)) + 1
		game.tour.start_solo(rnd.randf() < 0.5)   # турнир или рулетка
		return
	var i: int = modes[rnd.randi() % modes.size()]
	matches[i] = int(matches.get(i, 0)) + 1
	note("матч «%s»" % game.MENU_MODES[i][0])
	if rnd.randf() < 0.5:
		game.call(game.MENU_MODES[i][4])
	else:
		game._open_mode_setup(i)
		game._play_mode_setup()


## Любая видимая и ничем не закрытая кнопка.
func click() -> void:
	var list: Array = []
	for b in game.ui.find_children("*", "BaseButton", true, false):
		if not b.is_visible_in_tree() or b.disabled or b.is_queued_for_deletion():
			continue
		var txt: String = str(b.get("text")) if b is Button else ""
		if SKIP.any(func(s): return txt.contains(s)):
			continue
		list.append(b)
	if list.is_empty():
		return
	# верхнее окно важнее: чаще жмём то, что в дереве позже
	var b: BaseButton = list[rnd.randi() % list.size()] if rnd.randf() < 0.5 else list[list.size() - 1 - rnd.randi() % mini(list.size(), 6)]
	note("кнопка «%s»" % (str(b.get("text")).replace("\n", " ").left(30) if b is Button and b.text != "" else b.get_class()))
	if b.toggle_mode:
		b.button_pressed = not b.button_pressed
	b.pressed.emit()


func tap_key() -> void:
	var acts := ["fire", "ability", "reload", "cards", "pause", "ping", "boost", "move_fwd", "turn_left", "card_1", "card_2"]
	var a: String = acts[rnd.randi() % acts.size()]
	if net and a == "pause":
		return
	if not InputMap.has_action(a):
		return
	note("клавиша " + a)
	for down in [true, false]:
		var e := InputEventAction.new()
		e.action = a
		e.pressed = down
		Input.parse_input_event(e)
		if down:
			await get_tree().create_timer(0.1).timeout


## Карточки горстью любому танку: так за минуту набираются сочетания из очень длинного матча.
func cards() -> void:
	if game.phase != game.Phase.FIGHT or game.players.is_empty() or game.tutorial.on:
		return
	var id: int = game.players[rnd.randi() % game.players.size()]
	if not game.stats.has(id):
		return
	var many := rnd.randi_range(1, 6)
	var got: Array = []
	for i in many:
		var o: Array = Cards.random_options(3, game.rng, game.cards_taken.get(id, []), game.card_pool_for(id))
		if o.is_empty():
			return
		got.append(o[0])
		if game.mode == "arena":
			game.arena.rpc_arena_card.rpc(id, o[0])
		else:
			game.rpc_card_applied.rpc(id, o[0])
	note("карточки %d: %s" % [id, got])


func host_act() -> void:
	match rnd.randi() % 7:
		0:
			if game.can_finish() and (not net or rnd.randf() < 0.3):
				note("закончить")
				game.host_finish_match()
		1, 2:
			if game.phase == game.Phase.MATCH_OVER and not game.tour.on:
				note("продолжить")
				game.host_continue()
		3:
			if game.phase == game.Phase.MATCH_OVER and not game.tour.on:
				note("реванш")
				game._rematch()
		4, 5:
			if game.phase == game.Phase.FIGHT and not game.cannon.on and not game.tanks.is_empty():
				var ids: Array = game.tanks.keys()
				var v: int = ids[rnd.randi() % ids.size()]
				if is_instance_valid(game.tanks[v]) and not game.tanks[v].dead:
					note("убит %d" % v)
					game.host_damage(v, 9999.0, ids[rnd.randi() % ids.size()])
		6:
			if game.phase == game.Phase.FIGHT and game.mode == "duel":
				note("раунд кончен")
				var tids: Array = game.team_ids()
				game._host_finish_round(tids[rnd.randi() % tids.size()] if rnd.randf() < 0.9 else -1)
