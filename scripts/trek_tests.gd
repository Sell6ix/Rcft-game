extends Node
## Проверка «Похода»: --trek-test или --trek-test=часть,часть. Код выхода 1, если что-то не сошлось.
## --trek-test=shots — кадры экранов в /tmp/trek (нужен экран).

const TrekMap := preload("res://scripts/trek_map.gd")
const ALL := ["map", "items", "flow", "death", "rescue", "shop", "win", "finish", "fights", "events", "relics", "danger", "words"]

var game: Node
var only := ""
var fails := 0
var checks := 0
var t: Node


func ok(name: String, cond: bool, note: String = "") -> void:
	checks += 1
	if not cond:
		fails += 1
	print("[trek-test] %s %s %s" % ["OK  " if cond else "FAIL", name, note])


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func until(cond: Callable, limit := 20.0) -> bool:
	var rest := limit
	while not cond.call():
		if rest <= 0.0:
			return false
		await get_tree().physics_frame
		rest -= get_physics_process_delta_time()
	return true


func run() -> void:
	Profile.quests = []
	Profile.quest_day = game.progress.today()
	Profile.hints_on = false
	t = game.arena.trek
	await wait(0.5)
	if only.begins_with("shots"):
		await shots()
		get_tree().quit()
		return
	for p in ALL:
		if only == "" or only.split(",").has(p):
			Profile.rules = game.rules.clean({})
			await call("test_" + p)
			t.debug_fight = ""
			game._back_to_menu("")
			await wait(0.2)
			ok(p + ": в меню поход закрыт", not t.on and not t.view.visible if t.view else not t.on)
	print("[trek-test] проверок %d, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func me() -> int:
	return multiplayer.get_unique_id()


func start(bots := 0) -> void:
	game.bot_setting = bots
	game._start_bot_trek()
	await until(func(): return t.stage == "pick" and not game.arena.my_offers.is_empty(), 3.0)


func take(i := 0) -> void:
	game.arena.choose(i)
	await wait(0.05)


## Берём всё, что предлагают, пока не откроется карта.
func take_all() -> bool:
	return await until(func():
		if not game.arena.my_offers.is_empty():
			game.arena.choose(0)
		return t.stage == "map", 10.0)


## Подменить остановку впереди и поехать в неё.
func go(kind: String, v := "") -> void:
	var c: int = t.options()[0]
	t.rows[t.row + 1][c]["k"] = kind
	t.rows[t.row + 1][c]["v"] = v
	t.vote(c)
	await wait(0.1)


func fighting() -> bool:
	return await until(func(): return game.phase == game.Phase.FIGHT and t.stage == "fight", 10.0)


func kill(id: int) -> void:
	game.tanks[id].protect_left = 0.0
	game.tanks[id].block_left = 0.0
	game.tanks[id].shield_left = 0
	game.host_damage(id, 99999.0, id, true)


## Уничтожить всех врагов, сколько бы волн ни вышло.
func beat(limit := 60.0) -> bool:
	for id in t.team():
		game.tanks[id].protect_left = 999.0
	return await until(func():
		if t.stage == "fight" and game.phase == game.Phase.FIGHT:
			if t.fight["v"] == "point":
				game.tanks[me()].position = t.WORLD.get_center()
			for id in game.tanks.keys():
				if game.teams.get(id, 0) == 1 and not game.tanks[id].dead:
					kill(id)
		return t.stage != "fight", limit)


func test_map() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bad := ""
	var kinds := {}
	var fights := {}
	var least := 99
	var twin_rows := 0
	for i in 600:
		var act := i % 3 + 1
		var rows: Array = TrekMap.make_act(act, "brute", rng)
		var p: String = TrekMap.problem(rows)
		if p != "":
			bad = p
		least = mini(least, _least_fights(rows, 0, -1))
		for r in rows:
			var names: Array = r.filter(func(n): return n["k"] == "fight").map(func(n): return n["v"])
			for n in names:
				fights[n] = int(fights.get(n, 0)) + 1
				if names.count(n) > 1:
					twin_rows += 1
				if TrekMap.FIGHTS[n]["act"] > act:
					bad = "бой не своего акта"
			for n in r:
				kinds[n["k"]] = int(kinds.get(n["k"], 0)) + 1
	ok("карта: 600 актов без ошибок", bad == "", bad)
	ok("карта: на любом пути хотя бы 3 боя до босса", least >= 3, str(least))
	ok("карта: встречаются все остановки", kinds.size() == TrekMap.KINDS.size(), str(kinds))
	ok("карта: встречаются все бои", fights.size() == TrekMap.FIGHTS.size(), str(fights))
	ok("карта: в одном ряду бои разные", twin_rows == 0, str(twin_rows))


func _least_fights(rows: Array, r: int, i: int) -> int:
	if r == TrekMap.ROWS:
		return 0
	var best := 99
	for j in (range(rows[0].size()) if i < 0 else rows[r - 1][i]["to"]):
		best = mini(best, int(rows[r][j]["k"] in ["fight", "elite"]) + _least_fights(rows, r + 1, j))
	return best


func test_items() -> void:
	var rng := RandomNumberGenerator.new()
	var stray := false
	Cards.arena_cards = false
	for i in 300:
		stray = stray or Cards.random_options(5, rng).any(func(c): return c.begins_with("tk_") or c.begins_with("wg_"))
	ok("находки не попадают в обычный выбор", not stray)
	for c in Cards.TREK_ITEMS:
		ok("находка %s: название и описание" % c["id"], Cards.get_card(c["id"])["name"] != "" and Cards.desc(c["id"]) != "")
		if Art.enabled():
			ok("находка %s: картинка" % c["id"], Art.icon(c["id"]) != null)
	for k in TrekMap.KINDS:
		if Art.enabled():
			ok("остановка %s: картинка" % k, k == "fight" or Art.icon(TrekMap.KINDS[k][2]) != null)
	for f in TrekMap.FIGHTS:
		if Art.enabled():
			ok("бой %s: картинка" % f, Art.icon(TrekMap.FIGHTS[f]["icon"]) != null)
	var s := Cards.base_stats()
	for i in 20:
		Cards.apply(s, "tk_pact")
	ok("договор не убивает", float(s["max_hp"]) >= 30.0, str(s["max_hp"]))


func test_flow() -> void:
	await start()
	ok("старт: предлагают танк, «Улья» нет", str(game.arena.my_offers[0][0]).begins_with("cls_") and not game.arena.my_offers[0].has("cls_hive"))
	ok("старт: у одиночки два запасных танка", t.spares == 2)
	ok("старт: экран карты открыт", t.view.visible and game.phase == game.Phase.PICK)
	await take()
	ok("танк взят — карта", t.stage == "map" and str(game.stats[me()]["class"]) != "")
	t.vote(7)
	await wait(0.1)
	ok("несуществующую остановку не выбрать", t.stage == "map")
	await go("fight", "patrol")
	ok("бой начался", t.stage == "fight" and not t.view.visible and t.fight["v"] == "patrol")
	ok("класс перешёл в бой", str(game.stats[me()]["class"]) != "" and game.tanks[me()].size_k == 1.0)
	await fighting()
	var h: Node2D = game.tanks[me()]
	h.hp = 40.0
	ok("дозор: три волны и победа", await beat() and t.won_fights == 1)
	ok("после боя: ремонт и запчасти", is_equal_approx(t.hp[me()], 0.4 * 100.0 / float(h.st["max_hp"]) + t.AFTER_FIGHT) or t.hp[me()] > 0.6, "%s %s" % [t.hp, t.parts])
	ok("запчасти начислены", t.parts[me()] == TrekMap.parts_for("fight", 1), str(t.parts))
	await until(func(): return t.stage == "pick", 5.0)
	ok("предлагают 5 карточек без редких", game.arena.my_offers[0].size() == 5 and not game.arena.my_offers[0].any(Cards.is_rare))
	await take(1)
	ok("одна карточка за бой", t.stage == "map" and game.cards_taken[me()].size() == 2)
	await go("chest")
	ok("сундук: три вещи", t.stage == "pick" and game.arena.my_offers[0].size() == 3)
	await take(2)
	await go("elite", "patrol")
	await fighting()
	ok("элита: победа", await beat())
	await until(func(): return t.stage == "pick", 5.0)
	await take(0)
	ok("элита: вторая карточка", t.stage == "pick" and game.arena.my_offers.size() == 1)
	await take(0)
	ok("элита: карта", t.stage == "map")
	t.hp[me()] = 0.2
	await go("camp")
	await take(game.arena.my_offers[0].find("tk_repair"))
	ok("привал чинит", is_equal_approx(t.hp[me()], 0.8), str(t.hp))
	ok("ремонт не остаётся в карточках", not game.cards_taken[me()].has("tk_repair"))


func test_death() -> void:
	await start()
	await take_all()
	await go("fight", "patrol")
	await fighting()
	await until(func(): return t.enemies_left() > 0, 5.0)
	kill(me())
	await wait(0.1)
	ok("погиб: запасной танк едет", t.spares == 1 and game.tanks[me()].dead and t.returns(me()) and t.stage == "fight")
	ok("погиб: вернулся", await until(func(): return not game.tanks[me()].dead, 5.0) and is_equal_approx(game.tanks[me()].hp, float(game.stats[me()]["max_hp"])))
	kill(me())
	await until(func(): return not game.tanks[me()].dead, 5.0)
	kill(me())
	ok("запасных нет — поход окончен", await until(func(): return game.over_panel.visible, 5.0))
	ok("проигранный поход не продолжить", not game.continue_btn.visible)
	game._rematch()
	await until(func(): return not game.arena.my_offers.is_empty(), 3.0)
	ok("новый поход начинается с нуля", t.act == 1 and t.row == -1 and t.spares == 2 and game.cards_taken[me()].is_empty() and t.parts[me()] == 0 and not game.over_panel.visible)


func test_rescue() -> void:
	await start(2)
	ok("втроём", t.team().size() == 3 and t.spares == 1)
	await take_all()
	await go("fight", "patrol")
	await fighting()
	t.spares = 0
	for id in t.team():
		game.tanks[id].protect_left = 999.0
		game.tanks[id].use_ai = false
	var ally: int = t.team()[1]
	kill(me())
	await wait(0.2)
	ok("подбит и ждёт", game.tanks[me()].dead and t.rescue.has(me()) and t.stage == "fight")
	game.tanks[ally].position = game.tanks[me()].position + Vector2(60, 0)
	await wait(1.5)
	ok("союзник рядом: круг заполняется", float(t.rescue.get(me(), 0.0)) > 0.2, str(t.rescue))
	ok("подняли", await until(func(): return not game.tanks[me()].dead, 4.0))
	ok("после спасения 40% здоровья", absf(game.tanks[me()].hp / float(game.stats[me()]["max_hp"]) - t.RESCUE_HP) < 0.06, str(game.tanks[me()].hp))
	kill(ally)
	await wait(0.1)
	ok("бой выигран без него", await beat())
	ok("подбитый возвращается после боя", is_equal_approx(t.hp[ally], t.DOWNED_HP))


func test_shop() -> void:
	await start(1)
	await take_all()
	t.parts[me()] = 60
	t.hp[me()] = 0.3
	await go("shop")
	var it: Array = t.shop[me()]["items"]
	ok("магазин: 5 карточек и 4 услуги", it.size() == 9 and t.view._shop.visible)
	var was: int = t.parts[me()]
	t.buy(0)
	await wait(0.05)
	ok("куплено", t.parts[me()] == was - int(it[0][1]) and game.cards_taken[me()].has(it[0][0]) and t.why_not(me(), 0) != "")
	t.buy(0)
	await wait(0.05)
	ok("второй раз не продаётся", t.parts[me()] == was - int(it[0][1]))
	var rep := range(9).filter(func(i): return it[i][0] == "tk_repair")[0] as int
	t.buy(rep)
	await wait(0.05)
	ok("ремонт за запчасти", is_equal_approx(t.hp[me()], 0.9))
	t.parts[me()] = 10
	t.buy(8)
	await wait(0.05)
	var now: Array = t.shop[me()]["items"]
	ok("другие карточки", t.parts[me()] == 4 and now.size() == 9 and now[8][1] == 10 and now[rep][2], str(now))
	t.buy(1)
	await wait(0.05)
	ok("без запчастей не продают", t.parts[me()] == 4)
	t.ready_shop()
	await wait(0.1)
	ok("готово — на карту", t.stage == "map")


func test_win() -> void:
	Profile.rules["acts"]["trek"] = 1
	var wins := int(Profile.stats.get("win", 0))
	await start()
	await take_all()
	t.row = TrekMap.ROWS - 1
	t.col = 0
	await go("boss", "brute")
	await fighting()
	var cards: int = game.cards_taken[me()].size()
	game.tanks[me()].protect_left = 999.0
	ok("босс вышел", await until(func(): return not game.arena.bosses.is_empty(), 6.0))
	ok("босс повержен", await beat(90.0))
	ok("за босса — запасной танк и полный ремонт", t.spares == 3 and t.hp[me()] == 1.0, str(t.spares))
	ok("поход пройден", await until(func(): return game.over_panel.visible, 6.0) and int(Profile.stats.get("win", 0)) == wins + 1)
	ok("победу можно продолжить", game.continue_btn.visible, game.continue_btn.text)
	game.host_continue()
	await wait(0.3)
	ok("дальше: редкие карточки за босса", t.stage == "pick" and game.arena.my_offers[0].all(Cards.is_rare) and not game.over_panel.visible)
	await take()
	ok("второй акт с теми же карточками", t.stage == "map" and t.act == 2 and t.row == -1 and game.cards_taken[me()].size() == cards + 1 and t.acts == 2, "акт %d из %d" % [t.act, t.acts])


func test_finish() -> void:
	await start()
	await take_all()
	await go("fight", "swarm")
	await fighting()
	game.host_finish_match()
	ok("хост закончил поход", await until(func(): return game.over_panel.visible, 3.0) and game.continue_btn.visible)
	game.host_continue()
	ok("продолжили: тот же бой", await fighting() and t.fight["v"] == "swarm")
	await beat()
	await until(func(): return t.stage == "pick", 5.0)
	game.host_finish_match()
	await until(func(): return game.over_panel.visible, 3.0)
	game.host_continue()
	await wait(0.3)
	ok("продолжили: карточка всё ещё ждёт", t.stage == "pick" and game.arena.my_offers.size() == 1)
	await take()
	ok("и карта открылась", t.stage == "map")


## Каждый вид боя и каждый босс: начинается, выигрывается, на стартовых местах никто не застрял.
func test_fights() -> void:
	Engine.time_scale = 3.0
	await start()
	await take_all()
	for f in TrekMap.FIGHTS:
		t.row = 0
		t.col = 0
		t.act = 2
		await go("fight", f)
		await fighting()
		var m: Node2D = game.tanks[me()]
		m.protect_left = 999.0
		var free: bool = not game.arena.wall_rects.any(func(w): return w.grow(20.0).has_point(m.position))
		var live: bool = game.live.on == TrekMap.FIGHTS[f].has("live")
		await wait(2.0)
		ok("%s: враги вышли, место свободно" % f, t.enemies_left() > 0 and free and live)
		ok("%s: победа" % f, await beat(80.0))
		if not await take_all():
			ok("%s: карта после боя" % f, false, t.stage)
	Engine.time_scale = 1.0


## Заехать в событие и взять вариант; повторять, пока случай не даст нужный исход.
func event(e: String, card: String, setup: Callable = func() -> void: pass) -> bool:
	t.stage = "map"
	t.row = 0
	t.col = 0
	t.debug_event = e
	t.hp[me()] = 0.8
	t.parts[me()] = 50
	t.spares = 1
	t.omens = {}
	setup.call()
	await go("event")
	if t.stage != "pick" or not game.arena.my_offers[0].has(card):
		return false
	await take(game.arena.my_offers[0].find(card))
	return true


func test_events() -> void:
	await start()
	await take_all()
	for i in 3:
		game.arena.rpc_arena_card(me(), ["rubber", "heavy", "mag"][i])
	for e in TrekMap.EVENTS:
		t.debug_event = e
		t.event = e
		ok("событие %s: есть из чего выбрать" % e, t.event_options(me()).size() >= 2)
		for c in TrekMap.EVENTS[e][2]:
			var had: int = game.cards_taken[me()].size()
			ok("%s/%s: берётся" % [e, c], await event(e, c), t.stage)
			ok("%s/%s: дальше карта" % [e, c], await take_all() and t.hp[me()] > 0.0 and t.parts[me()] >= 0)
			if had > 14:
				game.arena.perm[me()] = game.arena.perm[me()].slice(0, 4)
				game.arena._apply_perm(me())
	await event("smith", "tk_e_reforge")
	ok("перековка: две карточки подряд", t.stage == "pick" and t._extra[me()] == 1 and game.arena.my_offers[0].size() == 5)
	await take_all()
	var own: Array = game.cards_taken[me()].duplicate()
	var last: String = t.last_card(me())
	await event("collector", "tk_e_swap")
	ok("обмен: последняя карточка ушла, предлагают реликвии", game.cards_taken[me()].size() == own.size() - 1 and game.cards_taken[me()].count(last) == own.count(last) - 1 and game.arena.my_offers[0].all(func(c): return c.begins_with("tk_r_")))
	await take_all()
	await event("hospital", "tk_e_heal")
	ok("госпиталь: цел и заплатил", t.hp[me()] == 1.0 and t.parts[me()] == 30)
	var seen := {}
	for i in 24:
		await event("convoy", "tk_e_search")
		seen[t.parts[me()]] = snappedf(t.hp[me()], 0.01)
	ok("колонна: бывает и клад, и мина", seen == {105: 0.8, 50: 0.5}, str(seen))
	ok("на карте видно, чем кончилось", t.view._news.text != "")
	await event("convoy", "tk_e_search", func() -> void: t.hp[me()] = 0.05)
	ok("событие не добивает", t.hp[me()] >= 0.05)
	ok("без денег ставку не предлагают", not await event("robot", "tk_e_bet", func() -> void: t.parts[me()] = 10) and game.arena.my_offers[0].size() == 2)
	await take_all()
	await event("monolith", "tk_e_curse")
	ok("монолит: редкая карточка и проклятие", t.curse > 0 and game.arena.my_offers[0].all(Cards.is_rare))
	await take_all()
	await event("signal", "tk_e_help")
	ok("помощь: запасной танк сразу", t.spares == 2 and t.omens == {"lead": 1} and t.view._news.text != "")
	t._new_act()
	ok("проклятие снимает новый акт", t.curse == 0)
	t.row = 0
	await go("fight", "swarm")
	var leads: int = t._queue[-1].filter(func(e): return e[0] == "Командир").size()
	ok("помощь: в следующем бою командир, потом — нет", leads == 1 and t.omens.is_empty())
	t.debug_event = ""
	t.events_seen = []
	var got: Array = []
	for i in TrekMap.EVENTS.size():
		t._new_event()
		got.append(t.event)
	ok("события не повторяются, пока не кончатся", got.all(func(e): return got.count(e) == 1))


func test_relics() -> void:
	await start(2)
	await take_all()
	var a: Node = game.arena
	var base: int = TrekMap.parts_for("fight", 1)
	a.rpc_arena_card(me(), "tk_r_magnet")
	ok("сборщик лома: больше запчастей", t.pay_for(me(), "fight") == int(round(base * 1.4)) and t.pay_for(t.team()[1], "fight") == base)
	a.rpc_arena_card(me(), "tk_r_coupon")
	ok("скидка в магазине", t._shop_items(me(), true).filter(func(i): return i[0] == "tk_spare")[0][1] == 34)
	for r in ["tk_r_tools", "tk_r_banner", "tk_r_medal", "tk_r_medic"]:
		a.rpc_arena_card(me(), r)
	ok("взятые реликвии больше не предлагают", t._relics_for(me()) == ["tk_r_dome"])
	t.won_fights = 10
	var hp0 := float(game.stats[me()]["max_hp"])
	var dmg0 := float(game.stats[me()]["damage"])
	await go("fight", "patrol")
	await fighting()
	ok("медаль и знамя растут с победами", is_equal_approx(game.stats[me()]["max_hp"], hp0 + 20.0) and is_equal_approx(game.stats[me()]["damage"], dmg0 * 1.15))
	t.spares = 0
	for id in t.team():
		game.tanks[id].protect_left = 999.0
		game.tanks[id].use_ai = false
	var ally: int = t.team()[1]
	kill(ally)
	await wait(0.1)
	game.tanks[me()].position = game.tanks[ally].position + Vector2(60, 0)
	await wait(1.9)
	ok("санитар поднимает быстрее и крепче", not game.tanks[ally].dead and game.tanks[ally].hp > float(game.stats[ally]["max_hp"]) * 0.7)
	game.tanks[me()].hp = float(game.stats[me()]["max_hp"]) * 0.3
	await beat()
	ok("набор механика чинит сверх обычного", absf(t.hp[me()] - 0.8) < 0.03, str(t.hp[me()]))


func test_danger() -> void:
	Profile.stats["best_danger"] = 0
	Profile.rules["danger"]["trek"] = 4
	ok("закрытую сложность не включить", game.rules.limit_for("trek", "danger") == 1)
	Profile.rules["acts"]["trek"] = 3
	game.progress.trek_done(2, true, true, 1)
	ok("короткий поход ничего не открывает", game.rules.open_danger() == 1)
	game.progress.trek_done(3, true, true, 1)
	ok("победа открывает следующую", game.rules.open_danger() == 2 and game.rules.limit_for("trek", "danger") == 2)
	var hp_of := {}
	for d in [1, 2, 3, 4, 5]:
		Profile.stats["best_danger"] = 5
		Profile.rules["danger"]["trek"] = d
		await start()
		await take_all()
		ok("сложность %d дошла до похода" % d, t.danger == d)
		t.fight = {"live": {}, "v": "", "k": "fight"}
		hp_of[d] = float(t._enemy("Рой")[2]["max_hp"])
		if d == 5:
			ok("название сложности на карте", t.view._title.text.contains(tr("безумная")), t.view._title.text)
			await go("fight", "swarm")
			ok("на безумной в бою командир", t._queue[-1].any(func(e): return e[0] == "Командир"))
			await fighting()
			game.tanks[me()].hp = float(game.stats[me()]["max_hp"]) * 0.4
			await beat()
			ok("ремонт вдвое слабее", absf(t.hp[me()] - 0.55) < 0.03, str(t.hp[me()]))
		game._back_to_menu("")
		await wait(0.1)
	ok("со второй сложности враги крепче", is_equal_approx(hp_of[2], hp_of[1] * 1.15) and is_equal_approx(hp_of[5], hp_of[2]), str(hp_of))
	Profile.stats["best_danger"] = 0


## Каждая надпись похода есть в английском.
func test_words() -> void:
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://lang/en.json"))
	var need: Array = []
	for f in ["trek", "trek_view", "trek_map"]:
		var re := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*[а-яёА-ЯЁ](?:[^\"\\\\]|\\\\.)*)\"")
		for line in FileAccess.get_file_as_string("res://scripts/%s.gd" % f).split("\n"):
			if line.strip_edges().begins_with("#") or line.contains("print(") or line.contains("[trek]"):
				continue
			for m in re.search_all(line.split("   # ")[0]):
				need.append(m.get_string(1).c_unescape())
	for c in Cards.TREK_ITEMS:
		need.append_array([c["name"], c["desc"]])
	var own := ["Враг", "Скаут", "Штурмовик", "Подрывник", "Снайпер", "Рой", "Трутень", "Гнездо", "Командир", "Цель", "Двойник", "БОСС"]   # виды врагов — ключи в коде
	var miss: Array = need.filter(func(s): return not en.has(s) and not own.has(s) and not s.contains("не те ряды") and not s.contains("%d/%d") and not s in ["ряд/номер", "первый ряд не бои"])
	ok("английский: переведено всё", miss.is_empty(), "\n" + "\n".join(miss))


# ---------- Кадры ----------

func shot(name: String) -> void:
	await wait(0.5)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/trek/%s_%s.png" % [Art.style, name])


func shots() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/trek")
	seed(only.length())
	var st: String = only.trim_prefix("shots").trim_prefix("-").trim_suffix("-ui").trim_suffix("-new").trim_suffix("new")   # shots-neon, shots-pixel-ui
	if st != "" and st != "ui":
		Art.set_style(st)
	await start(2)
	await wait(1.2)
	await shot("kit")
	await take_all()
	await shot("map0")
	t.path = [[0, t.options()[0]]]
	t.row = 0
	t.col = t.options()[0]
	t.hp[me()] = 0.7
	t.hp[t.team()[1]] = 0.42
	for id in t.team():
		t.parts[id] = 58
	t._send()
	t.view._sel = t.options()[-1]
	t.view._refresh_info()
	await shot("map1")
	await go("shop")
	await shot("shop")
	t.ready_shop()
	await wait(0.1)
	if only.ends_with("-ui"):
		return
	if only.contains("new"):
		await shots_new()
		return
	for f in ["portals", "nests", "factory"]:
		t.row = 0
		t.col = 0
		await go("fight", f)
		await wait(1.0)
		if f == "portals":
			await shot("countdown")
		await fighting()
		for id in t.team():
			game.tanks[id].use_ai = true
			game.tanks[id].hp = 9999.0
		await wait(6.0)
		if f == "nests":
			t.spares = 0
			game.tanks[t.team()[1]].use_ai = false
			game.tanks[t.team()[1]].hp = 1.0
			kill(t.team()[1])
			await wait(2.5)
		await shot("fight_" + f)
		await beat()
		await take_all()
	t.row = TrekMap.ROWS - 1
	t.col = 0
	await go("boss", "brute")
	await fighting()
	for id in t.team():
		game.tanks[id].use_ai = true
		game.tanks[id].protect_left = 999.0
	await wait(6.0)
	await shot("boss")
	game._back_to_menu("")
	await shot("menu")


## Кадры событий, реликвий, новых боёв: shots-new, shots-pixel-new. Без проверок, смотреть глазами.
func shots_new() -> void:
	for e in ["convoy", "smith", "collector", "signal"]:
		await event(e, "")
		await shot("event_" + e)
		if e == "collector":
			await take(game.arena.my_offers[0].find("tk_e_buy"))
			await shot("relics")
		if e == "signal":
			await take(0)
			await until(func(): return t.stage == "map", 3.0)
			t.danger = 3
			t._send()
			await shot("map_news")
		await take_all()
	for f in ["hunt", "point", "night", "depot", "mirror"]:
		t.row = 0
		t.col = 0
		await go("fight", f)
		await fighting()
		for id in t.team():
			game.tanks[id].use_ai = true
			game.tanks[id].protect_left = 999.0
		await wait(5.0)
		await shot("fight_" + f)
		await beat()
		await take_all()
