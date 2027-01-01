extends Node
## Проверка (--limit-test или --limit-test=имя,имя): в каждом режиме матч доходит до предела,
## «Продолжить» сохраняет карточки и счёт, хост может закончить матч в любой момент,
## итог засчитывается один раз. Код выхода 1, если что-то не сошлось.

const ALL := ["fights", "ffa", "duel", "teams", "football", "hill", "cannon", "race", "endless", "draw", "arena", "rounds", "hang", "startcard", "poly", "coop", "trek", "siege", "locked", "table", "livemap", "many", "ram"]

var game: Node
var only := ""
var fails := 0
var checks := 0


## Добить наверняка: «Эгида» и «Феникс» держат первый удар.
func kill(id: int) -> void:
	for i in 60:
		if not game.arena.active or not game.tanks.has(id) or game.tanks[id].dead:
			return
		game.tanks[id].protect_left = 0.0
		game.host_damage(id, 1e7, 0)
		await get_tree().physics_frame


func ok(name: String, cond: bool, note: String = "") -> void:
	checks += 1
	if not cond:
		fails += 1
	print("[limit] %s %s %s" % ["OK  " if cond else "FAIL", name, note])


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


## limit — в секундах игрового времени.
func until(cond: Callable, limit: float) -> bool:
	var left := limit
	while not cond.call():
		if left <= 0.0:
			return false
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()
	return true


func shot(name: String) -> void:
	await wait(0.4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/limit/%s_%d.png" % [name, get_window().size.x])


## Снимки экранов: --limit-test=shots (нужен экран, картинки в /tmp/limit).
func shots() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/limit")
	for i in [5, 7, 9]:
		game._open_mode_setup(i)
		await shot("setup%d" % i)
	game._show_menu("")
	game._start_bot_ffa()
	await fight()
	var pool: Array = Cards.CARDS.filter(func(x): return not x.get("race", false) and not x.get("arena", false)).map(func(x): return x["id"])
	for id in game.players:
		for c in pool.slice(0, 60) + ["twin", "rail"]:
			game.rpc_card_applied(id, c)
	await wait(3.0)
	await shot("hud_cards")
	print("[limit] кадров в секунду с 62 карточками: %d" % Engine.get_frames_per_second())
	game._set_pause(true)
	await shot("pause")
	game._set_pause(false)
	game._host_finish_round(foe())
	await until(func(): return game.card_screen_open(), 10.0)
	await wait(1.0)
	await shot("pick")
	game.wins[foe()] = 5
	game.host_finish_match()
	await wait(1.5)
	await shot("recap")
	game.recap_panel.visible = false
	game.lobby_back_btn.visible = true
	await shot("over")
	game._back_to_menu("")
	game._start_bot_poly()
	await fight()
	game.arena.time_left = 0.01
	await over()
	await wait(1.5)
	game.recap_panel.visible = false
	game.lobby_back_btn.visible = true
	await shot("over_poly")
	# то же у гостя
	game.continue_btn.visible = false
	game.rematch_btn.visible = false
	game.lobby_back_btn.visible = false
	game.over_wait.visible = true
	game.over_wait.text = "Хост решает: играть дальше или закончить"
	await shot("over_guest")
	game._back_to_menu("")


func run() -> void:
	# награды за задания и достижения сбивали бы проверку опыта
	Profile.quest_day = game.progress.today()
	Profile.quests = ["q_kills", "q_win", "q_cards"].map(func(q): return {"id": q, "progress": 0, "done": true})
	Profile.achievements = game.progress.ACHIEVEMENTS.map(func(a): return a[0])
	await wait(0.6)
	if only == "shots":
		await shots()
		get_tree().quit()
		return
	for p in ALL:
		if only == "" or only.split(",").has(p):
			Profile.rules = game.rules.clean({})
			Profile.rules["fights"]["duel"] = 1   # проверки считают раунды; бои внутри раунда — в test_fights
			Engine.time_scale = 1.0
			await call("test_" + p)
			game._back_to_menu("")
			await wait(0.3)
			ok(p + ": в меню правила сброшены", game.rules.limits.is_empty() and not game.over_panel.visible)
	print("[limit] проверок %d, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func me() -> int:
	return multiplayer.get_unique_id()


func foe() -> int:
	for id in game.players:
		if game.teams[id] != game.teams[me()]:
			return int(game.teams[id])
	return -1


func fight(limit := 60.0) -> bool:
	return await until(func(): return game.phase == game.Phase.FIGHT, limit)


func over(limit := 15.0) -> bool:
	return await until(func(): return game.over_panel.visible, limit)


func matches() -> int:
	return int(Profile.stats.get("match", 0))


## Раунд проигран: берём первую карточку.
func pick(name: String) -> void:
	var n0: int = game.cards_taken.get(me(), []).size()
	ok(name + ": предложены карточки", await until(func(): return game.phase == game.Phase.PICK and game.pending_picks.has(me()), 12.0))
	game._host_apply_pick(me(), 0)
	ok(name + ": карточка взята", game.cards_taken.get(me(), []).size() == n0 + 1)


## Экран итогов: что видно хосту, и сколько раз матч засчитан.
func check_over(name: String, text: String, m: int) -> void:
	ok(name + ": итоги", await over())
	ok(name + ": «%s»" % text, game.continue_btn.visible and game.continue_btn.text == text, "«%s»" % game.continue_btn.text)
	ok(name + ": матч засчитан один раз", matches() == m, "%d" % (matches() - m))


## Общая проверка режимов из раундов с картами между ними.
func rounds_match(name: String, group: String, start: Callable, word: String) -> void:
	Profile.rules["wins"][group] = 2
	var m := matches()
	start.call()
	ok(name + ": бой", await fight())
	var f := foe()
	for i in 2:
		game._host_finish_round(f)
		if i == 0:
			await pick(name)
			await fight()
	await check_over(name, "Продолжить до 4 " + word, m + 1)
	var id: int = game.rules.match_id
	var had: Array = game.cards_taken[me()].duplicate()
	var xp: int = Profile.xp
	game.host_continue()
	ok(name + ": итоги закрыты", not game.over_panel.visible and not game.pick_panel.visible or game.phase == game.Phase.PICK)
	await pick(name + " после продолжения")
	ok(name + ": снова бой", await fight())
	ok(name + ": счёт и карточки те же", int(game.wins[f]) == 2 and game.cards_taken[me()].slice(0, had.size()) == had and game.wins_to_win() == 4 and game.rules.match_id == id)
	# хост заканчивает матч посреди боя
	ok(name + ": из паузы можно закончить", game.can_finish())
	game.host_finish_match()
	await check_over(name + " закончен в бою", "Продолжить матч", m + 1)
	ok(name + ": опыт второй раз не начислен", Profile.xp == xp, "+%d" % (Profile.xp - xp))
	game.host_continue()
	ok(name + ": бой после окончания в бою", await fight() and int(game.wins[f]) == 2)
	# …сразу после раунда, пока карточки ещё не показаны
	game._host_finish_round(f)
	await wait(0.4)
	game.host_finish_match()
	await wait(2.5)
	await check_over(name + " закончен после раунда", "Продолжить матч", m + 1)
	game.host_continue()
	# …и посреди выбора карточек
	ok(name + ": карточки за раунд не пропали", await until(func(): return game.phase == game.Phase.PICK and game.pending_picks.has(me()), 3.0))
	var opts: Array = game.pending_picks[me()].duplicate()
	game.host_finish_match()
	await wait(1.5)
	await check_over(name + " закончен на выборе", "Продолжить матч", m + 1)
	ok(name + ": экран карточек закрыт", not game.pick_panel.visible and not game.card_screen_open())
	game.host_continue()
	ok(name + ": предложены те же карточки", game.pending_picks.get(me(), []) == opts)
	await pick(name + " в третий раз")
	await fight()
	game._host_finish_round(f)
	await check_over(name + " второй предел", "Продолжить до 6 " + word, m + 1)
	ok(name + ": счёт 4", int(game.wins[f]) == 4)
	game._rematch()
	ok(name + ": реванш с нуля", await fight() and int(game.wins[f]) == 0 and game.wins_to_win() == 2 and game.cards_taken.get(me(), []).is_empty() and game.rules.match_id != id)
	game.host_finish_match()
	await over()
	ok(name + ": реванш — новый матч", matches() == m + 2)


## Раунд до двух боёв: карточка только после второго, ничья и окончание матча посреди раунда ничего не портят.
func test_fights() -> void:
	Profile.rules["fights"].erase("duel")
	game._start_bot_match()
	ok("бои: первый", await fight() and game.fights_to_win() == 2 and game.wins_to_win() == 3)
	var f := foe()
	var mine: int = game.teams[me()]
	var next := func(winner: int) -> bool:
		var no: int = game.round_num
		game._host_finish_round(winner)
		var picked := false
		while not (game.phase == game.Phase.FIGHT and game.round_num > no):
			picked = picked or game.phase == game.Phase.PICK
			if picked:
				return false
			await get_tree().physics_frame
		return true
	ok("бои: после первого карточек нет", await next.call(f) and int(game.wins[f]) == 0 and int(game.fights[f]) == 1 and game.round_no() == 1)
	ok("бои: выигранный бой в шапке", game.score_label.text.contains("(+1)"), game.score_label.text)
	ok("бои: ничья не в счёт", await next.call(-1) and int(game.fights[f]) == 1 and game.round_no() == 1)
	ok("бои: 1:1 — ещё один", await next.call(mine) and int(game.fights[mine]) == 1 and int(game.wins[mine]) == 0)
	game._host_finish_round(f)
	await wait(0.3)
	ok("бои: второй бой — раунд", int(game.wins[f]) == 1 and game.fights.is_empty() and game.round_no() == 2)
	await pick("бои")
	await fight()
	# закончить матч сразу после боя внутри раунда и продолжить: карточек быть не должно
	game._host_finish_round(f)
	await wait(0.3)
	game.host_finish_match()
	await over()
	await wait(2.0)
	game.host_continue()
	ok("бои: «Продолжить» — следующий бой без карточек", game.phase != game.Phase.PICK and await fight() and int(game.fights.get(f, 0)) == 1 and int(game.wins[f]) == 1)
	game.wins[f] = 2
	game._host_finish_round(f)
	ok("бои: матч до трёх раундов", await over() and int(game.wins[f]) == 3)
	game._rematch()
	ok("бои: реванш с нуля", await fight() and game.fights.is_empty() and game.round_no() == 1)


## «Арена» с жизнями: один погиб в зоне (возрождения уже нет), другой потерял последнюю жизнь — раунд обязан закончиться.
func test_hang() -> void:
	var a: Node = game.arena
	Net.leave()
	game.names = {1: game.my_name()}
	game.profiles = {1: Profile.public_info()}
	a.rounds_mode = true
	a.lives_per_round = 3
	a.host_start([1], "ffa", 2)
	await fight()
	for id in game.tanks:
		game.tanks[id].use_ai = false
	var b: Array = game.players.filter(func(i): return i != 1)
	for i in b.slice(2):
		a.lives[i] = 0
		game.tanks[i].dead = true
	a.lives[b[1]] = 1
	a._events_done = {"meteors": true, "guardian": true, "meteors2": true, "zone": true}
	a.rpc_zone_start.rpc(a.WORLD.get_center(), a.WORLD.size.length() / 2.0, 90.0, 75.0)
	game.tanks[1].position = a.WORLD.get_center()
	await wait(0.5)
	await kill(b[0])
	await wait(1.0)
	ok("зона: после первой гибели бой идёт", a.active and int(a.lives[b[0]]) == 2, str(a.lives))
	await kill(b[1])
	ok("зона: остался один — раунд закончен", await until(func(): return game.round_panel.visible and not a.active, 8.0), str(a.lives))
	a.rounds_mode = false
	a.lives_per_round = 0


## Карточка каждому перед первым боем; отключается в правилах, в режимах на счёт её нет.
func test_startcard() -> void:
	game.start_cards = true
	for m in [["раунды", game._start_bot_ffa], ["дуэль", game._start_bot_match]]:
		m[1].call()
		ok("начало, %s: выбор до боя" % m[0], game.phase == game.Phase.PICK and game.round_num == 0 and game.pick_panel.visible and game.pending_picks.has(me()))
		await wait(1.0)
		await pick("начало, " + m[0])
		await fight()
		ok("начало, %s: у каждого по карточке" % m[0], game.round_num == 1 and game.players.all(func(i): return game.cards_taken.get(i, []).size() == 1), str(game.cards_taken))
		game._rematch()
		ok("начало, %s: реванш тоже с выбора" % m[0], await until(func(): return game.phase == game.Phase.PICK and game.round_num == 0, 5.0) and game.cards_taken.get(me(), []).is_empty())
		game._back_to_menu("")
		await wait(0.3)
	# закончить матч прямо во время первого выбора и продолжить
	game._start_bot_match()
	await wait(0.5)
	if game.can_finish():
		game.host_finish_match()
		await over()
		await wait(2.0)
		game.host_continue()
		if game.phase == game.Phase.PICK:
			await pick("начало, продолжить")
	else:
		await pick("начало, без конца")
	ok("начало: после «Продолжить» бой идёт", await fight())
	game._back_to_menu("")
	await wait(0.3)
	Profile.rules["start"]["duel"] = 0
	game._start_bot_match()
	ok("начало: выключено в правилах", game.phase != game.Phase.PICK and await fight() and game.cards_taken.get(me(), []).is_empty())
	game._back_to_menu("")
	await wait(0.3)
	Profile.rules["start"]["duel"] = 1
	for m in [["футбол", game._start_bot_football], ["гора", game._start_bot_hill]]:
		m[1].call()
		ok("начало, %s: выбора нет" % m[0], game.phase != game.Phase.PICK and await fight())
		game._back_to_menu("")
		await wait(0.3)
	game.start_cards = false


func test_ffa() -> void:
	await rounds_match("раунды", "duel", game._start_bot_ffa, "побед")


func test_duel() -> void:
	await rounds_match("дуэль", "duel", game._start_bot_match, "побед")


func test_teams() -> void:
	await rounds_match("2 на 2", "duel", game._start_bot_teams, "побед")


func test_football() -> void:
	await rounds_match("футбол", "football", game._start_bot_football, "голов")


func test_hill() -> void:
	Profile.rules["pts"]["hill"] = 10
	await rounds_match("царь горы", "hill", game._start_bot_hill, "побед")
	ok("царь горы: очков за раунд", is_equal_approx(game.hill.TARGET, 10.0) and is_equal_approx(game.hill.TIME, 60.0))


func test_cannon() -> void:
	await rounds_match("канонада", "cannon", game._start_bot_cannon, "побед")
	ok("канонада: время на ход из правил", int(game.rules.lim("turn", 0)) == 15, str(game.rules.lim("turn", 0)))


func test_race() -> void:
	game.race_kind = 1   # до побед: у Гран-при предел — число трасс, это проверяет --autotest-race
	Profile.rules["laps"]["race"] = 5
	await rounds_match("гонки", "race", game._start_bot_race, "побед")
	ok("гонки: кругов 5", game.race.laps == 5)


func test_endless() -> void:
	Profile.rules["wins"]["duel"] = 0
	game._start_bot_match()
	await fight()
	game.wins[foe()] = 50
	game._host_finish_round(foe())
	await pick("без конца")
	ok("без конца: 51 победа — играем дальше", await fight() and int(game.wins[foe()]) == 51)
	ok("без конца: шапка", game.score_label.text.contains("(без конца)"), game.score_label.text)
	game.host_finish_match()
	await over()
	ok("без конца: «Продолжить матч»", game.continue_btn.text == "Продолжить матч")
	game.host_continue()
	ok("без конца: предела по-прежнему нет", await fight() and game.wins_to_win() == 0)


func test_draw() -> void:
	game._start_bot_match()
	await fight()
	var r: int = int(Profile.stats.get("win", 0))
	game.host_finish_match()
	await over()
	ok("ничья: 0 : 0", game.over_label.text.begins_with("Ничья!") and int(Profile.stats.get("win", 0)) == r, game.over_label.text.get_slice("\n", 0))


func test_arena() -> void:
	game.arena.match_time = 300.0
	Profile.rules["time"]["ffa"] = 3
	var m := matches()
	game._start_bot_arena()
	ok("арена: 3 минуты", await fight() and is_equal_approx(game.arena.cur_len, 180.0))
	await wait(1.0)
	game.arena.kills[me()] = 7
	game.arena.time_left = 0.05
	await check_over("арена", "Продолжить ещё 3 мин", m + 1)
	game.host_continue()
	ok("арена: снова бой, часы заново, счёт тот же", await fight() and game.arena.time_left > 170.0 and int(game.arena.kills[me()]) >= 7)
	await wait(5.0)
	ok("арена: все живы или скоро вернутся", game.tanks.keys().all(func(id): return not game.tanks[id].dead or game.arena._respawn_at.has(id)))
	game.host_finish_match()
	await check_over("арена закончена", "Продолжить матч", m + 1)
	var left: float = game.arena.time_left
	game.host_continue()
	ok("арена: часы идут с того же места", await fight() and absf(game.arena.time_left - left) < 1.0)
	game._back_to_menu("")
	Profile.rules["time"]["ffa"] = 0
	game._start_bot_arena()
	await fight()
	ok("арена без конца", game.arena.endless)
	game.arena.time_left = 0.05
	await wait(1.0)
	ok("арена без конца: часы пошли по кругу, зоны нет", game.phase == game.Phase.FIGHT and game.arena.time_left > 100.0 and not game.arena.zone_active)
	game.arena.time_left = game.arena.cur_len * 0.1
	await wait(1.0)
	ok("арена без конца: зона не сжимается", not game.arena.zone_active)


func test_rounds() -> void:
	var a: Node = game.arena
	Profile.rules["wins"]["ffa"] = 2
	Net.leave()
	game.names = {1: game.my_name()}
	game.profiles = {1: Profile.public_info()}
	a.rounds_mode = true
	var m := matches()
	a.host_start([1], "ffa")
	await fight()
	var f: int = game.players.filter(func(id): return id != me())[0]
	a._host_round_over(f)
	ok("арена по раундам: 1 из 2", game.round_panel.visible and game.round_next_btn.text == "Следующий раунд" and not a.limit_hit())
	a.host_next_round()
	await fight()
	a._host_round_over(f)
	ok("арена по раундам: предел", game.round_next_btn.text == "Продолжить до 4 побед" and a.limit_hit(), game.round_next_btn.text)
	var perm: Array = a.perm.get(me(), []).duplicate()
	a.host_finish_rounds()
	await check_over("арена по раундам", "Продолжить до 4 побед", m + 1)
	game.host_continue()
	ok("арена по раундам: карточка за раунд ждёт", not game.over_panel.visible and game.round_panel.visible and a.perm_offers.has(me()) and game.round_next_btn.text == "Следующий раунд")
	a.host_next_round()
	ok("арена по раундам: третий раунд", await fight() and a.round_no == 3 and int(a.round_wins[f]) == 2 and game.rules.lim("wins", 0) == 4 and a.perm[me()].size() == perm.size() + 1, "раунд %d, предел %d" % [a.round_no, game.rules.lim("wins", 0)])
	game.host_finish_match()
	await check_over("арена по раундам закончена в бою", "Продолжить матч", m + 1)
	game.host_continue()
	ok("арена по раундам: следующий раунд", await fight() and int(a.round_wins[f]) == 2)
	a.rounds_mode = false


func test_poly() -> void:
	Profile.rules["time"]["poly"] = 3
	var m := matches()
	game._start_bot_poly()
	ok("полигон: 3 минуты", await fight() and is_equal_approx(game.arena.cur_len, 180.0))
	game.arena.poly.host_add_xp(me(), 500)
	await wait(0.5)
	var lv: int = game.arena.level.get(me(), 0)
	game.arena.time_left = 0.05
	await check_over("полигон", "Продолжить ещё 3 мин", m + 1)
	game.host_continue()
	ok("полигон: уровень тот же, часы заново", await fight() and int(game.arena.level.get(me(), 0)) == lv and game.arena.time_left > 170.0)
	await wait(3.0)


func kill_wave() -> void:
	for id in game.tanks.keys():
		if id < 0 and int(game.teams.get(id, 0)) != 0 and not game.tanks[id].dead:
			game.host_damage(id, 1e7, me())


func clear_wave(n: int) -> bool:
	var ok_wave := await until(func(): return game.arena.wave == n and game.arena._coop_enemies_alive() > 0 and game.phase == game.Phase.FIGHT, 90.0)
	for i in 200:
		if game.arena.intermission or game.arena._cleared_wave >= n or game.over_panel.visible:
			break
		kill_wave()
		await wait(0.2)
	return ok_wave


func take_offers() -> void:
	for i in 10:
		if game.arena.my_offers.is_empty():
			return
		game.arena.rpc_arena_pick(str(game.arena.my_offers[0][0]))
		await wait(0.2)


func test_coop() -> void:
	game.debug_god = true
	Profile.rules["waves"]["coop"] = 5
	var m := matches()
	game._start_bot_coop()
	ok("оборона: предел 5 волн", await fight() and game.rules.lim("waves", 0) == 5)
	for n in [1, 2, 3, 4, 5]:
		ok("оборона: волна %d" % n, await clear_wave(n))
		if n < 5:
			await until(func(): return not game.arena.my_offers.is_empty(), 5.0)
			await take_offers()
	await check_over("оборона", "Продолжить до волны 10", m + 1)
	ok("оборона: выстояла", game.over_label.text.begins_with("Оборона выстояла"), game.over_label.text.get_slice("\n", 0))
	var n0: int = game.cards_taken.get(me(), []).size()
	game.host_continue()
	ok("оборона: карточка за 5-ю волну предложена", await until(func(): return not game.arena.my_offers.is_empty(), 6.0))
	await take_offers()
	ok("оборона: волна 6", await clear_wave(6) and game.rules.lim("waves", 0) == 10)
	ok("оборона: карточки на месте", game.cards_taken.get(me(), []).size() >= n0, "%d → %d" % [n0, game.cards_taken.get(me(), []).size()])
	await wait(1.0)
	game.host_finish_match()
	await check_over("оборона закончена в паузе", "Продолжить матч", m + 1)
	await wait(8.0)
	ok("оборона: на итогах волны не идут", game.arena.wave == 6 and game.over_panel.visible)
	game.host_continue()
	await until(func(): return not game.arena.my_offers.is_empty(), 5.0)
	await take_offers()
	ok("оборона: волна 7", await until(func(): return game.arena.wave == 7, 60.0))
	await until(func(): return game.arena._coop_enemies_alive() > 0, 10.0)
	game.host_finish_match()
	await over()
	game.host_continue()
	ok("оборона: волна 7 продолжается", await fight() and game.arena.wave == 7 and game.arena._coop_enemies_alive() > 0)
	game.debug_god = false
	game.arena._respawn_at.clear()
	for id in game.arena._coop_humans():
		if id != 1:
			game.arena.rpc_remove_enemy(id)   # остался один: проверяем запасной танк
	game.arena.coop_spare = 1
	await kill(1)
	ok("оборона: запасной танк вернул одиночку", game.tanks[1].dead and await until(func(): return not game.tanks[1].dead, 10.0) and game.arena.active and game.arena.coop_spare == 0)
	game.tanks[1].protect_left = 0.0
	for id in game.arena._coop_humans():
		await kill(id)
	if await over(30.0):
		ok("оборона: проиграно — продолжать нечего", not game.continue_btn.visible and game.over_label.text.begins_with("Оборона пала"))
	else:
		ok("оборона: проигрыш", false)


## «Поход»: предел в актах. Полный прогон остановок — в --trek-test.
func test_trek() -> void:
	var t: Node = game.arena.trek
	Profile.rules["acts"]["trek"] = 1
	var m := matches()
	game._start_bot_trek()
	await until(func(): return not game.arena.my_offers.is_empty(), 5.0)
	game.arena.choose(0)
	ok("поход: предел 1 акт", await until(func(): return t.stage == "map", 5.0) and t.acts == 1)
	t.row = t.TrekMap.ROWS - 1
	t.col = 0
	t.vote(0)
	ok("поход: бой с боссом", await fight())
	t._win()
	await check_over("поход", "Дальше: до акта 2", m + 1)
	var n0: int = game.cards_taken[me()].size()
	game.host_continue()
	ok("поход: редкая карточка и второй акт", await until(func(): return not game.arena.my_offers.is_empty(), 5.0))
	game.arena.choose(0)
	await wait(0.3)
	ok("поход: карточки на месте", t.act == 2 and game.cards_taken[me()].size() == n0 + 1 and t.acts == 2, "акт %d из %d" % [t.act, t.acts])
	game.host_finish_match()
	await check_over("поход закончен на карте", "Продолжить матч", m + 1)
	game.host_continue()
	await wait(0.3)
	ok("поход: снова карта", t.stage == "map" and t.view.visible)


func test_siege() -> void:
	var s: Node = game.arena.siege
	Profile.rules["wins"]["siege"] = 1
	var m := matches()
	game._start_bot_siege()
	ok("штурм: бой", await fight(90.0))
	var coins: int = s.coins[me()]
	var n: int = s.structs.size()
	s._host_round_end(1, "flag")
	await check_over("штурм", "Продолжить до 2 побед", m + 1)
	game.host_continue()
	await wait(1.0)
	ok("штурм: стройка, монеты и счёт на месте", s.on and s.building and s.team_wins[1] == 1 and s.coins[me()] >= coins and s.wins_needed() == 2, "монеты %d → %d, построек %d → %d" % [coins, s.coins[me()], n, s.structs.size()])
	ok("штурм: раунд 2", s.round_no == 2, str(s.round_no))
	game.host_finish_match()
	await check_over("штурм закончен на стройке", "Продолжить матч", m + 1)
	game.host_continue()
	ok("штурм: тот же раунд", await fight(90.0) and s.round_no == 2 and s.team_wins[1] == 1)
	s._host_round_end(0, "flag")
	await wait(1.0)
	game.host_finish_match()
	await wait(5.0)
	await check_over("штурм закончен после раунда", "Продолжить матч", m + 1)
	ok("штурм: 1 : 1 — ничья", game.over_label.text.contains("Ничья!"))
	Profile.rules["wins"].erase("siege")
	game._start_bot_siege()
	await fight(90.0)
	for w in [0, -1, -1]:   # победа и две ничьи по времени: третий раунд — последний
		ok("штурм: раунд %d — ещё не конец" % s.round_no, not s.limit_hit())
		s._host_round_end(w, "time")
		if s.round_no < 3:
			await wait(5.0)
			await fight(90.0)
	ok("штурм: после трёх раундов — итоги", await over() and s.team_wins[0] == 1)
	game.host_continue()
	await wait(1.0)
	ok("штурм: «Продолжить» даёт ещё раунды", s.building and s.round_no == 4 and not s.limit_hit())


## Матч турнира: ни продолжить, ни закончить раньше.
func test_locked() -> void:
	game.rules.forced_limits = {"wins": 1, "fights": 1}
	game.rules.locked = true
	game._start_bot_match()
	await fight()
	ok("турнир: предел 1", game.wins_to_win() == 1)
	ok("турнир: закончить раньше нельзя", not game.can_finish())
	game._host_finish_round(foe())
	await over()
	ok("турнир: «Продолжить» нет", not game.continue_btn.visible)
	game.host_continue()
	ok("турнир: и не сработает", game.phase == game.Phase.MATCH_OVER)


## Таблица на Tab: предел в углу, а счёт уничтожений переживает «Продолжить».
func test_table() -> void:
	var goal := func() -> String: return game.scoreboard.goal_text()
	Profile.rules["wins"]["duel"] = 0
	Profile.rules["wins"]["siege"] = 0
	Profile.rules["time"]["ffa"] = 0
	Profile.rules["waves"]["coop"] = 5
	for m in [["дуэль", game._start_bot_match, "Раунд 1 · без конца"], ["футбол", game._start_bot_football, "до 3 голов"],
			["оборона", game._start_bot_coop, "Волна 1 из 5"], ["арена", game._start_bot_arena, "без конца"], ["штурм", game._start_bot_siege, "Раунд 1 · без конца"]]:
		m[1].call()
		await fight(90.0)
		await until(func(): return goal.call() == m[2], 5.0)
		ok("таблица, %s: предел" % m[0], goal.call() == m[2], goal.call())
		if m[0] == "оборона":
			continue
		game.recap.kills[me()] = 7
		game.recap.dmg[me()] = 500.0
		game.host_finish_match()
		await over()
		game.host_continue()
		await fight(90.0)
		ok("таблица, %s: счёт после «Продолжить»" % m[0], int(game.recap.kills.get(me(), 0)) >= 7 and float(game.recap.dmg.get(me(), 0.0)) >= 500.0, str(game.recap.kills))
		game._back_to_menu("")
		m[1].call()
		await fight(90.0)
		ok("таблица, %s: новый матч с нуля" % m[0], int(game.recap.kills.get(me(), 0)) < 7, str(game.recap.kills))


## Своя карта с порталами, стеной и лентой: боты ставят по три мины, матч идёт дальше после итогов.
func test_livemap() -> void:
	game.custom_map = {"name": "проверка", "walls": [], "boxes": [], "barrels": [], "spawns": [[110, 360], [1170, 360]],
		"gates": [[300, 150, 980, 570]], "belts": [[500, 500, 240, 60, 0]], "movers": [[620, 200, 40, 120, 0, 160]]}
	Profile.rules["wins"]["duel"] = 2
	game.debug_god = true
	for m in [["раунды", game._start_bot_ffa], ["2 на 2", game._start_bot_teams]]:
		m[1].call()
		await fight()
		for id in game.players:
			game.rpc_card_applied(id, "ab_mine")
		var top := [0]
		await until(func():
			top[0] = maxi(top[0], game.mines.size())
			return top[0] >= 6, 40.0)
		ok("живая карта, %s: мины рядами" % m[0], top[0] >= 3, "мин %d" % top[0])
		ok("живая карта, %s: порталы и лента на месте" % m[0], game.live.gates.size() == 2 and game.live.belts.size() == 1 and game.live.movers.size() == 1)
		game.host_finish_match()
		await over()
		game.host_continue()
		ok("живая карта, %s: после «Продолжить» та же карта" % m[0], await fight() and game.live.gates.size() == 2 and game.cards_taken[me()].has("ab_mine"))
		game._back_to_menu("")
	game.debug_god = false
	game.custom_map = {}


## Очень длинный матч: у каждого танка вся колода (--many=N — только N случайных карточек).
func test_many() -> void:
	var deck: Array = Cards.CARDS.filter(func(x): return not x.get("race", false) and not x.get("arena", false)).map(func(x): return x["id"])
	var count := deck.size()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--many="):
			count = int(a.substr(7))
	seed(5)
	Profile.rules["wins"]["duel"] = 0
	game._start_bot_teams()
	await fight()
	for id in game.players:
		deck.shuffle()
		for c in deck.slice(0, count):
			game.rpc_card_applied(id, c)
	var sum := 0.0
	var top := 0.0
	var n := 0
	var bullets := 0
	for r in 4:
		# за время замера раунд мог кончиться сам — ждём следующего боя
		await until(func(): return game.phase == game.Phase.FIGHT and not game.round_over_sent, 60.0)
		game._host_finish_round(foe())
		await pick("карточек %d, раунд %d" % [count, r + 1])
		await fight()
		for i in 240:
			for t2 in game.tanks.values():
				t2.hp = 1.0e6   # раунд заканчивает проверка, а не удачный залп
			var t0 := Time.get_ticks_usec()   # с --fixed-fps кадры идут без пауз: время между ними и есть расчёт
			await get_tree().physics_frame
			var t := (Time.get_ticks_usec() - t0) / 1000.0
			sum += t
			top = maxf(top, t)
			bullets = maxi(bullets, game.bullet_layer.get_child_count())
			n += 1
			if game.phase != game.Phase.FIGHT:
				break
	print("[limit] карточек %d: расчёт кадра в среднем %.1f мс, худший %.1f мс, снарядов до %d" % [count, sum / n, top, bullets])


## Таран без пушки прижимает неподвижный танк: удары с паузой, танки разлетаются, на ответ есть секунды.
func test_ram() -> void:
	game._start_bot_arena()
	await until(func(): return game.phase == game.Phase.FIGHT, 30.0)
	var a: Node = game.arena
	var ids: Array = game.tanks.keys()
	var ram: int = ids.filter(func(i): return i < 0)[0]
	var prey: int = me()
	for corner in [false, true]:
		var hits: Array = []
		var far := 0.0
		for id in ids:
			game.stats[id] = Cards.base_stats()
			if id != ram and id != prey:
				game.rpc_tank_died(id, 0)
				a._respawn_at.erase(id)
		Cards.apply(game.stats[ram], "cls_ram")
		game.stats[ram]["damage"] = 0.0
		game.stats[prey]["speed"] = 0.0
		game.stats[prey]["damage"] = 0.0
		var spot: Vector2 = a.WORLD.position + Vector2(40, 40) if corner else a._near_free_point(a.WORLD.get_center())
		a._respawn_at.clear()
		a.rpc_arena_respawn(prey, spot, false)
		var from := _clear_from(spot)
		a.rpc_arena_respawn(ram, from, false)
		var p: Node2D = game.tanks[prey]
		var r: Node2D = game.tanks[ram]
		p.protect_left = 0.0
		a.orbs_node.orbs.clear()
		var hp: float = p.hp
		var t := 0.0
		var tries := 0
		while t < 30.0 and not p.dead:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			if hits.is_empty() and t > 6.0:   # бот застрял за ящиком: ставим его заново
				t = 0.0
				tries += 1
				if tries > 6:
					break
				a.rpc_arena_respawn(ram, _clear_from(spot), false)
			if p.hp < hp - 1.0 or p.dead:
				hits.append(t)
				hp = p.hp
			if not hits.is_empty():
				far = maxf(far, p.position.distance_to(r.position) - p.radius - r.radius)
		var gaps: Array = []
		for i in range(1, hits.size()):
			gaps.append(snappedf(hits[i] - hits[i - 1], 0.01))
		var name := "таран, жертва %s" % ("в углу" if corner else "на открытом месте")
		ok(name + ": гибнет не быстрее чем за 2 с от первого удара", p.dead and hits.size() >= 3 and hits[-1] - hits[0] >= 1.95, "удары %s паузы %s" % [hits.map(func(h): return snappedf(h, 0.01)), gaps])
		ok(name + ": после удара танки разлетаются", far > (8.0 if corner else 20.0), "%.0f" % far)
	game._back_to_menu("")


## Место рядом, откуда до точки нет стен.
func _clear_from(spot: Vector2) -> Vector2:
	var out := spot + Vector2(130, 130)
	for i in 60:
		var c: Vector2 = game.arena._near_free_point(spot + Vector2(randf_range(120, 260), 0).rotated(randf_range(0.1, 1.4)))
		if c.distance_to(spot) > 90.0 and game.world.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(c, spot, 1)).is_empty():
			return c
	return out
